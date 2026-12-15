-- Primordia (Roblox) shared settings: areas, biomes, ages, stats and sounds.
local Config = {}

Config.Version = "1.0"
Config.DataStoreName = "PrimordiaSave_v1"

-- Add your own uploaded music here, for example "rbxassetid://1234567890".
-- The Music volume setting controls these. With none listed, there is no music.
Config.MusicIds = {}

-- Sounds that ship with every Roblox client.
Config.Sounds = {
	Click = "rbxasset://sounds/volume_slider.ogg",
	Bite = "rbxasset://sounds/impact_water.mp3",
	Eat = "rbxasset://sounds/action_swim.mp3",
	Hurt = "rbxasset://sounds/ouch.ogg",
	Evolve = "rbxasset://sounds/action_jump.mp3",
	Die = "rbxasset://sounds/oof.ogg",
	Splash = "rbxasset://sounds/impact_water.mp3",
}

-- DNA you must earn in the cell stage before you can evolve.
Config.EvolveDNA = 120

Config.DefaultSettings = {
	music = 0.5,
	sfx = 0.8,
	graphics = "High",
	fov = 70,
	showFps = false,
	damageNumbers = true,
	cameraShake = true,
}

Config.Ages = { "Dawn Age", "Bloom Age", "Giant Age", "Wild Age", "Crystal Age" }
Config.LevelsPerAge = 3

function Config.ageForLevel(level)
	return math.clamp(math.floor(level / Config.LevelsPerAge) + 1, 1, #Config.Ages)
end

Config.Areas = {
	cell = {
		id = "cell",
		name = "Primordial Pond",
		center = Vector3.new(0, 0, 0),
		radius = 140,
		spawnHeight = 4,
		biomes = {
			{ id = "tide", name = "Tide Pool", mat = Enum.Material.Sand, bio = "pool", unlock = { "c_tendril" }, height = 0, rough = 1.5,
				plant = Color3.fromRGB(110, 220, 120) },
			{ id = "glow", name = "Glow Garden", mat = Enum.Material.Slate, bio = "glow", unlock = { "c_electric", "c_jet" }, height = 0, rough = 2,
				plant = Color3.fromRGB(90, 230, 255) },
			{ id = "murk", name = "Toxic Murk", mat = Enum.Material.Mud, bio = "murk", unlock = { "c_toxin" }, height = -1, rough = 2.5,
				plant = Color3.fromRGB(170, 230, 60) },
			{ id = "vents", name = "Warm Vents", mat = Enum.Material.Basalt, bio = "warm", unlock = { "c_shell" }, height = 1, rough = 3,
				plant = Color3.fromRGB(255, 170, 80) },
		},
	},
	sea = {
		id = "sea",
		name = "The Sea",
		center = Vector3.new(25000, 0, 0),
		radius = 320,
		surfaceY = 0,
		biomes = {
			{ id = "reef", name = "Coral Reef", mat = Enum.Material.Sand, bio = "reef", unlock = { "coralcrown", "lionspines" }, depth = 28, rough = 6,
				plant = Color3.fromRGB(255, 120, 170) },
			{ id = "kelp", name = "Kelp Forest", mat = Enum.Material.Ground, bio = "kelp", unlock = { "kelpfronds", "ribbontail" }, depth = 48, rough = 6,
				plant = Color3.fromRGB(120, 200, 70) },
			{ id = "frozen", name = "Frozen Sea", mat = Enum.Material.Glacier, bio = "ice", unlock = { "narwhal", "blubber" }, depth = 34, rough = 8,
				plant = Color3.fromRGB(170, 230, 255) },
			{ id = "firevents", name = "Fire Vents", mat = Enum.Material.Basalt, bio = "vents", unlock = { "tubeworms", "siphon" }, depth = 62, rough = 10,
				plant = Color3.fromRGB(255, 150, 60) },
			{ id = "abyss", name = "The Abyss", mat = Enum.Material.Slate, bio = "abyss", unlock = { "anglerlure", "needlejaw" }, depth = 105, rough = 8,
				plant = Color3.fromRGB(120, 120, 255) },
		},
	},
	land = {
		id = "land",
		name = "The Island",
		center = Vector3.new(-25000, 0, 0),
		radius = 360,
		biomes = {
			{ id = "meadow", name = "Meadow", mat = Enum.Material.Grass, bio = "meadow", unlock = { "antlers", "petals" }, height = 10, rough = 6,
				plant = Color3.fromRGB(230, 60, 90) },
			{ id = "jungle", name = "Jungle", mat = Enum.Material.LeafyGrass, bio = "jungle", unlock = { "orchid", "hornbill" }, height = 13, rough = 9,
				plant = Color3.fromRGB(255, 200, 40) },
			{ id = "desert", name = "Desert", mat = Enum.Material.Sand, bio = "desert", unlock = { "hump", "cactusback" }, height = 8, rough = 7,
				plant = Color3.fromRGB(120, 200, 90) },
			{ id = "tundra", name = "Tundra", mat = Enum.Material.Snow, bio = "tundra", unlock = { "icespikes", "woolcoat" }, height = 18, rough = 13,
				plant = Color3.fromRGB(90, 140, 255) },
			{ id = "swamp", name = "Swamp", mat = Enum.Material.Mud, bio = "swamp", unlock = { "mossback", "croaker" }, height = 2, rough = 3,
				plant = Color3.fromRGB(200, 120, 255) },
			{ id = "volcano", name = "Volcano", mat = Enum.Material.Basalt, bio = "volcano", unlock = { "magmaplates", "firegland" }, height = 14, rough = 8,
				plant = Color3.fromRGB(255, 110, 40) },
		},
	},
}

-- Which slice of an area a point is in. Returns biome index, how far across the slice (0-1)
-- and the distance from the area's center.
function Config.sector(area, x, z)
	local dx, dz = x - area.center.X, z - area.center.Z
	local ang = math.atan2(dz, dx)
	local n = #area.biomes
	local u = ((ang + math.pi) / (2 * math.pi)) * n
	local fl = math.floor(u)
	return (fl % n) + 1, u - fl, math.sqrt(dx * dx + dz * dz)
end

function Config.biomeAt(areaId, pos)
	local area = Config.Areas[areaId]
	if not area then
		return nil
	end
	local i = Config.sector(area, pos.X, pos.Z)
	return area.biomes[i], i
end

-- A random point inside one biome slice, between minFrac and maxFrac of the radius.
function Config.randomInBiome(area, index, minFrac, maxFrac, rng)
	rng = rng or Random.new()
	local n = #area.biomes
	local a0 = -math.pi + (index - 1) * (2 * math.pi / n)
	local ang = a0 + rng:NextNumber(0.12, 0.88) * (2 * math.pi / n)
	local d = area.radius * math.sqrt(rng:NextNumber(minFrac * minFrac, maxFrac * maxFrac))
	return Vector3.new(area.center.X + math.cos(ang) * d, 0, area.center.Z + math.sin(ang) * d)
end

-- Base stats for each kind of creature before parts.
Config.Base = {
	cell = { hp = 30, speed = 9, bite = 4, regen = 0.6 },
	sea = { hp = 40, speed = 8, bite = 5, regen = 1.2 },
	land = { hp = 50, speed = 5, bite = 6, regen = 1.5 },
}

Config.Life = {
	solo = {
		name = "Solo",
		hp = 1.5,
		bite = 1.3,
		followers = 0,
		desc = "You hunt alone. Much tougher and stronger than other creatures.",
	},
	pack = {
		name = "Pack",
		hp = 1,
		bite = 1,
		followers = 2,
		fscale = 0.9,
		fstat = 0.6,
		desc = "Two of your kind travel and fight beside you.",
	},
	hive = {
		name = "Hive",
		hp = 0.9,
		bite = 0.9,
		followers = 4,
		fscale = 0.55,
		fstat = 0.3,
		desc = "Four small workers swarm your enemies and come back when they fall.",
	},
}

Config.FishLandInfo = {
	sea = { name = "Fish", desc = "Swim through 5 sea biomes, from the Coral Reef to the Abyss. Hold Space to rise." },
	land = { name = "Land animal", desc = "Walk an island with 6 biomes, from the Meadow to the Volcano." },
}

return Config
