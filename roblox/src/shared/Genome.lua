--!native
-- Primordia (Roblox) creature designs, the same ones the web version uses: a bendable spine with a
-- thickness at every point, and parts attached to it. Front is +X, up is +Y, sideways is Z.
-- gen = { spine = {{x,y,r}, ...}, parts = {{t,v,o={x,y,z},n={x,y,z},m,s,sl,sw,rot,tx,tz,col}, ...}, color, color2, skin, seed }
local HttpService = game:GetService("HttpService")
local Catalog = require(script.Parent:WaitForChild("Catalog"))
local Config = require(script.Parent:WaitForChild("Config"))
local Extras = require(script.Parent:WaitForChild("Extras"))
if not Catalog.Parts.c_fronds then
	Extras.add(Catalog)
end

local Genome = {}
local PARTS, PLACE = Catalog.Parts, Catalog.Place
local TAU = math.pi * 2

Genome.SCALE = 2 -- studs for one unit of the web version
Genome.CAP = { cell = 14, sea = 36, land = 36 }
Genome.SKINS = { "scales", "leather", "smooth", "warty", "plated", "fur" }
Genome.SKIN_NAMES = { scales = "🐍 Scales", leather = "🐘 Leather", smooth = "🐸 Smooth, wet", warty = "🦎 Warty", plated = "🐊 Plated", fur = "🐻 Short fur" }

local isSkin = {}
for _, k in ipairs(Genome.SKINS) do
	isSkin[k] = true
end

------------------------------------------------------------------ the part list
for _, d in pairs(PARTS) do
	if d.leg then
		d.path = "land"
	end
	if d.cat == "Social" and not d.anim then
		d.anim = "frill"
	end
end

function Genome.groupOf(t)
	return Extras.CellGroups[t] or PARTS[t].cat
end

-- The tabs of the editor: every category with a part this stage can use, in the web version's order.
function Genome.categories(stage)
	if stage == "cell" then
		return Extras.CellOrder
	end
	local out = {}
	for _, t in ipairs(Catalog.Order) do
		if Genome.usable(t, stage) and not table.find(out, PARTS[t].cat) then
			out[#out + 1] = PARTS[t].cat
		end
	end
	return out
end

function Genome.usable(t, stage)
	local d = PARTS[t]
	if not d then
		return false
	end
	if stage == "cell" then
		return d.cat == "Cell"
	end
	return d.cat ~= "Cell" and (not d.path or d.path == (stage == "sea" and "fish" or "land"))
end

-- Every part has to be unlocked, as in the web version: by growing as a cell, finding glowing crystals
-- and fossils, or beating a species that has it. These are the ones you start with.
Genome.Starters = { "c_filter", "c_eye" }
function Genome.isLocked(t, unlocked)
	return not unlocked[t]
end

-- The biomes where a part turns up.
function Genome.homes(t, stage)
	local out = {}
	for _, b in ipairs(Config.Areas[stage].biomes) do
		if table.find(Catalog.Bio[b.bio].parts, t) then
			out[#out + 1] = b
		end
	end
	return out
end

-- The parts you know how to make when you leave the pond.
function Genome.evolveParts(gen, stage)
	local out = { "eye", "sac" }
	for _, p in ipairs(gen.parts) do
		if not table.find(out, p.t) then
			out[#out + 1] = p.t
		end
	end
	return out
end

-- The body as a row of balls around its middle, in studs: { position, radius }. The hitbox, the
-- colliders and eating all use these, so they match the creature you see.
function Genome.balls(gen, stage, scale)
	local u, L = Genome.SCALE * (scale or 1), Genome.layout(gen, stage)
	local out, S = {}, gen.spine
	local function add(x, y, r)
		out[#out + 1] = { Vector3.new(0, (y - L.cy) * u, -(x - L.cx) * u), r * u }
	end
	for i, v in ipairs(S) do
		add(v.x, v.y, v.r)
		local w = S[i + 1]
		if w and math.sqrt((v.x - w.x) ^ 2 + (v.y - w.y) ^ 2) > 0.7 * (v.r + w.r) then
			add((v.x + w.x) / 2, (v.y + w.y) / 2, (v.r + w.r) / 2)
		end
	end
	return out
end

-- How far a point is from a body's skin.
function Genome.distance(balls, cf, point)
	local p, best = cf:PointToObjectSpace(point), 1e9
	for _, b in ipairs(balls) do
		best = math.min(best, (p - b[1]).Magnitude - b[2])
	end
	return best
end

-- How far apart two bodies are.
function Genome.gap(a, acf, b, bcf)
	local rel, best = bcf:ToObjectSpace(acf), 1e9
	for _, p in ipairs(a) do
		local q = rel * p[1]
		for _, r in ipairs(b) do
			best = math.min(best, (q - r[1]).Magnitude - p[2] - r[2])
		end
	end
	return best
end

------------------------------------------------------------------ small helpers
local function unit(o)
	local l = math.sqrt(o[1] * o[1] + o[2] * o[2] + o[3] * o[3])
	return { o[1] / l, o[2] / l, o[3] / l }
end

local function P(t, v, o, m)
	local on = unit(o)
	return { t = t, v = v, o = on, n = table.clone(on), m = m or false, s = 1 }
end

function Genome.clone(gen)
	return HttpService:JSONDecode(HttpService:JSONEncode(gen))
end

local function round(x)
	return math.floor(x * 1000 + 0.5) / 1000
end

function Genome.encode(gen)
	local g = Genome.clone(gen)
	for _, v in ipairs(g.spine) do
		v.x, v.y, v.r = round(v.x), round(v.y), round(v.r)
	end
	for _, p in ipairs(g.parts) do
		for i = 1, 3 do
			p.o[i], p.n[i] = round(p.o[i]), round(p.n[i])
		end
	end
	return HttpService:JSONEncode(g)
end

-- True when two designs are the same shape. (Encoded texts can list the same things in another order.)
function Genome.same(a, b)
	if type(a) ~= type(b) then
		return false
	elseif type(a) == "number" then
		return math.abs(a - b) < 0.003
	elseif type(a) ~= "table" then
		return a == b
	end
	for k, v in pairs(a) do
		if not Genome.same(v, b[k]) then
			return false
		end
	end
	for k in pairs(b) do
		if a[k] == nil then
			return false
		end
	end
	return true
end

function Genome.decode(text)
	local ok, g = pcall(HttpService.JSONDecode, HttpService, text)
	return ok and g or nil
end

function Genome.count(p)
	return p.m and 2 or 1
end

function Genome.complexity(gen)
	local n = 0
	for _, p in ipairs(gen.parts) do
		n += Genome.count(p)
	end
	return n
end

function Genome.cost(gen)
	local n = 0
	for _, p in ipairs(gen.parts) do
		n += PARTS[p.t].c * Genome.count(p)
	end
	return n
end

function Genome.hasMouth(gen)
	for _, p in ipairs(gen.parts) do
		if PARTS[p.t].mouth or p.t == "c_filter" or p.t == "c_jaw" or p.t == "c_proboscis" then
			return true
		end
	end
	return false
end

------------------------------------------------------------------ starting bodies
function Genome.default(stage, from)
	local color = from and from.color or "#5fbf9e"
	if stage == "cell" then
		return {
			spine = { { x = 0, y = 0, r = 1 } },
			parts = { P("c_filter", 0, { 1, 0, 0 }), P("c_eye", 0, { 0.6, 0.55, 0.55 }, true) },
			color = color,
			color2 = "#c8732e",
			skin = "smooth",
			seed = 2.4,
		}
	end
	-- The mouth you grew as a cell decides what you can eat now.
	local has = {}
	for _, p in ipairs(from and from.parts or {}) do
		has[p.t] = true
	end
	local mouth = ((has.c_jaw and has.c_filter) or has.c_proboscis) and "maw" or has.c_jaw and "jaw" or "beak"
	if stage == "sea" then
		return {
			spine = { { x = 1.4, y = 1.5, r = 0.44 }, { x = 0.6, y = 1.52, r = 0.62 }, { x = -0.2, y = 1.52, r = 0.56 }, { x = -1, y = 1.5, r = 0.36 }, { x = -1.6, y = 1.5, r = 0.2 } },
			parts = { P(mouth, 0, { 1, -0.12, 0 }), P("eye", 0, { 0.35, 0.45, 0.8 }, true), P("tailfin", 4, { -1, 0, 0 }), P("dorsal", 2, { 0, 1, 0 }), P("pecfin", 1, { 0, -0.25, 1 }, true), P("sac", 1, { 0.2, -0.95, 0 }) },
			color = color,
			color2 = "#f2e6a0",
			skin = "scales",
		}
	end
	return {
		spine = { { x = 1.4, y = 1.7, r = 0.5 }, { x = 0.5, y = 1.5, r = 0.62 }, { x = -0.4, y = 1.45, r = 0.58 }, { x = -1.3, y = 1.25, r = 0.42 } },
		parts = { P(mouth, 0, { 1, -0.15, 0 }), P("eye", 0, { 0.55, 0.5, 0.6 }, true), P("leg", 1, { 0, -0.55, 0.85 }, true), P("leg", 3, { 0, -0.55, 0.85 }, true), P("sac", 1, { 0.3, -0.9, 0 }) },
		color = color,
		color2 = "#f2e6a0",
		skin = "leather",
	}
end

------------------------------------------------------------------ checking a design (the server runs this on everything players send)
local function num(x, lo, hi, def)
	if type(x) ~= "number" or x ~= x then
		return def
	end
	return math.clamp(x, lo, hi)
end

local function hex(x, def)
	return type(x) == "string" and x:match("^#%x%x%x%x%x%x$") or def
end

function Genome.clean(gen, stage)
	if type(gen) ~= "table" or type(gen.spine) ~= "table" or type(gen.parts) ~= "table" then
		return nil
	end
	local g = { spine = {}, parts = {}, color = hex(gen.color, "#5fbf9e"), color2 = hex(gen.color2, "#f2e6a0"), skin = isSkin[gen.skin] and gen.skin or stage == "cell" and "smooth" or "scales", seed = num(gen.seed, 0, 99, 2) }
	if stage == "cell" then
		g.spine[1] = { x = 0, y = 0, r = 1 }
	else
		for i, v in ipairs(gen.spine) do
			if i > 14 or type(v) ~= "table" then
				break
			end
			local r = num(v.r, 0.16, 1.5, 0.5)
			g.spine[i] = { x = num(v.x, -14, 14, 0), y = num(v.y, r * 0.6, 7, 1.5), r = r }
		end
		if #g.spine < 2 then
			return nil
		end
		for i = 2, #g.spine do
			local a, b = g.spine[i], g.spine[i - 1]
			if math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) > 1.6 then
				return nil
			end
		end
	end
	for i, p in ipairs(gen.parts) do
		if i > 40 then
			return nil
		end
		if type(p) ~= "table" or not Genome.usable(p.t, stage) or type(p.o) ~= "table" or type(p.n) ~= "table" then
			return nil
		end
		local o, n = {}, {}
		for k = 1, 3 do
			o[k] = num(p.o[k], -2, 2, 0)
			n[k] = num(p.n[k], -1, 1, 0)
		end
		if math.abs(n[1]) + math.abs(n[2]) + math.abs(n[3]) < 0.01 then
			n = { 0, 1, 0 }
		end
		local function opt(x, lo, hi, def)
			local y = num(x, lo, hi, def)
			return y ~= def and y or nil
		end
		g.parts[i] = {
			t = p.t, v = math.floor(num(p.v, 0, #g.spine - 1, 0)), o = o, n = n, m = p.m == true,
			s = num(p.s, 0.5, 2.5, 1), sl = opt(p.sl, 0.35, 3, 1), sw = opt(p.sw, 0.35, 2.5, 1),
			rot = opt(p.rot, -TAU, TAU, 0), tx = opt(p.tx, -1.6, 1.6, 0), tz = opt(p.tz, -1.6, 1.6, 0), col = hex(p.col, nil),
		}
	end
	if Genome.complexity(g) > Genome.CAP[stage] then
		return nil
	end
	return g
end

------------------------------------------------------------------ geometry shared by the server's hitbox and the drawn body
-- Where a part sits and which way it points. sg is 1, or -1 for the mirrored copy.
function Genome.pose(gen, p, sg)
	local v = gen.spine[math.min(p.v, #gen.spine - 1) + 1]
	local n = Vector3.new(p.n[1], p.n[2], p.n[3] * sg)
	return Vector3.new(v.x + p.o[1] * v.r, v.y + p.o[2] * v.r, p.o[3] * v.r * sg), n.Unit
end

-- The body's middle, its half size and the height of the ground under it, all in web units.
function Genome.layout(gen, stage)
	if stage == "cell" then
		return { cx = 0, cy = 0, hx = 1.05, hy = 0.95, hz = 1, ground = -1.3, len = 2.1 }
	end
	local x0, x1, y0, y1, r = 1e9, -1e9, 1e9, -1e9, 0
	for _, v in ipairs(gen.spine) do
		x0, x1 = math.min(x0, v.x - v.r), math.max(x1, v.x + v.r)
		y0, y1 = math.min(y0, v.y - v.r), math.max(y1, v.y + v.r)
		r = math.max(r, v.r)
	end
	local legs = false
	for _, p in ipairs(gen.parts) do
		legs = legs or PARTS[p.t].leg ~= nil
	end
	local ground = stage == "land" and (legs and 0 or y0 + 0.06) or y0 - 0.3
	return { cx = (x0 + x1) / 2, cy = (y0 + y1) / 2, hx = (x1 - x0) / 2, hy = (y1 - y0) / 2, hz = r, ground = ground, len = x1 - x0, legs = legs }
end

------------------------------------------------------------------ what parts do in this game
local CELL = {
	c_jaw = { bite = 4 }, c_proboscis = { bite = 2 }, c_flagella = { speed = 2.2 }, c_cilia = { speed = 1 }, c_jet = { speed = 3 },
	c_spike = { bite = 1, thorns = 2 }, c_shell = { def = 0.15 }, c_electric = { bite = 4 }, c_toxin = { poison = 2.5 },
	c_tendril = { reach = 2 }, c_eye = { reach = 0.5 }, c_filter = {},
}
local ABILITY = {
	strike = { "bite", 4.8 }, charge = { "bite", 3 }, sting = { "poison", 2.5 }, swipe = { "bite", 2.4 }, pounce = { "bite", 2 }, grapple = { "bite", 2 },
	stomp = { "bite", 3 }, shock = { "bite", 4 }, frost = { "bite", 4 }, fire = { "bite", 5 }, spit = { "bite", 3 }, sprint = { "speed", 1.5 },
	leap = { "speed", 1 }, glide = { "speed", 1.5 }, camo = { "stealth", 0.15 }, flash = { "stealth", 0.1 },
	sing = { "stealth", 0.05 }, dance = { "stealth", 0.05 }, charm = { "stealth", 0.05 }, pose = { "stealth", 0.05 },
}
local PASSIVE = {
	def = { "def", 1 }, hp = { "hp", 4 }, crit = { "crit", 1 }, drain = { "drain", 1 }, stealth = { "stealth", 1 }, thorns = { "thorns", 3 }, regen = { "regen", 1.5 },
	swim = { "swim", 3 }, forage = { "dna", 1 }, graze = { "regen", 0.8 }, intimidate = { "stealth", 0.08 }, dnaBonus = { "dna", 1 }, speed = { "speed", 1.35 },
	insight = { "stealth", 0.2 }, revealFossils = { "reach", 1 }, senseFossils = { "reach", 1 }, revealCre = { "reach", 1 },
}

-- What one copy of a part adds.
function Genome.effects(t, stage)
	if CELL[t] then
		return CELL[t]
	end
	local d, out = PARTS[t], {}
	local function add(k, v)
		out[k] = (out[k] or 0) + v
	end
	for k, v in pairs(d.a or {}) do
		local q = ABILITY[k]
		if q then
			add(q[1], q[2] * v)
		end
	end
	for k, v in pairs(d.p or {}) do
		if k == "hungerMul" then
			add("regen", (1 - v) * 4)
		elseif PASSIVE[k] then
			add(PASSIVE[k][1], PASSIVE[k][2] * v)
		end
	end
	if d.vis then
		add("reach", 0.5 * d.vis)
	end
	if d.fn and stage == "sea" then
		add("speed", 1.35 * d.fn)
	end
	return out
end

local NAMES = {
	{ "hp", "Health" }, { "speed", "Speed" }, { "bite", "Bite" }, { "def", "Defense", true }, { "regen", "Healing" }, { "poison", "Poison" }, { "thorns", "Thorns" },
	{ "crit", "Critical hits", true }, { "drain", "Life from bites", true }, { "stealth", "Stealth", true }, { "swim", "Swimming" }, { "dna", "DNA per meal" }, { "reach", "Food reach" },
}

-- A plain list of a part's effects for the editor.
function Genome.describe(t, stage)
	local d, out = PARTS[t], {}
	local m = d.mouth
	if m then
		out[1] = (m[1] == 1 and m[2] == 1 and "Eats plants and meat" or m[1] == 1 and "Eats plants" or "Eats meat") .. ", bite " .. m[3] * 3
	elseif t == "c_filter" then
		out[1] = "Eats plants"
	elseif t == "c_jaw" then
		out[1] = "Eats meat"
	elseif t == "c_proboscis" then
		out[1] = "Eats plants and meat"
	elseif d.leg then
		out[1] = "Walk faster"
	end
	local e = Genome.effects(t, stage)
	for _, q in ipairs(NAMES) do
		local v = e[q[1]]
		if v and v ~= 0 then
			local n = q[3] and math.floor(v * 100 + 0.5) .. "%" or tostring(math.floor(v * 10 + 0.5) / 10)
			out[#out + 1] = (v > 0 and "+" or "") .. n .. " " .. q[2]
		end
	end
	return table.concat(out, "  ·  ")
end

function Genome.stats(gen, stage, lifeKey)
	local base = Config.Base[stage]
	local s = { hp = base.hp, speed = base.speed, bite = base.bite, def = 0, regen = base.regen, poison = 0, swim = 0, thorns = 0, crit = 0, drain = 0, stealth = 0, dna = 0, reach = 0 }
	local plant, meat, mouthBite, legs, hip = false, false, 0, 0, 0
	for _, p in ipairs(gen.parts) do
		local d, k = PARTS[p.t], Genome.count(p)
		for key, v in pairs(Genome.effects(p.t, stage)) do
			s[key] += v * k
		end
		if d.mouth then
			plant, meat = plant or d.mouth[1] == 1, meat or d.mouth[2] == 1
			mouthBite = math.max(mouthBite, d.mouth[3])
		end
		plant = plant or p.t == "c_filter" or p.t == "c_proboscis"
		meat = meat or p.t == "c_jaw" or p.t == "c_proboscis"
		if d.leg then
			legs += k
			hip += Genome.pose(gen, p, 1).Y * k
		end
	end
	s.bite += mouthBite * 3
	if stage == "land" then
		-- More legs and longer legs walk faster, as in the web version.
		s.speed += legs > 0 and (4 + math.min(legs, 6) * 0.7 + math.min(2.5, hip / legs) * 1.6) * 1.2 or 2
	end
	if stage ~= "cell" then
		local vol = 0
		for _, v in ipairs(gen.spine) do
			vol += v.r
		end
		s.hp += vol * 24
		local L = Config.Life[lifeKey or "pack"]
		if L then
			s.hp *= L.hp
			s.bite *= L.bite
		end
	end
	s.diet = plant and meat and "omni" or meat and "carn" or "herb"
	s.def = math.min(s.def, 0.6)
	s.crit = math.min(s.crit, 0.4)
	s.drain = math.min(s.drain, 0.8)
	s.stealth = math.min(s.stealth, 0.6)
	s.reach = math.min(s.reach, 8)
	s.hp = math.floor(s.hp + 0.5)
	s.speed = math.clamp(s.speed, 5, 34)
	s.bite = math.floor(s.bite * 10 + 0.5) / 10
	return s
end

------------------------------------------------------------------ putting a part where it belongs
function Genome.put(gen, t, stage)
	local n = #gen.spine
	local made = {}
	if stage == "cell" then
		-- Around the rim, in the first free spot. Mouths go in front, tails behind.
		local spots = (t == "c_filter" or t == "c_jaw" or t == "c_proboscis") and { { 1, 0, 0 } }
			or (t == "c_flagella" or t == "c_jet") and { { -1, 0, 0 }, { -0.9, 0, 0.45, true }, { -0.7, 0.4, 0.6, true } }
			or (t == "c_heat" or t == "c_fronds" or t == "c_scum" or t == "c_glow") and { { -0.2, 1, 0 }, { -0.7, 0.8, 0 }, { 0, 0.4, 0.9, true } }
			or t == "c_eye" and { { 0.6, 0.55, 0.55, true }, { 0.6, 0.8, 0 }, { 0.3, 0.75, 0.6, true } }
			or { { 0.1, 0.25, 0.95, true }, { 0, 1, 0 }, { -0.6, 0.2, 0.8, true }, { 0.6, 0.1, 0.8, true }, { -0.6, 0.8, 0 } }
		for _, o in ipairs(spots) do
			local on, free = unit(o), true
			for _, p in ipairs(gen.parts) do
				if p.o[1] * on[1] + p.o[2] * on[2] + math.abs(p.o[3]) * on[3] > 0.9 then
					free = false
				end
			end
			if free then
				made[1] = P(t, 0, o, o[4])
				break
			end
		end
		made[1] = made[1] or P(t, 0, { math.random() - 0.5, math.random() * 0.8, 0.8 }, true)
		gen.parts[#gen.parts + 1] = made[1]
		return made
	end
	local d = PARTS[t]
	local q = d.mouth and { 0, { 1, -0.15, 0 }, 0 } or d.leg and { "leg", { 0, -0.55, 0.85 }, 1 } or d.arm and { 1, { 0.35, -0.3, 0.88 }, 1 } or PLACE[t]
	if not q then
		q = { "mid", { 0, 1, 0 }, 0 }
	end
	local v, on, m = q[1], unit(q[2]), q[3] == 1
	local function free(i)
		for _, p in ipairs(gen.parts) do
			if p.v == i and p.o[1] * on[1] + p.o[2] * on[2] + p.o[3] * on[3] > 0.8 then
				return false
			end
		end
		return true
	end
	local function add(i)
		local p = P(t, i, on, m)
		gen.parts[#gen.parts + 1] = p
		made[#made + 1] = p
	end
	local list = {}
	if v == "back" then
		for i = 1, n - 1 do
			if free(i) then
				add(i)
				return made
			end
		end
	elseif v == "mid" or v == "leg" then
		local c = math.floor(n / 2)
		list = v == "leg" and { 1, n - 1, c, c - 1, c + 1 } or { c, c - 1, c + 1, c - 2, c + 2 }
	else
		local i = v == "tail" and n - 1 or math.min(v, n - 1)
		list = { i, i == 0 and 1 or i - 1 }
	end
	for _, i in ipairs(list) do
		if i >= 0 and i < n and free(i) then
			add(i)
			return made
		end
	end
	add(math.clamp(list[1] or math.floor(n / 2), 0, n - 1))
	return made
end

------------------------------------------------------------------ wild creatures (same rules as the web version)
local function pick(rng, t)
	return t[rng:NextInteger(1, #t)]
end

local function hsl(h, s, l)
	s, l = math.clamp(s, 0, 100) / 100, math.clamp(l, 0, 100) / 100
	local v = l + s * math.min(l, 1 - l)
	return Color3.fromHSV((h / 360) % 1, v > 0 and 2 * (1 - l / v) or 0, v)
end
Genome.hsl = hsl

local function hslHex(h, s, l)
	return "#" .. hsl(h, s, l):ToHex()
end

local HERB, CARN, OMNI = { "beak", "snout", "baleen", "grinder" }, { "jaw", "mandibles", "crocjaw", "sawjaw", "bonejaw" }, { "maw", "tusks", "crusher" }
local function mouthFor(rng, kind, bio, stage)
	local pool = table.clone(kind == "herb" and HERB or kind == "carn" and CARN or OMNI)
	for _, t in ipairs(bio.parts) do
		local m = PARTS[t] and PARTS[t].mouth
		if m and Genome.usable(t, stage) and (kind == "herb" and m[1] == 1 and m[2] == 0 or kind == "carn" and m[2] == 1 and m[1] == 0 or kind == "omni" and m[1] == 1 and m[2] == 1) then
			pool[#pool + 1] = t
		end
	end
	return pick(rng, pool)
end

local function growable(bio, stage)
	local out = {}
	for _, t in ipairs(bio.parts) do
		if PLACE[t] and Genome.usable(t, stage) and not PARTS[t].vis then
			out[#out + 1] = t
		end
	end
	return out
end

local function putSome(rng, gen, pool, n, stage)
	pool = table.clone(pool)
	for _ = 1, n do
		if #pool == 0 then
			return
		end
		Genome.put(gen, table.remove(pool, rng:NextInteger(1, #pool)), stage)
	end
end

local EYES = { "eye", "eye", "beady", "slit", "goggle", "stalkeye", "compound", "triple", "crystaleye" }
local LEGS = { carn = { "clawleg", "talonleg", "leg", "padleg", "boneleg" }, herb = { "leg", "hoofleg", "stompleg", "padleg", "springleg" }, omni = { "leg", "clawleg", "hoofleg", "padleg", "stompleg", "talonleg" } }

function Genome.random(rng, stage, kind, bioKey)
	local bio = Catalog.Bio[bioKey]
	local function rand(a, b)
		return rng:NextNumber(a, b)
	end
	if stage == "cell" then
		local h = kind == "herb" and rand(90, 170) or kind == "carn" and rand(-10, 30) or rand(260, 310)
		local g = { spine = { { x = 0, y = 0, r = 1 } }, parts = {}, color = hslHex(h, 60, 55), color2 = hslHex(h + 20, 55, 30), skin = "smooth", seed = rand(0, 9) }
		local function cp(t, o, m)
			g.parts[#g.parts + 1] = P(t, 0, o, m)
		end
		if kind == "herb" then
			cp("c_filter", { 1, 0, 0 })
			cp("c_eye", { 0.6, 0.55, 0.55 }, true)
			if rand(0, 1) < 0.6 then cp("c_flagella", { -1, 0, 0 }) end
			if rand(0, 1) < 0.5 then cp("c_cilia", { 0, 0, 1 }, true) end
			if rand(0, 1) < 0.3 then cp("c_shell", { 0, 1, 0 }) end
		elseif kind == "carn" then
			cp(rand(0, 1) < 0.3 and "c_proboscis" or "c_jaw", { 1, 0, 0 })
			cp("c_eye", { 0.55, 0.6, 0.5 }, true)
			cp("c_flagella", { -1, 0, 0.35 }, true)
			if rand(0, 1) < 0.4 then cp("c_spike", { 0, 0.3, 1 }, true) end
			if rand(0, 1) < 0.3 then cp("c_electric", { 0, 1, 0 }) end
		else
			cp("c_filter", { 1, 0, 0 })
			cp("c_eye", { 0.6, 0.75, 0 })
			for _, a in ipairs({ 0.9, 1.7, 2.5 }) do
				cp("c_spike", { math.cos(a), 0, math.sin(a) }, true)
			end
			cp(rand(0, 1) < 0.5 and "c_toxin" or "c_spike", { -1, 0, 0 })
		end
		return g
	end
	local h, sa, li = rand(bio.hue[1], bio.hue[2]), rand(bio.sat[1], bio.sat[2]), rand(bio.lit[1], bio.lit[2])
	local S = {}
	local g = { spine = S, parts = {}, color = hslHex(h, sa, li) }
	if stage == "sea" then
		local eel = rand(0, 1) < 0.22
		local fat = not eel and rand(0, 1) < 0.35
		local n = eel and rng:NextInteger(7, 9) or rng:NextInteger(4, 6)
		local R = eel and rand(0.32, 0.45) or fat and rand(0.75, 1.05) or rand(0.45, 0.8)
		for i = 0, n - 1 do
			local f = i / (n - 1)
			S[i + 1] = { x = (n - 1) * 0.4 - i * 0.8, y = 1.5 + math.sin(f * math.pi) * 0.08, r = math.max(0.16, R * (eel and 1 - 0.55 * f or (0.62 + 0.42 * math.sin(math.pi * math.min(1, f * 1.15 + 0.12))) * (1 - 0.62 * f * f))) }
		end
		g.color2 = hslHex(h + rand(-70, 70) + (rand(0, 1) < 0.3 and 160 or 0), sa + 10, li > 48 and rand(18, 34) or rand(58, 78))
		g.skin = pick(rng, { "scales", "scales", "smooth", "leather", "plated" })
		g.parts[1] = P(mouthFor(rng, kind, bio, stage), 0, { 1, -0.12, 0 })
		Genome.put(g, pick(rng, EYES), stage)
		Genome.put(g, eel and rand(0, 1) < 0.7 and "ribbontail" or "tailfin", stage)
		Genome.put(g, pick(rng, { "pecfin", "pecfin", "flipper", "wing" }), stage)
		if rand(0, 1) < 0.75 then
			Genome.put(g, pick(rng, { "dorsal", "dorsal", "sail" }), stage)
		end
		Genome.put(g, pick(rng, { "frill", "sac", "crest", "lantern", "petals", "dewlap" }), stage)
		putSome(rng, g, growable(bio, stage), rng:NextInteger(1, 3), stage)
		return g
	end
	local n, base = rng:NextInteger(3, 7), rand(1.1, 2.3)
	for i = 0, n - 1 do
		local f = i / (n - 1)
		local y = base + (i == 0 and rand(0.1, 0.6) or 0) - math.max(0, f - 0.6) * rand(0, 1.5)
		local r = math.max(0.22, i == 0 and rand(0.42, 0.6) or rand(0.42, 0.85) * (1 - f * 0.55))
		S[i + 1] = { x = (n - 1) * 0.45 - i * 0.9, y = math.max(y, r * 0.7), r = r }
	end
	g.color2 = hslHex(h + rand(-50, 50) + (rand(0, 1) < 0.3 and 150 or 0), rand(28, 58), rand(0, 1) < 0.5 and rand(16, 28) or rand(58, 74))
	g.skin = bioKey == "tundra" and rand(0, 1) < 0.6 and "fur" or pick(rng, Genome.SKINS)
	g.parts[1] = P(mouthFor(rng, kind, bio, stage), 0, { 1, -0.15, 0 })
	Genome.put(g, pick(rng, EYES), stage)
	local lp, lt = rng:NextInteger(1, math.min(3, n - 1)), pick(rng, LEGS[kind])
	for k = 0, lp - 1 do
		local v = lp == 1 and math.floor(n / 2) or math.floor(1 + k * (n - 2) / (lp - 1) + 0.5)
		g.parts[#g.parts + 1] = P(lt, v, { 0, -0.55, 0.85 }, true)
	end
	if rand(0, 1) < 0.35 and n > 2 then
		Genome.put(g, pick(rng, kind == "carn" and { "rakearm", "mantisarm", "crabarm", "tentacle", "bonearm" } or { "grasparm", "digarm", "tentacle" }), stage)
	end
	putSome(rng, g, { "horn", "antlers", "spike", "armor", "quills", "tailclub", "stinger", "shockorgan" }, rng:NextInteger(kind == "herb" and 0 or 1, 2), stage)
	putSome(rng, g, { "frill", "sac", "dewlap", "sail", "crest", "plume", "lantern", "petals" }, rng:NextInteger(1, 2), stage)
	putSome(rng, g, { "antenna", "fin", "camo", "regen", "glowspots", "whiskers", "carapace", "mane", "gills", "barnacles", "scales", "warts", "eyespots", "fungus", "crystals", "ears" }, rng:NextInteger(0, 2), stage)
	if rand(0, 1) < 0.45 then
		putSome(rng, g, { "skullmask", "vertspines", "ribcage", "stegoplates", "bonecrown", "ramhorn", "bonespur", "thagomizer" }, rng:NextInteger(1, 2), stage)
	end
	putSome(rng, g, growable(bio, stage), rng:NextInteger(1, 2), stage)
	return g
end

-- Wild creatures gain parts, longer bodies and new colors as the world evolves.
function Genome.mutate(rng, gen, stage, bioKey)
	local bio = Catalog.Bio[bioKey]
	local r = rng:NextNumber()
	if stage == "cell" then
		if Genome.complexity(gen) < 10 then
			Genome.put(gen, pick(rng, { "c_spike", "c_flagella", "c_shell", "c_cilia", "c_electric", "c_tendril" }), stage)
		end
	elseif Genome.complexity(gen) < 28 and r < 0.75 then
		local has, pool = {}, {}
		for _, p in ipairs(gen.parts) do
			has[p.t] = true
		end
		for _, t in ipairs(growable(bio, stage)) do
			if not has[t] then
				pool[#pool + 1] = t
			end
		end
		if #pool > 0 then
			Genome.put(gen, pick(rng, pool), stage)
		end
	elseif #gen.spine < (stage == "sea" and 11 or 9) then
		local S = gen.spine
		local i = math.floor(#S / 2) + 1
		local a, b = S[i - 1], S[i]
		for j, v in ipairs(S) do
			v.x += j < i and 0.45 or -0.45
		end
		table.insert(S, i, { x = (a.x + b.x) / 2, y = (a.y + b.y) / 2, r = math.max(a.r, b.r) * 1.04 })
		for _, p in ipairs(gen.parts) do
			if p.v >= i - 1 then
				p.v += 1
			end
		end
	end
	if stage ~= "cell" then
		for _, v in ipairs(gen.spine) do
			if v.r < 1.15 then
				v.r *= 1.035
				v.y *= 1.012
			end
		end
	end
	local hue, sat, val = Color3.fromHex(gen.color):ToHSV()
	gen.color = "#" .. Color3.fromHSV((hue + rng:NextNumber(-0.025, 0.025)) % 1, math.clamp(sat + rng:NextNumber(-0.01, 0.04), 0.05, 0.85), math.clamp(val + rng:NextNumber(-0.03, 0.03), 0.2, 0.85)):ToHex()
	return gen
end

-- Hive workers are simpler copies of their queen.
function Genome.worker(gen)
	local g, seen = Genome.clone(gen), {}
	local keep = {}
	for _, p in ipairs(g.parts) do
		local d = PARTS[p.t]
		local k = d.mouth and "m" or d.vis and "e" or d.leg and "l" or d.arm and "a" or d.fn and p.t
		if k then
			seen[k] = (seen[k] or 0) + 1
			if seen[k] <= (k == "l" and 2 or 1) then
				keep[#keep + 1] = p
			end
		end
	end
	g.parts = keep
	return g
end

local SYL = { "ka", "zor", "mi", "lu", "thra", "vex", "po", "nee", "gral", "shi", "oo", "rak", "tem", "bli", "quo", "ssa", "dun", "yip" }
function Genome.speciesName(rng)
	local s = pick(rng, SYL) .. pick(rng, SYL) .. (rng:NextNumber() < 0.5 and pick(rng, SYL) or "")
	return s:sub(1, 1):upper() .. s:sub(2) .. pick(rng, { "id", "or", "ax", "ling", "ite", "um" })
end

return Genome
