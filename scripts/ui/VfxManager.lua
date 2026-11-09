-- scripts/ui/VfxManager.lua
-- 干瞪眼纯文字流光视觉动效管理器（王炸、四炸、三炸、春天、全关重锁、留王、王牌2通压、顺子连对、自动摸牌、全屏庆贺、金币结算动效）
-- 严格遵循无矢量图标/无Emoji规范，全部采用绝对定位悬浮层 (pointerEvents = "none" / "box-none")，绝不挤压手牌布局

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

-- 屏幕物理震颤状态
local shakeTimer_ = 0
local shakeDuration_ = 0
local shakeIntensity_ = 0

-- 春天彩屑粒子池
local confettiParticles_ = {}

-- 全关重锁砸落动效状态
local lockSlam_ = nil

-- 金币结算飞行动画列表
local coinFlights_ = {}

-- 局终高光结算秀倒计时（> 0 时表示处于前置视效秀状态）
local settlementShowTimer_ = 0
local settlementShowDuration_ = 0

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

-- ============================================================================
-- 1. 屏幕震颤物理模拟算法
-- ============================================================================

function VfxManager.triggerScreenShake(intensity, duration)
    shakeIntensity_ = intensity or 6.0
    shakeDuration_ = duration or 0.35
    shakeTimer_ = shakeDuration_
end

function VfxManager.getScreenOffset()
    if shakeTimer_ <= 0 or shakeDuration_ <= 0 then
        return 0, 0
    end
    local ratio = math.max(0, math.min(1, shakeTimer_ / shakeDuration_))
    local decay = ratio * ratio -- 阻尼平方衰减，避免机械感
    local curAmp = shakeIntensity_ * decay
    local freq = 28
    local angle = (shakeDuration_ - shakeTimer_) * freq * math.pi * 2
    local ox = math.floor(math.sin(angle) * curAmp + 0.5)
    local oy = math.floor(math.cos(angle * 1.35) * (curAmp * 0.72) + 0.5)
    return ox, oy
end

-- ============================================================================
-- 2. 春天满屏庆贺彩屑粒子
-- ============================================================================

local CONFETTI_COLORS = {
    { 250, 204, 21, 240 },  -- 璀璨金黄
    { 251, 191, 36, 235 },  -- 琥珀金
    { 52, 211, 153, 240 },  -- 翡翠碧绿
    { 244, 63, 94, 240 },   -- 庆典玫红
    { 56, 189, 248, 235 },  -- 晴空亮蓝
    { 192, 132, 252, 235 }, -- 幻彩紫
}

function VfxManager.triggerConfetti(vp, count)
    confettiParticles_ = {}
    local w = vp and vp.width or 400
    local h = vp.height or 600
    local num = count or 36

    for i = 1, num do
        local color = CONFETTI_COLORS[((i - 1) % #CONFETTI_COLORS) + 1]
        local life = 1.9 + (math.random() * 0.7)
        table.insert(confettiParticles_, {
            x = math.random(8, math.max(16, w - 8)),
            y = -math.random(15, 90),
            vx = (math.random() - 0.5) * 60,
            vy = 105 + math.random(0, 140),
            w = math.random(7, 13),
            h = math.random(6, 12),
            swayFreq = 3.2 + math.random() * 3.5,
            swayAmp = 18 + math.random() * 22,
            color = color,
            life = life,
            maxLife = life,
        })
    end
end

-- ============================================================================
-- 3. 全关重锁砸落动效
-- ============================================================================

function VfxManager.triggerLockSlam(info, vp)
    lockSlam_ = {
        elapsed = 0,
        duration = 1.85,
        slammed = false,
        closedNamesText = (info and info.closedNamesText and info.closedNamesText ~= "") and info.closedNamesText or "对手",
    }
end

-- ============================================================================
-- 4. 金币喷射与席位吸收飞行动画
-- ============================================================================

local function getSeatPos(playerIdx, totalPlayers, vp)
    local w = vp and vp.width or 400
    local h = vp.height or 600
    local isCompact = vp and vp.isCompact or false

    if playerIdx == 1 then
        -- 南席 (真人)
        return { x = math.floor(w * 0.5), y = math.floor(h - (isCompact and 72 or 88)) }
    end

    local oppCount = (totalPlayers or 4) - 1
    local oppIndex = playerIdx - 1
    local yPos = isCompact and 80 or 98

    if oppCount == 3 then
        if oppIndex == 1 then
            return { x = math.floor(w * 0.20), y = yPos }
        elseif oppIndex == 2 then
            return { x = math.floor(w * 0.50), y = yPos }
        else
            return { x = math.floor(w * 0.80), y = yPos }
        end
    elseif oppCount == 2 then
        if oppIndex == 1 then
            return { x = math.floor(w * 0.32), y = yPos }
        else
            return { x = math.floor(w * 0.68), y = yPos }
        end
    else
        return { x = math.floor(w * 0.50), y = yPos }
    end
end

function VfxManager.triggerCoinFlow(winnerIdx, players, vp)
    coinFlights_ = {}
    if not winnerIdx or not players or #players <= 1 then
        return
    end

    local totalPlayers = #players
    local targetPos = getSeatPos(winnerIdx, totalPlayers, vp)

    for pIdx, p in ipairs(players) do
        if pIdx ~= winnerIdx then
            local startPos = getSeatPos(pIdx, totalPlayers, vp)
            local coinCount = 5
            for c = 1, coinCount do
                local delay = ((pIdx - 1) * 0.10) + ((c - 1) * 0.055)
                table.insert(coinFlights_, {
                    startPos = startPos,
                    targetPos = targetPos,
                    delay = delay,
                    duration = 0.50,
                    elapsed = 0,
                    arcHeight = 32 + ((c % 3) * 10),
                    driftX = ((c - 3) * 5),
                    completed = false,
                })
            end
        end
    end
end

-- ============================================================================
-- 5. 局终结算高光秀与即时跳过控制
-- ============================================================================

function VfxManager.isSettlementShowActive()
    return settlementShowTimer_ > 0
end

function VfxManager.skipSettlementShow()
    settlementShowTimer_ = 0
    lockSlam_ = nil
    coinFlights_ = {}
    confettiParticles_ = {}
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
            startX = math.max(30, w * 0.20)
            startY = vp.isCompact and 90 or 110
        elseif playerIdx == 3 then
            startX = w * 0.50
            startY = vp.isCompact and 90 or 110
        elseif playerIdx == 4 then
            startX = math.min(w - 30, w * 0.80)
            startY = vp.isCompact and 90 or 110
        end

        local targetX = w * 0.5
        local targetY = h * 0.44

        VfxManager.triggerCardFly(cards, { x = startX, y = startY }, { x = targetX, y = targetY }, 0.28)
    end

    if pattern.type == CardPattern.Type.ROCKET or pattern.type == "ROCKET" then
        VfxManager.triggerScreenShake(7.0, 0.40)
        VfxManager.triggerStagePulse("ROCKET", 1.8)
        VfxManager.triggerBanner(
            "ROCKET",
            "至 高 王 炸",
            "王 炸 · 天 尊 无 敌",
            string.format("%s 打出双王  |  公共倍数翻 4 倍", pName)
        )
    elseif pattern.type == CardPattern.Type.BOMB_4 or pattern.type == "BOMB_4" then
        VfxManager.triggerScreenShake(5.0, 0.32)
        VfxManager.triggerStagePulse("BOMB_4", 1.5)
        VfxManager.triggerBanner(
            "BOMB_4",
            "四 炸 翻 倍",
            string.format("四 炸 轰 鸣 · %s", pattern.description),
            string.format("%s 强势压制  |  公共倍数翻 4 倍", pName)
        )
    elseif pattern.type == CardPattern.Type.BOMB_3 or pattern.type == "BOMB_3" then
        VfxManager.triggerScreenShake(3.0, 0.22)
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

-- 单局结算特效（春天满屏彩屑庆贺 / 全关重锁砸落 / 留王 / 金币飞行动效）
function VfxManager.onRoundOver(info, vp)
    if not info then return end

    local dur = info.isSpring and 2.2 or 1.8
    settlementShowDuration_ = dur
    settlementShowTimer_ = dur

    if info.isSpring then
        VfxManager.triggerScreenShake(7.5, 0.45)
        VfxManager.triggerStagePulse("SPRING", 2.0)
        VfxManager.triggerConfetti(vp, 40)
        VfxManager.triggerBanner(
            "SPRING",
            "春 天 降 临 · 四 倍 狂 欢",
            "春 天 完 封 · 至 尊 四 倍",
            string.format("%s 一气呵成，其余三家一张未出（公共倍数 x4）", info.winnerName or "赢家"),
            2.2
        )
    elseif info.hasClosed then
        VfxManager.triggerStagePulse("SHUTOUT", 1.8)
        VfxManager.triggerLockSlam(info, vp)
    elseif info.hasJokerPenalty then
        VfxManager.triggerScreenShake(4.5, 0.28)
        VfxManager.triggerStagePulse("JOKER_PENALTY", 1.8)
        VfxManager.triggerBanner(
            "JOKER_PENALTY",
            "留 王 翻 倍",
            "手 留 王 牌 · 个 人 翻 倍",
            string.format("%s 局终手留大小王，个人结算翻倍惩罚", info.jokerNamesText or "对手"),
            1.85
        )
    else
        VfxManager.triggerStagePulse("normal", 0.6)
        VfxManager.triggerBanner(
            "COMBO",
            "牌 局 胜 利",
            string.format("%s 率先出完手牌", info.winnerName or "赢家"),
            "金币划转结算中，胜负已定",
            1.6
        )
    end

    if info.winnerIdx and info.players then
        VfxManager.triggerCoinFlow(info.winnerIdx, info.players, vp)
    end
end

-- 每帧更新动效计时器；返回是否需要重绘 UI
function VfxManager.update(dt)
    local needRedraw = false

    -- 屏幕震颤更新
    if shakeTimer_ > 0 then
        shakeTimer_ = shakeTimer_ - dt
        if shakeTimer_ <= 0 then
            shakeTimer_ = 0
        end
        needRedraw = true
    end

    -- 结算秀倒计时更新
    if settlementShowTimer_ > 0 then
        settlementShowTimer_ = settlementShowTimer_ - dt
        if settlementShowTimer_ <= 0 then
            settlementShowTimer_ = 0
        end
        needRedraw = true
    end

    -- 全关重锁砸落更新
    if lockSlam_ then
        lockSlam_.elapsed = lockSlam_.elapsed + dt
        if not lockSlam_.slammed and lockSlam_.elapsed >= 0.28 then
            lockSlam_.slammed = true
            VfxManager.triggerScreenShake(8.5, 0.36)
        end
        if lockSlam_.elapsed >= lockSlam_.duration then
            lockSlam_ = nil
        end
        needRedraw = true
    end

    -- 春天彩屑粒子更新
    if #confettiParticles_ > 0 then
        local aliveCount = 0
        for _, cp in ipairs(confettiParticles_) do
            if cp.life > 0 then
                cp.life = cp.life - dt
                cp.y = cp.y + cp.vy * dt
                local sway = math.sin((cp.maxLife - cp.life) * cp.swayFreq) * (cp.swayAmp * dt)
                cp.x = cp.x + cp.vx * dt + sway
                aliveCount = aliveCount + 1
            end
        end
        if aliveCount > 0 then
            needRedraw = true
        else
            confettiParticles_ = {}
        end
    end

    -- 金币飞行动画更新
    if #coinFlights_ > 0 then
        local anyAlive = false
        for _, coin in ipairs(coinFlights_) do
            if not coin.completed then
                coin.elapsed = coin.elapsed + dt
                if coin.elapsed >= (coin.delay + coin.duration) then
                    coin.completed = true
                else
                    anyAlive = true
                end
            end
        end
        if anyAlive then
            needRedraw = true
        else
            coinFlights_ = {}
        end
    end

    -- 卡牌飞行更新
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

    -- 中央舞台脉冲更新
    if stagePulseTimer_ > 0 then
        stagePulseTimer_ = stagePulseTimer_ - dt
        if stagePulseTimer_ <= 0 then
            stagePulseTimer_ = 0
        end
        needRedraw = true
    end

    -- 大横幅计时更新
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

-- 构建悬浮动效层（position = "absolute", pointerEvents = "box-none"）
function VfxManager.buildOverlayWidget(vp, context)
    local hasAnyVfx = activeBanner_ or activeFlight_ or lockSlam_
        or (#confettiParticles_ > 0) or (#coinFlights_ > 0)
        or (settlementShowTimer_ > 0)

    if not hasAnyVfx then
        return nil
    end

    local isCompact = vp and vp.isCompact or false
    local isNarrow = vp and vp.isNarrow or false
    local overlayChildren = {}

    -- 1. 出牌飞行动画渲染（卡牌从出牌席位弧线抛掷到桌面中央舞台）
    if activeFlight_ then
        local f = activeFlight_
        local p = math.max(0, math.min(1.0, f.elapsed / math.max(0.01, f.duration)))
        local ease = 1.0 - (1.0 - p) * (1.0 - p)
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

    -- 2. 春天彩屑粒子渲染
    if #confettiParticles_ > 0 then
        for _, cp in ipairs(confettiParticles_) do
            if cp.life > 0 then
                local lifeRatio = cp.life / cp.maxLife
                local alpha = math.floor(255 * math.min(1.0, lifeRatio * 1.4))
                local colorWithAlpha = { cp.color[1], cp.color[2], cp.color[3], alpha }
                table.insert(overlayChildren, UI.Panel {
                    pointerEvents = "none",
                    position = "absolute",
                    left = math.floor(cp.x),
                    top = math.floor(cp.y),
                    width = cp.w,
                    height = cp.h,
                    backgroundColor = colorWithAlpha,
                    borderRadius = 2,
                })
            end
        end
    end

    -- 3. 金币结算飞行动画渲染（从输家席位弧线抛向赢家席位）
    if #coinFlights_ > 0 then
        for _, coin in ipairs(coinFlights_) do
            if coin.elapsed >= coin.delay and not coin.completed then
                local flightTime = coin.elapsed - coin.delay
                local p = math.max(0, math.min(1.0, flightTime / coin.duration))
                local ease = 1.0 - (1.0 - p) * (1.0 - p)
                local curX = coin.startPos.x + (coin.targetPos.x - coin.startPos.x) * ease + (coin.driftX or 0)
                local curY = coin.startPos.y + (coin.targetPos.y - coin.startPos.y) * ease
                local arc = math.sin(p * math.pi) * coin.arcHeight
                curY = curY - arc

                table.insert(overlayChildren, UI.Panel {
                    pointerEvents = "none",
                    position = "absolute",
                    left = math.floor(curX - 16),
                    top = math.floor(curY - 10),
                    paddingHorizontal = 5,
                    paddingVertical = 1,
                    backgroundColor = { 245, 158, 11, 245 },
                    borderRadius = 8,
                    borderWidth = 1,
                    borderColor = { 253, 224, 71, 255 },
                    children = {
                        UI.Label {
                            text = "金币",
                            fontSize = 9,
                            fontColor = { 15, 23, 42, 255 },
                        }
                    }
                })
            end
        end
    end

    -- 4. 全关重锁砸落动效渲染（重度下砸与回弹）
    if lockSlam_ then
        local ls = lockSlam_
        local dropT = math.min(1.0, ls.elapsed / 0.28)
        local targetY = isCompact and 36 or 52
        local startY = -120
        local curY = targetY

        if dropT < 0.70 then
            local t = dropT / 0.70
            curY = startY + (targetY - startY) * (t * t)
        elseif dropT < 0.88 then
            local t = (dropT - 0.70) / 0.18
            curY = targetY - math.sin(t * math.pi) * 14
        else
            local t = (dropT - 0.88) / 0.12
            curY = targetY - math.sin(t * math.pi) * 4
        end

        local alphaFactor = 1.0
        if ls.elapsed > (ls.duration - 0.25) then
            alphaFactor = math.max(0.05, (ls.duration - ls.elapsed) / 0.25)
        end

        local lockSlamWidget = UI.Panel {
            id = "vfx_lock_slam_banner",
            pointerEvents = "none",
            position = "absolute",
            top = math.floor(curY),
            padding = 4,
            backgroundColor = scaleAlpha({ 36, 10, 18, 250 }, alphaFactor),
            borderRadius = isCompact and 14 or 18,
            borderWidth = 2,
            borderColor = scaleAlpha({ 251, 191, 36, 255 }, alphaFactor),
            alignItems = "center",
            children = {
                UI.Panel {
                    pointerEvents = "none",
                    paddingHorizontal = isCompact and 18 or 30,
                    paddingVertical = isCompact and 8 or 12,
                    backgroundColor = scaleAlpha({ 64, 14, 28, 252 }, alphaFactor),
                    borderRadius = isCompact and 10 or 14,
                    borderWidth = 1,
                    borderColor = scaleAlpha({ 244, 63, 94, 230 }, alphaFactor),
                    alignItems = "center",
                    gap = isCompact and 2 or 4,
                    children = {
                        UI.Panel {
                            pointerEvents = "none",
                            paddingHorizontal = 10,
                            paddingVertical = 2,
                            backgroundColor = scaleAlpha({ 220, 38, 38, 255 }, alphaFactor),
                            borderRadius = 6,
                            children = {
                                UI.Label {
                                    text = "【 铁 锁 封 关 · 零 牌 完 封 】",
                                    fontSize = isCompact and 10 or 12,
                                    fontColor = scaleAlpha({ 254, 240, 138, 255 }, alphaFactor),
                                }
                            }
                        },
                        UI.Label {
                            text = "重 锁 镇 压 · 严 惩 翻 倍",
                            fontSize = isCompact and 17 or 23,
                            fontColor = scaleAlpha({ 254, 240, 138, 255 }, alphaFactor),
                        },
                        UI.Label {
                            text = string.format("%s 一张未出，个人结算翻 2 倍（严惩封关）", ls.closedNamesText),
                            fontSize = isCompact and 11 or 13,
                            fontColor = scaleAlpha({ 254, 202, 202, 255 }, alphaFactor),
                        },
                        UI.Panel {
                            pointerEvents = "none",
                            width = "88%",
                            height = 2,
                            marginTop = 3,
                            backgroundColor = scaleAlpha({ 245, 158, 11, 255 }, alphaFactor),
                            borderRadius = 1,
                        }
                    }
                }
            }
        }
        table.insert(overlayChildren, lockSlamWidget)
    end

    -- 5. 牌型 / 翻倍大横幅特效渲染（若当前处于锁砸落状态则不重复显示次级横幅）
    local screenFlashColor = { 0, 0, 0, 0 }
    if activeBanner_ and not lockSlam_ then
        local b = activeBanner_
        local theme = b.theme
        local p = math.max(0, math.min(1, b.elapsed / math.max(0.01, b.duration)))

        local alphaFactor = 1.0
        if p < 0.12 then
            alphaFactor = p / 0.12
        elseif p > 0.78 then
            alphaFactor = (1.0 - p) / 0.22
        end
        alphaFactor = math.max(0.08, math.min(1.0, alphaFactor))

        local barPercent = math.max(15, math.min(100, math.floor((1.0 - p * 0.75) * 100)))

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
                        UI.Label {
                            text = b.titleText,
                            fontSize = isCompact and 16 or 22,
                            fontColor = scaleAlpha(theme.titleColor, alphaFactor),
                        },
                        UI.Label {
                            text = b.subtitleText,
                            fontSize = isCompact and 11 or 13,
                            fontColor = scaleAlpha(theme.subColor, alphaFactor),
                        },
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

    -- 6. 局终动效播放期间的“跳过特效”快捷操作按钮
    if settlementShowTimer_ > 0 then
        table.insert(overlayChildren, UI.Panel {
            id = "btn_skip_settlement_vfx",
            position = "absolute",
            top = isCompact and 10 or 16,
            right = 12,
            paddingHorizontal = 10,
            paddingVertical = 4,
            backgroundColor = { 15, 23, 42, 225 },
            borderRadius = 12,
            borderWidth = 1,
            borderColor = { 218, 165, 32, 190 },
            pointerEvents = "all",
            onClick = function()
                VfxManager.skipSettlementShow()
                if context and context.requestRebuild then
                    context.requestRebuild()
                end
            end,
            children = {
                UI.Label {
                    text = "跳过特效 [查看战绩]",
                    fontSize = isCompact and 10 or 11,
                    fontColor = { 254, 240, 138, 255 },
                }
            }
        })
    end

    return UI.Panel {
        id = "vfx_overlay_root",
        position = "absolute",
        top = 0,
        left = 0,
        right = 0,
        bottom = 0,
        pointerEvents = "box-none",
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
    shakeTimer_ = 0
    confettiParticles_ = {}
    lockSlam_ = nil
    coinFlights_ = {}
    settlementShowTimer_ = 0
    vfxHistory_ = {}
end

return VfxManager
