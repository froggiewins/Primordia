-- Primordia (Roblox) in-game screen: health, DNA and buttons drawn as living cells, biome name and messages.
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local Hud = {}

function Hud.init(App)
	local Ui = App.Ui
	local C = Ui.C
	local Config = App.Config
	local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

	local root = Ui.make("Frame", {
		Name = "Hud",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 5,
		Parent = App.gui,
	})

	------------------------------------------------------------------ top center: biome
	local top = Ui.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 10),
		Size = UDim2.fromOffset(440, 64),
		BackgroundTransparency = 1,
		Parent = root,
	})
	Ui.autoScale(top, 1100, 700, 0.55, 1.1)
	local biomeLabel = Ui.label("", 30, {
		Font = Ui.Head,
		Size = UDim2.new(1, 0, 0, 34),
		TextStrokeTransparency = 0.5,
		Parent = top,
	})
	local ageLabel = Ui.label("", 15, {
		Position = UDim2.fromOffset(0, 34),
		Size = UDim2.new(1, 0, 0, 20),
		TextColor3 = C.gold,
		Font = Ui.Bold,
		TextStrokeTransparency = 0.6,
		Parent = top,
	})

	------------------------------------------------------------------ top left: health, DNA and company, each a cell
	local left = Ui.make("Frame", {
		Size = UDim2.fromOffset(330, 170),
		BackgroundTransparency = 1,
		Parent = root,
	})
	Ui.autoScale(left, 1100, 700, 0.6, 1.1)
	local hpCell = Ui.cell(122, "teal", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(80, 80), Parent = left })
	local setHp = Ui.membrane(hpCell, 122, 40, 9)
	hpCell.set("❤️", "")
	local dnaCell = Ui.cell(84, "teal", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(212, 54), Parent = left })
	local setEvo = Ui.membrane(dnaCell, 84, 28, 7) -- on the way to evolving (cell stage)
	local lifeCell = Ui.cell(66, "dark", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(184, 136), Parent = left })

	------------------------------------------------------------------ right: settings, edit and bite
	local corner = Ui.make("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 10), Size = UDim2.fromOffset(70, 70), BackgroundTransparency = 1, Parent = root })
	Ui.autoScale(corner, 1100, 700, 0.6, 1.1)
	Ui.cell(64, "teal", { Name = "SettingsCell", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Parent = corner }, function()
		App.openSettings(true)
	end).set("⚙️", "Menu")
	local hand = Ui.make("Frame", { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -16, 1, -16), Size = UDim2.fromOffset(260, 150), BackgroundTransparency = 1, Parent = root })
	local biteCell = Ui.cell(130, "red", { Name = "BiteCell", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -70, 1, -70), Parent = hand }, function()
		App.bite()
	end)
	biteCell.set("🦷", "Bite")
	local editCell = Ui.cell(92, "gold", { Name = "EditCell", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -192, 1, -50), Parent = hand }, function()
		App.openEditor()
	end)
	editCell.set("✏️", "Edit")
	if touch then
		-- Sit just above Roblox's jump button, which is bigger on tablets.
		local cam = workspace.CurrentCamera
		local handScale = Ui.make("UIScale", { Parent = hand })
		local function place()
			local tablet = math.min(cam.ViewportSize.X, cam.ViewportSize.Y) > 500
			handScale.Scale = tablet and 0.9 or 0.6
			hand.Position = tablet and UDim2.new(1, -48, 1, -226) or UDim2.new(1, -18, 1, -98)
		end
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(place)
		place()
	else
		Ui.autoScale(hand, 1100, 700, 0.55, 1.1)
	end

	------------------------------------------------------------------ bottom: the evolve cell, when it's time
	local bottom = Ui.make("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -22), Size = UDim2.fromOffset(160, 160), BackgroundTransparency = 1, Parent = root })
	Ui.autoScale(bottom, 1100, 700, 0.55, 1.1)
	local evolveCell = Ui.cell(146, "gold", { Name = "EvolveCell", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Visible = false, Parent = bottom }, function()
		App.openChoice()
	end)
	evolveCell.set("✨", "Evolve!")

	------------------------------------------------------------------ hints and fps
	local hints = Ui.label("WASD move  ·  Space jump / swim up  ·  Click or F bite  ·  E edit", 14, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 14, 1, -10),
		Size = UDim2.fromOffset(560, 18),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = C.text,
		TextStrokeTransparency = 0.3,
		Visible = not touch,
		Parent = root,
	})
	local fps = Ui.label("", 14, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -92, 0, 14),
		Size = UDim2.fromOffset(90, 18),
		TextXAlignment = Enum.TextXAlignment.Right,
		Font = Ui.Bold,
		TextColor3 = C.gold,
		TextStrokeTransparency = 0.5,
		Visible = false,
		Parent = App.gui,
	})
	local frames, since = 0, os.clock()
	RunService.RenderStepped:Connect(function()
		frames += 1
		local now = os.clock()
		if now - since >= 0.5 then
			fps.Text = math.floor(frames / (now - since) + 0.5) .. " FPS"
			frames, since = 0, now
		end
	end)

	------------------------------------------------------------------ toasts
	local toasts = Ui.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 86),
		Size = UDim2.fromOffset(520, 300),
		BackgroundTransparency = 1,
		ZIndex = 50,
		Parent = App.gui,
	})
	Ui.autoScale(toasts, 1100, 700, 0.55, 1.1)
	Ui.list(toasts, 6, nil, Enum.HorizontalAlignment.Center)
	local KIND = {
		unlock = C.gold,
		evolve = C.gold,
		gen = C.accent,
		age = Color3.fromRGB(200, 150, 255),
		die = C.danger,
		kill = C.dna,
		tip = C.text,
	}
	local order = 0
	function Hud.toast(text, kind)
		order += 1
		local t = Ui.panel({
			Size = UDim2.fromOffset(0, 40),
			AutomaticSize = Enum.AutomaticSize.X,
			LayoutOrder = order,
			BackgroundTransparency = 0.15,
			Parent = toasts,
		})
		Ui.make("UIPadding", { PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 16), Parent = t })
		local l = Ui.label(text, 18, {
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			Font = Ui.Bold,
			TextColor3 = KIND[kind] or C.text,
			Parent = t,
		})
		local kids = toasts:GetChildren()
		local count = 0
		for _, k in ipairs(kids) do
			if k:IsA("Frame") then
				count += 1
			end
		end
		if count > 4 then
			for _, k in ipairs(kids) do
				if k:IsA("Frame") and k ~= t then
					k:Destroy()
					break
				end
			end
		end
		task.delay(3.5, function()
			if t.Parent then
				Ui.tween(t, 0.4, { BackgroundTransparency = 1 })
				Ui.tween(l, 0.4, { TextTransparency = 1 })
				local line = t:FindFirstChildOfClass("UIStroke")
				if line then
					Ui.tween(line, 0.4, { Transparency = 1 })
				end
				task.wait(0.45)
				t:Destroy()
			end
		end)
	end

	-- Small floating "+3" when eating.
	function Hud.gain(text)
		local l = Ui.label(text, 26, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, math.random(-40, 40), 0.55, 0),
			Size = UDim2.fromOffset(120, 30),
			Font = Ui.Head,
			TextColor3 = C.dna,
			TextStrokeTransparency = 0.4,
			ZIndex = 60,
			Parent = App.gui,
		})
		Ui.tween(l, 0.9, { Position = l.Position - UDim2.fromOffset(0, 70), TextTransparency = 1, TextStrokeTransparency = 1 })
		task.delay(1, function()
			l:Destroy()
		end)
	end

	------------------------------------------------------------------ death overlay
	local deathShade = Ui.make("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(60, 0, 0),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 45,
		Parent = App.gui,
	})
	Ui.label("You were eaten!", 48, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.45),
		Size = UDim2.fromOffset(600, 60),
		Font = Ui.Head,
		TextStrokeTransparency = 0.3,
		Parent = deathShade,
	})
	function Hud.died()
		deathShade.Visible = true
		deathShade.BackgroundTransparency = 1
		Ui.tween(deathShade, 0.6, { BackgroundTransparency = 0.5 })
		task.delay(3.4, function()
			deathShade.Visible = false
		end)
	end

	------------------------------------------------------------------ health
	local humConn
	local function watchHumanoid(hum)
		if humConn then
			humConn:Disconnect()
		end
		local last = hum.Health
		local function draw()
			local frac = hum.MaxHealth > 0 and math.clamp(hum.Health / hum.MaxHealth, 0, 1) or 0
			setHp(frac, frac > 0.5 and C.hp or (frac > 0.25 and C.gold or C.danger))
			hpCell.word.Text = math.ceil(hum.Health) .. " / " .. math.floor(hum.MaxHealth)
			if hum.Health < last - 0.5 then
				hpCell.pop(0.86)
			end
			last = hum.Health
		end
		humConn = hum.HealthChanged:Connect(draw)
		hum:GetPropertyChangedSignal("MaxHealth"):Connect(draw)
		draw()
	end
	Hud.watchHumanoid = watchHumanoid

	------------------------------------------------------------------ state
	local dnaNow
	App.on("state", function(st)
		dnaCell.set("🧬", tostring(st.dna))
		if dnaNow and st.dna > dnaNow then
			dnaCell.pop(1.15)
		end
		dnaNow = st.dna
		local area = Config.Areas[st.area]
		local biomeName = area and area.name or ""
		if st.biome and area then
			for _, b in ipairs(area.biomes) do
				if b.id == st.biome then
					biomeName = b.name
				end
			end
		end
		biomeLabel.Text = biomeName
		ageLabel.Text = st.age .. "  ·  World level " .. st.level .. "  ·  Generation " .. st.gens
		local cell = st.stage == "cell"
		lifeCell.frame.Visible = not cell
		lifeCell.set(Config.Life[st.life] and Config.Life[st.life].ic or "", st.followersMax > 0 and st.followers .. "/" .. st.followersMax or "Solo")
		setEvo(cell and math.clamp(st.earned / st.evolveNeed, 0, 1) or 1, cell and C.gold or C.dna)
		evolveCell.frame.Visible = st.canEvolve
	end)
	task.spawn(function()
		while true do
			task.wait(1.3)
			if root.Visible and evolveCell.frame.Visible then
				evolveCell.pop(1.12)
			end
		end
	end)

	App.on("settings", function(s)
		fps.Visible = s.showFps
	end)

	function Hud.show(on)
		left.Position = UDim2.fromOffset(12, math.max(GuiService:GetGuiInset().Y, 36) + 4) -- under Roblox's own buttons
		root.Visible = on
	end

	return Hud
end

return Hud
