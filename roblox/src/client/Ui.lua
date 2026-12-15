-- Primordia (Roblox) interface helpers: panels, buttons, sliders and switches.
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Ui = {}

Ui.C = {
	shade = Color3.fromRGB(8, 18, 24),
	panel = Color3.fromRGB(16, 36, 46),
	panel2 = Color3.fromRGB(26, 54, 66),
	line = Color3.fromRGB(70, 130, 140),
	accent = Color3.fromRGB(80, 220, 170),
	accentDark = Color3.fromRGB(30, 120, 100),
	gold = Color3.fromRGB(255, 200, 80),
	text = Color3.fromRGB(236, 248, 244),
	dim = Color3.fromRGB(150, 182, 182),
	danger = Color3.fromRGB(235, 95, 85),
	dna = Color3.fromRGB(120, 225, 255),
	hp = Color3.fromRGB(110, 225, 110),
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
	Ui.corner(f, 16)
	Ui.stroke(f, Ui.C.line, 1.5, 0.45)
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
	primary = { bg = Color3.fromRGB(60, 200, 150), hover = Color3.fromRGB(90, 230, 180), text = Color3.fromRGB(8, 30, 24) },
	secondary = { bg = Color3.fromRGB(30, 62, 76), hover = Color3.fromRGB(44, 86, 102), text = Ui.C.text },
	gold = { bg = Color3.fromRGB(255, 196, 70), hover = Color3.fromRGB(255, 215, 120), text = Color3.fromRGB(50, 30, 0) },
	danger = { bg = Color3.fromRGB(150, 50, 45), hover = Color3.fromRGB(190, 70, 60), text = Ui.C.text },
	ghost = { bg = Color3.fromRGB(20, 44, 54), hover = Color3.fromRGB(34, 70, 84), text = Ui.C.dim },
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
	Ui.corner(b, 12)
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
	Ui.corner(r, 10)
	Ui.label(text, 17, {
		Size = UDim2.new(0.4, -12, 1, 0),
		Position = UDim2.fromOffset(14, 0),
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
		BackgroundColor3 = Color3.fromRGB(10, 24, 30),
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
