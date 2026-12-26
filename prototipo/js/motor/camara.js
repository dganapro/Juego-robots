/**
 * Cámara de seguimiento.
 * Script clásico: comparte el ámbito global con los demás archivos de js/ (ver README).
 */
// ---------- cámara ----------
function updCamera(dt) {
  if (state === 'menu' || !P) {
    const a = time * 0.22;
    const cr = [12.5, 11, 15.5, 16].at(CH);
    camera.position.set(Math.sin(a) * cr, [6.2, 4.3, 5.6, 5.4].at(CH), 140 + Math.cos(a) * cr);
    camera.lookAt(0, [6.8, 4.4, 3.8, 4.4].at(CH), 140);
    sun.position.set(60, 120, 180);
    sun.target.position.set(0, 0, 140);
    return;
  }
  const jet = clamp(1 - P.m, 0, 1),
    robo = clamp(P.m - 1, 0, 1),
    dir = aimDir(),
    r = V(Math.cos(P.yaw), 0, -Math.sin(P.yaw));
  const dist = lerp(lerp(16, 13, 1 - jet), 11, robo) + P.boost * 3 + (CH >= 2 ? 2.5 : 0),
    h = lerp(3.2, 4.4, robo);
  const want = P.pos
    .clone()
    .addScaledVector(dir, -dist)
    .add(V(0, h, 0))
    .addScaledVector(r, (1 - jet) * 1.4 + robo * 1.4);
  camPos.lerp(want, 1 - Math.exp(-12 * dt));
  camPos.y = Math.max(camPos.y, H(camPos.x, camPos.z) + 1.2);
  camera.position.copy(camPos);
  if (shake > 0.01) {
    camera.position.x += (Math.random() - 0.5) * shake;
    camera.position.y += (Math.random() - 0.5) * shake;
    shake *= Math.exp(-5 * dt);
  }
  camera.rotation.set(
    P.pitch,
    P.yaw,
    P.roll * 0.25 * jet + (P.rollT > 0 ? Math.sin((1 - P.rollT / 0.75) * PI) * 0.15 * P.rollDir : 0),
  );
  const fov =
    68 +
    jet * clamp((P.vel.length() - 50) / 4, 0, 10) +
    P.boost * 14 +
    (CH === 1 && P.target === 1 ? clamp(Math.hypot(P.vel.x, P.vel.z) / 40, 0, 1) * 8 : 0);
  if (Math.abs(camera.fov - fov) > 0.1) {
    camera.fov = lerp(camera.fov, fov, 0.12);
    camera.updateProjectionMatrix();
  }
  sun.position.copy(P.pos).add(V(60, 120, 40));
  sun.target.position.copy(P.pos);
}
