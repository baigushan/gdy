-- scripts/core/GameState.lua
-- 干瞪眼核心对局状态机：管理2~4人流程、发牌、压牌、无人接牌摸牌、补牌、炸弹翻倍、春天结算与自动存档恢复

local Card = require("core/Card")
local Deck = require("core/Deck")
local Player = require("core/Player")
local CardPattern = require("core/CardPattern")
local CardAI = require("ai/CardAI")
local SaveManager = require("core/SaveManager")
local StatsManager = require("core/StatsManager")
local CardTracker = require("core/CardTracker")

local GameState = {}
GameState.__index = GameState

GameState.Phase = {
    MENU = "MENU",             -- 开局人数选择与存档继续菜单
    PLAYING = "PLAYING",       -- 对局进行中
    ROUND_OVER = "ROUND_OVER", -- 本局结算（可继续下一局接着玩）
}

local AI_NAMES = { "阿杰 (AI)", "小美 (AI)", "老王 (AI)" }

function GameState.new()
    local self = setmetatable({}, GameState)
    self.phase = GameState.Phase.MENU
    self.playerCount = 3       -- 默认 3 人局 (可选 2~4 人)
    self.baseScore = 10        -- 每张剩余牌基础分
    self.players = {}
    self.deck = nil
    self.dealerIdx = 1
    self.currentTurnIdx = 1
    self.tablePlay = nil       -- 当前桌面需压的牌 { playerIdx, playerName, cards, pattern }
    self.passCount = 0
    self.mustDrawBeforePlay = false -- 一圈无人接牌回到出牌人时，自动触发摸牌补充
    self.lastDrawnCardId = nil      -- 最近刚摸到的卡牌 ID（用于高亮展示）
    self.lastAutoDrawEvent = nil    -- 最近一次自动摸牌事件信息（用于桌面中央提示）
    self.multiplier = 1        -- 当前倍数
    self.bombCount = 0         -- 本局炸弹总数
    self.bombLogs = {}         -- 炸弹与翻倍记录
    self.isSpring = false      -- 是否触发春天
    self.hasClosed = false     -- 是否触发全关（部分玩家未出一张牌）
    self.closedCount = 0       -- 未出一张牌的玩家数量
    self.winnerIdx = nil       -- 本局获胜者
    self.statusMessage = ""    -- 桌面中央状态播报
    self.hintIndex = 0         -- 玩家点击提示的轮询索引
    self.replenishCount = 0    -- 补牌副数计数

    -- 战绩与多局赛制数据管理
    self.statsManager = StatsManager.new()
    self.cardTracker = CardTracker.new()
    self.turnTimeoutSec = 30   -- 回合思考倒计时秒数（固定 30 秒）
    self.customPlayerName = "牌圣玩家" -- 玩家自定义游戏名称（支持自由修改）
    self.currentLuckValue = nil -- 本局随机幸运值 (0~100)

    -- 存档与多局连玩统计数据
    self.roundNumber = 1       -- 当前第几局
    self.totalRounds = 0       -- 累计已完成局数
    self.humanWins = 0         -- 玩家获胜局数
    self.maxMultiplier = 1     -- 历史最高倍数
    self.scoresByCount = {}    -- 按人数保存各座位积分 { ["2"]={...}, ["3"]={...}, ["4"]={...} }
    self.savedActiveRound = nil -- 未打完的半局存档数据
    self.lastAppliedSaveTime = 0
    self.onEvent = nil         -- 音效与视觉动效事件回调 function(eventType, payload)

    self:setupPlayers(self.playerCount)
    return self
end

-- 触发游戏事件回调（供音效与视觉动效模块响应）
function GameState:emitEvent(eventType, payload)
    if type(self.onEvent) == "function" then
        self.onEvent(eventType, payload)
    end
end

-- 应用读取到的存档数据
function GameState:applySaveData(data)
    if type(data) ~= "table" then return false end
    local savedTime = tonumber(data.savedAt) or 0
    if savedTime > 0 and savedTime < self.lastAppliedSaveTime then
        return false
    end
    self.lastAppliedSaveTime = savedTime

    if data.playerCount and data.playerCount >= 2 and data.playerCount <= 4 then
        self.playerCount = data.playerCount
    end
    self.roundNumber = tonumber(data.roundNumber) or 1
    self.totalRounds = tonumber(data.totalRounds) or 0
    self.humanWins = tonumber(data.humanWins) or 0
    self.maxMultiplier = tonumber(data.maxMultiplier) or 1
    self.dealerIdx = tonumber(data.dealerIdx) or 1
    if type(data.scoresByCount) == "table" then
        self.scoresByCount = data.scoresByCount
    end
    if type(data.statsData) == "table" and self.statsManager then
        self.statsManager:deserialize(data.statsData)
        if (self.statsManager.career.totalRounds or 0) > self.totalRounds then
            self.totalRounds = self.statsManager.career.totalRounds
        end
        if (self.statsManager.career.totalWins or 0) > self.humanWins then
            self.humanWins = self.statsManager.career.totalWins
        end
        if (self.statsManager.career.maxMultiplier or 1) > self.maxMultiplier then
            self.maxMultiplier = self.statsManager.career.maxMultiplier
        end
    end
    if data.customPlayerName and type(data.customPlayerName) == "string" and data.customPlayerName ~= "" then
        self.customPlayerName = data.customPlayerName
    end
    self.savedActiveRound = data.activeRound

    self:setupPlayers(self.playerCount)
    return true
end

-- 校验玩家自定义昵称合法性与排重（不可重名、字数规范、杜绝系统保留词与AI名称冲突）
function GameState:validatePlayerName(candidateName)
    if not candidateName or type(candidateName) ~= "string" then
        return false, "昵称不能为空！"
    end
    local trimmed = candidateName:match("^%s*(.-)%s*$")
    if not trimmed or trimmed == "" then
        return false, "昵称不能为空，请输入有效字符！"
    end

    -- 检查是否包含非法控制字符
    if trimmed:find("[\r\n\t]") then
        return false, "昵称不可包含空格或换行等控制字符！"
    end

    -- 计算实际字数长度（中文字符与英文字符均计为1字符）
    local charCount = 0
    for _ in trimmed:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        charCount = charCount + 1
    end
    if charCount < 2 then
        return false, "昵称过短，长度至少需2个字符！"
    end
    if charCount > 10 then
        return false, "昵称过长，最多支持10个字符！"
    end

    -- 1. 检查是否与当前名字完全相同
    if self.customPlayerName and trimmed == self.customPlayerName then
        return true, trimmed, true
    end

    -- 2. 检查是否与电脑AI选手重名或包含AI保留词
    for _, aiName in ipairs(AI_NAMES) do
        if trimmed == aiName or trimmed:lower() == aiName:lower() then
            return false, "该名称与电脑AI选手重名，不可使用！"
        end
    end
    if trimmed:match("%(AI%)") or trimmed:match("^电脑%d*$") or trimmed:match("^机器人") or trimmed:match("^系统") or trimmed:match("^官方") then
        return false, "不可使用系统或电脑AI专属保留名称！"
    end

    -- 3. 检查是否与牌桌上其他席位选手重名
    if self.players then
        for i = 2, #self.players do
            local p = self.players[i]
            if p and p.name and (p.name == trimmed or p.name:lower() == trimmed:lower()) then
                return false, "该名称与牌桌上其他选手重名，不可使用！"
            end
        end
    end

    -- 4. 检查是否与全服天梯榜中其他真实玩家重名
    if self.statsManager and self.statsManager.isPlayerNameTaken then
        local myUid = (clientCloud and clientCloud.userId) or (GetUserId and GetUserId())
        local isTaken, reason = self.statsManager:isPlayerNameTaken(trimmed, myUid, self.customPlayerName)
        if isTaken then
            return false, (reason or "该名称已被全服其他玩家使用") .. "，不可重名！"
        end
    end

    return true, trimmed, false
end

-- 设置或修改玩家自定义游戏昵称（支持即时排重校验、同步手牌席位、排行榜与云存档）
function GameState:setCustomPlayerName(newName, isSilent)
    local ok, validOrErr, isSame = self:validatePlayerName(newName)
    if not ok then
        return false, validOrErr
    end
    if isSame then
        return true, self.customPlayerName
    end

    local trimmed = validOrErr
    local oldName = self.customPlayerName or "牌圣玩家"
    self.customPlayerName = trimmed
    if self.players and self.players[1] then
        self.players[1].name = trimmed
    end
    if self.statsManager then
        self.statsManager:updatePlayerName(oldName, trimmed)
    end
    if not isSilent then
        SaveManager.save(self)
    end
    return true, trimmed
end

-- 初始化或切换指定人数的玩家列表 (2~4人，1号为真人玩家，其余为AI)，并恢复对应模式下的存档积分
function GameState:setupPlayers(count)
    local newCount = math.max(2, math.min(4, count or 3))
    self.playerCount = newCount
    self.players = {}
    local playerName = self.customPlayerName or "牌圣玩家"
    table.insert(self.players, Player.new(1, playerName, false))
    for i = 2, self.playerCount do
        table.insert(self.players, Player.new(i, AI_NAMES[i - 1] or ("电脑" .. i), true))
    end

    -- 优先从全服排行榜档案恢复真人选手累计积分，保持跨模式积分统一与持久化
    local countKey = tostring(self.playerCount)
    if self.statsManager and self.statsManager.leaderboard then
        local entry = self.statsManager.leaderboard[playerName]
        if entry and entry.score then
            self.players[1].score = tonumber(entry.score) or 1000
        end
    else
        local savedScores = self.scoresByCount and self.scoresByCount[countKey]
        if type(savedScores) == "table" and savedScores[1] then
            self.players[1].score = tonumber(savedScores[1]) or 1000
        end
    end

    if self.dealerIdx > self.playerCount or self.dealerIdx < 1 then
        self.dealerIdx = 1
    end
end

-- 检查是否存在可恢复的未完对局
function GameState:hasSavedActiveRound()
    return self.savedActiveRound ~= nil
        and type(self.savedActiveRound.players) == "table"
        and #self.savedActiveRound.players >= 2
end

-- 恢复未打完的对局继续接着玩
function GameState:resumeActiveRound()
    if not self:hasSavedActiveRound() then
        return false
    end

    local snap = self.savedActiveRound
    self.playerCount = snap.playerCount or self.playerCount
    self:setupPlayers(self.playerCount)

    self.roundNumber = snap.roundNumber or self.roundNumber
    self.dealerIdx = snap.dealerIdx or 1
    self.currentTurnIdx = snap.currentTurnIdx or self.dealerIdx
    self.passCount = snap.passCount or 0
    self.mustDrawBeforePlay = snap.mustDrawBeforePlay or false
    self.lastDrawnCardId = snap.lastDrawnCardId
    self.multiplier = snap.multiplier or 1
    self.bombCount = snap.bombCount or 0
    self.currentLuckValue = snap.currentLuckValue or (self:isMaxLuckPlayer() and math.random(60, 100) or math.random(0, 80))
    self.bombLogs = snap.bombLogs or {}
    self.replenishCount = snap.replenishCount or 0
    self.statusMessage = (snap.statusMessage and snap.statusMessage ~= "")
        and (snap.statusMessage .. " (已从存档恢复)")
        or "已恢复上次未完对局，请继续出牌"
    self.isSpring = false
    self.hasClosed = false
    self.closedCount = 0
    self.winnerIdx = nil
    self.hintIndex = 0

    -- 恢复牌堆
    self.deck = Deck.new()
    self.deck.cards = SaveManager.deserializeCardList(snap.deckCards or {})
    self.deck.deckGeneration = snap.deckGeneration or 2

    -- 恢复各玩家手牌与状态
    for idx, p in ipairs(self.players) do
        local pData = snap.players[idx]
        if pData then
            p:resetForNewRound(pData.isDealer)
            p.score = tonumber(pData.score) or p.score
            p.playCount = tonumber(pData.playCount) or 0
            p.lastAction = pData.lastAction or ""
            p.lastPatternDesc = pData.lastPatternDesc or ""
            p.hand = SaveManager.deserializeCardList(pData.hand or {})
            p:sortHand()
            p.lastPlayedCards = SaveManager.deserializeCardList(pData.lastPlayedCards or {})
        end
    end

    -- 恢复桌面待压牌
    if snap.tablePlay and snap.tablePlay.cards then
        local tCards = SaveManager.deserializeCardList(snap.tablePlay.cards)
        local pat = snap.tablePlay.pattern or CardPattern.analyze(tCards, nil)
        self.tablePlay = {
            playerIdx = snap.tablePlay.playerIdx,
            playerName = snap.tablePlay.playerName,
            cards = tCards,
            pattern = pat,
        }
    else
        self.tablePlay = nil
    end

    self.phase = GameState.Phase.PLAYING
    if self.mustDrawBeforePlay then
        self:performMandatoryDraw(self.currentTurnIdx)
    end
    return true
end

-- 放弃未完对局（防刷胜率机制：强行认输重开将按当前手牌判负扣分并计入生涯负场）
function GameState:forfeitActiveRound()
    if not self:hasSavedActiveRound() then
        return false, 0
    end

    -- 先从残局快照还原对局人数、当前倍数与双方手牌
    self:resumeActiveRound()

    local human = self.players[1]
    local aiWinner = self.players[2]
    local remain = math.max(1, human and human:getHandCount() or 5)
    local mult = math.max(1, self.multiplier or 1)
    local penalty = remain * (self.baseScore or 5) * mult

    for idx, p in ipairs(self.players) do
        if idx == 1 then
            p.roundDeltaScore = -penalty
            p.score = (p.score or 1000) - penalty
            p.finalMultiplier = mult
        elseif idx == 2 then
            p.roundDeltaScore = penalty
            p.score = (p.score or 1000) + penalty
            p.finalMultiplier = mult
        else
            p.roundDeltaScore = 0
            p.finalMultiplier = 1
        end
    end

    if human and human.score <= 0 then
        human.score = human.score + 500
    end

    self.winnerIdx = 2
    self.maxRoundMultiplier = mult
    self.isSpring = false
    self.hasClosed = false
    self.bombLogs = self.bombLogs or {}
    table.insert(self.bombLogs, string.format("【中途认输】%s 放弃本局，按剩余 %d 张牌判负 -%d 分",
        human and human.name or "玩家", remain, penalty))

    -- 计入总场次并清零连胜，防止通过退出重开刷高胜率
    if self.statsManager then
        self.statsManager:recordRound(self)
        self.totalRounds = self.statsManager.career.totalRounds or ((self.totalRounds or 0) + 1)
        self.humanWins = self.statsManager.career.totalWins or self.humanWins
    else
        self.totalRounds = (self.totalRounds or 0) + 1
    end

    self.savedActiveRound = nil
    self.phase = GameState.Phase.MENU
    self.statusMessage = string.format("已认输结束上局（判负 -%d 分，已计入战绩）", penalty)
    SaveManager.save(self)
    return true, penalty
end

-- 开始新一局（自动延续当前累计局数、玩家积分与庄家轮转）
function GameState:startNewRound()
    if #self.players ~= self.playerCount then
        self:setupPlayers(self.playerCount)
    end

    self.roundNumber = self.totalRounds + 1
    self.deck = Deck.new()
    self.phase = GameState.Phase.PLAYING
    self.tablePlay = nil
    self.passCount = 0
    self.mustDrawBeforePlay = false
    self.lastDrawnCardId = nil
    self.lastAutoDrawEvent = nil
    self.multiplier = 1
    self.bombCount = 0
    self.bombLogs = {}
    self.isSpring = false
    self.hasClosed = false
    self.closedCount = 0
    self.winnerIdx = nil
    self.hintIndex = 0
    self.replenishCount = 0
    self.savedActiveRound = nil

    if self.cardTracker then
        self.cardTracker:resetForNewRound()
    end

    local isMaxLuck = self:isMaxLuckPlayer()
    local luckVal = self:rollLuckValue()
    if self.dealerIdx > self.playerCount or self.dealerIdx < 1 then
        self.dealerIdx = 1
    end

    -- 发牌：庄家 6 张，闲家 5 张（本家按本局随机幸运值 0~100 加权发牌；“瞪死你” 60~100，其余玩家 0~80）
    for idx, p in ipairs(self.players) do
        local isDealer = (idx == self.dealerIdx)
        p:resetForNewRound(isDealer)
        local cardCount = isDealer and 6 or 5
        local dealt = (idx == 1)
            and self.deck:dealWithLuck(cardCount, luckVal)
            or self.deck:deal(cardCount)
        p:addCards(dealt)
    end

    self.currentTurnIdx = self.dealerIdx
    local dealer = self.players[self.dealerIdx]
    self.statusMessage = string.format("第 %d 局开始！%s 坐庄（6张牌），请先出牌", self.roundNumber, dealer.name)

    -- 开局自动存档
    SaveManager.save(self)
    self:emitEvent("ROUND_START", {
        roundNumber = self.roundNumber,
        dealerIdx = self.dealerIdx,
    })
end

-- 获取当前行动玩家
function GameState:getCurrentPlayer()
    return self.players[self.currentTurnIdx]
end

-- 获取真人玩家 (1号位)
function GameState:getHumanPlayer()
    return self.players[1]
end

-- 是否为自由领出状态（先手或一圈无人接牌）
function GameState:isFreeLead()
    return self.tablePlay == nil
end

-- 获取场上除某玩家外最少的手牌数
function GameState:getMinOpponentHandCount(myIdx)
    local minC = 999
    for idx, p in ipairs(self.players) do
        if idx ~= myIdx then
            local c = p:getHandCount()
            if c < minC then
                minC = c
            end
        end
    end
    return minC
end

-- 识别当前真人玩家是否为“瞪死你”（高幸运区间 60~100）
function GameState:isMaxLuckPlayer()
    local name = (self.customPlayerName or ""):match("^%s*(.-)%s*$") or ""
    if name == "瞪死你" then
        return true
    end
    local p1Name = (self.players and self.players[1] and self.players[1].name or ""):match("^%s*(.-)%s*$") or ""
    return p1Name == "瞪死你"
end

-- 为本局随机抽取幸运值 (0~100)：瞪死你 60~100，其余玩家 0~80
function GameState:rollLuckValue()
    if self:isMaxLuckPlayer() then
        self.currentLuckValue = math.random(60, 100)
    else
        self.currentLuckValue = math.random(0, 80)
    end
    return self.currentLuckValue
end

-- 获取本局幸运值 (0~100)
function GameState:getCurrentLuckValue()
    if self.currentLuckValue == nil then
        return self:rollLuckValue()
    end
    return self.currentLuckValue
end

-- 内部：带自动补牌检测的摸牌（真人玩家按本局幸运值 0~100 加权摸牌）
function GameState:drawCardForPlayer(player)
    local beforeGen = self.deck.deckGeneration
    local card
    if player and not player.isAI then
        card = self.deck:drawWithLuck(player.hand, self:getCurrentLuckValue())
    else
        card = self.deck:drawOne()
    end
    player:addCards(card)
    player.lastAction = "DRAW"
    if self.deck.deckGeneration > beforeGen then
        self.replenishCount = self.replenishCount + 1
        return card, true -- 触发了自动补入新的一副牌
    end
    return card, false
end

-- 一圈无人接牌回到出牌人时，自动执行“摸牌”补充操作
function GameState:performMandatoryDraw(playerIdx)
    if self.phase ~= GameState.Phase.PLAYING then
        return false, "当前不在对局阶段"
    end
    if playerIdx ~= self.currentTurnIdx then
        return false, "还没轮到你操作"
    end

    local player = self.players[playerIdx]
    local drawnCard, replenished = self:drawCardForPlayer(player)
    self.mustDrawBeforePlay = false
    self.lastDrawnCardId = drawnCard and drawnCard.id or nil
    self.lastAutoDrawEvent = {
        playerIdx = playerIdx,
        playerName = player.name,
        cardName = drawnCard and drawnCard:getName() or "",
        replenished = replenished,
        isAI = player.isAI,
    }
    self.hintIndex = 0
    player:clearSelection()

    if not player.isAI then
        if replenished then
            self.statusMessage = string.format("牌堆摸空已自动补入新牌！已为你自动摸牌【%s】，请自由出牌", drawnCard:getName())
        else
            self.statusMessage = string.format("一圈无人接牌，已自动摸牌【%s】补充手牌，请自由出牌", drawnCard:getName())
        end
    else
        if replenished then
            self.statusMessage = string.format("牌堆摸空已自动补入新牌！%s 自动摸了 1 张牌，准备出牌...", player.name)
        else
            self.statusMessage = string.format("一圈无人接牌，%s 已自动摸 1 张牌补充，正在思考出牌...", player.name)
        end
    end

    SaveManager.save(self)
    self:emitEvent("AUTO_DRAW", self.lastAutoDrawEvent)
    return true, drawnCard and ("自动摸到 " .. drawnCard:getName()) or "自动摸牌完成"
end

-- 玩家尝试出牌
-- 返回: ok (boolean), msg (string)
function GameState:playCards(playerIdx, cards)
    if self.phase ~= GameState.Phase.PLAYING then
        return false, "当前不在出牌阶段"
    end
    if playerIdx ~= self.currentTurnIdx then
        return false, "还没轮到你出牌"
    end
    if self.mustDrawBeforePlay then
        return false, "一圈无人接牌回到你，必须先点击【摸牌】补充手牌，不能直接接着出牌！"
    end
    if not cards or #cards == 0 then
        return false, "请先选择要出的牌"
    end

    local targetPattern = self.tablePlay and self.tablePlay.pattern or nil
    local canBeat, pattern, reason = CardPattern.canBeat(cards, targetPattern)
    if not canBeat then
        return false, reason or "所选牌型无法压过上家"
    end

    local player = self.players[playerIdx]
    player:removeCards(cards)
    player.playCount = player.playCount + 1
    player.lastAction = "PLAY"
    player.lastPlayedCards = cards
    player.lastPatternDesc = pattern.description

    -- 记牌器实时统计扣减
    if self.cardTracker then
        self.cardTracker:recordCards(cards)
    end

    -- 记录桌面当前最大牌
    self.tablePlay = {
        playerIdx = playerIdx,
        playerName = player.name,
        cards = cards,
        pattern = pattern,
    }
    self.passCount = 0
    self.hintIndex = 0
    self.lastDrawnCardId = nil
    self.lastAutoDrawEvent = nil

    -- 清除其他玩家的 DRAW/PASS 标签以便视觉清晰
    for idx, p in ipairs(self.players) do
        if idx ~= playerIdx and (p.lastAction == "DRAW" or p.lastAction == "PASS") then
            p.lastAction = ""
        end
    end

    -- 炸弹翻倍处理
    if pattern.isBomb then
        self.bombCount = self.bombCount + 1
        self.multiplier = self.multiplier * pattern.multiplier
        if self.statsManager then
            self.statsManager:recordBomb(pattern.type)
        end
        local logItem = string.format("%s 打出【%s】 倍数 x%d!", player.name, pattern.description, pattern.multiplier)
        table.insert(self.bombLogs, logItem)
        self.statusMessage = logItem
    else
        self.statusMessage = string.format("%s 打出：%s", player.name, pattern.description)
    end

    -- 派发出牌事件（触发出牌音效与牌型/炸弹视觉动效）
    self:emitEvent("PLAY", {
        playerIdx = playerIdx,
        playerName = player.name,
        cards = cards,
        pattern = pattern,
    })

    -- 检查是否出完手牌获胜
    if player:getHandCount() == 0 then
        self:settleRound(playerIdx)
        return true, "获胜！"
    end

    if not player.isAI and player:getHandCount() == 1 then
        self.statusMessage = self.statusMessage .. "（仅剩最后 1 张，已开启自动托管）"
    end

    -- 轮转到下家并自动保存进度
    self.currentTurnIdx = (self.currentTurnIdx % self.playerCount) + 1
    SaveManager.save(self)
    return true, pattern.description
end

-- 玩家选择“不出 (Pass)”
function GameState:passTurn(playerIdx)
    if self.phase ~= GameState.Phase.PLAYING then
        return false, "当前不在出牌阶段"
    end
    if playerIdx ~= self.currentTurnIdx then
        return false, "还没轮到你操作"
    end
    if self.mustDrawBeforePlay then
        return false, "请先点击【摸牌】补充手牌后再出牌"
    end
    if self:isFreeLead() then
        return false, "你是当前领出者，必须出牌，不能选择不出"
    end

    local player = self.players[playerIdx]
    player:clearSelection()
    player.lastAction = "PASS"
    player.lastPlayedCards = {}
    self.passCount = self.passCount + 1
    self.hintIndex = 0

    -- 判断是否其余所有玩家都“要不起 (Pass)”
    if self.passCount >= self.playerCount - 1 then
        local trickWinnerIdx = self.tablePlay.playerIdx

        -- 清空桌面压牌限制，保留其余家 PASS 标签以便直观看到一圈无人接牌
        self.tablePlay = nil
        self.passCount = 0
        for _, p in ipairs(self.players) do
            p.lastPlayedCards = {}
        end

        -- 干瞪眼核心规则：一圈无人接牌回到出牌人时，自动摸 1 张牌补充手牌，随后由该玩家自由出牌
        self.currentTurnIdx = trickWinnerIdx
        self.mustDrawBeforePlay = true
        local _, drawMsg = self:performMandatoryDraw(trickWinnerIdx)
        return true, drawMsg or "无人接牌，已自动摸牌补充"
    else
        self.statusMessage = string.format("%s 选择【不出】", player.name)
        self.currentTurnIdx = (self.currentTurnIdx % self.playerCount) + 1
        SaveManager.save(self)
        self:emitEvent("PASS", {
            playerIdx = playerIdx,
            playerName = player.name,
        })
        return true, "不出"
    end
end

-- 结算本局胜负、春天、积分与自动存档
function GameState:settleRound(winnerIdx)
    self.phase = GameState.Phase.ROUND_OVER
    self.winnerIdx = winnerIdx
    self.dealerIdx = winnerIdx -- 赢家成为下一局庄家
    self.savedActiveRound = nil

    -- 全关与春天判定：除赢家外，统计一张牌都没出过 (playCount == 0) 的玩家数量
    local unplayedCount = 0
    local totalOthers = self.playerCount - 1
    local closedNames = {}
    for idx, p in ipairs(self.players) do
        if idx ~= winnerIdx then
            if p.playCount == 0 then
                unplayedCount = unplayedCount + 1
                table.insert(closedNames, p.name)
            end
        end
    end

    self.isSpring = false
    self.hasClosed = false
    self.closedCount = unplayedCount

    if unplayedCount == totalOthers and totalOthers > 0 then
        -- 春天：除赢家外其余所有玩家均一张牌未出，全员翻 4 倍！
        self.isSpring = true
        self.multiplier = self.multiplier * 4
        table.insert(self.bombLogs, "触发【春天】（其余玩家一张牌未出） 倍数 x4!")
    elseif unplayedCount > 0 then
        -- 全关：部分玩家一张牌未出，仅触发全关的玩家自身翻 2 倍，不影响其他已出牌玩家
        self.hasClosed = true
    end

    -- 个人全关与留王判定（均只涉及触发的玩家自身，不影响其他玩家的倍数，且可与公共倍数及彼此叠加）
    local baseRoundMultiplier = self.multiplier
    local maxRoundMultiplier = baseRoundMultiplier
    local hasJokerPenalty = false
    local jokerPenaltyPlayers = {}

    for idx, p in ipairs(self.players) do
        if idx ~= winnerIdx then
            if not self.isSpring and p.playCount == 0 then
                p.isClosed = true
                p.closedMultiplier = 2
                table.insert(self.bombLogs, string.format("触发【全关】（%s 一张牌未出） 仅该玩家翻 2 倍!", p.name))
            else
                p.isClosed = false
                p.closedMultiplier = 1
            end

            local jokers = {}
            for _, c in ipairs(p.hand) do
                if c.isJoker or c.suit == Card.Suit.JOKER or c.rank == 16 or c.rank == 17 then
                    table.insert(jokers, c)
                end
            end
            p.jokerCount = #jokers
            if #jokers > 0 then
                hasJokerPenalty = true
                table.insert(jokerPenaltyPlayers, p.name)
                local jMult = 2 ^ (#jokers)
                p.jokerMultiplier = jMult
                p.finalMultiplier = baseRoundMultiplier * p.closedMultiplier * jMult
                local jokerNames = {}
                for _, jc in ipairs(jokers) do
                    table.insert(jokerNames, jc:getName())
                end
                table.insert(self.bombLogs, string.format("触发【留王翻倍】（%s 手留%s） 仅该玩家翻 %d 倍 (个人结算 x%d)!",
                    p.name, table.concat(jokerNames, "、"), jMult, p.finalMultiplier))
            else
                p.jokerMultiplier = 1
                p.finalMultiplier = baseRoundMultiplier * p.closedMultiplier
            end
            if p.finalMultiplier > maxRoundMultiplier then
                maxRoundMultiplier = p.finalMultiplier
            end
        end
    end

    self.maxRoundMultiplier = maxRoundMultiplier

    -- 计算各家输赢分数（每位输家严格按自身的 finalMultiplier 结算，互不影响）
    local totalWinScore = 0
    for idx, p in ipairs(self.players) do
        if idx ~= winnerIdx then
            local remain = p:getHandCount()
            local pMult = p.finalMultiplier or baseRoundMultiplier
            local penalty = remain * self.baseScore * pMult
            p.roundDeltaScore = -penalty
            p.score = p.score - penalty
            totalWinScore = totalWinScore + penalty
        end
    end

    local winner = self.players[winnerIdx]
    winner.roundDeltaScore = totalWinScore
    winner.score = winner.score + totalWinScore
    winner.finalMultiplier = maxRoundMultiplier

    -- 破产保护补助：若有人积分 <= 0，自动补充 500 分以便无限接着玩
    for _, p in ipairs(self.players) do
        if p.score <= 0 then
            p.score = p.score + 500
            table.insert(self.bombLogs, string.format("%s 触发破产补助 +500 积分，可继续畅玩!", p.name))
        end
    end

    -- 更新战绩流水与技术指标统计
    if self.statsManager then
        self.statsManager:recordRound(self)
        self.totalRounds = self.statsManager.career.totalRounds or ((self.totalRounds or 0) + 1)
        self.humanWins = self.statsManager.career.totalWins or self.humanWins
        self.maxMultiplier = self.statsManager.career.maxMultiplier or self.maxMultiplier
    else
        self.totalRounds = (self.totalRounds or 0) + 1
        if winnerIdx == 1 then
            self.humanWins = (self.humanWins or 0) + 1
        end
        if maxRoundMultiplier > (self.maxMultiplier or 1) then
            self.maxMultiplier = maxRoundMultiplier
        end
    end
    self.phase = GameState.Phase.ROUND_OVER

    local specialText = ""
    if self.isSpring then
        specialText = "【春天4倍】"
    elseif self.hasClosed then
        specialText = "【全关翻倍】"
    end
    if hasJokerPenalty then
        specialText = specialText .. "【留王翻倍】"
    end
    self.statusMessage = string.format("第 %d 局结束！%s 获胜 %s（公共倍数 x%d，最高个人倍数 x%d，赢得 +%d 分）",
        self.roundNumber, winner.name, specialText, self.multiplier, maxRoundMultiplier, totalWinScore)

    -- 立即持久化存档
    SaveManager.save(self)

    self:emitEvent("ROUND_OVER", {
        winnerIdx = winnerIdx,
        winnerName = winner.name,
        isSpring = self.isSpring,
        hasClosed = self.hasClosed,
        hasJokerPenalty = hasJokerPenalty,
        closedNamesText = table.concat(closedNames, "、"),
        jokerNamesText = table.concat(jokerPenaltyPlayers, "、"),
        multiplier = self.multiplier,
        maxRoundMultiplier = maxRoundMultiplier,
        isSeriesCompleted = (self.phase == GameState.Phase.SERIES_OVER),
        players = self.players,
    })
end

-- 真人玩家点击“提示”按钮：自动在手牌中勾选一组能压过上家的牌
function GameState:triggerHint()
    if self.mustDrawBeforePlay then
        return false, "一圈无人接牌，请先点击【摸牌】补充手牌后再出牌！"
    end
    local human = self:getHumanPlayer()
    if not human then return false, "无玩家" end

    local targetPattern = self.tablePlay and self.tablePlay.pattern or nil
    local validMoves = CardAI.findAllValidMoves(human.hand, targetPattern)
    if #validMoves == 0 then
        human:clearSelection()
        return false, "没有能压过上家的牌，建议点击【不出】"
    end

    self.hintIndex = (self.hintIndex % #validMoves) + 1
    local chosenMove = validMoves[self.hintIndex]
    human:setSelectedCards(chosenMove)

    local pat = CardPattern.analyze(chosenMove, targetPattern)
    return true, "提示：" .. pat.description
end

-- 执行当前回合 AI 的行动
function GameState:executeAITurn()
    if self.phase ~= GameState.Phase.PLAYING then
        return
    end
    local current = self:getCurrentPlayer()
    if not current or not current.isAI then
        return
    end

    -- 如果一圈无人接牌回到该 AI，必须先执行“摸牌”步骤，不能直接接着出牌
    if self.mustDrawBeforePlay then
        self:performMandatoryDraw(self.currentTurnIdx)
        return
    end

    local targetPattern = self.tablePlay and self.tablePlay.pattern or nil
    local minOpponent = self:getMinOpponentHandCount(self.currentTurnIdx)

    local hasJoker = false
    for _, c in ipairs(current.hand) do
        if c.isJoker then
            hasJoker = true
            break
        end
    end

    local aiContext = {
        minOpponentCards = minOpponent,
        tracker = self.cardTracker,
        isShutoutRisk = (current.playCount == 0 and minOpponent <= 3),
        hasJokerDumpUrgency = (hasJoker and minOpponent <= 2),
    }

    local move = CardAI.decideMove(current, targetPattern, aiContext)

    if move and #move > 0 then
        self:playCards(self.currentTurnIdx, move)
    else
        self:passTurn(self.currentTurnIdx)
    end
end

-- 判断指定玩家当前是否处于“仅剩最后一张牌”自动托管状态
function GameState:isPlayerAutoTrust(playerIdx)
    if self.phase ~= GameState.Phase.PLAYING then
        return false
    end
    local p = self.players[playerIdx or 1]
    if not p then
        return false
    end
    return p:getHandCount() == 1
end

-- 执行“只剩最后一张牌”时的自动托管回合（能压则自动打出获胜，不能压则自动过牌）
function GameState:executeLastCardAutoTurn(playerIdx)
    if self.phase ~= GameState.Phase.PLAYING then
        return false, "当前不在对局阶段"
    end
    playerIdx = playerIdx or self.currentTurnIdx
    if playerIdx ~= self.currentTurnIdx then
        return false, "还没轮到该玩家行动"
    end

    local player = self.players[playerIdx]
    if not player or player:getHandCount() ~= 1 then
        return false, "当前并非仅剩最后1张牌"
    end

    -- 若一圈无人接牌回到该玩家，先自动执行摸牌补充（摸牌后变为2张，自动退出单张托管由玩家自由出牌）
    if self.mustDrawBeforePlay then
        return self:performMandatoryDraw(playerIdx)
    end

    local lastCard = player.hand[1]
    local targetPattern = self.tablePlay and self.tablePlay.pattern or nil
    local canBeat = CardPattern.canBeat({ lastCard }, targetPattern)

    if canBeat then
        return self:playCards(playerIdx, { lastCard })
    elseif not self:isFreeLead() then
        local ok, msg = self:passTurn(playerIdx)
        if ok and self.tablePlay ~= nil then
            self.statusMessage = string.format("%s 剩最后 1 张牌【自动托管】：无法压牌，已自动选择【不出】", player.name)
        end
        return ok, msg
    else
        -- 极端兜底：自由领出且唯一手牌为单张大小王（王不可单出），自动摸1张牌配牌
        return self:performMandatoryDraw(playerIdx)
    end
end

-- 处理回合思考超时：自动过牌或替出
function GameState:handleTurnTimeout(playerIdx)
    if self.phase ~= GameState.Phase.PLAYING then
        return false, "当前不在对局中"
    end
    if playerIdx ~= self.currentTurnIdx then
        return false, "未轮到该玩家操作"
    end

    local player = self.players[playerIdx]
    if not player then
        return false, "玩家不存在"
    end

    -- 1. 若处于必须摸牌状态，超时自动完成摸牌
    if self.mustDrawBeforePlay then
        self.statusMessage = string.format("%s 思考超时，已自动摸牌", player.name)
        return self:performMandatoryDraw(playerIdx)
    end

    -- 2. 若当前桌面有待压牌，超时自动过牌 (不出)
    if not self:isFreeLead() then
        local ok, msg = self:passTurn(playerIdx)
        if ok then
            self.statusMessage = string.format("%s 思考超时，已自动选择【不出】", player.name)
            self:emitEvent("TIMEOUT_ACTION", {
                playerIdx = playerIdx,
                playerName = player.name,
                action = "PASS",
            })
        end
        return ok, msg
    end

    -- 3. 若为自由领出位（不能过牌），调用 AI 策略智能替玩家打出一手牌
    local minOpponent = 99
    for i, p in ipairs(self.players) do
        if i ~= playerIdx and p:getHandCount() < minOpponent then
            minOpponent = p:getHandCount()
        end
    end

    local hasJoker = false
    for _, c in ipairs(player.hand) do
        if c.isJoker then
            hasJoker = true
            break
        end
    end

    local aiContext = {
        minOpponentCards = minOpponent,
        tracker = self.cardTracker,
        isShutoutRisk = (player.playCount == 0 and minOpponent <= 3),
        hasJokerDumpUrgency = (hasJoker and minOpponent <= 2),
    }

    local decision = CardAI.decideMove(player, nil, aiContext)
    if decision and #decision > 0 then
        local ok, msg = self:playCards(playerIdx, decision)
        if ok then
            self.statusMessage = string.format("%s 思考超时，已智能替出【%s】", player.name, msg or "牌型")
            self:emitEvent("TIMEOUT_ACTION", {
                playerIdx = playerIdx,
                playerName = player.name,
                action = "PLAY",
                cards = decision,
            })
        end
        return ok, msg
    end

    -- 极端保底：自由领出但 AI 未返回有效牌型（例如手牌仅有单张大小王），自动摸牌
    return self:performMandatoryDraw(playerIdx)
end

-- 获取当前局数描述（如 "第 3 局"）
function GameState:getRoundProgressText()
    return string.format("第 %d 局", self.roundNumber or 1)
end

function GameState:getSeriesProgressText()
    return self:getRoundProgressText()
end

return GameState
