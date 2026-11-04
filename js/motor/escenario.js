/**
 * Terreno, cielo, luces, ciudad, edificios y fuegos.
 * Script clásico: comparte el ámbito global con los demás archivos de js/ (ver README).
 */
// ---------- terreno ----------
function hash(x, z) {
  const s = Math.sin(x * 127.1 + z * 311.7) * 43758.5453;
  return s - Math.floor(s);
}
function vnoise(x, z) {
  const xi = Math.floor(x),
    zi = Math.floor(z),
    xf = x - xi,
    zf = z - zi,
    u = xf * xf * (3 - 2 * xf),
    v = zf * zf * (3 - 2 * zf);
  return lerp(lerp(hash(xi, zi), hash(xi + 1, zi), u), lerp(hash(xi, zi + 1), hash(xi + 1, zi + 1), u), v);
}
function ridged(x, z) {
  let s = 0,
    a = 0.55,
    f = 1;
  for (let i = 0; i < 5; i++) {
    s += a * (1 - Math.abs(vnoise(x * f, z * f) * 2 - 1));
    f *= 2.03;
    a *= 0.5;
  }
  return s;
}
function H(x, z) {
  const d = Math.max(Math.abs(x), Math.abs(z)),
    m = ss(510, 800, d);
  if (m <= 0) return 0;
  return m * (25 + Math.pow(ridged(x * 0.0032 + 11, z * 0.0032 + 5), 2.2) * 260);
}

// ---------- cielo ----------
const sunDir = V(-0.42, 0.12, -0.9).normalize();
const skyMat = new THREE.ShaderMaterial({
  side: THREE.BackSide,
  depthWrite: false,
  fog: false,
  uniforms: {
    top: { value: new THREE.Color(0x03050c) },
    hor: { value: new THREE.Color(0x24304f) },
    glow: { value: new THREE.Color(0xff7a3a) },
    sunDir: { value: sunDir },
  },
  vertexShader:
    'varying vec3 vD;void main(){vD=position;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}',
  fragmentShader:
    'uniform vec3 top,hor,glow,sunDir;varying vec3 vD;void main(){vec3 d=normalize(vD);float h=clamp(d.y,0.,1.);vec3 c=mix(hor,top,pow(h,.45));float s=max(dot(d,sunDir),0.);c+=glow*(pow(s,4.)*.45+pow(s,120.)*1.4)*(1.-h*.6);if(d.y<0.)c=hor*.8;gl_FragColor=vec4(c,1.);}',
});
const sky = new THREE.Mesh(new THREE.SphereGeometry(3600, 32, 16), skyMat);
sky.renderOrder = -1;
scene.add(sky);
scene.add(new THREE.HemisphereLight(0x8fb4ff, 0x1a1410, 0.5));
const sun = new THREE.DirectionalLight(0xffb98a, 1.25);
scene.add(sun);
scene.add(sun.target);
if (!TOUCH) {
  sun.castShadow = true;
  sun.shadow.mapSize.set(2048, 2048);
  const sc = sun.shadow.camera;
  sc.left = -80;
  sc.right = 80;
  sc.top = 80;
  sc.bottom = -80;
  sc.near = 1;
  sc.far = 500;
  sun.shadow.bias = -0.0006;
  sun.shadow.normalBias = 0.02;
}
const flash = new THREE.PointLight(0xffa060, 0, 100, 2);
scene.add(flash);
const muzzleLight = new THREE.PointLight(0xffe0a0, 0, 22, 2);
scene.add(muzzleLight);

function canvasTex(w, h, draw) {
  const c = document.createElement('canvas');
  c.width = w;
  c.height = h;
  draw(c.getContext('2d'), w, h);
  return c;
}
const grain = canvasTex(256, 256, (g, w) => {
  const id = g.createImageData(w, w);
  for (let i = 0; i < w * w; i++) {
    const v = 150 + Math.random() * 105;
    id.data[i * 4] = v;
    id.data[i * 4 + 1] = v;
    id.data[i * 4 + 2] = v;
    id.data[i * 4 + 3] = 255;
  }
  g.putImageData(id, 0, 0);
});
{
  const geo = new THREE.PlaneGeometry(3400, 3400, 220, 220);
  geo.rotateX(-PI / 2);
  const pos = geo.attributes.position,
    col = new Float32Array(pos.count * 3),
    c = new THREE.Color();
  for (let i = 0; i < pos.count; i++) {
    const x = pos.getX(i),
      z = pos.getZ(i);
    pos.setY(i, H(x, z));
  }
  geo.computeVertexNormals();
  const nrm = geo.attributes.normal;
  for (let i = 0; i < pos.count; i++) {
    const y = pos.getY(i),
      slope = 1 - nrm.getY(i);
    c.set(0x2a2a2e)
      .lerp(new THREE.Color(0x4a4038), clamp(y / 160, 0, 1))
      .lerp(new THREE.Color(0x1b1d24), clamp(slope * 2.2, 0, 1));
    if (y > 190) c.lerp(new THREE.Color(0x8a90a0), clamp((y - 190) / 60, 0, 1) * 0.7);
    col[i * 3] = c.r;
    col[i * 3 + 1] = c.g;
    col[i * 3 + 2] = c.b;
  }
  geo.setAttribute('color', new THREE.BufferAttribute(col, 3));
  const gt = new THREE.CanvasTexture(grain);
  gt.wrapS = gt.wrapT = THREE.RepeatWrapping;
  gt.repeat.set(120, 120);
  const terr = new THREE.Mesh(
    geo,
    new THREE.MeshStandardMaterial({ vertexColors: true, map: gt, roughness: 0.95, metalness: 0 }),
  );
  terr.receiveShadow = true;
  scene.add(terr);
}
// calles de la ciudad
{
  const base = canvasTex(512, 512, (g, w) => {
    g.fillStyle = '#151b28';
    g.fillRect(0, 0, w, w);
    for (let i = 0; i < 6000; i++) {
      g.fillStyle = `rgba(${Math.random() < 0.5 ? '0,0,0' : '200,210,230'},${Math.random() * 0.08})`;
      g.fillRect(Math.random() * w, Math.random() * w, 2 + Math.random() * 3, 2);
    }
    for (let i = 0; i < 14; i++) {
      g.strokeStyle = 'rgba(0,0,0,.35)';
      g.lineWidth = 1;
      g.beginPath();
      let x = Math.random() * w,
        y = Math.random() * w;
      g.moveTo(x, y);
      for (let k = 0; k < 6; k++) {
        x += (Math.random() - 0.5) * 60;
        y += (Math.random() - 0.5) * 60;
        g.lineTo(x, y);
      }
      g.stroke();
    }
    g.fillStyle = '#0d121c';
    g.fillRect(0, 0, w, 44);
    g.fillRect(0, 0, 44, w);
    g.fillStyle = '#1d2433';
    for (let x = 64; x < w; x += 56) for (let y = 64; y < w; y += 56) g.fillRect(x, y, 44, 44);
  });
  const glow = canvasTex(512, 512, (g, w) => {
    g.fillStyle = '#000';
    g.fillRect(0, 0, w, w);
    g.strokeStyle = '#b0682c';
    g.lineWidth = 2;
    g.setLineDash([22, 18]);
    g.beginPath();
    g.moveTo(0, 22);
    g.lineTo(w, 22);
    g.moveTo(22, 0);
    g.lineTo(22, w);
    g.stroke();
  });
  const t1 = new THREE.CanvasTexture(base),
    t2 = new THREE.CanvasTexture(glow);
  for (const t of [t1, t2]) {
    t.wrapS = t.wrapT = THREE.RepeatWrapping;
    t.repeat.set(12, 12);
    t.anisotropy = renderer.capabilities.getMaxAnisotropy();
  }
  const city = new THREE.Mesh(
    new THREE.PlaneGeometry(1000, 1000),
    new THREE.MeshStandardMaterial({
      map: t1,
      emissiveMap: t2,
      emissive: 0xffffff,
      emissiveIntensity: 0.5,
      roughness: 0.85,
      metalness: 0.1,
    }),
  );
  city.rotation.x = -PI / 2;
  city.position.y = 0.04;
  city.receiveShadow = true;
  scene.add(city);
}
// planeta y estrellas
const planet = new THREE.Mesh(
  new THREE.SphereGeometry(300, 64, 32),
  new THREE.MeshStandardMaterial({ color: 0x2e4473, emissive: 0x0a1228, roughness: 0.85, fog: false }),
);
planet.position.set(-1100, 520, -2200);
scene.add(planet);
const ring = new THREE.Mesh(
  new THREE.RingGeometry(370, 500, 128),
  new THREE.MeshBasicMaterial({
    color: 0xff8a3d,
    transparent: true,
    opacity: 0.2,
    side: THREE.DoubleSide,
    fog: false,
  }),
);
ring.position.copy(planet.position);
ring.rotation.set(1.2, 0.3, 0.2);
scene.add(ring);
let stars;
{
  const n = 2000,
    a = new Float32Array(n * 3);
  for (let i = 0; i < n; i++) {
    const u = 0.08 + Math.random() * 0.92,
      t = Math.random() * PI * 2,
      r = 3000,
      s = Math.sqrt(1 - u * u);
    a[i * 3] = r * s * Math.cos(t);
    a[i * 3 + 1] = r * u;
    a[i * 3 + 2] = r * s * Math.sin(t);
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.BufferAttribute(a, 3));
  stars = new THREE.Points(
    g,
    new THREE.PointsMaterial({ color: 0xd7e0f5, size: 1.5, sizeAttenuation: false, fog: false }),
  );
  scene.add(stars);
}

// edificios: unos intactos, otros en ruinas
const winCanvases = [0, 1, 2, 3].map(() =>
  canvasTex(128, 256, (g, w, h) => {
    g.fillStyle = '#000';
    g.fillRect(0, 0, w, h);
    for (let y = 6; y < h; y += 16)
      for (let x = 6; x < w; x += 14) {
        const r = Math.random();
        if (r < 0.26) {
          g.fillStyle = r < 0.04 ? '#7fe3ff' : r < 0.07 ? '#ff9a5a' : '#ffd58a';
          g.globalAlpha = 0.4 + Math.random() * 0.6;
          g.fillRect(x, y, 8, 9);
        }
      }
    g.globalAlpha = 1;
  }),
);
const facade = canvasTex(128, 128, (g, w) => {
  g.fillStyle = '#252f45';
  g.fillRect(0, 0, w, w);
  for (let i = 0; i < 1500; i++) {
    g.fillStyle = `rgba(0,0,0,${Math.random() * 0.12})`;
    g.fillRect(Math.random() * w, Math.random() * w, 3, 3);
  }
  g.fillStyle = '#1a2236';
  for (let y = 0; y < w; y += 16) g.fillRect(0, y, w, 2);
  for (let x = 0; x < w; x += 14) g.fillRect(x, 0, 1, w);
  for (let i = 0; i < 6; i++) {
    const gr = g.createLinearGradient(0, 0, 0, w);
    gr.addColorStop(0, 'rgba(0,0,0,0)');
    gr.addColorStop(1, 'rgba(0,0,0,.25)');
    g.fillStyle = gr;
    g.fillRect(Math.random() * w, 0, 4 + Math.random() * 6, w);
  }
});
const facadeTex = new THREE.CanvasTexture(facade);
facadeTex.wrapS = facadeTex.wrapT = THREE.RepeatWrapping;
const roofMat = new THREE.MeshStandardMaterial({ color: 0x1a2133, roughness: 0.9 });
const rubbleMat = new THREE.MeshStandardMaterial({ color: 0x2d3344, roughness: 0.95, flatShading: true });
const beacons = [],
  buildings = [];
let fires = [];
for (let i = 0; i < 90; i++) {
  const ruin = Math.random() < 0.3;
  const w = 8 + Math.random() * 18,
    d = 8 + Math.random() * 18,
    h = ruin ? 6 + Math.random() * 22 : 10 + Math.random() * Math.random() * 85;
  let x, z;
  do {
    x = (Math.random() * 2 - 1) * 470;
    z = (Math.random() * 2 - 1) * 470;
  } while (Math.hypot(x, z - 120) < 60);
  const em = new THREE.CanvasTexture(winCanvases[i % 4]);
  em.wrapS = em.wrapT = THREE.RepeatWrapping;
  em.repeat.set(Math.max(1, Math.round(w / 9)), Math.max(1, Math.round(h / 16)));
  const ft = facadeTex.clone();
  ft.needsUpdate = true;
  ft.repeat.set(Math.max(1, Math.round(w / 10)), Math.max(1, Math.round(h / 10)));
  const side = new THREE.MeshStandardMaterial({
    map: ft,
    emissive: 0xffffff,
    emissiveMap: em,
    emissiveIntensity: ruin ? 0.25 : 0.85,
    roughness: 0.7,
    metalness: 0.15,
  });
  const b = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), [side, side, roofMat, roofMat, side, side]);
  b.position.set(x, h / 2, z);
  b.castShadow = b.receiveShadow = true;
  scene.add(b);
  if (ruin) {
    const slab = new THREE.Mesh(new THREE.BoxGeometry(w * 0.9, 1.2, d * 0.7), rubbleMat);
    slab.position.set(x + (Math.random() - 0.5) * 3, h + 1.5, z);
    slab.rotation.set((Math.random() - 0.5) * 0.6, Math.random(), (Math.random() - 0.5) * 0.6);
    slab.castShadow = true;
    scene.add(slab);
    for (let k = 0; k < 10; k++) {
      const s = 1 + Math.random() * 3.5;
      const r = new THREE.Mesh(new THREE.BoxGeometry(s, s * 0.6, s * 1.2), rubbleMat);
      const a = Math.random() * PI * 2,
        rr = w / 2 + 2 + Math.random() * 7;
      r.position.set(x + Math.cos(a) * rr, s * 0.25, z + Math.sin(a) * rr);
      r.rotation.set(Math.random(), Math.random(), Math.random());
      r.castShadow = r.receiveShadow = true;
      scene.add(r);
    }
    if (Math.random() < 0.5) fires.push({ p: V(x, h + 1, z), perm: true, t: 1e9 });
  } else {
    const trim = new THREE.Mesh(
      new THREE.BoxGeometry(w + 0.5, 0.45, d + 0.5),
      new THREE.MeshBasicMaterial({ color: i % 6 === 0 ? 0xd06a2a : 0x2f8fae }),
    );
    trim.position.set(x, h, z);
    scene.add(trim);
    if (h > 50) {
      const bl = new THREE.Mesh(
        new THREE.SphereGeometry(0.6, 8, 6),
        new THREE.MeshBasicMaterial({ color: 0xff3344 }),
      );
      bl.position.set(x, h + 1.5, z);
      scene.add(bl);
      beacons.push(bl);
    }
  }
  buildings.push({ x, z, w, d, h: h + (ruin ? 1 : 0) });
}
