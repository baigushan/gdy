-- scripts/ui/MenuView.lua
-- 干瞪眼大厅主菜单界面：人数模式选择、赛制模式选择、生涯战绩速览条、开局与继续未完对局入口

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

    -- 人数模式卡片组件（2人 / 3人 / 4人）
    local function createCountOption(count, badge, title, subtitle)
        local isSelected = (gs.playerCount == count)
        local bg = isSelected and { 16, 68, 48, 248 } or { 17, 30, 46, 232 }
        local border = isSelected and { 234, 179, 8, 255 } or { 71, 85, 105, 165 }
        local badgeBg = isSelected and { 218, 165, 32, 255 } or { 38, 52, 72, 230 }
        local badgeTextCol = isSelected and { 15, 23, 42, 255 } or { 203, 213, 225, 255 }

        local maxW = vp.isNarrow and 106 or (isCompact and 168 or 195)
        local padH = vp.isNarrow and 4 or (isCompact and 8 or 14)
        local padV = vp.isNarrow and 6 or (isCompact and 7 or 12)

        return UI.Panel {
            flex = 1,
            flexShrink = 1,
            maxWidth = maxW,
            paddingHorizontal = padH,
            paddingVertical = padV,
            gap = isCompact and 3 or 5,
            backgroundColor = bg,
            borderRadius = isCompact and 10 or 14,
            borderWidth = isSelected and 2.2 or 1,
            borderColor = border,
            alignItems = "center",
            onClick = function()
                gs:setupPlayers(count)
                SaveManager.save(gs)
                context.requestRebuild()
            end,
            children = {
                UI.Panel {
                    paddingHorizontal = (vp.isNarrow and 4) or (isCompact and 6 or 9),
                    paddingVertical = 1,
                    backgroundColor = badgeBg,
                    borderRadius = 5,
                    flexShrink = 1,
                    children = {
                        UI.Label {
                            text = badge,
                            fontSize = vp.isNarrow and 9 or (isCompact and 10 or 11),
                            flexShrink = 1,
                            fontColor = badgeTextCol,
                        }
                    }
                },
                UI.Label {
                    text = title,
                    fontSize = vp.isNarrow and 13 or (isCompact and 14 or 17),
                    flexShrink = 1,
                    fontColor = isSelected and { 254, 240, 138, 255 } or { 248, 250, 252, 255 },
                },
                UI.Label {
                    text = subtitle,
                    fontSize = vp.isNarrow and 9 or (isCompact and 10 or 12),
                    flexShrink = 1,
                    fontColor = isSelected and { 167, 243, 208, 240 } or { 148, 163, 184, 220 },
                },
            }
        }
    end

    local human = gs:getHumanPlayer()
    local currentScore = human and human.score or 1000
    local nextRoundNum = (gs.totalRounds or 0) + 1
    local hasActiveSnap = gs:hasSavedActiveRound()
    local stats = gs.statsManager
    local winRateStr = stats and stats:getWinRateText() or "0.0%"
    local streak = stats and stats.career.currentStreak or 0
    local customName = gs and gs.customPlayerName or "牌圣玩家"

    -- 存档战绩档案栏（移动端窄屏自适应双行）
    local saveStatsBar
    if vp.isNarrow then
        saveStatsBar = UI.Panel {
            width = "100%",
            paddingHorizontal = 10,
            paddingVertical = 7,
            backgroundColor = { 10, 46, 33, 225 },
            borderRadius = 10,
            borderWidth = 1,
            borderColor = { 218, 165, 32, 135 },
            flexDirection = "column",
            gap = 6,
            children = {
                UI.Panel {
                    width = "100%",
                    flexDirection = "row",
                    justifyContent = "space-between",
                    alignItems = "center",
                    children = {
                        UI.Panel {
                            flexDirection = "row",
                            alignItems = "center",
                            gap = 4,
                            children = {
                                UI.Label {
                                    text = "玩家: " .. customName,
                                    fontSize = 11,
                                    fontColor = { 254, 240, 138, 255 },
                                },
                                CreateCompactButton({
                                    text = "改名",
                                    variant = "secondary",
                                    isCompact = true,
                                    height = 22,
                                    paddingHorizontal = 6,
                                    fontSize = 10,
                                    onClick = function()
                                        context.showChangeNameModal = true
                                        context.tempInputName = customName
                                        context.requestRebuild()
                                    end,
                                }),
                            }
                        },
                        UI.Label {
                            text = string.format("积分: %d | 胜率: %s | 连胜: %d", currentScore, winRateStr, streak),
                            fontSize = 10,
                            fontColor = { 234, 214, 152, 255 },
                        }
                    }
                },
                UI.Panel {
                    width = "100%",
                    flexDirection = "row",
                    gap = 4,
                    alignItems = "center",
                    children = {
                        CreateCompactButton({
                            text = "全服天梯",
                            variant = "warning",
                            isCompact = true,
                            flex = 1,
                            height = 28,
                            paddingHorizontal = 4,
                            fontSize = 11,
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
                            height = 28,
                            paddingHorizontal = 4,
                            fontSize = 11,
                            onClick = function()
                                context.showStatsModal = true
                                context.requestRebuild()
                            end,
                        }),
                        CreateCompactButton({
                            text = "重置",
                            variant = "danger",
                            isCompact = true,
                            flex = 1,
                            height = 28,
                            paddingHorizontal = 4,
                            fontSize = 11,
                            onClick = function()
                                context.showResetConfirmModal = true
                                context.requestRebuild()
                            end,
                        }),
                    }
                }
            }
        }
    else
        saveStatsBar = UI.Panel {
            width = "100%",
            paddingHorizontal = isCompact and 10 or 16,
            paddingVertical = isCompact and 6 or 9,
            backgroundColor = { 10, 46, 33, 225 },
            borderRadius = 10,
            borderWidth = 1,
            borderColor = { 218, 165, 32, 135 },
            flexDirection = "row",
            justifyContent = "space-between",
            alignItems = "center",
            gap = 8,
            children = {
                UI.Panel {
                    flexDirection = "row",
                    alignItems = "center",
                    gap = 6,
                    children = {
                        UI.Label {
                            text = string.format("玩家: 【%s】", customName),
                            fontSize = isCompact and 10 or 12,
                            fontColor = { 254, 240, 138, 255 },
                        },
                        CreateCompactButton({
                            text = "改名",
                            variant = "secondary",
                            isCompact = true,
                            height = isCompact and 20 or 24,
                            paddingHorizontal = isCompact and 6 or 8,
                            fontSize = 10,
                            onClick = function()
                                context.showChangeNameModal = true
                                context.tempInputName = customName
                                context.requestRebuild()
                            end,
                        }),
                        UI.Label {
                            text = string.format("|  积分: %d  |  胜率: %s  |  连胜: %d  |  最高倍数: x%d",
                                currentScore, winRateStr, streak, gs.maxMultiplier or 1),
                            fontSize = isCompact and 10 or 12,
                            flexShrink = 1,
                            fontColor = { 234, 214, 152, 255 },
                        },
                    }
                },
                UI.Panel {
                    flexDirection = "row",
                    gap = 6,
                    alignItems = "center",
                    children = {
                        CreateCompactButton({
                            text = "全服天梯",
                            variant = "warning",
                            isCompact = true,
                            height = isCompact and 24 or 28,
                            paddingHorizontal = isCompact and 8 or 12,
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
                            height = isCompact and 24 or 28,
                            paddingHorizontal = isCompact and 8 or 12,
                            fontSize = isCompact and 10 or 11,
                            onClick = function()
                                context.showStatsModal = true
                                context.requestRebuild()
                            end,
                        }),
                        CreateCompactButton({
                            text = "重置",
                            variant = "danger",
                            isCompact = true,
                            height = isCompact and 24 or 28,
                            paddingHorizontal = isCompact and 6 or 10,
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
    end

    -- 底部操作按钮组（移动端双行强化触控）
    local menuActionPanel
    local startBtnLabel = (gs.totalRounds > 0)
        and string.format("开始第 %d 局 (%d人桌)", nextRoundNum, gs.playerCount)
        or string.format("立即发牌开局 (%d人桌)", gs.playerCount)

    if vp.isNarrow then
        local topBtns = {
            CreateCompactButton({
                text = "全服积分榜",
                variant = "warning",
                isCompact = true,
                flex = 1,
                height = 36,
                fontSize = 12,
                onClick = function()
                    context.showLeaderboardModal = true
                    context.requestRebuild()
                end,
            }),
            CreateCompactButton({
                text = "玩法规则",
                variant = "secondary",
                isCompact = true,
                flex = 1,
                height = 36,
                fontSize = 12,
                onClick = function()
                    context.showRulesModal = true
                    context.requestRebuild()
                end,
            }),
        }

        local actionColumnChildren = {
            UI.Panel {
                width = "100%",
                flexDirection = "row",
                gap = 8,
                children = topBtns,
            }
        }

        if hasActiveSnap then
            local snap = gs.savedActiveRound
            table.insert(actionColumnChildren, CreateCompactButton({
                text = string.format("继续未完牌局 (第%d局·%d人)", snap.roundNumber or 1, snap.playerCount or 3),
                variant = "success",
                isCompact = true,
                width = "100%",
                height = 38,
                fontSize = 13,
                onClick = function()
                    if gs:resumeActiveRound() then
                        context.hideRoundOverModal = false
                        context.feedbackMsg = ""
                        context.aiTimer = 0
                        context.requestRebuild()
                    end
                end,
            }))
        end

        table.insert(actionColumnChildren, CreateCompactButton({
            text = startBtnLabel,
            variant = "primary",
            isCompact = true,
            width = "100%",
            height = 42,
            fontSize = 15,
            fontWeight = "bold",
            onClick = function()
                gs:setupPlayers(gs.playerCount)
                context.startNextRound()
            end,
        }))

        menuActionPanel = UI.Panel {
            width = "100%",
            flexDirection = "column",
            gap = 8,
            marginTop = 2,
            children = actionColumnChildren,
        }
    else
        local menuActionButtons = {
            CreateCompactButton({
                text = "全服积分榜",
                variant = "warning",
                isCompact = isCompact,
                height = isCompact and 32 or 38,
                paddingHorizontal = isCompact and 14 or 20,
                onClick = function()
                    context.showLeaderboardModal = true
                    context.requestRebuild()
                end,
            }),
            CreateCompactButton({
                text = "玩法规则",
                variant = "secondary",
                isCompact = isCompact,
                height = isCompact and 32 or 38,
                paddingHorizontal = isCompact and 14 or 20,
                onClick = function()
                    context.showRulesModal = true
                    context.requestRebuild()
                end,
            }),
        }

        if hasActiveSnap then
            local snap = gs.savedActiveRound
            table.insert(menuActionButtons, CreateCompactButton({
                text = string.format("继续未完牌局 (第%d局·%d人)", snap.roundNumber or 1, snap.playerCount or 3),
                variant = "success",
                isCompact = isCompact,
                height = isCompact and 32 or 38,
                paddingHorizontal = isCompact and 14 or 20,
                onClick = function()
                    if gs:resumeActiveRound() then
                        context.hideRoundOverModal = false
                        context.feedbackMsg = ""
                        context.aiTimer = 0
                        context.requestRebuild()
                    end
                end,
            }))
        end

        table.insert(menuActionButtons, CreateCompactButton({
            text = startBtnLabel,
            variant = "primary",
            isCompact = isCompact,
            height = isCompact and 32 or 38,
            paddingHorizontal = isCompact and 18 or 26,
            onClick = function()
                gs:setupPlayers(gs.playerCount)
                context.startNextRound()
            end,
        }))

        menuActionPanel = UI.Panel {
            flexDirection = "row",
            gap = isCompact and 8 or 12,
            marginTop = 2,
            justifyContent = "center",
            alignItems = "center",
            children = menuActionButtons,
        }
    end

    local cardChildren = {
        -- 顶部副标题铭牌
        UI.Panel {
            paddingHorizontal = 14,
            paddingVertical = 2,
            backgroundColor = { 20, 52, 40, 230 },
            borderRadius = 12,
            borderWidth = 1,
            borderColor = { 218, 165, 32, 140 },
            children = {
                UI.Label {
                    text = "STARE-AND-WAIT POKER  ·  经典扑克竞技",
                    fontSize = isCompact and 10 or 11,
                    fontColor = { 245, 208, 97, 235 },
                }
            }
        },
        UI.Label {
            text = "干  瞪  眼",
            fontSize = isShort and 22 or (isCompact and 26 or 34),
            fontColor = { 245, 208, 97, 255 },
        },
        saveStatsBar,
    }

    if not isShort then
        table.insert(cardChildren, UI.Panel {
            width = "100%",
            paddingHorizontal = isCompact and 10 or 14,
            paddingVertical = isCompact and 6 or 10,
            backgroundColor = { 16, 29, 44, 210 },
            borderRadius = 10,
            borderWidth = 1,
            borderColor = { 71, 85, 105, 110 },
            gap = 3,
            children = {
                UI.Label {
                    text = "核心法则：庄6闲5  |  压牌点数严格大1点（王牌 2 通压单牌 / 对2 通压对子）  |  大小王百搭",
                    fontSize = isCompact and 11 or 12,
                    flexShrink = 1,
                    fontColor = { 241, 245, 249, 255 },
                },
                UI.Label {
                    text = "翻倍机制：顺子3张起  |  连对2连起  |  无人接牌自动摸牌  |  炸弹/全关/春天/留王(大小王)均可翻倍叠加",
                    fontSize = isCompact and 10 or 12,
                    flexShrink = 1,
                    fontColor = { 148, 163, 184, 255 },
                },
            }
        })
    end

    table.insert(cardChildren, UI.Panel {
        width = "100%",
        flexDirection = "row",
        gap = isCompact and 8 or 14,
        justifyContent = "center",
        alignItems = "center",
        children = {
            createCountOption(2, "极速对局", "2 人对决", "1 玩家 vs 1 电脑"),
            createCountOption(3, "经典模式", "3 人牌局", "1 玩家 vs 2 电脑"),
            createCountOption(4, "满桌竞技", "4 人满桌", "1 玩家 vs 3 电脑"),
        }
    })

    -- 主界面实时全服积分榜极速预览横幅
    local rankingList, myRankInfo = {}, { rank = 1 }
    if gs.statsManager and gs.statsManager.getLeaderboardList then
        rankingList, myRankInfo = gs.statsManager:getLeaderboardList(customName)
    end
    local rankPreviewParts = {}
    for i = 1, math.min(3, #rankingList) do
        local it = rankingList[i]
        local prefix = (i == 1 and "冠军" or (i == 2 and "亚军" or "季军"))
        table.insert(rankPreviewParts, string.format("【%s】%s: %d分", prefix, it.name, it.score))
    end
    local myRankDesc = string.format("我的全服排位: 第%d名", myRankInfo.rank or 1)
    local rankPreviewText
    if #rankingList == 1 then
        rankPreviewText = string.format("全服积分榜  |  【第1名】%s: %d分  ·  全服真实联机天梯 (点击查看)", rankingList[1].name, rankingList[1].score)
    elseif #rankingList > 1 then
        rankPreviewText = "全服积分榜  |  " .. table.concat(rankPreviewParts, "   |   ") .. "   ·   " .. myRankDesc .. " (点击查看)"
    else
        rankPreviewText = "全服积分榜：记录所有真实玩家天梯积分 (点击查看)"
    end

    table.insert(cardChildren, UI.Panel {
        width = "100%",
        paddingHorizontal = isCompact and 8 or 12,
        paddingVertical = isCompact and 4 or 6,
        backgroundColor = { 20, 36, 52, 220 },
        borderRadius = 8,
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
                fontSize = isCompact and 10 or 12,
                flexShrink = 1,
                fontColor = { 254, 240, 138, 255 },
            }
        }
    })

    table.insert(cardChildren, menuActionPanel)

    if context.feedbackMsg and context.feedbackMsg ~= "" then
        table.insert(cardChildren, UI.Label {
            text = context.feedbackMsg,
            fontSize = isCompact and 11 or 13,
            fontColor = { 74, 222, 128, 255 },
        })
    end

    local menuCard = UI.Panel {
        width = "94%",
        maxWidth = 650,
        maxHeight = isShort and "94%" or "90%",
        paddingHorizontal = vp.isNarrow and 10 or (isCompact and 14 or 24),
        paddingVertical = isShort and 8 or (isCompact and 12 or 20),
        gap = isShort and 5 or (isCompact and 8 or 12),
        backgroundColor = { 10, 22, 35, 246 },
        borderRadius = isCompact and 16 or 22,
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
        justifyContent = "center",
        alignItems = "center",
        padding = isCompact and 6 or 16,
        children = {
            menuCard,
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
