-- ============================================================================
-- CẤU HÌNH LINK UI GITHUB (Dán link Raw GitHub của file SylPhin_UI.lua vào đây)
-- Ví dụ: "https://raw.githubusercontent.com/TenUser/TenRepo/main/SylPhin_UI.lua"
-- ============================================================================
do
    local UI_GITHUB_URL = "https://raw.githubusercontent.com/ThienbaoSylphin/SylPhin/refs/heads/main/SylPhin_UI.lua"
    local SCRIPT_GITHUB_URL = "" -- (Tùy chọn) Link Raw của file script chính để chạy lại khi Hop Server

    local env = (getgenv and getgenv()) or _G
    if type(UI_GITHUB_URL) == "string" and UI_GITHUB_URL ~= "" and UI_GITHUB_URL ~= "PASTE_RAW_GITHUB_UI_URL_HERE" then
        env.SYLPHIN_UI_URL = UI_GITHUB_URL
    end
    if type(SCRIPT_GITHUB_URL) == "string" and SCRIPT_GITHUB_URL ~= "" then
        env.SYLPHIN_SCRIPT_URL = SCRIPT_GITHUB_URL
    end
end

if not game:IsLoaded() then game.Loaded:Wait() end
repeat task.wait() until game:GetService("Players").LocalPlayer

if _G.RJR_HUB_autobounty_Loaded then
    local env = (getgenv and getgenv()) or _G
    if type(env.SylPhinUI) == "table" and type(env.SylPhinUI.SetOpen) == "function" then
        pcall(env.SylPhinUI.SetOpen, true)
    elseif type(env.SylPhinLoadUI) == "function" then
        task.spawn(env.SylPhinLoadUI)
    end
    return
end

_G.RJR_HUB_autobounty_Loaded = true
if not game:GetService("Players").LocalPlayer.Character then
    task.wait(5) -- let the game settle on a fresh server join
else
    task.wait(1)
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local VirtualInputManager = game:GetService("VirtualInputManager")
local VirtualUser = game:GetService("VirtualUser")
local CommF = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("CommF_")
local CommE = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("CommE")

local LocalPlayer = Players.LocalPlayer
local Net = ReplicatedStorage:WaitForChild("Modules"):WaitForChild("Net")


-- [CHANGED] Gravity F / flee state is grouped to keep the chunk below Luau's local-register limit.
local GetCombatStatus -- assigned below; shared with Gravity TP recovery
local AutoBountyArmed -- forward-declared for Gravity TP recovery callbacks
local GravityState = {
    ScriptAlive = true,
    Conns = {},
    CleanupFns = {},
    TP_DISTANCE = 2000,
    TP_RECOVERY_DISTANCE = 1000, -- reset recovery only if still farther than 1000 studs
    TP_ABOVE_STUDS = 700,
    FLEE_TWEEN_UP = 150,
    FLEE_ENEMY_ABOVE_MIN = 500,
    FLEE_ENEMY_ABOVE_MAX = 1000,
    FLEE_SKY_Y = 67000,
    REPEAT_F_ON_SAME_TARGET = true,
    GravityFEnabled = true,
    GravityFTeamReadyAt = math.huge,
    LastFSequenceTarget = nil,
    FSequenceRunning = false,
    LastInstantTPAt = 0,
    TeleportAttemptBusy = false,
    TeleportRecoveryInProgress = false,
    FailedTargetRoot = nil,
    FailedTeleportCount = 0,
    NextTeleportAttemptAt = 0,
    GTP = {}
}

function GravityState.Track(conn)
    if conn then
        GravityState.Conns[#GravityState.Conns + 1] = conn
    end
    return conn
end

function GravityState.OnShutdown(fn)
    if type(fn) == "function" then
        GravityState.CleanupFns[#GravityState.CleanupFns + 1] = fn
    end
end

do
    local uis = game:GetService("UserInputService")
    local pg = LocalPlayer and LocalPlayer:FindFirstChild("PlayerGui")
    local touchOnly = (pg and pg:FindFirstChild("TouchGui") ~= nil)
        or (uis.TouchEnabled and not uis.KeyboardEnabled)
    local execName = ""
    if type(identifyexecutor) == "function" then
        local ok, name = pcall(identifyexecutor)
        if ok and type(name) == "string" then execName = string.lower(name) end
    elseif type(getexecutorname) == "function" then
        local ok, name = pcall(getexecutorname)
        if ok and type(name) == "string" then execName = string.lower(name) end
    end
    local iosExec = execName:find("ios", 1, true) ~= nil
        or execName:find("appleware", 1, true) ~= nil
    GravityState.IsMobile = touchOnly or iosExec
    GravityState.IsIOS = iosExec or touchOnly

    function GravityState.SafeIsFile(path)
        if type(path) ~= "string" or path == "" or type(isfile) ~= "function" then return false end
        local ok, res = pcall(isfile, path)
        return ok and res == true
    end
    function GravityState.SafeReadFile(path)
        if not GravityState.SafeIsFile(path) or type(readfile) ~= "function" then return nil end
        local ok, res = pcall(readfile, path)
        return (ok and type(res) == "string") and res or nil
    end
    function GravityState.SafeMakeFolder(path)
        if type(path) ~= "string" or path == "" or type(makefolder) ~= "function" then return false end
        if type(isfolder) == "function" then
            local ok, exists = pcall(isfolder, path)
            if ok and exists == true then return true end
        end
        return select(1, pcall(makefolder, path)) == true
    end
    function GravityState.SafeWriteFile(path, content)
        if type(path) ~= "string" or path == "" or type(writefile) ~= "function" then return false end
        return select(1, pcall(writefile, path, tostring(content or ""))) == true
    end
    function GravityState.SafeDelFile(path)
        if not GravityState.SafeIsFile(path) or type(delfile) ~= "function" then return false end
        return select(1, pcall(delfile, path)) == true
    end
end

-- Tap hotkeys 1, 2, 3, and 4 once shortly after joining a server (PC only; mobile equips via Humanoid).
if not GravityState.IsMobile then
    task.spawn(function()
        task.wait(math.random(6, 7))
        for _, keyCode in ipairs({Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four}) do
            if not GravityState.ScriptAlive then break end
            pcall(function() VirtualInputManager:SendKeyEvent(true, keyCode, false, game) end)
            task.wait(0.08)
            pcall(function() VirtualInputManager:SendKeyEvent(false, keyCode, false, game) end)
            task.wait(0.12)
        end
    end)
end

-- [CHANGED] Read SetCooldown and invoke the Gravity RemoteFunction.
;(function()
    local GTP = GravityState.GTP

    local function isGravityTool(item)
        if not item or not item:IsA("Tool") then return false end
        if item.Name == "Gravity-Gravity" then return true end
        local orig = item:GetAttribute("OriginalName") or item:GetAttribute("WeaponName")
        if type(orig) == "string" and (orig == "Gravity-Gravity" or orig:lower():find("gravity", 1, true)) then
            return true
        end
        if item.ToolTip == "Blox Fruit" then
            local low = item.Name:lower()
            if low:find("gravity", 1, true) or low:find("trọng lực", 1, true) then
                return true
            end
        end
        return false
    end

    local function findGravityTool(char)
        if char then
            local direct = char:FindFirstChild("Gravity-Gravity")
            if direct and direct:IsA("Tool") then return direct end
            for _, item in ipairs(char:GetChildren()) do
                if isGravityTool(item) then return item end
            end
        end
        local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
        if backpack then
            local direct = backpack:FindFirstChild("Gravity-Gravity")
            if direct and direct:IsA("Tool") then return direct end
            for _, item in ipairs(backpack:GetChildren()) do
                if isGravityTool(item) then return item end
            end
        end
        return nil
    end

    local function cooldownBar()
        local ok, bar = pcall(function()
            local pg = LocalPlayer:FindFirstChild("PlayerGui")
            local main = pg and pg:FindFirstChild("Main")
            local skills = main and main:FindFirstChild("Skills")
            local gTool = findGravityTool(LocalPlayer.Character)
            local gravity = skills and ((gTool and skills:FindFirstChild(gTool.Name)) or skills:FindFirstChild("Gravity-Gravity"))
            local f = gravity and gravity:FindFirstChild("F")
            local cooldown = f and f:FindFirstChild("Cooldown")
            if cooldown and cooldown:IsA("GuiObject") then return cooldown end
            return nil
        end)
        return ok and bar or nil
    end

    -- getcooldown() reads the live Gravity F cooldown indicator. A visible,
    -- non-empty bar means the skill is still cooling down.
    local function getcooldown()
        local bar = cooldownBar()
        if not bar then return nil end
        if not bar.Visible then return false end
        return bar.AbsoluteSize.X > 1 and bar.Size.X.Scale > 0.001
    end

    function GTP.fReady()
        local ok, ready = pcall(function()
            local cooling = getcooldown()
            if cooling ~= nil then return cooling == false end
            -- On a fresh join the F cooldown widget may not exist until Gravity is equipped.
            -- Treat it as ready only when the equipped tool and its Humanoid RemoteFunction exist.
            local char = LocalPlayer.Character
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            local gTool = findGravityTool(char)
            if not char or not hum or not gTool or gTool.Parent ~= char then return false end
            for _, child in ipairs(hum:GetChildren()) do
                if child:IsA("RemoteFunction") then return true end
            end
            return false
        end)
        return ok and ready == true
    end

    -- Match the supplied Gravity Click TP exactly: prefer the unnamed
    -- Humanoid RemoteFunction, then fall back to the first RemoteFunction.
    local function findRemote(hum)
        if not hum then return nil end
        local direct
        pcall(function() direct = hum:FindFirstChild("") end)
        if direct and direct:IsA("RemoteFunction") then return direct end
        local ok, remote = pcall(function()
            for _, child in ipairs(hum:GetChildren()) do
                if child:IsA("RemoteFunction") then return child end
            end
            return nil
        end)
        return ok and remote or nil
    end

    local function hasNonGravityFruit(char)
        local data = LocalPlayer:FindFirstChild("Data")
        local df = data and data:FindFirstChild("DevilFruit")
        if df then
            local val = tostring(df.Value or "")
            if val ~= "" and not val:lower():find("gravity", 1, true) then
                return true
            end
        end
        for _, container in ipairs({ char, LocalPlayer:FindFirstChildOfClass("Backpack") }) do
            if container then
                for _, item in ipairs(container:GetChildren()) do
                    if item:IsA("Tool") and item.ToolTip == "Blox Fruit"
                        and not isGravityTool(item) then
                        return true
                    end
                end
            end
        end
        return false
    end

    local function equipGravity(char, hum)
        local ok, equipped = pcall(function()
            local tool = findGravityTool(char)
            if not tool then return false end
            if tool.Parent ~= char then hum:EquipTool(tool) end
            return tool.Parent == char
        end)
        return ok and equipped == true
    end

    function GTP.prepare()
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not char or not hum or hum.Health <= 0 then return false end
        return equipGravity(char, hum)
    end

    -- Gravity F teleport. Keep the fruit equipped for one full second before
    -- resolving the Humanoid remote and firing the same request as Click TP.
    function GTP.teleportTo(targetRoot)
        if GravityState.TeleportAttemptBusy or GravityState.TeleportRecoveryInProgress
            or tick() < GravityState.NextTeleportAttemptAt then return false end
        if not targetRoot or not targetRoot.Parent or not GravityState.GravityFEnabled then return false end
        if GravityState.IsFleeOrEscape and GravityState.IsFleeOrEscape() then return false end
        if hasNonGravityFruit(LocalPlayer.Character) then return false end

        GravityState.TeleportAttemptBusy = true
        task.spawn(function()
            local invoked, opponentNear = false, false
            local ok, err = pcall(function()
                local deadline = tick() + 20
                local char, hum, tool

                -- Wait for the character and Gravity fruit to finish loading after join.
                while tick() < deadline and targetRoot and targetRoot.Parent do
                    if GravityState.IsFleeOrEscape and GravityState.IsFleeOrEscape() then return end
                    char = LocalPlayer.Character
                    hum = char and char:FindFirstChildOfClass("Humanoid")
                    if char and hum and hum.Health > 0 then
                        tool = findGravityTool(char)
                        if tool or hasNonGravityFruit(char) then break end
                    end
                    task.wait(0.15)
                end
                if not tool or not char or not hum then return end

                -- Equip and deliberately keep Gravity selected for one second.
                if tool.Parent ~= char then hum:EquipTool(tool) end
                local equipDeadline = tick() + 2
                while tick() < equipDeadline and tool.Parent ~= char do
                    if GravityState.IsFleeOrEscape and GravityState.IsFleeOrEscape() then return end
                    task.wait(0.05)
                end
                if tool.Parent ~= char then return end
                task.wait(1)
                if GravityState.IsFleeOrEscape and GravityState.IsFleeOrEscape() then return end

                -- Wait for Gravity F's cooldown to become ready, then add the
                -- requested 0.5-second buffer before sending the teleport request.
                local cooldownDeadline = tick() + 20
                local cooldownReady = false
                while tick() < cooldownDeadline and targetRoot and targetRoot.Parent do
                    if GravityState.IsFleeOrEscape and GravityState.IsFleeOrEscape() then return end
                    if GTP.fReady() then
                        task.wait(0.5)
                        if GTP.fReady() then
                            cooldownReady = true
                            break
                        end
                    end
                    task.wait(0.05)
                end
                if not cooldownReady then return end
                if GravityState.IsFleeOrEscape and GravityState.IsFleeOrEscape() then return end

                -- Reacquire the live character, tool, and remote after the cooldown wait.
                char = LocalPlayer.Character
                hum = char and char:FindFirstChildOfClass("Humanoid")
                if not char or not hum or hum.Health <= 0 or not targetRoot or not targetRoot.Parent then return end
                tool = findGravityTool(char)
                if not tool or tool.Parent ~= char then return end
                local remote = findRemote(hum)
                if not remote or not remote.Parent or not GTP.fReady() then return end

                local destination = targetRoot.CFrame
                -- Mark the attempt before invoking: InvokeServer can error even
                -- when the request was sent, and that still needs distance checking.
                invoked = true
                remote:InvokeServer("F", true, destination, Vector3.zero, true)

                -- Success is determined ONLY by distance to the opponent.
                -- Character movement from its previous position is not checked.
                task.wait(1.25)
                local liveChar = LocalPlayer.Character
                local liveRoot = liveChar and liveChar:FindFirstChild("HumanoidRootPart")
                if liveRoot and targetRoot and targetRoot.Parent then
                    opponentNear = (targetRoot.Position - liveRoot.Position).Magnitude
                        <= GravityState.TP_RECOVERY_DISTANCE
                end
            end)

            if ok and invoked and opponentNear then
                GravityState.LastInstantTPAt = tick()
                GravityState.FailedTargetRoot = nil
                GravityState.FailedTeleportCount = 0
                GravityState.NextTeleportAttemptAt = tick() + 1.5
            else
                -- Count a failed attempt only when the server request was actually sent
                -- and the opponent is still more than 1000 studs away.
                if invoked and targetRoot and targetRoot.Parent and GravityState.GravityFEnabled then
                    task.wait(0.25)

                    local liveChar = LocalPlayer.Character
                    local liveRoot = liveChar and liveChar:FindFirstChild("HumanoidRootPart")
                    local opponentStillFar = liveRoot
                        and (targetRoot.Position - liveRoot.Position).Magnitude > GravityState.TP_RECOVERY_DISTANCE

                    if opponentStillFar then
                        if GravityState.FailedTargetRoot ~= targetRoot then
                            GravityState.FailedTargetRoot = targetRoot
                            GravityState.FailedTeleportCount = 0
                        end
                        GravityState.FailedTeleportCount += 1
                        GravityState.NextTeleportAttemptAt = tick() + 0.75

                        -- Restore the two-failed-attempt threshold before recovery.
                        if GravityState.FailedTeleportCount >= 2
                            and not GravityState.TeleportRecoveryInProgress then
                            GravityState.TeleportRecoveryInProgress = true
                            task.spawn(function()
                                local safeChecks = 0
                                while GravityState.GravityFEnabled and AutoBountyArmed
                                    and GravityState.FailedTargetRoot == targetRoot
                                    and targetRoot and targetRoot.Parent do
                                    local currentChar = LocalPlayer.Character
                                    local currentRoot = currentChar and currentChar:FindFirstChild("HumanoidRootPart")
                                    if not currentRoot then
                                        safeChecks = 0
                                        task.wait(0.5)
                                        continue
                                    end

                                    -- Keep checking opponent distance, never local movement.
                                    local distance = (targetRoot.Position - currentRoot.Position).Magnitude
                                    if distance <= GravityState.TP_RECOVERY_DISTANCE then
                                        -- The opponent is close enough; do not reset.
                                        break
                                    end

                                    -- Match Server Hop's combat gate: wait only while
                                    -- bounty/honor is actually at risk. InCombatNoRisk is
                                    -- allowed, just as it is for the server-hop flow.
                                    local status = GetCombatStatus and GetCombatStatus() or "BountyAtRisk"
                                    if status ~= "BountyAtRisk" then
                                        safeChecks += 1
                                        if safeChecks >= 2 then
                                            local liveHum = currentChar:FindFirstChildOfClass("Humanoid")
                                            local finalRoot = currentChar:FindFirstChild("HumanoidRootPart")
                                            local finalStatus = GetCombatStatus and GetCombatStatus() or "BountyAtRisk"
                                            if liveHum and liveHum.Health > 0 and finalRoot
                                                and GravityState.FailedTargetRoot == targetRoot
                                                and targetRoot and targetRoot.Parent
                                                and (targetRoot.Position - finalRoot.Position).Magnitude > GravityState.TP_RECOVERY_DISTANCE
                                                and finalStatus ~= "BountyAtRisk" then
                                                GravityState.FailedTeleportCount = 0
                                                GravityState.FailedTargetRoot = nil
                                                -- Reset only after the same risk gate used by Server Hop passes.
                                                liveHum.Health = 0
                                            end
                                            break
                                        end
                                    else
                                        safeChecks = 0
                                    end
                                    task.wait(0.5)
                                end
                                GravityState.TeleportRecoveryInProgress = false
                            end)
                        end
                    else
                        -- The opponent is within 1000 studs; treat this as success.
                        GravityState.LastInstantTPAt = tick()
                        GravityState.FailedTargetRoot = nil
                        GravityState.FailedTeleportCount = 0
                        GravityState.NextTeleportAttemptAt = tick() + 1.5
                    end
                else
                    -- No request was sent (for example, cooldown/tool setup failed):
                    -- retry normally, but do not count it as a failed teleport attempt.
                    GravityState.NextTeleportAttemptAt = tick() + 0.75
                end
                if not ok then warn("[SylPhin Gravity TP] " .. tostring(err)) end
            end
            GravityState.TeleportAttemptBusy = false
        end)
        return true
    end

    function GTP.pressF(aimPos)
        local request = { Started = false, Finished = false, Succeeded = false }
        task.spawn(function()
            local ok = pcall(function()
                if not GravityState.GravityFEnabled or tick() < GravityState.GravityFTeamReadyAt or not GTP.fReady() then return end
                local char = LocalPlayer.Character
                local hum = char and char:FindFirstChildOfClass("Humanoid")
                if not char or not hum or hum.Health <= 0 then return end
                if not equipGravity(char, hum) then return end
                local remote = findRemote(hum)
                if not remote or not GTP.fReady() then return end
                request.Started = true
                remote:InvokeServer("F", true, CFrame.new(aimPos), Vector3.new(0, 0, 0), true)
            end)
            request.Succeeded = ok and request.Started
            request.Finished = true
        end)
        return request
    end
    function GTP.runFSequence(aimProvider, shouldAbort, onFirstCooldown)
        if not GravityState.GravityFEnabled then return end
        local function aborted()
            local ok, result = pcall(shouldAbort)
            return not GravityState.ScriptAlive or not ok or result == true or not GravityState.GravityFEnabled
        end
        local function waitUntilReady()
            while true do
                if aborted() then return false end
                pcall(GTP.prepare)
                if GTP.fReady() and tick() >= GravityState.GravityFTeamReadyAt then return true end
                RunService.Heartbeat:Wait()
            end
        end
        if not waitUntilReady() or aborted() then return false end
        local ok, aimPos = pcall(aimProvider)
        if not ok or not aimPos or aborted() then return false end

        -- Keep Fruit F as the exclusive first action after an instant teleport.
        -- Retry until the actual cooldown UI changes; a successful InvokeServer
        -- return alone is not treated as proof that the move was accepted.
        local function fireAndConfirm(position)
            while not aborted() do
                if not GTP.fReady() and not waitUntilReady() then return false end
                local request = GTP.pressF(position)
                while request and not request.Finished and GTP.fReady() do
                    if aborted() then return false end
                    RunService.Heartbeat:Wait()
                end
                if not GTP.fReady() then return true end
                if aborted() then return false end

                -- The call completed but no cooldown began: refresh the aim and retry.
                task.wait(0.15)
                local success, refreshed = pcall(aimProvider)
                if not success or not refreshed then return false end
                position = refreshed
            end
            return false
        end

        if not fireAndConfirm(aimPos) or aborted() then return false end
        if onFirstCooldown then pcall(onFirstCooldown) end
        return true
    end
end)()

local LangMap = {
    ["Restoring visuals; the original flag is unavailable, rejoin to reset it"] = "Đang khôi phục đồ họa; vào lại server để đặt lại hoàn toàn",
    ["Main loop error (auto recovered)"] = "Lỗi vòng lặp chính (đã tự khôi phục)",
    ["Random"] = "Ngẫu nhiên",
    ["> 3M"] = "> 3M",
    ["> 5M"] = "> 5M",
    ["> 10M"] = "> 10M",
    ["> 15M"] = "> 15M",
    ["> 25M"] = "> 25M",
    ["> 35M"] = "> 35M",
    ["> 50M"] = "> 50M",
    ["[ PVP ON ]"] = "[ BẬT PVP ]",
    ["[ PVP OFF ]"] = "[ TẮT PVP ]",
    ["；"] = "; ",
    ["Serialize failed: "] = "Lỗi mã hóa cấu hình: ",
    [" / fallback failed too: "] = " / lưu dự phòng cũng thất bại: ",
    ["File API unavailable; settings are saved for this executor session only."] = "Executor không hỗ trợ lưu file; chỉ lưu trong phiên hiện tại.",
    ["Disk saving is unavailable; settings are kept for this executor session."] = "Không thể lưu file; cài đặt vẫn được giữ trong phiên chạy này.",
    ["All-server earned total reset"] = "Đã đặt lại tổng bounty kiếm được ở mọi server",
    ["Electric Claw and Both are only available on PC"] = "Electric Claw và Cả hai chỉ dùng được trên PC",
    ["Select that skill below first"] = "Hãy bật chiêu đó ở mục vũ khí bên dưới trước",
    ["Settings saved"] = "Đã lưu cài đặt",
    ["Settings could not be saved to a file"] = "Không thể lưu cài đặt ra file",
    ["Settings loaded"] = "Đã tải cài đặt",
    ["No saved settings were found"] = "Không tìm thấy cài đặt đã lưu",
    ["Auto Bounty off"] = "Auto Bounty đang tắt",
    ["Escaping low health"] = "Đang bay trốn do máu thấp",
    ["Escaping Portal dimension"] = "Đang thoát khỏi không gian Portal",
    ["Hopping to another server"] = "Đang đổi sang server khác",
    ["Inf Range"] = "Tầm đánh vô hạn (Inf Range)",
    ["Chasing "] = "Đang săn ",
    ["Searching for targets"] = "Đang tìm mục tiêu",
    ["Recovering from Haunted Ship"] = "Đang thoát khỏi Tàu Ma",
    ["COMBAT"] = "ĐANG PK",
    ["PLAYERS"] = "NGƯỜI CHƠI",
    ["Enable Auto Bounty to run Inf Range"] = "Hãy bật Tự động săn Bounty để chạy Tầm đánh vô hạn",
    ["Dragonheart / Electric Claw not found in inventory"] = "Không tìm thấy kiếm Dragonheart / Electric Claw trong túi đồ",
}

function LangMap.Normalize(value)
    if type(value) == "string" then
        local clean = string.lower((value:gsub("^%s+", ""):gsub("%s+$", "")))
        if clean == "tiếng việt" or clean == "tieng viet" or clean == "vietnamese" or clean == "vi" or clean == "vn" or clean == "vie" then
            return "Tiếng Việt"
        elseif clean == "english" or clean == "en" or clean == "eng" then
            return "English"
        end
    end
    return nil
end

local LangVietnamese = (function()
    local env = getgenv and getgenv()
    if type(env) ~= "table" then return false end
    local raw = env.Language
    if type(raw) ~= "string" then raw = env.language end
    return LangMap.Normalize(raw) == "Tiếng Việt"
end)()

local function T(text)
    if not LangVietnamese then return text end
    return LangMap[text] or text
end

if getgenv and getgenv().AutoBountyMainLoaded and getgenv().AutoBountyMainReady then
    local env = getgenv()
    if type(env.SylPhinUI) == "table" and type(env.SylPhinUI.SetOpen) == "function" then
        pcall(env.SylPhinUI.SetOpen, true)
    elseif type(env.SylPhinLoadUI) == "function" then
        task.spawn(env.SylPhinLoadUI)
    end
    return
end
if getgenv then
    getgenv().AutoBountyMainLoaded = true
end

local LastCaughtError = nil

local function SafeCall(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then
        LastCaughtError = tostring(err)
    end
    return ok, err
end

local SaveConfig
local ConfigLoading = true

local InjectedConfig = (function()
    local env = getgenv and getgenv()
    local cfg = env and env.Config
    if type(cfg) ~= "table" then return nil end
    return cfg
end)()
AutoBountyArmed = false -- restored from saved preferences after configuration loads

local Settings = {
    AutoBounty = false,
    LockAtReward = false,
    RewardLockTarget = 30000000,
    CustomTweenSpeed = 200,
    BypassTweenSpeed = false,
    SkillOrder = {},
    UseSkillCombo = false,
    ComboPick = "None",
    MeleeSkills = { "Z", "X", "C" },
    SwordSkills = { "Z", "X" },
    FruitSkills = { "X" },
    GunSkills = { "Z", "X" },
    V4Only = { Melee = false, Sword = false, ["Blox Fruit"] = false, Gun = false },
    FPSBoost = false,
    UltraFixLag = false,
    Disable3DRender = false,
    FPSCap = "Default",
    WaterWalk = true,
    Hold = {
        Melee = { Z = 0.1, X = 0.1, C = 0.1, V = 0.1, F = 0.1 },
        Sword = { Z = 0.1, X = 0.1, C = 0.1, V = 0.1, F = 0.1 },
        ["Blox Fruit"] = { Z = 0.1, X = 0.1, C = 0.1, V = 0.1, F = 0.1 },
        Gun = { Z = 0.1, X = 0.1, C = 0.1, V = 0.1, F = 0.1 }
    },
    FastAttack = false,
    FruitM1 = false,
    Dragonstorm = false,
    VoidFruitM1 = false,
    GravityF = true,
    AutoPortal = true,
    InfRange = false,
    InfRangeMode = "Both",
    AutoHaki = true,
    AutoKen = true,
    AutoV3 = true,
    AutoV4 = false,
    AutoSoru = false,
    AutoEnablePVP = true,
    AutoFlee = false,
    AutoFleeHP = 30,
    ESP = false,
    ESP_ShowName = true,
    ESP_ShowLevel = true,
    ESP_ShowHealth = true,
    ESP_ShowDistance = true,
    ESP_ShowPVP = true,
    ESP_FontSize = 14,
    LockTime = 90,
    HoldWeapon = "Melee",
    ServerRegion = "Singapore",
    HopPlayerRange = "1-12",
    HopBountyRange = T("> 3M"),
    AutoLoadConfig = true,
    AutoSaveConfig = true,
    WebhookEnabled = false,
    WebhookUrl = "",
    HideWebhookUsername = false,
    Language = LangVietnamese and "Tiếng Việt" or "English",
    UI_Scale = 100,
    SelectTeam = "Pirates",
    MaxStaySeconds = 360,
    ConfigVersion = 2
}

local INTERNAL_CONFIG_KEYS = {
    BountyBase = true,
    AutoBountyBountyBase = true,
    AutoBountyEarned = true,
    AutoBountyRunTime = true
}

local OBSOLETE_CONFIG_KEYS = {
    LockCounts = true,
    Blacklist = true,
    FastAttackMode = true,
    FastAttackMobs = true,
    FastAttackPlayers = true
}

local function IsSkippedConfigKey(key)
    return INTERNAL_CONFIG_KEYS[key] or OBSOLETE_CONFIG_KEYS[key]
end

local function ApplyConfigTable(data)
    if type(data) ~= "table" then return false end
    for key, value in pairs(data) do
        if key ~= "AutoSaveConfig" and key ~= "AutoLoadConfig" and key ~= "Hold" and key ~= "V4Only" and not IsSkippedConfigKey(key) then
            Settings[key] = value
        end
    end
    if type(data.V4Only) == "table" then
        for tip in pairs(Settings.V4Only) do
            if type(data.V4Only[tip]) == "boolean" then Settings.V4Only[tip] = data.V4Only[tip] end
        end
    end
    if type(data.Hold) == "table" then
        for weaponTip, holds in pairs(data.Hold) do
            if type(holds) == "table" and Settings.Hold[weaponTip] then
                for key, value in pairs(holds) do
                    if Settings.Hold[weaponTip][key] ~= nil and tonumber(value) then
                        Settings.Hold[weaponTip][key] = math.clamp(math.floor(tonumber(value) * 10 + 0.5) / 10, 0.1, 1)
                    end
                end
            end
        end
    end
    Settings.Language = LangMap.Normalize(Settings.Language) or (LangVietnamese and "Tiếng Việt" or "English")
    LangVietnamese = Settings.Language == "Tiếng Việt"
    GravityState.ConfigDirty = true
    return true
end

ApplyConfigTable(InjectedConfig)
GravityState.GravityFEnabled = Settings.GravityF ~= false
if GravityState.GravityFEnabled then Settings.HoldWeapon = "Blox Fruit" end

GravityState.RefreshTeamDelay = function()
    local ok, teamName = pcall(function() return LocalPlayer.Team and LocalPlayer.Team.Name end)
    if ok and teamName then
        -- Apply the short delay only after an actual team change, not at startup.
        GravityState.GravityFTeamReadyAt = tick() + math.random(300, 500) / 100
    else
        GravityState.GravityFTeamReadyAt = 0
    end
end
GravityState.GravityFTeamReadyAt = 0
pcall(function()
    GravityState.Track(LocalPlayer:GetPropertyChangedSignal("Team"):Connect(GravityState.RefreshTeamDelay))
end)

local TeamConfigReady = false

local function ApplyTeam(team)
    if not TeamConfigReady or not team or team == "" then return end
    local cur = LocalPlayer.Team
    if cur and cur.Name == team then return end
    pcall(function() CommF:InvokeServer("SetTeam", team) end)
    pcall(function() CommF:InvokeServer("SetTeam2", team) end)
end

do
    task.spawn(function()
        local configWait = tick() + 30
        while GravityState.ScriptAlive and not TeamConfigReady and tick() < configWait do
            task.wait(0.05)
        end
        if not GravityState.ScriptAlive then return end
        TeamConfigReady = true

        local deadline = tick() + 20
        local nextTry = 0
        while GravityState.ScriptAlive and tick() < deadline do
            local team = LocalPlayer.Team
            if team and team.Name == Settings.SelectTeam then break end
            if tick() >= nextTry then
                SafeCall(ApplyTeam, Settings.SelectTeam)
                nextTry = tick() + 1.5
            end
            task.wait(0.2)
        end
    end)
end

local CurrentTarget = nil
local CurrentTargetRoot = nil
local TargetDeathConnection = nil
local ChaseActive = false
local ChaseConnection = nil
local ActiveTween = nil
local ChaseSample = nil
local Random = Random.new()

local TargetLockStart = 0
local TargetInvalidSince = nil
local TempSkipUntil = {}
local OffsetAngle = Random:NextNumber(0, math.pi * 2)
local NextOffsetRefresh = 0
local FleeActive = false
local SoruLastTime = 0

local NextTargetSwitch = 0
local TargetLostTime = 0
local LastScanTime = 0

local Stay = {
    Combat = {},
    Enter = tick(),
    Armed = false,
    Limit = function(self)
        local v = tonumber(Settings.MaxStaySeconds) or 360
        if v < 60 then v = 60 end
        return v
    end,
    Elapsed = function(self)
        return tick() - self.Enter
    end,
    Reached = function(self)
        if not AutoBountyArmed then return false end
        return self:Elapsed() >= self:Limit()
    end
}

-- Skill VFX Killer + Camera Shake Blocker (No Map Touch: prevents StreamingEnabled lag on Portal/Gravity TP).
;(function()
    local CAP_VALUES = {
        ["30 FPS"] = 30,
        ["45 FPS"] = 45,
        ["60 FPS"] = 60,
        ["120 FPS"] = 120,
        ["240 FPS"] = 240,
        ["Unlimited"] = 999,
    }
    local SAFE_ORIGIN_FOLDERS = {
        SafeZones = true,
        VArenaDimension = true,
        Locations = true,
        PlayerSpawns = true,
        EnemySpawns = true,
        EnemyRegions = true,
    }
    local Boost = {
        Enabled = false,
        Level = 0,
        RunId = 0,
        Render3DDisabled = false,
        CapApplied = false,
        DecorationHidden = false,
        EffectHooked = false,
        ShakerHooked = false,
        BudgetSec = 0.0012,
        Saved = setmetatable({}, { __mode = "k" }),
        Lighting = game:GetService("Lighting"),
        FlagName = "RemoteEventSingleInvocationSizeLimit",
    }
    Stay.Performance = Boost

    function Boost:NormalizeCap(raw)
        local text = string.lower((tostring(raw or ""):gsub("^%s+", ""):gsub("%s+$", "")))
        if text == "" or text == "default" or text == "mặc định" then return "Default" end
        if text == "unlimited" or text == "0" or text == "999" or string.find(text, "unlimit", 1, true) then
            return "Unlimited"
        end
        local num = tonumber(text:match("^(%d+)"))
        if num == 30 then return "30 FPS" end
        if num == 45 then return "45 FPS" end
        if num == 60 then return "60 FPS" end
        if num == 120 then return "120 FPS" end
        if num == 240 then return "240 FPS" end
        return "Default"
    end

    function Boost:ApplyFPSCap(choice, allowRestoreDefault)
        local normalized = self:NormalizeCap(choice)
        local env = (getgenv and getgenv()) or _G
        local fn = setfpscap or (type(env) == "table" and env.setfpscap)
        if type(fn) ~= "function" then return false end
        local cap = CAP_VALUES[normalized]
        if cap then
            if GravityState.IsMobile and cap > 120 then cap = 120 end
            self.CapApplied = true
            return select(1, pcall(fn, cap))
        elseif self.CapApplied or allowRestoreDefault then
            self.CapApplied = false
            return select(1, pcall(fn, 60))
        end
        return false
    end

    function Boost:Set3DRenderDisabled(disabled)
        disabled = disabled == true
        local changed = (self.Render3DDisabled ~= disabled)
        self.Render3DDisabled = disabled
        -- Never touch RunService:Set3dRenderingEnabled on startup when disabled is already false,
        -- and avoid calling it on iOS Metal threads where internal RenderJob toggling can segfault.
        if changed and not GravityState.IsIOS then
            pcall(function()
                RunService:Set3dRenderingEnabled(not disabled)
            end)
        end
        local env = getgenv and getgenv()
        local ui = type(env) == "table" and env.SylPhinUI or nil
        if ui and type(ui.SetRenderSaver) == "function" then
            pcall(ui.SetRenderSaver, disabled)
        end
    end

    function Boost:Write(obj, property, value)
        pcall(function()
            local old = obj[property]
            if old == value then return end
            local saved = self.Saved[obj]
            if not saved then saved = {}; self.Saved[obj] = saved end
            if not saved[property] then saved[property] = { Original = old } end
            saved[property].Applied = value
            obj[property] = value
        end)
    end

    -- 1. Block camera shake at the source (CameraShaker + Humanoid.CameraOffset, 0% per-frame CPU)
    local camOffsetConn, camCharConn
    local function HookCameraShake()
        -- Avoid requiring/mutating game ModuleScripts on iOS/Mobile (Humanoid.CameraOffset reset below is 100% native-safe).
        if not GravityState.IsMobile and not Boost.ShakerHooked then
            Boost.ShakerHooked = true
            task.spawn(function()
                local ok, shaker = pcall(function()
                    local util = ReplicatedStorage:WaitForChild("Util", 10)
                    local mod = util and util:WaitForChild("CameraShaker", 10)
                    return mod and require(mod)
                end)
                if ok and type(shaker) == "table" then
                    local wrap = type(newcclosure) == "function" and newcclosure or function(fn) return fn end
                    for _, fnName in ipairs({ "Shake", "ShakeOnce", "ShakeSustain", "StartShake" }) do
                        local orig = shaker[fnName]
                        if type(orig) == "function" then
                            shaker[fnName] = wrap(function(selfObj, ...)
                                if Boost.Enabled then return end
                                return orig(selfObj, ...)
                            end)
                        end
                    end
                end
            end)
        end
        local function BindCameraOffset(char)
            if camOffsetConn then camOffsetConn:Disconnect(); camOffsetConn = nil end
            if not char or not GravityState.ScriptAlive then return end
            local hum = char:FindFirstChildOfClass("Humanoid") or char:WaitForChild("Humanoid", 5)
            if not hum or not GravityState.ScriptAlive then return end
            if Boost.Enabled and hum.CameraOffset ~= Vector3.zero then
                pcall(function() hum.CameraOffset = Vector3.zero end)
            end
            camOffsetConn = hum:GetPropertyChangedSignal("CameraOffset"):Connect(function()
                if Boost.Enabled and hum.CameraOffset ~= Vector3.zero then
                    pcall(function() hum.CameraOffset = Vector3.zero end)
                end
            end)
        end
        if not camCharConn then
            if LocalPlayer.Character then task.spawn(BindCameraOffset, LocalPlayer.Character) end
            camCharConn = GravityState.Track(LocalPlayer.CharacterAdded:Connect(BindCameraOffset))
        elseif LocalPlayer.Character then
            task.spawn(BindCameraOffset, LocalPlayer.Character)
        end
    end

    -- 2. Intercept Blox Fruits client Effect module before skill VFX parts/particles instantiate
    local NOOP = function() end
    local DUMMY_FX = {}
    setmetatable(DUMMY_FX, {
        __index = function() return NOOP end,
        __newindex = NOOP,
        __call = NOOP,
    })

    local function HookClientEffectModule()
        -- Skip requiring/mutating ReplicatedStorage.Effect on iOS/Mobile; live Workspace VFX neutralizer handles spawned FX safely.
        if GravityState.IsMobile or Boost.EffectHooked then return end
        Boost.EffectHooked = true
        task.spawn(function()
            local effMod = ReplicatedStorage:FindFirstChild("Effect") or ReplicatedStorage:WaitForChild("Effect", 10)
            if effMod and effMod:IsA("ModuleScript") then
                local ok, mod = pcall(require, effMod)
                if ok and type(mod) == "table" then
                    local wrap = type(newcclosure) == "function" and newcclosure or function(fn) return fn end
                    for _, fnName in ipairs({ "new", "Play", "Create", "Run", "Start" }) do
                        local orig = mod[fnName]
                        if type(orig) == "function" then
                            mod[fnName] = wrap(function(...)
                                if Boost.Enabled then return DUMMY_FX end
                                return orig(...)
                            end)
                        end
                    end
                end
            end
        end)
    end

    local ZERO_NUM_SEQ = NumberSequence.new(0)
    local FULL_TRANS_SEQ = NumberSequence.new(1)
    local ZERO_RANGE = NumberRange.new(0)
    local ZERO_VEC = Vector3.zero

    local VFX_CLASSES = {
        ParticleEmitter = true, Trail = true, Beam = true,
        Fire = true, Smoke = true, Sparkles = true, Explosion = true,
        PointLight = true, SpotLight = true, SurfaceLight = true, Highlight = true,
    }
    local PART_CLASSES = {
        Part = true, MeshPart = true, UnionOperation = true,
        WedgePart = true, CornerWedgePart = true, TrussPart = true,
        SpawnLocation = true, Seat = true, VehicleSeat = true,
        IntersectOperation = true, NegateOperation = true,
    }
    local FX_STRIP_CLASSES = {
        Decal = true, Texture = true, SurfaceAppearance = true,
    }
    local FX_GUI_CLASSES = {
        BillboardGui = true, SurfaceGui = true,
    }
    local CLOTHING_CLASSES = {
        Shirt = true, Pants = true, ShirtGraphic = true,
    }

    local TRACKED_CLASSES = { SpecialMesh = true, Sound = true }
    for k in pairs(VFX_CLASSES) do TRACKED_CLASSES[k] = true end
    for k in pairs(PART_CLASSES) do TRACKED_CLASSES[k] = true end
    for k in pairs(FX_STRIP_CLASSES) do TRACKED_CLASSES[k] = true end
    for k in pairs(FX_GUI_CLASSES) do TRACKED_CLASSES[k] = true end
    for k in pairs(CLOTHING_CLASSES) do TRACKED_CLASSES[k] = true end

    local PROTECTED_GUI_NAMES = {
        ESP_Billboard = true,
        AxiomTag = true,
    }

    local LOCKED_PARTS = setmetatable({}, { __mode = "k" })
    local LOCKED_POST = setmetatable({}, { __mode = "k" })
    local LOCKED_GUIS = setmetatable({}, { __mode = "k" })

    -- 3. Neutralize ParticleEmitter (including :Emit bursts), Beam, Trail, Light, Explosion, Highlight
    local function DisableVFXInner(obj)
        local cls = obj.ClassName
        if cls == "ParticleEmitter" then
            obj.Enabled = false
            obj.Rate = 0
            obj.Transparency = FULL_TRANS_SEQ
            obj.Size = ZERO_NUM_SEQ
            obj.Lifetime = ZERO_RANGE
            obj.LightEmission = 0
            obj:Clear()
        elseif cls == "Trail" then
            obj.Enabled = false
            obj.Transparency = FULL_TRANS_SEQ
            obj.Lifetime = 0
            obj.LightEmission = 0
        elseif cls == "Beam" then
            obj.Enabled = false
            obj.Transparency = FULL_TRANS_SEQ
            obj.Width0 = 0
            obj.Width1 = 0
            obj.LightEmission = 0
        elseif cls == "Explosion" then
            obj.Visible = false
            obj.BlastPressure = 0
        elseif cls == "Highlight" then
            if obj.Name ~= "ESP_Highlight" then
                obj.Enabled = false
            end
        elseif cls == "PointLight" or cls == "SpotLight" or cls == "SurfaceLight" then
            obj.Enabled = false
            obj.Brightness = 0
            obj.Range = 0
        else
            obj.Enabled = false
        end
    end

    local function DisableVFX(obj)
        if obj.ClassName == "Highlight" and obj.Name == "ESP_Highlight" then return end
        pcall(DisableVFXInner, obj)
    end

    local function HideSkillPart(obj)
        if obj.Name == "FXDodge" or obj.Name == "RJRBountyTweenPart" then return end
        if obj.CastShadow then obj.CastShadow = false end
        if obj.Reflectance ~= 0 then obj.Reflectance = 0 end
        if obj.Transparency < 1 then obj.Transparency = 1 end
        if not GravityState.IsMobile and not LOCKED_PARTS[obj] then
            LOCKED_PARTS[obj] = true
            obj:GetPropertyChangedSignal("Transparency"):Connect(function()
                if Boost.Enabled and obj.Parent and obj.Transparency < 1 then
                    obj.Transparency = 1
                end
            end)
        end
    end

    local function ZeroSpecialMesh(obj)
        obj.Scale = ZERO_VEC
    end

    -- 4. Hide floating DamageCounter & skill BillboardGui/SurfaceGui popups (even when pooled & re-enabled)
    local function DisableGuiFX(obj)
        if PROTECTED_GUI_NAMES[obj.Name] then return end
        if obj.Enabled then obj.Enabled = false end
        if not GravityState.IsMobile and not LOCKED_GUIS[obj] then
            LOCKED_GUIS[obj] = true
            obj:GetPropertyChangedSignal("Enabled"):Connect(function()
                if Boost.Enabled and obj.Parent and obj.Enabled then
                    obj.Enabled = false
                end
            end)
        end
    end

    local function DisablePostEffect(obj)
        -- Preserve Lighting.Blur so AutoKen's observation-haki fallback check stays accurate.
        if obj.ClassName == "BlurEffect" and obj.Name == "Blur" then return end
        Boost:Write(obj, "Enabled", false)
        if not LOCKED_POST[obj] then
            LOCKED_POST[obj] = true
            obj:GetPropertyChangedSignal("Enabled"):Connect(function()
                if Boost.Enabled and obj.Parent and obj.Enabled then
                    obj.Enabled = false
                end
            end)
        end
    end

    local function StripSkillVisual(obj)
        local cls = obj.ClassName
        if cls == "Decal" or cls == "Texture" then
            obj.Transparency = 1
        elseif cls == "SurfaceAppearance" then
            obj:Destroy()
        end
    end

    local function ApplyEntityObject(obj)
        local cls = obj.ClassName
        if PART_CLASSES[cls] then
            if obj.CastShadow then obj.CastShadow = false end
            if Boost.Level >= 2 then
                if obj:IsA("MeshPart") and obj.TextureID ~= "" then
                    Boost:Write(obj, "TextureID", "")
                end
                if obj:FindFirstAncestorOfClass("Accessory") then
                    Boost:Write(obj, "Transparency", 1)
                end
            end
        elseif Boost.Level >= 2 then
            if cls == "Sound" then
                Boost:Write(obj, "Volume", 0)
            elseif (cls == "Decal" or cls == "Texture") and obj:FindFirstAncestorOfClass("Accessory") then
                Boost:Write(obj, "Transparency", 1)
            elseif cls == "SpecialMesh" and obj:FindFirstAncestorOfClass("Accessory") then
                Boost:Write(obj, "TextureId", "")
            elseif cls == "Shirt" then
                Boost:Write(obj, "ShirtTemplate", "")
            elseif cls == "Pants" then
                Boost:Write(obj, "PantsTemplate", "")
            elseif cls == "ShirtGraphic" then
                Boost:Write(obj, "Graphic", "")
            end
        end
    end

    local Cache = {}
    local function RefreshCache()
        local origin = Workspace:FindFirstChild("_WorldOrigin")
        Cache.Map = Workspace:FindFirstChild("Map")
        Cache.Origin = origin
        Cache.Characters = Workspace:FindFirstChild("Characters")
        Cache.Enemies = Workspace:FindFirstChild("Enemies")
        Cache.NPCs = Workspace:FindFirstChild("NPCs")
        Cache.Boats = Workspace:FindFirstChild("Boats")
        Cache.Cam = Workspace.CurrentCamera
    end

    -- 5. Zone classifier: completely ignores Workspace.Map so StreamingEnabled never stutters on teleport
    local function ClassifyZone(obj)
        local map = Cache.Map
        local origin = Cache.Origin
        local chars = Cache.Characters
        local enemies = Cache.Enemies
        local npcs = Cache.NPCs
        local boats = Cache.Boats
        local cam = Cache.Cam or Workspace.CurrentCamera

        local top = obj
        local p = obj.Parent
        while p and p ~= Workspace do
            if p == map then return "map" end
            if p == origin then
                if SAFE_ORIGIN_FOLDERS[top.Name] then return "protected" end
                return "origin"
            end
            if p == chars or p == enemies or p == npcs or p == boats then return "entity" end
            if p == cam then return "cam" end
            top = p
            p = p.Parent
        end

        if top == map then return "map" end
        if top == origin then return "protected" end
        if top == chars or top == enemies or top == npcs or top == boats then return "entity" end
        if top == cam then return "cam" end
        if top.Name == "RJRBountyTweenPart" or top.Name == "ESP_Highlight"
            or top:IsA("Terrain") or top:IsA("Tool") then
            return "protected"
        end
        if top:IsA("Model") and (top:FindFirstChildOfClass("Humanoid")
            or top:FindFirstChildOfClass("VehicleSeat")
            or top:FindFirstChildOfClass("Seat")) then
            return "entity"
        end
        return "loose_fx"
    end

    local function SweepLighting(self)
        for _, obj in ipairs(self.Lighting:GetDescendants()) do
            if obj:IsA("Atmosphere") then
                self:Write(obj, "Density", 0)
                self:Write(obj, "Glare", 0)
                self:Write(obj, "Haze", 0)
            elseif obj:IsA("Clouds") then
                self:Write(obj, "Enabled", false)
            elseif obj:IsA("PostEffect") then
                pcall(DisablePostEffect, obj)
            end
        end
    end

    -- Chunked BFS traversal using GetChildren() instead of GetDescendants()
    -- Prevents huge 100k+ Instance table allocations that trigger iOS Jetsam OOM kills.
    local function WalkChildrenChunked(self, root, runId, budget, includeRoot, visitor)
        if not root or not root.Parent then return end
        local queue = { root }
        local head, tail = 1, 1
        local steps = 0
        local t0 = os.clock()
        while head <= tail do
            if not self.Enabled or self.RunId ~= runId or not GravityState.ScriptAlive then return end
            local current = queue[head]
            queue[head] = nil
            head += 1
            if current and current.Parent then
                if current ~= root or includeRoot then
                    visitor(current)
                end
                local ok, children = pcall(current.GetChildren, current)
                if ok and type(children) == "table" then
                    for i = 1, #children do
                        tail += 1
                        queue[tail] = children[i]
                    end
                end
            end
            steps += 1
            if steps % 64 == 0 and os.clock() - t0 >= budget then
                task.wait()
                t0 = os.clock()
            end
        end
    end

    local function SweepEffectTemplates(self, runId, budget)
        -- On iOS/Mobile, client Effect module hook + live Workspace.DescendantAdded already catch spawned FX;
        -- avoid walking thousands of unloaded ReplicatedStorage templates in memory.
        if GravityState.IsMobile then return end
        local root = ReplicatedStorage:FindFirstChild("Effect")
        if not root then return end
        WalkChildrenChunked(self, root, runId, budget, false, function(obj)
            local cls = obj.ClassName
            if VFX_CLASSES[cls] then
                DisableVFX(obj)
            elseif FX_GUI_CLASSES[cls] and not PROTECTED_GUI_NAMES[obj.Name] then
                pcall(DisableGuiFX, obj)
            end
        end)
    end

    local function ProcessFXObject(obj)
        local cls = obj.ClassName
        if VFX_CLASSES[cls] then
            DisableVFX(obj)
        elseif FX_GUI_CLASSES[cls] then
            pcall(DisableGuiFX, obj)
        elseif PART_CLASSES[cls] then
            pcall(HideSkillPart, obj)
        elseif cls == "SpecialMesh" then
            pcall(ZeroSpecialMesh, obj)
        elseif FX_STRIP_CLASSES[cls] then
            pcall(StripSkillVisual, obj)
        elseif cls == "Sound" and Boost.Level >= 2 then
            Boost:Write(obj, "Volume", 0)
        end
    end

    function Boost:RunInitialSweep(runId)
        task.spawn(function()
            RefreshCache()
            local budget = self.BudgetSec

            SweepLighting(self)
            HookCameraShake()
            HookClientEffectModule()
            SweepEffectTemplates(self, runId, budget)

            -- Scan _WorldOrigin (skipping SafeZones, VArenaDimension, Locations, Spawns; never touching Map)
            local origin = Cache.Origin
            if origin and origin.Parent then
                for _, child in ipairs(origin:GetChildren()) do
                    if not self.Enabled or self.RunId ~= runId or not GravityState.ScriptAlive then return end
                    if not SAFE_ORIGIN_FOLDERS[child.Name] then
                        WalkChildrenChunked(self, child, runId, budget, true, ProcessFXObject)
                    end
                end
            end

            -- Characters / Enemies / NPCs / Boats: kill VFX & shadows (plus accessories/sounds at Level 2)
            for _, folder in ipairs({ Cache.Characters, Cache.Enemies, Cache.NPCs, Cache.Boats }) do
                if folder and folder.Parent then
                    WalkChildrenChunked(self, folder, runId, budget, false, function(obj)
                        local cls = obj.ClassName
                        if VFX_CLASSES[cls] then
                            DisableVFX(obj)
                        else
                            pcall(ApplyEntityObject, obj)
                        end
                    end)
                end
            end

            -- Loose skill FX spawned directly under Workspace (ignoring Map & entities)
            local map = Cache.Map
            for _, top in ipairs(Workspace:GetChildren()) do
                if not self.Enabled or self.RunId ~= runId or not GravityState.ScriptAlive then return end
                if top ~= map and top ~= origin
                    and top ~= Cache.Characters and top ~= Cache.Enemies and top ~= Cache.NPCs and top ~= Cache.Boats
                    and top.Name ~= "RJRBountyTweenPart" and top.Name ~= "ESP_Highlight"
                    and not top:IsA("Terrain") and not top:IsA("Tool")
                    and not (top:IsA("Model") and (top:FindFirstChildOfClass("Humanoid")
                        or top:FindFirstChildOfClass("VehicleSeat")
                        or top:FindFirstChildOfClass("Seat"))) then
                    WalkChildrenChunked(self, top, runId, budget, true, ProcessFXObject)
                end
            end
        end)
    end

    function Boost:RestoreSaved()
        for obj, props in pairs(self.Saved) do
            if obj and props then
                for property, record in pairs(props) do
                    pcall(function()
                        if obj[property] == record.Applied then
                            obj[property] = record.Original
                        end
                    end)
                end
            end
            self.Saved[obj] = nil
        end
    end

    function Boost:SetMode(fpsBoost, ultraFixLag)
        local targetLevel = (ultraFixLag == true and 2) or (fpsBoost == true and 1) or 0
        if self.Level == targetLevel then return end
        local prevLevel = self.Level
        self.Level = targetLevel
        self.Enabled = targetLevel > 0
        self.RunId += 1

        if self.WorldAdded then self.WorldAdded:Disconnect(); self.WorldAdded = nil end
        if self.LightAdded then self.LightAdded:Disconnect(); self.LightAdded = nil end

        if prevLevel == 2 and targetLevel == 1 then
            self:RestoreSaved()
        end

        if targetLevel > 0 then
            -- Skip setfflag / sethiddenproperty on Mobile/iOS where ARM64 binary offset writes cause native crashes.
            if not GravityState.IsMobile and not self.FlagApplied and type(setfflag) == "function" then
                if type(getfflag) == "function" then
                    local ok, old = pcall(getfflag, self.FlagName)
                    if ok and old ~= nil then self.FlagOriginal = tostring(old) end
                end
                self.FlagApplied = pcall(setfflag, self.FlagName, "1500")
            end

            self:Write(self.Lighting, "GlobalShadows", false)
            self:Write(self.Lighting, "ShadowSoftness", 0)
            self:Write(self.Lighting, "FogEnd", 9e9)
            self:Write(self.Lighting, "EnvironmentDiffuseScale", 0)
            self:Write(self.Lighting, "EnvironmentSpecularScale", 0)

            local terrain = Workspace:FindFirstChildOfClass("Terrain")
            if terrain then
                self:Write(terrain, "WaterWaveSize", 0)
                self:Write(terrain, "WaterWaveSpeed", 0)
                self:Write(terrain, "WaterReflectance", 0)
                self:Write(terrain, "WaterTransparency", 1)
                if not GravityState.IsMobile and type(sethiddenproperty) == "function" then
                    pcall(sethiddenproperty, terrain, "Decoration", false)
                    self.DecorationHidden = true
                end
            end

            pcall(function()
                local rendering = settings().Rendering
                self:Write(rendering, "QualityLevel", Enum.QualityLevel.Level01)
                self:Write(rendering, "MeshPartDetailLevel",
                    targetLevel >= 2 and Enum.MeshPartDetailLevel.Level04 or Enum.MeshPartDetailLevel.Level01)
            end)

            RefreshCache()
            self:RunInitialSweep(self.RunId)

            self.WorldAdded = Workspace.DescendantAdded:Connect(function(obj)
                if not self.Enabled then return end
                local cls = obj.ClassName
                if not TRACKED_CLASSES[cls] then return end
                if obj.Name == "RJRBountyTweenPart" or obj.Name == "ESP_Highlight" then return end

                if not Cache.Map or not Cache.Map.Parent then RefreshCache() end
                if Cache.Map and obj:IsDescendantOf(Cache.Map) then return end

                if VFX_CLASSES[cls] then
                    DisableVFX(obj)
                    return
                end

                local zone = ClassifyZone(obj)
                if zone == "protected" or zone == "map" then return end

                if zone == "origin" or zone == "cam" or zone == "loose_fx" then
                    ProcessFXObject(obj)
                    return
                end

                if zone == "entity" then
                    pcall(ApplyEntityObject, obj)
                end
            end)

            self.LightAdded = self.Lighting.DescendantAdded:Connect(function(obj)
                if not self.Enabled then return end
                if obj:IsA("Atmosphere") then
                    self:Write(obj, "Density", 0)
                    self:Write(obj, "Glare", 0)
                    self:Write(obj, "Haze", 0)
                elseif obj:IsA("Clouds") then
                    self:Write(obj, "Enabled", false)
                elseif obj:IsA("PostEffect") then
                    pcall(DisablePostEffect, obj)
                end
            end)
        else
            self:RestoreSaved()
            local terrain = Workspace:FindFirstChildOfClass("Terrain")
            if not GravityState.IsMobile and terrain and self.DecorationHidden and type(sethiddenproperty) == "function" then
                pcall(sethiddenproperty, terrain, "Decoration", true)
                self.DecorationHidden = false
            end
            if not GravityState.IsMobile and self.FlagApplied then
                if self.FlagOriginal and type(setfflag) == "function" then
                    if pcall(setfflag, self.FlagName, self.FlagOriginal) then self.FlagApplied = false end
                else
                    warn("[FPS Boost] " .. T("Restoring visuals; the original flag is unavailable, rejoin to reset it"))
                end
            end
        end
    end

    function Boost:SetEnabled(value)
        self:SetMode(value == true, Settings.UltraFixLag == true)
    end

    function Boost:Shutdown()
        if camOffsetConn then camOffsetConn:Disconnect(); camOffsetConn = nil end
        if camCharConn then camCharConn:Disconnect(); camCharConn = nil end
        self:Set3DRenderDisabled(false)
        self:ApplyFPSCap("Default", true)
        self:SetMode(false, false)
    end
end)()

local WeaponLockUntil = 0
-- Hold Weapon waits 3 seconds after a team is assigned; use a short
-- server-entry fallback only while the player has not joined a team yet.
local HoldWeaponReadyAt = tick() + (LocalPlayer.Team and 3 or 5)
pcall(function()
    GravityState.Track(LocalPlayer:GetPropertyChangedSignal("Team"):Connect(function()
        HoldWeaponReadyAt = tick() + 3
    end))
end)
local SkillLoopThread = nil

local Aim = {
    Pos = nil,
    Part = nil,
    Position = nil,
    MouseHookInstalled = false,
    GameHookReady = false,
    MouseMod = nil,
    MouseStore = nil,
    MouseMT = nil,
    MouseGame = nil
}

-- Skip getconnections(LocalPlayer.Idled) on Mobile/iOS (C++ RBXScriptSignal reflection segfaults on iOS executors);
-- LocalPlayer.Idled:Connect with VirtualUser below already handles anti-AFK cleanly everywhere.
if not GravityState.IsMobile and type(getconnections) == "function" then
    pcall(function()
        for _, conn in pairs(getconnections(LocalPlayer.Idled)) do
            if type(conn) == "table" or type(conn) == "userdata" then
                if conn.Disable then conn:Disable() end
            end
        end
    end)
end
GravityState.Track(LocalPlayer.Idled:Connect(function()
    if not GravityState.ScriptAlive then return end
    pcall(function()
        VirtualUser:CaptureController()
        VirtualUser:ClickButton2(Vector2.new())
    end)
end))

local function GetHRP(plr)
    plr = plr or LocalPlayer
    local char = plr and plr.Character
    return char and char:FindFirstChild("HumanoidRootPart")
end

local function GetHumanoid(plr)
    plr = plr or LocalPlayer
    local char = plr and plr.Character
    return char and char:FindFirstChildOfClass("Humanoid")
end

-- Keep only the current engagement when crossing a safe-zone boundary.
function Stay:UpdateEngagement(plr)
    local char = plr and plr.Character
    local ownChar = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local ownHum = ownChar and ownChar:FindFirstChildOfClass("Humanoid")
    local root, ownRoot = GetHRP(plr), GetHRP(LocalPlayer)
    local fight = self.Combat
    if fight.Player ~= plr or fight.Character ~= char or fight.OwnCharacter ~= ownChar then
        fight = { Player = plr, Character = char, OwnCharacter = ownChar }
        self.Combat = fight
    end
    if not hum or not ownHum or hum.Health <= 0 or ownHum.Health <= 0 then
        fight.Engaged = false
        return
    end
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    local main = pg and pg:FindFirstChild("Main")
    local hud = main and main:FindFirstChild("BottomHUDList")
    local combatUI = hud and hud:FindFirstChild("InCombat")
    local inCombat = ownChar:GetAttribute("InCombat") == true or (combatUI and combatUI.Visible == true)
    if not inCombat then
        fight.Engaged = false
    elseif root and ownRoot and (root.Position - ownRoot.Position).Magnitude <= 150 then
        -- HUD alone may describe fighting somebody else: require target combat or observed damage.
        if char:GetAttribute("InCombat") == true
            or (fight.Health and hum.Health < fight.Health)
            or (fight.OwnHealth and ownHum.Health < fight.OwnHealth) then
            fight.Engaged = true
        end
    end
    fight.Health, fight.OwnHealth = hum.Health, ownHum.Health
end

local function EquipTool(tool)
    local hum = GetHumanoid(LocalPlayer)
    if not hum or hum.Sit or not tool then return false end
    local character = LocalPlayer.Character
    if not character then return false end
    if tool.Parent ~= character then
        pcall(function() hum:EquipTool(tool) end)
        local deadline = tick() + 0.4
        repeat
            task.wait(0.03)
            character = LocalPlayer.Character
            if not character then return false end
        until tool.Parent == character or tick() >= deadline
    end
    return tool.Parent == LocalPlayer.Character
        and LocalPlayer.Character:FindFirstChildOfClass("Tool") == tool
end

local function FindWeaponTool(weaponTip)
    local function scan(container)
        if not container then return nil end
        for _, item in ipairs(container:GetChildren()) do
            if item:IsA("Tool") and item.ToolTip == weaponTip then
                return item
            end
        end
        return nil
    end
    return scan(LocalPlayer.Character) or scan(LocalPlayer:FindFirstChild("Backpack"))
end

local function LockWeapon(owner, duration)
    local now = tick()
    WeaponLockUntil = math.max(WeaponLockUntil, now + duration)
end

local function IsWeaponLocked()
    return tick() < WeaponLockUntil
end

local SafeZonePositions = {
    World1 = {
        { pos = Vector3.new(-3000, 250, 2057), radius = 700 },
        { pos = Vector3.new(1101, 16, 1446), radius = 400 }
    },
    World2 = {
        { pos = Vector3.new(-12, 29, 2840), radius = 200 },
        { pos = Vector3.new(-376, 149, 307), radius = 150 },
        { pos = Vector3.new(-6437, 306, -4730), radius = 150 }
    },
    World3 = {
        { pos = Vector3.new(-338, 21, 5539), radius = 200 },
        { pos = Vector3.new(-12550, 337, -7506), radius = 400 },
        { pos = Vector3.new(-5046, 315, -2993), radius = 300 },
        { pos = Vector3.new(-16228, 9, 443), radius = 300 },
        { pos = Vector3.new(28695, 14959, -81), radius = 10000 },
        { pos = Vector3.new(9637, -1989, 9618), radius = 10000 }
    }
}

local function GetSafeZones()
    if game.PlaceId == 2753915549 or game.PlaceId == 85211729168715 then
        return SafeZonePositions.World1
    elseif game.PlaceId == 4442272183 or game.PlaceId == 79091703265657 then
        return SafeZonePositions.World2
    elseif game.PlaceId == 7449423635 or game.PlaceId == 100117331123089 then
        return SafeZonePositions.World3
    end
    return nil
end

local function IsInSafeZone(plr)
    if not plr or not plr.Character then return false end
    local char = plr.Character
    if char:FindFirstChild("TempSafeZone") then return true end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    if not hrp then return false end
    local origin = Workspace:FindFirstChild("_WorldOrigin")
    local liveZones = origin and origin:FindFirstChild("SafeZones")
    if liveZones then
        local pos = hrp.Position
        for _, zone in ipairs(liveZones:GetChildren()) do
            if zone:IsA("BasePart") then
                local mesh = zone:FindFirstChildOfClass("SpecialMesh")
                local radius = mesh and (mesh.Scale.X * 0.5) or (zone.Size.X * 0.5)
                if (zone.Position - pos).Magnitude <= radius then
                    return true
                end
            end
        end
    end
    local zones = GetSafeZones()
    if not zones then return false end
    local pos = hrp.Position
    for _, zone in ipairs(zones) do
        if (pos - zone.pos).Magnitude <= zone.radius then
            return true
        end
    end
    return false
end

local function IsPVPDisabled(plr)
    if not plr then return true end
    if plr:GetAttribute("PvpDisabled") == true then return true end
    return false
end

local function IsPVPEnabled(plr)
    if not plr then return false end
    return plr:GetAttribute("PvpDisabled") ~= true
end

local function GetLevel(plr)
    if not plr then return nil end
    local obj = (plr:FindFirstChild("Data") and plr.Data:FindFirstChild("Level"))
        or (plr:FindFirstChild("leaderstats") and plr.leaderstats:FindFirstChild("Level"))
    return obj and tonumber(obj.Value) or nil
end

-- Detect friendly PvP arena and active raid flags in an isolated register frame.
local IsInFriendlyPvp, IsPlayerInRaid
;(function()
    local FriendlyPvpCache = setmetatable({}, { __mode = "k" })
    local RaidStateCache = setmetatable({}, { __mode = "k" })
    local RAID_KEYWORD = "raid"

    IsInFriendlyPvp = function(plr)
        if not plr then return false end
        local now = os.clock()
        local cached = FriendlyPvpCache[plr]
        if cached and now - cached.t < 2.0 then
            return cached.v
        end
        local char = plr.Character
        local session = (char and char:FindFirstChild("PvpSessionComponent"))
            or plr:FindFirstChild("PvpSessionComponent")
        local pointer = session and session:FindFirstChild("pvpArenaPointer")
        local result = pointer ~= nil and pointer.Value ~= nil
        FriendlyPvpCache[plr] = { t = now, v = result }
        return result
    end

    local function RaidTruthy(value)
        local valueType = typeof(value)
        if valueType == "boolean" then return value end
        if valueType == "number" then return value == 1 end
        if valueType == "string" then
            local s = string.lower(value)
            return s ~= "" and s ~= "false" and s ~= "none" and s ~= "0"
        end
        return false
    end

    local function ScanRaidFlags(instance)
        if not instance then return nil end

        for name, value in pairs(instance:GetAttributes()) do
            if string.find(string.lower(tostring(name)), RAID_KEYWORD, 1, true)
                and RaidTruthy(value) then
                return tostring(name)
            end
        end

        for _, child in ipairs(instance:GetChildren()) do
            if child:IsA("ValueBase")
                and string.find(string.lower(child.Name), RAID_KEYWORD, 1, true)
                and RaidTruthy(child.Value) then
                return child.Name
            end
        end

        return nil
    end

    local function GetRaidState(plr)
        if not plr then return nil end
        local char = plr.Character
        local humanoid = char and char:FindFirstChildOfClass("Humanoid")
        local root = char and char:FindFirstChild("HumanoidRootPart")

        return ScanRaidFlags(plr)
            or ScanRaidFlags(char)
            or ScanRaidFlags(humanoid)
            or ScanRaidFlags(root)
    end

    IsPlayerInRaid = function(plr)
        if not plr then return false end
        local now = os.clock()
        local cached = RaidStateCache[plr]
        if cached and now - cached.t < 2.0 then
            return cached.v
        end
        local result = GetRaidState(plr) ~= nil
        RaidStateCache[plr] = { t = now, v = result }
        return result
    end
end)()

local function EvaluateTarget(plr)
    if not plr or plr == LocalPlayer then return false, "self" end
    local char = plr.Character
    if not char then return false, "no_character" end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hrp or not hum then return false, "missing_parts" end
    if hum.Health <= 0 then return false, "dead" end
    if hrp.Position.Y < -100 then return false, "too_low" end
    if IsPlayerInRaid(plr) then return false, "in_raid" end
    if IsInFriendlyPvp(plr) then return false, "friendly_pvp" end
    if IsInSafeZone(plr) and not (plr == CurrentTarget and Stay.Combat.Engaged
        and Stay.Combat.Player == plr and Stay.Combat.Character == char
        and Stay.Combat.OwnCharacter == LocalPlayer.Character) then return false, "safe_zone" end
    if IsPVPDisabled(plr) then return false, "pvp_disabled" end
    local myTeam = LocalPlayer.Team
    local tgTeam = plr.Team
    if myTeam and tgTeam and myTeam.Name == "Marines" and tgTeam.Name == "Marines" then
        return false, "same_team"
    end
    local myLv = GetLevel(LocalPlayer)
    local tgLv = GetLevel(plr)
    if myLv and tgLv and math.abs(myLv - tgLv) > 700 then return false, "level_gap" end
    local myHRP = GetHRP(LocalPlayer)
    if not myHRP then return false, "no_local_hrp" end
    -- Instant Teleport mode removes the target-distance cap entirely.
    -- Keep the normal 30,000-stud limit only when Instant Teleport is disabled.
    if not GravityState.GravityFEnabled and not Settings.InfRange
        and (hrp.Position - myHRP.Position).Magnitude > 30000 then
        return false, "too_far"
    end
    return true, nil
end

local TARGET_SKIP_TIME = 30

local LockGuard = {
    Counts = {},
    Blacklist = {}
}

do
    local MAX_LOCKS_PER_PLAYER = 3

    local function PlayerKey(plr)
        local id = plr and plr.UserId
        if id and id ~= 0 then return tostring(id) end
        return plr and plr.Name or "?"
    end

    function LockGuard.GetCount(plr)
        return tonumber(LockGuard.Counts[PlayerKey(plr)]) or 0
    end

    function LockGuard.IsBlacklisted(plr)
        return LockGuard.Blacklist[PlayerKey(plr)] ~= nil
    end

    function LockGuard.RegisterLock(plr)
        if not plr then return end
        local key = PlayerKey(plr)
        local n = LockGuard.GetCount(plr) + 1
        LockGuard.Counts[key] = n
        if n >= MAX_LOCKS_PER_PLAYER then
            LockGuard.Blacklist[key] = plr.Name
        end
    end

    function LockGuard.IsLockedOut(plr)
        if LockGuard.IsBlacklisted(plr) then return true end
        return LockGuard.GetCount(plr) >= MAX_LOCKS_PER_PLAYER
    end
end

local function GetNearestTarget()
    local myHRP = GetHRP(LocalPlayer)
    if not myHRP then return nil, math.huge end
    local best, bestDist = nil, math.huge
    local now = tick()
    for _, plr in ipairs(Players:GetPlayers()) do
        if TempSkipUntil[plr] and now >= TempSkipUntil[plr] then
            TempSkipUntil[plr] = nil
        end
        if not TempSkipUntil[plr] and not LockGuard.IsLockedOut(plr) then
            local ok = select(1, EvaluateTarget(plr))
            if ok then
                local hrp = plr.Character:FindFirstChild("HumanoidRootPart")
                local dist = (hrp.Position - myHRP.Position).Magnitude
                if dist < bestDist then
                    best = plr
                    bestDist = dist
                end
            end
        end
    end
    return best, bestDist
end

local function UpdateAimTarget()
    local root = CurrentTargetRoot
    if root and root.Parent then
        Aim.Part = root
        Aim.Pos = root.CFrame
        Aim.Position = root.Position
    elseif Aim.Part ~= nil or Aim.Position ~= nil then
        Aim.Part = nil
        Aim.Pos = nil
        Aim.Position = nil
    end
end

local function InstallMouseModuleHook()
    local mod = ReplicatedStorage:FindFirstChild("Mouse") or ReplicatedStorage:WaitForChild("Mouse", 5)
    if not mod then return false end
    local okRequire, mouseMod = pcall(require, mod)
    if not okRequire or type(mouseMod) ~= "table" then return false end
    Aim.MouseMod = mouseMod

    local getmt = (type(getrawmetatable) == "function" and getrawmetatable) or getmetatable
    local lock = (type(setreadonly) == "function" and setreadonly) or nil

    -- Always ensure raw Hit/Target slots stay nil so Luau routes every read/write through mt.__index/__newindex.
    if Aim.MouseHookInstalled and Aim.MouseStore and Aim.IndexFn then
        local mtNow = getmt(mouseMod)
        if type(mtNow) == "table" and mtNow.__index == Aim.IndexFn then
            if lock then pcall(lock, mouseMod, false) end
            local curHit = rawget(mouseMod, "Hit")
            if curHit ~= nil then
                Aim.MouseStore.Hit = curHit
                pcall(rawset, mouseMod, "Hit", nil)
            end
            local curTarget = rawget(mouseMod, "Target")
            if curTarget ~= nil then
                Aim.MouseStore.Target = curTarget
                pcall(rawset, mouseMod, "Target", nil)
            end
            return true
        end
    end

    local ok = pcall(function()
        local genv = (getgenv and getgenv()) or _G
        if lock then pcall(lock, mouseMod, false) end
        local store = Aim.MouseStore or { Hit = rawget(mouseMod, "Hit"), Target = rawget(mouseMod, "Target") }
        if rawget(mouseMod, "Hit") ~= nil then store.Hit = rawget(mouseMod, "Hit") end
        if rawget(mouseMod, "Target") ~= nil then store.Target = rawget(mouseMod, "Target") end

        local mt = getmt(mouseMod)
        local hadMt = type(mt) == "table"
        if hadMt then
            if lock then pcall(lock, mt, false) end
        else
            mt = {}
        end
        local prevIndex = (mt.__index ~= Aim.IndexFn) and mt.__index or Aim.PrevIndex
        local prevNewIndex = (mt.__newindex ~= Aim.NewIndexFn) and mt.__newindex or Aim.PrevNewIndex
        Aim.PrevIndex = prevIndex
        Aim.PrevNewIndex = prevNewIndex

        pcall(rawset, mouseMod, "Hit", nil)
        pcall(rawset, mouseMod, "Target", nil)

        local indexFn = function(self, key)
            local dhAim = type(genv) == "table" and genv.__DHZAim or nil
            local dhPos = type(dhAim) == "function" and dhAim() or nil
            if dhPos then
                if key == "Hit" then return CFrame.new(dhPos) end
            elseif Aim.Position then
                if key == "Hit" then return Aim.Pos or CFrame.new(Aim.Position) end
                if key == "Target" and Aim.Part then return Aim.Part end
            end
            local value = rawget(self, key)
            if value ~= nil then return value end
            if store[key] ~= nil then return store[key] end
            if type(prevIndex) == "function" then return prevIndex(self, key) end
            if prevIndex ~= nil then return prevIndex[key] end
            return nil
        end

        local newIndexFn = function(self, key, value)
            if key == "Hit" or key == "Target" then
                store[key] = value
            elseif type(prevNewIndex) == "function" then
                prevNewIndex(self, key, value)
            else
                rawset(self, key, value)
            end
        end

        mt.__index = indexFn
        mt.__newindex = newIndexFn
        if not hadMt then
            setmetatable(mouseMod, mt)
        elseif lock then
            pcall(lock, mt, true)
        end
        Aim.IndexFn = indexFn
        Aim.NewIndexFn = newIndexFn
        Aim.MouseStore = store
        Aim.MouseMT = mt
        Aim.MouseHookInstalled = true
    end)
    return ok and Aim.MouseHookInstalled == true
end

local function InstallGameMouseHook()
    if Aim.GameHookReady then return true end
    -- Never mutate DataModel's __index metatable on Mobile/iOS (causes ARM64 fastcall / EXC_BAD_ACCESS crashes).
    if GravityState.IsMobile then return false end
    if type(hookmetamethod) ~= "function" or type(checkcaller) ~= "function" then return false end
    local mouse = LocalPlayer:GetMouse()
    if not mouse then return false end
    local ok = pcall(function()
        local genv = (getgenv and getgenv()) or _G
        local wrap = type(newcclosure) == "function" and newcclosure or function(fn) return fn end
        local oldIndex
        oldIndex = hookmetamethod(game, "__index", wrap(function(self, key)
            if self == mouse and not checkcaller() then
                local dhAim = type(genv) == "table" and genv.__DHZAim or nil
                local dhPos = type(dhAim) == "function" and dhAim() or nil
                if dhPos then
                    if key == "Hit" then return CFrame.new(dhPos) end
                end
                local targetPos = Aim.Position
                if targetPos then
                    local cam = Workspace.CurrentCamera
                    local camPos = cam and cam.CFrame.Position or nil
                    if key == "Hit" then return Aim.Pos or CFrame.new(targetPos) end
                    if key == "Target" then return Aim.Part end
                    if camPos then
                        local dir = targetPos - camPos
                        if dir.Magnitude > 0.001 then
                            if key == "UnitRay" then return Ray.new(camPos, dir.Unit) end
                            if key == "Origin" then return CFrame.new(camPos) end
                            if key == "Direction" then return dir.Unit end
                        end
                    end
                end
            end
            return oldIndex(self, key)
        end))
        Aim.MouseGame = mouse
        Aim.GameHookReady = true
    end)
    return ok
end

local function InstallAimHooks()
    SafeCall(InstallGameMouseHook)
    if SafeCall(InstallMouseModuleHook) then return end
    task.spawn(function()
        local deadline = tick() + 10
        while GravityState.ScriptAlive and tick() < deadline do
            if InstallMouseModuleHook() then return end
            task.wait(0.5)
        end
    end)
end

GravityState.Track(RunService.Heartbeat:Connect(UpdateAimTarget))


local RJR = {
    SnapDist = 85,
    PredictLead = 0.162,
    SampleInterval = 0.08,
    MaxSampleJump = 300,
    TweenSpeed = Settings.CustomTweenSpeed or 200,
    OffsetRadius = 10,
    OffsetRefresh = 0.7,
    TweenRefreshDist = 4,
    Tween = game:GetService("TweenService")
}

GravityState.IsFleeOrEscape = function()
    return FleeActive or RJR.VEscapeActive == true or RJR.PortalTPActive == true
        or Settings.InfRange == true or not AutoBountyArmed
end

local function StopTween()
    if ActiveTween then
        ActiveTween:Cancel()
        ActiveTween = nil
    end
end

local NoclipStart, NoclipStop
;(function()
    local Noclip = {
        Conn = nil,
        DescConn = nil,
        Char = nil,
        Parts = nil,
        Saved = nil
    }

    local function NoclipStrip(part, saved)
        if part:IsA("BasePart") and part.CanCollide then
            saved[part] = true
            part.CanCollide = false
        end
    end

    local function NoclipRestore(saved)
        if not saved then return end
        for part in pairs(saved) do
            pcall(function()
                if part.Parent then
                    part.CanCollide = true
                end
            end)
        end
    end

    local function NoclipBind(char)
        NoclipRestore(Noclip.Saved)
        Noclip.Saved = {}
        Noclip.Char = char
        Noclip.Parts = {}
        if Noclip.DescConn then
            Noclip.DescConn:Disconnect()
            Noclip.DescConn = nil
        end
        for _, d in ipairs(char:GetDescendants()) do
            if d:IsA("BasePart") then
                Noclip.Parts[#Noclip.Parts + 1] = d
                NoclipStrip(d, Noclip.Saved)
            end
        end
        Noclip.DescConn = char.DescendantAdded:Connect(function(d)
            if d:IsA("BasePart") then
                Noclip.Parts[#Noclip.Parts + 1] = d
                NoclipStrip(d, Noclip.Saved)
            end
        end)
    end

    NoclipStart = function()
        if Noclip.Conn then return end
        Noclip.Saved = {}
        local char = LocalPlayer.Character
        if char then NoclipBind(char) end
        Noclip.Conn = RunService.Stepped:Connect(function()
            local current = LocalPlayer.Character
            if not current then return end
            if current ~= Noclip.Char then
                NoclipBind(current)
                return
            end
            local parts = Noclip.Parts
            if not parts then return end
            for i = #parts, 1, -1 do
                local part = parts[i]
                if not part.Parent then
                    table.remove(parts, i)
                elseif part.CanCollide then
                    part.CanCollide = false
                end
            end
        end)
    end

    NoclipStop = function()
        if Noclip.Conn then
            Noclip.Conn:Disconnect()
            Noclip.Conn = nil
        end
        if Noclip.DescConn then
            Noclip.DescConn:Disconnect()
            Noclip.DescConn = nil
        end
        NoclipRestore(Noclip.Saved)
        Noclip.Char = nil
        Noclip.Parts = nil
        Noclip.Saved = nil
    end
end)()

local function SetCollide()
    local char = LocalPlayer.Character
    if not char then return end
    for _, part in ipairs(char:GetDescendants()) do
        if part:IsA("BasePart") then
            if part.Name == "HumanoidRootPart"
                or part.Name:find("LowerTorso")
                or part.Name:find("UpperTorso") then
                part.CanCollide = true
            end
        end
    end
end

local TweenTargetPos = nil

function RJR:IsV4()
    local char = LocalPlayer.Character
    local transformed = char and char:FindFirstChild("RaceTransformed")
    return transformed ~= nil and transformed.Value == true
end
function RJR:Speed()
    if Settings.BypassTweenSpeed then return 360 end
    return math.clamp(tonumber(Settings.CustomTweenSpeed) or self.TweenSpeed, 50, 220)
end
function RJR:SnapRange()
    return self:IsV4() and 100 or self.SnapDist
end
function RJR:ApplyWaterWalk(on)
    local map = Workspace:FindFirstChild("Map")
    local plane = map and map:FindFirstChild("WaterBase-Plane")
    if not plane or not plane:IsA("BasePart") then plane = nil end
    if self.WalkPlane and (self.WalkPlane ~= plane or not on) then
        pcall(function()
            if self.WalkPlane.Size == self.WalkApplied then self.WalkPlane.Size = self.WalkOriginal end
        end)
        self.WalkPlane, self.WalkOriginal, self.WalkApplied = nil, nil, nil
        self.WaterCheckedAt, self.WaterSample = nil, nil
    end
    if on and plane then
        if self.WalkPlane ~= plane then
            self.WalkPlane, self.WalkOriginal = plane, plane.Size
            self.WalkApplied = Vector3.new(plane.Size.X, plane.Size.Y + 32, plane.Size.Z)
            self.WaterCheckedAt, self.WaterSample = nil, nil
        end
        if plane.Size ~= self.WalkApplied then plane.Size = self.WalkApplied end
    end
end

task.spawn(function()
    while GravityState.ScriptAlive do
        SafeCall(RJR.ApplyWaterWalk, RJR, Settings.WaterWalk)
        task.wait(0.2)
    end
end)

-- Use the map's actual water plane; keep underground/interior locations on their own level.
function RJR:WaterSurface()
    if self.WaterCheckedAt and tick() - self.WaterCheckedAt < 1 then return self.WaterY, self.WaterPlane end
    self.WaterCheckedAt = tick()
    local map = Workspace:FindFirstChild("Map")
    local plane = map and map:FindFirstChild("WaterBase-Plane")
    self.WaterPlane = plane and plane:IsA("BasePart") and plane or nil
    self.WaterY = self.WaterPlane and self.WaterPlane.Position.Y + self.WaterPlane.Size.Y * 0.5 or nil
    return self.WaterY, self.WaterPlane
end
function RJR:WaterFloor(pos)
    local surface, plane = self:WaterSurface()
    if surface and pos.Y < surface - 80 then return nil end
    if self.WaterSample and tick() - self.WaterSample.At < 0.15
        and (Vector3.new(pos.X, 0, pos.Z) - self.WaterSample.Pos).Magnitude < 12 then
        return self.WaterSample.Floor
    end
    if not self.WaterParams then
        self.WaterParams = RaycastParams.new()
        self.WaterParams.FilterType = Enum.RaycastFilterType.Exclude
        self.WaterParams.IgnoreWater = false
    end
    local excluded = {}
    for _, obj in pairs({ LocalPlayer.Character, Workspace:FindFirstChild("Characters"),
        Workspace.CurrentCamera, Workspace:FindFirstChild("_WorldOrigin") }) do
        excluded[#excluded + 1] = obj
    end
    self.WaterParams.FilterDescendantsInstances = excluded
    local top = math.max(pos.Y, surface or pos.Y) + 32
    local hit = Workspace:Raycast(Vector3.new(pos.X, top, pos.Z), Vector3.new(0, -160, 0), self.WaterParams)
    local floor
    if hit and (hit.Material == Enum.Material.Water or hit.Instance == plane) then floor = hit.Position.Y + 12 end
    self.WaterSample = { At = tick(), Pos = Vector3.new(pos.X, 0, pos.Z), Floor = floor }
    return floor
end
function RJR:SafeGoal(cf, cruise)
    if not Settings.WaterWalk then return cf end
    local surface = self:WaterSurface()
    local floor
    if cruise and surface and cf.Position.Y >= surface - 80 then floor = surface + 12
    elseif not surface or cf.Position.Y < surface + 12 then floor = self:WaterFloor(cf.Position) end
    if floor and cf.Position.Y < floor then return cf + Vector3.new(0, floor - cf.Position.Y, 0) end
    return cf
end

local function MoveTo(cf, speed)
    local hrp = GetHRP(LocalPlayer)
    local hum = GetHumanoid(LocalPlayer)
    if not hrp or not hum then return end
    speed = math.max(tonumber(speed) or RJR:Speed(), 1)
    cf = RJR:SafeGoal(cf, (cf.Position - hrp.Position).Magnitude > RJR:SnapRange())
    if ActiveTween and ActiveTween.PlaybackState == Enum.PlaybackState.Playing
        and RJR.ActiveTweenSpeed == speed
        and TweenTargetPos and (cf.Position - TweenTargetPos).Magnitude <= RJR.TweenRefreshDist then
        return
    end
    hrp.AssemblyLinearVelocity = Vector3.zero
    hrp.AssemblyAngularVelocity = Vector3.zero
    pcall(function() hum:ChangeState(Enum.HumanoidStateType.Physics) end)
    local distance = (cf.Position - hrp.Position).Magnitude
    StopTween()
    local tween = RJR.Tween:Create(hrp, TweenInfo.new(distance / speed, Enum.EasingStyle.Linear), { CFrame = cf })
    ActiveTween = tween
    TweenTargetPos = cf.Position
    RJR.ActiveTweenSpeed = speed
    NoclipStart()
    tween:Play()
end

local function RandomOffset()
    local now = tick()
    if now >= NextOffsetRefresh then
        OffsetAngle = Random:NextNumber(0, math.pi * 2)
        NextOffsetRefresh = now + RJR.OffsetRefresh
    end
    return Vector3.new(math.cos(OffsetAngle) * RJR.OffsetRadius, 0, math.sin(OffsetAngle) * RJR.OffsetRadius)
end

local HopActive
local ClearFlightComponents

-- [CHANGED]
local function ChaseStep()
    local myHRP = GetHRP(LocalPlayer)
    local myHum = GetHumanoid(LocalPlayer)
    if not myHRP or not myHum or myHum.Health <= 0 then
        StopTween()
        NoclipStop()
        return
    end
    local targetRoot = CurrentTarget and CurrentTarget.Character
        and CurrentTarget.Character:FindFirstChild("HumanoidRootPart")
    if not targetRoot then targetRoot = CurrentTargetRoot end
    if not targetRoot or not targetRoot.Parent then
        StopTween()
        NoclipStop()
        ChaseSample = nil
        return
    end
    CurrentTargetRoot = targetRoot
    Aim.Part = targetRoot
    Aim.Pos = targetRoot.CFrame
    if FleeActive or RJR.VEscapeActive or RJR.PortalTPActive or HopActive() then
        StopTween()
        NoclipStop()
        return
    end

    if GravityState.LastInstantTPAt > 0 and tick() - GravityState.LastInstantTPAt < 0.5 then
        pcall(function()
            myHRP.AssemblyLinearVelocity = Vector3.zero
            myHRP.AssemblyAngularVelocity = Vector3.zero
        end)
        ChaseSample = nil
        return
    end

    local dist = (myHRP.Position - targetRoot.Position).Magnitude
    if dist > GravityState.TP_DISTANCE and GravityState.GravityFEnabled then
        -- Start preparing/teleporting immediately after target acquisition. This
        -- worker waits for the fresh-join tool/remote/cooldown without freezing chase.
        pcall(GravityState.GTP.teleportTo, targetRoot)
    end

    local targetPos = targetRoot.Position
    local vel = Vector3.zero
    local now = tick()
    if ChaseSample then
        local dt = now - ChaseSample.t
        if dt > 0 and dt < 1 and (targetPos - ChaseSample.pos).Magnitude <= RJR.MaxSampleJump then
            vel = (targetPos - ChaseSample.pos) / dt
        end
    end
    if not ChaseSample or now - ChaseSample.t >= RJR.SampleInterval then
        ChaseSample = { pos = targetPos, t = now }
    end
    MoveTo(targetRoot.CFrame + vel * RJR.PredictLead + RandomOffset(), RJR:Speed())
end

local function StartChase()
    if ChaseActive then return end
    ChaseActive = true
    ChaseConnection = RunService.Stepped:Connect(function()
        if not AutoBountyArmed or not ChaseActive or ManualHopRequested or Settings.InfRange then return end
        SafeCall(ChaseStep)
    end)
end

local function StopChase()
    ChaseActive = false
    if ChaseConnection then
        ChaseConnection:Disconnect()
        ChaseConnection = nil
    end
    StopTween()
    NoclipStop()
    SetCollide()
    ChaseSample = nil
end

local function ResetTarget()
    if TargetDeathConnection then
        TargetDeathConnection:Disconnect()
        TargetDeathConnection = nil
    end
    Stay.Combat = {}
    CurrentTarget = nil
    CurrentTargetRoot = nil
    UpdateAimTarget()
    ChaseSample = nil
    StopTween()
    TargetLostTime = tick()
end
local function SetTarget(plr)
    if not plr or LockGuard.IsBlacklisted(plr) then return false end
    LockGuard.RegisterLock(plr)
    if plr ~= CurrentTarget then
        GravityState.LastFSequenceTarget = nil
        GravityState.FailedTargetRoot = nil
        GravityState.FailedTeleportCount = 0
    end
    CurrentTarget = plr
    Stay.Combat = {}
    Stay:UpdateEngagement(plr)
    CurrentTargetRoot = plr and plr.Character
        and plr.Character:FindFirstChild("HumanoidRootPart") or nil
    if TargetDeathConnection then
        TargetDeathConnection:Disconnect()
        TargetDeathConnection = nil
    end
    local targetHumanoid = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
    if targetHumanoid then
        TargetDeathConnection = targetHumanoid.Died:Connect(function()
            -- Give the kill/death state half a second to settle, then acquire
            -- the next eligible player and use Gravity F immediately.
            task.delay(0.5, function()
                if not AutoBountyArmed or not GravityState.GravityFEnabled
                    or (CurrentTarget ~= nil and CurrentTarget ~= plr) then return end
                ResetTarget()
                local nextPlayer = GetNearestTarget()
                if nextPlayer and SetTarget(nextPlayer) then
                    local nextRoot = nextPlayer.Character and nextPlayer.Character:FindFirstChild("HumanoidRootPart")
                    if nextRoot then
                        GravityState.NextTeleportAttemptAt = 0
                        pcall(GravityState.GTP.teleportTo, nextRoot)
                    end
                end
            end)
        end)
    end
    ChaseSample = nil
    TargetInvalidSince = nil
    TargetLockStart = tick()
    StopTween()
    return true
end

local Flight = {
    Speed = 350,
    Attachment = nil,
    Velocity = nil,
    Force = nil,
    DescentTime = 0,
    DescentLastY = nil,
    DescentLastClock = nil,
    DescentHRP = nil
}
local DESCENT_ACCEL_TIME = 1.2

local function SetCharNoclip(char, enabled)
    if not char then return end
    for _, part in ipairs(char:GetDescendants()) do
        if part:IsA("BasePart") then
            part.CanCollide = not enabled
        end
    end
end

function ClearFlightComponents()
    for _, key in ipairs({ "Velocity", "Force", "Attachment" }) do
        local obj = Flight[key]
        if obj then
            pcall(function() obj:Destroy() end)
            Flight[key] = nil
        end
    end
    Flight.DescentTime = 0
    Flight.DescentLastY = nil
    Flight.DescentLastClock = nil
    Flight.DescentHRP = nil
end

local function SetupFlightComponents(hrp)
    if Flight.Velocity and Flight.Velocity.Parent == hrp
        and Flight.Attachment and Flight.Attachment.Parent == hrp then
        return
    end

    ClearFlightComponents()

    local att = Instance.new("Attachment")
    att.Name = "AutoBounty_FlightAttachment"
    att.Parent = hrp
    Flight.Attachment = att

    local lv = Instance.new("LinearVelocity")
    lv.Name = "AutoBounty_FlightVelocity"
    lv.MaxForce = math.huge
    lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
    lv.VectorVelocity = Vector3.zero
    lv.Attachment0 = att
    lv.Parent = hrp
    Flight.Velocity = lv

    local totalMass = 0
    local char = hrp.Parent
    if char then
        for _, part in ipairs(char:GetDescendants()) do
            if part:IsA("BasePart") and not part.Massless then
                totalMass = totalMass + part:GetMass()
            end
        end
    end

    local vf = Instance.new("VectorForce")
    vf.Name = "AutoBounty_AntiGravity"
    vf.ApplyAtCenterOfMass = true
    vf.Attachment0 = att
    vf.Force = Vector3.new(0, totalMass * Workspace.Gravity, 0)
    vf.Parent = hrp
    Flight.Force = vf
end

local function ResetDescentState()
    Flight.DescentTime = 0
    Flight.DescentLastY = nil
    Flight.DescentLastClock = nil
end

local function UpdateDescentState(hrp, descending)
    local now = os.clock()

    if not hrp then
        ResetDescentState()
        return 1
    end

    if Flight.DescentHRP ~= hrp then
        Flight.DescentHRP = hrp
        ResetDescentState()
        return 1
    end

    local lastY = Flight.DescentLastY
    local lastClock = Flight.DescentLastClock
    Flight.DescentLastY = hrp.Position.Y
    Flight.DescentLastClock = now

    if not lastY or not lastClock then return 1 end

    local dt = now - lastClock
    if dt <= 0 then return 1 end

    local dropRate = (lastY - hrp.Position.Y) / dt
    if descending and dropRate >= 5 then
        Flight.DescentTime = math.min(Flight.DescentTime + dt, DESCENT_ACCEL_TIME)
    else
        Flight.DescentTime = 0
    end

    local progress = Flight.DescentTime / DESCENT_ACCEL_TIME
    return 1 + (2.0 - 1) * (progress * progress)
end

local function FlyMoveTo(pos)
    if not pos then return end
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then return end

    SetupFlightComponents(hrp)

    local dir = pos - hrp.Position
    if dir.Magnitude > 0.1 then
        local mult = UpdateDescentState(hrp, dir.Y < 0)
        if Flight.Velocity then
            Flight.Velocity.VectorVelocity = dir.Unit * Flight.Speed * mult
        end
    else
        if Flight.Velocity then
            Flight.Velocity.VectorVelocity = Vector3.zero
        end
        ResetDescentState()
    end
end

local function FlyStop()
    ResetDescentState()
    if Flight.Velocity then
        Flight.Velocity.VectorVelocity = Vector3.zero
    end
end

local function FleeUpLogic()
    pcall(function()
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        if not hum or not hrp or hum.Health <= 0 then return end

        if hum.PlatformStand then hum.PlatformStand = false end
        if hum.Sit then hum.Sit = false end
        for _, child in ipairs(hrp:GetChildren()) do
            if (child:IsA("BodyVelocity") or child:IsA("BodyPosition") or child:IsA("BodyGyro"))
                and not child.Name:find("AutoBounty", 1, true) then
                child:Destroy()
            end
        end

        SetCharNoclip(char, true)
        FlyMoveTo(hrp.Position + Vector3.new(0, 100, 0))
    end)
end

local function IsMarineTeam()
    local ok, teamName = pcall(function()
        return LocalPlayer.Team and LocalPlayer.Team.Name
    end)
    if ok and teamName == "Marines" then return true end

    local okData, dataTeam = pcall(function()
        local data = LocalPlayer:FindFirstChild("Data")
        local teamVal = data and data:FindFirstChild("Team")
        return teamVal and teamVal.Value
    end)
    return okData and dataTeam == "Marines"
end

local function IsMarineBountyRiskUI()
    local mainUI = LocalPlayer:FindFirstChild("PlayerGui") and LocalPlayer.PlayerGui:FindFirstChild("Main")
    local bottomHUD = mainUI and mainUI:FindFirstChild("BottomHUDList")
    if not bottomHUD then return false end

    local function IsActive(obj)
        if not obj then return false end
        return (not obj:IsA("GuiObject")) or obj.Visible
    end

    if IsActive(bottomHUD:FindFirstChild("CampBounty")) then return true end
    if IsActive(bottomHUD:FindFirstChild("initHonor")) then return true end

    local inCombatUI = bottomHUD:FindFirstChild("InCombat")
    local nestedHonor = inCombatUI and inCombatUI:FindFirstChild("initHonor")
    if IsActive(nestedHonor) then return true end

    return false
end

GetCombatStatus = function()
    local mainUI = LocalPlayer:FindFirstChild("PlayerGui") and LocalPlayer.PlayerGui:FindFirstChild("Main")
    local bottomHUD = mainUI and mainUI:FindFirstChild("BottomHUDList")
    local inCombatUI = bottomHUD and bottomHUD:FindFirstChild("InCombat")

    if inCombatUI and inCombatUI.Visible then
        local rawText = ""
        if inCombatUI:IsA("TextLabel") then
            rawText = inCombatUI.Text
        else
            local childText = inCombatUI:FindFirstChildWhichIsA("TextLabel", true)
            if childText then rawText = childText.Text end
        end

        local lowerText = string.lower(rawText)
        local isBountyRisk = string.find(lowerText, "bounty at risk")
            or string.find(lowerText, "bounty")
            or string.find(lowerText, "Bounty")
        local isHonorRisk = string.find(lowerText, "honor at risk")
            or string.find(lowerText, "honor")
            or string.find(lowerText, "Honor")
            or string.find(lowerText, "Rank")
            or string.find(lowerText, "Rank")

        if IsMarineTeam() and (isHonorRisk or IsMarineBountyRiskUI()) then
            return "BountyAtRisk"
        end
        if isBountyRisk or isHonorRisk then
            return "BountyAtRisk"
        end
        return "InCombatNoRisk"
    end

    if IsMarineTeam() and IsMarineBountyRiskUI() then
        return "BountyAtRisk"
    end

    -- Also check the character attribute in case the HUD has not appeared yet
    -- or its InCombat element is temporarily hidden.
    local ownCharacter = LocalPlayer.Character
    if ownCharacter and ownCharacter:GetAttribute("InCombat") == true then
        return "InCombatNoRisk"
    end
    return "NotInCombat"
end

local CombatCache, CombatCacheTime = "NotInCombat", 0
local function IsBountyAtRisk()
    local now = os.clock()
    if now - CombatCacheTime >= 0.5 then
        CombatCacheTime = now
        CombatCache = GetCombatStatus()
    end
    return CombatCache == "BountyAtRisk"
end

local HopMinPlayers, HopMaxPlayers = 1, 12
local function ApplyPlayerRange(label)
    local a, b = tostring(label):match("(%d+)%-(%d+)")
    HopMinPlayers = tonumber(a) or 1
    HopMaxPlayers = tonumber(b) or 12
end
ApplyPlayerRange(Settings.HopPlayerRange)

local HopMinBounty, HopMaxBounty = 0, 999999999
local function ApplyBountyRange(label)
    local numText = tostring(label):match("([%d%.]+%s*[Mm]?)")
    if numText then
        local num, unit = numText:match("([%d%.]+)%s*([Mm]?)")
        local value = tonumber(num) or 0
        if unit and unit:lower() == "m" then value = value * 1000000 end
        HopMinBounty = value + 1
        HopMaxBounty = 999999999
    else
        HopMinBounty = 0
        HopMaxBounty = 999999999
    end
end
ApplyBountyRange(Settings.HopBountyRange)

local HUD = {}

local function SetupHUD()
-- Single place for the re-execute link used after every server hop (see HUD.QueueReExecute).
local env = (getgenv and getgenv()) or _G
local RE_EXECUTE_URL = (type(env) == "table" and type(env.SYLPHIN_SCRIPT_URL) == "string" and env.SYLPHIN_SCRIPT_URL ~= "" and env.SYLPHIN_SCRIPT_URL) or "https://raw.githubusercontent.com/ThienbaoSylphin/SylPhin/refs/heads/main/Auto_Bounty_SylPhin_Optimized%20(1).lua"
HUD.ReExecuteUrl = RE_EXECUTE_URL
local SCRIPT_START_TICK = tick()
local TOTAL_FOLDER = GravityState.IsMobile and "AutoBountyMain" or "workspace/AutoBountyMain"
local ALT_TOTAL_FOLDER = GravityState.IsMobile and "workspace/AutoBountyMain" or "AutoBountyMain"
local uidStr = tostring((LocalPlayer and LocalPlayer.UserId) or 0)
local TOTAL_EARNED_FILE = TOTAL_FOLDER .. "/earned_total_" .. uidStr .. ".txt"
local TOTAL_RUNTIME_FILE = TOTAL_FOLDER .. "/earned_runtime_" .. uidStr .. ".txt"
local TOTAL_RUNTIME_BASE_FILE = TOTAL_FOLDER .. "/earned_runtime_base_" .. uidStr .. ".txt"
local TOTAL_KILL_COUNT_FILE = TOTAL_FOLDER .. "/earned_kills_" .. uidStr .. ".txt"
local TOTAL_KILL_HISTORY_FILE = TOTAL_FOLDER .. "/earned_history_" .. uidStr .. ".txt"
local function EnsureTotalFolder()
    if not GravityState.IsMobile then
        GravityState.SafeMakeFolder("workspace")
    end
    if not GravityState.SafeMakeFolder(TOTAL_FOLDER) and TOTAL_FOLDER ~= "AutoBountyMain" then
        TOTAL_FOLDER = "AutoBountyMain"
        GravityState.SafeMakeFolder(TOTAL_FOLDER)
        TOTAL_EARNED_FILE = TOTAL_FOLDER .. "/earned_total_" .. uidStr .. ".txt"
        TOTAL_RUNTIME_FILE = TOTAL_FOLDER .. "/earned_runtime_" .. uidStr .. ".txt"
        TOTAL_RUNTIME_BASE_FILE = TOTAL_FOLDER .. "/earned_runtime_base_" .. uidStr .. ".txt"
        TOTAL_KILL_COUNT_FILE = TOTAL_FOLDER .. "/earned_kills_" .. uidStr .. ".txt"
        TOTAL_KILL_HISTORY_FILE = TOTAL_FOLDER .. "/earned_history_" .. uidStr .. ".txt"
    end
end
local function ReadSavedString(fileName)
    local primary = TOTAL_FOLDER .. "/" .. fileName
    local raw = GravityState.SafeReadFile(primary)
    if raw and raw ~= "" then return raw end
    local secondary = ALT_TOTAL_FOLDER .. "/" .. fileName
    return GravityState.SafeReadFile(secondary)
end
local function ReadSavedNumber(fileName)
    local raw = ReadSavedString(fileName)
    return raw and tonumber(raw) or nil
end
local function MaxNumber(...)
    local best = 0
    for index = 1, select("#", ...) do
        local value = select(index, ...)
        best = math.max(best, tonumber(value) or 0)
    end
    return best
end
EnsureTotalFolder()
local TotalEarned = MaxNumber(env and env.AutoBountyTotalEarned, ReadSavedNumber("earned_total_" .. uidStr .. ".txt"))
local RunTimeCarry = MaxNumber(env and env.AutoBountyRunTime, env and env.AutoBountyTotalRuntime, ReadSavedNumber("earned_runtime_" .. uidStr .. ".txt"))
local TotalRuntimeBase = math.clamp(MaxNumber(env and env.AutoBountyTotalRuntimeBase, ReadSavedNumber("earned_runtime_base_" .. uidStr .. ".txt")), 0, RunTimeCarry)
local TotalKills = MaxNumber(env and env.AutoBountyTotalKills, ReadSavedNumber("earned_kills_" .. uidStr .. ".txt"))
local RecentKills = {}
local function ReadRecentKills()
    local source = type(env) == "table" and env.AutoBountyRecentKills
    if type(source) == "table" then
        for _, item in ipairs(source) do
            if type(item) == "table" and type(item.Name) == "string" then
                RecentKills[#RecentKills + 1] = {Name = item.Name, Reward = tonumber(item.Reward) or 0, Kind = item.Kind == "Honor" and "Honor" or "Bounty"}
                if #RecentKills >= 5 then break end
            end
        end
    else
        local historyRaw = ReadSavedString("earned_history_" .. uidStr .. ".txt")
        if type(historyRaw) == "string" and historyRaw ~= "" then
            for line in historyRaw:gmatch("[^\r\n]+") do
                local name, reward, kind = line:match("^([^\t]+)\t(%d+)\t([%a]+)$")
                if name then
                    RecentKills[#RecentKills + 1] = {Name = name, Reward = tonumber(reward) or 0, Kind = kind == "Honor" and "Honor" or "Bounty"}
                    if #RecentKills >= 5 then break end
                end
            end
        end
    end
end
ReadRecentKills()
-- Server-earned value resets on each execution; all-server totals are persistent.
local LastEarned = 0

local function GetRewardValues()
    local stats = LocalPlayer:FindFirstChild("leaderstats")
    if not stats then return nil, nil end
    local combined = stats:FindFirstChild("Bounty/Honor")
    if combined then return tonumber(combined.Value), nil end
    local bounty = stats:FindFirstChild("Bounty")
    local honor = stats:FindFirstChild("Honor")
    return bounty and tonumber(bounty.Value) or nil, honor and tonumber(honor.Value) or nil
end

local function GetMyBounty()
    local bounty, honor = GetRewardValues()
    if bounty ~= nil then return bounty end
    return honor
end


-- Stop the session once the configured bounty/honor target is reached.
local RewardLockTriggered = false
local function FormatRewardInteger(value)
    local digits = tostring(math.floor(tonumber(value) or 0))
    local negative = digits:sub(1, 1) == "-"
    if negative then digits = digits:sub(2) end
    local grouped = digits:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
    return (negative and "-" or "") .. grouped
end

task.spawn(function()
    while GravityState.ScriptAlive do
        task.wait(0.5)
        if not RewardLockTriggered and AutoBountyArmed and Settings.LockAtReward == true then
            local currentReward = GetMyBounty()
            local targetReward = math.max(0, tonumber(Settings.RewardLockTarget) or 0)
            if currentReward and targetReward > 0 and currentReward >= targetReward then
                RewardLockTriggered = true
                AutoBountyArmed = false
                Settings.AutoBounty = false
                local env = getgenv and getgenv()
                if type(env) == "table" then env.AutoBountyResume = nil end
                pcall(StopChase)
                pcall(ResetTarget)
                pcall(FlyStop)
                local reached = FormatRewardInteger(currentReward)
                local rewardLabel = "Bounty/Honor"
                local kickMessage = LangVietnamese
                    and ("SylPhin Auto Bounty\nĐã đạt " .. reached .. " " .. rewardLabel)
                    or ("SylPhin Auto Bounty\n" .. reached .. " " .. rewardLabel .. " reached")

                -- Stop all bounty activity immediately, but do not kick while the
                -- character is still in combat (including ordinary InCombat state).
                pcall(function()
                    StopChase()
                    ResetTarget()
                    FlyStop()
                end)
                CurrentTarget = nil
                CurrentTargetRoot = nil
                FleeActive = false
                ManualHopRequested = false
                DeathHopRequested = false

                -- Require the HUD/attributes to report fully out of combat for
                -- a short stable window so a transient UI flicker cannot trigger a kick.
                local safeSince = nil
                while GravityState.ScriptAlive do
                    task.wait(0.2)
                    local status = GetCombatStatus()
                    if status == "NotInCombat" then
                        safeSince = safeSince or os.clock()
                        if os.clock() - safeSince >= 1.0 then
                            break
                        end
                    else
                        safeSince = nil
                    end
                end

                -- Once combat has been safely cleared, ascend briefly before kicking
                -- instead of leaving the character frozen at the current position.
                pcall(function()
                    local character = LocalPlayer.Character
                    local root = character and character:FindFirstChild("HumanoidRootPart")
                    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
                    if root and humanoid and humanoid.Health > 0 then
                        -- Remove any leftover movement controller from the bounty flight.
                        for _, child in ipairs(root:GetChildren()) do
                            if child.Name == "SylPhinRewardLockAscend" then
                                child:Destroy()
                            end
                        end

                        local upward = Instance.new("BodyVelocity")
                        upward.Name = "SylPhinRewardLockAscend"
                        upward.P = 15000
                        upward.MaxForce = Vector3.new(0, 1e9, 0)
                        upward.Velocity = Vector3.new(0, 115, 0)
                        upward.Parent = root
                        task.wait(1.8)
                        if upward and upward.Parent then
                            upward:Destroy()
                        end
                    end
                end)

                pcall(function()
                    LocalPlayer:Kick(kickMessage)
                end)
                break
            end
        end
    end
end)

local function GetRunTime()
    return RunTimeCarry + (tick() - SCRIPT_START_TICK)
end

local function SaveTotals()
    local currentRuntime = GetRunTime()
    local persistentEnv = getgenv and getgenv()
    if type(persistentEnv) == "table" then
        persistentEnv.AutoBountyTotalEarned = TotalEarned
        persistentEnv.AutoBountyRunTime = currentRuntime
        persistentEnv.AutoBountyTotalRuntime = currentRuntime
        persistentEnv.AutoBountyTotalRuntimeBase = TotalRuntimeBase
        persistentEnv.AutoBountyTotalKills = TotalKills
        persistentEnv.AutoBountyRecentKills = RecentKills
    end
    pcall(function()
        EnsureTotalFolder()
        GravityState.SafeWriteFile(TOTAL_EARNED_FILE, string.format("%.0f", TotalEarned))
        GravityState.SafeWriteFile(TOTAL_RUNTIME_FILE, string.format("%.0f", currentRuntime))
        GravityState.SafeWriteFile(TOTAL_RUNTIME_BASE_FILE, string.format("%.0f", TotalRuntimeBase))
        GravityState.SafeWriteFile(TOTAL_KILL_COUNT_FILE, string.format("%.0f", TotalKills))
        local lines = {}
        for _, kill in ipairs(RecentKills) do
            local name = tostring(kill.Name):gsub("[\t\r\n]", " ")
            lines[#lines + 1] = name .. "\t" .. string.format("%.0f", tonumber(kill.Reward) or 0) .. "\t" .. (kill.Kind == "Honor" and "Honor" or "Bounty")
        end
        GravityState.SafeWriteFile(TOTAL_KILL_HISTORY_FILE, table.concat(lines, "\n"))
    end)
end

local function ResetAllServerTotals()
    TotalEarned = 0
    RunTimeCarry = 0
    SCRIPT_START_TICK = tick()
    TotalRuntimeBase = 0
    SaveTotals()
    local persistentEnv = getgenv and getgenv()
    local ui = persistentEnv and persistentEnv.SylPhinUI
    if ui and type(ui.SetStats) == "function" then pcall(ui.SetStats, {TotalEarned = 0, TotalRuntimeBase = TotalRuntimeBase, Runtime = GetRunTime()}) end
    if ui and type(ui.Notify) == "function" then pcall(ui.Notify, T("All-server earned total reset"), 2) end
end

local function ParseEarnedReward(message)
    local clean = string.lower(tostring(message)):gsub("<[^>]+>", "")
    if not string.find(clean, "earned", 1, true) then return nil end
    local amount, suffix = clean:match("earned%s+%+?([%d,%.]+)%s*([kmb]?)%s+bounty")
    if not amount then amount, suffix = clean:match("earned%s+%+?([%d,%.]+)%s*([kmb]?)%s+honor") end
    if not amount then return nil end
    amount = tonumber((amount:gsub(",", "")))
    if not amount then return nil end
    local multiplier = ({k = 1e3, m = 1e6, b = 1e9})[suffix] or 1
    amount = math.floor(amount * multiplier + 0.5)
    local kind = clean:find("honor", 1, true) and "Honor" or "Bounty"
    return amount > 0 and amount or nil, kind
end

local function ParseKilledPlayer(message)
    local clean = tostring(message):gsub("<[^>]+>", "")
    local lower = string.lower(clean)
    local startAt = lower:find("from killing", 1, true)
    if not startAt then return nil end
    local name = clean:sub(startAt + #"from killing"):gsub("^%s+", ""):gsub("%s+$", ""):gsub("[!%.,;:]+$", "")
    name = name:gsub("[%c]", "")
    if name == "" then return nil end
    return string.sub(name, 1, 40)
end

local function GetEarnedBounty()
    return LastEarned
end

if CommE and CommE:IsA("RemoteEvent") then
    GravityState.Track(CommE.OnClientEvent:Connect(function(action, ...)
        if not GravityState.ScriptAlive or action ~= "Notify" then return end
        local values = {...}
        for index = 1, select("#", ...) do
            local value = values[index]
            if type(value) == "string" then
                local amount, rewardKind = ParseEarnedReward(value)
                if amount then
                    LastEarned += amount
                    TotalEarned += amount
                    local killedName = ParseKilledPlayer(value)
                    if killedName then
                        TotalKills += 1
                        table.insert(RecentKills, 1, {Name = killedName, Reward = amount, Kind = rewardKind or "Bounty"})
                        while #RecentKills > 5 do table.remove(RecentKills) end
                    end
                    SaveTotals()
                    local eventEnv = getgenv and getgenv()
                    if type(eventEnv) == "table" then eventEnv.AutoBountyEarned = LastEarned end
                    local ui = eventEnv and eventEnv.SylPhinUI
                    if ui and type(ui.SetStats) == "function" then
                        pcall(ui.SetStats, {Earned = LastEarned, TotalEarned = TotalEarned, Runtime = GetRunTime(), TotalRuntimeBase = TotalRuntimeBase, Bounty = GetMyBounty(), KillCount = TotalKills, RecentKills = RecentKills})
                    end
                    break
                end
            end
        end
    end))
end

pcall(function()
    local parent
    if type(gethui) == "function" then local ok, result = pcall(gethui); if ok then parent = result end end
    if not parent then pcall(function() parent = game:GetService("CoreGui") end) end
    if not parent then parent = LocalPlayer:FindFirstChild("PlayerGui") end
    local oldPanel = parent and parent:FindFirstChild("AutoBountyInfoPanel")
    if oldPanel then oldPanel:Destroy() end
end)

local function FormatWebhookNumber(value)
    local n = math.floor(tonumber(value) or 0)
    local raw = tostring(n)
    local sign = ""
    if raw:sub(1, 1) == "-" then sign, raw = "-", raw:sub(2) end
    local grouped = raw:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
    return sign .. grouped
end

local function CompactWebhookNumber(value)
    local n = tonumber(value) or 0
    if math.abs(n) >= 1e9 then return string.format("%.2fB", n / 1e9) end
    if math.abs(n) >= 1e6 then return string.format("%.2fM", n / 1e6) end
    if math.abs(n) >= 1e3 then return string.format("%.1fK", n / 1e3) end
    return tostring(math.floor(n))
end

local function SendWebhookSummary(reason)
    if Settings.WebhookEnabled ~= true then return false end
    local webhookUrl = tostring(Settings.WebhookUrl or "")
    if not webhookUrl:match("^https://discord%.com/api/webhooks/") and
       not webhookUrl:match("^https://discordapp%.com/api/webhooks/") then
        return false
    end

    local http = game:GetService("HttpService")
    local requestFn = (syn and syn.request) or request or http_request
    if type(requestFn) ~= "function" then
        warn("[SylPhin Webhook] Executor HTTP request function is unavailable")
        return false
    end

    -- Discord emoji mapping for the SylPhin server summary.
    local E = {
        arrowName = "<a:arrowhite:1507438139801735189>",
        pinkArrow = "<a:pinkarrow:1514359136471482388>",
        wing1 = "<a:p_wing03:1540688176253771846>",
        wing2 = "<a:p_wing04:1540688262421680130>",
        happy = "<a:Happy:1333814546946588712>",
        pepo = "<a:PepoDanceLS:1544455843855208518>",
        warning = "<:warning_1:1525414587514617946>",
        heartViwa = "<a:Heart_viwa:1467895872791646300>",
        hearts = "<a:Heartsss:1474708031307780096>",
        beli = "<a:money:1481836978571055174>",
        fragments = "<:Fragments:1523292585127448576>",
        mythical = "<:MythicScroll:1168527646867607625>",
        legendary = "<:LegendScroll:1168527616312094811>",
        foolsgold = "<a:9040goldnitro:1413550873354834051>",
        terror = "<:blurryeyes:1372835227256492042>",
        levheart = "<a:DropletHeart:1515188697388154941>",
        levscale = "<:frozen_ice:1528361431563501658>",
        time = "<a:Time:1525744702866067486>",
        bribe = "<a:money_logo:1512768917351694337>",
        players = "<a:white_arroww:1537868864975675523>",
    }

    local botAvatarUrl = "https://files.catbox.moe/v6ez9y.png"
    local gifUrl = "https://files.catbox.moe/2zuz04.gif"
    local discordUrl = "https://discord.com/invite/MDvKCqDmRm"

    local team = (LocalPlayer.Team and LocalPlayer.Team.Name) or tostring(Settings.SelectTeam or "Unknown")
    local teamColor = team == "Marines" and 0x38BDF8 or 0x9B6DFF
    local elapsed = math.max(GetRunTime() - (RunTimeCarry or 0), 1)
    local totalRuntime = math.max(GetRunTime(), 1)
    local perHour = (tonumber(LastEarned) or 0) / elapsed * 3600
    local bounty = GetMyBounty()
    local sessionTimeText = string.format("%02d:%02d:%02d",
        math.floor(elapsed / 3600), math.floor(elapsed / 60) % 60, math.floor(elapsed) % 60)
    local totalTimeText = string.format("%02d:%02d:%02d",
        math.floor(totalRuntime / 3600), math.floor(totalRuntime / 60) % 60, math.floor(totalRuntime) % 60)

    local killLines = {}
    for index, item in ipairs(RecentKills) do
        if index > 5 then break end
        local name = tostring(item.Name or "Unknown"):gsub("[`*|]", "")
        local kindTag = item.Kind == "Honor" and "Honor" or "Bounty"
        killLines[#killLines + 1] = string.format("> %s `#%d` **%s** — **+%s** `%s`",
            E.pinkArrow, index, name, CompactWebhookNumber(item.Reward), kindTag)
    end
    if #killLines == 0 then
        killLines[1] = "> " .. E.warning .. " *No bounty kills recorded in this server*"
    end

    local hideWebhookIdentity = Settings.HideWebhookUsername == true
    local accountText = hideWebhookIdentity and "||Hidden||" or ("||" .. LocalPlayer.Name .. "||")
    local hopReasonText = tostring(reason or "Server hop"):sub(1, 80)
    local avatarUrl = nil

    -- Resolve the current Roblox headshot to a direct CDN image URL.
    -- Discord embeds are more reliable with the returned imageUrl than the
    -- legacy headshot-thumbnail endpoint.
    if not hideWebhookIdentity then
        local thumbnailApi = "https://thumbnails.roblox.com/v1/users/avatar-headshot?userIds="
            .. tostring(LocalPlayer.UserId)
            .. "&size=420x420&format=Png&isCircular=false"
        local thumbOk, thumbResponse = pcall(requestFn, {
            Url = thumbnailApi,
            Method = "GET",
            Headers = {["Accept"] = "application/json"},
        })
        if thumbOk and thumbResponse then
            local body = thumbResponse.Body or thumbResponse.body
            if type(body) == "string" and body ~= "" then
                local decodeOk, decoded = pcall(function() return http:JSONDecode(body) end)
                if decodeOk and type(decoded) == "table"
                    and type(decoded.data) == "table" and decoded.data[1]
                    and type(decoded.data[1].imageUrl) == "string" then
                    avatarUrl = decoded.data[1].imageUrl
                end
            end
        end
    end

    local embed = {
        author = {
            name = "SYLPHIN PVP  •  BOUNTY TRACKER",
            url = discordUrl,
            icon_url = botAvatarUrl,
        },
        title = E.wing1 .. "  SylPhin Auto Bounty — Match Report  " .. E.wing2,
        url = discordUrl,
        description = table.concat({
            "> " .. E.arrowName .. " **Account:** " .. accountText .. "  •  **Team:** `" .. team .. "`",
            "> " .. E.players .. " **Lobby:** `" .. tostring(#Players:GetPlayers()) .. "/12`  •  **Trigger:** `" .. hopReasonText .. "`",
            "> " .. E.hearts .. " **Discord:** [Join SylPhin PVP](" .. discordUrl .. ")",
        }, "\n"),
        color = teamColor,
        fields = {
            {
                name = E.heartViwa .. " Current Bounty",
                value = "**" .. (bounty and FormatWebhookNumber(bounty) or "Unknown") .. "**",
                inline = true,
            },
            {
                name = E.beli .. " Server Gain",
                value = "**+" .. CompactWebhookNumber(LastEarned) .. "** (`" .. CompactWebhookNumber(perHour) .. "/h`)",
                inline = true,
            },
            {
                name = E.time .. " Time In Server",
                value = "`" .. sessionTimeText .. "`",
                inline = true,
            },
            {
                name = E.foolsgold .. " All-Server Progress",
                value = E.bribe .. " Earned: **+" .. CompactWebhookNumber(TotalEarned)
                    .. "**   •   " .. E.pepo .. " Kills: **" .. tostring(TotalKills)
                    .. "**   •   " .. E.time .. " Runtime: `" .. totalTimeText .. "`",
                inline = false,
            },
            {
                name = E.pepo .. " Recent Eliminations",
                value = table.concat(killLines, "\n"),
                inline = false,
            },
        },
        image = {url = gifUrl},
        footer = { text = "SylPhin PVP • " .. os.date("%H:%M:%S %d/%m/%Y") },
    }
    -- Hide the avatar together with the username when identity hiding is enabled.
    if avatarUrl and not hideWebhookIdentity then
        embed.thumbnail = {url = avatarUrl}
    end

    local ok, response = pcall(requestFn, {
        Url = webhookUrl,
        Method = "POST",
        Headers = {["Content-Type"] = "application/json"},
        Body = http:JSONEncode({
            username = "SylPhin PVP",
            avatar_url = botAvatarUrl,
            embeds = {embed},
        }),
    })
    if not ok then
        warn("[SylPhin Webhook] Request failed: " .. tostring(response))
        return false
    end
    local status = response and (response.StatusCode or response.Status or response.statusCode or response.status)
    if status and tonumber(status) and tonumber(status) >= 400 then
        warn("[SylPhin Webhook] Discord returned HTTP " .. tostring(status))
        return false
    end
    return true
end

task.spawn(function()
    while GravityState.ScriptAlive and task.wait(30) do
        if not GravityState.ScriptAlive then break end
        pcall(SaveTotals)
    end
end)

HUD.GetRunTime = GetRunTime
HUD.GetEarnedBounty = GetEarnedBounty
HUD.GetStats = function()
    return {
        Bounty = GetMyBounty(),
        Earned = GetEarnedBounty(),
        TotalEarned = TotalEarned,
        Runtime = GetRunTime(),
        TotalRuntimeBase = TotalRuntimeBase,
        KillCount = TotalKills,
        RecentKills = RecentKills,
        Stay = Stay:Elapsed(),
        StayLimit = Stay:Limit(),
        Players = #Players:GetPlayers()
    }
end
HUD.ResetAllServerTotals = ResetAllServerTotals
HUD.SendWebhookSummary = SendWebhookSummary
end

SetupHUD()

local ServerHopCache = { List = nil, Fetching = false }

local function FetchServerList(timeout)
    local browser = ReplicatedStorage:FindFirstChild("__ServerBrowser")
    if not browser then return nil end
    local servers, pending = {}, 0
    local maxPages = GravityState.IsMobile and 35 or 100
    local stepDelay = GravityState.IsMobile and 0.04 or 0.02
    for page = 1, maxPages do
        pending = pending + 1
        task.delay(page * stepDelay, function()
            local ok, result = pcall(function() return browser:InvokeServer(page) end)
            if not ok and not GravityState.IsMobile then
                local tries = 0
                repeat
                    task.wait(0.5)
                    tries = tries + 1
                    ok, result = pcall(function() return browser:InvokeServer(page) end)
                until ok or tries >= 2
            end
            if ok and type(result) == "table" then
                for job, info in pairs(result) do
                    if type(info) == "table" then
                        servers[job] = {
                            Region = tostring(info.Region or "Unknown"),
                            Count = tonumber(info.Count) or 0,
                            Bounty = tonumber(info.Bounty) or 0
                        }
                    end
                end
            end
            pending = pending - 1
        end)
    end
    local deadline = tick() + (timeout or 20)
    while pending > 0 and tick() < deadline do task.wait(0.1) end
    return servers
end

local function GetServerList()
    if ServerHopCache.List then return ServerHopCache.List end
    if ServerHopCache.Fetching then
        local deadline = tick() + 25
        while ServerHopCache.Fetching and tick() < deadline do task.wait(0.1) end
        return ServerHopCache.List
    end
    ServerHopCache.Fetching = true
    local ok, servers = pcall(FetchServerList, 20)
    ServerHopCache.Fetching = false
    if ok and type(servers) == "table" and next(servers) then
        ServerHopCache.List = servers
    end
    return ServerHopCache.List
end

local function MatchRegion(info)
    if not info then return false end
    local want = tostring(Settings.ServerRegion or "")
    if want == "" or want == T("Random") or want == "Random" then return true end
    return tostring(info.Region or ""):lower():find(want:lower(), 1, true) ~= nil
end

local function MatchServer(info)
    if not info then return false end
    if not MatchRegion(info) then return false end
    local count = tonumber(info.Count) or 0
    if count < HopMinPlayers or count > HopMaxPlayers then return false end
    local bounty = tonumber(info.Bounty) or 0
    return bounty >= HopMinBounty and bounty <= HopMaxBounty
end

local function MatchServerRelaxed(info)
    return MatchRegion(info)
end

local function CollectMatches(servers, predicate)
    local matches = {}
    if type(servers) ~= "table" then return matches end
    for job, info in pairs(servers) do
        if job ~= game.JobId and predicate(info) then
            table.insert(matches, { Job = job, Region = info.Region, Count = info.Count, Bounty = info.Bounty })
        end
    end
    return matches
end

local function PickServer(servers)
    local matches = CollectMatches(servers, MatchServer)
    if #matches > 0 then
        return matches[math.random(1, #matches)], false
    end
    local relaxed = CollectMatches(servers, MatchServerRelaxed)
    if #relaxed > 0 then
        return relaxed[math.random(1, #relaxed)], true
    end
    return nil, false
end

local HauntedEntrance = Vector3.new(923.2130126953125, 126.97599792480469, 32852.83203125)
local HauntedRecoveryLastAttempt = 0
local HopPhase = "idle"
local HopPrepStartY = nil
local DeathHopRequested = false
-- Manual Dynamic Island hop: pause automation, wait for combat risk to clear, then hop immediately.
local ManualHopRequested = false

function HopActive()
    return HopPhase ~= "idle"
end

local HopAscendThread = nil
local function StartHopAscend()
    if HopAscendThread then return end
    -- Keep a private numeric baseline for this task. The shared HopPrepStartY
    -- may be reset by another hop transition while this thread is still alive.
    local hrp0 = GetHRP(LocalPlayer)
    local startY = (hrp0 and tonumber(hrp0.Position.Y)) or tonumber(HopPrepStartY) or 0
    HopPrepStartY = startY
    HopAscendThread = task.spawn(function()
        local wasInVEscape = false
        while HopActive() do
            if RJR.VEscapeActive then
                wasInVEscape = true
                FlyStop()
                ClearFlightComponents()
            else
                local hrp = GetHRP(LocalPlayer)
                if hrp then
                    if wasInVEscape then
                        wasInVEscape = false
                        startY = tonumber(hrp.Position.Y) or startY
                        HopPrepStartY = startY
                    end
                    local currentY = tonumber(hrp.Position.Y) or startY
                    if currentY - startY < 1500 then
                        SafeCall(FleeUpLogic)
                    else
                        FlyStop()
                    end
                end
            end
            task.wait(0.1)
        end
        FlyStop()
        ClearFlightComponents()
        local char = LocalPlayer.Character
        if char then SetCharNoclip(char, false) end
        if HopPrepStartY == startY then HopPrepStartY = nil end
        HopAscendThread = nil
    end)
end

local HopInterruptedByDanger = false
local HOP_LANDING_GRACE = 5
local HOP_DELAY = 5
local HopCooldownUntil = 0
local HopWaitUntil = 0

-- Queue the re-execute payload right before each teleport (same style as the RJR script).
-- Queuing once at startup breaks on executors that keep getgenv across hops: the queue is
-- consumed by the first teleport, so later hops had nothing queued.
local QueuedReExecuteJob = nil
function HUD.QueueReExecute()
    if QueuedReExecuteJob == game.JobId then return true end
    local lines = {
        "repeat task.wait() until game:IsLoaded() and game.Players.LocalPlayer",
        "task.wait(7)",
        "_G.RJR_HUB_autobounty_Loaded = nil",
        "getgenv().AutoBountyMainLoaded = nil",
        "getgenv().AutoBountyMainReady = nil",
    }
    if AutoBountyArmed then
        lines[#lines + 1] = "getgenv().AutoBountyResume = true"
        lines[#lines + 1] = "getgenv().AutoBountyMinimizeOnResume = true"
    end
    lines[#lines + 1] = string.format("getgenv().AutoBountyRunTime = %.0f", HUD.GetRunTime and HUD.GetRunTime() or 0)
    lines[#lines + 1] = string.format("getgenv().Language = %q", tostring(Settings.Language or "English"))
    local curEnv = (getgenv and getgenv()) or _G
    if type(curEnv.SYLPHIN_UI_URL) == "string" and curEnv.SYLPHIN_UI_URL ~= "" then
        lines[#lines + 1] = string.format("getgenv().SYLPHIN_UI_URL = %q", curEnv.SYLPHIN_UI_URL)
    end
    if type(curEnv.SYLPHIN_SCRIPT_URL) == "string" and curEnv.SYLPHIN_SCRIPT_URL ~= "" then
        lines[#lines + 1] = string.format("getgenv().SYLPHIN_SCRIPT_URL = %q", curEnv.SYLPHIN_SCRIPT_URL)
    end
    lines[#lines + 1] = string.format([[
local ok = pcall(function()
    loadstring(game:HttpGet(%q))()
end)
if not ok and isfile then
    if isfile("Auto_Bounty_SylPhin.lua") then
        loadstring(readfile("Auto_Bounty_SylPhin.lua"))()
    elseif isfile("SylPhinBounty.lua") then
        loadstring(readfile("SylPhinBounty.lua"))()
    end
end]], tostring(HUD.ReExecuteUrl or ""))
    local source = table.concat(lines, "\n") .. "\n"
    local queued = false
    if type(queue_on_teleport) == "function" then
        queued = select(1, pcall(queue_on_teleport, source))
    elseif type(queueonteleport) == "function" then
        queued = select(1, pcall(queueonteleport, source))
    elseif type(syn) == "table" and type(syn.queue_on_teleport) == "function" then
        queued = select(1, pcall(syn.queue_on_teleport, source))
    elseif type(fluxus) == "table" and type(fluxus.queue_on_teleport) == "function" then
        queued = select(1, pcall(fluxus.queue_on_teleport, source))
    end
    if queued then QueuedReExecuteJob = game.JobId end
    return queued
end

local function BeginHopMatch()
    HopPhase = "matching"
    task.spawn(function()
        local servers = GetServerList()
        local target = PickServer(servers)
        if not target then
            ServerHopCache.List = nil
            servers = GetServerList()
            target = PickServer(servers)
        end

        if not HopActive() then return end

        if not target then
            task.wait(3)
            HopPhase = "idle"
            HopCooldownUntil = tick() + HOP_LANDING_GRACE
            DeathHopRequested = false
            ManualHopRequested = false
            return
        end

        if IsBountyAtRisk() and not DeathHopRequested then
            HopPhase = "preparing"
            HopInterruptedByDanger = true
            return
        end
        local localRoot = GetHRP(LocalPlayer)
        if not DeathHopRequested and not ManualHopRequested and AutoBountyArmed and localRoot
            and (localRoot.Position - HauntedEntrance).Magnitude <= 450
            and (HauntedRecoveryLastAttempt == 0 or tick() - HauntedRecoveryLastAttempt < 20) then
            HopPhase = "idle"
            return
        end

        local browser = ReplicatedStorage:FindFirstChild("__ServerBrowser")
        if browser then
            if not HopActive() or (IsBountyAtRisk() and not DeathHopRequested) or (CurrentTarget and not Stay.Armed and not DeathHopRequested) then
                return
            end
            -- Send the completed server summary before leaving this server.
            pcall(HUD.SendWebhookSummary, "Server hop")
            -- getgenv() is wiped by a teleport, so leave a marker on disk for the next server.
            GravityState.SafeWriteFile("sylphin_hop_minimize_" .. tostring(LocalPlayer.UserId) .. ".txt", tostring(os.time()))
            HUD.QueueReExecute()
            local teleportOk = pcall(function() browser:InvokeServer("teleport", target.Job) end)
            if not teleportOk then
                HopPhase = "idle"
                HopCooldownUntil = tick() + 2
                ManualHopRequested = false
                DeathHopRequested = false
                return
            end
            ManualHopRequested = false
            DeathHopRequested = false
        else
            ManualHopRequested = false
            DeathHopRequested = false
        end
        task.wait(5)
        ManualHopRequested = false
        DeathHopRequested = false
        HopPhase = "idle"
    end)
end

local function DoServerHop()
    if HopActive() and not ManualHopRequested then return end
    local localRoot = GetHRP(LocalPlayer)
    local nearHauntedShip = localRoot and (localRoot.Position - HauntedEntrance).Magnitude <= 450
    if not DeathHopRequested and not ManualHopRequested and AutoBountyArmed and nearHauntedShip and (HauntedRecoveryLastAttempt == 0 or tick() - HauntedRecoveryLastAttempt < 20) then
        return
    end
    if AutoBountyArmed then
        local env = getgenv and getgenv()
        if type(env) == "table" then env.AutoBountyMinimizeOnResume = true end
        local ui = env and env.SylPhinUI
        if ui and type(ui.SetOpen) == "function" then pcall(ui.SetOpen, false) end
    end

    HopPhase = "preparing"
    HopPrepStartY = nil
    ResetTarget()
    StartHopAscend()

    if IsBountyAtRisk() and not DeathHopRequested then
        HopInterruptedByDanger = true
        return
    end

    if ManualHopRequested then
        -- Manual hop uses the same combat-risk gate as auto-hop, but no extra delay.
        HopPhase = "matching"
        BeginHopMatch()
    else
        HopPhase = "waiting"
        HopWaitUntil = tick() + HOP_DELAY
    end
end
task.spawn(function()
    while GravityState.ScriptAlive do
        task.wait(0.2)
        if not GravityState.ScriptAlive then break end
        if HopPhase == "waiting" then
            local localRoot = GetHRP(LocalPlayer)
            if AutoBountyArmed and localRoot and (localRoot.Position - HauntedEntrance).Magnitude <= 450
                and (HauntedRecoveryLastAttempt == 0 or tick() - HauntedRecoveryLastAttempt < 20) then
                HopPhase = "idle"
            elseif IsBountyAtRisk() and not DeathHopRequested then
                HopPhase = "preparing"
                HopInterruptedByDanger = true
            elseif tick() >= HopWaitUntil then
                BeginHopMatch()
            end
        elseif HopPhase == "matching" and IsBountyAtRisk() and not DeathHopRequested then
            HopPhase = "preparing"
            HopInterruptedByDanger = true
        elseif HopPhase == "preparing" and (not IsBountyAtRisk() or DeathHopRequested) then
            HopInterruptedByDanger = false
            if ManualHopRequested then
                -- As soon as combat risk clears, resume server selection immediately.
                HopPhase = "matching"
                BeginHopMatch()
            elseif CurrentTarget and not Stay.Armed then
                HopPhase = "idle"
            elseif AutoBountyArmed then
                HopPhase = "waiting"
                HopWaitUntil = tick() + HOP_DELAY
            else
                HopPhase = "idle"
            end
        end
    end
end)

do
    local function ArmForcedHop()
        Stay.Armed = true
        if CurrentTarget then ResetTarget() end
    end

    task.spawn(function()
        while GravityState.ScriptAlive do
            task.wait(0.5)
            if not GravityState.ScriptAlive then break end
            if Stay:Reached() then
                if not Stay.Armed then ArmForcedHop() end
                if not HopActive() and tick() >= HopCooldownUntil then
                    DoServerHop()
                end
            elseif Stay.Armed then
                Stay.Armed = false
            end
        end
    end)
end

do
    local DEATH_HOP_LIMIT = 1
    local DeathCount = 0
    local DeathBound = nil

    local function OnDeath()
        if HopActive() then return end
        -- Inf Range resets on purpose; only "no eligible enemies" or max stay hops.
        if AutoBountyArmed and Settings.InfRange then return end
        DeathCount += 1
        if DeathCount < DEATH_HOP_LIMIT then return end
        DeathCount = 0
        DeathHopRequested = true
        SafeCall(DoServerHop)
    end

    local function BindDeathHop()
        if not GravityState.ScriptAlive then return end
        local hum = GetHumanoid(LocalPlayer)
        if not hum or hum == DeathBound then return end
        DeathBound = hum
        GravityState.Track(hum.Died:Connect(OnDeath))
    end

    BindDeathHop()

task.spawn(function()
    local lastPosition, stalledSince = nil, tick()
    while GravityState.ScriptAlive and task.wait(1) do
        if not GravityState.ScriptAlive then break end
        if not AutoBountyArmed then
            lastPosition, stalledSince = nil, tick()
            continue
        end
        local root = GetHRP(LocalPlayer)
        if not root then lastPosition, stalledSince = nil, tick(); continue end
        local position = root.Position
        local nearHauntedShip = (position - HauntedEntrance).Magnitude <= 450
        local targetFar = not CurrentTargetRoot or not CurrentTargetRoot.Parent
            or (CurrentTargetRoot.Position - position).Magnitude >= 120
        if not nearHauntedShip or not targetFar then
            lastPosition, stalledSince = position, tick()
            continue
        end
        if not lastPosition or (position - lastPosition).Magnitude >= 5 then
            lastPosition, stalledSince = position, tick()
            continue
        end
        if tick() - stalledSince >= 12 and (HauntedRecoveryLastAttempt == 0 or tick() - HauntedRecoveryLastAttempt >= 35) then
            HauntedRecoveryLastAttempt = tick()
            stalledSince = tick()
            local ok = pcall(function() CommF:InvokeServer("requestEntrance", HauntedEntrance) end)
            if ok then
                local env = getgenv and getgenv()
                local ui = env and env.SylPhinUI
                if ui and type(ui.SetStatus) == "function" then pcall(ui.SetStatus, "Hunting", T("Recovering from Haunted Ship")) end
            end
        end
    end
end)

GravityState.Track(LocalPlayer.CharacterAdded:Connect(function()
        if not GravityState.ScriptAlive then return end
        DeathBound = nil
        task.wait(0.2)
        BindDeathHop()
    end))

    task.spawn(function()
        while GravityState.ScriptAlive do
            task.wait(0.5)
            if GravityState.ScriptAlive and GetHumanoid(LocalPlayer) ~= DeathBound then BindDeathHop() end
        end
    end)
end

task.spawn(function()
    while GravityState.ScriptAlive do
        task.wait(1)
        if GravityState.ScriptAlive and Settings.AutoEnablePVP then
            pcall(function() CommF:InvokeServer("EnablePvp") end)
        end
    end
end)

task.spawn(function()
    while GravityState.ScriptAlive do
        task.wait(2)
        if GravityState.ScriptAlive and Settings.AutoHaki then
            local char = LocalPlayer.Character
            if char and not char:FindFirstChild("HasBuso") then
                pcall(function() CommF:InvokeServer("Buso") end)
            end
        end
    end
end)

;(function()
local KEN_PRESS_GAP = 1.2
local KEN_VERIFY = 1.0
local KEN_FAIL_BACKOFF = 20
local KEN_MAX_FAILS = 3
local KEN_DISABLE_LOCK = 5.5

local function KenChar()
    local char = LocalPlayer.Character
    if not char or not char.Parent then
        return nil
    end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then
        return nil
    end
    return char
end

local function KenOn()
    local active = LocalPlayer:GetAttribute("KenActive")
    if active ~= nil then return active == true end
    local blur = game:GetService("Lighting"):FindFirstChild("Blur")
    return (blur and blur.Enabled) and true or false
end

local function KenPressKey()
    -- Activate Ken via standard Blox Fruits remote first (avoids spamming VirtualInputManager on iOS).
    pcall(function()
        CommE:FireServer("Ken", true)
    end)
    if not GravityState.IsMobile then
        local code = Enum.KeyCode.E
        pcall(function() VirtualInputManager:SendKeyEvent(true, code, false, game) end)
        task.wait(0.1)
        pcall(function() VirtualInputManager:SendKeyEvent(false, code, false, game) end)
    end
end

local KenNextAt, KenFailCount, KenPendingAt, KenLockUntil = 0, 0, 0, 0
local KenDisableBound = false
local KenStatus = nil

local function BindKenDisable()
    if KenDisableBound then return end
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    local disable = remotes and remotes:FindFirstChild("DisableKen")
    if not disable then return end
    KenDisableBound = true
    pcall(function()
        GravityState.Track(disable.OnClientEvent:Connect(function()
            KenLockUntil = os.clock() + KEN_DISABLE_LOCK
        end))
    end)
end

local function KenStep()
    if not Settings.AutoKen then
        KenNextAt, KenFailCount, KenPendingAt = 0, 0, 0
        KenStatus = "off"
        return KenStatus
    end

    BindKenDisable()
    local char = KenChar()
    local now = os.clock()

    if not char then
        KenNextAt, KenFailCount, KenPendingAt = 0, 0, 0
        KenStatus = "no_char"
    elseif KenOn() then
        KenNextAt, KenFailCount, KenPendingAt = 0, 0, 0
        KenStatus = "on"
    elseif char:FindFirstChild("KenDisabled") then
        KenNextAt, KenFailCount, KenPendingAt = 0, 0, 0
        KenStatus = "blocked"
    elseif now < KenLockUntil then
        KenStatus = "locked"
    elseif now >= KenNextAt then
        if KenPendingAt > 0 and now - KenPendingAt >= KEN_VERIFY then
            KenFailCount = KenFailCount + 1
        end
        KenPendingAt = 0
        if KenFailCount >= KEN_MAX_FAILS then
            KenStatus = "fail"
            KenFailCount = 0
            KenNextAt = now + KEN_FAIL_BACKOFF
        else
            KenStatus = "trying"
            KenPressKey()
            KenPendingAt = os.clock()
            KenNextAt = os.clock() + KEN_PRESS_GAP
        end
    else
        KenStatus = "wait"
    end
    return KenStatus
end

task.spawn(function()
    while GravityState.ScriptAlive do
        task.wait(0.5)
        if GravityState.ScriptAlive then pcall(KenStep) end
    end
end)
end)()

task.spawn(function()
    while GravityState.ScriptAlive do
        task.wait(2)
        if not GravityState.ScriptAlive then break end
        local team = LocalPlayer.Team
        if not team or team.Name ~= Settings.SelectTeam then
            ApplyTeam(Settings.SelectTeam)
        end
    end
end)

;(function()
local AUTO_V3_RANGE = 150
local AUTO_V3_COOLDOWN = 1.5

local function ConsiderEnemy(hrp, myPos, best, myHRP)
    if not hrp or hrp == myHRP then return best end
    local dist = (hrp.Position - myPos).Magnitude
    if not best or dist < best then return dist end
    return best
end

local function GetNearestEnemyDistance(limit)
    local myHRP = GetHRP(LocalPlayer)
    if not myHRP then return nil end
    local myPos = myHRP.Position
    local best = nil
    if CurrentTarget and CurrentTarget ~= LocalPlayer then
        best = ConsiderEnemy(GetHRP(CurrentTarget), myPos, best, myHRP)
    end
    if not best or not limit or best > limit then
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer then
                local hum = GetHumanoid(plr)
                if hum and hum.Health > 0 then
                    best = ConsiderEnemy(GetHRP(plr), myPos, best, myHRP)
                end
            end
        end
    end
    if best and limit and best <= limit then return best end
    local enemies = Workspace:FindFirstChild("Enemies")
    if enemies then
        for _, model in ipairs(enemies:GetChildren()) do
            local hum = model:FindFirstChildOfClass("Humanoid")
            if hum and hum.Health > 0 then
                best = ConsiderEnemy(model:FindFirstChild("HumanoidRootPart"), myPos, best, myHRP)
                if best and limit and best <= limit then break end
            end
        end
    end
    return best
end

local function V3Ready()
    local char = LocalPlayer.Character
    if not char then return false end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then return false end
    local transformed = char:FindFirstChild("RaceTransformed")
    if transformed and transformed.Value then return false end
    return true
end

local function V3Wanted()
    local char = LocalPlayer.Character
    local myHRP = GetHRP(LocalPlayer)
    if myHRP and CurrentTarget and CurrentTarget ~= LocalPlayer then
        local targetHRP = GetHRP(CurrentTarget)
        if targetHRP and (targetHRP.Position - myHRP.Position).Magnitude <= AUTO_V3_RANGE then
            return true
        end
    end
    local dist = GetNearestEnemyDistance(AUTO_V3_RANGE)
    return dist ~= nil and dist <= AUTO_V3_RANGE
end

local V3NextAt = 0

local function V3Step()
    if not Settings.AutoV3 then return "off" end
    if not GetHRP(LocalPlayer) then return "no_char" end
    if not V3Ready() then return "busy" end
    if tick() < V3NextAt then return "wait" end
    if not V3Wanted() then return "no_enemy" end
    pcall(function() CommE:FireServer("ActivateAbility") end)
    V3NextAt = tick() + AUTO_V3_COOLDOWN
    return "fired"
end

task.spawn(function()
    while GravityState.ScriptAlive and not GetHRP(LocalPlayer) do
        task.wait(0.5)
    end
    while GravityState.ScriptAlive do
        task.wait(0.5)
        if GravityState.ScriptAlive then pcall(V3Step) end
    end
end)
end)()

do
    local nextV4Attempt = 0
    task.spawn(function()
        while GravityState.ScriptAlive do
            task.wait(0.5)
            if not GravityState.ScriptAlive or not Settings.AutoV4 or not AutoBountyArmed or ManualHopRequested or tick() < nextV4Attempt then continue end
            local char = LocalPlayer.Character
            local transformed = char and char:FindFirstChild("RaceTransformed")
            if transformed and transformed.Value == true then nextV4Attempt = tick() + 2; continue end
            local charNow = LocalPlayer.Character
            local humNow = charNow and charNow:FindFirstChildOfClass("Humanoid")
            if humNow and humNow.Health > 0 then
                local firedNative = false
                pcall(function()
                    local bp = LocalPlayer:FindFirstChildOfClass("Backpack")
                    local awk = (charNow and charNow:FindFirstChild("Awakening")) or (bp and bp:FindFirstChild("Awakening"))
                    local rf = awk and awk:FindFirstChild("RemoteFunction")
                    if rf and rf:IsA("RemoteFunction") then
                        firedNative = true
                        rf:InvokeServer(true)
                    end
                end)
                if not firedNative then
                    pcall(function()
                        VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Y, false, game)
                        task.wait(0.05)
                        VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Y, false, game)
                    end)
                end
                -- Retry frequently until RaceTransformed becomes true; no enemy proximity gate.
                nextV4Attempt = tick() + 0.75
            else
                nextV4Attempt = tick() + 1
            end
        end
    end)
end

;(function()
    local function SoruTo(targetPosition)
        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local hum = char and char:FindFirstChild("Humanoid")
        if not hrp or not hum or hum.Health <= 0 then return false end
        local startCFrame = hrp.CFrame
        local finalCFrame = RJR:SafeGoal((startCFrame - startCFrame.Position) + targetPosition + Vector3.new(0, hrp.Size.Y * 1.5, 0), false)
        pcall(function()
            CommE:FireServer("Soru", startCFrame, finalCFrame, workspace:GetServerTimeNow(), math.random(1, 999999999))
        end)
        return true
    end

    local function SoruToTarget()
        if FleeActive or RJR.VEscapeActive or RJR.PortalTPActive or HopActive() then return end
        if tick() - SoruLastTime < 10 then return end
        local targetRoot = CurrentTargetRoot
        local myRoot = GetHRP(LocalPlayer)
        if not targetRoot or not targetRoot.Parent or not myRoot then return end
        local distance = (targetRoot.Position - myRoot.Position).Magnitude
        if distance > 900 then return end
        local targetPos = (targetRoot.CFrame * CFrame.new(0, 0, 3)).Position
        if SoruTo(targetPos) then
            SoruLastTime = tick()
        end
    end

    task.spawn(function()
        while GravityState.ScriptAlive do
            task.wait(1)
            if GravityState.ScriptAlive and Settings.AutoSoru and AutoBountyArmed and not ManualHopRequested then
                SafeCall(SoruToTarget)
            end
        end
    end)
end)()

-- [CHANGED]
;(function()
    local FLEE_ASCEND = 1500
    local FLEE_PLAYER_RANGE = 1500
    local FleeReturnPos = nil
    local FleeStartY = nil
    local FleeTween = nil
    local FleeSkyLocked = false

    local function PlayersWithinRange(range)
        local myHRP = GetHRP(LocalPlayer)
        if not myHRP then return 0 end
        local myPos = myHRP.Position
        local count = 0
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer then
                local hum = GetHumanoid(plr)
                local hrp = GetHRP(plr)
                if hum and hrp and hum.Health > 0
                    and (hrp.Position - myPos).Magnitude <= range then
                    count = count + 1
                end
            end
        end
        return count
    end

    local function StripEnemyMovers(hum, root)
        if hum then
            if hum.PlatformStand then hum.PlatformStand = false end
            if hum.Sit then hum.Sit = false end
        end
        if root then
            for _, child in ipairs(root:GetChildren()) do
                if (child:IsA("BodyVelocity") or child:IsA("BodyPosition") or child:IsA("BodyGyro"))
                    and not child.Name:find("AutoBounty", 1, true) then
                    pcall(function() child:Destroy() end)
                end
            end
        end
    end

    local function ClearFleeState()
        FleeActive = false
        FleeReturnPos = nil
        FleeStartY = nil
        FleeSkyLocked = false
        if FleeTween then pcall(function() FleeTween:Cancel() end); FleeTween = nil end
    end
    local function StopFleeFly()
        FlyStop()
        ClearFlightComponents()
        local char = LocalPlayer.Character
        if char then pcall(SetCharNoclip, char, false) end
    end
    local function FinishFleeAtSky(skyPos)
        task.spawn(function()
            while GravityState.ScriptAlive and FleeActive and not RJR.VEscapeActive and not ManualHopRequested and AutoBountyArmed do
                local char = LocalPlayer.Character
                local hum = char and char:FindFirstChildOfClass("Humanoid")
                local root = char and char:FindFirstChild("HumanoidRootPart")
                if not char or not hum or hum.Health <= 0 or not root then return end

                StripEnemyMovers(hum, root)
                SetCharNoclip(char, true)

                -- Equip Gravity while still climbing; don't wait for a cooldown UI that
                -- only appears after the tool is equipped.
                local hasGravity = false
                if GravityState.GravityFEnabled then
                    local okPrep, prepped = pcall(GravityState.GTP.prepare)
                    hasGravity = okPrep and prepped == true
                end
                if hasGravity
                    and tick() >= GravityState.GravityFTeamReadyAt
                    and GravityState.GTP.fReady() then
                    local fired = false
                    local ok, result = pcall(function()
                        return GravityState.GTP.runFSequence(function()
                            return skyPos
                        end, function()
                            return not FleeActive or RJR.VEscapeActive or ManualHopRequested or not AutoBountyArmed
                        end, function()
                            fired = true
                            FleeSkyLocked = true
                            FlyStop()
                        end)
                    end)
                    if fired or (ok and result == true) then
                        FleeSkyLocked = true
                        FlyStop()
                        return
                    end
                end

                -- Maintain upward velocity until safely above all players, then hover in place.
                root = GetHRP(LocalPlayer)
                if root then
                    local climbed = root.Position.Y - (FleeStartY or root.Position.Y)
                    if hasGravity or climbed < FLEE_ASCEND or PlayersWithinRange(FLEE_PLAYER_RANGE) > 0 then
                        FlyMoveTo(root.Position + Vector3.new(0, 150, 0))
                    else
                        FlyStop()
                    end
                end
                task.wait(0.08)
            end
        end)
    end
    local function BeginFleeAscend()
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        if not char or not hum or not hrp or hum.Health <= 0 then return end
        StripEnemyMovers(hum, hrp)
        SetCharNoclip(char, true)
        local enemyRoot = CurrentTarget and GetHRP(CurrentTarget)
        local enemyPos = enemyRoot and enemyRoot.Position or hrp.Position
        local skyPos = Vector3.new(enemyPos.X, GravityState.FLEE_SKY_Y, enemyPos.Z)
        FlyMoveTo(hrp.Position + Vector3.new(0, 150, 0))
        FinishFleeAtSky(skyPos)
    end
    task.spawn(function()
        while GravityState.ScriptAlive do
            task.wait(0.1)
            if not GravityState.ScriptAlive then
                if FleeActive then StopFleeFly() end
                ClearFleeState()
                break
            end
            -- Yield control while escaping Portal's VArenaDimension; once exited onto
            -- the real map, AutoFlee re-triggers immediately and ascends to heal.
            if RJR.VEscapeActive or ManualHopRequested or not Settings.AutoFlee or not AutoBountyArmed or Settings.InfRange then
                if FleeActive then StopFleeFly() end
                ClearFleeState()
                continue
            end
            local hum = GetHumanoid(LocalPlayer)
            local hrp = GetHRP(LocalPlayer)
            if not hum or hum.Health <= 0 then
                if FleeActive then StopFleeFly() end
                ClearFleeState()
                continue
            end
            if not hrp then continue end
            local hpPercent = (hum.Health / hum.MaxHealth) * 100
            if hpPercent <= Settings.AutoFleeHP then
                if not FleeActive then
                    FleeActive = true
                    FleeReturnPos = hrp.CFrame
                    FleeStartY = hrp.Position.Y
                    StopTween()
                    BeginFleeAscend()
                elseif FleeSkyLocked then
                    local liveRoot = GetHRP(LocalPlayer)
                    if liveRoot and liveRoot.Position.Y < (FleeStartY or 0) + 1000 then
                        -- Gravity F teleport was rubberbanded or pulled down; resume ascending.
                        FleeSkyLocked = false
                        BeginFleeAscend()
                    else
                        pcall(function()
                            if not liveRoot then return end
                            liveRoot.AssemblyLinearVelocity = Vector3.zero
                            liveRoot.AssemblyAngularVelocity = Vector3.zero
                            FlyStop()
                        end)
                    end
                end
            elseif FleeActive then
                StopFleeFly()
                local returnPos = FleeReturnPos
                ClearFleeState()
                if returnPos then pcall(function() MoveTo(returnPos, RJR:Speed()) end) end
            end
        end
    end)
end)()

-- Escape Portal dimensional rift (VArenaDimension -> PortalEye) so low-HP flee and chase never get trapped.
;(function()
    local ESCAPE_SPEED = 280
    local EscapeConn = nil

    local function GetVArena(hrp)
        if not hrp then return nil end
        local origin = Workspace:FindFirstChild("_WorldOrigin")
        if not origin then return nil end
        local pos = hrp.Position
        for _, child in ipairs(origin:GetChildren()) do
            if child.Name == "VArenaDimension" then
                local center = nil
                local ok, pivot = pcall(child.GetPivot, child)
                if ok and pivot then
                    center = pivot.Position
                else
                    local ref = child:FindFirstChild("PortalEye", true) or child:FindFirstChildWhichIsA("BasePart", true)
                    center = ref and ref.Position or nil
                end
                if center then
                    local offset = pos - center
                    if math.abs(offset.Y) <= 800 and Vector2.new(offset.X, offset.Z).Magnitude <= 1200 then
                        return child, center
                    end
                end
            end
        end
        return nil
    end
    RJR.GetVArena = GetVArena

    local function ResolvePortalEye(arena, center)
        local eye = arena:FindFirstChild("PortalEye") or arena:FindFirstChild("PortalEye", true)
        local eyePos, eyePart = nil, nil
        if eye then
            if eye:IsA("BasePart") then
                eyePart = eye
                eyePos = eye.Position
            elseif eye:IsA("Model") then
                local ok, piv = pcall(eye.GetPivot, eye)
                eyePart = eye.PrimaryPart or eye:FindFirstChildWhichIsA("BasePart", true)
                eyePos = (ok and piv and piv.Position) or (eyePart and eyePart.Position)
            end
        end
        return eyePos or (center + Vector3.new(0, 192, 0)), eyePart
    end

    local function StopEscape()
        if EscapeConn then
            EscapeConn:Disconnect()
            EscapeConn = nil
        end
        if RJR.VEscapeActive then
            RJR.VEscapeActive = false
            NoclipStop()
            local char = LocalPlayer.Character
            if char then
                pcall(SetCharNoclip, char, false)
                pcall(SetCollide)
            end
            local hum = GetHumanoid(LocalPlayer)
            if hum and hum.Health > 0 and not FleeActive then
                pcall(function() hum:ChangeState(Enum.HumanoidStateType.GettingUp) end)
            end
        end
    end

    GravityState.OnShutdown(StopEscape)

    task.spawn(function()
        while GravityState.ScriptAlive do
            task.wait(0.1)
            if not GravityState.ScriptAlive then
                StopEscape()
                break
            end
            if not AutoBountyArmed and not FleeActive and not HopActive() and not ManualHopRequested then
                StopEscape()
                continue
            end
            local hum = GetHumanoid(LocalPlayer)
            local hrp = GetHRP(LocalPlayer)
            local arena = hrp and hum and hum.Health > 0 and GetVArena(hrp)
            if not arena then
                StopEscape()
                continue
            end
            if not RJR.VEscapeActive then
                RJR.VEscapeActive = true
                StopTween()
                FlyStop()
                ClearFlightComponents()
                NoclipStart()
                pcall(function() hum:ChangeState(Enum.HumanoidStateType.Physics) end)
            end
            if not EscapeConn then
                EscapeConn = RunService.Heartbeat:Connect(function(dt)
                    if not GravityState.ScriptAlive then
                        StopEscape()
                        return
                    end
                    local root = GetHRP(LocalPlayer)
                    local liveHum = GetHumanoid(LocalPlayer)
                    local a, center = GetVArena(root)
                    if not a or not root then return end

                    if root.Anchored then pcall(function() root.Anchored = false end) end
                    if not root.CanTouch then pcall(function() root.CanTouch = true end) end
                    if liveHum then
                        if liveHum.PlatformStand then liveHum.PlatformStand = false end
                        if liveHum.Sit then liveHum.Sit = false end
                    end
                    for _, child in ipairs(root:GetChildren()) do
                        if (child:IsA("BodyVelocity") or child:IsA("BodyPosition") or child:IsA("BodyGyro"))
                            and not child.Name:find("AutoBounty", 1, true) then
                            pcall(function() child:Destroy() end)
                        end
                    end

                    local goal, eyePart = ResolvePortalEye(a, center)
                    local dir = goal - root.Position
                    local dist = dir.Magnitude
                    if dist > 0.5 then
                        local step = math.min(dist, ESCAPE_SPEED * math.min(dt or (1 / 60), 0.1))
                        root.CFrame = CFrame.new(root.Position + dir.Unit * step)
                    else
                        root.CFrame = CFrame.new(goal)
                    end
                    root.AssemblyLinearVelocity = Vector3.zero
                    root.AssemblyAngularVelocity = Vector3.zero

                    if dist <= 15 and eyePart and type(firetouchinterest) == "function" then
                        pcall(firetouchinterest, root, eyePart, 0)
                        pcall(firetouchinterest, root, eyePart, 1)
                    end
                end)
            end
        end
        StopEscape()
    end)
end)()

local function GetSkillUI()
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    local main = pg and pg:FindFirstChild("Main")
    return main and main:FindFirstChild("Skills")
end

function RJR.IsPortalFruit(tool)
    if tool and tool:IsA("Tool") and tool.ToolTip == "Blox Fruit" then
        if tool.Name:lower():find("portal", 1, true) then return true end
        local orig = tool:GetAttribute("OriginalName")
        if type(orig) == "string" and orig:lower():find("portal", 1, true) then return true end
    end
    local data = LocalPlayer:FindFirstChild("Data")
    local df = data and data:FindFirstChild("DevilFruit")
    if df and tostring(df.Value or ""):lower():find("portal", 1, true) then
        return true
    end
    return false
end

local function SkillList(weaponTip)
    -- Gravity F is a forced skill only while Gravity F mode is enabled (and not using Portal).
    -- Return a copy so the user's saved FruitSkills selection is never mutated.
    if weaponTip == "Blox Fruit" then
        local fruitTool = FindWeaponTool("Blox Fruit")
        local isPortal = RJR.IsPortalFruit(fruitTool)
        local selected = {}
        for _, key in ipairs(Settings.FruitSkills or {}) do
            local upperKey = string.upper(tostring(key))
            if not (isPortal and (upperKey == "C" or upperKey == "V")) then
                selected[#selected + 1] = key
            end
        end
        if GravityState.GravityFEnabled and not isPortal and not table.find(selected, "F") then
            selected[#selected + 1] = "F"
        end
        if Settings.V4Only[weaponTip] then
            local char = LocalPlayer.Character
            local v4 = char and char:FindFirstChild("RaceTransformed")
            if (not v4 or v4.Value ~= true) and (not GravityState.GravityFEnabled or isPortal) then
                return {}
            end
        end
        return selected
    end
    if Settings.V4Only[weaponTip] then
        local char = LocalPlayer.Character
        local v4 = char and char:FindFirstChild("RaceTransformed")
        if not v4 or v4.Value ~= true then return {} end
    end
    if weaponTip == "Melee" then return Settings.MeleeSkills or {} end
    if weaponTip == "Sword" then return Settings.SwordSkills or {} end
    if weaponTip == "Gun" then return Settings.GunSkills or {} end
    return {}
end

local DEFAULT_SKILL_HOLD = 0.1

local function HoldTime(weaponTip, key)
    local holds = Settings.Hold[weaponTip]
    if holds and tonumber(holds[key]) then
        return holds[key]
    end
    return DEFAULT_SKILL_HOLD
end

local function SkillFrameReady(frame)
    local cd = frame:FindFirstChild("Cooldown")
    if not cd or not cd.Visible then return true end
    -- The HUD animates cooldown width; comparing exact UDim2 values misses ready skills.
    return cd.AbsoluteSize.X <= 1 or (cd.Size.X.Scale <= 0 and cd.Size.X.Offset <= 1)
end

local function FindSkillHolder(ui, tool)
    local holder = ui:FindFirstChild(tool.Name, true)
    if holder then return holder end
    local char = LocalPlayer.Character
    local backpack = LocalPlayer:FindFirstChild("Backpack")
    local loose = nil
    for _, child in ipairs(ui:GetChildren()) do
        local name = child.Name
        local item = (char and char:FindFirstChild(name))
            or (backpack and backpack:FindFirstChild(name))
        if item and item:IsA("Tool") and item.ToolTip == tool.ToolTip then
            return child
        end
        if not loose and #name >= 4
            and (string.find(tool.Name, name, 1, true) or string.find(name, tool.Name, 1, true)) then
            loose = child
        end
    end
    return loose
end

local TransformGuard = { Gap = 12, Last = { } }

local function CollectReadySkills(weaponTip, tool)
    if not tool then return nil end
    local ui = GetSkillUI()
    if not ui then return nil end
    local holder = FindSkillHolder(ui, tool)
    if not holder then return "prep" end
    local ready = {}
    local now = tick()
    for _, key in ipairs(SkillList(weaponTip)) do
        local frame = holder:FindFirstChild(key)
        if frame and frame:IsA("GuiObject") then
            local title = frame:FindFirstChild("Title")
            local titleText = title and title.Text
            local isTransform = (type(titleText) == "string" and string.find(titleText, "Transformation"))
                or string.find(frame.Name, "Transformation")
            local gapOk = true
            if isTransform then
                local lastAt = TransformGuard.Last[weaponTip .. key]
                gapOk = lastAt == nil or (now - lastAt) >= TransformGuard.Gap
            end
            if gapOk and SkillFrameReady(frame) then
                if isTransform then TransformGuard.Last[weaponTip .. key] = now end
                table.insert(ready, key)
            end
        end
    end
    return ready
end

local function SendSkillKey(key, hold)
    local code = Enum.KeyCode[string.upper(key)]
    if not code then return false end
    local pressed = pcall(function()
        VirtualInputManager:SendKeyEvent(true, code, false, game)
    end)
    if not pressed then return false end
    task.wait(math.clamp(tonumber(hold) or DEFAULT_SKILL_HOLD, 0.1, 1))
    -- Always release the key even if the character changes during the hold.
    pcall(function() VirtualInputManager:SendKeyEvent(false, code, false, game) end)
    return true
end

local SkillCastToken = 0
local LastSkillCastTime = 0

local function CastSkill(weaponTip, key, tool)
    if not AutoBountyArmed or ManualHopRequested or not table.find(SkillList(weaponTip), key) then return false end
    local root = CurrentTargetRoot
    if not root or not root.Parent then return false end
    local hold = HoldTime(weaponTip, key)
    SkillCastToken += 1
    local token = SkillCastToken
    LastSkillCastTime = tick()
    LockWeapon("skill", hold + 0.12)
    Aim.Part = root
    Aim.Pos = root.CFrame
    Aim.Position = root.Position
    if GravityState.IsMobile then
        -- Native Mobile/iOS aim: orient character + camera directly at target so Blox Fruits' own
        -- mobile center-screen raycast hits CurrentTargetRoot without any metatable/ModuleScript hook.
        pcall(function()
            local myRoot = GetHRP(LocalPlayer)
            local targetPos = root.Position
            if myRoot and (targetPos - myRoot.Position).Magnitude > 0.5 then
                myRoot.CFrame = CFrame.lookAt(myRoot.Position, Vector3.new(targetPos.X, myRoot.Position.Y, targetPos.Z))
            end
            local cam = Workspace.CurrentCamera
            if cam and (targetPos - cam.CFrame.Position).Magnitude > 0.5 then
                cam.CFrame = CFrame.lookAt(cam.CFrame.Position, targetPos)
            end
        end)
    else
        InstallAimHooks()
    end
    local ok = SendSkillKey(key, hold)
    task.delay(0.35, function()
        if SkillCastToken == token then
            Aim.Pos = nil
            Aim.Part = nil
        end
    end)
    return ok
end

local SkillRotation = { Index = 0 }

local function NextOrderedSkill()
    local order = Settings.UseSkillCombo and Settings.SkillOrder or {}
    if type(order) ~= "table" then order = {} else order = table.clone(order) end
    if #order == 0 then
        -- No custom order means keep rotating through every skill selected in the skill chips.
        order = {}
        local fallback = {
            {"Melee", Settings.MeleeSkills}, {"Sword", Settings.SwordSkills},
            {"Blox Fruit", Settings.FruitSkills}, {"Gun", Settings.GunSkills}
        }
        for _, group in ipairs(fallback) do
            if type(group[2]) == "table" then
                for _, key in ipairs(group[2]) do order[#order + 1] = group[1] .. ":" .. tostring(key) end
            end
        end
    end
    -- Even with a custom combo enabled, Gravity F mode always adds Fruit F (when not using Portal).
    -- This is temporary runtime state; it does not alter or save the user's combo.
    if GravityState.GravityFEnabled and not RJR.IsPortalFruit(FindWeaponTool("Blox Fruit")) then
        local hasGravityF = false
        for _, entry in ipairs(order) do
            if tostring(entry):match("^Blox Fruit:[Ff]$") then
                hasGravityF = true
                break
            end
        end
        if not hasGravityF then
            order[#order + 1] = "Blox Fruit:F"
        end
    end
    if #order == 0 then return nil end
    for offset = 1, #order do
        local index = (SkillRotation.Index + offset - 1) % #order + 1
        local weaponTip, key = tostring(order[index]):match("^(.-):([%a])$")
        key = key and string.upper(key) or nil
        if weaponTip and key and table.find(SkillList(weaponTip), key) then
            local tool = FindWeaponTool(weaponTip)
            if tool then return weaponTip, key, tool, index end
        end
    end
    return nil
end

local function AutoSkillStep()
    if Settings.InfRange or FleeActive or RJR.VEscapeActive or RJR.PortalTPActive or HopActive() then return end
    -- The Gravity F teleport/cast sequence owns the tool and input until it finishes.
    -- Pause the normal rotation briefly rather than interrupting its F cast.
    if GravityState.GravityFEnabled and GravityState.FSequenceRunning then return end
    local root = CurrentTargetRoot
    local myRoot = GetHRP(LocalPlayer)
    if not root or not root.Parent or not myRoot then return end
    local attackRange = GravityState.GravityFEnabled and 240 or 120
    if (root.Position - myRoot.Position).Magnitude > attackRange then return end

    local targetPlayer = CurrentTarget
    local weaponTip, key, tool, orderIndex = NextOrderedSkill()
    if not weaponTip or not tool then return end

    LockWeapon("skill-prep", 0.4)
    if not EquipTool(tool) then
        if not Settings.UseSkillCombo or #Settings.SkillOrder == 0 then SkillRotation.Index = orderIndex end
        return
    end

    local ready = CollectReadySkills(weaponTip, tool)
    local tries = 0
    while ready == "prep" and tries < 4 do
        task.wait(0.05)
        ready = CollectReadySkills(weaponTip, tool)
        tries += 1
    end
    if ready == "prep" or not ready or not table.find(ready, key) then
        if not Settings.UseSkillCombo or #Settings.SkillOrder == 0 then SkillRotation.Index = orderIndex end
        return
    end
    if not AutoBountyArmed or ManualHopRequested or CurrentTarget ~= targetPlayer
        or not CurrentTargetRoot or not CurrentTargetRoot.Parent then return end
    if CastSkill(weaponTip, key, tool) then SkillRotation.Index = orderIndex end
end

local function StartSkillLoop()
    if SkillLoopThread then return end
    SkillLoopThread = task.spawn(function()
        while GravityState.ScriptAlive do
            if AutoBountyArmed and not ManualHopRequested then
                SafeCall(AutoSkillStep)
            end
            task.wait(0.1)
        end
        SkillLoopThread = nil
    end)
end

task.spawn(function()
    while GravityState.ScriptAlive do
        task.wait(0.5)
        if not GravityState.ScriptAlive then break end
        if GravityState.GravityFEnabled then
            Settings.HoldWeapon = "Blox Fruit"
        end
        if AutoBountyArmed and not Settings.InfRange and tick() >= HoldWeaponReadyAt
            and not IsWeaponLocked()
            and (tick() - LastSkillCastTime) > 1.5 then
            local char = LocalPlayer.Character
            if char then
                local equipped = char:FindFirstChildOfClass("Tool")
                if not equipped or equipped.ToolTip ~= Settings.HoldWeapon then
                    local tool = FindWeaponTool(Settings.HoldWeapon)
                    if tool then
                        SafeCall(EquipTool, tool)
                    end
                end
            end
        end
    end
end)

--// AUTO PORTAL GATEWAY (ported from Auto_Bounty_SylPhin (6).txt)
;(function()
    local GuiService = game:GetService("GuiService")
    local Localizer = nil
    local LocalizerTried = false
    local function EnsureLocalizer()
        -- Never require game ModuleScripts on iOS/Mobile; lazy-load on PC only when AutoPortal actually opens a menu.
        if LocalizerTried or GravityState.IsMobile then return Localizer end
        LocalizerTried = true
        pcall(function()
            local locFolder = ReplicatedStorage:FindFirstChild("Localization")
            local autoLoc = locFolder and locFolder:FindFirstChild("AutoLocalizer")
            if autoLoc then
                Localizer = require(autoLoc)
            end
        end)
        return Localizer
    end

    local AutoPortalConfig = {
        MinDistance = 1200,
        MinSaveDistance = 500,
        Cooldown = 15,      -- Cooldown after a successful teleport
        FailCooldown = 4,   -- Retry delay when Portal skill C is still on cooldown
        SkillHold = 0.25,
        MenuWait = 2.5,
        TeleportWait = 2.0, -- Wait up to two seconds for the teleport to finish before resuming movement
    }

    local GatewaysByWorld = {
        World1 = {
            ["Starter Island"] = Vector3.new(1071, 16, 1426),
            ["Jungle"] = Vector3.new(-1612, 36, 149),
            ["Pirate Village"] = Vector3.new(-1181, 4, 3803),
            ["Desert"] = Vector3.new(944, 20, 4373),
            ["Middle Town"] = Vector3.new(-655, 7, 1436),
            ["Frozen Village"] = Vector3.new(1347, 104, -1319),
            ["Marine Fortress"] = Vector3.new(-4800, 20, 4300),
            ["Skylands"] = Vector3.new(-4607, 872, -1667),
            ["Prison"] = Vector3.new(4875, 5, 734),
            ["Colosseum"] = Vector3.new(-1427, 7, -2792),
            ["Magma Village"] = Vector3.new(-5247, 12, 8504),
            ["Underwater City"] = Vector3.new(61163, 11, 1819),
            ["Fountain City"] = Vector3.new(5127, 59, 4105),
        },
        World2 = {
            ["Haunted Ship"] = Vector3.new(943, 125, 32887),
            ["Dark Arena"] = Vector3.new(3940, 13, -3489),
            ["Docks 2"] = Vector3.new(-28, 39, 2701),
            ["Skull"] = Vector3.new(-2965, 115, -9972),
            ["Doghouse"] = Vector3.new(-1984, 125, -98),
            ["Lava"] = Vector3.new(-5224, 174, -5553),
            ["Raid"] = Vector3.new(-6484, 85, -4872),
            ["Snow"] = Vector3.new(1216, 429, -4652),
            ["Colosseum"] = Vector3.new(-1826, 44, 1624),
            ["Graveyard"] = Vector3.new(-5709, 126, -788),
            ["Lab"] = Vector3.new(-5560, 224, -5895),
            ["Mansion"] = Vector3.new(-510, 334, 595),
            ["Docks 4"] = Vector3.new(-5798, 6, -5008),
            ["Remote"] = Vector3.new(4780, 8, 2898),
            ["Docks 1"] = Vector3.new(-934, 9, 1803),
            ["Winter Castle"] = Vector3.new(5560, 28, -6372),
            ["Cafe"] = Vector3.new(-375, 73, 366),
            ["Docks 3"] = Vector3.new(-1956, 6, -2612),
        },
        World3 = {
            ["Ice Cream Land"] = Vector3.new(-914, 59, -10876),
            ["Hydra Town"] = Vector3.new(5293, 1005, 375),
            ["Sea Castle"] = Vector3.new(-5498, 313, -2883),
            ["Tiki Outpost"] = Vector3.new(-16453, 527, 421),
            ["Turtle Mansion"] = Vector3.new(-12534, 331, -7834),
            ["Great Tree"] = Vector3.new(4360, 565, -6146),
            ["Turtle Mountain"] = Vector3.new(-12843, 844, -10703),
            ["Haunted Castle"] = Vector3.new(-9502, 142, 5545),
            ["Port"] = Vector3.new(-331, 20, 5557),
            ["Peanut Land"] = Vector3.new(-2021, 9, -9957),
            ["Turtle Entrance"] = Vector3.new(-10146, 331, -8325),
            ["Hydra Arena"] = Vector3.new(5010, 173, -2004),
            ["Chocolate Land"] = Vector3.new(365, 126, -12713),
            ["Cake Land"] = Vector3.new(-2115, 70, -12119),
            ["Turtle Center"] = Vector3.new(-12024, 331, -9170),
        }
    }

    local PortalNextTry = 0
    local PortalBusy = false

    local function GetCurrentGateways()
        if game.PlaceId == 2753915549 or game.PlaceId == 85211729168715 then
            return GatewaysByWorld.World1
        elseif game.PlaceId == 4442272183 or game.PlaceId == 79091703265657 then
            return GatewaysByWorld.World2
        elseif game.PlaceId == 7449423635 or game.PlaceId == 100117331123089 then
            return GatewaysByWorld.World3
        end
        return nil
    end

    local function GetNearestGateway(targetPosition)
        local gateways = GetCurrentGateways()
        if not gateways then return nil, math.huge end

        local nearestName = nil
        local nearestDistance = math.huge

        for name, position in pairs(gateways) do
            local distance = (position - targetPosition).Magnitude
            if distance < nearestDistance then
                nearestDistance = distance
                nearestName = name
            end
        end

        return nearestName, nearestDistance
    end

    local function NormalizeGatewayText(value)
        value = tostring(value or ""):lower()
        value = value:gsub("<.->", "")
        value = value:gsub("[%c]", " ")
        value = value:gsub("%s+", " ")
        value = value:match("^%s*(.-)%s*$") or ""
        return value
    end

    local function MatchesDestination(object, expected)
        if NormalizeGatewayText(object.Text) == expected or NormalizeGatewayText(object.Name) == expected then
            return true
        end
        local loc = EnsureLocalizer()
        if loc and loc.getSource then
            local ok, src = pcall(loc.getSource, object)
            if ok and type(src) == "string" and NormalizeGatewayText(src) == expected then
                return true
            end
        end
        return false
    end

    local function IsGuiVisible(object)
        local current = object
        while current do
            if current:IsA("GuiObject") and not current.Visible then
                return false
            end
            if (current:IsA("ScreenGui") or current:IsA("BillboardGui") or current:IsA("SurfaceGui"))
                and not current.Enabled then
                return false
            end
            current = current.Parent
        end
        return true
    end

    local function FindGatewayLabel(destination)
        local expected = NormalizeGatewayText(destination)
        local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
        if not playerGui then return nil end

        local found = nil
        pcall(function()
            for _, object in ipairs(playerGui:GetDescendants()) do
                if (object:IsA("TextLabel") or object:IsA("TextButton"))
                    and MatchesDestination(object, expected)
                    and IsGuiVisible(object) then

                    local clickable = object
                    local parent = object.Parent
                    while parent and parent ~= playerGui do
                        if parent:IsA("TextButton") or parent:IsA("ImageButton") then
                            clickable = parent
                            break
                        end
                        parent = parent.Parent
                    end

                    found = clickable
                    return
                end
            end
        end)

        return found
    end

    local function ClickGatewayLabel(button)
        if not button or not button:IsA("GuiObject") or not IsGuiVisible(button) then
            return false
        end

        local scroller = button:FindFirstAncestorOfClass("ScrollingFrame")
        if scroller then
            pcall(function()
                local relY = button.AbsolutePosition.Y - scroller.AbsolutePosition.Y + scroller.CanvasPosition.Y
                scroller.CanvasPosition = Vector2.new(scroller.CanvasPosition.X, math.max(0, relY - 20))
            end)
            task.wait(0.05)
        end

        if type(firesignal) == "function" then
            pcall(firesignal, button.MouseButton1Click)
            pcall(firesignal, button.Activated)
        end
        if not GravityState.IsMobile and type(getconnections) == "function" and IsGuiVisible(button) then
            pcall(function()
                for _, conn in ipairs(getconnections(button.MouseButton1Click)) do conn:Fire() end
                for _, conn in ipairs(getconnections(button.Activated)) do conn:Fire() end
            end)
        end

        -- Send a mouse click only if the menu remains open after signal dispatch.
        task.wait(0.05)
        if IsGuiVisible(button) then
            local position = button.AbsolutePosition
            local size = button.AbsoluteSize
            if size.X > 0 and size.Y > 0 then
                local inset = GuiService:GetGuiInset()
                local x = position.X + size.X / 2 + inset.X
                local y = position.Y + size.Y / 2 + inset.Y

                VirtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 1)
                task.wait(0.06)
                VirtualInputManager:SendMouseButtonEvent(x, y, 0, false, game, 1)
            end
        end

        return true
    end

    local function FindPortalFruit()
        local character = LocalPlayer.Character
        local backpack = LocalPlayer:FindFirstChild("Backpack")

        for _, container in ipairs({ character, backpack }) do
            if container then
                for _, item in ipairs(container:GetChildren()) do
                    if item:IsA("Tool")
                        and item.ToolTip == "Blox Fruit"
                        and RJR.IsPortalFruit(item) then
                        local level = item:FindFirstChild("Level")
                        if not level or level.Value >= 200 then
                            return item
                        end
                    end
                end
            end
        end

        return nil
    end

    local function IsPortalCKnownOnCooldown(portalTool)
        local ui = GetSkillUI()
        if not ui or not portalTool then return false end
        local holder = FindSkillHolder(ui, portalTool)
        if not holder then return false end
        local cFrame = holder:FindFirstChild("C")
        if not cFrame or not cFrame:IsA("GuiObject") then return false end
        return not SkillFrameReady(cFrame)
    end

    local function AutoPortalStep()
        if not GravityState.ScriptAlive or not Settings.AutoPortal then return end
        if PortalBusy or RJR.PortalTPActive or not AutoBountyArmed or ManualHopRequested or Settings.InfRange then return end
        if FleeActive or RJR.VEscapeActive or GravityState.TeleportAttemptBusy or GravityState.FSequenceRunning or HopActive() then return end
        if tick() < PortalNextTry or tick() - LastSkillCastTime < 0.5 then return end

        local targetRoot = CurrentTargetRoot
        local myRoot = GetHRP(LocalPlayer)
        if not targetRoot or not targetRoot.Parent or not myRoot then return end

        local distance = (targetRoot.Position - myRoot.Position).Magnitude
        if distance < AutoPortalConfig.MinDistance then return end

        local destination, nearestDist = GetNearestGateway(targetRoot.Position)
        if not destination or nearestDist >= (distance - AutoPortalConfig.MinSaveDistance) then
            return
        end

        local portalTool = FindPortalFruit()
        if not portalTool then return end
        if IsPortalCKnownOnCooldown(portalTool) then
            PortalNextTry = tick() + 1.5
            return
        end

        PortalBusy = true
        RJR.PortalTPActive = true
        LockWeapon("portal-tp", AutoPortalConfig.MenuWait + AutoPortalConfig.TeleportWait + 1)
        StopTween()
        NoclipStop()
        SetCollide()
        local myHum = GetHumanoid(LocalPlayer)
        if myHum and myHum.Health > 0 then
            pcall(function() myHum:ChangeState(Enum.HumanoidStateType.GettingUp) end)
        end

        -- Hold the character steady without anchoring it, so the Portal skill can still cast.
        local holdConn = RunService.Heartbeat:Connect(function()
            local root = GetHRP(LocalPlayer)
            local hum = GetHumanoid(LocalPlayer)
            if root then
                StopTween()
                root.AssemblyLinearVelocity = Vector3.zero
                root.AssemblyAngularVelocity = Vector3.zero
            end
            if hum then
                hum:Move(Vector3.zero)
            end
        end)

        local warped = false
        local success, err = pcall(function()
            if not EquipTool(portalTool) then
                error("Cannot equip Portal")
            end

            task.wait(0.25)
            if IsPortalCKnownOnCooldown(portalTool) then
                error("Portal C is on cooldown")
            end
            SendSkillKey("C", AutoPortalConfig.SkillHold)

            local label = nil
            local deadline = tick() + AutoPortalConfig.MenuWait
            while GravityState.ScriptAlive and not FleeActive and not RJR.VEscapeActive and tick() < deadline do
                label = FindGatewayLabel(destination)
                if label then break end
                task.wait(0.2)
            end

            if not label then
                error("Portal menu did not open or destination was not found: " .. destination)
            end

            local liveRoot = GetHRP(LocalPlayer)
            local beforePos = liveRoot and liveRoot.Position or myRoot.Position
            if not ClickGatewayLabel(label) then
                error("Could not select Portal destination: " .. destination)
            end

            -- Wait for the character to finish teleporting before resuming movement.
            local tpDeadline = tick() + AutoPortalConfig.TeleportWait
            local nudged = false
            while GravityState.ScriptAlive and not FleeActive and not RJR.VEscapeActive and tick() < tpDeadline do
                local root = GetHRP(LocalPlayer)
                if not root then
                    break
                end
                if (root.Position - beforePos).Magnitude > 250 then
                    warped = true
                    break
                end
                -- Nudge forward slightly in case the Portal gateway ring opened directly in front.
                if not nudged and tick() - (tpDeadline - AutoPortalConfig.TeleportWait) > 0.35 then
                    nudged = true
                    root.CFrame = root.CFrame * CFrame.new(0, 0, -3)
                end
                task.wait(0.1)
            end
        end)

        if holdConn then
            holdConn:Disconnect()
        end

        if not success then
            warn("[AutoPortal] " .. tostring(err))
        end

        if success and warped then
            RJR.LastTeleportAt = tick()
            ChaseSample = nil
            StopTween()
        end
        PortalNextTry = tick() + ((success and warped) and AutoPortalConfig.Cooldown or AutoPortalConfig.FailCooldown)
        WeaponLockUntil = tick()
        RJR.PortalTPActive = false
        PortalBusy = false
    end

    task.spawn(function()
        while GravityState.ScriptAlive and task.wait(0.4) do
            if GravityState.ScriptAlive and Settings.AutoPortal then
                SafeCall(AutoPortalStep)
            end
        end
    end)
end)()

;(function()
local AttackState = {
    FoundRemote = nil,
    FoundRemoteId = nil
}

task.spawn(function()
    local folders = {
        ReplicatedStorage:FindFirstChild("Util"),
        ReplicatedStorage:FindFirstChild("Common"),
        ReplicatedStorage:FindFirstChild("Remotes"),
        ReplicatedStorage:FindFirstChild("Assets"),
        ReplicatedStorage:FindFirstChild("FX")
    }
    local function checkChild(child)
        if child:IsA("RemoteEvent") and child:GetAttribute("Id") then
            AttackState.FoundRemoteId = child:GetAttribute("Id")
            AttackState.FoundRemote = child
        end
    end
    for _, folder in ipairs(folders) do
        if folder then
            for _, child in ipairs(folder:GetChildren()) do checkChild(child) end
            GravityState.Track(folder.ChildAdded:Connect(checkChild))
        end
    end
end)

-- Keep submitted hit candidates within normal melee range to avoid invalidating the hit batch.
local M1_RANGE = 65

local function AddAttackTarget(list, seen, model, myPos, ignoreRange)
    if not model or seen[model] then return end
    local root = model:FindFirstChild("HumanoidRootPart")
    if not root then return end
    if not ignoreRange and (root.Position - myPos).Magnitude > M1_RANGE then return end
    local hum = model:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then return end
    seen[model] = true
    list[#list + 1] = { Model = model, Root = root, Head = model:FindFirstChild("Head") or root }
end

local function GetAttackTargets()
    local myRoot = GetHRP(LocalPlayer)
    if not myRoot then return {} end
    local myPos = myRoot.Position
    local myChar = LocalPlayer.Character
    local targets, seen = {}, {}
    if CurrentTargetRoot and CurrentTargetRoot.Parent then
        AddAttackTarget(targets, seen, CurrentTarget and CurrentTarget.Character, myPos,
            GravityState.GravityFEnabled)
    end
    if GravityState.GravityFEnabled then
        -- Instant TP mode: include every living player character, not just the
        -- current chase target or players inside the ordinary M1 range.
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and plr.Character then
                AddAttackTarget(targets, seen, plr.Character, myPos, true)
            end
        end
    end
    local characters = Workspace:FindFirstChild("Characters")
    if characters then
        for _, model in ipairs(characters:GetChildren()) do
            if model ~= myChar then
                AddAttackTarget(targets, seen, model, myPos)
            end
        end
    end
    local enemies = Workspace:FindFirstChild("Enemies")
    if enemies then
        for _, model in ipairs(enemies:GetChildren()) do
            if model ~= myChar then
                AddAttackTarget(targets, seen, model, myPos)
            end
        end
    end
    return targets
end

local function PerformFastAttack()
    local char = LocalPlayer.Character
    if not char then return end
    if not (char:FindFirstChildOfClass("Tool") or char:FindFirstChild("EquippedWeapon")) then return end
    local targets = GetAttackTargets()
    if #targets == 0 then return end
    if not AttackState.AttackRemote then
        AttackState.AttackRemote = Net:WaitForChild("RE/RegisterAttack")
        AttackState.HitRemote = Net:WaitForChild("RE/RegisterHit")
        AttackState.Seed = Net:FindFirstChild("seed")
    end
    local mainTarget = targets[1]
    local hitList = {}
    for _, target in ipairs(targets) do
        table.insert(hitList, { target.Model, target.Root })
    end
    pcall(function()
        AttackState.AttackRemote:FireServer(0)
        AttackState.HitRemote:FireServer(mainTarget.Head, hitList)
    end)
    if AttackState.FoundRemote and AttackState.FoundRemoteId then
        pcall(function()
            local seedValue = AttackState.Seed and AttackState.Seed:InvokeServer() or 1
            local encryptedId = bit32.bxor(AttackState.FoundRemoteId + 909090, seedValue * 2)
            local rawName = "RE/RegisterHit"
            local timestamp = math.floor(Workspace:GetServerTimeNow() / 10 % 10) + 1
            local encryptedName = string.gsub(rawName, ".", function(c)
                return string.char(bit32.bxor(string.byte(c), timestamp))
            end)
            AttackState.FoundRemote:FireServer(encryptedName, encryptedId, mainTarget.Head, hitList)
        end)
    end
end

task.spawn(function()
    while GravityState.ScriptAlive do
        if not Settings.FastAttack or (AutoBountyArmed and Settings.InfRange) then
            task.wait(0.2)
            continue
        end
        local startTime = tick()
        SafeCall(PerformFastAttack)
        local elapsed = tick() - startTime
        task.wait(math.max(0.05 - elapsed, 0.001))
    end
end)

local function GetPlayerFruit()
    local char = LocalPlayer.Character
    if char then
        for _, tool in ipairs(char:GetChildren()) do
            if tool:IsA("Tool") and tool.ToolTip == "Blox Fruit" then
                return tool
            end
        end
    end
    local backpack = LocalPlayer:FindFirstChild("Backpack")
    if backpack then
        for _, tool in ipairs(backpack:GetChildren()) do
            if tool:IsA("Tool") and tool.ToolTip == "Blox Fruit" then
                return tool
            end
        end
    end
    return nil
end

local function GetMaxCombo(tool)
    if not tool then return 5 end
    local n = tool:GetAttribute("OriginalName") or tool.Name
    if n == "T-Rex-T-Rex" then return 4 end
    if n == "Blade-Blade" then return 2 end
    if n == "Pain-Pain" then return 4 end
    if n == "Control-Control" then return 4 end
    if n == "Gas-Gas" then return 5 end
    if n == "Dragon-Dragon" then
        local char = LocalPlayer.Character
        return (char and char:FindFirstChild("DragonHybrid")) and 5 or 3
    end
    return 5
end

task.spawn(function()
    while GravityState.ScriptAlive do
        if not Settings.FruitM1 or (AutoBountyArmed and Settings.InfRange) then
            task.wait(0.3)
            continue
        end
        task.wait(0.1)
        if not GravityState.ScriptAlive or not Settings.FruitM1 or (AutoBountyArmed and Settings.InfRange) then continue end
        local fruit = GetPlayerFruit()
        local remote = fruit and fruit:FindFirstChild("LeftClickRemote")
        if not remote then continue end
        local myRoot = GetHRP(LocalPlayer)
        if not myRoot then continue end
        local myPos = myRoot.Position
        local myChar = LocalPlayer.Character
        local function hit(model, ignoreRange)
            if not model or model == myChar then return end
            local root = model:FindFirstChild("HumanoidRootPart")
            if not root then return end
            local offset = root.Position - myPos
            local mag = offset.Magnitude
            if not ignoreRange and mag > M1_RANGE then return end
            local hum = model:FindFirstChildOfClass("Humanoid")
            if not hum or hum.Health <= 0 then return end
            local dir = mag > 0 and (offset / mag) or Vector3.new(0, 0, -1)
            pcall(function()
                remote:FireServer(Vector3.new(dir.X, dir.Y, dir.Z), 1, true)
            end)
        end
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer then hit(plr.Character, GravityState.GravityFEnabled) end
        end
        local enemies = Workspace:FindFirstChild("Enemies")
        if enemies then
            for _, npc in ipairs(enemies:GetChildren()) do hit(npc) end
        end
    end
end)

task.spawn(function()
    while GravityState.ScriptAlive do
        if not Settings.VoidFruitM1 or (AutoBountyArmed and Settings.InfRange) then
            task.wait(0.3)
            continue
        end
        task.wait(0.1)
        if not GravityState.ScriptAlive or not Settings.VoidFruitM1 or (AutoBountyArmed and Settings.InfRange) then continue end
        local fruit = GetPlayerFruit()
        local remote = fruit and fruit:FindFirstChild("LeftClickRemote")
        if not remote then continue end
        local maxCombo = GetMaxCombo(fruit)
        pcall(function()
            remote:FireServer(Vector3.new(9e30, 9e30, 9e30), maxCombo, true)
        end)
    end
end)

local Dragon = {
    Ready = false,
    ShootFunc = nil,
    Index = nil,
    Limbs = {
        "Head", "UpperTorso", "LowerTorso",
        "LeftUpperArm", "RightUpperArm", "LeftLowerArm", "RightLowerArm",
        "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg",
        "HumanoidRootPart"
    }
}

local function InitDragon()
    if Dragon.Ready or GravityState.IsMobile then return end
    if type(debug) ~= "table" or type(debug.getupvalues) ~= "function" then return end
    local isCClosureFn = type(iscclosure) == "function" and iscclosure or nil
    local function canInspect(fn)
        if type(fn) ~= "function" then return false end
        if isCClosureFn then
            local okC, isC = pcall(isCClosureFn, fn)
            if okC and isC == true then return false end
        end
        return true
    end
    local ok = pcall(function()
        local controller = require(ReplicatedStorage:WaitForChild("Controllers"):WaitForChild("CombatController"))
        if not canInspect(controller and controller.Attack) then return end
        local okOuter, outerList = pcall(debug.getupvalues, controller.Attack)
        if not okOuter or type(outerList) ~= "table" then return end
        for _, value in pairs(outerList) do
            if canInspect(value) then
                local okInner, innerList = pcall(debug.getupvalues, value)
                if okInner and type(innerList) == "table" then
                    for i, upvalue in pairs(innerList) do
                        if upvalue == 727595 then
                            Dragon.ShootFunc = value
                            Dragon.Index = { u25 = i - 3, u21 = i - 2, u24 = i - 1, u20 = i, u22 = i + 1, u23 = i + 2, u26 = i + 3 }
                            break
                        end
                    end
                end
                if Dragon.ShootFunc then break end
            end
        end
    end)
    if ok and Dragon.ShootFunc then
        Dragon.Ready = true
    end
end

local function FireDragonShot(pos, hit)
    if not Dragon.ShootFunc or not Dragon.Index then return end
    if not Dragon.Validator2 then
        local remotes = ReplicatedStorage:FindFirstChild("Remotes")
        Dragon.Validator2 = remotes and remotes:FindFirstChild("Validator2") or ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Validator2")
    end
    if not Dragon.ShootRemote then
        Dragon.ShootRemote = Net:FindFirstChild("RE/ShootGunEvent") or Net:WaitForChild("RE/ShootGunEvent")
    end
    local idx = Dragon.Index
    local u20 = debug.getupvalue(Dragon.ShootFunc, idx.u20)
    local u21 = debug.getupvalue(Dragon.ShootFunc, idx.u21)
    local u22 = debug.getupvalue(Dragon.ShootFunc, idx.u22)
    local u23 = debug.getupvalue(Dragon.ShootFunc, idx.u23)
    local u24 = debug.getupvalue(Dragon.ShootFunc, idx.u24)
    local u25 = debug.getupvalue(Dragon.ShootFunc, idx.u25)
    local u26 = debug.getupvalue(Dragon.ShootFunc, idx.u26)
    local u79 = u25 * u21
    local u80 = (u24 * u21 + u25 * u20) % u22
    u80 = (u80 * u22 + u79) % u23
    u24 = math.floor(u80 / u22)
    u25 = u80 - u24 * u22
    u26 += 1
    debug.setupvalue(Dragon.ShootFunc, idx.u24, u24)
    debug.setupvalue(Dragon.ShootFunc, idx.u25, u25)
    debug.setupvalue(Dragon.ShootFunc, idx.u26, u26)
    Dragon.Validator2:FireServer(math.floor(u80 / u23 * 16777215), u26)
    Dragon.ShootRemote:FireServer(pos, { hit })
end

task.spawn(function()
    while GravityState.ScriptAlive and not Dragon.Ready do
        if not Settings.Dragonstorm then
            task.wait(1)
            continue
        end
        InitDragon()
        task.wait(1)
    end
    while GravityState.ScriptAlive do
        if not Settings.Dragonstorm or ManualHopRequested or (AutoBountyArmed and Settings.InfRange) then
            task.wait(0.25)
            continue
        end
        task.wait()
        if not GravityState.ScriptAlive or ManualHopRequested or not Settings.Dragonstorm or (AutoBountyArmed and Settings.InfRange) or IsWeaponLocked() then continue end
        local char = LocalPlayer.Character
        local tool = char and char:FindFirstChildOfClass("Tool")
        local rawToolName = tool and (tool:GetAttribute("OriginalName") or tool.Name) or ""
        if not tool or (rawToolName ~= "Dragonstorm" and not string.lower(rawToolName):find("bão rồng", 1, true)) then
            task.wait(0.1)
            continue
        end
        local targetRoot = CurrentTargetRoot
        local myRoot = GetHRP(LocalPlayer)
        if not targetRoot or not targetRoot.Parent or not myRoot then
            task.wait(0.08)
            continue
        end
        if (targetRoot.Position - myRoot.Position).Magnitude > 450 then
            task.wait(0.08)
            continue
        end
        FireDragonShot(targetRoot.Position, targetRoot)
    end
end)
end)()

-- Inf Range mode (DH Z from dragonheart.txt). State lives on Stay to avoid new chunk-level locals.
;(function() -- own register frame: the main chunk is at Luau's 200-local limit
    local Inf = {}
    Stay.InfRange = Inf

    local LIFT = Vector3.new(0, 400, 0)
    local EMPTY_BEFORE_HOP = 4
    local LOCK_LEAD = 0.5
    local CAST_DEADLINE = 20

    -- Dropdown labels from the UI (older saved labels kept so old configs still map).
    local MODES = {
        ["Both"] = "BOTH", ["DragonHeart"] = "DH", ["Electric Claw"] = "EC",
        ["Both (PC only)"] = "BOTH", ["Electric Claw (PC only)"] = "EC",
        ["DH Only"] = "DH", ["EC Only"] = "EC",
    }

    -- Mobile/iOS detection using standard public properties (avoids restricted RobloxScriptSecurity GetPlatform).
    function Stay.IsMobile()
        if GravityState.IsMobile then return true end
        local pg = LocalPlayer and LocalPlayer:FindFirstChild("PlayerGui")
        if pg and pg:FindFirstChild("TouchGui") then
            GravityState.IsMobile = true
            return true
        end
        local uis = game:GetService("UserInputService")
        if uis.TouchEnabled and not uis.KeyboardEnabled then
            GravityState.IsMobile = true
            return true
        end
        return false
    end
    local DHZ, emptySince, anchorChar, anchorPos = nil, nil, nil, nil
    local hasEnemy = false
    local lockConns = {}
    local loadBackoffUntil = {}
    local lastMissingWarnAt = 0

    local function normToolKey(s)
        return string.lower(tostring(s or "")):gsub("[%s_%-]", "")
    end

    local VI_TOOL_ALIASES = {
        dragonheart = { "trái tim rồng", "tráitimrồng", "traitimrong", "tâm rồng", "tâmrồng", "tamrong" },
        dragonstorm = { "bão rồng", "bãorồng", "baorong", "súng bão rồng" },
        electricclaw = { "vuốt điện", "vuốtđiện", "vuotdien" },
    }

    local EXPECTED_TIPS = {
        dragonheart = "Sword",
        dragonstorm = "Gun",
        electricclaw = "Melee",
    }

    local function isNamedTool(item, targetKey)
        if not item or not item:IsA("Tool") then return false end
        local expectedTip = EXPECTED_TIPS[targetKey]
        if expectedTip and item.ToolTip and item.ToolTip ~= "" and item.ToolTip ~= expectedTip then
            return false
        end
        if normToolKey(item.Name) == targetKey then return true end
        for _, attr in ipairs({ "OriginalName", "WeaponName", "ItemName", "RealName" }) do
            local v = item:GetAttribute(attr)
            if type(v) == "string" and normToolKey(v) == targetKey then
                return true
            end
        end
        local lowerName = string.lower(item.Name)
        local compactName = lowerName:gsub("[%s_%-]", "")
        local aliases = VI_TOOL_ALIASES[targetKey]
        if aliases then
            for _, alias in ipairs(aliases) do
                if lowerName == alias or compactName == alias or string.find(lowerName, alias, 1, true) then
                    return true
                end
            end
        end
        return false
    end

    local function findNamedTool(name)
        local key = normToolKey(name)
        local char = LocalPlayer.Character
        if char then
            local exact = char:FindFirstChild(name)
            if exact and exact:IsA("Tool") then return exact end
            for _, item in ipairs(char:GetChildren()) do
                if isNamedTool(item, key) then return item end
            end
        end
        local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
        if backpack then
            local exact = backpack:FindFirstChild(name)
            if exact and exact:IsA("Tool") then return exact end
            for _, item in ipairs(backpack:GetChildren()) do
                if isNamedTool(item, key) then return item end
            end
        end
        return nil
    end

    local function hasAnyHotbarTool()
        local char = LocalPlayer.Character
        if char and char:FindFirstChildOfClass("Tool") then return true end
        local bp = LocalPlayer:FindFirstChildOfClass("Backpack")
        return bp ~= nil and bp:FindFirstChildOfClass("Tool") ~= nil
    end

    -- Wait for post-spawn Backpack replication before ever checking/calling LoadItem,
    -- because CommF_:InvokeServer("LoadItem", name) is an equip/unequip TOGGLE in Blox Fruits!
    local function waitForHotbarReady(timeout, abortFn, foundFn)
        if foundFn and foundFn() then return true end
        local deadline = os.clock() + (timeout or 2.5)
        while os.clock() < deadline do
            if abortFn and abortFn() then return false end
            if foundFn and foundFn() then return true end
            if hasAnyHotbarTool() then
                local settleEnd = os.clock() + 0.2
                while os.clock() < settleEnd do
                    if abortFn and abortFn() then return false end
                    if foundFn and foundFn() then return true end
                    task.wait(0.02)
                end
                return true
            end
            task.wait(0.02)
        end
        return hasAnyHotbarTool()
    end

    local function safeLoadNamedTool(itemName, abortFn)
        local found = findNamedTool(itemName)
        if found then return found end
        waitForHotbarReady(2.5, abortFn, function() return findNamedTool(itemName) ~= nil end)
        if abortFn and abortFn() then return nil end
        found = findNamedTool(itemName)
        if found then return found end

        local key = normToolKey(itemName)
        local now = os.clock()
        if loadBackoffUntil[key] and now < loadBackoffUntil[key] then
            return nil
        end

        local remotes = ReplicatedStorage:FindFirstChild("Remotes")
        local comm = remotes and remotes:FindFirstChild("CommF_")
        if comm then
            pcall(comm.InvokeServer, comm, "LoadItem", itemName)
        end

        local appearEnd = os.clock() + 2.0
        while os.clock() < appearEnd do
            if abortFn and abortFn() then return nil end
            found = findNamedTool(itemName)
            if found then
                loadBackoffUntil[key] = 0
                return found
            end
            task.wait(0.05)
        end

        -- Item did not appear after 2s -> not owned or unavailable; back off 20s so LoadItem never toggle-loops.
        loadBackoffUntil[key] = os.clock() + 20.0
        return findNamedTool(itemName)
    end

    local function ready()
        return AutoBountyArmed and Settings.InfRange == true and not ManualHopRequested
            and not HopActive() and not Stay.Armed
    end
    local function aliveOn(char)
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        return char == LocalPlayer.Character and hum ~= nil and hum.Health > 0
            and char:FindFirstChild("HumanoidRootPart") ~= nil
    end
    local function anyEligible()
        for _, plr in ipairs(Players:GetPlayers()) do
            if EvaluateTarget(plr) then return true end
        end
        return false
    end

    -- Called by the main loop instead of single-target hunting.
    function Inf.Step()
        if CurrentTarget then ResetTarget() end
        if not aliveOn(LocalPlayer.Character) then
            emptySince, hasEnemy = nil, false
            return
        end
        hasEnemy = anyEligible()
        if hasEnemy then
            emptySince = nil
            if HopActive() and not Stay.Armed then
                HopPhase = "idle"
                HopInterruptedByDanger = false
            end
            return
        end
        emptySince = emptySince or tick()
        if tick() - emptySince < EMPTY_BEFORE_HOP then return end
        if not HopActive() and (IsBountyAtRisk() or tick() >= HopCooldownUntil) then
            DoServerHop()
        end
    end

    local function loadDHZ()
        local CONFIG = {
            Mode = "BOTH", Sword = "Dragonheart", Melee = "Electric Claw",
            EquipRetry = 0.14, EquipSettle = 0.14, PostDHSwapDelay = 0.12,
            ECChargeTime = 1.0, ECSpamInterval = 0.14, ECTimeout = 5.5,
            CooldownLag = 0.85, SettleTime = 0.16, HoldTime = 0.20,
            CastTimeout = 3.0, GuardTime = 0.6, HoldName = "FarmVelocity",
        }
        local player = LocalPlayer
        local genv = getgenv and getgenv() or _G
        if genv.ECZ then pcall(genv.ECZ.Destroy) end
        if genv.COMBO then pcall(genv.COMBO.Destroy) end
        if genv.DHZ then pcall(genv.DHZ.Destroy) end
        local DHZ = { Config = CONFIG }
        function DHZ.BeforeHold(_root, _hum) end
        function DHZ.AfterRelease(_root, _hum) end
        function DHZ.IsBlocked() return false end
        local session = 0
        local running, casting = false, false
        local castedThisRun, zHeld = false, false
        local spot = nil
        local holdConns, pausedMovers = {}, {}
        local holdForce, guardConn
        local lag, bestReply = CONFIG.CooldownLag, math.huge
        local function living()
            local char = player.Character
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            local root = char and char:FindFirstChild("HumanoidRootPart")
            if hum and root and hum.Health > 0 then return hum, root end
            return nil, nil
        end
        local function findTool(name)
            return findNamedTool(name)
        end
        local function ensureSword(mine)
            local startSess = mine or session
            return safeLoadNamedTool(CONFIG.Sword, function() return session ~= startSess end)
        end
        local function ensureMelee(mine)
            local melee = findTool(CONFIG.Melee)
            if melee then return melee end
            local startSess = mine or session
            waitForHotbarReady(2.0, function() return session ~= startSess end, function() return findTool(CONFIG.Melee) ~= nil end)
            return findTool(CONFIG.Melee)
        end
        local function dhCooldown()
            local char = player.Character
            local ends = char and char:GetAttribute("ZSwordCooldown")
            return type(ends) == "number" and math.max(0, ends + lag - workspace:GetServerTimeNow()) or 0
        end
        local function ecCooldown()
            local char = player.Character
            if not char then return 0 end
            local tool = findTool(CONFIG.Melee)
            local attrs = { "ZMeleeCooldown", "ZFightingStyleCooldown", "ZCombatCooldown" }
            if tool and tool.ToolTip and tool.ToolTip ~= "" then
                attrs[#attrs + 1] = "Z" .. tool.ToolTip .. "Cooldown"
            end
            for _, attr in ipairs(attrs) do
                local ends = char:GetAttribute(attr)
                if type(ends) == "number" then return math.max(0, ends + lag - workspace:GetServerTimeNow()) end
            end
            for name, value in pairs(char:GetAttributes()) do
                if type(value) == "number" and name:sub(1, 1) == "Z" and name:sub(-8) == "Cooldown"
                    and not name:find("Sword", 1, true) and not name:find("Gun", 1, true)
                    and not name:find("Fruit", 1, true) then
                    return math.max(0, value + lag - workspace:GetServerTimeNow())
                end
            end
            return 0
        end
        local function snapshotNonSwordAttrs(char, tool)
            local snap = {}
            if char then
                for k, v in pairs(char:GetAttributes()) do
                    if type(v) == "number" and k ~= "ZSwordCooldown" then snap["c:" .. k] = v end
                end
            end
            if tool then
                for k, v in pairs(tool:GetAttributes()) do
                    if type(v) == "number" then snap["t:" .. k] = v end
                end
            end
            return snap
        end
        local function ecAttrTriggered(char, tool, snap)
            local nowServer = workspace:GetServerTimeNow()
            if char then
                for k, v in pairs(char:GetAttributes()) do
                    if type(v) == "number" and k ~= "ZSwordCooldown" then
                        local kl = k:lower()
                        if kl:find("cooldown", 1, true) and not kl:find("sword", 1, true) then
                            local prev = snap["c:" .. k]
                            if (prev == nil and v + lag - nowServer > 1.0) or (prev ~= nil and v > prev + 0.5) then return true end
                        end
                    end
                end
            end
            if tool then
                for k, v in pairs(tool:GetAttributes()) do
                    if type(v) == "number" and k:lower():find("cooldown", 1, true) then
                        local prev = snap["t:" .. k]
                        if (prev == nil and v + lag - nowServer > 1.0) or (prev ~= nil and v > prev + 0.5) then return true end
                    end
                end
            end
            return false
        end
        local function ecGuiArea()
            local pg = player:FindFirstChild("PlayerGui")
            local m = pg and pg:FindFirstChild("Main")
            local skills = m and m:FindFirstChild("Skills")
            if not skills then return 0 end
            local meleeTool = findTool(CONFIG.Melee)
            local style = (meleeTool and skills:FindFirstChild(meleeTool.Name)) or skills:FindFirstChild(CONFIG.Melee)
            if not style then
                for _, child in ipairs(skills:GetChildren()) do
                    local low = child.Name:lower()
                    if low:find("electric", 1, true) or low:find("vuốt điện", 1, true) then style = child break end
                end
            end
            local zBtn = style and style:FindFirstChild("Z")
            local cd = zBtn and zBtn:FindFirstChild("Cooldown")
            if cd and cd:IsA("GuiObject") and cd.Visible then
                local scaleArea = cd.Size.X.Scale * cd.Size.Y.Scale
                if scaleArea > 0 then return scaleArea end
                if zBtn:IsA("GuiObject") and zBtn.AbsoluteSize.X > 1 and cd.AbsoluteSize.Y > 1 then
                    return math.clamp(cd.AbsoluteSize.X / zBtn.AbsoluteSize.X, 0, 1)
                end
            end
            return 0
        end
        local function playingTrackSet(hum)
            local set = {}
            local anim = hum and (hum:FindFirstChildOfClass("Animator") or hum)
            if not anim then return set end
            local ok, tracks = pcall(anim.GetPlayingAnimationTracks, anim)
            if ok and tracks then
                for _, tr in ipairs(tracks) do set[tr] = true end
            end
            return set
        end
        local function hasNewTrack(hum, prevSet)
            local anim = hum and (hum:FindFirstChildOfClass("Animator") or hum)
            if not anim then return false end
            local ok, tracks = pcall(anim.GetPlayingAnimationTracks, anim)
            if not ok or not tracks then return false end
            for _, tr in ipairs(tracks) do
                if not prevSet[tr] then return true end
            end
            return false
        end
        local function moverCount(root)
            local n = 0
            if not root then return 0 end
            for _, child in ipairs(root:GetChildren()) do
                if child ~= holdForce and (child:IsA("BodyVelocity") or child:IsA("BodyPosition")
                    or child:IsA("LinearVelocity") or child:IsA("AlignPosition")) then
                    n += 1
                end
            end
            return n
        end
        local function sendZ(down)
            pcall(function() VirtualInputManager:SendKeyEvent(down, Enum.KeyCode.Z, false, game) end)
        end
        local function holdZ()
            if zHeld then return end
            zHeld = true
            sendZ(true)
        end
        local function releaseZ()
            if not zHeld then return end
            zHeld = false
            sendZ(false)
        end
        local function pressZ()
            zHeld = true
            sendZ(true)
            task.wait(0.025)
            zHeld = false
            sendZ(false)
        end
        local function during(mine, seconds, each)
            local began = os.clock()
            while session == mine and os.clock() - began < seconds do
                if each and each() then return true end
                task.wait()
            end
            return false
        end
        local function equipToolSafe(mine, hum, tool, timeout, requireSpot)
            local char = player.Character
            if not hum or not char or not tool or not tool.Parent then return false end
            local startSess = mine or session
            if tool.Parent == char then
                local settleEnd = os.clock() + CONFIG.EquipSettle
                local stayed = true
                while session == startSess and os.clock() < settleEnd do
                    if requireSpot and not spot then return false end
                    if tool.Parent ~= char then stayed = false break end
                    task.wait(0.02)
                end
                if stayed and session == startSess and (not requireSpot or spot ~= nil) then return true end
            end
            releaseZ()
            local deadline = os.clock() + (timeout or 2.0)
            local nextTry = 0
            local equippedSince = nil
            while session == startSess and os.clock() < deadline do
                if requireSpot and not spot then return false end
                char = player.Character
                if not char or hum.Health <= 0 or not tool.Parent then return false end
                local now = os.clock()
                if tool.Parent == char then
                    if not equippedSince then
                        equippedSince = now
                    elseif now - equippedSince >= CONFIG.EquipSettle then
                        return true
                    end
                else
                    equippedSince = nil
                    if now >= nextTry then
                        nextTry = now + CONFIG.EquipRetry
                        pcall(hum.EquipTool, hum, tool)
                    end
                end
                task.wait(0.02)
            end
            return tool.Parent == player.Character and session == startSess and (not requireSpot or spot ~= nil)
        end
        genv.__DHZAim = function() return spot end
        genv.__ECZAim, genv.__ComboAim = genv.__DHZAim, genv.__DHZAim
        local function hookMouse()
            InstallMouseModuleHook()
        end
        local function pauseMovers(root)
            for _, mover in ipairs(root:GetDescendants()) do
                if mover ~= holdForce then
                    local key, off
                    if mover:IsA("BodyVelocity") then key, off = "MaxForce", Vector3.zero
                    elseif mover:IsA("BodyGyro") then key, off = "MaxTorque", Vector3.zero
                    elseif mover:IsA("LinearVelocity") or mover:IsA("AlignOrientation") then key, off = "Enabled", false end
                    if key then pausedMovers[#pausedMovers + 1] = { mover, key, mover[key] }; mover[key] = off end
                end
            end
        end
        local function letGo()
            releaseZ()
            local wasHolding = spot ~= nil
            spot = nil
            for _, conn in ipairs(holdConns) do conn:Disconnect() end
            table.clear(holdConns)
            if guardConn then guardConn:Disconnect(); guardConn = nil end
            if holdForce then holdForce:Destroy(); holdForce = nil end
            for _, saved in ipairs(pausedMovers) do
                if saved[1] and saved[1].Parent then pcall(function() saved[1][saved[2]] = saved[3] end) end
            end
            table.clear(pausedMovers)
            if wasHolding then local hum, root = living(); pcall(DHZ.AfterRelease, root, hum) end
        end
        local function hold(hum, root)
            local pos = root.Position
            spot = Vector3.new(math.round(pos.X), math.ceil(pos.Y), math.round(pos.Z))
            pcall(DHZ.BeforeHold, root, hum)
            pauseMovers(root)
            holdForce = Instance.new("BodyVelocity")
            holdForce.Name = CONFIG.HoldName
            holdForce.MaxForce = Vector3.new(1e5, 1e5, 1e5)
            holdForce.P = 1e4
            holdForce.Velocity = Vector3.zero
            holdForce.Parent = root
            local cf = CFrame.new(spot)
            local function pin()
                local _, now = living()
                if now ~= root or DHZ.IsBlocked() then letGo() return end
                root.CFrame = cf
                root.AssemblyLinearVelocity = Vector3.zero
                root.AssemblyAngularVelocity = Vector3.zero
            end
            for _, event in ipairs({ RunService.Stepped, RunService.RenderStepped, RunService.Heartbeat }) do
                holdConns[#holdConns + 1] = event:Connect(pin)
            end
            pin()
        end
        local function guard(from)
            local _, root = living()
            local last, began = CFrame.new(from), os.clock()
            local conn
            conn = RunService.Heartbeat:Connect(function(dt)
                local _, now = living()
                if not now or now ~= root or DHZ.IsBlocked() or os.clock() - began > CONFIG.GuardTime then conn:Disconnect() return end
                if (root.Position - last.Position).Magnitude <= 10 + 500 * dt then last = root.CFrame
                else root.CFrame = last; root.AssemblyLinearVelocity = Vector3.zero end
            end)
            guardConn = conn
        end
        local function castDragonheart(mine, hum, sword)
            if not equipToolSafe(mine, hum, sword, 2.0, true) then return false end
            if session ~= mine or not spot then return false end
            local firstPress, nextPress, nextEquip = os.clock(), 0, 0
            local started = during(mine, CONFIG.CastTimeout, function()
                if not spot then return true end
                local now = os.clock()
                if sword.Parent ~= player.Character then
                    if now >= nextEquip then
                        nextEquip = now + CONFIG.EquipRetry
                        pcall(hum.EquipTool, hum, sword)
                    end
                elseif now >= nextPress then
                    nextPress = now + 0.05
                    pressZ()
                end
                return dhCooldown() > 1.5
            end)
            if session ~= mine or not spot or not started then return false end
            local reply = os.clock() - firstPress
            bestReply = math.min(bestReply, reply)
            lag = math.clamp(lag + (reply <= bestReply + 0.06 and -0.05 or 0.1), 0, 1.5)
            return true
        end
        local function castElectricClaw(mine, hum, root, melee)
            local char = player.Character
            if not char or not melee then return false end
            local attrSnap = snapshotNonSwordAttrs(char, melee)
            local preGui = ecGuiArea()
            local function isECTriggered()
                return ecAttrTriggered(char, melee, attrSnap) or ecGuiArea() > preGui + 0.05
            end
            local ecDeadline = os.clock() + CONFIG.ECTimeout
            local ecTriggered = false
            while session == mine and spot and os.clock() < ecDeadline do
                if melee.Parent ~= char then
                    local left = math.max(0.4, ecDeadline - os.clock())
                    if not equipToolSafe(mine, hum, melee, left, true) then break end
                    if session ~= mine or not spot then break end
                end
                local preTracks = playingTrackSet(hum)
                local preMovers = moverCount(root)
                local pressAt = os.clock()
                local detectedStart = false
                holdZ()
                during(mine, CONFIG.ECSpamInterval, function()
                    if not spot then return true end
                    if melee.Parent ~= char then return true end
                    if isECTriggered() then ecTriggered = true return true end
                    if hasNewTrack(hum, preTracks) or moverCount(root) > preMovers then
                        detectedStart = true
                        return true
                    end
                    return false
                end)
                if session ~= mine or not spot then releaseZ() break end
                if melee.Parent ~= char then releaseZ() continue end
                if ecTriggered or detectedStart then
                    local remain = CONFIG.ECChargeTime - (os.clock() - pressAt)
                    if remain > 0 then during(mine, remain, function() return not spot end) end
                    releaseZ()
                    if session ~= mine or not spot then break end
                    if not ecTriggered then
                        ecTriggered = during(mine, 0.35, function()
                            if not spot then return true end
                            return isECTriggered()
                        end)
                    end
                    if ecTriggered then break end
                else
                    releaseZ()
                    during(mine, 0.05, function()
                        if not spot then return true end
                        if isECTriggered() then ecTriggered = true return true end
                        return false
                    end)
                    if ecTriggered then break end
                end
            end
            releaseZ()
            return ecTriggered and session == mine and spot ~= nil
        end
        local function castOnce(mine)
            local hum, root = living()
            if not hum or not root then return nil, "dead" end
            local mode = CONFIG.Mode
            local useDH = (mode == "DH" or mode == "BOTH")
            local useEC = (mode == "EC" or mode == "BOTH")
            local sword = useDH and ensureSword(mine) or nil
            if session ~= mine then return nil, "stopped" end
            local melee = useEC and ensureMelee(mine) or nil
            if session ~= mine then return nil, "stopped" end
            if useDH and not sword then return nil, "no sword" end
            if mode == "EC" and not melee then return nil, "no melee" end
            local startTool = useDH and sword or melee
            if startTool then
                equipToolSafe(mine, hum, startTool, 1.5, false)
                if session ~= mine then return nil, "stopped" end
            end
            hold(hum, root)
            local at = spot
            if not at then return nil, "blocked" end
            hookMouse()
            during(mine, CONFIG.SettleTime)
            if session ~= mine then return nil, "stopped" end
            if not spot then return nil, "blocked" end
            local dhOk, ecOk = false, false
            if useDH then
                dhOk = castDragonheart(mine, hum, sword)
                if session ~= mine then return nil, "stopped" end
                if not spot then return nil, "blocked" end
                if not dhOk then letGo() return nil, "not started" end
                if useEC and melee and CONFIG.PostDHSwapDelay > 0 then
                    during(mine, CONFIG.PostDHSwapDelay, function() return not spot end)
                    if session ~= mine then return nil, "stopped" end
                    if not spot then return nil, "blocked" end
                end
            end
            if useEC and melee then
                ecOk = castElectricClaw(mine, hum, root, melee)
                if session ~= mine then return nil, "stopped" end
                if not spot then return nil, "blocked" end
                if mode == "EC" and not ecOk then letGo() return nil, "not started" end
            end
            during(mine, CONFIG.HoldTime)
            if session ~= mine then return nil, "stopped" end
            if spot then letGo(); guard(at) end
            castedThisRun = true
            return { spot = at, dh = dhOk, ec = ecOk }
        end
        function DHZ.SetMode(mode)
            if mode == "DH" or mode == "EC" or mode == "BOTH" then CONFIG.Mode = mode end
        end
        function DHZ.EquipStartingTool()
            local hum = living()
            if not hum then return false end
            local tool
            if CONFIG.Mode == "EC" then tool = ensureMelee() else tool = ensureSword() end
            if not tool then return false end
            return equipToolSafe(nil, hum, tool, 1.8, false)
        end
        function DHZ.GetCooldown()
            if CONFIG.Mode == "DH" then return dhCooldown()
            elseif CONFIG.Mode == "EC" then return ecCooldown() end
            return math.max(dhCooldown(), ecCooldown())
        end
        function DHZ.HasCasted() return castedThisRun end
        function DHZ.TimeUntilCast()
            return math.max(0, DHZ.GetCooldown() - CONFIG.SettleTime)
        end
        function DHZ.Cast()
            if casting then return nil, "busy" end
            if DHZ.IsBlocked() then return nil, "blocked" end
            if not living() then return nil, "dead" end
            if (CONFIG.Mode == "DH" or CONFIG.Mode == "BOTH") and not ensureSword(session) then return nil, "no sword" end
            if CONFIG.Mode == "EC" and not ensureMelee(session) then return nil, "no melee" end
            if DHZ.TimeUntilCast() > 0 then return nil, "cooldown" end
            casting = true
            local ok, result, reason = pcall(castOnce, session)
            casting = false
            if not ok then letGo() return nil, tostring(result) end
            return result, reason
        end
        function DHZ.IsRunning() return running end
        function DHZ.Stop() session += 1; running = false; castedThisRun = false; letGo() end
        function DHZ.Start()
            if running then return end
            running = true
            castedThisRun = false
            local mine = session
            task.spawn(function()
                while session == mine do
                    if not living() then DHZ.Stop()
                    elseif DHZ.TimeUntilCast() > 0 or DHZ.IsBlocked() then task.wait()
                    else
                        local result, reason = DHZ.Cast()
                        if session ~= mine then return end
                        if not result then
                            if reason == "no sword" or reason == "no melee" then DHZ.Stop()
                            else during(mine, 0.5) end
                        end
                    end
                end
            end)
        end
        function DHZ.Destroy()
            DHZ.Stop()
            genv.DHZ, genv.__DHZAim, genv.__ECZAim, genv.__ComboAim = nil, nil, nil, nil
        end
        genv.DHZ = DHZ
        return DHZ
    end

    local function release()
        for _, conn in ipairs(lockConns) do conn:Disconnect() end
        table.clear(lockConns)
    end

    local function lockAt(pos, char)
        release()
        local cf = CFrame.new(pos)
        local function pin()
            local root = char:FindFirstChild("HumanoidRootPart")
            if not ready() or not aliveOn(char) or not root then release() return end
            root.CFrame = cf
            root.AssemblyLinearVelocity = Vector3.zero
            root.AssemblyAngularVelocity = Vector3.zero
        end
        lockConns[1] = RunService.Stepped:Connect(pin)
        lockConns[2] = RunService.Heartbeat:Connect(pin)
        pin()
    end

    local function pressKey(key)
        pcall(function()
            VirtualInputManager:SendKeyEvent(true, key, false, game)
            task.wait(0.06)
            VirtualInputManager:SendKeyEvent(false, key, false, game)
        end)
    end

    local SAFE_ZONES = {
        [1] = { {-3000, 250, 2057, 700}, {1101, 16, 1446, 400} },
        [2] = { {-12, 29, 2840, 200}, {-376, 149, 307, 150}, {-6437, 306, -4730, 150} },
        [3] = { {-338, 21, 5539, 200}, {-12550, 337, -7506, 400}, {-5046, 315, -2993, 300},
            {-16228, 9, 443, 300}, {28695, 14959, -81, 10000}, {9637, -1989, 9618, 10000} },
    }
    local WORLD_IDS = {
        [2753915549] = 1, [85211729168715] = 1, [4442272183] = 2, [79091703265657] = 2,
        [7449423635] = 3, [100117331123089] = 3,
    }

    -- Safe zone test from the combo script, applied to the local player.
    local function inSafeZone(char)
        for _, holder in ipairs({ LocalPlayer, char }) do
            if holder:GetAttribute("SafeZone") == true or holder:GetAttribute("InSafeZone") == true then
                return true
            end
        end
        local root = char:FindFirstChild("HumanoidRootPart")
        if not root then return false end
        local origin = workspace:FindFirstChild("_WorldOrigin")
        local folder = origin and origin:FindFirstChild("SafeZones")
        for _, zone in ipairs(folder and folder:GetChildren() or {}) do
            if zone:IsA("BasePart") then
                if zone:IsA("Part") and zone.Shape == Enum.PartType.Ball then
                    local radius = math.max(zone.Size.X, zone.Size.Y, zone.Size.Z) * 0.5
                    if (root.Position - zone.Position).Magnitude <= radius then return true end
                else
                    local rel = zone.CFrame:PointToObjectSpace(root.Position)
                    local half = zone.Size * 0.5
                    if math.abs(rel.X) <= half.X and math.abs(rel.Y) <= half.Y and math.abs(rel.Z) <= half.Z then
                        return true
                    end
                end
            end
        end
        for _, zone in ipairs(SAFE_ZONES[WORLD_IDS[game.PlaceId]] or {}) do
            if (root.Position - Vector3.new(zone[1], zone[2], zone[3])).Magnitude <= zone[4] then return true end
        end
        return false
    end

    -- Load Dragonstorm if missing (language-safe + anti-toggle) and hold it briefly before swapping to Dragonheart.
    local function equipDragonstorm(char)
        local tool = safeLoadNamedTool("Dragonstorm", function() return not ready() or not aliveOn(char) end)
        local hum = char:FindFirstChildOfClass("Humanoid")
        if tool and hum then
            if tool.Parent ~= char then
                pcall(hum.EquipTool, hum, tool)
                local deadline = os.clock() + 0.4
                while tool.Parent ~= char and os.clock() < deadline and ready() and aliveOn(char) do
                    task.wait(0.02)
                end
            end
            if tool.Parent == char then
                task.wait(0.18)
            end
        end
    end

    local function computeSkyAnchor(char)
        local root = char:FindFirstChild("HumanoidRootPart")
        local p = root.Position
        local pos = Vector3.new(math.round(p.X), math.ceil(p.Y), math.round(p.Z)) + LIFT

        local origin = workspace:FindFirstChild("_WorldOrigin")
        local folder = origin and origin:FindFirstChild("SafeZones")
        if folder then
            for _, zone in ipairs(folder:GetChildren()) do
                if zone:IsA("BasePart") then
                    local rel = zone.CFrame:PointToObjectSpace(pos)
                    local half = zone.Size * 0.5
                    if half.Y < 1000 and math.abs(rel.X) <= half.X + 5 and math.abs(rel.Z) <= half.Z + 5 and math.abs(rel.Y) <= half.Y + 10 then
                        local topY = math.ceil(zone.Position.Y + half.Y + 40)
                        if topY > pos.Y then pos = Vector3.new(pos.X, topY, pos.Z) end
                    end
                end
            end
        end

        return pos
    end

    local function cycle()
        local char = LocalPlayer.Character
        local function ok() return ready() and aliveOn(char) end
        if not ok() then return end
        if not DHZ then
            DHZ = loadDHZ()
            DHZ.IsBlocked = function() return not ready() end
        end
        -- Support Both, DragonHeart, and Electric Claw on Mobile/iOS and PC alike.
        local mode = MODES[Settings.InfRangeMode] or "BOTH"
        DHZ.SetMode(mode)
        InstallAimHooks()

        -- Wait until Blox Fruits finishes placing a newly spawned character at its SpawnPoint and replicating
        -- its initial Backpack tools; teleporting on frame 1 of respawn causes server SpawnPoint rubberband desync.
        waitForHotbarReady(2.5, function() return not ok() end)
        if not ok() then return end

        -- Re-enable PvP immediately if dying in combat after the previous cast turned PvpDisabled on.
        if Settings.AutoEnablePVP or LocalPlayer:GetAttribute("PvpDisabled") == true then
            pcall(function() CommF:InvokeServer("EnablePvp") end)
            local pvpWaitEnd = os.clock() + 0.6
            while ok() and LocalPlayer:GetAttribute("PvpDisabled") == true and os.clock() < pvpWaitEnd do
                task.wait(0.05)
                pcall(function() CommF:InvokeServer("EnablePvp") end)
            end
        end
        if not ok() then return end

        -- Teleport straight up into the sky (+400 studs, decided once per character life so height never stacks).
        if anchorChar ~= char or not anchorPos then
            anchorChar = char
            anchorPos = computeSkyAnchor(char)
        end
        lockAt(anchorPos, char)
        task.wait(0.15)
        if not ok() then release(); return end

        if mode ~= "EC" or findNamedTool("Dragonstorm") ~= nil then
            equipDragonstorm(char)
        end
        if not ok() then release(); return end
        if not DHZ.EquipStartingTool() then
            release()
            warn("[SylPhin Inf Range] Dragonheart / Electric Claw not found")
            if os.clock() - lastMissingWarnAt >= 15 then
                lastMissingWarnAt = os.clock()
                local env = getgenv and getgenv()
                local ui = type(env) == "table" and env.SylPhinUI or nil
                if ui and type(ui.Notify) == "function" then
                    pcall(ui.Notify, T("Dragonheart / Electric Claw not found in inventory"), 4)
                end
            end
            task.wait(0.5)
            return
        end

        pcall(function() CommE:FireServer("ActivateAbility") end)
        if not char:FindFirstChild("HasBuso") then
            pcall(function() CommF:InvokeServer("Buso") end)
        end
        if not GravityState.IsMobile then
            task.spawn(function()
                pressKey(Enum.KeyCode.T)
                if char.Parent and not char:FindFirstChild("HasBuso") then
                    pressKey(Enum.KeyCode.J)
                end
            end)
        end

        -- Wait briefly if server SafeZone attribute hasn't cleared yet after teleporting +400 studs up.
        local szDeadline = os.clock() + 0.5
        while ok() and os.clock() < szDeadline
            and (LocalPlayer:GetAttribute("SafeZone") == true
                or char:GetAttribute("SafeZone") == true
                or char:GetAttribute("InSafeZone") == true) do
            task.wait(0.04)
        end

        while ok() and DHZ.GetCooldown() > LOCK_LEAD do
            RunService.Heartbeat:Wait()
        end
        if not ok() then release(); return end

        lockAt(anchorPos, char)
        DHZ.Start()
        local casted, deadline = false, tick() + CAST_DEADLINE
        while ok() and DHZ.IsRunning() and tick() < deadline do
            if DHZ.HasCasted() then
                casted = true
                break
            end
            RunService.Heartbeat:Wait()
        end
        DHZ.Stop()
        release()
        if not casted or not ok() then
            task.wait(0.25)
            return
        end

        -- Reset via Humanoid.Health = 0 only (do NOT call BreakJoints, which destroys RightGrip and cancels Dragonheart Z damage).
        local hum = char:FindFirstChildOfClass("Humanoid")
        if hum then
            pcall(function() hum.Health = 0 end)
        end

        local respawnDeadline = tick() + 30
        while AutoBountyArmed and Settings.InfRange and tick() < respawnDeadline
            and (LocalPlayer.Character == char or not aliveOn(LocalPlayer.Character)) do
            task.wait(0.05)
        end
        -- Brief 0.30s settle so Blox Fruits finishes server SpawnPoint placement on the new character.
        task.wait(0.30)
    end

    -- Live player list on the right side, visible while Auto Bounty + Inf Range are on.
    do
        local gui = Instance.new("ScreenGui")
        gui.Name = "SylPhinInfRangePlayers"
        gui.ResetOnSpawn = false
        gui.Enabled = false
        local parent = nil
        if type(gethui) == "function" then
            local okHui, hui = pcall(gethui)
            if okHui and typeof(hui) == "Instance" then parent = hui end
        end
        if not parent then
            local okCg, cg = pcall(game.GetService, game, "CoreGui")
            if okCg and cg and pcall(function() return cg.Name end) then parent = cg end
        end
        if not parent then
            parent = LocalPlayer:WaitForChild("PlayerGui")
        end
        pcall(function()
            local old = parent:FindFirstChild(gui.Name)
            if old then old:Destroy() end
        end)
        if not pcall(function() gui.Parent = parent end) or not gui.Parent then
            gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
        end

        local mob = Stay.IsMobile()
        local FS, RH = mob and 10 or 12, mob and 16 or 20
        local HPW, CBW = mob and 34 or 44, mob and 46 or 62
        local panel = Instance.new("Frame")
        panel.AnchorPoint = mob and Vector2.new(1, 0) or Vector2.new(1, 0.5)
        panel.Position = mob and UDim2.new(1, -6, 0, 44) or UDim2.new(1, -12, 0.5, 0)
        panel.Size = mob and UDim2.fromOffset(170, 140) or UDim2.fromOffset(250, 320)
        panel.BackgroundColor3 = Color3.fromRGB(14, 16, 24)
        panel.BackgroundTransparency = 0.2
        panel.BorderSizePixel = 0
        panel.Parent = gui
        Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 10)

        local function label(parentFrame, position, size, align)
            local t = Instance.new("TextLabel")
            t.BackgroundTransparency = 1
            t.Position, t.Size = position, size
            t.Font = Enum.Font.GothamBold
            t.TextSize = FS
            t.TextColor3 = Color3.fromRGB(242, 242, 248)
            t.TextXAlignment = align or Enum.TextXAlignment.Left
            t.TextTruncate = Enum.TextTruncate.AtEnd
            t.Parent = parentFrame
            return t
        end
        local title = label(panel, UDim2.fromOffset(10, 4), UDim2.new(1, -20, 0, mob and 18 or 22))

        local list = Instance.new("ScrollingFrame")
        list.BackgroundTransparency = 1
        list.BorderSizePixel = 0
        list.Position = UDim2.fromOffset(10, mob and 24 or 28)
        list.Size = UDim2.new(1, -16, 1, mob and -28 or -34)
        list.CanvasSize = UDim2.new()
        list.AutomaticCanvasSize = Enum.AutomaticSize.Y
        list.ScrollBarThickness = 3
        list.Parent = panel
        local layout = Instance.new("UIListLayout", list)
        layout.SortOrder = Enum.SortOrder.Name

        local rows = {}
        local function makeRow(plr)
            local frame = Instance.new("Frame")
            frame.Name = string.lower(plr.Name)
            frame.BackgroundTransparency = 1
            frame.Size = UDim2.new(1, -6, 0, RH)
            frame.Parent = list
            return {
                frame = frame,
                name = label(frame, UDim2.new(), UDim2.new(1, -(HPW + CBW + 6), 1, 0)),
                hp = label(frame, UDim2.new(1, -(HPW + CBW + 6), 0, 0), UDim2.new(0, HPW, 1, 0), Enum.TextXAlignment.Right),
                combat = label(frame, UDim2.new(1, -CBW, 0, 0), UDim2.new(0, CBW, 1, 0), Enum.TextXAlignment.Right),
            }
        end

        local function update()
            local seen, count = {}, 0
            for _, plr in ipairs(Players:GetPlayers()) do
                if plr == LocalPlayer then continue end
                local row = rows[plr] or makeRow(plr)
                rows[plr], seen[plr], count = row, true, count + 1
                local char = plr.Character
                local hum = char and char:FindFirstChildOfClass("Humanoid")
                row.name.Text = plr.Name
                if hum and hum.MaxHealth > 0 then
                    local ratio = math.clamp(hum.Health / hum.MaxHealth, 0, 1)
                    row.hp.Text = math.ceil(ratio * 100) .. "%"
                    row.hp.TextColor3 = Color3.fromRGB(244, 63, 94):Lerp(Color3.fromRGB(74, 222, 128), ratio)
                else
                    row.hp.Text = "--"
                    row.hp.TextColor3 = Color3.fromRGB(140, 140, 158)
                end
                local inCombat = char and char:GetAttribute("InCombat") == true
                row.combat.Text = inCombat and T("COMBAT") or ""
                row.combat.TextColor3 = Color3.fromRGB(251, 146, 60)
                row.combat.TextSize = mob and 8 or FS
            end
            for plr, row in pairs(rows) do
                if not seen[plr] then row.frame:Destroy(); rows[plr] = nil end
            end
            title.Text = T("PLAYERS") .. " (" .. count .. ")"
        end

        GravityState.OnShutdown(function()
            pcall(release)
            if DHZ then pcall(DHZ.Destroy) end
            if gui and gui.Parent then pcall(function() gui:Destroy() end) end
        end)

        task.spawn(function()
            while GravityState.ScriptAlive and gui.Parent do
                gui.Enabled = GravityState.ScriptAlive and AutoBountyArmed and Settings.InfRange == true
                if gui.Enabled then
                    local success, err = pcall(update)
                    if not success then warn("[SylPhin Inf Range] " .. tostring(err)) end
                end
                task.wait(0.25)
            end
        end)
    end

    task.spawn(function()
        while GravityState.ScriptAlive do
            if GravityState.ScriptAlive and ready() and (hasEnemy or anyEligible()) then
                hasEnemy = true
                local success, err = pcall(cycle)
                release()
                if DHZ then DHZ.Stop() end
                if not success then
                    warn("[SylPhin Inf Range] " .. tostring(err))
                    task.wait(0.5)
                else
                    RunService.Heartbeat:Wait()
                end
            else
                task.wait(0.08)
            end
        end
    end)
end)()

task.spawn(function()
    while GravityState.ScriptAlive do
        task.wait(0.1)
        if not GravityState.ScriptAlive then break end
        local loopOk = pcall(function()
        if ManualHopRequested then
            if ChaseActive then StopChase() end
            if CurrentTarget then ResetTarget() end
            return
        end
        if not AutoBountyArmed then
            GravityState.TeleportRecoveryInProgress = false
            GravityState.FailedTargetRoot = nil
            GravityState.FailedTeleportCount = 0
            if CurrentTarget then ResetTarget() end
            return
        end

        if Settings.InfRange then
            if ChaseActive then StopChase() end
            Stay.InfRange.Step()
            return
        end

        if not ChaseActive then StartChase() end
        if FleeActive or RJR.VEscapeActive or RJR.PortalTPActive then UpdateAimTarget(); return end

        if CurrentTarget then
            Stay:UpdateEngagement(CurrentTarget)
            local valid = EvaluateTarget(CurrentTarget)
            local gone = not CurrentTarget:IsDescendantOf(Players)
            if valid and not gone then
                TargetInvalidSince = nil
                CurrentTargetRoot = CurrentTarget.Character
                    and CurrentTarget.Character:FindFirstChild("HumanoidRootPart")
            else
                ResetTarget()
                TargetInvalidSince = nil
            end
        end

        if CurrentTarget and TargetLockStart > 0
            and tick() - TargetLockStart >= Settings.LockTime then
            TempSkipUntil[CurrentTarget] = tick() + TARGET_SKIP_TIME
            ResetTarget()
            TargetInvalidSince = nil
        end

        if not CurrentTarget and not Stay.Armed then
            if tick() >= NextTargetSwitch then
                NextTargetSwitch = tick() + 0.5
                LastScanTime = tick()
                local nearest = GetNearestTarget()
                if nearest then
                    SetTarget(nearest)
                end
            end
        end

        if CurrentTarget and HopActive() and not Stay.Armed then
            HopPhase = "idle"
            HopInterruptedByDanger = false
        end

        if not CurrentTarget and LastScanTime >= TargetLostTime then
            if IsBountyAtRisk() then
                HopInterruptedByDanger = true
                if not HopActive() then
                    DoServerHop()
                end
            elseif not HopActive() and tick() >= HopCooldownUntil then
                DoServerHop()
            end
        end

        UpdateAimTarget()
        end)
        if not loopOk then
            LastCaughtError = T("Main loop error (auto recovered)")
        end
    end
end)

GravityState.Track(LocalPlayer.CharacterAdded:Connect(function()
    if not GravityState.ScriptAlive then return end
    GravityState.LastFSequenceTarget = nil
    GravityState.LastInstantTPAt = 0
    task.wait(0.2)
    ChaseSample = nil
    StopTween()
    NoclipStop()
    SetCollide()
    local hum = GetHumanoid(LocalPlayer)
    if hum then
        pcall(function() hum:ChangeState(Enum.HumanoidStateType.Running) end)
    end
    UpdateAimTarget()
    local team = LocalPlayer.Team
    if not team or team.Name ~= Settings.SelectTeam then
        ApplyTeam(Settings.SelectTeam)
    end
    if HopActive() then
        HopPhase = "idle"
        ServerHopCache.List = nil
        TargetLockStart = tick()
        HopCooldownUntil = tick() + HOP_LANDING_GRACE
    end
end))

;(function()
local AntiSitBound = nil

local function UnsitNow()
    if not GravityState.ScriptAlive then return false end
    local hum = GetHumanoid(LocalPlayer)
    if not hum or not hum.Sit then return false end
    pcall(function() hum.Sit = false end)
    pcall(function() hum:ChangeState(Enum.HumanoidStateType.GettingUp) end)
    return true
end

local function BindAntiSit()
    if not GravityState.ScriptAlive then return end
    local hum = GetHumanoid(LocalPlayer)
    if not hum or hum == AntiSitBound then return end
    AntiSitBound = hum
    GravityState.Track(hum:GetPropertyChangedSignal("Sit"):Connect(function()
        if GravityState.ScriptAlive and hum.Sit then UnsitNow() end
    end))
    GravityState.Track(hum.StateChanged:Connect(function(_, newState)
        if GravityState.ScriptAlive and newState == Enum.HumanoidStateType.Seated then UnsitNow() end
    end))
end

BindAntiSit()

GravityState.Track(LocalPlayer.CharacterAdded:Connect(function()
    if not GravityState.ScriptAlive then return end
    AntiSitBound = nil
    task.wait(0.2)
    BindAntiSit()
end))

task.spawn(function()
    while GravityState.ScriptAlive do
        task.wait(0.25)
        if not GravityState.ScriptAlive then break end
        if GetHumanoid(LocalPlayer) ~= AntiSitBound then BindAntiSit() end
        UnsitNow()
    end
end)
end)()

do
    -- Targeted O(1) lava hazard removal: only checks specific lava containers instead of iterating
    -- tens of thousands of parts across Workspace.Map (zero memory pressure on iOS).
    local function CleanIslandLavaDirect(island)
        if not island or not island.Parent then return end
        local name = island.Name
        if name == "CircleIsland" or name == "GhostShipInterior" then
            local lp = island:FindFirstChild("LavaParts")
            if lp then pcall(function() lp:Destroy() end) end
        elseif name == "Magma" or name == "PrehistoricIsland" then
            for _, child in ipairs(island:GetChildren()) do
                if child.Name == "Lava" or child.Name == "LavaParts" then
                    pcall(function() child:Destroy() end)
                end
            end
        end
    end

    task.spawn(function()
        task.wait(2.0)
        if not GravityState.ScriptAlive then return end
        local map = Workspace:FindFirstChild("Map") or Workspace:WaitForChild("Map", 15)
        if not map or not GravityState.ScriptAlive then return end
        for _, island in ipairs(map:GetChildren()) do
            CleanIslandLavaDirect(island)
        end
        pcall(function()
            GravityState.Track(map.ChildAdded:Connect(function(island)
                if GravityState.ScriptAlive then
                    task.delay(0.25, function()
                        if GravityState.ScriptAlive then CleanIslandLavaDirect(island) end
                    end)
                end
            end))
        end)
    end)
end

GravityState.Track(Players.PlayerRemoving:Connect(function(plr)
    if plr == CurrentTarget then
        ResetTarget()
    end
end))

local RemoveESP
;(function()
local ESPObjects = {}

RemoveESP = function(p)
    local objs = ESPObjects[p]
    if objs then
        if objs.Highlight and objs.Highlight.Parent then objs.Highlight:Destroy() end
        if objs.Billboard and objs.Billboard.Parent then objs.Billboard:Destroy() end
        ESPObjects[p] = nil
    end
    if p and p.Character then
        local h = p.Character:FindFirstChild("ESP_Highlight")
        if h then h:Destroy() end
        local head = p.Character:FindFirstChild("Head")
        if head then
            local bill = head:FindFirstChild("ESP_Billboard")
            if bill then bill:Destroy() end
        end
    end
end

local function CreateESP(p)
    if p == LocalPlayer then return end
    local char = p.Character
    if not char then return end
    local head = char:FindFirstChild("Head")
    if not head then return end

    local objs = ESPObjects[p] or {}
    ESPObjects[p] = objs

    if not objs.Highlight or not objs.Highlight.Parent then
        local h = char:FindFirstChild("ESP_Highlight")
        if not h then
            h = Instance.new("Highlight")
            h.Name = "ESP_Highlight"
            h.FillColor = Color3.fromRGB(255, 80, 80)
            h.OutlineColor = Color3.fromRGB(255, 255, 255)
            h.FillTransparency = 0.6
            h.OutlineTransparency = 0.1
            h.Adornee = char
            h.Parent = char
        end
        objs.Highlight = h
    end

    if not objs.Billboard or not objs.Billboard.Parent then
        local bill = head:FindFirstChild("ESP_Billboard")
        if not bill then
            bill = Instance.new("BillboardGui")
            bill.Name = "ESP_Billboard"
            bill.AlwaysOnTop = true
            bill.Size = UDim2.new(0, 200, 0, 110)
            bill.StudsOffset = Vector3.new(0, 4.5, 0)
            bill.Adornee = head
            bill.Parent = head

            local info = Instance.new("TextLabel", bill)
            info.Name = "InfoLabel"
            info.Size = UDim2.new(1, 0, 0, 80)
            info.BackgroundTransparency = 1
            info.TextStrokeTransparency = 0.1
            info.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
            info.Font = Enum.Font.GothamBold
            info.TextSize = Settings.ESP_FontSize
            info.TextColor3 = Color3.fromRGB(255, 255, 255)
            info.RichText = true
            info.TextYAlignment = Enum.TextYAlignment.Bottom

            local barBG = Instance.new("Frame", bill)
            barBG.Name = "HealthBarBG"
            barBG.Size = UDim2.new(0, 110, 0, 5)
            barBG.Position = UDim2.new(0.5, -55, 0, 92)
            barBG.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
            barBG.BorderSizePixel = 0
            local c1 = Instance.new("UICorner", barBG)
            c1.CornerRadius = UDim.new(1, 0)

            local barFG = Instance.new("Frame", barBG)
            barFG.Name = "HealthBarFG"
            barFG.Size = UDim2.new(1, 0, 1, 0)
            barFG.BackgroundColor3 = Color3.fromRGB(0, 255, 130)
            barFG.BorderSizePixel = 0
            local c2 = Instance.new("UICorner", barFG)
            c2.CornerRadius = UDim.new(1, 0)
            objs.InfoLabel = info
            objs.HealthBarBG = barBG
            objs.HealthBarFG = barFG
        else
            objs.InfoLabel = bill:FindFirstChild("InfoLabel")
            objs.HealthBarBG = bill:FindFirstChild("HealthBarBG")
            objs.HealthBarFG = objs.HealthBarBG and objs.HealthBarBG:FindFirstChild("HealthBarFG")
        end
        objs.Billboard = bill
        objs.LastText = nil
        objs.LastFontSize = nil
    end
end

local function UpdateESPText(p, objs, hum, hrp, myHRP)
    local bill = objs and objs.Billboard
    if not bill then return end
    local info = objs.InfoLabel or bill:FindFirstChild("InfoLabel")
    local barBG = objs.HealthBarBG or bill:FindFirstChild("HealthBarBG")
    local barFG = objs.HealthBarFG or (barBG and barBG:FindFirstChild("HealthBarFG"))
    objs.InfoLabel, objs.HealthBarBG, objs.HealthBarFG = info, barBG, barFG
    if info then
        local display = ""
        if Settings.ESP_ShowName then
            display = display .. "<b>" .. p.Name .. "</b>\n"
        end
        if Settings.ESP_ShowLevel then
            local lv = GetLevel(p) or "???"
            display = display .. '<font color="#FFFFFF">Lv. ' .. tostring(lv) .. '</font>\n'
        end
        if Settings.ESP_ShowPVP then
            if IsPVPEnabled(p) then
                display = display .. '<font color="#00FF88">' .. T("[ PVP ON ]") .. '</font>\n'
            else
                display = display .. '<font color="#FF4D4D">' .. T("[ PVP OFF ]") .. '</font>\n'
            end
        end
        local line = ""
        if Settings.ESP_ShowHealth then
            line = '<font color="#FFFFFF">HP: ' .. math.floor(hum.Health) .. "/" .. math.floor(hum.MaxHealth) .. '</font> '
        end
        if Settings.ESP_ShowDistance and myHRP then
            line = line .. '<font color="#FFFFFF">[' .. math.floor((myHRP.Position - hrp.Position).Magnitude) .. 'm]</font>'
        end
        if line ~= "" then display = display .. line end
        if objs.LastText ~= display then
            objs.LastText = display
            info.Text = display
        end
        if objs.LastFontSize ~= Settings.ESP_FontSize then
            objs.LastFontSize = Settings.ESP_FontSize
            info.TextSize = Settings.ESP_FontSize
        end
    end
    if barBG and barFG then
        local showHP = Settings.ESP_ShowHealth == true
        if barBG.Visible ~= showHP then barBG.Visible = showHP end
        if showHP then
            local pct = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
            local roundedPct = math.floor(pct * 200 + 0.5) / 200
            if objs.LastPct ~= roundedPct then
                objs.LastPct = roundedPct
                barFG.Size = UDim2.fromScale(pct, 1)
                if pct > 0.5 then
                    barFG.BackgroundColor3 = Color3.fromRGB(255 * (1 - pct) * 2, 255, 50)
                else
                    barFG.BackgroundColor3 = Color3.fromRGB(255, 255 * pct * 2, 50)
                end
            end
        end
    end
end

task.spawn(function()
    while GravityState.ScriptAlive do
        if not Settings.ESP then
            if next(ESPObjects) ~= nil then
                for _, p in ipairs(Players:GetPlayers()) do
                    RemoveESP(p)
                end
                table.clear(ESPObjects)
            end
            task.wait(0.4)
            continue
        end
        task.wait((Settings.UltraFixLag or Settings.FPSBoost) and 0.2 or 0.12)
        if not GravityState.ScriptAlive or not Settings.ESP then continue end
        local myHRP = GetHRP(LocalPlayer)
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LocalPlayer then
                local char = p.Character
                local head = char and char:FindFirstChild("Head")
                local hrp = char and char:FindFirstChild("HumanoidRootPart")
                local hum = char and char:FindFirstChildOfClass("Humanoid")
                if head and hrp and hum and hum.Health > 0 then
                    CreateESP(p)
                    local objs = ESPObjects[p]
                    if objs and objs.Billboard then
                        UpdateESPText(p, objs, hum, hrp, myHRP)
                    end
                else
                    RemoveESP(p)
                end
            end
        end
    end
end)

GravityState.Track(Players.PlayerRemoving:Connect(function(p)
    RemoveESP(p)
end))
end)()

;(function()
local DEFAULT_SKILL_HOLD = 0.1

local HttpService = game:GetService("HttpService")
local CONFIG_FOLDER = GravityState.IsMobile and "AutoBountyMain" or "workspace/AutoBountyMain"
local OLD_CONFIG_FOLDER = "AutoBountyMain"
local ALT_CONFIG_FOLDER = "workspace/AutoBountyMain"
local LEGACY_CONFIG_FILE = OLD_CONFIG_FOLDER .. "/config.json"

local function GetAccountTag()
    local name = "unknown"
    local id = "0"
    if LocalPlayer then
        name = tostring(LocalPlayer.Name or name)
        if LocalPlayer.UserId then id = tostring(LocalPlayer.UserId) end
    end
    name = name:gsub("[^%w_%-]", "_")
    return name .. "_" .. id
end

local ACCOUNT_TAG = GetAccountTag()
local CONFIG_FILE = CONFIG_FOLDER .. "/config_" .. ACCOUNT_TAG .. ".json"
local CONFIG_FALLBACK_FILE = OLD_CONFIG_FOLDER .. "/config_backup_" .. ACCOUNT_TAG .. ".json"
local OLD_CONFIG_FILE = OLD_CONFIG_FOLDER .. "/config_" .. ACCOUNT_TAG .. ".json"
local WORKSPACE_CONFIG_FILE = ALT_CONFIG_FOLDER .. "/config_" .. ACCOUNT_TAG .. ".json"

local function EnsureConfigFolder()
    if type(makefolder) ~= "function" then return false end
    if not GravityState.IsMobile then
        GravityState.SafeMakeFolder("workspace")
    end
    if not GravityState.SafeMakeFolder(CONFIG_FOLDER) then
        CONFIG_FOLDER = OLD_CONFIG_FOLDER
        CONFIG_FILE = OLD_CONFIG_FILE
        GravityState.SafeMakeFolder(CONFIG_FOLDER)
    end
    GravityState.SafeMakeFolder(OLD_CONFIG_FOLDER)
    return true
end

local function ListToMap(list)
    local map = {}
    if type(list) == "table" then
        for _, key in ipairs(list) do map[key] = true end
    end
    return map
end

local LastSaveError = nil
local LastSaveOk = false
local RefreshSylPhinUI

function SaveConfig(silent)
    GravityState.ConfigDirty = false
    EnsureConfigFolder()
    for _, key in ipairs({ "BountyBase", "AutoBountyBountyBase", "AutoBountyEarned", "AutoBountyRunTime" }) do
        Settings[key] = nil
    end
    local ok, encoded = pcall(function() return HttpService:JSONEncode(Settings) end)
    if not ok then
        LastSaveError = T("Serialize failed: ") .. tostring(encoded)
        LastSaveOk = false
        return false
    end
    -- Keep a session fallback so settings still survive script re-execution when file APIs are unavailable.
    local env = getgenv and getgenv()
    if type(env) == "table" then
        env.SylPhinConfigJSON = encoded
        local decodedOk, decoded = pcall(function() return HttpService:JSONDecode(encoded) end)
        if decodedOk and type(decoded) == "table" then env.Config = decoded end
    end
    if type(writefile) ~= "function" then
        LastSaveError = T("File API unavailable; settings are saved for this executor session only.")
        LastSaveOk = false
        return false
    end

    local ok2, err = pcall(writefile, CONFIG_FILE, encoded)
    if not ok2 then
        local okOld = GravityState.SafeWriteFile(OLD_CONFIG_FILE, encoded)
        if okOld then
            CONFIG_FILE = OLD_CONFIG_FILE
            ok2, err = true, nil
        else
            local ok3, err3 = pcall(writefile, CONFIG_FALLBACK_FILE, encoded)
            if ok3 then
                CONFIG_FILE = CONFIG_FALLBACK_FILE
                ok2, err = true, nil
            else
                err = tostring(err) .. T(" / fallback failed too: ") .. tostring(err3)
            end
        end
    end

    if ok2 then
        LastSaveError = nil
        LastSaveOk = true
    else
        LastSaveError = tostring(err)
        LastSaveOk = false
    end

    return ok2 == true
end

local function LoadConfig(silent)
    local source, raw = nil, nil
    local env = getgenv and getgenv()
    -- Prefer the latest in-session snapshot; a stale disk file must not overwrite newer edits.
    if type(env) == "table" and type(env.SylPhinConfigJSON) == "string" then
        raw, source = env.SylPhinConfigJSON, "session"
    end
    if not raw then
        for _, candidate in ipairs({ CONFIG_FILE, OLD_CONFIG_FILE, WORKSPACE_CONFIG_FILE, CONFIG_FALLBACK_FILE, LEGACY_CONFIG_FILE }) do
            local contents = GravityState.SafeReadFile(candidate)
            if contents and contents ~= "" then
                source = candidate
                raw = contents
                break
            end
        end
    end
    if not raw then return false end
    local ok2, data = pcall(function() return HttpService:JSONDecode(raw) end)
    if not ok2 or type(data) ~= "table" then
        return false
    end

    ApplyConfigTable(data)

    ApplyPlayerRange(Settings.HopPlayerRange)
    ApplyBountyRange(Settings.HopBountyRange)

    local loadedVersion = tonumber(data.ConfigVersion) or 1
    if loadedVersion < 2 then
        for _, holds in pairs(Settings.Hold) do
            for key in pairs(holds) do
                holds[key] = DEFAULT_SKILL_HOLD
            end
        end
        Settings.ConfigVersion = 2
    end
    Settings.FPSCap = Stay.Performance:NormalizeCap(Settings.FPSCap)
    Stay.Performance:SetMode(Settings.FPSBoost == true, Settings.UltraFixLag == true)
    Stay.Performance:ApplyFPSCap(Settings.FPSCap, false)
    Stay.Performance:Set3DRenderDisabled(Settings.Disable3DRender == true)
    RJR.TweenSpeed = math.clamp(tonumber(Settings.CustomTweenSpeed) or 200, 50, 220)
    SafeCall(RJR.ApplyWaterWalk, RJR, Settings.WaterWalk == true)
    ConfigLoading = true
    ConfigLoading = false
    if RefreshSylPhinUI then RefreshSylPhinUI() end
    if source and source ~= CONFIG_FILE and source ~= "session" then
        SaveConfig(true)
    end
    return true
end

local ConfigExport = {}
function ConfigExport.Text(data)
    local KEYWORDS = {
        ["and"] = true, ["break"] = true, ["do"] = true, ["else"] = true, ["elseif"] = true,
        ["end"] = true, ["false"] = true, ["for"] = true, ["function"] = true, ["if"] = true,
        ["in"] = true, ["local"] = true, ["nil"] = true, ["not"] = true, ["or"] = true,
        ["repeat"] = true, ["return"] = true, ["then"] = true, ["true"] = true,
        ["until"] = true, ["while"] = true
    }
    local function IsIdentifierKey(key)
        return type(key) == "string" and key:match("^[%a_][%w_]*$") ~= nil and not KEYWORDS[key]
    end
    local function Quote(text)
        local escaped = text:gsub("\\", "\\\\"):gsub("\"", "\\\"")
        escaped = escaped:gsub("%c", function(c)
            if c == "\n" then return "\n" end
            if c == "\r" then return "\r" end
            if c == "\t" then return "\t" end
            return string.format("\\%d", string.byte(c))
        end)
        return "\"" .. escaped .. "\""
    end
    local function KeyToLua(key)
        if IsIdentifierKey(key) then return key end
        if type(key) == "number" and key == math.floor(key) then return "[" .. string.format("%d", key) .. "]" end
        return "[" .. Quote(tostring(key)) .. "]"
    end
    local function ToLua(value, indent)
        local kind = type(value)
        if kind == "number" then
            if value ~= value or value == math.huge or value == -math.huge then return "0" end
            if value == math.floor(value) and math.abs(value) < 1e15 then return string.format("%d", value) end
            return string.format("%.14g", value)
        elseif kind == "boolean" then
            return value and "true" or "false"
        elseif kind == "string" then
            return Quote(value)
        elseif kind == "table" then
            local pad, inner, parts = string.rep("    ", indent), string.rep("    ", indent + 1), {}
            local arrayLen = #value
            for i = 1, arrayLen do parts[#parts + 1] = inner .. ToLua(value[i], indent + 1) end
            local keys = {}
            for key in pairs(value) do
                local isArrayIndex = type(key) == "number" and key >= 1 and key <= arrayLen and key == math.floor(key)
                if not isArrayIndex then keys[#keys + 1] = key end
            end
            table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
            for _, key in ipairs(keys) do parts[#parts + 1] = inner .. KeyToLua(key) .. " = " .. ToLua(value[key], indent + 1) end
            if #parts == 0 then return "{}" end
            return "{\n" .. table.concat(parts, ",\n") .. ",\n" .. pad .. "}"
        end
        return "nil"
    end
    local clean = {}
    for key, value in pairs(data or {}) do
        if not IsSkippedConfigKey(key) then clean[key] = value end
    end
    return "getgenv().Config = " .. ToLua(clean, 0)
end

ConfigExport.CopyToClipboard = function(text)
    if type(text) ~= "string" then return false end
    local writers = {
        setclipboard,
        toclipboard,
        writeclipboard,
        type(syn) == "table" and syn.write_clipboard or nil
    }
    for _, writer in ipairs(writers) do
        if type(writer) == "function" then
            if select(1, pcall(writer, text)) then return true end
        end
    end
    return false
end

-- ═══════════════════════════════════════════════════════════════
task.spawn(function()
    while GravityState.ScriptAlive do
        task.wait(2)
        if GravityState.ScriptAlive and not ConfigLoading and GravityState.ConfigDirty then
            local ok, snapshot = pcall(function() return HttpService:JSONEncode(Settings) end)
            if ok and snapshot and snapshot ~= getgenv().SylPhinLastSavedSnapshot then
                SaveConfig(true)
                getgenv().SylPhinLastSavedSnapshot = snapshot
            else
                GravityState.ConfigDirty = false
            end
        end
    end
end)

task.spawn(function()
    task.wait(0.5)
    LoadConfig(true)
    if InjectedConfig then
        ConfigLoading = true
        ApplyConfigTable(InjectedConfig)
    end
    Settings.FPSCap = Stay.Performance:NormalizeCap(Settings.FPSCap)
    Stay.Performance:SetMode(Settings.FPSBoost == true, Settings.UltraFixLag == true)
    Stay.Performance:ApplyFPSCap(Settings.FPSCap, false)
    Stay.Performance:Set3DRenderDisabled(Settings.Disable3DRender == true)
    GravityState.GravityFEnabled = Settings.GravityF ~= false
    if GravityState.GravityFEnabled then Settings.HoldWeapon = "Blox Fruit" end
    GravityState.RefreshTeamDelay()
    local env = getgenv and getgenv()
    local shouldResume = Settings.AutoBounty == true or (type(env) == "table" and env.AutoBountyResume == true)
    Settings.AutoBounty = shouldResume
    AutoBountyArmed = shouldResume
    if type(env) == "table" then env.AutoBountyResume = nil end
    ConfigLoading = false
    TeamConfigReady = true
    if AutoBountyArmed then
        TargetLockStart = tick()
        StartChase()
        StartSkillLoop()
        InstallAimHooks()
    end
    SaveConfig(true)
    local ok, snapshot = pcall(function() return HttpService:JSONEncode(Settings) end)
    if ok then getgenv().SylPhinLastSavedSnapshot = snapshot end
    if RefreshSylPhinUI then RefreshSylPhinUI() end
    SafeCall(ApplyTeam, Settings.SelectTeam)
end)

if getgenv then getgenv().AutoBountyMainReady = true end


-- Connect the bounty backend to the supplied SylPhin UI through its documented bridge.
local SylPhinBridge = {}
local function ResolveBridgeFlag(flag)
    if flag == "LockTimeBounty" then return "LockTime" end
    local p, key = flag:match("^(%a+)Hold(%a)$")
    if p then
        local weapon = ({Melee = "Melee", Sword = "Sword", Fruit = "Blox Fruit", Gun = "Gun"})[p]
        return nil, weapon, key
    end
    local prefix = flag:match("^(%a+)V4Only$")
    if prefix then
        return nil, ({Melee = "Melee", Sword = "Sword", Fruit = "Blox Fruit", Gun = "Gun"})[prefix]
    end
    return flag
end
function GravityState.Shutdown()
    if not GravityState.ScriptAlive then return end
    if not ConfigLoading and SaveConfig then
        pcall(SaveConfig, true)
    end
    ConfigLoading = true
    GravityState.ScriptAlive = false

    AutoBountyArmed = false
    GravityState.GravityFEnabled = false
    GravityState.TeleportAttemptBusy = false
    GravityState.TeleportRecoveryInProgress = false
    GravityState.FSequenceRunning = false
    FleeActive = false
    RJR.VEscapeActive = false
    RJR.PortalTPActive = false
    ManualHopRequested = false
    DeathHopRequested = false
    HopPhase = "idle"
    Stay.Armed = false

    Settings.AutoBounty = false
    Settings.FastAttack = false
    Settings.FruitM1 = false
    Settings.VoidFruitM1 = false
    Settings.Dragonstorm = false
    Settings.AutoPortal = false
    Settings.InfRange = false
    Settings.AutoHaki = false
    Settings.AutoKen = false
    Settings.AutoV3 = false
    Settings.AutoV4 = false
    Settings.AutoSoru = false
    Settings.AutoEnablePVP = false
    Settings.AutoFlee = false
    Settings.ESP = false

    for _, fn in ipairs(GravityState.CleanupFns) do
        pcall(fn)
    end
    table.clear(GravityState.CleanupFns)

    for _, conn in ipairs(GravityState.Conns) do
        pcall(function() conn:Disconnect() end)
    end
    table.clear(GravityState.Conns)

    pcall(StopChase)
    pcall(ResetTarget)
    pcall(StopTween)
    pcall(NoclipStop)
    pcall(SetCollide)
    pcall(FlyStop)
    pcall(ClearFlightComponents)
    if LocalPlayer.Character then
        pcall(SetCharNoclip, LocalPlayer.Character, false)
    end
    local hum = GetHumanoid(LocalPlayer)
    if hum then
        pcall(function() hum:ChangeState(Enum.HumanoidStateType.Running) end)
    end
    pcall(RJR.ApplyWaterWalk, RJR, false)
    if Stay.Performance then
        pcall(Stay.Performance.Shutdown, Stay.Performance)
    end
    for _, plr in ipairs(Players:GetPlayers()) do
        pcall(RemoveESP, plr)
    end
    Aim.Part, Aim.Pos, Aim.Position = nil, nil, nil

    _G.RJR_HUB_autobounty_Loaded = nil
    local env = getgenv and getgenv()
    if type(env) == "table" then
        env.AutoBountyMainLoaded = nil
        env.AutoBountyMainReady = nil
        env.AutoBountyResume = nil
        env.SylPhinBridge = nil
        env.SylPhinUI = nil
        env.SylPhinLoadUI = nil
    end
end

function SylPhinBridge.Get(flag)
    if flag == "GravityF" then return GravityState.GravityFEnabled end
    if flag == "HoldWeapon" and GravityState.GravityFEnabled then return "Blox Fruit" end
    local key, weapon, subkey = ResolveBridgeFlag(flag)
    if subkey then return Settings.Hold[weapon] and Settings.Hold[weapon][subkey] end
    if weapon then return Settings.V4Only[weapon] end
    if key == "Language" then return LangMap.Normalize(Settings.Language) or "English" end
    if key == "FPSCap" then return Stay.Performance:NormalizeCap(Settings.FPSCap) end
    if key == "UI_Scale" then return math.clamp(tonumber(Settings.UI_Scale) or 100, 50, 160) end
    if key == "Theme" then return Settings.Theme or "Abyss" end
    if key == "UI_Island" or key == "UI_IslandAuto" or key == "UI_Anim" or key == "UI_Orb" then
        if Settings[key] == nil then return true end
    end
    return Settings[key]
end
function SylPhinBridge.ParseSkillOrder(value)
    local parsed, currentWeapon = {}, nil
    local valid = {
        Melee = {Z=true, X=true, C=true, V=true, F=true},
        Sword = {Z=true, X=true},
        ["Blox Fruit"] = {Z=true, X=true, C=true, V=true, F=true},
        Gun = {Z=true, X=true}
    }
    local function add(key)
        key = string.upper(key)
        if currentWeapon and valid[currentWeapon] and valid[currentWeapon][key] then
            parsed[#parsed + 1] = currentWeapon .. ":" .. key
        end
    end
    if type(value) == "table" then
        for _, entry in ipairs(value) do
            local weapon, key = tostring(entry):match("^(.-):([%a])$")
            if weapon and valid[weapon] then currentWeapon = weapon; add(key) end
        end
    elseif type(value) == "string" then
        for word in string.lower(value):gmatch("[%a]+") do
            if word == "melee" then currentWeapon = "Melee"
            elseif word == "sword" then currentWeapon = "Sword"
            elseif word == "gun" then currentWeapon = "Gun"
            elseif word == "fruit" then currentWeapon = "Blox Fruit"
            elseif #word == 1 and string.find("zxcvf", word, 1, true) then add(word) end
        end
    end
    return parsed
end

local BypassTweenAccessoryIds = {
    "7ef8f80dee2847768dc6b834b79efff3",
    "0b03f25ada1444e7bb15294dcbb90e2b",
    "574f6c0aa0294e988e8a3bad8f2ae464",
    "3745ac298f8c44c79dd51b839c4ed9b4",
    "eaa0e3e2e5864e47bdb548b8c6ebb479",
    "d4988a3d5a87495f91b78f37f268794c",
}

local function EquipAnyBypassAccessory()
    task.spawn(function()
        for _, accessoryId in ipairs(BypassTweenAccessoryIds) do
            local ok, result = pcall(function()
                return CommF:InvokeServer("LoadItem", accessoryId, nil)
            end)
            if ok and result ~= nil and result ~= false then
                return
            end
            task.wait(0.15)
        end
    end)
end

function SylPhinBridge.Set(flag, value)
    GravityState.ConfigDirty = true
    local key, weapon, subkey = ResolveBridgeFlag(flag)
    if subkey then
        Settings.Hold[weapon][subkey] = math.clamp(tonumber(value) or 0.1, 0.1, 1)
    elseif weapon then
        Settings.V4Only[weapon] = value == true
    elseif flag == "CustomTweenSpeed" then
        if not Settings.BypassTweenSpeed then
            Settings.CustomTweenSpeed = math.clamp(math.floor(tonumber(value) or 200), 50, 220)
            RJR.TweenSpeed = Settings.CustomTweenSpeed
        end
    elseif flag == "BypassTweenSpeed" then
        local enabled = value == true
        Settings.BypassTweenSpeed = enabled
        local env = getgenv and getgenv()
        local ui = type(env) == "table" and env.SylPhinUI or nil
        local speedInput = ui and ui.Elements and ui.Elements.CustomTweenSpeed
        if speedInput and speedInput.SetLocked then
            speedInput.SetLocked(enabled)
        end
        if enabled then
            EquipAnyBypassAccessory()
        else
            RJR.TweenSpeed = math.clamp(tonumber(Settings.CustomTweenSpeed) or 200, 50, 220)
        end
    elseif flag == "GravityF" then
        GravityState.GravityFEnabled = value == true
        Settings.GravityF = GravityState.GravityFEnabled
        if GravityState.GravityFEnabled then
            Settings.HoldWeapon = "Blox Fruit"
        end
        local env = getgenv and getgenv()
        local ui = type(env) == "table" and env.SylPhinUI or nil
        local holdDropdown = ui and ui.Elements and ui.Elements.HoldWeapon
        if holdDropdown then
            if type(holdDropdown.SetLocked) == "function" then
                pcall(holdDropdown.SetLocked, GravityState.GravityFEnabled)
            end
            if GravityState.GravityFEnabled and type(holdDropdown.Set) == "function" then
                pcall(holdDropdown.Set, "Blox Fruit")
            end
        end
    elseif flag == "HoldWeapon" then
        if GravityState.GravityFEnabled then
            Settings.HoldWeapon = "Blox Fruit"
            local env = getgenv and getgenv()
            local ui = type(env) == "table" and env.SylPhinUI or nil
            local holdDropdown = ui and ui.Elements and ui.Elements.HoldWeapon
            if holdDropdown and type(holdDropdown.Set) == "function" then
                pcall(holdDropdown.Set, "Blox Fruit")
            end
        else
            Settings.HoldWeapon = value
        end
    elseif flag == "InfRangeMode" then
        local modeVal = tostring(value or "Both")
        if modeVal == "Both (PC only)" then modeVal = "Both"
        elseif modeVal == "Electric Claw (PC only)" then modeVal = "Electric Claw"
        elseif modeVal == "DH Only" then modeVal = "DragonHeart"
        elseif modeVal == "EC Only" then modeVal = "Electric Claw" end
        Settings.InfRangeMode = modeVal
    elseif flag == "UI_Scale" then
        Settings.UI_Scale = math.clamp(math.floor(tonumber(value) or 100), 50, 160)
        local env = getgenv and getgenv()
        local ui = type(env) == "table" and env.SylPhinUI or nil
        if ui and type(ui.SetScale) == "function" then pcall(ui.SetScale, Settings.UI_Scale) end
    elseif flag == "FPSCap" then
        Settings.FPSCap = Stay.Performance:NormalizeCap(value)
        Stay.Performance:ApplyFPSCap(Settings.FPSCap, true)
    elseif flag == "Language" then
        local normalized = LangMap.Normalize(value) or "English"
        Settings.Language = normalized
        LangVietnamese = normalized == "Tiếng Việt"
        local env = getgenv and getgenv()
        if type(env) == "table" then env.Language = normalized end
        local ui = type(env) == "table" and env.SylPhinUI or nil
        if ui and type(ui.SetLanguage) == "function" then pcall(ui.SetLanguage, normalized) end
    elseif flag == "SkillOrder" then
        Settings.SkillOrder = SylPhinBridge.ParseSkillOrder(value)
        if #Settings.SkillOrder == 0 then
            Settings.UseSkillCombo = false
            local env = getgenv and getgenv()
            local ui = env and env.SylPhinUI
            local toggle = ui and ui.Elements and ui.Elements.UseSkillCombo
            if toggle and type(toggle.Set) == "function" then pcall(toggle.Set, false) end
        end
        SkillRotation.Index = 0
        local env = getgenv and getgenv()
        local ui = env and env.SylPhinUI
        local list = ui and ui.Elements and ui.Elements.SkillComboList
        if list and type(list.Set) == "function" then pcall(list.Set, Settings.SkillOrder) end
    else
        Settings[key] = value
    end
    if flag == "AutoBounty" then
        AutoBountyArmed = value == true
        Settings.AutoBounty = AutoBountyArmed
        local env = getgenv and getgenv()
        if type(env) == "table" then env.AutoBountyResume = AutoBountyArmed and true or nil end
        if AutoBountyArmed then
            TargetLockStart = tick()
            StartChase()
            StartSkillLoop()
            InstallAimHooks()
            -- Get the window out of the way; the M button or Left Ctrl reopens it.
            local ui = type(env) == "table" and env.SylPhinUI or nil
            if ui and type(ui.SetOpen) == "function" then pcall(ui.SetOpen, false) end
        else
            StopChase()
            ResetTarget()
        end
    end
    if flag == "SelectTeam" and TeamConfigReady then
        SafeCall(ApplyTeam, value)
    elseif flag == "HopPlayerRange" then
        ApplyPlayerRange(value)
    elseif flag == "HopBountyRange" then
        ApplyBountyRange(value)
    elseif flag == "FPSBoost" or flag == "UltraFixLag" then
        Stay.Performance:SetMode(Settings.FPSBoost == true, Settings.UltraFixLag == true)
        if flag == "UltraFixLag" then
            local env = getgenv and getgenv()
            local ui = type(env) == "table" and env.SylPhinUI or nil
            if ui and ui.Window and type(ui.Window.SetLite) == "function" then
                pcall(ui.Window.SetLite, Settings.UltraFixLag == true or Settings.UI_Anim == false)
            end
        end
    elseif flag == "Disable3DRender" then
        Stay.Performance:Set3DRenderDisabled(value == true)
    elseif flag == "WaterWalk" then
        SafeCall(RJR.ApplyWaterWalk, RJR, value == true)
    elseif flag == "InfRange" and value == true then
        StopChase()
        ResetTarget()
        InstallAimHooks()
        if not AutoBountyArmed and not ConfigLoading then
            local env = getgenv and getgenv()
            local ui = type(env) == "table" and env.SylPhinUI or nil
            if ui and type(ui.Notify) == "function" then
                pcall(ui.Notify, T("Enable Auto Bounty to run Inf Range"), 3)
            end
        end
    end
    if not ConfigLoading and SaveConfig then
        local saved = SaveConfig(true)
        local env = getgenv and getgenv()
        local ui = env and env.SylPhinUI
        if not saved and type(env) == "table" and ui and not env.SylPhinSaveWarningShown then
            env.SylPhinSaveWarningShown = true
            ui.Notify(T("Disk saving is unavailable; settings are kept for this executor session."), 4)
        end
    end
end
function SylPhinBridge.Action(name)
    local ui = getgenv().SylPhinUI
    if name == "ShutdownScript" then
        GravityState.Shutdown()
        return
    elseif name == "ManualHop" then
        -- Take over any current hop phase and pause combat automation immediately.
        ManualHopRequested = true
        DeathHopRequested = false -- unlike death-hop, manual hop must respect combat risk
        Stay.Armed = true
        HopInterruptedByDanger = false
        StopChase()
        ResetTarget()
        HopPhase = "idle"
        HopPrepStartY = nil
        ServerHopCache.List = nil
        SafeCall(DoServerHop)
    elseif name == "ResetAllServerTotals" then
        if HUD.ResetAllServerTotals then HUD.ResetAllServerTotals() end
    elseif name == "AddComboSkill" then
        local entry = Settings.ComboPick
        local weapon, key = tostring(entry):match("^(.-):([%a])$")
        local selectedByWeapon = { Melee = Settings.MeleeSkills, Sword = Settings.SwordSkills, ["Blox Fruit"] = Settings.FruitSkills, Gun = Settings.GunSkills }
        if weapon and key and type(selectedByWeapon[weapon]) == "table" and table.find(selectedByWeapon[weapon], string.upper(key)) then
            local order, exists = {}, false
            for _, item in ipairs(Settings.SkillOrder) do order[#order + 1] = item; if item == entry then exists = true end end
            if not exists and #order < 10 then order[#order + 1] = entry; SylPhinBridge.Set("SkillOrder", order) end
        elseif ui then
            ui.Notify(T("Select that skill below first"), 2)
        end
    elseif name == "ClearComboSkills" then
        SylPhinBridge.Set("SkillOrder", {})
    elseif name == "SaveConfig" then
        local ok = SaveConfig(false)
        if ui then ui.Notify(ok and T("Settings saved") or (LastSaveError or T("Settings could not be saved to a file")), 3) end
    elseif name == "LoadConfig" then
        local ok = LoadConfig(false)
        if ui then ui.Notify(ok and T("Settings loaded") or T("No saved settings were found"), 3) end
    elseif name == "ExportConfig" then ConfigExport.CopyToClipboard(ConfigExport.Text(Settings))
    elseif name == "DeleteConfig" then
        for _, path in ipairs({CONFIG_FILE, OLD_CONFIG_FILE, WORKSPACE_CONFIG_FILE, CONFIG_FALLBACK_FILE, LEGACY_CONFIG_FILE}) do
            GravityState.SafeDelFile(path)
        end
        local env = getgenv and getgenv()
        if type(env) == "table" then env.SylPhinConfigJSON = nil end
    end
end
RefreshSylPhinUI = function()
    local ui = getgenv().SylPhinUI
    if not ui or type(ui.Elements) ~= "table" then return end
    if type(ui.SetLanguage) == "function" then pcall(ui.SetLanguage, SylPhinBridge.Get("Language")) end
    if type(ui.SetScale) == "function" then pcall(ui.SetScale, SylPhinBridge.Get("UI_Scale")) end
    for flag, element in pairs(ui.Elements) do
        if element and type(element.Set) == "function" then
            local value = SylPhinBridge.Get(flag)
            if value ~= nil then pcall(element.Set, value) end
        end
    end
    if type(ui.SetTheme) == "function" then pcall(ui.SetTheme, SylPhinBridge.Get("Theme")) end
end
getgenv().SylPhinBridge = SylPhinBridge

task.spawn(function()
    local lastRosterUpdate = 0
    while GravityState.ScriptAlive do
        local ui = getgenv().SylPhinUI
        local menuOpen = ui and ui.Window and type(ui.Window.IsVisible) == "function" and ui.Window.IsVisible() == true
        local tickWait = GravityState.IsMobile and (menuOpen and 0.35 or 0.70) or (menuOpen and 0.15 or 0.25)
        task.wait(tickWait)
        if not GravityState.ScriptAlive then break end
        ui = getgenv().SylPhinUI
        if ui then
            menuOpen = ui.Window and type(ui.Window.IsVisible) == "function" and ui.Window.IsVisible() == true
            local state, status = "Idle", T("Auto Bounty off")
            if LastCaughtError and string.find(string.lower(LastCaughtError), "risk") then
                state, status = "Risk", tostring(LastCaughtError)
            elseif RJR.VEscapeActive then
                state, status = "Fleeing", T("Escaping Portal dimension")
            elseif FleeActive then
                state, status = "Fleeing", T("Escaping low health")
            elseif HopPhase and HopPhase ~= "idle" then
                state, status = "Hopping", T("Hopping to another server")
            elseif AutoBountyArmed and Settings.InfRange then
                state, status = "Hunting", T("Inf Range")
            elseif AutoBountyArmed and CurrentTarget then
                state, status = "Hunting", T("Chasing ") .. CurrentTarget.Name
            elseif AutoBountyArmed then
                state, status = "Hunting", T("Searching for targets")
            end
            local targetName, hp, distance, angle
            if CurrentTarget and CurrentTargetRoot then
                targetName = CurrentTarget.Name
                local hum = CurrentTarget.Character and CurrentTarget.Character:FindFirstChildOfClass("Humanoid")
                if hum and hum.MaxHealth > 0 then hp = hum.Health / hum.MaxHealth end
                local myRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
                if myRoot then
                    local delta = CurrentTargetRoot.Position - myRoot.Position
                    distance = delta.Magnitude
                    angle = math.atan2(delta.Z, delta.X)
                end
            end
            pcall(ui.SetStatus, state, status)
            pcall(ui.SetTarget, targetName, hp, distance, angle)
            if type(HUD.GetStats) == "function" then
                pcall(ui.SetStats, HUD.GetStats())
            end

            local rosterInterval = GravityState.IsMobile and (menuOpen and 1.5 or 4.0) or (menuOpen and 0.5 or 2.5)
            if os.clock() - lastRosterUpdate >= rosterInterval then
                lastRosterUpdate = os.clock()
                local roster = {}
                for _, player in ipairs(Players:GetPlayers()) do
                    if player ~= LocalPlayer then
                        local inRaid = IsPlayerInRaid(player)
                        local eligible, reason = EvaluateTarget(player)
                        local temporarilySkipped = TempSkipUntil[player] and os.clock() < TempSkipUntil[player]
                        local lockedOut = LockGuard.IsLockedOut(player)
                        if inRaid then
                            eligible, reason = false, "IN RAID"
                        elseif temporarilySkipped then
                            eligible, reason = false, "TEMP SKIP"
                        elseif lockedOut then
                            eligible, reason = false, "LOCKED OUT"
                        end
                        roster[#roster + 1] = {
                            UserId = player.UserId,
                            Name = player.Name,
                            DisplayName = player.DisplayName,
                            InRaid = inRaid,
                            IsTarget = player == CurrentTarget,
                            Eligible = eligible,
                            Reason = eligible and "ELIGIBLE" or tostring(reason or "SKIPPED"),
                        }
                    end
                end
                table.sort(roster, function(a, b)
                    if a.IsTarget ~= b.IsTarget then return a.IsTarget end
                    if a.InRaid ~= b.InRaid then return a.InRaid end
                    return string.lower(a.Name) < string.lower(b.Name)
                end)
                pcall(ui.SetPlayers, roster)
            end
        end
    end
end)

-- ============================================================================
-- EXTERNAL UI LOADER (Loads SylPhin_UI.lua from GitHub Raw URL or local file)
-- ============================================================================
do
    local function NotifyFallback(title, text)
        warn("[" .. tostring(title) .. "] " .. tostring(text))
        pcall(function()
            game:GetService("StarterGui"):SetCore("SendNotification", {
                Title = tostring(title),
                Text = tostring(text),
                Duration = 8,
            })
        end)
    end

    local function NormalizeGitHubRawUrl(url)
        if type(url) ~= "string" then return "" end
        url = url:gsub("^%s+", ""):gsub("%s+$", "")
        -- Auto-convert standard github.com/.../blob/... links to raw.githubusercontent.com
        url = url:gsub("^https://github%.com/([^/]+)/([^/]+)/blob/", "https://raw.githubusercontent.com/%1/%2/")
        return url
    end

    local function FetchRemoteUI(url)
        local fetchUrl = url
        if type(fetchUrl) == "string" and fetchUrl:find("raw%.githubusercontent%.com") and not fetchUrl:find("?", 1, true) then
            fetchUrl = fetchUrl .. "?v=" .. tostring(math.floor(os.time() / 30))
        end
        -- On iOS executors, try HTTP request functions or game:HttpGet cleanly on a scheduler coroutine.
        local okGet, body = pcall(function()
            return game:HttpGet(fetchUrl)
        end)
        if okGet and type(body) == "string" and body ~= "" then
            return body, nil
        end
        local requestFn = (type(http) == "table" and http.request)
            or http_request
            or request
            or (not GravityState.IsMobile and type(syn) == "table" and syn.request)
        if type(requestFn) == "function" then
            local okReq, resp = pcall(requestFn, { Url = fetchUrl, Method = "GET" })
            local reqBody = okReq and type(resp) == "table" and (resp.Body or resp.body) or nil
            if type(reqBody) == "string" and reqBody ~= "" then
                return reqBody, nil
            end
        end
        return nil, tostring(body or "HttpGet failed")
    end

    local function ReadLocalFallbackUI()
        for _, candidate in ipairs({ "SylPhin_UI.lua", "AutoBountyMain/SylPhin_UI.lua", "workspace/SylPhin_UI.lua" }) do
            local content = GravityState.SafeReadFile(candidate)
            if content and content ~= "" then
                return content, candidate
            end
        end
        return nil
    end

    local uiLoadingBusy = false
    local function LoadSylPhinUI()
        if uiLoadingBusy then return false end
        uiLoadingBusy = true

        local okRun, runErr = pcall(function()
            local configDeadline = tick() + 15
            while ConfigLoading and tick() < configDeadline do
                task.wait(0.05)
            end

            local uiEnv = (getgenv and getgenv()) or _G
            if type(uiEnv) == "table" then
                uiEnv.SylPhinUIInitializing = true
            end

            local mobile = Stay.IsMobile()
            if type(uiEnv) == "table" then
                uiEnv.SylPhinIsMobile = mobile
            end
            if Settings.InfRangeMode == "Both (PC only)" then
                Settings.InfRangeMode = "Both"
            elseif Settings.InfRangeMode == "Electric Claw (PC only)" then
                Settings.InfRangeMode = "Electric Claw"
            end

            -- Minimize automatically ONLY after an actual server hop, not on manual execution.
            pcall(function()
                local path = "sylphin_hop_minimize_" .. tostring(LocalPlayer.UserId) .. ".txt"
                local rawStamp = GravityState.SafeReadFile(path)
                local stamp = rawStamp and tonumber(rawStamp) or nil
                if stamp and stamp > 0 and (os.time() - stamp <= 180) then
                    if type(uiEnv) == "table" then
                        uiEnv.AutoBountyMinimizeOnResume = true
                    end
                end
                if GravityState.SafeIsFile(path) then
                    GravityState.SafeWriteFile(path, "0")
                end
            end)

            local rawUrl = NormalizeGitHubRawUrl(type(uiEnv) == "table" and uiEnv.SYLPHIN_UI_URL or "")
            local uiSource, sourceLabel = nil, nil

            if rawUrl ~= "" and rawUrl ~= "PASTE_RAW_GITHUB_UI_URL_HERE" then
                local fetched, fetchErr = FetchRemoteUI(rawUrl)
                if fetched then
                    local trimmed = fetched:sub(1, 200)
                    if trimmed:match("^%s*404:%s*Not%s*Found") then
                        NotifyFallback("SylPhin UI", "Link GitHub UI trả về 404 (kiểm tra lại link Raw hoặc mở Public repo).")
                    elseif trimmed:lower():match("^%s*<!doctype%s+html") or trimmed:lower():match("^%s*<html") then
                        NotifyFallback("SylPhin UI", "Link UI trả về trang HTML thay vì code Lua. Hãy dùng link Raw GitHub!")
                    else
                        uiSource = fetched
                        sourceLabel = rawUrl
                    end
                else
                    NotifyFallback("SylPhin UI", "Không tải được UI từ GitHub: " .. tostring(fetchErr))
                end
            end

            if not uiSource then
                local localContent, localPath = ReadLocalFallbackUI()
                if localContent then
                    uiSource = localContent
                    sourceLabel = localPath
                elseif rawUrl == "" or rawUrl == "PASTE_RAW_GITHUB_UI_URL_HERE" then
                    NotifyFallback("SylPhin UI", "Bạn chưa dán link Raw GitHub của SylPhin_UI.lua vào UI_GITHUB_URL ở đầu script!")
                end
            end

            if uiSource then
                if type(loadstring) ~= "function" then
                    NotifyFallback("SylPhin UI", "Executor hiện tại không hỗ trợ hàm loadstring!")
                else
                    local uiChunk, compileErr = loadstring(uiSource, "SylPhin_UI")
                    if not uiChunk then
                        NotifyFallback("SylPhin UI", "Lỗi biên dịch UI (" .. tostring(sourceLabel) .. "): " .. tostring(compileErr))
                    else
                        local uiOk, uiError = pcall(uiChunk)
                        if uiOk then
                            pcall(function()
                                local ui = type(uiEnv) == "table" and uiEnv.SylPhinUI or nil
                                local modeDrop = ui and ui.Elements and ui.Elements.InfRangeMode
                                if modeDrop and type(modeDrop.SetValues) == "function" then
                                    modeDrop.SetValues({ "Both", "DragonHeart", "Electric Claw" })
                                end
                            end)
                            if RefreshSylPhinUI then
                                pcall(RefreshSylPhinUI)
                            end
                        else
                            NotifyFallback("SylPhin UI", "Lỗi khởi tạo UI: " .. tostring(uiError))
                        end
                    end
                end
            end

            if type(uiEnv) == "table" then
                uiEnv.SylPhinUIInitializing = nil
            end
            if SaveConfig then
                pcall(SaveConfig, true)
            end
        end)

        uiLoadingBusy = false
        if not okRun then
            NotifyFallback("SylPhin UI", "Lỗi nạp UI: " .. tostring(runErr))
            return false
        end
        return true
    end

    local env = (getgenv and getgenv()) or _G
    if type(env) == "table" then
        env.SylPhinLoadUI = LoadSylPhinUI
    end
    -- Spawn UI loading on a clean scheduler coroutine so the executor's root C-frame unwinds
    -- immediately instead of holding a C-stack open across task.wait + game:HttpGet on iOS.
    task.spawn(function()
        task.wait(0.35)
        if GravityState.ScriptAlive then
            LoadSylPhinUI()
        end
    end)
end
end)()
