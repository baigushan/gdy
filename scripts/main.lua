-- ============================================================================
-- 干瞪眼 (Stare-and-Wait Poker) - 主入口与 UI 交互系统
-- ============================================================================

local UI = require("urhox-libs/UI")
local Card = require("core/Card")
local CardPattern = require("core/CardPattern")
local GameState = require("core/GameState")
local CardView = require("ui/CardView")

-- 全局状态变量
local gameState_ = nil
local uiRoot_ = nil
local uiDirty_ = true
local aiTimer_ = 0
local AI_THINK_DELAY = 0.70 -- AI 思考间隔秒数

local feedbackMsg_ = ""
local feedbackTimer_ = 0
local showRulesModal_ = false

-- ============================================================================
-- 生命周期函数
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

    gameState_ = GameState.new()
    RebuildUI()

    SubscribeToEvent("Update", "HandleUpdate")
    SubscribeToEvent("KeyDown", "HandleKeyDown")
end

function Stop()
    UI.Shutdown()
end

-- ============================================================================
-- 辅助与提示函数
-- ============================================================================

local function ShowFeedback(msg)
    feedbackMsg_ = msg or ""
    feedbackTimer_ = 2.8
    uiDirty_ = true
end

local function RequestRebuild()
    uiDirty_ = true
end

-- 计算壓牌所需的目标提示文字
local function GetBeatRequirementHint(targetPattern)
    if not targetPattern or targetPattern.type == CardPattern.Type.INVALID then
        return "自由出牌：请出任意合法牌型"
    end

    if targetPattern.type == CardPattern.Type.ROCKET then
        return "王炸无敌！"
    end

    if targetPattern.isBomb then
        return "需更大的同级炸弹或更高星级炸弹压牌"
    end

    local nextRank = targetPattern.mainRank + 1
    if targetPattern.type == CardPattern.Type.SINGLE then
        if nextRank <= 15 then
            return string.format("需【单张%s】或【炸弹】压牌", Card.RankNames[nextRank])
        else
            return "单张2已是最大，仅【炸弹】可压"
        end
    elseif targetPattern.type == CardPattern.Type.PAIR then
        if nextRank <= 15 then
            return string.format("需【对%s】或【炸弹】压牌", Card.RankNames[nextRank])
        else
            return "对2已是最大，仅【炸弹】可压"
        end
    elseif targetPattern.type == CardPattern.Type.STRAIGHT then
        local nextEnd = targetPattern.maxRank + 1
        if nextEnd <= 14 then
            return string.format("需【顺子 %s~%s】(%d张) 或【炸弹】压牌",
                Card.RankNames[nextRank], Card.RankNames[nextEnd], targetPattern.count)
        else
            return "顺子已到A封顶，仅【炸弹】可压"
        end
    elseif targetPattern.type == CardPattern.Type.CONSECUTIVE_PAIRS then
        local nextEnd = targetPattern.maxRank + 1
        if nextEnd <= 14 then
            return string.format("需【连对 %s%s~%s%s】或【炸弹】压牌",
                Card.RankNames[nextRank], Card.RankNames[nextRank],
                Card.RankNames[nextEnd], Card.RankNames[nextEnd])
        else
            return "连对已到AA封顶，仅【炸弹】可压"
        end
    end

    return "请出大1点的同牌型或炸弹"
end

-- ============================================================================
-- 界面构建：规则弹窗
-- ============================================================================

local function BuildRulesModal()
    if not showRulesModal_ then
        return nil
    end

    local rulesList = {
        "1. 【人数与发牌】支持 2~4 人，一副牌 54 张；开局庄家发 6 张，闲家各发 5 张。",
        "2. 【严格大1点】压牌要求牌型相同、张数相同，且点数正好比上家大 1 点（如单张 6 只能压单张 5，2 最大可压 A）。",
        "3. 【基础牌型】单牌、对子、顺子（最少 3 张连续，2 不进顺子）、连对（最少 2 连对，2 不进连对）。",
        "4. 【万能大小王】大小王为百搭万能牌，不可单独打出，需配合普通牌组成对子、顺子、连对或炸弹。",
        "5. 【炸弹体系】王炸（双王）> 四炸（4张同点）> 三炸（3张同点）。炸弹可压任何普通牌；同级炸弹只需点数更大即可。",
        "6. 【摸牌与补牌】一圈无人接牌时，最后出牌者摸 1 张牌并自由出任意牌型；牌堆摸完默认自动补入一副新牌。",
        "7. 【倍数与春天】三炸翻 2 倍，四炸翻 4 倍，王炸翻 4 倍；一家出完牌而其余家未出一张牌则触发【春天】额外翻 2 倍！",
    }

    local ruleLabels = {}
    for _, line in ipairs(rulesList) do
        table.insert(ruleLabels, UI.Label {
            text = line,
            fontSize = 13,
            fontColor = { 226, 232, 240, 255 },
        })
    end

    return UI.Panel {
        position = "absolute",
        top = 0,
        left = 0,
        right = 0,
        bottom = 0,
        backgroundColor = { 0, 0, 0, 185 },
        justifyContent = "center",
        alignItems = "center",
        pointerEvents = "auto",
        children = {
            UI.Panel {
                width = "88%",
                maxWidth = 640,
                padding = 24,
                gap = 12,
                backgroundColor = { 15, 23, 42, 250 },
                borderRadius = 16,
                borderWidth = 1.5,
                borderColor = { 234, 179, 8, 200 },
                children = {
                    UI.Label {
                        text = "干瞪眼 (Stare-and-Wait Poker) 规则说明",
                        fontSize = 20,
                        fontColor = { 250, 204, 21, 255 },
                    },
                    UI.Panel {
                        gap = 8,
                        marginVertical = 6,
                        children = ruleLabels,
                    },
                    UI.Button {
                        text = "我知道了",
                        variant = "primary",
                        alignSelf = "center",
                        onClick = function()
                            showRulesModal_ = false
                            RequestRebuild()
                        end,
                    },
                }
            }
        }
    }
end

-- ============================================================================
-- 界面构建：开局人数选择菜单
-- ============================================================================

local function BuildMenuView()
    local function createCountOption(count, title, subtitle)
        local isSelected = (gameState_.playerCount == count)
        return UI.Panel {
            width = 150,
            flexShrink = 1,
            padding = 14,
            gap = 6,
            backgroundColor = isSelected and { 22, 101, 52, 240 } or { 30, 41, 59, 220 },
            borderRadius = 12,
            borderWidth = isSelected and 2.5 or 1,
            borderColor = isSelected and { 250, 204, 21, 255 } or { 100, 116, 139, 160 },
            alignItems = "center",
            onClick = function()
                gameState_.playerCount = count
                RequestRebuild()
            end,
            children = {
                UI.Label {
                    text = title,
                    fontSize = 18,
                    fontColor = isSelected and { 250, 204, 21, 255 } or { 248, 250, 252, 255 },
                },
                UI.Label {
                    text = subtitle,
                    fontSize = 12,
                    fontColor = { 203, 213, 225, 220 },
                },
            }
        }
    end

    return UI.Panel {
        width = "100%",
        height = "100%",
        pointerEvents = "box-none",
        backgroundColor = { 13, 46, 36, 255 },
        justifyContent = "center",
        alignItems = "center",
        padding = 20,
        children = {
            UI.Panel {
                width = "92%",
                maxWidth = 620,
                padding = 28,
                gap = 18,
                backgroundColor = { 15, 23, 42, 235 },
                borderRadius = 20,
                borderWidth = 1.5,
                borderColor = { 234, 179, 8, 180 },
                alignItems = "center",
                children = {
                    UI.Label {
                        text = "干 瞪 眼",
                        fontSize = 34,
                        fontColor = { 250, 204, 21, 255 },
                    },
                    UI.Label {
                        text = "Stare-and-Wait Poker · 经典欢快扑克对战",
                        fontSize = 14,
                        fontColor = { 148, 163, 184, 255 },
                    },
                    UI.Panel {
                        width = "100%",
                        padding = 12,
                        backgroundColor = { 30, 41, 59, 180 },
                        borderRadius = 10,
                        gap = 4,
                        children = {
                            UI.Label {
                                text = "核心规则：庄家6张闲家5张 | 压牌点数正好大1点 | 大小王万能百搭",
                                fontSize = 13,
                                fontColor = { 226, 232, 240, 255 },
                            },
                            UI.Label {
                                text = "特色机制：顺子3张起、连对2连起 | 牌堆摸空自动补牌 | 三炸x2 四炸x4 王炸x4 春天x2",
                                fontSize = 12,
                                fontColor = { 148, 163, 184, 255 },
                            },
                        }
                    },
                    UI.Label {
                        text = "请选择本局游戏人数：",
                        fontSize = 15,
                        fontColor = { 241, 245, 249, 255 },
                    },
                    UI.Panel {
                        flexDirection = "row",
                        gap = 14,
                        justifyContent = "center",
                        flexWrap = "wrap",
                        children = {
                            createCountOption(2, "2 人对决", "1 玩家 + 1 电脑"),
                            createCountOption(3, "3 人经典", "1 玩家 + 2 电脑"),
                            createCountOption(4, "4 人满桌", "1 玩家 + 3 电脑"),
                        }
                    },
                    UI.Panel {
                        flexDirection = "row",
                        gap = 16,
                        marginTop = 6,
                        children = {
                            UI.Button {
                                text = "查看详细规则",
                                variant = "secondary",
                                onClick = function()
                                    showRulesModal_ = true
                                    RequestRebuild()
                                end,
                            },
                            UI.Button {
                                text = "立即开局 (" .. tostring(gameState_.playerCount) .. "人)",
                                variant = "primary",
                                onClick = function()
                                    gameState_:setupPlayers(gameState_.playerCount)
                                    gameState_:startNewRound()
                                    feedbackMsg_ = ""
                                    aiTimer_ = 0
                                    RequestRebuild()
                                end,
                            },
                        }
                    },
                }
            },
            BuildRulesModal(),
        }
    }
end

-- ============================================================================
-- 界面构建：结算弹窗
-- ============================================================================

local function BuildRoundOverModal()
    if gameState_.phase ~= GameState.Phase.ROUND_OVER then
        return nil
    end

    local winner = gameState_.players[gameState_.winnerIdx]
    local isHumanWin = (gameState_.winnerIdx == 1)

    -- 玩家积分行
    local scoreRows = {}
    for idx, p in ipairs(gameState_.players) do
        local isWin = (idx == gameState_.winnerIdx)
        local deltaStr = (p.roundDeltaScore >= 0) and ("+" .. tostring(p.roundDeltaScore)) or tostring(p.roundDeltaScore)
        table.insert(scoreRows, UI.Panel {
            width = "100%",
            flexDirection = "row",
            justifyContent = "space-between",
            alignItems = "center",
            paddingHorizontal = 12,
            paddingVertical = 8,
            backgroundColor = isWin and { 22, 101, 52, 180 } or { 30, 41, 59, 180 },
            borderRadius = 8,
            children = {
                UI.Label {
                    text = p.name .. (p.isDealer and " [庄]" or ""),
                    fontSize = 14,
                    fontColor = { 248, 250, 252, 255 },
                },
                UI.Label {
                    text = isWin and "出完获胜!" or ("剩余 " .. tostring(p:getHandCount()) .. " 张"),
                    fontSize = 13,
                    fontColor = isWin and { 250, 204, 21, 255 } or { 203, 213, 225, 255 },
                },
                UI.Label {
                    text = deltaStr .. " (总分:" .. tostring(p.score) .. ")",
                    fontSize = 14,
                    fontColor = isWin and { 74, 222, 128, 255 } or { 248, 113, 113, 255 },
                },
            }
        })
    end

    -- 翻倍日志
    local logItems = {}
    if #gameState_.bombLogs == 0 then
        table.insert(logItems, UI.Label {
            text = "本局无炸弹与春天翻倍（基础倍数 x1）",
            fontSize = 12,
            fontColor = { 148, 163, 184, 255 },
        })
    else
        for _, logText in ipairs(gameState_.bombLogs) do
            table.insert(logItems, UI.Label {
                text = "• " .. logText,
                fontSize = 12,
                fontColor = { 253, 224, 71, 255 },
            })
        end
    end

    return UI.Panel {
        position = "absolute",
        top = 0,
        left = 0,
        right = 0,
        bottom = 0,
        backgroundColor = { 0, 0, 0, 190 },
        justifyContent = "center",
        alignItems = "center",
        pointerEvents = "auto",
        children = {
            UI.Panel {
                width = "90%",
                maxWidth = 540,
                padding = 24,
                gap = 12,
                backgroundColor = { 15, 23, 42, 250 },
                borderRadius = 18,
                borderWidth = 2,
                borderColor = isHumanWin and { 250, 204, 21, 255 } or { 100, 116, 139, 220 },
                alignItems = "center",
                children = {
                    UI.Label {
                        text = isHumanWin and "🎉 恭喜获胜！" or ("本局结束 - " .. winner.name .. " 获胜"),
                        fontSize = 24,
                        fontColor = isHumanWin and { 250, 204, 21, 255 } or { 248, 250, 252, 255 },
                    },
                    UI.Label {
                        text = string.format("最终总倍数: x%d   |   底分: %d分/张", gameState_.multiplier, gameState_.baseScore),
                        fontSize = 15,
                        fontColor = { 56, 189, 248, 255 },
                    },
                    UI.Panel {
                        width = "100%",
                        padding = 10,
                        backgroundColor = { 30, 41, 59, 140 },
                        borderRadius = 8,
                        gap = 4,
                        children = logItems,
                    },
                    UI.Panel {
                        width = "100%",
                        gap = 6,
                        children = scoreRows,
                    },
                    UI.Panel {
                        flexDirection = "row",
                        gap = 14,
                        marginTop = 8,
                        children = {
                            UI.Button {
                                text = "更换人数",
                                variant = "secondary",
                                onClick = function()
                                    gameState_.phase = GameState.Phase.MENU
                                    RequestRebuild()
                                end,
                            },
                            UI.Button {
                                text = "再来一局",
                                variant = "primary",
                                onClick = function()
                                    gameState_:startNewRound()
                                    feedbackMsg_ = ""
                                    aiTimer_ = 0
                                    RequestRebuild()
                                end,
                            },
                        }
                    },
                }
            }
        }
    }
end

-- ============================================================================
-- 界面构建：牌桌主界面
-- ============================================================================

local function BuildTableView()
    local human = gameState_:getHumanPlayer()
    local isHumanTurn = (gameState_.phase == GameState.Phase.PLAYING and gameState_.currentTurnIdx == 1)
    local targetPattern = gameState_.tablePlay and gameState_.tablePlay.pattern or nil

    -- 1. 顶部信息栏
    local deckText = "牌堆余牌: " .. tostring(gameState_.deck:count()) .. "张"
    if gameState_.replenishCount > 0 then
        deckText = deckText .. " (已补牌" .. tostring(gameState_.replenishCount) .. "次)"
    end

    local topBar = UI.Panel {
        width = "100%",
        paddingHorizontal = 16,
        paddingVertical = 10,
        backgroundColor = { 10, 32, 24, 230 },
        flexDirection = "row",
        justifyContent = "space-between",
        alignItems = "center",
        children = {
            UI.Panel {
                flexDirection = "row",
                alignItems = "center",
                gap = 14,
                children = {
                    UI.Label {
                        text = "干瞪眼 (" .. tostring(gameState_.playerCount) .. "人局)",
                        fontSize = 16,
                        fontColor = { 250, 204, 21, 255 },
                    },
                    UI.Panel {
                        paddingHorizontal = 10,
                        paddingVertical = 4,
                        backgroundColor = { 30, 41, 59, 220 },
                        borderRadius = 6,
                        children = {
                            UI.Label {
                                text = deckText,
                                fontSize = 13,
                                fontColor = { 125, 211, 252, 255 },
                            }
                        }
                    },
                    UI.Panel {
                        paddingHorizontal = 10,
                        paddingVertical = 4,
                        backgroundColor = (gameState_.multiplier > 1) and { 185, 28, 28, 230 } or { 30, 41, 59, 220 },
                        borderRadius = 6,
                        children = {
                            UI.Label {
                                text = "当前倍数: x" .. tostring(gameState_.multiplier),
                                fontSize = 13,
                                fontColor = { 254, 240, 138, 255 },
                            }
                        }
                    },
                }
            },
            UI.Panel {
                flexDirection = "row",
                gap = 10,
                children = {
                    UI.Button {
                        text = "规则",
                        variant = "secondary",
                        onClick = function()
                            showRulesModal_ = true
                            RequestRebuild()
                        end,
                    },
                    UI.Button {
                        text = "换人数/重开",
                        variant = "secondary",
                        onClick = function()
                            gameState_.phase = GameState.Phase.MENU
                            RequestRebuild()
                        end,
                    },
                }
            }
        }
    }

    -- 2. AI 对手席位行
    local opponentWidgets = {}
    for idx = 2, gameState_.playerCount do
        local aiPlayer = gameState_.players[idx]
        local isAiTurn = (gameState_.phase == GameState.Phase.PLAYING and gameState_.currentTurnIdx == idx)
        table.insert(opponentWidgets, CardView.createOpponentWidget(aiPlayer, isAiTurn))
    end

    local opponentsRow = UI.Panel {
        width = "100%",
        paddingHorizontal = 16,
        paddingVertical = 8,
        flexDirection = "row",
        justifyContent = "space-around",
        alignItems = "center",
        children = opponentWidgets,
    }

    -- 3. 桌面中央出牌与状态区
    local tableCardWidgets = {}
    if gameState_.tablePlay and gameState_.tablePlay.cards then
        for _, c in ipairs(gameState_.tablePlay.cards) do
            table.insert(tableCardWidgets, CardView.createCardWidget(c, { isSmall = false, isSelected = false }))
        end
    end

    local centerPlayPanel
    if gameState_.tablePlay then
        centerPlayPanel = UI.Panel {
            alignItems = "center",
            gap = 8,
            padding = 14,
            backgroundColor = { 15, 58, 43, 210 },
            borderRadius = 14,
            borderWidth = 1,
            borderColor = { 52, 211, 153, 120 },
            children = {
                UI.Label {
                    text = gameState_.tablePlay.playerName .. " 打出：【" .. gameState_.tablePlay.pattern.description .. "】",
                    fontSize = 15,
                    fontColor = { 254, 240, 138, 255 },
                },
                UI.Panel {
                    flexDirection = "row",
                    gap = 6,
                    justifyContent = "center",
                    alignItems = "center",
                    children = tableCardWidgets,
                },
                UI.Label {
                    text = GetBeatRequirementHint(targetPattern),
                    fontSize = 13,
                    fontColor = { 167, 243, 208, 255 },
                },
            }
        }
    else
        centerPlayPanel = UI.Panel {
            alignItems = "center",
            justifyContent = "center",
            padding = 20,
            backgroundColor = { 15, 58, 43, 150 },
            borderRadius = 14,
            borderWidth = 1,
            borderColor = { 255, 255, 255, 40 },
            children = {
                UI.Label {
                    text = "桌面暂无待压牌 — 当前行动者可自由出任意牌型",
                    fontSize = 15,
                    fontColor = { 203, 213, 225, 230 },
                },
            }
        }
    end

    local centerArea = UI.Panel {
        width = "100%",
        flexGrow = 1,
        justifyContent = "center",
        alignItems = "center",
        gap = 8,
        paddingHorizontal = 16,
        children = {
            -- 实时播报横幅
            UI.Panel {
                paddingHorizontal = 16,
                paddingVertical = 6,
                backgroundColor = { 15, 23, 42, 210 },
                borderRadius = 20,
                children = {
                    UI.Label {
                        text = gameState_.statusMessage,
                        fontSize = 14,
                        fontColor = { 248, 250, 252, 255 },
                    }
                }
            },
            centerPlayPanel,
            -- 错误/提示反馈条
            (feedbackMsg_ ~= "") and UI.Panel {
                paddingHorizontal = 14,
                paddingVertical = 5,
                backgroundColor = { 185, 28, 28, 235 },
                borderRadius = 8,
                children = {
                    UI.Label {
                        text = feedbackMsg_,
                        fontSize = 13,
                        fontColor = { 255, 255, 255, 255 },
                    }
                }
            } or nil,
        }
    }

    -- 4. 底部真人玩家操作栏与手牌区
    local selectedCards = human:getSelectedCards()
    local selectionPreviewText = "点击下方手牌选牌"
    local selectionPreviewColor = { 148, 163, 184, 255 }

    if #selectedCards > 0 then
        local canBeat, pat, reason = CardPattern.canBeat(selectedCards, targetPattern)
        if pat.type == CardPattern.Type.INVALID then
            selectionPreviewText = "已选 " .. tostring(#selectedCards) .. " 张：" .. (pat.description or "无效组合")
            selectionPreviewColor = { 248, 113, 113, 255 }
        elseif canBeat then
            selectionPreviewText = "已选：【" .. pat.description .. "】 (可出牌!)"
            selectionPreviewColor = { 74, 222, 128, 255 }
        else
            selectionPreviewText = "已选：【" .. pat.description .. "】 — " .. (reason or "无法压过")
            selectionPreviewColor = { 251, 191, 36, 255 }
        end
    end

    -- 操作按钮行
    local actionBar
    if isHumanTurn then
        local canPass = not gameState_:isFreeLead()
        actionBar = UI.Panel {
            flexDirection = "row",
            gap = 12,
            justifyContent = "center",
            alignItems = "center",
            children = {
                canPass and UI.Button {
                    text = "不出 (过)",
                    variant = "secondary",
                    onClick = function()
                        local ok, msg = gameState_:passTurn(1)
                        if not ok then
                            ShowFeedback(msg)
                        else
                            feedbackMsg_ = ""
                            aiTimer_ = 0
                            RequestRebuild()
                        end
                    end,
                } or nil,
                UI.Button {
                    text = "重选",
                    variant = "secondary",
                    onClick = function()
                        human:clearSelection()
                        feedbackMsg_ = ""
                        RequestRebuild()
                    end,
                },
                UI.Button {
                    text = "提示",
                    variant = "secondary",
                    onClick = function()
                        local ok, msg = gameState_:triggerHint()
                        if not ok then
                            ShowFeedback(msg)
                        else
                            feedbackMsg_ = ""
                            RequestRebuild()
                        end
                    end,
                },
                UI.Button {
                    text = "出牌",
                    variant = "primary",
                    onClick = function()
                        local sel = human:getSelectedCards()
                        local ok, msg = gameState_:playCards(1, sel)
                        if not ok then
                            ShowFeedback(msg)
                        else
                            feedbackMsg_ = ""
                            aiTimer_ = 0
                            RequestRebuild()
                        end
                    end,
                },
            }
        }
    else
        local turnPlayer = gameState_:getCurrentPlayer()
        actionBar = UI.Panel {
            paddingHorizontal = 16,
            paddingVertical = 6,
            backgroundColor = { 15, 23, 42, 180 },
            borderRadius = 8,
            children = {
                UI.Label {
                    text = turnPlayer and ("等待 " .. turnPlayer.name .. " 思考出牌...") or "本局已结束",
                    fontSize = 14,
                    fontColor = { 250, 204, 21, 255 },
                }
            }
        }
    end

    -- 构建真人手牌列表
    local handCardWidgets = {}
    for _, card in ipairs(human.hand) do
        local isSel = human.selectedMap[card.id] or false
        local cid = card.id
        table.insert(handCardWidgets, CardView.createCardWidget(card, {
            isSelected = isSel,
            isSmall = false,
            onClick = function()
                human:toggleSelectCard(cid)
                RequestRebuild()
            end,
        }))
    end

    local bottomArea = UI.Panel {
        width = "100%",
        paddingHorizontal = 16,
        paddingVertical = 10,
        backgroundColor = { 10, 32, 24, 235 },
        alignItems = "center",
        gap = 8,
        children = {
            -- 顶部操作与预览行
            UI.Panel {
                width = "100%",
                flexDirection = "row",
                justifyContent = "space-between",
                alignItems = "center",
                flexWrap = "wrap",
                gap = 8,
                children = {
                    -- 玩家状态信息
                    UI.Panel {
                        flexDirection = "row",
                        alignItems = "center",
                        gap = 10,
                        children = {
                            UI.Label {
                                text = human.name .. (human.isDealer and " [庄]" or ""),
                                fontSize = 15,
                                fontColor = isHumanTurn and { 250, 204, 21, 255 } or { 248, 250, 252, 255 },
                            },
                            UI.Label {
                                text = "积分: " .. tostring(human.score) .. "  |  手牌: " .. tostring(human:getHandCount()) .. "张",
                                fontSize = 13,
                                fontColor = { 148, 163, 184, 255 },
                            },
                        }
                    },
                    -- 操作按钮栏
                    actionBar,
                    -- 选中牌型预览
                    UI.Label {
                        text = selectionPreviewText,
                        fontSize = 13,
                        fontColor = selectionPreviewColor,
                    },
                }
            },
            -- 手牌展示容器
            UI.Panel {
                width = "100%",
                minHeight = 116,
                flexDirection = "row",
                justifyContent = "center",
                alignItems = "center",
                flexWrap = "wrap",
                gap = 6,
                children = handCardWidgets,
            },
        }
    }

    return UI.Panel {
        width = "100%",
        height = "100%",
        pointerEvents = "box-none",
        backgroundColor = { 17, 68, 50, 255 }, -- 经典墨绿牌桌绒布色
        justifyContent = "space-between",
        alignItems = "center",
        children = {
            topBar,
            opponentsRow,
            centerArea,
            bottomArea,
            BuildRoundOverModal(),
            BuildRulesModal(),
        }
    }
end

-- ============================================================================
-- 统一 UI 重建与主循环更新
-- ============================================================================

function RebuildUI()
    uiDirty_ = false
    if gameState_.phase == GameState.Phase.MENU then
        uiRoot_ = BuildMenuView()
    else
        uiRoot_ = BuildTableView()
    end
    UI.SetRoot(uiRoot_, true)
end

function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()

    -- 1. 顶部错误反馈倒计时自动消失
    if feedbackTimer_ > 0 then
        feedbackTimer_ = feedbackTimer_ - dt
        if feedbackTimer_ <= 0 then
            feedbackMsg_ = ""
            uiDirty_ = true
        end
    end

    -- 2. AI 回合自动延迟执行
    if gameState_ and gameState_.phase == GameState.Phase.PLAYING then
        local current = gameState_:getCurrentPlayer()
        if current and current.isAI then
            aiTimer_ = aiTimer_ + dt
            if aiTimer_ >= AI_THINK_DELAY then
                aiTimer_ = 0
                gameState_:executeAITurn()
                uiDirty_ = true
            end
        end
    end

    -- 3. 响应延迟重建 UI
    if uiDirty_ then
        RebuildUI()
    end
end

function HandleKeyDown(eventType, eventData)
    local key = eventData["Key"]:GetInt()
    -- 支持快捷键：空格出牌，H 提示，P 不出
    if gameState_ and gameState_.phase == GameState.Phase.PLAYING and gameState_.currentTurnIdx == 1 then
        if key == KEY_SPACE then
            local human = gameState_:getHumanPlayer()
            local ok, msg = gameState_:playCards(1, human:getSelectedCards())
            if not ok then
                ShowFeedback(msg)
            else
                feedbackMsg_ = ""
                aiTimer_ = 0
                RequestRebuild()
            end
        elseif key == KEY_H then
            local ok, msg = gameState_:triggerHint()
            if not ok then ShowFeedback(msg) else RequestRebuild() end
        elseif key == KEY_P then
            local ok, msg = gameState_:passTurn(1)
            if not ok then ShowFeedback(msg) else RequestRebuild() end
        end
    end
end
