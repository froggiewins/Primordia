-- Primordia (Roblox) server: players, spawning, eating, biting, evolving and the editor.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")

local Shared = ReplicatedStorage:WaitForChild("Primordia")
local Config = require(Shared:WaitForChild("Config"))
local Parts = require(Shared:WaitForChild("Parts"))
local Rig = require(Shared:WaitForChild("Rig"))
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
	return Parts.stats(stageKey(s.data), s.data.parts, s.data.life, Config)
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
		parts = d.parts,
		color = d.color,
		unlocked = unlocked,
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

------------------------------------------------------------------ world level and ages
local function updateLevel(areaId)
	local top = Npc.level[areaId]
	for _, s in pairs(sessions) do
		if s.playing and s.area == areaId then
			top = math.max(top, s.data.gens)
		end
	end
	if top ~= Npc.level[areaId] then
		local oldAge = Config.ageForLevel(Npc.level[areaId])
		Npc.level[areaId] = top
		local newAge = Config.ageForLevel(top)
		if newAge ~= oldAge then
			World.applyAge(areaId, newAge)
			Npc.refreshArea(areaId)
			for _, s in pairs(sessions) do
				if s.playing and s.area == areaId then
					notify(s, "The world evolves: the " .. Config.Ages[newAge] .. " begins!", "age")
				end
			end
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
	local color = Color3.new(d.color[1], d.color[2], d.color[3])
	local model, info = Rig.build(key, d.parts, { color = color, name = s.player.Name })
	s.info = info
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not cf then
		local p = World.spawnPoint(key)
		cf = CFrame.new(p + Vector3.new(0, info.hip + info.rootHalf + 1, 0))
	end
	model:PivotTo(cf)
	local old = s.character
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
	local _, info = Rig.build(key, s.data.parts, { color = Color3.new(1, 1, 1) })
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
	return { hasSave = hasSave, summary = summary, settings = d.settings, saving = Data.available }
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
		notify(s, "You are a tiny cell. Eat glowing plant bits to earn DNA!", "tip")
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
	local R0 = s.info and s.info.R or Vector3.new(2, 2, 2)
	local reach = math.max(R0.X, R0.Z) + 3.5
	local target = Npc.findTarget(s.area, s.root.Position, s.root.CFrame.LookVector, reach)
	if not target then
		return
	end
	local dmg = st.bite * Random.new():NextNumber(0.9, 1.1)
	s.lastTarget = target
	local pos = target.root.Position
	local killed, dealt = Npc.damage(target, dmg, player, st.poison)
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
	if st.def > 0.05 then
		Npc.damage(npc, st.bite * st.def, player)
	end
end

Npc.getPlayers = function(areaId)
	local out = {}
	for _, s in pairs(sessions) do
		if s.playing and not s.editing and s.area == areaId and s.root and s.root.Parent and s.humanoid and s.humanoid.Health > 0 then
			out[#out + 1] = { player = s.player, root = s.root, R = s.info and math.max(s.info.R.X, s.info.R.Z) or 2, session = s }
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
	d.parts = table.clone(Config.Defaults[path])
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

R.EditPart.OnServerInvoke = function(player, action, arg)
	local s = sessions[player]
	if not s or not s.editing then
		return false, "Open the editor first."
	end
	local d = s.data
	local key = stageKey(d)
	if action == "add" then
		local def = Parts.byId[arg]
		if not def or not def.stages[key] then
			return false, "That part doesn't fit this creature."
		end
		if def.biome and not d.unlocked[def.id] then
			return false, "Find this part in its biome first."
		end
		if Parts.count(d.parts, def.id) >= def.max then
			return false, "You already have the most of this part."
		end
		if #d.parts >= Config.MaxParts and def.cat ~= "Mouth" then
			return false, "Your creature can't hold more parts."
		end
		if d.dna < def.cost then
			return false, "Not enough DNA."
		end
		d.dna -= def.cost
		if def.cat == "Mouth" then
			for i = #d.parts, 1, -1 do
				local p = Parts.byId[d.parts[i]]
				if p and p.cat == "Mouth" then
					table.remove(d.parts, i)
				end
			end
		end
		table.insert(d.parts, def.id)
	elseif action == "remove" then
		local idx = table.find(d.parts, arg)
		if not idx then
			return false, "You don't have that part."
		end
		local def = Parts.byId[arg]
		if def and def.cat == "Mouth" then
			return false, "Pick another mouth instead of removing it."
		end
		table.remove(d.parts, idx)
		if def then
			d.dna += math.floor(def.cost / 2)
		end
	elseif action == "color" then
		if type(arg) ~= "table" or #arg ~= 3 then
			return false, "Bad color."
		end
		d.color = { math.clamp(tonumber(arg[1]) or 0, 0, 1), math.clamp(tonumber(arg[2]) or 0, 0, 1), math.clamp(tonumber(arg[3]) or 0, 0, 1) }
	elseif action == "life" then
		if d.stage ~= "creature" or not Config.Life[arg] then
			return false, "You can choose this after the cell stage."
		end
		d.life = arg
	else
		return false, "Unknown action."
	end
	s.editTouched = true
	-- A new color alone is not a new generation.
	if action ~= "color" then
		s.editChanged = true
	end
	rebuild(s)
	sendState(s)
	return true, buildState(s)
end

R.FinishEdit.OnServerEvent:Connect(function(player)
	local s = sessions[player]
	if not s or not s.editing then
		return
	end
	s.editing = false
	if s.editChanged then
		s.data.gens += 1
		notify(s, "Generation " .. s.data.gens .. "! Other creatures evolve with you.", "gen")
		updateLevel(s.area)
	end
	if s.editTouched then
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
			local reach = (s.info and math.max(s.info.R.X, s.info.R.Y, s.info.R.Z) or 2) + 1.6
			local list = World.food[s.area]
			for i = #list, 1, -1 do
				local f = list[i]
				if not f.gone and (f.pos - pos).Magnitude < reach then
					local ok = st.diet == "omni" or (st.diet == "herb" and f.kind == "plant") or (st.diet == "carn" and f.kind == "meat")
					if ok then
						local v = f.value
						if st.diet == "omni" then
							v = math.max(1, math.floor(v * 0.75))
						end
						s.data.dna += v
						s.data.earned += v
						s.humanoid.Health = math.min(s.humanoid.MaxHealth, s.humanoid.Health + v * 2)
						World.removeFood(f)
						notify(s, "+" .. v, "eat")
						s.dirty = true
					elseif not s.dietHint or now - s.dietHint > 8 then
						s.dietHint = now
						notify(s, f.kind == "meat" and "Your mouth can't eat meat. Try a Jaw or a Beak in the editor." or "Your mouth can't eat plants. Try a Filter Mouth or a Beak.", "tip")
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
			local b = Config.biomeAt(s.area, pos)
			if b and b.id ~= s.biome then
				s.biome = b.id
				if not s.data.visited[b.id] then
					s.data.visited[b.id] = true
					s.data.unlocked[b.part] = true
					local pdef = Parts.byId[b.part]
					notify(s, "Discovered " .. b.name .. "! New part: " .. (pdef and pdef.name or b.part), "unlock")
				end
				s.dirty = true
			end
			-- Healing when out of danger.
			if now - (s.lastHurt or 0) > 4 and s.humanoid.Health < s.humanoid.MaxHealth then
				s.humanoid.Health = math.min(s.humanoid.MaxHealth, s.humanoid.Health + st.regen * dt * 2)
			end
			-- Fish are slow out of water, land animals in it.
			if not s.editing and s.area ~= "cell" then
				local wet = World.inWater(pos)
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
	World.generate()
	Npc.populate()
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
		if plantTimer > 4 then
			plantTimer = 0
			World.refillPlants()
		end
	end
end)

-- Anyone who falls out of the world comes back at their nest.
task.spawn(function()
	while true do
		task.wait(0.5)
		for _, s in pairs(sessions) do
			local root = s.root
			if s.playing and s.character and root and (not root:IsDescendantOf(workspace) or root.Position.Y < -200) then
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
