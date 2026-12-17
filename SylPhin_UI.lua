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
pcall(function()
	if not (utf8 and utf8.codes) then return end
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
end)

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
			visibleCount = visibleCount + 1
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
				leftHeight = leftHeight + estimate + 10
			else
				target = page.Right
				rightHeight = rightHeight + estimate + 10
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
	section.Count = section.Count + 1
	row.LayoutOrder = section.Count
	row.Parent = section.Container -- must stay the LAST child of Container
	section.Est = section.Est + estimate + 6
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
			height = height + 32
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
				visibleCount = visibleCount + 1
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
		if type(devicePath) == "string" and devicePath ~= "" and type(isfile) == "function" and type(readfile) == "function" and isfile(devicePath) then
			local raw = readfile(devicePath)
			if type(raw) == "string" and raw ~= "" then
				local data = HttpService:JSONDecode(raw)
				if type(data) == "table" then
					win.Lite = data.Lite == true
				end
			end
		end
	end)
	Runtime.Lite = win.Lite

	local function EnsureFolder()
		pcall(function()
			if type(folder) == "string" and folder ~= "" and type(makefolder) == "function" then
				local exists = false
				if type(isfolder) == "function" then
					local okF, resF = pcall(isfolder, folder)
					exists = okF and resF == true
				end
				if not exists then
					pcall(makefolder, folder)
				end
			end
		end)
	end

	if opts.Device then
		win.Device = tostring(opts.Device) == "Mobile" and "Mobile" or "PC"
	elseif UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		win.Device = "Mobile"
	end

	--------------------------------------------------------------------------
	-- ScreenGui (built off-DOM first to avoid 1,500+ live iOS Metal layout passes)
	--------------------------------------------------------------------------
	local gui = Create("ScreenGui", {
		Name = "SylPhinUI",
		Enabled = true,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = tonumber(opts.DisplayOrder) or 50,
		IgnoreGuiInset = false,
	})
	win.Gui = gui

	local mounted = false
	local function ClearOldSylPhinGuis(container)
		if not container then return end
		for _ = 1, 4 do
			local okFind, old = pcall(container.FindFirstChild, container, "SylPhinUI")
			if not okFind or not old or old == gui then break end
			if not pcall(old.Destroy, old) then break end
		end
	end

	local function MountGui()
		if mounted or win.Destroyed then return end
		mounted = true
		local isMobileDevice = (win.Device == "Mobile")
		if not isMobileDevice then
			pcall(function()
				if type(syn) == "table" and type(syn.protect_gui) == "function" and type(gethui) ~= "function" then
					syn.protect_gui(gui)
				end
			end)
		end

		local candidates = {}
		if type(gethui) == "function" then
			local okHui, hui = pcall(gethui)
			if okHui and typeof(hui) == "Instance" then
				candidates[#candidates + 1] = hui
			end
		end
		if isMobileDevice then
			local pg = (LocalPlayer and LocalPlayer:FindFirstChildOfClass("PlayerGui"))
				or (LocalPlayer and LocalPlayer:WaitForChild("PlayerGui", 10))
			if pg then candidates[#candidates + 1] = pg end
			local okCg, cg = pcall(game.GetService, game, "CoreGui")
			if okCg and cg then candidates[#candidates + 1] = cg end
		else
			local okCg, cg = pcall(game.GetService, game, "CoreGui")
			if okCg and cg then candidates[#candidates + 1] = cg end
			local pg = (LocalPlayer and LocalPlayer:FindFirstChildOfClass("PlayerGui"))
				or (LocalPlayer and LocalPlayer:WaitForChild("PlayerGui", 10))
			if pg then candidates[#candidates + 1] = pg end
		end

		for _, target in ipairs(candidates) do
			ClearOldSylPhinGuis(target)
			local okParent = pcall(function()
				gui.Parent = target
			end)
			if okParent and gui.Parent == target then
				break
			end
		end
	end
	win._mount = MountGui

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
			fpsFrames = fpsFrames + 1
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
					sections = sections + 1
					features = features + section.Count
				end
				if section.Card.Visible then
					visibleCards = visibleCards + 1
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
			tab.SubCount = tab.SubCount + 1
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
			if type(writefile) ~= "function" or type(devicePath) ~= "string" or devicePath == "" then return end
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

		S.ToastOrder = S.ToastOrder + 1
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
		if type(writefile) ~= "function" then return false end
		local path = ConfigPath(name)
		if type(path) ~= "string" or path == "" then return false end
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
			writefile(path, HttpService:JSONEncode(data))
		end)
		return ok
	end)

	win.Load = Bind(win, function(name)
		if type(isfile) ~= "function" or type(readfile) ~= "function" then return false end
		local path = ConfigPath(name)
		if type(path) ~= "string" or path == "" then return false end
		local ok, data = pcall(function()
			if not isfile(path) then
				return nil
			end
			local raw = readfile(path)
			if type(raw) ~= "string" or raw == "" then return nil end
			return HttpService:JSONDecode(raw)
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
	if not opts.DeferMount then
		MountGui()
		uiScale.Scale = S.Scale * 0.94
		Tween(uiScale, { Scale = S.Scale }, 0.25, nil, nil, "scale")
	else
		uiScale.Scale = S.Scale
	end

	return win
end


SylPhinUI.Create = SylPhinUI.CreateWindow
SylPhinUI.Window = SylPhinUI.CreateWindow

return SylPhinUI

end)()

local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer
local MOBILE = (genv.SylPhinIsMobile ~= nil) and (genv.SylPhinIsMobile == true) or (game:GetService("UserInputService").TouchEnabled and not game:GetService("UserInputService").KeyboardEnabled)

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
    return string.format("%d:%02d:%02d", math.floor(seconds / 3600), math.floor((seconds % 3600) / 60), seconds % 60)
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
    DeferMount = true,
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
                local rowIndex = math.floor((index - 1) / 3)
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
if MOBILE then task.wait() end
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
if MOBILE then task.wait() end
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
        toastToken = toastToken + 1
        local token = toastToken
        toasting = true
        local displayMsg = trStatus(text)
        setProp(status, "Text", displayMsg)
        local okLen, uLen = pcall(function() return utf8 and utf8.len and utf8.len(displayMsg) end); local charCount = (okLen and uLen) or #displayMsg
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
if MOBILE then task.wait() end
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
if Window and Window._mount then
    Window._mount()
end

return UI
