/**
 * Materiales, texturas procedurales, calcomanías, borde Fresnel y helpers de geometría compartidos por todos los pilotos.
 * Script clásico: comparte el ámbito global con los demás archivos de js/ (ver README).
 */
// ---------- el GV-3 (diseño original del Escuadrón Gaviota) ----------
// texturas procedurales: paneles grabados, calcomanías propias y reflejo del cielo
const panelTex = new THREE.CanvasTexture(
  canvasTex(512, 512, (g, w) => {
    g.fillStyle = '#ffffff';
    g.fillRect(0, 0, w, w);
    for (let i = 0; i < 9000; i++) {
      const v = (222 + Math.random() * 33) | 0;
      g.fillStyle = `rgb(${v},${v},${v})`;
      g.fillRect(Math.random() * w, Math.random() * w, 2, 2);
    }
    const rect = (x, y, ww, hh) => {
      g.strokeStyle = 'rgba(38,44,56,.8)';
      g.lineWidth = 2;
      g.strokeRect(x, y, ww, hh);
      g.fillStyle = 'rgba(56,62,74,.85)';
      for (const [px, py] of [
        [x + 7, y + 7],
        [x + ww - 7, y + 7],
        [x + 7, y + hh - 7],
        [x + ww - 7, y + hh - 7],
      ]) {
        g.beginPath();
        g.arc(px, py, 2.2, 0, 6.283);
        g.fill();
      }
    };
    const split = (x, y, ww, hh, d) => {
      if (d > 3 || ww < 80 || hh < 80 || Math.random() < 0.16) {
        rect(x + 1, y + 1, ww - 2, hh - 2);
        return;
      }
      if (ww > hh) {
        const s = ww * (0.3 + Math.random() * 0.4);
        split(x, y, s, hh, d + 1);
        split(x + s, y, ww - s, hh, d + 1);
      } else {
        const s = hh * (0.3 + Math.random() * 0.4);
        split(x, y, ww, s, d + 1);
        split(x, y + s, ww, hh - s, d + 1);
      }
    };
    split(0, 0, w, w, 0);
    for (let i = 0; i < 60; i++) {
      g.strokeStyle = `rgba(80,86,98,${Math.random() * 0.3})`;
      g.lineWidth = 1;
      g.beginPath();
      const x = Math.random() * w,
        y = Math.random() * w;
      g.moveTo(x, y);
      g.lineTo(x + (Math.random() - 0.5) * 34, y + (Math.random() - 0.5) * 8);
      g.stroke();
    }
  }),
);
panelTex.wrapS = panelTex.wrapT = THREE.RepeatWrapping;
panelTex.repeat.set(0.6, 0.6);
panelTex.anisotropy = renderer.capabilities.getMaxAnisotropy();
let envTex = null;
try {
  const et = new THREE.CanvasTexture(
    canvasTex(512, 256, (g, w, h) => {
      const gr = g.createLinearGradient(0, 0, 0, h);
      gr.addColorStop(0, '#04060d');
      gr.addColorStop(0.4, '#1b2744');
      gr.addColorStop(0.49, '#3d4d70');
      gr.addColorStop(0.52, '#161a26');
      gr.addColorStop(1, '#07090f');
      g.fillStyle = gr;
      g.fillRect(0, 0, w, h);
      const sg = g.createRadialGradient(w * 0.8, h * 0.47, 0, w * 0.8, h * 0.47, 120);
      sg.addColorStop(0, 'rgba(255,170,110,.95)');
      sg.addColorStop(1, 'rgba(255,120,60,0)');
      g.fillStyle = sg;
      g.fillRect(0, 0, w, h);
      for (let i = 0; i < 320; i++) {
        g.fillStyle = Math.random() < 0.6 ? 'rgba(255,210,140,.75)' : 'rgba(127,227,255,.65)';
        g.fillRect(Math.random() * w, h * 0.52 + Math.random() * h * 0.08, 1.5, 1.5);
      }
    }),
  );
  et.mapping = THREE.EquirectangularReflectionMapping;
  const pm = new THREE.PMREMGenerator(renderer);
  envTex = pm.fromEquirectangular(et).texture;
  pm.dispose();
  et.dispose();
} catch (e) {
  envTex = null;
}
function decalTex(w, h, draw) {
  const t = new THREE.CanvasTexture(
    canvasTex(w, h, (g) => {
      g.clearRect(0, 0, w, h);
      draw(g, w, h);
    }),
  );
  t.anisotropy = 4;
  return t;
}
const DEC = {
  gv: decalTex(256, 128, (g, w, h) => {
    g.font = 'bold 84px "Arial Narrow",Arial,sans-serif';
    g.fillStyle = '#1b2640';
    g.textBaseline = 'middle';
    g.fillText('GV-3', 12, h / 2 + 4);
    g.fillStyle = '#ff8a3d';
    g.fillRect(208, 24, 34, 80);
  }),
  n07: decalTex(256, 128, (g, w, h) => {
    g.font = 'bold 108px "Arial Narrow",Arial,sans-serif';
    g.fillStyle = '#1b2640';
    g.textAlign = 'center';
    g.textBaseline = 'middle';
    g.fillText('07', w / 2, h / 2 + 6);
  }),
  haz: decalTex(256, 64, (g, w, h) => {
    g.fillStyle = '#ff8a3d';
    g.fillRect(0, 0, w, h);
    g.fillStyle = '#1b2640';
    for (let x = -h; x < w; x += 36) {
      g.beginPath();
      g.moveTo(x, h);
      g.lineTo(x + 18, h);
      g.lineTo(x + 18 + h, 0);
      g.lineTo(x + h, 0);
      g.closePath();
      g.fill();
    }
  }),
  warn: decalTex(256, 64, (g) => {
    g.font = 'bold 28px Arial';
    g.fillStyle = '#1b2640';
    g.fillText('NO PISAR · GV-3', 8, 36);
    g.fillRect(8, 46, 214, 4);
  }),
};
const decalMats = new Map();
function decal(tex, w, h) {
  if (!decalMats.has(tex))
    decalMats.set(
      tex,
      new THREE.MeshStandardMaterial({
        map: tex,
        transparent: true,
        depthWrite: false,
        polygonOffset: true,
        polygonOffsetFactor: -2,
        roughness: 0.5,
        metalness: 0.2,
      }),
    );
  return new THREE.Mesh(new THREE.PlaneGeometry(w, h), decalMats.get(tex));
}
const mat = (color, metal, rough, extra = {}) =>
  new THREE.MeshStandardMaterial(
    Object.assign(
      {
        color,
        metalness: metal,
        roughness: rough,
        map: panelTex,
        bumpMap: panelTex,
        bumpScale: 0.018,
        envMap: envTex,
        envMapIntensity: 0.8,
      },
      extra,
    ),
  );
const M = {
  armor: mat(0xa9bcdc, 0.35, 0.36),
  steel: mat(0x5a73a0, 0.55, 0.34),
  dark: mat(0x2e3b56, 0.5, 0.45),
  joint: new THREE.MeshStandardMaterial({
    color: 0x1c2436,
    metalness: 0.65,
    roughness: 0.45,
    envMap: envTex,
    envMapIntensity: 0.6,
  }),
  chrome: new THREE.MeshStandardMaterial({
    color: 0xaab4c4,
    metalness: 0.95,
    roughness: 0.16,
    envMap: envTex,
    envMapIntensity: 1.1,
  }),
  orange: mat(0xff8a3d, 0.3, 0.35, { emissive: 0x5a2208 }),
  glass: new THREE.MeshStandardMaterial({
    color: 0x7fe3ff,
    emissive: 0x1a7f9f,
    metalness: 0.6,
    roughness: 0.04,
    envMap: envTex,
    envMapIntensity: 1.3,
  }),
  eye: new THREE.MeshBasicMaterial({ color: 0x9ff0ff }),
  glow: new THREE.MeshBasicMaterial({ color: 0xc8743a }),
  core: new THREE.MeshBasicMaterial({ color: 0x7fe3ff }),
  blade: new THREE.MeshBasicMaterial({
    color: 0xaef6ff,
    transparent: true,
    opacity: 0.9,
    blending: THREE.AdditiveBlending,
    depthWrite: false,
  }),
  flame: new THREE.MeshBasicMaterial({
    color: 0xff9a50,
    transparent: true,
    opacity: 0.85,
    blending: THREE.AdditiveBlending,
    depthWrite: false,
  }),
  navR: new THREE.MeshBasicMaterial({ color: 0xff3344 }),
  navG: new THREE.MeshBasicMaterial({ color: 0x33ff88 }),
};
// geometría biselada: los cantos atrapan la luz y dejan de verse como cajas
function bevelGeo(w, h, d, b = 0.06) {
  b = Math.min(b, w / 4, h / 4, d / 4);
  const s = new THREE.Shape(),
    x = w / 2 - b,
    y = h / 2 - b;
  s.moveTo(-x, -y);
  s.lineTo(x, -y);
  s.lineTo(x, y);
  s.lineTo(-x, y);
  s.closePath();
  const g = new THREE.ExtrudeGeometry(s, {
    depth: Math.max(0.001, d - 2 * b),
    bevelEnabled: true,
    bevelThickness: b,
    bevelSize: b,
    bevelSegments: 1,
    curveSegments: 1,
  });
  g.translate(0, 0, -(d - 2 * b) / 2);
  return g;
}
function slabGeo(pts, t, b = 0.04) {
  const s = new THREE.Shape();
  pts.forEach(([x, y], i) => (i ? s.lineTo(x, y) : s.moveTo(x, y)));
  s.closePath();
  const g = new THREE.ExtrudeGeometry(s, {
    depth: Math.max(0.001, t - 2 * b),
    bevelEnabled: true,
    bevelThickness: b,
    bevelSize: b,
    bevelSegments: 1,
  });
  g.translate(0, 0, -(t - 2 * b) / 2);
  return g;
}
const MS = window.MechSurface;
// piezas de blindaje: cajas con aristas redondeadas y normales suaves (antes, extrusiones biseladas)
const bbox = (w, h, d, m, b) => {
  const g = MS.roundedBox(w, h, d, Math.max(0.035, (b || 0.06) * 1.8), 2);
  g.userData.msDone = true;
  return new THREE.Mesh(g, m);
};
function addRim(m, col, k) {
  m.onBeforeCompile = (sh) => {
    sh.uniforms.rimCol = { value: new THREE.Color(col) };
    sh.uniforms.rimK = { value: k };
    sh.fragmentShader =
      'uniform vec3 rimCol;uniform float rimK;\n' +
      sh.fragmentShader.replace(
        '#include <output_fragment>',
        '{vec3 vdir=normalize(vViewPosition);float fr=pow(1.0-clamp(dot(normal,vdir),0.0,1.0),3.0);outgoingLight+=rimCol*fr*rimK;}\n#include <output_fragment>',
      );
  };
  m.customProgramCacheKey = () => 'rim' + k;
}
for (const k of ['armor', 'steel', 'dark', 'joint', 'chrome', 'orange'])
  addRim(M[k], 0x8fc8ff, k === 'chrome' ? 0.45 : 0.32);
// pipeline de superficie: normal map de paneles, remaches y rejillas + rugosidad/metalicidad + barniz
const SURF = MS.makeSurfaceMaps({ size: TOUCH ? 512 : 1024, seed: 7, renderer });
const HULL = new Map();
function hullFor(m) {
  if (
    !m ||
    !m.isMeshStandardMaterial ||
    m.isMeshPhysicalMaterial ||
    m.transparent ||
    m === M.chrome ||
    m === M.glass ||
    m.userData.noHull
  )
    return null;
  let h = HULL.get(m);
  if (!h) {
    const lum = m.color.r * 0.3 + m.color.g * 0.59 + m.color.b * 0.11,
      light = lum > 0.45;
    h = MS.hullMaterial(SURF, {
      color: m.color.getHex(),
      emissive: m.emissive.getHex(),
      roughness: clamp(m.roughness / 0.42, 0.6, 1.5) * (light ? 1.15 : 1),
      metalness: 1,
      clearcoat: TOUCH ? 0 : light ? 0.3 : 0.5,
      clearcoatRoughness: 0.35,
      envMap: envTex,
      envMapIntensity: light ? 0.6 : 0.9,
      repeat: 0.8,
      normalScale: 0.85,
    });
    addRim(h, 0x8fc8ff, 0.22);
    HULL.set(m, h);
  }
  return h;
}
const UPG = { radius: 0.15, crease: 38, seg: 2, uvAll: true, materialFor: hullFor };
const box = (w, h, d, m) => new THREE.Mesh(new THREE.BoxGeometry(w, h, d), m);
const cyl = (r1, r2, h, m, seg = 14) => new THREE.Mesh(new THREE.CylinderGeometry(r1, r2, h, seg), m);
const at = (o, x, y, z, rx = 0, ry = 0, rz = 0) => {
  o.position.set(x, y, z);
  o.rotation.set(rx, ry, rz);
  return o;
};
const mech = new THREE.Group();
mech.rotation.order = 'YXZ';
scene.add(mech);
const PARTS = [],
  DMAX = 0.3;
const norm = (q) => ({ p: q.p || [0, 0, 0], r: q.r || [0, 0, 0], s: q.s ?? 1 });
