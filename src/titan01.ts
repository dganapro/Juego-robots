/**
 * TITÁN-01 · Mecha de asalto pesado (estética naval/industrial, núcleo de plasma central)
 * Lógica de juego independiente del motor: el motor implementa WorldPort y llama a update(dt, input).
 *
 *  Estados:  IDLE ─ MOVE ─┬─ RAM_CHARGE ──▶ RAM_BRAKE ──▶ MOVE
 *                         ├─ CANNON_DEPLOY ▶ CANNON_FIRE ▶ CANNON_RETRACT ▶ MOVE
 *                         ├─ OVERLOAD_SPINUP ▶ OVERLOAD_SLASH ▶ OVERHEAT ▶ MOVE
 *                         ├─ STAGGER (interrumpible solo por DEAD)
 *                         └─ DEAD
 */

// ───────────────────────────── Tipos base ─────────────────────────────
export interface Vec3 { x: number; y: number; z: number }
export const v3 = (x = 0, y = 0, z = 0): Vec3 => ({ x, y, z });
const add = (a: Vec3, b: Vec3, k = 1): Vec3 => ({ x: a.x + b.x * k, y: a.y + b.y * k, z: a.z + b.z * k });
const sub = (a: Vec3, b: Vec3): Vec3 => ({ x: a.x - b.x, y: a.y - b.y, z: a.z - b.z });
const len = (a: Vec3) => Math.hypot(a.x, a.y, a.z);
const lenXZ = (a: Vec3) => Math.hypot(a.x, a.z);
const norm = (a: Vec3): Vec3 => { const l = len(a) || 1; return { x: a.x / l, y: a.y / l, z: a.z / l }; };
const dot = (a: Vec3, b: Vec3) => a.x * b.x + a.y * b.y + a.z * b.z;
const clamp = (v: number, a: number, b: number) => Math.max(a, Math.min(b, v));
const lerp = (a: number, b: number, t: number) => a + (b - a) * t;

export type EnemyClass = 'minor' | 'elite' | 'boss';
export interface EnemyRef { id: string; position: Vec3; radius: number; cls: EnemyClass; shielded: boolean }
export interface DamageOpts { source: 'titan01'; kind: DamageKind; shieldBreak?: boolean; knockback?: Vec3 }
export type DamageKind = 'ram' | 'shockwave' | 'cannon' | 'slash' | 'contact';

/** Puerto hacia el motor (Unity, Three.js, Phaser…). Todo lo físico/visual sale por aquí. */
export interface WorldPort {
  enemiesInRadius(center: Vec3, radius: number): EnemyRef[];
  applyDamage(target: EnemyRef, amount: number, opts: DamageOpts): void;
  /** Destruye proyectiles enemigos que cumplan el predicado. Devuelve cuántos. */
  destroyEnemyProjectiles(pred: (pos: Vec3) => boolean): number;
  /** Distancia libre hasta un muro en esa dirección (Infinity si no hay). */
  wallDistance(from: Vec3, dir: Vec3, maxDist: number): number;
  emit(fx: FxEvent): void;
}

export type FxEvent =
  | { type: 'state'; from: TitanState; to: TitanState }
  | { type: 'coreRpm'; rpm: number; color: CoreColor }
  | { type: 'steamVents'; intensity: number }
  | { type: 'shockwave'; at: Vec3; radius: number; strength: number }
  | { type: 'ramTrail'; at: Vec3; speed: number }
  | { type: 'forearmCannons'; deployed: number }
  | { type: 'cannonPulse'; from: Vec3; dir: Vec3; range: number; halfAngle: number }
  | { type: 'slash360'; at: Vec3; radius: number }
  | { type: 'overheat'; seconds: number }
  | { type: 'hit'; amount: number; blocked: boolean };

export interface TitanInput {
  move: Vec3;          // dirección deseada en el plano XZ (magnitud 0–1), relativa al mundo
  aim: Vec3;           // dirección de mira normalizada
  ability1: boolean;   // Carga Naval (pulsar: inicia / pulsar otra vez: cancela)
  ability2: boolean;   // Cañón de Tormenta
  ability3: boolean;   // Sobrecarga Definitiva
}

// ───────────────────────────── Configuración ─────────────────────────────
export const TITAN01_CONFIG = {
  stats: { maxHp: 1200, armor: .25, moveSpeed: 24, accel: 9, turnRate: 10, radius: 2.6, mass: 40 },
  core: {
    max: 100, regenIdle: 14, regenMove: 9, regenDelay: .6,
    rpmBase: 1, rpmOverload: 3, rpmLerp: 6,
    criticalBelow: 20,                  // por debajo: estado CRÍTICO (salida de daño reducida)
  },
  damageOut: { base: 1, coreCriticalMul: .7, rpmBonusPerStep: .25 },   // rpm 3 ⇒ +50 %
  damageIn: { overheatMul: 1.5, staggerThreshold: 180, staggerTime: .6 },
  ram: {
    cooldown: 6, coreStart: 15, coreDrainPerSec: 18, maxDuration: 2.4,
    speedMul: 3,                        // +300 % en horizontal
    minorImmune: true, minorDamage: 90, eliteStopsCharge: true, eliteDamage: 160,
    brakeTime: .35, shockRadius: 16, shockDamage: 70, shockSpeedScale: .02, knockback: 22,
  },
  cannon: {
    cooldown: 8, coreCost: 30, deployTime: .3, fireTime: .9, pulses: 6, retractTime: .25,
    range: 120, halfAngleDeg: 28, pulseDamage: 55, shieldBreak: true, clearsProjectiles: true,
    moveMulWhileFiring: .35,
  },
  overload: {
    cooldown: 25, coreRequired: 70, spinupTime: .8, slashTime: .35,
    frontalInvulnDeg: 70,               // semiángulo del cono frontal invulnerable durante el despliegue
    slashRadius: 400, slashDamage: 900, bossMul: .35, eliteMul: 1, minorMul: 99,
    overheatTime: 3, overheatMoveMul: .5, steamPeak: 1,
  },
} as const;
export type Titan01Config = typeof TITAN01_CONFIG;

// ───────────────────────────── Núcleo de plasma ─────────────────────────────
export type CoreColor = 'cyan' | 'amber' | 'red' | 'white';
export class CoreReactor {
  energy: number; rpm: number; private regenWait = 0; locked = false;
  constructor(private cfg: Titan01Config['core']) { this.energy = cfg.max; this.rpm = cfg.rpmBase; }
  get ratio() { return this.energy / this.cfg.max; }
  get critical() { return this.energy < this.cfg.criticalBelow; }
  canSpend(n: number) { return !this.locked && this.energy >= n; }
  spend(n: number): boolean { if (!this.canSpend(n)) return false; this.energy -= n; this.regenWait = this.cfg.regenDelay; return true; }
  /** Drenaje continuo. Devuelve false si se vació. */
  drain(perSec: number, dt: number): boolean { this.energy = Math.max(0, this.energy - perSec * dt); this.regenWait = this.cfg.regenDelay; return this.energy > 0; }
  dumpAll() { const e = this.energy; this.energy = 0; this.regenWait = this.cfg.regenDelay; return e; }
  tick(dt: number, moving: boolean, targetRpm: number) {
    this.rpm = lerp(this.rpm, targetRpm, 1 - Math.exp(-this.cfg.rpmLerp * dt));
    if (this.locked) return;
    if ((this.regenWait -= dt) <= 0) this.energy = Math.min(this.cfg.max, this.energy + (moving ? this.cfg.regenMove : this.cfg.regenIdle) * dt);
  }
  color(state: TitanState): CoreColor {
    if (state === 'OVERHEAT') return 'red';
    if (state === 'OVERLOAD_SPINUP' || state === 'OVERLOAD_SLASH') return 'white';
    return this.critical ? 'amber' : 'cyan';
  }
}

// ───────────────────────────── Enfriamientos ─────────────────────────────
export type AbilityId = 'ram' | 'cannon' | 'overload';
export class Cooldowns {
  private t: Record<AbilityId, number> = { ram: 0, cannon: 0, overload: 0 };
  haste = 1;                                       // >1 acelera la recarga (power-ups)
  ready(id: AbilityId) { return this.t[id] <= 0; }
  remaining(id: AbilityId) { return Math.max(0, this.t[id]); }
  start(id: AbilityId, seconds: number) { this.t[id] = seconds; }
  tick(dt: number) { for (const k of Object.keys(this.t) as AbilityId[]) this.t[k] -= dt * this.haste; }
}

// ───────────────────────────── Máquina de estados ─────────────────────────────
export type TitanState = 'IDLE' | 'MOVE' | 'RAM_CHARGE' | 'RAM_BRAKE' | 'CANNON_DEPLOY' | 'CANNON_FIRE' | 'CANNON_RETRACT'
  | 'OVERLOAD_SPINUP' | 'OVERLOAD_SLASH' | 'OVERHEAT' | 'STAGGER' | 'DEAD';

interface StateDef { enter?(): void; update?(dt: number): void; exit?(): void; /** prioridad: solo un estado de prioridad ≥ puede interrumpir */ priority: number }

class StateMachine<S extends string> {
  current: S; time = 0;
  constructor(private defs: Record<S, StateDef>, initial: S, private onChange: (from: S, to: S) => void) { this.current = initial; }
  canEnter(next: S) { return this.defs[next].priority >= this.defs[this.current].priority; }
  go(next: S, force = false): boolean {
    if (next === this.current || (!force && !this.canEnter(next))) return false;
    const prev = this.current; this.defs[prev].exit?.(); this.current = next; this.time = 0; this.defs[next].enter?.(); this.onChange(prev, next); return true;
  }
  update(dt: number) { this.time += dt; this.defs[this.current].update?.(dt); }
}

// ───────────────────────────── TITÁN-01 ─────────────────────────────
export class Titan01 {
  readonly cfg: Titan01Config;
  hp: number; position: Vec3; velocity: Vec3 = v3(); facing: Vec3 = v3(0, 0, -1);
  readonly core: CoreReactor; readonly cd = new Cooldowns(); readonly fsm: StateMachine<TitanState>;
  private input: TitanInput = { move: v3(), aim: v3(0, 0, -1), ability1: false, ability2: false, ability3: false };
  private prevInput = { ...this.input };
  private ramDir = v3(0, 0, -1); private ramHit = new Set<string>(); private pulsesFired = 0; private staggerAccum = 0;
  private forearm = 0; private steam = 0;

  constructor(private world: WorldPort, spawn: Vec3, cfg: Titan01Config = TITAN01_CONFIG) {
    this.cfg = cfg; this.hp = cfg.stats.maxHp; this.position = { ...spawn }; this.core = new CoreReactor(cfg.core);
    const c = cfg;
    this.fsm = new StateMachine<TitanState>({
      IDLE: { priority: 0 },
      MOVE: { priority: 0 },

      // 1 · Carga Naval / Ariete
      RAM_CHARGE: {
        priority: 2,
        enter: () => { this.ramDir = norm(lenXZ(this.input.move) > .1 ? { ...this.input.move, y: 0 } : { ...this.facing, y: 0 }); this.ramHit.clear(); },
        update: dt => {
          const sp = c.stats.moveSpeed * c.ram.speedMul;
          this.velocity = { x: this.ramDir.x * sp, y: this.velocity.y, z: this.ramDir.z * sp };
          this.world.emit({ type: 'ramTrail', at: this.position, speed: sp });
          if (this.world.wallDistance(this.position, this.ramDir, c.stats.radius + sp * dt) < c.stats.radius + sp * dt) return void this.fsm.go('RAM_BRAKE');
          for (const e of this.world.enemiesInRadius(this.position, c.stats.radius + 1.5)) {
            if (this.ramHit.has(e.id)) continue; this.ramHit.add(e.id);
            const kb = { x: this.ramDir.x * c.ram.knockback, y: 6, z: this.ramDir.z * c.ram.knockback };
            if (e.cls === 'minor') this.world.applyDamage(e, this.dmgOut(c.ram.minorDamage), { source: 'titan01', kind: 'ram', knockback: kb });
            else { this.world.applyDamage(e, this.dmgOut(c.ram.eliteDamage), { source: 'titan01', kind: 'ram', knockback: kb }); if (c.ram.eliteStopsCharge) return void this.fsm.go('RAM_BRAKE'); }
          }
          if (!this.core.drain(c.ram.coreDrainPerSec, dt) || this.fsm.time >= c.ram.maxDuration || (this.fsm.time > .15 && this.pressed('ability1'))) this.fsm.go('RAM_BRAKE');
        },
      },
      RAM_BRAKE: {
        priority: 2,
        enter: () => {                                 // onda expansiva hidrodinámica de frenado
          const speed = lenXZ(this.velocity), k = 1 + speed * c.ram.shockSpeedScale, r = c.ram.shockRadius * k;
          for (const e of this.world.enemiesInRadius(this.position, r)) {
            const d = sub(e.position, this.position), f = 1 - clamp(len(d) / r, 0, 1);
            this.world.applyDamage(e, this.dmgOut(c.ram.shockDamage * k * (.4 + .6 * f)), { source: 'titan01', kind: 'shockwave', knockback: add(v3(0, 8 * f, 0), norm({ ...d, y: 0 }), c.ram.knockback * f) });
          }
          this.world.emit({ type: 'shockwave', at: this.position, radius: r, strength: k });
          this.cd.start('ram', c.ram.cooldown);
        },
        update: dt => { this.velocity.x *= Math.exp(-12 * dt); this.velocity.z *= Math.exp(-12 * dt); if (this.fsm.time >= c.ram.brakeTime) this.fsm.go('MOVE', true); },
      },

      // 2 · Cañón de Plasma de Tormenta
      CANNON_DEPLOY: {
        priority: 2,
        enter: () => { this.pulsesFired = 0; },
        update: () => { this.forearm = clamp(this.fsm.time / c.cannon.deployTime, 0, 1); if (this.fsm.time >= c.cannon.deployTime) this.fsm.go('CANNON_FIRE'); },
      },
      CANNON_FIRE: {
        priority: 2,
        update: () => {
          const due = Math.min(c.cannon.pulses, Math.floor(this.fsm.time / (c.cannon.fireTime / c.cannon.pulses)) + 1);
          while (this.pulsesFired < due) { this.firePulse(); this.pulsesFired++; }
          if (this.fsm.time >= c.cannon.fireTime) this.fsm.go('CANNON_RETRACT');
        },
      },
      CANNON_RETRACT: {
        priority: 2,
        enter: () => this.cd.start('cannon', c.cannon.cooldown),
        update: () => { this.forearm = 1 - clamp(this.fsm.time / c.cannon.retractTime, 0, 1); if (this.fsm.time >= c.cannon.retractTime) this.fsm.go('MOVE', true); },
      },

      // 3 · Espada de Plasma Hidrodinámica — Sobrecarga Definitiva
      OVERLOAD_SPINUP: {
        priority: 3,
        update: () => { this.steam = clamp(this.fsm.time / c.overload.spinupTime, 0, 1) * c.overload.steamPeak; if (this.fsm.time >= c.overload.spinupTime) this.fsm.go('OVERLOAD_SLASH'); },
      },
      OVERLOAD_SLASH: {
        priority: 3,
        enter: () => {
          const charge = this.core.dumpAll() / c.core.max;                    // el tajo consume todo el núcleo
          for (const e of this.world.enemiesInRadius(this.position, c.overload.slashRadius)) {
            const mul = e.cls === 'boss' ? c.overload.bossMul : e.cls === 'elite' ? c.overload.eliteMul : c.overload.minorMul;
            this.world.applyDamage(e, this.dmgOut(c.overload.slashDamage * charge * mul), { source: 'titan01', kind: 'slash', shieldBreak: true });
          }
          this.world.destroyEnemyProjectiles(p => len(sub(p, this.position)) < c.overload.slashRadius);
          this.world.emit({ type: 'slash360', at: this.position, radius: c.overload.slashRadius });
          this.cd.start('overload', c.overload.cooldown);
        },
        update: () => { if (this.fsm.time >= c.overload.slashTime) this.fsm.go('OVERHEAT', true); },
      },
      OVERHEAT: {
        priority: 2,                                                           // bloquea habilidades (prioridad 2) hasta enfriar
        enter: () => { this.core.locked = true; this.world.emit({ type: 'overheat', seconds: c.overload.overheatTime }); },
        update: () => { this.steam = .5 * (1 - this.fsm.time / c.overload.overheatTime); if (this.fsm.time >= c.overload.overheatTime) this.fsm.go('MOVE', true); },
        exit: () => { this.core.locked = false; this.steam = 0; },
      },

      STAGGER: { priority: 4, update: () => { if (this.fsm.time >= c.damageIn.staggerTime) this.fsm.go('MOVE', true); } },
      DEAD: { priority: 9, enter: () => { this.velocity = v3(); } },
    }, 'IDLE', (from, to) => this.world.emit({ type: 'state', from, to }));
  }

  // ── API pública ──
  get state(): TitanState { return this.fsm.current; }
  get forearmDeploy() { return this.forearm; }       // 0–1 para animar los antebrazos-cañón
  get steamIntensity() { return this.steam; }        // 0–1 para el vapor de las juntas
  cooldown(id: AbilityId) { return this.cd.remaining(id); }

  update(dt: number, input: TitanInput) {
    if (this.state === 'DEAD') return;
    this.prevInput = this.input; this.input = input;
    if (lenXZ(input.aim) > .01) this.facing = norm({ ...input.aim, y: 0 });
    this.cd.tick(dt);
    this.handleAbilityInput();
    this.fsm.update(dt);
    this.locomotion(dt);
    const s = this.state, moving = lenXZ(this.velocity) > 1;
    const overloading = s === 'OVERLOAD_SPINUP' || s === 'OVERLOAD_SLASH';
    this.core.tick(dt, moving, overloading ? this.cfg.core.rpmOverload : this.cfg.core.rpmBase);
    this.world.emit({ type: 'coreRpm', rpm: this.core.rpm, color: this.core.color(s) });
    if (this.steam > 0) this.world.emit({ type: 'steamVents', intensity: this.steam });
    this.staggerAccum = Math.max(0, this.staggerAccum - 120 * dt);
  }

  /** Daño entrante. `from` = posición del atacante (para la invulnerabilidad frontal). */
  takeDamage(amount: number, from: Vec3 | null, kind: DamageKind = 'contact', fromMinor = false): number {
    if (this.state === 'DEAD') return 0;
    const c = this.cfg, s = this.state;
    if (s === 'RAM_CHARGE' && fromMinor && kind === 'contact' && c.ram.minorImmune) return this.blocked();
    if ((s === 'OVERLOAD_SPINUP' || s === 'OVERLOAD_SLASH') && from) {
      const to = norm({ ...sub(from, this.position), y: 0 });
      if (dot(to, this.facing) >= Math.cos(c.overload.frontalInvulnDeg * Math.PI / 180)) return this.blocked();
    }
    let dmg = amount * (1 - c.stats.armor);
    if (s === 'OVERHEAT') dmg *= c.damageIn.overheatMul;
    this.hp = Math.max(0, this.hp - dmg);
    this.world.emit({ type: 'hit', amount: dmg, blocked: false });
    if (this.hp <= 0) { this.fsm.go('DEAD', true); return dmg; }
    if ((this.staggerAccum += dmg) >= c.damageIn.staggerThreshold && this.fsm.canEnter('STAGGER') && s !== 'OVERLOAD_SPINUP' && s !== 'OVERLOAD_SLASH' && s !== 'OVERHEAT' && s !== 'RAM_CHARGE') { this.staggerAccum = 0; this.fsm.go('STAGGER'); }
    return dmg;
  }

  // ── internos ──
  private blocked() { this.world.emit({ type: 'hit', amount: 0, blocked: true }); return 0; }
  private pressed(k: 'ability1' | 'ability2' | 'ability3') { return this.input[k] && !this.prevInput[k]; }
  private free() { const s = this.state; return s === 'IDLE' || s === 'MOVE'; }

  private handleAbilityInput() {
    const c = this.cfg;
    if (!this.free()) return;
    if (this.pressed('ability3') && this.cd.ready('overload') && this.core.energy >= c.overload.coreRequired && !this.core.locked) { this.fsm.go('OVERLOAD_SPINUP'); return; }
    if (this.pressed('ability2') && this.cd.ready('cannon') && this.core.spend(c.cannon.coreCost)) { this.fsm.go('CANNON_DEPLOY'); return; }
    if (this.pressed('ability1') && this.cd.ready('ram') && this.core.spend(c.ram.coreStart)) { this.fsm.go('RAM_CHARGE'); return; }
  }

  private dmgOut(base: number) {
    const c = this.cfg.damageOut;
    return base * c.base * (this.core.critical ? c.coreCriticalMul : 1) * (1 + (this.core.rpm - 1) * c.rpmBonusPerStep);
  }

  private firePulse() {
    const c = this.cfg.cannon, half = c.halfAngleDeg * Math.PI / 180, cos = Math.cos(half), dir = this.facing;
    const inCone = (p: Vec3) => { const d = sub(p, this.position), l = len(d); return l < c.range && l > 0 && dot(norm(d), dir) >= cos; };
    for (const e of this.world.enemiesInRadius(this.position, c.range)) if (inCone(e.position))
      this.world.applyDamage(e, this.dmgOut(c.pulseDamage), { source: 'titan01', kind: 'cannon', shieldBreak: c.shieldBreak, knockback: add(v3(), dir, 6) });
    if (c.clearsProjectiles) this.world.destroyEnemyProjectiles(inCone);
    this.world.emit({ type: 'cannonPulse', from: this.position, dir, range: c.range, halfAngle: half });
    this.world.emit({ type: 'forearmCannons', deployed: 1 });
  }

  private locomotion(dt: number) {
    const s = this.state, c = this.cfg;
    if (s === 'RAM_CHARGE' || s === 'RAM_BRAKE' || s === 'DEAD') { this.position = add(this.position, this.velocity, dt); return; }
    let mul = 1;
    if (s === 'CANNON_DEPLOY' || s === 'CANNON_FIRE' || s === 'CANNON_RETRACT') mul = c.cannon.moveMulWhileFiring;
    else if (s === 'OVERLOAD_SPINUP' || s === 'OVERLOAD_SLASH' || s === 'STAGGER') mul = 0;
    else if (s === 'OVERHEAT') mul = c.overload.overheatMoveMul;
    const want = { x: this.input.move.x * c.stats.moveSpeed * mul, y: this.velocity.y, z: this.input.move.z * c.stats.moveSpeed * mul };
    const k = 1 - Math.exp(-c.stats.accel * dt);
    this.velocity = { x: lerp(this.velocity.x, want.x, k), y: want.y, z: lerp(this.velocity.z, want.z, k) };
    this.position = add(this.position, this.velocity, dt);
    if (this.free()) this.fsm.go(lenXZ(this.velocity) > .5 ? 'MOVE' : 'IDLE');
  }
}
