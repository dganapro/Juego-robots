/**
 * Estado de la partida: jugador (P), enemigos, balas, puntaje, oleada. reset().
 * Script clásico: comparte el ámbito global con los demás archivos de js/ (ver README).
 */
// ---------- estado ----------
const ABIL = [
  { n: 'BARRENA', cd: 5 },
  { n: 'ESCUDO', cd: 14 },
  { n: 'CAÑÓN DE RIEL', cd: 10 },
];
const FOOT = [1.2, 3.3, 2.95],
  HITR = [1.7, 2.3, 2.7],
  DMG = [1, 0.6, 0.4];
let state = 'menu',
  P,
  enemies = [],
  bullets = [],
  ebullets = [],
  missiles = [],
  crates = [],
  score = 0,
  wave = 1,
  waveT = 0,
  spawnT = 0,
  shake = 0,
  vig = 0,
  best = 0,
  time = 0;
try {
  best = +localStorage.getItem('gaviota3d-best') || 0;
} catch (e) {}
const camPos = V(0, 20, 60);
function reset() {
  for (const e of enemies) if (!e.parent) scene.remove(e.obj);
  for (const b of bullets) scene.remove(b.obj);
  for (const b of ebullets) scene.remove(b.obj);
  for (const s of missiles) scene.remove(s.obj);
  for (const c of crates) scene.remove(c.obj);
  enemies = [];
  bullets = [];
  ebullets = [];
  missiles = [];
  crates = [];
  SPARK.list.length = 0;
  SMOKE.list.length = 0;
  P = {
    pos: V(0, 35, 140),
    vel: V(0, 0, -50),
    yaw: 0,
    pitch: -0.05,
    roll: 0,
    m: 0,
    target: 0,
    hp: 100,
    mis: 100,
    inv: 0,
    grounded: false,
    phase: 0,
    walk: 0,
    prevYaw: 0,
    energy: 100,
    regen: 0,
    boost: 0,
    abCd: [0, 0, 0],
    rollT: 0,
    rollDir: 1,
    shieldT: 0,
    beamT: 0,
    arms: [null, null],
    lock: null,
    slashT: 0,
    slashCd: 0,
    slashTarget: null,
    slashHit: false,
    near: null,
    wasAir: false,
    armHp: [100, 100],
    exhausted: false,
    mFrom: 0,
    recoil: [0, 0],
    crouch: 0,
    headY: 0,
    headP: 0,
    core: 100,
    overT: 0,
    static: 0,
    burstN: 0,
    burstT: 0,
    dodgeT: 0,
    dodgeDir: 1,
    shFlash: 0,
    srLean: 0,
    slashDmg: 18,
    tHead: 0,
    tCharge: 0,
    tShieldUp: false,
    tCannon: 0,
    tCannonCd: 0,
    tCannonT: 0,
    driftCd: 0,
    driftT: 0,
    dashT: 0,
    dashCd: 0,
    trail: [],
  };
  equipDefaults();
  if (CH === 1) {
    P.m = 2;
    P.vel.set(0, 0, 0);
  }
  if (CH === 2) {
    P.m = 2;
    P.target = 2;
    P.vel.set(0, 0, -30);
    P.tHead = 0;
  }
  if (CH === 3) {
    P.m = 2;
    P.target = 0;
    P.vel.set(0, 0, 0);
    t1Reset();
  }
  srShield.visible = false;
  tShield.visible = false;
  score = 0;
  wave = 1;
  waveT = 0;
  spawnT = 2;
  shake = 0;
  mech.visible = true;
  camPos.set(0, 40, 160);
  shield.visible = beam.visible = blade.visible = false;
}
const mode = () => Math.round(P.m);
const morphing = () => (CH === 0 || CH === 2) && Math.abs(P.m - P.target) > 0.15; // SR-5 y TITÁN-01 no se transforman: P.target es su perfil o habilidad elegida
function aimDir() {
  return V(-Math.sin(P.yaw) * Math.cos(P.pitch), Math.sin(P.pitch), -Math.cos(P.yaw) * Math.cos(P.pitch));
}
