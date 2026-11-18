-- scripts/ui/TableView.lua
-- 干瞪眼翡翠绒布牌桌视图：顶部黑金导航栏、AI对手席位、中央出牌舞台、自适应手牌托盘与操作栏

local UI = require("urhox-libs/UI")
local Card = require("core/Card")
local CardPattern = require("core/CardPattern")
local GameState = require("core/GameState")
local SaveManager = require("core/SaveManager")
local SoundManager = require("audio/SoundManager")
local VfxManager = require("ui/VfxManager")
local CardView = require("ui/CardView")
local UICommon = require("ui/UICommon")
local Modals = require("ui/Modals")

local CreateCompactButton = UICommon.createCompactButton
local GetViewportMetrics = UICommon.getViewportMetrics
local GetBeatRequirementHint = UICommon.getBeatRequirementHint

local TableView = {}

function TableView.build(context)
    local gs = context.gameState
    local vp = GetViewportMetrics()
    local isCompact = vp.isCompact
    local isShort = vp.isShort

    local human = gs:getHumanPlayer()
    local isPlaying = (gs.phase == GameState.Phase.PLAYING)
    local isRoundOver = (gs.phase == GameState.Phase.ROUND_OVER)
    local isHumanTurn = (isPlaying and gs.currentTurnIdx == 1)
    local targetPattern = gs.tablePlay and gs.tablePlay.pattern or nil
    local nextRoundNum = (gs.totalRounds or 0) + 1

    -- 1. 顶部黑金导航栏（固定单行紧凑高度，不随回合变化而换行）
    local deckText = "牌堆 " .. tostring(gs.deck:count()) .. "张"
    if gs.replenishCount > 0 then
        deckText = deckText .. "(补" .. tostring(gs.replenishCount) .. "副)"
    end

    local isHighMult = (gs.multiplier > 1)
    local topBarLeftChildren = {
        UI.Panel {
            paddingHorizontal = isCompact and 7 or 10,
            paddingVertical = isCompact and 2 or 3,
            backgroundColor = { 22, 50, 38, 235 },
            borderRadius = 6,
            borderWidth = 1,
            borderColor = { 218, 165, 32, 165 },
            flexShrink = 1,
            children = {
                UI.Label {
                    text = gs:getSeriesProgressText() .. string.format(" · %d人桌", gs.playerCount),
                    fontSize = isCompact and 11 or 12,
                    flexShrink = 1,
                    fontColor = { 245, 208, 97, 255 },
                }
            }
        },
        UI.Panel {
            paddingHorizontal = isCompact and 6 or 10,
            paddingVertical = isCompact and 2 or 3,
            backgroundColor = { 16, 34, 52, 235 },
            borderRadius = 6,
            borderWidth = 1,
            borderColor = { 56, 189, 248, 135 },
            flexShrink = 1,
            children = {
                UI.Label {
                    text = deckText,
                    fontSize = isCompact and 11 or 12,
                    flexShrink = 1,
                    fontColor = { 125, 211, 252, 255 },
                }
            }
        },
        UI.Panel {
            paddingHorizontal = isCompact and 6 or 10,
            paddingVertical = isCompact and 2 or 3,
            backgroundColor = isHighMult and { 142, 24, 34, 242 } or { 26, 38, 56, 225 },
            borderRadius = 6,
            borderWidth = 1,
            borderColor = isHighMult and { 245, 158, 11, 225 } or { 100, 116, 139, 145 },
            flexShrink = 1,
            children = {
                UI.Label {
                    text = "倍数 x" .. tostring(gs.multiplier),
                    fontSize = isCompact and 11 or 12,
                    flexShrink = 1,
                    fontColor = { 254, 240, 138, 255 },
                }
            }
        },
    }
    if not vp.isNarrow then
        table.insert(topBarLeftChildren, UI.Label {
            text = "实时存档已开启",
            fontSize = 11,
            flexShrink = 1,
            fontColor = { 134, 239, 172, 200 },
        })
    end

    local topBar
    if vp.isNarrow then
        -- 移动端竖屏/窄屏自适应双行导航栏：第一行基础状态+大厅快捷入口，第二行全功能工具栏均分填充
        local topBarStatusRow = UI.Panel {
            width = "100%",
            flexDirection = "row",
            justifyContent = "space-between",
            alignItems = "center",
            children = {
                UI.Panel {
                    flexDirection = "row",
                    alignItems = "center",
                    gap = 4,
                    flexShrink = 1,
                    children = topBarLeftChildren,
                },
                CreateCompactButton({
                    text = "大厅",
                    variant = "secondary",
                    isCompact = true,
                    height = 28,
                    paddingHorizontal = 10,
                    fontSize = 11,
                    onClick = function()
                        SoundManager.play("select")
                        SaveManager.save(gs)
                        gs.phase = GameState.Phase.MENU
                        context.requestRebuild()
                    end,
                }),
            }
        }

        local topBarToolsRow = UI.Panel {
            width = "100%",
            flexDirection = "row",
            gap = 4,
            alignItems = "center",
            children = {
                CreateCompactButton({
                    id = "btn_toggle_mute",
                    text = SoundManager.isMuted() and "音:关" or "音:开",
                    variant = SoundManager.isMuted() and "secondary" or "info",
                    isCompact = true,
                    flex = 1,
                    height = 28,
                    paddingHorizontal = 4,
                    fontSize = 11,
                    onClick = function()
                        SoundManager.toggleMute()
                        context.requestRebuild()
                    end,
                }),
                CreateCompactButton({
                    id = "btn_toggle_tracker",
                    text = context.showCardTracker and "记牌:显" or "记牌:隐",
                    variant = context.showCardTracker and "warning" or "secondary",
                    isCompact = true,
                    flex = 1,
                    height = 28,
                    paddingHorizontal = 4,
                    fontSize = 11,
                    onClick = function()
                        SoundManager.play("select")
                        context.showCardTracker = not context.showCardTracker
                        context.requestRebuild()
                    end,
                }),
                CreateCompactButton({
                    text = "全服榜",
                    variant = "warning",
                    isCompact = true,
                    flex = 1,
                    height = 28,
                    paddingHorizontal = 4,
                    fontSize = 11,
                    onClick = function()
                        SoundManager.play("select")
                        context.showLeaderboardModal = true
                        context.requestRebuild()
                    end,
                }),
                CreateCompactButton({
                    text = "战绩",
                    variant = "info",
                    isCompact = true,
                    flex = 1,
                    height = 28,
                    paddingHorizontal = 4,
                    fontSize = 11,
                    onClick = function()
                        SoundManager.play("select")
                        context.showStatsModal = true
                        context.requestRebuild()
                    end,
                }),
                CreateCompactButton({
                    text = "规则",
                    variant = "secondary",
                    isCompact = true,
                    flex = 1,
                    height = 28,
                    paddingHorizontal = 4,
                    fontSize = 11,
                    onClick = function()
                        SoundManager.play("select")
                        context.showRulesModal = true
                        context.requestRebuild()
                    end,
                }),
            }
        }

        topBar = UI.Panel {
            id = "top_bar",
            width = "100%",
            flexShrink = 0,
            paddingHorizontal = 8,
            paddingVertical = 4,
            backgroundColor = { 7, 22, 17, 248 },
            borderWidth = 1,
            borderColor = { 218, 165, 32, 75 },
            flexDirection = "column",
            gap = 4,
            children = {
                topBarStatusRow,
                topBarToolsRow,
            }
        }
    else
        topBar = UI.Panel {
            id = "top_bar",
            width = "100%",
            flexShrink = 0,
            paddingHorizontal = isCompact and 10 or 16,
            paddingVertical = isCompact and 5 or 7,
            backgroundColor = { 7, 22, 17, 248 },
            borderWidth = 1,
            borderColor = { 218, 165, 32, 75 },
            flexDirection = "row",
            justifyContent = "space-between",
            alignItems = "center",
            children = {
                UI.Panel {
                    flexDirection = "row",
                    alignItems = "center",
                    flexShrink = 1,
                    gap = isCompact and 6 or 10,
                    children = topBarLeftChildren,
                },
                UI.Panel {
                    flexDirection = "row",
                    alignItems = "center",
                    flexShrink = 0,
                    gap = isCompact and 6 or 8,
                    children = {
                        CreateCompactButton({
                            id = "btn_toggle_mute",
                            text = SoundManager.isMuted() and "音效: 关" or "音效: 开",
                            variant = SoundManager.isMuted() and "secondary" or "info",
                            isCompact = true,
                            height = isCompact and 28 or 30,
                            paddingHorizontal = isCompact and 8 or 12,
                            fontSize = isCompact and 11 or 12,
                            onClick = function()
                                SoundManager.toggleMute()
                                context.requestRebuild()
                            end,
                        }),
                        CreateCompactButton({
                            id = "btn_toggle_tracker",
                            text = context.showCardTracker and "记牌: 显" or "记牌: 隐",
                            variant = context.showCardTracker and "warning" or "secondary",
                            isCompact = true,
                            height = isCompact and 28 or 30,
                            paddingHorizontal = isCompact and 8 or 12,
                            fontSize = isCompact and 11 or 12,
                            onClick = function()
                                SoundManager.play("select")
                                context.showCardTracker = not context.showCardTracker
                                context.requestRebuild()
                            end,
                        }),
                        CreateCompactButton({
                            text = "全服榜",
                            variant = "warning",
                            isCompact = true,
                            height = isCompact and 28 or 30,
                            paddingHorizontal = isCompact and 8 or 12,
                            fontSize = isCompact and 11 or 12,
                            onClick = function()
                                SoundManager.play("select")
                                context.showLeaderboardModal = true
                                context.requestRebuild()
                            end,
                        }),
                        CreateCompactButton({
                            text = "战绩",
                            variant = "info",
                            isCompact = true,
                            height = isCompact and 28 or 30,
                            paddingHorizontal = isCompact and 8 or 12,
                            fontSize = isCompact and 11 or 12,
                            onClick = function()
                                SoundManager.play("select")
                                context.showStatsModal = true
                                context.requestRebuild()
                            end,
                        }),
                        CreateCompactButton({
                            text = "规则",
                            variant = "secondary",
                            isCompact = true,
                            height = isCompact and 28 or 30,
                            paddingHorizontal = isCompact and 8 or 12,
                            fontSize = isCompact and 11 or 12,
                            onClick = function()
                                SoundManager.play("select")
                                context.showRulesModal = true
                                context.requestRebuild()
                            end,
                        }),
                        CreateCompactButton({
                            text = isCompact and "大厅" or "保存回大厅",
                            variant = "secondary",
                            isCompact = true,
                            height = isCompact and 28 or 30,
                            paddingHorizontal = isCompact and 8 or 12,
                            fontSize = isCompact and 11 or 12,
                            onClick = function()
                                SoundManager.play("select")
                                SaveManager.save(gs)
                                gs.phase = GameState.Phase.MENU
                                context.requestRebuild()
                            end,
                        }),
                    }
                }
            }
        }
    end

    -- 2. AI 对手席位行（自适应紧凑高度，防窄屏折行）
    local opponentWidgets = {}
    for idx = 2, gs.playerCount do
        local aiPlayer = gs.players[idx]
        local isAiTurn = (isPlaying and gs.currentTurnIdx == idx)
        table.insert(opponentWidgets, CardView.createOpponentWidget(aiPlayer, isAiTurn, {
            isCompact = isCompact,
            isNarrow = vp.isNarrow,
        }))
    end

    local opponentsRow = UI.Panel {
        id = "opponents_row",
        width = "100%",
        flexShrink = 0,
        flexDirection = "row",
        justifyContent = "center",
        alignItems = "center",
        paddingHorizontal = vp.isNarrow and 4 or (isCompact and 6 or 12),
        paddingTop = isCompact and 3 or 5,
        paddingBottom = 2,
        gap = vp.isNarrow and 4 or (isCompact and 8 or 16),
        children = opponentWidgets,
    }

    -- 3. 中央出牌舞台与待压提示区（占满剩余弹性空间）
    local centerStageChildren = {}
    if gs.tablePlay and gs.tablePlay.cards and #gs.tablePlay.cards > 0 then
        local playedCardWidgets = {}
        local pCards = gs.tablePlay.cards
        local playedCount = #pCards
        local maxPlayedW = isShort and 36 or (isCompact and 40 or 48)
        local playedCardW = (playedCount > 6) and math.max(26, math.floor(maxPlayedW * 0.8)) or maxPlayedW
        local playedCardH = math.floor(playedCardW * 1.38)

        for _, card in ipairs(pCards) do
            table.insert(playedCardWidgets, CardView.createCardWidget(card, {
                width = playedCardW,
                height = playedCardH,
                isSelected = false,
                isSmall = true,
                pointerEvents = "none",
            }))
        end

        table.insert(centerStageChildren, UI.Panel {
            flexDirection = "row",
            alignItems = "center",
            gap = 6,
            children = {
                UI.Label {
                    text = gs.tablePlay.playerName .. " 打出：",
                    fontSize = isCompact and 12 or 13,
                    flexShrink = 0,
                    fontColor = { 203, 213, 225, 255 },
                },
                UI.Panel {
                    paddingHorizontal = 8,
                    paddingVertical = 1,
                    backgroundColor = gs.tablePlay.pattern.isBomb and { 136, 24, 36, 245 } or { 16, 44, 34, 230 },
                    borderRadius = 4,
                    borderWidth = 1,
                    borderColor = gs.tablePlay.pattern.isBomb and { 245, 158, 11, 230 } or { 218, 165, 32, 140 },
                    children = {
                        UI.Label {
                            text = gs.tablePlay.pattern.description,
                            fontSize = isCompact and 11 or 12,
                            fontColor = gs.tablePlay.pattern.isBomb and { 254, 240, 138, 255 } or { 234, 214, 152, 255 },
                        }
                    }
                }
            }
        })

        table.insert(centerStageChildren, UI.Panel {
            flexDirection = "row",
            flexWrap = "no-wrap",
            gap = isCompact and 3 or 5,
            justifyContent = "center",
            alignItems = "center",
            children = playedCardWidgets,
        })

        table.insert(centerStageChildren, UI.Label {
            text = GetBeatRequirementHint(targetPattern),
            fontSize = isCompact and 11 or 12,
            fontColor = { 253, 224, 71, 240 },
        })
    else
        table.insert(centerStageChildren, UI.Label {
            text = "【当前自由领出】出牌者可打出单牌、对子、顺子、连对或任意炸弹",
            fontSize = isCompact and 12 or 14,
            fontColor = { 234, 214, 152, 245 },
        })
    end

    local centerAreaChildren = {}

    if context.showCardTracker and gs.cardTracker then
        local trackerText = gs.cardTracker:getKeyCardsFormattedText(human and human.hand or nil)
        table.insert(centerAreaChildren, UI.Panel {
            id = "card_tracker_bar",
            paddingHorizontal = isCompact and 8 or 12,
            paddingVertical = 2,
            backgroundColor = { 10, 26, 42, 235 },
            borderRadius = 6,
            borderWidth = 1,
            borderColor = { 218, 165, 32, 160 },
            flexDirection = "row",
            alignItems = "center",
            gap = 6,
            children = {
                UI.Label {
                    text = "【未见大牌】",
                    fontSize = isCompact and 10 or 11,
                    fontColor = { 245, 208, 97, 255 },
                },
                UI.Label {
                    text = trackerText,
                    fontSize = isCompact and 10 or 11,
                    fontColor = { 226, 232, 240, 240 },
                },
            }
        })
    end

    table.insert(centerAreaChildren, UI.Panel {
        id = "center_stage_card",
        paddingHorizontal = isCompact and 10 or 18,
        paddingVertical = isShort and 4 or (isCompact and 6 or 10),
        backgroundColor = { 10, 36, 28, 220 },
        borderRadius = 12,
        borderWidth = 1.2,
        borderColor = { 218, 165, 32, 115 },
        alignItems = "center",
        gap = isShort and 3 or (isCompact and 4 or 6),
        children = centerStageChildren,
    })

    if gs.mustDrawBeforePlay and isHumanTurn then
        table.insert(centerAreaChildren, UI.Panel {
            paddingHorizontal = 12,
            paddingVertical = 2,
            backgroundColor = { 136, 24, 36, 240 },
            borderRadius = 6,
            borderWidth = 1,
            borderColor = { 245, 158, 11, 220 },
            children = {
                UI.Label {
                    text = "一圈无人接牌，请点击【摸牌】补充手牌后再行出牌",
                    fontSize = isCompact and 11 or 12,
                    fontColor = { 254, 240, 138, 255 },
                }
            }
        })
    elseif gs.statusMessage ~= "" and not isShort then
        table.insert(centerAreaChildren, UI.Label {
            text = gs.statusMessage,
            fontSize = isCompact and 11 or 12,
            fontColor = { 226, 232, 240, 220 },
        })
    end

    if context.feedbackMsg and context.feedbackMsg ~= "" then
        table.insert(centerAreaChildren, UI.Panel {
            paddingHorizontal = 12,
            paddingVertical = 2,
            backgroundColor = { 136, 24, 36, 245 },
            borderRadius = 6,
            borderWidth = 1,
            borderColor = { 248, 113, 113, 230 },
            children = {
                UI.Label {
                    text = context.feedbackMsg,
                    fontSize = isCompact and 11 or 12,
                    fontColor = { 254, 226, 226, 255 },
                }
            }
        })
    end

    local centerArea = UI.Panel {
        id = "center_area",
        width = "100%",
        flex = 1,
        justifyContent = "center",
        alignItems = "center",
        gap = isShort and 2 or 5,
        paddingHorizontal = 10,
        children = centerAreaChildren,
    }

    -- 4. 底部真人玩家区域（操作按钮行、选牌状态与单行自适应手牌托盘）
    local selectedCards = human:getSelectedCards()
    local isAutoTrust = gs:isPlayerAutoTrust(1)

    local selectionPreviewText = "请选牌：点击或滑动多选（可直接点击【提示】）"
    local selectionPreviewColor = { 148, 163, 184, 255 }

    if context.swipeState and context.swipeState.isSwiping then
        local swipedCount = 0
        for _ in pairs(context.swipeState.swipedIndices or {}) do
            swipedCount = swipedCount + 1
        end
        selectionPreviewText = string.format("滑动选牌中：已划过 %d 张牌 · 松手即可确认", swipedCount)
        selectionPreviewColor = { 56, 189, 248, 255 }
    elseif isAutoTrust then
        if isHumanTurn then
            local lastCard = human.hand[1]
            local canBeat = CardPattern.canBeat({ lastCard }, targetPattern)
            if canBeat then
                selectionPreviewText = "最后 1 张牌【自动托管】— 可压牌，即将自动打出获胜..."
                selectionPreviewColor = { 74, 222, 128, 255 }
            else
                selectionPreviewText = "最后 1 张牌【自动托管】— 无法压牌，即将自动选择不出..."
                selectionPreviewColor = { 56, 189, 248, 255 }
            end
        else
            selectionPreviewText = "剩最后 1 张牌【自动托管中】— 轮到你时将自动出牌或过牌"
            selectionPreviewColor = { 56, 189, 248, 255 }
        end
    elseif isPlaying and #selectedCards > 0 then
        local canBeat, pat, reason = CardPattern.canBeat(selectedCards, targetPattern)
        if pat.type == CardPattern.Type.INVALID then
            selectionPreviewText = "已选" .. tostring(#selectedCards) .. "张：" .. (pat.description or "无效组合")
            selectionPreviewColor = { 248, 113, 113, 255 }
        elseif canBeat then
            selectionPreviewText = "已选：【" .. pat.description .. "】(可出牌)"
            selectionPreviewColor = { 74, 222, 128, 255 }
        else
            selectionPreviewText = "已选：【" .. pat.description .. "】—" .. (reason or "无法压过")
            selectionPreviewColor = { 251, 191, 36, 255 }
        end
    end

    -- 移动端触控友好型操作栏高度与按钮尺寸（触控最小高度 34px，主行动按钮 36-38px）
    local actionBarHeight = vp.isNarrow and 34 or (isCompact and 32 or 36)
    local actionBarContent
    if isRoundOver then
        actionBarContent = {
            CreateCompactButton({
                id = "btn_view_settle",
                text = "查看本局结算",
                variant = "info",
                isCompact = isCompact,
                height = actionBarHeight,
                paddingHorizontal = 14,
                onClick = function()
                    context.hideRoundOverModal = false
                    context.requestRebuild()
                end,
            }),
            CreateCompactButton({
                id = "btn_next_round",
                text = string.format("继续下一局 (第%d局)", nextRoundNum),
                variant = "primary",
                isCompact = isCompact,
                height = actionBarHeight,
                paddingHorizontal = 18,
                onClick = function()
                    context.startNextRound()
                end,
            }),
        }
    elseif isHumanTurn then
        local canPass = not gs:isFreeLead()
        actionBarContent = {}

        if not isAutoTrust then
            local turnTimerSec = math.max(0, math.ceil(context.turnTimer or 30))
            local isUrgent = (turnTimerSec <= 5)
            local timerBadge = UI.Panel {
                paddingHorizontal = isCompact and 8 or 12,
                paddingVertical = 3,
                height = actionBarHeight,
                justifyContent = "center",
                backgroundColor = isUrgent and { 142, 24, 34, 245 } or { 15, 30, 48, 220 },
                borderRadius = 6,
                borderWidth = 1,
                borderColor = isUrgent and { 248, 113, 113, 255 } or { 56, 189, 248, 130 },
                flexShrink = 0,
                children = {
                    UI.Label {
                        text = isUrgent and string.format("倒计时: %d秒 (即将超时)", turnTimerSec) or string.format("思考倒计时: %d秒", turnTimerSec),
                        fontSize = isCompact and 11 or 12,
                        flexShrink = 0,
                        fontColor = isUrgent and { 254, 202, 202, 255 } or { 186, 230, 253, 255 },
                    }
                }
            }
            table.insert(actionBarContent, timerBadge)
        end

        if canPass then
            table.insert(actionBarContent, CreateCompactButton({
                id = "btn_pass",
                text = "不出 (过)",
                variant = "secondary",
                isCompact = isCompact,
                minWidth = vp.isNarrow and 68 or 72,
                height = actionBarHeight,
                paddingHorizontal = 10,
                onClick = function()
                    local ok, msg = gs:passTurn(1)
                    if not ok then
                        context.showFeedback(msg)
                    else
                        context.feedbackMsg = ""
                        context.aiTimer = 0
                        context.turnTimer = gs.turnTimeoutSec or 30
                        context.lastTickSecond = -1
                        context.requestRebuild()
                    end
                end,
            }))
        end

        if gs.mustDrawBeforePlay then
            table.insert(actionBarContent, CreateCompactButton({
                id = "btn_must_draw",
                text = "点击摸牌 (补1张)",
                variant = "warning",
                isCompact = isCompact,
                minWidth = vp.isNarrow and 100 or 120,
                height = actionBarHeight,
                paddingHorizontal = 16,
                onClick = function()
                    local ok, msg = gs:performMandatoryDraw(1)
                    if not ok then
                        context.showFeedback(msg)
                    else
                        context.feedbackMsg = ""
                        context.turnTimer = gs.turnTimeoutSec or 30
                        context.lastTickSecond = -1
                        context.requestRebuild()
                    end
                end,
            }))
        else
            table.insert(actionBarContent, CreateCompactButton({
                id = "btn_hint",
                text = "提示",
                variant = "warning",
                isCompact = isCompact,
                minWidth = vp.isNarrow and 52 or 60,
                height = actionBarHeight,
                paddingHorizontal = 10,
                onClick = function()
                    SoundManager.play("select")
                    local ok, msg = gs:triggerHint()
                    if not ok then
                        context.showFeedback(msg)
                    else
                        context.feedbackMsg = ""
                        context.requestRebuild()
                    end
                end,
            }))
            table.insert(actionBarContent, CreateCompactButton({
                id = "btn_reset_selection",
                text = "重选",
                variant = "info",
                isCompact = isCompact,
                minWidth = vp.isNarrow and 52 or 60,
                height = actionBarHeight,
                paddingHorizontal = 10,
                onClick = function()
                    SoundManager.play("select")
                    human:clearSelection()
                    context.requestRebuild()
                end,
            }))
            local isPlayable = false
            if #selectedCards > 0 then
                local canBeat, _ = CardPattern.canBeat(selectedCards, targetPattern)
                isPlayable = canBeat
            end

            table.insert(actionBarContent, CreateCompactButton({
                id = "btn_play",
                text = isPlayable and "立即出牌 (可压)" or "立即出牌",
                variant = isPlayable and "warning" or "primary",
                isCompact = isCompact,
                minWidth = vp.isNarrow and 88 or 92,
                height = actionBarHeight,
                paddingHorizontal = isCompact and 16 or 22,
                fontSize = isCompact and 12 or 13,
                fontWeight = "bold",
                onClick = function()
                    if #selectedCards == 0 then
                        context.showFeedback("请先选牌后再点击出牌")
                        return
                    end
                    local ok, msg = gs:playCards(1, selectedCards)
                    if not ok then
                        context.showFeedback(msg)
                    else
                        context.feedbackMsg = ""
                        context.aiTimer = 0
                        context.turnTimer = gs.turnTimeoutSec or 30
                        context.lastTickSecond = -1
                        context.requestRebuild()
                    end
                end,
            }))
        end
    else
        -- AI 思考状态
        local activeAi = gs.players[gs.currentTurnIdx]
        local aiName = activeAi and activeAi.name or "电脑对手"
        actionBarContent = {
            UI.Panel {
                paddingHorizontal = 16,
                paddingVertical = 4,
                backgroundColor = { 15, 32, 48, 220 },
                borderRadius = 8,
                borderWidth = 1,
                borderColor = { 56, 189, 248, 120 },
                children = {
                    UI.Label {
                        text = aiName .. " 正在思考出牌...",
                        fontSize = isCompact and 12 or 13,
                        fontColor = { 186, 230, 253, 245 },
                    }
                }
            }
        }
    end

    local actionBarRow = UI.Panel {
        id = "action_bar_row",
        width = "100%",
        minHeight = actionBarHeight,
        flexShrink = 0,
        flexDirection = "row",
        flexWrap = vp.isNarrow and "wrap" or "no-wrap",
        justifyContent = "center",
        alignItems = "center",
        gap = vp.isNarrow and 6 or (isCompact and 8 or 12),
        children = actionBarContent,
    }

    -- 动态计算手牌单行自适应尺寸（保证任意张数手牌始终在一行内完整显示，绝不换行掉出屏幕）
    local handCount = math.max(1, #human.hand)
    local availHandW = math.max(220, vp.width - (vp.isNarrow and 14 or (isCompact and 20 or 36)))
    local cardGap = (handCount <= 6) and (isCompact and 5 or 6)
        or ((handCount <= 9) and (isCompact and 3 or 4) or (vp.isNarrow and 1 or 2))
    local maxCardWByWidth = math.floor((availHandW - (handCount - 1) * cardGap) / handCount)
    local maxCardWByScreen = isShort and 48 or (vp.isNarrow and 52 or (isCompact and 58 or 66))
    local cardW = math.max(24, math.min(maxCardWByScreen, maxCardWByWidth))
    local cardH = math.floor(cardW * 1.38)
    local liftOffset = isShort and 7 or (isCompact and 9 or 13)

    -- 构建真人手牌列表
    local handCardWidgets = {}
    for idx, card in ipairs(human.hand) do
        local isSel = human.selectedMap[card.id] or false
        local isNew = (gs.lastDrawnCardId ~= nil and card.id == gs.lastDrawnCardId)
        local isSwiping = (context.swipeState and context.swipeState.swipedIndices and context.swipeState.swipedIndices[idx]) or false
        local cid = card.id
        table.insert(handCardWidgets, CardView.createCardWidget(card, {
            id = "hand_card_" .. tostring(idx),
            width = cardW,
            height = cardH,
            liftOffset = liftOffset,
            isSelected = isSel,
            isSwiping = isSwiping,
            isNewDrawn = isNew,
            isSmall = false,
            onClick = function()
                if isPlaying and not (context.swipeState and context.swipeState.isSwiping) then
                    SoundManager.play("select")
                    human:toggleSelectCard(cid)
                    context.requestRebuild()
                end
            end,
            onPointerDown = function(event, widget)
                if not isPlaying then return end
                context.swipeState = {
                    startIdx = idx,
                    currentIdx = idx,
                    isSwiping = false,
                    startSelected = isSel,
                    swipedIndices = { [idx] = true },
                }
            end,
            onPointerMove = function(event, widget)
                if not isPlaying or not context.swipeState then return end
                local st = context.swipeState
                if st.currentIdx ~= idx then
                    st.isSwiping = true
                    st.currentIdx = idx
                    local minIdx = math.min(st.startIdx, idx)
                    local maxIdx = math.max(st.startIdx, idx)
                    st.swipedIndices = {}
                    for k = minIdx, maxIdx do
                        st.swipedIndices[k] = true
                    end
                    SoundManager.play("select", 1.15, 0.40)
                    context.requestRebuild()
                end
            end,
            onPointerUp = function(event, widget)
                if not isPlaying or not context.swipeState then return end
                local st = context.swipeState
                context.swipeState = nil

                if st.isSwiping then
                    local targetState = not st.startSelected
                    local cardIds = {}
                    for k = 1, #human.hand do
                        if st.swipedIndices[k] and human.hand[k] then
                            table.insert(cardIds, human.hand[k].id)
                        end
                    end
                    human:setCardsSelected(cardIds, targetState)
                    SoundManager.play("select", 1.05, 0.75)
                    context.requestRebuild()
                end
            end,
        }))
    end

    local handRowHeight = cardH + liftOffset + 4

    local playerStatusLeftChildren = {
        UI.Panel {
            paddingHorizontal = isCompact and 5 or 7,
            paddingVertical = 1,
            backgroundColor = isHumanTurn and { 218, 165, 32, 240 } or { 30, 58, 47, 230 },
            borderRadius = 4,
            flexShrink = 0,
            children = {
                UI.Label {
                    text = isHumanTurn and "当前行动" or "本家席位",
                    fontSize = isCompact and 9 or 10,
                    fontColor = isHumanTurn and { 15, 23, 42, 255 } or { 203, 213, 225, 255 },
                }
            }
        },
        UI.Label {
            text = human.name,
            fontSize = isCompact and 12 or 14,
            flexShrink = 1,
            fontColor = isHumanTurn and { 254, 240, 138, 255 } or { 248, 250, 252, 255 },
        },
    }

    if gs.getCurrentLuckValue then
        local luckVal = gs:getCurrentLuckValue()
        local isHighLuck = (luckVal >= 80)
        local isMidLuck = (luckVal >= 60)
        local badgeBg = isHighLuck and { 245, 158, 11, 245 }
            or (isMidLuck and { 16, 185, 129, 235 } or { 51, 65, 85, 225 })
        local badgeTxt = (isHighLuck or isMidLuck) and { 15, 23, 42, 255 } or { 226, 232, 240, 255 }

        table.insert(playerStatusLeftChildren, UI.Panel {
            id = "badge_luck_value",
            paddingHorizontal = isCompact and 5 or 7,
            paddingVertical = 1,
            backgroundColor = badgeBg,
            borderRadius = 4,
            flexShrink = 0,
            children = {
                UI.Label {
                    text = string.format("幸运:%d", luckVal),
                    fontSize = isCompact and 9 or 10,
                    fontColor = badgeTxt,
                }
            }
        })
    end

    if isAutoTrust then
        table.insert(playerStatusLeftChildren, UI.Panel {
            id = "badge_auto_trust",
            paddingHorizontal = isCompact and 5 or 7,
            paddingVertical = 1,
            backgroundColor = { 16, 185, 129, 245 },
            borderRadius = 4,
            flexShrink = 0,
            children = {
                UI.Label {
                    text = "自动托管",
                    fontSize = isCompact and 9 or 10,
                    fontColor = { 15, 23, 42, 255 },
                }
            }
        })
    end

    local bottomArea = UI.Panel {
        id = "bottom_area",
        width = "100%",
        flexShrink = 0,
        backgroundColor = { 8, 26, 20, 242 },
        paddingHorizontal = isCompact and 6 or 12,
        paddingTop = isCompact and 4 or 6,
        paddingBottom = isCompact and 4 or 8,
        borderWidth = 1,
        borderColor = { 218, 165, 32, 85 },
        alignItems = "center",
        gap = isCompact and 3 or 5,
        children = {
            actionBarRow,
            UI.Panel {
                id = "player_status_row",
                width = "100%",
                height = isCompact and 24 or 28,
                flexShrink = 0,
                flexDirection = "row",
                flexWrap = "no-wrap",
                justifyContent = "space-between",
                alignItems = "center",
                gap = 8,
                children = {
                    UI.Panel {
                        flexDirection = "row",
                        alignItems = "center",
                        flexShrink = 1,
                        gap = isCompact and 5 or 8,
                        children = playerStatusLeftChildren,
                    },
                    UI.Label {
                        text = selectionPreviewText,
                        fontSize = isCompact and 11 or 12,
                        flexShrink = 1,
                        fontColor = selectionPreviewColor,
                    },
                }
            },
            UI.Panel {
                id = "hand_cards_row",
                width = "100%",
                height = handRowHeight,
                flexShrink = 0,
                backgroundColor = { 5, 16, 12, 180 },
                borderRadius = isCompact and 8 or 12,
                borderWidth = (context.swipeState and context.swipeState.isSwiping) and 1.8 or 1,
                borderColor = (context.swipeState and context.swipeState.isSwiping)
                    and { 56, 189, 248, 210 } or { 218, 165, 32, 55 },
                paddingHorizontal = 4,
                flexDirection = "row",
                flexWrap = "no-wrap",
                justifyContent = "center",
                alignItems = "center",
                gap = cardGap,
                onPointerUp = function(event, widget)
                    if context.swipeState then
                        local st = context.swipeState
                        context.swipeState = nil
                        if st.isSwiping then
                            local targetState = not st.startSelected
                            local cardIds = {}
                            for k = 1, #human.hand do
                                if st.swipedIndices[k] and human.hand[k] then
                                    table.insert(cardIds, human.hand[k].id)
                                end
                            end
                            human:setCardsSelected(cardIds, targetState)
                            SoundManager.play("select", 1.05, 0.75)
                            context.requestRebuild()
                        end
                    end
                end,
                onPointerCancel = function(event, widget)
                    if context.swipeState then
                        context.swipeState = nil
                        context.requestRebuild()
                    end
                end,
                children = handCardWidgets,
            },
        }
    }

    -- 移动端安全区容器（自动规避水滴屏、挖孔、刘海以及 TapTap 原生右上角胶囊菜单）
    local safeContent = UI.SafeAreaView {
        width = "100%",
        height = "100%",
        edges = "all",
        nativeMenuInset = true,
        pointerEvents = "box-none",
        justifyContent = "space-between",
        alignItems = "center",
        children = {
            topBar,
            opponentsRow,
            centerArea,
            bottomArea,
        }
    }

    local rootChildren = {
        safeContent,
    }

    local roundOverModal = Modals.buildRoundOverModal(context)
    if roundOverModal then
        table.insert(rootChildren, roundOverModal)
    end

    local leaderboardModal = Modals.buildLeaderboardModal(context)
    if leaderboardModal then
        table.insert(rootChildren, leaderboardModal)
    end

    local changeNameModal = Modals.buildChangeNameModal(context)
    if changeNameModal then
        table.insert(rootChildren, changeNameModal)
    end

    local statsModal = Modals.buildStatsModal(context)
    if statsModal then
        table.insert(rootChildren, statsModal)
    end

    local resetConfirmModal = Modals.buildResetConfirmModal(context)
    if resetConfirmModal then
        table.insert(rootChildren, resetConfirmModal)
    end

    local vfxOverlay = VfxManager.buildOverlayWidget(vp, context)
    if vfxOverlay then
        table.insert(rootChildren, vfxOverlay)
    end

    local rulesModal = Modals.buildRulesModal(context)
    if rulesModal then
        table.insert(rootChildren, rulesModal)
    end

    local shakeX, shakeY = VfxManager.getScreenOffset()

    return UI.Panel {
        id = "table_root",
        width = "100%",
        height = "100%",
        pointerEvents = "box-none",
        backgroundColor = { 12, 48, 36, 255 }, -- 深翡翠丝绒牌桌色
        justifyContent = "space-between",
        alignItems = "center",
        marginLeft = shakeX,
        marginTop = shakeY,
        children = rootChildren,
    }
end

return TableView
