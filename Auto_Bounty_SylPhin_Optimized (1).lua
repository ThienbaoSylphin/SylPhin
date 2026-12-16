----- SylPhin (Optimized Edition)
while true do
    task.wait(0.1)
    local plrs = game:IsLoaded() and game:GetService("Players") or nil
    local lp = plrs and plrs.LocalPlayer or nil
    if not (lp and lp:FindFirstChild("DataLoaded")) then
        continue
    end
    break
end
task.wait(0.35)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local VirtualInputManager = game:GetService("VirtualInputManager")
local VirtualUser = game:GetService("VirtualUser")

local LocalPlayer = Players.LocalPlayer

-- Chống chạy trùng trong cùng 1 server nhưng vẫn cho phép re-execute mượt khi sang server/Sea mới
do
    local currentJob = tostring(game.JobId or "")
    if LocalPlayer:GetAttribute("_SylPhinActive") == true then
        return
    end
    if _SylPhinLoader and currentJob ~= "" and _SylPhinLoadedJob == currentJob then
        return
    end
    if getgenv then
        local env = getgenv()
        if env.AutoBountyMainLoaded and env.AutoBountyMainReady and currentJob ~= "" and env.AutoBountyLoadedJob == currentJob then
            return
        end
        env.AutoBountyMainLoaded = true
        env.AutoBountyLoadedJob = currentJob
    end
    _SylPhinLoader = true
    _SylPhinLoadedJob = currentJob
    pcall(function()
        LocalPlayer:SetAttribute("_SylPhinActive", true)
    end)
end

local CommF = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("CommF_")
local CommE = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("CommE")
local Net = ReplicatedStorage:WaitForChild("Modules"):WaitForChild("Net")

local LastCaughtError = nil

local function SafeCall(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then
        LastCaughtError = tostring(err)
    end
    return ok, err
end

local SaveConfig
local ConfigExport = {}
local ConfigLoading = true

local InjectedConfig = (function()
    local env = getgenv and getgenv()
    local cfg = env and env.Config
    if type(cfg) ~= "table" then return nil end
    return cfg
end)()

local SyncFPSBoost = nil
local SyncOptionalVisualLoops = nil
local RebuildTargetFilterCaches = nil
local ApplyPlayerRange = nil
local ApplyBountyRange = nil

local Settings = {
    AutoBounty = false,
    WebhookEnabled = true,
    WebhookUrl = "",
    MeleeSkills = { "Z", "X", "C" },
    SwordSkills = { "Z", "X" },
    FruitSkills = { "X" },
    GunSkills = { "Z", "X" },
    V4Only = { Melee = false, Sword = false, ["Blox Fruit"] = false, Gun = false },
    FPSBoost = true,
    AutoPortal = true,
    Language = "English",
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
    AutoHaki = true,
    AutoKen = true,
    AutoV3 = true,
    AutoV4 = true,
    SkipRaceV4 = true,
    SkipFruits = {},
    SkipRace = {},
    DodgeSkills = {},
    AutoSoru = false,
    GravityTP = true,
    AutoEnablePVP = true,
    AutoFlee = false,
    AutoFleeHP = 30,
    AutoFleeRecoverHP = 75,
    ESP = false,
    ESP_AimLine = true,
    ESP_ShowName = true,
    ESP_ShowLevel = true,
    ESP_ShowHealth = true,
    ESP_ShowDistance = true,
    ESP_ShowPVP = true,
    ESP_FontSize = 16,
    LockTime = 45,
    HoldWeapon = "Melee",
    ServerRegion = "Singapore",
    HopPlayerRange = "5-11",
    HopBountyRange = "> 3M",
    AutoLoadConfig = true,
    AutoSaveConfig = true,
    SelectTeam = "Pirates",
    SpectateTarget = false,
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
    FastAttackPlayers = true,
    AutoRandomFruit = true,
    AutoStoreFruit = true
}

local function IsSkippedConfigKey(key)
    return INTERNAL_CONFIG_KEYS[key] or OBSOLETE_CONFIG_KEYS[key]
end

-- Giữ nguyên độ chính xác số thực (ví dụ 0.35s) thay vì ép làm tròn về bội 0.1
local function SanitizeHoldDuration(value)
    local n = tonumber(value)
    if not n then return nil end
    return math.clamp(n, 0.03, 2.5)
end

local function ApplyConfigTable(data)
    if type(data) ~= "table" then return false end
    for key, value in pairs(data) do
        if key ~= "Hold" and key ~= "V4Only" and not IsSkippedConfigKey(key) then
            Settings[key] = value
        end
    end
    if type(data.V4Only) == "table" then
        for tip in pairs(Settings.V4Only) do
            if type(data.V4Only[tip]) == "boolean" then
                Settings.V4Only[tip] = data.V4Only[tip]
            end
        end
    end
    if type(data.Hold) == "table" then
        for weaponTip, holds in pairs(data.Hold) do
            if type(holds) == "table" and Settings.Hold[weaponTip] then
                for key, value in pairs(holds) do
                    if Settings.Hold[weaponTip][key] ~= nil then
                        local cleanHold = SanitizeHoldDuration(value)
                        if cleanHold then
                            Settings.Hold[weaponTip][key] = cleanHold
                        end
                    end
                end
            end
        end
    end
    Settings.Language = tostring(Settings.Language or "English")
    if ApplyPlayerRange then ApplyPlayerRange(Settings.HopPlayerRange) end
    if ApplyBountyRange then ApplyBountyRange(Settings.HopBountyRange) end
    if RebuildTargetFilterCaches then RebuildTargetFilterCaches() end
    if SyncOptionalVisualLoops then SyncOptionalVisualLoops() end
    return true
end

ApplyConfigTable(InjectedConfig)

-- Runtime config bridge: đồng bộ hoàn toàn với ApplyConfigTable (giữ chuẩn Hold 0.35s và bộ lọc Hop)
task.spawn(function()
    local lastRangeStr = Settings.HopPlayerRange
    local lastBountyStr = Settings.HopBountyRange
    while true do
        task.wait(1.0)
        local env = getgenv and getgenv()
        local cfg = env and env.Config
        if type(cfg) == "table" then
            for key, value in pairs(cfg) do
                if key ~= "Hold" and key ~= "V4Only" and not IsSkippedConfigKey(key) then
                    if Settings[key] ~= nil and type(Settings[key]) == type(value) then
                        Settings[key] = value
                    end
                end
            end
            if type(cfg.Hold) == "table" then
                for weapon, keys in pairs(cfg.Hold) do
                    if type(keys) == "table" and Settings.Hold[weapon] then
                        for key, value in pairs(keys) do
                            if Settings.Hold[weapon][key] ~= nil then
                                local cleanHold = SanitizeHoldDuration(value)
                                if cleanHold then
                                    Settings.Hold[weapon][key] = cleanHold
                                end
                            end
                        end
                    end
                end
            end
            if type(cfg.V4Only) == "table" then
                for weapon, value in pairs(cfg.V4Only) do
                    if Settings.V4Only[weapon] ~= nil and type(value) == "boolean" then
                        Settings.V4Only[weapon] = value
                    end
                end
            end
            if Settings.HopPlayerRange ~= lastRangeStr and ApplyPlayerRange then
                lastRangeStr = Settings.HopPlayerRange
                ApplyPlayerRange(lastRangeStr)
            end
            if Settings.HopBountyRange ~= lastBountyStr and ApplyBountyRange then
                lastBountyStr = Settings.HopBountyRange
                ApplyBountyRange(lastBountyStr)
            end
        end
        if RebuildTargetFilterCaches then RebuildTargetFilterCaches() end
        if SyncFPSBoost then SyncFPSBoost() end
        if SyncOptionalVisualLoops then SyncOptionalVisualLoops() end
    end
end)

local TeamConfigReady = false

local function ApplyTeam(team)
    if not TeamConfigReady or not team or team == "" then return end
    local cur = LocalPlayer.Team
    if cur and cur.Name == team then return end
    pcall(function() CommF:InvokeServer("SetTeam", team) end)
end

do
    task.spawn(function()
        local configWait = tick() + 30
        while not TeamConfigReady and tick() < configWait do
            task.wait(0.05)
        end
        TeamConfigReady = true

        local deadline = tick() + 20
        local nextTry = 0
        while tick() < deadline do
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

-- ═══════════════════════════════════════════════════════════════
-- BIẾN TRẠNG THÁI TOÀN CỤC (ĐÃ FIX SCOPE LastSkillCastTime & TempSkipUntil)
-- ═══════════════════════════════════════════════════════════════
local CurrentTarget = nil
local CurrentTargetRoot = nil
local ChaseActive = false
local ChaseConnection = nil
local ActiveTween = nil
local Random = Random.new()

local TargetLockStart = 0
local TargetInvalidSince = nil
local TempSkipUntil = {} -- Thống nhất chỉ dùng UserId (number) làm key để không giữ tham chiếu Player
local OffsetAngle = Random:NextNumber(0, math.pi * 2)
local NextOffsetRefresh = 0
local FleeActive = false
local FleeGraceUntil = 0
local SoruLastTime = 0

local NextTargetSwitch = 0
local TargetLostTime = 0
local LastScanTime = 0

local WeaponLockUntil = 0
local SkillHolding = false
local SkillLoopThread = nil
local LastSkillCastTime = 0 -- Khai báo sớm trước RandomOffset() để thu hẹp bán kính áp sát chuẩn xác
local TARGET_SKIP_TIME = 30

local function GetSkipKey(plr)
    if type(plr) == "number" then return plr end
    local uid = plr and plr.UserId
    if type(uid) == "number" and uid ~= 0 then
        return uid
    end
    return nil
end

local function PurgeExpiredSkips(now)
    now = now or tick()
    for uid, expiry in pairs(TempSkipUntil) do
        if type(uid) ~= "number" or type(expiry) ~= "number" or now >= expiry then
            TempSkipUntil[uid] = nil
        end
    end
end

local function MarkTempSkip(plr, duration)
    local key = GetSkipKey(plr)
    if key then
        TempSkipUntil[key] = tick() + (tonumber(duration) or TARGET_SKIP_TIME)
    end
end

local function IsTempSkipped(plr, now)
    local key = GetSkipKey(plr)
    if not key then return false end
    local expiry = TempSkipUntil[key]
    if not expiry then return false end
    if (now or tick()) >= expiry then
        TempSkipUntil[key] = nil
        return false
    end
    return true
end

-- Vẽ đường nối đỏ và vòng tròn chấm đỏ tới mục tiêu trong tầm 200 studs (ngắt hẳn RenderStepped khi tắt ESP)
local SyncAimVisualLoop = nil
do
    local okDraw, aimLine = pcall(Drawing.new, "Line")
    local okCircle, aimDot = pcall(Drawing.new, "Circle")
    if okDraw and aimLine and okCircle and aimDot then
        aimLine.Thickness = 2
        aimLine.Color = Color3.fromRGB(255, 45, 45)
        aimLine.Transparency = 1
        aimLine.Visible = false

        aimDot.Radius = 5
        aimDot.Filled = true
        aimDot.Color = Color3.fromRGB(255, 45, 45)
        aimDot.Transparency = 1
        aimDot.Visible = false

        local aimVisible = false
        local aimConn = nil
        local visualAccumulator = 0

        local function HideAimVisual()
            if not aimVisible then return end
            aimVisible = false
            aimLine.Visible = false
            aimDot.Visible = false
        end

        local function OnAimRenderStep(dt)
            if not Settings.ESP or Settings.ESP_AimLine == false or not Settings.AutoBounty then
                HideAimVisual()
                visualAccumulator = 0
                if aimConn then
                    aimConn:Disconnect()
                    aimConn = nil
                end
                return
            end

            visualAccumulator += dt
            if visualAccumulator < (1 / 15) then return end
            visualAccumulator %= (1 / 15)

            local target = CurrentTarget
            local targetRoot = CurrentTargetRoot
            local myChar = LocalPlayer.Character
            local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")
            local cam = Workspace.CurrentCamera

            if not (target and target ~= LocalPlayer and targetRoot and targetRoot.Parent and myRoot and cam) then
                HideAimVisual()
                return
            end

            local targetChar = target.Character
            local targetHum = targetChar and targetChar:FindFirstChildOfClass("Humanoid")
            if not targetHum or targetHum.Health <= 0 then
                HideAimVisual()
                return
            end

            local delta = targetRoot.Position - myRoot.Position
            if delta:Dot(delta) > 40000 then
                HideAimVisual()
                return
            end

            local myScreen, myOnScreen = cam:WorldToViewportPoint(myRoot.Position)
            local tgScreen, tgOnScreen = cam:WorldToViewportPoint(targetRoot.Position)

            if myOnScreen and tgOnScreen and myScreen.Z > 0 and tgScreen.Z > 0 then
                aimLine.From = Vector2.new(myScreen.X, myScreen.Y)
                aimLine.To = Vector2.new(tgScreen.X, tgScreen.Y)
                aimDot.Position = Vector2.new(tgScreen.X, tgScreen.Y)
                if not aimVisible then
                    aimVisible = true
                    aimLine.Visible = true
                    aimDot.Visible = true
                end
            else
                HideAimVisual()
            end
        end

        SyncAimVisualLoop = function()
            local wanted = Settings.ESP == true and Settings.ESP_AimLine ~= false and Settings.AutoBounty == true
            if wanted and not aimConn then
                visualAccumulator = 0
                aimConn = RunService.RenderStepped:Connect(OnAimRenderStep)
            elseif not wanted and aimConn then
                aimConn:Disconnect()
                aimConn = nil
                visualAccumulator = 0
                HideAimVisual()
            end
        end
        SyncAimVisualLoop()
    end
end

-- Smooth native spectate: follow the active combat target and disconnect Heartbeat completely when disabled.
local SyncSpectateLoop = nil
do
    local LastCameraSubject = nil
    local SpectateConn = nil
    local lastSpectateUpdate = 0

    local function UpdateCombatCamera()
        local camera = Workspace.CurrentCamera
        if not camera then return end

        local targetHumanoid = nil
        if Settings.AutoBounty and Settings.SpectateTarget and CurrentTarget and CurrentTarget ~= LocalPlayer then
            local character = CurrentTarget.Character
            local humanoid = character and character:FindFirstChildOfClass("Humanoid")
            local root = character and character:FindFirstChild("HumanoidRootPart")
            if humanoid and root and humanoid.Health > 0 then
                targetHumanoid = humanoid
            end
        end

        if targetHumanoid then
            if LastCameraSubject ~= targetHumanoid or camera.CameraSubject ~= targetHumanoid then
                camera.CameraType = Enum.CameraType.Custom
                camera.CameraSubject = targetHumanoid
                LastCameraSubject = targetHumanoid
            end
        else
            local character = LocalPlayer.Character
            local humanoid = character and character:FindFirstChildOfClass("Humanoid")
            if humanoid and (LastCameraSubject ~= humanoid or camera.CameraSubject ~= humanoid) then
                camera.CameraType = Enum.CameraType.Custom
                camera.CameraSubject = humanoid
                LastCameraSubject = humanoid
            end
        end
    end

    local function OnSpectateHeartbeat()
        local spectateOn = Settings.AutoBounty == true and Settings.SpectateTarget == true
        if not spectateOn and not LastCameraSubject then
            if SpectateConn then
                SpectateConn:Disconnect()
                SpectateConn = nil
            end
            return
        end
        local now = os.clock()
        if now - lastSpectateUpdate < 0.1 then return end
        lastSpectateUpdate = now
        pcall(UpdateCombatCamera)
        if not spectateOn then
            LastCameraSubject = nil
            if SpectateConn then
                SpectateConn:Disconnect()
                SpectateConn = nil
            end
        end
    end

    SyncSpectateLoop = function()
        local wanted = (Settings.AutoBounty == true and Settings.SpectateTarget == true) or (LastCameraSubject ~= nil)
        if wanted and not SpectateConn then
            lastSpectateUpdate = 0
            SpectateConn = RunService.Heartbeat:Connect(OnSpectateHeartbeat)
        end
    end
    SyncSpectateLoop()

    LocalPlayer.CharacterAdded:Connect(function(character)
        local wasSpectating = LastCameraSubject ~= nil
        LastCameraSubject = nil
        if not wasSpectating then return end
        task.defer(function()
            local humanoid = character:WaitForChild("Humanoid", 5)
            if humanoid and (not Settings.AutoBounty or not Settings.SpectateTarget or not CurrentTarget) then
                local camera = Workspace.CurrentCamera
                if camera then
                    camera.CameraType = Enum.CameraType.Custom
                    camera.CameraSubject = humanoid
                end
            end
        end)
    end)
end

SyncOptionalVisualLoops = function()
    if SyncAimVisualLoop then SyncAimVisualLoop() end
    if SyncSpectateLoop then SyncSpectateLoop() end
end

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
        if not Settings.AutoBounty then return false end
        return self:Elapsed() >= self:Limit()
    end
}

-- ═══════════════════════════════════════════════════════════════
-- ULTRA VISUAL-ONLY FPS BOOST (ẨN SẠCH MESH CHIÊU, GIỮ 100% HITBOX, 0 LEAK)
-- Không hook ReplicatedStorage.Effect, không Destroy hay đổi Size/CFrame hitbox
-- ═══════════════════════════════════════════════════════════════
do
    local Boost = {
        Enabled = false,
        RunId = 0,
        Lighting = game:GetService("Lighting"),
        FlagName = "RemoteEventSingleInvocationSizeLimit",
        BudgetSec = 0.0012,
        Conns = {},
        CamOffsetConn = nil,
        CharAddedConn = nil
    }
    Stay.Performance = Boost

    -- 1. Tắt rung camera từ gốc (CameraShaker + Humanoid.CameraOffset có Disconnect sạch)
    do
        local ok, shaker = pcall(function()
            return require(ReplicatedStorage:WaitForChild("Util"):WaitForChild("CameraShaker"))
        end)
        if ok and type(shaker) == "table" then
            for _, fnName in ipairs({ "Shake", "ShakeOnce", "ShakeSustain", "StartShake" }) do
                local orig = shaker[fnName]
                if type(orig) == "function" then
                    shaker[fnName] = function(self, ...)
                        if Boost.Enabled then return end
                        return orig(self, ...)
                    end
                end
            end
        end
    end

    local function DisconnectCamOffset()
        if Boost.CamOffsetConn then
            Boost.CamOffsetConn:Disconnect()
            Boost.CamOffsetConn = nil
        end
    end

    local function BindCameraOffset(char)
        DisconnectCamOffset()
        if not Boost.Enabled or not char then return end
        local hum = char:FindFirstChildOfClass("Humanoid") or char:WaitForChild("Humanoid", 5)
        if not hum or not Boost.Enabled or char ~= LocalPlayer.Character then return end
        if hum.CameraOffset ~= Vector3.zero then
            hum.CameraOffset = Vector3.zero
        end
        Boost.CamOffsetConn = hum:GetPropertyChangedSignal("CameraOffset"):Connect(function()
            if Boost.Enabled and hum.Parent and hum.CameraOffset ~= Vector3.zero then
                hum.CameraOffset = Vector3.zero
            end
        end)
    end

    local ZERO_NUM_SEQ = NumberSequence.new(0)
    local FULL_TRANS_SEQ = NumberSequence.new(1)
    local ZERO_RANGE = NumberRange.new(0)
    local SMOOTH_PLASTIC = Enum.Material.SmoothPlastic
    local WATER_MATERIAL = Enum.Material.Water
    local FORCE_FIELD_MATERIAL = Enum.Material.ForceField

    local VFX_CLASSES = {
        ParticleEmitter = true,
        Trail = true,
        Beam = true,
        Fire = true,
        Smoke = true,
        Sparkles = true,
        Explosion = true,
        PointLight = true,
        SpotLight = true,
        SurfaceLight = true,
        Highlight = true,
        Sound = true
    }

    local PART_CLASSES = {
        Part = true,
        MeshPart = true,
        UnionOperation = true,
        WedgePart = true,
        CornerWedgePart = true,
        TrussPart = true,
        SpawnLocation = true,
        Seat = true,
        VehicleSeat = true,
        IntersectOperation = true,
        NegateOperation = true
    }

    local DECAL_CLASSES = {
        Decal = true,
        Texture = true
    }

    local MESH_CLASSES = {
        SpecialMesh = true,
        FileMesh = true
    }

    local FX_GUI_CLASSES = {
        BillboardGui = true,
        SurfaceGui = true
    }

    local ORIGIN_PROTECTED_NAMES = {
        SafeZones = true,
        VArenaDimension = true,
        Locations = true,
        EnemySpawns = true,
        PlayerSpawns = true
    }

    local WORKSPACE_ENTITY_NAMES = {
        Characters = true,
        Enemies = true,
        NPCs = true,
        Boats = true,
        SeaBeasts = true
    }

    local WORKSPACE_PROTECTED_NAMES = {
        RJRBountyTweenPart = true,
        ESP_Highlight = true,
        ChestModels = true
    }

    local TRACKED_CLASSES = {}
    for k in pairs(VFX_CLASSES) do TRACKED_CLASSES[k] = true end
    for k in pairs(PART_CLASSES) do TRACKED_CLASSES[k] = true end
    for k in pairs(DECAL_CLASSES) do TRACKED_CLASSES[k] = true end
    for k in pairs(MESH_CLASSES) do TRACKED_CLASSES[k] = true end
    for k in pairs(FX_GUI_CLASSES) do TRACKED_CLASSES[k] = true end

    local DeferredQueue = {}
    local DeferredScheduled = false
    local ActiveFXObjects = {}
    local ActiveFXExpire = {}
    local ActiveFXSeen = setmetatable({}, { __mode = "k" })
    local MAX_ACTIVE_FX = 64
    local ActiveFXCursor = 0

    local MapSubtree = setmetatable({}, { __mode = "k" })
    local TopEntitySet = setmetatable({}, { __mode = "k" })
    local TopFXBurstAt = setmetatable({}, { __mode = "k" })

    local function DisconnectSingleConn(c)
        c:Disconnect()
    end

    local function TrackBoostConn(conn)
        if conn then
            Boost.Conns[#Boost.Conns + 1] = conn
        end
        return conn
    end

    local function ClearBoostConns()
        for i = #Boost.Conns, 1, -1 do
            local c = Boost.Conns[i]
            if c then
                pcall(DisconnectSingleConn, c)
            end
            Boost.Conns[i] = nil
        end
        DisconnectCamOffset()
        if Boost.CharAddedConn then
            Boost.CharAddedConn:Disconnect()
            Boost.CharAddedConn = nil
        end
    end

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
        elseif cls == "Highlight" then
            if obj.Name ~= "ESP_Highlight" then
                obj.Enabled = false
                obj.FillTransparency = 1
                obj.OutlineTransparency = 1
            end
        elseif cls == "PointLight" or cls == "SpotLight" or cls == "SurfaceLight" then
            obj.Enabled = false
            obj.Brightness = 0
            obj.Range = 0
        elseif cls == "Sound" then
            obj.Volume = 0
            if obj.Playing then
                obj:Stop()
            end
        else
            obj.Enabled = false
        end
    end

    local function DisableVFX(obj)
        if obj.ClassName == "Highlight" and obj.Name == "ESP_Highlight" then return end
        pcall(DisableVFXInner, obj)
    end

    -- Chỉ tắt VFX hạt/đèn/âm thanh trên Entity & Map (KHÔNG đổi Material/TextureID/CastShadow hàng vạn Part gây rebuild FastCluster lag 1-4s)
    local function OptimizeEntityVisualInner(obj)
        local cls = obj.ClassName
        if VFX_CLASSES[cls] then
            if not (cls == "Highlight" and obj.Name == "ESP_Highlight") then
                DisableVFXInner(obj)
            end
        end
    end

    local function OptimizeEntityVisual(obj)
        if VFX_CLASSES[obj.ClassName] then
            pcall(OptimizeEntityVisualInner, obj)
        end
    end

    local function OptimizeMapVisualInner(obj)
        local cls = obj.ClassName
        if VFX_CLASSES[cls] then
            if not (cls == "Highlight" and obj.Name == "ESP_Highlight") then
                DisableVFXInner(obj)
            end
        end
    end

    local function OptimizeMapVisual(obj)
        if VFX_CLASSES[obj.ClassName] then
            pcall(OptimizeMapVisualInner, obj)
        end
    end

    -- Chỉ ẩn hiển thị (Transparency + LocalTransparencyModifier = 1), KHÔNG đổi Size/CFrame/CanTouch để giữ 100% hitbox
    local function HideSkillVisualInner(obj)
        local cls = obj.ClassName
        if PART_CLASSES[cls] then
            if obj.Name == "RJRBountyTweenPart" then return end
            if obj.Transparency == 1 and obj.LocalTransparencyModifier == 1 and not obj.CanCollide and not obj.CanQuery then
                return
            end
            if obj.CanCollide then obj.CanCollide = false end
            if obj.CanQuery then obj.CanQuery = false end
            if obj.CastShadow then obj.CastShadow = false end
            if obj.Reflectance ~= 0 then obj.Reflectance = 0 end
            if obj.LocalTransparencyModifier < 1 then
                obj.LocalTransparencyModifier = 1
            end
            if obj.Transparency < 1 then
                obj.Transparency = 1
            end
            if cls == "MeshPart" and obj.TextureID ~= "" then
                obj.TextureID = ""
            end
        elseif DECAL_CLASSES[cls] then
            if obj.Transparency < 1 then obj.Transparency = 1 end
            if obj.Texture ~= "" then obj.Texture = "" end
        elseif MESH_CLASSES[cls] then
            if obj.TextureId ~= "" then obj.TextureId = "" end
        elseif FX_GUI_CLASSES[cls] then
            if obj.Name ~= "AxiomTag" and obj.Enabled then
                obj.Enabled = false
            end
        elseif VFX_CLASSES[cls] then
            if not (cls == "Highlight" and obj.Name == "ESP_Highlight") then
                DisableVFXInner(obj)
            end
        end
    end

    local function EnqueueActiveFX(obj)
        if ActiveFXSeen[obj] then return end
        local cls = obj.ClassName
        if not (PART_CLASSES[cls] or DECAL_CLASSES[cls] or cls == "Beam" or cls == "Highlight" or FX_GUI_CLASSES[cls]) then
            return
        end
        ActiveFXSeen[obj] = true
        local slot = #ActiveFXObjects + 1
        if slot > MAX_ACTIVE_FX then
            ActiveFXCursor = (ActiveFXCursor % MAX_ACTIVE_FX) + 1
            slot = ActiveFXCursor
            local evicted = ActiveFXObjects[slot]
            if evicted then ActiveFXSeen[evicted] = nil end
        end
        ActiveFXObjects[slot] = obj
        ActiveFXExpire[slot] = os.clock() + 0.5
    end

    local function FlushDeferredQueue()
        DeferredScheduled = false
        if not Boost.Enabled then
            table.clear(DeferredQueue)
            return
        end
        for i = 1, #DeferredQueue do
            local obj = DeferredQueue[i]
            DeferredQueue[i] = nil
            if obj and obj.Parent then
                pcall(HideSkillVisualInner, obj)
            end
        end
    end

    local function HideSkillVisual(obj, trackDelayed)
        pcall(HideSkillVisualInner, obj)
        if trackDelayed then
            DeferredQueue[#DeferredQueue + 1] = obj
            if not DeferredScheduled then
                DeferredScheduled = true
                task.defer(FlushDeferredQueue)
            end
            EnqueueActiveFX(obj)
        end
    end

    local BoundPostEffects = setmetatable({}, { __mode = "k" })

    local function ClearAtmosphereInner(obj)
        obj.Density = 0
        obj.Haze = 0
        obj.Glare = 0
    end

    local function DisableSkyExtrasInner(obj)
        obj.CelestialBodiesShown = false
        obj.StarCount = 0
    end

    local function DisableEnabledPropInner(obj)
        obj.Enabled = false
    end

    local function ProcessLightingChild(obj)
        if not obj then return end
        local cls = obj.ClassName
        if cls == "Atmosphere" then
            pcall(ClearAtmosphereInner, obj)
        elseif cls == "Clouds" then
            pcall(DisableEnabledPropInner, obj)
        elseif cls == "Sky" then
            pcall(DisableSkyExtrasInner, obj)
        elseif obj:IsA("PostEffect") then
            -- Giữ lại Lighting.Blur làm fallback cho AutoKen
            if cls == "BlurEffect" and obj.Name == "Blur" then return end
            pcall(DisableEnabledPropInner, obj)
            if not BoundPostEffects[obj] then
                local propConn
                local destroyConn
                propConn = TrackBoostConn(obj:GetPropertyChangedSignal("Enabled"):Connect(function()
                    if Boost.Enabled and obj.Parent and obj.Enabled then
                        obj.Enabled = false
                    end
                end))
                destroyConn = TrackBoostConn(obj.Destroying:Connect(function()
                    BoundPostEffects[obj] = nil
                    if propConn then propConn:Disconnect() end
                    if destroyConn then destroyConn:Disconnect() end
                end))
                BoundPostEffects[obj] = propConn
            end
        end
    end

    local Cache = {}
    local function RefreshCache()
        Cache.Map = Workspace:FindFirstChild("Map")
        if Cache.Map then
            MapSubtree[Cache.Map] = true
        end
        Cache.Origin = Workspace:FindFirstChild("_WorldOrigin")
        Cache.Characters = Workspace:FindFirstChild("Characters")
        Cache.Enemies = Workspace:FindFirstChild("Enemies")
        Cache.NPCs = Workspace:FindFirstChild("NPCs")
        Cache.Boats = Workspace:FindFirstChild("Boats")
        Cache.SeaBeasts = Workspace:FindFirstChild("SeaBeasts")
        Cache.Cam = Workspace.CurrentCamera
    end

    -- Phân loại vùng O(1) nhờ cache cây Map & burst cache cho FX Model nhiều Part
    local function ClassifyZone(obj)
        local p = obj.Parent
        if not p then return "protected" end
        if MapSubtree[p] then
            return "map"
        end

        local map = Cache.Map
        if not map or not map.Parent then
            map = Workspace:FindFirstChild("Map")
            Cache.Map = map
            if map then MapSubtree[map] = true end
        end
        local origin = Cache.Origin
        if not origin or not origin.Parent then
            origin = Workspace:FindFirstChild("_WorldOrigin")
            Cache.Origin = origin
        end
        local cam = Workspace.CurrentCamera

        local top = obj
        while p and p ~= Workspace do
            if p == map or MapSubtree[p] then
                MapSubtree[top] = true
                return "map"
            end
            if p == origin then
                if ORIGIN_PROTECTED_NAMES[top.Name] then
                    return "protected"
                end
                return "fx"
            end
            if p == cam then return "fx" end
            if WORKSPACE_ENTITY_NAMES[p.Name] and p.Parent == Workspace then
                return "entity"
            end
            top = p
            p = p.Parent
        end

        if p ~= Workspace then
            return "protected"
        end
        if top == map then
            MapSubtree[top] = true
            return "map"
        end
        if top == origin then return "protected" end
        if top == cam then return "fx" end

        if TopEntitySet[top] then
            return "entity"
        end

        local topName = top.Name
        if WORKSPACE_ENTITY_NAMES[topName] then
            TopEntitySet[top] = true
            return "entity"
        end
        if WORKSPACE_PROTECTED_NAMES[topName] then return "protected" end

        local topCls = top.ClassName
        if topCls == "Terrain" or topCls == "Tool" or top:IsA("Tool") then
            return "protected"
        end
        if topName:find("Fruit", 1, true) or topName:find("Chest", 1, true) then
            return "protected"
        end
        if topCls == "Model" then
            local now = os.clock()
            local burstAt = TopFXBurstAt[top]
            if burstAt and (now - burstAt) < 0.05 then
                return "fx"
            end
            if top == LocalPlayer.Character or Players:GetPlayerFromCharacter(top) then
                TopEntitySet[top] = true
                return "entity"
            end
            if top:FindFirstChildOfClass("Humanoid")
                or top:FindFirstChildOfClass("VehicleSeat")
                or top:FindFirstChildOfClass("Seat") then
                TopEntitySet[top] = true
                return "entity"
            end
            TopFXBurstAt[top] = now
        end
        return "fx"
    end

    local function SweepLighting(lighting)
        for _, obj in ipairs(lighting:GetChildren()) do
            ProcessLightingChild(obj)
            for _, sub in ipairs(obj:GetChildren()) do
                ProcessLightingChild(sub)
            end
        end
    end

    -- Duyệt cây từng bước bằng GetChildren() với ngân sách siêu nhỏ 0.45ms/frame (tránh hoàn toàn GetDescendants() hàng vạn phần tử gây khựng 1-4s khi mới execute)
    local function WalkTreeBudgeted(self, runId, root, budget, t0, onNode, skipChildPred)
        if not root or not root.Parent then return t0 end
        local stack = { root }
        local top = 1
        local ops = 0
        while top > 0 do
            if not self.Enabled or self.RunId ~= runId then return t0 end
            local node = stack[top]
            stack[top] = nil
            top -= 1
            if node and node.Parent then
                if node ~= root then
                    onNode(node)
                end
                if node.Parent then
                    local children = node:GetChildren()
                    for i = 1, #children do
                        local ch = children[i]
                        if not skipChildPred or not skipChildPred(ch) then
                            top += 1
                            stack[top] = ch
                        end
                    end
                end
            end
            ops += 1
            if ops >= 28 then
                ops = 0
                if (os.clock() - t0) >= budget then
                    task.wait()
                    t0 = os.clock()
                end
            end
        end
        return t0
    end

    local function OnFXNodeSweep(obj)
        if TRACKED_CLASSES[obj.ClassName] then
            HideSkillVisual(obj, false)
        end
    end

    local function OnVFXOnlyNodeSweep(obj)
        if VFX_CLASSES[obj.ClassName] then
            DisableVFX(obj)
        end
    end

    local function SkipOriginProtected(ch)
        return ORIGIN_PROTECTED_NAMES[ch.Name] == true
    end

    function Boost:StartActiveFXGuard(runId)
        task.spawn(function()
            while self.Enabled and self.RunId == runId do
                task.wait(0.15)
                if not self.Enabled or self.RunId ~= runId then break end
                local now = os.clock()
                local i = 1
                while i <= #ActiveFXObjects do
                    local obj = ActiveFXObjects[i]
                    local exp = ActiveFXExpire[i]
                    if not obj or not obj.Parent or not exp or now >= exp then
                        if obj then ActiveFXSeen[obj] = nil end
                        local last = #ActiveFXObjects
                        ActiveFXObjects[i] = ActiveFXObjects[last]
                        ActiveFXExpire[i] = ActiveFXExpire[last]
                        ActiveFXObjects[last] = nil
                        ActiveFXExpire[last] = nil
                    else
                        pcall(HideSkillVisualInner, obj)
                        i += 1
                    end
                end
            end
        end)
    end

    function Boost:RunInitialSweep(runId)
        task.spawn(function()
            local microBudget = 0.00045
            RefreshCache()
            SweepLighting(self.Lighting)
            task.wait()
            if not self.Enabled or self.RunId ~= runId then return end

            local t0 = os.clock()

            -- 1. Ẩn nhanh Mesh/Part/VFX chiêu đang tồn tại sẵn trong _WorldOrigin (số lượng ít, xử lý mượt tức thì)
            local origin = Cache.Origin
            if origin and origin.Parent then
                t0 = WalkTreeBudgeted(self, runId, origin, microBudget, t0, OnFXNodeSweep, SkipOriginProtected)
            end

            -- 2. Ẩn hiệu ứng Mesh/VFX lẻ trên CurrentCamera và ngoài Workspace
            for _, top in ipairs(Workspace:GetChildren()) do
                if not self.Enabled or self.RunId ~= runId then return end
                if top ~= Cache.Map and top ~= origin and ClassifyZone(top) == "fx" then
                    OnFXNodeSweep(top)
                    t0 = WalkTreeBudgeted(self, runId, top, microBudget, t0, OnFXNodeSweep, nil)
                end
            end

            -- Nhường vài frame cho game ổn định hoàn toàn sau khi execute rồi mới quét nền hạt/đèn tồn sẵn
            task.wait(0.25)
            if not self.Enabled or self.RunId ~= runId then return end
            t0 = os.clock()

            -- 3. Tắt VFX hạt/đèn/âm thanh trên nhân vật, quái, NPC, thuyền (không chạm Material/FastCluster)
            for _, folder in ipairs({ Cache.Characters, Cache.Enemies, Cache.NPCs, Cache.Boats, Cache.SeaBeasts }) do
                if not self.Enabled or self.RunId ~= runId then return end
                if folder and folder.Parent then
                    t0 = WalkTreeBudgeted(self, runId, folder, microBudget, t0, OnVFXOnlyNodeSweep, nil)
                end
            end

            -- 4. Tắt VFX template trong ReplicatedStorage (Effect & FX) theo luồng nền 0.45ms/frame
            for _, folderName in ipairs({ "Effect", "FX" }) do
                if not self.Enabled or self.RunId ~= runId then return end
                local root = ReplicatedStorage:FindFirstChild(folderName)
                if root then
                    t0 = WalkTreeBudgeted(self, runId, root, microBudget, t0, OnVFXOnlyNodeSweep, nil)
                end
            end

            -- 5. Tắt hạt/đèn/thác nước trên Map theo luồng nền siêu nhẹ (0 đụng Geometry/FastCluster)
            local map = Cache.Map
            if map and map.Parent then
                MapSubtree[map] = true
                for _, island in ipairs(map:GetChildren()) do
                    if not self.Enabled or self.RunId ~= runId then return end
                    MapSubtree[island] = true
                    OnVFXOnlyNodeSweep(island)
                    t0 = WalkTreeBudgeted(self, runId, island, microBudget, t0, OnVFXOnlyNodeSweep, nil)
                end
            end
        end)
    end

    function Boost:SetEnabled(value)
        value = value == true
        if self.Enabled == value then return end
        self.Enabled = value
        self.RunId += 1

        ClearBoostConns()
        table.clear(BoundPostEffects)
        table.clear(DeferredQueue)
        table.clear(ActiveFXObjects)
        table.clear(ActiveFXExpire)
        table.clear(ActiveFXSeen)
        table.clear(MapSubtree)
        table.clear(TopEntitySet)
        table.clear(TopFXBurstAt)
        DeferredScheduled = false

        if value then
            local activeRunId = self.RunId
            if type(setfflag) == "function" then
                pcall(setfflag, self.FlagName, "1500")
            end

            -- Rải các thiết lập engine qua 2 frame để tránh dồn recompile shader + terrain cùng 1 frame khi mới execute
            task.spawn(function()
                if not self.Enabled or self.RunId ~= activeRunId then return end
                pcall(function()
                    if self.Lighting.GlobalShadows ~= false then self.Lighting.GlobalShadows = false end
                    if self.Lighting.ShadowSoftness ~= 0 then self.Lighting.ShadowSoftness = 0 end
                    self.Lighting.FogStart = 9e9
                    self.Lighting.FogEnd = 9e9
                    self.Lighting.EnvironmentDiffuseScale = 0
                    self.Lighting.EnvironmentSpecularScale = 0
                end)
                if type(sethiddenproperty) == "function" then
                    if not pcall(sethiddenproperty, self.Lighting, "Technology", Enum.Technology.Compatibility) then
                        pcall(sethiddenproperty, self.Lighting, "Technology", Enum.Technology.Voxel)
                    end
                end
                task.wait()
                if not self.Enabled or self.RunId ~= activeRunId then return end
                pcall(function()
                    local render = settings().Rendering
                    if render.QualityLevel ~= Enum.QualityLevel.Level01 then
                        render.QualityLevel = Enum.QualityLevel.Level01
                    end
                    if render.MeshPartDetailLevel ~= Enum.MeshPartDetailLevel.Level01 then
                        render.MeshPartDetailLevel = Enum.MeshPartDetailLevel.Level01
                    end
                end)
                local terrain = Workspace:FindFirstChildOfClass("Terrain")
                if terrain then
                    pcall(function()
                        terrain.WaterWaveSize = 0
                        terrain.WaterWaveSpeed = 0
                        terrain.WaterReflectance = 0
                        terrain.WaterTransparency = 1
                    end)
                    if type(sethiddenproperty) == "function" then
                        pcall(sethiddenproperty, terrain, "Decoration", false)
                    end
                end
            end)

            if LocalPlayer.Character then
                task.spawn(BindCameraOffset, LocalPlayer.Character)
            end
            self.CharAddedConn = LocalPlayer.CharacterAdded:Connect(function(char)
                task.spawn(BindCameraOffset, char)
            end)

            RefreshCache()
            self:RunInitialSweep(self.RunId)
            self:StartActiveFXGuard(self.RunId)

            -- Chặn tức thì mọi Mesh/Part/Decal/Beam/Particle chiêu vừa spawn (0 đụng Geometry Map)
            TrackBoostConn(Workspace.DescendantAdded:Connect(function(obj)
                if not self.Enabled then return end
                local cls = obj.ClassName
                if not TRACKED_CLASSES[cls] then return end
                local parent = obj.Parent
                if parent and MapSubtree[parent] and not VFX_CLASSES[cls] then
                    return
                end
                if obj.Name == "RJRBountyTweenPart" or (cls == "Highlight" and obj.Name == "ESP_Highlight") then
                    return
                end

                local zone = ClassifyZone(obj)
                if zone == "protected" then
                    return
                end

                if zone == "fx" then
                    HideSkillVisual(obj, true)
                    return
                end

                if zone == "map" then
                    if VFX_CLASSES[cls] then
                        OptimizeMapVisual(obj)
                    end
                    return
                end

                if zone == "entity" then
                    if VFX_CLASSES[cls] then
                        OptimizeEntityVisual(obj)
                    end
                end
            end))

            TrackBoostConn(self.Lighting.DescendantAdded:Connect(function(obj)
                if not self.Enabled then return end
                ProcessLightingChild(obj)
            end))
        end
    end

    SyncFPSBoost = function()
        if Boost.Enabled ~= (Settings.FPSBoost == true) then
            Boost:SetEnabled(Settings.FPSBoost == true)
        end
    end
end
-- ═══════════════════════════════════════════════════════════════
-- AIM SYSTEM & SMART EMA VELOCITY PREDICTION
-- ═══════════════════════════════════════════════════════════════
local Aim = {
    Pos = nil,
    Part = nil,
    Position = nil,
    LookDir = nil,
    LiveRootPos = nil,
    LiveInGunRange = false,
    LiveHitTable = { nil },
    ToolRemotes = setmetatable({}, { __mode = "k" }),
    RegisteredTools = setmetatable({}, { __mode = "k" }),
    EdgeUntil = 0,
    MouseHookInstalled = false,
    GameHookReady = false,
    MouseMod = nil,
    MouseStore = nil,
    MouseMT = nil,
    MouseGame = nil
}

-- Đăng ký sẵn toàn bộ RemoteEvent / UnreliableRemoteEvent (kể cả lồng bên trong thư mục con của Tool) 1 lần duy nhất mỗi vũ khí
function Aim:RegisterTool(tool)
    if typeof(tool) ~= "Instance" or not tool:IsA("Tool") then return end
    if self.RegisteredTools[tool] then return end
    self.RegisteredTools[tool] = true
    for _, desc in ipairs(tool:GetDescendants()) do
        if desc:IsA("RemoteEvent") or desc:IsA("UnreliableRemoteEvent") then
            self.ToolRemotes[desc] = true
        end
    end
    tool.DescendantAdded:Connect(function(desc)
        if desc:IsA("RemoteEvent") or desc:IsA("UnreliableRemoteEvent") then
            self.ToolRemotes[desc] = true
        end
    end)
end

-- Tạo CFrame chuẩn có cả Position lẫn LookVector hướng xuyên qua tâm mục tiêu (giúp 100% chiêu đọc Mouse.Hit.LookVector & hướng bay lao thẳng vào địch)
function Aim:BuildHitCF(predPos, myRoot)
    if not predPos then
        self.LookDir = nil
        return nil
    end
    local origin = (myRoot and myRoot.Position)
        or (Workspace.CurrentCamera and Workspace.CurrentCamera.CFrame.Position)
    if origin then
        local delta = predPos - origin
        local mag = delta.Magnitude
        if mag >= 0.5 then
            local unit = delta / mag
            self.LookDir = unit
            return CFrame.lookAt(predPos, predPos + unit)
        end
    end
    self.LookDir = nil
    return CFrame.new(predPos)
end

local AimPredictor = {
    Root = nil,
    LastPos = nil,
    LastTime = 0,
    SmoothedVel = Vector3.zero,
    MaxHorizSpeed = 165, -- Kẹp trần vận tốc ngang chống dự đoán lố khi địch Soru / Dash
    MaxVertUp = 85,      -- Kẹp vận tốc bay lên
    MaxVertDown = -95,   -- Kẹp vận tốc rơi tự do
    TeleportJump = 135,  -- Ngưỡng nhận diện dịch chuyển tức thời (Soru / Portal)
    Tau = 0.065,         -- Hằng số làm mượt EMA (~65ms)
    MaxLeadOffset = 42   -- Giới hạn khoảng cách đón đầu tối đa
}

function AimPredictor:Reset()
    self.Root = nil
    self.LastPos = nil
    self.LastTime = 0
    self.SmoothedVel = Vector3.zero
end

function AimPredictor:Sample(root)
    if not root or not root.Parent then
        self:Reset()
        return Vector3.zero
    end

    local now = os.clock()
    local curPos = root.Position

    if self.Root ~= root or not self.LastPos then
        self.Root = root
        self.LastPos = curPos
        self.LastTime = now
        local initVel = root.AssemblyLinearVelocity
        local flat = Vector3.new(initVel.X, 0, initVel.Z)
        if flat.Magnitude > self.MaxHorizSpeed then
            flat = flat.Unit * self.MaxHorizSpeed
        end
        self.SmoothedVel = Vector3.new(flat.X, math.clamp(initVel.Y, self.MaxVertDown, self.MaxVertUp), flat.Z)
        return self.SmoothedVel
    end

    local dt = now - self.LastTime
    if dt < 0.008 then
        return self.SmoothedVel
    end

    local delta = curPos - self.LastPos
    self.LastPos = curPos
    self.LastTime = now

    local rawVel = root.AssemblyLinearVelocity
    local blendedVel = rawVel

    -- Nếu mục tiêu vừa dùng Soru/dịch chuyển đột ngột, hạ quán tính cũ để bám thẳng vào vị trí mới
    if delta.Magnitude >= self.TeleportJump or dt > 0.45 then
        self.SmoothedVel = self.SmoothedVel * 0.2
        blendedVel = rawVel * 0.5
    elseif dt > 0 then
        local posVel = delta / dt
        if rawVel.Magnitude < 3 and posVel.Magnitude > 4 then
            blendedVel = posVel
        else
            blendedVel = rawVel * 0.58 + posVel * 0.42
        end
    end

    local horiz = Vector3.new(blendedVel.X, 0, blendedVel.Z)
    if horiz.Magnitude > self.MaxHorizSpeed then
        horiz = horiz.Unit * self.MaxHorizSpeed
    end
    local vertY = math.clamp(blendedVel.Y, self.MaxVertDown, self.MaxVertUp)
    local clampedVel = Vector3.new(horiz.X, vertY, horiz.Z)

    local alpha = math.clamp(1 - math.exp(-dt / self.Tau), 0.16, 0.68)
    local smoothed = self.SmoothedVel:Lerp(clampedVel, alpha)
    if smoothed.Magnitude < 2.2 then
        smoothed = Vector3.zero
    end
    self.SmoothedVel = smoothed
    return smoothed
end

function AimPredictor:GetPredictedPosition(root, myRoot, leadScale)
    if not root or not root.Parent then return nil, Vector3.zero end
    local vel = self:Sample(root)
    local basePos = root.Position
    local dist = myRoot and (basePos - myRoot.Position).Magnitude or 0
    local lead = math.clamp(0.09 + (dist / 1050), 0.09, 0.32) * (leadScale or 1)
    local offset = Vector3.new(vel.X * lead, vel.Y * lead * 0.55, vel.Z * lead)
    local maxOff = dist < 22 and math.max(dist * 0.65, 6.5) or self.MaxLeadOffset
    if offset.Magnitude > maxOff then
        offset = offset.Unit * maxOff
    end
    return basePos + offset, vel
end

pcall(function()
    for _, conn in pairs(getconnections(LocalPlayer.Idled)) do
        conn:Disable()
    end
end)
LocalPlayer.Idled:Connect(function()
    VirtualUser:CaptureController()
    VirtualUser:ClickButton2(Vector2.new())
end)

local LocalCharCache = {
    Char = nil,
    HRP = nil,
    Hum = nil,
    RaceTransformed = nil,
    V4CheckAt = 0,
    AccSpeed = 0,
    AccCheckAt = 0,
    CombatUI = nil,
    CombatUICheckAt = 0
}

local function SyncLocalCharCache()
    local char = LocalPlayer.Character
    if not char or not char.Parent then
        LocalCharCache.Char = nil
        LocalCharCache.HRP = nil
        LocalCharCache.Hum = nil
        LocalCharCache.RaceTransformed = nil
        LocalCharCache.AccSpeed = 0
        return nil
    end
    if LocalCharCache.Char ~= char then
        LocalCharCache.Char = char
        LocalCharCache.HRP = char:FindFirstChild("HumanoidRootPart")
        LocalCharCache.Hum = char:FindFirstChildOfClass("Humanoid")
        LocalCharCache.RaceTransformed = char:FindFirstChild("RaceTransformed")
        LocalCharCache.V4CheckAt = os.clock()
        LocalCharCache.AccSpeed = 0
        LocalCharCache.AccCheckAt = 0
        if not char:FindFirstChild("AntiMover") then
            local antiMover = Instance.new("Folder")
            antiMover.Name = "AntiMover"
            antiMover.Parent = char
        end
    else
        local hrp = LocalCharCache.HRP
        if not hrp or hrp.Parent ~= char then
            LocalCharCache.HRP = char:FindFirstChild("HumanoidRootPart")
        end
        local hum = LocalCharCache.Hum
        if not hum or hum.Parent ~= char then
            LocalCharCache.Hum = char:FindFirstChildOfClass("Humanoid")
        end
    end
    return char
end

local function GetCachedInCombatUI()
    local ui = LocalCharCache.CombatUI
    if ui and ui:IsDescendantOf(LocalPlayer) then
        return ui
    end
    local now = os.clock()
    if now - LocalCharCache.CombatUICheckAt < 1.0 then
        return nil
    end
    LocalCharCache.CombatUICheckAt = now
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    local main = pg and pg:FindFirstChild("Main")
    local hud = main and main:FindFirstChild("BottomHUDList")
    ui = hud and hud:FindFirstChild("InCombat") or nil
    LocalCharCache.CombatUI = ui
    return ui
end

local function GetHRP(plr)
    if not plr or plr == LocalPlayer then
        SyncLocalCharCache()
        return LocalCharCache.HRP
    end
    local char = plr.Character
    return char and char:FindFirstChild("HumanoidRootPart")
end

local function GetHumanoid(plr)
    if not plr or plr == LocalPlayer then
        SyncLocalCharCache()
        return LocalCharCache.Hum
    end
    local char = plr.Character
    return char and char:FindFirstChildOfClass("Humanoid")
end

-- Keep only the current engagement when crossing a safe-zone boundary.
function Stay:UpdateEngagement(plr)
    local char = plr and plr.Character
    local ownChar = SyncLocalCharCache()
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local ownHum = LocalCharCache.Hum
    local root, ownRoot = GetHRP(plr), LocalCharCache.HRP
    local fight = self.Combat
    if fight.Player ~= plr or fight.Character ~= char or fight.OwnCharacter ~= ownChar then
        fight = { Player = plr, Character = char, OwnCharacter = ownChar }
        self.Combat = fight
    end
    if not hum or not ownHum or hum.Health <= 0 or ownHum.Health <= 0 then
        fight.Engaged = false
        return
    end
    local combatUI = GetCachedInCombatUI()
    local inCombat = ownChar:GetAttribute("InCombat") == true or (combatUI and combatUI.Visible == true)
    if not inCombat then
        fight.Engaged = false
    elseif root and ownRoot then
        local d = root.Position - ownRoot.Position
        if d:Dot(d) <= 22500 then
            if char:GetAttribute("InCombat") == true
                or (fight.Health and hum.Health < fight.Health)
                or (fight.OwnHealth and ownHum.Health < fight.OwnHealth) then
                fight.Engaged = true
            end
        end
    end
    fight.Health, fight.OwnHealth = hum.Health, ownHum.Health
end

local function CallHumanoidEquip(hum, tool)
    hum:EquipTool(tool)
end

-- Rút vũ khí tốc độ cao: phản hồi tức thì 0ms nếu client equip đồng bộ, chờ tối đa 40ms theo Heartbeat
local function EquipTool(tool)
    local char = SyncLocalCharCache()
    local hum = LocalCharCache.Hum
    if not hum or hum.Health <= 0 or hum.Sit or not tool then return false end
    Aim:RegisterTool(tool)
    if tool.Parent == char then return true end
    pcall(CallHumanoidEquip, hum, tool)
    if tool.Parent == char then return true end
    local deadline = os.clock() + 0.04
    while tool.Parent ~= char and os.clock() < deadline do
        RunService.Heartbeat:Wait()
    end
    return tool.Parent == char
end

local function FindWeaponTool(weaponTip)
    local char = LocalPlayer.Character
    if char then
        for _, item in ipairs(char:GetChildren()) do
            if item:IsA("Tool") and item.ToolTip == weaponTip then
                return item
            end
        end
    end
    local backpack = LocalPlayer:FindFirstChild("Backpack")
    if backpack then
        for _, item in ipairs(backpack:GetChildren()) do
            if item:IsA("Tool") and item.ToolTip == weaponTip then
                return item
            end
        end
    end
    return nil
end

local function LockWeapon(owner, duration)
    local now = tick()
    WeaponLockUntil = math.max(WeaponLockUntil, now + (tonumber(duration) or 0))
end

local function IsWeaponLocked()
    return SkillHolding or tick() < WeaponLockUntil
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

local LiveSafeZonesCache = {}
local LiveSafeZonesFolder = nil
local LiveSafeZonesAt = 0

local function GetLiveSafeZones()
    local now = os.clock()
    if LiveSafeZonesFolder and LiveSafeZonesFolder:IsDescendantOf(Workspace) and (now - LiveSafeZonesAt) < 5.0 then
        return LiveSafeZonesCache
    end
    LiveSafeZonesAt = now
    table.clear(LiveSafeZonesCache)
    local origin = Workspace:FindFirstChild("_WorldOrigin")
    local liveZones = origin and origin:FindFirstChild("SafeZones")
    LiveSafeZonesFolder = liveZones
    if liveZones then
        for _, zone in ipairs(liveZones:GetChildren()) do
            if zone:IsA("BasePart") then
                local mesh = zone:FindFirstChildOfClass("SpecialMesh")
                local radius = mesh and (mesh.Scale.X * 0.5) or (zone.Size.X * 0.5)
                LiveSafeZonesCache[#LiveSafeZonesCache + 1] = {
                    pos = zone.Position,
                    rSq = radius * radius
                }
            end
        end
    end
    return LiveSafeZonesCache
end

local function IsInSafeZone(plr, fallbackPos)
    if not plr or not plr.Character then return false end
    local char = plr.Character
    if char:FindFirstChild("TempSafeZone") then return true end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    local pos = (hrp and hrp.Position) or fallbackPos
    if not pos then return false end
    local live = GetLiveSafeZones()
    for i = 1, #live do
        local z = live[i]
        local d = z.pos - pos
        if d:Dot(d) <= z.rSq then
            return true
        end
    end
    local zones = GetSafeZones()
    if not zones then return false end
    for i = 1, #zones do
        local zone = zones[i]
        local d = pos - zone.pos
        local r = zone.radius
        if d:Dot(d) <= r * r then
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

local FriendlyPvpCache = setmetatable({}, { __mode = "k" })

local function IsInFriendlyPvp(plr)
    if not plr then return false end
    local now = os.clock()
    local cached = FriendlyPvpCache[plr]
    if cached and (now - cached.t) < 2 then
        return cached.v
    end

    local char = plr.Character
    local session = plr:FindFirstChild("PvpSessionComponent")
        or (char and char:FindFirstChild("PvpSessionComponent"))
        or plr:FindFirstChild("PvpSessionComponent", true)
        or (char and char:FindFirstChild("PvpSessionComponent", true))

    local pointer = session and session:FindFirstChild("pvpArenaPointer")
    local result = pointer ~= nil and pointer.Value ~= nil
    FriendlyPvpCache[plr] = { t = now, v = result }
    return result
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

local RACE_ALIASES = {
    fishman = "shark",
    shark = "shark",
    skypiea = "angel",
    sky = "angel",
    angel = "angel",
    mink = "rabbit",
    rabbit = "rabbit",
    human = "human",
    cyborg = "cyborg",
    ghoul = "ghoul",
    draco = "draco"
}

local function NormalizeFruit(name)
    if type(name) ~= "string" then return "" end
    local s = name:lower():match("^%s*(.-)%s*$") or ""
    if s == "" then return "" end
    local len = #s
    if len >= 3 and len % 2 == 1 then
        local mid = (len + 1) / 2
        if s:sub(mid, mid) == "-" and s:sub(1, mid - 1) == s:sub(mid + 1) then
            return s:sub(1, mid - 1)
        end
    end
    return s
end

local function NormalizeRace(name)
    if type(name) ~= "string" then return "" end
    local s = name:lower():match("^%s*(.-)%s*$") or ""
    return RACE_ALIASES[s] or s
end

local function GetPlayerFruitName(plr)
    if not plr then return "" end
    local data = plr:FindFirstChild("Data")
    local df = data and data:FindFirstChild("DevilFruit")
    if df and tostring(df.Value or "") ~= "" then
        return tostring(df.Value)
    end
    for _, container in ipairs({ plr.Character, plr:FindFirstChild("Backpack") }) do
        if container then
            for _, item in ipairs(container:GetChildren()) do
                if item:IsA("Tool") and item.ToolTip == "Blox Fruit" then
                    local orig = item:GetAttribute("OriginalName")
                    return (type(orig) == "string" and orig ~= "") and orig or item.Name
                end
            end
        end
    end
    return ""
end

local function GetPlayerRaceName(plr)
    if not plr then return "" end
    local data = plr:FindFirstChild("Data")
    local raceObj = data and data:FindFirstChild("Race")
    if raceObj and tostring(raceObj.Value or "") ~= "" then
        return tostring(raceObj.Value)
    end
    local attr = plr:GetAttribute("Race") or (plr.Character and plr.Character:GetAttribute("Race"))
    return attr and tostring(attr) or ""
end

local CachedSkipFruitsSet = nil
local CachedSkipRaceSet = nil
local PlayerTraitCache = setmetatable({}, { __mode = "k" })

RebuildTargetFilterCaches = function()
    local fruitList = Settings.SkipFruits
    if type(fruitList) == "table" and next(fruitList) ~= nil then
        local map = {}
        local hasAny = false
        for k, v in pairs(fruitList) do
            local entry = (type(v) == "string" and v) or (v == true and type(k) == "string" and k) or nil
            if entry then
                local norm = NormalizeFruit(entry)
                if norm ~= "" then
                    map[norm] = true
                    hasAny = true
                end
            end
        end
        CachedSkipFruitsSet = hasAny and map or nil
    else
        CachedSkipFruitsSet = nil
    end

    local raceList = Settings.SkipRace
    if type(raceList) == "table" and next(raceList) ~= nil then
        local map = {}
        local hasAny = false
        for k, v in pairs(raceList) do
            local entry = (type(v) == "string" and v) or (v == true and type(k) == "string" and k) or nil
            if entry then
                local norm = NormalizeRace(entry)
                if norm ~= "" then
                    map[norm] = true
                    hasAny = true
                end
            end
        end
        CachedSkipRaceSet = hasAny and map or nil
    else
        CachedSkipRaceSet = nil
    end
end
RebuildTargetFilterCaches()

local function GetNormalizedPlayerTraits(plr)
    local now = os.clock()
    local entry = PlayerTraitCache[plr]
    if entry and (now - entry.t) < 1.5 then
        return entry.fruit, entry.race
    end
    local f = NormalizeFruit(GetPlayerFruitName(plr))
    local r = NormalizeRace(GetPlayerRaceName(plr))
    if entry then
        entry.t = now
        entry.fruit = f
        entry.race = r
    else
        PlayerTraitCache[plr] = { t = now, fruit = f, race = r }
    end
    return f, r
end

local function IsSkippedFruit(plr)
    if not CachedSkipFruitsSet then return false end
    local targetFruit = select(1, GetNormalizedPlayerTraits(plr))
    return targetFruit ~= "" and CachedSkipFruitsSet[targetFruit] == true
end

local function IsSkippedRace(plr)
    if not CachedSkipRaceSet then return false end
    local _, targetRace = GetNormalizedPlayerTraits(plr)
    return targetRace ~= "" and CachedSkipRaceSet[targetRace] == true
end

local NearbyEnemyV4Positions = {}
local NearbyEnemyV4ScanAt = 0

local function GetEnemyV4Positions()
    local now = os.clock()
    if now - NearbyEnemyV4ScanAt < 0.2 then
        return NearbyEnemyV4Positions
    end
    NearbyEnemyV4ScanAt = now
    table.clear(NearbyEnemyV4Positions)
    local myTeam = LocalPlayer.Team
    for _, other in ipairs(Players:GetPlayers()) do
        if other ~= LocalPlayer then
            local oChar = other.Character
            if oChar then
                local otherV4 = oChar:FindFirstChild("RaceTransformed")
                if otherV4 and otherV4.Value == true then
                    local sameTeam = myTeam and other.Team and myTeam == other.Team
                    if not sameTeam then
                        local otherRoot = oChar:FindFirstChild("HumanoidRootPart")
                        local otherHum = oChar:FindFirstChildOfClass("Humanoid")
                        if otherRoot and otherHum and otherHum.Health > 0 then
                            NearbyEnemyV4Positions[#NearbyEnemyV4Positions + 1] = otherRoot.Position
                        end
                    end
                end
            end
        end
    end
    return NearbyEnemyV4Positions
end

local function EvaluateTarget(plr)
    if not plr or plr == LocalPlayer then return false, "self" end
    local tgTeam = plr.Team
    if not tgTeam or (tgTeam.Name ~= "Pirates" and tgTeam.Name ~= "Marines") then
        return false, "no_team"
    end
    local myTeam = LocalPlayer.Team
    if myTeam and myTeam.Name == "Marines" and tgTeam.Name == "Marines" then
        return false, "same_team"
    end
    if IsPVPDisabled(plr) then return false, "pvp_disabled" end

    local char = plr.Character
    if not char or not char.Parent then return false, "no_character" end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    local hum = char:FindFirstChildOfClass("Humanoid")
    local pos = nil
    local unstreamed = false

    if hrp and hum then
        if hum.Health <= 0 then return false, "dead" end
        pos = hrp.Position
    else
        if hum and hum.Health <= 0 then return false, "dead" end
        local okPivot, pivotCF = pcall(char.GetPivot, char)
        if not okPivot or not pivotCF then
            return false, "missing_parts"
        end
        local p = pivotCF.Position
        -- Bỏ qua pivot gốc (0,0,0) chưa spawn hoặc skybox raid/dungeon (Y > 4500)
        if (p.X * p.X + p.Z * p.Z) < 2500 or p.Y > 4500 then
            return false, "missing_parts"
        end
        pos = p
        unstreamed = true
    end

    if pos.Y < -100 then return false, "too_low" end
    local myHRP = GetHRP(LocalPlayer)
    if not myHRP then return false, "no_local_hrp" end
    local dSelf = pos - myHRP.Position
    if dSelf:Dot(dSelf) > 900000000 then return false, "too_far" end
    local myLv = GetLevel(LocalPlayer)
    local tgLv = GetLevel(plr)
    if myLv and tgLv and math.abs(myLv - tgLv) > 700 then return false, "level_gap" end
    if IsSkippedFruit(plr) then return false, "skip_fruit" end
    if IsSkippedRace(plr) then return false, "skip_race" end
    if Settings.SkipRaceV4 then
        local targetV4 = char:FindFirstChild("RaceTransformed")
        if targetV4 and targetV4.Value == true then
            return false, "target_v4"
        end
        local v4List = GetEnemyV4Positions()
        for i = 1, #v4List do
            local dv4 = v4List[i] - pos
            if dv4:Dot(dv4) <= 160000 then
                return false, "nearby_v4"
            end
        end
    end
    if IsInFriendlyPvp(plr) then return false, "friendly_pvp" end
    if IsInSafeZone(plr, pos) and not (plr == CurrentTarget and Stay.Combat.Engaged
        and Stay.Combat.Player == plr and Stay.Combat.Character == char
        and Stay.Combat.OwnCharacter == LocalPlayer.Character) then return false, "safe_zone" end
    return true, unstreamed and "unstreamed" or nil, pos
end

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
    PurgeExpiredSkips(now)
    for _, plr in ipairs(Players:GetPlayers()) do
        if not IsTempSkipped(plr, now) and not LockGuard.IsLockedOut(plr) then
            local ok, mode, pos = EvaluateTarget(plr)
            if ok and pos then
                -- Ưu tiên con mồi đã stream sẵn ở gần trước, hết mới phóng thẳng sang đảo xa qua Model:GetPivot()
                local dist = (pos - myHRP.Position).Magnitude + (mode == "unstreamed" and 350 or 0)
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
        local myRoot = GetHRP(LocalPlayer)
        local rPos = root.Position
        local predPos = AimPredictor:GetPredictedPosition(root, myRoot, 1) or rPos
        Aim.Part = root
        Aim.Position = predPos
        Aim.Pos = Aim:BuildHitCF(predPos, myRoot)
        Aim.LiveRootPos = rPos
        Aim.LiveHitTable[1] = root
        Aim.LiveInGunRange = not myRoot or (rPos - myRoot.Position).Magnitude < 235
    else
        AimPredictor:Reset()
        Aim.Part = nil
        Aim.Pos = nil
        Aim.Position = nil
        Aim.LookDir = nil
        Aim.LiveRootPos = nil
        Aim.LiveHitTable[1] = nil
        Aim.LiveInGunRange = false
    end
end

local function InstallMouseModuleHook()
    if Aim.MouseHookInstalled then return true end
    if type(getrawmetatable) ~= "function" then return false end
    local mod = ReplicatedStorage:FindFirstChild("Mouse")
    if not mod then return false end
    local okRequire, mouseMod = pcall(require, mod)
    if not okRequire or type(mouseMod) ~= "table" then return false end
    local ok = pcall(function()
        local mt = getrawmetatable(mouseMod)
        if not mt then
            mt = {}
            setmetatable(mouseMod, mt)
        end
        if type(setreadonly) == "function" then pcall(setreadonly, mt, false) end
        -- Bắt buộc giữ lại origIndex của ReplicatedStorage.Mouse để UnitRay / Origin / X / Y / Icon / Button1Down không bao giờ bị nil làm gãy LocalScript vũ khí
        local origIndex = mt.__index
        local store = {
            Hit = rawget(mouseMod, "Hit"),
            Target = rawget(mouseMod, "Target"),
            Index = origIndex
        }
        rawset(mouseMod, "Hit", nil)
        rawset(mouseMod, "Target", nil)
        mt.__index = function(self, key)
            local targetPos = Aim.Position
            if targetPos and CurrentTargetRoot and Settings.AutoBounty and not FleeActive then
                if key == "Hit" then return Aim.Pos or CFrame.new(targetPos) end
                if key == "Target" and Aim.Part then return Aim.Part end
                if key == "UnitRay" or key == "Origin" or key == "Direction" then
                    local cam = Workspace.CurrentCamera
                    local camPos = cam and cam.CFrame.Position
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
            local value = rawget(self, key)
            if value ~= nil then return value end
            if store[key] ~= nil then return store[key] end
            if type(origIndex) == "function" then
                return origIndex(self, key)
            elseif type(origIndex) == "table" then
                return origIndex[key]
            end
            return nil
        end
        mt.__newindex = function(self, key, value)
            if key == "Hit" or key == "Target" then
                store[key] = value
            else
                rawset(self, key, value)
            end
        end
        if type(setreadonly) == "function" then pcall(setreadonly, mt, true) end
        Aim.MouseMod = mouseMod
        Aim.MouseStore = store
        Aim.MouseMT = mt
        Aim.MouseHookInstalled = true
    end)
    return ok
end

local function InstallGameMouseHook()
    if Aim.GameHookReady then return true end
    local mouse = LocalPlayer:GetMouse()
    if not mouse then return false end
    local isCaller = type(checkcaller) == "function" and checkcaller or function() return false end
    local wrap = type(newcclosure) == "function" and newcclosure or function(f) return f end

    local oldIndex
    local indexHook = wrap(function(self, key)
        if self == mouse and not isCaller() then
            local targetPos = Aim.Position
            if targetPos and CurrentTargetRoot and Settings.AutoBounty and not FleeActive then
                if key == "Hit" then return Aim.Pos or CFrame.new(targetPos) end
                if key == "Target" then return Aim.Part end
                local cam = Workspace.CurrentCamera
                local camPos = cam and cam.CFrame.Position or nil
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
    end)

    -- Ưu tiên hookmetamethod cấp C (chuẩn executor hiện đại, không xung đột fastcall metatable)
    if type(hookmetamethod) == "function" then
        local okH, prev = pcall(hookmetamethod, game, "__index", indexHook)
        if okH and type(prev) == "function" then
            oldIndex = prev
            Aim.MouseGame = mouse
            Aim.GameHookReady = true
            return true
        end
    end

    if type(getrawmetatable) ~= "function" or type(setreadonly) ~= "function" then return false end
    local gmt = getrawmetatable(game)
    if not gmt then return false end
    local ok = pcall(function()
        setreadonly(gmt, false)
        local prev = gmt.__index
        if type(prev) == "function" then
            oldIndex = prev
            gmt.__index = indexHook
        end
        setreadonly(gmt, true)
        if oldIndex then
            Aim.MouseGame = mouse
            Aim.GameHookReady = true
        end
    end)
    return ok and Aim.GameHookReady
end

-- Skill aim traffic throttle (35Hz) + 3-Layer Silent Aim
local SkillSendOnCast
do
    local function RJRInstallNamecall(hookFn, setOld)
        if type(getnamecallmethod) ~= "function" then return nil end
        local wrap = type(newcclosure) == "function" and newcclosure or function(f) return f end
        local hooked = wrap(hookFn)
        local function selfTest()
            return pcall(function() return game:GetService("Players") end)
        end

        -- Ưu tiên hookmetamethod trước để bảo toàn L->namecall cấp C trên mọi executor
        if type(hookmetamethod) == "function" then
            local ok, prev = pcall(hookmetamethod, game, "__namecall", hooked)
            if ok and type(prev) == "function" then
                setOld(prev)
                if selfTest() then return "hookmetamethod" end
                pcall(hookmetamethod, game, "__namecall", prev)
            end
        end

        local mt
        if type(getrawmetatable) == "function" then
            pcall(function() mt = getrawmetatable(game) end)
        end
        local function setWritable(writable)
            if type(setreadonly) == "function" then
                pcall(setreadonly, mt, not writable)
            elseif writable and type(make_writeable) == "function" then
                pcall(make_writeable, mt)
            elseif not writable and type(make_readonly) == "function" then
                pcall(make_readonly, mt)
            end
        end
        local old
        if mt then pcall(function() old = rawget(mt, "__namecall") end) end
        if type(old) == "function" then
            setOld(old)
            setWritable(true)
            pcall(function() rawset(mt, "__namecall", hooked) end)
            setWritable(false)
            local live
            pcall(function() live = rawget(mt, "__namecall") end)
            if rawequal(live, hooked) then
                if selfTest() then return "rawmetatable" end
                setWritable(true)
                pcall(function() rawset(mt, "__namecall", old) end)
                setWritable(false)
                return nil
            end
        end
        return nil
    end

    local function RJRMakeAimThrottle(playerRef)
        local INTERVAL = 1 / 30
        local env = getgenv and getgenv() or _G
        local wrappedSet = env.RJRSkillAimWrapped or setmetatable({}, { __mode = "k" })
        env.RJRSkillAimWrapped = wrappedSet
        local scans = setmetatable({}, { __mode = "k" })
        local lastGlobalScan = 0
        return function(tool)
            if type(getgc) ~= "function" then return false end
            local char = playerRef.Character
            tool = tool or (char and char:FindFirstChildOfClass("Tool"))
            if typeof(tool) ~= "Instance" or not tool:IsA("Tool") then return false end
            local scan = scans[tool]
            if scan and scan.Done then return true end
            if tick() - lastGlobalScan < 15 then return false end
            lastGlobalScan = tick()
            scans[tool] = { Done = true }
            task.spawn(function()
                local gcList = getgc(true)
                local t0 = os.clock()
                for idx = 1, #gcList do
                    local t = gcList[idx]
                    if type(t) == "table" and rawget(t, "tool") == tool and type(rawget(t, "aim")) == "function"
                        and type(rawget(t, "remotes")) == "table" then
                        local orig = rawget(t, "aim")
                        if not wrappedSet[t] and not wrappedSet[orig] then
                            local last = setmetatable({}, { __mode = "k" })
                            local wrapped = function(self, ...)
                                if coroutine.isyieldable() then
                                    local th = coroutine.running()
                                    local prev = last[th]
                                    local now = os.clock()
                                    if prev and now - prev < INTERVAL then task.wait(INTERVAL - (now - prev)) end
                                    last[th] = os.clock()
                                end
                                return orig(self, ...)
                            end
                            wrappedSet[t] = true
                            wrappedSet[wrapped] = true
                            t.aim = wrapped
                        end
                    end
                    if idx % 3500 == 0 and (os.clock() - t0) >= 0.0006 then
                        task.wait()
                        t0 = os.clock()
                    end
                end
            end)
            return true
        end
    end

    local function RJRMakeSkillSendOnCast(SkillSend, throttleAim, playerRef)
        return function(tool)
            local char = playerRef.Character
            tool = tool or (char and char:FindFirstChildOfClass("Tool"))
            if typeof(tool) ~= "Instance" or not tool:IsA("Tool") then return end
            if SkillSend.Mode == "aim" then
                pcall(throttleAim, tool)
                return
            end
            if SkillSend.Mode ~= "namecall" or not tool:FindFirstChild("RemoteEvent") then return end
            local before = SkillSend.Seen
            task.delay(0.6, function()
                if SkillSend.Mode ~= "namecall" then return end
                if SkillSend.Seen ~= before then
                    SkillSend.Misses = 0
                    return
                end
                SkillSend.Misses = SkillSend.Misses + 1
                if SkillSend.Misses >= 3 and type(getgc) == "function" then
                    SkillSend.Mode = "aim"
                    pcall(throttleAim, tool)
                end
            end)
        end
    end

    local SkillSend = { Interval = 1 / 35, Last = setmetatable({}, { __mode = "k" }), Seen = 0, Misses = 0, Mode = "none" }
    local isCaller = type(checkcaller) == "function" and checkcaller or function() return false end
    local shootGunEvent = Net and Net:FindFirstChild("RE/ShootGunEvent")
    local toolRemotes = Aim.ToolRemotes

    -- Đăng ký tự động bằng sự kiện cho toàn bộ Tool trong Character & Backpack (0 vòng lặp quét ngầm, 0 truy cập self.Parent bên trong __namecall)
    local BoundContainers = setmetatable({}, { __mode = "k" })
    local function WatchToolContainer(container)
        if not container or BoundContainers[container] then return end
        BoundContainers[container] = true
        for _, item in ipairs(container:GetChildren()) do
            if item:IsA("Tool") then Aim:RegisterTool(item) end
        end
        container.ChildAdded:Connect(function(item)
            if item:IsA("Tool") then Aim:RegisterTool(item) end
        end)
    end

    if LocalPlayer.Character then WatchToolContainer(LocalPlayer.Character) end
    WatchToolContainer(LocalPlayer:FindFirstChild("Backpack"))
    LocalPlayer.CharacterAdded:Connect(function(char)
        WatchToolContainer(char)
        task.defer(function()
            WatchToolContainer(LocalPlayer:FindFirstChild("Backpack"))
        end)
    end)
    LocalPlayer.ChildAdded:Connect(function(child)
        if child.Name == "Backpack" then
            WatchToolContainer(child)
        end
    end)

    if not shootGunEvent then
        task.spawn(function()
            for _ = 1, 20 do
                if Net then
                    shootGunEvent = Net:FindFirstChild("RE/ShootGunEvent")
                    if shootGunEvent then return end
                end
                task.wait(0.5)
            end
        end)
    end

    local oldNamecall
    local function namecallHook(self, ...)
        if not isCaller() and getnamecallmethod() == "FireServer" then
            local aimPos = Aim.Position
            local activeAim = aimPos ~= nil
                and CurrentTargetRoot ~= nil
                and Settings.AutoBounty
                and not FleeActive

            -- 1. Auto-hit 100% mọi đạn & chiêu Súng qua RE/ShootGunEvent
            if activeAim and shootGunEvent and rawequal(self, shootGunEvent) and Aim.LiveInGunRange and Aim.LiveRootPos then
                return oldNamecall(self, Aim.LiveRootPos, Aim.LiveHitTable)
            end

            -- 2. Silent Aim cho toàn bộ Remote của vũ khí (bắt trọn cả các chiêu rework dùng ViewportPointToRay không qua GetMouse)
            if toolRemotes[self] then
                SkillSend.Seen = SkillSend.Seen + 1
                local nArgs = select("#", ...)
                if nArgs >= 1 then
                    local arg1 = (...)
                    local t1 = typeof(arg1)
                    if t1 == "Vector3" then
                        if nArgs == 1 and tostring(self) == "RemoteEvent" then
                            local now = os.clock()
                            if now >= (Aim.EdgeUntil or 0) then
                                local last = SkillSend.Last[self]
                                if last and now - last < SkillSend.Interval then
                                    return nil
                                end
                            end
                            SkillSend.Last[self] = now
                        end
                        if activeAim then
                            local mag = arg1.Magnitude
                            -- Phân biệt chính xác tọa độ thế giới (mag > 5) với vector hướng đơn vị (0.05 < mag <= 3.5 như LeftClickRemote)
                            local newVec = nil
                            if mag > 5 and mag < 1e7 then
                                newVec = aimPos
                            elseif mag > 0.05 and mag <= 3.5 and Aim.LookDir then
                                newVec = Aim.LookDir * mag
                            end
                            if newVec then
                                if nArgs == 1 then
                                    return oldNamecall(self, newVec)
                                end
                                return oldNamecall(self, newVec, select(2, ...))
                            end
                        end
                    elseif t1 == "CFrame" and activeAim and Aim.Pos then
                        if nArgs == 1 then
                            return oldNamecall(self, Aim.Pos)
                        end
                        return oldNamecall(self, Aim.Pos, select(2, ...))
                    elseif t1 == "string" and nArgs >= 2 and activeAim then
                        local arg2 = select(2, ...)
                        local t2 = typeof(arg2)
                        if t2 == "Vector3" then
                            local mag2 = arg2.Magnitude
                            local newVec2 = nil
                            if mag2 > 5 and mag2 < 1e7 then
                                newVec2 = aimPos
                            elseif mag2 > 0.05 and mag2 <= 3.5 and Aim.LookDir then
                                newVec2 = Aim.LookDir * mag2
                            end
                            if newVec2 then
                                if nArgs == 2 then
                                    return oldNamecall(self, arg1, newVec2)
                                end
                                return oldNamecall(self, arg1, newVec2, select(3, ...))
                            end
                        elseif t2 == "CFrame" and Aim.Pos then
                            if nArgs == 2 then
                                return oldNamecall(self, arg1, Aim.Pos)
                            end
                            return oldNamecall(self, arg1, Aim.Pos, select(3, ...))
                        end
                    end
                end
            elseif select("#", ...) == 1 and typeof((...)) == "Vector3" and tostring(self) == "RemoteEvent" then
                SkillSend.Seen = SkillSend.Seen + 1
                local now = os.clock()
                if now >= (Aim.EdgeUntil or 0) then
                    local last = SkillSend.Last[self]
                    if last and now - last < SkillSend.Interval then
                        return nil
                    end
                end
                SkillSend.Last[self] = now
            end
        end
        return oldNamecall(self, ...)
    end
    local how = RJRInstallNamecall(namecallHook, function(old) oldNamecall = old end)
    SkillSend.Hook = how
    if how then
        SkillSend.Mode = "namecall"
    elseif type(getgc) == "function" then
        SkillSend.Mode = "aim"
    end
    if getgenv then getgenv().RJRBountySkillSend = SkillSend end
    SkillSendOnCast = RJRMakeSkillSendOnCast(SkillSend, RJRMakeAimThrottle(LocalPlayer), LocalPlayer)
end

local function InstallAimHooks(tool)
    if tool then Aim:RegisterTool(tool) end
    SafeCall(SkillSendOnCast, tool)
    SafeCall(InstallGameMouseHook)
    if SafeCall(InstallMouseModuleHook) then return end
    task.spawn(function()
        local deadline = tick() + 10
        while tick() < deadline do
            if InstallMouseModuleHook() then return end
            task.wait(0.5)
        end
    end)
end

task.spawn(function()
    SafeCall(InstallGameMouseHook)
    for _ = 1, 20 do
        if InstallMouseModuleHook() and Aim.GameHookReady then return end
        SafeCall(InstallGameMouseHook)
        task.wait(0.5)
    end
end)

-- ═══════════════════════════════════════════════════════════════
-- MOVEMENT, CHASE, FX DODGE & PRIORITY ARBITRATION
-- Thứ tự ưu tiên: VEscape > ServerHop > AutoFlee > PortalTP / GravityTP > FXDodge > Chase
-- ═══════════════════════════════════════════════════════════════
local RJR = {
    SnapDist = 115,
    PredictLead = 0.21,
    TweenSpeed = 325,
    OffsetRadius = 19.5,
    OffsetRefresh = 0.14,
    TweenRefreshDist = 3,
    VEscapeActive = false,
    PortalTPActive = false,
    GravityTPActive = false,
    DodgingUntil = 0,
    SkillsEmpty = false,
    TargetTrackPos = nil,
    StreamReqAt = 0,
    UnstreamedLockAt = nil,
    UnstreamedNearAt = nil,
    TargetEngagedAt = nil,
    TargetLowestHP = 1,
    Tween = TweenService
}

local QueueReExecute
local HopActive
local ClearFlightComponents
local ResetTarget
local SetTarget
local StartChase
local StopChase
local StopTween
local NoclipStart
local NoclipStop
local SetCollide
local MoveTo

do
    function StopTween()
        if ActiveTween then
            ActiveTween:Cancel()
            ActiveTween = nil
        end
    end

    local NOCLIP_CORE_NAMES = {
        HumanoidRootPart = true,
        Head = true,
        Torso = true,
        UpperTorso = true,
        LowerTorso = true
    }

    local Noclip = {
        Conn = nil,
        DescConn = nil,
        Char = nil,
        CoreParts = nil,
        ExtraParts = nil,
        NextExtraSweep = 0,
        Saved = nil
    }

    local function NoclipStrip(part, saved)
        if part:IsA("BasePart") and part.CanCollide then
            saved[part] = true
            part.CanCollide = false
        end
    end

    local function RestoreSinglePartInner(part)
        if part.Parent then
            part.CanCollide = true
        end
    end

    local function NoclipRestore(saved)
        if not saved then return end
        for part in pairs(saved) do
            pcall(RestoreSinglePartInner, part)
        end
    end

    local function RegisterNoclipPart(d)
        if not d:IsA("BasePart") then return end
        if NOCLIP_CORE_NAMES[d.Name] then
            Noclip.CoreParts[#Noclip.CoreParts + 1] = d
        else
            Noclip.ExtraParts[#Noclip.ExtraParts + 1] = d
        end
        NoclipStrip(d, Noclip.Saved)
    end

    local function NoclipBind(char)
        NoclipRestore(Noclip.Saved)
        Noclip.Saved = {}
        Noclip.Char = char
        Noclip.CoreParts = {}
        Noclip.ExtraParts = {}
        Noclip.NextExtraSweep = 0
        if Noclip.DescConn then
            Noclip.DescConn:Disconnect()
            Noclip.DescConn = nil
        end
        for _, d in ipairs(char:GetDescendants()) do
            RegisterNoclipPart(d)
        end
        Noclip.DescConn = char.DescendantAdded:Connect(RegisterNoclipPart)
    end

    function NoclipStart()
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
            local core = Noclip.CoreParts
            if core then
                for i = #core, 1, -1 do
                    local part = core[i]
                    if not part.Parent then
                        core[i] = core[#core]
                        core[#core] = nil
                    elseif part.CanCollide then
                        part.CanCollide = false
                    end
                end
            end
            local now = os.clock()
            if now >= Noclip.NextExtraSweep then
                Noclip.NextExtraSweep = now + 0.25
                local extra = Noclip.ExtraParts
                if extra then
                    for i = #extra, 1, -1 do
                        local part = extra[i]
                        if not part.Parent then
                            extra[i] = extra[#extra]
                            extra[#extra] = nil
                        elseif part.CanCollide then
                            part.CanCollide = false
                        end
                    end
                end
            end
        end)
    end

    function NoclipStop()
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
        Noclip.CoreParts = nil
        Noclip.ExtraParts = nil
        Noclip.Saved = nil
    end

    function SetCollide()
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
        local char = SyncLocalCharCache()
        if not char then return false end
        local rt = LocalCharCache.RaceTransformed
        if rt and rt.Parent == char then
            return rt.Value == true
        end
        local now = os.clock()
        if now - LocalCharCache.V4CheckAt >= 0.5 then
            LocalCharCache.V4CheckAt = now
            rt = char:FindFirstChild("RaceTransformed")
            LocalCharCache.RaceTransformed = rt
            return rt ~= nil and rt.Value == true
        end
        return false
    end

    RJR.AccessorySpeeds = { PilotHelmet = 345, HunterCapeBlack = 330 }

    function RJR:Speed()
        local baseSpeed = self:IsV4() and 320 or self.TweenSpeed
        local char = LocalCharCache.Char
        if not char then return baseSpeed end
        local now = os.clock()
        if now - LocalCharCache.AccCheckAt >= 0.5 then
            LocalCharCache.AccCheckAt = now
            local bestAcc = 0
            for name, accSpeed in pairs(self.AccessorySpeeds) do
                local acc = char:FindFirstChild(name)
                if acc and acc:IsA("Accessory") and accSpeed > bestAcc then
                    bestAcc = accSpeed
                end
            end
            LocalCharCache.AccSpeed = bestAcc
        end
        local bonus = LocalCharCache.AccSpeed
        return bonus > baseSpeed and bonus or baseSpeed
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
                if self.WalkPlane.Size == self.WalkApplied then
                    self.WalkPlane.Size = self.WalkOriginal
                end
            end)
            self.WalkPlane, self.WalkOriginal, self.WalkApplied = nil, nil, nil
            self.WaterCheckedAt, self.WaterSampleAt = nil, nil
        end
        if on and plane then
            if self.WalkPlane ~= plane then
                self.WalkPlane, self.WalkOriginal = plane, plane.Size
                self.WalkApplied = Vector3.new(plane.Size.X, plane.Size.Y + 32, plane.Size.Z)
                self.WaterCheckedAt, self.WaterSampleAt = nil, nil
            end
            if plane.Size ~= self.WalkApplied then
                plane.Size = self.WalkApplied
            end
        end
    end

    task.spawn(function()
        while true do
            SafeCall(RJR.ApplyWaterWalk, RJR, Settings.WaterWalk)
            task.wait(2.5)
        end
    end)

    function RJR:WaterSurface()
        local now = os.clock()
        if self.WaterCheckedAt and now - self.WaterCheckedAt < 1 then
            return self.WaterY, self.WaterPlane
        end
        self.WaterCheckedAt = now
        local map = Workspace:FindFirstChild("Map")
        local plane = map and map:FindFirstChild("WaterBase-Plane")
        self.WaterPlane = plane and plane:IsA("BasePart") and plane or nil
        self.WaterY = self.WaterPlane and self.WaterPlane.Position.Y + self.WaterPlane.Size.Y * 0.5 or nil
        return self.WaterY, self.WaterPlane
    end

    function RJR:WaterFloor(pos)
        local surface, plane = self:WaterSurface()
        if surface and pos.Y < surface - 80 then return nil end
        local now = os.clock()
        if self.WaterSampleAt and (now - self.WaterSampleAt) < 0.15 then
            local dx = pos.X - self.WaterSampleX
            local dz = pos.Z - self.WaterSampleZ
            if (dx * dx + dz * dz) < 144 then
                return self.WaterSampleFloor
            end
        end
        local char = LocalPlayer.Character
        if not self.WaterParams or self.WaterFilterChar ~= char then
            self.WaterParams = self.WaterParams or RaycastParams.new()
            self.WaterParams.FilterType = Enum.RaycastFilterType.Exclude
            self.WaterParams.IgnoreWater = false
            self.WaterFilterChar = char
            local excluded = {}
            if char then excluded[#excluded + 1] = char end
            local charsFolder = Workspace:FindFirstChild("Characters")
            if charsFolder then excluded[#excluded + 1] = charsFolder end
            local cam = Workspace.CurrentCamera
            if cam then excluded[#excluded + 1] = cam end
            local origin = Workspace:FindFirstChild("_WorldOrigin")
            if origin then excluded[#excluded + 1] = origin end
            self.WaterParams.FilterDescendantsInstances = excluded
        end
        local top = math.max(pos.Y, surface or pos.Y) + 32
        local hit = Workspace:Raycast(Vector3.new(pos.X, top, pos.Z), Vector3.new(0, -160, 0), self.WaterParams)
        local floor = nil
        if hit and (hit.Material == Enum.Material.Water or hit.Instance == plane) then
            floor = hit.Position.Y + 12
        end
        self.WaterSampleAt = now
        self.WaterSampleX = pos.X
        self.WaterSampleZ = pos.Z
        self.WaterSampleFloor = floor
        return floor
    end

    function RJR:SafeGoal(cf, cruise)
        if not Settings.WaterWalk then return cf end
        local surface = self:WaterSurface()
        local floor
        if cruise and surface and cf.Position.Y >= surface - 80 then
            floor = surface + 12
        elseif not surface or cf.Position.Y < surface + 12 then
            floor = self:WaterFloor(cf.Position)
        end
        if floor and cf.Position.Y < floor then
            return cf + Vector3.new(0, floor - cf.Position.Y, 0)
        end
        return cf
    end

    RJR.Mover = {
        MaxDt = 0.1,
        PullbackDist = 45,
        BoundHRP = nil,
        HRPChildConn = nil
    }

    -- Xóa BodyVelocity / BodyPosition / BodyGyro bằng sự kiện hrp.ChildAdded (không quét mỗi frame)
    local function PurgeForeignMover(child)
        if not child then return end
        local cls = child.ClassName
        if cls ~= "BodyVelocity" and cls ~= "BodyPosition" and cls ~= "BodyGyro" then
            return
        end
        if child.Name:find("AutoBounty", 1, true) then
            return
        end
        if RJR.GravityTPActive or FleeActive or (HopActive and HopActive()) then
            return
        end
        if not (Settings.AutoBounty or ChaseActive or RJR.Mover.Tween ~= nil) then
            return
        end
        if cls == "BodyGyro" then
            pcall(function() child.MaxTorque = Vector3.zero end)
        else
            pcall(function() child.MaxForce = Vector3.zero end)
        end
        task.defer(function()
            if child and child.Parent and not RJR.GravityTPActive and not FleeActive then
                pcall(function() child:Destroy() end)
            end
        end)
    end

    function RJR.Mover:UnbindHRP()
        if self.HRPChildConn then
            self.HRPChildConn:Disconnect()
            self.HRPChildConn = nil
        end
        self.BoundHRP = nil
    end

    function RJR.Mover:BindHRP(hrp)
        if not hrp then
            self:UnbindHRP()
            return
        end
        if self.BoundHRP == hrp and self.HRPChildConn then
            return
        end
        self:UnbindHRP()
        self.BoundHRP = hrp
        for _, child in ipairs(hrp:GetChildren()) do
            PurgeForeignMover(child)
        end
        self.HRPChildConn = hrp.ChildAdded:Connect(PurgeForeignMover)
    end

    if LocalPlayer.Character then
        local initHRP = LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
        if initHRP then RJR.Mover:BindHRP(initHRP) end
    end
    LocalPlayer.CharacterAdded:Connect(function(char)
        RJR.Mover:UnbindHRP()
        task.spawn(function()
            local newHRP = char:FindFirstChild("HumanoidRootPart") or char:WaitForChild("HumanoidRootPart", 8)
            if newHRP and char == LocalPlayer.Character then
                RJR.Mover:BindHRP(newHRP)
            end
        end)
    end)

    -- Nội suy vị trí thuần trong bộ nhớ Luau (Vector3 stack value), KHÔNG tạo hay ghi Part vào Workspace mỗi frame
    function RJR.Mover:Step(deltaTime)
        local tween = self.Tween
        if not tween or tween.PlaybackState ~= Enum.PlaybackState.Playing then return end

        -- Thứ tự ưu tiên di chuyển: VEscape > ServerHop > AutoFlee > PortalTP / GravityTP > FXDodge > Chase
        if RJR.VEscapeActive or (HopActive and HopActive()) or FleeActive or RJR.PortalTPActive or RJR.GravityTPActive then
            tween:Cancel()
            return
        end

        local char = SyncLocalCharCache()
        local hrp = LocalCharCache.HRP
        local hum = LocalCharCache.Hum
        if not hrp or char ~= self.Char or not hum or hum.Health <= 0 then
            tween:Cancel()
            return
        end

        if hum.PlatformStand then
            hum.PlatformStand = false
        end

        local cur = self.CurrentPos or hrp.Position
        if self.LastSet then
            local pullDelta = hrp.Position - self.LastSet
            if pullDelta:Dot(pullDelta) > 1225 then
                cur = hrp.Position
            end
        end

        local goal = self.Goal
        local goalPos = goal.Position
        local delta = goalPos - cur
        local dist = delta.Magnitude
        local step = self.Speed * math.min(deltaTime or (1 / 60), self.MaxDt)
        local nextPos
        if dist <= step or dist < 1e-4 then
            nextPos = goalPos
        else
            nextPos = cur + (delta / dist) * step
        end

        -- Xoay ngang thân nhân vật (100% thẳng đứng Y = nextPos.Y, không nghiêng chúc làm gãy hitbox) hướng thẳng vào tọa độ đón đầu của địch
        local nextCF
        local tRoot = CurrentTargetRoot
        local lookPos = (tRoot and tRoot.Parent and (RJR.DodgingUntil or 0) <= tick())
            and (Aim.Position or tRoot.Position) or nil
        if lookPos then
            local dx = lookPos.X - nextPos.X
            local dz = lookPos.Z - nextPos.Z
            if (dx * dx + dz * dz) > 0.06 then
                nextCF = CFrame.lookAt(nextPos, Vector3.new(lookPos.X, nextPos.Y, lookPos.Z))
            else
                nextCF = (dist <= step or dist < 1e-4) and goal or (goal.Rotation + nextPos)
            end
        else
            nextCF = (dist <= step or dist < 1e-4) and goal or (goal.Rotation + nextPos)
        end

        self.CurrentPos = nextPos
        self.LastSet = nextPos
        hrp.CFrame = nextCF
        hrp.AssemblyLinearVelocity = Vector3.zero
        hrp.AssemblyAngularVelocity = Vector3.zero
    end

    function RJR.Mover:Start(hrp, cf, speed)
        self:BindHRP(hrp)
        local mover = self
        local tween = { PlaybackState = Enum.PlaybackState.Playing }
        function tween:Cancel()
            if self.PlaybackState == Enum.PlaybackState.Playing then
                self.PlaybackState = Enum.PlaybackState.Cancelled
            end
            if mover.Tween == self then
                mover.Tween = nil
                if mover.Conn then
                    mover.Conn:Disconnect()
                    mover.Conn = nil
                end
            end
        end
        self.Tween = tween
        self.Char = LocalPlayer.Character
        self.Goal = cf
        self.Speed = speed
        self.CurrentPos = hrp.Position
        self.LastSet = nil
        if self.Part then
            pcall(function(p) p:Destroy() end, self.Part)
            self.Part = nil
        end
        if not self.Conn then
            self.Conn = RunService.Stepped:Connect(function(_, deltaTime)
                SafeCall(mover.Step, mover, deltaTime)
            end)
        end
        return tween
    end

    function MoveTo(cf, speed)
        if RJR.VEscapeActive or (HopActive and HopActive()) or FleeActive or RJR.PortalTPActive or RJR.GravityTPActive then
            StopTween()
            return
        end
        local hrp = GetHRP(LocalPlayer)
        local hum = GetHumanoid(LocalPlayer)
        if not hrp or not hum or hum.Health <= 0 then return end
        speed = math.max(tonumber(speed) or RJR:Speed(), 1)
        cf = RJR:SafeGoal(cf, (cf.Position - hrp.Position).Magnitude > RJR:SnapRange())
        local mover = RJR.Mover
        if ActiveTween and ActiveTween == mover.Tween and ActiveTween.PlaybackState == Enum.PlaybackState.Playing then
            mover.Goal = cf
            mover.Speed = speed
            TweenTargetPos = cf.Position
            RJR.ActiveTweenSpeed = speed
            return
        end
        StopTween()
        ActiveTween = mover:Start(hrp, cf, speed)
        TweenTargetPos = cf.Position
        RJR.ActiveTweenSpeed = speed
        NoclipStart()
    end

    local CombatVerticalY = 23
    local HighBandToggle = false
    local LastCombatHP = nil
    local HurtEvadeUntil = 0

    local function RandomOffset()
        local now = tick()
        local myHum = GetHumanoid(LocalPlayer)
        local tookHit = false
        if myHum then
            -- Vừa mất máu thực (> 1.4% MaxHP ~ 190 máu) thì giật đảo 180 độ thoát chuỗi đòn địch ngay lập tức
            local hitThreshold = math.max((myHum.MaxHealth or 13500) * 0.014, 175)
            if LastCombatHP and (LastCombatHP - myHum.Health) >= hitThreshold then
                tookHit = true
                HurtEvadeUntil = now + 0.42
            end
            LastCombatHP = myHum.Health
        end

        if tookHit or now >= NextOffsetRefresh then
            local stepAng = tookHit and Random:NextNumber(2.65, 3.65) or Random:NextNumber(1.85, 3.35)
            OffsetAngle = OffsetAngle + stepAng
            HighBandToggle = not HighBandToggle
            -- Luôn lượn ở tầng không an toàn Y +19..+31 phía trên đầu địch khi không bấm skill (ngoài tầm M1 14-18 studs & AoE mặt đất của địch, nhưng vẫn nằm trọn trong tầm FastAttack 58 studs của mình)
            CombatVerticalY = HighBandToggle and Random:NextNumber(19.0, 24.0) or Random:NextNumber(25.0, 31.0)
            NextOffsetRefresh = now + RJR.OffsetRefresh
        end

        -- Ưu tiên 1: Đang nạp/xả chiêu VÀ suốt 0.24s sau khi nhả phím -> lao thẳng xuống ép sát 3.5 studs vào tâm đón đầu để nổ trọn 100% sát thương
        local casting = SkillHolding or ((now - LastSkillCastTime) < 0.24)
        if casting then
            return Vector3.new(math.cos(OffsetAngle) * 3.5, 2.0, math.sin(OffsetAngle) * 3.5), true, false
        end

        -- Ưu tiên 2: Vừa trúng đòn -> bật vọt ra bán kính 25, Y +34 (~42 studs, cắt đứt 100% combo địch mà FastAttack 58 studs của mình vẫn đánh tới)
        if now < HurtEvadeUntil then
            return Vector3.new(math.cos(OffsetAngle) * 25.0, 33.5 + math.sin(now * 6) * 3.0, math.sin(OffsetAngle) * 25.0), false, true
        end

        -- Ưu tiên 3: Hit-and-Run trên cao (~31-35 studs 3D): địch dưới đất vung M1/chiêu toàn hụt, còn mình vẫn bào máu & phá Ken liên tục từ trên không
        local radius = RJR.SkillsEmpty and 22.0 or RJR.OffsetRadius
        return Vector3.new(math.cos(OffsetAngle) * radius, CombatVerticalY, math.sin(OffsetAngle) * radius), false, false
    end

    local FXDodge = {
        Until = 0,
        CooldownUntil = 0,
        Goal = nil,
        SideFlip = 1,
        Range = 125,
        Duration = 0.28,
        Cooldown = 0.80,
        SideDist = 44,
        UpDist = 34
    }

    do
        local BoundRemotes = setmetatable({}, { __mode = "k" })
        local CachedDodgeLookup, CachedDodgeAt = nil, 0

        local function BuildDodgeLookup()
            local now = os.clock()
            if now - CachedDodgeAt < 3 then
                return CachedDodgeLookup
            end
            CachedDodgeAt = now

            local list = Settings.DodgeSkills
            if type(list) ~= "table" or next(list) == nil then
                CachedDodgeLookup = nil
                return nil
            end
            local direct = {}
            local prefix = {}
            local hasAny = false
            for k, v in pairs(list) do
                local entry = (type(v) == "string" and v) or (v == true and type(k) == "string" and k) or nil
                if entry and entry ~= "" then
                    local low = entry:lower()
                    direct[low] = true
                    hasAny = true
                    local dotPos = low:find(".", 1, true)
                    if dotPos and dotPos > 1 and dotPos < #low then
                        local pfx = low:sub(1, dotPos - 1)
                        local sfx = low:sub(dotPos + 1)
                        local bucket = prefix[pfx]
                        if not bucket then
                            bucket = {}
                            prefix[pfx] = bucket
                        end
                        bucket[sfx] = true
                    end
                end
            end
            CachedDodgeLookup = hasAny and { Direct = direct, Prefix = prefix } or nil
            return CachedDodgeLookup
        end

        local function ExtractPosition(val)
            local tv = typeof(val)
            if tv == "Vector3" then return val end
            if tv == "CFrame" then return val.Position end
            if tv == "Instance" then
                if val:IsA("BasePart") then return val.Position end
                if val:IsA("Model") then
                    local root = val:FindFirstChild("HumanoidRootPart") or val.PrimaryPart
                    if root then return root.Position end
                elseif val:IsA("Player") then
                    local root = GetHRP(val)
                    if root then return root.Position end
                end
            end
            return nil
        end

        local function IsSelfCaster(val)
            if not val then return false end
            local myChar = LocalCharCache.Char or LocalPlayer.Character
            if val == LocalPlayer or val == myChar then return true end
            if typeof(val) == "Instance" and myChar and val:IsDescendantOf(myChar) then
                return true
            end
            if type(val) == "string" and val == LocalPlayer.Name then return true end
            return false
        end

        local CASTER_KEYS = { "Character", "Caster", "Owner", "Player", "User", "Source" }
        local POS_KEYS = { "CFrame", "Position", "Pos", "Origin", "Start", "Root", "Part" }

        local function MatchDodgeEvent(lookup, ...)
            local n = select("#", ...)
            if n == 0 then return false, nil end

            local direct = lookup.Direct
            local prefix = lookup.Prefix
            local matched = false
            local originPos = nil
            local arg1 = select(1, ...)
            local arg2 = n >= 2 and select(2, ...) or nil

            if type(arg1) == "string" then
                local a1 = arg1:lower()
                if direct[a1] then
                    matched = true
                elseif type(arg2) == "string" then
                    local subMap = prefix[a1]
                    if subMap and subMap[arg2:lower()] then
                        matched = true
                    end
                end
            end

            local hasTableArg = false
            if not matched then
                for i = 1, n do
                    if type(select(i, ...)) == "table" then
                        hasTableArg = true
                        break
                    end
                end
                if not hasTableArg then
                    return false, nil
                end
            end

            for i = 1, n do
                local v = select(i, ...)
                if IsSelfCaster(v) then return false, nil end
                if not originPos then originPos = ExtractPosition(v) end

                if type(v) == "table" then
                    for _, key in ipairs(CASTER_KEYS) do
                        local cv = v[key]
                        if cv ~= nil then
                            if IsSelfCaster(cv) then return false, nil end
                            if not originPos then originPos = ExtractPosition(cv) end
                        end
                    end
                    if not originPos then
                        for _, key in ipairs(POS_KEYS) do
                            local pv = v[key]
                            if pv ~= nil then
                                originPos = ExtractPosition(pv)
                                if originPos then break end
                            end
                        end
                    end
                    if not matched then
                        local eff = v.Effect or v.Module or v.Tool or v.Name
                        local sub = v.Skill or v.Action or v.SubEffect or v.Type or v.Move
                        if type(eff) == "string" then
                            local el = eff:lower()
                            if direct[el] then
                                matched = true
                            elseif type(sub) == "string" then
                                local subMap = prefix[el]
                                if subMap and subMap[sub:lower()] then
                                    matched = true
                                end
                            end
                        end
                        if not matched and type(sub) == "string" and direct[sub:lower()] then
                            matched = true
                        end
                    end
                end
            end

            return matched, originPos
        end

        local function TriggerDodge(originPos)
            if not Settings.AutoBounty
                or RJR.VEscapeActive
                or (HopActive and HopActive())
                or FleeActive
                or RJR.PortalTPActive
                or RJR.GravityTPActive then
                return
            end
            local now = tick()
            if now < FXDodge.CooldownUntil then return end

            local myHRP = GetHRP(LocalPlayer)
            if not myHRP then return end

            local threatPos = originPos or (CurrentTargetRoot and CurrentTargetRoot.Parent and CurrentTargetRoot.Position)
            if not threatPos then return end

            local delta = myHRP.Position - threatPos
            if delta.Magnitude > FXDodge.Range then return end

            local flat = Vector3.new(delta.X, 0, delta.Z)
            if flat.Magnitude < 1 then
                flat = Vector3.new(1, 0, 0)
            else
                flat = flat.Unit
            end
            FXDodge.SideFlip = -FXDodge.SideFlip
            local side = Vector3.new(-flat.Z, 0, flat.X) * FXDodge.SideFlip
            local dodgePos = myHRP.Position + side * FXDodge.SideDist + flat * 14 + Vector3.new(0, FXDodge.UpDist, 0)

            FXDodge.Goal = RJR:SafeGoal(myHRP.CFrame.Rotation + dodgePos, false)
            FXDodge.Until = now + FXDodge.Duration
            FXDodge.CooldownUntil = now + FXDodge.Cooldown
            RJR.DodgingUntil = FXDodge.Until
        end

        local function BindFXRemote(obj)
            if not obj or BoundRemotes[obj] then return end
            if not (obj:IsA("RemoteEvent") or obj:IsA("UnreliableRemoteEvent")) then return end
            local n = obj.Name:lower()
            if not (n:find("effect", 1, true) or n:find("fx", 1, true) or n == "comme") then return end
            BoundRemotes[obj] = true
            pcall(function()
                obj.OnClientEvent:Connect(function(...)
                    if not Settings.AutoBounty or tick() < FXDodge.CooldownUntil then return end
                    local lookup = BuildDodgeLookup()
                    if not lookup then return end
                    local hit, pos = MatchDodgeEvent(lookup, ...)
                    if hit then
                        TriggerDodge(pos)
                    end
                end)
            end)
        end

        BindFXRemote(CommE)
        local fxContainers = {
            ReplicatedStorage:FindFirstChild("Remotes"),
            Net,
            ReplicatedStorage:FindFirstChild("Effect"),
            ReplicatedStorage:FindFirstChild("FX")
        }
        for _, container in ipairs(fxContainers) do
            if container then
                for _, child in ipairs(container:GetChildren()) do
                    BindFXRemote(child)
                end
                container.DescendantAdded:Connect(BindFXRemote)
            end
        end
        -- Quét sâu bất đồng bộ theo ngân sách 0.45ms/frame thay vì gọi GetDescendants() đồng bộ trên 20.000 phần tử Effect/FX lúc khởi chạy
        task.spawn(function()
            task.wait(0.2)
            local t0 = os.clock()
            local ops = 0
            for _, container in ipairs(fxContainers) do
                if container and container.Parent then
                    local stack = { container }
                    local top = 1
                    while top > 0 do
                        local node = stack[top]
                        stack[top] = nil
                        top -= 1
                        if node and node.Parent then
                            if node ~= container then
                                BindFXRemote(node)
                            end
                            local children = node:GetChildren()
                            for i = 1, #children do
                                top += 1
                                stack[top] = children[i]
                            end
                        end
                        ops += 1
                        if ops >= 40 then
                            ops = 0
                            if (os.clock() - t0) >= 0.00045 then
                                task.wait()
                                t0 = os.clock()
                            end
                        end
                    end
                end
            end
        end)
    end

    local function ChaseStep()
        local myHRP = GetHRP(LocalPlayer)
        local myHum = GetHumanoid(LocalPlayer)
        if not myHRP or not myHum or myHum.Health <= 0 then
            StopTween()
            if not RJR.VEscapeActive then
                NoclipStop()
            end
            return
        end

        local targetRoot = CurrentTarget
            and CurrentTarget.Character
            and CurrentTarget.Character:FindFirstChild("HumanoidRootPart")
        if not targetRoot then
            targetRoot = CurrentTargetRoot
        end
        if not targetRoot or not targetRoot.Parent then
            local trackPos = CurrentTarget and RJR.TargetTrackPos or nil
            if trackPos
                and not RJR.VEscapeActive
                and not (HopActive and HopActive())
                and not FleeActive
                and not RJR.PortalTPActive
                and not RJR.GravityTPActive then
                AimPredictor:Reset()
                MoveTo(CFrame.new(trackPos + Vector3.new(0, 24, 0)), RJR:Speed())
                return
            end
            if tick() >= FleeGraceUntil then
                StopTween()
                if not RJR.VEscapeActive then
                    NoclipStop()
                end
            end
            AimPredictor:Reset()
            return
        end
        CurrentTargetRoot = targetRoot

        local rPos = targetRoot.Position
        local predictedPos, targetVel = AimPredictor:GetPredictedPosition(targetRoot, myHRP, 1)
        predictedPos = predictedPos or rPos
        Aim.Part = targetRoot
        Aim.Position = predictedPos
        Aim.Pos = Aim:BuildHitCF(predictedPos, myHRP)
        Aim.LiveRootPos = rPos
        Aim.LiveHitTable[1] = targetRoot
        Aim.LiveInGunRange = (rPos - myHRP.Position).Magnitude < 235

        -- Dừng MoveTo khi VEscape / ServerHop / AutoFlee / PortalTP / GravityTP đang bật
        if RJR.VEscapeActive
            or (HopActive and HopActive())
            or FleeActive
            or RJR.PortalTPActive
            or RJR.GravityTPActive then
            StopTween()
            if not RJR.VEscapeActive then
                NoclipStop()
            end
            return
        end

        -- Không để FXDodge tự giật nhân vật bay ra xa giữa lúc mình đang bấm xả chiêu sát người địch (trừ khi máu đã xuống <= 55%)
        local myHPFrac = myHum.MaxHealth > 0 and (myHum.Health / myHum.MaxHealth) or 1
        if FXDodge.Until > tick() and FXDodge.Goal and (not SkillHolding or myHPFrac <= 0.55) then
            MoveTo(FXDodge.Goal, math.max(RJR:Speed() * 1.45, 380))
            return
        end

        local offsetVec, isCastingSnap, isHurtEvade = RandomOffset()
        local baseSpd = RJR:Speed()
        local flatSpd = targetVel and Vector3.new(targetVel.X, 0, targetVel.Z).Magnitude or 0
        local chaseSpd = flatSpd > 95 and math.min(flatSpd + 115, 365) or math.max(baseSpd, 338)
        if isHurtEvade then
            chaseSpd = math.max(chaseSpd, 365)
        elseif isCastingSnap then
            chaseSpd = math.max(chaseSpd, 355)
        end

        local standPos = predictedPos + offsetVec
        local dx = predictedPos.X - standPos.X
        local dz = predictedPos.Z - standPos.Z
        local goalCF = (dx * dx + dz * dz) > 0.06
            and CFrame.lookAt(standPos, Vector3.new(predictedPos.X, standPos.Y, predictedPos.Z))
            or CFrame.new(standPos)
        MoveTo(goalCF, chaseSpd)
    end

    function StartChase()
        if ChaseActive then return end
        ChaseActive = true
        ChaseConnection = RunService.Stepped:Connect(function()
            if not Settings.AutoBounty or not ChaseActive then return end
            SafeCall(ChaseStep)
        end)
    end

    function StopChase()
        ChaseActive = false
        if ChaseConnection then
            ChaseConnection:Disconnect()
            ChaseConnection = nil
        end
        StopTween()
        NoclipStop()
        SetCollide()
        AimPredictor:Reset()
    end

    ResetTarget = function()
        Stay.Combat = {}
        CurrentTarget = nil
        CurrentTargetRoot = nil
        RJR.TargetTrackPos = nil
        RJR.UnstreamedLockAt = nil
        RJR.UnstreamedNearAt = nil
        RJR.TargetEngagedAt = nil
        RJR.TargetLowestHP = 1
        AimPredictor:Reset()
        UpdateAimTarget()
        StopTween()
        TargetLostTime = tick()
    end

    SetTarget = function(plr)
        if not plr or LockGuard.IsBlacklisted(plr) then return false end
        LockGuard.RegisterLock(plr)
        CurrentTarget = plr
        Stay.Combat = {}
        Stay:UpdateEngagement(plr)
        local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") or nil
        CurrentTargetRoot = root
        if root then
            RJR.TargetTrackPos = root.Position
        elseif plr.Character then
            local okP, cf = pcall(plr.Character.GetPivot, plr.Character)
            RJR.TargetTrackPos = okP and cf and cf.Position or nil
        else
            RJR.TargetTrackPos = nil
        end
        RJR.UnstreamedLockAt = root and nil or tick()
        RJR.UnstreamedNearAt = nil
        RJR.TargetEngagedAt = nil
        RJR.TargetLowestHP = 1
        AimPredictor:Reset()
        TargetInvalidSince = nil
        TargetLockStart = tick()
        StopTween()
        return true
    end
end

-- ═══════════════════════════════════════════════════════════════
-- FLIGHT, COMBAT RISK & FILTER RANGES
-- ═══════════════════════════════════════════════════════════════
local SetCharNoclip
local FlyMoveTo
local FlyStop
local FleeUpLogic
local GetCombatStatus
local IsBountyAtRisk
local HopMinPlayers, HopMaxPlayers = 1, 12
local HopMinBounty, HopMaxBounty = 0, 999999999

do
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

    function SetCharNoclip(char, enabled)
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
        return 1 + (progress * progress)
    end

    function FlyMoveTo(pos)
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

    function FlyStop()
        ResetDescentState()
        if Flight.Velocity then
            Flight.Velocity.VectorVelocity = Vector3.zero
        end
    end

    function FleeUpLogic()
        pcall(function()
            local char = LocalPlayer.Character
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            if not hum or not hrp or hum.Health <= 0 then return end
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

    local CombatEvent = nil
    pcall(function()
        CommE.OnClientEvent:Connect(function(kind, inCombat, noRisk)
            if kind == "InCombat" then
                CombatEvent = { InCombat = inCombat == true, Risk = inCombat == true and not noRisk }
            end
        end)
    end)

    local Localizer = nil
    task.spawn(function()
        pcall(function() Localizer = require(ReplicatedStorage.Localization.AutoLocalizer) end)
    end)
    local RISK_WORDS = { "at risk", "risco", "riesgo", "danger" }

    local function LabelHasRisk(label)
        local texts = { label.Text }
        if Localizer and Localizer.getSource then
            local ok, src = pcall(Localizer.getSource, label)
            if ok and type(src) == "string" then texts[2] = src end
        end
        local risky = true
        for _, text in ipairs(texts) do
            local lower, hit = string.lower(text), false
            for _, w in ipairs(RISK_WORDS) do
                if string.find(lower, w, 1, true) then hit = true break end
            end
            risky = risky and hit
        end
        return risky
    end

    function GetCombatStatus()
        local mainUI = LocalPlayer:FindFirstChild("PlayerGui") and LocalPlayer.PlayerGui:FindFirstChild("Main")
        local bottomHUD = mainUI and mainUI:FindFirstChild("BottomHUDList")
        local inCombatUI = bottomHUD and bottomHUD:FindFirstChild("InCombat")
        local inCombat, risk
        if CombatEvent then
            inCombat, risk = CombatEvent.InCombat, CombatEvent.Risk
        else
            inCombat = inCombatUI ~= nil and inCombatUI.Visible
            local label = inCombat and (inCombatUI:IsA("TextLabel") and inCombatUI
                or inCombatUI:FindFirstChildWhichIsA("TextLabel", true))
            risk = label and LabelHasRisk(label) or false
        end
        if risk then return "BountyAtRisk" end
        if IsMarineTeam() and IsMarineBountyRiskUI() then return "BountyAtRisk" end
        return inCombat and "InCombatNoRisk" or "NotInCombat"
    end

    local CombatCache, CombatCacheTime = "NotInCombat", 0
    function IsBountyAtRisk()
        local now = os.clock()
        if now - CombatCacheTime >= 0.5 then
            CombatCacheTime = now
            CombatCache = GetCombatStatus()
        end
        return CombatCache == "BountyAtRisk"
    end
end

ApplyPlayerRange = function(label)
    local a, b = tostring(label):match("(%d+)%-(%d+)")
    HopMinPlayers = tonumber(a) or 1
    HopMaxPlayers = tonumber(b) or 12
end
ApplyPlayerRange(Settings.HopPlayerRange)

ApplyBountyRange = function(label)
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

local function FormatNumber(n)
    local s = tostring(math.floor(tonumber(n) or 0))
    local left, num, right = s:match("^([^%d]*%d)(%d*)(.-)$")
    return left .. (num:reverse():gsub("(%d%d%d)", "%1,"):reverse()) .. right
end

-- ═══════════════════════════════════════════════════════════════
-- HUD APPLE STYLE + DYNAMIC ISLAND FPS + SPARKLINE + WEBHOOK
-- ═══════════════════════════════════════════════════════════════
local HUD = {}

do
    local function SetupHUD()
        local UserInputService = game:GetService("UserInputService")
        local SessionHttp = game:GetService("HttpService")
        local SESSION_FOLDER = "AutoBountyMain"
        local SESSION_FILE = string.format(
            "%s/session_%s_%s.json",
            SESSION_FOLDER,
            tostring(LocalPlayer and LocalPlayer.Name or "unknown"):gsub("[^%w_%-]", "_"),
            tostring(LocalPlayer and LocalPlayer.UserId or 0)
        )

        local function LoadSessionState()
            if type(isfile) ~= "function" or type(readfile) ~= "function" or not isfile(SESSION_FILE) then
                return 0, 0
            end
            local ok, raw = pcall(readfile, SESSION_FILE)
            if not ok or type(raw) ~= "string" or raw == "" then return 0, 0 end
            local ok2, data = pcall(function() return SessionHttp:JSONDecode(raw) end)
            if not ok2 or type(data) ~= "table" then return 0, 0 end
            -- Chỉ nối tiếp phiên nếu lần lưu gần nhất cách đây dưới 10 phút (hop server / chuyển Sea)
            if (os.time() - (tonumber(data.SavedAt) or 0)) > 600 then
                return 0, 0
            end
            return tonumber(data.RunTime) or 0, tonumber(data.Earned) or 0
        end

        local savedRunTime, savedEarned = LoadSessionState()
        local SCRIPT_START_TICK = tick()
        local RunTimeCarry = tonumber(getgenv and getgenv().AutoBountyRunTime) or savedRunTime
        local EarnedCarry = tonumber(getgenv and getgenv().AutoBountyEarned) or savedEarned
        local BountyBase = nil
        local BountyPending = nil
        local BountyTeam = nil
        local TeamReadySince = nil
        local LastEarned = EarnedCarry

        local function GetMyBounty()
            local stats = LocalPlayer:FindFirstChild("leaderstats")
            local value = stats and stats:FindFirstChild("Bounty/Honor")
            return value and tonumber(value.Value) or nil
        end

        local function IsTeamReadyForBounty()
            local team = LocalPlayer.Team
            if not team then return false end
            if Settings.SelectTeam and Settings.SelectTeam ~= "" and team.Name ~= Settings.SelectTeam then
                return false
            end
            return LocalPlayer.Character ~= nil
        end

        local function GetRunTime()
            return RunTimeCarry + (tick() - SCRIPT_START_TICK)
        end

        local function GetBountyBase()
            local current = GetMyBounty()
            if not current then return nil end

            if not IsTeamReadyForBounty() then
                BountyPending = nil
                TeamReadySince = nil
                return BountyBase
            end

            local teamName = LocalPlayer.Team and LocalPlayer.Team.Name or nil

            if BountyBase ~= nil then
                if BountyTeam ~= nil and teamName ~= BountyTeam then
                    EarnedCarry = LastEarned
                    BountyBase = nil
                    BountyPending = nil
                    BountyTeam = teamName
                    TeamReadySince = tick()
                elseif BountyBase <= 0 and current > 500000 then
                    BountyBase = current
                    BountyTeam = teamName
                    return BountyBase
                else
                    return BountyBase
                end
            end

            TeamReadySince = TeamReadySince or tick()

            if current <= 0 and (tick() - TeamReadySince) < 15 then
                BountyPending = nil
                return nil
            end

            if BountyPending == current then
                BountyBase = current
                BountyTeam = teamName
            else
                BountyPending = current
                return nil
            end
            return BountyBase
        end

        local function GetEarnedBounty()
            local current = GetMyBounty()
            if not current then return LastEarned end
            local base = GetBountyBase()
            if base == nil then return LastEarned end

            local sessionDelta = current - base
            if sessionDelta > 500000 and base <= 0 then
                BountyBase = current
                sessionDelta = 0
            end

            LastEarned = EarnedCarry + sessionDelta
            return LastEarned
        end

        local function FormatRunTime(seconds)
            seconds = math.max(math.floor(tonumber(seconds) or 0), 0)
            local h = math.floor(seconds / 3600)
            local m = math.floor(seconds % 3600 / 60)
            local s = seconds % 60
            return string.format("%02d:%02d:%02d", h, m, s)
        end

        local function GetInfoPanelParent()
            local parent
            pcall(function()
                if type(gethui) == "function" then parent = gethui() end
            end)
            if parent then return parent end
            local ok, core = pcall(function() return game:GetService("CoreGui") end)
            if ok and core then return core end
            return LocalPlayer:FindFirstChild("PlayerGui")
        end

        local WebhookSessionKills = 0
        local SessionStartTick = tick()
        local WebhookLastKillClock = 0
        local WebhookLastBountySnapshot = nil

        local function CreateInfoPanel()
            local parent = GetInfoPanelParent()
            if not parent then return nil end
            local existing = parent:FindFirstChild("AutoBountyInfoPanel")
            if existing then existing:Destroy() end

            local gui = Instance.new("ScreenGui")
            gui.Name = "AutoBountyInfoPanel"
            gui.ResetOnSpawn = false
            gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
            gui.DisplayOrder = 100
            gui.Parent = parent

            local cleanupConns = {}
            local function trackConn(conn)
                cleanupConns[#cleanupConns + 1] = conn
                return conn
            end
            gui.Destroying:Connect(function()
                for _, conn in ipairs(cleanupConns) do
                    pcall(function() conn:Disconnect() end)
                end
            end)

            -- Bảng màu chuẩn Apple iOS / macOS Light Mode
            local C = {
                Surface = Color3.fromRGB(245, 245, 247),
                Card = Color3.fromRGB(255, 255, 255),
                SecondaryFill = Color3.fromRGB(242, 242, 247),
                Ink = Color3.fromRGB(28, 28, 30),
                HeroInk = Color3.fromRGB(17, 17, 19),
                Muted = Color3.fromRGB(142, 142, 147),
                Hairline = Color3.fromRGB(224, 224, 232),
                PillStroke = Color3.fromRGB(209, 209, 214),
                Blue = Color3.fromRGB(10, 110, 245),
                Indigo = Color3.fromRGB(88, 86, 214),
                BlueSoft = Color3.fromRGB(235, 242, 255),
                BlueText = Color3.fromRGB(18, 92, 214),
                Green = Color3.fromRGB(52, 199, 89),
                Orange = Color3.fromRGB(255, 149, 0),
                Red = Color3.fromRGB(255, 59, 48),
                GoldBadge = Color3.fromRGB(204, 154, 14),
                GoldText = Color3.fromRGB(190, 138, 10),
                Obsidian = Color3.fromRGB(28, 28, 30),
                DiscordBg = Color3.fromRGB(238, 240, 255),
                DiscordText = Color3.fromRGB(79, 91, 213),
                White = Color3.fromRGB(255, 255, 255)
            }

            local function addCorner(obj, radius)
                local c = Instance.new("UICorner")
                c.CornerRadius = radius
                c.Parent = obj
                return c
            end

            local function addStroke(obj, color, thickness, transparency)
                local s = Instance.new("UIStroke")
                s.Color = color or C.Hairline
                s.Thickness = thickness or 1
                s.Transparency = transparency or 0.2
                s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
                s.Parent = obj
                return s
            end

            local function label(parentObj, name, value, pos, size, fontSize, color, font, align)
                local l = Instance.new("TextLabel")
                l.Name = name
                l.BackgroundTransparency = 1
                l.Position = pos
                l.Size = size
                if typeof(font) == "EnumItem" then
                    l.Font = font
                else
                    l.Font = font and Enum.Font.GothamBold or Enum.Font.GothamMedium
                end
                l.Text = value
                l.TextSize = fontSize
                l.TextColor3 = color
                l.TextXAlignment = align or Enum.TextXAlignment.Left
                l.TextYAlignment = Enum.TextYAlignment.Center
                l.Parent = parentObj
                return l
            end

            local function pillButton(parentObj, name, value, pos, size, bgColor, textColor, strokeColor, callback)
                local b = Instance.new("TextButton")
                b.Name = name
                b.Position = pos
                b.Size = size
                b.BackgroundColor3 = bgColor
                b.BorderSizePixel = 0
                b.Text = value
                b.TextColor3 = textColor
                b.Font = Enum.Font.GothamBold
                b.TextSize = 11
                b.AutoButtonColor = false
                b.Parent = parentObj
                addCorner(b, UDim.new(1, 0))
                if strokeColor then
                    addStroke(b, strokeColor, 1, 0.18)
                end

                local btnScale = Instance.new("UIScale")
                btnScale.Scale = 1
                btnScale.Parent = b

                local origColor = bgColor
                b.MouseEnter:Connect(function()
                    if not b:GetAttribute("LockedColor") then
                        local r = math.clamp(origColor.R * 255 - 10, 0, 255)
                        local g = math.clamp(origColor.G * 255 - 10, 0, 255)
                        local bl = math.clamp(origColor.B * 255 - 10, 0, 255)
                        TweenService:Create(b, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                            BackgroundColor3 = Color3.fromRGB(r, g, bl)
                        }):Play()
                    end
                    TweenService:Create(btnScale, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                        Scale = 1.02
                    }):Play()
                end)
                b.MouseLeave:Connect(function()
                    if not b:GetAttribute("LockedColor") then
                        TweenService:Create(b, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                            BackgroundColor3 = origColor
                        }):Play()
                    end
                    TweenService:Create(btnScale, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                        Scale = 1
                    }):Play()
                end)
                b.MouseButton1Down:Connect(function()
                    TweenService:Create(btnScale, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                        Scale = 0.95
                    }):Play()
                end)
                b.MouseButton1Up:Connect(function()
                    TweenService:Create(btnScale, TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
                        Scale = 1
                    }):Play()
                end)
                b.MouseButton1Click:Connect(function()
                    pcall(callback)
                end)
                return b
            end

            -- Container chính (Apple macOS / iOS Widget)
            local panel = Instance.new("Frame")
            panel.Name = "Main"
            panel.AnchorPoint = Vector2.new(0.5, 0.5)
            panel.Size = UDim2.fromOffset(484, 404)
            panel.Position = UDim2.new(0.5, 0, 0.5, 0)
            panel.BackgroundColor3 = C.Surface
            panel.BorderSizePixel = 0
            panel.Parent = gui
            addCorner(panel, UDim.new(0, 24))
            local mainStroke = addStroke(panel, C.PillStroke, 1, 0.2)
            local strokeGrad = Instance.new("UIGradient")
            strokeGrad.Rotation = 135
            strokeGrad.Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
                ColorSequenceKeypoint.new(0.5, Color3.fromRGB(210, 214, 224)),
                ColorSequenceKeypoint.new(1, Color3.fromRGB(235, 238, 245))
            })
            strokeGrad.Parent = mainStroke

            local panelScale = Instance.new("UIScale")
            panelScale.Scale = 0.92
            panelScale.Parent = panel

            local shadow = Instance.new("Frame")
            shadow.Name = "SoftShadow"
            shadow.Size = UDim2.new(1, 14, 1, 16)
            shadow.Position = UDim2.fromOffset(-7, 7)
            shadow.BackgroundColor3 = Color3.fromRGB(15, 20, 32)
            shadow.BackgroundTransparency = 0.87
            shadow.BorderSizePixel = 0
            shadow.ZIndex = 0
            shadow.Parent = panel
            addCorner(shadow, UDim.new(0, 28))

            local isMobileUI = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
            local function GetPanelTargetScale()
                local cam = Workspace.CurrentCamera
                if not cam then return isMobileUI and 0.72 or 1 end
                local vp = cam.ViewportSize
                if vp.X <= 0 or vp.Y <= 0 then return isMobileUI and 0.72 or 1 end
                return math.clamp(math.min((vp.X - 24) / 484, (vp.Y - 78) / 404), 0.52, 1)
            end

            local panelOpen = false
            local panelAnimToken = 0
            panel.Visible = false
            panelScale.Scale = GetPanelTargetScale()

            local function BindViewportScale()
                local cam = Workspace.CurrentCamera
                if not cam then return end
                trackConn(cam:GetPropertyChangedSignal("ViewportSize"):Connect(function()
                    if panelOpen then
                        panelScale.Scale = GetPanelTargetScale()
                    end
                end))
            end
            BindViewportScale()

            local function SetPanelVisible(state)
                if panelOpen == state then return end
                panelOpen = state
                panelAnimToken += 1
                local token = panelAnimToken
                local targetS = GetPanelTargetScale()
                if state then
                    panel.Visible = true
                    panelScale.Scale = targetS * 0.92
                    TweenService:Create(panelScale, TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
                        Scale = targetS
                    }):Play()
                else
                    local tween = TweenService:Create(panelScale, TweenInfo.new(0.14, Enum.EasingStyle.Quint, Enum.EasingDirection.In), {
                        Scale = targetS * 0.92
                    })
                    tween:Play()
                    tween.Completed:Connect(function()
                        if panelAnimToken == token and not panelOpen then
                            panel.Visible = false
                        end
                    end)
                end
            end

            -- Thanh Dynamic Island phía trên cùng ở giữa: ● SylPhin | 60 FPS
            local topPill = Instance.new("TextButton")
            topPill.Name = "SylPhinTopPill"
            topPill.AnchorPoint = Vector2.new(0.5, 0)
            topPill.Position = UDim2.new(0.5, 0, 0, 10)
            topPill.Size = UDim2.fromOffset(170, 34)
            topPill.BackgroundColor3 = C.Card
            topPill.BackgroundTransparency = 0.04
            topPill.BorderSizePixel = 0
            topPill.Text = ""
            topPill.AutoButtonColor = false
            topPill.ZIndex = 10
            topPill.Parent = gui
            addCorner(topPill, UDim.new(1, 0))
            addStroke(topPill, C.PillStroke, 1, 0.15)

            local pillShadow = Instance.new("Frame")
            pillShadow.Size = UDim2.new(1, 8, 1, 8)
            pillShadow.Position = UDim2.fromOffset(-4, 4)
            pillShadow.BackgroundColor3 = Color3.fromRGB(15, 20, 32)
            pillShadow.BackgroundTransparency = 0.88
            pillShadow.BorderSizePixel = 0
            pillShadow.ZIndex = 9
            pillShadow.Parent = topPill
            addCorner(pillShadow, UDim.new(1, 0))

            local topPillScale = Instance.new("UIScale")
            topPillScale.Scale = 1
            topPillScale.Parent = topPill

            topPill.MouseEnter:Connect(function()
                TweenService:Create(topPillScale, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.04 }):Play()
            end)
            topPill.MouseLeave:Connect(function()
                TweenService:Create(topPillScale, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1 }):Play()
            end)
            topPill.MouseButton1Down:Connect(function()
                TweenService:Create(topPillScale, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 0.96 }):Play()
            end)
            topPill.MouseButton1Up:Connect(function()
                TweenService:Create(topPillScale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.04 }):Play()
            end)
            topPill.MouseButton1Click:Connect(function()
                SetPanelVisible(not panelOpen)
            end)

            local liveHalo = Instance.new("Frame")
            liveHalo.AnchorPoint = Vector2.new(0.5, 0.5)
            liveHalo.Position = UDim2.fromOffset(18, 17)
            liveHalo.Size = UDim2.fromOffset(14, 14)
            liveHalo.BackgroundColor3 = C.Green
            liveHalo.BackgroundTransparency = 0.65
            liveHalo.BorderSizePixel = 0
            liveHalo.ZIndex = 11
            liveHalo.Parent = topPill
            addCorner(liveHalo, UDim.new(1, 0))

            local liveDot = Instance.new("Frame")
            liveDot.AnchorPoint = Vector2.new(0.5, 0.5)
            liveDot.Position = UDim2.fromOffset(18, 17)
            liveDot.Size = UDim2.fromOffset(8, 8)
            liveDot.BackgroundColor3 = C.Green
            liveDot.BorderSizePixel = 0
            liveDot.ZIndex = 12
            liveDot.Parent = topPill
            addCorner(liveDot, UDim.new(1, 0))

            local pillBrand = label(topPill, "PillBrand", "SylPhin", UDim2.fromOffset(30, 0), UDim2.fromOffset(62, 34), 13, C.Ink, Enum.Font.GothamBlack, Enum.TextXAlignment.Left)
            pillBrand.ZIndex = 12

            local pillDivider = Instance.new("Frame")
            pillDivider.Position = UDim2.fromOffset(96, 10)
            pillDivider.Size = UDim2.fromOffset(1, 14)
            pillDivider.BackgroundColor3 = C.Hairline
            pillDivider.BorderSizePixel = 0
            pillDivider.ZIndex = 12
            pillDivider.Parent = topPill

            local fpsLabel = label(topPill, "FPSLabel", "60 FPS", UDim2.fromOffset(103, 0), UDim2.fromOffset(58, 34), 12, C.Green, Enum.Font.GothamBold, Enum.TextXAlignment.Center)
            fpsLabel.ZIndex = 12

            do
                local frames, acc = 0, 0
                trackConn(RunService.RenderStepped:Connect(function(dt)
                    frames += 1
                    acc += dt
                    if acc >= 1 then
                        local fps = math.floor((frames / acc) + 0.5)
                        frames, acc = 0, 0
                        local text = tostring(fps) .. " FPS"
                        if fpsLabel.Text ~= text then fpsLabel.Text = text end
                        local col = fps >= 50 and C.Green or (fps >= 30 and C.Orange or C.Red)
                        if fpsLabel.TextColor3 ~= col then fpsLabel.TextColor3 = col end
                    end
                end))
            end

            do
                local dragging, dragStart, startPos
                panel.InputBegan:Connect(function(input)
                    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                        dragging = true
                        dragStart = input.Position
                        startPos = panel.Position
                        input.Changed:Connect(function()
                            if input.UserInputState == Enum.UserInputState.End then
                                dragging = false
                            end
                        end)
                    end
                end)
                trackConn(UserInputService.InputChanged:Connect(function(input)
                    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                        local delta = input.Position - dragStart
                        panel.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
                    end
                end))
            end

            -- Cột trái: Thống kê Bounty
            local left = Instance.new("Frame")
            left.Name = "StatsCard"
            left.BackgroundTransparency = 1
            left.Position = UDim2.fromOffset(18, 16)
            left.Size = UDim2.fromOffset(296, 372)
            left.Parent = panel

            local avatarWrap = Instance.new("Frame")
            avatarWrap.Name = "AvatarWrap"
            avatarWrap.Size = UDim2.fromOffset(42, 42)
            avatarWrap.Position = UDim2.fromOffset(0, 0)
            avatarWrap.BackgroundColor3 = C.Card
            avatarWrap.BorderSizePixel = 0
            avatarWrap.Parent = left
            addCorner(avatarWrap, UDim.new(1, 0))
            addStroke(avatarWrap, C.Hairline, 1, 0.15)

            local avatar = Instance.new("ImageLabel")
            avatar.Name = "OwnerAvatar"
            avatar.Size = UDim2.fromOffset(38, 38)
            avatar.Position = UDim2.fromOffset(2, 2)
            avatar.BackgroundColor3 = C.SecondaryFill
            avatar.BorderSizePixel = 0
            avatar.Parent = avatarWrap
            addCorner(avatar, UDim.new(1, 0))
            task.spawn(function()
                local okThumb, thumbUrl = pcall(function()
                    return Players:GetUserThumbnailAsync(LocalPlayer.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
                end)
                if okThumb and avatar and avatar.Parent then
                    avatar.Image = thumbUrl
                end
            end)

            label(left, "PlayerName", LocalPlayer.Name, UDim2.fromOffset(52, 2), UDim2.fromOffset(182, 20), 15, C.Ink, true)
            label(left, "Subtitle", "Bounty stats", UDim2.fromOffset(52, 22), UDim2.fromOffset(182, 16), 11, C.Muted, false)

            local rank = Instance.new("TextLabel")
            rank.Name = "Rank"
            rank.Position = UDim2.fromOffset(244, 8)
            rank.Size = UDim2.fromOffset(52, 24)
            rank.BackgroundColor3 = C.GoldBadge
            rank.BorderSizePixel = 0
            rank.Text = "#--"
            rank.TextColor3 = C.White
            rank.Font = Enum.Font.GothamBold
            rank.TextSize = 11
            rank.Parent = left
            addCorner(rank, UDim.new(1, 0))

            local earnedWrap = Instance.new("Frame")
            earnedWrap.BackgroundTransparency = 1
            earnedWrap.Position = UDim2.fromOffset(0, 46)
            earnedWrap.Size = UDim2.fromOffset(296, 46)
            earnedWrap.Parent = left

            local earned = label(earnedWrap, "EarnedValue", "+0", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), 36, C.HeroInk, Enum.Font.GothamBlack, Enum.TextXAlignment.Center)
            local earnedScale = Instance.new("UIScale")
            earnedScale.Scale = 1
            earnedScale.Parent = earned

            local lastPopEarned = 0
            local function PopEarnedEffect(newVal)
                if newVal > lastPopEarned then
                    earned.TextColor3 = C.Green
                    TweenService:Create(earnedScale, TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.07 }):Play()
                    task.delay(0.16, function()
                        if earned and earned.Parent then
                            TweenService:Create(earnedScale, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1 }):Play()
                            TweenService:Create(earned, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { TextColor3 = C.HeroInk }):Play()
                        end
                    end)
                end
                lastPopEarned = newVal
            end

            label(left, "EarnedCaption", "bounty phiên này", UDim2.fromOffset(0, 91), UDim2.fromOffset(296, 16), 11, C.Muted, false, Enum.TextXAlignment.Center)

            -- Biểu đồ mượt chuẩn Apple
            local chartCard = Instance.new("Frame")
            chartCard.Name = "BountyChartCard"
            chartCard.Position = UDim2.fromOffset(0, 113)
            chartCard.Size = UDim2.fromOffset(296, 62)
            chartCard.BackgroundColor3 = C.Card
            chartCard.BorderSizePixel = 0
            chartCard.ClipsDescendants = true
            chartCard.Parent = left
            addCorner(chartCard, UDim.new(0, 15))
            addStroke(chartCard, C.Hairline, 1, 0.25)

            local chartTint = Instance.new("Frame")
            chartTint.Size = UDim2.fromScale(1, 1)
            chartTint.BackgroundColor3 = C.Blue
            chartTint.BorderSizePixel = 0
            chartTint.ZIndex = 1
            chartTint.Parent = chartCard
            local tintGrad = Instance.new("UIGradient")
            tintGrad.Rotation = 90
            tintGrad.Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.98),
                NumberSequenceKeypoint.new(1, 0.89)
            })
            tintGrad.Parent = chartTint

            for _, frac in ipairs({ 0.28, 0.54, 0.80 }) do
                local grid = Instance.new("Frame")
                grid.Position = UDim2.new(0, 12, frac, 0)
                grid.Size = UDim2.new(1, -24, 0, 1)
                grid.BackgroundColor3 = Color3.fromRGB(215, 224, 240)
                grid.BackgroundTransparency = 0.55
                grid.BorderSizePixel = 0
                grid.ZIndex = 1
                grid.Parent = chartCard
            end

            local chartPlot = Instance.new("Frame")
            chartPlot.Name = "Plot"
            chartPlot.Position = UDim2.fromOffset(12, 10)
            chartPlot.Size = UDim2.fromOffset(272, 42)
            chartPlot.BackgroundTransparency = 1
            chartPlot.ClipsDescendants = false
            chartPlot.ZIndex = 2
            chartPlot.Parent = chartCard

            local tipHalo = Instance.new("Frame")
            tipHalo.Name = "TipHalo"
            tipHalo.AnchorPoint = Vector2.new(0.5, 0.5)
            tipHalo.Size = UDim2.fromOffset(16, 16)
            tipHalo.Position = UDim2.fromScale(1, 0.12)
            tipHalo.BackgroundColor3 = C.Blue
            tipHalo.BackgroundTransparency = 0.72
            tipHalo.BorderSizePixel = 0
            tipHalo.ZIndex = 4
            tipHalo.Parent = chartPlot
            addCorner(tipHalo, UDim.new(1, 0))

            local endDot = Instance.new("Frame")
            endDot.Name = "TrendEnd"
            endDot.AnchorPoint = Vector2.new(0.5, 0.5)
            endDot.Size = UDim2.fromOffset(9, 9)
            endDot.Position = UDim2.fromScale(1, 0.12)
            endDot.BackgroundColor3 = C.Obsidian
            endDot.BorderSizePixel = 0
            endDot.ZIndex = 5
            endDot.Parent = chartPlot
            addCorner(endDot, UDim.new(1, 0))
            addStroke(endDot, C.White, 2, 0)

            local chartPath = nil
            local chartFallbackSegments = {}

            local function ClearFallbackChart()
                for i = #chartFallbackSegments, 1, -1 do
                    local obj = chartFallbackSegments[i]
                    if obj and obj.Parent then obj:Destroy() end
                    chartFallbackSegments[i] = nil
                end
            end

            local defaultCurve = { 0.04, 0.11, 0.18, 0.29, 0.36, 0.50, 0.62, 0.76, 0.88, 1.0 }
            local lastChartHash = ""

            local function RenderSparkline(points)
                local n = #points
                if n < 2 then return end

                local minV, maxV = math.huge, -math.huge
                for _, v in ipairs(points) do
                    if v < minV then minV = v end
                    if v > maxV then maxV = v end
                end
                local span = math.max(maxV - minV, 1)

                local normPts = {}
                for i = 1, n do
                    local nx = (i - 1) / (n - 1)
                    local ny = 0.88 - ((points[i] - minV) / span) * 0.76
                    normPts[i] = { x = nx, y = ny }
                end

                local lastPt = normPts[n]
                endDot.Position = UDim2.fromScale(lastPt.x, lastPt.y)
                tipHalo.Position = UDim2.fromScale(lastPt.x, lastPt.y)

                local pathOk = pcall(function()
                    if not chartPath or not chartPath.Parent then
                        chartPath = Instance.new("Path2D")
                        chartPath.Name = "SmoothCurve"
                        chartPath.Color3 = C.Blue
                        chartPath.Thickness = 2.6
                        chartPath.Transparency = 0
                        chartPath.ZIndex = 3
                        chartPath.Parent = chartPlot
                    end
                    local ctrl = {}
                    for i = 1, n do
                        local p = normPts[i]
                        local prev = normPts[math.max(1, i - 1)]
                        local nxt = normPts[math.min(n, i + 1)]
                        local dx = (nxt.x - prev.x) * 0.18
                        local dy = (nxt.y - prev.y) * 0.16
                        local leftTan = i == 1 and UDim2.new(0, 0, 0, 0) or UDim2.fromScale(-dx, -dy)
                        local rightTan = i == n and UDim2.new(0, 0, 0, 0) or UDim2.fromScale(dx, dy)
                        ctrl[i] = Path2DControlPoint.new(UDim2.fromScale(p.x, p.y), leftTan, rightTan)
                    end
                    chartPath:SetControlPoints(ctrl)
                end)

                if pathOk then
                    ClearFallbackChart()
                    return
                end

                if chartPath then
                    pcall(function() chartPath:Destroy() end)
                    chartPath = nil
                end
                ClearFallbackChart()

                local pw, ph = 272, 42
                for i = 1, n - 1 do
                    local a, b = normPts[i], normPts[i + 1]
                    local ax, ay = a.x * pw, a.y * ph
                    local bx, by = b.x * pw, b.y * ph
                    local dx, dy = bx - ax, by - ay
                    local len = math.sqrt(dx * dx + dy * dy) + 1

                    local seg = Instance.new("Frame")
                    seg.AnchorPoint = Vector2.new(0.5, 0.5)
                    seg.Position = UDim2.fromOffset((ax + bx) * 0.5, (ay + by) * 0.5)
                    seg.Size = UDim2.fromOffset(len, 2.6)
                    seg.Rotation = math.deg(math.atan2(dy, dx))
                    seg.BackgroundColor3 = C.Blue
                    seg.BorderSizePixel = 0
                    seg.ZIndex = 3
                    seg.Parent = chartPlot
                    addCorner(seg, UDim.new(1, 0))
                    chartFallbackSegments[#chartFallbackSegments + 1] = seg
                end
            end

            RenderSparkline(defaultCurve)

            local realSamples = {}
            local function UpdateChart(earnedVal)
                earnedVal = tonumber(earnedVal) or 0
                if earnedVal <= 0 then
                    if lastChartHash ~= "default" then
                        lastChartHash = "default"
                        realSamples = {}
                        RenderSparkline(defaultCurve)
                    end
                    return
                end
                if #realSamples == 0 then
                    realSamples = { 0, earnedVal * 0.2, earnedVal * 0.55, earnedVal }
                elseif realSamples[#realSamples] ~= earnedVal then
                    realSamples[#realSamples + 1] = earnedVal
                    if #realSamples > 12 then
                        table.remove(realSamples, 1)
                    end
                end
                local hash = table.concat(realSamples, ",")
                if hash ~= lastChartHash then
                    lastChartHash = hash
                    RenderSparkline(realSamples)
                end
            end

            -- 3 Ô thống kê nhỏ (Thời gian · Kills · Tổng)
            local stats = Instance.new("Frame")
            stats.Name = "Stats"
            stats.Position = UDim2.fromOffset(0, 185)
            stats.Size = UDim2.fromOffset(296, 52)
            stats.BackgroundTransparency = 1
            stats.Parent = left

            local statLabels = {}
            local statItems = {
                { "Runtime", "Thời gian", 0 },
                { "Kills", "Kills", 101 },
                { "Bounty", "Tổng", 202 }
            }
            for _, item in ipairs(statItems) do
                local cell = Instance.new("Frame")
                cell.Position = UDim2.fromOffset(item[3], 0)
                cell.Size = UDim2.fromOffset(94, 52)
                cell.BackgroundColor3 = C.Card
                cell.BorderSizePixel = 0
                cell.Parent = stats
                addCorner(cell, UDim.new(0, 14))
                addStroke(cell, C.Hairline, 1, 0.25)

                label(cell, item[1] .. "Title", item[2], UDim2.fromOffset(0, 7), UDim2.new(1, 0, 0, 15), 10, C.Muted, false, Enum.TextXAlignment.Center)
                statLabels[item[1]] = label(cell, "Value", "-", UDim2.fromOffset(0, 23), UDim2.new(1, 0, 0, 22), 13, C.Ink, true, Enum.TextXAlignment.Center)
            end

            -- Thẻ Mục Tiêu Hiện Tại
            local targetCard = Instance.new("Frame")
            targetCard.Name = "CurrentTargetCard"
            targetCard.Position = UDim2.fromOffset(0, 247)
            targetCard.Size = UDim2.fromOffset(296, 76)
            targetCard.BackgroundColor3 = C.Card
            targetCard.BorderSizePixel = 0
            targetCard.Parent = left
            addCorner(targetCard, UDim.new(0, 16))
            addStroke(targetCard, C.Hairline, 1, 0.25)

            label(targetCard, "TargetTitle", "MỤC TIÊU HIỆN TẠI", UDim2.fromOffset(13, 8), UDim2.fromOffset(270, 14), 9, C.Muted, true)

            local targetAvatarWrap = Instance.new("Frame")
            targetAvatarWrap.Position = UDim2.fromOffset(13, 27)
            targetAvatarWrap.Size = UDim2.fromOffset(38, 38)
            targetAvatarWrap.BackgroundColor3 = C.SecondaryFill
            targetAvatarWrap.BorderSizePixel = 0
            targetAvatarWrap.Parent = targetCard
            addCorner(targetAvatarWrap, UDim.new(1, 0))
            addStroke(targetAvatarWrap, C.Hairline, 1, 0.2)

            local targetImage = Instance.new("ImageLabel")
            targetImage.Name = "TargetAvatar"
            targetImage.Position = UDim2.fromOffset(1, 1)
            targetImage.Size = UDim2.fromOffset(36, 36)
            targetImage.BackgroundTransparency = 1
            targetImage.BorderSizePixel = 0
            targetImage.Parent = targetAvatarWrap
            addCorner(targetImage, UDim.new(1, 0))

            local targetName = label(targetCard, "TargetName", "Chưa có mục tiêu", UDim2.fromOffset(60, 27), UDim2.fromOffset(142, 20), 12, C.Ink, true)
            local targetSub = label(targetCard, "TargetSub", "Đang quét server...", UDim2.fromOffset(60, 45), UDim2.fromOffset(142, 16), 10, C.Muted, false)
            local targetBounty = label(targetCard, "TargetBounty", "-", UDim2.fromOffset(202, 27), UDim2.fromOffset(80, 38), 12, C.GoldText, true, Enum.TextXAlignment.Right)

            -- Hàng 3 nút Capsule dưới cùng
            local function ResetSession()
                local cur = GetMyBounty()
                EarnedCarry = 0
                BountyBase = (cur and cur > 0) and cur or nil
                BountyPending = BountyBase
                BountyTeam = LocalPlayer.Team and LocalPlayer.Team.Name or nil
                TeamReadySince = tick()
                LastEarned = 0
                lastPopEarned = 0
                WebhookSessionKills = 0
                WebhookLastBountySnapshot = BountyBase
                SessionStartTick = tick()
                RunTimeCarry = 0
                SCRIPT_START_TICK = tick()
                if getgenv then
                    getgenv().AutoBountyEarned = 0
                    getgenv().AutoBountyRunTime = 0
                end
                if type(writefile) == "function" then
                    pcall(writefile, SESSION_FILE, "{\"RunTime\":0,\"Earned\":0,\"SavedAt\":0}")
                end
                UpdateChart(0)
            end

            local buttonY = 336
            pillButton(left, "ResetSession", "Reset phiên", UDim2.fromOffset(0, buttonY), UDim2.fromOffset(94, 36), C.Card, C.Ink, C.PillStroke, ResetSession)

            pillButton(left, "HidePanel", "Ẩn bảng", UDim2.fromOffset(101, buttonY), UDim2.fromOffset(94, 36), C.Obsidian, C.White, nil, function()
                SetPanelVisible(false)
            end)

            pillButton(left, "SkipTarget", "Skip Target", UDim2.fromOffset(202, buttonY), UDim2.fromOffset(94, 36), C.BlueSoft, C.BlueText, nil, function()
                if CurrentTarget then
                    MarkTempSkip(CurrentTarget, 30)
                end
                if ResetTarget then ResetTarget() end
            end)

            -- Cột phải: Chuyển Sea + Logo + Auto Bounty SylPhin + Discord
            local right = Instance.new("Frame")
            right.Name = "SeaSwitcher"
            right.Position = UDim2.fromOffset(328, 16)
            right.Size = UDim2.fromOffset(138, 372)
            right.BackgroundColor3 = C.Card
            right.BorderSizePixel = 0
            right.Parent = panel
            addCorner(right, UDim.new(0, 18))
            addStroke(right, C.Hairline, 1, 0.25)

            label(right, "SeaTitle", "CHUYỂN SEA", UDim2.fromOffset(10, 12), UDim2.fromOffset(118, 16), 10, C.Muted, true, Enum.TextXAlignment.Center)
            label(right, "SeaHint", "Chọn biển muốn đến", UDim2.fromOffset(10, 29), UDim2.fromOffset(118, 14), 9, C.Muted, false, Enum.TextXAlignment.Center)

            local seaData = {
                { "SEA 1", "TravelMain", { [2753915549] = true, [85211729168715] = true } },
                { "SEA 2", "TravelDressrosa", { [4442272183] = true, [79091703265657] = true } },
                { "SEA 3", "TravelZou", { [7449423635] = true, [100117331123089] = true } }
            }
            for i, sea in ipairs(seaData) do
                local isCurrentSea = sea[3][game.PlaceId] == true
                local btnBg = isCurrentSea and C.Blue or C.SecondaryFill
                local btnTxt = isCurrentSea and C.White or C.Ink
                local btnLabel = isCurrentSea and ("✓ " .. sea[1]) or sea[1]

                local seaBtn = pillButton(right, "Sea" .. i, btnLabel, UDim2.fromOffset(11, 50 + (i - 1) * 39), UDim2.fromOffset(116, 33), btnBg, btnTxt, nil, function()
                    if sea[3][game.PlaceId] then return end
                    if HUD and HUD.SaveSessionState then pcall(HUD.SaveSessionState) end
                    if QueueReExecute then pcall(QueueReExecute) end
                    task.spawn(function() pcall(function() CommF:InvokeServer(sea[2]) end) end)
                end)
                if isCurrentSea then
                    seaBtn:SetAttribute("LockedColor", true)
                end
            end

            local topDivider = Instance.new("Frame")
            topDivider.Position = UDim2.fromOffset(16, 173)
            topDivider.Size = UDim2.fromOffset(106, 1)
            topDivider.BackgroundColor3 = C.Hairline
            topDivider.BorderSizePixel = 0
            topDivider.Parent = right

            local logoWrap = Instance.new("Frame")
            logoWrap.Name = "BrandLogoWrap"
            logoWrap.Position = UDim2.fromOffset(41, 184)
            logoWrap.Size = UDim2.fromOffset(56, 56)
            logoWrap.BackgroundColor3 = C.Surface
            logoWrap.BorderSizePixel = 0
            logoWrap.Parent = right
            addCorner(logoWrap, UDim.new(0, 15))
            local logoStroke = addStroke(logoWrap, C.Blue, 1.2, 0.65)
            local logoStrokeGrad = Instance.new("UIGradient")
            logoStrokeGrad.Rotation = 135
            logoStrokeGrad.Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, C.Blue),
                ColorSequenceKeypoint.new(1, C.Indigo)
            })
            logoStrokeGrad.Parent = logoStroke

            local logoImg = Instance.new("ImageLabel")
            logoImg.Name = "BrandLogo"
            logoImg.Position = UDim2.fromOffset(2, 2)
            logoImg.Size = UDim2.fromOffset(52, 52)
            logoImg.BackgroundTransparency = 1
            logoImg.BorderSizePixel = 0
            logoImg.Image = "rbxassetid://111969059791523"
            logoImg.ScaleType = Enum.ScaleType.Crop
            logoImg.Parent = logoWrap
            addCorner(logoImg, UDim.new(0, 13))

            label(right, "BrandTopText", "AUTO BOUNTY", UDim2.fromOffset(6, 247), UDim2.fromOffset(126, 18), 13, C.Ink, Enum.Font.GothamBlack, Enum.TextXAlignment.Center)

            local brandMainText = label(right, "BrandMainText", "SylPhin", UDim2.fromOffset(6, 265), UDim2.fromOffset(126, 26), 22, C.White, Enum.Font.GothamBlack, Enum.TextXAlignment.Center)
            local brandGrad = Instance.new("UIGradient")
            brandGrad.Rotation = 25
            brandGrad.Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, C.Blue),
                ColorSequenceKeypoint.new(1, C.Indigo)
            })
            brandGrad.Parent = brandMainText

            local bottomDivider = Instance.new("Frame")
            bottomDivider.Position = UDim2.fromOffset(16, 304)
            bottomDivider.Size = UDim2.fromOffset(106, 1)
            bottomDivider.BackgroundColor3 = C.Hairline
            bottomDivider.BorderSizePixel = 0
            bottomDivider.Parent = right

            local discord
            discord = pillButton(right, "Discord", "Discord PVP", UDim2.fromOffset(11, 318), UDim2.fromOffset(116, 36), C.DiscordBg, C.DiscordText, nil, function()
                local link = "https://discord.com/invite/MDvKCqDmRm"
                local copied = false
                for _, fn in ipairs({ setclipboard, toclipboard, writeclipboard }) do
                    if type(fn) == "function" and select(1, pcall(fn, link)) then copied = true; break end
                end
                if not copied and type(syn) == "table" and type(syn.write_clipboard) == "function" then
                    copied = select(1, pcall(syn.write_clipboard, link))
                end
                if copied then
                    discord.Text = "Đã sao chép!"
                    task.delay(1.5, function()
                        if discord and discord.Parent then discord.Text = "Discord PVP" end
                    end)
                end
            end)

            local function UpdateCurrentTarget()
                local target = CurrentTarget
                if target and target ~= LocalPlayer and target.Parent == Players then
                    local dName = target.DisplayName ~= "" and target.DisplayName or target.Name
                    if targetName.Text ~= dName then targetName.Text = dName end
                    local sub = "@" .. target.Name
                    if targetSub.Text ~= sub then targetSub.Text = sub end
                    local leaderstats = target:FindFirstChild("leaderstats")
                    local bountyValue = leaderstats and leaderstats:FindFirstChild("Bounty/Honor")
                    local bText = bountyValue and FormatNumber(tonumber(bountyValue.Value) or 0) or "-"
                    if targetBounty.Text ~= bText then targetBounty.Text = bText end
                    if targetImage:GetAttribute("UserId") ~= target.UserId then
                        targetImage:SetAttribute("UserId", target.UserId)
                        targetImage.Image = ""
                        task.spawn(function()
                            local ok, image = pcall(function()
                                return Players:GetUserThumbnailAsync(target.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
                            end)
                            if ok and targetImage.Parent and targetImage:GetAttribute("UserId") == target.UserId then
                                targetImage.Image = image
                            end
                        end)
                    end
                else
                    if targetName.Text ~= "Chưa có mục tiêu" then targetName.Text = "Chưa có mục tiêu" end
                    if targetSub.Text ~= "Đang tìm đối thủ..." then targetSub.Text = "Đang tìm đối thủ..." end
                    if targetBounty.Text ~= "-" then targetBounty.Text = "-" end
                    if targetImage.Image ~= "" then targetImage.Image = "" end
                    if targetImage:GetAttribute("UserId") ~= nil then targetImage:SetAttribute("UserId", nil) end
                end
            end

            return gui, statLabels, earned, UpdateCurrentTarget, UpdateChart, PopEarnedEffect
        end

        local function GetRobloxAvatar(userId, req, http)
            if not userId then return "https://files.catbox.moe/v6ez9y.png" end
            local ok, res = pcall(req, {
                Url = "https://thumbnails.roblox.com/v1/users/avatar-headshot?userIds="
                    .. tostring(userId) .. "&size=420x420&format=Png&isCircular=false",
                Method = "GET"
            })
            if ok and res and res.Body then
                local decodedOk, data = pcall(function() return http:JSONDecode(res.Body) end)
                if decodedOk and data and data.data and data.data[1] and data.data[1].imageUrl then
                    return data.data[1].imageUrl
                end
            end
            return "https://files.catbox.moe/v6ez9y.png"
        end

        local function SendBountyWebhook(gained, totalBounty, earnedSession, kills, runTimeStr, targetName, targetUserId)
            if not Settings.WebhookEnabled then return end
            local url = tostring(Settings.WebhookUrl or ""):match("^%s*(.-)%s*$")
            if url == "" or not url:find("^https?://") then return end

            local req = request or http_request or (syn and syn.request) or (fluxus and fluxus.request)
            if type(req) ~= "function" then return end
            local http = game:GetService("HttpService")

            task.spawn(function()
                local victimAvatar = GetRobloxAvatar(targetUserId, req, http)
                local payload = {
                    username = "SylPhin | Auto Bounty",
                    avatar_url = "https://files.catbox.moe/v6ez9y.png",
                    embeds = {{
                        author = {
                            name = "Defeated: " .. tostring(targetName or "Unknown"),
                            icon_url = victimAvatar
                        },
                        title = "⚔️ Bounty Earned!",
                        color = 3066993,
                        thumbnail = { url = victimAvatar },
                        fields = {
                            { name = "👤 Account", value = "||" .. LocalPlayer.Name .. "||", inline = true },
                            { name = "🎯 Target", value = tostring(targetName or "Unknown"), inline = true },
                            { name = "💰 Bounty gained", value = "**+" .. FormatNumber(gained) .. "**", inline = false },
                            { name = "🏆 Current bounty", value = FormatNumber(totalBounty), inline = true },
                            { name = "📈 Session earned", value = "+" .. FormatNumber(earnedSession), inline = true },
                            { name = "💀 Kills", value = tostring(kills), inline = true },
                            { name = "⏱️ Runtime", value = tostring(runTimeStr), inline = true }
                        },
                        image = { url = "https://files.catbox.moe/2zuz04.gif" },
                        footer = { text = "SylPhin PVP • " .. os.date("%H:%M:%S %d/%m/%Y") }
                    }}
                }
                pcall(req, {
                    Url = url,
                    Method = "POST",
                    Headers = { ["Content-Type"] = "application/json" },
                    Body = http:JSONEncode(payload)
                })
            end)
        end

        local InfoPanel, InfoLabels, EarnedLabel, UpdateTargetRows, UpdateChart, PopEarnedEffect = CreateInfoPanel()

        local function SetLabelText(labelObj, text)
            if not labelObj or labelObj.Text == text then return end
            pcall(function() labelObj.Text = text end)
        end

        task.spawn(function()
            while true do
                task.wait(1.5)
                local ok = pcall(function()
                    if not InfoLabels then
                        InfoPanel, InfoLabels, EarnedLabel, UpdateTargetRows, UpdateChart, PopEarnedEffect = CreateInfoPanel()
                        if not InfoLabels then return end
                    end
                    local current = GetMyBounty()
                    local baseReady = GetBountyBase() ~= nil
                    if current and baseReady then
                        if WebhookLastBountySnapshot and current > WebhookLastBountySnapshot then
                            local gained = current - WebhookLastBountySnapshot
                            if gained > 0 and gained <= 500000 and (tick() - WebhookLastKillClock) > 2.5 then
                                WebhookLastKillClock = tick()
                                WebhookSessionKills += 1
                                local targetName = CurrentTarget and CurrentTarget.Name or "Unknown"
                                local targetUserId = CurrentTarget and CurrentTarget.UserId or nil
                                SendBountyWebhook(
                                    gained, current, GetEarnedBounty(), WebhookSessionKills,
                                    FormatRunTime(GetRunTime()), targetName, targetUserId
                                )
                            end
                        end
                        WebhookLastBountySnapshot = current
                    end
                    local earnedNow = GetEarnedBounty()
                    local mainPanel = InfoPanel and InfoPanel:FindFirstChild("Main")
                    if mainPanel and not mainPanel:GetAttribute("InstantSyncBound") then
                        mainPanel:SetAttribute("InstantSyncBound", true)
                        mainPanel:GetPropertyChangedSignal("Visible"):Connect(function()
                            if not mainPanel.Visible or not InfoLabels then return end
                            local curNow = GetMyBounty()
                            local earnNow = GetEarnedBounty()
                            SetLabelText(InfoLabels["Bounty"], curNow and FormatNumber(curNow) or "-")
                            SetLabelText(InfoLabels["Runtime"], FormatRunTime(tick() - SessionStartTick))
                            SetLabelText(InfoLabels["Kills"], tostring(WebhookSessionKills))
                            SetLabelText(EarnedLabel, "+" .. FormatNumber(earnNow))
                            if PopEarnedEffect then PopEarnedEffect(earnNow) end
                            if UpdateChart then UpdateChart(earnNow) end
                            if UpdateTargetRows then UpdateTargetRows() end
                        end)
                    end
                    if not mainPanel or mainPanel.Visible then
                        SetLabelText(InfoLabels["Bounty"], current and FormatNumber(current) or "-")
                        SetLabelText(InfoLabels["Runtime"], FormatRunTime(tick() - SessionStartTick))
                        SetLabelText(InfoLabels["Kills"], tostring(WebhookSessionKills))
                        SetLabelText(EarnedLabel, "+" .. FormatNumber(earnedNow))
                        if PopEarnedEffect then PopEarnedEffect(earnedNow) end
                        if UpdateChart then UpdateChart(earnedNow) end
                        if UpdateTargetRows then UpdateTargetRows() end
                    end
                end)
                if not ok then
                    LastCaughtError = "Info panel update error"
                end
            end
        end)

        local function SaveSessionState()
            local env = getgenv and getgenv()
            if type(env) == "table" and type(env.Config) == "table" then
                ApplyConfigTable(env.Config)
            end

            if type(SaveConfig) == "function" then
                pcall(SaveConfig, true)
            end

            GetEarnedBounty()

            if type(writefile) == "function" then
                if type(isfolder) == "function" and type(makefolder) == "function" and not isfolder(SESSION_FOLDER) then
                    pcall(makefolder, SESSION_FOLDER)
                end
                local ok, encoded = pcall(function()
                    return SessionHttp:JSONEncode({
                        RunTime = math.floor(GetRunTime()),
                        Earned = math.floor(LastEarned),
                        SavedAt = os.time()
                    })
                end)
                if ok and encoded then
                    pcall(writefile, SESSION_FILE, encoded)
                end
            end
            return true
        end

        HUD.GetPanelParent = GetInfoPanelParent
        HUD.GetRunTime = GetRunTime
        HUD.GetEarnedBounty = GetEarnedBounty
        HUD.SaveSessionState = SaveSessionState
    end

    SetupHUD()
end

-- ═══════════════════════════════════════════════════════════════
-- SERVER HOP NHẸ (BATCH 6 TRANG + EARLY STOP + CHỐNG TỤT FPS)
-- ═══════════════════════════════════════════════════════════════
local ServerHopCache = { List = nil, Fetching = false, FetchedAt = 0 }
local TriedHopJobs = {}
local HopPhase = "idle"
local HopPrepStartY = nil
local HopInterruptedByDanger = false
local HOP_LANDING_GRACE = 2.5
local HOP_DELAY = 1.0
local HOP_COMBAT_DELAY = 4.5
local HopCooldownUntil = 0
local HopWaitUntil = 0
local DoServerHop

function HopActive()
    return HopPhase ~= "idle"
end

do
    local HOP_BATCH_SIZE = 6
    local HOP_MAX_PAGES = 100
    local HOP_TARGET_MATCHES = 8
    local HOP_BATCH_DELAY = 0.08
    local HOP_CACHE_TTL = 75

    local function MatchRegion(info)
        if not info then return false end
        local want = tostring(Settings.ServerRegion or "")
        if want == "" or want:lower() == "random" then return true end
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

    local function IsJobRecentlyTried(job, now)
        local untilAt = TriedHopJobs[job]
        if not untilAt then return false end
        if (now or tick()) >= untilAt then
            TriedHopJobs[job] = nil
            return false
        end
        return true
    end

    local function FetchServerList(timeout)
        local browser = ReplicatedStorage:FindFirstChild("__ServerBrowser")
        if not browser then return nil end

        local servers = {}
        local matchedCount = 0
        local deadline = tick() + (timeout or 16)
        local nowRef = tick()

        for batchStart = 1, HOP_MAX_PAGES, HOP_BATCH_SIZE do
            if tick() >= deadline or matchedCount >= HOP_TARGET_MATCHES then
                break
            end
            local batchEnd = math.min(batchStart + HOP_BATCH_SIZE - 1, HOP_MAX_PAGES)
            local batchPending = 0

            for page = batchStart, batchEnd do
                batchPending += 1
                local p = page
                task.spawn(function()
                    local ok, result = pcall(function() return browser:InvokeServer(p) end)
                    if not ok and tick() < deadline and matchedCount < HOP_TARGET_MATCHES then
                        task.wait(0.35)
                        ok, result = pcall(function() return browser:InvokeServer(p) end)
                    end
                    if ok and type(result) == "table" then
                        for job, info in pairs(result) do
                            if type(info) == "table" and not servers[job] then
                                local entry = {
                                    Region = tostring(info.Region or "Unknown"),
                                    Count = tonumber(info.Count) or 0,
                                    Bounty = tonumber(info.Bounty) or 0
                                }
                                servers[job] = entry
                                if job ~= game.JobId and not IsJobRecentlyTried(job, nowRef) and MatchServer(entry) then
                                    matchedCount += 1
                                end
                            end
                        end
                    end
                    batchPending -= 1
                end)
            end

            local batchDeadline = math.min(deadline, tick() + 3.5)
            while batchPending > 0 and tick() < batchDeadline and matchedCount < HOP_TARGET_MATCHES do
                task.wait(0.05)
            end

            if matchedCount >= HOP_TARGET_MATCHES or tick() >= deadline then
                break
            end
            task.wait(HOP_BATCH_DELAY)
        end

        return servers
    end

    local function GetServerList()
        if ServerHopCache.List and (tick() - (ServerHopCache.FetchedAt or 0)) < HOP_CACHE_TTL then
            return ServerHopCache.List
        end
        if ServerHopCache.Fetching then
            local deadline = tick() + 14
            while ServerHopCache.Fetching and tick() < deadline do
                task.wait(0.08)
            end
            return ServerHopCache.List
        end
        ServerHopCache.Fetching = true
        local ok, servers = pcall(FetchServerList, 12)
        ServerHopCache.Fetching = false
        if ok and type(servers) == "table" and next(servers) then
            ServerHopCache.List = servers
            ServerHopCache.FetchedAt = tick()
        end
        return ServerHopCache.List
    end

    -- Tải sẵn ngầm danh sách server vào bộ nhớ đệm để khi quét xong mồi là Hop tức thì 0ms chờ mạng
    task.spawn(function()
        task.wait(6)
        while true do
            if Settings.AutoBounty and not ServerHopCache.Fetching then
                local age = tick() - (ServerHopCache.FetchedAt or 0)
                if not ServerHopCache.List or age >= (HOP_CACHE_TTL - 10) then
                    pcall(GetServerList)
                end
            end
            task.wait(15)
        end
    end)

    local function CollectMatches(servers, predicate)
        local matches = {}
        if type(servers) ~= "table" then return matches end
        local now = tick()
        for job, info in pairs(servers) do
            if job ~= game.JobId and not IsJobRecentlyTried(job, now) and predicate(info) then
                local cnt = tonumber(info.Count) or 0
                local bty = tonumber(info.Bounty) or 0
                -- Ưu tiên server đông 7-10 người (nhiều mồi + ít bị lỗi Server Full) và tổng Bounty cao
                local popScore = (cnt >= 7 and cnt <= 10) and 30 or ((cnt >= 5 and cnt <= 11) and 18 or cnt)
                matches[#matches + 1] = {
                    Job = job,
                    Region = info.Region,
                    Count = cnt,
                    Bounty = bty,
                    Score = popScore + math.min(bty / 5000000, 20)
                }
            end
        end
        table.sort(matches, function(a, b) return a.Score > b.Score end)
        return matches
    end

    local function PickServer(servers)
        local matches = CollectMatches(servers, MatchServer)
        if #matches > 0 then
            local topN = math.min(#matches, 4)
            return matches[math.random(1, topN)], false
        end
        local relaxed = CollectMatches(servers, MatchServerRelaxed)
        if #relaxed > 0 then
            local topN = math.min(#relaxed, 4)
            return relaxed[math.random(1, topN)], true
        end
        return nil, false
    end

    local HopAscendThread = nil
    local function StartHopAscend()
        if HopAscendThread then return end
        if not HopPrepStartY then
            local hrp0 = GetHRP(LocalPlayer)
            HopPrepStartY = hrp0 and hrp0.Position.Y or 0
        end
        HopAscendThread = task.spawn(function()
            while HopActive() do
                local hrp = GetHRP(LocalPlayer)
                if hrp then
                    if hrp.Position.Y - HopPrepStartY < 1500 then
                        SafeCall(FleeUpLogic)
                    else
                        FlyStop()
                    end
                end
                task.wait(0.1)
            end
            FlyStop()
            ClearFlightComponents()
            local char = LocalPlayer.Character
            if char then SetCharNoclip(char, false) end
            HopPrepStartY = nil
            HopAscendThread = nil
        end)
    end

    local function BeginHopMatch()
        HopPhase = "matching"
        task.spawn(function()
            local browser = ReplicatedStorage:FindFirstChild("__ServerBrowser")
            if not browser then
                task.wait(2)
                HopPhase = "idle"
                return
            end

            -- Thử liên tiếp tối đa 3 server ứng viên cách nhau 1.8s nếu gặp server vừa bị full
            for attempt = 1, 3 do
                if not HopActive() or (CurrentTarget and not Stay.Armed) then
                    return
                end
                if IsBountyAtRisk() or GetCombatStatus() == "BountyAtRisk" then
                    HopPhase = "preparing"
                    HopInterruptedByDanger = true
                    return
                end

                local servers = GetServerList()
                local target = PickServer(servers)
                if not target then
                    ServerHopCache.List = nil
                    ServerHopCache.FetchedAt = 0
                    servers = GetServerList()
                    target = PickServer(servers)
                end

                if not HopActive() then return end

                if not target then
                    task.wait(2)
                    HopPhase = "idle"
                    HopCooldownUntil = tick() + HOP_LANDING_GRACE
                    return
                end

                TriedHopJobs[target.Job] = tick() + 90
                if attempt == 1 then
                    if HUD and HUD.SaveSessionState then pcall(HUD.SaveSessionState) end
                    if QueueReExecute then pcall(QueueReExecute) end
                end
                pcall(function() browser:InvokeServer("teleport", target.Job) end)
                task.wait(1.8)
            end
            HopPhase = "idle"
        end)
    end

    DoServerHop = function()
        if HopActive() then return end

        HopPhase = "preparing"
        HopPrepStartY = nil
        ResetTarget()
        StartHopAscend()

        if IsBountyAtRisk() then
            HopInterruptedByDanger = true
            return
        end

        HopPhase = "waiting"
        HopWaitUntil = tick() + HOP_DELAY
    end

    task.spawn(function()
        while true do
            task.wait(0.15)
            if HopPhase == "waiting" then
                if IsBountyAtRisk() then
                    HopPhase = "preparing"
                    HopInterruptedByDanger = true
                elseif tick() >= HopWaitUntil then
                    BeginHopMatch()
                end
            elseif HopPhase == "matching" and IsBountyAtRisk() then
                HopPhase = "preparing"
                HopInterruptedByDanger = true
            elseif HopPhase == "preparing" and not IsBountyAtRisk() then
                local wasDanger = HopInterruptedByDanger
                HopInterruptedByDanger = false
                if CurrentTarget and not Stay.Armed then
                    HopPhase = "idle"
                elseif Settings.AutoBounty then
                    HopPhase = "waiting"
                    HopWaitUntil = tick() + (wasDanger and HOP_COMBAT_DELAY or HOP_DELAY)
                else
                    HopPhase = "idle"
                end
            end
        end
    end)
end

do
    local function ArmForcedHop()
        Stay.Armed = true
        if CurrentTarget then ResetTarget() end
    end

    task.spawn(function()
        while true do
            task.wait(0.5)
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

-- DeathHop: lưu và Disconnect sạch connection cũ trước khi bind nhân vật mới khi respawn
do
    local DEATH_HOP_LIMIT = 2
    local DeathCount = 0
    local DeathBound = nil
    local DeathConn = nil

    local function DisconnectDeathHop()
        if DeathConn then
            pcall(function() DeathConn:Disconnect() end)
            DeathConn = nil
        end
        DeathBound = nil
    end

    local function OnDeath()
        if HopActive() then return end
        DeathCount += 1
        if DeathCount < DEATH_HOP_LIMIT then return end
        DeathCount = 0
        SafeCall(DoServerHop)
    end

    local function BindDeathHop()
        local hum = GetHumanoid(LocalPlayer)
        if not hum then
            DisconnectDeathHop()
            return
        end
        if hum == DeathBound and DeathConn then return end
        DisconnectDeathHop()
        DeathBound = hum
        DeathConn = hum.Died:Connect(OnDeath)
    end

    BindDeathHop()

    LocalPlayer.CharacterAdded:Connect(function()
        DisconnectDeathHop()
        task.wait(0.2)
        BindDeathHop()
    end)

    task.spawn(function()
        while true do
            task.wait(3.0)
            if GetHumanoid(LocalPlayer) ~= DeathBound then
                BindDeathHop()
            end
        end
    end)
end

-- ═══════════════════════════════════════════════════════════════
-- COMBAT ASSISTS (PVP, BUSO, KEN, TEAM, V3, V4, SORU, FLEE, VARENA)
-- ═══════════════════════════════════════════════════════════════
task.spawn(function()
    while true do
        task.wait(3)
        if Settings.AutoEnablePVP and IsPVPDisabled(LocalPlayer) then
            pcall(function() CommF:InvokeServer("EnablePvp") end)
        end
    end
end)

task.spawn(function()
    while true do
        task.wait(2)
        if Settings.AutoHaki then
            local char = LocalPlayer.Character
            if char and not char:FindFirstChild("HasBuso") then
                pcall(function() CommF:InvokeServer("Buso") end)
            end
        end
    end
end)

do
    local KEN_PRESS_GAP = 1.2
    local KEN_VERIFY = 1.0
    local KEN_FAIL_BACKOFF = 20
    local KEN_MAX_FAILS = 3
    local KEN_DISABLE_LOCK = 5.5

    local function KenChar()
        local char = LocalPlayer.Character
        if not char or not char.Parent then return nil end
        local hum = char:FindFirstChildOfClass("Humanoid")
        if not hum or hum.Health <= 0 then return nil end
        return char
    end

    local function KenOn()
        local active = LocalPlayer:GetAttribute("KenActive")
        if active ~= nil then return active == true end
        local blur = game:GetService("Lighting"):FindFirstChild("Blur")
        return (blur and blur.Enabled) and true or false
    end

    local DirectOM = nil
    local DirectOMResolved = false
    local function TryDirectKenActivate()
        if not DirectOMResolved then
            DirectOMResolved = true
            pcall(function()
                local g = ReplicatedStorage:FindFirstChild("Global")
                local mod = g and require(g)
                DirectOM = type(mod) == "table" and mod.OM or nil
            end)
        end
        if DirectOM and type(DirectOM.setActive) == "function" then
            local ok = pcall(function()
                DirectOM:setActive(true)
                CommE:FireServer("Ken", true)
            end)
            if ok then return true end
        end
        return false
    end

    local function KenPressKey()
        if TryDirectKenActivate() then
            return
        end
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
            disable.OnClientEvent:Connect(function()
                KenLockUntil = os.clock() + KEN_DISABLE_LOCK
            end)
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
                KenFailCount += 1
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
        while true do
            task.wait(0.35)
            pcall(KenStep)
        end
    end)
end

task.spawn(function()
    while true do
        task.wait(2)
        local team = LocalPlayer.Team
        if not team or team.Name ~= Settings.SelectTeam then
            ApplyTeam(Settings.SelectTeam)
        end
    end
end)

do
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
            local limitSq = limit and (limit * limit) or nil
            for _, model in ipairs(enemies:GetChildren()) do
                local hrp = model:FindFirstChild("HumanoidRootPart")
                if hrp and hrp ~= myHRP then
                    local d = hrp.Position - myPos
                    local dSq = d:Dot(d)
                    if not limitSq or dSq <= limitSq then
                        local hum = model:FindFirstChildOfClass("Humanoid")
                        if hum and hum.Health > 0 then
                            local dist = math.sqrt(dSq)
                            if not best or dist < best then
                                best = dist
                            end
                            if limit and best <= limit then break end
                        end
                    end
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
        if char and char:GetAttribute("InCombat") == true then return true end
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
        while not GetHRP(LocalPlayer) do
            task.wait(0.5)
        end
        while true do
            task.wait(0.5)
            pcall(V3Step)
        end
    end)
end

do
    local function GetAwakeningRemote()
        local backpack = LocalPlayer:FindFirstChild("Backpack")
        local awakening = backpack and backpack:FindFirstChild("Awakening")
        if awakening and awakening:FindFirstChild("RemoteFunction") then
            return awakening.RemoteFunction
        end
        local char = LocalPlayer.Character
        local charAwakening = char and char:FindFirstChild("Awakening")
        if charAwakening and charAwakening:FindFirstChild("RemoteFunction") then
            return charAwakening.RemoteFunction
        end
        return nil
    end

    task.spawn(function()
        local nextV4Attempt = 0
        while true do
            task.wait(0.5)
            if Settings.AutoV4 and Settings.AutoBounty and not SkillHolding and tick() >= nextV4Attempt then
                local char = LocalPlayer.Character
                local hum = char and char:FindFirstChildOfClass("Humanoid")
                local energy = char and char:FindFirstChild("RaceEnergy")
                local transformed = char and char:FindFirstChild("RaceTransformed")
                if hum and hum.Health > 0 and energy and transformed
                    and energy.Value >= 1 and not transformed.Value then
                    local remote = GetAwakeningRemote()
                    if remote then
                        local ok = pcall(function() remote:InvokeServer(true) end)
                        nextV4Attempt = tick() + (ok and 2 or 4)
                    end
                end
            end
        end
    end)
end

do
    local function SoruTo(targetPosition)
        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local hum = char and char:FindFirstChild("Humanoid")
        if not hrp or not hum or hum.Health <= 0 then return false end
        local startCFrame = hrp.CFrame
        local finalCFrame = RJR:SafeGoal((startCFrame - startCFrame.Position) + targetPosition + Vector3.new(0, hrp.Size.Y * 1.5, 0), false)
        pcall(function()
            CommE:FireServer("Soru", startCFrame, finalCFrame, Workspace:GetServerTimeNow(), math.random(1, 999999999))
        end)
        return true
    end

    local function SoruToTarget()
        if FleeActive
            or RJR.VEscapeActive
            or RJR.PortalTPActive
            or RJR.GravityTPActive
            or HopActive()
            or SkillHolding
            or IsWeaponLocked() then
            return
        end
        if tick() - SoruLastTime < 10 then return end
        local targetRoot = CurrentTargetRoot
        local myRoot = GetHRP(LocalPlayer)
        if not targetRoot or not targetRoot.Parent or not myRoot then return end
        local distance = (targetRoot.Position - myRoot.Position).Magnitude
        if distance < 25 or distance > 900 then return end
        local targetPos = (targetRoot.CFrame * CFrame.new(0, 0, 3)).Position
        if SoruTo(targetPos) then
            SoruLastTime = tick()
        end
    end

    task.spawn(function()
        while true do
            task.wait(1)
            if Settings.AutoSoru and Settings.AutoBounty then
                SafeCall(SoruToTarget)
            end
        end
    end)
end

do
    local FLEE_ASCEND = 1500
    local FLEE_PLAYER_RANGE = 1500

    local FleeReturnPos = nil
    local FleeStartY = nil
    local FLEE_GRAVITY_POS = CFrame.new(9999999, 99999, 9999999)
    local FLEE_GRAVITY_MIN_Y = 5000
    local FleeGravity = false
    local FleeGravityRetry = 0
    local FleeGravityBackFails = 0
    local FleeDescending = false
    local FleeDescentStartedAt = 0

    local FLEE_COLOR_WHITE = Color3.new(1, 1, 1)
    local FLEE_CD_EMPTY_A = UDim2.new(0, 0, 1, -1)
    local FLEE_CD_EMPTY_B = UDim2.new(1, 0, 1, -1)

    local function IsGravityFReady(tool)
        if not tool then return false end
        local pg = LocalPlayer:FindFirstChild("PlayerGui")
        local main = pg and pg:FindFirstChild("Main")
        local ui = main and main:FindFirstChild("Skills")
        if not ui then return true end

        local holder = ui:FindFirstChild(tool.Name)
        if not holder then
            local char = LocalPlayer.Character
            local backpack = LocalPlayer:FindFirstChild("Backpack")
            for _, child in ipairs(ui:GetChildren()) do
                local name = child.Name
                local item = (char and char:FindFirstChild(name))
                    or (backpack and backpack:FindFirstChild(name))
                if item and item:IsA("Tool") and item.ToolTip == "Blox Fruit" then
                    holder = child
                    break
                end
            end
        end
        if not holder then return true end

        local frame = holder:FindFirstChild("F")
        if not frame or not frame:IsA("Frame") then return true end
        local title = frame:FindFirstChild("Title")
        local cd = frame:FindFirstChild("Cooldown")
        if not title or not cd then return true end

        local white = title.TextColor3 == FLEE_COLOR_WHITE
        local cdSize = cd.Size
        local empty = cdSize == FLEE_CD_EMPTY_A or cdSize == FLEE_CD_EMPTY_B
        return white and empty
    end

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
                    count += 1
                end
            end
        end
        return count
    end

    local function ClearFleeState()
        FleeActive = false
        FleeReturnPos = nil
        FleeStartY = nil
        FleeGravity = false
        FleeGravityBackFails = 0
        FleeDescending = false
        FleeDescentStartedAt = 0
    end

    local function StopFleeFly()
        FlyStop()
        ClearFlightComponents()
        local char = LocalPlayer.Character
        if char then SetCharNoclip(char, false) end
    end

    local function GetFleeThresholds()
        local fleeHP = math.clamp(tonumber(Settings.AutoFleeHP) or 45, 5, 90)
        local rawRecover = tonumber(Settings.AutoFleeRecoverHP) or (fleeHP + 30)
        local recoverHP = math.clamp(rawRecover, math.min(fleeHP + 15, 95), 95)
        return fleeHP, recoverHP
    end

    task.spawn(function()
        while true do
            -- Nhường quyền ưu tiên cao hơn cho VEscape và ServerHop
            if RJR.VEscapeActive or HopActive() or not Settings.AutoFlee or not Settings.AutoBounty then
                if FleeActive and not HopActive() then
                    StopFleeFly()
                end
                ClearFleeState()
                task.wait(0.4)
                continue
            end
            task.wait(0.04)
            local hum = GetHumanoid(LocalPlayer)
            local hrp = GetHRP(LocalPlayer)
            if not hum or hum.Health <= 0 then
                if FleeActive then StopFleeFly() end
                ClearFleeState()
                FleeGraceUntil = 0
                continue
            end
            if not hrp then continue end

            local hpPercent = (hum.Health / math.max(hum.MaxHealth, 1)) * 100
            local fleeHP, recoverHP = GetFleeThresholds()

            -- Nếu máu tụt xuống dưới ngưỡng chạy trốn (kể cả khi đang trên đường lao xuống), lập tức bay ngược lên trời
            if hpPercent <= fleeHP then
                FleeDescending = false
                FleeDescentStartedAt = 0
                if not FleeActive then
                    FleeActive = true
                    local tRoot = CurrentTargetRoot
                    local basePos = (tRoot and tRoot.Parent and tRoot.Position.Y > -80)
                        and (tRoot.Position + Vector3.new(0, 14, 0))
                        or hrp.Position
                    FleeReturnPos = RJR:SafeGoal(hrp.CFrame.Rotation + basePos, false)
                    FleeStartY = hrp.Position.Y
                    StopTween()
                end
            end

            -- Giai đoạn 1: Đang ở trên trời hồi máu cho tới khi đạt ngưỡng hồi phục an toàn (recoverHP, mặc định 75%)
            if FleeActive and not FleeDescending and hpPercent < recoverHP then
                local tRoot = CurrentTargetRoot
                if tRoot and tRoot.Parent and tRoot.Position.Y > -80 then
                    FleeReturnPos = RJR:SafeGoal(hrp.CFrame.Rotation + (tRoot.Position + Vector3.new(0, 14, 0)), false)
                end

                local atGravityZone = Vector2.new(hrp.Position.X, hrp.Position.Z).Magnitude >= 1e6
                    and hrp.Position.Y >= FLEE_GRAVITY_MIN_Y
                if atGravityZone then
                    FlyStop()
                    continue
                end

                local gravTool = Settings.GravityTP and RJR.GravityTool and RJR.GravityTool() or nil
                if gravTool and not RJR.GravityTPActive and tick() >= FleeGravityRetry and IsGravityFReady(gravTool) then
                    SafeCall(FleeUpLogic)
                    local warped = RJR.GravityTeleport(FLEE_GRAVITY_POS)
                    if warped then
                        FleeGravity = true
                        StopFleeFly()
                        continue
                    else
                        FleeGravityRetry = tick() + 1.2
                    end
                end

                local climbed = hrp.Position.Y - (FleeStartY or hrp.Position.Y)
                if climbed < FLEE_ASCEND or PlayersWithinRange(FLEE_PLAYER_RANGE) > 0 then
                    SafeCall(FleeUpLogic)
                else
                    FlyStop()
                end

            -- Giai đoạn 2A: Đã hồi đủ máu từ vùng Gravity -> dịch chuyển ngược về đảo đánh tiếp
            elseif FleeActive and FleeGravity then
                if RJR.GravityTPActive or tick() < FleeGravityRetry then continue end
                local root = CurrentTargetRoot
                local goal = (root and root.Parent and (hrp.CFrame.Rotation + root.Position + Vector3.new(0, 12, 0)))
                    or FleeReturnPos
                if not goal or RJR.GravityTeleport(RJR:SafeGoal(goal, false)) then
                    FleeGraceUntil = tick() + 3.0
                    StopFleeFly()
                    ClearFleeState()
                else
                    FleeGravityBackFails += 1
                    FleeGravityRetry = tick() + 1.5
                    if FleeGravityBackFails >= 3 then
                        FleeGravity = false
                        FleeDescending = true
                        FleeDescentStartedAt = tick()
                    end
                end

            -- Giai đoạn 2B: Đã hồi đủ máu trên không -> giữ FleeActive để lao thẳng xuống đảo cho Roblox stream lại HRP của địch rồi mới nhả cho Chase/Combo
            elseif FleeActive then
                if not FleeDescending then
                    FleeDescending = true
                    FleeDescentStartedAt = tick()
                end

                local tChar = CurrentTarget and CurrentTarget.Parent == Players and not IsPVPDisabled(CurrentTarget)
                    and CurrentTarget.Character or nil
                local tRoot = tChar and tChar:FindFirstChild("HumanoidRootPart") or nil
                if tRoot and tRoot.Parent and tRoot.Position.Y > -80 then
                    CurrentTargetRoot = tRoot
                    FleeReturnPos = RJR:SafeGoal(hrp.CFrame.Rotation + (tRoot.Position + Vector3.new(0, 14, 0)), false)
                end

                local goalCF = FleeReturnPos
                if not goalCF then
                    FleeGraceUntil = tick() + 3.0
                    StopFleeFly()
                    ClearFleeState()
                    continue
                end

                local goalPos = goalCF.Position
                local distToGoal = (hrp.Position - goalPos).Magnitude
                local distToTarget = (tRoot and tRoot.Parent) and (hrp.Position - tRoot.Position).Magnitude or math.huge
                local timedOut = (tick() - FleeDescentStartedAt) >= 10

                if distToTarget <= 90 or distToGoal <= 35 or timedOut then
                    FleeGraceUntil = tick() + 3.0
                    StopFleeFly()
                    ClearFleeState()
                    MoveTo(goalCF, RJR:Speed())
                else
                    local char = LocalPlayer.Character
                    if char then SetCharNoclip(char, true) end
                    FlyMoveTo(goalPos)
                end
            end
        end
    end)
end

-- VArenaDimension: gọi đúng ShouldEscapeOwnDimension(hum) để không tự thoát khỏi lồng Portal V của mình khi mục tiêu còn sống bên trong
do
    local ESCAPE_SPEED = 260
    local OwnDimensionEnteredAt = nil

    local function GetVArena(hrp)
        local origin = Workspace:FindFirstChild("_WorldOrigin")
        local arena = origin and origin:FindFirstChild("VArenaDimension")
        if not arena or not hrp then return nil end
        local center = arena:GetPivot().Position
        local offset = hrp.Position - center
        if math.abs(offset.Y) > 600 or Vector2.new(offset.X, offset.Z).Magnitude > 1100 then
            return nil
        end
        return arena, center
    end

    local function IsOwnDimension(char)
        if not char then return false end
        return char:GetAttribute("DimensionSpawned") == true and char:GetAttribute("DimensionCancel") == false
    end

    local function HasTargetInVArena()
        if CurrentTarget and CurrentTargetRoot and CurrentTargetRoot.Parent
            and EvaluateTarget(CurrentTarget) and GetVArena(CurrentTargetRoot) then
            return true
        end
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and EvaluateTarget(plr) then
                local hrp = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
                if hrp and GetVArena(hrp) then
                    return true
                end
            end
        end
        return false
    end

    local function ShouldEscapeOwnDimension(hum)
        if Settings.AutoFlee and Settings.AutoBounty and hum and hum.Health > 0 and hum.MaxHealth > 0 then
            if ((hum.Health / hum.MaxHealth) * 100) <= Settings.AutoFleeHP then
                return true
            end
        end
        if OwnDimensionEnteredAt and (tick() - OwnDimensionEnteredAt) >= 1.2 and not HasTargetInVArena() then
            return true
        end
        return false
    end

    local EscapeConn = nil
    local function StopEscape()
        if EscapeConn then
            EscapeConn:Disconnect()
            EscapeConn = nil
        end
        if RJR.VEscapeActive then
            RJR.VEscapeActive = false
            NoclipStop()
            local char = LocalPlayer.Character
            if char then SetCharNoclip(char, false) end
        end
    end

    task.spawn(function()
        while true do
            task.wait(0.15)
            local char = LocalPlayer.Character
            local hum = GetHumanoid(LocalPlayer)
            local hrp = GetHRP(LocalPlayer)
            local arena = hrp and hum and hum.Health > 0 and GetVArena(hrp)
            local ownDim = arena and IsOwnDimension(char) or false
            if ownDim then
                OwnDimensionEnteredAt = OwnDimensionEnteredAt or tick()
            else
                OwnDimensionEnteredAt = nil
            end

            if not arena or (ownDim and not ShouldEscapeOwnDimension(hum)) then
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
                    if not RJR.VEscapeActive then return end
                    local root = GetHRP(LocalPlayer)
                    if not root then return end
                    local a, center = GetVArena(root)
                    if not a then return end
                    local eye = a:FindFirstChild("PortalEye")
                    local goal = eye and eye.Position or center + Vector3.new(0, 192, 0)
                    local dir = goal - root.Position
                    if dir.Magnitude > 0.5 then
                        root.CFrame = CFrame.new(root.Position + dir.Unit * math.min(dir.Magnitude, ESCAPE_SPEED * dt))
                    end
                    root.AssemblyLinearVelocity = Vector3.zero
                    root.AssemblyAngularVelocity = Vector3.zero
                end)
            end
        end
    end)
end

-- ═══════════════════════════════════════════════════════════════
-- SKILL ENGINE, SMART ROTATION, GRAVITY TP & AUTO PORTAL
-- ═══════════════════════════════════════════════════════════════
local DEFAULT_SKILL_HOLD = 0.1
local SendSkillKey
local StartSkillLoop

do
    local SKILL_COLOR_WHITE = Color3.new(1, 1, 1)
    local SKILL_CD_EMPTY_A = UDim2.new(0, 0, 1, -1)
    local SKILL_CD_EMPTY_B = UDim2.new(1, 0, 1, -1)
    local EMPTY_SKILL_LIST = {}
    local ZERO_CLICK_VEC = Vector2.new(0, 0)

    local PortalToolMemo = setmetatable({}, { __mode = "k" })
    local PortalPlayerCached = false
    local PortalPlayerCheckAt = 0

    local function GetSkillUI()
        local pg = LocalPlayer:FindFirstChild("PlayerGui")
        local main = pg and pg:FindFirstChild("Main")
        return main and main:FindFirstChild("Skills")
    end

    local function IsPortalFruit(tool)
        if tool and tool:IsA("Tool") and tool.ToolTip == "Blox Fruit" then
            local memo = PortalToolMemo[tool]
            if memo ~= nil then
                return memo
            end
            local isP = false
            if tool.Name:lower():find("portal", 1, true) then
                isP = true
            else
                local orig = tool:GetAttribute("OriginalName")
                if type(orig) == "string" and orig:lower():find("portal", 1, true) then
                    isP = true
                end
            end
            PortalToolMemo[tool] = isP
            if isP then return true end
        end
        local now = os.clock()
        if now - PortalPlayerCheckAt >= 2.0 then
            PortalPlayerCheckAt = now
            local fruitName = tostring(GetPlayerFruitName(LocalPlayer) or ""):lower()
            PortalPlayerCached = fruitName:find("portal", 1, true) ~= nil
        end
        return PortalPlayerCached
    end

    local function SkillList(weaponTip, tool)
        if Settings.V4Only[weaponTip] then
            if not RJR:IsV4() then return EMPTY_SKILL_LIST end
        end
        if weaponTip == "Melee" then return Settings.MeleeSkills or EMPTY_SKILL_LIST end
        if weaponTip == "Sword" then return Settings.SwordSkills or EMPTY_SKILL_LIST end
        if weaponTip == "Blox Fruit" then
            local list = Settings.FruitSkills or EMPTY_SKILL_LIST
            if IsPortalFruit(tool) then
                local filtered = {}
                for _, k in ipairs(list) do
                    if string.upper(tostring(k)) ~= "V" then
                        filtered[#filtered + 1] = k
                    end
                end
                return filtered
            end
            return list
        end
        if weaponTip == "Gun" then return Settings.GunSkills or EMPTY_SKILL_LIST end
        return EMPTY_SKILL_LIST
    end

    local function HoldTime(weaponTip, key)
        local holds = Settings.Hold[weaponTip]
        if holds and tonumber(holds[key]) then
            return SanitizeHoldDuration(holds[key]) or DEFAULT_SKILL_HOLD
        end
        return DEFAULT_SKILL_HOLD
    end

    local function SkillFrameReady(frame)
        local title = frame:FindFirstChild("Title")
        local cd = frame:FindFirstChild("Cooldown")
        if not title or not cd then return false end
        local white = title.TextColor3 == SKILL_COLOR_WHITE
        local cdSize = cd.Size
        local empty = (cdSize.X.Scale <= 0.01 and cdSize.X.Offset <= 1)
            or cdSize == SKILL_CD_EMPTY_A
            or cdSize == SKILL_CD_EMPTY_B
        return white and empty
    end

    local function FindSkillHolder(ui, tool)
        local holder = ui:FindFirstChild(tool.Name)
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

    local TransformGuard = { Gap = 12, Last = {} }

    local function CollectReadySkills(weaponTip, tool)
        if not tool then return nil end
        local ui = GetSkillUI()
        if not ui then return nil end
        local holder = FindSkillHolder(ui, tool)
        if not holder then return "prep" end
        local ready = nil
        local now = tick()
        local isPortal = weaponTip == "Blox Fruit" and IsPortalFruit(tool)
        for _, key in ipairs(SkillList(weaponTip, tool)) do
            if isPortal and string.upper(tostring(key)) == "V" then
                continue
            end
            local frame = holder:FindFirstChild(key)
            if frame and frame:IsA("Frame") then
                local title = frame:FindFirstChild("Title")
                local titleText = title and title.Text
                local isTransform = (type(titleText) == "string" and string.find(titleText, "Transformation", 1, true))
                    or string.find(frame.Name, "Transformation", 1, true)
                local gapOk = true
                if isTransform then
                    local lastAt = TransformGuard.Last[weaponTip .. key]
                    gapOk = lastAt == nil or (now - lastAt) >= TransformGuard.Gap
                end
                if gapOk and SkillFrameReady(frame) then
                    if isTransform then TransformGuard.Last[weaponTip .. key] = now end
                    if not ready then ready = {} end
                    ready[#ready + 1] = key
                end
            end
        end
        return ready or EMPTY_SKILL_LIST
    end

    local function UpdatePredictedSkillAim(root)
        if not root or not root.Parent then return end
        local myRoot = GetHRP(LocalPlayer)
        local rPos = root.Position
        local predicted = AimPredictor:GetPredictedPosition(root, myRoot, 1) or rPos
        Aim.Part = root
        Aim.Position = predicted
        Aim.Pos = Aim:BuildHitCF(predicted, myRoot)
        Aim.LiveRootPos = rPos
        Aim.LiveHitTable[1] = root
        Aim.LiveInGunRange = not myRoot or (rPos - myRoot.Position).Magnitude < 235
    end

    -- Đặt SkillHolding = true trước khi giữ phím, mở cửa sổ chống rớt gói tin nhấn/nhả phím và luôn trả về false kể cả khi lỗi
    SendSkillKey = function(key, hold, root)
        local code = Enum.KeyCode[string.upper(tostring(key or ""))]
        if not code then
            SkillHolding = false
            return false
        end
        local holdSec = SanitizeHoldDuration(hold) or DEFAULT_SKILL_HOLD
        SkillHolding = true
        LastSkillCastTime = tick()
        local keyPressed = false
        local ok, err = pcall(function()
            if root and root.Parent then
                UpdatePredictedSkillAim(root)
            end
            Aim.EdgeUntil = os.clock() + 0.06
            VirtualInputManager:SendKeyEvent(true, code, false, game)
            keyPressed = true
            local finishAt = tick() + holdSec
            while tick() < finishAt do
                if root and root.Parent then
                    UpdatePredictedSkillAim(root)
                end
                task.wait(0.02)
            end
            if root and root.Parent then
                UpdatePredictedSkillAim(root)
            end
            Aim.EdgeUntil = os.clock() + 0.06
            VirtualInputManager:SendKeyEvent(false, code, false, game)
            keyPressed = false
        end)
        if keyPressed then
            Aim.EdgeUntil = os.clock() + 0.06
            pcall(function()
                VirtualInputManager:SendKeyEvent(false, code, false, game)
            end)
        end
        -- Làm mới mốc thời gian ngay lúc nhả phím để giữ ép sát 3.5 studs trọn 0.26s khung hình ra đòn trên server
        LastSkillCastTime = tick()
        SkillHolding = false
        if not ok then
            LastCaughtError = tostring(err)
        end
        return ok
    end

    local LastM1Time = 0
    local function TriggerVirtualM1Inner()
        VirtualUser:CaptureController()
        VirtualUser:ClickButton1(ZERO_CLICK_VEC)
    end
    local function FastM1Weave(dist)
        if dist > 24 or IsWeaponLocked() or tick() - LastM1Time < 0.12 then return end
        local char = LocalPlayer.Character
        local tool = char and char:FindFirstChildOfClass("Tool")
        if not tool or (tool.ToolTip == "Gun" and Settings.HoldWeapon ~= "Gun") then return end
        LastM1Time = tick()
        pcall(TriggerVirtualM1Inner)
    end

    local SkillCastToken = 0

    local function CastSkill(weaponTip, key, tool)
        if weaponTip == "Blox Fruit" and string.upper(tostring(key)) == "V" and IsPortalFruit(tool) then
            return false
        end
        if not Settings.AutoBounty or not table.find(SkillList(weaponTip, tool), key) then
            return false
        end
        local root = CurrentTargetRoot
        if not root or not root.Parent then return false end
        local hold = HoldTime(weaponTip, key)
        SkillCastToken += 1
        local token = SkillCastToken
        LastSkillCastTime = tick()
        RJR.SkillsEmpty = false
        LockWeapon("skill", hold + 0.24)
        UpdatePredictedSkillAim(root)
        InstallAimHooks(tool)

        -- Với chiêu cận chiến (Melee / Sword), lao thẳng từ quỹ đạo né trên cao xuống sát người địch (<= 11 studs) rồi mới bấm phím để 100% chiêu ăn trọn sát thương
        if weaponTip == "Melee" or weaponTip == "Sword" then
            local myRoot = GetHRP(LocalPlayer)
            local initDist = myRoot and (root.Position - myRoot.Position).Magnitude or 0
            if initDist > 11 and initDist <= 95 then
                SkillHolding = true
                LastSkillCastTime = tick()
                local snapTries = 0
                while snapTries < 7 and root.Parent do
                    local curMy = GetHRP(LocalPlayer)
                    if not curMy or (root.Position - curMy.Position).Magnitude <= 11 then
                        break
                    end
                    UpdatePredictedSkillAim(root)
                    snapTries += 1
                    task.wait(0.025)
                end
            end
        end

        local ok = SendSkillKey(key, hold, root)
        -- Giữ khóa vũ khí & nhường 0.10s sau khi nhả phím để server thực thi trọn hitbox chiêu hiện tại trước khi bấm phím chiêu kế tiếp
        LockWeapon("skill-post", 0.16)
        local settleEnd = tick() + 0.10
        while tick() < settleEnd do
            if not Settings.AutoBounty or FleeActive or HopActive() then break end
            if root and root.Parent then
                UpdatePredictedSkillAim(root)
            end
            task.wait(0.025)
        end
        task.delay(0.25, function()
            if SkillCastToken == token and not CurrentTargetRoot then
                Aim.Pos = nil
                Aim.Part = nil
            end
        end)
        return ok
    end

    local SkillRotation = {
        Order = { "Melee", "Sword", "Blox Fruit", "Gun" },
        RangedOrder = { "Blox Fruit", "Gun" },
        Index = 0,
        RangedIndex = 0,
        PrepRetryAt = setmetatable({}, { __mode = "k" })
    }

    local function GetWeaponMaxRange(weaponTip)
        return (weaponTip == "Blox Fruit" or weaponTip == "Gun") and 220 or 95
    end

    local function AutoSkillStep()
        if not Settings.AutoBounty
            or FleeActive
            or RJR.VEscapeActive
            or RJR.PortalTPActive
            or RJR.GravityTPActive
            or HopActive() then
            return
        end
        local root = CurrentTargetRoot
        local myRoot = GetHRP(LocalPlayer)
        if not root or not root.Parent or not myRoot then return end
        local dist = (root.Position - myRoot.Position).Magnitude
        if dist > 220 then return end

        local targetPlayer = CurrentTarget
        -- Ưu tiên tầm xa (Blox Fruit / Gun) khi khoảng cách > 95 studs
        local useRangedPriority = dist > 95
        local activeOrder = useRangedPriority and SkillRotation.RangedOrder or SkillRotation.Order

        for _ = 1, #activeOrder do
            local weaponTip
            if useRangedPriority then
                SkillRotation.RangedIndex = SkillRotation.RangedIndex % #activeOrder + 1
                weaponTip = activeOrder[SkillRotation.RangedIndex]
            else
                SkillRotation.Index = SkillRotation.Index % #activeOrder + 1
                weaponTip = activeOrder[SkillRotation.Index]
            end

            local maxRange = GetWeaponMaxRange(weaponTip)
            if dist <= maxRange then
                local tool = FindWeaponTool(weaponTip)
                if tool and #SkillList(weaponTip, tool) > 0 then
                    local ready = CollectReadySkills(weaponTip, tool)
                    if ready == "prep" and tick() < (SkillRotation.PrepRetryAt[tool] or 0) then
                        ready = nil
                    end
                    if ready == "prep" or (type(ready) == "table" and #ready > 0) then
                        LockWeapon("skill-prep", 0.36)
                        if EquipTool(tool) then
                            local tries = 0
                            while ready == "prep" and tries < 9 do
                                task.wait(0.03)
                                ready = CollectReadySkills(weaponTip, tool)
                                tries += 1
                            end
                            if ready == "prep" then
                                -- Chống kẹt vòng lặp rút-cất liên tục nếu vũ khí mới chưa mở khóa chiêu nào
                                SkillRotation.PrepRetryAt[tool] = tick() + 1.0
                            elseif type(ready) == "table" and #ready > 0 then
                                SkillRotation.PrepRetryAt[tool] = nil
                                for _, key in ipairs(ready) do
                                    if not Settings.AutoBounty
                                        or FleeActive
                                        or RJR.VEscapeActive
                                        or RJR.PortalTPActive
                                        or RJR.GravityTPActive
                                        or HopActive()
                                        or CurrentTarget ~= targetPlayer then
                                        return
                                    end
                                    local curRoot = CurrentTargetRoot
                                    local curMyRoot = GetHRP(LocalPlayer)
                                    if not curRoot or not curRoot.Parent or not curMyRoot then
                                        return
                                    end
                                    -- Kiểm tra lại khoảng cách thực tế ngay trước khi CastSkill
                                    local curDist = (curRoot.Position - curMyRoot.Position).Magnitude
                                    if curDist > maxRange then
                                        break
                                    end
                                    CastSkill(weaponTip, key, tool)
                                end
                                return
                            end
                        end
                    end
                end
            end
        end

        RJR.SkillsEmpty = true
        -- Khi toàn bộ chiêu đang hồi, lập tức rút lại HoldWeapon (Melee full chỉ số) thay vì cầm Súng/Trái 0 dame suốt 1.5s
        if not IsWeaponLocked() and (tick() - LastSkillCastTime) >= 0.20 then
            local char = LocalPlayer.Character
            if char and Settings.HoldWeapon and Settings.HoldWeapon ~= "" then
                local equipped = char:FindFirstChildOfClass("Tool")
                if not equipped or equipped.ToolTip ~= Settings.HoldWeapon then
                    local holdTool = FindWeaponTool(Settings.HoldWeapon)
                    if holdTool then
                        SafeCall(EquipTool, holdTool)
                    end
                end
            end
            FastM1Weave(dist)
        end
    end

    StartSkillLoop = function()
        if SkillLoopThread then return end
        SkillLoopThread = task.spawn(function()
            while true do
                if Settings.AutoBounty and not FleeActive and not HopActive() then
                    SafeCall(AutoSkillStep)
                    task.wait(0.03)
                else
                    task.wait(0.25)
                end
            end
        end)
    end
end

task.spawn(function()
    while true do
        task.wait(0.18)
        if Settings.AutoBounty
            and not FleeActive
            and not HopActive()
            and not IsWeaponLocked()
            and (tick() - LastSkillCastTime) > 0.26 then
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

-- Gravity F Teleport
do
    local GRAVITY_TP_MIN = 1000
    local GRAVITY_TP_COOLDOWN = 4
    local GravityTPLast = 0

    local function FindGravityTool()
        for _, container in ipairs({ LocalPlayer.Character, LocalPlayer:FindFirstChild("Backpack") }) do
            for _, item in ipairs(container and container:GetChildren() or {}) do
                if item:IsA("Tool") and item.ToolTip == "Blox Fruit" and item.Name:find("Gravity", 1, true)
                    and item:FindFirstChild("InFlight") then
                    return item
                end
            end
        end
        return nil
    end

    local function InvokeBlankRemotes(hum, ...)
        local args = table.pack(...)
        local state = { Pending = 0 }
        for _, remote in ipairs(hum:GetChildren()) do
            if remote:IsA("RemoteFunction") and remote.Name == "" then
                state.Pending += 1
                task.spawn(function()
                    pcall(function() remote:InvokeServer(table.unpack(args, 1, args.n)) end)
                    state.Pending -= 1
                end)
            end
        end
        return state
    end

    function RJR.GravityTool()
        local tool = FindGravityTool()
        local level = tool and tool:FindFirstChild("Level")
        if tool and (not level or level.Value >= 50) then return tool end
        return nil
    end

    function RJR.GravityTeleport(goal, aim)
        local tool, myRoot, hum = RJR.GravityTool(), GetHRP(LocalPlayer), GetHumanoid(LocalPlayer)
        if RJR.GravityTPActive or RJR.PortalTPActive or RJR.VEscapeActive or not tool or tool.InFlight.Value then
            return false
        end
        if not myRoot or not hum or hum.Health <= 0 or hum.Sit then return false end
        RJR.GravityTPActive = true
        LockWeapon("gravity-tp", 5)
        StopTween()
        local arrived = false
        SafeCall(function()
            if not EquipTool(tool) then return end
            local cast = InvokeBlankRemotes(hum, "F", true, goal, aim or goal.Position, true)
            local deadline, settle = tick() + 3, nil
            while not tool.InFlight.Value and tick() < deadline do
                if cast.Pending == 0 then
                    settle = settle or tick() + 0.3
                    if tick() > settle then break end
                end
                task.wait()
            end
            arrived = tool.InFlight.Value
            deadline = tick() + 3
            while tool.InFlight.Value and tool.Parent and tick() < deadline do
                InvokeBlankRemotes(hum, "F", myRoot.CFrame)
                task.wait(0.2)
            end
        end)
        RJR.GravityTPActive = false
        GravityTPLast = tick()
        return arrived
    end

    local function GravityTPStep()
        if FleeActive or RJR.VEscapeActive or RJR.PortalTPActive or HopActive() then return end
        if tick() - GravityTPLast < GRAVITY_TP_COOLDOWN or tick() - LastSkillCastTime < 0.5 then return end
        local targetRoot, myRoot = CurrentTargetRoot, GetHRP(LocalPlayer)
        local aim = (targetRoot and targetRoot.Parent and targetRoot.Position)
            or (CurrentTarget and RJR.TargetTrackPos) or nil
        if not aim or not myRoot then return end
        if (aim - myRoot.Position).Magnitude <= GRAVITY_TP_MIN then return end
        if not RJR.GravityTeleport(RJR:SafeGoal(myRoot.CFrame.Rotation + aim + Vector3.new(0, 3, 0), false), aim) then
            GravityTPLast = tick() - GRAVITY_TP_COOLDOWN + 1.5
        end
    end

    local function ReleaseStrayFlight()
        local tool, myRoot, hum = FindGravityTool(), GetHRP(LocalPlayer), GetHumanoid(LocalPlayer)
        if tool and myRoot and hum and tool.InFlight.Value and tick() - GravityTPLast > 1.2 then
            InvokeBlankRemotes(hum, "F", myRoot.CFrame)
        end
    end

    task.spawn(function()
        while true do
            task.wait(0.2)
            if Settings.GravityTP and Settings.AutoBounty and not RJR.GravityTPActive then
                SafeCall(ReleaseStrayFlight)
                SafeCall(GravityTPStep)
            end
        end
    end)
end

-- Auto Portal Gateway
do
    local GuiService = game:GetService("GuiService")
    local Localizer = nil
    task.spawn(function()
        pcall(function()
            Localizer = require(ReplicatedStorage:WaitForChild("Localization"):WaitForChild("AutoLocalizer"))
        end)
    end)

    local AutoPortalConfig = {
        MinDistance = 950,
        MinSaveDistance = 380,
        Cooldown = 8,
        FailCooldown = 3,
        SkillHold = 0.15,
        MenuWait = 2.0,
        TeleportWait = 1.6,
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
        elseif type(getconnections) == "function" then
            pcall(function()
                for _, conn in ipairs(getconnections(button.MouseButton1Click)) do conn:Fire() end
                for _, conn in ipairs(getconnections(button.Activated)) do conn:Fire() end
            end)
        end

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
                        and item.Name:lower():find("portal", 1, true) then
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

    local function AutoPortalStep()
        if PortalBusy or RJR.PortalTPActive or not Settings.AutoBounty then return end
        if FleeActive or RJR.VEscapeActive or RJR.GravityTPActive or HopActive() then return end
        if tick() < PortalNextTry or tick() - LastSkillCastTime < 0.5 then return end

        local targetRoot = CurrentTargetRoot
        local myRoot = GetHRP(LocalPlayer)
        local targetPos = (targetRoot and targetRoot.Parent and targetRoot.Position)
            or (CurrentTarget and RJR.TargetTrackPos) or nil
        if not targetPos or not myRoot then return end

        local distance = (targetPos - myRoot.Position).Magnitude
        if distance < AutoPortalConfig.MinDistance then return end

        local destination, nearestDist = GetNearestGateway(targetPos)
        if not destination or nearestDist >= (distance - AutoPortalConfig.MinSaveDistance) then
            return
        end

        local portalTool = FindPortalFruit()
        if not portalTool then return end

        PortalBusy = true
        RJR.PortalTPActive = true
        LockWeapon("portal-tp", AutoPortalConfig.MenuWait + AutoPortalConfig.TeleportWait + 1)
        StopTween()
        NoclipStop()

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

        local success, err = pcall(function()
            if not EquipTool(portalTool) then
                error("Cannot equip Portal")
            end

            task.wait(0.12)
            SendSkillKey("C", AutoPortalConfig.SkillHold)

            local label = nil
            local deadline = tick() + AutoPortalConfig.MenuWait
            while tick() < deadline do
                label = FindGatewayLabel(destination)
                if label then break end
                task.wait(0.07)
            end

            if not label then
                error("Portal menu did not open or destination was not found: " .. destination)
            end

            local beforePos = myRoot.Position
            if not ClickGatewayLabel(label) then
                error("Could not select Portal destination: " .. destination)
            end

            local tpDeadline = tick() + AutoPortalConfig.TeleportWait
            local nudged = false
            while tick() < tpDeadline do
                local root = GetHRP(LocalPlayer)
                if not root or (root.Position - beforePos).Magnitude > 250 then
                    break
                end
                if not nudged and tick() - (tpDeadline - AutoPortalConfig.TeleportWait) > 0.25 then
                    nudged = true
                    root.CFrame = root.CFrame * CFrame.new(0, 0, -3)
                end
                task.wait(0.06)
            end
        end)

        if holdConn then
            holdConn:Disconnect()
        end

        if not success then
            warn("[AutoPortal] " .. tostring(err))
        end

        if success then
            RJR.LastTeleportAt = tick()
        end
        PortalNextTry = tick() + (success and AutoPortalConfig.Cooldown or AutoPortalConfig.FailCooldown)
        WeaponLockUntil = tick()
        RJR.PortalTPActive = false
        PortalBusy = false
    end

    task.spawn(function()
        while task.wait(0.4) do
            if Settings.AutoPortal then
                SafeCall(AutoPortalStep)
            end
        end
    end)
end

-- ═══════════════════════════════════════════════════════════════
-- FAST ATTACK, FRUIT M1, VOID FRUIT M1 & DRAGONSTORM (DEEP SLEEP)
-- ═══════════════════════════════════════════════════════════════
do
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
                folder.ChildAdded:Connect(checkChild)
            end
        end
    end)

    -- Tầm RE/RegisterHit + Encrypted FastAttack hợp lệ trên server Blox Fruits (58 studs): cho phép bào máu & phá Ken từ quỹ đạo né trên cao 31-35 studs mà địch dưới đất đánh không tới
    local M1_RANGE = 58
    local M1_RANGE_SQ = M1_RANGE * M1_RANGE

    local function IsAttackSuppressed()
        return not Settings.AutoBounty
            or FleeActive
            or RJR.VEscapeActive
            or RJR.PortalTPActive
            or RJR.GravityTPActive
            or HopActive()
            or IsWeaponLocked()
    end

    -- Tiền cấp phát cấu trúc hitList cho nhánh 1 mục tiêu PvP (0 cấp phát bảng & closure mỗi nhát chém)
    local SingleHitPair = { nil, nil }
    local SingleHitList = { SingleHitPair }
    local CachedTargetCharForHead = nil
    local CachedTargetHead = nil
    local MultiHitList = {}
    local MultiSeen = {}

    local function ResolveFastAttackPayload()
        local myRoot = GetHRP(LocalPlayer)
        if not myRoot then return nil, nil end
        local myPos = myRoot.Position
        local myChar = LocalCharCache.Char or LocalPlayer.Character

        local tRoot = CurrentTargetRoot
        local tChar = CurrentTarget and CurrentTarget.Character
        if tRoot and tRoot.Parent == tChar and tChar then
            local d = tRoot.Position - myPos
            if d:Dot(d) <= M1_RANGE_SQ then
                local hum = tChar:FindFirstChildOfClass("Humanoid")
                if hum and hum.Health > 0 then
                    -- Khi máu địch <= 15% và đang có sẵn Skill hồi xong, nhường phát dứt điểm cho Skill để 0% bị Suspicious Kill (nếu đang hồi sạch chiêu thì đánh dứt điểm luôn)
                    if not RJR.SkillsEmpty and (hum.Health / math.max(hum.MaxHealth, 1)) <= 0.15 then
                        return nil, nil
                    end
                    if CachedTargetCharForHead ~= tChar or not CachedTargetHead or CachedTargetHead.Parent ~= tChar then
                        CachedTargetCharForHead = tChar
                        CachedTargetHead = tChar:FindFirstChild("Head") or tRoot
                    end
                    SingleHitPair[1] = tChar
                    SingleHitPair[2] = tRoot
                    return CachedTargetHead, SingleHitList
                end
            end
        end

        local chars = Workspace:FindFirstChild("Characters")
        if not chars then return nil, nil end

        table.clear(MultiHitList)
        table.clear(MultiSeen)
        local mainHead = nil

        for _, model in ipairs(chars:GetChildren()) do
            if model ~= myChar and not MultiSeen[model] then
                local root = model:FindFirstChild("HumanoidRootPart")
                if root then
                    local d = root.Position - myPos
                    if d:Dot(d) <= M1_RANGE_SQ then
                        local hum = model:FindFirstChildOfClass("Humanoid")
                        if hum and hum.Health > 0 then
                            MultiSeen[model] = true
                            if not mainHead then
                                mainHead = model:FindFirstChild("Head") or root
                            end
                            MultiHitList[#MultiHitList + 1] = { model, root }
                        end
                    end
                end
            end
        end

        if not mainHead then return nil, nil end
        return mainHead, MultiHitList
    end

    local CachedSeedValue, CachedSeedTime = 1, 0
    local CachedEncTs, CachedEncName = -1, nil

    local function FirePrimaryFastAttack(mainHead, hitList)
        AttackState.AttackRemote:FireServer(0)
        AttackState.HitRemote:FireServer(mainHead, hitList)
    end

    local function FireEncryptedFastAttack(mainHead, hitList)
        local now = os.clock()
        if AttackState.Seed and (now - CachedSeedTime) > 15 then
            CachedSeedValue = AttackState.Seed:InvokeServer() or 1
            CachedSeedTime = now
        end
        local encryptedId = bit32.bxor(AttackState.FoundRemoteId + 909090, CachedSeedValue * 2)
        local timestamp = math.floor(Workspace:GetServerTimeNow() / 10 % 10) + 1
        if timestamp ~= CachedEncTs then
            CachedEncTs = timestamp
            CachedEncName = string.gsub("RE/RegisterHit", ".", function(c)
                return string.char(bit32.bxor(string.byte(c), timestamp))
            end)
        end
        AttackState.FoundRemote:FireServer(CachedEncName, encryptedId, mainHead, hitList)
    end

    local function PerformFastAttack()
        local char = SyncLocalCharCache()
        if not char then return end
        local tool = char:FindFirstChildOfClass("Tool")
        local wantTip = Settings.HoldWeapon
        if wantTip and wantTip ~= "" and (not tool or tool.ToolTip ~= wantTip) and (tick() - LastSkillCastTime) > 0.22 then
            local holdTool = FindWeaponTool(wantTip)
            if holdTool then
                EquipTool(holdTool)
                tool = char:FindFirstChildOfClass("Tool")
            end
        end
        -- Không bao giờ gửi RE/RegisterHit khi đang cầm Súng (0 sát thương M1 server, chỉ làm nghẽn anti-spam M1)
        if not tool or tool.ToolTip == "Gun" then return end
        local mainHead, hitList = ResolveFastAttackPayload()
        if not mainHead or not hitList then return end
        if not AttackState.AttackRemote then
            AttackState.AttackRemote = Net:WaitForChild("RE/RegisterAttack")
            AttackState.HitRemote = Net:WaitForChild("RE/RegisterHit")
            AttackState.Seed = Net:FindFirstChild("seed")
        end
        pcall(FirePrimaryFastAttack, mainHead, hitList)
        if AttackState.FoundRemote and AttackState.FoundRemoteId then
            pcall(FireEncryptedFastAttack, mainHead, hitList)
        end
    end

    task.spawn(function()
        while true do
            if not Settings.FastAttack or IsAttackSuppressed() then
                task.wait(0.12)
                continue
            end
            local startTime = tick()
            SafeCall(PerformFastAttack)
            local elapsed = tick() - startTime
            task.wait(math.max(0.09 - elapsed, 0.085))
        end
    end)

    local function GetPlayerFruit()
        return FindWeaponTool("Blox Fruit")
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

    local VOID_M1_DIRECTION = Vector3.new(9e30, 9e30, 9e30)

    local function CallFruitLeftClick(remote, dir, combo)
        remote:FireServer(dir, combo, true)
    end

    task.spawn(function()
        while true do
            if not Settings.FruitM1 or IsAttackSuppressed() then
                task.wait(0.5)
                continue
            end
            task.wait(0.15)
            if IsAttackSuppressed() then continue end
            local root = CurrentTargetRoot
            local myRoot = GetHRP(LocalPlayer)
            if not root or not root.Parent or not myRoot then continue end
            local delta = root.Position - myRoot.Position
            local dSq = delta:Dot(delta)
            if dSq > 3600 or dSq < 0.0001 then continue end

            local fruit = GetPlayerFruit()
            local remote = fruit and fruit:FindFirstChild("LeftClickRemote")
            if not remote then continue end

            local dir = delta / math.sqrt(dSq)
            pcall(CallFruitLeftClick, remote, dir, 1)
        end
    end)

    task.spawn(function()
        while true do
            if not Settings.VoidFruitM1 or IsAttackSuppressed() then
                task.wait(0.5)
                continue
            end
            task.wait(0.1)
            if IsAttackSuppressed() then continue end
            local fruit = GetPlayerFruit()
            local remote = fruit and fruit:FindFirstChild("LeftClickRemote")
            if not remote then continue end
            local maxCombo = GetMaxCombo(fruit)
            pcall(CallFruitLeftClick, remote, VOID_M1_DIRECTION, maxCombo)
        end
    end)

    local Dragon = {
        Ready = false,
        ShootFunc = nil,
        Index = nil,
        Validator2 = nil,
        ShootRemote = nil,
        HitBuf = { nil },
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
            Dragon.Validator2 = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Validator2")
            Dragon.ShootRemote = Net:WaitForChild("RE/ShootGunEvent")
        end)
        if ok and Dragon.ShootFunc and Dragon.Validator2 and Dragon.ShootRemote then
            Dragon.Ready = true
        end
    end

    local function FireDragonShot(pos, hit)
        if not Dragon.ShootFunc or not Dragon.Index then return end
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
        Dragon.HitBuf[1] = hit
        Dragon.Validator2:FireServer(math.floor(u80 / u23 * 16777215), u26)
        Dragon.ShootRemote:FireServer(pos, Dragon.HitBuf)
    end

    task.spawn(function()
        while true do
            if not Settings.Dragonstorm or IsAttackSuppressed() then
                task.wait(0.5)
                continue
            end
            if not Dragon.Ready then
                InitDragon()
                if not Dragon.Ready then
                    task.wait(1)
                    continue
                end
            end
            task.wait()
            if IsAttackSuppressed() then continue end
            local char = LocalPlayer.Character
            local tool = char and char:FindFirstChildOfClass("Tool")
            if not tool or tool.Name ~= "Dragonstorm" then
                task.wait(0.2)
                continue
            end
            local targetRoot = CurrentTargetRoot
            local myRoot = GetHRP(LocalPlayer)
            if not targetRoot or not targetRoot.Parent or not myRoot then
                task.wait(0.12)
                continue
            end
            local d = targetRoot.Position - myRoot.Position
            if d:Dot(d) > 202500 then
                task.wait(0.12)
                continue
            end
            FireDragonShot(targetRoot.Position, targetRoot)
        end
    end)
end

-- ═══════════════════════════════════════════════════════════════
-- MAIN TARGET LOOP, CHARACTER RESPAWN, ANTI-SIT, LAVA & ESP
-- ═══════════════════════════════════════════════════════════════
task.spawn(function()
    local lastLoopClock = tick()
    while true do
        task.wait(Settings.AutoBounty and 0.1 or 0.4)
        local nowTick = tick()
        local loopDt = math.clamp(nowTick - lastLoopClock, 0, 1.0)
        lastLoopClock = nowTick

        local loopOk = pcall(function()
            if not Settings.AutoBounty then
                if CurrentTarget then ResetTarget() end
                return
            end

            if not ChaseActive then StartChase() end
            if not SkillLoopThread then
                StartSkillLoop()
                InstallAimHooks()
            end

            local inFleeProtected = FleeActive or (nowTick < FleeGraceUntil)
            -- Đóng băng thời gian LockTime & EngagedAt trong lúc đang bay lên trời hồi máu
            if FleeActive and CurrentTarget then
                if TargetLockStart > 0 then
                    TargetLockStart += loopDt
                end
                if RJR.TargetEngagedAt then
                    RJR.TargetEngagedAt += loopDt
                end
            end

            if CurrentTarget then
                Stay:UpdateEngagement(CurrentTarget)
                local valid, reason, trackPos = EvaluateTarget(CurrentTarget)
                local gone = not CurrentTarget:IsDescendantOf(Players)
                if valid and not gone and not IsTempSkipped(CurrentTarget) then
                    TargetInvalidSince = nil
                    local tChar = CurrentTarget.Character
                    local tRoot = tChar and tChar:FindFirstChild("HumanoidRootPart") or nil
                    CurrentTargetRoot = tRoot
                    RJR.TargetTrackPos = (tRoot and tRoot.Position) or trackPos
                    local myHRP = GetHRP(LocalPlayer)

                    if tRoot then
                        RJR.UnstreamedLockAt = nil
                        RJR.UnstreamedNearAt = nil
                        local tHum = tChar and tChar:FindFirstChildOfClass("Humanoid") or nil
                        if tHum and tHum.MaxHealth > 0 then
                            local frac = tHum.Health / tHum.MaxHealth
                            if frac < (RJR.TargetLowestHP or 1) then
                                RJR.TargetLowestHP = frac
                            end
                        end
                        if myHRP and not FleeActive and (tRoot.Position - myHRP.Position).Magnitude <= 180 then
                            RJR.TargetEngagedAt = RJR.TargetEngagedAt or nowTick
                        end
                    elseif reason == "unstreamed" and trackPos then
                        -- Yêu cầu Roblox stream sớm đảo xa và tự bỏ mục tiêu nếu tới sát 2s vẫn là bóng ma rỗng
                        RJR.UnstreamedLockAt = RJR.UnstreamedLockAt or nowTick
                        if (nowTick - RJR.StreamReqAt) >= 1.2 then
                            RJR.StreamReqAt = nowTick
                            task.spawn(function()
                                pcall(LocalPlayer.RequestStreamAroundAsync, LocalPlayer, trackPos, 2)
                            end)
                        end
                        if myHRP and (trackPos - myHRP.Position).Magnitude <= 160 then
                            RJR.UnstreamedNearAt = RJR.UnstreamedNearAt or nowTick
                        else
                            RJR.UnstreamedNearAt = nil
                        end
                        if (RJR.UnstreamedNearAt and (nowTick - RJR.UnstreamedNearAt) >= 2.0)
                            or ((nowTick - RJR.UnstreamedLockAt) >= 18.0) then
                            MarkTempSkip(CurrentTarget, 25)
                            ResetTarget()
                        end
                    end
                elseif inFleeProtected and not gone and not IsTempSkipped(CurrentTarget)
                    and (reason == "missing_parts" or reason == "no_character" or reason == "too_far" or reason == "no_local_hrp") then
                    -- Giữ mục tiêu khi ở độ cao 1500+ studs / vùng Gravity khiến StreamingEnabled tạm ẩn HRP của địch dưới đất
                    CurrentTargetRoot = CurrentTarget.Character
                        and CurrentTarget.Character:FindFirstChild("HumanoidRootPart")
                else
                    ResetTarget()
                    TargetInvalidSince = nil
                end
            end

            if not inFleeProtected and CurrentTarget and TargetLockStart > 0 then
                local tHum = GetHumanoid(CurrentTarget)
                local curHPFrac = (tHum and tHum.MaxHealth > 0) and (tHum.Health / tHum.MaxHealth) or 1
                local baseLock = tonumber(Settings.LockTime) or 45
                -- Thêm 15s dứt điểm nếu địch đã yếu máu (< 35%), nhưng tự skip sớm sau 18s giao tranh nếu không kéo nổi 12% máu (runner/bug PvP)
                local effectiveLock = curHPFrac < 0.35 and (baseLock + 15) or baseLock
                local staleRunner = RJR.TargetEngagedAt
                    and (nowTick - RJR.TargetEngagedAt) >= 18
                    and (RJR.TargetLowestHP or 1) >= 0.88
                if staleRunner or (nowTick - TargetLockStart >= effectiveLock) then
                    MarkTempSkip(CurrentTarget, 35)
                    ResetTarget()
                    TargetInvalidSince = nil
                end
            end

            if not CurrentTarget and not Stay.Armed and not FleeActive then
                if nowTick >= NextTargetSwitch then
                    NextTargetSwitch = nowTick + 0.5
                    LastScanTime = nowTick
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

            -- Tuyệt đối không Hop Server khi đang bay trốn hồi máu hoặc vừa đáp xuống đảo (chờ 3s để Roblox stream lại người chơi)
            if not CurrentTarget and not inFleeProtected and LastScanTime >= TargetLostTime then
                if IsBountyAtRisk() then
                    HopInterruptedByDanger = true
                    if not HopActive() then
                        DoServerHop()
                    end
                elseif not HopActive() and nowTick >= HopCooldownUntil then
                    DoServerHop()
                end
            end

            UpdateAimTarget()
        end)
        if not loopOk then
            LastCaughtError = "Main loop error (auto recovered)"
        end
    end
end)

LocalPlayer.CharacterAdded:Connect(function()
    FleeGraceUntil = 0
    task.wait(0.2)
    AimPredictor:Reset()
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
end)

-- AntiSit: lưu và Disconnect sạch các connection cũ trước khi bind nhân vật mới khi respawn
do
    local AntiSitBound = nil
    local SitPropConn = nil
    local SitStateConn = nil

    local function DisconnectAntiSit()
        if SitPropConn then
            pcall(function() SitPropConn:Disconnect() end)
            SitPropConn = nil
        end
        if SitStateConn then
            pcall(function() SitStateConn:Disconnect() end)
            SitStateConn = nil
        end
        AntiSitBound = nil
    end

    local function UnsitNow()
        local hum = GetHumanoid(LocalPlayer)
        if not hum or not hum.Sit then return false end
        pcall(function() hum.Sit = false end)
        pcall(function() hum:ChangeState(Enum.HumanoidStateType.GettingUp) end)
        return true
    end

    local function BindAntiSit()
        local hum = GetHumanoid(LocalPlayer)
        if not hum then
            DisconnectAntiSit()
            return
        end
        if hum == AntiSitBound and SitPropConn and SitStateConn then return end
        DisconnectAntiSit()
        AntiSitBound = hum
        SitPropConn = hum:GetPropertyChangedSignal("Sit"):Connect(function()
            if hum.Sit then UnsitNow() end
        end)
        SitStateConn = hum.StateChanged:Connect(function(_, newState)
            if newState == Enum.HumanoidStateType.Seated then UnsitNow() end
        end)
    end

    BindAntiSit()

    LocalPlayer.CharacterAdded:Connect(function()
        DisconnectAntiSit()
        task.wait(0.2)
        BindAntiSit()
    end)

    task.spawn(function()
        while true do
            task.wait(1.5)
            if GetHumanoid(LocalPlayer) ~= AntiSitBound then
                BindAntiSit()
            end
            UnsitNow()
        end
    end)
end

-- Lava Destroyer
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

    local function SweepLava(container)
        if not container then return end
        -- Xoá tức thì O(1) các cụm LavaParts cố định đã biết
        for _, islandName in ipairs({ "CircleIsland", "GhostShipInterior" }) do
            local isl = container:FindFirstChild(islandName)
            local lp = isl and isl:FindFirstChild("LavaParts")
            if lp then pcall(function() lp:Destroy() end) end
        end
        -- Quét nền từng bước bằng GetChildren() với ngân sách 0.45ms/frame (KHÔNG gọi GetDescendants() toàn Map gây khựng khi execute)
        task.spawn(function()
            task.wait(0.4)
            pcall(function()
                local t0 = os.clock()
                local ops = 0
                local stack = { container }
                local top = 1
                while top > 0 do
                    local node = stack[top]
                    stack[top] = nil
                    top -= 1
                    if node and node.Parent then
                        if node ~= container then
                            CheckAndDestroyLava(node)
                        end
                        if node.Parent then
                            local children = node:GetChildren()
                            for i = 1, #children do
                                top += 1
                                stack[top] = children[i]
                            end
                        end
                    end
                    ops += 1
                    if ops >= 36 then
                        ops = 0
                        if (os.clock() - t0) >= 0.00045 then
                            task.wait()
                            t0 = os.clock()
                        end
                    end
                end
            end)
        end)
    end

    local mapFolder = Workspace:FindFirstChild("Map")
    if mapFolder then
        SweepLava(mapFolder)
        pcall(function()
            mapFolder.DescendantAdded:Connect(CheckAndDestroyLava)
        end)
    end
end

Players.PlayerRemoving:Connect(function(plr)
    if plr == CurrentTarget then
        ResetTarget()
    end
end)

-- ESP System
do
    local ESPObjects = {}

    local function RemoveESP(player)
        local objects = ESPObjects[player]
        if not objects then return end
        ESPObjects[player] = nil
        pcall(function() objects.Gui:Destroy() end)
    end

    local LOW_HP = Color3.fromRGB(255, 92, 100)
    local FULL_HP = Color3.fromRGB(94, 230, 160)

    local SharedHighlight = Instance.new("Highlight")
    SharedHighlight.Name = "ESP_Highlight"
    SharedHighlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    SharedHighlight.FillColor = Color3.fromRGB(255, 80, 80)
    SharedHighlight.FillTransparency = 0.6
    SharedHighlight.OutlineColor = Color3.new(1, 1, 1)
    SharedHighlight.OutlineTransparency = 0.1
    SharedHighlight.Enabled = false
    SharedHighlight.Parent = Workspace

    local function make(className, props, parent)
        local object = Instance.new(className)
        for key, value in pairs(props) do object[key] = value end
        object.Parent = parent
        return object
    end

    local function round(parent)
        make("UICorner", { CornerRadius = UDim.new(1, 0) }, parent)
    end

    local function label(name, order, color, parent)
        return make("TextLabel", {
            Name = name, LayoutOrder = order, BackgroundTransparency = 1,
            Font = Enum.Font.GothamBold, TextColor3 = color,
            TextStrokeTransparency = 0.2, RichText = true, Text = "",
            AutomaticSize = Enum.AutomaticSize.X
        }, parent)
    end

    local function build(player, character, head)
        RemoveESP(player)

        local gui = make("BillboardGui", {
            Name = "AxiomTag", Adornee = head, AlwaysOnTop = true,
            MaxDistance = math.huge, LightInfluence = 0, AutoLocalize = false,
            SizeOffset = Vector2.new(0, 0.5),
            StudsOffsetWorldSpace = Vector3.new(0, 2, 0)
        }, head)

        make("UIListLayout", {
            SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2),
            HorizontalAlignment = Enum.HorizontalAlignment.Center,
            VerticalAlignment = Enum.VerticalAlignment.Bottom
        }, gui)

        local title = label("Title", 1, Color3.new(1, 1, 1), gui)
        title.BackgroundColor3 = Color3.fromRGB(23, 28, 41)
        title.BackgroundTransparency = 0.2
        make("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, title)
        round(title)

        local info = label("Info", 2, Color3.fromRGB(207, 224, 255), gui)

        local track = make("Frame", {
            Name = "HealthTrack", LayoutOrder = 3, Size = UDim2.fromOffset(140, 7),
            BackgroundColor3 = Color3.fromRGB(27, 32, 48), BorderSizePixel = 0
        }, gui)
        round(track)
        local fill = make("Frame", {
            Name = "HealthFill", Size = UDim2.fromScale(1, 1), BorderSizePixel = 0
        }, track)
        round(fill)

        local objects = {
            Character = character, Head = head, Gui = gui,
            Title = title, Info = info, Track = track, Fill = fill
        }
        ESPObjects[player] = objects
        return objects
    end

    local RenderPartsBuf = {}

    local function render(player, objects, humanoid, root, myRoot, size)
        local parts = RenderPartsBuf
        table.clear(parts)

        if Settings.ESP_ShowLevel then
            parts[#parts + 1] = '<font color="#FFD97A">Lv.' .. tostring(GetLevel(player) or "???") .. '</font>'
        end
        if Settings.ESP_ShowPVP then
            parts[#parts + 1] = IsPVPEnabled(player)
                and '<font color="#FF9FB0">⚔ PVP</font>'
                or '<font color="#AAB2C5">PVP OFF</font>'
        end
        if Settings.ESP_ShowDistance and myRoot then
            parts[#parts + 1] = math.floor((myRoot.Position - root.Position).Magnitude) .. "m"
        end

        if objects.Title.Text ~= player.Name then
            objects.Title.Text = player.Name
        end
        local titleVisible = Settings.ESP_ShowName == true
        if objects.Title.Visible ~= titleVisible then
            objects.Title.Visible = titleVisible
        end

        local infoText = table.concat(parts, " · ")
        if objects.Info.Text ~= infoText then
            objects.Info.Text = infoText
        end
        local infoVisible = #parts > 0
        if objects.Info.Visible ~= infoVisible then
            objects.Info.Visible = infoVisible
        end

        if objects.LastSize ~= size then
            objects.LastSize = size
            objects.Title.TextSize = size + 3
            objects.Title.Size = UDim2.fromOffset(0, size + 9)
            objects.Info.TextSize = size
            objects.Info.Size = UDim2.fromOffset(0, size + 4)
            objects.Gui.Size = UDim2.fromOffset(size * 22, size * 2 + 28)
        end

        local ratio = math.clamp(humanoid.Health / math.max(humanoid.MaxHealth, 1), 0, 1)
        local trackVisible = Settings.ESP_ShowHealth == true
        if objects.Track.Visible ~= trackVisible then
            objects.Track.Visible = trackVisible
        end
        if objects.LastRatio ~= ratio then
            objects.LastRatio = ratio
            objects.Fill.Size = UDim2.fromScale(ratio, 1)
            objects.Fill.BackgroundColor3 = LOW_HP:Lerp(FULL_HP, ratio)
        end
    end

    local function update(player, myRoot, size)
        local character = player.Character
        local head = character and character:FindFirstChild("Head")
        local root = character and character:FindFirstChild("HumanoidRootPart")
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")

        if not (head and root and humanoid) or humanoid.Health <= 0 then
            RemoveESP(player)
            return
        end

        local objects = ESPObjects[player]
        if not objects or objects.Character ~= character or objects.Head ~= head or not objects.Gui.Parent then
            objects = build(player, character, head)
        end
        render(player, objects, humanoid, root, myRoot, size)
    end

    Players.PlayerRemoving:Connect(RemoveESP)

    task.spawn(function()
        while true do
            task.wait(Settings.ESP and 0.9 or 2.0)
            if Settings.ESP then
                local tgtChar = CurrentTarget and CurrentTarget.Character
                if tgtChar and tgtChar.Parent then
                    if SharedHighlight.Adornee ~= tgtChar then SharedHighlight.Adornee = tgtChar end
                    if not SharedHighlight.Enabled then SharedHighlight.Enabled = true end
                elseif SharedHighlight.Enabled then
                    SharedHighlight.Enabled = false
                    SharedHighlight.Adornee = nil
                end
                local myRoot = GetHRP(LocalPlayer)
                local size = math.clamp(tonumber(Settings.ESP_FontSize) or 16, 8, 28)
                for _, player in ipairs(Players:GetPlayers()) do
                    if player ~= LocalPlayer then SafeCall(update, player, myRoot, size) end
                end
            else
                if SharedHighlight.Enabled then
                    SharedHighlight.Enabled = false
                    SharedHighlight.Adornee = nil
                end
                for player in pairs(ESPObjects) do RemoveESP(player) end
            end
        end
    end)
end

-- ═══════════════════════════════════════════════════════════════
-- CONFIG SAVE / LOAD / EXPORT & INITIALIZATION
-- ═══════════════════════════════════════════════════════════════
local HttpService = game:GetService("HttpService")
local CONFIG_FOLDER = "AutoBountyMain"
local LEGACY_CONFIG_FILE = CONFIG_FOLDER .. "/config.json"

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
local CONFIG_FALLBACK_FILE = "AutoBountyMain_config_" .. ACCOUNT_TAG .. ".json"

local function EnsureConfigFolder()
    if type(isfolder) == "function" and type(makefolder) == "function" then
        if not isfolder(CONFIG_FOLDER) then
            pcall(makefolder, CONFIG_FOLDER)
        end
        return true
    end
    return false
end

local LastSaveError = nil
local LastSaveOk = false

function SaveConfig(silent)
    if type(writefile) ~= "function" then
        LastSaveError = "Executor does not support writefile"
        LastSaveOk = false
        return false
    end
    EnsureConfigFolder()
    for _, key in ipairs({ "BountyBase", "AutoBountyBountyBase", "AutoBountyEarned", "AutoBountyRunTime" }) do
        Settings[key] = nil
    end
    local ok, encoded = pcall(function() return HttpService:JSONEncode(Settings) end)
    if not ok then
        LastSaveError = "Serialize failed: " .. tostring(encoded)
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
            err = tostring(err) .. " / fallback failed too: " .. tostring(err3)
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
    if type(isfile) ~= "function" or type(readfile) ~= "function" then
        return false
    end
    local source = CONFIG_FILE
    if not isfile(CONFIG_FILE) then
        if isfile(CONFIG_FALLBACK_FILE) then
            source = CONFIG_FALLBACK_FILE
        elseif isfile(LEGACY_CONFIG_FILE) then
            source = LEGACY_CONFIG_FILE
        else
            return false
        end
    end
    local ok, raw = pcall(readfile, source)
    if not ok or type(raw) ~= "string" or raw == "" then
        return false
    end
    local ok2, data = pcall(function() return HttpService:JSONDecode(raw) end)
    if not ok2 or type(data) ~= "table" then
        return false
    end

    ApplyConfigTable(data)
    Settings.Language = tostring(Settings.Language or "English")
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

    ConfigLoading = false
    if source ~= CONFIG_FILE then
        SaveConfig(true)
    end
    return true
end

Stay.Performance:SetEnabled(Settings.FPSBoost)

ConfigExport = ConfigExport or {}

do
    local KEYWORDS = {
        ["and"] = true, ["break"] = true, ["do"] = true, ["else"] = true, ["elseif"] = true,
        ["end"] = true, ["false"] = true, ["for"] = true, ["function"] = true, ["if"] = true,
        ["in"] = true, ["local"] = true, ["nil"] = true, ["not"] = true, ["or"] = true,
        ["repeat"] = true, ["return"] = true, ["then"] = true, ["true"] = true,
        ["until"] = true, ["while"] = true
    }

    local function IsIdentifierKey(key)
        return type(key) == "string"
            and key:match("^[%a_][%w_]*$") ~= nil
            and not KEYWORDS[key]
    end

    local function Quote(text)
        local escaped = text:gsub("\\", "\\\\"):gsub("\"", "\\\"")
        escaped = escaped:gsub("%c", function(c)
            if c == "\n" then return "\\n" end
            if c == "\r" then return "\\r" end
            if c == "\t" then return "\\t" end
            return string.format("\\%d", string.byte(c))
        end)
        return "\"" .. escaped .. "\""
    end

    local function KeyToLua(key)
        if IsIdentifierKey(key) then return key end
        if type(key) == "number" and key == math.floor(key) then
            return "[" .. string.format("%d", key) .. "]"
        end
        return "[" .. Quote(tostring(key)) .. "]"
    end

    local ToLua
    ToLua = function(value, indent)
        local kind = type(value)
        if kind == "number" then
            if value ~= value or value == math.huge or value == -math.huge then return "0" end
            if value == math.floor(value) and math.abs(value) < 1e15 then
                return string.format("%d", value)
            end
            return string.format("%.14g", value)
        elseif kind == "boolean" then
            return value and "true" or "false"
        elseif kind == "string" then
            return Quote(value)
        elseif kind == "table" then
            local pad = string.rep("    ", indent)
            local inner = string.rep("    ", indent + 1)
            local parts = {}
            local arrayLen = #value
            for i = 1, arrayLen do
                parts[#parts + 1] = inner .. ToLua(value[i], indent + 1)
            end
            local keys = {}
            for key in pairs(value) do
                local isArrayIndex = type(key) == "number" and key >= 1 and key <= arrayLen
                    and key == math.floor(key)
                if not isArrayIndex then
                    keys[#keys + 1] = key
                end
            end
            table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
            for _, key in ipairs(keys) do
                parts[#parts + 1] = inner .. KeyToLua(key) .. " = " .. ToLua(value[key], indent + 1)
            end
            if #parts == 0 then return "{}" end
            return "{\n" .. table.concat(parts, ",\n") .. ",\n" .. pad .. "}"
        end
        return "nil"
    end

    function ConfigExport.Text(data)
        local clean = {}
        for key, value in pairs(data or {}) do
            if not IsSkippedConfigKey(key) then
                clean[key] = value
            end
        end
        return "getgenv().Config = " .. ToLua(clean, 0)
    end
end

local LastSavedSnapshot = nil
task.spawn(function()
    while true do
        task.wait(30)
        if Settings.AutoSaveConfig and type(writefile) == "function" and not ConfigLoading then
            local ok, snapshot = pcall(function() return HttpService:JSONEncode(Settings) end)
            if ok and snapshot and snapshot ~= LastSavedSnapshot then
                SaveConfig(true)
                LastSavedSnapshot = snapshot
            end
        end
    end
end)

if Settings.AutoLoadConfig then
    task.spawn(function()
        task.wait(0.5)
        LoadConfig(true)
        if InjectedConfig then
            ConfigLoading = true
            ApplyConfigTable(InjectedConfig)
            ConfigLoading = false
            if Settings.AutoSaveConfig then
                SaveConfig(true)
            end
        end
        ConfigLoading = false
        TeamConfigReady = true
        if RebuildTargetFilterCaches then RebuildTargetFilterCaches() end
        Stay.Performance:SetEnabled(Settings.FPSBoost)
        if SyncOptionalVisualLoops then SyncOptionalVisualLoops() end
        local ok, snapshot = pcall(function() return HttpService:JSONEncode(Settings) end)
        if ok then LastSavedSnapshot = snapshot end
    end)
else
    ConfigLoading = false
    if InjectedConfig then
        ApplyConfigTable(InjectedConfig)
    end
    TeamConfigReady = true
    if RebuildTargetFilterCaches then RebuildTargetFilterCaches() end
    Stay.Performance:SetEnabled(Settings.FPSBoost)
    if SyncOptionalVisualLoops then SyncOptionalVisualLoops() end
    if Settings.AutoSaveConfig then
        SaveConfig(true)
        local ok, snapshot = pcall(function() return HttpService:JSONEncode(Settings) end)
        if ok then LastSavedSnapshot = snapshot end
    end
end

if getgenv then
    getgenv().AutoBountyMainReady = true
end

-- Standalone mode: đồng bộ bảng getgenv().Config với Settings hiện hành
if getgenv then
    local env = getgenv()
    env.Config = type(env.Config) == "table" and env.Config or {}
    for key, value in pairs(Settings) do
        if env.Config[key] == nil then
            env.Config[key] = value
        end
    end
end

-- ═══════════════════════════════════════════════════════════════
-- AUTO RE-EXECUTE (DEFAULT TELEPORT & SEA TRAVEL PERSISTENCE)
-- ═══════════════════════════════════════════════════════════════
do
    local RAW_SCRIPT_URL = "https://raw.githubusercontent.com/ThienbaoSylphin/SylPhin/refs/heads/main/Auto_Bounty_SylPhin_Optimized%20(1).lua"
    local ReExecuteQueued = false

    local function ResolveQueueOnTeleport()
        if type(queue_on_teleport) == "function" then
            return queue_on_teleport
        end
        if type(queueonteleport) == "function" then
            return queueonteleport
        end
        if type(syn) == "table" and type(syn.queue_on_teleport) == "function" then
            return syn.queue_on_teleport
        end
        if type(fluxus) == "table" and type(fluxus.queue_on_teleport) == "function" then
            return fluxus.queue_on_teleport
        end
        local env = getgenv and getgenv()
        if type(env) == "table" then
            if type(env.queue_on_teleport) == "function" then
                return env.queue_on_teleport
            end
            if type(env.queueonteleport) == "function" then
                return env.queueonteleport
            end
        end
        return nil
    end

    local function BuildReExecutePayload()
        local exportedCfg = "getgenv().Config = getgenv().Config or {}"
        if ConfigExport and type(ConfigExport.Text) == "function" then
            local okCfg, cfgStr = pcall(ConfigExport.Text, Settings)
            if okCfg and type(cfgStr) == "string" and cfgStr ~= "" then
                exportedCfg = cfgStr
            end
        end

        local safeUrl = string.format("%q", tostring(RAW_SCRIPT_URL or ""))
        return table.concat({
            exportedCfg,
            "task.spawn(function()",
            "    local url = " .. safeUrl,
            "    if type(url) ~= \"string\" or not url:match(\"^https?://\") then",
            "        warn(\"[SylPhin] Chưa dán link raw hợp lệ vào RAW_SCRIPT_URL để Auto Re-Execute!\")",
            "        return",
            "    end",
            "    local body = nil",
            "    for attempt = 1, 3 do",
            "        local ok, res = pcall(function()",
            "            return game:HttpGet(url)",
            "        end)",
            "        if ok and type(res) == \"string\" and #res > 0 then",
            "            body = res",
            "            break",
            "        end",
            "        if attempt < 3 then",
            "            task.wait(1.2 * attempt)",
            "        end",
            "    end",
            "    if not body then",
            "        warn(\"[SylPhin] Auto Re-Execute tải script thất bại sau 3 lần thử.\")",
            "        return",
            "    end",
            "    local fn, loadErr = loadstring(body)",
            "    if type(fn) == \"function\" then",
            "        pcall(fn)",
            "    else",
            "        warn(\"[SylPhin] Auto Re-Execute lỗi biên dịch: \" .. tostring(loadErr))",
            "    end",
            "end)"
        }, "\n")
    end

    QueueReExecute = function()
        if ReExecuteQueued then
            return true
        end
        local queueFn = ResolveQueueOnTeleport()
        if type(queueFn) ~= "function" then
            return false
        end
        local payload = BuildReExecutePayload()
        local ok = pcall(queueFn, payload)
        if ok then
            ReExecuteQueued = true
            return true
        end
        return false
    end

    if LocalPlayer and LocalPlayer.OnTeleport then
        pcall(function()
            LocalPlayer.OnTeleport:Connect(function()
                if HUD and HUD.SaveSessionState then
                    pcall(HUD.SaveSessionState)
                end
                QueueReExecute()
            end)
        end)
    end
end
