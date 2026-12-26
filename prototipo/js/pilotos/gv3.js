/**
 * GV-3 Gaviota: modelo (caza / guardián / robot), brazos, espada y armas.
 * Script clásico: comparte el ámbito global con los demás archivos de js/ (ver README).
 */
const gvRoot = new THREE.Group();
mech.add(gvRoot);
function part(obj, poses, d = 0) {
  gvRoot.add(obj);
  PARTS.push({ obj, poses: poses.map(norm), d });
  return obj;
}
function pair(make, poses, d = 0) {
  const mir = poses.map((q) => {
    q = norm(q);
    return { p: [-q.p[0], q.p[1], q.p[2]], r: [q.r[0], -q.r[1], -q.r[2]], s: q.s };
  });
  return [part(make(-1), mir, d), part(make(1), poses, d)];
}
// fuselaje (en robot, el tronco)
const TORSO = part(
  (() => {
    const g = new THREE.Group();
    g.add(bbox(1.55, 1.1, 3.0, M.armor, 0.12));
    for (const s of [-1, 1]) {
      g.add(at(bbox(0.42, 0.76, 1.45, M.dark, 0.06), s * 0.9, -0.1, -0.25));
      for (let k = 0; k < 3; k++) g.add(at(box(0.44, 0.05, 0.05, M.joint), s * 0.9, 0.12 - k * 0.18, -0.98));
      const d = decal(DEC.gv, 0.95, 0.47);
      at(d, s * 0.79, 0.2, 0.62, 0, (s * PI) / 2, 0);
      g.add(d);
    }
    g.add(bbox(0.34, 1.16, 2.6, M.steel, 0.05));
    for (let k = 0; k < 4; k++) g.add(at(box(0.9, 0.04, 0.08, M.joint), 0, 0.57, 0.55 + k * 0.18));
    return g;
  })(),
  [{}, { p: [0, 0.2, 0.2], r: [0.12, 0, 0] }, { p: [0, 1.5, 0], r: [PI / 2, 0, 0] }],
  0.12,
);
// nariz torneada con sonda
part(
  (() => {
    const g = new THREE.Group();
    const lg = new THREE.LatheGeometry(
      [V(0.62, 0), V(0.6, 0.9), V(0.5, 1.5), V(0.3, 2.05), V(0.06, 2.4), V(0, 2.42)].map(
        (v) => new THREE.Vector2(v.x, v.y),
      ),
      18,
    );
    lg.rotateX(-PI / 2);
    lg.scale(1, 0.78, 1);
    lg.translate(0, 0, 1.2);
    g.add(new THREE.Mesh(lg, M.armor));
    g.add(at(cyl(0.025, 0.025, 0.7, M.chrome, 6), 0, 0, -1.5, PI / 2));
    g.add(at(bbox(0.5, 0.1, 0.9, M.orange, 0.03), 0, 0.38, 0.5));
    return g;
  })(),
  [
    { p: [0, 0, -2.7] },
    { p: [0, 0.5, -2.4], r: [0.12, 0, 0] },
    { p: [0, 1.7, 0.95], r: [-PI / 2, 0, 0], s: 0.8 },
  ],
  0.05,
);
// cabina con marco
part(
  (() => {
    const g = new THREE.Group();
    const sg = new THREE.SphereGeometry(0.5, 24, 16);
    sg.scale(0.8, 0.6, 1.6);
    g.add(new THREE.Mesh(sg, M.glass));
    g.add(at(bbox(0.08, 0.06, 1.5, M.joint, 0.02), 0, 0.3, 0));
    g.add(at(bbox(0.82, 0.06, 0.08, M.joint, 0.02), 0, 0.12, -0.1));
    return g;
  })(),
  [
    { p: [0, 0.62, -1.1] },
    { p: [0, 0.85, -0.9], r: [0.12, 0, 0] },
    { p: [0, 2.0, -0.6], r: [PI / 2, 0, 0], s: 0.55 },
  ],
  0.08,
);
// cabeza: casco, placa facial, visor, cresta y antena
const HEAD = part(
  (() => {
    const h = new THREE.Group();
    h.add(bbox(0.82, 0.72, 0.86, M.armor, 0.1));
    h.add(at(bbox(0.62, 0.3, 0.12, M.joint, 0.04), 0, -0.19, -0.44));
    h.add(at(box(0.62, 0.12, 0.05, M.eye), 0, 0.06, -0.46));
    h.add(at(new THREE.Mesh(new THREE.ConeGeometry(0.12, 0.8, 4), M.orange), 0, 0.65, -0.05, -0.25));
    for (const s of [-1, 1]) h.add(at(bbox(0.12, 0.5, 0.52, M.steel, 0.03), s * 0.48, 0, 0.05));
    h.add(at(cyl(0.018, 0.018, 0.75, M.chrome, 6), 0.36, 0.55, 0.15, -0.35, 0, -0.2));
    return h;
  })(),
  [{ p: [0, 0.3, -0.3], s: 0 }, { p: [0, 0.3, -0.3], s: 0 }, { p: [0, 3.45, -0.05] }],
  0.3,
);
// pecho con reactor (solo robot)
const CHEST = part(
  (() => {
    const g = new THREE.Group();
    g.add(bbox(2.1, 1.4, 0.42, M.steel, 0.08));
    for (const s of [-1, 1]) g.add(at(bbox(0.92, 0.6, 0.2, M.armor, 0.06), s * 0.5, 0.26, -0.26));
    g.add(at(cyl(0.22, 0.22, 0.08, M.core, 20), 0, -0.28, -0.25, PI / 2));
    g.add(at(new THREE.Mesh(new THREE.TorusGeometry(0.27, 0.05, 8, 24), M.chrome), 0, -0.28, -0.27));
    const d = decal(DEC.warn, 0.9, 0.22);
    at(d, 0, -0.58, -0.22, 0, PI, 0);
    g.add(d);
    return g;
  })(),
  [{ p: [0, 0, 0.2], s: 0 }, { p: [0, 0.2, 0.2], s: 0 }, { p: [0, 2.2, -0.62] }],
  0.22,
);
// cintura y pelvis (solo robot)
part(
  (() => {
    const g = new THREE.Group();
    g.add(bbox(1.05, 0.55, 0.8, M.joint, 0.06));
    g.add(at(cyl(0.3, 0.3, 1.1, M.chrome, 12), 0, 0, 0, 0, 0, PI / 2));
    return g;
  })(),
  [{ p: [0, 0.3, 0], s: 0 }, { p: [0, 0.3, 0], s: 0 }, { p: [0, 0.3, 0] }],
  0.18,
);
part(
  (() => {
    const g = new THREE.Group();
    g.add(bbox(1.6, 0.55, 1.0, M.dark, 0.08));
    g.add(at(bbox(0.6, 0.5, 0.3, M.armor, 0.06), 0, -0.1, -0.5));
    return g;
  })(),
  [{ p: [0, -0.2, 0], s: 0 }, { p: [0, -0.2, 0], s: 0 }, { p: [0, -0.12, 0] }],
  0.15,
);
// insignia gaviota
{
  const s = new THREE.Shape();
  s.moveTo(-1, 0);
  s.quadraticCurveTo(-0.5, 0.75, 0, 0.12);
  s.quadraticCurveTo(0.5, 0.75, 1, 0);
  s.lineTo(0.85, -0.08);
  s.quadraticCurveTo(0.5, 0.45, 0, -0.12);
  s.quadraticCurveTo(-0.5, 0.45, -0.85, -0.08);
  s.closePath();
  const g = new THREE.ExtrudeGeometry(s, { depth: 0.06, bevelEnabled: false, curveSegments: 10 });
  part(
    new THREE.Mesh(g, M.orange),
    [
      { p: [0, 0.57, 0.6], r: [-PI / 2, 0, 0], s: 0.55 },
      { p: [0, 0.82, 0.7], r: [-PI / 2 + 0.12, 0, 0], s: 0.55 },
      { p: [0, 2.25, -0.84], r: [0, PI, 0], s: 0.5 },
    ],
    0.12,
  );
}
// alas en flecha con contenedores de misiles
const navLights = [];
pair(
  (s) => {
    const g = new THREE.Group();
    const geo = slabGeo(
      [
        [0, -0.9],
        [s * 3.9, 0.35],
        [s * 3.9, 0.95],
        [0, 0.95],
      ],
      0.16,
      0.04,
    );
    geo.rotateX(PI / 2);
    g.add(new THREE.Mesh(geo, M.steel));
    const tip = slabGeo(
      [
        [s * 3.3, 0.15],
        [s * 3.95, 0.38],
        [s * 3.95, 0.95],
        [s * 3.3, 0.95],
      ],
      0.18,
      0.03,
    );
    tip.rotateX(PI / 2);
    g.add(new THREE.Mesh(tip, M.orange));
    const flap = slabGeo(
      [
        [s * 0.6, 0.75],
        [s * 3.0, 0.75],
        [s * 3.0, 1.05],
        [s * 0.6, 1.05],
      ],
      0.1,
      0.02,
    );
    flap.rotateX(PI / 2);
    g.add(new THREE.Mesh(flap, M.dark));
    for (const [x, z] of [
      [1.3, 0.15],
      [2.25, 0.35],
    ]) {
      g.add(at(cyl(0.13, 0.13, 1.05, M.joint, 10), s * x, -0.2, z, PI / 2));
      g.add(
        at(new THREE.Mesh(new THREE.ConeGeometry(0.13, 0.3, 10), M.orange), s * x, -0.2, z - 0.67, -PI / 2),
      );
    }
    if (s > 0) {
      const d = decal(DEC.gv, 1.4, 0.62);
      at(d, 1.9, 0.1, 0.42, -PI / 2, 0, 0);
      g.add(d);
    } else {
      const d = decal(DEC.haz, 1.1, 0.22);
      at(d, -0.85, 0.1, 0.75, -PI / 2, 0, 0);
      g.add(d);
    }
    const nl = new THREE.Mesh(new THREE.SphereGeometry(0.13, 8, 6), s < 0 ? M.navR : M.navG);
    nl.position.set(s * 3.95, 0.05, 0.55);
    g.add(nl);
    navLights.push(nl);
    return g;
  },
  [
    { p: [0.65, 0.05, 0.5], r: [0, -0.35, 0] },
    { p: [0.65, 0.3, 0.6], r: [0.12, -0.35, 0] },
    { p: [0.5, 2.4, 1.0], r: [0.95, -0.25, 0.7], s: 0.6 },
  ],
  0,
);
// derivas inclinadas
pair(
  () => {
    const geo = slabGeo(
      [
        [0.45, -0.55],
        [-0.55, -0.55],
        [-0.62, 0.62],
        [-0.18, 0.62],
      ],
      0.1,
      0.025,
    );
    geo.rotateY(PI / 2);
    return new THREE.Mesh(geo, M.steel);
  },
  [
    { p: [0.6, 0.65, 2.4], r: [0, 0, -0.3] },
    { p: [0.6, 0.85, 2.1], r: [0.12, 0, -0.3], s: 0.9 },
    { p: [0.35, 1.8, 0.7], s: 0 },
  ],
  0,
);
// piernas con rodilla articulada: en caza son los motores
const flames = [];
const legs = pair(
  () => {
    const g = new THREE.Group();
    g.add(at(bbox(0.8, 0.8, 1.7, M.dark, 0.08), 0, 0, -0.85));
    g.add(at(cyl(0.42, 0.42, 0.9, M.joint, 16), 0, 0, -1.6, 0, 0, PI / 2));
    g.add(at(bbox(0.84, 0.14, 1.0, M.steel, 0.04), 0, 0.45, -0.9));
    const shin = new THREE.Group();
    g.add(shin);
    g.userData.shin = shin;
    shin.add(at(cyl(0.36, 0.36, 0.88, M.chrome, 16), 0, 0, 0, 0, 0, PI / 2));
    shin.add(at(bbox(0.94, 0.92, 1.75, M.armor, 0.1), 0, 0, 0.88));
    shin.add(at(bbox(0.82, 0.16, 0.95, M.steel, 0.05), 0, -0.5, 0.18));
    for (let k = 0; k < 3; k++) shin.add(at(box(0.6, 0.05, 0.07, M.joint), 0, 0.47, 0.7 + k * 0.2));
    const hz = decal(DEC.haz, 0.72, 0.18);
    at(hz, 0, -0.475, 1.15, PI / 2, 0, 0);
    shin.add(hz);
    shin.add(at(bbox(1.02, 1.32, 0.46, M.steel, 0.08), 0, -0.3, 1.82));
    shin.add(at(bbox(0.92, 0.5, 0.3, M.dark, 0.05), 0, -0.95, 1.92));
    shin.add(at(cyl(0.3, 0.3, 0.06, M.glow, 16), 0, 0.05, 2.06, PI / 2));
    shin.add(at(new THREE.Mesh(new THREE.TorusGeometry(0.33, 0.06, 8, 20), M.chrome), 0, 0.05, 2.06));
    const fg = new THREE.ConeGeometry(0.34, 2, 12);
    fg.translate(0, 1, 0);
    fg.rotateX(PI / 2);
    const fl = new THREE.Mesh(fg, M.flame);
    fl.position.set(0, 0.05, 2.08);
    shin.add(fl);
    flames.push(fl);
    return g;
  },
  [
    { p: [0.55, -0.25, 1.7] },
    { p: [0.85, -1.1, 0.9], r: [1.4, 0, 0] },
    { p: [0.7, -0.75, 0.1], r: [PI / 2, 0, 0] },
  ],
  0.08,
);
// hombreras en capas con lanzamisiles y número de unidad
const SHOULDERS = pair(
  (s) => {
    const g = new THREE.Group();
    g.add(bbox(1.05, 0.8, 1.25, M.steel, 0.1));
    g.add(at(bbox(1.12, 0.26, 1.32, M.armor, 0.06), 0, 0.36, 0));
    g.add(at(bbox(1.14, 0.1, 1.34, M.orange, 0.03), 0, 0.18, 0));
    g.add(at(bbox(0.72, 0.5, 0.92, M.joint, 0.06), 0, 0.72, 0.1));
    for (let k = 0; k < 4; k++)
      g.add(at(cyl(0.08, 0.08, 0.04, M.glow, 8), -0.18 + (k % 2) * 0.36, 0.98, k > 1 ? 0.3 : -0.05));
    const d = decal(DEC.n07, 0.7, 0.35);
    at(d, s * 0.535, -0.05, 0, 0, (s * PI) / 2, 0);
    g.add(d);
    return g;
  },
  [{ p: [0.4, 0, 0], s: 0 }, { p: [0.5, 0.3, 0], s: 0 }, { p: [1.38, 2.95, 0] }],
  0.26,
);
// brazos: hombro, bíceps, codo, antebrazo blindado y mano
function makeArm(s) {
  const g = new THREE.Group();
  g.add(new THREE.Mesh(new THREE.SphereGeometry(0.36, 16, 12), M.chrome));
  g.add(at(bbox(0.56, 1.0, 0.56, M.dark, 0.06), 0, -0.62, 0));
  g.add(at(cyl(0.3, 0.3, 0.64, M.chrome, 14), 0, -1.18, 0, 0, 0, PI / 2));
  g.add(at(bbox(0.82, 1.1, 0.84, M.armor, 0.1), 0, -1.78, 0));
  g.add(at(bbox(0.08, 0.9, 0.5, M.orange, 0.02), s * 0.43, -1.78, 0));
  for (let k = 0; k < 3; k++) g.add(at(box(0.05, 0.5, 0.06, M.joint), -s * 0.43, -1.7, -0.2 + k * 0.2));
  g.add(at(bbox(0.5, 0.45, 0.56, M.joint, 0.06), 0, -2.48, 0));
  for (let k = 0; k < 3; k++)
    g.add(at(bbox(0.12, 0.32, 0.14, M.joint, 0.03), -0.15 + k * 0.15, -2.72, -0.18, 0.4));
  return g;
}
const armL = part(
  makeArm(-1),
  [
    { p: [-0.5, 0, 0], s: 0 },
    { p: [-1.0, -0.1, -0.5], r: [PI / 2, 0, 0] },
    { p: [-1.35, 2.75, 0], r: [PI / 2, 0, 0] },
  ],
  0.2,
);
const armR = part(
  makeArm(1),
  [
    { p: [0.5, 0, 0], s: 0 },
    { p: [1.0, -0.1, -0.5], r: [PI / 2, 0, 0] },
    { p: [1.35, 2.75, 0], r: [PI / 2, 0, 0] },
  ],
  0.2,
);
const gvArms = [armL, armR];
let arms = gvArms;
const gvBlade = new THREE.Group();
let blade = gvBlade;
{
  const b = box(0.12, 4.2, 0.5, M.blade);
  b.position.y = -3.6;
  gvBlade.add(b);
  gvBlade.add(at(bbox(0.3, 0.5, 0.6, M.joint, 0.05), 0, -1.4, 0));
  gvBlade.position.set(-0.55, 0, 0);
  gvBlade.visible = false;
  armL.add(gvBlade);
}
const WEAP = {
  rifle: {
    n: 'RIFLE',
    rate: 0.11,
    mag: 36,
    reload: 1.6,
    dmg: 1.4,
    speed: 300,
    spread: 0.012,
    count: 1,
    color: 0x9ff0ff,
  },
  escopeta: {
    n: 'ESCOPETA',
    rate: 0.62,
    mag: 8,
    reload: 2,
    dmg: 1.2,
    speed: 260,
    spread: 0.07,
    count: 9,
    color: 0xffd28a,
  },
  gatling: {
    n: 'AMETRALLADORA',
    rate: 0.045,
    mag: 140,
    reload: 3,
    dmg: 0.65,
    speed: 320,
    spread: 0.025,
    count: 1,
    color: 0xffe9a0,
    spin: 1,
  },
  canon: {
    n: 'CAÑÓN PESADO',
    rate: 0.95,
    mag: 6,
    reload: 2.4,
    dmg: 10,
    speed: 190,
    spread: 0,
    count: 1,
    color: 0xff8a3d,
    big: 1,
    splash: 8,
  },
  pulso: {
    n: 'RIFLE DE PULSO',
    rate: 0.16,
    mag: 30,
    reload: 1.4,
    dmg: 2,
    speed: 420,
    spread: 0.006,
    count: 1,
    color: 0x5fe8ff,
  },
  laser: {
    n: 'LÁSER',
    rate: 0.22,
    mag: 20,
    reload: 2.2,
    dmg: 3,
    speed: 600,
    spread: 0,
    count: 1,
    color: 0xd08cff,
  },
};
function makeGun(type) {
  const g = new THREE.Group(),
    mz = new THREE.Object3D();
  g.position.set(0, -2.3, -0.1);
  g.userData.muzzle = mz;
  g.add(mz);
  if (type === 'rifle') {
    g.add(at(bbox(0.44, 1.8, 0.58, M.joint, 0.05), 0, -0.6, 0));
    g.add(at(bbox(0.3, 0.55, 0.36, M.steel, 0.04), 0.34, -0.3, 0));
    for (const s of [-1, 1]) g.add(at(cyl(0.08, 0.08, 1.2, M.chrome, 10), s * 0.12, -2.0, 0));
    g.add(at(bbox(0.46, 0.2, 0.6, M.orange, 0.03), 0, 0.1, 0));
    g.add(at(bbox(0.12, 0.6, 0.2, M.dark, 0.03), 0, -0.9, -0.35));
    mz.position.y = -2.65;
  } else if (type === 'escopeta') {
    g.add(at(bbox(0.62, 1.4, 0.66, M.dark, 0.06), 0, -0.5, 0));
    g.add(at(bbox(0.56, 1.1, 0.4, M.joint, 0.05), 0, -1.7, 0));
    g.add(at(bbox(0.64, 0.15, 0.68, M.orange, 0.03), 0, -1.1, 0));
    g.add(at(cyl(0.14, 0.14, 0.3, M.chrome, 10), 0, -2.3, 0));
    mz.position.y = -2.4;
  } else if (type === 'gatling') {
    g.add(at(cyl(0.38, 0.38, 1.2, M.dark, 16), 0, -0.6, 0));
    const sp = new THREE.Group();
    sp.position.y = -1.9;
    for (let i = 0; i < 6; i++) {
      const a = (i / 6) * PI * 2;
      sp.add(at(cyl(0.07, 0.07, 1.7, M.chrome, 8), Math.cos(a) * 0.2, 0, Math.sin(a) * 0.2));
    }
    sp.add(at(new THREE.Mesh(new THREE.TorusGeometry(0.28, 0.05, 6, 16), M.joint), 0, -0.7, 0, PI / 2));
    g.add(sp);
    g.userData.spin = sp;
    g.add(at(bbox(0.5, 0.62, 0.52, M.steel, 0.05), 0.46, -0.5, 0));
    mz.position.y = -2.8;
  } else if (type === 'canon') {
    g.add(at(bbox(0.66, 2.2, 0.76, M.dark, 0.07), 0, -0.9, 0));
    g.add(at(cyl(0.22, 0.28, 1.8, M.joint, 16), 0, -2.8, 0));
    for (let i = 0; i < 3; i++)
      g.add(
        at(new THREE.Mesh(new THREE.TorusGeometry(0.3, 0.06, 6, 18), M.glow), 0, -2.2 - i * 0.45, 0, PI / 2),
      );
    g.add(at(cyl(0.3, 0.3, 0.18, M.chrome, 16), 0, -3.65, 0));
    mz.position.y = -3.8;
  } else if (type === 'pulso') {
    g.add(at(bbox(0.42, 1.6, 0.56, SRM.gun, 0.05), 0, -0.55, 0));
    g.add(at(bbox(0.46, 0.9, 0.3, SRM.white, 0.05), 0, -1.5, -0.08));
    g.add(at(cyl(0.09, 0.11, 1.4, SRM.dark, 10), 0, -2.3, 0));
    for (let i = 0; i < 3; i++)
      g.add(
        at(
          new THREE.Mesh(new THREE.TorusGeometry(0.15, 0.035, 6, 14), SRM.glow),
          0,
          -1.85 - i * 0.3,
          0,
          PI / 2,
        ),
      );
    g.add(at(bbox(0.12, 0.5, 0.24, SRM.amber, 0.03), 0, -0.5, -0.36));
    g.add(at(bbox(0.2, 0.7, 0.2, SRM.dark, 0.03), 0.3, -0.9, 0.05));
    mz.position.y = -3.05;
  } else {
    g.add(at(bbox(0.42, 2, 0.52, M.joint, 0.05), 0, -0.8, 0));
    g.add(at(cyl(0.15, 0.15, 1.4, M.dark, 12), 0, -2.4, 0));
    g.add(at(box(0.1, 1.4, 0.1, new THREE.MeshBasicMaterial({ color: 0xd08cff })), 0.23, -0.9, -0.2));
    g.add(at(cyl(0.2, 0.2, 0.1, M.chrome, 12), 0, -3.1, 0));
    mz.position.y = -3.2;
  }
  g.traverse((o) => {
    if (o.isMesh) o.castShadow = true;
  });
  return g;
}
const gvGuns = [null, null],
  srGuns = [null, null];
let guns = gvGuns;
function equip(i, type) {
  if (guns[i]) arms[i].remove(guns[i]);
  guns[i] = makeGun(type);
  MS.upgrade(guns[i], UPG);
  if (CH === 2) guns[i].position.set(0, -2.9, -0.1);
  if (CH === 3) guns[i].position.set(0, -3.35, -0.1);
  arms[i].add(guns[i]);
  P.arms[i] = { w: type, ammo: WEAP[type].mag, rel: 0, cd: 0, spin: 0 };
}
