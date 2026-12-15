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
	BONE = M.Limestone, IVORY = M.SmoothPlastic, FOSSIL = M.Limestone, SHELL = M.Marble, EGG = M.SmoothPlastic, HORN = M.Marble, BEAK = M.SmoothPlastic,
	KERATIN = M.SmoothPlastic, HOOF = M.SmoothPlastic, ANTLER = M.Limestone, CHITIN = M.SmoothPlastic, MOUTH = M.SmoothPlastic, TONGUE = M.SmoothPlastic, MEAT = M.SmoothPlastic,
	BODY = M.Leather, BODY_DARK = M.Leather, PATTERN = M.Leather, CORAL = M.Sandstone, SNOW = M.Snow, BASALT = M.Basalt, CACTUS = M.Leather,
	BARK = M.Wood, TWIG = M.Wood, ROCK = M.Rock, STONE = M.Slate, ARMOR = M.Slate, ICE = M.Ice, MOSS = M.Plaster, WOOL = M.Plaster, FUR = M.Plaster, NEST_SOFT = M.Plaster,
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
local SHINE = { PUPIL = 0.25, EYE_WHITE = 0.1, COMPOUND = 0.2, CRYSTAL = 0.1, BEAK = 0.04, KERATIN = 0.04, CHITIN = 0.06, SAC = 0.05, TONGUE = 0.03 }

function Models.shade(c, amt)
	if amt < 0 then
		return Color3.new(c.R * (1 + amt), c.G * (1 + amt), c.B * (1 + amt))
	end
	return c:Lerp(Color3.new(1, 1, 1), amt)
end
local shade = Models.shade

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

local keep = {} -- images vanish from the screen if these are collected
Models.keep = keep

-- Build one surface of one model. mirrored flips it sideways (Z).
local function buildMesh(rec, mirrored)
	local mat, ci, off, nv, nt = rec[1], rec[2], rec[3], rec[4], rec[5]
	local sx, sy, sz = rec[6], rec[7], rec[8]
	local b = chunk(ci)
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
		for i = 0, nv - 1 do
			local o = off + i * 6
			V[i + 1] = em:AddVertex(Vector3.new((r16(b, o) / 65535 - 0.5) * sx, (r16(b, o + 2) / 65535 - 0.5) * sy, (r16(b, o + 4) / 65535 - 0.5) * sz * flip))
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
				UV[i + 1] = em:AddUV(Vector2.new(r16(b, pu + i * 4) / 65535, r16(b, pu + i * 4 + 2) / 65535))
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
	mp.DoubleSided = mat == "MEMBRANE" or mat == "LEAF" or mat == "FROND" or mat == "ALGAE" or mat == "CAMO" or math.min(sx, sy, sz) < 0.09 * math.max(sx, sy, sz)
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
			buffer.writeu32(buf, i * 4, 0xFF000000 + math.floor(sum / shrink / shrink) * 65793)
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
			local ok, part, mesh = pcall(buildMesh, rec, mirrored)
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
		end
		out[i] = { part = p, size = Vector3.new(rec[6], rec[7], rec[8]), center = Vector3.new(rec[9], rec[10], mirrored and -rec[11] or rec[11]) }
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
