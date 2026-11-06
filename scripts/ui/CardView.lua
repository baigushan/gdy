-- scripts/ui/CardView.lua
-- 扑克牌面与玩家席位 UI 渲染组件（精致拟物扑克牌面 + 移动端自适应紧凑布局）

local UI = require("urhox-libs/UI")
local Card = require("core/Card")

local CardView = {}

-- 颜色常量
local COLOR_RED = { 210, 32, 48, 255 }
local COLOR_BLACK = { 24, 32, 48, 255 }
local COLOR_SMALL_JOKER = { 67, 56, 202, 255 }
local COLOR_BIG_JOKER = { 215, 30, 40, 255 }
local COLOR_GOLD = { 245, 158, 11, 255 }

-- 座位专属主题色（用于区分不同 AI 对手头像徽章）
local SEAT_THEMES = {
    [2] = { bg = { 30, 64, 175, 255 }, border = { 96, 165, 250, 255 }, tag = "西席" },
    [3] = { bg = { 109, 40, 217, 255 }, border = { 192, 132, 252, 255 }, tag = "北席" },
    [4] = { bg = { 15, 118, 110, 255 }, border = { 45, 212, 191, 255 }, tag = "东席" },
}

-- 创建单张扑克牌 UI 控件
-- @param card Card 对象
-- @param opts { id, isSelected, isSmall, isNewDrawn, width, height, liftOffset, onClick }
function CardView.createCardWidget(card, opts)
    opts = opts or {}
    local isSelected = opts.isSelected or false
    local isSmall = opts.isSmall or false
    local isNewDrawn = opts.isNewDrawn or false

    local w = opts.width or (isSmall and 48 or 66)
    local h = opts.height or (isSmall and 68 or 94)
    local compactCard = (w < 54 or h < 76)
    local tinyCard = (w < 44 or h < 62)

    local rankFontSize = tinyCard and 8 or math.max(9, math.floor(h * 0.145))
    local suitFontSize = tinyCard and 8 or math.max(8, math.floor(h * 0.125))
    local centerFontSize = tinyCard and 11 or math.max(12, math.floor(h * 0.21))
    local bottomFontSize = tinyCard and 7 or math.max(8, math.floor(h * 0.105))

    local isPowerTwo = (card.rank == 15) -- 2在干瞪眼中可通压单牌/对子
    local textColor = card.isRed and COLOR_RED or COLOR_BLACK
    if card.rank == 16 then
        textColor = COLOR_SMALL_JOKER
    elseif card.rank == 17 then
        textColor = COLOR_BIG_JOKER
    end

    -- 牌面底色与边框状态：选中态（暖金高亮） / 新摸态（翠绿高亮） / 普通态（象牙白牌面）
    local bgColor = isSelected and { 255, 249, 219, 255 }
        or (isNewDrawn and { 236, 253, 245, 255 } or { 253, 252, 249, 255 })
    local borderColor = isSelected and { 245, 158, 11, 255 }
        or (isNewDrawn and { 16, 185, 129, 255 }
        or (isPowerTwo and { 217, 119, 6, 190 } or { 195, 203, 216, 255 }))
    local borderWidth = (isSelected or isNewDrawn) and 2.5 or 1.5

    local lift = opts.liftOffset or (isSmall and 0 or 12)
    local topOffset = 0
    local bottomOffset = 0
    if lift > 0 then
        topOffset = isSelected and 0 or lift
        bottomOffset = isSelected and lift or 0
    end

    local cardPadding = math.max(2, math.floor(h * 0.045))
    local cornerRadius = compactCard and 6 or 9

    -- 大小王特殊皇冠百搭牌面
    if card.isJoker then
        local isBig = (card.rank == 17)
        local jokerTitle = isBig and "大王" or "小王"
        local jokerBg = isSelected and { 255, 248, 214, 255 }
            or (isBig and { 255, 247, 247, 255 } or { 245, 247, 255, 255 })
        local jokerBorder = isSelected and { 245, 158, 11, 255 }
            or (isBig and { 225, 29, 72, 220 } or { 79, 70, 229, 220 })
        local badgeBg = isBig and { 254, 226, 226, 255 } or { 224, 231, 255, 255 }

        return UI.Panel {
            id = opts.id,
            width = w,
            height = h,
            flexShrink = 1,
            marginTop = topOffset,
            marginBottom = bottomOffset,
            backgroundColor = jokerBg,
            borderRadius = cornerRadius,
            borderWidth = (isSelected or isNewDrawn) and 2.5 or 1.8,
            borderColor = jokerBorder,
            padding = cardPadding,
            justifyContent = "space-between",
            alignItems = "center",
            onClick = opts.onClick,
            children = {
                UI.Panel {
                    width = "100%",
                    flexDirection = "row",
                    justifyContent = "space-between",
                    alignItems = "center",
                    flexShrink = 1,
                    children = {
                        UI.Label {
                            text = jokerTitle,
                            fontSize = rankFontSize,
                            flexShrink = 1,
                            fontColor = textColor,
                        },
                        UI.Label {
                            text = isBig and "★" or "☆",
                            fontSize = bottomFontSize,
                            flexShrink = 1,
                            fontColor = COLOR_GOLD,
                        },
                    }
                },
                UI.Panel {
                    paddingHorizontal = tinyCard and 3 or 5,
                    paddingVertical = 1,
                    backgroundColor = badgeBg,
                    borderRadius = 5,
                    borderWidth = 1,
                    borderColor = isBig and { 252, 165, 165, 200 } or { 165, 180, 252, 200 },
                    flexShrink = 1,
                    children = {
                        UI.Label {
                            text = "百搭",
                            fontSize = bottomFontSize,
                            flexShrink = 1,
                            fontColor = textColor,
                        },
                    }
                },
                UI.Panel {
                    width = "100%",
                    flexDirection = "row",
                    justifyContent = "flex-end",
                    flexShrink = 1,
                    children = {
                        UI.Label {
                            text = isNewDrawn and "新摸" or "JOKER",
                            fontSize = math.max(7, bottomFontSize - 1),
                            flexShrink = 1,
                            fontColor = isNewDrawn and { 16, 185, 129, 255 } or { textColor[1], textColor[2], textColor[3], 170 },
                        },
                    }
                },
            }
        }
    end

    -- 普通牌面（3~A 及 通压王牌2）
    local rankStr = Card.RankNames[card.rank] or tostring(card.rank)
    local suitStr = Card.SuitNames[card.suit] or ""

    -- 中央花色底纹光圈色
    local centerBadgeBg = card.isRed
        and { 254, 226, 226, isSelected and 150 or 95 }
        or { 226, 232, 240, isSelected and 160 or 105 }
    if isPowerTwo then
        centerBadgeBg = { 254, 243, 199, 175 }
    end

    local bottomTagText = rankStr
    local bottomTagColor = { textColor[1], textColor[2], textColor[3], 175 }
    if isNewDrawn then
        bottomTagText = "新摸"
        bottomTagColor = { 16, 185, 129, 255 }
    elseif isPowerTwo and not tinyCard then
        bottomTagText = "2·王牌"
        bottomTagColor = { 180, 83, 9, 235 }
    end

    local cardChildren = {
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
        -- 中央大花色徽章
        UI.Panel {
            width = "100%",
            alignItems = "center",
            justifyContent = "center",
            flexShrink = 1,
            children = {
                UI.Panel {
                    paddingHorizontal = tinyCard and 2 or 6,
                    paddingVertical = 0,
                    backgroundColor = centerBadgeBg,
                    borderRadius = 8,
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
                }
            }
        },
    }

    if not tinyCard or isNewDrawn then
        table.insert(cardChildren, UI.Panel {
            width = "100%",
            flexDirection = "row",
            justifyContent = "flex-end",
            flexShrink = 1,
            children = {
                UI.Label {
                    text = bottomTagText,
                    fontSize = bottomFontSize,
                    flexShrink = 1,
                    fontColor = bottomTagColor,
                },
            }
        })
    end

    return UI.Panel {
        id = opts.id,
        width = w,
        height = h,
        flexShrink = 1,
        marginTop = topOffset,
        marginBottom = bottomOffset,
        backgroundColor = bgColor,
        borderRadius = cornerRadius,
        borderWidth = borderWidth,
        borderColor = borderColor,
        padding = cardPadding,
        justifyContent = "space-between",
        onClick = opts.onClick,
        children = cardChildren,
    }
end

-- 创建 AI 对手信息面板（带席位徽章、手牌预警与行动气泡，自适应移动端宽度与高度）
function CardView.createOpponentWidget(player, isCurrentTurn, opts)
    opts = opts or {}
    local isCompact = opts.isCompact or false
    local handCount = player:getHandCount()
    local isLowCards = (handCount <= 2 and handCount > 0)

    local seatTheme = SEAT_THEMES[player.id] or SEAT_THEMES[2]
    local borderColor = isCurrentTurn and { 250, 204, 21, 255 }
        or (isLowCards and { 248, 113, 113, 210 } or { 71, 85, 105, 190 })
    local bgColor = isCurrentTurn and { 22, 62, 48, 245 } or { 13, 25, 43, 225 }

    -- 状态标签文本与颜色
    local actionText = "待命"
    local actionBg = { 51, 65, 85, 190 }
    local actionColor = { 203, 213, 225, 255 }

    if isCurrentTurn then
        actionText = "⏳ 思考中"
        actionBg = { 234, 179, 8, 240 }
        actionColor = { 15, 23, 42, 255 }
    elseif player.lastAction == "PASS" then
        actionText = "不出"
        actionBg = { 71, 85, 105, 230 }
        actionColor = { 226, 232, 240, 255 }
    elseif player.lastAction == "DRAW" then
        actionText = "摸牌+1"
        actionBg = { 14, 165, 233, 235 }
        actionColor = { 255, 255, 255, 255 }
    elseif player.lastAction == "PLAY" and player.lastPatternDesc ~= "" then
        actionText = player.lastPatternDesc
        actionBg = { 22, 163, 74, 230 }
        actionColor = { 255, 255, 255, 255 }
    end

    -- 左侧席位徽章 + 名字 + 庄家印章
    local nameRowChildren = {
        UI.Panel {
            paddingHorizontal = isCompact and 4 or 6,
            paddingVertical = 1,
            backgroundColor = seatTheme.bg,
            borderRadius = 4,
            borderWidth = 1,
            borderColor = seatTheme.border,
            flexShrink = 0,
            children = {
                UI.Label {
                    text = seatTheme.tag,
                    fontSize = isCompact and 9 or 10,
                    fontColor = { 255, 255, 255, 255 },
                }
            }
        },
        UI.Label {
            text = player.name,
            fontSize = isCompact and 12 or 13,
            flexShrink = 1,
            fontColor = isCurrentTurn and { 254, 240, 138, 255 } or { 248, 250, 252, 255 },
        },
    }

    if player.isDealer then
        table.insert(nameRowChildren, UI.Panel {
            paddingHorizontal = isCompact and 4 or 6,
            paddingVertical = 1,
            backgroundColor = { 245, 158, 11, 255 },
            borderRadius = 4,
            flexShrink = 0,
            children = {
                UI.Label {
                    text = "庄",
                    fontSize = isCompact and 9 or 10,
                    fontColor = { 15, 23, 42, 255 },
                }
            }
        })
    end

    local headerRowChildren = {
        UI.Panel {
            flexDirection = "row",
            alignItems = "center",
            flexShrink = 1,
            gap = isCompact and 3 or 5,
            children = nameRowChildren,
        },
        UI.Panel {
            paddingHorizontal = isCompact and 5 or 7,
            paddingVertical = 1,
            backgroundColor = isLowCards and { 220, 38, 38, 245 } or { 30, 58, 138, 235 },
            borderRadius = 5,
            borderWidth = 1,
            borderColor = isLowCards and { 252, 165, 165, 220 } or { 96, 165, 250, 140 },
            flexShrink = 0,
            children = {
                UI.Label {
                    text = (isLowCards and "⚠" or "🂠") .. tostring(handCount) .. "张",
                    fontSize = isCompact and 10 or 11,
                    fontColor = { 255, 255, 255, 255 },
                }
            }
        },
    }

    local children = {
        -- 第一行：席位 + 名称 + 庄家标签 + 剩余牌数
        UI.Panel {
            flexDirection = "row",
            alignItems = "center",
            justifyContent = "space-between",
            width = "100%",
            gap = 4,
            children = headerRowChildren,
        },
        -- 第二行：积分 + 当前行动状态气泡（始终固定为两行，避免高度跳动）
        UI.Panel {
            flexDirection = "row",
            alignItems = "center",
            justifyContent = "space-between",
            width = "100%",
            marginTop = isCompact and 3 or 5,
            gap = 4,
            children = {
                UI.Label {
                    text = "💰 " .. tostring(player.score),
                    fontSize = isCompact and 10 or 11,
                    flexShrink = 1,
                    fontColor = { 253, 224, 71, 220 },
                },
                UI.Panel {
                    paddingHorizontal = isCompact and 6 or 8,
                    paddingVertical = 1,
                    backgroundColor = actionBg,
                    borderRadius = 6,
                    flexShrink = 1,
                    children = {
                        UI.Label {
                            text = actionText,
                            fontSize = isCompact and 10 or 11,
                            flexShrink = 1,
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
        maxWidth = isCompact and 178 or 215,
        paddingHorizontal = isCompact and 7 or 10,
        paddingVertical = isCompact and 5 or 7,
        backgroundColor = bgColor,
        borderRadius = isCompact and 9 or 12,
        borderWidth = isCurrentTurn and 2 or 1,
        borderColor = borderColor,
        children = children,
    }
end

return CardView
