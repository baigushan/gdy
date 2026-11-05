-- scripts/core/Card.lua
-- 干瞪眼纸牌数据定义

local Card = {}
Card.__index = Card

Card.Suit = {
    JOKER = 0,
    DIAMOND = 1, -- 方块 ♦
    CLUB = 2,    -- 梅花 ♣
    HEART = 3,   -- 红心 ♥
    SPADE = 4,   -- 黑桃 ♠
}

Card.SuitNames = {
    [0] = "王",
    [1] = "♦",
    [2] = "♣",
    [3] = "♥",
    [4] = "♠",
}

Card.RankNames = {
    [3] = "3",
    [4] = "4",
    [5] = "5",
    [6] = "6",
    [7] = "7",
    [8] = "8",
    [9] = "9",
    [10] = "10",
    [11] = "J",
    [12] = "Q",
    [13] = "K",
    [14] = "A",
    [15] = "2",
    [16] = "小王",
    [17] = "大王",
}

function Card.new(suit, rank, id)
    local self = setmetatable({}, Card)
    self.suit = suit
    self.rank = rank
    self.id = id or (suit .. "_" .. rank .. "_" .. tostring(math.random(100000, 999999)))
    self.isJoker = (rank == 16 or rank == 17)
    self.isRed = (suit == Card.Suit.HEART or suit == Card.Suit.DIAMOND or rank == 17)
    return self
end

function Card:getName()
    if self.rank == 16 then return "小王" end
    if self.rank == 17 then return "大王" end
    local s = Card.SuitNames[self.suit] or ""
    local r = Card.RankNames[self.rank] or tostring(self.rank)
    return s .. r
end

function Card:isWildcard()
    return self.isJoker
end

-- 比较两张牌（用于手牌排序：点数从大到小，王在最前，同点数比花色）
function Card.compare(a, b)
    if a.rank ~= b.rank then
        return a.rank > b.rank
    end
    return a.suit > b.suit
end

return Card
