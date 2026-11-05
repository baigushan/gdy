-- scripts/ui/CardView.lua
-- 扑克牌面与玩家席位 UI 渲染组件

local UI = require("urhox-libs/UI")
local Card = require("core/Card")

local CardView = {}

-- 颜色常量
local COLOR_RED = { 215, 38, 56, 255 }
local COLOR_BLACK = { 28, 37, 54, 255 }
local COLOR_SMALL_JOKER = { 67, 56, 202, 255 }
local COLOR_BIG_JOKER = { 220, 38, 38, 255 }
local COLOR_GOLD = { 245, 158, 11, 255 }

-- 创建单张扑克牌 UI 控件
-- @param card Card 对象
-- @param opts { isSelected, isSmall, onClick }
function CardView.createCardWidget(card, opts)
    opts = opts or {}
    local isSelected = opts.isSelected or false
    local isSmall = opts.isSmall or false
    local isNewDrawn = opts.isNewDrawn or false

    local w = isSmall and 52 or 68
    local h = isSmall and 74 or 96
    local rankFontSize = isSmall and 14 or 18
    local suitFontSize = isSmall and 13 or 16
    local centerFontSize = isSmall and 20 or 28

    local textColor = card.isRed and COLOR_RED or COLOR_BLACK
    if card.rank == 16 then
        textColor = COLOR_SMALL_JOKER
    elseif card.rank == 17 then
        textColor = COLOR_BIG_JOKER
    end

    local bgColor = isSelected and { 255, 251, 235, 255 }
        or (isNewDrawn and { 240, 253, 244, 255 } or { 252, 252, 253, 255 })
    local borderColor = isSelected and { 245, 158, 11, 255 }
        or (isNewDrawn and { 22, 163, 74, 255 } or { 180, 190, 205, 255 })
    local borderWidth = (isSelected or isNewDrawn) and 2.5 or 1.5

    local topOffset = 0
    local bottomOffset = 0
    if not isSmall then
        topOffset = isSelected and 0 or 16
        bottomOffset = isSelected and 16 or 0
    end

    -- 大小王特殊牌面
    if card.isJoker then
        local jokerTitle = (card.rank == 17) and "大王" or "小王"
        local badgeBg = (card.rank == 17) and { 254, 226, 226, 255 } or { 224, 231, 255, 255 }
        return UI.Panel {
            width = w,
            height = h,
            marginTop = topOffset,
            marginBottom = bottomOffset,
            backgroundColor = bgColor,
            borderRadius = 8,
            borderWidth = borderWidth,
            borderColor = borderColor,
            padding = isSmall and 4 or 6,
            justifyContent = "space-between",
            alignItems = "center",
            onClick = opts.onClick,
            children = {
                UI.Label {
                    text = jokerTitle,
                    fontSize = isSmall and 12 or 15,
                    fontColor = textColor,
                },
                UI.Panel {
                    paddingHorizontal = 4,
                    paddingVertical = 2,
                    backgroundColor = badgeBg,
                    borderRadius = 4,
                    children = {
                        UI.Label {
                            text = "百搭",
                            fontSize = isSmall and 10 or 12,
                            fontColor = textColor,
                        },
                    }
                },
                UI.Label {
                    text = (card.rank == 17) and "★" or "☆",
                    fontSize = isSmall and 16 or 22,
                    fontColor = COLOR_GOLD,
                },
            }
        }
    end

    -- 普通牌面
    local rankStr = Card.RankNames[card.rank] or tostring(card.rank)
    local suitStr = Card.SuitNames[card.suit] or ""

    return UI.Panel {
        width = w,
        height = h,
        marginTop = topOffset,
        marginBottom = bottomOffset,
        backgroundColor = bgColor,
        borderRadius = 8,
        borderWidth = borderWidth,
        borderColor = borderColor,
        padding = isSmall and 4 or 6,
        justifyContent = "space-between",
        onClick = opts.onClick,
        children = {
            -- 左上角点数与花色
            UI.Panel {
                flexDirection = "row",
                alignItems = "center",
                gap = 2,
                children = {
                    UI.Label {
                        text = rankStr,
                        fontSize = rankFontSize,
                        fontColor = textColor,
                    },
                    UI.Label {
                        text = suitStr,
                        fontSize = suitFontSize,
                        fontColor = textColor,
                    },
                }
            },
            -- 中央大花色
            UI.Panel {
                width = "100%",
                alignItems = "center",
                justifyContent = "center",
                children = {
                    UI.Label {
                        text = suitStr,
                        fontSize = centerFontSize,
                        fontColor = textColor,
                    },
                }
            },
            -- 右下角小点数或“新摸”标签
            UI.Panel {
                width = "100%",
                flexDirection = "row",
                justifyContent = "flex-end",
                children = {
                    UI.Label {
                        text = isNewDrawn and "新摸" or rankStr,
                        fontSize = isSmall and 10 or (isNewDrawn and 11 or 12),
                        fontColor = isNewDrawn and { 22, 163, 74, 255 } or { textColor[1], textColor[2], textColor[3], 180 },
                    },
                }
            },
        }
    }
end

-- 创建 AI 对手信息面板
function CardView.createOpponentWidget(player, isCurrentTurn)
    local handCount = player:getHandCount()
    local isLowCards = (handCount <= 2 and handCount > 0)

    local borderColor = isCurrentTurn and { 250, 204, 21, 255 } or { 71, 85, 105, 180 }
    local bgColor = isCurrentTurn and { 30, 58, 47, 240 } or { 15, 23, 42, 210 }

    -- 状态标签文本與颜色
    local actionText = nil
    local actionBg = { 51, 65, 85, 220 }
    local actionColor = { 226, 232, 240, 255 }

    if isCurrentTurn then
        actionText = "思考中..."
        actionBg = { 234, 179, 8, 230 }
        actionColor = { 20, 20, 20, 255 }
    elseif player.lastAction == "PASS" then
        actionText = "不出"
        actionBg = { 100, 116, 139, 220 }
        actionColor = { 255, 255, 255, 255 }
    elseif player.lastAction == "DRAW" then
        actionText = "摸牌 +1"
        actionBg = { 14, 165, 233, 230 }
        actionColor = { 255, 255, 255, 255 }
    elseif player.lastAction == "PLAY" and player.lastPatternDesc ~= "" then
        actionText = player.lastPatternDesc
        actionBg = { 22, 163, 74, 220 }
        actionColor = { 255, 255, 255, 255 }
    end

    local headerRowChildren = {
        UI.Label {
            text = player.name,
            fontSize = 14,
            fontColor = { 248, 250, 252, 255 },
        },
    }
    if player.isDealer then
        table.insert(headerRowChildren, UI.Panel {
            paddingHorizontal = 6,
            paddingVertical = 2,
            backgroundColor = { 234, 179, 8, 255 },
            borderRadius = 4,
            children = {
                UI.Label {
                    text = "庄",
                    fontSize = 11,
                    fontColor = { 20, 20, 20, 255 },
                }
            }
        })
    end

    local children = {
        -- 第一行：名称 + 庄家标签
        UI.Panel {
            flexDirection = "row",
            alignItems = "center",
            justifyContent = "space-between",
            width = "100%",
            gap = 6,
            children = headerRowChildren,
        },
        -- 第二行：积分与剩余手牌
        UI.Panel {
            flexDirection = "row",
            alignItems = "center",
            justifyContent = "space-between",
            width = "100%",
            marginTop = 4,
            children = {
                UI.Label {
                    text = "积分: " .. tostring(player.score),
                    fontSize = 12,
                    fontColor = { 148, 163, 184, 255 },
                },
                UI.Panel {
                    paddingHorizontal = 8,
                    paddingVertical = 3,
                    backgroundColor = isLowCards and { 220, 38, 38, 255 } or { 30, 64, 175, 230 },
                    borderRadius = 6,
                    children = {
                        UI.Label {
                            text = "余牌: " .. tostring(handCount) .. "张",
                            fontSize = 12,
                            fontColor = { 255, 255, 255, 255 },
                        }
                    }
                }
            }
        }
    }

    if actionText then
        table.insert(children, UI.Panel {
            marginTop = 6,
            paddingHorizontal = 8,
            paddingVertical = 3,
            backgroundColor = actionBg,
            borderRadius = 6,
            alignSelf = "flex-start",
            children = {
                UI.Label {
                    text = actionText,
                    fontSize = 12,
                    fontColor = actionColor,
                }
            }
        })
    end

    return UI.Panel {
        width = 185,
        padding = 10,
        backgroundColor = bgColor,
        borderRadius = 10,
        borderWidth = isCurrentTurn and 2 or 1,
        borderColor = borderColor,
        children = children,
    }
end

return CardView
