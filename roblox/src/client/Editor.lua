-- Primordia (Roblox) creature editor: buy parts, remove parts, pick a color and a way of life.
local Editor = {}

local SWATCHES = {
	{ 0.35, 0.75, 0.62 }, { 0.30, 0.60, 0.90 }, { 0.55, 0.40, 0.85 }, { 0.90, 0.45, 0.65 },
	{ 0.90, 0.35, 0.30 }, { 0.95, 0.60, 0.25 }, { 0.95, 0.85, 0.35 }, { 0.55, 0.80, 0.35 },
	{ 0.45, 0.35, 0.25 }, { 0.60, 0.60, 0.55 }, { 0.20, 0.25, 0.30 }, { 0.92, 0.92, 0.88 },
}

local STAT_NAMES = { hp = "Health", speed = "Speed", bite = "Bite", def = "Defense", regen = "Healing", poison = "Poison", swim = "Swim" }

local function statText(stats)
	local out = {}
	for _, k in ipairs({ "hp", "speed", "bite", "def", "regen", "poison", "swim" }) do
		local v = stats[k]
		if v and v ~= 0 then
			if k == "def" then
				out[#out + 1] = "+" .. math.floor(v * 100) .. "% " .. STAT_NAMES[k]
			else
				out[#out + 1] = "+" .. v .. " " .. STAT_NAMES[k]
			end
		end
	end
	return table.concat(out, "  ")
end

function Editor.init(App)
	local Ui = App.Ui
	local C = Ui.C
	local Parts = App.Parts
	local Config = App.Config

	local root = Ui.make("Frame", {
		Name = "Editor",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 10,
		Parent = App.gui,
	})

	------------------------------------------------------------------ right: shop
	local shop = Ui.panel({
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 26),
		Size = UDim2.fromOffset(420, 660),
		Parent = root,
	})
	Ui.autoScale(shop, 1250, 790, 0.45, 1.1)
	Ui.pad(shop, 16)
	Ui.label("Creature Editor", 32, { Font = Ui.Head, Size = UDim2.new(1, 0, 0, 36), TextXAlignment = Enum.TextXAlignment.Left, Parent = shop })
	local dnaLabel = Ui.label("", 22, {
		Font = Ui.Head,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 4),
		Size = UDim2.fromOffset(160, 28),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = C.dna,
		Parent = shop,
	})
	local tabs = Ui.make("Frame", { Position = UDim2.fromOffset(0, 44), Size = UDim2.new(1, 0, 0, 72), BackgroundTransparency = 1, Parent = shop })
	Ui.make("UIGridLayout", { CellSize = UDim2.new(1 / 3, -6, 0, 32), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = tabs })
	local cards = Ui.make("ScrollingFrame", {
		Position = UDim2.fromOffset(0, 124),
		Size = UDim2.new(1, 0, 1, -124),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Parent = shop,
	})
	Ui.list(cards, 8)
	Ui.make("UIPadding", { PaddingRight = UDim.new(0, 10), Parent = cards })

	------------------------------------------------------------------ left: your creature
	local mine = Ui.panel({
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 14, 0.5, 26),
		Size = UDim2.fromOffset(320, 660),
		Parent = root,
	})
	Ui.autoScale(mine, 1250, 790, 0.45, 1.1)
	Ui.pad(mine, 16)
	Ui.label("Your Creature", 28, { Font = Ui.Head, Size = UDim2.new(1, 0, 0, 32), TextXAlignment = Enum.TextXAlignment.Left, Parent = mine })
	local statsLabel = Ui.label("", 15, {
		Position = UDim2.fromOffset(0, 36),
		Size = UDim2.new(1, 0, 0, 84),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		RichText = true,
		Parent = mine,
	})
	local owned = Ui.make("ScrollingFrame", {
		Position = UDim2.fromOffset(0, 124),
		Size = UDim2.new(1, 0, 1, -124 - 250),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 5,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Parent = mine,
	})
	Ui.list(owned, 5)
	local lower = Ui.make("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 244),
		BackgroundTransparency = 1,
		Parent = mine,
	})
	Ui.label("Color", 15, { Font = Ui.Bold, Size = UDim2.new(1, 0, 0, 18), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = C.accent, Parent = lower })
	local swatches = Ui.make("Frame", { Position = UDim2.fromOffset(0, 22), Size = UDim2.new(1, 0, 0, 62), BackgroundTransparency = 1, Parent = lower })
	Ui.make("UIGridLayout", { CellSize = UDim2.fromOffset(40, 28), CellPadding = UDim2.fromOffset(6, 6), Parent = swatches })
	for i, c in ipairs(SWATCHES) do
		local b = Ui.make("TextButton", {
			Text = "",
			AutoButtonColor = true,
			BackgroundColor3 = Color3.new(c[1], c[2], c[3]),
			LayoutOrder = i,
			Parent = swatches,
		})
		Ui.corner(b, 8)
		b.Activated:Connect(function()
			App.Fx.play("Click", 0.5)
			Editor.request("color", c)
		end)
	end
	local lifeTitle = Ui.label("Way of life", 15, {
		Font = Ui.Bold,
		Position = UDim2.fromOffset(0, 92),
		Size = UDim2.new(1, 0, 0, 18),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = C.accent,
		Parent = lower,
	})
	local lifeRow = Ui.make("Frame", { Position = UDim2.fromOffset(0, 114), Size = UDim2.new(1, 0, 0, 38), BackgroundTransparency = 1, Parent = lower })
	Ui.list(lifeRow, 6, Enum.FillDirection.Horizontal)
	local lifeButtons = {}
	for i, key in ipairs({ "solo", "pack", "hive" }) do
		lifeButtons[key] = Ui.button(Config.Life[key].name, { Size = UDim2.new(1 / 3, -4, 1, 0), TextSize = 18, LayoutOrder = i, Parent = lifeRow }, function()
			Editor.request("life", key)
		end, "ghost")
	end
	local doneBtn = Ui.button("Done", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 56),
		TextSize = 28,
		Parent = lower,
	}, function()
		App.closeEditor()
	end, "primary")

	local message = Ui.label("", 20, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -24),
		Size = UDim2.fromOffset(500, 28),
		Font = Ui.Bold,
		TextColor3 = C.gold,
		TextStrokeTransparency = 0.4,
		Parent = root,
	})
	local msgToken = 0
	local function say(text, color)
		msgToken += 1
		local my = msgToken
		message.Text = text
		message.TextColor3 = color or C.gold
		task.delay(2.5, function()
			if msgToken == my then
				message.Text = ""
			end
		end)
	end

	------------------------------------------------------------------ drawing
	local tab = "Mouth"
	local tabButtons = {}
	local busy = false

	local function biomeName(id)
		for _, area in pairs(Config.Areas) do
			for _, b in ipairs(area.biomes) do
				if b.id == id then
					return b.name
				end
			end
		end
		return id
	end

	local function draw()
		local st = App.state
		if not st then
			return
		end
		local stage = st.area
		dnaLabel.Text = st.dna .. " DNA"
		local unlocked = {}
		for _, id in ipairs(st.unlocked) do
			unlocked[id] = true
		end
		for name, b in pairs(tabButtons) do
			Ui.setStyle(b, name == tab and "primary" or "ghost")
		end

		for _, c in ipairs(cards:GetChildren()) do
			if c:IsA("Frame") then
				c:Destroy()
			end
		end
		local n = 0
		for _, def in ipairs(Parts.list) do
			if def.cat == tab and def.stages[stage] then
				n += 1
				local have = Parts.count(st.parts, def.id)
				local locked = def.biome and not unlocked[def.id]
				local card = Ui.make("Frame", {
					Size = UDim2.new(1, 0, 0, 92),
					BackgroundColor3 = C.panel2,
					BackgroundTransparency = locked and 0.6 or 0.2,
					BorderSizePixel = 0,
					LayoutOrder = n,
					Parent = cards,
				})
				Ui.corner(card, 12)
				Ui.label(def.name, 20, {
					Font = Ui.Head,
					Position = UDim2.fromOffset(12, 6),
					Size = UDim2.new(1, -140, 0, 24),
					TextXAlignment = Enum.TextXAlignment.Left,
					TextColor3 = locked and C.dim or C.text,
					Parent = card,
				})
				local info = def.desc
				local s = statText(def.stats)
				Ui.label(info .. (s ~= "" and ("\n<font color=\"#78E6B4\">" .. s .. "</font>") or ""), 13, {
					Position = UDim2.fromOffset(12, 32),
					Size = UDim2.new(1, -140, 0, 54),
					TextXAlignment = Enum.TextXAlignment.Left,
					TextYAlignment = Enum.TextYAlignment.Top,
					TextWrapped = true,
					RichText = true,
					TextColor3 = C.dim,
					Parent = card,
				})
				local btnText, style, enabled
				if locked then
					btnText, style, enabled = "Find in\n" .. biomeName(def.biome), "ghost", false
				elseif have >= def.max then
					btnText, style, enabled = def.cat == "Mouth" and "Equipped" or ("Owned " .. have .. "/" .. def.max), "ghost", false
				else
					local can = st.dna >= def.cost
					btnText = (def.cost == 0 and "Free" or (def.cost .. " DNA")) .. (def.max > 1 and ("\n" .. have .. "/" .. def.max) or "")
					style, enabled = can and "primary" or "ghost", can
				end
				local b = Ui.button(btnText, {
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, -10, 0.5, 0),
					Size = UDim2.fromOffset(118, 64),
					TextSize = 17,
					TextWrapped = true,
					Parent = card,
				}, function()
					if enabled then
						Editor.request("add", def.id)
					elseif not locked and have < def.max then
						say("Not enough DNA. Eat and hunt to earn more.", C.danger)
					end
				end, style)
				b.TextColor3 = enabled and Ui.STYLES.primary.text or C.dim
			end
		end

		-- Owned parts with remove buttons.
		for _, c in ipairs(owned:GetChildren()) do
			if c:IsA("Frame") then
				c:Destroy()
			end
		end
		local seen = {}
		for i, id in ipairs(st.parts) do
			local def = Parts.byId[id]
			if def and not seen[id] then
				seen[id] = true
				local count = Parts.count(st.parts, id)
				local rowF = Ui.make("Frame", {
					Size = UDim2.new(1, -8, 0, 34),
					BackgroundColor3 = C.panel2,
					BackgroundTransparency = 0.35,
					BorderSizePixel = 0,
					LayoutOrder = i,
					Parent = owned,
				})
				Ui.corner(rowF, 8)
				Ui.label(def.name .. (count > 1 and ("  x" .. count) or ""), 15, {
					Position = UDim2.fromOffset(10, 0),
					Size = UDim2.new(1, -90, 1, 0),
					TextXAlignment = Enum.TextXAlignment.Left,
					Parent = rowF,
				})
				if def.cat ~= "Mouth" then
					Ui.button("Remove", {
						AnchorPoint = Vector2.new(1, 0.5),
						Position = UDim2.new(1, -4, 0.5, 0),
						Size = UDim2.fromOffset(76, 26),
						TextSize = 14,
						Parent = rowF,
					}, function()
						Editor.request("remove", id)
					end, "danger")
				end
			end
		end

		local stats = st.stats
		statsLabel.Text = string.format(
			"<b>Health</b> %d   <b>Speed</b> %d   <b>Bite</b> %d\n<b>Defense</b> %d%%   <b>Healing</b> %.1f\n<b>Diet</b> %s   <b>Parts</b> %d / %d",
			stats.hp, stats.speed, stats.bite, math.floor(stats.def * 100), stats.regen,
			stats.diet == "herb" and "plants" or (stats.diet == "carn" and "meat" or "plants and meat"),
			#st.parts, Config.MaxParts
		)
		local creature = st.stage == "creature"
		lifeTitle.Visible = creature
		lifeRow.Visible = creature
		for key, b in pairs(lifeButtons) do
			Ui.setStyle(b, key == st.life and "primary" or "ghost")
		end
	end

	for i, cat in ipairs(Parts.Categories) do
		tabButtons[cat] = Ui.button(cat, { TextSize = 17, LayoutOrder = i, Parent = tabs }, function()
			tab = cat
			draw()
		end, "ghost")
	end

	function Editor.request(action, arg)
		if busy then
			return
		end
		busy = true
		local ok, result = pcall(function()
			return { App.remotes.EditPart:InvokeServer(action, arg) }
		end)
		busy = false
		if not ok then
			say("Something went wrong. Try again.", C.danger)
			return
		end
		local success, payload = result[1], result[2]
		if success then
			App.setState(payload)
			if action == "add" then
				App.Fx.play("Evolve", 0.5, 1.3)
				say("Added " .. Parts.byId[arg].name .. "!", C.accent)
			elseif action == "remove" then
				say("Removed. Half the DNA comes back.", C.dim)
			elseif action == "life" then
				say("You are now a " .. Config.Life[arg].name .. " creature. " .. Config.Life[arg].desc, C.accent)
			end
		else
			say(tostring(payload), C.danger)
		end
	end

	App.on("state", function()
		if root.Visible then
			draw()
		end
	end)

	-- The free space between the panels: its middle (-1 left to 1 right, scaled by the
	-- screen's shape) and half its width, both measured in half screen heights.
	function Editor.gap()
		local vp = workspace.CurrentCamera.ViewportSize
		local left = mine.AbsolutePosition.X + mine.AbsoluteSize.X
		local right = shop.AbsolutePosition.X
		local inset = root.AbsolutePosition.X + root.AbsoluteSize.X / 2
		return ((left + right) / 2 - inset) / (vp.Y / 2), math.max(0.2, (right - left) / vp.Y)
	end

	function Editor.show(on)
		root.Visible = on
		if on then
			tab = "Mouth"
			draw()
		end
	end

	return Editor
end

return Editor
