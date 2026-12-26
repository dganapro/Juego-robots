"""Enemigos biomecánicos en Blender (diseños originales): carne mutada fusionada con restos de mechas.

Uso:  pip install bpy==5.1.2 scikit-image && python3 tools/blender/enemies_build.py art/models/enemies [id ...] [--blend carpeta]
Un .glb por enemigo. Cada nodo es un pivote de Zombie.gd (Hip_L, Knee_L, Ankle_L, Torso, Head, Jaw, Shoulder_L,
Elbow_L...) con su malla en coordenadas locales; Plate_* son las placas que se rompen (hijas de su pivote).
Unidades de diseño: altura 3,6 (Zombie.gd escala por altura / 3,6). +Y arriba, -Z al frente, +X derecha.

Carne: volúmenes con unión suave (músculos por fibras), malla por cubos, reducida en Blender; las normales salen del
volumen original, así pocas caras se ven como muchas. Metal y hueso: primitivas de gv3_build.
Datos por vértice: UV.x = material (ROLES), UV.y = herida 0..1 · color R = arista, B = oclusión.
"""
import sys, os, math
import numpy as np
import bpy, bmesh
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree
from skimage.measure import marching_cubes
import gv3_build as G
from gv3_build import Piece, rotz, rotx, g2b

ROLES = ["skin", "bone", "metal", "dark", "paint", "glow"]
G.ROLES[:] = ROLES
A = lambda *p: np.array(p, float)

class Hard(Piece):
    def rod(s, role, a, c, r, r2=None, seg=12, cap=True, mirror=False):
        super().rod(role, a, c, r, r2, seg if r > .09 else min(seg, 6 if r > .04 else 5 if r > .024 else 4), cap, mirror)
    def hull(s, role, pts, bevel=.02, **k):
        d = [max(p[i] for p in pts) - min(p[i] for p in pts) for i in range(3)]
        super().hull(role, pts, bevel=bevel if sorted(d)[1] > .17 else 0.0, **k)
    """Piezas duras: mismas primitivas que los mechas, con los materiales de los enemigos."""
    def piston(s, a, c, r, mirror=False):
        a, c = Vector(a), Vector(c); m = a.lerp(c, .55)
        s.rod("dark", tuple(a), tuple(m), r, r, 8, True, mirror); s.rod("metal", tuple(m), tuple(c), r * .55, r * .55, 6, True, mirror)

    def lathe_ball(s, role, c, r, k=(1, 1, 1)):
        """Ampolla lisa (saco de ácido, ojo de insecto)."""
        b = bmesh.new(); bmesh.ops.create_uvsphere(b, u_segments=12, v_segments=8, radius=r)
        for v in b.verts: v.co = Vector(g2b((c[0] + v.co.x * k[0], c[1] + v.co.y * k[1], c[2] + v.co.z * k[2])))
        bmesh.ops.recalc_face_normals(b, faces=b.faces[:]); s._add(b, role, True)

# ---------------------------------------------------------------- carne
class Flesh:
    """Volumen orgánico: lista de (campo, mezcla). Restas y heridas aparte."""
    def __init__(s, tris, voxel=0.018):
        s.add = []; s.sub = []; s.w = []; s.lo = A(9, 9, 9); s.hi = -s.lo; s.tris = tris; s.voxel = voxel
    def _grow(s, c, r):
        s.lo = np.minimum(s.lo, c - r); s.hi = np.maximum(s.hi, c + r)
    def m(s, a, b, radii, k=.05, flat=None, mirror=False):
        """Músculo o hueso largo de a hasta b; radii = grosor a lo largo. flat = (eje, factor) lo aplasta."""
        for sg in ((1, -1) if mirror else (1,)):
            a_, b_ = A(*a) * (sg, 1, 1), A(*b) * (sg, 1, 1); rr = np.array(radii, float); d = b_ - a_; L2 = d @ d
            ax = None
            if flat: ax = A(*flat[0]) * (sg, 1, 1); ax /= np.linalg.norm(ax)
            def f(P, a_=a_, d=d, L2=L2, rr=rr, ax=ax):
                q = P - a_; t = np.clip(q @ d / L2, 0, 1); v = q - t[:, None] * d
                if ax is not None: v = v + np.outer(v @ ax, ax) * (1 / flat[1] - 1)
                x = t * (len(rr) - 1); i = np.minimum(x.astype(int), len(rr) - 2) if len(rr) > 1 else np.zeros(len(t), int); u = x - i; u = u * u * (3 - 2 * u)
                r = rr[i] * (1 - u) + rr[np.minimum(i + 1, len(rr) - 1)] * u
                return np.linalg.norm(v, axis=1) - r
            s.add.append((f, k)); s._grow(a_, rr.max()); s._grow(b_, rr.max())
    def e(s, c, r, k=.05, rot=None, mirror=False, cut=False):
        for sg in ((1, -1) if mirror else (1,)):
            c_ = A(*c) * (sg, 1, 1); r_ = A(*r); R = np.array(rot) if rot is not None else np.eye(3)
            if sg < 0: R = np.diag((-1, 1, 1)) @ R @ np.diag((-1, 1, 1))
            def f(P, c_=c_, r_=r_, R=R):
                q = (P - c_) @ R; k0 = np.linalg.norm(q / r_, axis=1); k1 = np.linalg.norm(q / (r_ * r_), axis=1)
                return k0 * (k0 - 1) / np.maximum(k1, 1e-6)
            (s.sub if cut else s.add).append((f, k))
            if not cut: s._grow(c_, r_.max())
    def gouge(s, c, r, k=.03, wound=1.25, **o):
        """Desgarro: quita volumen y deja la carne viva alrededor."""
        s.e(c, r, k, cut=True, **o); s.w.append((A(*c), A(*r) * wound))
    def wound(s, c, r): s.w.append((A(*c), A(*r) if hasattr(r, "__len__") else A(r, r, r)))
    def field(s, P):
        d = np.full(len(P), 9.0)
        for f, k in s.add:
            e = f(P); h = np.maximum(k - np.abs(d - e), 0) / k; d = np.minimum(d, e) - h * h * k * .25
        for f, k in s.sub:
            e = -f(P); h = np.maximum(k - np.abs(d - e), 0) / k; d = np.maximum(d, e) + h * h * k * .25
        # Bultos y tensión de la piel
        d += .010 * np.sin(P[:, 0] * 17 + 1.3 * np.sin(P[:, 1] * 11)) * np.sin(P[:, 1] * 15 + P[:, 2] * 9) * np.sin(P[:, 2] * 16 + 2)
        return d
    def mesh(s):
        lo, hi = s.lo - .06, s.hi + .06; n = np.ceil((hi - lo) / s.voxel).astype(int) + 1
        ax = [lo[i] + np.arange(n[i]) * s.voxel for i in range(3)]
        P = np.stack(np.meshgrid(*ax, indexing="ij"), -1).reshape(-1, 3)
        V = np.concatenate([s.field(p) for p in np.array_split(P, max(1, len(P) // 300000))]).reshape(n)
        v, f, _, _ = marching_cubes(V, 0.0, spacing=(s.voxel,) * 3); v = v + lo
        me = bpy.data.meshes.new("t"); me.from_pydata([g2b(p) for p in v], [], f.tolist()); me.update()
        ob = bpy.data.objects.new("t", me); bpy.context.scene.collection.objects.link(ob)
        md = ob.modifiers.new("d", "DECIMATE"); md.ratio = min(1.0, s.tris / len(f))
        ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()); m2 = ev.to_mesh()
        vv = np.array([(q.co.x, q.co.z, -q.co.y) for q in m2.vertices]); ff = [tuple(p.vertices) for p in m2.polygons]
        ev.to_mesh_clear(); bpy.data.objects.remove(ob)
        h = .012; gr = np.stack([s.field(vv + A(*(h * (i == j) for j in range(3)))) - s.field(vv - A(*(h * (i == j) for j in range(3)))) for i in range(3)], -1)
        nn = gr / np.maximum(np.linalg.norm(gr, axis=1, keepdims=True), 1e-6)
        w = np.zeros(len(vv))
        for c, r in s.w: w = np.maximum(w, np.clip((1.12 - np.linalg.norm((vv - c) / r, axis=1)) / .30, 0, 1))
        # El sentido de las caras se corrige con la normal del volumen
        t = vv[np.array(ff)]; fn = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]); flip = np.einsum("ij,ij->i", fn, nn[np.array(ff)].mean(1)) < 0
        ff = [f[::-1] if fl else f for f, fl in zip(ff, flip)]
        return vv, ff, nn, w

class Part:
    """Una malla del enemigo: carne + piezas duras, con su pivote y su padre."""
    def __init__(s, name, pos, parent=None, tris=0, voxel=.018):
        s.name = name; s.pos = pos; s.parent = parent; s.f = Flesh(tris, voxel); s.h = Hard(name)

def bake(E):
    """Oclusión con el cuerpo entero en reposo, datos por vértice y mallas de Blender."""
    out = []; world = {}
    for p in E:
        base = world[p.parent] if p.parent else A(0, 0, 0); world[p.name] = base + A(*p.pos)
        V, F, N, U, C = [], [], [], [], []
        if p.f.add:
            v, f, n, w = p.f.mesh()
            for q in f:
                i0 = len(V)
                for i in q: V.append(v[i]); N.append(n[i]); U.append((0, w[i])); C.append(0.0)
                F.append((i0, i0 + 1, i0 + 2, 0))
        for b in p.h.groups.values():
            b.normal_update(); lay = b.loops.layers.float_color["Col"]
            bmesh.ops.triangulate(b, faces=b.faces[:]); b.normal_update()
            for f in b.faces:
                i0 = len(V); r = f.material_index
                for l in f.loops:
                    co = l.vert.co; n = l.vert.normal if f.smooth else f.normal
                    V.append(A(co.x, co.z, -co.y)); N.append(A(n.x, n.z, -n.y)); U.append((r, 0)); C.append(l[lay][0])
                F.append((i0, i0 + 1, i0 + 2, r))
        out.append((p, np.array(V), F, np.array(N), U, C))
    allv = []; allf = []
    for p, V, F, *_ in out:
        if p.name.startswith("Plate_"): continue          # al romperse, lo de abajo no debe quedar negro
        o = len(allv); W = V + world[p.name]; allv += [Vector(q) for q in W]; allf += [(a + o, b + o, c + o) for a, b, c, _ in F]
    tree = BVHTree.FromPolygons(allv, allf)
    k = 28; g = np.arange(k) + .5; ph = np.arccos(1 - 2 * g / k); th = math.pi * (1 + 5 ** .5) * g
    D = np.stack([np.cos(th) * np.sin(ph), np.sin(th) * np.sin(ph), np.cos(ph)], -1); res = []; memo = {}
    for p, V, F, N, U, C in out:
        ao = []
        for q, n in zip(V + world[p.name], N):
            key = (p.name, *np.round(q, 3), *np.round(n, 1))
            if key not in memo:
                o = Vector(q + n * .012); hit = tot = 0.0
                for d in D:
                    c = d @ n
                    if c < .1: continue
                    tot += c; h = tree.ray_cast(o, Vector(d), .42)
                    if h[0] is not None: hit += c * (1 - h[3] / .42) ** .5
                memo[key] = 1 - hit / max(tot, 1e-6)
            ao.append(memo[key])
        res.append((p, V, F, N, U, C, ao))
    return res

def preview(name, data, obs, mat):
    """Solo para el .blend: color por vértice parecido al del juego (el del juego lo pone el shader)."""
    P = {"skin": (.30, .40, .38) if name == "runner" else (.26, .23, .22), "bone": (.70, .64, .50), "metal": (.30, .31, .34), "dark": (.03, .03, .035), "paint": (.30, .36, .42), "glow": (1, .8, .2)}
    for p, V, F, N, U, C, ao in data:
        me = obs[p.name].data; col = me.color_attributes.new("Vista", "FLOAT_COLOR", "CORNER")
        for l in me.loops:
            r, w = U[l.vertex_index]; c = np.array(P[ROLES[int(r)]]) * (1 - w) + np.array((.42, .08, .07)) * w
            col.data[l.index].color = (*(c * (.35 + .65 * ao[l.vertex_index])), 1)
        me.color_attributes.active_color = col; me.color_attributes.render_color_index = len(me.color_attributes) - 1
    mat.use_nodes = True; nt = mat.node_tree; a = nt.nodes.new("ShaderNodeVertexColor"); a.layer_name = "Vista"
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"); nt.links.new(a.outputs["Color"], b.inputs["Base Color"]); b.inputs["Roughness"].default_value = .6

def export(name, E, out, blend=None):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    data = bake(E); mats = [bpy.data.materials.new("enemy")]; obs = {}; total = 0; line = []
    for p, V, F, N, U, C, ao in data:
        me = bpy.data.meshes.new(p.name); me.from_pydata([g2b(q) for q in V], [], [f[:3] for f in F])
        for m in mats: me.materials.append(m)
        for poly, f in zip(me.polygons, F): poly.use_smooth = True
        uv = me.uv_layers.new(name="UVMap"); col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
        for l in me.loops:
            i = l.vertex_index; uv.data[l.index].uv = (U[i][0], 1 - U[i][1])   # Godot lee V invertida: queda la herida; col.data[l.index].color = (C[i], 0, ao[i], 1)
        me.color_attributes.active_color = col; me.color_attributes.render_color_index = 0
        me.normals_split_custom_set_from_vertices([g2b(n) for n in N]); me.update()
        ob = bpy.data.objects.new(p.name, me); bpy.context.scene.collection.objects.link(ob); ob.location = g2b(p.pos)
        if p.parent: ob.parent = obs[p.parent]
        obs[p.name] = ob; total += len(F); line.append("%s %d" % (p.name, len(F)))
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(os.path.join(out, name + ".glb")), export_format='GLB', export_yup=True, export_animations=False,
        export_vertex_color='ACTIVE', export_all_vertex_colors=True, export_texcoords=True, export_normals=True, export_materials='EXPORT')
    if blend: preview(name, data, obs, mats[0])
    if blend: bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(os.path.join(blend, name + ".blend")))
    print("%-8s %5d tris · %s" % (name, total, " · ".join(line)))

# ---------------------------------------------------------------- piezas comunes
def path(h, role, pts, r, seg=6):
    for i in range(len(pts) - 1): h.rod(role, pts[i], pts[i + 1], r if not hasattr(r, "__len__") else r[i], r if not hasattr(r, "__len__") else r[i + 1], seg, i in (0, len(pts) - 2))

def claw(h, role, a, mid, tip, r):
    """Garra curva de 3 puntos, afilada."""
    h.rod(role, a, mid, r, r * .72, 6, True); h.rod(role, mid, tip, r * .74, .002, 6, False)

def ribs(h, side, ys, rx, rz, r=.026, a0=-15, a1=150, drop=.10, cz=0.0):
    """Costillas: arcos de hueso de la columna al esternón, por fuera de la carne."""
    for y in ys:
        pts = []
        for i in range(6):
            t = i / 5; a = math.radians(a0 + (a1 - a0) * t)
            pts.append((side * rx * math.sin(a), y - drop * math.sin(t * math.pi * .55), cz + rz * math.cos(a)))
        path(h, "bone", pts, [r, r * 1.1, r * 1.1, r, r * .9, r * .7], 5)

def vertebra(h, p, w, d, spike, tilt=0):
    R = rotx(tilt)
    h.box("metal", (w, w * .52, d), p, top=(.8, .8), bot=(.8, .8), rot=R, bevel=.012)
    tip = R @ Vector((0, .03 + spike * .35, d * .5 + spike)); b = R @ Vector((0, 0, d * .35))
    h.hull("metal", [(p[0] + s * w * .16, p[1] + b.y + q * w * .2, p[2] + b.z) for s in (-1, 1) for q in (-1, 1)] + [(p[0], p[1] + tip.y, p[2] + tip.z)], bevel=0.0)

def teeth(h, pts, dy, r):
    for i, (x, y, z) in enumerate(pts): h.rod("bone", (x, y, z), (x * .96, y + dy * (1.0 if i % 2 else .7), z - .006), r, .003, 4, False)

# ---------------------------------------------------------------- ENJAMBRE: depredador flaco, patas de perro, brazo-cuchilla
def runner():
    E = []; add = lambda *a, **k: (E.append(Part(*a, **k)), E[-1])[1]
    t = add("Torso", (0, 1.43, 0), tris=950); f = t.f; h = t.h
    f.e((0, .02, .03), (.23, .15, .17)); f.m((0, .06, .07), (0, .56, .09), [.15, .105, .14], flat=((0, 0, 1), .85))
    f.e((0, .80, .03), (.31, .36, .25), k=.08); f.m((0, 1.12, .05), (.42, 1.09, .03), [.14, .10, .12], mirror=True)
    f.e((.15, .99, -.17), (.16, .10, .09), k=.03, rot=rotz(-14), mirror=True); f.e((.17, 1.02, .23), (.12, .20, .07), k=.03, rot=rotz(14), mirror=True)
    f.m((.29, .98, .10), (.11, .34, .13), [.10, .085, .03], k=.03, mirror=True); f.m((.075, .70, -.20), (.065, .10, -.10), [.05, .055, .04], k=.02, mirror=True)
    f.m((0, 1.12, .02), (0, 1.36, -.20), [.14, .095, .10]); f.m((.12, 1.16, -.02), (.05, 1.30, -.24), [.035, .03], k=.02, mirror=True)
    f.gouge((-.22, .66, -.17), (.19, .25, .17)); f.gouge((.05, .33, -.16), (.13, .13, .10)); f.wound((.20, 1.05, .30), (.12, .16, .12))
    f.wound((0, .75, .33), (.10, .55, .12))
    ribs(h, -1, (.98, .86, .74, .62), .30, .25, r=.024, a0=35, a1=172, cz=.02); ribs(h, 1, (.70, .60), .315, .26, r=.020, a0=60, a1=150, cz=.02)
    for i in range(7):
        y = .10 + .165 * i; vertebra(h, (0, y, .235 + .085 * math.sin(i / 6 * math.pi)), .13 - .006 * abs(i - 3), .12, .07 + .07 * math.sin(i / 6 * math.pi), -8)
    for s in (-1, 1): path(h, "dark", [(s * .08, .05, .20), (s * .12, .35, .27), (s * .11, .70, .32), (s * .13, 1.0, .33), (s * .07, 1.24, .16)], .026, 5)
    path(h, "dark", [(.02, .22, -.10), (.09, .33, -.14), (.05, .46, -.12)], .028, 5); path(h, "metal", [(-.05, .20, -.08), (-.03, .34, -.11), (-.06, .50, -.10)], .02, 5)
    h.hull("paint", [(.20, 1.20, .12), (.44, 1.24, .10), (.50, 1.12, -.10), (.24, 1.17, -.13), (.22, 1.05, .30), (.42, 1.02, .27), (.34, 1.14, 0)], bevel=.014, panel=.03)

    h.sym("paint", [(0, .20, .235), (.15, .17, .20), (.21, .02, .15), (.13, -.13, .17), (0, -.20, .215), (.14, .1, .08)], bevel=.014, panel=.02)    # placa del sacro
    h.hull("dark", [(-.10, -.10, -.14), (.10, -.10, -.14), (-.15, .10, -.14), (.15, .10, -.14), (-.07, -.17, .10), (.07, -.17, .10), (0, 0, 0)], bevel=.012)
    hd = add("Head", (0, 1.34, -.20), "Torso", tris=640, voxel=.0125); f = hd.f; h = hd.h
    f.e((0, .11, .03), (.155, .155, .205), k=.04); f.m((-.13, .085, -.13), (.13, .085, -.13), [.042, .05, .042], k=.03); f.e((0, -.045, -.15), (.088, .075, .115), k=.04)
    f.e((.115, -.015, -.095), (.045, .036, .085), k=.02, mirror=True); f.m((0, .07, -.18), (0, -.01, -.245), [.026, .03], k=.02); f.m((0, -.02, .10), (0, -.12, .14), [.11, .10])
    f.e((-.072, .028, -.19), (.046, .036, .06), k=.012, cut=True); f.e((.078, .03, -.20), (.055, .05, .06), k=.012, cut=True); f.e((.018, -.035, -.262), (.011, .022, .02), k=.006, mirror=True, cut=True)
    f.gouge((.13, -.075, -.10), (.05, .05, .09), k=.02); f.wound((-.07, .20, .0), (.09, .08, .10)); f.wound((0, -.09, -.2), (.10, .045, .10))
    teeth(h, [(x, -.095, -.245 + abs(x) * abs(x) * 9) for x in (-.075, -.052, -.028, 0, .028, .052, .075)], -.062, .013)
    h.hull("metal", [(.03, .275, .06), (.03, .245, -.12), (.13, .17, -.16), (.165, .10, -.10), (.175, .05, .02), (.17, .12, .12), (.11, .25, .02), (.09, .12, 0)], bevel=.012, panel=.012)
    h.rod("dark", (.078, .035, -.14), (.080, .037, -.232), .062, .058, 10, True); h.rod("glow", (.080, .037, -.215), (.081, .038, -.238), .034, .028, 8, True)
    h.rod("glow", (-.072, .030, -.150), (-.073, .030, -.190), .024, .012, 6, True)
    h.rod("metal", (.15, .09, .03), (.205, .10, .03), .045, .038, 8, True); path(h, "dark", [(.17, .09, .05), (.19, .02, .14), (.11, -.10, .22)], .02, 5)
    h.rod("metal", (.12, .20, .06), (.20, .40, .16), .010, .004, 4, False)

    j = add("Jaw", (0, -.065, -.02), "Head", tris=230, voxel=.0125); f = j.f; h = j.h
    f.m((.095, .01, 0), (.062, -.075, -.19), [.034, .036, .03], k=.02, mirror=True); f.m((-.06, -.078, -.19), (.06, -.078, -.19), [.03, .036, .03], k=.02); f.wound((0, -.03, -.10), (.14, .05, .16))
    teeth(h, [(x, -.055, -.212 + abs(x) * abs(x) * 9) for x in (-.06, -.036, -.012, .012, .036, .06)], .062, .012)
    h.box("metal", (.05, .05, .09), (.088, -.045, -.10), rot=rotx(24), bevel=.008); h.rod("metal", (.12, .0, 0), (.08, .0, 0), .032, .032, 8, True)

    for s, sn in ((-1, "L"), (1, "R")):
        blade = s < 0
        u = add("Shoulder_" + sn, (s * .46, 1.09, .02), "Torso", tris=270); f = u.f; h = u.h
        f.e((s * .02, -.05, 0), (.125, .175, .135)); f.m((0, -.14, -.045), (0, -.66, -.03), [.055, .085, .05], k=.025); f.m((0, -.10, .055), (0, -.68, .035), [.06, .078, .045], k=.025)
        if blade:
            f.gouge((s * .06, -.54, 0), (.09, .16, .12)); h.rod("metal", (0, -.36, 0), (0, -.70, 0), .036, .036, 8, True); h.piston((s * .07, -.34, .05), (s * .05, -.70, .04), .026)
            h.hull("paint", [(s * .06, .16, -.12), (s * .17, .08, -.13), (s * .19, -.16, -.10), (s * .06, .16, .13), (s * .17, .08, .14), (s * .19, -.16, .11), (s * .05, .02, 0)], bevel=.014, panel=.03)
        else: f.wound((s * .08, -.30, .02), (.06, .16, .09))
        el = add("Elbow_" + sn, (0, -.70, 0), "Shoulder_" + sn, tris=0 if blade else 330); f = el.f; h = el.h
        if blade:   # brazo de mecha arrancado: actuador y tres cuchillas
            h.rod("metal", (-.085, 0, 0), (.085, 0, 0), .075, .075, 10, True); h.rod("dark", (-.10, 0, 0), (.10, 0, 0), .042, .042, 8, True)
            h.hull("dark", [(x, y, z) for x, y, z in ((-.05, -.04, -.05), (.05, -.04, -.05), (-.05, -.04, .06), (.05, -.04, .06), (-.075, -.60, -.06), (.075, -.60, -.06), (-.075, -.60, .06), (.075, -.60, .06))], bevel=.014)
            h.hull("paint", [(-.085, -.14, -.06), (-.05, -.12, -.10), (.05, -.12, -.10), (.085, -.14, -.06), (-.105, -.36, -.07), (.105, -.36, -.07), (0, -.34, -.135), (-.07, -.60, -.06), (.07, -.60, -.06), (0, -.56, -.10)], bevel=.012, panel=.02)
            h.piston((0, -.06, .085), (0, -.56, .075), .028); path(h, "dark", [(.05, -.05, .07), (.10, -.22, .10), (.06, -.45, .09)], .018, 5)
            h.box("metal", (.20, .09, .15), (0, -.64, 0), bevel=.014)
            for x, l in ((-.072, .40), (0, .50), (.072, .43)):
                h.hull("metal", [(x - .013, -.64, -.045), (x + .013, -.64, -.045), (x - .013, -.64, .055), (x + .013, -.64, .055), (x - .010, -.64 - l * .55, -.075), (x + .010, -.64 - l * .55, -.075), (x, -.64 - l * .5, .045), (x, -.64 - l, -.15)], bevel=0.0)
        else:
            f.e((0, 0, 0), (.068, .075, .075)); f.m((s * .035, -.04, -.015), (s * .02, -.60, -.01), [.05, .078, .04], k=.025); f.m((-s * .035, -.04, .02), (-s * .015, -.60, .01), [.045, .066, .036], k=.025)
            f.e((0, -.68, -.01), (.082, .09, .05)); f.gouge((s * .055, -.34, -.03), (.05, .16, .07), k=.02)
            h.rod("bone", (s * .02, -.18, -.01), (s * .02, -.50, -.01), .026, .026, 6, True)
            for i, x in enumerate((-.062, -.02, .022, .062)):
                l = (.17, .21, .20, .16)[i]; f.m((x, -.73, -.012), (x * 1.35, -.73 - l, -.05), [.027, .024, .02], k=.02)
                claw(h, "bone", (x * 1.35, -.72 - l, -.05), (x * 1.45, -.80 - l, -.09), (x * 1.4, -.90 - l, -.16), .021)
            f.m((-s * .07, -.66, -.03), (-s * .13, -.80, -.09), [.03, .024], k=.02); claw(h, "bone", (-s * .13, -.79, -.09), (-s * .14, -.86, -.13), (-s * .12, -.93, -.19), .02)

        # Patas de perro: muslo, caña y pie largo
        th = add("Hip_" + sn, (s * .20, 1.43, .02), tris=290); f = th.f; h = th.h
        f.e((s * .02, -.03, .03), (.125, .15, .135)); f.m((s * .02, -.05, -.05), (0, -.66, -.03), [.09, .115, .055], k=.03); f.m((s * .01, -.05, .08), (0, -.66, .045), [.085, .085, .045], k=.03)
        kn = add("Knee_" + sn, (0, -.72, 0), "Hip_" + sn, tris=250); f = kn.f; h = kn.h
        f.e((0, 0, -.015), (.075, .085, .085)); f.m((0, -.02, -.02), (0, -.66, -.01), [.055, .046, .038], k=.025); f.m((0, -.05, .06), (0, -.52, .035), [.045, .082, .026], k=.03)
        if s > 0:   # rodilla de mecha atornillada
            h.hull("paint", [(-.07, .09, -.08), (.07, .09, -.08), (-.09, -.03, -.10), (.09, -.03, -.10), (0, .03, -.15), (-.06, -.17, -.08), (.06, -.17, -.08), (0, -.02, -.03)], bevel=.014)
            h.rod("metal", (-.10, 0, 0), (.10, 0, 0), .045, .045, 8, True); h.piston((.075, -.04, .02), (.05, -.60, .01), .022)
        else: f.gouge((s * .05, -.28, -.04), (.04, .13, .05), k=.02); h.rod("bone", (s * .008, -.12, -.03), (s * .008, -.46, -.022), .028, .026, 6, True)
        an = add("Ankle_" + sn, (0, -.70, 0), "Knee_" + sn, tris=210); f = an.f; h = an.h
        f.e((0, 0, .01), (.052, .06, .065)); f.m((0, 0, 0), (0, -.34, -.02), [.046, .042, .055], k=.025)
        for x in (-.055, 0, .055):
            f.m((x * .6, -.33, -.02), (x * 1.5, -.40, -.17), [.036, .03], k=.02); claw(h, "bone", (x * 1.5, -.395, -.16), (x * 1.7, -.375, -.235), (x * 1.8, -.425, -.31), .024)
        h.rod("metal", (-.055, 0, .0), (.055, 0, .0), .036, .036, 8, True); claw(h, "bone", (0, -.33, .02), (0, -.37, .09), (0, -.42, .14), .02)
    return E

# ---------------------------------------------------------------- BLINDADO: mole con brazo de mecha y chapa atornillada
def brute():
    E = []; add = lambda *a, **k: (E.append(Part(*a, **k)), E[-1])[1]
    t = add("Torso", (0, 1.25, 0), tris=1150, voxel=.024); f = t.f; h = t.h
    f.e((0, .04, .02), (.44, .22, .30), k=.1); f.e((0, .36, -.06), (.46, .34, .36), k=.1); f.e((0, .84, .02), (.62, .44, .38), k=.1)
    f.m((0, 1.22, .10), (.80, 1.10, .05), [.27, .24, .23], k=.08, mirror=True); f.e((.18, 1.10, .27), (.50, .34, .24), k=.08); f.e((-.30, .92, .30), (.26, .34, .16), k=.05)
    f.e((.29, .98, -.29), (.31, .19, .14), k=.04, rot=rotz(-10), mirror=True); f.m((.52, .90, .12), (.30, .20, .14), [.20, .17, .08], k=.05, mirror=True)
    f.e((.34, .28, -.22), (.17, .20, .17), k=.04, mirror=True); f.m((0, 1.10, 0), (0, 1.36, -.20), [.27, .19], k=.08); f.m((.26, 1.26, -.02), (.10, 1.30, -.26), [.08, .06], k=.03, mirror=True)
    f.gouge((0, .58, -.40), (.29, .32, .22), k=.05, wound=1.2); f.gouge((-.52, .52, -.05), (.12, .16, .18), k=.04); f.wound((.62, 1.18, .10), (.26, .26, .30)); f.wound((0, .85, .50), (.20, .45, .2))
    # Lo que tapan las placas: costillas abiertas y núcleo de mecha encendido
    ribs(h, -1, (.82, .66, .50), .44, .37, r=.036, a0=95, a1=172, cz=-.09, drop=.06); ribs(h, 1, (.82, .66, .50), .44, .37, r=.036, a0=95, a1=172, cz=-.09, drop=.06)
    h.rod("dark", (0, .60, -.18), (0, .60, -.34), .17, .15, 12, True); h.rod("metal", (0, .60, -.32), (0, .60, -.36), .155, .125, 12, True); h.rod("glow", (0, .60, -.35), (0, .60, -.385), .10, .085, 12, True)
    for s in (-1, 1): path(h, "dark", [(s * .10, .52, -.28), (s * .20, .36, -.33), (s * .26, .16, -.31)], .032, 5)
    # Espalda: columna de acero, escapes y placa de mecha incrustada
    for i in range(6): vertebra(h, (0, .14 + .20 * i, .36 + .19 * math.sin(i / 5 * math.pi * .8)), .20, .17, .10 + .08 * math.sin(i / 5 * math.pi), -6)
    for x, y, l in ((-.24, 1.02, .50), (-.42, .96, .38)):
        h.rod("metal", (x, y, .34), (x - .03, y + l, .56), .072, .072, 10, True); h.rod("dark", (x - .025, y + l * .88, .533), (x - .032, y + l * 1.03, .567), .086, .086, 10, True); h.rod("dark", (x, y - .04, .33), (x - .005, y + .08, .37), .10, .092, 10, True)
    h.hull("paint", [(.16, 1.40, .30), (.62, 1.34, .28), (.72, 1.02, .34), (.60, .74, .46), (.22, .70, .54), (.14, 1.06, .58), (.44, 1.10, .57), (.3, 1.0, .2)], bevel=.025, panel=.06)
    for q in ((.24, 1.30, .39), (.58, 1.26, .36), (.56, .82, .49), (.26, .80, .56)): h.rod("metal", q, (q[0], q[1] + .01, q[2] + .05), .028, .024, 6, True)
    for s in (-1, 1): path(h, "dark", [(s * .12, .10, .33), (s * .20, .45, .42), (s * .18, .85, .53), (s * .16, 1.20, .42), (s * .12, 1.36, .02)], .040, 5)

    h.sym("paint", [(0, .24, .40), (.30, .20, .34), (.42, -.02, .24), (.24, -.24, .24), (0, -.30, .32), (.25, .05, .12)], bevel=.02, panel=.05)      # placa del sacro
    h.sym("dark", [(0, -.02, -.33), (.26, .04, -.30), (.14, -.24, -.18), (0, -.28, -.20), (.12, -.26, .16), (.2, 0, 0)], bevel=.02)
    # Tres chapas de casco remachadas y el yelmo
    def bolt(h, pts):
        for q in pts: h.rod("metal", q, (q[0], q[1], q[2] - .035), .027, .022, 6, True)
    P = add("Plate_0", (0, .22, -.44), "Torso").h
    P.sym("paint", [(0, .17, -.10), (.36, .19, -.04), (.54, .10, .13), (.46, -.14, .12), (.20, -.27, .0), (0, -.24, -.06), (.36, .19, .02), (.54, .10, .19), (.46, -.14, .18), (.2, -.27, .07)], bevel=.02, panel=.05); bolt(P, [(s * .33, y, z) for s in (-1, 1) for y, z in ((.12, -.045), (-.13, -.01))])
    P.sym("metal", [(.10, .10, -.125), (.10, -.16, -.10), (.02, -.20, -.10), (.08, .06, -.03)], bevel=.012)
    P = add("Plate_1", (0, .60, -.52), "Torso").h
    P.sym("paint", [(0, .18, -.11), (.42, .17, -.02), (.64, .08, .20), (.60, -.13, .22), (.30, -.18, .01), (0, -.20, -.09), (.42, .17, .05), (.64, .08, .27), (.6, -.13, .28), (.3, -.18, .08)], bevel=.02, panel=.05); bolt(P, [(s * .42, y, .0) for s in (-1, 1) for y in (.10, -.10)])
    P.hull("metal", [(-.06, .14, -.125), (.30, .10, -.075), (.26, .02, -.085), (-.10, .04, -.135), (.1, .08, -.02)], bevel=.01)       # parche soldado
    P = add("Plate_2", (0, .99, -.50), "Torso").h
    P.sym("paint", [(0, .13, -.10), (.34, .20, -.02), (.66, .15, .15), (.70, -.06, .20), (.40, -.17, .01), (0, -.18, -.12), (.34, .2, .06), (.66, .15, .22), (.7, -.06, .27), (.4, -.17, .09)], bevel=.02, panel=.05); bolt(P, [(s * x, y, z) for s in (-1, 1) for x, y, z in ((.30, .11, -.045), (.55, .06, .10))])
    P.hull("dark", [(.10, .06, -.125), (.28, .06, -.085), (.26, -.03, -.095), (.12, -.03, -.13), (.2, .02, -.02)], bevel=.008, mirror=True)   # rejillas
    hd = add("Head", (0, 1.36, -.24), "Torso", tris=560, voxel=.015); f = hd.f; h = hd.h
    f.e((0, .09, .04), (.185, .17, .20), k=.05); f.m((-.15, .06, -.11), (.15, .06, -.11), [.05, .062, .05], k=.03); f.e((0, -.05, -.12), (.12, .085, .12), k=.04); f.e((.14, -.03, -.06), (.055, .05, .10), k=.02, mirror=True)
    f.e((.082, .008, -.175), (.052, .036, .06), k=.012, cut=True, mirror=True); f.e((.022, -.045, -.235), (.014, .022, .02), k=.006, mirror=True, cut=True); f.m((0, 0, .10), (0, -.12, .16), [.17, .17])
    f.wound((0, -.09, -.18), (.14, .05, .12)); f.wound((.08, .20, .02), (.13, .10, .15))
    for s in (-1, 1): h.rod("glow", (s * .082, .010, -.135), (s * .083, .008, -.186), .029, .018, 6, True)
    teeth(h, [(x, -.10, -.225 + x * x * 5) for x in (-.095, -.06, -.02, .02, .06, .095)], -.065, .017)
    j = add("Jaw", (0, -.07, 0), "Head", tris=240, voxel=.015); f = j.f; h = j.h
    f.m((.13, .01, 0), (.09, -.10, -.18), [.05, .055, .05], k=.02, mirror=True); f.m((-.08, -.105, -.18), (.08, -.105, -.18), [.05, .058, .05], k=.02); f.wound((0, -.05, -.10), (.18, .05, .16))
    h.hull("metal", [(-.12, -.06, -.21), (.12, -.06, -.21), (-.10, -.17, -.21), (.10, -.17, -.21), (-.15, -.08, -.08), (.15, -.08, -.08), (-.12, -.17, -.09), (.12, -.17, -.09), (0, -.10, -.27)], bevel=.014, panel=.012)
    for s in (-1, 1): claw(h, "bone", (s * .085, -.05, -.21), (s * .10, .02, -.245), (s * .09, .095, -.235), .024)
    P = add("Plate_helm", (0, .16, .0), "Head").h
    P.sym("paint", [(0, .13, -.12), (.10, .13, -.10), (.18, .06, -.13), (.215, -.08, -.10), (.0, -.045, -.235), (.12, -.055, -.20), (.0, .16, .06), (.13, .13, .10), (.215, .02, .13), (.21, -.10, .10), (0, .04, .22), (.12, 0, .2)], bevel=.016, panel=.02)
    P.sym("metal", [(0, .20, -.10), (.028, .15, -.14), (.028, -.03, -.235), (0, -.02, -.262), (.028, .17, .12), (0, .215, .10), (.02, 0, -.1)], bevel=.006); P.rod("dark", (.20, -.02, .02), (.26, -.02, .02), .055, .045, 8, True, True)

    # Brazo derecho: el de un mecha, tres veces su talla
    u = add("Shoulder_R", (.86, 1.08, 0), "Torso", tris=420, voxel=.024); f = u.f; h = u.h
    f.e((.04, -.04, 0), (.31, .32, .30)); f.m((.03, -.18, -.12), (.02, -.80, -.06), [.15, .21, .12], k=.05); f.m((.03, -.16, .13), (.02, -.80, .08), [.15, .20, .11], k=.05); f.gouge((.14, -.76, 0), (.22, .16, .30), k=.05); f.wound((.02, -.74, 0), (.4, .16, .4))
    h.hull("paint", [(-.22, .40, -.30), (-.22, .40, .30), (.20, .46, -.34), (.20, .46, .34), (.50, .24, -.38), (.50, .24, .38), (.54, -.12, -.30), (.54, -.12, .30), (.36, -.20, -.20), (.36, -.2, .2), (-.12, .26, -.38), (-.12, .26, .38)], bevel=.035, panel=.09)
    h.hull("metal", [(.10, .47, -.10), (.34, .42, -.10), (.10, .47, .10), (.34, .42, .10), (.14, .53, -.05), (.30, .49, -.05), (.14, .53, .05), (.30, .49, .05)], bevel=.012)
    for z in (-.20, .20): h.rod("metal", (.46, .12, z), (.56, .11, z), .042, .034, 8, True)
    path(h, "metal", [(.24, .42, .22), (.34, .64, .30), (.30, .78, .34)], [.020, .020, .014], 5); path(h, "metal", [(.02, .42, .24), (-.02, .62, .34)], .018, 5)
    h.rod("metal", (.02, -.50, 0), (.02, -.95, 0), .12, .12, 10, True); h.piston((.20, -.42, .10), (.18, -.95, .10), .055); h.piston((-.13, -.46, .12), (-.12, -.95, .12), .05)
    el = add("Elbow_R", (.02, -.95, 0), "Shoulder_R"); h = el.h
    h.rod("metal", (-.24, 0, 0), (.24, 0, 0), .20, .20, 14, True); h.rod("dark", (-.28, 0, 0), (.28, 0, 0), .12, .12, 10, True); h.rod("paint", (.24, 0, 0), (.30, 0, 0), .16, .13, 12, True, False)
    h.hull("dark", [(x * sx, y, z * sz) for sx in (-1, 1) for sz in (-1, 1) for x, y, z in ((.14, -.05, .16), (.22, -.72, .22))], bevel=.03)
    h.hull("paint", [(-.24, -.16, -.20), (.24, -.16, -.20), (-.34, -.42, -.24), (.34, -.42, -.24), (0, -.30, -.36), (-.28, -.72, -.26), (.28, -.72, -.26), (0, -.70, -.35), (-.26, -.2, -.02), (.26, -.2, -.02), (-.35, -.45, .04), (.35, -.45, .04), (-.28, -.70, .04), (.28, -.70, .04)], bevel=.03, panel=.07)
    h.piston((.13, -.10, .24), (.13, -.70, .24), .06); h.piston((-.13, -.10, .24), (-.13, -.70, .24), .06); path(h, "dark", [(.22, -.02, .16), (.36, -.26, .22), (.30, -.62, .20)], .038, 5)
    h.box("metal", (.62, .14, .50), (0, -.79, -.01), bevel=.03)
    h.hull("dark", [(sx * .29, y, z) for sx in (-1, 1) for y, z in ((-.84, -.22), (-.84, .22), (-1.14, -.18), (-1.14, .20))], bevel=.03)
    for i, x in enumerate((-.24, 0, .24)):   # dedos cerrados: nudillo, falange y punta
        h.box("paint", (.21, .20, .26), (x, -1.06, -.27), top=(.9, .8), bot=(.95, .9), bevel=.028, panel=.02); h.box("metal", (.18, .22, .16), (x, -1.24, -.18), rot=rotx(-28), bevel=.022); h.box("dark", (.16, .10, .20), (x, -1.27, .0), bevel=.02)
        h.rod("metal", (x - .1, -.95, -.22), (x + .1, -.95, -.22), .062, .062, 8, True)
        h.hull("metal", [(x - .05, -1.02, -.38), (x + .05, -1.02, -.38), (x - .05, -1.13, -.38), (x + .05, -1.13, -.38), (x, -1.09, -.54)], bevel=0.0)
    h.box("metal", (.16, .30, .20), (-.36, -1.02, -.04), rot=rotz(10), bevel=.025); h.box("paint", (.15, .16, .24), (-.30, -1.20, -.18), rot=rotz(24), bevel=.022)
    path(h, "metal", [(.26, -.50, .10), (.48, -.42, .20), (.56, -.30, .24)], [.024, .022, .014], 5); path(h, "metal", [(.30, -.62, -.02), (.50, -.60, -.02)], [.022, .010], 5)

    # Brazo izquierdo: carne sola, garra de hueso
    u = add("Shoulder_L", (-.84, 1.08, 0), "Torso", tris=330, voxel=.022); f = u.f; h = u.h
    f.e((-.03, -.04, 0), (.25, .27, .25)); f.m((-.02, -.16, -.09), (-.01, -.66, -.05), [.11, .165, .09], k=.04); f.m((-.02, -.14, .10), (-.01, -.68, .06), [.11, .15, .09], k=.04); f.gouge((-.17, -.30, -.04), (.08, .15, .13), k=.03)
    path(h, "dark", [(-.05, .16, .20), (-.17, -.05, .24), (-.12, -.40, .20), (-.05, -.62, .13)], .030, 5); h.box("metal", (.12, .10, .10), (-.17, -.05, .23), bevel=.014)
    el = add("Elbow_L", (-.01, -.68, 0), "Shoulder_L", tris=460, voxel=.02); f = el.f; h = el.h
    f.e((0, 0, 0), (.13, .14, .14)); f.m((-.06, -.06, -.03), (-.03, -.62, -.02), [.10, .165, .085], k=.04); f.m((.06, -.05, .03), (.03, -.62, .02), [.09, .14, .08], k=.04); f.e((0, -.70, -.02), (.155, .14, .10))
    f.gouge((-.14, -.32, -.08), (.09, .18, .10), k=.03); h.rod("bone", (-.06, -.10, -.05), (-.06, -.55, -.05), .045, .042, 6, True)
    for i, x in enumerate((-.12, -.04, .045, .12)):
        l = (.20, .25, .24, .19)[i]; f.m((x, -.78, -.03), (x * 1.3, -.78 - l, -.09), [.050, .046, .04], k=.03); claw(h, "bone", (x * 1.3, -.76 - l, -.09), (x * 1.4, -.89 - l, -.15), (x * 1.35, -1.0 - l, -.26), .040)
    f.m((.13, -.66, -.05), (.23, -.86, -.15), [.055, .045], k=.03); claw(h, "bone", (.23, -.84, -.15), (.25, -.95, -.21), (.21, -1.04, -.30), .036)
    h.hull("bone", [(-.10, .02, .12), (.10, .02, .12), (-.08, -.12, .13), (.08, -.12, .13), (0, .04, .32), (0, -.05, .10)], bevel=.01)     # espolón del codo

    for s, sn in ((-1, "L"), (1, "R")):
        th = add("Hip_" + sn, (s * .36, 1.25, 0), tris=330, voxel=.022); f = th.f; h = th.h
        f.e((s * .04, -.04, .03), (.27, .25, .28)); f.m((s * .05, -.08, -.08), (s * .02, -.56, -.05), [.19, .22, .13], k=.05); f.m((s * .03, -.08, .12), (s * .02, -.56, .07), [.17, .17, .11], k=.05)
        kn = add("Knee_" + sn, (s * .02, -.62, 0), "Hip_" + sn, tris=460, voxel=.022); f = kn.f; h = kn.h
        f.e((0, 0, -.02), (.16, .16, .17)); f.m((0, -.03, -.03), (0, -.46, -.02), [.13, .12, .11], k=.05); f.m((0, -.06, .09), (0, -.42, .05), [.11, .16, .09], k=.05)
        h.hull("paint" if s < 0 else "metal", [(-.13, .13, -.16), (.13, .13, -.16), (-.18, -.05, -.17), (.18, -.05, -.17), (0, .05, -.27), (-.12, -.34, -.14), (.12, -.34, -.14), (0, -.30, -.21), (0, 0, -.05)], bevel=.02, panel=.03)
        h.rod("metal", (-.20, 0, 0), (.20, 0, 0), .080, .080, 10, True); h.piston((s * .16, -.04, .05), (s * .13, -.44, .02), .038)
        # Pie unido a la pantorrilla (ahorra dos superficies): girado para apoyar plano en reposo
        R = rotx(9.2); T = lambda x, y, z: tuple(R @ Vector((x, y, z)) + Vector((0, -.47, 0)))
        f.e(T(0, -.02, .02), (.13, .12, .15)); f.e(T(0, -.09, -.12), (.17, .075, .24), k=.06, rot=R)
        for x in (-.13, 0, .13): claw(h, "bone", T(x, -.085, -.28), T(x * 1.15, -.075, -.40), T(x * 1.2, -.150, -.50), .050)
        h.hull("metal", [T(sx * .20, y, z) for sx in (-1, 1) for y, z in ((-.16, .17), (-.16, -.24), (-.11, .19), (-.12, -.26))], bevel=.014); h.hull("dark", [T(sx * .15, y, z) for sx in (-1, 1) for y, z in ((-.13, .22), (.04, .17), (-.13, .10), (.04, .10))], bevel=.015)
    return E

# ---------------------------------------------------------------- piernas compartidas
def bird_leg(add, s, sn, x, y, w=1.0, hurt=False):
    """Pata fina de tres tramos y dedos largos."""
    th = add("Hip_" + sn, (s * x, y, .03), tris=280); f = th.f; h = th.h
    f.e((s * .02, -.03, .02), (.13 * w, .15, .14)); f.m((s * .02, -.05, -.05), (0, -.66, -.02), [.10 * w, .115 * w, .05], k=.03); f.m((0, -.05, .07), (0, -.64, .035), [.09 * w, .085 * w, .04], k=.03)
    kn = add("Knee_" + sn, (0, -.72, 0), "Hip_" + sn, tris=430); f = kn.f; h = kn.h
    f.e((0, 0, -.015), (.075, .085, .085)); f.m((0, -.02, -.01), (0, -.66, -.01), [.052, .040, .034], k=.025); f.m((0, -.05, .06), (0, -.44, .03), [.045, .078, .022], k=.03)
    h.rod("metal", (-.095, 0, 0), (.095, 0, 0), .040, .040, 8, True)
    if hurt: f.gouge((s * .05, -.26, -.03), (.04, .13, .05), k=.02); h.rod("bone", (s * .006, -.10, -.03), (s * .006, -.46, -.02), .026, .024, 6, True)
    else: h.piston((s * .07, -.04, .03), (s * .045, -.60, .01), .020)
    # Pie unido a la pantorrilla (ahorra dos superficies): girado para apoyar plano en reposo
    R = rotx(31.5); T = lambda a, b, c: tuple(R @ Vector((a, b, c)) + Vector((0, -.70, 0)))
    f.e(T(0, 0, .01), (.05, .06, .062)); f.m(T(0, 0, 0), T(0, -.34, -.02), [.044, .040, .052], k=.025)
    for q in (-.055, 0, .055):
        f.m(T(q * .6, -.35, -.02), T(q * 2.3, -.385, -.19), [.034, .028], k=.02); claw(h, "bone", T(q * 2.3, -.385, -.18), T(q * 2.7, -.36, -.26), T(q * 2.9, -.42, -.35), .022)
    claw(h, "bone", T(0, -.34, .02), T(0, -.36, .10), T(0, -.42, .17), .02)

def heavy_leg(add, s, sn, x, y, w=1.0, plate="paint", tris=(320, 440)):
    """Pierna maciza de dos tramos; el pie va unido a la pantorrilla, como en el Blindado."""
    th = add("Hip_" + sn, (s * x, y, 0), tris=tris[0], voxel=.022); f = th.f; h = th.h
    f.e((s * .04, -.04, .03), (.26 * w, .25, .27 * w)); f.m((s * .05, -.08, -.08), (s * .02, -.56, -.05), [.18 * w, .21 * w, .13 * w], k=.05); f.m((s * .03, -.08, .12), (s * .02, -.56, .07), [.17 * w, .17 * w, .11 * w], k=.05)
    h.hull(plate, [(s * .16 * w, .06, -.20 * w), (s * .30 * w, .02, -.10), (s * .32 * w, .02, .14), (s * .30 * w, -.34, -.12), (s * .28 * w, -.32, .12), (s * .15 * w, -.38, -.22 * w), (s * .2 * w, -.15, 0)], bevel=.018, panel=.04)
    kn = add("Knee_" + sn, (s * .02, -.62, 0), "Hip_" + sn, tris=tris[1], voxel=.022); f = kn.f; h = kn.h
    f.e((0, 0, -.02), (.16 * w, .16, .17 * w)); f.m((0, -.03, -.03), (0, -.46, -.02), [.13 * w, .12 * w, .11 * w], k=.05); f.m((0, -.06, .09), (0, -.42, .05), [.11 * w, .15 * w, .09 * w], k=.05)
    h.hull("metal" if s < 0 else plate, [(-.13 * w, .13, -.17 * w), (.13 * w, .13, -.17 * w), (-.18 * w, -.05, -.18 * w), (.18 * w, -.05, -.18 * w), (0, .05, -.29 * w), (-.12 * w, -.34, -.15 * w), (.12 * w, -.34, -.15 * w), (0, -.30, -.22 * w), (0, 0, -.05)], bevel=.02, panel=.03)
    h.rod("metal", (-.21 * w, 0, 0), (.21 * w, 0, 0), .080, .080, 10, True); h.piston((s * .16 * w, -.04, .06), (s * .13 * w, -.44, .03), .036)
    R = rotx(9.2); T = lambda a, b, c: tuple(R @ Vector((a, b, c)) + Vector((0, -.47, 0)))
    f.e(T(0, -.02, .02), (.13 * w, .12, .15 * w)); f.e(T(0, -.09, -.12), (.17 * w, .075, .24), k=.06, rot=R)
    for q in (-.13, 0, .13): claw(h, "bone", T(q * w, -.085, -.28), T(q * w * 1.15, -.075, -.40), T(q * w * 1.2, -.150, -.50), .050)
    h.hull("metal", [T(a * .20 * w, b, c) for a in (-1, 1) for b, c in ((-.16, .17), (-.16, -.24), (-.11, .19), (-.12, -.26))], bevel=.014); h.hull("dark", [T(a * .15 * w, b, c) for a in (-1, 1) for b, c in ((-.13, .22), (.04, .17), (-.13, .10), (.04, .10))], bevel=.015)

# ---------------------------------------------------------------- ESCUPIDOR: zancudo hinchado, saco de ácido entre costillas y boca de manguera
def spitter():
    E = []; add = lambda *a, **k: (E.append(Part(*a, **k)), E[-1])[1]
    t = add("Torso", (0, 1.46, 0), tris=1100, voxel=.021); f = t.f; h = t.h
    f.e((0, .04, .06), (.29, .20, .24), k=.08); f.e((0, .40, .12), (.38, .40, .30), k=.09); f.e((0, .86, .10), (.35, .28, .25), k=.08); f.m((0, 1.02, .08), (.42, .98, .02), [.15, .11, .12], mirror=True)
    f.m((0, 1.00, .10), (0, 1.34, -.02), [.18, .125], k=.07); f.m((0, 1.34, -.02), (0, 1.66, -.30), [.125, .10, .105], k=.05)          # cuello largo
    f.m((.09, 1.02, .02), (.05, 1.55, -.26), [.05, .038, .03], k=.025, mirror=True); f.e((0, 1.40, -.14), (.10, .13, .10), k=.05)              # buche
    f.gouge((0, .52, -.26), (.31, .36, .20), k=.05, wound=1.18); f.wound((.30, .80, .10), (.14, .18, .20)); f.wound((0, .10, -.18), (.22, .12, .12)); f.wound((-.06, 1.42, -.24), (.08, .16, .08))
    for i, (x, y, z, r) in enumerate(((.27, .20, .22, .07), (-.30, .34, .20, .09), (.33, .52, .16, .06), (-.22, .10, .20, .05))): f.e((x, y, z), (r, r, r), k=.03); h.rod("glow", (x * 1.06, y, z + r * .55), (x * 1.12, y, z + r * .98), r * .42, r * .18, 7, True)
    ribs(h, -1, (.86, .68, .50, .32), .40, .40, r=.024, a0=62, a1=168, cz=.0, drop=.05); ribs(h, 1, (.86, .68, .50, .32), .40, .40, r=.024, a0=62, a1=168, cz=.0, drop=.05)
    for i in range(9):      # columna y cuello de acero
        u = i / 8; y = .10 + 1.50 * u; z = (.42 if y < .9 else .42 - (y - .9) * .62) + .04 * math.sin(u * math.pi); vertebra(h, (0, y, z - .07), .12 - .05 * u, .11, .09 - .05 * u, -8 + 34 * max(0, u - .5))
    for s in (-1, 1):       # dos tanques de mecha en la espalda, mangueras al cuello
        a, c = (s * .20, .34, .44), (s * .23, .98, .47)
        h.rod("paint", a, c, .125, .125, 12, True); h.rod("metal", (a[0], a[1] - .07, a[2]), (a[0], a[1] + .03, a[2]), .085, .135, 12, True); h.rod("metal", (c[0], c[1] - .03, c[2]), (c[0], c[1] + .08, c[2]), .135, .07, 12, True)
        h.rod("glow", (s * .215, .60, .455), (s * .220, .74, .460), .130, .130, 12, False); h.rod("dark", (c[0], c[1] + .06, c[2]), (c[0], c[1] + .14, c[2]), .04, .04, 8, True)
        path(h, "dark", [(c[0], c[1] + .12, c[2]), (s * .22, 1.28, .38), (s * .13, 1.44, .12), (s * .10, 1.60, -.12), (s * .075, 1.68, -.28)], .032, 6)
    h.hull("dark", [(-.30, .30, .33), (.30, .30, .33), (-.30, .36, .33), (.30, .36, .33), (0, .33, .46)], bevel=0.0); h.hull("dark", [(-.32, .88, .33), (.32, .88, .33), (-.32, .94, .33), (.32, .94, .33), (0, .91, .48)], bevel=0.0)
    h.hull("paint", [(-.18, 1.10, .16), (-.46, 1.12, .10), (-.52, .98, -.08), (-.22, 1.04, -.12), (-.42, .92, .20), (-.34, 1.02, 0)], bevel=.014, panel=.03)
    h.sym("paint", [(0, .16, -.16), (.17, .12, -.12), (.24, -.04, .02), (.12, -.18, .0), (0, -.24, -.08), (.12, .04, .06)], bevel=.014, panel=.02)
    sc = add("Sac", (0, .54, -.27), "Torso").h       # saco de ácido: punto débil
    for i, (x, y, z, r) in enumerate(((0, .02, 0, .235), (.13, -.13, -.03, .150), (-.14, -.11, -.02, .160), (.10, .17, -.01, .145), (-.11, .16, .0, .135))): sc.lathe_ball("glow", (x, y, z), r)
    hd = add("Head", (0, 1.70, -.34), "Torso", tris=620, voxel=.0135); f = hd.f; h = hd.h
    f.e((0, .06, .02), (.155, .13, .19), k=.05); f.m((0, .05, -.06), (0, .0, -.30), [.125, .105, .095], k=.05); f.m((-.13, .10, -.10), (.13, .10, -.10), [.035, .042, .035], k=.03); f.e((.12, -.02, -.02), (.05, .06, .10), k=.03, mirror=True)
    f.e((0, -.05, -.33), (.075, .055, .10), k=.02, cut=True)
    for x, y, z, r in ((.085, .115, -.17, .034), (.125, .065, -.10, .026), (.045, .150, -.13, .020)):
        for s in (-1, 1): h.rod("glow", (s * x, y, z + .03), (s * x * 1.06, y + .004, z - .022), r, r * .55, 7, True)
    f.wound((0, -.02, -.30), (.11, .06, .13)); f.wound((-.10, .14, .06), (.09, .07, .10))
    h.rod("metal", (0, -.022, -.24), (0, -.040, -.42), .060, .072, 12, True); h.rod("dark", (0, -.039, -.41), (0, -.042, -.435), .052, .052, 12, True); h.rod("glow", (0, -.041, -.425), (0, -.043, -.442), .034, .030, 10, True)
    h.hull("paint", [(.02, .20, .10), (.02, .185, -.08), (.12, .14, -.06), (.17, .06, .02), (.15, .10, .14), (.06, .17, .16), (.08, .1, .04)], bevel=.012, panel=.014)
    teeth(h, [(x, -.055, -.36 + x * x * 7) for x in (-.085, -.060, .060, .085)], -.075, .012)
    j = add("Jaw", (0, -.05, -.04), "Head", tris=240, voxel=.0135); f = j.f; h = j.h
    f.m((.11, .01, 0), (.065, -.05, -.27), [.036, .038, .03], k=.02, mirror=True); f.m((-.06, -.055, -.27), (.06, -.055, -.27), [.03, .036, .03], k=.02); f.e((0, -.06, -.12), (.075, .045, .11), k=.03); f.wound((0, -.01, -.14), (.12, .05, .17))
    teeth(h, [(x, -.035, -.285 + x * x * 8) for x in (-.07, -.045, -.018, .018, .045, .07)], .065, .012); h.box("metal", (.045, .05, .10), (-.10, -.03, -.13), rot=rotx(12), bevel=.008)
    for s, sn in ((-1, "L"), (1, "R")):
        u = add("Shoulder_" + sn, (s * .45, .97, .02), "Torso", tris=220); f = u.f; h = u.h
        f.e((s * .01, -.03, 0), (.10, .13, .11)); f.m((0, -.10, 0), (0, -.58, 0), [.055, .070, .042], k=.03)
        if s > 0: h.rod("metal", (.035, -.16, .05), (.02, -.56, .04), .022, .022, 6, True)
        el = add("Elbow_" + sn, (0, -.62, 0), "Shoulder_" + sn, tris=260 if s < 0 else 0); f = el.f; h = el.h
        if s < 0:
            f.e((0, 0, 0), (.055, .062, .062)); f.m((0, -.04, 0), (0, -.54, -.02), [.044, .056, .034], k=.025); f.e((0, -.60, -.02), (.065, .075, .04)); f.wound((-.04, -.30, 0), (.06, .12, .08))
            for x in (-.05, 0, .05): claw(h, "bone", (x, -.63, -.03), (x * 1.7, -.80, -.08), (x * 1.8, -.96, -.17), .020)
        else:       # pinza de mantenimiento arrancada a un mecha
            h.rod("metal", (-.07, 0, 0), (.07, 0, 0), .062, .062, 10, True); h.hull("paint", [(a, b, c) for a in (-.055, .055) for b, c in ((-.04, -.055), (-.04, .055), (-.50, -.07), (-.50, .06))], bevel=.014, panel=.02)
            h.piston((0, -.06, .075), (0, -.48, .068), .022); h.box("metal", (.16, .08, .15), (0, -.54, 0), bevel=.014)
            for q in (-1, 1): h.hull("metal", [(q * .035, -.56, -.05), (q * .035, -.56, .03), (q * .085, -.58, -.05), (q * .085, -.58, .03), (q * .13, -.74, -.05), (q * .13, -.74, .01), (q * .035, -.92, -.08), (q * .06, -.80, -.02)], bevel=0.0)
        bird_leg(add, s, sn, .21, 1.46, 1.0, s > 0)
    return E

# ---------------------------------------------------------------- ESCUDERO: ariete achaparrado detrás de una compuerta de casco
def guard():
    E = []; add = lambda *a, **k: (E.append(Part(*a, **k)), E[-1])[1]
    t = add("Torso", (0, 1.25, 0), tris=1000, voxel=.024); f = t.f; h = t.h
    f.e((0, .04, .02), (.38, .20, .27), k=.1); f.e((0, .40, .02), (.40, .34, .30), k=.1); f.e((0, .84, .06), (.54, .36, .33), k=.1); f.m((0, 1.10, .10), (.64, 1.02, .04), [.23, .19, .19], k=.08, mirror=True)
    f.e((.22, .92, -.20), (.25, .19, .13), k=.04, rot=rotz(-8), mirror=True); f.e((.14, 1.08, .30), (.34, .26, .16), k=.06); f.m((0, 1.04, 0), (0, 1.26, -.16), [.22, .16], k=.07)
    f.gouge((.10, .50, -.30), (.22, .22, .15), k=.04); f.gouge((-.42, .50, .05), (.10, .18, .16), k=.04); f.wound((-.5, 1.05, .1), (.24, .18, .26)); f.wound((0, .85, .42), (.16, .4, .16))
    ribs(h, 1, (.66, .52, .40), .37, .32, r=.030, a0=100, a1=172, cz=-.02, drop=.05); h.rod("glow", (.10, .50, -.20), (.10, .50, -.245), .075, .060, 10, True); h.rod("dark", (.10, .50, -.14), (.10, .50, -.215), .11, .10, 10, True)
    for i in range(6): vertebra(h, (0, .12 + .18 * i, .32 + .15 * math.sin(i / 5 * math.pi * .8)), .18, .15, .08 + .06 * math.sin(i / 5 * math.pi), -6)
    # Motor de empuje en la espalda: radiador, volante y escapes cortos
    h.box("paint", (.62, .50, .26), (0, .78, .50), top=(.86, .8), bevel=.03, panel=.05); h.box("dark", (.44, .30, .06), (0, .78, .63), bevel=.012)
    for i in range(4): h.box("metal", (.46, .028, .05), (0, .67 + .075 * i, .665), bevel=0.0)
    for s in (-1, 1):
        h.rod("metal", (s * .36, .70, .46), (s * .46, 1.10, .60), .060, .060, 10, True); h.rod("dark", (s * .45, 1.06, .585), (s * .467, 1.14, .614), .075, .075, 10, True)
        path(h, "dark", [(s * .24, .56, .56), (s * .40, .34, .42), (s * .40, .10, .22)], .034, 5); path(h, "dark", [(s * .20, 1.02, .52), (s * .34, 1.24, .30), (s * .42, 1.16, .08)], .030, 5)
    h.sym("paint", [(0, .22, -.30), (.24, .18, -.24), (.40, -.02, .0), (.24, -.24, -.05), (0, -.30, -.16), (.30, .16, .24), (.2, 0, .1)], bevel=.02, panel=.05)
    # Compuerta de casco: el muro que hay que rodear. Colgada del torso; Zombie.gd la mantiene vertical.
    P = add("Plate_wall", (0, .44, -.98), "Torso").h
    def slab(role, x0, x1, y0, y1, z, d, c=.12, **k): P.hull(role, [(x, y, q) for q in (z, z + d) for x, y in ((x0 + c, y0), (x1 - c, y0), (x0, y0 + c), (x1, y0 + c), (x0, y1 - c), (x1, y1 - c), (x0 + c, y1), (x1 - c, y1))], **k)
    slab("dark", -1.18, 1.18, -1.42, 1.50, .02, .14, .22, bevel=.02)
    slab("paint", -1.16, -.10, -.50, 1.46, -.10, .13, .20, bevel=.025, panel=.07); slab("paint", .02, 1.16, -.34, .62, -.09, .12, .14, bevel=.025, panel=.07); slab("metal", .06, 1.10, .98, 1.46, -.07, .10, .14, bevel=.02, panel=.05)
    slab("paint", -1.10, .22, -1.38, -.60, -.07, .10, .14, bevel=.025, panel=.06); slab("metal", .32, 1.12, -1.38, -.44, -.06, .10, .12, bevel=.02, panel=.05)
    P.box("dark", (1.02, .22, .08), (.57, .80, -.02), bevel=.01); P.box("glow", (.80, .085, .05), (.57, .80, -.055), bevel=0.0)       # mirilla
    for x in (.24, .46, .68, .90): P.box("metal", (.035, .22, .06), (x, .80, -.075), bevel=0.0)
    for s in (-1, 1): P.hull("metal", [(s * a, b, c) for a, b, c in ((1.06, -1.30, -.12), (1.20, -1.30, -.12), (1.06, 1.36, -.12), (1.20, 1.36, -.12), (1.07, -1.30, .10), (1.21, -1.30, .10), (1.07, 1.36, .10), (1.21, 1.36, .10), (1.13, 0, -.20))], bevel=.015)
    P.hull("metal", [(a, b, c) for a in (-1.02, 1.02) for b, c in ((-.64, -.08), (-.42, -.08), (-.53, -.21))], bevel=.012)
    for x in (-.86, -.43, 0, .43, .86): P.hull("metal", [(x - .15, -1.30, -.10), (x + .15, -1.30, -.10), (x - .13, -1.30, .08), (x + .13, -1.30, .08), (x, -1.24, -.42), (x, -1.44, -.30)], bevel=0.0)      # dientes de ariete
    for x, y in ((-1.0, 1.30), (-.24, 1.30), (-1.0, -.34), (-.24, -.34), (.14, .50), (1.0, .50), (.14, -.22), (1.0, -.22), (-.98, -1.2), (.10, -.76), (.98, -1.2)): P.rod("metal", (x, y, -.09), (x, y, -.135), .038, .030, 6, True)
    P.hull("bone", [(-.78, .70, -.10), (-.50, .72, -.10), (-.76, .48, -.10), (-.52, .48, -.10), (-.64, .80, -.13), (-.64, .56, -.24), (-.71, .38, -.14), (-.57, .38, -.14)], bevel=.012)          # cráneo de trofeo
    for s in (-1, 1): P.rod("dark", (-.64 + s * .065, .62, -.18), (-.64 + s * .062, .62, -.225), .036, .030, 7, True)
    path(P, "metal", [(-1.1, 1.1, -.14), (-.64, .92, -.20), (-.12, 1.0, -.15)], .022, 5); path(P, "metal", [(-1.08, .30, -.14), (-.64, .36, -.19), (-.12, .20, -.14)], .022, 5)
    for s in (-1, 1): P.rod("dark", (s * .52, .02, .14), (s * .52, .02, .34), .05, .05, 8, True); P.rod("dark", (s * .52, .52, .14), (s * .52, .52, .34), .05, .05, 8, True); P.rod("metal", (s * .52, -.06, .32), (s * .52, .60, .32), .045, .045, 8, True)
    hd = add("Head", (0, 1.22, -.18), "Torso", tris=440, voxel=.015); f = hd.f; h = hd.h
    f.e((0, .07, .03), (.165, .15, .18), k=.05); f.e((0, -.04, -.10), (.11, .08, .11), k=.04); f.m((0, 0, .08), (0, -.10, .14), [.15, .15]); f.wound((0, -.07, -.16), (.13, .05, .11))
    h.sym("paint", [(0, .20, -.08), (.10, .19, -.06), (.19, .08, -.10), (.20, -.05, -.06), (0, .02, -.21), (.12, .0, -.17), (0, .22, .10), (.13, .17, .13), (.20, -.04, .12), (0, .06, .21)], bevel=.016, panel=.02)
    h.box("dark", (.30, .07, .06), (0, .035, -.175), bevel=.008); h.box("glow", (.25, .032, .04), (0, .035, -.200), bevel=0.0); h.rod("metal", (.15, .12, .04), (.24, .42, .12), .012, .005, 4, False)
    teeth(h, [(x, -.085, -.195 + x * x * 5) for x in (-.08, -.05, -.017, .017, .05, .08)], -.055, .014)
    j = add("Jaw", (0, -.06, 0), "Head", tris=200, voxel=.015); f = j.f; h = j.h
    f.m((.115, .01, 0), (.08, -.085, -.16), [.045, .048, .044], k=.02, mirror=True); f.m((-.07, -.09, -.16), (.07, -.09, -.16), [.044, .05, .044], k=.02); f.wound((0, -.04, -.08), (.16, .05, .14))
    h.hull("metal", [(-.10, -.06, -.19), (.10, -.06, -.19), (-.09, -.15, -.19), (.09, -.15, -.19), (-.13, -.07, -.07), (.13, -.07, -.07), (-.10, -.15, -.08), (.10, -.15, -.08), (0, -.09, -.24)], bevel=.012)
    for s, sn in ((-1, "L"), (1, "R")):
        u = add("Shoulder_" + sn, (s * .68, .98, .02), "Torso", tris=300, voxel=.022); f = u.f; h = u.h
        f.e((s * .02, -.03, 0), (.21, .22, .21)); f.m((0, -.12, -.07), (0, -.56, -.04), [.10, .145, .08], k=.04); f.m((0, -.12, .08), (0, -.56, .05), [.10, .13, .08], k=.04)
        h.hull("paint", [(s * a, b, c) for a, b, c in ((-.10, .24, -.20), (-.10, .24, .20), (.16, .27, -.23), (.16, .27, .23), (.32, .10, -.24), (.32, .10, .24), (.33, -.16, -.19), (.33, -.16, .19), (.1, .1, 0))], bevel=.025, panel=.05)
        el = add("Elbow_" + sn, (0, -.60, 0), "Shoulder_" + sn, tris=330, voxel=.022); f = el.f; h = el.h
        f.e((0, 0, 0), (.115, .12, .12)); f.m((s * .03, -.05, 0), (0, -.50, -.01), [.09, .135, .075], k=.04); f.e((0, -.57, -.01), (.12, .11, .10)); f.wound((-s * .08, -.28, 0), (.08, .16, .12))
        h.hull("metal" if s < 0 else "paint", [(s * a, b, c) for a, b, c in ((.06, -.08, -.13), (.16, -.08, -.08), (.16, -.08, .09), (.07, -.46, -.12), (.15, -.44, -.07), (.14, -.44, .08), (.05, -.3, 0), (.19, -.26, 0))], bevel=.016, panel=.03)
        for x in (-.09, -.03, .03, .09): h.box("bone", (.052, .10, .13), (x, -.66, -.06), bevel=.012); h.box("metal", (.050, .09, .10), (x, -.70, .03), bevel=0.0)
        heavy_leg(add, s, sn, .32, 1.25, .92)
    return E

# ---------------------------------------------------------------- AVISPA: tórax de dron, cabeza de insecto y abdomen con aguijón-cañón (medidas en metros)
def drone():
    E = []; add = lambda *a, **k: (E.append(Part(*a, **k)), E[-1])[1]
    t = add("Torso", (0, 0, 0), tris=620, voxel=.040); f = t.f; h = t.h
    f.e((0, .0, .10), (.50, .42, .70), k=.14); f.e((0, .26, .30), (.36, .30, .48), k=.12); f.m((.20, -.18, -.20), (.78, .02, .10), [.17, .14, .11], k=.08, mirror=True); f.wound((0, -.30, .1), (.36, .20, .55)); f.gouge((-.42, .02, .34), (.16, .20, .26), k=.05)
    h.sym("paint", [(0, .62, -.30), (.24, .56, -.34), (.46, .30, -.46), (.40, .10, -.58), (0, .30, -.72), (0, .74, .34), (.26, .64, .42), (.50, .30, .30), (.3, .3, 0)], bevel=.035, panel=.07)       # lomo blindado
    h.hull("metal", [(-.05, .70, .0), (.05, .70, .0), (-.05, .68, .62), (.05, .68, .62), (0, 1.16, .74), (0, 1.10, .50)], bevel=.012); h.box("dark", (.30, .10, .30), (0, .66, .10), rot=rotx(-6), bevel=.012)
    for s in (-1, 1):       # toberas de sustentación: aro, soportes y aleta
        c = (s * 1.72, .16, .22); n = 14; R0 = .84
        h.hull("paint", [(s * a, b, q) for a, b, q in ((.40, .20, -.16), (.40, .02, -.20), (.40, .20, .56), (.40, .02, .60), (1.06, .22, .02), (1.06, .08, .0), (1.06, .22, .42), (1.06, .08, .44))], bevel=.03, panel=.05)
        for i in range(n):
            a0, a1 = 2 * math.pi * i / n, 2 * math.pi * (i + 1) / n; q = lambda a, r, y: (c[0] + r * math.cos(a), c[1] + y, c[2] + r * math.sin(a))
            h.hull("paint" if i % 5 else "metal", [q(a, r, y) for a in (a0, a1) for r, y in ((R0 - .06, -.13), (R0 + .07, -.10), (R0 + .09, .08), (R0 - .04, .14))], bevel=0.0)
        for g in (0, 1): h.rod("dark", (c[0] - R0 * math.cos(g * 1.57), c[1] - .09, c[2] - R0 * math.sin(g * 1.57)), (c[0] + R0 * math.cos(g * 1.57), c[1] - .09, c[2] + R0 * math.sin(g * 1.57)), .030, .030, 5, True)
        h.hull("metal", [(s * a, b, q) for a, b, q in ((2.52, .10, -.50), (2.60, .12, .70), (2.52, .24, .60), (2.66, .02, .10), (2.86, .62, .86), (2.78, -.34, .72), (2.60, .16, -.1))], bevel=.012)
        h.rod("glow", (s * 2.60, .13, -.44), (s * 2.60, .13, -.54), .045, .030, 6, True)
        h.piston((s * .46, -.12, .30), (s * 1.02, .06, .34), .040); path(h, "dark", [(s * .34, .30, .56), (s * .70, .36, .60), (s * 1.10, .22, .50)], .035, 5)
        # Patas recogidas
        for z, l in ((-.28, .62), (.06, .78), (.40, .66)):
            h.rod("metal", (s * .30, -.26, z), (s * .62, -.46, z + .06), .045, .038, 6, True); h.rod("dark", (s * .62, -.46, z + .06), (s * .50, -.46 - l * .62, z + .24), .034, .026, 6, True); claw(h, "bone", (s * .50, -.45 - l * .62, z + .23), (s * .46, -.54 - l * .8, z + .20), (s * .36, -.60 - l * .92, z + .06), .028)
    hd = add("Head", (0, .02, -.70), "Torso", tris=420, voxel=.030); f = hd.f; h = hd.h
    f.e((0, .0, -.14), (.32, .28, .30), k=.08); f.e((0, -.18, -.26), (.18, .13, .20), k=.06); f.wound((0, -.24, -.26), (.24, .12, .22))
    for s in (-1, 1):
        h.lathe_ball("glow", (s * .25, .07, -.26), .150, (.72, 1.0, 1.05)); h.hull("paint", [(s * a, b, c) for a, b, c in ((.04, .30, -.10), (.30, .30, -.06), (.42, .18, -.16), (.06, .22, -.42), (.24, .24, -.40), (.36, .10, .06), (.2, .1, -.1))], bevel=.018, panel=.02)
        claw(h, "bone", (s * .16, -.24, -.38), (s * .22, -.36, -.52), (s * .05, -.44, -.62), .050); path(h, "metal", [(s * .12, .28, -.34), (s * .24, .52, -.62), (s * .34, .50, -.96)], [.022, .016, .006], 5)
    h.rod("metal", (0, -.06, -.30), (0, -.09, -.92), .062, .055, 10, True); h.rod("dark", (0, -.085, -.80), (0, -.095, -1.02), .080, .080, 10, True); h.rod("glow", (0, -.094, -1.00), (0, -.096, -1.035), .045, .040, 8, True)
    ab = add("Abdomen", (0, .02, .78), "Torso", tris=520, voxel=.034); f = ab.f; h = ab.h
    f.e((0, -.02, .10), (.18, .17, .20), k=.06); f.e((0, -.10, .46), (.34, .32, .38), k=.08); f.e((0, -.30, .86), (.27, .27, .32), k=.08); f.e((0, -.52, 1.14), (.16, .17, .20), k=.07)
    for y, z, r, w in ((-.06, .30, .355, 14), (-.17, .60, .350, 28), (-.33, .88, .290, 42)):
        Rm = rotx(-w); h.sym("paint", [tuple(Rm @ Vector((a * r, b * r, c)) + Vector((0, y, z))) for a, b, c in ((0, 1.10, -.12), (.62, .90, -.12), (1.06, .30, -.10), (1.04, -.20, -.06), (0, 1.16, .12), (.66, .94, .12), (1.10, .30, .10), (.7, .4, 0))], bevel=.018, panel=.03)
    for y, z, r in ((-.10, .46, .345), (-.24, .75, .315)): h.rod("glow", (0, y + .01, z - .022), (0, y - .01, z + .022), r, r, 12, False)
    h.rod("metal", (0, -.56, 1.16), (0, -.86, 1.24), .085, .045, 8, True); h.rod("metal", (0, -.86, 1.24), (0, -1.22, 1.20), .045, .003, 8, False)
    for s, sn in ((-1, "L"), (1, "R")):
        h = add("Rotor_" + sn, (s * 1.72, .17, .22), "Torso").h; h.rod("metal", (0, -.10, 0), (0, .12, 0), .11, .07, 10, True); h.rod("glow", (0, .11, 0), (0, .145, 0), .050, .040, 8, True)
        for i in range(4):
            a = i * math.pi / 2; d, q = (math.cos(a), math.sin(a)), (-math.sin(a), math.cos(a))
            h.hull("dark", [(d[0] * r + q[0] * w, y, d[1] * r + q[1] * w) for r, w, y in ((.08, -.05, .06), (.08, .05, .02), (.74, -.10, .055), (.74, .09, -.015), (.74, .09, .0), (.08, .05, .035))], bevel=0.0)
    return E

# ---------------------------------------------------------------- COLOSO: titán hecho con los restos de varios mechas
def boss():
    E = []; add = lambda *a, **k: (E.append(Part(*a, **k)), E[-1])[1]
    t = add("Torso", (0, 1.25, 0), tris=2400, voxel=.021); f = t.f; h = t.h
    f.e((0, .04, .02), (.42, .22, .30), k=.1); f.e((0, .38, -.02), (.42, .34, .34), k=.1); f.e((0, .88, .04), (.66, .42, .38), k=.1); f.m((0, 1.22, .10), (.84, 1.12, .05), [.28, .25, .24], k=.08, mirror=True)
    f.e((.30, .98, -.27), (.32, .22, .15), k=.04, rot=rotz(-10), mirror=True); f.m((.56, .90, .12), (.28, .18, .14), [.20, .16, .08], k=.05, mirror=True); f.m((0, 1.12, 0), (0, 1.38, -.22), [.26, .18], k=.08)
    for s in (-1, 1):
        for i, y in enumerate((.62, .44, .27)): f.e((s * .13, y, -.32), (.12, .085, .07), k=.025)
        f.m((s * .30, 1.26, -.02), (s * .11, 1.34, -.28), [.09, .06], k=.03); f.m((s * .62, 1.22, .18), (s * .34, .52, .30), [.13, .17, .10], k=.05)
    f.gouge((0, .92, -.40), (.21, .24, .20), k=.04, wound=1.3); f.gouge((-.50, .54, -.02), (.12, .18, .18), k=.04); f.wound((.62, 1.18, .10), (.28, .26, .32)); f.wound((-.66, 1.20, .06), (.22, .20, .30)); f.wound((0, .85, .50), (.32, .40, .2)); f.wound((.24, .30, -.30), (.16, .14, .14))
    # Reactor abierto en el pecho: aro de acero, aletas y núcleo encendido
    h.rod("dark", (0, .92, -.14), (0, .92, -.33), .20, .19, 16, True); h.rod("glow", (0, .92, -.32), (0, .92, -.375), .125, .095, 14, True)
    for i in range(8):
        a = i * math.pi / 4 + .39; c, d = math.cos(a), math.sin(a); h.hull("metal", [(c * r - d * w, .92 + d * r + c * w, z) for r, z in ((.13, -.31), (.13, -.39), (.255, -.30), (.255, -.41)) for w in (-.032, .032)], bevel=0.0)
    ribs(h, -1, (.98, .82, .66, .50), .50, .41, r=.038, a0=75, a1=158, cz=-.06, drop=.06); ribs(h, 1, (.98, .82, .66, .50), .50, .41, r=.038, a0=75, a1=158, cz=-.06, drop=.06)
    # Coraza de dos mechas distintos, abierta en el centro
    h.hull("paint", [(.24, 1.22, -.42), (.66, 1.24, -.34), (.80, 1.00, -.22), (.62, .74, -.34), (.30, .72, -.46), (.26, .96, -.52), (.5, 1.0, -.2)], bevel=.022, panel=.05); h.hull("metal", [(-.26, 1.20, -.42), (-.62, 1.26, -.34), (-.78, 1.04, -.22), (-.68, .84, -.30), (-.30, .82, -.46), (-.28, 1.0, -.51), (-.5, 1.0, -.2)], bevel=.022, panel=.05)
    for x, y in ((.34, 1.16), (.62, 1.16), (.36, .80), (.62, .82), (-.36, 1.14), (-.60, 1.16), (-.38, .88)): h.rod("metal", (x, y, -.36), (x, y, -.49), .026, .022, 6, True)
    h.sym("paint", [(0, .22, -.40), (.30, .20, -.34), (.46, .02, -.10), (.30, -.22, -.12), (0, -.34, -.28), (.40, .18, .20), (.2, 0, 0)], bevel=.022, panel=.05); h.sym("paint", [(0, .24, .40), (.30, .20, .34), (.42, -.02, .24), (.24, -.24, .24), (0, -.30, .32), (.25, .05, .12)], bevel=.02, panel=.05)
    for i in range(7): vertebra(h, (0, .08 + .20 * i, .36 + .13 * math.sin(i / 6 * math.pi * .8)), .20, .16, .10 + .06 * math.sin(i / 6 * math.pi), -6)
    # Jaula del saco dorsal: aros y cañerías que lo alimentan
    for s in (-1, 1):
        path(h, "metal", [(s * .30, .56, .36), (s * .52, .72, .66), (s * .50, 1.06, .84), (s * .28, 1.40, .62)], .036, 6); path(h, "metal", [(s * .10, .52, .42), (s * .17, .66, .90), (s * .16, 1.10, 1.02), (s * .10, 1.44, .64)], .030, 6)
        path(h, "dark", [(s * .36, .30, .30), (s * .56, .52, .44), (s * .60, .92, .48), (s * .44, 1.22, .40)], .050, 6); path(h, "dark", [(s * .12, .10, .33), (s * .22, .36, .44), (s * .18, .60, .52)], .044, 6)
        for q, l in ((.58, .52), (.76, .40)): h.rod("metal", (s * q, 1.18, .24), (s * (q + .08), 1.18 + l, .46), .066, .066, 10, True); h.rod("dark", (s * (q + .07), 1.18 + l * .88, .434), (s * (q + .083), 1.18 + l * 1.06, .474), .082, .082, 10, True)
    path(h, "metal", [(-.51, .74, .68), (0, .70, .96), (.51, .74, .68)], .034, 6); path(h, "metal", [(-.49, 1.10, .82), (0, 1.10, 1.04), (.49, 1.10, .82)], .030, 6)
    sc = add("Sac", (0, .97, .60), "Torso").h
    for x, y, z, r in ((0, -.02, .02, .33), (.24, -.12, -.02, .21), (-.25, -.08, -.01, .22), (.17, .20, -.01, .19), (-.16, .22, -.03, .20), (0, -.24, .06, .20), (.05, .10, .20, .17)): sc.lathe_ball("glow", (x, y, z), r)
    hd = add("Head", (0, 1.40, -.28), "Torso", tris=1000, voxel=.0125); f = hd.f; h = hd.h
    f.e((0, .09, .04), (.19, .17, .20), k=.05); f.m((-.15, .07, -.11), (.15, .07, -.11), [.05, .064, .05], k=.03); f.e((0, -.05, -.13), (.125, .09, .13), k=.04); f.e((.14, -.03, -.06), (.055, .055, .10), k=.02, mirror=True)
    f.e((.085, .012, -.18), (.054, .036, .06), k=.012, cut=True, mirror=True); f.e((.022, -.045, -.25), (.014, .024, .02), k=.006, mirror=True, cut=True); f.m((0, 0, .10), (0, -.12, .18), [.17, .18]); f.wound((0, -.09, -.18), (.15, .06, .13)); f.wound((.06, .20, .02), (.16, .10, .16))
    for s in (-1, 1): h.rod("glow", (s * .085, .010, -.135), (s * .088, .004, -.238), .040, .026, 8, True)
    teeth(h, [(x, -.10, -.245 + x * x * 5) for x in (-.105, -.078, -.05, -.018, .018, .05, .078, .105)], -.075, .016)
    j = add("Jaw", (0, -.07, 0), "Head", tris=380, voxel=.0135); f = j.f; h = j.h
    f.m((.135, .01, 0), (.095, -.10, -.20), [.05, .055, .05], k=.02, mirror=True); f.m((-.085, -.105, -.20), (.085, -.105, -.20), [.05, .058, .05], k=.02); f.wound((0, -.05, -.11), (.19, .05, .17))
    h.sym("metal", [(.12, -.06, -.235), (.10, -.18, -.235), (.16, -.07, -.06), (.13, -.18, -.07), (0, -.11, -.32), (0, -.2, -.22)], bevel=.014, panel=.012); teeth(h, [(x, -.055, -.235 + x * x * 5) for x in (-.05, -.018, .018, .05)], .065, .014)
    for s in (-1, 1): claw(h, "bone", (s * .10, -.05, -.23), (s * .13, .04, -.27), (s * .115, .14, -.255), .028)
    P = add("Plate_helm", (0, .16, .0), "Head").h        # casco: visera partida, cresta y cuernos de viga
    P.sym("paint", [(0, .14, -.12), (.11, .14, -.10), (.20, .06, -.14), (.235, -.08, -.11), (0, -.055, -.27), (.13, -.065, -.22), (0, .18, .06), (.14, .15, .10), (.235, .02, .14), (.23, -.14, .10), (0, .04, .24), (.12, 0, .2)], bevel=.016, panel=.02)
    P.sym("metal", [(0, .28, -.08), (.030, .17, -.14), (.030, -.03, -.25), (0, -.01, -.31), (.030, .20, .14), (0, .32, .16), (.02, 0, -.1)], bevel=.006)
    P.sym("metal", [(.13, -.08, -.20), (.21, -.05, -.17), (.20, -.27, -.17), (.12, -.24, -.23), (.225, -.10, .02), (.20, -.25, .0)], bevel=.010, panel=.012)
    for s in (-1, 1):
        P.rod("dark", (s * .20, .03, .02), (s * .28, .05, .02), .065, .055, 10, True); P.rod("metal", (s * .25, .045, .02), (s * .46, .16, -.04), .055, .044, 8, True); P.rod("metal", (s * .45, .15, -.035), (s * .54, .40, -.16), .044, .026, 8, True); P.rod("bone", (s * .535, .385, -.15), (s * .50, .60, -.30), .028, .003, 7, False)
    # MAZA (derecha): brazo de grúa y bola de demolición hecha con el torso de un mecha
    u = add("Shoulder_R", (.90, 1.08, 0), "Torso", tris=620, voxel=.021); f = u.f; h = u.h
    f.e((.04, -.04, 0), (.31, .32, .30)); f.m((.03, -.18, -.12), (.02, -.72, -.06), [.15, .20, .12], k=.05); f.m((.03, -.16, .13), (.02, -.72, .08), [.15, .19, .11], k=.05); f.gouge((.12, -.70, 0), (.22, .14, .30), k=.05); f.wound((.02, -.70, 0), (.4, .16, .4))
    h.hull("paint", [(a, b, c * z) for z in (-1, 1) for a, b, c in ((-.22, .38, .30), (.20, .46, .35), (.50, .26, .39), (.56, -.10, .31), (.38, -.20, .2), (-.10, .10, .32))], bevel=.03, panel=.07); h.hull("metal", [(a, b, c * z) for z in (-1, 1) for a, b, c in ((.16, .52, .16), (.46, .36, .16), (.52, .30, .10))] + [(.70, .74, 0)], bevel=.012)
    for z in (-.22, 0, .22): claw(h, "metal", (.44, .24, z), (.62, .40, z * 1.1), (.74, .64, z * 1.2), .050)
    h.rod("metal", (.02, -.50, 0), (.02, -.80, 0), .10, .10, 12, True); h.piston((.20, -.34, .16), (.17, -.78, .12), .05)
    h = add("Elbow_R", (.02, -.78, 0), "Shoulder_R").h
    h.rod("metal", (-.22, 0, 0), (.22, 0, 0), .17, .17, 14, True); h.rod("dark", (-.26, 0, 0), (.26, 0, 0), .10, .10, 10, True)
    h.hull("dark", [(a * p, b, c * q) for p in (-1, 1) for q in (-1, 1) for a, b, c in ((.12, -.05, .13), (.17, -.42, .17))], bevel=.03); h.hull("paint", [(a * p, b, c) for p in (-1, 1) for a, b, c in ((.19, -.12, -.17), (.24, -.38, -.22), (.10, -.24, -.29), (.20, -.12, .02), (.25, -.38, .04))], bevel=.025, panel=.05)
    for s in (-1, 1): h.piston((s * .12, -.08, .20), (s * .13, -.44, .20), .05)
    h.rod("metal", (0, -.38, 0), (0, -.50, 0), .25, .33, 14, True)
    c0 = Vector((0, -.86, 0))       # bola: placas alrededor de un núcleo, con púas
    h.rod("dark", (0, -.50, 0), (0, -1.22, 0), .36, .30, 14, True)
    for i in range(6):
        a = i * math.pi / 3; cs, sn_ = math.cos(a), math.sin(a); O = lambda r, w, y: (cs * r - sn_ * w, y, sn_ * r + cs * w)
        h.hull("paint" if i % 2 else "metal", [O(.33, -.17, -.52), O(.33, .17, -.52), O(.46, -.24, -.72), O(.46, .24, -.72), O(.47, -.24, -1.0), O(.47, .24, -1.0), O(.31, -.16, -1.24), O(.31, .16, -1.24), O(.2, 0, -.86)], bevel=.028, panel=.06)
        for y, l in ((-.74, .24), (-1.04, .21)): h.rod("metal", O(.44, 0, y), O(.44 + l, 0, y - .03), .075, .004, 6, False)
        h.rod("glow", O(.40, .262, -.86), O(.455, .262, -.86), .036, .030, 6, True)
    h.hull("metal", [(a, b, c) for a, b, c in ((-.2, -1.22, -.2), (.2, -1.22, -.2), (-.2, -1.22, .2), (.2, -1.22, .2), (0, -1.46, 0))], bevel=.0)
    # GARRA (izquierda): brazo largo de carne y tres tenazas de grúa
    u = add("Shoulder_L", (-.88, 1.08, 0), "Torso", tris=560, voxel=.021); f = u.f; h = u.h
    f.e((-.03, -.04, 0), (.28, .29, .27)); f.m((-.02, -.16, -.09), (-.01, -.72, -.05), [.12, .175, .10], k=.04); f.m((-.02, -.14, .10), (-.01, -.74, .06), [.12, .16, .10], k=.04); f.gouge((-.18, -.34, -.04), (.08, .17, .14), k=.03); f.wound((0, -.72, 0), (.3, .12, .3))
    h.hull("metal", [(a, b, c * z) for z in (-1, 1) for a, b, c in ((.12, .30, .22), (-.18, .32, .27), (-.42, .10, .28), (-.42, -.14, .2), (-.1, .1, .25))], bevel=.025, panel=.05); path(h, "dark", [(-.05, .16, .24), (-.20, -.10, .27), (-.14, -.46, .22), (-.05, -.70, .15)], .036, 6)
    el = add("Elbow_L", (-.01, -.74, 0), "Shoulder_L", tris=620, voxel=.021); f = el.f; h = el.h
    f.e((0, 0, 0), (.145, .15, .15)); f.m((-.06, -.06, -.03), (-.03, -.56, -.02), [.11, .18, .10], k=.04); f.m((.06, -.05, .03), (.03, -.56, .02), [.10, .155, .09], k=.04); f.gouge((-.15, -.30, -.08), (.09, .18, .10), k=.03); f.wound((0, -.58, 0), (.25, .10, .25))
    h.hull("bone", [(-.11, .02, .13), (.11, .02, .13), (-.09, -.14, .14), (.09, -.14, .14), (0, .10, .42), (0, -.05, .10)], bevel=.01); h.rod("metal", (0, -.54, 0), (0, -.72, 0), .17, .21, 14, True); h.rod("dark", (0, -.70, 0), (0, -.78, 0), .16, .14, 12, True); h.rod("glow", (0, -.775, 0), (0, -.80, 0), .085, .070, 10, True)
    for i in range(3):
        a = math.radians(-90 + 120 * i); cs, sn_ = math.cos(a), math.sin(a); O = lambda r, w, y: (cs * r - sn_ * w, y, sn_ * r + cs * w)
        h.hull("paint", [O(.14, -.08, -.62), O(.14, .08, -.62), O(.24, -.09, -.62), O(.24, .09, -.62), O(.36, -.08, -.86), O(.36, .08, -.86), O(.24, -.07, -.88), O(.24, .07, -.88)], bevel=.018, panel=.03)
        h.rod("metal", O(.30, -.10, -.87), O(.30, .10, -.87), .058, .058, 8, True); h.hull("metal", [O(.23, -.055, -.88), O(.23, .055, -.88), O(.37, -.055, -.86), O(.37, .055, -.86), O(.33, -.035, -1.12), O(.33, .035, -1.12), O(.20, 0, -1.06), O(.08, 0, -1.34)], bevel=0.0); h.piston(O(.20, 0, -.60), O(.36, 0, -.80), .034)
    for s, sn in ((-1, "L"), (1, "R")): heavy_leg(add, s, sn, .38, 1.25, 1.12, "paint" if s > 0 else "metal", (520, 760))
    return E

ALL = {"runner": runner, "brute": brute, "spitter": spitter, "guard": guard, "drone": drone, "boss": boss}
if __name__ == "__main__":
    a = [x for x in sys.argv[1:]]; blend = None
    if "--blend" in a: i = a.index("--blend"); blend = a[i + 1]; del a[i:i + 2]; os.makedirs(blend, exist_ok=True)
    os.makedirs(a[0], exist_ok=True)
    for n in a[1:] or ALL:
        bpy.ops.wm.read_factory_settings(use_empty=True); export(n, ALL[n](), a[0], blend)
