class_name WeaponSystem
extends Node3D
## Armas del GV-3 y apuntado asistido.
## · Primaria: ráfaga de alta cadencia con calor (sobrecalentamiento = bloqueo).
## · Secundaria: cañón pesado con daño en área, empuje y hit-stop.
## · Apuntado suave: elige el enemigo más alineado dentro de un cono y desvía
##   unos grados la trayectoria hacia su posición futura. El jugador sigue apuntando.
## · Fijación (lock_on): mantiene el blanco y la cámara lo sigue con suavidad.
## · Etapa 3 · TEMPERATURA única (0–100): la suben ráfaga, cañón, Quick Boost y salva.
##   A 100 = sobrecalentado: sin armas ni salva hasta enfriar y el boost cuesta más.
## · Etapa 3 · SALVA AÉREA (X / cruceta ↑): misiles en parábola que convergen en el
##   blanco o en una zona frente al mecha. Con Temperatura ≥ 75 % la misma tecla hace
##   la PURGA TÉRMICA: onda de calor alrededor que daña y rompe, y vacía la Temperatura.
## · Etapa 3 · RETROCESO FÍSICO: cada soporte de arma retrocede en su eje, cabecea y
##   vuelve con un resorte amortiguado (rápido en la ráfaga, largo en el cañón,
##   alterno en las bocas dobles del vehículo).

signal heat_changed(heat: float, overheated: bool)
signal secondary_changed(ready_ratio: float)
signal target_changed(target: Node3D, hard_lock: bool)
signal fired(heavy: bool)
## E18 · Cada fogonazo propio, también el del segundo brazo: boca, dirección, color y si bota casquillo.
signal muzzle_fired(muzzle: Node3D, dir: Vector3, heavy: bool, color: Color, shell: bool)
## Salva aérea lanzada (n.º de misiles).
signal salvo_fired(count: int)
## Purga térmica: calor liberado (0–100) y enemigos alcanzados.
signal purged(heat_released: float, hits: int)
## Temperatura cruzó un umbral: 0 = normal · 1 = zona de purga (≥ 75) · 2 = sobrecalentado.
signal heat_zone_changed(zone: int)
## Fijación múltiple: cambió la lista de blancos marcados (0 = soltada o cancelada).
signal marks_changed(count: int)

@export_group("Multiplicadores (mejoras)")
@export var primary_damage_mult: float = 1.0
@export var primary_rate_mult: float = 1.0
@export var secondary_damage_mult: float = 1.0
@export var secondary_cooldown_mult: float = 1.0
## Piezas: misiles teledirigidos extra que salen con cada disparo del cañón
## (arma simultánea) y reducción de calor de la ráfaga.
@export var missile_count: int = 0
@export var missile_damage: float = 38.0
@export var heat_mult: float = 1.0

@export_group("Primaria")
@export var primary_rate_robot: float = 11.0       # disparos/s en Modo Robot
@export var primary_rate_jet: float = 8.0
@export var primary_damage: float = 14.0
@export var primary_speed: float = 340.0
@export var primary_spread_deg: float = 0.7
@export var primary_heat_per_shot: float = 3.0
@export var primary_knockback: float = 1.5
@export var heat_cooldown: float = 30.0            # calor/s que se disipa
@export var heat_cooldown_delay: float = 0.3       # s sin disparar antes de enfriar
@export var overheat_recover_at: float = 35.0       # vuelve a disparar bajo este calor
@export var primary_color: Color = Color(1.0, 0.78, 0.35)

@export_group("Secundaria")
@export var secondary_damage: float = 150.0
@export var secondary_speed: float = 175.0
@export var secondary_cooldown: float = 1.4
@export var secondary_splash: float = 7.0
@export var secondary_knockback: float = 32.0
@export var secondary_recoil: float = 7.0
@export var secondary_color: Color = Color(0.45, 0.85, 1.0)

@export_group("Temperatura")
## Calor que añade cada fuente a la Temperatura única (antes solo la ráfaga).
@export var secondary_heat: float = 14.0
@export var boost_heat: float = 10.0
@export var salvo_heat: float = 30.0
## Desde esta Temperatura la tecla de salva hace la purga térmica.
@export var purge_threshold: float = 75.0
## Sobrecalentado: el Quick Boost cuesta este múltiplo de energía.
@export var overheat_boost_cost_mult: float = 1.6

@export_group("Salva aérea")
@export var salvo_count: int = 8
@export var salvo_cooldown: float = 6.0
@export var salvo_damage: float = 46.0
@export var salvo_splash: float = 5.0
## Separación entre misiles de la salva (s): sale en racimo, no de golpe.
@export var salvo_interval: float = 0.05
## Sin blanco, la salva converge en un punto a esta distancia (dentro del punto de mira).
@export var salvo_zone_min: float = 35.0
@export var salvo_zone_max: float = 90.0

@export_group("Purga térmica")
@export var purge_radius: float = 15.0
## Daño a Temperatura 100 (escala con el calor liberado).
@export var purge_damage: float = 150.0
@export var purge_cooldown: float = 1.0

@export_group("Apuntado asistido")
@export var max_range: float = 420.0
@export var soft_lock_cone_deg: float = 9.0
@export var soft_lock_range: float = 260.0
## Corrección angular máxima hacia el blanco suave. El jugador debe apuntar
## dentro del cono; la asistencia solo cierra los últimos grados.
@export_range(0.0, 15.0) var soft_max_correction_deg: float = 6.0
@export var hard_lock_cone_deg: float = 55.0
@export var hard_lock_range: float = 320.0
@export_range(0.0, 60.0) var hard_max_correction_deg: float = 30.0

var heat: float = 0.0
var overheated: bool = false
var target: Node3D = null
var hard_lock: bool = false
var aim_point: Vector3 = Vector3.ZERO

var _mecha: MechaController
var _primary_cd: float = 0.0
var _secondary_cd: float = 0.0
var _since_shot: float = 99.0
var _muzzles: Dictionary[StringName, Node3D] = {}
var _reacquire_t: float = 0.0
var _aim_query: PhysicsRayQueryParameters3D
# Salva / purga
var _salvo_cd: float = 0.0
var _purge_cd: float = 0.0
# E14 · Fijación múltiple: mantener la salva marca blancos; al soltar, los misiles se reparten.
const MARK_DELAY: float = 0.22
const MARK_STEP: float = 0.075
const MARK_CONE_DEG: float = 38.0
const MARK_RANGE: float = 200.0
var marks: Array[Node3D] = []
var _mark_t: float = -1.0          # < 0 = tecla suelta
var _salvo_marks: Array[Node3D] = []
var _held_for: float = 0.0
## Celular: el botón SALVA mantenido marca igual que la tecla (TouchControls).
var touch_mark: bool = false
var _aim_override_dir: Vector3 = Vector3.FORWARD
var _aim_override_ticks: int = 0
var _aim_override_dist: float = 0.0
var _salvo_left: int = 0
var _salvo_t: float = 0.0
var _salvo_target: Node3D = null
var _salvo_zone: Node3D = null
var _heat_zone: int = 0
## Lo asigna el HUD: con el hangar abierto la cruceta ↑ elige carta, no dispara.
var salvo_blocked: Callable = Callable()
# Retroceso físico: soporte → {node, base, axis, barrel, barrel_base, off, vel, rot, rot_vel, k, c}
var _recoil: Dictionary = {}
const BARREL_NAMES: PackedStringArray = ["Rifle", "Cannon", "JetGun"]
## Perfiles de retroceso: distancia (m), cabeceo (°), rigidez y amortiguación del resorte.
const RECOIL: Dictionary = {
	"primary":   {"dist": 0.32, "rot": 4.0,  "k": 900.0, "c": 34.0, "barrel": 0.18},
	"secondary": {"dist": 0.95, "rot": 16.0, "k": 260.0, "c": 18.0, "barrel": 0.55},
	"turret":    {"dist": 0.16, "rot": 0.8,  "k": 700.0, "c": 34.0, "barrel": 0.0},
	"vehicle":   {"dist": 0.45, "rot": 2.5,  "k": 700.0, "c": 30.0, "barrel": 0.25},
	"salvo":     {"dist": 0.25, "rot": -6.0, "k": 320.0, "c": 20.0, "barrel": 0.0},
	# M-9: artillería de hombro. Patada larga, cabeceo fuerte y retorno lento amortiguado.
	"artillery": {"dist": 1.6, "rot": 24.0, "k": 140.0, "c": 13.0, "barrel": 0.9},
}

## Re-búsqueda del blanco suave a 10 Hz (antes: recorrer el grupo en cada tick).
const REACQUIRE_INTERVAL: float = 0.1
const BLOCKING_STATES: Array[StringName] = [&"Stagger", &"Transform", &"MeleeAttack", &"FullBurst"]
## (La forma vehículo dispara con sus propias bocas JetMuzzle_L/R.)

func _ready() -> void:
	_mecha = get_parent() as MechaController
	# Los hijos están listos antes que el mecha: se enlaza cuando él termina.
	_mecha.chassis_changed.connect(func(_d: ChassisData) -> void: _bind_muzzles())
	_mecha.ready.connect(_bind_muzzles, CONNECT_ONE_SHOT)

## Vuelve a buscar las bocas de las armas (al cambiar de chasis cambia el Visual).
func _bind_muzzles() -> void:
	_muzzles.clear()
	_reset_recoil()
	_recoil.clear()
	_spinners.clear()
	_spinners_vehicle.clear()
	_mounts.clear()
	var vis := _mecha.get_node("Visual") as Node3D
	for form: int in BATTERIES:
		for list: Array in BATTERIES[form]:
			for n: StringName in list:
				var m := vis.find_child(String(n), true, false) as Node3D
				if m != null and not _muzzles.has(n):
					_muzzles[n] = m
					_register_recoil(n, m)
					_mounts[n] = _mecha.guns.of(m)
	for n: StringName in SHOULDER_GUNS:
		var sm := vis.find_child(String(n), true, false) as Node3D
		if sm != null:
			_muzzles[n] = sm
			_register_recoil(n, sm)
	for sp: Node in vis.find_children("MinigunBarrels_*", "Node3D", true, false):
		(_spinners if (_mecha.robot_form != null and _mecha.robot_form.is_ancestor_of(sp)) else _spinners_vehicle).append(sp as Node3D)
	_salvo_pods.clear()
	for i: int in 3:
		var pre: String = ["", "Jet", "Heli"][i]
		var pods: Array[Node3D] = []
		for sn: String in ["SalvoOrigin", "SalvoOrigin_L", "SalvoOrigin_R"]:
			var pod := vis.find_child(pre + sn, true, false) as Node3D
			if pod != null:
				pods.append(pod)
		_salvo_pods.append(pods)
	var pack := _mecha.get_node("Visual").find_child("Backpack", true, false) as Node3D
	if pack != null:
		_recoil[&"Backpack"] = _recoil_entry(pack, Vector3.DOWN, null)

func _process(delta: float) -> void:
	_update_recoil(delta)
	# Miniguns (M-9): los cañones giran al disparar y frenan poco a poco.
	if not _spinners.is_empty():
		_spin_rate = move_toward(_spin_rate, 0.0, delta * 18.0)
		for sp: Node3D in _spinners + _spinners_vehicle:
			if is_instance_valid(sp):
				sp.rotate_y(_spin_rate * delta)

## E9 · Baterías por forma [primaria, secundaria]: las bocas que existen en el modelo, en orden de
## disparo. Dispara la siguiente que de verdad pueda apuntar al blanco.
enum Form { ROBOT, VEHICLE, HELI }
const BATTERIES: Dictionary = {
	Form.ROBOT: [[&"Muzzle_Primary", &"Muzzle_PrimaryB"], [&"Muzzle_Secondary"]],
	Form.VEHICLE: [[&"JetMuzzle_L", &"JetMuzzle_R", &"JetMuzzle_L2", &"JetMuzzle_R2", &"JetMuzzle_L3", &"JetMuzzle_R3", &"JetMuzzle_Arm"], [&"JetMuzzle_Cannon"]],
	Form.HELI: [[&"HeliMuzzle_L", &"HeliMuzzle_R"], [&"HeliMuzzle_Cannon"]],
}
## Torretas de hombro del TITÁN-01: la andanada sale de sus seis tubos.
const SHOULDER_GUNS: Array[StringName] = [&"ShoulderMuzzle_L1", &"ShoulderMuzzle_R1", &"ShoulderMuzzle_L2", &"ShoulderMuzzle_R2", &"ShoulderMuzzle_L3", &"ShoulderMuzzle_R3"]
## El arma está "en el blanco" a menos de esto; el disparo nunca se aparta más de MAX_OFF_AXIS del cañón.
const ALIGNED: float = 0.12
const MAX_OFF_AXIS: float = 0.12
## Espera máxima a que el brazo suba o la torreta gire (s). Después dispara por donde mire el cañón.
const ARM_WAIT: float = 0.4
const TURRET_WAIT: float = 1.4
## Un toque corto del gatillo se guarda este tiempo mientras el arma termina de apuntar.
const TRIGGER_BUFFER: float = 0.45
var _mounts: Dictionary = {}              # boca → soporte de GunAim ({} = brazo)
var _salvo_pods: Array = []               # por forma: marcadores con −Z hacia afuera y meta "tubes"
var _bat_i: int = 0
var _last_primary: StringName = &"Muzzle_Primary"
var _wait: Array[float] = [0.0, 0.0]      # [primaria, secundaria] s esperando a que el arma apunte
var _trigger: Array[float] = [0.0, 0.0]
var _held: Array[bool] = [false, false]

var _spinners: Array[Node3D] = []
var _spinners_vehicle: Array[Node3D] = []
var _spin_rate: float = 0.0
var _primary_b: bool = false

func minigun_spin() -> float:
	return _spin_rate

func _dual_primary() -> bool:
	return _mecha.chassis != null and _mecha.chassis.dual_primary and _muzzles.has(&"Muzzle_PrimaryB")

func _physics_process(delta: float) -> void:
	_primary_cd -= delta
	_salvo_cd = maxf(_salvo_cd - delta, 0.0)
	_purge_cd = maxf(_purge_cd - delta, 0.0)
	_forced_t = maxf(_forced_t - delta, 0.0)
	_tick_salvo(delta)
	if _secondary_cd > 0.0:
		_secondary_cd -= delta
		secondary_changed.emit(1.0 - clampf(_secondary_cd / (secondary_cooldown * secondary_cooldown_mult), 0.0, 1.0))
	_cool(delta)
	if not _mecha.alive:
		_set_target(null, false)
		return
	_update_aim()
	if _mecha.input.just_pressed(InputSetup.LOCK_ON):
		if hard_lock:
			_set_target(target, false)
		elif target != null:
			_set_target(target, true)
	_update_salvo_key(delta)
	if not _can_fire():
		_dual_t = 0.0
		dual_firing = false
		_trigger = [0.0, 0.0]
		_wait = [0.0, 0.0]
		return
	# Con espada y escudo los clics son del Loadout; la salva y la purga siguen disponibles.
	if _mecha.loadout.blade_active():
		_trigger = [0.0, 0.0]
		_wait = [0.0, 0.0]
	else:
		_pull(0, InputSetup.FIRE_PRIMARY, _primary_cd, delta)
		_pull(1, InputSetup.FIRE_SECONDARY, _secondary_cd, delta)
	_update_dual(delta)

# E17 · Fuego doble: con los dos gatillos, el otro brazo no espera al cañón: dispara ráfaga.
## En celular (un pulgar para los dos botones) entra solo tras mantener ATAQUE, si no hay calor de sobra.
const DUAL_DELAY: float = 0.15
const DUAL_TOUCH_DELAY: float = 0.8
const DUAL_TOUCH_HEAT: float = 60.0
const DUAL_RATE: float = 0.6         # cadencia del otro brazo respecto a la ráfaga
const DUAL_DAMAGE: float = 0.85
const DUAL_SPREAD: float = 1.8       # disparar con los dos brazos abre la dispersión
const DUAL_BARREL_REST: float = 0.35 # el cañón se recupera de su tiro pesado antes de la ráfaga
var dual_firing: bool = false
var touch_layout: bool = false
var dual_shots: int = 0
var _dual_t: float = 0.0
var _off_cd: float = 0.0

func _update_dual(delta: float) -> void:
	_off_cd -= delta
	var a: bool = _mecha.input.pressed(InputSetup.FIRE_PRIMARY)
	var both: bool = a and _mecha.input.pressed(InputSetup.FIRE_SECONDARY)
	var auto: bool = a and touch_layout and heat < DUAL_TOUCH_HEAT
	if not (both or auto) or overheated or form() != Form.ROBOT or _mecha.loadout.blade_active():
		_dual_t = 0.0
		dual_firing = false
		return
	_dual_t += delta
	dual_firing = _dual_t >= (DUAL_DELAY if both else DUAL_TOUCH_DELAY)
	if not dual_firing or _off_cd > 0.0:
		return
	var n: StringName = _off_muzzle()
	if n == &"":
		return
	if n == &"Muzzle_Secondary" and secondary_cooldown * secondary_cooldown_mult - _secondary_cd < DUAL_BARREL_REST:
		return
	var mz: Node3D = _muzzles[n]
	var axis: Vector3 = barrel_axis(mz)
	var want: Vector3 = _assisted_direction(mz.global_position, primary_speed)
	_mecha.aim_hold_time = maxf(_mecha.aim_hold_time, 0.3)
	if axis.angle_to(want) > ALIGNED * 2.0:
		return   # ese brazo todavía sube
	_fire_off_hand(n, mz, axis, want)

## La otra arma: el brazo del cañón o, con miniguns gemelas, la que no acaba de disparar.
func _off_muzzle() -> StringName:
	var live: Array = _live_muzzles(BATTERIES[Form.ROBOT][0])
	if live.size() > 1:
		return live[1] if live[0] == _last_primary else live[0]
	if _mecha.chassis != null and _mecha.chassis.heavy_artillery:
		return &""
	return &"Muzzle_Secondary" if not _live_muzzles([&"Muzzle_Secondary"]).is_empty() else &""

func _fire_off_hand(n: StringName, mz: Node3D, axis: Vector3, want: Vector3) -> void:
	_off_cd = 1.0 / (primary_rate_robot * primary_rate_mult * DUAL_RATE)
	dual_shots += 1
	var from_cannon: bool = n == &"Muzzle_Secondary"
	var col: Color = secondary_color if from_cannon else primary_color
	var shape: String = gun_shape(1 if from_cannon else 0)
	if shape == "shell":
		shape = ""   # la ráfaga del cañón usa munición ligera
	var dir: Vector3 = _apply_spread(along_barrel(axis, want), primary_spread_deg * DUAL_SPREAD * (1.0 + heat / 100.0))
	Projectile.fire(_mecha, mz.global_position, dir, primary_speed, {
		"damage": primary_damage * primary_damage_mult * _gun_affinity() * DUAL_DAMAGE, "knockback": primary_knockback,
		"mask": CollisionLayers.PLAYER_PROJECTILE_MASK, "color": col, "size": 0.28, "length": 5.0,
		"lifetime": max_range / primary_speed, "shape": shape})
	add_heat(primary_heat_per_shot)
	FX.muzzle_flash(mz.global_position, dir, col, false)
	muzzle_fired.emit(mz, dir, false, col, shape == "")
	if shape == "":
		_primary_b = from_cannon or String(n).ends_with("B")
		_eject_casing(mz.global_position, axis)
	_mecha.play_sfx(&"SFX_FirePrimary", 0.06, -5.0, primary_pitch() * 0.9)
	_mecha.camera_rig.impulse(Vector3(randf_range(-0.02, 0.02), 0.01, 0.06))
	kick_recoil(n, "primary")
	_mecha.notify_fire(false)

## Tecla de salva: toque = todos al blanco · mantener = marca enemigos y al soltar se reparten.
## También funciona en mitad de un combo de espada, sin cortarlo.
func _update_salvo_key(delta: float) -> void:
	var blocked: bool = salvo_blocked.is_valid() and salvo_blocked.call()
	var ready: bool = _can_fire() or _mecha.state_machine.current_name() == &"MeleeAttack"
	if blocked or not ready:
		clear_marks()
		return
	var tapped: bool = _mecha.input.just_pressed(InputSetup.SALVO)
	if tapped and can_purge():
		use_salvo()   # la purga sale al pulsar, también sobrecalentado
		return
	if overheated:
		clear_marks()
		return
	if tapped:
		if _salvo_cd <= 0.0 and _salvo_left <= 0:
			_mark_t = 0.0
			_held_for = 0.0
	if touch_mark and _mark_t < 0.0 and _salvo_cd <= 0.0 and _salvo_left <= 0 and not can_purge():
		_mark_t = MARK_DELAY
	if _mark_t < 0.0:
		return
	if not (_mecha.input.pressed(InputSetup.SALVO) or touch_mark):
		_mark_t = -1.0
		use_salvo()
		return
	_mark_t += delta
	_held_for += delta
	if is_shuriken_salvo():
		_mecha.aim_hold_time = maxf(_mecha.aim_hold_time, 0.3)   # sube los antebrazos mientras mantiene
	if _mark_t < MARK_DELAY:
		return
	_prune_marks()
	var next: float = MARK_DELAY + MARK_STEP * float(marks.size() + 1)
	if marks.size() < _salvo_n() and _mark_t >= next:
		var e: Node3D = _next_mark()
		if e != null:
			marks.append(e)
			marks_changed.emit(marks.size())
			if not _mecha.is_ai:
				_mecha.play_sfx(&"SFX_TfLock", 0.02, -9.0, 1.9 + 0.08 * float(marks.size()))
		else:
			_mark_t = next   # nadie más a la vista: sigue mirando

func clear_marks() -> void:
	_mark_t = -1.0
	touch_mark = false
	if not marks.is_empty():
		marks.clear()
		marks_changed.emit(0)

func is_marking() -> bool:
	return _mark_t >= MARK_DELAY

func _prune_marks() -> void:
	var n: int = marks.size()
	for i: int in range(n - 1, -1, -1):
		if not is_instance_valid(marks[i]) or (marks[i].has_method(&"is_targetable") and not marks[i].call(&"is_targetable")):
			marks.remove_at(i)
	if marks.size() != n:
		marks_changed.emit(marks.size())

func _next_mark() -> Node3D:
	var origin: Vector3 = _mecha.camera_rig.get_aim_origin()
	var dir: Vector3 = _mecha.camera_rig.get_aim_direction()
	var best: Node3D = null
	var best_s: float = INF
	for e: Node3D in EnemyRegistry.all(get_tree()):
		if not is_instance_valid(e) or marks.has(e):
			continue
		var to: Vector3 = _target_point(e) - origin
		var s: float = rad_to_deg(dir.angle_to(to)) + to.length() * 0.12
		if s < best_s and _is_valid_target(e, origin, dir, MARK_CONE_DEG, MARK_RANGE):
			best_s = s
			best = e
	return best

## Gatillo i (0 primaria, 1 secundaria): levanta el arma, espera a que apunte y dispara.
func _pull(i: int, action: StringName, cd: float, delta: float) -> void:
	var held: bool = _mecha.input.pressed(action)
	if held and not _held[i]:
		_trigger[i] = TRIGGER_BUFFER          # tiro pendiente hasta que salga (o caduque)
	elif not held:
		_trigger[i] = maxf(_trigger[i] - delta, 0.0)
	_held[i] = held
	if (not held and _trigger[i] <= 0.0) or overheated:
		_wait[i] = 0.0
		return
	if cd > 0.0:
		return
	_mecha.aim_hold_time = maxf(_mecha.aim_hold_time, 0.3)
	if _aim_override_ticks > 0:
		_aim_override_ticks = maxi(_aim_override_ticks, 2)   # la puntería táctil dura hasta que sale el tiro
	var shot: Dictionary = _pick(i == 0, primary_speed if i == 0 else secondary_speed)
	if shot.is_empty():
		return
	if float(shot.angle) > ALIGNED:
		_wait[i] += delta
		var g: Dictionary = shot.mount
		var slewing: bool = _wait[i] < ARM_WAIT if g.is_empty() else (_wait[i] < TURRET_WAIT and not GunAim.settled(g))
		if slewing:
			return
	_trigger[i] = 0.0
	if i == 0:
		_fire_primary(shot)
	else:
		_fire_secondary(shot)

func _can_fire() -> bool:
	return not BLOCKING_STATES.has(_mecha.state_machine.current_name())

func _cool(delta: float) -> void:
	_since_shot += delta
	if heat <= 0.0 or (_since_shot < heat_cooldown_delay and not overheated):
		return
	heat = maxf(heat - heat_cooldown * delta, 0.0)
	if overheated and heat <= overheat_recover_at:
		overheated = false
	heat_changed.emit(heat, overheated)
	_update_heat_zone()

# =====================================================================
# Apuntado
# =====================================================================
func _update_aim() -> void:
	var origin: Vector3 = _mecha.camera_rig.get_aim_origin()
	var dir: Vector3 = _mecha.camera_rig.get_aim_direction()
	# Esquema táctil MOBA: apuntado manual (arrastrar y soltar) durante unos ticks.
	var override: bool = _aim_override_ticks > 0
	if override:
		_aim_override_ticks -= 1
		origin = _mecha.global_position + Vector3.UP * 2.0
		dir = _aim_override_dir
	var space := get_world_3d().direct_space_state
	if _aim_query == null:
		_aim_query = PhysicsRayQueryParameters3D.create(origin, origin + dir * max_range, CollisionLayers.AIM_MASK, [_mecha.get_rid()])
	else:
		_aim_query.from = origin
		_aim_query.to = origin + dir * max_range
	var hit: Dictionary = space.intersect_ray(_aim_query)
	aim_point = hit.position if not hit.is_empty() else origin + dir * max_range
	if override and _aim_override_dist > 0.0 and origin.distance_to(aim_point) > _aim_override_dist:
		aim_point = origin + dir * _aim_override_dist

	# Con fijación: conservar el blanco mientras siga dentro del cono amplio
	if not is_instance_valid(target):   # un blanco liberado (transporte, baliza) no se puede pasar a una función tipada
		target = null
	if hard_lock and _is_valid_target(target, origin, dir, hard_lock_cone_deg, hard_lock_range):
		return
	_reacquire_t -= get_physics_process_delta_time()
	if _reacquire_t > 0.0 and (target == null or _is_valid_target(target, origin, dir, soft_lock_cone_deg * 1.5, soft_lock_range)):
		return
	_reacquire_t = REACQUIRE_INTERVAL
	var best: Node3D = null
	var best_score: float = INF
	for enemy: Node3D in EnemyRegistry.all(get_tree()):
		if not _is_valid_target(enemy, origin, dir, soft_lock_cone_deg, soft_lock_range):
			continue
		var to: Vector3 = _target_point(enemy) - origin
		var score: float = rad_to_deg(dir.angle_to(to)) + to.length() * 0.01
		if score < best_score:
			best_score = score
			best = enemy
	_set_target(best, false)

## Esquema táctil MOBA: apunta hacia 'dir' (horizontal, mundo) durante 'ticks' de
## física, desde el pecho del mecha. distance > 0 = punto de impacto a esa distancia
## (salvas de área). No cambia la fijación dura ni la cámara.
func set_aim_override(dir: Vector3, ticks: int = 10, distance: float = 0.0) -> void:
	if dir.length() < 0.0001:
		return
	_aim_override_dir = dir.normalized()
	_aim_override_ticks = maxi(ticks, 1)
	_aim_override_dist = maxf(distance, 0.0)

func has_aim_override() -> bool:
	return _aim_override_ticks > 0

func aim_override_dir() -> Vector3:
	return _aim_override_dir

## Fijación dura sobre un enemigo concreto (tocar al enemigo en pantalla).
func lock_onto(enemy: Node3D) -> bool:
	if not is_instance_valid(enemy) or (enemy.has_method(&"is_targetable") and not enemy.call(&"is_targetable")):
		return false
	_set_target(enemy, true)
	return true

## Botón de cambio de blanco: sin fijación fija el actual; con fijación pasa al
## siguiente enemigo válido (por ángulo). Si no hay otro, suelta la fijación.
func cycle_lock() -> Node3D:
	if not hard_lock:
		if target != null:
			_set_target(target, true)
		return target
	var origin: Vector3 = _mecha.camera_rig.get_aim_origin()
	var dir: Vector3 = _mecha.camera_rig.get_aim_direction()
	var cands: Array[Node3D] = []
	for e: Node3D in EnemyRegistry.all(get_tree()):
		if _is_valid_target(e, origin, dir, hard_lock_cone_deg, hard_lock_range):
			cands.append(e)
	cands.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return dir.angle_to(_target_point(a) - origin) < dir.angle_to(_target_point(b) - origin))
	var i: int = cands.find(target)
	var next: Node3D = null
	for k: int in range(1, cands.size() + 1):
		var c: Node3D = cands[(i + k) % cands.size()] if i >= 0 else cands[k - 1]
		if c != target:
			next = c
			break
	_set_target(next, next != null)
	return next

## Recarga del cañón (0 = recién disparado, 1 = listo).
func secondary_ready_ratio() -> float:
	return 1.0 - clampf(_secondary_cd / maxf(secondary_cooldown * secondary_cooldown_mult, 0.01), 0.0, 1.0)

func _is_valid_target(enemy: Node3D, origin: Vector3, dir: Vector3, cone_deg: float, max_dist: float) -> bool:
	if not is_instance_valid(enemy):
		return false
	if enemy.has_method(&"is_targetable") and not enemy.call(&"is_targetable"):
		return false
	var point: Vector3 = _target_point(enemy)
	var to: Vector3 = point - origin
	if to.length() > max_dist or rad_to_deg(dir.angle_to(to)) > cone_deg:
		return false
	var los := PhysicsRayQueryParameters3D.create(origin, point, CollisionLayers.SCENERY, [_mecha.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(los).is_empty()

func _target_point(enemy: Node3D) -> Vector3:
	return enemy.call(&"get_aim_point") if enemy.has_method(&"get_aim_point") else enemy.global_position

func _set_target(new_target: Node3D, lock: bool) -> void:
	if new_target == target and lock == hard_lock:
		return
	target = new_target
	hard_lock = lock and new_target != null
	_mecha.camera_rig.lock_target = target if hard_lock else null
	target_changed.emit(target, hard_lock)

## Punto al que irá el disparo (mira + asistencia): hacia ahí apuntan brazos y torretas.
func fire_point() -> Vector3:
	var chest: Vector3 = _mecha.global_position + Vector3.UP * (_mecha.chassis.height if _mecha.chassis != null else 8.0) * 0.7
	if _forced_t > 0.0:
		return _forced_aim
	var far: float = chest.distance_to(_target_point(target) if is_instance_valid(target) else aim_point)
	return chest + _assisted_direction(chest, primary_speed) * maxf(far, 1.0)

var _forced_aim: Vector3 = Vector3.ZERO
var _forced_t: float = 0.0
## Las habilidades (Full Burst, cañón de riel) apuntan las armas a su propio blanco.
func force_aim(point: Vector3, seconds: float) -> void:
	_forced_aim = point
	_forced_t = seconds
	_mecha.aim_hold_time = maxf(_mecha.aim_hold_time, seconds)

## Eje real del cañón en el mundo (−Z del soporte, sin el cabeceo del retroceso).
func barrel_axis(muzzle: Node3D) -> Vector3:
	var mount := muzzle.get_parent() as Node3D
	var local: Vector3 = muzzle.get_meta(&"axis", muzzle.position)
	var b: Basis = mount.basis
	for slot: StringName in _recoil:
		if _recoil[slot].node == mount:
			b = (_recoil[slot].base as Transform3D).basis
			break
	return ((mount.get_parent() as Node3D).global_basis * b * local).normalized()

## Recorta 'want' al cono del cañón: el tiro sale por donde mira el arma.
static func along_barrel(axis: Vector3, want: Vector3) -> Vector3:
	var a: float = axis.angle_to(want)
	if a <= MAX_OFF_AXIS:
		return want
	return axis if a > PI - 0.05 else axis.slerp(want, MAX_OFF_AXIS / a).normalized()

## Disparo de una habilidad por el cañón de la forma actual hacia 'point': {origin, dir}.
func ability_shot(point: Vector3) -> Dictionary:
	force_aim(point, 0.3)
	var names: Array = _live_muzzles(BATTERIES[form()][1] + ([&"JetMuzzle_L"] if form() == Form.VEHICLE else []) + BATTERIES[form()][0])
	if names.is_empty():
		var o: Vector3 = _mecha.global_position + Vector3.UP * 4.0
		return {"origin": o, "dir": (point - o).normalized()}
	var mz: Node3D = _muzzles[names[0]]
	kick_recoil(names[0], "secondary")
	return {"origin": mz.global_position, "dir": along_barrel(barrel_axis(mz), (point - mz.global_position).normalized())}

## Punto al que apunta ahora el arma principal, a la distancia de la mira (marca del HUD).
## reach = false: el soporte llegó a su tope y no alcanza el blanco. {} si el arma no se ve.
func gun_point() -> Dictionary:
	var shot: Dictionary = _pick(true, primary_speed)
	if shot.is_empty():
		return {}
	var mz: Node3D = shot.node
	var far: float = maxf(mz.global_position.distance_to(fire_point()), 12.0)
	return {"point": mz.global_position + (shot.axis as Vector3) * far, "reach": float(shot.angle) <= MAX_OFF_AXIS + 0.02}

func form() -> Form:
	if _mecha.mode == MechaController.Mode.JET:
		return Form.VEHICLE
	return Form.HELI if _mecha.is_heli_form() else Form.ROBOT

## Siguiente boca de la batería que tiene el blanco en su eje; si ninguna, la que está más cerca.
## Sin batería secundaria propia dispara el cañón, que en los vehículos va a la izquierda.
func _pick(primary: bool, speed: float) -> Dictionary:
	var names: Array = BATTERIES[form()][0 if primary else 1]
	if not primary and names.all(func(n: StringName) -> bool: return not _muzzles.has(n)):
		names = [&"JetMuzzle_L"]
	names = _live_muzzles(names)
	var best: Dictionary = {}
	for k: int in names.size():
		var n: StringName = names[(_bat_i + k) % names.size()] if primary else names[k]
		var mz: Node3D = _muzzles[n]
		var axis: Vector3 = barrel_axis(mz)
		var want: Vector3 = _assisted_direction(mz.global_position, speed)
		var a: float = axis.angle_to(want)
		# Un soporte en su tope no llega a este blanco: solo dispara si ninguno llega.
		var mount: Dictionary = _mounts.get(n, {})
		var score: float = a + (10.0 if float(mount.get("off", 0.0)) > ALIGNED else 0.0)
		if best.is_empty() or score < float(best.score) - 0.02:
			best = {"score": score, "slot": n, "node": mz, "axis": axis, "want": want, "angle": a, "mount": mount, "next": _bat_i + k + 1}
		if a <= ALIGNED:
			break
	return best

## Dirección de disparo desde 'muzzle': hacia el punto de mira, girada como
## máximo N grados hacia la posición futura del blanco (si hay blanco).
func _assisted_direction(muzzle: Vector3, speed: float) -> Vector3:
	var aim_dir: Vector3 = (aim_point - muzzle).normalized()
	if not is_instance_valid(target):
		return aim_dir
	var center: Vector3 = _target_point(target)
	var vel: Vector3 = target.get("velocity") if target.get("velocity") != null else Vector3.ZERO
	var predicted: Vector3 = center + vel * (muzzle.distance_to(center) / speed)
	var target_dir: Vector3 = (predicted - muzzle).normalized()
	var angle: float = aim_dir.angle_to(target_dir)
	if angle < 0.0001:
		return aim_dir
	var max_corr: float = deg_to_rad(hard_max_correction_deg if hard_lock else soft_max_correction_deg)
	return aim_dir.slerp(target_dir, minf(angle, max_corr) / angle).normalized()

# =====================================================================
# Disparo
# =====================================================================
## Ranura de retroceso de la última boca primaria usada.
func _primary_slot() -> StringName:
	return _last_primary

func _fire_primary(shot: Dictionary) -> void:
	var rate: float = primary_rate_jet if _mecha.is_vehicle() else primary_rate_robot
	_primary_cd = 1.0 / (rate * primary_rate_mult)
	_wait[0] = 0.0
	_bat_i = shot.next
	_last_primary = shot.slot
	_primary_b = String(_last_primary).ends_with("B") or String(_last_primary).ends_with("_R")
	var muzzle: Vector3 = (shot.node as Node3D).global_position
	var dir: Vector3 = along_barrel(shot.axis, shot.want)
	dir = _apply_spread(dir, primary_spread_deg * (DUAL_SPREAD if dual_firing else 1.0) * (1.0 + heat / 100.0))
	Projectile.fire(_mecha, muzzle, dir, primary_speed, {
		"damage": primary_damage * primary_damage_mult * _gun_affinity(), "knockback": primary_knockback, "mask": CollisionLayers.PLAYER_PROJECTILE_MASK,
		"color": primary_color, "size": 0.28, "length": 5.0, "lifetime": max_range / primary_speed, "shape": gun_shape(0)})
	add_heat(primary_heat_per_shot)
	FX.muzzle_flash(muzzle, dir, primary_color, false)
	muzzle_fired.emit(shot.node, dir, false, primary_color, gun_shape(0) == "")
	if gun_shape(0) == "":
		_eject_casing(muzzle, shot.axis)
	_mecha.play_sfx(&"SFX_FirePrimary", 0.06, -4.0, primary_pitch())
	if not _mecha.is_vehicle():
		# Micro-retroceso: atrás y un temblor lateral mínimo, distinto en cada tiro.
		_mecha.camera_rig.impulse(Vector3(randf_range(-0.02, 0.02), 0.015, 0.09))
	var g: Dictionary = shot.mount
	kick_recoil(_last_primary, "turret" if bool(g.get("turret", false)) else ("vehicle" if _mecha.mode == MechaController.Mode.JET else "primary"))
	if not _spinners.is_empty():
		_spin_rate = minf(_spin_rate + 12.0, 46.0)
	_mecha.notify_fire(false)
	fired.emit(false)

func _fire_secondary(shot: Dictionary) -> void:
	_secondary_cd = secondary_cooldown * secondary_cooldown_mult
	_wait[1] = 0.0
	var muzzle: Vector3 = (shot.node as Node3D).global_position
	var dir: Vector3 = along_barrel(shot.axis, shot.want)
	Projectile.fire(_mecha, muzzle, dir, secondary_speed, {
		"damage": secondary_damage * secondary_damage_mult * _gun_affinity(), "heavy": true, "knockback": secondary_knockback, "splash_radius": secondary_splash,
		"mask": CollisionLayers.PLAYER_PROJECTILE_MASK, "color": secondary_color, "size": 0.7, "length": 3.5,
		"lifetime": max_range / secondary_speed, "shape": gun_shape(1)})
	FX.muzzle_flash(muzzle, dir, secondary_color, true)
	muzzle_fired.emit(shot.node, dir, true, secondary_color, gun_shape(1) == "shell")
	add_heat(secondary_heat)
	kick_recoil(shot.slot, "artillery" if _mecha.chassis != null and _mecha.chassis.heavy_artillery else "secondary")
	_fire_missiles()
	if gun_shape(1) == "shell":
		FX.shell_trail(muzzle, dir, 26.0)   # los haces no dejan humo
	if _mecha.is_on_floor():
		FX.ground_blast(_mecha.global_position, dir)
	_mecha.play_sfx(&"SFX_FireHeavy", 0.05, 0.0, heavy_pitch())
	_mecha.notify_fire(true)
	_mecha.camera_rig.add_trauma(0.24)
	# Retroceso del cañón: la cámara cede hacia atrás y abre un poco (peso del disparo).
	_mecha.camera_rig.impulse(Vector3(0.0, 0.12, 0.55))
	_mecha.camera_rig.fov_kick(1.5)
	if _mecha.mode == MechaController.Mode.ROBOT:
		_mecha.velocity -= Vector3(dir.x, 0.0, dir.z).normalized() * secondary_recoil
	secondary_changed.emit(0.0)
	fired.emit(true)

## Calibre → tono: un arma que pega más y va en un robot más pesado suena más grave.
func primary_pitch() -> float:
	return clampf(pow(primary_damage / 14.0 * _chassis_mass(), -0.3), 0.74, 1.12)

func heavy_pitch() -> float:
	return clampf(pow(secondary_damage / 150.0 * _chassis_mass(), -0.3), 0.7, 1.1)

func _chassis_mass() -> float:
	return _mecha.chassis.mass if _mecha.chassis != null else 1.0

## El casquillo sale por la recámara (detrás de la boca), hacia el costado del arma.
func _eject_casing(muzzle: Vector3, axis: Vector3) -> void:
	var side: Vector3 = axis.cross(Vector3.UP)
	side = side.normalized() if side.length() > 0.1 else _mecha.global_basis.x
	if _primary_b:
		side = -side   # el arma del otro brazo expulsa hacia su lado
	var floor_y: float = _mecha.global_position.y if _mecha.is_on_floor() else 0.0
	FX.casing(muzzle - axis * 2.2, side * randf_range(5.0, 8.0) + Vector3.UP * randf_range(4.0, 7.0) + _mecha.velocity * 0.6,
		floor_y, clampf(sqrt(primary_damage / 14.0), 0.8, 1.7))

## E13: un dash justo tras el cañón corta su recarga (más en los ligeros). El calor y la
## energía ponen el límite. true si la cortó: QuickBoost cobra la energía extra.
const SHOT_CANCEL_WINDOW: float = 0.5
func dash_cancel_shot() -> bool:
	if _mecha.mode != MechaController.Mode.ROBOT or overheated or _mecha.energy < _mecha.cancel_energy_cost:
		return false
	var full: float = secondary_cooldown * secondary_cooldown_mult
	var left: float = full * lerpf(0.3, 0.6, _mecha.heaviness())
	if _secondary_cd <= left or full - _secondary_cd > SHOT_CANCEL_WINDOW:
		return false
	_secondary_cd = left
	return true

## E14 · Munición de cada robot [ráfaga, cañón]: "" trazadora con casquillos, "beam" haz,
## "plasma" fuego, "shell" proyectil pesado con estela. Los que no están usan trazadora y haz.
const GUNS: Dictionary = {
	&"gv3": ["", "beam"], &"sr5": ["beam", "beam"], &"titan_v": ["", "shell"], &"titan01": ["", "shell"],
	&"ignis01": ["plasma", "plasma"], &"kage_pyro": ["plasma", "plasma"], &"m9_valkyr": ["", "shell"],
}

func gun_shape(i: int) -> String:
	var id: StringName = _mecha.chassis.id if _mecha.chassis != null else &""
	return (GUNS.get(id, ["", "beam"]) as Array)[i]

## E14 · Disparo a quemarropa dentro del combo (lo pide MeleeAttack).
const COMBO_SHOT_MULT: float = 1.5
func can_combo_shot(heavy: bool) -> bool:
	if overheated or _mecha.loadout.blade_active() or form() != Form.ROBOT:
		return false
	return _secondary_cd <= 0.0 if heavy else true

## false = el arma todavía no apunta. 'force' dispara igual, por donde mire el cañón.
func combo_shot(point: Vector3, heavy: bool, force: bool) -> bool:
	var best: Node3D = null
	var best_a: float = INF
	var best_n: StringName = &""
	for n: StringName in _live_muzzles(BATTERIES[Form.ROBOT][1 if heavy else 0]):
		var mz: Node3D = _muzzles[n]
		var a: float = barrel_axis(mz).angle_to(point - mz.global_position)
		if a < best_a:
			best_a = a
			best = mz
			best_n = n
	if best == null:
		return true
	if best_a > 0.35 and not force:
		return false
	var muzzle: Vector3 = best.global_position
	var chest: Vector3 = _mecha.global_position + Vector3.UP * _mecha.chassis.height * 0.6
	# A quemarropa la boca puede quedar dentro o detrás del enemigo: el rayo nace en el hombro.
	var from: Vector3 = muzzle
	if chest.distance_to(point) < chest.distance_to(muzzle) + 4.0:
		from = chest
	var dir: Vector3 = (point - from).normalized() if from == chest else along_barrel(barrel_axis(best), (point - from).normalized())
	if heavy:
		_secondary_cd = secondary_cooldown * secondary_cooldown_mult
		Projectile.fire(_mecha, from, dir, secondary_speed, {
			"damage": secondary_damage * secondary_damage_mult * _gun_affinity(), "heavy": true, "knockback": secondary_knockback,
			"splash_radius": secondary_splash, "poise": 1.4, "mask": CollisionLayers.PLAYER_PROJECTILE_MASK, "color": secondary_color,
			"size": 0.7, "length": 3.5, "lifetime": 1.0, "shape": gun_shape(1)})
		add_heat(secondary_heat)
		_mecha.velocity -= Vector3(dir.x, 0.0, dir.z).normalized() * secondary_recoil
		_mecha.camera_rig.add_trauma(0.25)
		_mecha.camera_rig.impulse(Vector3(0.0, 0.12, 0.6))
		secondary_changed.emit(0.0)
	else:
		Projectile.fire(_mecha, from, _apply_spread(dir, 1.6), primary_speed, {
			"damage": primary_damage * primary_damage_mult * _gun_affinity() * COMBO_SHOT_MULT, "knockback": 5.0,
			"mask": CollisionLayers.PLAYER_PROJECTILE_MASK, "color": primary_color, "size": 0.32, "length": 5.0,
			"lifetime": 0.5, "shape": gun_shape(0)})
		add_heat(primary_heat_per_shot)
		_mecha.camera_rig.impulse(Vector3(0.0, 0.0, 0.16))
	FX.muzzle_flash(muzzle, dir, secondary_color if heavy else primary_color, heavy)
	muzzle_fired.emit(best, dir, heavy, secondary_color if heavy else primary_color, gun_shape(1 if heavy else 0) in ["", "shell"])
	if not heavy and gun_shape(0) == "":
		_eject_casing(muzzle, barrel_axis(best))
	kick_recoil(best_n, "secondary" if heavy else "primary")
	_mecha.play_sfx(&"SFX_FireHeavy" if heavy else &"SFX_FirePrimary", 0.06, -1.0, (heavy_pitch() if heavy else primary_pitch()) * 0.92)
	_mecha.notify_fire(heavy)
	fired.emit(heavy)
	return true

## Lanzamisiles de mochila (pieza): salva teledirigida junto al cañón.
func _fire_missiles() -> void:
	if missile_count <= 0:
		return
	var homing: Node3D = target
	for i: int in missile_count:
		var tube: Array = launch_tube(i)
		var up: Vector3 = (tube[1] as Vector3) + Vector3(randf_range(-0.12, 0.12), 0.0, randf_range(-0.12, 0.12))
		Projectile.fire(_mecha, tube[0], up.normalized(), 60.0, {
			"damage": missile_damage * secondary_damage_mult * _gun_affinity(), "knockback": 8.0, "splash_radius": 4.0,
			"mask": CollisionLayers.PLAYER_PROJECTILE_MASK, "color": Color(1.0, 0.7, 0.3), "shape": "missile", "size": 0.36, "length": 2.4,
			"lifetime": 3.5, "homing": homing, "turn_rate": 6.0})
		_launch_puff(tube[0], up.normalized())
	# Los misiles añaden calor: la ráfaga y la mochila comparten disipador.
	add_heat(4.0 * missile_count)

# =====================================================================
# Temperatura única
# =====================================================================
## Suma calor a la Temperatura (aplica heat_mult de las piezas). Público: el Quick
## Boost y cualquier fuente futura lo usan.
func add_heat(amount: float) -> void:
	if amount <= 0.0:
		return
	_since_shot = 0.0
	heat = minf(heat + amount * heat_mult, 100.0)
	if heat >= 100.0 and not overheated:
		overheated = true
		_mecha.play_sfx(&"SFX_ImpactMetal", 0.05, -4.0, 0.6)
	heat_changed.emit(heat, overheated)
	_update_heat_zone()

## 0 = normal · 1 = zona de purga · 2 = sobrecalentado.
func heat_zone() -> int:
	return 2 if overheated else (1 if heat >= purge_threshold else 0)

func _update_heat_zone() -> void:
	var z: int = heat_zone()
	if z != _heat_zone:
		_heat_zone = z
		heat_zone_changed.emit(z)

func can_purge() -> bool:
	return heat >= purge_threshold and _purge_cd <= 0.0 and _mecha.alive

func salvo_ready_ratio() -> float:
	return 1.0 - clampf(_salvo_cd / maxf(salvo_cooldown, 0.01), 0.0, 1.0)

## Texto del botón/fila: qué hará la tecla AHORA.
func salvo_label() -> String:
	return "PURGA" if can_purge() else salvo_name()

## Nombre de la salva del chasis (Kage-Pyro: SHURIKEN).
func salvo_name() -> String:
	return "SHURIKEN" if is_shuriken_salvo() else "SALVA"

func is_shuriken_salvo() -> bool:
	return _mecha != null and _mecha.chassis != null and _mecha.chassis.salvo_kind == ChassisData.SalvoKind.SHURIKENS

## Shurikens: menos proyectiles, más rápidos, rectos y con menos calor.
const SHURIKEN_COUNT: int = 6
const SHURIKEN_SPEED: float = 135.0
const SHURIKEN_DAMAGE: float = 34.0
const SHURIKEN_HEAT: float = 22.0
const SHURIKEN_FAN_DEG: float = 50.0
const SHURIKEN_COLOR: Color = Color(1.0, 0.45, 0.15)

func _salvo_n() -> int:
	return SHURIKEN_COUNT if is_shuriken_salvo() else salvo_count

# =====================================================================
# Salva aérea y purga térmica
# =====================================================================
## Tecla de salva: purga si hay calor de sobra; si no, lanza la salva.
## Devuelve "purge", "salvo" o "" si no hizo nada.
func use_salvo() -> String:
	if not _mecha.alive:
		return ""
	if can_purge():
		thermal_purge()
		return "purge"
	if overheated or _salvo_cd > 0.0 or _salvo_left > 0:
		return ""
	_prune_marks()
	_salvo_marks = marks.duplicate()
	clear_marks()
	_salvo_cd = salvo_cooldown
	_salvo_left = _salvo_n()
	_salvo_t = 0.0
	if _turret_salvo():
		_mecha.guns.elevate_t = 0.3 + salvo_interval * _salvo_n()
		_salvo_t = 0.24   # las torretas suben antes de la andanada
	if is_shuriken_salvo():
		_mecha.aim_hold_time = maxf(_mecha.aim_hold_time, 0.6)
		_salvo_t = maxf(0.12 - _held_for, 0.0) if form() == Form.ROBOT else 0.0   # levanta los antebrazos antes de lanzar
		# Con blanco: ráfaga dirigida que converge. Sin blanco: abanico recto.
		_salvo_target = target if is_instance_valid(target) else null
		add_heat(SHURIKEN_HEAT)
		kick_recoil(&"Muzzle_Primary", "primary")
		_mecha.play_sfx(&"SFX_SwordSwing", 0.06, -2.0, 1.6)
	else:
		_salvo_target = target if is_instance_valid(target) else _make_zone_marker()
		add_heat(salvo_heat)
		kick_recoil(&"Backpack", "salvo")
		_mecha.play_sfx(&"SFX_Missile", 0.06)
	_mecha.camera_rig.add_trauma(0.15)
	salvo_fired.emit(_salvo_n())
	return "salvo"

## Punto de convergencia sin blanco: sobre el punto de mira, acotado en distancia.
func _make_zone_marker() -> Node3D:
	if _salvo_zone == null or not is_instance_valid(_salvo_zone):
		_salvo_zone = Node3D.new()
		_salvo_zone.name = "SalvoZone"
		FX._root().add_child(_salvo_zone)
	var origin: Vector3 = _mecha.global_position
	var to: Vector3 = aim_point - origin
	to.y = 0.0
	var fwd: Vector3 = to.normalized() if to.length() > 1.0 else _mecha.get_camera_forward()
	var d: float = clampf(to.length(), salvo_zone_min, salvo_zone_max)
	_salvo_zone.global_position = Vector3(origin.x, 0.0, origin.z) + fwd * d + Vector3.UP * 2.0
	return _salvo_zone

func _tick_salvo(delta: float) -> void:
	if _salvo_left <= 0:
		return
	_salvo_t -= delta
	var n: int = _salvo_n()
	while _salvo_left > 0 and _salvo_t <= 0.0:
		_salvo_t += salvo_interval * (0.7 if is_shuriken_salvo() else 1.0)
		if is_shuriken_salvo():
			_launch_shuriken(n - _salvo_left, n)
		else:
			_launch_salvo_missile(n - _salvo_left)
		_salvo_left -= 1

## Blanco marcado que le toca al misil i (se reparten en ronda). null = no hay marcas vivas.
func _marked(i: int) -> Node3D:
	for k: int in _salvo_marks.size():
		var e: Variant = _salvo_marks[(i + k) % _salvo_marks.size()]
		if is_instance_valid(e) and (not (e as Node3D).has_method(&"is_targetable") or (e as Node3D).call(&"is_targetable")):
			return e as Node3D
	return null

## Bocanada del tubo al expulsar un misil.
func _launch_puff(origin: Vector3, dir: Vector3) -> void:
	FX.muzzle_flash(origin, dir, Color(1.0, 0.7, 0.35), false)
	CombatFX.trail(origin, dir, 0.6)
	_mecha.play_sfx(&"SFX_Missile", 0.10, -7.0, 1.15)

## Un misil: sale hacia arriba y abierto en abanico, cae en parábola y gira hacia el
## punto común (homing con giro creciente = convergencia). Pool de proyectiles y FX.
func _launch_salvo_missile(i: int) -> void:
	var tube: Array = launch_tube(i)
	var origin: Vector3 = tube[0]
	var dir: Vector3 = tube[1]
	var aim: Node3D = _marked(i)
	if aim == null:
		aim = _salvo_target if is_instance_valid(_salvo_target) else _make_zone_marker()
	Projectile.fire(_mecha, origin, dir, 58.0, {
		"damage": salvo_damage * secondary_damage_mult * _gun_affinity(), "knockback": 10.0, "splash_radius": salvo_splash,
		"heavy": i == salvo_count - 1, "mask": CollisionLayers.PLAYER_PROJECTILE_MASK, "color": Color(1.0, 0.62, 0.25),
		"shape": "missile", "size": 0.42, "length": 2.8, "lifetime": 4.0, "gravity": 14.0, "homing": aim, "turn_rate": 3.2 + 0.25 * float(i)})
	_launch_puff(origin, dir)

## Tubo i de la forma actual: [posición, dirección]. Lanzador modelado; si no hay, las torretas de
## hombro; si no, los cañones de esa forma. Nunca un punto en el aire.
func launch_tube(i: int) -> Array:
	var pods: Array = (_salvo_pods[form()] as Array).filter(func(p: Node3D) -> bool: return is_instance_valid(p) and p.is_visible_in_tree()) if _salvo_pods.size() > 0 else []
	if not pods.is_empty():
		var pod: Node3D = pods[i % pods.size()]
		var tubes: Array = pod.get_meta(&"tubes", [Vector3.ZERO])
		return [pod.global_transform * (tubes[(i / pods.size()) % tubes.size()] as Vector3), -pod.global_basis.z.normalized()]
	var names: Array = SHOULDER_GUNS.duplicate() if form() == Form.ROBOT else []
	names.append_array([&"JetMuzzle_L", &"JetMuzzle_R", &"JetMuzzle_L2", &"JetMuzzle_R2", &"JetMuzzle_L3", &"JetMuzzle_R3"] if form() == Form.VEHICLE else [])
	names = _live_muzzles(names)
	if names.is_empty():
		names = _live_muzzles(BATTERIES[form()][0] + BATTERIES[form()][1])
	if names.is_empty():
		return [_mecha.global_position + Vector3.UP * 5.0, Vector3.UP]
	var mz: Node3D = _muzzles[names[i % names.size()]]
	return [mz.global_position, barrel_axis(mz)]

func _live_muzzles(names: Array) -> Array:
	return names.filter(func(n: StringName) -> bool:
		return _muzzles.has(n) and is_instance_valid(_muzzles[n]) and _muzzles[n].is_visible_in_tree())

func _turret_salvo() -> bool:
	return _muzzles.has(SHOULDER_GUNS[0]) and not is_shuriken_salvo()

func _salvo_origin() -> Node3D:
	var pods: Array = _salvo_pods[form()]
	return pods[0] if not pods.is_empty() else null

## Un shuriken: sale del antebrazo, gira y vuela recto (abanico) o persigue al
## blanco con giro fuerte (convergencia). Pool de proyectiles y FX sin luces.
func _launch_shuriken(i: int, n: int) -> void:
	var tube: Array = launch_tube(i)
	var origin: Vector3 = tube[0]
	var fwd: Vector3 = along_barrel(tube[1], (aim_point - origin).normalized() if aim_point.distance_to(origin) > 2.0 else _mecha.get_camera_forward())
	var spread: float = 0.0 if n <= 1 else lerpf(-SHURIKEN_FAN_DEG * 0.5, SHURIKEN_FAN_DEG * 0.5, float(i) / float(n - 1))
	var homing: Node3D = _marked(i)
	if homing == null:
		homing = _salvo_target if is_instance_valid(_salvo_target) else null
	if form() != Form.ROBOT:
		spread *= 0.25   # del vientre del jet salen casi rectos: el abanico abierto rozaba la proa
	if homing != null:
		spread *= 0.5   # salen abiertos y se cierran sobre el blanco
	var dir: Vector3 = fwd.rotated(Vector3.UP, deg_to_rad(spread)).normalized()
	Projectile.fire(_mecha, origin, dir, SHURIKEN_SPEED, {
		"damage": SHURIKEN_DAMAGE * secondary_damage_mult * _gun_affinity(), "knockback": 6.0, "poise": 1.8,
		"mask": CollisionLayers.PLAYER_PROJECTILE_MASK, "color": SHURIKEN_COLOR, "size": 0.9, "length": 0.9,
		"lifetime": 2.2, "homing": homing, "turn_rate": 9.0 if homing != null else 0.0, "shape": "shuriken", "spin": 28.0})
	FX.muzzle_flash(origin, dir, SHURIKEN_COLOR, false)

## Purga térmica: onda de calor alrededor. Daño y ruptura escalan con el calor
## liberado; la Temperatura vuelve a 0 y se sale del sobrecalentamiento.
func thermal_purge() -> int:
	var released: float = heat
	var k: float = clampf(released / 100.0, 0.3, 1.0)
	var center: Vector3 = _mecha.global_position
	var hits: int = 0
	for e: Node3D in EnemyRegistry.near(get_tree(), center, purge_radius).duplicate():
		if not is_instance_valid(e) or not e.has_method(&"take_damage"):
			continue
		var to: Vector3 = e.global_position - center
		to.y = 0.0
		if to.length() > purge_radius:
			continue
		var falloff: float = 1.0 - 0.5 * clampf(to.length() / purge_radius, 0.0, 1.0)
		var dmg: float = purge_damage * k * falloff
		var push: Vector3 = (to.normalized() if to.length() > 0.1 else -_mecha.global_basis.z) * 22.0 * k + Vector3.UP * 9.0
		var hp: Vector3 = e.call(&"get_aim_point") if e.has_method(&"get_aim_point") else e.global_position
		if e is Zombie:
			(e as Zombie).take_damage(dmg, hp, push, true, center, 2.2, dmg * 1.1)
		else:
			e.call(&"take_damage", dmg, hp, push, true, center, 2.2)
		hits += 1
	heat = 0.0
	overheated = false
	_purge_cd = purge_cooldown
	heat_changed.emit(heat, overheated)
	_update_heat_zone()
	FX.shockwave(center + Vector3.UP * 0.5, purge_radius, Color(1.0, 0.55, 0.2))
	FX.shockwave(center + Vector3.UP * 3.0, purge_radius * 0.6, Color(1.0, 0.85, 0.5))
	FX.charge_flash(center + Vector3.UP * 4.0, Color(1.0, 0.5, 0.15), 2)
	FX.dust(center, 1.6)
	GameFeelManager.hit_stop(0.06 if hits > 0 else 0.0)
	_mecha.camera_rig.add_trauma(0.35 * k)
	_mecha.play_sfx(&"SFX_Explosion", 0.05, -3.0, 1.2)
	purged.emit(released, hits)
	return hits

# =====================================================================
# Retroceso físico de las armas
# =====================================================================
func _recoil_entry(node: Node3D, axis: Vector3, barrel: Node3D) -> Dictionary:
	return {"node": node, "base": node.transform, "axis": axis.normalized(), "barrel": barrel,
		"barrel_base": barrel.position if barrel != null else Vector3.ZERO,
		"off": 0.0, "vel": 0.0, "rot": 0.0, "rot_vel": 0.0, "k": 600.0, "c": 28.0, "bk": 0.0}

## El soporte es el padre de la boca; el eje del cañón va del soporte a la boca.
func _register_recoil(muzzle_name: StringName, muzzle: Node3D) -> void:
	var mount := muzzle.get_parent() as Node3D
	if mount == null or mount == _mecha.get_node("Visual"):
		return
	for other: StringName in _recoil:
		if _recoil[other].node == mount:
			_recoil[muzzle_name] = _recoil[other]   # varias bocas en la misma torreta: un solo retroceso
			return
	var axis: Vector3 = muzzle.get_meta(&"axis", muzzle.position if muzzle.position.length() > 0.01 else Vector3.FORWARD)
	var barrel: Node3D = null
	for bn: String in BARREL_NAMES:
		barrel = mount.get_node_or_null(bn) as Node3D
		if barrel != null:
			break
	_recoil[muzzle_name] = _recoil_entry(mount, axis, barrel)

## Patada de retroceso con un perfil de RECOIL. Público para pruebas y habilidades.
func kick_recoil(slot: StringName, profile: String) -> void:
	if not _recoil.has(slot) or not RECOIL.has(profile):
		return
	var r: Dictionary = _recoil[slot]
	if not is_instance_valid(r.node):
		return
	var p: Dictionary = RECOIL[profile]
	r.k = float(p.k)
	r.c = float(p.c)
	r.bk = float(p.barrel) / maxf(float(p.dist), 0.01)
	# Velocidad inicial tal que el pico ≈ dist (resorte casi crítico: v0 ≈ dist·√k·e).
	r.vel = maxf(float(r.vel), 0.0) + float(p.dist) * sqrt(float(p.k)) * 1.6
	r.rot_vel = float(r.rot_vel) + deg_to_rad(float(p.rot)) * sqrt(float(p.k)) * 1.6

## Resorte amortiguado por soporte, en sub-pasos de 1/240 s (estable a 15 FPS).
func _update_recoil(delta: float) -> void:
	var dt: float = minf(delta / maxf(Engine.time_scale, 0.001), 0.1)
	var done: Dictionary = {}
	for slot: StringName in _recoil:
		var r: Dictionary = _recoil[slot]
		var node := r.node as Node3D
		if done.has(node):
			continue
		done[node] = true
		if not is_instance_valid(node):
			continue
		if absf(float(r.off)) < 0.0005 and absf(float(r.vel)) < 0.001 and absf(float(r.rot)) < 0.0005 and absf(float(r.rot_vel)) < 0.001:
			continue
		var remaining: float = dt
		var off: float = r.off
		var vel: float = r.vel
		var rot: float = r.rot
		var rv: float = r.rot_vel
		var k: float = r.k
		var c: float = r.c
		while remaining > 0.0:
			var h: float = minf(remaining, 1.0 / 240.0)
			vel += (-off * k - vel * c) * h
			off += vel * h
			rv += (-rot * k - rv * c) * h
			rot += rv * h
			remaining -= h
		off = clampf(off, -0.4, 1.4)
		r.off = off
		r.vel = vel
		r.rot = rot
		r.rot_vel = rv
		var base: Transform3D = r.base
		var axis: Vector3 = r.axis
		# Atrás en el eje del cañón (hacia el codo) + cabeceo sobre X local.
		var t := Transform3D(base.basis * Basis(Vector3.RIGHT, -rot), base.origin - base.basis * (axis * off))
		node.transform = t
		var barrel := r.barrel as Node3D
		if barrel != null and is_instance_valid(barrel):
			barrel.position = (r.barrel_base as Vector3) - axis * off * float(r.bk)

func _reset_recoil() -> void:
	for slot: StringName in _recoil:
		var r: Dictionary = _recoil[slot]
		if is_instance_valid(r.node):
			(r.node as Node3D).transform = r.base
		if r.barrel != null and is_instance_valid(r.barrel):
			(r.barrel as Node3D).position = r.barrel_base

## Desplazamiento actual del soporte (m) y su cabeceo (rad). Para pruebas y HUD.
func recoil_offset(slot: StringName) -> float:
	return float(_recoil[slot].off) if _recoil.has(slot) else 0.0

func recoil_pitch(slot: StringName) -> float:
	return float(_recoil[slot].rot) if _recoil.has(slot) else 0.0

func recoil_peak_distance(profile: String) -> float:
	return float(RECOIL[profile].dist) if RECOIL.has(profile) else 0.0

func _gun_affinity() -> float:
	return _mecha.chassis.gun_affinity if _mecha.chassis != null else 1.0

func _apply_spread(dir: Vector3, spread_deg: float) -> Vector3:
	var r: float = tan(deg_to_rad(spread_deg)) * sqrt(randf())
	var a: float = randf() * TAU
	var right: Vector3 = dir.cross(Vector3.UP).normalized()
	if right.length() < 0.01:
		right = Vector3.RIGHT
	var up: Vector3 = right.cross(dir).normalized()
	return (dir + (right * cos(a) + up * sin(a)) * r).normalized()
