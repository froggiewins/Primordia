-- Primordia (Roblox) saving. Uses a DataStore when the game is published with API access on;
-- otherwise progress lasts for the session only.
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Primordia"):WaitForChild("Config"))
local Parts = require(ReplicatedStorage:WaitForChild("Primordia"):WaitForChild("Parts"))

local Data = {}
Data.available = false

local store
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.DataStoreName)
	end)
	if ok then
		store = result
		Data.available = true
	else
		warn("Primordia: saving is off (" .. tostring(result) .. ")")
	end
end

function Data.default()
	return {
		v = 1,
		dna = 0,
		earned = 0,
		stage = "cell",
		path = nil,
		life = "pack",
		parts = table.clone(Config.Defaults.cell),
		color = { 0.35, 0.75, 0.62 },
		unlocked = {},
		visited = {},
		gens = 0,
		settings = table.clone(Config.DefaultSettings),
	}
end

-- Fill in anything missing and drop anything invalid.
function Data.clean(d)
	local def = Data.default()
	if type(d) ~= "table" then
		return def
	end
	for k, v in pairs(def) do
		if d[k] == nil or type(d[k]) ~= type(v) then
			if not (k == "path" and (d[k] == "sea" or d[k] == "land")) then
				d[k] = v
			end
		end
	end
	if d.stage ~= "cell" and d.stage ~= "creature" then
		d.stage = "cell"
	end
	if d.stage == "creature" and d.path ~= "sea" and d.path ~= "land" then
		d.stage = "cell"
		d.path = nil
	end
	if not Config.Life[d.life] then
		d.life = "pack"
	end
	local stageKey = d.stage == "cell" and "cell" or d.path
	local parts = {}
	for _, id in ipairs(d.parts) do
		local p = Parts.byId[id]
		if p and p.stages[stageKey] and #parts < Config.MaxParts then
			parts[#parts + 1] = id
		end
	end
	d.parts = parts
	for k, v in pairs(Config.DefaultSettings) do
		if type(d.settings[k]) ~= type(v) then
			d.settings[k] = v
		end
	end
	return d
end

function Data.load(player)
	if not store then
		return Data.default(), false
	end
	local key = "u_" .. player.UserId
	for attempt = 1, 3 do
		local ok, result = pcall(function()
			return store:GetAsync(key)
		end)
		if ok then
			return Data.clean(result), true
		end
		warn("Primordia: load failed (" .. tostring(result) .. ")")
		if RunService:IsStudio() then
			break
		end
		task.wait(attempt)
	end
	return Data.default(), false
end

function Data.save(player, d)
	if not store or not d then
		return false
	end
	local ok, err = pcall(function()
		store:SetAsync("u_" .. player.UserId, d)
	end)
	if not ok then
		warn("Primordia: save failed (" .. tostring(err) .. ")")
	end
	return ok
end

return Data
