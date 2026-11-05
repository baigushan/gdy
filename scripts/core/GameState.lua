-- scripts/core/GameState.lua
-- 干瞪眼核心对局状态机：管理2~4人流程、发牌、压牌、无人接牌摸牌、补牌、炸弹翻倍与春天结算

local Deck = require("core/Deck")
local Player = require("core/Player")
local CardPattern = require("core/CardPattern")
local CardAI = require("ai/CardAI")

local GameState = {}
GameState.__index = GameState

GameState.Phase = {
    MENU = "MENU",             -- 开局人数选择菜单
    PLAYING = "PLAYING",       -- 对局进行中
    ROUND_OVER = "ROUND_OVER", -- 本局结算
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
    self.multiplier = 1        -- 当前倍数
    self.bombCount = 0         -- 本局炸弹总数
    self.bombLogs = {}         -- 炸弹与翻倍记录
    self.isSpring = false      -- 是否触发春天
    self.winnerIdx = nil       -- 本局获胜者
    self.statusMessage = ""    -- 桌面中央状态播报
    self.hintIndex = 0         -- 玩家点击提示的轮询索引
    self.replenishCount = 0    -- 补牌副数计数
    return self
end

-- 初始化指定人数的玩家列表 (2~4人，1号为真人玩家，其余为AI)
function GameState:setupPlayers(count)
    self.playerCount = math.max(2, math.min(4, count or 3))
    self.players = {}
    table.insert(self.players, Player.new(1, "你 (玩家)", false))
    for i = 2, self.playerCount do
        table.insert(self.players, Player.new(i, AI_NAMES[i - 1] or ("电脑" .. i), true))
    end
    self.dealerIdx = 1
end

-- 开始新一局
function GameState:startNewRound()
    if #self.players == 0 then
        self:setupPlayers(self.playerCount)
    end

    self.deck = Deck.new()
    self.phase = GameState.Phase.PLAYING
    self.tablePlay = nil
    self.passCount = 0
    self.multiplier = 1
    self.bombCount = 0
    self.bombLogs = {}
    self.isSpring = false
    self.winnerIdx = nil
    self.hintIndex = 0
    self.replenishCount = 0

    -- 发牌：庄家 6 张，闲家 5 张
    for idx, p in ipairs(self.players) do
        local isDealer = (idx == self.dealerIdx)
        p:resetForNewRound(isDealer)
        local cardCount = isDealer and 6 or 5
        local dealt = self.deck:deal(cardCount)
        p:addCards(dealt)
    end

    self.currentTurnIdx = self.dealerIdx
    local dealer = self.players[self.dealerIdx]
    self.statusMessage = string.format("新局开始！%s 坐庄（6张牌），请先出牌", dealer.name)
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

-- 内部：带自动补牌检测的摸牌
function GameState:drawCardForPlayer(player)
    local beforeGen = self.deck.deckGeneration
    local card = self.deck:drawOne()
    player:addCards(card)
    player.lastAction = "DRAW"
    if self.deck.deckGeneration > beforeGen then
        self.replenishCount = self.replenishCount + 1
        return card, true -- 触发了自动补入新的一副牌
    end
    return card, false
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

    -- 记录桌面当前最大牌
    self.tablePlay = {
        playerIdx = playerIdx,
        playerName = player.name,
        cards = cards,
        pattern = pattern,
    }
    self.passCount = 0
    self.hintIndex = 0

    -- 清除其他玩家的 PASS 标签以便视觉清晰
    for idx, p in ipairs(self.players) do
        if idx ~= playerIdx and p.lastAction == "DRAW" then
            p.lastAction = ""
        end
    end

    -- 炸弹翻倍处理
    if pattern.isBomb then
        self.bombCount = self.bombCount + 1
        self.multiplier = self.multiplier * pattern.multiplier
        local logItem = string.format("%s 打出【%s】 倍数 x%d!", player.name, pattern.description, pattern.multiplier)
        table.insert(self.bombLogs, logItem)
        self.statusMessage = logItem
    else
        self.statusMessage = string.format("%s 打出：%s", player.name, pattern.description)
    end

    -- 检查是否出完手牌获胜
    if player:getHandCount() == 0 then
        self:settleRound(playerIdx)
        return true, "获胜！"
    end

    -- 轮转到下家
    self.currentTurnIdx = (self.currentTurnIdx % self.playerCount) + 1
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
        local trickWinner = self.players[trickWinnerIdx]

        -- 清空桌面压牌限制
        self.tablePlay = nil
        self.passCount = 0
        for _, p in ipairs(self.players) do
            p.lastAction = ""
            p.lastPlayedCards = {}
        end

        -- 干瞪眼核心规则：一圈无人接牌，最后出牌者摸一张牌，随后自由出任意牌型
        local drawnCard, replenished = self:drawCardForPlayer(trickWinner)
        self.currentTurnIdx = trickWinnerIdx

        if replenished then
            self.statusMessage = string.format("无人接牌！牌堆摸空已自动补入一副新牌，%s 摸1张牌后自由出牌", trickWinner.name)
        else
            self.statusMessage = string.format("一圈无人接牌！%s 摸 1 张牌并获得自由出牌权", trickWinner.name)
        end
        return true, "无人接牌，摸牌继续"
    else
        self.statusMessage = string.format("%s 选择【不出】", player.name)
        self.currentTurnIdx = (self.currentTurnIdx % self.playerCount) + 1
        return true, "不出"
    end
end

-- 结算本局胜负、春天与积分
function GameState:settleRound(winnerIdx)
    self.phase = GameState.Phase.ROUND_OVER
    self.winnerIdx = winnerIdx
    self.dealerIdx = winnerIdx -- 赢家成为下一局庄家

    -- 春天判定：除赢家外，其他所有玩家本局一张牌都没出过 (playCount == 0)
    local othersPlayedAny = false
    for idx, p in ipairs(self.players) do
        if idx ~= winnerIdx and p.playCount > 0 then
            othersPlayedAny = true
            break
        end
    end

    if not othersPlayedAny then
        self.isSpring = true
        self.multiplier = self.multiplier * 2
        table.insert(self.bombLogs, "触发【春天】（其余玩家未出一张牌） 倍数 x2!")
    end

    -- 计算各家输赢分数
    -- 规则：输家按剩余手牌张数 × 底分 × 总倍数扣分（若某输家1张牌都没出过但全场未触发全局春天，也可单家闷牌或统一按剩余牌算）
    local totalWinScore = 0
    for idx, p in ipairs(self.players) do
        if idx ~= winnerIdx then
            local remain = p:getHandCount()
            local penalty = remain * self.baseScore * self.multiplier
            p.roundDeltaScore = -penalty
            p.score = p.score - penalty
            totalWinScore = totalWinScore + penalty
        end
    end

    local winner = self.players[winnerIdx]
    winner.roundDeltaScore = totalWinScore
    winner.score = winner.score + totalWinScore

    local springText = self.isSpring and "【春天翻倍】" or ""
    self.statusMessage = string.format("本局结束！%s 获胜 %s（总倍数 x%d，赢得 +%d 分）", winner.name, springText, self.multiplier, totalWinScore)
end

-- 真人玩家点击“提示”按钮：自动在手牌中勾选一组能压过上家的牌
function GameState:triggerHint()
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

    local targetPattern = self.tablePlay and self.tablePlay.pattern or nil
    local minOpponent = self:getMinOpponentHandCount(self.currentTurnIdx)
    local move = CardAI.decideMove(current, targetPattern, minOpponent)

    if move and #move > 0 then
        self:playCards(self.currentTurnIdx, move)
    else
        self:passTurn(self.currentTurnIdx)
    end
end

return GameState
