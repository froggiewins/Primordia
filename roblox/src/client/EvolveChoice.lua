-- Primordia (Roblox) evolve screen: become a fish or a land animal, and pick solo, pack or hive.
local EvolveChoice = {}

function EvolveChoice.init(App)
	local Ui = App.Ui
	local C = Ui.C
	local Config = App.Config

	local dim = Ui.make("TextButton", {
		Name = "EvolveChoice",
		Text = "",
		AutoButtonColor = false,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, 240, 1, 240),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.4,
		Visible = false,
		ZIndex = 35,
		Parent = App.gui,
	})
	local panel = Ui.panel({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(760, 566),
		Parent = dim,
	})
	Ui.bubbles(dim, 18)
	Ui.autoScale(panel, 880, 700, 0.42, 1.1)
	Ui.pad(panel, 22)
	Ui.list(panel, 10, nil, Enum.HorizontalAlignment.Center)
	Ui.label("Time to leave the pond!", 36, { Font = Ui.Head, Size = UDim2.new(1, 0, 0, 42), LayoutOrder = 1, Parent = panel })
	Ui.label("What will your species become?", 17, { Size = UDim2.new(1, 0, 0, 22), TextColor3 = C.dim, LayoutOrder = 2, Parent = panel })

	local choice = { path = "land", life = "pack" }
	local pathCards, lifeCards = {}, {}

	local function card(parent, title, desc, order, onPick)
		local b = Ui.make("TextButton", {
			Text = "",
			AutoButtonColor = false,
			BackgroundColor3 = C.panel2,
			BorderSizePixel = 0,
			LayoutOrder = order,
			Parent = parent,
		})
		Ui.corner(b, 30)
		local stroke = Ui.make("UIStroke", { Color = C.accent, Thickness = 3, Transparency = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = b })
		Ui.label(title, 26, { Font = Ui.Head, Position = UDim2.fromOffset(22, 14), Size = UDim2.new(1, -44, 0, 30), TextXAlignment = Enum.TextXAlignment.Left, Parent = b })
		Ui.label(desc, 15, {
			Position = UDim2.fromOffset(22, 48),
			Size = UDim2.new(1, -44, 1, -54),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			TextWrapped = true,
			TextColor3 = C.text,
			Parent = b,
		})
		b.Activated:Connect(function()
			App.Fx.play("Click", 0.5)
			onPick()
		end)
		return { button = b, stroke = stroke }
	end

	local pathRow = Ui.make("Frame", { Size = UDim2.new(1, 0, 0, 150), BackgroundTransparency = 1, LayoutOrder = 3, Parent = panel })
	Ui.make("UIGridLayout", { CellSize = UDim2.new(0.5, -6, 1, 0), CellPadding = UDim2.fromOffset(12, 0), Parent = pathRow })
	local function drawChoice()
		for k, c in pairs(pathCards) do
			c.stroke.Transparency = k == choice.path and 0 or 1
			c.button.BackgroundColor3 = k == choice.path and Color3.fromRGB(20, 116, 108) or C.panel2
		end
		for k, c in pairs(lifeCards) do
			c.stroke.Transparency = k == choice.life and 0 or 1
			c.button.BackgroundColor3 = k == choice.life and Color3.fromRGB(20, 116, 108) or C.panel2
		end
	end
	for i, key in ipairs({ "sea", "land" }) do
		local info = Config.FishLandInfo[key]
		pathCards[key] = card(pathRow, (key == "sea" and "🐟  " or "🦎  ") .. info.name, info.desc, i, function()
			choice.path = key
			drawChoice()
		end)
	end

	Ui.label("How will you live?", 17, { Font = Ui.Bold, Size = UDim2.new(1, 0, 0, 22), TextColor3 = C.accent, LayoutOrder = 4, Parent = panel })
	local lifeRowF = Ui.make("Frame", { Size = UDim2.new(1, 0, 0, 150), BackgroundTransparency = 1, LayoutOrder = 5, Parent = panel })
	Ui.make("UIGridLayout", { CellSize = UDim2.new(1 / 3, -8, 1, 0), CellPadding = UDim2.fromOffset(12, 0), Parent = lifeRowF })
	for i, key in ipairs({ "solo", "pack", "hive" }) do
		local L = Config.Life[key]
		lifeCards[key] = card(lifeRowF, L.name, L.desc, i, function()
			choice.life = key
			drawChoice()
		end)
	end

	local row = Ui.make("Frame", { Size = UDim2.new(1, 0, 0, 56), BackgroundTransparency = 1, LayoutOrder = 6, Parent = panel })
	Ui.list(row, 12, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Center)
	Ui.button("Not yet", { Size = UDim2.new(0.3, 0, 1, 0), LayoutOrder = 1, Parent = row }, function()
		EvolveChoice.show(false)
	end)
	Ui.button("Evolve!", { Size = UDim2.new(0.45, 0, 1, 0), TextSize = 30, LayoutOrder = 2, Parent = row }, function()
		EvolveChoice.show(false)
		App.evolve(choice.path, choice.life)
	end, "gold")

	function EvolveChoice.show(on)
		dim.Visible = on
		App.Fx.setBlur(on)
		if on then
			Ui.enter(panel, 0, 70)
			drawChoice()
		end
	end

	return EvolveChoice
end

return EvolveChoice
