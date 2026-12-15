-- Primordia (Roblox) the editor's workshop: the stone stand, the camera, dragging parts on and off the
-- creature, bending and stretching the body, and the ten tools. Same rules as the web version's editor.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local AssetService = game:GetService("AssetService")

local Shared = ReplicatedStorage:WaitForChild("Primordia")
local Genome = require(Shared:WaitForChild("Genome"))
local Catalog = require(Shared:WaitForChild("Catalog"))
local Creature = require(script.Parent:WaitForChild("Creature"))
local Models = require(script.Parent:WaitForChild("Models"))
local Body = require(script.Parent:WaitForChild("Body"))

local Tools = {}
local PARTS = Catalog.Parts
local clamp, exp = math.clamp, math.exp
local TAU = math.pi * 2
local TURN = CFrame.Angles(0, math.pi / 2, 0)

Tools.LIST = {
	{ "stretch", "↕️", "Stretch", "Drag a part up or down to make it longer or shorter, sideways to make it thicker or thinner." },
	{ "tilt", "📐", "Tilt", "Drag a part and it leans toward your pointer." },
	{ "paint", "🎨", "Paint", "Click a part to colour just that part, or click the body to recolour the body." },
	{ "pick", "💧", "Eyedropper", "Click anything on your creature to copy its colour into the paint tool." },
	{ "dup", "📑", "Duplicate", "Press on a part and drag to place a copy with the same size, shape and colour. Costs the part’s DNA." },
	{ "erase", "🧽", "Eraser", "Click a part to remove it and get its DNA back." },
	{ "smooth", "", "Smooth", "Rub along the body to even out bends, lumps and pinches." },
	{ "sym", "🦋", "Symmetry" },
	{ "skin", "🐍", "Skin texture" },
	{ "xray", "🦴", "X-ray" },
}

-- The design being shaped, and the state of the tools.
Tools.gen, Tools.stage, Tools.active = nil, "cell", false
Tools.tool, Tools.sym, Tools.xray, Tools.walking, Tools.paint = nil, true, false, false, "#b04a3a"
Tools.held = 0 -- DNA tied up in the part being carried

-- Filled in by the editor's panels.
Tools.say = function(_) end
Tools.pushUndo = function() end
Tools.live = function() end -- something changed while dragging
Tools.changed = function() end -- a change is finished
Tools.redraw = function() end -- the tool buttons changed
Tools.dna = function()
	return 0
end
Tools.icon = function(_, _) end -- the part's icon at the pointer, or nil
Tools.overUi = function(_)
	return false
end
Tools.sound = function(_) end

local model, stand, drag
local u = Genome.SCALE
local holder = Instance.new("Folder")
holder.Name = "PrimordiaWorkshop"

local function plain(props)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	for k, v in pairs(props) do
		p[k] = v
	end
	p.Parent = holder
	return p
end

------------------------------------------------------------------ the workshop
-- A plain room in the web version's background color, with a round stone and its grid.
local ROOM = 320
local walls = {}
for _, n in ipairs({ Vector3.xAxis, -Vector3.xAxis, Vector3.yAxis, -Vector3.yAxis, Vector3.zAxis, -Vector3.zAxis }) do
	walls[#walls + 1] = { n, plain({ Name = "Wall", Material = Enum.Material.Neon }) }
end
local base = plain({ Name = "Stone", Shape = Enum.PartType.Cylinder, Material = Enum.Material.Cobblestone, Color = Color3.fromHex("#2c3335") })

-- A small mesh of our own; nil where the game can't make meshes.
local function shape(count, fill)
	local ok, p = pcall(function()
		local em = Models.compact(count, fill)
		Models.keep[#Models.keep + 1] = em
		return AssetService:CreateMeshPartAsync(Content.fromObject(em))
	end)
	return ok and p or nil
end

local grid -- 12 spokes and 6 rings on the stone
local function drawGrid()
	grid = shape(600, function(em)
		local up = em:AddNormal(Vector3.yAxis)
		local function strip(a, b, w)
			local s = (b - a).Unit:Cross(Vector3.yAxis) * w
			local q = { em:AddVertex(a + s), em:AddVertex(b + s), em:AddVertex(b - s), em:AddVertex(a - s) }
			for _, t in ipairs({ { 1, 3, 2 }, { 1, 4, 3 } }) do
				em:SetFaceNormals(em:AddTriangle(q[t[1]], q[t[2]], q[t[3]]), { up, up, up })
			end
		end
		local function at(a, r)
			return Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		end
		for k = 1, 12 do
			strip(Vector3.zero, at(k / 12 * TAU, 7), 0.008)
		end
		for r = 1, 6 do
			for k = 0, 47 do
				strip(at(k / 48 * TAU, r * 7 / 6), at((k + 1) / 48 * TAU, r * 7 / 6), 0.008)
			end
		end
	end)
	if grid then
		Models.dress(grid)
		grid.Name, grid.Material, grid.Color, grid.Transparency, grid.DoubleSided, grid.CastShadow = "Grid", Enum.Material.Neon, Color3.fromHex("#3f6f70"), 0.45, true, false
	end
end

local handles = {}
local function handle()
	-- The yellow ◆ at each end of the spine.
	local p = shape(8, function(em)
			local X, Y, Z = Vector3.xAxis, Vector3.yAxis, Vector3.zAxis
			for _, sx in ipairs({ X, -X }) do
				for _, sy in ipairs({ Y, -Y }) do
					for _, sz in ipairs({ Z, -Z }) do
						local a, b, c = sx, sy, sz
						if (b - a):Cross(c - a):Dot(a + b + c) < 0 then
							b, c = c, b
						end
						local f = em:AddTriangle(em:AddVertex(a), em:AddVertex(b), em:AddVertex(c))
						local n = em:AddNormal((sx + sy + sz).Unit)
						em:SetFaceNormals(f, { n, n, n })
					end
				end
			end
	end)
	if not p then
		p = Instance.new("Part")
		p.Shape = Enum.PartType.Ball
	end
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Color = Color3.fromHex("#ffd84a")
	p.Material = Enum.Material.SmoothPlastic
	p.Name = "Handle"
	p.Parent = holder
	return p
end

local function info()
	local rec = model and Creature.of(model)
	return rec and rec.info
end

local function frame()
	return stand and stand * TURN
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
	S[e].x = clamp(P.X, -9, 9)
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

local function smoothAt(P)
	local S = Tools.gen.spine
	local c, n = nearestPoint(P), #S
	for i = c - 1, c + 1 do
		local v = S[i]
		if v then
			local a, b, k = S[math.max(1, i - 1)], S[math.min(n, i + 1)], i == c and 0.1 or 0.04
			if i > 1 and i < n then
				v.y += ((a.y + b.y) / 2 - v.y) * k
				v.x += ((a.x + b.x) / 2 - v.x) * k
				v.r += ((a.r + b.r) / 2 - v.r) * k
			else
				local q = i > 1 and a or b
				v.r += (q.r * 0.85 - v.r) * k * 0.5
			end
			v.y = math.max(v.y, v.r * 0.6)
		end
	end
end

------------------------------------------------------------------ showing the design
function Tools.refresh(detail)
	if model then
		Creature.preview(model, Genome.clone(Tools.gen), detail or "high", Vector3.zero, stand, Tools.xray, Tools.walking)
	end
end

local cam = { yaw = 0, pitch = 0.3, dist = 10, tx = 0, ty = 1 }
local view

function Tools.show(on, char)
	Tools.active = on
	Models.budget = on and 0.025 or 0.005
	drag = nil
	Tools.held = 0
	Tools.clearGhosts()
	if on then
		model = char
		local cell = Tools.stage == "cell"
		Tools.tool, Tools.sym, Tools.xray, Tools.walking = nil, true, false, false
		u = Genome.SCALE * (char:GetAttribute("Scale") or 1)
		stand = CFrame.new(char.PrimaryPart.Position.X, 1500, char.PrimaryPart.Position.Z)
		cam = cell and { yaw = 0, pitch = 1.05, dist = 5.5, tx = 0, ty = 0 } or { yaw = 0.45, pitch = 0.3, dist = 10, tx = 0, ty = 1.3 }
		view = nil
		local color = cell and Color3.fromRGB(38, 65, 70) or Tools.stage == "sea" and Color3.fromRGB(39, 64, 72) or Color3.fromRGB(51, 62, 66) -- shown as #0a3a4a, #0c3c52 and #1a3440
		for _, w in ipairs(walls) do
			w[2].Color = color
			w[2].Size = Vector3.new(ROOM * 2, 1, ROOM * 2)
			w[2].CFrame = CFrame.new(stand.Position + w[1] * ROOM) * Body.alignUp(w[1])
		end
		base.Size = Vector3.new(0.4, 14, 14) * u
		base.CFrame = stand * CFrame.new(0, -0.2 * u, 0) * CFrame.Angles(0, 0, math.pi / 2)
		base.Transparency = cell and 1 or 0
		if not grid then
			drawGrid()
		end
		if grid then
			grid.Size = Vector3.new(14, 0.001, 14) * u
			grid.CFrame = stand * CFrame.new(0, 0.02 * u, 0)
			grid.Parent = not cell and holder or nil
		end
		if not handles.head then
			handles.head, handles.tail = handle(), handle()
		end
		holder.Parent = workspace
		Tools.refresh()
	else
		holder.Parent = nil
		if model then
			Creature.preview(model, nil)
		end
		model, stand = nil, nil
	end
end

------------------------------------------------------------------ camera
function Tools.orbit(dx, dy)
	cam.yaw -= dx * 0.01
	cam.pitch = clamp(cam.pitch + dy * 0.01, -0.2, 1.5)
end

-- want: how far to slide the view (pixels) and step back, so the creature sits between the panels.
function Tools.camera(dt, want, height)
	local F = frame()
	if not F or not Tools.gen then
		return
	end
	local c, S = workspace.CurrentCamera, Tools.gen.spine
	local cx, cy = 0, 0
	if Tools.stage ~= "cell" then
		local x0, x1, y = 1e9, -1e9, 0
		for _, v in ipairs(S) do
			x0, x1, y = math.min(x0, v.x), math.max(x1, v.x), y + v.y
		end
		cx, cy = (x0 + x1) / 2, y / #S * 0.6 + 0.3
	end
	local k = 1 - exp(-dt * 6)
	cam.tx += (cx - cam.tx) * k
	cam.ty += (cy - cam.ty) * k
	view = view or want
	view = view:Lerp(want, 1 - exp(-dt * 12))
	local ds = cam.dist * view.Z
	c.FieldOfView = 55
	local px = 2 * math.tan(math.rad(27.5)) * ds / height * u
	local at = Vector3.new(cam.tx, cam.ty, 0)
	local from = at + Vector3.new(math.cos(cam.pitch) * math.sin(cam.yaw), math.sin(cam.pitch), math.cos(cam.pitch) * math.cos(cam.yaw)) * ds
	c.CFrame = CFrame.lookAt(F * (from * u), F * (at * u)) * CFrame.new(view.X * px, -view.Y * px, 0)
	c.Focus = CFrame.new(F * (at * u))
end

------------------------------------------------------------------ green see-through copies of the part being carried
local ghosts = {}
local ghostRec

function Tools.clearGhosts()
	for _, g in ipairs(ghosts) do
		for _, q in ipairs(g) do
			q.part:Destroy()
		end
	end
	ghosts, ghostRec = {}, nil
end

-- The pieces of one part: { part, size, place } for a part standing on the skin with +Y outwards.
local function pieces(t, mir)
	local d, out = PARTS[t], {}
	local function add(name, cf, size)
		size = size or Vector3.one
		for _, it in ipairs(Models.get(name, nil, mir)) do
			for _, c in ipairs(it.part:GetChildren()) do
				if c:IsA("SurfaceAppearance") then
					c:Destroy()
				end
			end
			if it.part:IsA("MeshPart") then
				it.part.TextureContent = Content.none
			end
			it.part.Material = Enum.Material.Neon
			it.part.Color = Color3.fromHex("#7fffd0")
			it.part.Transparency = 0.45
			it.part.Reflectance = 0
			it.part.CastShadow = false
			out[#out + 1] = { part = it.part, size = it.size * size, at = (cf or CFrame.identity) * CFrame.new(it.center * size) }
		end
	end
	local q = d.leg or d.arm
	if q then
		local th = 0.13 * q.th
		if q.tent then
			for k = 0, 4 do
				add("tentseg", CFrame.new(0, k * 0.24, 0), Vector3.new(th * (1 - k * 0.14), 0.26, th * (1 - k * 0.14)))
			end
		else
			add(q.seg or "limb", nil, Vector3.new(th, 0.8, th))
			add(q.foot or q.hand, CFrame.new(0, 0.8, 0))
		end
	elseif Models.Index.Models[t .. "_up"] then
		add(t .. "_up")
		add(t .. "_lo")
	elseif t == "c_flagella" then
		for k = 0, 7 do
			add("limb", CFrame.new(0, k * 0.22, 0), Vector3.new(0.05 * (1 - k * 0.08), 0.24, 0.05 * (1 - k * 0.08)))
		end
	elseif t == "c_cilia" then
		for k = -3, 3 do
			add("limb", CFrame.Angles(0, 0, k * 0.32), Vector3.new(0.025, 0.38, 0.025))
		end
	elseif t == "c_filter" then
		for k = -2, 2 do
			add("frond", CFrame.Angles(0, 0, k * 0.3))
		end
	elseif t == "c_jaw" then
		add("mandible", CFrame.new(-0.15, 0, 0))
		add("mandible", CFrame.new(0.15, 0, 0) * CFrame.Angles(0, math.pi, 0))
	else
		local name, k = t, 1
		if t == "c_eye" then
			name, k = "eye", 1.15
		elseif t == "c_spike" then
			name, k = "spike", 1.3
		elseif d.model then
			name, k = d.model, d.k or 1
		end
		add(name, nil, name == "limb" and Vector3.new(0.14, 1, 0.14) or Vector3.one * k)
	end
	return out
end

local function makeGhosts(t)
	Tools.clearGhosts()
	for i, mir in ipairs({ false, true }) do
		ghosts[i] = pieces(t, mir)
	end
end

------------------------------------------------------------------ pointer
local function rayAt(pos)
	return workspace.CurrentCamera:ScreenPointToRay(pos.X, pos.Y)
end

local function hitHandle(ray, part)
	local d = part.Position - ray.Origin
	local along = d:Dot(ray.Direction.Unit)
	return along > 0 and (d - ray.Direction.Unit * along).Magnitude < 0.34 * u
end

-- Where the pointer is on a sheet facing the camera through a web-space point.
local function onPlane(pos, P)
	local F = frame()
	local ray, n = rayAt(pos), workspace.CurrentCamera.CFrame.LookVector
	local at = F * (P * u)
	local k = n:Dot(ray.Direction)
	if math.abs(k) < 1e-4 then
		return nil
	end
	return F:PointToObjectSpace(ray.Origin + ray.Direction * ((at - ray.Origin):Dot(n) / k)) / u
end

-- What is under the pointer: the part's number (0 for the body), the point, the skin's direction,
-- the piece that was hit and the nearest corner of the body's mesh.
local function pick(pos, bodyOnly)
	local i = info()
	if not i or not stand then
		return nil
	end
	local ray = rayAt(pos)
	return Creature.pick(i, stand, ray.Origin, ray.Direction, bodyOnly)
end

-- A part record for a spot on the skin (web: hitToPart).
local function partAt(P, N, t)
	local i = nearestPoint(P)
	local v = Tools.gen.spine[i]
	local off = math.abs(P.Z) > 0.1 * v.r
	local rec = { t = t, v = i - 1, o = { (P.X - v.x) / v.r, (P.Y - v.y) / v.r, P.Z / v.r }, n = { N.X, N.Y, N.Z }, m = off and Tools.sym, s = 1 }
	if not off then
		rec.o[3], rec.n[3] = 0, 0
	end
	return rec
end

local function updateGhosts(pos)
	Tools.icon(drag.t, pos)
	ghostRec = nil
	local which, P, N
	if not Tools.overUi(pos) then
		which, P, N = pick(pos, true)
	end
	if which == 0 then
		local rec = partAt(P, N, drag.t)
		local src = drag.part or drag.proto
		if src then
			for _, k in ipairs({ "s", "sl", "sw", "tx", "tz", "col" }) do
				rec[k] = src[k] or rec[k]
			end
		end
		rec.rot = drag.rot ~= 0 and drag.rot or nil
		ghostRec = rec
	end
	local F = frame()
	for i, g in ipairs(ghosts) do
		local on = ghostRec and (i == 1 or ghostRec.m)
		if on then
			local sg = i == 1 and 1 or -1
			local at, n = Genome.pose(Tools.gen, ghostRec, sg)
			local w, l = (ghostRec.s or 1) * (ghostRec.sw or 1), (ghostRec.s or 1) * (ghostRec.sl or 1)
			local sc = Vector3.new(w, l, w) * u
			local cf = F * CFrame.new(at * u) * Body.partRot(ghostRec, n, sg)
			for _, q in ipairs(g) do
				q.part.Size = q.size * sc
				q.part.CFrame = cf * CFrame.new(q.at.Position * sc) * q.at.Rotation
			end
		end
		for _, q in ipairs(g) do
			q.part.Parent = on and holder or nil
		end
	end
end

local function carry(kind, t, pos, rot, extra)
	drag = { kind = kind, t = t, rot = rot or 0, last = pos }
	for k, v in pairs(extra or {}) do
		drag[k] = v
	end
	makeGhosts(t)
	updateGhosts(pos)
end

-- A part taken from its card.
function Tools.beginNew(t, pos, input)
	if drag then
		return
	end
	carry("new", t, pos)
	drag.input = input
end

local function limb(p)
	return PARTS[p.t].leg or PARTS[p.t].arm
end

-- True when the active tool used the press.
local function toolDown(pos, which, P, it, vert)
	local k, gen = Tools.tool, Tools.gen
	if not k or k == "skin" then
		return false
	end
	local p = which > 0 and gen.parts[which]
	drag = { kind = "none" }
	if k == "smooth" then
		Tools.pushUndo()
		drag = { kind = "smooth" }
		smoothAt(P)
		drag.dirty = true
	elseif k == "paint" then
		Tools.pushUndo()
		if p then
			p.col = Tools.paint
		else
			gen.color = Tools.paint
		end
		Tools.refresh()
		Tools.changed()
		Tools.sound("paint")
	elseif k == "pick" then
		local c = gen.color
		local i = info()
		if p then
			c = p.col or "#" .. it.part.Color:ToHex()
		elseif i.mesh.col then
			c = "#" .. i.mesh.col[vert]:ToHex()
		end
		Tools.paint, Tools.tool = c, "paint"
		Tools.redraw()
		Tools.sound("paint")
	elseif not p then
		drag = { kind = "orbit", last = pos }
	elseif k == "erase" then
		Tools.pushUndo()
		table.remove(gen.parts, which)
		Tools.refresh()
		Tools.changed()
		Tools.say(PARTS[p.t].n .. " removed (+" .. PARTS[p.t].c * Genome.count(p) .. " DNA)")
		Tools.sound("remove")
	elseif k == "dup" then
		carry("new", p.t, pos, p.rot, { proto = p })
	elseif k == "tilt" and limb(p) then
		Tools.say("Legs and arms pose themselves, so they cannot be tilted.")
	else
		Tools.pushUndo()
		drag = { kind = k, i = which, sg = it.sg or 1, at = P, last = pos }
	end
	return true
end

function Tools.press(pos, orbitOnly)
	local S = Tools.gen.spine
	drag = { kind = "orbit", last = pos }
	if orbitOnly then
		return
	end
	if Tools.stage ~= "cell" then
		local ray = rayAt(pos)
		for end_, h in pairs(handles) do
			if hitHandle(ray, h) then
				Tools.pushUndo()
				drag = { kind = "end", which = end_, last = pos }
				return
			end
		end
	end
	local which, P, _, it, vert = pick(pos)
	if which == nil or toolDown(pos, which, P, it, vert) then
		return
	end
	if which > 0 then
		Tools.pushUndo()
		local p = table.remove(Tools.gen.parts, which)
		Tools.held = PARTS[p.t].c * Genome.count(p)
		Tools.refresh("draft")
		carry("move", p.t, pos, p.rot, { part = p })
		Tools.live()
		Tools.sound("take")
	elseif Tools.stage ~= "cell" then
		Tools.pushUndo()
		local i = nearestPoint(P)
		local v = S[i]
		local Q = onPlane(pos, Vector3.new(v.x, v.y, 0))
		drag = { kind = "point", i = i, last = pos, from = pos, grab = Q and Vector3.new(v.x, v.y, 0) - Q or Vector3.zero }
	end
end

function Tools.move(pos)
	if not drag then
		return
	end
	local d = drag
	local delta = pos - (d.last or pos)
	d.last = pos
	local S, kind = Tools.gen.spine, d.kind
	if kind == "orbit" then
		Tools.orbit(delta.X, delta.Y)
	elseif kind == "new" or kind == "move" then
		updateGhosts(pos)
	elseif kind == "end" then
		local e = d.which == "head" and S[1] or S[#S]
		local P = onPlane(pos, Vector3.new(e.x, e.y, 0))
		if P then
			pullEnd(d.which, P)
			d.dirty = true
		end
	elseif kind == "point" then
		if not d.moved and (pos - d.from).Magnitude < 4 then
			return
		end
		d.moved = true
		local v = S[d.i]
		local P = onPlane(pos, Vector3.new(v.x, v.y, 0))
		if P then
			P += d.grab
			v.x, v.y = clamp(P.X, -9, 9), clamp(P.Y, v.r * 0.6, 7)
			constrain(d.i)
			d.dirty = true
		end
	elseif kind == "smooth" then
		local which, P = pick(pos, true)
		if which == 0 then
			smoothAt(P)
			d.dirty = true
		end
	elseif kind == "stretch" then
		local p = Tools.gen.parts[d.i]
		p.sl = clamp((p.sl or 1) * exp(-delta.Y * 0.008), 0.35, 3)
		p.sw = clamp((p.sw or 1) * exp(delta.X * 0.008), 0.35, 2.5)
		Tools.say(string.format("%s: length %d%% · width %d%%%s", PARTS[p.t].n, math.round(p.sl * 100), math.round(p.sw * 100), PARTS[p.t].leg and " (leg length follows the body height)" or ""))
		d.dirty = true
	elseif kind == "tilt" then
		local p = Tools.gen.parts[d.i]
		local at, n = Genome.pose(Tools.gen, p, d.sg)
		local P = onPlane(pos, d.at)
		local v = P and P - at
		if not v or v.Magnitude < 0.1 then
			return
		end
		v = Body.alignUp(n):VectorToObjectSpace(v.Unit)
		v = Vector3.new(v.X, math.max(v.Y, 0.3), v.Z).Unit
		p.tz = -math.asin(clamp(v.X, -1, 1))
		p.tx = math.atan2(v.Z, v.Y) * d.sg
		if math.sqrt(p.tx ^ 2 + p.tz ^ 2) < 0.07 then
			p.tx, p.tz = nil, nil
		end
		Tools.say(string.format("%s tilted %d°", PARTS[p.t].n, math.round(math.deg(math.acos(clamp(v.Y, -1, 1))))))
		d.dirty = true
	end
end

function Tools.release(pos)
	local d = drag
	if not d then
		return
	end
	if d.kind == "new" or d.kind == "move" then
		if pos then
			updateGhosts(pos)
		end
		local gen, rec, cost = Tools.gen, ghostRec, PARTS[d.t].c
		local cap = Genome.CAP[Tools.stage]
		local old = d.part and Genome.count(d.part) or 0
		Tools.held = 0
		if rec then
			local n = Genome.count(rec)
			if Genome.complexity(gen) + n > cap then
				Tools.say(d.part and "Not enough DNA/complexity there — part refunded" or "Too complex! Remove something first.")
			elseif Tools.dna() < cost * n then
				Tools.say(d.part and "Not enough DNA/complexity there — part refunded" or "Not enough DNA (" .. cost * n .. " needed)")
			else
				if not d.part then
					Tools.pushUndo()
				end
				gen.parts[#gen.parts + 1] = rec
				Tools.say(nil)
				Tools.sound("place")
				if PARTS[rec.t].mouth or PARTS[rec.t].arm then
					Creature.bite(model)
				end
			end
		elseif d.part then
			Tools.say("Part removed (+" .. cost * old .. " DNA)")
			Tools.sound("remove")
		end
		drag = nil
		Tools.clearGhosts()
		Tools.icon(nil)
		Tools.refresh()
		Tools.changed()
		return
	end
	drag = nil
	if d.kind ~= "orbit" and d.kind ~= "none" and (d.kind ~= "point" or d.moved) then
		Tools.refresh()
		Tools.changed()
	end
end

------------------------------------------------------------------ wheel and spinning
local lastWheel, settle = 0, 0
local function soon() -- several quick steps count as one change
	if os.clock() - lastWheel > 0.7 then
		Tools.pushUndo()
	end
	lastWheel = os.clock()
	settle += 1
	local mine = settle
	Tools.refresh("draft")
	Tools.live()
	task.delay(0.35, function()
		if settle == mine and Tools.active and not drag then
			Tools.refresh()
			Tools.changed()
		end
	end)
end

local lastSpin, lastPart = 0, nil
function Tools.spin(dir)
	local step = dir * math.pi / 12
	if drag and (drag.kind == "new" or drag.kind == "move") then
		if limb(drag) then
			Tools.say("Legs and arms pose themselves, so they cannot be spun.")
			return
		end
		drag.rot += step
		updateGhosts(drag.last)
		return
	end
	local m = UserInputService:GetMouseLocation() - game:GetService("GuiService"):GetGuiInset()
	local which = pick(m)
	if not which or which == 0 then
		which = os.clock() - lastSpin < 1.5 and Tools.gen.parts[lastPart or 0] and lastPart or nil
	end
	if not which then
		Tools.say("Point at a part (or drag one) and press Q / R, or Shift+scroll on it, to rotate it.")
		return
	end
	local p = Tools.gen.parts[which]
	if limb(p) then
		Tools.say("Legs and arms pose themselves, so they cannot be spun.")
		return
	end
	lastPart, lastSpin = which, os.clock()
	if os.clock() - lastWheel > 0.7 then
		Tools.pushUndo()
		lastWheel = os.clock()
	end
	local r = ((p.rot or 0) + step) % TAU
	p.rot = r > 1e-4 and r < TAU - 1e-4 and r or nil
	Tools.say(PARTS[p.t].n .. " rotated to " .. math.round(math.deg(p.rot or 0)) .. "°")
	soon()
end

function Tools.wheel(pos, up, shift)
	local which, P = pick(pos)
	if shift and (drag or (which and which > 0)) then
		Tools.spin(up and 1 or -1)
	elseif which and which > 0 then
		local p = Tools.gen.parts[which]
		local before = p.s or 1
		if os.clock() - lastWheel > 0.7 then
			Tools.pushUndo()
			lastWheel = os.clock()
		end
		p.s = clamp(before * (up and 1.1 or 1 / 1.1), 0.5, 2.5)
		soon()
	elseif which == 0 and Tools.stage ~= "cell" then
		if os.clock() - lastWheel > 0.7 then
			Tools.pushUndo()
			lastWheel = os.clock()
		end
		local v = Tools.gen.spine[nearestPoint(P)]
		v.r = clamp(v.r * (up and 1.08 or 1 / 1.08), 0.2, 1.5)
		v.y = math.max(v.y, v.r * 0.6)
		soon()
	else
		cam.dist = clamp(cam.dist * (up and 1 / 1.1 or 1.1), 3, 25)
	end
end

------------------------------------------------------------------ input
local function at(input)
	return Vector2.new(input.Position.X, input.Position.Y)
end

UserInputService.InputBegan:Connect(function(input, processed)
	if not Tools.active or processed or drag then
		return
	end
	local t = input.UserInputType
	if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch or t == Enum.UserInputType.MouseButton2 then
		if not Tools.overUi(at(input)) then
			Tools.press(at(input), t == Enum.UserInputType.MouseButton2)
			if drag then
				drag.input = input
			end
		end
	end
end)
UserInputService.InputChanged:Connect(function(input, processed)
	if not Tools.active then
		return
	end
	local t = input.UserInputType
	if t == Enum.UserInputType.MouseMovement or (drag and input == drag.input) then
		Tools.move(at(input))
	elseif t == Enum.UserInputType.MouseWheel and not processed and not Tools.overUi(at(input)) then
		Tools.wheel(at(input), input.Position.Z > 0, UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.RightShift))
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if Tools.active and drag and (input == drag.input or input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.MouseButton2) then
		Tools.release(at(input))
	end
end)

function Tools.dragging()
	return drag ~= nil
end

RunService.PreRender:Connect(function()
	if not Tools.active or not Tools.gen or not stand then
		return
	end
	if drag and drag.dirty then
		drag.dirty = false
		Tools.refresh("draft")
		Tools.live()
	end
	local F, S = frame(), Tools.gen.spine
	local body = Tools.stage ~= "cell"
	for end_, h in pairs(handles) do
		h.Transparency = body and 0 or 1
		if body then
			local e, q, k = S[1], S[2], 1.05
			if end_ == "tail" then
				e, q, k = S[#S], S[#S - 1], 1.5
			end
			local d = math.max(dist(e, q), 0.01)
			k = e.r * k + 0.45
			h.Size = Vector3.one * 0.44 * u
			h.CFrame = F * CFrame.new(Vector3.new(e.x + (e.x - q.x) / d * k, e.y + (e.y - q.y) / d * k, 0) * u) * CFrame.Angles(0, os.clock() * 2, 0)
		end
	end
end)

return Tools
