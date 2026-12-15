-- Primordia (Roblox) client effects: sounds, music, lighting per area, graphics quality,
-- damage numbers and the swinging legs, fins and tails of every creature.
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Primordia"):WaitForChild("Config"))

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
	cell = { density = 0.52, color = Color3.fromRGB(110, 200, 210), decay = Color3.fromRGB(40, 110, 130), haze = 2.2, glare = 0, tint = Color3.fromRGB(215, 245, 255) },
	sea = { density = 0.34, color = Color3.fromRGB(190, 222, 238), decay = Color3.fromRGB(90, 140, 170), haze = 1, glare = 0.1, tint = Color3.fromRGB(240, 250, 255) },
	land = { density = 0.28, color = Color3.fromRGB(200, 216, 232), decay = Color3.fromRGB(106, 112, 125), haze = 0.4, glare = 0.25, tint = Color3.fromRGB(255, 252, 245) },
}

function Fx.setLook(name)
	local l = LOOKS[name] or LOOKS.land
	TweenService:Create(atmosphere, TweenInfo.new(1.2), { Density = l.density, Color = l.color, Decay = l.decay, Haze = l.haze, Glare = l.glare }):Play()
	TweenService:Create(grade, TweenInfo.new(1.2), { TintColor = l.tint }):Play()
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

------------------------------------------------------------------ creature animation
local rigs = {}

local function scan(model)
	local list = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Motor6D") and d:GetAttribute("SwingAmp") then
			list[#list + 1] = {
				m = d,
				axis = d:GetAttribute("SwingAxis") or "X",
				amp = d:GetAttribute("SwingAmp"),
				speed = d:GetAttribute("SwingSpeed") or 3,
				move = d:GetAttribute("SwingMode") == "move",
				phase = d:GetAttribute("SwingPhase") or 0,
			}
		end
	end
	rigs[model] = { list = list, root = model:FindFirstChild("HumanoidRootPart"), body = model:FindFirstChild("Head"), seed = math.random() * 10 }
end

function Fx.startAnimation()
	for _, m in ipairs(CollectionService:GetTagged("PrimordiaCreature")) do
		scan(m)
	end
	CollectionService:GetInstanceAddedSignal("PrimordiaCreature"):Connect(function(m)
		task.defer(scan, m)
	end)
	CollectionService:GetInstanceRemovedSignal("PrimordiaCreature"):Connect(function(m)
		rigs[m] = nil
	end)
	RunService.Stepped:Connect(function()
		local cam = workspace.CurrentCamera
		local cp = cam.CFrame.Position
		local t = os.clock()
		for model, rec in pairs(rigs) do
			local root = rec.root
			if root and root.Parent then
				if (root.Position - cp).Magnitude < 240 then
					local v = root.AssemblyLinearVelocity
					local moveF = math.clamp(Vector3.new(v.X, 0, v.Z).Magnitude / 8, 0.1, 1)
					for _, j in ipairs(rec.list) do
						local f = j.move and moveF or 1
						local spd = j.move and j.speed * (0.5 + moveF * 0.7) or j.speed
						local a = math.sin(t * spd + j.phase + rec.seed) * j.amp * f
						if j.axis == "X" then
							j.m.Transform = CFrame.Angles(a, 0, 0)
						elseif j.axis == "Y" then
							j.m.Transform = CFrame.Angles(0, a, 0)
						else
							j.m.Transform = CFrame.Angles(0, 0, a)
						end
					end
					-- A gentle breathing bob for the body.
					local rootJoint = rec.body and rec.body:FindFirstChild("Root")
					if rootJoint then
						rootJoint.Transform = CFrame.new(0, math.sin(t * 2 + rec.seed) * 0.08, 0) * CFrame.Angles(0, 0, math.sin(t * 1.3 + rec.seed) * 0.03)
					end
				end
			elseif not model.Parent then
				rigs[model] = nil
			end
		end
	end)
end

return Fx
