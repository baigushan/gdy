-- scripts/main.lua
-- 干瞪眼 (Stare-and-Wait Poker) - 游戏主控入口、生命周期与主循环更新

local UI = require("urhox-libs/UI")
local GameState = require("core/GameState")
local SaveManager = require("core/SaveManager")
local SoundManager = require("audio/SoundManager")
local VfxManager = require("ui/VfxManager")
local UICommon = require("ui/UICommon")
local MenuView = require("ui/MenuView")
local TableView = require("ui/TableView")

-- 全局 UI 控制状态
local uiRoot_ = nil
local uiDirty_ = true
local lastViewportW_ = 0
local lastViewportH_ = 0

local AI_THINK_DELAY = 0.70 -- AI 思考间隔秒数
local LAST_CARD_AUTO_DELAY = 0.42 -- 真人玩家剩最后一张牌时自动托管间隔秒数

-- 集中化应用上下文（单向传递给各视图与弹窗组件）
local appState_ = {
    gameState = nil,
    showRulesModal = false,
    showStatsModal = false,
    showLeaderboardModal = false,
    showChangeNameModal = false,
    tempInputName = nil,
    statsModalTab = "career",
    showResetConfirmModal = false,
    hideRoundOverModal = false,
    showCardTracker = false,
    feedbackMsg = "",
    feedbackTimer = 0,
    aiTimer = 0,
    turnTimer = 30,
    lastTickSecond = -1,
    lastTurnIdx = 1,
}

local function RequestRebuild()
    uiDirty_ = true
end

local function ShowFeedback(msg)
    appState_.feedbackMsg = msg or ""
    appState_.feedbackTimer = 2.4
    uiDirty_ = true
end

local function StartNextRoundNow()
    appState_.hideRoundOverModal = false
    appState_.feedbackMsg = ""
    appState_.aiTimer = 0
    appState_.turnTimer = (appState_.gameState and appState_.gameState.turnTimeoutSec) or 30
    appState_.lastTickSecond = -1
    appState_.gameState:startNewRound()
    appState_.lastTurnIdx = appState_.gameState.currentTurnIdx
    uiDirty_ = true
end

-- 将操作回调绑定到 appState_ 中
appState_.requestRebuild = RequestRebuild
appState_.showFeedback = ShowFeedback
appState_.startNextRound = StartNextRoundNow

-- ============================================================================
-- 统一 UI 重建
-- ============================================================================

function RebuildUI()
    uiDirty_ = false
    local vp = UICommon.getViewportMetrics()
    lastViewportW_ = vp.width
    lastViewportH_ = vp.height

    if appState_.gameState.phase == GameState.Phase.MENU then
        uiRoot_ = MenuView.build(appState_)
    else
        uiRoot_ = TableView.build(appState_)
    end
    UI.SetRoot(uiRoot_, true)
end

-- ============================================================================
-- 核心事件分发（联动音效与视觉动效）
-- ============================================================================

local function HandleGameEvent(eventType, payload)
    if eventType == "ROUND_START" then
        VfxManager.clear()
        SoundManager.play("draw", 1.05, 0.72)
        uiDirty_ = true
    elseif eventType == "PLAY" and payload then
        SoundManager.playForCardPattern(payload.pattern)
        local vp = UICommon.getViewportMetrics()
        VfxManager.onCardPlayed(payload.playerName, payload.pattern, payload.cards, payload.playerIdx, vp)
        uiDirty_ = true
    elseif eventType == "PASS" then
        SoundManager.play("pass", 1.0, 0.65)
        uiDirty_ = true
    elseif eventType == "AUTO_DRAW" and payload then
        SoundManager.play("draw", payload.replenished and 1.15 or 1.0, 0.78)
        VfxManager.onAutoDraw(payload)
        uiDirty_ = true
    elseif eventType == "ROUND_OVER" and payload then
        SoundManager.playForRoundOver(payload)
        local vp = UICommon.getViewportMetrics()
        VfxManager.onRoundOver(payload, vp)
        uiDirty_ = true
    elseif eventType == "TIMEOUT_ACTION" and payload then
        ShowFeedback(appState_.gameState.statusMessage)
        uiDirty_ = true
    end
end

-- ============================================================================
-- 暴露给自动化测试与外部诊断的接口
-- ============================================================================

_G.GandengyanApp = {
    getGameState = function() return appState_.gameState end,
    rebuildUI = RebuildUI,
    getViewportMetrics = UICommon.getViewportMetrics,
    soundManager = SoundManager,
    vfxManager = VfxManager,
}

-- ============================================================================
-- 生命周期：Start
-- ============================================================================

function Start()
    math.randomseed(os.time())
    graphics.windowTitle = "干瞪眼 - Stare-and-Wait Poker"

    UI.Init({
        fonts = {
            {
                family = "sans",
                weights = {
                    normal = "Fonts/MiSans-Regular.ttf",
                }
            }
        },
        scale = UI.Scale.DEFAULT,
    })

    SoundManager.init()

    appState_.gameState = GameState.new()
    appState_.gameState.onEvent = HandleGameEvent

    -- 异步拉取云存档
    SaveManager.loadCloudAsync(function(cloudData)
        if cloudData and appState_.gameState:applySaveData(cloudData) then
            uiDirty_ = true
        end
    end)

    -- 异步拉取全服天梯排行榜与 TapTap 昵称
    if appState_.gameState and appState_.gameState.statsManager then
        appState_.gameState.statsManager:fetchCloudLeaderboard(function(success)
            if success then
                uiDirty_ = true
            end
        end)
    end

    if GetUserNickname and clientCloud and clientCloud.userId then
        pcall(function()
            GetUserNickname({
                userIds = { clientCloud.userId },
                onSuccess = function(nicknames)
                    if nicknames and nicknames[1] and nicknames[1].nickname and nicknames[1].nickname ~= "" then
                        local gs = appState_.gameState
                        if gs and (gs.customPlayerName == "牌圣玩家" or not gs.customPlayerName) then
                            local tapName = nicknames[1].nickname
                            local ok, validName = gs:validatePlayerName(tapName)
                            if ok then
                                gs:setCustomPlayerName(validName, true)
                                uiDirty_ = true
                            else
                                local uniqueName = tapName .. "_" .. tostring(math.random(11, 99))
                                local ok2, validName2 = gs:validatePlayerName(uniqueName)
                                if ok2 then
                                    gs:setCustomPlayerName(validName2, true)
                                    uiDirty_ = true
                                end
                            end
                        end
                    end
                end
            })
        end)
    end

    SubscribeToEvent("Update", "HandleUpdate")
    RebuildUI()
end

-- ============================================================================
-- 主循环：HandleUpdate
-- ============================================================================

function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()

    -- 驱动音效场景更新 (推进播放状态与生命周期)
    SoundManager.update(dt)

    -- 0. 视口尺寸变化检测与自适应重排
    local vp = UICommon.getViewportMetrics()
    if math.abs(vp.width - lastViewportW_) > 1 or math.abs(vp.height - lastViewportH_) > 1 then
        uiDirty_ = true
    end

    -- 0.5 驱动视觉特效帧过渡
    if VfxManager.update(dt) then
        uiDirty_ = true
    end

    -- 1. 反馈消息倒计时
    if appState_.feedbackTimer > 0 then
        appState_.feedbackTimer = appState_.feedbackTimer - dt
        if appState_.feedbackTimer <= 0 then
            appState_.feedbackMsg = ""
            uiDirty_ = true
        end
    end

    -- 2. 状态驱动 AI 思考、真人单张自动托管与回合思考倒计时 (30秒)
    local gs = appState_.gameState
    if gs and gs.phase == GameState.Phase.PLAYING then
        -- 回合切换时重置倒计时
        if appState_.lastTurnIdx ~= gs.currentTurnIdx then
            appState_.lastTurnIdx = gs.currentTurnIdx
            appState_.turnTimer = gs.turnTimeoutSec or 30
            appState_.lastTickSecond = -1
            uiDirty_ = true
        end

        local current = gs.players[gs.currentTurnIdx]
        if current and current.isAI then
            appState_.aiTimer = appState_.aiTimer + dt
            if appState_.aiTimer >= AI_THINK_DELAY then
                appState_.aiTimer = 0
                gs:executeAITurn(gs.currentTurnIdx)
                appState_.turnTimer = gs.turnTimeoutSec or 30
                appState_.lastTickSecond = -1
                uiDirty_ = true
            end
        elseif current and not current.isAI and gs:isPlayerAutoTrust(1) then
            appState_.aiTimer = appState_.aiTimer + dt
            if appState_.aiTimer >= LAST_CARD_AUTO_DELAY then
                appState_.aiTimer = 0
                gs:executeLastCardAutoTurn(1)
                appState_.turnTimer = gs.turnTimeoutSec or 30
                appState_.lastTickSecond = -1
                uiDirty_ = true
            end
        elseif current and not current.isAI then
            appState_.aiTimer = 0
            local prevSec = math.ceil(appState_.turnTimer)
            appState_.turnTimer = appState_.turnTimer - dt
            local curSec = math.ceil(appState_.turnTimer)

            -- 每秒触发一次 UI 重建以平滑刷新倒计时数字
            if curSec ~= prevSec then
                uiDirty_ = true
            end

            -- 最后 5 秒（5, 4, 3, 2, 1）每秒触发一次警示打点音
            if curSec <= 5 and curSec >= 1 and curSec ~= appState_.lastTickSecond then
                appState_.lastTickSecond = curSec
                SoundManager.play("tick", 1.0, 0.75)
            end

            -- 超时判定与自动过牌/替出
            if appState_.turnTimer <= 0 then
                appState_.turnTimer = gs.turnTimeoutSec or 30
                appState_.lastTickSecond = -1
                gs:handleTurnTimeout(1)
                uiDirty_ = true
            end
        end
    else
        appState_.aiTimer = 0
        appState_.turnTimer = (gs and gs.turnTimeoutSec) or 30
        appState_.lastTickSecond = -1
        appState_.lastTurnIdx = gs and gs.currentTurnIdx or 1
    end

    -- 3. 按需触发 UI 重绘
    if uiDirty_ then
        RebuildUI()
    end
end
