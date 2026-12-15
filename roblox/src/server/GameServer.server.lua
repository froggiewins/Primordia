-- Primordia (Roblox) server: players, spawning, eating, biting, evolving and the editor.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")

local Shared = ReplicatedStorage:WaitForChild("Primordia")
local Config = require(Shared:WaitForChild("Config"))
local Genome = require(Shared:WaitForChild("Genome"))
local Catalog = require(Shared:WaitForChild("Catalog"))
local Rig = require(Shared:WaitForChild("Rig"))
local Land = require(Shared:WaitForChild("Land"))
local World = require(script.Parent:WaitForChild("World"))
local Npc = require(script.Parent:WaitForChild("Npc"))
local Data = require(script.Parent:WaitForChild("Data"))

Players.CharacterAutoLoads = false

Lighting.ClockTime = 14
Lighting.Brightness = 2.2
Lighting.Ambient = Color3.fromRGB(70, 75, 85)
Lighting.OutdoorAmbient = Color3.fromRGB(120, 125, 135)
Lighting.EnvironmentDiffuseScale = 0.6
Lighting.EnvironmentSpecularScale = 0.6

------------------------------------------------------------------ remotes
local remotes = Instance.new("Folder")
remotes.Name = "PrimordiaRemotes"
local function re(name)
	local r = Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = remotes
	return r
end
local function rf(name)
	local r = Instance.new("RemoteFunction")
	r.Name = name
	r.Parent = remotes
	return r
end
local R = {
	GetInit = rf("GetInit"),
	StartGame = re("StartGame"),
	MainMenu = re("MainMenu"),
	State = re("State"),
	Notify = re("Notify"),
	Bite = re("Bite"),
	Hit = re("Hit"),
	ChoosePath = re("ChoosePath"),
	BeginEdit = re("BeginEdit"),
	EditPart = rf("EditPart"),
	FinishEdit = re("FinishEdit"),
	SaveSettings = re("SaveSettings"),
}
remotes.Parent = ReplicatedStorage

------------------------------------------------------------------ sessions
local sessions = {} -- [player] = session

local function stageKey(data)
	return data.stage == "cell" and "cell" or data.path
end

local function statsOf(s)
	return Genome.stats(s.data.gen, stageKey(s.data), s.data.life)
end

local function buildState(s)
	local d = s.data
	local key = stageKey(d)
	local unlocked = {}
	for id in pairs(d.unlocked) do
		unlocked[#unlocked + 1] = id
	end
	local followers = #Npc.followersOf(s)
	local life = Config.Life[d.life]
	local level = Npc.level[key] or 0
	return {
		dna = d.dna,
		earned = d.earned,
		stage = d.stage,
		path = d.path,
		area = key,
		life = d.life,
		gen = d.gen,
		unlocked = unlocked,
		newParts = d.newParts,
		meals = d.meals,
		gens = d.gens,
		stats = statsOf(s),
		canEvolve = d.stage == "cell" and d.earned >= Config.EvolveDNA,
		evolveNeed = Config.EvolveDNA,
		followers = followers,
		followersMax = (d.stage == "creature" and life) and life.followers or 0,
		level = level,
		age = Config.Ages[Config.ageForLevel(level)],
		biome = s.biome,
		editing = s.editing,
		playing = s.playing,
		saving = Data.available,
		settings = d.settings,
	}
end

local function sendState(s)
	if s.player.Parent then
		R.State:FireClient(s.player, buildState(s))
	end
end

local function notify(s, text, kind)
	if s.player.Parent then
		R.Notify:FireClient(s.player, text, kind)
	end
end

local function save(s)
	if s.loaded then
		Data.save(s.player, s.data)
	end
end

------------------------------------------------------------------ unlocking parts, by the web version's rules
local function unlock(s, t, source, quiet)
	local d = s.data
	if d.unlocked[t] or not Catalog.Parts[t] then
		return false
	end
	d.unlocked[t] = true
	if not quiet then
		d.newParts[t] = true
		notify(s, "🔓 New part: " .. Catalog.Parts[t].n .. (source and " — " .. source or ""), "unlock")
	end
	s.dirty = true
	return true
end

-- A crystal or fossil gives a part you don't have yet, from this biome if there is one left.
local function unlockRandom(s, source, biome)
	local key, all, here = stageKey(s.data), {}, {}
	for t in pairs(Catalog.Parts) do
		if Genome.usable(t, key) and not s.data.unlocked[t] then
			all[#all + 1] = t
			if biome and table.find(Catalog.Bio[biome.bio].parts, t) then
				here[#here + 1] = t
			end
		end
	end
	if #here > 0 then
		all = here
		source ..= " in the " .. biome.name
	end
	if #all == 0 then
		s.data.dna += 20
		notify(s, "+20 DNA (every part already unlocked)", "unlock")
		s.dirty = true
		return
	end
	unlock(s, all[math.random(#all)], source)
end

-- Beating a species teaches you up to three of its parts.
local function learnFrom(s, npc)
	local list = {}
	for _, p in ipairs(npc.tpl.gen.parts) do
		if not s.data.unlocked[p.t] and not table.find(list, p.t) then
			table.insert(list, math.random(#list + 1), p.t)
		end
	end
	for i = 1, math.min(3, #list) do
		unlock(s, list[i], "learned from the " .. npc.tpl.name)
	end
end

------------------------------------------------------------------ world level and ages
local function updateLevel(areaId)
	local top = Npc.level[areaId]
	for _, s in pairs(sessions) do
		if s.playing and s.area == areaId then
			top = math.max(top, s.data.gens)
		end
	end
	if top ~= Npc.level[areaId] then
		local old = Npc.level[areaId]
		local oldAge = Config.ageForLevel(old)
		Npc.level[areaId] = top
		local newAge = Config.ageForLevel(top)
		if newAge ~= oldAge then
			World.applyAge(areaId, newAge)
			Npc.evolve(areaId, top - old)
			Npc.refreshArea(areaId)
			for _, s in pairs(sessions) do
				if s.playing and s.area == areaId then
					notify(s, "The world evolves: the " .. Config.Ages[newAge] .. " begins!", "age")
				end
			end
		else
			Npc.evolve(areaId, top - old)
		end
	end
end

------------------------------------------------------------------ characters
local function despawn(s)
	Npc.clearFollowers(s)
	if s.character then
		local c = s.character
		s.character = nil
		s.root = nil
		s.humanoid = nil
		c:Destroy()
	end
	s.player.Character = nil
end

local function applyStats(s, healthFrac)
	local hum = s.humanoid
	if not hum then
		return
	end
	local st = statsOf(s)
	s.stats = st
	hum.MaxHealth = st.hp
	hum.Health = math.max(1, st.hp * (healthFrac or 1))
	local key = stageKey(s.data)
	hum.WalkSpeed = s.editing and 0 or st.speed
	hum.JumpPower = (s.editing or key == "cell") and 0 or (key == "sea" and 40 or 38)
end

local onDied

local function spawnCharacter(s, cf, healthFrac)
	local d = s.data
	local key = stageKey(d)
	local model, info = Rig.build(key, d.gen, { name = s.player.Name })
	s.info = info
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not cf then
		local p = World.spawnPoint(key)
		cf = CFrame.new(p + Vector3.new(0, info.hip + info.rootHalf + 1, 0))
	end
	model:PivotTo(cf)
	local old = s.character
	s.huntAfter = math.max(s.huntAfter or 0, os.clock() + 12) -- time to look around first
	s.character = model
	s.root = model.PrimaryPart
	s.humanoid = hum
	s.area = key
	s.player.Character = model
	model.Parent = workspace
	if old then
		old:Destroy()
	end
	applyStats(s, healthFrac)
	hum.Died:Connect(function()
		onDied(s, model)
	end)
	hum.HealthChanged:Connect(function(h)
		if s.lastHealth and h < s.lastHealth then
			s.lastHurt = os.clock()
		end
		s.lastHealth = h
	end)
	s.lastHealth = hum.Health
	return model
end

local function spawnFollowers(s)
	Npc.clearFollowers(s)
	local life = Config.Life[s.data.life]
	if s.data.stage ~= "creature" or not life or life.followers == 0 then
		return
	end
	s.followerSlots = life.followers
	for i = 1, life.followers do
		Npc.spawnFollower(s, i)
	end
end

onDied = function(s, model)
	if s.character ~= model then
		return
	end
	notify(s, "You were eaten! Back to your nest...", "die")
	task.delay(3.5, function()
		if s.playing and s.character == model and s.player.Parent then
			spawnCharacter(s, nil, 1)
			spawnFollowers(s)
			sendState(s)
		end
	end)
end

-- Rebuild the character in place after an editor change.
local function rebuild(s)
	if not s.character or not s.root then
		return
	end
	local cf = s.root.CFrame
	local frac = s.humanoid and s.humanoid.MaxHealth > 0 and (s.humanoid.Health / s.humanoid.MaxHealth) or 1
	local key = stageKey(s.data)
	local oldHip = (s.info and (s.info.hip + s.info.rootHalf)) or 0
	local info = Rig.measure(key, s.data.gen)
	local newLift = info.hip + info.rootHalf
	cf = cf + Vector3.new(0, math.max(0, newLift - oldHip) + 0.3, 0)
	spawnCharacter(s, cf, frac)
end

------------------------------------------------------------------ players
local function newSession(player)
	local s = {
		player = player,
		data = Data.default(),
		loaded = false,
		playing = false,
		editing = false,
		lastBite = 0,
		lastHurt = -100,
		lastRegen = os.clock(),
	}
	sessions[player] = s
	task.spawn(function()
		local d, ok = Data.load(player)
		s.data = d
		s.loaded = ok
		s.ready = true
	end)
	return s
end

local function waitReady(s)
	local t = 0
	while not s.ready and t < 15 do
		t += task.wait(0.1)
	end
end

Players.PlayerAdded:Connect(newSession)
for _, p in ipairs(Players:GetPlayers()) do
	newSession(p)
end

Players.PlayerRemoving:Connect(function(player)
	local s = sessions[player]
	if s then
		save(s)
		despawn(s)
		sessions[player] = nil
	end
end)

game:BindToClose(function()
	for _, s in pairs(sessions) do
		save(s)
	end
end)

R.GetInit.OnServerInvoke = function(player)
	local s = sessions[player] or newSession(player)
	waitReady(s)
	local d = s.data
	local hasSave = d.earned > 0 or d.stage ~= "cell"
	local summary
	if d.stage == "cell" then
		summary = string.format("Cell  ·  %d DNA", d.dna)
	else
		summary = string.format("%s  ·  %s  ·  Generation %d  ·  %d DNA", Config.FishLandInfo[d.path].name, Config.Life[d.life].name, d.gens, d.dna)
	end
	return { hasSave = hasSave, summary = summary, settings = d.settings, saving = Data.available, area = stageKey(d) }
end

R.StartGame.OnServerEvent:Connect(function(player, newGame)
	local s = sessions[player]
	if not s or s.playing then
		return
	end
	waitReady(s)
	while not World.ready do
		task.wait(0.2)
	end
	if newGame == true then
		local settings = s.data.settings
		s.data = Data.default()
		s.data.settings = settings
	end
	s.playing = true
	s.editing = false
	s.biome = nil
	spawnCharacter(s, nil, 1)
	spawnFollowers(s)
	updateLevel(s.area)
	sendState(s)
	if s.data.stage == "cell" and s.data.earned == 0 then
		notify(s, "You are a tiny cell. Eat plant bits to grow, and swim to the beams of light to find new parts!", "tip")
	end
end)

R.MainMenu.OnServerEvent:Connect(function(player)
	local s = sessions[player]
	if not s or not s.playing then
		return
	end
	s.playing = false
	s.editing = false
	despawn(s)
	save(s)
	sendState(s)
end)

R.SaveSettings.OnServerEvent:Connect(function(player, settings)
	local s = sessions[player]
	if not s or type(settings) ~= "table" then
		return
	end
	for k, v in pairs(Config.DefaultSettings) do
		if type(settings[k]) == type(v) then
			if type(v) == "number" then
				s.data.settings[k] = math.clamp(settings[k], 0, 200)
			elseif type(v) == "string" then
				if settings[k] == "Low" or settings[k] == "Medium" or settings[k] == "High" then
					s.data.settings[k] = settings[k]
				end
			else
				s.data.settings[k] = settings[k]
			end
		end
	end
end)

------------------------------------------------------------------ biting
R.Bite.OnServerEvent:Connect(function(player)
	local s = sessions[player]
	if not s or not s.playing or s.editing or not s.root or not s.humanoid or s.humanoid.Health <= 0 then
		return
	end
	local now = os.clock()
	if now - s.lastBite < 0.55 then
		return
	end
	s.lastBite = now
	local st = s.stats or statsOf(s)
	local target = Npc.findTarget(s.area, s.root.CFrame, s.info.balls, 3.2)
	if not target then
		return
	end
	Npc.chomp(s.character)
	local dmg = st.bite * Random.new():NextNumber(0.9, 1.1)
	if math.random() < st.crit then
		dmg *= 1.8
	end
	s.lastTarget = target
	local pos = target.root.Position
	local killed, dealt = Npc.damage(target, dmg, player, st.poison)
	if st.drain > 0 and dealt then
		s.humanoid.Health = math.min(s.humanoid.MaxHealth, s.humanoid.Health + dealt * st.drain)
	end
	R.Hit:FireClient(player, pos + Vector3.new(0, target.R.Y + 1, 0), math.floor((dealt or dmg) + 0.5), killed)
end)

Npc.onKill = function(killer, npc)
	if typeof(killer) ~= "Instance" or not killer:IsA("Player") then
		return
	end
	local s = sessions[killer]
	if not s then
		return
	end
	local bonus = math.floor(npc.reward * 0.5)
	s.data.dna += bonus
	s.data.earned += bonus
	notify(s, "+" .. bonus .. " DNA  ·  " .. npc.tpl.name .. " defeated", "kill")
	learnFrom(s, npc)
	sendState(s)
end

Npc.onPlayerHit = function(player, damage, npc)
	local s = sessions[player]
	if not s or not s.humanoid or s.humanoid.Health <= 0 or s.editing then
		return
	end
	local st = s.stats or statsOf(s)
	s.humanoid:TakeDamage(damage * (1 - st.def))
	s.lastHurt = os.clock()
	if not s.lastTarget or s.lastTarget.dead then
		s.lastTarget = npc
	end
	-- Spines and spikes hurt whatever bites you.
	if st.thorns > 0 then
		Npc.damage(npc, st.thorns, player)
	end
end

Npc.getPlayers = function(areaId)
	local out = {}
	for _, s in pairs(sessions) do
		if s.playing and not s.editing and s.area == areaId and s.root and s.root.Parent and s.humanoid and s.humanoid.Health > 0 then
			out[#out + 1] = { player = s.player, root = s.root, balls = s.info.balls, session = s, stealth = s.stats and s.stats.stealth or 0 }
		end
	end
	return out
end

------------------------------------------------------------------ evolving out of the cell stage
R.ChoosePath.OnServerEvent:Connect(function(player, path, life)
	local s = sessions[player]
	if not s or not s.playing then
		return
	end
	local d = s.data
	if d.stage ~= "cell" or d.earned < Config.EvolveDNA then
		return
	end
	if path ~= "sea" and path ~= "land" then
		return
	end
	if not Config.Life[life] then
		life = "pack"
	end
	d.stage = "creature"
	d.path = path
	d.life = life
	d.gen = Genome.default(path, d.gen)
	for _, t in ipairs(Genome.evolveParts(d.gen, path)) do
		unlock(s, t, nil, true)
	end
	d.gens += 1
	s.editing = false
	s.biome = nil
	spawnCharacter(s, nil, 1)
	spawnFollowers(s)
	updateLevel(path)
	sendState(s)
	notify(s, path == "sea" and "You are a fish now! Hold Space to swim up." or "You crawled onto land!", "evolve")
	save(s)
end)

------------------------------------------------------------------ editor
R.BeginEdit.OnServerEvent:Connect(function(player)
	local s = sessions[player]
	if not s or not s.playing or not s.humanoid or s.humanoid.Health <= 0 then
		return
	end
	s.editing = true
	s.editChanged = false
	s.editTouched = false
	s.humanoid.WalkSpeed = 0
	s.humanoid.JumpPower = 0
	sendState(s)
end)

-- "design": the whole creature as the editor shows it. The server checks it and charges for new parts.
-- "life": solo, pack or hive.
R.EditPart.OnServerInvoke = function(player, action, arg)
	local s = sessions[player]
	if not s or not s.editing then
		return false, "Open the editor first."
	end
	local d = s.data
	local key = stageKey(d)
	if action == "design" then
		local gen = Genome.clean(arg, key)
		if not gen then
			return false, "That shape doesn't work."
		end
		if not Genome.hasMouth(gen) then
			return false, "You need at least one mouth."
		end
		local had = {}
		for _, p in ipairs(d.gen.parts) do
			had[p.t] = true
		end
		for _, p in ipairs(gen.parts) do
			if not had[p.t] and Genome.isLocked(p.t, d.unlocked) then
				return false, "That part is still locked."
			end
		end
		local price = Genome.cost(gen) - Genome.cost(d.gen)
		if price > d.dna then
			return false, "Not enough DNA."
		end
		local before, after = Genome.clone(d.gen), Genome.clone(gen)
		before.color, before.color2, before.skin, after.color, after.color2, after.skin = nil, nil, nil, nil, nil, nil
		-- New colors or skin alone are not a new generation.
		if not Genome.same(before, after) then
			s.editChanged = true
		end
		d.dna -= price
		d.gen = gen
	elseif action == "life" then
		if d.stage ~= "creature" or not Config.Life[arg] then
			return false, "You can choose this after the cell stage."
		end
		d.life = arg
		s.editChanged = true
	else
		return false, "Unknown action."
	end
	s.editTouched = true
	s.stats = statsOf(s)
	sendState(s)
	return true, buildState(s)
end

R.FinishEdit.OnServerEvent:Connect(function(player)
	local s = sessions[player]
	if not s or not s.editing then
		return
	end
	s.editing = false
	s.huntAfter = os.clock() + 8
	table.clear(s.data.newParts)
	if s.editChanged then
		s.data.gens += 1
		notify(s, "Generation " .. s.data.gens .. "! Other creatures evolve with you.", "gen")
		updateLevel(s.area)
	end
	if s.editTouched then
		rebuild(s)
		spawnFollowers(s)
	end
	applyStats(s, s.humanoid and s.humanoid.MaxHealth > 0 and s.humanoid.Health / s.humanoid.MaxHealth or 1)
	sendState(s)
	save(s)
end)

------------------------------------------------------------------ loops
-- Eating, biomes, healing and water checks.
local lastSlow = 0
RunService.Heartbeat:Connect(function()
	local now = os.clock()
	for _, s in pairs(sessions) do
		if s.playing and s.root and s.root.Parent and s.humanoid and s.humanoid.Health > 0 then
			local pos = s.root.Position
			local st = s.stats or statsOf(s)
			local reach, far = 1.8 + st.reach, s.info.R.Magnitude + 2 + st.reach
			local cf = s.root.CFrame
			local list = World.food[s.area]
			for i = #list, 1, -1 do
				local f = list[i]
				if not f.gone and (f.pos - pos).Magnitude < far and Genome.distance(s.info.balls, cf, f.pos) < reach then
					local ok = st.diet == "omni" or (st.diet == "herb" and f.kind == "plant") or (st.diet == "carn" and f.kind == "meat")
					if ok then
						local v = f.value
						if st.diet == "omni" then
							v = math.max(1, math.floor(v * 0.75))
						end
						v += math.floor(st.dna)
						s.data.dna += v
						s.data.earned += v
						s.data.meals += 1
						if s.data.stage == "cell" then
							for _, q in ipairs(Config.Milestones) do
								if s.data.meals == q[1] then
									unlock(s, q[2], "your cell evolved")
								end
							end
						end
						s.humanoid.Health = math.min(s.humanoid.MaxHealth, s.humanoid.Health + v * 2)
						World.removeFood(f)
						notify(s, "+" .. v, "eat")
						s.dirty = true
					elseif not s.dietHint or now - s.dietHint > 8 then
						s.dietHint = now
						notify(s, f.kind == "meat" and "Your mouth can't eat meat. Add a meat-eating mouth in the editor." or "Your mouth can't eat plants. Add a plant-eating mouth in the editor.", "tip")
					end
				end
			end
		end
	end
	if now - lastSlow < 0.5 then
		return
	end
	local dt = now - lastSlow
	lastSlow = now
	for _, s in pairs(sessions) do
		if s.playing and s.root and s.root.Parent and s.humanoid and s.humanoid.Health > 0 then
			local pos = s.root.Position
			local st = s.stats or statsOf(s)
			-- Biome changes and unlocks.
			for relic in pairs(World.relics[s.area]) do
				if math.abs(relic.pos.Y - pos.Y) < 25 and Genome.distance(s.info.balls, s.root.CFrame, relic.pos + Vector3.new(0, 1.5, 0)) < 5 then
					World.takeRelic(relic)
					unlockRandom(s, s.area == "cell" and "found a glowing crystal" or "dug up a fossil", (Land.biomeAt(s.area, relic.pos.X, relic.pos.Z)))
				end
			end
			local b = Land.biomeAt(s.area, pos.X, pos.Z)
			if b and b.id ~= s.biome then
				s.biome = b.id
				if not s.data.visited[b.id] then
					s.data.visited[b.id] = true
					local names = {}
					local left = 0
					for _, id in ipairs(Catalog.Bio[b.bio].parts) do
						if Genome.usable(id, s.area) and not s.data.unlocked[id] then
							left += 1
							if #names < 3 then
								names[#names + 1] = Catalog.Parts[id].ic .. " " .. Catalog.Parts[id].n
							end
						end
					end
					notify(s, b.ic .. " " .. b.name .. (#names > 0 and ": find " .. table.concat(names, ", ") .. (left > 3 and " and more" or "") or ""), "biome")
				end
				s.dirty = true
			end
			-- Healing when out of danger.
			if now - (s.lastHurt or 0) > 4 and s.humanoid.Health < s.humanoid.MaxHealth then
				s.humanoid.Health = math.min(s.humanoid.MaxHealth, s.humanoid.Health + st.regen * dt * 2)
			end
			-- Fish are slow out of water, land animals in it.
			if not s.editing and s.area ~= "cell" then
				local wet = World.inWater(s.area, pos)
				local speed = st.speed
				if s.area == "sea" and not wet then
					speed = 5
				elseif s.area == "land" and wet then
					speed = st.speed * 0.6 + st.swim
				end
				s.humanoid.WalkSpeed = speed
			end
			-- Followers that fell come back after a while.
			if s.data.stage == "creature" then
				local life = Config.Life[s.data.life]
				if life and life.followers > 0 then
					local have = Npc.followersOf(s)
					if #have < life.followers then
						s.followerTimer = (s.followerTimer or 0) + dt
						if s.followerTimer > (s.data.life == "hive" and 12 or 20) then
							s.followerTimer = 0
							local used = {}
							for _, f in ipairs(have) do
								used[f.slot] = true
							end
							for i = 1, life.followers do
								if not used[i] then
									Npc.spawnFollower(s, i)
									notify(s, s.data.life == "hive" and "A new worker hatched." or "A packmate rejoined you.", "tip")
									break
								end
							end
							s.dirty = true
						end
					end
					if s.followerCount ~= #have then
						s.followerCount = #have
						s.dirty = true
					end
				end
			end
			if s.dirty then
				s.dirty = false
				sendState(s)
			end
		end
	end
end)

-- Creature AI and plant regrowth.
task.spawn(function()
	Npc.populate()
	World.generate()
	task.spawn(World.stream, Npc.getPlayers)
	local last = os.clock()
	local plantTimer = 0
	while true do
		task.wait(0.2)
		local now = os.clock()
		local dt = now - last
		last = now
		local ok, err = pcall(Npc.step, dt)
		if not ok then
			warn("Primordia AI:", err)
		end
		plantTimer += dt
		if plantTimer > 1.5 then
			plantTimer = 0
			World.refillPlants(Npc.getPlayers)
			Npc.refill()
		end
	end
end)

-- Anyone who falls out of the world comes back at their nest.
task.spawn(function()
	while true do
		task.wait(0.5)
		for _, s in pairs(sessions) do
			local root = s.root
			if s.playing and s.character and root and (not root:IsDescendantOf(workspace) or root.Position.Y < -330) then
				spawnCharacter(s, nil, 1)
				spawnFollowers(s)
				sendState(s)
			end
		end
	end
end)

-- Autosave.
task.spawn(function()
	while true do
		task.wait(90)
		for _, s in pairs(sessions) do
			if s.playing then
				save(s)
			end
		end
	end
end)
