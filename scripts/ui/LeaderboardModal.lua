-- scripts/ui/LeaderboardModal.lua
-- 干瞪眼全场选手积分排行榜弹窗组件：实时按积分降序排序，记录全场选手数据

local UI = require("urhox-libs/UI")
local UICommon = require("ui/UICommon")

local CreateCompactButton = UICommon.createCompactButton
local GetViewportMetrics = UICommon.getViewportMetrics

local LeaderboardModal = {}

-- 构建全场排行榜选手条目列表（供独立弹窗与战绩标签页共享调用）
function LeaderboardModal.buildLeaderboardRows(stats, isCompact)
    local list = stats and stats:getLeaderboardList() or {}
    local rankRows = {}
    local rankMedals = { "【冠军 1】", "【亚军 2】", "【季军 3】" }
    local rankBorders = {
        { 245, 208, 97, 240 },  -- 金
        { 203, 213, 225, 220 }, -- 银
        { 217, 119, 6, 220 },   -- 铜
    }
    local rankBgs = {
        { 32, 46, 28, 235 },
        { 24, 34, 48, 235 },
        { 36, 28, 24, 235 },
    }

    for _, item in ipairs(list) do
        local r = item.rank or 1
        local isHuman = not item.isAI
        local borderCol = rankBorders[r] or (isHuman and { 34, 197, 94, 200 } or { 71, 85, 105, 140 })
        local bgCol = rankBgs[r] or (isHuman and { 16, 40, 32, 225 } or { 15, 23, 36, 215 })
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
            borderWidth = 1.2,
            borderColor = borderCol,
            children = {
                UI.Panel {
                    flexDirection = "row",
                    alignItems = "center",
                    gap = isCompact and 6 or 10,
                    children = {
                        UI.Label {
                            text = medalText,
                            fontSize = isCompact and 11 or 13,
                            fontColor = rankBorders[r] or { 203, 213, 225, 255 },
                        },
                        UI.Label {
                            text = item.name,
                            fontSize = isCompact and 12 or 14,
                            fontColor = isHuman and { 254, 240, 138, 255 } or { 241, 245, 249, 255 },
                        },
                        UI.Panel {
                            paddingHorizontal = 5,
                            paddingVertical = 1,
                            backgroundColor = isHuman and { 16, 185, 129, 200 } or { 56, 189, 248, 140 },
                            borderRadius = 4,
                            children = {
                                UI.Label {
                                    text = isHuman and "真人选手" or "AI牌友",
                                    fontSize = 9,
                                    fontColor = { 255, 255, 255, 255 },
                                }
                            }
                        }
                    }
                },
                UI.Panel {
                    flexDirection = "row",
                    alignItems = "center",
                    gap = isCompact and 8 or 14,
                    children = {
                        UI.Label {
                            text = string.format("%d战%d胜 (%s)", item.rounds, item.wins, item.winRateText),
                            fontSize = isCompact and 10 or 12,
                            fontColor = { 148, 163, 184, 255 },
                        },
                        UI.Label {
                            text = string.format("%d 分", item.score),
                            fontSize = isCompact and 13 or 15,
                            fontColor = { 253, 224, 71, 255 },
                        },
                    }
                }
            }
        })
    end
    return rankRows
end

-- 构建独立全场排行榜弹窗
function LeaderboardModal.build(context)
    if not context.showLeaderboardModal then
        return nil
    end

    local vp = GetViewportMetrics()
    local isCompact = vp.isCompact
    local stats = context.gameState.statsManager
    local rankRows = LeaderboardModal.buildLeaderboardRows(stats, isCompact)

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
                maxWidth = 640,
                padding = isCompact and 12 or 20,
                gap = isCompact and 8 or 12,
                backgroundColor = { 11, 24, 38, 252 },
                borderRadius = 16,
                borderWidth = 1.8,
                borderColor = { 218, 165, 32, 220 },
                alignItems = "center",
                children = {
                    UI.Panel {
                        alignItems = "center",
                        gap = 2,
                        children = {
                            UI.Label {
                                text = "干瞪眼 · 全场积分排行榜",
                                fontSize = isCompact and 16 or 19,
                                fontColor = { 245, 208, 97, 255 },
                            },
                            UI.Label {
                                text = "所有选手参与对局数据实时记录 · 按照当前累计积分从高到低排列",
                                fontSize = isCompact and 10 or 12,
                                fontColor = { 148, 163, 184, 230 },
                            },
                        }
                    },
                    UI.Panel {
                        width = "100%",
                        gap = isCompact and 5 or 7,
                        children = rankRows,
                    },
                    UI.Panel {
                        flexDirection = "row",
                        gap = 12,
                        marginTop = 4,
                        children = {
                            CreateCompactButton({
                                text = "查看详细技术统计",
                                variant = "info",
                                isCompact = isCompact,
                                height = isCompact and 30 or 34,
                                paddingHorizontal = 16,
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
                                height = isCompact and 30 or 34,
                                paddingHorizontal = 20,
                                onClick = function()
                                    context.showLeaderboardModal = false
                                    context.requestRebuild()
                                end,
                            }),
                        }
                    }
                }
            }
        }
    }
end

return LeaderboardModal
