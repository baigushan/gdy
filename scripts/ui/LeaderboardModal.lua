-- scripts/ui/LeaderboardModal.lua
-- 干瞪眼全服玩家积分排行榜弹窗组件：全服玩家天梯排行，支持玩家自定义名称，AI电脑不计入榜单

local UI = require("urhox-libs/UI")
local UICommon = require("ui/UICommon")

local CreateCompactButton = UICommon.createCompactButton
local GetViewportMetrics = UICommon.getViewportMetrics

local LeaderboardModal = {}

-- 构建全服排行榜玩家条目列表（供独立弹窗与战绩标签页共享调用）
function LeaderboardModal.buildLeaderboardRows(stats, isCompact, currentPlayerName)
    local list = {}
    if stats and stats.getLeaderboardList then
        list = stats:getLeaderboardList(currentPlayerName)
    end

    local rankRows = {}
    local rankMedals = { "【冠军 1】", "【亚军 2】", "【季军 3】" }
    local rankBorders = {
        { 245, 208, 97, 240 },  -- 金
        { 203, 213, 225, 220 }, -- 银
        { 217, 119, 6, 220 },   -- 铜
    }
    local rankBgs = {
        { 34, 48, 26, 240 },
        { 24, 34, 48, 235 },
        { 36, 28, 24, 235 },
    }

    for _, item in ipairs(list) do
        local r = item.rank or 1
        local isMe = item.isMe == true
        local borderCol = isMe and { 234, 179, 8, 240 } or (rankBorders[r] or { 71, 85, 105, 140 })
        local bgCol = isMe and { 20, 50, 36, 245 } or (rankBgs[r] or { 15, 23, 36, 215 })
        local medalText = rankMedals[r] or string.format("【第 %d 名】", r)

        table.insert(rankRows, UI.Panel {
            width = "100%",
            flexDirection = "row",
            justifyContent = "space-between",
            alignItems = "center",
            paddingHorizontal = isCompact and 8 or 14,
            paddingVertical = isCompact and 5 or 7,
            backgroundColor = bgCol,
            borderRadius = 8,
            borderWidth = isMe and 1.8 or 1.2,
            borderColor = borderCol,
            children = {
                UI.Panel {
                    flexDirection = "row",
                    alignItems = "center",
                    flexShrink = 1,
                    gap = isCompact and 4 or 8,
                    children = {
                        UI.Label {
                            text = medalText,
                            fontSize = isCompact and 11 or 13,
                            fontColor = rankBorders[r] or { 203, 213, 225, 255 },
                        },
                        UI.Label {
                            text = item.name,
                            fontSize = isCompact and 11 or 14,
                            flexShrink = 1,
                            fontColor = isMe and { 254, 240, 138, 255 } or { 241, 245, 249, 255 },
                        },
                        UI.Panel {
                            paddingHorizontal = 4,
                            paddingVertical = 1,
                            backgroundColor = isMe and { 234, 179, 8, 220 } or { 56, 189, 248, 160 },
                            borderRadius = 4,
                            children = {
                                UI.Label {
                                    text = isMe and "我" or "全服",
                                    fontSize = 9,
                                    fontColor = isMe and { 15, 23, 42, 255 } or { 255, 255, 255, 255 },
                                }
                            }
                        }
                    }
                },
                UI.Panel {
                    flexDirection = "row",
                    alignItems = "center",
                    gap = isCompact and 6 or 12,
                    children = {
                        UI.Label {
                            text = string.format("%d胜 (%s)", item.wins, item.winRateText),
                            fontSize = isCompact and 10 or 12,
                            fontColor = { 148, 163, 184, 255 },
                        },
                        UI.Label {
                            text = string.format("%d 分", item.score),
                            fontSize = isCompact and 12 or 15,
                            fontColor = { 253, 224, 71, 255 },
                        },
                    }
                }
            }
        })
    end

    if #rankRows == 0 then
        table.insert(rankRows, UI.Panel {
            width = "100%",
            padding = 16,
            justifyContent = "center",
            alignItems = "center",
            children = {
                UI.Label {
                    text = "全服暂无其他玩家数据，正在连接 TapTap 官方云端排行榜...",
                    fontSize = isCompact and 11 or 12,
                    fontColor = { 148, 163, 184, 255 },
                }
            }
        })
    end

    return rankRows
end

-- 构建独立全服排行榜弹窗
function LeaderboardModal.build(context)
    if not context.showLeaderboardModal then
        return nil
    end

    local vp = GetViewportMetrics()
    local isCompact = vp.isCompact
    local isShort = vp.isShort
    local gs = context.gameState
    local customName = gs and gs.customPlayerName or "牌圣玩家"
    local stats = gs and gs.statsManager

    local rankList, myRankInfo = {}, { rank = 1, total = 1, score = 1000 }
    if stats and stats.getLeaderboardList then
        rankList, myRankInfo = stats:getLeaderboardList(customName)
    end
    local rankRows = LeaderboardModal.buildLeaderboardRows(stats, isCompact, customName)

    local dialogCard = UI.Panel {
        width = "94%",
        maxWidth = 660,
        maxHeight = isShort and "94%" or "90%",
        padding = isCompact and 10 or 18,
        gap = isShort and 5 or (isCompact and 7 or 10),
        backgroundColor = { 11, 24, 38, 252 },
        borderRadius = 16,
        borderWidth = 1.8,
        borderColor = { 218, 165, 32, 220 },
        alignItems = "center",
        children = {
            -- 标题区
            UI.Panel {
                alignItems = "center",
                gap = 2,
                children = {
                    UI.Label {
                        text = "干瞪眼 · 全服玩家积分风云榜",
                        fontSize = isCompact and 16 or 19,
                        fontColor = { 245, 208, 97, 255 },
                    },
                    UI.Label {
                        text = "全服真实玩家实时天梯排行 · 仅真实玩家参与 · 联网实时同步 · 绝无虚假数据",
                        fontSize = isCompact and 10 or 12,
                        fontColor = { 148, 163, 184, 230 },
                    },
                }
            },

            -- 我的个人天梯段位卡片（支持自定义改名）
            UI.Panel {
                width = "100%",
                flexDirection = "row",
                justifyContent = "space-between",
                alignItems = "center",
                paddingHorizontal = isCompact and 8 or 14,
                paddingVertical = isCompact and 5 or 8,
                backgroundColor = { 14, 40, 28, 230 },
                borderRadius = 10,
                borderWidth = 1.2,
                borderColor = { 234, 179, 8, 180 },
                children = {
                    UI.Panel {
                        gap = 2,
                        flexShrink = 1,
                        children = {
                            UI.Label {
                                text = string.format("我的全服排位: 【第 %d 名】 (共 %d 位全服玩家)", myRankInfo.rank or 1, myRankInfo.total or 1),
                                fontSize = isCompact and 11 or 13,
                                flexShrink = 1,
                                fontColor = { 254, 240, 138, 255 },
                            },
                            UI.Label {
                                text = string.format("昵称:【%s】  积分:%d分  战绩:%d胜",
                                    customName, myRankInfo.score or 1000, myRankInfo.wins or 0),
                                fontSize = isCompact and 10 or 11,
                                flexShrink = 1,
                                fontColor = { 203, 213, 225, 230 },
                            },
                        }
                    },
                    CreateCompactButton({
                        text = "修改名称",
                        variant = "warning",
                        isCompact = true,
                        height = isCompact and 28 or 30,
                        paddingHorizontal = isCompact and 8 or 12,
                        onClick = function()
                            context.showChangeNameModal = true
                            context.tempInputName = customName
                            context.nameErrorMsg = nil
                            context.requestRebuild()
                        end,
                    }),
                }
            },

            -- 滚动全服排行榜条目列表
            UI.Panel {
                width = "100%",
                maxHeight = isShort and 170 or (isCompact and 220 or 290),
                overflow = "scroll",
                gap = isCompact and 4 or 6,
                children = rankRows,
            },

            -- 底部操作按钮（移动端自适应折行，防止截断）
            UI.Panel {
                width = "100%",
                flexDirection = "row",
                flexWrap = "wrap",
                justifyContent = "center",
                gap = isCompact and 6 or 10,
                marginTop = 4,
                children = {
                    CreateCompactButton({
                        text = "刷新全服榜",
                        variant = "secondary",
                        isCompact = isCompact,
                        flex = vp.isNarrow and 1 or nil,
                        minWidth = vp.isNarrow and 100 or nil,
                        height = isCompact and 32 or 36,
                        paddingHorizontal = 12,
                        onClick = function()
                            if gs and gs.statsManager and gs.statsManager.fetchCloudLeaderboard then
                                gs.statsManager:fetchCloudLeaderboard(function()
                                    if context.showFeedback then
                                        context.showFeedback("全服真实排行榜已刷新！")
                                    end
                                    context.requestRebuild()
                                end)
                            end
                        end,
                    }),
                    CreateCompactButton({
                        text = "自定义名称",
                        variant = "warning",
                        isCompact = isCompact,
                        flex = vp.isNarrow and 1 or nil,
                        minWidth = vp.isNarrow and 100 or nil,
                        height = isCompact and 32 or 36,
                        paddingHorizontal = 12,
                        onClick = function()
                            context.showChangeNameModal = true
                            context.tempInputName = customName
                            context.nameErrorMsg = nil
                            context.requestRebuild()
                        end,
                    }),
                    CreateCompactButton({
                        text = "技术统计",
                        variant = "info",
                        isCompact = isCompact,
                        flex = vp.isNarrow and 1 or nil,
                        minWidth = vp.isNarrow and 100 or nil,
                        height = isCompact and 32 or 36,
                        paddingHorizontal = 12,
                        onClick = function()
                            context.showLeaderboardModal = false
                            context.showStatsModal = true
                            context.statsModalTab = "career"
                            context.requestRebuild()
                        end,
                    }),
                    CreateCompactButton({
                        text = "关闭榜单",
                        variant = "primary",
                        isCompact = isCompact,
                        flex = vp.isNarrow and 1 or nil,
                        minWidth = vp.isNarrow and 100 or nil,
                        height = isCompact and 32 or 36,
                        paddingHorizontal = 16,
                        onClick = function()
                            context.showLeaderboardModal = false
                            context.requestRebuild()
                        end,
                    }),
                }
            }
        }
    }

    local safeDialog = UI.SafeAreaView {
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

    return UI.Panel {
        position = "absolute",
        top = 0,
        left = 0,
        right = 0,
        bottom = 0,
        backgroundColor = { 4, 12, 10, 225 },
        justifyContent = "center",
        alignItems = "center",
        pointerEvents = "auto",
        children = {
            safeDialog,
        }
    }
end

return LeaderboardModal
