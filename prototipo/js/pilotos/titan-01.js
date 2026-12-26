/**
 * TITÁN-01: modelo, configuración y adaptador WorldPort hacia la clase Titan01.
 * Script clásico: comparte el ámbito global con los demás archivos de js/ (ver README).
 */
// ---------- TITÁN-01 (diseño original del Escuadrón Gaviota): coloso de asalto naval-industrial ----------
// Lógica: clase Titan01 (máquina de estados, núcleo, enfriamientos) conectada al juego por WorldPort.
const t1Guns = [null, null];
const t1Root = new THREE.Group();
t1Root.visible = false;
mech.add(t1Root);
const T1M = {
  hull: mat(0x7d8894, 0.4, 0.42),
  oxide: mat(0x7f3322, 0.3, 0.55),
  black: new THREE.MeshStandardMaterial({
    color: 0x15181d,
    metalness: 0.55,
    roughness: 0.5,
    envMap: envTex,
    envMapIntensity: 0.6,
  }),
  deck: mat(0x5b6470, 0.5, 0.4),
  chrome: M.chrome,
  core: new THREE.MeshBasicMaterial({ color: 0x6ff3ff }),
  eye: new THREE.MeshBasicMaterial({ color: 0x9ff7ff }),
  blade: new THREE.MeshBasicMaterial({
    color: 0x7ff4ff,
    transparent: true,
    opacity: 0.8,
    blending: THREE.AdditiveBlending,
    depthWrite: false,
  }),
  bladeHot: new THREE.MeshBasicMaterial({
    color: 0xffffff,
    transparent: true,
    opacity: 0.9,
    blending: THREE.AdditiveBlending,
    depthWrite: false,
  }),
  glow: new THREE.MeshBasicMaterial({ color: 0x7ff4ff }),
};
for (const k of ['hull', 'oxide', 'deck']) addRim(T1M[k], 0x9fd8ff, 0.2);
DEC.t01 = decalTex(256, 128, (g, w, h) => {
  g.font = 'bold 92px "Arial Narrow",Arial,sans-serif';
  g.fillStyle = '#f2f4f6';
  g.textAlign = 'center';
  g.textBaseline = 'middle';
  g.fillText('01', w / 2, h / 2 + 6);
});
DEC.hull = decalTex(256, 64, (g) => {
  g.font = 'bold 30px Arial';
  g.fillStyle = '#f2f4f6';
  g.fillText('T-01 · CASCO PESADO', 6, 40);
});
const t1 = add; // alias del helper de colocación
// piernas: casco gris arriba, obra viva roja abajo y línea de flotación negra
const t1Legs = [];
for (const s of [-1, 1]) {
  const leg = g3();
  t1Root.add(leg);
  leg.position.set(s * 0.85, -0.25, 0);
  t1(leg, new THREE.Mesh(new THREE.SphereGeometry(0.42, 14, 10), T1M.chrome), 0, 0, 0);
  t1(leg, bbox(1.05, 1.5, 1.15, T1M.hull, 0.1), 0, -0.8, 0);
  t1(leg, bbox(1.1, 0.9, 0.16, T1M.deck, 0.04), 0, -0.75, -0.6);
  const sh = g3();
  leg.add(sh);
  sh.position.y = -1.6;
  leg.userData.shin = sh;
  t1(sh, cyl(0.36, 0.36, 1.0, T1M.chrome, 14), 0, 0, 0, 0, 0, PI / 2);
  t1(sh, bbox(1.25, 1.6, 1.35, T1M.oxide, 0.12), 0, -0.78, 0);
  t1(sh, bbox(1.28, 0.16, 1.38, T1M.black, 0.03), 0, -0.05, 0);
  for (let k = 0; k < 3; k++) t1(sh, box(0.9, 0.05, 0.06, T1M.black), 0, -0.5 - k * 0.25, -0.69);
  t1(sh, bbox(1.5, 0.5, 2.0, T1M.black, 0.08), 0, -1.85, -0.2);
  t1(sh, bbox(1.4, 0.18, 0.5, T1M.oxide, 0.04), 0, -1.7, -1.1);
  t1Legs.push(leg);
}
// pelvis, cintura
t1(t1Root, bbox(2.0, 0.8, 1.3, T1M.deck, 0.1), 0, 0, 0);
for (const s of [-1, 1]) t1(t1Root, bbox(0.2, 0.9, 1.1, T1M.hull, 0.05), s * 1.05, -0.15, 0, 0, 0, s * 0.1);
t1(t1Root, cyl(0.55, 0.65, 0.9, T1M.black, 14), 0, 0.6, 0);
// torso: superestructura con núcleo de plasma giroscópico (cápsula vertical y tres anillos)
const t1Torso = g3();
t1Root.add(t1Torso);
t1Torso.position.y = 1.95;
t1(t1Torso, bbox(3.2, 1.9, 1.8, T1M.hull, 0.14), 0, 0, 0);
for (const s of [-1, 1])
  t1(
    t1Torso,
    new THREE.Mesh(
      slabGeo(
        [
          [0, 0.9],
          [1.5, 0.9],
          [1.4, -0.2],
          [0.25, -0.6],
        ],
        0.2,
        0.05,
      ),
      T1M.deck,
    ),
    s * 0.08,
    0.05,
    -0.92,
    0,
    0,
    0,
  ).scale.x = s;
t1(t1Torso, bbox(1.35, 1.55, 0.32, T1M.black, 0.05), 0, -0.05, -0.86);
const t1Core = t1(t1Torso, cyl(0.34, 0.34, 1.05, T1M.core, 18), 0, -0.05, -1.0);
const t1Rings = [0, 1, 2].map((i) => {
  const r = new THREE.Mesh(new THREE.TorusGeometry(0.6, 0.055, 8, 32), T1M.chrome);
  r.position.set(0, -0.05, -1.0);
  t1Torso.add(r);
  return r;
});
for (const s of [-1, 1]) t1(t1Torso, box(0.08, 1.2, 0.08, T1M.glow), s * 0.62, -0.05, -1.02);
t1(t1Torso, bbox(2.4, 0.4, 1.6, T1M.deck, 0.06), 0, 1.1, 0);
{
  const d = decal(DEC.hull, 1.7, 0.42);
  at(d, 0, -0.78, -0.92, 0, 0, 0);
  t1Torso.add(d);
}
// chimeneas dorsales (expulsan vapor en la sobrecarga)
const t1Stacks = [];
for (const s of [-1, 1]) {
  const g = g3();
  t1Torso.add(g);
  g.position.set(s * 0.62, 1.1, 1.0);
  g.rotation.set(0.22, 0, s * 0.08);
  t1(g, cyl(0.34, 0.42, 1.7, T1M.hull, 16), 0, 0.6, 0);
  t1(g, cyl(0.36, 0.36, 0.2, T1M.black, 16), 0, 1.38, 0);
  t1(g, cyl(0.36, 0.36, 0.14, T1M.oxide, 16), 0, 1.12, 0);
  const top = new THREE.Object3D();
  top.position.y = 1.5;
  g.add(top);
  t1Stacks.push(top);
}
t1(t1Torso, bbox(2.2, 1.3, 0.7, T1M.deck, 0.08), 0, 0.1, 1.05);
// cabeza: puente bajo con banda de visor y mástil con radar
const t1Head = g3();
t1Torso.add(t1Head);
t1Head.position.y = 1.55;
t1(t1Head, cyl(0.3, 0.38, 0.4, T1M.black, 10), 0, -0.25, 0);
t1(t1Head, bbox(1.1, 0.62, 1.0, T1M.hull, 0.12), 0, 0.12, 0);
t1(t1Head, bbox(1.14, 0.2, 1.04, T1M.deck, 0.04), 0, 0.48, 0);
t1(t1Head, box(0.92, 0.12, 0.05, T1M.eye), 0, 0.14, -0.51);
t1(t1Head, bbox(0.6, 0.18, 0.12, T1M.black, 0.03), 0, -0.08, -0.5);
t1(t1Head, cyl(0.04, 0.05, 1.0, T1M.black, 6), 0.28, 1.0, 0.15);
const t1Radar = t1(t1Head, box(0.7, 0.06, 0.12, T1M.black), 0.28, 1.35, 0.15);
for (const s of [-1, 1]) t1(t1Head, bbox(0.12, 0.36, 0.6, T1M.oxide, 0.03), s * 0.58, 0.1, 0.05);
// hombreras: mamparos con número de casco
for (const s of [-1, 1]) {
  const g = g3();
  t1Torso.add(g);
  g.position.set(s * 2.2, 0.65, 0);
  t1(g, bbox(1.35, 1.05, 1.5, T1M.hull, 0.14), 0, 0, 0);
  t1(g, bbox(1.4, 0.18, 1.55, T1M.oxide, 0.04), 0, 0.48, 0);
  t1(
    g,
    new THREE.Mesh(
      slabGeo(
        [
          [0, 0],
          [0.9, 0.25],
          [0.9, 0.45],
          [0, 0.35],
        ],
        0.12,
        0.03,
      ),
      T1M.deck,
    ),
    s * 0.3,
    0.55,
    0,
  ).scale.x = s;
  const d = decal(DEC.t01, 0.8, 0.4);
  at(d, s * 0.68, -0.05, 0, 0, (s * PI) / 2, 0);
  g.add(d);
}
// brazos con antebrazos-cañón de doble tubo y espada de plasma
function t1MakeArm(s) {
  const g = g3();
  t1(g, new THREE.Mesh(new THREE.SphereGeometry(0.46, 16, 12), T1M.chrome), 0, 0, 0);
  t1(g, bbox(0.85, 1.3, 0.85, T1M.black, 0.08), 0, -0.78, 0);
  t1(g, cyl(0.36, 0.36, 0.8, T1M.chrome, 14), 0, -1.5, 0, 0, 0, PI / 2);
  t1(g, bbox(1.3, 1.6, 1.35, T1M.hull, 0.14), 0, -2.2, 0);
  t1(g, bbox(0.14, 1.2, 1.0, T1M.oxide, 0.03), s * 0.68, -2.2, 0);
  t1(g, bbox(0.9, 0.8, 0.95, T1M.black, 0.08), 0, -3.1, 0);
  const bar = g3();
  g.add(bar);
  bar.position.y = -2.0;
  g.userData.barrels = bar;
  for (const x of [-0.4, 0.4]) {
    t1(bar, cyl(0.17, 0.2, 2.0, T1M.black, 12), x, -0.6, -0.15);
    t1(bar, new THREE.Mesh(new THREE.TorusGeometry(0.2, 0.05, 6, 14), T1M.glow), x, -1.6, -0.15, PI / 2);
  }
  const mz = new THREE.Object3D();
  mz.position.set(0, -1.75, -0.15);
  bar.add(mz);
  g.userData.muzzle = mz;
  return g;
}
const t1ArmL = t1MakeArm(-1),
  t1ArmR = t1MakeArm(1);
t1Torso.add(t1ArmL, t1ArmR);
t1ArmL.position.set(-2.1, 0.35, 0);
t1ArmR.position.set(2.1, 0.35, 0);
const t1Arms = [t1ArmL, t1ArmR];
const t1Blade = g3();
{
  const b = box(0.22, 7, 0.5, T1M.blade);
  b.position.y = -3.6;
  t1Blade.add(b);
  const c = box(0.08, 6.6, 0.2, T1M.bladeHot);
  c.position.y = -3.5;
  t1Blade.add(c);
  t1Blade.position.set(0, -3.4, 0);
  t1Blade.visible = false;
  t1ArmR.add(t1Blade);
}
t1Root.traverse((o) => {
  if (o.isMesh && o.material.isMeshStandardMaterial) o.castShadow = true;
});

// ---------- configuración ajustada a la escala del juego ----------
const T1CFG = JSON.parse(JSON.stringify(T01.TITAN01_CONFIG));
Object.assign(T1CFG.stats, { maxHp: 100, moveSpeed: 20, radius: 2.9 });
Object.assign(T1CFG.damageIn, { staggerThreshold: 32, staggerTime: 0.5 });
Object.assign(T1CFG.ram, {
  minorDamage: 30,
  eliteDamage: 28,
  shockDamage: 16,
  shockRadius: 16,
  knockback: 18,
});
Object.assign(T1CFG.cannon, {
  pulseDamage: 9,
  range: 140,
  halfAngleDeg: 30,
  moveMulWhileFiring: 4,
  fireTime: 1.8,
  pulses: 10,
}); // corre al 400 % mientras dispara
Object.assign(T1CFG.overload, { slashDamage: 420, slashRadius: 420, bossMul: 0.35 });
const ABIL4 = [
  { n: 'CARGA NAVAL', cd: T1CFG.ram.cooldown },
  { n: 'CAÑÓN DE TORMENTA', cd: T1CFG.cannon.cooldown },
  { n: 'SOBRECARGA', cd: T1CFG.overload.cooldown },
];
const T1IDS = ['ram', 'cannon', 'overload'];
let T1 = null,
  t1Uid = 0;
const t1Pulses = [];
let t1Ring = null;
const t1Cls = (e) =>
  e.type === 'boss' ? 'boss' : e.type === 'cruiser' || e.type === 'pod' ? 'elite' : 'minor';
// ---------- adaptador WorldPort: la clase habla con el juego solo por aquí ----------
const T1PORT = {
  enemiesInRadius: (c, r) => {
    const out = [];
    for (const e of enemies) {
      const d = Math.hypot(e.wp.x - c.x, (e.wp.y - c.y) * 0.6, e.wp.z - c.z);
      if (d < r + e.r) {
        e.uid = e.uid || ++t1Uid;
        out.push({
          id: 'e' + e.uid,
          position: { x: e.wp.x, y: e.wp.y, z: e.wp.z },
          radius: e.r,
          cls: t1Cls(e),
          shielded: e.type === 'boss' && e.pods.some((q) => enemies.includes(q)),
          _e: e,
        });
      }
    }
    return out;
  },
  applyDamage: (t, n, o) => {
    const e = t._e;
    if (!e || !enemies.includes(e)) return;
    damage(e, n, !!o.shieldBreak);
    HUD.hit();
    emit(e.wp, o.kind === 'slash' ? 24 : 8, o.kind === 'slash' ? 0xbff8ff : 0x7ff4ff, 10, 0.4, 1.3);
    if (o.knockback && e.type !== 'boss' && e.type !== 'pod') {
      e.obj.position.x += o.knockback.x * 0.12;
      e.obj.position.z += o.knockback.z * 0.12;
      if (e.type === 'drone') e.obj.position.y += o.knockback.y * 0.1;
    }
  },
  destroyEnemyProjectiles: (pred) => {
    let n = 0;
    for (const b of ebullets) {
      const p = b.obj.position;
      if (!b.hit && pred({ x: p.x, y: p.y, z: p.z })) {
        b.hit = 1;
        n++;
        emit(p, 3, 0x7ff4ff, 4, 0.25);
      }
    }
    return n;
  },
  wallDistance: (from, dir, max) => {
    const footY = from.y - footH();
    for (let s = 0; s <= max; s += 0.8) {
      const x = from.x + dir.x * s,
        z = from.z + dir.z * s;
      for (const b of buildings)
        if (footY < b.h - 0.5 && Math.abs(x - b.x) < b.w / 2 + 0.6 && Math.abs(z - b.z) < b.d / 2 + 0.6)
          return s;
    }
    return Infinity;
  },
  emit: (fx) => t1Fx(fx),
};
function t1Fx(fx) {
  if (fx.type === 'state') {
    const to = fx.to;
    if (to === 'RAM_CHARGE') {
      banner('CARGA NAVAL', false, 0.8);
      HUD.ability(0);
    } else if (to === 'CANNON_FIRE') {
      banner('CAÑÓN DE TORMENTA', false, 0.8);
      HUD.ability(1);
    } else if (to === 'OVERLOAD_SPINUP') {
      banner('SOBRECARGA DEFINITIVA', false, 1);
      HUD.ability(2);
      shake = Math.max(shake, 0.6);
    } else if (to === 'OVERHEAT') banner('SOBRECALENTADO · VULNERABLE', true, 1.4);
    else if (to === 'STAGGER') emit(P.pos, 20, 0xffb070, 8, 0.4);
  } else if (fx.type === 'shockwave') {
    const p = V(fx.at.x, P.pos.y - footH() + 0.6, fx.at.z);
    shockwave(p, fx.radius * 0.55, 0x7ff4ff);
    for (let k = 0; k < 28; k++) {
      const a = (k / 28) * PI * 2;
      emit(p.clone().add(V(Math.cos(a) * 3, 0, Math.sin(a) * 3)), 2, 0xd8fbff, 12, 0.7, 1.6);
    }
    smoke(p, 14, 3.5, 1.6, 0.55, 10);
    shake = Math.max(shake, 0.9);
  } else if (fx.type === 'ramTrail') {
    const base = V(P.pos.x, P.pos.y - footH() + 0.3, P.pos.z);
    for (const s of [-1, 1])
      emit(
        base.clone().add(V(Math.cos(P.yaw) * s * 1.6, 0, -Math.sin(P.yaw) * s * 1.6)),
        2,
        0xd8fbff,
        6,
        0.5,
        1.4,
      );
  } else if (fx.type === 'cannonPulse') {
    const dir = V(fx.dir.x, 0, fx.dir.z).normalize();
    for (const a of t1Arms) {
      const mz = a.userData.muzzle.getWorldPosition(V());
      emit(mz, 10, 0xbff8ff, 8, 0.2, 1.8);
      muzzleLight.position.copy(mz);
      muzzleLight.color.set(0x7ff4ff);
      muzzleLight.intensity = 3;
    }
    const g = new THREE.Mesh(
      new THREE.ConeGeometry(Math.tan(fx.halfAngle) * fx.range, fx.range, 32, 1, true),
      new THREE.MeshBasicMaterial({
        color: 0x7ff4ff,
        transparent: true,
        opacity: 0.28,
        blending: THREE.AdditiveBlending,
        depthWrite: false,
        side: THREE.DoubleSide,
      }),
    );
    g.geometry.translate(0, -fx.range / 2, 0);
    g.geometry.rotateX(PI / 2);
    g.position.copy(t1Torso.getWorldPosition(V()));
    g.lookAt(g.position.clone().sub(dir));
    scene.add(g);
    t1Pulses.push({ m: g, t: 0 });
    shake = Math.max(shake, 0.5);
  } else if (fx.type === 'slash360') {
    const p = V(P.pos.x, P.pos.y + 0.5, P.pos.z);
    if (t1Ring) {
      scene.remove(t1Ring.m);
    }
    const m = new THREE.Mesh(
      new THREE.TorusGeometry(6, 0.7, 8, 64),
      new THREE.MeshBasicMaterial({
        color: 0xbff8ff,
        transparent: true,
        opacity: 0.95,
        blending: THREE.AdditiveBlending,
        depthWrite: false,
      }),
    );
    m.rotation.x = PI / 2;
    m.position.copy(p);
    scene.add(m);
    t1Ring = { m, t: 0 };
    shockwave(p, 30, 0x7ff4ff);
    emit(p, 160, 0xbff8ff, 40, 0.8, 1.8);
    shake = Math.max(shake, 2);
    HUD.flashPulse('#7ff4ff');
    if (film && !RM) film.uniforms.glitch.value = 0.8;
  } else if (fx.type === 'steamVents') {
    if (Math.random() < fx.intensity) {
      for (const s of t1Stacks) smoke(s.getWorldPosition(V()), 1, 2.4, 1.6, 0.75, 3);
      for (const l of t1Legs) smoke(l.userData.shin.getWorldPosition(V()), 1, 1.6, 1, 0.7, 4);
      for (const a of t1Arms) smoke(a.getWorldPosition(V()), 1, 1.4, 1, 0.7, 3);
    }
  } else if (fx.type === 'hit' && fx.blocked)
    emit(t1Core.getWorldPosition(V()).addScaledVector(aimDir(), 3), 10, 0x7ff4ff, 8, 0.3);
}
function t1Reset() {
  T1 = new T01.Titan01(T1PORT, { x: P.pos.x, y: P.pos.y, z: P.pos.z }, T1CFG);
  P.t1Tap = [false, false, false];
  P.t1AimT = 0;
}
function t1Activate(n) {
  if (state === 'play' && CH === 3) P.t1Tap[n] = true;
}
const t1Free = () => T1 && (T1.state === 'IDLE' || T1.state === 'MOVE');
function t1Move(dt, fwd, str, up, wantBoost, f, r, dir) {
  const w = f
    .clone()
    .multiplyScalar(clamp(fwd, -1, 1))
    .addScaledVector(r, clamp(str, -1, 1));
  if (w.lengthSq() > 1) w.normalize();
  const bk = wantBoost && t1Free() ? 1.8 : 1;
  T1.position = { x: P.pos.x, y: P.pos.y, z: P.pos.z };
  T1.velocity = { x: P.vel.x, y: P.vel.y, z: P.vel.z };
  T1.update(dt, {
    move: { x: w.x * bk, y: 0, z: w.z * bk },
    aim: { x: dir.x, y: 0, z: dir.z },
    ability1: P.t1Tap[0],
    ability2: P.t1Tap[1],
    ability3: P.t1Tap[2],
  });
  P.t1Tap = [false, false, false];
  P.vel.x = T1.velocity.x;
  P.vel.z = T1.velocity.z;
  P.vel.y -= 48 * dt;
  const st = T1.state;
  if (up && (st === 'IDLE' || st === 'MOVE')) {
    if (P.grounded) P.vel.y = 15;
    else if (P.vel.y < 4) P.vel.y += 56 * dt;
  }
  const hs = Math.hypot(P.vel.x, P.vel.z);
  P.walk = lerp(P.walk, P.grounded && st !== 'RAM_CHARGE' ? clamp(hs / 20, 0, 1) : 0, 1 - Math.exp(-8 * dt));
  P.phase += dt * 7 * P.walk * (1 + Math.max(0, hs - 20) / 28);
  if (st.startsWith('CANNON') && hs > 40 && P.grounded && Math.random() < 0.7) {
    const ft = V(P.pos.x, P.pos.y - footH() + 0.3, P.pos.z);
    smoke(ft, 1, 2.2, 1, 0.4, 4);
    emit(ft, 2, 0xd8fbff, 5, 0.4, 1.2);
  }
  for (let i = 0; i < 3; i++) P.abCd[i] = T1.cooldown(T1IDS.at(i));
  if (T1.state === 'DEAD' && P.hp > 0) P.hp = 0;
}
function t1Pose(dt, inMenu) {
  const st = inMenu ? 'IDLE' : T1.state,
    k8 = 1 - Math.exp(-8 * dt);
  const rpm = inMenu ? 1 + 0.5 * (Math.sin(time * 0.8) * 0.5 + 0.5) : T1.core.rpm;
  t1Rings.forEach((r, i) => {
    r.rotation.x += dt * rpm * (2 + i) * (i === 1 ? -1 : 1);
    r.rotation.y += dt * rpm * (1.4 + i * 0.7);
  });
  const col =
    st === 'OVERHEAT'
      ? 0xff4a3a
      : st.startsWith('OVERLOAD')
        ? 0xffffff
        : T1 && !inMenu && T1.core.critical
          ? 0xffb02e
          : 0x6ff3ff;
  T1M.core.color.lerp(tmpC.set(col), k8);
  t1Core.scale.set(1 + Math.sin(time * rpm * 8) * 0.05, 1, 1 + Math.sin(time * rpm * 8) * 0.05);
  t1Radar.rotation.y += dt * (inMenu ? 1.2 : 2.2);
  t1Torso.position.y = 1.95 + Math.sin(time * 1.8) * 0.03;
  const ram = st === 'RAM_CHARGE',
    brake = st === 'RAM_BRAKE',
    can = st.startsWith('CANNON'),
    ov = st.startsWith('OVERLOAD'),
    hot = st === 'OVERHEAT';
  // inclinación y giro del tajo de 360°
  if (!inMenu) {
    const run4 = st.startsWith('CANNON') && Math.hypot(P.vel.x, P.vel.z) > 40;
    mech.rotation.x = lerp(mech.rotation.x, ram ? -0.35 : brake ? 0.15 : run4 ? -0.22 : 0, k8);
    if (st === 'OVERLOAD_SLASH')
      mech.rotation.y = P.yaw - ss(0, 1, T1.fsm.time / T1CFG.overload.slashTime) * PI * 2;
    else mech.rotation.y = P.yaw;
    mech.rotation.z = hot ? Math.sin(time * 30) * 0.01 : 0;
  }
  // piernas
  for (let k = 0; k < 2; k++) {
    const leg = t1Legs.at(k),
      sh = leg.userData.shin,
      ph = P.phase + (k ? PI : 0);
    const stride = !inMenu && st.startsWith('CANNON') ? 1.7 : 1;
    let tx = Math.sin(ph) * 0.42 * P.walk * stride,
      kx = Math.max(0, Math.sin(ph + PI / 2)) * 0.7 * P.walk * stride + (P.crouch || 0) + 0.06;
    if (ram) {
      tx = k ? -0.55 : 0.35;
      kx = k ? 0.8 : 0.3;
    }
    if (ov) {
      tx = k ? -0.25 : 0.2;
      kx = 0.5;
    }
    if (inMenu) {
      tx = k ? 0.06 : -0.08;
      kx = 0.06;
    }
    leg.rotation.x = lerp(leg.rotation.x, tx, ram || ov ? k8 : 1);
    sh.rotation.x = -kx;
  }
  P.crouch = (P.crouch || 0) * Math.exp(-5 * dt);
  // brazos: relajados, apuntando, en embestida o desplegando cañones
  const rec = P.recoil;
  rec[0] *= Math.exp(-12 * dt);
  rec[1] *= Math.exp(-12 * dt);
  if (!inMenu && (fireHeld[0] || fireHeld[1] || keys.KeyJ || keys.KeyK)) P.t1AimT = 1.2;
  P.t1AimT = Math.max(0, (P.t1AimT || 0) - dt);
  const aim = PI / 2 + (inMenu ? 0 : P.pitch),
    aiming = can || P.t1AimT > 0;
  for (let i = 0; i < 2; i++) {
    const a = t1Arms.at(i),
      s = i ? 1 : -1;
    let rx,
      ry = 0,
      rz = 0;
    if (ram) {
      rx = 1.2;
      ry = s * -0.5;
      rz = s * -0.2;
    } else if (ov && !inMenu) {
      const sp = st === 'OVERLOAD_SLASH';
      rx = i ? (sp ? PI / 2 : 2.6) : 0.6;
      rz = i ? (sp ? -1.3 : 0) : s * 0.2;
    } else if (aiming) {
      rx = aim - rec[i] * 0.38;
    } else {
      rx = 0.15 + Math.sin(time * 1.8 + i) * 0.03;
      rz = s * -0.06;
    }
    a.rotation.x = lerp(a.rotation.x, rx, k8 * 1.5);
    a.rotation.y = lerp(a.rotation.y, ry, k8);
    a.rotation.z = lerp(a.rotation.z, rz, k8);
    const bar = a.userData.barrels,
      dep = inMenu ? (Math.sin(time * 0.9) > 0.3 ? 1 : 0) : T1.forearmDeploy;
    bar.position.y = lerp(bar.position.y, -2.0 - dep * 1.1, k8 * 1.5);
  }
  for (const g of t1Guns) if (g) g.visible = !can && !ov && !ram;
  // espada de plasma
  const bl = ov ? (st === 'OVERLOAD_SPINUP' ? ss(0, 1, T1.fsm.time / T1CFG.overload.spinupTime) : 1) : 0;
  t1Blade.visible = bl > 0.02;
  t1Blade.scale.set(1, Math.max(0.01, bl), 1);
  if (bl > 0 && Math.random() < 0.8)
    emit(t1Blade.children[0].getWorldPosition(V()), 2, 0xbff8ff, 3, 0.3, 1.4);
  // cabeza sigue al blanco
  let hy = 0,
    hp = 0;
  if (!inMenu && P.lock) {
    mech.updateMatrixWorld();
    const l = mech.worldToLocal(P.lock.wp.clone());
    hy = clamp(Math.atan2(-l.x, -l.z), -0.6, 0.6);
    hp = clamp(Math.atan2(l.y - 3.5, Math.hypot(l.x, l.z)), -0.4, 0.4);
  } else if (inMenu) hy = Math.sin(time * 0.6) * 0.4;
  P.headY = lerp(P.headY || 0, hy, 1 - Math.exp(-6 * dt));
  P.headP = lerp(P.headP || 0, hp, 1 - Math.exp(-6 * dt));
  t1Head.rotation.set(P.headP, P.headY, 0);
  // vapor en reposo de las chimeneas
  if (Math.random() < (inMenu ? 0.25 : 0.08))
    for (const s of t1Stacks) smoke(s.getWorldPosition(V()), 1, 1.8, 2.2, 0.6, 2);
  // pulsos y anillo
  for (const p of t1Pulses) {
    p.t += dt;
    p.m.material.opacity = 0.28 * (1 - p.t / 0.22);
    p.m.scale.setScalar(0.85 + p.t * 0.8);
  }
  for (let i = t1Pulses.length - 1; i >= 0; i--)
    if (t1Pulses[i].t >= 0.22) {
      scene.remove(t1Pulses[i].m);
      t1Pulses[i].m.geometry.dispose();
      t1Pulses[i].m.material.dispose();
      t1Pulses.splice(i, 1);
    }
  if (t1Ring) {
    t1Ring.t += dt;
    t1Ring.m.scale.setScalar(1 + t1Ring.t * 120);
    t1Ring.m.material.opacity = 0.95 * (1 - t1Ring.t / 0.6);
    if (t1Ring.t >= 0.6) {
      scene.remove(t1Ring.m);
      t1Ring.m.geometry.dispose();
      t1Ring.m.material.dispose();
      t1Ring = null;
    }
  }
}
