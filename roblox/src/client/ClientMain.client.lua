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
	Parts = require(Shared:WaitForChild("Parts")),
	Ui = require(script.Parent:WaitForChild("Ui")),
	Fx = require(script.Parent:WaitForChild("Fx")),
	remotes = {},
	state = nil,
	init = nil,
	mode = "title",
	listeners = {},
}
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

App.Fx.startAnimation()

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
local editorAngle = 0
local editorPitch = 0.25
local dragging = false
local editorLift, editorDist

local function titleCamera()
	local land = App.Config.Areas.land
	local t = os.clock() * 0.035
	local center = land.center + Vector3.new(0, 24, 0)
	local pos = center + Vector3.new(math.cos(t) * 230, 95, math.sin(t) * 230)
	camera.CFrame = CFrame.lookAt(pos, center + Vector3.new(math.cos(t + 1.2) * 60, 0, math.sin(t + 1.2) * 60))
end

-- Packmates, passers-by and nearby trees are hidden on this screen only, so they don't block the view.
local hidden = {}
local function hideCrowd(on)
	if on then
		local folder = workspace:FindFirstChild("Creatures")
		for _, d in ipairs(folder and folder:GetDescendants() or {}) do
			if d:IsA("BasePart") and d.LocalTransparencyModifier < 1 then
				d.LocalTransparencyModifier = 1
				hidden[d] = true
			elseif d:IsA("BillboardGui") and d.Enabled then
				d.Enabled = false
				hidden[d] = true
			end
		end
		local world = workspace:FindFirstChild("PrimordiaWorld")
		local props = world and world:FindFirstChild("Props")
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if props and root then
			for _, d in ipairs(props:GetDescendants()) do
				if d:IsA("BasePart") and not hidden[d] then
					local reach = (editorDist or 20) + 4 + math.max(d.Size.X, d.Size.Y, d.Size.Z) / 2
					if (d.Position - root.Position).Magnitude < reach then
						d.LocalTransparencyModifier = 1
						hidden[d] = true
					end
				end
			end
		end
	else
		for d in pairs(hidden) do
			if d:IsA("BasePart") then
				d.LocalTransparencyModifier = 0
			else
				d.Enabled = true
			end
		end
		table.clear(hidden)
	end
end

local function editorCamera(dt)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	if not dragging then
		editorAngle += dt * 0.25
	end
	-- Fit the whole creature, legs, wings and all, between the two panels.
	local box, size = char:GetBoundingBox()
	local blend = math.min(1, dt * 5)
	local lift = box.Position.Y - root.Position.Y
	editorLift = editorLift and editorLift + (lift - editorLift) * blend or lift
	local tan = math.tan(math.rad(camera.FieldOfView / 2))
	local middle, room = Editor.gap()
	local want = math.max(9, size.Magnitude / 2 / math.min(tan * 0.85, tan * room) * 0.9)
	editorDist = editorDist and editorDist + (want - editorDist) * blend or want
	local dist = editorDist
	local focus = root.Position + Vector3.new(0, editorLift, 0)
	local offset = Vector3.new(math.sin(editorAngle) * math.cos(editorPitch), math.sin(editorPitch), math.cos(editorAngle) * math.cos(editorPitch)) * dist
	-- Slide sideways so the creature sits in the middle of the free space.
	camera.CFrame = CFrame.lookAt(focus + offset, focus) * CFrame.new(-middle * tan * dist, 0, 0)
end

RunService:BindToRenderStep("PrimordiaCamera", Enum.RenderPriority.Camera.Value + 1, function(dt)
	if App.mode == "title" then
		camera.CameraType = Enum.CameraType.Scriptable
		titleCamera()
	elseif App.mode == "editor" then
		camera.CameraType = Enum.CameraType.Scriptable
		editorCamera(dt)
	end
end)

UserInputService.InputBegan:Connect(function(input, processed)
	if App.mode == "editor" and not processed and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
		dragging = true
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = false
	end
end)
UserInputService.InputChanged:Connect(function(input)
	if dragging and App.mode == "editor" and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		editorAngle -= input.Delta.X * 0.01
		editorPitch = math.clamp(editorPitch + input.Delta.Y * 0.006, -0.3, 1.2)
	end
end)

local function followCharacter()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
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

------------------------------------------------------------------ modes
local function setMode(mode)
	App.mode = mode
	Title.show(mode == "title")
	Hud.show(mode == "game")
	Editor.show(mode == "editor")
	hideCrowd(mode == "editor")
	-- The thumbstick would cover the editor's buttons.
	GuiService.TouchControlsEnabled = mode == "game"
	if mode == "title" then
		App.Fx.setLook("title")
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
	Title.setBusy(ReplicatedStorage:GetAttribute("WorldReady") and "Starting..." or "Building the world, almost there...")
	App.remotes.StartGame:FireServer(newGame)
	-- Wait until the server has given us a creature.
	task.spawn(function()
		local t = 0
		while t < 60 do
			local char = player.Character
			if char and char:FindFirstChildOfClass("Humanoid") and App.state and App.state.playing then
				break
			end
			t += task.wait(0.1)
		end
		starting = false
		if player.Character then
			setMode("game")
			zoomOut()
		else
			Title.setBusy("Could not start. Try again.")
		end
	end)
end

function App.toTitle()
	if App.mode == "editor" then
		App.remotes.FinishEdit:FireServer()
	end
	App.remotes.MainMenu:FireServer()
	setMode("title")
	task.spawn(function()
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
	if App.mode ~= "game" or not App.state or not player.Character then
		return
	end
	App.remotes.BeginEdit:FireServer()
	local root = player.Character:FindFirstChild("HumanoidRootPart")
	if root then
		local look = root.CFrame.LookVector
		editorAngle = math.atan2(-look.X, -look.Z) + 0.7
	end
	setMode("editor")
end

function App.closeEditor()
	if App.mode ~= "editor" then
		return
	end
	App.remotes.FinishEdit:FireServer()
	setMode("game")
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
