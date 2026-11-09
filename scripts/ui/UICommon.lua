-- scripts/ui/UICommon.lua
-- 干瞪眼通用 UI 工具库：屏幕度量计算、紧凑无图标按钮、牌型压牌提示文字

local UI = require("urhox-libs/UI")
local Card = require("core/Card")
local CardPattern = require("core/CardPattern")

local UICommon = {}

-- 获取当前屏幕逻辑尺寸与移动端全场景自适应度量（屏幕比例、横竖屏、安全区）
function UICommon.getViewportMetrics()
    local w = (UI.GetWidth and UI.GetWidth()) or 0
    local h = (UI.GetHeight and UI.GetHeight()) or 0
    if (w <= 0 or h <= 0) and graphics then
        local scale = (UI.GetScale and UI.GetScale()) or 1
        if scale <= 0 then scale = 1 end
        w = (graphics.width or 960) / scale
        h = (graphics.height or 540) / scale
    end
    if w <= 0 then w = 960 end
    if h <= 0 then h = 540 end

    local isPortrait = (h > w)
    local isNarrow = (w < 720)
    local isVeryNarrow = (w < 500)
    local isShort = (h < 520)
    local isVeryShort = (h < 400)
    local isCompact = isNarrow or isShort
    local isMobile = isCompact or isPortrait

    return {
        width = w,
        height = h,
        isPortrait = isPortrait,
        isNarrow = isNarrow,
        isVeryNarrow = isVeryNarrow,
        isShort = isShort,
        isVeryShort = isVeryShort,
        isCompact = isCompact,
        isMobile = isMobile,
    }
end

-- 创建高质感按钮（纯文字与色彩层级，强化移动端触控目标大小、防误触、防文字截断）
function UICommon.createCompactButton(opts)
    local variant = opts.variant or "secondary"
    local isCompact = opts.isCompact or false

    local defaultHeight = isCompact and 34 or 38
    local defaultPaddingH = isCompact and 10 or 16
    local defaultFontSize = isCompact and 12 or 13

    local bgColor = { 24, 36, 54, 238 }
    local borderColor = { 100, 116, 139, 195 }
    local textColor = { 241, 245, 249, 255 }
    local borderW = 1

    if variant == "primary" then
        -- 皇家香槟金主按钮（出牌/开局/继续）
        bgColor = { 218, 165, 32, 248 }
        borderColor = { 254, 243, 199, 255 }
        textColor = { 15, 23, 42, 255 }
        borderW = 1.5
    elseif variant == "success" then
        -- 翡翠绿高亮按钮（继续未完对局）
        bgColor = { 16, 158, 108, 242 }
        borderColor = { 167, 243, 208, 245 }
        textColor = { 240, 253, 244, 255 }
        borderW = 1.5
    elseif variant == "warning" then
        -- 琥珀暖金按钮（智能提示/排行榜）
        bgColor = { 110, 56, 18, 238 }
        borderColor = { 245, 158, 11, 225 }
        textColor = { 254, 243, 199, 255 }
        borderW = 1.2
    elseif variant == "info" then
        -- 深海青蓝按钮（重选/查看）
        bgColor = { 20, 68, 92, 235 }
        borderColor = { 56, 189, 248, 190 }
        textColor = { 224, 242, 254, 255 }
        borderW = 1
    elseif variant == "danger" then
        -- 勃艮第红按钮（重置存档）
        bgColor = { 136, 24, 36, 232 }
        borderColor = { 248, 113, 113, 200 }
        textColor = { 254, 226, 226, 255 }
        borderW = 1
    end

    local btnHeight = opts.height or defaultHeight
    local minTouchHeight = isCompact and 30 or 34
    local btnMinHeight = opts.minHeight or (opts.height and opts.height or minTouchHeight)

    local btnFlexShrink = 0
    if opts.flexShrink ~= nil then
        btnFlexShrink = opts.flexShrink
    elseif opts.flex ~= nil and opts.flex > 0 then
        btnFlexShrink = 1
    end

    return UI.Panel {
        id = opts.id,
        height = btnHeight,
        minHeight = btnMinHeight,
        width = opts.width,
        minWidth = opts.minWidth,
        maxWidth = opts.maxWidth,
        flex = opts.flex,
        flexGrow = opts.flexGrow,
        flexShrink = btnFlexShrink,
        paddingHorizontal = opts.paddingHorizontal or defaultPaddingH,
        paddingVertical = opts.paddingVertical or 2,
        backgroundColor = bgColor,
        borderRadius = opts.borderRadius or (isCompact and 8 or 10),
        borderWidth = borderW,
        borderColor = borderColor,
        justifyContent = "center",
        alignItems = "center",
        onClick = opts.onClick,
        children = {
            UI.Label {
                text = opts.text or "",
                fontSize = opts.fontSize or defaultFontSize,
                fontWeight = opts.fontWeight or (variant == "primary" and "bold" or "normal"),
                flexShrink = 0,
                fontColor = textColor,
            }
        }
    }
end

-- 计算压牌所需的目标提示文字
function UICommon.getBeatRequirementHint(targetPattern)
    if not targetPattern or targetPattern.type == CardPattern.Type.INVALID then
        return "自由出牌：请出任意合法牌型"
    end

    if targetPattern.type == CardPattern.Type.ROCKET then
        return "王炸无敌，场上无人可压"
    end

    if targetPattern.isBomb then
        return "需更大的同级炸弹或更高阶炸弹压牌"
    end

    local nextRank = targetPattern.mainRank + 1
    if targetPattern.type == CardPattern.Type.SINGLE then
        if nextRank < 15 then
            return string.format("压牌要求：需【单张%s】、【单张2】或【炸弹】", Card.RankNames[nextRank])
        elseif nextRank == 15 then
            return "压牌要求：需【单张2】或【炸弹】"
        else
            return "单张2已是最大单牌，仅【炸弹】可压"
        end
    elseif targetPattern.type == CardPattern.Type.PAIR then
        if nextRank < 15 then
            return string.format("压牌要求：需【对%s】、【对2】或【炸弹】", Card.RankNames[nextRank])
        elseif nextRank == 15 then
            return "压牌要求：需【对2】或【炸弹】"
        else
            return "对2已是最大对子，仅【炸弹】可压"
        end
    elseif targetPattern.type == CardPattern.Type.STRAIGHT then
        local nextEnd = targetPattern.maxRank + 1
        if nextEnd <= 14 then
            return string.format("压牌要求：需【顺子 %s~%s】(%d张) 或【炸弹】",
                Card.RankNames[nextRank], Card.RankNames[nextEnd], targetPattern.count)
        else
            return "顺子已到A封顶，仅【炸弹】可压"
        end
    elseif targetPattern.type == CardPattern.Type.CONSECUTIVE_PAIRS then
        local nextEnd = targetPattern.maxRank + 1
        if nextEnd <= 14 then
            return string.format("压牌要求：需【连对 %s%s~%s%s】或【炸弹】",
                Card.RankNames[nextRank], Card.RankNames[nextRank],
                Card.RankNames[nextEnd], Card.RankNames[nextEnd])
        else
            return "连对已到AA封顶，仅【炸弹】可压"
        end
    end

    return "请出大1点的同牌型或炸弹"
end

return UICommon
