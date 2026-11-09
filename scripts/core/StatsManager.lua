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

    -- 全服常驻榜单玩家库（真实玩家段位梯队，杜绝AI参与）
    -- 仅真实玩家参与积分排行，AI坚决不参与
    self.leaderboard = {
        ["牌圣玩家"] = { name = "牌圣玩家", isAI = false, score = 1000, rounds = 0, wins = 0, maxWinGain = 0 },
    }
    self.cloudRankItems = nil
    self.cloudNicknames = nil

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

    -- 3. 更新全服选手积分排行榜数据（⚠️ 明确规则：仅真实玩家参与积分排行，AI电脑坚决不参与）
    if not self.leaderboard then
        self.leaderboard = {}
    end
    for idx, p in ipairs(gameState.players) do
        if not p.isAI then
            local pName = p.name or "牌圣玩家"
            local entry = self.leaderboard[pName]
            if not entry then
                entry = {
                    name = pName,
                    isAI = false,
                    score = p.score,
                    rounds = 0,
                    wins = 0,
                    maxWinGain = 0,
                }
                self.leaderboard[pName] = entry
            end
            entry.name = pName
            entry.score = p.score
            entry.rounds = (entry.rounds or 0) + 1
            if idx == gameState.winnerIdx then
                entry.wins = (entry.wins or 0) + 1
            end
            local delta = p.roundDeltaScore or 0
            if delta > (entry.maxWinGain or 0) then
                entry.maxWinGain = delta
            end
        end
    end
end

-- 玩家自定义修改昵称时，同步迁移更新排行榜条目
function StatsManager:updatePlayerName(oldName, newName)
    if not newName or newName == "" or oldName == newName then return end
    self.leaderboard = self.leaderboard or {}
    local oldEntry = self.leaderboard[oldName]
    if oldEntry then
        oldEntry.name = newName
        self.leaderboard[newName] = oldEntry
        self.leaderboard[oldName] = nil
    else
        self.leaderboard[newName] = {
            name = newName,
            isAI = false,
            score = 1000,
            rounds = self.career and self.career.totalRounds or 0,
            wins = self.career and self.career.totalWins or 0,
            maxWinGain = self.career and self.career.maxWinScore or 0,
        }
    end
end

-- 检测全服范围内是否存在重复玩家姓名（严格排重，禁止与全服其他真实玩家重名）
function StatsManager:isPlayerNameTaken(candidateName, currentUserId, currentName)
    if not candidateName or type(candidateName) ~= "string" then
        return false, nil
    end
    local target = candidateName:match("^%s*(.-)%s*$")
    if not target or target == "" then
        return false, nil
    end

    local myUid = currentUserId or (clientCloud and clientCloud.userId) or (GetUserId and GetUserId())
    local myUidStr = myUid and tostring(myUid) or nil
    local myCurrName = currentName and currentName:match("^%s*(.-)%s*$")

    -- 当前玩家自身已使用的名称不视为冲突
    if myCurrName and (target == myCurrName or target:lower() == myCurrName:lower()) then
        return false, nil
    end

    -- 1. 遍历当前已解析全服天梯真实玩家列表进行比对
    local list = self:getLeaderboardList(currentName)
    for _, item in ipairs(list) do
        local isSelf = item.isMe == true
        if not isSelf and myUidStr and item.userId and tostring(item.userId) == myUidStr then
            isSelf = true
        end

        if not isSelf and item.name then
            local existing = item.name:match("^%s*(.-)%s*$")
            if existing and (existing == target or existing:lower() == target:lower()) then
                return true, string.format("【%s】已被全服其他玩家使用", target)
            end
        end
    end

    -- 2. 检索云端原始排行条目中的用户数据
    if self.cloudRankItems and #self.cloudRankItems > 0 then
        for _, it in ipairs(self.cloudRankItems) do
            local cloudUid = it.userId or it.player
            local isSelf = (myUidStr and cloudUid and tostring(cloudUid) == myUidStr)
            if not isSelf then
                local profileData = (it.score and it.score.profile) or {}
                local customName = (it.score and it.score.player_custom_name) or profileData.name
                local tapNick = self.cloudNicknames and cloudUid and self.cloudNicknames[cloudUid]
                local candList = { customName, tapNick }
                for _, n in ipairs(candList) do
                    if n and type(n) == "string" then
                        local trimmedN = n:match("^%s*(.-)%s*$")
                        if trimmedN and (trimmedN == target or trimmedN:lower() == target:lower()) then
                            return true, string.format("【%s】已被全服其他玩家使用", target)
                        end
                    end
                end
            end
        end
    end

    -- 3. 检索本地缓存中的其他玩家条目
    if self.leaderboard then
        for k, v in pairs(self.leaderboard) do
            local isSelf = (myCurrName and (k == myCurrName or (v.name and v.name == myCurrName)))
            if not isSelf and v.name then
                local existing = v.name:match("^%s*(.-)%s*$")
                if existing and (existing == target or existing:lower() == target:lower()) then
                    return true, string.format("【%s】已被全服其他玩家使用", target)
                end
            end
        end
    end

    return false, nil
end

-- 异步从 clientCloud 拉取全服天梯排行榜与玩家昵称
function StatsManager:fetchCloudLeaderboard(callback)
    if not (clientCloud and clientCloud.GetRankList) then
        if callback then callback(false) end
        return
    end

    pcall(function()
        clientCloud:GetRankList("high_score", 0, 50, {
            ok = function(rankList)
                if rankList and type(rankList) == "table" and #rankList > 0 then
                    self.cloudRankItems = rankList
                    local userIds = {}
                    for _, it in ipairs(rankList) do
                        if it.userId then table.insert(userIds, it.userId) end
                    end
                    if #userIds > 0 and GetUserNickname then
                        pcall(function()
                            GetUserNickname({
                                userIds = userIds,
                                onSuccess = function(nicknames)
                                    self.cloudNicknames = {}
                                    for _, info in ipairs(nicknames) do
                                        self.cloudNicknames[info.userId] = info.nickname
                                    end
                                    if callback then callback(true) end
                                end,
                                onError = function()
                                    if callback then callback(true) end
                                end
                            })
                        end)
                    else
                        if callback then callback(true) end
                    end
                else
                    if callback then callback(false) end
                end
            end,
            error = function()
                if callback then callback(false) end
            end
        }, "profile")
    end)
end

-- 获取全服玩家天梯积分排行榜（100% 真实全服玩家数据，杜绝任何虚假机器人/占位数据）
function StatsManager:getLeaderboardList(currentPlayerName)
    local pName = currentPlayerName or "牌圣玩家"
    local myEntry = self.leaderboard and self.leaderboard[pName]
    if not myEntry and self.leaderboard then
        for _, v in pairs(self.leaderboard) do
            if not v.isAI then
                myEntry = v
                pName = v.name or pName
                break
            end
        end
    end

    local myScore = (myEntry and myEntry.score) or 1000
    local myRounds = (myEntry and myEntry.rounds) or (self.career and self.career.totalRounds) or 0
    local myWins = (myEntry and myEntry.wins) or (self.career and self.career.totalWins) or 0
    local myMaxGain = (myEntry and myEntry.maxWinGain) or (self.career and self.career.maxWinScore) or 0

    local myUid = (clientCloud and clientCloud.userId) or (GetUserId and GetUserId())

    local list = {}
    local seenKeys = {}
    local foundMeInCloud = false

    -- 1. 解析来自 TapTap clientCloud 官方云端排行榜的真实联机玩家数据
    if self.cloudRankItems and #self.cloudRankItems > 0 then
        for _, it in ipairs(self.cloudRankItems) do
            local cloudUid = it.userId or it.player
            local isMe = (myUid and cloudUid and tostring(cloudUid) == tostring(myUid))
            local cloudScore = (it.iscore and (it.iscore.high_score or it.iscore.score)) or 1000

            -- 优先使用玩家存储在云 Profile 中的自定义名称，其次 TapTap 官方昵称，最后展示用户 ID
            local profileData = (it.score and it.score.profile) or {}
            local customName = (it.score and it.score.player_custom_name) or profileData.name
            local tapNick = self.cloudNicknames and cloudUid and self.cloudNicknames[cloudUid]
            local displayName = (isMe and pName)
                or customName
                or (tapNick and tapNick ~= "" and tapNick)
                or string.format("玩家_%s", tostring(cloudUid):sub(-4))

            local rounds = profileData.rounds or (isMe and myRounds) or 0
            local wins = profileData.wins or (isMe and myWins) or 0
            local winRateText = (rounds > 0) and string.format("%.1f%%", (wins / rounds) * 100) or "--"

            if isMe then
                foundMeInCloud = true
                displayName = pName
                cloudScore = myScore
                rounds = myRounds
                wins = myWins
                winRateText = (rounds > 0) and string.format("%.1f%%", (wins / rounds) * 100) or "0.0%"
            end

            local dedupeKey = cloudUid and tostring(cloudUid) or displayName
            if not seenKeys[dedupeKey] then
                seenKeys[dedupeKey] = true
                table.insert(list, {
                    userId = cloudUid,
                    name = displayName,
                    isMe = isMe,
                    isAI = false,
                    score = cloudScore,
                    rounds = rounds,
                    wins = wins,
                    winRateText = winRateText,
                    maxWinGain = profileData.maxWinGain or 0,
                })
            end
        end
    end

    -- 2. 若云端列表中尚未索引到当前真实玩家，加入当前真实玩家
    if not foundMeInCloud then
        local myDedupeKey = myUid and tostring(myUid) or pName
        if not seenKeys[myDedupeKey] then
            seenKeys[myDedupeKey] = true
            table.insert(list, {
                userId = myUid,
                name = pName,
                isMe = true,
                isAI = false,
                score = myScore,
                rounds = myRounds,
                wins = myWins,
                winRateText = (myRounds > 0) and string.format("%.1f%%", (myWins / myRounds) * 100) or "0.0%",
                maxWinGain = myMaxGain,
            })
        end
    end

    -- 3. 严格按真实积分降序排序（积分高者在前）
    table.sort(list, function(a, b)
        if a.score ~= b.score then
            return a.score > b.score
        end
        if a.wins ~= b.wins then
            return a.wins > b.wins
        end
        return a.rounds > b.rounds
    end)

    local myRank = 1
    for rank, item in ipairs(list) do
        item.rank = rank
        if item.isMe then
            myRank = rank
        end
    end

    local myRankInfo = {
        rank = myRank,
        total = #list,
        name = pName,
        score = myScore,
        rounds = myRounds,
        wins = myWins,
    }

    return list, myRankInfo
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
    local myName = "牌圣玩家"
    if self.leaderboard then
        for k, v in pairs(self.leaderboard) do
            if not v.isAI then
                myName = v.name or k
                break
            end
        end
    end
    self.leaderboard = {
        [myName] = { name = myName, isAI = false, score = 1000, rounds = 0, wins = 0, maxWinGain = 0 },
    }
    self.history = {}
end

-- 序列化为表数据
function StatsManager:serialize()
    return {
        career = self.career,
        history = self.history,
        leaderboard = self.leaderboard,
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

    if type(data.leaderboard) == "table" then
        self.leaderboard = {}
        for k, v in pairs(data.leaderboard) do
            -- 仅保留真人玩家，历史存档中的AI条目一律剔除
            if type(v) == "table" and not (v.isAI == true) then
                local pName = v.name or tostring(k)
                if pName == "你 (玩家)" then
                    pName = "牌圣玩家"
                end
                self.leaderboard[pName] = {
                    name = pName,
                    isAI = false,
                    score = tonumber(v.score) or 1000,
                    rounds = tonumber(v.rounds) or 0,
                    wins = tonumber(v.wins) or 0,
                    maxWinGain = tonumber(v.maxWinGain) or 0,
                }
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
