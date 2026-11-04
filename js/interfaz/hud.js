/**
 * HUD de cabina (DOM + SVG): mira, blindaje, radar, tarjetas de arma.
 * Script clásico: comparte el ámbito global con los demás archivos de js/ (ver README).
 */
// ---------- HUD de cabina ----------
const $ = (id) => document.getElementById(id);
const RM = matchMedia('(prefers-reduced-motion: reduce)').matches;
const NAMES = {
  drone: 'DRON',
  walker: 'CAMINANTE',
  cruiser: 'CRUCERO',
  pod: 'MÓDULO DE ARMAS',
  boss: 'NÚCLEO',
};
let bannerT = 0;
function banner(t, red, dur = 2) {
  const b = $('banner');
  b.textContent = t;
  b.classList.toggle('red', !!red);
  b.classList.add('show');
  bannerT = dur;
}
function updModes() {}
const HUD = (() => {
  const NS = 'http://www.w3.org/2000/svg';
  const mk = (tag, attrs = {}, parent) => {
    const e = document.createElementNS(NS, tag);
    for (const k in attrs) e.setAttribute(k, attrs[k]);
    if (parent) parent.appendChild(e);
    return e;
  };
  const P2 = (r, deg) => {
    const a = (deg * PI) / 180;
    return [Math.cos(a) * r, Math.sin(a) * r];
  };
  const arc = (r, a0, a1) => {
    const [x0, y0] = P2(r, a0),
      [x1, y1] = P2(r, a1);
    return `M${x0.toFixed(2)} ${y0.toFixed(2)}A${r} ${r} 0 ${Math.abs(a1 - a0) > 180 ? 1 : 0} ${a1 > a0 ? 1 : 0} ${x1.toFixed(2)} ${y1.toFixed(2)}`;
  };
  const hexD = (r) => {
    let d = '';
    for (let k = 0; k < 6; k++) {
      const [x, y] = P2(r, -90 + k * 60);
      d += (k ? 'L' : 'M') + x.toFixed(2) + ' ' + y.toFixed(2);
    }
    return d + 'Z';
  };
  const setT = (el, v) => {
    if (el._t !== v) {
      el._t = v;
      el.textContent = v;
    }
  };
  const setH = (el, v) => {
    if (el._h !== v) {
      el._h = v;
      el.innerHTML = v;
    }
  };
  const setV = (el, k, v) => {
    const key = '_v' + k;
    if (el[key] !== v) {
      el[key] = v;
      el.style.setProperty(k, v);
    }
  };
  const setC = (el, c, on) => {
    const key = '_c' + c;
    if (el[key] !== on) {
      el[key] = on;
      el.classList.toggle(c, on);
    }
  };
  const setA = (el, a, v) => {
    const key = '_a' + a;
    if (el[key] !== v) {
      el[key] = v;
      el.setAttribute(a, v);
    }
  };
  const show = (el, on) => {
    if (el._s !== on) {
      el._s = on;
      el.hidden = !on;
    }
  };
  const restart = (el, c) => {
    el.classList.remove(c);
    void el.getBoundingClientRect();
    el.classList.add(c);
  };
  const hud = $('hud'),
    rig = $('rig'),
    world = $('world'),
    wavebox = $('wavebox'),
    scoreEl = $('score'),
    pulse = $('pulse');

  // --- centro: mira, blindaje, turbo, habilidad, misiles
  const svg = mk('svg', { viewBox: '-150 -150 300 320' }, $('center'));
  const gDmg = mk('g', {}, svg),
    sectors = [];
  for (let k = 0; k < 8; k++) {
    const c = -90 + k * 45;
    sectors.push({ el: mk('path', { d: arc(112, c - 16, c + 16), class: 'dsec' }, gDmg), t: 0 });
  }
  const gArmor = mk('g', { class: 'armor-ok' }, svg),
    segs = [];
  for (let i = 0; i < 20; i++) {
    const a0 = 125 + i * 5.5 + 0.6,
      a1 = 125 + (i + 1) * 5.5 - 0.6;
    segs.push({ el: mk('path', { d: arc(64, a0, a1), class: 'seg' }, gArmor), gh: 0 });
  }
  const armTxt = mk('text', { x: -74, y: 84, class: 'svt big', 'text-anchor': 'end' }, svg);
  mk('text', { x: -74, y: 98, class: 'svt lb', 'text-anchor': 'end' }, svg).textContent = 'BLINDAJE';
  mk('path', { d: arc(64, 55, -55), class: 'tbk' }, svg);
  const tFill = mk('path', { d: arc(64, 55, -55), class: 'tfl', pathLength: 100 }, svg);
  const tDot = mk('circle', { r: 3.5, class: 'tdot' }, svg);
  const tLbl = mk('text', { x: 74, y: 98, class: 'svt lb' }, svg);
  const cross = mk('g', { class: 'cross' }, svg);
  const cJ = mk('g', {}, cross);
  mk('circle', { r: 14 }, cJ);
  mk('circle', { r: 1.8, class: 'fillc' }, cJ);
  const cG = mk('g', {}, cross);
  mk('path', { d: 'M-14 -8V-14H-8M8 -14H14V-8M14 8V14H8M-8 14H-14V8' }, cG);
  mk('circle', { r: 1.8, class: 'fillc' }, cG);
  const cR = mk('g', { class: 'amb' }, cross);
  mk('path', { d: 'M-20 -6V-20H-6M6 -20H20V-6M20 6V20H6M-6 20H-20V6', 'stroke-dasharray': '4 3' }, cR);
  mk('path', { d: 'M-4 0H4M0 -4V4' }, cR);
  const crossModes = [cJ, cG, cR];
  const rail = mk('g', { class: 'rail hide' }, svg);
  mk('path', { d: 'M-70 -10V-18H-50M50 -18H70V-10M70 10V18H50M-50 18H-70V10' }, rail);
  mk('rect', { x: -40, y: 26, width: 80, height: 4, class: 'heatbk' }, rail);
  const heat = mk('rect', { x: -40, y: 26, width: 0, height: 4, class: 'heat' }, rail);
  const shieldRing = mk('circle', { r: 84, class: 'shr hide', pathLength: 100 }, svg);
  const hitm = mk(
    'path',
    { d: 'M-14 -14L-7 -7M14 -14L7 -7M14 14L7 7M-14 14L-7 7', class: 'hitm', opacity: 0 },
    svg,
  );
  const killm = mk(
    'path',
    { d: 'M-24 -24L-10 -10M24 -24L10 -10M24 24L10 10M-24 24L-10 10', class: 'killm', opacity: 0 },
    svg,
  );
  const gAbO = mk('g', { transform: 'translate(0 106)' }, svg),
    gAb = mk('g', { class: 'ab' }, gAbO);
  mk('path', { d: hexD(21), class: 'hex' }, gAb);
  const abRing = mk('circle', { r: 15, class: 'abr', pathLength: 100, transform: 'rotate(-90)' }, gAb);
  const ABI = [
    '<path d="M19 12a7 7 0 1 1-2.1-5"/><path class="solid" d="M18.5 3.5L19.5 9L14 8Z"/>',
    '<path d="M12 3L20 6.5V12C20 16.5 16.5 19.5 12 21C7.5 19.5 4 16.5 4 12V6.5Z"/>',
    '<path d="M3 12H21M6 7.5H9M6 16.5H9M18 7V17"/>',
  ];
  ABI.push(
    '<path d="M3 7L9 12L3 17M10 7L16 12L10 17M17 7L22 12L17 17"/>',
    '<path d="M2 12H9M2 12L5 9M2 12L5 15M22 12H15M22 12L19 9M22 12L19 15"/><path class="solid" d="M12 5L13.6 12L12 19L10.4 12Z"/>',
    '<path d="M12 2V7M12 17V22M2 12H7M17 12H22M5 5L8.5 8.5M15.5 15.5L19 19M19 5L15.5 8.5M8.5 15.5L5 19"/><circle class="solid" cx="12" cy="12" r="3"/>',
  );
  ABI.push(
    '<path d="M4 16C4 9 9 5 15 6"/><path d="M12 3L16 6L12 9"/><path d="M3 20H21"/>',
    '<path d="M4 18C10 15 14 9 15 3"/><path d="M8 20C14 17 18 11 20 5"/>',
    '<path d="M3 6L9 12L3 18M10 6L16 12L10 18"/><path class="solid" d="M18 9L21 12L18 15Z"/>',
  );
  ABI.push(
    '<path d="M2 12H14M10 7L15 12L10 17"/><path d="M17 5V19M20 7V17"/>',
    '<path d="M3 9H15M3 15H15"/><path class="solid" d="M16 7L22 12L16 17Z"/>',
    '<circle cx="12" cy="12" r="8"/><path d="M12 4A8 8 0 0 1 20 12"/><path class="solid" d="M18.5 8.5L21.5 12L17 12.5Z"/>',
  );
  const abIcons = ABI.map((s) => {
    const g = mk('g', { class: 'abi', transform: 'translate(-7.5 -7.5) scale(.625)' }, gAb);
    g.innerHTML = s;
    return g;
  });
  const abLbl = mk('text', { y: 40, class: 'svt lb', 'text-anchor': 'middle' }, gAb);
  const gMis = mk('g', { transform: 'translate(0 166)', class: 'mis' }, svg),
    chev = [];
  for (let i = 0; i < 8; i++) {
    const x = -49 + i * 14;
    chev.push(mk('path', { d: `M${x - 4} 3L${x} -3L${x + 4} 3` }, gMis));
  }

  // --- selector de modo
  const gCore = mk('g', { class: 'core m0 hide' }, svg),
    coreSegs = [];
  for (let i = 0; i < 10; i++) {
    const a0 = 246 + i * 4.8 + 0.5,
      a1 = 246 + (i + 1) * 4.8 - 0.5;
    coreSegs.push(mk('path', { d: arc(64, a0, a1), class: 'cseg' }, gCore));
  }
  const coreTxt = mk('text', { x: 0, y: -76, class: 'svt lb', 'text-anchor': 'middle' }, gCore);
  const heatTxt = mk('text', { x: 0, y: -93, class: 'svt heat', 'text-anchor': 'middle' }, svg);
  const tabs = [...document.querySelectorAll('#modes .tab')],
    morphWrap = $('morphwrap'),
    morphBar = $('morph');
  const GV_TABS = tabs.map((t) => t.innerHTML),
    SR_TABS = [
      '<svg viewBox="0 0 24 24"><path d="M12 3L20 7.5V16.5L12 21L4 16.5V7.5Z" fill="none" stroke="currentColor" stroke-width="2.4"/><circle cx="12" cy="12" r="3.2"/></svg><span>ESTÁNDAR</span>',
      '<svg viewBox="0 0 24 24"><path d="M13.5 2L5 14H11L9.5 22L19 9H13Z"/></svg><span>ASALTO</span>',
      '<svg viewBox="0 0 24 24"><path d="M12 2L21 6V12C21 17 17 20.5 12 22C7 20.5 3 17 3 12V6Z"/></svg><span>BLINDAJE</span>',
    ];
  const TT_TABS = [
    '<svg viewBox="0 0 24 24"><path d="M2 8H14V17H2ZM14 11H19L22 14V17H14Z"/><circle cx="6" cy="18" r="2.2"/><circle cx="17" cy="18" r="2.2"/></svg><span>VEHÍCULO</span>',
    '<svg viewBox="0 0 24 24"><path d="M10 1H14V4H10ZM7 5H17L18 12H15V22H13V16H11V22H9V12H6Z"/></svg><span>GUARDIÁN</span>',
    '<svg viewBox="0 0 24 24"><path d="M12 3L14 9L23 6L15 13L16 21L12 16L8 21L9 13L1 6L10 9Z"/></svg><span>VUELO</span>',
  ];
  const T1_TABS = [
    '<svg viewBox="0 0 24 24"><path d="M2 10H13V6L22 12L13 18V14H2Z"/></svg><span>CARGA</span>',
    '<svg viewBox="0 0 24 24"><path d="M2 8H16V11H2ZM2 13H16V16H2ZM17 7L23 12L17 17Z"/></svg><span>CAÑÓN</span>',
    '<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="4"/><path d="M12 1A11 11 0 0 1 23 12H20A8 8 0 0 0 12 4Z"/><path d="M12 23A11 11 0 0 1 1 12H4A8 8 0 0 0 12 20Z"/></svg><span>SOBRECARGA</span>',
  ];
  const modesEl = $('modes'),
    modesLbl = document.querySelector('#modes>.lbl');
  // --- oleada y puntaje
  const digits = [];
  for (let i = 0; i < 6; i++) {
    const d = document.createElement('span');
    d.className = 'dg';
    const s = document.createElement('span');
    s.className = 'strip';
    s.innerHTML = [...'0123456789'].map((n) => `<span>${n}</span>`).join('');
    d.appendChild(s);
    scoreEl.appendChild(d);
    digits.push({ s, v: -1 });
  }
  const wtime = $('wtime');
  // --- Coloso
  const plate = $('bossplate'),
    bossI = plate.querySelector('#bossbar i'),
    bossU = plate.querySelector('#bossbar u'),
    modEls = [...plate.querySelectorAll('#mods span')],
    coreLock = $('corelock');
  // --- esquema holográfico del GV-3 (caza visto desde arriba, guardián y robot de frente)
  const schem = $('schem');
  schem.innerHTML =
    '<g class="sil" data-m="0"><path class="zone" data-z="torso" d="M60 6L68 30L70 108H50L52 30Z"/><path class="zone" data-z="armL" d="M52 48L8 88V98L52 84Z"/><path class="zone" data-z="armR" d="M68 48L112 88V98L68 84Z"/><path class="zone" data-z="legs" d="M49 108h9v20h-9zM62 108h9v20h-9z"/></g>' +
    '<g class="sil" data-m="1"><path class="zone" data-z="torso" d="M46 36H74L80 70H40ZM54 16H66L60 36Z"/><path class="zone" data-z="armL" d="M40 44L6 52V60L40 58ZM38 70h8v22h-8z"/><path class="zone" data-z="armR" d="M80 44L114 52V60L80 58ZM74 70h8v22h-8z"/><path class="zone" data-z="legs" d="M46 72h10v44H46zM64 72h10v44H64zM44 116h14v6H44zM62 116h14v6H62z"/></g>' +
    '<g class="sil" data-m="2"><path class="wingdeco" d="M46 30L30 6L36 4L52 28ZM74 30L90 6L84 4L68 28Z"/><path class="zone" data-z="torso" d="M44 28H76L80 70H40ZM53 10h14v14H53z"/><path class="zone" data-z="armL" d="M24 28h16v40H24zM22 68h12v26H22z"/><path class="zone" data-z="armR" d="M80 28h16v40H80zM86 68h12v26H86z"/><path class="zone" data-z="legs" d="M44 72h13v52H44zM63 72h13v52H63zM42 124h17v8H42zM61 124h17v8H61z"/></g>';
  const sils = [...schem.querySelectorAll('.sil')],
    zones = [...schem.querySelectorAll('.zone')];
  // --- tarjetas de arma
  const cards = ['wL', 'wR'].map((id) => {
    const el = $(id);
    el.innerHTML = `<span class="lbl">${el.dataset.side}</span><div class="top"><span class="wn"></span><svg class="ring" viewBox="-14 -14 28 28"><circle r="11" class="trk"/><circle r="11" class="prg" pathLength="100"/></svg></div><div class="am"><b></b><small></small></div><div class="ammo"><i></i></div><div class="st"></div>`;
    return {
      el,
      wn: el.querySelector('.wn'),
      prg: el.querySelector('.prg'),
      am: el.querySelector('.am b'),
      mag: el.querySelector('.am small'),
      bar: el.querySelector('.ammo i'),
      st: el.querySelector('.st'),
      w: '',
    };
  });
  // --- capa mundo: grupos reutilizables
  const RET = {
    drone: '',
    walker:
      '<path d="M-40 -26V-40H-26M26 -40H40V-26M40 26V40H26M-26 40H-40V26"/><path d="M-18 50H18M-18 46V54M18 46V54"/>',
    cruiser: `<path d="${hexD(42)}"/><g class="hd"><path d="M0 -54L-6 -45H6Z"/></g>`,
    pod: '<path d="M0 -42L42 0L0 42L-42 0Z"/><circle class="chg" r="26" pathLength="100" stroke-dasharray="0 100" transform="rotate(-90)"/>',
    boss: '<g class="spin"><circle r="46" stroke-dasharray="20 9"/></g><g class="spin2"><circle r="37" stroke-dasharray="4 7"/></g><path class="lockc" d="M-6 -2h12v9h-12zM-3.5 -2v-4a3.5 3.5 0 0 1 7 0v4"/><path class="locko hide" d="M-6 -2h12v9h-12zM-3.5 -2v-4a3.5 3.5 0 0 1 7 0"/>',
  };
  {
    let d = '';
    for (const a of [-90, 30, 150]) {
      const [x, y] = P2(42, a),
        [x1, y1] = P2(30, a - 16),
        [x2, y2] = P2(30, a + 16);
      d += `M${x1.toFixed(1)} ${y1.toFixed(1)}L${x.toFixed(1)} ${y.toFixed(1)}L${x2.toFixed(1)} ${y2.toFixed(1)}`;
    }
    RET.drone = `<path d="${d}"/>`;
  }
  const rets = [],
    edges = [],
    pops = [];
  for (let i = 0; i < 14; i++) {
    const el = document.createElement('div');
    el.className = 'ret';
    el.style.display = 'none';
    el.innerHTML =
      '<svg viewBox="-50 -50 100 100"></svg><div class="rhp"><i></i></div><span class="rl"></span>';
    world.appendChild(el);
    rets.push({
      el,
      svg: el.querySelector('svg'),
      hp: el.querySelector('.rhp i'),
      lb: el.querySelector('.rl'),
      t: '',
      hid: true,
      lk: false,
    });
  }
  for (let i = 0; i < 10; i++) {
    const el = document.createElement('div');
    el.className = 'edge';
    el.style.display = 'none';
    el.innerHTML = '<svg viewBox="0 0 22 22"><path d="M4 3L19 11L4 19L8 11Z"/></svg>';
    world.appendChild(el);
    edges.push({ el, hid: true });
  }
  for (let i = 0; i < 8; i++) {
    const el = document.createElement('div');
    el.className = 'pop';
    el.style.display = 'none';
    world.appendChild(el);
    pops.push(el);
  }
  let popI = 0;
  // --- radar
  const rc = $('radar').getContext('2d');
  // --- estado interno
  let segLit = 0,
    lastLock = null,
    hitT = 0,
    killT = 0,
    sx = 0,
    sy = 0,
    vx = 0,
    vy = 0,
    pY = 0,
    pP = 0,
    critS = 0,
    bootT = 99,
    bootDur = 1.6,
    lastWave = -1,
    shownScore = -1,
    bootTimers = [];
  const tv = V(),
    tv2 = V();
  const zc = (v) => (v <= 0 ? 'off' : v < 30 ? 'crit' : v < 60 ? 'warn' : 'ok');

  function update(dt) {
    const SW = stage.clientWidth,
      SH = stage.clientHeight;
    // inercia del visor
    const yawV = (P.yaw - pY) / Math.max(dt, 1e-4),
      pitV = (P.pitch - pP) / Math.max(dt, 1e-4);
    pY = P.yaw;
    pP = P.pitch;
    if (!RM && !TOUCH && dt > 0) {
      const tx = clamp(yawV * 9, -14, 14),
        ty = clamp(pitV * 9, -10, 10);
      vx += ((tx - sx) * 120 - vx * 14) * dt;
      sx += vx * dt;
      vy += ((ty - sy) * 120 - vy * 14) * dt;
      sy += vy * dt;
    }
    let jx = 0,
      jy = 0;
    if (P.beamT > 0 && !RM) {
      jx = (Math.random() - 0.5) * 4;
      jy = (Math.random() - 0.5) * 4;
    }
    rig.style.setProperty('--sx', (sx + jx).toFixed(1) + 'px');
    rig.style.setProperty('--sy', (sy + jy).toFixed(1) + 'px');
    setV(
      rig,
      '--rot',
      (P.rollT > 0 && !RM ? Math.sin((1 - P.rollT / 0.75) * PI) * -10 * P.rollDir : 0).toFixed(1) + 'deg',
    );
    // turbo en el visor
    setV(hud, '--boost', P.boost.toFixed(2));
    setV(hud, '--spread', (P.boost * 8).toFixed(1) + 'px');
    if (P.boost > 0.05) hud.style.setProperty('--sr', (Math.random() * 5).toFixed(1) + 'deg');
    // blindaje
    bootT += dt;
    const bootP = clamp((bootT - bootDur * 0.25) / (bootDur * 0.35), 0, 1);
    const lit = Math.min(Math.ceil(P.hp / 5), Math.round(bootP * 20));
    if (lit < segLit && bootP >= 1) for (let i = lit; i < segLit; i++) segs[i].gh = 0.4;
    segLit = lit;
    for (let i = 0; i < 20; i++) {
      const s = segs[i];
      if (s.gh > 0) s.gh -= dt;
      setC(s.el, 'on', i < lit);
      setC(s.el, 'gh', s.gh > 0 && i >= lit);
    }
    setA(gArmor, 'class', P.hp > 60 ? 'armor-ok' : P.hp > 30 ? 'armor-warn' : 'armor-crit');
    setT(armTxt, String(Math.ceil(P.hp * Math.min(1, bootP + 0.001))));
    setC(hud, 'crit', P.hp < 30 && P.hp > 0);
    // turbo
    const en = P.energy * bootP;
    setA(tFill, 'stroke-dasharray', `${en.toFixed(0)} 100`);
    const [dx, dy] = P2(64, 55 - (110 * en) / 100);
    setA(tDot, 'cx', dx.toFixed(1));
    setA(tDot, 'cy', dy.toFixed(1));
    setT(tLbl, P.exhausted ? 'SIN EMPUJE' : 'TURBO');
    setC(tLbl, 'warn', P.exhausted);
    setC(tFill, 'ex', P.exhausted);
    // habilidad
    const ab = [ABIL, ABIL2, ABIL3, ABIL4].at(CH)[P.target],
      cd = P.abCd[P.target];
    setA(abRing, 'stroke-dasharray', `${(100 - (cd / ab.cd) * 100).toFixed(0)} 100`);
    setC(gAb, 'ready', cd <= 0);
    abIcons.forEach((g, i) => setC(g, 'hide', i !== P.target + 3 * CH));
    setT(
      abLbl,
      CH === 3 && T1 && !t1Free()
        ? {
            RAM_CHARGE: 'EMBISTIENDO',
            RAM_BRAKE: 'FRENANDO',
            CANNON_DEPLOY: 'DESPLEGANDO',
            CANNON_FIRE: 'DISPARANDO',
            CANNON_RETRACT: 'REPLEGANDO',
            OVERLOAD_SPINUP: 'NÚCLEO AL 300%',
            OVERLOAD_SLASH: 'TAJO 360°',
            OVERHEAT: 'SOBRECALENTADO',
            STAGGER: 'ATURDIDO',
          }[T1.state] || ''
        : CH === 3 && cd <= 0 && P.target === 2 && T1 && T1.core.energy < T1CFG.overload.coreRequired
          ? `NÚCLEO ${T1CFG.overload.coreRequired}% REQUERIDO`
          : CH === 1 && P.overT > 0
            ? 'BLOQUEADA'
            : CH === 1 && cd <= 0 && P.core < ab.cost
              ? 'NÚCLEO BAJO'
              : P.beamT > 0
                ? 'DISPARANDO'
                : cd > 0
                  ? P.target === 2 && CH === 0
                    ? `ENFRIANDO ${Math.ceil(cd)}`
                    : `${ab.n} ${Math.ceil(cd)}`
                  : TOUCH
                    ? `${ab.n} LISTA`
                    : `${ab.n} · E`,
    );
    // misiles
    const nm = Math.floor(P.mis / 12.5);
    chev.forEach((c, i) => setC(c, 'on', i < nm));
    setC(gMis, 'full', P.mis >= 100);
    // mira según modo, cañón de riel, escudo, marcas de impacto
    const ci =
      CH === 3
        ? T1 && T1.state.startsWith('CANNON')
          ? 2
          : 1
        : CH === 1
          ? [1, 0, 2].at(P.target)
          : CH === 2
            ? [2, 1, 0].at(P.target)
            : P.target;
    crossModes.forEach((g, i) => setC(g, 'hide', i !== ci || P.beamT > 0));
    if (CH === 2) {
      const md = Math.round(P.m);
      setC(gCore, 'hide', md === 2);
      const v = md === 0 ? clamp(1 - P.tCannonCd / TCANNON.rate, 0, 1) * 100 : P.tCharge;
      const lit = Math.ceil(v / 10);
      coreSegs.forEach((c, i) => setC(c, 'on', i < lit));
      setA(gCore, 'class', 'core m1' + (md === 2 ? ' hide' : ''));
      setT(
        coreTxt,
        md === 0
          ? P.tCannonCd > 0
            ? 'CAÑÓN · CARGANDO'
            : 'CAÑÓN LISTO'
          : `CARGA ${Math.round(P.tCharge)}%${P.tCharge >= 15 ? ' · ONDA LISTA' : ''}`,
      );
      setT(heatTxt, '');
      setT($('tfl'), ['CAÑÓN', 'ESPADA', 'IZQ'].at(md));
      setT($('tfr'), ['CAÑÓN', 'ESCUDO', 'DER'].at(md));
    }
    if (CH === 3 && T1) {
      const st = T1.state,
        e = T1.core.energy,
        lit = Math.ceil(e / 10);
      coreSegs.forEach((c, i) => setC(c, 'on', i < lit));
      setC(gCore, 'hide', false);
      setA(
        gCore,
        'class',
        'core ' +
          (st === 'OVERHEAT'
            ? 'heat'
            : st.startsWith('OVERLOAD')
              ? 'm0'
              : T1.core.critical
                ? 'm1 low'
                : 'm0'),
      );
      setT(coreTxt, `NÚCLEO ${Math.round(e)}% · ${T1.core.rpm.toFixed(1)}×`);
      setT(
        heatTxt,
        st === 'OVERHEAT'
          ? `SOBRECALENTADO · ${Math.max(0, T1CFG.overload.overheatTime - T1.fsm.time).toFixed(1)} S`
          : '',
      );
      setC(modesEl, 'lockd', st === 'OVERHEAT');
    }
    if (CH === 1) {
      const lit = Math.ceil(P.core / 10);
      coreSegs.forEach((c, i) => setC(c, 'on', i < lit));
      setA(
        gCore,
        'class',
        'core m' + P.target + (P.target === 1 && P.core < 35 ? ' low' : '') + (P.overT > 0 ? ' heat' : ''),
      );
      setT(coreTxt, P.overT > 0 ? 'NÚCLEO' : `NÚCLEO ${Math.round(P.core)}%`);
      setT(heatTxt, P.overT > 0 ? `ENFRIAMIENTO FORZADO · ${P.overT.toFixed(1)} S` : '');
      setC(modesEl, 'lockd', P.overT > 0);
      setT($('tfl'), P.target === 1 ? 'ESPADA' : 'IZQ');
    }
    setC(rail, 'hide', !(P.beamT > 0));
    if (P.beamT > 0) setA(heat, 'width', (80 * (1 - P.beamT / 1.5)).toFixed(0));
    setC(shieldRing, 'hide', !(P.shieldT > 0));
    if (P.shieldT > 0) setA(shieldRing, 'stroke-dasharray', `${((P.shieldT / 5) * 100).toFixed(0)} 100`);
    hitT = Math.max(0, hitT - dt * 6);
    killT = Math.max(0, killT - dt * 2.5);
    setA(hitm, 'opacity', hitT.toFixed(2));
    setA(killm, 'opacity', killT.toFixed(2));
    for (const s of sectors) {
      s.t = Math.max(0, s.t - dt * 1.3);
      setA(s.el, 'opacity', s.t.toFixed(2));
    }
    // modos y transformación
    tabs.forEach((t, i) => setC(t, 'on', i === P.target));
    const mo = CH !== 1 && CH !== 3 && Math.abs(P.m - P.target) > 0.01;
    show(morphWrap, mo);
    if (mo)
      setV(
        morphBar,
        '--p',
        (1 - Math.abs(P.m - P.target) / Math.max(0.01, Math.abs(P.mFrom - P.target))).toFixed(2),
      );
    // oleada y puntaje
    if (wave !== lastWave) {
      lastWave = wave;
      setT($('wave'), String(wave).padStart(2, '0'));
    }
    const ba = bossAlive();
    setV(wtime, '--p', ba ? '1' : clamp(waveT / 25, 0, 1).toFixed(3));
    setC(wtime, 'boss', ba);
    if (score !== shownScore) {
      shownScore = score;
      const s = String(Math.min(score, 999999)).padStart(6, '0');
      digits.forEach((d, j) => {
        const v = +s[j];
        if (d.v !== v) {
          d.v = v;
          d.s.style.transitionDelay = (5 - j) * 25 + 'ms';
          d.s.style.transform = `translateY(${-v * 10}%)`;
        }
      });
    }
    // Coloso
    const boss = enemies.find((e) => e.type === 'boss');
    show(plate, !!boss);
    if (boss) {
      const p = Math.max(0, boss.hp / boss.max).toFixed(3);
      setV(bossI, '--p', p);
      setV(bossU, '--g', p);
      boss.pods.forEach((q, i) => setC(modEls[i], 'off', !enemies.includes(q)));
      const sh = boss.pods.some((q) => enemies.includes(q));
      setT(coreLock, sh ? 'NÚCLEO BLINDADO' : 'NÚCLEO EXPUESTO');
      setC(coreLock, 'open', !sh);
    }
    // esquema del mecha
    sils.forEach((g, i) => setC(g, 'hide', i !== (CH === 0 ? P.target : 2)));
    for (const z of zones) {
      const k = z.dataset.z,
        v = k === 'armL' ? P.armHp[0] : k === 'armR' ? P.armHp[1] : P.hp;
      setA(z, 'class', 'zone ' + zc(v));
    }
    // tarjetas de arma
    for (let i = 0; i < 2; i++) {
      const a = P.arms[i],
        w = WEAP[a.w],
        c = cards[i];
      if (
        CH === 3 &&
        T1 &&
        (T1.state.startsWith('CANNON') || T1.state.startsWith('OVERLOAD') || T1.state.startsWith('RAM'))
      ) {
        const st = T1.state;
        c.w = '';
        const T = st.startsWith('CANNON')
          ? i
            ? ['CARRERA', '400%', 'VELOCIDAD MÁXIMA']
            : ['CAÑÓN DE TORMENTA', '∞', 'PULSOS · DISUELVE ESCUDOS']
          : st.startsWith('OVERLOAD')
            ? i
              ? ['ESPADA DE PLASMA', '360°', 'TAJO DE BARRIDO']
              : ['NÚCLEO', '300%', 'INVULNERABLE AL FRENTE']
            : i
              ? ['ARIETE', '300%', 'INMUNE A CHOQUES MENORES']
              : ['CARGA NAVAL', '∞', 'EMBISTE · FRENA = ONDA'];
        setT(c.wn, T[0]);
        setT(c.am, T[1]);
        setT(c.mag, '');
        setV(c.bar, '--p', '1');
        setA(c.prg, 'stroke-dasharray', '100 100');
        setT(c.st, T[2]);
        setC(c.el, 'rel', false);
        setC(c.el, 'low', false);
        setC(c.el, 'dmg', P.armHp[i] < 30);
        continue;
      }
      if (CH === 2 && Math.round(P.m) !== 2) {
        const md = Math.round(P.m);
        c.w = '';
        const T =
          md === 0
            ? i
              ? ['EMBESTIDA', '∞', 'INMUNE A CHOQUES']
              : ['CAÑÓN OCULTO', '∞', P.tCannonCd > 0 ? 'CARGANDO' : 'PERFORA Y ROMPE ESCUDOS']
            : i
              ? [
                  'ESCUDO GEOMÉTRICO',
                  String(Math.round(P.tCharge)),
                  P.tShieldUp ? 'ABSORBIENDO · SUELTA = ONDA' : TOUCH ? 'MANTÉN ESCUDO' : 'MANTÉN CLIC DER',
                ]
              : [
                  'ESPADA ALTA FRECUENCIA',
                  '∞',
                  P.slashCd > 0 ? 'RECUPERANDO' : TOUCH ? 'CORTE LISTO' : 'CORTE · CLIC IZQ',
                ];
        setT(c.wn, T[0]);
        setT(c.am, T[1]);
        setT(c.mag, i && md === 1 ? '%' : '');
        const pv =
          i && md === 1 ? P.tCharge / 100 : md === 0 && !i ? clamp(1 - P.tCannonCd / TCANNON.rate, 0, 1) : 1;
        setV(c.bar, '--p', pv.toFixed(2));
        setA(c.prg, 'stroke-dasharray', Math.round(pv * 100) + ' 100');
        setT(c.st, T[2]);
        setC(c.el, 'rel', false);
        setC(c.el, 'low', false);
        setC(c.el, 'dmg', P.armHp[i] < 30);
        continue;
      }
      if (i === 0 && CH === 1 && P.target === 1) {
        c.w = '';
        setT(c.wn, 'ESPADA DE PLASMA');
        setT(c.am, '∞');
        setT(c.mag, '');
        setV(c.bar, '--p', '1');
        setA(c.prg, 'stroke-dasharray', '100 100');
        setT(c.st, P.slashCd > 0 ? 'CORTE · RECUPERANDO' : TOUCH ? 'CORTE LISTO' : 'CORTE LISTO · CLIC IZQ');
        setC(c.el, 'rel', false);
        setC(c.el, 'low', false);
        setC(c.el, 'dmg', P.armHp[0] < 30);
        continue;
      }
      if (c.w !== a.w) {
        c.w = a.w;
        setT(c.wn, w.n);
      }
      setT(c.am, a.rel > 0 ? '--' : String(a.ammo));
      setT(c.mag, '/ ' + w.mag);
      setV(c.bar, '--p', (a.rel > 0 ? 1 - a.rel / w.reload : a.ammo / w.mag).toFixed(2));
      setA(
        c.prg,
        'stroke-dasharray',
        `${((a.rel > 0 ? 1 - a.rel / w.reload : a.ammo / w.mag) * 100).toFixed(0)} 100`,
      );
      const dmg = P.armHp[i] <= 0;
      setT(
        c.st,
        morphing()
          ? 'BLOQUEADO · TRANSFORMANDO'
          : a.rel > 0
            ? 'RECARGANDO'
            : dmg
              ? 'BRAZO DAÑADO · CADENCIA 50%'
              : w.spin && a.spin > 0 && a.spin < 0.55
                ? 'GIRANDO CAÑONES'
                : P.armHp[i] < 60
                  ? `BRAZO ${Math.ceil(P.armHp[i])}%`
                  : '',
      );
      setC(c.el, 'rel', a.rel > 0);
      setC(c.el, 'dmg', P.armHp[i] < 30);
      setC(c.el, 'low', a.rel <= 0 && a.ammo / w.mag < 0.25);
    }
    // caja de arma cercana
    const pr = $('prompt'),
      tg = $('tgrab');
    if (P.near) {
      show(pr, true);
      const n = WEAP[P.near.type].n;
      setH(pr, TOUCH ? `ARMA DETECTADA · <b>${n}</b>` : `<b>G</b> BRAZO IZQ · <b>H</b> BRAZO DER — ${n}`);
      show(tg, TOUCH);
      setT(tg, 'TOMAR ' + n);
    } else {
      show(pr, false);
      show(tg, false);
    }
    // retículas y marcadores de borde
    const vis = [],
      off = [];
    for (const e of enemies) {
      tv.copy(e.wp).project(camera);
      const d = e.wp.distanceTo(P.pos);
      if (tv.z < 1 && Math.abs(tv.x) < 1.02 && Math.abs(tv.y) < 1.02) {
        if (d < 330 || e === P.lock || e.type === 'boss')
          vis.push({ e, x: (tv.x * 0.5 + 0.5) * SW, y: (-tv.y * 0.5 + 0.5) * SH, d });
      } else if (e.type !== 'pod' && (d < 280 || e.type === 'boss')) off.push({ e, d });
    }
    vis.sort((a, b) => (b.e === P.lock) - (a.e === P.lock) || a.d - b.d);
    for (let i = 0; i < rets.length; i++) {
      const r = rets[i],
        v = vis[i];
      if (!v) {
        if (!r.hid) {
          r.hid = true;
          r.el.style.display = 'none';
        }
        continue;
      }
      if (r.hid) {
        r.hid = false;
        r.el.style.display = '';
      }
      const e = v.e,
        t = e.type;
      if (r.t !== t) {
        r.t = t;
        r.svg.innerHTML = RET[t];
        r.el.className = 'ret t-' + t;
        r.lk = false;
        r.hd = r.svg.querySelector('.hd');
        r.chg = r.svg.querySelector('.chg');
        r.lc = r.svg.querySelector('.lockc');
        r.lo = r.svg.querySelector('.locko');
      }
      const lk = e === P.lock;
      if (r.lk !== lk) {
        r.lk = lk;
        r.el.classList.toggle('lk', lk);
      }
      if (lk && lastLock !== e) {
        lastLock = e;
        restart(r.el, 'acq');
      }
      const sz = clamp(((t === 'boss' ? 30 : e.r) * 900) / v.d, 26, t === 'boss' ? 230 : 140);
      r.el.style.transform = `translate(${v.x.toFixed(1)}px,${v.y.toFixed(1)}px)`;
      setV(r.el, '--s', sz.toFixed(0) + 'px');
      if (lk) {
        setV(r.hp, '--p', Math.max(0, e.hp / e.max).toFixed(2));
        setT(r.lb, `${NAMES[t]} · ${Math.round(v.d)} M`);
      }
      if (r.hd) {
        tv2.copy(e.wp).addScaledVector(e.vel, 1).project(camera);
        const hx = (tv2.x * 0.5 + 0.5) * SW - v.x,
          hy = (-tv2.y * 0.5 + 0.5) * SH - v.y;
        if (hx * hx + hy * hy > 1)
          setA(r.hd, 'transform', `rotate(${((Math.atan2(hy, hx) * 180) / PI + 90).toFixed(0)})`);
      }
      if (r.chg) {
        const c = e.burst > 0 ? 1 : clamp(1 - e.fire / 1.6, 0, 1);
        setA(r.chg, 'stroke-dasharray', `${(c * 100).toFixed(0)} 100`);
      }
      if (r.lc) {
        const sh = e.pods.some((q) => enemies.includes(q));
        setC(r.lc, 'hide', !sh);
        setC(r.lo, 'hide', sh);
      }
    }
    if (!P.lock) lastLock = null;
    off.sort((a, b) => (b.e.type === 'boss') - (a.e.type === 'boss') || a.d - b.d);
    for (let i = 0; i < edges.length; i++) {
      const g = edges[i],
        o = off[i];
      if (!o) {
        if (!g.hid) {
          g.hid = true;
          g.el.style.display = 'none';
        }
        continue;
      }
      if (g.hid) {
        g.hid = false;
        g.el.style.display = '';
      }
      tv.copy(o.e.wp).applyMatrix4(camera.matrixWorldInverse);
      const a = Math.atan2(-tv.y, tv.x);
      const x = SW / 2 + Math.cos(a) * (SW / 2 - 34),
        y = SH / 2 + Math.sin(a) * (SH / 2 - 34);
      g.el.style.transform = `translate(${x.toFixed(0)}px,${y.toFixed(0)}px) rotate(${((a * 180) / PI).toFixed(0)}deg)`;
      setC(g.el, 'boss', o.e.type === 'boss');
    }
    // visor
    setC($('invuln'), 'on', P.rollT > 0);
    setC($('shieldfx'), 'on', P.shieldT > 0);
    vig = Math.max(0, vig - dt * 1.5);
    if (!(P.hp < 30)) $('vig').style.opacity = vig.toFixed(2);
    critS = lerp(critS, P.hp < 30 && P.hp > 0 ? 1 : 0, 1 - Math.exp(-3 * dt));
    if (film) {
      const u = film.uniforms;
      u.crit.value = RM ? critS * 0.4 : critS;
      u.glitch.value *= Math.exp(-7 * dt);
      u.hit.value *= Math.exp(-4 * dt);
      if (!RM && critS > 0.5 && Math.random() < dt * 0.5) u.glitch.value = Math.max(u.glitch.value, 0.35);
    }
    if (bannerT > 0 && (bannerT -= dt) <= 0) $('banner').classList.remove('show');
    drawRadar();
  }
  function drawRadar() {
    const RW = 232,
      c = RW / 2,
      sc = 100 / 300;
    rc.clearRect(0, 0, RW, RW);
    rc.save();
    rc.beginPath();
    rc.arc(c, c, c - 4, 0, PI * 2);
    rc.fillStyle = 'rgba(11,34,54,.62)';
    rc.fill();
    rc.clip();
    rc.fillStyle = 'rgba(95,212,255,.08)';
    rc.beginPath();
    rc.moveTo(c, c);
    rc.arc(c, c, c, -PI / 2 - 0.6, -PI / 2 + 0.6);
    rc.fill();
    const sa = time * 2.4;
    rc.fillStyle = 'rgba(95,212,255,.14)';
    rc.beginPath();
    rc.moveTo(c, c);
    rc.arc(c, c, c, sa - 0.55, sa);
    rc.fill();
    rc.strokeStyle = 'rgba(95,212,255,.22)';
    rc.lineWidth = 1.5;
    for (const k of [0.36, 0.7]) {
      rc.beginPath();
      rc.arc(c, c, (c - 4) * k, 0, PI * 2);
      rc.stroke();
    }
    rc.beginPath();
    rc.moveTo(c, 8);
    rc.lineTo(c, RW - 8);
    rc.moveTo(8, c);
    rc.lineTo(RW - 8, c);
    rc.stroke();
    const f = V(-Math.sin(P.yaw), 0, -Math.cos(P.yaw)),
      r = V(Math.cos(P.yaw), 0, -Math.sin(P.yaw));
    const pos = (p) => {
      const d = p.clone().sub(P.pos);
      let x = d.dot(r) * sc,
        y = -d.dot(f) * sc;
      const l = Math.hypot(x, y);
      if (l > c - 12) {
        x *= (c - 12) / l;
        y *= (c - 12) / l;
      }
      return [c + x, c + y];
    };
    for (const cr of crates) {
      const [x, y] = pos(cr.obj.position);
      rc.fillStyle = '#ffb02e';
      rc.fillRect(x - 4, y - 4, 8, 8);
    }
    for (const e of enemies) {
      if (e.type === 'pod') continue;
      const [x, y] = pos(e.wp);
      if (e.type === 'boss') {
        rc.fillStyle = '#ff3b4e';
        rc.beginPath();
        rc.moveTo(x, y - 13);
        rc.lineTo(x + 13, y);
        rc.lineTo(x, y + 13);
        rc.lineTo(x - 13, y);
        rc.closePath();
        rc.fill();
      } else {
        rc.fillStyle = e === P.lock ? '#ffffff' : '#ff3b4e';
        rc.beginPath();
        rc.arc(x, y, e.type === 'cruiser' ? 7 : 4.5, 0, PI * 2);
        rc.fill();
      }
    }
    rc.restore();
    rc.strokeStyle = 'rgba(95,212,255,.75)';
    rc.lineWidth = 2;
    rc.beginPath();
    rc.arc(c, c, c - 4, 0, PI * 2);
    rc.stroke();
    rc.fillStyle = '#5fd4ff';
    rc.beginPath();
    rc.moveTo(c, c - 10);
    rc.lineTo(c + 7, c + 7);
    rc.lineTo(c, c + 3);
    rc.lineTo(c - 7, c + 7);
    rc.closePath();
    rc.fill();
  }
  const secOf = (a) => ((Math.round(a / (PI / 4)) % 8) + 8) % 8;
  return {
    update,
    hurtDir(a) {
      const s = sectors[secOf(a)];
      s.t = 1;
      setA(s.el, 'class', 'dsec');
    },
    reflect(a) {
      const s = sectors[secOf(a)];
      s.t = 0.8;
      setA(s.el, 'class', 'dsec cy');
    },
    hit() {
      hitT = 1;
    },
    kill(e) {
      killT = 1;
      tv.copy(e.wp).project(camera);
      if (tv.z >= 1 || Math.abs(tv.x) > 1 || Math.abs(tv.y) > 1) return;
      const SW = stage.clientWidth,
        SH = stage.clientHeight,
        x = (tv.x * 0.5 + 0.5) * SW,
        y = (-tv.y * 0.5 + 0.5) * SH;
      const sr = stage.getBoundingClientRect(),
        tr = scoreEl.getBoundingClientRect(),
        tx = tr.left - sr.left + tr.width / 2,
        ty = tr.top - sr.top + tr.height / 2;
      const p = pops[popI++ % pops.length];
      p.textContent = '+' + e.pts;
      p.style.display = '';
      const an = p.animate(
        [
          { transform: `translate(${x}px,${y}px) scale(1)`, opacity: 1 },
          { transform: `translate(${x}px,${y - 34}px) scale(1.15)`, opacity: 1, offset: 0.28 },
          { transform: `translate(${tx}px,${ty}px) scale(.5)`, opacity: 0.3 },
        ],
        { duration: RM ? 10 : 780, easing: 'cubic-bezier(.5,0,.75,0)' },
      );
      an.onfinish = () => {
        p.style.display = 'none';
        restart(wavebox, 'bump');
      };
    },
    wave() {
      restart(wavebox, 'glitch');
      if (film && !RM) film.uniforms.glitch.value = 1;
    },
    bossIn() {
      wavebox.classList.add('alert');
      setTimeout(() => wavebox.classList.remove('alert'), 2500);
      if (film && !RM) film.uniforms.glitch.value = 0.7;
    },
    ability(md) {
      pulse.style.setProperty('--pc', ['#ffffff', '#5fd4ff', '#ff8a3d'].at(md));
      restart(pulse, 'go');
      restart(gAb, 'fire');
    },
    grab(i) {
      restart(cards[i].el, 'flip');
    },
    flashPulse(col) {
      pulse.style.setProperty('--pc', col);
      restart(pulse, 'go');
    },
    setChar(c) {
      modesLbl.textContent = [
        'CONFIGURACIÓN GV-3',
        'PERFIL TÁCTICO SR-5',
        'CONFIGURACIÓN TITÁN-V',
        'HABILIDADES TITÁN-01 · 1 2 3',
      ].at(c);
      setC(modesEl, 'sr', c === 1);
      setC(modesEl, 'lockd', false);
      const T = [GV_TABS, SR_TABS, TT_TABS, T1_TABS].at(c);
      tabs.forEach((t, i) => (t.innerHTML = T.at(i)));
      setC(gCore, 'hide', c === 0);
      setT(heatTxt, '');
      setT($('tfl'), 'IZQ');
      setT($('tfr'), 'DER');
    },
    reloaded(i) {
      restart(cards[i].el, 'done');
    },
    boot(dur) {
      bootDur = dur;
      bootT = 0;
      segLit = 0;
      lastWave = -1;
      shownScore = -1;
      sx = sy = vx = vy = 0;
      pY = P.yaw;
      pP = P.pitch;
      lastLock = null;
      for (const r of rets) {
        r.hid = true;
        r.el.style.display = 'none';
      }
      for (const g of edges) {
        g.hid = true;
        g.el.style.display = 'none';
      }
      for (const s of sectors) s.t = 0;
      bootTimers.forEach(clearTimeout);
      bootTimers = [];
      hud.classList.remove('dying', 'crit');
      $('lost').hidden = true;
      hud.style.setProperty('--bs', (dur / 1.6).toFixed(2));
      restart(hud, 'boot');
      const b = $('boot');
      b.hidden = false;
      b.innerHTML = [
        ['GV-3 · ENLACE DE PILOTO', 'CALIBRANDO SERVOS', 'ARMAMENTO: 2/2 EN LÍNEA'],
        ['SR-5 · ENLACE DE PILOTO', 'NÚCLEO TÁCTICO: 100%', 'PULSO + ESPADA EN LÍNEA'],
        ['TITÁN-V · ENLACE DE PILOTO', 'CHASIS VECTORIAL: OK', 'CAÑÓN · ESPADA · ALAS'],
        ['TITÁN-01 · ENLACE DE PILOTO', 'NÚCLEO GIROSCÓPICO: 1.0×', 'CASCO PESADO SELLADO'],
      ]
        .at(CH)
        .map((t, i) => `<div style="--d:${(i * 0.12).toFixed(2)}">${t}</div>`)
        .join('');
      bootTimers.push(
        setTimeout(() => {
          b.hidden = true;
          banner('SISTEMAS EN LÍNEA', false, 0.9);
        }, dur * 1000),
      );
      bootTimers.push(
        setTimeout(
          () => {
            if (state === 'play') banner('OLEADA ' + String(wave).padStart(2, '0'));
          },
          dur * 1000 + 900,
        ),
      );
      bootTimers.push(setTimeout(() => hud.classList.remove('boot'), (dur + 0.5) * 1000));
    },
    die() {
      hud.classList.remove('boot');
      hud.classList.add('dying');
      bootTimers.push(
        setTimeout(() => {
          $('lost').hidden = false;
        }, 450),
      );
    },
  };
})();
function updHUD(dt) {
  HUD.update(dt);
}
