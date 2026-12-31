require "import"
import "com.androlua.Http"
import "android.widget.Toast"
import "android.app.AlertDialog"
import "android.view.WindowManager"
import "android.os.Handler"
import "android.os.Looper"
import "java.io.File"
local clean_var_1 = true
local clean_var_2 = "https://raw.githubusercontent.com/samiullah03444428450-boop/gemini-studio/main/version.txt"
local clean_var_3 = "https://raw.githubusercontent.com/samiullah03444428450-boop/gemini-studio/main/studio.lua"
local clean_var_4 = "1.0"
local clean_var_5  = "/storage/emulated/0/解说/Plugins/Gemini Audio & Broadcast Studio/main.lua"
local clean_var_6  = "/storage/emulated/0/解说/Plugins/Gemini Audio & Broadcast Studio/old_main.lua"
local clean_var_7  = "/storage/emulated/0/解说/Plugins/Gemini Audio & Broadcast Studio/version.txt"
-- Auto-Updater Decrypt Engine (Internal)
local function clean_var_8(hexStr)
    local k = {17*5, 71*2, 21*3, 73*3, 47*2}
    local kl = #k
    local t = {}
    local idx = 1
    for i = 1, #hexStr, 2 do
        local b = tonumber(hexStr:sub(i, i+1), 16)
        if b then
            local kb = k[((idx - 1) % kl) + 1]
            local modK = bit32.bxor(kb, idx % 256)
            table.insert(t, string.char(bit32.bxor(b, modK)))
            idx = idx + 1
        end
    end
    return table.concat(t)
end
-- Running old_main.lua code safely
if File(clean_var_6).exists() then
    local f = io.open(clean_var_6, "r")
    if f then
        local content = f:read("*a")
        f:close()
        local rawCode = nil
        if content:find("^xcp2:") then
            rawCode = clean_var_8(content:sub(6))
        elseif content:find("^xcip:") then
            -- Old V4.8 weak decryptor embedded fallback
            local oK = {85, 142, 63, 219, 94}
            local oT, oIdx = {}, 1
            local oldHex = content:sub(6)
            for i=1, #oldHex, 2 do
                local ob = tonumber(oldHex:sub(i, i+1), 16)
                if ob then
                    table.insert(oT, string.char(bit32.bxor(ob, oK[((oIdx-1)%#oK)+1])))
                    oIdx = oIdx + 1
                end
            end
            rawCode = table.concat(oT)
        end
        if rawCode then
            local chunkExecuted = false
            local compiledChunk, err = load(function()
                if chunkExecuted then return nil end
                chunkExecuted = true
                return rawCode
            end, "=old_main.lua", "bt", _G)
            if compiledChunk then
                local success, runtimeErr = pcall(compiledChunk)
                if not success then pcall(dofile, clean_var_6) end
            else
                pcall(dofile, clean_var_6)
            end
        else
            pcall(dofile, clean_var_6)
        end
    end
end
-- Background Auto-Update Checker Engine
Handler(Looper.getMainLooper()).postDelayed(Runnable{run=function()
    Http.get(clean_var_2, function(code, response)
        if code == 200 and response then
            local serverFullContent = tostring(response)
            local onlineVersion = serverFullContent:match("([^\r\n]+)") or clean_var_4
            onlineVersion = onlineVersion:gsub("^%s*(.-)%s*$", "%1")
            if #onlineVersion > 15 then return end
            local updateMessage = ""
            local msgStart = serverFullContent:find("[\r\n]")
            if msgStart then
                updateMessage = serverFullContent:sub(msgStart + 1):gsub("^%s*(.-)%s*$", "%1")
            end
            local f = io.open(clean_var_7, "r")
            local localFullContent = f and f:read("*a") or clean_var_4
            if f then f:close() end
            local localVersion = localFullContent:match("([^\r\n]+)") or clean_var_4
            localVersion = localVersion:gsub("^%s*(.-)%s*$", "%1")
            local currentCtx = service or activity
if onlineVersion ~= localVersion then
                local updateAlertDlg = AlertDialog.Builder(currentCtx)
                updateAlertDlg.setTitle("Update Available!")
                local dialogMsg = "Server Version: " .. onlineVersion .. "\nYour Version: " .. localVersion
                if updateMessage ~= "" then
                    dialogMsg = dialogMsg .. "\n\n[What's New]:\n" .. updateMessage
                end
                updateAlertDlg.setMessage(dialogMsg)
                updateAlertDlg.setCancelable(false)
                updateAlertDlg.setPositiveButton("Update", function(dialogInterface, itemIndex)
                    Toast.makeText(currentCtx, "Downloading update...", 0).show()
                    -- Fetching New File from GitHub
                    Http.get(clean_var_3, function(c, content)
                        if c == 200 and content then
                            local serverCode = tostring(content)
                            if #serverCode < 10 then return end
                            local encryptedContent = serverCode
                            -- Encrypting the downloaded server file right away using Advanced Math Formula
                            if not serverCode:find("clean_var_2") and not serverCode:find("^xcp2:") then
                                local k = {17*5, 71*2, 21*3, 73*3, 47*2}
                                local kl = #k
                                local t = {}
                                for i = 1, #serverCode do
                                    local b = string.byte(serverCode, i)
                                    local kb = k[((i - 1) % kl) + 1]
                                    local modK = bit32.bxor(kb, i % 256)
                                    table.insert(t, string.format("%02X", bit32.bxor(b, modK)))
                                end
                                encryptedContent = "xcp2:" .. table.concat(t)
                            end
                            local mf = io.open(clean_var_6, "w")
                            if mf then mf:write(encryptedContent) mf:close() end
                            local vf = io.open(clean_var_7, "w")
                            if vf then vf:write(serverFullContent) vf:close() end
                            local successDlg = AlertDialog.Builder(currentCtx)
                            successDlg.setTitle("Status")
                            successDlg.setMessage("Update Successful! Please restart the extension.")
                            successDlg.setPositiveButton("OK", nil)
                            local sd2 = successDlg.create()
                            if service then sd2.getWindow().setType(WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY) end
                            sd2.show()
                        end
                    end)
                end)
                updateAlertDlg.setNegativeButton("Later", nil)
                local d1 = updateAlertDlg.create()
                if service then d1.getWindow().setType(WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY) end
                d1.show()
            elseif serverFullContent:gsub("^%s*(.-)%s*$", "%1") ~= localFullContent:gsub("^%s*(.-)%s*$", "%1") and updateMessage ~= "" then
                local msgDialog = AlertDialog.Builder(currentCtx)
                msgDialog.setTitle("Important Announcement")
                msgDialog.setMessage(updateMessage)
                msgDialog.setPositiveButton("OK", function()
                    local vf = io.open(clean_var_7, "w")
                    if vf then vf:write(serverFullContent) vf:close() end
                end)
                local d3 = msgDialog.create()
                if service then d3.getWindow().setType(WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY) end
                d3.show()
            end
        end
    end)
end}, 1500)
