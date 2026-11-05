-- scripts/core/CardPattern.lua
-- 干瞪眼牌型识别、癞子（大小王）配牌与压牌比较引擎

local Card = require("core/Card")

local CardPattern = {}

CardPattern.Type = {
    INVALID = 0,
    SINGLE = 1,            -- 单牌
    PAIR = 2,              -- 对子
    STRAIGHT = 3,          -- 顺子 (最少3张, 3~A)
    CONSECUTIVE_PAIRS = 4, -- 连对 (最少2连对, 3~A)
    BOMB_3 = 5,            -- 三炸 (3张同点数, 翻2倍)
    BOMB_4 = 6,            -- 四炸 (4张同点数, 翻4倍)
    ROCKET = 7,            -- 王炸 (大小王, 翻4倍)
}

CardPattern.TypeNames = {
    [0] = "无效牌型",
    [1] = "单张",
    [2] = "对子",
    [3] = "顺子",
    [4] = "连对",
    [5] = "三炸",
    [6] = "四炸",
    [7] = "王炸",
}

-- 判断是否为炸弹类型
function CardPattern.isBomb(patternType)
    return patternType == CardPattern.Type.BOMB_3
        or patternType == CardPattern.Type.BOMB_4
        or patternType == CardPattern.Type.ROCKET
end

-- 获取炸弹倍数 (三炸x2, 四炸x4, 王炸x4, 非炸弹x1)
function CardPattern.getMultiplier(patternType)
    if patternType == CardPattern.Type.BOMB_3 then
        return 2
    elseif patternType == CardPattern.Type.BOMB_4 or patternType == CardPattern.Type.ROCKET then
        return 4
    end
    return 1
end

-- 内部辅助：构造牌型结果对象
local function makePattern(pType, mainRank, count, maxRank, description)
    return {
        type = pType,
        mainRank = mainRank,
        maxRank = maxRank or mainRank,
        count = count,
        description = description or CardPattern.TypeNames[pType],
        isBomb = CardPattern.isBomb(pType),
        multiplier = CardPattern.getMultiplier(pType),
    }
end

-- 检查能否构成顺子 (n >= 3, 3~A 即 rank 3~14)
local function tryMatchStraight(normals, jokerCount, totalCount, targetStartRank)
    if totalCount < 3 or totalCount > 12 then
        return nil
    end

    local rankUsed = {}
    local minNormal = 99
    local maxNormal = 0

    for _, c in ipairs(normals) do
        -- 2 (rank=15) 不能参与顺子，且顺子中普通牌不能重复
        if c.rank >= 15 or rankUsed[c.rank] then
            return nil
        end
        rankUsed[c.rank] = true
        if c.rank < minNormal then minNormal = c.rank end
        if c.rank > maxNormal then maxNormal = c.rank end
    end

    -- 收集所有合法的起始点数 startRank
    local validStarts = {}
    local maxStart = 14 - totalCount + 1
    for startRank = 3, maxStart do
        local endRank = startRank + totalCount - 1
        if minNormal >= startRank and maxNormal <= endRank then
            table.insert(validStarts, startRank)
        end
    end

    if #validStarts == 0 then
        return nil
    end

    -- 若指定了期望起始点数（压牌时要求正好大1点），优先匹配
    local chosenStart = validStarts[#validStarts] -- 默认取最大可能顺子
    if targetStartRank then
        for _, s in ipairs(validStarts) do
            if s == targetStartRank then
                chosenStart = s
                break
            end
        end
    end

    local chosenEnd = chosenStart + totalCount - 1
    local desc = "顺子 " .. Card.RankNames[chosenStart] .. "~" .. Card.RankNames[chosenEnd]
    return makePattern(CardPattern.Type.STRAIGHT, chosenStart, totalCount, chosenEnd, desc)
end

-- 检查能否构成连对 (n >= 4 且为偶数, 3~A 即 rank 3~14)
local function tryMatchConsecutivePairs(normals, jokerCount, totalCount, targetStartRank)
    if totalCount < 4 or totalCount % 2 ~= 0 then
        return nil
    end

    local pairCount = totalCount / 2
    if pairCount > 12 then
        return nil
    end

    local rankCounts = {}
    local minNormal = 99
    local maxNormal = 0

    for _, c in ipairs(normals) do
        -- 2 (rank=15) 不能参与连对，且每个点数最多2张
        if c.rank >= 15 then
            return nil
        end
        rankCounts[c.rank] = (rankCounts[c.rank] or 0) + 1
        if rankCounts[c.rank] > 2 then
            return nil
        end
        if c.rank < minNormal then minNormal = c.rank end
        if c.rank > maxNormal then maxNormal = c.rank end
    end

    local validStarts = {}
    local maxStart = 14 - pairCount + 1
    for startRank = 3, maxStart do
        local endRank = startRank + pairCount - 1
        if minNormal >= startRank and maxNormal <= endRank then
            table.insert(validStarts, startRank)
        end
    end

    if #validStarts == 0 then
        return nil
    end

    local chosenStart = validStarts[#validStarts]
    if targetStartRank then
        for _, s in ipairs(validStarts) do
            if s == targetStartRank then
                chosenStart = s
                break
            end
        end
    end

    local chosenEnd = chosenStart + pairCount - 1
    local desc = "连对 " .. Card.RankNames[chosenStart] .. Card.RankNames[chosenStart] .. "~" .. Card.RankNames[chosenEnd] .. Card.RankNames[chosenEnd]
    return makePattern(CardPattern.Type.CONSECUTIVE_PAIRS, chosenStart, totalCount, chosenEnd, desc)
end

-- 分析一组牌的牌型
-- @param cards 选中的卡牌列表
-- @param targetPattern (可选) 当前桌面上需要被压的牌型，用于引导万能牌匹配正好大1点的点数
function CardPattern.analyze(cards, targetPattern)
    if not cards or #cards == 0 then
        return makePattern(CardPattern.Type.INVALID, 0, 0)
    end

    local n = #cards
    local jokers = {}
    local normals = {}

    for _, c in ipairs(cards) do
        if c.isJoker then
            table.insert(jokers, c)
        else
            table.insert(normals, c)
        end
    end

    local jokerCount = #jokers
    local normalCount = #normals

    -- 1. 单牌 (大小王不能单出)
    if n == 1 then
        if jokerCount == 1 then
            return makePattern(CardPattern.Type.INVALID, 0, 1, 0, "大小王不能单出")
        end
        local r = normals[1].rank
        return makePattern(CardPattern.Type.SINGLE, r, 1, r, "单张" .. Card.RankNames[r])
    end

    -- 2. 两张牌：王炸 或 对子
    if n == 2 then
        if jokerCount == 2 then
            return makePattern(CardPattern.Type.ROCKET, 17, 2, 17, "王炸")
        elseif jokerCount == 1 then
            local r = normals[1].rank
            return makePattern(CardPattern.Type.PAIR, r, 2, r, "对" .. Card.RankNames[r])
        else
            if normals[1].rank == normals[2].rank then
                local r = normals[1].rank
                return makePattern(CardPattern.Type.PAIR, r, 2, r, "对" .. Card.RankNames[r])
            end
            return makePattern(CardPattern.Type.INVALID, 0, 2)
        end
    end

    -- 3. 检查普通牌是否全部同点数 (三炸 / 四炸)
    if normalCount >= 1 then
        local firstRank = normals[1].rank
        local allSame = true
        for i = 2, normalCount do
            if normals[i].rank ~= firstRank then
                allSame = false
                break
            end
        end

        if allSame then
            if n == 3 then
                return makePattern(CardPattern.Type.BOMB_3, firstRank, 3, firstRank, "三炸" .. Card.RankNames[firstRank])
            elseif n >= 4 then
                return makePattern(CardPattern.Type.BOMB_4, firstRank, n, firstRank, "四炸" .. Card.RankNames[firstRank])
            end
        end
    end

    -- 4. 检查顺子
    local targetStraightStart = nil
    if targetPattern and targetPattern.type == CardPattern.Type.STRAIGHT and targetPattern.count == n then
        targetStraightStart = targetPattern.mainRank + 1
    end
    local straight = tryMatchStraight(normals, jokerCount, n, targetStraightStart)
    if straight then
        return straight
    end

    -- 5. 检查连对
    local targetPairsStart = nil
    if targetPattern and targetPattern.type == CardPattern.Type.CONSECUTIVE_PAIRS and targetPattern.count == n then
        targetPairsStart = targetPattern.mainRank + 1
    end
    local consecutivePairs = tryMatchConsecutivePairs(normals, jokerCount, n, targetPairsStart)
    if consecutivePairs then
        return consecutivePairs
    end

    return makePattern(CardPattern.Type.INVALID, 0, n)
end

-- 判断选中的牌 cards 能否压过桌面上的 targetPattern
-- 若 targetPattern 为 nil（自由出牌），只要牌型合法即可
-- 返回: canBeat (boolean), pattern (table), reason (string)
function CardPattern.canBeat(cards, targetPattern)
    local pattern = CardPattern.analyze(cards, targetPattern)
    if pattern.type == CardPattern.Type.INVALID then
        return false, pattern, pattern.description or "不合法的牌型"
    end

    -- 自由出牌阶段
    if not targetPattern or targetPattern.type == CardPattern.Type.INVALID then
        return true, pattern, nil
    end

    -- 如果当前打出的是炸弹
    if pattern.isBomb then
        -- 上家不是炸弹：任何炸弹直接压！
        if not targetPattern.isBomb then
            return true, pattern, nil
        end
        -- 上家也是炸弹：
        -- 1. 王炸最大
        if pattern.type == CardPattern.Type.ROCKET then
            if targetPattern.type == CardPattern.Type.ROCKET then
                return false, pattern, "无法压过王炸"
            end
            return true, pattern, nil
        end
        -- 2. 高星级炸弹（四炸压三炸）直接压
        if pattern.type > targetPattern.type then
            return true, pattern, nil
        end
        -- 3. 同星级炸弹：点数比上家更大即可（无需严格大1点）
        if pattern.type == targetPattern.type then
            if pattern.count > targetPattern.count then
                return true, pattern, nil
            end
            if pattern.count == targetPattern.count and pattern.mainRank > targetPattern.mainRank then
                return true, pattern, nil
            end
            return false, pattern, "需要点数更大的同级或高级炸弹"
        end
        return false, pattern, "炸弹等级不足"
    end

    -- 当前打出的不是炸弹，而上家是炸弹
    if targetPattern.isBomb then
        return false, pattern, "只有更大的炸弹才能压炸弹"
    end

    -- 普通牌压普通牌：必须牌型相同、张数相同、且点数正好大 1 点！
    if pattern.type ~= targetPattern.type then
        return false, pattern, "牌型不一致（需" .. CardPattern.TypeNames[targetPattern.type] .. "或炸弹）"
    end

    if pattern.count ~= targetPattern.count then
        return false, pattern, "牌张数必须与上家相同"
    end

    -- 特殊规则：2 (rank=15) 可以通压同类牌型（单张2可压任意3~A单牌，对2可压任意33~AA对子）
    if (pattern.type == CardPattern.Type.SINGLE or pattern.type == CardPattern.Type.PAIR)
        and pattern.mainRank == 15 and targetPattern.mainRank < 15 then
        return true, pattern, nil
    end

    -- 干瞪眼核心规则：普通牌压牌必须点数正好大 1 点 (mainRank == targetPattern.mainRank + 1)
    if pattern.mainRank == targetPattern.mainRank + 1 then
        return true, pattern, nil
    else
        local neededRank = targetPattern.mainRank + 1
        local neededName = Card.RankNames[neededRank]
        if not neededName or targetPattern.mainRank >= 15
            or (pattern.type == CardPattern.Type.STRAIGHT and targetPattern.maxRank >= 14)
            or (pattern.type == CardPattern.Type.CONSECUTIVE_PAIRS and targetPattern.maxRank >= 14) then
            return false, pattern, "上家已是最大点数，只有炸弹能压"
        end
        if pattern.type == CardPattern.Type.SINGLE or pattern.type == CardPattern.Type.PAIR then
            return false, pattern, "干瞪眼规则：需正好大 1 点（" .. neededName .. "）或用 2 压牌"
        end
        return false, pattern, "干瞪眼规则：普通牌必须正好大 1 点（需" .. neededName .. "）"
    end
end

return CardPattern
