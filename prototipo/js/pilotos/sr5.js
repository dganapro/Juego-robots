/**
 * SR-5 Centella: modelo, perfiles tácticos, núcleo y selección de piloto (setChar).
 * Script clásico: comparte el ámbito global con los demás archivos de js/ (ver README).
 */
// ---------- SR-5 Centella (diseño original del Escuadrón Gaviota): humanoide con perfiles tácticos ----------
const srRoot = new THREE.Group();
srRoot.visible = false;
mech.add(srRoot);
const SRM = {
  white: mat(0x9aa4b2, 0.1, 0.62, { envMapIntensity: 0.25 }),
  gun: mat(0x3a4352, 0.6, 0.34),
  teal: mat(0x1d8f9a, 0.45, 0.34),
  amber: mat(0xffa035, 0.3, 0.35, { emissive: 0x5a2a06 }),
  dark: new THREE.MeshStandardMaterial({
    color: 0x161b26,
    metalness: 0.6,
    roughness: 0.45,
    envMap: envTex,
    envMapIntensity: 0.6,
  }),
  chrome: M.chrome,
  core: new THREE.MeshBasicMaterial({ color: 0x5fe8ff }),
  glow: new THREE.MeshBasicMaterial({ color: 0x5fe8ff }),
  edge: new THREE.MeshBasicMaterial({ color: 0xffa040 }),
  flame: new THREE.MeshBasicMaterial({
    color: 0x5fe8ff,
    transparent: true,
    opacity: 0.85,
    blending: THREE.AdditiveBlending,
    depthWrite: false,
  }),
};
for (const k of ['gun', 'teal', 'amber']) addRim(SRM[k], 0x8fc8ff, 0.28);
addRim(SRM.white, 0x8fc8ff, 0.16);
const SR_COL = [new THREE.Color(0x5fe8ff), new THREE.Color(0xffa035), new THREE.Color(0x5cff9d)],
  SR_RED = new THREE.Color(0xff3b2e),
  srCol = new THREE.Color(0x5fe8ff);
const g3 = () => new THREE.Group();
const add = (p, o, x, y, z, rx, ry, rz) => {
  p.add(at(o, x, y, z, rx, ry, rz));
  return o;
};
// pelvis y faldones
add(srRoot, bbox(1.25, 0.5, 0.85, SRM.gun, 0.08), 0, 0, 0);
{
  const fs = slabGeo(
    [
      [-0.32, 0],
      [0.32, 0],
      [0.24, -0.78],
      [-0.24, -0.78],
    ],
    0.1,
    0.03,
  );
  add(srRoot, new THREE.Mesh(fs, SRM.white), 0, -0.02, -0.48, 0.18);
  add(srRoot, box(0.1, 0.6, 0.04, SRM.teal), 0, -0.32, -0.555, 0.18);
  for (const s of [-1, 1])
    add(srRoot, bbox(0.12, 0.82, 0.78, SRM.white, 0.04), s * 0.72, -0.26, 0, 0, 0, s * 0.14);
  add(srRoot, bbox(0.92, 0.55, 0.12, SRM.gun, 0.04), 0, -0.2, 0.47, -0.2);
}
add(srRoot, cyl(0.32, 0.36, 0.5, SRM.dark, 14), 0, 0.42, 0);
// torso
const srTorso = g3();
srRoot.add(srTorso);
srTorso.position.y = 1.55;
add(srTorso, bbox(0.9, 0.72, 0.75, SRM.dark, 0.06), 0, -0.66, 0);
for (const s of [-1, 1])
  for (const y of [-0.52, -0.8]) add(srTorso, bbox(0.36, 0.22, 0.12, SRM.white, 0.04), s * 0.2, y, -0.4);
add(
  srTorso,
  new THREE.Mesh(
    slabGeo(
      [
        [-0.95, 0.45],
        [0.95, 0.45],
        [0.74, -0.42],
        [-0.74, -0.42],
      ],
      0.92,
      0.08,
    ),
    SRM.white,
  ),
  0,
  0,
  0,
);
for (const s of [-1, 1])
  add(srTorso, bbox(0.74, 0.42, 0.14, SRM.teal, 0.04), s * 0.42, 0.13, -0.5, 0, -s * 0.18, 0);
const srCore = add(srTorso, cyl(0.26, 0.26, 0.16, SRM.core, 6), 0, -0.13, -0.5, PI / 2);
add(
  srTorso,
  new THREE.Mesh(new THREE.TorusGeometry(0.31, 0.05, 6, 6), SRM.chrome),
  0,
  -0.13,
  -0.56,
  0,
  0,
  PI / 6,
);
const srCoreLight = new THREE.PointLight(0x5fe8ff, 0.4, 6, 2);
srCoreLight.position.set(0, -0.13, -1.6);
srTorso.add(srCoreLight);
add(srTorso, bbox(0.92, 0.26, 0.72, SRM.gun, 0.05), 0, 0.56, 0);
for (let k = 0; k < 3; k++) add(srTorso, box(0.5, 0.04, 0.05, SRM.amber), 0, 0.38 - k * 0.1, -0.47);
// cabeza: casco, máscara en punta, visor de una ranura y cresta barrida hacia atrás
const srHead = g3();
srTorso.add(srHead);
srHead.position.y = 1.05;
add(srHead, cyl(0.16, 0.2, 0.36, SRM.dark, 10), 0, -0.22, 0);
add(srHead, bbox(0.56, 0.55, 0.64, SRM.white, 0.1), 0, 0.12, 0);
add(
  srHead,
  new THREE.Mesh(
    slabGeo(
      [
        [-0.22, 0.06],
        [0.22, 0.06],
        [0.12, -0.2],
        [0, -0.29],
        [-0.12, -0.2],
      ],
      0.12,
      0.03,
    ),
    SRM.gun,
  ),
  0,
  0,
  -0.32,
);
add(srHead, box(0.44, 0.07, 0.04, M.eye), 0, 0.17, -0.335);
{
  const cg = slabGeo(
    [
      [0.3, 0],
      [-0.05, 0],
      [-0.48, 0.66],
      [-0.4, 0.7],
    ],
    0.06,
    0.015,
  );
  cg.rotateY(PI / 2);
  add(srHead, new THREE.Mesh(cg, SRM.amber), 0, 0.36, 0);
  for (const s of [-1, 1]) {
    const sg = slabGeo(
      [
        [0.12, 0],
        [-0.1, 0],
        [-0.52, 0.24],
        [-0.46, 0.3],
      ],
      0.05,
      0.012,
    );
    sg.rotateY(PI / 2);
    add(srHead, new THREE.Mesh(sg, SRM.white), s * 0.31, 0.16, 0, 0, 0, -s * 0.38);
  }
}
// hombreras
for (const s of [-1, 1]) {
  const g = g3();
  srTorso.add(g);
  g.position.set(s * 1.12, 0.36, 0);
  add(g, bbox(0.76, 0.56, 0.92, SRM.white, 0.1), 0, 0, 0);
  add(g, bbox(0.8, 0.12, 0.95, SRM.teal, 0.04), 0, 0.3, 0, 0, 0, s * 0.1);
  add(g, bbox(0.79, 0.08, 0.94, SRM.amber, 0.02), 0, -0.26, 0);
  const sp = slabGeo(
    [
      [0, 0],
      [0.5, 0.12],
      [0.55, 0.22],
      [0, 0.18],
    ],
    0.08,
    0.02,
  );
  const m = new THREE.Mesh(sp, SRM.gun);
  if (s < 0) m.scale.x = -1;
  add(g, m, s * 0.32, 0.3, 0.1, 0, 0, s * 0.35);
}
// brazos
function srMakeArm(s) {
  const g = g3();
  add(g, new THREE.Mesh(new THREE.SphereGeometry(0.3, 16, 12), SRM.chrome), 0, 0, 0);
  add(g, bbox(0.42, 0.95, 0.42, SRM.gun, 0.06), 0, -0.6, 0);
  add(g, cyl(0.24, 0.24, 0.5, SRM.chrome, 14), 0, -1.15, 0, 0, 0, PI / 2);
  add(g, bbox(0.62, 1.05, 0.66, SRM.white, 0.1), 0, -1.75, 0);
  add(g, bbox(0.06, 0.8, 0.5, SRM.teal, 0.02), s * 0.33, -1.75, 0);
  add(g, bbox(0.64, 0.08, 0.68, SRM.amber, 0.02), 0, -2.25, 0);
  add(g, bbox(0.4, 0.38, 0.46, SRM.dark, 0.05), 0, -2.45, 0);
  for (let k = 0; k < 3; k++)
    add(g, bbox(0.1, 0.28, 0.12, SRM.dark, 0.03), -0.13 + k * 0.13, -2.7, -0.16, 0.4);
  return g;
}
const srArmL = srMakeArm(-1),
  srArmR = srMakeArm(1);
srTorso.add(srArmL, srArmR);
srArmL.position.set(-1.1, 0.3, 0);
srArmR.position.set(1.1, 0.3, 0);
const srArms = [srArmL, srArmR];
// piernas con rodilla articulada y pie en punta
const srLegs = [],
  srCalf = [];
for (const s of [-1, 1]) {
  const leg = g3();
  srRoot.add(leg);
  leg.position.set(s * 0.45, -0.2, 0);
  add(leg, new THREE.Mesh(new THREE.SphereGeometry(0.3, 14, 10), SRM.chrome), 0, 0, 0);
  add(leg, bbox(0.55, 1.2, 0.62, SRM.gun, 0.08), 0, -0.7, 0);
  add(leg, bbox(0.6, 0.8, 0.12, SRM.white, 0.04), 0, -0.65, -0.33);
  const shin = g3();
  leg.add(shin);
  shin.position.y = -1.35;
  leg.userData.shin = shin;
  add(shin, cyl(0.26, 0.26, 0.6, SRM.chrome, 14), 0, 0, 0, 0, 0, PI / 2);
  add(
    shin,
    new THREE.Mesh(
      slabGeo(
        [
          [-0.2, 0.22],
          [0.2, 0.22],
          [0.15, -0.25],
          [0, -0.36],
          [-0.15, -0.25],
        ],
        0.14,
        0.03,
      ),
      SRM.white,
    ),
    0,
    -0.02,
    -0.36,
    -0.25,
  );
  add(shin, bbox(0.08, 0.1, 0.16, SRM.amber, 0.02), 0, 0.2, -0.42);
  add(shin, bbox(0.62, 1.12, 0.74, SRM.white, 0.1), 0, -0.7, 0);
  add(shin, bbox(0.64, 0.08, 0.76, SRM.teal, 0.02), 0, -0.95, 0);
  const calf = add(shin, bbox(0.4, 0.62, 0.3, SRM.gun, 0.05), 0, -0.55, 0.42);
  add(shin, box(0.06, 0.45, 0.04, SRM.glow), 0, -0.55, 0.58);
  const fg = new THREE.ConeGeometry(0.16, 1.2, 10);
  fg.translate(0, -0.6, 0);
  const fl = new THREE.Mesh(fg, SRM.flame);
  fl.position.set(0, -0.9, 0.45);
  fl.rotation.x = -0.5;
  shin.add(fl);
  srCalf.push(fl);
  add(shin, bbox(0.5, 0.25, 1.05, SRM.gun, 0.05), 0, -1.3, -0.12);
  add(shin, bbox(0.46, 0.16, 0.36, SRM.white, 0.04), 0, -1.25, -0.66, 0.25);
  add(shin, bbox(0.3, 0.2, 0.2, SRM.dark, 0.04), 0, -1.28, 0.42);
  srLegs.push(leg);
}
// mochila con cuatro alas propulsoras
const srBack = g3();
srTorso.add(srBack);
srBack.position.set(0, 0.1, 0.56);
add(srBack, bbox(1.1, 1.0, 0.5, SRM.gun, 0.08), 0, 0, 0);
const srFlames = [];
for (const s of [-1, 1]) {
  add(srBack, cyl(0.18, 0.24, 0.4, SRM.dark, 12), s * 0.32, -0.6, 0.2, -0.5);
  const fg = new THREE.ConeGeometry(0.2, 1.8, 12);
  fg.translate(0, -0.9, 0);
  const fl = new THREE.Mesh(fg, SRM.flame);
  fl.position.set(s * 0.32, -0.78, 0.3);
  fl.rotation.x = -0.5;
  srBack.add(fl);
  srFlames.push(fl);
}
const srWings = [],
  srTips = [];
for (const s of [-1, 1])
  for (const upper of [true, false]) {
    const g = g3();
    srBack.add(g);
    g.position.set(s * 0.45, upper ? 0.3 : -0.25, 0.12);
    const len = upper ? 2.4 : 1.8;
    const geo = slabGeo(
      [
        [0, -0.12],
        [len, -0.02],
        [len + 0.15, 0.1],
        [0, 0.16],
      ],
      0.1,
      0.025,
    );
    const w = new THREE.Mesh(geo, SRM.white);
    if (s < 0) w.scale.x = -1;
    g.add(w);
    const gl = box(len * 0.78, 0.05, 0.12, SRM.glow);
    gl.position.set(s * len * 0.45, 0.03, 0);
    g.add(gl);
    const tp = bbox(0.32, 0.2, 0.13, SRM.amber, 0.03);
    tp.position.set(s * (len - 0.05), 0.05, 0);
    g.add(tp);
    const tip = new THREE.Object3D();
    tip.position.set(s * (len + 0.1), 0.05, 0);
    g.add(tip);
    srTips.push(tip);
    srWings.push({ g, s, upper });
  }
// espada de plasma con filo ámbar: una en la cadera y otra en la mano en modo Asalto
function srMakeSword() {
  const g = g3();
  const edge = box(0.05, 3.3, 0.09, SRM.edge);
  edge.position.set(0.15, 1.95, 0);
  g.add(edge);
  g.add(
    new THREE.Mesh(
      slabGeo(
        [
          [-0.13, 0.15],
          [0.13, 0.15],
          [0.17, 3.4],
          [0, 3.95],
          [-0.1, 3.5],
        ],
        0.06,
        0.015,
      ),
      SRM.gun,
    ),
  );
  add(g, box(0.03, 2.9, 0.1, SRM.glow), -0.02, 1.9, 0);
  add(g, bbox(0.5, 0.12, 0.22, SRM.gun, 0.03), 0, 0.1, 0);
  add(g, cyl(0.08, 0.08, 0.55, SRM.dark, 8), 0, -0.2, 0);
  add(g, bbox(0.14, 0.12, 0.14, SRM.amber, 0.02), 0, -0.5, 0);
  return g;
}
const srSwordHip = srMakeSword();
srRoot.add(srSwordHip);
srSwordHip.position.set(-0.82, -0.12, 0.22);
srSwordHip.rotation.set(2.6, 0, -0.12);
srSwordHip.scale.setScalar(0.92);
const srSwordHand = srMakeSword();
srArmL.add(srSwordHand);
srSwordHand.position.set(0, -2.48, -0.05);
srSwordHand.rotation.set(-PI / 2, 0, 0);
srSwordHand.visible = false;
const srBodyPts = [srHead, srTorso, srCore, srLegs[0].userData.shin, srLegs[1].userData.shin, ...srTips];
// escudo frontal de alta densidad
const hexTex = new THREE.CanvasTexture(
  canvasTex(128, 148, (g) => {
    g.clearRect(0, 0, 128, 148);
    g.strokeStyle = 'rgba(255,255,255,.9)';
    g.lineWidth = 3;
    const hx = (cx, cy) => {
      g.beginPath();
      for (let k = 0; k < 6; k++) {
        const a = PI / 6 + (k * PI) / 3,
          x = cx + Math.cos(a) * 36,
          y = cy + Math.sin(a) * 36;
        k ? g.lineTo(x, y) : g.moveTo(x, y);
      }
      g.closePath();
      g.stroke();
    };
    hx(32, 37);
    hx(96, 37);
    hx(64, 111);
    hx(0, 111);
    hx(128, 111);
    hx(32, 185);
    hx(96, 185);
    hx(64, -37);
  }),
);
hexTex.wrapS = hexTex.wrapT = THREE.RepeatWrapping;
hexTex.repeat.set(7, 4);
const srShieldMat = new THREE.MeshBasicMaterial({
  map: hexTex,
  color: 0x5cff9d,
  transparent: true,
  opacity: 0.45,
  blending: THREE.AdditiveBlending,
  depthWrite: false,
  side: THREE.DoubleSide,
});
const srShield = new THREE.Group();
{
  const sg = new THREE.SphereGeometry(5, 40, 16, 0, PI * 2, 0, 0.78);
  sg.rotateX(-PI / 2);
  srShield.add(new THREE.Mesh(sg, srShieldMat));
  const rg = new THREE.TorusGeometry(5 * Math.sin(0.78), 0.06, 6, 48);
  const rm = new THREE.Mesh(
    rg,
    new THREE.MeshBasicMaterial({
      color: 0x5cff9d,
      transparent: true,
      opacity: 0.8,
      blending: THREE.AdditiveBlending,
      depthWrite: false,
    }),
  );
  rm.position.z = -5 * Math.cos(0.78);
  srShield.add(rm);
}
srShield.visible = false;
scene.add(srShield);
srRoot.traverse((o) => {
  if (o.isMesh && o.material.isMeshStandardMaterial) o.castShadow = true;
});

// ---------- lógica del SR-5 ----------
const ABIL2 = [
  { n: 'RÁFAGA DE PULSO', cd: 6, cost: 15 },
  { n: 'ESQUIVA RELÁMPAGO', cd: 2.5, cost: 10 },
  { n: 'DESCARGA ESTÁTICA', cd: 9, cost: 25 },
];
const STATIC_W = {
  n: 'ESTÁTICA',
  rate: 0,
  mag: 0,
  reload: 0,
  dmg: 3,
  speed: 300,
  spread: 0,
  count: 1,
  color: 0x5cff9d,
};
let CH = 0;
try {
  CH = Math.min(3, Math.max(0, parseInt(localStorage.getItem('gaviota-char') || '0', 10) || 0));
} catch (e) {}
function hitR() {
  return CH === 3
    ? 2.9
    : CH === 1
      ? [2.3, 1.6, 2.5].at(P.target)
      : CH === 2
        ? [2.4, 2.8, 2.0].at(mode())
        : HITR.at(mode());
}
function dmgK() {
  return CH === 3
    ? 1
    : CH === 1
      ? [0.5, 0.7, 0.4].at(P.target) * (P.overT > 0 ? 1.6 : 1)
      : CH === 2
        ? [0.55, 0.5, 0.85].at(mode())
        : DMG.at(mode());
}
function footH() {
  const a = clamp(P.m, 0, 1),
    b = clamp(P.m - 1, 0, 1);
  return CH === 3
    ? 3.95
    : CH === 2
      ? lerp(lerp(1.0, 4.1, a), 4.1, b)
      : lerp(lerp(FOOT[0], FOOT[1], a), FOOT[2], b);
}
function srSpeed() {
  return P.overT > 0 ? 0.5 : [1, 2, 0.55].at(P.target);
}
function equipDefaults() {
  const d = [
    ['rifle', 'canon'],
    ['escopeta', 'pulso'],
    ['rifle', 'gatling'],
    ['canon', 'gatling'],
  ].at(CH);
  equip(0, d[0]);
  equip(1, d[1]);
}
function setChar(c) {
  CH = [0, 1, 2, 3].includes(c) ? c : 0;
  try {
    localStorage.setItem('gaviota-char', String(CH));
  } catch (e) {}
  gvRoot.visible = CH === 0;
  srRoot.visible = CH === 1;
  tRoot.visible = CH === 2;
  t1Root.visible = CH === 3;
  arms = [gvArms, srArms, tArms, t1Arms].at(CH);
  guns = [gvGuns, srGuns, tGuns, t1Guns].at(CH);
  blade = [gvBlade, srSwordHand, tSword, t1Blade].at(CH);
  srShield.visible = false;
  tShield.visible = false;
  if (P) {
    P.target = CH === 2 ? 2 : 0;
    P.m = CH === 0 ? 0 : 2;
    equipDefaults();
  }
  HUD.setChar(CH);
}
function frontEnemy(rng) {
  const f = V(-Math.sin(P.yaw), 0, -Math.cos(P.yaw));
  let b = null,
    bd = rng;
  for (const e of enemies) {
    const to = e.wp.clone().sub(P.pos),
      d = to.length();
    if (d < bd && to.normalize().dot(f) > 0.3) {
      bd = d;
      b = e;
    }
  }
  return b;
}
function srCoreUpd(dt) {
  if (P.overT > 0) {
    P.overT -= dt;
    P.core = Math.min(100, P.core + 10 * dt);
    if (Math.random() < 0.6) smoke(srBack.getWorldPosition(V()).add(V(0, 0.6, 0)), 1, 1.6, 1.2, 0.35, 3);
    if (Math.random() < 0.2) emit(srCore.getWorldPosition(V()), 3, 0xff3b2e, 6, 0.3);
    if (P.overT <= 0) {
      P.overT = 0;
      banner('NÚCLEO ESTABLE', false, 1);
    }
  } else {
    const md = P.target;
    if (md === 0) P.core = Math.min(100, P.core + 9 * dt);
    else if (md === 1) P.core -= 14 * dt * (1 + P.boost * 0.5);
    else P.core -= 4.5 * dt;
    if (P.core <= 0) {
      P.core = 0;
      P.overT = 4;
      P.target = 0;
      updModes();
      shake = Math.max(shake, 0.8);
      emit(srCore.getWorldPosition(V()), 40, 0xff3b2e, 12, 0.6, 1.4);
      smoke(srBack.getWorldPosition(V()), 10, 2.4, 2, 0.3, 5);
      if (film && !RM) film.uniforms.glitch.value = 0.6;
    }
  }
  P.dodgeT = Math.max(0, P.dodgeT - dt);
  P.shFlash = Math.max(0, P.shFlash - dt * 3);
  if (P.burstN > 0 && (P.burstT -= dt) <= 0) {
    const i = P.burstN % 2,
      o = guns[i].userData.muzzle.getWorldPosition(V()),
      w = WEAP.pulso,
      t = targetPoint(o, w.speed),
      s = t.distanceTo(o) * 0.02;
    shoot(
      o,
      t.add(V((Math.random() - 0.5) * s, (Math.random() - 0.5) * s, (Math.random() - 0.5) * s)),
      w,
      1.6,
    );
    emit(o, 4, w.color, 5, 0.15);
    muzzleLight.position.copy(o);
    muzzleLight.color.set(w.color);
    muzzleLight.intensity = 1.2;
    P.recoil[i] = 0.3;
    P.burstN--;
    P.burstT = 0.05;
  }
}
function srModeFx(n) {
  const p = srCore.getWorldPosition(V());
  emit(p, 26, SR_COL.at(n).getHex(), 9, 0.45, 1.3);
  HUD.flashPulse(['#5fe8ff', '#ffa035', '#5cff9d'].at(n));
  banner(['PERFIL ESTÁNDAR', 'OVERDRIVE · ASALTO', 'CAMPO DE SUPRESIÓN'].at(n), n === 1, 0.9);
}
function srAbility() {
  if (P.overT > 0) {
    banner('NÚCLEO EN ENFRIAMIENTO', true, 0.9);
    return;
  }
  const md = P.target,
    ab = ABIL2.at(md);
  if (P.abCd[md] > 0) return;
  if (P.core < ab.cost) {
    banner('NÚCLEO INSUFICIENTE', true, 0.9);
    return;
  }
  P.core -= ab.cost;
  P.abCd[md] = ab.cd;
  HUD.ability(md);
  if (md === 0) {
    P.burstN = 12;
    P.burstT = 0;
    banner('RÁFAGA DE PULSO', false, 0.8);
  } else if (md === 1) {
    const str = (keys.KeyD ? 1 : 0) - (keys.KeyA ? 1 : 0) + joy.x;
    const d = Math.abs(str) > 0.2 ? Math.sign(str) : (P.dodgeDir = -P.dodgeDir || 1);
    P.dodgeDir = d;
    P.dodgeT = 0.32;
    P.vel.addScaledVector(V(Math.cos(P.yaw), 0, -Math.sin(P.yaw)), d * 75);
    for (const o of srBodyPts) emit(o.getWorldPosition(V()), 5, 0xffa035, 1, 0.4, 1.4);
    banner('ESQUIVA RELÁMPAGO', false, 0.6);
  } else {
    shockwave(P.pos, 30, 0x5cff9d);
    emit(P.pos, 90, 0x5cff9d, 24, 0.7, 1.4);
    shake = Math.max(shake, 0.8);
    for (const e of enemies)
      if (e.wp.distanceTo(P.pos) < 36 + e.r) {
        damage(e, 16);
        emit(e.wp, 12, 0x5cff9d, 8, 0.4);
      }
    for (const b of ebullets)
      if (b.obj.position.distanceTo(P.pos) < 36) {
        b.hit = 1;
        emit(b.obj.position, 3, 0x5cff9d, 4, 0.3);
      }
    banner('DESCARGA ESTÁTICA', false, 0.9);
  }
}
function srBlock(b, d) {
  if (!(state === 'play' && CH === 1 && P.target === 2 && P.overT <= 0 && d < 6.4)) return false;
  const to = b.obj.position.clone().sub(P.pos);
  to.y = 0;
  if (to.lengthSq() < 0.01) return false;
  to.normalize();
  if (to.dot(V(-Math.sin(P.yaw), 0, -Math.cos(P.yaw))) < 0.42) return false;
  b.hit = 1;
  emit(b.obj.position, 10, 0x5cff9d, 8, 0.35);
  P.core = Math.min(100, P.core + 2.5);
  P.shFlash = 1;
  P.static++;
  HUD.reflect(angleTo(b.obj.position));
  if (P.static >= 5) {
    P.static = 0;
    const from = srCore.getWorldPosition(V());
    const list = P.lock
      ? [P.lock]
      : enemies
          .slice()
          .sort((a, c) => a.wp.distanceTo(P.pos) - c.wp.distanceTo(P.pos))
          .slice(0, 5);
    for (let k = 0; k < 5 && list.length; k++)
      shoot(from.clone(), list.at(k % list.length).wp.clone(), STATIC_W, 1);
    emit(from, 30, 0x5cff9d, 10, 0.4, 1.4);
    banner('RÁFAGA ESTÁTICA', false, 0.6);
  }
  return true;
}
const SRW = {
  0: [
    [0.55, -0.35],
    [-0.15, -0.45],
  ],
  1: [
    [0.85, -0.7],
    [-0.45, -0.75],
  ],
  2: [
    [0.3, 0.55],
    [-0.05, 0.6],
  ],
};
function srPose(dt, inMenu, up) {
  const md = P.target,
    k6 = 1 - Math.exp(-6 * dt),
    k10 = 1 - Math.exp(-10 * dt);
  // color del núcleo según el perfil
  const tc =
    P.overT > 0
      ? Math.random() < 0.5
        ? SR_RED
        : SR_COL.at(0).clone().multiplyScalar(0.15)
      : md === 1 && P.core < 35
        ? SR_COL.at(1)
            .clone()
            .lerp(SR_RED, 0.5 + 0.5 * Math.sin(time * 14))
        : SR_COL.at(md);
  srCol.lerp(tc, P.overT > 0 ? 1 : k6);
  SRM.core.color.copy(srCol);
  SRM.glow.color.copy(srCol);
  SRM.flame.color.copy(srCol);
  srCoreLight.color.copy(srCol);
  srCoreLight.intensity = P.overT > 0 ? 0.15 : 0.35 + Math.sin(time * 6) * 0.08 + (md === 1 ? 0.2 : 0);
  srCore.scale.setScalar(1 + Math.sin(time * (md === 1 ? 12 : 5)) * 0.06);
  srTorso.position.y = 1.55 + Math.sin(time * 2.2) * 0.025;
  const spd = Math.hypot(P.vel.x, P.vel.z),
    dash = !inMenu && md === 1 && spd > 12 ? 1 : 0;
  P.srDash = lerp(P.srDash || 0, dash, k6);
  P.srLean = lerp(
    P.srLean || 0,
    inMenu ? 0 : clamp(spd / 60, 0, 1) * (md === 1 ? 0.38 : 0.12) + (md === 2 ? 0.05 : 0),
    1 - Math.exp(-5 * dt),
  );
  mech.rotation.x = -P.srLean;
  mech.rotation.z =
    (md === 1 && !inMenu ? Math.sin(time * 7) * 0.07 * clamp(spd / 30, 0, 1) : 0) +
    (P.dodgeT > 0 ? P.dodgeDir * -Math.sin((1 - P.dodgeT / 0.32) * PI) * 0.6 : 0);
  // piernas: paso, salto y patinaje con propulsores
  const air = !inMenu && !P.grounded ? 1 : 0;
  P.srAir = lerp(P.srAir || 0, air, k6);
  for (let k = 0; k < 2; k++) {
    const leg = srLegs.at(k),
      sh = leg.userData.shin,
      ph = P.phase + (k ? PI : 0);
    const walkT = Math.sin(ph) * 0.55 * P.walk,
      walkK = Math.max(0, Math.sin(ph + PI / 2)) * 0.8 * P.walk;
    const airT = k ? 0.35 : -0.1,
      airK = k ? 0.7 : 0.35;
    let tx = walkT * (1 - P.srAir),
      kx = walkK * (1 - P.srAir) + (P.crouch || 0) + 0.08;
    tx = lerp(tx, airT, P.srAir);
    kx = lerp(kx, airK, P.srAir);
    tx = lerp(tx, k ? -0.45 : -0.25, P.srDash);
    kx = lerp(kx, k ? 0.9 : 0.55, P.srDash);
    if (inMenu) {
      tx = k ? 0.08 : -0.12;
      kx = k ? 0.15 : 0.05;
    }
    leg.rotation.x = tx;
    sh.rotation.x = -kx;
  }
  P.crouch = (P.crouch || 0) * Math.exp(-5 * dt);
  // brazos: rifle apuntando; espada en guardia o tajo
  const rec = P.recoil;
  rec[0] *= Math.exp(-12 * dt);
  rec[1] *= Math.exp(-12 * dt);
  const aimX = PI / 2 + (inMenu ? -0.95 : P.pitch);
  srArmR.rotation.set(aimX - rec[1] * 0.38, 0, inMenu ? 0.05 : 0);
  const swordOut = md === 1 || P.slashT > 0;
  if (P.slashT > 0) {
    const s = ss(0, 1, 1 - P.slashT / 0.4);
    srArmL.rotation.set(lerp(3.1, -0.15, s), lerp(-0.7, 0.5, s), lerp(0.5, 0.1, s));
  } else if (swordOut)
    srArmL.rotation.set(
      lerp(srArmL.rotation.x, 0.4 + Math.sin(time * 2) * 0.03, k10),
      lerp(srArmL.rotation.y, 0.15, k10),
      lerp(srArmL.rotation.z, -0.25, k10),
    );
  else srArmL.rotation.set(aimX - rec[0] * 0.38, 0, inMenu ? -0.05 : 0);
  srSwordHand.visible = swordOut;
  srSwordHip.visible = !swordOut;
  if (srGuns[0]) srGuns[0].visible = !swordOut;
  // cabeza que sigue al blanco
  let hy = 0,
    hp = 0;
  if (!inMenu && P.lock) {
    mech.updateMatrixWorld();
    const l = mech.worldToLocal(P.lock.wp.clone());
    hy = clamp(Math.atan2(-l.x, -l.z), -0.7, 0.7);
    hp = clamp(Math.atan2(l.y - 2.7, Math.hypot(l.x, l.z)), -0.45, 0.45);
  } else if (inMenu) hy = Math.sin(time * 0.7) * 0.45;
  P.headY = lerp(P.headY || 0, hy, 1 - Math.exp(-8 * dt));
  P.headP = lerp(P.headP || 0, hp, 1 - Math.exp(-8 * dt));
  srHead.rotation.set(P.headP, P.headY, 0);
  // alas según el perfil
  const W = SRW[md];
  for (const w of srWings) {
    const t = W[w.upper ? 0 : 1];
    w.g.rotation.z = lerp(w.g.rotation.z, w.s * t[0], k6);
    w.g.rotation.y = lerp(w.g.rotation.y, w.s * t[1], k6);
  }
  // propulsores
  let pw = inMenu
    ? 0.35
    : (P.grounded ? 0.25 : 0.85) +
      P.boost * 1.1 +
      (md === 1 ? 0.5 : 0) +
      (up && !P.grounded ? 0.5 : 0) +
      P.srDash * 0.8 +
      (P.slashT > 0 ? 1 : 0);
  if (P.overT > 0) pw = Math.random() * 0.25;
  for (const f of srFlames) {
    f.scale.set(1 + P.boost * 0.3, Math.max(0.001, pw * (0.8 + Math.random() * 0.4)), 1 + P.boost * 0.3);
    f.visible = pw > 0.03;
  }
  for (const f of srCalf) {
    const p2 = (P.srDash + P.srAir * 0.7 + P.boost * 0.6) * (P.overT > 0 ? 0.2 : 1);
    f.scale.set(1, Math.max(0.001, p2 * (0.8 + Math.random() * 0.4)), 1);
    f.visible = p2 > 0.03;
  }
  // estela lumínica del Overdrive
  if (md === 1 && P.overT <= 0) {
    const n = inMenu ? 0.4 : 0.6 + P.srDash;
    for (const t of srTips)
      if (Math.random() < n) emit(t.getWorldPosition(V()), 1, srCol.getHex(), 0.3, inMenu ? 0.35 : 0.55, 1.3);
    if (!inMenu && spd > 25 && Math.random() < 0.3)
      for (const o of srBodyPts) emit(o.getWorldPosition(V()), 1, 0xffa035, 0.2, 0.25, 0.9);
  }
  if (P.boost > 0.3 && Math.random() < 0.6)
    for (const f of srFlames) emit(f.getWorldPosition(V()), 1, srCol.getHex(), 3, 0.35);
  // escudo frontal
  srShield.visible = md === 2 && P.overT <= 0;
  if (srShield.visible) {
    const d = inMenu ? V(-Math.sin(mech.rotation.y), 0, -Math.cos(mech.rotation.y)) : aimDir();
    srShield.position.copy(mech.position).add(V(0, 1.4, 0));
    srShield.lookAt(srShield.position.clone().sub(d));
    srShieldMat.opacity = 0.28 + Math.sin(time * 5) * 0.05 + P.shFlash * 0.55;
    hexTex.offset.y = time * 0.05;
  }
}
