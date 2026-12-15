-- Primordia (Roblox) client effects: sounds, music, lighting per area, graphics quality and damage numbers.
local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Primordia"):WaitForChild("Config"))

local Scenery = require(script.Parent:WaitForChild("Scenery"))
local Creature = require(script.Parent:WaitForChild("Creature"))

local Fx = {}

------------------------------------------------------------------ sound
local sfxGroup = Instance.new("SoundGroup")
sfxGroup.Name = "PrimordiaSFX"
sfxGroup.Volume = 0.8
sfxGroup.Parent = SoundService
local musicGroup = Instance.new("SoundGroup")
musicGroup.Name = "PrimordiaMusic"
musicGroup.Volume = 0.5
musicGroup.Parent = SoundService

local cache = {}
function Fx.play(name, volume, pitch)
	local id = Config.Sounds[name]
	if not id then
		return
	end
	local base = cache[name]
	if not base then
		base = Instance.new("Sound")
		base.SoundId = id
		base.SoundGroup = sfxGroup
		cache[name] = base
	end
	local s = base:Clone()
	s.Volume = volume or 0.7
	s.PlaybackSpeed = pitch or (0.92 + math.random() * 0.16)
	s.Parent = SoundService
	s:Play()
	s.Ended:Connect(function()
		s:Destroy()
	end)
	task.delay(6, function()
		if s.Parent then
			s:Destroy()
		end
	end)
end

local music
function Fx.startMusic()
	if music or #Config.MusicIds == 0 then
		return
	end
	music = Instance.new("Sound")
	music.Name = "PrimordiaMusicTrack"
	music.SoundGroup = musicGroup
	music.Volume = 0.6
	music.Parent = SoundService
	task.spawn(function()
		local i = 0
		while music do
			i = i % #Config.MusicIds + 1
			music.SoundId = Config.MusicIds[i]
			music:Play()
			music.Ended:Wait()
		end
	end)
end

------------------------------------------------------------------ lighting
local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere") or Instance.new("Atmosphere")
atmosphere.Parent = Lighting
local bloom = Instance.new("BloomEffect")
bloom.Intensity = 0.6
bloom.Size = 28
bloom.Threshold = 1.6
bloom.Parent = Lighting
local rays = Instance.new("SunRaysEffect")
rays.Intensity = 0.06
rays.Spread = 0.8
rays.Parent = Lighting
local grade = Instance.new("ColorCorrectionEffect")
grade.Saturation = 0.12
grade.Contrast = 0.05
grade.Parent = Lighting
local blur = Instance.new("BlurEffect")
blur.Size = 0
blur.Parent = Lighting

local LOOKS = {
	title = { density = 0.3, color = Color3.fromRGB(205, 220, 235), decay = Color3.fromRGB(110, 120, 140), haze = 0.6, glare = 0.3, tint = Color3.fromRGB(255, 250, 245) },
	cell = { density = 0.62, color = Color3.fromRGB(84, 170, 180), decay = Color3.fromRGB(30, 100, 120), haze = 10, glare = 0, tint = Color3.fromRGB(215, 245, 255) },
	sea = { density = 0.34, color = Color3.fromRGB(190, 222, 238), decay = Color3.fromRGB(90, 140, 170), haze = 1, glare = 0.1, tint = Color3.fromRGB(240, 250, 255) },
	land = { density = 0.28, color = Color3.fromRGB(200, 216, 232), decay = Color3.fromRGB(106, 112, 125), haze = 0.4, glare = 0.25, tint = Color3.fromRGB(255, 252, 245) },
}

local current = "title"

-- The pond and the sea are under water all around: blue fog, and walls of it where the sky would show.
local murk = Instance.new("Model")
murk.Name = "PrimordiaMurk"
for i = 0, 3 do
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.SmoothPlastic
	p.Parent = murk
end
murk.WorldPivot = CFrame.new()
game:GetService("RunService").RenderStepped:Connect(function()
	if murk.Parent then
		murk:PivotTo(CFrame.new(workspace.CurrentCamera.CFrame.Position))
	end
end)
local WATER = { cell = { Color3.fromRGB(58, 150, 165), 330 }, sea = { Color3.fromRGB(8, 88, 140), 620 } }
local function setMurk(name)
	local w = WATER[name]
	atmosphere.Parent = not w and Lighting or nil
	murk.Parent = w and workspace or nil
	local terrain = workspace.Terrain
	terrain.WaterTransparency, terrain.WaterReflectance = name == "sea" and 0.08 or 0.6, name == "sea" and 0 or 0.6
	terrain.WaterColor = name == "sea" and Color3.fromRGB(24, 96, 130) or Color3.fromRGB(30, 110, 140)
	Lighting.FogStart, Lighting.FogEnd = w and 15 or 0, w and w[2] or 100000
	if w then
		Lighting.FogColor = w[1]
		murk.WorldPivot = CFrame.new()
		for i, p in ipairs(murk:GetChildren()) do
			local d = w[2] * 1.35
			p.Size, p.Color = Vector3.new(d * 2 + 8, d * 2, 2), w[1]
			p.CFrame = CFrame.Angles(0, i * math.pi / 2, 0) * CFrame.new(0, 0, -d)
		end
		murk.WorldPivot = CFrame.new()
	end
end

function Fx.setLook(name)
	current = name
	setMurk(name)
	local l = LOOKS[name] or LOOKS.land
	TweenService:Create(atmosphere, TweenInfo.new(1.2), { Density = l.density, Color = l.color, Decay = l.decay, Haze = l.haze, Glare = l.glare }):Play()
	TweenService:Create(grade, TweenInfo.new(1.2), { TintColor = l.tint }):Play()
end

-- The editor has clear air, so its background is one plain color.
function Fx.setWorkshop(on)
	if on then
		setMurk(nil)
		TweenService:Create(atmosphere, TweenInfo.new(0), { Density = 0, Haze = 0, Glare = 0 }):Play()
		TweenService:Create(grade, TweenInfo.new(0), { TintColor = Color3.new(1, 1, 1) }):Play()
	else
		Fx.setLook(current)
	end
	grade.Saturation, grade.Contrast = on and 0 or 0.12, on and 0 or 0.05
	local soft = on and Color3.fromRGB(135, 134, 132) or Color3.fromRGB(112, 112, 114)
	Lighting.Ambient, Lighting.OutdoorAmbient, Lighting.ExposureCompensation = soft, soft, on and 0.5 or 0.3
	bloom.Intensity = on and 0 or 0.6
	rays.Intensity = on and 0 or 0.06
end

function Fx.setBlur(on)
	TweenService:Create(blur, TweenInfo.new(0.3), { Size = on and 14 or 0 }):Play()
end

------------------------------------------------------------------ settings
local quality = "High"
local function applyQualityTo(inst)
	if inst:IsA("ParticleEmitter") or inst:IsA("Fire") then
		inst.Enabled = quality ~= "Low"
	elseif inst:IsA("PointLight") then
		inst.Enabled = quality == "High"
	end
end

function Fx.applySettings(s)
	sfxGroup.Volume = s.sfx
	musicGroup.Volume = s.music
	if s.music > 0 then
		Fx.startMusic()
	end
	quality = s.graphics
	Scenery.range = quality == "High" and 280 or quality == "Medium" and 190 or 120
	Creature.range = quality == "High" and 230 or quality == "Medium" and 160 or 100
	Lighting.GlobalShadows = quality ~= "Low"
	bloom.Enabled = quality ~= "Low"
	rays.Enabled = quality == "High"
	local world = workspace:FindFirstChild("PrimordiaWorld")
	if world then
		for _, d in ipairs(world:GetDescendants()) do
			applyQualityTo(d)
		end
	end
	workspace.CurrentCamera.FieldOfView = s.fov
end

workspace.DescendantAdded:Connect(function(d)
	if quality ~= "High" and (d:IsA("ParticleEmitter") or d:IsA("Fire") or d:IsA("PointLight")) then
		task.defer(applyQualityTo, d)
	end
end)

------------------------------------------------------------------ damage numbers
function Fx.damageNumber(pos, amount, killed, color)
	local att = Instance.new("Attachment")
	att.WorldPosition = pos
	att.Parent = workspace.Terrain
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(120, 44)
	bb.AlwaysOnTop = true
	bb.Adornee = att
	bb.StudsOffset = Vector3.new(0, 0, 0)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.Text = killed and ("-" .. amount .. "!") or ("-" .. amount)
	t.TextColor3 = color or (killed and Color3.fromRGB(255, 210, 80) or Color3.fromRGB(255, 255, 255))
	t.TextStrokeTransparency = 0.3
	t.Parent = bb
	bb.Parent = att
	TweenService:Create(bb, TweenInfo.new(0.9), { StudsOffset = Vector3.new(0, 3, 0) }):Play()
	TweenService:Create(t, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	task.delay(1, function()
		att:Destroy()
	end)
end

return Fx
