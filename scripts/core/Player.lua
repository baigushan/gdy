-- scripts/core/Player.lua
-- 玩家实体：手牌管理、选中状态、积分与出牌计数

local Card = require("core/Card")

local Player = {}
Player.__index = Player

function Player.new(id, name, isAI)
    local self = setmetatable({}, Player)
    self.id = id
    self.name = name
    self.isAI = isAI or false
    self.hand = {}             -- 当前手牌列表
    self.selectedMap = {}      -- 选中的卡牌 card.id -> true
    self.isDealer = false      -- 是否为庄家
    self.score = 1000          -- 初始积分
    self.roundDeltaScore = 0   -- 本局得分变化
    self.playCount = 0         -- 本局出牌次数（用于判断春天与全关）
    self.isClosed = false      -- 本局是否触发个人全关
    self.closedMultiplier = 1  -- 个人全关翻倍倍数（仅影响触发玩家）
    self.jokerCount = 0        -- 局终手中留有大小王数量
    self.jokerMultiplier = 1   -- 留王翻倍倍数（仅影响触发玩家）
    self.finalMultiplier = 1   -- 该玩家最终结算倍数
    self.lastAction = ""       -- "PASS" | "PLAY" | "DRAW" | ""
    self.lastPlayedCards = {}  -- 最近一次打出的牌
    self.lastPatternDesc = ""  -- 最近一次打出的牌型描述
    return self
end

function Player:resetForNewRound(isDealer)
    self.hand = {}
    self.selectedMap = {}
    self.isDealer = isDealer or false
    self.roundDeltaScore = 0
    self.playCount = 0
    self.isClosed = false
    self.closedMultiplier = 1
    self.jokerCount = 0
    self.jokerMultiplier = 1
    self.finalMultiplier = 1
    self.lastAction = ""
    self.lastPlayedCards = {}
    self.lastPatternDesc = ""
end

-- 添加一张或多张牌到手牌并自动排序
function Player:addCards(cards)
    if cards.rank then
        -- 传入的是单张 Card
        table.insert(self.hand, cards)
    else
        for _, c in ipairs(cards) do
            table.insert(self.hand, c)
        end
    end
    self:sortHand()
end

-- 按点数从大到小排序（王在最左）
function Player:sortHand()
    table.sort(self.hand, Card.compare)
end

-- 切换单张牌选中状态
function Player:toggleSelectCard(cardId)
    if self.selectedMap[cardId] then
        self.selectedMap[cardId] = nil
    else
        self.selectedMap[cardId] = true
    end
end

-- 批量设置一组卡牌的选中状态 (targetState: true/false/nil)
function Player:setCardsSelected(cardIds, targetState)
    if not cardIds then return end
    for _, cid in ipairs(cardIds) do
        if targetState then
            self.selectedMap[cid] = true
        else
            self.selectedMap[cid] = nil
        end
    end
end

-- 根据起始基准状态批量设置区间卡牌状态 (若起始为已选则批量取消，若起始为未选则批量选中)
function Player:toggleCardsRange(cardIds, initialSelected)
    local targetState = not (initialSelected == true)
    self:setCardsSelected(cardIds, targetState)
    return targetState
end

-- 清空选中
function Player:clearSelection()
    self.selectedMap = {}
end

-- 设置指定卡牌列表为选中状态
function Player:setSelectedCards(cards)
    self.selectedMap = {}
    for _, c in ipairs(cards) do
        self.selectedMap[c.id] = true
    end
end

-- 获取当前所有选中的卡牌列表
function Player:getSelectedCards()
    local selected = {}
    for _, c in ipairs(self.hand) do
        if self.selectedMap[c.id] then
            table.insert(selected, c)
        end
    end
    return selected
end

-- 从手牌中移除打出的卡牌
function Player:removeCards(cardsToRemove)
    local removeIds = {}
    for _, c in ipairs(cardsToRemove) do
        removeIds[c.id] = true
        self.selectedMap[c.id] = nil
    end

    local newHand = {}
    for _, c in ipairs(self.hand) do
        if not removeIds[c.id] then
            table.insert(newHand, c)
        end
    end
    self.hand = newHand
end

function Player:getHandCount()
    return #self.hand
end

return Player
