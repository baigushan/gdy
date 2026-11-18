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

-- 内部辅助：评估候选牌与当前手牌的幸运协同度
local function scoreCardForHand(card, hand)
    local rankCounts = {}
    if hand then
        for _, hc in ipairs(hand) do
            rankCounts[hc.rank] = (rankCounts[hc.rank] or 0) + 1
        end
    end

    local r = card.rank
    local cnt = rankCounts[r] or 0
    local score = 0

    if r == 17 then
        score = 200
    elseif r == 16 then
        score = 195
    elseif r == 15 then
        if cnt >= 3 then
            score = 300 -- 四张2炸弹
        elseif cnt == 2 then
            score = 260 -- 三张2炸弹
        elseif cnt == 1 then
            score = 220 -- 对2
        else
            score = 180
        end
    else
        if cnt >= 3 then
            score = 240 -- 凑成四炸
        elseif cnt == 2 then
            score = 160 -- 凑成三炸
        elseif cnt == 1 then
            score = 90  -- 凑成对子
        end

        if r >= 3 and r <= 14 then
            local hasPrev = (rankCounts[r - 1] or 0) > 0
            local hasNext = (rankCounts[r + 1] or 0) > 0
            if hasPrev and hasNext then
                score = score + 75 -- 搭桥成顺子
            elseif hasPrev or hasNext then
                score = score + 35 -- 顺子连牌延伸
            end
        end
        score = score + r * 1.5
    end

    return score
end

-- 幸运摸牌：从牌堆中挑选与当前手牌最契合的强力好牌（真实移除牌堆卡牌，保证牌堆一致性）
function Deck:drawLuckyForHand(hand)
    if #self.cards == 0 then
        self:replenishDeck()
    end

    local bestIdx = 1
    local bestScore = -9999
    for idx, c in ipairs(self.cards) do
        local s = scoreCardForHand(c, hand) + math.random() * 4
        if s > bestScore then
            bestScore = s
            bestIdx = idx
        end
    end

    return table.remove(self.cards, bestIdx)
end

-- 批量发牌
function Deck:deal(count)
    local drawn = {}
    for i = 1, count do
        table.insert(drawn, self:drawOne())
    end
    return drawn
end

-- 幸运批量发牌（起手成牌率、炸弹与王牌概率拉满）
function Deck:dealLucky(count)
    local drawn = {}
    for i = 1, count do
        table.insert(drawn, self:drawLuckyForHand(drawn))
    end
    return drawn
end

function Deck:count()
    return #self.cards
end

return Deck
