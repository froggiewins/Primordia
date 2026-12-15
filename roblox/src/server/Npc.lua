-- Primordia (Roblox) computer creatures: wild animals and your pack or hive followers.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Primordia")
local Config = require(Shared:WaitForChild("Config"))
local Rig = require(Shared:WaitForChild("Rig"))
local Genome = require(Shared:WaitForChild("Genome"))
local Land = require(Shared:WaitForChild("Land"))
local World = require(script.Parent:WaitForChild("World"))

local Npc = {}
Npc.all = {}
Npc.level = { cell = 0, sea = 0, land = 0 }
Npc.onKill = nil -- function(killerPlayer, npc)
Npc.onPlayerHit = nil -- function(player, damage, npc)
Npc.getPlayers = nil -- function(areaId) -> list of {player, root, humanoid, session}

local rng = Random.new()
local folder

-- Wild creatures live around players: this many near each one, and no more hunters than this.
local COUNTS = { cell = 12, sea = 13, land = 14 }
local HUNTERS = 3
local SPAWN_IN, SPAWN_OUT, FORGET = 80, 210, 320 -- studs from a player

-- Every biome has its own species, designed at random by the web version's rules. They keep evolving
-- while the server runs: each world level changes their bodies, parts and colors.
local KINDS = { "herb", "carn", "omni" }
local species = {} -- [area] = list of { name, gen, kind, biome, scale }

local function makeSpecies()
	for areaId in pairs(COUNTS) do
		species[areaId] = {}
		for _, b in ipairs(Config.Areas[areaId].biomes) do
			for i, kind in ipairs(KINDS) do
				if i < 3 or areaId ~= "cell" then
					table.insert(species[areaId], {
						name = Genome.speciesName(rng),
						gen = Genome.random(rng, areaId, kind, b.bio),
						kind = kind,
						biome = b,
						scale = areaId == "cell" and rng:NextNumber(0.7, 1.05) or rng:NextNumber(0.75, 1.1),
						temper = kind == "carn",
					})
				end
			end
		end
	end
end

-- Turn a species into the numbers one animal fights with.
local function templateOf(sp, areaId)
	local st = Genome.stats(sp.gen, areaId, "pack")
	local size = sp.scale
	return {
		name = sp.name,
		gen = sp.gen,
		hp = st.hp * (areaId == "cell" and 0.7 or 0.55) * size,
		bite = math.min(st.bite, areaId == "cell" and 9 or 30) * (areaId == "cell" and 0.4 or 0.42),
		speed = math.clamp(st.speed * 0.8, 5, areaId == "cell" and 10 or 15),
		def = st.def * 0.5,
		aggressive = sp.temper,
		kind = sp.kind,
		reward = (areaId == "cell" and 5 or 10) + Genome.complexity(sp.gen) * (areaId == "cell" and 0.6 or 0.9) + (sp.temper and 4 or 0),
		scale = size,
	}
end

local function ensureFolder()
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Creatures"
		folder.Parent = workspace
	end
	return folder
end

local function healthBar(npc)
	local bb = Instance.new("BillboardGui")
	bb.Name = "Bar"
	bb.Size = UDim2.fromOffset(110, 26)
	bb.StudsOffset = Vector3.new(0, npc.R.Y + 2, 0)
	bb.MaxDistance = 70
	bb.Adornee = npc.root
	local name = Instance.new("TextLabel")
	name.BackgroundTransparency = 1
	name.Size = UDim2.new(1, 0, 0, 14)
	name.Font = Enum.Font.GothamBold
	name.TextSize = 12
	name.TextColor3 = npc.owner and Color3.fromRGB(150, 230, 255) or (npc.aggressive and Color3.fromRGB(255, 150, 140) or Color3.new(1, 1, 1))
	name.TextStrokeTransparency = 0.5
	name.Text = npc.label
	name.Parent = bb
	local back = Instance.new("Frame")
	back.Position = UDim2.fromOffset(15, 17)
	back.Size = UDim2.new(1, -30, 0, 6)
	back.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
	back.BorderSizePixel = 0
	back.Parent = bb
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = npc.owner and Color3.fromRGB(90, 200, 255) or Color3.fromRGB(110, 220, 90)
	fill.BorderSizePixel = 0
	fill.Parent = back
	bb.Parent = npc.root
	npc.fill = fill
end

local function updateBar(npc)
	if npc.fill then
		npc.fill.Size = UDim2.fromScale(math.clamp(npc.hp / npc.maxHp, 0, 1), 1)
	end
end

local function heightFor(npc, x, z, y)
	local area = Config.Areas[npc.area]
	local g = World.groundAt(x, z)
	if not g then
		return nil
	end
	local lift = npc.info.hip + npc.info.rootHalf
	if npc.area == "sea" then
		local lo = g + lift + 0.5
		local hi = area.surfaceY - npc.R.Y - 2
		if hi < lo then
			return nil
		end
		return math.clamp(y or lo + 4, lo, hi), g
	end
	return g + lift, g
end

-- Create a creature. opts: area, tpl (template), level, pos, owner, ownerSession, stats override, label
function Npc.spawn(opts)
	local tpl = opts.tpl
	local level = opts.level or 0
	local scale = (tpl.scale or 1) * (opts.owner and 1 or math.min(1.5, 1 + 0.02 * level))
	local model, info = Rig.build(opts.area, tpl.gen, { scale = scale, npc = true, name = tpl.name })
	local mult = opts.owner and 1 or (1 + 0.15 * level)
	local npc = {
		model = model,
		root = model.PrimaryPart,
		ap = model.PrimaryPart:FindFirstChildOfClass("AlignPosition"),
		ao = model.PrimaryPart:FindFirstChildOfClass("AlignOrientation"),
		info = info,
		R = info.R,
		balls = info.balls,
		pace = 0,
		born = os.clock(),
		area = opts.area,
		tpl = tpl,
		label = opts.label or (level > 0 and (tpl.name .. "  Lv " .. level) or tpl.name),
		maxHp = math.floor(tpl.hp * mult),
		bite = tpl.bite * (opts.owner and 1 or (1 + 0.12 * level)),
		speed = tpl.speed,
		def = tpl.def or 0,
		poisonDps = tpl.poison or 0,
		aggressive = tpl.aggressive,
		reward = math.floor((tpl.reward or 10) * (1 + 0.1 * level)),
		owner = opts.owner,
		ownerSession = opts.ownerSession,
		slot = opts.slot or 0,
		lastAttack = 0,
		lastHurt = -100,
		nextWander = 0,
		poisonUntil = 0,
		poisonAmt = 0,
	}
	npc.hp = npc.maxHp
	local pos = opts.pos
	local y = heightFor(npc, pos.X, pos.Z, pos.Y)
	if not y then
		model:Destroy()
		return nil
	end
	pos = Vector3.new(pos.X, y, pos.Z)
	npc.home = pos
	npc.goal = pos
	model:PivotTo(CFrame.new(pos) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0))
	npc.ap.Position = pos
	npc.ao.CFrame = model:GetPivot().Rotation
	npc.ap.MaxVelocity = npc.speed
	model:SetAttribute("Npc", true)
	if npc.owner then
		model:SetAttribute("Owner", npc.owner.UserId)
	end
	healthBar(npc)
	model.Parent = ensureFolder()
	pcall(function()
		npc.root:SetNetworkOwner(nil)
	end)
	table.insert(Npc.all, npc)
	return npc
end

local function flat(a, b)
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

-- One wild creature of a species that lives there, out of sight of the player at first.
local function spawnWild(areaId, at, players, hunters)
	local area = Config.Areas[areaId]
	for _ = 1, 10 do
		local a, d = rng:NextNumber(0, math.pi * 2), rng:NextNumber(SPAWN_IN, SPAWN_OUT)
		local p = Vector3.new(at.X + math.cos(a) * d, 0, at.Z + math.sin(a) * d)
		local g = World.groundAt(p.X, p.Z)
		local free = g and flat(p, area.center) < area.radius - 80 and (areaId ~= "land" or g > 1.5) and (areaId ~= "cell" or g < 16) and (areaId ~= "sea" or g < -14)
		for _, t in ipairs(players) do
			free = free and flat(p, t.root.Position) > SPAWN_IN - 5
		end
		if free then
			local b = Land.biomeAt(areaId, p.X, p.Z)
			local pool = {}
			for _, sp in ipairs(species[areaId]) do
				if sp.biome == b and not (sp.temper and hunters >= HUNTERS) then
					-- Plant eaters are the most common.
					for _ = 1, sp.temper and 1 or 2 do
						pool[#pool + 1] = sp
					end
				end
			end
			if #pool == 0 then
				return nil
			end
			local sp = pool[rng:NextInteger(1, #pool)]
			local y = areaId == "sea" and rng:NextNumber(g + 4, math.max(g + 5, area.surfaceY - 8)) or g
			return Npc.spawn({ area = areaId, tpl = templateOf(sp, areaId), level = Npc.level[areaId], pos = Vector3.new(p.X, y, p.Z) })
		end
	end
	return nil
end

function Npc.populate()
	makeSpecies()
end

-- Keep life around every player, and let go of what everyone has left behind.
function Npc.refill()
	for areaId, count in pairs(COUNTS) do
		local players = Npc.getPlayers and Npc.getPlayers(areaId) or {}
		for i = #Npc.all, 1, -1 do
			local npc = Npc.all[i]
			if npc and npc.area == areaId and not npc.owner then
				local near = false
				for _, t in ipairs(players) do
					near = near or flat(npc.root.Position, t.root.Position) < FORGET
				end
				if not near then
					Npc.remove(npc)
				end
			end
		end
		for _, t in ipairs(players) do
			local have, hunters = 0, 0
			for _, npc in ipairs(Npc.all) do
				if npc.area == areaId and not npc.owner and flat(npc.root.Position, t.root.Position) < SPAWN_OUT + 30 then
					have += 1
					hunters += npc.aggressive and 1 or 0
				end
			end
			for _ = have + 1, math.min(count, have + 3) do
				local npc = spawnWild(areaId, t.root.Position, players, hunters)
				hunters += npc and npc.aggressive and 1 or 0
			end
		end
	end
end

function Npc.remove(npc)
	if npc.removed then
		return
	end
	npc.removed = true
	npc.dead = true
	local i = table.find(Npc.all, npc)
	if i then
		table.remove(Npc.all, i)
	end
	if npc.model then
		npc.model:Destroy()
	end
end

-- The wild species evolve with you: new parts, longer bodies, drifting colors.
function Npc.evolve(areaId, steps)
	for _, sp in ipairs(species[areaId] or {}) do
		for _ = 1, math.min(steps, 6) do
			Genome.mutate(rng, sp.gen, areaId, sp.biome.bio)
		end
	end
	for _, npc in ipairs(Npc.all) do
		if npc.area == areaId and not npc.owner and npc.tpl.gen then
			npc.model:SetAttribute("Genome", Genome.encode(npc.tpl.gen))
		end
	end
end

-- Replace every wild creature in an area, so a new age shows up at once.
function Npc.refreshArea(areaId)
	for i = #Npc.all, 1, -1 do
		local npc = Npc.all[i]
		if npc and npc.area == areaId and not npc.owner then
			Npc.remove(npc)
		end
	end
	Npc.refill()
end

local function die(npc, killer)
	if npc.dead then
		return
	end
	npc.dead = true
	local pos = npc.root.Position
	if not npc.owner then
		local chunks = rng:NextInteger(2, 3)
		for c = 1, chunks do
			local off = Vector3.new(rng:NextNumber(-2, 2), 0, rng:NextNumber(-2, 2))
			local p = pos + off
			if npc.area ~= "sea" then
				local g = World.groundAt(p.X, p.Z)
				if g then
					p = Vector3.new(p.X, g + 1, p.Z)
				end
			end
			World.spawnFood(npc.area, "meat", p, math.max(2, math.floor(npc.reward / chunks)))
		end
		if Npc.onKill then
			Npc.onKill(killer, npc)
		end
	end
	Npc.remove(npc)
end

-- attacker: the player who bit it. by: the thing to run from or fight (a part), if it wasn't a player.
function Npc.damage(npc, amount, attacker, poisonDps, by)
	if npc.dead then
		return false
	end
	npc.by = by
	local dmg = amount * (1 - (npc.def or 0))
	npc.hp -= dmg
	npc.lastHurt = os.clock()
	npc.attacker = attacker
	if poisonDps and poisonDps > 0 then
		npc.poisonAmt = poisonDps
		npc.poisonUntil = os.clock() + 4
	end
	updateBar(npc)
	if npc.hp <= 0 then
		die(npc, attacker)
		return true, dmg
	end
	return false, dmg
end

-- The closest wild creature in front of a player, for biting. Measured from skin to skin.
function Npc.findTarget(areaId, cf, balls, reach)
	local best, bestScore
	for _, npc in ipairs(Npc.all) do
		if npc.area == areaId and not npc.owner and not npc.dead then
			local d = npc.root.Position - cf.Position
			if d.Magnitude < reach + 40 then
				local dist = Genome.gap(balls, cf, npc.balls, npc.root.CFrame)
				if dist <= reach then
					local facing = d.Magnitude > 0.01 and cf.LookVector:Dot(d.Unit) or 1
					local score = dist - facing * 3
					if (facing > -0.2 or dist < 0.5) and (not bestScore or score < bestScore) then
						best, bestScore = npc, score
					end
				end
			end
		end
	end
	return best
end

local function moveToward(npc, goal, want)
	local pos = npc.root.Position
	-- Speed builds up and dies down instead of switching on and off.
	local now = os.clock()
	local dt = math.min(now - (npc.paced or now), 0.5)
	npc.paced = now
	npc.pace += math.clamp(want - npc.pace, -want * dt * 3 - dt * 4, want * dt * 1.6 + dt)
	local speed = math.max(npc.pace, 0.5)
	local d = goal - pos
	if npc.area ~= "sea" then
		d = Vector3.new(d.X, 0, d.Z)
	end
	local dist = d.Magnitude
	local nextPos = pos
	if dist > 0.6 then
		nextPos = pos + d.Unit * math.min(dist, speed * 0.6)
	end
	local area = Config.Areas[npc.area]
	local fromC = Vector2.new(nextPos.X - area.center.X, nextPos.Z - area.center.Z)
	local limit = area.radius - 80
	if fromC.Magnitude > limit then
		local f = fromC.Unit * limit
		nextPos = Vector3.new(area.center.X + f.X, nextPos.Y, area.center.Z + f.Y)
	end
	-- Around trees and rocks, not through them.
	local wide = math.min(npc.R.X, 3)
	for _, s in ipairs(World.solidsAt(nextPos.X, nextPos.Z)) do
		local dx, dz = nextPos.X - s.x, nextPos.Z - s.z
		local r, q = s.r + wide, math.sqrt(dx * dx + dz * dz)
		if q < r and pos.Y < s.top + 2 then
			q = math.max(q, 0.1)
			nextPos = Vector3.new(s.x + dx / q * r + dz / q * 1.5, nextPos.Y, s.z + dz / q * r - dx / q * 1.5)
		end
	end
	local y, g = heightFor(npc, nextPos.X, nextPos.Z, nextPos.Y)
	if not y or (npc.area == "land" and g < 0.5 and not npc.owner) then
		npc.nextWander = 0
		npc.ap.Position = pos
		return false
	end
	nextPos = Vector3.new(nextPos.X, y, nextPos.Z)
	npc.ap.MaxVelocity = speed
	npc.ap.Position = nextPos
	local dir = Vector3.new(d.X, 0, d.Z)
	if dir.Magnitude > 0.3 then
		npc.ao.CFrame = CFrame.lookAt(Vector3.zero, dir.Unit)
	end
	return true
end

-- Everyone sees the creature's jaws snap.
function Npc.chomp(model)
	model:SetAttribute("Bite", (model:GetAttribute("Bite") or 0) + 1)
end

local function hitPlayer(npc, target)
	Npc.chomp(npc.model)
	if Npc.onPlayerHit then
		Npc.onPlayerHit(target.player, npc.bite, npc)
	end
end

local function nearHome(areaId, p)
	return flat(p, Config.Areas[areaId].center) < 34
end

local function wander(npc, pos, now)
	if now > npc.nextWander or (npc.goal - pos).Magnitude < 2 then
		-- Walk, then stop and graze for a while.
		npc.nextWander = now + rng:NextNumber(4, 10)
		if rng:NextNumber() < 0.35 then
			npc.goal = pos
		else
			local ang, r = rng:NextNumber(0, math.pi * 2), rng:NextNumber(10, 40)
			local gy = npc.area == "sea" and npc.home.Y + rng:NextNumber(-8, 8) or npc.home.Y
			npc.goal = Vector3.new(npc.home.X + math.cos(ang) * r, gy, npc.home.Z + math.sin(ang) * r)
		end
	end
	moveToward(npc, npc.goal, (npc.goal - pos).Magnitude < 2 and 0 or npc.speed * 0.5)
end

local function runFrom(npc, pos, from)
	local away = Vector3.new(pos.X - from.X, 0, pos.Z - from.Z)
	away = away.Magnitude > 0.1 and away.Unit or Vector3.xAxis
	moveToward(npc, pos + away * 20, npc.speed * 1.2)
	npc.home = pos
end

-- What a wild creature does. Only one hunts a player at a time: the rest mind their own business,
-- and after a chase the player is left alone for a while.
function Npc.think(npc, players, pos, now, dt)
	npc.chasing = nil
	local hurt = now - npc.lastHurt < 8
	local foe -- the player who bit it, if it can still see them
	local target, tdist
	for _, t in ipairs(players) do
		local d = (t.root.Position - pos).Magnitude
		if hurt and npc.attacker == t.player and d < 70 then
			foe = t
		end
		if npc.aggressive and d < 38 * (1 - (t.stealth or 0)) and (not tdist or d < tdist) and not nearHome(npc.area, t.root.Position) then
			local s = t.session
			local other = s.hunter
			if other and (other.dead or other.removed or other.hunting ~= s) then
				other, s.hunter = nil, nil
			end
			if (other == nil and now > (s.huntAfter or 0) and now > (npc.restUntil or 0) and now - npc.born > 5) or other == npc then
				target, tdist = t, d
			end
		end
	end
	local function giveUp(rest)
		local s = npc.hunting
		npc.hunting, npc.huntFrom = nil, nil
		npc.restUntil = now + 25
		if s and s.hunter == npc then
			s.hunter = nil
			s.huntAfter = now + rest
		end
	end
	local function fight(t)
		npc.chasing = t.player
		local gap = Genome.gap(npc.balls, npc.root.CFrame, t.balls, t.root.CFrame)
		if gap <= 2 then
			if now - npc.lastAttack > 1.4 then
				npc.lastAttack = now
				npc.huntFrom = now
				hitPlayer(npc, t)
			end
			moveToward(npc, t.root.Position, npc.speed * 0.25)
		else
			moveToward(npc, t.root.Position, npc.speed)
		end
	end

	if foe and npc.tpl.kind ~= "herb" then
		fight(foe) -- you started it
		return
	elseif foe or (hurt and npc.by and npc.by.Parent) then
		runFrom(npc, pos, foe and foe.root.Position or npc.by.Position)
		return
	end
	if target then
		local s = target.session
		if npc.hunting ~= s then
			npc.hunting, s.hunter, npc.huntFrom = s, npc, now
		end
		if now - npc.huntFrom > 11 then
			giveUp(rng:NextNumber(14, 22)) -- too fast for it
		else
			fight(target)
			return
		end
	elseif npc.hunting then
		giveUp(rng:NextNumber(10, 16))
	end
	-- Hungry hunters go after plant eaters.
	if npc.aggressive and now > (npc.hungry or 0) then
		local prey = npc.prey
		if not prey or prey.dead or (prey.root.Position - pos).Magnitude > 80 then
			prey = nil
			local bd = 60
			for _, o in ipairs(Npc.all) do
				if o.area == npc.area and not o.owner and not o.dead and o.tpl.kind == "herb" then
					local d = (o.root.Position - pos).Magnitude
					if d < bd then
						prey, bd = o, d
					end
				end
			end
			npc.prey = prey
			npc.preySince = now
		end
		if prey and now - npc.preySince < 20 then
			if Genome.gap(npc.balls, npc.root.CFrame, prey.balls, prey.root.CFrame) <= 2 then
				if now - npc.lastAttack > 1.2 then
					npc.lastAttack = now
					Npc.chomp(npc.model)
					if Npc.damage(prey, npc.bite, nil, 0, npc.root) then
						npc.hungry = now + rng:NextNumber(40, 80)
						npc.hp = npc.maxHp
						updateBar(npc)
					end
				end
				moveToward(npc, prey.root.Position, npc.speed * 0.3)
			else
				moveToward(npc, prey.root.Position, npc.speed * 1.05)
			end
			npc.home = pos
			return
		end
		npc.prey = nil
		npc.hungry = now + rng:NextNumber(10, 25)
	end
	wander(npc, pos, now)
end

-- One AI step for every creature. dt is the time since the last step.
function Npc.step(dt)
	local now = os.clock()
	local playersByArea = {}
	for _, areaId in ipairs({ "cell", "sea", "land" }) do
		playersByArea[areaId] = Npc.getPlayers and Npc.getPlayers(areaId) or {}
	end
	for i = #Npc.all, 1, -1 do
		local npc = Npc.all[i]
		if npc and not npc.dead then
			if not npc.root.Parent then
				Npc.remove(npc)
				continue
			end
			if npc.poisonUntil > now then
				Npc.damage(npc, npc.poisonAmt * dt, npc.attacker)
				if npc.dead then
					continue
				end
			end
			local players = playersByArea[npc.area]
			local pos = npc.root.Position
			local reach = 2

			if npc.owner then
				-- A follower: stay near the leader and fight what the leader fights.
				local s = npc.ownerSession
				local leader = s and s.root
				if not leader or not leader.Parent or s.area ~= npc.area then
					continue
				end
				local lp = leader.Position
				if (lp - pos).Magnitude > 90 then
					local y = heightFor(npc, lp.X + 4, lp.Z + 4, lp.Y)
					if y then
						npc.model:PivotTo(CFrame.new(lp.X + 4, y, lp.Z + 4))
						npc.ap.Position = Vector3.new(lp.X + 4, y, lp.Z + 4)
					end
					continue
				end
				local target = s.lastTarget
				if target and (target.dead or (target.root.Position - lp).Magnitude > 50) then
					s.lastTarget = nil
					target = nil
				end
				if not target then
					-- Defend the leader from anything hunting them.
					for _, other in ipairs(Npc.all) do
						if not other.owner and not other.dead and other.area == npc.area and other.aggressive and other.chasing == s.player
							and (other.root.Position - lp).Magnitude < 30 then
							target = other
							break
						end
					end
				end
				if target then
					local tp = target.root.Position
					local dist = Genome.gap(npc.balls, npc.root.CFrame, target.balls, target.root.CFrame)
					-- Each follower comes in from its own side, so they don't stack up.
					local side = npc.slot / math.max(1, s.followerSlots or 1) * math.pi * 2
					tp += Vector3.new(math.cos(side), 0, math.sin(side)) * (math.max(target.R.X, target.R.Z) + 1)
					if dist <= reach then
						if now - npc.lastAttack > 1.1 then
							npc.lastAttack = now
							Npc.chomp(npc.model)
							local killed = Npc.damage(target, npc.bite, s.player, npc.poisonDps)
							if killed and s.player and Npc.onKill then
								-- reward handled in die()
							end
						end
						moveToward(npc, tp, npc.speed * 0.3)
					else
						moveToward(npc, tp, npc.speed * 1.15)
					end
				else
					local n = math.max(1, s.followerSlots or 1)
					local a = (npc.slot / n) * math.pi * 2 + math.pi
					local back = leader.CFrame.LookVector * -1
					local spot = lp + back * 6 + Vector3.new(math.cos(a), 0, math.sin(a)) * (4 + math.max(npc.R.X, npc.R.Z))
					if npc.area == "sea" then
						spot = Vector3.new(spot.X, lp.Y + math.sin(a) * 2, spot.Z)
					end
					local far = (spot - pos).Magnitude
					if far > 2 then
						moveToward(npc, spot, math.min(npc.speed * 1.4, far * 2 + 4))
					else
						npc.ap.Position = pos
					end
				end
			else
				if #players == 0 then
					continue
				end
				Npc.think(npc, players, pos, now, dt)
			end
		end
	end
end

-- Followers for a pack or hive player. Builds them from the player's own design.
function Npc.spawnFollower(session, slot)
	local data = session.data
	local life = Config.Life[data.life]
	if not life or life.followers == 0 or not session.root then
		return nil
	end
	local stage = data.path
	local stats = Genome.stats(data.gen, stage, data.life)
	local tpl = {
		name = data.life == "hive" and "Worker" or "Packmate",
		gen = data.life == "hive" and Genome.worker(data.gen) or data.gen,
		hp = math.max(10, stats.hp * life.fstat),
		bite = math.max(2, stats.bite * life.fstat * (data.life == "hive" and 1.3 or 1)),
		speed = stats.speed + 2,
		def = stats.def * 0.5,
		poison = stats.poison * life.fstat,
		aggressive = true,
		scale = life.fscale,
	}
	local p = session.root.Position + Vector3.new(rng:NextNumber(-5, 5), 0, rng:NextNumber(-5, 5))
	local npc = Npc.spawn({ area = stage, tpl = tpl, pos = p, owner = session.player, ownerSession = session, slot = slot,
		label = session.player.DisplayName .. "'s " .. tpl.name })
	return npc
end

function Npc.clearFollowers(session)
	for i = #Npc.all, 1, -1 do
		local npc = Npc.all[i]
		if npc.ownerSession == session then
			Npc.remove(npc)
		end
	end
end

function Npc.followersOf(session)
	local out = {}
	for _, npc in ipairs(Npc.all) do
		if npc.ownerSession == session and not npc.dead then
			out[#out + 1] = npc
		end
	end
	return out
end

-- Enemies sometimes go for followers too.
function Npc.hitFollowerNear(npc, pos)
	for _, f in ipairs(Npc.all) do
		if f.owner and not f.dead and f.area == npc.area and (f.root.Position - pos).Magnitude < 8 then
			Npc.damage(f, npc.bite * 0.7, nil)
			return true
		end
	end
	return false
end

return Npc
