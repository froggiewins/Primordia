-- Primordia (Roblox) world: terrain for the pond, the sea and the island, scenery, food and ages.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Primordia"):WaitForChild("Config"))

local World = {}
World.ready = false
World.food = { cell = {}, sea = {}, land = {} }
World.age = { cell = 1, sea = 1, land = 1 }

local terrain = workspace.Terrain
local rng = Random.new(20261215)
local SEED = 7.31

local folder, propsFolder, foodFolder

local function smooth(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function noise(x, z, f)
	return math.noise(x * f + SEED, z * f - SEED, 0.5)
end

-- A biome value blended with its neighbours near the slice edges.
local function blended(area, x, z, key)
	local i, f, d = Config.sector(area, x, z)
	local n = #area.biomes
	local cur = area.biomes[i][key] or 0
	if f < 0.2 then
		local other = area.biomes[(i - 2) % n + 1][key] or 0
		local w = 0.5 - 0.5 * smooth(f / 0.2)
		return cur * (1 - w) + other * w, i, d
	elseif f > 0.8 then
		local other = area.biomes[i % n + 1][key] or 0
		local w = 0.5 - 0.5 * smooth((1 - f) / 0.2)
		return cur * (1 - w) + other * w, i, d
	end
	return cur, i, d
end

------------------------------------------------------------------ height samplers
-- Each returns ground height, ground material and water height (or nil).
local samplers = {}

samplers.cell = function(x, z)
	local area = Config.Areas.cell
	local h, i, d = blended(area, x, z, "height")
	local rough = blended(area, x, z, "rough")
	local g = h + noise(x, z, 0.03) * rough + noise(x, z, 0.11) * 0.6
	local mat = area.biomes[i].mat
	local r = area.radius
	if d > r - 18 then
		local t = smooth((d - (r - 18)) / 26)
		g = g + t * 36 + noise(x, z, 0.08) * 4 * t
		if t > 0.3 then
			mat = Enum.Material.Rock
		end
	end
	return g, mat, nil
end

samplers.sea = function(x, z)
	local area = Config.Areas.sea
	local depth, i, d = blended(area, x, z, "depth")
	local rough = blended(area, x, z, "rough")
	local b = area.biomes[i]
	local g = -depth + noise(x, z, 0.02) * rough + noise(x, z, 0.09) * 2
	if b.id == "abyss" then
		g -= smooth((d - 80) / 120) * 12
	end
	local mat = b.mat
	-- Shallow sandy middle where you arrive.
	if d < 60 then
		local t = smooth((60 - d) / 40)
		g = g * (1 - t) + (-22 + noise(x, z, 0.05) * 3) * t
		if t > 0.5 then
			mat = Enum.Material.Sand
		end
	end
	local r = area.radius
	if d > r - 30 then
		local t = smooth((d - (r - 30)) / 40)
		g = g * (1 - t) + (8 + noise(x, z, 0.05) * 6) * t
		if t > 0.4 then
			mat = Enum.Material.Rock
		end
	end
	if b.id == "firevents" and noise(x, z, 0.07) > 0.35 then
		mat = Enum.Material.CrackedLava
	end
	return g, mat, area.surfaceY
end

local volcanoPeak
samplers.land = function(x, z)
	local area = Config.Areas.land
	local h, i, d = blended(area, x, z, "height")
	local rough = blended(area, x, z, "rough")
	local b = area.biomes[i]
	local g = 3 + h + noise(x, z, 0.012) * rough * 1.6 + noise(x, z, 0.05) * rough * 0.35
	local mat = b.mat
	if volcanoPeak then
		local dv = Vector2.new(x - volcanoPeak.X, z - volcanoPeak.Z).Magnitude
		if dv < 90 then
			local cone = (1 - dv / 90) ^ 1.4 * 70
			if dv < 14 then
				cone -= (14 - dv) * 1.8
			end
			g += cone
			if dv < 30 then
				mat = Enum.Material.CrackedLava
			end
		end
	end
	if b.id == "desert" and noise(x, z, 0.03) > 0.3 then
		mat = Enum.Material.Sandstone
	elseif b.id == "tundra" and g > 30 then
		mat = Enum.Material.Glacier
	elseif b.id == "jungle" and noise(x, z, 0.06) > 0.35 then
		mat = Enum.Material.Grass
	elseif b.id == "meadow" and noise(x, z, 0.04) > 0.45 then
		mat = Enum.Material.Rock
	end
	-- Fall away into the sea at the edge.
	local r = area.radius
	if d > r * 0.72 then
		local t = smooth((d - r * 0.72) / (r * 0.4))
		g = g * (1 - t) + (-16) * t
	end
	if d < 40 then
		local t = smooth((40 - d) / 30)
		g = g * (1 - t) + 9 * t
		if t > 0.5 then
			mat = Enum.Material.Grass
		end
	end
	if g < 2 and b.id ~= "swamp" and mat ~= Enum.Material.CrackedLava then
		mat = Enum.Material.Sand
	end
	return g, mat, 0
end

------------------------------------------------------------------ terrain writing
local function writeArea(cx, cz, half, y0, y1, sample)
	local x0 = math.floor((cx - half) / 4) * 4
	local z0 = math.floor((cz - half) / 4) * 4
	local x1 = math.ceil((cx + half) / 4) * 4
	local z1 = math.ceil((cz + half) / 4) * 4
	y0 = math.floor(y0 / 4) * 4
	y1 = math.ceil(y1 / 4) * 4
	local ny = (y1 - y0) / 4
	local CH = 64
	local useChannels = true
	for sx = x0, x1 - 1, CH do
		for sz = z0, z1 - 1, CH do
			local ex, ez = math.min(sx + CH, x1), math.min(sz + CH, z1)
			local nx, nz = (ex - sx) / 4, (ez - sz) / 4
			local mats, occ, liq = {}, {}, {}
			for ix = 1, nx do
				local mX, oX, lX = {}, {}, {}
				mats[ix], occ[ix], liq[ix] = mX, oX, lX
				for iy = 1, ny do
					mX[iy], oX[iy], lX[iy] = {}, {}, {}
				end
				for iz = 1, nz do
					local wx = sx + (ix - 0.5) * 4
					local wz = sz + (iz - 0.5) * 4
					local g, mat, water = sample(wx, wz)
					for iy = 1, ny do
						local yb = y0 + (iy - 1) * 4
						local m, o, l = Enum.Material.Air, 0, 0
						if g >= yb + 4 then
							m, o = (g - (yb + 4) > 10) and Enum.Material.Rock or mat, 1
						elseif g > yb then
							m, o = mat, math.max((g - yb) / 4, 0.12)
						end
						if water and water > yb and o < 1 then
							l = math.clamp((water - yb) / 4, 0, 1)
						end
						mX[iy][iz], oX[iy][iz], lX[iy][iz] = m, o, l
					end
				end
			end
			local region = Region3.new(Vector3.new(sx, y0, sz), Vector3.new(ex, y1, ez))
			local done = false
			if useChannels then
				done = pcall(function()
					terrain:WriteVoxelChannels(region, 4, { SolidMaterial = mats, SolidOccupancy = occ, LiquidOccupancy = liq })
				end)
				if not done then
					useChannels = false
				end
			end
			if not done then
				-- Older API: one material per cell, water only where there is no ground.
				for ix = 1, nx do
					for iy = 1, ny do
						for iz = 1, nz do
							if occ[ix][iy][iz] <= 0 and liq[ix][iy][iz] > 0 then
								mats[ix][iy][iz] = Enum.Material.Water
								occ[ix][iy][iz] = liq[ix][iy][iz]
							end
						end
					end
				end
				terrain:WriteVoxels(region, 4, mats, occ)
			end
			task.wait()
		end
	end
end

------------------------------------------------------------------ scenery
local function part(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in pairs(props) do
		if k ~= "mesh" then
			p[k] = v
		end
	end
	if props.mesh then
		local m = Instance.new("SpecialMesh")
		m.MeshType = Enum.MeshType.Sphere
		m.Parent = p
	end
	return p
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.FilterDescendantsInstances = { terrain }
rayParams.IgnoreWater = true

function World.groundAt(x, z, fromY)
	local res = workspace:Raycast(Vector3.new(x, fromY or 160, z), Vector3.new(0, -400, 0), rayParams)
	if res then
		return res.Position.Y, res.Material
	end
	return nil
end

local function newProp(parentFolder, name, pos)
	local m = Instance.new("Model")
	m.Name = name
	m:SetAttribute("Base", pos)
	m.Parent = parentFolder
	return m
end

local function addTo(m, p)
	p.Parent = m
	return p
end

local builders = {}

local function plantColor(base, shift)
	local h, s, v = base:ToHSV()
	return Color3.fromHSV((h + shift) % 1, s, v)
end

builders.tide = function(m, pos, s)
	for i = 1, 3 do
		addTo(m, part({ Size = Vector3.new(0.6, 6 * s + i, 0.6) , CFrame = CFrame.new(pos + Vector3.new(i - 2, (6 * s + i) / 2, (i % 2) - 0.5)) * CFrame.Angles(0, 0, math.rad((i - 2) * 12)),
			Color = Color3.fromRGB(90, 190, 110), mesh = true }))
	end
	addTo(m, part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 3 * s, CFrame = CFrame.new(pos + Vector3.new(2, 0.5, 2)),
		Color = Color3.fromRGB(200, 190, 160), Material = Enum.Material.Pebble }))
end
builders.glow = function(m, pos, s)
	local stalk = 5 * s
	addTo(m, part({ Size = Vector3.new(0.5, stalk, 0.5), CFrame = CFrame.new(pos + Vector3.new(0, stalk / 2, 0)), Color = Color3.fromRGB(60, 70, 130) }))
	addTo(m, part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 1.6 * s, CFrame = CFrame.new(pos + Vector3.new(0, stalk, 0)),
		Color = Color3.fromRGB(90, 230, 255), Material = Enum.Material.Neon }))
	local l = Instance.new("PointLight")
	l.Color = Color3.fromRGB(90, 230, 255)
	l.Range = 14
	l.Brightness = 1.5
	l.Parent = m:FindFirstChildWhichIsA("Part", true)
end
builders.murk = function(m, pos, s)
	addTo(m, part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 4 * s, CFrame = CFrame.new(pos + Vector3.new(0, 1, 0)),
		Color = Color3.fromRGB(140, 200, 60), Material = Enum.Material.Glass, Transparency = 0.4 }))
	addTo(m, part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 2 * s, CFrame = CFrame.new(pos + Vector3.new(2.5, 3, 1)),
		Color = Color3.fromRGB(170, 230, 70), Material = Enum.Material.Glass, Transparency = 0.4 }))
end
builders.vents = function(m, pos, s)
	addTo(m, part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(4 * s, 3 * s, 3 * s), CFrame = CFrame.new(pos + Vector3.new(0, 2 * s, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(50, 40, 40), Material = Enum.Material.Basalt }))
	local top = addTo(m, part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 2 * s, 2 * s), CFrame = CFrame.new(pos + Vector3.new(0, 4 * s, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(255, 120, 40), Material = Enum.Material.Neon }))
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(Color3.fromRGB(255, 200, 150), Color3.fromRGB(90, 80, 80))
	pe.Size = NumberSequence.new(0.8, 3)
	pe.Transparency = NumberSequence.new(0.3, 1)
	pe.Lifetime = NumberRange.new(2, 3)
	pe.Rate = 6
	pe.Speed = NumberRange.new(3, 5)
	pe.EmissionDirection = Enum.NormalId.Right
	pe.Parent = top
end

builders.reef = function(m, pos, s)
	local cols = { Color3.fromRGB(255, 110, 150), Color3.fromRGB(255, 170, 80), Color3.fromRGB(180, 90, 255), Color3.fromRGB(80, 200, 255) }
	for i = 1, 4 do
		local c = cols[rng:NextInteger(1, #cols)]
		local h = rng:NextNumber(3, 8) * s
		local off = Vector3.new(rng:NextNumber(-3, 3), 0, rng:NextNumber(-3, 3))
		addTo(m, part({ Size = Vector3.new(1, h, 1), CFrame = CFrame.new(pos + off + Vector3.new(0, h / 2, 0)) * CFrame.Angles(math.rad(rng:NextNumber(-20, 20)), 0, math.rad(rng:NextNumber(-20, 20))),
			Color = c, mesh = true }))
		addTo(m, part({ Shape = Enum.PartType.Ball, Size = Vector3.one * rng:NextNumber(1.5, 3) * s, CFrame = CFrame.new(pos + off + Vector3.new(0, h, 0)), Color = c }))
	end
end
builders.kelp = function(m, pos, s)
	local h = rng:NextNumber(20, 40) * s
	for i = 0, 3 do
		addTo(m, part({ Size = Vector3.new(0.4, h / 4 + 1, 2), CFrame = CFrame.new(pos + Vector3.new(math.sin(i) * 0.8, h / 8 + i * h / 4, 0)) * CFrame.Angles(0, i * 0.7, math.rad(math.sin(i * 1.7) * 10)),
			Color = Color3.fromRGB(70 + i * 10, 150 + i * 10, 50) }))
	end
end
builders.frozen = function(m, pos, s)
	local h = rng:NextNumber(6, 16) * s
	addTo(m, part({ Size = Vector3.new(rng:NextNumber(4, 9), h, rng:NextNumber(4, 9)), CFrame = CFrame.new(pos + Vector3.new(0, h / 2 - 1, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6), math.rad(8)),
		Color = Color3.fromRGB(190, 235, 255), Material = Enum.Material.Glacier, Transparency = 0.15 }))
end
builders.firevents = builders.vents
builders.abyss = function(m, pos, s)
	local h = rng:NextNumber(3, 6) * s
	addTo(m, part({ Size = Vector3.new(0.4, h, 0.4), CFrame = CFrame.new(pos + Vector3.new(0, h / 2, 0)), Color = Color3.fromRGB(40, 40, 70) }))
	local bulb = addTo(m, part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 1.4 * s, CFrame = CFrame.new(pos + Vector3.new(0, h, 0)),
		Color = Color3.fromRGB(120, 255, 230), Material = Enum.Material.Neon }))
	local l = Instance.new("PointLight")
	l.Color = bulb.Color
	l.Range = 18
	l.Brightness = 2
	l.Parent = bulb
end

local function tree(m, pos, s, trunkCol, leafCol, h, w, leafMat)
	addTo(m, part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(h, 1.6 * s, 1.6 * s), CFrame = CFrame.new(pos + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = trunkCol, Material = Enum.Material.Wood, CanCollide = true }))
	addTo(m, part({ Size = Vector3.new(w, w * 0.7, w), CFrame = CFrame.new(pos + Vector3.new(0, h + w * 0.2, 0)), Color = leafCol, Material = leafMat or Enum.Material.Grass, mesh = true }))
end

builders.meadow = function(m, pos, s)
	if rng:NextNumber() < 0.5 then
		tree(m, pos, s, Color3.fromRGB(110, 80, 55), Color3.fromRGB(90, 170, 70), 10 * s, 11 * s)
	else
		for i = 1, 5 do
			local off = Vector3.new(rng:NextNumber(-3, 3), 0, rng:NextNumber(-3, 3))
			addTo(m, part({ Size = Vector3.new(0.2, 1.6, 0.2), CFrame = CFrame.new(pos + off + Vector3.new(0, 0.8, 0)), Color = Color3.fromRGB(80, 160, 60) }))
			addTo(m, part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.8, CFrame = CFrame.new(pos + off + Vector3.new(0, 1.7, 0)),
				Color = ({ Color3.fromRGB(255, 220, 80), Color3.fromRGB(255, 120, 170), Color3.fromRGB(250, 250, 250) })[rng:NextInteger(1, 3)] }))
		end
	end
end
builders.jungle = function(m, pos, s)
	tree(m, pos, s, Color3.fromRGB(90, 65, 45), Color3.fromRGB(40, 130, 50), rng:NextNumber(16, 26) * s, rng:NextNumber(12, 18) * s, Enum.Material.LeafyGrass)
	addTo(m, part({ Size = Vector3.new(5, 0.3, 2), CFrame = CFrame.new(pos + Vector3.new(3, 1.5, 0)) * CFrame.Angles(0, 0, math.rad(30)), Color = Color3.fromRGB(60, 150, 60) }))
end
builders.desert = function(m, pos, s)
	local h = rng:NextNumber(6, 11) * s
	local green = Color3.fromRGB(80, 150, 80)
	addTo(m, part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(h, 2 * s, 2 * s), CFrame = CFrame.new(pos + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = green, CanCollide = true }))
	addTo(m, part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(3 * s, 1.4 * s, 1.4 * s), CFrame = CFrame.new(pos + Vector3.new(1.8 * s, h * 0.6, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = green }))
	addTo(m, part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.8 * s, 1.4 * s, 1.4 * s), CFrame = CFrame.new(pos + Vector3.new(0.9 * s, h * 0.6 - 0.2, 0)), Color = green }))
end
builders.tundra = function(m, pos, s)
	local h = rng:NextNumber(10, 18) * s
	addTo(m, part({ Size = Vector3.new(1.2, h * 0.4, 1.2), CFrame = CFrame.new(pos + Vector3.new(0, h * 0.2, 0)), Color = Color3.fromRGB(90, 70, 55), Material = Enum.Material.Wood }))
	for i = 0, 2 do
		local w = (6 - i * 1.6) * s
		addTo(m, part({ Size = Vector3.new(w, h * 0.3, w), CFrame = CFrame.new(pos + Vector3.new(0, h * (0.35 + i * 0.22), 0)), Color = Color3.fromRGB(60, 110, 80), mesh = true }))
		addTo(m, part({ Size = Vector3.new(w * 0.9, h * 0.12, w * 0.9), CFrame = CFrame.new(pos + Vector3.new(0, h * (0.43 + i * 0.22), 0)), Color = Color3.fromRGB(245, 248, 255), Material = Enum.Material.Snow, mesh = true }))
	end
end
builders.swamp = function(m, pos, s)
	if rng:NextNumber() < 0.5 then
		local h = rng:NextNumber(8, 14) * s
		addTo(m, part({ Size = Vector3.new(1.2, h, 1.2), CFrame = CFrame.new(pos + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, 0, math.rad(6)), Color = Color3.fromRGB(70, 60, 50), Material = Enum.Material.Wood }))
		addTo(m, part({ Size = Vector3.new(5, 0.8, 0.8), CFrame = CFrame.new(pos + Vector3.new(1.5, h * 0.8, 0)) * CFrame.Angles(0, 0, math.rad(25)), Color = Color3.fromRGB(70, 60, 50), Material = Enum.Material.Wood }))
	else
		for i = 1, 3 do
			addTo(m, part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 2.5, 2.5), CFrame = CFrame.new(pos + Vector3.new(i * 2.5, 0.3, i % 2 * 2)) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(70, 140, 60) }))
		end
	end
end
builders.volcano = function(m, pos, s)
	local h = rng:NextNumber(3, 7) * s
	addTo(m, part({ Size = Vector3.new(h * 1.2, h, h), CFrame = CFrame.new(pos + Vector3.new(0, h / 3, 0)) * CFrame.Angles(rng:NextNumber(0, 1), rng:NextNumber(0, 6), 0), Color = Color3.fromRGB(45, 35, 35), Material = Enum.Material.Basalt, CanCollide = true }))
	if rng:NextNumber() < 0.4 then
		local fire = addTo(m, part({ Size = Vector3.new(2, 0.4, 2), CFrame = CFrame.new(pos + Vector3.new(h, 0.2, 0)), Color = Color3.fromRGB(255, 100, 30), Material = Enum.Material.Neon }))
		local f = Instance.new("Fire")
		f.Size = 4
		f.Heat = 6
		f.Parent = fire
	end
end

local function crystal(m, pos, s, color)
	for i = 1, 3 do
		local h = rng:NextNumber(4, 10) * s
		addTo(m, part({ Size = Vector3.new(1.4, h, 1.4), CFrame = CFrame.new(pos + Vector3.new(i - 2, h / 2 - 0.5, (i % 2) * 1.5)) * CFrame.Angles(math.rad(rng:NextNumber(-25, 25)), rng:NextNumber(0, 3), math.rad(rng:NextNumber(-25, 25))),
			Color = color, Material = Enum.Material.Glass, Transparency = 0.15 }))
	end
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = 16
	l.Parent = m:FindFirstChildWhichIsA("BasePart")
end

local function scatter(areaId, perBiome)
	local area = Config.Areas[areaId]
	local af = Instance.new("Folder")
	af.Name = areaId
	af.Parent = propsFolder
	for bi, b in ipairs(area.biomes) do
		local bf = Instance.new("Folder")
		bf.Name = b.id
		bf.Parent = af
		local build = builders[b.id]
		local placed, tries = 0, 0
		while placed < perBiome and tries < perBiome * 4 do
			tries += 1
			local p = Config.randomInBiome(area, bi, 0.12, 0.9, rng)
			local y = World.groundAt(p.X, p.Z)
			if y and (areaId ~= "land" or y > 1 or b.id == "swamp") then
				local pos = Vector3.new(p.X, y, p.Z)
				local m = newProp(bf, b.id, pos)
				build(m, pos, rng:NextNumber(0.8, 1.3))
				placed += 1
			end
			if tries % 20 == 0 then
				task.wait()
			end
		end
		-- Crystals that only show up in the Crystal Age.
		local cf = Instance.new("Folder")
		cf.Name = "Crystals"
		cf.Parent = bf
		for _ = 1, math.floor(perBiome / 3) do
			local p = Config.randomInBiome(area, bi, 0.15, 0.85, rng)
			local y = World.groundAt(p.X, p.Z)
			if y then
				local pos = Vector3.new(p.X, y, p.Z)
				local m = newProp(cf, "Crystal", pos)
				crystal(m, pos, 1, plantColor(b.plant, 0.5))
			end
		end
		cf.Parent = nil
		World.crystals = World.crystals or {}
		World.crystals[cf] = bf
	end
end

------------------------------------------------------------------ boundaries and surfaces
local function ringWall(center, radius, y, height)
	local f = Instance.new("Folder")
	f.Name = "Walls"
	f.Parent = folder
	local n = 48
	for i = 1, n do
		local a = (i / n) * math.pi * 2
		local p = center + Vector3.new(math.cos(a) * radius, y + height / 2, math.sin(a) * radius)
		local w = part({ Size = Vector3.new(2 * math.pi * radius / n + 2, height, 4), CFrame = CFrame.lookAt(p, Vector3.new(center.X, p.Y, center.Z)),
			Transparency = 1, CanCollide = true })
		w.Name = "Wall"
		w.Parent = f
	end
end

------------------------------------------------------------------ food
function World.spawnFood(areaId, kind, pos, value)
	local area = Config.Areas[areaId]
	local b = Config.biomeAt(areaId, pos)
	local size = areaId == "cell" and 1.1 or 1.6
	local color = kind == "meat" and Color3.fromRGB(200, 50, 50) or (b and b.plant or Color3.fromRGB(100, 220, 100))
	local p = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * size, CFrame = CFrame.new(pos), Color = color,
		Material = kind == "meat" and Enum.Material.SmoothPlastic or Enum.Material.Neon })
	p.Name = kind == "meat" and "Meat" or "Plant"
	if kind == "plant" and areaId == "land" then
		p.Material = Enum.Material.SmoothPlastic
		local leaf = part({ Size = Vector3.new(1.2, 0.2, 0.6), CFrame = CFrame.new(pos + Vector3.new(0, size / 2, 0)), Color = Color3.fromRGB(70, 150, 60) })
		leaf.Parent = p
	end
	p.Parent = foodFolder
	local item = { part = p, kind = kind, value = value, pos = pos, area = area.id }
	table.insert(World.food[areaId], item)
	if kind == "meat" then
		task.delay(45, function()
			World.removeFood(item)
		end)
	end
	return item
end

function World.removeFood(item)
	if item.gone then
		return
	end
	item.gone = true
	if item.part then
		item.part:Destroy()
	end
	local t = World.food[item.area]
	local i = table.find(t, item)
	if i then
		table.remove(t, i)
	end
end

local plantTargets = { cell = 70, sea = 60, land = 70 }

local function plantSpot(areaId)
	local area = Config.Areas[areaId]
	for _ = 1, 12 do
		local p = Config.randomInBiome(area, rng:NextInteger(1, #area.biomes), 0.05, 0.85, rng)
		local y = World.groundAt(p.X, p.Z)
		if y then
			if areaId == "cell" then
				return Vector3.new(p.X, y + 1.2, p.Z)
			elseif areaId == "sea" then
				local top = area.surfaceY - 3
				if y < top - 2 then
					return Vector3.new(p.X, math.min(y + rng:NextNumber(1.5, 14), top), p.Z)
				end
			elseif y > 1.2 then
				return Vector3.new(p.X, y + 1, p.Z)
			end
		end
	end
	return nil
end

function World.plantValue(areaId)
	local age = World.age[areaId] or 1
	local base = areaId == "cell" and 3 or 6
	return base + (age - 1)
end

function World.refillPlants()
	for areaId, target in pairs(plantTargets) do
		local count = 0
		for _, f in ipairs(World.food[areaId]) do
			if f.kind == "plant" then
				count += 1
			end
		end
		for _ = count + 1, math.min(target, count + 8) do
			local pos = plantSpot(areaId)
			if pos then
				World.spawnFood(areaId, "plant", pos, World.plantValue(areaId))
			end
		end
	end
end

------------------------------------------------------------------ ages
function World.applyAge(areaId, age)
	if not propsFolder then
		return
	end
	local old = World.age[areaId]
	World.age[areaId] = age
	if old == age then
		return
	end
	local af = propsFolder:FindFirstChild(areaId)
	if not af then
		return
	end
	local factor = 1 + 0.14 * (age - 1)
	for _, bf in ipairs(af:GetChildren()) do
		for _, m in ipairs(bf:GetChildren()) do
			if m:IsA("Model") then
				pcall(function()
					m:ScaleTo(factor)
					local base = m:GetAttribute("Base")
					if base then
						local pivot = m:GetPivot()
						m:PivotTo(pivot + (base - pivot.Position) * Vector3.new(1, 0, 1))
					end
				end)
				-- Plants become more colourful as the world ages.
				for _, p in ipairs(m:GetDescendants()) do
					if p:IsA("BasePart") then
						local base = p:GetAttribute("BaseColor")
						if not base then
							p:SetAttribute("BaseColor", p.Color)
							base = p.Color
						end
						local h, s, v = base:ToHSV()
						p.Color = Color3.fromHSV(h, math.clamp(s * (1 + 0.12 * (age - 1)), 0, 1), math.clamp(v * (1 + 0.04 * (age - 1)), 0, 1))
					end
				end
			end
		end
	end
	for cf, bf in pairs(World.crystals or {}) do
		if bf.Parent and bf.Parent.Name == areaId then
			cf.Parent = (age >= #Config.Ages) and bf or nil
		end
	end
end

------------------------------------------------------------------ generate
function World.generate()
	folder = Instance.new("Folder")
	folder.Name = "PrimordiaWorld"
	folder.Parent = workspace
	propsFolder = Instance.new("Folder")
	propsFolder.Name = "Props"
	propsFolder.Parent = folder
	foodFolder = Instance.new("Folder")
	foodFolder.Name = "Food"
	foodFolder.Parent = folder

	-- Find the volcano peak before carving the island.
	do
		local land = Config.Areas.land
		for i, b in ipairs(land.biomes) do
			if b.id == "volcano" then
				local n = #land.biomes
				local a = -math.pi + (i - 0.5) * (2 * math.pi / n)
				volcanoPeak = land.center + Vector3.new(math.cos(a) * land.radius * 0.5, 0, math.sin(a) * land.radius * 0.5)
			end
		end
	end

	terrain:SetMaterialColor(Enum.Material.Grass, Color3.fromRGB(100, 160, 70))
	terrain:SetMaterialColor(Enum.Material.LeafyGrass, Color3.fromRGB(60, 130, 55))
	terrain:SetMaterialColor(Enum.Material.Slate, Color3.fromRGB(60, 65, 95))
	terrain:SetMaterialColor(Enum.Material.Mud, Color3.fromRGB(85, 90, 55))
	terrain.WaterColor = Color3.fromRGB(30, 110, 140)
	terrain.WaterTransparency = 0.6
	terrain.WaterWaveSize = 0.15

	local c = Config.Areas.cell
	writeArea(c.center.X, c.center.Z, c.radius + 20, -16, 44, samplers.cell)
	local s = Config.Areas.sea
	writeArea(s.center.X, s.center.Z, s.radius + 16, -128, 20, samplers.sea)
	local l = Config.Areas.land
	writeArea(l.center.X, l.center.Z, l.radius + 70, -36, 100, samplers.land)

	ringWall(c.center, c.radius - 4, -10, 70)
	ringWall(s.center, s.radius - 10, -130, 170)
	ringWall(l.center, l.radius + 40, -40, 200)

	-- The pond's water ceiling, so the cell stage looks like it's under water.
	local ceiling = part({ Size = Vector3.new(c.radius * 2.2, 1, c.radius * 2.2), CFrame = CFrame.new(c.center + Vector3.new(0, 34, 0)),
		Color = Color3.fromRGB(90, 190, 210), Material = Enum.Material.Glass, Transparency = 0.55, CastShadow = false })
	ceiling.Name = "WaterCeiling"
	ceiling.Parent = folder
	local bubbles = Instance.new("ParticleEmitter")
	bubbles.Color = ColorSequence.new(Color3.fromRGB(220, 250, 255))
	bubbles.Size = NumberSequence.new(0.3, 0.7)
	bubbles.Transparency = NumberSequence.new(0.4, 1)
	bubbles.Lifetime = NumberRange.new(6, 9)
	bubbles.Rate = 40
	bubbles.Speed = NumberRange.new(1, 3)
	bubbles.EmissionDirection = Enum.NormalId.Top
	bubbles.Acceleration = Vector3.new(0, 1.5, 0)
	local emitterPart = part({ Size = Vector3.new(c.radius * 2, 1, c.radius * 2), CFrame = CFrame.new(c.center + Vector3.new(0, 1, 0)), Transparency = 1 })
	emitterPart.Name = "Bubbles"
	emitterPart.Parent = folder
	bubbles.Parent = emitterPart

	scatter("cell", 22)
	scatter("sea", 28)
	scatter("land", 34)

	-- Sea ice on the Frozen Sea.
	local sea = Config.Areas.sea
	for i, b in ipairs(sea.biomes) do
		if b.id == "frozen" then
			for _ = 1, 14 do
				local p = Config.randomInBiome(sea, i, 0.35, 0.9, rng)
				local ice = part({ Size = Vector3.new(rng:NextNumber(14, 30), 2, rng:NextNumber(14, 30)), CFrame = CFrame.new(p.X, sea.surfaceY + 0.4, p.Z) * CFrame.Angles(0, rng:NextNumber(0, 6), 0),
					Color = Color3.fromRGB(230, 245, 255), Material = Enum.Material.Ice, CanCollide = true })
				ice.Name = "SeaIce"
				ice.Parent = folder
			end
		end
	end

	World.refillPlants()
	World.refillPlants()
	World.ready = true
	ReplicatedStorage:SetAttribute("WorldReady", true)
end

-- Where a player arrives in an area.
function World.spawnPoint(areaId)
	local area = Config.Areas[areaId]
	local ang = rng:NextNumber(0, math.pi * 2)
	local d = rng:NextNumber(4, 18)
	local x, z = area.center.X + math.cos(ang) * d, area.center.Z + math.sin(ang) * d
	local y = World.groundAt(x, z) or 0
	if areaId == "sea" then
		return Vector3.new(x, math.min(y + 8, area.surfaceY - 6), z)
	end
	return Vector3.new(x, y + 2, z)
end

function World.areaOf(pos)
	for id, area in pairs(Config.Areas) do
		local d = Vector2.new(pos.X - area.center.X, pos.Z - area.center.Z).Magnitude
		if d < area.radius + 120 then
			return id
		end
	end
	return nil
end

function World.inWater(pos)
	local region = Region3.new(pos - Vector3.new(2, 2, 2), pos + Vector3.new(2, 2, 2)):ExpandToGrid(4)
	local ok, mats = pcall(function()
		return terrain:ReadVoxels(region, 4)
	end)
	if not ok or not mats then
		return false
	end
	for _, plane in ipairs(mats) do
		for _, row in ipairs(plane) do
			for _, m in ipairs(row) do
				if m == Enum.Material.Water then
					return true
				end
			end
		end
	end
	return false
end

return World
