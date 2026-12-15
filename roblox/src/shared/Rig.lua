-- Primordia (Roblox) creature rigs: the invisible body the physics uses, sized from the creature's design.
-- The creature you see is built on each player's screen by client/Creature from the "Genome" attribute.
-- Players get a Humanoid so the default controls, camera and touch thumbstick work.
-- Computer creatures get no Humanoid; the server moves them with AlignPosition.
local CollectionService = game:GetService("CollectionService")
local Genome = require(script.Parent:WaitForChild("Genome"))

local Rig = {}
Rig.TAG = "PrimordiaCreature"

local function ghost(name, size, parent)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Transparency = 1
	p.CastShadow = false
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- Half size of a creature in studs, how high its middle sits above the ground, and the body as balls.
function Rig.measure(stage, gen, scale)
	local u = Genome.SCALE * (scale or 1)
	local L = Genome.layout(gen, stage)
	local R = Vector3.new(L.hz, L.hy, L.hx) * u
	local height = (L.cy - L.ground) * u
	-- The core that stands on the ground is narrow, so a long body doesn't snag on slopes.
	local core = math.clamp(R.X * 1.5, 1, 4)
	local size = Vector3.new(core, math.clamp(R.Y * 1.6, 1, 10), math.min(core * 1.2, R.Z * 1.6))
	local rootHalf = math.min(size.Y / 2, height - 0.2)
	size = Vector3.new(size.X, rootHalf * 2, size.Z)
	return { R = R, hip = height - rootHalf, rootHalf = rootHalf, size = size, balls = Genome.balls(gen, stage, scale) }
end

-- opts: scale (number), npc (bool), name (string). Returns the model and the result of Rig.measure.
function Rig.build(stage, gen, opts)
	opts = opts or {}
	local scale = opts.scale or 1
	local info = Rig.measure(stage, gen, scale)

	local model = Instance.new("Model")
	model.Name = opts.name or "Creature"

	local root = ghost("HumanoidRootPart", info.size, model)
	root.CanCollide = not opts.npc
	root.CanQuery = true
	if stage == "sea" then
		-- As heavy as water, so fish hold their depth instead of floating to the surface.
		root.CustomPhysicalProperties = PhysicalProperties.new(1, 0.3, 0.1)
	end
	model.PrimaryPart = root

	-- A Humanoid needs a head; the camera follows it.
	local head = ghost("Head", Vector3.new(1, 1, 1), model)
	head.Massless = true
	local joint = Instance.new("Motor6D")
	joint.Name = "Root"
	joint.Part0 = root
	joint.Part1 = head
	joint.Parent = head

	-- Solid balls along the body. They bump into trees, rocks and other creatures, not the ground.
	for _, b in ipairs(info.balls) do
		local ball = ghost("Shape", Vector3.one * b[2] * 1.85, model)
		ball.Shape = Enum.PartType.Ball
		ball.Massless = true
		ball.CanCollide = true
		ball.CollisionGroup = opts.npc and "WildBody" or "PlayerBody"
		ball.CFrame = root.CFrame * CFrame.new(b[1])
		local w = Instance.new("WeldConstraint")
		w.Part0, w.Part1 = root, ball
		w.Parent = ball
	end

	if opts.npc then
		local att = Instance.new("Attachment")
		att.Name = "Align"
		att.Parent = root
		local ap = Instance.new("AlignPosition")
		ap.Mode = Enum.PositionAlignmentMode.OneAttachment
		ap.Attachment0 = att
		ap.MaxForce = 1e7
		ap.MaxVelocity = 12
		ap.Responsiveness = 14
		ap.Parent = root
		local ao = Instance.new("AlignOrientation")
		ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
		ao.Attachment0 = att
		ao.MaxTorque = 1e7
		ao.Responsiveness = 6
		ao.Parent = root
	else
		local hum = Instance.new("Humanoid")
		hum.RigType = Enum.HumanoidRigType.R15
		hum.HipHeight = math.max(0, info.hip)
		hum.RequiresNeck = false
		hum.BreakJointsOnDeath = false
		hum.AutomaticScalingEnabled = false
		hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		hum.UseJumpPower = true
		hum.Parent = model
	end

	model:SetAttribute("Stage", stage)
	model:SetAttribute("Scale", scale)
	model:SetAttribute("Genome", type(opts.encoded) == "string" and opts.encoded or Genome.encode(gen))
	CollectionService:AddTag(model, Rig.TAG)
	return model, info
end

return Rig
