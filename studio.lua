-- Extension Name : Gemini Audio & Broadcast Studio
-- Created By     : Mohammed Usman
-- Platform       : Jieshuo Screen Reader (Lua 5.3+)
-- Modes          : 1) Single Speaker (TTS & Story)
-- 2) 2-Host Broadcast (Male + Female)

-- PART 1 OF 3: Imports, State, Lists, English Guide, Logger, HTTP & WAV

require "import"
import "com.androlua.Http"
import "cjson"
import "com.androlua.LuaDialog"
import "android.widget.*"
import "android.view.*"
import "android.content.Context"
import "android.content.Intent"
import "android.content.ContentValues"
import "android.content.ClipboardManager"
import "android.content.ClipData"
import "android.net.Uri"
import "android.media.MediaPlayer"
import "android.media.MediaExtractor"
import "android.media.MediaCodec"
import "android.util.Base64"
import "android.os.*"
import "android.graphics.Typeface"
import "android.graphics.Color"
import "java.io.*"
import "java.util.HashMap"
import "android.text.InputFilter"
import "android.text.InputType"
import "android.view.accessibility.AccessibilityEvent"

local context = activity or service
local mainHandler = Handler(Looper.getMainLooper())

-- Network Timeouts (4 minutes for large chunks)
pcall(function() Http.setConnTimeout(60000) end)
pcall(function() Http.setReadTimeout(240000) end)
pcall(function() Http.setTimeout(240000) end)

-- Global Background State (Survives EXIT / Re-open)
if not _G.GEMINI_ABS_STATE then
    _G.GEMINI_ABS_STATE = {
        isGenerating = false,
        isWritingScript = false,
        percent = 0,
        statusText = "Status: Ready",
        generatedAudioPath = nil,
        currentDurationStr = "",
        mediaPlayer = nil,
        isPlaying = false,
        ui = nil
    }
end
local S = _G.GEMINI_ABS_STATE

-- Unified Module Table (Avoids Lua 200-local limit)
local M = {}

M.APP_TITLE = "Gemini Audio & Broadcast Studio"
M.MAX_CHAR_LIMIT = 25000
M.TARGET_CHARS_PER_PART = 2900
M.PAUSE_DURATION_MS = 420

M.MODE_LIST = {
    "Single Speaker (TTS & Story)",
    "2-Host Broadcast (Male + Female)"
}

M.MODEL_LIST = {
    "gemini-3.8-flash-tts",
    "gemini-3.8-flash-lite-tts"
}
M.DEFAULT_MODEL = "gemini-3.8-flash-tts"

-- 30 Voices for Single Speaker Mode
M.VOICE_LIST = {
    "Puck (Male)", "Kore (Female)", "Charon (Male)", "Zephyr (Female)",
    "Fenrir (Male)", "Leda (Female)", "Orus (Male)", "Aoede (Female)",
    "Callirrhoe (Female)", "Autonoe (Female)", "Enceladus (Male)", "Iapetus (Male)",
    "Umbriel (Male)", "Algieba (Female)", "Despina (Female)", "Erinome (Female)",
    "Algenib (Male)", "Rasalgethi (Male)", "Laomedeia (Female)", "Achernar (Male)",
    "Alnilam (Male)", "Schedar (Male)", "Gacrux (Male)", "Pulcherrima (Female)",
    "Achird (Friendly)", "Zubenelgenubi (Casual)", "Vindemiatrix (Gentle)",
    "Sadachbia (Lively)", "Sadaltager (Knowledgeable)", "Sulafat (Warm)"
}

M.RAW_VOICES = {
    "Puck", "Kore", "Charon", "Zephyr", "Fenrir", "Leda",
    "Orus", "Aoede", "Callirrhoe", "Autonoe", "Enceladus", "Iapetus",
    "Umbriel", "Algieba", "Despina", "Erinome", "Algenib", "Rasalgethi",
    "Laomedeia", "Achernar", "Alnilam", "Schedar", "Gacrux", "Pulcherrima",
    "Achird", "Zubenelgenubi", "Vindemiatrix", "Sadachbia", "Sadaltager", "Sulafat"
}

-- Separate Male & Female Voices for 2-Host Broadcast Mode
M.MALE_VOICES = {
    "Puck", "Charon", "Fenrir", "Orus", "Enceladus",
    "Iapetus", "Umbriel", "Algenib", "Rasalgethi", "Achernar",
    "Alnilam", "Schedar", "Gacrux", "Zubenelgenubi", "Sadaltager"
}

M.FEMALE_VOICES = {
    "Kore", "Zephyr", "Leda", "Aoede", "Callirrhoe",
    "Autonoe", "Algieba", "Despina", "Erinome", "Laomedeia",
    "Pulcherrima", "Vindemiatrix", "Sadachbia", "Sulafat"
}

-- 20 Languages
M.LANGUAGES = {
    "English (USA)",
    "Urdu (Pakistan - اردو)",
    "Roman Urdu (Pakistan - ABC)",
    "Hindi (हिन्दी)",
    "Bengali (বাংলা)",
    "Nepali (नेपाली)",
    "Arabic (العربية)",
    "Punjabi (پنجابی)",
    "Pashto (پښتو)",
    "Sindhi (سنڌي)",
    "Persian / Farsi (فارسی)",
    "Chinese / Mandarin (中文)",
    "Tamil (தமிழ்)",
    "Telugu (తెలుగు)",
    "Marathi (मराठी)",
    "Gujarati (ગુજરાતી)",
    "Malayalam (മലയാളം)",
    "Turkish (Türkçe)",
    "Spanish (Español)",
    "French (Français)"
}

M.DURATION_LIST = {
    "1 Minute",
    "5 Minutes",
    "10 Minutes",
    "15 Minutes",
    "Custom Minutes"
}

-- 24 Styles for Single Speaker Mode
M.SINGLE_STYLE_LIST = {
    "Default / Normal",
    "Funny Jokes / Comedy",
    "Islamic: Tilawat (Sudais/Shuraim - Fixed Pace)",
    "Islamic: Hadees (Arabic + Tarjuma)",
    "Islamic: Dua (Humble & Crying)",
    "Islamic: Naat / Kalam (Melodic)",
    "Islamic: Waqia / Story (Deep & Serious)",
    "Dynamic Human (Auto-Emotion: Laugh/Cry)",
    "Cartoon: Thin & Squeaky (Patli Aawaz)",
    "Cartoon: Thick & Goofy (Moti Aawaz)",
    "Storytelling (Expressive)",
    "Poetry / Shayari (Deep & Rhythmic)",
    "Horror / Scary / Suspense",
    "Angry / Aggressive (Gusse wala)",
    "Whispering / Secretive (Sargoshi)",
    "Happy / Joyful (Khushi)",
    "Comedy / Funny",
    "Romantic / Soft",
    "Dramatic / Thriller",
    "Sad / Emotional",
    "Sarcastic / Irony (Tanzana)",
    "Motivational / Inspiring",
    "News / Professional",
    "Documentary / Informative",
    "Custom prompt"
}
M.CUSTOM_STYLE_NAME = "Custom prompt"

M.SINGLE_STYLE_TEXT = {
    ["Default / Normal"] = "calm, steady, natural studio narrator with uniform medium pace and neutral tone",
    ["Funny Jokes / Comedy"] = "witty, cheerful stand-up comedian delivering funny jokes with crisp comedic timing, light natural laughter on punchlines, and consistent voice",
    ["Islamic: Tilawat (Sudais/Shuraim - Fixed Pace)"] = "slow, melodic, deeply spiritual Quran recitation in a steady rhythmic pace",
    ["Islamic: Hadees (Arabic + Tarjuma)"] = "dignified and respectful Islamic scholar, calm, clear, slow and uniform pace",
    ["Islamic: Dua (Humble & Crying)"] = "humble, pleading, emotional prayerful voice at a slow steady pace",
    ["Islamic: Naat / Kalam (Melodic)"] = "sweet, melodic and rhythmic Naat recitation at a steady tempo",
    ["Islamic: Waqia / Story (Deep & Serious)"] = "deep, moving, serious Islamic historical narrator at a steady pace",
    ["Dynamic Human (Auto-Emotion: Laugh/Cry)"] = "natural expressive narrator keeping the exact same speaker voice and steady tempo",
    ["Cartoon: Thin & Squeaky (Patli Aawaz)"] = "high-pitched, squeaky cartoon character voice at a consistent pace",
    ["Cartoon: Thick & Goofy (Moti Aawaz)"] = "deep, thick, heavy goofy cartoon voice at a consistent slow pace",
    ["Storytelling (Expressive)"] = "warm, engaging audiobook storyteller with a steady, unhurried pace",
    ["Poetry / Shayari (Deep & Rhythmic)"] = "deep, rhythmic poet voice with measured pauses and constant tempo",
    ["Horror / Scary / Suspense"] = "low, creepy, suspenseful whisper at a slow, steady pace",
    ["Angry / Aggressive (Gusse wala)"] = "firm, intense, forceful voice at a controlled, steady pace",
    ["Whispering / Secretive (Sargoshi)"] = "quiet, secretive whisper at a constant volume and pace",
    ["Happy / Joyful (Khushi)"] = "warm, cheerful, pleasant voice at a steady medium pace",
    ["Comedy / Funny"] = "lighthearted, playful narrator voice at a steady pace",
    ["Romantic / Soft"] = "soft, warm, gentle voice at a slow, steady pace",
    ["Dramatic / Thriller"] = "serious, focused, intense narrator at a steady pace",
    ["Sad / Emotional"] = "sorrowful, heavy, calm emotional voice at a slow steady pace",
    ["Sarcastic / Irony (Tanzana)"] = "dry, composed, ironic narrator voice at a steady pace",
    ["Motivational / Inspiring"] = "strong, confident, clear speaker at a steady, measured pace",
    ["News / Professional"] = "clear, formal, professional news anchor at a strictly constant medium pace",
    ["Documentary / Informative"] = "calm, serious, informative documentary narrator at a steady pace"
}

-- 19 Moods for 2-Host Broadcast Mode
M.BROADCAST_MOODS = {
    "Funny Jokes (Male & Female Jokes)",
    "Funny / Comedy",
    "Storytelling",
    "Islamic / Spiritual",
    "Islamic Bayan / Waqia",
    "Tilawat / Quranic Reflection",
    "Romantic",
    "Sad / Emotional",
    "Informative / Educational",
    "News / Breaking",
    "Motivational / Inspiring",
    "Debate / Discussion",
    "Horror / Mystery",
    "Poetry / Shayari",
    "Thriller / Suspense",
    "Sarcastic / Roast",
    "Documentary / Deep Dive",
    "Kids / Cartoon Fun",
    "Interview / Talk Show"
}

-- User guide for the rebuilt home screen
M.USER_GUIDE_TEXT = table.concat({
    '1. Write or paste text, or use Import File to select a local text file. Supported PDFs require Android 15 or newer; scanned PDFs are not supported.',
    '2. Choose a voice, background music, prompt and language. Music changes take effect only after Save Music. Select Off to remove music.',
    '3. Choose Generate Audio, Single Speaker or Generate Audio, Two Speakers. Use Speaker1: and Speaker2: dialogue for two speakers.',
    '4. The Generating Audio window shows the ready-part count. Play a completed part, pause or stop its playback, or work in background. These playback buttons do not stop generation.',
    '5. When audio is ready, use Play, Download or Share. Settings lets you choose WAV or M4A. If the results window cannot open while the phone is in the background, reopen the plugin.',
    '6. To remix with different music before downloading, return home, save your music choice, and generate using the same text and settings. Saved parts are reused without new API calls.',
    '7. Use Create Script to get a draft based on the text box. Settings also has API keys, model selection and Report Issue.',
}, '\n\n')

-- Preferences & Storage Paths
M.prefs = context.getSharedPreferences("Jieshuo_Gemini_ABS_Pro", Context.MODE_PRIVATE)
M.baseStorageDir = context.getFilesDir() or context.getCacheDir()
M.singleResumeDir = File(M.baseStorageDir, "abs_single_resume")
M.bcResumeDir = File(M.baseStorageDir, "abs_bc_resume")
if not M.singleResumeDir.exists() then M.singleResumeDir.mkdirs() end
if not M.bcResumeDir.exists() then M.bcResumeDir.mkdirs() end

-- Active User Config
M.cfg = {
    mode = "Single Speaker (TTS & Story)",
    singleVoice = "Puck",
    singleStyle = "Default / Normal",
    maleVoice = "Puck",
    femaleVoice = "Kore",
    bcMood = "Funny Jokes (Male & Female Jokes)",
    lang = "English (USA)",
    duration = "1 Minute",
    customMinutes = "3",
    customStyle = "",
    model = M.DEFAULT_MODEL,
    apiKey = "",
    apiKeys = "",
    userText = ""
}
M.isUiInitializing = true

-- Issue / Error Report Logger (Only logs errors; auto-clears on Download)

function M.logIssue(source, message)
    pcall(function()
        local ts = os.date("%Y-%m-%d %H:%M:%S")
        local entry = string.format("[%s] Mode: %s | Model: %s | %s: %s",
            ts, tostring(M.cfg.mode), tostring(M.cfg.model), tostring(source), tostring(message))
        local existing = M.prefs.getString("issue_report_log", "")
        if existing ~= "" then
            existing = existing .. "\n\n" .. entry
        else
            existing = entry
        end
        if #existing > 8000 then
            existing = string.sub(existing, -8000)
        end
        local ed = M.prefs.edit()
        ed.putString("issue_report_log", existing)
        ed.commit()
    end)
end

function M.getIssueReport()
    return M.prefs.getString("issue_report_log", "")
end

function M.clearIssueReport()
    local ed = M.prefs.edit()
    ed.remove("issue_report_log")
    ed.commit()
end

-- Common Helpers

function M.trim(s)
    return (tostring(s or ""):match("^%s*(.-)%s*$"))
end

function M.sanitizeKey(s)
    local t = M.trim(s)
    t = t:gsub("[\r\n%s\"'`]+", "")
    return t
end

-- Several keys may be pasted at once: split on new lines, spaces, commas
function M.parseKeys(s)
    local keys, seen = {}, {}
    for raw in tostring(s or ""):gmatch("[^%s,;]+") do
        local k = M.sanitizeKey(raw)
        if k ~= "" and not seen[k] then
            seen[k] = true
            table.insert(keys, k)
        end
    end
    return keys
end

function M.keyCount()
    return #M.parseKeys(M.cfg.apiKeys)
end

-- The key in use; stays on the same one until it fails
function M.currentKey()
    local keys = M.parseKeys(M.cfg.apiKeys)
    if #keys == 0 then return M.cfg.apiKey end
    S.keyIndex = ((S.keyIndex or 1) - 1) % #keys + 1
    return keys[S.keyIndex]
end

function M.nextKey()
    local n = math.max(1, M.keyCount())
    S.keyIndex = (S.keyIndex or 1) % n + 1
    M.updateProgress(S.percent, "Switching to key " .. tostring(S.keyIndex) .. " of " .. tostring(n), true)
end

-- Quota reached or key rejected: another key may work
function M.isKeyError(code, content)
    if code == 429 or code == 401 or code == 403 then return true end
    if code == 400 then
        local msg = tostring(M.extractApiError(content) or ""):lower()
        return msg:find("api key", 1, true) ~= nil
    end
    return false
end

function M.utf8CharCount(s)
    if not s or s == "" then return 0 end
    local count = 0
    for i = 1, #s do
        local b = string.byte(s, i)
        if b < 128 or b >= 192 then count = count + 1 end
    end
    return count
end

function M.hashText(s)
    local h = 5381
    for i = 1, #s do
        h = ((h * 33) + string.byte(s, i)) & 0xFFFFFFFF
    end
    return tostring(h)
end

-- The custom prompt as one clean line ("" means use the dropdown style)
function M.getCustomStyle()
    if M.cfg.singleStyle ~= M.CUSTOM_STYLE_NAME then return "" end
    return M.trim((tostring(M.cfg.customStyle or ""):gsub("[\r\n]+", " ")))
end

function M.getEffectiveMinutes()
    if M.cfg.duration == "Custom Minutes" then
        local n = tonumber(M.cfg.customMinutes)
        if not n or n < 1 then n = 1 end
        if n > 60 then n = 60 end
        return math.floor(n)
    end
    local n = tonumber(tostring(M.cfg.duration):match("(%d+)"))
    return n or 1
end

function M.setBtnColor(btn, hex)
    pcall(function() btn.setBackgroundColor(Color.parseColor(hex)) end)
end

function M.runOnUi(callback)
    mainHandler.post(Runnable({
        run = function() pcall(callback) end
    }))
end

function M.delay(ms, callback)
    mainHandler.postDelayed(Runnable({
        run = function() pcall(callback) end
    }), ms)
end

function M.showToast(msg)
    M.runOnUi(function()
        pcall(function() Toast.makeText(context, tostring(msg), Toast.LENGTH_SHORT).show() end)
    end)
end

function M.speakOnly(msg)
    local ok = pcall(function() service.speak(tostring(msg)) end)
    if not ok then M.showToast(msg) end
end

-- 5% Step Progress Updater (0%, 5%, 10%, 15% ... 100%)
function M.updateProgress(pct, msg, shouldSpeak)
    if pct ~= nil then
        local p = math.max(0, math.min(100, math.floor(pct)))
        if p > 0 and p < 100 then
            p = math.max(5, math.min(95, math.floor((p + 2.5) / 5) * 5))
        end
        S.percent = p
    end
    if msg ~= nil then
        S.statusText = tostring(msg)
    end
    M.runOnUi(M.renderProgress)

    if shouldSpeak and msg then
        M.speakOnly(msg)
    end
end

function M.safe(name, fn)
    return function(...)
        local args = {...}
        local ok, err = pcall(function() return fn(table.unpack(args)) end)
        if not ok then
            S.isGenerating = false
            S.isWritingScript = false
            M.logIssue("CodeError:" .. tostring(name), tostring(err))
            M.updateProgress(S.percent, "Code error (" .. name .. "): " .. tostring(err), true)
            if M.refreshActionButtons then M.refreshActionButtons() end
        end
    end
end

function M.saveSettings()
    local ed = M.prefs.edit()
    ed.putString("mode", M.cfg.mode)
    ed.putString("single_voice", M.cfg.singleVoice)
    ed.putString("single_style", M.cfg.singleStyle)
    ed.putString("male_voice", M.cfg.maleVoice)
    ed.putString("female_voice", M.cfg.femaleVoice)
    ed.putString("bc_mood", M.cfg.bcMood)
    ed.putString("lang", M.cfg.lang)
    ed.putString("duration", M.cfg.duration)
    ed.putString("custom_minutes", M.cfg.customMinutes)
    ed.putString("custom_style", M.cfg.customStyle)
    ed.putString("model", M.cfg.model)
    ed.putString("apikey", M.cfg.apiKey)
    ed.putString("apikeys", M.cfg.apiKeys)
    ed.commit()
end

function M.saveDraftText(txt)
    local ed = M.prefs.edit()
    ed.putString("draft_text", txt or "")
    ed.commit()
end

function M.loadSettings()
    M.cfg.mode = M.prefs.getString("mode", M.MODE_LIST[1])
    M.cfg.singleVoice = M.prefs.getString("single_voice", "Puck")
    M.cfg.singleStyle = M.prefs.getString("single_style", "Default / Normal")
    M.cfg.maleVoice = M.prefs.getString("male_voice", "Puck")
    M.cfg.femaleVoice = M.prefs.getString("female_voice", "Kore")
    M.cfg.bcMood = M.prefs.getString("bc_mood", M.BROADCAST_MOODS[1])
    M.cfg.lang = M.prefs.getString("lang", M.LANGUAGES[1])
    M.cfg.duration = M.prefs.getString("duration", "1 Minute")
    M.cfg.customMinutes = M.prefs.getString("custom_minutes", "3")
    M.cfg.customStyle = M.prefs.getString("custom_style", "")
    local hasCustom = M.trim(M.cfg.customStyle) ~= ""
    if M.prefs.getString("custom_ui", "") ~= "14" then
        if hasCustom then M.cfg.singleStyle = M.CUSTOM_STYLE_NAME end
        local ed = M.prefs.edit()
        ed.putString("custom_ui", "14")
        ed.putString("single_style", M.cfg.singleStyle)
        ed.commit()
    end
    if M.cfg.singleStyle == M.CUSTOM_STYLE_NAME and not hasCustom then
        M.cfg.singleStyle = "Default / Normal"
    end
    M.cfg.model = M.prefs.getString("model", M.DEFAULT_MODEL)
    local keys = M.parseKeys(M.prefs.getString("apikeys", ""))
    if #keys == 0 then keys = M.parseKeys(M.prefs.getString("apikey", "")) end
    M.cfg.apiKeys = table.concat(keys, "\n")
    M.cfg.apiKey = keys[1] or ""
    M.cfg.userText = M.prefs.getString("draft_text", "")

    local validM = false
    for _, m in ipairs(M.MODEL_LIST) do
        if m == M.cfg.model then validM = true break end
    end
    if not validM then
        M.cfg.model = M.DEFAULT_MODEL
        M.saveSettings()
    end
end

function M.formatDurationText(totalSeconds)
    if not totalSeconds or totalSeconds < 0 then totalSeconds = 0 end
    totalSeconds = math.floor(totalSeconds + 0.5)
    local mins = math.floor(totalSeconds / 60)
    local secs = math.floor(totalSeconds % 60)
    if mins > 0 then
        return string.format("%d min %02d sec", mins, secs), string.format("%d minute %d second", mins, secs)
    else
        return string.format("0 min %02d sec", secs), string.format("%d second", secs)
    end
end

function M.extractApiError(content)
    local msg = nil
    pcall(function()
        local d = cjson.decode(content)
        if d and d.error and d.error.message then msg = d.error.message end
    end)
    return msg
end

-- HTTP Helpers & Auto Model Discovery

function M.httpPost(url, body, headers, cb)
    local wrappedCb = function(code, content)
        local ok, err = pcall(cb, code, content)
        if not ok then
            S.isGenerating = false
            S.isWritingScript = false
            M.logIssue("HttpPostCallback", tostring(err))
            M.updateProgress(S.percent, "Response Error: " .. tostring(err), true)
            if M.refreshActionButtons then M.refreshActionButtons() end
        end
    end
    local ok1, r1 = pcall(function() return Http.post(url, body, headers, wrappedCb) end)
    if ok1 then return true, r1 end
    local ok2, r2 = pcall(function() return Http.post(url, body, nil, "utf8", headers, wrappedCb) end)
    if ok2 then return true, r2 end
    return false, tostring(r1) .. " | " .. tostring(r2)
end

function M.httpGet(url, cb)
    local wrappedCb = function(code, content) pcall(cb, code, content) end
    local ok1, r1 = pcall(function() return Http.get(url, wrappedCb) end)
    if ok1 then return true, r1 end
    local ok2, r2 = pcall(function() return Http.get(url, nil, wrappedCb) end)
    if ok2 then return true, r2 end
    return false, tostring(r1) .. " | " .. tostring(r2)
end

function M.discoverWorkingScriptModels(callback, keyTries)
    keyTries = keyTries or 1
    local url = "https://generativelanguage.googleapis.com/v1beta/models?key=" .. M.currentKey()
    local okGet, errGet = M.httpGet(url, function(code, content)
        if code ~= 200 then
            if M.isKeyError(code, content) and keyTries < M.keyCount() then
                M.nextKey()
                M.discoverWorkingScriptModels(callback, keyTries + 1)
                return
            end
            local msg = "Models list error (" .. tostring(code) .. "): " .. tostring(M.extractApiError(content) or "")
            M.logIssue("ListModels", msg)
            callback(nil, msg)
            return
        end
        local okDec, data = pcall(cjson.decode, content)
        if not okDec or not data or not data.models then
            M.logIssue("ListModels", "Invalid JSON response")
            callback(nil, "Models list could not be parsed.")
            return
        end

        local flashModels, otherGemini = {}, {}
        for _, m in ipairs(data.models) do
            local shortName = tostring(m.name or ""):gsub("^models/", "")
            local lower = shortName:lower()
            local supportsGen = false
            if type(m.supportedGenerationMethods) == "table" then
                for _, meth in ipairs(m.supportedGenerationMethods) do
                    if meth == "generateContent" then supportsGen = true break end
                end
            end
            if supportsGen and lower:find("gemini", 1, true)
                and not lower:find("tts", 1, true) and not lower:find("image", 1, true)
                and not lower:find("audio", 1, true) and not lower:find("embedding", 1, true)
                and not lower:find("veo", 1, true) and not lower:find("robotics", 1, true)
                and not lower:find("computer", 1, true) then
                if lower:find("flash", 1, true) then
                    table.insert(flashModels, shortName)
                else
                    table.insert(otherGemini, shortName)
                end
            end
        end

        table.sort(flashModels, function(a, b) return a > b end)
        table.sort(otherGemini, function(a, b) return a > b end)

        local finalList = {}
        for _, v in ipairs(flashModels) do table.insert(finalList, v) end
        for _, v in ipairs(otherGemini) do table.insert(finalList, v) end

        if #finalList == 0 then
            M.logIssue("ListModels", "No text generation models available")
            callback(nil, "No active text model found for this API Key.")
        else
            callback(finalList, nil)
        end
    end)
    if not okGet then
        M.logIssue("ListModels", tostring(errGet))
        callback(nil, "Models check failed: " .. tostring(errGet))
    end
end

-- Media Player & Clean WAV/PCM Engine (Smooth Edge Trimming)

function M.deleteOldAudioFile()
    if S.generatedAudioPath then
        pcall(function()
            local f = File(S.generatedAudioPath)
            if f.exists() then f.delete() end
        end)
        S.generatedAudioPath = nil
        S.currentDurationStr = ""
    end
end

function M.initMediaPlayer()
    if S.mediaPlayer ~= nil then
        if S.isPlaying then
            pcall(function() S.mediaPlayer.stop() end)
            S.isPlaying = false
        end
        pcall(function() S.mediaPlayer.release() end)
    end
    S.mediaPlayer = MediaPlayer()
    S.mediaPlayer.setOnCompletionListener(MediaPlayer.OnCompletionListener({
        onCompletion = function(mp)
            S.isPlaying = false
            M.speakOnly("Playback completed.")
            M.runOnUi(function()
                if S.ui and S.ui.playBtn then
                    S.ui.playBtn.setText(S.currentDurationStr ~= "" and ("PLAY (" .. S.currentDurationStr .. ")") or "PLAY")
                end
            end)
        end
    }))
end

function M.togglePlayPause(playBtn)
    if not S.generatedAudioPath or not File(S.generatedAudioPath).exists() then
        M.speakOnly("No audio loaded.")
        return
    end
    if S.mediaPlayer == nil then
        M.initMediaPlayer()
        S.mediaPlayer.setDataSource(S.generatedAudioPath)
        S.mediaPlayer.prepare()
    end
    if S.isPlaying then
        pcall(function() S.mediaPlayer.pause() end)
        S.isPlaying = false
        M.runOnUi(function()
            playBtn.setText(S.currentDurationStr ~= "" and ("PLAY (" .. S.currentDurationStr .. ")") or "PLAY")
        end)
    else
        local ok = pcall(function() S.mediaPlayer.start() end)
        if ok then
            S.isPlaying = true
            M.runOnUi(function()
                playBtn.setText(S.currentDurationStr ~= "" and ("PAUSE (" .. S.currentDurationStr .. ")") or "PAUSE")
            end)
        end
    end
end

function M.writeWavHeader(outStream, totalAudioLen)
    local sampleRate, channels, bitsPerSample = 24000, 1, 16
    local byteRate = sampleRate * channels * (bitsPerSample // 8)
    local blockAlign = channels * (bitsPerSample // 8)
    local totalSize = totalAudioLen + 36
    local function gb(v)
        v = math.floor(v)
        return { v & 0xff, (v >> 8) & 0xff, (v >> 16) & 0xff, (v >> 24) & 0xff }
    end
    local ts, sr, br, dl = gb(totalSize), gb(sampleRate), gb(byteRate), gb(totalAudioLen)
    local header = {
        0x52,0x49,0x46,0x46, ts[1],ts[2],ts[3],ts[4], 0x57,0x41,0x56,0x45,
        0x66,0x6d,0x74,0x20, 0x10,0x00,0x00,0x00, 0x01,0x00,
        channels & 0xff,(channels >> 8) & 0xff, sr[1],sr[2],sr[3],sr[4],
        br[1],br[2],br[3],br[4], blockAlign & 0xff,(blockAlign >> 8) & 0xff,
        bitsPerSample & 0xff,(bitsPerSample >> 8) & 0xff,
        0x64,0x61,0x74,0x61, dl[1],dl[2],dl[3],dl[4]
    }
    for i = 1, #header do outStream.write(header[i]) end
end

local function detectArrayBase(arr)
    local ok0, v0 = pcall(function() return arr[0] end)
    return (ok0 and v0 ~= nil) and 0 or 1
end

local function readUByte(arr, pos, base)
    local ok, val = pcall(function() return arr[pos + base] end)
    if not ok or val == nil then return 0 end
    return val < 0 and (val + 256) or val
end

function M.extractCleanPcmSegment(audioBytes)
    local totalLen = #audioBytes
    if totalLen <= 100 then return 0, 0 end
    local base = detectArrayBase(audioBytes)
    local pcmStart, exactDataEnd = 0, totalLen

    if readUByte(audioBytes, 0, base) == 82 and readUByte(audioBytes, 1, base) == 73
        and readUByte(audioBytes, 2, base) == 70 and readUByte(audioBytes, 3, base) == 70 then
        pcmStart = 44
        local limit = math.min(totalLen - 12, 1024)
        for i = 12, limit do
            if readUByte(audioBytes, i, base) == 100 and readUByte(audioBytes, i + 1, base) == 97
                and readUByte(audioBytes, i + 2, base) == 116 and readUByte(audioBytes, i + 3, base) == 97 then
                local declared = readUByte(audioBytes, i + 4, base)
                    + (readUByte(audioBytes, i + 5, base) * 256)
                    + (readUByte(audioBytes, i + 6, base) * 65536)
                    + (readUByte(audioBytes, i + 7, base) * 16777216)
                pcmStart = i + 8
                if declared > 0 and (pcmStart + declared) <= totalLen then
                    exactDataEnd = pcmStart + declared
                end
                break
            end
        end
    end

    if pcmStart % 2 ~= 0 then pcmStart = pcmStart + 1 end

    -- Trim tiny boundary clicks so transitions between merged parts sound seamless
    local avail = exactDataEnd - pcmStart
    if avail > 12000 then
        pcmStart = pcmStart + 640
        exactDataEnd = exactDataEnd - 1920
    elseif avail > 2400 then
        pcmStart = pcmStart + 200
        exactDataEnd = exactDataEnd - 400
    end

    local pcmLen = exactDataEnd - pcmStart
    if pcmLen % 2 ~= 0 then pcmLen = pcmLen - 1 end
    if pcmLen <= 0 then return 0, 0 end
    return pcmStart, pcmLen
end

-- PART 2 OF 3: Resume System, Create Script Engine & Audio Engines

-- Resume & Checkpoint Helpers

function M.clearDirFiles(dir)
    pcall(function()
        if dir and dir.exists() then
            local files = dir.listFiles()
            if files then
                for i = 0, #files - 1 do
                    pcall(function() files[i].delete() end)
                end
            end
        end
    end)
end

function M.clearSingleResume()
    M.clearDirFiles(M.singleResumeDir)
    local ed = M.prefs.edit()
    ed.remove("s_job_tag")
    ed.remove("s_full_text")
    ed.remove("s_total_parts")
    ed.commit()
end

function M.clearBroadcastResume()
    M.clearDirFiles(M.bcResumeDir)
    local ed = M.prefs.edit()
    ed.remove("bc_job_tag")
    ed.remove("bc_script")
    ed.remove("bc_total_parts")
    ed.commit()
end

function M.clearAllResumeData()
    M.clearSingleResume()
    M.clearBroadcastResume()
end

function M.getSinglePartFile(idx)
    if not M.singleResumeDir.exists() then M.singleResumeDir.mkdirs() end
    return File(M.singleResumeDir, "s_part_" .. tostring(idx) .. ".pcm")
end

function M.getBcPartFile(idx)
    if not M.bcResumeDir.exists() then M.bcResumeDir.mkdirs() end
    return File(M.bcResumeDir, "bc_part_" .. tostring(idx) .. ".pcm")
end

function M.makeSingleJobTag(txt)
    local custom = M.getCustomStyle()
    local tag = table.concat({
        "S3", tostring(M.cfg.singleVoice), tostring(M.cfg.singleStyle),
        tostring(M.cfg.lang), tostring(M.cfg.model),
        tostring(#txt), M.hashText(txt)
    }, "|")
    if custom ~= "" then tag = tag .. "|" .. M.hashText(custom) end
    return tag
end

function M.makeBcJobTag(txt)
    return table.concat({
        "BC3", tostring(M.cfg.maleVoice), tostring(M.cfg.femaleVoice),
        tostring(M.cfg.lang), tostring(M.cfg.bcMood), tostring(M.cfg.model),
        tostring(#txt), M.hashText(txt)
    }, "|")
end

function M.getSingleResumeStatus(txt)
    local clean = M.trim(txt)
    if clean == "" then return 0, 0, nil end
    if M.prefs.getString("s_job_tag", "") ~= M.makeSingleJobTag(clean) then
        return 0, 0, nil
    end
    local savedText = M.prefs.getString("s_full_text", "")
    local totalParts = M.prefs.getInt("s_total_parts", 0)
    if savedText == "" or totalParts <= 0 then return 0, 0, nil end

    local done = 0
    for i = 1, totalParts do
        local f = M.getSinglePartFile(i)
        if f.exists() and f.length() > 100 then done = done + 1 else break end
    end
    return done, totalParts, savedText
end

function M.getBcResumeStatus(txt)
    local clean = M.trim(txt)
    if clean == "" then return 0, 0, nil end
    if M.prefs.getString("bc_job_tag", "") ~= M.makeBcJobTag(clean) then
        return 0, 0, nil
    end
    local savedScript = M.prefs.getString("bc_script", "")
    local totalParts = M.prefs.getInt("bc_total_parts", 0)
    if savedScript == "" or totalParts <= 0 then return 0, 0, nil end

    local done = 0
    for i = 1, totalParts do
        local f = M.getBcPartFile(i)
        if f.exists() and f.length() > 100 then done = done + 1 else break end
    end
    return done, totalParts, savedScript
end

function M.refreshActionButtons()
    M.runOnUi(M.renderProgress)
end

function M.mergePcmFilesToWav(partFilesList, pauseMs, filePrefix)
    local totalDurationSec = 0
    local okMerge, errMerge = pcall(function()
        M.deleteOldAudioFile()
        local finalPath = M.baseStorageDir.getPath() .. "/" .. filePrefix .. "_" .. os.time() .. ".wav"
        local pauseBytes = math.floor((24000 * 2 * (pauseMs or 350)) / 1000)
        if pauseBytes % 2 ~= 0 then pauseBytes = pauseBytes + 1 end

        local validItems = {}
        local totalPcmBytes = 0
        for _, f in ipairs(partFilesList) do
            if f.exists() and f.length() > 100 then
                local len = math.floor(f.length())
                if len % 2 ~= 0 then len = len - 1 end
                table.insert(validItems, { file = f, length = len })
                totalPcmBytes = totalPcmBytes + len
            end
        end

        if #validItems > 1 and pauseBytes > 0 then
            totalPcmBytes = totalPcmBytes + ((#validItems - 1) * pauseBytes)
        end
        if totalPcmBytes <= 0 then error("Audio data is empty") end

        totalDurationSec = totalPcmBytes / 48000.0
        local fos = FileOutputStream(File(finalPath))
        M.writeWavHeader(fos, totalPcmBytes)

        local copyBuf = byte[8192]
        local silenceBuf = (pauseBytes > 0) and byte[pauseBytes] or nil

        for idx, item in ipairs(validItems) do
            local fis = FileInputStream(item.file)
            local rem = item.length
            while rem > 0 do
                local r = fis.read(copyBuf, 0, math.min(8192, rem))
                if not r or r <= 0 then break end
                fos.write(copyBuf, 0, r)
                rem = rem - r
            end
            fis.close()
            if idx < #validItems and silenceBuf then
                fos.write(silenceBuf, 0, pauseBytes)
            end
        end

        fos.flush()
        fos.close()
        S.generatedAudioPath = finalPath
    end)

    if not okMerge or not S.generatedAudioPath then
        M.logIssue("MergeWAV", tostring(errMerge))
        return false, tostring(errMerge)
    end
    return true, totalDurationSec
end

-- Background Music (mixed on the phone, no extra API use)

M.TRACK = {
    headlines = "News Headlines", desk = "News Desk (soft news)",
    pad = "Soft Pad (calm)", bells = "Gentle Bells", harp = "Morning Harp (calm)",
    strings = "Warm Strings (story)", horizon = "Wide Horizon (documentary)",
    bounce = "Bright Bounce (happy)", tension = "Deep Tension", clock = "Ticking Clock (suspense)"
}
local T = M.TRACK
M.MUSIC_LIST = { "Off", T.headlines, T.desk, T.pad, T.bells, T.harp, T.strings, T.horizon,
    T.bounce, T.tension, T.clock, "Choose your own music" }
M.MUSIC_OWN = M.MUSIC_LIST[#M.MUSIC_LIST]
-- Loudness of Play Sample for each volume choice
M.PREVIEW_LEVEL = { Low = 0.25, Medium = 0.5, High = 1.0 }
M.VOLUME_LIST = { "Low", "Medium", "High" }
-- Average loudness the music is set to under the voice (16-bit scale)
M.VOLUME_RMS = { Low = 300, Medium = 650, High = 1200 }
M.MUSIC_RATE = 24000
M.MUSIC_MAX_SECONDS = 180

function M.musicDir()
    local d = M.baseStorageDir.getPath() .. "/music"
    local f = File(d)
    if not f.exists() then f.mkdirs() end
    return d
end

function M.loadMusic()
    local name = M.prefs.getString("music_name", "Off")
    local known = false
    for _, v in ipairs(M.MUSIC_LIST) do if v == name then known = true end end
    local vol = M.prefs.getString("music_volume", "Low")
    if not M.VOLUME_RMS[vol] then vol = "Low" end
    M.music = { name = known and name or "Off", path = M.prefs.getString("music_path", ""), volume = vol }
end

function M.saveMusic(name, path, volume)
    local ed = M.prefs.edit()
    ed.putString("music_name", name)
    ed.putString("music_path", path or "")
    ed.putString("music_volume", volume)
    ed.commit()
    M.music = { name = name, path = path or "", volume = volume }
end

function M.describeMusic(name, path, volume)
    if name == "Off" then return "Off" end
    local label = name
    if name == M.MUSIC_OWN then label = tostring(path):match("([^/]+)$") or "no file chosen" end
    return label .. ", volume " .. volume
end

function M.isAudioName(name)
    local ext = tostring(name):lower():match("%.([%w]+)$")
    local ok = { mp3 = true, m4a = true, aac = true, wav = true, ogg = true, opus = true, flac = true, amr = true }
    return ext ~= nil and ok[ext] == true
end

-- Runs step() again and again without freezing the screen. step returns true when finished.
function M.runSteps(step, done)
    local function tick()
        local ok, finished = pcall(step)
        if not ok then done(false, tostring(finished)) return end
        if finished then done(true) else M.delay(3, tick) end
    end
    M.delay(3, tick)
end

-- Built-in tracks are generated here: original tones, nothing downloaded, no license needed.
-- Every note that runs past the end wraps round to the start, so each track repeats without a seam.
function M.makeBuiltInTrack(name, done)
    local rate, secs = M.MUSIC_RATE, 12
    local total = rate * secs
    local path = M.musicDir() .. "/builtin2_" .. name:gsub("%W+", "_") .. ".pcm"
    if File(path).exists() and File(path).length() >= total * 2 then done(path) return end

    local tau, sin, min, exp, floor = 2 * math.pi, math.sin, math.min, math.exp, math.floor
    local events = {}
    local function hz(note) return 440 * 2 ^ ((note - 69) / 12) end
    -- A note: start and length in seconds, fade times, optional ring-down and overtones
    local function add(start, len, note, amp, att, rel, decay, bright)
        events[#events + 1] = { s = floor(start * rate), n = floor(len * rate), f = hz(note), a = amp,
            att = att or 0.01, rel = rel or 0.05, decay = decay or 0, bright = bright or 0 }
    end
    -- A held tone across the whole loop (whole number of cycles), with an optional slow swell
    local function hold(note, amp, swells)
        events[#events + 1] = { s = 0, n = total, f = floor(hz(note) * secs + 0.5) / secs, a = amp,
            hold = true, swells = swells or 0, bright = 0 }
    end
    local function chord(start, len, notes, amp, att, rel, decay, bright)
        for _, n in ipairs(notes) do add(start, len, n, amp, att, rel, decay, bright) end
    end
    local seed = 12345
    local function tick(start, amp, len)
        events[#events + 1] = { s = floor(start * rate), n = floor((len or 0.04) * rate), a = amp, noise = true }
    end

    local T = M.TRACK
    if name == T.pad then
        for i, c in ipairs({ {60,64,67}, {57,60,64}, {53,57,60}, {55,59,62} }) do
            chord((i - 1) * 3, 3.8, c, 1, 0.8, 0.8)
        end
    elseif name == T.bells then
        for i, n in ipairs({72,76,79,81,79,76,74,76, 72,76,79,84,81,79,76,74}) do
            add((i - 1) * 0.75, 1.6, n, 1, 0.01, 0.3, 3, 0.3)
        end
    elseif name == T.tension then
        hold(33, 1, 3) hold(40, 0.7, 2) hold(46, 0.4, 5)
    elseif name == T.headlines then
        local roots = { 45, 45, 41, 43, 45, 45 }
        for bar = 0, 5 do
            local r = roots[bar + 1]
            for k = 0, 7 do
                add(bar * 2 + k * 0.25, 0.22, r + ({24,31,36,31,24,31,36,31})[k + 1], 0.7, 0.005, 0.05, 9, 0.5)
            end
            for k = 0, 3 do
                add(bar * 2 + k * 0.5, 0.45, r, 1, 0.01, 0.08, 4, 0.4)
                tick(bar * 2 + k * 0.5 + 0.25, 0.25)
            end
            chord(bar * 2, 0.7, { r + 24, r + 27, r + 31 }, 0.4, 0.02, 0.3, 2, 0.4)
        end
    elseif name == T.desk then
        for bar = 0, 5 do
            local r = ({ 50, 48, 46, 48, 50, 53 })[bar + 1]
            chord(bar * 2, 2.4, { r, r + 7, r + 12 }, 0.45, 0.4, 0.4)
            for k = 0, 7 do add(bar * 2 + k * 0.25, 0.2, r + (k % 2 == 0 and 19 or 24), 0.5, 0.005, 0.05, 12, 0.2) end
        end
    elseif name == T.harp then
        for i, c in ipairs({ {60,64,67,72}, {57,60,64,69}, {53,57,60,65}, {55,59,62,67} }) do
            for k = 0, 11 do
                add((i - 1) * 3 + k * 0.25, 1.4, c[({1,2,3,4,3,2,1,2,3,4,3,2})[k + 1]], 1, 0.005, 0.2, 3.5, 0.25)
            end
        end
    elseif name == T.strings then
        for i, c in ipairs({ {45,57,60,64}, {41,57,60,65}, {48,55,60,64}, {43,55,59,62} }) do
            chord((i - 1) * 3, 4, c, 1, 1.0, 1.0, 0, 0.35)
        end
    elseif name == T.bounce then
        local prog = { {48,64,67,72}, {53,65,69,72}, {55,62,67,71}, {48,64,67,72}, {53,65,69,72}, {55,62,67,71} }
        local tune = { 76,79,81,79, 77,81,84,81, 74,79,83,79, 76,79,84,79, 81,77,81,84, 83,79,74,71 }
        for bar = 0, 5 do
            local c = prog[bar + 1]
            for k = 0, 1 do
                add(bar * 2 + k, 0.45, c[1] - k * 5, 1, 0.01, 0.08, 4, 0.3)
                chord(bar * 2 + k + 0.5, 0.3, { c[2], c[3], c[4] }, 0.3, 0.01, 0.08, 5)
            end
            for k = 0, 3 do add(bar * 2 + k * 0.5, 0.4, tune[bar * 4 + k + 1], 0.55, 0.01, 0.1, 5, 0.2) end
        end
    elseif name == T.clock then
        hold(36, 0.8, 2) hold(43, 0.4, 3)
        for k = 0, 23 do tick(k * 0.5, (k % 2 == 0) and 0.9 or 0.55, 0.03) end
        for k = 0, 3 do add(k * 3 + 1.5, 1.4, ({63,62,63,66})[k + 1], 0.35, 0.3, 0.6) end
    else -- Wide Horizon (documentary)
        for i, c in ipairs({ {50,57,62,66}, {47,54,59,62}, {43,50,55,59}, {45,52,57,61} }) do
            chord((i - 1) * 3, 4.2, c, 0.8, 1.2, 1.2)
        end
        for i, n in ipairs({74,78,76,73,71,74,73,69}) do add((i - 1) * 1.5, 2.2, n, 0.45, 0.2, 0.8, 1) end
    end

    local mixBuf = {}
    local e, k, ready, outPos, peak, out = 1, 0, 0, 0, 0, nil
    M.runSteps(function()
        -- 1. clear, 2. add the notes, 3. write the file: a little at a time
        if ready < total then
            for i = ready, min(total, ready + 24000) - 1 do mixBuf[i] = 0 end
            ready = ready + 24000
            return false
        end
        if e <= #events then
            local budget = 16000
            while budget > 0 and e <= #events do
                local ev = events[e]
                local last = min(ev.n, k + budget) - 1
                for j = k, last do
                    local t = j / rate
                    local v
                    if ev.noise then
                        seed = (seed * 1103515245 + 12345) % 2147483648
                        v = (seed / 1073741824 - 1) * exp(-90 * t)
                    else
                        local env
                        if ev.hold then
                            env = 1
                            if ev.swells > 0 then env = 0.65 + 0.35 * sin(tau * ev.swells * j / total) end
                        else
                            env = min(1, t / ev.att, (ev.n - j) / rate / ev.rel)
                            if ev.decay > 0 then env = env * exp(-ev.decay * t) end
                        end
                        local w = tau * ev.f * t
                        v = sin(w)
                        if ev.bright > 0 then v = v + ev.bright * sin(2 * w) end
                        v = v * env
                    end
                    local at = (ev.s + j) % total
                    mixBuf[at] = mixBuf[at] + v * ev.a
                end
                budget = budget - (last - k + 1)
                k = last + 1
                if k >= ev.n then e, k = e + 1, 0 end
            end
            return false
        end
        if not out then
            for i = 0, total - 1 do
                local a = mixBuf[i]
                if a < 0 then a = -a end
                if a > peak then peak = a end
            end
            out = assert(io.open(path, "wb"))
        end
        local buf = {}
        for i = 1, 8000 do
            if outPos >= total then break end
            buf[i] = string.pack("<i2", floor(mixBuf[outPos] * 9000 / peak))
            outPos = outPos + 1
        end
        out:write(table.concat(buf))
        return outPos >= total
    end, function(ok, err)
        if out then out:close() end
        if ok then done(path) else File(path).delete() done(nil, err) end
    end)
end

-- Own music: Android decodes it, then it is turned into 24 kHz mono (first 3 minutes, looped)
function M.prepareOwnMusic(inPath, done)
    local src = File(inPath)
    if not src.exists() then done(nil, "Music file not found") return end
    local tag = M.hashText(inPath .. "|" .. tostring(src.length()))
    local outPath = M.musicDir() .. "/own_" .. tag .. ".pcm"
    local rawPath = M.musicDir() .. "/own_decode.tmp"
    if File(outPath).exists() and File(outPath).length() > 100 then done(outPath) return end

    local extractor, codec, fos, rate, chans
    local function closeDecoder()
        pcall(function() fos.close() end)
        pcall(function() codec.stop() codec.release() end)
        pcall(function() extractor.release() end)
    end

    local ok, err = pcall(function()
        extractor = MediaExtractor()
        extractor.setDataSource(inPath)
        local format
        for i = 0, extractor.getTrackCount() - 1 do
            local f = extractor.getTrackFormat(i)
            local mime = tostring(f.getString("mime"))
            if mime:find("^audio/") then
                format = f
                extractor.selectTrack(i)
                break
            end
        end
        if not format then error("No audio in this file") end
        rate = format.getInteger("sample-rate")
        chans = format.getInteger("channel-count")
        codec = MediaCodec.createDecoderByType(format.getString("mime"))
        codec.configure(format, nil, nil, 0)
        codec.start()
        fos = FileOutputStream(rawPath)
    end)
    if not ok then closeDecoder() done(nil, tostring(err)) return end

    local info = MediaCodec.BufferInfo()
    local inputDone, idle, written = false, 0, 0

    local function convert()
        local raw = assert(io.open(rawPath, "rb"))
        local out = assert(io.open(outPath .. ".part", "wb"))
        local frame = chans * 2
        local ratio = rate / M.MUSIC_RATE
        local srcPos, outCount = 0, 0
        local carry, carryStart = "", 0
        M.runSteps(function()
            local buf = {}
            for k = 1, 4000 do
                if outCount >= M.MUSIC_RATE * M.MUSIC_MAX_SECONDS then out:write(table.concat(buf)) return true end
                local index = math.floor(srcPos)
                local off = (index - carryStart) * frame
                while off + frame > #carry do
                    local more = raw:read(65536)
                    if not more then out:write(table.concat(buf)) return true end
                    local drop = math.min(off, #carry) // frame * frame
                    carry = carry:sub(drop + 1) .. more
                    carryStart = carryStart + drop // frame
                    off = (index - carryStart) * frame
                end
                local v = string.unpack("<i2", carry, off + 1)
                if chans >= 2 then v = (v + string.unpack("<i2", carry, off + 3)) // 2 end
                buf[k] = string.pack("<i2", v)
                srcPos = srcPos + ratio
                outCount = outCount + 1
            end
            out:write(table.concat(buf))
            return false
        end, function(okConv, convErr)
            raw:close()
            out:close()
            File(rawPath).delete()
            if okConv and outCount > 0 then
                File(outPath .. ".part").renameTo(File(outPath))
                done(outPath)
            else
                done(nil, convErr or "Music file is empty")
            end
        end)
    end

    M.runSteps(function()
        for step = 1, 12 do
            if not inputDone then
                local inIdx = codec.dequeueInputBuffer(1000)
                if inIdx >= 0 then
                    local size = extractor.readSampleData(codec.getInputBuffer(inIdx), 0)
                    if size < 0 then
                        codec.queueInputBuffer(inIdx, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                        inputDone = true
                    else
                        codec.queueInputBuffer(inIdx, 0, size, extractor.getSampleTime(), 0)
                        extractor.advance()
                    end
                end
            end
            local outIdx = codec.dequeueOutputBuffer(info, 1000)
            if outIdx >= 0 then
                idle = 0
                if info.size > 0 then
                    if written == 0 then
                        pcall(function()
                            local f = codec.getOutputFormat()
                            rate = f.getInteger("sample-rate")
                            chans = f.getInteger("channel-count")
                        end)
                    end
                    local ob = codec.getOutputBuffer(outIdx)
                    ob.position(info.offset)
                    ob.limit(info.offset + info.size)
                    local bytes = byte[info.size]
                    ob.get(bytes)
                    fos.write(bytes)
                    written = written + info.size
                end
                codec.releaseOutputBuffer(outIdx, false)
                if (info.flags & MediaCodec.BUFFER_FLAG_END_OF_STREAM) ~= 0 then return true end
                if written >= rate * chans * 2 * M.MUSIC_MAX_SECONDS then return true end
            else
                idle = idle + 1
                if inputDone and idle > 60 then return true end
            end
        end
        return false
    end, function(okDec, decErr)
        closeDecoder()
        if not okDec or written == 0 then
            done(nil, decErr or "Could not decode this music file")
            return
        end
        local okC, errC = pcall(convert)
        if not okC then done(nil, tostring(errC)) end
    end)
end

-- Cut quiet intros and fade-outs, then blend the end into the start so the repeat has no gap or click.
-- Returns where the usable part starts and ends, and how long the blend is (in samples).
function M.findLoop(music)
    local count = #music // 2
    local win = M.MUSIC_RATE // 10
    local levels, total = {}, 0
    for w = 0, count // win - 1 do
        local sum = 0
        for i = w * win, (w + 1) * win - 1, 8 do
            local v = string.unpack("<i2", music, i * 2 + 1)
            sum = sum + v * v
        end
        levels[#levels + 1] = math.sqrt(sum / (win // 8))
        total = total + sum
    end
    if #levels == 0 then return 0, count, 0 end
    local threshold = 0.35 * math.sqrt(total / (#levels * (win // 8)))
    local first, last = 1, #levels
    while first < last and levels[first] < threshold do first = first + 1 end
    while last > first and levels[last] < threshold do last = last - 1 end
    local from, to = (first - 1) * win, last * win
    if to - from < M.MUSIC_RATE * 4 then from, to = 0, count end
    local blend = math.min(M.MUSIC_RATE * 3, (to - from) // 4)
    return from, to, blend
end

-- Lay the looped music under the finished voice WAV, with a short fade in and out
function M.mixMusicUnder(voicePath, musicPath, volume, ownFile, done)
    local mf = assert(io.open(musicPath, "rb"))
    local music = mf:read("*a")
    mf:close()
    local count = #music // 2
    if count < 1 then done(nil, "Music is empty") return end

    -- built-in tracks already repeat exactly; only your own songs need trimming and blending
    local from, to, blend = 0, count, 0
    if ownFile then from, to, blend = M.findLoop(music) end
    local loopLen = to - from - blend
    local sum, n = 0, 0
    for i = from, to - 1, 7 do
        local v = string.unpack("<i2", music, i * 2 + 1)
        sum = sum + v * v
        n = n + 1
    end
    local rms = math.sqrt(sum / n)
    if rms < 1 then done(nil, "Music is silent") return end
    local gain = M.VOLUME_RMS[volume] / rms

    local voice = assert(io.open(voicePath, "rb"))
    local header = voice:read(44)
    local dataLen = string.unpack("<I4", header, 41)
    local outPath = M.baseStorageDir.getPath() .. "/gemini_music_" .. os.time() .. ".wav"
    local out = assert(io.open(outPath, "wb"))
    out:write(header)
    local total = dataLen // 2
    local pos, mpos, wrapped = 0, 0, false
    local fadeIn, fadeOut = M.MUSIC_RATE // 2, M.MUSIC_RATE * 3 // 2

    M.runSteps(function()
        local want = math.min(6000, total - pos)
        local chunk = voice:read(want * 2)
        if not chunk or #chunk < 2 then return true end
        local buf = {}
        for k = 1, #chunk // 2 do
            local v = string.unpack("<i2", chunk, k * 2 - 1)
            local m = string.unpack("<i2", music, (from + mpos) * 2 + 1)
            -- from the second round on, the start is blended with the end of the previous round
            if wrapped and mpos < blend then
                local a = (mpos / blend) * (math.pi / 2)
                local tail = string.unpack("<i2", music, (from + loopLen + mpos) * 2 + 1)
                m = m * math.sin(a) + tail * math.cos(a)
            end
            local env = 1
            if pos < fadeIn then env = pos / fadeIn
            elseif total - pos < fadeOut then env = (total - pos) / fadeOut end
            local x = math.floor(v + m * gain * env)
            if x > 32767 then x = 32767 elseif x < -32768 then x = -32768 end
            buf[k] = string.pack("<i2", x)
            pos = pos + 1
            mpos = mpos + 1
            if mpos >= loopLen then mpos, wrapped = 0, true end
        end
        out:write(table.concat(buf))
        M.updateProgress(95, "Adding background music " .. tostring(math.floor(pos * 100 / total)) .. "%", false)
        return pos >= total
    end, function(ok, err)
        voice:close()
        out:close()
        if ok then done(outPath) else File(outPath).delete() done(nil, err) end
    end)
end

-- Adds the saved music to S.generatedAudioPath. If anything fails, the voice-only audio stays.
function M.applyMusic(done)
    local m = M.music
    if not m or m.name == "Off" then done() return end
    local voicePath = S.generatedAudioPath

    local function fail(err)
        M.logIssue("Music", tostring(err))
        M.speakOnly("Music could not be added. The audio is ready without music.")
        done()
    end

    local function mix(musicPath, err)
        if not musicPath then fail(err) return end
        local ok, e = pcall(M.mixMusicUnder, voicePath, musicPath, m.volume, m.name == M.MUSIC_OWN, function(outPath, mixErr)
            if not outPath then fail(mixErr) return end
            pcall(function() File(voicePath).delete() end)
            S.generatedAudioPath = outPath
            done()
        end)
        if not ok then fail(e) end
    end

    M.updateProgress(95, "Adding background music...", true)
    local ok, e
    if m.name == M.MUSIC_OWN then
        ok, e = pcall(M.prepareOwnMusic, m.path, mix)
    else
        ok, e = pcall(M.makeBuiltInTrack, m.name, mix)
    end
    if not ok then fail(e) end
end

-- A WAV copy of a built-in track, two rounds long, so the repeat can be heard in the sample
function M.makePreviewWav(pcmPath)
    local f = assert(io.open(pcmPath, "rb"))
    local data = f:read("*a")
    f:close()
    local path = M.musicDir() .. "/preview.wav"
    local out = assert(io.open(path, "wb"))
    local size = #data * 2
    out:write(string.pack("<c4I4c4c4I4I2I2I4I4I2I2c4I4", "RIFF", size + 36, "WAVE", "fmt ", 16, 1, 1,
        M.MUSIC_RATE, M.MUSIC_RATE * 2, 2, 16, "data", size))
    out:write(data)
    out:write(data)
    out:close()
    return path
end

-- Play Sample, volume and Save Music for one track. onClose(savedOrNot, wantsAnotherFile)
function M.showMusicDialog(name, path, volume, onClose)
    local views = {}
    local player, closed = nil, false
    local own = name == M.MUSIC_OWN
    local layout = {
        LinearLayout,
        orientation = "vertical",
        padding = "18dp",
        layout_width = "fill",
        layout_height = "wrap",
        { TextView, id = "trackText", text = "", textSize = 14, textColor = "#222222", paddingBottom = "8dp" },
        { Button, id = "playSampleBtn", text = "PLAY SAMPLE", layout_width = "fill", layout_height = "wrap" },
        { Button, id = "stopSampleBtn", text = "STOP", layout_width = "fill", layout_height = "wrap" },
        { TextView, text = "Volume:", textSize = 13, textColor = "#333333", paddingTop = "8dp" },
        { Spinner, id = "dlgVolumeSpin", layout_width = "fill", layout_height = "wrap", layout_marginBottom = "8dp" },
        { Button, id = "anotherBtn", text = "CHOOSE ANOTHER FILE", layout_width = "fill", layout_height = "wrap", visibility = View.GONE },
        { Button, id = "dlgSaveBtn", text = "SAVE MUSIC", layout_width = "fill", layout_height = "wrap" },
        { Button, id = "dlgCancelBtn", text = "CANCEL", layout_width = "fill", layout_height = "wrap" }
    }
    local dlg = LuaDialog(context)
    dlg.setTitle("Background music")
    dlg.setView(loadlayout(layout, views))
    dlg.setCancelable(false)
    views.trackText.setText(own and (tostring(path):match("([^/]+)$") or name) or name)
    if own then views.anotherBtn.setVisibility(View.VISIBLE) end

    local adapter = ArrayAdapter(context, android.R.layout.simple_spinner_item, M.VOLUME_LIST)
    adapter.setDropDownViewResource(android.R.layout.simple_spinner_dropdown_item)
    views.dlgVolumeSpin.setAdapter(adapter)
    for i, v in ipairs(M.VOLUME_LIST) do
        if v == volume then views.dlgVolumeSpin.setSelection(i - 1) break end
    end

    local function applyLevel()
        if player then pcall(function() player.setVolume(M.PREVIEW_LEVEL[volume], M.PREVIEW_LEVEL[volume]) end) end
    end
    views.dlgVolumeSpin.onItemSelectedListener = {
        onItemSelected = function(p, v, pos)
            if M.VOLUME_LIST[pos + 1] then volume = M.VOLUME_LIST[pos + 1] applyLevel() end
        end
    }

    local function stop()
        if player then
            pcall(function() player.stop() end)
            pcall(function() player.release() end)
            player = nil
        end
    end
    local function play(file)
        stop()
        local ok = pcall(function()
            player = MediaPlayer()
            player.setDataSource(file)
            player.prepare()
            applyLevel()
            player.start()
        end)
        if not ok then M.speakOnly("This file cannot be played.") end
    end

    local preparing = false
    views.playSampleBtn.onClick = M.safe("playSample", function()
        if own then play(path) return end
        if preparing then return end
        preparing = true
        M.speakOnly("Preparing sample.")
        M.makeBuiltInTrack(name, function(pcm)
            preparing = false
            if closed then return end
            if not pcm then M.speakOnly("Sample could not be made.") return end
            local ok, wav = pcall(M.makePreviewWav, pcm)
            if ok then play(wav) end
        end)
    end)
    views.stopSampleBtn.onClick = M.safe("stopSample", stop)

    local function close(saved, another)
        closed = true
        stop()
        dlg.dismiss()
        onClose(saved, another)
    end
    views.dlgSaveBtn.onClick = M.safe("saveMusic", function()
        if S.isGenerating then M.speakOnly("Please wait for the current task to finish.") return end
        M.saveMusic(name, path, volume)
        M.speakOnly("Music saved: " .. M.describeMusic(name, path, volume))
        close(true)
    end)
    views.anotherBtn.onClick = M.safe("anotherFile", function() close(false, true) end)
    views.dlgCancelBtn.onClick = M.safe("cancelMusic", function() close(false) end)
    dlg.show()
end

function M.onAudioReadyUI(totalDurationSec, labelPrefix)
    M.applyMusic(function()
        S.currentDurationStr = M.formatDurationText(totalDurationSec)
        S.isGenerating = false
        M.updateProgress(100, labelPrefix .. ' ready (' .. S.currentDurationStr .. ')', true)
        S.route = 'ready'
        M.runOnUi(function()
            local ok = pcall(S.showResult or M.showResult)
            if not ok then S.route = 'ready'; M.speakOnly('Open the plugin to play or save your audio.') end
        end)
    end)
end

-- Text & Script Parsers

function M.extractSpeakerAndBody(rawLine)
    local l = M.trim(rawLine):gsub("^[%*%-%•%d%.%)%s]+", ""):gsub("%*", ""):gsub("%b[]", "")
    l = M.trim(l)
    if l == "" then return nil, "" end

    local spk, body = nil, l
    if l:match("^[Ss]peaker%s*1%s*[:%-–—]") then
        spk, body = "Speaker1", M.trim(l:gsub("^[Ss]peaker%s*1%s*[:%-–—]+", ""))
    elseif l:match("^[Ss]peaker%s*2%s*[:%-–—]") then
        spk, body = "Speaker2", M.trim(l:gsub("^[Ss]peaker%s*2%s*[:%-–—]+", ""))
    elseif l:match("^[Hh]ost%s*1%s*[:%-–—]") then
        spk, body = "Speaker1", M.trim(l:gsub("^[Hh]ost%s*1%s*[:%-–—]+", ""))
    elseif l:match("^[Hh]ost%s*2%s*[:%-–—]") then
        spk, body = "Speaker2", M.trim(l:gsub("^[Hh]ost%s*2%s*[:%-–—]+", ""))
    elseif l:match("^[Mm]ale%s*[:%-–—]") then
        spk, body = "Speaker1", M.trim(l:gsub("^[Mm]ale%s*[:%-–—]+", ""))
    elseif l:match("^[Ff]emale%s*[:%-–—]") then
        spk, body = "Speaker2", M.trim(l:gsub("^[Ff]emale%s*[:%-–—]+", ""))
    end

    body = M.trim(body:gsub("[Ss]peaker%s*[12]%s*:?", ""):gsub("[Hh]ost%s*[12]%s*:?", ""))
    return spk, body
end

function M.normalizeBcScript(rawText)
    local text = tostring(rawText or ""):gsub("\r\n", "\n")
    local sec = text:match("%-%-%-%s*Script%s*%-%-%-\n?(.*)")
    if sec then text = sec end

    local lines, count = {}, 0
    for line in text:gmatch("[^\n]+") do
        local spk, body = M.extractSpeakerAndBody(line)
        if spk and body ~= "" then
            count = count + 1
            table.insert(lines, spk .. ": " .. body)
        end
    end
    if count >= 2 then return true, table.concat(lines, "\n") end
    return false, nil
end

function M.parseBcTurnsIntoChunks(scriptText)
    local allTurns, lastSpk = {}, "Speaker1"
    for line in scriptText:gmatch("[^\n]+") do
        local spk, body = M.extractSpeakerAndBody(line)
        if body ~= "" then
            spk = spk or lastSpk
            lastSpk = spk
            table.insert(allTurns, { speaker = spk, text = body })
        end
    end

    local chunks, cur, chars = {}, {}, 0
    for _, t in ipairs(allTurns) do
        table.insert(cur, t)
        chars = chars + #t.text
        if #cur >= 18 or chars >= 2200 then
            table.insert(chunks, cur)
            cur, chars = {}, 0
        end
    end
    if #cur > 0 then table.insert(chunks, cur) end
    return chunks
end

function M.normalizeSingleChunk(chunk)
    chunk = chunk:gsub("!+", "."):gsub("%?+", "?"):gsub("؟+", "؟")
    chunk = chunk:gsub("%.%.%.+", "."):gsub("—", ", "):gsub("%-%-+", ", ")
    chunk = chunk:gsub("[\"\'“”‘’«»%*]", ""):gsub("\n+", " "):gsub("%s+", " ")
    chunk = M.trim(chunk)
    local l1, l2, l3 = string.sub(chunk, -1), string.sub(chunk, -2), string.sub(chunk, -3)
    if l1 ~= "." and l1 ~= "?" and l2 ~= "۔" and l2 ~= "؟" and l3 ~= "।" then
        chunk = chunk .. "."
    end
    return chunk
end

function M.findCleanBoundary(str, targetBytePos)
    local len = #str
    if targetBytePos >= len or targetBytePos <= 1 then return len end
    local minB = math.max(1, targetBytePos - 450)
    local maxB = math.min(len, targetBytePos + 450)

    local bestPos, bestDist = nil, 999999
    for i = minB, maxB do
        local c = string.sub(str, i, i)
        local isEnd, endIdx = false, i
        if c == "." or c == "?" or c == "!" or c == "\n" then
            isEnd = true
        else
            local b1, b2, b3 = string.byte(str, i, i + 2)
            if (b1 == 219 and b2 == 148) or (b1 == 216 and b2 == 159) then
                isEnd, endIdx = true, i + 1
            elseif b1 == 224 and b2 == 165 and b3 == 164 then
                isEnd, endIdx = true, i + 2
            end
        end
        if isEnd then
            local dist = math.abs(endIdx - targetBytePos)
            if dist < bestDist then bestDist, bestPos = dist, endIdx end
        end
    end
    if bestPos then return bestPos end

    local sMin, sMax = math.max(1, targetBytePos - 700), math.min(len, targetBytePos + 700)
    for i = sMin, sMax do
        local c = string.sub(str, i, i)
        if c == " " or c == "\t" or c == "\n" then
            local dist = math.abs(i - targetBytePos)
            if dist < bestDist then bestDist, bestPos = dist, i end
        end
    end
    if bestPos then return bestPos end

    local pos = targetBytePos
    while pos < len do
        local b = string.byte(str, pos + 1)
        if not b or b < 128 or b >= 192 then break end
        pos = pos + 1
    end
    return pos
end

function M.splitSingleTextIntoChunks(text)
    local t = M.trim(tostring(text or ""):gsub("\r\n", "\n"))
    if t == "" then return {} end

    local totalChars = M.utf8CharCount(t)
    if totalChars <= 3100 then
        return { M.normalizeSingleChunk(t) }
    end

    local numParts = math.max(1, math.ceil(totalChars / M.TARGET_CHARS_PER_PART))
    local rawChunks, remaining, partsLeft = {}, t, numParts

    while partsLeft > 1 and #remaining > 0 do
        local cut = M.findCleanBoundary(remaining, math.floor(#remaining / partsLeft))
        local c = M.trim(string.sub(remaining, 1, cut))
        if c ~= "" then table.insert(rawChunks, c) end
        remaining = M.trim(string.sub(remaining, cut + 1))
        partsLeft = partsLeft - 1
    end
    if #remaining > 0 then table.insert(rawChunks, remaining) end

    if #rawChunks > 1 and M.utf8CharCount(rawChunks[#rawChunks]) < 400 then
        rawChunks[#rawChunks - 1] = rawChunks[#rawChunks - 1] .. " " .. rawChunks[#rawChunks]
        table.remove(rawChunks, #rawChunks)
    end

    local finalChunks = {}
    for _, c in ipairs(rawChunks) do
        table.insert(finalChunks, M.normalizeSingleChunk(c))
    end
    return finalChunks
end

-- STEP A: DEDICATED "CREATE SCRIPT" ENGINE (Writes Script Only)

function M.startCreateScriptJob(inputText)
    S.isWritingScript = true
    M.refreshActionButtons()

    local isSingle = (M.cfg.mode == M.MODE_LIST[1])
    local lang = M.cfg.lang
    local mins = M.getEffectiveMinutes()
    local targetWords = mins * 145
    local targetTurns = math.max(8, mins * 7)

    local headers = HashMap()
    headers.put("Content-Type", "application/json")

    local function failScript(msg)
        S.isWritingScript = false
        if S.ui and S.ui.textInput then M.runOnUi(function() if S.ui and S.ui.textInput then S.ui.textInput.setEnabled(true) end end) end
        M.logIssue("CreateScript", msg)
        M.updateProgress(0, msg, true)
        M.refreshActionButtons()
    end

    M.updateProgress(10, "Finding active script model...", true)

    M.discoverWorkingScriptModels(function(models, discErr)
        if discErr or not models or #models == 0 then
            failScript(discErr or "No active script model found.")
            return
        end

        local prompt
        if isSingle then
            prompt = table.concat({
                "Write a complete, engaging single-narrator script or story based on the user's input.",
                "If the user provided an existing script with instructions to improve it, rewrite and improve it accordingly.",
                "Language: " .. lang .. ".",
                "Style / Mood: " .. (M.cfg.singleStyle == M.CUSTOM_STYLE_NAME and "Default / Normal" or M.cfg.singleStyle) .. ".",
                "Target Length: " .. tostring(mins) .. " minute(s) (approx " .. tostring(targetWords) .. " words).",
                "STRICT RULES:",
                "1. Do NOT use markdown stars (*), headings (#), brackets [], or emojis.",
                "2. Output ONLY clean spoken narration text ready for voiceover.",
                "User Input / Topic:",
                inputText
            }, "\n")
        else
            prompt = table.concat({
                "Write a natural, realistic 2-host podcast/broadcast conversation between Speaker1 (Male) and Speaker2 (Female).",
                "If the user provided an existing script with instructions to improve it, rewrite and improve it accordingly.",
                "Language: " .. lang .. ".",
                "Mood / Style: " .. M.cfg.bcMood .. ".",
                "Target Length: " .. tostring(mins) .. " minute(s) (approx " .. tostring(targetTurns) .. " dialogue turns, ~" .. tostring(targetWords) .. " words).",
                "STRICT RULES:",
                "1. Every single line MUST start with either 'Speaker1: ' or 'Speaker2: '.",
                "2. NEVER write 'Speaker1', 'Speaker2', 'Speaker 1', 'Speaker 2', 'Host 1', or 'Host 2' inside the spoken dialogue.",
                "3. Do NOT use brackets [], parentheses (), asterisks *, emojis, or stage directions like [laughs]. Express humor, jokes, or emotion naturally through the spoken words.",
                "4. Output ONLY the clean dialogue lines with no intro/outro titles.",
                "User Input / Topic:",
                inputText
            }, "\n")
        end

        local function tryModel(idx, keyTries)
            keyTries = keyTries or 1
            local curM = models[idx]
            if not curM then
                failScript("All script models failed. Please try again.")
                return
            end

            M.updateProgress(35, "Writing " .. tostring(mins) .. " min script (" .. curM .. ")...", false)
            local url = "https://generativelanguage.googleapis.com/v1beta/models/" .. curM .. ":generateContent?key=" .. M.currentKey()
            local payload = { contents = { { role = "user", parts = { { text = prompt } } } } }

            local okS, errS = M.httpPost(url, cjson.encode(payload), headers, function(code, content)
                if M.isKeyError(code, content) and keyTries < M.keyCount() then
                    M.nextKey()
                    M.delay(800, function() tryModel(idx, keyTries + 1) end)
                    return
                end
                if (code == 404 or code == 429 or code == 503 or code == 400 or code == -1) and idx < #models then
                    M.updateProgress(45, "Switching script model (code " .. tostring(code) .. ")...", false)
                    M.delay(800, function() tryModel(idx + 1) end)
                    return
                end

                if code == 200 then
                    local okJ, data = pcall(cjson.decode, content)
                    local outText = nil
                    if okJ and data and data.candidates and data.candidates[1]
                        and data.candidates[1].content and data.candidates[1].content.parts
                        and data.candidates[1].content.parts[1] then
                        outText = data.candidates[1].content.parts[1].text
                    end

                    if not outText or M.trim(outText) == "" then
                        failScript("Script returned empty. Please try again.")
                        return
                    end

                    local finalText
                    if isSingle then
                        finalText = M.trim(outText:gsub("%*", ""):gsub("%b[]", ""):gsub("#+", ""))
                    else
                        local _, cleanFmt = M.normalizeBcScript(outText)
                        finalText = cleanFmt or M.trim(outText:gsub("%*", ""):gsub("%b[]", ""))
                    end

                    M.cfg.userText = finalText
                    M.saveDraftText(finalText)
                    M.clearAllResumeData()

                    M.runOnUi(function()
                        if S.ui and S.ui.textInput then
                            M.isUiInitializing = true
                            pcall(function()
                                S.ui.textInput.setText(finalText)
                                if S.ui.charCounter then
                                    S.ui.charCounter.setText(tostring(S.ui.textInput.getText().length()) .. " / " .. M.MAX_CHAR_LIMIT)
                                end
                            end)
                            M.isUiInitializing = false
                        end
                    end)

                    S.isWritingScript = false
                    if S.ui and S.ui.textInput then M.runOnUi(function() if S.ui and S.ui.textInput then S.ui.textInput.setEnabled(true) end end) end
                    M.updateProgress(100, "Script Ready in EditBox! Review it and tap GENERATE AUDIO.", true)
                    M.refreshActionButtons()
                else
                    failScript("Script Error (" .. tostring(code) .. "): " .. tostring(M.extractApiError(content) or "Server error"))
                end
            end)

            if not okS then failScript("Script request failed: " .. tostring(errS)) end
        end

        tryModel(1)
    end)
end

-- STEP B1: SINGLE SPEAKER AUDIO ENGINE (Enhanced Voice Continuity Lock)

function M.startSingleSpeakerAudioJob(inputText)
    S.isGenerating = true
    M.refreshActionButtons()

    local activeJobText = inputText
    local voice = M.cfg.singleVoice
    local style = M.cfg.singleStyle
    local customStyle = M.getCustomStyle()
    local lang = M.cfg.lang
    local primaryModel = M.cfg.model

    local headers = HashMap()
    headers.put("Content-Type", "application/json")

    local ttsQueue = { primaryModel }
    for _, m in ipairs(M.MODEL_LIST) do
        if m ~= primaryModel then table.insert(ttsQueue, m) end
    end

    local function pauseOnError(msg)
        S.isGenerating = false
        M.logIssue("SingleAudio", msg)
        M.updateProgress(S.percent, msg, true)
        M.refreshActionButtons()
    end

    local function runTts(textToSpeak)
        local chunks = M.splitSingleTextIntoChunks(textToSpeak)
        local totalParts = #chunks
        if totalParts == 0 then
            pauseOnError("Text is empty. Cannot generate audio.")
            return
        end

        local ed = M.prefs.edit()
        ed.putString("s_job_tag", M.makeSingleJobTag(activeJobText))
        ed.putString("s_full_text", textToSpeak)
        ed.putInt("s_total_parts", totalParts)
        ed.commit()

        local startIdx = 1
        for i = 1, totalParts do
            local pf = M.getSinglePartFile(i)
            if pf.exists() and pf.length() > 100 then startIdx = i + 1 else break end
        end

        S.partsReady, S.partsTotal = startIdx - 1, totalParts
        M.refreshActionButtons()

        local function finishMerge()
            M.updateProgress(95, "Merging all " .. tostring(totalParts) .. " parts...", false)
            local files = {}
            for i = 1, totalParts do table.insert(files, M.getSinglePartFile(i)) end
            local okM, durOrErr = M.mergePcmFilesToWav(files, M.PAUSE_DURATION_MS, "gemini_single")
            if not okM then
                pauseOnError("Merge error: " .. tostring(durOrErr))
                return
            end
            M.onAudioReadyUI(durOrErr, "Audio")
        end

        if startIdx > totalParts then
            M.updateProgress(95, "All parts saved. Merging audio...", true)
            finishMerge()
            return
        end

        local baseStyle = M.SINGLE_STYLE_TEXT[style] or M.SINGLE_STYLE_TEXT["Default / Normal"]

        local function processChunk(partIdx, ttsIdx, modeIdx, keyTries)
            keyTries = keyTries or 1
            local curModel = ttsQueue[ttsIdx]
            if not curModel then
                pauseOnError("Paused at Part " .. tostring(partIdx) .. "/" .. tostring(totalParts) .. ". Tap RESUME AUDIO to continue.")
                return
            end

            local doneBefore = partIdx - 1
            local remParts = totalParts - doneBefore
            local pct = math.max(5, math.floor((doneBefore / totalParts) * 90))
            M.updateProgress(pct, "Parts: " .. tostring(doneBefore) .. "/" .. tostring(totalParts) .. " done | " .. tostring(remParts) .. " remaining", partIdx == startIdx and modeIdx == 1)

            -- Tight continuity lock across all parts so voice pitch & tone never shift
            local continuityNote = (partIdx > 1)
                and "continuing seamlessly from the previous part with the exact same speaker voice (" .. voice .. "), identical vocal pitch, volume, and speaking speed"
                or "consistent studio speaker (" .. voice .. ") maintaining identical vocal pitch, volume, and speaking speed throughout"

            local stylePrompt = baseStyle .. ", language: " .. lang .. ", " .. continuityNote
            -- A pasted custom style line is sent exactly as written, on every part
            if customStyle ~= "" then stylePrompt = customStyle end

            local url = "https://generativelanguage.googleapis.com/v1beta/models/" .. curModel .. ":generateContent?key=" .. M.currentKey()
            local partObj = { text = chunks[partIdx] }
            if modeIdx == 3 then
                partObj.speechMetadata = { style = stylePrompt }
            else
                partObj.speech_metadata = { style = stylePrompt }
            end

            local genCfg = {
                responseModalities = { "AUDIO" },
                speechConfig = { voiceConfig = { voice = voice } }
            }
            if modeIdx == 1 then
                genCfg.temperature = 0.0
                genCfg.seed = 424242
            elseif modeIdx == 2 then
                genCfg.temperature = 0.05
                genCfg.seed = 424242
            end

            local payload = {
                contents = { { role = "user", parts = { partObj } } },
                generationConfig = genCfg
            }

            local okP, errP = M.httpPost(url, cjson.encode(payload), headers, function(code, content)
                if M.isKeyError(code, content) and keyTries < M.keyCount() then
                    M.nextKey()
                    M.delay(800, function() processChunk(partIdx, ttsIdx, modeIdx, keyTries + 1) end)
                    return
                end
                if code == 400 and modeIdx < 4 and not M.isKeyError(code, content) then
                    M.delay(400, function() processChunk(partIdx, ttsIdx, modeIdx + 1, keyTries) end)
                    return
                end
                if (code == 404 or code == 429 or code == 503 or code == -1) and ttsIdx < #ttsQueue then
                    M.delay(1500, function() processChunk(partIdx, ttsIdx + 1, 1) end)
                    return
                end

                if code == 200 then
                    local okDec, data = pcall(cjson.decode, content)
                    local byteArrays = {}
                    if okDec and data and data.candidates and #data.candidates > 0 then
                        local cand = data.candidates[1]
                        if cand.content and cand.content.parts then
                            for i = 1, #cand.content.parts do
                                local inl = cand.content.parts[i].inlineData or cand.content.parts[i].inline_data
                                if inl and inl.data then
                                    local okB, bArr = pcall(function() return Base64.decode(inl.data, Base64.DEFAULT) end)
                                    if okB and bArr and #bArr > 0 then table.insert(byteArrays, bArr) end
                                end
                            end
                        end
                    end

                    if #byteArrays == 0 then
                        pauseOnError("Part " .. tostring(partIdx) .. " returned empty audio. Tap RESUME AUDIO.")
                        return
                    end

                    local pf = M.getSinglePartFile(partIdx)
                    local okSave, errSave = pcall(function()
                        local fos = FileOutputStream(pf)
                        for i = 1, #byteArrays do
                            local off, len = M.extractCleanPcmSegment(byteArrays[i])
                            if len > 0 then fos.write(byteArrays[i], off, len) end
                        end
                        fos.flush()
                        fos.close()
                    end)

                    if not okSave or not pf.exists() or pf.length() <= 100 then
                        pcall(function() if pf.exists() then pf.delete() end end)
                        pauseOnError("Part " .. tostring(partIdx) .. " save error: " .. tostring(errSave))
                        return
                    end

                    S.partsReady = partIdx
                    local remAfter = totalParts - partIdx
                    local donePct = math.max(5, math.floor((partIdx / totalParts) * 90))
                    M.updateProgress(donePct, "Parts: " .. tostring(partIdx) .. "/" .. tostring(totalParts) .. " done | " .. tostring(remAfter) .. " remaining", false)

                    if partIdx < totalParts then
                        M.delay(1500, function() processChunk(partIdx + 1, 1, 1) end)
                    else
                        finishMerge()
                    end
                else
                    pauseOnError("Part " .. tostring(partIdx) .. " error (" .. tostring(code) .. "): " .. tostring(M.extractApiError(content) or "Server error"))
                end
            end)
            if not okP then pauseOnError("Request failed: " .. tostring(errP)) end
        end

        processChunk(startIdx, 1, 1)
    end

    local _, totalParts, savedText = M.getSingleResumeStatus(inputText)
    if savedText and savedText ~= "" and totalParts > 0 then
        runTts(savedText)
        return
    end

    M.clearSingleResume()
    local bodyOnly = inputText:match("%-%-%-%s*Story%s*%-%-%-\n?(.*)") or inputText
    runTts(M.trim(bodyOnly))
end

-- STEP B2: 2-HOST BROADCAST AUDIO ENGINE (Dual Voice Lock + 5% Steps)

function M.startBroadcastAudioJob(inputText)
    S.isGenerating = true
    M.refreshActionButtons()

    local activeJobText = inputText
    local maleVoice = M.cfg.maleVoice
    local femaleVoice = M.cfg.femaleVoice
    local lang = M.cfg.lang
    local mood = M.cfg.bcMood
    local primaryModel = M.cfg.model

    local headers = HashMap()
    headers.put("Content-Type", "application/json")

    local ttsQueue = { primaryModel }
    for _, m in ipairs(M.MODEL_LIST) do
        if m ~= primaryModel then table.insert(ttsQueue, m) end
    end

    local function pauseOnError(msg)
        S.isGenerating = false
        M.logIssue("BroadcastAudio", msg)
        M.updateProgress(S.percent, msg, true)
        M.refreshActionButtons()
    end

    local function runBcTts(cleanScript)
        local turnChunks = M.parseBcTurnsIntoChunks(cleanScript)
        local totalParts = #turnChunks
        if totalParts == 0 then
            pauseOnError("Script format not found. First tap CREATE SCRIPT or use Speaker1:/Speaker2: lines.")
            return
        end

        local ed = M.prefs.edit()
        ed.putString("bc_job_tag", M.makeBcJobTag(activeJobText))
        ed.putString("bc_script", cleanScript)
        ed.putInt("bc_total_parts", totalParts)
        ed.commit()

        local startIdx = 1
        for i = 1, totalParts do
            local pf = M.getBcPartFile(i)
            if pf.exists() and pf.length() > 100 then startIdx = i + 1 else break end
        end

        S.partsReady, S.partsTotal = startIdx - 1, totalParts
        M.refreshActionButtons()

        local function finishMerge()
            M.updateProgress(95, "Merging all " .. tostring(totalParts) .. " broadcast parts...", false)
            local files = {}
            for i = 1, totalParts do table.insert(files, M.getBcPartFile(i)) end
            local okM, durOrErr = M.mergePcmFilesToWav(files, 300, "gemini_broadcast")
            if not okM then
                pauseOnError("Merge error: " .. tostring(durOrErr))
                return
            end
            M.onAudioReadyUI(durOrErr, "Broadcast")
        end

        if startIdx > totalParts then
            M.updateProgress(95, "All parts saved. Merging broadcast...", true)
            finishMerge()
            return
        end

        local maleStyle = "consistent male broadcast host (" .. maleVoice .. ") speaking in " .. lang
            .. ", mood: " .. mood .. ", strictly locked to the exact same male voice identity, vocal pitch, and steady tempo throughout"
        local femaleStyle = "consistent female broadcast host (" .. femaleVoice .. ") speaking in " .. lang
            .. ", mood: " .. mood .. ", strictly locked to the exact same female voice identity, vocal pitch, and steady tempo throughout"

        local function processBcPart(partIdx, ttsIdx, modeIdx, keyTries)
            keyTries = keyTries or 1
            local curModel = ttsQueue[ttsIdx]
            if not curModel then
                pauseOnError("Paused at Part " .. tostring(partIdx) .. "/" .. tostring(totalParts) .. ". Tap RESUME AUDIO to continue.")
                return
            end

            local doneBefore = partIdx - 1
            local remParts = totalParts - doneBefore
            local pct = math.max(5, math.floor((doneBefore / totalParts) * 90))
            M.updateProgress(pct, "Parts: " .. tostring(doneBefore) .. "/" .. tostring(totalParts) .. " done | " .. tostring(remParts) .. " remaining", partIdx == startIdx and modeIdx == 1)

            local url = "https://generativelanguage.googleapis.com/v1beta/models/" .. curModel .. ":generateContent?key=" .. M.currentKey()
            local partsArray = {}
            for _, turn in ipairs(turnChunks[partIdx]) do
                local st = (turn.speaker == "Speaker1") and maleStyle or femaleStyle
                if modeIdx <= 2 then
                    table.insert(partsArray, { text = turn.text, speech_metadata = { speaker = turn.speaker, style = st } })
                elseif modeIdx == 3 then
                    table.insert(partsArray, { text = turn.text, speech_metadata = { speaker = turn.speaker } })
                else
                    table.insert(partsArray, { text = turn.text, speechMetadata = { speaker = turn.speaker } })
                end
            end

            local spkCfgs = (modeIdx <= 3) and {
                { speaker = "Speaker1", voiceConfig = { voice = maleVoice } },
                { speaker = "Speaker2", voiceConfig = { voice = femaleVoice } }
            } or {
                { speaker = "Speaker1", voiceConfig = { prebuiltVoiceConfig = { voiceName = maleVoice } } },
                { speaker = "Speaker2", voiceConfig = { prebuiltVoiceConfig = { voiceName = femaleVoice } } }
            }

            local genCfg = {
                responseModalities = { "AUDIO" },
                speechConfig = { multiSpeakerVoiceConfig = { speakerVoiceConfigs = spkCfgs } }
            }
            if modeIdx == 1 then
                genCfg.temperature = 0.0
                genCfg.seed = 424242
            elseif modeIdx == 2 then
                genCfg.temperature = 0.05
                genCfg.seed = 424242
            end

            local payload = {
                contents = { { role = "user", parts = partsArray } },
                generationConfig = genCfg
            }

            local okP, errP = M.httpPost(url, cjson.encode(payload), headers, function(code, content)
                if M.isKeyError(code, content) and keyTries < M.keyCount() then
                    M.nextKey()
                    M.delay(800, function() processBcPart(partIdx, ttsIdx, modeIdx, keyTries + 1) end)
                    return
                end
                if code == 400 and modeIdx < 4 and not M.isKeyError(code, content) then
                    M.delay(400, function() processBcPart(partIdx, ttsIdx, modeIdx + 1, keyTries) end)
                    return
                end
                if (code == 404 or code == 429 or code == 503 or code == -1) and ttsIdx < #ttsQueue then
                    M.delay(1500, function() processBcPart(partIdx, ttsIdx + 1, 1) end)
                    return
                end

                if code == 200 then
                    local okDec, data = pcall(cjson.decode, content)
                    local byteArrays = {}
                    if okDec and data and data.candidates and #data.candidates > 0 then
                        local cand = data.candidates[1]
                        if cand.content and cand.content.parts then
                            for i = 1, #cand.content.parts do
                                local inl = cand.content.parts[i].inlineData or cand.content.parts[i].inline_data
                                if inl and inl.data then
                                    local okB, bArr = pcall(function() return Base64.decode(inl.data, Base64.DEFAULT) end)
                                    if okB and bArr and #bArr > 0 then table.insert(byteArrays, bArr) end
                                end
                            end
                        end
                    end

                    if #byteArrays == 0 then
                        pauseOnError("Part " .. tostring(partIdx) .. " returned empty audio. Tap RESUME AUDIO.")
                        return
                    end

                    local pf = M.getBcPartFile(partIdx)
                    local okSave, errSave = pcall(function()
                        local fos = FileOutputStream(pf)
                        for i = 1, #byteArrays do
                            local off, len = M.extractCleanPcmSegment(byteArrays[i])
                            if len > 0 then fos.write(byteArrays[i], off, len) end
                        end
                        fos.flush()
                        fos.close()
                    end)

                    if not okSave or not pf.exists() or pf.length() <= 100 then
                        pcall(function() if pf.exists() then pf.delete() end end)
                        pauseOnError("Part " .. tostring(partIdx) .. " save error: " .. tostring(errSave))
                        return
                    end

                    S.partsReady = partIdx
                    local remAfter = totalParts - partIdx
                    local donePct = math.max(5, math.floor((partIdx / totalParts) * 90))
                    M.updateProgress(donePct, "Parts: " .. tostring(partIdx) .. "/" .. tostring(totalParts) .. " done | " .. tostring(remAfter) .. " remaining", false)

                    if partIdx < totalParts then
                        M.delay(1500, function() processBcPart(partIdx + 1, 1, 1) end)
                    else
                        finishMerge()
                    end
                else
                    pauseOnError("Part " .. tostring(partIdx) .. " error (" .. tostring(code) .. "): " .. tostring(M.extractApiError(content) or "Server error"))
                end
            end)
            if not okP then pauseOnError("Request failed: " .. tostring(errP)) end
        end

        processBcPart(startIdx, 1, 1)
    end

    local _, totalParts, savedScript = M.getBcResumeStatus(inputText)
    if savedScript and savedScript ~= "" and totalParts > 0 then
        runBcTts(savedScript)
        return
    end

    M.clearBroadcastResume()
    local isValid, normScript = M.normalizeBcScript(inputText)
    if not isValid or not normScript then
        pauseOnError("Broadcast script not detected. Tap CREATE SCRIPT first to generate Male/Female dialogue.")
        return
    end

    runBcTts(normScript)
end

-- PART 3 OF 3: Share (Auto-Close Fix), Download Name Dialog, Settings & Main UI

-- Stream Copy & File Name Sanitizer Helpers

local function copyStream(input, output)
    local buffer = byte[8192]
    while true do
        local len = input.read(buffer)
        if len == nil or len == -1 then break end
        output.write(buffer, 0, len)
    end
end

local function makeSafeFileName(rawName)
    local s = M.trim(rawName or "")
    s = s:gsub("%.[wW][aA][vV]$", ""):gsub("%.[mM]4[aA]$", "")
    s = s:gsub("[^%w%-%_ ]", ""):gsub("%s+", "_")
    s = s:gsub("_+", "_"):gsub("^_", ""):gsub("_$", "")
    if #s > 45 then s = string.sub(s, 1, 45) end
    if s == "" then s = "Gemini_Audio_" .. os.date("%H%M%S") end
    return s
end

local function getDefaultDownloadName()
    local isSingle = (M.cfg.mode == M.MODE_LIST[1])
    local prefix = isSingle and "Single_" or "Broadcast_"
    local moodOrStyle = isSingle and M.cfg.singleStyle or M.cfg.bcMood
    local cleanTag = tostring(moodOrStyle or "Audio"):gsub("[^%w ]", ""):gsub("%s+", "_")
    if #cleanTag > 22 then cleanTag = string.sub(cleanTag, 1, 22) end
    cleanTag = cleanTag:gsub("_$", "")
    return prefix .. cleanTag .. "_" .. os.date("%H%M%S")
end

-- Share Audio (Auto-Closes Overlay First So Share Menu Opens Immediately)

-- Decode bounded local text without passing file contents to an external service.
function M.readTextFile(path)
    if path:lower():match('%.pdf$') then
        if Build.VERSION.SDK_INT < 35 then return nil, 'This Android version cannot extract PDF text here. Open the PDF and copy the text, or save it as TXT.' end
        local fd, renderer, page
        local good, value = pcall(function()
            local Renderer = luajava.bindClass('android.graphics.pdf.PdfRenderer')
            fd = ParcelFileDescriptor.open(File(path), ParcelFileDescriptor.MODE_READ_ONLY)
            renderer = Renderer(fd)
            local result, n = {}, 0
            for i = 0, math.min(renderer.getPageCount(), 100) - 1 do
                page = renderer.openPage(i)
                local blocks = page.getTextContents()
                for j = 0, blocks.size() - 1 do
                    local text = tostring(blocks.get(j).getText())
                    n = n + #text
                    if n > M.MAX_CHAR_LIMIT * 4 then error('PDF is too long') end
                    table.insert(result, text)
                end
                page.close(); page = nil
            end
            if renderer.getPageCount() > 100 then error('PDF exceeds 100 pages') end
            return M.trim(table.concat(result, '\n'))
        end)
        if page then pcall(function() page.close() end) end
        if renderer then pcall(function() renderer.close() end)
        elseif fd then pcall(function() fd.close() end) end
        if not good or value == '' then return nil, 'No readable text could be imported. Scanned, encrypted and damaged PDFs are not supported.' end
        return value
    end
    local stream = io.open(path, 'rb')
    if not stream then return nil, 'Cannot read this file.' end
    local bytes = stream:read(M.MAX_CHAR_LIMIT * 4 + 8) or ''
    stream:close()
    if bytes:sub(1,3) == '\239\187\191' then bytes = bytes:sub(4) end
    if bytes == '' then return nil, 'This file is empty.' end
    if bytes:find('[%z\1-\8\11\12\14-\31]') or not utf8.len(bytes) then return nil, 'This file is not readable UTF-8 text.' end
    return bytes
end

function M.openTextImport()
    M.closeScreen(); S.route = 'import'
    M.openLocalBrowser('Import file', function(path)
        if not path then M.showHome(); return end
        local text, err = M.readTextFile(path)
        if text then
            local n = utf8.len(text)
            if not n then text = nil; err = 'This file has invalid text.'
            else
                local units = n
                for _, cp in utf8.codes(text) do if cp > 65535 then units = units + 1 end end
                if units > M.MAX_CHAR_LIMIT then text = nil; err = 'This file exceeds the text limit. Split it into smaller files.' end
            end
        end
        if not text then M.showHome(); M.speakOnly(err or 'Import failed.'); return end
        local views, show = M.screen('Import text', { label('file', 'Replace the text box with text from ' .. (path:match('([^/]+)$') or 'this file') .. '?'), button('yes', 'IMPORT TEXT'), button('no', 'CANCEL') })
        views.yes.onClick = function() M.cfg.userText = text; M.saveDraftText(text); M.showHome(); M.speakOnly('Text imported.') end
        views.no.onClick = M.showHome
        show()
    end)
end

-- Encode from the completed mono PCM WAV, after the background track has been mixed.
function M.encodeM4a(wavPath, done)
    local muxer, encoder, input, muxStarted, outputTrack
    local rate = 24000
    local path = M.baseStorageDir.getPath() .. '/gemini_export_' .. tostring(os.time()) .. '.m4a'
    local function clean(success, err)
        if input then pcall(function() input.close() end) end
        if encoder then pcall(function() encoder.stop() end); pcall(function() encoder.release() end) end
        local muxOk = false
        if muxer then
            if muxStarted then muxOk = pcall(function() muxer.stop() end) end
            pcall(function() muxer.release() end)
        end
        if success and muxOk and File(path).exists() then done(path)
        else pcall(function() File(path).delete() end); done(nil, err or 'No AAC audio was written.') end
    end
    local good, err = pcall(function()
        local AudioFormat = luajava.bindClass('android.media.MediaFormat')
        local Muxer = luajava.bindClass('android.media.MediaMuxer')
        input = FileInputStream(File(wavPath)); assert(input.skip(44) == 44, 'WAV header missing')
        local format = AudioFormat.createAudioFormat('audio/mp4a-latm', rate, 1)
        format.setInteger('aac-profile', 2) -- AAC-LC
        format.setInteger('bitrate', 64000)
        encoder = MediaCodec.createEncoderByType('audio/mp4a-latm')
        encoder.configure(format, nil, nil, MediaCodec.CONFIGURE_FLAG_ENCODE)
        encoder.start()
        muxer = Muxer(path, 0) -- MUXER_OUTPUT_MPEG_4
    end)
    if not good then clean(false, err); return end
    local buf, info = byte[8192], MediaCodec.BufferInfo()
    local frames, inputDone, idle = 0, false, 0
    M.runSteps(function()
        for i = 1, 8 do
            local progressed = false
            if not inputDone then
                local j = encoder.dequeueInputBuffer(0)
                if j >= 0 then
                    local dest = encoder.getInputBuffer(j); dest.clear()
                    local n = input.read(buf, 0, math.min(8192, (dest.remaining() // 2) * 2))
                    local pts = (frames * 1000000) // rate
                    if n == -1 then encoder.queueInputBuffer(j, 0, 0, pts, 4); inputDone = true
                    else assert(n > 0 and n % 2 == 0, 'Invalid PCM byte count'); dest.put(buf, 0, n); encoder.queueInputBuffer(j, 0, n, pts, 0); frames = frames + n // 2 end
                    progressed = true
                end
            end
            local j = encoder.dequeueOutputBuffer(info, 0)
            if j == -2 then
                outputTrack = muxer.addTrack(encoder.getOutputFormat()); muxer.start(); muxStarted = true; progressed = true
            elseif j >= 0 then
                local flags = info.flags
                if info.size > 0 and flags & 2 == 0 then
                    assert(muxStarted, 'Missing AAC output format')
                    local data = encoder.getOutputBuffer(j)
                    data.position(info.offset); data.limit(info.offset + info.size)
                    muxer.writeSampleData(outputTrack, data, info)
                end
                encoder.releaseOutputBuffer(j, false); progressed = true
                if flags & 4 ~= 0 then return true end
            end
            if progressed then idle = 0 else idle = idle + 1 end
            assert(idle < 2000, 'AAC encoder stopped responding')
        end
        return false
    end, clean)
end

function M.exportAudio(action, name)
    if S.exporting or not S.generatedAudioPath then return end
    local source = S.generatedAudioPath
    if M.outputFormat ~= 'M4A' then action(name, source, '.wav', 'audio/wav'); return end
    S.exporting = true
    M.speakOnly('Preparing M4A audio.')
    M.encodeM4a(source, function(path, err)
        S.exporting = false
        if not path then M.logIssue('M4A export', tostring(err)); M.speakOnly('M4A export failed. Select WAV in Settings to save a WAV file.'); return end
        local ok, why = pcall(action, name, path, '.m4a', 'audio/mp4')
        pcall(function() File(path).delete() end)
        if not ok then M.logIssue('Export', tostring(why)); M.speakOnly('Could not export the audio.') end
    end)
end
function M.shareAudio()
    M.exportAudio(M.shareFile)
end

function M.shareFile(_, path, ext, mime)
    if not S.generatedAudioPath then
        M.speakOnly("Please generate audio first.")
        return
    end

    local sourceFile = File(path)
    if not sourceFile.exists() then
        M.speakOnly("Audio file not found.")
        return
    end

    local fileName = getDefaultDownloadName() .. ext
    local shareUri = nil
    local lastErr = ""

    if Build.VERSION.SDK_INT >= 29 then
        local ok, err = pcall(function()
            local input = FileInputStream(sourceFile)
            local values = ContentValues()
            values.put("_display_name", fileName)
            values.put("mime_type", mime)
            values.put("relative_path", Environment.DIRECTORY_DOWNLOADS)
            local resolver = context.getContentResolver()
            local DownloadsClass = luajava.bindClass("android.provider.MediaStore$Downloads")
            local uri = resolver.insert(DownloadsClass.EXTERNAL_CONTENT_URI, values)
            local output = resolver.openOutputStream(uri)
            copyStream(input, output)
            output.flush()
            output.close()
            input.close()
            shareUri = uri
        end)
        if not ok then lastErr = tostring(err) end
    end

    if not shareUri then
        local ok, err = pcall(function()
            local downloadDir = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
            if not downloadDir.exists() then downloadDir.mkdirs() end
            local destFile = File(downloadDir, fileName)
            local input = FileInputStream(sourceFile)
            local output = FileOutputStream(destFile)
            copyStream(input, output)
            output.flush()
            output.close()
            input.close()
            shareUri = Uri.fromFile(destFile)
        end)
        if not ok then lastErr = lastErr .. " | " .. tostring(err) end
    end

    if not shareUri then
        M.logIssue("ShareAudio", lastErr)
        M.speakOnly("Could not prepare audio for sharing: " .. lastErr)
        return
    end

    M.closeScreen()

    M.speakOnly("Opening share menu.")
    M.delay(200, function()
        local okIntent, errIntent = pcall(function()
            local sendIntent = Intent(Intent.ACTION_SEND)
            sendIntent.setType(mime)
            sendIntent.putExtra(Intent.EXTRA_STREAM, shareUri)
            sendIntent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            local chooser = Intent.createChooser(sendIntent, "Share Audio via")
            chooser.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            context.startActivity(chooser)
        end)
        if not okIntent then
            M.logIssue("ShareIntent", tostring(errIntent))
            M.speakOnly("Share failed: " .. tostring(errIntent))
        end
    end)
end

-- Download System (With Custom File Name Dialog)

function M.performDownload(customBaseName)
    M.exportAudio(M.downloadFile, customBaseName)
end

function M.downloadFile(customBaseName, path, ext, mime)
    if not S.generatedAudioPath then
        M.speakOnly("Please generate audio first.")
        return false
    end

    local sourceFile = File(path)
    if not sourceFile.exists() then
        M.speakOnly("Audio file not found.")
        return false
    end

    local safeBase = makeSafeFileName(customBaseName)
    local fileName = safeBase .. ext
    local success = false
    local lastErr = ""

    if Build.VERSION.SDK_INT >= 29 then
        local ok, err = pcall(function()
            local input = FileInputStream(sourceFile)
            local values = ContentValues()
            values.put("_display_name", fileName)
            values.put("mime_type", mime)
            values.put("relative_path", Environment.DIRECTORY_DOWNLOADS)
            local resolver = context.getContentResolver()
            local DownloadsClass = luajava.bindClass("android.provider.MediaStore$Downloads")
            local uri = resolver.insert(DownloadsClass.EXTERNAL_CONTENT_URI, values)
            local output = resolver.openOutputStream(uri)
            copyStream(input, output)
            output.flush()
            output.close()
            input.close()
        end)
        if ok then success = true else lastErr = tostring(err) end
    end

    if not success then
        local ok, err = pcall(function()
            local downloadDir = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
            if not downloadDir.exists() then downloadDir.mkdirs() end
            local destFile = File(downloadDir, fileName)
            local input = FileInputStream(sourceFile)
            local output = FileOutputStream(destFile)
            copyStream(input, output)
            output.flush()
            output.close()
            input.close()
            pcall(function()
                local intent = Intent(Intent.ACTION_MEDIA_SCANNER_SCAN_FILE)
                intent.setData(Uri.fromFile(destFile))
                context.sendBroadcast(intent)
            end)
        end)
        if ok then success = true else lastErr = lastErr .. " | " .. tostring(err) end
    end

    if success then
        M.clearAllResumeData()
        M.clearIssueReport()
        M.cfg.userText = ""
        M.saveDraftText("")
        M.runOnUi(function()
            if S.ui then
                M.isUiInitializing = true
                if S.ui.textInput then S.ui.textInput.setText("") end
                if S.ui.charCounter then S.ui.charCounter.setText("0 / " .. M.MAX_CHAR_LIMIT) end
                M.isUiInitializing = false
            end
        end)
        M.refreshActionButtons()
        M.updateProgress(100, "Saved as " .. fileName .. "! Box and logs cleared.", true)
        return true
    else
        M.logIssue("Download", lastErr)
        M.speakOnly("Download failed: " .. lastErr)
        return false
    end
end

function M.showDownloadDialog()
    if not S.generatedAudioPath or not File(S.generatedAudioPath).exists() then
        M.speakOnly("Please generate audio first.")
        return
    end

    local defaultName = getDefaultDownloadName()
    local outputExt = M.outputFormat == "M4A" and ".m4a" or ".wav"
    local views = {}
    local layout = {
        LinearLayout,
        orientation = "vertical",
        padding = "20dp",
        layout_width = "fill",
        layout_height = "wrap",
        {
            TextView,
            text = "Enter file name (or tap SAVE for default):",
            textSize = 14,
            textColor = "#333333",
            paddingBottom = "8dp"
        },
        {
            EditText,
            id = "fileNameInput",
            hint = "Enter file name...",
            layout_width = "fill",
            layout_height = "wrap",
            backgroundColor = "#F5F5F5",
            padding = "10dp",
            textSize = 14,
            singleLine = true,
            layout_marginBottom = "14dp"
        },
        {
            Button,
            id = "saveFileBtn",
            text = "SAVE",
            layout_width = "fill",
            layout_height = "wrap",
            backgroundColor = "#2E7D32",
            textColor = "#FFFFFF",
            padding = "12dp",
            layout_marginBottom = "10dp"
        },
        {
            Button,
            id = "cancelBtn",
            text = "GO BACK",
            layout_width = "fill",
            layout_height = "wrap",
            backgroundColor = "#9E9E9E",
            textColor = "#FFFFFF",
            padding = "12dp"
        }
    }

    local dlDialog = LuaDialog(context)
    dlDialog.setTitle("Save Audio as " .. outputExt:sub(2):upper())
    dlDialog.setView(loadlayout(layout, views))
    dlDialog.setCancelable(true)

    views.fileNameInput.setText(defaultName)

    views.saveFileBtn.onClick = M.safe("saveFile", function()
        local entered = M.trim(views.fileNameInput.getText().toString())
        if entered == "" then entered = defaultName end
        dlDialog.dismiss()
        M.performDownload(entered)
    end)

    views.cancelBtn.onClick = function()
        dlDialog.dismiss()
    end

    dlDialog.show()
    M.speakOnly("File ka name likhein ya Save daba kar default name se save karein.")
end

-- Dialog: Report Issue (Copy, Clear Log)

function M.showReportIssueDialog()
    local views = {}
    local reportText = M.getIssueReport()
    local hasReport = (reportText ~= nil and M.trim(reportText) ~= "")
    local displayReport = hasReport and reportText or "No errors or issues recorded yet. Everything is working smoothly."

    local layout = {
        LinearLayout,
        orientation = "vertical",
        padding = "18dp",
        layout_width = "fill",
        layout_height = "wrap",
        {
            ScrollView,
            layout_width = "fill",
            layout_height = "240dp",
            backgroundColor = "#F5F5F5",
            layout_marginBottom = "12dp",
            {
                TextView,
                id = "reportTv",
                text = displayReport,
                textSize = 13,
                textColor = "#222222",
                padding = "10dp"
            }
        },
        {
            Button,
            id = "copyRepBtn",
            text = "COPY REPORT",
            layout_width = "fill",
            layout_height = "wrap",
            backgroundColor = "#0277BD",
            textColor = "#FFFFFF",
            padding = "11dp",
            layout_marginBottom = "8dp"
        },
        {
            Button,
            id = "clearRepBtn",
            text = "CLEAR LOG",
            layout_width = "fill",
            layout_height = "wrap",
            backgroundColor = "#D84315",
            textColor = "#FFFFFF",
            padding = "11dp",
            layout_marginBottom = "8dp"
        },
        {
            Button,
            id = "backBtn",
            text = "GO BACK",
            layout_width = "fill",
            layout_height = "wrap",
            backgroundColor = "#9E9E9E",
            textColor = "#FFFFFF",
            padding = "11dp"
        }
    }

    local repDialog = LuaDialog(context)
    repDialog.setTitle("Report Issue")
    repDialog.setView(loadlayout(layout, views))
    repDialog.setCancelable(true)

    views.copyRepBtn.onClick = M.safe("copyReport", function()
        local cur = M.getIssueReport()
        if cur == "" then
            M.speakOnly("No error report to copy.")
            return
        end
        local cm = context.getSystemService(Context.CLIPBOARD_SERVICE)
        cm.setPrimaryClip(ClipData.newPlainText("Issue Report", cur))
        M.speakOnly("Issue report copied to clipboard.")
    end)

    views.clearRepBtn.onClick = M.safe("clearReport", function()
        M.clearIssueReport()
        views.reportTv.setText("No errors or issues recorded yet. Everything is working smoothly.")
        M.speakOnly("Issue log cleared.")
    end)

    views.backBtn.onClick = function()
        repDialog.dismiss()
    end

    repDialog.show()
end

-- Dialogs: Description/Guide, API Keys, Settings

function M.showGuideDialog()
    local views = {}
    local layout = {
        LinearLayout,
        orientation = "vertical",
        padding = "18dp",
        layout_width = "fill",
        layout_height = "wrap",
        {
            ScrollView,
            layout_width = "fill",
            layout_height = "340dp",
            layout_marginBottom = "14dp",
            {
                TextView,
                text = M.USER_GUIDE_TEXT,
                textSize = 14,
                textColor = "#222222",
                padding = "6dp"
            }
        },
        {
            Button,
            id = "backBtn",
            text = "GO BACK",
            layout_width = "fill",
            layout_height = "wrap",
            backgroundColor = "#9E9E9E",
            textColor = "#FFFFFF",
            padding = "12dp"
        }
    }

    local guideDialog = LuaDialog(context)
    guideDialog.setTitle("Description / User Guide")
    guideDialog.setView(loadlayout(layout, views))
    guideDialog.setCancelable(true)

    views.backBtn.onClick = function()
        guideDialog.dismiss()
    end

    guideDialog.show()
end

function M.showSetApiDialog()
    local views = {}
    local layout = {
        LinearLayout,
        orientation = "vertical",
        padding = "20dp",
        layout_width = "fill",
        layout_height = "wrap",
        {
            EditText,
            id = "apiInput",
            hint = "Paste one or more Gemini API keys, one per line",
            minLines = 4,
            maxLines = 10,
            gravity = Gravity.TOP,
            layout_width = "fill",
            layout_height = "wrap",
            backgroundColor = "#F5F5F5",
            padding = "10dp",
            textSize = 14,
            layout_marginBottom = "10dp"
        },
        {
            Button,
            id = "testBtn",
            text = "TEST API KEYS",
            layout_width = "fill",
            layout_height = "wrap",
            backgroundColor = "#FF9800",
            textColor = "#FFFFFF",
            padding = "10dp",
            layout_marginBottom = "10dp"
        },
        {
            Button,
            id = "saveBtn",
            text = "SAVE API KEYS",
            layout_width = "fill",
            layout_height = "wrap",
            backgroundColor = "#4CAF50",
            textColor = "#FFFFFF",
            padding = "10dp",
            layout_marginBottom = "10dp"
        },
        {
            Button,
            id = "backBtn",
            text = "GO BACK",
            layout_width = "fill",
            layout_height = "wrap",
            backgroundColor = "#9E9E9E",
            textColor = "#FFFFFF",
            padding = "10dp"
        }
    }

    local apiDialog = LuaDialog(context)
    apiDialog.setTitle("Set API Keys")
    apiDialog.setView(loadlayout(layout, views))
    apiDialog.setCancelable(true)

    views.apiInput.setText(M.cfg.apiKeys)

    views.testBtn.onClick = M.safe("testApi", function()
        local keys = M.parseKeys(views.apiInput.getText().toString())
        if #keys == 0 then
            M.speakOnly("Please paste an API key first.")
            return
        end

        M.speakOnly("Testing " .. tostring(#keys) .. " API keys.")
        views.testBtn.setText("TESTING...")
        views.testBtn.setEnabled(false)
        local results = {}

        local function finish()
            M.runOnUi(function()
                views.testBtn.setText("TEST API KEYS")
                views.testBtn.setEnabled(true)
                M.speakOnly(table.concat(results, ". "))
                M.showToast(table.concat(results, "\n"))
            end)
        end

        local function testOne(i)
            if i > #keys then finish() return end
            local testUrl = "https://generativelanguage.googleapis.com/v1beta/models?key=" .. keys[i]
            local okGet, errGet = M.httpGet(testUrl, function(code, content)
                if code == 200 then
                    table.insert(results, "Key " .. i .. " is valid")
                else
                    M.logIssue("TestApiKey", "Key " .. i .. " HTTP " .. tostring(code))
                    table.insert(results, "Key " .. i .. " failed, code " .. tostring(code))
                end
                testOne(i + 1)
            end)
            if not okGet then
                M.logIssue("TestApiKey", "Key " .. i .. " request failed")
                table.insert(results, "Key " .. i .. " request failed")
                testOne(i + 1)
            end
        end
        testOne(1)
    end)

    views.saveBtn.onClick = M.safe("saveApi", function()
        local keys = M.parseKeys(views.apiInput.getText().toString())
        if #keys == 0 then
            M.speakOnly("Please paste an API key first.")
            return
        end
        M.cfg.apiKeys = table.concat(keys, "\n")
        M.cfg.apiKey = keys[1]
        S.keyIndex = 1
        views.apiInput.setText(M.cfg.apiKeys)
        M.saveSettings()
        M.speakOnly(tostring(#keys) .. (#keys == 1 and " API key saved." or " API keys saved."))
        apiDialog.dismiss()
    end)

    views.backBtn.onClick = function()
        apiDialog.dismiss()
    end

    apiDialog.show()
end

function M.showSettingsDialog()
    local views = {}
    local layout = {
        LinearLayout,
        orientation = "vertical",
        padding = "20dp",
        layout_width = "fill",
        layout_height = "wrap",
        {
            Button,
            id = "setApiBtn",
            text = "SET API KEYS",
            layout_width = "fill",
            layout_height = "wrap",
            backgroundColor = "#2196F3",
            textColor = "#FFFFFF",
            padding = "12dp",
            layout_marginBottom = "12dp"
        },
        {
            TextView,
            text = "Select Audio Model:",
            textSize = 14,
            textColor = "#333333",
            paddingBottom = "5dp"
        },
        {
            Spinner,
            id = "modelSpin",
            layout_width = "fill",
            layout_height = "wrap",
            backgroundColor = "#F5F5F5",
            layout_marginBottom = "14dp"
        },
        {
            Button,
            id = "guideBtn",
            text = "DESCRIPTION / GUIDE",
            layout_width = "fill",
            layout_height = "wrap",
            backgroundColor = "#00897B",
            textColor = "#FFFFFF",
            padding = "12dp",
            layout_marginBottom = "10dp"
        },
        {
            Button,
            id = "reportBtn",
            text = "REPORT ISSUE",
            layout_width = "fill",
            layout_height = "wrap",
            backgroundColor = "#E65100",
            textColor = "#FFFFFF",
            padding = "12dp",
            layout_marginBottom = "10dp"
        },
        {
            Button,
            id = "goBackBtn",
            text = "GO BACK",
            layout_width = "fill",
            layout_height = "wrap",
            backgroundColor = "#9E9E9E",
            textColor = "#FFFFFF",
            padding = "12dp"
        }
    }

    table.insert(layout, 3, {TextView, text = 'Output format', textSize = 14})
    table.insert(layout, 4, {Spinner, id = 'formatSpin', contentDescription = 'Output format', layout_width = 'fill', layout_height = 'wrap'})
    local settingDialog = LuaDialog(context)
    settingDialog.setTitle("Settings")
    settingDialog.setView(loadlayout(layout, views))
    settingDialog.setCancelable(true)

    views.setApiBtn.onClick = M.safe("setApi", function() M.showSetApiDialog() end)
    views.guideBtn.onClick = M.safe("guide", function() M.showGuideDialog() end)
    views.reportBtn.onClick = M.safe("report", function() M.showReportIssueDialog() end)

    local modelAdapter = ArrayAdapter(context, android.R.layout.simple_spinner_item, M.MODEL_LIST)
    modelAdapter.setDropDownViewResource(android.R.layout.simple_spinner_dropdown_item)
    views.modelSpin.setAdapter(modelAdapter)

    for i, m in ipairs(M.MODEL_LIST) do
        if m == M.cfg.model then views.modelSpin.setSelection(i - 1) break end
    end

    views.modelSpin.onItemSelectedListener = {
        onItemSelected = function(p, v, pos)
            local newModel = M.MODEL_LIST[pos + 1]
            if newModel and newModel ~= M.cfg.model then
                M.cfg.model = newModel
                M.saveSettings()
                M.refreshActionButtons()
            end
        end
    }

    views.goBackBtn.onClick = function()
        settingDialog.dismiss()
    end

    M.bindChoice(views.formatSpin, {'WAV', 'M4A'}, M.outputFormat, function(v)
        M.outputFormat = v
        local ed = M.prefs.edit(); ed.putString('output_format', v); ed.commit()
    end)
    settingDialog.show()
end

-- Each primary screen has one window. Tear it down before opening the next.
function M.closeScreen()
    local previous = S.screenDialog
    M.mainDialogRef = nil
    S.screenDialog = nil
    S.ui = nil
    if previous then previous.dismiss() end
end

function M.screen(title, rows)
    M.closeScreen()
    local content = { LinearLayout, orientation = 'vertical', padding = '16dp', layout_width = 'fill', layout_height = 'wrap' }
    for _, row in ipairs(rows) do table.insert(content, row) end
    local views = {}
    local dialog = LuaDialog(context)
    dialog.setTitle(title)
    dialog.setCancelable(false)
    dialog.setView(loadlayout({ ScrollView, layout_width = 'fill', layout_height = 'wrap', content }, views))
    M.mainDialogRef = dialog
    S.screenDialog = dialog
    return views, function() dialog.show() end
end

local function button(id, text)
    return { Button, id = id, text = text, layout_width = 'fill', layout_height = 'wrap' }
end
local function primary(id, text, color)
    return { Button, id = id, text = text, textColor = '#FFFFFF', backgroundColor = color, minHeight = '48dp',
        textSize = 16, layout_width = 'fill', layout_height = 'wrap', layout_marginBottom = '6dp' }
end
local function selectBox(id, label)
    return { Spinner, id = id, contentDescription = label, layout_width = 'fill', layout_height = 'wrap' }
end
local function prefixed(name, values)
    local labels = {}
    for i, value in ipairs(values) do labels[i] = name .. ': ' .. value end
    return labels
end
local function label(id, text)
    return { TextView, id = id, text = text, textSize = 16, layout_width = 'fill', layout_height = 'wrap' }
end
local function editBox(id, hint, lines)
    return { EditText, id = id, hint = hint, minLines = lines, gravity = Gravity.TOP, layout_width = 'fill', layout_height = 'wrap' }
end

function M.bindChoice(view, labels, selected, change, values)
    local adapter = ArrayAdapter(context, android.R.layout.simple_spinner_item, labels)
    adapter.setDropDownViewResource(android.R.layout.simple_spinner_dropdown_item)
    view.setAdapter(adapter)
    values = values or labels
    local active = selected
    for i, v in ipairs(values) do if v == selected then view.setSelection(i - 1) break end end
    view.onItemSelectedListener = { onItemSelected = function(_, _, pos)
        local value = values[pos + 1]
        if value and value ~= active then active = value; change(value) end
    end }
end

function M.stopPart()
    if S.partPlayer then
        pcall(function() S.partPlayer.release() end)
        S.partPlayer = nil
    end
    S.partPlaying = false
end

function M.partWav(mode, idx)
    local file = mode == M.MODE_LIST[1] and M.getSinglePartFile(idx) or M.getBcPartFile(idx)
    local bytes = file.length()
    if bytes < 2 then return nil end
    local path = M.baseStorageDir.getPath() .. '/ready_part.wav'
    local inp = assert(io.open(file.getPath(), 'rb'))
    local out = assert(io.open(path, 'wb'))
    out:write(string.pack('<c4I4c4c4I4I2I2I4I4I2I2c4I4', 'RIFF', bytes + 36, 'WAVE', 'fmt ', 16, 1, 1, 24000, 48000, 2, 16, 'data', bytes))
    while true do local chunk = inp:read(32768); if not chunk then break end; out:write(chunk) end
    inp:close(); out:close()
    return path
end

function M.renderProgress()
    local ui = S.ui
    if not ui then return end
    if ui.statusText then ui.statusText.setText(S.statusText or '') end
    if not ui.partSpin then return end
    local n = S.partsReady or 0
    if ui.lastPartCount ~= n then
        local names = {}
        for i = 1, n do names[i] = 'Part ' .. tostring(i) end
        if n == 0 then names[1] = 'No parts ready' end
        local selected = ui.partSpin.getSelectedItemPosition()
        local adapter = ArrayAdapter(context, android.R.layout.simple_spinner_item, names)
        adapter.setDropDownViewResource(android.R.layout.simple_spinner_dropdown_item)
        ui.partSpin.setAdapter(adapter)
        if type(selected) == 'number' and selected >= 0 and selected < n then ui.partSpin.setSelection(selected) end
        ui.playPart.setEnabled(n > 0)
        ui.lastPartCount = n
    end
    ui.partCount.setText(tostring(n) .. ' of ' .. tostring(S.partsTotal or 0) .. ' parts ready')
    ui.back.setText(S.isGenerating and 'WORK IN BACKGROUND' or 'BACK TO HOME')
end

function M.showProgress()
    S.route = 'progress'
    local views, show = M.screen('Generating Audio', {
        label('partCount', ''), label('statusText', ''), selectBox('partSpin', 'Ready parts'),
        button('playPart', 'PLAY READY PART'), button('pausePart', 'PAUSE OR RESUME PLAYBACK'),
        button('stopPart', 'STOP PLAYBACK'), button('back', 'WORK IN BACKGROUND')
    })
    S.ui = views
    views.playPart.onClick = function()
        local pos = views.partSpin.getSelectedItemPosition()
        if pos < 0 or pos >= (S.partsReady or 0) then return end
        local ok = pcall(function()
            M.stopPart()
            local path = assert(M.partWav(S.jobMode, pos + 1))
            S.partPlayer = MediaPlayer(); S.partPlayer.setDataSource(path); S.partPlayer.prepare()
            S.partPlayer.start(); S.partPlaying = true
        end)
        if not ok then M.stopPart(); M.speakOnly('This part could not be played.') end
    end
    views.pausePart.onClick = function()
        if not S.partPlayer then return end
        if S.partPlaying then S.partPlayer.pause() else S.partPlayer.start() end
        S.partPlaying = not S.partPlaying
    end
    views.stopPart.onClick = M.stopPart
    views.back.onClick = function()
        M.stopPart(); M.closeScreen()
        if S.isGenerating then S.route = 'background'; M.speakOnly('Generation continues in background.')
        else M.showHome() end
    end
    M.renderProgress()
    show()
end

function M.showResult()
    if not S.generatedAudioPath then M.showHome(); return end
    S.route = 'result'
    M.stopPart()
    local views, show = M.screen('Audio Ready', {
        label('statusText', S.statusText), button('playBtn', 'PLAY (' .. tostring(S.currentDurationStr) .. ')'),
        button('download', 'DOWNLOAD'), button('share', 'SHARE'), button('back', 'BACK TO HOME')
    })
    S.ui = views
    views.playBtn.onClick = M.safe('play', function() M.togglePlayPause(views.playBtn) end)
    views.download.onClick = M.safe('download', M.showDownloadDialog)
    views.share.onClick = M.safe('share', M.shareAudio)
    views.back.onClick = function() M.closeScreen(); M.showHome() end
    show()
end

function M.startJob(mode)
    if S.isGenerating or S.isWritingScript then return end
    local text = M.trim(M.cfg.userText)
    if text == '' then M.speakOnly('Write or import text first.'); return end
    if M.cfg.apiKey == '' then M.speakOnly('Set an API key in Settings first.'); return end
    M.cfg.mode = mode
    M.saveSettings()
    if S.mediaPlayer then pcall(function() S.mediaPlayer.release() end); S.mediaPlayer = nil; S.isPlaying = false end
    S.partsReady, S.partsTotal, S.jobMode = 0, 0, mode
    S.statusText, S.percent, S.isGenerating = 'Preparing audio', 0, true
    M.showProgress()
    local engine = mode == M.MODE_LIST[1] and M.startSingleSpeakerAudioJob or M.startBroadcastAudioJob
    M.safe('generate', function() engine(text) end)()
end

function M.showPromptEditor()
    S.route = 'prompt'
    local views, show = M.screen('Custom prompt', { editBox('input', 'Write or paste a custom prompt', 4), button('save', 'SAVE PROMPT'), button('cancel', 'CANCEL') })
    views.input.setText(M.cfg.customStyle)
    views.save.onClick = function()
        local text = M.trim(views.input.getText().toString())
        M.cfg.customStyle = text
        M.cfg.singleStyle = text ~= '' and M.CUSTOM_STYLE_NAME or (M.lastPreset or 'Default / Normal')
        M.saveSettings(); M.showHome()
    end
    views.cancel.onClick = M.showHome
    show()
end

function M.chooseMusic(name)
    M.closeScreen()
    S.route = 'music'
    local function browse()
        M.showMusicBrowser(function(path)
            if path then M.showMusicDialog(M.MUSIC_OWN, path, M.music.volume, function(_, another)
                if another then browse() else M.showHome() end
            end) else M.showHome() end
        end)
    end
    if name == 'Off' then M.saveMusic('Off', M.music.path, M.music.volume); M.showHome()
    elseif name == M.MUSIC_OWN then browse()
    else M.showMusicDialog(name, M.music.path, M.music.volume, function() M.showHome() end) end
end

function M.showTwoVoices()
    local views, show = M.screen('Two speakers', {
        label('hint', 'Write dialogue with Speaker1: and Speaker2: at the start of each line, or create a script first.'),
        selectBox('first', 'Speaker 1 voice'), selectBox('second', 'Speaker 2 voice'),
        selectBox('mood', 'Broadcast mood'), button('start', 'GENERATE'), button('cancel', 'BACK TO HOME')
    })
    for _, item in ipairs({ {views.first, M.MALE_VOICES, 'maleVoice'}, {views.second, M.FEMALE_VOICES, 'femaleVoice'}, {views.mood, M.BROADCAST_MOODS, 'bcMood'} }) do
        local field = item[3]
        M.bindChoice(item[1], item[2], M.cfg[field], function(value) M.cfg[field] = value; M.saveSettings() end)
    end
    views.start.onClick = function() M.startJob(M.MODE_LIST[2]) end
    views.cancel.onClick = M.showHome
    show()
end

function M.showScriptOptions()
    local views, show = M.screen('Create Script', {
        selectBox('mode', 'Single speaker or two speakers'), selectBox('duration', 'Script duration'),
        editBox('minutes', 'Minutes, when Custom Minutes is selected', 1), button('create', 'CREATE SCRIPT'), button('back', 'BACK TO HOME')
    })
    views.minutes.setText(M.cfg.customMinutes)
    M.bindChoice(views.mode, M.MODE_LIST, M.cfg.mode, function(v) M.cfg.mode = v end)
    M.bindChoice(views.duration, M.DURATION_LIST, M.cfg.duration, function(v) M.cfg.duration = v end)
    views.create.onClick = function()
        if M.cfg.apiKey == '' or M.trim(M.cfg.userText) == '' then M.speakOnly('Set an API key and write a topic first.'); return end
        M.cfg.customMinutes = views.minutes.getText().toString(); M.saveSettings()
        if S.isWritingScript then return end
        M.showHome(); if S.ui and S.ui.textInput then S.ui.textInput.setEnabled(false) end
        M.startCreateScriptJob(M.cfg.userText)
    end
    views.back.onClick = M.showHome
    show()
end

function M.showHome()
    M.isUiInitializing = false
    S.route = 'home'
    local rows = {
        editBox('textInput', 'Write or paste your text', 4),
        { LinearLayout, orientation = 'horizontal', layout_width = 'fill', layout_height = 'wrap',
            { Button, id = 'paste', text = 'Paste', layout_width = '0dp', layout_weight = 1, layout_height = 'wrap' },
            { Button, id = 'clear', text = 'Clear', layout_width = '0dp', layout_weight = 1, layout_height = 'wrap' } },
        button('import', 'OPEN FILE'),
        selectBox('voice', 'Voice'), selectBox('music', 'Background music'),
        selectBox('style', 'Prompt'), selectBox('language', 'Language'),
        primary('single', 'Single Speaker Audio', '#1B5E20'),
        primary('dual', 'Podcast (2 Speakers)', '#0D47A1')
    }
    if M.cfg.singleStyle == M.CUSTOM_STYLE_NAME then rows[#rows+1] = button('editPrompt', 'EDIT CUSTOM PROMPT') end
    rows[#rows+1] = button('createScriptBtn', 'CREATE SCRIPT')
    if S.generatedAudioPath then rows[#rows+1] = button('result', 'OPEN FINISHED AUDIO') end
    rows[#rows+1] = { LinearLayout, orientation = 'horizontal', layout_width = 'fill', layout_height = 'wrap',
        { Button, id = 'settings', text = 'Settings', layout_width = '0dp', layout_weight = 1, layout_height = 'wrap' },
        { Button, id = 'exit', text = 'Exit', layout_width = '0dp', layout_weight = 1, layout_height = 'wrap' } }
    rows[#rows+1] = label('statusText', S.statusText or '')
    local views, show = M.screen(M.APP_TITLE, rows)
    S.ui = views
    views.textInput.setFilters({InputFilter.LengthFilter(M.MAX_CHAR_LIMIT)})
    views.textInput.setEnabled(not S.isWritingScript)
    views.textInput.setText(M.cfg.userText)
    views.textInput.addTextChangedListener({ afterTextChanged = function(s)
        M.cfg.userText = s.toString(); M.saveDraftText(M.cfg.userText)
    end })
    M.bindChoice(views.voice, prefixed('Voice', M.VOICE_LIST), M.cfg.singleVoice, function(v) M.cfg.singleVoice = v; M.saveSettings() end, M.RAW_VOICES)
    -- The first row announces the saved music; the menu still includes that track for editing.
    local musicLabels = {'Background music: ' .. M.describeMusic(M.music.name, M.music.path, M.music.volume)}
    local musicValues = {'current'}
    for _, name in ipairs(M.MUSIC_LIST) do musicLabels[#musicLabels+1] = name; musicValues[#musicValues+1] = name end
    M.bindChoice(views.music, musicLabels, 'current', function(v) if v ~= 'current' then M.chooseMusic(v) end end, musicValues)
    M.bindChoice(views.style, prefixed('Prompt', M.SINGLE_STYLE_LIST), M.cfg.singleStyle, function(v)
        if v == M.CUSTOM_STYLE_NAME then M.showPromptEditor()
        else M.lastPreset = v; M.cfg.singleStyle = v; M.saveSettings(); M.showHome() end
    end, M.SINGLE_STYLE_LIST)
    M.bindChoice(views.language, prefixed('Language', M.LANGUAGES), M.cfg.lang, function(v) M.cfg.lang = v; M.saveSettings() end, M.LANGUAGES)
    if views.editPrompt then views.editPrompt.onClick = M.showPromptEditor end
    views.import.onClick = function()
        if S.isWritingScript then M.speakOnly('Please wait for the script.'); return end
        M.openTextImport()
    end
    views.single.onClick = function() M.startJob(M.MODE_LIST[1]) end
    views.dual.onClick = M.showTwoVoices
    views.createScriptBtn.onClick = M.showScriptOptions
    if views.result then views.result.onClick = M.showResult end
    views.settings.onClick = M.showSettingsDialog
    views.paste.onClick = function()
        if S.isWritingScript then M.speakOnly('Please wait for the script.'); return end
        local clipboard = context.getSystemService(Context.CLIPBOARD_SERVICE)
        local data = clipboard.getPrimaryClip()
        if not data or data.getItemCount() == 0 then M.speakOnly('No clipboard text.'); return end
        local text = data.getItemAt(0).getText()
        if not text then M.speakOnly('No clipboard text.'); return end
        local typed = tostring(text)
        local existing = tostring(views.textInput.getText().toString())
        local length = utf8.len(typed) or 0
        if length == 0 or (utf8.len(existing) or 0) + length > M.MAX_CHAR_LIMIT then M.speakOnly('The pasted text is too long or unreadable.'); return end
        views.textInput.append(typed)
    end
    views.clear.onClick = function()
        if S.isWritingScript then M.speakOnly('Please wait for the script.'); return end
        views.textInput.setText(''); M.cfg.userText = ''; M.saveDraftText(''); M.clearAllResumeData()
    end
    views.exit.onClick = function() M.closeScreen(); S.route = 'closed' end
    show()
end

function M.showMain()
    M.loadSettings(); M.loadMusic(); M.outputFormat = M.prefs.getString("output_format", "WAV")
    S.showResult = M.showResult
    if S.isGenerating then M.showProgress()
    elseif S.route == 'ready' or S.route == 'result' then M.showResult()
    else M.showHome() end
end

-- Uses one window and one list; selecting a folder replaces the list contents.
function M.openLocalBrowser(title, done, filter)
    local root = tostring(Environment.getExternalStorageDirectory().getPath())
    local dir = filter and M.prefs.getString('music_folder', root) or root
    if dir ~= root and (dir:sub(1, #root + 1) ~= root .. '/' or not File(dir).exists()) then dir = root end
    local views, show = M.screen(title, {
        { ListView, id = 'entries', contentDescription = 'Folders and files', layout_width = 'fill', layout_height = '320dp' },
        label('location', ''), button('cancel', 'CANCEL')
    })
    local entries = {}
    local function openFolder()
        local list = File(dir).listFiles()
        local folders, files = {}, {}
        if list then
            for i = 0, #list - 1 do
                local f = list[i]
                local name = tostring(f.getName())
                if name:sub(1,1) ~= '.' then
                    if f.isDirectory() then folders[#folders+1] = name
                    elseif not filter or filter(name) then files[#files+1] = name end
                end
            end
        end
        table.sort(folders); table.sort(files)
        entries = {}
        local names = {}
        local function row(kind, name, spoken)
            entries[#entries+1] = {kind, name}; names[#names+1] = spoken or name
        end
        if dir ~= root then row('back', '', 'Back to previous folder') end
        for _, name in ipairs(folders) do row('folder', name, 'Folder: ' .. name) end
        for _, name in ipairs(files) do row('file', name) end
        if #names == 0 then row('empty', '', 'No accessible files or folders') end
        views.entries.setAdapter(ArrayAdapter(context, android.R.layout.simple_list_item_1, names))
        views.location.setText(dir)
    end
    views.entries.onItemClickListener = { onItemClick = function(_, _, pos)
        local entry = entries[pos + 1]
        if not entry then return end
        if entry[1] == 'file' then
            if filter then local ed = M.prefs.edit(); ed.putString('music_folder', dir); ed.commit() end
            local path = dir .. '/' .. entry[2]; M.closeScreen(); done(path); return
        end
        if entry[1] == 'back' then dir = dir:match('^(.*)/[^/]+$') or root
        elseif entry[1] == 'folder' then dir = dir .. '/' .. entry[2]
        else return end
        openFolder()
        M.speakOnly('Folder: ' .. (dir:match('([^/]+)$') or dir))
    end }
    views.cancel.onClick = function() M.closeScreen(); done(nil) end
    openFolder(); show()
end

function M.showMusicBrowser(done)
    M.openLocalBrowser('Choose your own music', done, M.isAudioName)
end

-- Entry Point

local okMain, errMain = pcall(M.showMain)
if not okMain then
    pcall(function() M.logIssue("Startup", tostring(errMain)) end)
    pcall(function() Toast.makeText(context, "Script start error: " .. tostring(errMain), Toast.LENGTH_LONG).show() end)
    pcall(function() service.speak("Script start error: " .. tostring(errMain)) end)
end