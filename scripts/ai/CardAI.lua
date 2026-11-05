-- scripts/ai/CardAI.lua
-- 干瞪眼 AI 决策与玩家出牌提示系统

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

-- 查找手牌中所有能压过 targetPattern 的合法出牌组合
-- 返回候选列表，每项为 Card 数组，按推荐优先级排列
function CardAI.findAllValidMoves(hand, targetPattern)
    local moves = {}
    if not hand or #hand == 0 then
        return moves
    end

    local byRank, jokers = groupHand(hand)

    -- 如果当前是自由出牌 (targetPattern == nil)
    if not targetPattern or targetPattern.type == CardPattern.Type.INVALID then
        return CardAI.findLeadMoves(hand, byRank, jokers)
    end

    local tType = targetPattern.type

    -- 1. 尝试用同牌型且点数正好大 1 点的普通牌（以及通压的 2 / 对2）压牌
    if tType == CardPattern.Type.SINGLE then
        local reqRank = targetPattern.mainRank + 1
        if reqRank <= 15 and byRank[reqRank] and #byRank[reqRank] >= 1 then
            table.insert(moves, { byRank[reqRank][1] })
        end
        -- 单张 2 可压任意 3~K (rank < 14，因为 rank==14 时 reqRank 已经是 15)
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
function CardAI.findLeadMoves(hand, byRank, jokers)
    local moves = {}

    -- 0. 如果整手牌可以直接一把出完，直接作为第一优先！
    local fullPattern = CardPattern.analyze(hand, nil)
    if fullPattern.type ~= CardPattern.Type.INVALID then
        local allCards = {}
        for _, c in ipairs(hand) do
            table.insert(allCards, c)
        end
        table.insert(moves, allCards)
        return moves
    end

    -- 1. 尝试寻找顺子（从低点数开始，至少3张连续，不拆3张以上的炸弹）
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
            table.insert(moves, seq)
            break
        end
    end

    -- 2. 尝试寻找连对（从低点数开始，至少2连对，不拆3张以上的炸弹）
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
            table.insert(moves, pairsCards)
            break
        end
    end

    -- 3. 寻找单张与对子（从小到大，不拆炸弹）
    for r = 3, 15 do
        local list = byRank[r]
        if list then
            if #list == 1 then
                table.insert(moves, { list[1] })
            elseif #list == 2 then
                table.insert(moves, { list[1], list[2] })
            end
        end
    end

    -- 4. 如果手中有王且有单牌，可组合为对子
    if #jokers >= 1 then
        for r = 3, 15 do
            local list = byRank[r]
            if list and #list == 1 then
                table.insert(moves, { list[1], jokers[1] })
            end
        end
    end

    -- 5. 最后放入炸弹（三炸、四炸、王炸）
    for r = 3, 15 do
        local list = byRank[r]
        if list and #list == 3 then
            table.insert(moves, { list[1], list[2], list[3] })
        elseif list and #list >= 4 then
            table.insert(moves, { list[1], list[2], list[3], list[4] })
        end
    end

    if #jokers >= 2 then
        table.insert(moves, { jokers[1], jokers[2] })
    end

    return moves
end

-- AI 决策：返回要打出的卡牌列表，若选择“不出(Pass)”则返回 nil
-- @param player 当前 AI 玩家
-- @param targetPattern 桌面当前牌型 (nil 表示 AI 自由领出)
-- @param minOpponentCards 场上对手最少剩余手牌数（用于决定是否交炸弹）
function CardAI.decideMove(player, targetPattern, minOpponentCards)
    local moves = CardAI.findAllValidMoves(player.hand, targetPattern)
    if #moves == 0 then
        return nil -- 要不起，Pass
    end

    -- 自由领出时，必出第一个推荐组合
    if not targetPattern or targetPattern.type == CardPattern.Type.INVALID then
        return moves[1]
    end

    -- 跟牌时：检查第一个推荐组合是否为炸弹
    local firstMove = moves[1]
    local pat = CardPattern.analyze(firstMove, targetPattern)

    -- 如果只是普通压牌（非炸弹），果断压牌
    if not pat.isBomb then
        return firstMove
    end

    -- 如果需要动用炸弹：
    -- 条件 1：打完这个炸弹后手牌剩 <= 1 张（能直接赢或听牌），必炸！
    if #player.hand - #firstMove <= 1 then
        return firstMove
    end

    -- 条件 2：场上有对手手牌 <= 2 张（危险报警），果断炸！
    if minOpponentCards and minOpponentCards <= 2 then
        return firstMove
    end

    -- 条件 3：上家出的是 2（单2或对2）或大顺子，且自己手牌不多（<= 4张），选择炸！
    if #player.hand <= 4 then
        return firstMove
    end

    -- 否则保留炸弹，选择“过”
    return nil
end

return CardAI
