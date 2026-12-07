class_name WeaponSystem
extends Node3D
## Armas del GV-3 y apuntado asistido.
## · Primaria: ráfaga de alta cadencia con calor (sobrecalentamiento = bloqueo).
## · Secundaria: cañón pesado con daño en área, empuje y hit-stop.
## · Apuntado suave: elige el enemigo más alineado dentro de un cono y desvía
##   unos grados la trayectoria hacia su posición futura. El jugador sigue apuntando.
## · Fijación (lock_on): mantiene el blanco y la cámara lo sigue con suavidad.

signal heat_changed(heat: float, overheated: bool)
signal secondary_changed(ready_ratio: float)
signal target_changed(target: Node3D, hard_lock: bool)
signal fired(heavy: bool)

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
var _alternate: bool = false
var _since_shot: float = 99.0
var _muzzles: Dictionary[StringName, Node3D] = {}
var _reacquire_t: float = 0.0
var _aim_query: PhysicsRayQueryParameters3D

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
	for n: StringName in [&"Muzzle_Primary", &"Muzzle_Secondary", &"JetMuzzle_L", &"JetMuzzle_R"]:
		var m := _mecha.get_node("Visual").find_child(String(n), true, false) as Node3D
		if m != null:
			_muzzles[n] = m

func _physics_process(delta: float) -> void:
	_primary_cd -= delta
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
	if not _can_fire():
		return
	if _mecha.input.pressed(InputSetup.FIRE_PRIMARY) and _primary_cd <= 0.0 and not overheated:
		_fire_primary()
	if _mecha.input.pressed(InputSetup.FIRE_SECONDARY) and _secondary_cd <= 0.0:
		_fire_secondary()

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

# =====================================================================
# Apuntado
# =====================================================================
func _update_aim() -> void:
	var origin: Vector3 = _mecha.camera_rig.get_aim_origin()
	var dir: Vector3 = _mecha.camera_rig.get_aim_direction()
	var space := get_world_3d().direct_space_state
	if _aim_query == null:
		_aim_query = PhysicsRayQueryParameters3D.create(origin, origin + dir * max_range, CollisionLayers.AIM_MASK, [_mecha.get_rid()])
	else:
		_aim_query.from = origin
		_aim_query.to = origin + dir * max_range
	var hit: Dictionary = space.intersect_ray(_aim_query)
	aim_point = hit.position if not hit.is_empty() else origin + dir * max_range

	# Con fijación: conservar el blanco mientras siga dentro del cono amplio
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
func _muzzle(primary: bool) -> Node3D:
	if _mecha.mode == MechaController.Mode.JET:
		_alternate = not _alternate
		return _muzzles.get(&"JetMuzzle_L" if _alternate else &"JetMuzzle_R", _mecha) as Node3D
	return _muzzles.get(&"Muzzle_Primary" if primary else &"Muzzle_Secondary", _mecha) as Node3D

func _fire_primary() -> void:
	var rate: float = primary_rate_jet if _mecha.is_vehicle() else primary_rate_robot
	_primary_cd = 1.0 / (rate * primary_rate_mult)
	var muzzle: Vector3 = _muzzle(true).global_position
	var dir: Vector3 = _assisted_direction(muzzle, primary_speed)
	dir = _apply_spread(dir, primary_spread_deg * (1.0 + heat / 100.0))
	Projectile.fire(_mecha, muzzle, dir, primary_speed, {
		"damage": primary_damage * primary_damage_mult * _gun_affinity(), "knockback": primary_knockback, "mask": CollisionLayers.PLAYER_PROJECTILE_MASK,
		"color": primary_color, "size": 0.28, "length": 5.0, "lifetime": max_range / primary_speed})
	_since_shot = 0.0
	heat = minf(heat + primary_heat_per_shot * heat_mult, 100.0)
	if heat >= 100.0:
		overheated = true
	heat_changed.emit(heat, overheated)
	FX.muzzle_flash(muzzle, dir, primary_color, false)
	_mecha.play_sfx(&"SFX_FirePrimary", 0.08, -4.0)
	if not _mecha.is_vehicle():
		_mecha.camera_rig.impulse(Vector3(0.0, 0.0, 0.07))  # micro-retroceso de la ráfaga
	_mecha.notify_fire(false)
	fired.emit(false)

func _fire_secondary() -> void:
	_secondary_cd = secondary_cooldown * secondary_cooldown_mult
	var muzzle: Vector3 = _muzzle(false).global_position
	var dir: Vector3 = _assisted_direction(muzzle, secondary_speed)
	Projectile.fire(_mecha, muzzle, dir, secondary_speed, {
		"damage": secondary_damage * secondary_damage_mult * _gun_affinity(), "heavy": true, "knockback": secondary_knockback, "splash_radius": secondary_splash,
		"mask": CollisionLayers.PLAYER_PROJECTILE_MASK, "color": secondary_color, "size": 0.7, "length": 3.5,
		"lifetime": max_range / secondary_speed})
	FX.muzzle_flash(muzzle, dir, secondary_color, true)
	_fire_missiles()
	_mecha.play_sfx(&"SFX_FireHeavy", 0.05)
	_mecha.notify_fire(true)
	_mecha.camera_rig.add_trauma(0.2)
	# Retroceso del cañón: la cámara cede hacia atrás y abre un poco (peso del disparo).
	_mecha.camera_rig.impulse(Vector3(0.0, 0.12, 0.55))
	_mecha.camera_rig.fov_kick(1.5)
	if _mecha.mode == MechaController.Mode.ROBOT:
		_mecha.velocity -= Vector3(dir.x, 0.0, dir.z).normalized() * secondary_recoil
	secondary_changed.emit(0.0)
	fired.emit(true)

## Lanzamisiles de mochila (pieza): salva teledirigida junto al cañón.
func _fire_missiles() -> void:
	if missile_count <= 0:
		return
	var homing: Node3D = target
	var origin: Vector3 = _mecha.global_position + Vector3.UP * (_mecha.chassis.height * 0.85 if _mecha.chassis else 7.0)
	for i: int in missile_count:
		var up := Vector3(randf_range(-0.6, 0.6), 1.0, randf_range(-0.6, 0.6)).normalized()
		Projectile.fire(_mecha, origin + up, up, 60.0, {
			"damage": missile_damage * secondary_damage_mult * _gun_affinity(), "knockback": 8.0, "splash_radius": 4.0,
			"mask": CollisionLayers.PLAYER_PROJECTILE_MASK, "color": Color(1.0, 0.7, 0.3), "size": 0.35, "length": 2.0,
			"lifetime": 3.5, "homing": homing, "turn_rate": 6.0})
	# Los misiles añaden calor: la ráfaga y la mochila comparten disipador.
	heat = minf(heat + 4.0 * missile_count * heat_mult, 100.0)
	if heat >= 100.0:
		overheated = true
	heat_changed.emit(heat, overheated)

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
