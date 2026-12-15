-- Primordia (Roblox) creature editor: buy parts, change colors, skin and way of life, and shape the
-- creature by hand (see EditorTools). Changes are sent to the server, which checks and charges for them.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Primordia")
local Genome = require(Shared:WaitForChild("Genome"))
local Catalog = require(Shared:WaitForChild("Catalog"))
local Tools = require(script.Parent:WaitForChild("EditorTools"))

local Editor = {}

local SWATCHES = {
	"#5fbf9e", "#4c99e6", "#8c66d9", "#e673a6", "#e6594d", "#f29940", "#f2d959", "#8ccc59",
	"#735940", "#99998c", "#33404d", "#ebebe0", "#b04a3a", "#2f6b4f", "#c8a15a", "#1f2430",
}

function Editor.init(App)
	local Ui = App.Ui
	local C = Ui.C
	local Config = App.Config

	local root = Ui.make("Frame", {
		Name = "Editor",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 10,
		Parent = App.gui,
	})

	------------------------------------------------------------------ right: parts
	local shop = Ui.panel({
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 26),
		Size = UDim2.fromOffset(380, 660),
		Parent = root,
	})
	Ui.autoScale(shop, 1250, 790, 0.45, 1.1)
	Ui.pad(shop, 16)
	Ui.label("Parts", 32, { Font = Ui.Head, Size = UDim2.new(1, 0, 0, 36), TextXAlignment = Enum.TextXAlignment.Left, Parent = shop })
	local dnaLabel = Ui.label("", 22, {
		Font = Ui.Head,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 4),
		Size = UDim2.fromOffset(180, 28),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = C.dna,
		Parent = shop,
	})
	local tabs = Ui.make("Frame", { Position = UDim2.fromOffset(0, 44), Size = UDim2.new(1, 0, 0, 72), BackgroundTransparency = 1, Parent = shop })
	Ui.make("UIGridLayout", { CellSize = UDim2.new(1 / 5, -5, 0, 32), CellPadding = UDim2.fromOffset(5, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = tabs })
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
		Size = UDim2.fromOffset(300, 660),
		Parent = root,
	})
	Ui.autoScale(mine, 1250, 790, 0.45, 1.1)
	Ui.pad(mine, 16)
	local function heading(text, y)
		return Ui.label(text, 15, { Font = Ui.Bold, Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, 18), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = C.accent, Parent = mine })
	end
	Ui.label("Your Creature", 28, { Font = Ui.Head, Size = UDim2.new(1, 0, 0, 32), TextXAlignment = Enum.TextXAlignment.Left, Parent = mine })
	local statsLabel = Ui.label("", 15, {
		Position = UDim2.fromOffset(0, 38),
		Size = UDim2.new(1, 0, 0, 128),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		RichText = true,
		Parent = mine,
	})

	local colorKey = "color"
	heading("Color", 172)
	local which = Ui.make("Frame", { Position = UDim2.fromOffset(0, 194), Size = UDim2.new(1, 0, 0, 32), BackgroundTransparency = 1, Parent = mine })
	Ui.list(which, 6, Enum.FillDirection.Horizontal)
	local colorButtons = {}
	for i, q in ipairs({ { "color", "Body" }, { "color2", "Stripes" }, { "part", "Part" } }) do
		colorButtons[q[1]] = Ui.button(q[2], { Size = UDim2.new(1 / 3, -4, 1, 0), TextSize = 16, LayoutOrder = i, Parent = which }, function()
			colorKey = q[1]
			Editor.draw()
		end, "ghost")
	end
	local swatches = Ui.make("Frame", { Position = UDim2.fromOffset(0, 234), Size = UDim2.new(1, 0, 0, 62), BackgroundTransparency = 1, Parent = mine })
	Ui.make("UIGridLayout", { CellSize = UDim2.fromOffset(28, 28), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = swatches })
	for i, c in ipairs(SWATCHES) do
		local b = Ui.make("TextButton", { Text = "", AutoButtonColor = true, BackgroundColor3 = Color3.fromHex(c), LayoutOrder = i, Parent = swatches })
		Ui.corner(b, 8)
		b.Activated:Connect(function()
			App.Fx.play("Click", 0.5)
			Editor.paint(c)
		end)
	end

	local skinTitle = heading("Skin", 308)
	local skinRow = Ui.make("Frame", { Position = UDim2.fromOffset(0, 330), Size = UDim2.new(1, 0, 0, 72), BackgroundTransparency = 1, Parent = mine })
	Ui.make("UIGridLayout", { CellSize = UDim2.new(1 / 3, -4, 0, 33), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = skinRow })
	local skinButtons = {}
	for i, key in ipairs(Genome.SKINS) do
		skinButtons[key] = Ui.button(Genome.SKIN_NAMES[key], { TextSize = 16, LayoutOrder = i, Parent = skinRow }, function()
			Editor.change(function(gen)
				gen.skin = key
			end)
		end, "ghost")
	end
	local lifeTitle = heading("Way of life", 414)
	local lifeRow = Ui.make("Frame", { Position = UDim2.fromOffset(0, 436), Size = UDim2.new(1, 0, 0, 36), BackgroundTransparency = 1, Parent = mine })
	Ui.list(lifeRow, 6, Enum.FillDirection.Horizontal)
	local lifeButtons = {}
	for i, key in ipairs({ "solo", "pack", "hive" }) do
		lifeButtons[key] = Ui.button(Config.Life[key].name, { Size = UDim2.new(1 / 3, -4, 1, 0), TextSize = 18, LayoutOrder = i, Parent = lifeRow }, function()
			Editor.send("life", key)
		end, "ghost")
	end
	local undoRow = Ui.make("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, -66), Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 1, Parent = mine })
	Ui.list(undoRow, 6, Enum.FillDirection.Horizontal)
	local undoBtn = Ui.button("Undo", { Size = UDim2.new(0.5, -3, 1, 0), TextSize = 18, LayoutOrder = 1, Parent = undoRow }, function()
		Editor.undo(false)
	end, "secondary")
	local redoBtn = Ui.button("Redo", { Size = UDim2.new(0.5, -3, 1, 0), TextSize = 18, LayoutOrder = 2, Parent = undoRow }, function()
		Editor.undo(true)
	end, "secondary")
	Ui.button("Done", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 56), TextSize = 28, Parent = mine }, function()
		App.closeEditor()
	end, "primary")

	------------------------------------------------------------------ middle: tools for what is picked
	local middle = Ui.make("Frame", { AnchorPoint = Vector2.new(0.5, 1), BackgroundTransparency = 1, Size = UDim2.fromOffset(470, 150), Parent = root })
	local middleScale = Ui.make("UIScale", { Parent = middle })
	local message = Ui.label("", 20, {
		Size = UDim2.new(1, 0, 0, 48),
		Font = Ui.Bold,
		TextColor3 = C.gold,
		TextStrokeTransparency = 0.4,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Bottom,
		Parent = middle,
	})
	local tray = Ui.make("Frame", { Position = UDim2.fromOffset(0, 56), Size = UDim2.new(1, 0, 0, 90), BackgroundTransparency = 1, Parent = middle })
	Ui.make("UIGridLayout", { CellSize = UDim2.fromOffset(88, 40), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center, Parent = tray })
	local trayButtons = {}
	local hint = ""
	local msgToken = 0
	local function showHint()
		message.Text = hint
		message.TextColor3 = C.text
	end
	local function say(text, color)
		msgToken += 1
		local my = msgToken
		message.Text = text
		message.TextColor3 = color or C.gold
		task.delay(2.5, function()
			if msgToken == my then
				showHint()
			end
		end)
	end
	Tools.say = function(t)
		say(t, C.danger)
	end

	local function partChange(fn)
		return function()
			local sel = Tools.selected
			if sel and sel.part then
				Editor.change(function(gen)
					fn(gen.parts[sel.part], gen, sel.part)
				end)
			end
		end
	end
	local function grow(key, k, lo, hi)
		return partChange(function(p)
			p[key] = math.clamp((p[key] or 1) * k, lo, hi)
		end)
	end
	local function turn(a)
		return partChange(function(p)
			if Catalog.Parts[p.t].leg or Catalog.Parts[p.t].arm then
				say("Legs and arms pose themselves.")
				return
			end
			p.rot = ((p.rot or 0) + a) % (math.pi * 2)
		end)
	end
	local function thick(k)
		return function()
			local sel = Tools.selected
			if sel and sel.spine then
				Editor.change(function()
					Tools.thick(sel.spine, k)
				end)
			end
		end
	end
	for i, q in ipairs({
		{ "part", "Bigger", grow("s", 1.12, 0.5, 2.5) }, { "part", "Longer", grow("sl", 1.15, 0.35, 3) }, { "part", "Wider", grow("sw", 1.15, 0.35, 2.5) },
		{ "part", "Turn left", turn(math.pi / 12) }, { "part", "One side", partChange(function(p, gen)
			if p.m then
				p.m = false
			elseif math.abs(p.o[3]) <= 0.1 then
				say("Drag it off the middle first.")
			elseif Editor.dna() < Catalog.Parts[p.t].c then
				say("Not enough DNA.", C.danger)
			elseif Genome.complexity(gen) >= Genome.CAP[Tools.stage] then
				say("Too many parts.", C.danger)
			else
				p.m = true
			end
		end), "mirror" },
		{ "part", "Smaller", grow("s", 1 / 1.12, 0.5, 2.5) }, { "part", "Shorter", grow("sl", 1 / 1.15, 0.35, 3) }, { "part", "Thinner", grow("sw", 1 / 1.15, 0.35, 2.5) },
		{ "part", "Turn right", turn(-math.pi / 12) }, { "part", "Remove", partChange(function(_, gen, i)
			table.remove(gen.parts, i)
			Tools.select(nil)
			say("Removed. You get its DNA back.", C.dim)
		end), "remove" },
		{ "spine", "Thicker", thick(1.12) }, { "spine", "Thinner", thick(1 / 1.12) },
	}) do
		trayButtons[i] = { kind = q[1], key = q[4], b = Ui.button(q[2], { TextSize = 16, LayoutOrder = i, Visible = false, Parent = tray }, q[3], q[4] == "remove" and "danger" or "secondary") }
	end

	------------------------------------------------------------------ the design being edited
	local undo, redo = {}, {}
	local saved -- the server's copy
	local sending, again = false, false

	function Editor.dna()
		local st = App.state
		return st.dna + Genome.cost(st.gen) - Genome.cost(Tools.gen)
	end
	Tools.canAfford = function(price, more)
		return Editor.dna() >= price and Genome.complexity(Tools.gen) + more <= Genome.CAP[Tools.stage]
	end

	local function remember()
		undo[#undo + 1] = Genome.encode(Tools.gen)
		if #undo > 60 then
			table.remove(undo, 1)
		end
		redo = {}
	end
	Tools.onStart = remember

	local function commit()
		if not Genome.hasMouth(Tools.gen) then
			say("Your creature needs a mouth.", C.danger)
			Editor.draw()
			return
		end
		Editor.draw()
		if sending then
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
					say(ok and tostring(payload) or "Something went wrong. Try again.", C.danger)
					if saved and root.Visible then
						Tools.gen = Genome.clone(saved)
						Tools.select(nil)
						Tools.refresh()
					end
				end
			until not again
			sending = false
			Editor.draw()
		end)
	end
	Tools.onChange = commit

	-- Change the design with a function, remembering the old one for undo.
	function Editor.change(fn)
		remember()
		fn(Tools.gen)
		Tools.refresh()
		commit()
	end

	function Editor.undo(forward)
		local from, to = forward and redo or undo, forward and undo or redo
		local now, text = Genome.encode(Tools.gen), nil
		repeat
			text = table.remove(from)
		until text ~= now
		if not text then
			say(forward and "Nothing to redo." or "Nothing to undo.", C.dim)
			return
		end
		to[#to + 1] = now
		Tools.gen = Genome.decode(text)
		Tools.select(nil)
		Tools.refresh()
		commit()
	end

	function Editor.paint(c)
		local sel = Tools.selected
		if colorKey == "part" then
			if not (sel and sel.part) then
				say("Pick a part on your creature first.")
				return
			end
			Editor.change(function(gen)
				gen.parts[sel.part].col = c
			end)
		else
			Editor.change(function(gen)
				gen[colorKey] = c
			end)
		end
	end

	function Editor.add(t)
		local d = Catalog.Parts[t]
		local trial = Genome.clone(Tools.gen)
		local made = Genome.put(trial, t, Tools.stage)
		local n = 0
		for _, p in ipairs(made) do
			n += Genome.count(p)
		end
		if d.c * n > Editor.dna() then
			say("Not enough DNA. Eat and hunt to earn more.", C.danger)
			return
		end
		if Genome.complexity(trial) > Genome.CAP[Tools.stage] then
			say("Too many parts. Remove something first.", C.danger)
			return
		end
		remember()
		Tools.gen = trial
		Tools.select({ part = #trial.parts })
		Tools.refresh()
		App.Fx.play("Evolve", 0.5, 1.3)
		say(d.n .. " added. Drag it where you want it.", C.accent)
		commit()
	end

	-- Way of life goes straight to the server.
	function Editor.send(action, arg)
		local ok, success, payload = pcall(function()
			return App.remotes.EditPart:InvokeServer(action, arg)
		end)
		if ok and success then
			App.setState(payload)
			say("You are now a " .. Config.Life[arg].name .. " creature. " .. Config.Life[arg].desc, C.accent)
		else
			say(ok and tostring(payload) or "Something went wrong. Try again.", C.danger)
		end
	end

	-- False if the creature can't be finished yet.
	function Editor.finish()
		if not Genome.hasMouth(Tools.gen) then
			say("Your creature needs a mouth.", C.danger)
			return false
		end
		local t = 0
		while sending and t < 5 do
			t += task.wait()
		end
		return true
	end

	------------------------------------------------------------------ drawing
	local tab
	local tabButtons = {}
	local cardList = {}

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

	local function unlockedSet()
		local u = {}
		for _, id in ipairs(App.state.unlocked) do
			u[id] = true
		end
		return u
	end

	local function drawCards()
		for _, c in ipairs(cards:GetChildren()) do
			if c:IsA("Frame") then
				c:Destroy()
			end
		end
		cardList = {}
		local stage, unlocked = Tools.stage, unlockedSet()
		for n, t in ipairs(Catalog.Order) do
			local d = Catalog.Parts[t]
			if d.cat == tab and Genome.usable(t, stage) then
				local locked = Genome.isLocked(t, unlocked)
				local card = Ui.make("Frame", {
					Size = UDim2.new(1, 0, 0, 78),
					BackgroundColor3 = C.panel2,
					BackgroundTransparency = locked and 0.6 or 0.2,
					BorderSizePixel = 0,
					LayoutOrder = n,
					Parent = cards,
				})
				Ui.corner(card, 12)
				Ui.label(d.n, 19, { Font = Ui.Head, Position = UDim2.fromOffset(12, 5), Size = UDim2.new(1, -128, 0, 24), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = locked and C.dim or C.text, Parent = card })
				Ui.label(Genome.describe(t, stage), 13, {
					Position = UDim2.fromOffset(12, 30),
					Size = UDim2.new(1, -128, 0, 44),
					TextXAlignment = Enum.TextXAlignment.Left,
					TextYAlignment = Enum.TextYAlignment.Top,
					TextWrapped = true,
					TextColor3 = C.dim,
					Parent = card,
				})
				local b = Ui.button(locked and ("Find in\n" .. biomeName(Genome.FoundIn[t])) or ("Add\n" .. d.c .. " DNA"), {
					AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(106, 58), TextSize = 16, TextWrapped = true, Parent = card,
				}, function()
					if not locked then
						Editor.add(t)
					end
				end, "ghost")
				cardList[#cardList + 1] = { b = b, cost = d.c, locked = locked }
			end
		end
	end

	function Editor.draw()
		local st, gen = App.state, Tools.gen
		if not st or not gen or not root.Visible then
			return
		end
		local stage = Tools.stage
		local dna = Editor.dna()
		dnaLabel.Text = dna .. " DNA"
		for name, b in pairs(tabButtons) do
			Ui.setStyle(b, name == tab and "primary" or "ghost")
		end
		for _, c in ipairs(cardList) do
			Ui.setStyle(c.b, not c.locked and dna >= c.cost and "primary" or "ghost")
		end
		local s = Genome.stats(gen, stage, st.life)
		local lines = {
			string.format("<b>Health</b> %d   <b>Speed</b> %d   <b>Bite</b> %d", s.hp, s.speed, s.bite),
			string.format("<b>Defense</b> %d%%   <b>Healing</b> %.1f", s.def * 100, s.regen),
			"<b>Eats</b> " .. (not Genome.hasMouth(gen) and "nothing, add a mouth" or s.diet == "herb" and "plants" or s.diet == "carn" and "meat" or "plants and meat"),
			string.format("<b>Parts</b> %d / %d", Genome.complexity(gen), Genome.CAP[stage]) .. (stage ~= "cell" and string.format("   <b>Spine</b> %d / 14", #gen.spine) or ""),
		}
		local extra = {}
		for _, q in ipairs({ { "poison", "Poison %.1f" }, { "thorns", "Thorns %d" }, { "crit", "Critical %d%%", 100 }, { "drain", "Life steal %d%%", 100 }, { "stealth", "Stealth %d%%", 100 }, { "reach", "Food reach +%.1f" } }) do
			if s[q[1]] > 0 then
				extra[#extra + 1] = string.format(q[2], s[q[1]] * (q[3] or 1))
			end
		end
		lines[#lines + 1] = '<font color="#78E6B4">' .. table.concat(extra, "   ") .. "</font>"
		statsLabel.Text = table.concat(lines, "\n")

		local body = stage ~= "cell"
		for k, b in pairs(colorButtons) do
			b.Text = k == "color2" and not body and "Core" or k == "color" and "Body" or k == "part" and "Part" or "Stripes"
			Ui.setStyle(b, k == colorKey and "primary" or "ghost")
		end
		skinTitle.Visible, skinRow.Visible = body, body
		for k, b in pairs(skinButtons) do
			Ui.setStyle(b, k == gen.skin and "primary" or "ghost")
		end
		lifeTitle.Visible, lifeRow.Visible = body, body
		for k, b in pairs(lifeButtons) do
			Ui.setStyle(b, k == st.life and "primary" or "ghost")
		end
		Ui.setStyle(undoBtn, #undo > 0 and "secondary" or "ghost")
		Ui.setStyle(redoBtn, #redo > 0 and "secondary" or "ghost")

		local sel = Tools.selected
		local p = sel and sel.part and gen.parts[sel.part]
		for _, q in ipairs(trayButtons) do
			q.b.Visible = (q.kind == "part" and p ~= nil and p ~= false) or (q.kind == "spine" and sel ~= nil and sel.spine ~= nil)
			if q.key == "mirror" and p then
				q.b.Text = p.m and "One side" or "Both sides"
			end
		end
		hint = p and Catalog.Parts[p.t].n .. ": drag it to move it."
			or sel and sel.spine and "Drag the body to bend it."
			or body and "Drag the body to bend it. Pull a yellow ball to stretch it. Drag parts to move them."
			or "Drag parts to move them."
		if message.TextColor3 == C.text or message.Text == "" then
			showHint()
		end
	end

	Tools.onSelect = function()
		Editor.draw()
	end

	App.on("state", function()
		if root.Visible then
			Editor.draw()
		end
	end)

	-- The free space between the panels: its middle (-1 left to 1 right, scaled by the
	-- screen's shape) and half its width, both measured in half screen heights.
	function Editor.gap()
		local vp = workspace.CurrentCamera.ViewportSize
		local left = mine.AbsolutePosition.X + mine.AbsoluteSize.X
		local right = shop.AbsolutePosition.X
		local zero = root.AbsolutePosition.X
		middle.Position = UDim2.new(0, (left + right) / 2 - zero, 1, -14)
		middleScale.Scale = math.clamp(math.min((right - left - 10) / 470, vp.Y / 700), 0.4, 1.1)
		return ((left + right) / 2 - zero - root.AbsoluteSize.X / 2) / (vp.Y / 2), math.max(0.2, (right - left) / vp.Y)
	end

	function Editor.show(on)
		if on == root.Visible then
			return
		end
		root.Visible = on
		if on then
			local st = App.state
			Tools.stage = st.area
			saved = st.gen
			Tools.gen = Genome.clone(st.gen)
			undo, redo = {}, {}
			colorKey = "color"
			message.Text = ""
			for _, b in pairs(tabButtons) do
				b:Destroy()
			end
			tabButtons = {}
			for i, cat in ipairs(Genome.Categories[st.area]) do
				tabButtons[cat] = Ui.button(cat, { TextSize = 15, LayoutOrder = i, Parent = tabs }, function()
					tab = cat
					cards.CanvasPosition = Vector2.zero
					drawCards()
					Editor.draw()
				end, "ghost")
			end
			tab = Genome.Categories[st.area][1]
			drawCards()
			Tools.show(true, App.player.Character)
		else
			Tools.show(false)
		end
		Editor.draw()
	end

	return Editor
end

return Editor
