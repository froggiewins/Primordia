-- Primordia (Roblox) the change between menus, stages and the editor: living cells multiply until they
-- fill the screen, the scene changes behind them, and they swim apart again.
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Transition = {}

local CELLS = { Color3.fromRGB(9, 38, 48), Color3.fromRGB(12, 50, 58), Color3.fromRGB(15, 62, 66), Color3.fromRGB(10, 44, 60) }
local COLS, ROWS = 8, 5

function Transition.init(App)
	local Ui = App.Ui
	local busy = false
	local root = Ui.make("Frame", { Name = "Transition", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 100, ClipsDescendants = true, Active = true, Parent = App.gui })
	local cells = {}
	for i = 0, COLS * ROWS - 1 do
		local f = Ui.make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), BorderSizePixel = 0, BackgroundColor3 = CELLS[i % #CELLS + 1], ZIndex = 1 + i % 3, Parent = root })
		Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = f })
		Ui.make("UIStroke", { Color = Color3.fromRGB(95, 224, 181), Thickness = 2, Transparency = 0.65, Parent = f })
		local core = Ui.make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.42, 0.45), Size = UDim2.fromScale(0.26, 0.26), BorderSizePixel = 0, BackgroundColor3 = Color3.fromRGB(95, 224, 181), BackgroundTransparency = 0.82, Parent = f })
		Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = core })
		cells[i + 1] = { f = f, x = i % COLS, y = math.floor(i / COLS) }
	end
	local title = Ui.label("", 54, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.46), Size = UDim2.fromScale(0.9, 0.16), Font = Ui.Head, TextTransparency = 1, ZIndex = 10, Parent = root })
	local under = Ui.label("", 20, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.57), Size = UDim2.fromScale(0.9, 0.08), TextColor3 = Ui.C.accent, TextTransparency = 1, ZIndex = 10, Parent = root })

	-- Grow (or shrink) every cell. They start near the middle and spread outwards.
	local function sweep(open, time)
		local size = root.AbsoluteSize
		local big = math.max(size.X / COLS, size.Y / ROWS) * 1.75
		local t0 = os.clock()
		for _, c in ipairs(cells) do
			c.d = math.sqrt(((c.x + 0.5) / COLS - 0.5) ^ 2 + ((c.y + 0.5) / ROWS - 0.5) ^ 2) / 0.71
			c.r = math.random()
		end
		while true do
			local t = (os.clock() - t0) / time
			for _, c in ipairs(cells) do
				local k = math.clamp((t - (open and 1 - c.d or c.d) * 0.4 - c.r * 0.1) / 0.5, 0, 1)
				k = open and (1 - k) ^ 2 or 1 - (1 - k) ^ 3
				local w = math.sin(os.clock() * 7 + c.r * 9) * 0.04 * k
				c.f.Size = UDim2.fromOffset(big * k * (1 + w), big * k * (1 - w))
				c.f.Position = UDim2.fromOffset(((c.x + 0.5) / COLS) * size.X + math.sin(os.clock() * 2 + c.r * 6) * 8, ((c.y + 0.5) / ROWS) * size.Y + math.cos(os.clock() * 2 + c.r * 6) * 8)
			end
			if t >= 1 then
				break
			end
			RunService.RenderStepped:Wait()
		end
	end

	-- text, sub: shown while covered (nil for a quick change). change() runs behind the cells and may wait.
	function Transition.play(text, sub, change)
		if busy then
			return false
		end
		busy = true
		task.spawn(function()
			local quick = text == nil
			root.Visible = true
			title.Text, under.Text = text or "", sub or ""
			App.Fx.play("Evolve", quick and 0.18 or 0.35, quick and 1.7 or 0.9)
			sweep(false, quick and 0.42 or 0.75)
			-- Nothing shows through the corners between cells while the scene changes.
			root.BackgroundColor3, root.BackgroundTransparency = CELLS[1], 0
			if not quick then
				title.Position = UDim2.fromScale(0.5, 0.49)
				TweenService:Create(title, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { TextTransparency = 0, Position = UDim2.fromScale(0.5, 0.46) }):Play()
				TweenService:Create(under, TweenInfo.new(0.5), { TextTransparency = 0 }):Play()
			end
			local t = os.clock()
			local ok, err = pcall(change)
			if not ok then
				warn("Primordia:", err)
			end
			local left = (quick and 0.12 or 1.1) - (os.clock() - t)
			if left > 0 then
				task.wait(left)
			end
			TweenService:Create(title, TweenInfo.new(0.2), { TextTransparency = 1 }):Play()
			TweenService:Create(under, TweenInfo.new(0.2), { TextTransparency = 1 }):Play()
			root.BackgroundTransparency = 1
			sweep(true, quick and 0.45 or 0.8)
			root.Visible = false
			busy = false
		end)
		return true
	end
	function Transition.busy()
		return busy
	end
	return Transition
end

return Transition
