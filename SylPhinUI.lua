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
	["Close SylPhin?"] = "Đóng SylPhin?",
	["Every running feature will stop."] = "Mọi tính năng đang chạy sẽ dừng lại.",
	Cancel = "Hủy",
	Close = "Đóng",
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
	table.insert(win._texts, { Label = label, Source = source, Mode = mode })
	label.Text = Translate(win, source, mode)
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
	local title = TextLabel(row, {
		Name = "Title",
		Text = tostring(o.Name or o.Title or ""),
		Size = UDim2.new(1, -rightInset, 0, 18),
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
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
	return title, description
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
	table.insert(section.Rows, { Row = row, Title = row:FindFirstChild("Title") })
	rawset(ctrl, "Row", row)
	rawset(ctrl, "Frame", rawget(ctrl, "Frame") or row)
	rawset(ctrl, "Section", section)
	rawset(ctrl, "SetVisible", Bind(ctrl, function(visible)
		row.Visible = visible ~= false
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
	local _, _ = RowTexts(win, row, o, 54, true)
	Padding(row, 6, 8, 6, 8)
	Corner(row, 8)
	row.BackgroundColor3 = Theme.AccentSoft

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

	local function render(instant)
		local on = ctrl.Value
		local duration = instant and 0 or 0.18
		Tween(row, { BackgroundColor3 = Theme.AccentSoft, BackgroundTransparency = on and 0.55 or 1 }, duration, nil, nil, "row")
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

	ctrl.Set = Bind(ctrl, function(value)
		ctrl.Value = value == true
		render(false)
		track()
		SafeCall(o.Callback, ctrl.Value)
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
		if not ctrl.Value then
			Tween(row, { BackgroundColor3 = Theme.Element, BackgroundTransparency = 0.45 }, 0.15, nil, nil, "row")
		end
	end)
	S.Connect(hit.MouseLeave, function()
		if not ctrl.Value then
			Tween(row, { BackgroundTransparency = 1 }, 0.15, nil, nil, "row")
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
	local title, _ = RowTexts(win, row, o, 22, true)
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
		title.Text = tostring(text)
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

	ctrl.Set = Bind(ctrl, function(value)
		ctrl.Value = snap(value)
		render(false)
		SafeCall(o.Callback, ctrl.Value)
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
					parts[index] = tostring(value)
				end
				text = table.concat(parts, ", ")
			end
		elseif ctrl.Value ~= nil and ctrl.Value ~= "" then
			text = tostring(ctrl.Value)
		end
		valueText.Text = text or Translate(win, "None")
		valueText.TextColor3 = text and Theme.Text or Theme.Muted
		emptyLabel.Text = Translate(win, "No options")
		if search then
			search.PlaceholderText = Translate(win, "Search...")
		end
	end
	table.insert(win._refreshers, display)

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

		local filter = search and string.lower(search.Text) or ""
		visibleCount = 0
		for index, value in ipairs(ctrl.Options) do
			local text = tostring(value)
			if filter == "" or string.find(string.lower(text), filter, 1, true) then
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

	ctrl.Set = Bind(ctrl, function(value)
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
		PlaceholderText = tostring(o.Placeholder or o.PlaceholderText or ""),
		Text = ctrl.Default,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(0, boxY),
		Size = UDim2.new(1, 0, 0, 28),
	}, row) -- direct child of the row (bridge reads Row:FindFirstChildWhichIsA("TextBox"))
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

	ctrl.Set = Bind(ctrl, function(value)
		value = value == nil and "" or tostring(value)
		box.Text = value
		ctrl.Value = value
		SafeCall(o.Callback, value)
	end)
	ctrl.Get = Bind(ctrl, function()
		return ctrl.Value
	end)
	ctrl.SetPlaceholder = Bind(ctrl, function(text)
		box.PlaceholderText = tostring(text or "")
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

	ctrl.Set = Bind(ctrl, function(value)
		ctrl.Value = ToKeyName(value)
		keyButton.Text = ctrl.Value
		keyStroke.Color = Theme.Divider
		SafeCall(o.ChangedCallback or o.OnChanged, ctrl.Value)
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

	ctrl.Set = Bind(ctrl, function(value)
		local color = ToColor(value, ctrl.Value)
		hue, saturation, brightness = color:ToHSV()
		render()
		commit()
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
		Text = tostring(text or ""),
	})
	Padding(row, 2, 8, 2, 8)

	local proxy = { Type = "Label", Label = label, Instance = label }
	proxy.SetText = Bind(proxy, function(value)
		label.Text = tostring(value)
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
			if key == "Value" then
				label.Text = tostring(value)
			elseif key == "Text" then
				label.Text = tostring(value)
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
		Dictionary = {},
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

	S.BeginDrag = function(input, move, finish)
		S.Drag = {
			Input = input,
			Touch = input.UserInputType == Enum.UserInputType.Touch,
			Move = move,
			End = finish,
		}
	end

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
	local logo = Create("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(42, 42),
	}, brand)
	Corner(logo, 12)
	Create("UIGradient", { Color = ColorSequence.new(Theme.Accent, Theme.Accent2), Rotation = 45 }, logo)
	TextLabel(logo, {
		Text = "S",
		Font = Fonts.Bold,
		TextSize = 21,
		TextColor3 = Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
	})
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
		Size = UDim2.new(1, -250, 0, 26),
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
		Size = UDim2.new(1, -250, 0, 16),
		TextTruncate = Enum.TextTruncate.AtEnd,
	})

	local controls = Create("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 6),
		Size = UDim2.fromOffset(250, 34),
	}, header)
	ListLayout(controls, 8, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center)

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
	-- Floating toggle button (draggable)
	--------------------------------------------------------------------------
	local floating = Create("TextButton", {
		Name = "SylPhinToggle",
		Active = true,
		AutoButtonColor = false,
		BackgroundColor3 = Theme.Window,
		BackgroundTransparency = 0.02,
		BorderSizePixel = 0,
		Text = "",
		Position = UDim2.new(0, 24, 0, 90),
		Size = UDim2.fromOffset(50, 50),
	}, gui)
	Corner(floating, 14)
	local floatingStroke = Stroke(floating, Theme.Accent, 1.5, 0.4)
	local floatingInner = Create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(36, 36),
	}, floating)
	Corner(floatingInner, 10)
	Create("UIGradient", { Color = ColorSequence.new(Theme.Accent, Theme.Accent2), Rotation = 45 }, floatingInner)
	TextLabel(floatingInner, {
		Text = "S",
		Font = Fonts.Bold,
		TextSize = 19,
		TextColor3 = Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
	})
	local floatingScale = Create("UIScale", { Scale = 1 }, floating)

	--------------------------------------------------------------------------
	-- Toast holder (bottom-right)
	--------------------------------------------------------------------------
	local toastHolder = Create("Frame", {
		Name = "Toasts",
		AnchorPoint = Vector2.new(1, 1),
		BackgroundTransparency = 1,
		Position = UDim2.new(1, -16, 1, -16),
		Size = UDim2.new(0, 300, 1, -32),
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
		local base = mobile and Vector2.new(700, 420) or S.BaseSize
		local viewport = Viewport()
		local fit = math.min(viewport.X * 0.94 / base.X, viewport.Y * 0.9 / base.Y)
		S.Scale = math.clamp(fit, 0.45, 1)
		S.CurrentBase = base
		if not S.Maximized then
			main.Size = UDim2.fromOffset(base.X, base.Y)
		end
		if win.Visible then
			Tween(uiScale, { Scale = S.Scale }, 0.2, nil, nil, "scale")
		else
			uiScale.Scale = S.Scale
		end
		floatingScale.Scale = mobile and 0.9 or 1
		toastScale.Scale = mobile and 0.85 or 1
		keyChip.Visible = not mobile
		searchFrame.Size = UDim2.fromOffset(mobile and 170 or 220, 32)
		local single = mobile or base.X < 640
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

	--------------------------------------------------------------------------
	-- Visibility / maximize / close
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
	win.Destroy = Bind(win, function()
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
