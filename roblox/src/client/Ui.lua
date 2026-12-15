-- Primordia (Roblox) interface helpers: panels, buttons, sliders and switches.
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local Ui = {}

Ui.C = {
	shade = Color3.fromRGB(5, 28, 32),
	panel = Color3.fromRGB(9, 56, 60),
	panel2 = Color3.fromRGB(16, 82, 82),
	line = Color3.fromRGB(201, 255, 242), -- the membrane around every panel and button
	accent = Color3.fromRGB(120, 245, 190),
	accentDark = Color3.fromRGB(30, 120, 100),
	gold = Color3.fromRGB(255, 200, 80),
	text = Color3.fromRGB(236, 248, 244),
	dim = Color3.fromRGB(170, 212, 204),
	danger = Color3.fromRGB(235, 95, 85),
	dna = Color3.fromRGB(120, 225, 255),
	hp = Color3.fromRGB(141, 255, 154),
}
Ui.Head = Enum.Font.FredokaOne
Ui.Body = Enum.Font.GothamMedium
Ui.Bold = Enum.Font.GothamBold

Ui.onClick = nil -- set by the client to play a click sound

function Ui.make(class, props, children)
	local o = Instance.new(class)
	local parent
	for k, v in pairs(props or {}) do
		if k == "Parent" then
			parent = v
		else
			o[k] = v
		end
	end
	for _, c in ipairs(children or {}) do
		c.Parent = o
	end
	if parent then
		o.Parent = parent
	end
	return o
end

function Ui.corner(o, r)
	Ui.make("UICorner", { CornerRadius = UDim.new(0, r or 12), Parent = o })
	return o
end

function Ui.stroke(o, color, thickness, transp)
	Ui.make("UIStroke", {
		Color = color or Ui.C.line,
		Thickness = thickness or 1.5,
		Transparency = transp or 0.3,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = o,
	})
	return o
end

function Ui.pad(o, n)
	Ui.make("UIPadding", {
		PaddingTop = UDim.new(0, n),
		PaddingBottom = UDim.new(0, n),
		PaddingLeft = UDim.new(0, n),
		PaddingRight = UDim.new(0, n),
		Parent = o,
	})
	return o
end

function Ui.list(o, gap, dir, halign)
	return Ui.make("UIListLayout", {
		Padding = UDim.new(0, gap or 8),
		FillDirection = dir or Enum.FillDirection.Vertical,
		HorizontalAlignment = halign or Enum.HorizontalAlignment.Left,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = o,
	})
end

function Ui.tween(o, t, props, style)
	local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

-- Slide a frame in from the side.
local resting = {}
function Ui.enter(o, dx, dy)
	local at = resting[o] or o.Position
	resting[o] = at
	o.Position = at + UDim2.fromOffset(dx, dy)
	local tw = Ui.tween(o, 0.42, { Position = at }, Enum.EasingStyle.Back)
	tw.Completed:Once(function()
		resting[o] = nil
	end)
end

function Ui.panel(props)
	local f = Ui.make("Frame", props)
	if props.BackgroundColor3 == nil then
		f.BackgroundColor3 = Ui.C.panel
	end
	if props.BackgroundTransparency == nil then
		f.BackgroundTransparency = 0.08
	end
	f.BorderSizePixel = 0
	Ui.corner(f, 34)
	Ui.stroke(f, Ui.C.line, 2.5, 0.25)
	return f
end

function Ui.label(text, size, props)
	local l = Ui.make("TextLabel", props or {})
	l.BackgroundTransparency = 1
	l.Text = text
	l.TextSize = size or 18
	if not (props and props.Font) then
		l.Font = Ui.Body
	end
	if not (props and props.TextColor3) then
		l.TextColor3 = Ui.C.text
	end
	if not (props and props.Size) then
		l.Size = UDim2.new(1, 0, 0, (size or 18) + 6)
	end
	return l
end

local STYLES = {
	primary = { bg = Color3.fromRGB(128, 240, 160), hover = Color3.fromRGB(170, 255, 190), text = Color3.fromRGB(4, 52, 40) },
	secondary = { bg = Color3.fromRGB(20, 108, 104), hover = Color3.fromRGB(32, 140, 130), text = Ui.C.text },
	gold = { bg = Color3.fromRGB(255, 196, 70), hover = Color3.fromRGB(255, 215, 120), text = Color3.fromRGB(50, 30, 0) },
	danger = { bg = Color3.fromRGB(168, 56, 62), hover = Color3.fromRGB(205, 78, 80), text = Ui.C.text },
	ghost = { bg = Color3.fromRGB(8, 48, 52), hover = Color3.fromRGB(20, 88, 88), text = Ui.C.dim },
}
Ui.STYLES = STYLES

function Ui.button(text, props, onClick, style)
	local st = STYLES[style or "secondary"]
	local b = Ui.make("TextButton", props or {})
	b.AutoButtonColor = false
	b.BackgroundColor3 = st.bg
	b.BorderSizePixel = 0
	b.Text = text
	b.TextColor3 = st.text
	if not (props and props.Font) then
		b.Font = Ui.Head
	end
	if not (props and props.TextSize) then
		b.TextSize = 22
	end
	Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = b })
	Ui.stroke(b, Ui.C.line, 2, 0.35)
	b:SetAttribute("Style", style or "secondary")
	b.MouseEnter:Connect(function()
		local s = STYLES[b:GetAttribute("Style")] or st
		Ui.tween(b, 0.12, { BackgroundColor3 = s.hover })
	end)
	b.MouseLeave:Connect(function()
		local s = STYLES[b:GetAttribute("Style")] or st
		Ui.tween(b, 0.12, { BackgroundColor3 = s.bg })
	end)
	b.Activated:Connect(function()
		if Ui.onClick then
			Ui.onClick()
		end
		if onClick then
			onClick(b)
		end
	end)
	return b
end

function Ui.setStyle(b, style)
	local st = STYLES[style]
	b:SetAttribute("Style", style)
	b.BackgroundColor3 = st.bg
	b.TextColor3 = st.text
end

-- A settings row: label on the left, control on the right.
local function row(parent, text, order)
	local r = Ui.make("Frame", {
		Size = UDim2.new(1, 0, 0, 46),
		BackgroundColor3 = Ui.C.panel2,
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		LayoutOrder = order or 0,
		Parent = parent,
	})
	Ui.corner(r, 23)
	Ui.label(text, 17, {
		Size = UDim2.new(0.4, -12, 1, 0),
		Position = UDim2.fromOffset(20, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = Ui.Bold,
		Parent = r,
	})
	return r
end
Ui.row = row

function Ui.slider(parent, text, min, max, value, step, fmt, onChange, order)
	local r = row(parent, text, order)
	local bar = Ui.make("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0.4, 0, 0.5, 0),
		Size = UDim2.new(0.45, -10, 0, 8),
		BackgroundColor3 = Color3.fromRGB(4, 34, 38),
		BorderSizePixel = 0,
		Parent = r,
	})
	Ui.corner(bar, 4)
	local fill = Ui.make("Frame", { BackgroundColor3 = Ui.C.accent, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), Parent = bar })
	Ui.corner(fill, 4)
	local knob = Ui.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(22, 22),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = bar,
	})
	Ui.corner(knob, 11)
	local valueLabel = Ui.label("", 16, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 0),
		Size = UDim2.new(0.15, 0, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = Ui.C.dim,
		Parent = r,
	})
	local hit = Ui.make("TextButton", {
		Text = "",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, -10, 0.5, 0),
		Size = UDim2.new(1, 20, 0, 36),
		ZIndex = 4,
		Parent = bar,
	})
	local current = value
	local function set(v, fire)
		v = math.clamp(math.floor((v - min) / step + 0.5) * step + min, min, max)
		current = v
		local rel = (v - min) / (max - min)
		fill.Size = UDim2.fromScale(rel, 1)
		knob.Position = UDim2.fromScale(rel, 0.5)
		valueLabel.Text = fmt(v)
		if fire and onChange then
			onChange(v)
		end
	end
	local dragging = false
	local function fromX(x)
		local w = bar.AbsoluteSize.X
		if w <= 0 then
			return
		end
		set(min + math.clamp((x - bar.AbsolutePosition.X) / w, 0, 1) * (max - min), true)
	end
	hit.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			fromX(input.Position.X)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			fromX(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
	set(value, false)
	return {
		frame = r,
		set = function(v)
			set(v, false)
		end,
		get = function()
			return current
		end,
	}
end

function Ui.toggle(parent, text, value, onChange, order)
	local r = row(parent, text, order)
	local sw = Ui.make("TextButton", {
		Text = "",
		AutoButtonColor = false,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.fromOffset(58, 28),
		BorderSizePixel = 0,
		Parent = r,
	})
	Ui.corner(sw, 14)
	local dot = Ui.make("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Size = UDim2.fromOffset(22, 22),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Parent = sw,
	})
	Ui.corner(dot, 11)
	local state = value
	local function draw()
		sw.BackgroundColor3 = state and Ui.C.accent or Color3.fromRGB(60, 72, 78)
		Ui.tween(dot, 0.12, { Position = state and UDim2.new(1, -25, 0.5, 0) or UDim2.new(0, 3, 0.5, 0) })
	end
	sw.Activated:Connect(function()
		state = not state
		if Ui.onClick then
			Ui.onClick()
		end
		draw()
		if onChange then
			onChange(state)
		end
	end)
	draw()
	return {
		frame = r,
		set = function(v)
			state = v
			draw()
		end,
	}
end

function Ui.options(parent, text, opts, value, onChange, order)
	local r = row(parent, text, order)
	local holder = Ui.make("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.new(0.58, 0, 0, 32),
		BackgroundTransparency = 1,
		Parent = r,
	})
	local layout = Ui.list(holder, 6, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Right)
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	local buttons = {}
	local function draw(v)
		for name, b in pairs(buttons) do
			Ui.setStyle(b, name == v and "primary" or "ghost")
		end
	end
	for i, name in ipairs(opts) do
		local b = Ui.button(name, {
			Size = UDim2.new(1 / #opts, -6, 1, 0),
			TextSize = 16,
			LayoutOrder = i,
			Parent = holder,
		}, function()
			draw(name)
			if onChange then
				onChange(name)
			end
		end, "ghost")
		buttons[name] = b
	end
	draw(value)
	return { frame = r, set = draw }
end

------------------------------------------------------------------ living cells
local TONES = {
	teal = { Color3.fromRGB(120, 226, 206), Color3.fromRGB(12, 92, 94), Color3.fromRGB(201, 255, 242), Color3.new(1, 1, 1) },
	gold = { Color3.fromRGB(255, 232, 140), Color3.fromRGB(226, 142, 34), Color3.fromRGB(255, 246, 208), Color3.fromRGB(66, 36, 0) },
	red = { Color3.fromRGB(255, 146, 128), Color3.fromRGB(150, 34, 44), Color3.fromRGB(255, 218, 208), Color3.new(1, 1, 1) },
	dark = { Color3.fromRGB(24, 104, 104), Color3.fromRGB(5, 40, 46), Color3.fromRGB(201, 255, 242), Color3.new(1, 1, 1) },
}
local floating = {} -- nuclei, drifting slowly inside their cells
RunService.RenderStepped:Connect(function()
	local t = os.clock()
	for nucleus, seed in pairs(floating) do
		nucleus.Position = UDim2.fromScale(0.36 + math.sin(t * 0.7 + seed) * 0.05, 0.34 + math.cos(t * 0.9 + seed * 2) * 0.05)
	end
end)

-- A round cell with a nucleus. With onClick it is a button. Set its words with cell.set(icon, text).
function Ui.cell(size, tone, props, onClick)
	local T = TONES[tone]
	props = props or {}
	props.Size = props.Size or UDim2.fromOffset(size, size)
	local b = Ui.make(onClick and "TextButton" or "Frame", props)
	if onClick then
		b.Text, b.AutoButtonColor = "", false
	end
	b.BackgroundColor3, b.BackgroundTransparency, b.BorderSizePixel = Color3.new(1, 1, 1), 0.08, 0
	Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = b })
	Ui.make("UIGradient", { Color = ColorSequence.new(T[1], T[2]), Rotation = 62, Parent = b })
	Ui.stroke(b, T[3], math.max(2, size * 0.028), 0.05)
	local nucleus = Ui.make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromScale(0.42, 0.42), BackgroundColor3 = T[3], BackgroundTransparency = 0.8, BorderSizePixel = 0, Parent = b })
	Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = nucleus })
	floating[nucleus] = math.random() * 6
	nucleus.Destroying:Once(function()
		floating[nucleus] = nil
	end)
	local icon = Ui.label("", 18, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.35), Size = UDim2.fromScale(0.6, 0.3), TextScaled = true, TextColor3 = T[4], ZIndex = 3, Parent = b })
	local word = Ui.label("", 18, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.64), Size = UDim2.fromScale(0.78, 0.27), TextScaled = true, Font = Ui.Head, TextColor3 = T[4], ZIndex = 3, Parent = b })
	Ui.make("UITextSizeConstraint", { MaxTextSize = math.max(12, math.floor(size * 0.23)), Parent = word })
	if tone ~= "gold" then
		Ui.make("UIStroke", { Color = Color3.fromRGB(3, 48, 52), Thickness = 1.5, Transparency = 0.35, Parent = word })
	end
	local scale = Ui.make("UIScale", { Parent = b })
	local cell = { frame = b, icon = icon, word = word, scale = scale }
	function cell.set(i, w)
		icon.Text, word.Text = i, w
	end
	function cell.pop(to) -- squash and spring back
		scale.Scale = to
		Ui.tween(scale, 0.45, { Scale = 1 }, Enum.EasingStyle.Elastic)
	end
	if onClick then
		b.MouseEnter:Connect(function()
			Ui.tween(scale, 0.15, { Scale = 1.07 })
		end)
		b.MouseLeave:Connect(function()
			Ui.tween(scale, 0.15, { Scale = 1 })
		end)
		b.Activated:Connect(function()
			cell.pop(0.88)
			onClick()
		end)
	end
	return cell
end

-- A membrane of small beads around a cell, filled clockwise from the top. Returns set(fraction, color).
function Ui.membrane(cell, size, count, gap)
	local beads = {}
	local r = size / 2 + gap
	local d = math.pi * 2 * r / count * 0.8
	for i = 1, count do
		local a = (i - 0.5) / count * math.pi * 2
		local f = Ui.make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, math.sin(a) * r, 0.5, -math.cos(a) * r), Size = UDim2.fromOffset(d, d),
			BorderSizePixel = 0, Parent = cell.frame,
		})
		Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = f })
		beads[i] = f
	end
	return function(frac, color)
		local lit = frac > 0 and math.max(1, math.floor(frac * count + 0.5)) or 0
		for i, f in ipairs(beads) do
			f.BackgroundColor3 = i <= lit and color or Color3.fromRGB(4, 42, 46)
			f.BackgroundTransparency = i <= lit and 0 or 0.3
		end
	end
end

-- Cells drifting up behind a menu.
function Ui.bubbles(parent, count)
	local holder = Ui.make("Frame", { Name = "Bubbles", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ClipsDescendants = true, ZIndex = 0, Parent = parent })
	local cells = {}
	for i = 1, count do
		local d = math.random(14, 64)
		local f = Ui.make("Frame", {
			Size = UDim2.fromOffset(d, d), Position = UDim2.fromScale(math.random(), math.random()), BackgroundColor3 = Color3.fromHSV(0.4 + math.random() * 0.1, 0.5, 0.9),
			BackgroundTransparency = 0.75, BorderSizePixel = 0, Parent = holder,
		})
		Ui.corner(f, d)
		Ui.stroke(f, Ui.C.line, 1.5, 0.5)
		local dot = Ui.make("Frame", { Size = UDim2.fromScale(0.35, 0.35), Position = UDim2.fromScale(0.35, 0.3), BackgroundColor3 = Color3.fromRGB(30, 120, 100), BackgroundTransparency = 0.4, BorderSizePixel = 0, Parent = f })
		Ui.corner(dot, d)
		cells[i] = { f = f, speed = 0.015 + math.random() * 0.03, sway = math.random() * 6, x = f.Position.X.Scale }
	end
	RunService.RenderStepped:Connect(function(dt)
		if not parent.Visible then
			return
		end
		local t = os.clock()
		for _, c in ipairs(cells) do
			local y = c.f.Position.Y.Scale - c.speed * dt
			if y < -0.1 then
				y = 1.1
				c.x = math.random()
			end
			c.f.Position = UDim2.fromScale(c.x + math.sin(t * 0.6 + c.sway) * 0.01, y)
		end
	end)
	return holder
end

-- Keeps a frame readable on any screen size.
function Ui.autoScale(frame, designW, designH, minS, maxS)
	local scale = Ui.make("UIScale", { Parent = frame })
	local cam = workspace.CurrentCamera
	local function update()
		local vp = cam.ViewportSize
		scale.Scale = math.clamp(math.min(vp.X / designW, vp.Y / designH), minS or 0.5, maxS or 1.2)
	end
	cam:GetPropertyChangedSignal("ViewportSize"):Connect(update)
	update()
	return scale
end

return Ui
