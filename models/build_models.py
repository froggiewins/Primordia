"""Primordia model builder.

Run with Blender (tested on 4.4):
    blender -b --python models/build_models.py

Builds every part and prop as a named root empty ("P_<name>") with sculpted
child meshes, saves models/primordia_models.blend, exports
models/primordia_parts.glb and renders models/preview.png.

Conventions (Blender axes): +Z is "outward" (the surface normal a part is
attached along, or "up" for props); +X is "forward" for feet and the bend
direction of hooks/curves. The game tints materials by name:
BODY, BODY_DARK, PATTERN, MEMBRANE, LEAF, EGG, FRUIT.
"""
import bpy, bmesh, math, random, os
from mathutils import Vector, noise

HERE = os.path.dirname(os.path.abspath(__file__))
random.seed(11)
bpy.ops.wm.read_factory_settings(use_empty=True)
SC = bpy.context.scene
COL = SC.collection

# ---------------------------------------------------------------- materials
MATS = {}
def hexc(h):
    h = h.lstrip('#'); return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))

def mat(name, hx, rough=.5, metal=0., emit=False, alpha=1., double=False):
    if name in MATS: return MATS[name]
    rgb = hexc(hx)
    m = bpy.data.materials.new(name); m.use_nodes = True
    b = m.node_tree.nodes.get('Principled BSDF')
    b.inputs['Base Color'].default_value = (*rgb, 1.)
    b.inputs['Roughness'].default_value = rough
    b.inputs['Metallic'].default_value = metal
    if emit:
        b.inputs['Emission Color'].default_value = (*rgb, 1.)
        b.inputs['Emission Strength'].default_value = 1.
    if alpha < 1:
        b.inputs['Alpha'].default_value = alpha
        for attr, val in (('surface_render_method', 'BLENDED'), ('blend_method', 'BLEND')):
            try: setattr(m, attr, val)
            except Exception: pass
    m.use_backface_culling = not double
    m.diffuse_color = (*rgb, alpha)
    MATS[name] = m
    return m

BODY = lambda: mat('BODY', '#8fd0b8', .55, double=True)
BODY_DARK = lambda: mat('BODY_DARK', '#4f7f70', .6)
PATTERN = lambda: mat('PATTERN', '#f2e6a0', .5, double=True)
MEMBRANE = lambda: mat('MEMBRANE', '#f2e6a0', .4, alpha=.78, double=True)
IVORY = lambda: mat('IVORY', '#efe6cc', .35)
EYE_W = lambda: mat('EYE_WHITE', '#f7f4ec', .15)
PUPIL = lambda: mat('PUPIL', '#0d0d0d', .1)
BEAK = lambda: mat('BEAK', '#f0a63a', .35)
MOUTH = lambda: mat('MOUTH', '#55131a', .6)
TONGUE = lambda: mat('TONGUE', '#e06a7a', .4)
SAC = lambda: mat('SAC', '#ff8cbf', .15, alpha=.85)
BARK = lambda: mat('BARK', '#6b4a2a', .9)
LEAF = lambda: mat('LEAF', '#4f8a35', .8, double=True)
ROCK = lambda: mat('ROCK', '#8a8a82', .95)
TWIG = lambda: mat('TWIG', '#7a5532', .9)
NEST_SOFT = lambda: mat('NEST_SOFT', '#b8a07a', 1.)
EGG = lambda: mat('EGG', '#e8e0c8', .4)
FRUIT = lambda: mat('FRUIT', '#e04a3a', .3)
MEAT = lambda: mat('MEAT', '#b8423c', .45)
FAT = lambda: mat('FAT', '#f0d6c8', .5)
ALGAE = lambda: mat('ALGAE', '#6fd65a', .6)
CRYSTAL = lambda: mat('CRYSTAL', '#7ff0e0', .1, emit=True)
FOSSIL = lambda: mat('FOSSIL', '#c9b99a', .8)
STONE = lambda: mat('STONE', '#7d7f78', .95)
ORGANELLE = lambda: mat('ORGANELLE', '#e89a5a', .4)
FROND = lambda: mat('FROND', '#9be07a', .5)

# ---------------------------------------------------------------- helpers
def mk(name, bm, m, parent, smooth=True):
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    for p in me.polygons: p.use_smooth = smooth
    ob = bpy.data.objects.new(name, me); COL.objects.link(ob)
    me.materials.append(m); ob.parent = parent
    return ob

_slot = [0]
def root(name, size=1.):
    """Create a root empty, laid out on a grid in the .blend for browsing."""
    i = _slot[0]; _slot[0] += 1
    e = bpy.data.objects.new('P_' + name, None); COL.objects.link(e)
    e.location = ((i % 8) * 4.5, -(i // 8) * 6.5, 0); e.empty_display_size = .3
    return e

def spline(ctrl, n):
    """Catmull-Rom through control points, n samples."""
    pts = [Vector(c) for c in ctrl]
    ext = [pts[0] * 2 - pts[1]] + pts + [pts[-1] * 2 - pts[-2]]
    out = []
    segs = len(pts) - 1
    for s in range(n):
        u = s / (n - 1) * segs; i = min(int(u), segs - 1); t = u - i
        a, b, c, d = ext[i], ext[i + 1], ext[i + 2], ext[i + 3]
        t2, t3 = t * t, t * t * t
        out.append(.5 * ((2 * b) + (-a + c) * t + (2 * a - 5 * b + 4 * c - d) * t2 + (-a + 3 * b - 3 * c + d) * t3))
    return out

def loft(path, radii, segs=16, prof=None, cap0=True, cap1=True):
    """Sweep a ring along a path with parallel-transport frames.
    radii: float or (rx, ry) per point. prof(t, angle) -> radius multiplier."""
    bm = bmesh.new(); N = len(path); T = []
    for i in range(N):
        t = path[min(i + 1, N - 1)] - path[max(i - 1, 0)]; t.normalize(); T.append(t)
    ref = Vector((0, 0, 1)) if abs(T[0].z) < .9 else Vector((1, 0, 0))
    x = T[0].cross(ref); x.normalize(); rings = []
    for i in range(N):
        t = T[i]; x = x - t * x.dot(t)
        if x.length < 1e-6: x = t.orthogonal()
        x.normalize(); y = t.cross(x)
        r = radii[i]; rx, ry = r if isinstance(r, tuple) else (r, r)
        ring = []
        for k in range(segs):
            a = k / segs * math.tau
            m = prof(i / (N - 1), a) if prof else 1.
            ring.append(bm.verts.new(path[i] + x * math.cos(a) * rx * m + y * math.sin(a) * ry * m))
        rings.append(ring)
    for i in range(N - 1):
        for k in range(segs):
            bm.faces.new((rings[i][k], rings[i][(k + 1) % segs], rings[i + 1][(k + 1) % segs], rings[i + 1][k]))
    if cap0:
        c = bm.verts.new(path[0] - T[0] * 1e-4)
        for k in range(segs): bm.faces.new((rings[0][(k + 1) % segs], rings[0][k], c))
    if cap1:
        c = bm.verts.new(path[-1] + T[-1] * 1e-4)
        for k in range(segs): bm.faces.new((rings[-1][k], rings[-1][(k + 1) % segs], c))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm

def lathe(profile, segs=20, n=None, prof=None):
    """profile: [(r, z)] bottom to top, smoothed with a spline."""
    pts = spline([(r, 0, z) for r, z in profile], n or len(profile) * 4)
    return loft([Vector((0, 0, p.z)) for p in pts], [max(p.x, 1e-4) for p in pts], segs, prof)

def taper(path, r0, r1=.003, power=1., segs=12, prof=None):
    N = len(path)
    return loft(path, [r1 + (r0 - r1) * (1 - i / (N - 1)) ** power for i in range(N)], segs, prof)

def blob(r=1., sub=3, scale=(1, 1, 1), loc=(0, 0, 0), amp=0., freq=1., seed=0, oct=3):
    bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=r)
    bmesh.ops.scale(bm, vec=Vector(scale), verts=bm.verts)
    if amp: sculpt(bm, amp, freq, seed, oct)
    bmesh.ops.translate(bm, vec=Vector(loc), verts=bm.verts)
    return bm

def sphere(r, loc=(0, 0, 0), scale=(1, 1, 1), u=20, v=14):
    bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=u, v_segments=v, radius=r)
    bmesh.ops.scale(bm, vec=Vector(scale), verts=bm.verts)
    bmesh.ops.translate(bm, vec=Vector(loc), verts=bm.verts)
    return bm

def sculpt(bm, amp, freq, seed=0, oct=3):
    """Sculpt-style organic displacement along vertex normals."""
    bm.normal_update(); off = Vector((seed * 13.1, seed * 7.7, seed * 3.3))
    for v in bm.verts:
        v.co += v.normal * amp * noise.fractal(v.co * freq + off, 1., 2., oct)

def xform(bm, loc=(0, 0, 0), rot=None):
    if rot: bmesh.ops.rotate(bm, cent=Vector((0, 0, 0)), matrix=rot, verts=bm.verts)
    bmesh.ops.translate(bm, vec=Vector(loc), verts=bm.verts)
    return bm

def torus(R, r, maj=24, mnr=10, sz=1.):
    bm = bmesh.new(); vs = []
    for i in range(maj):
        a = i / maj * math.tau; row = []
        for j in range(mnr):
            b = j / mnr * math.tau
            row.append(bm.verts.new(((R + r * math.cos(b)) * math.cos(a), (R + r * math.cos(b)) * math.sin(a), r * math.sin(b) * sz)))
        vs.append(row)
    for i in range(maj):
        for j in range(mnr):
            bm.faces.new((vs[i][j], vs[(i + 1) % maj][j], vs[(i + 1) % maj][(j + 1) % mnr], vs[i][(j + 1) % mnr]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm

def surface(fn, nu, nv):
    """Grid surface from fn(u, v) -> (x, y, z)."""
    bm = bmesh.new()
    g = [[bm.verts.new(fn(i / nu, j / nv)) for j in range(nv + 1)] for i in range(nu + 1)]
    for i in range(nu):
        for j in range(nv):
            bm.faces.new((g[i][j], g[i + 1][j], g[i + 1][j + 1], g[i][j + 1]))
    return bm

def rotm(axis, ang):
    from mathutils import Matrix
    return Matrix.Rotation(ang, 3, axis)

# ---------------------------------------------------------------- parts
def eye_into(e, s=1., off=Vector((0, 0, 0)), lid=True, pupil='ROUND'):
    """Anatomical eye: one eyeball with a corneal bulge (radial UVs, the game paints
    sclera, veins, iris fibres and pupil) plus folded upper and lower eyelids."""
    R = .26 * s; c = off + Vector((0, 0, .05 * s))
    bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=36, v_segments=26, radius=1.)
    uvl = bm.loops.layers.uv.new('UVMap')
    for f in bm.faces:
        for l in f.loops:
            d = l.vert.co.normalized(); th = math.acos(max(-1, min(1, d.z))); h = math.hypot(d.x, d.y) or 1.
            rr = min(.5, th / 1.7 * .5); l[uvl].uv = (.5 + d.x / h * rr, .5 + d.y / h * rr)
    for v in bm.verts:
        th = math.acos(max(-1, min(1, v.co.normalized().z)))
        v.co = v.co * R * (1 + (.085 * (1 - (th / .66) ** 2) if th < .66 else 0)) + c
    mk(e.name + '_ball', bm, mat('EYEBALL_' + pupil, '#c8963c', .05), e)
    if not lid: return
    for nm, sg, gap in (('up', -1, .46), ('lo', 1, .66)):      # -X is "up" once mounted on a head
        def fn(u, v):
            be = (u - .5) * 2 * 1.5; op = gap * max(0., math.cos(be)) ** .75
            if v < .18: psi = op; rad = 1.015 + .17 * math.sin(v / .18 * math.pi / 2); psi += .05 * (1 - v / .18)
            else:
                w = (v - .18) / .82; psi = op + (1.95 - op) * w
                rad = 1.185 - .05 * w + .022 * math.sin(w * 19) * (1 - w) + .02 * math.sin(w * math.pi)
            return (c.x + sg * math.cos(be) * math.sin(psi) * R * rad, c.y + math.sin(be) * R * rad * 1.02, c.z + math.cos(be) * math.cos(psi) * R * rad)
        mk(f'{e.name}_lid{nm}', surface(fn, 26, 22), BODY(), e)

def m_eye():
    e = root('eye'); eye_into(e)

def m_stalkeye():
    e = root('stalkeye')
    path = spline([(0, 0, 0), (.03, 0, .22), (.09, 0, .44), (.1, 0, .6)], 14)
    N = len(path)
    mk('stalk', loft(path, [.12 - .07 * min(1, i / (N * .3)) - .01 * i / N for i in range(N)], 12), BODY(), e)
    eye_into(e, .9, Vector((.1, 0, .58)))

def m_beak():
    e = root('beak')
    up = spline([(0, 0, 0), (.03, 0, .25), (.1, 0, .48), (.22, 0, .6)], 16); N = len(up)
    mk('upper', loft(up, [(.25 * (1 - i / N) ** .8 + .004, .16 * (1 - i / N) ** .9 + .003) for i in range(N)], 16), BEAK(), e)
    lo = spline([(.08, 0, 0), (.11, 0, .2), (.15, 0, .38)], 12); N = len(lo)
    mk('lower', loft(lo, [(.2 * (1 - i / N) ** .8 + .004, .1 * (1 - i / N) + .003) for i in range(N)], 14), BEAK(), e)
    mk('cere', torus(.23, .05, 24, 8, .7), BODY(), e)

def mouth_into(e, s=1., big=False):
    lips = torus(.28 * s, .075 * s, 28, 10, .7); sculpt(lips, .01 * s, 6, 3)
    mk(e.name + '_lips', lips, BODY(), e)
    mk(e.name + '_inside', sphere(.26 * s, scale=(1, 1, .35)), MOUTH(), e)
    fangs = [60, 120, 240, 300]
    for k, deg in enumerate(fangs + ([0, 180] if big else [])):
        a = math.radians(deg); p0 = Vector((math.cos(a) * .22 * s, math.sin(a) * .22 * s, .03 * s))
        tip = p0 * .55 + Vector((0, 0, .3 * s * (1.2 if big else 1)))
        mid = p0 * .95 + Vector((0, 0, .17 * s))
        mk(f'{e.name}_fang{k}', taper(spline([p0, mid, tip], 8), .055 * s, .003, 1.1, 10), IVORY(), e)
    for k in range(14 if big else 10):
        a = (k + .5) / (14 if big else 10) * math.tau; p0 = Vector((math.cos(a) * .23 * s, math.sin(a) * .23 * s, .02 * s))
        mk(f'{e.name}_tooth{k}', taper([p0, p0 * .85 + Vector((0, 0, .11 * s))], .03 * s, .002, 1, 8), IVORY(), e)
    tg = spline([(0, 0, .02 * s), (.05 * s, 0, .1 * s), (.18 * s if big else .1 * s, 0, .16 * s if big else .1 * s)], 10); N = len(tg)
    mk(e.name + '_tongue', loft(tg, [(.11 * s * (1 - i / N * .6), .03 * s) for i in range(N)], 12), TONGUE(), e)

def m_jaw():
    mouth_into(root('jaw'))

def m_maw():
    mouth_into(root('maw'), 1.3, True)

def m_horn():
    e = root('horn'); N = 28
    path = [Vector((.5 * (1 - math.cos(t * 1.9)), 0, .5 * math.sin(t * 1.9) + .02)) for t in (i / (N - 1) for i in range(N))]
    path[0] = Vector((0, 0, 0))
    mk('horn', loft(path, [.13 * (1 - i / N) ** .8 + .004 for i in range(N)], 14, prof=lambda t, a: 1 + .06 * math.sin(t * 40) * (1 - t)), IVORY(), e)
    mk('collar', torus(.14, .05, 20, 8, .6), BODY(), e)

def m_spike():
    e = root('spike')
    path = spline([(0, 0, -.03), (.02, 0, .2), (.09, 0, .46)], 14); N = len(path)
    mk('spike', loft(path, [.12 * (1 - i / N) ** 1.3 + .05 * (1 - i / N) ** 8 + .003 for i in range(N)], 12), IVORY(), e)

def m_frill():
    e = root('frill'); A = 14
    def fn(u, v):
        a = -1.35 + 2.7 * u; i = round(u * A)
        rr = .04 + v * (.78 if i % 2 == 0 else .66 + .12 * (abs(math.sin(u * A * math.pi / 2)) ** 2))
        return (math.sin(a) * rr, .04 * math.sin(u * 23) * rr + .1 * rr * rr, math.cos(a) * rr)
    mk('membrane', surface(fn, A * 2, 6), PATTERN(), e)
    for i in range(0, A + 1, 2):
        a = -1.35 + 2.7 * i / A
        path = [Vector((math.sin(a) * r, .1 * r * r + .012, math.cos(a) * r)) for r in (.02 + .76 * k / 7 for k in range(8))]
        mk(f'rib{i}', taper(path, .022, .006, 1, 8), BODY(), e)

def m_sac():
    e = root('sac')
    mk('sac', blob(.3, 3, (1, 1, .9), (0, 0, .14), .02, 6, 4), SAC(), e)

def m_antenna():
    e = root('antenna')
    path = spline([(0, 0, 0), (.05, 0, .4), (.18, 0, .75), (.3, 0, .86)], 16)
    mk('stalk', taper(path, .045, .018, 1, 10), BODY(), e)
    mk('bulb', blob(.08, 2, (1, 1, 1.2), (.31, 0, .88), .01, 12, 2), PATTERN(), e)

def m_fin():
    e = root('fin')
    def fn(u, v):
        bx = -.45 + .9 * u; tip = (-.5, 1.)
        x = bx * (1 - v) + tip[0] * v - .15 * v * v * u + .22 * math.sin(math.pi * v) * u
        z = tip[1] * v * (1 - .45 * u * (1 - v)) + .0
        return (x, .03 * math.sin(u * math.pi * 6) * v, z)
    mk('membrane', surface(fn, 12, 10), PATTERN(), e)
    for u in (.15, .4, .65, .9):
        path = [Vector(fn(u, v / 8)) + Vector((0, .01, 0)) for v in range(9)]
        mk(f'ray{u}', taper(path, .025, .005, 1, 8), BODY(), e)

def m_wing():
    e = root('wing')
    arm = spline([(0, 0, 0), (.05, 0, .5), (.15, 0, 1.)], 10)
    mk('arm', taper(arm, .1, .05, 1, 12), BODY(), e)
    hand = Vector((.15, 0, 1.)); tips = [(-.6, 0, 2.15), (-.12, 0, 2.5), (.35, 0, 2.35), (.72, 0, 1.85)]
    lines = []
    for k, t in enumerate(tips):
        mid = (hand + Vector(t)) * .5 + Vector((0, .06, 0))
        path = spline([hand, mid, t], 10); lines.append(path)
        mk(f'finger{k}', taper(path, .05, .01, 1, 8), BODY(), e)
    inner = spline([(0, 0, .05), (-.35, .05, .9), tips[0]], 10)
    edges = [inner] + lines
    bm = bmesh.new()
    for a, b in zip(edges, edges[1:]):
        va = [bm.verts.new(p + Vector((0, .02, 0))) for p in a]; vb = [bm.verts.new(p + Vector((0, .02, 0))) for p in b]
        for i in range(len(a) - 1): bm.faces.new((va[i], vb[i], vb[i + 1], va[i + 1]))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.002)
    mk('membrane', bm, MEMBRANE(), e)

def m_limb():
    """Muscled limb segment: rounded joint, muscle bellies fading into a tendon."""
    e = root('limb')
    prof = [(.05, -.12), (.6, -.09), (.92, 0), (1.06, .14), (1.12, .3), (.96, .52), (.72, .74), (.6, .88), (.66, 1.), (.5, 1.08), (.05, 1.12)]
    def mus(t, a):
        b = math.sin(math.pi * min(1, max(0, t * 1.15))) ** 2
        return 1 + b * (.13 * math.cos(a) + .09 * math.cos(3 * a + 1.2 + t * 2.2) + .04 * math.cos(5 * a - t * 5)) + .05 * math.sin(math.pi * t) * math.cos(a * 2)
    mk('limb', lathe(prof, 26, 34, prof=mus), BODY(), e)

def foot_into(e, claws):
    pad = sphere(1, (0, 0, .075), (.17, .15, .085), 24, 16); sculpt(pad, .02, 7, 4); mk(e.name + '_pad', pad, BODY(), e)
    mk(e.name + '_heel', sphere(1, (-.13, 0, .045), (.075, .085, .05), 16, 10), BODY_DARK(), e)
    for k, a in enumerate((-.5, -.02, .46)):
        d = Vector((math.cos(a), math.sin(a), 0)); L = .34 if k == 1 else .3
        path = spline([d * .06 + Vector((0, 0, .1)), d * (.06 + L * .45) + Vector((0, 0, .12)), d * (.06 + L * .75) + Vector((0, 0, .07)), d * (.06 + L) + Vector((0, 0, .045))], 18); n = len(path)
        mk(f'{e.name}_toe{k}', loft(path, [.062 * (1 + .16 * math.cos(i / n * math.tau * 2.2) - .22 * i / n) for i in range(n)], 14), BODY(), e)
        mk(f'{e.name}_tp{k}', sphere(1, path[-3] - Vector((0, 0, .025)), (.05, .045, .025), 12, 8), BODY_DARK(), e)
        p = path[-1]; ln = .19 if claws else .075
        mk(f'{e.name}_claw{k}', taper(spline([p - d * .035 + Vector((0, 0, .012)), p + d * ln * .55 + Vector((0, 0, .03 if claws else .012)), p + d * ln + Vector((0, 0, -.035))], 12), .036 if claws else .032, .004, .8, 12), KERATIN(), e)

def m_foot():
    foot_into(root('foot'), False)

def m_clawfoot():
    foot_into(root('clawfoot'), True)

# ---- cell parts
def m_mandible():
    e = root('mandible')
    path = spline([(0, 0, 0), (.02, 0, .25), (.12, 0, .45), (.26, 0, .5)], 16); N = len(path)
    mk('mandible', loft(path, [(.12 * (1 - i / N) ** .7 + .004, .06 * (1 - i / N) + .004) for i in range(N)], 12,
                        prof=lambda t, a: 1 + .12 * (math.sin(t * 34) > .3) * (math.cos(a) > .5)), IVORY(), e)

def m_frond():
    e = root('frond')
    mk('stalk', taper(spline([(0, 0, 0), (.02, 0, .15), (0, 0, .3)], 8), .03, .02, 1, 8), FROND(), e)
    leaf = spline([(0, 0, .26), (.01, 0, .4), (0, 0, .55)], 12); N = len(leaf)
    mk('leaf', loft(leaf, [(.1 * math.sin(math.pi * (i + .5) / N) ** .7, .025) for i in range(N)], 10), ALGAE(), e)

def m_nucleus():
    e = root('nucleus')
    mk('nucleus', blob(1, 3, (1, .9, .9), (0, 0, 0), .09, 2.5, 5, 3), PATTERN(), e)

def m_organelle():
    e = root('organelle')
    path = spline([(-.5, 0, 0), (0, .12, 0), (.5, 0, 0)], 14); N = len(path)
    mk('organelle', loft(path, [(.32 * math.sin(math.pi * (i + .3) / (N - .4)) ** .6 + .02, .22 * math.sin(math.pi * (i + .3) / (N - .4)) ** .6 + .02) for i in range(N)], 16,
                         prof=lambda t, a: 1 + .05 * math.sin(a * 7)), ORGANELLE(), e)

# ---------------------------------------------------------------- props
def m_tree_a():
    e = root('tree_a')
    trunk = spline([(0, 0, -.3), (.1, 0, 1.5), (-.1, .1, 3), (0, 0, 4.2)], 18)
    bm = loft(trunk, [.55 - .27 * i / 17 for i in range(18)], 16, prof=lambda t, a: 1 + .45 * max(0, 1 - t * 5) * abs(math.cos(a * 2.5)))
    sculpt(bm, .035, 4, 2, 2); mk('trunk', bm, BARK(), e)
    for k, d in enumerate([(1.4, .3, 4.6), (-1.2, .8, 4.4), (.2, -1.3, 4.8)]):
        mk(f'branch{k}', taper(spline([(0, 0, 3.2), (d[0] * .5, d[1] * .5, 3.9), d], 8), .2, .08, 1, 8), BARK(), e)
    for k, (p, r) in enumerate([((0, 0, 5.4), 1.9), ((1.5, .4, 4.9), 1.3), ((-1.4, .7, 4.8), 1.35), ((.3, -1.4, 5.0), 1.3), ((-.4, -.3, 6.4), 1.2), ((.9, .9, 5.9), 1.1)]):
        mk(f'leaves{k}', blob(r, 2, (1, 1, .85), p, .28, .9, k + 3), LEAF(), e)

def m_tree_b():
    e = root('tree_b')
    mk('trunk', taper(spline([(0, 0, -.3), (0, 0, 3), (0, 0, 6.5)], 10), .42, .12, 1, 12), BARK(), e)
    for k, (z0, R) in enumerate([(1.4, 2.3), (2.6, 1.9), (3.7, 1.5), (4.7, 1.1), (5.6, .7)]):
        bm = lathe([(.15, z0), (R, z0 - .15), (R * .75, z0 + .35), (R * .35, z0 + .95), (.02, z0 + 1.5)], 22, 14,
                   prof=lambda t, a: 1 + .14 * math.cos(a * 7) * (1 - t))
        sculpt(bm, .06, 2, k, 2); mk(f'tier{k}', bm, LEAF(), e)

def m_tree_c():
    e = root('tree_c')
    trunk = spline([(0, 0, -.2), (.4, 0, 2), (1.1, 0, 4), (1.3, 0, 5.4)], 26)
    mk('trunk', loft(trunk, [.36 - .1 * i / 25 for i in range(26)], 14, prof=lambda t, a: 1 + .07 * math.sin(t * 70)), BARK(), e)
    top = Vector((1.3, 0, 5.4))
    for k in range(8):
        a = k / 8 * math.tau + .3; d = Vector((math.cos(a), math.sin(a), 0))
        path = [top + d * (2.6 * t) + Vector((0, 0, .9 * t - 2.0 * t * t)) for t in (i / 13 for i in range(14))]
        mk(f'frond{k}', loft(path, [(.42 * math.sin(math.pi * (i + .4) / 13.4) ** .7, .03) for i in range(14)], 10), LEAF(), e)

def rock(name, seed, sc):
    e = root(name)
    bm = blob(1, 3, sc, (0, 0, 0), .35, .9, seed, 3)
    for v in bm.verts:
        if v.co.z < -.3: v.co.z = -.3 + (v.co.z + .3) * .2
    mk(name, bm, ROCK(), e)

def m_bush():
    e = root('bush')
    for k, (p, r) in enumerate([((0, 0, .4), .7), ((.6, .2, .3), .5), ((-.5, .3, .3), .55), ((.1, -.55, .3), .5), ((0, .1, .85), .45)]):
        mk(f'b{k}', blob(r, 2, (1, 1, .85), p, .12, 2, k), LEAF(), e)

def m_nest():
    e = root('nest', 2)
    bm = lathe([(.02, .05), (2.2, .08), (3.0, .45), (2.9, .65)], 28, 12); sculpt(bm, .06, 1.5, 4, 2)
    mk('bowl', bm, NEST_SOFT(), e)
    for k in range(70):
        c = random.uniform(0, math.tau); span = random.uniform(.5, .9); R = 3.3 + random.uniform(-.55, .55); z = random.uniform(.15, .85)
        path = [Vector((math.cos(c + span * t) * (R + .15 * math.sin(t * 3 + k)), math.sin(c + span * t) * (R + .15 * math.sin(t * 3 + k)), z + .18 * math.sin(t * math.pi + k))) for t in (i / 5 for i in range(6))]
        mk(f'twig{k}', taper(path, .085, .05, 1, 6), TWIG(), e)

def m_egg():
    e = root('egg')
    mk('egg', lathe([(.01, 0), (.42, .12), (.6, .55), (.48, 1.05), (.2, 1.38), (.01, 1.45)], 18, 16), EGG(), e)

def m_fruit():
    e = root('fruit')
    mk('fruit', lathe([(.02, .1), (.3, .02), (.5, .25), (.5, .55), (.35, .85), (.02, .76)], 18, 14), FRUIT(), e)
    mk('stem', taper(spline([(0, 0, .72), (.03, 0, .88), (.07, 0, 1.0)], 6), .03, .02, 1, 6), TWIG(), e)
    leaf = spline([(.05, 0, .95), (.2, .02, 1.04), (.38, 0, 1.02)], 10); N = len(leaf)
    mk('leaf', loft(leaf, [(.012, .1 * math.sin(math.pi * (i + .5) / N))for i in range(N)], 8), LEAF(), e)

def m_meat():
    e = root('meat')
    mk('meat', blob(1, 2, (.62, .45, .34), (0, 0, .3), .08, 3, 1, 2), MEAT(), e)
    mk('fat', blob(1, 2, (.5, .3, .1), (-.05, .1, .58), .03, 4, 2, 2), FAT(), e)
    mk('bone', taper([Vector((-.75, 0, .32)), Vector((.75, 0, .32))], .08, .08, 1, 10), IVORY(), e)
    for k, (x, y) in enumerate([(-.78, .07), (-.78, -.07), (.78, .07), (.78, -.07)]):
        mk(f'knob{k}', sphere(.11, (x, y, .32), u=12, v=8), IVORY(), e)

def m_plant():
    e = root('plant')
    for k, (p, r) in enumerate([((0, 0, 0), .5), ((.45, .2, .1), .35), ((-.4, .25, -.05), .38), ((.1, -.45, .05), .33), ((-.1, .1, .4), .3)]):
        mk(f'a{k}', blob(r, 2, (1, 1, .8), p, .12, 2.5, k), ALGAE(), e)

def m_meatbit():
    e = root('meatbit')
    mk('meat', blob(.6, 2, (1, .85, .75), (0, 0, 0), .15, 2.2, 7, 3), MEAT(), e)
    mk('fat', blob(.22, 1, (1, 1, .6), (.25, .2, .3), .03, 4, 2, 2), FAT(), e)

def m_relic_sea():
    e = root('relic_sea')
    mk('base', blob(.5, 2, (1.2, 1, .45), (0, 0, 0), .1, 2, 9, 2), STONE(), e)
    for k, (tilt, az, h) in enumerate([(0, 0, 1.3), (.45, 0, 1.0), (.5, 2.1, .9), (.4, 4.1, .8), (.7, 1.0, .6)]):
        bm = lathe([(.17, 0), (.2, h * .7), (.01, h)], 6, 6)
        r = rotm('Z', az) @ rotm('Y', tilt)
        mk(f'crystal{k}', xform(bm, (0, 0, .1), r), CRYSTAL(), e, smooth=False)

def m_relic_land():
    e = root('relic_land')
    mk('base', blob(.75, 2, (1.2, 1, .4), (0, 0, 0), .12, 2, 6, 2), STONE(), e)
    N = 60; path = []; radii = []
    for i in range(N):
        a = 1.0 + i / (N - 1) * 10.; R = .06 * math.exp(.19 * a)
        path.append(Vector((R * math.cos(a), 0, R * math.sin(a) + .78))); radii.append(.42 * R)
    mk('shell', loft(path, radii, 14, prof=lambda t, a: 1 + .07 * max(0, math.sin(t * 90)), cap0=True), FOSSIL(), e)
    mk('shard', xform(lathe([(.09, 0), (.1, .25), (.01, .42)], 6, 6), (.4, .3, .15), rotm('X', -.4)), CRYSTAL(), e, smooth=False)

# ================================================================ expansion parts
NOSE = lambda: mat('NOSE', '#e8909a', .4)
CHITIN = lambda: mat('CHITIN', '#4a3020', .3)
SPITM = lambda: mat('SPIT', '#9fe060', .2, emit=True)
HOOF = lambda: mat('HOOF', '#3a2e26', .5)
PAD = lambda: mat('PAD', '#d9849a', .6)
ANTLER = lambda: mat('ANTLER', '#d8c49a', .6)
ARMOR = lambda: mat('ARMOR', '#556070', .35, .2)
ELEC = lambda: mat('ELECTRIC', '#ffe45a', .2, emit=True)
TOXIN = lambda: mat('TOXIN', '#a060d0', .3)
SHELL = lambda: mat('SHELL', '#c8b48a', .4, double=True)
COMPOUND = lambda: mat('COMPOUND', '#7a1830', .1)
LANTERN = lambda: mat('LANTERN', '#fff07a', .2, emit=True)
EYESPOT = lambda: mat('EYESPOT', '#3060c0', .3, double=True)
REGEN = lambda: mat('REGEN', '#80f0a0', .1, alpha=.7)
GLOW = lambda: mat('GLOW', '#70ffe8', .2, emit=True)
FUR = lambda: mat('FUR', '#8a6a4a', .9)
BALEEN = lambda: mat('BALEEN', '#6e6458', .6, double=True)
CAMO = lambda: mat('CAMO', '#5a7a3a', .8, double=True)
V = Vector

def blade(path, width, thick=.012, segs=8, power=.7):
    """Flat leaf/feather/petal blade along a path (width peaks mid-way)."""
    N = len(path)
    return loft(path, [(width * math.sin(math.pi * (i + .5) / N) ** power + .004, thick) for i in range(N)], segs)

# ---- cell
def m_c_proboscis():
    e = root('c_proboscis')
    mk('base', sphere(.17, (0, 0, .02), (1, 1, .7)), BODY(), e)
    path = spline([(0, 0, 0), (.03, 0, .3), (.1, 0, .6), (.18, 0, .78)], 16); N = len(path)
    mk('tube', loft(path, [.09 - .04 * i / N for i in range(N)], 12, cap1=False), BODY(), e)
    mk('tip', xform(torus(.05, .022, 16, 8), (.18, 0, .78), rotm('Y', .6)), MOUTH(), e)

def m_c_jet():
    e = root('c_jet')
    mk('bulb', blob(.24, 3, (1, 1, .9), (0, 0, .14), .02, 5, 2), PATTERN(), e)
    mk('nozzle', lathe([(.13, .25), (.08, .42), (.1, .52), (.12, .56)], 16, 12), IVORY(), e)
    mk('hole', sphere(.08, (0, 0, .55), (1, 1, .25)), MOUTH(), e)

def m_c_electric():
    e = root('c_electric')
    mk('dome', sphere(.2, (0, 0, 0), (1, 1, .6)), BODY(), e)
    for k, z in enumerate((.12, .2, .28)):
        mk(f'coil{k}', xform(torus(.11 - .02 * k, .025, 20, 8), (0, 0, z)), ELEC(), e)
    for k in range(3):
        a = k / 3 * math.tau; p0 = V((math.cos(a) * .06, math.sin(a) * .06, .25)); tip = V((math.cos(a) * .18, math.sin(a) * .18, .5))
        mk(f'prong{k}', taper([p0, (p0 + tip) / 2 + V((0, 0, .03)), tip], .025, .008, 1, 8), IVORY(), e)
        mk(f'spark{k}', sphere(.04, tip, u=10, v=8), ELEC(), e)

def m_c_toxin():
    e = root('c_toxin')
    mk('sac', blob(.26, 3, (1, 1, 1.1), (0, 0, .2), .05, 5, 8, 3), TOXIN(), e)
    mk('spout', taper(spline([(0, 0, .42), (.05, 0, .55), (.12, 0, .62)], 8), .06, .03, 1, 10), BODY(), e)
    for k in range(5):
        a = k * 1.3
        mk(f'bump{k}', sphere(.05, (math.cos(a) * .22, math.sin(a) * .22, .12 + .06 * (k % 2)), u=10, v=8), SPITM(), e)

def m_c_shell():
    e = root('c_shell')
    def fn(u, v):
        a = (u - .5) * 1.6; b = (v - .5) * 1.3; r = .55; rid = .02 * math.sin(u * 28)
        return ((r + rid) * math.sin(a) * math.cos(b), (r + rid) * math.sin(b), (r + rid) * math.cos(a) * math.cos(b) - r * .8)
    mk('shell', surface(fn, 24, 14), SHELL(), e)

def m_c_tendril():
    e = root('c_tendril')
    path = spline([(0, 0, 0), (.05, 0, .3), (.15, 0, .55), (.35, 0, .65), (.45, 0, .5), (.35, 0, .4), (.28, 0, .48)], 30)
    mk('tendril', taper(path, .07, .012, 1, 10), BODY(), e)
    for k in range(6):
        p = path[3 + k * 4] + V((-.05, 0, 0))
        mk(f'sucker{k}', sphere(.025, p, u=8, v=6), PAD(), e)

# ---- mouths
def m_snout():
    e = root('snout')
    path = spline([(0, 0, 0), (.02, 0, .2), (.04, 0, .38)], 12); N = len(path)
    mk('snout', loft(path, [(.26 - .05 * i / N, .22 - .04 * i / N) for i in range(N)], 18, cap1=False), BODY(), e)
    mk('nose', sphere(1, (.04, 0, .38), (.2, .22, .05)), NOSE(), e)
    for k, y in enumerate((-.07, .07)):
        mk(f'nostril{k}', sphere(.045, (.04, y, .42), (1, 1, .4)), PUPIL(), e)

def m_mandibles():
    e = root('mandibles')
    mk('mouth', sphere(.2, (0, 0, 0), (1, 1, .35)), MOUTH(), e)
    for k, sd in enumerate((-1, 1)):
        path = spline([(0, sd * .16, 0), (0, sd * .24, .25), (0, sd * .13, .5), (0, -sd * .02, .58)], 16); N = len(path)
        mk(f'pincer{k}', loft(path, [(.04 * (1 - i / N) + .008, .075 * (1 - i / N) + .01) for i in range(N)], 10,
                             prof=lambda t, a: 1 + .15 * (math.sin(t * 30) > .4)), CHITIN(), e)

def m_spitter():
    e = root('spitter')
    mk('tube', lathe([(.21, 0), (.17, .2), (.13, .34)], 18, 10), BODY(), e)
    mk('lip', xform(torus(.13, .045, 22, 8), (0, 0, .35)), PATTERN(), e)
    mk('inside', sphere(.11, (0, 0, .36), (1, 1, .25)), MOUTH(), e)
    mk('glob', blob(.06, 2, (1, 1, 1), (0, 0, .43), .01, 8, 1, 2), SPITM(), e)

def m_sucker():
    e = root('sucker')
    mk('rim', torus(.28, .08, 28, 10, .8), BODY(), e)
    mk('disc', sphere(.27, (0, 0, -.01), (1, 1, .2)), MOUTH(), e)
    for ring, (R, n) in enumerate([(.22, 16), (.14, 10), (.07, 6)]):
        for k in range(n):
            a = (k + ring * .5) / n * math.tau; p0 = V((math.cos(a) * R, math.sin(a) * R, .03))
            mk(f'st{ring}_{k}', taper([p0, p0 * 1.05 + V((0, 0, .07))], .022, .002, 1, 6), IVORY(), e)

def m_tusks():
    e = root('tusks'); mouth_into(e, .9)
    for k, sd in enumerate((-1, 1)):
        path = spline([(.05, sd * .2, 0), (0, sd * .32, .25), (-.12, sd * .36, .45), (-.25, sd * .3, .55)], 16)
        mk(f'tusk{k}', taper(path, .08, .01, 1.1, 12), IVORY(), e)

def m_baleen():
    e = root('baleen')
    mk('lips', torus(.3, .06, 28, 8, .6), BODY(), e)
    mk('inside', sphere(.28, (0, 0, -.02), (1, 1, .25)), MOUTH(), e)
    for k in range(11):
        x = -.22 + .44 * k / 10; y = .04 * math.cos(x * 6)
        mk(f'plate{k}', loft([V((x, y, 0)), V((x, y, .15)), V((x * 1.05, y, .3))], [(.012, .05), (.012, .045), (.006, .02)], 6), BALEEN(), e)

# ---- eyes
def m_compound():
    e = root('compound')
    bm = blob(.32, 2, (1, 1, .75))
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < -.05], context='VERTS')
    mk('facets', bm, COMPOUND(), e, smooth=False)
    mk('rim', torus(.31, .04, 24, 8, .7), BODY(), e)

def m_beady():
    e = root('beady')
    mk('bead', sphere(.13, (0, 0, .06)), PUPIL(), e)
    mk('shine', sphere(.035, (.05, .04, .17)), EYE_W(), e)

def m_slit():
    e = root('slit'); eye_into(e, 1., pupil='SLIT')

def m_goggle():
    e = root('goggle'); eye_into(e, 1.45, lid=False, pupil='GOAT')
    mk('rim', xform(torus(.31, .07, 26, 10, .8), (0, 0, .12)), BODY_DARK(), e)

def m_triple():
    e = root('triple')
    mk('mound', sphere(.27, (0, 0, 0), (1, 1, .45)), BODY(), e)
    for x, y in [(-.1, -.1), (.12, -.06), (0, .13)]:
        eye_into(e, .5, V((x, y, .08)), lid=False)

def m_crystaleye():
    e = root('crystaleye')
    mk('socket', torus(.22, .07, 24, 8, .8), BODY(), e)
    mk('gem', lathe([(.01, -.05), (.2, .08), (.16, .2), (.01, .3)], 8, 8), CRYSTAL(), e, smooth=False)

# ---- limbs (feet for the leg rig + flipper)
def m_hoof():
    e = root('hoof')
    mk('hoof', lathe([(.01, 0), (.18, .01), (.16, .18), (.13, .24), (.01, .25)], 18, 10), HOOF(), e)
    mk('tuft', blob(.17, 2, (1, 1, .7), (0, 0, .27), .05, 6, 3, 2), BODY_DARK(), e)

def m_stompfoot():
    e = root('stompfoot')
    mk('pad', lathe([(.01, 0), (.34, .02), (.33, .2), (.24, .32), (.01, .34)], 22, 10), BODY_DARK(), e)
    for k, a in enumerate((-.5, -.17, .17, .5)):
        mk(f'nail{k}', sphere(1, (math.cos(a) * .32, math.sin(a) * .32, .08), (.06, .07, .05)), IVORY(), e)

def m_padfoot():
    e = root('padfoot')
    mk('paw', sphere(1, (.05, 0, .08), (.26, .22, .1)), BODY_DARK(), e)
    for k, (x, y) in enumerate([(.26, -.12), (.3, -.04), (.3, .04), (.26, .12)]):
        mk(f'bean{k}', sphere(.05, (x, y, .08), (1, 1, .8), 10, 8), PAD(), e)

def m_talonfoot():
    e = root('talonfoot'); foot_into(e, True)
    mk('sickle', taper(spline([(0, 0, .12), (.08, 0, .3), (.22, 0, .32), (.3, 0, .2)], 12), .06, .004, 1, 10), IVORY(), e)

def m_springfoot():
    e = root('springfoot')
    sole = spline([(-.1, 0, .04), (.2, 0, .03), (.5, 0, .02)], 10)
    mk('sole', loft(sole, [(.1, .035)] * 10, 12), BODY_DARK(), e)
    for k, y in enumerate((-.06, .06)):
        mk(f'toe{k}', taper(spline([(.45, y, .03), (.6, y * 1.5, .03), (.68, y * 1.8, 0)], 6), .03, .005, 1, 8), BODY_DARK(), e)

def m_flipper():
    e = root('flipper')
    def fn(u, v):
        w = .25 * (1 - v * .3) + .12 * math.sin(math.pi * v)
        return ((u - .5) * 2 * w - .25 * v * v, .02 * math.sin(u * math.pi), v)
    mk('paddle', surface(fn, 8, 12), BODY(), e)
    for k, u in enumerate((.2, .5, .8)):
        mk(f'bone{k}', taper([V(fn(u, v / 6)) + V((0, .015, 0)) for v in range(7)], .03, .01, 1, 6), BODY_DARK(), e)

# ---- weapons
def m_tailclub():
    e = root('tailclub')
    mk('handle', taper(spline([(0, 0, 0), (0, 0, .25), (0, 0, .4)], 6), .12, .1, 1, 12), BODY(), e)
    mk('club', blob(.3, 3, (1, 1, .85), (0, 0, .62), .06, 4, 11, 2), ARMOR(), e)
    for k in range(7):
        a = k / 6 * math.tau; d = V((math.cos(a), math.sin(a), .3)).normalized() if k < 6 else V((0, 0, 1))
        p0 = V((0, 0, .62)) + d * .25
        mk(f'spk{k}', taper([p0, p0 + d * .22], .06, .003, 1, 8), IVORY(), e)

def m_stinger():
    e = root('stinger')
    path = spline([(0, 0, 0), (.03, 0, .25), (.12, 0, .45), (.26, 0, .55)], 18); N = len(path)
    mk('tail', loft(path, [.12 - .05 * i / N for i in range(N)], 12, prof=lambda t, a: 1 + .18 * abs(math.sin(t * math.pi * 4))), BODY(), e)
    mk('bulb', blob(.11, 2, (1.2, 1, 1), (.3, 0, .57), .01, 6, 4, 2), PATTERN(), e)
    mk('sting', taper(spline([(.38, 0, .58), (.5, 0, .55), (.56, 0, .46)], 8), .04, .002, 1, 8), IVORY(), e)

def m_antlers():
    e = root('antlers')
    main = spline([(0, 0, 0), (-.05, 0, .4), (-.2, 0, .8), (-.45, 0, 1.05)], 18)
    mk('beam', taper(main, .08, .02, 1, 10), ANTLER(), e)
    for k, (i, d) in enumerate([(5, (.25, .1, .3)), (10, (.2, -.12, .35)), (14, (.1, .15, .3))]):
        p0 = main[i]
        mk(f'tine{k}', taper(spline([p0, p0 + V(d) * .6, p0 + V(d) + V((.05, 0, .1))], 8), .045, .01, 1, 8), ANTLER(), e)
    mk('burr', torus(.09, .035, 16, 8, .7), ANTLER(), e)

def m_armor():
    e = root('armor')
    for row in range(3):
        n = 4 - row % 2
        for k in range(n):
            x = (k - (n - 1) / 2) * .2; y = (row - 1) * .17
            mk(f'pl{row}{k}', xform(blob(1, 2, (.14, .12, .05)), (x, y, .05 + .03 * (1 - abs(x))), rotm('Y', -x * .6)), ARMOR(), e)

def m_quills():
    e = root('quills')
    mk('base', sphere(.18, (0, 0, 0), (1, 1, .5)), BODY(), e)
    for k in range(16):
        a = random.uniform(0, math.tau); tilt = random.uniform(.1, .7); L = random.uniform(.5, .85)
        d = V((math.sin(tilt) * math.cos(a), math.sin(tilt) * math.sin(a), math.cos(tilt))); p0 = d * .08
        mk(f'q{k}', taper([p0, p0 + d * L * .5, p0 + d * L * .8], .025, .01, 1, 6), IVORY(), e)
        mk(f'qt{k}', taper([p0 + d * L * .8, p0 + d * L], .01, .002, 1, 6), PUPIL(), e)

def m_shockorgan():
    e = root('shockorgan')
    mk('dome', sphere(.22, (0, 0, 0), (1, 1, .6)), BODY(), e)
    mk('orb', blob(.15, 2, (1, 1, 1), (0, 0, .25), .02, 8, 2, 2), ELEC(), e)
    for k, sd in enumerate((-1, 1)):
        mk(f'fin{k}', surface(lambda u, v, sd=sd: (sd * (.1 + .22 * v), 0, .05 + .35 * v * (1 - u * .5) + (u - .5) * .25 * (1 - v)), 4, 4), BODY(), e)
    for k in range(4):
        a = k / 4 * math.tau + .4; pts = [V((0, 0, .3))]
        for j in range(1, 5):
            r = .12 * j; pts.append(V((math.cos(a) * r + random.uniform(-.04, .04), math.sin(a) * r + random.uniform(-.04, .04), .3 + .06 * j)))
        mk(f'arc{k}', taper(pts, .015, .004, 1, 5), ELEC(), e, smooth=False)

# ---- social
def m_crest():
    e = root('crest')
    for k in range(5):
        a = -.55 + k * .275; d = V((-.35, math.sin(a), math.cos(a))).normalized(); L = .75 - abs(a) * .3
        path = [d * L * t + V((-.12 * t * t, 0, 0)) for t in (i / 10 for i in range(11))]
        mk(f'vane{k}', blade(path, .1), PATTERN(), e)
        mk(f'shaft{k}', taper(path, .018, .004, 1, 6), BODY(), e)

def m_plume():
    e = root('plume')
    for k, (sy, L) in enumerate([(-.25, 1.1), (0, 1.3), (.25, 1.1)]):
        path = [V((-1. * t * L, sy * t, .6 * t * L - .45 * t * t * L)) for t in (i / 14 for i in range(15))]
        mk(f'vane{k}', blade(path, .17, .012, 8, .5), PATTERN(), e)
        mk(f'shaft{k}', taper(path, .02, .004, 1, 6), BODY(), e)
        tip = path[11]
        mk(f'spot{k}', sphere(.08, tip + V((0, 0, .015)), (1.3, 1, .2), 12, 8), EYESPOT(), e)

def m_lantern():
    e = root('lantern')
    mk('stalk', taper(spline([(0, 0, 0), (.05, 0, .4), (.25, 0, .7), (.45, 0, .65)], 16), .04, .02, 1, 8), BODY(), e)
    mk('bulb', blob(.11, 2, (1, 1, 1.2), (.48, 0, .55), .01, 6, 2, 2), LANTERN(), e)
    mk('cap', sphere(.07, (.47, 0, .65), (1, 1, .5)), BODY(), e)

def m_dewlap():
    e = root('dewlap')
    def fn(u, v):
        a = u * math.pi; r = .1 + v * .55
        return (math.cos(a) * r * .9, .02 * math.sin(u * 14) * v, math.sin(a) * r)
    mk('flap', surface(fn, 16, 6), PATTERN(), e)
    for k in range(1, 5):
        a = k / 5 * math.pi
        mk(f'vein{k}', taper([V((math.cos(a) * r * .9, .012, math.sin(a) * r)) for r in (.1, .3, .5, .62)], .015, .005, 1, 6), BODY(), e)

def m_sail():
    e = root('sail'); tops = []
    for k in range(6):
        x = -.6 + k * .24; h = .5 + .5 * math.sin((k + .5) / 6 * math.pi); tops.append((x, h))
        mk(f'spine{k}', taper([V((x, 0, 0)), V((x - .05, 0, h * .5)), V((x - .1, 0, h))], .035, .008, 1, 6), IVORY(), e)
    def fn(u, v):
        kf = u * 5; i = min(int(kf), 4); f = kf - i; x0, h0 = tops[i]; x1, h1 = tops[i + 1]
        h = (h0 + (h1 - h0) * f) * (1 - .12 * math.sin(f * math.pi))
        return (x0 + (x1 - x0) * f - .1 * v, 0, v * h * .97)
    mk('membrane', surface(fn, 25, 6), MEMBRANE(), e)

def m_petals():
    e = root('petals')
    for k in range(8):
        a = k / 8 * math.tau; d = V((math.cos(a), math.sin(a), .9)).normalized()
        path = [d * (.05 + .5 * t) + V((0, 0, .08 * math.sin(t * math.pi))) for t in (i / 9 for i in range(10))]
        mk(f'p{k}', blade(path, .13, .015, 8, .6), PATTERN(), e)
    mk('center', blob(.1, 2, (1, 1, .7), (0, 0, .05), .02, 8, 2, 2), LANTERN(), e)

# ---- details
def m_camo():
    e = root('camo')
    for k in range(6):
        a = k * 1.1; r = .18 * (k % 3); c = V((math.cos(a) * r, math.sin(a) * r, .02)); d = V((math.cos(a + 1), math.sin(a + 1), 0))
        path = [c - d * .2 + d * .4 * t + V((0, 0, .03 * math.sin(t * math.pi))) for t in (i / 8 for i in range(9))]
        mk(f'leaf{k}', blade(path, .12, .01), CAMO(), e)

def m_regen():
    e = root('regen')
    for k, (p, r) in enumerate([((0, 0, .1), .16), ((.15, .08, .07), .11), ((-.12, .1, .06), .1), ((.02, -.15, .06), .12)]):
        mk(f'g{k}', blob(r, 2, (1, 1, 1), p, .01, 8, k, 2), REGEN(), e)

def m_glowspots():
    e = root('glowspots')
    for k in range(7):
        a = k * 2.4; r = .06 + .045 * k
        mk(f's{k}', sphere(.05 + .012 * (k % 3), (math.cos(a) * r, math.sin(a) * r, 0), (1, 1, .4), 12, 8), GLOW(), e)

def m_whiskers():
    e = root('whiskers')
    mk('pad', sphere(.12, (0, 0, 0), (1, 1, .5)), BODY(), e)
    for i, sd in enumerate((-1, 1)):
        for k in range(3):
            a = (k - 1) * .35
            path = spline([(0, sd * .05, .04), (math.cos(a) * .3, sd * (.25 + .1 * abs(a)), .12 + math.sin(a) * .1), (math.cos(a) * .6 - .1, sd * .6, .05 + math.sin(a) * .2)], 10)
            mk(f'w{i}{k}', taper(path, .012, .002, 1, 5), IVORY(), e)

def m_carapace():
    e = root('carapace')
    mk('shell', lathe([(.6, 0), (.62, .08), (.5, .28), (.28, .42), (.01, .47)], 28, 14, prof=lambda t, a: 1 + .04 * math.cos(a * 8)), SHELL(), e)
    for k, (R, z) in enumerate([(.56, .14), (.4, .33)]):
        mk(f'ridge{k}', xform(torus(R, .03, 32, 6, .8), (0, 0, z)), BODY_DARK(), e)

def m_mane():
    e = root('mane')
    for k in range(26):
        a = random.uniform(0, math.tau); rr = random.uniform(0, .25); p0 = V((math.cos(a) * rr, math.sin(a) * rr, 0))
        d = V((random.uniform(-.6, .2), random.uniform(-.3, .3), 1)).normalized(); L = random.uniform(.3, .55)
        mk(f'f{k}', taper(spline([p0, p0 + d * L * .5 + V((-.05, 0, 0)), p0 + d * L + V((-.15, 0, -.05))], 6), .05, .004, 1, 6), FUR(), e)

NEW_PARTS = [m_c_proboscis, m_c_jet, m_c_electric, m_c_toxin, m_c_shell, m_c_tendril,
             m_snout, m_mandibles, m_spitter, m_sucker, m_tusks, m_baleen,
             m_compound, m_beady, m_slit, m_goggle, m_triple, m_crystaleye,
             m_hoof, m_stompfoot, m_padfoot, m_talonfoot, m_springfoot, m_flipper,
             m_tailclub, m_stinger, m_antlers, m_armor, m_quills, m_shockorgan,
             m_crest, m_plume, m_lantern, m_dewlap, m_sail, m_petals,
             m_camo, m_regen, m_glowspots, m_whiskers, m_carapace, m_mane]

# ================================================================ jawed mouths, arms, more details
FUNGUS = lambda: mat('FUNGUS', '#e0803a', .5)
KERATIN = lambda: mat('KERATIN', '#3a3430', .35)

def jaw_half(name, L, W, D, side, nteeth, tooth, kind='cone', tusk=0., nostrils=False, tongue=False, beak=False, seed=0):
    """One half of a hinged jaw. Hinge at the origin, jaw reaching out along +Z.
    side=-1 builds the upper jaw (on -X), side=+1 the lower jaw; their flat biting
    faces meet near X=0 so the game can swing them open around the hinge."""
    e = root(name); N = 18; path = []; radii = []
    for i in range(N):
        t = i / (N - 1)
        path.append(V((side * D * .72 * (1 - .3 * t), 0, L * t)))
        tipf = math.sqrt(max(0., 1 - ((t - .78) / .22) ** 2)) if t > .78 else 1.
        radii.append((W * (1 - .3 * t * t) * tipf + .006, D * (1 - .45 * t) * tipf + .006))
    def prof(t, a):
        inner = max(0., -math.sin(a) * -side)          # loft frame y is -X
        return 1 - .55 * inner ** 1.5 + .03 * math.sin(a * 5 + t * 9) * (1 - inner)
    bm = loft(path, radii, 22, prof); sculpt(bm, .008, 6, seed, 2)
    mk(name + '_bone', bm, BODY(), e)
    face = lambda t: side * D * (.72 * (1 - .3 * t) - .45 * (1 - .45 * t))   # x of the flat biting face
    mk(name + '_gum', sphere(1, (face(.45) + side * .004, 0, L * .45), (D * .05, W * .7, L * .43)), MOUTH(), e)
    if tongue:
        tg = spline([(face(.1), 0, L * .08), (face(.4) - side * .02, 0, L * .4), (face(.7) - side * .03, 0, L * .62)], 10); n = len(tg)
        mk(name + '_tongue', loft(tg, [(W * .42 * (1 - i / n * .5), D * .12) for i in range(n)], 12), TONGUE(), e)
    for k in range(nteeth):
        t = (k + .7) / (nteeth + .4) * .84; z = L * t; ww = W * (1 - .3 * t * t) * .8
        for sy in (-1, 1):
            base = V((face(t), sy * ww, z))
            if kind == 'flat':
                mk(f'{name}_mol{k}{sy}', sphere(1, base + V((-side * tooth * .25, 0, 0)), (tooth * .45, tooth * .55, tooth * .6), 10, 8), IVORY(), e)
                continue
            ln = tooth * (1.25 if kind == 'saw' else 1) * (1 - .25 * t)
            tip = base + V((-side * ln, -sy * ww * .06, L * .02))
            mk(f'{name}_t{k}{sy}', taper([base - V((-side * .01, 0, 0)), base.lerp(tip, .5), tip], tooth * (.55 if kind == 'saw' else .38), .003, 1,
                                          3 if kind == 'saw' else 8), IVORY(), e, smooth=kind != 'saw')
    for sy in (-.4, .4):                                  # front incisors
        base = V((face(.93), sy * W * .5, L * .9))
        if kind == 'flat' and beak: continue
        mk(f'{name}_inc{sy}', taper([base, base + V((-side * tooth * .9, 0, L * .03))], tooth * .33, .003, 1, 8), IVORY(), e)
    if tusk:
        for sy in (-1, 1):
            base = V((face(.62), sy * W * .72, L * .62))
            mk(f'{name}_tusk{sy}', taper(spline([base, base + V((-side * tusk * .55, sy * .02, -.01)), base + V((-side * tusk, sy * .05, -.05))], 10), tusk * .2, .006, 1.1, 10), IVORY(), e)
    if nostrils:
        for sy in (-1, 1):
            c = V((side * D * 1.0, sy * W * .32, L * .9))
            mk(f'{name}_nb{sy}', sphere(1, c, (.03, .045, .05), 12, 8), BODY(), e)
            mk(f'{name}_nh{sy}', sphere(1, c + V((side * .022, 0, 0)), (.012, .02, .025), 8, 6), PUPIL(), e)
    if beak:
        tip = spline([(face(.75), 0, L * .75), (side * D * .5, 0, L * 1.02), (side * D * .1, 0, L * 1.08)], 10); n = len(tip)
        mk(name + '_beak', loft(tip, [(W * .55 * (1 - i / n) + .01, D * .5 * (1 - i / n) + .01) for i in range(n)], 14), KERATIN(), e)
    # scaly ridges along the outside of the jaw
    for k in range(5):
        t = .15 + k * .15; c = V((side * D * (.72 * (1 - .3 * t) + .42 * (1 - .45 * t)), 0, L * t))
        mk(f'{name}_sc{k}', sphere(1, c, (.012, W * .45 * (1 - .3 * t), .03)), BODY_DARK(), e)

def m_crocjaw():
    jaw_half('crocjaw_up', .9, .19, .13, -1, 8, .07, nostrils=True, seed=1)
    jaw_half('crocjaw_lo', .86, .17, .11, 1, 8, .065, tongue=True, seed=2)

def m_sawjaw():
    jaw_half('sawjaw_up', .5, .3, .13, -1, 6, .1, 'saw', seed=3)
    jaw_half('sawjaw_lo', .46, .28, .12, 1, 6, .095, 'saw', tongue=True, seed=4)

def m_crusher():
    jaw_half('crusher_up', .4, .32, .17, -1, 3, .07, seed=5)
    jaw_half('crusher_lo', .42, .34, .22, 1, 3, .06, tusk=.3, tongue=True, seed=6)

def m_grinder():
    jaw_half('grinder_up', .42, .27, .15, -1, 4, .09, 'flat', beak=True, seed=7)
    jaw_half('grinder_lo', .4, .25, .14, 1, 4, .09, 'flat', tongue=True, beak=True, seed=8)

# ---- hands for the arm rig: +Z runs along the forearm, fingers curl toward +X
def digit(name, base, ctrl, r0, r1, m, e, claw=0., cm=None):
    path = spline([base] + ctrl, 10)
    mk(name, taper(path, r0, r1, .8, 10), m, e)
    if claw:
        d = (path[-1] - path[-3]).normalized(); tip = path[-1] + d * claw
        hook = tip + V((claw * .5, 0, -claw * .15))
        mk(name + '_claw', taper(spline([path[-1] - d * .01, tip, hook], 8), r1 * 1.15, .003, 1, 8), cm or IVORY(), e)

def m_hand_grasp():
    e = root('hand_grasp')
    mk('palm', blob(1, 3, (.12, .15, .13), (0, 0, .1), .01, 5, 2, 2), BODY(), e)
    for k, y in enumerate((-.09, 0, .09)):
        digit(f'gf{k}', V((.01, y, .2)), [V((.04, y * 1.1, .33)), V((.12, y * 1.15, .42)), V((.22, y * 1.15, .42))], .042, .026, BODY(), e, .04)
    digit('gthumb', V((.05, .12, .08)), [V((.12, .2, .14)), V((.2, .2, .2))], .042, .028, BODY(), e, .035)

def m_hand_claw():
    e = root('hand_claw')
    mk('paw', blob(1, 3, (.15, .19, .14), (0, 0, .1), .015, 5, 3, 2), BODY_DARK(), e)
    mk('tuft', blob(.13, 2, (1, 1.2, .6), (-.05, 0, .02), .05, 7, 4, 2), FUR(), e)
    for k, y in enumerate((-.11, 0, .11)):
        digit(f'cf{k}', V((.03, y, .2)), [V((.07, y * 1.1, .26))], .05, .04, BODY_DARK(), e)
        p0 = V((.08, y * 1.1, .27))
        mk(f'rake{k}', taper(spline([p0, p0 + V((.04, 0, .15)), p0 + V((.17, 0, .27)), p0 + V((.31, 0, .24))], 14), .045, .003, 1.1, 10), IVORY(), e)

def m_hand_scythe():
    e = root('hand_scythe')
    mk('knuckle', blob(1, 3, (.1, .09, .12), (0, 0, .06), .01, 6, 5, 2), CHITIN(), e)
    path = spline([(0, 0, .1), (.02, 0, .4), (.12, 0, .66), (.3, 0, .72), (.42, 0, .62)], 26); N = len(path)
    mk('blade', loft(path, [(.018, .07 * math.sin(math.pi * min(1, (i + 2) / N)) ** .6 + .006) for i in range(N)], 10,
                      prof=lambda t, a: 1 + .25 * max(0, -math.sin(a)) * (math.sin(t * 70) > 0)), CHITIN(), e)
    for k in range(6):
        b = path[4 + k * 3]; mk(f'spine{k}', taper([b + V((.045, 0, 0)), b + V((.1, 0, .03))], .015, .002, 1, 6), IVORY(), e)

def m_hand_pincer():
    e = root('hand_pincer')
    mk('propodus', blob(1, 3, (.16, .11, .24), (0, 0, .22), .02, 5, 6, 2), PATTERN(), e)
    for k in range(4):
        mk(f'knob{k}', sphere(.025, (-.12 + .02 * k, .07 * (-1) ** k, .14 + .07 * k), (1, 1, .8), 10, 8), BODY_DARK(), e)
    digit('fixed', V((-.06, 0, .4)), [V((-.07, 0, .55)), V((-.03, 0, .72)), V((.04, 0, .8))], .07, .015, PATTERN(), e)
    digit('dactyl', V((.08, 0, .38)), [V((.17, 0, .5)), V((.17, 0, .66)), V((.1, 0, .76))], .065, .015, PATTERN(), e)
    for k in range(4):
        mk(f'pt{k}', sphere(.018, (-.04 + .005 * k, 0, .5 + .06 * k), (1.4, 1, 1), 8, 6), IVORY(), e)
        mk(f'dt{k}', sphere(.018, (.12 - .01 * k, 0, .5 + .06 * k), (1.4, 1, 1), 8, 6), IVORY(), e)

def m_hand_shovel():
    e = root('hand_shovel')
    mk('palm', blob(1, 3, (.09, .24, .17), (0, 0, .14), .012, 5, 7, 2), BODY_DARK(), e)
    mk('palmpad', sphere(1, (.07, 0, .16), (.03, .17, .12)), PAD(), e)
    for k in range(5):
        y = (k - 2) * .09; b = V((.0, y, .28))
        mk(f'dig{k}', loft(spline([b, b + V((.03, y * .1, .12)), b + V((.08, y * .15, .2))], 10), [(.034 * (1 - i / 11) + .012, .016) for i in range(10)], 8), IVORY(), e)

def m_tentseg():
    e = root('tentseg')
    mk('seg', lathe([(.01, -.05), (.95, 0), (1., .5), (.9, 1.), (.01, 1.05)], 14, 14), BODY(), e)
    for k, z in enumerate((.28, .72)):
        mk(f'suck{k}', sphere(1, (.85, 0, z), (.18, .42, .2), 12, 8), PAD(), e)
        mk(f'suckh{k}', sphere(1, (.98, 0, z), (.06, .18, .09), 8, 6), MOUTH(), e)

# ---- more details
def m_gills():
    e = root('gills')
    for k in range(4):
        y = (k - 1.5) * .11
        ridge = spline([(-.22, y, 0), (0, y + .01, .05), (.22, y, 0)], 14)
        mk(f'gr{k}', loft(ridge, [(.03, .025)] * 14, 10), BODY(), e)
        mk(f'gs{k}', sphere(1, (0, y + .045, .02), (.2, .016, .022)), MOUTH(), e)
        for j in range(5):
            x = -.14 + j * .07; b = V((x, y + .045, .02))
            mk(f'gf{k}{j}', taper(spline([b, b + V((0, .02, .04)), b + V((0, .05, .05))], 6), .012, .003, 1, 6), TONGUE(), e)

def m_barnacles():
    e = root('barnacles'); rnd = random.Random(21)
    for k in range(7):
        a = k * 2.3; r = .07 + .04 * k; c = V((math.cos(a) * r * .9, math.sin(a) * r * .9, 0)); sc = .7 + rnd.random() * .6
        bm = lathe([(.085 * sc, 0), (.08 * sc, .03 * sc), (.05 * sc, .1 * sc), (.035 * sc, .115 * sc)], 10, 8,
                   prof=lambda t, a: 1 + .12 * math.cos(a * 6))
        mk(f'cone{k}', xform(bm, c), SHELL(), e, smooth=False)
        mk(f'hole{k}', sphere(.03 * sc, c + V((0, 0, .11 * sc)), (1, 1, .4), 10, 6), MOUTH(), e)

def m_scales():
    e = root('scales')
    for i in range(5):
        for j in range(4):
            x = -.24 + i * .12; y = -.18 + j * .12 + (i % 2) * .06
            if abs(y) > .23: continue
            bm = sphere(1, (0, 0, 0), (.075, .065, .016), 14, 8); xform(bm, (x, y, .02 + .01 * math.cos(x * 6)), rotm('Y', .38))
            mk(f'sc{i}{j}', bm, PATTERN() if (i + j) % 3 else BODY_DARK(), e)

def m_warts():
    e = root('warts')
    for k in range(8):
        a = k * 2.4; r = .05 + .035 * k; c = V((math.cos(a) * r, math.sin(a) * r, 0)); s = .05 + .015 * (k % 3)
        mk(f'w{k}', blob(s, 2, (1, 1, .8), c, s * .2, 9, k, 2), BODY_DARK(), e)
        mk(f'wt{k}', sphere(s * .38, c + V((0, 0, s * .75)), (1, 1, .6), 10, 6), SPITM(), e)

def m_eyespots():
    e = root('eyespots')
    for k, (x, s) in enumerate(((-.12, 1.), (.17, .7))):
        mk(f'o{k}', sphere(1, (x, 0, 0), (.2 * s, .16 * s, .02)), PATTERN(), e)
        mk(f'r{k}', sphere(1, (x, 0, .012), (.15 * s, .12 * s, .02)), PUPIL(), e)
        mk(f'i{k}', sphere(1, (x, 0, .022), (.1 * s, .085 * s, .02)), EYESPOT(), e)
        mk(f'h{k}', sphere(1, (x - .04 * s, .03 * s, .035), (.028 * s, .028 * s, .012)), EYE_W(), e)

def m_fungus():
    e = root('fungus')
    for k, (x, y, h, r) in enumerate([(0, 0, .22, .13), (.14, .06, .14, .08), (-.12, .09, .12, .07), (.06, -.13, .1, .06), (-.08, -.1, .16, .09)]):
        mk(f'st{k}', xform(lathe([(r * .45, 0), (r * .3, h * .5), (r * .28, h)], 10, 8), (x, y, 0)), FAT(), e)
        mk(f'cap{k}', xform(lathe([(r * .3, h * .9), (r, h * .95), (r * .9, h * 1.15), (r * .4, h * 1.32), (.002, h * 1.36)], 16, 10), (x, y, 0)),
           FUNGUS() if k % 2 == 0 else GLOW(), e)
        if k % 2 == 0:
            for j in range(4):
                a = j * 1.6 + k; mk(f'dot{k}{j}', sphere(r * .13, (x + math.cos(a) * r * .55, y + math.sin(a) * r * .55, h * 1.22), (1, 1, .5), 8, 6), IVORY(), e)

def m_crystals():
    e = root('crystals'); rnd = random.Random(5)
    mk('base', blob(.15, 2, (1.3, 1.1, .45), (0, 0, 0), .03, 6, 9, 2), STONE(), e)
    for k in range(6):
        h = .2 + rnd.random() * .3; r = .045 + rnd.random() * .03
        bm = lathe([(.002, 0), (r, .03), (r, h * .8), (.002, h)], 6, 4)
        a = k / 6 * math.tau; tilt = .25 + rnd.random() * .3
        xform(bm, (math.cos(a) * .08, math.sin(a) * .07, .02), rotm(V((-math.sin(a), math.cos(a), 0)), tilt))
        mk(f'cr{k}', bm, CRYSTAL(), e, smooth=False)

def m_ears():
    e = root('ears')
    def fn(u, v):
        w = .17 * math.sin(math.pi * min(1, v * 1.15 + .08)) ** .7
        x = (u - .5) * 2 * w; return (-.12 * v * v + .05 * ((u - .5) * 2) ** 2, x, v * .55)
    mk('ear', surface(fn, 10, 12), BODY(), e)
    def fi(u, v):
        x, y, z = fn(.15 + u * .7, .1 + v * .75); return (x + .012, y, z)
    mk('inner', surface(fi, 8, 10), PATTERN(), e)
    mk('tip', blob(.04, 2, (1, 1, 1.6), (-.12, 0, .56), .015, 9, 2, 2), FUR(), e)
    mk('earbase', sphere(1, (0, 0, .02), (.08, .12, .05)), BODY(), e)

NEW2_PARTS = [m_crocjaw, m_sawjaw, m_crusher, m_grinder,
              m_hand_grasp, m_hand_claw, m_hand_scythe, m_hand_pincer, m_hand_shovel, m_tentseg,
              m_gills, m_barnacles, m_scales, m_warts, m_eyespots, m_fungus, m_crystals, m_ears]

# ================================================================ skeletal parts
BONE = lambda: mat('BONE', '#e2d3b4', .5)
DARK = lambda: mat('SOCKET', '#1c100b', .9)

def longbone(name, a, b, r, e, m=None, flare=1.7, segs=12):
    """A single long bone: thin shaft, flared knobbly ends."""
    a, b = V(a), V(b); N = 16; path = [a.lerp(b, i / (N - 1)) for i in range(N)]; rad = []
    for i in range(N):
        t = i / (N - 1); end = max(0., abs(t - .5) * 2 - .45) / .55
        rad.append(r * (.72 + (flare - .72) * end ** 2) * (math.sqrt(max(.02, 1 - ((abs(t - .5) * 2 - .88) / .12) ** 2)) if abs(t - .5) * 2 > .88 else 1))
    bm = loft(path, rad, segs, lambda t, a: 1 + .14 * math.cos(2 * a) * abs(t - .5) * 2); sculpt(bm, r * .16, 3 / max(r, .02) * .25, sum(map(ord, name)) % 17, 2)
    mk(name, bm, m or BONE(), e)

def bonechain(name, pts, r, e, claw=0.):
    for i in range(len(pts) - 1): longbone(f'{name}_{i}', pts[i], pts[i + 1], r * (1 - .13 * i), e)
    if claw:
        d = (V(pts[-1]) - V(pts[-2])).normalized(); p = V(pts[-1])
        mk(name + '_claw', taper(spline([p - d * .01, p + d * claw * .55 + V((0, 0, .03)), p + d * claw + V((.02, 0, -.04))], 10), r * 1.1, .003, .9, 10), KERATIN(), e)

def vertebra_into(e, n, off, s=1., spine=.4, lean=-.16):
    off = V(off)
    bm = lathe([(.02, -.1), (.105, -.095), (.07, 0), (.105, .095), (.02, .1)], 16, 14)
    xform(bm, (0, 0, 0), rotm('Y', math.pi / 2)); bmesh.ops.scale(bm, vec=V((s, s, s)), verts=bm.verts); mk(n + '_cent', xform(bm, off), BONE(), e)
    path = [off + V((lean * s * t * t, 0, s * (.05 + spine * t))) for t in (i / 13 for i in range(14))]
    bm = loft(path, [(.028 * s * (1 + .5 * (t > 11)), s * (.075 - .03 * math.sin(math.pi * t / 13))) for t in range(14)], 12, lambda t, a: 1 + .08 * math.sin(t * 17 + a)); sculpt(bm, .008 * s, 11, 3, 2)
    mk(n + '_spine', bm, BONE(), e)
    for sd in (-1, 1):
        longbone(f'{n}_tp{sd}', off + V((0, sd * .05 * s, .06 * s)), off + V((-.05 * s, sd * .23 * s, .1 * s)), .03 * s, e)

def m_vertebra(): vertebra_into(root('vertebra'), 'vx', (0, 0, 0), 1., .28)

def m_ribpair():
    e = root('ribpair')
    for sd in (-1, 1):
        path = spline([(0, sd * .08, .92), (-.05, sd * .62, .72), (-.1, sd * .93, .05), (-.06, sd * .74, -.6), (.05, sd * .26, -.9)], 26); n = len(path)
        mk(f'rib{sd}', loft(path, [(.05 * (1 - .4 * i / n), .075 * (1 - .4 * i / n)) for i in range(n)], 10), BONE(), e)

def m_vertspines():
    e = root('vertspines')
    for k in range(5): vertebra_into(e, f'v{k}', ((2 - k) * .25, 0, .03 - .012 * (k - 2) ** 2), 1. - .07 * abs(k - 2), .44 - .05 * abs(k - 2))

def m_ribcage():
    e = root('ribcage')
    for k in range(5):
        x = (k - 2) * .17; L = .46 - .045 * abs(k - 1.5)
        path = [V((x - .1 * (y / L) ** 2 + .03 * y, y, .075 - .2 * (y / .45) ** 2)) for y in (L * (i / 12 - 1) for i in range(25))]
        bm = loft(path, [(.05 * (1 + .25 * abs(i / 12 - 1) ** 3), .034) for i in range(25)], 12); sculpt(bm, .008, 9, k, 2)
        mk(f'rib{k}', bm, BONE(), e)

def m_skullmask():
    e = root('skullmask')
    bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=5, radius=1.)
    g = lambda d, c, w: math.exp(-((d - V(c).normalized()).length / w) ** 2)
    for v in bm.verts:
        d = v.co.normalized()
        r = 1 + .05 * g(d, (-.7, 0, .7), .5)
        fx = max(0., d.x); snout = fx ** 2
        x = d.x * (.36 + .3 * snout); y = d.y * (.3 - .13 * snout); z = d.z * (.3 - .1 * snout)
        for sd in (-1, 1):
            r -= .42 * g(d, (.62, sd * .62, .42), .27)                       # eye socket
            r += .13 * g(d, (.42, sd * .5, .78), .2)                          # brow ridge
            r += .16 * g(d, (.5, sd * .9, -.02), .26)                         # cheekbone
            r -= .16 * g(d, (-.15, sd * 1., .1), .3)                          # temple
            r -= .3 * g(d, (.97, sd * .12, .24), .09)                        # nostril
        r += .05 * g(d, (-.2, 0, 1), .16) * (1 if abs(d.y) < .2 else 0)
        v.co = V((x, y, z)) * r
    sculpt(bm, .012, 7, 8, 3)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < -.09], context='VERTS')
    mk('skull', bm, BONE(), e)
    for sd in (-1, 1):
        mk(f'orbit{sd}', sphere(1, (.25, sd * .115, .1), (.075, .045, .06), 16, 10), DARK(), e)
        for k in range(6):
            x = .28 + k * .055; y = sd * (.15 - .012 * k * k * .4)
            mk(f'tooth{sd}{k}', taper(spline([(x, y, -.05), (x + .005, y * 1.03, -.1), (x + .005, y, -.16 - .03 * (k == 4))], 7), .024, .004, .8, 8), IVORY(), e)

def m_ramhorn():
    e = root('ramhorn'); N = 74; path = []; rad = []
    for i in range(N):
        t = i / (N - 1); a = t * 5.6; R = .34 * (1 - .52 * t)
        path.append(V((-.34 + R * math.cos(a), -.34 * t ** 1.2, .04 + R * math.sin(a)))); rad.append((.135 * (1 - t) ** .75 + .006, .115 * (1 - t) ** .75 + .006))
    mk('horn', loft(path, rad, 20, lambda t, a: 1 + .07 * (abs(math.sin(t * 62)) - .5) * (1 - t * .5) + .06 * math.cos(3 * a)), mat('HORN', '#8a6f4c', .5), e)

def m_bonecrown():
    e = root('bonecrown'); ring = torus(.27, .055, 40, 12, .9); sculpt(ring, .02, 8, 2, 2); mk('ring', ring, BONE(), e)
    for k in range(9):
        a = k / 9 * math.tau; d = V((math.cos(a), math.sin(a), 0)); L = .5 if k == 0 else (.42 if k % 2 == 0 else .28); p = d * .27
        bm = taper(spline([p, p + d * .05 + V((0, 0, L * .4)), p + d * .13 + V((0, 0, L * .8)), p + d * .1 + V((0, 0, L))], 16), .058, .004, .9, 12, lambda t, a: 1 + .08 * math.cos(4 * a + t * 3))
        mk(f'spike{k}', bm, BONE(), e)

def m_stegoplates():
    e = root('stegoplates')
    for k in range(5):
        x = (2 - k) * .26; y = .07 * (-1) ** k; H = (.34, .5, .62, .48, .3)[k]; N = 16
        path = [V((x - .1 * (i / (N - 1)) ** 2 * H, y * (1 + .5 * i / N), H * i / (N - 1))) for i in range(N)]
        rad = []
        for i in range(N):
            t = i / (N - 1); w = (.35 + 1.0 * math.sin(math.pi * min(1, t * .62 + .2)) ** 1.3) * (1 - t ** 3.2)
            rad.append((.034 * (1 - .75 * t) + .004, H * .31 * w + .006))
        bm = loft(path, rad, 22, lambda t, a: 1 + .035 * math.sin(a * 2 + t * 22)); sculpt(bm, .008, 8, k, 3); mk(f'plate{k}', bm, BONE(), e)

def m_thagomizer():
    e = root('thagomizer'); N = 14
    mk('core', loft([V((0, 0, .62 * i / (N - 1))) for i in range(N)], [.17 * (1 - .5 * i / N) * (1 + .1 * math.sin(i * 1.9)) for i in range(N)], 18), BODY(), e)
    for k, (z, sd) in enumerate(((.2, 1), (.2, -1), (.48, 1), (.48, -1))):
        L = .75 if z < .3 else .62; b = V((-.04, sd * .08, z))
        bm = taper(spline([b, b + V((-.08, sd * L * .45, .12)), b + V((-.12, sd * L * .85, .3)), b + V((-.12, sd * L, .42))], 22), .085, .004, .85, 14, lambda t, a: 1 + .05 * math.cos(5 * a) * (1 - t))
        mk(f'spike{k}', bm, BONE(), e)

def m_bonespur():
    e = root('bonespur')
    for k, (x, L, r) in enumerate(((.05, .72, .085), (-.12, .42, .06), (.19, .3, .05))):
        path = spline([(x, 0, -.02), (x - .02, 0, L * .4), (x - .14 * L, 0, L * .8), (x - .34 * L, 0, L)], 22); n = len(path)
        bm = loft(path, [(r * .42 * (1 - i / n) ** .8 + .003, r * (1 - i / n) ** .7 + .004) for i in range(n)], 14); sculpt(bm, .006, 9, k, 2)
        mk(f'spur{k}', bm, BONE(), e)

def bonejaw_half(name, side, L):
    e = root(name)
    for sd in (-1, 1):
        path = spline([(side * .05, sd * .2, -.02), (side * .07, sd * .21, L * .35), (side * .055, sd * .14, L * .75), (side * .04, sd * .02, L)], 26); n = len(path)
        bm = loft(path, [(.032, .062 * (1 - .35 * i / n)) for i in range(n)], 14); sculpt(bm, .007, 9, 4 + sd, 2); mk(f'{name}_ram{sd}', bm, BONE(), e)
        for k in range(7):
            q = path[7 + k * 2 + (k > 3)]; ln = .075 + .07 * (k == 5) + .012 * (k % 2)
            mk(f'{name}_t{sd}{k}', taper(spline([q + V((side * -.03, 0, 0)), q + V((-side * (.03 + ln * .6), 0, .008)), q + V((-side * (.03 + ln), -sd * .012, -.005))], 8), .024, .003, .85, 8), IVORY(), e)
        if side > 0: longbone(f'{name}_cor{sd}', (.06, sd * .2, .05), (-.1, sd * .2, .03), .026, e)
    if side < 0:
        path = spline([(-.16, 0, -.02), (-.15, 0, L * .4), (-.07, 0, L * .9)], 18); n = len(path)
        bm = loft(path, [(.17 * (1 - .7 * i / n), .055) for i in range(n)], 18); sculpt(bm, .01, 7, 9, 3); mk(name + '_nasal', bm, BONE(), e)
        for sd in (-1, 1): mk(f'{name}_nos{sd}', sphere(1, (-.135, sd * .045, L * .72), (.03, .02, .05), 10, 8), DARK(), e)
    mk(name + '_dark', sphere(1, (side * .05, 0, .04), (.045, .15, .06)), DARK(), e)

def m_bonejaw():
    bonejaw_half('bonejaw_up', -1, .66); bonejaw_half('bonejaw_lo', 1, .62)

def m_bonelimb():
    e = root('bonelimb')
    bm = lathe([(.05, -.08), (.75, -.06), (.8, .03), (.46, .14), (.36, .35), (.34, .6), (.44, .84), (.72, .95), (.7, 1.04), (.05, 1.08)], 20, 30, prof=lambda t, a: 1 + .16 * math.cos(2 * a) * abs(t - .5) * 2 + .05 * math.cos(3 * a + t * 4))
    mk('shaft', bm, BONE(), e)
    for sd in (-1, 1):
        mk(f'cond{sd}', sphere(1, (0, sd * .42, 1.0), (.62, .5, .1), 16, 10), BONE(), e)
    path = [V((-.62 + .2 * abs(t - .5), .1, t)) for t in (.05 + .9 * i / 9 for i in range(10))]
    mk('fibula', loft(path, [.17 + .12 * abs(i / 4.5 - 1) ** 3 for i in range(10)], 10), BONE(), e)

def m_hand_bone():
    e = root('hand_bone')
    for k in range(6): mk(f'carp{k}', blob(.038, 2, (1, 1, .8), ((k % 2) * .03 - .01, (k - 2.5) * .035, .03 + .03 * (k % 2)), .01, 12, k, 2), BONE(), e)
    for k, y in enumerate((-.1, -.035, .035, .1)):
        b = V((0, y * .7, .07)); bonechain(f'f{k}', [b, b + V((.01, y * .35, .15)), b + V((.06, y * .6, .26)), b + V((.15, y * .7, .31))], .021, e, .15)
    bonechain('th', [V((.03, .1, .04)), V((.09, .18, .12)), V((.16, .18, .18))], .02, e, .1)

def m_bonefoot():
    e = root('bonefoot')
    for k in range(5): mk(f'tars{k}', blob(.05, 2, (1.1, 1, .8), ((k % 3) * .06 - .07, (k // 3) * .08 - .04, .07), .012, 11, k, 2), BONE(), e)
    for k, y in enumerate((-.12, 0, .12)):
        b = V((.07, y * .6, .08)); bonechain(f't{k}', [b, b + V((.13, y * .45, .03)), b + V((.24, y * .8, 0)), b + V((.32, y, -.04))], .028, e, .16)
    bonechain('spur', [V((-.07, 0, .07)), V((-.17, 0, .04))], .026, e, 0.)

def m_bonewing():
    e = root('bonewing'); rnd = random.Random(8)
    longbone('hum', (0, 0, 0), (.06, 0, .52), .05, e); longbone('ulna', (.06, 0, .5), (.15, 0, 1.02), .042, e); longbone('rad', (.0, 0, .52), (.1, 0, .98), .022, e)
    hand = V((.15, 0, 1.)); tips = [(-.6, 0, 2.05), (-.12, 0, 2.4), (.35, 0, 2.3), (.72, 0, 1.8)]; lines = []
    for k, t in enumerate(tips):
        path = spline([hand, (hand + V(t)) * .5 + V((0, .06, 0)), t], 17); lines.append(path)
        bonechain(f'fg{k}', [path[0], path[6], path[11], path[16]], .024, e)
    edges = [spline([(0, 0, .05), (-.35, .05, .9), tips[0]], 17)] + lines; bm = bmesh.new(); M = 8
    for a, b in zip(edges, edges[1:]):
        g = [[bm.verts.new(a[i].lerp(b[i], j / M) + V((0, .015 + .05 * math.sin(math.pi * j / M) * i / 16, 0)) - (a[i] - a[0]) * .13 * math.sin(math.pi * j / M) * (i / 16) ** 2) for j in range(M + 1)] for i in range(17)]
        hole = [(rnd.uniform(6, 15), rnd.uniform(1.5, 6.5), rnd.uniform(.9, 1.9)) for _ in range(4)]
        for i in range(16):
            for j in range(M):
                if any(math.hypot((i - hi) * .8, j - hj) < hr for hi, hj, hr in hole): continue
                bm.faces.new((g[i][j], g[i][j + 1], g[i + 1][j + 1], g[i + 1][j]))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.002); bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
    mk('membrane', bm, MEMBRANE(), e)

BONE_PARTS = [m_vertebra, m_ribpair, m_vertspines, m_ribcage, m_skullmask, m_ramhorn, m_bonecrown, m_stegoplates, m_thagomizer,
              m_bonespur, m_bonejaw, m_bonelimb, m_hand_bone, m_bonefoot, m_bonewing]

# ================================================================ biome parts (sea and land)
CORAL = lambda: mat('CORAL', '#ff7f6a', .6, double=True)
ICE = lambda: mat('ICE', '#a8dcf2', .12, alpha=.86)
SNOW = lambda: mat('SNOW', '#f2f6fa', .9)
LAVA = lambda: mat('LAVA', '#ff5a14', .4, emit=True)
BASALT = lambda: mat('BASALT', '#2c2826', .9)
MOSS = lambda: mat('MOSS', '#5f8a34', .95, double=True)
CACTUS = lambda: mat('CACTUS', '#4f7f45', .7)
WOOL = lambda: mat('WOOL', '#d8d0c0', 1.)

def finray(name, fn, us, e, r=.02, n=9, m=None, off=.008):
    for k, u in enumerate(us):
        mk(f'{name}{k}', taper([V(fn(u, v / (n - 1))) + V((0, off, 0)) for v in range(n)], r, .004, 1, 6), m or BODY(), e)

# ---- sea
def m_tailfin():
    e = root('tailfin')
    mk('stem', taper(spline([(0, 0, -.06), (0, 0, .12), (0, 0, .3)], 8), .15, .07, 1, 14), BODY(), e)
    def fn(u, v):
        s = u * 2 - 1; r = (.42 + .62 * abs(s) ** 1.5) * v
        a = s * 1.02; return (math.sin(a) * r * 1.05, .02 * math.sin(u * 40) * v, .14 + math.cos(a) * r * 1.05)
    mk('web', surface(fn, 30, 10), PATTERN(), e)
    finray('ray', fn, [i / 12 for i in range(13)], e, .022)

def m_dorsal():
    e = root('dorsal')
    H = lambda u: .3 + .5 * math.sin(math.pi * min(1, u * 1.25 + .08)) ** .8 * (1 - .35 * u)
    def fn(u, v):
        saw = 1 - .16 * abs(math.sin(u * math.pi * 7)) ** .5 * (1 if v > .8 else 0)
        return (.62 - 1.24 * u - .34 * v * v, .012 * math.sin(u * 30) * v, H(u) * v * saw)
    mk('web', surface(fn, 42, 9), PATTERN(), e)
    finray('ray', fn, [i / 7 for i in range(8)], e, .026, m=IVORY())

def m_pecfin():
    e = root('pecfin')
    mk('stem', taper(spline([(0, 0, -.03), (0, 0, .1), (-.03, 0, .2)], 6), .09, .06, 1, 12), BODY(), e)
    def fn(u, v):
        a = -1.05 + 1.35 * u; r = .95 * v * (1 - .38 * u ** 1.6)
        return (math.sin(a) * r, .1 * v * v + .02 * math.sin(u * 35) * v, .08 + math.cos(a) * r)
    mk('web', surface(fn, 24, 9), MEMBRANE(), e)
    finray('ray', fn, [i / 8 for i in range(9)], e, .022)

def branchy(e, m, base, d, L, r, depth, rnd, tag='b', tipm=None):
    """Recursive coral / antler style branching."""
    end = base + d * L; mid = base.lerp(end, .5) + V((rnd.uniform(-1, 1), rnd.uniform(-1, 1), 0)) * L * .12
    mk(tag, taper(spline([base, mid, end], 5), r, r * .68, 1, 7), m, e)
    if depth <= 0:
        mk(tag + 't', sphere(r * .85, end, u=7, v=5), tipm or m, e); return
    for k in range(2 if rnd.random() < .75 else 3):
        nd = (d + V((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-.1, .5))) * .75).normalized()
        branchy(e, m, end, nd, L * rnd.uniform(.62, .85), r * .68, depth - 1, rnd, f'{tag}{k}', tipm)

def m_coralcrown():
    e = root('coralcrown'); rnd = random.Random(21)
    mk('base', blob(.16, 2, (1.2, 1, .5), (0, 0, 0), .03, 5, 2, 2), CORAL(), e)
    for k in range(3):
        a = k * 2.1; branchy(e, CORAL(), V((math.cos(a) * .06, math.sin(a) * .05, .02)), V((math.cos(a) * .45, math.sin(a) * .4, 1)).normalized(), .26, .055, 2, rnd, f'c{k}', IVORY())

def m_lionspines():
    e = root('lionspines')
    for k in range(7):
        a = -1.15 + k * .38; L = .95 - abs(a) * .2; d = V((math.sin(a), 0, math.cos(a)))
        path = [d * L * t + V((-.12 * t * t, .03 * math.sin(t * 5 + k), 0)) for t in (i / 11 for i in range(12))]
        mk(f'sp{k}', taper(path, .03, .003, 1, 8), IVORY(), e)
        for j in range(3):
            p = path[2 + j * 3]; mk(f'bd{k}{j}', xform(torus(.026 - .005 * j, .012, 12, 6), p, rotm('Y', a)), BODY_DARK(), e)
        q = [p + V((-.05, 0, -.01)) for p in path[:10]]
        mk(f'web{k}', blade(q, .075, .008), PATTERN(), e)

def m_kelpfronds():
    e = root('kelpfronds'); rnd = random.Random(4)
    for k in range(6):
        a = k / 6 * math.tau; L = rnd.uniform(.6, 1.); d = V((math.cos(a) * .5 - .35, math.sin(a) * .5, .8)).normalized()
        path = [d * L * t + V((-.25 * t * t, .06 * math.sin(t * 8 + k), 0)) for t in (i / 15 for i in range(16))]
        mk(f'str{k}', taper(path, .016, .005, 1, 6), MOSS(), e)
        for j in range(4):
            p = path[3 + j * 3]; s = -1 if j % 2 else 1; q = V((-.1, s * .16, .08))
            mk(f'lf{k}{j}', blade([p, p + q * .35 + V((0, 0, .02)), p + q * .7, p + q], .05, .008, 8), MOSS(), e)
            mk(f'fl{k}{j}', sphere(.022, p, u=8, v=6), CAMO(), e)

def m_ribbontail():
    e = root('ribbontail')
    path = spline([(0, 0, -.05), (0, 0, .5), (.05, 0, 1.), (.02, 0, 1.6)], 22)
    mk('core', taper(path, .13, .012, .9, 12), BODY(), e)
    for sd in (-1, 1):
        def fn(u, v, sd=sd):
            i = min(20, int(u * 21)); p = path[i].lerp(path[i + 1], u * 21 - i)
            return (p.x + sd * v * (.06 + .24 * math.sin(math.pi * (u * .9 + .08)) ** .6), .025 * math.sin(u * 26 + v * 2) * v, p.z + .08 * v)
        mk(f'web{sd}', surface(fn, 40, 6), PATTERN(), e)
        finray(f'ray{sd}', fn, [i / 14 for i in range(1, 14)], e, .012, 6)

def m_anglerlure():
    e = root('anglerlure')
    path = spline([(0, 0, 0), (-.02, 0, .5), (.22, 0, .95), (.68, 0, .98), (.86, 0, .74)], 24)
    mk('rod', taper(path, .045, .016, 1, 10), BODY_DARK(), e)
    mk('bulb', blob(.14, 3, (1, 1, 1.15), (.87, 0, .6), .012, 6, 3, 2), LANTERN(), e)
    mk('cap', sphere(.085, (.87, 0, .71), (1, 1, .6)), BODY(), e)
    for k in range(6):
        a = k / 6 * math.tau; p = V((.87 + math.cos(a) * .08, math.sin(a) * .08, .5))
        mk(f'th{k}', taper(spline([p, p + V((math.cos(a) * .05, math.sin(a) * .05, -.15)), p + V((math.cos(a) * .02, math.sin(a) * .02, -.3))], 8), .011, .003, 1, 6), GLOW(), e)

def m_needlejaw():
    jaw_half('needlejaw_up', .55, .3, .15, -1, 6, .2, seed=9)
    jaw_half('needlejaw_lo', .62, .33, .15, 1, 7, .26, tongue=True, seed=10)

def m_narwhal():
    e = root('narwhal')
    N = 46; path = [V((.04 * (i / N) ** 2, 0, 1.75 * i / (N - 1) - .04)) for i in range(N)]
    mk('tusk', loft(path, [.085 * (1 - i / N) ** .75 + .004 for i in range(N)], 16, prof=lambda t, a: 1 + .13 * math.cos(2 * (a - t * 30))), IVORY(), e)
    mk('collar', torus(.1, .045, 20, 8, .8), BODY(), e)

def m_blubber():
    e = root('blubber')
    for k, (x, y, r) in enumerate([(0, 0, .36), (.3, .06, .27), (-.3, .04, .29), (.05, .27, .25), (-.06, -.26, .25)]):
        mk(f'r{k}', blob(r, 3, (1, 1, .42), (x, y, .02), .018, 4, k, 2), BODY(), e)
    for k in range(5):
        mk(f'sp{k}', sphere(.035, (math.cos(k * 2.3) * .2, math.sin(k * 2.3) * .17, .15), (1, 1, .35), 10, 6), PATTERN(), e)

def m_tubeworms():
    e = root('tubeworms'); rnd = random.Random(12)
    for k in range(9):
        a = k * 2.4; r = .035 * k; h = rnd.uniform(.28, .62) * (1 - r); b = V((math.cos(a) * r, math.sin(a) * r, -.02)); t = b + V((math.cos(a) * .12, math.sin(a) * .12, h))
        path = spline([b, b.lerp(t, .5) + V((rnd.uniform(-.04, .04), rnd.uniform(-.04, .04), 0)), t], 14)
        mk(f'tube{k}', loft(path, [.045 + .008 * math.sin(i * 1.7) for i in range(14)], 10), IVORY(), e)
        for j in range(5):
            q = j / 5 * math.tau; d = V((math.cos(q) * .07, math.sin(q) * .07, .13))
            mk(f'pl{k}{j}', blade([t, t + d * .5 + V((0, 0, .02)), t + d], .022, .006, 6), TONGUE(), e)

def m_siphon():
    e = root('siphon')
    bm = lathe([(.02, -.04), (.17, 0), (.2, .16), (.13, .34), (.12, .42), (.17, .5), (.13, .5), (.08, .4), (.01, .3)], 22, 30, prof=lambda t, a: 1 + .04 * math.cos(a * 6))
    mk('nozzle', bm, BODY(), e)
    for k, z in enumerate((.1, .2, .3)): mk(f'ring{k}', xform(torus(.185 - .05 * max(0, k - 1), .022, 24, 8), (0, 0, z)), PATTERN(), e)
    mk('throat', sphere(.11, (0, 0, .42), (1, 1, .3)), MOUTH(), e)

# ---- land
def m_hump():
    e = root('hump')
    mk('hump', blob(.46, 3, (1.15, .8, .95), (0, 0, .06), .03, 3, 4, 3), BODY(), e)
    rnd = random.Random(2)
    for k in range(16):
        a = rnd.uniform(0, math.tau); r = rnd.uniform(0, .16); p = V((math.cos(a) * r, math.sin(a) * r * .7, .44 - r * .4)); d = V((rnd.uniform(-.5, .2), rnd.uniform(-.4, .4), 1)).normalized() * rnd.uniform(.1, .2)
        mk(f't{k}', taper(spline([p, p + d * .6, p + d + V((-.04, 0, 0))], 6), .025, .003, 1, 6), FUR(), e)

def m_cactusback():
    e = root('cactusback'); rnd = random.Random(7)
    for k, (x, y, h, r) in enumerate([(0, 0, .52, .13), (.22, .05, .34, .1), (-.22, -.04, .38, .1)]):
        bm = lathe([(.01, -.05), (r * .85, 0), (r, h * .45), (r * .9, h * .8), (.01, h)], 24, 18, prof=lambda t, a: 1 + .13 * math.cos(a * 8)); mk(f'c{k}', xform(bm, (x, y, 0)), CACTUS(), e)
        for j in range(26):
            a = (j % 8) / 8 * math.tau; z = h * (.12 + .8 * ((j * .618) % 1)); rr = r * (1.1 if z < h * .75 else .8); p = V((x + math.cos(a) * rr, y + math.sin(a) * rr, z))
            mk(f's{k}{j}', taper([p, p + V((math.cos(a), math.sin(a), .35)) * .1], .008, .001, 1, 5), IVORY(), e)
    mk('flower', blob(.06, 2, (1, 1, .7), (0, 0, .54), .02, 14, 1, 2), TONGUE(), e)

def m_orchid():
    e = root('orchid')
    mk('stem', taper(spline([(0, 0, -.02), (.03, 0, .2), (.12, 0, .38)], 10), .035, .022, 1, 8), MOSS(), e)
    c = V((.14, 0, .42)); n = V((.75, 0, .65)).normalized(); y = V((0, 1, 0)); x = y.cross(n)
    for k in range(5):
        a = k / 5 * math.tau + .3; d = x * math.cos(a) + y * math.sin(a); L = .36 if k % 2 else .3
        path = [c + d * L * t + n * (.1 * math.sin(t * 2.6)) for t in (i / 10 for i in range(11))]
        mk(f'p{k}', blade(path, .12, .01, 10, .55), PATTERN(), e)
    mk('lip', blob(.09, 2, (1.1, 1, .8), tuple(c + n * .08 - x * .07), .02, 9, 3, 2), SAC(), e)
    for sd in (-1, 1): mk(f'st{sd}', taper(spline([c, c + n * .16 + y * sd * .05, c + n * .24 + y * sd * .09], 6), .012, .008, 1, 6), LANTERN(), e)

def m_hornbill():
    e = root('hornbill')
    up = spline([(0, 0, 0), (-.02, 0, .35), (.05, 0, .72), (.24, 0, .98)], 22); n = len(up)
    mk('upper', loft(up, [(.2 * (1 - i / n) ** .6 + .004, .15 * (1 - i / n) ** .7 + .003) for i in range(n)], 18), BEAK(), e)
    lo = spline([(.14, 0, 0), (.16, 0, .32), (.22, 0, .62), (.3, 0, .8)], 16); n = len(lo)
    mk('lower', loft(lo, [(.16 * (1 - i / n) ** .7 + .004, .08 * (1 - i / n) ** .8 + .003) for i in range(n)], 16), BEAK(), e)
    cas = spline([(-.14, 0, .02), (-.24, 0, .22), (-.2, 0, .46), (-.04, 0, .62)], 16)
    mk('casque', loft(cas, [(.09 * math.sin(math.pi * (i + 1.5) / 18) ** .5, .09 * math.sin(math.pi * (i + 1.5) / 18) ** .5) for i in range(16)], 14), PATTERN(), e)
    mk('cere', torus(.21, .05, 24, 8, .8), BODY(), e)

def m_icespikes():
    e = root('icespikes'); rnd = random.Random(6)
    mk('base', blob(.2, 2, (1.3, 1, .4), (0, 0, 0), .04, 5, 3, 2), SNOW(), e)
    for k in range(7):
        h = .62 if k == 0 else rnd.uniform(.28, .48); r = .075 if k == 0 else .05
        bm = lathe([(.002, -.03), (r, .02), (r * .8, h * .55), (.002, h)], 6, 4); a = k * 1.05; t = 0 if k == 0 else rnd.uniform(.3, .7)
        mk(f'i{k}', xform(bm, (math.cos(a) * .1 * (k > 0), math.sin(a) * .08 * (k > 0), 0), rotm(V((-math.sin(a), math.cos(a), 0)), t)), ICE(), e, smooth=False)

def m_woolcoat():
    e = root('woolcoat'); rnd = random.Random(9)
    for k in range(26):
        a = k * 2.4; r = .075 * math.sqrt(k); s = rnd.uniform(.1, .15)
        mk(f'w{k}', blob(s, 2, (1, 1, .75), (math.cos(a) * r, math.sin(a) * r, .05 * (1 - r)), .035, 9, k, 2), WOOL(), e)

def m_mossback():
    e = root('mossback'); rnd = random.Random(3)
    mk('mat', blob(.42, 3, (1.2, .9, .28), (0, 0, 0), .06, 5, 5, 3), MOSS(), e)
    for k in range(12):
        a = rnd.uniform(0, math.tau); r = rnd.uniform(0, .34); p = V((math.cos(a) * r * 1.1, math.sin(a) * r * .8, .08)); h = rnd.uniform(.12, .26); d = V((rnd.uniform(-.08, .08), rnd.uniform(-.08, .08), h))
        mk(f's{k}', taper([p, p + d * .6, p + d], .01, .006, 1, 6), MOSS(), e); mk(f'b{k}', sphere(.022, p + d, (1, 1, 1.5), 8, 6), CAMO(), e)
    for k, (x, y, r) in enumerate([(.2, .1, .08), (-.16, -.1, .06)]):
        mk(f'st{k}', taper([V((x, y, .06)), V((x, y, .06 + r * 2))], .022, .018, 1, 8), IVORY(), e)
        mk(f'cp{k}', xform(lathe([(r * 1.1, 0), (r, r * .4), (r * .4, r * .8), (.003, r * .85)], 16, 10), (x, y, .05 + r * 2)), FUNGUS(), e)

def m_croaker():
    e = root('croaker')
    for sd in (-1, 1): mk(f'sac{sd}', blob(.25, 3, (1, 1, .95), (0, sd * .2, .13), .014, 5, 3 + sd, 2), SAC(), e)
    mk('mid', blob(.17, 2, (1.1, 1.3, .7), (.02, 0, .04), .02, 5, 8, 2), BODY(), e)
    for k in range(3): mk(f'fold{k}', xform(torus(.2 - .03 * k, .014, 22, 6, .8), (0, 0, .02 + .05 * k)), BODY_DARK(), e)

def m_magmaplates():
    e = root('magmaplates'); rnd = random.Random(15)
    mk('glow', blob(.36, 3, (1.15, .85, .26), (0, 0, 0), .02, 5, 2, 2), LAVA(), e)
    for k in range(11):
        a = k * 2.4; r = .1 * math.sqrt(k); p = (math.cos(a) * r * 1.1, math.sin(a) * r * .85, .085 * (1 - r * .9))
        bm = blob(.115, 2, (1.1, 1, .5), (0, 0, 0), .05, 7, k, 2); xform(bm, p, rotm('Y', math.cos(a) * r) @ rotm('X', -math.sin(a) * r)); mk(f'pl{k}', bm, BASALT(), e, smooth=False)
    for k in range(3):
        p = V((-.25 + .25 * k, 0, .08)); mk(f'sp{k}', taper([p, p + V((-.03, 0, .16)), p + V((-.08, 0, .3))], .06, .004, 1, 6), BASALT(), e, smooth=False)

def m_firegland():
    e = root('firegland')
    mk('sac', blob(.24, 3, (1, 1, .9), (0, 0, .1), .02, 5, 6, 2), LAVA(), e)
    for k in range(6):
        a = k / 6 * math.tau; path = [V((math.cos(a) * .27 * math.cos(t * 1.4), math.sin(a) * .27 * math.cos(t * 1.4), .05 + .31 * math.sin(t * 1.4))) for t in (i / 8 for i in range(9))]
        mk(f'v{k}', taper(path, .05, .025, 1, 8), BODY(), e)
    mk('vent', xform(lathe([(.1, 0), (.07, .12), (.09, .2), (.05, .18), (.01, .1)], 16, 14), (0, 0, .28)), KERATIN(), e)

# ---- scenery
def m_cactus():
    e = root('cactus')
    rib = lambda t, a: 1 + .11 * math.cos(a * 10)
    mk('trunk', lathe([(.32, -.4), (.42, .5), (.45, 2), (.4, 3.4), (.22, 4), (.01, 4.15)], 40, 26, prof=rib), CACTUS(), e)
    for k, (sd, z, h) in enumerate([(1, 1.5, 1.5), (-1, 2.1, 1.2)]):
        path = spline([(sd * .3, 0, z), (sd * .95, 0, z + .05), (sd * 1.2, 0, z + .5), (sd * 1.2, 0, z + h)], 22); N = len(path)
        mk(f'arm{k}', loft(path, [.27 * min(1, math.sqrt(max(.01, (N - 1 - i) / 3))) for i in range(N)], 30, prof=lambda t, a: 1 + .1 * math.cos(a * 8)), CACTUS(), e)
        mk(f'fl{k}', blob(.14, 2, (1, 1, .7), (sd * 1.2, 0, z + h + .05), .05, 7, k, 2), TONGUE(), e)

def m_pine():
    e = root('pine')
    mk('trunk', taper([V((0, 0, -.3)), V((0, 0, 3)), V((0, 0, 6.6))], .34, .06, 1, 10), BARK(), e)
    for k, (z0, R) in enumerate([(1.1, 2.0), (2.1, 1.7), (3.1, 1.35), (4.1, 1.0), (5.1, .65)]):
        pr = lambda t, a, k=k: 1 + .16 * math.cos(a * 8 + k) * (1 - t)
        bm = lathe([(.1, z0 + .1), (R, z0 - .35), (R * .6, z0 + .3), (R * .25, z0 + .95), (.02, z0 + 1.4)], 24, 14, prof=pr); sculpt(bm, .05, 2, k, 2); mk(f'tier{k}', bm, LEAF(), e)
        bm = lathe([(R * .9, z0 - .2), (R * .6, z0 + .38), (R * .25, z0 + 1.02), (.02, z0 + 1.5)], 24, 10, prof=pr); sculpt(bm, .05, 2, k, 2); mk(f'snow{k}', bm, SNOW(), e)

def m_deadtree():
    e = root('deadtree'); rnd = random.Random(33)
    trunk = spline([(0, 0, -.4), (.15, .1, 1.2), (-.1, .2, 2.5), (.2, 0, 3.6)], 18)
    bm = loft(trunk, [.5 - .3 * i / 17 for i in range(18)], 14, prof=lambda t, a: 1 + .7 * max(0, 1 - t * 4) * abs(math.cos(a * 2.5))); sculpt(bm, .05, 3, 4, 3); mk('trunk', bm, BARK(), e)
    for k in range(5):
        a = k * 1.35; b = trunk[8 + k * 2]; branchy(e, BARK(), b, V((math.cos(a), math.sin(a), .75)).normalized(), 1.1, .13, 2, rnd, f'br{k}')
    for k in range(6):
        a = k * 1.1; p = V((math.cos(a) * 1.1, math.sin(a) * 1.1, 3.6 + .2 * (k % 2))); L = 1.2 + .4 * (k % 3)
        mk(f'ms{k}', blade([p + V((0, 0, -L * t)) + V((.05 * math.sin(t * 6 + k), 0, 0)) for t in (i / 8 for i in range(9))], .12, .03), MOSS(), e)

def m_reeds():
    e = root('reeds'); rnd = random.Random(14)
    for k in range(14):
        a = k * 2.4; r = .13 * math.sqrt(k); b = V((math.cos(a) * r, math.sin(a) * r, -.2)); h = rnd.uniform(1.1, 2.2); t = b + V((math.cos(a) * .35, math.sin(a) * .35, h))
        path = spline([b, b.lerp(t, .5) + V((0, 0, .15)), t], 9); mk(f'r{k}', blade(path, .07, .015, 6, .4), LEAF(), e)
        if k % 4 == 0:
            p = b + V((.05, 0, h * .95)); mk(f'st{k}', taper([b, p], .025, .02, 1, 6), LEAF(), e); mk(f'ct{k}', taper([p, p + V((0, 0, .4))], .07, .06, 1, 8), BARK(), e)

def m_lavarock():
    e = root('lavarock')
    bm = blob(1, 3, (1.2, 1, 1), (0, 0, 0), .4, 1.1, 13, 3); mk('rock', bm, BASALT(), e, smooth=False)
    bm = blob(.93, 3, (1.2, 1, 1), (0, 0, 0), .16, 1.1, 3, 3); mk('glow', bm, LAVA(), e)

def m_fumarole():
    e = root('fumarole')
    bm = lathe([(3.2, -.6), (2.2, .6), (1.2, 2.1), (.85, 2.9), (.6, 2.75), (.02, 2.3)], 30, 24, prof=lambda t, a: 1 + .07 * math.cos(a * 5 + t * 4)); sculpt(bm, .2, 1.1, 5, 3); mk('cone', bm, BASALT(), e)
    mk('lava', xform(sphere(.66, (0, 0, 0), (1, 1, .25)), (0, 0, 2.68)), LAVA(), e)
    for k in range(4):
        a = k * 1.7 + .4; path = spline([(math.cos(a) * .8, math.sin(a) * .8, 2.9), (math.cos(a + .15) * 1.35, math.sin(a + .15) * 1.35, 2.0), (math.cos(a - .05) * 2.25, math.sin(a - .05) * 2.25, .72), (math.cos(a) * 3., math.sin(a) * 3., -.3)], 16)
        mk(f'fl{k}', loft(path, [(.17 + .02 * math.sin(i), .13) for i in range(16)], 8), LAVA(), e)

def m_iceshard():
    e = root('iceshard'); rnd = random.Random(19)
    for k in range(6):
        h = 2.6 if k == 0 else rnd.uniform(1., 1.9); r = h * .2; a = k * 1.25; t = .08 if k == 0 else rnd.uniform(.25, .6)
        bm = lathe([(.01, -.4), (r, -.1), (r * .95, h * .6), (.01, h)], 6, 4)
        mk(f'i{k}', xform(bm, (math.cos(a) * .4 * (k > 0), math.sin(a) * .4 * (k > 0), 0), rotm(V((-math.sin(a), math.cos(a), 0)), t)), ICE(), e, smooth=False)
    bm = blob(.95, 2, (1.2, 1.1, .3), (0, 0, 0), .15, 1.5, 4, 2); mk('snow', bm, SNOW(), e)

def m_flowers():
    e = root('flowers'); rnd = random.Random(23)
    for k in range(9):
        a = k * 2.4; r = .22 * math.sqrt(k); b = V((math.cos(a) * r, math.sin(a) * r, -.05)); h = rnd.uniform(.35, .75); t = b + V((math.cos(a) * .1, math.sin(a) * .1, h))
        mk(f's{k}', taper([b, t], .022, .015, 1, 6), LEAF(), e); mk(f'c{k}', sphere(.06, t, (1, 1, .6), 8, 6), LANTERN(), e)
        for j in range(5):
            q = j / 5 * math.tau; d = V((math.cos(q), math.sin(q), .25)) * .17; mk(f'p{k}{j}', blade([t, t + d * .5, t + d], .06, .008, 6), CORAL(), e)

def m_coral_a():
    e = root('coral_a'); rnd = random.Random(31)
    for k in range(5):
        a = k * 1.3; branchy(e, CORAL(), V((math.cos(a) * .25, math.sin(a) * .25, -.2)), V((math.cos(a) * .5, math.sin(a) * .5, 1)).normalized(), .85, .2, 2, rnd, f'c{k}')

def m_coral_b():
    e = root('coral_b')
    for k, (x, y, r) in enumerate([(0, 0, .95), (1.05, .35, .6), (-.6, .85, .55)]):
        bm = blob(r, 4, (1, 1, .75), (0, 0, 0)); bm.normal_update()
        for v in bm.verts: v.co += v.normal * .07 * math.sin(14 * noise.fractal(v.co * 1.1 + V((k, 2, 5)), 1., 2., 2))
        mk(f'b{k}', xform(bm, (x, y, r * .25)), CORAL(), e)

def m_coral_fan():
    e = root('coral_fan')
    def fn(u, v):
        a = -1.2 + 2.4 * u; r = v * (1.9 + .25 * math.sin(u * 19)); return (math.sin(a) * r, .12 * math.sin(a * 3 + v * 4) * v, math.cos(a) * r - .1)
    bm = surface(fn, 56, 30); rnd = random.Random(5)
    kill = [f for f in bm.faces if noise.noise(f.calc_center_median() * 5.5) > .16 and f.calc_center_median().length > .35]
    bmesh.ops.delete(bm, geom=kill, context='FACES'); mk('web', bm, CORAL(), e)
    finray('ray', fn, [i / 10 for i in range(11)], e, .06, 10, CORAL())

def m_anemone():
    e = root('anemone'); rnd = random.Random(8)
    mk('foot', lathe([(.5, -.2), (.42, .15), (.5, .5), (.4, .55), (.02, .5)], 22, 16), BEAK(), e)
    for k in range(30):
        a = k * 2.4; r = .08 * math.sqrt(k); p = V((math.cos(a) * r, math.sin(a) * r, .5)); d = V((math.cos(a) * r * 2.2, math.sin(a) * r * 2.2, 1.)).normalized() * rnd.uniform(.6, .95)
        mk(f't{k}', loft(spline([p, p + d * .5 + V((0, 0, .06)), p + d + V((math.cos(a) * .1, math.sin(a) * .1, -.05))], 8), [.055, .05, .045, .042, .04, .04, .05, .03], 8), CORAL(), e)

def m_kelp():
    e = root('kelp'); rnd = random.Random(27)
    for s in range(3):
        a = s * 2.1; H = [13, 10.5, 8.5][s]; b = V((math.cos(a) * .5, math.sin(a) * .5, -.3))
        path = [b + V((.5 * math.sin(t * 5 + s), .4 * math.sin(t * 4 + s * 2), H * t)) for t in (i / 35 for i in range(36))]
        mk(f'st{s}', taper(path, .08, .03, 1, 7), MOSS(), e)
        for j in range(int(H * 1.9)):
            p = path[min(35, int((j + 1.5) / (H * 1.9 + 1) * 35))]; q = j * 2.2 + s; L = rnd.uniform(1., 1.7); d = V((math.cos(q), math.sin(q), 0))
            mk(f'l{s}_{j}', blade([p + d * L * t + V((0, 0, .5 * math.sin(t * 2.2) - .35 * t * t)) for t in (i / 5 for i in range(6))], .19, .012, 4, .6), LEAF(), e)
            mk(f'f{s}_{j}', sphere(.08, p + d * .08, (1, 1, 1.3), 6, 4), MOSS(), e)

def m_seagrass():
    e = root('seagrass'); rnd = random.Random(44)
    for k in range(22):
        a = k * 2.4; r = .17 * math.sqrt(k); b = V((math.cos(a) * r, math.sin(a) * r, -.15)); h = rnd.uniform(.8, 1.9)
        mk(f'g{k}', blade([b + V((.22 * math.sin(t * 3 + k), .1 * math.sin(t * 2 + k), h * t)) for t in (i / 7 for i in range(8))], .07, .01, 6, .35), LEAF(), e)

def m_smoker():
    e = root('smoker')
    for k, (x, y, h, r) in enumerate([(0, 0, 5.2, .75), (1.3, .5, 3.1, .5), (-1., .9, 3.8, .55), (-.2, -1.1, 2.4, .45)]):
        bm = lathe([(r * 1.7, -.5), (r * 1.1, h * .3), (r * .85, h * .7), (r * .75, h), (r * .45, h - .05), (.02, h - .5)], 18, 24, prof=lambda t, a: 1 + .1 * math.sin(a * 4 + t * 20)); sculpt(bm, .17, 1.6, k, 3)
        mk(f'ch{k}', xform(bm, (x, y, 0)), BASALT(), e); mk(f'gl{k}', sphere(r * .42, (x, y, h - .2), (1, 1, .4), 12, 8), LAVA(), e)
    for k in range(12):
        a = k * .9; p = V((math.cos(a) * (1.9 + .3 * (k % 3)), math.sin(a) * (1.9 + .3 * (k % 3)), -.1)); t = p + V((.1 * math.cos(k), .1 * math.sin(k), .9 + .3 * (k % 4)))
        mk(f'tw{k}', taper([p, t], .08, .07, 1, 8), IVORY(), e); mk(f'tp{k}', blob(.14, 2, (1, 1, 1.4), tuple(t), .03, 8, k, 2), TONGUE(), e)

BIOME_PARTS = [m_tailfin, m_dorsal, m_pecfin, m_coralcrown, m_lionspines, m_kelpfronds, m_ribbontail, m_anglerlure, m_needlejaw, m_narwhal, m_blubber,
               m_tubeworms, m_siphon, m_hump, m_cactusback, m_orchid, m_hornbill, m_icespikes, m_woolcoat, m_mossback, m_croaker, m_magmaplates, m_firegland]
SCENERY = [m_cactus, m_pine, m_deadtree, m_reeds, m_lavarock, m_fumarole, m_iceshard, m_flowers, m_coral_a, m_coral_b, m_coral_fan, m_anemone, m_kelp, m_seagrass, m_smoker]

# ---------------------------------------------------------------- build
for f in NEW_PARTS + NEW2_PARTS + BONE_PARTS + [m_eye, m_stalkeye, m_beak, m_jaw, m_maw, m_horn, m_spike, m_frill, m_sac, m_antenna, m_fin, m_wing,
          m_limb, m_foot, m_clawfoot, m_mandible, m_frond, m_nucleus, m_organelle,
          m_tree_a, m_tree_b, m_tree_c, lambda: rock('rock_a', 1, (1.3, 1, .8)), lambda: rock('rock_b', 5, (1, 1.2, 1.1)),
          m_bush, m_nest, m_egg, m_fruit, m_meat, m_plant, m_meatbit, m_relic_sea, m_relic_land] + BIOME_PARTS + SCENERY:
    f()

# ---------------------------------------------------------------- ambient occlusion
# Baked per vertex into the custom attribute _OCC (0 = open, 1 = fully hidden); the
# game darkens creases, sockets and contact areas with it.
from mathutils.bvhtree import BVHTree
_rr = random.Random(3); DIRS = []
while len(DIRS) < 22:
    d = Vector((_rr.uniform(-1, 1), _rr.uniform(-1, 1), _rr.uniform(-1, 1)))
    if .05 < d.length < 1: DIRS.append(d.normalized())
for rt in [o for o in bpy.data.objects if o.name.startswith('P_')]:
    kids = [o for o in rt.children if o.type == 'MESH']; unit = rt.name in ('P_limb', 'P_bonelimb', 'P_tentseg'); vs = []; fs = []
    for o in kids:
        b = len(vs); vs += [v.co.copy() for v in o.data.vertices]; fs += [tuple(b + i for i in q.vertices) for q in o.data.polygons]
    tree = BVHTree.FromPolygons(vs, fs); mx = .22
    for o in kids:
        at = o.data.attributes.new('_OCC', 'FLOAT', 'POINT')
        if unit: continue
        for v in o.data.vertices:
            occ = tot = 0.
            for d in DIRS:
                c = d.dot(v.normal)
                if c < 0: d = -d; c = -c
                h = tree.ray_cast(v.co + v.normal * .006 + d * .003, d, mx); tot += c
                if h[0] is not None: occ += c * (1 - h[3] / mx)
            at.data[v.index].value = round(occ / (tot or 1) * 15) / 15

blend = os.path.join(HERE, 'primordia_models.blend')
glb = os.path.join(HERE, 'primordia_parts.glb')
bpy.ops.wm.save_as_mainfile(filepath=blend)
bpy.ops.export_scene.gltf(filepath=glb, export_format='GLB', export_texcoords=True, export_normals=True, export_attributes=True,
                          export_yup=True, export_apply=True, export_cameras=False, export_lights=False)
tris = sum(len(o.data.polygons) for o in bpy.data.objects if o.type == 'MESH')
print('PRIMORDIA_OK objects=%d faces=%d glb=%d bytes' % (len(bpy.data.objects), tris, os.path.getsize(glb)))

# ---------------------------------------------------------------- preview render
cam = bpy.data.objects.new('Cam', bpy.data.cameras.new('Cam')); COL.objects.link(cam)
cam.location = (15.75, -40, 30); cam.rotation_euler = (math.radians(52), 0, 0); cam.data.lens = 30
SC.camera = cam
sun = bpy.data.objects.new('Sun', bpy.data.lights.new('Sun', 'SUN')); COL.objects.link(sun); sun.rotation_euler = (.6, .2, .4)
SC.render.engine = 'BLENDER_WORKBENCH'
SC.display.shading.color_type = 'MATERIAL'
SC.display.shading.light = 'STUDIO'
SC.render.resolution_x, SC.render.resolution_y = 1600, 1200
SC.render.filepath = os.path.join(HERE, 'preview.png')
bpy.ops.render.render(write_still=True)
# close-up of the creature parts (first two rows of the layout)
SHEETS = {
    'preview_cell_mouths_eyes': ['c_proboscis', 'c_jet', 'c_electric', 'c_toxin', 'c_shell', 'c_tendril', 'mandible', 'frond',
                                 'beak', 'jaw', 'maw', 'snout', 'mandibles', 'spitter', 'sucker', 'tusks',
                                 'baleen', 'eye', 'stalkeye', 'compound', 'beady', 'slit', 'goggle', 'triple', 'crystaleye'],
    'preview_limbs_weapons': ['limb', 'foot', 'clawfoot', 'hoof', 'stompfoot', 'padfoot', 'talonfoot', 'springfoot',
                              'wing', 'flipper', 'horn', 'spike', 'tailclub', 'stinger', 'antlers', 'armor', 'quills', 'shockorgan'],
    'preview_bones': ['vertspines', 'ribcage', 'skullmask', 'ramhorn', 'bonecrown', 'stegoplates', 'thagomizer', 'bonespur',
                      'bonejaw_up', 'bonejaw_lo', 'hand_bone', 'bonefoot', 'bonewing', 'vertebra', 'eye', 'foot'],
    'preview_jaws_arms': ['crocjaw_up', 'crocjaw_lo', 'sawjaw_up', 'sawjaw_lo', 'crusher_up', 'crusher_lo', 'grinder_up', 'grinder_lo',
                          'hand_grasp', 'hand_claw', 'hand_scythe', 'hand_pincer', 'hand_shovel', 'tentseg',
                          'gills', 'barnacles', 'scales', 'warts', 'eyespots', 'fungus', 'crystals', 'ears'],
    'preview_biome_parts': ['tailfin', 'dorsal', 'pecfin', 'coralcrown', 'lionspines', 'kelpfronds', 'ribbontail', 'anglerlure',
                            'needlejaw_up', 'needlejaw_lo', 'narwhal', 'blubber', 'tubeworms', 'siphon', 'hump', 'cactusback',
                            'orchid', 'hornbill', 'icespikes', 'woolcoat', 'mossback', 'croaker', 'magmaplates', 'firegland'],
    'preview_scenery': ['cactus', 'pine', 'deadtree', 'reeds', 'lavarock', 'fumarole', 'iceshard', 'flowers',
                        'coral_a', 'coral_b', 'coral_fan', 'anemone', 'kelp', 'seagrass', 'smoker'],
    'preview_social_details': ['frill', 'sac', 'crest', 'plume', 'lantern', 'dewlap', 'sail', 'petals',
                               'antenna', 'fin', 'camo', 'regen', 'glowspots', 'whiskers', 'carapace', 'mane'],
}
home = {o.name: o.location.copy() for o in bpy.data.objects if o.name.startswith('P_') and o.parent is None}
for sheet, names in SHEETS.items():
    for n, loc in home.items():
        bpy.data.objects[n].location = loc + V((0, 0, -500))
    for i, n in enumerate(names):
        bpy.data.objects['P_' + n].location = ((i % 8) * 1.7, -(i // 8) * 2.2, 0)
        bpy.data.objects['P_' + n].scale = (.22,) * 3 if sheet == 'preview_scenery' else (1,) * 3
    rows = (len(names) + 7) // 8
    cam.location = (5.95, -2.2 * (rows - 1) / 2 - 9.5, 7.0); cam.rotation_euler = (math.radians(58), 0, 0); cam.data.lens = 30
    SC.render.resolution_x, SC.render.resolution_y = 1600, 1000
    SC.render.filepath = os.path.join(HERE, sheet + '.png')
    bpy.ops.render.render(write_still=True)
print('PRIMORDIA_RENDER_OK')
