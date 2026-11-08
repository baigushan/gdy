-- ============================================================================
-- 干瞪眼 (Stare-and-Wait Poker) - 纯净高品质牌桌 UI、自动存档与多局连玩系统
-- ============================================================================

local UI = require("urhox-libs/UI")
local Card = require("core/Card")
local CardPattern = require("core/CardPattern")
local GameState = require("core/GameState")
local SaveManager = require("core/SaveManager")
local CardView = require("ui/CardView")
local SoundManager = require("audio/SoundManager")
local VfxManager = require("ui/VfxManager")

-- 全局状态变量
local gameState_ = nil
local uiRoot_ = nil
local uiDirty_ = true
local aiTimer_ = 0
local AI_THINK_DELAY = 0.70 -- AI 思考间隔秒数
local LAST_CARD_AUTO_DELAY = 0.42 -- 真人玩家只剩最后一张牌时自动托管间隔秒数

local feedbackMsg_ = ""
local feedbackTimer_ = 0
local showRulesModal_ = false
local showStatsModal_ = false
local statsModalTab_ = "career" -- "career" 或 "history"
local showResetConfirmModal_ = false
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

-- 创建高质感按钮（纯文字与色彩层级，无任何特殊图标，高度恒定不撑破布局）
local function CreateCompactButton(opts)
    local variant = opts.variant or "secondary"
    local isCompact = opts.isCompact or false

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
        -- 琥珀暖金按钮（智能提示）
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

    return UI.Panel {
        id = opts.id,
        height = opts.height or (isCompact and 30 or 34),
        paddingHorizontal = opts.paddingHorizontal or (isCompact and 12 or 16),
        backgroundColor = bgColor,
        borderRadius = isCompact and 7 or 9,
        borderWidth = borderW,
        borderColor = borderColor,
        justifyContent = "center",
        alignItems = "center",
        flexShrink = 1,
        onClick = opts.onClick,
        children = {
            UI.Label {
                text = opts.text or "",
                fontSize = opts.fontSize or (isCompact and 12 or 13),
                flexShrink = 1,
                fontColor = textColor,
            }
        }
    }
end

-- ============================================================================
-- 生命周期函数
-- ============================================================================

-- 统一处理核心状态机派发的音效与视觉动效事件
local function HandleGameEvent(eventType, payload)
    if eventType == "ROUND_START" then
        VfxManager.clear()
        SoundManager.play("draw", 1.05, 0.72)
        uiDirty_ = true
    elseif eventType == "PLAY" and payload then
        SoundManager.playForCardPattern(payload.pattern)
        VfxManager.onCardPlayed(payload.playerName, payload.pattern)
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
        VfxManager.onRoundOver(payload)
        uiDirty_ = true
    end
end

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

    gameState_ = GameState.new()
    gameState_.onEvent = HandleGameEvent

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

-- ============================================================================
-- 界面构建：规则说明弹窗
-- ============================================================================

local function BuildRulesModal()
    if not showRulesModal_ then
        return nil
    end

    local vp = GetViewportMetrics()
    local isCompact = vp.isCompact

    local rulesList = {
        "1. 【人数与发牌】支持 2~4 人同台竞技，一副牌 54 张；开局庄家发 6 张，闲家各发 5 张。",
        "2. 【大1点与2通压】普通牌压牌需牌型相同且点数严格大 1 点；王牌 2 可通压同类牌（单张 2 通压任意单牌，对 2 通压任意对子）。",
        "3. 【基础牌型】单牌、对子、顺子（最少 3 张连续，2 不进顺子）、连对（最少 2 连对，2 不进连对）。",
        "4. 【百搭大小王】大小王为百搭万能牌，不可单独打出，需配合普通牌组成对子、顺子、连对或炸弹。",
        "5. 【炸弹体系】王炸（双王）> 四炸（4张同点）> 三炸（3张同点）。炸弹可压任何普通牌；同级炸弹只需点数更大。",
        "6. 【自动摸牌与单张托管】一圈无人接牌回到出牌人时，系统自动摸 1 张牌补充手牌；当手牌仅剩最后 1 张时自动开启【托管】，轮到回合自动出牌或过牌。",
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
            UI.Panel {
                width = "90%",
                maxWidth = 640,
                padding = isCompact and 14 or 22,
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
                        height = isCompact and 30 or 36,
                        paddingHorizontal = 24,
                        onClick = function()
                            showRulesModal_ = false
                            RequestRebuild()
                        end,
                    }),
                }
            }
        }
    }
end

-- ============================================================================
-- 界面构建：清空战绩二次确认弹窗
-- ============================================================================

local function BuildResetConfirmModal()
    if not showResetConfirmModal_ then
        return nil
    end

    local vp = GetViewportMetrics()
    local isCompact = vp.isCompact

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
            UI.Panel {
                width = "85%",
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
                                height = isCompact and 30 or 34,
                                paddingHorizontal = 18,
                                onClick = function()
                                    showResetConfirmModal_ = false
                                    RequestRebuild()
                                end,
                            }),
                            CreateCompactButton({
                                text = "确认清空",
                                variant = "danger",
                                isCompact = isCompact,
                                height = isCompact and 30 or 34,
                                paddingHorizontal = 18,
                                onClick = function()
                                    SaveManager.clearSave(gameState_)
                                    showResetConfirmModal_ = false
                                    ShowFeedback("战绩与历史记录已重置清空")
                                    RequestRebuild()
                                end,
                            }),
                        }
                    }
                }
            }
        }
    }
end

-- ============================================================================
-- 界面构建：战绩档案与技术统计弹窗（生涯统计与历史流水双标签页）
-- ============================================================================

local function BuildStatsModal()
    if not showStatsModal_ then
        return nil
    end

    local vp = GetViewportMetrics()
    local isCompact = vp.isCompact
    local stats = gameState_.statsManager
    local career = stats and stats.career or {}
    local history = stats and stats.history or {}

    -- 标签页头部切换按钮
    local isCareerTab = (statsModalTab_ == "career")
    local tabHeader = UI.Panel {
        width = "100%",
        flexDirection = "row",
        gap = 8,
        justifyContent = "center",
        alignItems = "center",
        children = {
            CreateCompactButton({
                text = "生涯技术统计",
                variant = isCareerTab and "primary" or "secondary",
                isCompact = isCompact,
                height = isCompact and 28 or 32,
                paddingHorizontal = isCompact and 12 or 18,
                onClick = function()
                    statsModalTab_ = "career"
                    RequestRebuild()
                end,
            }),
            CreateCompactButton({
                text = string.format("对局历史流水 (%d局)", #history),
                variant = (not isCareerTab) and "primary" or "secondary",
                isCompact = isCompact,
                height = isCompact and 28 or 32,
                paddingHorizontal = isCompact and 12 or 18,
                onClick = function()
                    statsModalTab_ = "history"
                    RequestRebuild()
                end,
            }),
        }
    }

    local bodyContent = nil

    if isCareerTab then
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
            for idx, h in ipairs(history) do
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
            UI.Panel {
                width = "92%",
                maxWidth = 660,
                padding = isCompact and 12 or 18,
                gap = isCompact and 8 or 12,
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
                    bodyContent,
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
                                height = isCompact and 28 or 32,
                                paddingHorizontal = 14,
                                onClick = function()
                                    showResetConfirmModal_ = true
                                    RequestRebuild()
                                end,
                            }),
                            CreateCompactButton({
                                text = "关闭",
                                variant = "primary",
                                isCompact = isCompact,
                                height = isCompact and 28 or 32,
                                paddingHorizontal = 24,
                                onClick = function()
                                    showStatsModal_ = false
                                    RequestRebuild()
                                end,
                            }),
                        }
                    }
                }
            }
        }
    }
end

-- ============================================================================
-- 界面构建：多局挑战赛完赛大结算弹窗
-- ============================================================================

local function BuildSeriesOverModal()
    if gameState_.phase ~= GameState.Phase.SERIES_OVER then
        return nil
    end

    local vp = GetViewportMetrics()
    local isCompact = vp.isCompact
    local stats = gameState_.statsManager
    local targetRounds = stats and stats.series.targetRounds or 4
    local rankings = stats and stats:getSeriesRankings(gameState_.players) or {}

    local rankRows = {}
    local rankTitles = { "【冠军】", "【亚军】", "【季军】", "【殿军】" }
    local rankBorders = {
        { 245, 208, 97, 240 },  -- 金
        { 203, 213, 225, 220 }, -- 银
        { 217, 119, 6, 220 },   -- 铜
        { 100, 116, 139, 180 }, -- 铁
    }
    local rankBgs = {
        { 28, 56, 38, 230 },
        { 22, 34, 52, 220 },
        { 32, 26, 40, 220 },
        { 18, 24, 34, 210 },
    }

    for _, item in ipairs(rankings) do
        local r = item.rank or 1
        local isHuman = (item.idx == 1)
        local gainSign = (item.netGain >= 0) and "+" or ""
        local gainStr = string.format("%s%d", gainSign, item.netGain)

        table.insert(rankRows, UI.Panel {
            width = "100%",
            flexDirection = "row",
            justifyContent = "space-between",
            alignItems = "center",
            paddingHorizontal = isCompact and 10 or 14,
            paddingVertical = isCompact and 6 or 8,
            backgroundColor = rankBgs[r] or rankBgs[4],
            borderRadius = 8,
            borderWidth = 1.2,
            borderColor = rankBorders[r] or rankBorders[4],
            children = {
                UI.Panel {
                    flexDirection = "row",
                    alignItems = "center",
                    gap = 8,
                    children = {
                        UI.Label {
                            text = rankTitles[r] or string.format("第 %d 名", r),
                            fontSize = isCompact and 12 or 14,
                            fontColor = rankBorders[r] or { 226, 232, 240, 255 },
                        },
                        UI.Label {
                            text = item.name,
                            fontSize = isCompact and 13 or 15,
                            fontColor = isHuman and { 254, 240, 138, 255 } or { 248, 250, 252, 255 },
                        },
                    }
                },
                UI.Panel {
                    flexDirection = "row",
                    alignItems = "center",
                    gap = 12,
                    children = {
                        UI.Label {
                            text = string.format("本场净胜: %s 分", gainStr),
                            fontSize = isCompact and 11 or 13,
                            fontColor = (item.netGain >= 0) and { 74, 222, 128, 255 } or { 248, 113, 113, 255 },
                        },
                        UI.Label {
                            text = string.format("最终总积分: %d", item.score),
                            fontSize = isCompact and 11 or 13,
                            fontColor = { 234, 214, 152, 255 },
                        },
                    }
                }
            }
        })
    end

    local isHumanChampion = (rankings[1] and rankings[1].idx == 1)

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
            UI.Panel {
                width = "92%",
                maxWidth = 600,
                padding = isCompact and 14 or 22,
                gap = isCompact and 8 or 12,
                backgroundColor = { 10, 22, 36, 252 },
                borderRadius = 18,
                borderWidth = 2,
                borderColor = isHumanChampion and { 245, 208, 97, 255 } or { 218, 165, 32, 200 },
                alignItems = "center",
                children = {
                    UI.Label {
                        text = string.format("【%d 局挑战赛】全部完赛 · 颁奖盛典", targetRounds),
                        fontSize = isCompact and 17 or 22,
                        flexShrink = 1,
                        fontColor = { 245, 208, 97, 255 },
                    },
                    UI.Label {
                        text = isHumanChampion and "恭喜登顶全场总冠军！技术卓绝，傲视群雄！" or "本场挑战赛已决出胜负，全场最终排位结算如下：",
                        fontSize = isCompact and 11 or 13,
                        flexShrink = 1,
                        fontColor = isHumanChampion and { 74, 222, 128, 255 } or { 203, 213, 225, 255 },
                    },
                    UI.Panel {
                        width = "100%",
                        gap = isCompact and 5 or 7,
                        children = rankRows,
                    },
                    UI.Panel {
                        flexDirection = "row",
                        gap = isCompact and 8 or 12,
                        marginTop = 6,
                        justifyContent = "center",
                        alignItems = "center",
                        children = {
                            CreateCompactButton({
                                text = "查看详细战绩",
                                variant = "secondary",
                                isCompact = isCompact,
                                height = isCompact and 30 or 36,
                                paddingHorizontal = 14,
                                onClick = function()
                                    showStatsModal_ = true
                                    RequestRebuild()
                                end,
                            }),
                            CreateCompactButton({
                                text = "再战一轮挑战赛",
                                variant = "primary",
                                isCompact = isCompact,
                                height = isCompact and 30 or 36,
                                paddingHorizontal = 16,
                                onClick = function()
                                    if stats then
                                        stats:startNewSeries(gameState_.players)
                                    end
                                    StartNextRoundNow()
                                end,
                            }),
                            CreateCompactButton({
                                text = "返回大厅",
                                variant = "secondary",
                                isCompact = isCompact,
                                height = isCompact and 30 or 36,
                                paddingHorizontal = 14,
                                onClick = function()
                                    gameState_.phase = GameState.Phase.MENU
                                    SaveManager.save(gameState_)
                                    RequestRebuild()
                                end,
                            }),
                        }
                    }
                }
            }
        }
    }
end

-- ============================================================================
-- 界面构建：大厅主菜单（人数选择、战绩档案与存档继续）
-- ============================================================================

local function BuildMenuView()
    local vp = GetViewportMetrics()
    local isCompact = vp.isCompact
    local isShort = vp.isShort

    local function createCountOption(count, badge, title, subtitle)
        local isSelected = (gameState_.playerCount == count)
        local bg = isSelected and { 16, 68, 48, 248 } or { 17, 30, 46, 232 }
        local border = isSelected and { 234, 179, 8, 255 } or { 71, 85, 105, 165 }
        local badgeBg = isSelected and { 218, 165, 32, 255 } or { 38, 52, 72, 230 }
        local badgeTextCol = isSelected and { 15, 23, 42, 255 } or { 203, 213, 225, 255 }

        return UI.Panel {
            flex = 1,
            flexShrink = 1,
            maxWidth = isCompact and 168 or 195,
            paddingHorizontal = isCompact and 8 or 14,
            paddingVertical = isCompact and 7 or 12,
            gap = isCompact and 3 or 5,
            backgroundColor = bg,
            borderRadius = isCompact and 10 or 14,
            borderWidth = isSelected and 2.2 or 1,
            borderColor = border,
            alignItems = "center",
            onClick = function()
                gameState_:setupPlayers(count)
                SaveManager.save(gameState_)
                RequestRebuild()
            end,
            children = {
                UI.Panel {
                    paddingHorizontal = isCompact and 6 or 9,
                    paddingVertical = 1,
                    backgroundColor = badgeBg,
                    borderRadius = 6,
                    flexShrink = 1,
                    children = {
                        UI.Label {
                            text = badge,
                            fontSize = isCompact and 10 or 11,
                            flexShrink = 1,
                            fontColor = badgeTextCol,
                        }
                    }
                },
                UI.Label {
                    text = title,
                    fontSize = isCompact and 14 or 17,
                    flexShrink = 1,
                    fontColor = isSelected and { 254, 240, 138, 255 } or { 248, 250, 252, 255 },
                },
                UI.Label {
                    text = subtitle,
                    fontSize = isCompact and 10 or 12,
                    flexShrink = 1,
                    fontColor = isSelected and { 167, 243, 208, 240 } or { 148, 163, 184, 220 },
                },
            }
        }
    end

    local function createSeriesOption(modeRounds, title, subtitle)
        local curMode = gameState_.statsManager and gameState_.statsManager.series.targetRounds or 0
        local isSelected = (curMode == modeRounds)
        local bg = isSelected and { 16, 68, 48, 248 } or { 17, 30, 46, 232 }
        local border = isSelected and { 234, 179, 8, 255 } or { 71, 85, 105, 165 }

        return UI.Panel {
            flex = 1,
            flexShrink = 1,
            maxWidth = isCompact and 168 or 195,
            paddingHorizontal = isCompact and 8 or 14,
            paddingVertical = isCompact and 5 or 8,
            gap = 2,
            backgroundColor = bg,
            borderRadius = isCompact and 8 or 10,
            borderWidth = isSelected and 2 or 1,
            borderColor = border,
            alignItems = "center",
            onClick = function()
                if gameState_.statsManager then
                    gameState_.statsManager:setSeriesMode(modeRounds)
                end
                SaveManager.save(gameState_)
                RequestRebuild()
            end,
            children = {
                UI.Label {
                    text = title,
                    fontSize = isCompact and 12 or 14,
                    flexShrink = 1,
                    fontColor = isSelected and { 254, 240, 138, 255 } or { 248, 250, 252, 255 },
                },
                UI.Label {
                    text = subtitle,
                    fontSize = isCompact and 9 or 11,
                    flexShrink = 1,
                    fontColor = isSelected and { 167, 243, 208, 240 } or { 148, 163, 184, 220 },
                },
            }
        }
    end

    local human = gameState_:getHumanPlayer()
    local currentScore = human and human.score or 1000
    local nextRoundNum = (gameState_.totalRounds or 0) + 1
    local hasActiveSnap = gameState_:hasSavedActiveRound()
    local stats = gameState_.statsManager
    local winRateStr = stats and stats:getWinRateText() or "0.0%"
    local streak = stats and stats.career.currentStreak or 0

    -- 存档战绩档案栏
    local saveStatsBar = UI.Panel {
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
            UI.Label {
                text = string.format("生涯战绩  |  积分: %d  |  对局: %d  |  胜率: %s  |  连胜: %d  |  最高倍数: x%d",
                    currentScore, gameState_.totalRounds or 0, winRateStr, streak, gameState_.maxMultiplier or 1),
                fontSize = isCompact and 10 or 12,
                flexShrink = 1,
                fontColor = { 234, 214, 152, 255 },
            },
            UI.Panel {
                flexDirection = "row",
                gap = 6,
                alignItems = "center",
                children = {
                    CreateCompactButton({
                        text = "详细战绩",
                        variant = "info",
                        isCompact = true,
                        height = isCompact and 24 or 28,
                        paddingHorizontal = isCompact and 8 or 12,
                        fontSize = isCompact and 10 or 11,
                        onClick = function()
                            showStatsModal_ = true
                            RequestRebuild()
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
                            showResetConfirmModal_ = true
                            RequestRebuild()
                        end,
                    }),
                }
            }
        }
    }

    -- 底部操作按钮组
    local menuActionButtons = {
        CreateCompactButton({
            text = "玩法规则",
            variant = "secondary",
            isCompact = isCompact,
            height = isCompact and 32 or 38,
            paddingHorizontal = isCompact and 14 or 20,
            onClick = function()
                showRulesModal_ = true
                RequestRebuild()
            end,
        }),
    }

    if hasActiveSnap then
        local snap = gameState_.savedActiveRound
        table.insert(menuActionButtons, CreateCompactButton({
            text = string.format("继续未完牌局 (第%d局·%d人)", snap.roundNumber or 1, snap.playerCount or 3),
            variant = "success",
            isCompact = isCompact,
            height = isCompact and 32 or 38,
            paddingHorizontal = isCompact and 14 or 20,
            onClick = function()
                if gameState_:resumeActiveRound() then
                    hideRoundOverModal_ = false
                    feedbackMsg_ = ""
                    aiTimer_ = 0
                    RequestRebuild()
                end
            end,
        }))
    end

    local startBtnLabel = (gameState_.totalRounds > 0)
        and string.format("开始第 %d 局 (%d人桌)", nextRoundNum, gameState_.playerCount)
        or string.format("立即发牌开局 (%d人桌)", gameState_.playerCount)

    table.insert(menuActionButtons, CreateCompactButton({
        text = startBtnLabel,
        variant = "primary",
        isCompact = isCompact,
        height = isCompact and 32 or 38,
        paddingHorizontal = isCompact and 18 or 26,
        onClick = function()
            gameState_:setupPlayers(gameState_.playerCount)
            if gameState_.statsManager and gameState_.statsManager.series.targetRounds > 0 then
                gameState_.statsManager:startNewSeries(gameState_.players)
            end
            StartNextRoundNow()
        end,
    }))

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

    table.insert(cardChildren, UI.Panel {
        width = "100%",
        flexDirection = "row",
        gap = isCompact and 8 or 14,
        justifyContent = "center",
        alignItems = "center",
        children = {
            createSeriesOption(0, "自由畅玩", "无限连玩 轻松切磋"),
            createSeriesOption(4, "4 局速战", "4局计分 登顶冠军"),
            createSeriesOption(8, "8 局争霸", "8局持久 锦标排位"),
        }
    })

    table.insert(cardChildren, UI.Panel {
        flexDirection = "row",
        gap = isCompact and 8 or 12,
        marginTop = 2,
        justifyContent = "center",
        alignItems = "center",
        children = menuActionButtons,
    })

    if feedbackMsg_ ~= "" then
        table.insert(cardChildren, UI.Label {
            text = feedbackMsg_,
            fontSize = isCompact and 11 or 13,
            fontColor = { 74, 222, 128, 255 },
        })
    end

    local menuChildren = {
        UI.Panel {
            width = "94%",
            maxWidth = 650,
            paddingHorizontal = isCompact and 14 or 24,
            paddingVertical = isShort and 10 or (isCompact and 14 or 22),
            gap = isShort and 6 or (isCompact and 9 or 13),
            backgroundColor = { 10, 22, 35, 246 },
            borderRadius = isCompact and 16 or 22,
            borderWidth = 1.8,
            borderColor = { 218, 165, 32, 210 },
            alignItems = "center",
            children = cardChildren,
        }
    }

    local seriesOverModal = BuildSeriesOverModal()
    if seriesOverModal then
        table.insert(menuChildren, seriesOverModal)
    end

    local statsModal = BuildStatsModal()
    if statsModal then
        table.insert(menuChildren, statsModal)
    end

    local resetConfirmModal = BuildResetConfirmModal()
    if resetConfirmModal then
        table.insert(menuChildren, resetConfirmModal)
    end

    local rulesModal = BuildRulesModal()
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
        padding = isCompact and 8 or 18,
        children = menuChildren,
    }
end

-- ============================================================================
-- 界面构建：本局结算弹窗（支持一键接着玩下一局或收起查看底牌）
-- ============================================================================

local function BuildRoundOverModal()
    if gameState_.phase ~= GameState.Phase.ROUND_OVER or hideRoundOverModal_ then
        return nil
    end

    local vp = GetViewportMetrics()
    local isCompact = vp.isCompact

    local winner = gameState_.players[gameState_.winnerIdx]
    local isHumanWin = (gameState_.winnerIdx == 1)
    local nextRoundNum = (gameState_.totalRounds or 0) + 1

    -- 玩家积分与剩余手牌行
    local scoreRows = {}
    for idx, p in ipairs(gameState_.players) do
        local isWin = (idx == gameState_.winnerIdx)
        local deltaStr = (p.roundDeltaScore >= 0) and ("+" .. tostring(p.roundDeltaScore)) or tostring(p.roundDeltaScore)

        -- 拼接输家剩余手牌内容预览
        local remainText = "出完获胜 (下局坐庄)"
        if not isWin then
            local cardNames = {}
            for _, c in ipairs(p.hand) do
                table.insert(cardNames, c:getName())
            end
            local cardsPreview = (#cardNames > 0) and (" [" .. table.concat(cardNames, " ") .. "]") or ""
            local shutoutTag = (p.playCount == 0) and (gameState_.isSpring and " [春天x4]" or " [全关x2]") or ""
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
                    text = deltaStr .. (isWin and "" or (" [x" .. tostring(p.finalMultiplier or gameState_.multiplier) .. "]")) .. " (总分:" .. tostring(p.score) .. ")",
                    fontSize = isCompact and 11 or 13,
                    flexShrink = 0,
                    fontColor = isWin and { 74, 222, 128, 255 } or { 248, 113, 113, 255 },
                },
            }
        })
    end

    -- 翻倍日志
    local logItems = {}
    if #gameState_.bombLogs == 0 then
        table.insert(logItems, UI.Label {
            text = "本局无炸弹、全关、春天与留王翻倍（基础倍数 x1）",
            fontSize = isCompact and 11 or 12,
            flexShrink = 1,
            fontColor = { 148, 163, 184, 255 },
        })
    else
        for _, logText in ipairs(gameState_.bombLogs) do
            table.insert(logItems, UI.Label {
                text = logText,
                fontSize = isCompact and 11 or 12,
                flexShrink = 1,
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
        backgroundColor = { 4, 12, 10, 205 },
        justifyContent = "center",
        alignItems = "center",
        pointerEvents = "auto",
        children = {
            UI.Panel {
                width = "92%",
                maxWidth = 580,
                padding = isCompact and 14 or 22,
                gap = isCompact and 7 or 11,
                backgroundColor = { 10, 22, 36, 252 },
                borderRadius = 18,
                borderWidth = 2,
                borderColor = isHumanWin and { 218, 165, 32, 245 } or { 100, 116, 139, 220 },
                alignItems = "center",
                children = {
                    UI.Label {
                        text = isHumanWin
                            and string.format("第 %d 局  ·  恭喜获胜", gameState_.roundNumber)
                            or string.format("第 %d 局结算  ·  %s 获胜", gameState_.roundNumber, winner.name),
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
                                    gameState_.multiplier, gameState_.baseScore),
                                fontSize = isCompact and 11 or 12,
                                flexShrink = 1,
                                fontColor = { 234, 214, 152, 255 },
                            },
                        }
                    },
                    UI.Panel {
                        width = "100%",
                        padding = isCompact and 7 or 10,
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
                    UI.Panel {
                        flexDirection = "row",
                        gap = isCompact and 8 or 12,
                        marginTop = 4,
                        justifyContent = "center",
                        alignItems = "center",
                        children = {
                            CreateCompactButton({
                                text = "返回大厅",
                                variant = "secondary",
                                isCompact = isCompact,
                                height = isCompact and 30 or 36,
                                onClick = function()
                                    hideRoundOverModal_ = false
                                    gameState_.phase = GameState.Phase.MENU
                                    SaveManager.save(gameState_)
                                    RequestRebuild()
                                end,
                            }),
                            CreateCompactButton({
                                text = "对局历史",
                                variant = "secondary",
                                isCompact = isCompact,
                                height = isCompact and 30 or 36,
                                onClick = function()
                                    showStatsModal_ = true
                                    statsModalTab_ = "history"
                                    RequestRebuild()
                                end,
                            }),
                            CreateCompactButton({
                                text = "查看牌桌",
                                variant = "info",
                                isCompact = isCompact,
                                height = isCompact and 30 or 36,
                                onClick = function()
                                    hideRoundOverModal_ = true
                                    RequestRebuild()
                                end,
                            }),
                            CreateCompactButton({
                                text = string.format("继续下一局 (第%d局)", nextRoundNum),
                                variant = "primary",
                                isCompact = isCompact,
                                height = isCompact and 30 or 36,
                                onClick = function()
                                    StartNextRoundNow()
                                end,
                            }),
                        }
                    },
                }
            }
        }
    }
end

-- ============================================================================
-- 界面构建：翡翠绒布牌桌主界面（全分辨率与移动端自适应）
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

    -- 1. 顶部黑金导航栏（固定单行紧凑高度，不随回合变化而换行）
    local deckText = "牌堆 " .. tostring(gameState_.deck:count()) .. "张"
    if gameState_.replenishCount > 0 then
        deckText = deckText .. "(补" .. tostring(gameState_.replenishCount) .. "副)"
    end

    local isHighMult = (gameState_.multiplier > 1)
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
                    text = gameState_:getSeriesProgressText() .. string.format(" · %d人桌", gameState_.playerCount),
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
                    text = "倍数 x" .. tostring(gameState_.multiplier),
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

    local topBar = UI.Panel {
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
                        height = isCompact and 26 or 30,
                        paddingHorizontal = isCompact and 8 or 12,
                        fontSize = isCompact and 11 or 12,
                        onClick = function()
                            SoundManager.toggleMute()
                            RequestRebuild()
                        end,
                    }),
                    CreateCompactButton({
                        text = "战绩",
                        variant = "info",
                        isCompact = true,
                        height = isCompact and 26 or 30,
                        paddingHorizontal = isCompact and 8 or 12,
                        fontSize = isCompact and 11 or 12,
                        onClick = function()
                            SoundManager.play("select")
                            showStatsModal_ = true
                            RequestRebuild()
                        end,
                    }),
                    CreateCompactButton({
                        text = "规则",
                        variant = "secondary",
                        isCompact = true,
                        height = isCompact and 26 or 30,
                        paddingHorizontal = isCompact and 8 or 12,
                        fontSize = isCompact and 11 or 12,
                        onClick = function()
                            SoundManager.play("select")
                            showRulesModal_ = true
                            RequestRebuild()
                        end,
                    }),
                    CreateCompactButton({
                        text = isCompact and "大厅" or "保存回大厅",
                        variant = "secondary",
                        isCompact = true,
                        height = isCompact and 26 or 30,
                        paddingHorizontal = isCompact and 8 or 12,
                        fontSize = isCompact and 11 or 12,
                        onClick = function()
                            SoundManager.play("select")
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

    -- 3. 桌面中央出牌舞台（设置 flexGrow = 1, flexShrink = 1, minHeight = 0，确保永远不会把底部手牌挤出屏幕）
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
        local isBombPlay = (targetPattern and targetPattern.isBomb) or false
        local stageBg, stageBorder, stageBorderW = VfxManager.getStageStyle(isBombPlay)
        local playTitle = isBombPlay
            and (gameState_.tablePlay.playerName .. " 打出炸弹：【" .. gameState_.tablePlay.pattern.description .. "】")
            or (gameState_.tablePlay.playerName .. " 打出：【" .. gameState_.tablePlay.pattern.description .. "】")

        centerPlayPanel = UI.Panel {
            alignItems = "center",
            flexShrink = 1,
            gap = isShort and 2 or (isCompact and 4 or 6),
            paddingHorizontal = isCompact and 14 or 24,
            paddingVertical = isShort and 4 or (isCompact and 6 or 10),
            backgroundColor = stageBg,
            borderRadius = isCompact and 12 or 18,
            borderWidth = stageBorderW,
            borderColor = stageBorder,
            children = {
                UI.Label {
                    text = playTitle,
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
                    fontColor = isBombPlay and { 253, 224, 71, 255 } or { 167, 243, 208, 255 },
                },
            }
        }
    elseif gameState_.lastAutoDrawEvent then
        local ev = gameState_.lastAutoDrawEvent
        local drawNotice = (ev.playerIdx == 1)
            and string.format("一圈无人接牌，已自动为你摸牌补充【%s】，请自由出任意牌型", ev.cardName)
            or string.format("一圈无人接牌，%s 已自动摸牌补充 1 张手牌，准备出牌...", ev.playerName)
        centerPlayPanel = UI.Panel {
            alignItems = "center",
            justifyContent = "center",
            flexShrink = 1,
            paddingHorizontal = isCompact and 14 or 22,
            paddingVertical = isCompact and 8 or 14,
            backgroundColor = { 15, 58, 42, 228 },
            borderRadius = isCompact and 12 or 18,
            borderWidth = 1.5,
            borderColor = { 218, 165, 32, 190 },
            children = {
                UI.Label {
                    text = drawNotice,
                    fontSize = isCompact and 12 or 14,
                    flexShrink = 1,
                    fontColor = { 254, 240, 138, 255 },
                },
            }
        }
    else
        centerPlayPanel = UI.Panel {
            alignItems = "center",
            justifyContent = "center",
            flexShrink = 1,
            gap = 3,
            paddingHorizontal = isCompact and 16 or 28,
            paddingVertical = isCompact and 8 or 14,
            backgroundColor = { 10, 42, 31, 188 },
            borderRadius = isCompact and 12 or 18,
            borderWidth = 1.2,
            borderColor = { 218, 165, 32, 95 },
            children = {
                UI.Label {
                    text = "干 瞪 眼  ·  自由领出回合",
                    fontSize = isCompact and 12 or 14,
                    flexShrink = 1,
                    fontColor = { 245, 208, 97, 235 },
                },
                UI.Label {
                    text = "桌面暂无待压牌 — 当前行动者可自由打出单张 / 对子 / 顺子 / 连对 / 炸弹",
                    fontSize = isCompact and 10 or 12,
                    flexShrink = 1,
                    fontColor = { 167, 243, 208, 210 },
                },
            }
        }
    end

    local centerChildren = {
        -- 实时战况播报横幅
        UI.Panel {
            paddingHorizontal = isCompact and 12 or 18,
            paddingVertical = isCompact and 3 or 5,
            backgroundColor = { 9, 20, 32, 228 },
            borderRadius = 16,
            borderWidth = 1,
            borderColor = { 218, 165, 32, 90 },
            flexShrink = 1,
            children = {
                UI.Label {
                    text = gameState_.statusMessage or "",
                    fontSize = isCompact and 11 or 13,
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
            backgroundColor = { 165, 28, 36, 242 },
            borderRadius = 8,
            borderWidth = 1,
            borderColor = { 252, 165, 165, 200 },
            flexShrink = 1,
            children = {
                UI.Label {
                    text = feedbackMsg_,
                    fontSize = isCompact and 11 or 12,
                    flexShrink = 1,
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

    -- 4. 底部真人玩家操作台与手牌托盘（固定高度三层分区 + 单行自适应手牌，轮到玩家出牌时绝不换行或掉出屏幕）
    local isAutoTrust = (isPlaying and gameState_:isPlayerAutoTrust(1))
    local selectedCards = human:getSelectedCards()
    local selectionPreviewText = isRoundOver and "本局已结束，可继续下一局"
        or (isHumanTurn and "轮到你出牌：请点击下方手牌选牌" or "等待对手行动（可点击手牌预选）")
    local selectionPreviewColor = isHumanTurn and { 245, 208, 97, 255 } or { 148, 163, 184, 255 }

    if isAutoTrust then
        local lastCard = human.hand[1]
        local canBeatLast = lastCard and CardPattern.canBeat({ lastCard }, targetPattern) or false
        if isHumanTurn then
            if canBeatLast then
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

    -- 固定高度的操作按钮行（无论 AI 回合还是玩家回合，高度完全一致，杜绝手牌位置跳动或下掉）
    local actionBarHeight = isCompact and 32 or 36
    local actionBarContent
    if isRoundOver then
        actionBarContent = {
            CreateCompactButton({
                id = "btn_view_settle",
                text = "查看本局结算",
                variant = "info",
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
            variant = "info",
            isCompact = isCompact,
            height = actionBarHeight,
            onClick = function()
                SoundManager.play("select", 0.9, 0.65)
                human:clearSelection()
                feedbackMsg_ = ""
                RequestRebuild()
            end,
        }))

        table.insert(actionBarContent, CreateCompactButton({
            id = "btn_hint",
            text = "提示",
            variant = "warning",
            isCompact = isCompact,
            height = actionBarHeight,
            onClick = function()
                local ok, msg = gameState_:triggerHint()
                if not ok then
                    ShowFeedback(msg)
                else
                    SoundManager.play("select", 1.15, 0.72)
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
            paddingHorizontal = isCompact and 18 or 24,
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
                paddingHorizontal = 16,
                backgroundColor = { 11, 24, 38, 220 },
                borderRadius = 8,
                borderWidth = 1,
                borderColor = { 218, 165, 32, 125 },
                justifyContent = "center",
                alignItems = "center",
                flexShrink = 1,
                children = {
                    UI.Label {
                        text = turnPlayer and ("正在等待 " .. turnPlayer.name .. " 思考出牌...") or "本局已结束",
                        fontSize = isCompact and 12 or 13,
                        flexShrink = 1,
                        fontColor = { 245, 208, 97, 255 },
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
    local availHandW = math.max(240, vp.width - (isCompact and 20 or 36))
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
                    SoundManager.play("select")
                    human:toggleSelectCard(cid)
                    RequestRebuild()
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
    if human.isDealer then
        table.insert(playerStatusLeftChildren, UI.Panel {
            paddingHorizontal = 5,
            paddingVertical = 1,
            backgroundColor = { 218, 165, 32, 255 },
            borderRadius = 4,
            flexShrink = 0,
            children = {
                UI.Label {
                    text = "庄",
                    fontSize = isCompact and 9 or 10,
                    fontColor = { 15, 23, 42, 255 },
                }
            }
        })
    end
    if isAutoTrust then
        table.insert(playerStatusLeftChildren, UI.Panel {
            id = "badge_auto_trust",
            paddingHorizontal = 6,
            paddingVertical = 1,
            backgroundColor = { 14, 116, 144, 240 },
            borderRadius = 4,
            borderWidth = 1,
            borderColor = { 56, 189, 248, 220 },
            flexShrink = 0,
            children = {
                UI.Label {
                    text = "自动托管",
                    fontSize = isCompact and 9 or 10,
                    fontColor = { 224, 242, 254, 255 },
                }
            }
        })
    end
    table.insert(playerStatusLeftChildren, UI.Label {
        text = string.format("积分 %d   |   手牌 %d张", human.score, human:getHandCount()),
        fontSize = isCompact and 11 or 12,
        flexShrink = 1,
        fontColor = { 234, 214, 152, 235 },
    })

    local bottomArea = UI.Panel {
        id = "bottom_area",
        width = "100%",
        flexShrink = 0,
        paddingHorizontal = isCompact and 8 or 16,
        paddingVertical = isCompact and 5 or 7,
        backgroundColor = { 7, 22, 17, 248 },
        borderWidth = 1,
        borderColor = { 218, 165, 32, 85 },
        alignItems = "center",
        gap = isCompact and 3 or 5,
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
            -- 第三行：单行自适应丝绒手牌托盘（flexWrap = "no-wrap"，固定高度，绝不掉出屏幕）
            UI.Panel {
                id = "hand_cards_row",
                width = "100%",
                height = handRowHeight,
                flexShrink = 0,
                backgroundColor = { 5, 16, 12, 180 },
                borderRadius = isCompact and 8 or 12,
                borderWidth = 1,
                borderColor = { 218, 165, 32, 55 },
                paddingHorizontal = 4,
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

    local seriesOverModal = BuildSeriesOverModal()
    if seriesOverModal then
        table.insert(rootChildren, seriesOverModal)
    end

    local statsModal = BuildStatsModal()
    if statsModal then
        table.insert(rootChildren, statsModal)
    end

    local resetConfirmModal = BuildResetConfirmModal()
    if resetConfirmModal then
        table.insert(rootChildren, resetConfirmModal)
    end

    local vfxOverlay = VfxManager.buildOverlayWidget(vp)
    if vfxOverlay then
        table.insert(rootChildren, vfxOverlay)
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
        backgroundColor = { 12, 48, 36, 255 }, -- 深翡翠丝绒牌桌色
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
    soundManager = SoundManager,
    vfxManager = VfxManager,
}

function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()

    -- 0. 检测移动端旋转屏幕或视口尺寸变化，实时自适应重排
    local vp = GetViewportMetrics()
    if math.abs(vp.width - lastViewportW_) > 1 or math.abs(vp.height - lastViewportH_) > 1 then
        uiDirty_ = true
    end

    -- 0.5 驱动视觉特效动画帧更新
    if VfxManager.update(dt) then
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
            elseif current and not current.isAI and gameState_:isPlayerAutoTrust(1) then
                -- 只剩最后一张牌时，自动托管（能压则自动打出获胜，不能压则自动选择不出）
                aiTimer_ = aiTimer_ + dt
                if aiTimer_ >= LAST_CARD_AUTO_DELAY then
                    aiTimer_ = 0
                    gameState_:executeLastCardAutoTurn(1)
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

    -- 出牌阶段快捷键：空格出牌，H 提示，P 不出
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
