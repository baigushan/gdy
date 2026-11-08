-- scripts/ai/CardAI.lua
-- 干瞪眼高智商 AI 决策与玩家出牌提示系统：包含记牌器推算、控顶防守、破全关与王牌排雷防守算法

local CardPattern = require("core/CardPattern")

local CardAI = {}

-- 辅助：将手牌按普通牌点数分组，并分离大小王
local function groupHand(hand)
    local byRank = {}
    local jokers = {}
    for _, c in ipairs(hand) do
        if c.isJoker then
            table.insert(jokers, c)
        else
            if not byRank[c.rank] then
                byRank[c.rank] = {}
            end
            table.insert(byRank[c.rank], c)
        end
    end
    return byRank, jokers
end

-- 解析上下文参数（兼容纯数字 minOpponentCards 或结构化 context 表）
local function normalizeContext(ctxOrMin)
    if type(ctxOrMin) == "table" then
        return {
            minOpponentCards = ctxOrMin.minOpponentCards or 99,
            tracker = ctxOrMin.tracker,
            isShutoutRisk = ctxOrMin.isShutoutRisk or false,
            isNextOpponentSingle = ctxOrMin.isNextOpponentSingle or false,
            hasJokerDumpUrgency = ctxOrMin.hasJokerDumpUrgency or false,
        }
    elseif type(ctxOrMin) == "number" then
        return {
            minOpponentCards = ctxOrMin,
            tracker = nil,
            isShutoutRisk = false,
            isNextOpponentSingle = false,
            hasJokerDumpUrgency = false,
        }
    else
        return {
            minOpponentCards = 99,
            tracker = nil,
            isShutoutRisk = false,
            isNextOpponentSingle = false,
            hasJokerDumpUrgency = false,
        }
    end
end

-- 查找手牌中所有能压过 targetPattern 的合法出牌组合
-- 返回候选列表，每项为 Card 数组，按推荐优先级排列
function CardAI.findAllValidMoves(hand, targetPattern, context)
    local moves = {}
    if not hand or #hand == 0 then
        return moves
    end

    local ctx = normalizeContext(context)
    local byRank, jokers = groupHand(hand)

    -- 如果当前是自由出牌 (targetPattern == nil)
    if not targetPattern or targetPattern.type == CardPattern.Type.INVALID then
        return CardAI.findLeadMoves(hand, byRank, jokers, ctx)
    end

    local tType = targetPattern.type

    -- 1. 尝试用同牌型且点数正好大 1 点的普通牌（以及通压的 2 / 对2）压牌
    if tType == CardPattern.Type.SINGLE then
        local reqRank = targetPattern.mainRank + 1
        if reqRank <= 15 and byRank[reqRank] and #byRank[reqRank] >= 1 then
            table.insert(moves, { byRank[reqRank][1] })
        end
        -- 单张 2 可压任意 3~K (rank < 14)
        if targetPattern.mainRank < 14 and byRank[15] and #byRank[15] >= 1 then
            table.insert(moves, { byRank[15][1] })
        end

    elseif tType == CardPattern.Type.PAIR then
        local reqRank = targetPattern.mainRank + 1
        if reqRank <= 15 then
            if byRank[reqRank] and #byRank[reqRank] >= 2 then
                table.insert(moves, { byRank[reqRank][1], byRank[reqRank][2] })
            elseif byRank[reqRank] and #byRank[reqRank] == 1 and #jokers >= 1 then
                table.insert(moves, { byRank[reqRank][1], jokers[1] })
            end
        end
        -- 对 2 可压任意 33~KK (rank < 14)
        if targetPattern.mainRank < 14 then
            if byRank[15] and #byRank[15] >= 2 then
                table.insert(moves, { byRank[15][1], byRank[15][2] })
            elseif byRank[15] and #byRank[15] == 1 and #jokers >= 1 then
                table.insert(moves, { byRank[15][1], jokers[1] })
            end
        end

    elseif tType == CardPattern.Type.STRAIGHT then
        local reqStart = targetPattern.mainRank + 1
        local length = targetPattern.count
        local reqEnd = reqStart + length - 1
        if reqEnd <= 14 then
            local picked = {}
            for r = reqStart, reqEnd do
                if byRank[r] and #byRank[r] >= 1 then
                    table.insert(picked, byRank[r][1])
                end
            end
            local missing = length - #picked
            if missing >= 0 and missing <= #jokers then
                for i = 1, missing do
                    table.insert(picked, jokers[i])
                end
                table.insert(moves, picked)
            end
        end

    elseif tType == CardPattern.Type.CONSECUTIVE_PAIRS then
        local reqStart = targetPattern.mainRank + 1
        local totalCount = targetPattern.count
        local pairCount = totalCount / 2
        local reqEnd = reqStart + pairCount - 1
        if reqEnd <= 14 then
            local picked = {}
            for r = reqStart, reqEnd do
                if byRank[r] then
                    for i = 1, math.min(2, #byRank[r]) do
                        table.insert(picked, byRank[r][i])
                    end
                end
            end
            local missing = totalCount - #picked
            if missing >= 0 and missing <= #jokers then
                for i = 1, missing do
                    table.insert(picked, jokers[i])
                end
                table.insert(moves, picked)
            end
        end
    end

    -- 2. 收集所有能压过 targetPattern 的炸弹（按威力从小到大：原生三炸 -> 带王三炸 -> 原生四炸 -> 带王四炸 -> 王炸）
    -- 2.1 原生三炸 (不含王)
    for r = 3, 15 do
        if byRank[r] and #byRank[r] == 3 then
            local candidate = { byRank[r][1], byRank[r][2], byRank[r][3] }
            if CardPattern.canBeat(candidate, targetPattern) then
                table.insert(moves, candidate)
            end
        end
    end

    -- 2.2 含 1 张王的三炸 (2张普通 + 1张王)
    if #jokers >= 1 then
        for r = 3, 15 do
            if byRank[r] and #byRank[r] == 2 then
                local candidate = { byRank[r][1], byRank[r][2], jokers[1] }
                if CardPattern.canBeat(candidate, targetPattern) then
                    table.insert(moves, candidate)
                end
            end
        end
    end

    -- 2.3 原生四炸 (不含王)
    for r = 3, 15 do
        if byRank[r] and #byRank[r] >= 4 then
            local candidate = { byRank[r][1], byRank[r][2], byRank[r][3], byRank[r][4] }
            if CardPattern.canBeat(candidate, targetPattern) then
                table.insert(moves, candidate)
            end
        end
    end

    -- 2.4 含王的四炸 (3张普通 + 1张王)
    if #jokers >= 1 then
        for r = 3, 15 do
            if byRank[r] and #byRank[r] == 3 then
                local candidate = { byRank[r][1], byRank[r][2], byRank[r][3], jokers[1] }
                if CardPattern.canBeat(candidate, targetPattern) then
                    table.insert(moves, candidate)
                end
            end
        end
    end

    -- 2.5 王炸 (2张王)
    if #jokers >= 2 then
        local candidate = { jokers[1], jokers[2] }
        if CardPattern.canBeat(candidate, targetPattern) then
            table.insert(moves, candidate)
        end
    end

    return moves
end

-- 自由领出时的候选列表生成（先手或摸牌后重新出牌）
function CardAI.findLeadMoves(hand, byRank, jokers, ctx)
    local moves = {}

    -- 0. 如果整手牌可以直接一把出完，直接作为第一优先直接获胜！
    local fullPattern = CardPattern.analyze(hand, nil)
    if fullPattern.type ~= CardPattern.Type.INVALID then
        local allCards = {}
        for _, c in ipairs(hand) do
            table.insert(allCards, c)
        end
        table.insert(moves, allCards)
        return moves
    end

    local minOpp = (ctx and ctx.minOpponentCards) or 99
    local isSingleEndgame = (minOpp == 1) -- 场上有对手仅剩 1 张牌！

    -- 1. 尝试寻找顺子（从低点数开始，至少3张连续，不拆3张以上的炸弹）
    local straights = {}
    for startRank = 3, 12 do
        local seq = {}
        for r = startRank, 14 do
            if byRank[r] and #byRank[r] >= 1 and #byRank[r] <= 2 then
                table.insert(seq, byRank[r][1])
            else
                break
            end
        end
        if #seq >= 3 then
            table.insert(straights, seq)
            break
        end
    end

    -- 2. 尝试寻找连对（从低点数开始，至少2连对，不拆3张以上的炸弹）
    local consecutivePairs = {}
    for startRank = 3, 13 do
        local pairsCards = {}
        local pairCount = 0
        for r = startRank, 14 do
            if byRank[r] and #byRank[r] == 2 then
                table.insert(pairsCards, byRank[r][1])
                table.insert(pairsCards, byRank[r][2])
                pairCount = pairCount + 1
            else
                break
            end
        end
        if pairCount >= 2 then
            table.insert(consecutivePairs, pairsCards)
            break
        end
    end

    -- 3. 收集普通对子与单牌
    local regularPairs = {}
    local regularSingles = {}
    for r = 3, 15 do
        local list = byRank[r]
        if list then
            if #list == 2 then
                table.insert(regularPairs, { list[1], list[2] })
            elseif #list == 1 then
                table.insert(regularSingles, { list[1] })
            end
        end
    end

    -- 4. 收集含王对子
    local wildPairs = {}
    if #jokers >= 1 then
        for r = 3, 15 do
            local list = byRank[r]
            if list and #list == 1 then
                table.insert(wildPairs, { list[1], jokers[1] })
            end
        end
    end

    -- 5. 收集可用炸弹
    local bombs = {}
    for r = 3, 15 do
        local list = byRank[r]
        if list and #list == 3 then
            table.insert(bombs, { list[1], list[2], list[3] })
        elseif list and #list >= 4 then
            table.insert(bombs, { list[1], list[2], list[3], list[4] })
        end
    end
    if #jokers >= 2 then
        table.insert(bombs, { jokers[1], jokers[2] })
    end

    -- ========================================================================
    -- 智能权重编排策略：
    -- ========================================================================

    if isSingleEndgame then
        -- 核心策略 1：控顶封杀（场上有对手手牌剩 1 张时，绝不出小单牌送赢！）
        -- 优先出任何多张牌型（单张对手根本要不起多张牌型）
        for _, s in ipairs(straights) do table.insert(moves, s) end
        for _, cp in ipairs(consecutivePairs) do table.insert(moves, cp) end
        for _, p in ipairs(regularPairs) do table.insert(moves, p) end
        for _, wp in ipairs(wildPairs) do table.insert(moves, wp) end

        -- 如果自己手牌不多且有炸弹，直接炸门封场
        if #hand <= 4 and #bombs > 0 then
            for _, b in ipairs(bombs) do table.insert(moves, b) end
        end

        -- 若不得不出单牌，必须由大到小（2 > A > K）顶出大牌封顶，绝对不打 3~10 小单牌
        local sortedSingles = {}
        for _, s in ipairs(regularSingles) do
            table.insert(sortedSingles, s)
        end
        table.sort(sortedSingles, function(a, b)
            return a[1].rank > b[1].rank
        end)
        for _, s in ipairs(sortedSingles) do
            table.insert(moves, s)
        end

        for _, b in ipairs(bombs) do table.insert(moves, b) end

    elseif ctx and ctx.hasJokerDumpUrgency and #jokers >= 1 then
        -- 核心策略 2：留王排雷（对手 <= 2 张，手留王牌局终将翻倍惩罚，优先脱王）
        for _, wp in ipairs(wildPairs) do table.insert(moves, wp) end
        for _, s in ipairs(straights) do table.insert(moves, s) end
        for _, cp in ipairs(consecutivePairs) do table.insert(moves, cp) end
        for _, p in ipairs(regularPairs) do table.insert(moves, p) end
        for _, s in ipairs(regularSingles) do table.insert(moves, s) end
        for _, b in ipairs(bombs) do table.insert(moves, b) end

    else
        -- 正常开局/中局领出顺位
        for _, s in ipairs(straights) do table.insert(moves, s) end
        for _, cp in ipairs(consecutivePairs) do table.insert(moves, cp) end
        for _, p in ipairs(regularPairs) do table.insert(moves, p) end
        for _, s in ipairs(regularSingles) do table.insert(moves, s) end
        for _, wp in ipairs(wildPairs) do table.insert(moves, wp) end
        for _, b in ipairs(bombs) do table.insert(moves, b) end
    end

    return moves
end

-- AI 决策：返回要打出的卡牌列表，若选择“不出(Pass)”则返回 nil
-- @param player 当前 AI 玩家
-- @param targetPattern 桌面当前牌型 (nil 表示 AI 自由领出)
-- @param context 对局上下文（包含 minOpponentCards, tracker, isShutoutRisk, hasJokerDumpUrgency 等）
function CardAI.decideMove(player, targetPattern, context)
    local ctx = normalizeContext(context)
    local moves = CardAI.findAllValidMoves(player.hand, targetPattern, ctx)
    if #moves == 0 then
        return nil -- 要不起，Pass
    end

    -- 自由领出时，直接出第一个由优先级策略编排出的最优组合
    if not targetPattern or targetPattern.type == CardPattern.Type.INVALID then
        return moves[1]
    end

    -- 跟牌决策：
    local firstMove = moves[1]
    local pat = CardPattern.analyze(firstMove, targetPattern)

    -- 1. 普通牌（非炸弹）：
    if not pat.isBomb then
        -- 核心策略 3：破全关防守（自己一张牌未出，且对手手牌变少，必须果断打出首手牌避免全关翻倍）
        if ctx.isShutoutRisk then
            return firstMove
        end

        -- 核心策略 4：对准剩 1 张对手的控顶强压
        if ctx.minOpponentCards == 1 then
            -- 如果有单张 2 或大单牌可以压死上家，坚决压住，不给下家接小牌的机会
            return firstMove
        end

        return firstMove
    end

    -- 2. 需要动用炸弹压牌时的权衡：
    -- 条件 A：打完炸弹后手牌剩 <= 1 张（听牌或直接赢），必炸！
    if #player.hand - #firstMove <= 1 then
        return firstMove
    end

    -- 条件 B：场上有对手手牌剩 1 张，危急存亡之秋，果断炸！
    if ctx.minOpponentCards == 1 then
        return firstMove
    end

    -- 条件 C：自身面临全关翻倍惩罚危局（playCount == 0 且对手 <= 2 张），动用炸弹自救破关！
    if ctx.isShutoutRisk and ctx.minOpponentCards <= 2 then
        return firstMove
    end

    -- 条件 D：对手手牌 <= 2 张且桌面是王牌 2 或长顺子，果断炸！
    if ctx.minOpponentCards <= 2 then
        return firstMove
    end

    -- 条件 E：自身手牌不多（<= 4 张），且上家出的是 2，果断炸！
    if #player.hand <= 4 and targetPattern.mainRank == 15 then
        return firstMove
    end

    -- 否则保留炸弹实力，选择“过”
    return nil
end

return CardAI
