/**
 * IA enemiga, proyectiles y oleadas.
 * Script clásico: comparte el ámbito global con los demás archivos de js/ (ver README).
 */
// ---------- IA enemiga ----------
function updEnemies(dt) {
  for (const e of enemies) {
    const o = e.obj,
      p = o.position;
    e.t += dt;
    e.fire -= dt;
    const prev = e.wp.clone(),
      dist = e.wp.distanceTo(P.pos);
    if (e.type === 'drone') {
      const tgt = P.pos
        .clone()
        .add(V(Math.sin(e.t * 0.7 + e.seed) * 28, 7 + Math.sin(e.t) * 5, Math.cos(e.t * 0.7 + e.seed) * 28));
      e.v.lerp(
        tgt
          .sub(p)
          .normalize()
          .multiplyScalar(26 + wave * 1.5),
        1 - Math.exp(-1.5 * dt),
      );
      p.addScaledVector(e.v, dt);
      p.y = Math.max(H(p.x, p.z) + 6, p.y);
      o.lookAt(P.pos);
      if (e.fire <= 0 && dist < 160 && state === 'play') {
        eshoot(p.clone(), P.pos.clone().addScaledVector(P.vel, 0.3), 50);
        e.fire = 1.8 + Math.random() * 1.6;
      }
    } else if (e.type === 'walker') {
      const to = V(P.pos.x - p.x, 0, P.pos.z - p.z);
      if (to.length() > 45 && dt > 0) p.addScaledVector(to.normalize(), 7 * dt);
      p.y = H(p.x, p.z);
      o.rotation.y = Math.atan2(-(P.pos.x - p.x), -(P.pos.z - p.z));
      o.userData.legs.forEach((l, i) => (l.position.y = 2.6 + Math.sin(e.t * 6 + i * 2) * 0.25));
      if (e.fire <= 0 && dist < 170) {
        e.burst = 3;
        e.fire = 3 + Math.random() * 1.5;
      }
      if (e.burst > 0 && (e.bt -= dt) <= 0 && state === 'play') {
        eshoot(p.clone().add(V(0, 5, 0)), P.pos, 48);
        e.burst--;
        e.bt = 0.16;
      }
    } else if (e.type === 'cruiser') {
      p.addScaledVector(e.v, dt);
      o.rotation.y += dt * 0.2;
      if (e.fire <= 0 && dist < 190 && state === 'play') {
        for (let i = -3; i <= 4; i++) {
          const t = P.pos.clone().add(V(Math.cos(i) * i * 4, 0, Math.sin(i) * i * 4));
          eshoot(p.clone().add(V(0, -2, 0)), t, 40);
        }
        e.fire = 2.6;
      }
      if (dist > 420) e.hp = -2e9;
    } else if (e.type === 'boss') {
      const a = e.t * 0.12,
        want = P.pos.clone().add(V(Math.cos(a) * 110, 0, Math.sin(a) * 110));
      want.y = Math.max(70, H(want.x, want.z) + 60);
      const mv = want.sub(p),
        l = mv.length();
      if (l > 0) p.addScaledVector(mv.normalize(), Math.min(l, 18 * dt));
      o.lookAt(P.pos.x, p.y - 10, P.pos.z);
      o.userData.ring.rotation.z += dt * 0.6;
      o.userData.ring.material.color.setHSL(0.06, 1, 0.45 + Math.sin(e.t * 5) * 0.15);
      const exposed = !e.pods.some((q) => enemies.includes(q));
      if (state === 'play') {
        if ((e.ring = (e.ring ?? 4) - dt) <= 0) {
          const n = exposed ? 32 : 20;
          for (let i = 0; i < n; i++) {
            const k = (i / n) * PI * 2 + e.t;
            eshoot(
              p.clone(),
              p.clone().add(V(Math.cos(k) * 90, P.pos.y - p.y, Math.sin(k) * 90)),
              exposed ? 38 : 30,
            );
          }
          e.ring = exposed ? 2.6 : 4.5;
        }
        if ((e.spawnT = (e.spawnT ?? 7) - dt) <= 0) {
          for (let i = 0; i < 2; i++) {
            const d = mkEnemy('drone');
            d.obj.position.copy(p).add(V((i - 0.5) * 24, -8, 0));
            d.obj.getWorldPosition(d.wp);
          }
          e.spawnT = exposed ? 6 : 9;
        }
        if (exposed && e.fire <= 0 && dist < 300) {
          for (let i = -2; i <= 2; i++) eshoot(p.clone(), P.pos.clone().add(V(i * 6, 0, 0)), 52);
          e.fire = 1;
        }
      }
    } else if (e.type === 'pod') {
      if (e.fire <= 0 && dist < 280 && state === 'play') {
        e.burst = 3;
        e.fire = 1.6 + Math.random();
      }
      if (e.burst > 0 && (e.bt -= dt) <= 0 && state === 'play') {
        eshoot(e.wp.clone(), P.pos.clone().addScaledVector(P.vel, 0.4), 55);
        e.burst--;
        e.bt = 0.12;
      }
    }
    o.updateMatrixWorld();
    o.getWorldPosition(e.wp);
    if (dt > 0) e.vel.copy(e.wp).sub(prev).divideScalar(dt);
    if (
      state === 'play' &&
      dist < hitR() + e.r &&
      e.type !== 'pod' &&
      CH === 2 &&
      mode() === 0 &&
      e.type !== 'boss'
    ) {
      e.hp -= 30;
      emit(e.wp, 20, 0xffb347, 12, 0.4);
      shake = Math.max(shake, 0.4);
    } else if (state === 'play' && dist < hitR() + e.r && e.type !== 'pod') {
      P.t1Minor = e.type === 'drone' || e.type === 'walker';
      hurt(e.type === 'boss' ? 30 : 20, e.wp);
      if (e.type !== 'boss') e.hp -= 12;
    }
    if (e.hitT > 0) {
      e.hitT -= dt;
      o.scale.setScalar(1 + Math.max(0, e.hitT) * 0.5);
    }
  }
  enemies = enemies.filter((e) => {
    if (e.hp <= 0) {
      if (e.hp > -1e9) kill(e);
      else {
        if (e.parent) {
          if (e.obj.parent) e.obj.parent.remove(e.obj);
        } else scene.remove(e.obj);
        if (e === P.lock) P.lock = null;
      }
      return false;
    }
    return true;
  });
}

function updShots(dt) {
  for (const b of bullets) {
    const a = b.obj.position.clone();
    b.obj.position.addScaledVector(b.v, dt);
    b.l -= dt;
    const bp = b.obj.position;
    for (const e of enemies)
      if (!b.hit && segHit(a, bp, e.wp, e.r)) {
        if (b.pierce) {
          if (b.pierce.has(e)) continue;
          b.pierce.add(e);
          damage(e, b.d, b.brk);
          HUD.hit();
          emit(bp, 14, b.color, 12, 0.35, 1.6);
          shockwave(bp, 3);
          continue;
        }
        b.hit = 1;
        damage(e, b.d);
        HUD.hit();
        emit(bp, 6, b.color, 9, 0.3);
      }
    if (!b.hit && bp.y < H(bp.x, bp.z)) {
      b.hit = 1;
      emit(bp, 5, 0xffd0a0, 7, 0.3);
      smoke(bp, 1, 2, 1, 0.3, 2);
    }
    if (b.hit && b.splash) {
      shockwave(bp, b.splash * 1.4);
      emit(bp, 40, 0xff8a3d, 14, 0.7, 2);
      smoke(bp, 6, 4, 2.5, 0.18, 4);
      for (const e of enemies) if (e.wp.distanceTo(bp) < b.splash + e.r) damage(e, b.d * 0.5);
    }
  }
  bullets = bullets.filter((b) => {
    if (b.hit || b.l <= 0) {
      scene.remove(b.obj);
      return false;
    }
    return true;
  });
  const hr = hitR();
  for (const b of ebullets) {
    b.obj.position.addScaledVector(b.v, dt);
    b.l -= dt;
    const d = b.obj.position.distanceTo(P.pos);
    if (srBlock(b, d) || titanBlock(b, d)) continue;
    if (state === 'play' && P.shieldT > 0 && d < 4.9) {
      b.hit = 1;
      HUD.reflect(angleTo(b.obj.position.clone().addScaledVector(b.v, -0.5)));
      emit(b.obj.position, 8, 0x7fe3ff, 8, 0.3);
      const t = nearestEnemy(b.obj.position);
      if (t) shoot(b.obj.position.clone(), t.wp, WEAP.rifle, 1.5);
    } else if (state === 'play' && d < hr + 0.7) {
      b.hit = 1;
      hurt(9, b.obj.position.clone().addScaledVector(b.v, -0.5));
    }
    if (b.obj.position.y < H(b.obj.position.x, b.obj.position.z)) {
      b.hit = 1;
      emit(b.obj.position, 4, 0xff4060, 5, 0.3);
    }
  }
  ebullets = ebullets.filter((b) => {
    if (b.hit || b.l <= 0) {
      scene.remove(b.obj);
      return false;
    }
    return true;
  });
  for (const s of missiles) {
    s.t += dt;
    if (s.t < 0) {
      s.obj.position.copy(P.pos).add(V(0, 2, 0));
      continue;
    }
    if (!s.target || !enemies.includes(s.target)) s.target = nearestEnemy(s.obj.position);
    if (s.target && s.t > 0.3) {
      const want = s.target.wp.clone().sub(s.obj.position).normalize().multiplyScalar(125);
      s.v.lerp(want, 1 - Math.exp(-4.5 * dt));
    }
    s.obj.position.addScaledVector(s.v, dt);
    s.obj.lookAt(s.obj.position.clone().add(s.v));
    smoke(s.obj.position, 1, 1.4, 1.4, 0.32, 0.5);
    emit(s.obj.position, 1, 0xffb070, 1, 0.15, 1);
    for (const e of enemies)
      if (!s.hit && s.obj.position.distanceTo(e.wp) < e.r + 1) {
        s.hit = 1;
        damage(e, 6);
        HUD.hit();
        emit(s.obj.position, 30, 0xff8a3d, 12, 0.7, 1.6);
        shockwave(s.obj.position, 5);
        smoke(s.obj.position, 4, 3, 2, 0.18, 3);
      }
    if (s.obj.position.y < H(s.obj.position.x, s.obj.position.z)) s.hit = 1;
  }
  missiles = missiles.filter((s) => {
    if (s.hit || s.t > 5) {
      scene.remove(s.obj);
      return false;
    }
    return true;
  });
  for (const c of crates) {
    c.t -= dt;
    c.obj.rotation.y += dt;
    c.obj.children[0].position.y = Math.sin(time * 2) * 0.2;
    c.obj.children[2].visible = !P || c.obj.position.distanceTo(camera.position) > 25;
  }
  crates = crates.filter((c) => {
    if (c.t <= 0) {
      scene.remove(c.obj);
      if (P && P.near === c) P.near = null;
      return false;
    }
    return true;
  });
}
function updWaves(dt) {
  waveT += dt;
  spawnT -= dt;
  if (waveT > 25 && !bossAlive()) {
    wave++;
    waveT = 0;
    P.hp = Math.min(100, P.hp + 15);
    P.armHp = P.armHp.map((v) => Math.min(100, v + 25));
    HUD.wave();
    if (wave % 4 === 0) {
      mkColossus();
      HUD.bossIn();
      banner('¡COLOSO EN EL SECTOR!', true, 2.5);
    } else banner('OLEADA ' + String(wave).padStart(2, '0'));
  }
  const n = enemies.filter((e) => e.type !== 'pod').length;
  if (spawnT <= 0 && n < 8 + wave * 2) {
    spawn();
    spawnT = Math.max(0.7, 2.4 - wave * 0.2) * (bossAlive() ? 2.2 : 1);
  }
}
