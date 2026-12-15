--!native
-- Primordia (Roblox) models: turns the mesh data packed from the web version's Blender models into
-- real meshes on this screen. Each model is built once, the first time it is needed, then copied.
local AssetService = game:GetService("AssetService")
local EncodingService = game:GetService("EncodingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local folder = ReplicatedStorage:WaitForChild("Primordia"):WaitForChild("Models")
local Index = require(folder:WaitForChild("Index"))

local Models = {}
Models.Index = Index

-- Real meshes need Roblox's mesh feature. If a published game hasn't turned it on, simple shapes are used.
Models.available = pcall(function()
	AssetService:CreateEditableMesh():Destroy()
	AssetService:CreateEditableImage({ Size = Vector2.new(8, 8) }):Destroy()
end)

------------------------------------------------------------------ pacing: only spend a few milliseconds per frame
local budgetEnd = 0
Models.budget = 0.005 -- the editor allows more, so shaping feels instant
function Models.breathe()
	if os.clock() > budgetEnd then
		RunService.Heartbeat:Wait()
		-- Everyone woken in this frame shares one budget.
		if os.clock() > budgetEnd then
			budgetEnd = os.clock() + Models.budget
		end
	end
end

------------------------------------------------------------------ materials
local M = Enum.Material
local SURFACE = {
	BONE = M.SmoothPlastic, IVORY = M.SmoothPlastic, FOSSIL = M.SmoothPlastic, SHELL = M.SmoothPlastic, EGG = M.SmoothPlastic, HORN = M.SmoothPlastic, BEAK = M.SmoothPlastic,
	KERATIN = M.SmoothPlastic, HOOF = M.SmoothPlastic, ANTLER = M.SmoothPlastic, CHITIN = M.SmoothPlastic, MOUTH = M.SmoothPlastic, TONGUE = M.SmoothPlastic, MEAT = M.SmoothPlastic,
	BODY = M.SmoothPlastic, BODY_DARK = M.SmoothPlastic, PATTERN = M.SmoothPlastic, LEAF = M.SmoothPlastic, CORAL = M.Sandstone, SNOW = M.Snow, BASALT = M.Basalt, CACTUS = M.SmoothPlastic,
	BARK = M.Wood, TWIG = M.Wood, ROCK = M.Rock, STONE = M.Slate, ARMOR = M.SmoothPlastic, ICE = M.Ice, MOSS = M.Plaster, WOOL = M.Plaster, FUR = M.Plaster, NEST_SOFT = M.Plaster,
	GLOW = M.Neon, LANTERN = M.Neon, ELECTRIC = M.Neon, LAVA = M.Neon, SPIT = M.Neon, CRYSTAL = M.Glass,
}
-- The web version repaints these after loading.
local COLOR = {
	BONE = Color3.fromRGB(201, 176, 133), ROCK = Color3.fromRGB(130, 126, 116), SNOW = Color3.new(1, 1, 1), IVORY = Color3.fromRGB(216, 200, 162),
}
for k, c in pairs(Index.Materials) do
	COLOR[k] = COLOR[k] or Color3.new(c[1], c[2], c[3])
end
COLOR.CRYSTAL = Color3.fromRGB(128, 240, 224)
-- How rough each surface is: 0 is wet and shiny, 1 is dry and dull.
local ROUGH = {
	BODY = 0.5, BODY_DARK = 0.5, PATTERN = 0.45, BONE = 0.72, FOSSIL = 0.8, ANTLER = 0.75, IVORY = 0.35, HORN = 0.42, HOOF = 0.4, KERATIN = 0.3, BEAK = 0.28,
	LEAF = 0.75, CHITIN = 0.2, SHELL = 0.3, ARMOR = 0.55, MOUTH = 0.16, TONGUE = 0.14, MEAT = 0.25, SAC = 0.12, EGG = 0.5, CACTUS = 0.6, FRUIT = 0.2, EYE_WHITE = 0.08, PUPIL = 0.05, COMPOUND = 0.1, SOCKET = 0.3,
}
-- The fine grain drawn on each surface (see grains below). Skin surfaces use the creature's own skin.
local GRAIN = {
	BONE = "bone", FOSSIL = "bone", ANTLER = "bone", IVORY = "bone", HORN = "horn", HOOF = "horn", KERATIN = "horn", BEAK = "horn",
	LEAF = "leaf", CHITIN = "chitin", SHELL = "horn", ARMOR = "chitin", MOUTH = "flesh", TONGUE = "flesh", MEAT = "flesh",
	BODY = "skin", BODY_DARK = "skin", PATTERN = "skin", CACTUS = "skin",
}
local SHINE = { PUPIL = 0.25, EYE_WHITE = 0.1, COMPOUND = 0.2, CRYSTAL = 0.1, BEAK = 0.04, KERATIN = 0.04, CHITIN = 0.06, SAC = 0.05, TONGUE = 0.03 }

function Models.shade(c, amt)
	if amt < 0 then
		return Color3.new(c.R * (1 + amt), c.G * (1 + amt), c.B * (1 + amt))
	end
	return c:Lerp(Color3.new(1, 1, 1), amt)
end
local shade = Models.shade

-- Brightens a color without changing its hue, then darkens it by k (for creases).
function Models.lift(c, by, k)
	by = math.min(by, 1 / math.max(c.R, c.G, c.B, 0.01)) * (k or 1)
	return Color3.new(c.R * by, c.G * by, c.B * by)
end

local NOPAINT = { MOUTH = true, TONGUE = true, PUPIL = true, SOCKET = true, EYE_WHITE = true, GLOW = true, LANTERN = true, ELECTRIC = true, SPIT = true, REGEN = true, LAVA = true }
-- Which color a surface gets: the same rules as the web version.
local function tintOf(n, t)
	if n == "BODY" and t.body then
		return t.body
	elseif (n == "BODY_DARK" or n == "FUR") and t.body then
		return shade(t.body, n == "FUR" and -0.2 or -0.35)
	elseif n == "PATTERN" or n == "MEMBRANE" or n == "EYEBALL_ROUND" then
		return t.pattern or COLOR[n]
	elseif n == "LEAF" or n == "EGG" or n == "FRUIT" or n == "CORAL" or n == "ALGAE" then
		return t[n:lower()] or COLOR[n]
	elseif n == "MOSS" and t.leaf then
		return shade(t.leaf, -0.2)
	elseif t.paint and not NOPAINT[n] and n:sub(1, 7) ~= "EYEBALL" then
		return t.paint
	end
	return COLOR[n]
end

------------------------------------------------------------------ mesh data
local chunks = {}
local function chunk(i)
	local c = chunks[i]
	if not c then
		local text = require(folder:WaitForChild(string.format("D%02d", i)))
		c = EncodingService:Base64Decode(buffer.fromstring(text))
		chunks[i] = c
	end
	return c
end

-- Roblox gives a game room for about 160,000 live triangles, and a mesh takes 20,000 of them while it is
-- being built. So meshes are built one at a time, packed to their real size, shared between copies,
-- and thrown away when nothing has used them for a while and space runs out.
local made = {} -- [key] = { part, mesh, uses, last }
local locked = false
local limit, used = 138000, 0 -- triangles; the limit drops if this device turns out to have less room
local sizes = {} -- [mesh] = triangles

function Models.free(mesh)
	used -= sizes[mesh] or 0
	sizes[mesh] = nil
	mesh:Destroy()
end

local function makeRoom()
	local old, oldKey
	for key, m in pairs(made) do
		if m.uses == 0 and (not old or m.last < old.last) then
			old, oldKey = m, key
		end
	end
	if old then
		made[oldKey] = nil
		old.part:Destroy()
		Models.free(old.mesh)
		return true
	end
	return false
end

local function attempt(fn)
	while true do
		local ok, res = pcall(fn)
		if ok and res then
			return res
		end
		limit = math.max(20000, math.min(limit, used))
		if not makeRoom() then
			return nil
		end
	end
end

-- count: its triangles, fill(mesh) adds the shape. Returns a compact mesh that can still be bent, or nil if there is no room.
function Models.compact(count, fill)
	while locked do
		RunService.Heartbeat:Wait()
	end
	locked = true
	while used + count > limit and makeRoom() do
	end
	if used + count > limit * 1.02 then
		locked = false
		return nil
	end
	local ok, res = pcall(function()
		local em = attempt(function()
			return AssetService:CreateEditableMesh()
		end)
		if not em then
			return nil
		end
		local good, err = pcall(fill, em)
		local out = good and attempt(function()
			return AssetService:CreateEditableMeshAsync(Content.fromObject(em), { FixedSize = true })
		end)
		em:Destroy()
		if not good then
			error(err)
		end
		return out
	end)
	locked = false
	if not ok then
		error(res)
	elseif res then
		sizes[res] = count
		used += count
	end
	return res
end

-- Surfaces that are thin shells, such as eyelids, so they are drawn from the inside too.
local OPEN = { BODY = true, BODY_DARK = true, PATTERN = true, SHELL = true, BALEEN = true, EYESPOT = true, MEMBRANE = true, CAMO = true, LEAF = true, FROND = true, ALGAE = true, CORAL = true, MOSS = true }

local keep = {} -- images vanish from the screen if these are collected
Models.keep = keep

-- Build one surface of one model. mirrored flips it sideways (Z).
local grain, gloss -- below
local function buildMesh(rec, mirrored, long)
	local mat, ci, off, nv, nt = rec[1], rec[2], rec[3], rec[4], rec[5]
	local sx, sy, sz = rec[6], rec[7], rec[8]
	local b = chunk(ci)
	local gaze, off0 = nil, 9
	local em = Models.compact(nt, function(em)
		local V, NO, CO, UV = table.create(nv), table.create(nv), table.create(nv), nil
		local shades = {}
		local eye = mat:sub(1, 7) == "EYEBALL"
		local pn, pc, pu = off + nv * 6, off + nv * 9, off + nv * 10
		local flip = mirrored and -1 or 1
		local r16, r8, ri8 = buffer.readu16, buffer.readu8, buffer.readi8
		if eye then
			UV = table.create(nv)
		end
		-- Surfaces with a grain get it from the side they face. Limbs are stretched lengthwise, so theirs is too.
		local boxed = GRAIN[mat] ~= nil
		local side = long and 0.7 or (mat == "LEAF" and 4.5 or 2.4) / math.max(sx, sy, sz)
		local tall = long and 2.6 or side
		local P, axes = boxed and table.create(nv), { {}, {}, {} }
		local function boxUV(i, ax)
			local id = axes[ax][i]
			if not id then
				local p = P[i]
				id = em:AddUV(ax == 1 and Vector2.new(p.Z * side, p.Y * tall) or ax == 2 and Vector2.new(p.X * side, p.Z * side) or Vector2.new(p.X * side, p.Y * tall))
				axes[ax][i] = id
			end
			return id
		end
		for i = 0, nv - 1 do
			local o = off + i * 6
			local at = Vector3.new((r16(b, o) / 65535 - 0.5) * sx, (r16(b, o + 2) / 65535 - 0.5) * sy, (r16(b, o + 4) / 65535 - 0.5) * sz * flip)
			V[i + 1] = em:AddVertex(at)
			if boxed then
				P[i + 1] = at
			end
			local q = pn + i * 3
			NO[i + 1] = em:AddNormal(Vector3.new(ri8(b, q) / 127, ri8(b, q + 1) / 127, ri8(b, q + 2) / 127 * flip))
			local s = r8(b, pc + i)
			local c = shades[s]
			if not c then
				local g = math.min(1, s / 200)
				c = em:AddColor(Color3.new(g, g, g), 1)
				shades[s] = c
			end
			CO[i + 1] = c
			if eye then
				local uv = Vector2.new(r16(b, pu + i * 4) / 65535, r16(b, pu + i * 4 + 2) / 65535)
				UV[i + 1] = em:AddUV(uv)
				local d = (uv - Vector2.new(0.5, 0.5)).Magnitude -- the middle of the pupil
				if d < off0 then
					gaze, off0 = at, d
				end
			end
			if i % 400 == 399 then
				Models.breathe()
			end
		end
		local pi = off + nv * (eye and 14 or 10)
		for i = 0, nt - 1 do
			local o = pi + i * 6
			local a, c, d = r16(b, o) + 1, r16(b, o + 2) + 1, r16(b, o + 4) + 1
			if mirrored then
				c, d = d, c
			end
			local f = em:AddTriangle(V[a], V[c], V[d])
			em:SetFaceNormals(f, { NO[a], NO[c], NO[d] })
			em:SetFaceColors(f, { CO[a], CO[c], CO[d] })
			if eye then
				em:SetFaceUVs(f, { UV[a], UV[c], UV[d] })
			elseif boxed then
				local n = (P[c] - P[a]):Cross(P[d] - P[a])
				local x, y, z = math.abs(n.X), math.abs(n.Y), math.abs(n.Z)
				local ax = (x >= y and x >= z) and 1 or (y >= z) and 2 or 3
				em:SetFaceUVs(f, { boxUV(a, ax), boxUV(c, ax), boxUV(d, ax) })
			end
			if i % 400 == 399 then
				Models.breathe()
			end
		end
	end)
	if not em then
		return nil
	end
	local mp = AssetService:CreateMeshPartAsync(Content.fromObject(em), { CollisionFidelity = Enum.CollisionFidelity.Box, RenderFidelity = Enum.RenderFidelity.Automatic })
	Models.dress(mp)
	mp.Material = SURFACE[mat] or M.SmoothPlastic
	mp.Reflectance = SHINE[mat] or 0
	local alpha = Index.Materials[mat][4]
	mp.Transparency = 1 - alpha
	mp.CastShadow = alpha == 1 or mat == "MEMBRANE"
	mp.Name = mat
	mp:SetAttribute("Gaze", gaze and gaze.Magnitude > 0 and gaze.Unit or nil)
	if GRAIN[mat] and GRAIN[mat] ~= "skin" then
		mp.TextureContent = grain(GRAIN[mat])
	end
	if alpha == 1 then
		gloss(mp, mat:sub(1, 7) == "EYEBALL" and 0.06 or ROUGH[mat])
	end
	mp.DoubleSided = OPEN[mat] or math.min(sx, sy, sz) < 0.09 * math.max(sx, sy, sz)
	return mp, em
end

function Models.dress(p)
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Massless = true
end

-- A picture that nothing on screen uses is dropped by the graphics card and comes back black.
-- So every picture is also worn by a speck far below the world.
local speck
local function hold(img)
	keep[#keep + 1] = img
	local content = Content.fromObject(img)
	if not speck then
		local em = Models.compact(1, function(em)
			local v = { em:AddVertex(Vector3.zero), em:AddVertex(Vector3.xAxis), em:AddVertex(Vector3.yAxis) }
			local f = em:AddTriangle(v[1], v[2], v[3])
			em:SetFaceUVs(f, { em:AddUV(Vector2.zero), em:AddUV(Vector2.xAxis), em:AddUV(Vector2.yAxis) })
		end)
		if not em then
			return content
		end
		keep[#keep + 1] = em
		speck = AssetService:CreateMeshPartAsync(Content.fromObject(em))
		Models.dress(speck)
		speck.Name = "PictureHolder"
		speck.CastShadow = false
	end
	local p = speck:Clone()
	p.Size = Vector3.one * 0.05
	p.CFrame = CFrame.new(#keep, -450, 0)
	p.TextureContent = content
	p.Parent = workspace.CurrentCamera
	return content
end

------------------------------------------------------------------ fine grain for bone, horn, shell and flesh
local function wrapNoise(x, y, n, k)
	-- Noise that repeats every n steps, so the picture tiles.
	local a, b = x / n * math.pi * 2, y / n * math.pi * 2
	return math.noise(math.cos(a) * n / 6.28 + k, math.sin(a) * n / 6.28 + math.cos(b) * n / 6.28, math.sin(b) * n / 6.28 - k) * 1.6
end
local HEIGHT = {
	bone = function(u, v) -- tiny pits and long cracks
		local pit = math.max(0, wrapNoise(u * 14, v * 14, 14, 3) - 0.35)
		local crack = math.max(0, 1 - math.abs(wrapNoise(u * 5, v * 2, 5, 9) + wrapNoise(u * 12, v * 5, 12, 4) * 0.15) * 14)
		return wrapNoise(u * 6, v * 3, 6, 1) * 0.3 - pit * 1.6 - crack * 0.5, 0.22
	end,
	horn = function(u, v) -- growth rings
		local w = v * 6 + wrapNoise(u * 4, v * 4, 4, 2) * 0.35
		return (1 - (w - math.floor(w))) * 0.8 + wrapNoise(u * 16, v * 3, 16, 5) * 0.35, 0.2
	end,
	chitin = function(u, v) -- small dimples on smooth plates
		return -math.max(0, wrapNoise(u * 10, v * 10, 10, 6) - 0.1) * 1.3 + wrapNoise(u * 3, v * 3, 3, 7) * 0.4, 0.16
	end,
	leaf = function(u, v) -- overlapping little leaves
		local best, near = 9, 9
		local x, y = u * 7, v * 7
		for i = -1, 1 do
			for j = -1, 1 do
				local a, b = math.floor(x) + i, math.floor(y) + j
				local s = math.sin((a % 7) * 12.99 + (b % 7) * 78.23) * 43758.5
				local s2 = math.sin((a % 7) * 39.3 + (b % 7) * 11.1) * 24634.6
				local dx, dy = x - a - (s - math.floor(s)), y - b - (s2 - math.floor(s2))
				local d = math.sqrt(dx * dx + dy * dy * 0.6)
				if d < best then
					best, near = d, best
				elseif d < near then
					near = d
				end
			end
		end
		return (near - best) * 1.1 - best * 0.8, 0.45
	end,
	flesh = function(u, v) -- wet folds
		return math.abs(wrapNoise(u * 5, v * 8, 5, 8)) * 1.4 + wrapNoise(u * 14, v * 14, 14, 2) * 0.25, 0.22
	end,
}
local grains = {}
function grain(name)
	if not grains[name] then
		local N, f = 64, HEIGHT[name]
		local h, power = {}, nil
		for y = 0, N - 1 do
			for x = 0, N - 1 do
				h[y * N + x], power = f(x / N, y / N)
			end
			Models.breathe()
		end
		local buf = buffer.create(N * N * 4)
		for y = 0, N - 1 do
			for x = 0, N - 1 do
				-- Light from the upper left, and darker in the pits.
				local here = h[y * N + x]
				local lit = here - h[(y - 1) % N * N + (x - 1) % N]
				local v = math.clamp(0.9 + lit * power * 1.6 + here * power * 0.7, 0.35, 1)
				buffer.writeu32(buf, (y * N + x) * 4, 0xFF000000 + math.floor(v * 255) * 65793)
			end
		end
		local img = AssetService:CreateEditableImage({ Size = Vector2.new(N, N) })
		img:WritePixelsBuffer(Vector2.zero, Vector2.new(N, N), buf)
		grains[name] = hold(img)
	end
	return grains[name]
end

-- Makes a surface wet, polished or dull.
local glosses = {}
function gloss(part, rough)
	if not rough then
		return
	end
	local ok, look = pcall(function()
		if not glosses[rough] then
			local v = math.floor(rough * 255)
			local buf = buffer.create(8 * 8 * 4)
			for i = 0, 63 do
				buffer.writeu32(buf, i * 4, 0xFF000000 + v * 65793)
			end
			local img = AssetService:CreateEditableImage({ Size = Vector2.new(8, 8) })
			img:WritePixelsBuffer(Vector2.zero, Vector2.new(8, 8), buf)
			glosses[rough] = AssetService:CreateSurfaceAppearanceAsync({ RoughnessMap = hold(img) })
		end
		return glosses[rough]:Clone()
	end)
	if ok and look then
		look.Parent = part
	end
end
Models.gloss = gloss

------------------------------------------------------------------ eyeballs: painted iris, pupil and veins
local eyes = {}
local function eyeImage(kind, color)
	local r, g, bl = math.floor(color.R * 7 + 0.5) / 7, math.floor(color.G * 7 + 0.5) / 7, math.floor(color.B * 7 + 0.5) / 7
	local key = kind .. r .. "," .. g .. "," .. bl
	if eyes[key] then
		return eyes[key]
	end
	local N = 128
	local buf = buffer.create(N * N * 4)
	local P = N / 2 / 1.7
	local ir = 0.64 * P
	for y = 0, N - 1 do
		for x = 0, N - 1 do
			local dx, dy = x + 0.5 - N / 2, y + 0.5 - N / 2
			local d, a = math.sqrt(dx * dx + dy * dy), math.atan2(dy, dx)
			local R, G, B
			if d < ir then
				local f = d / ir
				local fib = math.noise(a * 9, f * 2.2, 3) * 0.5 + math.noise(a * 23, f * 3, 9) * 0.4
				local v = (f < 0.8 and 0.62 + 0.5 * f or 1.02 - (f - 0.8) * 4.4) * (1 + fib)
				R, G, B = r * v * 1.25 + 0.02, g * v * 1.25 + 0.02, bl * v * 1.25 + 0.02
				local p
				if kind == "SLIT" then
					p = math.sqrt((dx / (ir * 0.86)) ^ 2 + (dy / (ir * 0.16)) ^ 2)
				elseif kind == "GOAT" then
					p = math.sqrt((dx / (ir * 0.24)) ^ 2 + (dy / (ir * 0.62)) ^ 2)
				else
					p = f / 0.42
				end
				local k = math.clamp((p - 0.92) * 8, 0.01, 1)
				R, G, B = R * k, G * k, B * k
			else
				local t = math.clamp((d - ir) / (N / 2 - ir), 0, 1)
				R, G, B = 0.84 - 0.4 * t, 0.78 - 0.55 * t, 0.68 - 0.5 * t
				if math.abs(math.noise(a * 7 + math.sin(d * 0.3) * 0.35, d * 0.03, 5)) < 0.035 + 0.05 * t then
					R, G, B = R * 0.8, G * 0.45, B * 0.45
				end
			end
			buffer.writeu32(buf, (y * N + x) * 4, 0xFF000000 + math.floor(math.clamp(B, 0, 1) * 255) * 65536 + math.floor(math.clamp(G, 0, 1) * 255) * 256 + math.floor(math.clamp(R, 0, 1) * 255))
		end
	end
	local img = AssetService:CreateEditableImage({ Size = Vector2.new(N, N) })
	img:WritePixelsBuffer(Vector2.zero, Vector2.new(N, N), buf)
	eyes[key] = hold(img)
	return eyes[key]
end

------------------------------------------------------------------ skin patterns for bodies
local skins = {}
-- shrink 2 or 4 gives a softer, smaller picture for creatures seen from further away (no flicker).
function Models.skin(name, shrink)
	local rec = Index.Skins[name] or Index.Skins.scales
	shrink = shrink or 1
	local key = (name or "") .. shrink
	if not skins[key] then
		local S, N = Index.SkinSize, Index.SkinSize / shrink
		local b, o = chunk(rec[1]), rec[2]
		local buf = buffer.create(N * N * 4)
		for i = 0, N * N - 1 do
			local x, y, sum = i % N * shrink, math.floor(i / N) * shrink, 0
			for dy = 0, shrink - 1 do
				for dx = 0, shrink - 1 do
					sum += buffer.readu8(b, o + (y + dy) * S + x + dx)
				end
			end
			buffer.writeu32(buf, i * 4, 0xFF000000 + math.min(255, math.floor(sum / shrink / shrink * 1.25)) * 65793)
		end
		local img = AssetService:CreateEditableImage({ Size = Vector2.new(N, N) })
		img:WritePixelsBuffer(Vector2.zero, Vector2.new(N, N), buf)
		skins[key] = hold(img)
	end
	return skins[key]
end

-- A rounded block of the same size and color, for games where real meshes are switched off.
local function simple(rec)
	local p = Instance.new("Part")
	Models.dress(p)
	p.Name = rec[1]
	p.Size = Vector3.new(rec[6], rec[7], rec[8])
	p.Material = SURFACE[rec[1]] or M.SmoothPlastic
	p.Transparency = 1 - Index.Materials[rec[1]][4]
	local m = Instance.new("SpecialMesh")
	m.MeshType = Enum.MeshType.Sphere
	m.Parent = p
	return p
end

------------------------------------------------------------------ getting a model
local making = {}

-- Returns a list of { part, size, center } in web units. May wait while meshes are built.
-- tint: body, pattern, leaf, coral, egg, fruit, algae, paint (Color3 each).
function Models.get(name, tint, mirrored)
	local recs = Index.Models[name]
	local out = {}
	if not recs then
		warn("Primordia: no model called", name)
		return out
	end
	tint = tint or {}
	mirrored = mirrored and not Index.Even[name]
	for i, rec in ipairs(recs) do
		local key = name .. i .. (mirrored and "m" or "")
		while making[key] do
			task.wait()
		end
		local base = made[key]
		if not base and Models.available then
			making[key] = true
			local ok, part, mesh = pcall(buildMesh, rec, mirrored, name == "limb" or name == "tentseg" or name == "bonelimb")
			making[key] = nil
			if not ok then
				error(part)
			elseif part then
				base = { part = part, mesh = mesh, uses = 0, last = 0 }
				made[key] = base
			end
		end
		local p
		if base then
			p = base.part:Clone()
			base.uses += 1
			p.Destroying:Once(function()
				base.uses -= 1
				base.last = os.clock()
			end)
		else
			p = simple(rec)
		end
		local mat = rec[1]
		if mat:sub(1, 7) == "EYEBALL" and base then
			local kind = mat:sub(9)
			p.TextureContent = eyeImage(kind, kind == "SLIT" and Color3.fromRGB(224, 176, 32) or kind == "GOAT" and Color3.fromRGB(88, 200, 176) or tint.pattern or Color3.fromRGB(176, 122, 48))
			p.Color = Color3.new(1, 1, 1)
			p.Reflectance = 0.03
		else
			p.Color = tintOf(mat, tint)
			if base and GRAIN[mat] == "skin" then
				p.TextureContent = Models.skin(tint.skin or "leather", 4)
				p.Color = Models.lift(p.Color, 1.05)
			elseif mat == "LEAF" then
				p.Color = Models.lift(p.Color, 1.05)
			end
		end
		out[i] = { part = p, mesh = base and base.mesh, size = Vector3.new(rec[6], rec[7], rec[8]), center = Vector3.new(rec[9], rec[10], mirrored and -rec[11] or rec[11]) }
	end
	-- An eye with lids sits in a socket of skin, so its back never shows below the lower lid.
	local lid, ball
	for i, rec in ipairs(recs) do
		lid = lid or rec[1] == "BODY"
		ball = rec[1]:sub(1, 7) == "EYEBALL" and out[i] or ball
	end
	local gaze = ball and ball.part:GetAttribute("Gaze")
	if lid and gaze and math.min(ball.size.X, ball.size.Y, ball.size.Z) > 0.85 * math.max(ball.size.X, ball.size.Y, ball.size.Z) then
		local d = math.max(ball.size.X, ball.size.Y, ball.size.Z)
		local p = Instance.new("Part")
		Models.dress(p)
		p.Shape, p.Name, p.Material, p.Color = Enum.PartType.Ball, "BODY", M.SmoothPlastic, Models.lift(tintOf("BODY", tint), 0.9)
		out[#out + 1] = { part = p, size = Vector3.one * d, center = ball.center - gaze * d * 0.075 }
	end
	return out
end

-- Total height of a model above its base, in web units.
function Models.top(name)
	local h = 0
	for _, rec in ipairs(Index.Models[name] or {}) do
		h = math.max(h, rec[10] + rec[7] / 2)
	end
	return h
end

return Models
