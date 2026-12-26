/**
 * Bucle principal y arranque del juego.
 * Script clásico: comparte el ámbito global con los demás archivos de js/ (ver README).
 */
// ---------- bucle ----------
let last = performance.now(),
  showT = 0;
const perf = { t: 0, n: 0, lvl: 0 };
function loop(now) {
  const raw = (now - last) / 1000,
    dt = clamp(raw, 0, 0.05);
  last = now;
  time += dt;
  if (TOUCH && state === 'play' && innerHeight > innerWidth) {
    state = 'pause';
    showPause();
  }
  if (state === 'play' && raw > 0 && raw < 0.5) {
    perf.t += raw;
    perf.n++;
    if (perf.t > 4) {
      const fps = perf.n / perf.t;
      perf.t = perf.n = 0;
      if (fps < 40 && perf.lvl === 0) {
        perf.lvl = 1;
        renderer.setPixelRatio(1);
        if (composer) composer.setPixelRatio(1);
        resize();
      } else if (fps < 32 && perf.lvl === 1) {
        perf.lvl = 2;
        if (bloomPass) bloomPass.enabled = false;
        sun.castShadow = false;
      }
    }
  }
  if (state === 'menu' && CH === 3) {
    showT += dt;
    P.target = 0;
    P.m = 2;
    mech.position.set(0, 3.95, 140);
    mech.rotation.set(0, time * 0.22 + PI + Math.sin(time * 0.4) * 0.7, 0);
    t1Pose(dt, true);
  } else if (state === 'menu' && CH === 2) {
    showT += dt;
    P.target = [0, 1, 2, 1].at(Math.floor(showT / 3.2) % 4);
    {
      const sp = 1.6 * dt;
      P.m += clamp(P.target - P.m, -sp, sp);
    }
    mech.position.set(
      0,
      footH() + clamp(P.m - 1, 0, 1) * 1.4 + Math.sin(time * 1.5) * 0.15 * clamp(P.m - 1, 0, 1),
      140,
    );
    mech.rotation.set(0, time * 0.22 + PI + Math.sin(time * 0.4) * 0.7, 0);
    titanPose(dt, true, false);
  } else if (state === 'menu' && CH === 1) {
    showT += dt;
    P.target = Math.floor(showT / 3.2) % 3;
    P.m = 2;
    mech.position.set(0, 2.97, 140);
    mech.rotation.set(0, time * 0.22 + PI + Math.sin(time * 0.4) * 0.7, 0);
    srPose(dt, true, false);
  } else if (state === 'menu') {
    showT += dt;
    P.target = Math.floor(showT / 3.2) % 3;
    {
      const sp = 1.3 * dt;
      P.m += clamp(P.target - P.m, -sp, sp);
    }
    applyPose(P.m);
    mechLife(dt, clamp(1 - P.m, 0, 1), clamp(P.m - 1, 0, 1), true);
    {
      const rb = clamp(P.m - 1, 0, 1);
      armL.rotation.x -= 1.05 * rb;
      armR.rotation.x -= 0.55 * rb;
      armL.rotation.z -= 0.15 * rb;
    }
    mech.position.set(0, lerp(6, 6.5, clamp(P.m - 1, 0, 1)) + Math.sin(time * 1.5) * 0.3, 140);
    mech.rotation.set(0, time * 0.22 + PI + Math.sin(time * 0.4) * 0.7, 0);
    for (const x of flames)
      x.scale.set(1, 1, Math.max(0.001, (1 - clamp(P.m - 1, 0, 1)) * (0.8 + Math.random() * 0.4)));
    navLights.forEach((n, i) => (n.visible = (time * 2 + i * 0.5) % 1 < 0.55));
  }
  if (state === 'play') {
    updPlayer(dt);
    updEnemies(dt);
    updWaves(dt);
  }
  if (state === 'play' || state === 'over') {
    updShots(dt);
    if (state === 'over') updEnemies(0);
  }
  beacons.forEach((b, i) => (b.visible = (time * 0.8 + i * 0.37) % 1 < 0.4));
  updFx(dt);
  updSys(SPARK, dt);
  updSys(SMOKE, dt);
  updCamera(dt);
  sky.position.copy(camera.position);
  stars.position.copy(camera.position);
  camera.updateMatrixWorld();
  if (state === 'play' || state === 'over') updHUD(dt);
  if (film) film.uniforms.time.value = time;
  if (composer) composer.render(dt);
  else renderer.render(scene, camera);
  requestAnimationFrame(loop);
}
reset();
mech.position.set(0, 6, 140);
setChar(CH);
showMenu();
requestAnimationFrame(loop);
window.__g = {
  get T1() {
    return T1;
  },
  get P() {
    return P;
  },
  get enemies() {
    return enemies;
  },
  boss: () => mkColossus(),
  spawn: (t) => spawn(t),
  dropCrate: (p) => dropCrate(p),
  get state() {
    return state;
  },
};
