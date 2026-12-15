-- Primordia (Roblox) creature editor: the panels around the workshop, laid out and colored like the web
-- version's. Shaping happens in EditorTools; changes are sent to the server, which checks and charges for them.
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Primordia")
local Genome = require(Shared:WaitForChild("Genome"))
local Catalog = require(Shared:WaitForChild("Catalog"))
local Tools = require(script.Parent:WaitForChild("EditorTools"))

local Editor = {}

local hex = Color3.fromHex
local UI, INK, ACC, WARN, DIM, EDGE = hex("#0d1b24"), hex("#e8f4f0"), hex("#5fe0b5"), hex("#ff7a6b"), hex("#8fb0a8"), hex("#2e5a55")
local BTN, BTN_EDGE, ON, CARD, GOLD = hex("#1f4a44"), hex("#3f8a7c"), hex("#2b8a6e"), hex("#12323a"), hex("#f3d27a")
local TEXT, STRONG = Enum.Font.BuilderSansMedium, Enum.Font.BuilderSansBold
local LEFT, CENTER = Enum.TextXAlignment.Left, Enum.TextXAlignment.Center

-- What a creature's numbers mean, for the Abilities & traits list: { stat, icon, name, as a percentage }.
local TRAITS = {
	{ "poison", "☠️", "Poison" }, { "thorns", "🌵", "Thorns" }, { "crit", "🎯", "Critical hits", true }, { "drain", "🩸", "Life from bites", true },
	{ "stealth", "👻", "Stealth", true }, { "swim", "🌊", "Swimming" }, { "dna", "🧬", "DNA per meal" }, { "reach", "👁️", "Food reach" }, { "regen", "💚", "Healing" },
}
local DIET = { omni = "Omnivore", carn = "Carnivore", herb = "Herbivore" }

function Editor.init(App)
	local Ui, Config = App.Ui, App.Config
	local make = Ui.make

	local root = make("Frame", { Name = "Editor", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 10, Parent = App.gui })
	local scale = make("UIScale", { Parent = root })

	------------------------------------------------------------------ building blocks, styled like the web version's
	local function border(o, color, r)
		make("UICorner", { CornerRadius = UDim.new(0, r), Parent = o })
		return make("UIStroke", { Color = color, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = o })
	end
	local function pad(o, y, x)
		make("UIPadding", { PaddingTop = UDim.new(0, y), PaddingBottom = UDim.new(0, y), PaddingLeft = UDim.new(0, x), PaddingRight = UDim.new(0, x), Parent = o })
	end
	local function panel(props)
		local f = make("Frame", props)
		f.BackgroundColor3, f.BackgroundTransparency, f.BorderSizePixel = UI, 0.067, 0
		f.Active = true
		border(f, EDGE, 12)
		return f
	end
	local function text(str, size, color, props)
		props = props or {}
		props.Text, props.TextSize, props.TextColor3 = str, size, color
		props.Font = props.Font or TEXT
		props.TextXAlignment = props.TextXAlignment or LEFT
		props.BackgroundTransparency = 1
		return make("TextLabel", props)
	end
	local function setOn(b, on)
		b:SetAttribute("On", on)
		b.BackgroundColor3 = on and ON or b:GetAttribute("Base")
	end
	local function button(str, size, props, onClick, base)
		props.Text, props.TextSize, props.Font, props.TextColor3 = str, size, props.Font or TEXT, INK
		props.AutoButtonColor, props.BorderSizePixel, props.BackgroundColor3 = false, 0, base or BTN
		local b = make("TextButton", props)
		b:SetAttribute("Base", base or BTN)
		b.MouseEnter:Connect(function()
			b.BackgroundColor3 = (b:GetAttribute("On") and ON or b:GetAttribute("Base")):Lerp(Color3.new(1, 1, 1), 0.08)
		end)
		b.MouseLeave:Connect(function()
			setOn(b, b:GetAttribute("On"))
		end)
		b.Activated:Connect(function()
			App.Fx.play("Click", 0.4, 1.1)
			onClick(b)
		end)
		return b
	end
	local function column(o, gap)
		return make("UIListLayout", { Padding = UDim.new(0, gap), SortOrder = Enum.SortOrder.LayoutOrder, Parent = o })
	end

	------------------------------------------------------------------ left: part cards
	local left = panel({ Name = "Parts", Parent = root })
	local tabs = make("ScrollingFrame", { ClipsDescendants = false, BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 0, CanvasSize = UDim2.new(), ScrollingDirection = Enum.ScrollingDirection.X, Parent = left })
	local tabFlow = make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Wraps = true, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = tabs })
	local cards = make("ScrollingFrame", {
		BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 5, ScrollBarImageColor3 = BTN_EDGE, CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.Y, Parent = left,
	})

	------------------------------------------------------------------ top bar
	local top = panel({ Name = "Top", AutomaticSize = Enum.AutomaticSize.X, Parent = root })
	pad(top, 8, 12)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder, Parent = top })
	local function topText(size, color, order, font)
		return text("", size, color, { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.new(0, 0, 1, 0), LayoutOrder = order, Font = font, Parent = top })
	end
	local dnaText = topText(17, GOLD, 1, STRONG)
	local cxLabel = topText(13, DIM, 2)
	local cxBar = make("Frame", { Size = UDim2.fromOffset(80, 8), BackgroundColor3 = Color3.new(), BackgroundTransparency = 0.6, BorderSizePixel = 0, LayoutOrder = 3, Parent = top })
	Ui.corner(cxBar, 4)
	local cxFill = make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = ACC, BorderSizePixel = 0, Parent = cxBar })
	Ui.corner(cxFill, 4)
	local cxText = topText(13, DIM, 4)
	local topButtons = {}
	local function topButton(key, icon, word, order, fn)
		local b = button("", 15, { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.new(0, 0, 1, 0), LayoutOrder = order, Parent = top }, fn)
		pad(b, 0, 13)
		border(b, BTN_EDGE, 9)
		topButtons[key] = { b = b, icon = icon, word = word }
		return b
	end

	------------------------------------------------------------------ right: stats, traits, way of life, colors
	local right = panel({ Name = "Info", Parent = root })
	local info = make("ScrollingFrame", {
		Size = UDim2.new(1, -24, 1, -24), Position = UDim2.fromOffset(12, 12), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4, ScrollBarImageColor3 = BTN_EDGE,
		AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ScrollingDirection = Enum.ScrollingDirection.Y, Parent = right,
	})
	column(info, 0)
	local title = text("", 19, ACC, { Size = UDim2.new(1, 0, 0, 30), Font = STRONG, LayoutOrder = 1, Parent = info })
	local statRows = {}
	for i = 1, 8 do
		local r = make("Frame", { Size = UDim2.new(1, 0, 0, 23), BackgroundTransparency = 1, LayoutOrder = 1 + i, Parent = info })
		make("Frame", { Size = UDim2.new(1, 0, 0, 1), Position = UDim2.new(0, 0, 1, -1), BackgroundColor3 = hex("#1d3b3a"), BorderSizePixel = 0, Parent = r })
		statRows[i] = {
			r = r,
			a = text("", 14, INK, { Size = UDim2.fromScale(0.6, 1), Parent = r }),
			b = text("", 14, INK, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Right, Font = STRONG, Parent = r }),
		}
	end
	text("Abilities & traits", 14, ACC, { Size = UDim2.new(1, 0, 0, 30), Font = STRONG, LayoutOrder = 10, Parent = info })
	local function wrapped(size, color, order)
		return text("", size, color, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, LayoutOrder = order, LineHeight = 1.15, Parent = info })
	end
	local traits = wrapped(13.5, INK, 11)
	local lifeBox = make("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 12, Parent = info })
	column(lifeBox, 4)
	text("Way of life", 14, ACC, { Size = UDim2.new(1, 0, 0, 30), Font = STRONG, LayoutOrder = 1, Parent = lifeBox })
	local lifeRow = make("Frame", { Size = UDim2.new(1, 0, 0, 30), BackgroundTransparency = 1, LayoutOrder = 2, Parent = lifeBox })
	local lifeButtons = {}
	for i, key in ipairs({ "solo", "pack", "hive" }) do
		local b = button(Config.Life[key].ic .. " " .. Config.Life[key].name, 13.5, { Size = UDim2.new(1 / 3, -3, 1, 0), Position = UDim2.new((i - 1) / 3, (i - 1) * 1.5, 0, 0), Parent = lifeRow }, function()
			Editor.life(key)
		end)
		border(b, BTN_EDGE, 9)
		lifeButtons[key] = b
	end
	local lifeText = text("", 13, DIM, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, LayoutOrder = 3, Parent = lifeBox })
	local swatch = {}
	for i, q in ipairs({ { "color", "Body color" }, { "color2", "Pattern color" } }) do
		local r = make("Frame", { Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 1, LayoutOrder = 12 + i, Parent = info })
		text(q[2], 15, INK, { Size = UDim2.fromScale(0.7, 1), Parent = r })
		local b = make("TextButton", { Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -1, 0.5, 0), Size = UDim2.fromOffset(50, 26), Parent = r })
		border(b, hex("#777f85"), 4)
		b.Activated:Connect(function()
			Editor.openPicker(b, Tools.gen[q[1]], function(c, first)
				if first then
					Tools.pushUndo()
				end
				Tools.gen[q[1]] = c
			end)
		end)
		swatch[q[1]] = b
	end
	local unlockedText = text("", 13, DIM, { Size = UDim2.new(1, 0, 0, 28), LayoutOrder = 15, Parent = info })
	local message = wrapped(14, WARN, 16)

	------------------------------------------------------------------ tools, their options, hint and messages
	local toolBox = panel({ Name = "Tools", Parent = root })
	pad(toolBox, 5, 5)
	local toolGrid = make("UIGridLayout", { CellSize = UDim2.fromOffset(44, 40), CellPadding = UDim2.fromOffset(4, 4), FillDirection = Enum.FillDirection.Vertical, SortOrder = Enum.SortOrder.LayoutOrder, Parent = toolBox })
	local toolButtons = {}
	for i, t in ipairs(Tools.LIST) do
		local b = button(t[2], 20, { LayoutOrder = i, Parent = toolBox }, function()
			Editor.tool(t[1])
		end, CARD)
		border(b, EDGE, 8)
		text(tostring(i % 10), 10, GOLD, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -3, 1, -1), Size = UDim2.fromOffset(10, 10), TextXAlignment = Enum.TextXAlignment.Right, Parent = b })
		if t[1] == "smooth" then -- three bubbles; Roblox has no picture for the web version's
			for _, q in ipairs({ { 17, 22, 15 }, { 29, 15, 11 }, { 29, 28, 8 } }) do
				local o = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(q[1], q[2]), Size = UDim2.fromOffset(q[3], q[3]), BackgroundColor3 = hex("#9fd8ff"), BackgroundTransparency = 0.45, Parent = b })
				border(o, hex("#d5c6ff"), 20).Thickness = 1.5
			end
		end
		toolButtons[t[1]] = b
	end
	local option = panel({ Name = "Options", Visible = false, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.fromOffset(290, 0), Parent = root })
	pad(option, 8, 12)
	column(option, 5)
	local optionText = text("", 14, DIM, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, RichText = true, LineHeight = 1.1, LayoutOrder = 1, Parent = option })
	local optionRow = make("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 2, Parent = option })
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Wraps = true, Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder, Parent = optionRow })
	local hint = panel({ Name = "Hint", AutomaticSize = Enum.AutomaticSize.XY, AnchorPoint = Vector2.new(0.5, 1), Parent = root })
	pad(hint, 6, 12)
	local hintText = text("", 13, DIM, { AutomaticSize = Enum.AutomaticSize.XY, TextWrapped = true, TextXAlignment = CENTER, Parent = hint })
	local hintLimit = make("UISizeConstraint", { Parent = hintText })
	local sayBox = make("TextLabel", {
		Visible = false, AutomaticSize = Enum.AutomaticSize.XY, AnchorPoint = Vector2.new(0.5, 1), BackgroundColor3 = hex("#2a1416"), BackgroundTransparency = 0.05,
		Font = TEXT, TextSize = 14, TextColor3 = hex("#ffc9c0"), TextWrapped = true, ZIndex = 14, Parent = root,
	})
	border(sayBox, WARN, 9)
	pad(sayBox, 6, 12)
	local dragIcon = text("", 30, INK, { Size = UDim2.fromOffset(44, 44), AnchorPoint = Vector2.new(0.5, 0.5), TextXAlignment = CENTER, Visible = false, ZIndex = 40, Parent = root })

	local sayAt = 0
	local small = false
	local function say(t)
		message.Text = t or ""
		sayBox.Text = t or ""
		sayBox.Visible = t ~= nil and (small or not right.Visible)
		sayAt += 1
		local mine = sayAt
		task.delay(3.5, function()
			if sayAt == mine then
				sayBox.Visible = false
			end
		end)
	end
	Tools.say = say

	------------------------------------------------------------------ color picker (browsers bring their own; Roblox needs one)
	local shade = make("TextButton", { Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 30, Parent = root })
	local picker = panel({ Name = "Picker", Size = UDim2.fromOffset(232, 222), ZIndex = 31, Parent = shade })
	local square = make("Frame", { Position = UDim2.fromOffset(12, 12), Size = UDim2.fromOffset(208, 130), BorderSizePixel = 0, Active = true, Parent = picker })
	for i, q in ipairs({ { Color3.new(1, 1, 1), 0, 0, 1 }, { Color3.new(), 90, 1, 0 } }) do
		local f = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = q[1], BorderSizePixel = 0, ZIndex = i, Parent = square })
		make("UIGradient", { Rotation = q[2], Transparency = NumberSequence.new(q[3], q[4]), Parent = f })
	end
	local hueBar = make("Frame", { Position = UDim2.fromOffset(12, 152), Size = UDim2.fromOffset(208, 16), BorderSizePixel = 0, Active = true, BackgroundColor3 = Color3.new(1, 1, 1), Parent = picker })
	local stops = {}
	for i = 0, 6 do
		stops[i + 1] = ColorSequenceKeypoint.new(i / 6, Color3.fromHSV(i / 6 % 1, 1, 1))
	end
	make("UIGradient", { Color = ColorSequence.new(stops), Parent = hueBar })
	local function knob(parent)
		local k = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(14, 14), BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 5, Parent = parent })
		border(k, Color3.new(1, 1, 1), 7).Thickness = 2
		return k
	end
	local squareKnob, hueKnob = knob(square), knob(hueBar)
	local sample = make("Frame", { Position = UDim2.fromOffset(12, 180), Size = UDim2.fromOffset(60, 28), BorderSizePixel = 0, Parent = picker })
	Ui.corner(sample, 6)
	local code = make("TextBox", { Position = UDim2.fromOffset(82, 180), Size = UDim2.fromOffset(138, 28), BackgroundColor3 = CARD, TextColor3 = INK, Font = TEXT, TextSize = 15, ClearTextOnFocus = false, Parent = picker })
	border(code, EDGE, 6)
	local pick = { h = 0, s = 0, v = 0 }
	local function drawPicker()
		local c = Color3.fromHSV(pick.h, pick.s, pick.v)
		square.BackgroundColor3 = Color3.fromHSV(pick.h, 1, 1)
		squareKnob.Position, squareKnob.BackgroundColor3 = UDim2.fromScale(pick.s, 1 - pick.v), c
		hueKnob.Position, hueKnob.BackgroundColor3 = UDim2.fromScale(pick.h, 0.5), Color3.fromHSV(pick.h, 1, 1)
		sample.BackgroundColor3 = c
		code.Text = "#" .. c:ToHex()
	end
	local pickDirty, pickGrab = false, nil
	local function picked()
		drawPicker()
		pickDirty = true
	end
	function Editor.openPicker(by, value, fn)
		pick.h, pick.s, pick.v = hex(value):ToHSV()
		pick.fn, pick.first, pickDirty = fn, true, false
		local k = scale.Scale
		local at = (by.AbsolutePosition - root.AbsolutePosition) / k
		local size = root.AbsoluteSize / k
		picker.Position = UDim2.fromOffset(math.clamp(at.X - 240, 8, size.X - 240), math.clamp(at.Y - 100, 8, size.Y - 230))
		shade.Visible = true
		drawPicker()
	end
	shade.Activated:Connect(function()
		shade.Visible = false
	end)
	code.FocusLost:Connect(function()
		local c = code.Text:lower():match("^#?(%x%x%x%x%x%x)$")
		if c then
			pick.h, pick.s, pick.v = hex(c):ToHSV()
			picked()
		else
			drawPicker()
		end
	end)
	local function grabbed(input)
		local f = pickGrab
		local rel = (Vector2.new(input.Position.X, input.Position.Y) - f.AbsolutePosition) / f.AbsoluteSize
		local x, y = math.clamp(rel.X, 0, 1), math.clamp(rel.Y, 0, 1)
		if f == square then
			pick.s, pick.v = x, 1 - y
		else
			pick.h = math.min(x, 0.999)
		end
		picked()
	end
	for _, f in ipairs({ square, hueBar }) do
		f.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				pickGrab = f
				grabbed(input)
			end
		end)
	end

	------------------------------------------------------------------ the design being edited
	local undo, redo = {}, {}
	local saved -- the server's copy
	local sending, again = false, false

	Tools.dna = function()
		local st = App.state
		return st.dna + Genome.cost(st.gen) - Genome.cost(Tools.gen)
	end
	Tools.pushUndo = function()
		undo[#undo + 1] = Genome.encode(Tools.gen)
		if #undo > 80 then
			table.remove(undo, 1)
		end
		redo = {}
	end
	Tools.live = function()
		Editor.draw()
	end
	Tools.sound = function(kind)
		App.Fx.play("Click", 0.45, kind == "remove" and 0.7 or kind == "place" and 1.4 or 1.15)
	end

	-- Send the design to the server. Without a mouth it waits until there is one.
	local function commit()
		Editor.draw()
		if not Genome.hasMouth(Tools.gen) then
			return
		elseif sending then
			again = true
			return
		end
		sending = true
		task.spawn(function()
			repeat
				again = false
				local sent = Genome.clone(Tools.gen)
				local ok, success, payload = pcall(function()
					return App.remotes.EditPart:InvokeServer("design", sent)
				end)
				if ok and success then
					saved = payload.gen
					App.setState(payload)
				elseif not again then
					say(ok and tostring(payload) or "Something went wrong. Try again.")
					if saved and root.Visible and not Tools.dragging() then
						Tools.gen = Genome.clone(saved)
						Tools.refresh()
					end
				end
			until not again
			sending = false
			Editor.draw()
		end)
	end
	Tools.changed = commit

	local function step(forward)
		if Tools.dragging() then
			return
		end
		local from, to = forward and redo or undo, forward and undo or redo
		local now, old = Genome.encode(Tools.gen), nil
		local here = Tools.gen
		repeat
			old = table.remove(from)
		until not old or not Genome.same(Genome.decode(old), here)
		if not old then
			say(forward and "Nothing to redo" or "Nothing to undo")
			return
		end
		to[#to + 1] = now
		Tools.gen = Genome.decode(old)
		say(nil)
		Tools.refresh()
		commit()
		Tools.redraw()
	end

	function Editor.life(key)
		local ok, success, payload = pcall(function()
			return App.remotes.EditPart:InvokeServer("life", key)
		end)
		if ok and success then
			App.setState(payload)
			Editor.draw()
		else
			say(ok and tostring(payload) or "Something went wrong. Try again.")
		end
	end

	-- False if the creature can't be finished yet.
	function Editor.finish()
		if Tools.dragging() then
			return false
		end
		if not Genome.hasMouth(Tools.gen) then
			say("You need at least one mouth!")
			App.Fx.play("Click", 0.6, 0.5)
			return false
		end
		if not saved or not Genome.same(saved, Tools.gen) then
			commit()
		end
		local t = 0
		while sending and t < 5 do
			t += task.wait()
		end
		return true
	end

	topButton("undo", "↩️", "Undo", 5, function()
		step(false)
	end)
	topButton("redo", "↪️", "Redo", 6, function()
		step(true)
	end)
	topButton("stat", "📊", "Stats", 7, function()
		right.Visible = not right.Visible
		Editor.layout()
	end)
	topButton("walk", "▶", "Test walk", 8, function()
		Tools.walking = not Tools.walking
		Tools.refresh()
		Editor.layout()
	end)
	local done = topButton("done", "✓", "Done", 9, function()
		App.closeEditor()
	end)
	done:SetAttribute("Base", ON)
	done.BackgroundColor3 = ON

	------------------------------------------------------------------ the ten tools
	local function note(str, build)
		for _, c in ipairs(optionRow:GetChildren()) do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
		option.Visible = str ~= nil
		optionText.Text = str or ""
		if build then
			build()
		end
	end
	local function bold(s)
		return '<font color="#5fe0b5"><b>' .. s .. "</b></font>"
	end
	local function chip(str, on, fn, order)
		local b = button(str, 13.5, { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 27), LayoutOrder = order, Parent = optionRow }, fn)
		pad(b, 0, 9)
		border(b, BTN_EDGE, 9)
		setOn(b, on)
		return b
	end

	Tools.redraw = function()
		for k, b in pairs(toolButtons) do
			local on = k == Tools.tool
			if k == "sym" then
				on = Tools.sym
			elseif k == "xray" then
				on = Tools.xray
			end
			setOn(b, on)
			b:FindFirstChildOfClass("UIStroke").Color = on and ACC or EDGE
		end
		local t
		for _, q in ipairs(Tools.LIST) do
			t = q[1] == Tools.tool and q or t
		end
		if not t then
			note(nil)
		elseif t[1] == "skin" then
			note(bold("Skin texture"), function()
				for i, key in ipairs(Genome.SKINS) do
					chip(Genome.SKIN_NAMES[key], Tools.gen.skin == key, function()
						Tools.pushUndo()
						Tools.gen.skin = key
						Tools.refresh()
						commit()
						Tools.redraw()
					end, i)
				end
			end)
		elseif t[1] == "paint" then
			note(bold("Paint") .. "<br/>" .. t[4], function()
				local b = make("TextButton", { Text = "", AutoButtonColor = false, Size = UDim2.fromOffset(50, 27), BackgroundColor3 = hex(Tools.paint), LayoutOrder = 1, Parent = optionRow })
				border(b, hex("#777f85"), 4)
				b.Activated:Connect(function()
					Editor.openPicker(b, Tools.paint, function(c)
						Tools.paint = c
						if b.Parent then
							b.BackgroundColor3 = hex(c)
						end
					end)
				end)
				chip("Clear all part paint", false, function()
					Tools.pushUndo()
					for _, p in ipairs(Tools.gen.parts) do
						p.col = nil
					end
					Tools.refresh()
					commit()
				end, 2)
			end)
		else
			note(bold(t[3]) .. "<br/>" .. t[4])
		end
	end

	function Editor.tool(k)
		local cell = Tools.stage == "cell"
		if cell and k == "smooth" then
			note(bold("Smooth") .. " works on the spine, so it unlocks in the creature editor.")
			return
		elseif Tools.dragging() and k ~= "sym" then
			return
		elseif k == "sym" then
			Tools.sym = not Tools.sym
			Tools.redraw()
			note(Tools.sym and bold("Symmetry on.") .. " Parts you place are mirrored on both sides."
				or bold("Symmetry off.") .. " Parts you place go on one side only. Pick up a mirrored part and drop it to make it single.")
			return
		elseif k == "xray" then
			Tools.xray = not Tools.xray
			Tools.refresh()
			Tools.redraw()
			note(Tools.xray and bold("X-ray on.") .. (cell and " The membrane turns clear." or " The skeleton bends with the spine as you shape it.") or nil)
			return
		end
		Tools.tool = Tools.tool ~= k and k or nil
		Tools.redraw()
	end

	------------------------------------------------------------------ the part cards
	local tab
	local tabButtons = {}
	local function unlockedSet()
		local out = {}
		for _, id in ipairs(App.state.unlocked) do
			out[id] = true
		end
		return out
	end

	-- A part is pulled off its card: at once with a mouse, sideways with a finger (up and down scrolls).
	local touching
	local function grab(card, t, locked)
		card.InputBegan:Connect(function(input)
			local mouse = input.UserInputType == Enum.UserInputType.MouseButton1
			if not mouse and input.UserInputType ~= Enum.UserInputType.Touch then
				return
			end
			if locked then
				say(Tools.stage == "cell" and "Locked — keep growing, or absorb glowing crystals in the zone shown on the card."
					or "Locked — dig up fossils (purple beams) in the biome shown on the card, or defeat a species that has it.")
				App.Fx.play("Click", 0.5, 0.5)
				return
			end
			local pos = Vector2.new(input.Position.X, input.Position.Y)
			if mouse then
				Tools.beginNew(t, pos, input)
			else
				touching = { input = input, t = t, from = pos }
			end
		end)
	end

	local cardWidth = 115
	local function measure(str, size, font, width)
		return TextService:GetTextSize(str, size, font, Vector2.new(width, 1000)).Y
	end
	local function drawCards()
		for _, c in ipairs(cards:GetChildren()) do
			c:Destroy()
		end
		local stage, unlocked, new = Tools.stage, unlockedSet(), App.state.newParts or {}
		local open, shut = {}, {}
		for _, t in ipairs(Catalog.Order) do
			if Genome.usable(t, stage) and Genome.groupOf(t) == tab then
				table.insert(unlocked[t] and open or shut, t)
			end
		end
		table.move(shut, 1, #shut, #open + 1, open)
		local y = 0
		for i = 1, #open, 2 do
			local tall, made = 0, {}
			for k = 0, 1 do
				local t = open[i + k]
				if t then
					local d, locked = Catalog.Parts[t], not unlocked[t]
					local line, effect = "🧬" .. d.c, Genome.describe(t, stage)
					if locked then
						local where = {}
						for _, b in ipairs(Genome.homes(t, stage)) do
							where[#where + 1] = b.ic .. " " .. b.name
						end
						line = #where > 0 and "Found in: " .. table.concat(where, ", ") or stage == "cell" and "Grow or find crystals" or "Find fossils or meet species"
						effect = ""
					end
					local w = cardWidth - 12
					local h1, h2, h3 = measure(d.n, cardWidth < 90 and 12 or 14, STRONG, w), measure(line, 12, TEXT, w), effect ~= "" and measure(effect, 12, TEXT, w) or 0
					local card = make("TextButton", {
						Text = "", AutoButtonColor = false, BackgroundColor3 = locked and hex("#141f26") or CARD, BorderSizePixel = 0,
						Position = UDim2.fromOffset(1 + k * (cardWidth + 8), y + 1), Parent = cards,
					})
					local line_ = border(card, locked and hex("#22333a") or EDGE, 9)
					local function row(str, size, color, at, h, font)
						return text(str, size, color, { Position = UDim2.fromOffset(6, at), Size = UDim2.new(1, -12, 0, h), TextWrapped = true, TextXAlignment = CENTER, Font = font, TextTransparency = locked and 0.35 or 0, Parent = card })
					end
					row(locked and "🔒" or d.ic, 23, INK, 7, 28)
					row(d.n, cardWidth < 90 and 12 or 14, locked and DIM or INK, 37, h1, STRONG)
					row(line, 12, locked and DIM or GOLD, 38 + h1, h2)
					if effect ~= "" then
						row(effect, 12, ACC:Lerp(INK, 0.35), 39 + h1 + h2, h3)
					end
					if new[t] then
						local tag = text("NEW", 9, hex("#2a1c00"), { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -4, 0, 4), Size = UDim2.fromOffset(28, 14), TextXAlignment = CENTER, Font = STRONG, Parent = card })
						tag.BackgroundTransparency, tag.BackgroundColor3 = 0, hex("#ffd84a")
						Ui.corner(tag, 6)
					end
					if not locked then
						card.MouseEnter:Connect(function()
							line_.Color = ACC
						end)
						card.MouseLeave:Connect(function()
							line_.Color = EDGE
						end)
					end
					grab(card, t, locked)
					tall = math.max(tall, 46 + h1 + h2 + h3)
					made[#made + 1] = card
				end
			end
			for _, card in ipairs(made) do
				card.Size = UDim2.fromOffset(cardWidth, tall)
			end
			y += tall + 8
		end
		cards.CanvasSize = UDim2.fromOffset(0, y + 4)
		for name, b in pairs(tabButtons) do
			local fresh = false
			for t in pairs(new) do
				fresh = fresh or (Genome.usable(t, stage) and Genome.groupOf(t) == name)
			end
			setOn(b, name == tab)
			b.Text = name .. (fresh and ' <font color="#ffd84a">•</font>' or "")
		end
		local have, all = 0, 0
		for _, t in ipairs(Catalog.Order) do
			if Genome.usable(t, stage) then
				all += 1
				have += unlocked[t] and 1 or 0
			end
		end
		unlockedText.Text = "🔓 Parts unlocked: " .. have .. "/" .. all
	end

	------------------------------------------------------------------ numbers
	function Editor.draw()
		local st, gen = App.state, Tools.gen
		if not st or not gen or not root.Visible then
			return
		end
		local stage = Tools.stage
		local cell = stage == "cell"
		dnaText.Text = "🧬 " .. (Tools.dna() - Tools.held) .. (small and "" or " DNA")
		local cx, cap = Genome.complexity(gen), Genome.CAP[stage]
		cxText.Text = cx .. "/" .. cap
		cxFill.Size = UDim2.fromScale(math.min(1, cx / cap), 1)
		cxFill.BackgroundColor3 = cx >= cap and WARN or ACC

		local s = Genome.stats(gen, stage, st.life)
		local rows = {
			{ "Speed", math.round(s.speed * 10) / 10 }, { "Health", s.hp }, { cell and "Bite damage" or "Attack", s.bite }, { cell and "Armor" or "Defense", math.round(s.def * 100) .. "%" },
			{ "Diet", Genome.hasMouth(gen) and DIET[s.diet] or "— none! —" }, not cell and { "Vertebrae", #gen.spine } or nil,
		}
		for i, r in ipairs(statRows) do
			r.r.Visible = rows[i] ~= nil
			if rows[i] then
				r.a.Text, r.b.Text = rows[i][1], tostring(rows[i][2])
			end
		end
		local out = {}
		for _, q in ipairs(TRAITS) do
			local v = s[q[1]]
			if v > (q[1] == "regen" and Config.Base[stage].regen or 0) + 0.001 then
				out[#out + 1] = q[2] .. " " .. q[3] .. "  " .. (q[4] and math.round(v * 100) .. "%" or tostring(math.round(v * 10) / 10))
			end
		end
		traits.Text = #out > 0 and table.concat(out, "\n") or "No special traits yet"
		traits.TextColor3 = #out > 0 and INK or DIM
		lifeBox.Visible = not cell
		for k, b in pairs(lifeButtons) do
			setOn(b, k == st.life)
		end
		lifeText.Text = Config.Life[st.life] and Config.Life[st.life].desc or ""
		for k, b in pairs(swatch) do
			b.BackgroundColor3 = hex(gen[k])
		end
	end

	------------------------------------------------------------------ layout: the same break points as the web version
	local want, height = Vector3.new(0, 0, 1), 800
	function Editor.layout()
		local vp = workspace.CurrentCamera.ViewportSize
		local k = math.clamp(math.min(vp.X / 1500, vp.Y / 900), 1, 2)
		scale.Scale = k
		local W, H = vp.X / k, vp.Y / k
		root.Size = UDim2.fromOffset(W, H)
		local mid = W <= 1250
		local tiny = W <= 900 or H <= 520
		if tiny ~= small then
			small = tiny
			right.Visible = not tiny
		end
		local words = not (H <= 520 or W <= 900)
		-- Roblox's own buttons sit in the top left corner.
		local bar = GuiService:GetGuiInset().Y / k
		local lw = H <= 520 and 152 or tiny and 184 or 270
		local edge = H <= 520 and 8 or 12
		local y0 = bar + 4
		left.Position, left.Size = UDim2.fromOffset(edge, y0), UDim2.fromOffset(lw, H - y0 - edge)

		for key, q in pairs(topButtons) do
			local word = q.word
			if key == "walk" then
				word = Tools.walking and "Stop" or Tools.stage == "sea" and "Test swim" or "Test walk"
				q.icon = Tools.walking and "■" or "▶"
				q.b.Visible = Tools.stage ~= "cell"
			elseif key == "stat" then
				q.b.Visible = tiny
				setOn(q.b, right.Visible)
			end
			q.b.Text = not words and q.icon or key == "done" and "Done ✓" or q.icon .. " " .. word
			q.b.TextSize = mid and 14 or 15
			q.b.UIPadding.PaddingLeft, q.b.UIPadding.PaddingRight = UDim.new(0, mid and 9 or 13), UDim.new(0, mid and 9 or 13)
		end
		cxLabel.Text = "Complexity"
		cxLabel.Visible = not mid
		cxBar.Visible = words
		top.Size = UDim2.fromOffset(0, mid and 46 or 54)
		local x0, x1 = edge + lw + 12, tiny and W - edge or W - 264
		top.AnchorPoint = Vector2.new(0.5, 0)
		local topY = tiny and edge or 12
		top.Position = UDim2.fromOffset(mid and (x0 + x1) / 2 or W / 2, topY)
		local under = topY + (mid and 46 or 54) + 10

		local toolH = H - under - edge - (tiny and 0 or 44)
		local per = math.clamp(math.floor((toolH - 6) / 44), 1, 10)
		toolGrid.FillDirectionMaxCells = per
		local cols = math.ceil(10 / per)
		toolBox.Position = UDim2.fromOffset(x0, under)
		toolBox.Size = UDim2.fromOffset(cols * 48 + 6, per * 44 + 6)
		local toolRight = x0 + cols * 48 + 6
		local optW = math.min(290, W - toolRight - 20 - (tiny and 0 or 252))
		option.Size = UDim2.fromOffset(optW, 0)
		option.Position = UDim2.fromOffset(toolRight + 8, under)

		right.Size = UDim2.fromOffset(240, H - (tiny and under or y0) - edge)
		right.Position = UDim2.fromOffset(W - 240 - edge, tiny and under or y0)

		hint.Visible = not tiny
		hintLimit.MaxSize = Vector2.new(math.max(120, (mid and W - 264 - toolRight - 12 or W - 580) - 26), 200)
		hint.Position = UDim2.fromOffset(mid and (toolRight + W - 264) / 2 or W / 2, H - 12)
		sayBox.Position = UDim2.fromOffset((toolRight + W) / 2, H - 14)

		-- Tabs wrap on big screens and scroll sideways on small ones; cards fill the rest.
		local p = H <= 520 and 8 or 12
		local strip = H <= 520
		tabFlow.Wraps = not strip
		tabs.ClipsDescendants = strip
		tabs.Position = UDim2.fromOffset(p, p)
		tabs.Size = UDim2.fromOffset(lw - p * 2, 200)
		local th = strip and 26 or tabFlow.AbsoluteContentSize.Y / k
		tabs.Size = UDim2.fromOffset(lw - p * 2, math.max(26, th) + 2)
		tabs.CanvasSize = strip and UDim2.fromOffset(tabFlow.AbsoluteContentSize.X / k + 4, 0) or UDim2.new()
		cards.Position = UDim2.fromOffset(p, p + math.max(26, th) + 10)
		cards.Size = UDim2.new(1, -p * 2 + 5, 1, -(p * 2 + math.max(26, th) + 10))
		local cw = math.floor((lw - p * 2 - 14) / 2)
		if cw ~= cardWidth then
			cardWidth = cw
			if root.Visible and tab then
				drawCards()
			end
		end

		-- Where the creature goes: the middle of the space the panels leave free.
		local a0, a1 = toolRight, tiny and W or W - 252
		local b0, b1 = topY + 54, hint.Visible and H - 44 or H
		local w, h = math.max(80, a1 - a0), math.max(80, b1 - b0)
		want = Vector3.new(W / 2 - (a0 + a1) / 2, H / 2 - (b0 + b1) / 2, math.max(1, 0.66 * H / w, 0.5 * H / h))
		height = H
	end
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
		if root.Visible then
			Editor.layout()
		end
	end)
	tabFlow:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		if root.Visible then
			Editor.layout()
		end
	end)
	function Editor.camera(dt)
		Tools.camera(dt, want, height)
	end

	Tools.overUi = function(pos)
		if shade.Visible then
			return true
		end
		for _, f in ipairs({ left, top, right, toolBox, option, hint }) do
			local rel = pos - f.AbsolutePosition
			if f.Visible and rel.X >= 0 and rel.Y >= 0 and rel.X <= f.AbsoluteSize.X and rel.Y <= f.AbsoluteSize.Y then
				return true
			end
		end
		return false
	end
	Tools.icon = function(t, pos)
		dragIcon.Visible = t ~= nil
		if t then
			local at = (pos - root.AbsolutePosition) / scale.Scale
			dragIcon.Text = Catalog.Parts[t].ic
			dragIcon.Position = UDim2.fromOffset(at.X, at.Y)
		end
	end

	------------------------------------------------------------------ input for the panels
	UserInputService.InputChanged:Connect(function(input)
		local move = input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch
		if pickGrab and move then
			grabbed(input)
		elseif touching and input == touching.input then
			local d = Vector2.new(input.Position.X, input.Position.Y) - touching.from
			if math.abs(d.X) > 14 and math.abs(d.X) > math.abs(d.Y) then
				local q = touching
				touching = nil
				cards.ScrollingEnabled = false
				Tools.beginNew(q.t, q.from + d, input)
			elseif math.abs(d.Y) > 14 then
				touching = nil
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			pickGrab, touching = nil, nil
			cards.ScrollingEnabled = true
		end
	end)
	local KEYS = { One = 1, Two = 2, Three = 3, Four = 4, Five = 5, Six = 6, Seven = 7, Eight = 8, Nine = 9, Zero = 10 }
	UserInputService.InputBegan:Connect(function(input)
		if not root.Visible or App.mode ~= "editor" or UserInputService:GetFocusedTextBox() then
			return
		end
		local ctrl = UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.RightControl) or UserInputService:IsKeyDown(Enum.KeyCode.LeftMeta)
		local shift = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
		local key = input.KeyCode
		if ctrl then
			if key == Enum.KeyCode.Z then
				step(shift)
			elseif key == Enum.KeyCode.Y then
				step(true)
			end
		elseif KEYS[key.Name] then
			Editor.tool(Tools.LIST[KEYS[key.Name]][1])
		elseif key == Enum.KeyCode.Q or key == Enum.KeyCode.R then
			Tools.spin(key == Enum.KeyCode.R and 1 or -1)
		end
	end)
	RunService.Heartbeat:Connect(function()
		if not pickDirty or not pick.fn then
			return
		end
		pickDirty = false
		pick.fn("#" .. Color3.fromHSV(pick.h, pick.s, pick.v):ToHex(), pick.first)
		pick.first = false
		if pickGrab == nil then
			Tools.refresh()
			commit()
		else
			Tools.refresh("draft")
			Editor.draw()
			pick.later = true
		end
	end)
	UserInputService.InputEnded:Connect(function()
		if pick.later and not pickGrab then
			pick.later = false
			Tools.refresh()
			commit()
		end
	end)

	App.on("state", function()
		if root.Visible then
			Editor.draw()
		end
	end)

	------------------------------------------------------------------ opening and closing
	function Editor.show(on)
		if on == root.Visible then
			return
		end
		root.Visible = on
		shade.Visible = false
		dragIcon.Visible = false
		if not on then
			Tools.show(false)
			return
		end
		local st = App.state
		Tools.stage = st.area
		saved = st.gen
		Tools.gen = Genome.clone(st.gen)
		undo, redo = {}, {}
		local cell = st.area == "cell"
		title.Text = cell and "Cell Editor" or "Creature Editor"
		hintText.Text = cell and "Drag parts onto your cell · drag a part off to remove it · scroll on a part to resize it · Q / R or Shift+scroll on a part to spin it · drag empty space to rotate the view"
			or "Drag parts onto the body (they mirror automatically) · drag the body to bend the spine · drag the yellow ◆ handles to grow/shrink the spine · scroll on the body to fatten/slim · scroll on a part to resize · Q / R or Shift+scroll on a part to spin it · drag a part off to delete · 1–0 tools · Ctrl+Z undo"
		say(nil)
		for _, b in pairs(tabButtons) do
			b:Destroy()
		end
		tabButtons = {}
		local cats, new = Genome.categories(st.area), st.newParts or {}
		tab = cats[1]
		for t in pairs(new) do
			if Genome.usable(t, st.area) then
				tab = Genome.groupOf(t)
				break
			end
		end
		for i, cat in ipairs(cats) do
			local b = button(cat, 13.5, { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 26), RichText = true, LayoutOrder = i, Parent = tabs }, function()
				tab = cat
				cards.CanvasPosition = Vector2.zero
				drawCards()
			end)
			pad(b, 0, 8)
			border(b, BTN_EDGE, 9)
			tabButtons[cat] = b
		end
		cards.CanvasPosition = Vector2.zero
		Tools.show(true, App.player.Character)
		Editor.layout()
		drawCards()
		Tools.redraw()
		Editor.draw()
		-- The panels slide in from their own sides.
		for _, q in ipairs({ { left, -60, 0 }, { right, 60, 0 }, { top, 0, -50 }, { toolBox, -40, 0 }, { hint, 0, 40 } }) do
			Ui.enter(q[1], q[2], q[3])
		end
	end

	return Editor
end

return Editor
