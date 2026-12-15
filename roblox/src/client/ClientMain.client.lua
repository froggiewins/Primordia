-- Primordia (Roblox) client: ties the title screen, settings, HUD, editor and camera together.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")
local GuiService = game:GetService("GuiService")

local player = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Primordia")
local remoteFolder = ReplicatedStorage:WaitForChild("PrimordiaRemotes")

local App = {
	player = player,
	Config = require(Shared:WaitForChild("Config")),
	Ui = require(script.Parent:WaitForChild("Ui")),
	Fx = require(script.Parent:WaitForChild("Fx")),
	remotes = {},
	state = nil,
	init = nil,
	mode = "title",
	listeners = {},
}
local Creature = require(script.Parent:WaitForChild("Creature"))
local Scenery = require(script.Parent:WaitForChild("Scenery"))
App.settings = table.clone(App.Config.DefaultSettings)

for _, name in ipairs({ "GetInit", "StartGame", "MainMenu", "State", "Notify", "Bite", "Hit", "ChoosePath", "BeginEdit", "EditPart", "FinishEdit", "SaveSettings" }) do
	App.remotes[name] = remoteFolder:WaitForChild(name)
end

function App.on(event, fn)
	App.listeners[event] = App.listeners[event] or {}
	table.insert(App.listeners[event], fn)
end

function App.emit(event, ...)
	for _, fn in ipairs(App.listeners[event] or {}) do
		local ok, err = pcall(fn, ...)
		if not ok then
			warn("Primordia UI:", err)
		end
	end
end

------------------------------------------------------------------ screen
local gui = Instance.new("ScreenGui")
gui.Name = "PrimordiaGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
-- Buttons stay clear of a phone's notch, while backgrounds may reach the screen edges.
gui.ClipToDeviceSafeArea = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")
App.gui = gui

App.Ui.onClick = function()
	App.Fx.play("Click", 0.45, 1)
end

local Title = require(script.Parent:WaitForChild("TitleScreen")).init(App)
local Settings = require(script.Parent:WaitForChild("SettingsMenu")).init(App)
local Hud = require(script.Parent:WaitForChild("Hud")).init(App)
local Editor = require(script.Parent:WaitForChild("Editor")).init(App)
local Choice = require(script.Parent:WaitForChild("EvolveChoice")).init(App)
local Transition = require(script.Parent:WaitForChild("Transition")).init(App)

Creature.start()
Scenery.start()

------------------------------------------------------------------ settings
function App.applySettings()
	App.Fx.applySettings(App.settings)
	App.emit("settings", App.settings)
end

function App.openSettings(inGame)
	Settings.open(inGame)
end

------------------------------------------------------------------ camera
local camera = workspace.CurrentCamera

local function titleCamera()
	local land = App.Config.Areas.land
	local t = os.clock() * 0.035
	local center = land.center + Vector3.new(0, 22, 0)
	local pos = center + Vector3.new(math.cos(t) * 130, 46, math.sin(t) * 130)
	camera.CFrame = CFrame.lookAt(pos, center + Vector3.new(math.cos(t + 1.8) * 60, 0, math.sin(t + 1.8) * 60))
end

-- Other creatures, their name tags and nearby trees are hidden on this screen only while editing.
local tags = {}
local function hideCrowd(on)
	Creature.showOnly(on and player.Character or nil)
	if on then
		local folder = workspace:FindFirstChild("Creatures")
		for _, d in ipairs(folder and folder:GetDescendants() or {}) do
			if d:IsA("BillboardGui") and d.Enabled then
				d.Enabled = false
				tags[d] = true
			end
		end
	else
		for d in pairs(tags) do
			d.Enabled = true
		end
		table.clear(tags)
	end
end

RunService:BindToRenderStep("PrimordiaCamera", Enum.RenderPriority.Camera.Value + 1, function(dt)
	if App.mode == "title" then
		camera.CameraType = Enum.CameraType.Scriptable
		titleCamera()
	elseif App.mode == "editor" then
		camera.CameraType = Enum.CameraType.Scriptable
		Editor.camera(dt)
	end
end)

local function followCharacter()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local base = char and char.PrimaryPart
	if base and camera.CameraType == Enum.CameraType.Scriptable then
		-- Back from the editor or the title: start just behind and above the creature.
		local look = base.CFrame.LookVector * Vector3.new(1, 0, 1)
		look = look.Magnitude > 0.1 and look.Unit or Vector3.zAxis
		camera.CFrame = CFrame.lookAt(base.Position - look * 20 + Vector3.new(0, 8, 0), base.Position + Vector3.new(0, 2, 0))
	end
	camera.CameraType = Enum.CameraType.Custom
	if hum then
		camera.CameraSubject = hum
	end
	camera.FieldOfView = App.settings.fov
end

-- Start zoomed out far enough to see the creature and its packmates; players can zoom in after.
local function zoomOut()
	player.CameraMinZoomDistance = 22
	task.delay(0.4, function()
		player.CameraMinZoomDistance = 4
	end)
end

-- Setting off and stopping take a moment, like a real animal. Roblox's own controls say where to go,
-- and this eases the creature there.
local controls
task.spawn(function()
	local ok, m = pcall(function()
		return require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule")):GetControls()
	end)
	controls = ok and m or nil
end)
local going = Vector3.zero
-- Roblox would turn a swimmer head up like a person. This keeps a fish nose first instead.
local turn, heading = nil, nil
local function steer(char, root, swimming)
	if turn and (turn.Parent ~= root or not swimming) then
		turn:Destroy()
		turn, heading = nil, nil
	end
	if not swimming then
		return
	elseif not turn then
		local att = Instance.new("Attachment")
		att.Name = "Steer"
		att.Parent = root
		turn = Instance.new("AlignOrientation")
		turn.Mode, turn.Attachment0, turn.RigidityEnabled = Enum.OrientationAlignmentMode.OneAttachment, att, true
		turn.Parent = root
		turn.Destroying:Once(function()
			att:Destroy()
		end)
		local l = root.CFrame.LookVector * Vector3.new(1, 0, 1)
		heading = l.Magnitude > 0.1 and l.Unit or Vector3.zAxis
	end
end
RunService:BindToRenderStep("PrimordiaWalk", Enum.RenderPriority.Input.Value + 1, function(dt)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char.PrimaryPart
	local swimming = hum and root and hum:GetState() == Enum.HumanoidStateType.Swimming
	if root then
		steer(char, root, swimming)
	end
	if not controls or not hum or App.mode ~= "game" then
		going = Vector3.zero
		return
	end
	local v = controls:GetMoveVector()
	local cf = camera.CFrame
	if swimming then
		v = cf:VectorToWorldSpace(v)
	else
		local look = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
		look = look.Magnitude > 0.01 and look.Unit or Vector3.new(cf.UpVector.X, 0, cf.UpVector.Z).Unit
		v = look * -v.Z + cf.RightVector * v.X
	end
	if v.Magnitude > 1 then
		v = v.Unit
	end
	going = going:Lerp(v, 1 - math.exp(-dt * (v.Magnitude > 0.05 and 5 or 6.5)))
	if going.Magnitude < 0.04 and v.Magnitude == 0 then
		going = Vector3.zero
	end
	if swimming then
		-- Turn towards where it swims, not too steeply, and level out when it stops.
		local aim = going.Magnitude > 0.1 and going.Unit or heading * Vector3.new(1, 0, 1)
		local flat = Vector3.new(aim.X, 0, aim.Z)
		flat = flat.Magnitude > 0.2 and flat.Unit or (heading * Vector3.new(1, 0, 1)).Unit
		aim = (flat + Vector3.yAxis * math.clamp(aim.Y, -0.75, 0.75)).Unit
		heading = (heading + (aim - heading) * (1 - math.exp(-dt * 5)))
		if heading.Magnitude < 0.2 then
			heading = (aim + CFrame.lookAlong(Vector3.zero, aim).RightVector * 0.4).Unit
		end
		heading = heading.Unit
		turn.CFrame = CFrame.lookAlong(Vector3.zero, heading)
	end
	player:Move(going, false)
end)

------------------------------------------------------------------ modes
local function setMode(mode)
	App.mode = mode
	Title.show(mode == "title")
	Hud.show(mode == "game")
	Editor.show(mode == "editor")
	App.Fx.setWorkshop(mode == "editor")
	hideCrowd(mode == "editor")
	-- The thumbstick would cover the editor's buttons.
	GuiService.TouchControlsEnabled = mode == "game"
	if mode == "title" then
		App.Fx.setLook("title")
		camera.FieldOfView = App.settings.fov
		pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
		end)
	elseif mode == "game" then
		followCharacter()
		if App.state then
			App.Fx.setLook(App.state.area)
		end
	end
end

task.spawn(function()
	while task.wait(0.5) do
		if App.mode == "editor" then
			hideCrowd(true)
		end
	end
end)

local starting = false
function App.startGame(newGame)
	if starting then
		return
	end
	starting = true
	local area = not newGame and App.init and App.init.area or "cell"
	starting = Transition.play(App.Config.Areas[area].name, newGame and "A new life begins" or "Your story continues", function()
		App.remotes.StartGame:FireServer(newGame)
		-- Wait until the server has given us a creature and this screen has drawn it.
		local t, ready = 0, false
		while t < 60 and not ready do
			local char = player.Character
			local rec = char and Creature.of(char)
			ready = rec ~= nil and App.state ~= nil and App.state.playing and (rec.info ~= nil or t > 8)
			t += task.wait(0.1)
		end
		starting = false
		if player.Character then
			setMode("game")
			zoomOut()
			task.wait(0.5)
		else
			Title.setBusy("Could not start. Try again.")
		end
	end)
end

function App.toTitle()
	Transition.play(nil, nil, function()
		if App.mode == "editor" then
			App.remotes.FinishEdit:FireServer()
		end
		App.remotes.MainMenu:FireServer()
		setMode("title")
		local ok, init = pcall(function()
			return App.remotes.GetInit:InvokeServer()
		end)
		if ok and init then
			App.init = init
			App.emit("init", init)
		end
	end)
end

function App.openEditor()
	if App.mode ~= "game" or not App.state or not player.Character or Transition.busy() then
		return
	end
	Transition.play(nil, nil, function()
		App.remotes.BeginEdit:FireServer()
		setMode("editor")
		task.wait(0.3)
	end)
end

function App.closeEditor()
	if App.mode ~= "editor" or Transition.busy() or not Editor.finish() or App.mode ~= "editor" then
		return
	end
	Transition.play(nil, nil, function()
		App.remotes.FinishEdit:FireServer()
		setMode("game")
		zoomOut()
		task.wait(0.45)
	end)
end

-- Leaving the pond: the new world loads behind the cells, then you shape your first body.
function App.evolve(path, life)
	local sea = path == "sea"
	Transition.play(sea and "Into the open sea" or "Onto dry land", "Life finds a new shape", function()
		App.remotes.ChoosePath:FireServer(path, life)
		local t = 0
		while t < 12 do
			local char = player.Character
			local rec = char and Creature.of(char)
			if App.state.area == path and char:GetAttribute("Stage") == path and rec and rec.info then
				break
			end
			t += task.wait(0.1)
		end
		if App.state.area == path and player.Character then
			App.remotes.BeginEdit:FireServer()
			task.wait(0.3)
			setMode("editor")
			task.wait(0.6)
		end
	end)
end

function App.openChoice()
	if App.state and App.state.canEvolve then
		Choice.show(true)
	end
end

function App.setState(st)
	local oldArea = App.state and App.state.area
	App.state = st
	App.emit("state", st)
	if App.mode == "game" and st.area ~= oldArea then
		zoomOut()
		App.Fx.setLook(st.area)
	end
end

local lastBite = 0
function App.bite()
	if App.mode ~= "game" then
		return
	end
	local now = os.clock()
	if now - lastBite < 0.5 then
		return
	end
	lastBite = now
	App.remotes.Bite:FireServer()
	App.Fx.play("Bite", 0.5, 1.3)
	if player.Character then
		Creature.bite(player.Character)
	end
	-- Quick lunge of the camera to feel the bite.
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.CameraOffset = Vector3.new(0, 0, -0.6)
		task.delay(0.12, function()
			hum.CameraOffset = Vector3.zero
		end)
	end
end

------------------------------------------------------------------ input
UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	if input.KeyCode == Enum.KeyCode.F or input.UserInputType == Enum.UserInputType.MouseButton1 then
		if App.mode == "game" and not Settings.isOpen() then
			App.bite()
		end
	elseif input.KeyCode == Enum.KeyCode.E then
		if App.mode == "game" then
			App.openEditor()
		elseif App.mode == "editor" then
			App.closeEditor()
		end
	elseif input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.P then
		if Settings.isOpen() then
			Settings.close()
		elseif App.mode == "game" and input.KeyCode == Enum.KeyCode.P then
			App.openSettings(true)
		end
	end
end)

------------------------------------------------------------------ server messages
App.remotes.State.OnClientEvent:Connect(function(st)
	App.setState(st)
end)

App.remotes.Notify.OnClientEvent:Connect(function(text, kind)
	if kind == "eat" then
		App.Fx.play("Eat", 0.5, 1.2 + math.random() * 0.3)
		Hud.gain(text)
		return
	end
	Hud.toast(text, kind)
	if kind == "unlock" or kind == "gen" or kind == "age" or kind == "evolve" then
		App.Fx.play("Evolve", 0.7)
	elseif kind == "die" then
		App.Fx.play("Die", 0.8)
		Hud.died()
	end
end)

App.remotes.Hit.OnClientEvent:Connect(function(pos, amount, killed)
	if App.settings.damageNumbers then
		App.Fx.damageNumber(pos, amount, killed)
	end
end)

------------------------------------------------------------------ character
local function onCharacter(char)
	local hum = char:WaitForChild("Humanoid", 10)
	if not hum then
		return
	end
	Hud.watchHumanoid(hum)
	if App.mode == "game" then
		followCharacter()
	end
	local last = hum.Health
	hum.HealthChanged:Connect(function(h)
		if h < last - 0.5 then
			App.Fx.play("Hurt", 0.6)
			if App.settings.cameraShake and App.mode == "game" then
				task.spawn(function()
					for _ = 1, 6 do
						hum.CameraOffset = Vector3.new(math.random() - 0.5, math.random() - 0.5, 0) * 0.6
						task.wait(0.03)
					end
					hum.CameraOffset = Vector3.zero
				end)
			end
		end
		last = h
	end)
end
player.CharacterAdded:Connect(onCharacter)
if player.Character then
	task.spawn(onCharacter, player.Character)
end

------------------------------------------------------------------ start
setMode("title")
App.applySettings()
task.spawn(function()
	local ok, init = pcall(function()
		return App.remotes.GetInit:InvokeServer()
	end)
	if ok and init then
		App.init = init
		for k, v in pairs(init.settings or {}) do
			if App.settings[k] ~= nil and type(App.settings[k]) == type(v) then
				App.settings[k] = v
			end
		end
		App.applySettings()
		App.emit("init", init)
	end
end)
