-- scripts/core/CardTracker.lua
-- 干瞪眼记牌追踪器：维护整副 54 张牌的未出余量统计，提供关键大牌明细供 AI 决策与 UI 展示

local Card = require("core/Card")

local CardTracker = {}
CardTracker.__index = CardTracker

function CardTracker.new()
    local self = setmetatable({}, CardTracker)
    self:resetForNewRound()
    return self
end

-- 每局开局发牌时重置全副 54 张牌计数
function CardTracker.prototype_initCounts()
    local counts = {}
    for r = 3, 15 do
        counts[r] = 4 -- 3~K 各 4 张，2 有 4 张
    end
    counts[16] = 1 -- 小王 1 张
    counts[17] = 1 -- 大王 1 张
    return counts
end

function CardTracker:resetForNewRound()
    self.remainingCounts = CardTracker.prototype_initCounts()
    self.playedCount = 0
    self.playedHistory = {}
end

-- 记录某一手落桌的牌（从全场余量中扣减）
function CardTracker:recordCards(cards)
    if not cards then return end
    for _, c in ipairs(cards) do
        local r = c.rank
        if self.remainingCounts[r] and self.remainingCounts[r] > 0 then
            self.remainingCounts[r] = self.remainingCounts[r] - 1
        end
        self.playedCount = self.playedCount + 1
        table.insert(self.playedHistory, { suit = c.suit, rank = c.rank, id = c.id })
    end
end

-- 获取指定点数全场未公开/未打出剩余数量
function CardTracker:getRemainingCount(rank)
    return self.remainingCounts[rank] or 0
end

-- 获取针对某位具体玩家视角（扣除自己手牌）推算的外部未见剩余数量
function CardTracker:getUnseenCountForPlayer(rank, playerHand)
    local totalRem = self:getRemainingCount(rank)
    if not playerHand then return totalRem end

    local inHand = 0
    for _, c in ipairs(playerHand) do
        if c.rank == rank then
            inHand = inHand + 1
        end
    end
    return math.max(0, totalRem - inHand)
end

-- 判断场外是否已经没有比指定点数更高的大牌
function CardTracker:hasNoHigherUnseen(rank, playerHand)
    for r = rank + 1, 17 do
        if self:getUnseenCountForPlayer(r, playerHand) > 0 then
            return false
        end
    end
    return true
end

-- 获取核心大牌剩余明细表（供 UI 紧凑记牌器展示）
function CardTracker:getKeyCardsSummary(playerHand)
    local items = {
        { name = "大王", count = self:getUnseenCountForPlayer(17, playerHand), rank = 17 },
        { name = "小王", count = self:getUnseenCountForPlayer(16, playerHand), rank = 16 },
        { name = "2", count = self:getUnseenCountForPlayer(15, playerHand), rank = 15 },
        { name = "A", count = self:getUnseenCountForPlayer(14, playerHand), rank = 14 },
        { name = "K", count = self:getUnseenCountForPlayer(13, playerHand), rank = 13 },
        { name = "Q", count = self:getUnseenCountForPlayer(12, playerHand), rank = 12 },
        { name = "J", count = self:getUnseenCountForPlayer(11, playerHand), rank = 11 },
    }
    return items
end

-- 生成紧凑纯文字排版字符串（如 "大王:1 小王:1 2:3 A:2 K:4 Q:3 J:4"）
function CardTracker:getKeyCardsFormattedText(playerHand)
    local items = self:getKeyCardsSummary(playerHand)
    local parts = {}
    for _, it in ipairs(items) do
        table.insert(parts, string.format("%s:%d", it.name, it.count))
    end
    return table.concat(parts, "  ")
end

return CardTracker
