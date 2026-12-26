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
## Etapa 3 · EMBESTIDA CON ESTELA (todas las formas vehículo): Quick Boost en vehículo
## a ≥ 55 % de la velocidad punta = embestida que barre y LANZA a los enemigos del
## frente, con estela ancha (pool de cintas de FX). No usa la habilidad R ni su recarga.

signal changed(ready_ratio: float)
signal used(kind: ChassisData.VehicleSpecial)
## Embestida con estela: empezó (true) / impactó a n enemigos.
signal ram_dash_started
signal ram_dash_hit(count: int)
var _storm_core: Node3D
## Kage-Pyro: shurikens soltados durante la picada (métricas).
signal dive_shurikens(count: int)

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
## Kage-Pyro · PICADA DE SHURIKENS (planeador kunai): picado hacia la mira
## soltando abanicos de shurikens al suelo y remontada automática al final.
const DIVE_TIME: float = 0.75
const DIVE_SPEED: float = 85.0
const DIVE_PULL_UP: float = 26.0
const DIVE_FAN_INTERVAL: float = 0.12
const DIVE_FAN_COUNT: int = 3
const DIVE_HEAT: float = 15.0
var dive_fans_fired: int = 0
var _dive_fan_t: float = 0.0
## Embestida con estela (Quick Boost en vehículo a alta velocidad).
const RAM_DASH_TIME: float = 0.4
const RAM_DASH_MIN_SPEED_RATIO: float = 0.55
const RAM_DASH_DAMAGE_MULT: float = 1.8

## > 0 mientras dura la embestida con estela.
var ram_t: float = 0.0
## Enemigos alcanzados en la última embestida (pruebas y HUD).
var ram_last_hits: int = 0
var _ram_hit: Dictionary = {}
var _ram_dir: Vector3 = Vector3.FORWARD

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
		or kind == ChassisData.VehicleSpecial.METEOR_STRIKE or kind == ChassisData.VehicleSpecial.SHURIKEN_DIVE)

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
		ChassisData.VehicleSpecial.SHURIKEN_DIVE:
			active_t = DIVE_TIME
			dive_fans_fired = 0
			_dive_fan_t = 0.05
			# Picado: hacia la mira y siempre hacia abajo.
			_dir = Vector3(_dir.x, minf(_dir.y, -0.45), _dir.z).normalized()
			_mecha.invulnerable_time = maxf(_mecha.invulnerable_time, 0.3)
			_mecha.camera_rig.fov_kick(8.0)
			var w := _mecha.get_node_or_null("WeaponSystem") as WeaponSystem
			if w != null:
				w.add_heat(DIVE_HEAT)
			FX.boost_burst(_mecha, _dir)
		ChassisData.VehicleSpecial.STORM_CANNON:
			_pulses_left = STORM_PULSES
			_pulse_t = 0.0
			active_t = STORM_PULSES * STORM_INTERVAL + 0.1
	changed.emit(0.0)
	used.emit(kind)
	return true

## Abanico de shurikens hacia el suelo, por delante del planeador.
func _dive_fan() -> void:
	var w := _mecha.get_node("WeaponSystem") as WeaponSystem
	var flat := Vector3(_dir.x, 0.0, _dir.z).normalized()
	if flat.length() < 0.1:
		flat = _forward()
	var col := Color(1.0, 0.45, 0.15)
	for i: int in DIVE_FAN_COUNT:
		var spread: float = lerpf(-25.0, 25.0, float(i) / float(DIVE_FAN_COUNT - 1))
		var d: Vector3 = (flat.rotated(Vector3.UP, deg_to_rad(spread)) + Vector3.DOWN * 1.3).normalized()
		# Lanzadores del vientre, alternados. Son discos que caen: no siguen el eje del cañón.
		Projectile.fire(_mecha, w.launch_tube(dive_fans_fired + i)[0], d, 110.0, {
			"damage": _damage(), "knockback": 6.0, "poise": 1.8, "splash": 3.0,
			"mask": CollisionLayers.PLAYER_PROJECTILE_MASK, "color": col, "size": 0.9, "length": 0.9,
			"lifetime": 1.6, "shape": "shuriken", "spin": 30.0})
	dive_fans_fired += 1
	dive_shurikens.emit(DIVE_FAN_COUNT)

## Velocidad punta de la forma vehículo actual.
func vehicle_top_speed() -> float:
	return _mecha.flight_speed if _mecha.vehicle_flies() else _mecha.vehicle_speed

## ¿El Quick Boost de ahora sería una embestida? (vehículo y ≥ 55 % de la punta).
func ram_dash_ready() -> bool:
	return _mecha.alive and _mecha.is_vehicle() and _mecha.horizontal_speed() >= vehicle_top_speed() * RAM_DASH_MIN_SPEED_RATIO

func is_ram_dashing() -> bool:
	return ram_t > 0.0

## La llama QuickBoost.enter() si ram_dash_ready(). dir = dirección del dash.
func start_ram_dash(dir: Vector3) -> void:
	ram_t = RAM_DASH_TIME
	ram_last_hits = 0
	_ram_hit.clear()
	_ram_dir = Vector3(dir.x, 0.0 if not _mecha.vehicle_flies() else dir.y, dir.z).normalized()
	_mecha.invulnerable_time = maxf(_mecha.invulnerable_time, 0.18)
	var front: Vector3 = _mecha.global_position + Vector3.UP * 2.0 + _ram_dir * 6.0
	FX.shockwave(front, 6.0, _mecha.chassis.color_flame if _mecha.chassis else Color(1.0, 0.6, 0.3))
	FX.boost_burst(_mecha, _ram_dir)
	_mecha.camera_rig.fov_kick(6.0)
	_mecha.camera_rig.add_trauma(0.2)
	_mecha.play_sfx(&"SFX_QuickBoost", 0.05, 2.0, 0.8)
	ram_dash_started.emit()

## Barrido frontal mientras dura: daña una vez a cada enemigo y lo lanza.
func _ram_dash_tick(delta: float) -> void:
	ram_t -= delta
	var r: float = (_mecha.chassis.radius * 2.2 if _mecha.chassis else 4.0) + 2.0
	_sphere.radius = r
	_query.shape = _sphere
	_query.transform = Transform3D(Basis.IDENTITY, _mecha.global_position + Vector3.UP * 2.0 + _ram_dir * r * 0.7)
	_query.exclude = [_mecha.get_rid()]
	var n: int = 0
	var dmg: float = _mecha.ram_damage * RAM_DASH_DAMAGE_MULT * sqrt(_mecha.mass)
	for res: Dictionary in get_world_3d().direct_space_state.intersect_shape(_query, 24):
		var body := res.collider as Node3D
		if body == null or not body.has_method(&"take_damage") or _ram_hit.has(body.get_instance_id()):
			continue
		_ram_hit[body.get_instance_id()] = true
		var flat := Vector3(_ram_dir.x, 0.0, _ram_dir.z).normalized()
		var to: Vector3 = body.global_position - _mecha.global_position
		to.y = 0.0
		var side: Vector3 = to - flat * to.dot(flat)
		# Lanza hacia delante y un poco hacia fuera (barrido), alto para malabares.
		var push: Vector3 = flat * 20.0 + side.normalized() * 6.0 + Vector3.UP * 15.0
		var hp: Vector3 = body.call(&"get_aim_point") if body.has_method(&"get_aim_point") else body.global_position
		if body is Zombie:
			(body as Zombie).take_damage(dmg, hp, push, true, _mecha.global_position, 2.5, dmg * 1.2)
			FX.gore(hp, flat, true)
		else:
			body.call(&"take_damage", dmg, hp, push, true, _mecha.global_position, 2.5)
		FX.slash_impact(hp, flat, _mecha.chassis.color_glow if _mecha.chassis else Color.WHITE, true)
		_mecha.add_burst(2.0)
		n += 1
	if n > 0:
		if ram_last_hits == 0:
			GameFeelManager.hit_stop(0.05)
		ram_last_hits += n
		_mecha.camera_rig.add_trauma(0.15)
		_mecha.play_sfx(&"SFX_ImpactMetal", 0.08, 0.0, 0.75)
		ram_dash_hit.emit(n)
	if ram_t <= 0.0 or not _mecha.is_vehicle():
		ram_t = 0.0

func _physics_process(delta: float) -> void:
	if ram_t > 0.0:
		_ram_dash_tick(delta)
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
		ChassisData.VehicleSpecial.SHURIKEN_DIVE:
			var dive_t: float = 1.0 - clampf(active_t / DIVE_TIME, 0.0, 1.0)
			var v: Vector3 = _dir * DIVE_SPEED
			if dive_t > 0.7 or _mecha.global_position.y < 4.0:
				v.y = DIVE_PULL_UP   # remonta al final (o si va a tocar el suelo)
			_mecha.velocity = v
			_dive_fan_t -= delta
			if _dive_fan_t <= 0.0 and dive_t <= 0.75:
				_dive_fan_t += DIVE_FAN_INTERVAL
				_dive_fan()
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
	# Sale por el cañón del vientre, hacia lo que marca la mira (o el blanco asistido).
	var w := _mecha.get_node("WeaponSystem") as WeaponSystem
	var shot: Dictionary = w.ability_shot(w._target_point(w.target) if is_instance_valid(w.target) else w.aim_point)
	var origin: Vector3 = shot.origin
	var dir: Vector3 = shot.dir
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
	# Los pulsos salen del reactor del pecho, que en el acorazado queda en la proa.
	if not is_instance_valid(_storm_core):
		_storm_core = _mecha.visual.find_child("JetStormCore", true, false) as Node3D
	var origin: Vector3 = _storm_core.global_position if _storm_core != null else _mecha.global_position + Vector3.UP * 4.0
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
