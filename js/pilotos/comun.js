/**
 * Común a todos los pilotos: mejora de superficies, sombras, poses en cascada, escudo y rayo.
 * Script clásico: comparte el ámbito global con los demás archivos de js/ (ver README).
 */
MS.upgrade(gvRoot, UPG);
MS.upgrade(srRoot, UPG);
MS.upgrade(tRoot, UPG);
MS.upgrade(t1Root, UPG);
const NOSHADOW = new Set([M.flame, M.eye, M.glow, M.blade, M.core, M.navR, M.navG]);
mech.traverse((o) => {
  if (o.isMesh && !NOSHADOW.has(o.material) && !o.material.transparent) o.castShadow = true;
});
// transformación en cascada: cada pieza arranca con su propio retraso
function applyPose(m) {
  m = clamp(m || 0, 0, 2);
  const i = Math.min(1, Math.floor(m)),
    t0 = m - i;
  for (const pt of PARTS) {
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
// detalles vivos: respiración, cabeza que sigue al blanco, rodillas y retroceso
function mechLife(dt, jet, robo, inMenu) {
  const br = Math.sin(time * 2.2) * (1 - jet);
  TORSO.position.y += br * 0.03;
  CHEST.position.y += br * 0.035;
  for (const s of SHOULDERS) s.position.y += br * 0.025;
  if (robo > 0) {
    let hy = 0,
      hp = 0;
    if (!inMenu && P.lock) {
      mech.updateMatrixWorld();
      const l = mech.worldToLocal(P.lock.wp.clone());
      hy = clamp(Math.atan2(-l.x, -l.z), -0.7, 0.7);
      hp = clamp(Math.atan2(l.y - 3.4, Math.hypot(l.x, l.z)), -0.45, 0.45);
    } else if (inMenu) {
      hy = Math.sin(time * 0.7) * 0.45;
    }
    P.headY = lerp(P.headY || 0, hy, 1 - Math.exp(-8 * dt));
    P.headP = lerp(P.headP || 0, hp, 1 - Math.exp(-8 * dt));
    HEAD.rotation.y += P.headY * robo;
    HEAD.rotation.x += P.headP * robo;
  }
  for (let k = 0; k < 2; k++) {
    const bend = inMenu
      ? 0.12
      : Math.max(0, Math.sin(P.phase + k * PI)) * 0.9 * P.walk + (P.crouch || 0) + 0.1;
    legs.at(k).userData.shin.rotation.x = -bend * robo;
    if (P.recoil) {
      arms.at(k).rotation.x -= P.recoil.at(k) * 0.38 * (1 - jet);
      P.recoil[k] *= Math.exp(-12 * dt);
    }
  }
  P.crouch = (P.crouch || 0) * Math.exp(-5 * dt);
}
function transformDone() {
  for (const [x, y, z] of [
    [1.4, 3, 0],
    [-1.4, 3, 0],
    [0.7, -0.8, 0],
    [-0.7, -0.8, 0],
  ]) {
    const p = mech.localToWorld(V((x * P.m) / 2, (y * P.m) / 2, z));
    smoke(p, 3, 1.6, 1, 0.55, 3);
    emit(p, 4, 0xffe0b0, 6, 0.25, 0.8);
  }
  shake = Math.max(shake, 0.35);
}
const shield = new THREE.Group();
shield.add(
  new THREE.Mesh(
    new THREE.SphereGeometry(4.6, 32, 16),
    new THREE.MeshBasicMaterial({
      color: 0x7fe3ff,
      transparent: true,
      opacity: 0.1,
      blending: THREE.AdditiveBlending,
      depthWrite: false,
    }),
  ),
);
const shieldWire = new THREE.Mesh(
  new THREE.IcosahedronGeometry(4.7, 2),
  new THREE.MeshBasicMaterial({
    color: 0x7fe3ff,
    wireframe: true,
    transparent: true,
    opacity: 0.35,
    blending: THREE.AdditiveBlending,
    depthWrite: false,
  }),
);
shield.add(shieldWire);
shield.visible = false;
scene.add(shield);
const beam = new THREE.Group();
{
  const g = new THREE.CylinderGeometry(1, 1, 1, 16, 1, true);
  g.rotateX(PI / 2);
  g.translate(0, 0, 0.5);
  beam.add(
    new THREE.Mesh(
      g,
      new THREE.MeshBasicMaterial({
        color: 0xff8a3d,
        transparent: true,
        opacity: 0.55,
        blending: THREE.AdditiveBlending,
        depthWrite: false,
        side: THREE.DoubleSide,
      }),
    ),
  );
  const core = new THREE.Mesh(
    g,
    new THREE.MeshBasicMaterial({ color: 0xfff2dc, blending: THREE.AdditiveBlending, depthWrite: false }),
  );
  core.scale.set(0.35, 0.35, 1);
  beam.add(core);
}
beam.visible = false;
scene.add(beam);
