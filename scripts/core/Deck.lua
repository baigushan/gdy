-- scripts/core/Deck.lua
-- 牌堆逻辑：发牌、摸牌、牌堆抽空自动补入新牌

local Card = require("core/Card")

local Deck = {}
Deck.__index = Deck

function Deck.new()
    local self = setmetatable({}, Deck)
    self.deckGeneration = 1
    self.cards = self:initFullDeck()
    self:shuffle()
    return self
end

-- 生成完整 54 张牌
function Deck:initFullDeck()
    local cards = {}
    local idCounter = 1
    local gen = self.deckGeneration or 1
    self.deckGeneration = gen + 1

    -- 普通牌 3 ~ 2 (3~15)
    for rank = 3, 15 do
        for suit = 1, 4 do
            table.insert(cards, Card.new(suit, rank, "card_g" .. gen .. "_" .. rank .. "_" .. suit .. "_" .. idCounter))
            idCounter = idCounter + 1
        end
    end

    -- 小王、大王
    table.insert(cards, Card.new(Card.Suit.JOKER, 16, "card_g" .. gen .. "_joker_small_" .. idCounter))
    idCounter = idCounter + 1
    table.insert(cards, Card.new(Card.Suit.JOKER, 17, "card_g" .. gen .. "_joker_big_" .. idCounter))

    return cards
end

-- 洗牌 (Fisher-Yates 算法)
function Deck:shuffle()
    local n = #self.cards
    for i = n, 2, -1 do
        local j = math.random(1, i)
        self.cards[i], self.cards[j] = self.cards[j], self.cards[i]
    end
end

-- 自动补入一副新牌并洗匀
function Deck:replenishDeck()
    local newCards = self:initFullDeck()
    for _, c in ipairs(newCards) do
        table.insert(self.cards, c)
    end
    self:shuffle()
end

-- 摸一张牌（若牌堆不足，自动补一副新牌进去）
function Deck:drawOne()
    if #self.cards == 0 then
        self:replenishDeck()
    end
    return table.remove(self.cards, 1)
end

-- 批量发牌
function Deck:deal(count)
    local drawn = {}
    for i = 1, count do
        table.insert(drawn, self:drawOne())
    end
    return drawn
end

function Deck:count()
    return #self.cards
end

return Deck
