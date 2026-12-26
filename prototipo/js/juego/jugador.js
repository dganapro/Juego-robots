/**
 * Actualización del jugador: movimiento, turbo, transformaciones por piloto.
 * Script clásico: comparte el ámbito global con los demás archivos de js/ (ver README).
 */
// ---------- jugador ----------
function updPlayer(dt) {
  if (CH === 3) {
    P.m = 2;
    P.target = clamp(P.target, 0, 2);
  } else if (CH === 1) {
    P.m = 2;
    srCoreUpd(dt);
  } else {
    const was = P.m !== P.target,
      sp = (CH === 2 ? 4.5 : 2.3) * dt;
    P.m += clamp(P.target - P.m, -sp, sp);
    if (was && P.m === P.target) transformDone();
  }
  const md = mode(),
    jet = clamp(1 - P.m, 0, 1),
    robo = clamp(P.m - 1, 0, 1);
  const fwd = (keys.KeyW ? 1 : 0) - (keys.KeyS ? 1 : 0) - joy.y,
    str = (keys.KeyD ? 1 : 0) - (keys.KeyA ? 1 : 0) + joy.x;
  const up = keys.Space || touchUp,
    down = keys.KeyC || keys.ControlLeft;
  const wantBoost =
    (keys.ShiftLeft || keys.ShiftRight || touchTurbo || joy.boost) &&
    !P.exhausted &&
    P.energy > 1 &&
    P.beamT <= 0 &&
    !(CH === 1 && P.overT > 0);
  if (wantBoost) {
    P.energy = Math.max(0, P.energy - 30 * dt);
    P.regen = 0.6;
    if (P.energy <= 1) P.exhausted = true;
  } else if ((P.regen -= dt) <= 0) P.energy = Math.min(100, P.energy + 22 * dt);
  if (P.exhausted && P.energy >= 20) P.exhausted = false;
  P.boost = lerp(P.boost, wantBoost ? 1 : 0, 1 - Math.exp(-8 * dt));
  const lk = 1.8 * dt;
  if (keys.ArrowLeft) P.yaw += lk;
  if (keys.ArrowRight) P.yaw -= lk;
  if (keys.ArrowUp) P.pitch += lk * 0.7;
  if (keys.ArrowDown) P.pitch -= lk * 0.7;
  P.pitch = clamp(P.pitch, md === 2 ? -0.6 : -1, 0.95);
  const f = V(-Math.sin(P.yaw), 0, -Math.cos(P.yaw)),
    r = V(Math.cos(P.yaw), 0, -Math.sin(P.yaw)),
    dir = aimDir();
  if (P.slashT > 0) {
    P.slashT -= dt;
    const tg = P.slashTarget && enemies.includes(P.slashTarget) ? P.slashTarget : null;
    if (tg) {
      const to = tg.wp.clone().sub(P.pos),
        d = to.length();
      P.vel.copy(to.normalize().multiplyScalar(d > tg.r + 4 ? (CH ? 150 : 110) : 0));
      if (!P.slashHit && d < tg.r + 5) {
        P.slashHit = true;
        damage(tg, P.slashDmg || 18);
        emit(tg.wp, 50, 0xaef6ff, 16, 0.6, 1.6);
        shockwave(tg.wp, 6, 0x7fe3ff);
        shake = 1;
        P.vel.multiplyScalar(0);
      }
    } else {
      P.vel.copy(f).multiplyScalar(45);
      if (!P.slashHit && P.slashT < 0.22) {
        P.slashHit = true;
        for (const e of enemies) {
          const to = e.wp.clone().sub(P.pos);
          if (to.length() < e.r + 9 && to.normalize().dot(f) > 0.2) {
            damage(e, P.slashDmg || 18);
            emit(e.wp, 30, 0xaef6ff, 12, 0.5);
          }
        }
      }
    }
    if (Math.random() < 0.8) emit(blade.children[0].getWorldPosition(V()), 2, 0xaef6ff, 2, 0.25, 1.4);
    if (P.slashT <= 0) blade.visible = false;
  } else if (CH === 3) {
    t1Move(dt, fwd, str, up, wantBoost, f, r, dir);
  } else if (CH === 2) {
    titanMove(dt, fwd, str, up, down, wantBoost, f, r, dir);
  } else if (md === 0) {
    P.yaw -= str * 1.3 * dt;
    const sp = wantBoost ? 130 : 58 + clamp(fwd, -1, 1) * (fwd > 0 ? 38 : 24);
    P.vel.lerp(dir.clone().multiplyScalar(sp), 1 - Math.exp(-(wantBoost ? 2 : 3) * dt));
  } else if (md === 1) {
    const w = f
      .clone()
      .multiplyScalar(clamp(fwd, -1, 1))
      .addScaledVector(r, clamp(str, -1, 1));
    w.y = (up ? 1 : 0) - (down ? 1 : 0);
    if (wantBoost && w.lengthSq() < 0.01) w.copy(dir);
    if (w.lengthSq() > 1) w.normalize();
    P.vel.lerp(w.multiplyScalar(wantBoost ? 66 : 28), 1 - Math.exp(-4 * dt));
  } else {
    const w = f
      .clone()
      .multiplyScalar(clamp(fwd, -1, 1))
      .addScaledVector(r, clamp(str, -1, 1));
    if (wantBoost && w.lengthSq() < 0.01) w.copy(f);
    if (w.lengthSq() > 1) w.normalize();
    const sp = P.beamT > 0 ? 0 : (wantBoost ? 38 : 15) * (CH === 1 ? srSpeed() : 1),
      k = 1 - Math.exp(-(P.grounded || wantBoost ? 10 : CH ? 5 : 2) * dt);
    P.vel.x = lerp(P.vel.x, w.x * sp, k);
    P.vel.z = lerp(P.vel.z, w.z * sp, k);
    P.vel.y -= 48 * dt;
    if (up) {
      if (P.grounded) P.vel.y = 19;
      else if (P.vel.y < 6) P.vel.y += 60 * dt;
    }
    P.walk = lerp(P.walk, P.grounded && !wantBoost ? Math.min(1, w.length()) : 0, 1 - Math.exp(-8 * dt));
    P.phase += dt * 9 * P.walk;
    if (P.grounded && wantBoost && Math.random() < 0.5)
      smoke(V(P.pos.x, P.pos.y - 2.7, P.pos.z), 1, 2.5, 1.2, 0.3, 2);
  }
  P.pos.addScaledVector(P.vel, dt);
  const wasG = P.grounded;
  P.grounded = false;
  const foot = footH(),
    gy = H(P.pos.x, P.pos.z);
  if (P.pos.y < gy + foot) {
    if (md === 0 && CH === 0 && P.vel.y < -25) hurt(6);
    P.pos.y = gy + foot;
    if (md === 0 && CH === 0) P.vel.y = Math.abs(P.vel.y) * 0.3;
    else P.vel.y = Math.max(0, P.vel.y);
    P.grounded = true;
  }
  P.pos.y = Math.min(P.pos.y, 320);
  const hr = hitR();
  for (const b of buildings) {
    const dx = P.pos.x - b.x,
      dz = P.pos.z - b.z,
      px = b.w / 2 + hr - Math.abs(dx),
      pz = b.d / 2 + hr - Math.abs(dz),
      py = b.h + foot - P.pos.y;
    if (px > 0 && pz > 0 && py > 0) {
      if (py < Math.min(px, pz) && py < 4) {
        P.pos.y = b.h + foot;
        P.vel.y = Math.max(0, P.vel.y);
        P.grounded = true;
      } else {
        if (md === 0 && CH === 0 && P.vel.length() > 30) {
          hurt(8);
          P.vel.multiplyScalar(-0.3);
        }
        if (px < pz) {
          P.pos.x += Math.sign(dx) * px;
          P.vel.x = 0;
        } else {
          P.pos.z += Math.sign(dz) * pz;
          P.vel.z = 0;
        }
      }
    }
  }
  if (Math.abs(P.pos.x) > 1100) {
    P.pos.x = Math.sign(P.pos.x) * 1100;
    P.vel.x *= -0.5;
  }
  if (Math.abs(P.pos.z) > 1100) {
    P.pos.z = Math.sign(P.pos.z) * 1100;
    P.vel.z *= -0.5;
  }
  if (P.grounded && !wasG && P.wasAir && (CH === 2 ? md === 1 : md === 2)) {
    if (CH === 3 && T1) T1.hp = P.hp;
    P.crouch = 0.7;
    smoke(V(P.pos.x, P.pos.y - 2.6, P.pos.z), 14, 3, 1.4, 0.3, 8);
    shake = Math.max(shake, 0.5);
  }
  P.wasAir = !P.grounded;
  const yawVel = (P.yaw - P.prevYaw) / Math.max(dt, 1e-4);
  P.prevYaw = P.yaw;
  P.roll = lerp(P.roll, clamp(yawVel * 0.35, -1, 1), 1 - Math.exp(-5 * dt));
  P.mis = Math.min(100, P.mis + dt * (md === 1 ? 14 : 7));
  P.inv -= dt;
  P.slashCd = Math.max(0, P.slashCd - dt);
  for (let i = 0; i < 3; i++) P.abCd[i] = Math.max(0, P.abCd[i] - dt);
  P.rollT = Math.max(0, P.rollT - dt);
  P.shieldT = Math.max(0, P.shieldT - dt);
  updLock();
  if (CH === 2) titanUpdate(dt);
  for (let i = 0; i < 2; i++) {
    const a = P.arms[i],
      w = WEAP[a.w];
    a.cd -= dt;
    if (a.rel > 0) {
      a.rel -= dt;
      if (a.rel <= 0) {
        a.ammo = w.mag;
        HUD.reloaded(i);
      }
    }
    if (CH === 1 && P.target === 1 && i === 0) {
      if ((fireHeld[0] || keys.KeyJ) && P.slashT <= 0) slash();
      continue;
    }
    if (CH === 2 && md !== 2) {
      a.spin = 0;
      continue;
    }
    if (CH === 3 && !t1Free()) {
      a.spin = 0;
      continue;
    }
    const firing =
      (fireHeld[i] || (i === 0 && keys.KeyJ) || (i === 1 && keys.KeyK)) &&
      !morphing() &&
      P.beamT <= 0 &&
      P.slashT <= 0;
    if (firing) fireArm(i, dt);
    else a.spin = Math.max(0, a.spin - dt * 1.5);
    if (guns[i].userData.spin) guns[i].userData.spin.rotation.y += a.spin * dt * 40;
  }
  if (CH === 0) applyPose(P.m);
  mech.position.copy(P.pos);
  if (md === 2 && P.grounded && CH === 0) mech.position.y += Math.abs(Math.sin(P.phase)) * 0.12;
  const rollSpin = P.rollT > 0 ? (1 - P.rollT / 0.75) * PI * 2 * P.rollDir : 0;
  mech.rotation.set(P.pitch * jet, P.yaw, P.roll * jet + rollSpin);
  if (CH === 1) srPose(dt, false, up);
  else if (CH === 2) titanPose(dt, false, up);
  else if (CH === 3) t1Pose(dt, false);
  else {
    armR.rotation.x += P.pitch * (1 - jet);
    armL.rotation.x += P.pitch * (1 - jet);
    if (P.slashT > 0) {
      armL.rotation.y = lerp(0.9, -0.9, 1 - P.slashT / 0.4);
      armL.rotation.x -= 0.3;
    }
    const sw = Math.sin(P.phase) * 0.5 * P.walk * robo;
    legs[0].rotation.x += sw;
    legs[1].rotation.x -= sw;
    mechLife(dt, jet, robo, false);
    if (robo > 0.5 && P.boost > 0.3) {
      legs[0].rotation.x += 0.25;
      legs[1].rotation.x -= 0.1;
    }
    const fl =
      jet * (1 + (fwd > 0 ? 0.4 : 0) + P.boost * 1.4) +
      (1 - jet) * (1 - robo) * (0.55 + P.boost) +
      robo * (P.grounded && P.boost < 0.2 ? 0 : (up ? 1 : 0.4) + P.boost) +
      (P.slashT > 0 ? 1 : 0);
    for (const x of flames) {
      x.scale.set(1 + P.boost * 0.4, 1 + P.boost * 0.4, Math.max(0.001, fl * (0.8 + Math.random() * 0.4)));
      x.visible = fl > 0.02;
      if (P.boost > 0.3 && Math.random() < 0.6) emit(x.getWorldPosition(V()), 1, 0xff9a50, 3, 0.35);
    }
    navLights.forEach((n, i) => {
      n.visible = (time * 2 + i * 0.5) % 1 < 0.55;
      if (md === 0 && P.vel.length() > 70) emit(n.getWorldPosition(V()), 1, 0xc8d8ff, 0.5, 0.7, 0.6);
    });
  }
  shield.visible = P.shieldT > 0;
  if (shield.visible) {
    shield.position.copy(P.pos);
    shield.position.y += robo * 1.2;
    shieldWire.rotation.y += dt * 0.8;
    shieldWire.rotation.x += dt * 0.4;
    const fade = P.shieldT < 1 ? (Math.sin(time * 30) > 0 ? 1 : 0.3) : 1;
    shield.children[0].material.opacity = 0.1 * fade;
    shieldWire.material.opacity = 0.35 * fade;
  }
  if (P.beamT > 0) {
    P.beamT -= dt;
    const m = guns[1].userData.muzzle.getWorldPosition(V()),
      end = P.lock ? P.lock.wp.clone() : aimPoint().p;
    if (end.distanceTo(m) < 20) end.copy(m).addScaledVector(aimDir(), 350);
    const L = end.distanceTo(m),
      w = 0.9 + Math.sin(time * 60) * 0.25;
    beam.visible = true;
    beam.position.copy(m);
    beam.lookAt(end);
    beam.scale.set(w, w, L);
    for (const e of enemies)
      if (segHit(m, end, e.wp, e.r + 1.4)) {
        damage(e, 48 * dt);
        if (Math.random() < 0.4) emit(e.wp, 4, 0xffc090, 10, 0.4);
      }
    emit(end, 3, 0xff8a3d, 12, 0.4);
    if (Math.random() < 0.3) smoke(end, 1, 3, 1.5, 0.2, 3);
    shake = Math.max(shake, 0.35);
    flash.position.copy(m);
    flash.intensity = Math.max(flash.intensity, 2.2);
    if (P.beamT <= 0) beam.visible = false;
  } else beam.visible = false;
  P.near = null;
  for (const c of crates)
    if (c.obj.position.distanceTo(P.pos) < 10) {
      P.near = c;
      break;
    }
}
