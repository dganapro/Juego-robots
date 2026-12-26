class_name VehicleMode
extends MechaState
## VehicleMode: formas de vehículo de TIERRA (moto del SR-5, transporte blindado
## del TITÁN-V, acorazado terrestre del TITÁN-01).
## Conducción relativa a la cámara con física de vehículo (T2): acelera, frena,
## marcha atrás y gira según velocidad y dirección (ver _drive).
## La velocidad se descompone en avance (acelera/frena) y lateral (agarre): con
## poco agarre derrapa. Atropella zombis según velocidad y masa.
##   Espacio = salto corto (la moto salta más) · Shift mantener = turbo · C (o Shift ×2) = boost · R = habilidad del vehículo
##   Q = volver a robot · disparos con las armas montadas del vehículo.

var _ram_hits: Dictionary = {}     # id de instancia → s hasta poder volver a atropellarlo
var _sphere := SphereShape3D.new()
var _query := PhysicsShapeQueryParameters3D.new()
var _ab: VehicleAbility
var _dust_t: float = 0.0

func enter(_data: Dictionary) -> void:
	_ab = mecha.get_node_or_null("VehicleAbility") as VehicleAbility
	_query.shape = _sphere
	_query.collision_mask = CollisionLayers.ENEMIES
	thrust(0.2)

func exit() -> void:
	mecha.vehicle_reversing = false
	mecha.vehicle_braking = false

func physics_update(delta: float) -> void:
	if try_burst():
		return
	if mecha.consume_input(InputSetup.QUICK_BOOST) and mecha.can_quick_boost():
		go(&"QuickBoost")
		return
	try_vehicle_special()
	if try_transform():
		return
	if not mecha.is_on_floor():
		mecha.apply_gravity(delta)
	elif mecha.consume_input(InputSetup.JUMP_ASCEND):
		var bike: bool = mecha.chassis.vehicle == ChassisData.Vehicle.BIKE
		mecha.velocity.y = mecha.jump_velocity * (0.85 if bike else 0.45)
		mecha.play_sfx(&"SFX_QuickBoost", 0.15, -8.0)
	else:
		mecha.apply_gravity(delta)

	if _ab == null or not _ab.overrides_movement():
		_drive(delta)
	_ram(delta)
	_skid_fx(delta)
	var effort: float = clampf(mecha.horizontal_speed() / mecha.vehicle_speed, 0.0, 1.0)
	thrust(1.0 if mecha.is_afterburning() else 0.15 + 0.6 * effort)

## T2 · física de vehículo (modelo de bicicleta):
##  · El stick sigue siendo relativo a la cámara. Apuntar hacia delante del vehículo
##    = acelerar y girar hacia allí; apuntar hacia ATRÁS = frenar y, ya detenido,
##    MARCHA ATRÁS (la cola va hacia donde apuntas: la dirección se invierte sola).
##  · El giro sale de la velocidad y del ángulo de las ruedas: parado no gira
##    (salvo orugas, que pivotan), y a más velocidad menos ángulo de dirección.
##  · Sin acelerar rueda y se detiene solo; freno de mano (bajar) = derrape.
const REVERSE_ENTER_DEG: float = 115.0   # ángulo stick/morro para pedir marcha atrás
const REVERSE_KEEP_DEG: float = 80.0     # ya en marcha atrás: histéresis
const STOP_SPEED: float = 0.6

## Giro (rad/s) del modelo de bicicleta: v / L · tan(dirección). Marcha atrás invierte el giro.
static func yaw_rate(v_fwd: float, steer: float, wheelbase: float) -> float:
	return v_fwd / maxf(wheelbase, 0.5) * tan(steer)

## Ángulo máximo de dirección según la velocidad (menos a más velocidad).
static func steer_limit(speed: float, top: float, low_deg: float, high_deg: float) -> float:
	return deg_to_rad(lerpf(low_deg, high_deg, clampf(absf(speed) / maxf(top, 1.0), 0.0, 1.0)))

func _drive(delta: float) -> void:
	var yaw: float = mecha.facing_yaw
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var h := Vector3(mecha.velocity.x, 0.0, mecha.velocity.z)
	var v_fwd: float = h.dot(fwd)
	var v_lat: Vector3 = h - fwd * v_fwd
	var dir: Vector3 = mecha.get_move_direction()
	var input_len: float = clampf(dir.length(), 0.0, 1.0)
	var top: float = mecha.vehicle_speed * mecha.move_speed_multiplier * mecha.sprint_factor()
	var m: float = sqrt(maxf(mecha.mass, 0.1))
	var tracked: bool = mecha.chassis != null and mecha.chassis.vehicle == ChassisData.Vehicle.LAND_SHIP
	var throttle: float = 0.0
	var steer_target: float = 0.0
	var pivot_turn: float = 0.0
	if input_len > 0.1:
		var d: Vector3 = dir.normalized()
		var diff: float = fwd.signed_angle_to(d, Vector3.UP)
		var keep: bool = mecha.vehicle_reversing and v_fwd < STOP_SPEED
		var want_reverse: bool = absf(diff) > deg_to_rad(REVERSE_KEEP_DEG if keep else REVERSE_ENTER_DEG)
		if want_reverse:
			throttle = -input_len
			# La cola apunta al stick: girar el cuerpo lo que falta a la cola, con v < 0 → dirección opuesta.
			var back_diff: float = (-fwd).signed_angle_to(d, Vector3.UP)
			steer_target = -back_diff
			pivot_turn = back_diff
		else:
			throttle = input_len
			steer_target = diff
			pivot_turn = diff
	var limit: float = VehicleMode.steer_limit(v_fwd, top, mecha.vehicle_steer_low_deg, mecha.vehicle_steer_high_deg)
	steer_target = clampf(steer_target, -limit, limit)
	mecha.vehicle_steer = move_toward(mecha.vehicle_steer, steer_target, mecha.vehicle_steer_rate * delta)
	# Longitudinal: acelerar, frenar o marcha atrás.
	var braking: bool = false
	if throttle > 0.0:
		if v_fwd < -STOP_SPEED:
			v_fwd = move_toward(v_fwd, 0.0, mecha.vehicle_brake / m * delta)
			braking = true
		else:
			var target: float = top * throttle
			var acc: float = mecha.vehicle_acceleration * mecha.sprint_accel() if target > v_fwd else mecha.vehicle_rolling_drag
			v_fwd = move_toward(v_fwd, target, acc / m * delta)
	elif throttle < 0.0:
		if v_fwd > STOP_SPEED:
			v_fwd = move_toward(v_fwd, 0.0, mecha.vehicle_brake / m * delta)
			braking = true
		else:
			var rev: float = -top * mecha.vehicle_reverse_ratio * -throttle
			var racc: float = mecha.vehicle_acceleration * 0.7 if rev < v_fwd else mecha.vehicle_rolling_drag
			v_fwd = move_toward(v_fwd, rev, racc / m * delta)
	else:
		v_fwd = move_toward(v_fwd, 0.0, mecha.vehicle_rolling_drag * delta)
	mecha.vehicle_reversing = v_fwd < -STOP_SPEED or (throttle < 0.0 and v_fwd <= STOP_SPEED)
	var handbrake: bool = pressed(InputSetup.DESCEND)
	if handbrake:
		v_fwd = move_toward(v_fwd, 0.0, mecha.vehicle_brake * 1.5 * delta)  # freno de mano
		v_lat = v_lat.move_toward(Vector3.ZERO, mecha.vehicle_grip * 0.15 * delta)
		braking = true
	else:
		v_lat = v_lat.move_toward(Vector3.ZERO, mecha.vehicle_grip * delta)
	mecha.vehicle_braking = braking
	# Giro: modelo de bicicleta, con tope por masa; el freno de mano sobrevira.
	var max_yaw: float = mecha.vehicle_turn_speed * 1.3 / m
	var w: float = VehicleMode.yaw_rate(v_fwd, mecha.vehicle_steer, mecha.wheelbase) * (1.4 if handbrake else 1.0)
	if tracked and absf(v_fwd) < top * 0.3 and absf(pivot_turn) > 0.05:
		# Orugas: pivotan sobre sí mismas a poca velocidad.
		w = clampf(pivot_turn * 3.0, -1.0, 1.0) * mecha.vehicle_turn_speed * 0.5 / m
	yaw += clampf(w, -max_yaw, max_yaw) * delta
	mecha.facing_yaw = yaw
	fwd = Vector3(-sin(yaw), 0.0, -cos(yaw))
	var nv: Vector3 = fwd * v_fwd + v_lat
	mecha.velocity.x = nv.x
	mecha.velocity.z = nv.z

## Derrape contundente: polvo desde las ruedas traseras al deslizar de lado
## (o durante el trompo), como máximo cada 0,12 s (emisores del pool de FX).
func _skid_fx(delta: float) -> void:
	_dust_t -= delta
	if _dust_t > 0.0 or not mecha.is_on_floor():
		return
	var fwd := Vector3(-sin(mecha.facing_yaw), 0.0, -cos(mecha.facing_yaw))
	var h := Vector3(mecha.velocity.x, 0.0, mecha.velocity.z)
	var lateral: float = (h - fwd * h.dot(fwd)).length()
	var spinning: bool = _ab != null and _ab.is_active() and _ab.kind == ChassisData.VehicleSpecial.DRIFT_SPIN
	if lateral < 7.0 and not spinning:
		return
	_dust_t = 0.12
	var heavy: float = clampf(mecha.mass, 1.0, 2.5)
	FX.dust(mecha.global_position - fwd * 3.5, 0.6 + 0.3 * heavy)
	if lateral > 11.0 or spinning:   # derrape fuerte: chispas rasantes hacia fuera de la curva
		FX.ground_sparks(mecha.global_position - fwd * 3.0, h - fwd * h.dot(fwd), clampf(lateral / 20.0, 0.5, 1.2) * heavy * 0.7)
	if lateral > 14.0 or spinning:
		mecha.camera_rig.add_trauma(0.03 * heavy)

## Atropello: daño y empuje a los zombis delante si va rápido.
func _ram(delta: float) -> void:
	for k: Variant in _ram_hits.keys():
		_ram_hits[k] = float(_ram_hits[k]) - delta
		if float(_ram_hits[k]) <= 0.0:
			_ram_hits.erase(k)
	var speed: float = mecha.horizontal_speed()
	if speed < mecha.ram_min_speed:
		return
	var fwd: Vector3 = Vector3(mecha.velocity.x, 0.0, mecha.velocity.z) / speed
	var r: float = mecha.chassis.radius * 1.6 if mecha.chassis else 3.0
	_sphere.radius = r
	_query.transform = Transform3D(Basis.IDENTITY, mecha.global_position + Vector3.UP * 2.0 + fwd * r * 0.8)
	_query.exclude = [mecha.get_rid()]
	var k_speed: float = clampf(speed / mecha.vehicle_speed, 0.3, 1.5)
	var hit_any: bool = false
	for res: Dictionary in mecha.get_world_3d().direct_space_state.intersect_shape(_query, 16):
		var body := res.collider as Node3D
		if body == null or not body.has_method(&"take_damage") or _ram_hits.has(body.get_instance_id()):
			continue
		_ram_hits[body.get_instance_id()] = 0.5
		var dmg: float = mecha.ram_damage * k_speed * sqrt(mecha.mass)
		var push: Vector3 = fwd * (12.0 + speed * 0.4) + Vector3.UP * 7.0
		var hp: Vector3 = body.call(&"get_aim_point") if body.has_method(&"get_aim_point") else body.global_position
		if body is Zombie:
			(body as Zombie).take_damage(dmg, hp, push, true, mecha.global_position, 2.0, dmg * 0.8)
			FX.gore(hp, fwd, true)
		else:
			body.call(&"take_damage", dmg, hp, push, true, mecha.global_position, 2.0)
		mecha.add_burst(1.5)
		hit_any = true
	if hit_any:
		mecha.play_sfx(&"SFX_ImpactMetal", 0.1, 0.0, 0.8)
		mecha.camera_rig.add_trauma(0.12)
		# Cada atropello frena un poco (más a los vehículos ligeros).
		mecha.velocity.x *= 1.0 - 0.12 / sqrt(mecha.mass)
		mecha.velocity.z *= 1.0 - 0.12 / sqrt(mecha.mass)
