-- Primordia (Roblox) in-game screen: health, DNA, biome, evolve button, bite button and messages.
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

	------------------------------------------------------------------ top right: DNA and buttons
	local right = Ui.make("Frame", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 10),
		Size = UDim2.fromOffset(230, 230),
		BackgroundTransparency = 1,
		Parent = root,
	})
	Ui.autoScale(right, 1100, 700, 0.55, 1.1)
	Ui.list(right, 8, nil, Enum.HorizontalAlignment.Right)
	local dnaPanel = Ui.panel({ Size = UDim2.fromOffset(230, 70), LayoutOrder = 1, Parent = right })
	local dnaLabel = Ui.label("0 DNA", 30, {
		Font = Ui.Head,
		Position = UDim2.fromOffset(14, 6),
		Size = UDim2.new(1, -28, 0, 34),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = C.dna,
		Parent = dnaPanel,
	})
	local genLabel = Ui.label("", 14, {
		Position = UDim2.fromOffset(14, 42),
		Size = UDim2.new(1, -28, 0, 18),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = C.dim,
		Parent = dnaPanel,
	})
	local editBtn = Ui.button(touch and "Edit Creature" or "Edit Creature  (E)", { Size = UDim2.fromOffset(230, 48), TextSize = 20, LayoutOrder = 2, Parent = right }, function()
		App.openEditor()
	end, "gold")
	local menuBtn = Ui.button("Settings", { Size = UDim2.fromOffset(230, 42), TextSize = 18, LayoutOrder = 3, Parent = right }, function()
		App.openSettings(true)
	end)
	local lifeLabel = Ui.label("", 15, {
		Size = UDim2.fromOffset(230, 20),
		TextXAlignment = Enum.TextXAlignment.Right,
		Font = Ui.Bold,
		TextColor3 = C.text,
		TextStrokeTransparency = 0.6,
		LayoutOrder = 4,
		Parent = right,
	})

	------------------------------------------------------------------ bottom: health and evolve
	local bottom = Ui.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -14),
		Size = UDim2.fromOffset(420, 150),
		BackgroundTransparency = 1,
		Parent = root,
	})
	Ui.autoScale(bottom, 1100, 700, 0.55, 1.1)
	local evolveBtn = Ui.button("EVOLVE!", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 0),
		Size = UDim2.fromOffset(260, 54),
		TextSize = 32,
		Visible = false,
		Parent = bottom,
	}, function()
		App.openChoice()
	end, "gold")
	local hpBack = Ui.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -34),
		Size = UDim2.new(1, 0, 0, 26),
		BackgroundColor3 = Color3.fromRGB(20, 30, 30),
		BackgroundTransparency = 0.2,
		BorderSizePixel = 0,
		Parent = bottom,
	})
	Ui.corner(hpBack, 13)
	Ui.stroke(hpBack, Color3.new(0, 0, 0), 2, 0.5)
	local hpFill = Ui.make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.hp, BorderSizePixel = 0, Parent = hpBack })
	Ui.corner(hpFill, 13)
	local hpText = Ui.label("", 16, { Size = UDim2.fromScale(1, 1), Font = Ui.Bold, TextStrokeTransparency = 0.4, ZIndex = 3, Parent = hpBack })
	local evoBack = Ui.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -4),
		Size = UDim2.new(0.8, 0, 0, 22),
		BackgroundColor3 = Color3.fromRGB(20, 30, 30),
		BackgroundTransparency = 0.3,
		BorderSizePixel = 0,
		Parent = bottom,
	})
	Ui.corner(evoBack, 11)
	local evoFill = Ui.make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = C.gold, BorderSizePixel = 0, Parent = evoBack })
	Ui.corner(evoFill, 11)
	local evoText = Ui.label("", 14, { Size = UDim2.fromScale(1, 1), Font = Ui.Bold, TextStrokeTransparency = 0.4, ZIndex = 3, Parent = evoBack })

	------------------------------------------------------------------ bite button
	local bite = Ui.button(touch and "BITE" or "BITE\n<font size=\"13\">Click or F</font>", {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -24, 1, -24),
		Size = UDim2.fromOffset(96, 96),
		TextSize = 26,
		RichText = true,
		Parent = root,
	}, function()
		App.bite()
	end, "danger")
	bite:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0.5, 0)
	Ui.stroke(bite, Color3.fromRGB(255, 200, 190), 2, 0.4)
	if touch then
		-- Sit just above Roblox's jump button, which is bigger on tablets.
		local cam = workspace.CurrentCamera
		local function place()
			local tablet = math.min(cam.ViewportSize.X, cam.ViewportSize.Y) > 500
			local d = tablet and 110 or 72
			bite.Size = UDim2.fromOffset(d, d)
			bite.Position = tablet and UDim2.new(1, -55, 1, -232) or UDim2.new(1, -24, 1, -102)
		end
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(place)
		place()
	end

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
		Position = UDim2.fromOffset(14, 60),
		Size = UDim2.fromOffset(90, 18),
		TextXAlignment = Enum.TextXAlignment.Left,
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
		local function draw()
			local frac = hum.MaxHealth > 0 and math.clamp(hum.Health / hum.MaxHealth, 0, 1) or 0
			Ui.tween(hpFill, 0.15, { Size = UDim2.fromScale(frac, 1) })
			hpFill.BackgroundColor3 = frac > 0.5 and C.hp or (frac > 0.25 and C.gold or C.danger)
			hpText.Text = math.ceil(hum.Health) .. " / " .. math.floor(hum.MaxHealth)
		end
		humConn = hum.HealthChanged:Connect(draw)
		hum:GetPropertyChangedSignal("MaxHealth"):Connect(draw)
		draw()
	end
	Hud.watchHumanoid = watchHumanoid

	------------------------------------------------------------------ state
	local pulse
	App.on("state", function(st)
		dnaLabel.Text = st.dna .. " DNA"
		local stageName = st.stage == "cell" and "Cell" or Config.FishLandInfo[st.path].name
		genLabel.Text = stageName .. "  ·  Generation " .. st.gens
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
		ageLabel.Text = st.age .. "  ·  World level " .. st.level
		if st.followersMax > 0 then
			lifeLabel.Text = Config.Life[st.life].name .. ":  " .. st.followers .. " / " .. st.followersMax .. (st.life == "hive" and " workers" or " packmates")
		elseif st.stage == "creature" then
			lifeLabel.Text = "Solo hunter"
		else
			lifeLabel.Text = ""
		end
		local cell = st.stage == "cell"
		evoBack.Visible = cell
		if cell then
			local frac = math.clamp(st.earned / st.evolveNeed, 0, 1)
			evoFill.Size = UDim2.fromScale(frac, 1)
			evoText.Text = st.canEvolve and "Ready to evolve!" or ("Evolve: " .. st.earned .. " / " .. st.evolveNeed .. " DNA earned")
		end
		evolveBtn.Visible = st.canEvolve
		if st.canEvolve and not pulse then
			pulse = true
			task.spawn(function()
				while pulse and evolveBtn.Parent do
					Ui.tween(evolveBtn, 0.5, { Size = UDim2.fromOffset(280, 58) })
					task.wait(0.5)
					Ui.tween(evolveBtn, 0.5, { Size = UDim2.fromOffset(260, 54) })
					task.wait(0.5)
				end
			end)
		elseif not st.canEvolve then
			pulse = false
		end
	end)

	App.on("settings", function(s)
		fps.Visible = s.showFps
	end)

	function Hud.show(on)
		root.Visible = on
	end

	return Hud
end

return Hud
