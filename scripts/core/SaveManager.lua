-- scripts/core/SaveManager.lua
-- 干瞪眼存档管理器：基于 clientCloud 云存档与会话缓存实现跨局/跨刷新持久化

local Card = require("core/Card")

local SaveManager = {}

local CLOUD_KEY = "gandengyan_save_v1"
local memoryCache_ = nil

-- 序列化单张 Card
local function serializeCard(c)
    return {
        suit = c.suit,
        rank = c.rank,
        id = c.id,
    }
end

-- 反序列化单张 Card
local function deserializeCard(t)
    if not t then return nil end
    return Card.new(t.suit, t.rank, t.id)
end

-- 序列化卡牌列表
local function serializeCardList(list)
    local res = {}
    if not list then return res end
    for _, c in ipairs(list) do
        table.insert(res, serializeCard(c))
    end
    return res
end

-- 反序列化卡牌列表
local function deserializeCardList(list)
    local res = {}
    if not list then return res end
    for _, item in ipairs(list) do
        local c = deserializeCard(item)
        if c then
            table.insert(res, c)
        end
    end
    return res
end

-- 从 GameState 提取完整存档数据表
function SaveManager.buildSavePayload(gameState)
    local scoresByCount = gameState.scoresByCount or {}
    local currentCountKey = tostring(gameState.playerCount)
    scoresByCount[currentCountKey] = {}
    for idx, p in ipairs(gameState.players) do
        scoresByCount[currentCountKey][idx] = p.score
    end

    local payload = {
        version = 1,
        savedAt = os.time(),
        customPlayerName = gameState.customPlayerName or "牌圣玩家",
        playerCount = gameState.playerCount,
        roundNumber = gameState.roundNumber or 1,
        totalRounds = gameState.totalRounds or 0,
        humanWins = gameState.humanWins or 0,
        maxMultiplier = gameState.maxMultiplier or 1,
        dealerIdx = gameState.dealerIdx or 1,
        scoresByCount = scoresByCount,
        statsData = gameState.statsManager and gameState.statsManager:serialize() or nil,
        activeRound = nil,
    }

    -- 如果当前正在对局中，保存完整牌局快照以便随时接着玩
    if gameState.phase == "PLAYING" and gameState.deck and #gameState.players > 0 then
        local playersData = {}
        for idx, p in ipairs(gameState.players) do
            table.insert(playersData, {
                id = p.id,
                name = p.name,
                isAI = p.isAI,
                isDealer = p.isDealer,
                score = p.score,
                playCount = p.playCount,
                lastAction = p.lastAction,
                lastPatternDesc = p.lastPatternDesc,
                hand = serializeCardList(p.hand),
                lastPlayedCards = serializeCardList(p.lastPlayedCards),
            })
        end

        local tablePlayData = nil
        if gameState.tablePlay then
            tablePlayData = {
                playerIdx = gameState.tablePlay.playerIdx,
                playerName = gameState.tablePlay.playerName,
                cards = serializeCardList(gameState.tablePlay.cards),
                pattern = gameState.tablePlay.pattern,
            }
        end

        payload.activeRound = {
            playerCount = gameState.playerCount,
            roundNumber = gameState.roundNumber or 1,
            dealerIdx = gameState.dealerIdx,
            currentTurnIdx = gameState.currentTurnIdx,
            passCount = gameState.passCount,
            mustDrawBeforePlay = gameState.mustDrawBeforePlay or false,
            lastDrawnCardId = gameState.lastDrawnCardId,
            multiplier = gameState.multiplier,
            bombCount = gameState.bombCount,
            currentLuckValue = gameState.currentLuckValue,
            bombLogs = gameState.bombLogs or {},
            replenishCount = gameState.replenishCount or 0,
            statusMessage = gameState.statusMessage or "",
            deckCards = serializeCardList(gameState.deck.cards),
            deckGeneration = gameState.deck.deckGeneration or 2,
            players = playersData,
            tablePlay = tablePlayData,
        }
        gameState.savedActiveRound = payload.activeRound
    elseif gameState.phase == "MENU" and gameState.savedActiveRound ~= nil then
        -- 大厅中仍保留未完对局快照，防止在菜单切换设置时意外清除残局记录
        payload.activeRound = gameState.savedActiveRound
    end

    return payload
end

-- 保存存档（同步更新内存缓存 + clientCloud 云变量持久化与全服排行榜同步）
function SaveManager.save(gameState)
    local payload = SaveManager.buildSavePayload(gameState)
    memoryCache_ = payload

    if clientCloud and clientCloud.Set then
        pcall(function()
            clientCloud:Set(CLOUD_KEY, payload)
            local human = gameState.players and gameState.players[1]
            local cName = gameState.customPlayerName or (human and human.name) or "牌圣玩家"
            local curScore = human and human.score or 1000

            -- 同步至全服天梯榜积分
            if clientCloud.SetInt then
                clientCloud:SetInt("high_score", curScore)
            end

            -- 同步玩家自定义名称与联机 Profile
            clientCloud:Set("player_custom_name", cName)
            clientCloud:Set("profile", {
                name = cName,
                score = curScore,
                rounds = gameState.totalRounds or 0,
                wins = gameState.humanWins or 0,
            })
        end)
    end

    return true
end

-- 同步读取缓存存档
function SaveManager.loadLocal()
    return memoryCache_
end

-- 异步从 clientCloud 拉取云存档
function SaveManager.loadCloudAsync(onLoadedCallback)
    if not (clientCloud and clientCloud.Get) then
        return
    end

    pcall(function()
        clientCloud:Get(CLOUD_KEY, {
            ok = function(values, _iscores)
                if values and type(values[CLOUD_KEY]) == "table" then
                    memoryCache_ = values[CLOUD_KEY]
                    if onLoadedCallback then
                        onLoadedCallback(values[CLOUD_KEY])
                    end
                end
            end,
            error = function(_code, _reason)
                -- 忽略云端未配置或离线错误
            end
        })
    end)
end

-- 清除存档（重置战绩）
function SaveManager.clearSave(gameState)
    gameState.roundNumber = 1
    gameState.totalRounds = 0
    gameState.humanWins = 0
    gameState.maxMultiplier = 1
    gameState.dealerIdx = 1
    gameState.scoresByCount = {}
    gameState.savedActiveRound = nil
    if gameState.statsManager then
        gameState.statsManager:resetStats()
    end
    for _, p in ipairs(gameState.players) do
        p.score = 1000
    end
    SaveManager.save(gameState)
end

-- 将反序列化工具暴露给 GameState 用于恢复未完牌局
SaveManager.deserializeCardList = deserializeCardList

return SaveManager
