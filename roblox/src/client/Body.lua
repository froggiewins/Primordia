--!native
-- Primordia (Roblox) creature skin: the web version's smooth body over a bendable spine.
-- Every part is snapped onto the skin and the skin rises to meet it in a soft curve.
-- Shapes are worked out in the web version's axes: front +X, up +Y, side Z.
local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Primordia")
local Genome = require(Shared:WaitForChild("Genome"))
local Catalog = require(Shared:WaitForChild("Catalog"))
local Models = require(script.Parent:WaitForChild("Models"))

local Body = {}
local PARTS, FOOT = Catalog.Parts, Catalog.Foot
local TAU, UP = math.pi * 2, Vector3.yAxis
local clamp, sin, cos, sqrt, abs = math.clamp, math.sin, math.cos, math.sqrt, math.abs
local shade = Models.shade

Body.BONES = 10
Body.GLOSS = { smooth = 0.2, scales = 0.42, leather = 0.6, warty = 0.35, plated = 0.36, fur = 0.95 }
Body.DETAIL = {
	high = { sub = 10, ring = 40, cap = 9 },
	mid = { sub = 4, ring = 22, cap = 4 },
	draft = { sub = 4, ring = 20, cap = 4 },
}

-- Rotation that takes "up" to a direction.
function Body.alignUp(d)
	local y = clamp(d.Y, -1, 1)
	if y > 0.99999 then
		return CFrame.identity
	elseif y < -0.99999 then
		return CFrame.Angles(0, 0, math.pi)
	end
	return CFrame.fromAxisAngle(UP:Cross(d).Unit, math.acos(y))
end
local alignUp = Body.alignUp

function Body.partRot(p, n, sg)
	local q = alignUp(n)
	if p.tx or p.tz then
		q *= CFrame.Angles((p.tx or 0) * sg, 0, p.tz or 0)
	end
	if p.rot then
		q *= CFrame.Angles(0, p.rot * sg, 0)
	end
	return q
end

------------------------------------------------------------------ blending parts into the skin
local function catm(a, b, c, d, t)
	local t2 = t * t
	local t3 = t2 * t
	return 0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t2 + (3 * b - a - 3 * c + d) * t3)
end

local function smooth01(x)
	x = clamp((x - 0.35) / 0.4, 0, 1)
	return x * x * (3 - 2 * x)
end

-- A ray from the body's middle line through the part's spot finds the exact skin point.
local function snapSite(s, pos, idx, cen)
	local q, best, O = s.p, 1e9, nil
	for i = 1, #cen - 1 do
		local a, b = cen[i], cen[i + 1]
		local ex, ey = b.x - a.x, b.y - a.y
		local L2 = ex * ex + ey * ey
		local t = L2 > 1e-9 and clamp(((q.X - a.x) * ex + (q.Y - a.y) * ey) / L2, 0, 1) or 0
		local x, y = a.x + ex * t, a.y + ey * t
		local d = (q.X - x) ^ 2 + (q.Y - y) ^ 2
		if d < best then
			best, O = d, Vector3.new(x, y, 0)
		end
	end
	local D = q - O
	local L = D.Magnitude
	if L < 1e-4 then
		return
	end
	D /= L
	local err, hit, N = 1e9, 0, nil
	for i = 1, #idx, 3 do
		local a = pos[idx[i]]
		local e1, e2 = pos[idx[i + 1]] - a, pos[idx[i + 2]] - a
		local pp = D:Cross(e2)
		local det = e1:Dot(pp)
		if abs(det) > 1e-9 then
			local tv = O - a
			local u = tv:Dot(pp) / det
			if u >= 0 and u <= 1 then
				local qv = tv:Cross(e1)
				local v = D:Dot(qv) / det
				if v >= 0 and u + v <= 1 then
					local t = e2:Dot(qv) / det
					if t > 0 and abs(t - L) < err then
						err, hit = abs(t - L), t
						N = e1:Cross(e2)
					end
				end
			end
		end
	end
	if N and N.Magnitude > 0 then
		N = N.Unit
		s.S = O + D * hit
		s.N = N:Dot(D) < 0 and -N or N
	end
end

-- Where every part touches the body. Keys are the part's number, negative for mirrored copies.
function Body.sites(gen)
	local sites = {}
	for idx, p in ipairs(gen.parts) do
		local d = PARTS[p.t]
		local w = (p.s or 1) * (p.sw or 1)
		for _, sg in ipairs(p.m and { 1, -1 } or { 1 }) do
			local pos, n = Genome.pose(gen, p, sg)
			local rot = Body.partRot(p, n, sg)
			local limb = d.leg or d.arm
			local s = { p = pos, n = n, S = pos, N = n, ax = rot.XVector, az = rot.ZVector }
			if limb then
				local r = 0.13 * w * (limb.th or 1) * 1.15
				s.rx, s.rz, s.h, s.flat, s.limb = r, r, 1, false, true
			else
				local f = FOOT[p.t] or { 0.1, 0.1, 0.3 }
				s.n = rot.YVector
				s.rx, s.rz, s.h, s.flat = f[1] * w, f[2] * w, f[3] * (p.s or 1) * (p.sl or 1), f[3] < 0.12
			end
			sites[idx * sg] = s
		end
	end
	return sites
end

local function blendInto(pos, idx, cen, sites)
	for _, s in pairs(sites) do
		snapSite(s, pos, idx, cen)
		Models.breathe()
	end
	local disp, dn, occ = {}, {}, {}
	for _, s in pairs(sites) do
		Models.breathe()
		if not s.flat then
			local rx, rz, N, S, ax, az = s.rx, s.rz, s.N, s.S, s.ax, s.az
			local Rg = sqrt(rx * rz)
			local W = clamp(Rg * 1.2, 0.07, 0.32)
			local hb = math.min(clamp(Rg * 0.42, 0.02, 0.18), s.h * 0.35)
			local reach = math.max(rx, rz) + W
			local tilt = sqrt(math.max(0, 1 - s.n:Dot(N) ^ 2))
			s.sink = math.max(rx, rz) * tilt + 0.015
			s.lift = s.limb and 0 or hb * 0.6
			local far = reach * reach * 1.7
			for i, v in ipairs(pos) do
				local d = v - S
				if d:Dot(d) < far then
					local hn = d:Dot(N)
					if abs(hn) <= reach * 0.8 then
						local da, db = d:Dot(ax), d:Dot(az)
						local u = sqrt((da / rx) ^ 2 + (db / rz) ^ 2)
						local t = u <= 1 and 0 or (u - 1) / u * sqrt(da * da + db * db) / W
						if t < 1 then
							local k = 1 - t
							local oc = 0.7 * k * k * k
							if oc > (occ[i] or 0) then
								occ[i] = oc
							end
							local w = hb * k * k
							if w > (disp[i] or 0) then
								disp[i], dn[i] = w, N
							end
						end
					end
				end
			end
		end
	end
	for i, w in pairs(disp) do
		pos[i] += dn[i] * w
	end
	return occ
end

------------------------------------------------------------------ the body surface
function Body.loft(gen, sites, q)
	local S, n = gen.spine, #gen.spine
	local SUB, RING, CAP = q.sub, q.ring, q.cap
	local function ex(i)
		if i < 1 then
			local a, b = S[1], S[2]
			return { x = 2 * a.x - b.x, y = 2 * a.y - b.y, r = a.r }
		elseif i > n then
			local a, b = S[n], S[n - 1]
			return { x = 2 * a.x - b.x, y = 2 * a.y - b.y, r = a.r }
		end
		return S[i]
	end
	local cen = {}
	for s = 1, n - 1 do
		local a, b, c, d = ex(s - 1), ex(s), ex(s + 1), ex(s + 2)
		for k = 0, SUB - 1 do
			local t = k / SUB
			cen[#cen + 1] = { x = catm(a.x, b.x, c.x, d.x, t), y = catm(a.y, b.y, c.y, d.y, t), r = math.max(0.08, catm(a.r, b.r, c.r, d.r, t)) }
		end
	end
	cen[#cen + 1] = { x = S[n].x, y = S[n].y, r = S[n].r }
	local N = #cen
	for i = 1, N do
		local a, b = cen[math.max(1, i - 1)], cen[math.min(N, i + 1)]
		local tx, ty = b.x - a.x, b.y - a.y
		local l = sqrt(tx * tx + ty * ty)
		l = l > 0 and l or 1
		cen[i].tx, cen[i].ty = tx / l, ty / l
	end
	local rings, h, tl = {}, cen[1], cen[N]
	for j = CAP, 1, -1 do
		local a = j / (CAP + 1) * math.pi / 2
		rings[#rings + 1] = { x = h.x - h.tx * h.r * 1.05 * sin(a), y = h.y - h.ty * h.r * 1.05 * sin(a), r = h.r * cos(a), tx = h.tx, ty = h.ty }
	end
	for _, c in ipairs(cen) do
		rings[#rings + 1] = c
	end
	for j = 1, CAP do
		local f = j / (CAP + 1)
		local a = f * math.pi / 2
		rings[#rings + 1] = { x = tl.x + tl.tx * tl.r * 1.5 * sin(a), y = tl.y + tl.ty * tl.r * 1.5 * sin(a), r = tl.r * cos(a) * (1 - f * 0.3), tx = tl.tx, ty = tl.ty }
	end
	-- Dark back, light belly and stripes in the second color.
	local A, B = Color3.fromHex(gen.color), Color3.fromHex(gen.color2)
	local belly, dark = shade(A, 0.4), shade(A, -0.28)
	local pos, col, idx, along = {}, {}, {}, {}
	local L, rsum = 0, 0
	for i, g in ipairs(rings) do
		if i > 1 then
			L += sqrt((g.x - rings[i - 1].x) ^ 2 + (g.y - rings[i - 1].y) ^ 2)
		end
		along[i] = L
		rsum += g.r
		local ux, uy = g.ty, -g.tx
		for k = 0, RING - 1 do
			local th = k / RING * TAU
			local c, s = cos(th), sin(th)
			local up = c * g.r * (c < 0 and 0.86 or 0.96) + g.r * 0.06 * math.max(0, c) ^ 12
			pos[#pos + 1] = Vector3.new(g.x + ux * up, g.y + uy * up, s * g.r)
			local t = A:Lerp(dark, math.max(0, c) * 0.35):Lerp(belly, math.max(0, -c) ^ 1.3 * 0.8)
			if c > 0.2 then
				t = t:Lerp(B, smooth01(sin(L * 4.5 + abs(s) * 1.4)) * 0.85 * math.min(1, (c - 0.2) * 3))
			end
			col[#col + 1] = t
		end
	end
	local RN = #rings
	for i = 0, RN - 2 do
		for k = 0, RING - 1 do
			local a, b = i * RING + k + 1, i * RING + (k + 1) % RING + 1
			local c, d = b + RING, a + RING
			local m = #idx
			idx[m + 1], idx[m + 2], idx[m + 3], idx[m + 4], idx[m + 5], idx[m + 6] = a, d, b, b, d, c
		end
	end
	local ha = #pos + 1
	pos[ha], col[ha] = Vector3.new(h.x - h.tx * h.r * 1.05, h.y - h.ty * h.r * 1.05, 0), A
	local ta = ha + 1
	pos[ta], col[ta] = Vector3.new(tl.x + tl.tx * tl.r * 1.5, tl.y + tl.ty * tl.r * 1.5, 0), A
	local base = (RN - 1) * RING
	for k = 0, RING - 1 do
		local m, k2 = #idx, (k + 1) % RING
		idx[m + 1], idx[m + 2], idx[m + 3] = ha, k + 1, k2 + 1
		idx[m + 4], idx[m + 5], idx[m + 6] = ta, base + k2 + 1, base + k + 1
	end
	local occ = sites and blendInto(pos, idx, cen, sites) or {}
	return { pos = pos, col = col, idx = idx, occ = occ, cen = cen, ring = RING, rings = RN, along = along, around = math.max(2, math.floor(TAU * rsum / RN * 0.95 + 0.5)) }
end

-- A wobbly cell.
function Body.cell(seed, detail)
	local W, H = 22, 14
	if detail == "high" then
		W, H = 36, 24
	end
	local pos, idx, along = {}, {}, {}
	for i = 0, H do
		along[i + 1] = i / H * 3
		local a = i / H * math.pi
		for k = 0, W - 1 do
			local b = k / W * TAU
			local x, y, z = -cos(b) * sin(a), cos(a), sin(b) * sin(a)
			local d = 1 + 0.06 * sin(x * 3.1 + seed) * cos(y * 2.7 + seed * 2) + 0.04 * sin(z * 4.3 + x * 2 + seed)
			pos[#pos + 1] = Vector3.new(x * d * 1.08, y * d * 0.9, z * d)
		end
	end
	for i = 0, H - 1 do
		for k = 0, W - 1 do
			local a, b = i * W + k + 1, i * W + (k + 1) % W + 1
			local m = #idx
			if i > 0 then
				idx[m + 1], idx[m + 2], idx[m + 3] = a, a + W, b
				m += 3
			end
			if i < H - 1 then
				idx[m + 1], idx[m + 2], idx[m + 3] = b, a + W, b + W
			end
		end
	end
	return { pos = pos, idx = idx, occ = {}, ring = W, rings = H + 1, along = along, around = 4 }
end

------------------------------------------------------------------ turning a surface into a real mesh
-- u: studs per web unit. Returns the part, its middle (web units), the mesh and its bones, or nil if there is no room.
function Body.mesh(g, u, skin, swim, plain, soft)
	local pos, idx, RING = g.pos, g.idx, g.ring
	local lo, hi = pos[1], pos[1]
	for _, v in ipairs(pos) do
		lo, hi = lo:Min(v), hi:Max(v)
	end
	local mid = (lo + hi) / 2
	local nor = table.create(#pos, Vector3.zero)
	for i = 1, #idx, 3 do
		local a, b, c = idx[i], idx[i + 1], idx[i + 2]
		local n = (pos[b] - pos[a]):Cross(pos[c] - pos[a])
		nor[a] += n
		nor[b] += n
		nor[c] += n
	end
	local BONES = Body.BONES
	local boneX
	local len = hi.X - lo.X
	local em = Models.compact(#idx / 3, function(em)
		local bones
		if swim then
			bones, boneX = {}, {}
			for b = 1, BONES do
				boneX[b] = hi.X - (b - 1) / (BONES - 1) * len
				bones[b] = em:AddBone({ Name = "B" .. b, CFrame = CFrame.new((boneX[b] - mid.X) * u, 0, 0), Virtual = false })
			end
		end
		local V, NO, CO = table.create(#pos), table.create(#pos), table.create(#pos)
		local white = not g.col and em:AddColor(plain or Color3.new(1, 1, 1), 1)
		for i, v in ipairs(pos) do
			if i % 150 == 0 then
				Models.breathe()
			end
			local id = em:AddVertex((v - mid) * u)
			V[i] = id
			NO[i] = em:AddNormal(nor[i].Magnitude > 0 and nor[i].Unit or UP)
			if white then
				CO[i] = white
			else
				-- Brighter, to make up for the skin pattern being darker than white.
				CO[i] = em:AddColor(Models.lift(g.col[i], 1.12, 1 - 0.6 * (g.occ[i] or 0)), 1)
			end
			if bones then
				local f = clamp((hi.X - v.X) / len, 0, 1) * (BONES - 1)
				local b = math.min(BONES - 2, math.floor(f))
				em:SetVertexBones(id, { bones[b + 1], bones[b + 2] })
				em:SetVertexBoneWeights(id, { 1 - (f - b), f - b })
			end
		end
		-- Skin pattern coordinates: once around is a whole number of tiles, so there is no seam.
		local UVS = {}
		for i = 1, g.rings do
			for k = 0, RING do
				UVS[(i - 1) * (RING + 1) + k] = em:AddUV(Vector2.new(k / RING * g.around, g.along[i] * 0.95))
			end
		end
		local rows = g.rings * RING
		local function uvOf(i, wrap)
			if i > rows then -- the two end points
				return UVS[i == rows + 1 and 0 or (g.rings - 1) * (RING + 1)]
			end
			local k = (i - 1) % RING
			return UVS[math.floor((i - 1) / RING) * (RING + 1) + ((wrap and k == 0) and RING or k)]
		end
		for i = 1, #idx, 3 do
			if i % 450 == 1 then
				Models.breathe()
			end
			local a, b, c = idx[i], idx[i + 1], idx[i + 2]
			local wrap = a % RING == 0 or b % RING == 0 or c % RING == 0
			local f = em:AddTriangle(V[a], V[b], V[c])
			em:SetFaceNormals(f, { NO[a], NO[b], NO[c] })
			em:SetFaceColors(f, { CO[a], CO[b], CO[c] })
			em:SetFaceUVs(f, { uvOf(a, wrap), uvOf(b, wrap), uvOf(c, wrap) })
		end
	end)
	if not em then
		return nil
	end
	local mp = AssetService:CreateMeshPartAsync(Content.fromObject(em), { CollisionFidelity = Enum.CollisionFidelity.Box })
	Models.dress(mp)
	mp.Name = "Body"
	mp.DoubleSided = false
	mp.Material = Enum.Material.SmoothPlastic
	Models.gloss(mp, plain and 0.15 or Body.GLOSS[skin] or 0.5)
	mp.TextureContent = Models.skin(skin, soft)
	local list
	if boneX then
		list = {}
		for b = 1, BONES do
			local B = Instance.new("Bone")
			B.Name = "B" .. b
			B.CFrame = CFrame.new((boneX[b] - mid.X) * u, 0, 0)
			B.Parent = mp
			list[b] = B
		end
	end
	return mp, mid, em, list
end

return Body
