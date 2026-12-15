-- Primordia (Roblox) world: builds the ground, scenery, food and fossils around players as they travel,
-- and takes away what is far from everyone. The shape of the ground comes from shared/Land.
local CollectionService = game:GetService("CollectionService")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Primordia")
local Config = require(Shared:WaitForChild("Config"))
local Catalog = require(Shared:WaitForChild("Catalog"))
local Genome = require(Shared:WaitForChild("Genome"))
local Land = require(Shared:WaitForChild("Land"))
local ModelIndex = require(Shared:WaitForChild("Models"):WaitForChild("Index"))

local World = {}
World.ready = false
World.food = { cell = {}, sea = {}, land = {} }
World.relics = { cell = {}, sea = {}, land = {} }
World.age = { cell = 1, sea = 1, land = 1 }
World.reach = { cell = 400, sea = 470, land = 620 } -- how far from a player the world is built

local terrain = workspace.Terrain
local rng = Random.new()
local folder, propsFolder, foodFolder

-- Creature bodies bump into each other, trees and rocks. Only a small core touches the ground,
-- so long bodies don't catch on slopes.
for _, g in ipairs({ "Solid", "PlayerBody", "WildBody" }) do
	PhysicsService:RegisterCollisionGroup(g)
end
for _, q in ipairs({ { "PlayerBody", "Default" }, { "PlayerBody", "PlayerBody" }, { "WildBody", "Default" }, { "WildBody", "WildBody" }, { "WildBody", "Solid" } }) do
	PhysicsService:CollisionGroupSetCollidable(q[1], q[2], false)
end

------------------------------------------------------------------ building the ground
local CHUNK = 128
local N = CHUNK / 4

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.FilterDescendantsInstances = { terrain }
rayParams.IgnoreWater = true

function World.groundAt(x, z, fromY)
	local res = workspace:Raycast(Vector3.new(x, fromY or 330, z), Vector3.new(0, -700, 0), rayParams)
	if res then
		return res.Position.Y, res.Material
	end
	return nil
end

local H, I, K = {}, {}, {} -- heights, biomes and crater distances of one chunk, with a border of one

local function writeChunk(areaId, sx, sz)
	local area = Config.Areas[areaId]
	local lo, hi = 1e9, -1e9
	for ix = 0, N + 1 do
		local h, b, k = H[ix] or {}, I[ix] or {}, K[ix] or {}
		H[ix], I[ix], K[ix] = h, b, k
		for iz = 0, N + 1 do
			local g, i, c = Land.height(areaId, sx + (ix - 0.5) * 4, sz + (iz - 0.5) * 4)
			h[iz], b[iz], k[iz] = g, i, c
			lo, hi = math.min(lo, g), math.max(hi, g)
		end
	end
	local water = area.surfaceY or (areaId == "land" and 0 or nil)
	local y0 = math.floor((lo - 10) / 4) * 4
	local y1 = math.ceil((math.max(hi, water and lo < water and water or hi) + 4) / 4) * 4
	local ny = (y1 - y0) / 4
	local mats, occ, liq = table.create(N), table.create(N), table.create(N)
	local Air = Enum.Material.Air
	for ix = 1, N do
		local mX, oX, lX = table.create(ny), table.create(ny), table.create(ny)
		mats[ix], occ[ix], liq[ix] = mX, oX, lX
		for iy = 1, ny do
			mX[iy], oX[iy], lX[iy] = table.create(N, Air), table.create(N, 0), table.create(N, 0)
		end
		for iz = 1, N do
			local g = H[ix][iz]
			local slope = math.max(math.abs(H[ix + 1][iz] - H[ix - 1][iz]), math.abs(H[ix][iz + 1] - H[ix][iz - 1])) / 8
			local mat = Land.material(areaId, I[ix][iz], sx + (ix - 0.5) * 4 - area.center.X, sz + (iz - 0.5) * 4 - area.center.Z, g, slope, K[ix][iz])
			for iy = 1, ny do
				local yb = y0 + (iy - 1) * 4
				if g >= yb + 4 then
					mX[iy][iz], oX[iy][iz] = mat, 1
				elseif g > yb then
					mX[iy][iz], oX[iy][iz] = mat, math.max((g - yb) / 4, 0.1)
				end
				if water and water > yb and g < yb + 4 then
					lX[iy][iz] = math.clamp((water - yb) / 4, 0, 1)
				end
			end
		end
	end
	local region = Region3.new(Vector3.new(sx, y0, sz), Vector3.new(sx + CHUNK, y1, sz + CHUNK))
	terrain:WriteVoxelChannels(region, 4, { SolidMaterial = mats, SolidOccupancy = occ, LiquidOccupancy = liq })
	return region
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
		p[k] = v
	end
	return p
end

-- A piece of scenery. The server keeps an invisible marker, plus a round solid for trunks and rocks;
-- each player's screen draws the web version's model on the marker (client/Scenery).
local UNIT = 2.2 -- studs per web unit for scenery
local TRUNK = { tree_a = 0.28, tree_b = 0.28, tree_c = 0.25, pine = 0.28, deadtree = 0.3, cactus = 0.33 }
local ROUND = { rock_a = 0.8, rock_b = 0.8, lavarock = 0.78, smoker = 0.5, fumarole = 0.75, iceshard = 0.55 } -- share of the model's width

local extent = {}
local function sizeOf(model)
	local e = extent[model]
	if not e then
		local w, top = 0, 0
		for _, r in ipairs(ModelIndex.Models[model] or {}) do
			w, top = math.max(w, (r[6] + r[8]) / 2), math.max(top, r[10] + r[7] / 2)
		end
		e = { w, top }
		extent[model] = e
	end
	return e[1], e[2]
end

local function grown(age)
	return 1 + 0.12 * (age - 1)
end

local function prop(c, model, pos, scale, color, flip)
	scale *= UNIT
	local p = part({ Size = Vector3.one, CFrame = CFrame.new(pos) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0), Transparency = 1, CastShadow = false })
	p.Name = model
	p:SetAttribute("Model", model)
	p:SetAttribute("Scale", scale * grown(World.age[c.area]))
	p:SetAttribute("First", scale)
	if color then
		p:SetAttribute("Tint", color)
	end
	if flip then
		p:SetAttribute("Flip", true)
	end
	local w, top = sizeOf(model)
	local r = TRUNK[model] or (ROUND[model] and w / 2 * ROUND[model])
	if r and not flip then
		r *= scale
		local h = top * scale * (TRUNK[model] and 0.7 or 0.82)
		local s = part({ Name = "Solid", Shape = Enum.PartType.Cylinder, Size = Vector3.new(h, r * 2, r * 2), CFrame = CFrame.new(pos + Vector3.new(0, h / 2 - 0.5, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			Transparency = 1, CastShadow = false, CanCollide = true, CollisionGroup = "Solid" })
		s.Parent = p
		c.solids[#c.solids + 1] = { x = pos.X, z = pos.Z, r = r, top = pos.Y + h }
	end
	p.Parent = c.folder
	CollectionService:AddTag(p, "PrimordiaProp")
	return p
end

local DENSITY = { meadow = 0.8, jungle = 2.3, desert = 0.4, tundra = 1.1, swamp = 1.2, volcano = 0.6, reef = 1.7, kelp = 2, abyss = 0.8, ice = 0.8, vents = 0.9 }
local TALL = { kelp = 2.6, seagrass = 1.4, coral_fan = 1.5, coral_a = 1.5, coral_b = 1.5, tree_a = 1.45, tree_b = 1.45, tree_c = 1.4, pine = 1.6, deadtree = 1.3, cactus = 1.3, smoker = 1.5, fumarole = 1.4 }

-- One entry from a biome's list: { model, smallest, largest, hue from, hue to, saturation, lightness }.
local function fromList(list)
	local d = list[rng:NextInteger(1, #list)]
	local color = d[6] > 0 and Genome.hsl(rng:NextNumber(d[4], math.max(d[4], d[5])), d[6], d[7] * 1.15) or nil
	return d[1], rng:NextNumber(d[2], d[3]), color
end

local taken = {} -- [chunk] = when its crystal or fossil was found

-- A glowing crystal (cell stage) or a fossil, under a beam of light.
local function addRelic(c, pos)
	local cell = c.area == "cell"
	local color = cell and Color3.fromRGB(127, 240, 224) or Color3.fromRGB(180, 140, 255)
	local p = prop(c, cell and "crystals" or c.area == "sea" and "relic_sea" or "relic_land", pos, cell and 3.2 or 1.3)
	local h = cell and 26 or 90
	local beam = part({ Name = "Beam", Shape = Enum.PartType.Cylinder, Size = Vector3.new(h, 2.4, 2.4), CFrame = CFrame.new(pos + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Color = color, Material = Enum.Material.Neon, Transparency = 0.72, CastShadow = false })
	beam.Parent = p
	local relic = { pos = pos, marker = p, key = c.key, area = c.area }
	c.relic = relic
	World.relics[c.area][relic] = true
end

function World.takeRelic(relic)
	taken[relic.key] = os.clock()
	World.relics[relic.area][relic] = nil
	relic.marker:Destroy()
end

local function scatter(c)
	local areaId, area = c.area, Config.Areas[c.area]
	local water = area.surfaceY
	local function fromHome(x, z)
		return Vector2.new(x - area.center.X, z - area.center.Z).Magnitude
	end
	-- Try n spots. get() picks what grows there; steep: the steepest ground it stands on; clump: follow the forests.
	local function some(n, get, steep, clump)
		for _ = 1, n do
			local x, z = c.x + rng:NextNumber(0, CHUNK), c.z + rng:NextNumber(0, CHUNK)
			local y = World.groundAt(x, z)
			local home = fromHome(x, z)
			if not y or home < 30 or home > area.radius - 20 or (clump and rng:NextNumber(0, 1.5) > Land.growth(x, z)) then
				continue
			end
			local b = Land.biomeAt(areaId, x, z)
			if (areaId == "land" and y < (b.id == "swamp" and -2.5 or 1.2)) or (water and y > water - 4) or (areaId == "cell" and y > 18) then
				continue
			end
			local y2, y3 = World.groundAt(x + 3, z) or y, World.groundAt(x, z + 3) or y
			if steep and math.max(math.abs(y2 - y), math.abs(y3 - y)) > steep * 3 then
				continue
			end
			local model, scale, color = get(Catalog.Bio[b.bio], b)
			if model == "berg" then
				prop(c, "iceshard", Vector3.new(x, water + 1, z), scale, nil, true)
			elseif model then
				prop(c, model, Vector3.new(x, math.min(y, y2, y3) - 0.35, z), scale * (areaId ~= "cell" and TALL[model] or 1), color)
			end
		end
	end
	if areaId == "cell" then
		some(15, function(bio)
			local t = bio.tint
			local m = bio.props[rng:NextInteger(1, #bio.props)]
			local small = m == "crystals" or m == "fungus"
			return m, (small and 4 or m == "smoker" and 0.7 or 1.1) * rng:NextNumber(0.7, 1.9), Genome.hsl(rng:NextNumber(t[1], t[2]), t[3], t[4] * 1.15)
		end, nil, true)
		some(2, function()
			return rng:NextNumber() < 0.5 and "rock_a" or "rock_b", rng:NextNumber(1, 3.4)
		end)
	else
		some(16, function(bio, b)
			if rng:NextNumber(0, 2.3) > DENSITY[b.bio] then
				return nil
			end
			return fromList(bio.trees)
		end, 1.1, true)
		some(7, function(bio)
			return fromList(bio.bush)
		end, 1.4, true)
		some(3, function(bio)
			return fromList(bio.extra)
		end, 1)
		some(2, function(bio)
			return bio.rock[rng:NextInteger(1, #bio.rock)], rng:NextNumber(0.7, 2) * (rng:NextNumber() < 0.2 and 2.2 or 1)
		end)
		if World.age[areaId] >= #Config.Ages then
			some(2, function()
				return "crystals", rng:NextNumber(5, 9)
			end)
		end
	end
	if rng:NextNumber() < (areaId == "cell" and 0.25 or 0.11) and (not taken[c.key] or os.clock() - taken[c.key] > 600) then
		for _ = 1, 8 do
			local x, z = c.x + rng:NextNumber(8, CHUNK - 8), c.z + rng:NextNumber(8, CHUNK - 8)
			local y, home = World.groundAt(x, z), fromHome(x, z)
			if y and home > 60 and home < area.radius - 120 and (areaId ~= "land" or y > 1.5) and (not water or y < water - 8) and (areaId ~= "cell" or y < 16) then
				addRelic(c, Vector3.new(x, y - 0.1, z))
				break
			end
		end
	end
end

------------------------------------------------------------------ keeping the world built around players
local chunks = {} -- [key] = { area, x, z, folder, region, solids, relic }

-- Adds every chunk within reach of a point that isn't built yet.
local function missing(areaId, p, reach, list)
	local area = Config.Areas[areaId]
	local ci, cj, n = math.floor(p.X / CHUNK), math.floor(p.Z / CHUNK), math.ceil(reach / CHUNK)
	for i = ci - n, ci + n do
		for j = cj - n, cj + n do
			local key = i .. "," .. j
			if not chunks[key] then
				local x, z = (i + 0.5) * CHUNK, (j + 0.5) * CHUNK
				local d = Vector2.new(x - p.X, z - p.Z).Magnitude
				if d < reach and Vector2.new(x - area.center.X, z - area.center.Z).Magnitude < area.radius + 170 then
					list[#list + 1] = { key = key, area = areaId, x = i * CHUNK, z = j * CHUNK, d = d }
				end
			end
		end
	end
end

local function buildChunk(q)
	local c = { key = q.key, area = q.area, x = q.x, z = q.z, solids = {} }
	chunks[q.key] = c
	c.region = writeChunk(q.area, q.x, q.z)
	c.folder = Instance.new("Folder")
	c.folder.Name = q.key
	scatter(c)
	c.folder.Parent = propsFolder[q.area]
end

local function dropChunk(c)
	chunks[c.key] = nil
	if c.relic then
		World.relics[c.area][c.relic] = nil
	end
	c.folder:Destroy()
	terrain:FillRegion(c.region, 4, Enum.Material.Air)
end

-- Trees and rocks near a point, so wild creatures walk around them.
function World.solidsAt(x, z)
	local c = chunks[math.floor(x / CHUNK) .. "," .. math.floor(z / CHUNK)]
	return c and c.solids or {}
end

-- players: function(areaId) -> list with .root. Runs for as long as the server does.
function World.stream(players)
	while true do
		local focus, list = {}, {}
		for areaId, area in pairs(Config.Areas) do
			focus[areaId] = { { area.center, areaId == "land" and 520 or 320 } } -- home is always there
			for _, t in ipairs(players(areaId)) do
				table.insert(focus[areaId], { t.root.Position, World.reach[areaId] })
			end
			for _, q in ipairs(focus[areaId]) do
				missing(areaId, q[1], q[2], list)
			end
		end
		table.sort(list, function(a, b)
			return a.d < b.d
		end)
		for i = 1, math.min(#list, 12) do
			if not chunks[list[i].key] then
				buildChunk(list[i])
				task.wait()
			end
		end
		if #list == 0 then
			for _, c in pairs(table.clone(chunks)) do
				local keep = false
				for _, q in ipairs(focus[c.area]) do
					if Vector2.new(c.x + CHUNK / 2 - q[1].X, c.z + CHUNK / 2 - q[1].Z).Magnitude < q[2] + 220 then
						keep = true
						break
					end
				end
				if not keep then
					dropChunk(c)
					task.wait()
				end
			end
			task.wait(0.4)
		end
	end
end

------------------------------------------------------------------ boundaries
local function ringWall(center, radius, y, height)
	local f = Instance.new("Folder")
	f.Name = "Walls"
	f.Parent = folder
	local n = 64
	for i = 1, n do
		local a = (i / n) * math.pi * 2
		local p = center + Vector3.new(math.cos(a) * radius, y + height / 2, math.sin(a) * radius)
		local w = part({ Size = Vector3.new(2 * math.pi * radius / n + 4, height, 6), CFrame = CFrame.lookAt(p, Vector3.new(center.X, p.Y, center.Z)), Transparency = 1, CanCollide = true })
		w.Name = "Wall"
		w.Parent = f
	end
end

------------------------------------------------------------------ food
function World.spawnFood(areaId, kind, pos, value)
	local area = Config.Areas[areaId]
	local b = Land.biomeAt(areaId, pos.X, pos.Z)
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

local PLANTS, NEAR = 46, 140 -- how many plants grow around each player, and how far out

local function plantSpot(areaId, at)
	local area = Config.Areas[areaId]
	for _ = 1, 8 do
		local a, d = rng:NextNumber(0, math.pi * 2), NEAR * math.sqrt(rng:NextNumber(0.02, 1))
		local x, z = at.X + math.cos(a) * d, at.Z + math.sin(a) * d
		local y = World.groundAt(x, z)
		if y and Vector2.new(x - area.center.X, z - area.center.Z).Magnitude < area.radius - 70 then
			if areaId == "cell" then
				if y < 16 then
					return Vector3.new(x, y + 1.2, z)
				end
			elseif areaId == "sea" then
				local top = area.surfaceY - 3
				if y < top - 2 then
					-- Some near the floor, some at the swimmer's own depth.
					local h = rng:NextNumber() < 0.5 and y + rng:NextNumber(1.5, 12) or at.Y + rng:NextNumber(-12, 12)
					return Vector3.new(x, math.clamp(h, y + 1.5, top), z)
				end
			elseif y > 1.2 then
				return Vector3.new(x, y + 1, z)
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

function World.refillPlants(players)
	for areaId, list in pairs(World.food) do
		local ps = players(areaId)
		local near = table.create(#ps, 0)
		for i = #list, 1, -1 do
			local f = list[i]
			local best = 1e9
			for k, t in ipairs(ps) do
				local d = Vector2.new(f.pos.X - t.root.Position.X, f.pos.Z - t.root.Position.Z).Magnitude
				best = math.min(best, d)
				if d < NEAR and f.kind == "plant" then
					near[k] += 1
				end
			end
			if best > 300 then
				World.removeFood(f)
			end
		end
		for k, t in ipairs(ps) do
			for _ = near[k] + 1, math.min(PLANTS, near[k] + 12) do
				local pos = plantSpot(areaId, t.root.Position)
				if pos then
					World.spawnFood(areaId, "plant", pos, World.plantValue(areaId))
				end
			end
		end
	end
end

------------------------------------------------------------------ ages
-- Plants grow and become more colorful as the world ages. Ground built later starts out that way.
function World.applyAge(areaId, age)
	local old = World.age[areaId]
	World.age[areaId] = age
	if old == age or not propsFolder then
		return
	end
	for _, p in ipairs(propsFolder[areaId]:GetDescendants()) do
		local first = p:GetAttribute("First")
		if first and p.Name ~= "nest" and p.Name ~= "egg" and not p:FindFirstChild("Beam") then
			p:SetAttribute("Scale", first * grown(age))
			local tint = p:GetAttribute("Tint")
			if tint then
				local h, s, v = tint:ToHSV()
				p:SetAttribute("Tint", Color3.fromHSV((h + (age >= 4 and rng:NextNumber(-0.1, 0.1) or 0)) % 1, math.clamp(s * 1.06, 0, 1), math.clamp(v * 1.04, 0, 1)))
			end
		end
	end
end

------------------------------------------------------------------ the first ground, around each nest
function World.generate()
	folder = Instance.new("Folder")
	folder.Name = "PrimordiaWorld"
	propsFolder = Instance.new("Folder")
	propsFolder.Name = "Props"
	propsFolder.Parent = folder
	for areaId in pairs(Config.Areas) do
		local f = Instance.new("Folder")
		f.Name = areaId
		f.Parent = propsFolder
	end
	foodFolder = Instance.new("Folder")
	foodFolder.Name = "Food"
	foodFolder.Parent = folder
	folder.Parent = workspace

	for m, c in pairs({
		Grass = { 98, 128, 62 }, LeafyGrass = { 70, 104, 50 }, Slate = { 60, 65, 95 }, Mud = { 85, 80, 55 },
		Ground = { 104, 86, 62 }, Sand = { 196, 178, 138 }, Rock = { 104, 102, 98 },
	}) do
		terrain:SetMaterialColor(Enum.Material[m], Color3.fromRGB(c[1], c[2], c[3]))
	end
	terrain.WaterColor = Color3.fromRGB(30, 110, 140)
	terrain.WaterTransparency = 0.6
	terrain.WaterWaveSize = 0.15
	local clouds = terrain:FindFirstChildOfClass("Clouds") or Instance.new("Clouds")
	clouds.Cover, clouds.Density, clouds.Color = 0.58, 0.55, Color3.fromRGB(250, 250, 255)
	clouds.Parent = terrain

	local c, s, l = Config.Areas.cell, Config.Areas.sea, Config.Areas.land
	ringWall(c.center, c.radius - 45, -30, 120)
	ringWall(s.center, s.radius - 60, -220, 300)
	ringWall(l.center, l.radius + 60, -60, 460)

	-- The pond's water ceiling, so the cell stage looks like it's under water.
	local ceiling = part({ Size = Vector3.new(c.radius * 2.2, 1, c.radius * 2.2), CFrame = CFrame.new(c.center + Vector3.new(0, 46, 0)),
		Color = Color3.fromRGB(90, 190, 210), Material = Enum.Material.Glass, Transparency = 0.55, CastShadow = false })
	ceiling.Name = "WaterCeiling"
	ceiling.Parent = folder

	for _, areaId in ipairs({ "cell", "sea", "land" }) do
		local area = Config.Areas[areaId]
		local list = {}
		missing(areaId, area.center, 220, list)
		for _, q in ipairs(list) do
			buildChunk(q)
			task.wait()
		end
		-- Your kind's nest, with eggs, where you start.
		if areaId ~= "cell" then
			local o = area.center
			local y = World.groundAt(o.X, o.Z) or 0
			local home = { area = areaId, folder = propsFolder[areaId], solids = {} }
			prop(home, "nest", Vector3.new(o.X, y - 0.5, o.Z), 1.2)
			for i = 1, 3 do
				local a = i / 3 * math.pi * 2
				prop(home, "egg", Vector3.new(o.X + math.cos(a) * 0.8, y + 0.35, o.Z + math.sin(a) * 0.8), 0.75)
			end
		end
	end
	World.ready = true
	ReplicatedStorage:SetAttribute("WorldReady", true)
end

-- Where a player arrives in an area.
function World.spawnPoint(areaId)
	local area = Config.Areas[areaId]
	local ang = rng:NextNumber(0, math.pi * 2)
	local d = rng:NextNumber(4, 18)
	local x, z = area.center.X + math.cos(ang) * d, area.center.Z + math.sin(ang) * d
	local y = World.groundAt(x, z) or Land.height(areaId, x, z)
	if areaId == "sea" then
		return Vector3.new(x, math.min(y + 8, area.surfaceY - 6), z)
	end
	return Vector3.new(x, y + 2, z)
end

function World.inWater(areaId, pos)
	if areaId == "sea" then
		return pos.Y < Config.Areas.sea.surfaceY + 0.5
	end
	return areaId == "land" and pos.Y < 0.8
end

return World
