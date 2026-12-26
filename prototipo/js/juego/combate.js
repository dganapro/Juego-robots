/**
 * Fijación de blanco, habilidades especiales y disparos.
 * Script clásico: comparte el ámbito global con los demás archivos de js/ (ver README).
 */
// ---------- fijación de blanco ----------
function lockCandidates(maxCos) {
  const d = aimDir(),
    cp = camera.position,
    out = [];
  for (const e of enemies) {
    const v = e.wp.clone().sub(cp),
      l = v.length();
    if (l > 340) continue;
    const c = v.dot(d) / l;
    if (c > maxCos) out.push({ e, c });
  }
  return out.sort((a, b) => b.c - a.c);
}
function updLock() {
  const valid =
    P.lock &&
    enemies.includes(P.lock) &&
    P.lock.wp.distanceTo(P.pos) < 380 &&
    P.lock.wp.clone().sub(camera.position).normalize().dot(aimDir()) > 0.8;
  if (!valid) {
    const c = lockCandidates(0.965);
    P.lock = c.length ? c[0].e : null;
  }
}
function cycleLock() {
  if (state !== 'play') return;
  const c = lockCandidates(0.82);
  if (!c.length) return;
  const i = c.findIndex((x) => x.e === P.lock);
  P.lock = c[(i + 1) % c.length].e;
}

// ---------- habilidades ----------
function ability() {
  if (state !== 'play' || morphing()) return;
  if (CH === 1) {
    srAbility();
    return;
  }
  if (CH === 2) {
    titanAbility();
    return;
  }
  if (CH === 3) {
    t1Activate(P.target);
    return;
  }
  const md = mode();
  if (P.abCd[md] > 0) return;
  P.abCd[md] = ABIL[md].cd;
  if (md === 0) {
    P.rollT = 0.75;
    P.rollDir = keys.KeyA || joy.x < -0.3 ? 1 : -1;
    const side = (keys.KeyD ? 1 : 0) - (keys.KeyA ? 1 : 0) + joy.x;
    P.vel.addScaledVector(aimDir(), 45).addScaledVector(V(Math.cos(P.yaw), 0, -Math.sin(P.yaw)), side * 35);
    emit(P.pos, 30, 0x7fe3ff, 10, 0.5);
    banner('BARRENA', false, 0.8);
  } else if (md === 1) {
    P.shieldT = 5;
    shockwave(P.pos, 6, 0x7fe3ff);
    banner('ESCUDO ACTIVO', false, 1);
  } else {
    P.beamT = 1.5;
    banner('CAÑÓN DE RIEL', false, 0.9);
  }
  HUD.ability(md);
}
function slash() {
  if (state !== 'play' || morphing()) return;
  if (CH === 3) {
    banner('ESPADA: USA LA SOBRECARGA (3)', false, 1.1);
    return;
  }
  if (CH === 2 && mode() !== 1) {
    banner('ESPADA: SOLO MODO GUARDIÁN', false, 1.1);
    return;
  }
  if (CH !== 2 && mode() === 0) {
    banner('ESPADA: SOLO GUARDIÁN O ROBOT', false, 1.1);
    return;
  }
  if (P.slashCd > 0) return;
  const as = CH === 1 && P.target === 1;
  if (as && P.core < 3) return;
  P.slashCd = as ? 0.45 : CH === 2 ? 0.8 : 1.3;
  P.slashT = 0.4;
  P.slashHit = false;
  P.slashDmg = as ? 26 : CH === 2 ? 24 : 18;
  if (as) P.core -= 3;
  const rng = as ? 90 : 55;
  P.slashTarget = P.lock && P.lock.wp.distanceTo(P.pos) < rng ? P.lock : as ? frontEnemy(rng) : null;
  blade.visible = true;
}
function grab(i) {
  if (state !== 'play' || !P.near) return;
  const c = P.near;
  equip(i, c.type);
  P.armHp[i] = 100;
  HUD.grab(i);
  emit(c.obj.position, 30, 0xff8a3d, 8, 0.5);
  scene.remove(c.obj);
  crates = crates.filter((x) => x !== c);
  P.near = null;
  banner((i ? 'DER' : 'IZQ') + ' · ' + WEAP[c.type].n, false, 1.2);
}

// ---------- disparos ----------
const bGeo = new THREE.BoxGeometry(0.24, 0.24, 3.4),
  pGeo2 = new THREE.BoxGeometry(0.16, 0.16, 1.6),
  bBig = new THREE.SphereGeometry(0.6, 12, 8),
  lGeo = new THREE.BoxGeometry(0.18, 0.18, 9);
const matCache = {};
const bm = (c) => matCache[c] || (matCache[c] = new THREE.MeshBasicMaterial({ color: c, fog: false }));
const eGeo = new THREE.SphereGeometry(0.75, 12, 8),
  eMat = new THREE.MeshBasicMaterial({ color: 0xff4060, fog: false });
const mGeo = new THREE.ConeGeometry(0.22, 1.2, 6);
mGeo.rotateX(-PI / 2);
const mMat = new THREE.MeshBasicMaterial({ color: 0xffe0c0 });
function shoot(from, to, w, dmgMul = 1) {
  const v = to.clone().sub(from).normalize().multiplyScalar(w.speed);
  const geo = w.big ? bBig : w === WEAP.laser ? lGeo : w.count > 1 ? pGeo2 : bGeo;
  const o = new THREE.Mesh(geo, bm(w.color));
  o.position.copy(from);
  o.lookAt(from.clone().add(v));
  scene.add(o);
  bullets.push({ obj: o, v, d: w.dmg * dmgMul, l: 1.8, splash: w.splash || 0, color: w.color });
}
function eshoot(from, to, speed) {
  const v = to.clone().sub(from).normalize().multiplyScalar(speed);
  const o = new THREE.Mesh(eGeo, eMat);
  o.position.copy(from);
  scene.add(o);
  ebullets.push({ obj: o, v, l: 6 });
}
function nearestEnemy(p) {
  let b = null,
    d = 1e9;
  for (const e of enemies) {
    const k = e.wp.distanceTo(p);
    if (k < d) {
      d = k;
      b = e;
    }
  }
  return b;
}
function groundHit(o, d, max) {
  for (let t = 4; t < max; t += 4) {
    const p = o.clone().addScaledVector(d, t);
    if (p.y < H(p.x, p.z)) return t;
  }
  return max;
}
function aimPoint() {
  const o = camera.position,
    d = aimDir();
  let best = 420,
    hit = null;
  for (const e of enemies) {
    const oc = e.wp.clone().sub(o),
      t = oc.dot(d);
    if (t < 0) continue;
    const d2 = oc.lengthSq() - t * t,
      r = e.r * 1.3;
    if (d2 < r * r) {
      const th = t - Math.sqrt(r * r - d2);
      if (th < best) {
        best = th;
        hit = e;
      }
    }
  }
  if (!hit) best = Math.min(best, groundHit(o, d, best));
  return { p: o.clone().addScaledVector(d, best), hit };
}
function targetPoint(from, speed) {
  if (P.lock) {
    const t = P.lock.wp.distanceTo(from) / speed;
    return P.lock.wp.clone().addScaledVector(P.lock.vel, t);
  }
  return aimPoint().p;
}
function fireArm(i, dt) {
  const a = P.arms[i],
    w = WEAP[a.w],
    md = mode();
  if (w.spin) {
    a.spin = Math.min(1, a.spin + dt * 3);
    if (a.spin < 0.55) return;
  }
  if (a.rel > 0 || a.cd > 0) return;
  if (a.ammo <= 0) {
    a.rel = w.reload;
    return;
  }
  const o =
    md === 0 ? mech.localToWorld(V(i ? 1.3 : -1.3, 0, -1.4)) : guns[i].userData.muzzle.getWorldPosition(V());
  const tgt = targetPoint(o, w.speed),
    dist = tgt.distanceTo(o);
  for (let k = 0; k < w.count; k++) {
    const s = w.spread * dist;
    shoot(
      o,
      tgt.clone().add(V((Math.random() - 0.5) * s, (Math.random() - 0.5) * s, (Math.random() - 0.5) * s)),
      w,
    );
  }
  a.ammo--;
  a.cd = w.rate * (P.armHp[i] <= 0 ? 2 : 1);
  P.recoil[i] = w.big ? 1 : 0.35;
  if (a.ammo <= 0) a.rel = w.reload;
  emit(o, w.big ? 14 : 4, w.color, w.big ? 9 : 5, 0.15, w.big ? 2.5 : 1.2);
  muzzleLight.position.copy(o).addScaledVector(aimDir(), 2.5);
  muzzleLight.color.set(w.color);
  muzzleLight.intensity = w.big ? 2.5 : 0.9;
  if (w.big) {
    shake = Math.max(shake, 0.5);
    smoke(o, 4, 2, 1, 0.25, 3);
    P.vel.addScaledVector(aimDir(), -6);
  }
}
function fireMissiles() {
  if (state !== 'play' || P.mis < 100) return;
  P.mis = 0;
  const f = aimDir(),
    r = V(Math.cos(P.yaw), 0, -Math.sin(P.yaw));
  const targets = P.lock
    ? [P.lock]
    : enemies.slice().sort((a, b) => a.wp.distanceTo(P.pos) - b.wp.distanceTo(P.pos));
  for (let i = 0; i < 8; i++) {
    const o = new THREE.Mesh(mGeo, mMat);
    o.position
      .copy(P.pos)
      .add(V(0, 2.2 * clamp(P.m, 0, 1) + 0.8, 0))
      .addScaledVector(r, (i - 3.5) * 0.6);
    scene.add(o);
    const v = f
      .clone()
      .multiplyScalar(30)
      .add(V(0, 18, 0))
      .addScaledVector(r, (i - 3.5) * 5)
      .add(P.vel);
    missiles.push({ obj: o, v, t: -i * 0.05, target: targets.length ? targets[i % targets.length] : null });
  }
  banner('MISILES FUERA', false, 0.9);
}
