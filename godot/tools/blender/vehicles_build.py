"""Piezas de vehículo de los cinco mechas que se transforman con su propio cuerpo (E8).

El vehículo ES el robot plegado (poses en scripts/mecha/VehicleMorph.gd). Aquí solo se modela lo que
lo completa: ruedas, orugas, caja, carenados. Viajan escondidas en el cuerpo y salen al transformarse.
Uso:  python3 tools/blender/vehicles_build.py art/models [id ...]
Luego: godot --headless --import  y  godot --headless res://tools/bake_vehicles.tscn
(el horneado junta robot plegado + piezas en vehicle.res; si cambia una pose o una pieza, se repite).
Origen de cada pieza = su punto de giro. +X derecha, +Y arriba, -Z al frente. Las _l se espejan.
"""
import sys, os, math
import gv3_build as G
from gv3_build import Piece, rotz, rotx
import mechs_build as M
from mechs_build import loft, bolts

TAU = math.tau

def tire(name, r, w, hub="secondary", lugs=16, spokes=6, slick=False):
    """Rueda centrada, eje X, con taco, llanta hundida y tuercas por las dos caras."""
    p = Piece(name)
    p.rod("tire", (-w * .36, 0, 0), (w * .36, 0, 0), r, r, 28)
    p.rod("tire", (-w * .5, 0, 0), (w * .5, 0, 0), r * .9, r * .9, 28)
    if not slick:
        for i in range(lugs):
            a = TAU * i / lugs
            for s in (1, -1):
                b = a + (TAU / lugs * .5 if s < 0 else 0)
                p.box("tire", (w * .42, r * .1, r * .17), (s * w * .24, math.cos(b) * r * .995, math.sin(b) * r * .995), rot=rotx(math.degrees(b)), bevel=0)
    for s in (1, -1):
        p.rod("joint", (s * w * .40, 0, 0), (s * w * .515, 0, 0), r * .66, r * .68, 22)
        p.rod("dark", (s * w * .42, 0, 0), (s * w * .53, 0, 0), r * .56, r * .56, 22)
        for i in range(spokes):
            a = TAU * i / spokes
            p.box(hub, (w * .1, r * .5, r * .15), (s * w * .53, math.cos(a) * r * .33, math.sin(a) * r * .33), rot=rotx(math.degrees(a)), bevel=.012)
        p.rod("accent", (s * w * .5, 0, 0), (s * w * .64, 0, 0), r * .2, r * .15, 12)
        for i in range(spokes):
            a = TAU * (i + .5) / spokes; p.rod("joint", (s * w * .52, math.cos(a) * r * .44, math.sin(a) * r * .44), (s * w * .57, math.cos(a) * r * .44, math.sin(a) * r * .44), r * .04, r * .035, 6)
    return p

# ------------------------------------------------------------ TITÁN-V: camión blindado
def titan_v():
    out = [tire("kit_wheel", .86, .74, "secondary", 16, 6)]
    # Pared de la caja: origen = bisagra inferior, al centro. Largo 4.5 (z), alto 2.35.
    p = Piece("kit_wall_l", True); out.append(p)
    L, H = 2.28, 2.3
    p.hull("primary", [(-.05, 0, -L), (.10, .06, -L), (.12, H * .8, -L), (-.16, H, -L + .12), (-.26, H - .06, -L + .12), (-.05, 0, L), (.10, .06, L), (.12, H * .8, L), (-.16, H, L - .12), (-.26, H - .06, L - .12)], bevel=.04)
    for i in range(4):   # paneles hundidos con costilla
        z = -L + .57 + 1.14 * i
        p.box("secondary", (.1, 1.22, .86), (.11, 1.12, z), bevel=.03, panel=.1)
        p.box("dark", (.06, .5, .6), (.165, 1.28, z), bevel=.015)
        for k in range(3): p.box("joint", (.05, .06, .54), (.2, 1.12 + .15 * k, z), bevel=0)
    for i in range(5):
        z = -L + 1.14 * i; z = max(min(z, L - .06), -L + .06)
        p.hull("dark", [(.1, .04, z - .08), (.1, .04, z + .08), (.24, .12, z - .06), (.24, .12, z + .06), (.22, H * .78, z - .06), (.22, H * .78, z + .06), (.0, H - .02, z - .08), (.0, H - .02, z + .08)], bevel=.014)
    p.box("accent", (.08, .13, 2 * L - .1), (.16, .34, 0), bevel=.014)
    p.box("accent", (.05, .1, 2 * L - .1), (.17, .16, 0), bevel=0)
    for z in (-L + .2, L - .2): p.box("glow", (.06, .1, .26), (.2, .5, z), bevel=0)
    p.rod("joint", (0, 0, -L), (0, 0, L), .09, .09, 10)
    # Guardabarros doble del eje trasero
    p = Piece("kit_fender_l", True); out.append(p)
    for z0 in (0,):
        pts = [(-1.16, -.3), (-.95, .35), (-.5, .72), (.5, .72), (.95, .35), (1.16, -.3)]
        for a, b in zip(pts, pts[1:]):
            p.hull("dark", [(x, y + dy, z) for x in (-.42, .44) for (z, y) in (a, b) for dy in (0, .12)], bevel=.02)
        p.box("accent", (.05, .12, 1.0), (.46, .78, 0), bevel=0)
    # Techo: dos hojas con lucernas y raíles
    p = Piece("kit_roof_l", True); out.append(p)
    p.hull("secondary", [(-1.98, .06, -L + .1), (0, -.1, -L + .1), (-1.98, .22, -L + .1), (-.12, .08, -L + .1), (-1.98, .06, L - .1), (0, -.1, L - .1), (-1.98, .22, L - .1), (-.12, .08, L - .1)], bevel=.03, panel=.3)
    for i in range(3): p.box("dark", (1.0, .1, .72), (-1.1, .2, -1.45 + 1.45 * i), rot=rotz(-5), bevel=.02, panel=.1)
    p.box("joint", (.12, .14, 4.2), (-.4, .14, 0), bevel=.02)
    # Portón trasero con paragolpes y luces
    p = Piece("kit_door"); out.append(p)
    p.sym("primary", [(1.95, 0, -.08), (1.95, 1.85, -.08), (1.7, 2.2, -.08), (1.95, 0, .08), (1.92, 1.82, .1), (1.68, 2.16, .1)], bevel=.035, panel=.4)
    for s in (1, -1):
        p.box("secondary", (1.5, 1.5, .1), (.88 * s, 1.08, .13), bevel=.03, panel=.2)
        p.rod("joint", (.2 * s, .4, .22), (.2 * s, 1.9, .22), .045, .045, 8)
        for y in (.7, 1.5): p.box("dark", (.34, .1, .08), (.24 * s, y, .22), bevel=.012)
        p.box("dark", (.5, .34, .14), (1.55 * s, -.16, .2), bevel=.03); p.box("glow", (.4, .11, .06), (1.55 * s, -.09, .29), bevel=0); p.box("accent", (.4, .09, .06), (1.55 * s, -.23, .29), bevel=0)
    p.box("accent", (4.1, .26, .34), (0, -.42, .16), bevel=.05); bolts(p, "dark", [(.6, -.42, .34), (1.2, -.42, .34), (1.8, -.42, .34)], .05, (0, 0, .04), True)
    for i in range(3): p.box("joint", (.9, .06, .14), (0, -.02 - .12 * i, .22), bevel=0)
    return out

# ------------------------------------------------------------ TITÁN-01: acorazado terrestre
def titan01():
    out = [tire("kit_wheel", .52, .5, "accent", 0, 6, True)]
    p = Piece("kit_track_l", True); out.append(p)   # oruga completa; origen al centro, y = suelo
    Z0, Z1, R = -3.75, 3.75, .82
    path = []
    n = 9
    for i in range(n + 1): a = math.pi * i / n; path.append((Z1 + math.sin(a) * R * .9, 1.02 - math.cos(a) * R))     # trasera (abajo→arriba)
    for i in range(n + 1): a = math.pi * i / n; path.append((Z0 - math.sin(a) * R * .9, 1.02 + math.cos(a) * R))     # delantera
    segs = []
    for (za, ya), (zb, yb) in zip(path, path[1:] + path[:1]):
        d = math.hypot(zb - za, yb - ya); k = max(1, round(d / .34))
        for j in range(k): t = (j + .5) / k; segs.append((za + (zb - za) * t, ya + (yb - ya) * t, math.degrees(math.atan2(yb - ya, zb - za)), d / k))
    for z, y, a, d in segs:   # eslabones con garra
        p.box("dark", (1.06, .13, d * .84), (0, y, z), rot=rotx(-a), bevel=0)
        nx = math.radians(-a)
        p.box("joint", (.98, .11, d * .3), (0, y + math.cos(nx) * -.1, z + math.sin(nx) * -.1), rot=rotx(-a), bevel=0)
    p.hull("dark", [(x, y, z) for x in (-.36, .2) for (y, z) in ((.42, -3.9), (1.6, -3.9), (1.6, 3.9), (.42, 3.9))], bevel=.05)
    # Faldón blindado por tramos sobre la oruga
    for i in range(5):
        z = -3.1 + 1.55 * i
        p.hull("primary" if i % 2 == 0 else "secondary", [(.56, 1.94, z - .74), (.56, 1.94, z + .74), (.70, 1.5, z - .74), (.70, 1.5, z + .74), (.66, .98, z - .62), (.66, .98, z + .62), (.48, 1.9, z - .74), (.48, 1.9, z + .74), (.56, 1.0, z - .62), (.56, 1.0, z + .62)], bevel=.03, panel=.2)
        bolts(p, "dark", [(.70, 1.45, z - .55), (.70, 1.45, z + .55)], .045, (.05, 0, 0))
    p.box("accent", (.06, .13, 7.4), (.7, 1.66, 0), bevel=0)
    p.hull("secondary", [(-.6, 1.98, -4.5), (.66, 1.98, -4.5), (-.6, 2.12, -4.4), (.62, 2.1, -4.4), (-.6, 1.98, 4.4), (.66, 1.98, 4.4), (-.6, 2.12, 4.3), (.62, 2.1, 4.3)], bevel=.03, panel=.4)
    for z in (Z0, Z1):   # rueda motriz y tensora
        p.rod("joint", (-.4, 1.02, z), (.52, 1.02, z), .62, .62, 16); p.rod("accent", (.5, 1.02, z), (.6, 1.02, z), .3, .24, 12)
        for i in range(8): a = TAU * i / 8; p.box("joint", (.16, .2, .14), (.4, 1.02 + math.cos(a) * .68, z + math.sin(a) * .68), rot=rotx(math.degrees(a)), bevel=0)
    # Popa: cubierta sobre las piernas, torre de popa y espejo con timones
    p = Piece("kit_stern"); out.append(p)     # origen: centro de cubierta (y = cubierta)
    loft(p, "primary", [(-1.15, -1.75, 1.75, -.4, 3.5, .16), (-.45, -2.0, 2.0, -.7, 3.8, .16), (0, -2.05, 2.05, -.7, 3.85, .16)], bevel=.05, panel=.5)
    loft(p, "accent", [(-1.5, -1.5, 1.5, -.2, 3.2, .16), (-1.1, -1.8, 1.8, -.4, 3.54, .16)], bevel=.04)
    loft(p, "secondary", [(-.02, -2.1, 2.1, -.7, 3.9, .16), (.12, -2.0, 2.0, -.64, 3.8, .16)], bevel=.03, panel=.6)
    for s in (1, -1):
        for i in range(8): p.rod("joint", (1.92 * s, .1, -.2 + .52 * i), (1.92 * s, .44, -.2 + .52 * i), .022, .022, 5)
        p.rod("joint", (1.92 * s, .42, -.25), (1.92 * s, .42, 3.5), .022, .022, 5); p.rod("joint", (1.92 * s, .27, -.25), (1.92 * s, .27, 3.5), .018, .018, 5)
        for z in (.4, 1.5, 2.6): p.rod("glow", (2.0 * s, -.5, z), (2.06 * s, -.5, z), .11, .11, 10); p.rod("dark", (1.95 * s, -.5, z), (2.04 * s, -.5, z), .17, .17, 12)
        p.box("dark", (.5, .5, .4), (1.05 * s, -.5, 3.95), bevel=.05)
    loft(p, "primary", [(.1, -.85, .85, 1.7, 3.1, .2), (.75, -.7, .7, 1.85, 2.95, .2)], bevel=.04, panel=.2)     # torre de popa
    loft(p, "secondary", [(.75, -.8, .8, 1.75, 3.0, .2), (.95, -.72, .72, 1.8, 2.9, .2)], bevel=.03)
    p.rod("joint", (0, .9, 2.4), (0, 1.75, 2.4), .06, .04, 8); p.box("secondary", (1.2, .3, .08), (0, 1.6, 2.36), bevel=.02); p.box("joint", (1.1, .05, .1), (0, 1.6, 2.31), bevel=0)
    for x in (.24, -.24): p.rod("dark", (x, .5, 3.0), (x, .62, 4.3), .09, .07, 10)
    for x in (-1.3, 1.3): p.rod("dark", (x, .1, 1.2), (x, .36, 1.2), .3, .24, 12); p.rod("joint", (x, .3, 1.2), (x, .3, .3), .05, .045, 8); p.rod("joint", (x + .12, .3, 1.2), (x + .12, .3, .3), .05, .045, 8)
    return out

# ------------------------------------------------------------ M-9: jeep artillado y helicóptero
def m9():
    out = [tire("kit_wheel", 1.06, .92, "primary", 18, 5)]
    p = Piece("kit_bumper"); out.append(p)      # defensa: parrilla, faros, cabrestante. Origen al centro
    loft(p, "primary", [(-.55, -1.3, 1.3, -.1, 1.2, .14), (.2, -1.45, 1.45, -.35, 1.3, .14), (.62, -1.4, 1.4, .1, 1.3, .14)], bevel=.05, panel=.25)
    p.box("dark", (1.5, .62, .14), (0, .05, -.36), bevel=.03)
    for i in range(7): p.box("joint", (.1, .56, .1), (-.6 + .2 * i, .05, -.43), bevel=.012)
    for s in (1, -1):
        p.rod("dark", (1.05 * s, .1, -.2), (1.05 * s, .1, -.42), .27, .25, 16); p.rod("glow", (1.05 * s, .1, -.4), (1.05 * s, .1, -.445), .19, .18, 14)
        p.rod("joint", (.85 * s, -.7, -.62), (.85 * s, .62, -.62), .06, .06, 8); p.box("dark", (.18, .3, .5), (.85 * s, -.42, -.4), bevel=.02)
        p.box("accent", (.3, .16, .2), (1.62 * s, -.42, -.52), bevel=.03)
    p.box("dark", (3.5, .34, .34), (0, -.45, -.5), bevel=.05); p.rod("joint", (-1.0, .6, -.62), (1.0, .6, -.62), .06, .06, 8); p.rod("joint", (-1.0, .2, -.62), (1.0, .2, -.62), .05, .05, 8)
    p.rod("joint", (-.42, -.42, -.7), (.42, -.42, -.7), .13, .13, 12); p.rod("accent", (-.5, -.42, -.7), (-.42, -.42, -.7), .18, .18, 12); p.rod("accent", (.42, -.42, -.7), (.5, -.42, -.7), .18, .18, 12)
    p = Piece("kit_fender_l", True); out.append(p)   # origen = eje de la rueda
    pts = [(-1.36, .2), (-1.02, .98), (-.45, 1.3), (.45, 1.3), (1.02, .98), (1.36, .2)]
    for a, b in zip(pts, pts[1:]): p.hull("primary", [(x, y + dy, z) for x in (-.5, .56) for (z, y) in (a, b) for dy in (0, .1)], bevel=.022)
    p.box("dark", (.08, .1, 1.0), (.56, 1.36, 0), bevel=0); p.box("accent", (.7, .05, .22), (.02, 1.42, .1), bevel=0)
    p.piston((-.55, 1.0, -.25), (-.5, 0, -.1), .1); p.piston((-.55, 1.0, .25), (-.5, 0, .1), .1); p.box("joint", (.5, .16, .3), (-.72, 0, 0), bevel=.03)
    p = Piece("kit_bed"); out.append(p)         # batea y jaula. Origen: centro del piso
    loft(p, "secondary", [(-.4, -1.35, 1.35, -1.5, 1.7, .1), (.0, -1.5, 1.5, -1.6, 1.85, .1)], bevel=.04)
    for s in (1, -1):
        p.hull("primary", [(1.4 * s, 0, -1.6), (1.55 * s, .7, -1.6), (1.4 * s, .7, -1.6), (1.28 * s, 0, -1.6), (1.4 * s, 0, 1.85), (1.55 * s, .62, 1.85), (1.4 * s, .62, 1.85), (1.28 * s, 0, 1.85)], bevel=.03, panel=.25)
        p.cable("joint", [(1.3 * s, .1, -1.45), (1.18 * s, 1.75, -1.1), (1.18 * s, 1.75, .5), (1.3 * s, .4, 1.6)], .075)
        p.box("dark", (.22, .5, .85), (1.68 * s, .32, -.3), bevel=.04); p.box("accent", (.05, .1, .7), (1.8 * s, .45, -.3), bevel=0)
        p.box("glow", (.3, .12, .05), (1.2 * s, .45, 1.93), bevel=0)
    p.rod("joint", (-1.18, 1.75, -1.1), (1.18, 1.75, -1.1), .075, .075, 8); p.rod("joint", (-1.18, 1.75, .5), (1.18, 1.75, .5), .075, .075, 8)
    p.box("primary", (2.9, .62, .12), (0, .3, 1.84), bevel=.03, panel=.25); p.box("dark", (1.0, .6, .7), (.5, .32, .9), bevel=.05); p.box("primary", (.7, .5, .6), (-.7, .28, 1.0), bevel=.05, panel=.1)
    for i in range(3): p.box("glow", (.22, .12, .08), (-.4 + .4 * i, 1.86, -1.14), bevel=0)
    # Helicóptero: cabina en tándem, cola y patines
    p = Piece("kit_canopy"); out.append(p)       # origen: base trasera de la cabina
    p.sym("primary", [(1.05, -.75, .4), (1.12, 0, .4), (.7, .55, .4), (.95, -.7, -1.0), (1.0, -.05, -1.0), (.45, -.55, -2.6), (.4, -.15, -2.6), (0, -.5, -3.0), (.6, .5, -.2)], bevel=.05, panel=.25)
    p.sym("glass", [(.62, .5, .2), (.98, .02, .1), (.5, 1.0, .0), (.55, 1.0, -.7), (.94, .0, -1.0), (.5, .72, -1.3), (.66, -.02, -1.9), (.2, .1, -2.35)], bevel=.02)
    for z, w, h in ((-.35, .8, 1.02), (-1.0, .76, .92)): p.hull("dark", [(sx * w * k, y, z + dz) for sx in (1, -1) for k, y in ((1.28, .0), (.74, h)) for dz in (-.05, .05)], bevel=.01)
    p.box("dark", (.12, .1, 2.3), (0, 1.0, -.5), rot=rotx(6), bevel=.015)
    p.rod("dark", (0, -.55, -2.3), (0, -1.05, -2.3), .3, .26, 14); p.rod("glow", (0, -.8, -2.5), (0, -.8, -2.62), .14, .14, 12); p.rod("joint", (0, -1.0, -2.3), (0, -1.05, -3.7), .075, .06, 10)
    for s in (1, -1): p.box("accent", (.05, .2, .9), (1.09 * s, -.3, -.2), bevel=0)
    p = Piece("kit_tail"); out.append(p)         # botalón y deriva. Origen: unión con los pies
    loft_z = [(0, .55), (1.2, .36), (2.6, .2)]
    for (za, ra), (zb, rb) in zip(loft_z, loft_z[1:]): p.hull("primary", [(sx * r, sy * r + .1 * z, z) for z, r in ((za, ra), (zb, rb)) for sx in (1, -1) for sy in (1, -1)], bevel=.05, panel=.2)
    p.prism("primary", [(1.7, .1), (2.5, 2.0), (3.2, 2.0), (2.9, .2)], -.09, .09, .1, bevel=.03, panel=.2); p.prism("accent", [(2.36, 1.65), (2.5, 2.0), (3.2, 2.0), (3.14, 1.65)], -.1, .1, 0, bevel=0)
    p.prism("primary", [(2.0, .1), (2.7, -.8), (3.0, -.75), (2.7, .1)], -.07, .07, .1, bevel=.02)
    for s in (1, -1): p.hull("secondary", [(.2 * s, .2, 1.5), (.2 * s, .2, 2.3), (1.4 * s, .28, 1.85), (1.4 * s, .28, 2.35), (.2 * s, .32, 1.6), (.2 * s, .32, 2.2)], bevel=.02, panel=.1)
    p.rod("joint", (0, 1.6, 2.75), (.4, 1.6, 2.75), .13, .1, 10)
    p = Piece("kit_skid_l", True); out.append(p)
    p.cable("dark", [(0, .28, -2.3), (0, 0, -1.9), (0, 0, 1.9)], .11); p.cable("joint", [(0, 0, -1.1), (-.35, 1.0, -.9)], .08); p.cable("joint", [(0, 0, 1.1), (-.35, 1.0, .9)], .08)
    return out

# ------------------------------------------------------------ SR-5: moto de asalto
def sr5():
    out = []
    for nm, r, w in (("kit_wheel_f", 1.25, .56), ("kit_wheel_b", 1.32, .86)):
        p = tire(nm, r, w, "primary", 0, 5, True); out.append(p)
        for s in (1, -1):
            for i in range(20):   # aro de energía
                a, b = TAU * i / 20, TAU * (i + .8) / 20
                p.hull("glow", [(s * x, math.cos(t) * q, math.sin(t) * q) for x in (w * .45, w * .47) for t in (a, b) for q in (r * .74, r * .79)], bevel=0)
        for i in range(24):
            a = TAU * i / 24; p.box("dark", (w * .5, r * .03, r * .06), (0, math.cos(a) * r, math.sin(a) * r), rot=rotx(math.degrees(a)), bevel=0)
    p = Piece("kit_fork_l", True); out.append(p)  # de la muñeca al eje; origen = eje
    p.rod("joint", (-.12, 0, 0), (.12, 0, 0), .24, .24, 14); p.rod("glow", (.1, 0, 0), (.15, 0, 0), .13, .13, 12)
    p.hull("primary", [(-.08, -.2, -.2), (.1, -.2, -.2), (-.08, .3, -.34), (.1, .3, -.34), (-.08, 1.5, .5), (.1, 1.5, .5), (-.08, 1.3, 1.1), (.1, 1.3, 1.1), (0, 0, .3)], bevel=.03, panel=.12)
    p.piston((0, .1, .1), (0, 1.5, .9), .12); p.prism("accent", [(-.1, .35), (.3, 1.35), (.42, 1.35), (.1, .4)], .1, .16, 0, bevel=.01)
    p = Piece("kit_swing_l", True); out.append(p)  # basculante trasero; origen = eje
    p.rod("joint", (-.14, 0, 0), (.14, 0, 0), .3, .3, 14); p.rod("glow", (.12, 0, 0), (.17, 0, 0), .17, .17, 12)
    p.hull("secondary", [(-.08, -.22, .2), (.1, -.22, .2), (-.08, .24, .2), (.1, .24, .2), (-.08, .2, -2.0), (.1, .2, -2.0), (-.08, .7, -2.0), (.1, .7, -2.0)], bevel=.03, panel=.15); p.piston((0, .3, -.3), (0, 1.2, -1.5), .1)
    p = Piece("kit_cowl"); out.append(p)          # carenado: punta, faro doble y pantalla. Origen: base
    p.sym("primary", [(.78, .0, .7), (.62, .62, .8), (.5, -.35, -.3), (.34, .3, -.75), (0, .12, -1.45), (0, -.3, -1.0), (0, .62, -.35), (.4, .62, .1), (.72, -.2, .5)], bevel=.035, panel=.14)
    p.sym("glass", [(.36, .6, -.2), (.5, .62, .6), (.24, 1.28, .85), (0, 1.36, .85), (0, .7, -.35), (.3, 1.1, .9)], bevel=.015)
    for s in (1, -1):
        p.hull("glow", [(.16 * s, .1, -1.22), (.5 * s, .24, -.62), (.5 * s, .1, -.62), (.16 * s, .0, -1.2), (.3 * s, .1, -.6)], bevel=0)
        p.prism("accent", [(-.7, .3), (.1, .75), (.9, .95), (.75, .72), (1.2, .7), (.2, .4)], .62 * s, .68 * s, 0, bevel=.01)
        p.rod("joint", (.3 * s, .55, .75), (1.25 * s, .72, .95), .07, .06, 8); p.rod("dark", (.95 * s, .67, .89), (1.36 * s, .74, .97), .11, .11, 10)
    p = Piece("kit_seat"); out.append(p)          # sillín y colín con luz y toberas. Origen: frente del sillín
    p.sym("dark", [(.4, .12, 0), (.44, .1, 1.3), (.2, .34, .1), (.2, .3, 1.2), (.4, -.15, .1), (.36, -.1, 1.3)], bevel=.06)
    p.sym("primary", [(.5, .05, 1.1), (.36, .52, 1.25), (.42, .15, 2.2), (.12, .82, 2.5), (.2, .55, 2.75), (.46, -.2, 1.1), (.3, .0, 2.4)], bevel=.035, panel=.12)
    p.box("glow", (.62, .08, .06), (0, .42, 2.72), rot=rotx(-15), bevel=0)
    for s in (1, -1):
        p.nozzle((.3 * s, -.05, 1.9), (.3 * s, .02, 2.75), .2)
        p.prism("accent", [(1.2, .2), (2.3, .6), (3.2, 1.35), (2.7, .55), (2.9, .5), (1.9, .1)], .46 * s, .51 * s, 0, bevel=.01)
    return out

# ------------------------------------------------------------ IGNIS-01: meteoro (caparazón de brasas)
def ignis01():
    out = []
    specs = (("kit_shell_a", 1.62, 58, 1.0), ("kit_shell_b", 1.95, 62, 1.05), ("kit_shell_c", 2.1, 56, .95))
    for k, (nm, R, half, dz) in enumerate(specs):   # bandas arqueadas; origen = eje del arco
        p = Piece(nm); out.append(p)
        n = 5
        for i in range(n):
            a0 = math.radians(-half + 2 * half * i / n + 1.4); a1 = math.radians(-half + 2 * half * (i + 1) / n - 1.4)
            f = lambda a, r, z: (math.sin(a) * r * 1.12, math.cos(a) * r, z)
            p.hull("primary", [f(a, r, z) for a in (a0, a1) for r, z in ((R, -dz * .62), (R - .16, -dz * .62), (R + .12, dz * .3), (R - .1, dz * .3), (R + .02, dz * .62), (R - .12, dz * .62))], bevel=.03, panel=.2)
            p.hull("glow", [f(a, r, z) for a in (a0, a1) for r, z in ((R - .14, dz * .5), (R - .2, dz * .5), (R - .14, dz * .72), (R - .2, dz * .72))], bevel=0)
            if i in (1, 2, 3):   # espinas doradas
                m = (a0 + a1) / 2; h = .95 if i == 2 else .62
                p.hull("accent", [f(m - .12, R, -.2), f(m + .12, R, -.2), f(m, R + .02, dz * .42), f(m, R + h, dz * .62 + h * .75)], bevel=.012)
        p.hull("accent", [(math.sin(a) * r * 1.12, math.cos(a) * r, z) for a in (math.radians(-half), math.radians(-half + 5)) for r, z in ((R + .06, -dz * .5), (R - .2, -dz * .5), (R + .16, dz * .5), (R - .2, dz * .5))], bevel=.02, mirror=True)
    p = Piece("kit_tailfire_l", True); out.append(p)  # aleta-tobera
    p.nozzle((0, 0, -.5), (0, 0, .75), .46); p.prism("accent", [(-.5, .3), (.2, 1.3), (.95, 1.75), (.7, .9), (.9, .35)], -.06, .06, .1, bevel=.02); p.prism("glow", [(-.1, .45), (.3, 1.1), (.72, 1.42), (.5, .8), (.6, .45)], -.08, .08, 0, bevel=0)
    return out

KITS = {"titan_v": titan_v, "titan01": titan01, "m9_valkyr": m9, "sr5": sr5, "ignis01": ignis01}
if __name__ == "__main__":
    for name in (sys.argv[2:] or KITS):
        G.OUT = os.path.join(sys.argv[1], name); tot = 0
        for pc in KITS[name](): t = G.export(pc); tot += t; print("   %s %d" % (pc.name, t))
        print("== %s kit: %d" % (name, tot))
