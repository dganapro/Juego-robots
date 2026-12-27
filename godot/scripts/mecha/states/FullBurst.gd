extends MechaState
## FullBurst: "todo el arsenal" (estilo GB4). Se activa con la barra de Burst llena.
##  · El mecha se eleva y queda suspendido, invulnerable durante toda la secuencia.
##  · 4 salvas: misiles teledirigidos repartidos entre los N enemigos más cercanos
##    + un rayo pesado al blanco principal en cada salva.
##  · Remate: onda expansiva en área que rompe (Break) y lanza a los zombis.
## Coste: toda la barra. Cancelable solo por muerte. exit() limpia invulnerabilidad.

const DURATION: float = 2.3
const VOLLEYS: PackedFloat32Array = [0.35, 0.8, 1.25, 1.7]
const FINALE_AT: float = 2.0
const TARGET_RANGE: float = 150.0
const FINALE_RADIUS: float = 24.0
const FINALE_DAMAGE: float = 220.0

var _next_volley: int = 0
var _finale_done: bool = false
var _targets: Array[Node3D] = []
var _hover_y: float = 0.0
var _ws: WeaponSystem

func _aim_of(e: Node3D) -> Vector3:
	return e.call(&"get_aim_point") if e.has_method(&"get_aim_point") else e.global_position

func enter(_data: Dictionary) -> void:
	_ws = mecha.get_node_or_null("WeaponSystem") as WeaponSystem
	mecha.guns.elevate_t = DURATION   # torretas de hombro arriba para la andanada
	mecha.consume_burst()
	mecha.invulnerable_time = maxf(mecha.invulnerable_time, DURATION + 0.2)
	mecha.velocity = Vector3(mecha.velocity.x * 0.2, 14.0, mecha.velocity.z * 0.2)
	_hover_y = mecha.global_position.y + 7.0
	_next_volley = 0
	_finale_done = false
	thrust(1.0)
	mecha.play_sfx(&"SFX_Special", 0.0, 2.0, 0.7)
	mecha.camera_rig.fov_kick(8.0)
	mecha.camera_rig.add_trauma(0.35)
	FX.charge_flash(mecha.global_position + Vector3.UP * 4.0, Color(1.0, 0.85, 0.35), 2)
	GameFeelManager.hit_stop(0.08)
	_refresh_targets()

func physics_update(delta: float) -> void:
	var t: float = time_in_state
	# Suspensión: sube hasta _hover_y y se mantiene
	mecha.velocity.y = move_toward(mecha.velocity.y, clampf((_hover_y - mecha.global_position.y) * 4.0, -6.0, 14.0), 60.0 * delta)
	mecha.apply_horizontal_friction(30.0, delta)
	if not _targets.is_empty() and is_instance_valid(_targets[0]):
		var to: Vector3 = _targets[0].global_position - mecha.global_position
		mecha.facing_yaw = atan2(-to.x, -to.z)
	mecha.set_melee_pose(false)
	if _ws != null and not _targets.is_empty() and is_instance_valid(_targets[0]):
		_ws.force_aim(_aim_of(_targets[0]), 0.3)   # el cañón sigue al blanco principal toda la secuencia
	if _next_volley < VOLLEYS.size() and t >= VOLLEYS[_next_volley]:
		_volley(_next_volley)
		_next_volley += 1
	if not _finale_done and t >= FINALE_AT:
		_finale_done = true
		_finale()
	if t >= DURATION:
		go(neutral_state())

func exit() -> void:
	mecha.invulnerable_time = minf(mecha.invulnerable_time, 0.4)

func _refresh_targets() -> void:
	_targets.clear()
	var pos: Vector3 = mecha.global_position
	var cands: Array[Node3D] = []
	for e: Node3D in EnemyRegistry.all(mecha.get_tree()):
		if e.has_method(&"is_targetable") and not e.call(&"is_targetable"):
			continue
		if e.global_position.distance_to(pos) <= TARGET_RANGE:
			cands.append(e)
	cands.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_squared_to(pos) < b.global_position.distance_squared_to(pos))
	var n: int = mini(cands.size(), 6 + mecha.burst_missiles)
	for i: int in n:
		_targets.append(cands[i])

func _volley(index: int) -> void:
	_targets = _targets.filter(func(e: Node3D) -> bool:
		return is_instance_valid(e) and (not e.has_method(&"is_targetable") or e.call(&"is_targetable")))
	if _targets.size() < 3:
		_refresh_targets()
	var count: int = 6 + mecha.burst_missiles
	for i: int in count:
		var target: Node3D = _targets[i % _targets.size()] if not _targets.is_empty() else null
		var tube: Array = _ws.launch_tube(i)
		var spread: Vector3 = ((tube[1] as Vector3) + Vector3(randf_range(-0.2, 0.2), randf_range(0.0, 0.2), randf_range(-0.2, 0.2))).normalized()
		Projectile.fire(mecha, tube[0], spread, 70.0, {
			"damage": 45.0, "knockback": 10.0, "splash_radius": 4.0, "mask": CollisionLayers.PLAYER_PROJECTILE_MASK,
			"color": Color(1.0, 0.75, 0.35), "shape": "missile", "size": 0.42, "length": 2.8, "lifetime": 3.5,
			"homing": target, "turn_rate": 7.0, "poise": 1.5})
	# Rayo pesado al blanco principal
	if not _targets.is_empty():
		var shot: Dictionary = _ws.ability_shot(_aim_of(_targets[0]))
		var origin: Vector3 = shot.origin
		var dir: Vector3 = shot.dir
		Projectile.fire(mecha, origin, dir, 260.0, {
			"damage": 120.0, "heavy": true, "knockback": 26.0, "splash_radius": 8.0,
			"mask": CollisionLayers.PLAYER_PROJECTILE_MASK, "color": Color(0.5, 0.9, 1.0), "size": 0.9, "length": 7.0, "shape": "beam",
			"lifetime": 1.2, "poise": 2.0})
		FX.muzzle_flash(origin, dir, Color(0.5, 0.9, 1.0), true)
	mecha.play_sfx(&"SFX_FireHeavy", 0.06, -2.0, 1.0 + index * 0.08)
	mecha.camera_rig.add_trauma(0.18)

func _finale() -> void:
	var center: Vector3 = mecha.global_position
	center.y = maxf(center.y - 7.0, 0.0)
	var color := Color(1.0, 0.85, 0.4)
	FX.shockwave(center + Vector3.UP * 0.5, FINALE_RADIUS, color)
	FX.explosion(center + Vector3.UP * 2.0, 6.0)
	for e: Node3D in EnemyRegistry.all(mecha.get_tree()).duplicate():
		if not is_instance_valid(e) or not e.has_method(&"take_damage"):
			continue
		var to: Vector3 = e.global_position - center
		var d: float = Vector2(to.x, to.z).length()
		if d > FINALE_RADIUS:
			continue
		var dir: Vector3 = Vector3(to.x, 0.0, to.z).normalized() if d > 0.1 else Vector3.FORWARD
		var push: Vector3 = dir * 22.0 + Vector3.UP * 14.0
		var hp: Vector3 = e.call(&"get_aim_point") if e.has_method(&"get_aim_point") else e.global_position
		if e is Zombie:
			(e as Zombie).take_damage(FINALE_DAMAGE, hp, push, true, mecha.global_position, 3.0, 999.0)
		else:
			e.call(&"take_damage", FINALE_DAMAGE, hp, push, true, mecha.global_position, 3.0)
	GameFeelManager.hit_stop(0.12)
	mecha.camera_rig.add_trauma(0.7)
