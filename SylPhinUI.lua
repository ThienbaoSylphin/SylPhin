--[[
    ███████╗██╗   ██╗██╗     ██████╗ ██╗  ██╗██╗███╗   ██╗
    ██╔════╝╚██╗ ██╔╝██║     ██╔══██╗██║  ██║██║████╗  ██║
    ███████╗ ╚████╔╝ ██║     ██████╔╝███████║██║██╔██╗ ██║
    ╚════██║  ╚██╔╝  ██║     ██╔═══╝ ██╔══██║██║██║╚██╗██║
    ███████║   ██║   ███████╗██║     ██║  ██║██║██║ ╚████║
    ╚══════╝   ╚═╝   ╚══════╝╚═╝     ╚═╝  ╚═╝╚═╝╚═╝  ╚═══╝

    SylPhin UI Library  -  Dark Modern Glass  -  v1.0.0
    Standalone (no external links / assets). Built for Blox Fruits (BloxFruits_NoKey.lua).

    Performance rules followed by this library:
      * NO RenderStepped / Heartbeat loops for UI effects. Everything is event driven.
      * TweenService only on user interaction (Quint/Cubic, 0.15s - 0.25s). The previous tween on
        the same property is always cancelled before a new one starts.
      * NO BlurEffect, NO particles, NO multi-layer shadows.
      * Icons are drawn with a handful of thin Frames (Lucide-style), no image downloads.
      * Dropdown option lists are built lazily (only when opened).
      * UIScale handles PC / Mobile scaling (SetDevice("Mobile") / SetDevice("PC")).
      * Every connection is stored in Window.Connections and disconnected by Window:Destroy().

    API (every function supports both "." and ":" call styles):
      local Lib = loadstring(readfile("SylPhinUI.lua"))()
      local Window = Lib.CreateWindow({ Title = "SylPhin", SubTitle = "Blox Fruits", Version = "v1.0" })
      Window.Gui / Navigation / Flags / Connections / Dictionary / Index / Language / Lite
      Window:Notify({ Title, Content, Duration, Type = "Info"|"Success"|"Warning"|"Error" })
      Window:SetLanguage("English" | "Tiếng Việt")   Window:SetDevice("PC"|"Mobile"|"Auto"|"Strong"|"Weak")
      Window:Save(name)  Window:Load(name)  Window:Destroy()  Window:Toggle()  Window:SelectTab(name)
      local Tab = Window:AddTab({ Name, Desc, Icon })      Tab:AddSubTab(name)  Tab:AddSection({ Name, Desc, Icon })
      Section:AddToggle / AddButton / AddSlider / AddDropdown / AddInput / AddKeybind / AddColor / AddLabel / AddParagraph
      Control:Set(v)  Control:Get()  Control.Value  Dropdown:SetValues(list)  Label:SetText(text)  Label.Text = text
]]

local SylPhin = {
	Name = "SylPhin",
	Version = "1.0.0",
	Lite = false,
	Windows = {},
}

local cloneref = cloneref or function(object)
	return object
end

local Players = cloneref(game:GetService("Players"))
local TweenService = cloneref(game:GetService("TweenService"))
local UserInputService = cloneref(game:GetService("UserInputService"))
local HttpService = cloneref(game:GetService("HttpService"))
local LocalPlayer = Players.LocalPlayer

-- ============================================================================
-- THEME
-- ============================================================================
local Theme = {
	Window = Color3.fromRGB(18, 18, 22),
	WindowTransparency = 0.08,
	Stroke = Color3.fromRGB(48, 48, 58),
	Sidebar = Color3.fromRGB(22, 22, 27),
	Card = Color3.fromRGB(25, 25, 31),
	CardStroke = Color3.fromRGB(42, 42, 52),
	Divider = Color3.fromRGB(40, 40, 50),
	Element = Color3.fromRGB(31, 31, 38),
	ElementHover = Color3.fromRGB(39, 39, 48),
	Field = Color3.fromRGB(20, 20, 25),
	FieldStroke = Color3.fromRGB(47, 47, 58),
	Text = Color3.fromRGB(242, 242, 247),
	SubText = Color3.fromRGB(150, 150, 165),
	Muted = Color3.fromRGB(100, 100, 116),
	LabelText = Color3.fromRGB(208, 208, 218),
	Accent = Color3.fromRGB(139, 92, 246),
	Accent2 = Color3.fromRGB(99, 102, 241),
	AccentText = Color3.fromRGB(196, 181, 253),
	AccentSoft = Color3.fromRGB(45, 37, 72),
	ToggleOff = Color3.fromRGB(54, 54, 66),
	Knob = Color3.fromRGB(246, 246, 250),
	Danger = Color3.fromRGB(239, 68, 68),
	Success = Color3.fromRGB(34, 197, 94),
	Warning = Color3.fromRGB(245, 158, 11),
}
SylPhin.Theme = Theme

local Fonts = {}
do
	local family = "rbxasset://fonts/families/GothamSSm.json"
	pcall(function()
		local face = Font.fromEnum(Enum.Font.BuilderSans)
		if face and face.Family and face.Family ~= "" then
			family = face.Family
		end
	end)
	local function make(weight)
		local ok, result = pcall(Font.new, family, weight)
		if ok and result then
			return result
		end
		return Font.new("rbxasset://fonts/families/GothamSSm.json", weight)
	end
	Fonts.Regular = make(Enum.FontWeight.Regular)
	Fonts.Medium = make(Enum.FontWeight.Medium)
	Fonts.Semi = make(Enum.FontWeight.SemiBold)
	Fonts.Bold = make(Enum.FontWeight.Bold)
end

local AX = Enum.AutomaticSize.X
local AY = Enum.AutomaticSize.Y
local ALeft = Enum.TextXAlignment.Left
local ACenter = Enum.TextXAlignment.Center
local Horizontal = Enum.FillDirection.Horizontal
local MB1 = Enum.UserInputType.MouseButton1
local TouchInput = Enum.UserInputType.Touch
local MouseMove = Enum.UserInputType.MouseMovement
local Keyboard = Enum.UserInputType.Keyboard
local Quint = Enum.EasingStyle.Quint
local Cubic = Enum.EasingStyle.Cubic
local EIn = Enum.EasingDirection.In
local EOut = Enum.EasingDirection.Out
local Truncate = Enum.TextTruncate.AtEnd

local PC_SIZE = Vector2.new(800, 520)
local MOBILE_SIZE = Vector2.new(600, 360)
local PC_SIDEBAR = 172
local MOBILE_SIDEBAR = 138
local SINGLE_COLUMN_WIDTH = 520
local INTERFACE_FILE = "SylPhin/Interface.json"

-- ============================================================================
-- CORE HELPERS
-- ============================================================================
local function New(class, props, children)
	local inst = Instance.new(class)
	local parent
	if props then
		for key, value in pairs(props) do
			if key == "Parent" then
				parent = value
			else
				inst[key] = value
			end
		end
	end
	if children then
		for _, child in ipairs(children) do
			child.Parent = inst
		end
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

local function Corner(parent, radius)
	return New("UICorner", {
		CornerRadius = (typeof(radius) == "UDim") and radius or UDim.new(0, radius or 6),
		Parent = parent,
	})
end

local function Stroke(parent, color, thickness, transparency)
	return New("UIStroke", {
		Color = color or Theme.Stroke,
		Thickness = thickness or 1,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = parent,
	})
end

local function Padding(parent, top, right, bottom, left)
	return New("UIPadding", {
		PaddingTop = UDim.new(0, top or 0),
		PaddingRight = UDim.new(0, right or 0),
		PaddingBottom = UDim.new(0, bottom or 0),
		PaddingLeft = UDim.new(0, left or 0),
		Parent = parent,
	})
end

local function List(parent, padding, direction, hAlign, vAlign)
	return New("UIListLayout", {
		Padding = UDim.new(0, padding or 0),
		FillDirection = direction or Enum.FillDirection.Vertical,
		HorizontalAlignment = hAlign or Enum.HorizontalAlignment.Left,
		VerticalAlignment = vAlign or Enum.VerticalAlignment.Top,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = parent,
	})
end

local function Label(props)
	local base = {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		FontFace = Fonts.Medium,
		TextColor3 = Theme.Text,
		TextSize = 13,
		TextXAlignment = ALeft,
		TextYAlignment = Enum.TextYAlignment.Center,
		Text = "",
		RichText = false,
	}
	for key, value in pairs(props) do
		base[key] = value
	end
	return New("TextLabel", base)
end

local function Hitbox(parent, props)
	local base = {
		Name = "Hitbox",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
		Parent = parent,
	}
	if props then
		for key, value in pairs(props) do
			base[key] = value
		end
	end
	return New("TextButton", base)
end

-- Supports both obj.Fn(arg) and obj:Fn(arg)
local function Method(owner, fn)
	return function(first, ...)
		if rawequal(first, owner) then
			return fn(...)
		end
		return fn(first, ...)
	end
end

local function SafeCall(fn, ...)
	if type(fn) ~= "function" then
		return
	end
	local args = table.pack(...)
	task.spawn(function()
		local ok, err = pcall(fn, table.unpack(args, 1, args.n))
		if not ok then
			warn("[SylPhin] Callback error: " .. tostring(err))
		end
	end)
end

local function IsPress(input)
	return input.UserInputType == MB1 or input.UserInputType == TouchInput
end

-- Tween manager: cancels any running tween that animates the same property.
local Running = setmetatable({}, { __mode = "k" })
local function Tween(inst, props, duration, style, direction)
	if not inst then
		return nil
	end
	local bucket = Running[inst]
	if bucket then
		for prop in pairs(props) do
			local old = bucket[prop]
			if old then
				old:Cancel()
				for p, tw in pairs(bucket) do
					if tw == old then
						bucket[p] = nil
					end
				end
			end
		end
	end
	if SylPhin.Lite or (duration or 0.2) <= 0 then
		for prop, value in pairs(props) do
			inst[prop] = value
		end
		return nil
	end
	local tween = TweenService:Create(
		inst,
		TweenInfo.new(duration or 0.2, style or Quint, direction or EOut),
		props
	)
	if not bucket then
		bucket = {}
		Running[inst] = bucket
	end
	for prop in pairs(props) do
		bucket[prop] = tween
	end
	tween.Completed:Once(function()
		for p, tw in pairs(bucket) do
			if tw == tween then
				bucket[p] = nil
			end
		end
	end)
	tween:Play()
	return tween
end
SylPhin.Tween = Tween

local function Connect(S, signal, fn)
	local connection = signal:Connect(fn)
	table.insert(S.Connections, connection)
	return connection
end

local function Untrack(S, connection)
	if not connection then
		return
	end
	connection:Disconnect()
	local index = table.find(S.Connections, connection)
	if index then
		table.remove(S.Connections, index)
	end
end

-- A disconnectable group (stored once inside Window.Connections)
local function Group(S)
	local group = { Items = {} }
	function group.Add(signal, fn)
		local connection = signal:Connect(fn)
		group.Items[#group.Items + 1] = connection
		return connection
	end
	function group.Clear()
		for _, connection in ipairs(group.Items) do
			connection:Disconnect()
		end
		table.clear(group.Items)
	end
	group.Disconnect = group.Clear
	table.insert(S.Connections, group)
	return group
end

local function StartDrag(S, input, move, finish)
	S.Drag = {
		Input = (input.UserInputType == TouchInput) and input or nil,
		Move = move,
		End = finish,
	}
end

-- ============================================================================
-- FILE SYSTEM (executor functions, all optional)
-- ============================================================================
local FS = {}

function FS.Can()
	return type(writefile) == "function" and type(readfile) == "function"
end

function FS.Exists(path)
	if type(isfile) ~= "function" then
		return false
	end
	local ok, result = pcall(isfile, path)
	return ok and result == true
end

function FS.EnsureFolder(path)
	if type(makefolder) ~= "function" then
		return
	end
	local current = ""
	for part in string.gmatch(path, "[^/]+") do
		current = (current == "") and part or (current .. "/" .. part)
		local ok, exists = pcall(function()
			return type(isfolder) == "function" and isfolder(current)
		end)
		if not (ok and exists) then
			pcall(makefolder, current)
		end
	end
end

function FS.ReadJSON(path)
	if not FS.Exists(path) or type(readfile) ~= "function" then
		return nil
	end
	local ok, data = pcall(function()
		return HttpService:JSONDecode(readfile(path))
	end)
	if ok and type(data) == "table" then
		return data
	end
	return nil
end

function FS.WriteJSON(path, data)
	if not FS.Can() then
		return false
	end
	local folder = string.match(path, "^(.*)/[^/]+$")
	if folder then
		FS.EnsureFolder(folder)
	end
	local ok = pcall(function()
		writefile(path, HttpService:JSONEncode(data))
	end)
	return ok
end

local function GetGuiParent()
	if type(gethui) == "function" then
		local ok, holder = pcall(gethui)
		if ok and typeof(holder) == "Instance" then
			return holder
		end
	end
	local ok, core = pcall(function()
		return cloneref(game:GetService("CoreGui"))
	end)
	if ok and core then
		local canWrite = pcall(function()
			local probe = Instance.new("Folder")
			probe.Parent = core
			probe:Destroy()
		end)
		if canWrite then
			return core
		end
	end
	return LocalPlayer:WaitForChild("PlayerGui")
end

local function DetectDevice()
	local ok, mobile = pcall(function()
		return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	end)
	return (ok and mobile) and "Mobile" or "PC"
end

-- ============================================================================
-- TEXT / LANGUAGE HELPERS (UTF-8 aware upper/lower for Vietnamese)
-- ============================================================================
local UpperChars = "ÀÁẢÃẠĂẰẮẲẴẶÂẦẤẨẪẬĐÈÉẺẼẸÊỀẾỂỄỆÌÍỈĨỊÒÓỎÕỌÔỒỐỔỖỘƠỜỚỞỠỢÙÚỦŨỤƯỪỨỬỮỰỲÝỶỸỴ"
local LowerChars = "àáảãạăằắẳẵặâầấẩẫậđèéẻẽẹêềếểễệìíỉĩịòóỏõọôồốổỗộơờớởỡợùúủũụưừứửữựỳýỷỹỵ"
local ToLower, ToUpper = {}, {}
pcall(function()
	local ups, lows = {}, {}
	for _, code in utf8.codes(UpperChars) do
		ups[#ups + 1] = utf8.char(code)
	end
	for _, code in utf8.codes(LowerChars) do
		lows[#lows + 1] = utf8.char(code)
	end
	for i = 1, math.min(#ups, #lows) do
		ToLower[ups[i]] = lows[i]
		ToUpper[lows[i]] = ups[i]
	end
end)

local function Utf8Map(text, map, asciiFn)
	text = tostring(text)
	local out = {}
	local ok = pcall(function()
		for _, code in utf8.codes(text) do
			local char = utf8.char(code)
			if code < 128 then
				out[#out + 1] = asciiFn(char)
			else
				out[#out + 1] = map[char] or char
			end
		end
	end)
	if not ok then
		return asciiFn(text)
	end
	return table.concat(out)
end

local function Upper(text)
	return Utf8Map(text, ToUpper, string.upper)
end

local function Lower(text)
	return Utf8Map(text, ToLower, string.lower)
end

local KeepWords = { PVP = "PvP", NPC = "NPC", ESP = "ESP", AFK = "AFK", UI = "UI", FPS = "FPS", HP = "HP", XP = "XP" }
local function Pretty(text)
	text = tostring(text)
	local ok, result = pcall(function()
		return (string.gsub(text, "%S+", function(word)
			if KeepWords[word] then
				return KeepWords[word]
			end
			if string.find(word, "%d") then
				return word
			end
			local second = utf8.offset(word, 2)
			if not second then
				return word
			end
			return string.sub(word, 1, second - 1) .. Lower(string.sub(word, second))
		end))
	end)
	return ok and result or text
end

local LibDict = {
	["General"] = "Chung",
	["None"] = "Không có",
	["Search features..."] = "Tìm chức năng...",
	["Search..."] = "Tìm kiếm...",
	["No results"] = "Không có kết quả",
	["Close the menu?"] = "Đóng menu?",
	["All running features will stop and the menu will be removed."] = "Mọi chức năng đang chạy sẽ dừng và menu sẽ bị gỡ bỏ.",
	["Cancel"] = "Hủy",
	["Close"] = "Đóng",
	["selected"] = "đã chọn",
}

local function IsVietnamese(language)
	language = tostring(language or "")
	return language == "Tiếng Việt" or language == "Vietnamese" or language == "vi" or language == "VI"
end

local function Translate(S, key, mode)
	key = tostring(key or "")
	local vi = IsVietnamese(S.Win.Language)
	local dict = (type(S.Win.Dictionary) == "table") and S.Win.Dictionary or {}
	if mode == "upper" then
		if vi then
			local value = dict[Upper(key)] or dict[key] or LibDict[key]
			if value then
				return Upper(value)
			end
		end
		return Upper(key)
	elseif mode == "pretty" then
		if vi then
			local value = dict[key]
			if value then
				return value
			end
			value = dict[Upper(key)]
			if value then
				return Pretty(value)
			end
			value = LibDict[key]
			if value then
				return value
			end
		end
		return key
	end
	if vi then
		return dict[key] or LibDict[key] or key
	end
	return key
end

local function Bind(S, inst, key, mode, prop)
	local entry = { Inst = inst, Key = key, Mode = mode or "plain", Prop = prop or "Text" }
	table.insert(S.Translations, entry)
	inst[entry.Prop] = Translate(S, key, entry.Mode)
	return entry
end

local function Retranslate(S, entry)
	pcall(function()
		entry.Inst[entry.Prop] = Translate(S, entry.Key, entry.Mode)
	end)
end

-- ============================================================================
-- ICONS (thin-line, Lucide-style, drawn with Frames on a 24x24 grid)
--   l = line(x1,y1,x2,y2)  p = polyline(closed, x1,y1,...)  c = circle(cx,cy,r)
--   e = ellipse(cx,cy,rx,ry)  r = rect(x,y,w,h,radius)  d = filled dot(cx,cy,r)
-- ============================================================================
local IconData = {
	["settings"] = {
		{ "c", 12, 12, 3 },
		{ "c", 12, 12, 7.5 },
		{ "l", 12, 1.8, 12, 4.4 },
		{ "l", 12, 19.6, 12, 22.2 },
		{ "l", 1.8, 12, 4.4, 12 },
		{ "l", 19.6, 12, 22.2, 12 },
		{ "l", 4.8, 4.8, 6.6, 6.6 },
		{ "l", 17.4, 17.4, 19.2, 19.2 },
		{ "l", 4.8, 19.2, 6.6, 17.4 },
		{ "l", 17.4, 6.6, 19.2, 4.8 },
	},
	["swords"] = {
		{ "l", 4, 4, 15, 15 },
		{ "l", 20, 4, 9, 15 },
		{ "l", 12.5, 19, 19, 12.5 },
		{ "l", 5, 12.5, 11.5, 19 },
		{ "l", 16, 16, 20, 20 },
		{ "l", 8, 16, 4, 20 },
	},
	["sliders-horizontal"] = {
		{ "l", 3, 6, 21, 6 },
		{ "l", 3, 12, 21, 12 },
		{ "l", 3, 18, 21, 18 },
		{ "l", 15, 3.5, 15, 8.5 },
		{ "l", 8, 9.5, 8, 14.5 },
		{ "l", 16, 15.5, 16, 20.5 },
	},
	["zap"] = { { "p", true, 13, 2, 4, 14, 12, 14, 11, 22, 20, 10, 12, 10 } },
	["globe"] = { { "c", 12, 12, 10 }, { "e", 12, 12, 4, 10 }, { "l", 2, 12, 22, 12 } },
	["crown"] = { { "p", true, 3, 8, 7.5, 14, 12, 5, 16.5, 14, 21, 8, 19, 18, 5, 18 }, { "l", 5, 21, 19, 21 } },
	["eye"] = { { "e", 12, 12, 10, 6.5 }, { "c", 12, 12, 3 } },
	["tag"] = { { "p", true, 2.5, 2.5, 12, 2.5, 21.5, 12, 12, 21.5, 2.5, 12 }, { "d", 7.5, 7.5, 1.6 } },
	["user"] = { { "c", 12, 8, 4 }, { "r", 4.5, 15, 15, 7, 3.5 } },
	["arrow-left"] = { { "l", 19, 12, 5, 12 }, { "p", false, 12, 19, 5, 12, 12, 5 } },
	["crosshair"] = {
		{ "c", 12, 12, 9.5 },
		{ "l", 22, 12, 18, 12 },
		{ "l", 6, 12, 2, 12 },
		{ "l", 12, 6, 12, 2 },
		{ "l", 12, 22, 12, 18 },
	},
	["server"] = {
		{ "r", 2.5, 2.5, 19, 8, 2 },
		{ "r", 2.5, 13.5, 19, 8, 2 },
		{ "d", 6.5, 6.5, 1.1 },
		{ "d", 6.5, 17.5, 1.1 },
	},
	["message-circle"] = { { "c", 12, 11.5, 9 }, { "l", 3, 21, 5.5, 16.5 } },
	["home"] = { { "p", true, 3, 10, 12, 3, 21, 10, 21, 21, 3, 21 } },
	["minus"] = { { "l", 5, 12, 19, 12 } },
	["square"] = { { "r", 4.5, 4.5, 15, 15, 2.5 } },
	["restore"] = { { "r", 8, 8, 12, 12, 2 }, { "p", false, 4, 15, 4, 4, 15, 4 } },
	["x"] = { { "l", 6, 6, 18, 18 }, { "l", 18, 6, 6, 18 } },
	["chevron-down"] = { { "p", false, 6, 9, 12, 15, 18, 9 } },
	["chevron-right"] = { { "p", false, 9, 6, 15, 12, 9, 18 } },
	["check"] = { { "p", false, 20, 6, 9, 17, 4, 12 } },
	["info"] = { { "c", 12, 12, 10 }, { "l", 12, 16.5, 12, 11 }, { "d", 12, 7.8, 1.2 } },
	["alert-triangle"] = { { "p", true, 12, 3, 22, 20, 2, 20 }, { "l", 12, 9, 12, 13.5 }, { "d", 12, 16.8, 1.1 } },
	["search"] = { { "c", 11, 11, 7 }, { "l", 16, 16, 21, 21 } },
	["keyboard"] = {
		{ "r", 2, 6, 20, 12, 2 },
		{ "l", 7, 14.5, 17, 14.5 },
		{ "d", 6, 10, 0.9 },
		{ "d", 10, 10, 0.9 },
		{ "d", 14, 10, 0.9 },
		{ "d", 18, 10, 0.9 },
	},
	["palette"] = { { "c", 12, 12, 10 }, { "d", 8, 9, 1.4 }, { "d", 12, 7, 1.4 }, { "d", 16, 9, 1.4 }, { "d", 15.5, 14.5, 1.8 } },
	["layers"] = { { "p", true, 12, 3, 22, 8, 12, 13, 2, 8 }, { "p", false, 2, 13, 12, 18, 22, 13 } },
	["dot"] = { { "c", 12, 12, 4 } },
}
local IconAlias = {
	gear = "settings",
	cog = "settings",
	sword = "swords",
	close = "x",
	["message-square"] = "message-circle",
	star = "crown",
	["arrow-right"] = "chevron-right",
	sliders = "sliders-horizontal",
	users = "user",
	["user-round"] = "user",
	target = "crosshair",
	map = "globe",
	["map-pin"] = "globe",
	shield = "crown",
	box = "tag",
}

local IconParts = setmetatable({}, { __mode = "k" })

local function DrawIcon(name, size, color, parent, thickness)
	local holder = New("Frame", {
		Name = "Icon",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(size, size),
	})
	local parts = {}
	IconParts[holder] = parts
	name = tostring(name or "")

	if string.find(name, "rbxasset") or string.match(name, "^%d+$") then
		local image = New("ImageLabel", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Image = string.match(name, "^%d+$") and ("rbxassetid://" .. name) or name,
			ImageColor3 = color,
			Parent = holder,
		})
		parts[#parts + 1] = { image, "ImageColor3" }
		if parent then
			holder.Parent = parent
		end
		return holder
	end

	local data = IconData[name] or IconData[IconAlias[name] or ""] or IconData.dot
	local scale = size / 24
	local t = thickness or ((size <= 18) and 1.5 or 2)

	local function px(value)
		return value * scale
	end

	local function line(x1, y1, x2, y2)
		local dx, dy = px(x2 - x1), px(y2 - y1)
		local length = math.sqrt(dx * dx + dy * dy)
		local frame = New("Frame", {
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(px((x1 + x2) / 2), px((y1 + y2) / 2)),
			Size = UDim2.fromOffset(length + t, t),
			Rotation = math.deg(math.atan2(dy, dx)),
			Parent = holder,
		})
		Corner(frame, UDim.new(1, 0))
		parts[#parts + 1] = { frame, "BackgroundColor3" }
	end

	local function outline(cx, cy, w, h, radius)
		local frame = New("Frame", {
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(px(cx), px(cy)),
			Size = UDim2.fromOffset(math.max(px(w) - t, 1), math.max(px(h) - t, 1)),
			Parent = holder,
		})
		Corner(frame, radius)
		local stroke = New("UIStroke", {
			Color = color,
			Thickness = t,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Parent = frame,
		})
		parts[#parts + 1] = { stroke, "Color" }
	end

	for _, item in ipairs(data) do
		local kind = item[1]
		if kind == "l" then
			line(item[2], item[3], item[4], item[5])
		elseif kind == "p" then
			local closed = item[2]
			local count = (#item - 2) / 2
			for i = 1, count - 1 do
				local a = 3 + (i - 1) * 2
				line(item[a], item[a + 1], item[a + 2], item[a + 3])
			end
			if closed then
				line(item[#item - 1], item[#item], item[3], item[4])
			end
		elseif kind == "c" then
			outline(item[2], item[3], item[4] * 2, item[4] * 2, UDim.new(1, 0))
		elseif kind == "e" then
			outline(item[2], item[3], item[4] * 2, item[5] * 2, UDim.new(1, 0))
		elseif kind == "r" then
			outline(item[2] + item[4] / 2, item[3] + item[5] / 2, item[4], item[5], UDim.new(0, px(item[6] or 2)))
		elseif kind == "d" then
			local diameter = px(item[4] * 2)
			local frame = New("Frame", {
				BackgroundColor3 = color,
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset(px(item[2]), px(item[3])),
				Size = UDim2.fromOffset(diameter, diameter),
				Parent = holder,
			})
			Corner(frame, UDim.new(1, 0))
			parts[#parts + 1] = { frame, "BackgroundColor3" }
		end
	end

	if parent then
		holder.Parent = parent
	end
	return holder
end
SylPhin.DrawIcon = DrawIcon

local function ColorIcon(holder, color, animate)
	local parts = holder and IconParts[holder]
	if not parts then
		return
	end
	for _, part in ipairs(parts) do
		if animate then
			Tween(part[1], { [part[2]] = color }, 0.18)
		else
			part[1][part[2]] = color
		end
	end
end

-- ============================================================================
-- VALUE HELPERS
-- ============================================================================
local function Normalize(cfg)
	local out = {}
	if type(cfg) == "table" then
		for key, value in pairs(cfg) do
			out[key] = value
		end
	elseif cfg ~= nil then
		out.Name = tostring(cfg)
	end
	out.Name = out.Name or out.Title or out.Text or ""
	out.Desc = out.Desc or out.Description
	out.Callback = out.Callback or out.Func or out.Function
	if out.Desc ~= nil and tostring(out.Desc) == "" then
		out.Desc = nil
	end
	return out
end

local function NormalizeList(values)
	local list = {}
	if type(values) ~= "table" then
		return list
	end
	if #values > 0 then
		for _, value in ipairs(values) do
			list[#list + 1] = value
		end
	else
		for key, value in pairs(values) do
			if value == true then
				list[#list + 1] = key
			elseif type(key) == "number" then
				list[#list + 1] = value
			end
		end
		table.sort(list, function(a, b)
			return tostring(a) < tostring(b)
		end)
	end
	return list
end

-- Accepts an array { "A", "B" } or a map { A = true } (or a single value) and returns an ordered list.
local function ToSelection(values, input)
	local set = {}
	local extra = {}
	if type(input) == "table" then
		for key, value in pairs(input) do
			if value == true then
				set[key] = true
			elseif value ~= false and value ~= nil and type(key) == "number" then
				set[value] = true
			end
		end
	elseif input ~= nil then
		set[input] = true
	end
	local out = {}
	local used = {}
	for _, option in ipairs(values) do
		if set[option] and not used[option] then
			out[#out + 1] = option
			used[option] = true
		end
	end
	for key in pairs(set) do
		if not used[key] then
			extra[#extra + 1] = key
		end
	end
	table.sort(extra, function(a, b)
		return tostring(a) < tostring(b)
	end)
	for _, key in ipairs(extra) do
		out[#out + 1] = key
	end
	return out
end

local function ParseColor(value)
	if typeof(value) == "Color3" then
		return value
	end
	if type(value) == "string" then
		local hex = string.gsub(value, "#", "")
		if #hex == 6 and string.match(hex, "^%x+$") then
			local ok, color = pcall(Color3.fromHex, hex)
			if ok then
				return color
			end
		end
	elseif type(value) == "table" then
		local r = tonumber(value.R or value[1])
		local g = tonumber(value.G or value[2])
		local b = tonumber(value.B or value[3])
		if r and g and b then
			if r <= 1 and g <= 1 and b <= 1 then
				return Color3.new(r, g, b)
			end
			return Color3.fromRGB(r, g, b)
		end
	end
	return nil
end

local function KeyName(key)
	if typeof(key) == "EnumItem" then
		return key.Name
	end
	if type(key) == "string" and key ~= "" then
		return key
	end
	return "None"
end

local function EncodeValue(value)
	if typeof(value) == "Color3" then
		return "#" .. value:ToHex()
	end
	if typeof(value) == "EnumItem" then
		return value.Name
	end
	if type(value) == "table" then
		local out = {}
		for i, item in ipairs(value) do
			out[i] = EncodeValue(item)
		end
		return out
	end
	return value
end

-- ============================================================================
-- FORWARD DECLARATIONS
-- ============================================================================
local SelectTab, SelectPage, Rebalance, QueueRebalance, MarkUsed, UpdateLayout
local ApplyScale, ClampMain, SetVisible

-- ============================================================================
-- LAYOUT: pages, columns, tabs
-- ============================================================================
function Rebalance(S, page)
	page.Dirty = false
	local single = S.SingleColumn
	page.Left.Size = single and UDim2.new(1, 0, 0, 0) or UDim2.new(0.5, -5, 0, 0)
	page.Right.Visible = not single
	local leftHeight, rightHeight = 0, 0
	for _, sec in ipairs(page.Sections) do
		if sec.Count > 0 then
			if single or leftHeight <= rightHeight then
				if sec.Frame.Parent ~= page.Left then
					sec.Frame.Parent = page.Left
				end
				leftHeight += sec.Weight + 10
			else
				if sec.Frame.Parent ~= page.Right then
					sec.Frame.Parent = page.Right
				end
				rightHeight += sec.Weight + 10
			end
		end
	end
end

function QueueRebalance(S, page)
	page.Dirty = true
	if S.CurrentPage ~= page or page.Queued then
		return
	end
	page.Queued = true
	task.delay(0.08, function()
		page.Queued = false
		if S.Destroyed then
			return
		end
		if page.Dirty and S.CurrentPage == page then
			Rebalance(S, page)
		end
	end)
end

local function CheckColumns(S)
	local scale = S.Scale.Scale
	if scale <= 0 then
		return
	end
	local width = S.PagesHolder.AbsoluteSize.X / scale
	if width <= 0 then
		return
	end
	local single = width < SINGLE_COLUMN_WIDTH
	if single ~= S.SingleColumn then
		S.SingleColumn = single
		for _, tab in ipairs(S.Tabs) do
			for _, page in ipairs(tab.Pages) do
				page.Dirty = true
			end
		end
		if S.CurrentPage then
			Rebalance(S, S.CurrentPage)
		end
	end
end

local function PaintTab(tab, selected)
	Tween(tab.Button, { BackgroundTransparency = selected and 0 or 1, BackgroundColor3 = Theme.AccentSoft }, 0.2)
	Tween(tab.Stroke, { Transparency = selected and 0.55 or 1 }, 0.2)
	Tween(tab.TextLabel, { TextColor3 = selected and Theme.Text or Theme.SubText }, 0.2)
	Tween(tab.Dot, { BackgroundTransparency = selected and 0 or 1 }, 0.2)
	ColorIcon(tab.IconHolder, selected and Theme.AccentText or Theme.SubText, true)
	tab.TextLabel.FontFace = selected and Fonts.Semi or Fonts.Medium
end

local function PaintPill(page, selected)
	if not page.Pill then
		return
	end
	Tween(page.Pill, { BackgroundColor3 = selected and Theme.AccentSoft or Theme.Card }, 0.18)
	Tween(page.PillStroke, { Color = selected and Theme.Accent or Theme.CardStroke, Transparency = selected and 0.25 or 0 }, 0.18)
	Tween(page.PillLabel, { TextColor3 = selected and Theme.Text or Theme.SubText }, 0.18)
end

function UpdateLayout(S)
	local tab = S.CurrentTab
	local show = false
	if tab then
		local used = 0
		for _, page in ipairs(tab.Pages) do
			if page.Used then
				used += 1
			end
		end
		show = used >= 2
		tab.SubBar.Visible = show
	end
	S.SubHolder.Visible = show
	local top = show and 96 or 54
	S.PagesHolder.Position = UDim2.fromOffset(0, top)
	S.PagesHolder.Size = UDim2.new(1, 0, 1, -top)
end

function SelectPage(S, tab, page)
	local previous = tab.CurrentPage
	if previous and previous ~= page then
		previous.Scroll.Visible = false
		PaintPill(previous, false)
	end
	tab.CurrentPage = page
	PaintPill(page, true)
	if S.CurrentTab ~= tab then
		return
	end
	S.CurrentPage = page
	if page.Dirty then
		Rebalance(S, page)
	end
	page.Scroll.Visible = true
	page.Scroll.Position = UDim2.fromOffset(0, 10)
	Tween(page.Scroll, { Position = UDim2.fromOffset(0, 0) }, 0.2)
end

function SelectTab(S, tab)
	if S.CurrentTab == tab then
		return
	end
	local previous = S.CurrentTab
	if previous then
		PaintTab(previous, false)
		previous.SubBar.Visible = false
		if previous.CurrentPage then
			previous.CurrentPage.Scroll.Visible = false
		end
	end
	S.CurrentTab = tab
	S.CurrentPage = nil
	PaintTab(tab, true)

	S.HeaderTitleEntry.Key = tab.Name
	S.HeaderDescEntry.Key = tab.Desc
	Retranslate(S, S.HeaderTitleEntry)
	Retranslate(S, S.HeaderDescEntry)
	if S.HeaderIcon then
		S.HeaderIcon:Destroy()
	end
	S.HeaderIcon = DrawIcon(tab.Icon, 18, Theme.AccentText, S.HeaderIconBox)
	S.HeaderIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	S.HeaderIcon.Position = UDim2.fromScale(0.5, 0.5)

	UpdateLayout(S)
	local page = tab.CurrentPage
	if not page then
		for _, candidate in ipairs(tab.Pages) do
			if candidate.Used then
				page = candidate
				break
			end
		end
	end
	if page then
		tab.CurrentPage = nil
		SelectPage(S, tab, page)
	end
end

function MarkUsed(S, page)
	if page.Used then
		return
	end
	page.Used = true
	if page.Pill then
		page.Pill.Visible = true
	end
	local tab = page.Tab
	if not tab.Used then
		tab.Used = true
		tab.Button.Visible = true
	end
	if not S.CurrentTab then
		SelectTab(S, tab)
	elseif S.CurrentTab == tab then
		if not S.CurrentPage then
			SelectPage(S, tab, page)
		end
		UpdateLayout(S)
	end
end

local function CreatePage(S, tab, name, isMain)
	local page = { Name = name, Tab = tab, Sections = {}, Used = false, Dirty = true, IsMain = isMain }
	local scroll = New("ScrollingFrame", {
		Name = "Page_" .. name,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = AY,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = Theme.Accent,
		ScrollBarImageTransparency = 0.3,
		Visible = false,
		Parent = S.PagesHolder,
	})
	Padding(scroll, 0, 8, 12, 0)
	local columns = New("Frame", {
		Name = "Columns",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = AY,
		Parent = scroll,
	})
	List(columns, 10, Horizontal)
	page.Left = New("Frame", {
		Name = "Left",
		BackgroundTransparency = 1,
		Size = UDim2.new(0.5, -5, 0, 0),
		AutomaticSize = AY,
		LayoutOrder = 1,
		Parent = columns,
	})
	List(page.Left, 10)
	page.Right = New("Frame", {
		Name = "Right",
		BackgroundTransparency = 1,
		Size = UDim2.new(0.5, -5, 0, 0),
		AutomaticSize = AY,
		LayoutOrder = 2,
		Parent = columns,
	})
	List(page.Right, 10)
	page.Scroll = scroll

	local pill = New("TextButton", {
		Name = "Sub_" .. name,
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Theme.Card,
		Size = UDim2.fromOffset(0, 30),
		AutomaticSize = AX,
		Visible = false,
		LayoutOrder = isMain and 0 or (#tab.Pages + 1),
		Parent = tab.SubBar,
	})
	Corner(pill, 8)
	page.PillStroke = Stroke(pill, Theme.CardStroke, 1)
	Padding(pill, 0, 16, 0, 16)
	New("UISizeConstraint", { MinSize = Vector2.new(90, 30), Parent = pill })
	List(pill, 0, Horizontal, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center)
	page.PillLabel = Label({
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = AX,
		FontFace = Fonts.Semi,
		TextSize = 12,
		TextColor3 = Theme.SubText,
		Parent = pill,
	})
	Bind(S, page.PillLabel, name, "upper")
	page.Pill = pill
	Connect(S, pill.MouseButton1Click, function()
		SelectPage(S, tab, page)
	end)
	Connect(S, pill.MouseEnter, function()
		if tab.CurrentPage ~= page then
			Tween(page.PillLabel, { TextColor3 = Theme.Text }, 0.15)
		end
	end)
	Connect(S, pill.MouseLeave, function()
		if tab.CurrentPage ~= page then
			Tween(page.PillLabel, { TextColor3 = Theme.SubText }, 0.15)
		end
	end)

	if isMain then
		table.insert(tab.Pages, 1, page)
	else
		table.insert(tab.Pages, page)
	end
	return page
end

local function GetMainPage(S, tab)
	if not tab.MainPage then
		tab.MainPage = CreatePage(S, tab, "General", true)
	end
	return tab.MainPage
end

-- ============================================================================
-- ROWS (shared layout for every control)
--   Row (Frame, AutomaticSize Y)
--     Title  (TextLabel)  <- first TextLabel child (the NoKey bridge renames this)
--     right side control  (absolute)
--     Stack  (Frame + UIListLayout): description, dropdown list, slider track, color picker
-- ============================================================================
local function Register(S, sec, ctrl, row, weight, indexIt)
	S.Order += 1
	row.LayoutOrder = S.Order
	row.Parent = sec.Container
	sec.Count += 1
	sec.Weight += weight
	if not sec.Frame.Visible then
		sec.Frame.Visible = true
	end
	if indexIt ~= false then
		if ctrl.Flag ~= nil and ctrl.Flag ~= "" then
			S.Win.Flags[ctrl.Flag] = ctrl
		end
		table.insert(S.Win.Index, {
			Name = ctrl.Name,
			Kind = ctrl.Type,
			Flag = ctrl.Flag,
			Holder = sec,
			Control = ctrl,
			Row = row,
			Tab = sec.Tab,
			Page = sec.Page,
		})
	end
	MarkUsed(S, sec.Page)
	QueueRebalance(S, sec.Page)
end

local function BaseRow(S, kind, cfg, opts)
	opts = opts or {}
	local hasDesc = cfg.Desc ~= nil
	local headHeight = opts.HeadHeight or (hasDesc and 30 or 36)
	local row = New("Frame", {
		Name = kind,
		BackgroundColor3 = Theme.Element,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, headHeight),
		AutomaticSize = AY,
		ClipsDescendants = opts.Clip == true,
	})
	Corner(row, 6)
	local titleY = hasDesc and 5 or 0
	local titleHeight = hasDesc and 22 or headHeight
	local title = Label({
		Name = "Title",
		Text = tostring(cfg.Name or ""),
		Position = UDim2.fromOffset(12, titleY),
		Size = UDim2.new(opts.TitleScale or 1, -((opts.RightWidth or 0) + 24), 0, titleHeight),
		TextSize = 13,
		FontFace = Fonts.Medium,
		TextTruncate = Truncate,
		Parent = row,
	})
	local stack = New("Frame", {
		Name = "Stack",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, hasDesc and 26 or headHeight),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = AY,
		Parent = row,
	})
	List(stack, 6)
	local stackPadding = Padding(stack, 0, 12, (hasDesc or opts.HasPanel) and 10 or 0, 12)
	local desc
	if hasDesc then
		desc = Label({
			Name = "Desc",
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = AY,
			TextWrapped = true,
			TextSize = 11,
			FontFace = Fonts.Regular,
			TextColor3 = Theme.SubText,
			TextYAlignment = Enum.TextYAlignment.Top,
			LayoutOrder = 1,
			Parent = stack,
		})
		Bind(S, desc, tostring(cfg.Desc), "plain")
	end
	return {
		Row = row,
		Title = title,
		Stack = stack,
		StackPadding = stackPadding,
		Desc = desc,
		HasDesc = hasDesc,
		HeadHeight = headHeight,
		CenterY = titleY + titleHeight / 2,
	}
end

local function Hover(S, target, bg, normal, hover)
	normal = normal or Theme.Element
	hover = hover or Theme.ElementHover
	Connect(S, target.MouseEnter, function()
		if not SylPhin.Lite then
			Tween(bg, { BackgroundColor3 = hover }, 0.15)
		end
	end)
	Connect(S, target.MouseLeave, function()
		Tween(bg, { BackgroundColor3 = normal }, 0.15)
	end)
end

local function CommonMethods(S, ctrl, base)
	ctrl.TitleLabel = base.Title
	ctrl.Row = base.Row
	ctrl.Instance = base.Row
	ctrl.SetTitle = Method(ctrl, function(text)
		ctrl.Name = tostring(text == nil and "" or text)
		base.Title.Text = ctrl.Name
	end)
	ctrl.Rename = ctrl.SetTitle
	if ctrl.SetText == nil then
		ctrl.SetText = ctrl.SetTitle
	end
	ctrl.SetDesc = Method(ctrl, function(text)
		if base.Desc then
			base.Desc.Text = tostring(text == nil and "" or text)
		end
	end)
	ctrl.SetVisible = Method(ctrl, function(visible)
		base.Row.Visible = visible ~= false
	end)
	ctrl.Destroy = Method(ctrl, function()
		if ctrl.Flag ~= nil and S.Win.Flags[ctrl.Flag] == ctrl then
			S.Win.Flags[ctrl.Flag] = nil
		end
		S.Keybinds[ctrl] = nil
		base.Row:Destroy()
	end)
	if ctrl.Get == nil then
		ctrl.Get = Method(ctrl, function()
			return ctrl.Value
		end)
	end
	if ctrl.SetValue == nil and ctrl.Set ~= nil then
		ctrl.SetValue = ctrl.Set
	end
	ctrl.OnChanged = Method(ctrl, function(fn)
		ctrl.Changed = fn
	end)
end

local function Fire(ctrl, callback, value)
	SafeCall(callback, value)
	if type(ctrl.Changed) == "function" then
		SafeCall(ctrl.Changed, value)
	end
end

-- ============================================================================
-- CONTROLS
-- ============================================================================
local function AddToggle(S, sec, cfg)
	local ctrl = { Type = "Toggle", Kind = "Toggle", Name = cfg.Name, Flag = cfg.Flag, Section = sec, Window = S.Win }
	local value = cfg.Default == true or cfg.Value == true
	ctrl.Value = value
	ctrl.Default = value

	local base = BaseRow(S, "Toggle", cfg, { RightWidth = 48 })
	local switch = New("Frame", {
		Name = "Switch",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0, base.CenterY),
		Size = UDim2.fromOffset(38, 20),
		BackgroundColor3 = Theme.ToggleOff,
		Parent = base.Row,
	})
	Corner(switch, UDim.new(1, 0))
	local switchStroke = Stroke(switch, Theme.Stroke, 1, 0.2)
	local knob = New("Frame", {
		Name = "Knob",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 3, 0.5, 0),
		Size = UDim2.fromOffset(14, 14),
		BackgroundColor3 = Theme.Knob,
		Parent = switch,
	})
	Corner(knob, UDim.new(1, 0))
	local hit = Hitbox(base.Row)

	local function render(animate)
		local on = ctrl.Value
		local duration = animate and 0.18 or 0
		Tween(switch, { BackgroundColor3 = on and Theme.Accent or Theme.ToggleOff }, duration)
		Tween(switchStroke, { Transparency = on and 1 or 0.2 }, duration)
		Tween(knob, { Position = on and UDim2.new(1, -17, 0.5, 0) or UDim2.new(0, 3, 0.5, 0) }, duration)
	end

	local function set(newValue)
		ctrl.Value = newValue == true
		render(true)
		Fire(ctrl, cfg.Callback, ctrl.Value)
	end

	ctrl.Set = Method(ctrl, function(newValue)
		set(newValue)
	end)
	ctrl.Toggle = Method(ctrl, function()
		set(not ctrl.Value)
	end)
	Connect(S, hit.MouseButton1Click, function()
		set(not ctrl.Value)
	end)
	Hover(S, hit, base.Row)
	render(false)
	CommonMethods(S, ctrl, base)
	Register(S, sec, ctrl, base.Row, base.HasDesc and 52 or 40)
	Fire(ctrl, cfg.Callback, ctrl.Value)
	return ctrl
end

local function AddButton(S, sec, cfg)
	local ctrl = { Type = "Button", Kind = "Button", Name = cfg.Name, Section = sec, Window = S.Win }
	local base = BaseRow(S, "Button", cfg, { RightWidth = 20 })
	local arrow = DrawIcon("chevron-right", 14, Theme.SubText, base.Row)
	arrow.AnchorPoint = Vector2.new(1, 0.5)
	arrow.Position = UDim2.new(1, -12, 0, base.CenterY)
	local hit = Hitbox(base.Row)
	local hovering = false

	Connect(S, hit.MouseEnter, function()
		hovering = true
		if not SylPhin.Lite then
			Tween(base.Row, { BackgroundColor3 = Theme.ElementHover }, 0.15)
			ColorIcon(arrow, Theme.AccentText, true)
		end
	end)
	Connect(S, hit.MouseLeave, function()
		hovering = false
		Tween(base.Row, { BackgroundColor3 = Theme.Element }, 0.15)
		ColorIcon(arrow, Theme.SubText, true)
	end)
	Connect(S, hit.MouseButton1Click, function()
		Tween(base.Row, { BackgroundColor3 = Theme.AccentSoft }, 0.1)
		task.delay(0.14, function()
			if base.Row.Parent then
				Tween(base.Row, { BackgroundColor3 = hovering and Theme.ElementHover or Theme.Element }, 0.22)
			end
		end)
		SafeCall(cfg.Callback)
	end)

	ctrl.Fire = Method(ctrl, function()
		SafeCall(cfg.Callback)
	end)
	ctrl.Set = Method(ctrl, function(text)
		ctrl.Name = tostring(text == nil and "" or text)
		base.Title.Text = ctrl.Name
	end)
	ctrl.SetText = ctrl.Set
	CommonMethods(S, ctrl, base)
	Register(S, sec, ctrl, base.Row, base.HasDesc and 52 or 40)
	return ctrl
end

local function AddSlider(S, sec, cfg)
	local ctrl = { Type = "Slider", Kind = "Slider", Name = cfg.Name, Flag = cfg.Flag, Section = sec, Window = S.Win }
	local minimum = tonumber(cfg.Min) or 0
	local maximum = tonumber(cfg.Max) or 100
	if maximum < minimum then
		minimum, maximum = maximum, minimum
	end
	local step = tonumber(cfg.Step or cfg.Increment)
	local decimals = tonumber(cfg.Decimals or cfg.Rounding)
	if not decimals then
		if step and step < 1 then
			local text = tostring(step)
			local dot = string.find(text, "%.")
			decimals = dot and (#text - dot) or 1
		else
			decimals = 0
		end
	end
	decimals = math.clamp(math.floor(decimals), 0, 6)
	if not step or step <= 0 then
		step = (decimals > 0) and (10 ^ -decimals) or 1
	end
	local suffix = cfg.Suffix and (" " .. tostring(cfg.Suffix)) or ""

	local function quantize(v)
		v = tonumber(v) or minimum
		v = math.clamp(v, minimum, maximum)
		v = minimum + math.floor((v - minimum) / step + 0.5) * step
		v = math.clamp(v, minimum, maximum)
		return tonumber(string.format("%." .. decimals .. "f", v)) or v
	end

	local function format(v)
		return string.format("%." .. decimals .. "f", v) .. suffix
	end

	local default = cfg.Default
	if default == nil then
		default = cfg.Value
	end
	ctrl.Value = quantize(default or minimum)
	ctrl.Default = ctrl.Value
	ctrl.Min, ctrl.Max, ctrl.Step = minimum, maximum, step

	local base = BaseRow(S, "Slider", cfg, { RightWidth = 66, HasPanel = true, HeadHeight = (cfg.Desc ~= nil) and 30 or 32 })
	local valueFrame = New("Frame", {
		Name = "Value",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0, base.CenterY),
		Size = UDim2.fromOffset(58, 22),
		BackgroundColor3 = Theme.Field,
		Parent = base.Row,
	})
	Corner(valueFrame, 5)
	local valueStroke = Stroke(valueFrame, Theme.FieldStroke, 1)
	local valueBox = New("TextBox", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		FontFace = Fonts.Semi,
		TextSize = 12,
		TextColor3 = Theme.AccentText,
		Text = format(ctrl.Value),
		ClearTextOnFocus = false,
		TextXAlignment = ACenter,
		Parent = valueFrame,
	})

	local track = New("Frame", {
		Name = "Track",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 16),
		LayoutOrder = 2,
		Parent = base.Stack,
	})
	local bar = New("Frame", {
		Name = "Bar",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.new(1, 0, 0, 6),
		BackgroundColor3 = Theme.ToggleOff,
		Parent = track,
	})
	Corner(bar, UDim.new(1, 0))
	local fill = New("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Parent = bar,
	})
	Corner(fill, UDim.new(1, 0))
	New("UIGradient", { Color = ColorSequence.new(Theme.Accent2, Theme.Accent), Parent = fill })
	local knob = New("Frame", {
		Name = "Knob",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(14, 14),
		BackgroundColor3 = Theme.Knob,
		ZIndex = 2,
		Parent = bar,
	})
	Corner(knob, UDim.new(1, 0))
	Stroke(knob, Theme.Accent, 2)

	local function render(animate)
		local fraction = (maximum > minimum) and ((ctrl.Value - minimum) / (maximum - minimum)) or 0
		local duration = animate and 0.15 or 0
		Tween(fill, { Size = UDim2.fromScale(fraction, 1) }, duration)
		Tween(knob, { Position = UDim2.fromScale(fraction, 0.5) }, duration)
		if not valueBox:IsFocused() then
			valueBox.Text = format(ctrl.Value)
		end
	end

	local function set(v, animate, force)
		local q = quantize(v)
		if q == ctrl.Value and not force then
			render(animate)
			return
		end
		ctrl.Value = q
		render(animate)
		Fire(ctrl, cfg.Callback, ctrl.Value)
	end

	local function fromPosition(position)
		local fraction = math.clamp((position.X - bar.AbsolutePosition.X) / math.max(bar.AbsoluteSize.X, 1), 0, 1)
		set(minimum + fraction * (maximum - minimum), false)
	end

	Connect(S, track.InputBegan, function(input)
		if not IsPress(input) then
			return
		end
		fromPosition(input.Position)
		Tween(knob, { Size = UDim2.fromOffset(16, 16) }, 0.15)
		StartDrag(S, input, fromPosition, function()
			Tween(knob, { Size = UDim2.fromOffset(14, 14) }, 0.15)
		end)
	end)
	Connect(S, valueBox.Focused, function()
		Tween(valueStroke, { Color = Theme.Accent }, 0.15)
	end)
	Connect(S, valueBox.FocusLost, function()
		Tween(valueStroke, { Color = Theme.FieldStroke }, 0.15)
		local number = tonumber((string.gsub(valueBox.Text, "[^%d%.%-]", "")))
		if number then
			set(number, true)
		end
		valueBox.Text = format(ctrl.Value)
	end)

	ctrl.Set = Method(ctrl, function(v)
		set(v, true, true)
	end)
	ctrl.SetMin = Method(ctrl, function(v)
		minimum = tonumber(v) or minimum
		ctrl.Min = minimum
		render(false)
	end)
	ctrl.SetMax = Method(ctrl, function(v)
		maximum = tonumber(v) or maximum
		ctrl.Max = maximum
		render(false)
	end)
	render(false)
	CommonMethods(S, ctrl, base)
	Register(S, sec, ctrl, base.Row, base.HasDesc and 72 or 58)
	Fire(ctrl, cfg.Callback, ctrl.Value)
	return ctrl
end

local function AddDropdown(S, sec, cfg)
	local multi = cfg.Multi == true or cfg.Multiple == true
	local ctrl = { Type = "Dropdown", Kind = "Dropdown", Name = cfg.Name, Flag = cfg.Flag, Section = sec, Window = S.Win, Multi = multi }
	ctrl.Values = NormalizeList(cfg.Values or cfg.Options or cfg.List or cfg.Items)
	ctrl.Options = ctrl.Values

	local default = cfg.Default
	if default == nil then
		default = cfg.Value
	end
	if multi then
		ctrl.Value = ToSelection(ctrl.Values, default)
		ctrl.Default = table.clone(ctrl.Value)
	else
		if type(default) == "table" then
			default = ToSelection(ctrl.Values, default)[1]
		end
		if type(default) == "number" and not table.find(ctrl.Values, default) and ctrl.Values[default] ~= nil then
			default = ctrl.Values[default]
		end
		ctrl.Value = default
		ctrl.Default = default
	end

	local base = BaseRow(S, "Dropdown", cfg, { RightWidth = 0, HasPanel = true, HeadHeight = (cfg.Desc ~= nil) and 30 or 32 })

	local selector = New("TextButton", {
		Name = "Selector",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Theme.Field,
		Size = UDim2.new(1, 0, 0, 30),
		LayoutOrder = 2,
		Parent = base.Stack,
	})
	Corner(selector, 6)
	local selectorStroke = Stroke(selector, Theme.FieldStroke, 1)
	local valueLabel = Label({
		Name = "Value",
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -38, 1, 0),
		TextSize = 12,
		FontFace = Fonts.Regular,
		TextTruncate = Truncate,
		Parent = selector,
	})
	local chevronHolder = New("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -9, 0.5, 0),
		Size = UDim2.fromOffset(14, 14),
		BackgroundTransparency = 1,
		Parent = selector,
	})
	DrawIcon("chevron-down", 14, Theme.SubText, chevronHolder)

	local panel = New("Frame", {
		Name = "List",
		BackgroundColor3 = Theme.Field,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = AY,
		Visible = false,
		LayoutOrder = 3,
		Parent = base.Stack,
	})
	Corner(panel, 6)
	Stroke(panel, Theme.FieldStroke, 1)
	Padding(panel, 5, 5, 5, 5)
	List(panel, 4)

	local searchFrame = New("Frame", {
		Name = "Search",
		BackgroundColor3 = Theme.Element,
		Size = UDim2.new(1, 0, 0, 26),
		LayoutOrder = 1,
		Visible = false,
		Parent = panel,
	})
	Corner(searchFrame, 5)
	local searchIcon = DrawIcon("search", 12, Theme.Muted, searchFrame)
	searchIcon.AnchorPoint = Vector2.new(0, 0.5)
	searchIcon.Position = UDim2.new(0, 8, 0.5, 0)
	local searchBox = New("TextBox", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(26, 0),
		Size = UDim2.new(1, -32, 1, 0),
		FontFace = Fonts.Regular,
		TextSize = 12,
		TextColor3 = Theme.Text,
		PlaceholderColor3 = Theme.Muted,
		Text = "",
		ClearTextOnFocus = false,
		TextXAlignment = ALeft,
		ClipsDescendants = true,
		Parent = searchFrame,
	})
	Bind(S, searchBox, "Search...", "plain", "PlaceholderText")

	local scroll = New("ScrollingFrame", {
		Name = "Options",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 0),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = AY,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = Theme.Accent,
		LayoutOrder = 2,
		Parent = panel,
	})
	List(scroll, 2)
	local emptyLabel = Label({
		Name = "Empty",
		Size = UDim2.new(1, 0, 0, 24),
		TextSize = 12,
		TextColor3 = Theme.Muted,
		TextXAlignment = ACenter,
		LayoutOrder = 3,
		Visible = false,
		Parent = panel,
	})
	Bind(S, emptyLabel, "No results", "plain")

	local entries = {}
	local optionConnections = Group(S)
	local built, dirty, open = false, true, false

	local function isSelected(v)
		if multi then
			return table.find(ctrl.Value, v) ~= nil
		end
		return ctrl.Value == v
	end

	local function hasValue()
		if multi then
			return #ctrl.Value > 0
		end
		return ctrl.Value ~= nil and ctrl.Value ~= ""
	end

	local function displayText()
		if not hasValue() then
			return Translate(S, "None")
		end
		if multi then
			local parts = {}
			for i, v in ipairs(ctrl.Value) do
				parts[i] = tostring(v)
			end
			return table.concat(parts, ", ")
		end
		return tostring(ctrl.Value)
	end

	local function paintEntry(entry, animate)
		local selected = isSelected(entry.Value)
		local duration = animate and 0.15 or 0
		Tween(entry.Button, { BackgroundTransparency = selected and 0 or 1 }, duration)
		Tween(entry.Label, { TextColor3 = selected and Theme.Text or Theme.SubText }, duration)
		if entry.Check then
			entry.Check.Visible = selected
		end
	end

	local function refresh()
		valueLabel.Text = displayText()
		valueLabel.TextColor3 = hasValue() and Theme.Text or Theme.Muted
		if built then
			for _, entry in ipairs(entries) do
				paintEntry(entry, true)
			end
		end
	end

	local function applyFilter()
		local query = Lower(searchBox.Text)
		local count = 0
		for _, entry in ipairs(entries) do
			local visible = query == "" or string.find(Lower(tostring(entry.Value)), query, 1, true) ~= nil
			entry.Button.Visible = visible
			if visible then
				count += 1
			end
		end
		emptyLabel.Visible = count == 0
		local height = math.min(count, 7) * 28
		return UDim2.new(1, 0, 0, height)
	end

	local choose

	local function build()
		optionConnections.Clear()
		for _, entry in ipairs(entries) do
			entry.Button:Destroy()
		end
		table.clear(entries)
		for index, v in ipairs(ctrl.Values) do
			local button = New("TextButton", {
				Name = "Option",
				Text = "",
				AutoButtonColor = false,
				BackgroundColor3 = Theme.AccentSoft,
				BackgroundTransparency = 1,
				Size = UDim2.new(1, -4, 0, 26),
				LayoutOrder = index,
				Parent = scroll,
			})
			Corner(button, 5)
			local label = Label({
				Text = tostring(v),
				Position = UDim2.fromOffset(9, 0),
				Size = UDim2.new(1, -34, 1, 0),
				TextSize = 12,
				FontFace = Fonts.Regular,
				TextColor3 = Theme.SubText,
				TextTruncate = Truncate,
				Parent = button,
			})
			local check
			if multi then
				check = DrawIcon("check", 12, Theme.AccentText, button)
				check.AnchorPoint = Vector2.new(1, 0.5)
				check.Position = UDim2.new(1, -9, 0.5, 0)
			end
			local entry = { Value = v, Button = button, Label = label, Check = check }
			entries[#entries + 1] = entry
			paintEntry(entry, false)
			optionConnections.Add(button.MouseButton1Click, function()
				choose(v)
			end)
			optionConnections.Add(button.MouseEnter, function()
				if not isSelected(v) then
					Tween(label, { TextColor3 = Theme.Text }, 0.12)
				end
			end)
			optionConnections.Add(button.MouseLeave, function()
				if not isSelected(v) then
					Tween(label, { TextColor3 = Theme.SubText }, 0.12)
				end
			end)
		end
		built = true
		dirty = false
		searchFrame.Visible = #ctrl.Values > 7
		scroll.Size = applyFilter()
	end

	local function setOpen(state)
		if state == open then
			return
		end
		open = state
		if state then
			if S.OpenDropdown and S.OpenDropdown ~= ctrl then
				pcall(S.OpenDropdown.Close)
			end
			S.OpenDropdown = ctrl
			searchBox.Text = ""
			if not built or dirty then
				build()
			end
			local target = applyFilter()
			panel.Visible = true
			scroll.Size = UDim2.new(1, 0, 0, 0)
			Tween(scroll, { Size = target }, 0.2)
			base.StackPadding.PaddingBottom = UDim.new(0, 10)
		else
			if S.OpenDropdown == ctrl then
				S.OpenDropdown = nil
			end
			panel.Visible = false
		end
		Tween(chevronHolder, { Rotation = state and 180 or 0 }, 0.18)
		Tween(selectorStroke, { Color = state and Theme.Accent or Theme.FieldStroke }, 0.18)
	end

	local function fire()
		Fire(ctrl, cfg.Callback, multi and table.clone(ctrl.Value) or ctrl.Value)
	end

	function choose(v)
		if multi then
			local list = table.clone(ctrl.Value)
			local index = table.find(list, v)
			if index then
				table.remove(list, index)
			else
				list[#list + 1] = v
			end
			ctrl.Value = ToSelection(ctrl.Values, list)
			refresh()
			fire()
		else
			ctrl.Value = v
			refresh()
			setOpen(false)
			fire()
		end
	end

	Connect(S, selector.MouseButton1Click, function()
		setOpen(not open)
	end)
	Connect(S, selector.MouseEnter, function()
		if not open then
			Tween(selectorStroke, { Color = Theme.Muted }, 0.15)
		end
	end)
	Connect(S, selector.MouseLeave, function()
		if not open then
			Tween(selectorStroke, { Color = Theme.FieldStroke }, 0.15)
		end
	end)
	Connect(S, searchBox:GetPropertyChangedSignal("Text"), function()
		if built and open then
			scroll.Size = applyFilter()
		end
	end)

	ctrl.Open = Method(ctrl, function()
		setOpen(true)
	end)
	ctrl.Close = Method(ctrl, function()
		setOpen(false)
	end)
	ctrl.Set = Method(ctrl, function(v)
		if multi then
			ctrl.Value = ToSelection(ctrl.Values, v)
		else
			if type(v) == "table" then
				v = ToSelection(ctrl.Values, v)[1]
			end
			ctrl.Value = v
		end
		refresh()
		fire()
	end)
	ctrl.SetValues = Method(ctrl, function(newValues)
		ctrl.Values = NormalizeList(newValues)
		ctrl.Options = ctrl.Values
		if multi then
			ctrl.Value = ToSelection(ctrl.Values, ctrl.Value)
		end
		dirty = true
		if open then
			build()
		end
		refresh()
	end)
	ctrl.SetOptions = ctrl.SetValues
	ctrl.Refresh = ctrl.SetValues
	ctrl.GetValues = Method(ctrl, function()
		return ctrl.Values
	end)

	table.insert(S.Refreshers, refresh)
	refresh()
	CommonMethods(S, ctrl, base)
	Register(S, sec, ctrl, base.Row, base.HasDesc and 86 or 72)
	fire()
	return ctrl
end

local function AddInput(S, sec, cfg)
	local ctrl = { Type = "Input", Kind = "TextBox", Name = cfg.Name, Flag = cfg.Flag, Section = sec, Window = S.Win }
	local default = cfg.Default
	if default == nil then
		default = cfg.Value
	end
	ctrl.Value = (default ~= nil) and tostring(default) or ""
	ctrl.Default = ctrl.Value

	local base = BaseRow(S, "Input", cfg, { TitleScale = 0.5, RightWidth = -8, Clip = true })
	local box = New("TextBox", {
		Name = "Box",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0, base.CenterY),
		Size = UDim2.new(0.5, -6, 0, 26),
		BackgroundColor3 = Theme.Field,
		FontFace = Fonts.Regular,
		TextSize = 12,
		TextColor3 = Theme.Text,
		PlaceholderColor3 = Theme.Muted,
		PlaceholderText = tostring(cfg.Placeholder or cfg.PlaceholderText or ""),
		Text = ctrl.Value,
		ClearTextOnFocus = false,
		TextXAlignment = ALeft,
		ClipsDescendants = true,
		Parent = base.Row,
	})
	pcall(function()
		box.TextTruncate = Truncate
	end)
	Corner(box, 6)
	local stroke = Stroke(box, Theme.FieldStroke, 1)
	Padding(box, 0, 8, 0, 8)

	Connect(S, box.Focused, function()
		Tween(stroke, { Color = Theme.Accent }, 0.15)
	end)
	Connect(S, box.FocusLost, function()
		Tween(stroke, { Color = Theme.FieldStroke }, 0.15)
		ctrl.Value = box.Text
		Fire(ctrl, cfg.Callback, ctrl.Value)
	end)
	if cfg.Numeric then
		Connect(S, box:GetPropertyChangedSignal("Text"), function()
			local cleaned = string.gsub(box.Text, "[^%d%.%-]", "")
			if cleaned ~= box.Text then
				box.Text = cleaned
			end
		end)
	end
	if cfg.Finished == false then
		Connect(S, box:GetPropertyChangedSignal("Text"), function()
			if box:IsFocused() then
				ctrl.Value = box.Text
				Fire(ctrl, cfg.Callback, ctrl.Value)
			end
		end)
	end

	ctrl.Box = box
	ctrl.Set = Method(ctrl, function(v)
		ctrl.Value = (v ~= nil) and tostring(v) or ""
		box.Text = ctrl.Value
		Fire(ctrl, cfg.Callback, ctrl.Value)
	end)
	ctrl.SetPlaceholder = Method(ctrl, function(text)
		box.PlaceholderText = tostring(text == nil and "" or text)
	end)
	CommonMethods(S, ctrl, base)
	Register(S, sec, ctrl, base.Row, base.HasDesc and 52 or 40)
	Fire(ctrl, cfg.Callback, ctrl.Value)
	return ctrl
end

local function AddKeybind(S, sec, cfg)
	local ctrl = {
		Type = "Keybind",
		Kind = "Keybind",
		Name = cfg.Name,
		Flag = cfg.Flag,
		Section = sec,
		Window = S.Win,
		Mode = tostring(cfg.Mode or "Toggle"),
		State = false,
	}
	ctrl.Value = KeyName(cfg.Default or cfg.Value or cfg.Key)
	ctrl.Default = ctrl.Value

	local base = BaseRow(S, "Keybind", cfg, { RightWidth = 90 })
	local button = New("TextButton", {
		Name = "Bind",
		Text = "",
		AutoButtonColor = false,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0, base.CenterY),
		Size = UDim2.fromOffset(0, 24),
		AutomaticSize = AX,
		BackgroundColor3 = Theme.Field,
		Parent = base.Row,
	})
	Corner(button, 6)
	local stroke = Stroke(button, Theme.FieldStroke, 1)
	Padding(button, 0, 10, 0, 10)
	New("UISizeConstraint", { MinSize = Vector2.new(54, 24), Parent = button })
	List(button, 0, Horizontal, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center)
	local keyLabel = Label({
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = AX,
		FontFace = Fonts.Semi,
		TextSize = 12,
		TextColor3 = Theme.AccentText,
		Parent = button,
	})

	local function paint()
		if S.Listening == ctrl then
			keyLabel.Text = "..."
		elseif ctrl.Value == "None" then
			keyLabel.Text = Translate(S, "None")
		else
			keyLabel.Text = ctrl.Value
		end
	end

	ctrl._apply = function(name)
		ctrl.Value = KeyName(name)
		Tween(stroke, { Color = Theme.FieldStroke }, 0.15)
		paint()
		SafeCall(cfg.ChangedCallback or cfg.Changed, ctrl.Value)
	end
	ctrl._cancel = function()
		Tween(stroke, { Color = Theme.FieldStroke }, 0.15)
		paint()
	end
	ctrl._press = function()
		if ctrl.Mode == "Toggle" then
			ctrl.State = not ctrl.State
			SafeCall(cfg.Callback, ctrl.State)
		elseif ctrl.Mode == "Hold" then
			ctrl.State = true
			SafeCall(cfg.Callback, true)
		else
			SafeCall(cfg.Callback, ctrl.Value)
		end
	end
	ctrl._release = function()
		if ctrl.Mode == "Hold" and ctrl.State then
			ctrl.State = false
			SafeCall(cfg.Callback, false)
		end
	end

	Connect(S, button.MouseButton1Click, function()
		local previous = S.Listening
		if previous and previous ~= ctrl then
			S.Listening = nil
			previous._cancel()
		end
		S.Listening = ctrl
		paint()
		Tween(stroke, { Color = Theme.Accent }, 0.15)
	end)

	ctrl.Set = Method(ctrl, function(key)
		ctrl._apply(key)
	end)
	ctrl.GetState = Method(ctrl, function()
		return ctrl.State
	end)
	S.Keybinds[ctrl] = true
	table.insert(S.Refreshers, paint)
	paint()
	CommonMethods(S, ctrl, base)
	Register(S, sec, ctrl, base.Row, base.HasDesc and 52 or 40)
	return ctrl
end

local function AddColor(S, sec, cfg)
	local ctrl = { Type = "Colorpicker", Kind = "Color", Name = cfg.Name, Flag = cfg.Flag, Section = sec, Window = S.Win }
	local initial = ParseColor(cfg.Default) or ParseColor(cfg.Value) or Theme.Accent
	local hue, sat, val = initial:ToHSV()
	ctrl.Value = initial
	ctrl.Default = initial

	local base = BaseRow(S, "Color", cfg, { RightWidth = 48 })
	local swatch = New("TextButton", {
		Name = "Swatch",
		Text = "",
		AutoButtonColor = false,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0, base.CenterY),
		Size = UDim2.fromOffset(36, 20),
		BackgroundColor3 = initial,
		Parent = base.Row,
	})
	Corner(swatch, 5)
	local swatchStroke = Stroke(swatch, Theme.FieldStroke, 1)

	local panel = New("Frame", {
		Name = "Picker",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = AY,
		Visible = false,
		LayoutOrder = 3,
		Parent = base.Stack,
	})
	List(panel, 8)
	local sv = New("Frame", {
		Name = "SV",
		BackgroundColor3 = Color3.fromHSV(hue, 1, 1),
		Size = UDim2.new(1, 0, 0, 110),
		LayoutOrder = 1,
		Parent = panel,
	})
	Corner(sv, 6)
	local white = New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.fromScale(1, 1), Parent = sv })
	Corner(white, 6)
	New("UIGradient", { Transparency = NumberSequence.new(0, 1), Parent = white })
	local black = New("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), Size = UDim2.fromScale(1, 1), Parent = sv })
	Corner(black, 6)
	New("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(1, 0), Parent = black })
	local svCursor = New("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(12, 12),
		Position = UDim2.fromScale(sat, 1 - val),
		ZIndex = 3,
		Parent = sv,
	})
	Corner(svCursor, UDim.new(1, 0))
	Stroke(svCursor, Color3.new(1, 1, 1), 2)

	local hueBar = New("Frame", {
		Name = "Hue",
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = UDim2.new(1, 0, 0, 12),
		LayoutOrder = 2,
		Parent = panel,
	})
	Corner(hueBar, UDim.new(1, 0))
	local keypoints = {}
	for i = 0, 6 do
		keypoints[#keypoints + 1] = ColorSequenceKeypoint.new(i / 6, Color3.fromHSV((i / 6) % 1, 1, 1))
	end
	New("UIGradient", { Color = ColorSequence.new(keypoints), Parent = hueBar })
	local hueCursor = New("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Position = UDim2.fromScale(hue, 0.5),
		Size = UDim2.fromOffset(6, 16),
		Parent = hueBar,
	})
	Corner(hueCursor, UDim.new(1, 0))
	Stroke(hueCursor, Color3.fromRGB(30, 30, 36), 1)

	local hexRow = New("Frame", {
		Name = "Hex",
		BackgroundColor3 = Theme.Field,
		Size = UDim2.new(1, 0, 0, 26),
		LayoutOrder = 3,
		Parent = panel,
	})
	Corner(hexRow, 6)
	Stroke(hexRow, Theme.FieldStroke, 1)
	local hexBox = New("TextBox", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(9, 0),
		Size = UDim2.new(1, -18, 1, 0),
		FontFace = Fonts.Regular,
		TextSize = 12,
		TextColor3 = Theme.Text,
		Text = "#" .. initial:ToHex(),
		ClearTextOnFocus = false,
		TextXAlignment = ALeft,
		Parent = hexRow,
	})

	local function render()
		local color = Color3.fromHSV(hue, sat, val)
		swatch.BackgroundColor3 = color
		sv.BackgroundColor3 = Color3.fromHSV(hue, 1, 1)
		svCursor.Position = UDim2.fromScale(sat, 1 - val)
		hueCursor.Position = UDim2.fromScale(hue, 0.5)
		if not hexBox:IsFocused() then
			hexBox.Text = "#" .. color:ToHex()
		end
	end

	local function commit()
		ctrl.Value = Color3.fromHSV(hue, sat, val)
		render()
		Fire(ctrl, cfg.Callback, ctrl.Value)
	end

	Connect(S, sv.InputBegan, function(input)
		if not IsPress(input) then
			return
		end
		local function move(position)
			local origin, size = sv.AbsolutePosition, sv.AbsoluteSize
			sat = math.clamp((position.X - origin.X) / math.max(size.X, 1), 0, 1)
			val = 1 - math.clamp((position.Y - origin.Y) / math.max(size.Y, 1), 0, 1)
			commit()
		end
		move(input.Position)
		StartDrag(S, input, move)
	end)
	Connect(S, hueBar.InputBegan, function(input)
		if not IsPress(input) then
			return
		end
		local function move(position)
			hue = math.clamp((position.X - hueBar.AbsolutePosition.X) / math.max(hueBar.AbsoluteSize.X, 1), 0, 0.999)
			commit()
		end
		move(input.Position)
		StartDrag(S, input, move)
	end)
	Connect(S, hexBox.FocusLost, function()
		local color = ParseColor(hexBox.Text)
		if color then
			hue, sat, val = color:ToHSV()
			commit()
		else
			render()
		end
	end)

	local open = false
	Connect(S, swatch.MouseButton1Click, function()
		open = not open
		panel.Visible = open
		base.StackPadding.PaddingBottom = UDim.new(0, (open or base.HasDesc) and 10 or 0)
		Tween(swatchStroke, { Color = open and Theme.Accent or Theme.FieldStroke }, 0.15)
	end)

	ctrl.Set = Method(ctrl, function(value)
		local color = ParseColor(value)
		if not color then
			return
		end
		hue, sat, val = color:ToHSV()
		commit()
	end)
	ctrl.SetValueRGB = ctrl.Set
	CommonMethods(S, ctrl, base)
	Register(S, sec, ctrl, base.Row, base.HasDesc and 52 or 40)
	Fire(ctrl, cfg.Callback, ctrl.Value)
	return ctrl
end

local function LabelProxy(S, row, label)
	local proxy = {}
	local methods = { Type = "Label", Kind = "Label" }
	methods.SetText = Method(proxy, function(text)
		label.Text = tostring(text == nil and "" or text)
	end)
	methods.Set = methods.SetText
	methods.Rename = methods.SetText
	methods.SetTitle = methods.SetText
	methods.Get = Method(proxy, function()
		return label.Text
	end)
	methods.SetVisible = Method(proxy, function(visible)
		row.Visible = visible ~= false
	end)
	methods.SetColor = Method(proxy, function(color)
		local parsed = ParseColor(color)
		if parsed then
			label.TextColor3 = parsed
		end
	end)
	methods.Destroy = Method(proxy, function()
		row:Destroy()
	end)
	setmetatable(proxy, {
		__index = function(_, key)
			local method = methods[key]
			if method ~= nil then
				return method
			end
			if key == "Text" or key == "Value" then
				return label.Text
			end
			if key == "Instance" or key == "Label" or key == "TitleLabel" then
				return label
			end
			if key == "Row" then
				return row
			end
			local ok, value = pcall(function()
				return label[key]
			end)
			if ok then
				return value
			end
			return nil
		end,
		__newindex = function(_, key, value)
			if key == "Text" or key == "Value" then
				label.Text = tostring(value == nil and "" or value)
				return
			end
			local ok = pcall(function()
				label[key] = value
			end)
			if not ok then
				rawset(proxy, key, value)
			end
		end,
	})
	return proxy
end

local function AddLabel(S, sec, cfg, titleText)
	local text
	if type(cfg) == "table" then
		text = cfg.Text or cfg.Content or cfg.Name or cfg.Title
	else
		text = cfg
	end
	text = tostring(text == nil and "" or text)
	if titleText then
		text = "<b>" .. tostring(titleText) .. "</b>\n" .. text
	end
	local row = New("Frame", {
		Name = "Label",
		BackgroundColor3 = Theme.Element,
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = AY,
	})
	Corner(row, 6)
	Padding(row, 8, 12, 8, 12)
	local label = Label({
		Name = "Title",
		Text = text,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = AY,
		TextWrapped = true,
		RichText = true,
		TextSize = 12,
		FontFace = Fonts.Regular,
		TextColor3 = Theme.LabelText,
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = row,
	})
	local proxy = LabelProxy(S, row, label)
	Register(S, sec, { Type = "Label" }, row, 30, false)
	return proxy
end

-- ============================================================================
-- SECTIONS
-- ============================================================================
local function CreateSection(S, page, opts)
	if type(opts) ~= "table" then
		opts = { Name = tostring(opts or "Section") }
	end
	local name = tostring(opts.Name or opts.Title or "Section")
	local desc = opts.Desc or opts.Description
	if desc ~= nil and tostring(desc) == "" then
		desc = nil
	end
	S.Order += 1
	local sec = {
		Name = name,
		Title = name,
		Desc = desc,
		Icon = opts.Icon,
		Page = page,
		Tab = page.Tab,
		Parent = page.Tab,
		Window = S.Win,
		Count = 0,
		Weight = desc and 60 or 46,
	}
	local frame = New("Frame", {
		Name = "Section_" .. name,
		BackgroundColor3 = Theme.Card,
		BackgroundTransparency = 0.02,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = AY,
		Visible = false,
		LayoutOrder = S.Order,
		Parent = page.Left,
	})
	Corner(frame, 8)
	Stroke(frame, Theme.CardStroke, 1)
	Padding(frame, 10, 10, 10, 10)
	List(frame, 8)

	local head = New("Frame", {
		Name = "Header",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, desc and 34 or 20),
		LayoutOrder = 1,
		Parent = frame,
	})
	local icon = DrawIcon(opts.Icon or "dot", 15, Theme.AccentText, head)
	icon.Position = UDim2.fromOffset(1, 2)
	local title = Label({
		Name = "SectionTitle",
		FontFace = Fonts.Bold,
		TextSize = 14,
		Position = UDim2.fromOffset(23, 0),
		Size = UDim2.new(1, -23, 0, 19),
		TextTruncate = Truncate,
		Parent = head,
	})
	Bind(S, title, name, "upper")
	if desc then
		local descLabel = Label({
			Name = "SectionDesc",
			FontFace = Fonts.Regular,
			TextSize = 11,
			TextColor3 = Theme.SubText,
			Position = UDim2.fromOffset(23, 19),
			Size = UDim2.new(1, -23, 0, 14),
			TextTruncate = Truncate,
			Parent = head,
		})
		Bind(S, descLabel, tostring(desc), "plain")
	end
	New("Frame", {
		Name = "Divider",
		BackgroundColor3 = Theme.Divider,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 1),
		LayoutOrder = 2,
		Parent = frame,
	})
	local container = New("Frame", {
		Name = "Container",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = AY,
		LayoutOrder = 3,
		Parent = frame,
	})
	List(container, 6)

	sec.Frame = frame
	sec.Container = container

	sec.AddToggle = Method(sec, function(cfg)
		return AddToggle(S, sec, Normalize(cfg))
	end)
	sec.AddButton = Method(sec, function(cfg)
		return AddButton(S, sec, Normalize(cfg))
	end)
	sec.AddSlider = Method(sec, function(cfg)
		return AddSlider(S, sec, Normalize(cfg))
	end)
	sec.AddDropdown = Method(sec, function(cfg)
		return AddDropdown(S, sec, Normalize(cfg))
	end)
	sec.AddInput = Method(sec, function(cfg)
		return AddInput(S, sec, Normalize(cfg))
	end)
	sec.AddKeybind = Method(sec, function(cfg)
		return AddKeybind(S, sec, Normalize(cfg))
	end)
	sec.AddColor = Method(sec, function(cfg)
		return AddColor(S, sec, Normalize(cfg))
	end)
	sec.AddLabel = Method(sec, function(cfg)
		return AddLabel(S, sec, cfg)
	end)
	sec.AddParagraph = Method(sec, function(cfg)
		if type(cfg) == "table" then
			return AddLabel(S, sec, cfg.Content or cfg.Desc or cfg.Text or "", cfg.Title or cfg.Name)
		end
		return AddLabel(S, sec, cfg)
	end)
	sec.AddTextbox = sec.AddInput
	sec.AddTextBox = sec.AddInput
	sec.AddBind = sec.AddKeybind
	sec.AddColorPicker = sec.AddColor
	sec.AddColorpicker = sec.AddColor
	sec.SetVisible = Method(sec, function(visible)
		frame.Visible = (visible ~= false) and sec.Count > 0
	end)

	table.insert(page.Sections, sec)
	return sec
end

-- ============================================================================
-- TABS
-- ============================================================================
local function CreateTab(S, opts)
	if type(opts) ~= "table" then
		opts = { Name = tostring(opts or "Tab") }
	end
	local name = tostring(opts.Name or opts.Title or "Tab")
	S.TabOrder += 1
	local tab = {
		Name = name,
		Title = name,
		Desc = tostring(opts.Desc or opts.Description or ""),
		Icon = opts.Icon or "settings",
		Window = S.Win,
		Pages = {},
		Order = S.TabOrder,
		Used = false,
	}
	local button = New("TextButton", {
		Name = "Tab_" .. name,
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Theme.AccentSoft,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 36),
		Visible = false,
		LayoutOrder = tab.Order,
		Parent = S.TabList,
	})
	Corner(button, 8)
	tab.Stroke = Stroke(button, Theme.Accent, 1, 1)
	local icon = DrawIcon(tab.Icon, 16, Theme.SubText, button)
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, 11, 0.5, 0)
	local text = Label({
		Position = UDim2.fromOffset(36, 0),
		Size = UDim2.new(1, -54, 1, 0),
		TextColor3 = Theme.SubText,
		TextSize = 13,
		TextTruncate = Truncate,
		Parent = button,
	})
	Bind(S, text, name, "pretty")
	local dot = New("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.fromOffset(5, 5),
		BackgroundColor3 = Theme.Accent,
		BackgroundTransparency = 1,
		Parent = button,
	})
	Corner(dot, UDim.new(1, 0))
	tab.Button, tab.IconHolder, tab.TextLabel, tab.Dot = button, icon, text, dot

	tab.SubBar = New("ScrollingFrame", {
		Name = "Bar_" .. name,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = AX,
		ScrollingDirection = Enum.ScrollingDirection.X,
		ScrollBarThickness = 0,
		Visible = false,
		Parent = S.SubHolder,
	})
	List(tab.SubBar, 8, Horizontal, nil, Enum.VerticalAlignment.Center)

	Connect(S, button.MouseEnter, function()
		if S.CurrentTab ~= tab and not SylPhin.Lite then
			Tween(button, { BackgroundTransparency = 0.35, BackgroundColor3 = Theme.ElementHover }, 0.15)
			Tween(text, { TextColor3 = Theme.Text }, 0.15)
		end
	end)
	Connect(S, button.MouseLeave, function()
		if S.CurrentTab ~= tab then
			Tween(button, { BackgroundTransparency = 1 }, 0.15)
			Tween(text, { TextColor3 = Theme.SubText }, 0.15)
		end
	end)
	Connect(S, button.MouseButton1Click, function()
		SelectTab(S, tab)
	end)

	tab.AddSubTab = Method(tab, function(subName)
		subName = tostring(subName or "Sub")
		local page = CreatePage(S, tab, subName, false)
		local sub = { Name = subName, Title = subName, Tab = tab, Page = page, Window = S.Win, Parent = tab }
		sub.AddSection = Method(sub, function(sectionOpts)
			return CreateSection(S, page, sectionOpts)
		end)
		sub.AddSubTab = Method(sub, function(otherName)
			return tab.AddSubTab(otherName)
		end)
		sub.Select = Method(sub, function()
			SelectTab(S, tab)
			SelectPage(S, tab, page)
		end)
		return sub
	end)
	tab.AddSection = Method(tab, function(sectionOpts)
		return CreateSection(S, GetMainPage(S, tab), sectionOpts)
	end)
	tab.Select = Method(tab, function()
		SelectTab(S, tab)
	end)

	table.insert(S.Tabs, tab)
	return tab
end

-- ============================================================================
-- WINDOW SHELL
-- ============================================================================
local function TopButton(S, parent, iconName, order, hoverColor)
	local button = New("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Theme.ElementHover,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(28, 28),
		LayoutOrder = order,
		Parent = parent,
	})
	Corner(button, 7)
	local holder = { Icon = nil }
	local function draw(nameToDraw)
		if holder.Icon then
			holder.Icon:Destroy()
		end
		holder.Icon = DrawIcon(nameToDraw, 14, Theme.SubText, button)
		holder.Icon.AnchorPoint = Vector2.new(0.5, 0.5)
		holder.Icon.Position = UDim2.fromScale(0.5, 0.5)
	end
	draw(iconName)
	Connect(S, button.MouseEnter, function()
		Tween(button, { BackgroundTransparency = 0, BackgroundColor3 = hoverColor or Theme.ElementHover }, 0.15)
		ColorIcon(holder.Icon, Theme.Text, true)
	end)
	Connect(S, button.MouseLeave, function()
		Tween(button, { BackgroundTransparency = 1 }, 0.15)
		ColorIcon(holder.Icon, Theme.SubText, true)
	end)
	holder.Draw = draw
	return button, holder
end

local function StartWindowDrag(S, input)
	local main = S.Main
	local half = main.AbsoluteSize / 2
	local startCenter = main.AbsolutePosition - S.Gui.AbsolutePosition + half
	local startInput = input.Position
	main.Position = UDim2.fromOffset(startCenter.X, startCenter.Y)
	S.Positioned = true
	StartDrag(S, input, function(position)
		local viewport = S.Gui.AbsoluteSize
		local size = main.AbsoluteSize / 2
		local x = startCenter.X + (position.X - startInput.X)
		local y = startCenter.Y + (position.Y - startInput.Y)
		x = math.clamp(x, 100 - size.X, math.max(100 - size.X, viewport.X - 100 + size.X))
		y = math.clamp(y, size.Y, math.max(size.Y, viewport.Y - 60 + size.Y))
		main.Position = UDim2.fromOffset(x, y)
	end)
end

function ClampMain(S)
	if not S.Positioned then
		return
	end
	local main = S.Main
	local viewport = S.Gui.AbsoluteSize
	local half = main.AbsoluteSize / 2
	if half.X <= 0 then
		return
	end
	local center = main.AbsolutePosition - S.Gui.AbsolutePosition + half
	local x = math.clamp(center.X, 100 - half.X, math.max(100 - half.X, viewport.X - 100 + half.X))
	local y = math.clamp(center.Y, half.Y, math.max(half.Y, viewport.Y - 60 + half.Y))
	main.Position = UDim2.fromOffset(x, y)
end

function ApplyScale(S)
	local viewport = S.Gui.AbsoluteSize
	if viewport.X < 10 or viewport.Y < 10 then
		return
	end
	local size = S.Main.Size
	local width = math.max(size.X.Offset, 1)
	local height = math.max(size.Y.Offset, 1)
	local fit = math.min((viewport.X - 20) / width, (viewport.Y - 20) / height)
	local scale
	if S.Device == "Mobile" then
		scale = math.clamp(fit, 0.4, 1.15)
	else
		scale = math.clamp(fit, 0.45, 1)
	end
	S.BaseScale = scale
	if S.Visible then
		S.Scale.Scale = scale
	end
	S.FloatScale.Scale = (S.Device == "Mobile") and 1.1 or 1
	S.ToastScale.Scale = (S.Device == "Mobile") and 0.85 or 1
	ClampMain(S)
end

local function ApplyDevice(S)
	local mobile = S.Device == "Mobile"
	S.BaseSize = mobile and MOBILE_SIZE or PC_SIZE
	S.SidebarWidth = mobile and MOBILE_SIDEBAR or PC_SIDEBAR
	S.Win.Device = S.Device
	if not S.Maximized then
		S.Main.Size = UDim2.fromOffset(S.BaseSize.X, S.BaseSize.Y)
	end
	S.Sidebar.Size = UDim2.new(0, S.SidebarWidth, 1, -20)
	S.Content.Position = UDim2.fromOffset(S.SidebarWidth + 20, 10)
	S.Content.Size = UDim2.new(1, -(S.SidebarWidth + 30), 1, -20)
	local searchWidth = mobile and 140 or 200
	S.SearchFrame.Size = UDim2.fromOffset(searchWidth, 28)
	S.DragArea.Size = UDim2.new(1, -(searchWidth + 34 + 84 + 24 + 30), 1, 0)
	ApplyScale(S)
	CheckColumns(S)
end

function SetVisible(S, visible)
	if S.Destroyed then
		return
	end
	S.Visible = visible
	S.Win.Visible = visible
	if visible then
		S.Main.Visible = true
		S.Scale.Scale = S.BaseScale * 0.94
		Tween(S.Scale, { Scale = S.BaseScale }, 0.22)
	else
		if S.OpenDropdown then
			pcall(S.OpenDropdown.Close)
		end
		local token = {}
		S.HideToken = token
		local tween = Tween(S.Scale, { Scale = S.BaseScale * 0.94 }, 0.15, Quint, EIn)
		local function finish()
			if S.HideToken == token and not S.Visible then
				S.Main.Visible = false
				S.Scale.Scale = S.BaseScale
			end
		end
		if tween then
			tween.Completed:Once(finish)
		else
			finish()
		end
	end
	Tween(S.FloatStroke, { Transparency = visible and 0.35 or 0 }, 0.18)
end

local function ToggleMaximize(S)
	S.Maximized = not S.Maximized
	local viewport = S.Gui.AbsoluteSize
	local scale = math.max(S.BaseScale, 0.01)
	local target
	if S.Maximized then
		target = UDim2.fromOffset(
			math.floor(math.min(1280, (viewport.X - 40) / scale)),
			math.floor(math.min(820, (viewport.Y - 40) / scale))
		)
	else
		target = UDim2.fromOffset(S.BaseSize.X, S.BaseSize.Y)
	end
	S.Positioned = true
	Tween(S.Main, { Size = target, Position = UDim2.fromOffset(viewport.X / 2, viewport.Y / 2) }, 0.25)
	S.MaxButton.Draw(S.Maximized and "restore" or "square")
end

local function BuildShell(S)
	local gui = New("ScreenGui", {
		Name = "SylPhin",
		ResetOnSpawn = false,
		IgnoreGuiInset = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 50,
	})
	pcall(function()
		gui.AutoLocalize = false
	end)
	pcall(function()
		if syn and syn.protect_gui then
			syn.protect_gui(gui)
		end
	end)
	gui.Parent = GetGuiParent()
	S.Gui = gui
	S.Win.Gui = gui

	local main = New("Frame", {
		Name = "Main",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(S.BaseSize.X, S.BaseSize.Y),
		BackgroundColor3 = Theme.Window,
		BackgroundTransparency = Theme.WindowTransparency,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Active = true,
		Parent = gui,
	})
	Corner(main, 12)
	Stroke(main, Theme.Stroke, 1)
	New("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(205, 205, 212)),
		Parent = main,
	})
	S.Main = main
	S.Scale = New("UIScale", { Scale = 1, Parent = main })
end

local function BuildTopBar(S)
	local win = S.Win
	local top = New("Frame", {
		Name = "TopBar",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 48),
		Parent = S.Main,
	})
	S.TopBar = top

	local dragArea = New("Frame", {
		Name = "DragArea",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -380, 1, 0),
		Parent = top,
	})
	S.DragArea = dragArea
	Connect(S, dragArea.InputBegan, function(input)
		if IsPress(input) then
			StartWindowDrag(S, input)
		end
	end)

	local logo = New("Frame", {
		Name = "Logo",
		BackgroundColor3 = Color3.new(1, 1, 1),
		Position = UDim2.fromOffset(14, 10),
		Size = UDim2.fromOffset(28, 28),
		Parent = top,
	})
	Corner(logo, 8)
	New("UIGradient", { Rotation = 45, Color = ColorSequence.new(Theme.Accent, Theme.Accent2), Parent = logo })
	Label({ Text = "S", FontFace = Fonts.Bold, TextSize = 17, TextXAlignment = ACenter, Size = UDim2.fromScale(1, 1), Parent = logo })

	local brand = New("Frame", {
		Name = "Brand",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(52, 0),
		Size = UDim2.new(0, 0, 1, 0),
		AutomaticSize = AX,
		Parent = top,
	})
	List(brand, 8, Horizontal, nil, Enum.VerticalAlignment.Center)
	Label({ Text = win.Title, FontFace = Fonts.Bold, TextSize = 17, Size = UDim2.fromOffset(0, 20), AutomaticSize = AX, LayoutOrder = 1, Parent = brand })
	Label({ Text = "|", TextColor3 = Theme.Muted, TextSize = 15, Size = UDim2.fromOffset(0, 20), AutomaticSize = AX, LayoutOrder = 2, Parent = brand })
	S.SubTitleLabel = Label({ Text = win.SubTitle, TextColor3 = Theme.SubText, TextSize = 14, Size = UDim2.fromOffset(0, 20), AutomaticSize = AX, LayoutOrder = 3, Parent = brand })
	local badge = New("Frame", {
		Name = "Version",
		BackgroundColor3 = Theme.AccentSoft,
		Size = UDim2.fromOffset(0, 20),
		AutomaticSize = AX,
		LayoutOrder = 4,
		Parent = brand,
	})
	Corner(badge, UDim.new(1, 0))
	Stroke(badge, Theme.Accent, 1, 0.55)
	Padding(badge, 0, 8, 0, 8)
	Label({ Text = win.Version, TextColor3 = Theme.AccentText, FontFace = Fonts.Semi, TextSize = 11, Size = UDim2.fromScale(0, 1), AutomaticSize = AX, Parent = badge })

	local controls = New("Frame", {
		Name = "Controls",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(0, 28),
		AutomaticSize = AX,
		Parent = top,
	})
	List(controls, 6, Horizontal, nil, Enum.VerticalAlignment.Center)

	local search = New("Frame", {
		Name = "Search",
		BackgroundColor3 = Theme.Field,
		Size = UDim2.fromOffset(200, 28),
		LayoutOrder = 1,
		Parent = controls,
	})
	Corner(search, 7)
	S.SearchStroke = Stroke(search, Theme.FieldStroke, 1)
	local searchIcon = DrawIcon("search", 13, Theme.Muted, search)
	searchIcon.AnchorPoint = Vector2.new(0, 0.5)
	searchIcon.Position = UDim2.new(0, 9, 0.5, 0)
	local box = New("TextBox", {
		Name = "Query",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(28, 0),
		Size = UDim2.new(1, -34, 1, 0),
		FontFace = Fonts.Regular,
		TextSize = 12,
		TextColor3 = Theme.Text,
		PlaceholderColor3 = Theme.Muted,
		Text = "",
		ClearTextOnFocus = false,
		TextXAlignment = ALeft,
		ClipsDescendants = true,
		Parent = search,
	})
	Bind(S, box, "Search features...", "plain", "PlaceholderText")
	S.SearchFrame, S.SearchBox = search, box

	local language = New("TextButton", {
		Name = "Language",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Theme.Element,
		Size = UDim2.fromOffset(34, 24),
		LayoutOrder = 2,
		Parent = controls,
	})
	Corner(language, UDim.new(1, 0))
	local languageStroke = Stroke(language, Theme.FieldStroke, 1)
	S.LangLabel = Label({
		Text = IsVietnamese(win.Language) and "VI" or "EN",
		FontFace = Fonts.Bold,
		TextSize = 11,
		TextXAlignment = ACenter,
		TextColor3 = Theme.AccentText,
		Size = UDim2.fromScale(1, 1),
		Parent = language,
	})
	Connect(S, language.MouseEnter, function()
		Tween(languageStroke, { Color = Theme.Accent }, 0.15)
	end)
	Connect(S, language.MouseLeave, function()
		Tween(languageStroke, { Color = Theme.FieldStroke }, 0.15)
	end)
	Connect(S, language.MouseButton1Click, function()
		local nextLanguage = IsVietnamese(win.Language) and "English" or "Tiếng Việt"
		if type(S.Opts.OnLanguage) == "function" then
			local ok, err = pcall(S.Opts.OnLanguage, nextLanguage)
			if not ok then
				warn("[SylPhin] OnLanguage error: " .. tostring(err))
			end
		end
		if win.Language ~= nextLanguage then
			win.SetLanguage(nextLanguage)
		end
	end)

	local minimize = TopButton(S, controls, "minus", 3)
	local maximize, maxHolder = TopButton(S, controls, "square", 4)
	local close = TopButton(S, controls, "x", 5, Color3.fromRGB(190, 52, 60))
	S.MaxButton = maxHolder
	Connect(S, minimize.MouseButton1Click, function()
		SetVisible(S, false)
	end)
	Connect(S, maximize.MouseButton1Click, function()
		ToggleMaximize(S)
	end)
	Connect(S, close.MouseButton1Click, function()
		S.OpenDialog()
	end)
end

local function BuildSidebar(S)
	New("Frame", {
		Name = "TopDivider",
		BackgroundColor3 = Theme.Stroke,
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, 48),
		Size = UDim2.new(1, 0, 0, 1),
		Parent = S.Main,
	})
	local body = New("Frame", {
		Name = "Body",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 49),
		Size = UDim2.new(1, 0, 1, -49),
		Parent = S.Main,
	})
	S.Body = body

	local sidebar = New("Frame", {
		Name = "Sidebar",
		BackgroundColor3 = Theme.Sidebar,
		BackgroundTransparency = 0.15,
		Position = UDim2.fromOffset(10, 10),
		Size = UDim2.new(0, S.SidebarWidth, 1, -20),
		Parent = body,
	})
	Corner(sidebar, 10)
	Stroke(sidebar, Theme.CardStroke, 1, 0.25)
	S.Sidebar = sidebar

	local list = New("ScrollingFrame", {
		Name = "TabList",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 1, -60),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = AY,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = Theme.Accent,
		ScrollBarImageTransparency = 0.4,
		Parent = sidebar,
	})
	Padding(list, 8, 8, 8, 8)
	List(list, 4)
	S.TabList = list

	local footer = New("Frame", {
		Name = "Footer",
		BackgroundColor3 = Theme.Card,
		Position = UDim2.new(0, 8, 1, -52),
		Size = UDim2.new(1, -16, 0, 44),
		Parent = sidebar,
	})
	Corner(footer, 8)
	Stroke(footer, Theme.CardStroke, 1)
	local dot = New("Frame", {
		BackgroundColor3 = Theme.Success,
		Position = UDim2.fromOffset(10, 11),
		Size = UDim2.fromOffset(6, 6),
		Parent = footer,
	})
	Corner(dot, UDim.new(1, 0))
	Label({
		Text = S.Win.Title .. " · " .. S.Win.Version,
		FontFace = Fonts.Semi,
		TextSize = 12,
		Position = UDim2.fromOffset(22, 5),
		Size = UDim2.new(1, -28, 0, 18),
		TextTruncate = Truncate,
		Parent = footer,
	})
	local who = "Player"
	pcall(function()
		who = LocalPlayer.DisplayName
	end)
	Label({
		Text = who,
		FontFace = Fonts.Regular,
		TextSize = 11,
		TextColor3 = Theme.SubText,
		Position = UDim2.fromOffset(10, 23),
		Size = UDim2.new(1, -18, 0, 16),
		TextTruncate = Truncate,
		Parent = footer,
	})
end

local function BuildContent(S)
	local content = New("Frame", {
		Name = "Content",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(S.SidebarWidth + 20, 10),
		Size = UDim2.new(1, -(S.SidebarWidth + 30), 1, -20),
		Parent = S.Body,
	})
	S.Content = content

	local header = New("Frame", {
		Name = "Header",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 46),
		Parent = content,
	})
	local iconBox = New("Frame", {
		Name = "TabIcon",
		BackgroundColor3 = Theme.AccentSoft,
		Position = UDim2.fromOffset(0, 5),
		Size = UDim2.fromOffset(36, 36),
		Parent = header,
	})
	Corner(iconBox, 9)
	Stroke(iconBox, Theme.Accent, 1, 0.6)
	S.HeaderIconBox = iconBox
	S.HeaderTitle = Label({
		Name = "TabTitle",
		FontFace = Fonts.Bold,
		TextSize = 19,
		Position = UDim2.fromOffset(48, 3),
		Size = UDim2.new(1, -48, 0, 22),
		TextTruncate = Truncate,
		Parent = header,
	})
	S.HeaderDesc = Label({
		Name = "TabDesc",
		FontFace = Fonts.Regular,
		TextSize = 12,
		TextColor3 = Theme.SubText,
		Position = UDim2.fromOffset(48, 25),
		Size = UDim2.new(1, -48, 0, 16),
		TextTruncate = Truncate,
		Parent = header,
	})
	S.HeaderTitleEntry = Bind(S, S.HeaderTitle, "", "pretty")
	S.HeaderDescEntry = Bind(S, S.HeaderDesc, "", "plain")

	S.SubHolder = New("Frame", {
		Name = "SubTabs",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 54),
		Size = UDim2.new(1, 0, 0, 34),
		Visible = false,
		Parent = content,
	})
	S.PagesHolder = New("Frame", {
		Name = "Pages",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 54),
		Size = UDim2.new(1, 0, 1, -54),
		ClipsDescendants = true,
		Parent = content,
	})
	Connect(S, S.PagesHolder:GetPropertyChangedSignal("AbsoluteSize"), function()
		CheckColumns(S)
	end)
end

local function BuildFloat(S)
	local button = New("TextButton", {
		Name = "SylPhinToggle",
		Text = "",
		AutoButtonColor = false,
		Position = UDim2.fromOffset(18, 90),
		Size = UDim2.fromOffset(48, 48),
		BackgroundColor3 = Theme.Window,
		BackgroundTransparency = 0.04,
		ZIndex = 10,
		Parent = S.Gui,
	})
	Corner(button, 13)
	S.FloatStroke = Stroke(button, Theme.Accent, 1.5, 0.35)
	S.FloatScale = New("UIScale", { Scale = 1, Parent = button })
	local inner = New("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(34, 34),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Parent = button,
	})
	Corner(inner, 9)
	New("UIGradient", { Rotation = 45, Color = ColorSequence.new(Theme.Accent, Theme.Accent2), Parent = inner })
	Label({ Text = "S", FontFace = Fonts.Bold, TextSize = 19, TextXAlignment = ACenter, Size = UDim2.fromScale(1, 1), Parent = inner })
	S.Float = button

	Connect(S, button.MouseEnter, function()
		Tween(S.FloatStroke, { Transparency = 0 }, 0.15)
	end)
	Connect(S, button.MouseLeave, function()
		Tween(S.FloatStroke, { Transparency = S.Visible and 0.35 or 0 }, 0.15)
	end)
	Connect(S, button.InputBegan, function(input)
		if not IsPress(input) then
			return
		end
		local startPos = button.AbsolutePosition - S.Gui.AbsolutePosition
		local startInput = input.Position
		local moved = false
		StartDrag(S, input, function(position)
			local dx, dy = position.X - startInput.X, position.Y - startInput.Y
			if not moved and (dx * dx + dy * dy) < 36 then
				return
			end
			moved = true
			local viewport = S.Gui.AbsoluteSize
			local size = button.AbsoluteSize
			button.Position = UDim2.fromOffset(
				math.clamp(startPos.X + dx, 0, math.max(0, viewport.X - size.X)),
				math.clamp(startPos.Y + dy, 0, math.max(0, viewport.Y - size.Y))
			)
		end, function()
			if not moved then
				S.ToggleUI()
			end
		end)
	end)
end

local function BuildDialog(S)
	local overlay = New("TextButton", {
		Name = "Overlay",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		ZIndex = 60,
		Parent = S.Main,
	})
	local card = New("TextButton", {
		Name = "Dialog",
		Text = "",
		AutoButtonColor = false,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(310, 150),
		BackgroundColor3 = Theme.Card,
		Parent = overlay,
	})
	Corner(card, 10)
	Stroke(card, Theme.Stroke, 1)
	local cardScale = New("UIScale", { Scale = 1, Parent = card })
	local icon = DrawIcon("alert-triangle", 18, Theme.Danger, card)
	icon.Position = UDim2.fromOffset(18, 20)
	local title = Label({ FontFace = Fonts.Bold, TextSize = 15, Position = UDim2.fromOffset(46, 18), Size = UDim2.new(1, -62, 0, 22), Parent = card })
	Bind(S, title, "Close the menu?", "plain")
	local message = Label({
		FontFace = Fonts.Regular,
		TextSize = 12,
		TextColor3 = Theme.SubText,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Position = UDim2.fromOffset(18, 50),
		Size = UDim2.new(1, -36, 0, 40),
		Parent = card,
	})
	Bind(S, message, "All running features will stop and the menu will be removed.", "plain")

	local function dialogButton(text, color, position)
		local button = New("TextButton", {
			Text = "",
			AutoButtonColor = false,
			BackgroundColor3 = color,
			Position = position,
			Size = UDim2.new(0.5, -22, 0, 32),
			Parent = card,
		})
		Corner(button, 7)
		local label = Label({ FontFace = Fonts.Semi, TextSize = 13, TextXAlignment = ACenter, Size = UDim2.fromScale(1, 1), Parent = button })
		Bind(S, label, text, "plain")
		return button
	end
	local cancel = dialogButton("Cancel", Theme.Element, UDim2.new(0, 18, 1, -48))
	local confirm = dialogButton("Close", Theme.Danger, UDim2.new(0.5, 4, 1, -48))

	function S.OpenDialog()
		overlay.Visible = true
		overlay.BackgroundTransparency = 1
		cardScale.Scale = 0.94
		Tween(overlay, { BackgroundTransparency = 0.45 }, 0.18)
		Tween(cardScale, { Scale = 1 }, 0.2)
	end
	function S.CloseDialog()
		local tween = Tween(overlay, { BackgroundTransparency = 1 }, 0.15)
		if tween then
			tween.Completed:Once(function()
				if overlay.BackgroundTransparency >= 0.99 then
					overlay.Visible = false
				end
			end)
		else
			overlay.Visible = false
		end
	end
	Connect(S, overlay.MouseButton1Click, function()
		S.CloseDialog()
	end)
	Connect(S, cancel.MouseButton1Click, function()
		S.CloseDialog()
	end)
	Connect(S, confirm.MouseButton1Click, function()
		S.Win.Destroy()
	end)
end

local function BuildToasts(S)
	local holder = New("Frame", {
		Name = "Toasts",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -16, 1, -16),
		Size = UDim2.new(0, 300, 1, -32),
		ZIndex = 20,
		Parent = S.Gui,
	})
	S.ToastScale = New("UIScale", { Scale = 1, Parent = holder })
	List(holder, 8, nil, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Bottom)
	S.ToastHolder = holder
end

local ToastKinds = {
	Info = { "info", "Accent" },
	Success = { "check", "Success" },
	Warning = { "alert-triangle", "Warning" },
	Error = { "alert-triangle", "Danger" },
}

local function Toast(S, opts, content, duration)
	if S.Destroyed then
		return
	end
	if type(opts) ~= "table" then
		opts = { Title = opts, Content = content, Duration = duration }
	end
	local title = tostring(opts.Title or S.Win.Title)
	local text = tostring(opts.Content or opts.Text or opts.Description or opts.SubContent or "")
	local lifetime = tonumber(opts.Duration or opts.Time) or 4
	local kind = ToastKinds[tostring(opts.Type or "Info")] or ToastKinds.Info
	S.ToastOrder += 1

	local wrap = New("Frame", {
		Name = "Toast",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = AY,
		LayoutOrder = S.ToastOrder,
		Parent = S.ToastHolder,
	})
	local card = New("Frame", {
		BackgroundColor3 = Theme.Card,
		BackgroundTransparency = 0.02,
		Position = UDim2.fromOffset(340, 0),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = AY,
		Parent = wrap,
	})
	Corner(card, 9)
	Stroke(card, Theme.CardStroke, 1)
	Padding(card, 10, 12, 11, 12)
	local icon = DrawIcon(kind[1], 16, Theme[kind[2]], card)
	icon.Position = UDim2.fromOffset(0, 1)
	local textHolder = New("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(26, 0),
		Size = UDim2.new(1, -26, 0, 0),
		AutomaticSize = AY,
		Parent = card,
	})
	List(textHolder, 3)
	Label({ Text = title, FontFace = Fonts.Bold, TextSize = 13, Size = UDim2.new(1, 0, 0, 17), TextTruncate = Truncate, LayoutOrder = 1, Parent = textHolder })
	if text ~= "" then
		Label({
			Text = text,
			FontFace = Fonts.Regular,
			TextSize = 12,
			TextColor3 = Theme.SubText,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = AY,
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
			LayoutOrder = 2,
			Parent = textHolder,
		})
	end
	local hit = Hitbox(card)

	local entry = {}
	local closed = false
	local clickConnection
	local function close()
		if closed then
			return
		end
		closed = true
		Untrack(S, clickConnection)
		local index = table.find(S.Toasts, entry)
		if index then
			table.remove(S.Toasts, index)
		end
		local tween = Tween(card, { Position = UDim2.fromOffset(340, 0) }, 0.2, Quint, EIn)
		local function finish()
			if not wrap.Parent then
				return
			end
			local scale = math.max(S.ToastScale.Scale, 0.01)
			local height = wrap.AbsoluteSize.Y / scale
			wrap.AutomaticSize = Enum.AutomaticSize.None
			wrap.Size = UDim2.new(1, 0, 0, height)
			local shrink = Tween(wrap, { Size = UDim2.new(1, 0, 0, 0) }, 0.16, Cubic)
			if shrink then
				shrink.Completed:Once(function()
					wrap:Destroy()
				end)
			else
				wrap:Destroy()
			end
		end
		if tween then
			tween.Completed:Once(finish)
		else
			finish()
		end
	end
	entry.Close = close
	clickConnection = Connect(S, hit.MouseButton1Click, close)
	table.insert(S.Toasts, entry)
	while #S.Toasts > 5 do
		S.Toasts[1].Close()
	end
	Tween(card, { Position = UDim2.fromOffset(0, 0) }, 0.25, Quint, EOut)
	task.delay(lifetime, close)
	return entry
end

local function BuildSearch(S)
	local popup = New("Frame", {
		Name = "SearchResults",
		BackgroundColor3 = Theme.Card,
		Size = UDim2.fromOffset(300, 0),
		AutomaticSize = AY,
		Visible = false,
		ZIndex = 40,
		Parent = S.Main,
	})
	Corner(popup, 8)
	Stroke(popup, Theme.Stroke, 1)
	Padding(popup, 5, 5, 5, 5)
	List(popup, 2)
	local empty = Label({ Size = UDim2.new(1, 0, 0, 28), TextSize = 12, TextColor3 = Theme.Muted, TextXAlignment = ACenter, LayoutOrder = 99, Visible = false, Parent = popup })
	Bind(S, empty, "No results", "plain")

	local pool = {}
	for i = 1, 8 do
		local button = New("TextButton", {
			Text = "",
			AutoButtonColor = false,
			BackgroundColor3 = Theme.ElementHover,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 38),
			LayoutOrder = i,
			Visible = false,
			Parent = popup,
		})
		Corner(button, 6)
		local name = Label({ Position = UDim2.fromOffset(9, 3), Size = UDim2.new(1, -18, 0, 18), TextSize = 13, TextTruncate = Truncate, Parent = button })
		local path = Label({ Position = UDim2.fromOffset(9, 20), Size = UDim2.new(1, -18, 0, 14), TextSize = 11, FontFace = Fonts.Regular, TextColor3 = Theme.SubText, TextTruncate = Truncate, Parent = button })
		local slot = { Button = button, Name = name, Path = path, Entry = nil }
		pool[i] = slot
		Connect(S, button.MouseEnter, function()
			Tween(button, { BackgroundTransparency = 0 }, 0.12)
		end)
		Connect(S, button.MouseLeave, function()
			Tween(button, { BackgroundTransparency = 1 }, 0.12)
		end)
		Connect(S, button.MouseButton1Down, function()
			local entry = slot.Entry
			if not entry then
				return
			end
			popup.Visible = false
			S.SearchBox.Text = ""
			S.SearchBox:ReleaseFocus()
			SelectTab(S, entry.Tab)
			SelectPage(S, entry.Tab, entry.Page)
			task.delay(0.06, function()
				local row, scroll = entry.Row, entry.Page.Scroll
				if not (row and row.Parent and scroll) then
					return
				end
				local scale = math.max(S.Scale.Scale, 0.01)
				local offset = (row.AbsolutePosition.Y - scroll.AbsolutePosition.Y) / scale + scroll.CanvasPosition.Y - 12
				scroll.CanvasPosition = Vector2.new(0, math.max(0, offset))
				Tween(row, { BackgroundColor3 = Theme.AccentSoft }, 0.15)
				task.delay(0.7, function()
					if row.Parent then
						Tween(row, { BackgroundColor3 = Theme.Element }, 0.25)
					end
				end)
			end)
		end)
	end

	local function run()
		local query = Lower(S.SearchBox.Text)
		if query == "" then
			popup.Visible = false
			return
		end
		local count = 0
		for _, entry in ipairs(S.Win.Index) do
			if count >= #pool then
				break
			end
			local row = entry.Row
			if row and row.Parent and entry.Name then
				local shown = (entry.Control and entry.Control.TitleLabel and entry.Control.TitleLabel.Text) or tostring(entry.Name)
				if string.find(Lower(shown), query, 1, true) or string.find(Lower(tostring(entry.Name)), query, 1, true) then
					count += 1
					local slot = pool[count]
					slot.Entry = entry
					slot.Name.Text = shown
					slot.Path.Text = Translate(S, entry.Tab.Name, "pretty") .. "  ›  " .. Translate(S, entry.Holder.Name, "plain")
					slot.Button.Visible = true
				end
			end
		end
		for i = count + 1, #pool do
			pool[i].Button.Visible = false
			pool[i].Entry = nil
		end
		empty.Visible = count == 0
		local scale = math.max(S.Scale.Scale, 0.01)
		local frame = S.SearchFrame
		local relative = (frame.AbsolutePosition - S.Main.AbsolutePosition) / scale
		local width = frame.AbsoluteSize.X / scale
		popup.Position = UDim2.fromOffset(math.max(8, relative.X + width - 300), relative.Y + 34)
		popup.Visible = true
	end

	Connect(S, S.SearchBox:GetPropertyChangedSignal("Text"), function()
		local token = {}
		S.SearchToken = token
		task.delay(0.12, function()
			if S.SearchToken == token and not S.Destroyed then
				run()
			end
		end)
	end)
	Connect(S, S.SearchBox.Focused, function()
		Tween(S.SearchStroke, { Color = Theme.Accent }, 0.15)
		if S.SearchBox.Text ~= "" then
			run()
		end
	end)
	Connect(S, S.SearchBox.FocusLost, function()
		Tween(S.SearchStroke, { Color = Theme.FieldStroke }, 0.15)
		task.delay(0.2, function()
			if not S.Destroyed and not S.SearchBox:IsFocused() then
				popup.Visible = false
			end
		end)
	end)
end

local function BindInput(S)
	Connect(S, UserInputService.InputChanged, function(input)
		local drag = S.Drag
		if not drag then
			return
		end
		local kind = input.UserInputType
		if kind == MouseMove or (kind == TouchInput and (drag.Input == nil or drag.Input == input)) then
			local ok, err = pcall(drag.Move, input.Position)
			if not ok then
				S.Drag = nil
				warn("[SylPhin] Drag error: " .. tostring(err))
			end
		end
	end)

	Connect(S, UserInputService.InputEnded, function(input)
		local drag = S.Drag
		if drag and IsPress(input) and (drag.Input == nil or drag.Input == input) then
			S.Drag = nil
			if drag.End then
				pcall(drag.End, input.Position)
			end
		end
		if input.UserInputType == Keyboard then
			local name = input.KeyCode.Name
			for ctrl in pairs(S.Keybinds) do
				if ctrl.Value == name then
					ctrl._release()
				end
			end
		end
	end)

	Connect(S, UserInputService.InputBegan, function(input, processed)
		local listening = S.Listening
		if listening then
			if input.UserInputType == Keyboard then
				S.Listening = nil
				local key = input.KeyCode
				if key == Enum.KeyCode.Escape or key == Enum.KeyCode.Backspace then
					listening._apply("None")
				else
					listening._apply(key.Name)
				end
				return
			elseif IsPress(input) then
				S.Listening = nil
				listening._cancel()
			end
		end
		if input.UserInputType ~= Keyboard then
			return
		end
		if processed or UserInputService:GetFocusedTextBox() then
			return
		end
		local name = input.KeyCode.Name
		if name == S.ToggleKey then
			S.ToggleUI()
		end
		for ctrl in pairs(S.Keybinds) do
			if ctrl.Value == name then
				ctrl._press()
			end
		end
	end)

	Connect(S, S.Gui:GetPropertyChangedSignal("AbsoluteSize"), function()
		ApplyScale(S)
	end)
end

local function SaveInterface(S)
	FS.WriteJSON(INTERFACE_FILE, {
		Lite = SylPhin.Lite == true,
		Device = S.DeviceOverride,
	})
end

local function AttachWindowMethods(S)
	local win = S.Win

	S.ToggleUI = function()
		SetVisible(S, not S.Visible)
	end

	win.Notify = Method(win, function(opts, content, duration)
		return Toast(S, opts, content, duration)
	end)

	win.AddTab = Method(win, function(opts)
		return CreateTab(S, opts)
	end)

	win.SelectTab = Method(win, function(target)
		for _, tab in ipairs(S.Tabs) do
			if tab == target or tab.Name == target then
				SelectTab(S, tab)
				return tab
			end
		end
		return nil
	end)

	win.SetLanguage = Method(win, function(language)
		win.Language = tostring(language or "English")
		S.LangLabel.Text = IsVietnamese(win.Language) and "VI" or "EN"
		for _, entry in ipairs(S.Translations) do
			Retranslate(S, entry)
		end
		for _, refresh in ipairs(S.Refreshers) do
			pcall(refresh)
		end
	end)

	win.SetDevice = Method(win, function(mode)
		local key = string.lower(tostring(mode or "auto"))
		if key == "weak" or key == "lite" or key == "low" then
			SylPhin.Lite = true
			win.Lite = true
		elseif key == "strong" or key == "high" or key == "normal" then
			SylPhin.Lite = false
			win.Lite = false
		elseif key == "mobile" or key == "phone" or key == "tablet" then
			S.Device = "Mobile"
			S.DeviceOverride = "Mobile"
			ApplyDevice(S)
		elseif key == "pc" or key == "desktop" or key == "computer" then
			S.Device = "PC"
			S.DeviceOverride = "PC"
			ApplyDevice(S)
		else
			S.Device = DetectDevice()
			S.DeviceOverride = nil
			ApplyDevice(S)
		end
		SaveInterface(S)
	end)

	win.SetLite = Method(win, function(state)
		win.SetDevice(state and "Weak" or "Strong")
	end)

	win.Save = Method(win, function(name)
		name = tostring(name or "Default")
		if not FS.Can() then
			return false
		end
		local data = {}
		for flag, ctrl in pairs(win.Flags) do
			if type(ctrl) == "table" and not ctrl.NoSave and ctrl.Value ~= nil then
				data[tostring(flag)] = EncodeValue(ctrl.Value)
			end
		end
		return FS.WriteJSON(S.ConfigFolder .. "/" .. name .. ".json", data)
	end)

	win.Load = Method(win, function(name)
		name = tostring(name or "Default")
		local data = FS.ReadJSON(S.ConfigFolder .. "/" .. name .. ".json")
		if not data then
			return false
		end
		for flag, value in pairs(data) do
			local ctrl = win.Flags[flag]
			if type(ctrl) == "table" and not ctrl.NoSave and type(ctrl.Set) == "function" then
				local ok, err = pcall(ctrl.Set, value)
				if not ok then
					warn("[SylPhin] Load " .. tostring(flag) .. ": " .. tostring(err))
				end
			end
		end
		return true
	end)

	win.Toggle = Method(win, function()
		S.ToggleUI()
	end)
	win.Show = Method(win, function()
		SetVisible(S, true)
	end)
	win.Hide = Method(win, function()
		SetVisible(S, false)
	end)
	win.Minimize = win.Hide
	win.IsVisible = Method(win, function()
		return S.Visible
	end)

	win.Destroy = Method(win, function()
		if S.Destroyed then
			return
		end
		S.Destroyed = true
		S.Drag = nil
		S.Listening = nil
		for _, connection in ipairs(S.Connections) do
			pcall(function()
				local kind = typeof(connection)
				if kind == "RBXScriptConnection" then
					connection:Disconnect()
				elseif kind == "thread" then
					task.cancel(connection)
				elseif kind == "Instance" then
					connection:Destroy()
				elseif type(connection) == "table" and type(connection.Disconnect) == "function" then
					connection:Disconnect()
				elseif type(connection) == "function" then
					connection()
				end
			end)
		end
		table.clear(S.Connections)
		table.clear(S.Keybinds)
		for index, other in ipairs(SylPhin.Windows) do
			if other == win then
				table.remove(SylPhin.Windows, index)
				break
			end
		end
		pcall(function()
			S.Gui:Destroy()
		end)
	end)

	win.Navigation = {
		Frame = S.Sidebar,
		List = S.TabList,
		Tabs = S.Tabs,
		Select = win.SelectTab,
	}
end

-- ============================================================================
-- PUBLIC: CreateWindow
-- ============================================================================
function SylPhin.CreateWindow(first, second)
	local opts = rawequal(first, SylPhin) and second or first
	if type(opts) ~= "table" then
		opts = {}
	end

	local interface = FS.ReadJSON(INTERFACE_FILE) or {}
	if interface.Lite == true then
		SylPhin.Lite = true
	end

	local win = {
		Title = tostring(opts.Title or "SylPhin"),
		SubTitle = tostring(opts.SubTitle or "Blox Fruits"),
		Version = tostring(opts.Version or "v1.0"),
		Flags = {},
		Connections = {},
		Dictionary = {},
		Index = {},
		Language = opts.Language or "English",
		Lite = SylPhin.Lite,
		Visible = true,
		Options = opts,
		Library = SylPhin,
	}

	local S = {
		Win = win,
		Opts = opts,
		Connections = win.Connections,
		Tabs = {},
		Translations = {},
		Refreshers = {},
		Keybinds = {},
		Toasts = {},
		Order = 0,
		TabOrder = 0,
		ToastOrder = 0,
		Visible = true,
		SingleColumn = false,
		BaseScale = 1,
		ConfigFolder = tostring(opts.ConfigFolder or "SylPhin/Configs"),
		ToggleKey = KeyName(opts.ToggleKey or opts.Keybind or Enum.KeyCode.RightControl),
	}
	if interface.Device == "Mobile" or interface.Device == "PC" then
		S.Device = interface.Device
		S.DeviceOverride = interface.Device
	else
		S.Device = DetectDevice()
	end
	if opts.Device == "Mobile" or opts.Device == "PC" then
		S.Device = opts.Device
	end
	S.BaseSize = (S.Device == "Mobile") and MOBILE_SIZE or PC_SIZE
	S.SidebarWidth = (S.Device == "Mobile") and MOBILE_SIDEBAR or PC_SIDEBAR
	win.Tabs = S.Tabs
	win.Device = S.Device

	BuildShell(S)
	BuildTopBar(S)
	BuildSidebar(S)
	BuildContent(S)
	BuildFloat(S)
	BuildDialog(S)
	BuildToasts(S)
	BuildSearch(S)
	AttachWindowMethods(S)
	BindInput(S)
	ApplyDevice(S)

	table.insert(SylPhin.Windows, win)

	S.Scale.Scale = S.BaseScale * 0.94
	Tween(S.Scale, { Scale = S.BaseScale }, 0.25)
	return win
end
SylPhin.new = SylPhin.CreateWindow

SylPhin.Notify = function(first, ...)
	local windowCount = #SylPhin.Windows
	if windowCount == 0 then
		return nil
	end
	local target = SylPhin.Windows[windowCount]
	if rawequal(first, SylPhin) then
		return target.Notify(...)
	end
	return target.Notify(first, ...)
end

SylPhin.SetLite = function(first, second)
	local state = first
	if rawequal(first, SylPhin) then
		state = second
	end
	SylPhin.Lite = state == true
	for _, win in ipairs(SylPhin.Windows) do
		win.Lite = SylPhin.Lite
	end
end

return SylPhin
