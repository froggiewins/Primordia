--!native
-- Primordia (Roblox) creatures: builds each creature's skin and parts on this screen from its design,
-- and moves its legs, arms, jaws, wings and swimming wave. Ported from the web version.
-- Shapes are worked out in the web version's axes (front +X, up +Y, side Z) and turned to face -Z.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Primordia")
local Genome = require(Shared:WaitForChild("Genome"))
local Catalog = require(Shared:WaitForChild("Catalog"))
local Models = require(script.Parent:WaitForChild("Models"))
local Body = require(script.Parent:WaitForChild("Body"))

local Creature = {}
local PARTS = Catalog.Parts
local DOWN, FWD = -Vector3.yAxis, Vector3.xAxis
local clamp, sin, cos, sqrt, abs = math.clamp, math.sin, math.cos, math.sqrt, math.abs
local shade, alignUp = Models.shade, Body.alignUp
local TURN = CFrame.Angles(0, math.pi / 2, 0)

local folder = Instance.new("Folder")
folder.Name = "PrimordiaBodies"
folder.Parent = workspace

------------------------------------------------------------------ building a whole creature
-- gen: the design, stage: cell/sea/land, u: studs per web unit, detail: high/mid/draft
-- soft: how much to blur the skin pattern (1, 2 or 4)
function Creature.build(gen, stage, u, detail, soft, xray)
	local cell, swim = stage == "cell", stage == "sea"
	local L = Genome.layout(gen, stage)
	local dir = Instance.new("Folder")
	local info = {
		gen = gen, stage = stage, u = u, layout = L, folder = dir, seed = math.random() * 10,
		offset = TURN * CFrame.new(Vector3.new(-L.cx, -L.cy, 0) * u), gy = swim and -1e9 or L.ground + 0.35,
		pieces = {}, statics = {}, objs = {}, legs = {}, arms = {},
	}

	local A, B = Color3.fromHex(gen.color), Color3.fromHex(gen.color2)
	local function tints(p)
		if p.col then
			local c = Color3.fromHex(p.col)
			return { body = c, pattern = shade(c, 0.25), paint = c, leaf = c, skin = gen.skin }
		end
		local own = PARTS[p.t].tint
		if own then
			local c = Color3.fromHex(own)
			return { body = c, pattern = shade(c, 0.25), paint = c, leaf = c, skin = gen.skin }
		end
		return { body = A, pattern = B, skin = gen.skin }
	end
	local side = 1
	local function own(it, idx)
		it.part.Parent = dir
		it.idx, it.sg = idx, side
		info.pieces[#info.pieces + 1] = it
	end
	local function static(it, frame, sc, idx)
		own(it, idx)
		it.part.Size = it.size * sc
		it.rel = frame * CFrame.new(it.center * sc)
		info.statics[#info.statics + 1] = it
	end

	-- The skin.
	local sites
	if cell then
		info.mesh = Body.cell(gen.seed or 1, detail)
	else
		sites = Body.sites(gen)
		info.mesh = Body.loft(gen, sites, Body.DETAIL[detail or "mid"])
	end
	local mp, mid, em, bones
	if Models.available then
		mp, mid, em, bones = Body.mesh(info.mesh, u, cell and "smooth" or gen.skin, swim, cell and shade(A, 0.12), soft)
	end
	if mp then
		if cell then
			mp.Transparency = 0.36
			mp.CastShadow = false
			mp.Reflectance = 0.04
		end
		info.em, info.bones = em, bones
		static({ part = mp, size = mp.Size, center = mid * u }, CFrame.identity, 1, 0)
	else
		-- A simple round body when real meshes aren't allowed or there is no room.
		for i, v in ipairs(gen.spine) do
			local nx = gen.spine[i + 1] or v
			for k = 0, i < #gen.spine and 1 or 0 do
				local b = Instance.new("Part")
				b.Shape = Enum.PartType.Ball
				b.Color = k == 0 and A or A:Lerp(B, 0.35)
				b.Material = Enum.Material.SmoothPlastic
				b.Transparency = cell and 0.36 or 0
				Models.dress(b)
				static({ part = b, size = Vector3.one * (v.r + (nx.r - v.r) * k / 2) * 2, center = Vector3.new(v.x + (nx.x - v.x) * k / 2, v.y + (nx.y - v.y) * k / 2, 0) }, CFrame.identity, u, 0)
			end
		end
	end
	if xray then
		-- Clear skin over a skeleton along the real spine curve.
		for _, it in ipairs(info.statics) do
			it.part.Transparency = 0.8
			it.part.CastShadow = false
		end
		if not cell then
			local function bone(name, x, y, a, s)
				for _, it in ipairs(Models.get(name)) do
					static(it, CFrame.new(x * u, y * u, 0) * CFrame.Angles(0, 0, a), s * u, 0)
				end
			end
			local cen, acc = info.mesh.cen, 9
			for i = 2, #cen do
				local c, b = cen[i], cen[i - 1]
				local s = clamp(c.r * 1.5, 0.3, 1.1)
				acc += sqrt((c.x - b.x) ^ 2 + (c.y - b.y) ^ 2)
				if acc >= 0.21 * s then
					acc = 0
					local a, f = math.atan2(-c.ty, -c.tx), i / #cen
					local ux, uy = -sin(a), cos(a)
					bone("vertebra", c.x + ux * c.r * 0.42, c.y + uy * c.r * 0.42, a, s)
					if f > 0.16 and f < 0.72 then
						bone("ribpair", c.x - ux * c.r * 0.08, c.y - uy * c.r * 0.08, a, c.r * 0.74)
					end
				end
			end
			local h = cen[1]
			bone("skullmask", h.x, h.y + h.r * 0.12, math.atan2(-h.ty, -h.tx), h.r * 1.45)
		end
	end
	if cell then
		for _, it in ipairs(Models.get("nucleus", { pattern = B })) do
			static(it, CFrame.new(-0.25 * u, 0, 0), 0.36 * u, 0)
		end
		for k, q in ipairs({ Vector3.new(0.3, 0.35, 0.3), Vector3.new(0.15, -0.4, -0.35), Vector3.new(-0.5, 0.1, 0.45) }) do
			for _, it in ipairs(Models.get("organelle")) do
				static(it, CFrame.new(q * u) * CFrame.Angles(k - 1, (k - 1) * 2, (k - 1) * 0.5), 0.22 * u, 0)
			end
		end
	end

	-- An object with moving pieces. add(list, tag, size) puts model pieces in it.
	local function object(kind, frame, sc, sg, idx)
		local o = { kind = kind, frame = frame, sc = sc, sg = sg, items = {}, ph = math.random() * 6 }
		info.objs[#info.objs + 1] = o
		function o.add(list, tag, size)
			for _, it in ipairs(list) do
				own(it, idx)
				it.tag, it.sz, it.cen = tag, it.size * (size or 1), it.center * (size or 1)
				it.part.Size = it.sz * sc
				o.items[#o.items + 1] = it
			end
		end
		return o
	end
	local function limb(name, t, idx)
		local list = Models.get(name, t)
		for _, it in ipairs(list) do
			own(it, idx)
			if xray and (name == "limb" or name == "tentseg") then
				it.part.Transparency = 0.8
			end
		end
		return list
	end

	for idx, p in ipairs(gen.parts) do
		Models.breathe()
		local d, t, T = PARTS[p.t], tints(p), p.t
		local s, w = p.s or 1, (p.s or 1) * (p.sw or 1)
		for _, sg in ipairs(p.m and { 1, -1 } or { 1 }) do
			side = sg
			local pos, n = Genome.pose(gen, p, sg)
			local st = sites and sites[idx * sg]
			if d.leg or d.arm then
				local q = d.leg or d.arm
				local at = st and st.S - st.N * 0.13 * s * q.th * 0.4 or pos
				local lt = { body = shade(t.body, -0.1), pattern = t.pattern, paint = t.paint, skin = gen.skin }
				local side, ph, seg = at.Z >= 0 and 1 or -1, sg < 0 and math.pi or 0, q.seg or "limb"
				if d.leg then
					local rest = Vector3.new(at.X + 0.15, 0, at.Z + side * math.max(0.25, at.Y * 0.3))
					info.legs[#info.legs + 1] = {
						hip = at, rest = rest, L = math.max(0.4, (at - rest).Magnitude * 1.12) / 2, th = 0.13 * w * q.th, side = side, ph = ph + p.v * 1.7,
						bones = xray and seg == "limb" and { limb("bonelimb", nil, idx), limb("bonelimb", nil, idx) },
						upper = limb(seg, lt, idx), lower = limb(seg, lt, idx), foot = limb(q.foot, t, idx), fs = s * (q.th > 1.2 and 1.2 or 1),
					}
				else
					local sl = s * (p.sl or 1)
					local arm = { sh = at, n = n, side = side, th = 0.1 * w * q.th, L1 = 0.46 * sl, L2 = 0.42 * sl, ph = ph + p.v * 1.3, s = s }
					if q.tent then
						arm.segs = {}
						for k = 1, 7 do
							arm.segs[k] = limb("tentseg", lt, idx)
						end
					else
						arm.bones = xray and seg == "limb" and { limb("bonelimb", nil, idx), limb("bonelimb", nil, idx) }
						arm.upper, arm.lower, arm.hand = limb(seg, lt, idx), limb(seg, lt, idx), limb(q.hand, t, idx)
					end
					info.arms[#info.arms + 1] = arm
				end
				continue
			end
			local at = st and st.S + st.N * (st.lift or 0) - st.n * (st.sink or 0) or pos
			local frame = CFrame.new(at * u) * Body.partRot(p, n, sg)
			local sc = Vector3.new(w, s * (p.sl or 1), w) * u
			local mir = sg < 0
			if Models.Index.Models[T .. "_up"] then
				local o = object("jaw", frame, sc, sg, idx)
				o.add(Models.get(T .. "_up", t, mir), "up")
				o.add(Models.get(T .. "_lo", t, mir), "lo")
			elseif T == "wing" or T == "bonewing" or T == "pecfin" then
				object(T == "pecfin" and "fin" or "wing", frame, sc, sg, idx).add(Models.get(T, t, mir))
			elseif T == "c_flagella" then
				local o = object("flag", frame, sc, sg, idx)
				for k = 0, 7 do
					local r = 0.05 * (1 - k * 0.08)
					o.add(Models.get("limb", { body = shade(t.body, -0.3) }), k, Vector3.new(r, 0.24, r))
				end
			elseif T == "c_cilia" then
				local o = object("cilia", frame, sc, sg, idx)
				for k = 0, 6 do
					o.add(Models.get("limb", { body = shade(t.body, -0.25) }), (k - 3) * 0.32, Vector3.new(0.025, 0.38, 0.025))
				end
			elseif T == "c_filter" then
				local o = object("cilia", frame, sc, sg, idx)
				for k = 0, 4 do
					o.add(Models.get("frond", t), (k - 2) * 0.3)
				end
			elseif T == "c_jaw" then
				local o = object("chomp", frame, sc, sg, idx)
				o.add(Models.get("mandible", t), 1)
				o.add(Models.get("mandible", t), 2)
			elseif d.anim == "frill" or d.anim == "pulse" then
				object(d.anim, frame, sc, sg, idx).add(Models.get(T, t, mir))
			else
				local name, k = T, 1
				if T == "c_eye" then
					name, k = "eye", 1.15
				elseif T == "c_spike" then
					name, k = "spike", 1.3
				end
				if d.model then
					name, k = d.model, d.k or 1
				end
				local size = sc * k
				if name == "limb" then
					size *= Vector3.new(0.14, 1, 0.14) -- a long thin tail
				end
				for _, it in ipairs(Models.get(name, t, mir)) do
					static(it, frame, size, idx)
				end
			end
		end
	end

	-- Swimming bodies carry their parts along with the wave.
	if swim then
		local front = L.cx + L.len / 2
		for _, it in ipairs(info.statics) do
			if it.part.Name ~= "Body" then
				it.s = clamp((front - it.rel.X / u) / L.len, 0, 1)
			end
		end
		for _, o in ipairs(info.objs) do
			o.s = clamp((front - o.frame.X / u) / L.len, 0, 1)
		end
	end
	return info
end

function Creature.destroy(info)
	if info.folder then
		info.folder:Destroy()
		info.folder = nil
	end
	if info.em then
		Models.free(info.em)
		info.em = nil
	end
end

------------------------------------------------------------------ moving a creature
local parts, frames = {}, {}
local function place(part, cf)
	local n = #parts + 1
	parts[n], frames[n] = part, cf
end

local function flush()
	if #parts > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(parts)
		table.clear(frames)
	end
end

Creature.flush = flush

-- A limb segment from a to b (web units) with thickness r.
local function segment(F, u, list, a, b, r)
	local d = b - a
	local len = math.max(d.Magnitude, 0.001)
	local cf = F * CFrame.new(a * u) * alignUp(d / len)
	local sc = Vector3.new(r, len, r) * u
	for _, it in ipairs(list) do
		local size = it.size * sc
		if not it.last or (it.last - size).Magnitude > 0.02 then
			it.part.Size = size
			it.last = size
		end
		place(it.part, cf * CFrame.new(it.center * sc))
	end
end

-- A hand or foot at the end of a limb.
local function tip(list, cf, k)
	for _, it in ipairs(list) do
		if not it.last then
			it.part.Size = it.size * k
			it.last = true
		end
		place(it.part, cf * CFrame.new(it.center * k))
	end
end

-- t: time, phase: walking phase, moving: 0 to 1, atk: seconds since the last bite.
function Creature.pose(info, rootCF, t, phase, moving, atk)
	local u, F = info.u, rootCF * info.offset
	local sea = info.stage == "sea"
	t += info.seed
	local len = info.layout.len
	local amp = sea and (0.35 + 0.75 * moving) * math.min(len, 7) * 0.17 * (info.still and 0.12 or 1) * u or 0
	local ph = phase + t * 1.6
	local function wave(s)
		return amp * (0.1 * (1 - s) + s * s * 0.9) * sin(ph - s * 3.6)
	end
	if info.bones then
		for b, bone in ipairs(info.bones) do
			bone.Transform = CFrame.new(0, 0, wave((b - 1) / (Body.BONES - 1)))
		end
	end
	local function carried(cf, s)
		if not s then
			return cf
		end
		local z = wave(s)
		local slope = (wave(s + 0.03) - z) / (0.03 * len * u)
		return CFrame.new(cf.X, cf.Y, cf.Z + z) * CFrame.Angles(0, math.atan(slope) * 0.9, 0) * cf.Rotation
	end
	for _, it in ipairs(info.statics) do
		place(it.part, F * (it.s and carried(it.rel, it.s) or it.rel))
	end

	for _, o in ipairs(info.objs) do
		local O, sc, kind = F * carried(o.frame, o.s), o.sc, o.kind
		if kind == "jaw" then
			local op = 0.07 + 0.05 * sin(t * 1.6 + o.ph)
			if atk < 0.12 then
				op = 0.07 + atk / 0.12 * 0.6
			elseif atk < 0.24 then
				op = 0.67 * (1 - (atk - 0.12) / 0.12)
			elseif atk < 0.5 then
				op *= (atk - 0.24) / 0.26
			end
			for _, it in ipairs(o.items) do
				place(it.part, O * CFrame.Angles(0, 0, it.tag == "up" and op * 0.55 or -op) * CFrame.new(it.cen * sc))
			end
		elseif kind == "wing" or kind == "fin" then
			local a = kind == "fin" and sin(t * 2.8) * 0.4 or sin(t * (sea and 2.6 or 9)) * 0.5
			local J = O * CFrame.Angles(a * o.sg, 0, 0)
			for _, it in ipairs(o.items) do
				place(it.part, J * CFrame.new(it.cen * sc))
			end
		elseif kind == "frill" or kind == "pulse" then
			local k = 1 + (kind == "frill" and sin(t * 3) * 0.04 or sin(t * 4) * 0.06)
			for _, it in ipairs(o.items) do
				it.part.Size = it.sz * sc * k
				place(it.part, O * CFrame.new(it.cen * sc * k))
			end
		elseif kind == "flag" then
			local J = O
			for _, it in ipairs(o.items) do
				local k = it.tag
				J *= CFrame.new(0, k > 0 and 0.22 * sc.Y or 0, 0) * CFrame.Angles(0, 0, sin(t * 12 - k * 0.9) * (0.25 + 0.2 * moving))
				place(it.part, J * CFrame.new(it.cen * sc))
			end
		elseif kind == "cilia" then
			for _, it in ipairs(o.items) do
				place(it.part, O * CFrame.Angles(sin(t * 14 + it.tag * 2.6) * 0.4, 0, it.tag) * CFrame.new(it.cen * sc))
			end
		elseif kind == "chomp" then
			local op = atk < 0.4 and 0.5 * (1 - atk / 0.4) or 0.3 - abs(sin(t * 6)) * 0.3
			for _, it in ipairs(o.items) do
				local J = it.tag == 1 and CFrame.new(-0.15 * sc.X, 0, 0) * CFrame.Angles(0, 0, -op) or CFrame.new(0.15 * sc.X, 0, 0) * CFrame.Angles(0, math.pi, -op)
				place(it.part, O * J * CFrame.new(it.cen * sc))
			end
		end
	end

	for _, L in ipairs(info.legs) do
		local a = phase + L.ph
		local stride = math.min(0.9, L.L * 0.9) * moving
		local foot = L.rest + Vector3.new(sin(a) * stride, math.max(0, cos(a)) * stride * 0.7, 0)
		local d = foot - L.hip
		local dist, max = d.Magnitude, L.L * 2 - 0.001
		if dist > max then
			foot = L.hip + d * (max / dist)
			dist = max
		end
		d = d.Unit
		local half = dist / 2
		local hint = Vector3.new(0.5, 0.9, L.side * 0.6)
		local knee = L.hip + d * half + (hint - d * hint:Dot(d)).Unit * sqrt(math.max(0, L.L * L.L - half * half))
		if L.bones then
			segment(F, u, L.bones[1], L.hip, knee, L.th * 0.5)
			segment(F, u, L.bones[2], knee, foot, L.th * 0.4)
		end
		segment(F, u, L.upper, L.hip, knee, L.th)
		segment(F, u, L.lower, knee, foot, L.th * 0.8)
		tip(L.foot, F * CFrame.new(foot * u), L.fs * u)
	end

	local reach = atk < 0.4 and sin(math.pi * atk / 0.4) or 0
	for _, A in ipairs(info.arms) do
		local sw = sin(phase + A.ph) * 0.35 * moving + sin(t * 1.3 + A.ph) * 0.07 + reach * 1.3
		if A.segs then
			local p0, l = A.sh, 0.26 * A.L1 / 0.46
			local dir = (A.n * 0.6 + DOWN * 0.5 + FWD * 0.25).Unit
			for k, seg in ipairs(A.segs) do
				dir = CFrame.Angles(0, 0, (sin(t * 2.4 - (k - 1) * 0.75 + A.ph) * 0.32 + sw * 0.25) * 0.6) * dir
				if k > 3 then
					dir = (dir - DOWN * 0.12 * sin(t * 1.7 + k - 1)).Unit
				end
				local p1 = p0 + dir * l
				p1 = Vector3.new(p1.X, math.max(p1.Y, info.gy), p1.Z)
				segment(F, u, seg, p0, p1, A.th * (1 - (k - 1) * 0.11))
				p0 = p1
			end
		else
			local elbow = A.sh + CFrame.Angles(0, 0, sw) * (A.n * 0.6 + DOWN * 0.6 + FWD * 0.35).Unit * A.L1
			local d2 = CFrame.Angles(0, 0, sw * 1.1 + reach * 0.5) * Vector3.new(0.85, -0.12, -A.side * 0.1).Unit
			local hand = elbow + d2 * A.L2
			if hand.Y < info.gy then
				hand = Vector3.new(hand.X, info.gy, hand.Z)
				d2 = (hand - elbow).Unit
			end
			if A.bones then
				segment(F, u, A.bones[1], A.sh, elbow, A.th * 0.5)
				segment(F, u, A.bones[2], elbow, hand, A.th * 0.42)
			end
			segment(F, u, A.upper, A.sh, elbow, A.th)
			segment(F, u, A.lower, elbow, hand, A.th * 0.85)
			tip(A.hand, F * CFrame.new(hand * u) * alignUp(d2), A.s * u)
		end
	end
end

------------------------------------------------------------------ pointing at a creature (used by the editor)
-- A ray in world space. Returns what it hits first: the part's number (0 for the body), then the
-- hit point and skin direction in web units, the piece, and a corner of the body where it was hit.
function Creature.pick(info, rootCF, origin, direction, bodyOnly)
	local F, u = rootCF * info.offset, info.u
	local O, D = F:PointToObjectSpace(origin) / u, F:VectorToObjectSpace(direction).Unit
	local pos, idx = info.mesh.pos, info.mesh.idx
	local best, point, normal, which, piece, vert = 1e9, nil, nil, nil, nil, nil
	local near -- a part whose box is hit but not its surface: good enough when nothing else is
	for i = 1, #idx, 3 do
		local a = pos[idx[i]]
		local e1, e2 = pos[idx[i + 1]] - a, pos[idx[i + 2]] - a
		local pp = D:Cross(e2)
		local det = e1:Dot(pp)
		if abs(det) > 1e-9 then
			local tv = O - a
			local uu = tv:Dot(pp) / det
			if uu >= 0 and uu <= 1 then
				local qv = tv:Cross(e1)
				local v = D:Dot(qv) / det
				if v >= 0 and uu + v <= 1 then
					local t = e2:Dot(qv) / det
					if t > 0 and t < best then
						best, point, which, vert = t, O + D * t, 0, idx[i]
						normal = e1:Cross(e2).Unit
					end
				end
			end
		end
	end
	if normal and normal:Dot(D) > 0 then
		normal = -normal
	end
	if not bodyOnly then
		for _, it in ipairs(info.pieces) do
			if it.idx > 0 then
				local cf, h = it.part.CFrame, it.part.Size / 2 + Vector3.one * 0.04
				local o, d = cf:PointToObjectSpace(origin), cf:VectorToObjectSpace(direction).Unit
				local t0, t1 = -1e9, 1e9
				for _, ax in ipairs({ "X", "Y", "Z" }) do
					local dv, ov, hv = d[ax], o[ax], h[ax]
					if abs(dv) < 1e-6 then
						if abs(ov) > hv then
							t1 = -1e9
						end
					else
						local a, b = (-hv - ov) / dv, (hv - ov) / dv
						t0, t1 = math.max(t0, math.min(a, b)), math.min(t1, math.max(a, b))
					end
				end
				if t1 >= t0 and t1 > 0 then
					local t = math.max(t0, 0) / u
					local real = it.mesh and pcall(function()
						-- Then the real surface, in the mesh's own size.
						local k = it.size / it.part.Size
						local _, hit = it.mesh:RaycastLocal((o + d * (t0 - 1)) * k, d * k * (t1 - t0 + 2))
						t = hit and (hit / k - o):Dot(d) / u or nil
					end)
					if t and real and t < best + 0.02 then
						best, which, point, piece = t, it.idx, O + D * t, it
					elseif not t or not real then
						local tb = math.max(t0, 0) / u
						if not near or tb < near[1] then
							near = { tb, it }
						end
					end
				end
			end
		end
	end
	if not which and near then
		which, point, piece = near[2].idx, O + D * near[1], near[2]
	end
	return which, point, normal, piece, vert
end

------------------------------------------------------------------ every creature in the world
local live = {} -- [model] = record
local only -- while editing, the one creature that stays visible
Creature.live = live
Creature.range = 230

local function track(model)
	if live[model] then
		return
	end
	local rec = { model = model, phase = math.random() * 6, moving = 0, atkAt = -100, pitch = 0, acc = 0, failed = 0 }
	live[model] = rec
	model:GetAttributeChangedSignal("Genome"):Connect(function()
		if not rec.override then
			rec.dirty = true
		end
	end)
	model:GetAttributeChangedSignal("Bite"):Connect(function()
		rec.atkAt = os.clock()
	end)
end

local function drop(model)
	local rec = live[model]
	live[model] = nil
	if rec and rec.info then
		Creature.destroy(rec.info)
		rec.info = nil
	end
end

-- Your own creature chomps at once, without waiting for the server.
function Creature.bite(model)
	local rec = live[model]
	if rec then
		rec.atkAt = os.clock()
	end
end

function Creature.of(model)
	return live[model]
end

-- The editor shows its own copy of a design. With gen nil the server's design is used again.
-- anchor: the web-space point that stays at the root, so the body doesn't slide while it is shaped.
-- stand: where to show it instead of where the creature is.
-- xray, walking: the editor's X-ray tool and test walk.
function Creature.preview(model, gen, detail, anchor, stand, xray, walking)
	local rec = live[model]
	if rec then
		rec.stand, rec.xray, rec.walking = stand, xray, walking
		rec.override, rec.detail, rec.anchor, rec.dirty = gen, detail, anchor, true
	end
end

local function make(rec)
	local model = rec.model
	local gen = rec.override or Genome.decode(model:GetAttribute("Genome") or "")
	if not gen then
		rec.failed = 3
		return
	end
	rec.dirty = false
	local mine = model == Players.LocalPlayer.Character
	local ok, info = pcall(Creature.build, gen, model:GetAttribute("Stage") or "cell", Genome.SCALE * (model:GetAttribute("Scale") or 1), rec.detail or (mine and "high" or "mid"), mine and 2 or 4, rec.xray)
	if not ok then
		rec.failed += 1
		rec.dirty = true
		warn("Primordia: a creature could not be drawn:", info)
		return
	end
	if live[model] ~= rec then
		Creature.destroy(info)
		return
	end
	local old = rec.info
	if old then
		info.seed, info.still = old.seed, old.still
	end
	info.still = rec.override ~= nil and not rec.walking
	if rec.anchor then
		info.offset = TURN * CFrame.new(-rec.anchor * info.u)
	end
	local root = model.PrimaryPart
	if root then
		Creature.pose(info, rec.stand or root.CFrame, os.clock(), rec.phase, rec.moving, os.clock() - rec.atkAt)
		flush()
	end
	info.folder.Parent = (not only or only == model) and folder or nil
	rec.info = info
	if old then
		Creature.destroy(old)
	end
end

-- Show one creature only (for the editor), or all of them again with nil.
function Creature.showOnly(model)
	only = model
	for m, rec in pairs(live) do
		if rec.info and rec.info.folder then
			rec.info.folder.Parent = (not model or m == model) and folder or nil
		end
	end
end

function Creature.start()
	for _, m in ipairs(CollectionService:GetTagged("PrimordiaCreature")) do
		track(m)
	end
	CollectionService:GetInstanceAddedSignal("PrimordiaCreature"):Connect(track)
	CollectionService:GetInstanceRemovedSignal("PrimordiaCreature"):Connect(drop)

	-- One worker keeps the nearest creatures built, your own first.
	task.spawn(function()
		while true do
			local cp = workspace.CurrentCamera.CFrame.Position
			local best, bd
			for model, rec in pairs(live) do
				local root = model.PrimaryPart
				if root and rec.failed < 3 then
					local d = model == Players.LocalPlayer.Character and -1 or (root.Position - cp).Magnitude
					if d < Creature.range and (not rec.info or rec.dirty) and (not bd or d < bd) then
						best, bd = rec, d
					elseif rec.info and d > Creature.range + 40 then
						Creature.destroy(rec.info)
						rec.info = nil
					end
				end
			end
			if best then
				make(best)
				RunService.Heartbeat:Wait()
			else
				task.wait(0.05)
			end
		end
	end)

	local tick = 0
	RunService.PreRender:Connect(function(dt)
		tick += 1
		local cam = workspace.CurrentCamera
		local cp, look = cam.CFrame.Position, cam.CFrame.LookVector
		local t = os.clock()
		for model, rec in pairs(live) do
			local root, info = model.PrimaryPart, rec.info
			if root and info and info.folder then
				local cf = rec.stand or root.CFrame
				local to = cf.Position - cp
				local dist = to.Magnitude
				-- Far or off-screen creatures update less often.
				local skip = dist > 130 and 3 or dist > 70 and 2 or 1
				if dist > 30 and to.Unit:Dot(look) < 0.2 then
					skip = 8
				end
				rec.acc += dt
				if tick % skip == 0 then
					local step = math.max(rec.acc, 1e-3)
					rec.acc = 0
					local v = (cf.Position - (rec.last or cf.Position)) / step
					rec.last = cf.Position
					if v.Magnitude > 120 then
						v = Vector3.zero
					end
					local speed = Vector3.new(v.X, 0, v.Z).Magnitude / info.u
					-- Steps grow when setting off and shrink when stopping, instead of switching on and off.
					local want = clamp(speed / 4, 0, 1)
					rec.moving += (want - rec.moving) * (1 - math.exp(-step * (want > rec.moving and 4.5 or 3.2)))
					rec.phase += step * (info.stage == "sea" and 1 + speed * 0.9 or speed * 1.7)
					if rec.stand then -- in the editor
						info.still = not rec.walking
						if rec.walking then
							rec.moving += (1 - rec.moving) * math.min(1, step * 4)
							rec.phase += step * 6
						end
					end
					if info.stage == "sea" then
						rec.pitch += (clamp(math.atan2(v.Y, math.max(8, speed * info.u)) * 0.8, -0.9, 0.9) - rec.pitch) * math.min(1, step * 5)
						cf *= CFrame.Angles(rec.pitch, 0, 0)
					elseif info.stage == "land" then
						-- The body bobs with each step, and leans when it speeds up, slows down or turns.
						local flat = cf:VectorToObjectSpace(Vector3.new(v.X, 0, v.Z))
						local old = rec.flat or flat
						rec.flat = old:Lerp(flat, 1 - math.exp(-step * 5))
						local push = clamp((flat.Z - rec.flat.Z) * 0.02, -0.12, 0.12)
						rec.lean = (rec.lean or 0) + (push - (rec.lean or 0)) * math.min(1, step * 8)
						local m = rec.moving
						cf *= CFrame.new(0, sin(rec.phase * 2) * 0.035 * info.u * m, 0) * CFrame.Angles(rec.lean + sin(rec.phase * 2 + 1) * 0.018 * m, 0, sin(rec.phase) * 0.03 * m)
					end
					Creature.pose(info, cf, t, rec.phase, rec.moving, t - rec.atkAt)
				end
			end
		end
		flush()
	end)
end

return Creature
