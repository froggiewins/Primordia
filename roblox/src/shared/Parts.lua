-- Primordia (Roblox) part catalog: what each part costs, what it does and how it looks.
-- Each part's build(k) returns the pieces for its k-th copy. Piece fields:
--   shape  "Ell" (ellipsoid, default), "Ball", "Block", "Cyl" (length along Y) or "Wedge"
--   size   size in studs (scaled with the creature)
--   at     position as a fraction of the body's half size (front of the body is -Z)
--   off    extra offset in studs
--   rot    rotation in degrees, or look = a direction the piece's -Z points along
--   pivot  the joint point inside the piece, for swinging
--   swing  {axis, amp (degrees), speed, mode = "move" or "idle", phase}
--   mirror also add a copy on the other side
--   color  "body", "belly", "accent", "dark", "white" or a Color3
--   children  pieces fixed to this piece, placed in its own space
--   ground true if this piece touches the ground (legs)
local Parts = {}

local V = Vector3.new
local WHITE = Color3.fromRGB(245, 240, 225)
local DARK = Color3.fromRGB(25, 20, 25)
local M = Enum.Material

local list = {}
local byId = {}

local function add(def)
	def.max = def.max or 1
	def.stats = def.stats or {}
	list[#list + 1] = def
	byId[def.id] = def
end

local function eyePair(at, size)
	return {
		shape = "Ball", size = V(size, size, size), at = at, mirror = true, color = "white",
		children = { { shape = "Ball", size = V(size * 0.5, size * 0.5, size * 0.5), off = V(0, 0, -size * 0.32), color = "dark" } },
	}
end

local function teeth(at, count, spread, len)
	local out = {}
	for i = 1, count do
		local x = (i - (count + 1) / 2) * spread
		out[#out + 1] = { size = V(0.16, len, 0.16), at = at, off = V(x, 0, 0), color = "white", rot = V(180, 0, 0) }
	end
	return out
end

local function ring(n, radiusFrac, y, size, color, swing, mat)
	local out = {}
	for i = 1, n do
		local a = (i / n) * math.pi * 2
		local dir = V(math.cos(a), y, math.sin(a))
		out[#out + 1] = {
			size = size, at = V(math.cos(a) * radiusFrac, y, math.sin(a) * radiusFrac), look = dir,
			color = color, mat = mat, swing = swing and { axis = "X", amp = swing, speed = 9, mode = "idle", phase = i } or nil,
		}
	end
	return out
end

local function concat(...)
	local out = {}
	for _, t in ipairs({ ... }) do
		for _, p in ipairs(t) do
			out[#out + 1] = p
		end
	end
	return out
end

------------------------------------------------------------------ shared
add({
	id = "eyes", name = "Eyes", cat = "Look", cost = 5, max = 2,
	stages = { cell = true, sea = true, land = true },
	desc = "A pair of eyes. A second pair sits higher up.",
	build = function(k)
		if k == 1 then
			return { eyePair(V(0.42, 0.38, -0.82), 0.8) }
		end
		return { eyePair(V(0.28, 0.75, -0.55), 0.6) }
	end,
})

------------------------------------------------------------------ cell stage
add({
	id = "filter_mouth", name = "Filter Mouth", cat = "Mouth", cost = 0, diet = "herb",
	stages = { cell = true }, desc = "Sips up green plant bits.",
	build = function()
		return {
			{ size = V(1.5, 1.0, 0.6), at = V(0, -0.15, -0.95), color = "belly" },
			{ size = V(0.9, 0.55, 0.3), at = V(0, -0.15, -1.05), color = "dark" },
		}
	end,
})
add({
	id = "jaw_mouth", name = "Jaw Mouth", cat = "Mouth", cost = 20, diet = "carn", stats = { bite = 6 },
	stages = { cell = true }, desc = "Snapping jaws. Eats meat only.",
	build = function()
		return concat({
			{ size = V(1.5, 0.45, 1.1), at = V(0, 0.02, -0.9), off = V(0, 0, -0.3), color = "accent" },
			{ size = V(1.35, 0.4, 1.0), at = V(0, -0.25, -0.88), off = V(0, 0, -0.25), color = "accent", pivot = V(0, 0, 0.45),
				swing = { axis = "X", amp = 18, speed = 5, mode = "idle" } },
		}, teeth(V(0, -0.08, -1.0), 4, 0.3, 0.35))
	end,
})
add({
	id = "proboscis", name = "Proboscis", cat = "Mouth", cost = 30, diet = "omni", stats = { bite = 3 },
	stages = { cell = true }, desc = "A long sucker. Eats plants and meat.",
	build = function()
		return {
			{ size = V(0.4, 0.4, 2.0), at = V(0, 0, -0.95), off = V(0, 0, -0.8), color = "accent", pivot = V(0, 0, 1.0),
				swing = { axis = "Y", amp = 10, speed = 2, mode = "idle" },
				children = { { shape = "Ball", size = V(0.6, 0.6, 0.6), off = V(0, 0, -1.0), color = "accent" } } },
		}
	end,
})
add({
	id = "flagellum", name = "Flagellum", cat = "Move", cost = 15, max = 2, stats = { speed = 4 },
	stages = { cell = true }, desc = "A whip tail that pushes you along.",
	build = function(k)
		local x = (k == 1) and 0 or 0.45
		return {
			{ size = V(0.35, 0.35, 1.6), at = V(x, 0, 0.95), off = V(0, 0, 0.7), pivot = V(0, 0, -0.8), color = "accent", mirror = k > 1,
				swing = { axis = "Y", amp = 25, speed = 9, mode = "move" },
				children = { { size = V(0.28, 0.28, 1.6), off = V(0, 0, 1.4), color = "accent" } } },
		}
	end,
})
add({
	id = "cilia", name = "Cilia", cat = "Move", cost = 10, stats = { speed = 3 },
	stages = { cell = true }, desc = "Tiny beating hairs all around you.",
	build = function()
		return ring(12, 1.0, 0, V(0.12, 0.12, 0.8), "belly", 30)
	end,
})
add({
	id = "spike", name = "Spike", cat = "Attack", cost = 15, max = 3, stats = { bite = 3 },
	stages = { cell = true }, desc = "A sharp spike that adds to your bite.",
	build = function(k)
		local dirs = { V(0, 0.4, -1), V(1, 0.3, 0), V(-1, 0.3, 0) }
		local d = dirs[k].Unit
		return { { size = V(0.4, 0.4, 1.8), at = d, off = d * 0.6, look = d, color = "white" } }
	end,
})
add({
	id = "shell_plate", name = "Shell Plate", cat = "Defend", cost = 20, max = 3, stats = { def = 0.08, hp = 8 },
	stages = { cell = true }, desc = "A hard plate that blocks damage.",
	build = function(k)
		local spots = { { V(0, 0.9, 0), V(0, 0, 0) }, { V(0, 0.55, 0.75), V(40, 0, 0) }, { V(0, 0.55, -0.6), V(-35, 0, 0) } }
		local s = spots[k]
		return { { size = V(2.6, 0.5, 2.2), at = s[1], rot = s[2], color = "accent", mat = M.Slate } }
	end,
})
add({
	id = "tide_fronds", name = "Tide Fronds", cat = "Biome", biome = "tide", cost = 35, stats = { speed = 2, regen = 0.5 },
	stages = { cell = true }, desc = "Waving fronds from the Tide Pool. Faster healing.",
	build = function()
		local out = {}
		for i = 1, 3 do
			out[#out + 1] = { size = V(0.2, 1.4, 0.7), at = V(0.9, 0.2, -0.5 + i * 0.35), mirror = true, rot = V(0, 0, -30),
				pivot = V(0, -0.6, 0), color = Color3.fromRGB(120, 210, 150), swing = { axis = "Z", amp = 20, speed = 3, mode = "idle", phase = i } }
		end
		return out
	end,
})
add({
	id = "glow_spots", name = "Glow Spots", cat = "Biome", biome = "glow", cost = 35, stats = { hp = 6, speed = 1 },
	stages = { cell = true }, desc = "Glowing spots from the Glow Garden.",
	build = function()
		local out = {}
		local dirs = { V(0.5, 0.7, 0.3), V(-0.5, 0.7, 0.3), V(0.8, 0.1, 0.5), V(-0.8, 0.1, 0.5), V(0, 0.9, -0.2), V(0, 0.5, 0.85) }
		for _, d in ipairs(dirs) do
			local u = d.Unit
			out[#out + 1] = { shape = "Ball", size = V(0.6, 0.6, 0.6), at = u * 0.96, color = Color3.fromRGB(80, 230, 255), mat = M.Neon }
		end
		return out
	end,
})
add({
	id = "toxin_sac", name = "Toxin Sac", cat = "Biome", biome = "murk", cost = 40, stats = { poison = 3 },
	stages = { cell = true }, desc = "From the Toxic Murk. Your bites poison prey.",
	build = function()
		return { { shape = "Ball", size = V(1.7, 1.7, 1.7), at = V(0, -0.3, 0.85), color = Color3.fromRGB(150, 230, 60),
			mat = M.Glass, transp = 0.25 } }
	end,
})
add({
	id = "heat_plates", name = "Heat Plates", cat = "Biome", biome = "vents", cost = 40, stats = { def = 0.15 },
	stages = { cell = true }, desc = "Glowing plates from the Warm Vents.",
	build = function()
		local out = {}
		for i = 1, 3 do
			out[#out + 1] = { size = V(1.3, 0.3, 1.0), at = V(0, 0.95, -0.6 + i * 0.4), rot = V(-15 + i * 15, 0, 0),
				color = Color3.fromRGB(255, 120, 50), mat = M.CrackedLava }
		end
		return out
	end,
})

------------------------------------------------------------------ sea
add({
	id = "gill_filter", name = "Filter Mouth", cat = "Mouth", cost = 0, diet = "herb",
	stages = { sea = true }, desc = "Gulps down sea plants.",
	build = function()
		return {
			{ size = V(1.0, 0.8, 0.5), at = V(0, -0.2, -0.97), color = "dark" },
			{ size = V(0.1, 1.0, 0.15), at = V(0.92, 0, -0.45), mirror = true, color = "dark" },
			{ size = V(0.1, 1.0, 0.15), at = V(0.95, 0, -0.32), mirror = true, color = "dark" },
		}
	end,
})
add({
	id = "fish_jaws", name = "Fish Jaws", cat = "Mouth", cost = 30, diet = "carn", stats = { bite = 10 },
	stages = { sea = true }, desc = "Big toothy jaws. Eats meat only.",
	build = function()
		return concat({
			{ size = V(1.6, 0.6, 1.8), at = V(0, 0.05, -0.85), off = V(0, 0, -0.3), color = "body" },
			{ size = V(1.4, 0.5, 1.6), at = V(0, -0.35, -0.82), off = V(0, 0, -0.3), color = "belly", pivot = V(0, 0, 0.7),
				swing = { axis = "X", amp = 14, speed = 3, mode = "idle" } },
		}, teeth(V(0, -0.12, -1.02), 5, 0.26, 0.4))
	end,
})
add({
	id = "snout_beak", name = "Beak Snout", cat = "Mouth", cost = 40, diet = "omni", stats = { bite = 6 },
	stages = { sea = true }, desc = "A hard beak. Eats plants and meat.",
	build = function()
		return { { size = V(0.9, 0.7, 1.8), at = V(0, -0.1, -0.95), off = V(0, 0, -0.5), color = "accent", mat = M.Slate } }
	end,
})
add({
	id = "side_fins", name = "Side Fins", cat = "Move", cost = 20, max = 2, stats = { speed = 3 },
	stages = { sea = true }, desc = "A pair of fins for steering and speed.",
	build = function(k)
		return { { size = V(2.0, 0.15, 1.1), at = V(0.85, -0.3, -0.3 + (k - 1) * 0.55), off = V(0.8, 0, 0), pivot = V(-1.0, 0, 0),
			mirror = true, rot = V(0, 15, -15), color = "accent", swing = { axis = "Z", amp = 20, speed = 5, mode = "move", phase = k } } }
	end,
})
add({
	id = "tail_fin", name = "Tail Fin", cat = "Move", cost = 25, stats = { speed = 6 },
	stages = { sea = true }, desc = "A strong tail for fast swimming.",
	build = function()
		return { { size = V(0.25, 0.9, 1.6), at = V(0, 0, 0.95), off = V(0, 0, 0.6), pivot = V(0, 0, -0.8), color = "body",
			swing = { axis = "Y", amp = 22, speed = 6, mode = "move" },
			children = {
				{ size = V(0.18, 2.6, 1.4), off = V(0, 0.8, 1.1), rot = V(-35, 0, 0), color = "accent" },
				{ size = V(0.18, 2.6, 1.4), off = V(0, -0.8, 1.1), rot = V(35, 0, 0), color = "accent" },
			} } }
	end,
})
add({
	id = "dorsal_fin", name = "Dorsal Fin", cat = "Defend", cost = 20, stats = { hp = 15, speed = 1 },
	stages = { sea = true }, desc = "A tall fin along your back.",
	build = function()
		return { { size = V(0.2, 1.8, 2.4), at = V(0, 0.9, 0.05), off = V(0, 0.5, 0), rot = V(-12, 0, 0), color = "accent" } }
	end,
})
add({
	id = "spines", name = "Spines", cat = "Attack", cost = 25, max = 2, stats = { bite = 4, def = 0.05 },
	stages = { sea = true }, desc = "Sharp spines that hurt anything that bites you.",
	build = function(k)
		local out = {}
		for i = 1, 4 do
			local z = -0.6 + i * 0.3
			local d = (k == 1) and V(0, 1, 0.3) or V(0.8, 0.4, 0.3)
			out[#out + 1] = { size = V(0.25, 0.25, 1.5), at = V(k == 1 and 0 or 0.8, k == 1 and 0.95 or 0.4, z), look = d.Unit,
				off = d.Unit * 0.4, color = "white", mirror = k > 1 }
		end
		return out
	end,
})
add({
	id = "scales", name = "Armor Scales", cat = "Defend", cost = 30, max = 2, stats = { def = 0.1, hp = 15 },
	stages = { sea = true }, desc = "Overlapping hard scales.",
	build = function(k)
		local out = {}
		for i = 1, 3 do
			out[#out + 1] = { size = V(0.35, 1.5 - k * 0.2, 1.6), at = V(0.88, 0.25 - (k - 1) * 0.45, -0.75 + i * 0.45),
				mirror = true, color = "accent", mat = M.Slate }
		end
		return out
	end,
})
add({
	id = "barbels", name = "Barbels", cat = "Look", cost = 10, stats = { regen = 0.3 },
	stages = { sea = true }, desc = "Whiskers that feel for food.",
	build = function()
		return { { size = V(0.1, 0.1, 1.6), at = V(0.35, -0.45, -0.95), look = V(0.5, -0.4, -1).Unit, off = V(0.2, -0.2, -0.6),
			mirror = true, color = "accent", pivot = V(0, 0, 0.8), swing = { axis = "X", amp = 12, speed = 3, mode = "idle" } } }
	end,
})
add({
	id = "coral_crown", name = "Coral Crown", cat = "Biome", biome = "reef", cost = 50, stats = { hp = 25 },
	stages = { sea = true }, desc = "Branching coral from the Coral Reef.",
	build = function()
		local cols = { Color3.fromRGB(255, 110, 150), Color3.fromRGB(255, 170, 80), Color3.fromRGB(190, 90, 255) }
		local out = {}
		for i = 1, 5 do
			local a = (i - 3) * 0.35
			out[#out + 1] = { size = V(0.35, 1.6, 0.35), at = V(math.sin(a) * 0.4, 0.85, -0.45 + (i % 2) * 0.3), rot = V(0, 0, math.deg(a) * 1.5),
				off = V(0, 0.6, 0), color = cols[(i % 3) + 1], children = { { shape = "Ball", size = V(0.6, 0.6, 0.6), off = V(0, 0.8, 0), color = cols[((i + 1) % 3) + 1] } } }
		end
		return out
	end,
})
add({
	id = "kelp_frills", name = "Kelp Frills", cat = "Biome", biome = "kelp", cost = 50, stats = { speed = 3, regen = 0.8 },
	stages = { sea = true }, desc = "Waving kelp from the Kelp Forest. Faster healing.",
	build = function()
		local out = {}
		for i = 1, 4 do
			out[#out + 1] = { size = V(0.12, 1.8, 0.8), at = V(0.7, 0.55, -0.8 + i * 0.4), mirror = true, rot = V(0, 0, -40),
				pivot = V(0, -0.8, 0), color = Color3.fromRGB(90, 170, 60), swing = { axis = "Z", amp = 18, speed = 2, mode = "idle", phase = i } }
		end
		return out
	end,
})
add({
	id = "frost_fins", name = "Frost Fins", cat = "Biome", biome = "frozen", cost = 55, stats = { def = 0.1, speed = 2 },
	stages = { sea = true }, desc = "Icy fins from the Frozen Sea.",
	build = function()
		return { { size = V(2.4, 0.15, 1.6), at = V(0.8, 0.4, 0.1), off = V(0.9, 0, 0), pivot = V(-1.2, 0, 0), mirror = true, rot = V(0, 0, 25),
			color = Color3.fromRGB(190, 240, 255), mat = M.Glass, transp = 0.2, swing = { axis = "Z", amp = 12, speed = 3, mode = "move" } } }
	end,
})
add({
	id = "lava_scales", name = "Lava Scales", cat = "Biome", biome = "firevents", cost = 60, stats = { def = 0.18 },
	stages = { sea = true }, desc = "Hot scales from the Fire Vents.",
	build = function()
		local out = {}
		for i = 1, 4 do
			out[#out + 1] = { size = V(1.1, 0.35, 0.9), at = V(0, 0.92, -0.75 + i * 0.35), rot = V(-10, 0, 0),
				color = Color3.fromRGB(255, 110, 40), mat = M.CrackedLava }
		end
		return out
	end,
})
add({
	id = "angler_lure", name = "Angler Lure", cat = "Biome", biome = "abyss", cost = 60, stats = { bite = 6 },
	stages = { sea = true }, desc = "A glowing lure from the Abyss.",
	build = function()
		return { { size = V(0.15, 0.15, 2.4), at = V(0, 0.9, -0.6), look = V(0, 0.8, -0.6).Unit, off = V(0, 0.9, -0.7), color = "accent",
			pivot = V(0, 0, 1.2), swing = { axis = "X", amp = 10, speed = 2, mode = "idle" },
			children = { { shape = "Ball", size = V(0.7, 0.7, 0.7), off = V(0, 0, -1.3), color = Color3.fromRGB(150, 255, 230), mat = M.Neon } } } }
	end,
})

------------------------------------------------------------------ land
add({
	id = "grazer_muzzle", name = "Grazing Muzzle", cat = "Mouth", cost = 0, diet = "herb",
	stages = { land = true }, desc = "A soft muzzle for eating plants.",
	build = function()
		return { { size = V(1.8, 1.3, 1.5), at = V(0, -0.15, -0.9), off = V(0, 0, -0.35), color = "belly",
			children = { { shape = "Ball", size = V(0.5, 0.5, 0.5), off = V(0, 0.25, -0.7), color = "dark" } } } }
	end,
})
add({
	id = "land_jaws", name = "Hunter Jaws", cat = "Mouth", cost = 35, diet = "carn", stats = { bite = 12 },
	stages = { land = true }, desc = "Strong jaws with sharp teeth. Eats meat only.",
	build = function()
		return concat({
			{ size = V(1.9, 0.8, 2.2), at = V(0, 0.05, -0.85), off = V(0, 0, -0.55), color = "body" },
			{ size = V(1.7, 0.6, 2.0), at = V(0, -0.4, -0.82), off = V(0, 0, -0.5), color = "belly", pivot = V(0, 0, 0.9),
				swing = { axis = "X", amp = 16, speed = 3, mode = "idle" } },
		}, teeth(V(0, -0.15, -1.0), 6, 0.28, 0.5))
	end,
})
add({
	id = "land_beak", name = "Beak", cat = "Mouth", cost = 45, diet = "omni", stats = { bite = 8 },
	stages = { land = true }, desc = "A hooked beak. Eats plants and meat.",
	build = function()
		return { { size = V(1.1, 0.9, 2.0), at = V(0, -0.05, -0.9), off = V(0, 0, -0.7), rot = V(10, 0, 0), color = "accent", mat = M.Slate } }
	end,
})
add({
	id = "legs", name = "Legs", cat = "Move", cost = 25, max = 3, stats = { speed = 6 },
	stages = { land = true }, desc = "A pair of legs. More legs, more speed.",
	build = function(k, total)
		-- A single pair stands under the middle of the body.
		local zs = total == 1 and { 0 } or { -0.55, 0.55, 0 }
		return { { size = V(0.9, 3.2, 0.9), at = V(0.6, -0.45, zs[k]), pivot = V(0, 1.4, 0), mirror = true, color = "body", ground = true,
			swing = { axis = "X", amp = 35, speed = 9, mode = "move", phase = (k % 2) * math.pi },
			children = { { size = V(1.0, 0.45, 1.4), off = V(0, -1.45, -0.25), color = "accent" } } } }
	end,
})
add({
	id = "claw_arms", name = "Claw Arms", cat = "Attack", cost = 40, stats = { bite = 7 },
	stages = { land = true }, desc = "Front arms with hooked claws.",
	build = function()
		return { { size = V(0.6, 2.2, 0.6), at = V(0.75, -0.1, -0.75), pivot = V(0, 1.0, 0), rot = V(-40, 0, 0), mirror = true, color = "body",
			swing = { axis = "X", amp = 15, speed = 3, mode = "idle" },
			children = {
				{ size = V(0.18, 0.18, 0.8), off = V(0.2, -1.15, -0.3), rot = V(30, 0, 0), color = "white" },
				{ size = V(0.18, 0.18, 0.8), off = V(-0.2, -1.15, -0.3), rot = V(30, 0, 0), color = "white" },
				{ size = V(0.18, 0.18, 0.8), off = V(0, -1.2, -0.35), rot = V(30, 0, 0), color = "white" },
			} } }
	end,
})
add({
	id = "horns", name = "Horns", cat = "Attack", cost = 30, max = 2, stats = { bite = 5 },
	stages = { land = true }, desc = "Horns for ramming. A second copy adds a nose horn.",
	build = function(k)
		if k == 1 then
			return { { size = V(0.45, 0.45, 2.0), at = V(0.35, 0.7, -0.8), look = V(0.35, 0.8, -0.5).Unit, off = V(0.3, 0.6, -0.3),
				mirror = true, color = "white" } }
		end
		return { { size = V(0.5, 0.5, 1.6), at = V(0, 0.2, -1.0), look = V(0, 0.7, -0.7).Unit, off = V(0, 0.4, -0.9), color = "white" } }
	end,
})
add({
	id = "tail", name = "Tail", cat = "Move", cost = 20, stats = { speed = 2, hp = 10 },
	stages = { land = true }, desc = "A long tail for balance.",
	build = function()
		return { { size = V(0.9, 0.9, 3.4), at = V(0, 0.1, 0.95), off = V(0, 0, 1.4), pivot = V(0, 0, -1.7), rot = V(-8, 0, 0), color = "body",
			swing = { axis = "Y", amp = 14, speed = 3, mode = "idle" },
			children = { { size = V(0.5, 0.5, 1.8), off = V(0, 0, 2.2), color = "accent" } } } }
	end,
})
add({
	id = "back_plates", name = "Back Plates", cat = "Defend", cost = 30, max = 2, stats = { def = 0.1 },
	stages = { land = true }, desc = "Bony plates down your back.",
	build = function(k)
		local out = {}
		for i = 1, 4 do
			out[#out + 1] = { size = V(0.25, 1.5 - (k - 1) * 0.4, 1.3), at = V(k == 1 and 0 or 0.45, 0.95, -0.75 + i * 0.35),
				rot = V(0, 0, k == 1 and 0 or -25), mirror = k > 1, color = "accent", mat = M.Slate }
		end
		return out
	end,
})
add({
	id = "land_spikes", name = "Spikes", cat = "Attack", cost = 25, stats = { bite = 3, def = 0.05 },
	stages = { land = true }, desc = "Spikes on your sides and back.",
	build = function()
		local out = {}
		for i = 1, 3 do
			local d = V(0.8, 0.6, 0.2).Unit
			out[#out + 1] = { size = V(0.3, 0.3, 1.4), at = V(0.7, 0.55, -0.6 + i * 0.4), look = d, off = d * 0.4, mirror = true, color = "white" }
		end
		return out
	end,
})
add({
	id = "ears", name = "Ears", cat = "Look", cost = 10, stats = { regen = 0.4 },
	stages = { land = true }, desc = "Big ears that hear danger, so you heal faster.",
	build = function()
		return { { size = V(0.25, 1.4, 0.8), at = V(0.45, 0.8, -0.75), rot = V(-10, 0, -25), mirror = true, color = "body", pivot = V(0, -0.6, 0),
			swing = { axis = "Z", amp = 8, speed = 2, mode = "idle" } } }
	end,
})
add({
	id = "wings", name = "Wings", cat = "Move", cost = 45, stats = { speed = 5 },
	stages = { land = true }, desc = "Wide wings that help you run faster.",
	build = function()
		return { { size = V(3.6, 0.15, 1.9), at = V(0.85, 0.6, -0.1), off = V(1.6, 0, 0), pivot = V(-1.8, 0, 0), mirror = true, rot = V(0, 0, 15),
			color = "accent", swing = { axis = "Z", amp = 22, speed = 2.5, mode = "idle" } } }
	end,
})
add({
	id = "mane", name = "Mane", cat = "Biome", biome = "meadow", cost = 55, stats = { hp = 30 },
	stages = { land = true }, desc = "A thick mane from the Meadow.",
	build = function()
		local out = {}
		for i = 1, 12 do
			local a = (i / 12) * math.pi * 2
			local d = V(math.cos(a), math.sin(a) + 0.2, 0.2)
			if math.sin(a) > -0.55 then
				out[#out + 1] = { size = V(0.55, 0.55, 1.6), at = V(math.cos(a) * 0.85, math.sin(a) * 0.85, -0.55), look = d.Unit,
					color = "accent", mat = M.Fabric }
			end
		end
		return out
	end,
})
add({
	id = "vine_tail", name = "Vine Tail", cat = "Biome", biome = "jungle", cost = 55, stats = { speed = 3, regen = 0.8 },
	stages = { land = true }, desc = "A leafy vine tail from the Jungle. Faster healing.",
	build = function()
		local green = Color3.fromRGB(70, 160, 60)
		return { { size = V(0.55, 0.55, 4.2), at = V(0, 0.2, 0.95), off = V(0, 0, 1.8), pivot = V(0, 0, -2.1), color = green,
			swing = { axis = "Y", amp = 18, speed = 2, mode = "idle" },
			children = {
				{ size = V(1.2, 0.1, 0.7), off = V(0.5, 0, 0.6), color = Color3.fromRGB(110, 200, 80) },
				{ size = V(1.2, 0.1, 0.7), off = V(-0.5, 0, 1.4), color = Color3.fromRGB(110, 200, 80) },
				{ size = V(1.2, 0.1, 0.7), off = V(0.5, 0, 2.0), color = Color3.fromRGB(110, 200, 80) },
			} } }
	end,
})
add({
	id = "sand_frill", name = "Sand Frill", cat = "Biome", biome = "desert", cost = 55, stats = { def = 0.1, speed = 2 },
	stages = { land = true }, desc = "A wide neck frill from the Desert.",
	build = function()
		return { { size = V(2.4, 2.2, 0.2), at = V(0.45, 0.45, -0.65), rot = V(-15, -20, -20), mirror = true, color = Color3.fromRGB(230, 170, 90) } }
	end,
})
add({
	id = "wool_coat", name = "Wool Coat", cat = "Biome", biome = "tundra", cost = 60, stats = { hp = 40, def = 0.05 },
	stages = { land = true }, desc = "Thick wool from the Tundra.",
	build = function()
		return { { size = V(4.4, 3.4, 6.2), at = V(0, 0.18, 0.1), color = Color3.fromRGB(240, 236, 226), mat = M.Fabric } }
	end,
})
add({
	id = "swamp_gills", name = "Swamp Gills", cat = "Biome", biome = "swamp", cost = 55, stats = { regen = 1, swim = 8 },
	stages = { land = true }, desc = "Feathery gills from the Swamp. Swim fast and heal faster.",
	build = function()
		local out = {}
		for i = 1, 3 do
			out[#out + 1] = { size = V(0.25, 1.3, 0.25), at = V(0.55, 0.3 + i * 0.12, -0.55), rot = V(0, 0, -50 + i * 15), off = V(0.4, 0.2, 0),
				mirror = true, color = Color3.fromRGB(255, 130, 170), pivot = V(0, -0.6, 0), swing = { axis = "Z", amp = 10, speed = 3, mode = "idle", phase = i } }
		end
		return out
	end,
})
add({
	id = "magma_plates", name = "Magma Plates", cat = "Biome", biome = "volcano", cost = 65, stats = { def = 0.18, bite = 4 },
	stages = { land = true }, desc = "Glowing rock plates from the Volcano.",
	build = function()
		local out = {}
		for i = 1, 4 do
			out[#out + 1] = { size = V(1.4, 0.45, 1.1), at = V(0, 0.95, -0.75 + i * 0.35), rot = V(-12, 0, 0),
				color = Color3.fromRGB(255, 100, 40), mat = M.CrackedLava }
		end
		return out
	end,
})

Parts.list = list
Parts.byId = byId
Parts.Categories = { "Mouth", "Move", "Attack", "Defend", "Look", "Biome" }

-- Total stats of a creature from its stage, parts and way of life.
function Parts.stats(stage, parts, life, Config)
	local base = Config.Base[stage]
	local s = { hp = base.hp, speed = base.speed, bite = base.bite, def = base.def, regen = base.regen, poison = 0, swim = 0, diet = "herb" }
	for _, id in ipairs(parts) do
		local def = byId[id]
		if def then
			for k, v in pairs(def.stats) do
				s[k] = (s[k] or 0) + v
			end
			if def.diet then
				s.diet = def.diet
			end
		end
	end
	local L = Config.Life[life or "pack"]
	if L and stage ~= "cell" then
		s.hp *= L.hp
		s.bite *= L.bite
	end
	s.def = math.min(s.def, 0.6)
	s.hp = math.floor(s.hp + 0.5)
	s.speed = math.min(s.speed, 34)
	return s
end

function Parts.count(parts, id)
	local n = 0
	for _, p in ipairs(parts) do
		if p == id then
			n += 1
		end
	end
	return n
end

return Parts
