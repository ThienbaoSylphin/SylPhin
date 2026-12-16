if not game:IsLoaded() then game.Loaded:Wait() end
repeat task.wait() until game:GetService("Players").LocalPlayer
task.wait(5) -- let the game settle before the script starts
if _G.RJR_HUB_autobounty_Loaded then
	return
end

_G.RJR_HUB_autobounty_Loaded = true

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

-- Tap hotkeys 1, 2, 3, and 4 once shortly after joining a server.
task.spawn(function()
    task.wait(math.random(6, 7))
    for _, keyCode in ipairs({Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four}) do
        if GravityState and not GravityState.ScriptAlive then break end
        pcall(function() VirtualInputManager:SendKeyEvent(true, keyCode, false, game) end)
        task.wait(0.08)
        pcall(function() VirtualInputManager:SendKeyEvent(false, keyCode, false, game) end)
        task.wait(0.12)
    end
end)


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

-- [CHANGED] Read SetCooldown and invoke the Gravity RemoteFunction.
;(function()
    local GTP = GravityState.GTP
    local function cooldownBar()
        local ok, bar = pcall(function()
            local pg = LocalPlayer:FindFirstChild("PlayerGui")
            local main = pg and pg:FindFirstChild("Main")
            local skills = main and main:FindFirstChild("Skills")
            local gravity = skills and skills:FindFirstChild("Gravity-Gravity")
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
            if not char or not hum or not char:FindFirstChild("Gravity-Gravity") then return false end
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

    local function findGravityTool(char)
        local tool = char and char:FindFirstChild("Gravity-Gravity")
        if tool and tool:IsA("Tool") then return tool end
        local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
        tool = backpack and backpack:FindFirstChild("Gravity-Gravity")
        if tool and tool:IsA("Tool") then return tool end
        return nil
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
                        and item.Name ~= "Gravity-Gravity"
                        and not item.Name:lower():find("gravity", 1, true) then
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
            return tool.Parent == char or char:FindFirstChild("Gravity-Gravity") ~= nil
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
                tool = char:FindFirstChild("Gravity-Gravity")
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
        self.Render3DDisabled = disabled
        pcall(function()
            RunService:Set3dRenderingEnabled(not disabled)
        end)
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
        if not Boost.ShakerHooked then
            Boost.ShakerHooked = true
            task.spawn(function()
                local ok, shaker = pcall(function()
                    local util = ReplicatedStorage:WaitForChild("Util", 10)
                    local mod = util and util:WaitForChild("CameraShaker", 10)
                    return mod and require(mod)
                end)
                if ok and type(shaker) == "table" then
                    for _, fnName in ipairs({ "Shake", "ShakeOnce", "ShakeSustain", "StartShake" }) do
                        local orig = shaker[fnName]
                        if type(orig) == "function" then
                            shaker[fnName] = function(selfObj, ...)
                                if Boost.Enabled then return end
                                return orig(selfObj, ...)
                            end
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
        if Boost.EffectHooked then return end
        Boost.EffectHooked = true
        task.spawn(function()
            local effMod = ReplicatedStorage:FindFirstChild("Effect") or ReplicatedStorage:WaitForChild("Effect", 10)
            if effMod and effMod:IsA("ModuleScript") then
                local ok, mod = pcall(require, effMod)
                if ok and type(mod) == "table" then
                    for _, fnName in ipairs({ "new", "Play", "Create", "Run", "Start" }) do
                        local orig = mod[fnName]
                        if type(orig) == "function" then
                            mod[fnName] = function(...)
                                if Boost.Enabled then return DUMMY_FX end
                                return orig(...)
                            end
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
        if not LOCKED_PARTS[obj] then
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
        if not LOCKED_GUIS[obj] then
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

    local function SweepEffectTemplates(self, runId, budget)
        local root = ReplicatedStorage:FindFirstChild("Effect")
        if not root then return end
        local t0 = os.clock()
        local list = root:GetDescendants()
        for i = 1, #list do
            if not self.Enabled or self.RunId ~= runId or not GravityState.ScriptAlive then return end
            local obj = list[i]
            if obj and obj.Parent then
                local cls = obj.ClassName
                if VFX_CLASSES[cls] then
                    DisableVFX(obj)
                elseif FX_GUI_CLASSES[cls] and not PROTECTED_GUI_NAMES[obj.Name] then
                    pcall(DisableGuiFX, obj)
                end
            end
            if i % 128 == 0 and os.clock() - t0 >= budget then
                task.wait()
                t0 = os.clock()
            end
        end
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
            local t0 = os.clock()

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
                        local list = child:GetDescendants()
                        list[#list + 1] = child
                        for i = 1, #list do
                            if not self.Enabled or self.RunId ~= runId or not GravityState.ScriptAlive then return end
                            local obj = list[i]
                            if obj and obj.Parent then
                                ProcessFXObject(obj)
                            end
                            if i % 96 == 0 and os.clock() - t0 >= budget then
                                task.wait()
                                t0 = os.clock()
                            end
                        end
                    end
                end
            end

            -- Characters / Enemies / NPCs / Boats: kill VFX & shadows (plus accessories/sounds at Level 2)
            for _, folder in ipairs({ Cache.Characters, Cache.Enemies, Cache.NPCs, Cache.Boats }) do
                if folder and folder.Parent then
                    local list = folder:GetDescendants()
                    for i = 1, #list do
                        if not self.Enabled or self.RunId ~= runId or not GravityState.ScriptAlive then return end
                        local obj = list[i]
                        if obj and obj.Parent then
                            local cls = obj.ClassName
                            if VFX_CLASSES[cls] then
                                DisableVFX(obj)
                            else
                                pcall(ApplyEntityObject, obj)
                            end
                        end
                        if i % 128 == 0 and os.clock() - t0 >= budget then
                            task.wait()
                            t0 = os.clock()
                        end
                    end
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
                    local list = top:GetDescendants()
                    list[#list + 1] = top
                    for i = 1, #list do
                        if not self.Enabled or self.RunId ~= runId or not GravityState.ScriptAlive then return end
                        local obj = list[i]
                        if obj and obj.Parent then
                            ProcessFXObject(obj)
                        end
                        if i % 128 == 0 and os.clock() - t0 >= budget then
                            task.wait()
                            t0 = os.clock()
                        end
                    end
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
            if not self.FlagApplied and type(setfflag) == "function" then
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
                if type(sethiddenproperty) == "function" then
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
            if terrain and self.DecorationHidden and type(sethiddenproperty) == "function" then
                pcall(sethiddenproperty, terrain, "Decoration", true)
                self.DecorationHidden = false
            end
            if self.FlagApplied then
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

pcall(function()
    for _, conn in pairs(getconnections(LocalPlayer.Idled)) do
        conn:Disable()
    end
end)
GravityState.Track(LocalPlayer.Idled:Connect(function()
    if not GravityState.ScriptAlive then return end
    VirtualUser:CaptureController()
    VirtualUser:ClickButton2(Vector2.new())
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

local function IsInFriendlyPvp(plr)
    if not plr then return false end
    local session = plr:FindFirstChild("PvpSessionComponent", true)
        or (plr.Character and plr.Character:FindFirstChild("PvpSessionComponent", true))
    if not session then return false end
    local pointer = session:FindFirstChild("pvpArenaPointer")
    -- Any bound arena session is excluded, regardless of team/player count or match phase.
    return pointer ~= nil and pointer.Value ~= nil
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

-- Detect the game's active raid flags on the player or character.
-- Any active raid flag excludes that player from bounty target selection.
local RAID_KEYWORD = "raid"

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

local function IsPlayerInRaid(plr)
    return GetRaidState(plr) ~= nil
end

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
    if Aim.MouseHookInstalled then return true end
    if type(getrawmetatable) ~= "function" or type(setreadonly) ~= "function" then return false end
    local mod = ReplicatedStorage:FindFirstChild("Mouse")
    if not mod then return false end
    local okRequire, mouseMod = pcall(require, mod)
    if not okRequire or type(mouseMod) ~= "table" then return false end
    local ok = pcall(function()
        local store = { Hit = rawget(mouseMod, "Hit"), Target = rawget(mouseMod, "Target") }
        local mt = getrawmetatable(mouseMod) or {}
        setreadonly(mt, false)
        rawset(mouseMod, "Hit", nil)
        rawset(mouseMod, "Target", nil)
        mt.__index = function(self, key)
            if Aim.Position then
                if key == "Hit" then return Aim.Pos or CFrame.new(Aim.Position) end
                if key == "Target" and Aim.Part then return Aim.Part end
            end
            local value = rawget(self, key)
            if value ~= nil then return value end
            return store[key]
        end
        mt.__newindex = function(self, key, value)
            if key == "Hit" or key == "Target" then
                store[key] = value
            else
                rawset(self, key, value)
            end
        end
        setreadonly(mt, true)
        Aim.MouseMod = mouseMod
        Aim.MouseStore = store
        Aim.MouseMT = mt
        Aim.MouseHookInstalled = true
    end)
    return ok
end

local function InstallGameMouseHook()
    if Aim.GameHookReady then return true end
    if type(getrawmetatable) ~= "function" or type(newcclosure) ~= "function" then return false end
    local mouse = LocalPlayer:GetMouse()
    if not mouse then return false end
    local gmt = getrawmetatable(game)
    if not gmt then return false end
    local ok = pcall(function()
        setreadonly(gmt, false)
        local oldIndex = gmt.__index
        gmt.__index = newcclosure(function(self, key)
            local targetPos = Aim.Position
            if targetPos and self == mouse and not checkcaller() then
                local cam = Workspace.CurrentCamera
                local camPos = cam and cam.CFrame.Position or nil
                if key == "Hit" then return Aim.Pos or CFrame.new(targetPos) end
                if key == "Target" then return Aim.Part end
                if camPos then
                    local dir = targetPos - camPos
                    if key == "UnitRay" then return Ray.new(camPos, dir.Unit) end
                    if key == "Origin" then return CFrame.new(camPos) end
                    if key == "Direction" then return dir.Unit end
                end
            end
            if type(oldIndex) == "function" then return oldIndex(self, key) end
            if type(oldIndex) == "table" then return oldIndex[key] end
            return nil
        end)
        setreadonly(gmt, true)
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
end

local function StopTween()
    if ActiveTween then
        ActiveTween:Cancel()
        ActiveTween = nil
    end
end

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

local function NoclipStart()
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

local function NoclipStop()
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
local RE_EXECUTE_URL = "https://raw.githubusercontent.com/ThienbaoSylphin/SylPhin/refs/heads/main/Auto_Bounty_SylPhin_Optimized%20(1).lua"
HUD.ReExecuteUrl = RE_EXECUTE_URL
local SCRIPT_START_TICK = tick()
local env = getgenv and getgenv()
local TOTAL_FOLDER = "workspace/AutoBountyMain"
local TOTAL_EARNED_FILE = TOTAL_FOLDER .. "/earned_total_" .. tostring(LocalPlayer.UserId) .. ".txt"
local TOTAL_RUNTIME_FILE = TOTAL_FOLDER .. "/earned_runtime_" .. tostring(LocalPlayer.UserId) .. ".txt"
local TOTAL_RUNTIME_BASE_FILE = TOTAL_FOLDER .. "/earned_runtime_base_" .. tostring(LocalPlayer.UserId) .. ".txt"
local function EnsureTotalFolder()
    local function ensure(path)
        local exists = false
        if type(isfolder) == "function" then
            local ok, result = pcall(isfolder, path)
            exists = ok and result == true
        end
        if not exists and type(makefolder) == "function" then pcall(makefolder, path) end
    end
    ensure("workspace")
    ensure(TOTAL_FOLDER)
end
local function ReadSavedNumber(path)
    if type(isfile) ~= "function" or type(readfile) ~= "function" then return nil end
    local ok, value = pcall(function() if isfile(path) then return readfile(path) end end)
    return ok and tonumber(value) or nil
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
local TotalEarned = MaxNumber(env and env.AutoBountyTotalEarned, ReadSavedNumber(TOTAL_EARNED_FILE))
local RunTimeCarry = MaxNumber(env and env.AutoBountyRunTime, env and env.AutoBountyTotalRuntime, ReadSavedNumber(TOTAL_RUNTIME_FILE))
local TotalRuntimeBase = math.clamp(MaxNumber(env and env.AutoBountyTotalRuntimeBase, ReadSavedNumber(TOTAL_RUNTIME_BASE_FILE)), 0, RunTimeCarry)
local TotalKills = MaxNumber(env and env.AutoBountyTotalKills, ReadSavedNumber(TOTAL_KILL_COUNT_FILE))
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
    elseif type(isfile) == "function" and type(readfile) == "function" then
        pcall(function()
            if not isfile(TOTAL_KILL_HISTORY_FILE) then return end
            for line in readfile(TOTAL_KILL_HISTORY_FILE):gmatch("[^\r\n]+") do
                local name, reward, kind = line:match("^([^\t]+)\t(%d+)\t([%a]+)$")
                if name then
                    RecentKills[#RecentKills + 1] = {Name = name, Reward = tonumber(reward) or 0, Kind = kind == "Honor" and "Honor" or "Bounty"}
                    if #RecentKills >= 5 then break end
                end
            end
        end)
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
        if type(writefile) == "function" then
            writefile(TOTAL_EARNED_FILE, string.format("%.0f", TotalEarned))
            writefile(TOTAL_RUNTIME_FILE, string.format("%.0f", currentRuntime))
            writefile(TOTAL_RUNTIME_BASE_FILE, string.format("%.0f", TotalRuntimeBase))
            writefile(TOTAL_KILL_COUNT_FILE, string.format("%.0f", TotalKills))
            local lines = {}
            for _, kill in ipairs(RecentKills) do
                local name = tostring(kill.Name):gsub("[\t\r\n]", " ")
                lines[#lines + 1] = name .. "\t" .. string.format("%.0f", tonumber(kill.Reward) or 0) .. "\t" .. (kill.Kind == "Honor" and "Honor" or "Bounty")
            end
            writefile(TOTAL_KILL_HISTORY_FILE, table.concat(lines, "\n"))
        end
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
    for page = 1, 100 do
        pending = pending + 1
        task.delay(page * 0.02, function()
            local ok, result = pcall(function() return browser:InvokeServer(page) end)
            if not ok then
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
    lines[#lines + 1] = string.format([[
local ok = pcall(function()
    loadstring(game:HttpGet(%q))()
end)
if not ok and isfile and isfile("SylPhinBounty.lua") then
    loadstring(readfile("SylPhinBounty.lua"))()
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
            pcall(function()
                writefile("sylphin_hop_minimize_" .. LocalPlayer.UserId .. ".txt", tostring(os.time()))
            end)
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

local function StartAutoKenLoop()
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
    local code = Enum.KeyCode.E
    VirtualInputManager:SendKeyEvent(true, code, false, game)
    task.wait(0.1)
    VirtualInputManager:SendKeyEvent(false, code, false, game)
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
end

StartAutoKenLoop()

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

local function StartV3Loop()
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
end

StartV3Loop()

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
                pcall(function()
                    VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Y, false, game)
                    task.wait(0.05)
                    VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Y, false, game)
                end)
                -- Retry frequently until RaceTransformed becomes true; no enemy proximity gate.
                nextV4Attempt = tick() + 0.75
            else
                nextV4Attempt = tick() + 1
            end
        end
    end)
end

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
    InstallAimHooks()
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
    if FleeActive or RJR.VEscapeActive or RJR.PortalTPActive or HopActive() then return end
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
    task.spawn(function()
        pcall(function()
            local locFolder = ReplicatedStorage:WaitForChild("Localization", 10)
            local autoLoc = locFolder and locFolder:WaitForChild("AutoLocalizer", 10)
            if autoLoc then
                Localizer = require(autoLoc)
            end
        end)
    end)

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
        if NormalizeGatewayText(object.Text) == expected then
            return true
        end
        if Localizer and Localizer.getSource then
            local ok, src = pcall(Localizer.getSource, object)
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
        if type(getconnections) == "function" and IsGuiVisible(button) then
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
        if not Settings.FastAttack then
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
    local n = tool.Name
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
        if not Settings.FruitM1 then
            task.wait(0.3)
            continue
        end
        task.wait(0.1)
        if not GravityState.ScriptAlive or not Settings.FruitM1 then continue end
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
        if not Settings.VoidFruitM1 then
            task.wait(0.3)
            continue
        end
        task.wait(0.1)
        if not GravityState.ScriptAlive or not Settings.VoidFruitM1 then continue end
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
    if Dragon.Ready then return end
    if type(debug) ~= "table" or type(debug.getupvalues) ~= "function" then return end
    local ok = pcall(function()
        local controller = require(ReplicatedStorage:WaitForChild("Controllers"):WaitForChild("CombatController"))
        for _, value in ipairs(debug.getupvalues(controller.Attack)) do
            if type(value) == "function" then
                for i, upvalue in ipairs(debug.getupvalues(value)) do
                    if upvalue == 727595 then
                        Dragon.ShootFunc = value
                        Dragon.Index = { u25 = i - 3, u21 = i - 2, u24 = i - 1, u20 = i, u22 = i + 1, u23 = i + 2, u26 = i + 3 }
                        break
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
        if not Settings.Dragonstorm or ManualHopRequested then
            task.wait(0.25)
            continue
        end
        task.wait()
        if not GravityState.ScriptAlive or ManualHopRequested or not Settings.Dragonstorm or IsWeaponLocked() then continue end
        local char = LocalPlayer.Character
        local tool = char and char:FindFirstChildOfClass("Tool")
        if not tool or tool.Name ~= "Dragonstorm" then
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
        ["DH Only"] = "DH", ["EC Only"] = "EC",
    }

    -- Same platform test as the device-detect script: GetPlatform first, then touch-only fallback.
    function Stay.IsMobile()
        local uis = game:GetService("UserInputService")
        local ok, platform = pcall(uis.GetPlatform, uis)
        if ok and platform then
            if platform == Enum.Platform.IOS or platform == Enum.Platform.Android then return true end
            if platform == Enum.Platform.Windows or platform == Enum.Platform.OSX
                or platform == Enum.Platform.Linux then return false end
        end
        local pg = LocalPlayer:FindFirstChild("PlayerGui")
        if pg and pg:FindFirstChild("TouchGui") then return true end
        return uis.TouchEnabled and not uis.KeyboardEnabled and not uis.MouseEnabled
    end
    local DHZ, emptySince, anchorChar, anchorPos = nil, nil, nil, nil
    local hasEnemy = false
    local lockConns = {}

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
            EquipRetry = 0.22, EquipSettle = 0.20, PostDHSwapDelay = 0.15,
            ECChargeTime = 1.0, ECSpamInterval = 0.16, ECTimeout = 6.0,
            CooldownLag = 0.85, SettleTime = 0.15, HoldTime = 0.1,
            CastTimeout = 3, GuardTime = 1, HoldName = "FarmVelocity",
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
        local lastLoadTry = 0
        local function living()
            local char = player.Character
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            local root = char and char:FindFirstChild("HumanoidRootPart")
            if hum and root and hum.Health > 0 then return hum, root end
            return nil, nil
        end
        local function findTool(name)
            local char, backpack = player.Character, player:FindFirstChildOfClass("Backpack")
            return char and char:FindFirstChild(name) or backpack and backpack:FindFirstChild(name)
        end
        local function hasAnyTool()
            local char = player.Character
            if char and char:FindFirstChildOfClass("Tool") then return true end
            local bp = player:FindFirstChildOfClass("Backpack")
            return bp ~= nil and bp:FindFirstChildOfClass("Tool") ~= nil
        end
        local function ensureSword(mine)
            local sword = findTool(CONFIG.Sword)
            if sword then return sword end
            local startSess = mine or session
            local waitEnd = os.clock() + 0.6
            while session == startSess and not hasAnyTool() and os.clock() < waitEnd do task.wait(0.05) end
            sword = findTool(CONFIG.Sword)
            if sword then return sword end
            if session ~= startSess then return nil end
            if os.clock() - lastLoadTry < 2 then return nil end
            lastLoadTry = os.clock()
            local remotes = ReplicatedStorage:FindFirstChild("Remotes")
            local comm = remotes and remotes:FindFirstChild("CommF_")
            if comm then pcall(comm.InvokeServer, comm, "LoadItem", CONFIG.Sword) end
            local appearEnd = os.clock() + 1.5
            while session == startSess and os.clock() < appearEnd do
                sword = findTool(CONFIG.Sword)
                if sword then return sword end
                task.wait(0.05)
            end
            return findTool(CONFIG.Sword)
        end
        local function ensureMelee(mine)
            local melee = findTool(CONFIG.Melee)
            if melee then return melee end
            local startSess = mine or session
            local waitEnd = os.clock() + 0.6
            while session == startSess and not hasAnyTool() and os.clock() < waitEnd do task.wait(0.05) end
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
            local style = skills:FindFirstChild(CONFIG.Melee)
            if not style then
                for _, child in ipairs(skills:GetChildren()) do
                    if child.Name:lower():find("electric", 1, true) then style = child break end
                end
            end
            local zBtn = style and style:FindFirstChild("Z")
            local cd = zBtn and zBtn:FindFirstChild("Cooldown")
            if cd and cd:IsA("GuiObject") and cd.Visible then return cd.Size.X.Scale * cd.Size.Y.Scale end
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
        local function pressZ() sendZ(true); sendZ(false) end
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
                if stayed and session == startSess and (not requireSpot or spot) then return true end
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
            local module = require(ReplicatedStorage:WaitForChild("Mouse", 10))
            local hit = module.Hit
            if hit and hit.Position == spot then return end
            local lock = setreadonly or function() end
            local mt = (getrawmetatable or getmetatable)(module)
            if mt then lock(mt, false) else mt = {}; setmetatable(module, mt) end
            local real = rawget(module, "Hit")
            local oldIndex, oldNewindex = mt.__index, mt.__newindex
            mt.__index = function(self, key)
                if key == "Hit" then
                    local pos = genv.__DHZAim and genv.__DHZAim()
                    if pos then return CFrame.new(pos) end
                    if real ~= nil then return real end
                end
                if type(oldIndex) == "function" then return oldIndex(self, key) end
                return oldIndex and oldIndex[key]
            end
            mt.__newindex = function(self, key, value)
                if key == "Hit" and (real ~= nil or not oldNewindex) then real = value
                elseif type(oldNewindex) == "function" then oldNewindex(self, key, value)
                else rawset(oldNewindex or self, key, value) end
            end
            rawset(module, "Hit", nil)
            lock(mt, true)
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
                    nextPress = now + 0.1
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

    -- Load Dragonstorm if missing and hold it until the Z cast swaps tools.
    local function equipDragonstorm(char)
        local function find()
            local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
            return char:FindFirstChild("Dragonstorm") or (backpack and backpack:FindFirstChild("Dragonstorm"))
        end
        local tool = find()
        if not tool then
            pcall(function()
                ReplicatedStorage.Remotes.CommF_:InvokeServer("LoadItem", "Dragonstorm")
            end)
            local deadline = tick() + 1.5
            repeat task.wait(0.05); tool = find() until tool or tick() > deadline
        end
        local hum = char:FindFirstChildOfClass("Humanoid")
        if tool and hum and tool.Parent ~= char then
            pcall(hum.EquipTool, hum, tool)
            task.wait(0.25)
        end
    end

    local function cycle()
        local char = LocalPlayer.Character
        local function ok() return ready() and aliveOn(char) end
        if not ok() then return end
        if not DHZ then
            DHZ = loadDHZ()
            DHZ.IsBlocked = function() return not ready() end
        end
        -- Mobile can only run DragonHeart; Electric Claw / Both are PC-only.
        local mode = Stay.IsMobile() and "DH" or (MODES[Settings.InfRangeMode] or "BOTH")
        DHZ.SetMode(mode)
        InstallAimHooks()

        equipDragonstorm(char)
        if not ok() then return end
        if not DHZ.EquipStartingTool() then
            warn("[SylPhin Inf Range] Dragonheart / Electric Claw not found")
            task.wait(1)
            return
        end

        pressKey(Enum.KeyCode.T)
        task.wait(0.2)
        while ok() and DHZ.GetCooldown() > LOCK_LEAD do
            RunService.Heartbeat:Wait()
        end
        if not ok() then return end

        -- Lift only out of a safe zone, decided once per character so lifts never stack.
        if anchorChar ~= char then
            local p = char.HumanoidRootPart.Position
            anchorChar = char
            anchorPos = Vector3.new(math.round(p.X), math.ceil(p.Y), math.round(p.Z))
            if inSafeZone(char) then anchorPos += LIFT end
        end
        lockAt(anchorPos, char)
        -- J toggles Buso: skip it when Auto Buso already turned it on.
        if not char:FindFirstChild("HasBuso") then pressKey(Enum.KeyCode.J) end
        task.wait(0.15)
        if not ok() then return end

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
            task.wait(1)
            return
        end

        char:FindFirstChildOfClass("Humanoid").Health = 0
        local respawnDeadline = tick() + 30
        while AutoBountyArmed and Settings.InfRange and tick() < respawnDeadline
            and (LocalPlayer.Character == char or not aliveOn(LocalPlayer.Character)) do
            task.wait(0.05)
        end
        task.wait(0.2)
    end

    -- Live player list on the right side, visible while Auto Bounty + Inf Range are on.
    do
        local gui = Instance.new("ScreenGui")
        gui.Name = "SylPhinInfRangePlayers"
        gui.ResetOnSpawn = false
        gui.Enabled = false
        local parent = (gethui and gethui()) or game:GetService("CoreGui")
        local old = parent:FindFirstChild(gui.Name)
        if old then old:Destroy() end
        if not pcall(function() gui.Parent = parent end) then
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
            task.wait(0.1)
            if GravityState.ScriptAlive and ready() and hasEnemy then
                local success, err = pcall(cycle)
                release()
                if DHZ then DHZ.Stop() end
                if not success then
                    warn("[SylPhin Inf Range] " .. tostring(err))
                    task.wait(1)
                end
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

local function StartAntiSit()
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
end

StartAntiSit()

do
    local function CheckAndDestroyLava(v)
        if not v then return end
        local name = v.Name
        if name == "Lava" then
            pcall(function() v:Destroy() end)
        elseif name == "LavaParts" then
            local parent = v.Parent
            if parent then
                local pName = parent.Name
                if pName == "CircleIsland" or pName == "GhostShipInterior" then
                    local grandParent = parent.Parent
                    if grandParent and grandParent.Name == "Map" then
                        pcall(function() v:Destroy() end)
                    end
                end
            end
        end
    end

    local function SweepLavaChunked(container)
        if not container then return end
        local ok, list = pcall(container.GetDescendants, container)
        if not ok or type(list) ~= "table" then return end
        local started = os.clock()
        for i = 1, #list do
            if not GravityState.ScriptAlive then return end
            CheckAndDestroyLava(list[i])
            if i % 800 == 0 and os.clock() - started >= 0.0025 then
                task.wait()
                started = os.clock()
            end
        end
    end

    pcall(function()
        GravityState.Track(Workspace.DescendantAdded:Connect(CheckAndDestroyLava))
        GravityState.Track(ReplicatedStorage.DescendantAdded:Connect(CheckAndDestroyLava))
    end)

    task.spawn(function()
        SweepLavaChunked(Workspace:FindFirstChild("Map") or Workspace)
        SweepLavaChunked(ReplicatedStorage)
    end)
end

GravityState.Track(Players.PlayerRemoving:Connect(function(plr)
    if plr == CurrentTarget then
        ResetTarget()
    end
end))

local ESPObjects = {}

local function RemoveESP(p)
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

local DEFAULT_SKILL_HOLD = 0.1

local HttpService = game:GetService("HttpService")
local CONFIG_FOLDER = "workspace/AutoBountyMain"
local OLD_CONFIG_FOLDER = "AutoBountyMain"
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
local CONFIG_FALLBACK_FILE = CONFIG_FOLDER .. "/config_backup_" .. ACCOUNT_TAG .. ".json"
local OLD_CONFIG_FILE = OLD_CONFIG_FOLDER .. "/config_" .. ACCOUNT_TAG .. ".json"

local function EnsureConfigFolder()
    if type(makefolder) ~= "function" then return false end
    local function ensure(path)
        local exists = false
        if type(isfolder) == "function" then
            local ok, result = pcall(isfolder, path)
            exists = ok and result == true
        end
        if not exists then pcall(makefolder, path) end
    end
    ensure("workspace")
    ensure(CONFIG_FOLDER)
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
        local ok3, err3 = pcall(writefile, CONFIG_FALLBACK_FILE, encoded)
        if ok3 then
            CONFIG_FILE = CONFIG_FALLBACK_FILE
            ok2, err = true, nil
        else
            err = tostring(err) .. T(" / fallback failed too: ") .. tostring(err3)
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
    if not raw and type(isfile) == "function" and type(readfile) == "function" then
        if isfile(CONFIG_FILE) then
            source = CONFIG_FILE
        elseif isfile(CONFIG_FALLBACK_FILE) then
            source = CONFIG_FALLBACK_FILE
        elseif isfile(OLD_CONFIG_FILE) then
            source = OLD_CONFIG_FILE
        elseif isfile(LEGACY_CONFIG_FILE) then
            source = LEGACY_CONFIG_FILE
        end
        if source then
            local ok, contents = pcall(readfile, source)
            if ok and type(contents) == "string" and contents ~= "" then raw = contents end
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
    if key == "UI_Scale" then return math.clamp(tonumber(Settings.UI_Scale) or 100, 50, 130) end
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
        if Stay.IsMobile() and tostring(value) ~= "DragonHeart" and tostring(value) ~= "DH Only" then
            Settings.InfRangeMode = "DragonHeart"
            local env = getgenv and getgenv()
            local ui = type(env) == "table" and env.SylPhinUI or nil
            local dropdown = ui and ui.Elements and ui.Elements.InfRangeMode
            if dropdown and type(dropdown.Set) == "function" then pcall(dropdown.Set, "DragonHeart") end
            if ui and type(ui.Notify) == "function" then pcall(ui.Notify, T("Electric Claw and Both are only available on PC"), 3) end
        else
            Settings.InfRangeMode = value
        end
    elseif flag == "UI_Scale" then
        Settings.UI_Scale = math.clamp(math.floor(tonumber(value) or 100), 50, 130)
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
        for _, path in ipairs({CONFIG_FILE, CONFIG_FALLBACK_FILE, OLD_CONFIG_FILE, LEGACY_CONFIG_FILE}) do
            if type(delfile) == "function" and type(isfile) == "function" and isfile(path) then pcall(delfile, path) end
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
        task.wait(menuOpen and 0.15 or 0.25)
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

            local rosterInterval = menuOpen and 0.5 or 2.5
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

-- The UI source is compiled as its own chunk to avoid sharing the backend's locals.
pcall(function()
    -- Load persisted settings before controls initialize, so UI defaults cannot overwrite them.
    local configDeadline = tick() + 15
    while ConfigLoading and tick() < configDeadline do task.wait(0.05) end
    local uiEnv = getgenv and getgenv()
    if type(uiEnv) == "table" then uiEnv.SylPhinUIInitializing = true end
    ;(function()
        local mobile = Stay.IsMobile()
        getgenv().SylPhinIsMobile = mobile
        if mobile and Settings.InfRangeMode ~= "DragonHeart" then Settings.InfRangeMode = "DragonHeart" end
        -- Auto Bounty resumed from saved settings: start minimized.
        if AutoBountyArmed then getgenv().AutoBountyMinimizeOnResume = true end
        local path = "sylphin_hop_minimize_" .. LocalPlayer.UserId .. ".txt"
        local ok, stamp = pcall(function() return tonumber(readfile(path)) end)
        if not ok or not stamp then return end
        -- Only a recent hop counts; a later manual run opens normally.
        if os.time() - stamp <= 180 then getgenv().AutoBountyMinimizeOnResume = true end
        pcall(function() writefile(path, "0") end)
    end)()

    local uiChunk = loadstring([====[
--[==[
    SYLPHIN AUTO BOUNTY  -  UI (SylPhinUI edition)
    Made by SylPhin. Left Ctrl toggles the menu, the floating "S" orb reopens it.

    The UI only talks to the backend through getgenv().SylPhinBridge:
        Get(flag) / Set(flag, value) / Action(name)

    Public API exported as getgenv().SylPhinUI:
        UI.Elements[flag].Set(value)      -- display only, never calls the bridge
        UI.Elements[flag].SetLocked(bool) / .SetTitle(text) / .SetMin(n)
        UI.SetStatus(state, text)          -- Idle | Hunting | Fleeing | Hopping | Risk
        UI.SetTarget(name, hp, studs, angle)
        UI.SetStats({Bounty, Earned, TotalEarned, Runtime, TotalRuntimeBase, KillCount,
                     RecentKills, Stay, StayLimit, Players})
        UI.SetPlayers(roster)
        UI.Notify(text, duration)
        UI.SetOpen(bool) / UI.SetLocked(flag, bool) / UI.SetTitle(flag, text) / UI.SetTheme(name)
        UI.Destroy()
    Performance: no RenderStepped / Heartbeat loops. Telemetry calls only rewrite text
    that actually changed; tweens run on user actions or real state changes only.
]==]

local genv = (getgenv and getgenv()) or _G
if type(genv.SylPhinUI) == "table" and type(genv.SylPhinUI.Destroy) == "function" then
    pcall(genv.SylPhinUI.Destroy, true)
end

-- SylPhinUI library (embedded so the menu always matches this build)
local Library = (function()
--!nocheck
--[[
	==========================================================================
	 SylPhinUI  v1.0.0  —  Dark Modern Glass UI library for Roblox (Luau)
	 Built for: SylPhin | Blox Fruits
	--------------------------------------------------------------------------
	 Performance rules followed by this library:
	   • TweenService is only used on user interaction (hover, click, toggle,
	     tab switch, show/hide, toast). The previous tween on the same
	     instance + channel is always cancelled before a new one starts.
	   • No RenderStepped / Heartbeat loops for visuals, no BlurEffect,
	     no particles, no multi-layer shadows.
	   • Dropdown option lists are built lazily (only when opened).
	   • Every connection is stored in Window.Connections and released by
	     Window.Destroy().
	   • Every public function accepts both "." and ":" call styles.
	==========================================================================
]]

local SylPhinUI = {
	Version = "1.0.0",
	Icons = {}, -- optional overrides: SylPhinUI.Icons["swords"] = "rbxassetid://123"
}

local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local TextService = game:GetService("TextService")
local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer

local VIETNAMESE = "Tiếng Việt"
local AUTO_X = Enum.AutomaticSize.X
local AUTO_Y = Enum.AutomaticSize.Y
local AUTO_NONE = Enum.AutomaticSize.None

local Theme = {
	Window = Color3.fromRGB(13, 13, 16),
	WindowTransparency = 0.03,
	Stroke = Color3.fromRGB(56, 48, 82),
	Panel = Color3.fromRGB(18, 18, 22),
	PanelStroke = Color3.fromRGB(38, 38, 47),
	Card = Color3.fromRGB(24, 24, 30),
	CardStroke = Color3.fromRGB(42, 42, 53),
	Element = Color3.fromRGB(31, 31, 39),
	ElementHover = Color3.fromRGB(41, 41, 52),
	Popup = Color3.fromRGB(20, 20, 26),
	Divider = Color3.fromRGB(40, 40, 50),
	Text = Color3.fromRGB(242, 242, 247),
	LabelText = Color3.fromRGB(208, 208, 218),
	SubText = Color3.fromRGB(150, 150, 165),
	Muted = Color3.fromRGB(102, 102, 118),
	Accent = Color3.fromRGB(150, 110, 255),
	AccentLight = Color3.fromRGB(205, 190, 255),
	Accent2 = Color3.fromRGB(100, 110, 250),
	AccentSoft = Color3.fromRGB(44, 34, 76),
	Off = Color3.fromRGB(54, 54, 67),
	Knob = Color3.fromRGB(206, 206, 216),
	Danger = Color3.fromRGB(235, 72, 72),
	DangerSoft = Color3.fromRGB(72, 30, 36),
}
SylPhinUI.Theme = Theme

-- Accent presets: SylPhinUI.CreateWindow({ Theme = "Ember" }) for the warm look of the reference
SylPhinUI.Themes = {
	Violet = {
		Accent = Color3.fromRGB(150, 110, 255),
		AccentLight = Color3.fromRGB(205, 190, 255),
		Accent2 = Color3.fromRGB(100, 110, 250),
		AccentSoft = Color3.fromRGB(44, 34, 76),
		Stroke = Color3.fromRGB(56, 48, 82),
	},
	Ember = {
		Accent = Color3.fromRGB(240, 150, 110),
		AccentLight = Color3.fromRGB(255, 208, 186),
		Accent2 = Color3.fromRGB(225, 105, 90),
		AccentSoft = Color3.fromRGB(64, 40, 32),
		Stroke = Color3.fromRGB(78, 54, 44),
	},
	Ocean = {
		Accent = Color3.fromRGB(96, 165, 250),
		AccentLight = Color3.fromRGB(191, 219, 254),
		Accent2 = Color3.fromRGB(129, 110, 250),
		AccentSoft = Color3.fromRGB(28, 42, 72),
		Stroke = Color3.fromRGB(44, 56, 86),
	},
}

local Fonts = {
	Regular = Enum.Font.Gotham,
	Medium = Enum.Font.GothamMedium,
	Bold = Enum.Font.GothamBold,
}

local Runtime = { Lite = false }

-- Library-owned words (Window.Dictionary always wins over these)
local BuiltinWords = {
	General = "Chung",
	None = "Không có",
	["Search..."] = "Tìm kiếm...",
	["No options"] = "Không có lựa chọn",
	["Close SylPhin?"] = "Tắt toàn bộ Script?",
	["Every running feature will stop."] = "Mọi tính năng đang chạy và toàn bộ script sẽ dừng hẳn.",
	Cancel = "Hủy",
	Close = "Tắt hết",
	["Auto save"] = "Tự động lưu",
	["Click to bind"] = "Bấm để gán phím",
	enabled = "đang bật",
	sections = "mục",
	features = "tính năng",
	["Search features..."] = "Tìm tính năng...",
	["No matching features"] = "Không tìm thấy tính năng phù hợp",
	["Nothing here yet"] = "Chưa có tính năng nào",
}

------------------------------------------------------------------------------
-- UTF-8 case helpers (Vietnamese aware: "chính" -> "CHÍNH", "CẤU HÌNH" -> "Cấu Hình")
------------------------------------------------------------------------------
local CaseUpper, CaseLower = {}, {}
do
	local lower = "àáảãạăằắẳẵặâầấẩẫậèéẻẽẹêềếểễệìíỉĩịòóỏõọôồốổỗộơờớởỡợùúủũụưừứửữựỳýỷỹỵđ"
	local upper = "ÀÁẢÃẠĂẰẮẲẴẶÂẦẤẨẪẬÈÉẺẼẸÊỀẾỂỄỆÌÍỈĨỊÒÓỎÕỌÔỒỐỔỖỘƠỜỚỞỠỢÙÚỦŨỤƯỪỨỬỮỰỲÝỶỸỴĐ"
	local lowers, uppers = {}, {}
	for _, code in utf8.codes(lower) do
		lowers[#lowers + 1] = code
	end
	for _, code in utf8.codes(upper) do
		uppers[#uppers + 1] = code
	end
	for index = 1, math.min(#lowers, #uppers) do
		CaseUpper[lowers[index]] = uppers[index]
		CaseLower[uppers[index]] = lowers[index]
	end
end

local function ToUpperCode(code)
	if code >= 97 and code <= 122 then
		return code - 32
	end
	return CaseUpper[code] or code
end

local function ToLowerCode(code)
	if code >= 65 and code <= 90 then
		return code + 32
	end
	return CaseLower[code] or code
end

local function Utf8Map(text, mapper)
	local ok, result = pcall(function()
		local out = {}
		for _, code in utf8.codes(text) do
			out[#out + 1] = utf8.char(mapper(code))
		end
		return table.concat(out)
	end)
	return ok and result or nil
end

local function Utf8Upper(text)
	text = tostring(text or "")
	return Utf8Map(text, ToUpperCode) or string.upper(text)
end

local function Utf8Lower(text)
	text = tostring(text or "")
	return Utf8Map(text, ToLowerCode) or string.lower(text)
end

local function Utf8Title(text)
	local source = Utf8Lower(text)
	local ok, result = pcall(function()
		local out, startOfWord = {}, true
		for _, code in utf8.codes(source) do
			if startOfWord then
				code = ToUpperCode(code)
			end
			startOfWord = code == 32 or code == 47 or code == 40 or code == 45 or code == 38
			out[#out + 1] = utf8.char(code)
		end
		return table.concat(out)
	end)
	return ok and result or tostring(text)
end
SylPhinUI.Upper, SylPhinUI.Lower, SylPhinUI.TitleCase = Utf8Upper, Utf8Lower, Utf8Title

------------------------------------------------------------------------------
-- Core helpers
------------------------------------------------------------------------------
local function Create(className, props, parent)
	local object = Instance.new(className)
	if props then
		for key, value in pairs(props) do
			object[key] = value
		end
	end
	if parent then
		object.Parent = parent
	end
	return object
end

local function Corner(parent, radius, isScale)
	return Create("UICorner", {
		CornerRadius = isScale and UDim.new(radius, 0) or UDim.new(0, radius or 6),
	}, parent)
end

local function Stroke(parent, color, thickness, transparency)
	return Create("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Color = color or Theme.Stroke,
		Thickness = thickness or 1,
		Transparency = transparency or 0,
	}, parent)
end

local function Padding(parent, top, right, bottom, left)
	return Create("UIPadding", {
		PaddingTop = UDim.new(0, top or 0),
		PaddingRight = UDim.new(0, right or 0),
		PaddingBottom = UDim.new(0, bottom or 0),
		PaddingLeft = UDim.new(0, left or 0),
	}, parent)
end

local function ListLayout(parent, padding, direction, horizontal, vertical)
	return Create("UIListLayout", {
		Padding = UDim.new(0, padding or 0),
		FillDirection = direction or Enum.FillDirection.Vertical,
		HorizontalAlignment = horizontal or Enum.HorizontalAlignment.Left,
		VerticalAlignment = vertical or Enum.VerticalAlignment.Top,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, parent)
end

local function TextLabel(parent, props)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Font = Fonts.Medium
	label.TextSize = 13
	label.TextColor3 = Theme.Text
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = ""
	if props then
		for key, value in pairs(props) do
			label[key] = value
		end
	end
	if parent then
		label.Parent = parent
	end
	return label
end

-- Makes `fn` callable as owner.Method(...) and owner:Method(...)
local function Bind(owner, fn)
	return function(first, ...)
		if first == owner then
			return fn(...)
		end
		return fn(first, ...)
	end
end

local function SafeCall(fn, ...)
	if type(fn) == "function" then
		task.spawn(fn, ...)
	end
end

local function IsPointerDown(input)
	local kind = input.UserInputType
	return kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch
end

local function EscapeRich(text)
	return (tostring(text):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

local function Options(o)
	if type(o) == "table" then
		return o
	end
	return { Name = o ~= nil and tostring(o) or "" }
end

-- Tween manager: one active tween per (instance, channel); old one is cancelled.
local ActiveTweens = setmetatable({}, { __mode = "k" })

local function Tween(object, goal, duration, style, direction, channel)
	channel = channel or "_"
	local bucket = ActiveTweens[object]
	if bucket then
		local previous = bucket[channel]
		if previous then
			bucket[channel] = nil
			previous:Cancel()
		end
	end
	if Runtime.Lite or not duration or duration <= 0 then
		for key, value in pairs(goal) do
			object[key] = value
		end
		return nil
	end
	local tween = TweenService:Create(
		object,
		TweenInfo.new(duration, style or Enum.EasingStyle.Quint, direction or Enum.EasingDirection.Out),
		goal
	)
	if not bucket then
		bucket = {}
		ActiveTweens[object] = bucket
	end
	bucket[channel] = tween
	tween.Completed:Once(function()
		if bucket[channel] == tween then
			bucket[channel] = nil
		end
	end)
	tween:Play()
	return tween
end
SylPhinUI.Tween = Tween

------------------------------------------------------------------------------
-- Lucide-style line icons drawn with lightweight primitives (24x24 grid)
-- l = line, c = circle, o = oval, d = dot, r = rounded rect, a = top arc
------------------------------------------------------------------------------
local IconShapes = {
	swords = { { "l", 4, 4, 20, 20 }, { "l", 20, 4, 4, 20 }, { "l", 15, 19, 19, 15 }, { "l", 5, 15, 9, 19 } },
	zap = {
		{ "l", 13, 2, 4, 14 },
		{ "l", 4, 14, 12, 14 },
		{ "l", 12, 14, 11, 22 },
		{ "l", 11, 22, 20, 10 },
		{ "l", 20, 10, 12, 10 },
		{ "l", 12, 10, 13, 2 },
	},
	tag = {
		{ "l", 3, 3, 12, 3 },
		{ "l", 12, 3, 21, 12 },
		{ "l", 21, 12, 12, 21 },
		{ "l", 12, 21, 3, 12 },
		{ "l", 3, 12, 3, 3 },
		{ "d", 8, 8, 1.6 },
	},
	globe = { { "c", 12, 12, 10 }, { "o", 12, 12, 4.2, 10 }, { "l", 2, 12, 22, 12 } },
	crown = {
		{ "l", 4, 19, 20, 19 },
		{ "l", 4, 19, 3, 7 },
		{ "l", 3, 7, 8, 12 },
		{ "l", 8, 12, 12, 4 },
		{ "l", 12, 4, 16, 12 },
		{ "l", 16, 12, 21, 7 },
		{ "l", 21, 7, 20, 19 },
	},
	crosshair = {
		{ "c", 12, 12, 9 },
		{ "l", 12, 2, 12, 7 },
		{ "l", 12, 17, 12, 22 },
		{ "l", 2, 12, 7, 12 },
		{ "l", 17, 12, 22, 12 },
	},
	eye = { { "o", 12, 12, 10, 6.5 }, { "c", 12, 12, 3 } },
	settings = { { "c", 12, 12, 3 }, { "c", 12, 12, 7 } },
	user = { { "c", 12, 8, 4 }, { "a", 12, 21, 7 } },
	["sliders-horizontal"] = {
		{ "l", 3, 6, 21, 6 },
		{ "l", 3, 12, 21, 12 },
		{ "l", 3, 18, 21, 18 },
		{ "d", 9, 6, 2.4 },
		{ "d", 15, 12, 2.4 },
		{ "d", 7, 18, 2.4 },
	},
	["arrow-left"] = { { "l", 19, 12, 5, 12 }, { "l", 5, 12, 11, 6 }, { "l", 5, 12, 11, 18 } },
	server = { { "r", 3, 3, 18, 7, 2 }, { "r", 3, 14, 18, 7, 2 }, { "d", 7, 6.5, 1.2 }, { "d", 7, 17.5, 1.2 } },
	["message-circle"] = { { "c", 12, 11, 8.5 }, { "l", 6.5, 17, 3, 21 }, { "l", 3, 21, 8.5, 19.5 } },
	["chevron-down"] = { { "l", 6, 9, 12, 15 }, { "l", 12, 15, 18, 9 } },
	["chevron-right"] = { { "l", 9, 6, 15, 12 }, { "l", 15, 12, 9, 18 } },
	check = { { "l", 5, 12.5, 10, 17.5 }, { "l", 10, 17.5, 19, 7 } },
	minus = { { "l", 6, 12, 18, 12 } },
	x = { { "l", 6, 6, 18, 18 }, { "l", 18, 6, 6, 18 } },
	square = { { "r", 5, 5, 14, 14, 2 } },
	restore = { { "r", 4, 8, 12, 12, 2 }, { "l", 8, 4, 20, 4 }, { "l", 20, 4, 20, 16 } },
	search = { { "c", 11, 11, 6.5 }, { "l", 16, 16, 21, 21 } },
	home = { { "l", 3, 11, 12, 3 }, { "l", 12, 3, 21, 11 }, { "r", 6, 10, 12, 11, 1.5 } },
	list = {
		{ "l", 9, 6, 21, 6 },
		{ "l", 9, 12, 21, 12 },
		{ "l", 9, 18, 21, 18 },
		{ "d", 4.5, 6, 1.3 },
		{ "d", 4.5, 12, 1.3 },
		{ "d", 4.5, 18, 1.3 },
	},
	bell = { { "a", 12, 12, 7 }, { "l", 5, 12, 5, 17 }, { "l", 19, 12, 19, 17 }, { "l", 3, 17, 21, 17 }, { "d", 12, 20.5, 1.5 } },
	lock = { { "r", 5, 11, 14, 10, 2 }, { "a", 12, 11.5, 4.5 }, { "d", 12, 16, 1.3 } },
	_fallback = { { "r", 4, 4, 16, 16, 4 }, { "d", 12, 12, 2 } },
}

do
	local gear = IconShapes.settings
	for index = 0, 7 do
		local angle = math.rad(index * 45)
		local cos, sin = math.cos(angle), math.sin(angle)
		table.insert(gear, { "l", 12 + cos * 7, 12 + sin * 7, 12 + cos * 10, 12 + sin * 10, 1.7 })
	end
end

local IconAliases = {
	sword = "swords",
	cog = "settings",
	gear = "settings",
	["settings-2"] = "settings",
	target = "crosshair",
	users = "user",
	["user-round"] = "user",
	["message-square"] = "message-circle",
	sliders = "sliders-horizontal",
	["chevron-left"] = "arrow-left",
	close = "x",
	["x-circle"] = "x",
	bolt = "zap",
	map = "globe",
	["map-pin"] = "globe",
}

local Atan2 = math.atan2 or math.atan

local function DrawIcon(parent, name, size, color)
	local holder = Instance.new("Frame")
	holder.Name = "Icon"
	holder.BackgroundTransparency = 1
	holder.BorderSizePixel = 0
	holder.Size = UDim2.fromOffset(size, size)

	local image = SylPhinUI.Icons[name]
	if not image and type(name) == "string" and (name:find("^rbxassetid://") or name:find("^rbxasset://") or name:find("^http")) then
		image = name
	end
	if image then
		local imageLabel = Create("ImageLabel", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Image = image,
			ImageColor3 = color,
		}, holder)
		if parent then
			holder.Parent = parent
		end
		return holder, function(newColor)
			imageLabel.ImageColor3 = newColor
		end
	end

	local shapes = IconShapes[IconAliases[name] or name] or IconShapes._fallback
	local unit = size / 24
	local thickness = size >= 16 and 1.6 or 1.35
	local painted = {}

	for _, shape in ipairs(shapes) do
		local kind = shape[1]
		if kind == "l" then
			local x1, y1, x2, y2 = shape[2] * unit, shape[3] * unit, shape[4] * unit, shape[5] * unit
			local width = thickness * (shape[6] or 1)
			local dx, dy = x2 - x1, y2 - y1
			local line = Create("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				BackgroundColor3 = color,
				BorderSizePixel = 0,
				Position = UDim2.fromOffset((x1 + x2) / 2, (y1 + y2) / 2),
				Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy) + width * 0.75, width),
				Rotation = math.deg(Atan2(dy, dx)),
			}, holder)
			painted[#painted + 1] = { line, "BackgroundColor3" }
		elseif kind == "c" or kind == "o" then
			local rx = shape[4] * unit
			local ry = (kind == "o" and shape[5] or shape[4]) * unit
			local ring = Create("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(shape[2] * unit, shape[3] * unit),
				Size = UDim2.fromOffset(rx * 2, ry * 2),
			}, holder)
			Corner(ring, 0.5, true)
			painted[#painted + 1] = { Stroke(ring, color, thickness), "Color" }
		elseif kind == "d" then
			local radius = shape[4] * unit
			local dot = Create("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				BackgroundColor3 = color,
				BorderSizePixel = 0,
				Position = UDim2.fromOffset(shape[2] * unit, shape[3] * unit),
				Size = UDim2.fromOffset(radius * 2, radius * 2),
			}, holder)
			Corner(dot, 0.5, true)
			painted[#painted + 1] = { dot, "BackgroundColor3" }
		elseif kind == "r" then
			local box = Create("Frame", {
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(shape[2] * unit, shape[3] * unit),
				Size = UDim2.fromOffset(shape[4] * unit, shape[5] * unit),
			}, holder)
			Corner(box, math.max(1, (shape[6] or 2) * unit))
			painted[#painted + 1] = { Stroke(box, color, thickness), "Color" }
		elseif kind == "a" then
			local radius = shape[4] * unit
			local clip = Create("Frame", {
				BackgroundTransparency = 1,
				ClipsDescendants = true,
				Position = UDim2.fromOffset(shape[2] * unit - radius - thickness, shape[3] * unit - radius - thickness),
				Size = UDim2.fromOffset(radius * 2 + thickness * 2, radius + thickness),
			}, holder)
			local ring = Create("Frame", {
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(thickness, thickness),
				Size = UDim2.fromOffset(radius * 2, radius * 2),
			}, clip)
			Corner(ring, 0.5, true)
			painted[#painted + 1] = { Stroke(ring, color, thickness), "Color" }
		end
	end

	if parent then
		holder.Parent = parent
	end
	return holder, function(newColor)
		for _, entry in ipairs(painted) do
			entry[1][entry[2]] = newColor
		end
	end
end
SylPhinUI.DrawIcon = DrawIcon

------------------------------------------------------------------------------
-- Translation (English source -> Window.Dictionary when "Tiếng Việt")
------------------------------------------------------------------------------
-- mode: nil = as-is, "upper" = UPPERCASE, "title" = Title Case when the translation is all caps
local function Translate(win, text, mode)
	text = tostring(text or "")
	if text == "" then
		return text
	end
	local result = text
	if win.Language == VIETNAMESE then
		local dictionary = type(win.Dictionary) == "table" and win.Dictionary or {}
		local upper = string.upper(text)
		local hit
		if mode == "upper" then
			hit = dictionary[upper] or dictionary[text] or BuiltinWords[text]
		else
			hit = dictionary[text] or BuiltinWords[text] or dictionary[upper]
		end
		if hit then
			result = tostring(hit)
		end
	end
	if mode == "upper" then
		return Utf8Upper(result)
	end
	if mode == "title" and result ~= text and Utf8Upper(result) == result then
		return Utf8Title(result)
	end
	return result
end

local function RegisterText(win, label, source, mode)
	local entry = { Label = label, Source = source, Mode = mode }
	table.insert(win._texts, entry)
	label.Text = Translate(win, source, mode)
	return entry
end

------------------------------------------------------------------------------
-- Value helpers
------------------------------------------------------------------------------
local function NormalizeOptions(values)
	local result = {}
	if type(values) ~= "table" then
		return result
	end
	if #values > 0 then
		for _, value in ipairs(values) do
			result[#result + 1] = value
		end
	else
		for key, value in pairs(values) do
			if value == true then
				result[#result + 1] = key
			elseif type(key) == "number" then
				result[#result + 1] = value
			else
				result[#result + 1] = key
			end
		end
		table.sort(result, function(a, b)
			return tostring(a) < tostring(b)
		end)
	end
	return result
end

-- Accepts an array {"A","B"} or a map {A = true}; returns an ordered array.
local function ToSelectionList(value, options)
	local picked, order = {}, {}
	if type(value) == "table" then
		if #value > 0 then
			for _, item in ipairs(value) do
				if not picked[item] then
					picked[item] = true
					order[#order + 1] = item
				end
			end
		else
			for key, enabled in pairs(value) do
				if enabled == true and not picked[key] then
					picked[key] = true
					order[#order + 1] = key
				end
			end
		end
	elseif value ~= nil then
		picked[value] = true
		order[1] = value
	end
	local result, used = {}, {}
	for _, option in ipairs(options) do
		if picked[option] and not used[option] then
			used[option] = true
			result[#result + 1] = option
		end
	end
	for _, item in ipairs(order) do
		if not used[item] then
			used[item] = true
			result[#result + 1] = item
		end
	end
	return result
end

local function Serialize(value)
	local kind = typeof(value)
	if kind == "Color3" then
		return { __type = "Color3", R = value.R, G = value.G, B = value.B }
	elseif kind == "EnumItem" then
		return value.Name
	elseif kind == "number" then
		if value ~= value or value == math.huge or value == -math.huge then
			return nil
		end
		return value
	elseif kind == "string" or kind == "boolean" then
		return value
	elseif kind == "table" then
		local copy = {}
		for key, item in pairs(value) do
			copy[key] = Serialize(item)
		end
		return copy
	end
	return nil
end

local function Deserialize(value)
	if type(value) == "table" and value.__type == "Color3" then
		return Color3.new(value.R or 0, value.G or 0, value.B or 0)
	end
	return value
end

local function ToColor(value, fallback)
	if typeof(value) == "Color3" then
		return value
	end
	if type(value) == "string" then
		local hex = value:gsub("#", "")
		if #hex == 6 and tonumber(hex, 16) then
			return Color3.fromRGB(tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16))
		end
	end
	if type(value) == "table" then
		if value.__type == "Color3" then
			return Color3.new(value.R or 0, value.G or 0, value.B or 0)
		end
		if value.R or value[1] then
			local r, g, b = value.R or value[1], value.G or value[2], value.B or value[3]
			if (r or 0) > 1 or (g or 0) > 1 or (b or 0) > 1 then
				return Color3.fromRGB(r or 0, g or 0, b or 0)
			end
			return Color3.new(r or 0, g or 0, b or 0)
		end
	end
	return fallback or Color3.new(1, 1, 1)
end

local function ToKeyName(value)
	if typeof(value) == "EnumItem" then
		return value.Name
	end
	if type(value) == "string" and value ~= "" then
		local ok, item = pcall(function()
			return Enum.KeyCode[value]
		end)
		if ok and item then
			return item.Name
		end
	end
	return "None"
end

------------------------------------------------------------------------------
-- Page layout (2 columns <-> 1 column), lazy re-balance on demand
------------------------------------------------------------------------------
local function Rebalance(S, page)
	page.Dirty = false
	page.Queued = false
	local visibleCount = 0
	for _, section in ipairs(page.Sections) do
		if section.Card.Visible then
			visibleCount += 1
		end
	end
	-- a lonely card spans the full width instead of leaving an empty column
	local single = S.SingleColumn or visibleCount <= 1
	page.Left.Size = single and UDim2.new(1, 0, 0, 0) or UDim2.new(0.5, -5, 0, 0)
	page.Right.Visible = not single
	local leftHeight, rightHeight = 0, 0
	for index, section in ipairs(page.Sections) do
		local card = section.Card
		local estimate = section.Collapsed and (section.HeaderHeight or 36) + 24 or section.Est
		local target = page.Left
		if not single and card.Visible then
			if leftHeight <= rightHeight then
				leftHeight += estimate + 10
			else
				target = page.Right
				rightHeight += estimate + 10
			end
		end
		card.LayoutOrder = index
		if card.Parent ~= target then
			card.Parent = target
		end
	end
	if S.OnRebalance then
		S.OnRebalance(page)
	end
end

local function MarkDirty(S, page)
	page.Dirty = true
	if S.CurrentPage == page and not page.Queued then
		page.Queued = true
		task.delay(0.12, function()
			if page.Queued and page.Dirty then
				Rebalance(S, page)
			end
			page.Queued = false
		end)
	end
end

------------------------------------------------------------------------------
-- Row helpers
------------------------------------------------------------------------------
local function NewRow(autoHeight)
	return Create("Frame", {
		Name = "Row",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = autoHeight and AUTO_Y or AUTO_NONE,
	})
end

-- The title is ALWAYS the first TextLabel child of a row (bridge reads it).
local function RowTexts(win, row, o, rightInset, wrapDescription)
	local titleSource = tostring(o.Name or o.Title or "")
	local title = TextLabel(row, {
		Name = "Title",
		Size = UDim2.new(1, -rightInset, 0, 18),
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local titleEntry = RegisterText(win, title, titleSource)
	local description
	local descText = o.Desc or o.Description
	if descText and descText ~= "" then
		description = TextLabel(row, {
			Name = "Desc",
			Font = Fonts.Regular,
			TextSize = 11,
			TextColor3 = Theme.SubText,
			Position = UDim2.fromOffset(0, 18),
			Size = UDim2.new(1, -rightInset, 0, wrapDescription and 0 or 14),
			AutomaticSize = wrapDescription and AUTO_Y or AUTO_NONE,
			TextWrapped = wrapDescription == true,
			TextTruncate = wrapDescription and Enum.TextTruncate.None or Enum.TextTruncate.AtEnd,
			TextYAlignment = Enum.TextYAlignment.Top,
		})
		RegisterText(win, description, descText)
	end
	return title, description, titleEntry
end

local function DescHeight(o)
	local descText = o.Desc or o.Description
	if not descText or descText == "" then
		return 0
	end
	return math.max(1, math.ceil(#tostring(descText) / 36)) * 13
end

local function FinishRow(win, S, section, row, ctrl, o, estimate)
	section.Count += 1
	row.LayoutOrder = section.Count
	row.Parent = section.Container -- must stay the LAST child of Container
	section.Est += estimate + 6
	local sourceName = type(o) == "table" and tostring(o.Name or o.Title or "") or ""
	table.insert(section.Rows, { Row = row, Title = row:FindFirstChild("Title"), Source = sourceName })
	rawset(ctrl, "Row", row)
	rawset(ctrl, "Frame", rawget(ctrl, "Frame") or row)
	rawset(ctrl, "Section", section)
	rawset(ctrl, "SetVisible", Bind(ctrl, function(visible)
		row.Visible = visible ~= false
	end))
	-- SetLocked(true) dims the row and swallows every click (used for cross-control locks)
	rawset(ctrl, "SetLocked", Bind(ctrl, function(locked)
		locked = locked == true
		rawset(ctrl, "Locked", locked)
		local overlay = row:FindFirstChild("LockOverlay")
		if locked and not overlay then
			local close = rawget(ctrl, "Close")
			if type(close) == "function" then
				pcall(close)
			end
			local pad = row:FindFirstChildOfClass("UIPadding")
			local left = pad and pad.PaddingLeft.Offset or 0
			local right = pad and pad.PaddingRight.Offset or 0
			local top = pad and pad.PaddingTop.Offset or 0
			local bottom = pad and pad.PaddingBottom.Offset or 0
			overlay = Create("TextButton", {
				Name = "LockOverlay",
				AutoButtonColor = false,
				Text = "",
				BackgroundColor3 = Theme.Card,
				BackgroundTransparency = 0.3,
				BorderSizePixel = 0,
				Position = UDim2.fromOffset(-left, -top),
				Size = UDim2.new(1, left + right, 1, top + bottom),
				ZIndex = 20,
			}, row)
			Corner(overlay, 8)
			local icon = DrawIcon(overlay, "lock", 14, Theme.SubText)
			icon.AnchorPoint = Vector2.new(1, 0.5)
			icon.Position = UDim2.new(1, -12, 0.5, 0)
		elseif not locked and overlay then
			overlay:Destroy()
		end
	end))
	rawset(ctrl, "SetTitle", Bind(ctrl, function(text)
		local title = row:FindFirstChild("Title")
		if title then
			local newSource = tostring(text)
			for _, item in ipairs(win._texts) do
				if item.Label == title then
					item.Source = newSource
					break
				end
			end
			title.Text = Translate(win, newSource)
		end
	end))
	if not section.Card.Visible then
		section.Card.Visible = true
	end
	MarkDirty(S, section.Page)
	if type(o) == "table" then
		if o.Flag ~= nil then
			win.Flags[o.Flag] = ctrl
		end
		if o.Name ~= nil then
			table.insert(win.Index, {
				Name = o.Name,
				Holder = section,
				Flag = o.Flag,
				Type = rawget(ctrl, "Type"),
				Control = ctrl,
			})
		end
	end
end

------------------------------------------------------------------------------
-- Click ripple (only on click, removed after 0.5s, skipped in Lite mode)
------------------------------------------------------------------------------
local function Ripple(parent, input, scale, padX, padY)
	if Runtime.Lite or not input then
		return
	end
	local ok, position = pcall(function()
		return input.Position
	end)
	if not ok or (typeof(position) ~= "Vector3" and typeof(position) ~= "Vector2") then
		return
	end
	scale = (scale and scale > 0) and scale or 1
	local origin, size = parent.AbsolutePosition, parent.AbsoluteSize
	local diameter = math.max(size.X, size.Y) / scale * 2.2
	local circle = Create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Theme.AccentLight,
		BackgroundTransparency = 0.82,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset((position.X - origin.X) / scale - (padX or 0), (position.Y - origin.Y) / scale - (padY or 0)),
		Size = UDim2.fromOffset(0, 0),
		ZIndex = 2,
	}, parent)
	Corner(circle, 0.5, true)
	Tween(circle, { Size = UDim2.fromOffset(diameter, diameter), BackgroundTransparency = 1 }, 0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, "ripple")
	task.delay(0.5, function()
		circle:Destroy()
	end)
end

------------------------------------------------------------------------------
-- Elements
------------------------------------------------------------------------------
local Elements = {}

function Elements.Toggle(win, S, section, o)
	o = Options(o)
	local ctrl = { Type = "Toggle", Name = o.Name, Flag = o.Flag, Default = o.Default == true, Value = false }
	local row = NewRow(true)
	local title, _ = RowTexts(win, row, o, 54, true)
	Padding(row, 6, 8, 6, 8)
	Corner(row, 8)
	row.BackgroundColor3 = Theme.AccentSoft
	-- Featured (hero) toggles: bigger title, permanent tinted background + accent outline
	local featured = o.Featured == true or o.Hero == true
	local onTransparency, offTransparency = featured and 0.15 or 0.55, featured and 0.6 or 1
	if featured then
		title.Font = Fonts.Bold
		title.TextSize = 14
		Stroke(row, Theme.Accent, 1, 0.45)
		local pad = row:FindFirstChildOfClass("UIPadding")
		pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 10), UDim.new(0, 10)
		pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 12), UDim.new(0, 12)
	end

	local switch = Create("Frame", {
		Name = "Switch",
		AnchorPoint = Vector2.new(1, 0),
		BackgroundColor3 = Theme.Off,
		BorderSizePixel = 0,
		Position = UDim2.new(1, 0, 0, -1),
		Size = UDim2.fromOffset(38, 20),
	}, row)
	Corner(switch, 0.5, true)
	local knob = Create("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		BackgroundColor3 = Theme.Knob,
		BorderSizePixel = 0,
		Position = UDim2.new(0, 3, 0.5, 0),
		Size = UDim2.fromOffset(14, 14),
	}, switch)
	Corner(knob, 0.5, true)

	local hit = Create("TextButton", {
		Name = "Hit",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Text = "",
		Position = UDim2.fromOffset(-8, -6),
		Size = UDim2.new(1, 16, 1, 12),
	}, row)
	if featured then
		hit.Position = UDim2.fromOffset(-12, -10)
		hit.Size = UDim2.new(1, 24, 1, 20)
	end

	local function render(instant)
		local on = ctrl.Value
		local duration = instant and 0 or 0.18
		Tween(row, { BackgroundColor3 = Theme.AccentSoft, BackgroundTransparency = on and onTransparency or offTransparency }, duration, nil, nil, "row")
		Tween(switch, { BackgroundColor3 = on and Theme.Accent or Theme.Off }, duration, nil, nil, "bg")
		Tween(knob, {
			Position = on and UDim2.new(1, -17, 0.5, 0) or UDim2.new(0, 3, 0.5, 0),
			BackgroundColor3 = on and Color3.new(1, 1, 1) or Theme.Knob,
		}, duration, nil, nil, "knob")
	end

	local counted = false
	local function track()
		if ctrl.Value ~= counted then
			counted = ctrl.Value
			local delta = counted and 1 or -1
			S.ActiveCount = (S.ActiveCount or 0) + delta
			if S.UpdateActive then
				S.UpdateActive()
			end
			local tab = section.Parent
			if type(tab) == "table" then
				tab.ActiveCount = (tab.ActiveCount or 0) + delta
				if S.UpdateTabBadge then
					S.UpdateTabBadge(tab)
				end
			end
		end
	end

	ctrl.Set = Bind(ctrl, function(value, silent)
		ctrl.Value = value == true
		render(false)
		track()
		if not silent then
			SafeCall(o.Callback, ctrl.Value)
		end
	end)
	ctrl.Get = Bind(ctrl, function()
		return ctrl.Value
	end)
	ctrl.Toggle = Bind(ctrl, function()
		ctrl.Set(not ctrl.Value)
	end)

	S.Connect(hit.Activated, function()
		ctrl.Set(not ctrl.Value)
	end)
	S.Connect(hit.MouseEnter, function()
		if not ctrl.Value and not featured then
			Tween(row, { BackgroundColor3 = Theme.Element, BackgroundTransparency = 0.45 }, 0.15, nil, nil, "row")
		end
	end)
	S.Connect(hit.MouseLeave, function()
		if not ctrl.Value and not featured then
			Tween(row, { BackgroundTransparency = offTransparency }, 0.15, nil, nil, "row")
		end
	end)

	ctrl.Value = ctrl.Default
	render(true)
	track()
	FinishRow(win, S, section, row, ctrl, o, 30 + DescHeight(o))
	SafeCall(o.Callback, ctrl.Value)
	return ctrl
end

function Elements.Button(win, S, section, o)
	o = Options(o)
	local ctrl = { Type = "Button", Name = o.Name }
	local row = NewRow(true)
	row.BackgroundTransparency = 0
	row.BackgroundColor3 = Theme.Element
	local title, _, titleEntry = RowTexts(win, row, o, 22, true)
	Corner(row, 8)
	Padding(row, 8, 10, 8, 10)
	row.ClipsDescendants = true

	local chevron = DrawIcon(row, "chevron-right", 14, Theme.SubText)
	chevron.AnchorPoint = Vector2.new(1, 0)
	chevron.Position = UDim2.new(1, 0, 0, 2)

	local hit = Create("TextButton", {
		Name = "Hit",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Text = "",
		Position = UDim2.fromOffset(-10, -8),
		Size = UDim2.new(1, 20, 1, 16),
	}, row)

	S.Connect(hit.MouseEnter, function()
		Tween(row, { BackgroundColor3 = Theme.ElementHover }, 0.15, nil, nil, "bg")
	end)
	S.Connect(hit.MouseLeave, function()
		Tween(row, { BackgroundColor3 = Theme.Element }, 0.15, nil, nil, "bg")
	end)
	S.Connect(hit.Activated, function(input)
		row.BackgroundColor3 = Theme.AccentSoft
		Tween(row, { BackgroundColor3 = Theme.Element }, 0.3, nil, nil, "bg")
		Ripple(row, input, S.Scale, 10, 8)
		SafeCall(o.Callback)
	end)

	ctrl.SetText = Bind(ctrl, function(text)
		titleEntry.Source = tostring(text)
		title.Text = Translate(win, titleEntry.Source)
	end)
	ctrl.Set = ctrl.SetText
	ctrl.Fire = Bind(ctrl, function()
		SafeCall(o.Callback)
	end)
	ctrl.Get = Bind(ctrl, function()
		return title.Text
	end)

	FinishRow(win, S, section, row, ctrl, o, 34 + DescHeight(o))
	return ctrl
end

function Elements.Slider(win, S, section, o)
	o = Options(o)
	local minimum, maximum = tonumber(o.Min) or 0, tonumber(o.Max) or 100
	if maximum < minimum then
		minimum, maximum = maximum, minimum
	end
	local step = tonumber(o.Step or o.Increment) or 1
	if step <= 0 then
		step = 1
	end
	local decimals = tonumber(o.Decimals)
	if not decimals then
		local fraction = tostring(step):match("%.(%d+)$")
		decimals = fraction and #fraction or 0
	end
	decimals = math.clamp(math.floor(decimals), 0, 4)
	local suffix = o.Suffix and tostring(o.Suffix) or ""

	local ctrl = { Type = "Slider", Name = o.Name, Flag = o.Flag, Min = minimum, Max = maximum, Step = step }

	local function snap(value)
		value = tonumber(value) or minimum
		value = math.clamp(value, minimum, maximum)
		value = minimum + math.floor((value - minimum) / step + 0.5) * step
		value = math.clamp(value, minimum, maximum)
		local multiplier = 10 ^ decimals
		return math.floor(value * multiplier + 0.5) / multiplier
	end
	local function format(value)
		if decimals > 0 then
			return string.format("%." .. decimals .. "f", value) .. suffix
		end
		return tostring(math.floor(value + 0.5)) .. suffix
	end

	local row = NewRow(false)
	local _, description = RowTexts(win, row, o, 66, false)
	Padding(row, 5, 8, 5, 8)
	local valueLabel = TextLabel(row, {
		Name = "Value",
		Font = Fonts.Bold,
		TextSize = 12,
		TextColor3 = Theme.AccentLight,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.fromOffset(62, 18),
		TextXAlignment = Enum.TextXAlignment.Right,
	})

	local trackY = description and 40 or 28
	local track = Create("Frame", {
		Name = "Track",
		BackgroundColor3 = Theme.Off,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(6, trackY),
		Size = UDim2.new(1, -12, 0, 6),
	}, row)
	Corner(track, 0.5, true)
	local fill = Create("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Size = UDim2.fromScale(0, 1),
	}, track)
	Corner(fill, 0.5, true)
	Create("UIGradient", { Color = ColorSequence.new(Theme.Accent2, Theme.Accent) }, fill)
	local knob = Create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(14, 14),
	}, track)
	Corner(knob, 0.5, true)
	Stroke(knob, Theme.Accent, 2)

	-- value bubble, only visible while dragging
	local bubble = Create("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		BackgroundColor3 = Theme.Accent,
		BorderSizePixel = 0,
		Position = UDim2.new(0, 0, 0, -9),
		Size = UDim2.fromOffset(0, 20),
		AutomaticSize = AUTO_X,
		Visible = false,
		ZIndex = 3,
	}, track)
	Corner(bubble, 6)
	Padding(bubble, 0, 7, 0, 7)
	local bubbleText = TextLabel(bubble, {
		Font = Fonts.Bold,
		TextSize = 11,
		TextColor3 = Color3.new(1, 1, 1),
		Size = UDim2.fromOffset(0, 20),
		AutomaticSize = AUTO_X,
		ZIndex = 3,
	})
	local hit = Create("TextButton", {
		Name = "Hit",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Text = "",
		Position = UDim2.fromOffset(0, trackY - 8),
		Size = UDim2.new(1, 0, 0, 22),
	}, row)
	row.Size = UDim2.new(1, 0, 0, trackY + 20)

	local function render(instant)
		local alpha = maximum > minimum and (ctrl.Value - minimum) / (maximum - minimum) or 0
		alpha = math.clamp(alpha, 0, 1)
		local duration = instant and 0 or 0.14
		Tween(fill, { Size = UDim2.fromScale(alpha, 1) }, duration, nil, nil, "fill")
		Tween(knob, { Position = UDim2.fromScale(alpha, 0.5) }, duration, nil, nil, "pos")
		valueLabel.Text = format(ctrl.Value)
		bubble.Position = UDim2.new(alpha, 0, 0, -9)
		bubbleText.Text = format(ctrl.Value)
	end

	local function fromInput(input)
		local width = track.AbsoluteSize.X
		if width <= 0 then
			return
		end
		local alpha = math.clamp((input.Position.X - track.AbsolutePosition.X) / width, 0, 1)
		local value = snap(minimum + (maximum - minimum) * alpha)
		if value ~= ctrl.Value then
			ctrl.Value = value
			render(true)
			SafeCall(o.Callback, value)
		end
	end

	S.Connect(hit.InputBegan, function(input)
		if not IsPointerDown(input) then
			return
		end
		Tween(knob, { Size = UDim2.fromOffset(17, 17) }, 0.15, nil, nil, "size")
		bubble.Visible = true
		fromInput(input)
		S.BeginDrag(input, fromInput, function()
			bubble.Visible = false
			Tween(knob, { Size = UDim2.fromOffset(14, 14) }, 0.15, nil, nil, "size")
		end)
	end)

	ctrl.Set = Bind(ctrl, function(value, silent)
		ctrl.Value = snap(value)
		render(false)
		if not silent then
			SafeCall(o.Callback, ctrl.Value)
		end
	end)
	ctrl.Get = Bind(ctrl, function()
		return ctrl.Value
	end)
	ctrl.SetMin = Bind(ctrl, function(value)
		minimum = tonumber(value) or minimum
		ctrl.Min = minimum
		ctrl.Value = snap(ctrl.Value)
		render(true)
	end)
	ctrl.SetMax = Bind(ctrl, function(value)
		maximum = tonumber(value) or maximum
		ctrl.Max = maximum
		ctrl.Value = snap(ctrl.Value)
		render(true)
	end)

	ctrl.Default = snap(o.Default ~= nil and o.Default or minimum)
	ctrl.Value = ctrl.Default
	render(true)
	FinishRow(win, S, section, row, ctrl, o, trackY + 20)
	SafeCall(o.Callback, ctrl.Value)
	return ctrl
end

function Elements.Dropdown(win, S, section, o)
	o = Options(o)
	local multi = o.Multi == true
	local ctrl = {
		Type = "Dropdown",
		Name = o.Name,
		Flag = o.Flag,
		Multi = multi,
		Options = NormalizeOptions(o.Values or o.Options or o.List or {}),
	}

	local row = NewRow(false)
	row.ClipsDescendants = true
	local _, description = RowTexts(win, row, o, 0, false)
	Padding(row, 5, 8, 5, 8)

	local boxY = description and 36 or 22
	local box = Create("TextButton", {
		Name = "Box",
		AutoButtonColor = false,
		BackgroundColor3 = Theme.Element,
		BorderSizePixel = 0,
		Text = "",
		Position = UDim2.fromOffset(0, boxY),
		Size = UDim2.new(1, 0, 0, 28),
	}, row)
	Corner(box, 6)
	local boxStroke = Stroke(box, Theme.Divider, 1)
	local valueText = TextLabel(box, {
		Font = Fonts.Regular,
		TextSize = 12,
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -36, 1, 0),
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local chevron = DrawIcon(box, "chevron-down", 14, Theme.SubText)
	chevron.AnchorPoint = Vector2.new(1, 0.5)
	chevron.Position = UDim2.new(1, -9, 0.5, 0)

	local listY = boxY + 32
	local list = Create("Frame", {
		Name = "List",
		BackgroundColor3 = Theme.Popup,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Position = UDim2.fromOffset(0, listY),
		Size = UDim2.new(1, 0, 0, 0),
		Visible = false,
	}, row)
	Corner(list, 6)
	Stroke(list, Theme.Divider, 1)

	local scroll = Create("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(4, 4),
		Size = UDim2.new(1, -8, 1, -8),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = AUTO_Y,
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = Theme.Accent,
		ScrollingDirection = Enum.ScrollingDirection.Y,
	}, list)
	ListLayout(scroll, 2)
	local emptyLabel = TextLabel(scroll, {
		Font = Fonts.Regular,
		TextSize = 12,
		TextColor3 = Theme.Muted,
		Size = UDim2.new(1, 0, 0, 28),
		TextXAlignment = Enum.TextXAlignment.Center,
		Visible = false,
		LayoutOrder = 0,
	})

	local baseHeight = boxY + 28 + 10
	row.Size = UDim2.new(1, 0, 0, baseHeight)

	local search
	local open, dirty, visibleCount = false, true, 0
	local optionButtons = {} -- [button] = value
	local optionConnections = {}
	table.insert(win.Connections, {
		Disconnect = function()
			for _, connection in ipairs(optionConnections) do
				connection:Disconnect()
			end
			table.clear(optionConnections)
		end,
	})

	local function isSelected(value)
		if multi then
			return table.find(ctrl.Value, value) ~= nil
		end
		return ctrl.Value == value
	end

	local function display()
		local text
		if multi then
			if #ctrl.Value > 0 then
				local parts = {}
				for index, value in ipairs(ctrl.Value) do
					parts[index] = Translate(win, tostring(value))
				end
				text = table.concat(parts, ", ")
			end
		elseif ctrl.Value ~= nil and ctrl.Value ~= "" then
			text = Translate(win, tostring(ctrl.Value))
		end
		valueText.Text = text or Translate(win, "None")
		valueText.TextColor3 = text and Theme.Text or Theme.Muted
		emptyLabel.Text = Translate(win, "No options")
		if search then
			search.PlaceholderText = Translate(win, "Search...")
		end
	end
	table.insert(win._refreshers, function()
		dirty = true
		display()
		if open then
			rebuild()
		end
	end)

	local function paint(button, value)
		local selected = isSelected(value)
		button.BackgroundTransparency = selected and 0.1 or 1
		button.TextColor3 = selected and Theme.Text or Theme.SubText
		local check = button:FindFirstChild("Check")
		if check then
			check.BackgroundTransparency = selected and 0 or 1
			check.UIStroke.Color = selected and Theme.Accent or Theme.Muted
		end
	end

	local function listHeight()
		local rows = math.clamp(visibleCount, 1, 6)
		local height = rows * 28 + (rows - 1) * 2 + 8
		if search then
			height += 32
		end
		return height
	end

	local function rebuild()
		dirty = false
		for _, connection in ipairs(optionConnections) do
			connection:Disconnect()
		end
		table.clear(optionConnections)
		for button in pairs(optionButtons) do
			button:Destroy()
		end
		table.clear(optionButtons)

		local filter = search and Utf8Lower(search.Text) or ""
		visibleCount = 0
		for index, value in ipairs(ctrl.Options) do
			local rawText = tostring(value)
			local text = Translate(win, rawText)
			if filter == "" or string.find(Utf8Lower(rawText), filter, 1, true) or string.find(Utf8Lower(text), filter, 1, true) then
				visibleCount += 1
				local button = Create("TextButton", {
					AutoButtonColor = false,
					BackgroundColor3 = Theme.AccentSoft,
					BackgroundTransparency = 1,
					BorderSizePixel = 0,
					Font = Fonts.Regular,
					TextSize = 12,
					Text = text,
					TextColor3 = Theme.SubText,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextTruncate = Enum.TextTruncate.AtEnd,
					Size = UDim2.new(1, -4, 0, 28),
					LayoutOrder = index,
				})
				Corner(button, 5)
				Padding(button, 0, 8, 0, multi and 28 or 10)
				if multi then
					local check = Create("Frame", {
						Name = "Check",
						AnchorPoint = Vector2.new(0, 0.5),
						BackgroundColor3 = Theme.Accent,
						BackgroundTransparency = 1,
						BorderSizePixel = 0,
						Position = UDim2.new(0, -19, 0.5, 0),
						Size = UDim2.fromOffset(12, 12),
					}, button)
					Corner(check, 3)
					Stroke(check, Theme.Muted, 1)
				end
				optionButtons[button] = value
				optionConnections[#optionConnections + 1] = button.Activated:Connect(function()
					if multi then
						local nextValue = table.clone(ctrl.Value)
						local found = table.find(nextValue, value)
						if found then
							table.remove(nextValue, found)
						else
							table.insert(nextValue, value)
						end
						ctrl.Set(nextValue)
					else
						ctrl.Set(value)
						ctrl.Close()
					end
				end)
				paint(button, value)
				button.Parent = scroll
			end
		end
		emptyLabel.Visible = visibleCount == 0
	end

	local function ensureSearch()
		if search or #ctrl.Options <= 8 then
			return
		end
		search = Create("TextBox", {
			BackgroundColor3 = Theme.Element,
			BorderSizePixel = 0,
			ClearTextOnFocus = false,
			Font = Fonts.Regular,
			TextSize = 12,
			Text = "",
			PlaceholderText = Translate(win, "Search..."),
			PlaceholderColor3 = Theme.Muted,
			TextColor3 = Theme.Text,
			TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(4, 4),
			Size = UDim2.new(1, -8, 0, 26),
		}, list)
		Corner(search, 5)
		Padding(search, 0, 8, 0, 8)
		scroll.Position = UDim2.fromOffset(4, 34)
		scroll.Size = UDim2.new(1, -8, 1, -38)
		S.Connect(search:GetPropertyChangedSignal("Text"), function()
			if not open then
				dirty = true
				return
			end
			rebuild()
			local height = listHeight()
			list.Size = UDim2.new(1, 0, 0, height)
			row.Size = UDim2.new(1, 0, 0, baseHeight + height + 4)
		end)
	end

	local closeSelf
	local function setOpen(state)
		if state == open then
			return
		end
		open = state
		if open then
			if S.OpenDropdown and S.OpenDropdown ~= closeSelf then
				S.OpenDropdown()
			end
			S.OpenDropdown = closeSelf
			ensureSearch()
			if dirty then
				rebuild()
			end
			local height = listHeight()
			list.Visible = true
			Tween(list, { Size = UDim2.new(1, 0, 0, height) }, 0.2, nil, nil, "size")
			Tween(row, { Size = UDim2.new(1, 0, 0, baseHeight + height + 4) }, 0.2, nil, nil, "size")
			Tween(chevron, { Rotation = 180 }, 0.2, nil, nil, "rot")
			Tween(boxStroke, { Color = Theme.Accent }, 0.15, nil, nil, "color")
		else
			if S.OpenDropdown == closeSelf then
				S.OpenDropdown = nil
			end
			Tween(list, { Size = UDim2.new(1, 0, 0, 0) }, 0.16, nil, nil, "size")
			local tween = Tween(row, { Size = UDim2.new(1, 0, 0, baseHeight) }, 0.16, nil, nil, "size")
			Tween(chevron, { Rotation = 0 }, 0.16, nil, nil, "rot")
			Tween(boxStroke, { Color = Theme.Divider }, 0.15, nil, nil, "color")
			if tween then
				tween.Completed:Once(function(playback)
					if playback == Enum.PlaybackState.Completed and not open then
						list.Visible = false
					end
				end)
			else
				list.Visible = false
			end
		end
	end
	closeSelf = function()
		setOpen(false)
	end

	S.Connect(box.Activated, function()
		setOpen(not open)
	end)
	S.Connect(box.MouseEnter, function()
		Tween(box, { BackgroundColor3 = Theme.ElementHover }, 0.15, nil, nil, "bg")
	end)
	S.Connect(box.MouseLeave, function()
		Tween(box, { BackgroundColor3 = Theme.Element }, 0.15, nil, nil, "bg")
	end)

	ctrl.Set = Bind(ctrl, function(value, silent)
		if multi then
			ctrl.Value = ToSelectionList(value, ctrl.Options)
		else
			if type(value) == "table" then
				local source = value
				value = source[1]
				if value == nil then
					for key, enabled in pairs(source) do
						if enabled == true then
							value = key
							break
						end
					end
				end
			end
			ctrl.Value = value
		end
		display()
		for button, optionValue in pairs(optionButtons) do
			paint(button, optionValue)
		end
		if silent then
			return
		end
		if multi then
			SafeCall(o.Callback, table.clone(ctrl.Value))
		else
			SafeCall(o.Callback, ctrl.Value)
		end
	end)
	ctrl.Get = Bind(ctrl, function()
		if multi then
			return table.clone(ctrl.Value)
		end
		return ctrl.Value
	end)
	ctrl.SetValues = Bind(ctrl, function(values)
		ctrl.Options = NormalizeOptions(values or {})
		dirty = true
		if open then
			ensureSearch()
			rebuild()
			local height = listHeight()
			list.Size = UDim2.new(1, 0, 0, height)
			row.Size = UDim2.new(1, 0, 0, baseHeight + height + 4)
		end
		display()
	end)
	ctrl.Refresh = ctrl.SetValues
	ctrl.SetOptions = ctrl.SetValues
	ctrl.SetList = ctrl.SetValues
	ctrl.Open = Bind(ctrl, function()
		setOpen(true)
	end)
	ctrl.Close = Bind(ctrl, function()
		setOpen(false)
	end)

	if multi then
		ctrl.Default = ToSelectionList(o.Default or {}, ctrl.Options)
		ctrl.Value = table.clone(ctrl.Default)
	else
		local default = o.Default
		if type(default) == "table" then
			default = default[1]
		end
		ctrl.Default = default
		ctrl.Value = default
	end
	display()
	FinishRow(win, S, section, row, ctrl, o, baseHeight)
	if multi then
		SafeCall(o.Callback, table.clone(ctrl.Value))
	else
		SafeCall(o.Callback, ctrl.Value)
	end
	return ctrl
end

function Elements.Input(win, S, section, o)
	o = Options(o)
	local ctrl = { Type = "Input", Name = o.Name, Flag = o.Flag }
	ctrl.Default = o.Default ~= nil and tostring(o.Default) or ""
	local row = NewRow(false)
	local _, description = RowTexts(win, row, o, 0, false)
	Padding(row, 5, 8, 5, 8)

	local placeholderSource = tostring(o.Placeholder or o.PlaceholderText or "")
	local boxY = description and 36 or 22
	local box = Create("TextBox", {
		Name = "Box",
		BackgroundColor3 = Theme.Element,
		BorderSizePixel = 0,
		ClearTextOnFocus = false,
		ClipsDescendants = true,
		Font = Fonts.Regular,
		TextSize = 12,
		TextColor3 = Theme.Text,
		PlaceholderColor3 = Theme.Muted,
		PlaceholderText = Translate(win, placeholderSource),
		Text = ctrl.Default,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(0, boxY),
		Size = UDim2.new(1, 0, 0, 28),
	}, row) -- direct child of the row (bridge reads Row:FindFirstChildWhichIsA("TextBox"))
	local function refreshInputPlaceholder()
		box.PlaceholderText = Translate(win, placeholderSource)
	end
	table.insert(win._refreshers, refreshInputPlaceholder)
	Corner(box, 6)
	local boxStroke = Stroke(box, Theme.Divider, 1)
	Padding(box, 0, 10, 0, 10)
	row.Size = UDim2.new(1, 0, 0, boxY + 38)
	ctrl.Box = box
	ctrl.Value = ctrl.Default

	S.Connect(box.Focused, function()
		Tween(boxStroke, { Color = Theme.Accent }, 0.15, nil, nil, "color")
	end)
	S.Connect(box.FocusLost, function()
		Tween(boxStroke, { Color = Theme.Divider }, 0.15, nil, nil, "color")
		local text = box.Text
		if o.Numeric and text ~= "" and not tonumber(text) then
			box.Text = ctrl.Value
			return
		end
		ctrl.Value = text
		SafeCall(o.Callback, text)
	end)

	ctrl.Set = Bind(ctrl, function(value, silent)
		value = value == nil and "" or tostring(value)
		box.Text = value
		ctrl.Value = value
		if not silent then
			SafeCall(o.Callback, value)
		end
	end)
	ctrl.Get = Bind(ctrl, function()
		return ctrl.Value
	end)
	ctrl.SetPlaceholder = Bind(ctrl, function(text)
		placeholderSource = tostring(text or "")
		refreshInputPlaceholder()
	end)

	FinishRow(win, S, section, row, ctrl, o, boxY + 38)
	SafeCall(o.Callback, ctrl.Value)
	return ctrl
end

function Elements.Keybind(win, S, section, o)
	o = Options(o)
	local ctrl = { Type = "Keybind", Name = o.Name, Flag = o.Flag }
	ctrl.Default = ToKeyName(o.Default or o.Key)
	local row = NewRow(true)
	local _, _ = RowTexts(win, row, o, 96, true)
	Padding(row, 6, 8, 6, 8)

	local keyButton = Create("TextButton", {
		Name = "Key",
		AutoButtonColor = false,
		AnchorPoint = Vector2.new(1, 0),
		BackgroundColor3 = Theme.Element,
		BorderSizePixel = 0,
		Font = Fonts.Bold,
		TextSize = 11,
		TextColor3 = Theme.AccentLight,
		Position = UDim2.new(1, 0, 0, -2),
		Size = UDim2.fromOffset(0, 22),
		AutomaticSize = AUTO_X,
		Text = ctrl.Default,
	}, row)
	Corner(keyButton, 6)
	local keyStroke = Stroke(keyButton, Theme.Divider, 1)
	Padding(keyButton, 0, 10, 0, 10)

	ctrl.Value = ctrl.Default
	ctrl._callback = o.Callback

	ctrl.Set = Bind(ctrl, function(value, silent)
		ctrl.Value = ToKeyName(value)
		keyButton.Text = ctrl.Value
		keyStroke.Color = Theme.Divider
		if not silent then
			SafeCall(o.ChangedCallback or o.OnChanged, ctrl.Value)
		end
	end)
	ctrl.Get = Bind(ctrl, function()
		return ctrl.Value
	end)

	S.Connect(keyButton.Activated, function()
		S.ListeningKeybind = ctrl
		keyButton.Text = "..."
		keyStroke.Color = Theme.Accent
	end)
	table.insert(S.Keybinds, ctrl)

	FinishRow(win, S, section, row, ctrl, o, 30 + DescHeight(o))
	return ctrl
end

function Elements.Color(win, S, section, o)
	o = Options(o)
	local ctrl = { Type = "Color", Name = o.Name, Flag = o.Flag }
	ctrl.Default = ToColor(o.Default or o.Color, Theme.Accent)
	local hue, saturation, brightness = ctrl.Default:ToHSV()

	local row = NewRow(false)
	row.ClipsDescendants = true
	local _, description = RowTexts(win, row, o, 50, false)
	Padding(row, 6, 8, 6, 8)

	local swatch = Create("TextButton", {
		Name = "Swatch",
		AutoButtonColor = false,
		AnchorPoint = Vector2.new(1, 0),
		BackgroundColor3 = ctrl.Default,
		BorderSizePixel = 0,
		Text = "",
		Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.fromOffset(38, 18),
	}, row)
	Corner(swatch, 5)
	Stroke(swatch, Theme.Divider, 1)

	local headerHeight = description and 34 or 20
	local panel = Create("Frame", {
		Name = "Panel",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, headerHeight + 8),
		Size = UDim2.new(1, 0, 0, 118),
		Visible = false,
	}, row)

	local svBox = Create("Frame", {
		BackgroundColor3 = Color3.fromHSV(hue, 1, 1),
		BorderSizePixel = 0,
		Size = UDim2.new(1, -28, 0, 88),
	}, panel)
	Corner(svBox, 6)
	local whiteLayer = Create("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Size = UDim2.fromScale(1, 1) }, svBox)
	Corner(whiteLayer, 6)
	Create("UIGradient", { Transparency = NumberSequence.new(0, 1) }, whiteLayer)
	local blackLayer = Create("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, Size = UDim2.fromScale(1, 1) }, svBox)
	Corner(blackLayer, 6)
	Create("UIGradient", { Transparency = NumberSequence.new(1, 0), Rotation = 90 }, blackLayer)
	local svCursor = Create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(10, 10),
		ZIndex = 3,
	}, svBox)
	Corner(svCursor, 0.5, true)
	Stroke(svCursor, Color3.new(1, 1, 1), 2)

	local hueBar = Create("Frame", {
		AnchorPoint = Vector2.new(1, 0),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.new(0, 18, 0, 88),
	}, panel)
	Corner(hueBar, 6)
	local hueKeys = {}
	for index = 0, 6 do
		hueKeys[#hueKeys + 1] = ColorSequenceKeypoint.new(index / 6, Color3.fromHSV(index / 6, 1, 1))
	end
	Create("UIGradient", { Color = ColorSequence.new(hueKeys), Rotation = 90 }, hueBar)
	local hueCursor = Create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.new(1, 4, 0, 3),
	}, hueBar)
	Corner(hueCursor, 2)

	local hexBox = Create("TextBox", {
		BackgroundColor3 = Theme.Element,
		BorderSizePixel = 0,
		ClearTextOnFocus = false,
		Font = Fonts.Regular,
		TextSize = 12,
		TextColor3 = Theme.Text,
		Text = "",
		Position = UDim2.fromOffset(0, 94),
		Size = UDim2.new(1, 0, 0, 24),
	}, panel)
	Corner(hexBox, 5)
	Stroke(hexBox, Theme.Divider, 1)

	local baseHeight = headerHeight + 12
	row.Size = UDim2.new(1, 0, 0, baseHeight)
	local open = false

	local function render()
		local color = Color3.fromHSV(hue, saturation, brightness)
		ctrl.Value = color
		swatch.BackgroundColor3 = color
		svBox.BackgroundColor3 = Color3.fromHSV(hue, 1, 1)
		svCursor.Position = UDim2.fromScale(saturation, 1 - brightness)
		hueCursor.Position = UDim2.fromScale(0.5, hue)
		hexBox.Text = "#" .. color:ToHex():upper()
	end

	local function commit()
		SafeCall(o.Callback, ctrl.Value)
	end

	local function fromSV(input)
		local size, origin = svBox.AbsoluteSize, svBox.AbsolutePosition
		if size.X <= 0 or size.Y <= 0 then
			return
		end
		saturation = math.clamp((input.Position.X - origin.X) / size.X, 0, 1)
		brightness = 1 - math.clamp((input.Position.Y - origin.Y) / size.Y, 0, 1)
		render()
		commit()
	end
	local function fromHue(input)
		local size, origin = hueBar.AbsoluteSize, hueBar.AbsolutePosition
		if size.Y <= 0 then
			return
		end
		hue = math.clamp((input.Position.Y - origin.Y) / size.Y, 0, 0.999)
		render()
		commit()
	end

	S.Connect(svBox.InputBegan, function(input)
		if IsPointerDown(input) then
			fromSV(input)
			S.BeginDrag(input, fromSV)
		end
	end)
	S.Connect(hueBar.InputBegan, function(input)
		if IsPointerDown(input) then
			fromHue(input)
			S.BeginDrag(input, fromHue)
		end
	end)
	S.Connect(hexBox.FocusLost, function()
		local color = ToColor(hexBox.Text, nil)
		if color then
			hue, saturation, brightness = color:ToHSV()
		end
		render()
		commit()
	end)
	S.Connect(swatch.Activated, function()
		open = not open
		panel.Visible = true
		local tween = Tween(row, { Size = UDim2.new(1, 0, 0, open and baseHeight + 126 or baseHeight) }, 0.2, nil, nil, "size")
		if not open then
			if tween then
				tween.Completed:Once(function(playback)
					if playback == Enum.PlaybackState.Completed and not open then
						panel.Visible = false
					end
				end)
			else
				panel.Visible = false
			end
		end
	end)

	ctrl.Set = Bind(ctrl, function(value, silent)
		local color = ToColor(value, ctrl.Value)
		hue, saturation, brightness = color:ToHSV()
		render()
		if not silent then
			commit()
		end
	end)
	ctrl.Get = Bind(ctrl, function()
		return ctrl.Value
	end)

	render()
	FinishRow(win, S, section, row, ctrl, o, baseHeight)
	commit()
	return ctrl
end

function Elements.Label(win, S, section, o)
	local text
	if type(o) == "table" then
		text = o.Text or o.Content or o.Name or o.Title or ""
	else
		text = o
		o = {}
	end
	local row = NewRow(true)
	local label = TextLabel(row, {
		Name = "Title",
		Font = Fonts.Regular,
		TextSize = 12,
		TextColor3 = Theme.LabelText,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = AUTO_Y,
		TextWrapped = true,
		RichText = true,
		TextYAlignment = Enum.TextYAlignment.Top,
	})
	local labelEntry = RegisterText(win, label, tostring(text or ""))
	Padding(row, 2, 8, 2, 8)

	local proxy = { Type = "Label", Label = label, Instance = label }
	proxy.SetText = Bind(proxy, function(value)
		labelEntry.Source = tostring(value)
		label.Text = Translate(win, labelEntry.Source)
	end)
	proxy.Set = proxy.SetText
	proxy.Get = Bind(proxy, function()
		return label.Text
	end)
	proxy.SetColor = Bind(proxy, function(color)
		label.TextColor3 = ToColor(color, Theme.LabelText)
	end)

	local forwarded = { Text = true, TextColor3 = true, Visible = true, TextSize = true, RichText = true, Font = true }
	setmetatable(proxy, {
		__index = function(_, key)
			if key == "Value" then
				return label.Text
			end
			if forwarded[key] then
				return label[key]
			end
			return nil
		end,
		__newindex = function(self, key, value)
			if key == "Value" or key == "Text" then
				labelEntry.Source = tostring(value)
				label.Text = Translate(win, labelEntry.Source)
			elseif forwarded[key] then
				label[key] = value
			else
				rawset(self, key, value)
			end
		end,
	})

	FinishRow(win, S, section, row, proxy, o, 20 + math.floor(#tostring(text or "") / 40) * 14)
	return proxy
end

------------------------------------------------------------------------------
-- Custom row: hosts any lightweight frame built by the caller (lists, live panels...)
------------------------------------------------------------------------------
function Elements.Custom(win, S, section, o)
	o = Options(o)
	local ctrl = { Type = "Custom", Name = o.Name }
	local row = NewRow(o.Height == nil)
	if o.Height then
		row.Size = UDim2.new(1, 0, 0, o.Height)
	end
	Padding(row, o.PaddingY or 2, o.PaddingX or 8, o.PaddingY or 2, o.PaddingX or 8)
	ctrl.Frame = row
	if type(o.Build) == "function" then
		o.Build(row, ctrl)
	end
	FinishRow(win, S, section, row, ctrl, { Name = o.Name }, o.Estimate or o.Height or 60)
	return ctrl
end

function Elements.Paragraph(win, S, section, o)
	o = Options(o)
	local proxy = Elements.Label(win, S, section, {
		Text = string.format(
			'<b><font color="#F2F2F7">%s</font></b>\n%s',
			EscapeRich(o.Title or o.Name or ""),
			EscapeRich(o.Content or o.Desc or "")
		),
	})
	return proxy
end

------------------------------------------------------------------------------
-- Section
------------------------------------------------------------------------------
local function CreateSection(win, S, page, holder, tab, o)
	o = Options(o)
	local name = tostring(o.Name or o.Title or "Section")
	local descText = o.Desc or o.Description
	local hasDesc = descText ~= nil and descText ~= ""
	local section = {
		Name = name,
		Title = name,
		Desc = descText,
		Window = win,
		Parent = tab,
		Holder = holder,
		Page = page,
		Est = 0,
		Count = 0,
		Rows = {},
	}

	local card = Create("Frame", {
		Name = "Section",
		BackgroundColor3 = Theme.Card,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = AUTO_Y,
		Visible = false,
	})
	Corner(card, 10)
	local cardStroke = Stroke(card, Theme.CardStroke, 1)
	Padding(card, 12, 8, 12, 8)
	ListLayout(card, 0)

	local headerHeight = hasDesc and 44 or 36
	local header = Create("Frame", {
		Name = "Header",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, headerHeight),
		LayoutOrder = 1,
	}, card)
	Padding(header, 0, 8, 0, 8)

	local chip = Create("Frame", {
		BackgroundColor3 = Theme.AccentSoft,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(26, 26),
	}, header)
	Corner(chip, 7)
	Stroke(chip, Theme.Accent, 1, 0.6)
	local icon = DrawIcon(chip, o.Icon or "settings", 14, Theme.AccentLight)
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)

	local titleLabel = TextLabel(header, {
		Font = Fonts.Bold,
		TextSize = 13,
		Position = UDim2.fromOffset(36, hasDesc and 0 or 4),
		Size = UDim2.new(1, -64, 0, 17),
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	RegisterText(win, titleLabel, name, "upper")
	if hasDesc then
		local descLabel = TextLabel(header, {
			Font = Fonts.Regular,
			TextSize = 11,
			TextColor3 = Theme.SubText,
			Position = UDim2.fromOffset(36, 18),
			Size = UDim2.new(1, -64, 0, 14),
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		RegisterText(win, descLabel, descText)
	end
	local divider = Create("Frame", {
		Name = "Divider",
		AnchorPoint = Vector2.new(0, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Position = UDim2.new(0, 0, 1, 0),
		Size = UDim2.new(1, 0, 0, 1),
	}, header)
	-- static accent fade on the divider (no runtime cost)
	Create("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Theme.Accent),
			ColorSequenceKeypoint.new(0.35, Theme.Divider),
			ColorSequenceKeypoint.new(1, Theme.Divider),
		}),
	}, divider)

	-- collapse chevron (click the header to fold the card)
	local chevron = DrawIcon(header, "chevron-down", 14, Theme.Muted)
	chevron.AnchorPoint = Vector2.new(1, 0)
	chevron.Position = UDim2.new(1, 0, 0, 6)
	local headerHit = Create("TextButton", {
		Name = "Hit",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Text = "",
		Size = UDim2.fromScale(1, 1),
	}, header)

	local container = Create("Frame", {
		Name = "Container",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = AUTO_Y,
		LayoutOrder = 2,
	}, card)
	ListLayout(container, 7)
	Padding(container, 10, 0, 0, 0)

	section.Card = card
	section.Frame = card
	section.Container = container
	section.TitleLabel = titleLabel
	section.HeaderHeight = headerHeight
	section.Est = headerHeight + 36
	section.Collapsed = false

	local function setCollapsed(state)
		section.Collapsed = state == true
		container.Visible = not section.Collapsed
		divider.Visible = not section.Collapsed
		Tween(chevron, { Rotation = section.Collapsed and -90 or 0 }, 0.18, nil, nil, "rot")
		MarkDirty(S, page)
	end
	section.SetCollapsed = Bind(section, setCollapsed)
	S.Connect(headerHit.Activated, function()
		setCollapsed(not section.Collapsed)
	end)
	S.Connect(card.MouseEnter, function()
		Tween(cardStroke, { Color = Theme.Stroke }, 0.15, nil, nil, "hover")
	end)
	S.Connect(card.MouseLeave, function()
		Tween(cardStroke, { Color = Theme.CardStroke }, 0.15, nil, nil, "hover")
	end)

	table.insert(page.Sections, section)
	card.LayoutOrder = #page.Sections
	card.Parent = page.Left
	MarkDirty(S, page)

	for kind, builder in pairs(Elements) do
		section["Add" .. kind] = Bind(section, function(opts)
			return builder(win, S, section, opts)
		end)
	end
	section.AddTextbox = section.AddInput
	section.AddTextBox = section.AddInput
	section.AddColorPicker = section.AddColor
	section.AddColorpicker = section.AddColor
	section.AddBind = section.AddKeybind
	section.SetTitle = Bind(section, function(text)
		section.Title = tostring(text)
		titleLabel.Text = Translate(win, section.Title, "upper")
	end)
	return section
end

------------------------------------------------------------------------------
-- Window
------------------------------------------------------------------------------
function SylPhinUI.CreateWindow(first, second)
	local opts = first == SylPhinUI and second or first
	if type(opts) ~= "table" then
		opts = {}
	end

	local titleText = tostring(opts.Title or "SylPhin")
	local subTitleText = tostring(opts.SubTitle or opts.Subtitle or "Blox Fruits")
	local versionText = tostring(opts.Version or ("v" .. SylPhinUI.Version))
	local folder = tostring(opts.ConfigFolder or opts.Folder or "SylPhin")
	local SIDEBAR = 200

	local preset = SylPhinUI.Themes[opts.Theme or "Violet"]
	if type(opts.Theme) == "table" then
		preset = opts.Theme
	end
	if preset then
		for key, value in pairs(preset) do
			Theme[key] = value
		end
	end

	local win = {
		Title = titleText,
		SubTitle = subTitleText,
		Version = versionText,
		Options = opts,
		ConfigFolder = folder,
		Flags = {},
		Connections = {},
		Dictionary = type(opts.Dictionary) == "table" and opts.Dictionary or {},
		Index = {},
		Tabs = {},
		Language = opts.Language or "English",
		Lite = false,
		Device = "PC",
		Visible = true,
		Destroyed = false,
		_texts = {},
		_refreshers = {},
	}

	local S = {
		Keybinds = {},
		Toasts = {},
		ToastOrder = 0,
		Pages = {},
		Scale = 1,
		UserScale = math.clamp((tonumber(opts.UserScale) or 100) / 100, 0.5, 1.3),
		SingleColumn = false,
		Maximized = false,
		ActiveCount = 0,
		BaseSize = Vector2.new(tonumber(opts.Width) or 820, tonumber(opts.Height) or 520),
		ToggleKey = opts.ToggleKey or opts.MinimizeKey or Enum.KeyCode.RightControl,
	}

	local function Connect(signal, fn)
		local connection = signal:Connect(fn)
		table.insert(win.Connections, connection)
		return connection
	end
	S.Connect = Connect
	win.Connect = Connect

	S.BeginDrag = function(input, move, finish)
		S.Drag = {
			Input = input,
			Touch = input.UserInputType == Enum.UserInputType.Touch,
			Move = move,
			End = finish,
		}
	end
	win.BeginDrag = S.BeginDrag

	-- Device / lite-mode persistence
	local devicePath = folder .. "/Device.json"
	pcall(function()
		if isfile and isfile(devicePath) then
			local data = HttpService:JSONDecode(readfile(devicePath))
			win.Lite = data.Lite == true
		end
	end)
	Runtime.Lite = win.Lite

	local function EnsureFolder()
		pcall(function()
			if isfolder and makefolder and not isfolder(folder) then
				makefolder(folder)
			end
		end)
	end

	if opts.Device then
		win.Device = tostring(opts.Device) == "Mobile" and "Mobile" or "PC"
	elseif UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		win.Device = "Mobile"
	end

	--------------------------------------------------------------------------
	-- ScreenGui
	--------------------------------------------------------------------------
	local gui = Create("ScreenGui", {
		Name = "SylPhinUI",
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = tonumber(opts.DisplayOrder) or 50,
		IgnoreGuiInset = false,
	})
	pcall(function()
		if syn and syn.protect_gui then
			syn.protect_gui(gui)
		end
	end)
	local parented = pcall(function()
		gui.Parent = (gethui and gethui()) or game:GetService("CoreGui")
	end)
	if not parented or not gui.Parent then
		gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
	end
	win.Gui = gui

	--------------------------------------------------------------------------
	-- Main window shell
	--------------------------------------------------------------------------
	local main = Create("Frame", {
		Name = "Main",
		Active = true,
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Theme.Window,
		BackgroundTransparency = Theme.WindowTransparency,
		BorderSizePixel = 0,
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(S.BaseSize.X, S.BaseSize.Y),
		ZIndex = 10,
	}, gui)
	Corner(main, 14)
	-- gradient border: accent glints in the top-left corner (static, zero runtime cost)
	local mainStroke = Stroke(main, Color3.new(1, 1, 1), 1)
	Create("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Theme.Accent),
			ColorSequenceKeypoint.new(0.38, Theme.Stroke),
			ColorSequenceKeypoint.new(1, Theme.Stroke),
		}),
		Rotation = 30,
	}, mainStroke)
	local uiScale = Create("UIScale", { Scale = 1 }, main)
	win.Main = main

	-- soft accent glow behind the top of the window (one static gradient frame)
	local glow = Create("Frame", {
		Name = "Glow",
		BackgroundColor3 = Theme.Accent,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 150),
	}, main)
	Corner(glow, 14)
	Create("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.84),
			NumberSequenceKeypoint.new(0.55, 0.96),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Rotation = 70,
	}, glow)

	--------------------------------------------------------------------------
	-- Sidebar: brand, tabs, footer
	--------------------------------------------------------------------------
	local sidebar = Create("Frame", {
		Name = "Sidebar",
		BackgroundTransparency = 1,
		Size = UDim2.new(0, SIDEBAR, 1, 0),
	}, main)

	local brand = Create("Frame", {
		Name = "Brand",
		Active = true,
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(16, 16),
		Size = UDim2.new(1, -32, 0, 44),
	}, sidebar)
	local logoAsset = tostring(opts.Logo or "rbxassetid://111969059791523")
	local logo = Create("ImageLabel", {
		Name = "Logo",
		BackgroundColor3 = Theme.Element,
		BorderSizePixel = 0,
		Image = logoAsset,
		ScaleType = Enum.ScaleType.Crop,
		Size = UDim2.fromOffset(42, 42),
	}, brand)
	Corner(logo, 12)
	Stroke(logo, Theme.Accent, 1, 0.35)
	TextLabel(brand, {
		Text = titleText,
		Font = Fonts.Bold,
		TextSize = 18,
		Position = UDim2.fromOffset(54, 2),
		Size = UDim2.new(1, -54, 0, 22),
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	TextLabel(brand, {
		Text = subTitleText,
		Font = Fonts.Bold,
		TextSize = 11,
		TextColor3 = Theme.AccentLight,
		Position = UDim2.fromOffset(54, 24),
		Size = UDim2.new(1, -54, 0, 16),
		TextTruncate = Enum.TextTruncate.AtEnd,
	})

	Create("Frame", {
		BackgroundColor3 = Theme.Divider,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(16, 74),
		Size = UDim2.new(1, -32, 0, 1),
	}, sidebar)

	local tabList = Create("ScrollingFrame", {
		Name = "Tabs",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(12, 84),
		Size = UDim2.new(1, -24, 1, -170),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = AUTO_Y,
		ScrollBarThickness = 0,
		ScrollingDirection = Enum.ScrollingDirection.Y,
	}, sidebar)
	ListLayout(tabList, 5)
	Padding(tabList, 1, 1, 1, 1)

	-- Sliding selection pill: one frame shared by every tab, moved with a single tween.
	-- It sits behind the buttons (earlier sibling), the buttons live in their own list frame
	-- so the UIListLayout never touches the indicator.
	local TAB_HEIGHT, TAB_GAP, TAB_PAD = 40, 5, 1
	local tabIndicator = Create("Frame", {
		Name = "Indicator",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(TAB_PAD, TAB_PAD),
		Size = UDim2.new(1, -TAB_PAD * 2, 0, TAB_HEIGHT),
		Visible = false,
	}, tabList)
	Corner(tabIndicator, 10)
	Stroke(tabIndicator, Theme.Accent, 1, 0.35)
	local indicatorBar = Create("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		BackgroundColor3 = Theme.Accent,
		BorderSizePixel = 0,
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.fromOffset(3, 18),
	}, tabIndicator)
	Corner(indicatorBar, 2)
	Create("UIGradient", {
		Color = ColorSequence.new(Theme.AccentSoft, Theme.Popup),
		Transparency = NumberSequence.new(0, 0.15),
	}, tabIndicator)

	local tabButtons = Create("Frame", {
		Name = "Buttons",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = AUTO_Y,
	}, tabList)
	ListLayout(tabButtons, TAB_GAP)
	Padding(tabButtons, TAB_PAD, TAB_PAD, TAB_PAD, TAB_PAD)

	local function MoveIndicator(tab, instant)
		local index = table.find(win.Tabs, tab)
		if not index then
			return
		end
		local target = UDim2.fromOffset(TAB_PAD, TAB_PAD + (index - 1) * (TAB_HEIGHT + TAB_GAP))
		if instant or not tabIndicator.Visible then
			tabIndicator.Visible = true
			Tween(tabIndicator, { Position = target }, 0, nil, nil, "slide")
		else
			Tween(tabIndicator, { Position = target }, 0.28, Enum.EasingStyle.Quint, Enum.EasingDirection.Out, "slide")
			-- tiny squash on the accent bar for a springy feel (same user action)
			indicatorBar.Size = UDim2.fromOffset(3, 10)
			Tween(indicatorBar, { Size = UDim2.fromOffset(3, 18) }, 0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out, "bar")
		end
	end

	local footer = Create("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		BackgroundColor3 = Theme.Card,
		BorderSizePixel = 0,
		Position = UDim2.new(0, 12, 1, -12),
		Size = UDim2.new(1, -24, 0, 62),
	}, sidebar)
	Corner(footer, 10)
	Stroke(footer, Theme.CardStroke, 1)
	local footerDot = Create("Frame", {
		BackgroundColor3 = Theme.Accent,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(14, 17),
		Size = UDim2.fromOffset(7, 7),
	}, footer)
	Corner(footerDot, 0.5, true)
	TextLabel(footer, {
		Font = Fonts.Bold,
		TextSize = 12,
		Text = titleText .. "  ·  " .. versionText,
		Position = UDim2.fromOffset(28, 11),
		Size = UDim2.new(1, -86, 0, 18),
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	-- shortcut hint chip (PC only)
	local keyName = typeof(S.ToggleKey) == "EnumItem" and S.ToggleKey.Name or tostring(S.ToggleKey)
	keyName = keyName:gsub("Right", "R"):gsub("Left", "L"):gsub("Control", "Ctrl")
	local keyChip = TextLabel(footer, {
		Text = keyName,
		Font = Fonts.Bold,
		TextSize = 9,
		TextColor3 = Theme.SubText,
		TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundColor3 = Theme.Element,
		BackgroundTransparency = 0,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 11),
		Size = UDim2.fromOffset(0, 18),
		AutomaticSize = AUTO_X,
	})
	Corner(keyChip, 5)
	Stroke(keyChip, Theme.Divider, 1)
	Padding(keyChip, 0, 6, 0, 6)
	local footerSub = TextLabel(footer, {
		Font = Fonts.Regular,
		TextSize = 11,
		TextColor3 = Theme.SubText,
		Position = UDim2.fromOffset(14, 34),
		Size = UDim2.new(1, -24, 0, 16),
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local function RefreshFooter()
		local playerName = ""
		pcall(function()
			playerName = "  ·  @" .. LocalPlayer.Name
		end)
		footerSub.Text = Translate(win, "Auto save") .. playerName
	end
	RefreshFooter()
	table.insert(win._refreshers, RefreshFooter)

	Create("Frame", {
		BackgroundColor3 = Theme.Divider,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(SIDEBAR, 0),
		Size = UDim2.new(0, 1, 1, 0),
	}, main)

	--------------------------------------------------------------------------
	-- Main area: header, sub-tabs, content panel
	--------------------------------------------------------------------------
	local area = Create("Frame", {
		Name = "Area",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(SIDEBAR + 1, 0),
		Size = UDim2.new(1, -(SIDEBAR + 1), 1, 0),
	}, main)

	local header = Create("Frame", {
		Name = "Header",
		Active = true,
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(20, 16),
		Size = UDim2.new(1, -40, 0, 48),
	}, area)

	local titleRow = Create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -308, 0, 26),
	}, header)
	ListLayout(titleRow, 10, Enum.FillDirection.Horizontal, nil, Enum.VerticalAlignment.Center)
	local badge = Create("Frame", {
		BackgroundColor3 = Theme.AccentSoft,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(0, 20),
		AutomaticSize = AUTO_X,
		LayoutOrder = 1,
	}, titleRow)
	Corner(badge, 0.5, true)
	Stroke(badge, Theme.Accent, 1, 0.45)
	Padding(badge, 0, 9, 0, 9)
	TextLabel(badge, {
		Text = Utf8Upper(titleText) .. "  " .. versionText,
		Font = Fonts.Bold,
		TextSize = 10,
		TextColor3 = Theme.AccentLight,
		Size = UDim2.fromOffset(0, 20),
		AutomaticSize = AUTO_X,
	})
	local headerTitle = TextLabel(titleRow, {
		Font = Fonts.Bold,
		TextSize = 21,
		Size = UDim2.fromOffset(0, 26),
		AutomaticSize = AUTO_X,
		LayoutOrder = 2,
	})
	local headerDesc = TextLabel(header, {
		Font = Fonts.Regular,
		TextSize = 12,
		TextColor3 = Theme.SubText,
		Position = UDim2.fromOffset(0, 30),
		Size = UDim2.new(1, -308, 0, 16),
		TextTruncate = Enum.TextTruncate.AtEnd,
	})

	local controls = Create("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 6),
		Size = UDim2.fromOffset(304, 34),
	}, header)
	ListLayout(controls, 8, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center)

	local langPill = Create("TextButton", {
		Name = "LangSwitch",
		AutoButtonColor = false,
		BackgroundColor3 = Theme.Element,
		BackgroundTransparency = 0.2,
		BorderSizePixel = 0,
		Text = "",
		Size = UDim2.fromOffset(0, 34),
		AutomaticSize = AUTO_X,
		LayoutOrder = -1,
	}, controls)
	Corner(langPill, 10)
	local langStroke = Stroke(langPill, Theme.Accent, 1, 0.45)
	Padding(langPill, 0, 10, 0, 10)
	ListLayout(langPill, 6, Enum.FillDirection.Horizontal, nil, Enum.VerticalAlignment.Center)
	local langIcon, paintLangIcon = DrawIcon(langPill, "globe", 13, Theme.AccentLight)
	langIcon.LayoutOrder = 1
	local langCodeLabel = TextLabel(langPill, {
		Font = Fonts.Bold,
		TextSize = 11,
		TextColor3 = Theme.AccentLight,
		Size = UDim2.fromOffset(0, 34),
		AutomaticSize = AUTO_X,
		LayoutOrder = 2,
	})
	S.UpdateLang = function()
		langCodeLabel.Text = win.Language == VIETNAMESE and "VI" or "EN"
	end
	S.UpdateLang()
	table.insert(win._refreshers, S.UpdateLang)
	Connect(langPill.MouseEnter, function()
		Tween(langPill, { BackgroundColor3 = Theme.ElementHover, BackgroundTransparency = 0 }, 0.15, nil, nil, "bg")
		Tween(langStroke, { Transparency = 0.1 }, 0.15, nil, nil, "stroke")
		paintLangIcon(Theme.Text)
	end)
	Connect(langPill.MouseLeave, function()
		Tween(langPill, { BackgroundColor3 = Theme.Element, BackgroundTransparency = 0.2 }, 0.15, nil, nil, "bg")
		Tween(langStroke, { Transparency = 0.45 }, 0.15, nil, nil, "stroke")
		paintLangIcon(Theme.AccentLight)
	end)
	Connect(langPill.Activated, function()
		local nextLang = win.Language == VIETNAMESE and "English" or VIETNAMESE
		win.SetLanguage(nextLang)
		if type(opts.OnLanguageChanged) == "function" then
			SafeCall(opts.OnLanguageChanged, nextLang)
		end
	end)

	local activePill = Create("Frame", {
		BackgroundColor3 = Theme.Element,
		BackgroundTransparency = 0.2,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(0, 34),
		AutomaticSize = AUTO_X,
		LayoutOrder = 0,
	}, controls)
	Corner(activePill, 10)
	Stroke(activePill, Theme.Accent, 1, 0.55)
	Padding(activePill, 0, 12, 0, 12)
	ListLayout(activePill, 8, Enum.FillDirection.Horizontal, nil, Enum.VerticalAlignment.Center)
	local activeDot = Create("Frame", {
		BackgroundColor3 = Theme.Accent,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(7, 7),
		LayoutOrder = 1,
	}, activePill)
	Corner(activeDot, 0.5, true)
	local activeLabel = TextLabel(activePill, {
		Font = Fonts.Bold,
		TextSize = 11,
		TextColor3 = Theme.AccentLight,
		Size = UDim2.fromOffset(0, 34),
		AutomaticSize = AUTO_X,
		LayoutOrder = 2,
	})
	S.UpdateActive = function()
		activeLabel.Text = string.format("%d %s", S.ActiveCount, Translate(win, "enabled"))
	end
	S.UpdateActive()
	table.insert(win._refreshers, S.UpdateActive)

	local function ControlButton(iconName, order, hoverColor)
		local button = Create("TextButton", {
			AutoButtonColor = false,
			BackgroundColor3 = Theme.Element,
			BackgroundTransparency = 0.2,
			BorderSizePixel = 0,
			Text = "",
			Size = UDim2.fromOffset(34, 34),
			LayoutOrder = order,
		}, controls)
		Corner(button, 10)
		Stroke(button, Theme.Divider, 1)
		local holder = { Button = button }
		local function draw(name)
			if holder.Icon then
				holder.Icon:Destroy()
			end
			local icon, paint = DrawIcon(button, name, 14, Theme.SubText)
			icon.AnchorPoint = Vector2.new(0.5, 0.5)
			icon.Position = UDim2.fromScale(0.5, 0.5)
			holder.Icon, holder.Paint = icon, paint
		end
		draw(iconName)
		holder.Draw = draw
		Connect(button.MouseEnter, function()
			Tween(button, { BackgroundColor3 = hoverColor or Theme.ElementHover, BackgroundTransparency = 0 }, 0.15, nil, nil, "bg")
			holder.Paint(Theme.Text)
		end)
		Connect(button.MouseLeave, function()
			Tween(button, { BackgroundColor3 = Theme.Element, BackgroundTransparency = 0.2 }, 0.15, nil, nil, "bg")
			holder.Paint(Theme.SubText)
		end)
		return holder
	end

	local minimizeControl = ControlButton("minus", 1)
	local maximizeControl = ControlButton("square", 2)
	local closeControl = ControlButton("x", 3, Theme.DangerSoft)

	local subBarHolder = Create("Frame", {
		Name = "SubTabs",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(20, 74),
		Size = UDim2.new(1, -40, 0, 38),
		Visible = false,
	}, area)

	local panel = Create("Frame", {
		Name = "Panel",
		BackgroundColor3 = Theme.Panel,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Position = UDim2.fromOffset(20, 74),
		Size = UDim2.new(1, -40, 1, -90),
	}, area)
	Corner(panel, 12)
	Stroke(panel, Theme.PanelStroke, 1)

	local panelHeader = Create("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(16, 12),
		Size = UDim2.new(1, -32, 0, 40),
	}, panel)
	local panelTitle = TextLabel(panelHeader, {
		Font = Fonts.Bold,
		TextSize = 17,
		Size = UDim2.new(1, -232, 0, 22),
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local panelSub = TextLabel(panelHeader, {
		Font = Fonts.Bold,
		TextSize = 10,
		TextColor3 = Theme.Muted,
		Position = UDim2.fromOffset(0, 24),
		Size = UDim2.new(1, -232, 0, 14),
		TextTruncate = Enum.TextTruncate.AtEnd,
	})

	local searchFrame = Create("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		BackgroundColor3 = Theme.Element,
		BorderSizePixel = 0,
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(220, 32),
	}, panelHeader)
	Corner(searchFrame, 9)
	local searchStroke = Stroke(searchFrame, Theme.Divider, 1)
	local searchIcon = DrawIcon(searchFrame, "search", 14, Theme.Muted)
	searchIcon.AnchorPoint = Vector2.new(0, 0.5)
	searchIcon.Position = UDim2.new(0, 11, 0.5, 0)
	local searchBox = Create("TextBox", {
		BackgroundTransparency = 1,
		ClearTextOnFocus = false,
		Font = Fonts.Regular,
		TextSize = 12,
		TextColor3 = Theme.Text,
		PlaceholderColor3 = Theme.Muted,
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Left,
		ClipsDescendants = true,
		Position = UDim2.fromOffset(32, 0),
		Size = UDim2.new(1, -40, 1, 0),
	}, searchFrame)
	local function RefreshSearchPlaceholder()
		searchBox.PlaceholderText = Translate(win, "Search features...")
	end
	RefreshSearchPlaceholder()
	table.insert(win._refreshers, RefreshSearchPlaceholder)

	Create("Frame", {
		BackgroundColor3 = Theme.Divider,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(16, 62),
		Size = UDim2.new(1, -32, 0, 1),
	}, panel)

	local pageHolder = Create("Frame", {
		Name = "Pages",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(4, 66),
		Size = UDim2.new(1, -8, 1, -70),
	}, panel)

	-- empty / no-result state
	local emptyState = Create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		Position = UDim2.new(0.5, 0, 0.5, 30),
		Size = UDim2.fromOffset(280, 70),
		Visible = false,
	}, panel)
	local emptyIcon = DrawIcon(emptyState, "search", 24, Theme.Muted)
	emptyIcon.AnchorPoint = Vector2.new(0.5, 0)
	emptyIcon.Position = UDim2.fromScale(0.5, 0)
	local emptyText = TextLabel(emptyState, {
		Font = Fonts.Medium,
		TextSize = 12,
		TextColor3 = Theme.Muted,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 34),
		Size = UDim2.new(1, 0, 0, 18),
	})

	win.Navigation = { Frame = sidebar, TabList = tabList, Tabs = win.Tabs }
	win.Content = panel

	--------------------------------------------------------------------------
	-- Floating toggle button (draggable rounded box: SylPhin Bounty - FPS)
	--------------------------------------------------------------------------
	local floatingLabelPrefix = tostring(opts.FloatingTitle or "SylPhin Bounty")
	local floatingDashHex = "#" .. Theme.SubText:ToHex()
	local floatingFpsHex = "#" .. Theme.AccentLight:ToHex()
	local function FormatFloatingFps(fpsValue)
		return string.format(
			'%s <font color="%s">-</font> <font color="%s">%d FPS</font>',
			EscapeRich(floatingLabelPrefix),
			floatingDashHex,
			floatingFpsHex,
			fpsValue
		)
	end

	local floating = Create("TextButton", {
		Name = "SylPhinToggle",
		Active = true,
		AutoButtonColor = false,
		BackgroundColor3 = Theme.Window,
		BackgroundTransparency = 0.04,
		BorderSizePixel = 0,
		Text = "",
		Position = UDim2.new(0, 24, 0, 90),
		Size = UDim2.fromOffset(0, 40),
		AutomaticSize = AUTO_X,
		ZIndex = 25,
	}, gui)
	Corner(floating, 11)
	local floatingStroke = Stroke(floating, Theme.Accent, 1.4, 0.35)
	Padding(floating, 0, 13, 0, 8)
	ListLayout(floating, 9, Enum.FillDirection.Horizontal, nil, Enum.VerticalAlignment.Center)

	local floatingAvatar = Create("ImageLabel", {
		Name = "Avatar",
		BackgroundColor3 = Theme.Element,
		BorderSizePixel = 0,
		Image = logoAsset,
		ScaleType = Enum.ScaleType.Crop,
		Size = UDim2.fromOffset(26, 26),
		LayoutOrder = 1,
	}, floating)
	Corner(floatingAvatar, 7)
	Stroke(floatingAvatar, Theme.Accent, 1, 0.5)

	local floatingLabel = TextLabel(floating, {
		Name = "Label",
		RichText = true,
		Text = FormatFloatingFps(60),
		Font = Fonts.Bold,
		TextSize = 12,
		TextColor3 = Theme.Text,
		Size = UDim2.fromOffset(0, 40),
		AutomaticSize = AUTO_X,
		LayoutOrder = 2,
	})
	local floatingScale = Create("UIScale", { Scale = 1 }, floating)

	do
		local fpsFrames, fpsClock, lastShownFps = 0, os.clock(), 60
		Connect(RunService.Heartbeat, function()
			fpsFrames += 1
			local now = os.clock()
			local elapsed = now - fpsClock
			if elapsed >= 0.5 then
				local currentFps = math.clamp(math.floor(fpsFrames / elapsed + 0.5), 1, 999)
				fpsFrames, fpsClock = 0, now
				if floating.Visible and currentFps ~= lastShownFps then
					lastShownFps = currentFps
					floatingLabel.Text = FormatFloatingFps(currentFps)
				end
			end
		end)
	end

	--------------------------------------------------------------------------
	-- Toast holder (bottom-right)
	--------------------------------------------------------------------------
	local toastHolder = Create("Frame", {
		Name = "Toasts",
		AnchorPoint = Vector2.new(1, 1),
		BackgroundTransparency = 1,
		Position = UDim2.new(1, -16, 1, -16),
		Size = UDim2.new(0, 300, 1, -32),
		ZIndex = 40,
	}, gui)
	ListLayout(toastHolder, 8, nil, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Bottom)
	local toastScale = Create("UIScale", { Scale = 1 }, toastHolder)

	--------------------------------------------------------------------------
	-- Close confirmation overlay
	--------------------------------------------------------------------------
	local overlay = Create("TextButton", {
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		Text = "",
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		ZIndex = 50,
	}, main)
	Corner(overlay, 14)
	local dialog = Create("Frame", {
		Active = true,
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Theme.Card,
		BorderSizePixel = 0,
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(310, 136),
	}, overlay)
	Corner(dialog, 12)
	Stroke(dialog, Theme.Stroke, 1)
	local dialogTitle = TextLabel(dialog, {
		Font = Fonts.Bold,
		TextSize = 15,
		Position = UDim2.fromOffset(18, 16),
		Size = UDim2.new(1, -36, 0, 20),
	})
	RegisterText(win, dialogTitle, "Close " .. titleText .. "?")
	local dialogText = TextLabel(dialog, {
		Font = Fonts.Regular,
		TextSize = 12,
		TextColor3 = Theme.SubText,
		Position = UDim2.fromOffset(18, 40),
		Size = UDim2.new(1, -36, 0, 30),
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
	})
	RegisterText(win, dialogText, "Every running feature will stop.")
	local function DialogButton(text, order, color, textColor)
		local button = Create("TextButton", {
			AutoButtonColor = false,
			AnchorPoint = Vector2.new(order == 1 and 0 or 1, 1),
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			Font = Fonts.Bold,
			TextSize = 12,
			TextColor3 = textColor,
			Position = order == 1 and UDim2.new(0, 18, 1, -16) or UDim2.new(1, -18, 1, -16),
			Size = UDim2.new(0.5, -24, 0, 34),
		}, dialog)
		Corner(button, 9)
		RegisterText(win, button, text)
		return button
	end
	local cancelButton = DialogButton("Cancel", 1, Theme.Element, Theme.Text)
	local confirmButton = DialogButton("Close", 2, Theme.Danger, Color3.new(1, 1, 1))

	--------------------------------------------------------------------------
	-- Pages, tabs and sub-tabs
	--------------------------------------------------------------------------
	local function NewPage()
		local page = { Sections = {}, Dirty = false, Queued = false }
		local scroll = Create("ScrollingFrame", {
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1),
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = AUTO_Y,
			ScrollBarThickness = 3,
			ScrollBarImageColor3 = Theme.Accent,
			ScrollBarImageTransparency = 0.25,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
			Visible = false,
		})
		Padding(scroll, 8, 10, 14, 10)
		local columns = Create("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = AUTO_Y,
		}, scroll)
		ListLayout(columns, 12, Enum.FillDirection.Horizontal)
		local left = Create("Frame", {
			Name = "Left",
			BackgroundTransparency = 1,
			Size = UDim2.new(0.5, -6, 0, 0),
			AutomaticSize = AUTO_Y,
			LayoutOrder = 1,
		}, columns)
		ListLayout(left, 12)
		local right = Create("Frame", {
			Name = "Right",
			BackgroundTransparency = 1,
			Size = UDim2.new(0.5, -6, 0, 0),
			AutomaticSize = AUTO_Y,
			LayoutOrder = 2,
		}, columns)
		ListLayout(right, 12)
		page.Scroll, page.Left, page.Right = scroll, left, right
		scroll.Parent = pageHolder
		table.insert(S.Pages, page)
		return page
	end

	local function EntryDisplayName(tab, entry)
		if not entry then
			return tab.Name
		end
		if entry.IsRoot then
			return tab.HasSubs and "General" or tab.Name
		end
		return entry.Name
	end

	local function UpdatePanelHeader()
		local tab = S.CurrentTab
		if not tab then
			panelTitle.Text = ""
			panelSub.Text = ""
			return
		end
		panelTitle.Text = Translate(win, EntryDisplayName(tab, tab.Current), "upper")
		local sections, features, visibleCards = 0, 0, 0
		local page = S.CurrentPage
		if page then
			for _, section in ipairs(page.Sections) do
				if section.Count > 0 then
					sections += 1
					features += section.Count
				end
				if section.Card.Visible then
					visibleCards += 1
				end
			end
		end
		emptyState.Visible = visibleCards == 0
		emptyText.Text = Translate(win, searchBox.Text ~= "" and "No matching features" or "Nothing here yet")
		panelSub.Text = Utf8Upper(string.format(
			"%d %s  •  %d %s",
			sections,
			Translate(win, "sections"),
			features,
			Translate(win, "features")
		))
	end
	S.OnRebalance = function(page)
		if page == S.CurrentPage then
			UpdatePanelHeader()
		end
	end

	local function UpdateHeader()
		local tab = S.CurrentTab
		if not tab then
			headerTitle.Text = ""
			headerDesc.Text = ""
			return
		end
		headerTitle.Text = Translate(win, tab.Name, "title")
		headerDesc.Text = Translate(win, tab.Desc or "")
		UpdatePanelHeader()
	end

	-- live search inside the current page (event driven, no loops)
	local function ApplyFilter(page, query)
		if not page then
			return
		end
		query = Utf8Lower(query or "")
		for _, section in ipairs(page.Sections) do
			if section.Count > 0 then
				local titleHit = query ~= "" and string.find(Utf8Lower(section.TitleLabel.Text), query, 1, true) ~= nil
				local anyVisible = false
				for _, entry in ipairs(section.Rows) do
					local visible = query == ""
						or titleHit
						or (entry.Title ~= nil and string.find(Utf8Lower(entry.Title.Text), query, 1, true) ~= nil)
						or (entry.Source ~= nil and entry.Source ~= "" and string.find(Utf8Lower(entry.Source), query, 1, true) ~= nil)
					entry.Row.Visible = visible
					anyVisible = anyVisible or visible
				end
				section.Card.Visible = anyVisible
			end
		end
		Rebalance(S, page)
	end
	Connect(searchBox:GetPropertyChangedSignal("Text"), function()
		ApplyFilter(S.CurrentPage, searchBox.Text)
	end)
	Connect(searchBox.Focused, function()
		Tween(searchStroke, { Color = Theme.Accent }, 0.15, nil, nil, "color")
	end)
	Connect(searchBox.FocusLost, function()
		Tween(searchStroke, { Color = Theme.Divider }, 0.15, nil, nil, "color")
	end)

	local function PaintTab(tab, selected)
		-- the background now comes from the sliding indicator; only colours change here
		Tween(tab.Button, { BackgroundTransparency = 1 }, 0.15, nil, nil, "bg")
		Tween(tab.Label, { TextColor3 = selected and Theme.Text or Theme.SubText }, 0.2, nil, nil, "text")
		Tween(tab.Dot, { BackgroundTransparency = selected and 0 or 1 }, 0.2, nil, nil, "dot")
		tab.PaintIcon(selected and Theme.AccentLight or Theme.SubText)
	end

	S.UpdateTabBadge = function(tab)
		if not tab.CountBadge then
			return
		end
		local count = tab.ActiveCount or 0
		tab.CountBadge.Visible = count > 0
		tab.CountLabel.Text = tostring(count)
		tab.Dot.Visible = count <= 0
	end

	local function PaintEntry(entry, selected)
		if not entry.Button then
			return
		end
		Tween(entry.Button, {
			BackgroundColor3 = selected and Theme.AccentSoft or Theme.Element,
			BackgroundTransparency = selected and 0 or 0.25,
		}, 0.18, nil, nil, "bg")
		Tween(entry.Stroke, {
			Color = selected and Theme.Accent or Theme.Divider,
			Transparency = selected and 0.15 or 0,
		}, 0.18, nil, nil, "stroke")
		Tween(entry.Label, { TextColor3 = selected and Theme.AccentLight or Theme.SubText }, 0.18, nil, nil, "text")
	end

	local function ShowPage(page)
		local previous = S.CurrentPage
		if previous == page then
			UpdatePanelHeader()
			return
		end
		if searchBox.Text ~= "" then
			searchBox.Text = "" -- restores the previous page before switching
		end
		if previous then
			previous.Scroll.Visible = false
		end
		S.CurrentPage = page
		if page then
			if page.Dirty then
				Rebalance(S, page)
			end
			page.Scroll.Visible = true
			page.Scroll.Position = UDim2.fromOffset(0, 10)
			Tween(page.Scroll, { Position = UDim2.fromOffset(0, 0) }, 0.22, nil, nil, "slide")
		end
		UpdatePanelHeader()
	end

	local function LayoutContent(tab)
		local hasBar = tab ~= nil and tab.HasSubs
		for _, other in ipairs(win.Tabs) do
			other.SubBar.Visible = other == tab and hasBar
		end
		subBarHolder.Visible = hasBar
		local top = hasBar and 122 or 76
		panel.Position = UDim2.fromOffset(20, top)
		panel.Size = UDim2.new(1, -40, 1, -(top + 16))
	end

	-- Equal-width segmented sub-tabs (like the reference) up to 5, scrolling beyond that
	local function LayoutSubBar(tab)
		local buttons = {}
		for _, entry in ipairs(tab.Entries) do
			if entry.Button then
				buttons[#buttons + 1] = entry
			end
		end
		local count = #buttons
		local equal = count > 0 and count <= 5
		tab.SubBar.AutomaticCanvasSize = equal and AUTO_NONE or AUTO_X
		tab.SubBar.CanvasSize = UDim2.new()
		for _, entry in ipairs(buttons) do
			if equal then
				entry.Button.AutomaticSize = AUTO_NONE
				entry.Button.Size = UDim2.new(1 / count, -math.ceil(8 * (count - 1) / count), 1, -2)
				entry.Label.AutomaticSize = AUTO_NONE
				entry.Label.Size = UDim2.fromScale(1, 1)
			else
				entry.Label.Size = UDim2.new(0, 0, 1, 0)
				entry.Label.AutomaticSize = AUTO_X
				entry.Button.Size = UDim2.new(0, 0, 1, -2)
				entry.Button.AutomaticSize = AUTO_X
			end
		end
	end

	local function SelectEntry(tab, entry)
		if tab.Current and tab.Current ~= entry then
			PaintEntry(tab.Current, false)
		end
		tab.Current = entry
		PaintEntry(entry, true)
		if S.CurrentTab == tab then
			ShowPage(entry.Page)
		end
	end

	local function SelectTab(tab)
		if S.OpenDropdown then
			S.OpenDropdown()
		end
		local previous = S.CurrentTab
		if previous == tab then
			return
		end
		if previous then
			PaintTab(previous, false)
		end
		S.CurrentTab = tab
		PaintTab(tab, true)
		MoveIndicator(tab, previous == nil)
		LayoutContent(tab)
		local entry = tab.Current
		if not entry then
			for _, candidate in ipairs(tab.Entries) do
				if #candidate.Page.Sections > 0 then
					entry = candidate
					break
				end
			end
			entry = entry or tab.Entries[1]
		end
		if entry then
			SelectEntry(tab, entry)
		else
			ShowPage(nil)
		end
		UpdateHeader()
	end

	local function CreateEntryButton(tab, entry)
		local button = Create("TextButton", {
			AutoButtonColor = false,
			BackgroundColor3 = Theme.Element,
			BackgroundTransparency = 0.25,
			BorderSizePixel = 0,
			Text = "",
			Size = UDim2.new(0, 0, 1, -2),
			AutomaticSize = AUTO_X,
			LayoutOrder = entry.Order,
		})
		Corner(button, 10)
		local stroke = Stroke(button, Theme.Divider, 1)
		Padding(button, 0, 14, 0, 14)
		local label = TextLabel(button, {
			Font = Fonts.Bold,
			TextSize = 11,
			TextColor3 = Theme.SubText,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Size = UDim2.new(0, 0, 1, 0),
			AutomaticSize = AUTO_X,
		})
		RegisterText(win, label, entry.IsRoot and "General" or entry.Name, "upper")
		entry.Button, entry.Stroke, entry.Label = button, stroke, label
		Connect(button.Activated, function()
			SelectEntry(tab, entry)
		end)
		Connect(button.MouseEnter, function()
			if tab.Current ~= entry then
				Tween(button, { BackgroundTransparency = 0 }, 0.15, nil, nil, "bg")
			end
		end)
		Connect(button.MouseLeave, function()
			if tab.Current ~= entry then
				Tween(button, { BackgroundTransparency = 0.25 }, 0.15, nil, nil, "bg")
			end
		end)
		button.Parent = tab.SubBar
		PaintEntry(entry, tab.Current == entry)
		LayoutSubBar(tab)
	end

	local function EnsureRoot(tab)
		if tab.Root then
			return tab.Root
		end
		local entry = { Name = "General", Page = NewPage(), Order = 0, IsRoot = true, Tab = tab }
		tab.Root = entry
		table.insert(tab.Entries, 1, entry)
		if tab.HasSubs then
			CreateEntryButton(tab, entry)
		end
		if S.CurrentTab == tab and not tab.Current then
			SelectEntry(tab, entry)
		end
		return entry
	end

	win.AddTab = Bind(win, function(o)
		if type(o) ~= "table" then
			o = { Name = tostring(o or "Tab") }
		end
		local tab = {
			Name = tostring(o.Name or o.Title or "Tab"),
			Desc = o.Desc or o.Description or "",
			Icon = o.Icon or "settings",
			Window = win,
			Entries = {},
			Subs = {},
			HasSubs = false,
			SubCount = 0,
		}
		tab.Title = tab.Name

		local button = Create("TextButton", {
			Name = "Tab",
			AutoButtonColor = false,
			BackgroundColor3 = Theme.AccentSoft,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Text = "",
			Size = UDim2.new(1, 0, 0, 40),
			LayoutOrder = #win.Tabs + 1,
		})
		Corner(button, 10)
		local stroke = Stroke(button, Theme.Accent, 1, 1)
		local icon, paintIcon = DrawIcon(button, tab.Icon, 17, Theme.SubText)
		icon.AnchorPoint = Vector2.new(0, 0.5)
		icon.Position = UDim2.new(0, 14, 0.5, 0)
		local label = TextLabel(button, {
			Font = Fonts.Bold,
			TextSize = 13,
			TextColor3 = Theme.SubText,
			Position = UDim2.fromOffset(44, 0),
			Size = UDim2.new(1, -66, 1, 0),
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		RegisterText(win, label, tab.Name, "title")
		local dot = Create("Frame", {
			AnchorPoint = Vector2.new(1, 0.5),
			BackgroundColor3 = Theme.Accent,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Position = UDim2.new(1, -14, 0.5, 0),
			Size = UDim2.fromOffset(6, 6),
		}, button)
		Corner(dot, 0.5, true)
		-- active-toggle counter badge (replaces the dot when > 0)
		local countBadge = Create("Frame", {
			AnchorPoint = Vector2.new(1, 0.5),
			BackgroundColor3 = Theme.AccentSoft,
			BorderSizePixel = 0,
			Position = UDim2.new(1, -10, 0.5, 0),
			Size = UDim2.fromOffset(0, 18),
			AutomaticSize = AUTO_X,
			Visible = false,
		}, button)
		Corner(countBadge, 0.5, true)
		Stroke(countBadge, Theme.Accent, 1, 0.45)
		Padding(countBadge, 0, 6, 0, 6)
		local countLabel = TextLabel(countBadge, {
			Font = Fonts.Bold,
			TextSize = 10,
			TextColor3 = Theme.AccentLight,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.fromOffset(0, 18),
			AutomaticSize = AUTO_X,
		})
		tab.CountBadge, tab.CountLabel = countBadge, countLabel
		button.Parent = tabButtons
		tab.Button, tab.Stroke, tab.Label, tab.Dot, tab.PaintIcon = button, stroke, label, dot, paintIcon

		tab.SubBar = Create("ScrollingFrame", {
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1),
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = AUTO_X,
			ScrollBarThickness = 0,
			ScrollingDirection = Enum.ScrollingDirection.X,
			Visible = false,
		}, subBarHolder)
		ListLayout(tab.SubBar, 8, Enum.FillDirection.Horizontal, nil, Enum.VerticalAlignment.Center)
		Padding(tab.SubBar, 0, 1, 0, 1)

		Connect(button.Activated, function()
			SelectTab(tab)
		end)
		Connect(button.MouseEnter, function()
			Tween(icon, { Position = UDim2.new(0, 16, 0.5, 0) }, 0.15, nil, nil, "nudge")
			if S.CurrentTab ~= tab then
				Tween(button, { BackgroundColor3 = Theme.Element, BackgroundTransparency = 0.4 }, 0.15, nil, nil, "bg")
			end
		end)
		Connect(button.MouseLeave, function()
			Tween(icon, { Position = UDim2.new(0, 14, 0.5, 0) }, 0.15, nil, nil, "nudge")
			if S.CurrentTab ~= tab then
				Tween(button, { BackgroundTransparency = 1 }, 0.15, nil, nil, "bg")
			end
		end)

		table.insert(win.Tabs, tab)

		tab.AddSubTab = Bind(tab, function(subOptions)
			local subName = type(subOptions) == "table" and (subOptions.Name or subOptions.Title) or subOptions
			subName = tostring(subName or "Sub")
			tab.SubCount += 1
			local entry = { Name = subName, Page = NewPage(), Order = tab.SubCount, Tab = tab }
			local sub = { Name = subName, Title = subName, Parent = tab, Tab = tab, Window = win, Entry = entry }
			entry.Object = sub
			table.insert(tab.Entries, entry)
			table.insert(tab.Subs, sub)
			if not tab.HasSubs then
				tab.HasSubs = true
				if tab.Root then
					CreateEntryButton(tab, tab.Root)
				end
				if S.CurrentTab == tab then
					LayoutContent(tab)
				end
			end
			CreateEntryButton(tab, entry)
			if S.CurrentTab == tab and not tab.Current then
				SelectEntry(tab, entry)
			end
			sub.AddSection = Bind(sub, function(sectionOptions)
				return CreateSection(win, S, entry.Page, sub, tab, sectionOptions)
			end)
			sub.AddSubTab = Bind(sub, function(childName)
				return tab.AddSubTab(subName .. " / " .. tostring(childName))
			end)
			sub.Select = Bind(sub, function()
				SelectTab(tab)
				SelectEntry(tab, entry)
			end)
			return sub
		end)

		tab.AddSection = Bind(tab, function(sectionOptions)
			local root = EnsureRoot(tab)
			return CreateSection(win, S, root.Page, tab, tab, sectionOptions)
		end)
		tab.Select = Bind(tab, function()
			SelectTab(tab)
		end)

		if not S.CurrentTab then
			SelectTab(tab)
		end
		return tab
	end)

	win.SelectTab = Bind(win, function(target)
		for _, tab in ipairs(win.Tabs) do
			if tab == target or tab.Name == target then
				SelectTab(tab)
				return tab
			end
		end
		return nil
	end)

	--------------------------------------------------------------------------
	-- Device scaling (UIScale) & columns
	--------------------------------------------------------------------------
	local function Viewport()
		local camera = workspace.CurrentCamera
		return camera and camera.ViewportSize or Vector2.new(1280, 720)
	end

	local function ApplyDevice()
		local mobile = win.Device == "Mobile"
		local base = S.BaseSize
		local viewport = Viewport()
		local userMult = math.clamp(tonumber(S.UserScale) or 1, 0.5, 1.3)
		local fit
		if mobile then
			fit = math.clamp(math.min(viewport.X * 0.62 / base.X, viewport.Y * 0.66 / base.Y), 0.30, 0.56)
		else
			fit = math.clamp(math.min(viewport.X * 0.94 / base.X, viewport.Y * 0.90 / base.Y), 0.45, 1)
		end
		S.Scale = math.clamp(fit * userMult, 0.25, 1.3)
		S.CurrentBase = base
		if not S.Maximized then
			main.Size = UDim2.fromOffset(base.X, base.Y)
		end
		if win.Visible then
			Tween(uiScale, { Scale = S.Scale }, 0.2, nil, nil, "scale")
		else
			uiScale.Scale = S.Scale
		end
		local auxMult = math.clamp(userMult, 0.65, 1.25)
		floatingScale.Scale = (mobile and 0.70 or 1) * auxMult
		toastScale.Scale = (mobile and 0.72 or 1) * auxMult
		keyChip.Visible = true
		searchFrame.Size = UDim2.fromOffset(220, 32)
		local single = base.X < 640
		if single ~= S.SingleColumn then
			S.SingleColumn = single
			for _, page in ipairs(S.Pages) do
				page.Dirty = true
			end
		end
		if S.CurrentPage and S.CurrentPage.Dirty then
			Rebalance(S, S.CurrentPage)
		end
	end

	win.SetUserScale = Bind(win, function(percent)
		S.UserScale = math.clamp((tonumber(percent) or 100) / 100, 0.5, 1.3)
		ApplyDevice()
	end)

	local function SaveDevice()
		pcall(function()
			EnsureFolder()
			writefile(devicePath, HttpService:JSONEncode({ Lite = win.Lite }))
		end)
	end

	win.SetDevice = Bind(win, function(device)
		local key = string.lower(tostring(device or ""))
		if key == "weak" or key == "lite" or key == "low" then
			win.Lite = true
			Runtime.Lite = true
			SaveDevice()
			return
		elseif key == "strong" or key == "normal" or key == "high" then
			win.Lite = false
			Runtime.Lite = false
			SaveDevice()
			return
		elseif key == "mobile" or key == "phone" or key == "tablet" then
			win.Device = "Mobile"
		else
			win.Device = "PC"
		end
		ApplyDevice()
	end)

	-- runtime-only lite switch (no file write), e.g. an "Animations" toggle
	win.SetLite = Bind(win, function(enabled)
		win.Lite = enabled == true
		Runtime.Lite = win.Lite
	end)

	win.Floating = floating
	win.SetOrbVisible = Bind(win, function(visible)
		floating.Visible = visible ~= false
	end)
	win.IsVisible = Bind(win, function()
		return win.Visible
	end)
	--------------------------------------------------------------------------
	local function SetVisible(state)
		state = state ~= false
		win.Visible = state
		if state then
			main.Visible = true
			uiScale.Scale = S.Scale * 0.94
			Tween(uiScale, { Scale = S.Scale }, 0.22, nil, nil, "scale")
		else
			if S.OpenDropdown then
				S.OpenDropdown()
			end
			local tween = Tween(uiScale, { Scale = S.Scale * 0.94 }, 0.15, Enum.EasingStyle.Quint, Enum.EasingDirection.In, "scale")
			if tween then
				tween.Completed:Once(function(playback)
					if playback == Enum.PlaybackState.Completed and not win.Visible then
						main.Visible = false
					end
				end)
			else
				main.Visible = false
			end
		end
		Tween(floatingStroke, { Transparency = state and 0.4 or 0 }, 0.2, nil, nil, "stroke")
		if type(opts.OnVisibleChanged) == "function" then
			SafeCall(opts.OnVisibleChanged, state)
		end
	end
	win.SetVisible = Bind(win, SetVisible)
	win.Toggle = Bind(win, function()
		SetVisible(not win.Visible)
	end)

	local function SetMaximized(state)
		S.Maximized = state
		local base = S.CurrentBase or S.BaseSize
		local target
		if state then
			local viewport = Viewport()
			target = UDim2.fromOffset(
				math.floor(math.min(viewport.X * 0.96 / S.Scale, 1200)),
				math.floor(math.min(viewport.Y * 0.92 / S.Scale, 740))
			)
		else
			target = UDim2.fromOffset(base.X, base.Y)
		end
		Tween(main, { Size = target, Position = UDim2.fromScale(0.5, 0.5) }, 0.22, nil, nil, "size")
		maximizeControl.Draw(state and "restore" or "square")
	end

	Connect(minimizeControl.Button.Activated, function()
		SetVisible(false)
	end)
	Connect(maximizeControl.Button.Activated, function()
		SetMaximized(not S.Maximized)
	end)
	Connect(closeControl.Button.Activated, function()
		if S.OpenDropdown then
			S.OpenDropdown()
		end
		overlay.Visible = true
		dialog.Position = UDim2.new(0.5, 0, 0.5, 12)
		Tween(dialog, { Position = UDim2.fromScale(0.5, 0.5) }, 0.2, nil, nil, "pop")
	end)
	Connect(cancelButton.Activated, function()
		overlay.Visible = false
	end)
	Connect(overlay.Activated, function()
		overlay.Visible = false
	end)
	Connect(confirmButton.Activated, function()
		win.Destroy()
	end)

	--------------------------------------------------------------------------
	-- Input dispatch (one set of global connections for every drag)
	--------------------------------------------------------------------------
	local function StartWindowDrag(input)
		if not IsPointerDown(input) then
			return
		end
		local position = input.Position
		local cPos, cSize = controls.AbsolutePosition, controls.AbsoluteSize
		if position.X >= cPos.X and position.X <= cPos.X + cSize.X and position.Y >= cPos.Y and position.Y <= cPos.Y + cSize.Y then
			return
		end
		local start, origin = input.Position, main.Position
		S.BeginDrag(input, function(moved)
			local delta = moved.Position - start
			main.Position = UDim2.new(origin.X.Scale, origin.X.Offset + delta.X, origin.Y.Scale, origin.Y.Offset + delta.Y)
		end)
	end
	Connect(header.InputBegan, StartWindowDrag)
	Connect(brand.InputBegan, StartWindowDrag)

	Connect(floating.InputBegan, function(input)
		if not IsPointerDown(input) then
			return
		end
		local start, origin, dragged = input.Position, floating.Position, false
		S.BeginDrag(input, function(moved)
			local delta = moved.Position - start
			if not dragged and delta.Magnitude < 6 then
				return
			end
			dragged = true
			floating.Position = UDim2.new(origin.X.Scale, origin.X.Offset + delta.X, origin.Y.Scale, origin.Y.Offset + delta.Y)
		end, function()
			if not dragged then
				SetVisible(not win.Visible)
			end
		end)
	end)
	Connect(floating.MouseEnter, function()
		Tween(floatingStroke, { Transparency = 0 }, 0.15, nil, nil, "stroke")
	end)
	Connect(floating.MouseLeave, function()
		Tween(floatingStroke, { Transparency = win.Visible and 0.4 or 0 }, 0.15, nil, nil, "stroke")
	end)

	Connect(UserInputService.InputChanged, function(input)
		local drag = S.Drag
		if not drag then
			return
		end
		if drag.Touch then
			if input ~= drag.Input then
				return
			end
		elseif input.UserInputType ~= Enum.UserInputType.MouseMovement then
			return
		end
		drag.Move(input)
	end)

	Connect(UserInputService.InputEnded, function(input)
		local drag = S.Drag
		if not drag then
			return
		end
		if drag.Touch then
			if input ~= drag.Input then
				return
			end
		elseif input.UserInputType ~= Enum.UserInputType.MouseButton1 then
			return
		end
		S.Drag = nil
		if drag.End then
			drag.End(input)
		end
	end)

	Connect(UserInputService.InputBegan, function(input, processed)
		local listening = S.ListeningKeybind
		if listening and input.UserInputType == Enum.UserInputType.Keyboard then
			S.ListeningKeybind = nil
			local key = input.KeyCode
			if key == Enum.KeyCode.Escape or key == Enum.KeyCode.Backspace then
				listening.Set("None")
			else
				listening.Set(key)
			end
			return
		end
		if processed or input.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end
		if input.KeyCode == S.ToggleKey then
			SetVisible(not win.Visible)
		end
		local keyName = input.KeyCode.Name
		for _, keybind in ipairs(S.Keybinds) do
			if keybind.Value == keyName then
				SafeCall(keybind._callback, keyName)
			end
		end
	end)

	pcall(function()
		local camera = workspace.CurrentCamera
		if camera then
			Connect(camera:GetPropertyChangedSignal("ViewportSize"), ApplyDevice)
		end
	end)

	--------------------------------------------------------------------------
	-- Notifications (toast, bottom-right)
	--------------------------------------------------------------------------
	win.Notify = Bind(win, function(a, b, c)
		if win.Destroyed then
			return nil
		end
		local o = type(a) == "table" and a or { Title = a, Content = b, Duration = c }
		local toastTitle = tostring(o.Title or titleText)
		local toastText = tostring(o.Content or o.Text or o.Description or "")
		local duration = tonumber(o.Duration or o.Time) or 5

		local live = S.Toasts
		while #live >= 4 do
			local oldest = table.remove(live, 1)
			if oldest then
				oldest:Destroy()
			end
		end

		local textHeight = 0
		if toastText ~= "" then
			local ok, size = pcall(function()
				return TextService:GetTextSize(toastText, 12, Fonts.Regular, Vector2.new(244, 1000))
			end)
			textHeight = ok and size.Y or 14
		end
		local height = math.max(56, 40 + textHeight + 12)

		S.ToastOrder += 1
		local slot = Create("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, height),
			LayoutOrder = S.ToastOrder,
		}, toastHolder)
		local card = Create("TextButton", {
			AutoButtonColor = false,
			BackgroundColor3 = Theme.Card,
			BackgroundTransparency = 0.02,
			BorderSizePixel = 0,
			Text = "",
			Position = UDim2.new(1, 30, 0, 0),
			Size = UDim2.fromScale(1, 1),
		}, slot)
		Corner(card, 12)
		Stroke(card, Theme.Stroke, 1)
		local kind = string.lower(tostring(o.Type or o.Kind or ""))
		local tone, toneIcon = Theme.AccentLight, "bell"
		if kind == "success" then
			tone, toneIcon = Color3.fromRGB(110, 231, 160), "check"
		elseif kind == "error" or kind == "danger" then
			tone, toneIcon = Color3.fromRGB(252, 129, 129), "x"
		elseif kind == "warning" then
			tone, toneIcon = Color3.fromRGB(252, 211, 77), "zap"
		end
		local chip = Create("Frame", {
			BackgroundColor3 = Theme.AccentSoft,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(12, 12),
			Size = UDim2.fromOffset(26, 26),
		}, card)
		Corner(chip, 8)
		local icon = DrawIcon(chip, o.Icon or toneIcon, 14, tone)
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.5)
		-- remaining-time bar: a single linear tween per toast (hidden in Lite mode)
		local progress = Create("Frame", {
			AnchorPoint = Vector2.new(0, 1),
			BackgroundColor3 = tone,
			BackgroundTransparency = 0.3,
			BorderSizePixel = 0,
			Position = UDim2.new(0, 12, 1, -5),
			Size = UDim2.new(1, -24, 0, 2),
			Visible = not Runtime.Lite,
		}, card)
		Corner(progress, 1)
		if not Runtime.Lite then
			Tween(progress, { Size = UDim2.new(0, 0, 0, 2) }, duration, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, "progress")
		end
		TextLabel(card, {
			Text = toastTitle,
			Font = Fonts.Bold,
			TextSize = 13,
			Position = UDim2.fromOffset(48, 11),
			Size = UDim2.new(1, -60, 0, 16),
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		TextLabel(card, {
			Text = toastText,
			Font = Fonts.Regular,
			TextSize = 12,
			TextColor3 = Theme.SubText,
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
			Position = UDim2.fromOffset(48, 30),
			Size = UDim2.new(1, -60, 1, -36),
		})
		table.insert(live, slot)
		Tween(card, { Position = UDim2.new(0, 0, 0, 0) }, 0.25, nil, nil, "slide")

		local closed = false
		local function close()
			if closed then
				return
			end
			closed = true
			local index = table.find(live, slot)
			if index then
				table.remove(live, index)
			end
			if slot.Parent then
				Tween(card, { Position = UDim2.new(1, 30, 0, 0) }, 0.2, Enum.EasingStyle.Quint, Enum.EasingDirection.In, "slide")
				task.delay(0.22, function()
					slot:Destroy()
				end)
			end
		end
		card.Activated:Connect(close) -- instance-bound, released with the toast
		task.delay(duration, close)
		return { Close = close, Frame = slot }
	end)

	--------------------------------------------------------------------------
	-- Language
	--------------------------------------------------------------------------
	win.SetLanguage = Bind(win, function(language)
		win.Language = tostring(language or "English")
		for _, entry in ipairs(win._texts) do
			if entry.Label.Parent then
				entry.Label.Text = Translate(win, entry.Source, entry.Mode)
			end
		end
		for _, refresh in ipairs(win._refreshers) do
			pcall(refresh)
		end
		UpdateHeader()
	end)
	win.Translate = Bind(win, function(text, mode)
		return Translate(win, text, mode)
	end)

	--------------------------------------------------------------------------
	-- Config save / load
	--------------------------------------------------------------------------
	local function ConfigPath(name)
		return folder .. "/" .. tostring(name or "Main") .. ".json"
	end

	win.Save = Bind(win, function(name)
		local data = {}
		for flag, ctrl in pairs(win.Flags) do
			if type(ctrl) == "table" and not rawget(ctrl, "NoSave") then
				local value = rawget(ctrl, "Value")
				if value ~= nil then
					data[tostring(flag)] = Serialize(value)
				end
			end
		end
		local ok = pcall(function()
			EnsureFolder()
			writefile(ConfigPath(name), HttpService:JSONEncode(data))
		end)
		return ok
	end)

	win.Load = Bind(win, function(name)
		local path = ConfigPath(name)
		local ok, data = pcall(function()
			if isfile and not isfile(path) then
				return nil
			end
			return HttpService:JSONDecode(readfile(path))
		end)
		if not ok or type(data) ~= "table" then
			return false
		end
		for flag, raw in pairs(data) do
			local ctrl = win.Flags[flag]
			if type(ctrl) == "table" and not rawget(ctrl, "NoSave") and ctrl.Set then
				pcall(ctrl.Set, Deserialize(raw))
			end
		end
		return true
	end)

	win.GetFlag = Bind(win, function(flag)
		local ctrl = win.Flags[flag]
		return ctrl and ctrl.Value
	end)

	--------------------------------------------------------------------------
	-- Destroy (releases every tracked connection)
	--------------------------------------------------------------------------
	win.Destroy = Bind(win, function(skipCallback)
		if win.Destroyed then
			return
		end
		win.Destroyed = true
		S.Drag = nil
		S.ListeningKeybind = nil
		for _, item in ipairs(win.Connections) do
			pcall(function()
				local kind = typeof(item)
				if kind == "RBXScriptConnection" then
					item:Disconnect()
				elseif kind == "Instance" then
					item:Destroy()
				elseif kind == "function" then
					item()
				elseif kind == "table" then
					if item.Disconnect then
						item:Disconnect()
					elseif item.Destroy then
						item:Destroy()
					end
				end
			end)
		end
		table.clear(win.Connections)
		pcall(function()
			gui:Destroy()
		end)
		if skipCallback ~= true and type(opts.OnDestroy) == "function" then
			pcall(opts.OnDestroy)
		end
	end)

	--------------------------------------------------------------------------
	-- Boot
	--------------------------------------------------------------------------
	ApplyDevice()
	uiScale.Scale = S.Scale * 0.94
	Tween(uiScale, { Scale = S.Scale }, 0.25, nil, nil, "scale")

	return win
end


SylPhinUI.Create = SylPhinUI.CreateWindow
SylPhinUI.Window = SylPhinUI.CreateWindow

return SylPhinUI

end)()

local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer
local MOBILE = genv.SylPhinIsMobile == true

local CREDIT_NAME = "SylPhin"
local CREDIT_DISCORD = "https://discord.com/invite/MDvKCqDmRm"

----------------------------------------------------------------------
-- BRIDGE
----------------------------------------------------------------------
local demo = {}
local bridge = genv.SylPhinBridge
local api = {
    Get = (bridge and bridge.Get) or function(flag) return demo[flag] end,
    Set = (bridge and bridge.Set) or function(flag, value) demo[flag] = value end,
    Action = bridge and bridge.Action,
}

local building = true
local function Get(flag)
    local ok, value = pcall(api.Get, flag)
    if ok then return value end
    return nil
end
local function Set(flag, value)
    if building then return end
    local ok, err = pcall(api.Set, flag, value)
    if not ok then warn("[SylPhin UI] Set " .. tostring(flag) .. ": " .. tostring(err)) end
end
local function Action(name)
    if api.Action then
        local ok, err = pcall(api.Action, name)
        if not ok then warn("[SylPhin UI] Action " .. tostring(name) .. ": " .. tostring(err)) end
    else
        Set(name, true)
    end
end

-- Sliders write to the backend (and disk) only once the value settles.
local debounceTokens = {}
local function SetDebounced(flag, value)
    if building then return end
    local token = {}
    debounceTokens[flag] = token
    task.delay(0.3, function()
        if debounceTokens[flag] == token then
            debounceTokens[flag] = nil
            Set(flag, value)
        end
    end)
end

local UI = { Elements = {} }
local S = {
    State = "Idle", Status = "Auto Bounty off",
    Earned = 0, TotalEarned = 0, KillCount = 0, RecentKills = {},
}

----------------------------------------------------------------------
-- FORMAT HELPERS
----------------------------------------------------------------------
local function fmtNum(n)
    n = math.floor(tonumber(n) or 0)
    local digits = tostring(math.abs(n))
    local grouped = digits:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
    return (n < 0 and "-" or "") .. grouped
end
local function fmtCompact(n)
    n = tonumber(n) or 0
    local a, text = math.abs(n), nil
    if a >= 1e9 then text = string.format("%.2fB", a / 1e9)
    elseif a >= 1e6 then text = string.format("%.2fM", a / 1e6)
    elseif a >= 1e3 then text = string.format("%.1fK", a / 1e3)
    else text = tostring(math.floor(a)) end
    return (n < 0 and "-" or "") .. text
end
local function fmtTime(seconds)
    seconds = math.max(0, math.floor(tonumber(seconds) or 0))
    return string.format("%d:%02d:%02d", seconds // 3600, (seconds % 3600) // 60, seconds % 60)
end
local function toHex(color)
    return string.format("#%02X%02X%02X", math.floor(color.R * 255 + 0.5), math.floor(color.G * 255 + 0.5), math.floor(color.B * 255 + 0.5))
end
local function escapeRich(text)
    return (tostring(text):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end
-- only touch the instance when the value really changed (telemetry runs every 0.15s)
local function setProp(object, property, value)
    if object and object[property] ~= value then
        object[property] = value
    end
end

----------------------------------------------------------------------
-- LOCALIZATION (ENGLISH <-> TIẾNG VIỆT)
----------------------------------------------------------------------
local function normalizeLang(value)
    local clean = string.lower((tostring(value or ""):gsub("^%s+", ""):gsub("%s+$", "")))
    if clean == "tiếng việt" or clean == "tieng viet" or clean == "vietnamese" or clean == "vi" or clean == "vn" or clean == "vie" then
        return "Tiếng Việt"
    end
    return "English"
end

local VI_DICTIONARY = {
    -- Tabs & tab descriptions
    ["Bounty"] = "Săn Bounty",
    ["Hunt players, collect bounty and honor"] = "Săn người chơi, thu thập Bounty và Honor",
    ["Skills"] = "Chiêu thức",
    ["Skill rotation and optional combo"] = "Xoay vòng chiêu thức và chuỗi combo tùy chọn",
    ["Server"] = "Máy chủ",
    ["Server hop, performance and ESP"] = "Đổi server, tối ưu FPS và định vị ESP",
    ["System"] = "Hệ thống",
    ["Interface, config, webhook and credits"] = "Giao diện, ngôn ngữ, cấu hình và webhook",

    -- Bounty tab sections & controls
    ["LIVE STATUS"] = "TRẠNG THÁI TRỰC TIẾP",
    ["Live Status"] = "Trạng Thái Trực Tiếp",
    ["State, target and earnings"] = "Trạng thái, mục tiêu và thống kê bounty",
    ["HUNT"] = "THIẾT LẬP SĂN",
    ["Hunt"] = "Thiết Lập Săn",
    ["Main switch and targeting"] = "Công tắc chính và khóa mục tiêu",
    ["Auto Bounty"] = "Tự động săn Bounty",
    ["Hunts players and collects bounty"] = "Tự động tìm và săn người chơi để lấy bounty",
    ["Stop at target Bounty/Honor"] = "Dừng khi đạt mốc Bounty/Honor",
    ["Kicks you once the target is reached"] = "Tự thoát game an toàn khi đạt đủ mốc đã đặt",
    ["Target Bounty/Honor"] = "Mốc Bounty/Honor mục tiêu",
    ["Movement tween speed (max 220)"] = "Tốc độ bay Tween (tối đa 220)",
    ["Team"] = "Chọn phe",
    ["Pirates"] = "Hải Tặc (Pirates)",
    ["Marines"] = "Hải Quân (Marines)",
    ["Hold Weapon"] = "Vũ khí cầm chính",
    ["Melee"] = "Võ (Melee)",
    ["Sword"] = "Kiếm (Sword)",
    ["Blox Fruit"] = "Trái Ác Quỷ (Blox Fruit)",
    ["Fruit"] = "Trái Ác Quỷ (Fruit)",
    ["Gun"] = "Súng (Gun)",
    ["Lock Player Time (s)"] = "Thời gian khóa mục tiêu (giây)",

    ["ATTACKS"] = "ĐÒN ĐÁNH",
    ["Attacks"] = "Đòn Đánh",
    ["Damage helpers"] = "Hỗ trợ gây sát thương",
    ["Fast Attack"] = "Đánh nhanh (Fast Attack)",
    ["Fruit M1"] = "Đánh thường Trái Ác Quỷ (Fruit M1)",
    ["Dragonstorm"] = "Súng Dragonstorm",
    ["Needs the Dragonstorm gun"] = "Yêu cầu sở hữu súng Dragonstorm",
    ["Instant Kill"] = "Kết liễu nhanh (Instant Kill)",

    ["INSTANT TELEPORT & RANGE"] = "DỊCH CHUYỂN & TẦM ĐÁNH",
    ["Instant Teleport & Range"] = "Dịch Chuyển & Tầm Đánh",
    ["Reach far targets"] = "Tiếp cận mục tiêu ở khoảng cách xa",
    ["Instant teleport"] = "Dịch chuyển tức thời (Gravity F)",
    ["Instant TP on far targets"] = "Dịch chuyển ngay tới mục tiêu ở xa",
    ["Auto Portal"] = "Tự động Portal",
    ["Automatically use Portal gateways when they save travel distance"] = "Tự động dùng cổng Portal khi giúp rút ngắn quãng đường truy đuổi",
    ["Inf Range"] = "Tầm đánh vô hạn (Inf Range)",
    ["DragonHeart only on mobile"] = "Trên điện thoại chỉ hỗ trợ DragonHeart",
    ["DragonHeart or Eclaw"] = "Sử dụng DragonHeart hoặc Electric Claw",
    ["Inf Range mode"] = "Chế độ Inf Range",
    ["Both"] = "Cả hai (Both)",
    ["Electric Claw (PC only)"] = "Electric Claw (Chỉ PC)",
    ["Both (PC only)"] = "Cả hai (Chỉ PC)",
    ["Bypass Tween Speed"] = "Vượt giới hạn tốc độ Tween",

    ["ASSIST"] = "HỖ TRỢ CHIẾN ĐẤU",
    ["Assist"] = "Hỗ Trợ Chiến Đấu",
    ["Automatic buffs"] = "Tự động bật kỹ năng bổ trợ",
    ["Auto Enable PvP"] = "Tự động bật PvP",
    ["Auto Buso"] = "Tự bật Haki Vũ Trang (Buso)",
    ["Auto Ken"] = "Tự bật Haki Quan Sát (Ken)",
    ["Auto V3"] = "Tự bật Tộc V3",
    ["Auto V4"] = "Tự bật Tộc V4",
    ["Auto Soru"] = "Tự dùng Soru",

    ["SURVIVAL"] = "SINH TỒN",
    ["Survival"] = "Sinh Tồn",
    ["Escape when in danger"] = "Tự thoát hiểm khi máu thấp",
    ["Auto Flee"] = "Tự động bay trốn",
    ["Flies up when health is low"] = "Bay lên cao khi máu xuống dưới ngưỡng",
    ["Flee HP Threshold (%)"] = "Ngưỡng máu bay trốn (%)",

    ["PLAYERS"] = "NGƯỜI CHƠI TRONG SERVER",
    ["Server roster and target state"] = "Danh sách người chơi và trạng thái mục tiêu",

    -- Skills tab sections & controls
    ["OPTIONAL SKILL COMBO"] = "CHUỖI COMBO TÙY CHỌN",
    ["Optional Skill Combo"] = "Chuỗi Combo Tùy Chọn",
    ["Up to 10 skills, in order"] = "Tối đa 10 chiêu theo đúng thứ tự",
    ["Use this combo"] = "Sử dụng chuỗi combo này",
    ["Off uses the selected-skill rotation"] = "Tắt sẽ tự xoay vòng mọi chiêu đã chọn bên dưới",
    ["Choose a skill to add"] = "Chọn chiêu để thêm",
    ["Add to combo"] = "Thêm vào combo",
    ["The skill must be enabled in its weapon card below"] = "Chiêu phải được tích chọn ở thẻ vũ khí bên dưới",
    ["No skills in the combo yet"] = "Chưa có chiêu nào trong combo",
    ["Clear combo"] = "Xóa toàn bộ combo",
    ["MELEE"] = "VÕ (MELEE)",
    ["SWORD"] = "KIẾM (SWORD)",
    ["FRUIT"] = "TRÁI ÁC QUỶ (FRUIT)",
    ["GUN"] = "SÚNG (GUN)",
    ["Skills used in the rotation"] = "Các chiêu được dùng khi chiến đấu",
    ["Only while V4"] = "Chỉ dùng khi bật Tộc V4",
    ["Z hold (s)"] = "Giữ chiêu Z (giây)",
    ["X hold (s)"] = "Giữ chiêu X (giây)",
    ["C hold (s)"] = "Giữ chiêu C (giây)",
    ["V hold (s)"] = "Giữ chiêu V (giây)",
    ["F hold (s)"] = "Giữ chiêu F (giây)",

    -- Server tab sections & controls
    ["SERVER HOP"] = "ĐỔI MÁY CHỦ (SERVER HOP)",
    ["Server Hop"] = "Đổi Máy Chủ (Server Hop)",
    ["Where to go next"] = "Bộ lọc tìm server tiếp theo",
    ["Region"] = "Khu vực",
    ["Random"] = "Ngẫu nhiên",
    ["Players"] = "Số người chơi",
    ["Min bounty"] = "Bounty tối thiểu",
    ["Max stay (s)"] = "Thời gian ở tối đa (giây)",
    ["Copy Server ID"] = "Sao chép ID Server",
    ["Hop now"] = "Đổi server ngay",
    ["Leaves as soon as combat allows it"] = "Rời server ngay khi hết trạng thái giao tranh",

    ["PERFORMANCE"] = "HIỆU NĂNG",
    ["Performance"] = "Hiệu Năng",
    ["Lighter game, safer movement"] = "Giảm lag và di chuyển an toàn trên biển",
    ["FPS optimization for Mobile, PC & Emulator"] = "Tối ưu FPS cho Mobile, PC và Máy ảo",
    ["Water walk"] = "Đi trên mặt nước",
    ["Protects chase and Soru over water"] = "Chống rơi xuống biển khi truy đuổi và dùng Soru",
    ["FPS boost"] = "Tăng FPS (Giảm đồ họa)",
    ["Simplifies map and effects"] = "Tối giản bản đồ và hiệu ứng kỹ năng",
    ["Disables shadows, post-effects and skill particles"] = "Tắt bóng đổ, hiệu ứng ánh sáng và hạt chiêu thức",
    ["Ultra Fix Lag (Mobile / Emulator)"] = "Siêu Giảm Lag (Mobile / Máy ảo)",
    ["Strips mesh textures, accessories and skill audio"] = "Xóa vân bề mặt, ẩn phụ kiện và tắt âm thanh chiêu",
    ["FPS Cap / Unlock"] = "Giới hạn / Mở khóa FPS",
    ["30-45 for Emulator/AFK, 120-Unlimited for PC"] = "30-45 cho Máy ảo/Treo máy, 120-Không giới hạn cho PC",
    ["Default"] = "Mặc định",
    ["Unlimited"] = "Không giới hạn",
    ["Disable 3D Render (AFK / Emulator)"] = "Tắt Render 3D (Treo máy / Máy ảo)",
    ["Black screen AFK mode, cuts 80% CPU/GPU usage"] = "Màn hình đen treo máy, giảm ~80% tải CPU/GPU",
    ["3D RENDERING PAUSED"] = "ĐÃ TẮT RENDER 3D (TREO MÁY / MÁY ẢO)",
    ["AFK / Emulator power-saving mode is active. Auto Bounty keeps running normally."] = "Chế độ tiết kiệm CPU/GPU đang bật. Auto Bounty vẫn hoạt động bình thường.",
    ["Resume 3D Render"] = "Bật lại hiển thị 3D",

    ["ESP"] = "ĐỊNH VỊ NGƯỜI CHƠI (ESP)",
    ["Player overlays"] = "Hiển thị thông tin người chơi qua tường",
    ["Enable ESP"] = "Bật định vị ESP",
    ["Name"] = "Hiển thị Tên",
    ["Level"] = "Hiển thị Cấp độ",
    ["Health"] = "Hiển thị Thanh máu",
    ["Distance"] = "Hiển thị Khoảng cách",
    ["PvP state"] = "Hiển thị Trạng thái PvP",
    ["Font size"] = "Cỡ chữ ESP",

    -- System tab sections & controls
    ["INTERFACE & THEME"] = "GIAO DIỆN & NGÔN NGỮ",
    ["Interface & Theme"] = "Giao Diện & Ngôn Ngữ",
    ["Look and behaviour of the menu"] = "Ngôn ngữ, chủ đề màu và hiển thị menu",
    ["Language"] = "Ngôn ngữ (Language)",
    ["Switch between English and Vietnamese"] = "Chuyển đổi trực tiếp giữa Tiếng Anh và Tiếng Việt",
    ["Theme"] = "Chủ đề màu (Theme)",
    ["Applies after re-executing the script"] = "Áp dụng sau khi chạy lại script",
    ["Violet"] = "Tím (Violet)",
    ["Ember"] = "Cam Đỏ (Ember)",
    ["Ocean"] = "Đại Dương (Ocean)",
    ["UI Scale (%)"] = "Kích thước menu (%)",
    ["Resize the menu, floating button and island"] = "Thu nhỏ hoặc phóng to menu, nút nổi và Dynamic Island",
    ["Dynamic island"] = "Thanh trạng thái Dynamic Island",
    ["Status pill at the top of the screen"] = "Thanh trạng thái nhỏ gọn (kéo đi mọi nơi trên màn hình)",
    ["Island toasts"] = "Thông báo trên Dynamic Island",
    ["Pop status changes on the island"] = "Hiện nhanh thay đổi trạng thái trên thanh Island",
    ["Animations"] = "Hiệu ứng chuyển động",
    ["Off = instant, max fps"] = "Tắt = phản hồi tức thì, tối ưu FPS",
    ["Floating button"] = "Nút nổi bật/tắt menu",
    ["Keep the toggle button visible while the menu is open"] = "Luôn hiện nút SylPhin Bounty - FPS khi menu đang mở",
    ["Left Ctrl hides / shows the menu. Drag the island anywhere, or tap it to expand."] = "Nhấn Left Ctrl để ẩn / hiện menu. Kéo thanh Island đi mọi nơi, hoặc chạm để mở rộng.",

    ["CONFIG MANAGEMENT"] = "QUẢN LÝ CẤU HÌNH",
    ["Config Management"] = "Quản Lý Cấu Hình",
    ["Per-account settings in AutoBountyMain"] = "Lưu cài đặt riêng cho từng tài khoản",
    ["All settings are saved automatically after every change."] = "Mọi cài đặt đều được tự động lưu ngay sau khi thay đổi.",
    ["Save Config"] = "Lưu cấu hình",
    ["Load Config"] = "Tải cấu hình",
    ["Export Config to Clipboard"] = "Xuất cấu hình vào bộ nhớ tạm",
    ["Copies getgenv().Config = {...}"] = "Sao chép đoạn getgenv().Config = {...}",
    ["Delete Config"] = "Xóa cấu hình đã lưu",
    ["Reset All-Server Earned Totals"] = "Đặt lại tổng Bounty mọi server",

    ["DISCORD WEBHOOK"] = "DISCORD WEBHOOK",
    ["Discord Webhook"] = "Discord Webhook",
    ["Server summary after each hop"] = "Gửi báo cáo tổng kết sau mỗi lần đổi server",
    ["Enable server summaries"] = "Bật gửi báo cáo qua Webhook",
    ["Webhook URL"] = "Đường dẫn Webhook (URL)",
    ["Paste your Discord webhook URL"] = "Dán link Discord Webhook của bạn vào đây",
    ["Hide username in webhook"] = "Ẩn tên tài khoản trên Webhook",
    ["Replaces your Roblox username with Hidden"] = "Thay tên người chơi Roblox bằng Hidden",

    ["CREDITS"] = "THÔNG TIN TÁC GIẢ",
    ["Credits"] = "Thông Tin Tác Giả",
    ["Made by " .. CREDIT_NAME .. "  ·  UI powered by SylPhinUI"] = "Phát triển bởi " .. CREDIT_NAME .. "  ·  Giao diện SylPhinUI",
    ["Copy Discord"] = "Sao chép Discord",

    -- Live Status, Dynamic Island, Roster & Toasts
    ["Target"] = "Mục tiêu",
    ["No target"] = "Chưa có mục tiêu",
    ["This server"] = "Server này",
    ["All servers"] = "Mọi server",
    ["Per hour"] = "Mỗi giờ",
    ["Kills"] = "Hạ gục",
    ["Server stay"] = "Thời gian ở server",
    ["Recent kills: "] = "Hạ gục gần đây: ",
    ["Waiting for players..."] = "Đang chờ danh sách người chơi...",
    ["No other players"] = "Không có người chơi khác",
    ["Start Auto Bounty"] = "Bật Auto Bounty",
    ["Stop Auto Bounty"] = "Dừng Auto Bounty",
    ["Open menu"] = "Mở menu",
    ["Skill"] = "Chiêu",
    ["Unknown"] = "Không rõ",
    ["Copied: "] = "Đã sao chép: ",
    ["Clipboard is not supported by this executor"] = "Executor này không hỗ trợ sao chép vào bộ nhớ tạm",
    ["Select that skill below first"] = "Hãy bật chiêu đó ở mục vũ khí bên dưới trước",
    ["Settings saved"] = "Đã lưu cài đặt",
    ["Settings could not be saved to a file"] = "Không thể lưu cài đặt ra file",
    ["Settings loaded"] = "Đã tải cài đặt",
    ["No saved settings were found"] = "Không tìm thấy cài đặt đã lưu",
    ["All-server earned total reset"] = "Đã đặt lại tổng bounty kiếm được ở mọi server",
    ["Electric Claw and Both are only available on PC"] = "Electric Claw và Cả hai chỉ dùng được trên PC",
    ["Disk saving is unavailable; settings are kept for this executor session."] = "Không thể lưu file; cài đặt vẫn được giữ trong phiên chạy này.",
}

local TILE_HEADERS = {
    English = {
        ["Bounty"] = "BOUNTY",
        ["This server"] = "THIS SERVER",
        ["All servers"] = "ALL SERVERS",
        ["Per hour"] = "PER HOUR",
        ["Kills"] = "KILLS",
        ["Players"] = "PLAYERS",
    },
    ["Tiếng Việt"] = {
        ["Bounty"] = "BOUNTY",
        ["This server"] = "SERVER NÀY",
        ["All servers"] = "MỌI SERVER",
        ["Per hour"] = "MỖI GIỜ",
        ["Kills"] = "HẠ GỤC",
        ["Players"] = "NGƯỜI CHƠI",
    },
}

local STATE_LABELS_VI = {
    Idle = "CHỜ",
    Hunting = "ĐANG SĂN",
    Fleeing = "ĐANG TRỐN",
    Hopping = "ĐỔI SERVER",
    Risk = "NGUY HIỂM",
}

local STATUS_EN_TO_VI = {
    ["Auto Bounty off"] = "Auto Bounty đang tắt",
    ["Escaping low health"] = "Đang bay trốn do máu thấp",
    ["Escaping Portal dimension"] = "Đang thoát khỏi không gian Portal",
    ["Hopping to another server"] = "Đang đổi sang server khác",
    ["Inf Range"] = "Tầm đánh vô hạn (Inf Range)",
    ["Searching for targets"] = "Đang tìm mục tiêu",
    ["Recovering from Haunted Ship"] = "Đang thoát khỏi Tàu Ma",
}
local STATUS_VI_TO_EN = {}
for enText, viText in pairs(STATUS_EN_TO_VI) do
    STATUS_VI_TO_EN[viText] = enText
end

local REASON_LABELS = {
    English = {
        ATTACKING = "ATTACKING",
        ELIGIBLE = "ELIGIBLE",
        ["IN RAID"] = "IN RAID",
        ["TEMP SKIP"] = "TEMP SKIP",
        ["LOCKED OUT"] = "LOCKED OUT",
        SKIPPED = "SKIPPED",
        safe_zone = "SAFE ZONE",
        pvp_disabled = "PVP OFF",
        same_team = "SAME TEAM",
        level_gap = "LEVEL GAP",
        too_far = "TOO FAR",
        friendly_pvp = "1V1 ARENA",
        dead = "DEAD",
        no_character = "LOADING",
        missing_parts = "LOADING",
        too_low = "OUT OF BOUNDS",
    },
    ["Tiếng Việt"] = {
        ATTACKING = "ĐANG SĂN",
        ELIGIBLE = "HỢP LỆ",
        ["IN RAID"] = "ĐANG RAID",
        ["TEMP SKIP"] = "TẠM BỎ QUA",
        ["LOCKED OUT"] = "KHÓA BỎ QUA",
        SKIPPED = "BỎ QUA",
        safe_zone = "VÙNG AN TOÀN",
        pvp_disabled = "TẮT PVP",
        same_team = "CÙNG ĐỘI",
        level_gap = "CHÊNH CẤP",
        too_far = "QUÁ XA",
        friendly_pvp = "ĐẤU 1V1",
        dead = "ĐÃ CHẾT",
        no_character = "ĐANG TẢI",
        missing_parts = "ĐANG TẢI",
        too_low = "NGOÀI BẢN ĐỒ",
    },
}

----------------------------------------------------------------------
-- WINDOW
----------------------------------------------------------------------
local currentLang = normalizeLang(Get("Language"))
local initialScale = math.clamp(tonumber(Get("UI_Scale")) or 100, 50, 130)
local themeName = tostring(Get("Theme") or "Violet")
if not Library.Themes[themeName] then themeName = "Violet" end

local startMinimized = genv.AutoBountyMinimizeOnResume == true
if startMinimized then genv.AutoBountyMinimizeOnResume = nil end

local orbWanted = Get("UI_Orb") ~= false
local Window
Window = Library.CreateWindow({
    Title = "SylPhin",
    SubTitle = "Auto Bounty",
    Version = "v1.0",
    About = "Auto Bounty",
    Logo = "rbxassetid://111969059791523",
    FloatingTitle = "SylPhin Bounty",
    ConfigFolder = "AutoBountyMain",
    Theme = themeName,
    Language = currentLang,
    UserScale = initialScale,
    Dictionary = VI_DICTIONARY,
    ToggleKey = Enum.KeyCode.LeftControl,
    Device = MOBILE and "Mobile" or "PC",
    OnVisibleChanged = function(visible)
        if Window and Window.SetOrbVisible then
            Window.SetOrbVisible(orbWanted or not visible)
        end
    end,
    OnLanguageChanged = function(nextLang)
        local normalized = normalizeLang(nextLang)
        if UI.SetLanguage then UI.SetLanguage(normalized, true) end
        Set("Language", normalized)
    end,
    OnDestroy = function()
        if genv.SylPhinUI == UI then genv.SylPhinUI = nil end
        Action("ShutdownScript")
    end,
})
local Theme = Library.Theme
UI.Window = Window

local function isVi()
    return Window and Window.Language == "Tiếng Việt"
end
local function tr(text)
    text = tostring(text or "")
    if Window and Window.Translate then
        return Window.Translate(text)
    end
    return text
end
local function trState(state)
    state = tostring(state or "Idle")
    if isVi() then
        return STATE_LABELS_VI[state] or string.upper(state)
    end
    return string.upper(state)
end
local function trStatus(text)
    text = tostring(text or "")
    if isVi() then
        if STATUS_EN_TO_VI[text] then return STATUS_EN_TO_VI[text] end
        local chased = text:match("^Chasing (.+)$")
        if chased then return "Đang săn " .. chased end
        return tr(text)
    else
        if STATUS_VI_TO_EN[text] then return STATUS_VI_TO_EN[text] end
        local chasedVi = text:match("^Đang săn (.+)$")
        if chasedVi then return "Chasing " .. chasedVi end
        return text
    end
end
local function trReason(reason)
    local key = tostring(reason or "SKIPPED")
    local map = isVi() and REASON_LABELS["Tiếng Việt"] or REASON_LABELS.English
    return map[key] or key
end

local STATE_COLORS = {
    Idle = Color3.fromRGB(150, 150, 165),
    Hunting = Theme.Accent,
    Fleeing = Color3.fromRGB(252, 211, 77),
    Hopping = Color3.fromRGB(96, 165, 250),
    Risk = Color3.fromRGB(248, 113, 113),
}

----------------------------------------------------------------------
-- CONTROL FACTORY (every control is registered in UI.Elements)
----------------------------------------------------------------------
local function Register(flag, ctrl, onDisplay, displayMap)
    local element = { Control = ctrl }
    function element.Set(value)
        if displayMap then value = displayMap(value) end
        if value == nil then return end
        pcall(ctrl.Set, value, true)
        if onDisplay then pcall(onDisplay, value) end
    end
    function element.Get() return ctrl.Value end
    function element.SetLocked(locked) if ctrl.SetLocked then pcall(ctrl.SetLocked, locked) end end
    function element.SetTitle(text) if ctrl.SetTitle then pcall(ctrl.SetTitle, text) end end
    function element.SetMin(n) if ctrl.SetMin then pcall(ctrl.SetMin, n) end end
    UI.Elements[flag] = element
    return element
end

local function Toggle(section, flag, name, desc, featured, onChange)
    local ctrl = section:AddToggle({
        Name = name, Desc = desc, Default = Get(flag) == true, Featured = featured,
        Callback = function(value)
            if building then return end
            if onChange then onChange(value) end
            Set(flag, value)
        end,
    })
    return Register(flag, ctrl, onChange)
end

local function Slider(section, flag, name, min, max, step, default, desc)
    local ctrl = section:AddSlider({
        Name = name, Desc = desc, Min = min, Max = max, Step = step,
        Default = tonumber(Get(flag)) or default,
        Callback = function(value) SetDebounced(flag, value) end,
    })
    return Register(flag, ctrl)
end

local function NumberInput(section, flag, name, min, max, default, desc)
    local ctrl
    ctrl = section:AddInput({
        Name = name, Desc = desc, Numeric = true, Placeholder = tostring(default),
        Default = tostring(math.floor(tonumber(Get(flag)) or default)),
        Callback = function(text)
            if building or not ctrl then return end
            local number = tonumber(text)
            if not number then return end
            number = math.clamp(math.floor(number), min, max)
            if tostring(number) ~= text then pcall(ctrl.Set, tostring(number), true) end
            Set(flag, number)
        end,
    })
    return Register(flag, ctrl, nil, function(value)
        local number = tonumber(value)
        return number and tostring(math.floor(number)) or nil
    end)
end

local function Dropdown(section, flag, name, options, desc, displayMap, onChange)
    local value = Get(flag)
    if displayMap then value = displayMap(value) end
    local ctrl = section:AddDropdown({
        Name = name, Desc = desc, Values = options, Default = value,
        Callback = function(selected)
            if building then return end
            if onChange then onChange(selected) end
            Set(flag, selected)
        end,
    })
    return Register(flag, ctrl, nil, displayMap)
end

local function Chips(section, flag, name, keys, desc)
    local value = Get(flag)
    local ctrl = section:AddDropdown({
        Name = name, Desc = desc, Values = keys, Multi = true,
        Default = type(value) == "table" and value or {},
        Callback = function(list) if not building then Set(flag, list) end end,
    })
    return Register(flag, ctrl)
end

local function Button(section, action, title, desc)
    return section:AddButton({
        Name = title, Desc = desc,
        Callback = function()
            Action(action)
            if UI.Notify then UI.Notify(title, 1.8) end
        end,
    })
end

local function CopyButton(section, title, value, desc)
    return section:AddButton({
        Name = title, Desc = desc,
        Callback = function()
            local copy = setclipboard or toclipboard
            if copy then
                pcall(copy, tostring(value))
                UI.Notify(tr("Copied: ") .. tostring(value), 2)
            else
                UI.Notify(tr("Clipboard is not supported by this executor"), 3)
            end
        end,
    })
end

local function Text(parent, props)
    local label = Instance.new("TextLabel")
    label.BackgroundTransparency = 1
    label.BorderSizePixel = 0
    label.Font = Enum.Font.GothamMedium
    label.TextSize = 12
    label.TextColor3 = Theme.Text
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Text = ""
    for key, value in pairs(props) do label[key] = value end
    label.Parent = parent
    return label
end

local function Box(parent, props)
    local frame = Instance.new("Frame")
    frame.BorderSizePixel = 0
    for key, value in pairs(props) do frame[key] = value end
    frame.Parent = parent
    return frame
end

local function Round(parent, radius)
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, radius)
    corner.Parent = parent
    return corner
end

----------------------------------------------------------------------
-- TAB 1: BOUNTY
----------------------------------------------------------------------
local BountyTab = Window:AddTab({ Name = "Bounty", Desc = "Hunt players, collect bounty and honor", Icon = "crosshair" })

-- Live status panel ---------------------------------------------------
local Live = {}
do
    local section = BountyTab:AddSection({ Name = "Live Status", Desc = "State, target and earnings", Icon = "zap" })
    section:AddCustom({
        Name = "LiveStatus",
        Height = 246,
        Build = function(frame)
            local stateChip = Box(frame, { BackgroundColor3 = Theme.Element, Size = UDim2.fromOffset(0, 22), AutomaticSize = Enum.AutomaticSize.X })
            Round(stateChip, 11)
            local chipPad = Instance.new("UIPadding")
            chipPad.PaddingLeft, chipPad.PaddingRight = UDim.new(0, 22), UDim.new(0, 10)
            chipPad.Parent = stateChip
            Live.StateDot = Box(stateChip, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, -14, 0.5, 0), Size = UDim2.fromOffset(7, 7), BackgroundColor3 = STATE_COLORS.Idle })
            Round(Live.StateDot, 4)
            Live.StateText = Text(stateChip, { Text = "IDLE", Font = Enum.Font.GothamBold, TextSize = 10, Size = UDim2.fromOffset(0, 22), AutomaticSize = Enum.AutomaticSize.X, TextColor3 = STATE_COLORS.Idle })
            Live.Runtime = Text(frame, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 3), Size = UDim2.fromOffset(120, 16), TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = Theme.SubText, Font = Enum.Font.Gotham, Text = "0:00:00" })
            Live.Status = Text(frame, { Position = UDim2.fromOffset(0, 28), Size = UDim2.new(1, 0, 0, 20), Font = Enum.Font.GothamBold, TextSize = 15, Text = S.Status, TextTruncate = Enum.TextTruncate.AtEnd })

            -- target
            Live.Target = Text(frame, { Position = UDim2.fromOffset(0, 54), Size = UDim2.new(1, -110, 0, 16), TextColor3 = Theme.SubText, Text = "No target", TextTruncate = Enum.TextTruncate.AtEnd })
            Live.TargetInfo = Text(frame, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 54), Size = UDim2.fromOffset(110, 16), TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = Theme.SubText, Font = Enum.Font.Gotham, Text = "" })
            local hpTrack = Box(frame, { Position = UDim2.fromOffset(0, 74), Size = UDim2.new(1, 0, 0, 6), BackgroundColor3 = Theme.Off })
            Round(hpTrack, 3)
            Live.HPFill = Box(hpTrack, { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.fromRGB(110, 231, 160) })
            Round(Live.HPFill, 3)

            -- stat tiles (2 x 3)
            Live.Tiles = {}
            Live.TileCaptions = {}
            local labels = { "Bounty", "This server", "All servers", "Per hour", "Kills", "Players" }
            local tileHeaderMap = TILE_HEADERS[currentLang] or TILE_HEADERS.English
            for index, caption in ipairs(labels) do
                local column = (index - 1) % 3
                local rowIndex = (index - 1) // 3
                local tile = Box(frame, {
                    BackgroundColor3 = Theme.Element,
                    Position = UDim2.new(column / 3, column == 0 and 0 or 3, 0, 90 + rowIndex * 50),
                    Size = UDim2.new(1 / 3, -4, 0, 44),
                })
                Round(tile, 8)
                Live.TileCaptions[caption] = Text(tile, { Position = UDim2.fromOffset(9, 6), Size = UDim2.new(1, -12, 0, 12), TextSize = 10, Font = Enum.Font.GothamBold, TextColor3 = Theme.Muted, Text = tileHeaderMap[caption] or string.upper(caption), TextTruncate = Enum.TextTruncate.AtEnd })
                Live.Tiles[caption] = Text(tile, { Position = UDim2.fromOffset(9, 20), Size = UDim2.new(1, -12, 0, 18), TextSize = 14, Font = Enum.Font.GothamBold, Text = "-", TextTruncate = Enum.TextTruncate.AtEnd })
            end
            Live.Tiles["This server"].TextColor3 = Theme.AccentLight

            -- stay progress
            Live.StayText = Text(frame, { Position = UDim2.fromOffset(0, 192), Size = UDim2.new(1, 0, 0, 14), TextSize = 11, TextColor3 = Theme.SubText, Font = Enum.Font.Gotham, Text = "Server stay" })
            local stayTrack = Box(frame, { Position = UDim2.fromOffset(0, 210), Size = UDim2.new(1, 0, 0, 4), BackgroundColor3 = Theme.Off })
            Round(stayTrack, 2)
            Live.StayFill = Box(stayTrack, { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Theme.Accent })
            Round(Live.StayFill, 2)
            Live.StayTrack = stayTrack
            Live.Recent = Text(frame, { Position = UDim2.fromOffset(0, 222), Size = UDim2.new(1, 0, 0, 16), TextSize = 11, TextColor3 = Theme.SubText, Font = Enum.Font.Gotham, RichText = true, Text = "Recent kills: -", TextTruncate = Enum.TextTruncate.AtEnd })
        end,
    })
end

do
    local section = BountyTab:AddSection({ Name = "Hunt", Desc = "Main switch and targeting", Icon = "crosshair" })
    Toggle(section, "AutoBounty", "Auto Bounty", "Hunts players and collects bounty", true)
    Toggle(section, "LockAtReward", "Stop at target Bounty/Honor", "Kicks you once the target is reached")
    NumberInput(section, "RewardLockTarget", "Target Bounty/Honor", 1, 999999999, 30000000)
    Slider(section, "CustomTweenSpeed", "Movement tween speed (max 220)", 50, 220, 1, 200)
    Dropdown(section, "SelectTeam", "Team", { "Pirates", "Marines" })
    Dropdown(section, "HoldWeapon", "Hold Weapon", { "Melee", "Sword", "Blox Fruit", "Gun" })
    Slider(section, "LockTimeBounty", "Lock Player Time (s)", 30, 150, 1, 90)
end

do
    local section = BountyTab:AddSection({ Name = "Attacks", Desc = "Damage helpers", Icon = "swords" })
    Toggle(section, "FastAttack", "Fast Attack")
    Toggle(section, "FruitM1", "Fruit M1")
    Toggle(section, "Dragonstorm", "Dragonstorm", "Needs the Dragonstorm gun")
    Toggle(section, "VoidFruitM1", "Instant Kill")
end

do
    local section = BountyTab:AddSection({ Name = "Instant Teleport & Range", Desc = "Reach far targets", Icon = "zap" })
    Toggle(section, "GravityF", "Instant teleport", "Instant TP on far targets", false, function(value)
        UI.SetLocked("HoldWeapon", value == true)
    end)
    Toggle(section, "AutoPortal", "Auto Portal", "Automatically use Portal gateways when they save travel distance")
    Toggle(section, "InfRange", "Inf Range", MOBILE and "DragonHeart only on mobile" or "DragonHeart or Eclaw")
    Dropdown(section, "InfRangeMode", "Inf Range mode",
        MOBILE and { "DragonHeart", "Electric Claw (PC only)", "Both (PC only)" } or { "Both", "DragonHeart", "Electric Claw" })
    Toggle(section, "BypassTweenSpeed", "Bypass Tween Speed", nil, false, function(value)
        UI.SetLocked("CustomTweenSpeed", value == true)
    end)
end

do
    local section = BountyTab:AddSection({ Name = "Assist", Desc = "Automatic buffs", Icon = "user" })
    Toggle(section, "AutoEnablePVP", "Auto Enable PvP")
    Toggle(section, "AutoHaki", "Auto Buso")
    Toggle(section, "AutoKen", "Auto Ken")
    Toggle(section, "AutoV3", "Auto V3")
    Toggle(section, "AutoV4", "Auto V4")
    Toggle(section, "AutoSoru", "Auto Soru")
end

do
    local section = BountyTab:AddSection({ Name = "Survival", Desc = "Escape when in danger", Icon = "eye" })
    Toggle(section, "AutoFlee", "Auto Flee", "Flies up when health is low")
    Slider(section, "AutoFleeHP", "Flee HP Threshold (%)", 1, 100, 1, 30)
end

-- Players roster ------------------------------------------------------
local PlayersView = {}
do
    local section = BountyTab:AddSection({ Name = "Players", Desc = "Server roster and target state", Icon = "user" })
    section:AddCustom({
        Name = "PlayersList",
        Build = function(frame)
            PlayersView.Count = Text(frame, { Size = UDim2.new(1, 0, 0, 16), TextSize = 11, Font = Enum.Font.GothamBold, TextColor3 = Theme.Muted, Text = isVi() and "0 NGƯỜI CHƠI" or "0 PLAYERS" })
            PlayersView.List = Text(frame, {
                Position = UDim2.fromOffset(0, 20), Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
                TextSize = 12, Font = Enum.Font.Gotham, RichText = true, TextWrapped = true,
                TextYAlignment = Enum.TextYAlignment.Top, LineHeight = 1.25, Text = tr("Waiting for players..."),
                TextColor3 = Theme.SubText,
            })
        end,
    })
end

----------------------------------------------------------------------
-- TAB 2: SKILLS
----------------------------------------------------------------------
local SkillsTab = Window:AddTab({ Name = "Skills", Desc = "Skill rotation and optional combo", Icon = "zap" })
do
    local section = SkillsTab:AddSection({ Name = "Optional Skill Combo", Desc = "Up to 10 skills, in order", Icon = "list" })
    Toggle(section, "UseSkillCombo", "Use this combo", "Off uses the selected-skill rotation")
    Dropdown(section, "ComboPick", "Choose a skill to add", {
        "None", "Melee:Z", "Melee:X", "Melee:C", "Melee:V", "Melee:F", "Sword:Z", "Sword:X",
        "Blox Fruit:Z", "Blox Fruit:X", "Blox Fruit:C", "Blox Fruit:V", "Blox Fruit:F", "Gun:Z", "Gun:X",
    })
    Button(section, "AddComboSkill", "Add to combo", "The skill must be enabled in its weapon card below")

    local comboElement = {}
    section:AddCustom({
        Name = "SkillComboList",
        Build = function(frame)
            local holder = Box(frame, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
            local layout = Instance.new("UIListLayout")
            layout.Padding = UDim.new(0, 5)
            layout.SortOrder = Enum.SortOrder.LayoutOrder
            layout.Parent = holder
            local rowConnections = {}

            local function miniButton(row, iconName, rotation, x, callback)
                local button = Instance.new("TextButton")
                button.AutoButtonColor = false
                button.Text = ""
                button.BackgroundColor3 = Theme.Card
                button.BorderSizePixel = 0
                button.AnchorPoint = Vector2.new(1, 0.5)
                button.Position = UDim2.new(1, x, 0.5, 0)
                button.Size = UDim2.fromOffset(26, 24)
                button.Parent = row
                Round(button, 7)
                local icon = Library.DrawIcon(button, iconName, 12, Theme.SubText)
                icon.AnchorPoint = Vector2.new(0.5, 0.5)
                icon.Position = UDim2.fromScale(0.5, 0.5)
                icon.Rotation = rotation
                rowConnections[#rowConnections + 1] = button.Activated:Connect(callback)
            end

            local lastComboOrder = {}
            function comboElement.Set(order)
                for _, connection in ipairs(rowConnections) do connection:Disconnect() end
                table.clear(rowConnections)
                for _, child in ipairs(holder:GetChildren()) do
                    if child ~= layout then child:Destroy() end
                end
                order = type(order) == "table" and order or {}
                lastComboOrder = order
                if #order == 0 then
                    Text(holder, { Size = UDim2.new(1, 0, 0, 22), TextSize = 11, Font = Enum.Font.Gotham, TextColor3 = Theme.Muted, Text = tr("No skills in the combo yet") })
                    return
                end
                for index, entry in ipairs(order) do
                    local weapon, key = tostring(entry):match("^(.-):([%a])$")
                    local row = Box(holder, { BackgroundColor3 = Theme.Element, Size = UDim2.new(1, 0, 0, 32), LayoutOrder = index })
                    Round(row, 8)
                    Text(row, {
                        Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -110, 1, 0),
                        Font = Enum.Font.GothamBold, TextSize = 12, RichText = true, TextTruncate = Enum.TextTruncate.AtEnd,
                        Text = string.format('<font color="%s">%d.</font>  %s  <font color="%s">%s</font>',
                            toHex(Theme.Muted), index, escapeRich(tr(weapon or "Skill")), toHex(Theme.AccentLight), key and string.upper(key) or ""),
                    })
                    miniButton(row, "chevron-down", 180, -66, function()
                        if index <= 1 then return end
                        local nextOrder = table.clone(order)
                        nextOrder[index], nextOrder[index - 1] = nextOrder[index - 1], nextOrder[index]
                        Set("SkillOrder", nextOrder)
                    end)
                    miniButton(row, "chevron-down", 0, -36, function()
                        if index >= #order then return end
                        local nextOrder = table.clone(order)
                        nextOrder[index], nextOrder[index + 1] = nextOrder[index + 1], nextOrder[index]
                        Set("SkillOrder", nextOrder)
                    end)
                    miniButton(row, "x", 0, -6, function()
                        local nextOrder = table.clone(order)
                        table.remove(nextOrder, index)
                        Set("SkillOrder", nextOrder)
                    end)
                end
            end
            function comboElement.Refresh()
                comboElement.Set(lastComboOrder)
            end
        end,
    })
    UI.Elements.SkillComboList = comboElement
    comboElement.Set(Get("SkillOrder"))
    Button(section, "ClearComboSkills", "Clear combo")
end

for _, spec in ipairs({
    { "Melee", { "Z", "X", "C" }, "swords" },
    { "Sword", { "Z", "X" }, "swords" },
    { "Fruit", { "Z", "X", "C", "V", "F" }, "zap" },
    { "Gun", { "Z", "X" }, "crosshair" },
}) do
    local prefix, keys = spec[1], spec[2]
    local section = SkillsTab:AddSection({ Name = prefix, Desc = "Skills used in the rotation", Icon = spec[3] })
    Chips(section, prefix .. "Skills", "Skills", keys)
    Toggle(section, prefix .. "V4Only", "Only while V4")
    for _, key in ipairs(keys) do
        Slider(section, prefix .. "Hold" .. key, key .. " hold (s)", 0.1, 1, 0.1, 0.1)
    end
end

----------------------------------------------------------------------
-- TAB 3: SERVER
----------------------------------------------------------------------
local ServerTab = Window:AddTab({ Name = "Server", Desc = "Server hop, performance and ESP", Icon = "server" })
do
    local section = ServerTab:AddSection({ Name = "Server Hop", Desc = "Where to go next", Icon = "globe" })
    Dropdown(section, "ServerRegion", "Region", { "Random", "Oregon", "Florida", "Texas", "California", "Hong Kong", "Germany", "Brazil", "Singapore", "India" })
    Dropdown(section, "HopPlayerRange", "Players", { "1-12", "3-12", "5-12", "7-12", "9-12" })
    Dropdown(section, "HopBountyRange", "Min bounty", { "> 3M", "> 5M", "> 10M", "> 15M", "> 25M", "> 35M", "> 50M" })
    Slider(section, "MaxStaySeconds", "Max stay (s)", 60, 1800, 30, 360)
    local jobId = game.JobId ~= "" and game.JobId or "Studio"
    CopyButton(section, "Copy Server ID", jobId, jobId)
    Button(section, "ManualHop", "Hop now", "Leaves as soon as combat allows it")

    local performance = ServerTab:AddSection({ Name = "Performance", Desc = "FPS optimization for Mobile, PC & Emulator", Icon = "sliders-horizontal" })
    Toggle(performance, "WaterWalk", "Water walk", "Protects chase and Soru over water")
    Toggle(performance, "FPSBoost", "FPS boost", "Disables shadows, post-effects and skill particles")
    Toggle(performance, "UltraFixLag", "Ultra Fix Lag (Mobile / Emulator)", "Strips mesh textures, accessories and skill audio", false, function(value)
        Window.SetLite(value == true or Get("UI_Anim") == false)
    end)
    Dropdown(performance, "FPSCap", "FPS Cap / Unlock", {
        "Default", "30 FPS", "45 FPS", "60 FPS", "120 FPS", "240 FPS", "Unlimited",
    }, "30-45 for Emulator/AFK, 120-Unlimited for PC")
    Toggle(performance, "Disable3DRender", "Disable 3D Render (AFK / Emulator)", "Black screen AFK mode, cuts 80% CPU/GPU usage", false, function(value)
        if UI.SetRenderSaver then UI.SetRenderSaver(value == true) end
    end)

    local esp = ServerTab:AddSection({ Name = "ESP", Desc = "Player overlays", Icon = "eye" })
    Toggle(esp, "ESP", "Enable ESP")
    Toggle(esp, "ESP_ShowName", "Name")
    Toggle(esp, "ESP_ShowLevel", "Level")
    Toggle(esp, "ESP_ShowHealth", "Health")
    Toggle(esp, "ESP_ShowDistance", "Distance")
    Toggle(esp, "ESP_ShowPVP", "PvP state")
    Slider(esp, "ESP_FontSize", "Font size", 8, 28, 1, 14)
end

----------------------------------------------------------------------
-- 3D RENDER SAVER BACKDROP (AFK / EMULATOR MODE)
----------------------------------------------------------------------
local RenderSaver = {}
do
    local backdrop = Box(Window.Gui, {
        Name = "SylPhinRenderSaver",
        BackgroundColor3 = Color3.fromRGB(9, 10, 15),
        Position = UDim2.fromOffset(-100, -100),
        Size = UDim2.new(1, 200, 1, 200),
        Visible = false,
        ZIndex = 1,
    })
    local card = Box(backdrop, {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.52),
        Size = UDim2.fromOffset(330, 136),
        BackgroundColor3 = Theme.Card,
        ZIndex = 2,
    })
    Round(card, 14)
    local cardStroke = Instance.new("UIStroke")
    cardStroke.Color = Theme.Stroke
    cardStroke.Thickness = 1
    cardStroke.Parent = card
    local cardScale = Instance.new("UIScale")
    cardScale.Scale = MOBILE and 0.78 or 1
    cardScale.Parent = card

    local saverTitle = Text(card, {
        Position = UDim2.fromOffset(18, 16),
        Size = UDim2.new(1, -36, 0, 20),
        Font = Enum.Font.GothamBold,
        TextSize = 13,
        TextColor3 = Theme.AccentLight,
        TextXAlignment = Enum.TextXAlignment.Center,
        Text = tr("3D RENDERING PAUSED"),
        ZIndex = 3,
    })
    local saverDesc = Text(card, {
        Position = UDim2.fromOffset(18, 40),
        Size = UDim2.new(1, -36, 0, 36),
        Font = Enum.Font.Gotham,
        TextSize = 11,
        TextColor3 = Theme.SubText,
        TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextYAlignment = Enum.TextYAlignment.Top,
        Text = tr("AFK / Emulator power-saving mode is active. Auto Bounty keeps running normally."),
        ZIndex = 3,
    })
    local resumeBtn = Instance.new("TextButton")
    resumeBtn.AutoButtonColor = false
    resumeBtn.AnchorPoint = Vector2.new(0.5, 1)
    resumeBtn.Position = UDim2.new(0.5, 0, 1, -14)
    resumeBtn.Size = UDim2.new(1, -36, 0, 34)
    resumeBtn.BackgroundColor3 = Theme.Accent
    resumeBtn.BorderSizePixel = 0
    resumeBtn.Font = Enum.Font.GothamBold
    resumeBtn.TextSize = 12
    resumeBtn.TextColor3 = Color3.new(1, 1, 1)
    resumeBtn.Text = tr("Resume 3D Render")
    resumeBtn.ZIndex = 3
    resumeBtn.Parent = card
    Round(resumeBtn, 9)
    resumeBtn.Activated:Connect(function()
        backdrop.Visible = false
        if UI.Elements.Disable3DRender then
            UI.Elements.Disable3DRender.Set(false)
        end
        Set("Disable3DRender", false)
    end)

    function RenderSaver.SetEnabled(enabled)
        backdrop.Visible = enabled == true
    end
    function RenderSaver.RefreshLanguage()
        setProp(saverTitle, "Text", tr("3D RENDERING PAUSED"))
        setProp(saverDesc, "Text", tr("AFK / Emulator power-saving mode is active. Auto Bounty keeps running normally."))
        setProp(resumeBtn, "Text", tr("Resume 3D Render"))
    end
end
UI.SetRenderSaver = RenderSaver.SetEnabled

----------------------------------------------------------------------
-- DYNAMIC ISLAND (top-centre HUD; tweens only on click / real changes)
----------------------------------------------------------------------
local Island = {}
do
    local W0, H0, W1, H1 = 280, 38, 390, 172
    local holder = Box(Window.Gui, {
        Name = "SylPhinIsland", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 8), Size = UDim2.fromOffset(W1, H1 + 40), ZIndex = 30,
    })
    local scale = Instance.new("UIScale")
    local function applyIslandScale(percent)
        local mult = math.clamp((tonumber(percent) or 100) / 100, 0.5, 1.3)
        scale.Scale = (MOBILE and 0.62 or 1) * math.clamp(mult, 0.65, 1.25)
    end
    applyIslandScale(initialScale)
    scale.Parent = holder
    Island.SetUserScale = applyIslandScale
    local pill = Instance.new("TextButton")
    pill.Name = "Pill"
    pill.AutoButtonColor = false
    pill.Text = ""
    pill.AnchorPoint = Vector2.new(0.5, 0)
    pill.Position = UDim2.fromScale(0.5, 0)
    pill.Size = UDim2.fromOffset(W0, H0)
    pill.BackgroundColor3 = Theme.Window
    pill.BackgroundTransparency = 0.02
    pill.BorderSizePixel = 0
    pill.ClipsDescendants = true
    pill.ZIndex = 30
    pill.Parent = holder
    local pillCorner = Round(pill, 19)
    local pillStroke = Instance.new("UIStroke")
    pillStroke.Color = Color3.new(1, 1, 1)
    pillStroke.Thickness = 1.2
    pillStroke.Parent = pill
    local strokeGradient = Instance.new("UIGradient")
    strokeGradient.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Theme.Accent),
        ColorSequenceKeypoint.new(0.5, Theme.Stroke),
        ColorSequenceKeypoint.new(1, Theme.Accent2),
    })
    strokeGradient.Parent = pillStroke

    local dot = Box(pill, { Position = UDim2.fromOffset(15, 15), Size = UDim2.fromOffset(8, 8), BackgroundColor3 = STATE_COLORS.Idle, ZIndex = 31 })
    Round(dot, 4)
    local status = Text(pill, { Position = UDim2.fromOffset(31, 0), Size = UDim2.new(1, -120, 0, H0), Font = Enum.Font.GothamBold, TextSize = 12, Text = S.Status, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 31 })
    local earned = Text(pill, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 0), Size = UDim2.fromOffset(84, H0), Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Theme.AccentLight, TextXAlignment = Enum.TextXAlignment.Right, Text = "+0", ZIndex = 31 })

    local detail = Box(pill, { BackgroundTransparency = 1, Position = UDim2.fromOffset(16, H0), Size = UDim2.new(1, -32, 0, H1 - H0 - 8), Visible = false, ZIndex = 31 })
    local target = Text(detail, { Size = UDim2.new(1, 0, 0, 16), Text = "No target", TextColor3 = Theme.SubText, ZIndex = 31, TextTruncate = Enum.TextTruncate.AtEnd })
    local hpTrack = Box(detail, { Position = UDim2.fromOffset(0, 20), Size = UDim2.new(1, 0, 0, 5), BackgroundColor3 = Theme.Off, ZIndex = 31 })
    Round(hpTrack, 3)
    local hpFill = Box(hpTrack, { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.fromRGB(110, 231, 160), ZIndex = 32 })
    Round(hpFill, 3)
    local line1 = Text(detail, { Position = UDim2.fromOffset(0, 32), Size = UDim2.new(1, 0, 0, 16), TextSize = 11, Font = Enum.Font.Gotham, TextColor3 = Theme.SubText, RichText = true, ZIndex = 31 })
    local line2 = Text(detail, { Position = UDim2.fromOffset(0, 50), Size = UDim2.new(1, 0, 0, 16), TextSize = 11, Font = Enum.Font.Gotham, TextColor3 = Theme.SubText, RichText = true, ZIndex = 31 })

    local function islandButton(text, x, primary, callback)
        local button = Instance.new("TextButton")
        button.AutoButtonColor = false
        button.Text = text
        button.Font = Enum.Font.GothamBold
        button.TextSize = 12
        button.TextColor3 = primary and Color3.new(1, 1, 1) or Theme.Text
        button.BackgroundColor3 = primary and Theme.Accent or Theme.Element
        button.BorderSizePixel = 0
        button.Position = UDim2.new(x, x == 0 and 0 or 4, 0, 76)
        button.Size = UDim2.new(0.5, -4, 0, 32)
        button.ZIndex = 32
        button.Parent = detail
        Round(button, 9)
        button.Activated:Connect(callback)
        return button
    end
    local toggleButton = islandButton(tr("Start Auto Bounty"), 0, true, function()
        local nextValue = Get("AutoBounty") ~= true
        if UI.Elements.AutoBounty then UI.Elements.AutoBounty.Set(nextValue) end
        Set("AutoBounty", nextValue)
        Island.Refresh()
    end)
    local openMenuButton = islandButton(tr("Open menu"), 0.5, false, function()
        Window.SetVisible(true)
    end)

    local expanded, toastToken, toasting = false, 0, false
    local function setPillWidth(width)
        if not expanded then
            Library.Tween(pill, { Size = UDim2.fromOffset(width, H0) }, 0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out, "size")
        end
    end
    local function setExpanded(state)
        expanded = state
        if state then
            detail.Visible = true
            Library.Tween(pill, { Size = UDim2.fromOffset(W1, H1) }, 0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out, "size")
            Library.Tween(pillCorner, { CornerRadius = UDim.new(0, 22) }, 0.28, nil, nil, "corner")
            Island.Refresh()
        else
            Library.Tween(pill, { Size = UDim2.fromOffset(W0, H0) }, 0.24, Enum.EasingStyle.Quint, Enum.EasingDirection.Out, "size")
            Library.Tween(pillCorner, { CornerRadius = UDim.new(0, 19) }, 0.24, nil, nil, "corner")
            task.delay(0.2, function() if not expanded then detail.Visible = false end end)
        end
    end
    local function hitInsideChildButton(btn, pos)
        if not expanded or not btn or not btn.Visible then return false end
        local bPos, bSize = btn.AbsolutePosition, btn.AbsoluteSize
        return pos.X >= bPos.X and pos.X <= bPos.X + bSize.X and pos.Y >= bPos.Y and pos.Y <= bPos.Y + bSize.Y
    end

    Window.Connect(pill.InputBegan, function(input)
        local kind = input.UserInputType
        if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then return end
        local pos = input.Position
        if hitInsideChildButton(toggleButton, pos) or hitInsideChildButton(openMenuButton, pos) then
            return
        end
        local start, origin, dragged = pos, holder.Position, false
        Window.BeginDrag(input, function(moved)
            local delta = moved.Position - start
            if not dragged and delta.Magnitude < 6 then
                return
            end
            dragged = true
            local guiSize = Window.Gui and Window.Gui.AbsoluteSize or Vector2.zero
            if guiSize.X <= 0 or guiSize.Y <= 0 then
                local cam = workspace.CurrentCamera
                guiSize = cam and cam.ViewportSize or Vector2.new(1280, 720)
            end
            local rawX = origin.X.Scale * guiSize.X + origin.X.Offset + delta.X
            local rawY = origin.Y.Scale * guiSize.Y + origin.Y.Offset + delta.Y
            local halfVis = math.max(36, (W0 * scale.Scale) * 0.35)
            local clampedX = math.clamp(rawX, halfVis, math.max(halfVis, guiSize.X - halfVis))
            local clampedY = math.clamp(rawY, -32, math.max(0, guiSize.Y - 28))
            holder.Position = UDim2.fromOffset(clampedX, clampedY)
        end, function()
            if not dragged then
                setExpanded(not expanded)
            end
        end)
    end)

    function Island.Flash(text, duration)
        if not holder.Visible then return end
        toastToken += 1
        local token = toastToken
        toasting = true
        local displayMsg = trStatus(text)
        setProp(status, "Text", displayMsg)
        local charCount = utf8.len(displayMsg) or #displayMsg
        local width = math.clamp(charCount * 7 + 140, W0, 420)
        setPillWidth(width)
        task.delay(duration or 2.4, function()
            if toastToken ~= token then return end
            toasting = false
            setProp(status, "Text", trStatus(S.Status))
            setPillWidth(W0)
        end)
    end

    function Island.Celebrate(gain)
        if not holder.Visible or Window.Lite then return end
        local label = Text(holder, {
            AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, H0 + 4), Size = UDim2.fromOffset(160, 22),
            Font = Enum.Font.GothamBold, TextSize = 17, TextColor3 = Theme.AccentLight, TextXAlignment = Enum.TextXAlignment.Center,
            Text = "+" .. fmtCompact(gain), ZIndex = 35,
        })
        Library.Tween(label, { Position = UDim2.new(0.5, 0, 0, H0 + 36), TextTransparency = 1 }, 1, Enum.EasingStyle.Quint, Enum.EasingDirection.Out, "float")
        task.delay(1.05, function() label:Destroy() end)
    end

    function Island.Refresh()
        local color = STATE_COLORS[S.State] or STATE_COLORS.Idle
        setProp(dot, "BackgroundColor3", color)
        if not toasting then setProp(status, "Text", trStatus(S.Status)) end
        local earnedValue = tonumber(S.Earned) or 0
        setProp(earned, "Text", (earnedValue >= 0 and "+" or "-") .. fmtCompact(math.abs(earnedValue)))
        setProp(toggleButton, "Text", Get("AutoBounty") == true and tr("Stop Auto Bounty") or tr("Start Auto Bounty"))
        setProp(openMenuButton, "Text", tr("Open menu"))
        if not expanded then return end
        if S.Target then
            local hp = S.TargetHP and (math.floor(S.TargetHP * 100) .. "%") or ""
            local dist = S.TargetDist and (math.floor(S.TargetDist) .. " studs") or ""
            setProp(target, "Text", tr("Target") .. "  " .. tostring(S.Target) .. ((hp ~= "" or dist ~= "") and ("  ·  " .. hp .. (hp ~= "" and dist ~= "" and "  ·  " or "") .. dist) or ""))
            setProp(target, "TextColor3", Theme.Text)
            setProp(hpFill, "Size", UDim2.fromScale(math.clamp(S.TargetHP or 0, 0, 1), 1))
        else
            setProp(target, "Text", tr("No target"))
            setProp(target, "TextColor3", Theme.SubText)
            setProp(hpFill, "Size", UDim2.fromScale(0, 1))
        end
        local accent = toHex(Theme.AccentLight)
        setProp(line1, "Text", string.format('%s <font color="%s">%s</font>   ·   %s <font color="%s">%s</font>',
            "Bounty", accent, S.Bounty and fmtNum(S.Bounty) or "-", tr("All servers"), accent, fmtCompact(S.TotalEarned)))
        setProp(line2, "Text", string.format('%s <font color="%s">%s</font>   ·   %s <font color="%s">%s</font>   ·   %s',
            tr("Per hour"), accent, fmtCompact(S.PerHour or 0), tr("Kills"), accent, fmtNum(S.KillCount or 0), fmtTime(S.RuntimeValue or 0)))
    end

    Island.Holder = holder
    function Island.SetVisible(visible) holder.Visible = visible ~= false end
end

----------------------------------------------------------------------
-- TAB 4: SYSTEM
----------------------------------------------------------------------
local islandAuto = Get("UI_IslandAuto") ~= false
local SystemTab = Window:AddTab({ Name = "System", Desc = "Interface, config, webhook and credits", Icon = "settings" })
do
    local section = SystemTab:AddSection({ Name = "Interface & Theme", Desc = "Look and behaviour of the menu", Icon = "sliders-horizontal" })
    Dropdown(section, "Language", "Language", { "English", "Tiếng Việt" }, "Switch between English and Vietnamese", function(value)
        return normalizeLang(value)
    end, function(selected)
        if UI.SetLanguage then UI.SetLanguage(selected, true) end
    end)
    Dropdown(section, "Theme", "Theme", { "Violet", "Ember", "Ocean" }, "Applies after re-executing the script", function(value)
        value = tostring(value or "")
        return Library.Themes[value] and value or "Violet"
    end)
    do
        local scaleSlider = section:AddSlider({
            Name = "UI Scale (%)",
            Desc = "Resize the menu, floating button and island",
            Min = 50,
            Max = 130,
            Step = 5,
            Suffix = "%",
            Default = initialScale,
            Callback = function(value)
                if Window and Window.SetUserScale then Window.SetUserScale(value) end
                if Island and Island.SetUserScale then Island.SetUserScale(value) end
                SetDebounced("UI_Scale", value)
            end,
        })
        Register("UI_Scale", scaleSlider, function(value)
            if Window and Window.SetUserScale then Window.SetUserScale(value) end
            if Island and Island.SetUserScale then Island.SetUserScale(value) end
        end)
    end
    Toggle(section, "UI_Island", "Dynamic island", "Status pill at the top of the screen", false, function(value)
        Island.SetVisible(value == true)
    end)
    Toggle(section, "UI_IslandAuto", "Island toasts", "Pop status changes on the island", false, function(value)
        islandAuto = value == true
    end)
    Toggle(section, "UI_Anim", "Animations", "Off = instant, max fps", false, function(value)
        Window.SetLite(value ~= true or Get("UltraFixLag") == true)
    end)
    Toggle(section, "UI_Orb", "Floating button", "Keep the toggle button visible while the menu is open", false, function(value)
        orbWanted = value == true
        Window.SetOrbVisible(orbWanted or not Window.IsVisible())
    end)
    section:AddLabel("Left Ctrl hides / shows the menu. Drag the island anywhere, or tap it to expand.")

    local config = SystemTab:AddSection({ Name = "Config Management", Desc = "Per-account settings in AutoBountyMain", Icon = "server" })
    config:AddLabel("All settings are saved automatically after every change.")
    Button(config, "SaveConfig", "Save Config")
    Button(config, "LoadConfig", "Load Config")
    Button(config, "ExportConfig", "Export Config to Clipboard", "Copies getgenv().Config = {...}")
    Button(config, "DeleteConfig", "Delete Config")
    Button(config, "ResetAllServerTotals", "Reset All-Server Earned Totals")

    local hook = SystemTab:AddSection({ Name = "Discord Webhook", Desc = "Server summary after each hop", Icon = "message-circle" })
    Toggle(hook, "WebhookEnabled", "Enable server summaries")
    local urlInput = hook:AddInput({
        Name = "Webhook URL", Placeholder = "Paste your Discord webhook URL",
        Default = tostring(Get("WebhookUrl") or ""),
        Callback = function(text) if not building then Set("WebhookUrl", text) end end,
    })
    Register("WebhookUrl", urlInput, nil, function(value) return value ~= nil and tostring(value) or "" end)
    Toggle(hook, "HideWebhookUsername", "Hide username in webhook", "Replaces your Roblox username with Hidden")

    local credits = SystemTab:AddSection({ Name = "Credits", Desc = "SylPhin Auto Bounty", Icon = "user" })
    credits:AddLabel("Made by " .. CREDIT_NAME .. "  ·  UI powered by SylPhinUI")
    CopyButton(credits, "Copy Discord", CREDIT_DISCORD, CREDIT_DISCORD)
end

----------------------------------------------------------------------
-- LIVE REFRESH (called by the backend telemetry, writes only changes)
----------------------------------------------------------------------
local lastBounty
function UI._refresh()
    local color = STATE_COLORS[S.State] or STATE_COLORS.Idle
    local runtime = tonumber(S.Runtime) or 0
    local totalEarned = tonumber(S.TotalEarned) or 0
    local earnedRuntime = math.max(runtime - (tonumber(S.TotalRuntimeBase) or 0), 0)
    S.PerHour = earnedRuntime > 30 and (totalEarned / earnedRuntime * 3600) or 0
    S.RuntimeValue = runtime

    local bounty = tonumber(S.Bounty)
    if bounty then
        if lastBounty and bounty > lastBounty then Island.Celebrate(bounty - lastBounty) end
        lastBounty = bounty
    end

    if Live.StateText then
        setProp(Live.StateText, "Text", trState(S.State))
        setProp(Live.StateText, "TextColor3", color)
        setProp(Live.StateDot, "BackgroundColor3", color)
        setProp(Live.Status, "Text", trStatus(S.Status))
        setProp(Live.Runtime, "Text", fmtTime(runtime))
        if S.Target then
            setProp(Live.Target, "Text", tr("Target") .. "  " .. tostring(S.Target))
            setProp(Live.Target, "TextColor3", Theme.Text)
            local info = {}
            if S.TargetHP then info[#info + 1] = math.floor(S.TargetHP * 100) .. "%" end
            if S.TargetDist then info[#info + 1] = math.floor(S.TargetDist) .. " studs" end
            setProp(Live.TargetInfo, "Text", table.concat(info, "  ·  "))
            setProp(Live.HPFill, "Size", UDim2.fromScale(math.clamp(S.TargetHP or 0, 0, 1), 1))
        else
            setProp(Live.Target, "Text", tr("No target"))
            setProp(Live.Target, "TextColor3", Theme.SubText)
            setProp(Live.TargetInfo, "Text", "")
            setProp(Live.HPFill, "Size", UDim2.fromScale(0, 1))
        end
        local earnedValue = tonumber(S.Earned) or 0
        setProp(Live.Tiles["Bounty"], "Text", bounty and fmtNum(bounty) or "-")
        setProp(Live.Tiles["This server"], "Text", (earnedValue >= 0 and "+" or "-") .. fmtNum(math.abs(earnedValue)))
        setProp(Live.Tiles["All servers"], "Text", fmtNum(totalEarned))
        setProp(Live.Tiles["Per hour"], "Text", fmtCompact(S.PerHour) .. "/h")
        setProp(Live.Tiles["Kills"], "Text", fmtNum(tonumber(S.KillCount) or 0))
        setProp(Live.Tiles["Players"], "Text", tostring(S.Players or #Players:GetPlayers()) .. "/12")

        local stay, limit = tonumber(S.Stay), tonumber(S.StayLimit)
        if stay and limit and limit > 0 then
            setProp(Live.StayTrack, "Visible", true)
            setProp(Live.StayText, "Text", tr("Server stay") .. "  " .. fmtTime(stay) .. "  /  " .. fmtTime(limit))
            setProp(Live.StayFill, "Size", UDim2.fromScale(math.clamp(stay / limit, 0, 1), 1))
        else
            setProp(Live.StayTrack, "Visible", false)
            setProp(Live.StayText, "Text", tr("Server stay") .. "  " .. (stay and fmtTime(stay) or "-"))
        end

        local recent = type(S.RecentKills) == "table" and S.RecentKills or {}
        local parts = {}
        for index = 1, math.min(#recent, 5) do
            local kill = recent[index]
            parts[#parts + 1] = string.format('%s <font color="%s">+%s</font>', escapeRich(kill.Name or tr("Unknown")),
                toHex(Theme.AccentLight), fmtCompact(tonumber(kill.Reward) or 0) .. (kill.Kind == "Honor" and " H" or ""))
        end
        setProp(Live.Recent, "Text", tr("Recent kills: ") .. (#parts > 0 and table.concat(parts, "  ·  ") or "-"))
    end
    Island.Refresh()
end

----------------------------------------------------------------------
-- PUBLIC API
----------------------------------------------------------------------
function UI.Notify(text, duration)
    text = trStatus(text)
    pcall(Window.Notify, { Title = "SylPhin", Content = text, Duration = duration or 3 })
    if islandAuto then Island.Flash(text, duration) end
end

function UI.SetStatus(state, status)
    if STATE_COLORS[state] == nil then
        status = status or tostring(state)
        state = S.State
    end
    status = tostring(status or state)
    if state == S.State and status == S.Status then return end
    local stateChanged = state ~= S.State
    S.State, S.Status = state, status
    if islandAuto and stateChanged then Island.Flash(status, 2.4) end
    UI._refresh()
end

function UI.SetTarget(name, hp, distance, angle)
    S.Target, S.TargetHP, S.TargetDist, S.TargetAngle = name, hp, distance, angle
end

function UI.SetStats(stats)
    if type(stats) ~= "table" then return end
    for key, value in pairs(stats) do S[key] = value end
    UI._refresh()
end

local lastRosterText, lastRosterData
function UI.SetPlayers(roster)
    if not PlayersView.List then return end
    roster = type(roster) == "table" and roster or {}
    lastRosterData = roster
    local lines = {}
    local colors = {
        ATTACKING = toHex(Theme.Accent), ELIGIBLE = "#6EE7A0", ["IN RAID"] = "#FCD34D",
        ["TEMP SKIP"] = "#60A5FA", ["LOCKED OUT"] = "#F87171",
    }
    for _, entry in ipairs(roster) do
        local reason = entry.IsTarget and "ATTACKING" or tostring(entry.Reason or (entry.Eligible and "ELIGIBLE" or "SKIPPED"))
        local color = colors[reason] or toHex(Theme.Muted)
        local reasonText = trReason(reason)
        local name = escapeRich(entry.DisplayName or entry.Name or "?")
        local user = entry.Name and entry.DisplayName and entry.Name ~= entry.DisplayName and (' <font color="' .. toHex(Theme.Muted) .. '">@' .. escapeRich(entry.Name) .. "</font>") or ""
        lines[#lines + 1] = string.format('<font color="%s">●</font>  %s%s  <font color="%s"><b>%s</b></font>', color, name, user, color, escapeRich(reasonText))
    end
    local text = #lines > 0 and table.concat(lines, "\n") or tr("No other players")
    local countText = tostring(#roster) .. " " .. (isVi() and "NGƯỜI CHƠI" or "PLAYERS")
    if text ~= lastRosterText or PlayersView.Count.Text ~= countText then
        lastRosterText = text
        PlayersView.List.Text = text
        PlayersView.Count.Text = countText
    end
end
function UI.RefreshPlayers()
    lastRosterText = nil
    if lastRosterData then
        UI.SetPlayers(lastRosterData)
    elseif PlayersView.List then
        PlayersView.Count.Text = isVi() and "0 NGƯỜI CHƠI" or "0 PLAYERS"
        PlayersView.List.Text = tr("Waiting for players...")
    end
end

function UI.SetLanguage(language, showToast)
    local normalized = normalizeLang(language)
    local changed = currentLang ~= normalized or Window.Language ~= normalized
    currentLang = normalized
    if Window.Language ~= normalized then
        pcall(Window.SetLanguage, normalized)
    end
    local langDropdown = UI.Elements.Language
    if langDropdown and langDropdown.Get and langDropdown.Get() ~= normalized then
        pcall(langDropdown.Set, normalized)
    end
    if Live.TileCaptions then
        local map = TILE_HEADERS[normalized] or TILE_HEADERS.English
        for key, label in pairs(Live.TileCaptions) do
            setProp(label, "Text", map[key] or string.upper(key))
        end
    end
    if UI.Elements.SkillComboList and UI.Elements.SkillComboList.Refresh then
        pcall(UI.Elements.SkillComboList.Refresh)
    end
    if RenderSaver and RenderSaver.RefreshLanguage then
        pcall(RenderSaver.RefreshLanguage)
    end
    UI.RefreshPlayers()
    UI._refresh()
    if showToast and changed and not building then
        UI.Notify(normalized == "Tiếng Việt" and "Đã chuyển ngôn ngữ sang Tiếng Việt" or "Switched language to English", 2)
    end
end

function UI.SetOpen(open) pcall(Window.SetVisible, open ~= false) end
function UI.SetScale(percent)
    percent = math.clamp(tonumber(percent) or 100, 50, 130)
    if Window and Window.SetUserScale then pcall(Window.SetUserScale, percent) end
    if Island and Island.SetUserScale then pcall(Island.SetUserScale, percent) end
end
function UI.SetLocked(flag, locked) local e = UI.Elements[flag]; if e and e.SetLocked then e.SetLocked(locked) end end
function UI.SetTitle(flag, text) local e = UI.Elements[flag]; if e and e.SetTitle then e.SetTitle(text) end end
function UI.SetMin(flag, n) local e = UI.Elements[flag]; if e and e.SetMin then e.SetMin(n) end end
function UI.SetTheme() end -- themes are picked at start-up (System > Theme)

function UI.Destroy(keepBackend)
    pcall(Window.Destroy, keepBackend == true)
    if genv.SylPhinUI == UI then genv.SylPhinUI = nil end
end

----------------------------------------------------------------------
-- START
----------------------------------------------------------------------
building = false
genv.SylPhinUI = UI

-- apply interface flags that have a local effect
Island.SetVisible(Get("UI_Island") ~= false)
Window.SetLite(Get("UI_Anim") == false or Get("UltraFixLag") == true)
UI.SetRenderSaver(Get("Disable3DRender") == true)
-- cross-control locks reflect the loaded settings
if Get("GravityF") == true then UI.SetLocked("HoldWeapon", true) end
if Get("BypassTweenSpeed") == true then UI.SetLocked("CustomTweenSpeed", true) end

if startMinimized then
    Window.SetVisible(false)
else
    Window.SetOrbVisible(orbWanted)
end
UI.SetLanguage(currentLang, false)
UI._refresh()

return UI

    ]====])
    if uiChunk then
        local uiOk, uiError = pcall(uiChunk)
        if uiOk and RefreshSylPhinUI then RefreshSylPhinUI() end
        if not uiOk then warn("SylPhin UI failed to initialize: " .. tostring(uiError)) end
    end
    if type(uiEnv) == "table" then uiEnv.SylPhinUIInitializing = nil end
    if SaveConfig then SaveConfig(true) end
end)
