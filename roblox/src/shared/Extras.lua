-- Primordia (Roblox) parts from the first Roblox version that the web version doesn't have, drawn with
-- the web version's models, and the cell stage's part categories. Adds them to the catalog.
-- model: which model it uses, tint: its own color, where: biomes it is found in.
local Extras = {}

local LIST = {
	{ "c_fronds", "Tide Fronds", "🌿", 14, "Wild", "kelpfronds", "#4fae6a", nil, { regen = 0.5 }, { "pool" }, k = 0.8 },
	{ "c_glow", "Glow Spots", "🌟", 16, "Wild", "glowspots", nil, nil, { stealth = 0.12 }, { "glow" }, k = 1.1 },
	{ "c_heat", "Heat Plates", "🔥", 18, "Wild", "magmaplates", nil, nil, { def = 0.1, thorns = 0.5 }, { "warm" }, k = 0.8 },
	{ "c_scum", "Murk Moss", "🍀", 14, "Wild", "mossback", "#8a9a3a", nil, { stealth = 0.08, hp = 2 }, { "murk" }, k = 0.6 },
	{ "barbels", "Barbels", "🐟", 12, "Details", "whiskers", "#d8b27a", "fish", { dnaBonus = 0.5, senseFossils = 1 }, { "kelp", "abyss" }, at = { 0, { 0.85, -0.45, 0 }, 0 } },
	{ "frostfin", "Frost Fin", "❄️", 22, "Wild", "dorsal", "#bfeaff", "fish", { def = 0.05, hp = 2 }, { "ice" }, at = { "back", { 0, 1, 0 }, 0 }, fn = 0.9 },
	{ "lavascales", "Lava Scales", "🌋", 26, "Wild", "magmaplates", "#5a2a22", "fish", { def = 0.08, thorns = 0.6 }, { "vents" }, at = { "mid", { 0, 0.9, 0.2 }, 0 } },
	{ "whiptail", "Whip Tail", "🦎", 16, "Limbs", "limb", nil, "land", { speed = 0.6 }, { "meadow", "desert" }, at = { "tail", { -1, 0.1, 0 }, 0 } },
	{ "vinetail", "Vine Tail", "🌱", 22, "Wild", "ribbontail", "#5c9a3c", "land", { speed = 0.4, stealth = 0.08 }, { "jungle" }, at = { "tail", { -1, 0.1, 0 }, 0 } },
	{ "sandfrill", "Sand Frill", "🏜️", 20, "Wild", "frill", "#d9b36c", "land", { def = 0.05, hungerMul = 0.8 }, { "desert" }, at = { 0, { -0.5, 0.45, 0.75 }, 1 } },
	{ "swampgills", "Swamp Gills", "🐸", 18, "Wild", "gills", "#6f8f4a", "land", { swim = 1, regen = 0.5 }, { "swamp" }, at = { 0, { -0.6, 0, 0.8 }, 1 } },
}

Extras.CellGroups = {
	c_filter = "Mouths", c_jaw = "Mouths", c_proboscis = "Mouths", c_eye = "Senses", c_tendril = "Senses",
	c_flagella = "Movement", c_cilia = "Movement", c_jet = "Movement", c_spike = "Weapons", c_electric = "Weapons", c_toxin = "Weapons", c_shell = "Defense",
}
Extras.CellOrder = { "Mouths", "Senses", "Movement", "Weapons", "Defense", "Wild" }

function Extras.add(C)
	for _, q in ipairs(LIST) do
		local id, cell = q[1], q[1]:sub(1, 2) == "c_"
		C.Parts[id] = { n = q[2], ic = q[3], c = q[4], cat = cell and "Cell" or q[5], model = q[6], tint = q[7], path = q[8], p = q[9], fn = q.fn, k = q.k, d = q[2] }
		if cell then
			Extras.CellGroups[id] = q[5]
		end
		table.insert(C.Order, id)
		C.Place[id] = q.at
		local f = C.Foot[q[6]]
		if f then
			C.Foot[id] = { f[1], f[2], f[3] }
		end
		for _, b in ipairs(q[10]) do
			table.insert(C.Bio[b].parts, id)
		end
	end
	C.Foot.whiptail = { 0.16, 0.16, 1 }
end

return Extras
