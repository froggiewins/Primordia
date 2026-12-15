--!native
-- Primordia (Roblox) the shape of the world: how high the ground is, which biome it belongs to and what
-- it is made of, at any point. Biomes are irregular regions that blend into each other, like the web
-- version's, and the server builds the ground near players from this (server/World).
local Config = require(script.Parent:WaitForChild("Config"))

local Land = {}
local M = Enum.Material
local noise, abs, sqrt, sin, floor, clamp = math.noise, math.abs, math.sqrt, math.sin, math.floor, math.clamp
local SEED = 7.31

local function smooth(t)
	t = clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Soft noise, about -1 to 1. s: size of the bumps in studs, k: a different pattern for each k.
local function n2(x, z, s, k)
	return noise(x / s + SEED, z / s - SEED, k + 0.37) * 1.6
end
local function fbm(x, z, s, k)
	return n2(x, z, s, k) * 0.6 + n2(x, z, s * 0.47, k + 3) * 0.28 + n2(x, z, s * 0.21, k + 7) * 0.12
end
-- Sharp crests, 0 to 1.
local function ridge(x, z, s, k)
	local v = 1 - math.min(1, abs(n2(x, z, s, k)) * 1.5)
	return v * v
end

------------------------------------------------------------------ biome regions
local function hash(i, j, k)
	local v = sin(i * 127.1 + j * 311.7 + k * 74.7 + SEED) * 43758.5453
	return v - floor(v)
end

local sites = { cell = {}, sea = {}, land = {} }
local RING = { ["-1,-1"] = 0, ["0,-1"] = 1, ["1,-1"] = 2, ["1,0"] = 3, ["1,1"] = 4, ["0,1"] = 5, ["-1,1"] = 6, ["-1,0"] = 7 }

-- The middle of region (i, j). The first is your home; every other biome is found in the ring around it.
local function site(area, i, j)
	local key = i * 4096 + j
	local c = sites[area.id][key]
	if not c then
		local S, n = area.size, #area.biomes
		local ring = RING[i .. "," .. j]
		local k = (i == 0 and j == 0) and 0 or ring and 0.25 or 0.5
		c = {
			x = (i + (hash(i, j, 1) - 0.5) * 2 * k) * S,
			z = (j + (hash(i, j, 2) - 0.5) * 2 * k) * S,
			b = (i == 0 and j == 0) and 1 or ring and 2 + ring % (n - 1) or 1 + floor(hash(i, j, 3) * n) % n,
		}
		sites[area.id][key] = c
	end
	return c
end

local W = table.create(8, 0)
local D, B = table.create(9, 0), table.create(9, 0)
-- Fills W with how much each biome counts at a point. Returns the strongest one, and for volcanoes
-- how far the crater is.
local function weigh(area, x, z)
	local S = area.size
	local wx = x + S * 0.2 * n2(x, z, S * 0.55, 21) + S * 0.05 * n2(x, z, S * 0.13, 22) + 5 * n2(x, z, 14, 23)
	local wz = z + S * 0.2 * n2(x, z, S * 0.55, 31) + S * 0.05 * n2(x, z, S * 0.13, 32) + 5 * n2(x, z, 14, 33)
	local ci, cj = floor(wx / S + 0.5), floor(wz / S + 0.5)
	local near, a, crater = 1e9, 0, 1e9
	for i = -1, 1 do
		for j = -1, 1 do
			local c = site(area, ci + i, cj + j)
			local dx, dz = c.x - wx, c.z - wz
			local d = sqrt(dx * dx + dz * dz)
			a += 1
			D[a], B[a] = d, c.b
			if d < near then
				near = d
			end
			if c.b == area.cone and d < crater then
				crater = d
			end
		end
	end
	for i = 1, #area.biomes do
		W[i] = 0
	end
	local total, blend = 0, S * 0.26
	for k = 1, 9 do
		local w = 1 - (D[k] - near) / blend
		if w > 0 then
			w *= w
			W[B[k]] += w
			total += w
		end
	end
	local best = 1
	for i = 1, #area.biomes do
		W[i] /= total
		if W[i] > W[best] then
			best = i
		end
	end
	return best, crater
end

------------------------------------------------------------------ ground height for each biome
local SHAPE = {
	tide = function(b) return b end,
	glow = function(b) return b * 1.15 + 0.5 end,
	murk = function(b) return b * 0.7 - 3 end,
	vents = function(b, x, z) return b + 1 + ridge(x, z, 70, 41) * 9 end,

	reef = function(b, x, z) return -31 + b + ridge(x, z, 90, 42) ^ 2 * 17 end,
	kelp = function(b) return -54 + b * 1.3 end,
	frozen = function(b, x, z) return -48 + b + ridge(x, z, 160, 43) * 18 end,
	firevents = function(b, x, z) return -78 + b + ridge(x, z, 120, 44) * 36 end,
	abyss = function(b, x, z) return -122 + b * 1.4 - ridge(x, z, 330, 45) * 42 end,

	meadow = function(b) return 15 + b end,
	jungle = function(b, x, z) return 20 + b * 1.5 + n2(x, z, 48, 46) * 5 end,
	desert = function(b, x, z)
		-- Long dunes with a soft side and a steep side.
		local v = (x * 0.8 + z * 0.35) / 85 + n2(x, z, 210, 47) * 1.6
		local f = v - floor(v)
		return 13 + b * 0.6 + (f < 0.7 and smooth(f / 0.7) or smooth((1 - f) / 0.3)) * 11 * (0.6 + 0.5 * n2(x, z, 150, 48))
	end,
	tundra = function(b, x, z) return 24 + b + ridge(x, z, 300, 49) * 105 * (0.65 + 0.5 * n2(x, z, 500, 50)) + ridge(x, z, 85, 51) * 9 end,
	swamp = function(b, x, z) return 1.6 + n2(x, z, 58, 52) * 4.2 + b * 0.12 end,
	volcano = function(b, x, z) return 24 + b + ridge(x, z, 130, 53) * 14 end,
}

-- x, z are world positions. Returns the ground height, the biome's number and the distance to a crater.
function Land.height(areaId, x, z)
	local area = Config.Areas[areaId]
	x -= area.center.X
	z -= area.center.Z
	local best, crater = weigh(area, x, z)
	local d, R = sqrt(x * x + z * z), area.radius
	local b = areaId == "land" and fbm(x, z, 290, 1) * 22 + n2(x, z, 75, 2) * 3.5
		or areaId == "sea" and fbm(x, z, 220, 1) * 20 + n2(x, z, 60, 2) * 4
		or fbm(x, z, 130, 1) * 12 + n2(x, z, 26, 2) * 1.5
	local h = 0
	for i, biome in ipairs(area.biomes) do
		local w = W[i]
		if w > 0 then
			h += w * SHAPE[biome.id](b, x, z)
		end
	end
	h += n2(x, z, 13, 3) * 0.7

	if areaId == "land" then
		if crater < 260 then
			local cone = (1 - crater / 260) ^ 1.7 * 135 * W[area.cone]
			if crater < 34 then
				cone -= (34 - crater) * 1.9
			end
			h += cone
		end
		-- Rivers in wide valleys, and lakes.
		local open = smooth((d - 90) / 120)
		if open > 0 and crater > 120 then
			open *= smooth((crater - 120) / 120)
			local rv = abs(n2(x, z, 620, 61) + n2(x, z, 170, 62) * 0.22)
			if rv < 0.2 then
				local valley = smooth(1 - rv / 0.2) * open
				h += (math.min(h, 7) - h) * valley * 0.8
				if rv < 0.055 then
					h += (-9 - h) * smooth(1 - rv / 0.055) * open
				end
			end
			local lake = n2(x, z, 360, 63)
			if lake > 0.62 then
				h += (-13 - h) * smooth((lake - 0.62) / 0.2) * open
			end
		end
		-- The coast, with bays and headlands.
		local coast = d + 300 * n2(x, z, 760, 64) + 70 * n2(x, z, 190, 65)
		h += (-30 - h) * smooth((coast - (R - 430)) / 340)
		h += (12 - h) * smooth((75 - d) / 50)
	elseif areaId == "sea" then
		h = math.min(h, -8)
		local isle = n2(x, z, 480, 66)
		if isle > 0.7 then
			h += (10 - h) * smooth((isle - 0.7) / 0.2) * smooth((d - 200) / 150)
		end
		h += (18 + n2(x, z, 60, 67) * 10 - h) * smooth((d + 60 * n2(x, z, 300, 68) - (R - 190)) / 160)
		h += (-25 - h) * smooth((90 - d) / 60)
	else
		h += (58 + n2(x, z, 40, 69) * 8 - h) * smooth((d + 30 * n2(x, z, 120, 70) - (R - 110)) / 90)
		h += (0 - h) * smooth((40 - d) / 25)
	end
	return h, best, crater
end

function Land.biomeAt(areaId, x, z)
	local area = Config.Areas[areaId]
	if not area then
		return nil
	end
	local i = weigh(area, x - area.center.X, z - area.center.Z)
	return area.biomes[i], i
end

-- How thick the plants grow here: forests and clearings. 0 to about 2.
function Land.growth(x, z)
	return clamp(1 + n2(x, z, 120, 81) * 1.7, 0, 2.2)
end

------------------------------------------------------------------ what the ground is made of
-- slope: rise per stud.
function Land.material(areaId, i, x, z, h, slope, crater)
	local id = Config.Areas[areaId].biomes[i].id
	local p, q = n2(x, z, 34, 91), n2(x, z, 9, 92)
	p += q * 0.25
	if areaId == "land" then
		if id == "volcano" then
			return (crater < 36 or crater < 150 and p > 0.55) and M.CrackedLava or p < -0.45 and M.Slate or M.Basalt
		elseif id == "tundra" then
			return h < 1 and M.Glacier or slope > 1.05 and M.Rock or p > 0.6 and M.Glacier or M.Snow
		elseif id == "swamp" then
			return h > 1.2 and p > -0.1 and M.LeafyGrass or M.Mud
		elseif id == "desert" then
			return (slope > 0.95 or p > 0.62) and M.Sandstone or M.Sand
		end
		if h < 2 + p then
			return h < -6 and M.Mud or M.Sand
		elseif slope > 1 then
			return M.Rock
		elseif slope > 0.75 and p > 0 then
			return M.Ground
		elseif id == "jungle" then
			return p > 0.6 and M.Mud or p < -0.5 and M.Grass or M.LeafyGrass
		end
		return p > 0.66 and M.Ground or p < -0.35 and M.LeafyGrass or M.Grass
	elseif areaId == "sea" then
		if h > 3 then
			return slope > 0.9 and M.Rock or h > 7 and M.Grass or M.Sand
		elseif slope > 1.1 then
			return id == "firevents" and M.Basalt or id == "reef" and M.Limestone or M.Rock
		elseif id == "reef" then
			return p > 0.5 and M.Limestone or M.Sand
		elseif id == "kelp" then
			return p > 0.2 and M.Mud or p < -0.5 and M.Rock or M.Ground
		elseif id == "frozen" then
			return p > 0.3 and M.Snow or M.Glacier
		elseif id == "firevents" then
			return p > 0.5 and M.CrackedLava or M.Basalt
		end
		return p > 0.4 and M.Basalt or M.Slate
	end
	if h > 22 or slope > 1.2 then
		return M.Rock
	elseif id == "tide" then
		return p > 0.55 and M.Pebble or M.Sand
	elseif id == "glow" then
		return p > 0.35 and M.LeafyGrass or M.Slate
	elseif id == "murk" then
		return p > 0.4 and M.Ground or M.Mud
	end
	return p > 0.6 and M.CrackedLava or M.Basalt
end

return Land
