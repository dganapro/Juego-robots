/**
 * Partículas: chispas, humo, ondas de choque y escombros.
 * Script clásico: comparte el ámbito global con los demás archivos de js/ (ver README).
 */
// ---------- partículas: chispas (aditivas) y humo (opaco) ----------
const dotTex = new THREE.CanvasTexture(
  canvasTex(64, 64, (g) => {
    const gr = g.createRadialGradient(32, 32, 0, 32, 32, 32);
    gr.addColorStop(0, 'rgba(255,255,255,1)');
    gr.addColorStop(0.35, 'rgba(255,255,255,.55)');
    gr.addColorStop(1, 'rgba(255,255,255,0)');
    g.fillStyle = gr;
    g.fillRect(0, 0, 64, 64);
  }),
);
function makeSystem(max, additive) {
  const pos = new Float32Array(max * 3),
    col = new Float32Array(max * 3),
    size = new Float32Array(max),
    alpha = new Float32Array(max);
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.BufferAttribute(pos, 3));
  g.setAttribute('col', new THREE.BufferAttribute(col, 3));
  g.setAttribute('size', new THREE.BufferAttribute(size, 1));
  g.setAttribute('alpha', new THREE.BufferAttribute(alpha, 1));
  const m = new THREE.ShaderMaterial({
    transparent: true,
    depthWrite: false,
    blending: additive ? THREE.AdditiveBlending : THREE.NormalBlending,
    uniforms: { map: { value: dotTex }, pr: { value: renderer.getPixelRatio() } },
    vertexShader:
      'attribute float size;attribute float alpha;attribute vec3 col;uniform float pr;varying float vA;varying vec3 vC;void main(){vA=alpha;vC=col;vec4 mv=modelViewMatrix*vec4(position,1.);gl_PointSize=size*pr*(420./max(-mv.z,1.));gl_Position=projectionMatrix*mv;}',
    fragmentShader:
      'uniform sampler2D map;varying float vA;varying vec3 vC;void main(){vec4 t=texture2D(map,gl_PointCoord);gl_FragColor=vec4(vC,t.a*vA);}',
  });
  const p = new THREE.Points(g, m);
  p.frustumCulled = false;
  p.renderOrder = additive ? 3 : 2;
  scene.add(p);
  return { max, list: [], g, pos, col, size, alpha };
}
const SPARK = makeSystem(3000, true),
  SMOKE = makeSystem(1400, false);
const tmpC = new THREE.Color();
function emit(p, n, color, spd = 14, life = 0.9, size = 1.2, sys = SPARK, opt = {}) {
  tmpC.set(color);
  for (let i = 0; i < n; i++) {
    const u = Math.random() * 2 - 1,
      t = Math.random() * PI * 2,
      s = Math.sqrt(1 - u * u),
      k = spd * (0.3 + Math.random());
    sys.list.push({
      x: p.x,
      y: p.y,
      z: p.z,
      vx: s * Math.cos(t) * k,
      vy: u * k,
      vz: s * Math.sin(t) * k,
      l: life * (0.5 + Math.random() * 0.5),
      ml: life,
      r: tmpC.r,
      g: tmpC.g,
      b: tmpC.b,
      s: size * (0.6 + Math.random() * 0.8),
      grow: opt.grow || 0,
      rise: opt.rise || 0,
      a: opt.a ?? 1,
      drag: opt.drag ?? 2.5,
    });
  }
  if (sys.list.length > sys.max) sys.list.splice(0, sys.list.length - sys.max);
}
function smoke(p, n, size = 5, life = 3, dark = 0.18, spd = 3) {
  tmpC.setRGB(dark, dark, dark * 1.1);
  emit(p, n, tmpC.getHex(), spd, life, size, SMOKE, { grow: size * 0.9, rise: 3.5, a: 0.55, drag: 1 });
}
function updSys(sys, dt) {
  let n = 0;
  const L = sys.list;
  for (let i = L.length - 1; i >= 0; i--) if ((L[i].l -= dt) <= 0) L.splice(i, 1);
  for (const q of L) {
    const dmp = Math.exp(-q.drag * dt);
    q.vx *= dmp;
    q.vy = q.vy * dmp + q.rise * dt;
    q.vz *= dmp;
    q.x += q.vx * dt;
    q.y += q.vy * dt;
    q.z += q.vz * dt;
    q.s += q.grow * dt;
    const f = q.l / q.ml;
    sys.pos[n * 3] = q.x;
    sys.pos[n * 3 + 1] = q.y;
    sys.pos[n * 3 + 2] = q.z;
    sys.col[n * 3] = q.r;
    sys.col[n * 3 + 1] = q.g;
    sys.col[n * 3 + 2] = q.b;
    sys.size[n] = q.s;
    sys.alpha[n] = q.a * (sys === SMOKE ? Math.min(1, f * 1.6) * Math.min(1, (1 - f) * 6) : f);
    n++;
  }
  sys.g.setDrawRange(0, n);
  for (const k of ['position', 'col', 'size', 'alpha']) sys.g.attributes[k].needsUpdate = true;
}
const waveGeo = new THREE.SphereGeometry(1, 24, 16);
let shock = [];
function shockwave(p, size, color = 0xff8a3d) {
  const m = new THREE.Mesh(
    waveGeo,
    new THREE.MeshBasicMaterial({
      color,
      transparent: true,
      opacity: 0.6,
      blending: THREE.AdditiveBlending,
      depthWrite: false,
    }),
  );
  m.position.copy(p);
  scene.add(m);
  shock.push({ m, t: 0, size });
  flash.position.copy(p);
  flash.intensity = Math.max(flash.intensity, (2.5 * size) / 6);
}
const debrisMat = new THREE.MeshStandardMaterial({
  color: 0x3a2430,
  roughness: 0.6,
  metalness: 0.4,
  flatShading: true,
});
let debris = [];
function spawnDebris(p, n, scale = 1) {
  for (let i = 0; i < n; i++) {
    const s = (0.3 + Math.random() * 1.1) * scale;
    const m = new THREE.Mesh(new THREE.BoxGeometry(s, s * 0.5, s * 0.8), debrisMat);
    m.position.copy(p);
    m.castShadow = true;
    scene.add(m);
    debris.push({
      m,
      v: V((Math.random() - 0.5) * 30, 8 + Math.random() * 22, (Math.random() - 0.5) * 30).multiplyScalar(
        scale > 1.5 ? 1.4 : 1,
      ),
      w: V(Math.random() * 8, Math.random() * 8, Math.random() * 8),
      t: 3 + Math.random() * 2,
      burn: Math.random() < 0.5,
    });
  }
}
function updFx(dt) {
  for (const s of shock) {
    s.t += dt;
    const k = s.t / 0.55;
    s.m.scale.setScalar(0.5 + k * s.size);
    s.m.material.opacity = 0.6 * (1 - k);
  }
  shock = shock.filter((s) => {
    if (s.t >= 0.55) {
      scene.remove(s.m);
      s.m.material.dispose();
      return false;
    }
    return true;
  });
  flash.intensity *= Math.exp(-8 * dt);
  muzzleLight.intensity *= Math.exp(-25 * dt);
  for (const d of debris) {
    d.t -= dt;
    d.v.y -= 30 * dt;
    d.m.position.addScaledVector(d.v, dt);
    d.m.rotation.x += d.w.x * dt;
    d.m.rotation.y += d.w.y * dt;
    const g = H(d.m.position.x, d.m.position.z) + 0.2;
    if (d.m.position.y < g) {
      d.m.position.y = g;
      d.v.y = Math.abs(d.v.y) * 0.35;
      d.v.x *= 0.6;
      d.v.z *= 0.6;
      d.w.multiplyScalar(0.6);
    }
    if (d.burn && Math.random() < 0.3) smoke(d.m.position, 1, 2, 1.4, 0.15, 1);
    if (d.t < 0.5) d.m.scale.setScalar(Math.max(0.01, d.t * 2));
  }
  debris = debris.filter((d) => {
    if (d.t <= 0) {
      scene.remove(d.m);
      d.m.geometry.dispose();
      return false;
    }
    return true;
  });
  for (const f of fires) {
    f.t -= dt;
    if (Math.random() < (f.perm ? 0.5 : 0.8)) {
      smoke(f.p, 1, 7, 4.5, 0.12, 2);
      emit(f.p, 1, 0xff7a30, 2, 0.6, 2.2, SPARK, { rise: 4 });
    }
  }
  fires = fires.filter((f) => f.t > 0);
}
