-- Primordia (Roblox) creature builder. Turns a list of part ids into a model.
-- Players get a Humanoid so the default controls, camera and touch thumbstick work.
-- Computer creatures get no Humanoid; the server moves them with AlignPosition.
local CollectionService = game:GetService("CollectionService")

local Parts = require(script.Parent.Parts)

local Rig = {}

Rig.BODY = {
	cell = Vector3.new(4, 4, 4),
	sea = Vector3.new(3, 3, 7),
	land = Vector3.new(4, 3.6, 7),
}
Rig.TAG = "PrimordiaCreature"

local ROTCYL = CFrame.Angles(0, 0, math.rad(90))
local WHITE = Color3.fromRGB(245, 240, 225)
local DARK = Color3.fromRGB(25, 20, 25)

function Rig.palette(body)
	local h, s, v = body:ToHSV()
	return {
		body = body,
		belly = body:Lerp(Color3.new(1, 1, 0.92), 0.45),
		accent = Color3.fromHSV((h + 0.07) % 1, math.clamp(s + 0.15, 0, 1), math.clamp(v * 0.62, 0, 1)),
		white = WHITE,
		dark = DARK,
	}
end

local function orientOf(spec, mirror)
	if spec.look then
		local l = spec.look
		if mirror then
			l = Vector3.new(-l.X, l.Y, l.Z)
		end
		local up = math.abs(l.Y) > 0.95 and Vector3.new(0, 0, 1) or Vector3.new(0, 1, 0)
		return CFrame.lookAt(Vector3.zero, l, up)
	end
	local r = spec.rot or Vector3.zero
	if mirror then
		r = Vector3.new(r.X, -r.Y, -r.Z)
	end
	return CFrame.fromEulerAnglesXYZ(math.rad(r.X), math.rad(r.Y), math.rad(r.Z))
end

local function mirrorV(v, mirror)
	if not v then
		return Vector3.zero
	end
	if mirror then
		return Vector3.new(-v.X, v.Y, v.Z)
	end
	return v
end

local function makePart(spec, size, colors)
	local shape = spec.shape or "Ell"
	local p
	if shape == "Ball" then
		p = Instance.new("Part")
		p.Shape = Enum.PartType.Ball
		local d = math.max(size.X, 0.1)
		size = Vector3.new(d, d, d)
	elseif shape == "Cyl" then
		p = Instance.new("Part")
		p.Shape = Enum.PartType.Cylinder
		size = Vector3.new(size.Y, size.X, size.Z)
	elseif shape == "Wedge" then
		p = Instance.new("WedgePart")
	else
		p = Instance.new("Part")
		if shape == "Ell" then
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = p
		end
	end
	p.Size = Vector3.new(math.max(size.X, 0.05), math.max(size.Y, 0.05), math.max(size.Z, 0.05))
	local c = spec.color
	if typeof(c) == "Color3" then
		p.Color = c
	else
		p.Color = colors[c or "body"] or colors.body
	end
	p.Material = spec.mat or Enum.Material.SmoothPlastic
	p.Transparency = spec.transp or 0
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Massless = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	return p, shape
end

-- opts: color (Color3), scale (number), npc (bool), name (string)
-- Returns the model and info {R = half size, hip = height of body bottom above ground, footDrop}.
function Rig.build(stage, partIds, opts)
	opts = opts or {}
	local scale = opts.scale or 1
	local colors = Rig.palette(opts.color or Color3.fromRGB(90, 190, 160))
	local bodySize = Rig.BODY[stage] * scale
	local R = bodySize / 2

	local model = Instance.new("Model")
	model.Name = opts.name or "Creature"

	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = bodySize * 0.92
	root.Transparency = 1
	root.CanCollide = not opts.npc
	root.CanTouch = false
	root.CanQuery = true
	root.TopSurface = Enum.SurfaceType.Smooth
	root.BottomSurface = Enum.SurfaceType.Smooth
	root.CFrame = CFrame.new()
	if stage == "sea" then
		-- As heavy as water, so fish hold their depth instead of floating to the surface.
		root.CustomPhysicalProperties = PhysicalProperties.new(1, 0.3, 0.1)
	end
	root.Parent = model
	model.PrimaryPart = root

	-- "Head" is the body itself, so the Humanoid is happy.
	local body = Instance.new("Part")
	body.Name = "Head"
	if stage == "cell" then
		body.Shape = Enum.PartType.Ball
	else
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = body
	end
	body.Size = bodySize
	body.Color = colors.body
	body.Material = stage == "cell" and Enum.Material.Glass or Enum.Material.SmoothPlastic
	body.Transparency = stage == "cell" and 0.15 or 0
	body.CanCollide = false
	body.CanTouch = false
	body.CanQuery = true
	body.Massless = true
	body.CFrame = CFrame.new()
	body.Parent = model
	local rootJoint = Instance.new("Motor6D")
	rootJoint.Name = "Root"
	rootJoint.Part0 = root
	rootJoint.Part1 = body
	rootJoint.Parent = body

	-- Lighter belly and, for cells, a nucleus.
	local bellySpec = { size = bodySize * 0.9, color = "belly" }
	local belly = makePart(bellySpec, bodySize * Vector3.new(0.94, 0.86, 0.95), colors)
	belly.CFrame = CFrame.new(0, -R.Y * 0.2, 0)
	belly.Parent = model
	local bw = Instance.new("WeldConstraint")
	bw.Part0 = body
	bw.Part1 = belly
	bw.Parent = belly
	if stage == "cell" then
		local nuc = makePart({ shape = "Ball", color = "accent" }, Vector3.new(1.4, 1.4, 1.4) * scale, colors)
		nuc.CFrame = CFrame.new(R.X * 0.15, R.Y * 0.2, R.Z * 0.25)
		nuc.Parent = model
		local nw = Instance.new("WeldConstraint")
		nw.Part0 = body
		nw.Part1 = nuc
		nw.Parent = nuc
		belly.Transparency = 0.35
	end

	local lowest = -R.Y
	local counts = {}
	local totals = {}
	for _, id in ipairs(partIds) do
		totals[id] = (totals[id] or 0) + 1
	end
	local motorIndex = 0

	local function addPiece(spec, mirror, copyPhase)
		local at = spec.at or Vector3.zero
		local pos = Vector3.new(at.X * R.X, at.Y * R.Y, at.Z * R.Z) + (spec.off or Vector3.zero) * scale
		pos = mirrorV(pos, mirror)
		local orient = orientOf(spec, mirror)
		local pivot = mirrorV(spec.pivot or Vector3.zero, mirror) * scale
		local size = (spec.size or Vector3.new(1, 1, 1)) * scale
		local part, shape = makePart(spec, size, colors)
		part.Name = "Piece"
		local rot = shape == "Cyl" and ROTCYL or CFrame.identity
		local c0 = CFrame.new(pos) * orient
		local logical = c0 * CFrame.new(-pivot)
		part.CFrame = logical * rot
		part.Parent = model

		local motor = Instance.new("Motor6D")
		motorIndex += 1
		motor.Name = "J" .. motorIndex
		motor.Part0 = body
		motor.Part1 = part
		motor.C0 = c0
		motor.C1 = (CFrame.new(-pivot) * rot):Inverse()
		if spec.swing then
			local sw = spec.swing
			local sign = 1
			if mirror and (sw.axis == "Y" or sw.axis == "Z") then
				sign = -1
			end
			motor:SetAttribute("SwingAxis", sw.axis or "X")
			motor:SetAttribute("SwingAmp", math.rad(sw.amp or 15) * sign)
			motor:SetAttribute("SwingSpeed", sw.speed or 3)
			motor:SetAttribute("SwingMode", sw.mode or "idle")
			motor:SetAttribute("SwingPhase", (sw.phase or 0) + copyPhase + ((mirror and sw.axis == "X") and math.pi or 0))
		end
		motor.Parent = part

		if spec.ground then
			local bottom = pos.Y - pivot.Y - size.Y / 2
			for _, ch in ipairs(spec.children or {}) do
				local cb = pos.Y - pivot.Y + (ch.off or Vector3.zero).Y * scale - (ch.size or Vector3.one).Y * scale / 2
				bottom = math.min(bottom, cb)
			end
			lowest = math.min(lowest, bottom)
		end

		for _, ch in ipairs(spec.children or {}) do
			local cpart, cshape = makePart(ch, (ch.size or Vector3.new(1, 1, 1)) * scale, colors)
			cpart.Name = "Piece"
			local crot = cshape == "Cyl" and ROTCYL or CFrame.identity
			cpart.CFrame = logical * CFrame.new(mirrorV(ch.off, mirror) * scale) * orientOf(ch, mirror) * crot
			cpart.Parent = model
			local w = Instance.new("WeldConstraint")
			w.Part0 = part
			w.Part1 = cpart
			w.Parent = cpart
		end
	end

	for _, id in ipairs(partIds) do
		local def = Parts.byId[id]
		if def and def.stages[stage] then
			counts[id] = (counts[id] or 0) + 1
			local k = counts[id]
			if k <= def.max then
				local ok, pieces = pcall(def.build, k, totals[id])
				if ok and pieces then
					for _, spec in ipairs(pieces) do
						addPiece(spec, false, 0)
						if spec.mirror then
							addPiece(spec, true, 0)
						end
					end
				else
					warn("Primordia: part", id, "failed to build", pieces)
				end
			end
		end
	end

	-- Height of the HumanoidRootPart's bottom above the ground.
	local footDrop = -lowest - R.Y -- how far legs reach below the body
	local hip
	if stage == "land" then
		hip = math.max(0.4 * scale, footDrop + R.Y - root.Size.Y / 2)
	else
		hip = 0.3 * scale + (R.Y - root.Size.Y / 2)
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
		ap.Responsiveness = 20
		ap.Parent = root
		local ao = Instance.new("AlignOrientation")
		ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
		ao.Attachment0 = att
		ao.MaxTorque = 1e7
		ao.Responsiveness = 10
		ao.Parent = root
	else
		local hum = Instance.new("Humanoid")
		hum.RigType = Enum.HumanoidRigType.R15
		hum.HipHeight = hip
		hum.RequiresNeck = false
		hum.BreakJointsOnDeath = false
		hum.AutomaticScalingEnabled = false
		hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		hum.UseJumpPower = true
		hum.Parent = model
	end

	CollectionService:AddTag(model, Rig.TAG)
	model:SetAttribute("Stage", stage)
	return model, { R = R, hip = hip, footDrop = math.max(footDrop, 0), rootHalf = root.Size.Y / 2 }
end

return Rig
