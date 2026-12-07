class_name VehicleAbility
extends Node3D
## Habilidad especial de la FORMA VEHÍCULO (R en vehículo). Las del robot viven en
## MeleeSystem. Recuperadas de la versión web (juego-robots):
##   GV-3 caza            → CAÑÓN DE RIEL: rayo perforante de 220 m que atraviesa la horda.
##   SR-5 moto            → ESQUIVA RELÁMPAGO: embestida eléctrica invulnerable que
##                           electrocuta todo lo que cruza.
##   TITÁN-V transporte   → DERRAPE: trompo de 360° que barre y lanza a los zombis.
##   TITÁN-01 acorazado   → CAÑÓN DE TORMENTA: 10 pulsos en un cono de 30° mientras avanza.
##   IGNIS-01 meteoro     → IMPACTO METEORO: embestida ígnea invulnerable hacia la mira y
##                           explosión en área al terminar.
## Los estados de vehículo consultan overrides_movement() para no pisar el movimiento
## de las habilidades que lo controlan (esquiva y derrape).

signal changed(ready_ratio: float)
signal used(kind: ChassisData.VehicleSpecial)

@export var cooldown_mult: float = 1.0

var cooldown: float = 0.0
var active_t: float = 0.0
var kind: ChassisData.VehicleSpecial = ChassisData.VehicleSpecial.NONE

var _mecha: MechaController
var _dir: Vector3 = Vector3.FORWARD
var _hit: Dictionary = {}
var _pulses_left: int = 0
var _pulse_t: float = 0.0
var _spin_base: float = 0.0
var _spin_pass: int = 0
var _box := BoxShape3D.new()
var _sphere := SphereShape3D.new()
var _query := PhysicsShapeQueryParameters3D.new()

const DASH_TIME: float = 0.38
const DASH_SPEED: float = 95.0
const SPIN_TIME: float = 0.75
const STORM_PULSES: int = 10
const STORM_INTERVAL: float = 0.18
const STORM_RANGE: float = 130.0
const STORM_HALF_ANGLE: float = 30.0
const RAIL_RANGE: float = 220.0
const METEOR_TIME: float = 0.5
const METEOR_SPEED: float = 110.0
const METEOR_BLAST: float = 14.0

func _ready() -> void:
	_mecha = get_parent() as MechaController
	_query.collision_mask = CollisionLayers.ENEMIES
	_mecha.chassis_changed.connect(func(_d: ChassisData) -> void: _sync())
	_mecha.ready.connect(_sync, CONNECT_ONE_SHOT)

func _sync() -> void:
	kind = _mecha.chassis.vehicle_special if _mecha.chassis != null else ChassisData.VehicleSpecial.NONE
	cooldown = 0.0
	active_t = 0.0
	changed.emit(1.0)

func display_name() -> String:
	return _mecha.chassis.vehicle_special_name if _mecha.chassis != null else ""

func full_cooldown() -> float:
	return maxf((_mecha.chassis.vehicle_special_cooldown if _mecha.chassis else 6.0) * cooldown_mult, 0.01)

func energy_cost() -> float:
	return _mecha.chassis.vehicle_special_energy if _mecha.chassis else 20.0

func ready_ratio() -> float:
	return 1.0 - clampf(cooldown / full_cooldown(), 0.0, 1.0)

func can_use() -> bool:
	return kind != ChassisData.VehicleSpecial.NONE and _mecha.alive and _mecha.mode == MechaController.Mode.JET \
		and cooldown <= 0.0 and active_t <= 0.0 and _mecha.energy >= energy_cost()

func is_active() -> bool:
	return active_t > 0.0

## Esquiva y derrape controlan el movimiento mientras duran.
func overrides_movement() -> bool:
	return active_t > 0.0 and (kind == ChassisData.VehicleSpecial.LIGHTNING_DASH or kind == ChassisData.VehicleSpecial.DRIFT_SPIN
		or kind == ChassisData.VehicleSpecial.METEOR_STRIKE)

func activate() -> bool:
	if not can_use():
		return false
	_mecha.spend_energy(energy_cost())
	cooldown = full_cooldown()
	_hit.clear()
	_dir = _forward()
	_mecha.play_sfx(&"SFX_Special", 0.03)
	match kind:
		ChassisData.VehicleSpecial.RAIL_CANNON:
			_rail_cannon()
		ChassisData.VehicleSpecial.LIGHTNING_DASH:
			active_t = DASH_TIME
			_mecha.invulnerable_time = maxf(_mecha.invulnerable_time, DASH_TIME + 0.1)
			_mecha.camera_rig.fov_kick(10.0)
			FX.boost_burst(_mecha, _dir)
		ChassisData.VehicleSpecial.DRIFT_SPIN:
			active_t = SPIN_TIME
			_spin_base = _mecha.facing_yaw
			_spin_pass = 0
			FX.dust(_mecha.global_position, 1.6)
		ChassisData.VehicleSpecial.METEOR_STRIKE:
			active_t = METEOR_TIME
			_mecha.invulnerable_time = maxf(_mecha.invulnerable_time, METEOR_TIME + 0.15)
			_mecha.camera_rig.fov_kick(10.0)
			FX.boost_burst(_mecha, _dir)
		ChassisData.VehicleSpecial.STORM_CANNON:
			_pulses_left = STORM_PULSES
			_pulse_t = 0.0
			active_t = STORM_PULSES * STORM_INTERVAL + 0.1
	changed.emit(0.0)
	used.emit(kind)
	return true

func _physics_process(delta: float) -> void:
	if cooldown > 0.0:
		cooldown = maxf(cooldown - delta, 0.0)
		changed.emit(ready_ratio())
	if active_t <= 0.0:
		return
	active_t -= delta
	match kind:
		ChassisData.VehicleSpecial.LIGHTNING_DASH:
			_mecha.velocity.x = _dir.x * DASH_SPEED
			_mecha.velocity.z = _dir.z * DASH_SPEED
			_area(_mecha.global_position + Vector3.UP * 2.0, 6.0, _damage(), _dir * 10.0 + Vector3.UP * 9.0, Color(0.45, 1.0, 0.75))
		ChassisData.VehicleSpecial.DRIFT_SPIN:
			var t: float = 1.0 - clampf(active_t / SPIN_TIME, 0.0, 1.0)
			_mecha.facing_yaw = _spin_base + TAU * ease(t, -1.6)
			_mecha.apply_horizontal_friction(18.0, delta)  # sigue deslizando mientras gira
			# Dos pasadas del trompo: cada una golpea una vez a cada zombi.
			var pass_now: int = 1 if t > 0.12 and t < 0.32 else (2 if t > 0.58 and t < 0.78 else 0)
			if pass_now != 0 and pass_now != _spin_pass:
				_spin_pass = pass_now
				_hit.clear()
			if pass_now != 0:
				_area(_mecha.global_position + Vector3.UP * 2.0, 13.0, _damage() * 0.55, Vector3.UP * 8.0, Color(1.0, 0.7, 0.3), true)
			if active_t <= 0.0:
				FX.shockwave(_mecha.global_position + Vector3.UP * 0.4, 13.0, Color(1.0, 0.7, 0.3))
		ChassisData.VehicleSpecial.METEOR_STRIKE:
			# Hacia la mira (en 3D: puede caer en picado); no atraviesa el suelo.
			var v: Vector3 = _dir * METEOR_SPEED
			if _mecha.global_position.y < 2.5 and v.y < 0.0:
				v.y = 0.0
			_mecha.velocity = v
			_area(_mecha.global_position + Vector3.UP * 2.0, 6.0, _damage() * 0.4, _dir * 12.0 + Vector3.UP * 8.0, Color(1.0, 0.55, 0.15))
			if active_t <= 0.0:
				_hit.clear()
				var c: Vector3 = _mecha.global_position
				_area(c + Vector3.UP * 2.0, METEOR_BLAST, _damage(), Vector3.UP * 12.0, Color(1.0, 0.55, 0.15), true)
				FX.explosion(c + Vector3.UP * 2.0, 6.0)
				FX.shockwave(c + Vector3.UP * 0.5, METEOR_BLAST, Color(1.0, 0.55, 0.15))
				_mecha.velocity *= 0.2
				_mecha.camera_rig.add_trauma(0.5)
				GameFeelManager.hit_stop(0.08)
		ChassisData.VehicleSpecial.STORM_CANNON:
			_pulse_t -= delta
			if _pulse_t <= 0.0 and _pulses_left > 0:
				_pulse_t = STORM_INTERVAL
				_pulses_left -= 1
				_storm_pulse()

func _forward() -> Vector3:
	if _mecha.is_flying_form():
		return _mecha.camera_rig.get_aim_direction().normalized()
	return Vector3(-sin(_mecha.facing_yaw), 0.0, -cos(_mecha.facing_yaw))

func _damage() -> float:
	return (_mecha.chassis.vehicle_special_damage if _mecha.chassis else 200.0) * (_mecha.chassis.gun_affinity if _mecha.chassis else 1.0)

## Daña una vez por activación a cada enemigo en el radio. outward = empuje desde el centro.
func _area(center: Vector3, radius: float, dmg: float, push: Vector3, color: Color, outward: bool = false) -> int:
	_sphere.radius = radius
	_query.shape = _sphere
	_query.transform = Transform3D(Basis.IDENTITY, center)
	_query.exclude = [_mecha.get_rid()]
	var n: int = 0
	for res: Dictionary in get_world_3d().direct_space_state.intersect_shape(_query, 32):
		var body := res.collider as Node3D
		if body == null or not body.has_method(&"take_damage") or _hit.has(body.get_instance_id()):
			continue
		_hit[body.get_instance_id()] = true
		var p: Vector3 = push
		if outward:
			var to: Vector3 = body.global_position - center
			to.y = 0.0
			p = (to.normalized() if to.length() > 0.1 else _dir) * 20.0 + push
		_hurt(body, dmg, p, color)
		n += 1
	return n

func _hurt(body: Node3D, dmg: float, push: Vector3, color: Color) -> void:
	var hp: Vector3 = body.call(&"get_aim_point") if body.has_method(&"get_aim_point") else body.global_position
	if body is Zombie:
		(body as Zombie).take_damage(dmg, hp, push, true, _mecha.global_position, 2.0, dmg * 0.8)
		FX.gore(hp, push.normalized(), true)
	else:
		body.call(&"take_damage", dmg, hp, push, true, _mecha.global_position, 2.0)
	FX.slash_impact(hp, push.normalized(), color, true)
	_mecha.add_burst(2.0)

## Cañón de riel: caja larga y estrecha a lo largo de la mira; lo frena el escenario.
func _rail_cannon() -> void:
	var origin: Vector3 = _mecha.global_position + Vector3.UP * 3.2
	# Apunta a lo que marca la mira (blanco asistido si lo hay), no en paralelo a la cámara.
	var dir: Vector3 = _dir
	var w := _mecha.get_node_or_null("WeaponSystem") as WeaponSystem
	if w != null:
		var aim: Vector3 = w._target_point(w.target) if is_instance_valid(w.target) else w.aim_point
		if aim.distance_to(origin) > 2.0:
			dir = (aim - origin).normalized()
	var length: float = RAIL_RANGE
	var ray := PhysicsRayQueryParameters3D.create(origin, origin + dir * RAIL_RANGE, CollisionLayers.SCENERY, [_mecha.get_rid()])
	var wall: Dictionary = get_world_3d().direct_space_state.intersect_ray(ray)
	if not wall.is_empty():
		length = origin.distance_to(wall.position)
	_box.size = Vector3(4.0, 4.0, length)
	_query.shape = _box
	var basis := Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT)
	_query.transform = Transform3D(basis, origin + dir * length * 0.5)
	_query.exclude = [_mecha.get_rid()]
	var color := Color(0.55, 0.9, 1.0)
	for res: Dictionary in get_world_3d().direct_space_state.intersect_shape(_query, 48):
		var body := res.collider as Node3D
		if body != null and body.has_method(&"take_damage") and not _hit.has(body.get_instance_id()):
			_hit[body.get_instance_id()] = true
			_hurt(body, _damage(), dir * 26.0 + Vector3.UP * 5.0, color)
	FX.beam(origin, origin + dir * length, color, 0.9)
	FX.muzzle_flash(origin, dir, color, true)
	_mecha.velocity -= dir * 14.0  # retroceso
	_mecha.camera_rig.add_trauma(0.4)
	GameFeelManager.hit_stop(0.06)

## Cañón de tormenta: cada pulso golpea a todo lo que haya en el cono frontal.
func _storm_pulse() -> void:
	var origin: Vector3 = _mecha.global_position + Vector3.UP * 4.0
	var fwd: Vector3 = Vector3(-sin(_mecha.facing_yaw), 0.0, -cos(_mecha.facing_yaw))
	var cos_min: float = cos(deg_to_rad(STORM_HALF_ANGLE))
	var color := Color(0.5, 0.95, 1.0)
	var dmg: float = _damage() / float(STORM_PULSES) * 1.6
	var nearest: Node3D = null
	for e: Node3D in EnemyRegistry.all(get_tree()).duplicate():
		if not is_instance_valid(e) or not e.has_method(&"take_damage"):
			continue
		var to: Vector3 = e.global_position - _mecha.global_position
		to.y = 0.0
		var d: float = to.length()
		if d > STORM_RANGE or d < 0.1 or fwd.dot(to / d) < cos_min:
			continue
		var hp: Vector3 = e.call(&"get_aim_point") if e.has_method(&"get_aim_point") else e.global_position
		if e is Zombie:
			(e as Zombie).take_damage(dmg, hp, fwd * 6.0 + Vector3.UP * 2.0, false, _mecha.global_position, 1.6, dmg)
		else:
			e.call(&"take_damage", dmg, hp, fwd * 6.0, false, _mecha.global_position, 1.6)
		_mecha.add_burst(0.6)
		if nearest == null or d < nearest.global_position.distance_to(_mecha.global_position):
			nearest = e
	var end: Vector3 = origin + fwd * STORM_RANGE * 0.6
	if nearest != null:
		end = nearest.call(&"get_aim_point") if nearest.has_method(&"get_aim_point") else nearest.global_position
	FX.beam(origin, end, color, 0.35)
	FX.muzzle_flash(origin, fwd, color, true)
	_mecha.play_sfx(&"SFX_FireHeavy", 0.08, -4.0, 1.2)
	_mecha.camera_rig.add_trauma(0.12)
