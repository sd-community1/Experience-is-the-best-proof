--[[
	Nova UI  v1.0.0
	Premium script interface library for Roblox (Luau).
	Single-file, no external dependencies, no exploits / protection bypasses.
	Optional executor functions (gethui, writefile, readfile, request, getcustomasset...)
	are feature-detected; every feature degrades gracefully when they are missing.
]]

local Nova = {
	Version = "1.0.0",
	Animations = true,
	Windows = {},
	Themes = {},
	Theme = {},
	ThemeName = "Dark",
	Accent = Color3.fromRGB(124, 92, 255),
	FontRegular = Enum.Font.Gotham,
	FontMedium = Enum.Font.GothamMedium,
	FontBold = Enum.Font.GothamBold,
	Settings = {},
	_mem = {},
}

--------------------------------------------------------------------------------
-- Services / environment
--------------------------------------------------------------------------------
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local TextService = game:GetService("TextService")
local ContentProvider = game:GetService("ContentProvider")

local env = (typeof(getgenv) == "function" and getgenv()) or _G

-- hot reload: remove a previous instance
if type(env.__NOVA_UI) == "table" and type(env.__NOVA_UI.Destroy) == "function" then
	pcall(env.__NOVA_UI.Destroy, env.__NOVA_UI)
end

--------------------------------------------------------------------------------
-- Compatibility layer (feature detection only)
--------------------------------------------------------------------------------
local function isfn(f)
	return typeof(f) == "function"
end

local Compat = {}
Compat.HasFS = isfn(writefile) and isfn(readfile) and isfn(isfile) and isfn(isfolder) and isfn(makefolder)
Compat.HasDelete = isfn(delfile)
Compat.HasList = isfn(listfiles)
Compat.CustomAsset = (isfn(getcustomasset) and getcustomasset) or (isfn(getsynasset) and getsynasset) or nil
Compat.Request = (isfn(request) and request)
	or (isfn(http_request) and http_request)
	or (typeof(syn) == "table" and isfn(syn.request) and syn.request)
	or (typeof(fluxus) == "table" and isfn(fluxus.request) and fluxus.request)
	or nil
Compat.HasGethui = isfn(gethui)
do
	local ok, inst = pcall(Instance.new, "CanvasGroup")
	Compat.CanvasGroup = ok
	if ok and inst then
		inst:Destroy()
	end
end
Nova.Compat = Compat

local function resolveParent()
	if Compat.HasGethui then
		local ok, h = pcall(gethui)
		if ok and typeof(h) == "Instance" then
			return h
		end
	end
	local ok = pcall(function()
		local t = Instance.new("Folder")
		t.Parent = game:GetService("CoreGui")
		t:Destroy()
	end)
	if ok then
		return game:GetService("CoreGui")
	end
	local lp = Players.LocalPlayer
	if lp then
		local pg = lp:FindFirstChildOfClass("PlayerGui") or lp:WaitForChild("PlayerGui", 5)
		if pg then
			return pg
		end
	end
	return nil
end

local function ensureFolder(path)
	if not Compat.HasFS then
		return false
	end
	local ok = pcall(function()
		if not isfolder(path) then
			makefolder(path)
		end
	end)
	return ok
end

local function ensurePath(path)
	local acc = ""
	for part in string.gmatch(path, "[^/\\]+") do
		acc = (acc == "") and part or (acc .. "/" .. part)
		ensureFolder(acc)
	end
end

--------------------------------------------------------------------------------
-- Helpers
--------------------------------------------------------------------------------
local EaseQuad, EaseQuint, EaseBack, EaseLinear =
	Enum.EasingStyle.Quad, Enum.EasingStyle.Quint, Enum.EasingStyle.Back, Enum.EasingStyle.Linear
local Out, In = Enum.EasingDirection.Out, Enum.EasingDirection.In
local AutoY, AutoXY = Enum.AutomaticSize.Y, Enum.AutomaticSize.XY
local Left, Right, Center = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right, Enum.TextXAlignment.Center

local function new(class, props, children)
	local inst = Instance.new(class)
	if inst:IsA("GuiObject") then
		inst.BorderSizePixel = 0
		if inst:IsA("TextLabel") or inst:IsA("TextBox") or inst:IsA("TextButton") then
			inst.Font = Nova.FontMedium
			inst.TextSize = 13
			inst.BackgroundTransparency = 1
		end
		if inst:IsA("ImageLabel") then
			inst.BackgroundTransparency = 1
		end
		if inst:IsA("TextButton") then
			inst.AutoButtonColor = false
			inst.Text = ""
		end
	end
	local parent
	if props then
		for k, v in pairs(props) do
			if k == "Parent" then
				parent = v
			else
				inst[k] = v
			end
		end
	end
	if children then
		for _, c in ipairs(children) do
			c.Parent = inst
		end
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

local function tween(inst, props, t, style, dir)
	if t == nil then
		t = 0.18
	end
	if not Nova.Animations or t <= 0 then
		for k, v in pairs(props) do
			inst[k] = v
		end
		return nil
	end
	local tw = TweenService:Create(inst, TweenInfo.new(t, style or EaseQuad, dir or Out), props)
	tw:Play()
	return tw
end

local function onDone(tw, fn)
	if not tw then
		fn()
		return
	end
	local c
	c = tw.Completed:Connect(function()
		if c then
			c:Disconnect()
		end
		fn()
	end)
end

local function safe(fn, ...)
	if typeof(fn) ~= "function" then
		return
	end
	local ok, err = pcall(fn, ...)
	if not ok then
		warn("[NovaUI] callback error: " .. tostring(err))
	end
end

local function norm(opts)
	if type(opts) == "string" then
		return { Name = opts }
	end
	return opts or {}
end

local function round(v, decimals)
	local m = 10 ^ (decimals or 0)
	return math.floor(v * m + 0.5) / m
end

local function toHex(c)
	return string.format(
		"#%02X%02X%02X",
		math.floor(c.R * 255 + 0.5),
		math.floor(c.G * 255 + 0.5),
		math.floor(c.B * 255 + 0.5)
	)
end

local function fromHex(s)
	s = tostring(s or ""):gsub("^#", ""):gsub("%s", "")
	if #s == 3 then
		s = s:sub(1, 1):rep(2) .. s:sub(2, 2):rep(2) .. s:sub(3, 3):rep(2)
	end
	if #s ~= 6 or not s:match("^%x+$") then
		return nil
	end
	return Color3.fromRGB(tonumber(s:sub(1, 2), 16), tonumber(s:sub(3, 4), 16), tonumber(s:sub(5, 6), 16))
end

local function measure(text, size, font, width)
	local ok, v = pcall(function()
		return TextService:GetTextSize(text, size, font, Vector2.new(width, 10000))
	end)
	if ok then
		return v
	end
	return Vector2.new(width, math.ceil(#text * size * 0.55 / width + 1) * (size + 2))
end

local function corner(inst, r)
	return new("UICorner", { CornerRadius = UDim.new(0, r), Parent = inst })
end

local function pad(inst, t, r, b, l)
	r = r or t
	b = b or t
	l = l or r
	return new("UIPadding", {
		PaddingTop = UDim.new(0, t),
		PaddingRight = UDim.new(0, r),
		PaddingBottom = UDim.new(0, b),
		PaddingLeft = UDim.new(0, l),
		Parent = inst,
	})
end

local function list(inst, padding, horizontal)
	return new("UIListLayout", {
		Padding = UDim.new(0, padding or 0),
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = horizontal and Enum.FillDirection.Horizontal or Enum.FillDirection.Vertical,
		Parent = inst,
	})
end

--------------------------------------------------------------------------------
-- Themes (live bindings)
--------------------------------------------------------------------------------
Nova.Themes.Dark = {
	Background = Color3.fromRGB(12, 12, 16),
	Surface = Color3.fromRGB(18, 18, 24),
	Surface2 = Color3.fromRGB(25, 25, 33),
	Surface3 = Color3.fromRGB(36, 36, 47),
	Stroke = Color3.fromRGB(42, 42, 56),
	Text = Color3.fromRGB(240, 240, 248),
	SubText = Color3.fromRGB(146, 146, 168),
	OnAccent = Color3.fromRGB(255, 255, 255),
	Success = Color3.fromRGB(74, 222, 128),
	Warning = Color3.fromRGB(251, 191, 36),
	Danger = Color3.fromRGB(248, 81, 89),
}
Nova.Themes.Midnight = {
	Background = Color3.fromRGB(7, 9, 19),
	Surface = Color3.fromRGB(12, 15, 29),
	Surface2 = Color3.fromRGB(18, 22, 41),
	Surface3 = Color3.fromRGB(28, 34, 60),
	Stroke = Color3.fromRGB(36, 44, 78),
	Text = Color3.fromRGB(232, 238, 255),
	SubText = Color3.fromRGB(135, 148, 190),
	OnAccent = Color3.fromRGB(255, 255, 255),
	Success = Color3.fromRGB(74, 222, 128),
	Warning = Color3.fromRGB(251, 191, 36),
	Danger = Color3.fromRGB(248, 81, 89),
}
Nova.Themes.Light = {
	Background = Color3.fromRGB(240, 240, 246),
	Surface = Color3.fromRGB(252, 252, 255),
	Surface2 = Color3.fromRGB(238, 238, 245),
	Surface3 = Color3.fromRGB(224, 224, 235),
	Stroke = Color3.fromRGB(210, 210, 226),
	Text = Color3.fromRGB(24, 24, 32),
	SubText = Color3.fromRGB(104, 104, 124),
	OnAccent = Color3.fromRGB(255, 255, 255),
	Success = Color3.fromRGB(22, 163, 74),
	Warning = Color3.fromRGB(217, 119, 6),
	Danger = Color3.fromRGB(220, 38, 38),
}

local function rebuildTheme()
	local base = Nova.Themes[Nova.ThemeName] or Nova.Themes.Dark
	for k, v in pairs(base) do
		Nova.Theme[k] = v
	end
	Nova.Theme.Accent = Nova.Accent
	Nova.Theme.AccentDark = Nova.Accent:Lerp(Color3.new(0, 0, 0), 0.35)
	Nova.Theme.AccentLight = Nova.Accent:Lerp(Color3.new(1, 1, 1), 0.25)
end
rebuildTheme()

local binds = {}
local function bind(inst, fn)
	local id = {}
	binds[id] = fn
	pcall(fn)
	inst.Destroying:Connect(function()
		binds[id] = nil
	end)
end
local function themed(inst, props)
	bind(inst, function()
		for p, k in pairs(props) do
			inst[p] = Nova.Theme[k]
		end
	end)
end
local function applyTheme()
	for _, fn in pairs(binds) do
		pcall(fn)
	end
end

local function stroke(inst, colorKey, thickness)
	local s = new("UIStroke", {
		Thickness = thickness or 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = inst,
	})
	if type(colorKey) == "string" then
		themed(s, { Color = colorKey })
	elseif colorKey then
		s.Color = colorKey
	end
	return s
end

--------------------------------------------------------------------------------
-- Persistent UI settings
--------------------------------------------------------------------------------
local SETTINGS_DIR, SETTINGS_FILE = "NovaUI", "NovaUI/settings.json"
local saveToken = 0
local function queueSave()
	saveToken = saveToken + 1
	local my = saveToken
	task.delay(0.6, function()
		if my == saveToken then
			Nova:SaveSettings()
		end
	end)
end

function Nova:SaveSettings()
	local data = {
		Theme = Nova.ThemeName,
		Accent = toHex(Nova.Accent),
		Animations = Nova.Animations,
		ToggleKey = Nova.Settings.ToggleKey,
	}
	env.__NOVA_SETTINGS = data
	if Compat.HasFS then
		pcall(function()
			ensureFolder(SETTINGS_DIR)
			writefile(SETTINGS_FILE, HttpService:JSONEncode(data))
		end)
	end
	return true
end

function Nova:LoadSettings()
	local data
	if Compat.HasFS then
		pcall(function()
			if isfile(SETTINGS_FILE) then
				data = HttpService:JSONDecode(readfile(SETTINGS_FILE))
			end
		end)
	end
	data = data or env.__NOVA_SETTINGS
	if type(data) ~= "table" then
		return false
	end
	if type(data.Theme) == "string" and Nova.Themes[data.Theme] then
		Nova.ThemeName = data.Theme
	end
	local acc = data.Accent and fromHex(data.Accent)
	if acc then
		Nova.Accent = acc
	end
	if type(data.Animations) == "boolean" then
		Nova.Animations = data.Animations
	end
	if type(data.ToggleKey) == "string" then
		Nova.Settings.ToggleKey = data.ToggleKey
	end
	rebuildTheme()
	applyTheme()
	return true
end

function Nova:SetTheme(name, silent)
	if not Nova.Themes[name] then
		return false
	end
	Nova.ThemeName = name
	rebuildTheme()
	applyTheme()
	if not silent then
		queueSave()
	end
	return true
end

function Nova:SetAccent(color, silent)
	if typeof(color) ~= "Color3" then
		return false
	end
	Nova.Accent = color
	rebuildTheme()
	applyTheme()
	if not silent then
		queueSave()
	end
	return true
end

function Nova:SetAnimations(enabled)
	Nova.Animations = enabled and true or false
	queueSave()
end

function Nova:RegisterTheme(name, tbl)
	local t = {}
	for k, v in pairs(Nova.Themes.Dark) do
		t[k] = v
	end
	for k, v in pairs(tbl or {}) do
		t[k] = v
	end
	Nova.Themes[name] = t
end

function Nova:GetThemes()
	local names = {}
	for k in pairs(Nova.Themes) do
		table.insert(names, k)
	end
	table.sort(names)
	return names
end

--------------------------------------------------------------------------------
-- Global state, GUI root, pointer helpers
--------------------------------------------------------------------------------
local State = { Conns = {}, Popup = nil }
local function track(c)
	table.insert(State.Conns, c)
	return c
end

local function viewport()
	local gui = State.Gui
	if gui and gui.AbsoluteSize.X > 0 then
		return gui.AbsoluteSize
	end
	local cam = workspace.CurrentCamera
	return cam and cam.ViewportSize or Vector2.new(1280, 720)
end

-- With IgnoreGuiInset = true, GUI space equals GetMouseLocation / touch Position space.
local function pointerOf(input)
	if input and input.UserInputType == Enum.UserInputType.Touch then
		return Vector2.new(input.Position.X, input.Position.Y)
	end
	return UserInputService:GetMouseLocation()
end

local function inside(gui, p)
	local pos, size = gui.AbsolutePosition, gui.AbsoluteSize
	return p.X >= pos.X and p.X <= pos.X + size.X and p.Y >= pos.Y and p.Y <= pos.Y + size.Y
end

local function isPress(input)
	local t = input.UserInputType
	return t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch
end

-- generic drag helper: callbacks.onStart(p), onMove(p, delta), onEnd(delta), canStart()
local function dragger(handle, cb)
	handle.InputBegan:Connect(function(input)
		if not isPress(input) then
			return
		end
		if cb.canStart and not cb.canStart() then
			return
		end
		local startPtr = pointerOf(input)
		local t = input.UserInputType
		local moveC, endC
		local function cur()
			return pointerOf(input)
		end
		if cb.onStart then
			cb.onStart(startPtr)
		end
		moveC = UserInputService.InputChanged:Connect(function(i)
			if i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch then
				local p = cur()
				cb.onMove(p, p - startPtr)
			end
		end)
		endC = UserInputService.InputEnded:Connect(function(i)
			if i.UserInputType == t then
				moveC:Disconnect()
				endC:Disconnect()
				if cb.onEnd then
					cb.onEnd(cur() - startPtr)
				end
			end
		end)
	end)
end

--------------------------------------------------------------------------------
-- Popups (dropdown / color picker), tooltips
--------------------------------------------------------------------------------
local function closePopup(instant)
	local p = State.Popup
	if not p then
		return
	end
	State.Popup = nil
	if p.OnClose then
		pcall(p.OnClose)
	end
	local f = p.Frame
	if instant or not Nova.Animations then
		f:Destroy()
		return
	end
	local tw = tween(f, { Size = UDim2.fromOffset(p.Size.X, 0) }, 0.12, EaseQuad, In)
	onDone(tw, function()
		f:Destroy()
	end)
end

local function openPopup(owner, anchor, size, alignRight, onClose)
	closePopup(true)
	local vp = viewport()
	local ap, asz = anchor.AbsolutePosition, anchor.AbsoluteSize
	local x = alignRight and (ap.X + asz.X - size.X) or ap.X
	x = math.clamp(x, 8, math.max(8, vp.X - size.X - 8))
	local y = ap.Y + asz.Y + 4
	if y + size.Y > vp.Y - 8 then
		local above = ap.Y - size.Y - 4
		y = (above >= 8) and above or math.max(8, vp.Y - size.Y - 8)
	end
	local frame = new("Frame", {
		Name = "Popup",
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(size.X, 0),
		ClipsDescendants = true,
		Active = true,
		ZIndex = 10,
		Parent = State.Overlay,
	})
	themed(frame, { BackgroundColor3 = "Surface" })
	corner(frame, 8)
	stroke(frame, "Stroke")
	tween(frame, { Size = UDim2.fromOffset(size.X, size.Y) }, 0.16, EaseQuint, Out)
	State.Popup = { Owner = owner, Anchor = anchor, Frame = frame, Size = size, OnClose = onClose }
	return frame
end

local function showTip(text)
	local tip = State.Tip
	if not tip then
		return
	end
	tip.Label.Text = text
	local p = UserInputService:GetMouseLocation()
	local vp = viewport()
	local ax = p.X > vp.X * 0.6 and 1 or 0
	local ay = p.Y > vp.Y * 0.7 and 1 or 0
	tip.Frame.AnchorPoint = Vector2.new(ax, ay)
	tip.Frame.Position = UDim2.fromOffset(p.X + (ax == 1 and -8 or 14), p.Y + (ay == 1 and -8 or 18))
	tip.Frame.Visible = true
end

local function hideTip()
	if State.Tip then
		State.Tip.Frame.Visible = false
	end
end

local function attachTooltip(gui, getText)
	local token = 0
	gui.MouseEnter:Connect(function()
		token = token + 1
		local my = token
		task.delay(0.45, function()
			if my == token then
				local t = getText()
				if t and t ~= "" then
					showTip(t)
				end
			end
		end)
	end)
	gui.MouseLeave:Connect(function()
		token = token + 1
		hideTip()
	end)
end

local function ensureGui()
	if State.Gui and State.Gui.Parent then
		return
	end
	local parent = resolveParent()
	if not parent then
		error("[NovaUI] could not find a valid parent for the interface")
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "NovaUI"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 999
	gui.Parent = parent
	State.Gui = gui

	local overlay = new("Frame", {
		Name = "Overlay",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 50,
		Parent = gui,
	})
	State.Overlay = overlay

	-- notifications
	State.NotifWidth = math.min(300, viewport().X - 32)
	local holder = new("Frame", {
		Name = "Notifications",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -16, 1, -16),
		Size = UDim2.new(0, State.NotifWidth, 1, -32),
		ZIndex = 1,
		Parent = overlay,
	})
	new("UIListLayout", {
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		Parent = holder,
	})
	State.Notifs = holder

	-- tooltip
	local tipFrame = new("Frame", {
		Name = "Tooltip",
		AutomaticSize = AutoXY,
		Size = UDim2.fromOffset(0, 0),
		Visible = false,
		ZIndex = 100,
		Parent = overlay,
	})
	themed(tipFrame, { BackgroundColor3 = "Surface3" })
	corner(tipFrame, 6)
	stroke(tipFrame, "Stroke")
	pad(tipFrame, 6, 10, 6, 10)
	local tipLabel = new("TextLabel", {
		AutomaticSize = AutoXY,
		Size = UDim2.fromOffset(0, 0),
		TextWrapped = true,
		TextSize = 12,
		TextXAlignment = Left,
		Font = Nova.FontRegular,
		Parent = tipFrame,
	})
	new("UISizeConstraint", { MaxSize = Vector2.new(240, math.huge), Parent = tipLabel })
	themed(tipLabel, { TextColor3 = "Text" })
	State.Tip = { Frame = tipFrame, Label = tipLabel }

	-- close popup on outside click
	track(UserInputService.InputBegan:Connect(function(input)
		local p = State.Popup
		if not p or not isPress(input) then
			return
		end
		local pt = pointerOf(input)
		local fp = p.Frame.AbsolutePosition
		local inFrame = pt.X >= fp.X and pt.X <= fp.X + p.Size.X and pt.Y >= fp.Y and pt.Y <= fp.Y + p.Size.Y
		if not inFrame and not inside(p.Anchor, pt) then
			closePopup()
		end
	end))
end

--------------------------------------------------------------------------------
-- Notifications / Toast
--------------------------------------------------------------------------------
local notifOrder = 0
function Nova:Notify(cfg)
	ensureGui()
	cfg = type(cfg) == "string" and { Description = cfg } or (cfg or {})
	local title = cfg.Title or "Nova UI"
	local desc = cfg.Description or cfg.Content or ""
	local dur = tonumber(cfg.Duration) or 4
	local kind = cfg.Type or "Info"
	local T = Nova.Theme
	local color = (kind == "Success" and T.Success)
		or (kind == "Warning" and T.Warning)
		or (kind == "Error" and T.Danger)
		or Nova.Accent

	local width = State.NotifWidth
	local textW = width - 36
	local descH = desc ~= "" and measure(desc, 12, Nova.FontRegular, textW).Y or 0
	local height = 10 + 16 + (desc ~= "" and (4 + descH) or 0) + 14 + 3

	notifOrder = notifOrder + 1
	local holder = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(0, width, 0, height),
		LayoutOrder = notifOrder,
		ClipsDescendants = true,
		Parent = State.Notifs,
	})
	local card = new("Frame", {
		Size = UDim2.fromScale(1, 1),
		Position = UDim2.new(0, width + 30, 0, 0),
		ClipsDescendants = true,
		Parent = holder,
	})
	themed(card, { BackgroundColor3 = "Surface2" })
	corner(card, 10)
	stroke(card, "Stroke")
	local strip = new("Frame", {
		Size = UDim2.new(0, 3, 1, -20),
		Position = UDim2.new(0, 10, 0, 10),
		BackgroundColor3 = color,
		Parent = card,
	})
	corner(strip, 2)
	local tl = new("TextLabel", {
		Text = title,
		Font = Nova.FontBold,
		TextSize = 13,
		TextXAlignment = Left,
		Position = UDim2.new(0, 24, 0, 10),
		Size = UDim2.new(1, -36, 0, 16),
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = card,
	})
	themed(tl, { TextColor3 = "Text" })
	if desc ~= "" then
		local dl = new("TextLabel", {
			Text = desc,
			Font = Nova.FontRegular,
			TextSize = 12,
			TextWrapped = true,
			TextXAlignment = Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			Position = UDim2.new(0, 24, 0, 30),
			Size = UDim2.new(1, -36, 0, descH),
			Parent = card,
		})
		themed(dl, { TextColor3 = "SubText" })
	end
	local bar = new("Frame", {
		Position = UDim2.new(0, 0, 1, -3),
		Size = UDim2.new(1, 0, 0, 3),
		BackgroundColor3 = color,
		BackgroundTransparency = 0.35,
		Parent = card,
	})

	local closed = false
	local function close()
		if closed then
			return
		end
		closed = true
		local tw = tween(card, { Position = UDim2.new(0, width + 30, 0, 0) }, 0.22, EaseQuad, In)
		onDone(tw, function()
			local tw2 = tween(holder, { Size = UDim2.new(0, width, 0, 0) }, 0.15)
			onDone(tw2, function()
				holder:Destroy()
			end)
		end)
	end
	card.InputBegan:Connect(function(input)
		if isPress(input) then
			close()
		end
	end)
	tween(card, { Position = UDim2.new(0, 0, 0, 0) }, 0.3, EaseQuint, Out)
	if dur > 0 then
		if Nova.Animations then
			TweenService:Create(bar, TweenInfo.new(dur, EaseLinear), { Size = UDim2.new(0, 0, 0, 3) }):Play()
		end
		task.delay(dur, close)
	end
	return { Close = close }
end

function Nova:Toast(text, duration)
	ensureGui()
	duration = tonumber(duration) or 2.5
	if State.Toast then
		State.Toast:Destroy()
		State.Toast = nil
	end
	local T = Nova.Theme
	local f = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 62),
		AutomaticSize = AutoXY,
		Size = UDim2.fromOffset(0, 0),
		BackgroundColor3 = T.Surface3,
		BackgroundTransparency = 1,
		ZIndex = 40,
		Parent = State.Overlay,
	})
	corner(f, 999)
	pad(f, 9, 18, 9, 18)
	local st = stroke(f, T.Stroke, 1)
	st.Transparency = 1
	local lbl = new("TextLabel", {
		AutomaticSize = AutoXY,
		Size = UDim2.fromOffset(0, 0),
		Text = tostring(text),
		TextColor3 = T.Text,
		TextTransparency = 1,
		Parent = f,
	})
	State.Toast = f
	tween(f, { BackgroundTransparency = 0.05, Position = UDim2.new(0.5, 0, 0, 48) }, 0.22, EaseQuint, Out)
	tween(st, { Transparency = 0 }, 0.22)
	tween(lbl, { TextTransparency = 0 }, 0.22)
	task.delay(duration, function()
		if State.Toast ~= f then
			return
		end
		tween(f, { BackgroundTransparency = 1 }, 0.25)
		tween(st, { Transparency = 1 }, 0.25)
		local tw = tween(lbl, { TextTransparency = 1 }, 0.25)
		onDone(tw, function()
			if State.Toast == f then
				State.Toast = nil
			end
			f:Destroy()
		end)
	end)
end

--------------------------------------------------------------------------------
-- Drawn icons (no font / asset dependency)
--------------------------------------------------------------------------------
local function chevron(parent, size, colorKey)
	local c = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(size, size), Parent = parent })
	local function arm(dx, rot)
		local f = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, dx, 0.5, 0),
			Size = UDim2.fromOffset(size * 0.6, 2),
			Rotation = rot,
			Parent = c,
		})
		corner(f, 1)
		themed(f, { BackgroundColor3 = colorKey or "SubText" })
	end
	arm(-size * 0.2, 45)
	arm(size * 0.2, -45)
	return c
end

local Icons = {
	home = "⌂", settings = "⚙", user = "☺", star = "★", list = "☰", info = "ℹ",
	play = "▶", bolt = "⚡", music = "♪", edit = "✎", flag = "⚑", heart = "♥",
	search = "⌕", palette = "✦", cloud = "☁", mail = "✉",
}
Nova.Icons = Icons

--------------------------------------------------------------------------------
-- Item base class
--------------------------------------------------------------------------------
local ItemBase = {}
ItemBase.__index = ItemBase

function ItemBase:SetName(t)
	self.Name = t
	if self._name then
		self._name.Text = tostring(t)
	end
end
function ItemBase:SetDescription(t)
	self.Description = t
	if self._desc then
		self._desc.Text = t or ""
		self._desc.Visible = t ~= nil and t ~= ""
	end
end
function ItemBase:SetTooltip(t)
	self.Tooltip = t
end
function ItemBase:_refreshVisible()
	self.Frame.Visible = self._visible and not self._searchHidden
end
function ItemBase:SetVisible(b)
	self._visible = b ~= false
	self:_refreshVisible()
end
function ItemBase:SetDisabled(b)
	self.Disabled = b and true or false
	local a = self.Disabled and 0.55 or 0
	if self._name then
		self._name.TextTransparency = a
	end
	if self._desc then
		self._desc.TextTransparency = a
	end
	if self._render then
		self:_render(true)
	end
end
function ItemBase:Destroy()
	if self._onDestroy then
		pcall(self._onDestroy)
	end
	if self.Flag and self.Window.Flags[self.Flag] == self then
		self.Window.Flags[self.Flag] = nil
	end
	for i, v in ipairs(self.Section.Items) do
		if v == self then
			table.remove(self.Section.Items, i)
			break
		end
	end
	self.Frame:Destroy()
end

local function buildItem(section, kind, opts, cfg)
	cfg = cfg or {}
	local obj = setmetatable({
		Type = kind,
		Section = section,
		Window = section.Window,
		Name = opts.Name or opts.Text or "",
		Description = opts.Description,
		Tooltip = opts.Tooltip,
		Flag = opts.Flag,
		Callback = opts.Callback,
		Disabled = opts.Disabled and true or false,
		_visible = true,
		_searchHidden = false,
	}, ItemBase)
	section._order = section._order + 1
	local item = new("Frame", {
		Name = kind,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = AutoY,
		LayoutOrder = section._order,
		BackgroundTransparency = cfg.plain and 1 or 0,
		Parent = section.Body,
	})
	obj.Frame = item
	obj._bgKey = cfg.bgKey or "Surface2"
	if not cfg.plain then
		themed(item, { BackgroundColor3 = obj._bgKey })
		corner(item, 8)
		stroke(item, "Stroke")
		new("UISizeConstraint", { MinSize = Vector2.new(0, cfg.minHeight or 38), Parent = item })
	end
	local rightW = cfg.rightW
	local inner = new("Frame", {
		Name = "Inner",
		BackgroundTransparency = 1,
		AutomaticSize = AutoY,
		Size = UDim2.new(1, rightW and -(rightW + 20) or 0, 0, 0),
		Parent = item,
	})
	if cfg.plain then
		pad(inner, 2, 4, 2, 4)
	else
		pad(inner, 10, rightW and 0 or 12, 10, 12)
	end
	list(inner, 4)
	local textPad = cfg.textPad or 0
	obj._name = new("TextLabel", {
		Name = "Name",
		LayoutOrder = 1,
		Size = UDim2.new(1, -textPad, 0, 0),
		AutomaticSize = AutoY,
		Text = tostring(obj.Name),
		TextWrapped = true,
		TextXAlignment = Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = inner,
	})
	obj._fixedColor = cfg.fixedColor
	bind(obj._name, function()
		obj._name.TextColor3 = obj._fixedColor or Nova.Theme[cfg.nameColorKey or "Text"]
	end)
	obj._desc = new("TextLabel", {
		Name = "Desc",
		LayoutOrder = 2,
		Size = UDim2.new(1, -textPad, 0, 0),
		AutomaticSize = AutoY,
		Text = opts.Description or "",
		Font = Nova.FontRegular,
		TextSize = 12,
		TextWrapped = true,
		TextXAlignment = Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Visible = opts.Description ~= nil and opts.Description ~= "",
		Parent = inner,
	})
	themed(obj._desc, { TextColor3 = cfg.descColorKey or "SubText" })
	if cfg.noName then
		obj._name.Visible = false
	end
	return obj, inner
end

local function addHit(obj)
	local hit = new("TextButton", { Name = "Hit", Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = obj.Frame })
	obj.Hit = hit
	return hit
end

local function hoverable(obj, hit)
	hit.MouseEnter:Connect(function()
		if not obj.Disabled then
			tween(obj.Frame, { BackgroundColor3 = Nova.Theme.Surface3 }, 0.12)
		end
	end)
	hit.MouseLeave:Connect(function()
		tween(obj.Frame, { BackgroundColor3 = Nova.Theme[obj._bgKey] }, 0.12)
	end)
end

local function register(obj)
	table.insert(obj.Section.Items, obj)
	if obj.Flag then
		obj.Window.Flags[obj.Flag] = obj
	end
	attachTooltip(obj.Hit or obj.Frame, function()
		return obj.Tooltip
	end)
	if obj.Disabled then
		obj:SetDisabled(true)
	end
	return obj
end

local function rightWidget(obj, w, h)
	return new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 9),
		Size = UDim2.fromOffset(w, h or 20),
		Parent = obj.Frame,
	})
end

--------------------------------------------------------------------------------
-- Section
--------------------------------------------------------------------------------
local Section = {}
Section.__index = Section

function Section:SetName(t)
	self.Name = t
	self.Header.Text = string.upper(tostring(t))
	self.Header.Visible = t ~= nil and t ~= ""
end
function Section:Clear()
	for i = #self.Items, 1, -1 do
		self.Items[i]:Destroy()
	end
end
function Section:Destroy()
	self:Clear()
	for i, s in ipairs(self.Tab.Sections) do
		if s == self then
			table.remove(self.Tab.Sections, i)
			break
		end
	end
	self.Frame:Destroy()
end

-- Button -----------------------------------------------------------------------
function Section:CreateButton(opts)
	opts = norm(opts)
	local style = opts.Style or "Primary"
	local keys = {
		Primary = { "Surface3", "Text" },
		Secondary = { "Surface2", "Text" },
		Accent = { "Accent", "OnAccent" },
		Danger = { "Danger", "OnAccent" },
	}
	local k = keys[style] or keys.Primary
	local obj = buildItem(self, "Button", opts, {
		rightW = 18,
		bgKey = k[1],
		nameColorKey = k[2],
		descColorKey = (k[2] == "OnAccent") and "OnAccent" or "SubText",
	})
	local arrow = rightWidget(obj, 18, 20)
	local chev = chevron(arrow, 12, k[2])
	chev.AnchorPoint = Vector2.new(0.5, 0.5)
	chev.Position = UDim2.fromScale(0.5, 0.5)
	chev.Rotation = -90

	local hit = addHit(obj)
	local scale = new("UIScale", { Parent = obj.Frame })
	local function base()
		return Nova.Theme[k[1]]
	end
	hit.MouseEnter:Connect(function()
		if not obj.Disabled then
			tween(obj.Frame, { BackgroundColor3 = base():Lerp(Color3.new(1, 1, 1), 0.07) }, 0.12)
		end
	end)
	hit.MouseButton1Down:Connect(function()
		if obj.Disabled then
			return
		end
		tween(scale, { Scale = 0.985 }, 0.08)
		tween(obj.Frame, { BackgroundColor3 = base():Lerp(Color3.new(0, 0, 0), 0.2) }, 0.08)
	end)
	local function release()
		tween(scale, { Scale = 1 }, 0.12)
		tween(obj.Frame, { BackgroundColor3 = base() }, 0.12)
	end
	hit.MouseButton1Up:Connect(release)
	hit.MouseLeave:Connect(release)
	function obj:Fire()
		if not self.Disabled then
			safe(self.Callback)
		end
	end
	hit.Activated:Connect(function()
		obj:Fire()
	end)
	obj.SetText = obj.SetName
	return register(obj)
end

-- Toggle -----------------------------------------------------------------------
function Section:CreateToggle(opts)
	opts = norm(opts)
	local obj = buildItem(self, "Toggle", opts, { rightW = 40 })
	obj.Value = opts.Default and true or false
	obj.Default = obj.Value
	local track = rightWidget(obj, 40, 20)
	track.BackgroundTransparency = 0
	corner(track, 10)
	local knob = new("Frame", {
		Size = UDim2.fromOffset(14, 14),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 3, 0.5, 0),
		Parent = track,
	})
	corner(knob, 7)
	function obj:_render(instant)
		local on = self.Value
		local t = instant and 0 or 0.16
		tween(track, { BackgroundColor3 = on and Nova.Theme.Accent or Nova.Theme.Surface3 }, t)
		tween(knob, {
			Position = on and UDim2.new(1, -17, 0.5, 0) or UDim2.new(0, 3, 0.5, 0),
			BackgroundColor3 = on and Nova.Theme.OnAccent or Nova.Theme.SubText,
		}, t)
		track.BackgroundTransparency = self.Disabled and 0.5 or 0
	end
	bind(track, function()
		obj:_render(true)
	end)
	function obj:Set(v, silent)
		v = v and true or false
		if self.Value == v then
			return
		end
		self.Value = v
		self:_render()
		if not silent then
			safe(self.Callback, v)
		end
	end
	function obj:Get()
		return self.Value
	end
	function obj:Toggle()
		self:Set(not self.Value)
	end
	function obj:_serialize()
		return self.Value
	end
	function obj:_deserialize(v)
		self:Set(v == true)
	end
	local hit = addHit(obj)
	hoverable(obj, hit)
	hit.Activated:Connect(function()
		if not obj.Disabled then
			obj:Toggle()
		end
	end)
	return register(obj)
end

-- Slider -----------------------------------------------------------------------
function Section:CreateSlider(opts)
	opts = norm(opts)
	local min, max = tonumber(opts.Min) or 0, tonumber(opts.Max) or 100
	if max <= min then
		max = min + 1
	end
	local def = math.clamp(tonumber(opts.Default) or min, min, max)
	local function isInt(n)
		return n % 1 == 0
	end
	local inc = tonumber(opts.Increment) or ((isInt(min) and isInt(max) and isInt(def)) and 1 or 0.01)
	if inc <= 0 then
		inc = 1
	end
	local decimals, x = 0, inc
	while x % 1 ~= 0 and decimals < 6 do
		x = x * 10
		decimals = decimals + 1
	end
	local suffix = opts.Suffix and (" " .. opts.Suffix) or ""

	local obj, inner = buildItem(self, "Slider", opts, { textPad = 70 })
	local function snap(v)
		v = math.floor((v - min) / inc + 0.5) * inc + min
		return math.clamp(round(v, decimals), min, max)
	end
	obj.Value = snap(def)
	obj.Default = obj.Value
	obj.Min, obj.Max = min, max

	local valueLabel = new("TextLabel", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 10),
		Size = UDim2.fromOffset(66, 16),
		TextXAlignment = Right,
		Font = Nova.FontBold,
		Parent = obj.Frame,
	})
	themed(valueLabel, { TextColor3 = "Accent" })
	local area = new("TextButton", { LayoutOrder = 3, Size = UDim2.new(1, 0, 0, 20), Parent = inner })
	local trackF = new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.new(1, 0, 0, 6),
		Parent = area,
	})
	corner(trackF, 3)
	themed(trackF, { BackgroundColor3 = "Surface3" })
	local fill = new("Frame", { Size = UDim2.new(0, 0, 1, 0), Parent = trackF })
	corner(fill, 3)
	themed(fill, { BackgroundColor3 = "Accent" })
	local knob = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(14, 14),
		Position = UDim2.new(0, 0, 0.5, 0),
		Parent = area,
	})
	corner(knob, 7)
	themed(knob, { BackgroundColor3 = "Text" })

	local function visuals(animated)
		local rel = (obj.Value - min) / (max - min)
		local t = animated and 0.12 or 0
		tween(fill, { Size = UDim2.new(rel, 0, 1, 0) }, t)
		tween(knob, { Position = UDim2.new(rel, 0, 0.5, 0) }, t)
		valueLabel.Text = string.format("%." .. decimals .. "f", obj.Value) .. suffix
	end
	visuals(false)
	function obj:_render()
		visuals(false)
	end
	function obj:Set(v, silent, animated)
		v = snap(tonumber(v) or self.Value)
		if v == self.Value then
			return
		end
		self.Value = v
		visuals(animated ~= false)
		if not silent then
			safe(self.Callback, v)
		end
	end
	function obj:Get()
		return self.Value
	end
	function obj:_serialize()
		return self.Value
	end
	function obj:_deserialize(v)
		self:Set(v)
	end
	local function fromPointer(p)
		local rel = math.clamp((p.X - trackF.AbsolutePosition.X) / math.max(1, trackF.AbsoluteSize.X), 0, 1)
		local v = snap(min + (max - min) * rel)
		if v ~= obj.Value then
			obj.Value = v
			visuals(false)
			safe(obj.Callback, v)
		end
	end
	dragger(area, {
		canStart = function()
			return not obj.Disabled
		end,
		onStart = function(p)
			tween(knob, { Size = UDim2.fromOffset(17, 17) }, 0.1)
			fromPointer(p)
		end,
		onMove = function(p)
			fromPointer(p)
		end,
		onEnd = function()
			tween(knob, { Size = UDim2.fromOffset(14, 14) }, 0.1)
		end,
	})
	return register(obj)
end

-- Dropdown ---------------------------------------------------------------------
function Section:CreateDropdown(opts)
	opts = norm(opts)
	local multi = opts.Multi and true or false
	local obj = buildItem(self, "Dropdown", opts, { rightW = 140 })
	obj.Options = {}
	for _, o in ipairs(opts.Options or {}) do
		table.insert(obj.Options, tostring(o))
	end
	obj.Placeholder = opts.Placeholder or "Select..."
	obj.Multi = multi
	obj.Value = multi and {} or nil

	local widget = rightWidget(obj, 140, 20)
	local valueLabel = new("TextLabel", {
		Size = UDim2.new(1, -18, 1, 0),
		TextXAlignment = Right,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Font = Nova.FontRegular,
		TextSize = 12,
		Parent = widget,
	})
	local arrow = chevron(widget, 10, "SubText")
	arrow.AnchorPoint = Vector2.new(1, 0.5)
	arrow.Position = UDim2.new(1, 0, 0.5, 0)

	local function has(v)
		return table.find(obj.Options, v) ~= nil
	end
	local function display()
		local txt, col
		if multi then
			local n = #obj.Value
			if n == 0 then
				txt, col = obj.Placeholder, "SubText"
			elseif n <= 2 then
				txt, col = table.concat(obj.Value, ", "), "Accent"
			else
				txt, col = n .. " selected", "Accent"
			end
		else
			if obj.Value then
				txt, col = obj.Value, "Accent"
			else
				txt, col = obj.Placeholder, "SubText"
			end
		end
		valueLabel.Text = txt
		valueLabel.TextColor3 = Nova.Theme[col]
	end
	bind(valueLabel, display)

	local function copyValue()
		if multi then
			return table.clone(obj.Value)
		end
		return obj.Value
	end

	function obj:Set(v, silent)
		if multi then
			local sel = {}
			local lookup = {}
			if type(v) == "table" then
				for _, x in ipairs(v) do
					lookup[tostring(x)] = true
				end
			elseif v ~= nil then
				lookup[tostring(v)] = true
			end
			for _, o in ipairs(self.Options) do
				if lookup[o] then
					table.insert(sel, o)
				end
			end
			self.Value = sel
		else
			if v ~= nil and not has(tostring(v)) then
				return
			end
			self.Value = v ~= nil and tostring(v) or nil
		end
		display()
		if self._refreshRows then
			self._refreshRows()
		end
		if not silent then
			safe(self.Callback, copyValue())
		end
	end
	function obj:Get()
		return copyValue()
	end
	function obj:Refresh(options, keep)
		local old = copyValue()
		self.Options = {}
		for _, o in ipairs(options or {}) do
			table.insert(self.Options, tostring(o))
		end
		if keep then
			self:Set(old, true)
		else
			self.Value = multi and {} or nil
			display()
		end
	end
	function obj:AddOption(o)
		table.insert(self.Options, tostring(o))
	end
	function obj:RemoveOption(o)
		local i = table.find(self.Options, tostring(o))
		if i then
			table.remove(self.Options, i)
			if multi then
				self:Set(self.Value, true)
			elseif self.Value == tostring(o) then
				self.Value = nil
				display()
			end
		end
	end
	function obj:_serialize()
		return copyValue()
	end
	function obj:_deserialize(v)
		self:Set(v)
	end

	local function open()
		local count = #obj.Options
		local w = math.max(obj.Frame.AbsoluteSize.X, 150)
		local h = math.min(count * 30 + 8, 196)
		if count == 0 then
			h = 36
		end
		local frame = openPopup(obj, obj.Frame, Vector2.new(w, h), false, function()
			obj._refreshRows = nil
			tween(arrow, { Rotation = 0 }, 0.15)
		end)
		tween(arrow, { Rotation = 180 }, 0.15)
		local sc = new("ScrollingFrame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ScrollBarThickness = 3,
			AutomaticCanvasSize = AutoY,
			CanvasSize = UDim2.new(),
			BorderSizePixel = 0,
			Parent = frame,
		})
		pad(sc, 4, 4, 4, 4)
		list(sc, 2)
		if count == 0 then
			local e = new("TextLabel", { Size = UDim2.new(1, 0, 0, 28), Text = "No options", Parent = sc })
			themed(e, { TextColor3 = "SubText" })
		end
		local rows = {}
		local function isSel(o)
			if multi then
				return table.find(obj.Value, o) ~= nil
			end
			return obj.Value == o
		end
		local function paint()
			for o, r in pairs(rows) do
				local s = isSel(o)
				r.label.TextColor3 = s and Nova.Theme.Accent or Nova.Theme.Text
				r.dot.Visible = s
			end
		end
		for i, o in ipairs(obj.Options) do
			local b = new("TextButton", {
				LayoutOrder = i,
				Size = UDim2.new(1, 0, 0, 28),
				BackgroundTransparency = 1,
				Parent = sc,
			})
			corner(b, 6)
			themed(b, { BackgroundColor3 = "Surface3" })
			local lb = new("TextLabel", {
				Position = UDim2.fromOffset(10, 0),
				Size = UDim2.new(1, -30, 1, 0),
				Text = o,
				TextXAlignment = Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Parent = b,
			})
			local dot = new("Frame", {
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -10, 0.5, 0),
				Size = UDim2.fromOffset(6, 6),
				Parent = b,
			})
			corner(dot, 3)
			themed(dot, { BackgroundColor3 = "Accent" })
			rows[o] = { label = lb, dot = dot }
			b.MouseEnter:Connect(function()
				tween(b, { BackgroundTransparency = 0 }, 0.1)
			end)
			b.MouseLeave:Connect(function()
				tween(b, { BackgroundTransparency = 1 }, 0.1)
			end)
			b.Activated:Connect(function()
				if multi then
					local cur = table.clone(obj.Value)
					local idx = table.find(cur, o)
					if idx then
						table.remove(cur, idx)
					else
						table.insert(cur, o)
					end
					obj:Set(cur)
				else
					obj:Set(o)
					closePopup()
				end
			end)
		end
		obj._refreshRows = paint
		paint()
	end

	local hit = addHit(obj)
	hoverable(obj, hit)
	hit.Activated:Connect(function()
		if obj.Disabled then
			return
		end
		if State.Popup and State.Popup.Owner == obj then
			closePopup()
		else
			open()
		end
	end)
	if opts.Default ~= nil then
		obj:Set(opts.Default, true)
	else
		display()
	end
	obj.Default = copyValue()
	return register(obj)
end

-- Textbox ----------------------------------------------------------------------
function Section:CreateTextbox(opts)
	opts = norm(opts)
	local numeric = opts.Numeric and true or false
	local obj, inner = buildItem(self, "Textbox", opts, {})
	obj.Value = numeric and (tonumber(opts.Default) or 0) or tostring(opts.Default or "")
	obj.Default = obj.Value

	local holder = new("Frame", { LayoutOrder = 3, Size = UDim2.new(1, 0, 0, 30), Parent = inner })
	themed(holder, { BackgroundColor3 = "Surface" })
	corner(holder, 6)
	local st = stroke(holder, "Stroke")
	local box = new("TextBox", {
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -20, 1, 0),
		Text = tostring(obj.Value),
		PlaceholderText = opts.Placeholder or "",
		ClearTextOnFocus = false,
		TextXAlignment = Left,
		Font = Nova.FontRegular,
		Parent = holder,
	})
	themed(box, { TextColor3 = "Text", PlaceholderColor3 = "SubText" })
	obj._box = box

	local internal = false
	local function sanitize(s)
		s = s:gsub("[^%d%.%-]", "")
		local neg = s:sub(1, 1) == "-"
		s = s:gsub("%-", "")
		local a, b = s:match("^(%d*)%.?(.*)$")
		b = (b or ""):gsub("%.", "")
		local dot = s:find("%.", 1, false) and "." or ""
		return (neg and "-" or "") .. (a or "") .. dot .. b
	end
	local function commit()
		local t = box.Text
		local v
		if numeric then
			v = tonumber(t)
			if v == nil then
				v = obj.Value
			end
			if opts.Min then
				v = math.max(v, opts.Min)
			end
			if opts.Max then
				v = math.min(v, opts.Max)
			end
			internal = true
			box.Text = tostring(v)
			internal = false
		else
			v = t
		end
		if v ~= obj.Value then
			obj.Value = v
			safe(obj.Callback, v)
		end
	end
	box.Focused:Connect(function()
		tween(st, { Color = Nova.Theme.Accent }, 0.12)
	end)
	box.FocusLost:Connect(function()
		tween(st, { Color = Nova.Theme.Stroke }, 0.12)
		if not obj.Disabled then
			commit()
		end
	end)
	box:GetPropertyChangedSignal("Text"):Connect(function()
		if internal then
			return
		end
		if opts.MaxLength and #box.Text > opts.MaxLength then
			internal = true
			box.Text = box.Text:sub(1, opts.MaxLength)
			internal = false
		end
		if numeric then
			local s = sanitize(box.Text)
			if s ~= box.Text then
				internal = true
				box.Text = s
				internal = false
			end
		end
		if opts.Live and not obj.Disabled then
			local v = numeric and (tonumber(box.Text) or obj.Value) or box.Text
			obj.Value = v
			safe(obj.Callback, v)
		end
	end)
	function obj:_render()
		box.TextEditable = not self.Disabled
		holder.BackgroundTransparency = self.Disabled and 0.5 or 0
	end
	function obj:Set(v, silent)
		internal = true
		box.Text = tostring(v)
		internal = false
		local nv = numeric and (tonumber(v) or self.Value) or tostring(v)
		if nv ~= self.Value then
			self.Value = nv
			if not silent then
				safe(self.Callback, nv)
			end
		end
	end
	function obj:Get()
		return self.Value
	end
	function obj:SetPlaceholder(t)
		box.PlaceholderText = t
	end
	function obj:_serialize()
		return self.Value
	end
	function obj:_deserialize(v)
		self:Set(v)
	end
	return register(obj)
end

-- Keybind ----------------------------------------------------------------------
function Section:CreateKeybind(opts)
	opts = norm(opts)
	local obj = buildItem(self, "Keybind", opts, { rightW = 84 })
	local function toKey(v)
		if typeof(v) == "EnumItem" then
			return v
		end
		if type(v) == "string" then
			local ok, k = pcall(function()
				return Enum.KeyCode[v]
			end)
			if ok and k then
				return k
			end
		end
		return Enum.KeyCode.Unknown
	end
	obj.Key = toKey(opts.Default)
	obj.DefaultKey = obj.Key
	obj.Changed = opts.Changed
	local btn = new("TextButton", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 7),
		Size = UDim2.fromOffset(84, 24),
		BackgroundTransparency = 0,
		Font = Nova.FontBold,
		TextSize = 12,
		Parent = obj.Frame,
	})
	corner(btn, 6)
	themed(btn, { BackgroundColor3 = "Surface3" })
	local bst = stroke(btn, "Stroke")
	obj._btn = btn
	local function label(listening)
		btn.Text = listening and "..." or (obj.Key == Enum.KeyCode.Unknown and "None" or obj.Key.Name)
		btn.TextColor3 = listening and Nova.Theme.Accent or Nova.Theme.Text
		bst.Color = listening and Nova.Theme.Accent or Nova.Theme.Stroke
	end
	bind(btn, function()
		label(obj.Window._listening == obj)
	end)
	function obj:_render()
		btn.TextTransparency = self.Disabled and 0.55 or 0
	end
	function obj:Set(k, silent)
		self.Key = toKey(k)
		label(false)
		if not silent then
			safe(self.Changed, self.Key)
		end
	end
	function obj:Get()
		return self.Key
	end
	function obj:GetName()
		return self.Key == Enum.KeyCode.Unknown and "None" or self.Key.Name
	end
	function obj:_capture(key)
		local w = self.Window
		w._listening = nil
		if key == Enum.KeyCode.Escape then
			label(false)
		elseif key == Enum.KeyCode.Backspace or key == Enum.KeyCode.Delete then
			self:Set(Enum.KeyCode.Unknown)
		elseif key ~= Enum.KeyCode.Unknown then
			self:Set(key)
		end
	end
	function obj:_cancel()
		self.Window._listening = nil
		label(false)
	end
	function obj:_serialize()
		return self.Key.Name
	end
	function obj:_deserialize(v)
		self:Set(v)
	end
	btn.Activated:Connect(function()
		if obj.Disabled then
			return
		end
		local w = obj.Window
		if w._listening and w._listening ~= obj then
			w._listening:_cancel()
		end
		w._listening = obj
		label(true)
	end)
	btn.MouseButton2Click:Connect(function()
		if not obj.Disabled then
			obj:Set(obj.DefaultKey)
		end
	end)
	label(false)
	table.insert(obj.Window.Keybinds, obj)
	obj._onDestroy = function()
		local kb = obj.Window.Keybinds
		local i = table.find(kb, obj)
		if i then
			table.remove(kb, i)
		end
		if obj.Window._listening == obj then
			obj.Window._listening = nil
		end
	end
	return register(obj)
end

-- Color picker -----------------------------------------------------------------
function Section:CreateColorPicker(opts)
	opts = norm(opts)
	local default = typeof(opts.Default) == "Color3" and opts.Default or Color3.fromRGB(255, 255, 255)
	local obj = buildItem(self, "ColorPicker", opts, { rightW = 40 })
	obj.Value, obj.Default = default, default
	local h, s, v = default:ToHSV()

	local sw = new("TextButton", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 9),
		Size = UDim2.fromOffset(40, 20),
		BackgroundTransparency = 0,
		BackgroundColor3 = default,
		Parent = obj.Frame,
	})
	corner(sw, 6)
	stroke(sw, "Stroke")

	local function apply(nh, ns, nv, silent, exact)
		h, s, v = nh, ns, nv
		obj.Value = exact or Color3.fromHSV(h, s, v)
		sw.BackgroundColor3 = obj.Value
		if obj._ui then
			obj._ui()
		end
		if not silent then
			safe(obj.Callback, obj.Value)
		end
	end
	function obj:Set(c, silent)
		if typeof(c) ~= "Color3" then
			return
		end
		local nh, ns, nv = c:ToHSV()
		if ns <= 0.001 or nv <= 0.001 then
			nh = h
		end
		apply(nh, ns, nv, silent, c)
	end
	function obj:Get()
		return self.Value
	end
	function obj:Reset()
		self:Set(self.Default)
	end
	function obj:_render()
		sw.BackgroundTransparency = self.Disabled and 0.5 or 0
	end
	function obj:_serialize()
		return toHex(self.Value)
	end
	function obj:_deserialize(x)
		local c = fromHex(x)
		if c then
			self:Set(c)
		end
	end

	local function miniBox(parent, x, y, w, text)
		local f = new("Frame", {
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(w, 26),
			Parent = parent,
		})
		themed(f, { BackgroundColor3 = "Surface2" })
		corner(f, 6)
		stroke(f, "Stroke")
		local b = new("TextBox", {
			Position = UDim2.fromOffset(6, 0),
			Size = UDim2.new(1, -12, 1, 0),
			Text = text,
			ClearTextOnFocus = false,
			TextSize = 12,
			Font = Nova.FontRegular,
			Parent = f,
		})
		themed(b, { TextColor3 = "Text" })
		return b
	end

	local function open()
		local size = Vector2.new(232, 236)
		local frame = openPopup(obj, sw, size, true, function()
			obj._ui = nil
		end)
		local svBox = new("TextButton", {
			Position = UDim2.fromOffset(10, 10),
			Size = UDim2.fromOffset(212, 120),
			BackgroundTransparency = 0,
			BackgroundColor3 = Color3.fromHSV(h, 1, 1),
			Parent = frame,
		})
		corner(svBox, 6)
		local white = new("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.new(1, 1, 1),
			Parent = svBox,
		})
		corner(white, 6)
		new("UIGradient", { Transparency = NumberSequence.new(0, 1), Parent = white })
		local black = new("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.new(0, 0, 0),
			Parent = svBox,
		})
		corner(black, 6)
		new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(1, 0), Parent = black })
		local cur = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(12, 12),
			Parent = svBox,
		})
		corner(cur, 6)
		stroke(cur, Color3.new(1, 1, 1), 2)

		local hueBar = new("TextButton", {
			Position = UDim2.fromOffset(10, 138),
			Size = UDim2.fromOffset(212, 12),
			BackgroundTransparency = 0,
			BackgroundColor3 = Color3.new(1, 1, 1),
			Parent = frame,
		})
		corner(hueBar, 6)
		new("UIGradient", {
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromHSV(0, 1, 1)),
				ColorSequenceKeypoint.new(1 / 6, Color3.fromHSV(1 / 6, 1, 1)),
				ColorSequenceKeypoint.new(2 / 6, Color3.fromHSV(2 / 6, 1, 1)),
				ColorSequenceKeypoint.new(3 / 6, Color3.fromHSV(3 / 6, 1, 1)),
				ColorSequenceKeypoint.new(4 / 6, Color3.fromHSV(4 / 6, 1, 1)),
				ColorSequenceKeypoint.new(5 / 6, Color3.fromHSV(5 / 6, 1, 1)),
				ColorSequenceKeypoint.new(1, Color3.fromHSV(0, 1, 1)),
			}),
			Parent = hueBar,
		})
		local hcur = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(6, 18),
			BackgroundColor3 = Color3.new(1, 1, 1),
			Parent = hueBar,
		})
		corner(hcur, 3)
		stroke(hcur, Color3.new(0, 0, 0), 1)

		local hexBox = miniBox(frame, 10, 160, 96, toHex(obj.Value))
		local preview = new("Frame", {
			Position = UDim2.fromOffset(114, 160),
			Size = UDim2.fromOffset(26, 26),
			BackgroundColor3 = obj.Value,
			Parent = frame,
		})
		corner(preview, 6)
		stroke(preview, "Stroke")
		local reset = new("TextButton", {
			Position = UDim2.fromOffset(148, 160),
			Size = UDim2.fromOffset(74, 26),
			BackgroundTransparency = 0,
			Text = "Reset",
			TextSize = 12,
			Parent = frame,
		})
		corner(reset, 6)
		themed(reset, { BackgroundColor3 = "Surface3", TextColor3 = "Text" })
		local rB = miniBox(frame, 10, 196, 64, "")
		local gB = miniBox(frame, 84, 196, 64, "")
		local bB = miniBox(frame, 158, 196, 64, "")

		local function refresh()
			svBox.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
			cur.Position = UDim2.fromScale(s, 1 - v)
			hcur.Position = UDim2.fromScale(h, 0.5)
			preview.BackgroundColor3 = obj.Value
			hexBox.Text = toHex(obj.Value)
			rB.Text = tostring(math.floor(obj.Value.R * 255 + 0.5))
			gB.Text = tostring(math.floor(obj.Value.G * 255 + 0.5))
			bB.Text = tostring(math.floor(obj.Value.B * 255 + 0.5))
		end
		obj._ui = refresh
		refresh()

		dragger(svBox, {
			onStart = function(p)
				local rx = math.clamp((p.X - svBox.AbsolutePosition.X) / svBox.AbsoluteSize.X, 0, 1)
				local ry = math.clamp((p.Y - svBox.AbsolutePosition.Y) / svBox.AbsoluteSize.Y, 0, 1)
				apply(h, rx, 1 - ry)
			end,
			onMove = function(p)
				local rx = math.clamp((p.X - svBox.AbsolutePosition.X) / svBox.AbsoluteSize.X, 0, 1)
				local ry = math.clamp((p.Y - svBox.AbsolutePosition.Y) / svBox.AbsoluteSize.Y, 0, 1)
				apply(h, rx, 1 - ry)
			end,
		})
		dragger(hueBar, {
			onStart = function(p)
				apply(math.clamp((p.X - hueBar.AbsolutePosition.X) / hueBar.AbsoluteSize.X, 0, 0.999), s, v)
			end,
			onMove = function(p)
				apply(math.clamp((p.X - hueBar.AbsolutePosition.X) / hueBar.AbsoluteSize.X, 0, 0.999), s, v)
			end,
		})
		hexBox.FocusLost:Connect(function()
			local c = fromHex(hexBox.Text)
			if c then
				obj:Set(c)
			end
			refresh()
		end)
		local function rgbCommit()
			local r = math.clamp(tonumber(rB.Text) or 0, 0, 255)
			local g = math.clamp(tonumber(gB.Text) or 0, 0, 255)
			local b = math.clamp(tonumber(bB.Text) or 0, 0, 255)
			obj:Set(Color3.fromRGB(r, g, b))
			refresh()
		end
		rB.FocusLost:Connect(rgbCommit)
		gB.FocusLost:Connect(rgbCommit)
		bB.FocusLost:Connect(rgbCommit)
		reset.Activated:Connect(function()
			obj:Reset()
		end)
	end

	sw.Activated:Connect(function()
		if obj.Disabled then
			return
		end
		if State.Popup and State.Popup.Owner == obj then
			closePopup()
		else
			open()
		end
	end)
	return register(obj)
end

-- Label / Paragraph / Divider / Image ---------------------------------------------
function Section:CreateLabel(opts)
	opts = norm(opts)
	local style = opts.Style or "Normal"
	local colorKey = (style == "Description" and "SubText") or (style == "Colored" and "Accent") or "Text"
	local obj = buildItem(self, "Label", opts, {
		plain = true,
		nameColorKey = colorKey,
		fixedColor = typeof(opts.Color) == "Color3" and opts.Color or nil,
	})
	obj._desc.Visible = false
	if style == "Title" then
		obj._name.Font = Nova.FontBold
		obj._name.TextSize = 15
	elseif style == "Description" then
		obj._name.Font = Nova.FontRegular
		obj._name.TextSize = 12
	end
	function obj:SetText(t)
		self:SetName(t)
	end
	function obj:SetColor(c)
		self._fixedColor = c
		self._name.TextColor3 = c or Nova.Theme[colorKey]
	end
	return register(obj)
end

function Section:CreateParagraph(opts)
	opts = norm(opts)
	local o = {
		Name = opts.Title or opts.Name or "",
		Description = opts.Text or opts.Description or opts.Content or "",
		Tooltip = opts.Tooltip,
		Flag = nil,
	}
	opts = o
	local obj = buildItem(self, "Paragraph", opts, {})
	obj._name.Visible = opts.Name ~= ""
	obj._name.Font = Nova.FontBold
	obj._desc.Visible = true
	function obj:SetText(t)
		self.Description = t
		self._desc.Text = t or ""
	end
	function obj:SetTitle(t)
		self.Name = t
		self._name.Text = t or ""
		self._name.Visible = t ~= nil and t ~= ""
	end
	return register(obj)
end

function Section:CreateDivider(opts)
	opts = norm(opts)
	self._order = self._order + 1
	local obj = setmetatable({
		Type = "Divider",
		Section = self,
		Window = self.Window,
		Name = opts.Name or "",
		_visible = true,
		_searchHidden = false,
	}, ItemBase)
	local f = new("Frame", {
		Name = "Divider",
		Size = UDim2.new(1, 0, 0, 16),
		BackgroundTransparency = 1,
		LayoutOrder = self._order,
		Parent = self.Body,
	})
	obj.Frame = f
	local line = new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.new(1, 0, 0, 1),
		Parent = f,
	})
	themed(line, { BackgroundColor3 = "Stroke" })
	if obj.Name ~= "" then
		local t = new("TextLabel", {
			AutomaticSize = Enum.AutomaticSize.X,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 8, 0.5, 0),
			Size = UDim2.fromOffset(0, 16),
			BackgroundTransparency = 0,
			Text = obj.Name,
			TextSize = 11,
			Parent = f,
		})
		pad(t, 0, 6, 0, 6)
		themed(t, { BackgroundColor3 = "Surface", TextColor3 = "SubText" })
	end
	table.insert(self.Items, obj)
	return obj
end

local function hashStr(s)
	local hv = 5381
	for i = 1, #s do
		hv = (hv * 33 + string.byte(s, i)) % 4294967296
	end
	return string.format("%08x", hv)
end

local function resolveImage(src, cb)
	if type(src) == "number" then
		cb(true, "rbxassetid://" .. src)
		return
	end
	src = tostring(src or "")
	if src:find("^rbxassetid://") or src:find("^rbxasset://") or src:find("^rbxthumb://") then
		cb(true, src)
		return
	end
	if src:match("^%d+$") then
		cb(true, "rbxassetid://" .. src)
		return
	end
	if src:find("^https?://") then
		if not (Compat.HasFS and Compat.CustomAsset and Compat.Request) then
			cb(false, "Web images need request + writefile + getcustomasset")
			return
		end
		task.spawn(function()
			local ok, res = pcall(function()
				ensurePath("NovaUI/Cache")
				local path = "NovaUI/Cache/" .. hashStr(src) .. ".png"
				if not isfile(path) then
					local r = Compat.Request({ Url = src, Method = "GET" })
					if not r or not r.Body or (r.StatusCode and r.StatusCode ~= 200) then
						error("download failed")
					end
					writefile(path, r.Body)
				end
				return Compat.CustomAsset(path)
			end)
			cb(ok, res)
		end)
		return
	end
	cb(false, "Unsupported image source")
end

function Section:CreateImage(opts)
	opts = norm(opts)
	self._order = self._order + 1
	local obj = setmetatable({
		Type = "Image",
		Section = self,
		Window = self.Window,
		Name = opts.Name or "",
		Tooltip = opts.Tooltip,
		_visible = true,
		_searchHidden = false,
	}, ItemBase)
	local height = tonumber(opts.Height) or 120
	local f = new("Frame", {
		Name = "Image",
		Size = UDim2.new(1, 0, 0, height),
		LayoutOrder = self._order,
		ClipsDescendants = true,
		Parent = self.Body,
	})
	themed(f, { BackgroundColor3 = "Surface2" })
	corner(f, 8)
	stroke(f, "Stroke")
	obj.Frame = f
	local img = new("ImageLabel", {
		Size = UDim2.fromScale(1, 1),
		ScaleType = (opts.Fit == "Crop" and Enum.ScaleType.Crop)
			or (opts.Fit == "Stretch" and Enum.ScaleType.Stretch)
			or Enum.ScaleType.Fit,
		Visible = false,
		Parent = f,
	})
	local msg = new("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		Text = "Loading...",
		TextSize = 12,
		TextWrapped = true,
		Parent = f,
	})
	themed(msg, { TextColor3 = "SubText" })
	local function fail(reason)
		img.Visible = false
		msg.Visible = true
		msg.Text = "Image failed to load" .. (reason and ("\n" .. tostring(reason)) or "")
	end
	function obj:SetImage(src)
		msg.Visible = true
		msg.Text = "Loading..."
		resolveImage(src, function(ok, id)
			if not ok then
				fail(id)
				return
			end
			img.Image = id
			img.Visible = true
			msg.Visible = false
			task.spawn(function()
				pcall(function()
					ContentProvider:PreloadAsync({ img }, function(_, status)
						if status == Enum.AssetFetchStatus.Failure then
							fail()
						end
					end)
				end)
			end)
		end)
	end
	obj:SetImage(opts.Image or opts.Source)
	table.insert(self.Items, obj)
	attachTooltip(f, function()
		return obj.Tooltip
	end)
	return obj
end

--------------------------------------------------------------------------------
-- Tab
--------------------------------------------------------------------------------
local TabMT = {}
TabMT.__index = TabMT

function TabMT:CreateSection(opts)
	opts = norm(opts)
	self._order = self._order + 1
	local sec = setmetatable({
		Tab = self,
		Window = self.Window,
		Name = opts.Name or "",
		Items = {},
		_order = 0,
	}, Section)
	local frame = new("Frame", {
		Name = "Section",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = AutoY,
		LayoutOrder = self._order,
		Parent = self.Page,
	})
	themed(frame, { BackgroundColor3 = "Surface" })
	corner(frame, 10)
	stroke(frame, "Stroke")
	pad(frame, 10, 10, 10, 10)
	list(frame, 8)
	sec.Frame = frame
	sec.Header = new("TextLabel", {
		LayoutOrder = 0,
		Size = UDim2.new(1, 0, 0, 14),
		Text = string.upper(sec.Name),
		Font = Nova.FontBold,
		TextSize = 11,
		TextXAlignment = Left,
		Visible = sec.Name ~= "",
		Parent = frame,
	})
	themed(sec.Header, { TextColor3 = "SubText" })
	sec.Body = new("Frame", {
		Name = "Body",
		LayoutOrder = 1,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = AutoY,
		Parent = frame,
	})
	list(sec.Body, 6)
	table.insert(self.Sections, sec)
	return sec
end

function TabMT:_render()
	local sel = self.Window.Current == self
	local T = Nova.Theme
	self.Button.BackgroundColor3 = T.Surface2
	self.Button.BackgroundTransparency = sel and 0 or 1
	self.Indicator.Visible = sel
	self.NameLabel.TextColor3 = sel and T.Text or T.SubText
	self.Icon[self._iconProp] = sel and T.Accent or T.SubText
end
function TabMT:Select()
	self.Window:SelectTab(self)
end
function TabMT:Destroy()
	local w = self.Window
	for i, t in ipairs(w.Tabs) do
		if t == self then
			table.remove(w.Tabs, i)
			break
		end
	end
	self.Button:Destroy()
	self.Page:Destroy()
	if w.Current == self then
		w.Current = nil
		if w.Tabs[1] then
			w:SelectTab(w.Tabs[1])
		end
	end
end

--------------------------------------------------------------------------------
-- Window
--------------------------------------------------------------------------------
local WindowMT = {}
WindowMT.__index = WindowMT
local TOP, FOOT = 46, 24

local function sanitizeName(n)
	return (tostring(n or ""):gsub("[^%w%-_ ]", ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

function Nova:CreateWindow(cfg)
	cfg = cfg or {}
	ensureGui()
	if typeof(cfg.Theme) == "string" and Nova.Themes[cfg.Theme] then
		Nova.ThemeName = cfg.Theme
	end
	if typeof(cfg.Accent) == "Color3" then
		Nova.Accent = cfg.Accent
	end
	rebuildTheme()
	if not State.SettingsLoaded and cfg.AutoLoadSettings ~= false then
		State.SettingsLoaded = true
		Nova:LoadSettings()
	end

	local Window = setmetatable({
		Nova = Nova,
		Tabs = {},
		Flags = {},
		Keybinds = {},
		Conns = {},
		Title = cfg.Title or "Nova UI",
		Subtitle = cfg.Subtitle,
		Visible = true,
		Minimized = false,
		Destroyed = false,
		_search = "",
		_vtok = 0,
		ConfigFolder = cfg.ConfigFolder or "NovaUI/Configs",
	}, WindowMT)

	local function toKey(v)
		if typeof(v) == "EnumItem" then
			return v
		end
		if type(v) == "string" then
			local ok, k = pcall(function()
				return Enum.KeyCode[v]
			end)
			if ok and k then
				return k
			end
		end
		return nil
	end
	Window.ToggleKey = toKey(Nova.Settings.ToggleKey) or toKey(cfg.ToggleKey) or Enum.KeyCode.RightShift
	Window.FloatingButton = cfg.FloatingButton
	Window.Resizable = cfg.Resizable ~= false
	Window.ConfirmClose = cfg.ConfirmClose ~= false

	local vp = viewport()
	local sz = cfg.Size
	if typeof(sz) == "UDim2" then
		sz = Vector2.new(sz.X.Offset, sz.Y.Offset)
	end
	sz = sz or Vector2.new(600, 420)
	Window.MinSize = cfg.MinSize or Vector2.new(300, 240)
	Window.Size = Vector2.new(sz.X, sz.Y)
	Window.Position = Vector2.new(0, 0)

	-- Root (stroke + scale) / Main (CanvasGroup when available, for fading)
	local Root = new("Frame", {
		Name = "Window_" .. tostring(Window.Title),
		BackgroundTransparency = 1,
		Parent = State.Gui,
	})
	corner(Root, 12)
	local rootStroke = stroke(Root, "Stroke")
	local scaleObj = new("UIScale", { Parent = Root })
	local Main
	if Compat.CanvasGroup then
		Main = Instance.new("CanvasGroup")
	else
		Main = Instance.new("Frame")
	end
	Main.Name = "Main"
	Main.Size = UDim2.fromScale(1, 1)
	Main.BorderSizePixel = 0
	Main.Active = true
	Main.ClipsDescendants = true
	Main.Parent = Root
	themed(Main, { BackgroundColor3 = "Background" })
	corner(Main, 12)
	Window.Root, Window.Main, Window.Scale = Root, Main, scaleObj
	local isCG = Main:IsA("CanvasGroup")

	-- Top bar
	local Top = new("Frame", { Name = "Top", Size = UDim2.new(1, 0, 0, TOP), Parent = Main })
	themed(Top, { BackgroundColor3 = "Surface" })
	local topLine = new("Frame", { Position = UDim2.new(0, 0, 1, -1), Size = UDim2.new(1, 0, 0, 1), Parent = Top })
	themed(topLine, { BackgroundColor3 = "Stroke" })

	local function makeLogo(parent, size)
		local box = new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(size, size),
			Parent = parent,
		})
		local dia = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(size * 0.6, size * 0.6),
			Rotation = 45,
			BackgroundColor3 = Color3.new(1, 1, 1),
			Parent = box,
		})
		corner(dia, math.floor(size * 0.18))
		new("UIGradient", {
			Color = ColorSequence.new(Nova.Theme.AccentLight, Nova.Theme.AccentDark),
			Rotation = 45,
			Parent = dia,
		})
		bind(dia, function()
			local g = dia:FindFirstChildOfClass("UIGradient")
			if g then
				g.Color = ColorSequence.new(Nova.Theme.AccentLight, Nova.Theme.AccentDark)
			end
		end)
		local dot = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(size * 0.2, size * 0.2),
			Parent = dia,
		})
		corner(dot, 99)
		themed(dot, { BackgroundColor3 = "Surface" })
		return box
	end
	local logo = makeLogo(Top, 30)
	logo.Position = UDim2.new(0, 12, 0.5, -15)

	local hasSub = Window.Subtitle ~= nil and Window.Subtitle ~= ""
	local titleL = new("TextLabel", {
		Position = UDim2.new(0, 50, 0, hasSub and 8 or 0),
		Size = UDim2.new(0, 160, 0, hasSub and 16 or TOP),
		Text = Window.Title,
		Font = Nova.FontBold,
		TextSize = 14,
		TextXAlignment = Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = Top,
	})
	themed(titleL, { TextColor3 = "Text" })
	local subL = new("TextLabel", {
		Position = UDim2.new(0, 50, 0, 25),
		Size = UDim2.new(0, 160, 0, 12),
		Text = Window.Subtitle or "",
		Font = Nova.FontRegular,
		TextSize = 11,
		TextXAlignment = Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Visible = hasSub,
		Parent = Top,
	})
	themed(subL, { TextColor3 = "SubText" })
	Window._titleL, Window._subL = titleL, subL

	-- top bar buttons
	local function topButton(index, draw, onClick, hoverKey)
		local b = new("TextButton", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -(10 + 30 * (index - 1)), 0.5, 0),
			Size = UDim2.fromOffset(26, 26),
			BackgroundTransparency = 1,
			Parent = Top,
		})
		corner(b, 7)
		local holder = new("Frame", {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(14, 14),
			Parent = b,
		})
		draw(holder)
		b.MouseEnter:Connect(function()
			b.BackgroundColor3 = Nova.Theme[hoverKey or "Surface3"]
			tween(b, { BackgroundTransparency = 0 }, 0.1)
		end)
		b.MouseLeave:Connect(function()
			tween(b, { BackgroundTransparency = 1 }, 0.1)
		end)
		b.Activated:Connect(onClick)
		return b
	end
	local function line(parent, w, rot)
		local l = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(w, 2),
			Rotation = rot or 0,
			Parent = parent,
		})
		corner(l, 1)
		themed(l, { BackgroundColor3 = "SubText" })
		return l
	end
	topButton(1, function(p)
		line(p, 13, 45)
		line(p, 13, -45)
	end, function()
		Window:Close()
	end, "Danger")
	topButton(2, function(p)
		local ring = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(11, 11),
			Parent = p,
		})
		corner(ring, 99)
		stroke(ring, "SubText", 2)
	end, function()
		Window:Hide()
	end)
	topButton(3, function(p)
		line(p, 11, 0)
	end, function()
		Window:Minimize()
	end)

	-- search
	local searchF = new("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -(10 + 30 * 3 + 6), 0.5, 0),
		Size = UDim2.fromOffset(130, 26),
		Parent = Top,
	})
	themed(searchF, { BackgroundColor3 = "Surface2" })
	corner(searchF, 7)
	local sst = stroke(searchF, "Stroke")
	local searchBox = new("TextBox", {
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -20, 1, 0),
		PlaceholderText = "Search...",
		Text = "",
		ClearTextOnFocus = false,
		TextXAlignment = Left,
		TextSize = 12,
		Font = Nova.FontRegular,
		Parent = searchF,
	})
	themed(searchBox, { TextColor3 = "Text", PlaceholderColor3 = "SubText" })
	searchBox.Focused:Connect(function()
		tween(sst, { Color = Nova.Theme.Accent }, 0.12)
	end)
	searchBox.FocusLost:Connect(function()
		tween(sst, { Color = Nova.Theme.Stroke }, 0.12)
	end)
	searchBox:GetPropertyChangedSignal("Text"):Connect(function()
		Window:Search(searchBox.Text)
	end)
	Window._searchF, Window._searchBox = searchF, searchBox

	-- drag
	local dragStart
	dragger(Top, {
		onStart = function()
			dragStart = Window.Position
			closePopup(true)
		end,
		onMove = function(_, d)
			Window.Position = dragStart + d
			Window:_apply()
		end,
	})

	-- Body
	local Body = new("Frame", {
		Name = "Body",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, TOP),
		Size = UDim2.new(1, 0, 1, -(TOP + FOOT)),
		Parent = Main,
	})
	local Sidebar = new("Frame", { Name = "Sidebar", Size = UDim2.new(0, 156, 1, 0), Parent = Body })
	themed(Sidebar, { BackgroundColor3 = "Surface" })
	local sideLine = new("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0, 1, 1, 0), Parent = Sidebar })
	themed(sideLine, { BackgroundColor3 = "Stroke" })
	local TabList = new("ScrollingFrame", {
		Size = UDim2.new(1, -1, 1, 0),
		BackgroundTransparency = 1,
		ScrollBarThickness = 0,
		AutomaticCanvasSize = AutoY,
		CanvasSize = UDim2.new(),
		BorderSizePixel = 0,
		Parent = Sidebar,
	})
	pad(TabList, 8, 8, 8, 8)
	list(TabList, 4)
	local Content = new("Frame", {
		Name = "Content",
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Position = UDim2.fromOffset(156, 0),
		Size = UDim2.new(1, -156, 1, 0),
		Parent = Body,
	})
	Window.Body, Window.Sidebar, Window.TabList, Window.Content = Body, Sidebar, TabList, Content

	-- Footer
	local Footer = new("Frame", {
		Name = "Footer",
		Position = UDim2.new(0, 0, 1, -FOOT),
		Size = UDim2.new(1, 0, 0, FOOT),
		Parent = Main,
	})
	themed(Footer, { BackgroundColor3 = "Surface" })
	local fLine = new("Frame", { Size = UDim2.new(1, 0, 0, 1), Parent = Footer })
	themed(fLine, { BackgroundColor3 = "Stroke" })
	local footL = new("TextLabel", {
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(0.6, 0, 1, 0),
		Text = cfg.Footer or ("Nova UI v" .. Nova.Version),
		Font = Nova.FontRegular,
		TextSize = 11,
		TextXAlignment = Left,
		Parent = Footer,
	})
	themed(footL, { TextColor3 = "SubText" })
	local statusDot = new("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -34, 0.5, 0),
		Size = UDim2.fromOffset(6, 6),
		Parent = Footer,
	})
	corner(statusDot, 3)
	themed(statusDot, { BackgroundColor3 = "Success" })
	local statusL = new("TextLabel", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -44, 0, 0),
		Size = UDim2.new(0.4, -44, 1, 0),
		Text = "Ready",
		Font = Nova.FontRegular,
		TextSize = 11,
		TextXAlignment = Right,
		Parent = Footer,
	})
	themed(statusL, { TextColor3 = "SubText" })
	Window.Footer, Window._footL, Window._statusL, Window._statusDot = Footer, footL, statusL, statusDot

	-- Resize grip
	local grip = new("TextButton", {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(1, 1),
		Size = UDim2.fromOffset(20, 20),
		ZIndex = 5,
		Visible = Window.Resizable,
		Parent = Main,
	})
	for _, l in ipairs({ { 12, 1 }, { 7, 6 } }) do
		local f = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(1, -9, 1, -9),
			Size = UDim2.fromOffset(l[1], 2),
			Rotation = -45,
			ZIndex = 5,
			Parent = grip,
		})
		f.Position = UDim2.new(0.5, l[2] - 3, 0.5, l[2] - 3)
		corner(f, 1)
		themed(f, { BackgroundColor3 = "SubText" })
	end
	Window._grip = grip
	local startSize
	dragger(grip, {
		onStart = function()
			startSize = Window.Size
			closePopup(true)
		end,
		onMove = function(_, d)
			local v = viewport()
			local maxS = v - Window.Position
			local minS = Window.MinSize
			Window.Size = Vector2.new(
				math.clamp(startSize.X + d.X, minS.X, math.max(minS.X, maxS.X)),
				math.clamp(startSize.Y + d.Y, minS.Y, math.max(minS.Y, maxS.Y))
			)
			Window:_apply()
		end,
	})

	-- floating restore button
	local float = new("TextButton", {
		Name = "NovaFloat",
		Position = UDim2.fromOffset(16, 140),
		Size = UDim2.fromOffset(46, 46),
		BackgroundTransparency = 0,
		Visible = false,
		ZIndex = 20,
		Parent = State.Overlay,
	})
	themed(float, { BackgroundColor3 = "Surface" })
	corner(float, 23)
	stroke(float, "Accent", 2)
	local flogo = makeLogo(float, 28)
	flogo.Position = UDim2.new(0.5, -14, 0.5, -14)
	Window.Float = float
	local fstart
	dragger(float, {
		onStart = function()
			fstart = float.Position
		end,
		onMove = function(_, d)
			local v = viewport()
			float.Position = UDim2.fromOffset(
				math.clamp(fstart.X.Offset + d.X, 0, v.X - 46),
				math.clamp(fstart.Y.Offset + d.Y, 0, v.Y - 46)
			)
		end,
		onEnd = function(d)
			if d.Magnitude < 6 then
				Window:Show()
			end
		end,
	})

	-- global input for this window
	table.insert(Window.Conns, UserInputService.InputBegan:Connect(function(input, gp)
		if Window.Destroyed then
			return
		end
		local l = Window._listening
		if l then
			if input.UserInputType == Enum.UserInputType.Keyboard then
				l:_capture(input.KeyCode)
			elseif isPress(input) and not inside(l._btn, pointerOf(input)) then
				l:_cancel()
			end
			return
		end
		if gp or input.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end
		if UserInputService:GetFocusedTextBox() then
			return
		end
		if input.KeyCode == Window.ToggleKey then
			Window:Toggle()
			return
		end
		for _, kb in ipairs(Window.Keybinds) do
			if not kb.Disabled and kb.Key ~= Enum.KeyCode.Unknown and kb.Key == input.KeyCode then
				safe(kb.Callback, kb.Key)
			end
		end
	end))
	-- keep inside the screen when the viewport changes
	table.insert(Window.Conns, State.Gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if not Window.Destroyed then
			Window:_apply()
		end
	end))

	-- initial placement
	Window.Position = Vector2.new(math.floor((vp.X - Window.Size.X) / 2), math.floor((vp.Y - Window.Size.Y) / 2))
	Window:_apply()
	table.insert(Nova.Windows, Window)

	-- open animation
	if Nova.Animations then
		scaleObj.Scale = 0.93
		if isCG then
			Main.GroupTransparency = 1
		end
		tween(scaleObj, { Scale = 1 }, 0.28, EaseQuint, Out)
		if isCG then
			tween(Main, { GroupTransparency = 0 }, 0.25)
		end
	end
	Window._isCG = isCG
	Window._rootStroke = rootStroke
	return Window
end

function WindowMT:_layout()
	local w = self.Size.X
	local compact = w < 480
	local sbw = compact and 52 or 156
	self.Sidebar.Size = UDim2.new(0, sbw, 1, 0)
	self.Content.Position = UDim2.fromOffset(sbw, 0)
	self.Content.Size = UDim2.new(1, -sbw, 1, 0)
	self._searchF.Visible = w >= 470
	self._subL.Visible = (self.Subtitle ~= nil and self.Subtitle ~= "") and w >= 400
	for _, t in ipairs(self.Tabs) do
		t.NameLabel.Visible = not compact
		t.Icon.Position = compact and UDim2.new(0.5, -10, 0.5, -10) or UDim2.new(0, 14, 0.5, -10)
	end
	self._compact = compact
end

function WindowMT:_apply()
	local vp = viewport()
	local minW = math.min(self.MinSize.X, vp.X)
	local minH = math.min(self.MinSize.Y, vp.Y)
	local w = math.clamp(self.Size.X, minW, math.max(minW, vp.X))
	local h = math.clamp(self.Size.Y, minH, math.max(minH, vp.Y))
	self.Size = Vector2.new(w, h)
	local curH = self.Minimized and TOP or h
	local x = math.clamp(self.Position.X, 0, math.max(0, vp.X - w))
	local y = math.clamp(self.Position.Y, 0, math.max(0, vp.Y - curH))
	self.Position = Vector2.new(x, y)
	self.Root.Position = UDim2.fromOffset(x, y)
	self.Root.Size = UDim2.fromOffset(w, curH)
	self:_layout()
end

function WindowMT:_setShown(shown)
	self._vtok = self._vtok + 1
	local tok = self._vtok
	closePopup(true)
	hideTip()
	self.Visible = shown
	if shown then
		self.Float.Visible = false
		self.Root.Visible = true
		if Nova.Animations then
			self.Scale.Scale = 0.94
			if self._isCG then
				self.Main.GroupTransparency = 1
			end
			tween(self.Scale, { Scale = 1 }, 0.22, EaseQuint, Out)
			if self._isCG then
				tween(self.Main, { GroupTransparency = 0 }, 0.2)
			end
		else
			self.Scale.Scale = 1
			if self._isCG then
				self.Main.GroupTransparency = 0
			end
		end
	else
		local tw = tween(self.Scale, { Scale = 0.94 }, 0.18, EaseQuad, In)
		if self._isCG then
			tween(self.Main, { GroupTransparency = 1 }, 0.16)
		end
		onDone(tw, function()
			if self._vtok == tok and not self.Destroyed then
				self.Root.Visible = false
				if self.FloatingButton ~= false then
					self.Float.Visible = true
				end
				self.Scale.Scale = 1
			end
		end)
	end
end

function WindowMT:Show()
	if not self.Destroyed then
		self:_setShown(true)
	end
end
function WindowMT:Hide()
	if not self.Destroyed and self.Visible then
		self:_setShown(false)
	end
end
function WindowMT:Toggle()
	if self.Visible then
		self:Hide()
	else
		self:Show()
	end
end
function WindowMT:IsVisible()
	return self.Visible
end

function WindowMT:Minimize(state)
	if state == nil then
		state = not self.Minimized
	end
	if state == self.Minimized then
		return
	end
	self.Minimized = state
	closePopup(true)
	local w = self.Size.X
	if state then
		local tw = tween(self.Root, { Size = UDim2.fromOffset(w, TOP) }, 0.22, EaseQuint, Out)
		self._grip.Visible = false
		onDone(tw, function()
			if self.Minimized then
				self.Body.Visible = false
				self.Footer.Visible = false
			end
		end)
	else
		self.Body.Visible = true
		self.Footer.Visible = true
		self._grip.Visible = self.Resizable
		tween(self.Root, { Size = UDim2.fromOffset(w, self.Size.Y) }, 0.22, EaseQuint, Out)
		task.delay(0.25, function()
			if not self.Destroyed and not self.Minimized then
				self:_apply()
			end
		end)
	end
end
function WindowMT:Maximize()
	self:Minimize(false)
end

function WindowMT:Close()
	if self.ConfirmClose then
		self:Confirm({
			Title = "Close " .. tostring(self.Title) .. "?",
			Description = "The interface will be removed. You can run the script again to bring it back.",
			ConfirmText = "Close",
			Danger = true,
			Callback = function(ok)
				if ok then
					self:Destroy()
				end
			end,
		})
	else
		self:Destroy()
	end
end

function WindowMT:Destroy()
	if self.Destroyed then
		return
	end
	self.Destroyed = true
	if self._listening then
		self._listening = nil
	end
	closePopup(true)
	for _, c in ipairs(self.Conns) do
		pcall(function()
			c:Disconnect()
		end)
	end
	self.Conns = {}
	for i, w in ipairs(Nova.Windows) do
		if w == self then
			table.remove(Nova.Windows, i)
			break
		end
	end
	pcall(function()
		self.Root:Destroy()
		self.Float:Destroy()
	end)
	if self.OnDestroy then
		safe(self.OnDestroy)
	end
end

function WindowMT:SetTitle(t)
	self.Title = t
	self._titleL.Text = tostring(t)
end
function WindowMT:SetSubtitle(t)
	self.Subtitle = t
	self._subL.Text = t or ""
	self:_layout()
	local has = t ~= nil and t ~= ""
	self._titleL.Position = UDim2.new(0, 50, 0, has and 8 or 0)
	self._titleL.Size = UDim2.new(0, 160, 0, has and 16 or TOP)
end
function WindowMT:SetFooter(t)
	self._footL.Text = tostring(t)
end
function WindowMT:SetStatus(t, color)
	self._statusL.Text = tostring(t)
	if typeof(color) == "Color3" then
		self._statusDot.BackgroundColor3 = color
	end
end
function WindowMT:SetToggleKey(k)
	if type(k) == "string" then
		local ok, kk = pcall(function()
			return Enum.KeyCode[k]
		end)
		k = ok and kk or nil
	end
	if typeof(k) == "EnumItem" then
		self.ToggleKey = k
		Nova.Settings.ToggleKey = k.Name
		queueSave()
	end
end
function WindowMT:Notify(cfg)
	return Nova:Notify(cfg)
end
function WindowMT:Toast(text, d)
	return Nova:Toast(text, d)
end
function WindowMT:SetTheme(n)
	return Nova:SetTheme(n)
end
function WindowMT:SetAccent(c)
	return Nova:SetAccent(c)
end

-- Search -----------------------------------------------------------------------
function WindowMT:Search(q)
	q = string.lower(q or "")
	self._search = q
	local tab = self.Current
	if not tab then
		return
	end
	for _, sec in ipairs(tab.Sections) do
		local any = (q == "")
		for _, it in ipairs(sec.Items) do
			local hay = string.lower(tostring(it.Name or "") .. " " .. tostring(it.Description or ""))
			local match = q == "" or string.find(hay, q, 1, true) ~= nil
			it._searchHidden = not match
			it:_refreshVisible()
			if match and it._visible then
				any = true
			end
		end
		sec.Frame.Visible = any
	end
end

-- Tabs -------------------------------------------------------------------------
function WindowMT:CreateTab(opts)
	opts = norm(opts)
	local tab = setmetatable({ Window = self, Name = opts.Name or "Tab", Sections = {}, _order = 0 }, TabMT)
	local btn = new("TextButton", {
		Name = tab.Name,
		Size = UDim2.new(1, 0, 0, 36),
		LayoutOrder = #self.Tabs + 1,
		Parent = self.TabList,
	})
	corner(btn, 8)
	tab.Button = btn
	tab.Indicator = new("Frame", {
		Size = UDim2.fromOffset(3, 16),
		Position = UDim2.new(0, -4, 0.5, -8),
		Parent = btn,
	})
	corner(tab.Indicator, 2)
	themed(tab.Indicator, { BackgroundColor3 = "Accent" })

	local ic = opts.Icon
	if (type(ic) == "string" and (ic:find("^rbxassetid://") or ic:find("^rbxasset://"))) or type(ic) == "number" then
		tab.Icon = new("ImageLabel", {
			Image = type(ic) == "number" and ("rbxassetid://" .. ic) or ic,
			Size = UDim2.fromOffset(20, 20),
			Parent = btn,
		})
		tab._iconProp = "ImageColor3"
	else
		local glyph = type(ic) == "string" and (Icons[string.lower(ic)] or (#ic <= 3 and ic)) or nil
		glyph = glyph or string.upper(string.sub(tab.Name, 1, 1))
		tab.Icon = new("TextLabel", {
			Text = glyph,
			TextSize = 16,
			Font = Nova.FontBold,
			Size = UDim2.fromOffset(20, 20),
			Parent = btn,
		})
		tab._iconProp = "TextColor3"
	end
	tab.NameLabel = new("TextLabel", {
		Text = tab.Name,
		Position = UDim2.fromOffset(42, 0),
		Size = UDim2.new(1, -48, 1, 0),
		TextXAlignment = Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = btn,
	})
	bind(btn, function()
		tab:_render()
	end)
	btn.MouseEnter:Connect(function()
		if self.Current ~= tab then
			btn.BackgroundColor3 = Nova.Theme.Surface2
			tween(btn, { BackgroundTransparency = 0.55 }, 0.1)
		end
	end)
	btn.MouseLeave:Connect(function()
		if self.Current ~= tab then
			tween(btn, { BackgroundTransparency = 1 }, 0.1)
		end
	end)
	attachTooltip(btn, function()
		return self._compact and tab.Name or nil
	end)
	btn.Activated:Connect(function()
		self:SelectTab(tab)
	end)

	tab.Page = new("ScrollingFrame", {
		Name = tab.Name,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ScrollBarThickness = 3,
		AutomaticCanvasSize = AutoY,
		CanvasSize = UDim2.new(),
		BorderSizePixel = 0,
		Visible = false,
		Parent = self.Content,
	})
	themed(tab.Page, { ScrollBarImageColor3 = "Stroke" })
	pad(tab.Page, 12, 12, 12, 12)
	list(tab.Page, 10)

	table.insert(self.Tabs, tab)
	self:_layout()
	if not self.Current then
		self:SelectTab(tab)
	end
	return tab
end

function WindowMT:GetTab(name)
	for _, t in ipairs(self.Tabs) do
		if t.Name == name then
			return t
		end
	end
	return nil
end

function WindowMT:SelectTab(tab)
	if type(tab) == "string" then
		tab = self:GetTab(tab)
	end
	if not tab or self.Current == tab then
		return
	end
	closePopup(true)
	local old = self.Current
	self.Current = tab
	if old and old.Page.Parent then
		old.Page.Visible = false
		old:_render()
	end
	tab.Page.Position = UDim2.fromOffset(16, 0)
	tab.Page.Visible = true
	tween(tab.Page, { Position = UDim2.fromOffset(0, 0) }, 0.22, EaseQuint, Out)
	tab:_render()
	self:Search(self._search)
end

-- Modal dialogs ------------------------------------------------------------------
function WindowMT:Dialog(cfg)
	local width = math.min(340, viewport().X - 32)
	local back = new("TextButton", {
		Name = "Modal",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		ZIndex = 30,
		Parent = State.Overlay,
	})
	tween(back, { BackgroundTransparency = 0.5 }, 0.18)
	local panel = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(width, 0),
		AutomaticSize = AutoY,
		Active = true,
		Parent = back,
	})
	themed(panel, { BackgroundColor3 = "Surface" })
	corner(panel, 12)
	stroke(panel, "Stroke")
	pad(panel, 18, 18, 18, 18)
	list(panel, 10)
	local sc = new("UIScale", { Parent = panel })
	if Nova.Animations then
		sc.Scale = 0.9
		tween(sc, { Scale = 1 }, 0.22, EaseBack, Out)
	end
	local tl = new("TextLabel", {
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = AutoY,
		Text = tostring(cfg.Title or ""),
		Font = Nova.FontBold,
		TextSize = 15,
		TextWrapped = true,
		TextXAlignment = Left,
		Parent = panel,
	})
	themed(tl, { TextColor3 = "Text" })
	if cfg.Description and cfg.Description ~= "" then
		local dl = new("TextLabel", {
			LayoutOrder = 2,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = AutoY,
			Text = tostring(cfg.Description),
			Font = Nova.FontRegular,
			TextSize = 12,
			TextWrapped = true,
			TextXAlignment = Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			Parent = panel,
		})
		themed(dl, { TextColor3 = "SubText" })
	end
	local row = new("Frame", {
		LayoutOrder = 3,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 34),
		Parent = panel,
	})
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = row,
	})
	local closed = false
	local function close()
		if closed then
			return
		end
		closed = true
		tween(back, { BackgroundTransparency = 1 }, 0.15)
		local tw = tween(sc, { Scale = 0.92 }, 0.15, EaseQuad, In)
		onDone(tw, function()
			back:Destroy()
		end)
	end
	for i, b in ipairs(cfg.Buttons or {}) do
		local key = (b.Style == "Accent" and "Accent") or (b.Style == "Danger" and "Danger") or "Surface3"
		local tb = new("TextButton", {
			LayoutOrder = i,
			Size = UDim2.fromOffset(0, 34),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 0,
			Text = tostring(b.Text),
			Font = Nova.FontBold,
			Parent = row,
		})
		pad(tb, 0, 18, 0, 18)
		corner(tb, 8)
		themed(tb, { BackgroundColor3 = key, TextColor3 = (key == "Surface3") and "Text" or "OnAccent" })
		tb.Activated:Connect(function()
			close()
			safe(b.Callback)
		end)
	end
	return { Close = close }
end

function WindowMT:Confirm(cfg)
	cfg = type(cfg) == "string" and { Description = cfg } or (cfg or {})
	local cb = cfg.Callback
	return self:Dialog({
		Title = cfg.Title or "Confirm",
		Description = cfg.Description,
		Buttons = {
			{ Text = cfg.CancelText or "Cancel", Style = "Secondary", Callback = function() safe(cb, false) end },
			{ Text = cfg.ConfirmText or "Confirm", Style = cfg.Danger and "Danger" or "Accent", Callback = function() safe(cb, true) end },
		},
	})
end

function WindowMT:About(cfg)
	cfg = cfg or {}
	local lines = {}
	if cfg.Description then
		table.insert(lines, cfg.Description)
	end
	if cfg.Author then
		table.insert(lines, "Author: " .. tostring(cfg.Author))
	end
	table.insert(lines, "Built with Nova UI v" .. Nova.Version)
	return self:Dialog({
		Title = (cfg.Title or self.Title) .. (cfg.Version and ("  ·  v" .. tostring(cfg.Version)) or ""),
		Description = table.concat(lines, "\n"),
		Buttons = { { Text = "Close", Style = "Accent" } },
	})
end

-- Config save / load -----------------------------------------------------------------
function WindowMT:SaveConfig(name)
	name = sanitizeName(name)
	if name == "" then
		return false, "invalid name"
	end
	local data = {}
	for flag, obj in pairs(self.Flags) do
		if obj._serialize then
			data[flag] = obj:_serialize()
		end
	end
	local json = HttpService:JSONEncode(data)
	if Compat.HasFS then
		local ok, err = pcall(function()
			ensurePath(self.ConfigFolder)
			writefile(self.ConfigFolder .. "/" .. name .. ".json", json)
		end)
		if not ok then
			return false, tostring(err)
		end
	else
		Nova._mem[self.ConfigFolder .. "/" .. name] = json
	end
	return true
end

function WindowMT:LoadConfig(name)
	name = sanitizeName(name)
	if name == "" then
		return false, "invalid name"
	end
	local json
	if Compat.HasFS then
		local path = self.ConfigFolder .. "/" .. name .. ".json"
		local ok = pcall(function()
			if isfile(path) then
				json = readfile(path)
			end
		end)
		if not ok then
			return false, "read failed"
		end
	else
		json = Nova._mem[self.ConfigFolder .. "/" .. name]
	end
	if not json then
		return false, "config not found"
	end
	local ok, data = pcall(function()
		return HttpService:JSONDecode(json)
	end)
	if not ok or type(data) ~= "table" then
		return false, "invalid config file"
	end
	for flag, val in pairs(data) do
		local obj = self.Flags[flag]
		if obj and obj._deserialize then
			pcall(obj._deserialize, obj, val)
		end
	end
	return true
end

function WindowMT:ListConfigs()
	local names = {}
	if Compat.HasFS and Compat.HasList then
		pcall(function()
			ensurePath(self.ConfigFolder)
			for _, p in ipairs(listfiles(self.ConfigFolder)) do
				local n = tostring(p):match("([^/\\]+)%.json$")
				if n then
					table.insert(names, n)
				end
			end
		end)
	else
		local prefix = self.ConfigFolder .. "/"
		for k in pairs(Nova._mem) do
			if k:sub(1, #prefix) == prefix then
				table.insert(names, k:sub(#prefix + 1))
			end
		end
	end
	table.sort(names)
	return names
end

function WindowMT:DeleteConfig(name)
	name = sanitizeName(name)
	if Compat.HasFS then
		if not Compat.HasDelete then
			return false, "delfile is not available"
		end
		local ok = pcall(function()
			local path = self.ConfigFolder .. "/" .. name .. ".json"
			if isfile(path) then
				delfile(path)
			end
		end)
		return ok
	end
	Nova._mem[self.ConfigFolder .. "/" .. name] = nil
	return true
end

-- Ready-made settings tab ------------------------------------------------------------
function WindowMT:CreateSettingsTab(opts)
	opts = norm(opts)
	local tab = self:CreateTab({ Name = opts.Name or "Settings", Icon = opts.Icon or "settings" })
	local ui = tab:CreateSection({ Name = "Interface" })
	ui:CreateDropdown({
		Name = "Theme",
		Description = "Switch the interface theme",
		Options = Nova:GetThemes(),
		Default = Nova.ThemeName,
		Callback = function(v)
			Nova:SetTheme(v)
		end,
	})
	ui:CreateColorPicker({
		Name = "Accent color",
		Default = Nova.Accent,
		Callback = function(c)
			Nova:SetAccent(c)
		end,
	})
	ui:CreateKeybind({
		Name = "Toggle key",
		Description = "Show / hide the window (right-click to reset)",
		Default = self.ToggleKey,
		Changed = function(k)
			if k ~= Enum.KeyCode.Unknown then
				self:SetToggleKey(k)
			end
		end,
	})
	ui:CreateToggle({
		Name = "Animations",
		Default = Nova.Animations,
		Callback = function(v)
			Nova:SetAnimations(v)
		end,
	})

	local cfgSec = tab:CreateSection({ Name = "Configuration" })
	local nameBox = cfgSec:CreateTextbox({ Name = "Config name", Placeholder = "my-config" })
	local picker
	picker = cfgSec:CreateDropdown({ Name = "Saved configs", Options = self:ListConfigs(), Placeholder = "Select a config" })
	cfgSec:CreateButton({
		Name = "Save",
		Style = "Accent",
		Callback = function()
			local n = nameBox:Get()
			if n == "" and picker:Get() then
				n = picker:Get()
			end
			local ok, err = self:SaveConfig(n)
			Nova:Notify({
				Title = "Configuration",
				Description = ok and ("Saved '" .. sanitizeName(n) .. "'") or ("Save failed: " .. tostring(err)),
				Type = ok and "Success" or "Error",
			})
			picker:Refresh(self:ListConfigs(), true)
		end,
	})
	cfgSec:CreateButton({
		Name = "Load selected",
		Callback = function()
			local n = picker:Get()
			if not n then
				Nova:Toast("Select a config first")
				return
			end
			local ok, err = self:LoadConfig(n)
			Nova:Notify({
				Title = "Configuration",
				Description = ok and ("Loaded '" .. n .. "'") or ("Load failed: " .. tostring(err)),
				Type = ok and "Success" or "Error",
			})
		end,
	})
	cfgSec:CreateButton({
		Name = "Delete selected",
		Style = "Danger",
		Callback = function()
			local n = picker:Get()
			if not n then
				Nova:Toast("Select a config first")
				return
			end
			self:Confirm({
				Title = "Delete config?",
				Description = "'" .. n .. "' will be removed.",
				ConfirmText = "Delete",
				Danger = true,
				Callback = function(ok)
					if ok then
						self:DeleteConfig(n)
						picker:Refresh(self:ListConfigs())
					end
				end,
			})
		end,
	})
	cfgSec:CreateButton({
		Name = "Refresh list",
		Style = "Secondary",
		Callback = function()
			picker:Refresh(self:ListConfigs(), true)
		end,
	})

	local about = tab:CreateSection({ Name = "About" })
	about:CreateButton({
		Name = "About " .. tostring(self.Title),
		Style = "Secondary",
		Callback = function()
			self:About(opts.About)
		end,
	})
	about:CreateButton({
		Name = "Unload interface",
		Style = "Danger",
		Callback = function()
			self:Confirm({
				Title = "Unload Nova UI?",
				Description = "All windows will be removed.",
				ConfirmText = "Unload",
				Danger = true,
				Callback = function(ok)
					if ok then
						Nova:Destroy()
					end
				end,
			})
		end,
	})
	return tab
end

--------------------------------------------------------------------------------
-- Teardown / export
--------------------------------------------------------------------------------
function Nova:Destroy()
	closePopup(true)
	for i = #Nova.Windows, 1, -1 do
		pcall(function()
			Nova.Windows[i]:Destroy()
		end)
	end
	for _, c in ipairs(State.Conns) do
		pcall(function()
			c:Disconnect()
		end)
	end
	State.Conns = {}
	if State.Gui then
		pcall(function()
			State.Gui:Destroy()
		end)
	end
	State.Gui, State.Overlay, State.Notifs, State.Tip, State.Toast = nil, nil, nil, nil, nil
	for k in pairs(binds) do
		binds[k] = nil
	end
	if env.__NOVA_UI == Nova then
		env.__NOVA_UI = nil
	end
end

env.__NOVA_UI = Nova
return Nova
