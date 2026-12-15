-- Primordia (Roblox) computer creatures: wild animals and your pack or hive followers.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Primordia")
local Config = require(Shared:WaitForChild("Config"))
local Rig = require(Shared:WaitForChild("Rig"))
local Parts = require(Shared:WaitForChild("Parts"))
local World = require(script.Parent:WaitForChild("World"))

local Npc = {}
Npc.all = {}
Npc.level = { cell = 0, sea = 0, land = 0 }
Npc.onKill = nil -- function(killerPlayer, npc)
Npc.onPlayerHit = nil -- function(player, damage, npc)
Npc.getPlayers = nil -- function(areaId) -> list of {player, root, humanoid, session}

local rng = Random.new()
local folder

local COUNTS = { cell = 16, sea = 18, land = 20 }

local TEMPLATES = {
	cell = {
		{ name = "Drifter", parts = { "filter_mouth", "cilia", "eyes" }, color = Color3.fromRGB(120, 200, 140), hp = 16, bite = 2, speed = 7, aggressive = false, reward = 6, scale = 0.8 },
		{ name = "Snapper", parts = { "jaw_mouth", "flagellum", "spike", "eyes" }, color = Color3.fromRGB(220, 90, 80), hp = 22, bite = 4, speed = 9, aggressive = true, reward = 10, scale = 0.9 },
		{ name = "Spineball", parts = { "filter_mouth", "spike", "spike", "spike", "shell_plate" }, color = Color3.fromRGB(210, 170, 80), hp = 32, bite = 3, speed = 5, aggressive = false, reward = 12, scale = 1.05 },
		{ name = "Glowmite", parts = { "proboscis", "glow_spots", "flagellum", "eyes" }, color = Color3.fromRGB(90, 110, 220), hp = 24, bite = 4, speed = 10, aggressive = true, reward = 12, scale = 0.85, biome = "glow" },
		{ name = "Murk Leech", parts = { "proboscis", "toxin_sac", "cilia" }, color = Color3.fromRGB(110, 140, 50), hp = 26, bite = 5, speed = 8, aggressive = true, reward = 12, scale = 0.9, biome = "murk" },
	},
	sea = {
		{ name = "Minnow", parts = { "gill_filter", "tail_fin", "side_fins", "eyes" }, color = Color3.fromRGB(150, 190, 230), hp = 25, bite = 3, speed = 12, aggressive = false, reward = 8, scale = 0.6 },
		{ name = "Reef Grazer", parts = { "gill_filter", "tail_fin", "dorsal_fin", "eyes" }, color = Color3.fromRGB(255, 170, 70), hp = 50, bite = 5, speed = 9, aggressive = false, reward = 14, scale = 0.9, biome = "reef" },
		{ name = "Barracuda", parts = { "fish_jaws", "tail_fin", "side_fins", "eyes" }, color = Color3.fromRGB(120, 140, 150), hp = 55, bite = 9, speed = 14, aggressive = true, reward = 18, scale = 1.0 },
		{ name = "Shellback", parts = { "snout_beak", "scales", "scales", "side_fins", "eyes" }, color = Color3.fromRGB(110, 150, 90), hp = 90, bite = 6, speed = 6, aggressive = false, reward = 20, scale = 1.2 },
		{ name = "Abyss Angler", parts = { "fish_jaws", "angler_lure", "tail_fin", "eyes" }, color = Color3.fromRGB(50, 50, 80), hp = 80, bite = 13, speed = 10, aggressive = true, reward = 26, scale = 1.2, biome = "abyss" },
		{ name = "Ice Eel", parts = { "fish_jaws", "frost_fins", "tail_fin" }, color = Color3.fromRGB(170, 210, 240), hp = 70, bite = 11, speed = 12, aggressive = true, reward = 22, scale = 1.0, biome = "frozen" },
	},
	land = {
		{ name = "Hopper", parts = { "grazer_muzzle", "legs", "ears", "eyes" }, color = Color3.fromRGB(200, 170, 120), hp = 35, bite = 3, speed = 13, aggressive = false, reward = 10, scale = 0.6 },
		{ name = "Grazer", parts = { "grazer_muzzle", "legs", "legs", "tail", "eyes" }, color = Color3.fromRGB(150, 120, 90), hp = 90, bite = 6, speed = 9, aggressive = false, reward = 20, scale = 1.15 },
		{ name = "Raptor", parts = { "land_jaws", "legs", "tail", "claw_arms", "eyes" }, color = Color3.fromRGB(120, 150, 80), hp = 70, bite = 11, speed = 14, aggressive = true, reward = 24, scale = 0.95 },
		{ name = "Tortoise", parts = { "land_beak", "legs", "legs", "back_plates", "back_plates" }, color = Color3.fromRGB(110, 130, 90), hp = 130, bite = 7, speed = 5, aggressive = false, reward = 26, scale = 1.2 },
		{ name = "Jungle Stalker", parts = { "land_jaws", "legs", "legs", "vine_tail", "eyes" }, color = Color3.fromRGB(60, 90, 50), hp = 90, bite = 14, speed = 15, aggressive = true, reward = 30, scale = 1.0, biome = "jungle" },
		{ name = "Magma Beast", parts = { "land_jaws", "legs", "legs", "magma_plates", "horns" }, color = Color3.fromRGB(70, 45, 40), hp = 150, bite = 16, speed = 8, aggressive = true, reward = 40, scale = 1.3, biome = "volcano" },
	},
}

local BONUS = {
	cell = { "spike", "shell_plate", "cilia", "flagellum" },
	sea = { "spines", "scales", "side_fins", "dorsal_fin" },
	land = { "horns", "back_plates", "land_spikes", "tail" },
}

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
	local g = World.groundAt(x, z, (npc.area == "sea") and 10 or 160)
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
	local parts = table.clone(tpl.parts)
	if not opts.owner then
		local pool = BONUS[opts.area]
		for i = 1, math.floor(level / 3) do
			table.insert(parts, pool[((i - 1) % #pool) + 1])
		end
	end
	local scale = (tpl.scale or 1) * (opts.owner and 1 or (1 + 0.03 * level))
	local model, info = Rig.build(opts.area, parts, { color = tpl.color, scale = scale, npc = true, name = tpl.name })
	local mult = opts.owner and 1 or (1 + 0.15 * level)
	local npc = {
		model = model,
		root = model.PrimaryPart,
		ap = model.PrimaryPart:FindFirstChildOfClass("AlignPosition"),
		ao = model.PrimaryPart:FindFirstChildOfClass("AlignOrientation"),
		info = info,
		R = info.R,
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

local function pickTemplate(areaId)
	local list = TEMPLATES[areaId]
	return list[rng:NextInteger(1, #list)]
end

local function spawnWild(areaId)
	local area = Config.Areas[areaId]
	local tpl = pickTemplate(areaId)
	for _ = 1, 10 do
		local bi = rng:NextInteger(1, #area.biomes)
		if tpl.biome then
			for i, b in ipairs(area.biomes) do
				if b.id == tpl.biome then
					bi = i
				end
			end
		end
		local p = Config.randomInBiome(area, bi, 0.2, 0.85, rng)
		local g = World.groundAt(p.X, p.Z)
		if g and (areaId ~= "land" or g > 1.5) then
			local y = areaId == "sea" and rng:NextNumber(g + 4, area.surfaceY - 6) or g
			return Npc.spawn({ area = areaId, tpl = tpl, level = Npc.level[areaId], pos = Vector3.new(p.X, y, p.Z) })
		end
	end
	return nil
end

function Npc.populate()
	for areaId, n in pairs(COUNTS) do
		for _ = 1, n do
			spawnWild(areaId)
		end
		task.wait()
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

-- Replace every wild creature in an area, so a new age shows up at once.
function Npc.refreshArea(areaId)
	for i = #Npc.all, 1, -1 do
		local npc = Npc.all[i]
		if npc.area == areaId and not npc.owner then
			Npc.remove(npc)
		end
	end
	for _ = 1, COUNTS[areaId] do
		spawnWild(areaId)
	end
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
		local areaId = npc.area
		task.delay(rng:NextNumber(10, 20), function()
			spawnWild(areaId)
		end)
	end
	Npc.remove(npc)
end

function Npc.damage(npc, amount, attacker, poisonDps)
	if npc.dead then
		return false
	end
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

-- The closest wild creature in front of a player, for biting.
function Npc.findTarget(areaId, pos, look, reach)
	local best, bestScore
	for _, npc in ipairs(Npc.all) do
		if npc.area == areaId and not npc.owner and not npc.dead then
			local d = npc.root.Position - pos
			local dist = d.Magnitude - math.max(npc.R.X, npc.R.Z)
			if dist <= reach then
				local facing = d.Magnitude > 0.01 and look:Dot(d.Unit) or 1
				if facing > -0.2 then
					local score = dist - facing * 3
					if not bestScore or score < bestScore then
						best, bestScore = npc, score
					end
				end
			end
		end
	end
	return best
end

local function moveToward(npc, goal, speed)
	local pos = npc.root.Position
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
	local limit = area.radius - 20
	if fromC.Magnitude > limit then
		local f = fromC.Unit * limit
		nextPos = Vector3.new(area.center.X + f.X, nextPos.Y, area.center.Z + f.Y)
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
	local flat = Vector3.new(d.X, 0, d.Z)
	if flat.Magnitude > 0.3 then
		npc.ao.CFrame = CFrame.lookAt(Vector3.zero, flat.Unit)
	end
	return true
end

local function hitPlayer(npc, target)
	if Npc.onPlayerHit then
		Npc.onPlayerHit(target.player, npc.bite, npc)
	end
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
			local reach = math.max(npc.R.X, npc.R.Z) + 2.5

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
					local dist = (tp - pos).Magnitude - math.max(target.R.X, target.R.Z)
					-- Each follower comes in from its own side, so they don't stack up.
					local side = npc.slot / math.max(1, s.followerSlots or 1) * math.pi * 2
					tp += Vector3.new(math.cos(side), 0, math.sin(side)) * (math.max(target.R.X, target.R.Z) + 1)
					if dist <= reach then
						if now - npc.lastAttack > 1.1 then
							npc.lastAttack = now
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
				-- Look for something to chase or run from.
				local target, tdist
				for _, t in ipairs(players) do
					local d = (t.root.Position - pos).Magnitude
					if d < 34 and (not tdist or d < tdist) then
						target, tdist = t, d
					end
				end
				npc.chasing = nil
				local fleeing = not npc.aggressive and (now - npc.lastHurt) < 5 and npc.attacker
				if npc.aggressive and target and (npc.home - pos).Magnitude < 90 then
					npc.chasing = target.player
					local tp = target.root.Position
					local dist = tdist - math.max(target.R or 2, 2)
					if dist <= reach then
						if now - npc.lastAttack > 1.3 then
							npc.lastAttack = now
							hitPlayer(npc, target)
						end
						moveToward(npc, tp, npc.speed * 0.3)
					else
						moveToward(npc, tp, npc.speed)
					end
				elseif fleeing and target then
					local away = pos - target.root.Position
					away = Vector3.new(away.X, 0, away.Z)
					if away.Magnitude < 0.1 then
						away = Vector3.new(1, 0, 0)
					end
					moveToward(npc, pos + away.Unit * 20, npc.speed * 1.2)
				else
					if now > npc.nextWander or (npc.goal - pos).Magnitude < 2 then
						npc.nextWander = now + rng:NextNumber(3, 8)
						local ang = rng:NextNumber(0, math.pi * 2)
						local r = rng:NextNumber(8, 30)
						local gy = npc.area == "sea" and (npc.home.Y + rng:NextNumber(-8, 8)) or npc.home.Y
						npc.goal = npc.home + Vector3.new(math.cos(ang) * r, gy - npc.home.Y, math.sin(ang) * r)
					end
					moveToward(npc, npc.goal, npc.speed * 0.5)
				end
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
	local stats = Parts.stats(stage, data.parts, data.life, Config)
	local tpl = {
		name = data.life == "hive" and "Worker" or "Packmate",
		parts = data.parts,
		color = Color3.new(data.color[1], data.color[2], data.color[3]),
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
