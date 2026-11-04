/**
 * Enemigos (creación, Coloso, cajas) y sistema de daño.
 * Script clásico: comparte el ámbito global con los demás archivos de js/ (ver README).
 */
// ---------- enemigos ----------
const enemyMat = () =>
  new THREE.MeshStandardMaterial({
    color: 0x3d2230,
    emissive: 0x2a0610,
    metalness: 0.6,
    roughness: 0.36,
    flatShading: true,
    map: panelTex,
    bumpMap: panelTex,
    bumpScale: 0.025,
    envMap: envTex,
    envMapIntensity: 0.55,
  });
const coreMat = new THREE.MeshBasicMaterial({ color: 0xff4d6a });
const ENEMY_HULL = MS.hullMaterial(SURF, {
  color: 0x4a2434,
  emissive: 0x2a0610,
  roughness: 1.1,
  metalness: 1,
  clearcoat: TOUCH ? 0 : 0.35,
  envMap: envTex,
  envMapIntensity: 0.7,
  repeat: 0.55,
  normalScale: 1,
});
ENEMY_HULL.flatShading = true;
const UPG_E = {
  radius: 0.14,
  crease: 38,
  seg: 2,
  uvAll: true,
  materialFor: (m) => (m.isMeshStandardMaterial && !m.transparent ? ENEMY_HULL : null),
};
function regEnemy(o) {
  const e = Object.assign(
    {
      obj: null,
      t: Math.random() * 10,
      fire: 2 + Math.random() * 2,
      v: V(),
      vel: V(),
      wp: V(),
      burst: 0,
      bt: 0,
      seed: Math.random() * 10,
      hitT: 0,
    },
    o,
  );
  e.max = e.hp;
  e.obj.updateMatrixWorld();
  e.obj.getWorldPosition(e.wp);
  enemies.push(e);
  return e;
}
function mkEnemy(type) {
  const g = new THREE.Group(),
    hull = enemyMat();
  let r, hp, pts;
  if (type === 'drone') {
    g.add(new THREE.Mesh(new THREE.IcosahedronGeometry(1.7, 0), hull));
    const c = new THREE.Mesh(new THREE.SphereGeometry(0.6, 10, 8), coreMat);
    c.position.z = -1.4;
    g.add(c);
    for (let i = 0; i < 3; i++) {
      const f = box(0.15, 2.6, 0.9, hull);
      f.rotation.z = (i * PI * 2) / 3;
      f.position.z = 0.6;
      g.add(f);
    }
    r = 2.2;
    hp = 3;
    pts = 100;
  } else if (type === 'walker') {
    const b = new THREE.Mesh(new THREE.SphereGeometry(2.3, 20, 14), hull);
    b.position.y = 5;
    b.scale.y = 0.75;
    g.add(b);
    const eye = new THREE.Mesh(new THREE.SphereGeometry(0.75, 12, 8), coreMat);
    eye.position.set(0, 5, -2.1);
    g.add(eye);
    const gun = box(0.5, 0.5, 2.6, hull);
    gun.position.set(1.6, 4.6, -1.4);
    g.add(gun);
    g.userData.legs = [];
    for (let i = 0; i < 3; i++) {
      const a = (i * PI * 2) / 3,
        l = new THREE.Mesh(new THREE.CylinderGeometry(0.22, 0.3, 6.2, 6), hull);
      l.position.set(Math.sin(a) * 2.2, 2.6, Math.cos(a) * 2.2);
      l.rotation.set(Math.cos(a) * 0.45, 0, -Math.sin(a) * 0.45);
      g.add(l);
      g.userData.legs.push(l);
    }
    r = 3.2;
    hp = 12;
    pts = 250;
  } else {
    const b = new THREE.Mesh(new THREE.CylinderGeometry(7, 9, 3, 6), hull);
    g.add(b);
    const t = new THREE.Mesh(new THREE.TorusGeometry(5, 0.35, 6, 32), coreMat);
    t.rotation.x = PI / 2;
    t.position.y = -1.6;
    g.add(t);
    for (const s of [-1, 1]) {
      const p = box(2, 1.6, 5, hull);
      p.position.set(s * 7.5, 0, 0);
      g.add(p);
    }
    r = 9;
    hp = 45 + wave * 5;
    pts = 800;
  }
  MS.upgrade(g, UPG_E);
  g.traverse((o) => {
    if (o.isMesh) o.castShadow = true;
  });
  scene.add(g);
  return regEnemy({ type, obj: g, r, hp, pts });
}
// el Coloso: jefe gigante con cuatro módulos de armas destructibles que protegen el núcleo
function mkColossus() {
  const g = new THREE.Group(),
    hull = enemyMat();
  const core = new THREE.Mesh(new THREE.IcosahedronGeometry(9, 1), hull);
  g.add(core);
  const eye = new THREE.Mesh(new THREE.SphereGeometry(3.2, 20, 14), coreMat);
  eye.position.z = -7.6;
  g.add(eye);
  const ring = new THREE.Mesh(
    new THREE.TorusGeometry(15, 1.2, 8, 64),
    new THREE.MeshBasicMaterial({ color: 0xff8a3d }),
  );
  ring.rotation.x = PI / 2;
  g.add(ring);
  g.userData.ring = ring;
  for (const s of [-1, 1]) {
    const wing = box(46, 1.2, 6, hull);
    wing.position.set(s * 24, 4, 6);
    wing.rotation.z = s * 0.25;
    g.add(wing);
  }
  const spine = box(3, 3, 30, hull);
  spine.position.z = 12;
  g.add(spine);
  g.traverse((o) => {
    if (o.isMesh) o.castShadow = true;
  });
  g.position.set(clamp(P.pos.x + 180, -450, 450), 80, clamp(P.pos.z - 180, -450, 450));
  scene.add(g);
  const boss = regEnemy({ type: 'boss', obj: g, r: 11, hp: 500 + wave * 45, pts: 10000, pods: [] });
  for (let i = 0; i < 4; i++) {
    const pod = new THREE.Group(),
      a = (i / 4) * PI * 2 + PI / 4;
    pod.add(box(7, 5, 9, hull));
    for (const s of [-1, 1]) {
      const c = new THREE.Mesh(new THREE.CylinderGeometry(0.6, 0.7, 8, 10), hull);
      c.rotation.x = PI / 2;
      c.position.set(s * 1.8, -1, -6);
      pod.add(c);
    }
    const l = new THREE.Mesh(new THREE.SphereGeometry(1.2, 10, 8), coreMat);
    l.position.set(0, 0, -4.6);
    pod.add(l);
    pod.position.set(Math.cos(a) * 19, -4, Math.sin(a) * 19);
    pod.traverse((o) => {
      if (o.isMesh) o.castShadow = true;
    });
    g.add(pod);
    boss.pods.push(
      regEnemy({
        type: 'pod',
        obj: pod,
        parent: boss,
        r: 5.5,
        hp: 110 + wave * 12,
        pts: 1500,
        fire: 1 + i * 0.4,
      }),
    );
  }
  MS.upgrade(g, UPG_E);
  g.traverse((o) => {
    if (o.isMesh) o.castShadow = true;
  });
  return boss;
}
function spawn(type) {
  if (!type) {
    const x = Math.random();
    type = x < 0.5 ? 'drone' : x < 0.82 || wave < 2 ? 'walker' : 'cruiser';
  }
  const a = Math.random() * PI * 2,
    d = 170 + Math.random() * 90;
  const x = clamp(P.pos.x + Math.cos(a) * d, -470, 470),
    z = clamp(P.pos.z + Math.sin(a) * d, -470, 470);
  const e = mkEnemy(type);
  e.obj.position.set(x, type === 'drone' ? 20 + Math.random() * 30 : type === 'walker' ? H(x, z) : 60, z);
  if (type === 'cruiser') {
    const to = P.pos.clone().add(V((Math.random() - 0.5) * 80, 0, (Math.random() - 0.5) * 80));
    to.y = 60;
    e.v = to.sub(e.obj.position).normalize().multiplyScalar(12);
  }
  e.obj.updateMatrixWorld();
  e.obj.getWorldPosition(e.wp);
  return e;
}
const bossAlive = () => enemies.some((e) => e.type === 'boss');
function dropCrate(p) {
  const type = pick(['escopeta', 'gatling', 'canon', 'laser', 'rifle']),
    col = WEAP[type].color,
    g = new THREE.Group();
  const b = box(
    2,
    1.3,
    2,
    new THREE.MeshStandardMaterial({ color: 0x2a3346, metalness: 0.5, roughness: 0.4 }),
  );
  g.add(b);
  const ed = new THREE.Mesh(
    new THREE.BoxGeometry(2.1, 1.4, 2.1),
    new THREE.MeshBasicMaterial({ color: col, wireframe: true }),
  );
  g.add(ed);
  const bm2 = new THREE.Mesh(
    new THREE.CylinderGeometry(0.22, 0.22, 40, 8, 1, true),
    new THREE.MeshBasicMaterial({
      color: col,
      transparent: true,
      opacity: 0.14,
      blending: THREE.AdditiveBlending,
      depthWrite: false,
    }),
  );
  bm2.position.y = 20;
  g.add(bm2);
  g.position.set(p.x, H(p.x, p.z) + 0.8, p.z);
  b.castShadow = true;
  scene.add(g);
  crates.push({ obj: g, type, t: 35 });
}

// ---------- daño ----------
function damage(e, n, brk) {
  if (!brk && e.type === 'boss' && e.pods.some((p) => enemies.includes(p))) n *= 0.12;
  e.hp -= n;
  e.hitT = 0.12;
}
function angleTo(p) {
  const rel = p.clone().sub(P.pos);
  rel.y = 0;
  const l = rel.length() || 1;
  return Math.atan2(
    rel.dot(V(Math.cos(P.yaw), 0, -Math.sin(P.yaw))) / l,
    rel.dot(V(-Math.sin(P.yaw), 0, -Math.cos(P.yaw))) / l,
  );
}
function hurt(n, from) {
  if (P.inv > 0 || P.rollT > 0 || P.dodgeT > 0 || P.dashT > 0 || state !== 'play') return;
  if (CH === 3 && T1) {
    T1.hp = P.hp;
    const d = T1.takeDamage(n, from ? { x: from.x, y: from.y, z: from.z } : null, 'contact', !!P.t1Minor);
    P.t1Minor = false;
    T1.hp = P.hp;
    if (d <= 0) return;
    n = d;
  }
  if (CH === 2 && P.tShieldUp && from && tInFront(from, 0.25)) {
    P.tCharge = Math.min(100, P.tCharge + n * 0.8);
    emit(from.clone().lerp(P.pos, 0.7), 8, 0xffc070, 6, 0.3);
    return;
  }
  if (P.shieldT > 0) n *= 0.3;
  const dmg = n * dmgK();
  P.hp -= dmg;
  if (from) {
    const a = angleTo(from);
    HUD.hurtDir(a);
    const sx = Math.sin(a);
    if (Math.abs(sx) > 0.35) {
      const i = sx < 0 ? 0 : 1;
      P.armHp[i] = Math.max(0, P.armHp[i] - dmg * 1.6);
    }
  }
  P.inv = 0.5;
  shake = 1.2;
  vig = 0.8;
  if (film) film.uniforms.hit.value = 1;
  emit(P.pos, 20, 0xff5d73, 10, 0.6);
  if (P.hp <= 0) {
    P.hp = 0;
    state = 'over';
    HUD.die();
    mech.visible = false;
    shield.visible = beam.visible = false;
    emit(P.pos, 320, 0xff8a3d, 30, 1.6, 2);
    smoke(P.pos, 40, 9, 5, 0.15, 8);
    spawnDebris(P.pos, 16, 1.4);
    shockwave(P.pos, 22);
    shake = 3;
    fires.push({ p: P.pos.clone(), t: 10 });
    if (score > best) {
      best = score;
      try {
        localStorage.setItem('gaviota3d-best', best);
      } catch (e) {}
    }
    if (locked()) document.exitPointerLock();
    setTimeout(showOver, 1600);
  }
}
function kill(e) {
  score += e.pts;
  HUD.kill(e);
  const big = e.type === 'boss' ? 4 : e.type === 'cruiser' || e.type === 'pod' ? 2 : 1,
    p = e.wp.clone();
  emit(p, 70 * big, 0xff8a3d, 14 * big, 1.1, 1.6 * big);
  emit(p, 30 * big, 0xffffff, 8 * big, 0.6);
  smoke(p, 10 * big, 4 * big, 4, 0.16, 4 * big);
  spawnDebris(p, 6 * big, big);
  shockwave(p, e.r * 2.2);
  shake = Math.max(shake, 0.4 * big);
  if (e.type === 'walker' || e.type === 'cruiser' || e.type === 'pod') {
    fires.push({ p: V(p.x, e.type === 'walker' ? H(p.x, p.z) + 3 : p.y, p.z), t: 9 });
    if (e.type !== 'walker' || Math.random() < 0.45) dropCrate(p);
  }
  if (e.parent) {
    if (e.obj.parent) e.obj.parent.remove(e.obj);
  } else scene.remove(e.obj);
  if (e === P.lock) P.lock = null;
  if (e.type === 'pod') {
    const left = e.parent.pods.filter((q) => q !== e && enemies.includes(q) && q.hp > 0).length;
    if (!left) banner('¡NÚCLEO EXPUESTO!', true, 2);
  }
  if (e.type === 'boss') {
    for (const q of e.pods) q.hp = -2e9;
    P.hp = Math.min(100, P.hp + 40);
    P.mis = 100;
    banner('COLOSO DERRIBADO');
    spawnDebris(p, 30, 3);
  }
}
function segHit(a, b, c, r) {
  const ab = b.clone().sub(a),
    t = clamp(c.clone().sub(a).dot(ab) / Math.max(ab.lengthSq(), 1e-6), 0, 1);
  return a.clone().addScaledVector(ab, t).distanceToSquared(c) < r * r;
}
