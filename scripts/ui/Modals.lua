-- scripts/ui/Modals.lua
-- 干瞪眼全套遮罩弹窗组件集合：规则说明、战绩流水、清空确认、单局结算与完赛盛典

local UI = require("urhox-libs/UI")
local GameState = require("core/GameState")
local SaveManager = require("core/SaveManager")
local UICommon = require("ui/UICommon")
local LeaderboardModal = require("ui/LeaderboardModal")

local CreateCompactButton = UICommon.createCompactButton
local GetViewportMetrics = UICommon.getViewportMetrics

local Modals = {}

-- ============================================================================
-- 1. 规则说明弹窗
-- ============================================================================

function Modals.buildRulesModal(context)
    if not context.showRulesModal then
        return nil
    end

    local vp = GetViewportMetrics()
    local isCompact = vp.isCompact
    local isShort = vp.isShort

    local rulesList = {
        "1. 【人数与发牌】支持 2~4 人同台竞技，一副牌 54 张；开局庄家发 6 张，闲家各发 5 张。",
        "2. 【大1点与2通压】普通牌压牌需牌型相同且点数严格大 1 点；王牌 2 可通压同类牌（单张 2 通压任意单牌，对 2 通压任意对子）。",
        "3. 【基础牌型】单牌、对子、顺子（最少 3 张连续，2 不进顺子）、连对（最少 2 连对，2 不进连对）。",
        "4. 【百搭大小王】大小王为百搭万能牌，不可单独打出，需配合普通牌组成对子、顺子、连对或炸弹。",
        "5. 【炸弹体系】王炸（双王）> 四炸（4张同点）> 三炸（3张同点）。炸弹可压任何普通牌；同级炸弹只需点数更大。",
        "6. 【自动摸牌、单张托管与思考限时】一圈无人接牌回到出牌人时，系统自动摸 1 张牌补充手牌；当手牌仅剩最后 1 张时自动开启【托管】；每回合设 30 秒思考倒计时，超时自动过牌或替出，最后 5 秒打点警示。",
        "7. 【倍数、全关、春天与留王】三炸 2 倍，四炸 4 倍，王炸 4 倍；其余家均未出牌触发【春天】翻 4 倍；部分玩家未出牌触发【全关】翻 2 倍、局终手留大小王触发【留王翻倍】（每张王翻 2 倍），全关与留王仅对触发玩家自身生效（不影响其他玩家），且均可叠加！",
        "8. 【存档与连玩】对局全程自动保存积分与半局进度；单局结束后由赢家下局坐庄，支持无限局连玩。",
    }

    local ruleLabels = {}
    for _, line in ipairs(rulesList) do
        table.insert(ruleLabels, UI.Label {
            text = line,
            fontSize = isCompact and 11 or 13,
            flexShrink = 1,
            fontColor = { 226, 232, 240, 255 },
        })
    end

    local dialogCard = UI.Panel {
        width = "92%",
        maxWidth = 640,
        maxHeight = isShort and "94%" or "90%",
        padding = isCompact and 12 or 20,
        gap = isCompact and 8 or 12,
        backgroundColor = { 11, 24, 38, 252 },
        borderRadius = 16,
        borderWidth = 1.8,
        borderColor = { 218, 165, 32, 225 },
        alignItems = "center",
        children = {
            UI.Label {
                text = "干瞪眼 (Stare-and-Wait Poker) 玩法规则",
                fontSize = isCompact and 15 or 18,
                flexShrink = 1,
                fontColor = { 245, 208, 97, 255 },
            },
            UI.Panel {
                width = "100%",
                maxHeight = isShort and 180 or (isCompact and 240 or 320),
                overflow = "scroll",
                padding = isCompact and 8 or 12,
                backgroundColor = { 17, 32, 48, 215 },
                borderRadius = 10,
                borderWidth = 1,
                borderColor = { 71, 85, 105, 110 },
                gap = isCompact and 4 or 7,
                children = ruleLabels,
            },
            CreateCompactButton({
                text = "我知道了",
                variant = "primary",
                isCompact = isCompact,
                height = isCompact and 34 or 38,
                paddingHorizontal = 28,
                onClick = function()
                    context.showRulesModal = false
                    context.requestRebuild()
                end,
            }),
        }
    }

    return UI.Panel {
        position = "absolute",
        top = 0,
        left = 0,
        right = 0,
        bottom = 0,
        backgroundColor = { 4, 12, 10, 210 },
        justifyContent = "center",
        alignItems = "center",
        pointerEvents = "auto",
        children = {
            UI.SafeAreaView {
                width = "100%",
                height = "100%",
                edges = "all",
                nativeMenuInset = true,
                pointerEvents = "box-none",
                justifyContent = "center",
                alignItems = "center",
                children = {
                    dialogCard,
                }
            }
        }
    }
end

-- ============================================================================
-- 2. 清空战绩二次确认弹窗
-- ============================================================================

function Modals.buildResetConfirmModal(context)
    if not context.showResetConfirmModal then
        return nil
    end

    local vp = GetViewportMetrics()
    local isCompact = vp.isCompact

    local dialogCard = UI.Panel {
        width = "88%",
        maxWidth = 420,
        padding = isCompact and 14 or 20,
        gap = isCompact and 10 or 14,
        backgroundColor = { 15, 23, 42, 252 },
        borderRadius = 14,
        borderWidth = 1.8,
        borderColor = { 239, 68, 68, 220 },
        alignItems = "center",
        children = {
            UI.Label {
                text = "清空战绩与历史记录",
                fontSize = isCompact and 15 or 17,
                flexShrink = 1,
                fontColor = { 248, 113, 113, 255 },
            },
            UI.Label {
                text = "确定要清空全部战绩统计、胜率连胜数据与对局历史流水吗？清空后将恢复为初始状态，此操作无法撤销。",
                fontSize = isCompact and 11 or 12,
                flexShrink = 1,
                fontColor = { 226, 232, 240, 240 },
            },
            UI.Panel {
                flexDirection = "row",
                gap = 12,
                marginTop = 4,
                children = {
                    CreateCompactButton({
                        text = "取消",
                        variant = "secondary",
                        isCompact = isCompact,
                        height = isCompact and 34 or 36,
                        paddingHorizontal = 20,
                        onClick = function()
                            context.showResetConfirmModal = false
                            context.requestRebuild()
                        end,
                    }),
                    CreateCompactButton({
                        text = "确认清空",
                        variant = "danger",
                        isCompact = isCompact,
                        height = isCompact and 34 or 36,
                        paddingHorizontal = 20,
                        onClick = function()
                            SaveManager.clearSave(context.gameState)
                            context.showResetConfirmModal = false
                            context.showFeedback("战绩与历史记录已重置清空")
                            context.requestRebuild()
                        end,
                    }),
                }
            }
        }
    }

    return UI.Panel {
        position = "absolute",
        top = 0,
        left = 0,
        right = 0,
        bottom = 0,
        backgroundColor = { 4, 12, 10, 220 },
        justifyContent = "center",
        alignItems = "center",
        pointerEvents = "auto",
        children = {
            UI.SafeAreaView {
                width = "100%",
                height = "100%",
                edges = "all",
                nativeMenuInset = true,
                pointerEvents = "box-none",
                justifyContent = "center",
                alignItems = "center",
                children = {
                    dialogCard,
                }
            }
        }
    }
end

-- ============================================================================
-- 3. 战绩档案与技术统计弹窗（全场积分榜、生涯统计与历史流水三标签页）
-- ============================================================================

function Modals.buildStatsModal(context)
    if not context.showStatsModal then
        return nil
    end

    local vp = GetViewportMetrics()
    local isCompact = vp.isCompact
    local stats = context.gameState.statsManager
    local career = stats and stats.career or {}
    local history = stats and stats.history or {}
    local currentTab = context.statsModalTab or "career"

    -- 标签页头部切换按钮 (排行榜 / 生涯统计 / 历史明细)
    local tabHeader = UI.Panel {
        width = "100%",
        flexDirection = "row",
        gap = 8,
        justifyContent = "center",
        alignItems = "center",
        children = {
            CreateCompactButton({
                text = "全场积分榜",
                variant = (currentTab == "leaderboard") and "primary" or "secondary",
                isCompact = isCompact,
                height = isCompact and 28 or 32,
                paddingHorizontal = isCompact and 10 or 16,
                onClick = function()
                    context.statsModalTab = "leaderboard"
                    context.requestRebuild()
                end,
            }),
            CreateCompactButton({
                text = "生涯技术统计",
                variant = (currentTab == "career") and "primary" or "secondary",
                isCompact = isCompact,
                height = isCompact and 28 or 32,
                paddingHorizontal = isCompact and 10 or 16,
                onClick = function()
                    context.statsModalTab = "career"
                    context.requestRebuild()
                end,
            }),
            CreateCompactButton({
                text = string.format("对局流水 (%d局)", #history),
                variant = (currentTab == "history") and "primary" or "secondary",
                isCompact = isCompact,
                height = isCompact and 28 or 32,
                paddingHorizontal = isCompact and 10 or 16,
                onClick = function()
                    context.statsModalTab = "history"
                    context.requestRebuild()
                end,
            }),
        }
    }

    local bodyContent = nil

    if currentTab == "leaderboard" then
        local cName = gs and gs.customPlayerName or "牌圣玩家"
        bodyContent = UI.Panel {
            width = "100%",
            gap = isCompact and 5 or 7,
            children = LeaderboardModal.buildLeaderboardRows(stats, isCompact, cName),
        }
    elseif currentTab == "career" then
        -- 1. 生涯技术统计内容
        local totalRounds = career.totalRounds or 0
        local totalWins = career.totalWins or 0
        local winRateText = stats and stats:getWinRateText() or "0.0%"
        local curStreak = career.currentStreak or 0
        local maxStreak = career.maxStreak or 0
        local maxWinScore = career.maxWinScore or 0
        local maxMultiplier = career.maxMultiplier or 1

        local bombs = career.bombsCount or {}
        local specials = career.specialsCount or {}
        local byCount = career.byPlayerCount or {}

        local function formatByCountText(countNum, title)
            local item = byCount[tostring(countNum)]
            local r = item and item.rounds or 0
            local w = item and item.wins or 0
            local rateStr = (r > 0) and string.format("%.1f%%", (w / r) * 100) or "--"
            return string.format("%s：%d 局 (%d 胜 · 胜率 %s)", title, r, w, rateStr)
        end

        bodyContent = UI.Panel {
            width = "100%",
            gap = isCompact and 6 or 10,
            children = {
                -- 核心指标卡片行
                UI.Panel {
                    width = "100%",
                    padding = isCompact and 8 or 12,
                    backgroundColor = { 15, 28, 42, 220 },
                    borderRadius = 10,
                    borderWidth = 1,
                    borderColor = { 218, 165, 32, 120 },
                    gap = 4,
                    children = {
                        UI.Label {
                            text = string.format("总局数: %d 局   |   总胜场: %d 胜   |   综合胜率: %s", totalRounds, totalWins, winRateText),
                            fontSize = isCompact and 12 or 14,
                            flexShrink = 1,
                            fontColor = { 254, 240, 138, 255 },
                        },
                        UI.Label {
                            text = string.format("当前连胜: %d 连胜   |   最高连胜: %d 连胜   |   最高单局得分: +%d 分   |   最高倍数: x%d",
                                curStreak, maxStreak, maxWinScore, maxMultiplier),
                            fontSize = isCompact and 11 or 12,
                            flexShrink = 1,
                            fontColor = { 226, 232, 240, 235 },
                        },
                    }
                },
                -- 特殊成就与牌型统计行
                UI.Panel {
                    width = "100%",
                    padding = isCompact and 8 or 12,
                    backgroundColor = { 13, 24, 38, 200 },
                    borderRadius = 10,
                    borderWidth = 1,
                    borderColor = { 71, 85, 105, 120 },
                    gap = 4,
                    children = {
                        UI.Label {
                            text = "【炸弹与特殊结算统计】",
                            fontSize = isCompact and 11 or 12,
                            flexShrink = 1,
                            fontColor = { 218, 165, 32, 240 },
                        },
                        UI.Label {
                            text = string.format("至高王炸: %d 次   |   四炸轰鸣: %d 次   |   三炸破阵: %d 次",
                                bombs.rocket or 0, bombs.bomb4 or 0, bombs.bomb3 or 0),
                            fontSize = isCompact and 11 or 12,
                            flexShrink = 1,
                            fontColor = { 203, 213, 225, 230 },
                        },
                        UI.Label {
                            text = string.format("春天四倍: %d 次   |   全关对手: %d 次   |   留王制裁: %d 次",
                                specials.spring or 0, specials.shutout or 0, specials.jokerPenalty or 0),
                            fontSize = isCompact and 11 or 12,
                            flexShrink = 1,
                            fontColor = { 203, 213, 225, 230 },
                        },
                    }
                },
                -- 分人数模式胜率行
                UI.Panel {
                    width = "100%",
                    padding = isCompact and 8 or 10,
                    backgroundColor = { 10, 20, 32, 190 },
                    borderRadius = 10,
                    borderWidth = 1,
                    borderColor = { 51, 65, 85, 110 },
                    gap = 3,
                    children = {
                        UI.Label {
                            text = "【各人数模式战绩分布】",
                            fontSize = isCompact and 11 or 12,
                            flexShrink = 1,
                            fontColor = { 148, 163, 184, 240 },
                        },
                        UI.Label {
                            text = formatByCountText(2, "2 人极速对决"),
                            fontSize = isCompact and 11 or 12,
                            flexShrink = 1,
                            fontColor = { 226, 232, 240, 220 },
                        },
                        UI.Label {
                            text = formatByCountText(3, "3 人经典牌局"),
                            fontSize = isCompact and 11 or 12,
                            flexShrink = 1,
                            fontColor = { 226, 232, 240, 220 },
                        },
                        UI.Label {
                            text = formatByCountText(4, "4 人满桌竞技"),
                            fontSize = isCompact and 11 or 12,
                            flexShrink = 1,
                            fontColor = { 226, 232, 240, 220 },
                        },
                    }
                },
            }
        }
    else
        -- 2. 对局历史流水内容
        if #history == 0 then
            bodyContent = UI.Panel {
                width = "100%",
                padding = 24,
                justifyContent = "center",
                alignItems = "center",
                children = {
                    UI.Label {
                        text = "暂无对局记录。完成一局比赛后，系统将自动记录该局详细胜负与倍数流水。",
                        fontSize = isCompact and 12 or 13,
                        flexShrink = 1,
                        fontColor = { 148, 163, 184, 255 },
                    }
                }
            }
        else
            local historyCards = {}
            for _, h in ipairs(history) do
                local winnerTag = h.isHumanWin and " [玩家获胜]" or (" [" .. h.winnerName .. "获胜]")
                local specialTags = ""
                if h.isSpring then specialTags = specialTags .. " [春天x4]" end
                if h.hasClosed then specialTags = specialTags .. " [全关x2]" end
                if h.hasJokerPenalty then specialTags = specialTags .. " [留王翻倍]" end

                local playerScoresText = {}
                for _, ps in ipairs(h.players or {}) do
                    local sign = (ps.deltaScore >= 0) and "+" or ""
                    table.insert(playerScoresText, string.format("%s: %s%d分", ps.name, sign, ps.deltaScore))
                end

                table.insert(historyCards, UI.Panel {
                    width = "100%",
                    padding = isCompact and 6 or 8,
                    backgroundColor = h.isHumanWin and { 16, 52, 36, 200 } or { 18, 28, 42, 195 },
                    borderRadius = 8,
                    borderWidth = 1,
                    borderColor = h.isHumanWin and { 218, 165, 32, 140 } or { 71, 85, 105, 110 },
                    gap = 2,
                    children = {
                        UI.Panel {
                            width = "100%",
                            flexDirection = "row",
                            justifyContent = "space-between",
                            alignItems = "center",
                            children = {
                                UI.Label {
                                    text = string.format("第 %d 局 (%s)  ·  %d人模式%s%s", h.roundNumber, h.time or "", h.playerCount, winnerTag, specialTags),
                                    fontSize = isCompact and 11 or 12,
                                    flexShrink = 1,
                                    fontColor = h.isHumanWin and { 254, 240, 138, 255 } or { 248, 250, 252, 255 },
                                },
                                UI.Label {
                                    text = string.format("倍数: x%d", h.maxMultiplier or h.multiplier or 1),
                                    fontSize = isCompact and 10 or 11,
                                    flexShrink = 0,
                                    fontColor = { 203, 213, 225, 230 },
                                },
                            }
                        },
                        UI.Label {
                            text = table.concat(playerScoresText, "   |   "),
                            fontSize = isCompact and 10 or 11,
                            flexShrink = 1,
                            fontColor = { 148, 163, 184, 240 },
                        },
                    }
                })
            end

            bodyContent = UI.Panel {
                width = "100%",
                maxHeight = isCompact and 220 or 280,
                overflow = "scroll",
                gap = 5,
                children = historyCards,
            }
        end
    end

    local dialogCard = UI.Panel {
        width = "94%",
        maxWidth = 660,
        maxHeight = isShort and "94%" or "90%",
        padding = isCompact and 10 or 18,
        gap = isCompact and 6 or 10,
        backgroundColor = { 10, 22, 36, 252 },
        borderRadius = 16,
        borderWidth = 1.8,
        borderColor = { 218, 165, 32, 225 },
        alignItems = "center",
        children = {
            UI.Label {
                text = "干瞪眼战绩档案与技术统计",
                fontSize = isCompact and 16 or 19,
                flexShrink = 1,
                fontColor = { 245, 208, 97, 255 },
            },
            tabHeader,
            UI.Panel {
                width = "100%",
                maxHeight = isShort and 170 or (isCompact and 220 or 290),
                overflow = "scroll",
                children = { bodyContent },
            },
            UI.Panel {
                width = "100%",
                flexDirection = "row",
                justifyContent = "space-between",
                alignItems = "center",
                marginTop = 4,
                children = {
                    CreateCompactButton({
                        text = "清空战绩",
                        variant = "danger",
                        isCompact = isCompact,
                        height = isCompact and 32 or 36,
                        paddingHorizontal = 16,
                        onClick = function()
                            context.showResetConfirmModal = true
                            context.requestRebuild()
                        end,
                    }),
                    CreateCompactButton({
                        text = "关闭",
                        variant = "primary",
                        isCompact = isCompact,
                        height = isCompact and 32 or 36,
                        paddingHorizontal = 26,
                        onClick = function()
                            context.showStatsModal = false
                            context.requestRebuild()
                        end,
                    }),
                }
            }
        }
    }

    return UI.Panel {
        position = "absolute",
        top = 0,
        left = 0,
        right = 0,
        bottom = 0,
        backgroundColor = { 4, 12, 10, 215 },
        justifyContent = "center",
        alignItems = "center",
        pointerEvents = "auto",
        children = {
            UI.SafeAreaView {
                width = "100%",
                height = "100%",
                edges = "all",
                nativeMenuInset = true,
                pointerEvents = "box-none",
                justifyContent = "center",
                alignItems = "center",
                children = {
                    dialogCard,
                }
            }
        }
    }
end

-- ============================================================================
-- 4. 单局结算弹窗（支持一键接着玩下一局或收起查看底牌）
-- ============================================================================

function Modals.buildRoundOverModal(context)
    local gs = context.gameState
    if gs.phase ~= GameState.Phase.ROUND_OVER or context.hideRoundOverModal then
        return nil
    end

    local vp = GetViewportMetrics()
    local isCompact = vp.isCompact

    local winner = gs.players[gs.winnerIdx]
    local isHumanWin = (gs.winnerIdx == 1)
    local nextRoundNum = (gs.totalRounds or 0) + 1

    -- 玩家积分与剩余手牌行
    local scoreRows = {}
    for idx, p in ipairs(gs.players) do
        local isWin = (idx == gs.winnerIdx)
        local deltaStr = (p.roundDeltaScore >= 0) and ("+" .. tostring(p.roundDeltaScore)) or tostring(p.roundDeltaScore)

        -- 拼接输家剩余手牌内容预览
        local remainText = "出完获胜 (下局坐庄)"
        if not isWin then
            local cardNames = {}
            for _, c in ipairs(p.hand) do
                table.insert(cardNames, c:getName())
            end
            local cardsPreview = (#cardNames > 0) and (" [" .. table.concat(cardNames, " ") .. "]") or ""
            local shutoutTag = (p.playCount == 0) and (gs.isSpring and " [春天x4]" or " [全关x2]") or ""
            local jokerTag = (p.jokerMultiplier and p.jokerMultiplier > 1) and string.format(" [留王x%d]", p.jokerMultiplier) or ""
            remainText = "剩 " .. tostring(p:getHandCount()) .. " 张" .. shutoutTag .. jokerTag .. cardsPreview
        end

        table.insert(scoreRows, UI.Panel {
            width = "100%",
            flexDirection = "row",
            justifyContent = "space-between",
            alignItems = "center",
            paddingHorizontal = isCompact and 8 or 12,
            paddingVertical = isCompact and 5 or 8,
            backgroundColor = isWin and { 16, 72, 46, 220 } or { 20, 32, 48, 210 },
            borderRadius = 8,
            borderWidth = 1,
            borderColor = isWin and { 218, 165, 32, 180 } or { 71, 85, 105, 120 },
            gap = 6,
            children = {
                UI.Label {
                    text = p.name .. (p.isDealer and " [庄]" or ""),
                    fontSize = isCompact and 12 or 14,
                    flexShrink = 0,
                    fontColor = isWin and { 254, 240, 138, 255 } or { 248, 250, 252, 255 },
                },
                UI.Label {
                    text = remainText,
                    fontSize = isCompact and 11 or 12,
                    flexShrink = 1,
                    fontColor = isWin and { 167, 243, 208, 255 } or { 203, 213, 225, 255 },
                },
                UI.Label {
                    text = deltaStr .. (isWin and "" or (" [x" .. tostring(p.finalMultiplier or gs.multiplier) .. "]")) .. " (总分:" .. tostring(p.score) .. ")",
                    fontSize = isCompact and 11 or 13,
                    flexShrink = 0,
                    fontColor = isWin and { 74, 222, 128, 255 } or { 248, 113, 113, 255 },
                },
            }
        })
    end

    -- 翻倍日志
    local logItems = {}
    if #gs.bombLogs == 0 then
        table.insert(logItems, UI.Label {
            text = "本局无炸弹、全关、春天与留王翻倍（基础倍数 x1）",
            fontSize = isCompact and 11 or 12,
            flexShrink = 1,
            fontColor = { 148, 163, 184, 255 },
        })
    else
        for _, logText in ipairs(gs.bombLogs) do
            table.insert(logItems, UI.Label {
                text = logText,
                fontSize = isCompact and 11 or 12,
                flexShrink = 1,
                fontColor = { 253, 224, 71, 255 },
            })
        end
    end

    local dialogCard = UI.Panel {
        width = "94%",
        maxWidth = 600,
        maxHeight = isShort and "94%" or "90%",
        padding = isCompact and 10 or 18,
        gap = isCompact and 6 or 10,
        backgroundColor = { 10, 22, 36, 252 },
        borderRadius = 18,
        borderWidth = 2,
        borderColor = isHumanWin and { 218, 165, 32, 245 } or { 100, 116, 139, 220 },
        alignItems = "center",
        children = {
            UI.Label {
                text = isHumanWin
                    and string.format("第 %d 局  ·  恭喜获胜", gs.roundNumber)
                    or string.format("第 %d 局结算  ·  %s 获胜", gs.roundNumber, winner.name),
                fontSize = isCompact and 17 or 22,
                flexShrink = 1,
                fontColor = isHumanWin and { 245, 208, 97, 255 } or { 248, 250, 252, 255 },
            },
            UI.Panel {
                paddingHorizontal = 14,
                paddingVertical = 3,
                backgroundColor = { 16, 48, 36, 215 },
                borderRadius = 8,
                borderWidth = 1,
                borderColor = { 218, 165, 32, 140 },
                children = {
                    UI.Label {
                        text = string.format("公共倍数: x%d   |   底分: %d分/张   |   战绩已自动存档",
                            gs.multiplier, gs.baseScore),
                        fontSize = isCompact and 11 or 12,
                        flexShrink = 1,
                        fontColor = { 234, 214, 152, 255 },
                    },
                }
            },
            UI.Panel {
                width = "100%",
                maxHeight = isShort and 160 or (isCompact and 220 or 280),
                overflow = "scroll",
                gap = 6,
                children = {
                    UI.Panel {
                        width = "100%",
                        padding = isCompact and 6 or 10,
                        backgroundColor = { 18, 30, 46, 185 },
                        borderRadius = 8,
                        gap = 3,
                        children = logItems,
                    },
                    UI.Panel {
                        width = "100%",
                        gap = isCompact and 4 or 6,
                        children = scoreRows,
                    },
                }
            },
            UI.Panel {
                width = "100%",
                flexDirection = "row",
                flexWrap = "wrap",
                gap = isCompact and 6 or 10,
                marginTop = 4,
                justifyContent = "center",
                alignItems = "center",
                children = {
                    CreateCompactButton({
                        text = "返回大厅",
                        variant = "secondary",
                        isCompact = isCompact,
                        flex = vp.isNarrow and 1 or nil,
                        minWidth = vp.isNarrow and 75 or nil,
                        height = isCompact and 34 or 38,
                        onClick = function()
                            context.hideRoundOverModal = false
                            gs.phase = GameState.Phase.MENU
                            SaveManager.save(gs)
                            context.requestRebuild()
                        end,
                    }),
                    CreateCompactButton({
                        text = "全服积分榜",
                        variant = "warning",
                        isCompact = isCompact,
                        flex = vp.isNarrow and 1 or nil,
                        minWidth = vp.isNarrow and 85 or nil,
                        height = isCompact and 34 or 38,
                        onClick = function()
                            context.showLeaderboardModal = true
                            context.requestRebuild()
                        end,
                    }),
                    CreateCompactButton({
                        text = "对局历史",
                        variant = "secondary",
                        isCompact = isCompact,
                        flex = vp.isNarrow and 1 or nil,
                        minWidth = vp.isNarrow and 75 or nil,
                        height = isCompact and 34 or 38,
                        onClick = function()
                            context.showStatsModal = true
                            context.statsModalTab = "history"
                            context.requestRebuild()
                        end,
                    }),
                    CreateCompactButton({
                        text = "查看牌桌",
                        variant = "info",
                        isCompact = isCompact,
                        flex = vp.isNarrow and 1 or nil,
                        minWidth = vp.isNarrow and 75 or nil,
                        height = isCompact and 34 or 38,
                        onClick = function()
                            context.hideRoundOverModal = true
                            context.requestRebuild()
                        end,
                    }),
                    CreateCompactButton({
                        text = string.format("继续下一局 (第%d局)", nextRoundNum),
                        variant = "primary",
                        isCompact = isCompact,
                        flex = vp.isNarrow and 1 or nil,
                        minWidth = vp.isNarrow and 120 or nil,
                        height = isCompact and 34 or 38,
                        fontWeight = "bold",
                        onClick = function()
                            context.startNextRound()
                        end,
                    }),
                }
            },
        }
    }

    return UI.Panel {
        position = "absolute",
        top = 0,
        left = 0,
        right = 0,
        bottom = 0,
        backgroundColor = { 4, 12, 10, 205 },
        justifyContent = "center",
        alignItems = "center",
        pointerEvents = "auto",
        children = {
            UI.SafeAreaView {
                width = "100%",
                height = "100%",
                edges = "all",
                nativeMenuInset = true,
                pointerEvents = "box-none",
                justifyContent = "center",
                alignItems = "center",
                children = {
                    dialogCard,
                }
            }
        }
    }
end

-- ============================================================================
-- 5. 全场选手积分排行榜专属弹窗
-- ============================================================================

Modals.buildLeaderboardModal = LeaderboardModal.build

-- ============================================================================
-- 6. 自定义游戏名称弹窗
-- ============================================================================

function Modals.buildChangeNameModal(context)
    if not context.showChangeNameModal then
        return nil
    end

    local vp = GetViewportMetrics()
    local isCompact = vp.isCompact
    local isShort = vp.isShort
    local gs = context.gameState
    local currentName = gs and gs.customPlayerName or "牌圣玩家"
    if context.tempInputName == nil then
        context.tempInputName = currentName
    end

    local function submitName()
        local rawName = context.tempInputName or ""
        if not gs or not gs.validatePlayerName then
            return
        end
        local ok, validOrErr, isSame = gs:validatePlayerName(rawName)
        if not ok then
            context.nameErrorMsg = validOrErr
            if context.showFeedback then
                context.showFeedback(validOrErr)
            end
            context.requestRebuild()
            return
        end

        if isSame then
            context.showChangeNameModal = false
            context.tempInputName = nil
            context.nameErrorMsg = nil
            if context.showFeedback then
                context.showFeedback("当前已是该名称，未作变更")
            end
            context.requestRebuild()
            return
        end

        local setOk, setMsg = gs:setCustomPlayerName(validOrErr)
        if not setOk then
            context.nameErrorMsg = setMsg or "修改失败，请重试！"
            context.requestRebuild()
            return
        end

        context.showChangeNameModal = false
        context.tempInputName = nil
        context.nameErrorMsg = nil
        if context.showFeedback then
            context.showFeedback(string.format("昵称已成功修改为【%s】！", validOrErr))
        end
        context.requestRebuild()
    end

    local quickNicknames = { "雀坛牌圣", "干瞪眼之王", "炸弹狂人", "截胡大师", "顺子天尊", "牌桌清道夫" }
    local quickChips = {}
    for _, nick in ipairs(quickNicknames) do
        table.insert(quickChips, CreateCompactButton({
            text = nick,
            variant = (context.tempInputName == nick) and "warning" or "secondary",
            isCompact = true,
            height = isCompact and 24 or 28,
            paddingHorizontal = isCompact and 8 or 10,
            fontSize = isCompact and 10 or 11,
            onClick = function()
                local candidate = nick
                if gs and gs.validatePlayerName then
                    local ok, _ = gs:validatePlayerName(candidate)
                    if not ok then
                        candidate = nick .. "_" .. tostring(math.random(11, 99))
                    end
                end
                context.tempInputName = candidate
                context.nameErrorMsg = nil
                context.requestRebuild()
            end,
        }))
    end

    local dialogChildren = {
        UI.Panel {
            alignItems = "center",
            gap = 2,
            children = {
                UI.Label {
                    text = "自定义游戏名称 (全服唯一)",
                    fontSize = isCompact and 16 or 18,
                    fontColor = { 245, 208, 97, 255 },
                },
                UI.Label {
                    text = "设置专属游戏昵称 · 全服不可重名 · 仅限2~10个字符",
                    fontSize = isCompact and 10 or 11,
                    fontColor = { 148, 163, 184, 230 },
                },
            }
        },

        -- 昵称输入框
        UI.Panel {
            width = "100%",
            paddingHorizontal = 12,
            paddingVertical = 8,
            backgroundColor = { 18, 34, 54, 240 },
            borderRadius = 8,
            borderWidth = 1.2,
            borderColor = (context.nameErrorMsg and context.nameErrorMsg ~= "") and { 239, 68, 68, 240 } or { 56, 189, 248, 180 },
            children = {
                UI.TextField {
                    value = context.tempInputName or "",
                    placeholder = "请输入2~10位游戏昵称(不可重名)",
                    maxLength = 10,
                    fontSize = isCompact and 13 or 14,
                    onChange = function(self, val)
                        context.tempInputName = val
                        context.nameErrorMsg = nil
                    end,
                    onSubmit = function(self, val)
                        context.tempInputName = val
                        submitName()
                    end,
                }
            }
        },
    }

    -- 错误排重提示面板（不可重名即时反馈）
    if context.nameErrorMsg and context.nameErrorMsg ~= "" then
        table.insert(dialogChildren, UI.Panel {
            width = "100%",
            paddingHorizontal = 10,
            paddingVertical = 4,
            backgroundColor = { 136, 24, 36, 240 },
            borderRadius = 6,
            borderWidth = 1,
            borderColor = { 248, 113, 113, 230 },
            alignItems = "center",
            children = {
                UI.Label {
                    text = context.nameErrorMsg,
                    fontSize = isCompact and 11 or 12,
                    fontColor = { 254, 202, 202, 255 },
                }
            }
        })
    end

    -- 快捷推荐昵称候选
    table.insert(dialogChildren, UI.Panel {
        width = "100%",
        gap = 4,
        children = {
            UI.Label {
                text = "快速选择推荐昵称：",
                fontSize = isCompact and 10 or 11,
                fontColor = { 203, 213, 225, 220 },
            },
            UI.Panel {
                width = "100%",
                flexDirection = "row",
                flexWrap = "wrap",
                gap = 6,
                children = quickChips,
            }
        }
    })

    -- 操作按钮行
    table.insert(dialogChildren, UI.Panel {
        flexDirection = "row",
        gap = 12,
        marginTop = 6,
        children = {
            CreateCompactButton({
                text = "确认修改",
                variant = "warning",
                isCompact = isCompact,
                height = isCompact and 34 or 38,
                paddingHorizontal = 22,
                onClick = submitName,
            }),
            CreateCompactButton({
                text = "取消",
                variant = "secondary",
                isCompact = isCompact,
                height = isCompact and 34 or 38,
                paddingHorizontal = 20,
                onClick = function()
                    context.showChangeNameModal = false
                    context.tempInputName = nil
                    context.nameErrorMsg = nil
                    context.requestRebuild()
                end,
            }),
        }
    })

    local dialogCard = UI.Panel {
        width = "90%",
        maxWidth = 460,
        maxHeight = isShort and "94%" or "90%",
        overflow = "scroll",
        padding = isCompact and 12 or 20,
        gap = isCompact and 8 or 14,
        backgroundColor = { 12, 26, 42, 252 },
        borderRadius = 16,
        borderWidth = 1.8,
        borderColor = { 218, 165, 32, 230 },
        alignItems = "center",
        children = dialogChildren,
    }

    return UI.Panel {
        position = "absolute",
        top = 0,
        left = 0,
        right = 0,
        bottom = 0,
        backgroundColor = { 4, 12, 10, 230 },
        justifyContent = "center",
        alignItems = "center",
        pointerEvents = "auto",
        children = {
            UI.SafeAreaView {
                width = "100%",
                height = "100%",
                edges = "all",
                nativeMenuInset = true,
                pointerEvents = "box-none",
                justifyContent = "center",
                alignItems = "center",
                children = {
                    dialogCard,
                }
            }
        }
    }
end

function Modals.buildSeriesOverModal(context)
    return nil
end

return Modals
