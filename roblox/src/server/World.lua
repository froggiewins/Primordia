-- Primordia (Roblox) world: terrain for the pond, the sea and the island, scenery, food and ages.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CollectionService = game:GetService("CollectionService")
local Shared = ReplicatedStorage:WaitForChild("Primordia")
local Config = require(Shared:WaitForChild("Config"))
local Catalog = require(Shared:WaitForChild("Catalog"))
local Genome = require(Shared:WaitForChild("Genome"))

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

-- A piece of scenery. The server keeps an invisible marker (solid for trunks and rocks); each player's
-- screen draws the web version's model on it (client/Scenery).
local UNIT = 2.2 -- studs per web unit for scenery
local SOLID = { tree_a = 0.28, tree_b = 0.28, tree_c = 0.25, pine = 0.28, deadtree = 0.3, cactus = 0.35, rock_a = 0.6, rock_b = 0.6, lavarock = 0.6, smoker = 0.6, fumarole = 0.8 }

local function prop(parentFolder, model, pos, scale, color, flip)
	local w = (SOLID[model] or 0) * scale * UNIT * 2
	local h = w > 0 and (w < 2 and 12 or w) or 1
	local p = part({ Size = Vector3.new(math.max(w, 1), h, math.max(w, 1)), CFrame = CFrame.new(pos + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0),
		Transparency = 1, CastShadow = false, CanCollide = w > 0 })
	p.Name = model
	p:SetAttribute("Model", model)
	p:SetAttribute("Scale", scale * UNIT)
	p:SetAttribute("First", scale * UNIT)
	p:SetAttribute("Sink", h / 2)
	if color then
		p:SetAttribute("Tint", color)
		p:SetAttribute("FirstTint", color)
	end
	if flip then
		p:SetAttribute("Flip", true)
	end
	p.Parent = parentFolder
	CollectionService:AddTag(p, "PrimordiaProp")
	return p
end

local DENSITY = { meadow = 1, jungle = 2.2, desert = 0.7, tundra = 1.2, swamp = 1.1, volcano = 0.7, reef = 1.5, kelp = 1.9, abyss = 1, ice = 0.9, vents = 1 }
local TALL = { kelp = 2.2, seagrass = 1.4, coral_fan = 1.3, coral_a = 1.3, coral_b = 1.3 }

-- One entry from a biome's list: { model, smallest, largest, hue from, hue to, saturation, lightness }.
local function fromList(list)
	local d = list[rng:NextInteger(1, #list)]
	local color = d[6] > 0 and Genome.hsl(rng:NextNumber(d[4], math.max(d[4], d[5])), d[6], d[7] * 1.15) or nil
	return d[1], rng:NextNumber(d[2], d[3]), color
end

local function scatter(areaId)
	local area = Config.Areas[areaId]
	local af = Instance.new("Folder")
	af.Name = areaId
	af.Parent = propsFolder
	for bi, b in ipairs(area.biomes) do
		local bf = Instance.new("Folder")
		bf.Name = b.id
		bf.Parent = af
		local bio = Catalog.Bio[b.bio]
		local function some(n, get, near)
			for i = 1, n do
				for _ = 1, 5 do
					local p = Config.randomInBiome(area, bi, near or 0.1, 0.9, rng)
					local y = World.groundAt(p.X, p.Z)
					if y and (areaId ~= "land" or y > 1 or b.id == "swamp") then
						local model, scale, color = get()
						if model == "berg" then
							prop(bf, "iceshard", Vector3.new(p.X, area.surfaceY + 1, p.Z), scale, nil, true)
						else
							prop(bf, model, Vector3.new(p.X, y - 0.3, p.Z), scale * (areaId == "sea" and TALL[model] or 1), color)
						end
						break
					end
				end
				if i % 20 == 0 then
					task.wait()
				end
			end
		end
		if areaId == "cell" then
			local t = bio.tint
			some(20, function()
				local m = bio.props[rng:NextInteger(1, #bio.props)]
				local small = m == "crystals" or m == "fungus"
				return m, (small and 4 or m == "smoker" and 0.7 or 1.1) * rng:NextNumber(0.8, 1.7), Genome.hsl(rng:NextNumber(t[1], t[2]), t[3], t[4] * 1.15)
			end)
			some(4, function()
				return rng:NextNumber() < 0.5 and "rock_a" or "rock_b", rng:NextNumber(1.2, 3)
			end, 0.3)
		else
			some(math.floor(15 * DENSITY[b.bio]), function()
				return fromList(bio.trees)
			end, 0.13)
			some(14, function()
				return fromList(bio.bush)
			end)
			some(8, function()
				return fromList(bio.extra)
			end)
			some(6, function()
				return bio.rock[rng:NextInteger(1, #bio.rock)], rng:NextNumber(0.8, 2.6)
			end, 0.13)
		end
		-- Crystals that only show up in the Crystal Age.
		local cf = Instance.new("Folder")
		cf.Name = "Crystals"
		for _ = 1, 8 do
			local p = Config.randomInBiome(area, bi, 0.15, 0.85, rng)
			local y = World.groundAt(p.X, p.Z)
			if y then
				prop(cf, "crystals", Vector3.new(p.X, y - 0.2, p.Z), rng:NextNumber(5, 9))
			end
		end
		World.crystals = World.crystals or {}
		World.crystals[cf] = bf
	end
	-- Your kind's nest, with eggs, where you start.
	local c = area.center
	if areaId ~= "cell" then
		local y = World.groundAt(c.X, c.Z) or 0
		local nest = prop(af, "nest", Vector3.new(c.X, y - 0.1, c.Z), 1.2)
		nest.Name = "Nest"
		for i = 1, 3 do
			local a = i / 3 * math.pi * 2
			prop(af, "egg", Vector3.new(c.X + math.cos(a) * 0.8, y + 0.35, c.Z + math.sin(a) * 0.8), 0.75)
		end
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
	local model = kind == "meat" and (areaId == "land" and "meat" or "meatbit") or (areaId == "land" and "fruit" or "plant")
	local size = (areaId == "cell" and 1.5 or 2) * (kind == "meat" and 1.15 or 1)
	local p = part({ Size = Vector3.one * size, CFrame = CFrame.new(pos) * CFrame.Angles(0, rng:NextNumber(0, 6), 0), Transparency = 1, CastShadow = false })
	p.Name = kind == "meat" and "Meat" or "Plant"
	p:SetAttribute("Model", model)
	p:SetAttribute("Fit", size)
	p:SetAttribute("Tint", b and b.plant or Color3.fromRGB(100, 220, 100))
	CollectionService:AddTag(p, "PrimordiaFood")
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
	-- Plants grow and become more colorful as the world ages.
	local factor = 1 + 0.12 * (age - 1)
	for _, p in ipairs(af:GetDescendants()) do
		local first = p:GetAttribute("First")
		if first and p.Name ~= "Nest" and p.Name ~= "egg" then
			p:SetAttribute("Scale", first * factor)
			local tint = p:GetAttribute("FirstTint")
			if tint then
				local h, s, v = tint:ToHSV()
				p:SetAttribute("Tint", Color3.fromHSV((h + (age >= 4 and rng:NextNumber(-0.15, 0.15) or 0)) % 1, math.clamp(s * (1 + 0.1 * (age - 1)), 0, 1), math.clamp(v * (1 + 0.05 * (age - 1)), 0, 1)))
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

	scatter("cell")
	scatter("sea")
	scatter("land")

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
