-- scripts/audio/SoundManager.lua
-- 干瞪眼程序化 PCM 音效合成与播放管理器
-- 直接在内存中合成 16-bit PCM 音效，无需外部音频文件，支持一键静音切换与无头环境自动兼容

local CardPattern = require("core/CardPattern")

local SoundManager = {}

local SAMPLE_RATE = 22050
local TWO_PI = math.pi * 2

local isInitialized_ = false
local isMuted_ = false
local soundBank_ = {}
local soundScene_ = nil
local soundSources_ = {}
local nextSourceIdx_ = 1
local MAX_SOURCES = 6
local playHistory_ = {} -- 供自动化测试校验触发记录

-- 限幅并转换为 16-bit 有符号整数 (-32767 ~ 32767)
local function toSample16(val)
    if val > 1.0 then val = 1.0 elseif val < -1.0 then val = -1.0 end
    return math.floor(val * 32000)
end

-- 根据采样函数生成 UrhoX Sound 资源
local function buildSound(durationSec, generatorFn)
    local totalSamples = math.max(64, math.floor(durationSec * SAMPLE_RATE))
    local ok, soundOrErr = pcall(function()
        if not Sound or not VectorBuffer then
            return nil
        end
        local vb = VectorBuffer.new()
        for i = 0, totalSamples - 1 do
            local t = i / SAMPLE_RATE
            local progress = i / totalSamples
            local amp = generatorFn(t, progress, i) or 0
            vb:WriteShort(toSample16(amp))
        end
        vb:Seek(0)
        local snd = Sound.new()
        snd:LoadRaw(vb)
        snd:SetFormat(SAMPLE_RATE, true, false)
        snd:SetLooped(false)
        return snd
    end)
    if ok then
        return soundOrErr
    end
    return nil
end

-- 包络辅助函数：快速起音 + 指数衰减
local function envAD(progress, attackRatio, decayPower)
    attackRatio = attackRatio or 0.06
    decayPower = decayPower or 2.0
    if progress < attackRatio then
        return progress / attackRatio
    end
    local rem = 1.0 - ((progress - attackRatio) / (1.0 - attackRatio))
    if rem <= 0 then return 0 end
    return rem ^ decayPower
end

-- 合成全套干瞪眼牌桌音效
local function synthesizeAllSounds()
    -- 1. 选牌轻击音 (select): 清脆短促纸牌点击声
    soundBank_.select = buildSound(0.055, function(t, p)
        local env = envAD(p, 0.04, 3.0)
        local tone = math.sin(TWO_PI * (920 - 380 * p) * t) * 0.55
        local click = (math.random() * 2 - 1) * (1 - p) ^ 4 * 0.35
        return (tone + click) * env * 0.55
    end)

    -- 2. 普通出牌声 (play_normal): 纸牌滑出 + 桌面沉稳落声
    soundBank_.play_normal = buildSound(0.11, function(t, p)
        local env = envAD(p, 0.05, 2.2)
        local body = math.sin(TWO_PI * (340 - 190 * p) * t) * 0.65
        local snap = math.sin(TWO_PI * 1180 * t) * ((1 - p) ^ 4) * 0.30
        local brush = (math.random() * 2 - 1) * envAD(p, 0.08, 3.2) * 0.28
        return (body + snap + brush) * env * 0.72
    end)

    -- 3. 王牌 2 / 对2 通压声 (play_2): 出牌声 + 明亮双音金属泛音
    soundBank_.play_2 = buildSound(0.24, function(t, p)
        local env = envAD(p, 0.04, 1.8)
        local f1 = (p < 0.38) and 587.33 or 880.0 -- D5 -> A5
        local f2 = f1 * 1.5
        local chime = (math.sin(TWO_PI * f1 * t) * 0.55 + math.sin(TWO_PI * f2 * t) * 0.30)
        local snap = (math.random() * 2 - 1) * ((1 - p) ^ 5) * 0.25
        return (chime + snap) * env * 0.75
    end)

    -- 4. 顺子 / 连对出牌声 (play_combo): 级进上行轻快琶音
    soundBank_.play_combo = buildSound(0.28, function(t, p)
        local notes = { 523.25, 659.25, 783.99, 1046.50 } -- C5, E5, G5, C6
        local idx = math.min(#notes, math.floor(p * #notes) + 1)
        local localP = (p * #notes) - (idx - 1)
        local noteEnv = envAD(localP, 0.08, 1.6)
        local f = notes[idx]
        local wave = math.sin(TWO_PI * f * t) * 0.6 + math.sin(TWO_PI * f * 2 * t) * 0.2
        return wave * noteEnv * 0.70
    end)

    -- 5. 自动摸牌 / 补牌声 (draw): 柔和上滑抽牌音
    soundBank_.draw = buildSound(0.14, function(t, p)
        local env = envAD(p, 0.10, 2.0)
        local f = 380 + 320 * p
        local slide = math.sin(TWO_PI * f * t) * 0.45
        local paper = (math.random() * 2 - 1) * envAD(p, 0.15, 2.4) * 0.25
        return (slide + paper) * env * 0.62
    end)

    -- 6. 不出 / 过牌声 (pass): 低沉木质双短音
    soundBank_.pass = buildSound(0.14, function(t, p)
        local f = (p < 0.5) and 293.66 or 220.0 -- D4 -> A3
        local localP = (p < 0.5) and (p * 2) or ((p - 0.5) * 2)
        local env = envAD(localP, 0.06, 2.4)
        return math.sin(TWO_PI * f * t) * env * 0.52
    end)

    -- 7. 三炸音效 (bomb_3): 低频重击 + 爆破声 + 2倍威慑和弦
    soundBank_.bomb_3 = buildSound(0.42, function(t, p)
        local env = envAD(p, 0.03, 1.5)
        local sub = math.sin(TWO_PI * (150 - 95 * p) * t) * 0.65
        local chord = (math.sin(TWO_PI * 220 * t) + math.sin(TWO_PI * 277.18 * t) + math.sin(TWO_PI * 329.63 * t)) * 0.22
        local burst = (math.random() * 2 - 1) * ((1 - p) ^ 2.5) * 0.42
        return (sub + chord + burst) * env * 0.85
    end)

    -- 8. 四炸音效 (bomb_4): 深沉双层轰鸣 + 强力冲击和弦
    soundBank_.bomb_4 = buildSound(0.55, function(t, p)
        local env = envAD(p, 0.02, 1.35)
        local sub = math.sin(TWO_PI * (180 - 125 * p) * t) * 0.70
        local punch = math.sin(TWO_PI * (90 - 45 * p) * t) * 0.50
        local chord = (math.sin(TWO_PI * 261.63 * t) + math.sin(TWO_PI * 329.63 * t) + math.sin(TWO_PI * 392.00 * t)) * 0.24
        local burst = (math.random() * 2 - 1) * ((1 - p) ^ 2.0) * 0.48
        return (sub + punch + chord + burst) * env * 0.90
    end)

    -- 9. 王炸音效 (rocket): 能量蓄力升调 + 震撼轰鸣 + 辉煌和弦
    soundBank_.rocket = buildSound(0.72, function(t, p)
        local env = envAD(p, 0.02, 1.2)
        if p < 0.28 then
            -- 前段：高速升调蓄力
            local rp = p / 0.28
            local sweepF = 260 + 980 * (rp * rp)
            return (math.sin(TWO_PI * sweepF * t) * 0.65 + (math.random() * 2 - 1) * 0.25) * env * 0.88
        else
            -- 后段：双王轰鸣 + 辉煌大三和弦
            local bp = (p - 0.28) / 0.72
            local sub = math.sin(TWO_PI * (190 - 135 * bp) * t) * 0.68
            local chord = (
                math.sin(TWO_PI * 523.25 * t) +
                math.sin(TWO_PI * 659.25 * t) +
                math.sin(TWO_PI * 783.99 * t) +
                math.sin(TWO_PI * 1046.50 * t)
            ) * 0.22
            local roar = (math.random() * 2 - 1) * ((1 - bp) ^ 2.2) * 0.45
            return (sub + chord + roar) * env * 0.92
        end
    end)

    -- 10. 春天 4 倍特效音 (spring): 华丽上行号角琶音
    soundBank_.spring = buildSound(0.62, function(t, p)
        local notes = { 523.25, 659.25, 783.99, 987.77, 1046.50 } -- C5, E5, G5, B5, C6
        local idx = math.min(#notes, math.floor(p * #notes) + 1)
        local localP = (p * #notes) - (idx - 1)
        local env = (idx == #notes) and envAD(localP, 0.05, 1.1) or envAD(localP, 0.06, 1.7)
        local f = notes[idx]
        local wave = math.sin(TWO_PI * f * t) * 0.58
            + math.sin(TWO_PI * (f * 1.5) * t) * 0.22
            + math.sin(TWO_PI * (f * 2.0) * t) * 0.15
        return wave * env * 0.82
    end)

    -- 11. 全关翻倍特效音 (shutout): 重锤封锁 + 警示双音
    soundBank_.shutout = buildSound(0.45, function(t, p)
        local f = (p < 0.45) and 440.0 or 349.23 -- A4 -> F4
        local env = envAD(p, 0.03, 1.5)
        local sub = math.sin(TWO_PI * (140 - 70 * p) * t) * 0.50
        local bell = math.sin(TWO_PI * f * t) * 0.45 + math.sin(TWO_PI * f * 2 * t) * 0.20
        return (sub + bell) * env * 0.80
    end)

    -- 12. 留王翻倍特效音 (joker_penalty): 戏剧性悬疑八度跳跃音
    soundBank_.joker_penalty = buildSound(0.40, function(t, p)
        local f = (p < 0.4) and 392.00 or 783.99 -- G4 -> G5
        local env = envAD(p, 0.04, 1.6)
        return (math.sin(TWO_PI * f * t) * 0.55 + math.sin(TWO_PI * (f * 1.25) * t) * 0.30) * env * 0.78
    end)

    -- 13. 单局获胜音 (win): 凯旋三和弦
    soundBank_.win = buildSound(0.52, function(t, p)
        local notes = { 523.25, 659.25, 783.99, 1046.50 }
        local idx = math.min(#notes, math.floor(p * #notes) + 1)
        local localP = (p * #notes) - (idx - 1)
        local env = envAD(localP, 0.05, 1.3)
        local f = notes[idx]
        return (math.sin(TWO_PI * f * t) * 0.65 + math.sin(TWO_PI * f * 2 * t) * 0.25) * env * 0.78
    end)

    -- 14. 单局惜败音 (lose): 柔和下行收尾音
    soundBank_.lose = buildSound(0.44, function(t, p)
        local notes = { 440.00, 392.00, 329.63 }
        local idx = math.min(#notes, math.floor(p * #notes) + 1)
        local localP = (p * #notes) - (idx - 1)
        local env = envAD(localP, 0.06, 1.6)
        local f = notes[idx]
        return math.sin(TWO_PI * f * t) * env * 0.60
    end)

    -- 15. 倒计时打点音 (tick): 短促清脆木质打点声，用于最后5秒警示
    soundBank_.tick = buildSound(0.045, function(t, p)
        local env = envAD(p, 0.02, 3.5)
        local tone = math.sin(TWO_PI * 1150 * t) * 0.65
        local click = (math.random() * 2 - 1) * ((1 - p) ^ 5) * 0.35
        return (tone + click) * env * 0.60
    end)
end

-- 初始化音频节点池与合成音源
function SoundManager.init()
    if isInitialized_ then
        return
    end
    isInitialized_ = true

    synthesizeAllSounds()

    pcall(function()
        if Scene then
            soundScene_ = Scene.new()
            for i = 1, MAX_SOURCES do
                local node = soundScene_:CreateChild("SfxSource_" .. tostring(i))
                local src = node:CreateComponent("SoundSource")
                if src then
                    table.insert(soundSources_, src)
                end
            end
        end
    end)
end

-- 播放指定名称的音效
function SoundManager.play(soundName, pitchMultiplier, gain)
    if not isInitialized_ then
        SoundManager.init()
    end

    -- 记录最近触发的音效名称（便于单元测试断言）
    table.insert(playHistory_, {
        name = soundName,
        muted = isMuted_,
    })
    if #playHistory_ > 32 then
        table.remove(playHistory_, 1)
    end

    if isMuted_ then
        return false
    end

    local snd = soundBank_[soundName]
    if not snd or #soundSources_ == 0 then
        return false
    end

    local src = soundSources_[nextSourceIdx_]
    nextSourceIdx_ = (nextSourceIdx_ % #soundSources_) + 1

    local playGain = gain or 0.85
    local ok = pcall(function()
        if pitchMultiplier and pitchMultiplier ~= 1.0 then
            local freq = snd:GetFrequency() * pitchMultiplier
            src:Play(snd, freq, playGain)
        else
            src:Play(snd, 0, playGain)
        end
    end)
    return ok
end

-- 根据打出的牌型智能播放对应音效
function SoundManager.playForCardPattern(pattern)
    if not pattern then
        return SoundManager.play("play_normal")
    end

    if pattern.type == CardPattern.Type.ROCKET or pattern.type == "ROCKET" then
        return SoundManager.play("rocket", 1.0, 0.98)
    elseif pattern.type == CardPattern.Type.BOMB_4 or pattern.type == "BOMB_4" then
        return SoundManager.play("bomb_4", 1.0, 0.94)
    elseif pattern.type == CardPattern.Type.BOMB_3 or pattern.type == "BOMB_3" then
        return SoundManager.play("bomb_3", 1.0, 0.90)
    elseif pattern.type == CardPattern.Type.STRAIGHT
        or pattern.type == CardPattern.Type.CONSECUTIVE_PAIRS
        or pattern.type == "STRAIGHT"
        or pattern.type == "CONSECUTIVE_PAIRS" then
        return SoundManager.play("play_combo", 1.0, 0.85)
    elseif pattern.mainRank == 15 then
        -- 单张 2 或对 2 王牌通压
        return SoundManager.play("play_2", 1.0, 0.88)
    else
        -- 普通单张或对子，根据点数微调音高更有层次感
        local pitch = 0.92 + math.min(14, math.max(3, pattern.mainRank or 6)) * 0.015
        return SoundManager.play("play_normal", pitch, 0.80)
    end
end

-- 根据单局结算结果播放音效
function SoundManager.playForRoundOver(info)
    if not info then return end
    if info.isSpring then
        SoundManager.play("spring", 1.0, 0.95)
    elseif info.hasClosed then
        SoundManager.play("shutout", 1.0, 0.90)
    elseif info.hasJokerPenalty then
        SoundManager.play("joker_penalty", 1.0, 0.88)
    elseif info.winnerIdx == 1 then
        SoundManager.play("win", 1.0, 0.88)
    else
        SoundManager.play("lose", 1.0, 0.75)
    end
end

function SoundManager.toggleMute()
    isMuted_ = not isMuted_
    if not isMuted_ then
        SoundManager.play("select", 1.05, 0.7)
    end
    return isMuted_
end

function SoundManager.setMuted(muted)
    isMuted_ = (muted == true)
end

function SoundManager.isMuted()
    return isMuted_
end

function SoundManager.getPlayHistory()
    return playHistory_
end

function SoundManager.clearPlayHistory()
    playHistory_ = {}
end

return SoundManager
