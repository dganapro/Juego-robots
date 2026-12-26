/**
 * Entrada: teclado, ratón y controles táctiles.
 * Script clásico: comparte el ámbito global con los demás archivos de js/ (ver README).
 */
// ---------- entrada ----------
const keys = {};
const fireHeld = [false, false];
let touchUp = false,
  touchTurbo = false;
const joy = { x: 0, y: 0, id: null, ox: 0, oy: 0 },
  look = { id: null, x: 0, y: 0 };
const locked = () => document.pointerLockElement === canvas;
let wasLocked = false;
addEventListener('keydown', (e) => {
  keys[e.code] = true;
  if (
    ['Space', 'ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight', 'ShiftLeft', 'ShiftRight', 'Tab'].includes(
      e.code,
    )
  )
    e.preventDefault();
  if (e.repeat || state !== 'play') return;
  if (e.code === 'KeyQ') cycle();
  if (e.code === 'Digit1') setMode(0);
  if (e.code === 'Digit2') setMode(1);
  if (e.code === 'Digit3') setMode(2);
  if (e.code === 'KeyF') fireMissiles();
  if (e.code === 'KeyE') ability();
  if (e.code === 'KeyV') slash();
  if (e.code === 'Tab') cycleLock();
  if (e.code === 'KeyG') grab(0);
  if (e.code === 'KeyH') grab(1);
  if (e.code === 'KeyR')
    for (const a of P.arms) if (a.ammo < WEAP[a.w].mag && a.rel <= 0) a.rel = WEAP[a.w].reload;
});
addEventListener('keyup', (e) => (keys[e.code] = false));
addEventListener('blur', () => {
  for (const k in keys) keys[k] = false;
  fireHeld[0] = fireHeld[1] = false;
});
function lookBy(dx, dy) {
  P.yaw -= dx;
  P.pitch = clamp(P.pitch - dy, -1, 0.95);
}
canvas.addEventListener('pointerdown', (e) => {
  if (state !== 'play') return;
  if (e.pointerType === 'mouse') {
    if (!locked()) {
      try {
        const r = canvas.requestPointerLock();
        if (r && r.catch) r.catch(() => {});
      } catch (err) {}
    }
    if (e.button === 0) fireHeld[0] = true;
    if (e.button === 2) fireHeld[1] = true;
    if (e.button === 1) {
      e.preventDefault();
      cycleLock();
    }
  } else if (look.id === null) {
    look.id = e.pointerId;
    look.x = e.clientX;
    look.y = e.clientY;
    canvas.setPointerCapture(e.pointerId);
  }
});
canvas.addEventListener('contextmenu', (e) => e.preventDefault());
addEventListener('pointerup', (e) => {
  if (e.pointerType === 'mouse') {
    if (e.button === 0) fireHeld[0] = false;
    if (e.button === 2) fireHeld[1] = false;
  }
  if (e.pointerId === look.id) look.id = null;
});
addEventListener('pointercancel', (e) => {
  if (e.pointerId === look.id) look.id = null;
  fireHeld[0] = fireHeld[1] = false;
});
addEventListener('pointermove', (e) => {
  if (state !== 'play') return;
  if (e.pointerType === 'mouse' && (locked() || e.target === canvas))
    lookBy(e.movementX * 0.0024, e.movementY * 0.0022);
  else if (e.pointerId === look.id) {
    lookBy((e.clientX - look.x) * 0.006, (e.clientY - look.y) * 0.005);
    look.x = e.clientX;
    look.y = e.clientY;
  }
});
document.addEventListener('pointerlockchange', () => {
  if (locked()) wasLocked = true;
  else if (wasLocked && state === 'play') {
    state = 'pause';
    showPause();
  }
});
const joyEl = document.getElementById('joy'),
  knob = document.getElementById('knob'),
  joyZone = document.getElementById('joyzone');
joyZone.addEventListener('pointerdown', (e) => {
  if (joy.id !== null) return;
  joy.id = e.pointerId;
  joyZone.setPointerCapture(e.pointerId);
  joy.ox = e.clientX;
  joy.oy = e.clientY;
  const sr = stage.getBoundingClientRect();
  joyEl.style.left = e.clientX - sr.left - joyEl.offsetWidth / 2 + 'px';
  joyEl.style.top = e.clientY - sr.top - joyEl.offsetHeight / 2 + 'px';
  joyEl.style.bottom = 'auto';
  joyEl.classList.add('on');
  moveJoy(e);
});
joyZone.addEventListener('pointermove', (e) => {
  if (e.pointerId === joy.id) moveJoy(e);
});
const endJoy = (e) => {
  if (e.pointerId === joy.id) {
    joy.id = null;
    joy.x = joy.y = 0;
    joy.boost = false;
    knob.style.transform = '';
    joyEl.style.left = joyEl.style.top = joyEl.style.bottom = '';
    joyEl.classList.remove('on');
  }
};
joyZone.addEventListener('pointerup', endJoy);
joyZone.addEventListener('pointercancel', endJoy);
function moveJoy(e) {
  let dx = (e.clientX - joy.ox) / 48,
    dy = (e.clientY - joy.oy) / 48;
  const l = Math.hypot(dx, dy);
  joy.boost = l > 1.25;
  if (l > 1) {
    dx /= l;
    dy /= l;
  }
  joy.x = dx;
  joy.y = dy;
  knob.style.transform = `translate(${dx * 36}px,${dy * 36}px)`;
}
// si el equipo recibe un toque, se activan los controles táctiles aunque no se haya detectado al inicio
addEventListener(
  'touchstart',
  () => {
    if (!TOUCH) {
      TOUCH = true;
      document.body.classList.add('touch');
      if (state === 'play') $('touch').hidden = false;
    }
  },
  { passive: true },
);
// pausa automática al salir de la app o girar a vertical
document.addEventListener('visibilitychange', () => {
  if (document.hidden && state === 'play') {
    state = 'pause';
    showPause();
  }
});
function hold(id, set) {
  const b = document.getElementById(id);
  b.addEventListener('pointerdown', (e) => {
    e.preventDefault();
    set(true);
  });
  for (const ev of ['pointerup', 'pointercancel', 'pointerleave']) b.addEventListener(ev, () => set(false));
}
hold('tfl', (v) => (fireHeld[0] = v));
hold('tfr', (v) => (fireHeld[1] = v));
hold('tup', (v) => (touchUp = v));
hold('tturbo', (v) => (touchTurbo = v));
const tap = (id, fn) =>
  document.getElementById(id).addEventListener('pointerdown', (e) => {
    e.preventDefault();
    fn();
  });
tap('tmode', () => cycle());
tap('tmis', () => fireMissiles());
tap('tab', () => ability());
tap('tslash', () => slash());
tap('ttab', () => cycleLock());
tap('tgrab', () => {
  if (P.near) {
    const a = P.arms;
    grab(a[0].ammo / WEAP[a[0].w].mag <= a[1].ammo / WEAP[a[1].w].mag ? 0 : 1);
  }
});
function setMode(n) {
  if (CH === 3) {
    if (state === 'play') {
      P.target = n;
      updModes();
      t1Activate(n);
    }
    return;
  }
  if (
    state === 'play' &&
    P.target !== n &&
    P.beamT <= 0 &&
    (CH === 1 || P.slashT <= 0) &&
    !(CH === 1 && P.overT > 0)
  ) {
    if (CH === 2 && P.target === 0 && n === 1 && Math.hypot(P.vel.x, P.vel.z) > 22) titanDrift();
    P.mFrom = P.m;
    P.target = n;
    updModes();
    if (CH === 1) srModeFx(n);
  }
}
function cycle() {
  if (state !== 'play') return;
  if (CH === 3) {
    P.target = (P.target + 1) % 3;
    updModes();
    return;
  }
  setMode((P.target + 1) % 3);
}
