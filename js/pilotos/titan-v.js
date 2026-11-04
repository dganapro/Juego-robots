/**
 * TITÁN-V: modelo (vehículo / guardián / vuelo) y su lógica.
 * Script clásico: comparte el ámbito global con los demás archivos de js/ (ver README).
 */
// ---------- TITÁN-V (diseño original del Escuadrón Gaviota): transporte blindado ↔ guardián ↔ interceptor ----------
const tGuns = [null, null];
const tRoot = new THREE.Group();
tRoot.visible = false;
mech.add(tRoot);
const TM = {
  gun: mat(0x4a515c, 0.55, 0.38),
  light: mat(0x8d97a5, 0.45, 0.42),
  amber: mat(0xffa526, 0.3, 0.36, { emissive: 0x4a2a00 }),
  dark: new THREE.MeshStandardMaterial({
    color: 0x1b1f27,
    metalness: 0.6,
    roughness: 0.5,
    envMap: envTex,
    envMapIntensity: 0.6,
  }),
  glass: new THREE.MeshStandardMaterial({
    color: 0x1d2a36,
    metalness: 0.8,
    roughness: 0.08,
    envMap: envTex,
    envMapIntensity: 1.2,
  }),
  tire: new THREE.MeshStandardMaterial({ color: 0x121418, metalness: 0.1, roughness: 0.85 }),
  chrome: M.chrome,
  core: new THREE.MeshBasicMaterial({ color: 0xffa13a }),
  glow: new THREE.MeshBasicMaterial({ color: 0xffc070 }),
  energy: new THREE.MeshBasicMaterial({
    color: 0xffa94a,
    transparent: true,
    opacity: 0.5,
    blending: THREE.AdditiveBlending,
    depthWrite: false,
    side: THREE.DoubleSide,
  }),
  energyHot: new THREE.MeshBasicMaterial({
    color: 0xffe2a8,
    transparent: true,
    opacity: 0.75,
    blending: THREE.AdditiveBlending,
    depthWrite: false,
    side: THREE.DoubleSide,
  }),
  flame: new THREE.MeshBasicMaterial({
    color: 0xff9a3a,
    transparent: true,
    opacity: 0.85,
    blending: THREE.AdditiveBlending,
    depthWrite: false,
  }),
};
TM.tire.userData.noHull = true;
TM.glass.userData.noHull = true;
for (const k of ['gun', 'light', 'amber']) addRim(TM[k], 0xffc890, 0.2);
const TPARTS = [];
function tPart(obj, poses, d = 0) {
  tRoot.add(obj);
  TPARTS.push({ obj, poses: poses.map(norm), d });
  return obj;
}
function tPair(make, poses, d = 0) {
  const mir = poses.map((q) => {
    q = norm(q);
    return { p: [-q.p[0], q.p[1], q.p[2]], r: [q.r[0], -q.r[1], -q.r[2]], s: q.s };
  });
  return [tPart(make(-1), mir, d), tPart(make(1), poses, d)];
}
function tApply(m) {
  m = clamp(m || 0, 0, 2);
  const i = Math.min(1, Math.floor(m)),
    t0 = m - i;
  for (const pt of TPARTS) {
    const a = pt.poses[i],
      b = pt.poses[i + 1],
      o = pt.obj,
      t = ss(0, 1, clamp((t0 - pt.d) / (1 - DMAX), 0, 1));
    o.position.set(lerp(a.p[0], b.p[0], t), lerp(a.p[1], b.p[1], t), lerp(a.p[2], b.p[2], t));
    o.rotation.set(lerp(a.r[0], b.r[0], t), lerp(a.r[1], b.r[1], t), lerp(a.r[2], b.r[2], t));
    const s = lerp(a.s, b.s, t);
    o.scale.setScalar(Math.max(s, 0.001));
    o.visible = s > 0.02;
  }
}
const tWheels = [];
function tWheel(r = 0.45, w = 0.4) {
  const g = g3();
  add(g, cyl(r, r, w, TM.tire, 20), 0, 0, 0, 0, 0, PI / 2);
  add(g, cyl(r * 0.58, r * 0.58, w + 0.04, TM.light, 12), 0, 0, 0, 0, 0, PI / 2);
  add(g, cyl(r * 0.2, r * 0.2, w + 0.08, TM.amber, 8), 0, 0, 0, 0, 0, PI / 2);
  for (let k = 0; k < 5; k++) {
    const b = box(w + 0.06, 0.06, r * 0.9, TM.dark);
    b.rotation.x = (k * PI) / 5;
    g.add(b);
  }
  tWheels.push(g);
  return g;
}
// piernas: en el camión son el chasis trasero con dos ejes
const tLegs = tPair(
  (s) => {
    const g = g3();
    add(g, new THREE.Mesh(new THREE.SphereGeometry(0.38, 14, 10), TM.chrome), 0, 0, 0);
    add(g, bbox(0.95, 1.5, 1.05, TM.gun, 0.08), 0, -0.85, 0.2);
    add(g, bbox(1.0, 0.9, 0.14, TM.light, 0.04), 0, -0.8, -0.34);
    const sh = g3();
    g.add(sh);
    sh.position.y = -1.65;
    g.userData.shin = sh;
    add(sh, cyl(0.32, 0.32, 0.9, TM.chrome, 14), 0, 0, 0, 0, 0, PI / 2);
    add(sh, bbox(1.1, 1.7, 1.2, TM.gun, 0.1), 0, -0.9, 0.2);
    add(sh, bbox(1.15, 1.2, 0.16, TM.light, 0.04), 0, -0.8, -0.42);
    add(sh, bbox(1.17, 0.14, 0.2, TM.amber, 0.03), 0, -1.25, -0.42);
    for (const y of [-0.3, -1.25]) {
      const w = tWheel();
      w.position.set(s * 0.76, y, 0);
      sh.add(w);
    }
    add(sh, bbox(1.15, 0.4, 0.95, TM.dark, 0.06), 0, -1.95, 0.05);
    return g;
  },
  [
    { p: [0.7, -0.55, -0.2], r: [-PI / 2, 0, 0] },
    { p: [0.75, -0.3, 0.1] },
    { p: [0.75, -0.3, 0.1], r: [0.4, 0, 0] },
  ],
  0.05,
);
// pelvis y cintura
tPart(
  (() => {
    const g = g3();
    add(g, bbox(1.9, 0.7, 1.2, TM.dark, 0.08), 0, 0, 0);
    add(g, bbox(0.8, 0.6, 0.3, TM.light, 0.05), 0, -0.1, -0.62);
    return g;
  })(),
  [{ p: [0, -0.2, 0], s: 0.8 }, { p: [0, -0.05, 0] }, { p: [0, -0.05, 0] }],
  0.1,
);
tPart(
  cyl(0.45, 0.55, 0.8, TM.dark, 14),
  [{ p: [0, -0.2, 0.3], s: 0.01 }, { p: [0, 0.6, 0] }, { p: [0, 0.6, 0] }],
  0.12,
);
// larguero del chasis → columna dorsal
tPart(
  bbox(1.2, 0.4, 4.2, TM.dark, 0.06),
  [
    { p: [0, -0.45, 0.6] },
    { p: [0, 1.6, 0.75], r: [-PI / 2, 0, 0], s: 0.7 },
    { p: [0, 1.6, 0.75], r: [-PI / 2, 0, 0], s: 0.7 },
  ],
  0.1,
);
// torso con núcleo hexagonal (solo en forma humanoide)
const tCore = cyl(0.42, 0.42, 0.18, TM.core, 6);
tPart(
  (() => {
    const g = g3();
    add(g, bbox(2.6, 1.7, 1.5, TM.gun, 0.12), 0, 0, 0);
    add(
      g,
      new THREE.Mesh(
        slabGeo(
          [
            [-1.15, 0.7],
            [1.15, 0.7],
            [0.85, -0.75],
            [-0.85, -0.75],
          ],
          0.2,
          0.05,
        ),
        TM.light,
      ),
      0,
      0,
      -0.78,
    );
    g.add(at(tCore, 0, -0.05, -0.9, PI / 2));
    add(
      g,
      new THREE.Mesh(new THREE.TorusGeometry(0.5, 0.07, 6, 6), TM.chrome),
      0,
      -0.05,
      -0.92,
      0,
      0,
      PI / 6,
    );
    for (const s of [-1, 1]) add(g, bbox(0.5, 0.12, 0.2, TM.amber, 0.03), s * 0.75, 0.45, -0.9);
    for (let k = 0; k < 3; k++) add(g, box(0.9, 0.05, 0.06, TM.dark), 0, -0.55 - k * 0.1, -0.9);
    return g;
  })(),
  [{ p: [0, 0.2, 0.6], s: 0.4 }, { p: [0, 2.15, 0] }, { p: [0, 2.15, 0] }],
  0.15,
);
// caja de carga → blindaje dorsal
tPart(
  (() => {
    const g = g3();
    add(g, bbox(2.7, 1.1, 3.0, TM.gun, 0.1), 0, 0, 0);
    add(g, bbox(2.5, 0.12, 2.8, TM.light, 0.04), 0, 0.56, 0);
    for (const s of [-1, 1]) {
      const d = decal(DEC.haz, 1.6, 0.3);
      at(d, s * 1.36, 0.1, 0.3, 0, (s * PI) / 2, 0);
      g.add(d);
    }
    for (let k = 0; k < 4; k++) add(g, box(2.72, 0.05, 0.08, TM.dark), 0, -0.2, -1.1 + k * 0.7);
    for (const s of [-1, 1]) add(g, box(0.2, 0.12, 0.06, TM.glow), s * 1.1, 0.1, 1.52);
    return g;
  })(),
  [
    { p: [0, 0.35, 1.35] },
    { p: [0, 2.2, 1.05], r: [-PI / 2, 0, 0], s: 0.9 },
    { p: [0, 2.2, 1.05], r: [-PI / 2, 0, 0], s: 0.9 },
  ],
  0.08,
);
// cabina partida en dos → hombreras
const tCabs = tPair(
  (s) => {
    const g = g3();
    add(g, bbox(1.45, 1.9, 1.9, TM.gun, 0.12), 0, 0, 0);
    add(g, bbox(1.15, 0.7, 0.06, TM.glass, 0.02), 0, 0.4, -0.96);
    add(g, bbox(0.06, 0.62, 0.9, TM.glass, 0.02), s * 0.73, 0.4, -0.2);
    add(g, bbox(1.47, 0.14, 1.92, TM.amber, 0.03), 0, -0.45, 0);
    add(g, bbox(0.2, 0.3, 0.08, TM.light, 0.02), s * 0.8, 0.2, -0.75);
    add(g, box(0.3, 0.14, 0.04, TM.glow), s * 0.4, -0.7, -0.96);
    return g;
  },
  [
    { p: [0.74, 0.75, -2.05] },
    { p: [2.05, 3.0, 0], r: [0, 0, 0.12], s: 0.78 },
    { p: [2.05, 3.0, 0], r: [0.2, 0, 0.25], s: 0.78 },
  ],
  0.18,
);
// barra de techo → parte alta de la mochila
tPart(
  (() => {
    const g = g3();
    add(g, bbox(2.6, 0.18, 0.5, TM.dark, 0.04), 0, 0, 0);
    for (let k = 0; k < 5; k++) add(g, box(0.3, 0.1, 0.2, TM.amber), -1 + k * 0.5, 0.12, -0.1);
    return g;
  })(),
  [{ p: [0, 1.78, -2.4] }, { p: [0, 3.3, 1.15], s: 0.8 }, { p: [0, 3.3, 1.15], s: 0.8 }],
  0.2,
);
// parrilla con cañón oculto → abdomen
const tGrille = g3(),
  tGrilleL = g3(),
  tGrilleR = g3(),
  tCannon = g3(),
  tMuzzle = new THREE.Object3D();
for (const [side, G] of [
  [-1, tGrilleL],
  [1, tGrilleR],
]) {
  add(G, bbox(1.4, 1.1, 0.25, TM.dark, 0.05), 0, 0, 0);
  for (let k = 0; k < 5; k++)
    add(G, box(0.07, 0.9, 0.1, k % 2 ? TM.amber : TM.light), side * (-0.5 + k * 0.22) * -1, 0, -0.14);
  tGrille.add(G);
  G.position.x = side * 0.7;
}
add(tGrille, bbox(3.0, 0.35, 0.5, TM.light, 0.06), 0, -0.68, -0.05);
for (const s of [-1, 1]) add(tGrille, box(0.4, 0.16, 0.06, TM.glow), s * 1.15, -0.68, -0.31);
add(tCannon, cyl(0.3, 0.34, 1.6, TM.dark, 16), 0, 0, 0, PI / 2);
add(tCannon, new THREE.Mesh(new THREE.TorusGeometry(0.32, 0.06, 8, 18), TM.glow), 0, 0, -0.8);
for (let k = 0; k < 3; k++)
  add(tCannon, new THREE.Mesh(new THREE.TorusGeometry(0.36, 0.04, 6, 18), TM.core), 0, 0, -0.3 + k * 0.35);
tMuzzle.position.z = -0.95;
tCannon.add(tMuzzle);
tCannon.position.set(0, 0, 0.55);
tGrille.add(tCannon);
tPart(
  tGrille,
  [{ p: [0, -0.1, -3.05] }, { p: [0, 1.05, -0.72], s: 0.7 }, { p: [0, 1.05, -0.72], s: 0.7 }],
  0.12,
);
// eje delantero → mochila baja (ruedas en la espalda)
tPart(
  (() => {
    const g = g3();
    add(g, cyl(0.12, 0.12, 2.2, TM.dark, 8), 0, 0, 0, 0, 0, PI / 2);
    for (const s of [-1, 1]) {
      const w = tWheel();
      w.position.x = s * 1.25;
      g.add(w);
    }
    add(g, bbox(1.8, 0.4, 0.8, TM.gun, 0.06), 0, 0.25, 0);
    return g;
  })(),
  [
    { p: [0, -0.55, -2.3] },
    { p: [0, 0.7, 1.05], r: [PI / 2, 0, 0], s: 0.85 },
    { p: [0, 0.7, 1.05], r: [PI / 2, 0, 0], s: 0.85 },
  ],
  0.1,
);
// cabeza
const tHead = tPart(
  (() => {
    const h = g3();
    add(h, bbox(0.85, 0.8, 0.9, TM.gun, 0.12), 0, 0, 0);
    add(h, bbox(0.7, 0.32, 0.1, TM.dark, 0.03), 0, -0.18, -0.46);
    add(h, box(0.24, 0.07, 0.04, TM.glow), -0.17, 0.06, -0.47, 0, 0, 0.18);
    add(h, box(0.24, 0.07, 0.04, TM.glow), 0.17, 0.06, -0.47, 0, 0, -0.18);
    add(h, box(0.06, 0.26, 0.04, TM.glow), 0, -0.06, -0.47);
    for (const s of [-1, 1])
      add(h, bbox(0.1, 0.55, 0.4, TM.light, 0.03), s * 0.47, 0.25, 0.05, 0, 0, -s * 0.12);
    add(h, bbox(0.5, 0.12, 0.3, TM.amber, 0.03), 0, 0.45, -0.2);
    return h;
  })(),
  [{ p: [0, 0.5, -1.6], s: 0.01 }, { p: [0, 3.6, -0.1] }, { p: [0, 3.6, -0.1] }],
  0.3,
);
// brazos
function tMakeArm(s) {
  const g = g3();
  add(g, new THREE.Mesh(new THREE.SphereGeometry(0.42, 16, 12), TM.chrome), 0, 0, 0);
  add(g, bbox(0.75, 1.2, 0.75, TM.dark, 0.08), 0, -0.75, 0);
  add(g, cyl(0.32, 0.32, 0.7, TM.chrome, 14), 0, -1.4, 0, 0, 0, PI / 2);
  add(g, bbox(1.05, 1.45, 1.1, TM.gun, 0.12), 0, -2.05, 0);
  add(g, bbox(0.12, 1.1, 0.8, TM.light, 0.03), s * 0.55, -2.05, 0);
  add(g, bbox(1.07, 0.12, 1.12, TM.amber, 0.03), 0, -2.72, 0);
  add(g, bbox(0.7, 0.6, 0.75, TM.dark, 0.06), 0, -3.0, 0);
  return g;
}
const tArmL = tPart(
  tMakeArm(-1),
  [
    { p: [-0.7, 0.2, -1.9], s: 0.01 },
    { p: [-1.95, 2.75, 0], r: [0.15, 0, -0.08] },
    { p: [-1.95, 2.75, 0], r: [PI / 2, 0, 0] },
  ],
  0.22,
);
const tArmR = tPart(
  tMakeArm(1),
  [
    { p: [0.7, 0.2, -1.9], s: 0.01 },
    { p: [1.95, 2.75, 0], r: [0.15, 0, 0.08] },
    { p: [1.95, 2.75, 0], r: [PI / 2, 0, 0] },
  ],
  0.22,
);
const tArms = [tArmL, tArmR];
// espada de alta frecuencia (mano derecha)
const tSword = g3();
{
  const edge = box(0.07, 4.4, 0.12, TM.glow);
  edge.position.set(0.22, 2.5, 0);
  tSword.add(edge);
  tSword.add(
    new THREE.Mesh(
      slabGeo(
        [
          [-0.2, 0.2],
          [0.2, 0.2],
          [0.25, 4.5],
          [0, 5.1],
          [-0.16, 4.6],
        ],
        0.08,
        0.02,
      ),
      TM.gun,
    ),
  );
  add(tSword, box(0.04, 4, 0.14, TM.core), -0.04, 2.4, 0);
  add(tSword, bbox(0.75, 0.16, 0.3, TM.gun, 0.04), 0, 0.12, 0);
  add(tSword, cyl(0.1, 0.1, 0.7, TM.dark, 8), 0, -0.26, 0);
  add(tSword, bbox(0.2, 0.16, 0.2, TM.amber, 0.03), 0, -0.66, 0);
  tSword.position.set(0, -3.05, -0.1);
  tSword.rotation.set(-PI / 2, 0, 0);
  tArmR.add(tSword);
}
// propulsores dorsales masivos
const tThrFlames = [];
tPair(
  (s) => {
    const g = g3();
    add(g, cyl(0.38, 0.5, 1.4, TM.dark, 16), 0, 0, 0);
    add(g, new THREE.Mesh(new THREE.TorusGeometry(0.5, 0.07, 8, 20), TM.chrome), 0, -0.7, 0, PI / 2);
    add(g, cyl(0.4, 0.4, 0.05, TM.glow, 16), 0, -0.7, 0);
    const fg = new THREE.ConeGeometry(0.45, 3, 14);
    fg.translate(0, -1.5, 0);
    const fl = new THREE.Mesh(fg, TM.flame);
    fl.position.y = -0.72;
    g.add(fl);
    tThrFlames.push(fl);
    return g;
  },
  [
    { p: [0.75, 0.3, 1.2], s: 0.01 },
    { p: [0.8, 2.3, 1.75], r: [-0.3, 0, 0], s: 0.55 },
    { p: [0.8, 2.3, 1.85], r: [-0.9, 0, 0.1], s: 1 },
  ],
  0.25,
);
// alas de energía pura
const tWingTips = [];
tPair(
  (s) => {
    const g = g3();
    const sh1 = new THREE.Shape(
      [
        [0, 0],
        [4.6, 1.7],
        [5.4, 2.8],
        [3.1, 1.25],
        [0.6, 0.95],
      ].map(([x, y]) => new THREE.Vector2(x, y)),
    );
    const sh2 = new THREE.Shape(
      [
        [0, -0.25],
        [4.1, -0.5],
        [4.8, 0.15],
        [0.4, 0.2],
      ].map(([x, y]) => new THREE.Vector2(x, y)),
    );
    for (const [sh, mt] of [
      [sh1, TM.energy],
      [sh2, TM.energy],
    ]) {
      const m = new THREE.Mesh(new THREE.ShapeGeometry(sh), mt);
      m.scale.x = s;
      g.add(m);
      const core = new THREE.Mesh(new THREE.ShapeGeometry(sh), TM.energyHot);
      core.scale.set(s * 0.92, 0.55, 1);
      core.position.y = 0.18;
      g.add(core);
    }
    for (const [x, y] of [
      [5.4, 2.8],
      [4.8, 0.15],
    ]) {
      const t = new THREE.Object3D();
      t.position.set(s * x, y, 0);
      g.add(t);
      tWingTips.push(t);
    }
    return g;
  },
  [
    { p: [0.6, 1.0, 1.3], s: 0.001 },
    { p: [0.6, 2.6, 1.4], s: 0.001 },
    { p: [0.6, 2.9, 1.7], r: [0, -0.35, 0.08], s: 1 },
  ],
  0.4,
);
// escudo geométrico de energía
const tShieldMat = new THREE.MeshBasicMaterial({
  map: hexTex,
  color: 0xffb347,
  transparent: true,
  opacity: 0.5,
  blending: THREE.AdditiveBlending,
  depthWrite: false,
  side: THREE.DoubleSide,
});
const tShield = new THREE.Group();
{
  const hx = new THREE.Mesh(new THREE.CircleGeometry(3.3, 6), tShieldMat);
  hx.rotation.z = PI / 6;
  tShield.add(hx);
  const rim = new THREE.Mesh(
    new THREE.RingGeometry(3.2, 3.42, 6),
    new THREE.MeshBasicMaterial({
      color: 0xffc070,
      transparent: true,
      opacity: 0.9,
      blending: THREE.AdditiveBlending,
      depthWrite: false,
      side: THREE.DoubleSide,
    }),
  );
  rim.rotation.z = PI / 6;
  tShield.add(rim);
}
tShield.visible = false;
scene.add(tShield);
const tEmitter = new THREE.Mesh(new THREE.CircleGeometry(0.75, 6), tShieldMat);
tEmitter.position.set(-0.62, -2.05, 0);
tEmitter.rotation.set(0, -PI / 2, PI / 6);
tArmL.add(tEmitter);
tRoot.traverse((o) => {
  if (o.isMesh && o.material.isMeshStandardMaterial) o.castShadow = true;
});

// ---------- lógica del TITÁN-V ----------
const ABIL3 = [
  { n: 'DERRAPE', cd: 3 },
  { n: 'ONDA DE TAJO', cd: 1 },
  { n: 'DASH ESTELAR', cd: 0 },
];
const TCANNON = {
  n: 'CAÑÓN',
  rate: 0.35,
  mag: 0,
  reload: 0,
  dmg: 9,
  speed: 260,
  spread: 0,
  count: 1,
  color: 0xffa13a,
  big: 1,
  splash: 0,
};
const lerpAng = (a, b, t) => {
  let d = ((b - a + PI * 3) % (PI * 2)) - PI;
  return a + d * t;
};
let tWaves = [];
function tInFront(p, cosMin) {
  const to = p.clone().sub(P.pos);
  to.y = 0;
  if (to.lengthSq() < 0.01) return true;
  to.normalize();
  return to.dot(V(-Math.sin(P.yaw), 0, -Math.cos(P.yaw))) > cosMin;
}
function titanDrift() {
  if (P.driftCd > 0) return;
  P.driftCd = 1.2;
  P.driftT = 0.5;
  const sp = Math.hypot(P.vel.x, P.vel.z);
  shockwave(P.pos, 12, 0xffa13a);
  emit(P.pos, 70, 0xffb347, 18, 0.6, 1.4);
  smoke(V(P.pos.x, P.pos.y - 0.9, P.pos.z), 18, 3.5, 1.6, 0.3, 10);
  shake = Math.max(shake, 0.9);
  for (const e of enemies)
    if (e.type !== 'pod' && e.wp.distanceTo(P.pos) < 24 + e.r) {
      damage(e, 14 + sp * 0.25);
      emit(e.wp, 14, 0xffb347, 10, 0.4);
    }
  P.vel.x *= 0.3;
  P.vel.z *= 0.3;
  banner('DERRAPE DESTRUCTIVO', false, 0.7);
}
function titanWave(silent) {
  const c = P.tCharge;
  if (c < 15) {
    if (!silent) banner('CARGA INSUFICIENTE', true, 0.7);
    return false;
  }
  const dmg = 30 + c * 2.2;
  P.tCharge = 0;
  for (const e of enemies) {
    const d = e.wp.distanceTo(P.pos);
    if (d < 430 && tInFront(e.wp, 0.3)) {
      damage(e, dmg, true);
      emit(e.wp, 24, 0xffd27a, 14, 0.5, 1.4);
    }
  }
  for (const b of ebullets) if (tInFront(b.obj.position, 0.3)) b.hit = 1;
  const g = new THREE.Mesh(
    new THREE.TorusGeometry(6, 0.5, 8, 48, PI * 0.9),
    new THREE.MeshBasicMaterial({
      color: 0xffc070,
      transparent: true,
      opacity: 0.9,
      blending: THREE.AdditiveBlending,
      depthWrite: false,
    }),
  );
  g.rotation.order = 'YXZ';
  g.rotation.set(-PI / 2, P.yaw, 0);
  g.rotateZ(PI * 0.05);
  const dir = V(-Math.sin(P.yaw), 0, -Math.cos(P.yaw));
  g.position.copy(P.pos).add(V(0, 1.8, 0));
  scene.add(g);
  tWaves.push({ m: g, t: 0, dir });
  shake = Math.max(shake, 1.4);
  HUD.flashPulse('#ffb347');
  if (film && !RM) film.uniforms.glitch.value = 0.5;
  banner('ONDA DE TAJO', false, 1);
  return true;
}
function titanAbility() {
  const md = mode();
  if (P.abCd[md] > 0) return;
  if (md === 0) {
    P.abCd[0] = ABIL3[0].cd;
    P.driftCd = 0;
    titanDrift();
    HUD.ability(0);
  } else if (md === 1) {
    if (titanWave()) {
      P.abCd[1] = ABIL3[1].cd;
      HUD.ability(1);
    }
  } else titanDash();
}
function titanDash() {
  if (P.dashCd > 0) return;
  P.dashCd = 0.12;
  P.dashT = 0.2;
  const fwd = (keys.KeyW ? 1 : 0) - (keys.KeyS ? 1 : 0) - joy.y,
    str = (keys.KeyD ? 1 : 0) - (keys.KeyA ? 1 : 0) + joy.x,
    vy = (keys.Space || touchUp ? 1 : 0) - (keys.KeyC || keys.ControlLeft ? 1 : 0);
  const d = V(-Math.sin(P.yaw), 0, -Math.cos(P.yaw))
    .multiplyScalar(fwd)
    .addScaledVector(V(Math.cos(P.yaw), 0, -Math.sin(P.yaw)), str);
  d.y = vy;
  if (d.lengthSq() < 0.01) d.copy(aimDir());
  d.normalize();
  P.vel.addScaledVector(d, 95);
  for (const t of tWingTips) emit(t.getWorldPosition(V()), 10, 0xffd27a, 6, 0.35, 1.4);
  emit(P.pos, 20, 0xffa13a, 10, 0.3, 1.6);
}
function titanBlock(b, d) {
  if (!(state === 'play' && CH === 2 && P.tShieldUp && d < 8)) return false;
  if (!tInFront(b.obj.position, 0.25)) return false;
  b.hit = 1;
  P.tCharge = Math.min(100, P.tCharge + 6);
  emit(b.obj.position, 10, 0xffc070, 8, 0.35);
  HUD.reflect(angleTo(b.obj.position));
  return true;
}
function titanMove(dt, fwd, str, up, down, wantBoost, f, r, dir) {
  const md = mode(),
    w = f
      .clone()
      .multiplyScalar(clamp(fwd, -1, 1))
      .addScaledVector(r, clamp(str, -1, 1));
  if (md === 2) {
    w.y = (up ? 1 : 0) - (down ? 1 : 0);
    if (wantBoost && w.lengthSq() < 0.01) w.copy(dir);
    if (w.lengthSq() > 1) w.normalize();
    P.vel.lerp(w.multiplyScalar(wantBoost ? 115 : 62), 1 - Math.exp(-3 * dt));
    P.walk = lerp(P.walk, 0, 1 - Math.exp(-8 * dt));
    return;
  }
  if (w.lengthSq() > 1) w.normalize();
  if (md === 0) {
    const spd = Math.hypot(P.vel.x, P.vel.z);
    if (fwd < -0.5 && spd > 28 && P.grounded) titanDrift();
    const sp = wantBoost ? 72 : 45,
      k = 1 - Math.exp(-(P.grounded ? 2.6 : 0.8) * dt);
    P.vel.x = lerp(P.vel.x, w.x * sp, k);
    P.vel.z = lerp(P.vel.z, w.z * sp, k);
    P.vel.y -= 48 * dt;
    if (P.grounded && spd > 20 && Math.random() < 0.4)
      smoke(
        V(P.pos.x, P.pos.y - 0.9, P.pos.z).addScaledVector(V(Math.sin(P.tHead), 0, Math.cos(P.tHead)), 3),
        1,
        2,
        1,
        0.3,
        2,
      );
    P.walk = 0;
    return;
  }
  const sp = (wantBoost ? 32 : 13) * (P.tShieldUp ? 0.5 : 1),
    k = 1 - Math.exp(-(P.grounded || wantBoost ? 10 : 4) * dt);
  P.vel.x = lerp(P.vel.x, w.x * sp, k);
  P.vel.z = lerp(P.vel.z, w.z * sp, k);
  P.vel.y -= 48 * dt;
  if (up) {
    if (P.grounded) P.vel.y = 17;
    else if (P.vel.y < 5) P.vel.y += 58 * dt;
  }
  P.walk = lerp(P.walk, P.grounded && !wantBoost ? Math.min(1, w.length()) : 0, 1 - Math.exp(-8 * dt));
  P.phase += dt * 7.5 * P.walk;
}
function titanUpdate(dt) {
  const md = mode();
  P.driftCd = Math.max(0, P.driftCd - dt);
  P.driftT = Math.max(0, P.driftT - dt);
  P.dashT = Math.max(0, P.dashT - dt);
  P.dashCd = Math.max(0, P.dashCd - dt);
  P.tCannonCd -= dt;
  // cañón oculto del camión: perfora blancos y rompe escudos
  if (md === 0 && !morphing() && (fireHeld[0] || fireHeld[1] || keys.KeyJ || keys.KeyK) && P.tCannonCd <= 0) {
    P.tCannonCd = TCANNON.rate;
    P.tCannonT = 1;
    const o = tMuzzle.getWorldPosition(V());
    shoot(o, targetPoint(o, TCANNON.speed), TCANNON);
    const b = bullets.at(-1);
    b.pierce = new Set();
    b.brk = true;
    b.l = 2.2;
    b.obj.scale.setScalar(1.6);
    emit(o, 16, 0xffb347, 9, 0.2, 2.2);
    muzzleLight.position.copy(o);
    muzzleLight.color.set(0xffa13a);
    muzzleLight.intensity = 3;
    shake = Math.max(shake, 0.45);
    smoke(o, 3, 2, 1, 0.3, 3);
  }
  P.tCannonT = Math.max(0, (P.tCannonT || 0) - dt * 0.8);
  // escudo: absorbe el daño frontal, acumula carga y la libera como onda de tajo
  const was = P.tShieldUp;
  P.tShieldUp = md === 1 && !morphing() && (fireHeld[1] || keys.KeyK) && state === 'play';
  if (P.tShieldUp) P.tCharge = Math.min(100, P.tCharge + 5 * dt);
  if (was && !P.tShieldUp && md === 1) titanWave(true);
  if (md === 1 && (fireHeld[0] || keys.KeyJ) && P.slashT <= 0) slash();
  // estela de fuego estelar en vuelo: quema a los enemigos que la cruzan
  if (md === 2 && Math.hypot(P.vel.x, P.vel.y, P.vel.z) > 20) {
    P.trail.push({ p: P.pos.clone(), t: time });
  }
  while (P.trail.length && time - P.trail[0].t > 1.4) P.trail.shift();
  if (P.trail.length > 3)
    for (const e of enemies) {
      if (e.type === 'boss' || e.type === 'pod') continue;
      for (let k = 0; k < P.trail.length; k += 3)
        if (P.trail[k].p.distanceTo(e.wp) < 5 + e.r) {
          damage(e, 20 * dt);
          if (Math.random() < 0.3) emit(e.wp, 2, 0xff7a2a, 4, 0.4, 1.4);
          break;
        }
    }
  for (const w of tWaves) {
    w.t += dt;
    w.m.position.addScaledVector(w.dir, dt * 260);
    w.m.scale.setScalar(1 + w.t * 9);
    w.m.material.opacity = 0.9 * (1 - w.t / 0.55);
  }
  tWaves = tWaves.filter((w) => {
    if (w.t >= 0.55) {
      scene.remove(w.m);
      w.m.geometry.dispose();
      w.m.material.dispose();
      return false;
    }
    return true;
  });
}
function titanPose(dt, inMenu, up) {
  const m = P.m,
    md = Math.round(m),
    truck = clamp(1 - m, 0, 1),
    fly = clamp(m - 1, 0, 1),
    gw = 1 - Math.abs(m - 1),
    k8 = 1 - Math.exp(-8 * dt);
  tApply(m);
  const spd = Math.hypot(P.vel.x, P.vel.z);
  if (!inMenu) {
    const velH = spd > 3 ? Math.atan2(-P.vel.x, -P.vel.z) : P.tHead;
    P.tHead = lerpAng(P.tHead, md === 0 ? velH : P.yaw, 1 - Math.exp(-(md === 0 ? 5 : 10) * dt));
    const yawRate = lerpAng(0, P.tHead - (P.tHeadPrev ?? P.tHead), 1) / Math.max(dt, 1e-4);
    P.tHeadPrev = P.tHead;
    mech.rotation.set(
      fly * P.pitch * 0.5,
      P.tHead + (P.driftT > 0 ? Math.sin((1 - P.driftT / 0.5) * PI) * 0.9 : 0),
      truck * clamp(-yawRate * 0.05, -0.14, 0.14) + fly * P.roll * 0.6,
    );
    if (md === 1 && P.grounded) mech.position.y += Math.abs(Math.sin(P.phase)) * 0.1;
  }
  for (const w of tWheels) w.rotation.x -= (((inMenu ? 0 : spd) * dt) / 0.45) * truck;
  // cañón: la parrilla se abre y el cañón avanza
  const co = truck > 0.5 && (P.tCannonT > 0 || (inMenu && md === 0)) ? 1 : 0;
  P.tCannon = lerp(P.tCannon || 0, co, k8);
  tGrilleL.position.x = -0.7 - P.tCannon * 0.8;
  tGrilleR.position.x = 0.7 + P.tCannon * 0.8;
  tCannon.position.z = 0.55 - P.tCannon * 1.65;
  tCannon.visible = truck > 0.4;
  // piernas al caminar
  for (let k = 0; k < 2; k++) {
    const leg = tLegs.at(k),
      sh = leg.userData.shin;
    const ph = P.phase + (k ? PI : 0);
    leg.rotation.x += Math.sin(ph) * 0.45 * P.walk * gw;
    sh.rotation.x = -(
      Math.max(0, Math.sin(ph + PI / 2)) * 0.7 * P.walk * gw +
      (P.crouch || 0) * gw +
      fly * 0.5
    );
  }
  P.crouch = (P.crouch || 0) * Math.exp(-5 * dt);
  // brazos: espada a la derecha, escudo a la izquierda, ambos apuntando en vuelo
  const rec = P.recoil;
  rec[0] *= Math.exp(-12 * dt);
  rec[1] *= Math.exp(-12 * dt);
  if (md === 1 && !inMenu) {
    if (P.slashT > 0) {
      const s = ss(0, 1, 1 - P.slashT / 0.4);
      tArmR.rotation.set(lerp(3.0, -0.2, s), lerp(0.6, -0.5, s), lerp(-0.3, 0.1, s));
    } else tArmR.rotation.x += 0.35 + Math.sin(time * 2) * 0.03;
    if (P.tShieldUp) tArmL.rotation.set(1.35 + P.pitch * 0.5, 0.35, -0.2);
  } else if (md === 2 && !inMenu) {
    tArmR.rotation.x += P.pitch - rec[1] * 0.38;
    tArmL.rotation.x += P.pitch - rec[0] * 0.38;
  } else if (inMenu && md === 1) tArmR.rotation.x += 0.35;
  tSword.visible = gw > 0.45 || P.slashT > 0;
  for (const g of tGuns) if (g) g.visible = fly > 0.6;
  tEmitter.visible = gw > 0.5 && !P.tShieldUp;
  // cabeza que sigue al blanco
  let hy = 0,
    hp = 0;
  if (!inMenu && P.lock && truck < 0.5) {
    mech.updateMatrixWorld();
    const l = mech.worldToLocal(P.lock.wp.clone());
    hy = clamp(Math.atan2(-l.x, -l.z), -0.7, 0.7);
    hp = clamp(Math.atan2(l.y - 3.6, Math.hypot(l.x, l.z)), -0.45, 0.45);
  } else if (inMenu) hy = Math.sin(time * 0.7) * 0.4;
  P.headY = lerp(P.headY || 0, hy, 1 - Math.exp(-8 * dt));
  P.headP = lerp(P.headP || 0, hp, 1 - Math.exp(-8 * dt));
  tHead.rotation.y += P.headY * (1 - truck);
  tHead.rotation.x += P.headP * (1 - truck);
  // núcleo, alas y propulsores
  TM.core.color.setHSL(0.08, 1, 0.5 + Math.sin(time * 5) * 0.08 + (md === 1 ? P.tCharge / 400 : 0));
  TM.energy.opacity = 0.4 + Math.sin(time * 9) * 0.06 + P.boost * 0.15;
  TM.energyHot.opacity = 0.6 + Math.sin(time * 13) * 0.1;
  const pw = inMenu
    ? fly * 0.8 + gw * 0.15
    : fly * (0.9 + P.boost * 1.1 + (P.dashT > 0 ? 1.2 : 0)) + gw * (P.grounded ? 0 : up ? 1 : 0.3);
  for (const f of tThrFlames) {
    f.scale.set(1 + P.boost * 0.3, Math.max(0.001, pw * (0.8 + Math.random() * 0.4)), 1 + P.boost * 0.3);
    f.visible = pw > 0.03;
  }
  if (fly > 0.5 && (inMenu || Math.hypot(P.vel.x, P.vel.y, P.vel.z) > 20)) {
    for (const f of tThrFlames)
      if (Math.random() < 0.9)
        emit(
          f.getWorldPosition(V()),
          2,
          Math.random() < 0.7 ? 0xff7a2a : 0xffe0a0,
          3,
          inMenu ? 0.4 : 0.9,
          1.6,
        );
    for (const t of tWingTips)
      if (Math.random() < 0.5) emit(t.getWorldPosition(V()), 1, 0xffd27a, 0.5, 0.6, 1.1);
  }
  // escudo levantado frente al mecha
  tShield.visible = !inMenu && P.tShieldUp;
  if (tShield.visible) {
    const d = aimDir();
    tShield.position
      .copy(P.pos)
      .add(V(0, 2, 0))
      .addScaledVector(d, 3.6);
    tShield.lookAt(tShield.position.clone().add(d));
    tShieldMat.opacity = 0.35 + P.tCharge / 220 + Math.sin(time * 12) * 0.05;
    tShield.scale.setScalar(1 + P.tCharge / 300);
  }
}
