-- scripts/ui/CardView.lua
-- 扑克牌面与玩家席位 UI 渲染组件（精致高品质矢量扑克风格 + 移动端自适应布局）
-- 注意：严禁使用 MiSans 字体不支持的彩色 Emoji，统一使用矢量面板与标准扑克符号 (♠ ♥ ♣ ♦ ★ ☆ ◆ ◇ •)

local UI = require("urhox-libs/UI")
local Card = require("core/Card")

local CardView = {}

-- 经典高品质扑克配色常量
local COLOR_RED = { 202, 34, 48, 255 }         -- 勃艮第红（红桃/方片）
local COLOR_BLACK = { 22, 30, 46, 255 }        -- 曜石黑（黑桃/梅花）
local COLOR_SMALL_JOKER = { 62, 54, 190, 255 } -- 皇家靛蓝（小王）
local COLOR_BIG_JOKER = { 206, 28, 42, 255 }   -- 皇家绯红（大王）
local COLOR_GOLD = { 218, 165, 32, 255 }       -- 香槟金

-- 座位专属主题色（用于区分不同 AI 对手席位徽章）
local SEAT_THEMES = {
    [2] = { bg = { 26, 54, 93, 245 }, border = { 96, 165, 250, 200 }, tag = "西席" },
    [3] = { bg = { 76, 29, 149, 245 }, border = { 192, 132, 252, 200 }, tag = "北席" },
    [4] = { bg = { 19, 78, 74, 245 }, border = { 45, 212, 191, 200 }, tag = "东席" },
}

-- 创建单张高品质扑克牌 UI 控件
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

    -- 牌面底色与边框状态：选中态（香槟暖金高亮） / 新摸态（翡翠微光） / 普通态（丝光象牙白）
    local bgColor = isSelected and { 255, 249, 224, 255 }
        or (isNewDrawn and { 238, 253, 246, 255 } or { 251, 250, 246, 255 })
    local borderColor = isSelected and { 234, 179, 8, 255 }
        or (isNewDrawn and { 16, 185, 129, 245 }
        or (isPowerTwo and { 212, 160, 23, 210 } or { 186, 196, 210, 245 }))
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

    -- 大小王专属百搭牌面
    if card.isJoker then
        local isBig = (card.rank == 17)
        local jokerTitle = isBig and "大王" or "小王"
        local jokerBg = isSelected and { 255, 248, 220, 255 }
            or (isBig and { 254, 246, 246, 255 } or { 245, 247, 254, 255 })
        local jokerBorder = isSelected and { 234, 179, 8, 255 }
            or (isBig and { 210, 38, 56, 225 } or { 72, 62, 208, 225 })
        local badgeBg = isBig and { 254, 226, 226, 255 } or { 224, 231, 255, 255 }

        local jokerChildren = {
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
                paddingHorizontal = tinyCard and 2 or 5,
                paddingVertical = 1,
                backgroundColor = badgeBg,
                borderRadius = 5,
                borderWidth = 1,
                borderColor = isBig and { 248, 150, 150, 200 } or { 155, 170, 248, 200 },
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
        }

        if not tinyCard or isNewDrawn then
            table.insert(jokerChildren, UI.Panel {
                width = "100%",
                flexDirection = "row",
                justifyContent = "flex-end",
                flexShrink = 1,
                children = {
                    UI.Label {
                        text = isNewDrawn and "新摸" or "JOKER",
                        fontSize = math.max(7, bottomFontSize - 1),
                        flexShrink = 1,
                        fontColor = isNewDrawn and { 16, 185, 129, 255 } or { textColor[1], textColor[2], textColor[3], 165 },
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
            backgroundColor = jokerBg,
            borderRadius = cornerRadius,
            borderWidth = (isSelected or isNewDrawn) and 2.5 or 1.8,
            borderColor = jokerBorder,
            padding = cardPadding,
            justifyContent = "space-between",
            alignItems = "center",
            onClick = opts.onClick,
            children = jokerChildren,
        }
    end

    -- 普通牌面（3~A 及 通压王牌2）
    local rankStr = Card.RankNames[card.rank] or tostring(card.rank)
    local suitStr = Card.SuitNames[card.suit] or ""

    -- 中央花色底纹徽章光圈色
    local centerBadgeBg = card.isRed
        and { 252, 228, 230, isSelected and 155 or 95 }
        or { 226, 232, 240, isSelected and 165 or 105 }
    if isPowerTwo then
        centerBadgeBg = { 254, 240, 195, 185 }
    end

    local bottomTagText = rankStr
    local bottomTagColor = { textColor[1], textColor[2], textColor[3], 170 }
    if isNewDrawn then
        bottomTagText = "新摸"
        bottomTagColor = { 16, 185, 129, 255 }
    elseif isPowerTwo and not tinyCard then
        bottomTagText = "★通压"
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

-- 创建精致 AI 对手席位面板（矢量徽章、微型牌背计数与状态胶囊，自适应移动端宽度与高度）
function CardView.createOpponentWidget(player, isCurrentTurn, opts)
    opts = opts or {}
    local isCompact = opts.isCompact or false
    local handCount = player:getHandCount()
    local isLowCards = (handCount <= 2 and handCount > 0)

    local seatTheme = SEAT_THEMES[player.id] or SEAT_THEMES[2]
    local borderColor = isCurrentTurn and { 234, 179, 8, 255 }
        or (isLowCards and { 239, 68, 68, 215 } or { 71, 85, 105, 185 })
    local bgColor = isCurrentTurn and { 18, 56, 43, 245 } or { 11, 22, 36, 232 }

    -- 状态标签文本与颜色（纯矢量几何符号，零缺失字符）
    local actionText = "• 待命"
    local actionBg = { 30, 41, 59, 200 }
    local actionColor = { 148, 163, 184, 255 }

    if isCurrentTurn then
        actionText = "◆ 思考中"
        actionBg = { 218, 165, 32, 240 }
        actionColor = { 15, 23, 42, 255 }
    elseif player.lastAction == "PASS" then
        actionText = "✕ 不出"
        actionBg = { 51, 65, 85, 230 }
        actionColor = { 203, 213, 225, 255 }
    elseif player.lastAction == "DRAW" then
        actionText = "◆ 补牌+1"
        actionBg = { 14, 116, 144, 235 }
        actionColor = { 224, 242, 254, 255 }
    elseif player.lastAction == "PLAY" and player.lastPatternDesc ~= "" then
        actionText = "▶ " .. player.lastPatternDesc
        actionBg = { 21, 128, 61, 235 }
        actionColor = { 240, 253, 244, 255 }
    end

    -- 左侧席位徽章 + 名字 + 庄家金印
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
                    fontColor = { 241, 245, 249, 255 },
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
            paddingHorizontal = isCompact and 4 or 5,
            paddingVertical = 1,
            backgroundColor = { 218, 165, 32, 255 },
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
            backgroundColor = isLowCards and { 185, 28, 28, 245 } or { 23, 43, 77, 235 },
            borderRadius = 5,
            borderWidth = 1,
            borderColor = isLowCards and { 252, 165, 165, 220 } or { 96, 165, 250, 140 },
            flexShrink = 0,
            children = {
                UI.Label {
                    text = (isLowCards and "★余" or "♠余") .. tostring(handCount) .. "张",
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
        -- 第二行：积分 + 当前行动状态胶囊（固定两行高度，绝不跳动）
        UI.Panel {
            flexDirection = "row",
            alignItems = "center",
            justifyContent = "space-between",
            width = "100%",
            marginTop = isCompact and 3 or 5,
            gap = 4,
            children = {
                UI.Label {
                    text = "◆ 积分 " .. tostring(player.score),
                    fontSize = isCompact and 10 or 11,
                    flexShrink = 1,
                    fontColor = { 234, 198, 118, 235 },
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
        maxWidth = isCompact and 180 or 220,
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
