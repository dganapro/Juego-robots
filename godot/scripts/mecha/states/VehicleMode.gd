extends MechaState
## VehicleMode: formas de vehículo de TIERRA (moto del SR-5, transporte blindado
## del TITÁN-V, acorazado terrestre del TITÁN-01).
## Conducción tipo arcade relativa a la cámara: el stick indica hacia dónde ir y el
## vehículo gira hacia allí con un giro máximo (no gira en el sitio a toda velocidad).
## La velocidad se descompone en avance (acelera/frena) y lateral (agarre): con
## poco agarre derrapa. Atropella zombis según velocidad y masa.
##   Espacio = salto corto (la moto salta más) · Shift mantener = turbo · Shift ×2 = boost · R = habilidad del vehículo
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
	thrust(0.15 + 0.6 * effort)

func _drive(delta: float) -> void:
	var yaw: float = mecha.facing_yaw
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var h := Vector3(mecha.velocity.x, 0.0, mecha.velocity.z)
	var v_fwd: float = h.dot(fwd)
	var v_lat: Vector3 = h - fwd * v_fwd
	var dir: Vector3 = mecha.get_move_direction()
	var input_len: float = clampf(dir.length(), 0.0, 1.0)
	var top: float = mecha.vehicle_speed * mecha.move_speed_multiplier * mecha.sprint_factor()
	var target: float = 0.0
	if input_len > 0.1:
		var diff: float = fwd.signed_angle_to(dir.normalized(), Vector3.UP)
		# Giro: limitado, más ágil con algo de velocidad (como un vehículo real).
		var speed_k: float = clampf(absf(v_fwd) / (top * 0.3), 0.0, 1.0)
		var turn: float = mecha.vehicle_turn_speed * (0.4 + 0.6 * speed_k) / sqrt(mecha.mass)
		yaw += clampf(diff, -turn * delta, turn * delta)
		# Pedir ir hacia atrás de la cámara = frenar y girar, no marcha atrás infinita.
		target = top * input_len * (1.0 if absf(diff) < deg_to_rad(100.0) else 0.35)
		v_fwd = move_toward(v_fwd, target, (mecha.vehicle_acceleration if target > v_fwd else mecha.vehicle_brake) / sqrt(mecha.mass) * delta)
	else:
		v_fwd = move_toward(v_fwd, 0.0, mecha.vehicle_brake * 0.6 * delta)
	if pressed(InputSetup.DESCEND):
		v_fwd = move_toward(v_fwd, 0.0, mecha.vehicle_brake * 1.5 * delta)  # freno de mano
		v_lat = v_lat.move_toward(Vector3.ZERO, mecha.vehicle_grip * 0.15 * delta)
	else:
		v_lat = v_lat.move_toward(Vector3.ZERO, mecha.vehicle_grip * delta)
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
