-- scripts/ui/VfxManager.lua
-- 干瞪眼纯文字流光视觉动效管理器（王炸、四炸、三炸、春天、全关、留王、王牌2通压、顺子连对、自动摸牌特效）
-- 严格遵循无矢量图标/无Emoji规范，全部采用绝对定位悬浮层 (pointerEvents = "none")，绝不改变底部手牌区固定布局

local UI = require("urhox-libs/UI")
local CardPattern = require("core/CardPattern")
local CardView = require("ui/CardView")

local VfxManager = {}

-- 当前激活的主横幅动效状态
local activeBanner_ = nil
-- 出牌飞行动画状态
local activeFlight_ = nil
-- 中央出牌舞台脉冲计时器
local stagePulseTimer_ = 0
local stagePulseDuration_ = 0
local stagePulseTheme_ = "normal"
-- 历史触发记录（便于自动化测试校验）
local vfxHistory_ = {}

-- 预设视觉主题配色（纯色值与多层边框，无任何特殊符号）
local THEMES = {
    ROCKET = {
        flashColor = { 185, 28, 28, 78 },
        outerBg = { 48, 8, 14, 246 },
        innerBg = { 88, 14, 24, 248 },
        outerBorder = { 253, 224, 71, 255 },
        innerBorder = { 248, 113, 113, 235 },
        badgeBg = { 218, 165, 32, 255 },
        badgeText = { 15, 23, 42, 255 },
        titleColor = { 254, 240, 138, 255 },
        subColor = { 254, 202, 202, 255 },
        barColor = { 250, 204, 21, 255 },
        duration = 1.85,
    },
    BOMB_4 = {
        flashColor = { 180, 83, 9, 64 },
        outerBg = { 45, 18, 8, 244 },
        innerBg = { 78, 30, 12, 246 },
        outerBorder = { 251, 191, 36, 255 },
        innerBorder = { 249, 115, 22, 225 },
        badgeBg = { 245, 158, 11, 255 },
        badgeText = { 15, 23, 42, 255 },
        titleColor = { 254, 243, 199, 255 },
        subColor = { 253, 186, 116, 255 },
        barColor = { 245, 158, 11, 255 },
        duration = 1.55,
    },
    BOMB_3 = {
        flashColor = { 146, 64, 14, 48 },
        outerBg = { 38, 20, 10, 240 },
        innerBg = { 66, 32, 14, 244 },
        outerBorder = { 234, 179, 8, 245 },
        innerBorder = { 217, 119, 6, 215 },
        badgeBg = { 218, 165, 32, 255 },
        badgeText = { 15, 23, 42, 255 },
        titleColor = { 254, 240, 138, 255 },
        subColor = { 253, 224, 71, 245 },
        barColor = { 234, 179, 8, 255 },
        duration = 1.35,
    },
    SPRING = {
        flashColor = { 16, 185, 129, 62 },
        outerBg = { 8, 42, 30, 246 },
        innerBg = { 14, 68, 48, 248 },
        outerBorder = { 250, 204, 21, 255 },
        innerBorder = { 52, 211, 153, 235 },
        badgeBg = { 250, 204, 21, 255 },
        badgeText = { 15, 23, 42, 255 },
        titleColor = { 254, 240, 138, 255 },
        subColor = { 167, 243, 208, 255 },
        barColor = { 52, 211, 153, 255 },
        duration = 2.10,
    },
    SHUTOUT = {
        flashColor = { 153, 27, 27, 52 },
        outerBg = { 36, 14, 24, 244 },
        innerBg = { 64, 20, 38, 246 },
        outerBorder = { 244, 114, 182, 245 },
        innerBorder = { 251, 191, 36, 215 },
        badgeBg = { 244, 63, 94, 255 },
        badgeText = { 255, 255, 255, 255 },
        titleColor = { 254, 240, 138, 255 },
        subColor = { 251, 207, 232, 255 },
        barColor = { 244, 63, 94, 255 },
        duration = 1.85,
    },
    JOKER_PENALTY = {
        flashColor = { 109, 40, 217, 50 },
        outerBg = { 28, 16, 48, 244 },
        innerBg = { 48, 24, 78, 246 },
        outerBorder = { 250, 204, 21, 245 },
        innerBorder = { 192, 132, 252, 225 },
        badgeBg = { 168, 85, 247, 255 },
        badgeText = { 255, 255, 255, 255 },
        titleColor = { 254, 240, 138, 255 },
        subColor = { 233, 213, 255, 255 },
        barColor = { 192, 132, 252, 255 },
        duration = 1.85,
    },
    POWER_2 = {
        flashColor = nil,
        outerBg = { 14, 42, 58, 238 },
        innerBg = { 20, 62, 84, 242 },
        outerBorder = { 56, 189, 248, 245 },
        innerBorder = { 250, 204, 21, 200 },
        badgeBg = { 56, 189, 248, 255 },
        badgeText = { 15, 23, 42, 255 },
        titleColor = { 224, 242, 254, 255 },
        subColor = { 254, 240, 138, 245 },
        barColor = { 56, 189, 248, 255 },
        duration = 0.95,
    },
    COMBO = {
        flashColor = nil,
        outerBg = { 12, 46, 36, 238 },
        innerBg = { 18, 68, 52, 242 },
        outerBorder = { 218, 165, 32, 240 },
        innerBorder = { 74, 222, 128, 205 },
        badgeBg = { 16, 185, 129, 255 },
        badgeText = { 15, 23, 42, 255 },
        titleColor = { 254, 240, 138, 255 },
        subColor = { 167, 243, 208, 245 },
        barColor = { 74, 222, 128, 255 },
        duration = 0.95,
    },
    AUTO_DRAW = {
        flashColor = nil,
        outerBg = { 14, 38, 52, 235 },
        innerBg = { 20, 54, 74, 240 },
        outerBorder = { 218, 165, 32, 220 },
        innerBorder = { 56, 189, 248, 185 },
        badgeBg = { 218, 165, 32, 255 },
        badgeText = { 15, 23, 42, 255 },
        titleColor = { 254, 240, 138, 255 },
        subColor = { 186, 230, 253, 245 },
        barColor = { 218, 165, 32, 255 },
        duration = 1.05,
    },
}

-- 内部辅助：按比例缩放颜色透明度
local function scaleAlpha(color, factor)
    if not color then return nil end
    local a = math.floor((color[4] or 255) * math.max(0, math.min(1, factor)))
    return { color[1], color[2], color[3], a }
end

-- 触发指定动效横幅
function VfxManager.triggerBanner(themeKey, badgeLabel, titleText, subtitleText, customDuration)
    local theme = THEMES[themeKey] or THEMES.COMBO
    local dur = customDuration or theme.duration or 1.2
    activeBanner_ = {
        themeKey = themeKey,
        theme = theme,
        badgeLabel = badgeLabel or "牌局特效",
        titleText = titleText or "",
        subtitleText = subtitleText or "",
        elapsed = 0,
        duration = dur,
    }
    table.insert(vfxHistory_, {
        themeKey = themeKey,
        badgeLabel = badgeLabel,
        titleText = titleText,
        subtitleText = subtitleText,
    })
    if #vfxHistory_ > 32 then
        table.remove(vfxHistory_, 1)
    end
end

-- 触发中央舞台脉冲动效
function VfxManager.triggerStagePulse(themeKey, duration)
    stagePulseTheme_ = themeKey or "normal"
    stagePulseDuration_ = duration or 0.65
    stagePulseTimer_ = stagePulseDuration_
end

-- 触发卡牌从指定席位抛掷飞向中央出牌舞台的平滑动效
function VfxManager.triggerCardFly(cards, startPos, targetPos, duration, onComplete)
    if not cards or #cards == 0 then
        if onComplete then onComplete() end
        return
    end
    activeFlight_ = {
        cards = cards,
        startPos = startPos or { x = 0, y = 0 },
        targetPos = targetPos or { x = 0, y = 0 },
        duration = duration or 0.28,
        elapsed = 0,
        onComplete = onComplete,
    }
end

function VfxManager.isFlying()
    return activeFlight_ ~= nil
end

-- 根据出牌牌型触发对应视觉特效与卡牌飞行动画
function VfxManager.onCardPlayed(playerName, pattern, cards, playerIdx, vp)
    if not pattern then return end
    local pName = playerName or "玩家"

    -- 若传入所出卡牌与席位，触发弧线出牌飞行动画
    if cards and #cards > 0 and playerIdx and vp then
        local w = vp.width or 400
        local h = vp.height or 600
        local startX = w * 0.5
        local startY = h - 72

        if playerIdx == 2 then
            -- 西席 (左侧)
            startX = math.max(30, w * 0.13)
            startY = h * 0.38
        elseif playerIdx == 3 then
            -- 北席 (上方)
            startX = w * 0.50
            startY = math.max(40, h * 0.14)
        elseif playerIdx == 4 then
            -- 东席 (右侧)
            startX = math.min(w - 30, w * 0.87)
            startY = h * 0.38
        end

        local targetX = w * 0.5
        local targetY = h * 0.44

        VfxManager.triggerCardFly(cards, { x = startX, y = startY }, { x = targetX, y = targetY }, 0.28)
    end

    if pattern.type == CardPattern.Type.ROCKET or pattern.type == "ROCKET" then
        VfxManager.triggerStagePulse("ROCKET", 1.8)
        VfxManager.triggerBanner(
            "ROCKET",
            "至 高 王 炸",
            "王 炸 · 天 尊 无 敌",
            string.format("%s 打出双王  |  公共倍数翻 4 倍", pName)
        )
    elseif pattern.type == CardPattern.Type.BOMB_4 or pattern.type == "BOMB_4" then
        VfxManager.triggerStagePulse("BOMB_4", 1.5)
        VfxManager.triggerBanner(
            "BOMB_4",
            "四 炸 翻 倍",
            string.format("四 炸 轰 鸣 · %s", pattern.description),
            string.format("%s 强势压制  |  公共倍数翻 4 倍", pName)
        )
    elseif pattern.type == CardPattern.Type.BOMB_3 or pattern.type == "BOMB_3" then
        VfxManager.triggerStagePulse("BOMB_3", 1.3)
        VfxManager.triggerBanner(
            "BOMB_3",
            "三 炸 翻 倍",
            string.format("三 炸 破 阵 · %s", pattern.description),
            string.format("%s 炸弹开路  |  公共倍数翻 2 倍", pName)
        )
    elseif pattern.type == CardPattern.Type.STRAIGHT or pattern.type == "STRAIGHT" then
        VfxManager.triggerStagePulse("COMBO", 0.9)
        VfxManager.triggerBanner(
            "COMBO",
            "顺 子 连 击",
            string.format("行 云 流 水 · %s", pattern.description),
            string.format("%s 打出连续顺子", pName)
        )
    elseif pattern.type == CardPattern.Type.CONSECUTIVE_PAIRS or pattern.type == "CONSECUTIVE_PAIRS" then
        VfxManager.triggerStagePulse("COMBO", 0.9)
        VfxManager.triggerBanner(
            "COMBO",
            "连 对 压 制",
            string.format("双 龙 并 进 · %s", pattern.description),
            string.format("%s 打出连对组合", pName)
        )
    elseif pattern.mainRank == 15 then
        VfxManager.triggerStagePulse("POWER_2", 0.85)
        local isPair = (pattern.type == CardPattern.Type.PAIR or pattern.type == "PAIR")
        local title = isPair and "对 2 封 顶 · 通 压 全 场" or "王 牌 2 降 临 · 通 压 单 牌"
        VfxManager.triggerBanner(
            "POWER_2",
            "王 牌 通 压",
            title,
            string.format("%s 打出 %s", pName, pattern.description)
        )
    else
        VfxManager.triggerStagePulse("normal", 0.45)
    end
end

-- 一圈无人接牌自动摸牌动效
function VfxManager.onAutoDraw(ev)
    if not ev then return end
    VfxManager.triggerStagePulse("AUTO_DRAW", 0.75)
    if ev.replenished then
        VfxManager.triggerBanner(
            "AUTO_DRAW",
            "牌 堆 补 牌",
            "新 牌 入 局 · 自 动 摸 牌",
            string.format("一圈无人接牌，%s 已摸牌并开启自由领出", ev.playerName or "玩家")
        )
    end
end

-- 单局结算特效（春天 x4 / 全关个人 x2 / 留王个人翻倍）
function VfxManager.onRoundOver(info)
    if not info then return end
    if info.isSpring then
        VfxManager.triggerStagePulse("SPRING", 2.0)
        VfxManager.triggerBanner(
            "SPRING",
            "春 天 四 倍",
            "春 天 降 临 · 全 员 四 倍",
            string.format("%s 一气呵成获胜，其余家均未出牌（公共倍数 x4）", info.winnerName or "赢家")
        )
    elseif info.hasClosed and info.hasJokerPenalty then
        VfxManager.triggerStagePulse("SHUTOUT", 1.9)
        VfxManager.triggerBanner(
            "SHUTOUT",
            "全 关 叠 加 留 王",
            "全 关 封 锁 · 手 留 王 牌",
            "触发者个人倍数独立翻倍叠加（不影响其他玩家）"
        )
    elseif info.hasClosed then
        VfxManager.triggerStagePulse("SHUTOUT", 1.8)
        VfxManager.triggerBanner(
            "SHUTOUT",
            "个 人 全 关",
            "全 关 封 锁 · 个 人 翻 倍",
            string.format("%s 一张牌未出，仅该玩家个人结算翻 2 倍", info.closedNamesText or "对手")
        )
    elseif info.hasJokerPenalty then
        VfxManager.triggerStagePulse("JOKER_PENALTY", 1.8)
        VfxManager.triggerBanner(
            "JOKER_PENALTY",
            "留 王 翻 倍",
            "手 留 王 牌 · 个 人 翻 倍",
            string.format("%s 局终手留大小王，仅该玩家个人结算翻倍", info.jokerNamesText or "对手")
        )
    end
end

-- 每帧更新动效计时器；返回是否需要重绘 UI
function VfxManager.update(dt)
    local needRedraw = false

    if activeFlight_ then
        activeFlight_.elapsed = activeFlight_.elapsed + dt
        if activeFlight_.elapsed >= activeFlight_.duration then
            local cb = activeFlight_.onComplete
            activeFlight_ = nil
            if cb then
                cb()
            end
        end
        needRedraw = true
    end

    if stagePulseTimer_ > 0 then
        stagePulseTimer_ = stagePulseTimer_ - dt
        if stagePulseTimer_ <= 0 then
            stagePulseTimer_ = 0
        end
        needRedraw = true
    end

    if activeBanner_ then
        activeBanner_.elapsed = activeBanner_.elapsed + dt
        if activeBanner_.elapsed >= activeBanner_.duration then
            activeBanner_ = nil
        end
        needRedraw = true
    end

    return needRedraw
end

-- 获取中央出牌舞台的流光脉冲样式增强
function VfxManager.getStageStyle(isBombPlay)
    local baseBg = isBombPlay and { 62, 18, 24, 232 } or { 10, 44, 33, 228 }
    local baseBorder = isBombPlay and { 234, 179, 8, 240 } or { 218, 165, 32, 130 }
    local baseBorderW = isBombPlay and 2 or 1.5

    if stagePulseTimer_ <= 0 or stagePulseDuration_ <= 0 then
        return baseBg, baseBorder, baseBorderW
    end

    local ratio = math.max(0, math.min(1, stagePulseTimer_ / stagePulseDuration_))
    local wave = 0.5 + 0.5 * math.sin(ratio * math.pi * 4)

    if stagePulseTheme_ == "ROCKET" or stagePulseTheme_ == "BOMB_4" or stagePulseTheme_ == "BOMB_3" then
        local glowAlpha = math.floor(180 + 75 * wave)
        return { 76, 20, 28, 242 }, { 253, 224, 71, glowAlpha }, 2.5
    elseif stagePulseTheme_ == "POWER_2" then
        local glowAlpha = math.floor(165 + 90 * wave)
        return { 14, 52, 68, 238 }, { 56, 189, 248, glowAlpha }, 2.2
    elseif stagePulseTheme_ == "COMBO" then
        local glowAlpha = math.floor(165 + 90 * wave)
        return { 14, 58, 42, 238 }, { 74, 222, 128, glowAlpha }, 2.2
    else
        local glowAlpha = math.floor(145 + 95 * ratio)
        return baseBg, { 250, 204, 21, glowAlpha }, 2.0
    end
end

-- 构建悬浮动效层（position = "absolute", pointerEvents = "none"，绝不阻挡点击、绝不挤压手牌布局）
function VfxManager.buildOverlayWidget(vp)
    if not activeBanner_ and not activeFlight_ then
        return nil
    end

    local isCompact = vp and vp.isCompact or false
    local isNarrow = vp and vp.isNarrow or false
    local overlayChildren = {}

    -- 1. 出牌飞行动画渲染（卡牌从出牌席位弧线抛掷到桌面中央舞台）
    if activeFlight_ then
        local f = activeFlight_
        local p = math.max(0, math.min(1.0, f.elapsed / math.max(0.01, f.duration)))
        local ease = 1.0 - (1.0 - p) * (1.0 - p) -- ease-out quad
        local curX = f.startPos.x + (f.targetPos.x - f.startPos.x) * ease
        local curY = f.startPos.y + (f.targetPos.y - f.startPos.y) * ease
        local arc = math.sin(p * math.pi) * 36
        curY = curY - arc

        local cW = isNarrow and 34 or (isCompact and 40 or 46)
        local cH = math.floor(cW * 1.38)
        local count = #f.cards
        local cardGap = (count <= 3) and 4 or 2
        local totalCardsW = count * cW + math.max(0, count - 1) * cardGap

        local flyingWidgets = {}
        for _, card in ipairs(f.cards) do
            table.insert(flyingWidgets, CardView.createCardWidget(card, {
                width = cW,
                height = cH,
                isSmall = true,
                liftOffset = 0,
            }))
        end

        table.insert(overlayChildren, UI.Panel {
            id = "vfx_flying_cards",
            position = "absolute",
            pointerEvents = "none",
            left = math.floor(curX - totalCardsW * 0.5),
            top = math.floor(curY - cH * 0.5),
            flexDirection = "row",
            gap = cardGap,
            children = flyingWidgets,
        })
    end

    -- 2. 牌型 / 翻倍大横幅特效渲染
    local screenFlashColor = { 0, 0, 0, 0 }
    if activeBanner_ then
        local b = activeBanner_
        local theme = b.theme
        local p = math.max(0, math.min(1, b.elapsed / math.max(0.01, b.duration)))

        -- 入场与退场透明度包络
        local alphaFactor = 1.0
        if p < 0.12 then
            alphaFactor = p / 0.12
        elseif p > 0.78 then
            alphaFactor = (1.0 - p) / 0.22
        end
        alphaFactor = math.max(0.08, math.min(1.0, alphaFactor))

        -- 呼吸高光条宽度百分比
        local barPercent = math.max(15, math.min(100, math.floor((1.0 - p * 0.75) * 100)))

        -- 背景全屏瞬间闪光（仅在特效前 45% 时间内柔和显现并衰减）
        if theme.flashColor and p < 0.45 then
            local flashFactor = (1.0 - (p / 0.45)) ^ 1.8
            screenFlashColor = scaleAlpha(theme.flashColor, flashFactor)
        end

        local bannerWidget = UI.Panel {
            id = "vfx_banner_card",
            pointerEvents = "none",
            padding = 3,
            backgroundColor = scaleAlpha(theme.outerBg, alphaFactor),
            borderRadius = isCompact and 12 or 16,
            borderWidth = 2,
            borderColor = scaleAlpha(theme.outerBorder, alphaFactor),
            alignItems = "center",
            children = {
                -- 内层高对比度铭牌
                UI.Panel {
                    pointerEvents = "none",
                    paddingHorizontal = isCompact and 18 or 30,
                    paddingVertical = isCompact and 7 or 11,
                    backgroundColor = scaleAlpha(theme.innerBg, alphaFactor),
                    borderRadius = isCompact and 10 or 13,
                    borderWidth = 1,
                    borderColor = scaleAlpha(theme.innerBorder, alphaFactor),
                    alignItems = "center",
                    gap = isCompact and 2 or 4,
                    children = {
                        -- 顶部胶囊标签
                        UI.Panel {
                            pointerEvents = "none",
                            paddingHorizontal = isCompact and 8 or 12,
                            paddingVertical = 1,
                            backgroundColor = scaleAlpha(theme.badgeBg, alphaFactor),
                            borderRadius = 6,
                            children = {
                                UI.Label {
                                    text = b.badgeLabel,
                                    fontSize = isCompact and 9 or 11,
                                    fontColor = scaleAlpha(theme.badgeText, alphaFactor),
                                }
                            }
                        },
                        -- 主标题大字
                        UI.Label {
                            text = b.titleText,
                            fontSize = isCompact and 16 or 22,
                            fontColor = scaleAlpha(theme.titleColor, alphaFactor),
                        },
                        -- 副标题描述
                        UI.Label {
                            text = b.subtitleText,
                            fontSize = isCompact and 11 or 13,
                            fontColor = scaleAlpha(theme.subColor, alphaFactor),
                        },
                        -- 底部流光能量条
                        UI.Panel {
                            pointerEvents = "none",
                            width = tostring(barPercent) .. "%",
                            height = 2,
                            marginTop = 2,
                            backgroundColor = scaleAlpha(theme.barColor, alphaFactor),
                            borderRadius = 1,
                        }
                    }
                }
            }
        }
        table.insert(overlayChildren, bannerWidget)
    end

    return UI.Panel {
        id = "vfx_overlay_root",
        position = "absolute",
        top = 0,
        left = 0,
        right = 0,
        bottom = 0,
        pointerEvents = "none",
        backgroundColor = screenFlashColor,
        justifyContent = "flex-start",
        alignItems = "center",
        paddingTop = isCompact and 38 or 54,
        children = overlayChildren,
    }
end

function VfxManager.getActiveBanner()
    return activeBanner_
end

function VfxManager.getHistory()
    return vfxHistory_
end

function VfxManager.clear()
    activeBanner_ = nil
    activeFlight_ = nil
    stagePulseTimer_ = 0
    vfxHistory_ = {}
end

return VfxManager
