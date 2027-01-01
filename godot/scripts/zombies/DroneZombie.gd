class_name DroneZombie
extends Zombie
## AVISPA (Role.DRONE): dron volador. Rodea al objetivo en el aire, se detiene un instante
## (el ojo se enciende: aviso) y dispara una ráfaga adelantándose a su movimiento.
##  · Como mucho MAX_SHOOTERS disparan a la vez: aprieta sin volverse injusto.
##  · Si le apuntan, da un quiebro lateral (más a menudo en oleadas altas).
##  · La espada y los golpes pesados lo derriban un momento.

const MAX_SHOOTERS: int = 3
const BURST: int = 3
const BURST_GAP: float = 0.13
const ORBIT_SPEED: float = 0.55
const MIN_ALT: float = 6.0
const MAX_ALT: float = 24.0
## No sale de la arena: fuera de los muros quedaba atascada y la oleada no terminaba nunca.
const BOUND: float = ArenaMap.HALF - 6.0

static var _shooters: int = 0
static var _body_mesh: ArrayMesh
static var _eye_mesh: ArrayMesh

var _orbit: float = 0.0
var _alt: float = 11.0
var _shots: int = 0
var _shot_t: float = 0.0
var _firing: bool = false
var _dodge_cd: float = 1.0
var _dodge: Vector3 = Vector3.ZERO
var _blocked_ahead: bool = false
var _rotors: Array[Node3D] = []

func activate(pos: Vector3) -> void:
	super.activate(pos + Vector3.UP * randf_range(12.0, 18.0))
	_orbit = randf() * TAU
	_alt = randf_range(8.0, 14.0)
	_dodge = Vector3.ZERO
	_dodge_cd = randf_range(0.8, 2.0)

## Patrulla alta: ronda por encima de las azoteas (la pide el WaveDirector, nunca en Resistencia).
func fly_high() -> void:
	_alt = randf_range(26.0, 36.0)

func deactivate() -> void:
	_end_burst()
	super.deactivate()

## Eliminada sin pasar por deactivate (recarga de escena): devuelve su turno de disparo.
func _exit_tree() -> void:
	_end_burst()

func _die(hit_position: Vector3) -> void:
	_end_burst()
	FX.explosion(get_aim_point(), 3.5)
	for r: Node3D in _rotors.slice(0, 1 if CombatFX.rng.randf() < 0.5 else 2):
		PlateDebris.launch_limb(r, 0.0, velocity, (r.global_position - global_position).normalized(), false)
	super._die(hit_position)

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if active and not net_puppet:
		global_position.x = clampf(global_position.x, -BOUND, BOUND)
		global_position.z = clampf(global_position.z, -BOUND, BOUND)

func get_aim_point() -> Vector3:
	return global_position + Vector3.UP * data.height * 0.4

func _fall(delta: float) -> void:
	# Aturdido o lanzado cae; volando se sostiene solo.
	if state == Z.STAGGER or state == Z.AIRBORNE:
		velocity.y -= _gravity * 0.6 * delta
		if state == Z.AIRBORNE and _state_t > 0.9:
			_set_state(Z.STAGGER)

func _set_state(s: Z) -> void:
	if s != Z.WINDUP and s != Z.RECOVER:
		_end_burst()
	super._set_state(s)

func _end_burst() -> void:
	if _firing:
		_firing = false
		_shooters = maxi(_shooters - 1, 0)
	_shots = 0

func _chase(delta: float) -> void:
	if not _target_valid():
		velocity = velocity.move_toward(Vector3.ZERO, 20.0 * delta)
		return
	var tp: Vector3 = _target_pos()
	_orbit += ORBIT_SPEED * _strafe_sign * delta
	var r: float = data.preferred_distance
	var want: Vector3 = tp + Vector3(cos(_orbit) * r, 0.0, sin(_orbit) * r)
	want.x = clampf(want.x, -BOUND + 4.0, BOUND - 4.0)
	want.z = clampf(want.z, -BOUND + 4.0, BOUND - 4.0)
	want.y = maxf(tp.y + _alt + sin(_state_t * 1.3 + _orbit) * 2.0, MIN_ALT)
	want.y = minf(want.y, maxf(MAX_ALT, _alt + 4.0) + maxf(tp.y - 8.0, 0.0))
	var to: Vector3 = want - global_position
	var desired: Vector3 = to.limit_length(12.0) / 12.0 * data.move_speed
	if _tick % 6 == 0:
		# Parada contra un obstáculo, mira hacia donde quiere ir: si no, nunca lo rodeaba.
		var ahead: Vector3 = velocity if velocity.length() > 2.0 else Vector3(to.x, 0.0, to.z)
		var q := PhysicsRayQueryParameters3D.create(global_position, global_position + ahead.normalized() * 9.0, CollisionLayers.SCENERY)
		_blocked_ahead = not get_world_3d().direct_space_state.intersect_ray(q).is_empty()
	if _blocked_ahead:   # sube por encima del obstáculo
		desired = Vector3(desired.x * 0.25, data.move_speed * 0.8, desired.z * 0.25)
	if _tick % 3 == 0:
		_sep = _separation()
	desired += _sep * data.move_speed * 0.7
	_try_dodge(delta)
	desired += _dodge
	velocity = velocity.move_toward(desired, data.acceleration * delta)
	_face(tp, delta, 1.4)
	if _attack_cd <= 0.0 and not _firing and _shooters < MAX_SHOOTERS \
			and global_position.distance_to(tp) <= data.attack_range and _has_line_of_sight(tp):
		_firing = true
		_shooters += 1
		super._set_state(Z.WINDUP)

## Quiebro cuando el jugador lo tiene en la mira.
func _try_dodge(delta: float) -> void:
	_dodge = _dodge.move_toward(Vector3.ZERO, 90.0 * delta)
	_dodge_cd -= delta
	if _dodge_cd > 0.0:
		return
	var ws := _target.get_node_or_null("WeaponSystem") as WeaponSystem
	if ws == null or ws.target != self or ws._since_shot > 0.4:
		return
	_dodge_cd = lerpf(3.4, 1.6, skill)
	var side: Vector3 = (_target_pos() - global_position).normalized().cross(Vector3.UP) * (1.0 if randf() < 0.5 else -1.0)
	_dodge = side * data.move_speed * lerpf(1.4, 2.2, skill)
	velocity += _dodge * 0.6
	_strafe_sign = -_strafe_sign

func _strike() -> void:
	# Ráfaga: sigue en WINDUP hasta soltar los tres disparos.
	_shot_t -= get_physics_process_delta_time()
	_face(_target_pos(), get_physics_process_delta_time(), 2.0)
	if _shot_t > 0.0 or not _target_valid():
		if not _target_valid():
			_set_state(Z.CHASE)
		return
	_shot_t = BURST_GAP
	_shots += 1
	_shoot()
	if _shots >= BURST:
		_attack_cd = data.attack_cooldown * lerpf(1.0, 0.7, skill) * randf_range(0.85, 1.2)
		_set_state(Z.CHASE)

func _shoot() -> void:
	var muzzle: Vector3 = global_position + Vector3.DOWN * 0.08 - global_basis.z * 1.8
	var tp: Vector3 = _target_pos() + Vector3.UP * 3.5
	var tv: Variant = _target.get("velocity")
	if tv != null:
		tp += (tv as Vector3) * (muzzle.distance_to(tp) / data.projectile_speed) * lerpf(0.45, 1.0, skill)
	var dir: Vector3 = (tp - muzzle).normalized()
	var spread: float = lerpf(0.030, 0.012, skill)
	dir = (dir + Vector3(randfn(0.0, spread), randfn(0.0, spread), randfn(0.0, spread))).normalized()
	Projectile.fire(self, muzzle, dir, data.projectile_speed, {
		"damage": data.projectile_damage * threat, "knockback": 3.0, "mask": CollisionLayers.ENEMY_PROJECTILE_MASK,
		"color": data.color_glow, "size": 0.32, "length": 3.4, "lifetime": 2.2})
	FX.muzzle_flash(muzzle, dir, data.color_glow, false)
	_play(&"hit", 2.2)

func _build() -> void:
	var shape := SphereShape3D.new()
	shape.radius = data.height * 0.5
	_shape = CollisionShape3D.new()
	_shape.shape = shape
	add_child(_shape)
	_glow_mat = _material("glow", data.color_glow, 0.3, 2.0).duplicate() as StandardMaterial3D
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)
	if merge_enabled and MODELS.has(data.id):
		_build_model(MODELS[data.id], data.height / 3.6)
		for sn: String in ["L", "R"]:
			_rotors.append(_pivots[StringName("Rotor_" + sn)])
		_finish_build()
		return
	if _body_mesh == null:
		_make_meshes()
	for part: Array in [[_body_mesh, _material("drone", Color(0.34, 0.36, 0.50), 0.5, 0.32), true], [_eye_mesh, _glow_mat, false]]:
		var mi := MeshInstance3D.new()
		mi.mesh = part[0]
		mi.material_override = part[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if part[2] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_visual.add_child(mi)
	for sd: float in [-1.0, 1.0]:
		var ro := MeshInstance3D.new()
		var ring := TorusMesh.new()
		ring.inner_radius = 0.62
		ring.outer_radius = 0.80
		ring.rings = 14
		ring.ring_segments = 4
		ro.mesh = ring
		ro.material_override = _glow_mat
		ro.position = Vector3(1.75 * sd, 0.15, 0.25)
		ro.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_visual.add_child(ro)
		_rotors.append(ro)
	_finish_build()

static func _make_meshes() -> void:
	var body := SurfaceTool.new()
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	var add := func(size: Vector3, pos: Vector3, rot: Vector3) -> void:
		body.append_from(BevelMesh.box(size), 0, Transform3D(Basis.from_euler(rot), pos))
	add.call(Vector3(1.25, 0.95, 2.1), Vector3.ZERO, Vector3.ZERO)
	add.call(Vector3(0.75, 0.5, 1.3), Vector3(0.0, 0.55, 0.35), Vector3(-0.2, 0.0, 0.0))
	add.call(Vector3(0.28, 0.28, 1.9), Vector3(0.0, -0.62, -0.75), Vector3.ZERO)
	add.call(Vector3(0.16, 0.9, 0.8), Vector3(0.0, 0.75, 1.15), Vector3(-0.45, 0.0, 0.0))
	for sd: float in [-1.0, 1.0]:
		add.call(Vector3(1.3, 0.2, 0.7), Vector3(1.05 * sd, 0.15, 0.25), Vector3(0.0, 0.0, 0.16 * sd))
		add.call(Vector3(0.22, 0.7, 1.5), Vector3(2.55 * sd, 0.1, -0.05), Vector3(0.0, 0.18 * sd, -0.3 * sd))
	_body_mesh = body.commit()
	var eye := SurfaceTool.new()
	eye.begin(Mesh.PRIMITIVE_TRIANGLES)
	eye.append_from(BevelMesh.box(Vector3(0.85, 0.30, 0.16)), 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.08, -1.08)))
	eye.append_from(BevelMesh.box(Vector3(0.55, 0.30, 0.14)), 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 1.08)))
	_eye_mesh = eye.commit()

func _animate(delta: float) -> void:
	# Se inclina hacia donde acelera; aturdido, da tumbos.
	var lv: Vector3 = global_basis.inverse() * velocity
	var ref: float = maxf(data.move_speed, 1.0)
	var goal := Vector3(clampf(lv.z / ref, -1.2, 1.2) * 0.35, 0.0, clampf(-lv.x / ref, -1.5, 1.5) * 0.5)
	if state == Z.STAGGER or state == Z.AIRBORNE:
		goal += Vector3(sin(_state_t * 17.0), 0.0, cos(_state_t * 13.0)) * 0.5
	_visual.rotation = _visual.rotation.lerp(goal, 1.0 - exp(-7.0 * delta))
	if _model != "":
		# Rotores en contra, abdomen que cuelga del vuelo y cabeza fija en el blanco.
		var spin: float = 9.0 if state == Z.STAGGER or state == Z.AIRBORNE else 38.0
		for i: int in _rotors.size():
			_rotors[i].rotation.y = wrapf(_rotors[i].rotation.y + spin * delta * (1.0 if i == 0 else -1.0), -PI, PI)
		var curl: float = 0.55 if state == Z.WINDUP else 0.12 + sin(_state_t * 5.0 + _orbit) * 0.08 - goal.x * 0.9
		_rx(&"Abdomen", curl, 1.0 - exp(-8.0 * delta))
		_rx(&"Head", -_visual.rotation.x * 0.8 - (0.10 if state == Z.WINDUP else 0.0), 1.0 - exp(-10.0 * delta))
		if _rig != null:
			_rig.sync()
		return
	for i: int in _rotors.size():
		_rotors[i].rotation.x = sin(_state_t * 30.0 + i) * 0.10
