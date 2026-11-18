-- scripts/ui/MenuView.lua
-- 干瞪眼大厅主菜单界面：人数模式选择、赛制模式选择、生涯战绩速览条、开局与继续未完对局入口
-- 针对移动端小屏/折叠屏/嵌入式 Web 视口深度自适应优化，支持 ScrollView 滚动与零截断布局

local UI = require("urhox-libs/UI")
local SaveManager = require("core/SaveManager")
local UICommon = require("ui/UICommon")
local Modals = require("ui/Modals")

local CreateCompactButton = UICommon.createCompactButton
local GetViewportMetrics = UICommon.getViewportMetrics

local MenuView = {}

function MenuView.build(context)
    local gs = context.gameState
    local vp = GetViewportMetrics()
    local isCompact = vp.isCompact
    local isShort = vp.isShort
    local isNarrow = vp.isNarrow

    local hasActiveSnap = gs:hasSavedActiveRound()

    -- 人数模式卡片组件（2人 / 3人 / 4人）
    local function createCountOption(count, badge, title, subtitle)
        local isSelected = (gs.playerCount == count)
        local bg = isSelected and { 16, 68, 48, 248 } or { 17, 30, 46, 232 }
        local border = isSelected and { 234, 179, 8, 255 } or { 71, 85, 105, 165 }
        local badgeBg = isSelected and { 218, 165, 32, 255 } or { 38, 52, 72, 230 }
        local badgeTextCol = isSelected and { 15, 23, 42, 255 } or { 203, 213, 225, 255 }

        local maxW = isNarrow and 108 or (isCompact and 168 or 195)
        local padH = isNarrow and 4 or (isCompact and 6 or 12)
        local padV = isNarrow and 5 or (isCompact and 6 or 10)

        local children = {
            UI.Panel {
                paddingHorizontal = (isNarrow and 4) or (isCompact and 6 or 8),
                paddingVertical = 1,
                backgroundColor = badgeBg,
                borderRadius = 4,
                flexShrink = 1,
                children = {
                    UI.Label {
                        text = badge,
                        fontSize = isNarrow and 9 or (isCompact and 10 or 11),
                        flexShrink = 1,
                        fontColor = badgeTextCol,
                    }
                }
            },
            UI.Label {
                text = title,
                fontSize = isNarrow and 13 or (isCompact and 14 or 16),
                flexShrink = 1,
                fontColor = isSelected and { 254, 240, 138, 255 } or { 248, 250, 252, 255 },
            },
        }

        if not isNarrow and subtitle then
            table.insert(children, UI.Label {
                text = subtitle,
                fontSize = isCompact and 9 or 11,
                flexShrink = 1,
                fontColor = isSelected and { 167, 243, 208, 240 } or { 148, 163, 184, 220 },
            })
        end

        return UI.Panel {
            flex = 1,
            flexShrink = 1,
            maxWidth = maxW,
            paddingHorizontal = padH,
            paddingVertical = padV,
            gap = isCompact and 2 or 4,
            backgroundColor = bg,
            borderRadius = isCompact and 8 or 12,
            borderWidth = isSelected and 2 or 1,
            borderColor = border,
            alignItems = "center",
            onClick = function()
                if hasActiveSnap then
                    if context.showFeedback then
                        context.showFeedback("当前有未完成对局，请先继续完成或认输重开后再切换人数")
                    else
                        context.feedbackMsg = "当前有未完成对局，请先继续完成或认输重开后再切换人数"
                    end
                    context.requestRebuild()
                    return
                end
                gs:setupPlayers(count)
                SaveManager.save(gs)
                context.requestRebuild()
            end,
            children = children,
        }
    end

    local human = gs:getHumanPlayer()
    local currentScore = human and human.score or 1000
    local nextRoundNum = (gs.totalRounds or 0) + 1
    local stats = gs.statsManager
    local winRateStr = stats and stats:getWinRateText() or "0.0%"
    local streak = stats and stats.career.currentStreak or 0
    local customName = gs and gs.customPlayerName or "牌圣玩家"

    -- 存档战绩档案栏（紧凑双层结构：上层玩家身份与核心战绩，下层三大核心操作按钮）
    local saveStatsBar = UI.Panel {
        width = "100%",
        paddingHorizontal = isCompact and 8 or 14,
        paddingVertical = isCompact and 5 or 8,
        backgroundColor = { 10, 46, 33, 225 },
        borderRadius = 8,
        borderWidth = 1,
        borderColor = { 218, 165, 32, 135 },
        flexDirection = "column",
        gap = isCompact and 4 or 6,
        alignItems = "center",
        children = {
            -- 第一层：玩家昵称 + 改名按钮 + 核心战绩数据
            UI.Panel {
                width = "100%",
                flexDirection = "row",
                justifyContent = "space-between",
                alignItems = "center",
                flexWrap = "wrap",
                gap = 4,
                children = {
                    UI.Panel {
                        flexDirection = "row",
                        alignItems = "center",
                        gap = 4,
                        children = {
                            UI.Label {
                                text = "玩家: " .. customName,
                                fontSize = isCompact and 11 or 12,
                                fontColor = { 254, 240, 138, 255 },
                            },
                            CreateCompactButton({
                                text = "改名",
                                variant = "secondary",
                                isCompact = true,
                                height = 20,
                                paddingHorizontal = 5,
                                fontSize = 10,
                                onClick = function()
                                    context.showChangeNameModal = true
                                    context.tempInputName = customName
                                    context.nameErrorMsg = nil
                                    context.requestRebuild()
                                end,
                            }),
                            UI.Panel {
                                paddingHorizontal = 5,
                                paddingVertical = 1,
                                backgroundColor = (gs.isMaxLuckPlayer and gs:isMaxLuckPlayer())
                                    and { 245, 158, 11, 245 } or { 51, 65, 85, 225 },
                                borderRadius = 4,
                                children = {
                                    UI.Label {
                                        text = (gs.isMaxLuckPlayer and gs:isMaxLuckPlayer())
                                            and "幸运:60~100" or "幸运:0~80",
                                        fontSize = 9,
                                        fontColor = (gs.isMaxLuckPlayer and gs:isMaxLuckPlayer())
                                            and { 15, 23, 42, 255 } or { 226, 232, 240, 255 },
                                    }
                                }
                            },
                        }
                    },
                    UI.Panel {
                        flexDirection = "row",
                        alignItems = "center",
                        gap = isCompact and 4 or 6,
                        children = {
                            UI.Label {
                                text = string.format("积分: %d", currentScore),
                                fontSize = isCompact and 11 or 12,
                                fontColor = { 253, 224, 71, 255 },
                            },
                            UI.Label {
                                text = "|",
                                fontSize = 10,
                                fontColor = { 100, 116, 139, 180 },
                            },
                            UI.Label {
                                text = string.format("胜率: %s", winRateStr),
                                fontSize = isCompact and 10 or 11,
                                fontColor = { 226, 232, 240, 235 },
                            },
                            UI.Label {
                                text = "|",
                                fontSize = 10,
                                fontColor = { 100, 116, 139, 180 },
                            },
                            UI.Label {
                                text = string.format("连胜: %d", streak),
                                fontSize = isCompact and 10 or 11,
                                fontColor = { 226, 232, 240, 235 },
                            },
                        }
                    }
                }
            },
            -- 第二层：三大核心操作按钮（全服天梯、详细战绩、重置数据）
            UI.Panel {
                width = "100%",
                flexDirection = "row",
                justifyContent = "center",
                alignItems = "center",
                gap = isCompact and 5 or 8,
                children = {
                    CreateCompactButton({
                        text = "全服天梯",
                        variant = "warning",
                        isCompact = true,
                        flex = 1,
                        maxWidth = 140,
                        height = isCompact and 25 or 28,
                        paddingHorizontal = 4,
                        fontSize = isCompact and 10 or 11,
                        onClick = function()
                            context.showLeaderboardModal = true
                            context.requestRebuild()
                        end,
                    }),
                    CreateCompactButton({
                        text = "详细战绩",
                        variant = "info",
                        isCompact = true,
                        flex = 1,
                        maxWidth = 140,
                        height = isCompact and 25 or 28,
                        paddingHorizontal = 4,
                        fontSize = isCompact and 10 or 11,
                        onClick = function()
                            context.showStatsModal = true
                            context.requestRebuild()
                        end,
                    }),
                    CreateCompactButton({
                        text = "重置战绩",
                        variant = "danger",
                        isCompact = true,
                        flex = 1,
                        maxWidth = 140,
                        height = isCompact and 25 or 28,
                        paddingHorizontal = 4,
                        fontSize = isCompact and 10 or 11,
                        onClick = function()
                            context.showResetConfirmModal = true
                            context.requestRebuild()
                        end,
                    }),
                }
            }
        }
    }

    -- 底部操作按钮组（开局主操作 + 玩法规则 + 断线续玩）
    local startBtnLabel = (gs.totalRounds > 0)
        and string.format("开始第 %d 局 (%d人桌)", nextRoundNum, gs.playerCount)
        or string.format("立即发牌开局 (%d人桌)", gs.playerCount)

    local menuActionButtons = {}
    table.insert(menuActionButtons, CreateCompactButton({
        text = "玩法规则",
        variant = "secondary",
        isCompact = isCompact,
        height = isCompact and 34 or 38,
        paddingHorizontal = isCompact and 12 or 18,
        fontSize = isCompact and 12 or 13,
        onClick = function()
            context.showRulesModal = true
            context.requestRebuild()
        end,
    }))

    if hasActiveSnap then
        local snap = gs.savedActiveRound
        table.insert(menuActionButtons, CreateCompactButton({
            id = "btn_forfeit_round",
            text = "认输重开",
            variant = "danger",
            isCompact = isCompact,
            height = isCompact and 34 or 38,
            paddingHorizontal = isCompact and 10 or 14,
            fontSize = isCompact and 12 or 13,
            onClick = function()
                local ok, penalty = gs:forfeitActiveRound()
                if ok then
                    local msg = string.format("已认输放弃上局（判负 -%d 分并计入战绩），请开启新局", penalty or 0)
                    if context.showFeedback then
                        context.showFeedback(msg)
                    else
                        context.feedbackMsg = msg
                    end
                    context.requestRebuild()
                end
            end,
        }))
        table.insert(menuActionButtons, CreateCompactButton({
            id = "btn_resume_round",
            text = string.format("继续第%d局(%d人)", snap.roundNumber or 1, snap.playerCount or 3),
            variant = "primary",
            isCompact = isCompact,
            flex = isNarrow and 1 or nil,
            height = isCompact and 36 or 40,
            paddingHorizontal = isCompact and 14 or 22,
            fontSize = isCompact and 13 or 15,
            fontWeight = "bold",
            onClick = function()
                if gs:resumeActiveRound() then
                    context.hideRoundOverModal = false
                    context.feedbackMsg = ""
                    context.aiTimer = 0
                    context.requestRebuild()
                end
            end,
        }))
    else
        table.insert(menuActionButtons, CreateCompactButton({
            id = "btn_start_round",
            text = startBtnLabel,
            variant = "primary",
            isCompact = isCompact,
            flex = isNarrow and 1 or nil,
            height = isCompact and 36 or 40,
            paddingHorizontal = isCompact and 16 or 24,
            fontSize = isCompact and 14 or 15,
            fontWeight = "bold",
            onClick = function()
                gs:setupPlayers(gs.playerCount)
                context.startNextRound()
            end,
        }))
    end

    local menuActionPanel = UI.Panel {
        width = "100%",
        flexDirection = "row",
        gap = isCompact and 6 or 10,
        justifyContent = "center",
        alignItems = "center",
        children = menuActionButtons,
    }

    local cardChildren = {
        -- 顶部副标题铭牌
        UI.Panel {
            paddingHorizontal = 12,
            paddingVertical = 1,
            backgroundColor = { 20, 52, 40, 230 },
            borderRadius = 10,
            borderWidth = 1,
            borderColor = { 218, 165, 32, 140 },
            children = {
                UI.Label {
                    text = "STARE-AND-WAIT POKER  ·  经典扑克竞技",
                    fontSize = isCompact and 9 or 11,
                    fontColor = { 245, 208, 97, 235 },
                }
            }
        },
        UI.Label {
            text = "干  瞪  眼",
            fontSize = isShort and 20 or (isCompact and 24 or 32),
            fontColor = { 245, 208, 97, 255 },
        },
        saveStatsBar,
    }



    -- 人数模式卡片行（2人 / 3人 / 4人）
    table.insert(cardChildren, UI.Panel {
        width = "100%",
        flexDirection = "row",
        gap = isCompact and 6 or 12,
        justifyContent = "center",
        alignItems = "center",
        children = {
            createCountOption(2, "极速", "2人对局", "1玩家 vs 1电脑"),
            createCountOption(3, "经典", "3人牌局", "1玩家 vs 2电脑"),
            createCountOption(4, "满桌", "4人竞技", "1玩家 vs 3电脑"),
        }
    })

    -- 实时全服积分榜极速预览横幅（紧凑单行，点击直达全服天梯榜）
    local rankingList, myRankInfo = {}, { rank = 1 }
    if gs.statsManager and gs.statsManager.getLeaderboardList then
        rankingList, myRankInfo = gs.statsManager:getLeaderboardList(customName)
    end
    local rankPreviewParts = {}
    for i = 1, math.min(2, #rankingList) do
        local it = rankingList[i]
        local prefix = (i == 1 and "榜首" or "榜眼")
        table.insert(rankPreviewParts, string.format("%s %s(%d分)", prefix, it.name, it.score))
    end
    local myRankDesc = string.format("我的排位: 第%d名", myRankInfo.rank or 1)
    local rankPreviewText = "全服天梯: " .. ((#rankPreviewParts > 0) and (table.concat(rankPreviewParts, " · ") .. " · ") or "") .. myRankDesc .. " [点击查看]"

    table.insert(cardChildren, UI.Panel {
        width = "100%",
        paddingHorizontal = isCompact and 8 or 12,
        paddingVertical = isCompact and 3 or 5,
        backgroundColor = { 20, 36, 52, 220 },
        borderRadius = 6,
        borderWidth = 1,
        borderColor = { 234, 179, 8, 140 },
        alignItems = "center",
        justifyContent = "center",
        onClick = function()
            context.showLeaderboardModal = true
            context.requestRebuild()
        end,
        children = {
            UI.Label {
                text = rankPreviewText,
                fontSize = isCompact and 10 or 11,
                flexShrink = 1,
                fontColor = { 254, 240, 138, 255 },
            }
        }
    })

    table.insert(cardChildren, menuActionPanel)

    if context.feedbackMsg and context.feedbackMsg ~= "" then
        table.insert(cardChildren, UI.Label {
            text = context.feedbackMsg,
            fontSize = isCompact and 11 or 12,
            fontColor = { 74, 222, 128, 255 },
        })
    end

    local menuCard = UI.Panel {
        width = "96%",
        maxWidth = 620,
        paddingHorizontal = isNarrow and 8 or (isCompact and 12 or 20),
        paddingVertical = isCompact and 8 or 16,
        gap = isCompact and 6 or 10,
        backgroundColor = { 10, 22, 35, 246 },
        borderRadius = isCompact and 14 or 20,
        borderWidth = 1.8,
        borderColor = { 218, 165, 32, 210 },
        alignItems = "center",
        children = cardChildren,
    }

    local safeContainer = UI.SafeAreaView {
        width = "100%",
        height = "100%",
        edges = "all",
        nativeMenuInset = true,
        pointerEvents = "box-none",
        children = {
            UI.ScrollView {
                width = "100%",
                height = "100%",
                scrollY = true,
                padding = isCompact and 4 or 12,
                children = {
                    UI.Panel {
                        width = "100%",
                        minHeight = "100%",
                        justifyContent = "center",
                        alignItems = "center",
                        children = {
                            menuCard,
                        }
                    }
                }
            }
        }
    }

    local menuChildren = {
        safeContainer,
    }

    local leaderboardModal = Modals.buildLeaderboardModal(context)
    if leaderboardModal then
        table.insert(menuChildren, leaderboardModal)
    end

    local statsModal = Modals.buildStatsModal(context)
    if statsModal then
        table.insert(menuChildren, statsModal)
    end

    local changeNameModal = Modals.buildChangeNameModal(context)
    if changeNameModal then
        table.insert(menuChildren, changeNameModal)
    end

    local resetConfirmModal = Modals.buildResetConfirmModal(context)
    if resetConfirmModal then
        table.insert(menuChildren, resetConfirmModal)
    end

    local rulesModal = Modals.buildRulesModal(context)
    if rulesModal then
        table.insert(menuChildren, rulesModal)
    end

    return UI.Panel {
        width = "100%",
        height = "100%",
        pointerEvents = "box-none",
        backgroundColor = { 8, 34, 25, 255 },
        justifyContent = "center",
        alignItems = "center",
        children = menuChildren,
    }
end

return MenuView
