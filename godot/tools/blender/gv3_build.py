"""GV-3 Gaviota: modelo original construido en Blender (bpy) y exportado por piezas .glb.

Uso:  pip install bpy==5.1.2  &&  python3 tools/blender/gv3_build.py art/models/gv3
Coordenadas de diseño = las del rig de Godot: +X derecha, +Y arriba, -Z al frente.
Cada pieza tiene su origen en el pivote. Las piezas _l se modelan con "afuera" = +o
(x = -o) y Godot espeja la derecha.
Color de vértice: R = arista (desgaste), B = oclusión ambiental. Material = rol del casco.
Los objetos "Plate_*" son placas que se desprenden con el daño.
"""
import sys, os, math, random
import bpy, bmesh
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

OUT = sys.argv[-1]
ROLES = ["primary", "secondary", "dark", "accent", "joint", "glow"]
MATS = {}
random.seed(3)

def g2b(p):  # Godot -> Blender
    return Vector((p[0], -p[2], p[1]))

class Piece:
    def __init__(self, name, left=False):
        self.name = name; self.left = left; self.groups = {}; self.sockets = {}; self.plate = "Body"
    def bm(self):
        if self.plate not in self.groups:
            b = bmesh.new(); b.loops.layers.float_color.new("Col"); self.groups[self.plate] = b
        return self.groups[self.plate]
    def _pt(self, p):
        return g2b((-p[0], p[1], p[2]) if self.left else p)
    def _add(self, src, role, smooth=False, edge_faces=()):
        """Copia un bmesh temporal al grupo actual con su rol y marcas de arista."""
        dst = self.bm(); lay = dst.loops.layers.float_color["Col"]
        src.normal_update()
        ef = set(edge_faces); vm = {v: dst.verts.new(v.co) for v in src.verts}
        gl = src.faces.layers.int.get("groove")
        for f in src.faces:
            try: nf = dst.faces.new([vm[v] for v in f.verts])
            except ValueError: continue
            r = role
            if gl is not None and f[gl] == 1: r = "dark"
            nf.material_index = ROLES.index(r); nf.smooth = smooth and len(f.verts) == 4
            for l in nf.loops: l[lay] = (1.0 if f in ef else 0.0, 0.0, 1.0, 1.0)
        src.free()
    def _finish(self, b, role, bevel, panel):
        bmesh.ops.recalc_face_normals(b, faces=b.faces[:])
        bmesh.ops.dissolve_limit(b, angle_limit=0.16, verts=b.verts[:], edges=b.edges[:])
        ef = []
        if bevel > 0:
            r = bmesh.ops.bevel(b, geom=b.edges[:] , offset=bevel, segments=1, affect='EDGES', profile=0.5, clamp_overlap=True)
            ef = [f for f in r["faces"] if f.is_valid]
        if panel:
            gl = b.faces.layers.int.new("groove"); efs = set(ef)
            big = [f for f in b.faces if f not in efs and len(f.verts) >= 4 and f.calc_area() > panel]
            for f in big:
                m = min(e.calc_length() for e in f.edges)
                if m < 0.09: 
                    continue
                t = min(0.07, m * 0.22)
                bmesh.ops.inset_individual(b, faces=[f], thickness=t, depth=0.0, use_even_offset=True)
                r = bmesh.ops.inset_individual(b, faces=[f], thickness=0.014, depth=-0.012, use_even_offset=True)
                for q in r["faces"]: q[gl] = 1
        self._add(b, role, False, ef)
    # --- primitivas ---
    def hull(self, role, pts, bevel=0.035, mirror=False, panel=0.0):
        for sgn in ((1, -1) if mirror else (1,)):
            b = bmesh.new()
            for p in pts: b.verts.new(self._pt((p[0] * sgn, p[1], p[2])))
            r = bmesh.ops.convex_hull(b, input=b.verts[:])
            junk = list({v for v in r["geom_interior"] + r["geom_unused"] if isinstance(v, bmesh.types.BMVert)})
            if junk: bmesh.ops.delete(b, geom=junk, context='VERTS')
            self._finish(b, role, bevel, panel)
    def sym(self, role, half, **k):
        """Casco simétrico: los puntos se reflejan en X antes de envolver."""
        self.hull(role, half + [(-p[0], p[1], p[2]) for p in half if abs(p[0]) > 1e-4], **k)
    def box(self, role, size, pos, top=(1, 1), bot=(1, 1), rot=None, **k):
        sx, sy, sz = (s * 0.5 for s in size); pts = []
        m = rot if rot else Matrix.Identity(3)
        for y, s in ((sy, top), (-sy, bot)):
            for x in (-1, 1):
                for z in (-1, 1):
                    v = m @ Vector((x * sx * s[0], y, z * sz * s[1])); pts.append((v.x + pos[0], v.y + pos[1], v.z + pos[2]))
        self.hull(role, pts, **k)
    def prism(self, role, poly, x0, x1, shrink=0.12, rot=None, pivot=(0, 0, 0), bevel=0.02, mirror=False, panel=0.0):
        """Lámina: contorno (z, y) entre x0 y x1; la cara exterior se encoge (canto en talud)."""
        cz = sum(p[0] for p in poly) / len(poly); cy = sum(p[1] for p in poly) / len(poly)
        for sgn in ((1, -1) if mirror else (1,)):
            b = bmesh.new(); rings = []
            for x, s in ((x0, 1.0), (x1, 1.0 - shrink)):
                ring = []
                for z, y in poly:
                    v = Vector((x, cy + (y - cy) * s, cz + (z - cz) * s))
                    if rot: v = rot @ (v - Vector(pivot)) + Vector(pivot)
                    ring.append(b.verts.new(self._pt((v.x * sgn, v.y, v.z))))
                rings.append(ring)
            b.faces.new(rings[0]); b.faces.new(rings[1][::-1])
            n = len(poly)
            for i in range(n): b.faces.new([rings[0][i], rings[1][i], rings[1][(i + 1) % n], rings[0][(i + 1) % n]])
            self._finish(b, role, bevel, panel)
    def rod(self, role, a, c, r, r2=None, seg=12, cap=True, mirror=False):
        r2 = r if r2 is None else r2
        for sgn in ((1, -1) if mirror else (1,)):
            pa = self._pt((a[0] * sgn, a[1], a[2])); pc = self._pt((c[0] * sgn, c[1], c[2])); d = pc - pa
            b = bmesh.new()
            bmesh.ops.create_cone(b, cap_ends=cap, segments=seg, radius1=r, radius2=max(r2, 0.001), depth=d.length)
            q = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4()
            bmesh.ops.transform(b, matrix=Matrix.Translation((pa + pc) * 0.5) @ q, verts=b.verts[:])
            bmesh.ops.recalc_face_normals(b, faces=b.faces[:])
            self._add(b, role, True)
    def nozzle(self, a, c, r, mirror=False):
        """Tobera: campana, labio oscuro y disco encendido en el fondo."""
        A, C = Vector(a), Vector(c); d = (C - A)
        self.rod("joint", a, tuple(A + d * 0.55), r * 0.62, r * 0.80, 14, True, mirror)
        self.rod("dark", tuple(A + d * 0.50), tuple(A + d * 0.72), r * 1.04, r * 1.04, 14, True, mirror)
        self.rod("joint", tuple(A + d * 0.72), c, r * 0.82, r, 14, True, mirror)
        self.rod("glow", tuple(A + d * 0.98), tuple(A + d * 1.012), r * 0.74, r * 0.70, 14, True, mirror)
    def cable(self, role, pts, r, mirror=False):
        for i in range(len(pts) - 1): self.rod(role, pts[i], pts[i + 1], r, r, 6, False, mirror)
    def piston(self, a, c, r, mirror=False):
        A, C = Vector(a), Vector(c); m = A.lerp(C, 0.55)
        self.rod("dark", a, tuple(m), r, r, 10, True, mirror)
        self.rod("joint", tuple(m), c, r * 0.55, r * 0.55, 8, True, mirror)
        self.rod("accent", tuple(A.lerp(C, 0.50)), tuple(A.lerp(C, 0.57)), r * 1.15, r * 1.15, 10, True, mirror)

# ------------------------------------------------------------------
def rotz(deg): return Matrix.Rotation(math.radians(deg), 3, 'Z')
def rotx(deg): return Matrix.Rotation(math.radians(deg), 3, 'X')

def head():
    p = Piece("head")
    p.rod("joint", (0, -0.15, 0.02), (0, 0.22, 0.0), 0.24, 0.20)
    p.cable("dark", [(0.2, -0.1, 0.2), (0.27, 0.08, 0.28), (0.2, 0.3, 0.25)], 0.045, True)
    p.sym("dark", [(0.30, 0.14, -0.30), (0.34, 0.60, -0.36), (0.32, 0.14, 0.34), (0.33, 0.62, 0.40)], bevel=0.03)
    # Yelmo en cuña con ceja caída sobre el visor
    p.sym("primary", [(0, 0.60, -0.92), (0.20, 0.67, -0.66), (0.42, 0.68, -0.28), (0.44, 0.52, 0.10), (0.38, 0.50, 0.46), (0, 0.55, 0.62),
        (0, 0.84, -0.44), (0.17, 0.84, -0.30), (0.25, 0.86, 0.26), (0, 0.94, 0.34)], bevel=0.03, panel=0.07)
    # Visor en V y sensor inferior
    p.sym("glow", [(0, 0.58, -0.76), (0, 0.44, -0.77), (0.36, 0.67, -0.36), (0.38, 0.55, -0.34), (0, 0.55, -0.40)], bevel=0.0)
    # Mandíbula de pico
    p.sym("secondary", [(0, 0.41, -0.86), (0, 0.14, -0.70), (0.20, 0.44, -0.54), (0.17, 0.12, -0.42), (0.27, 0.40, -0.18), (0.22, 0.12, -0.08)], bevel=0.025)
    p.box("dark", (0.05, 0.16, 0.06), (0.10, 0.29, -0.66), rot=Matrix.Rotation(0.35, 3, 'Y')); p.box("dark", (0.05, 0.16, 0.06), (-0.10, 0.29, -0.66), rot=Matrix.Rotation(-0.35, 3, 'Y'))
    # Mejillas y sensores laterales
    p.prism("primary", [(-0.46, 0.50), (0.20, 0.54), (0.30, 0.24), (0.02, 0.06), (-0.34, 0.18)], 0.32, 0.43, 0.2, mirror=True)
    p.rod("joint", (0.36, 0.48, 0.16), (0.50, 0.48, 0.16), 0.15, 0.13, 12, True, True)
    p.rod("accent", (0.49, 0.48, 0.16), (0.53, 0.48, 0.16), 0.08, 0.07, 10, True, True)
    p.plate = "Plate_crest"
    # Penacho y alas barridas hacia atrás (no es una V frontal)
    p.prism("accent", [(-0.56, 0.82), (-0.10, 1.04), (0.98, 1.34), (0.62, 1.02), (0.30, 0.90)], -0.045, 0.045, 0.0, bevel=0.015)
    r = rotz(-16)
    p.prism("primary", [(0.04, 0.44), (0.02, 0.62), (0.46, 0.86), (1.28, 1.22), (0.86, 0.80), (0.42, 0.52)], 0.46, 0.53, 0.05, rot=r, pivot=(0.46, 0.48, 0), bevel=0.014, mirror=True)
    p.prism("secondary", [(0.10, 0.32), (0.14, 0.44), (0.60, 0.56), (1.02, 0.66), (0.66, 0.40)], 0.47, 0.52, 0.05, rot=r, pivot=(0.46, 0.48, 0), bevel=0.012, mirror=True)
    return p

def torso():
    p = Piece("torso")
    # Abdomen a la vista: vértebras, pistones y mangueras
    for i, (y, w, d) in enumerate(((0.10, 0.62, 0.52), (0.34, 0.55, 0.46), (0.58, 0.58, 0.48), (0.82, 0.70, 0.54))):
        p.sym("joint" if i % 2 else "dark", [(w * 0.55, y - 0.10, -d), (w, y - 0.09, -d * 0.35), (w, y - 0.09, d * 0.6), (w * 0.5, y - 0.1, d),
            (w * 0.55, y + 0.10, -d), (w, y + 0.09, -d * 0.35), (w, y + 0.09, d * 0.6), (w * 0.5, y + 0.1, d)], bevel=0.03)
    p.piston((0.62, 0.02, -0.18), (0.95, 0.98, -0.22), 0.10, True)
    p.piston((0.60, 0.02, 0.36), (0.90, 0.98, 0.42), 0.09, True)
    p.cable("dark", [(0.30, 0.0, -0.56), (0.42, 0.25, -0.68), (0.44, 0.55, -0.70), (0.36, 0.85, -0.72)], 0.05, True)
    p.sym("secondary", [(0, 0.06, -0.72), (0.18, 0.10, -0.60), (0.24, 0.70, -0.66), (0, 0.74, -0.84), (0.16, 0.08, -0.40), (0.2, 0.7, -0.4)], bevel=0.025)
    # Bastidor del pecho
    p.sym("dark", [(0.75, 0.88, -0.62), (1.15, 1.15, -0.60), (1.28, 2.05, -0.40), (0.55, 2.28, -0.55), (0.80, 0.90, 0.80), (1.25, 1.2, 0.86), (1.25, 2.1, 0.80), (0.5, 2.3, 0.75)], bevel=0.05)
    # Tomas de aire con lamas
    p.hull("dark", [(0.42, 0.92, -1.02), (1.12, 1.02, -0.82), (1.26, 1.42, -0.84), (0.42, 1.40, -1.14), (0.42, 0.92, -0.5), (1.15, 1.0, -0.4), (1.26, 1.42, -0.4), (0.42, 1.4, -0.5)], bevel=0.03, mirror=True)
    for i in range(3):
        y = 1.02 + 0.125 * i
        p.hull("joint", [(0.50, y, -1.10 - 0.025 * i), (1.13 + 0.03 * i, y + 0.03, -0.90), (0.50, y + 0.055, -1.05), (1.13 + 0.03 * i, y + 0.085, -0.86), (0.5, y, -0.9), (1.13, y + 0.03, -0.7)], bevel=0.0, mirror=True)
    # Costillas, trapecios y tronco del hombro (sin hueco entre pecho y brazo)
    p.hull("secondary", [(1.18, 0.98, -0.30), (1.46, 1.40, -0.36), (1.50, 1.45, 0.62), (1.16, 0.98, 0.66), (1.48, 1.96, -0.30), (1.48, 2.0, 0.60), (1.1, 1.9, 0.1)], bevel=0.035, mirror=True, panel=0.16)
    p.rod("joint", (1.25, 1.75, 0.05), (2.02, 1.75, 0.0), 0.36, 0.30, 14, True, True)
    p.rod("dark", (1.46, 1.75, 0.04), (1.66, 1.75, 0.03), 0.46, 0.44, 14, True, True)
    p.piston((1.20, 1.18, 0.30), (1.92, 1.56, 0.14), 0.075, True)
    # Collar alto
    p.hull("primary", [(0.34, 2.18, -0.86), (0.30, 2.44, -0.70), (0.92, 2.30, -0.50), (1.16, 2.24, 0.20), (0.98, 2.62, 0.34), (0.62, 2.72, 0.66), (0.72, 2.24, 0.82), (0.50, 2.2, -0.2), (0.62, 2.52, -0.2)], bevel=0.03, mirror=True, panel=0.12)
    p.sym("dark", [(0.42, 2.2, -0.5), (0.45, 2.42, 0.0), (0.4, 2.44, 0.5), (0.5, 2.18, 0.6)], bevel=0.03)
    # Espalda
    p.sym("secondary", [(0.62, 1.0, 0.84), (0.72, 2.1, 0.84), (0.4, 1.0, 1.0), (0.45, 2.1, 1.0)], bevel=0.04)
    p.plate = "Plate_chest"
    # Pectorales en ala
    p.hull("primary", [(0.13, 1.42, -1.24), (0.11, 2.06, -1.04), (0.70, 2.30, -0.78), (1.50, 2.22, -0.42), (1.74, 1.88, -0.40), (1.30, 1.44, -0.86), (0.72, 1.36, -1.12),
        (0.13, 1.45, -0.7), (0.13, 2.1, -0.5), (1.45, 2.2, -0.1), (1.70, 1.85, -0.1), (1.3, 1.5, -0.4)], bevel=0.035, mirror=True, panel=0.14)
    p.hull("accent", [(1.02, 2.24, -0.73), (1.44, 2.18, -0.50), (1.60, 1.96, -0.50), (1.16, 1.98, -0.83), (1.05, 2.2, -0.6), (1.5, 2.0, -0.35)], bevel=0.015, mirror=True)
    # Quilla de cabina (pico)
    p.sym("secondary", [(0, 2.08, -1.16), (0, 1.62, -1.62), (0, 1.40, -1.60), (0, 0.72, -1.10), (0.20, 2.04, -1.02), (0.27, 1.52, -1.24), (0.15, 0.78, -0.96), (0.2, 1.9, -0.8), (0.15, 0.8, -0.7)], bevel=0.03, panel=0.1)
    p.sym("glow", [(0, 1.80, -1.475), (0, 1.70, -1.575), (0.10, 1.78, -1.345), (0.115, 1.70, -1.415), (0, 1.74, -1.3)], bevel=0.0)
    p.sym("accent", [(0, 1.16, -1.46), (0, 0.80, -1.20), (0.115, 1.14, -1.24), (0.09, 0.84, -1.08), (0, 1.0, -1.0)], bevel=0.015)
    return p

def pelvis():
    p = Piece("pelvis")
    p.sym("dark", [(0.62, 0.34, -0.50), (0.66, 0.30, 0.52), (0.50, -0.42, -0.40), (0.46, -0.46, 0.44), (0.2, -0.62, -0.1), (0.2, -0.62, 0.2)], bevel=0.05)
    p.rod("joint", (0.40, -0.2, 0), (1.02, -0.2, 0), 0.30, 0.27, 14, True, True)
    p.rod("dark", (0.62, -0.2, 0), (0.74, -0.2, 0), 0.37, 0.37, 14, True, True)
    p.cable("dark", [(0.35, 0.25, 0.55), (0.62, 0.05, 0.62), (0.72, -0.25, 0.46)], 0.05, True)
    # Quilla
    p.sym("accent", [(0, 0.30, -0.80), (0, -0.16, -1.06), (0, -0.80, -0.72), (0.18, 0.28, -0.62), (0.20, -0.18, -0.78), (0.09, -0.74, -0.56), (0.15, 0.2, -0.4), (0.1, -0.5, -0.3)], bevel=0.025)
    # Vernieres traseros
    p.sym("secondary", [(0.42, 0.30, 0.52), (0.50, -0.30, 0.86), (0.34, -0.72, 0.92), (0.36, 0.26, 0.40), (0.42, -0.6, 0.62)], bevel=0.035, panel=0.12)
    p.nozzle((0.24, -0.30, 0.84), (0.24, -0.42, 1.14), 0.14, True)
    p.plate = "Plate_skirt"
    p.hull("primary", [(0.24, 0.26, -0.70), (0.80, 0.30, -0.56), (0.98, -0.42, -0.84), (0.66, -0.98, -1.02), (0.30, -0.56, -0.98), (0.26, 0.2, -0.56), (0.80, 0.24, -0.44), (0.95, -0.44, -0.72), (0.64, -0.94, -0.90), (0.32, -0.54, -0.84)], bevel=0.025, mirror=True, panel=0.12)
    r = rotz(9)
    p.prism("primary", [(-0.46, 0.34), (0.34, 0.42), (0.92, -0.42), (0.86, -1.24), (0.30, -0.86), (-0.34, -0.62)], 1.40, 1.56, 0.10, rot=r, pivot=(1.4, 0.34, 0), bevel=0.025, mirror=True, panel=0.2)
    p.prism("accent", [(0.52, -0.62), (0.80, -0.56), (0.80, -1.02), (0.56, -0.86)], 1.54, 1.60, 0.10, rot=r, pivot=(1.4, 0.34, 0), bevel=0.01, mirror=True)
    p.prism("dark", [(-0.26, 0.16), (0.16, 0.20), (0.30, -0.02), (-0.24, -0.06)], 1.54, 1.60, 0.10, rot=r, pivot=(1.4, 0.34, 0), bevel=0.01, mirror=True)
    return p

def thigh():
    p = Piece("thigh_l", True)
    p.rod("joint", (-0.32, 0, 0), (0.42, 0, 0), 0.34, 0.34, 14)
    p.hull("joint", [(0.24, 0.0, -0.26), (-0.22, 0.0, -0.26), (0.24, 0.0, 0.28), (-0.22, 0.0, 0.28), (0.20, -1.55, -0.20), (-0.20, -1.55, -0.20), (0.20, -1.55, 0.22), (-0.20, -1.55, 0.22)], bevel=0.04)
    p.piston((0.16, -0.10, 0.42), (0.18, -1.46, 0.36), 0.095); p.piston((-0.16, -0.10, 0.42), (-0.18, -1.46, 0.36), 0.095)
    p.cable("dark", [(0, -0.05, 0.42), (0.02, -0.5, 0.52), (0, -1.0, 0.46), (0, -1.45, 0.3)], 0.05)
    p.hull("secondary", [(-0.30, -0.30, -0.36), (-0.44, -0.80, -0.30), (-0.32, -1.28, -0.28), (-0.30, -0.30, 0.22), (-0.44, -0.80, 0.26), (-0.32, -1.28, 0.20), (-0.1, -0.3, 0.2), (-0.1, -1.2, 0.2), (-0.1, -0.3, -0.3), (-0.1, -1.2, -0.3)], bevel=0.03)
    p.plate = "Plate_thigh"
    p.hull("primary", [(0.46, -0.16, -0.30), (-0.30, -0.20, -0.46), (0.10, -0.12, -0.58), (0.62, -0.74, -0.34), (-0.38, -0.78, -0.56), (0.08, -0.72, -0.78), (0.44, -1.36, -0.26), (-0.28, -1.24, -0.42), (0.06, -1.42, -0.56),
        (0.44, -0.18, 0.26), (0.58, -0.74, 0.34), (0.42, -1.26, 0.24), (0.1, -0.3, 0.0), (0.1, -1.2, 0.0)], bevel=0.035, panel=0.16)
    p.hull("accent", [(-0.10, -0.30, -0.66), (0.24, -0.30, -0.60), (0.28, -0.70, -0.76), (0.02, -0.94, -0.82), (-0.18, -0.70, -0.76), (0.0, -0.3, -0.5), (0.05, -0.85, -0.6)], bevel=0.015)
    return p

def shin():
    p = Piece("shin_l", True)
    p.rod("joint", (-0.44, 0, 0), (0.46, 0, 0), 0.31, 0.31, 14)
    p.rod("secondary", (0.44, 0, 0), (0.54, 0, 0), 0.25, 0.20, 12); p.rod("secondary", (-0.42, 0, 0), (-0.50, 0, 0), 0.25, 0.20, 12)
    p.rod("accent", (0.53, 0, 0), (0.56, 0, 0), 0.10, 0.10, 10)
    p.hull("joint", [(0.24, 0, -0.24), (-0.24, 0, -0.24), (0.24, 0, 0.30), (-0.24, 0, 0.30), (0.22, -1.5, -0.20), (-0.22, -1.5, -0.20), (0.22, -1.5, 0.26), (-0.22, -1.5, 0.26)], bevel=0.04)
    p.piston((0.20, -0.18, 0.42), (0.16, -1.5, 0.24), 0.08); p.piston((-0.20, -0.18, 0.42), (-0.16, -1.5, 0.24), 0.08)
    # Pantorrilla acampanada con tobera
    p.hull("primary", [(0.34, -0.26, 0.10), (-0.34, -0.26, 0.10), (0.58, -0.74, 0.30), (-0.50, -0.74, 0.30), (0.56, -1.18, 0.44), (-0.46, -1.18, 0.44), (0.30, -1.44, 0.40), (-0.26, -1.44, 0.40),
        (0.12, -0.34, 0.60), (-0.12, -0.34, 0.60), (0.24, -0.86, 1.02), (-0.20, -0.86, 1.02), (0.20, -1.24, 0.98), (-0.18, -1.24, 0.98)], bevel=0.04, panel=0.14)
    p.nozzle((0.02, -1.06, 0.86), (0.02, -1.40, 1.12), 0.20)
    # Aleta estabilizadora
    p.prism("primary", [(0.36, -0.46), (0.86, -0.30), (1.78, 0.06), (1.34, -0.52), (0.80, -0.98)], 0.48, 0.57, 0.05, rot=rotz(5), pivot=(0.5, -0.6, 0), bevel=0.014)
    p.prism("accent", [(1.12, -0.16), (1.82, 0.10), (1.40, -0.46)], 0.47, 0.585, 0.05, rot=rotz(5), pivot=(0.5, -0.6, 0), bevel=0.01)
    p.plate = "Plate_shin"
    # Rodillera en espolón y espinillera
    p.sym("primary", [(0, 0.66, -0.80), (0, 0.10, -0.92), (0, -0.30, -0.80), (0.30, 0.20, -0.58), (0.38, -0.08, -0.42), (0.26, -0.32, -0.46), (0.14, 0.40, -0.5), (0.3, 0.0, -0.3)], bevel=0.03, panel=0.08)
    p.sym("accent", [(0, 0.16, -0.95), (0, -0.16, -0.89), (0.12, 0.06, -0.82), (0.10, -0.12, -0.80), (0, 0, -0.7)], bevel=0.012)
    p.hull("primary", [(0.0, -0.34, -0.72), (0.36, -0.38, -0.46), (-0.36, -0.38, -0.46), (0.50, -0.80, -0.32), (-0.46, -0.80, -0.32), (0.0, -0.84, -0.76), (0.36, -1.40, -0.28), (-0.34, -1.40, -0.28), (0.0, -1.54, -0.62),
        (0.44, -0.78, 0.12), (-0.42, -0.78, 0.12), (0.32, -1.36, 0.10), (-0.30, -1.36, 0.10), (0.3, -0.42, 0.05), (-0.3, -0.42, 0.05)], bevel=0.035, panel=0.14)
    p.hull("secondary", [(0.40, -0.62, -0.42), (0.54, -0.86, -0.28), (0.40, -1.24, -0.34), (0.42, -0.64, 0.06), (0.52, -0.86, 0.08), (0.40, -1.2, 0.04), (0.2, -0.9, -0.1)], bevel=0.02)
    return p

def foot():
    p = Piece("foot_l", True)
    p.rod("joint", (-0.34, 0.02, 0), (0.34, 0.02, 0), 0.23, 0.23, 12)
    p.piston((0.0, 0.22, 0.34), (0.0, -0.18, 0.72), 0.08)
    p.sym("dark", [(0.36, -0.35, -0.55), (0.38, -0.35, 0.42), (0.34, -0.14, -0.55), (0.34, -0.10, 0.40)], bevel=0.03)
    # Garras: dos delante, una interior corta y espolón
    for x, l in ((0.27, 1.0), (-0.24, 0.94)):
        p.hull("dark", [(x + 0.20, -0.35, -0.36), (x - 0.20, -0.35, -0.36), (x + 0.19, -0.04, -0.44), (x - 0.19, -0.04, -0.44), (x + 0.17, -0.35, -1.22 * l), (x - 0.17, -0.35, -1.22 * l), (x + 0.12, -0.14, -1.14 * l), (x - 0.12, -0.14, -1.14 * l)], bevel=0.03)
        p.hull("primary", [(x + 0.17, -0.10, -0.52), (x - 0.17, -0.10, -0.52), (x + 0.12, 0.08, -0.56), (x - 0.12, 0.08, -0.56), (x + 0.13, -0.18, -1.08 * l), (x - 0.13, -0.18, -1.08 * l), (x, -0.04, -1.06 * l)], bevel=0.02)
        p.hull("accent", [(x + 0.15, -0.35, -1.18 * l), (x - 0.15, -0.35, -1.18 * l), (x + 0.10, -0.12, -1.16 * l), (x - 0.10, -0.12, -1.16 * l), (x, -0.35, -1.78 * l), (x, -0.27, -1.62 * l)], bevel=0.015)
    p.hull("dark", [(0.20, -0.35, 0.32), (-0.20, -0.35, 0.32), (0.16, -0.06, 0.36), (-0.16, -0.06, 0.36), (0.10, -0.35, 0.86), (-0.10, -0.35, 0.86), (0, -0.12, 0.78)], bevel=0.025)
    p.hull("accent", [(0.09, -0.35, 0.80), (-0.09, -0.35, 0.80), (0, -0.14, 0.78), (0, -0.35, 1.16)], bevel=0.012)
    # Empeine
    p.sym("primary", [(0.36, 0.04, -0.12), (0.40, -0.16, -0.40), (0.24, 0.22, -0.26), (0.22, 0.08, -0.72), (0, 0.30, -0.30), (0, 0.12, -0.86), (0.38, -0.16, 0.20), (0.3, 0.06, 0.16)], bevel=0.03, panel=0.08)
    p.sockets["Socket_FootFX_L"] = (0.0, -0.35, 0.0)
    return p

def upper_arm():
    p = Piece("upper_arm_l", True)
    p.rod("joint", (-0.40, 0, 0), (0.42, 0, 0), 0.38, 0.38, 14)
    p.hull("joint", [(0.22, 0, -0.22), (-0.22, 0, -0.22), (0.22, 0, 0.22), (-0.22, 0, 0.22), (0.18, -1.55, -0.18), (-0.18, -1.55, -0.18), (0.18, -1.55, 0.18), (-0.18, -1.55, 0.18)], bevel=0.04)
    p.piston((0.02, -0.28, 0.34), (0.02, -1.46, 0.26), 0.08)
    p.cable("dark", [(-0.18, -0.2, 0.26), (-0.28, -0.6, 0.32), (-0.2, -1.1, 0.26)], 0.045)
    p.hull("primary", [(0.34, -0.52, -0.32), (-0.30, -0.56, -0.34), (0.38, -0.88, -0.36), (-0.34, -0.92, -0.38), (0.28, -1.32, -0.28), (-0.26, -1.30, -0.28), (0.34, -0.54, 0.16), (-0.30, -0.56, 0.12), (0.38, -0.88, 0.20), (-0.34, -0.92, 0.16), (0.28, -1.28, 0.14), (-0.26, -1.28, 0.12)], bevel=0.035, panel=0.12)
    # Base de la hombrera
    p.hull("dark", [(-0.26, 0.42, -0.50), (0.74, 0.40, -0.52), (0.82, -0.26, -0.46), (0.40, -0.36, -0.42), (-0.26, 0.42, 0.52), (0.74, 0.40, 0.54), (0.82, -0.26, 0.48), (0.40, -0.36, 0.42)], bevel=0.04)
    p.plate = "Plate_pauldron"
    p.hull("primary", [(-0.44, 0.58, -0.56), (-0.40, 0.84, -0.36), (0.36, 1.00, -0.44), (0.98, 0.56, -0.62), (1.08, 0.04, -0.52), (0.92, -0.30, -0.40), (0.10, 0.36, -0.78), (0.70, 0.24, -0.80),
        (-0.44, 0.58, 0.54), (-0.40, 0.84, 0.40), (0.36, 1.02, 0.58), (0.98, 0.60, 0.74), (1.08, 0.06, 0.62), (0.92, -0.26, 0.46)], bevel=0.04, panel=0.16)
    p.hull("accent", [(0.18, 0.44, -0.80), (0.68, 0.36, -0.84), (0.84, 0.02, -0.76), (0.60, 0.00, -0.78), (0.2, 0.4, -0.66), (0.8, 0.0, -0.6)], bevel=0.015)
    # Plumas-ala: tres láminas escalonadas hacia atrás y afuera
    piv = (1.0, 0.3, 0.0)
    p.prism("primary", [(-0.62, 0.30), (-0.20, 0.72), (0.60, 0.98), (2.02, 1.62), (1.36, 0.76), (0.62, 0.30)], 1.02, 1.13, 0.05, rot=rotz(-14), pivot=piv, bevel=0.018, panel=0.3)
    p.prism("accent", [(1.18, 1.10), (2.06, 1.66), (1.52, 0.90)], 1.01, 1.145, 0.05, rot=rotz(-14), pivot=piv, bevel=0.01)
    p.prism("secondary", [(-0.56, 0.02), (-0.30, 0.34), (0.66, 0.46), (1.72, 0.74), (1.10, 0.16), (0.50, -0.12)], 1.12, 1.21, 0.05, rot=rotz(-4), pivot=piv, bevel=0.016, panel=0.3)
    p.prism("primary", [(-0.42, -0.26), (-0.28, 0.02), (0.56, 0.04), (1.32, 0.06), (0.80, -0.32), (0.28, -0.50)], 1.06, 1.15, 0.05, rot=rotz(8), pivot=piv, bevel=0.016)
    return p

def forearm():
    p = Piece("forearm_l", True)
    p.rod("joint", (-0.36, 0, 0), (0.38, 0, 0), 0.29, 0.29, 14)
    p.rod("secondary", (0.36, 0, 0), (0.44, 0, 0), 0.21, 0.17, 12); p.rod("secondary", (-0.34, 0, 0), (-0.41, 0, 0), 0.21, 0.17, 12)
    p.hull("joint", [(0.22, 0, -0.20), (-0.22, 0, -0.20), (0.22, 0, 0.22), (-0.22, 0, 0.22), (0.20, -1.40, -0.18), (-0.20, -1.40, -0.18), (0.20, -1.40, 0.18), (-0.20, -1.40, 0.18)], bevel=0.04)
    p.piston((-0.12, -0.12, 0.30), (-0.12, -1.3, 0.24), 0.07); p.piston((0.12, -0.12, 0.30), (0.12, -1.3, 0.24), 0.07)
    p.box("dark", (0.62, 0.14, 0.62), (0, -1.34, 0), top=(1.05, 1.05), bevel=0.03)
    # Mano con dedos
    p.box("dark", (0.40, 0.34, 0.46), (0, -1.56, -0.02), bot=(0.9, 0.95), bevel=0.03)
    for i in range(4):
        z = -0.21 + 0.13 * i
        p.box("joint", (0.13, 0.26, 0.10), (-0.20, -1.78, z), rot=rotz(-14), bevel=0.018)
        p.box("dark", (0.12, 0.22, 0.095), (-0.10, -1.95, z), rot=rotz(38), bevel=0.018)
    p.box("joint", (0.13, 0.28, 0.12), (0.20, -1.72, -0.22), rot=rotz(24), bevel=0.018)
    p.plate = "Plate_forearm"
    p.hull("primary", [(0.32, -0.10, -0.34), (-0.30, -0.12, -0.36), (0.50, -0.52, -0.46), (-0.44, -0.52, -0.46), (0.0, -0.48, -0.66), (0.44, -1.16, -0.40), (-0.38, -1.16, -0.40), (0.0, -1.24, -0.54),
        (0.30, -0.16, 0.30), (-0.28, -0.16, 0.30), (0.48, -0.54, 0.40), (-0.42, -0.54, 0.40), (0.40, -1.14, 0.30), (-0.36, -1.14, 0.30)], bevel=0.035, panel=0.16)
    p.prism("secondary", [(-0.30, -0.26), (0.30, -0.22), (0.96, 0.42), (0.62, -0.42), (0.34, -0.96), (-0.26, -1.02)], 0.46, 0.56, 0.08, bevel=0.018, panel=0.2)
    p.prism("accent", [(0.52, 0.02), (1.00, 0.46), (0.68, -0.30)], 0.455, 0.575, 0.05, bevel=0.01)
    p.box("dark", (0.05, 0.34, 0.30), (0.565, -0.62, -0.02), bevel=0.01)
    return p

def backpack():
    p = Piece("backpack")
    p.sym("dark", [(0.70, -0.72, -0.40), (0.80, 0.66, -0.40), (0.52, -0.66, 0.34), (0.60, 0.56, 0.30), (0.3, 0.8, 0.0)], bevel=0.05)
    p.sym("primary", [(0.50, 0.86, -0.34), (0.66, 0.52, -0.30), (0.40, 0.50, 0.50), (0.30, 0.84, 0.20), (0, 0.98, 0.0), (0, 0.42, 0.64), (0.2, 0.3, 0.5)], bevel=0.035, panel=0.1)
    p.sym("glow", [(0.07, 0.20, 0.44), (0.07, -0.26, 0.42), (0.05, 0.18, 0.40), (0.05, -0.2, 0.3)], bevel=0.0)
    p.box("joint", (0.30, 0.66, 0.12), (0, -0.03, 0.34), bevel=0.02)
    # Góndolas de propulsión
    p.hull("primary", [(0.32, 0.30, 0.16), (0.90, 0.34, 0.10), (0.98, -0.30, 0.10), (0.30, -0.80, 0.20), (0.88, -0.84, 0.18), (0.40, 0.12, 0.60), (0.84, 0.14, 0.56), (0.32, -0.40, 0.98), (0.90, -0.40, 0.96), (0.36, -0.84, 0.78), (0.86, -0.84, 0.76)], bevel=0.04, mirror=True, panel=0.12)
    p.nozzle((0.60, -0.50, 0.70), (0.60, -0.55, 1.28), 0.29, True)
    p.nozzle((0.60, -0.70, 0.36), (0.60, -1.12, 0.52), 0.17, True)
    p.cable("dark", [(0.30, 0.3, 0.40), (0.24, -0.1, 0.62), (0.32, -0.5, 0.6)], 0.05, True)
    p.rod("joint", (0.62, 0.42, 0.10), (1.02, 0.52, 0.12), 0.20, 0.18, 12, True, True)
    # Alas plegadas: abanico de plumas
    p.plate = "FoldFeathers"
    piv = (0.92, 0.45, 0.1)
    for ang, l, role, x in ((-16, 1.0, "primary", 0.90), (-40, 0.90, "secondary", 1.00), (-64, 0.74, "primary", 1.10)):
        poly = [(-0.12, 0.28), (0.02, 0.62), (0.42, 1.60 * l), (1.18, 2.95 * l), (0.98, 1.72 * l), (0.62, 0.66), (0.34, 0.24)]
        p.prism(role, poly, x, x + 0.09, 0.04, rot=rotz(ang), pivot=piv, bevel=0.016, mirror=True, panel=0.35)
        tip = [(0.76, 2.21 * l), (1.20, 2.99 * l), (1.09, 2.34 * l)]
        p.prism("accent", tip, x - 0.01, x + 0.105, 0.04, rot=rotz(ang), pivot=piv, bevel=0.01, mirror=True)
    p.sockets["Socket_ThrusterFX_L"] = (-0.6, -0.55, 1.3); p.sockets["Socket_ThrusterFX_R"] = (0.6, -0.55, 1.3)
    return p

def rifle():  # eje del cañón = -Y; -Z = arriba al apuntar
    p = Piece("rifle")
    p.sym("dark", [(0.18, 0.40, -0.30), (0.20, 0.36, 0.16), (0.20, -0.90, -0.34), (0.20, -0.96, 0.14), (0.12, 0.5, -0.1)], bevel=0.03)
    p.sym("primary", [(0.24, 0.16, -0.32), (0.26, 0.10, 0.02), (0.24, -0.72, -0.38), (0.26, -0.62, 0.02), (0.10, -0.86, -0.44), (0.1, 0.24, -0.42)], bevel=0.025, panel=0.1)
    p.box("accent", (0.545, 0.14, 0.28), (0, -0.28, -0.17), bevel=0.012)
    p.rod("joint", (0, -0.8, -0.10), (0, -2.06, -0.10), 0.095, 0.085, 12)
    p.rod("dark", (0, -0.86, -0.10), (0, -1.30, -0.10), 0.15, 0.13, 10)
    p.rod("dark", (0, -1.98, -0.10), (0, -2.38, -0.10), 0.13, 0.12, 10)
    for y in (-2.08, -2.20): p.box("joint", (0.30, 0.05, 0.12), (0, y, -0.10), bevel=0.0)
    p.sym("secondary", [(0.10, -0.90, 0.02), (0.12, -0.94, 0.12), (0.08, -1.76, -0.02), (0.08, -1.62, 0.12)], bevel=0.02)
    p.box("dark", (0.18, 0.34, 0.50), (0, -0.52, 0.36), bot=(0.9, 0.9), rot=rotx(-14), bevel=0.025)
    p.box("dark", (0.14, 0.52, 0.14), (0, -0.30, -0.50), bevel=0.02); p.box("glow", (0.09, 0.03, 0.09), (0, -0.57, -0.50), bevel=0.0)
    return p

def cannon():
    p = Piece("cannon")
    p.rod("joint", (0, 0.30, 0), (0, -2.7, 0), 0.19, 0.17, 14)
    p.sym("dark", [(0.34, 0.36, -0.22), (0.34, 0.36, 0.22), (0.38, -0.96, -0.26), (0.38, -0.96, 0.26), (0.20, 0.42, -0.36), (0.2, 0.42, 0.36), (0.22, -1.0, -0.40), (0.22, -1.0, 0.40)], bevel=0.035)
    p.hull("primary", [(0.24, 0.22, -0.42), (0.44, 0.18, -0.18), (0.48, -0.80, -0.20), (0.26, -0.88, -0.48), (0.42, 0.16, 0.20), (0.46, -0.72, 0.22), (0.2, -0.3, 0.0)], bevel=0.025, mirror=True, panel=0.1)
    p.rod("accent", (0, -1.02, 0), (0, -1.14, 0), 0.32, 0.32, 14)
    p.rod("dark", (0, -1.14, 0), (0, -1.74, 0), 0.28, 0.24, 14)
    for i in range(4): p.rod("joint", (0, -1.24 - 0.13 * i, 0), (0, -1.29 - 0.13 * i, 0), 0.31, 0.31, 12)
    p.rod("dark", (0, -2.44, 0), (0, -2.98, 0), 0.25, 0.29, 12)
    p.rod("glow", (0, -2.96, 0), (0, -2.995, 0), 0.17, 0.17, 12)
    p.piston((0.26, -0.96, 0.24), (0.20, -2.46, 0.14), 0.055); p.piston((-0.26, -0.96, 0.24), (-0.20, -2.46, 0.14), 0.055)
    return p

# ------------------------------------------------------------------
def ambient(piece, rays=28, dist=0.9):
    """Oclusión por vértice contra toda la pieza (canal B)."""
    verts, polys = [], []
    for b in piece.groups.values():
        b.verts.index_update(); o = len(verts)
        verts += [v.co.copy() for v in b.verts]; polys += [[o + v.index for v in f.verts] for f in b.faces]
    tree = BVHTree.FromPolygons(verts, polys)
    dirs = []
    for i in range(rays):
        z = 1 - (i + 0.5) / rays; a = i * 2.399963; r = math.sqrt(1 - z * z); dirs.append(Vector((r * math.cos(a), r * math.sin(a), z)))
    for b in piece.groups.values():
        lay = b.loops.layers.float_color["Col"]
        for f in b.faces:
            n = f.normal; q = Vector((0, 0, 1)).rotation_difference(n); c = f.calc_center_median()
            for l in f.loops:
                o = l.vert.co.lerp(c, 0.12) + n * 0.012; occ = 0.0
                for d in dirs:
                    h = tree.ray_cast(o, q @ d, dist)
                    if h[0] is not None: occ += 1.0 - h[3] / dist * 0.7
                col = l[lay]; l[lay] = (col[0], 0.0, max(0.0, 1.0 - occ / rays), 1.0)

def export(piece):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    MATS.clear()
    for r in ROLES: MATS[r] = bpy.data.materials.new("glow" if r == "glow" else "hull_" + r)
    for b in piece.groups.values(): b.normal_update()
    ambient(piece)
    root = bpy.data.objects.new(piece.name, None); bpy.context.scene.collection.objects.link(root)
    tris = 0
    for name, b in piece.groups.items():
        me = bpy.data.meshes.new(name)
        for r in ROLES: me.materials.append(MATS[r])
        b.to_mesh(me); tris += sum(len(f.verts) - 2 for f in b.faces)
        me.color_attributes.active_color = me.color_attributes["Col"]; me.color_attributes.render_color_index = 0
        ob = bpy.data.objects.new(name, me); ob.parent = root; bpy.context.scene.collection.objects.link(ob)
    for s, pos in piece.sockets.items():
        e = bpy.data.objects.new(s, None); e.location = g2b(pos); e.parent = root; bpy.context.scene.collection.objects.link(e)
    path = os.path.join(OUT, piece.name + ".glb")
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(path), export_format='GLB', export_yup=True, export_apply=True, export_animations=False,
        export_vertex_color='ACTIVE', export_all_vertex_colors=True, export_texcoords=False, export_materials='EXPORT')
    print("%-14s %5d tris  %s" % (piece.name, tris, ",".join(piece.groups)))
    return tris

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    total = 0
    for fn in (head, torso, pelvis, thigh, shin, foot, upper_arm, forearm, backpack, rifle, cannon):
        pc = fn(); t = export(pc); total += t * (2 if pc.left else 1)
    print("TOTAL en pantalla:", total)
