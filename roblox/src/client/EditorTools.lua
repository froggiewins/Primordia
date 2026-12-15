-- Primordia (Roblox) hands-on shaping in the editor: stretch and bend the body, pull the head or tail
-- to grow more spine, and drag parts anywhere on the skin. Same rules as the web version's editor.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Primordia")
local Genome = require(Shared:WaitForChild("Genome"))
local Catalog = require(Shared:WaitForChild("Catalog"))
local Creature = require(script.Parent:WaitForChild("Creature"))
local Models = require(script.Parent:WaitForChild("Models"))

local Tools = {}
local clamp = math.clamp

-- Set by the editor panel.
Tools.gen = nil -- the design being shaped
Tools.stage = "cell"
Tools.active = false
Tools.HEIGHT = 420
Tools.selected = nil -- { part = number } or { spine = number }
Tools.onSelect = function() end
Tools.onChange = function() end -- a finished change
Tools.onStart = function() end -- just before a change, for undo
Tools.canAfford = function()
	return true
end
Tools.orbit = function() end
Tools.zoom = function() end
Tools.say = function() end

local model, anchor, stand
local drag
local holder = Instance.new("Folder")
holder.Name = "PrimordiaHandles"

local function dot(name, color, size)
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Ball
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Size = Vector3.one * size
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Parent = holder
	return p
end
local head, tail = dot("Head", Color3.fromRGB(255, 216, 74), 0.75), dot("Tail", Color3.fromRGB(255, 216, 74), 0.75)
local mark = dot("Point", Color3.fromRGB(95, 224, 181), 0.45)
local base = dot("Stand", Color3.fromRGB(96, 108, 112), 1)
base.Shape = Enum.PartType.Cylinder
base.Material = Enum.Material.Slate
local glow = Instance.new("Highlight")
glow.FillColor = Color3.fromRGB(255, 230, 120)
glow.FillTransparency = 0.75
glow.OutlineColor = Color3.fromRGB(255, 216, 74)
glow.DepthMode = Enum.HighlightDepthMode.Occluded

local function info()
	local rec = model and Creature.of(model)
	return rec and rec.info
end

local function frame()
	local i = info()
	return i and stand and stand * i.offset, i and i.u
end

------------------------------------------------------------------ spine helpers (web: insertV, removeV, constrainChain, endFollow)
-- Points are counted from 1 here; parts remember theirs from 0.
local function insertPoint(i, v)
	table.insert(Tools.gen.spine, i, v)
	for _, p in ipairs(Tools.gen.parts) do
		if p.v >= i - 1 then
			p.v += 1
		end
	end
end

local function removePoint(i)
	table.remove(Tools.gen.spine, i)
	for _, p in ipairs(Tools.gen.parts) do
		if p.v > i - 1 then
			p.v -= 1
		elseif p.v == i - 1 then
			p.v = math.max(0, i - 2)
		end
	end
end

local function dist(a, b)
	return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
end

local function constrain(i)
	local S = Tools.gen.spine
	local function fix(a, b)
		local d = dist(a, b)
		d = d > 0 and d or 1
		local want = clamp(d, 0.4, 1.25)
		if want ~= d then
			a.x, a.y = b.x + (a.x - b.x) / d * want, b.y + (a.y - b.y) / d * want
		end
		a.y = clamp(a.y, a.r * 0.6, 7)
	end
	for k = i + 1, #S do
		fix(S[k], S[k - 1])
	end
	for k = i - 1, 1, -1 do
		fix(S[k], S[k + 1])
	end
end

local function pullEnd(which, P)
	local S = Tools.gen.spine
	local function ends()
		if which == "head" then
			return 1, 2
		end
		return #S, #S - 1
	end
	local e = ends()
	S[e].x = clamp(P.X, -12, 12)
	S[e].y = math.max(clamp(P.Y, 0.3, 7), S[e].r * 0.6)
	for _ = 1, 12 do
		local ei, qi = ends()
		local a, b = S[ei], S[qi]
		local d = dist(a, b)
		if d > 1.1 and #S < 14 then
			insertPoint(which == "head" and 2 or #S, { x = b.x + (a.x - b.x) / d * 0.9, y = b.y + (a.y - b.y) / d * 0.9, r = (a.r + b.r) / 2 })
		elseif d < 0.45 and #S > 2 then
			removePoint(qi)
		else
			break
		end
	end
	constrain((ends()))
end

local function nearestPoint(P)
	local best, bd = 1, 1e9
	for i, v in ipairs(Tools.gen.spine) do
		local d = math.sqrt((P.X - v.x) ^ 2 + (P.Y - v.y) ^ 2 + P.Z ^ 2) / v.r
		if d < bd then
			best, bd = i, d
		end
	end
	return best
end

------------------------------------------------------------------ showing the design
function Tools.refresh(detail)
	if model then
		Creature.preview(model, Genome.clone(Tools.gen), detail or "high", anchor, stand)
	end
end

function Tools.select(s)
	Tools.selected = s
	Tools.onSelect(s)
end

function Tools.show(on, char)
	Tools.active = on
	Models.budget = on and 0.025 or 0.005
	drag = nil
	if on then
		model = char
		local i = info()
		local L = i and i.layout or Genome.layout(Tools.gen, Tools.stage)
		anchor = Vector3.new(L.cx, L.cy, 0)
		-- A quiet place high above the world, with the web version's stone stand.
		local root = char.PrimaryPart
		local _, yaw = root.CFrame:ToOrientation()
		stand = CFrame.new(root.Position.X, Tools.HEIGHT, root.Position.Z) * CFrame.Angles(0, yaw, 0)
		local u = i and i.u or Genome.SCALE
		base.CFrame = stand * CFrame.new(0, -anchor.Y * u - 0.4, 0) * CFrame.Angles(0, 0, math.pi / 2)
		base.Size = Vector3.new(0.8, 16 * u, 16 * u)
		base.Transparency = Tools.stage == "cell" and 1 or 0
		holder.Parent = workspace
		Tools.refresh()
	else
		holder.Parent = nil
		glow.Parent = nil
		if model then
			Creature.preview(model, nil)
		end
		model, stand = nil, nil
	end
	Tools.select(nil)
end

-- The middle and half size of the creature in the world, for the camera.
function Tools.bounds()
	local F, u = frame()
	if not F then
		return nil
	end
	local L = Genome.layout(Tools.gen, Tools.stage)
	return F * (Vector3.new(L.cx, (L.cy + L.hy + math.max(L.ground, L.cy - L.hy - 1.5)) / 2, 0) * u), (math.max(L.len, (L.cy - L.ground + L.hy)) / 2 + 0.7) * u
end

function Tools.dragging()
	return drag ~= nil
end

------------------------------------------------------------------ pointer
local function rayAt(pos)
	return workspace.CurrentCamera:ScreenPointToRay(pos.X, pos.Y)
end

local function hitBall(ray, ball)
	local d = ball.Position - ray.Origin
	local along = d:Dot(ray.Direction.Unit)
	return along > 0 and (d - ray.Direction.Unit * along).Magnitude < ball.Size.X * 0.9
end

-- Where the pointer is on a sheet facing the camera through a web-space point.
local function onPlane(pos, P)
	local F, u = frame()
	if not F then
		return nil
	end
	local ray, n = rayAt(pos), workspace.CurrentCamera.CFrame.LookVector
	local at = F * (P * u)
	local k = n:Dot(ray.Direction)
	if math.abs(k) < 1e-4 then
		return nil
	end
	return F:PointToObjectSpace(ray.Origin + ray.Direction * ((at - ray.Origin):Dot(n) / k)) / u
end

local function pick(pos, bodyOnly)
	local i = info()
	if not i or not stand then
		return nil
	end
	local ray = rayAt(pos)
	return Creature.pick(i, stand, ray.Origin, ray.Direction, bodyOnly)
end

function Tools.press(pos, orbitOnly)
	if not Tools.active then
		return
	end
	local S = Tools.gen.spine
	drag = { kind = "orbit", last = pos, from = pos }
	if orbitOnly then
		return
	end
	if Tools.stage ~= "cell" then
		local ray = rayAt(pos)
		for _, h in ipairs({ { head, "head" }, { tail, "tail" } }) do
			if hitBall(ray, h[1]) then
				local e = h[2] == "head" and S[1] or S[#S]
				local P = onPlane(pos, Vector3.new(e.x, e.y, 0))
				drag = { kind = "end", which = h[2], last = pos, from = pos, grab = P and Vector3.new(e.x, e.y, 0) - P or Vector3.zero }
				Tools.select({ spine = h[2] == "head" and 1 or #S })
				return
			end
		end
	end
	local which, P = pick(pos)
	if which == nil then
		Tools.select(nil)
	elseif which > 0 and Tools.gen.parts[which] then
		Tools.select({ part = which })
		local p = Tools.gen.parts[which]
		drag = { kind = "part", i = which, last = pos, from = pos, single = not p.m and math.abs(p.o[3]) > 0.1 }
	elseif Tools.stage ~= "cell" then
		local i = nearestPoint(P)
		Tools.select({ spine = i })
		local v = S[i]
		local Q = onPlane(pos, Vector3.new(v.x, v.y, 0))
		drag = { kind = "point", i = i, last = pos, from = pos, grab = Q and Vector3.new(v.x, v.y, 0) - Q or Vector3.zero }
	end
end

function Tools.move(pos)
	if not drag then
		return
	end
	local delta = pos - drag.last
	drag.last = pos
	if drag.kind == "orbit" then
		Tools.orbit(delta.X, delta.Y)
		return
	end
	if not drag.moved then
		if (pos - drag.from).Magnitude < 6 then
			return
		end
		drag.moved = true
		Tools.onStart()
	end
	local S = Tools.gen.spine
	if drag.kind == "end" then
		local e = drag.which == "head" and S[1] or S[#S]
		local P = onPlane(pos, Vector3.new(e.x, e.y, 0))
		if P then
			pullEnd(drag.which, P + drag.grab)
			Tools.selected = { spine = drag.which == "head" and 1 or #S }
			drag.dirty = true
		end
	elseif drag.kind == "point" then
		local v = S[drag.i]
		local P = onPlane(pos, Vector3.new(v.x, v.y, 0))
		if P then
			P += drag.grab
			v.x, v.y = clamp(P.X, -12, 12), clamp(P.Y, v.r * 0.6, 7)
			constrain(drag.i)
			drag.dirty = true
		end
	elseif drag.kind == "part" then
		local which, P, N = pick(pos, true)
		local p = Tools.gen.parts[drag.i]
		if which == 0 and p then
			local i = nearestPoint(P)
			local v = S[i]
			p.v = i - 1
			p.o = { (P.X - v.x) / v.r, (P.Y - v.y) / v.r, P.Z / v.r }
			p.n = { N.X, N.Y, N.Z }
			local off = math.abs(P.Z) > 0.1 * v.r
			if not off then
				p.o[3], p.n[3] = 0, 0
			end
			local m = off and not drag.single
			if m and not p.m and not Tools.canAfford(Catalog.Parts[p.t].c, 1) then
				m = false
				Tools.say("Not enough DNA for one on each side.")
			end
			p.m = m
			drag.dirty = true
		end
	end
end

function Tools.release()
	local d = drag
	drag = nil
	if d and d.moved then
		Tools.refresh()
		Tools.onChange()
	end
end

-- The mouse wheel: bigger or smaller parts, thicker or thinner body, or zoom.
local lastWheel = 0
function Tools.wheel(pos, up)
	local which, P = pick(pos)
	if which == nil or (which == 0 and Tools.stage == "cell") then
		Tools.zoom(up)
		return
	end
	if os.clock() - lastWheel > 0.7 then
		Tools.onStart()
	end
	lastWheel = os.clock()
	if which > 0 then
		Tools.selected = { part = which }
		Tools.size(which, up and 1.1 or 1 / 1.1)
	else
		Tools.selected = { spine = nearestPoint(P) }
		Tools.thick(Tools.selected.spine, up and 1.08 or 1 / 1.08)
	end
	Tools.onSelect(Tools.selected)
	Tools.refresh()
	local mine = lastWheel
	task.delay(0.35, function()
		if lastWheel == mine and Tools.active then
			Tools.onChange()
		end
	end)
end

function Tools.size(i, k)
	local p = Tools.gen.parts[i]
	p.s = clamp((p.s or 1) * k, 0.5, 2.5)
end

function Tools.thick(i, k)
	local v = Tools.gen.spine[i]
	v.r = clamp(v.r * k, 0.2, 1.5)
	v.y = math.max(v.y, v.r * 0.6)
end

------------------------------------------------------------------ input
UserInputService.InputBegan:Connect(function(input, processed)
	if not Tools.active or processed then
		return
	end
	local t = input.UserInputType
	if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
		if not drag then
			Tools.press(Vector2.new(input.Position.X, input.Position.Y))
			if drag then
				drag.input = input
			end
		end
	elseif t == Enum.UserInputType.MouseButton2 then
		Tools.press(Vector2.new(input.Position.X, input.Position.Y), true)
		drag.input = input
	end
end)
UserInputService.InputChanged:Connect(function(input, processed)
	if not Tools.active then
		return
	end
	local pos = Vector2.new(input.Position.X, input.Position.Y)
	if input.UserInputType == Enum.UserInputType.MouseMovement or (drag and input == drag.input) then
		Tools.move(pos)
	elseif input.UserInputType == Enum.UserInputType.MouseWheel and not processed then
		Tools.wheel(pos, input.Position.Z > 0)
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if drag and (input == drag.input or input.UserInputType == Enum.UserInputType.MouseButton1) then
		Tools.release()
	end
end)

RunService.PreRender:Connect(function()
	if not Tools.active or not Tools.gen then
		return
	end
	if drag and drag.dirty then
		drag.dirty = false
		Tools.refresh("draft")
	end
	local F, u = frame()
	if not F then
		return
	end
	local S = Tools.gen.spine
	local body = Tools.stage ~= "cell"
	for _, h in ipairs({ { head, S[1], S[2], 1.05 }, { tail, S[#S], S[#S - 1], 1.5 } }) do
		h[1].Transparency = body and 0 or 1
		if body then
			local e, q = h[2], h[3]
			local d = math.max(dist(e, q), 0.01)
			local k = e.r * h[4] + 0.5
			h[1].Position = F * (Vector3.new(e.x + (e.x - q.x) / d * k, e.y + (e.y - q.y) / d * k, 0) * u)
		end
	end
	local sel = Tools.selected
	local v = sel and sel.spine and S[sel.spine]
	mark.Transparency = v and body and 0 or 1
	if v then
		mark.Position = F * (Vector3.new(v.x, v.y + v.r + 0.22, 0) * u)
	end
	-- Outline the picked part.
	local i = info()
	local want = sel and sel.part
	if i and (i.marked ~= want or i ~= Tools.markedInfo) then
		Tools.markedInfo = i
		i.marked = want
		local group = i.group
		if group then
			for _, c in ipairs(group:GetChildren()) do
				if c:IsA("BasePart") then
					c.Parent = i.folder
				end
			end
		else
			group = Instance.new("Model")
			group.Name = "Picked"
			group.Parent = i.folder
			i.group = group
		end
		if want then
			for _, it in ipairs(i.pieces) do
				if it.idx == want then
					it.part.Parent = group
				end
			end
			glow.Adornee = group
			glow.Parent = holder
		else
			glow.Adornee = nil
			glow.Parent = nil
		end
	end
end)

return Tools
