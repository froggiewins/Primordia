-- Primordia (Roblox) scenery: draws the web version's trees, rocks, corals, nests and food on the
-- server's invisible markers. Only what is near the camera is shown, so phones keep up.
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Models = require(script.Parent:WaitForChild("Models"))

local Scenery = {}
Scenery.range = 260

local folder = Instance.new("Folder")
folder.Name = "PrimordiaScenery"
folder.Parent = workspace

local props, foods = {}, {} -- [marker] = { items, shown }

local function tintsOf(marker)
	local c = marker:GetAttribute("Tint")
	return c and { leaf = c, coral = c, algae = c, pattern = c } or {}
end

local function layout(marker, rec)
	local k = marker:GetAttribute("Scale") or 1
	local base = marker.CFrame * CFrame.new(0, -(marker:GetAttribute("Sink") or 0), 0)
	if marker:GetAttribute("Flip") then
		base *= CFrame.Angles(math.pi, 0, 0)
	end
	for _, it in ipairs(rec.items) do
		it.part.Size = it.size * k
		it.part.CFrame = base * CFrame.new(it.center * k)
	end
end

local function show(rec, on)
	if rec.shown ~= on then
		rec.shown = on
		for _, it in ipairs(rec.items) do
			it.part.Parent = on and folder or nil
		end
	end
end

local function build(marker, rec)
	rec.items = Models.get(marker:GetAttribute("Model"), tintsOf(marker))
	rec.shown = false
	if not marker.Parent then
		return
	end
	if marker:GetAttribute("Fit") then
		-- Food: scaled to a set size, and it bobs and turns.
		local lo, hi = Vector3.one * 1e9, Vector3.one * -1e9
		for _, it in ipairs(rec.items) do
			lo, hi = lo:Min(it.center - it.size / 2), hi:Max(it.center + it.size / 2)
		end
		local d = hi - lo
		local k = marker:GetAttribute("Fit") / math.max(d.X, d.Y, d.Z)
		rec.mid = (lo + hi) / 2 * k
		for _, it in ipairs(rec.items) do
			it.part.Size = it.size * k
			it.center *= k
			it.part.CastShadow = false
		end
	else
		layout(marker, rec)
	end
end

local function forget(list, marker)
	local rec = list[marker]
	list[marker] = nil
	if rec and rec.items then
		for _, it in ipairs(rec.items) do
			it.part:Destroy()
		end
	end
end

function Scenery.start()
	local function add(list)
		return function(m)
			local rec = { seed = math.random() * 6 }
			list[m] = rec
			if list == props then
				m:GetAttributeChangedSignal("Scale"):Connect(function()
					if rec.items then
						layout(m, rec)
					end
				end)
				m:GetAttributeChangedSignal("Tint"):Connect(function()
					if rec.items and list[m] then
						forget(list, m)
						rec.items = nil
						list[m] = rec
					end
				end)
			end
		end
	end
	for tag, list in pairs({ PrimordiaProp = props, PrimordiaFood = foods }) do
		for _, m in ipairs(CollectionService:GetTagged(tag)) do
			if m:IsDescendantOf(workspace) then
				add(list)(m)
			end
		end
		CollectionService:GetInstanceAddedSignal(tag):Connect(add(list))
		CollectionService:GetInstanceRemovedSignal(tag):Connect(function(m)
			forget(list, m)
		end)
	end

	task.spawn(function()
		while true do
			task.wait(0.2)
			local cp = workspace.CurrentCamera.CFrame.Position
			local queue = {}
			for _, list in ipairs({ foods, props }) do
				local range = list == foods and math.min(150, Scenery.range) or Scenery.range
				for m, rec in pairs(list) do
					local d = (m.Position - cp).Magnitude
					local on = d < range + (rec.shown and 15 or 0)
					if rec.items then
						show(rec, on)
					elseif on and not rec.busy then
						queue[#queue + 1] = { m, rec, d }
					end
				end
			end
			-- Nearest first.
			table.sort(queue, function(a, b)
				return a[3] < b[3]
			end)
			for i = 1, math.min(#queue, 40) do
				local m, rec = queue[i][1], queue[i][2]
				rec.busy = true
				local ok, err = pcall(build, m, rec)
				rec.busy = false
				if not ok then
					rec.items = {}
					warn("Primordia: scenery could not be drawn:", err)
				elseif props[m] ~= rec and foods[m] ~= rec then
					for _, it in ipairs(rec.items) do
						it.part:Destroy()
					end
				else
					show(rec, true)
				end
				Models.breathe()
			end
		end
	end)

	RunService.PreRender:Connect(function()
		local t = os.clock()
		for m, rec in pairs(foods) do
			if rec.shown and rec.mid then
				local a = t * 0.8 + rec.seed
				local base = CFrame.new(m.Position + Vector3.new(0, math.sin(a * 1.6) * 0.2, 0)) * CFrame.Angles(0, a, 0) * CFrame.new(-rec.mid)
				for _, it in ipairs(rec.items) do
					it.part.CFrame = base * CFrame.new(it.center)
				end
			end
		end
	end)
end

return Scenery
