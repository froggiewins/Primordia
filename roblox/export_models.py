"""Packs the web version's 3D models, part list, scenery lists and skin patterns for Roblox.

    python roblox/export_models.py      (needs numpy)

Reads  models/primordia_parts.glb  and  src/primordia.src.html
Writes roblox/src/shared/Models/*.lua  (mesh data the game turns into real meshes while it runs)
       roblox/src/shared/Catalog.lua   (parts, where they go on a body, and biome scenery)
Run build_place.py afterwards.
"""
import base64
import glob
import heapq
import json
import os
import re
import struct

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
OUT = os.path.join(HERE, "src", "shared", "Models")
CHUNK = 138000  # bytes per module, so each stays under Studio's 200,000 character script limit

# How strongly each surface varies in shade, as in the web version's materials.
VARY = {"scales": .34, "leather": .36, "bone": .6, "horn": .4, "flesh": .3, "fur": .4, "warty": .4,
        "smooth": .42, "rock": .4, "bark": .5, "membrane": .3, "leaf": .35}
KOF = dict(BODY='scales', BODY_DARK='scales', PATTERN='scales', BONE='bone', IVORY='bone', FOSSIL='bone', SHELL='bone',
           EGG='bone', HORN='horn', BEAK='horn', KERATIN='horn', HOOF='horn', ANTLER='horn', CHITIN='horn', MOUTH='flesh',
           TONGUE='flesh', MEAT='flesh', FAT='flesh', PAD='flesh', NOSE='flesh', SAC='flesh', TOXIN='flesh', FUNGUS='flesh',
           ORGANELLE='flesh', REGEN='flesh', FRUIT='flesh', FUR='fur', BALEEN='fur', NEST_SOFT='fur', CORAL='warty',
           ICE='smooth', SNOW='fur', BASALT='rock', MOSS='fur', CACTUS='leather', WOOL='fur', TWIG='bark', BARK='bark',
           ROCK='rock', STONE='rock', ARMOR='rock', MEMBRANE='membrane', LEAF='leaf', CAMO='leaf', FROND='leaf', ALGAE='leaf')


def noise3(p, seed=0):
    i = np.floor(p).astype(np.int64)
    f = p - i
    u = f * f * (3 - 2 * f)

    def h(dx, dy, dz):
        n = (i[:, 0] + dx) * 374761393 + (i[:, 1] + dy) * 668265263 + (i[:, 2] + dz) * 1442695041 + seed * 7919
        n = (n ^ (n >> 13)) * 1274126177 & 0xFFFFFFFF
        return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0

    r = 0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (u[:, 0] if dx else 1 - u[:, 0]) * (u[:, 1] if dy else 1 - u[:, 1]) * (u[:, 2] if dz else 1 - u[:, 2])
                r = r + w * h(dx, dy, dz)
    return r


def load_glb(path):
    b = open(path, "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + n])
    data = b[28 + n:]
    types = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
    comps = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}

    def acc(i):
        a = j["accessors"][i]
        v = j["bufferViews"][a["bufferView"]]
        t, c = types[a["componentType"]], comps[a["type"]]
        off = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        size = np.dtype(t).itemsize * c
        stride = v.get("byteStride", size)
        if stride == size:
            x = np.frombuffer(data, t, a["count"] * c, off).reshape(-1, c)
        else:
            x = np.stack([np.frombuffer(data, t, c, off + k * stride) for k in range(a["count"])])
        if a.get("normalized"):
            x = x / np.iinfo(t).max
        return x

    return j, acc


def matrix(n):
    if "matrix" in n:
        return np.array(n["matrix"], float).reshape(4, 4).T
    x, y, z, w = n.get("rotation", [0, 0, 0, 1])
    s = n.get("scale", [1, 1, 1])
    r = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                  [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                  [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
    m = np.eye(4)
    m[:3, :3] = r * np.array(s)
    m[:3, 3] = n.get("translation", [0, 0, 0])
    return m


def models():
    j, acc = load_glb(os.path.join(ROOT, "models", "primordia_parts.glb"))
    mats = [m["name"] for m in j["materials"]]
    out = {}
    for ri in j["scenes"][j.get("scene", 0)]["nodes"]:
        root = j["nodes"][ri]
        if not root["name"].startswith("P_"):
            continue
        groups = {}

        def walk(ni, m):
            n = j["nodes"][ni]
            if "mesh" in n:
                nm = np.linalg.inv(m[:3, :3]).T
                for pr in j["meshes"][n["mesh"]]["primitives"]:
                    a = pr["attributes"]
                    mat = mats[pr["material"]]
                    pos = acc(a["POSITION"]).astype(float) @ m[:3, :3].T + m[:3, 3]
                    nor = acc(a["NORMAL"]).astype(float) @ nm.T
                    nor /= np.maximum(np.linalg.norm(nor, axis=1, keepdims=True), 1e-9)
                    occ = acc(a["_OCC"]).astype(float).reshape(-1) if "_OCC" in a else np.zeros(len(pos))
                    uv = acc(a["TEXCOORD_0"]).astype(float) if mat.startswith("EYEBALL") and "TEXCOORD_0" in a else None
                    idx = acc(pr["indices"]).reshape(-1, 3).astype(np.int64)
                    if np.linalg.det(m[:3, :3]) < 0:
                        idx = idx[:, ::-1]
                    groups.setdefault(mat, []).append((pos, nor, occ, uv, idx))
            for c in n.get("children", []):
                walk(c, m @ matrix(j["nodes"][c]))

        walk(ri, np.eye(4))
        out[root["name"][2:]] = groups
    colors = {}
    for m in j["materials"]:
        c = m["pbrMetallicRoughness"].get("baseColorFactor", [1, 1, 1, 1])
        colors[m["name"]] = [round(v, 3) for v in c[:3]] + [round(c[3], 2), 1 if any(m.get("emissiveFactor", [0])) else 0]
    return out, colors


def simplify(P, I, target):
    """Edge collapse with quadric errors. Joins equal positions first; returns new positions and triangles."""
    key = np.round(P / max(1e-9, (P.max(0) - P.min(0)).max()) * 20000).astype(np.int64)
    _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    inv = inv.reshape(-1)
    pos = [tuple(v) for v in P[first].tolist()]
    tri = inv[I]
    tri = tri[(tri[:, 0] != tri[:, 1]) & (tri[:, 1] != tri[:, 2]) & (tri[:, 0] != tri[:, 2])]
    faces = [list(f) for f in tri.tolist()]
    at = [set() for _ in pos]
    Q = [[0.] * 10 for _ in pos]

    def plane(a, b, c):
        ux, uy, uz = b[0] - a[0], b[1] - a[1], b[2] - a[2]
        vx, vy, vz = c[0] - a[0], c[1] - a[1], c[2] - a[2]
        x, y, z = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
        return x, y, z, (x * x + y * y + z * z) ** .5

    def add(q, n, p, w):
        x, y, z = n
        d = -(x * p[0] + y * p[1] + z * p[2])
        for k, v in enumerate((x * x, x * y, x * z, x * d, y * y, y * z, y * d, z * z, z * d, d * d)):
            q[k] += v * w

    edges = {}
    for fi, f in enumerate(faces):
        a, b, c = (pos[v] for v in f)
        x, y, z, l = plane(a, b, c)
        for v in f:
            at[v].add(fi)
        if l > 0:
            for v in f:
                add(Q[v], (x / l, y / l, z / l), a, l)
        for k in range(3):
            e = (f[k], f[(k + 1) % 3])
            edges.setdefault((min(e), max(e)), []).append((x, y, z, l))
    for (u, v), fs in edges.items():  # hold open borders in place
        if len(fs) == 1 and fs[0][3] > 0:
            x, y, z, l = fs[0]
            a, b = pos[u], pos[v]
            e = (b[0] - a[0], b[1] - a[1], b[2] - a[2])
            n = (e[1] * z - e[2] * y, e[2] * x - e[0] * z, e[0] * y - e[1] * x)
            m = sum(q * q for q in n) ** .5
            if m > 0:
                for w in (u, v):
                    add(Q[w], tuple(q / m for q in n), a, l * 4)

    def err(q, p):
        x, y, z = p
        return (q[0] * x * x + 2 * q[1] * x * y + 2 * q[2] * x * z + 2 * q[3] * x + q[4] * y * y + 2 * q[5] * y * z + 2 * q[6] * y
                + q[7] * z * z + 2 * q[8] * z + q[9])

    def best(u, v):
        q = [a + b for a, b in zip(Q[u], Q[v])]
        a, b = pos[u], pos[v]
        mid = tuple((i + j) / 2 for i, j in zip(a, b))
        cand = [a, b, mid]
        xx, xy, xz, xd, yy, yz, yd, zz, zd, _ = q
        c0, c1, c2 = yy * zz - yz * yz, xz * yz - xy * zz, xy * yz - xz * yy
        det = xx * c0 + xy * c1 + xz * c2
        if abs(det) > 1e-6 * (xx + yy + zz) ** 3:
            s = (-(c0 * xd + c1 * yd + c2 * zd) / det, -(c1 * xd + (xx * zz - xz * xz) * yd + (xy * xz - xx * yz) * zd) / det,
                 -(c2 * xd + (xy * xz - xx * yz) * yd + (xx * yy - xy * xy) * zd) / det)
            L = sum((i - j) ** 2 for i, j in zip(a, b))
            if sum((i - j) ** 2 for i, j in zip(s, mid)) < L:
                cand.append(s)
        w = min(cand, key=lambda p: err(q, p))
        L = sum((i - j) ** 2 for i, j in zip(a, b))
        return max(0, err(q, w)) + 1e-7 * L * (q[0] + q[4] + q[7]), w

    ver = [0] * len(pos)
    heap = []

    def push(u, v):
        c, w = best(u, v)
        heapq.heappush(heap, (c, u, v, ver[u], ver[v], w))

    for u, v in edges:
        push(u, v)
    alive = len(faces)
    while alive > target and heap:
        c, u, v, a, b, w = heapq.heappop(heap)
        if ver[u] != a or ver[v] != b:
            continue
        shared = at[u] & at[v]
        nu = {x for f in at[u] for x in faces[f]} - {u, v}
        nv = {x for f in at[v] for x in faces[f]} - {u, v}
        if not shared or len(nu & nv) != len(shared) or len(nu | nv) < 4:
            continue
        ok = True
        for s, f in [(u, f) for f in at[u] - shared] + [(v, f) for f in at[v] - shared]:
            o = [pos[x] for x in faces[f]]
            n = [w if x == s else pos[x] for x in faces[f]]
            x, y, z, l = plane(*o)
            X, Y, Z, M = plane(*n)
            if x * X + y * Y + z * Z < .3 * l * M or M <= 1e-12:
                ok = False
                break
        if not ok:
            continue
        for f in shared:
            for x in faces[f]:
                at[x].discard(f)
            faces[f] = None
        alive -= len(shared)
        for f in at[v]:
            faces[f] = [u if x == v else x for x in faces[f]]
        at[u] |= at[v]
        at[v] = set()
        pos[u] = w
        Q[u] = [i + j for i, j in zip(Q[u], Q[v])]
        ver[u] += 1
        ver[v] = -1
        for x in nu | nv:
            push(u, x)
    left = np.array([f for f in faces if f], dtype=np.int64)
    used, left = np.unique(left, return_inverse=True)
    return np.array(pos)[used], left.reshape(-1, 3)


def lighter(gs, share):
    """The same surface with fewer triangles: soft normals, shading and eye coordinates carried over."""
    off, P, O, U, I = 0, [], [], [], []
    for pos, _, occ, uv, idx in gs:
        P.append(pos); O.append(occ); I.append(idx + off)
        U.append(uv if uv is not None else np.zeros((len(pos), 2)))
        off += len(pos)
    P, O, U, I = np.concatenate(P), np.concatenate(O), np.concatenate(U), np.concatenate(I)
    S, T = simplify(P, I, int(len(I) * share))
    fn = np.cross(S[T[:, 1]] - S[T[:, 0]], S[T[:, 2]] - S[T[:, 0]])
    un = fn / np.maximum(np.linalg.norm(fn, axis=1, keepdims=True), 1e-12)
    around = [[] for _ in S]
    for i, f in enumerate(T):
        for v in f:
            around[v].append(i)
    nor = np.zeros((len(T), 3, 3))
    for v, fs in enumerate(around):
        fs = np.array(fs, dtype=np.int64)
        near = (un[fs] @ un[fs].T) > .55  # creases sharper than this stay sharp
        m = near.astype(float) @ fn[fs]
        m /= np.maximum(np.linalg.norm(m, axis=1, keepdims=True), 1e-12)
        for i, n in zip(fs, m):
            nor[i, list(T[i]).index(v)] = n
    occ, uv = np.zeros(len(S)), np.zeros((len(S), 2))
    for k in range(0, len(S), 500):
        d = ((S[k:k + 500, None] - P[None]) ** 2).sum(2)
        near = np.argpartition(d, 3, axis=1)[:, :4] if d.shape[1] > 4 else np.argsort(d, axis=1)
        w = 1 / (np.take_along_axis(d, near, 1) + 1e-8)
        w /= w.sum(1, keepdims=True)
        occ[k:k + 500] = (O[near] * w).sum(1)
        uv[k:k + 500] = (U[near] * w[..., None]).sum(1)
    c = T.reshape(-1)
    return [(S[c], nor.reshape(-1, 3), occ[c], uv[c], np.arange(len(c)).reshape(-1, 3))]


def trim(groups, share=.2):
    """Roblox shares one small triangle budget between everything on screen, so heavy models are made lighter."""
    n = sum(len(g[4]) for gs in groups.values() for g in gs)
    want = n if n <= 450 else 340 + (n - 450) * share
    if want >= n:
        return groups
    return {m: lighter(gs, want / n) if sum(len(g[4]) for g in gs) > 40 else gs for m, gs in groups.items()}


def same_mirrored(groups):
    """True if the model looks the same flipped sideways, so one mesh can serve both sides."""
    P = np.concatenate([g[0] for gs in groups.values() for g in gs])
    P = P[:: max(1, len(P) // 1500)]
    size = np.linalg.norm(P.max(0) - P.min(0))
    F = P * [1, 1, -1]
    far = max(np.sqrt(((F[k:k + 300, None] - P[None]) ** 2).sum(2).min(1)).max() for k in range(0, len(F), 300))
    return far < size * .06


def pack(groups):
    """One model: a list of (material, bytes, vertex count, triangle count, size, center)."""
    res = []
    for mat, gs in groups.items():
        off, P, N, O, U, I = 0, [], [], [], [], []
        for pos, nor, occ, uv, idx in gs:
            P.append(pos); N.append(nor); O.append(occ); I.append(idx + off)
            U.append(uv if uv is not None else np.zeros((len(pos), 2)))
            off += len(pos)
        P, N, O, U, I = np.concatenate(P), np.concatenate(N), np.concatenate(O), np.concatenate(U), np.concatenate(I)
        lo, hi = P.min(0), P.max(0)
        size = np.maximum(hi - lo, 1e-3)
        cen = (hi + lo) / 2
        v = VARY.get(KOF.get(mat), 0)
        vary = (noise3(P * 6, 1) - .5) * .6 + (noise3(P * 17, 2) - .5) * .4 + (noise3(P * 2.2, 3) - .5) * .5
        shade = (1 - .62 * np.clip(O, 0, 1)) * (1 + v * vary * 1.3)
        shade = np.clip(shade * 200, 0, 255).round().astype(np.uint8)  # 200 = full brightness
        qp = np.clip(((P - cen) / size + .5) * 65535, 0, 65535).round().astype(np.uint16)
        qn = np.clip(N * 127, -127, 127).round().astype(np.int8)
        eye = mat.startswith("EYEBALL")
        qu = np.clip(U * 65535, 0, 65535).round().astype(np.uint16)
        rec = np.concatenate([qp.astype(np.int64), qn.astype(np.int64), shade[:, None].astype(np.int64), qu.astype(np.int64)], 1)
        uniq, inv = np.unique(rec, axis=0, return_inverse=True)
        inv = inv.reshape(-1)
        tri = inv[I]
        ok = (tri[:, 0] != tri[:, 1]) & (tri[:, 1] != tri[:, 2]) & (tri[:, 0] != tri[:, 2])
        tri = tri[ok]
        assert len(uniq) < 65536 and len(tri) <= 20000, (mat, len(uniq), len(tri))
        b = uniq[:, 0:3].astype("<u2").tobytes() + uniq[:, 3:6].astype(np.int8).tobytes() + uniq[:, 6].astype(np.uint8).tobytes()
        if eye:
            b += uniq[:, 7:9].astype("<u2").tobytes()
        b += tri.astype("<u2").tobytes()
        res.append((mat, b, len(uniq), len(tri), size, cen))
    return res


def footprint(groups):
    P = np.concatenate([g[0] for gs in groups for g in gs])
    top = max(0, P[:, 1].max())
    cut = min(.1, top * .2)
    low = P[P[:, 1] < cut]
    rx = np.abs(low[:, 0]).max() if len(low) else 0
    rz = np.abs(low[:, 2]).max() if len(low) else 0
    return [float(np.clip(rx, .02, .45)), float(np.clip(rz, .02, .45)), float(top)]


# ------------------------------------------------------------------ skin patterns (same formulas as the web version)
N = 256


def skins():
    T = np.zeros(65536)
    for i in range(65536):
        h = (i + 1) * 0x9E3779B1 & 0xFFFFFFFF
        h ^= h >> 15
        h = h * 0x85EBCA6B & 0xFFFFFFFF
        h ^= h >> 13
        T[i] = h / 4294967296
    sst = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))

    def g(a, b, px, py, s):
        return T[((a % px) * 157 + (b % py) * 6133 + s * 911) & 65535]

    def noiseP(x, y, px, py, s=0):
        xi, yi = np.floor(x).astype(np.int64), np.floor(y).astype(np.int64)
        fx, fy = x - xi, y - yi
        u, v = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
        a, b, c, d = g(xi, yi, px, py, s), g(xi + 1, yi, px, py, s), g(xi, yi + 1, px, py, s), g(xi + 1, yi + 1, px, py, s)
        return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v

    def fbm(x, y, n, o=4, s=0):
        a, t, w = .5, 0, 0
        for k in range(o):
            t = t + a * noiseP(x * n, y * n, n, n, s + k)
            w += a; a *= .5; n *= 2
        return t / w

    def cells(x, y, n, s=0, jit=.85):
        x, y = x * n, y * n
        xi, yi = np.floor(x).astype(np.int64), np.floor(y).astype(np.int64)
        a = np.full(x.shape, 9.); b = np.full(x.shape, 9.); idd = np.zeros(x.shape)
        for j in (-1, 0, 1):
            for i in (-1, 0, 1):
                cx, cy = xi + i, yi + j
                r1, r2 = g(cx, cy, n, n, s + 20), g(cx, cy, n, n, s + 21)
                d = np.hypot(cx + .5 + (r1 - .5) * jit - x, cy + .5 + (r2 - .5) * jit - y)
                near = d < a
                b = np.where(near, a, np.minimum(b, d))
                idd = np.where(near, r1, idd)
                a = np.where(near, d, a)
        return a, b, idd

    y, x = np.mgrid[0:N, 0:N] / N

    def scales():
        a, b, i = cells(x, y, 18, 1, .6)
        return sst(0, .42, b - a) * (.72 + .28 * i) + .12 * fbm(x, y, 32, 2)

    def leather():
        wx, wy = x + .03 * (fbm(x, y, 6, 3, 3) - .5), y + .03 * (fbm(x, y, 6, 3, 5) - .5)
        a, b, _ = cells(wx, wy, 17, 2, 1); c, d, _ = cells(wx, wy, 44, 4, 1)
        return .55 * sst(0, .2, b - a) + .28 * sst(0, .3, d - c) + .3 * fbm(x, y, 8, 4)

    def smooth():
        a, _, _ = cells(x, y, 46, 6, 1)
        return .62 - .3 * (1 - sst(.05, .24, a)) + .35 * fbm(x, y, 7, 5)

    def warty():
        a, _, i = cells(x, y, 11, 7, 1); c, _, _ = cells(x, y, 34, 8, 1)
        return .75 * (1 - sst(.08, .42, a)) * (.4 + .6 * i) + .3 * (1 - sst(.1, .5, c)) + .15 * fbm(x, y, 16, 3)

    def plated():
        a, b, _ = cells(x, y, 8, 9, .7); c, d, _ = cells(x, y, 34, 10, .8)
        return .7 * sst(.02, .16, b - a) + .16 * (1 - a) + .16 * sst(0, .35, d - c) + .14 * fbm(x, y, 12, 4)

    def fur():
        w = x + .035 * np.sin(y * 2 * np.pi * 2 + 3 * fbm(x, y, 4, 2))
        return .6 * noiseP(w * 48, y * 7, 48, 7, 1) + .4 * noiseP(w * 80, y * 11, 80, 11, 2)

    # cavity darkening and shade variation, as the web material applies them, plus a little relief light
    look = dict(scales=(scales, .34, .34, .62), leather=(leather, .36, .36, .8), smooth=(smooth, .42, .58, .38),
                warty=(warty, .4, .4, .85), plated=(plated, .3, .26, .9), fur=(fur, .4, .36, .9))
    res = {}
    for k, (fn, vary, cav, bump) in look.items():
        h = fn()
        h = (h - h.min()) / (h.max() - h.min())
        deep = 1 - sst(.08, .55, h)
        slope = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) + (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * .6
        lum = (1 + (cav - 1) * deep * .8) * (1 + vary * (h - .5) * .7) * np.clip(1 - slope * bump * 1.1, .55, 1.5)
        lum = 1 + (lum / lum.mean() - 1) * .5  # there is no bump shading here, so keep the lines soft
        lum *= .8
        res[k] = np.clip(lum * 255, 0, 255).round().astype(np.uint8).tobytes()
    return res


# ------------------------------------------------------------------ lists from the web source
def lua_obj(js):
    """A one-line JavaScript object literal to a Lua table (no functions in it)."""
    out, parts = [], re.split(r"('(?:[^'\\]|\\.)*')", js)
    for i, p in enumerate(parts):
        if i % 2:
            out.append(p)
        else:
            p = re.sub(r"(\w+):", r"\1=", p).replace("[", "{").replace("]", "}").replace("!0", "true")
            out.append(p)
    return "".join(out)


def catalog(feet):
    src = open(os.path.join(ROOT, "src", "primordia.src.html"), encoding="utf-8").read()
    parts = re.search(r"const PARTS=\{\n(.*?)\n\};", src, re.S).group(1)
    L = ["-- Made by export_models.py from the web version. Change src/primordia.src.html instead of this file.", "local C = {}", "",
         "-- Every body part: n name, c DNA cost, cat category, mouth {plants, meat, bite}, a abilities, p passives.", "C.Parts = {"]
    order = []
    for line in parts.split("\n"):
        m = re.match(r"\s*(\w+):\{(.*)\},?$", line)
        assert m, line
        order.append(m.group(1))
        body = re.sub(r"ic='[^']*',", "", lua_obj(m.group(2)))
        L.append("\t%s = {%s}," % (m.group(1), body))
    L += ["}", "C.Order = {%s}" % ",".join("'%s'" % o for o in order), ""]
    place = re.search(r"const PLACE=\{(.*?)\};\n", src, re.S).group(1)
    L += ["-- Where a part goes by itself: {spine point, direction, mirrored}.", "C.Place = {%s}" % re.sub(r"\s*\n\s*", "", lua_obj(place)), ""]
    L += ["-- The outline of each part's base {x, z, height}, used to blend the skin into it.", "C.Foot = {"]
    L += ["\t%s = {%.3f,%.3f,%.3f}," % (k, *v) for k, v in sorted(feet.items())]
    L += ["}", "", "-- Biome scenery: {model, smallest, largest, hue from, hue to, saturation, lightness}.", "C.Bio = {"]
    bio = re.search(r"const BIO=\{(.*?)\n\s*\{k:'warm'.*?\n", src, re.S).group(0)
    for m in re.finditer(r"\{k:'(\w+)'.*?parts:\[[^\]]*\]\}", bio, re.S):
        t = m.group(0)
        keep = []
        for key in ("trees", "bush", "extra", "rock", "props", "tint", "hue", "sat", "lit", "parts"):
            q = re.search(r"\b%s:(\[(?:[^\[\]]|\[[^\[\]]*\])*\])" % key, t)
            if q:
                keep.append("%s=%s" % (key, lua_obj(q.group(1))))
        L.append("\t%s = {%s}," % (m.group(1), ", ".join(keep)))
    L += ["}", "", "return C", ""]
    with open(os.path.join(HERE, "src", "shared", "Catalog.lua"), "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(L))
    return len(order)


def main():
    ms, colors = models()
    os.makedirs(OUT, exist_ok=True)
    for f in glob.glob(os.path.join(OUT, "*.lua")):
        os.remove(f)
    chunks, cur, index, tris, even = [], bytearray(), {}, 0, []

    def put(b):
        nonlocal cur
        if cur and len(cur) + len(b) > CHUNK:
            chunks.append(bytes(cur)); cur = bytearray()
        at = (len(chunks) + 1, len(cur))
        cur += b
        assert len(cur) <= 147000, len(cur)
        return at

    for name, groups in ms.items():
        index[name] = []
        if same_mirrored(groups):
            even.append(name)
        for mat, b, nv, nt, size, cen in pack(trim(groups, .5 if name == "coral_fan" else .2)):
            c, o = put(b)
            tris += nt
            index[name].append("{%r,%d,%d,%d,%d,%s}" % (mat, c, o, nv, nt, ",".join("%.4f" % v for v in (*size, *cen))))
    sk = {k: put(b) for k, b in skins().items()}
    chunks.append(bytes(cur))
    for i, b in enumerate(chunks):
        with open(os.path.join(OUT, "D%02d.lua" % (i + 1)), "w", newline="\n") as f:
            f.write('return "%s"\n' % base64.b64encode(b).decode())
    L = ["-- Made by export_models.py. Where each model's mesh data is, and the colors of its materials.", "local M = {}",
         "M.Chunks = %d" % len(chunks), "-- {material, chunk, offset, vertices, triangles, size x y z, center x y z}", "M.Models = {"]
    L += ["\t%s = {%s}," % (k, ",".join(v)) for k, v in sorted(index.items())]
    L += ["}", "-- Models that look the same flipped sideways.", "M.Even = {%s}" % ", ".join("%s = true" % k for k in sorted(even))]
    L += ["-- {red, green, blue, opacity, glows}", "M.Materials = {"]
    L += ["\t%s = {%s}," % (k, ",".join(str(x) for x in v)) for k, v in colors.items()]
    L += ["}", "M.SkinSize = %d" % N, "M.Skins = {%s}" % ", ".join("%s = {%d,%d}" % (k, *v) for k, v in sk.items()), "return M", ""]
    with open(os.path.join(OUT, "Index.lua"), "w", newline="\n") as f:
        f.write("\n".join(L))
    feet = {}
    for name, groups in ms.items():
        if name.endswith("_lo"):
            continue
        if name.endswith("_up"):
            feet[name[:-3]] = footprint(list(groups.values()) + list(ms[name[:-3] + "_lo"].values()))
        else:
            feet[name] = footprint(list(groups.values()))
    n = catalog(feet)
    print(len(ms), "models,", tris, "triangles,", n, "parts,", len(chunks), "chunks,", sum(map(len, chunks)) // 1024, "KB")


if __name__ == "__main__":
    main()
