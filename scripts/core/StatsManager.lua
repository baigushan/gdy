-- scripts/core/StatsManager.lua
-- 干瞪眼战绩与数据统计管理器：负责历史对局流水追踪与生涯技术指标统计

local StatsManager = {}
StatsManager.__index = StatsManager

local MAX_HISTORY_COUNT = 20

function StatsManager.new()
    local self = setmetatable({}, StatsManager)

    -- 生涯聚合统计
    self.career = {
        totalRounds = 0,
        totalWins = 0,
        currentStreak = 0,
        maxStreak = 0,
        maxWinScore = 0,
        maxMultiplier = 1,
        bombsCount = {
            rocket = 0,
            bomb4 = 0,
            bomb3 = 0,
        },
        specialsCount = {
            spring = 0,
            shutout = 0,
            jokerPenalty = 0,
        },
        byPlayerCount = {
            ["2"] = { rounds = 0, wins = 0 },
            ["3"] = { rounds = 0, wins = 0 },
            ["4"] = { rounds = 0, wins = 0 },
        },
    }

    -- 历史对局流水列表（先进先出，保留最近 MAX_HISTORY_COUNT 局）
    self.history = {}

    return self
end

-- 获取胜率字符串（如 "65.5%"）
function StatsManager:getWinRateText()
    local total = self.career.totalRounds or 0
    if total <= 0 then
        return "0.0%"
    end
    local wins = self.career.totalWins or 0
    local rate = (wins / total) * 100
    return string.format("%.1f%%", rate)
end

-- 记录炸弹触发（由 GameState:playCards 触发时调用）
function StatsManager:recordBomb(patternType)
    if not patternType then return end
    local CardPattern = require("core/CardPattern")
    if patternType == CardPattern.Type.ROCKET then
        self.career.bombsCount.rocket = (self.career.bombsCount.rocket or 0) + 1
    elseif patternType == CardPattern.Type.BOMB_4 then
        self.career.bombsCount.bomb4 = (self.career.bombsCount.bomb4 or 0) + 1
    elseif patternType == CardPattern.Type.BOMB_3 then
        self.career.bombsCount.bomb3 = (self.career.bombsCount.bomb3 or 0) + 1
    end
end

-- 记录一局对局结束的数据流水与指标聚合
function StatsManager:recordRound(gameState)
    if not gameState or not gameState.winnerIdx then return end

    local winner = gameState.players[gameState.winnerIdx]
    local isHumanWin = (gameState.winnerIdx == 1)
    local pCountKey = tostring(gameState.playerCount)

    -- 1. 更新生涯汇总
    self.career.totalRounds = (self.career.totalRounds or 0) + 1
    if not self.career.byPlayerCount[pCountKey] then
        self.career.byPlayerCount[pCountKey] = { rounds = 0, wins = 0 }
    end
    self.career.byPlayerCount[pCountKey].rounds = self.career.byPlayerCount[pCountKey].rounds + 1

    if isHumanWin then
        self.career.totalWins = (self.career.totalWins or 0) + 1
        self.career.byPlayerCount[pCountKey].wins = self.career.byPlayerCount[pCountKey].wins + 1
        self.career.currentStreak = (self.career.currentStreak or 0) + 1
        if self.career.currentStreak > (self.career.maxStreak or 0) then
            self.career.maxStreak = self.career.currentStreak
        end
        local winScore = winner and winner.roundDeltaScore or 0
        if winScore > (self.career.maxWinScore or 0) then
            self.career.maxWinScore = winScore
        end
    else
        self.career.currentStreak = 0
    end

    local maxRoundMultiplier = gameState.maxRoundMultiplier or gameState.multiplier or 1
    if maxRoundMultiplier > (self.career.maxMultiplier or 1) then
        self.career.maxMultiplier = maxRoundMultiplier
    end

    if gameState.isSpring then
        self.career.specialsCount.spring = (self.career.specialsCount.spring or 0) + 1
    end
    if gameState.hasClosed then
        self.career.specialsCount.shutout = (self.career.specialsCount.shutout or 0) + 1
    end

    local hasJokerPenaltyInRound = false
    local playerSnapshots = {}
    for idx, p in ipairs(gameState.players) do
        local remainHand = {}
        for _, c in ipairs(p.hand) do
            table.insert(remainHand, c:getName())
        end
        if p.jokerMultiplier and p.jokerMultiplier > 1 then
            hasJokerPenaltyInRound = true
        end

        table.insert(playerSnapshots, {
            idx = idx,
            name = p.name,
            isAI = p.isAI,
            isDealer = p.isDealer,
            isWinner = (idx == gameState.winnerIdx),
            deltaScore = p.roundDeltaScore or 0,
            finalScore = p.score,
            remainCount = p:getHandCount(),
            remainHand = remainHand,
            finalMultiplier = p.finalMultiplier or gameState.multiplier or 1,
            isClosed = p.isClosed or false,
            jokerMultiplier = p.jokerMultiplier or 1,
        })
    end

    if hasJokerPenaltyInRound then
        self.career.specialsCount.jokerPenalty = (self.career.specialsCount.jokerPenalty or 0) + 1
    end

    -- 2. 构造历史记录条目
    local historyItem = {
        roundNumber = gameState.roundNumber or 1,
        time = os.date("%H:%M:%S"),
        playerCount = gameState.playerCount,
        winnerIdx = gameState.winnerIdx,
        winnerName = winner and winner.name or "未知",
        isHumanWin = isHumanWin,
        multiplier = gameState.multiplier or 1,
        maxMultiplier = maxRoundMultiplier,
        isSpring = gameState.isSpring or false,
        hasClosed = gameState.hasClosed or false,
        hasJokerPenalty = hasJokerPenaltyInRound,
        players = playerSnapshots,
    }

    -- 头部插入历史（最新的在最前）
    table.insert(self.history, 1, historyItem)
    while #self.history > MAX_HISTORY_COUNT do
        table.remove(self.history)
    end

    -- 对局历史记录完成
end

-- 清空重置所有战绩与历史
function StatsManager:resetStats()
    self.career = {
        totalRounds = 0,
        totalWins = 0,
        currentStreak = 0,
        maxStreak = 0,
        maxWinScore = 0,
        maxMultiplier = 1,
        bombsCount = { rocket = 0, bomb4 = 0, bomb3 = 0 },
        specialsCount = { spring = 0, shutout = 0, jokerPenalty = 0 },
        byPlayerCount = {
            ["2"] = { rounds = 0, wins = 0 },
            ["3"] = { rounds = 0, wins = 0 },
            ["4"] = { rounds = 0, wins = 0 },
        },
    }
    self.history = {}
end

-- 序列化为表数据
function StatsManager:serialize()
    return {
        career = self.career,
        history = self.history,
    }
end

-- 反序列化恢复
function StatsManager:deserialize(data)
    if type(data) ~= "table" then return end

    if type(data.career) == "table" then
        local c = data.career
        self.career.totalRounds = tonumber(c.totalRounds) or 0
        self.career.totalWins = tonumber(c.totalWins) or 0
        self.career.currentStreak = tonumber(c.currentStreak) or 0
        self.career.maxStreak = tonumber(c.maxStreak) or 0
        self.career.maxWinScore = tonumber(c.maxWinScore) or 0
        self.career.maxMultiplier = tonumber(c.maxMultiplier) or 1

        if type(c.bombsCount) == "table" then
            self.career.bombsCount.rocket = tonumber(c.bombsCount.rocket) or 0
            self.career.bombsCount.bomb4 = tonumber(c.bombsCount.bomb4) or 0
            self.career.bombsCount.bomb3 = tonumber(c.bombsCount.bomb3) or 0
        end

        if type(c.specialsCount) == "table" then
            self.career.specialsCount.spring = tonumber(c.specialsCount.spring) or 0
            self.career.specialsCount.shutout = tonumber(c.specialsCount.shutout) or 0
            self.career.specialsCount.jokerPenalty = tonumber(c.specialsCount.jokerPenalty) or 0
        end

        if type(c.byPlayerCount) == "table" then
            for k, v in pairs(c.byPlayerCount) do
                if type(v) == "table" then
                    self.career.byPlayerCount[tostring(k)] = {
                        rounds = tonumber(v.rounds) or 0,
                        wins = tonumber(v.wins) or 0,
                    }
                end
            end
        end
    end

    if type(data.history) == "table" then
        self.history = {}
        for _, item in ipairs(data.history) do
            if type(item) == "table" then
                table.insert(self.history, item)
            end
        end
    end
end

return StatsManager
