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
-- @param opts { isSelected, isSmall, isNewDrawn, width, height, liftOffset, onClick }
function CardView.createCardWidget(card, opts)
    opts = opts or {}
    local isSelected = opts.isSelected or false
    local isSmall = opts.isSmall or false
    local isNewDrawn = opts.isNewDrawn or false

    local w = opts.width or (isSmall and 48 or 66)
    local h = opts.height or (isSmall and 68 or 94)
    local compactCard = (w < 54 or h < 76)
    local tinyCard = (w < 44 or h < 62)

    local rankFontSize = math.max(9, math.floor(h * 0.15))
    local suitFontSize = math.max(8, math.floor(h * 0.13))
    local centerFontSize = math.max(12, math.floor(h * 0.22))
    local bottomFontSize = math.max(8, math.floor(h * 0.11))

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

    local lift = opts.liftOffset or (isSmall and 0 or 12)
    local topOffset = 0
    local bottomOffset = 0
    if lift > 0 then
        topOffset = isSelected and 0 or lift
        bottomOffset = isSelected and lift or 0
    end

    local cardPadding = math.max(2, math.floor(h * 0.045))

    -- 大小王特殊牌面
    if card.isJoker then
        local jokerTitle = (card.rank == 17) and "大王" or "小王"
        local badgeBg = (card.rank == 17) and { 254, 226, 226, 255 } or { 224, 231, 255, 255 }
        return UI.Panel {
            id = opts.id,
            width = w,
            height = h,
            flexShrink = 1,
            marginTop = topOffset,
            marginBottom = bottomOffset,
            backgroundColor = bgColor,
            borderRadius = compactCard and 6 or 8,
            borderWidth = borderWidth,
            borderColor = borderColor,
            padding = cardPadding,
            justifyContent = "space-between",
            alignItems = "center",
            onClick = opts.onClick,
            children = {
                UI.Label {
                    text = jokerTitle,
                    fontSize = rankFontSize,
                    flexShrink = 1,
                    fontColor = textColor,
                },
                UI.Panel {
                    paddingHorizontal = tinyCard and 2 or 4,
                    paddingVertical = 1,
                    backgroundColor = badgeBg,
                    borderRadius = 4,
                    flexShrink = 1,
                    children = {
                        UI.Label {
                            text = "百搭",
                            fontSize = bottomFontSize,
                            fontColor = textColor,
                        },
                    }
                },
                UI.Label {
                    text = (card.rank == 17) and "★" or "☆",
                    fontSize = suitFontSize,
                    flexShrink = 1,
                    fontColor = COLOR_GOLD,
                },
            }
        }
    end

    -- 普通牌面
    local rankStr = Card.RankNames[card.rank] or tostring(card.rank)
    local suitStr = Card.SuitNames[card.suit] or ""

    return UI.Panel {
        id = opts.id,
        width = w,
        height = h,
        flexShrink = 1,
        marginTop = topOffset,
        marginBottom = bottomOffset,
        backgroundColor = bgColor,
        borderRadius = compactCard and 6 or 8,
        borderWidth = borderWidth,
        borderColor = borderColor,
        padding = cardPadding,
        justifyContent = "space-between",
        onClick = opts.onClick,
        children = {
            -- 左上角点数与花色
            UI.Panel {
                flexDirection = "row",
                alignItems = "center",
                flexShrink = 1,
                gap = 1,
                children = {
                    UI.Label {
                        text = rankStr,
                        fontSize = rankFontSize,
                        flexShrink = 1,
                        fontColor = textColor,
                    },
                    UI.Label {
                        text = suitStr,
                        fontSize = suitFontSize,
                        flexShrink = 1,
                        fontColor = textColor,
                    },
                }
            },
            -- 中央大花色
            UI.Panel {
                width = "100%",
                alignItems = "center",
                justifyContent = "center",
                flexShrink = 1,
                children = {
                    UI.Label {
                        text = suitStr,
                        fontSize = centerFontSize,
                        flexShrink = 1,
                        fontColor = textColor,
                    },
                }
            },
            -- 右下角小点数或“新摸”标签
            UI.Panel {
                width = "100%",
                flexDirection = "row",
                justifyContent = "flex-end",
                flexShrink = 1,
                children = {
                    UI.Label {
                        text = isNewDrawn and "新摸" or rankStr,
                        fontSize = bottomFontSize,
                        flexShrink = 1,
                        fontColor = isNewDrawn and { 22, 163, 74, 255 } or { textColor[1], textColor[2], textColor[3], 180 },
                    },
                }
            },
        }
    }
end

-- 创建 AI 对手信息面板（自适应移动端宽度与高度）
function CardView.createOpponentWidget(player, isCurrentTurn, opts)
    opts = opts or {}
    local isCompact = opts.isCompact or false
    local handCount = player:getHandCount()
    local isLowCards = (handCount <= 2 and handCount > 0)

    local borderColor = isCurrentTurn and { 250, 204, 21, 255 } or { 71, 85, 105, 180 }
    local bgColor = isCurrentTurn and { 30, 58, 47, 240 } or { 15, 23, 42, 210 }

    -- 状态标签文本与颜色
    local actionText = "待命"
    local actionBg = { 51, 65, 85, 180 }
    local actionColor = { 203, 213, 225, 255 }

    if isCurrentTurn then
        actionText = "思考中..."
        actionBg = { 234, 179, 8, 230 }
        actionColor = { 20, 20, 20, 255 }
    elseif player.lastAction == "PASS" then
        actionText = "不出"
        actionBg = { 100, 116, 139, 220 }
        actionColor = { 255, 255, 255, 255 }
    elseif player.lastAction == "DRAW" then
        actionText = "自动摸牌+1"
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
            fontSize = isCompact and 12 or 14,
            flexShrink = 1,
            fontColor = { 248, 250, 252, 255 },
        },
    }
    if player.isDealer then
        table.insert(headerRowChildren, UI.Panel {
            paddingHorizontal = isCompact and 4 or 6,
            paddingVertical = 1,
            backgroundColor = { 234, 179, 8, 255 },
            borderRadius = 4,
            children = {
                UI.Label {
                    text = "庄",
                    fontSize = isCompact and 10 or 11,
                    fontColor = { 20, 20, 20, 255 },
                }
            }
        })
    end

    table.insert(headerRowChildren, UI.Panel {
        paddingHorizontal = isCompact and 5 or 7,
        paddingVertical = 2,
        backgroundColor = isLowCards and { 220, 38, 38, 255 } or { 30, 64, 175, 230 },
        borderRadius = 5,
        children = {
            UI.Label {
                text = tostring(handCount) .. "张",
                fontSize = isCompact and 11 or 12,
                fontColor = { 255, 255, 255, 255 },
            }
        }
    })

    local children = {
        -- 第一行：名称 + 庄家标签 + 剩余牌数
        UI.Panel {
            flexDirection = "row",
            alignItems = "center",
            justifyContent = "space-between",
            width = "100%",
            gap = 4,
            children = headerRowChildren,
        },
        -- 第二行：积分 + 当前状态标签（始终固定为两行，避免高度跳动）
        UI.Panel {
            flexDirection = "row",
            alignItems = "center",
            justifyContent = "space-between",
            width = "100%",
            marginTop = isCompact and 3 or 5,
            gap = 4,
            children = {
                UI.Label {
                    text = "分:" .. tostring(player.score),
                    fontSize = isCompact and 11 or 12,
                    fontColor = { 148, 163, 184, 255 },
                },
                UI.Panel {
                    paddingHorizontal = isCompact and 5 or 7,
                    paddingVertical = 2,
                    backgroundColor = actionBg,
                    borderRadius = 5,
                    children = {
                        UI.Label {
                            text = actionText,
                            fontSize = isCompact and 10 or 11,
                            fontColor = actionColor,
                        }
                    }
                }
            }
        }
    }

    return UI.Panel {
        flex = 1,
        flexShrink = 1,
        maxWidth = isCompact and 170 or 205,
        paddingHorizontal = isCompact and 7 or 10,
        paddingVertical = isCompact and 5 or 8,
        backgroundColor = bgColor,
        borderRadius = isCompact and 8 or 10,
        borderWidth = isCurrentTurn and 2 or 1,
        borderColor = borderColor,
        children = children,
    }
end

return CardView
