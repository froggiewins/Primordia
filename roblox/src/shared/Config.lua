-- Primordia (Roblox) shared settings: areas, biomes, ages, stats and sounds.
local Config = {}

Config.Version = "2.0"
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

-- Meals it takes to grow each of the first cell parts, as in the web version.
Config.Milestones = { { 6, "c_flagella" }, { 14, "c_cilia" }, { 22, "c_jaw" }, { 32, "c_spike" } }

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
		radius = 900, -- studs from the middle to the rim
		size = 260, -- how big one biome region is
		biomes = {
			{ id = "tide", ic = "💧", name = "Tide Pool", mat = Enum.Material.Sand, bio = "pool",
				plant = Color3.fromRGB(110, 220, 120) },
			{ id = "glow", ic = "✨", name = "Glow Garden", mat = Enum.Material.Slate, bio = "glow",
				plant = Color3.fromRGB(90, 230, 255) },
			{ id = "murk", ic = "☠️", name = "Toxic Murk", mat = Enum.Material.Mud, bio = "murk",
				plant = Color3.fromRGB(170, 230, 60) },
			{ id = "vents", ic = "♨️", name = "Warm Vents", mat = Enum.Material.Basalt, bio = "warm",
				plant = Color3.fromRGB(255, 170, 80) },
		},
	},
	sea = {
		id = "sea",
		name = "The Sea",
		center = Vector3.new(25000, 0, 0),
		radius = 2600,
		size = 640,
		surfaceY = 0,
		biomes = {
			{ id = "reef", ic = "🐠", name = "Coral Reef", mat = Enum.Material.Sand, bio = "reef",
				plant = Color3.fromRGB(255, 120, 170) },
			{ id = "kelp", ic = "🌱", name = "Kelp Forest", mat = Enum.Material.Ground, bio = "kelp",
				plant = Color3.fromRGB(120, 200, 70) },
			{ id = "frozen", ic = "🧊", name = "Frozen Sea", mat = Enum.Material.Glacier, bio = "ice",
				plant = Color3.fromRGB(170, 230, 255) },
			{ id = "firevents", ic = "♨️", name = "Fire Vents", mat = Enum.Material.Basalt, bio = "vents",
				plant = Color3.fromRGB(255, 150, 60) },
			{ id = "abyss", ic = "🌑", name = "The Abyss", mat = Enum.Material.Slate, bio = "abyss",
				plant = Color3.fromRGB(120, 120, 255) },
		},
	},
	land = {
		id = "land",
		name = "The Island",
		center = Vector3.new(-25000, 0, 0),
		radius = 2800,
		size = 700,
		cone = 6, -- the volcano biome: each of its regions has a crater
		biomes = {
			{ id = "meadow", ic = "🌿", name = "Meadow", mat = Enum.Material.Grass, bio = "meadow",
				plant = Color3.fromRGB(230, 60, 90) },
			{ id = "jungle", ic = "🌴", name = "Jungle", mat = Enum.Material.LeafyGrass, bio = "jungle",
				plant = Color3.fromRGB(255, 200, 40) },
			{ id = "desert", ic = "🏜️", name = "Desert", mat = Enum.Material.Sand, bio = "desert",
				plant = Color3.fromRGB(120, 200, 90) },
			{ id = "tundra", ic = "❄️", name = "Tundra", mat = Enum.Material.Snow, bio = "tundra",
				plant = Color3.fromRGB(90, 140, 255) },
			{ id = "swamp", ic = "🐸", name = "Swamp", mat = Enum.Material.Mud, bio = "swamp",
				plant = Color3.fromRGB(200, 120, 255) },
			{ id = "volcano", ic = "🌋", name = "Volcano", mat = Enum.Material.Basalt, bio = "volcano",
				plant = Color3.fromRGB(255, 110, 40) },
		},
	},
}

-- Base stats for each kind of creature before parts.
Config.Base = {
	cell = { hp = 30, speed = 9, bite = 4, regen = 0.6 },
	sea = { hp = 40, speed = 8, bite = 5, regen = 1.2 },
	land = { hp = 50, speed = 5, bite = 6, regen = 1.5 },
}

Config.Life = {
	solo = {
		ic = "🐺",
		name = "Solo",
		hp = 1.5,
		bite = 1.3,
		followers = 0,
		desc = "You hunt alone. Much tougher and stronger than other creatures.",
	},
	pack = {
		ic = "🐾",
		name = "Pack",
		hp = 1,
		bite = 1,
		followers = 2,
		fscale = 0.9,
		fstat = 0.6,
		desc = "Two of your kind travel and fight beside you.",
	},
	hive = {
		ic = "🐝",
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
	land = { name = "Land animal", desc = "Walk a huge island with 6 biomes, from the Meadow to the Volcano." },
}

return Config
