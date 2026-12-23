"""Los otros seis mechas en Blender (diseños originales). Usa las primitivas de gv3_build.

Uso:  python3 tools/blender/mechs_build.py art/models [id ...]
Reparto de género (inspiración, no copia): SR-5 y KAGE = héroe estilizado de anime militar;
TITÁN-01 e IGNIS = coloso industrial con reactor; TITÁN-V y M-9 = piezas de vehículo a la vista.
Medidas = las del esqueleto de cada chasis en ChassisBuilder (mismos pivotes).
Ranuras extra: skirt_l (faldón que levanta el muslo), nozzle_l (tobera orientable),
artillery y pod (M-9). Las piezas _l se modelan con "afuera" = +o y Godot espeja la derecha.
"""
import sys, os, math
import bpy, bmesh
from mathutils import Vector, Matrix
import gv3_build as G
from gv3_build import Piece, rotz, rotx

G.ROLES += [r for r in ("tire", "glass") if r not in G.ROLES]

def loft(p, role, rings, bevel=0.03, panel=0.0, mirror=False):
    """Volumen por secciones octogonales: (y, x0, x1, z0, z1[, chaflán]). Admite cinturas y campanas."""
    for sgn in ((1, -1) if mirror else (1,)):
        b = bmesh.new(); rs = []
        for r in rings:
            y, x0, x1, z0, z1 = r[:5]; c = (r[5] if len(r) > 5 else 0.26) * min(x1 - x0, z1 - z0)
            pts = [(x0 + c, z0), (x1 - c, z0), (x1, z0 + c), (x1, z1 - c), (x1 - c, z1), (x0 + c, z1), (x0, z1 - c), (x0, z0 + c)]
            rs.append([b.verts.new(p._pt((x * sgn, y, z))) for x, z in pts])
        b.faces.new(rs[0]); b.faces.new(rs[-1][::-1])
        for a, c in zip(rs, rs[1:]):
            for i in range(8): b.faces.new([a[i], c[i], c[(i + 1) % 8], a[(i + 1) % 8]])
        p._finish(b, role, bevel, panel)

def wheel(p, x0, x1, y, z, r, mirror=False, hub="secondary"):
    m = (x0 + x1) / 2; w = x1 - x0
    p.rod("tire", (x0 + w * .12, y, z), (x1 - w * .12, y, z), r, r, 18, True, mirror)
    p.rod("tire", (x0, y, z), (x1, y, z), r * .9, r * .9, 18, True, mirror)
    for i in range(12):
        a = math.tau * i / 12; s = r * 1.03
        p.box("tire", (w * .8, r * .13, r * .2), (m, y + math.cos(a) * s, z + math.sin(a) * s), rot=rotx(math.degrees(a)), bevel=0.0) if not mirror else None
    p.rod(hub, (x0 + w * .1, y, z), (x1 + w * .06, y, z), r * .56, r * .48, 12, True, mirror)
    p.rod("accent", (x1, y, z), (x1 + w * .14, y, z), r * .2, r * .16, 8, True, mirror)

def bolts(p, role, pts, r=0.035, d=(0, 0, -0.03), mirror=False):
    for q in pts: p.rod(role, q, tuple(q[i] + d[i] for i in range(3)), r, r * .8, 6, True, mirror)

class Dim:
    def __init__(s, **k): s.__dict__.update(k)

# ---------------------------------------------------------------- bastidores comunes
def f_thigh(D):
    p = Piece("thigh_l", True); w, l, d = D.thigh[0], D.tl, D.thigh[2]
    p.rod("joint", (-w * .34, 0, 0), (w * .44, 0, 0), w * .34, w * .34, 14)
    p.hull("joint", [(sx * w * .22, y, sz * d * .2) for sx in (-1, 1) for sz in (-1, 1) for y in (0, -l * .98)], bevel=.03)
    for s in (-1, 1): p.piston((s * w * .17, -l * .06, d * .38), (s * w * .18, -l * .92, d * .32), w * .09)
    p.cable("dark", [(0, -l * .03, d * .36), (w * .03, -l * .33, d * .46), (0, -l * .65, d * .40), (0, -l * .92, d * .26)], w * .05)
    return p
def f_shin(D):
    p = Piece("shin_l", True); w, l, d = D.shin[0], D.sl, D.shin[2]
    p.rod("joint", (-w * .38, 0, 0), (w * .4, 0, 0), w * .28, w * .28, 14)
    p.rod("secondary", (w * .38, 0, 0), (w * .48, 0, 0), w * .22, w * .17, 12); p.rod("accent", (w * .47, 0, 0), (w * .5, 0, 0), w * .09, w * .09, 8)
    p.rod("secondary", (-w * .36, 0, 0), (-w * .44, 0, 0), w * .22, w * .17, 12)
    p.hull("joint", [(sx * w * .2, y, sz * d * .18) for sx in (-1, 1) for sz in (-1, 1) for y in (0, -l * .98)], bevel=.03)
    for s in (-1, 1): p.piston((s * w * .17, -l * .1, d * .32), (s * w * .14, -l * .95, d * .2), w * .07)
    return p
def f_foot(D):
    p = Piece("foot_l", True); w = D.foot[0]
    p.rod("joint", (-w * .3, .02, 0), (w * .3, .02, 0), w * .2, w * .2, 12)
    p.piston((0, .2, D.foot[2] * .16), (0, -D.foot[1] * .5, D.foot[2] * .33), w * .065)
    p.sockets["Socket_FootFX_L"] = (0, -D.foot[1], 0)
    return p
def f_upper(D):
    p = Piece("upper_arm_l", True); w, l, d = D.upper[0], D.ul, D.upper[2]
    p.rod("joint", (-w * .54, 0, 0), (w * .56, 0, 0), w * .5, w * .5, 14)
    p.hull("joint", [(sx * w * .26, y, sz * d * .24) for sx in (-1, 1) for sz in (-1, 1) for y in (0, -l * .97)], bevel=.03)
    p.piston((0, -l * .18, d * .42), (0, -l * .92, d * .32), w * .1)
    p.cable("dark", [(-w * .24, -l * .12, d * .3), (-w * .38, -l * .4, d * .4), (-w * .26, -l * .72, d * .3)], w * .06)
    return p
def f_fore(D):
    p = Piece("forearm_l", True); w, l, d, h = D.fore[0], D.fl, D.fore[2], D.hand
    p.rod("joint", (-w * .38, 0, 0), (w * .4, 0, 0), w * .3, w * .3, 14)
    p.rod("secondary", (w * .38, 0, 0), (w * .47, 0, 0), w * .22, w * .17, 12)
    p.hull("joint", [(sx * w * .23, y, sz * d * .2) for sx in (-1, 1) for sz in (-1, 1) for y in (0, -l * 1.02)], bevel=.03)
    for s in (-1, 1): p.piston((s * w * .13, -l * .08, d * .28), (s * w * .13, -l * .95, d * .22), w * .07)
    y = -l - .2 * h
    p.box("dark", (.42 * h, .34 * h, .48 * h), (0, y, -.02), bot=(.9, .95), bevel=.03)
    for i in range(4):
        z = (-.21 + .13 * i) * h
        p.box("joint", (.13 * h, .26 * h, .10 * h), (-.20 * h, y - .22 * h, z), rot=rotz(-14), bevel=.014)
        p.box("dark", (.12 * h, .22 * h, .095 * h), (-.10 * h, y - .39 * h, z), rot=rotz(38), bevel=.014)
    p.box("joint", (.13 * h, .28 * h, .12 * h), (.2 * h, y - .16 * h, -.22 * h), rot=rotz(24), bevel=.014)
    return p
def f_torso(D, ribs=4):
    p = Piece("torso"); w, h, d = D.waist; cy0 = D.cy - D.chest[1] * .5; top = cy0 + .15
    for i in range(ribs):
        y = .06 + (top - .06) * i / (ribs - 1); k = .86 + .16 * abs(i / (ribs - 1) - .45) * 2
        loft(p, "joint" if i % 2 else "dark", [(y - .1, -w * .42 * k, w * .42 * k, -d * .44, d * .46), (y + .1, -w * .42 * k, w * .42 * k, -d * .44, d * .46)], bevel=.025)
    p.piston((w * .42, .0, -d * .16), (w * .54, top + .05, -d * .2), w * .06, True); p.piston((w * .4, .0, d * .32), (w * .52, top + .05, d * .36), w * .055, True)
    p.cable("dark", [(w * .2, 0, -d * .48), (w * .28, top * .35, -d * .58), (w * .28, top * .7, -d * .6), (w * .22, top, -d * .56)], .045, True)
    p.rod("joint", (0, -.4, 0), (0, .12, 0), w * .24, w * .3, 14)  # columna: entra en la pelvis, sin hueco al girar la cintura
    x0, x1, r = D.chest[0] * .34, D.sx - .08, D.upper[0] * .46
    p.rod("joint", (x0, D.sy, .03), (x1, D.sy, 0), r, r * .86, 14, True, True); p.rod("dark", (D.chest[0] * .47, D.sy, .02), (D.chest[0] * .47 + .18, D.sy, .02), r * 1.25, r * 1.2, 14, True, True)
    p.rod("joint", (0, D.ny - .35, .04), (0, D.ny + .1, .02), D.head[0] * .32, D.head[0] * .28, 14)
    return p
def f_pelvis(D):
    p = Piece("pelvis"); w, h, d = D.pelvis
    loft(p, "dark", [(.36 * h, -w * .27, w * .27, -d * .32, d * .34), (-.1 * h, -w * .3, w * .3, -d * .32, d * .34), (-.62 * h, -w * .16, w * .16, -d * .22, d * .24)], bevel=.04)
    r = D.thigh[0] * .3
    p.rod("joint", (w * .16, -.2, 0), (D.hx + D.thigh[0] * .1, -.2, 0), r, r * .9, 14, True, True); p.rod("dark", (D.hx - D.thigh[0] * .42, -.2, 0), (D.hx - D.thigh[0] * .3, -.2, 0), r * 1.22, r * 1.22, 14, True, True)
    p.cable("dark", [(w * .16, .2 * h, d * .36), (w * .27, 0, d * .42), (w * .3, -.3 * h, d * .32)], .045, True)
    return p
def f_nozzle(r, ring="dark"):
    p = Piece("nozzle_l", True)
    p.rod("joint", (-r * .95, 0, -r * .2), (r * .95, 0, -r * .2), r * .8, r * .8, 12)
    p.nozzle((0, 0, -r * .2), (0, 0, r * 1.75), r * 1.22)
    for i in range(6):
        a = math.tau * i / 6 + .5; p.box(ring, (r * .26, r * .2, r * 1.0), (math.cos(a) * r * 1.2, math.sin(a) * r * 1.2, r * 1.0), rot=rotz(math.degrees(a)), bevel=.0)
    return p

# ---------------------------------------------------------------- SR-5 CENTELLA · esgrimista eléctrico
def sr5():
    D = Dim(thigh=(.82, 1.85, .95), tl=1.85, shin=(.95, 1.75, 1.1), sl=1.75, foot=(.95, .32, 1.9), waist=(1.2, .8, .95), chest=(2.5, 1.35, 1.6), cy=1.45, ny=2.4,
        head=(.8, .72, .9), sx=1.85, sy=1.8, upper=(.62, 1.4, .68), ul=1.6, fore=(.8, 1.4, .88), fl=1.4, hand=.85, pelvis=(1.9, .7, 1.3), hx=.78)
    out = []
    p = Piece("head"); out.append(p)  # careta de esgrima con rayo como penacho
    p.rod("joint", (0, -.1, .02), (0, .2, 0), .2, .17)
    p.sym("dark", [(.25, .12, -.3), (.29, .56, -.34), (.27, .12, .3), (.28, .58, .36)], bevel=.025)
    p.sym("primary", [(0, .58, -.86), (.17, .62, -.6), (.33, .58, -.2), (.35, .46, .2), (0, .5, .72), (.24, .46, .6), (0, .82, -.36), (.15, .82, -.2), (.2, .84, .28), (0, .9, .34)], bevel=.025, panel=.06)
    p.sym("dark", [(0, .54, -.80), (0, .08, -.60), (.2, .5, -.52), (.15, .06, -.42), (.27, .46, -.2), (.2, .1, -.1)], bevel=.02)
    for i in range(3):
        y = .46 - .11 * i; p.sym("glow" if i == 0 else "joint", [(0, y, -.83 + .06 * i), (0, y - .045, -.82 + .06 * i), (.24 - .03 * i, y + .05, -.40), (.24 - .03 * i, y, -.40), (0, y, -.5)], bevel=0)
    p.rod("secondary", (.3, .42, .1), (.42, .42, .1), .13, .1, 12, True, True); p.rod("glow", (.41, .42, .1), (.44, .42, .1), .06, .06, 8, True, True)
    p.plate = "Plate_crest"
    p.prism("accent", [(-.5, .74), (-.1, 1.0), (.42, 1.12), (.34, 1.3), (1.0, 1.5), (.92, 1.66), (1.7, 1.86), (1.12, 1.4), (1.2, 1.28), (.6, 1.02), (.66, .92), (.2, .8)], -.04, .04, 0, bevel=.012)
    p.prism("primary", [(.1, .36), (.1, .5), (.7, .7), (1.3, .72), (.7, .48)], .38, .43, .05, rot=rotz(-20), pivot=(.38, .4, 0), bevel=.012, mirror=True)

    p = f_torso(D); out.append(p)
    p.sym("dark", [(.55, .82, -.5), (.9, 1.2, -.5), (1.02, 2.0, -.34), (.4, 2.16, -.44), (.55, .82, .55), (.95, 1.2, .62), (1.0, 2.0, .58), (.4, 2.2, .56)], bevel=.04)
    p.hull("secondary", [(.92, .95, -.2), (1.16, 1.4, -.28), (1.18, 1.45, .44), (.9, .95, .46), (1.18, 1.95, -.2), (1.18, 1.98, .42), (.8, 1.8, .1)], bevel=.03, mirror=True, panel=.1)
    p.sym("secondary", [(.3, 2.1, -.7), (.28, 2.42, -.56), (.7, 2.3, -.1), (.62, 2.56, .4), (.8, 2.1, .3), (.4, 2.2, .6)], bevel=.03)
    p.sym("accent", [(0, .78, -.92), (0, .4, -.7), (.13, .8, -.74), (.08, .44, -.58), (0, .6, -.5)], bevel=.012)
    p.plate = "Plate_chest"
    p.hull("primary", [(.1, .98, -1.02), (.1, 1.1, -1.12), (.44, 1.5, -1.0), (.1, 2.0, -.98), (.5, 2.14, -.72), (1.24, 2.1, -.36), (1.44, 1.74, -.34), (1.0, 1.24, -.72), (.5, 1.0, -.9), (.1, 1.1, -.6), (.1, 2.0, -.5), (1.2, 2.0, 0), (1.4, 1.7, 0), (.9, 1.3, -.3)], bevel=.03, mirror=True, panel=.12)
    p.hull("accent", [(.62, 1.98, -.86), (1.2, 1.94, -.5), (1.3, 1.76, -.5), (.5, 1.72, -.98), (.8, 1.8, -.5)], bevel=.012, mirror=True)
    for s, r, z in ((.40, "secondary", -1.02), (.30, "joint", -1.10), (.21, "glow", -1.15)):  # núcleo en rombo
        p.sym(r, [(0, 1.5 + s, z), (0, 1.5 - s, z), (s * .86, 1.5, z), (0, 1.5 + s * .8, z + .3), (0, 1.5 - s * .8, z + .3), (s * .7, 1.5, z + .3)], bevel=.012)

    p = f_pelvis(D); out.append(p)
    p.sym("primary", [(0, .24, -.7), (0, -.2, -.92), (0, -.95, -.72), (.2, .22, -.56), (.24, -.2, -.72), (.06, -.9, -.6), (.12, .1, -.4)], bevel=.02, panel=.05)
    p.sym("accent", [(0, -.05, -.93), (0, -.7, -.85), (.05, -.1, -.88), (.03, -.66, -.8), (0, -.4, -.7)], bevel=0)
    p.plate = "Plate_skirt"
    for a, l, r in ((14, 1.5, "primary"), (30, 1.15, "secondary")):  # colas de casaca
        p.prism(r, [(-.2, .24), (.34, .26), (.8, -.5 * l), (1.04, -1.35 * l), (.44, -.8 * l), (-.06, -.4 * l)], 1.0, 1.08, .06, rot=rotz(a), pivot=(1.0, .2, 0), bevel=.014, mirror=True, panel=.2)
    q = Piece("skirt_l", True); out.append(q)
    q.hull("primary", [(-.18, .1, -.04), (.3, .1, -.02), (.42, -.5, -.2), (.12, -1.02, -.3), (-.2, -.45, -.22), (-.16, .05, .08), (.28, .05, .1), (.38, -.5, -.08), (.1, -.96, -.18)], bevel=.02, panel=.08)
    q.hull("accent", [(.0, -.55, -.27), (.2, -.55, -.26), (.12, -.94, -.32), (.1, -.7, -.15)], bevel=.0)

    p = f_thigh(D); out.append(p); p.plate = "Plate_thigh"
    loft(p, "primary", [(-.2, -.26, .44, -.46, .2), (-.75, -.32, .48, -.62, .26), (-1.25, -.24, .38, -.48, .2), (-1.55, -.18, .3, -.36, .14)], panel=.14)
    p.hull("accent", [(.44, -.3, -.3), (.52, -.72, -.36), (.36, -1.4, -.2), (.44, -.34, .04), (.5, -.72, .1), (.3, -.8, -.1)], bevel=.012)
    p = f_shin(D); out.append(p)
    loft(p, "primary", [(-.25, -.28, .3, -.1, .36), (-.62, -.34, .38, -.1, .66), (-1.1, -.26, .3, -.1, .46), (-1.62, -.2, .22, -.08, .24)], panel=.12)
    wheel(p, .34, .56, -.72, .46, .52)  # media rueda de la moto en la pantorrilla
    p.rod("glow", (.55, -.72, .46), (.585, -.72, .46), .36, .36, 16); p.rod("secondary", (.56, -.72, .46), (.61, -.72, .46), .29, .26, 14)
    p.prism("accent", [(.55, -1.0), (1.35, -1.25), (.98, -1.42), (1.5, -1.72), (.5, -1.36)], -.02, .05, .0, bevel=.01)
    p.plate = "Plate_shin"
    p.sym("primary", [(0, 1.02, -.62), (0, .1, -.84), (0, -.34, -.7), (.2, .2, -.5), (.27, -.1, -.38), (.18, -.3, -.4), (.08, .6, -.5), (.2, 0, -.2)], bevel=.022, panel=.06)  # rodilla en aguja
    p.sym("primary", [(0, -.36, -.66), (.26, -.4, -.4), (.33, -.8, -.28), (0, -.85, -.68), (.2, -1.62, -.2), (0, -1.72, -.46), (.28, -.8, .0), (.18, -1.5, .0)], bevel=.025, panel=.1)
    p.sym("glow", [(0, -.6, -.70), (0, -1.3, -.625), (.035, -.6, -.67), (.03, -1.3, -.6), (0, -.9, -.5)], bevel=0)
    p = f_foot(D); out.append(p)  # punta única y tacón
    p.sym("dark", [(.3, -.32, -.4), (.28, -.08, -.4), (.26, -.32, .3), (.2, -.06, .3), (.14, -.32, -1.2), (.1, -.16, -1.1)], bevel=.025)
    p.sym("primary", [(.3, 0, -.1), (.32, -.16, -.4), (0, .26, -.2), (.16, -.02, -.8), (0, .04, -.9), (.08, -.18, -1.25), (.28, -.1, .16), (.16, .12, .1)], bevel=.022, panel=.06)
    p.sym("accent", [(.1, -.32, -1.18), (.07, -.14, -1.15), (0, -.32, -1.72), (0, -.22, -1.55)], bevel=.012)
    p.sym("secondary", [(.12, -.1, .3), (.1, .14, .3), (.05, -.32, .86), (.05, -.2, .78), (0, .1, .5)], bevel=.015)

    p = f_upper(D); out.append(p)
    loft(p, "primary", [(-.5, -.26, .3, -.32, .14), (-.95, -.3, .34, -.36, .18), (-1.35, -.22, .26, -.28, .12)], panel=.09)
    p.plate = "Plate_pauldron"
    p.hull("primary", [(-.34, .5, -.42), (-.3, .7, 0), (.4, .66, -.36), (.78, .24, -.5), (.72, -.14, -.36), (.16, .34, -.6), (-.34, .5, .42), (.4, .66, .4), (.78, .26, .54), (.72, -.12, .4), (.16, .34, .6)], bevel=.03, panel=.1)
    for a, s, r in ((-30, 1.0, "accent"), (-4, .78, "secondary")):  # hombrera en rayo
        p.prism(r, [(-.3, .1), (-.08, .56 * s), (.42, .72 * s), (.36, .98 * s), (1.0, 1.2 * s), (.94, 1.46 * s), (1.9, 2.0 * s), (1.24, 1.06 * s), (1.32, .86 * s), (.74, .5 * s), (.8, .3 * s), (.3, .02)], .74, .81, .0, rot=rotz(a), pivot=(.74, .15, 0), bevel=.012)
    p = f_fore(D); out.append(p)
    for i in range(3):  # bobinas
        y = -.44 - .24 * i; p.rod("dark", (0, y, 0), (0, y - .15, 0), .42 - .03 * i, .42 - .03 * i, 14); p.rod("glow", (0, y - .15, 0), (0, y - .22, 0), .37 - .03 * i, .37 - .03 * i, 14)
    p.plate = "Plate_forearm"
    p.hull("primary", [(.3, -.05, -.3), (.46, -.45, -.34), (.4, -1.24, -.24), (.3, -.05, .26), (.46, -.45, .32), (.4, -1.2, .22), (.56, -.7, 0), (.2, -.6, 0)], bevel=.022, panel=.1)
    p.prism("primary", [(-.5, -.1), (0, .46), (.5, -.1), (.36, -1.5), (0, -2.05), (-.36, -1.5)], .52, .62, .12, bevel=.02, panel=.3)
    p.prism("glow", [(-.05, -.2), (.05, -.2), (.05, -1.4), (-.05, -1.4)], .6, .64, 0, bevel=0)
    p.prism("accent", [(-.16, -.5), (.24, -.2), (.5, .3), (1.3, .86), (.72, .02), (.8, -.1), (.3, -.7)], .5, .56, 0, bevel=.01)

    p = Piece("backpack"); out.append(p)
    loft(p, "dark", [(-.7, -.42, .42, -.3, .24), (.1, -.56, .56, -.32, .34), (.66, -.4, .4, -.3, .2)], bevel=.04)
    p.sym("glow", [(0, .5, .36), (0, -.4, .34), (.07, .05, .38), (0, 0, .2)], bevel=0)
    p.sym("primary", [(.3, .8, -.2), (.2, .5, .4), (.5, .4, .1), (0, .9, 0), (0, .5, .46)], bevel=.025)
    p.plate = "FoldFeathers"
    for a, l, y, r in ((-22, 1.0, .4, "primary"), (-46, .82, .3, "secondary"), (-150, .95, -.1, "primary"), (-128, .7, 0, "secondary")):  # cuatro alas de libélula
        R = rotz(a); pv = (.55, y, .1)
        p.prism(r, [(-.06, y), (.02, y + .5), (.3, y + 1.8 * l), (.75, y + 3.3 * l), (.72, y + 1.9 * l), (.44, y + .6), (.2, y)], .52, .58, .03, rot=R, pivot=pv, bevel=.012, mirror=True, panel=.3)
        p.prism("glow", [(.1, y + .7), (.33, y + 1.8 * l), (.7, y + 3.0 * l), (.42, y + 1.8 * l), (.17, y + .7)], .505, .595, 0, rot=R, pivot=pv, bevel=0, mirror=True)
    out.append(f_nozzle(.26))
    return out + guns(.85, "aguja")

# ---------------------------------------------------------------- TITÁN-V · caballero camión
def titan_v():
    D = Dim(thigh=(1.25, 1.55, 1.35), tl=1.55, shin=(1.45, 1.6, 1.6), sl=1.6, foot=(1.55, .45, 2.4), waist=(2.0, .8, 1.4), chest=(3.8, 1.9, 2.3), cy=1.6, ny=2.75,
        head=(.95, .7, 1.0), sx=2.75, sy=1.95, upper=(.95, 1.35, 1.0), ul=1.55, fore=(1.2, 1.4, 1.25), fl=1.4, hand=1.15, pelvis=(2.8, 1.0, 1.8), hx=1.15)
    out = []
    p = Piece("head"); out.append(p)  # gran yelmo con visera en T y arco de defensa
    p.rod("joint", (0, -.15, 0), (0, .2, 0), .3, .28)
    loft(p, "primary", [(.02, -.38, .38, -.46, .42), (.45, -.46, .46, -.56, .46), (.8, -.42, .42, -.5, .42), (1.0, -.26, .26, -.3, .3)], panel=.12)
    p.sym("dark", [(.32, .62, -.56), (.32, .42, -.60), (0, .64, -.70), (0, .4, -.72), (.3, .5, -.3)], bevel=.01); p.sym("dark", [(.08, .5, -.70), (.08, .02, -.56), (.05, .5, -.4), (.05, .05, -.4)], bevel=.01)
    p.sym("glow", [(.28, .56, -.60), (.28, .48, -.61), (0, .57, -.73), (0, .47, -.74), (0, .5, -.5)], bevel=0)
    p.sym("secondary", [(.44, .7, -.5), (.46, .82, -.3), (0, .84, -.72), (0, .7, -.74), (.4, .8, .1), (0, .9, -.2)], bevel=.02)
    for i in range(3): p.box("joint", (.05, .26, .05), (.15 + .09 * i, .22, -.55 + .02 * i), bevel=0); p.box("joint", (.05, .26, .05), (-.15 - .09 * i, .22, -.55 + .02 * i), bevel=0)
    p.plate = "Plate_crest"
    p.prism("accent", [(-.62, .86), (-.5, 1.12), (.1, 1.34), (.62, 1.16), (.6, .7), (.4, .9), (-.2, 1.0)], -.09, .09, .1, bevel=.025)

    p = f_torso(D); out.append(p)
    loft(p, "dark", [(.7, -1.3, 1.3, -.85, .95), (1.4, -1.7, 1.7, -.95, 1.05), (2.45, -1.55, 1.55, -.8, 1.0)], bevel=.06)
    loft(p, "secondary", [(1.0, 1.45, 1.86, -.6, .8), (1.7, 1.55, 1.98, -.75, .95), (2.4, 1.4, 1.84, -.6, .85)], mirror=True, panel=.2)
    for i in range(7): p.box("joint", (.13, .82, .16), (-.72 + .24 * i, 1.05, -1.33), rot=rotx(-8), bevel=.02)  # rastrillo de castillo
    p.box("dark", (1.9, .95, .3), (0, 1.05, -1.14), bevel=.03)
    p.sym("secondary", [(1.05, 1.56, -1.36), (1.0, 1.62, -1.1), (0, 1.7, -1.52), (0, 1.52, -1.5), (1.05, 1.46, -1.3), (0, 1.5, -1.1), (.9, 1.5, -1)], bevel=.025)
    for s in (1, -1):
        p.box("dark", (.62, .42, .2), (1.28 * s, 1.06, -1.2), bevel=.03); p.box("glow", (.46, .13, .08), (1.28 * s, 1.14, -1.31), bevel=0); p.box("glow", (.46, .1, .08), (1.28 * s, .97, -1.31), bevel=0)
    p.sym("dark", [(.6, 2.4, -.7), (.7, 2.8, -.4), (.95, 2.4, .5), (.75, 2.9, .5)], bevel=.04)
    p.plate = "Plate_chest"
    p.hull("primary", [(.08, 1.72, -1.5), (.08, 2.5, -1.08), (1.3, 2.62, -.8), (1.9, 2.3, -.66), (1.82, 1.6, -1.12), (.9, 1.62, -1.42), (.1, 1.72, -.9), (.1, 2.5, -.6), (1.8, 2.4, -.2), (1.8, 1.6, -.6)], bevel=.05, mirror=True, panel=.2)
    p.hull("glass", [(.24, 1.86, -1.46), (.24, 2.26, -1.24), (1.34, 2.3, -1.03), (1.44, 1.84, -1.28), (.3, 2, -1.1), (1.3, 2, -.9)], bevel=.0, mirror=True)
    p.sym("accent", [(1.78, .62, -1.3), (1.78, .36, -1.34), (0, .66, -1.56), (0, .34, -1.6), (1.6, .6, -.95), (0, .5, -1.0), (1.7, .4, -1.0)], bevel=.04)  # parachoques
    bolts(p, "dark", [(.4, .5, -1.53), (.9, .5, -1.47), (1.4, .5, -1.4)], .06, (0, 0, -.05), True)

    p = f_pelvis(D); out.append(p)
    p.sym("accent", [(0, .3, -1.02), (.34, .28, -.9), (.36, -.4, -1.0), (0, -.9, -.96), (0, -.3, -1.2), (.2, 0, -.6)], bevel=.03)
    p.plate = "Plate_skirt"
    loft(p, "secondary", [(.4, 1.5, 1.76, -.6, .6), (-.4, 1.62, 1.9, -.8, .8), (-1.05, 1.66, 1.9, -.6, .6)], mirror=True, panel=.22)
    p.sym("primary", [(.9, .3, .9), (.8, -.9, 1.16), (.9, .3, .7), (.8, -.9, .94)], bevel=.04, panel=.2)
    q = Piece("skirt_l", True); out.append(q)
    q.hull("primary", [(-.34, .16, -.05), (.48, .16, -.03), (.62, -.9, -.26), (-.3, -.95, -.28), (-.32, .12, .16), (.46, .12, .16), (.58, -.88, -.04), (-.28, -.9, -.04)], bevel=.035, panel=.16)
    for i in range(3): q.box("accent" if i % 2 == 0 else "dark", (.86, .1, .06), (.12, -.62 - .1 * i, -.24 - .02 * i), bevel=0)

    p = f_thigh(D); out.append(p); p.plate = "Plate_thigh"
    loft(p, "primary", [(-.14, -.44, .66, -.66, .3, .2), (-.8, -.5, .72, -.74, .36, .2), (-1.3, -.44, .62, -.6, .28, .2)], bevel=.045, panel=.2)
    p.box("secondary", (.7, .5, .12), (.1, -.72, -.76), bevel=.03)
    p = f_shin(D); out.append(p)
    loft(p, "primary", [(-.28, -.48, .5, -.2, .6, .2), (-.8, -.6, .58, -.3, .8, .2), (-1.55, -.64, .62, -.4, .72, .2)], bevel=.05, panel=.22)
    wheel(p, .58, 1.02, -.86, .22, .6)
    p.plate = "Plate_shin"
    p.sym("accent", [(.56, .42, -.78), (.62, -.32, -.86), (0, .5, -.96), (0, -.36, -1.06), (.5, .38, -.4), (.55, -.3, -.4)], bevel=.045, panel=.16)
    p.sym("dark", [(.2, .2, -1.0), (.2, -.12, -1.04), (0, .24, -1.02), (0, -.14, -1.08), (.1, 0, -.8)], bevel=.02)
    p.hull("secondary", [(.5, -.44, -.7), (-.5, -.44, -.7), (.62, -1.5, -.72), (-.62, -1.5, -.72), (0, -.5, -.86), (0, -1.55, -.94), (.5, -.5, -.3), (-.5, -.5, -.3), (.6, -1.45, -.3), (-.6, -1.45, -.3)], bevel=.04, panel=.2)
    p = f_foot(D); out.append(p)
    p.sym("dark", [(.72, -.45, -1.25), (.72, -.2, -1.2), (.7, -.45, .7), (.66, -.15, .7), (.5, -.45, .9)], bevel=.05)
    p.sym("primary", [(.64, -.16, -.95), (.62, .1, -.3), (.6, .1, .4), (.66, -.16, .5), (0, .16, -.5), (0, -.1, -1.1), (.3, .28, -.1)], bevel=.045, panel=.16)
    p.sym("accent", [(.68, -.42, -1.2), (.62, -.12, -1.12), (.5, -.42, -1.5), (0, -.42, -1.6), (0, -.1, -1.3)], bevel=.035)

    p = f_upper(D); out.append(p)
    loft(p, "primary", [(-.62, -.42, .44, -.46, .3), (-1.3, -.38, .42, -.42, .26)], panel=.14)
    p.plate = "Plate_pauldron"  # escudo pavés sobre el hombro, con rueda
    p.hull("primary", [(-.42, .9, -.86), (.5, 1.22, -.86), (1.2, .92, -1.0), (1.3, -.7, -.92), (1.0, -1.1, -.5), (.5, .2, -1.06), (-.42, .9, .86), (.5, 1.22, .86), (1.2, .92, 1.0), (1.3, -.7, .92), (1.0, -1.1, .5), (.4, .3, .9)], bevel=.06, panel=.25)
    p.hull("accent", [(.0, 1.12, -.9), (.5, 1.28, -.9), (1.22, .98, -1.03), (1.25, .8, -1.03), (0, 1.0, -.9), (0, 1.12, .9), (.5, 1.28, .9), (1.22, .98, 1.03), (1.25, .8, 1.03), (0, 1, .9)], bevel=.02)
    wheel(p, 1.22, 1.62, .0, 0, .62)
    bolts(p, "dark", [(.3, .1, -1.03), (.95, .1, -1.05), (1.05, -.5, -.98)], .07, (0, 0, -.06))
    p = f_fore(D); out.append(p); p.plate = "Plate_forearm"
    loft(p, "primary", [(-.1, -.48, .5, -.5, .46, .2), (-.6, -.62, .64, -.66, .6, .2), (-1.3, -.56, .6, -.6, .54, .2)], bevel=.045, panel=.2)
    p.hull("secondary", [(.6, .1, -.5), (.8, -.3, -.7), (.74, -1.3, -.5), (.6, .1, .5), (.8, -.3, .7), (.74, -1.3, .5), (.4, -.5, 0)], bevel=.035, panel=.2)
    for i in range(3): p.box("accent", (.08, .1, .9 - .16 * i), (.82, -.5 - .22 * i, 0), bevel=.015)

    p = Piece("backpack"); out.append(p)
    loft(p, "dark", [(-.9, -1.0, 1.0, -.4, .4), (.2, -1.2, 1.2, -.44, .5), (.9, -1.0, 1.0, -.4, .36)], bevel=.06)
    p.box("secondary", (1.5, .9, .26), (0, .3, .5), bevel=.05, panel=.3)
    for i in range(5): p.box("joint", (1.2, .07, .1), (0, .02 + .14 * i, .64), bevel=0)
    p.plate = "FoldFeathers"
    for s in (1, -1):  # escapes cromados con tapa
        for k in range(2):
            x = (.92 + .36 * k) * s; h = 2.7 - .45 * k
            p.rod("dark", (x, -.2, .28), (x, h * .55, .28), .2, .2, 12); p.rod("joint", (x, h * .3, .28), (x, h * .75, .28), .23, .23, 12)
            p.rod("dark", (x, h * .7, .28), (x, h, .28), .17, .2, 12); p.rod("glow", (x, h - .03, .28), (x, h + .01, .28), .13, .13, 10)
            for j in range(3): p.rod("accent", (x, h * (.34 + .13 * j), .28), (x, h * (.36 + .13 * j), .28), .25, .25, 12)
    for s in (1, -1):  # puertas de cabina plegadas a la espalda
        R = rotz(-20 * s); pv = (1.25 * s, .2, .5)
        lo, hi = ((1.3, 1.42) if s > 0 else (-1.42, -1.3))
        p.prism("primary", [(.3, -.9), (1.75, -.9), (1.9, .5), (1.5, 1.5), (.45, 1.5), (.3, .6)], lo if s > 0 else hi, hi if s > 0 else lo, .05, rot=R, pivot=pv, bevel=.03, panel=.3)
        p.prism("glass", [(.55, .62), (1.65, .62), (1.38, 1.34), (.6, 1.34)], (1.4 if s > 0 else -1.4), (1.46 if s > 0 else -1.46), .03, rot=R, pivot=pv, bevel=0)
        p.prism("accent", [(.34, -.3), (1.86, -.3), (1.88, -.1), (.34, -.1)], (1.4 if s > 0 else -1.4), (1.45 if s > 0 else -1.45), 0, rot=R, pivot=pv, bevel=0)
        p.box("dark", (.3, .5, .12), (1.98 * s, .9, .62), bevel=.03)
    out.append(f_nozzle(.36))
    return out + guns(1.15, "autocañón")

# ---------------------------------------------------------------- TITÁN-01 · acorazado
def titan01():
    D = Dim(thigh=(1.4, 1.45, 1.5), tl=1.45, shin=(1.7, 1.55, 1.8), sl=1.55, foot=(1.9, .5, 2.6), waist=(2.2, .8, 1.6), chest=(4.2, 2.2, 2.6), cy=1.7, ny=3.0,
        head=(.9, .6, 1.0), sx=3.0, sy=2.1, upper=(1.05, 1.3, 1.1), ul=1.5, fore=(1.45, 1.5, 1.5), fl=1.5, hand=1.3, pelvis=(3.0, 1.1, 2.0), hx=1.25)
    out = []
    p = Piece("head"); out.append(p)  # puente de mando
    p.rod("joint", (0, -.15, 0), (0, .15, 0), .34, .32)
    loft(p, "primary", [(0, -.5, .5, -.6, .5), (.34, -.58, .58, -.68, .56), (.5, -.5, .5, -.6, .5)], panel=.12)
    loft(p, "secondary", [(.5, -.44, .44, -.62, .4), (.8, -.5, .5, -.7, .42), (.92, -.42, .42, -.56, .36)], bevel=.02)
    p.sym("glow", [(.44, .74, -.68), (.44, .62, -.66), (0, .75, -.76), (0, .61, -.74), (.4, .68, -.4)], bevel=0)
    for i in range(5): p.box("dark", (.045, .16, .05), (-.34 + .17 * i, .68, -.735 + abs(i - 2) * .022), bevel=0)
    p.plate = "Plate_crest"
    p.rod("joint", (0, .9, .1), (0, 2.3, .22), .07, .035, 8); p.rod("joint", (.22, .9, .2), (.02, 1.7, .17), .035, .03, 6, True, True)
    p.box("secondary", (1.1, .1, .12), (0, 1.5, .1), bevel=.015); p.box("dark", (.7, .26, .06), (0, 1.86, .06), bevel=.015); p.box("accent", (.34, .2, .05), (.2, 2.16, .22), bevel=0)

    p = f_torso(D); out.append(p)
    loft(p, "dark", [(.7, -1.5, 1.5, -.9, 1.1), (1.5, -1.9, 1.9, -1.0, 1.2), (2.7, -1.8, 1.8, -.9, 1.1)], bevel=.06)
    loft(p, "accent", [(.5, -1.5, 1.5, -1.0, 1.14, .2), (.95, -1.84, 1.84, -1.12, 1.26, .2)], bevel=.05)  # obra viva (rojo casco)
    loft(p, "secondary", [(2.62, -1.85, 1.85, -1.0, 1.15, .2), (2.84, -1.9, 1.9, -1.05, 1.2, .2)], bevel=.03)  # cubierta
    for i in range(9): p.rod("joint", (-1.76 + .44 * i, 2.84, -.98), (-1.76 + .44 * i, 3.12, -.98), .022, .022, 5)
    p.rod("joint", (-1.78, 3.1, -.98), (1.78, 3.1, -.98), .022, .022, 5)
    loft(p, "secondary", [(1.0, 1.7, 2.1, -.7, .9), (1.8, 1.78, 2.2, -.8, 1.0), (2.6, 1.7, 2.1, -.7, .9)], mirror=True, panel=.25)
    p.plate = "Plate_chest"  # proa
    p.hull("primary", [(.0, 2.66, -2.3), (.0, .98, -1.62), (.12, 1.8, -2.02), (1.5, 2.66, -1.3), (1.95, 2.6, -.9), (1.8, 1.0, -.95), (1.0, 1.0, -1.34), (.0, 2.6, -1.0), (1.8, 2.6, -.6), (1.7, 1.0, -.6), (0, 1.0, -1.0)], bevel=.04, mirror=True, panel=.3)
    p.hull("accent", [(.0, 1.0, -1.66), (0, .5, -1.4), (1.75, .98, -1.0), (1.5, .5, -.95), (0, .98, -1), (0, .5, -.9), (1.4, .7, -.7)], bevel=.03, mirror=True)
    p.sym("joint", [(0, 2.74, -2.42), (0, .9, -1.72), (.07, 2.7, -2.25), (.07, .9, -1.6), (0, 2.6, -1.8)], bevel=.015)
    p.rod("dark", (.92, 1.86, -1.72), (.86, 1.86, -1.5), .30, .34, 14, True, True); p.rod("glow", (.935, 1.86, -1.745), (.92, 1.86, -1.7), .2, .2, 12, True, True)  # reactores gemelos
    p.rod("dark", (0, 1.62, -1.6), (0, 1.62, -2.06), .66, .6, 20); p.rod("joint", (0, 1.62, -2.0), (0, 1.62, -2.14), .56, .5, 20); p.rod("glow", (0, 1.62, -2.1), (0, 1.62, -2.17), .4, .38, 18)
    for i in range(6):
        a = math.tau * i / 6; p.box("joint", (.07, .3, .06), (math.sin(a) * .42, 1.62 + math.cos(a) * .42, -2.17), rot=rotz(-math.degrees(a)), bevel=0)
    bolts(p, "dark", [(.5, 2.44, -2.0), (1.0, 2.44, -1.68), (1.5, 2.44, -1.34), (.5, 1.2, -1.62), (1.4, 1.2, -1.2)], .045, (.02, 0, -.04), True)

    p = f_pelvis(D); out.append(p)
    p.sym("primary", [(0, .3, -1.2), (0, -.8, -1.0), (.4, .3, -.95), (.4, -.5, -.95), (.2, -.2, -.6)], bevel=.04, panel=.12)
    p.plate = "Plate_skirt"
    loft(p, "primary", [(.4, 1.56, 1.84, -.75, .75), (-.5, 1.74, 2.04, -.95, .95), (-1.15, 1.7, 1.96, -.7, .7)], mirror=True, panel=.28)
    for s in (1, -1):  # anclas
        x = 2.06 * s; p.rod("joint", (x, .1, -.1), (x, -.85, -.1), .07, .07, 8); p.rod("joint", (x, .1, -.32), (x, .1, .12), .06, .06, 8); p.rod("accent", (x, .28, -.1), (x + .001, .14, -.1), .13, .13, 10)
        p.prism("accent", [(-.62, -.5), (-.44, -.86), (-.1, -1.05), (.24, -.86), (.42, -.5), (.2, -.68), (-.1, -.78), (-.4, -.68)], (2.0 if s > 0 else -2.12), (2.12 if s > 0 else -2.0), 0, bevel=.02)
    q = Piece("skirt_l", True); out.append(q)
    q.hull("primary", [(-.38, .16, -.05), (.5, .16, -.03), (.66, -.85, -.28), (.1, -1.05, -.42), (-.34, -.9, -.32), (-.36, .12, .18), (.48, .12, .18), (.6, -.8, 0), (-.3, -.85, 0)], bevel=.04, panel=.16)
    q.hull("accent", [(-.34, -.66, -.3), (.64, -.62, -.26), (.66, -.87, -.31), (.1, -1.07, -.45), (-.35, -.92, -.35), (.1, -.7, -.1)], bevel=.015)

    p = f_thigh(D); out.append(p); p.plate = "Plate_thigh"
    loft(p, "primary", [(-.1, -.52, .74, -.72, .4, .3), (-.75, -.58, .82, -.82, .46, .3), (-1.25, -.5, .7, -.66, .36, .3)], bevel=.045, panel=.22)
    p.box("secondary", (.14, .8, .7), (.84, -.7, -.15), bevel=.03)
    p = f_shin(D); out.append(p)
    loft(p, "primary", [(-.24, -.58, .6, -.3, .7), (-.7, -.7, .74, -.4, .92), (-1.2, -.78, .82, -.5, .94), (-1.55, -.78, .82, -.5, .9)], bevel=.05, panel=.25)
    loft(p, "accent", [(-1.2, -.8, .84, -.54, .97), (-1.52, -.82, .86, -.56, .97)], bevel=.02)
    for i in range(3): p.rod("glow", (.76, -.62 + .0 * i, .3 - .28 * i), (.79 + .0, -.62, .3 - .28 * i), .085, .085, 10); p.rod("joint", (.72, -.62, .3 - .28 * i), (.775, -.62, .3 - .28 * i), .12, .12, 10)  # ojos de buey
    p.plate = "Plate_shin"  # rodilla-proa
    p.hull("primary", [(0, .62, -1.0), (0, -.5, -1.34), (0, .0, -1.36), (.7, .4, -.62), (-.7, .4, -.62), (.76, -.44, -.7), (-.76, -.44, -.7), (.6, 0, -.3), (-.6, 0, -.3)], bevel=.045, panel=.2)
    p.hull("secondary", [(0, -.55, -1.14), (.62, -.6, -.66), (-.62, -.6, -.66), (0, -1.5, -1.0), (.7, -1.45, -.7), (-.7, -1.45, -.7), (.5, -1, -.4), (-.5, -1, -.4)], bevel=.04, panel=.2)
    p = f_foot(D); out.append(p)
    p.sym("accent", [(.86, -.5, -.8), (.9, -.26, -.8), (.82, -.5, .9), (.84, -.24, .95), (0, -.5, -1.75), (0, -.26, -1.85)], bevel=.045)
    p.sym("primary", [(.88, -.25, -.76), (.8, .04, -.4), (.7, .1, .5), (.8, -.24, .88), (0, -.25, -1.8), (0, .06, -1.5), (.3, .3, -.1), (.2, .3, .2)], bevel=.045, panel=.2)
    p = f_upper(D); out.append(p)
    loft(p, "primary", [(-.62, -.46, .48, -.5, .34), (-1.28, -.42, .46, -.46, .3)], panel=.15)
    p.plate = "Plate_pauldron"  # barbeta con torreta triple
    loft(p, "primary", [(-.5, .1, 1.2, -.9, .9), (.1, -.5, 1.42, -1.14, 1.14), (.8, -.56, 1.36, -1.1, 1.1), (1.0, -.4, 1.2, -.95, .95)], bevel=.055, panel=.3)
    loft(p, "accent", [(-.52, .08, 1.24, -.93, .93), (-.2, -.2, 1.36, -1.06, 1.06)], bevel=.02)
    p.rod("dark", (.42, .96, 0), (.42, 1.2, 0), .78, .74, 18)
    p.hull("secondary", [(-.2, 1.2, -.8), (1.04, 1.2, -.8), (-.14, 1.62, -.5), (.98, 1.62, -.5), (-.34, 1.2, .3), (1.18, 1.2, .3), (-.16, 1.72, .5), (1.0, 1.72, .5), (0, 1.2, .74), (.84, 1.2, .74)], bevel=.045, panel=.15)
    for x in (.08, .42, .76): p.rod("joint", (x, 1.42, -.5), (x, 1.46, -2.1), .1, .075, 10); p.rod("dark", (x, 1.42, -.6), (x, 1.43, -1.1), .14, .13, 10); p.rod("dark", (x, 1.455, -1.95), (x, 1.462, -2.2), .1, .11, 10)
    p = f_fore(D); out.append(p); p.plate = "Plate_forearm"
    loft(p, "primary", [(-.1, -.56, .6, -.58, .54), (-.6, -.74, .8, -.8, .74), (-1.35, -.7, .76, -.76, .7)], bevel=.05, panel=.25)
    loft(p, "accent", [(-1.12, -.73, .8, -.8, .73), (-1.38, -.72, .78, -.78, .72)], bevel=.02)
    for i in range(4): bolts(p, "dark", [(.78, -.38 - .2 * i, -.3), (.78, -.38 - .2 * i, .3)], .045, (.05, 0, 0))

    p = Piece("backpack"); out.append(p)
    loft(p, "dark", [(-1.0, -1.2, 1.2, -.5, .5), (.3, -1.4, 1.4, -.52, .6), (1.05, -1.2, 1.2, -.5, .45)], bevel=.06)
    p.box("primary", (1.3, 1.3, .3), (0, 0, .56), bevel=.06, panel=.4); p.rod("glow", (0, 0, .7), (0, 0, .74), .26, .26, 16); p.rod("joint", (0, 0, .66), (0, 0, .72), .38, .36, 16)
    p.plate = "FoldFeathers"
    for s in (1, -1):  # chimeneas inclinadas
        a = (.95 * s, .5, .2); c = (1.02 * s, 2.8, .75); A, C = Vector(a), Vector(c)
        p.rod("primary", a, c, .46, .4, 16); p.rod("accent", tuple(A.lerp(C, .62)), tuple(A.lerp(C, .76)), .45, .435, 16); p.rod("dark", tuple(A.lerp(C, .93)), tuple(A.lerp(C, 1.03)), .47, .47, 16); p.rod("glow", tuple(A.lerp(C, 1.02)), tuple(A.lerp(C, 1.035)), .32, .32, 14)
        p.rod("joint", (1.38 * s, .5, .1), (1.42 * s, 2.3, .5), .07, .07, 8)
    out.append(f_nozzle(.42))
    return out + guns(1.3, "naval")

# ---------------------------------------------------------------- IGNIS-01 · demonio marcial
def ignis01():
    D = Dim(thigh=(.95, 1.75, 1.05), tl=1.75, shin=(1.1, 1.65, 1.3), sl=1.65, foot=(1.1, .35, 1.95), waist=(1.3, .8, 1.0), chest=(3.1, 1.45, 1.8), cy=1.5, ny=2.45,
        head=(.85, .72, .95), sx=2.05, sy=1.8, upper=(.72, 1.4, .78), ul=1.55, fore=(1.15, 1.35, 1.2), fl=1.35, hand=1.25, pelvis=(2.0, .8, 1.4), hx=.85)
    out = []
    p = Piece("head"); out.append(p)  # máscara de demonio con cuernos y melena
    p.rod("joint", (0, -.12, .02), (0, .2, 0), .23, .2)
    p.sym("dark", [(.28, .1, -.3), (.33, .58, -.3), (.3, .1, .36), (.32, .6, .4)], bevel=.025)
    p.sym("primary", [(0, .66, -.62), (.2, .74, -.5), (.38, .66, -.16), (.4, .4, .3), (0, .92, -.1), (.2, .9, .2), (0, .8, .5), (.24, .5, .5)], bevel=.028, panel=.06)
    p.sym("secondary", [(0, .62, -.68), (0, .3, -.8), (.2, .5, -.54), (.3, .56, -.34), (.3, .14, -.34), (.16, .0, -.5), (0, -.02, -.62)], bevel=.02)
    p.hull("glow", [(.05, .5, -.735), (.27, .6, -.46), (.28, .5, -.46), (.09, .42, -.735), (.15, .5, -.4)], bevel=0, mirror=True)
    for x in (.05, .13): p.hull("accent", [(x - .035, .2, -.72 + x * .7), (x + .035, .2, -.70 + x * .7), (x, .0, -.74 + x * .7), (x, .15, -.6)], bevel=0, mirror=True)  # colmillos
    p.plate = "Plate_crest"
    for a, b, r in (((.2, .8, -.36), (.52, 1.04, -.6), .1), ((.52, 1.04, -.6), (.72, 1.44, -.56), .075), ((.72, 1.44, -.56), (.7, 1.86, -.34), .05)): p.rod("accent", a, b, r, r * .72, 8, True, True)  # cuernos curvos
    for a, l in ((0, 1.0), (24, .86), (48, .7)):
        for s in ((1, -1) if a else (1,)):
            p.prism("primary" if a != 24 else "dark", [(.1, .7), (.3, 1.0), (.9, 1.1 * l + .12), (1.7 * l, 1.0 * l + .3), (.95, .72), (.4, .55)], -.05, .05, .0, rot=rotz(-a * s), pivot=(0, .5, 0), bevel=.014)

    p = f_torso(D); out.append(p)
    p.sym("dark", [(.6, .86, -.55), (1.2, 1.3, -.56), (1.32, 2.1, -.4), (.5, 2.25, -.5), (.6, .86, .66), (1.2, 1.3, .76), (1.3, 2.1, .72), (.5, 2.25, .7)], bevel=.05)
    loft(p, "accent", [(.1, -.66, .66, -.56, .54, .3), (.4, -.7, .7, -.6, .56, .3)], bevel=.03)  # faja
    p.sym("accent", [(.16, .4, -.62), (.12, -.7, -.86), (0, .4, -.68), (0, -.8, -.94), (.05, 0, -.6)], bevel=.02)
    p.hull("secondary", [(1.16, 1.0, -.3), (1.5, 1.5, -.34), (1.5, 1.5, .6), (1.14, 1.0, .6), (1.5, 2.04, -.24), (1.5, 2.04, .54), (1, 1.8, .1)], bevel=.035, mirror=True, panel=.14)
    p.hull("primary", [(.3, 2.2, -.7), (.3, 2.5, -.5), (1.1, 2.2, -.1), (.9, 2.7, .3), (.5, 2.86, .7), (.7, 2.2, .7), (.5, 2.3, 0)], bevel=.03, mirror=True)
    p.plate = "Plate_chest"  # pectorales musculosos
    p.hull("primary", [(.1, 1.3, -1.12), (.1, 1.5, -1.3), (.62, 1.36, -1.3), (.1, 2.06, -1.06), (.7, 2.26, -.9), (1.4, 2.2, -.5), (1.66, 1.8, -.46), (1.36, 1.36, -.86), (.8, 1.2, -1.04), (.1, 1.4, -.6), (.1, 2, -.5), (1.5, 2.1, 0), (1.6, 1.7, 0), (1.2, 1.4, -.4)], bevel=.045, mirror=True, panel=.16)
    p.rod("dark", (0, 1.62, -1.06), (0, 1.62, -1.34), .42, .38, 16); p.rod("accent", (0, 1.62, -1.3), (0, 1.62, -1.4), .36, .32, 16); p.rod("glow", (0, 1.62, -1.38), (0, 1.62, -1.43), .24, .22, 14)
    for i in range(3): p.hull("glow", [(.7, 1.66 + .13 * i, -1.13 + .06 * i), (1.3, 1.78 + .11 * i, -.80 + .06 * i), (.7, 1.61 + .13 * i, -1.14 + .06 * i), (1.3, 1.74 + .11 * i, -.82 + .06 * i), (1, 1.7 + .1 * i, -.6)], bevel=0, mirror=True)  # branquias

    p = f_pelvis(D); out.append(p); p.plate = "Plate_skirt"  # hakama por láminas
    for a, z, r in ((10, -.05, "primary"), (20, .3, "secondary")):
        p.prism(r, [(-.5 + z, .3), (.3 + z, .34), (.62 + z, -.7), (.5 + z, -1.3), (-.5 + z, -1.1), (-.66 + z, -.5)], 1.12, 1.24, .06, rot=rotz(a), pivot=(1.1, .3, 0), bevel=.02, mirror=True, panel=.25)
    p.sym("primary", [(.7, .3, .7), (.8, -1.1, 1.05), (.7, .3, .58), (.8, -1.1, .92), (0, -1.3, 1.08)], bevel=.03, panel=.2)
    q = Piece("skirt_l", True); out.append(q)
    q.hull("primary", [(-.22, .14, -.04), (.4, .14, -.02), (.56, -.9, -.24), (.1, -1.2, -.32), (-.26, -.8, -.24), (-.2, .1, .12), (.38, .1, .12), (.5, -.86, -.08), (-.2, -.76, -.08)], bevel=.025, panel=.12)
    q.hull("accent", [(-.26, -.72, -.25), (.55, -.78, -.23), (.57, -.94, -.27), (.1, -1.23, -.35), (-.28, -.86, -.27), (.1, -.8, -.1)], bevel=.01)

    p = f_thigh(D); out.append(p); p.plate = "Plate_thigh"
    loft(p, "primary", [(-.16, -.36, .54, -.52, .3), (-.6, -.46, .62, -.72, .4), (-1.1, -.34, .48, -.56, .28), (-1.48, -.26, .36, -.42, .2)], bevel=.04, panel=.16)
    p.hull("secondary", [(-.1, -.3, -.66), (.3, -.3, -.6), (.36, -.7, -.76), (.05, -1.1, -.7), (-.24, -.7, -.78), (.05, -.6, -.5)], bevel=.02)
    p = f_shin(D); out.append(p)
    loft(p, "primary", [(-.24, -.36, .4, -.1, .5), (-.6, -.5, .56, -.16, .86), (-1.05, -.4, .46, -.16, .66), (-1.5, -.28, .32, -.12, .36)], bevel=.04, panel=.16)
    for i in range(3): p.prism("glow" if i == 1 else "accent", [(.4, -.3 - .3 * i), (1.0, -.02 - .3 * i), (1.62, .42 - .34 * i), (1.1, -.32 - .3 * i), (.5, -.52 - .3 * i)], .3 - .14 * i, .37 - .14 * i, 0, rot=rotz(-8 * i), pivot=(.3, -.5, 0), bevel=.01)  # llamas de pantorrilla
    p.plate = "Plate_shin"
    p.sym("accent", [(0, .66, -.84), (0, .06, -1.04), (0, -.36, -.84), (.3, .24, -.6), (.38, -.1, -.46), (.24, -.34, -.5), (.2, 0, -.3)], bevel=.03, panel=.08)
    p.sym("secondary", [(0, -.36, -.8), (.36, -.4, -.48), (.44, -.8, -.36), (0, -.9, -.86), (.3, -1.5, -.3), (0, -1.6, -.6), (.36, -.8, 0), (.26, -1.4, 0)], bevel=.03, panel=.14)
    p = f_foot(D); out.append(p)
    p.sym("dark", [(.42, -.35, -.7), (.42, -.12, -.6), (.36, -.35, .6), (.3, -.08, .5)], bevel=.03)
    p.sym("primary", [(.42, -.08, -.5), (.36, .12, -.1), (0, .3, -.2), (0, .1, -.8), (.36, -.1, .3), (.2, .16, .2)], bevel=.03, panel=.08)
    for x in (.28, 0, -.28): p.hull("accent", [(x + .13, -.35, -.62), (x - .13, -.35, -.62), (x + .1, -.08, -.6), (x - .1, -.08, -.6), (x, -.35, -1.45 + abs(x) * .5), (x, -.24, -1.3 + abs(x) * .5)], bevel=.015)
    p = f_upper(D); out.append(p)
    loft(p, "primary", [(-.44, -.34, .38, -.4, .24), (-.86, -.42, .46, -.48, .3), (-1.3, -.28, .34, -.34, .2)], panel=.12)
    p.plate = "Plate_pauldron"  # rostro/capas de samurái
    for i, (a, r) in enumerate(((0, "primary"), (12, "secondary"), (24, "primary"))):
        y = .62 - .34 * i; o = .0 + .1 * i
        p.hull(r, [(-.36 + o, y + .28, -.66), (.5 + o, y + .34, -.7), (1.06 + o, y - .1, -.76), (1.04 + o, y - .34, -.7), (.3 + o, y - .1, -.8), (-.36 + o, y + .28, .66), (.5 + o, y + .34, .7), (1.06 + o, y - .1, .76), (1.04 + o, y - .34, .7), (.3 + o, y - .1, .8)] if i == 0 else [(.62 + o, y + .2, -.74), (1.06 + o, y - .02, -.78), (1.1 + o, y - .34, -.72), (.8 + o, y - .3, -.66), (.62 + o, y + .2, .74), (1.06 + o, y - .02, .78), (1.1 + o, y - .34, .72), (.8 + o, y - .3, .66)], bevel=.03, panel=.12)
    for z, l in ((-.36, .8), (.05, 1.15), (.46, .9)): p.hull("accent", [(.42, .88, z - .13), (.42, .88, z + .13), (.68, .74, z - .1), (.68, .74, z + .1), (.9, .9 + l, z + .22), (.5, 1.0, z)], bevel=.012)  # púas
    p = f_fore(D); out.append(p); p.plate = "Plate_forearm"  # guantelete gigante
    loft(p, "primary", [(.06, -.44, .5, -.5, .5), (-.4, -.64, .7, -.72, .72), (-1.05, -.7, .76, -.8, .76), (-1.36, -.6, .66, -.7, .64)], bevel=.05, panel=.2)
    loft(p, "accent", [(-1.2, -.66, .72, -.88, .7), (-1.52, -.6, .66, -.96, .5)], bevel=.03)
    for i in range(4): p.hull("secondary", [(-.48 + .32 * i, -1.3, -.92), (-.24 + .32 * i, -1.3, -.92), (-.48 + .32 * i, -1.54, -.94), (-.24 + .32 * i, -1.54, -.94), (-.36 + .32 * i, -1.46, -1.22), (-.36 + .32 * i, -1.4, -.7)], bevel=.014)  # nudilleras
    for i in range(3): p.box("glow", (.06, .1, .8), (.755, -.44 - .22 * i, 0), rot=rotz(-4), bevel=0)
    p.piston((.5, .02, .66), (.52, -1.06, .8), .1); p.piston((-.42, .02, .66), (-.44, -1.06, .8), .1)

    p = Piece("backpack"); out.append(p)
    loft(p, "dark", [(-.66, -.6, .6, -.34, .3), (.1, -.72, .72, -.36, .4), (.66, -.5, .5, -.34, .24)], bevel=.05)
    p.sym("primary", [(.6, .7, -.2), (.3, .2, .56), (.66, -.3, .3), (0, .84, 0), (0, .1, .6), (0, -.5, .5)], bevel=.035, panel=.12)
    p.rod("joint", (0, .6, .42), (0, .6, .74), .56, .5, 16); p.rod("accent", (0, .6, .7), (0, .6, .8), .38, .34, 16); p.rod("glow", (0, .6, .78), (0, .6, .82), .22, .22, 12)
    out.append(f_nozzle(.3, "accent"))
    return out + guns(.75, "corto")

# ---------------------------------------------------------------- KAGE-PYRO · ninja cuervo
def kage():
    D = Dim(thigh=(.78, 1.8, .9), tl=1.8, shin=(.9, 1.75, 1.05), sl=1.75, foot=(.85, .3, 1.8), waist=(1.05, .8, .85), chest=(2.4, 1.3, 1.5), cy=1.45, ny=2.35,
        head=(.78, .74, .88), sx=1.75, sy=1.78, upper=(.58, 1.4, .64), ul=1.6, fore=(.74, 1.4, .82), fl=1.4, hand=.8, pelvis=(1.8, .7, 1.25), hx=.72)
    out = []
    p = Piece("head"); out.append(p)  # capucha con pico y una sola ranura
    p.rod("joint", (0, -.1, .02), (0, .2, 0), .19, .17)
    p.sym("dark", [(.24, .1, -.34), (.28, .56, -.36), (.25, .1, .3), (.27, .56, .34)], bevel=.02)
    p.sym("primary", [(0, .74, -.84), (.16, .72, -.56), (.36, .5, -.3), (.4, .16, -.1), (.36, .1, .34), (0, .98, -.1), (.16, .92, .1), (0, .86, .7), (.2, .5, .62), (.3, .62, -.3)], bevel=.025, panel=.06)
    p.sym("glow", [(0, .52, -.70), (0, .46, -.71), (.27, .6, -.38), (.27, .55, -.38), (0, .5, -.4)], bevel=0)
    p.sym("accent", [(0, .42, -.80), (0, .06, -.62), (.19, .46, -.48), (.24, .3, -.34), (.17, .04, -.36), (0, .2, -.3)], bevel=.018)
    for i in range(3): p.box("dark", (.2 - .04 * i, .025, .05), (0, .28 - .07 * i, -.735 + .035 * i), bevel=0)
    p.plate = "Plate_crest"
    p.prism("primary", [(-.02, .5), (.0, .72), (.5, 1.1), (1.2, 1.72), (.94, 1.02), (.5, .62)], .32, .38, .04, rot=rotz(-24), pivot=(.33, .5, 0), bevel=.012, mirror=True, panel=.12)
    p.prism("accent", [(.62, 1.16), (1.24, 1.76), (1.02, 1.2)], .315, .39, 0, rot=rotz(-24), pivot=(.33, .5, 0), bevel=.0, mirror=True)

    p = f_torso(D); out.append(p)
    p.sym("dark", [(.46, .84, -.46), (.84, 1.2, -.46), (.98, 1.98, -.3), (.36, 2.12, -.4), (.46, .84, .5), (.86, 1.2, .56), (.96, 1.98, .52), (.36, 2.14, .5)], bevel=.04)
    loft(p, "accent", [(.12, -.5, .5, -.44, .42, .3), (.36, -.53, .53, -.47, .45, .3)], bevel=.02)
    p.hull("primary", [(.86, .96, -.2), (1.1, 1.4, -.26), (1.12, 1.45, .4), (.84, .96, .42), (1.14, 1.92, -.18), (1.14, 1.92, .4), (.8, 1.8, .1)], bevel=.028, mirror=True, panel=.1)
    loft(p, "dark", [(2.0, -.62, .62, -.6, .52, .3), (2.22, -.7, .7, -.66, .56, .3), (2.42, -.5, .5, -.48, .44, .3)], bevel=.03)
    for i in range(3): p.hull("glow", [(.3, 1.0 + .11 * i, -.86 - .03 * i), (.74, 1.12 + .1 * i, -.66 - .02 * i), (.3, .96 + .11 * i, -.86 - .03 * i), (.74, 1.08 + .1 * i, -.66 - .02 * i), (.5, 1.0 + .1 * i, -.4)], bevel=0, mirror=True)
    p.plate = "Plate_chest"
    p.hull("primary", [(.0, 1.3, -1.2), (.0, 1.08, -1.04), (.0, 1.98, -.86), (.5, 2.1, -.66), (1.16, 2.04, -.3), (1.34, 1.72, -.28), (.86, 1.42, -.72), (0, 1.4, -.6), (0, 2, -.4), (1.1, 1.9, 0), (1.2, 1.7, 0), (.7, 1.5, -.4)], bevel=.028, mirror=True, panel=.12)
    p.hull("accent", [(.0, 1.44, -1.2), (.0, 1.62, -1.13), (1.1, 2.0, -.50), (1.26, 1.84, -.42), (.3, 1.5, -.9), (.9, 1.8, -.4)], bevel=.012, mirror=True)

    p = f_pelvis(D); out.append(p)
    p.sym("accent", [(0, .2, -.66), (0, -1.3, -.86), (.16, .2, -.56), (.2, -.8, -.74), (0, -.4, -.6)], bevel=.015, panel=.06)
    p.plate = "Plate_skirt"  # faldones de cola de cuervo
    for a, z, l, r in ((8, 0, 1.0, "primary"), (20, .34, 1.25, "secondary"), (12, .7, 1.45, "primary")):
        p.prism(r, [(-.2 + z, .22), (.2 + z, .24), (.5 + z, -.7 * l), (.62 + z, -1.7 * l), (.14 + z, -1.0 * l), (-.2 + z, -.4)], .92 - .22 * z, .98 - .22 * z, .05, rot=rotz(a), pivot=(.9, .2, 0), bevel=.012, mirror=True, panel=.2)
    q = Piece("skirt_l", True); out.append(q)
    q.hull("primary", [(-.14, .1, -.03), (.28, .1, -.01), (.34, -.6, -.18), (.08, -1.25, -.28), (-.12, -.5, -.18), (-.12, .06, .08), (.26, .06, .08), (.3, -.56, -.08)], bevel=.018, panel=.07)

    p = f_thigh(D); out.append(p)  # muslo fundido (sin placa suelta): presupuesto de mallas
    loft(p, "primary", [(-.2, -.24, .4, -.4, .18), (-.7, -.3, .46, -.54, .24), (-1.2, -.2, .32, -.4, .16), (-1.55, -.16, .24, -.3, .12)], panel=.12)
    p.prism("accent", [(-.4, -.5), (-.1, -.42), (.12, -1.0), (-.08, -1.5), (-.3, -1.0)], .4, .47, .05, bevel=.01)
    for i in range(3): p.hull("secondary", [(.44, -.62 - .2 * i, .1), (.52, -.62 - .2 * i, .12), (.47, -.5 - .2 * i, .34), (.47, -.9 - .2 * i, .18), (.42, -.7 - .2 * i, .1)], bevel=.0)  # kunais
    p = f_shin(D); out.append(p)
    loft(p, "primary", [(-.22, -.26, .3, -.08, .32), (-.56, -.32, .36, -.1, .6), (-1.0, -.24, .28, -.1, .4), (-1.65, -.16, .2, -.06, .18)], panel=.11)
    p.prism("primary", [(.3, -.3), (.8, -.2), (1.5, .3), (1.0, -.5), (1.3, -.76), (.6, -.8)], .28, .34, .04, rot=rotz(4), pivot=(.3, -.5, 0), bevel=.012)
    for i in range(3): p.box("glow", (.04, .06, .3), (.355, -.5 - .13 * i, .2), rot=rotx(-14), bevel=0)
    p.plate = "Plate_shin"
    p.sym("accent", [(0, .9, -.5), (0, .06, -.76), (0, -.4, -.6), (.17, .16, -.44), (.23, -.1, -.34), (.12, .5, -.42), (.1, -.1, -.2)], bevel=.02)
    p.sym("primary", [(0, -.34, -.66), (.22, -.4, -.38), (.28, -.8, -.26), (0, -.9, -.62), (.16, -1.6, -.18), (0, -1.7, -.4), (.22, -.8, 0), (.14, -1.5, 0)], bevel=.022, panel=.09)
    p = f_foot(D); out.append(p)  # tabi partido y espolón
    for x, l in ((.16, 1.0), (-.15, .9)):
        p.hull("dark", [(x + .13, -.3, .24), (x - .12, -.3, .24), (x + .12, -.05, .2), (x - .11, -.05, .2), (x + .11, -.3, -.9 * l), (x - .1, -.3, -.9 * l), (x + .08, -.12, -.84 * l), (x - .07, -.12, -.84 * l)], bevel=.02)
        p.hull("accent", [(x + .1, -.3, -.86 * l), (x - .09, -.3, -.86 * l), (x + .07, -.1, -.82 * l), (x - .06, -.1, -.82 * l), (x, -.3, -1.46 * l), (x, -.22, -1.3 * l)], bevel=.01)
    p.sym("primary", [(.27, -.06, -.3), (.2, .16, -.06), (0, .26, -.14), (0, .06, -.7), (.24, -.06, .16)], bevel=.02)
    p.prism("primary", [(.2, -.1), (.3, .12), (1.2, .1), (.6, -.24)], -.05, .05, .1, bevel=.012)
    p = f_upper(D); out.append(p)
    loft(p, "primary", [(-.48, -.22, .26, -.28, .12), (-.9, -.26, .3, -.32, .16), (-1.35, -.18, .22, -.24, .1)], panel=.08)
    p.plate = "Plate_pauldron"  # plumas-kunai que caen
    p.hull("primary", [(-.3, .46, -.36), (-.26, .66, 0), (.4, .62, -.34), (.7, .24, -.42), (.1, .3, -.5), (-.3, .46, .36), (.4, .62, .38), (.7, .24, .46), (.1, .3, .5), (.62, .06, 0)], bevel=.025, panel=.08)
    for i, (z, l, a) in enumerate(((-.36, 1.15, 18), (-.02, 1.5, 24), (.34, 1.75, 30), (.72, 1.45, 36))):
        r = "primary" if i % 2 == 0 else "secondary"
        p.prism(r, [(z - .2, .46), (z + .2, .5), (z + .3, -.2 * l), (z + .34, -.95 * l), (z - .02, -.5 * l), (z - .22, -.1)], .66 + .03 * i, .71 + .03 * i, .04, rot=rotz(a), pivot=(.6, .5, 0), bevel=.01, panel=.14)
        p.prism("accent", [(z + .28, -.5 * l), (z + .345, -.98 * l), (z + .12, -.64 * l)], .65 + .03 * i, .72 + .03 * i, 0, rot=rotz(a), pivot=(.6, .5, 0), bevel=0)
    p = f_fore(D); out.append(p); p.plate = "Plate_forearm"
    loft(p, "primary", [(-.1, -.24, .3, -.28, .24), (-.5, -.32, .38, -.38, .32), (-1.25, -.26, .3, -.3, .24)], panel=.12)
    for k in range(3): p.prism("accent" if k == 0 else "secondary", [(.0, -.3 - .28 * k), (.26, -.2 - .28 * k), (.9, .28 - .28 * k), (.44, -.44 - .28 * k), (.1, -.52 - .28 * k)], .36, .41, .0, bevel=.008)  # sierra del brazal
    p = Piece("backpack"); out.append(p)
    loft(p, "dark", [(-.6, -.36, .36, -.26, .22), (.1, -.5, .5, -.28, .3), (.6, -.36, .36, -.26, .18)], bevel=.035)
    p.sym("primary", [(.4, .6, -.1), (.2, .2, .4), (.46, -.3, .2), (0, .74, 0), (0, .1, .42), (0, -.5, .34)], bevel=.025, panel=.08)
    p.plate = "FoldFeathers"
    for a, l, r in ((-34, 1.0, "primary"), (-58, .9, "secondary"), (-82, .76, "primary")):  # alas cortas de cuervo, hacia atrás
        p.prism(r, [(.0, .2), (.1, .6), (.7, 1.5 * l), (1.7, 2.1 * l), (1.1, 1.1 * l), (.6, .4), (.3, .1)], .44, .5, .04, rot=rotz(a), pivot=(.42, .3, 0), bevel=.012, mirror=True, panel=.25)
        p.prism("accent", [(1.18, 1.79 * l), (1.72, 2.13 * l), (1.42, 1.62 * l)], .435, .505, 0, rot=rotz(a), pivot=(.42, .3, 0), bevel=0, mirror=True)
    out.append(f_nozzle(.24))
    return out + guns(.6, "sigilo")

# ---------------------------------------------------------------- M-9 VALKYR · tanque con patas
def m9():
    D = Dim(thigh=(1.15, 1.6, 1.25), tl=1.6, shin=(1.35, 1.65, 1.5), sl=1.65, foot=(1.45, .42, 2.3), waist=(1.9, .8, 1.3), chest=(3.3, 1.5, 2.0), cy=1.5, ny=2.5,
        head=(.95, .8, 1.05), sx=2.4, sy=1.8, upper=(.85, 1.4, .9), ul=1.55, fore=(1.1, 1.35, 1.15), fl=1.35, hand=1.0, pelvis=(2.6, 1.0, 1.7), hx=1.05)
    out = []
    p = Piece("head"); out.append(p)  # cúpula de tanque con periscopios
    p.rod("joint", (0, -.15, 0), (0, .16, 0), .4, .38, 16)
    p.sym("primary", [(.46, .04, -.5), (.54, .3, -.34), (.4, .62, -.2), (0, .08, -.86), (0, .34, -.86), (.2, .62, -.44), (.5, .06, .5), (.5, .34, .56), (.36, .64, .46), (0, .66, .1)], bevel=.035, panel=.1)
    p.sym("dark", [(.4, .48, -.42), (.42, .3, -.52), (0, .5, -.78), (0, .28, -.92), (.3, .4, -.2)], bevel=.015)
    for x, r in ((.2, .1), (-.16, .13), (-.36, .06)): p.rod("joint", (x, .39, -.5), (x, .39, -.88 + abs(x) * .5), r * 1.35, r * 1.3, 12); p.rod("glow", (x, .39, -.88 + abs(x) * .5), (x, .39, -.9 + abs(x) * .5), r, r, 12)  # óptica triple asimétrica
    p.plate = "Plate_crest"
    p.box("secondary", (.42, .2, .5), (.24, .74, .1), bevel=.03); p.box("glow", (.3, .08, .03), (.24, .75, -.16), bevel=0)
    p.rod("dark", (-.36, .6, .4), (-.44, 1.9, .6), .025, .012, 6); p.rod("dark", (-.24, .6, .46), (-.24, 1.4, .56), .02, .012, 6)

    p = f_torso(D); out.append(p)
    loft(p, "dark", [(.8, -1.1, 1.1, -.7, .84), (1.4, -1.45, 1.45, -.8, .95), (2.2, -1.3, 1.3, -.66, .85)], bevel=.05)
    loft(p, "secondary", [(.95, 1.25, 1.64, -.5, .7), (1.5, 1.35, 1.74, -.6, .8), (2.1, 1.2, 1.6, -.5, .7)], mirror=True, panel=.18)
    p.sym("primary", [(.6, 2.2, -.9), (.62, 2.7, -.74), (1.0, 2.2, -.2), (.95, 2.76, .3), (.8, 2.2, .8), (.7, 2.84, .8), (.5, 2.3, 0)], bevel=.04) if False else None
    p.hull("primary", [(.56, 2.16, -.9), (.62, 2.62, -.7), (1.1, 2.2, -.3), (.98, 2.7, .3), (.9, 2.2, .84), (.7, 2.74, .8), (.62, 2.2, .1)], bevel=.035, mirror=True)
    p.plate = "Plate_chest"  # glacis inclinado con blindaje reactivo
    p.sym("primary", [(0, .84, -1.2), (.9, .86, -1.02), (0, 1.36, -1.72), (1.0, 1.36, -1.46), (0, 2.24, -.86), (1.2, 2.2, -.62), (1.74, 1.8, -.5), (1.6, 1.2, -.7), (1.5, 2.0, 0), (0, 2.2, 0), (0, .9, -.6), (1.5, 1.2, -.2)], bevel=.045, panel=.3)
    for r in range(2):
        for c in range(3):
            x = .26 + .42 * c; y = 1.58 + .27 * r; z = -1.52 + .235 * r + .14 * c
            for s in (1, -1): p.box("secondary", (.36, .22, .14), (x * s, y, z), rot=(Matrix.Rotation(-.30 * s, 3, 'Y') @ rotx(-40)), bevel=.018)
    p.sym("accent", [(.34, 1.02, -1.5), (.34, 1.12, -1.58), (0, 1.02, -1.55), (0, 1.12, -1.66), (0, 1.07, -1.3)], bevel=0)
    p.hull("dark", [(1.0, .96, -1.16), (1.36, 1.0, -.98), (1.0, 1.24, -1.4), (1.4, 1.24, -1.14), (1.2, 1.1, -.8)], bevel=.02, mirror=True)
    bolts(p, "accent", [(1.18, 1.1, -1.2)], .09, (.02, 0, -.1), True)  # ganchos de remolque
    p = f_pelvis(D); out.append(p)
    p.sym("secondary", [(0, .28, -1.02), (.36, .26, -.86), (.42, -.5, -1.0), (0, -.7, -1.1), (0, -.2, -1.18), (.2, 0, -.6)], bevel=.035, panel=.1)
    wheel(p, 1.36, 1.76, -.1, .2, .52, True)
    p.plate = "Plate_skirt"
    p.sym("primary", [(.8, .28, .86), (.72, -.86, 1.1), (.8, .28, .7), (.72, -.86, .92)], bevel=.035, panel=.2)
    for s in (1, -1): p.box("secondary", (.42, .56, .26), (.44 * s, -.3, 1.12), bevel=.035); p.box("accent", (.12, .1, .12), (.44 * s, .02, 1.12), bevel=.0)  # bidones
    q = Piece("skirt_l", True); out.append(q)
    q.hull("primary", [(-.3, .16, -.05), (.46, .16, -.03), (.56, -.7, -.3), (.36, -.95, -.34), (-.26, -.86, -.3), (-.28, .12, .14), (.44, .12, .14), (.5, -.7, -.08), (-.22, -.82, -.08)], bevel=.03, panel=.14)
    for i in range(2): q.box("secondary", (.3, .3, .12), (-.06 + .34 * i, -.4, -.25), rot=rotx(-14), bevel=.02)

    p = f_thigh(D); out.append(p)  # muslo fundido (sin placa suelta): presupuesto de mallas
    loft(p, "primary", [(-.12, -.42, .62, -.58, .3, .34), (-.7, -.5, .7, -.72, .36, .34), (-1.32, -.4, .54, -.52, .26, .34)], bevel=.04, panel=.2)
    for i in range(2): p.box("secondary", (.13, .4, .42), (.72, -.44 - .46 * i, -.14), bevel=.025)
    p = f_shin(D); out.append(p)
    loft(p, "primary", [(-.26, -.46, .5, -.2, .56, .34), (-.8, -.58, .62, -.3, .74, .34), (-1.6, -.52, .56, -.3, .6, .34)], bevel=.045, panel=.2)
    wheel(p, .58, 1.04, -.9, .35, .6)
    p.piston((.44, -.1, .62), (.5, -1.2, .74), .1)
    p.plate = "Plate_shin"
    p.sym("primary", [(.5, .42, -.62), (.56, -.3, -.76), (0, .5, -.86), (0, -.02, -1.1), (0, -.4, -.96), (.46, .3, -.3), (.5, -.2, -.3)], bevel=.04, panel=.14)
    p.sym("secondary", [(.46, -.5, -.6), (.54, -1.0, -.68), (.46, -1.55, -.56), (0, -.5, -.82), (0, -1.0, -.96), (0, -1.6, -.8), (.46, -.6, -.2), (.44, -1.5, -.2)], bevel=.035, panel=.18)
    for i in range(3): p.box("accent" if i % 2 == 0 else "dark", (.5, .07, .05), (0, -1.22 - .07 * i, -.905 + .02 * i), bevel=0)
    p = f_foot(D); out.append(p)
    p.sym("dark", [(.68, -.42, -1.1), (.68, -.2, -1.05), (.66, -.42, .75), (.62, -.16, .75), (.46, -.42, -1.4), (.44, -.24, -1.32)], bevel=.045)
    p.sym("primary", [(.62, -.18, -.8), (.56, .08, -.2), (.56, .08, .35), (.6, -.16, .55), (.3, .24, -.05), (.3, -.16, -1.15), (0, .1, -.7), (.2, .24, .2)], bevel=.04, panel=.15)
    for i in range(4): p.box("joint", (1.2 - .1 * i, .09, .1), (0, -.38, -.9 + .42 * i), bevel=0)
    p = f_upper(D); out.append(p)
    loft(p, "primary", [(-.56, -.38, .42, -.44, .26, .34), (-1.3, -.34, .38, -.4, .22, .34)], panel=.14)
    p.plate = "Plate_pauldron"
    p.hull("primary", [(-.36, .74, -.7), (.5, .92, -.66), (1.04, .6, -.8), (1.05, -.4, -.76), (.8, -.6, -.6), (.2, .1, -.94), (-.36, .74, .7), (.5, .92, .66), (1.04, .6, .8), (1.05, -.4, .76), (.8, -.6, .6), (.2, .1, .94)], bevel=.045, panel=.22)
    for i in range(3): p.box("secondary", (.34, .3, .12), (.14 + .34 * i, .42 - .06 * i, -.90 + .02 * i), rot=rotx(-6), bevel=.022)
    for i in range(4): p.rod("dark", (.2 + .2 * i, .82 - .06 * i, .3), (.26 + .22 * i, 1.12 - .06 * i, .1), .075, .075, 10); p.rod("accent", (.26 + .22 * i, 1.11 - .06 * i, .107), (.264 + .22 * i, 1.13 - .06 * i, .094), .055, .055, 8)  # lanzafumígenos
    p = f_fore(D); out.append(p); p.plate = "Plate_forearm"
    loft(p, "primary", [(-.08, -.42, .46, -.44, .4, .34), (-.55, -.54, .58, -.58, .52, .34), (-1.25, -.46, .5, -.5, .44, .34)], bevel=.04, panel=.18)
    p.box("secondary", (.7, .6, .14), (0, -.7, .52), bevel=.03)
    p = Piece("backpack"); out.append(p)
    loft(p, "dark", [(-.8, -.9, .9, -.4, .4), (.2, -1.05, 1.05, -.42, .5), (.85, -.85, .85, -.4, .36)], bevel=.05)
    loft(p, "primary", [(-.6, .62, 1.16, -.2, .6), (.1, .66, 1.24, -.24, .74), (.7, .6, 1.1, -.2, .5)], mirror=True, panel=.2)
    p.rod("joint", (0, .5, .2), (0, .5, 1.36), .54, .46, 16); p.rod("dark", (0, .5, 1.3), (0, .5, 1.52), .52, .54, 16); p.rod("glow", (0, .5, 1.5), (0, .5, 1.53), .34, .34, 14)
    p.rod("dark", (0, .8, .3), (0, 1.95, .3), .16, .13, 12); p.box("accent", (.5, .12, .5), (0, 1.1, .3), bevel=.02)
    a = Piece("artillery"); out.append(a)  # obús con freno de boca y escudo (el cañón interior es el nodo Cannon)
    a.hull("primary", [(-.5, -.36, -.8), (.5, -.36, -.8), (-.56, .3, -.6), (.56, .3, -.6), (-.4, .56, -.2), (.4, .56, -.2), (-.52, -.4, .8), (.52, -.4, .8), (-.44, .5, .8), (.44, .5, .8)], bevel=.045, panel=.18)
    a.rod("dark", (0, .1, -.7), (0, .1, -2.0), .42, .36, 14); a.rod("accent", (0, .1, -1.96), (0, .1, -2.1), .39, .39, 14)
    a.rod("joint", (0, .1, -2.0), (0, .1, -4.4), .3, .29, 14)
    a.piston((.0, .5, -.6), (0, .42, -2.7), .09); a.piston((.3, -.12, -.6), (.26, -.1, -2.6), .07); a.piston((-.3, -.12, -.6), (-.26, -.1, -2.6), .07)
    a.box("dark", (.86, .52, .66), (0, .1, -4.7), bevel=.05)
    for i in range(2): a.box("joint", (.94, .3, .12), (0, .1, -4.56 - .26 * i), bevel=.0)
    a.rod("glow", (0, .1, -5.02), (0, .1, -5.05), .17, .17, 12)
    a.box("secondary", (.3, .24, .6), (-.52, .5, -.2), bevel=.03); a.rod("glow", (-.52, .5, -.5), (-.52, .5, -.53), .09, .09, 10)
    q = Piece("pod"); out.append(q)
    loft(q, "primary", [(-.56, -.66, .66, -.76, .76), (.0, -.72, .72, -.8, .8), (.56, -.64, .64, -.74, .74)], bevel=.045, panel=.25)
    for r in range(2):
        for c in range(4):
            x = -.45 + .3 * c; y = .22 - .44 * r; q.rod("dark", (x, y, -.76), (x, y, -.88), .135, .135, 12); q.rod("accent", (x, y, -.86), (x, y, -.98), .085, .02, 10)
    q.box("secondary", (1.5, .12, .5), (0, .6, .1), bevel=.02)
    out.append(f_nozzle(.32))
    return out

# ---------------------------------------------------------------- armas (eje = -Y; -Z arriba al apuntar)
def guns(s, kind):
    r = Piece("rifle"); c = Piece("cannon")
    S = lambda *v: tuple(x * s for x in v)
    r.sym("dark", [S(.17, .4, -.3), S(.2, .34, .16), S(.2, -.9, -.32), S(.2, -.94, .14)], bevel=.025)
    c.sym("dark", [S(.32, .36, -.24), S(.32, .36, .24), S(.36, -.9, -.26), S(.36, -.9, .26), S(.18, .4, -.36), S(.18, -.94, -.4)], bevel=.03)
    if kind == "aguja":  # riel de dos agujas con bobinas
        for x in (.1, -.1): r.prism("primary", [(-.34 * s, -.3 * s), (.1 * s, -.4 * s), (-.02 * s, -2.38 * s), (-.12 * s, -2.38 * s)], (x - .04) * s, (x + .04) * s, 0, bevel=.01)
        for i in range(4): r.rod("glow" if i % 2 else "accent", S(0, -1.0 - .3 * i, -.1), S(0, -1.08 - .3 * i, -.1), .13 * s, .13 * s, 10)
        c.rod("joint", S(0, -.8, 0), S(0, -2.9, 0), .16 * s, .12 * s, 12)
        for i in range(5): c.rod("glow" if i % 2 else "secondary", S(0, -1.0 - .34 * i, 0), S(0, -1.14 - .34 * i, 0), (.3 - .03 * i) * s, (.3 - .03 * i) * s, 14)
        c.hull("primary", [S(.22, .2, -.4), S(.44, .1, 0), S(.4, -1.0, 0), S(.2, -1.3, -.3), S(.24, .2, .3), S(.2, -1, .3)], bevel=.02, mirror=True, panel=.08)
    elif kind == "autocañón":
        for x in (.12, -.12): r.rod("joint", S(x, -.8, -.1), S(x, -2.2, -.1), .08 * s, .08 * s, 10); r.rod("dark", S(x, -2.1, -.1), S(x, -2.4, -.1), .11 * s, .11 * s, 10)
        r.box("primary", S(.62, .9, .5), S(0, -.4, -.16), bevel=.04, panel=.15); r.rod("accent", S(-.3, -.4, .36), S(.3, -.4, .36), .3 * s, .3 * s, 16)
        c.rod("joint", S(0, -.8, 0), S(0, -2.6, 0), .24 * s, .24 * s, 14); c.box("dark", S(.72, .5, .5), S(0, -2.74, 0), bevel=.04); c.rod("glow", S(0, -2.98, 0), S(0, -3.0, 0), .16 * s, .16 * s, 12)
        c.box("primary", S(.9, 1.0, .86), S(0, -.3, 0), bevel=.06, panel=.2); c.rod("accent", S(0, -1.0, 0), S(0, -1.16, 0), .36 * s, .36 * s, 14)
    elif kind == "naval":
        for z in (-.24, .04): r.rod("joint", S(0, -.7, z), S(0, -2.3, z), .1 * s, .08 * s, 12); r.rod("dark", S(0, -2.2, z), S(0, -2.4, z), .12 * s, .12 * s, 12); r.rod("dark", S(0, -.8, z), S(0, -1.2, z), .15 * s, .13 * s, 12)
        r.box("primary", S(.56, .9, .66), S(0, -.3, -.1), bevel=.04, panel=.15); r.box("accent", S(.6, .14, .7), S(0, -.66, -.1), bevel=.015)
        for x in (.17, -.17): c.rod("joint", S(x, -.8, 0), S(x, -2.9, 0), .14 * s, .12 * s, 12); c.rod("dark", S(x, -.9, 0), S(x, -1.6, 0), .2 * s, .18 * s, 12); c.rod("glow", S(x, -2.9, 0), S(x, -2.92, 0), .09 * s, .09 * s, 10)
        c.box("primary", S(.96, 1.1, .8), S(0, -.3, 0), bevel=.06, panel=.2); c.box("accent", S(1.0, .16, .84), S(0, -.74, 0), bevel=.02)
    elif kind == "corto":
        r.rod("joint", S(0, -.8, -.1), S(0, -2.36, -.1), .13 * s, .13 * s, 12)
        for i in range(5): r.rod("accent", S(0, -1.0 - .24 * i, -.1), S(0, -1.08 - .24 * i, -.1), .19 * s, .19 * s, 12)
        r.sym("primary", [S(.24, .1, -.34), S(.26, .1, .06), S(.22, -.8, -.36), S(.24, -.7, .06), S(0, -.9, -.42)], bevel=.02)
        c.rod("joint", S(0, -.8, 0), S(0, -2.5, 0), .2 * s, .24 * s, 14); c.rod("accent", S(0, -2.4, 0), S(0, -2.96, 0), .28 * s, .4 * s, 14); c.rod("glow", S(0, -2.95, 0), S(0, -2.98, 0), .3 * s, .3 * s, 14)
        c.hull("primary", [S(.24, .24, -.4), S(.46, .1, 0), S(.42, -1.2, 0), S(.2, -1.5, -.32), S(.24, .24, .36), S(.2, -1.2, .32)], bevel=.025, mirror=True, panel=.08)
    else:  # sigilo: silenciador y lanzador de shurikens
        r.rod("dark", S(0, -.9, -.1), S(0, -2.4, -.1), .17 * s, .17 * s, 8); r.rod("accent", S(0, -1.0, -.1), S(0, -1.06, -.1), .19 * s, .19 * s, 8); r.box("primary", S(.4, .9, .4), S(0, -.4, -.2), bevel=.03)
        c.rod("dark", S(0, -.8, 0), S(0, -2.96, 0), .28 * s, .24 * s, 8); c.rod("glow", S(0, -2.96, 0), S(0, -2.99, 0), .15 * s, .15 * s, 8)
        for i in range(4):
            a = math.tau * i / 4 + .4; c.hull("accent", [S(math.cos(a) * .3, -1.2, math.sin(a) * .3), S(math.cos(a + .5) * .3, -1.2, math.sin(a + .5) * .3), S(math.cos(a + .1) * .95, -1.2, math.sin(a + .1) * .95), S(math.cos(a) * .3, -1.28, math.sin(a) * .3)], bevel=0)
    return [r, c]

MECHS = {"sr5": sr5, "titan_v": titan_v, "titan01": titan01, "ignis01": ignis01, "kage_pyro": kage, "m9_valkyr": m9}

if __name__ == "__main__":
    base = sys.argv[1]
    for name in (sys.argv[2:] or MECHS):
        G.OUT = os.path.join(base, name); os.makedirs(G.OUT, exist_ok=True); total = 0
        for pc in MECHS[name](): total += G.export(pc) * (2 if pc.left else 1)
        print("== %s: %d triángulos" % (name, total))
