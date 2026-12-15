-- Primordia (Roblox) title screen: Continue, New Game, Settings and How to Play.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local TitleScreen = {}

function TitleScreen.init(App)
	local Ui = App.Ui
	local C = Ui.C

	local root = Ui.make("Frame", {
		Name = "Title",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 1,
		Parent = App.gui,
	})

	-- Dark fade on the left so the menu reads well over the world.
	local shade = Ui.make("Frame", {
		Position = UDim2.fromOffset(-120, -120),
		Size = UDim2.new(0.75, 120, 1, 240),
		BackgroundColor3 = C.shade,
		BorderSizePixel = 0,
		Parent = root,
	})
	Ui.make("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.05),
			NumberSequenceKeypoint.new(0.55, 0.35),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = shade,
	})

	-- Floating cells drifting up the screen.
	local bubbles = Ui.make("Frame", { Position = UDim2.fromOffset(-120, -120), Size = UDim2.new(1, 240, 1, 240), BackgroundTransparency = 1, ClipsDescendants = true, Parent = root })
	local cells = {}
	for i = 1, 16 do
		local d = math.random(14, 60)
		local f = Ui.make("Frame", {
			Size = UDim2.fromOffset(d, d),
			Position = UDim2.fromScale(math.random(), math.random()),
			BackgroundColor3 = Color3.fromHSV(0.4 + math.random() * 0.15, 0.5, 0.9),
			BackgroundTransparency = 0.75,
			BorderSizePixel = 0,
			Parent = bubbles,
		})
		Ui.corner(f, d)
		Ui.stroke(f, Color3.fromRGB(200, 255, 240), 1.5, 0.5)
		local dot = Ui.make("Frame", {
			Size = UDim2.fromScale(0.35, 0.35),
			Position = UDim2.fromScale(0.35, 0.3),
			BackgroundColor3 = Color3.fromRGB(30, 120, 100),
			BackgroundTransparency = 0.4,
			BorderSizePixel = 0,
			Parent = f,
		})
		Ui.corner(dot, d)
		cells[i] = { f = f, speed = 0.015 + math.random() * 0.03, sway = math.random() * 6, x = f.Position.X.Scale }
	end
	RunService.RenderStepped:Connect(function(dt)
		if not root.Visible then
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

	local column = Ui.make("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 70, 0.5, 0),
		Size = UDim2.fromOffset(520, 620),
		BackgroundTransparency = 1,
		Parent = root,
	})
	Ui.autoScale(column, 1000, 680, 0.5, 1.2)
	Ui.list(column, 12).VerticalAlignment = Enum.VerticalAlignment.Center

	local title = Ui.label("PRIMORDIA", 86, {
		Font = Ui.Head,
		Size = UDim2.new(1, 0, 0, 104),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Color3.new(1, 1, 1),
		LayoutOrder = 1,
		Parent = column,
	})
	Ui.make("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(110, 240, 200)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(170, 255, 120)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 220, 100)),
		}),
		Rotation = 10,
		Parent = title,
	})
	Ui.make("UIStroke", { Color = Color3.fromRGB(8, 40, 34), Thickness = 4, Parent = title })

	Ui.label("From a single cell to the top of the food chain", 20, {
		Size = UDim2.new(1, 0, 0, 26),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = C.dim,
		LayoutOrder = 2,
		Parent = column,
	})
	Ui.make("Frame", { Size = UDim2.new(1, 0, 0, 14), BackgroundTransparency = 1, LayoutOrder = 3, Parent = column })

	local summary
	local continueBtn = Ui.button("Continue", { Size = UDim2.new(0.85, 0, 0, 62), TextSize = 30, LayoutOrder = 4, Visible = false, Parent = column }, function()
		App.startGame(false)
	end, "primary")
	summary = Ui.label("", 16, {
		Size = UDim2.new(0.85, 0, 0, 18),
		TextColor3 = C.dim,
		LayoutOrder = 5,
		Visible = false,
		Parent = column,
	})
	local newBtn = Ui.button("Play", { Size = UDim2.new(0.85, 0, 0, 62), TextSize = 30, LayoutOrder = 6, Parent = column }, function()
		if App.init and App.init.hasSave then
			TitleScreen.confirm()
		else
			App.startGame(true)
		end
	end, "primary")
	Ui.button("Settings", { Size = UDim2.new(0.85, 0, 0, 52), LayoutOrder = 7, Parent = column }, function()
		App.openSettings(false)
	end)
	Ui.button("How to Play", { Size = UDim2.new(0.85, 0, 0, 52), LayoutOrder = 8, Parent = column }, function()
		TitleScreen.howTo(true)
	end)
	local status = Ui.label("Connecting...", 15, {
		Size = UDim2.new(0.85, 0, 0, 40),
		TextColor3 = C.dim,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		LayoutOrder = 9,
		Parent = column,
	})

	Ui.label("Primordia " .. App.Config.Version, 14, {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -16, 1, -10),
		Size = UDim2.fromOffset(300, 18),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = C.dim,
		Parent = root,
	})

	------------------------------------------------------------------ how to play
	local howTo = Ui.panel({
		Name = "HowTo",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(640, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
		ZIndex = 20,
		Parent = App.gui,
	})
	Ui.autoScale(howTo, 760, 660, 0.45, 1.1)
	Ui.pad(howTo, 22)
	Ui.list(howTo, 10)
	Ui.label("How to Play", 38, { Font = Ui.Head, Size = UDim2.new(1, 0, 0, 44), LayoutOrder = 1, Parent = howTo })
	local lines = {
		"<b>Cell stage.</b> Swim around the pond and eat food that suits your mouth. A Filter Mouth eats glowing plant bits, a Jaw Mouth eats red meat.",
		"<b>Earn DNA.</b> Eating and defeating creatures gives DNA. In the editor, drag parts from their cards onto your body, drag the body to bend it, and pull the yellow ◆ handles to stretch it.",
		"<b>Unlock parts.</b> A growing cell unlocks its first parts by eating. Find the rest under beams of light: glowing crystals in the pond, fossils on land and in the sea. Each biome hides its own parts, and beating a species teaches you some of its parts.",
		"<b>Evolve.</b> After you earn " .. App.Config.EvolveDNA .. " DNA, press Evolve and choose to become a fish or a land animal, and to live solo, in a pack or in a hive.",
		"<b>An evolving world.</b> Each time you change your creature, you reach a new generation and other creatures grow stronger. Every " .. App.Config.LevelsPerAge .. " generations the world enters a new age.",
		"<b>Controls.</b> Move with WASD or the thumbstick. Bite with a click, F or the Bite button. Open the editor with E. Fish rise with Space and sink by looking down.",
	}
	for i, t in ipairs(lines) do
		Ui.label(t, 17, {
			RichText = true,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 1 + i,
			Parent = howTo,
		})
	end
	Ui.button("Got it", { Size = UDim2.new(1, 0, 0, 50), LayoutOrder = 20, Parent = howTo }, function()
		TitleScreen.howTo(false)
	end, "primary")

	function TitleScreen.howTo(on)
		howTo.Visible = on
		if on then
			Ui.enter(howTo, 0, 70)
		end
	end

	------------------------------------------------------------------ new game confirm
	local confirm = Ui.panel({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(460, 230),
		Visible = false,
		ZIndex = 30,
		Parent = App.gui,
	})
	Ui.autoScale(confirm, 700, 500, 0.5, 1.1)
	Ui.pad(confirm, 22)
	Ui.list(confirm, 12, nil, Enum.HorizontalAlignment.Center)
	Ui.label("Start a new game?", 30, { Font = Ui.Head, Size = UDim2.new(1, 0, 0, 36), LayoutOrder = 1, Parent = confirm })
	Ui.label("Your saved creature will be replaced by a brand new cell.", 17, {
		TextWrapped = true,
		Size = UDim2.new(1, 0, 0, 44),
		TextColor3 = C.dim,
		LayoutOrder = 2,
		Parent = confirm,
	})
	local row = Ui.make("Frame", { Size = UDim2.new(1, 0, 0, 52), BackgroundTransparency = 1, LayoutOrder = 3, Parent = confirm })
	Ui.list(row, 12, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Center)
	Ui.button("Cancel", { Size = UDim2.new(0.5, -6, 1, 0), LayoutOrder = 1, Parent = row }, function()
		confirm.Visible = false
	end)
	Ui.button("New Game", { Size = UDim2.new(0.5, -6, 1, 0), LayoutOrder = 2, Parent = row }, function()
		confirm.Visible = false
		App.startGame(true)
	end, "danger")
	function TitleScreen.confirm()
		confirm.Visible = true
		Ui.enter(confirm, 0, 70)
	end

	------------------------------------------------------------------ state
	local function refresh()
		local init = App.init
		local ready = ReplicatedStorage:GetAttribute("WorldReady")
		if init and init.hasSave then
			continueBtn.Visible = true
			summary.Visible = true
			summary.Text = init.summary
			newBtn.Text = "New Game"
			Ui.setStyle(newBtn, "secondary")
		else
			continueBtn.Visible = false
			summary.Visible = false
			newBtn.Text = "Play"
			Ui.setStyle(newBtn, "primary")
		end
		local msg = ready and "Ready." or "Building the world..."
		if init and not init.saving then
			msg ..= " Saving is off: publish the game and turn on API access to keep progress."
		end
		status.Text = msg
	end
	ReplicatedStorage:GetAttributeChangedSignal("WorldReady"):Connect(refresh)
	App.on("init", refresh)

	function TitleScreen.show(on)
		root.Visible = on
		if not on then
			howTo.Visible = false
			confirm.Visible = false
		else
			refresh()
		end
	end
	function TitleScreen.setBusy(text)
		status.Text = text
	end

	return TitleScreen
end

return TitleScreen
