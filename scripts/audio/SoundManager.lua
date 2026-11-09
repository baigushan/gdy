-- scripts/audio/SoundManager.lua
-- 干瞪眼音效系统管理器
-- 优先使用 assets/audio/ 真实 WAV 素材（通过 cache:GetResource 原生解码加载），
-- 同时内置内存 RIFF-WAV 程序化合成与 tolua++ 兼容音源池，支持一键静音与每帧生命周期更新。

local CardPattern = require("core/CardPattern")

local SoundManager = {}

local SAMPLE_RATE = 22050
local TWO_PI = math.pi * 2
local MAX_SOURCES = 8

local isInitialized_ = false
local isMuted_ = false
local soundBank_ = {}
local soundScene_ = nil
local soundSources_ = {}
local nextSourceIdx_ = 1
local playHistory_ = {} -- 记录最近播放历史（供测试断言）

-- 包络辅助函数：快速起音 + 指数衰减
local function envAD(progress, attackRatio, decayPower)
    attackRatio = attackRatio or 0.06
    decayPower = decayPower or 2.0
    if progress < attackRatio then
        return progress / math.max(0.001, attackRatio)
    end
    local rem = (1.0 - progress) / math.max(0.001, (1.0 - attackRatio))
    if rem <= 0 then return 0 end
    return rem ^ decayPower
end

-- 内置音效采样生成函数字典
local soundGenerators_ = {
    select = function(t, p)
        local env = envAD(p, 0.04, 3.0)
        local tone = math.sin(TWO_PI * (920 - 380 * p) * t) * 0.55
        local click = (math.random() * 2 - 1) * (1 - p) ^ 4 * 0.35
        return (tone + click) * env * 0.55
    end,

    play_normal = function(t, p)
        local env = envAD(p, 0.05, 2.2)
        local body = math.sin(TWO_PI * (340 - 190 * p) * t) * 0.65
        local snap = math.sin(TWO_PI * 1180 * t) * ((1 - p) ^ 4) * 0.30
        local brush = (math.random() * 2 - 1) * envAD(p, 0.08, 3.2) * 0.28
        return (body + snap + brush) * env * 0.72
    end,

    play_2 = function(t, p)
        local env = envAD(p, 0.04, 1.8)
        local f1 = (p < 0.38) and 587.33 or 880.0
        local f2 = f1 * 1.5
        local chime = (math.sin(TWO_PI * f1 * t) * 0.55 + math.sin(TWO_PI * f2 * t) * 0.30)
        local snap = (math.random() * 2 - 1) * ((1 - p) ^ 5) * 0.25
        return (chime + snap) * env * 0.75
    end,

    play_combo = function(t, p)
        local notes = { 523.25, 659.25, 783.99, 1046.50 }
        local idx = math.min(#notes, math.floor(p * #notes) + 1)
        local localP = (p * #notes) - (idx - 1)
        local noteEnv = envAD(localP, 0.08, 1.6)
        local f = notes[idx]
        local wave = math.sin(TWO_PI * f * t) * 0.6 + math.sin(TWO_PI * f * 2 * t) * 0.2
        return wave * noteEnv * 0.70
    end,

    draw = function(t, p)
        local env = envAD(p, 0.10, 2.0)
        local f = 380 + 320 * p
        local slide = math.sin(TWO_PI * f * t) * 0.45
        local paper = (math.random() * 2 - 1) * envAD(p, 0.15, 2.4) * 0.25
        return (slide + paper) * env * 0.62
    end,

    pass = function(t, p)
        local f = (p < 0.5) and 293.66 or 220.0
        local localP = (p < 0.5) and (p * 2) or ((p - 0.5) * 2)
        local env = envAD(localP, 0.06, 2.4)
        return math.sin(TWO_PI * f * t) * env * 0.52
    end,

    bomb_3 = function(t, p)
        local env = envAD(p, 0.03, 1.5)
        local sub = math.sin(TWO_PI * (150 - 95 * p) * t) * 0.65
        local chord = (math.sin(TWO_PI * 220 * t) + math.sin(TWO_PI * 277.18 * t) + math.sin(TWO_PI * 329.63 * t)) * 0.22
        local burst = (math.random() * 2 - 1) * ((1 - p) ^ 2.5) * 0.42
        return (sub + chord + burst) * env * 0.85
    end,

    bomb_4 = function(t, p)
        local env = envAD(p, 0.02, 1.35)
        local sub = math.sin(TWO_PI * (180 - 125 * p) * t) * 0.70
        local punch = math.sin(TWO_PI * (90 - 45 * p) * t) * 0.50
        local chord = (math.sin(TWO_PI * 261.63 * t) + math.sin(TWO_PI * 329.63 * t) + math.sin(TWO_PI * 392.00 * t)) * 0.24
        local burst = (math.random() * 2 - 1) * ((1 - p) ^ 2.0) * 0.48
        return (sub + punch + chord + burst) * env * 0.90
    end,

    rocket = function(t, p)
        local env = envAD(p, 0.02, 1.2)
        if p < 0.28 then
            local rp = p / 0.28
            local sweepF = 260 + 980 * (rp * rp)
            return (math.sin(TWO_PI * sweepF * t) * 0.65 + (math.random() * 2 - 1) * 0.25) * env * 0.88
        else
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
    end,

    spring = function(t, p)
        local notes = { 523.25, 659.25, 783.99, 987.77, 1046.50 }
        local idx = math.min(#notes, math.floor(p * #notes) + 1)
        local localP = (p * #notes) - (idx - 1)
        local env = (idx == #notes) and envAD(localP, 0.05, 1.1) or envAD(localP, 0.06, 1.7)
        local f = notes[idx]
        local wave = math.sin(TWO_PI * f * t) * 0.58
            + math.sin(TWO_PI * (f * 1.5) * t) * 0.22
            + math.sin(TWO_PI * (f * 2.0) * t) * 0.15
        return wave * env * 0.82
    end,

    shutout = function(t, p)
        local f = (p < 0.45) and 440.0 or 349.23
        local env = envAD(p, 0.03, 1.5)
        local sub = math.sin(TWO_PI * (140 - 70 * p) * t) * 0.50
        local bell = math.sin(TWO_PI * f * t) * 0.45 + math.sin(TWO_PI * f * 2 * t) * 0.20
        return (sub + bell) * env * 0.80
    end,

    joker_penalty = function(t, p)
        local f = (p < 0.4) and 392.00 or 783.99
        local env = envAD(p, 0.04, 1.6)
        return (math.sin(TWO_PI * f * t) * 0.55 + math.sin(TWO_PI * (f * 1.25) * t) * 0.30) * env * 0.78
    end,

    win = function(t, p)
        local notes = { 523.25, 659.25, 783.99, 1046.50 }
        local idx = math.min(#notes, math.floor(p * #notes) + 1)
        local localP = (p * #notes) - (idx - 1)
        local env = envAD(localP, 0.05, 1.3)
        local f = notes[idx]
        return (math.sin(TWO_PI * f * t) * 0.65 + math.sin(TWO_PI * f * 2 * t) * 0.25) * env * 0.78
    end,

    lose = function(t, p)
        local notes = { 440.00, 392.00, 329.63 }
        local idx = math.min(#notes, math.floor(p * #notes) + 1)
        local localP = (p * #notes) - (idx - 1)
        local env = envAD(localP, 0.06, 1.6)
        local f = notes[idx]
        return math.sin(TWO_PI * f * t) * env * 0.60
    end,

    tick = function(t, p)
        local env = envAD(p, 0.02, 3.5)
        local tone = math.sin(TWO_PI * 1150 * t) * 0.65
        local click = (math.random() * 2 - 1) * ((1 - p) ^ 5) * 0.35
        return (tone + click) * env * 0.60
    end,
}

local soundDurations_ = {
    select = 0.055,
    play_normal = 0.11,
    play_2 = 0.24,
    play_combo = 0.28,
    draw = 0.14,
    pass = 0.14,
    bomb_3 = 0.42,
    bomb_4 = 0.55,
    rocket = 0.72,
    spring = 0.62,
    shutout = 0.45,
    joker_penalty = 0.40,
    win = 0.52,
    lose = 0.44,
    tick = 0.045,
}

-- 安全创建或实例化 tolua++ 对象（兼容 Class() 与 Class.new() / Class:new()）
local function createToluaInstance(cls)
    if not cls then return nil end
    local inst = nil
    pcall(function()
        if type(cls) == "function" or (type(cls) == "table" and getmetatable(cls)) then
            inst = cls()
        end
    end)
    if not inst and type(cls) == "table" and cls.new then
        pcall(function()
            inst = cls:new()
        end)
    end
    return inst
end

-- 在内存中通过标准 RIFF-WAV 头与采样流构建备用 Sound 资源
local function buildFallbackSound(soundName)
    local genFn = soundGenerators_[soundName]
    if not genFn then return nil end

    local dur = soundDurations_[soundName] or 0.15
    local totalSamples = math.max(64, math.floor(dur * SAMPLE_RATE))
    local dataSize = totalSamples * 2
    local fullSize = 44 + dataSize

    local ok, soundObj = pcall(function()
        local vb = createToluaInstance(VectorBuffer)
        if not vb then return nil end

        -- 44-byte 标准 WAV 头
        vb:Write("RIFF")
        vb:WriteInt(fullSize - 8)
        vb:Write("WAVE")
        vb:Write("fmt ")
        vb:WriteInt(16)
        vb:WriteShort(1) -- PCM
        vb:WriteShort(1) -- Mono
        vb:WriteInt(SAMPLE_RATE)
        vb:WriteInt(SAMPLE_RATE * 2)
        vb:WriteShort(2)
        vb:WriteShort(16)
        vb:Write("data")
        vb:WriteInt(dataSize)

        for i = 0, totalSamples - 1 do
            local t = i / SAMPLE_RATE
            local p = i / totalSamples
            local amp = genFn(t, p, i) or 0
            if amp > 1.0 then amp = 1.0 elseif amp < -1.0 then amp = -1.0 end
            vb:WriteShort(math.floor(amp * 32000))
        end

        vb:Seek(0)
        local snd = createToluaInstance(Sound)
        if snd and snd.LoadWav and snd:LoadWav(vb) then
            snd:SetLooped(false)
            return snd
        end
        return nil
    end)

    if ok and soundObj then
        return soundObj
    end
    return nil
end

-- 获取或加载指定的 Sound 资源
local function getSound(soundName)
    if soundBank_[soundName] then
        return soundBank_[soundName]
    end

    -- 1. 优先从 ResourceCache 加载预置的音频文件（assets/audio/ 或 assets/Sounds/）
    if cache and cache.GetResource then
        local candidates = {
            "audio/" .. soundName .. ".wav",
            "Sounds/" .. soundName .. ".wav",
            "audio/" .. soundName .. ".ogg",
            "Sounds/" .. soundName .. ".ogg",
        }
        for _, path in ipairs(candidates) do
            local ok, res = pcall(function()
                return cache:GetResource("Sound", path)
            end)
            if ok and res then
                soundBank_[soundName] = res
                return res
            end
        end
    end

    -- 2. 备选：内存程序化合成
    local fallback = buildFallbackSound(soundName)
    if fallback then
        soundBank_[soundName] = fallback
        return fallback
    end

    return nil
end

-- 创建单个音效播放组件
local function createSource(idx)
    if not soundScene_ then
        soundScene_ = createToluaInstance(Scene)
    end
    if not soundScene_ then return nil end

    local src = nil
    pcall(function()
        local node = soundScene_:CreateChild("SfxSource_" .. tostring(idx))
        src = node:CreateComponent("SoundSource")
        if src then
            src.soundType = "Effect"
        end
    end)
    return src
end

-- 初始化音频系统与音源池
function SoundManager.init()
    if isInitialized_ then
        return
    end
    isInitialized_ = true

    -- 开启全局音量
    pcall(function()
        if audio then
            audio:SetMasterGain("Master", 1.0)
            audio:SetMasterGain("Effect", 1.0)
        end
    end)

    -- 创建音频场景与音源对象池
    soundScene_ = createToluaInstance(Scene)
    for i = 1, MAX_SOURCES do
        local src = createSource(i)
        if src then
            table.insert(soundSources_, src)
        end
    end

    -- 预热核心音效
    local preloadList = { "select", "play_normal", "play_2", "play_combo", "draw", "pass", "bomb_3", "bomb_4", "rocket", "tick", "win", "lose" }
    for _, name in ipairs(preloadList) do
        getSound(name)
    end
end

-- 每帧更新音频场景（驱动组件播放状态和生命周期）
function SoundManager.update(dt)
    if soundScene_ and soundScene_.Update then
        pcall(function()
            soundScene_:Update(dt or 0.016)
        end)
    end
end

-- 播放指定名称的音效
function SoundManager.play(soundName, pitchMultiplier, gain)
    if not isInitialized_ then
        SoundManager.init()
    end

    -- 记录最近触发的音效名称（便于自动化测试断言）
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

    local snd = getSound(soundName)
    if not snd then
        return false
    end

    -- 如果音源池暂无可用实例，尝试临时创建
    if #soundSources_ == 0 then
        local newSrc = createSource(1)
        if newSrc then
            table.insert(soundSources_, newSrc)
        end
    end
    if #soundSources_ == 0 then
        return false
    end

    local src = soundSources_[nextSourceIdx_]
    nextSourceIdx_ = (nextSourceIdx_ % #soundSources_) + 1

    local playGain = gain or 0.85
    local ok = pcall(function()
        if pitchMultiplier and pitchMultiplier ~= 1.0 then
            local baseFreq = (snd.GetFrequency and snd:GetFrequency()) or SAMPLE_RATE
            if baseFreq and baseFreq > 0 then
                src:Play(snd, baseFreq * pitchMultiplier, playGain)
            else
                src:Play(snd, 0, playGain)
            end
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
        -- 普通单张或对子，根据点数微调音高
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
