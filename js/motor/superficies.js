/* mech-surface.js · Three.js r128 (build UMD, THREE global)
 * Superficies suaves para mechas y naves:
 *   1) smoothNormals(): normales suavizadas con ángulo de pliegue (auto-smooth)
 *   2) makeSurfaceMaps() + hullMaterial(): normal map, roughness/metalness y emisivo procedurales
 *   3) roundedBox / loft / airfoilWing / nozzle: geometría orgánica
 *   4) upgrade(): convierte un modelo hecho con cajas en uno suave, sin reescribirlo
 * Incrustado en el juego: expone window.MechSurface
 */
(function () {
  const T = THREE,
    PI = Math.PI,
    clamp = (v, a, b) => Math.max(a, Math.min(b, v)),
    lerp = (a, b, t) => a + (b - a) * t;
  const rng = (s) => () => {
    s |= 0;
    s = (s + 0x6d2b79f5) | 0;
    let t = Math.imul(s ^ (s >>> 15), 1 | s);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };

  /* ───────── 1. SOMBREADO SUAVE ─────────
   * Promedia las normales de las caras que comparten posición si el ángulo entre ellas es < creaseDeg.
   * Curvas: suaves. Aristas duras reales (> creaseDeg): se conservan nítidas. */
  function smoothNormals(geometry, creaseDeg = 40) {
    const g = geometry.index ? geometry.toNonIndexed() : geometry;
    const p = g.attributes.position.array,
      count = p.length / 3,
      tris = count / 3;
    const fn = new Float32Array(tris * 3),
      a = new T.Vector3(),
      b = new T.Vector3(),
      c = new T.Vector3();
    for (let t = 0; t < tris; t++) {
      // normal de cara ponderada por área
      a.fromArray(p, t * 9);
      b.fromArray(p, t * 9 + 3).sub(a);
      c.fromArray(p, t * 9 + 6).sub(a);
      b.cross(c);
      fn[t * 3] = b.x;
      fn[t * 3 + 1] = b.y;
      fn[t * 3 + 2] = b.z;
    }
    const q = 1e4,
      groups = new Map();
    for (let i = 0; i < count; i++) {
      const k =
        Math.round(p[i * 3] * q) + ',' + Math.round(p[i * 3 + 1] * q) + ',' + Math.round(p[i * 3 + 2] * q);
      let l = groups.get(k);
      if (!l) groups.set(k, (l = []));
      l.push(i);
    }
    const cos = Math.cos((creaseDeg * PI) / 180),
      out = new Float32Array(count * 3),
      fi = new T.Vector3(),
      fj = new T.Vector3(),
      acc = new T.Vector3();
    for (const l of groups.values())
      for (const i of l) {
        fi.fromArray(fn, ((i / 3) | 0) * 3);
        const li = fi.length() || 1;
        acc.set(0, 0, 0);
        for (const j of l) {
          fj.fromArray(fn, ((j / 3) | 0) * 3);
          const lj = fj.length() || 1;
          if (fi.dot(fj) / (li * lj) >= cos) acc.add(fj);
        }
        acc.normalize();
        out[i * 3] = acc.x;
        out[i * 3 + 1] = acc.y;
        out[i * 3 + 2] = acc.z;
      }
    g.setAttribute('normal', new T.BufferAttribute(out, 3));
    return g;
  }

  /* UV por proyección de caja (para mallas sin UV útiles: el normal map necesita UV) */
  function boxUV(geometry, scale = 1) {
    const g = geometry,
      p = g.attributes.position,
      n = g.attributes.normal,
      uv = new Float32Array(p.count * 2);
    for (let i = 0; i < p.count; i++) {
      const ax = Math.abs(n.getX(i)),
        ay = Math.abs(n.getY(i)),
        az = Math.abs(n.getZ(i));
      let u, v;
      if (ax >= ay && ax >= az) {
        u = p.getZ(i);
        v = p.getY(i);
      } else if (ay >= az) {
        u = p.getX(i);
        v = p.getZ(i);
      } else {
        u = p.getX(i);
        v = p.getY(i);
      }
      uv[i * 2] = u * scale;
      uv[i * 2 + 1] = v * scale;
    }
    g.setAttribute('uv', new T.BufferAttribute(uv, 2));
    return g;
  }

  /* ───────── 2. MAPAS DE SUPERFICIE ─────────
   * Genera altura (paneles, remaches, rejillas) → normal map (Sobel), ORM (G=roughness, B=metalness) y máscara emisiva. */
  function makeSurfaceMaps({
    size = 1024,
    seed = 7,
    panels = 5,
    rivets = true,
    vents = 6,
    grooveDepth = 1,
    wear = 0.5,
    renderer = null,
  } = {}) {
    const R = rng(seed),
      W = size,
      h = new Float32Array(W * W),
      rough = new Float32Array(W * W).fill(0.42),
      metal = new Float32Array(W * W).fill(0.15),
      emi = new Uint8ClampedArray(W * W);
    const idx = (x, y) => (((y % W) + W) % W) * W + (((x % W) + W) % W);
    const line = (x0, y0, x1, y1, wdt, d) => {
      const L = Math.hypot(x1 - x0, y1 - y0);
      for (let s = 0; s <= L; s++) {
        const x = x0 + ((x1 - x0) * s) / L,
          y = y0 + ((y1 - y0) * s) / L;
        for (let o = -wdt; o <= wdt; o++) {
          const k = x1 === x0 ? idx(Math.round(x + o), Math.round(y)) : idx(Math.round(x), Math.round(y + o));
          const f = 1 - Math.abs(o) / (wdt + 1);
          h[k] = Math.min(h[k], -d * f);
          rough[k] = 0.7;
          metal[k] = 0.9;
        }
      }
    };
    // paneles recursivos con ranuras
    const rects = [];
    const split = (x, y, w, hh, dpt) => {
      if (dpt >= panels || w < W / 10 || hh < W / 10 || (dpt > 1 && R() < 0.2)) {
        rects.push([x, y, w, hh]);
        return;
      }
      if (w > hh) {
        const s = Math.round(w * (0.3 + R() * 0.4));
        split(x, y, s, hh, dpt + 1);
        split(x + s, y, w - s, hh, dpt + 1);
      } else {
        const s = Math.round(hh * (0.3 + R() * 0.4));
        split(x, y, w, s, dpt + 1);
        split(x, y + s, w, hh - s, dpt + 1);
      }
    };
    split(0, 0, W, W, 0);
    const gw = Math.max(1, Math.round(W / 512)),
      gd = grooveDepth;
    for (const [x, y, w, hh] of rects) {
      const lift = (R() - 0.5) * 0.25; // cada panel con altura propia: relieve escalonado
      for (let j = y + gw * 2; j < y + hh - gw * 2; j++)
        for (let i = x + gw * 2; i < x + w - gw * 2; i++) h[idx(i, j)] += lift;
      line(x, y, x + w, y, gw, gd);
      line(x, y, x, y + hh, gw, gd);
      if (rivets && w > W / 8 && hh > W / 8) {
        const rr = W / 220,
          sp = W / 28;
        for (let i = x + sp / 2; i < x + w; i += sp)
          for (const yy of [y + sp / 2, y + hh - sp / 2]) bump(i, yy, rr);
        for (let j = y + sp * 1.5; j < y + hh - sp; j += sp)
          for (const xx of [x + sp / 2, x + w - sp / 2]) bump(xx, j, rr);
      }
      if (R() < 0.1)
        for (let i = x + w * 0.15; i < x + w * 0.85; i++)
          for (let o = 0; o <= gw; o++) emi[idx(i | 0, ((y + hh * 0.5) | 0) + o)] = 255; // franjas de luz en algunos paneles
    }
    function bump(cx, cy, r) {
      for (let j = -r * 2; j <= r * 2; j++)
        for (let i = -r * 2; i <= r * 2; i++) {
          const d = Math.hypot(i, j) / r;
          if (d < 1.6) {
            const k = idx(Math.round(cx + i), Math.round(cy + j));
            h[k] += 0.35 * Math.max(0, Math.cos(Math.min(d, 1.57)));
            metal[k] = 0.8;
            rough[k] = 0.3;
          }
        }
    }
    // rejillas de ventilación
    for (let v = 0; v < vents; v++) {
      const r = rects[(R() * rects.length) | 0],
        vx = r[0] + r[2] * 0.2,
        vy = r[1] + r[3] * 0.25,
        vw = r[2] * 0.5,
        n = 5 + ((R() * 4) | 0),
        step = Math.max(4, (r[3] * 0.5) / n);
      for (let s = 0; s < n; s++) {
        const y0 = vy + s * step;
        for (let j = 0; j < step * 0.55; j++)
          for (let i = 0; i < vw; i++) {
            const k = idx((vx + i) | 0, (y0 + j) | 0);
            h[k] = -gd * 0.8 * Math.sin((PI * j) / (step * 0.55));
            rough[k] = 0.65;
            metal[k] = 0.7;
          }
      }
    }
    // micro-ruido y desgaste de bordes
    for (let i = 0; i < W * W; i++) {
      h[i] += (R() - 0.5) * 0.015;
      rough[i] = clamp(rough[i] + (R() - 0.5) * 0.06, 0.05, 1);
    }
    if (wear > 0)
      for (let j = 0; j < W; j++)
        for (let i = 0; i < W; i++) {
          const k = j * W + i;
          const e =
            Math.abs(h[idx(i + 2, j)] - h[idx(i - 2, j)]) + Math.abs(h[idx(i, j + 2)] - h[idx(i, j - 2)]);
          if (e > 0.4 && R() < wear) {
            metal[k] = 0.95;
            rough[k] = 0.22;
          }
        }
    // normal map por Sobel (verde hacia arriba, convención OpenGL que usa Three.js)
    const strength = 2.2,
      nc = document.createElement('canvas');
    nc.width = nc.height = W;
    const nx = nc.getContext('2d'),
      nd = nx.createImageData(W, W);
    const oc = document.createElement('canvas');
    oc.width = oc.height = W;
    const ox = oc.getContext('2d'),
      od = ox.createImageData(W, W);
    const ec = document.createElement('canvas');
    ec.width = ec.height = W;
    const ex = ec.getContext('2d'),
      ed = ex.createImageData(W, W);
    for (let y = 0; y < W; y++)
      for (let x = 0; x < W; x++) {
        const H = (i, j) => h[idx(x + i, y + j)];
        const dx = H(1, -1) + 2 * H(1, 0) + H(1, 1) - (H(-1, -1) + 2 * H(-1, 0) + H(-1, 1));
        const dy = H(-1, 1) + 2 * H(0, 1) + H(1, 1) - (H(-1, -1) + 2 * H(0, -1) + H(1, -1));
        let vx = -dx * strength,
          vy = dy * strength,
          vz = 1;
        const l = Math.hypot(vx, vy, vz);
        vx /= l;
        vy /= l;
        vz /= l;
        const o = (y * W + x) * 4,
          k = y * W + x;
        nd.data[o] = (vx * 0.5 + 0.5) * 255;
        nd.data[o + 1] = (vy * 0.5 + 0.5) * 255;
        nd.data[o + 2] = (vz * 0.5 + 0.5) * 255;
        nd.data[o + 3] = 255;
        od.data[o] = 255 * clamp(1 + h[k] * 0.6, 0.3, 1);
        od.data[o + 1] = rough[k] * 255;
        od.data[o + 2] = metal[k] * 255;
        od.data[o + 3] = 255; // R = AO aproximado
        ed.data[o] = ed.data[o + 1] = ed.data[o + 2] = emi[k];
        ed.data[o + 3] = 255;
      }
    nx.putImageData(nd, 0, 0);
    ox.putImageData(od, 0, 0);
    ex.putImageData(ed, 0, 0);
    const tex = (cv, srgb) => {
      const t = new T.CanvasTexture(cv);
      t.wrapS = t.wrapT = T.RepeatWrapping;
      t.generateMipmaps = true;
      t.minFilter = T.LinearMipmapLinearFilter;
      t.anisotropy = renderer ? renderer.capabilities.getMaxAnisotropy() : 8;
      if (srgb) t.encoding = T.sRGBEncoding;
      return t;
    };
    return { normalMap: tex(nc), ormMap: tex(oc), emissiveMap: tex(ec, true) };
  }

  /* Material de casco: PBR + barniz (clearcoat) para pintura sobre metal */
  function hullMaterial(
    maps,
    {
      color = 0xc8d0da,
      roughness = 1,
      metalness = 1,
      normalScale = 0.9,
      repeat = 2,
      clearcoat = 0.55,
      clearcoatRoughness = 0.28,
      envMap = null,
      envMapIntensity = 1,
      emissive = 0x000000,
    } = {},
  ) {
    const rep = (t) => {
      const c = t.clone();
      c.needsUpdate = true;
      c.repeat.set(repeat, repeat);
      return c;
    };
    const nm = rep(maps.normalMap),
      orm = rep(maps.ormMap);
    return new T.MeshPhysicalMaterial({
      color,
      roughness,
      metalness, // multiplican al canal G (roughness) y B (metalness) del ORM
      normalMap: nm,
      normalScale: new T.Vector2(normalScale, normalScale),
      roughnessMap: orm,
      metalnessMap: orm,
      clearcoat,
      clearcoatRoughness,
      clearcoatNormalMap: nm,
      clearcoatNormalScale: new T.Vector2(normalScale * 0.35, normalScale * 0.35),
      envMap,
      envMapIntensity,
      emissive,
      flatShading: false,
    });
  }

  /* ───────── 3. GEOMETRÍA ORGÁNICA ───────── */

  /* Caja con aristas redondeadas y normales correctas (reemplazo directo de BoxGeometry) */
  function roundedBox(w, h, d, r = 0.08, seg = 3) {
    const S = seg * 2 + 1,
      g = new T.BoxGeometry(1, 1, 1, S, S, S),
      p = g.attributes.position,
      nr = g.attributes.normal,
      Hh = [w / 2, h / 2, d / 2];
    r = Math.min(r, ...Hh) * 0.999;
    const v = new T.Vector3(),
      inn = new T.Vector3(),
      n = new T.Vector3();
    for (let i = 0; i < p.count; i++) {
      v.fromBufferAttribute(p, i);
      for (let a = 0; a < 3; a++) {
        const half = Hh[a],
          k = Math.round((v.getComponent(a) + 0.5) * S);
        v.setComponent(a, k <= seg ? -half + r * (k / seg) : half - r * ((S - k) / seg));
      }
      inn.set(
        clamp(v.x, -Hh[0] + r, Hh[0] - r),
        clamp(v.y, -Hh[1] + r, Hh[1] - r),
        clamp(v.z, -Hh[2] + r, Hh[2] - r),
      );
      n.subVectors(v, inn);
      const L = n.length();
      if (L > 1e-7) {
        n.divideScalar(L);
        v.copy(inn).addScaledVector(n, r);
      } else n.fromBufferAttribute(nr, i);
      p.setXYZ(i, v.x, v.y, v.z);
      nr.setXYZ(i, n.x, n.y, n.z);
    }
    // UV en unidades de mundo para que el normal map tenga la misma densidad en piezas de distinto tamaño
    return boxUV(g, 0.5);
  }

  /* Loft: fuselaje / torso / carenado. Sección superelíptica que varía a lo largo de Z.
   * rx(t), ry(t): semiejes en t∈[0,1] (0 = nariz, 1 = cola); yOff(t): curvatura de la línea central; n: 2 = elipse, 3–4 = sección cuadrada suave */
  function loft({
    length = 6,
    seg = 64,
    ring = 40,
    rx = (t) => Math.sin(PI * t) ** 0.6,
    ry = (t) => 0.7 * Math.sin(PI * t) ** 0.6,
    yOff = () => 0,
    n = (t) => 2.6,
  } = {}) {
    const pos = [],
      uv = [],
      ind = [];
    for (let i = 0; i <= seg; i++) {
      const t = i / seg,
        z = -length / 2 + t * length,
        ex = 2 / n(t),
        a0 = rx(t),
        b0 = ry(t),
        yo = yOff(t);
      for (let j = 0; j <= ring; j++) {
        const a = (j / ring) * PI * 2,
          c = Math.cos(a),
          s = Math.sin(a);
        pos.push(a0 * Math.sign(c) * Math.abs(c) ** ex, b0 * Math.sign(s) * Math.abs(s) ** ex + yo, z);
        uv.push((j / ring) * 2, t * length * 0.5);
      }
    }
    for (let i = 0; i < seg; i++)
      for (let j = 0; j < ring; j++) {
        const A = i * (ring + 1) + j,
          B = A + ring + 1;
        ind.push(A, A + 1, B, A + 1, B + 1, B);
      }
    const g = new T.BufferGeometry();
    g.setAttribute('position', new T.Float32BufferAttribute(pos, 3));
    g.setAttribute('uv', new T.Float32BufferAttribute(uv, 2));
    g.setIndex(ind);
    g.computeVertexNormals();
    seamFix(g, seg, ring);
    return g;
  }
  function seamFix(g, seg, ring) {
    const n = g.attributes.normal,
      v = new T.Vector3(),
      w = new T.Vector3();
    for (let i = 0; i <= seg; i++) {
      const a = i * (ring + 1),
        b = a + ring;
      v.fromBufferAttribute(n, a);
      w.fromBufferAttribute(n, b);
      v.add(w).normalize();
      n.setXYZ(a, v.x, v.y, v.z);
      n.setXYZ(b, v.x, v.y, v.z);
    }
  }

  /* Ala con perfil aerodinámico NACA 00xx, flecha, diedro, torsión y punta redondeada.
   * La envergadura crece en +X (espejo con scale.x = -1). */
  function airfoilWing({
    span = 4,
    root = 2.2,
    tip = 0.8,
    thick = 0.12,
    sweep = 1.4,
    dihedral = 0.15,
    twist = -0.05,
    chordPts = 28,
    spanSeg = 24,
    tipRound = 0.12,
  } = {}) {
    const naca = (x) =>
      5 * thick * (0.2969 * Math.sqrt(x) - 0.126 * x - 0.3516 * x * x + 0.2843 * x ** 3 - 0.1036 * x ** 4);
    const prof = [];
    for (let i = 0; i <= chordPts; i++) {
      const x = 0.5 * (1 - Math.cos((PI * i) / chordPts));
      prof.push([x, naca(x)]);
    } // espaciado coseno: más densidad en bordes
    const loop = [
      ...prof
        .slice()
        .reverse()
        .map(([x, y]) => [x, y]),
      ...prof.slice(1).map(([x, y]) => [x, -y]),
    ]; // borde de salida → extradós → ataque → intradós → salida
    const pos = [],
      uv = [],
      ind = [],
      L = loop.length;
    for (let i = 0; i <= spanSeg; i++) {
      const s = i / spanSeg,
        c = lerp(root, tip, s),
        tr = s > 1 - tipRound ? Math.sqrt(Math.max(0, 1 - ((s - (1 - tipRound)) / tipRound) ** 2)) : 1;
      const x = s * span,
        zLE = s * sweep - root * 0.25,
        yB = s * span * dihedral,
        tw = twist * s,
        cc = c * (tr * 0.35 + 0.65 * (tr > 0 ? 1 : 0));
      for (let j = 0; j < L; j++) {
        const [px, py] = loop[j],
          zc = zLE + px * cc,
          yc = py * c * tr;
        pos.push(x, yB + yc * Math.cos(tw) - (zc - zLE) * Math.sin(tw), zc);
        uv.push(px * c * 0.5, x * 0.5);
      }
    }
    for (let i = 0; i < spanSeg; i++)
      for (let j = 0; j < L - 1; j++) {
        const A = i * L + j,
          B = A + L;
        ind.push(A, B, A + 1, A + 1, B, B + 1);
      }
    const g = new T.BufferGeometry();
    g.setAttribute('position', new T.Float32BufferAttribute(pos, 3));
    g.setAttribute('uv', new T.Float32BufferAttribute(uv, 2));
    g.setIndex(ind);
    g.computeVertexNormals();
    return g;
  }

  /* Tobera tipo campana (exterior + interior con labio), eje -Z → +Z (el chorro sale por +Z) */
  function nozzle({ length = 1.4, rIn = 0.32, rOut = 0.5, lip = 0.05, seg = 40 } = {}) {
    const pts = [];
    const N = 14;
    for (let i = 0; i <= N; i++) {
      const t = i / N;
      pts.push(new T.Vector2(lerp(rIn * 1.15, rOut, t ** 1.6), t * length));
    } // exterior
    pts.push(new T.Vector2(rOut - lip, length)); // labio
    for (let i = N; i >= 0; i--) {
      const t = i / N;
      pts.push(new T.Vector2(lerp(rIn, rOut - lip * 1.5, t ** 1.8), t * length - (t === 0 ? 0 : 0.02)));
    } // interior
    const g = new T.LatheGeometry(pts, seg);
    g.rotateX(PI / 2);
    return g;
  }

  /* ───────── 4. CONVERSIÓN DE MODELOS EXISTENTES ─────────
   * Recorre un objeto y: cajas → roundedBox; extrusiones/cilindros/conos → normales con pliegue; asigna UV si faltan. */
  const GCACHE = new Map(); // las piezas repetidas (enemigos, armas) reutilizan la geometría ya convertida
  function upgrade(
    root,
    { radius = 0.12, minRadius = 0.015, crease = 38, seg = 3, uvAll = false, materialFor = null } = {},
  ) {
    root.traverse((o) => {
      if (!o.isMesh || !o.geometry || o.geometry.userData.msDone) return;
      const g = o.geometry,
        P = g.parameters || {},
        t = g.type;
      const key =
        t !== 'ExtrudeGeometry' &&
        (t === 'BoxGeometry' || t === 'CylinderGeometry' || t === 'ConeGeometry' || t === 'LatheGeometry')
          ? t + JSON.stringify(P) + radius + crease + seg
          : null;
      let ng = key && GCACHE.get(key);
      if (!ng) {
        if (t === 'BoxGeometry')
          ng = roundedBox(
            P.width,
            P.height,
            P.depth,
            Math.max(minRadius, Math.min(P.width, P.height, P.depth) * radius),
            seg,
          );
        else if (
          t === 'ExtrudeGeometry' ||
          t === 'CylinderGeometry' ||
          t === 'ConeGeometry' ||
          t === 'LatheGeometry'
        ) {
          ng = smoothNormals(g, crease);
          if (uvAll || !ng.attributes.uv) boxUV(ng, 0.5);
        }
        if (ng) {
          ng.userData.msDone = true;
          if (key) GCACHE.set(key, ng);
        }
      }
      if (ng && ng !== g) {
        o.geometry = ng;
        if (!key) g.dispose();
      }
      const m = o.material;
      if (m && !Array.isArray(m)) {
        m.flatShading = false;
        m.needsUpdate = true;
        if (materialFor) {
          const nm = materialFor(m, o);
          if (nm) o.material = nm;
        }
      }
    });
    return root;
  }

  /* Entorno para reflejos (PBR sin envMap se ve plano y oscuro en las piezas metálicas).
   * Equirectangular generado en canvas → PMREM. sunDir en coordenadas del cielo (u: 0–1 horizontal, v: 0–1 vertical). */
  function makeEnvironment(
    renderer,
    {
      top = '#05070e',
      horizon = '#3d4d70',
      ground = '#0b0d14',
      sun = 'rgba(255,175,115,1)',
      sunU = 0.8,
      sunV = 0.47,
      lights = 300,
    } = {},
  ) {
    const W = 1024,
      H = 512,
      cv = document.createElement('canvas');
    cv.width = W;
    cv.height = H;
    const g = cv.getContext('2d');
    const gr = g.createLinearGradient(0, 0, 0, H);
    gr.addColorStop(0, top);
    gr.addColorStop(0.47, horizon);
    gr.addColorStop(0.52, ground);
    gr.addColorStop(1, ground);
    g.fillStyle = gr;
    g.fillRect(0, 0, W, H);
    const sg = g.createRadialGradient(W * sunU, H * sunV, 0, W * sunU, H * sunV, 220);
    sg.addColorStop(0, sun);
    sg.addColorStop(1, 'rgba(0,0,0,0)');
    g.fillStyle = sg;
    g.fillRect(0, 0, W, H);
    g.fillStyle = 'rgba(200,220,255,.9)';
    g.fillRect(0, H * 0.12, W, H * 0.05); // banda de luz cenital: da el brillo lineal en superficies curvas
    for (let i = 0; i < lights; i++) {
      g.fillStyle = Math.random() < 0.6 ? 'rgba(255,210,140,.8)' : 'rgba(127,227,255,.7)';
      g.fillRect(Math.random() * W, H * (0.52 + Math.random() * 0.06), 2, 2);
    }
    const t = new T.CanvasTexture(cv);
    t.mapping = T.EquirectangularReflectionMapping;
    t.encoding = T.sRGBEncoding;
    const pm = new T.PMREMGenerator(renderer),
      env = pm.fromEquirectangular(t).texture;
    pm.dispose();
    t.dispose();
    return env;
  }

  /* Ajustes de renderer recomendados */
  function configureRenderer(renderer, { ownToneMapping = false } = {}) {
    renderer.physicallyCorrectLights = true;
    renderer.outputEncoding = T.sRGBEncoding;
    renderer.toneMapping = ownToneMapping ? T.NoToneMapping : T.ACESFilmicToneMapping; // si tu post-proceso ya hace ACES, usa ownToneMapping:true
    renderer.toneMappingExposure = 1.0;
    renderer.shadowMap.enabled = true;
    renderer.shadowMap.type = T.PCFSoftShadowMap;
  }

  window.MechSurface = {
    smoothNormals,
    boxUV,
    makeSurfaceMaps,
    hullMaterial,
    roundedBox,
    loft,
    airfoilWing,
    nozzle,
    upgrade,
    makeEnvironment,
    configureRenderer,
  };
})();
