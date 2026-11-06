-- ============================================================================
-- 干瞪眼 (Stare-and-Wait Poker) - 主入口、存档管理与多局连玩 UI 系统
-- ============================================================================

local UI = require("urhox-libs/UI")
local Card = require("core/Card")
local CardPattern = require("core/CardPattern")
local GameState = require("core/GameState")
local SaveManager = require("core/SaveManager")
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
local hideRoundOverModal_ = false -- 允许在结算阶段收起弹窗查看桌面底牌
local lastViewportW_ = 0
local lastViewportH_ = 0

-- 获取当前屏幕逻辑尺寸与移动端紧凑模式判定
local function GetViewportMetrics()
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

    local isNarrow = (w < 700)
    local isShort = (h < 500)
    local isCompact = isNarrow or isShort
    return {
        width = w,
        height = h,
        isNarrow = isNarrow,
        isShort = isShort,
        isCompact = isCompact,
    }
end

-- 创建紧凑型操作按钮（移动端与桌面端自适应尺寸，高度恒定不撑破布局）
local function CreateCompactButton(opts)
    local isPrimary = (opts.variant == "primary")
    local isCompact = opts.isCompact or false
    local bgColor = isPrimary and { 234, 179, 8, 245 } or { 30, 41, 59, 235 }
    local borderColor = isPrimary and { 254, 240, 138, 255 } or { 100, 116, 139, 200 }
    local textColor = isPrimary and { 15, 23, 42, 255 } or { 241, 245, 249, 255 }

    return UI.Panel {
        id = opts.id,
        height = opts.height or (isCompact and 30 or 34),
        paddingHorizontal = opts.paddingHorizontal or (isCompact and 12 or 16),
        backgroundColor = bgColor,
        borderRadius = isCompact and 6 or 8,
        borderWidth = isPrimary and 1.5 or 1,
        borderColor = borderColor,
        justifyContent = "center",
        alignItems = "center",
        flexShrink = 1,
        onClick = opts.onClick,
        children = {
            UI.Label {
                text = opts.text or "",
                fontSize = opts.fontSize or (isCompact and 12 or 14),
                flexShrink = 1,
                fontColor = textColor,
            }
        }
    }
end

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

    -- 1. 同步读取本地存档
    local localSave = SaveManager.loadLocal()
    if localSave then
        gameState_:applySaveData(localSave)
    end

    -- 2. 异步拉取云端存档（若云端存档更新且当前在菜单页则自动同步）
    SaveManager.loadCloudAsync(function(cloudSave)
        if gameState_ and gameState_.phase == GameState.Phase.MENU then
            if gameState_:applySaveData(cloudSave) then
                uiDirty_ = true
            end
        end
    end)

    RebuildUI()

    SubscribeToEvent("Update", "HandleUpdate")
    SubscribeToEvent("KeyDown", "HandleKeyDown")
end

function Stop()
    if gameState_ then
        SaveManager.save(gameState_)
    end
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

local function StartNextRoundNow()
    hideRoundOverModal_ = false
    feedbackMsg_ = ""
    aiTimer_ = 0
    gameState_:startNewRound()
    RequestRebuild()
end

-- 计算压牌所需的目标提示文字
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
        if nextRank < 15 then
            return string.format("需【单张%s】、【单张2】或【炸弹】压牌", Card.RankNames[nextRank])
        elseif nextRank == 15 then
            return "需【单张2】或【炸弹】压牌"
        else
            return "单张2已是最大，仅【炸弹】可压"
        end
    elseif targetPattern.type == CardPattern.Type.PAIR then
        if nextRank < 15 then
            return string.format("需【对%s】、【对2】或【炸弹】压牌", Card.RankNames[nextRank])
        elseif nextRank == 15 then
            return "需【对2】或【炸弹】压牌"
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
        "2. 【严格大1点与2通压】普通牌压牌需牌型相同且点数正好大 1 点；特殊的 2 可通压同类牌（单张 2 可压任意单牌，对 2 可压任意对子）。",
        "3. 【基础牌型】单牌、对子、顺子（最少 3 张连续，2 不进顺子）、连对（最少 2 连对，2 不进连对）。",
        "4. 【万能大小王】大小王为百搭万能牌，不可单独打出，需配合普通牌组成对子、顺子、连对或炸弹。",
        "5. 【炸弹体系】王炸（双王）> 四炸（4张同点）> 三炸（3张同点）。炸弹可压任何普通牌；同级炸弹只需点数更大即可。",
        "6. 【自动摸牌与补牌】一圈无人接牌回到出牌人时，系统自动摸 1 张牌补充手牌，随后由该玩家自由出牌；牌堆摸完默认自动补入一副新牌。",
        "7. 【倍数与春天】三炸翻 2 倍，四炸翻 4 倍，王炸翻 4 倍；一家出完牌而其余家未出一张牌则触发【春天】额外翻 2 倍！",
        "8. 【存档与连玩】每局结束或出牌过程均自动保存进度与积分；单局结束后由赢家下一局坐庄，可无限局接着玩。",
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
-- 界面构建：开局人数选择与存档继续菜单
-- ============================================================================

local function BuildMenuView()
    local function createCountOption(count, title, subtitle)
        local isSelected = (gameState_.playerCount == count)
        return UI.Panel {
            width = 150,
            flexShrink = 1,
            padding = 12,
            gap = 4,
            backgroundColor = isSelected and { 22, 101, 52, 240 } or { 30, 41, 59, 220 },
            borderRadius = 12,
            borderWidth = isSelected and 2.5 or 1,
            borderColor = isSelected and { 250, 204, 21, 255 } or { 100, 116, 139, 160 },
            alignItems = "center",
            onClick = function()
                gameState_:setupPlayers(count)
                SaveManager.save(gameState_)
                RequestRebuild()
            end,
            children = {
                UI.Label {
                    text = title,
                    fontSize = 17,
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

    local human = gameState_:getHumanPlayer()
    local currentScore = human and human.score or 1000
    local nextRoundNum = (gameState_.totalRounds or 0) + 1
    local hasActiveSnap = gameState_:hasSavedActiveRound()

    -- 存档战绩信息栏
    local saveStatsBar = UI.Panel {
        width = "100%",
        paddingHorizontal = 14,
        paddingVertical = 10,
        backgroundColor = { 20, 83, 45, 160 },
        borderRadius = 10,
        borderWidth = 1,
        borderColor = { 74, 222, 128, 100 },
        flexDirection = "row",
        justifyContent = "space-between",
        alignItems = "center",
        flexWrap = "wrap",
        gap = 8,
        children = {
            UI.Label {
                text = string.format("💾 存档战绩 | 积分:%d | 局数:%d | 胜场:%d | 最高倍数:x%d",
                    currentScore, gameState_.totalRounds or 0, gameState_.humanWins or 0, gameState_.maxMultiplier or 1),
                fontSize = 13,
                flexShrink = 1,
                fontColor = { 187, 247, 208, 255 },
            },
            UI.Button {
                text = "重置存档",
                variant = "secondary",
                onClick = function()
                    SaveManager.clearSave(gameState_)
                    ShowFeedback("存档与积分已重置为初始状态")
                    RequestRebuild()
                end,
            },
        }
    }

    -- 底部操作按钮组
    local menuActionButtons = {
        UI.Button {
            text = "查看规则",
            variant = "secondary",
            onClick = function()
                showRulesModal_ = true
                RequestRebuild()
            end,
        },
    }

    if hasActiveSnap then
        local snap = gameState_.savedActiveRound
        table.insert(menuActionButtons, UI.Button {
            text = string.format("继续未完对局 (第%d局·%d人)", snap.roundNumber or 1, snap.playerCount or 3),
            variant = "primary",
            onClick = function()
                if gameState_:resumeActiveRound() then
                    hideRoundOverModal_ = false
                    feedbackMsg_ = ""
                    aiTimer_ = 0
                    RequestRebuild()
                end
            end,
        })
    end

    local startBtnLabel = (gameState_.totalRounds > 0)
        and string.format("开始第 %d 局 (%d人)", nextRoundNum, gameState_.playerCount)
        or string.format("立即开局 (%d人)", gameState_.playerCount)

    table.insert(menuActionButtons, UI.Button {
        text = startBtnLabel,
        variant = "primary",
        onClick = function()
            gameState_:setupPlayers(gameState_.playerCount)
            StartNextRoundNow()
        end,
    })

    local cardChildren = {
        UI.Label {
            text = "干 瞪 眼",
            fontSize = 32,
            fontColor = { 250, 204, 21, 255 },
        },
        UI.Label {
            text = "Stare-and-Wait Poker · 支持自动存档与多局连玩",
            fontSize = 13,
            fontColor = { 148, 163, 184, 255 },
        },
        saveStatsBar,
        UI.Panel {
            width = "100%",
            padding = 12,
            backgroundColor = { 30, 41, 59, 180 },
            borderRadius = 10,
            gap = 4,
            children = {
                UI.Label {
                    text = "核心规则：庄6闲5 | 压牌点数大1点（2可通压任意单牌/22通压任意对子） | 大小王百搭",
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
            text = "选择对局人数（不同人数模式各自独立保存积分）：",
            fontSize = 14,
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
            gap = 12,
            marginTop = 4,
            flexWrap = "wrap",
            justifyContent = "center",
            children = menuActionButtons,
        },
    }

    if feedbackMsg_ ~= "" then
        table.insert(cardChildren, UI.Label {
            text = feedbackMsg_,
            fontSize = 13,
            fontColor = { 74, 222, 128, 255 },
        })
    end

    local menuChildren = {
        UI.Panel {
            width = "92%",
            maxWidth = 640,
            padding = 24,
            gap = 14,
            backgroundColor = { 15, 23, 42, 235 },
            borderRadius = 20,
            borderWidth = 1.5,
            borderColor = { 234, 179, 8, 180 },
            alignItems = "center",
            children = cardChildren,
        }
    }

    local rulesModal = BuildRulesModal()
    if rulesModal then
        table.insert(menuChildren, rulesModal)
    end

    return UI.Panel {
        width = "100%",
        height = "100%",
        pointerEvents = "box-none",
        backgroundColor = { 13, 46, 36, 255 },
        justifyContent = "center",
        alignItems = "center",
        padding = 20,
        children = menuChildren,
    }
end

-- ============================================================================
-- 界面构建：本局结算弹窗（支持一键接着玩下一局或查看牌面）
-- ============================================================================

local function BuildRoundOverModal()
    if gameState_.phase ~= GameState.Phase.ROUND_OVER or hideRoundOverModal_ then
        return nil
    end

    local winner = gameState_.players[gameState_.winnerIdx]
    local isHumanWin = (gameState_.winnerIdx == 1)
    local nextRoundNum = (gameState_.totalRounds or 0) + 1

    -- 玩家积分与剩余手牌行
    local scoreRows = {}
    for idx, p in ipairs(gameState_.players) do
        local isWin = (idx == gameState_.winnerIdx)
        local deltaStr = (p.roundDeltaScore >= 0) and ("+" .. tostring(p.roundDeltaScore)) or tostring(p.roundDeltaScore)

        -- 拼接输家剩余手牌内容预览
        local remainText = "出完获胜! (下局坐庄)"
        if not isWin then
            local cardNames = {}
            for _, c in ipairs(p.hand) do
                table.insert(cardNames, c:getName())
            end
            local cardsPreview = (#cardNames > 0) and (" [" .. table.concat(cardNames, " ") .. "]") or ""
            remainText = "剩 " .. tostring(p:getHandCount()) .. " 张" .. cardsPreview
        end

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
                    text = p.name .. (p.isDealer and " [本局庄]" or ""),
                    fontSize = 14,
                    fontColor = { 248, 250, 252, 255 },
                },
                UI.Label {
                    text = remainText,
                    fontSize = 12,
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
                width = "92%",
                maxWidth = 580,
                padding = 24,
                gap = 12,
                backgroundColor = { 15, 23, 42, 250 },
                borderRadius = 18,
                borderWidth = 2,
                borderColor = isHumanWin and { 250, 204, 21, 255 } or { 100, 116, 139, 220 },
                alignItems = "center",
                children = {
                    UI.Label {
                        text = isHumanWin
                            and string.format("🎉 第 %d 局 恭喜获胜！", gameState_.roundNumber)
                            or string.format("第 %d 局结束 - %s 获胜", gameState_.roundNumber, winner.name),
                        fontSize = 22,
                        fontColor = isHumanWin and { 250, 204, 21, 255 } or { 248, 250, 252, 255 },
                    },
                    UI.Label {
                        text = string.format("本局总倍数: x%d  |  底分: %d分/张  |  💾 积分与进度已自动存档",
                            gameState_.multiplier, gameState_.baseScore),
                        fontSize = 13,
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
                        gap = 12,
                        marginTop = 8,
                        flexWrap = "wrap",
                        justifyContent = "center",
                        children = {
                            UI.Button {
                                text = "返回主菜单",
                                variant = "secondary",
                                onClick = function()
                                    hideRoundOverModal_ = false
                                    gameState_.phase = GameState.Phase.MENU
                                    SaveManager.save(gameState_)
                                    RequestRebuild()
                                end,
                            },
                            UI.Button {
                                text = "查看桌面底牌",
                                variant = "secondary",
                                onClick = function()
                                    hideRoundOverModal_ = true
                                    RequestRebuild()
                                end,
                            },
                            UI.Button {
                                text = string.format("继续下一局 (第%d局)", nextRoundNum),
                                variant = "primary",
                                onClick = function()
                                    StartNextRoundNow()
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
    local vp = GetViewportMetrics()
    local isCompact = vp.isCompact
    local isShort = vp.isShort

    local human = gameState_:getHumanPlayer()
    local isPlaying = (gameState_.phase == GameState.Phase.PLAYING)
    local isRoundOver = (gameState_.phase == GameState.Phase.ROUND_OVER)
    local isHumanTurn = (isPlaying and gameState_.currentTurnIdx == 1)
    local targetPattern = gameState_.tablePlay and gameState_.tablePlay.pattern or nil
    local nextRoundNum = (gameState_.totalRounds or 0) + 1

    -- 1. 顶部信息栏（固定单行紧凑高度，不随回合变化而换行）
    local deckText = "余牌:" .. tostring(gameState_.deck:count()) .. "张"
    if gameState_.replenishCount > 0 then
        deckText = deckText .. "(补" .. tostring(gameState_.replenishCount) .. "副)"
    end

    local topBarLeftChildren = {
        UI.Label {
            text = string.format("干瞪眼·第%d局(%d人)", gameState_.roundNumber or 1, gameState_.playerCount),
            fontSize = isCompact and 13 or 15,
            flexShrink = 1,
            fontColor = { 250, 204, 21, 255 },
        },
        UI.Panel {
            paddingHorizontal = isCompact and 6 or 10,
            paddingVertical = isCompact and 2 or 3,
            backgroundColor = { 30, 41, 59, 220 },
            borderRadius = 5,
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
            backgroundColor = (gameState_.multiplier > 1) and { 185, 28, 28, 230 } or { 30, 41, 59, 220 },
            borderRadius = 5,
            flexShrink = 1,
            children = {
                UI.Label {
                    text = "倍数:x" .. tostring(gameState_.multiplier),
                    fontSize = isCompact and 11 or 12,
                    flexShrink = 1,
                    fontColor = { 254, 240, 138, 255 },
                }
            }
        },
    }
    if not vp.isNarrow then
        table.insert(topBarLeftChildren, UI.Label {
            text = "💾自动存档",
            fontSize = 11,
            flexShrink = 1,
            fontColor = { 134, 239, 172, 220 },
        })
    end

    local topBar = UI.Panel {
        id = "top_bar",
        width = "100%",
        flexShrink = 0,
        paddingHorizontal = isCompact and 10 or 16,
        paddingVertical = isCompact and 5 or 8,
        backgroundColor = { 10, 32, 24, 230 },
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
                        text = "规则",
                        variant = "secondary",
                        isCompact = true,
                        height = isCompact and 26 or 30,
                        paddingHorizontal = isCompact and 8 or 12,
                        fontSize = isCompact and 11 or 12,
                        onClick = function()
                            showRulesModal_ = true
                            RequestRebuild()
                        end,
                    }),
                    CreateCompactButton({
                        text = isCompact and "菜单" or "保存并回菜单",
                        variant = "secondary",
                        isCompact = true,
                        height = isCompact and 26 or 30,
                        paddingHorizontal = isCompact and 8 or 12,
                        fontSize = isCompact and 11 or 12,
                        onClick = function()
                            SaveManager.save(gameState_)
                            gameState_.phase = GameState.Phase.MENU
                            RequestRebuild()
                        end,
                    }),
                }
            }
        }
    }

    -- 2. AI 对手席位行（固定单行紧凑高度）
    local opponentWidgets = {}
    for idx = 2, gameState_.playerCount do
        local aiPlayer = gameState_.players[idx]
        local isAiTurn = (isPlaying and gameState_.currentTurnIdx == idx)
        table.insert(opponentWidgets, CardView.createOpponentWidget(aiPlayer, isAiTurn, {
            isCompact = isCompact,
        }))
    end

    local opponentsRow = UI.Panel {
        id = "opponents_row",
        width = "100%",
        flexShrink = 0,
        paddingHorizontal = isCompact and 8 or 16,
        paddingVertical = isCompact and 4 or 6,
        flexDirection = "row",
        justifyContent = "space-around",
        alignItems = "center",
        gap = isCompact and 6 or 12,
        children = opponentWidgets,
    }

    -- 3. 桌面中央出牌与状态区（设置 flexGrow = 1, flexShrink = 1, minHeight = 0，确保永远不会把底部手牌挤出屏幕）
    local tableCardW = isShort and 36 or (isCompact and 46 or 58)
    local tableCardH = math.floor(tableCardW * 1.36)
    local tableCardWidgets = {}
    if gameState_.tablePlay and gameState_.tablePlay.cards then
        for _, c in ipairs(gameState_.tablePlay.cards) do
            table.insert(tableCardWidgets, CardView.createCardWidget(c, {
                width = tableCardW,
                height = tableCardH,
                liftOffset = 0,
                isSmall = true,
                isSelected = false,
            }))
        end
    end

    local centerPlayPanel
    if gameState_.tablePlay then
        centerPlayPanel = UI.Panel {
            alignItems = "center",
            flexShrink = 1,
            gap = isShort and 2 or (isCompact and 4 or 6),
            paddingHorizontal = isCompact and 12 or 16,
            paddingVertical = isShort and 4 or (isCompact and 6 or 10),
            backgroundColor = { 15, 58, 43, 210 },
            borderRadius = isCompact and 10 or 14,
            borderWidth = 1,
            borderColor = { 52, 211, 153, 120 },
            children = {
                UI.Label {
                    text = gameState_.tablePlay.playerName .. " 打出：【" .. gameState_.tablePlay.pattern.description .. "】",
                    fontSize = isShort and 11 or (isCompact and 12 or 14),
                    flexShrink = 1,
                    fontColor = { 254, 240, 138, 255 },
                },
                UI.Panel {
                    flexDirection = "row",
                    flexShrink = 1,
                    gap = isCompact and 4 or 6,
                    justifyContent = "center",
                    alignItems = "center",
                    children = tableCardWidgets,
                },
                UI.Label {
                    text = isRoundOver and "本局已结束，点击下方按钮可继续下一局" or GetBeatRequirementHint(targetPattern),
                    fontSize = isShort and 10 or (isCompact and 11 or 12),
                    flexShrink = 1,
                    fontColor = { 167, 243, 208, 255 },
                },
            }
        }
    elseif gameState_.lastAutoDrawEvent then
        local ev = gameState_.lastAutoDrawEvent
        local drawNotice = (ev.playerIdx == 1)
            and string.format("✨ 一圈无人接牌！已自动为你摸牌补充【%s】，请自由出任意牌型", ev.cardName)
            or string.format("✨ 一圈无人接牌！%s 已自动摸牌补充 1 张手牌，准备出牌...", ev.playerName)
        centerPlayPanel = UI.Panel {
            alignItems = "center",
            justifyContent = "center",
            flexShrink = 1,
            paddingHorizontal = isCompact and 12 or 18,
            paddingVertical = isCompact and 8 or 14,
            backgroundColor = { 20, 75, 55, 220 },
            borderRadius = isCompact and 10 or 14,
            borderWidth = 1.5,
            borderColor = { 250, 204, 21, 170 },
            children = {
                UI.Label {
                    text = drawNotice,
                    fontSize = isCompact and 12 or 14,
                    fontColor = { 253, 224, 71, 255 },
                },
            }
        }
    else
        centerPlayPanel = UI.Panel {
            alignItems = "center",
            justifyContent = "center",
            flexShrink = 1,
            paddingHorizontal = isCompact and 12 or 18,
            paddingVertical = isCompact and 8 or 14,
            backgroundColor = { 15, 58, 43, 150 },
            borderRadius = isCompact and 10 or 14,
            borderWidth = 1,
            borderColor = { 255, 255, 255, 40 },
            children = {
                UI.Label {
                    text = "桌面暂无待压牌 — 当前行动者可自由出任意牌型",
                    fontSize = isCompact and 12 or 14,
                    fontColor = { 203, 213, 225, 230 },
                },
            }
        }
    end

    local centerChildren = {
        -- 实时播报横幅
        UI.Panel {
            paddingHorizontal = isCompact and 12 or 16,
            paddingVertical = isCompact and 3 or 5,
            backgroundColor = { 15, 23, 42, 210 },
            borderRadius = 16,
            flexShrink = 1,
            children = {
                UI.Label {
                    text = gameState_.statusMessage,
                    fontSize = isCompact and 12 or 13,
                    flexShrink = 1,
                    fontColor = { 248, 250, 252, 255 },
                }
            }
        },
        centerPlayPanel,
    }

    if feedbackMsg_ ~= "" then
        table.insert(centerChildren, UI.Panel {
            paddingHorizontal = 12,
            paddingVertical = 3,
            backgroundColor = { 185, 28, 28, 235 },
            borderRadius = 6,
            flexShrink = 0,
            children = {
                UI.Label {
                    text = feedbackMsg_,
                    fontSize = isCompact and 11 or 12,
                    fontColor = { 255, 255, 255, 255 },
                }
            }
        })
    end

    local centerArea = UI.Panel {
        id = "center_area",
        width = "100%",
        flexGrow = 1,
        flexShrink = 1,
        minHeight = 0,
        justifyContent = "center",
        alignItems = "center",
        gap = isCompact and 4 or 6,
        paddingHorizontal = isCompact and 10 or 16,
        paddingVertical = 2,
        children = centerChildren,
    }

    -- 4. 底部真人玩家操作栏与手牌区（固定高度分区 + 单行自适应手牌，轮到玩家出牌时绝不换行或掉出屏幕）
    local selectedCards = human:getSelectedCards()
    local selectionPreviewText = isRoundOver and "本局已结束，可继续下一局"
        or (isHumanTurn and "请点击手牌选牌后出牌" or "等待对手行动（可预选牌）")
    local selectionPreviewColor = isHumanTurn and { 250, 204, 21, 255 } or { 148, 163, 184, 255 }

    if isPlaying and #selectedCards > 0 then
        local canBeat, pat, reason = CardPattern.canBeat(selectedCards, targetPattern)
        if pat.type == CardPattern.Type.INVALID then
            selectionPreviewText = "已选" .. tostring(#selectedCards) .. "张：" .. (pat.description or "无效组合")
            selectionPreviewColor = { 248, 113, 113, 255 }
        elseif canBeat then
            selectionPreviewText = "已选：【" .. pat.description .. "】(可出牌!)"
            selectionPreviewColor = { 74, 222, 128, 255 }
        else
            selectionPreviewText = "已选：【" .. pat.description .. "】—" .. (reason or "无法压过")
            selectionPreviewColor = { 251, 191, 36, 255 }
        end
    end

    -- 固定高度的操作按钮行（无论 AI 回合还是玩家回合，高度完全一致，杜绝手牌位置跳动或下掉）
    local actionBarHeight = isCompact and 32 or 36
    local actionBarContent
    if isRoundOver then
        actionBarContent = {
            CreateCompactButton({
                id = "btn_view_settle",
                text = "查看本局结算",
                variant = "secondary",
                isCompact = isCompact,
                height = actionBarHeight,
                onClick = function()
                    hideRoundOverModal_ = false
                    RequestRebuild()
                end,
            }),
            CreateCompactButton({
                id = "btn_next_round",
                text = string.format("继续下一局 (第%d局)", nextRoundNum),
                variant = "primary",
                isCompact = isCompact,
                height = actionBarHeight,
                onClick = function()
                    StartNextRoundNow()
                end,
            }),
        }
    elseif isHumanTurn then
        local canPass = not gameState_:isFreeLead()
        actionBarContent = {}

        if canPass then
            table.insert(actionBarContent, CreateCompactButton({
                id = "btn_pass",
                text = "不出 (过)",
                variant = "secondary",
                isCompact = isCompact,
                height = actionBarHeight,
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
            }))
        end

        table.insert(actionBarContent, CreateCompactButton({
            id = "btn_reset",
            text = "重选",
            variant = "secondary",
            isCompact = isCompact,
            height = actionBarHeight,
            onClick = function()
                human:clearSelection()
                feedbackMsg_ = ""
                RequestRebuild()
            end,
        }))

        table.insert(actionBarContent, CreateCompactButton({
            id = "btn_hint",
            text = "提示",
            variant = "secondary",
            isCompact = isCompact,
            height = actionBarHeight,
            onClick = function()
                local ok, msg = gameState_:triggerHint()
                if not ok then
                    ShowFeedback(msg)
                else
                    feedbackMsg_ = ""
                    RequestRebuild()
                end
            end,
        }))

        table.insert(actionBarContent, CreateCompactButton({
            id = "btn_play",
            text = "出牌",
            variant = "primary",
            isCompact = isCompact,
            height = actionBarHeight,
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
        }))
    else
        local turnPlayer = gameState_:getCurrentPlayer()
        actionBarContent = {
            UI.Panel {
                height = actionBarHeight,
                paddingHorizontal = 14,
                backgroundColor = { 15, 23, 42, 190 },
                borderRadius = 8,
                justifyContent = "center",
                alignItems = "center",
                children = {
                    UI.Label {
                        text = turnPlayer and ("⏳ 等待 " .. turnPlayer.name .. " 思考出牌...") or "本局已结束",
                        fontSize = isCompact and 12 or 13,
                        fontColor = { 250, 204, 21, 255 },
                    }
                }
            }
        }
    end

    local actionBarRow = UI.Panel {
        id = "action_bar_row",
        width = "100%",
        height = actionBarHeight + 2,
        flexShrink = 0,
        flexDirection = "row",
        flexWrap = "no-wrap",
        gap = isCompact and 8 or 12,
        justifyContent = "center",
        alignItems = "center",
        children = actionBarContent,
    }

    -- 动态计算手牌单行自适应尺寸（保证任意张数手牌始终在一行内完整显示，绝不换行掉出屏幕）
    local handCount = math.max(1, #human.hand)
    local availHandW = math.max(240, vp.width - (isCompact and 16 or 32))
    local cardGap = (handCount <= 6) and (isCompact and 5 or 6)
        or ((handCount <= 9) and (isCompact and 3 or 4) or 2)
    local maxCardWByWidth = math.floor((availHandW - (handCount - 1) * cardGap) / handCount)
    local maxCardWByScreen = isShort and 50 or (isCompact and 58 or 66)
    local cardW = math.max(32, math.min(maxCardWByScreen, maxCardWByWidth))
    local cardH = math.floor(cardW * 1.38)
    local liftOffset = isShort and 8 or (isCompact and 10 or 14)

    -- 构建真人手牌列表
    local handCardWidgets = {}
    for idx, card in ipairs(human.hand) do
        local isSel = human.selectedMap[card.id] or false
        local isNew = (gameState_.lastDrawnCardId ~= nil and card.id == gameState_.lastDrawnCardId)
        local cid = card.id
        table.insert(handCardWidgets, CardView.createCardWidget(card, {
            id = "hand_card_" .. tostring(idx),
            width = cardW,
            height = cardH,
            liftOffset = liftOffset,
            isSelected = isSel,
            isNewDrawn = isNew,
            isSmall = false,
            onClick = function()
                if isPlaying then
                    human:toggleSelectCard(cid)
                    RequestRebuild()
                end
            end,
        }))
    end

    local handRowHeight = cardH + liftOffset + 4

    local bottomArea = UI.Panel {
        id = "bottom_area",
        width = "100%",
        flexShrink = 0,
        paddingHorizontal = isCompact and 8 or 16,
        paddingVertical = isCompact and 5 or 8,
        backgroundColor = { 10, 32, 24, 240 },
        alignItems = "center",
        gap = isCompact and 4 or 6,
        children = {
            -- 第一行：固定高度操作按钮栏（轮到自己出牌时直接在此行展示按钮，高度恒定）
            actionBarRow,
            -- 第二行：固定单行玩家信息与选中牌型预览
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
                        gap = isCompact and 6 or 10,
                        children = {
                            UI.Label {
                                text = human.name .. (human.isDealer and " [庄]" or ""),
                                fontSize = isCompact and 12 or 14,
                                flexShrink = 1,
                                fontColor = isHumanTurn and { 250, 204, 21, 255 } or { 248, 250, 252, 255 },
                            },
                            UI.Label {
                                text = string.format("积分:%d | 手牌:%d张", human.score, human:getHandCount()),
                                fontSize = isCompact and 11 or 12,
                                flexShrink = 1,
                                fontColor = { 148, 163, 184, 255 },
                            },
                        }
                    },
                    UI.Label {
                        text = selectionPreviewText,
                        fontSize = isCompact and 11 or 12,
                        flexShrink = 1,
                        fontColor = selectionPreviewColor,
                    },
                }
            },
            -- 第三行：单行自适应手牌容器（flexWrap = "no-wrap"，固定高度，绝不掉出屏幕）
            UI.Panel {
                id = "hand_cards_row",
                width = "100%",
                height = handRowHeight,
                flexShrink = 0,
                flexDirection = "row",
                flexWrap = "no-wrap",
                justifyContent = "center",
                alignItems = "center",
                gap = cardGap,
                children = handCardWidgets,
            },
        }
    }

    local rootChildren = {
        topBar,
        opponentsRow,
        centerArea,
        bottomArea,
    }

    local roundOverModal = BuildRoundOverModal()
    if roundOverModal then
        table.insert(rootChildren, roundOverModal)
    end

    local rulesModal = BuildRulesModal()
    if rulesModal then
        table.insert(rootChildren, rulesModal)
    end

    return UI.Panel {
        id = "table_root",
        width = "100%",
        height = "100%",
        pointerEvents = "box-none",
        backgroundColor = { 17, 68, 50, 255 }, -- 经典墨绿牌桌绒布色
        justifyContent = "space-between",
        alignItems = "center",
        children = rootChildren,
    }
end

-- ============================================================================
-- 统一 UI 重建与主循环更新
-- ============================================================================

function RebuildUI()
    uiDirty_ = false
    local vp = GetViewportMetrics()
    lastViewportW_ = vp.width
    lastViewportH_ = vp.height
    if gameState_.phase == GameState.Phase.MENU then
        uiRoot_ = BuildMenuView()
    else
        uiRoot_ = BuildTableView()
    end
    UI.SetRoot(uiRoot_, true)
end

-- 暴露给自动化测试与外部诊断的接口
_G.GandengyanApp = {
    getGameState = function() return gameState_ end,
    rebuildUI = RebuildUI,
    getViewportMetrics = GetViewportMetrics,
}

function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()

    -- 0. 检测移动端旋转屏幕或视口尺寸变化，实时自适应重排
    local vp = GetViewportMetrics()
    if math.abs(vp.width - lastViewportW_) > 1 or math.abs(vp.height - lastViewportH_) > 1 then
        uiDirty_ = true
    end

    -- 1. 顶部错误反馈倒计时自动消失
    if feedbackTimer_ > 0 then
        feedbackTimer_ = feedbackTimer_ - dt
        if feedbackTimer_ <= 0 then
            feedbackMsg_ = ""
            uiDirty_ = true
        end
    end

    -- 2. 自动摸牌兜底与 AI 回合自动延迟执行
    if gameState_ and gameState_.phase == GameState.Phase.PLAYING then
        if gameState_.mustDrawBeforePlay then
            gameState_:performMandatoryDraw(gameState_.currentTurnIdx)
            uiDirty_ = true
        else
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
    end

    -- 3. 响应延迟重建 UI
    if uiDirty_ then
        RebuildUI()
    end
end

function HandleKeyDown(eventType, eventData)
    local key = eventData["Key"]:GetInt()
    if not gameState_ then return end

    -- 单局结束阶段：按空格键直接接着玩下一局
    if gameState_.phase == GameState.Phase.ROUND_OVER and key == KEY_SPACE then
        StartNextRoundNow()
        return
    end

    -- 出牌阶段快捷键：空格摸牌/出牌，H 提示，P 不出
    if gameState_.phase == GameState.Phase.PLAYING and gameState_.currentTurnIdx == 1 then
        if key == KEY_SPACE then
            if gameState_.mustDrawBeforePlay then
                local ok, msg = gameState_:performMandatoryDraw(1)
                if not ok then
                    ShowFeedback(msg)
                else
                    feedbackMsg_ = ""
                    RequestRebuild()
                end
                return
            end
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
