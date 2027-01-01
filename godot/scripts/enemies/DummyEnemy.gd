class_name DummyEnemy
extends CharacterBody3D
## Enemigo de prueba con tres variantes:
##   STATIC  → recibe golpes y gira hacia el jugador (blanco de calibración).
##   PATROL  → recorre puntos de patrulla (blanco móvil para el apuntado asistido).
##   SHOOTER → dispara proyectiles lentos con aviso previo (prueba de esquiva e
##             indicador direccional de daño).
## Comparte con el GV-3 la interfaz take_damage(); reacciona con retroceso
## físico, destello blanco, aturdimiento por "poise" y reaparece al morir.

signal died
signal health_changed(current: float, maximum: float)

enum Variant { STATIC, PATROL, SHOOTER }

@export var variant: Variant = Variant.STATIC

@export_group("Resistencia")
@export var max_health: float = 700.0
## Daño acumulado que provoca aturdimiento.
@export var poise: float = 200.0
@export var poise_recovery: float = 40.0         # poise/s que se recupera
@export var stagger_duration: float = 1.1
@export var mass: float = 1.0
@export var respawn_time: float = 4.0

@export_group("Física")
@export var gravity_multiplier: float = 2.6
@export var knockback_friction: float = 14.0
@export var turn_speed: float = 4.0

@export_group("Patrulla")
@export var patrol_points_path: NodePath
@export var patrol_speed: float = 10.0
@export var patrol_acceleration: float = 30.0
@export var patrol_wait: float = 0.8

@export_group("Disparador")
@export var fire_interval: float = 2.6
@export var telegraph_time: float = 0.75
@export var projectile_speed: float = 42.0
@export var projectile_damage: float = 70.0
@export var projectile_knockback: float = 22.0
@export var attack_range: float = 240.0
## 0 = dispara a donde está el jugador, 1 = predice por completo su movimiento.
@export_range(0.0, 1.0) var lead_factor: float = 0.45

@export_group("Colores")
@export var color_static: Color = Color(0.85, 0.75, 0.30)
@export var color_patrol: Color = Color(0.30, 0.60, 0.95)
@export var color_shooter: Color = Color(0.92, 0.28, 0.22)

var health: float = 700.0

@onready var visual: Node3D = $Visual
@onready var muzzle: Node3D = $Visual/Torso/Cannon/Muzzle
@onready var health_fill: Node3D = $HealthBar/Fill
@onready var poise_fill: Node3D = $HealthBar/PoiseFill
@onready var health_bar: Node3D = $HealthBar
@onready var collision: CollisionShape3D = $CollisionShape3D

var _dead: bool = false
var _poise_damage: float = 0.0
var _stagger_t: float = 0.0
var _gravity: float = 9.8
var _spawn: Transform3D
var _patrol_points: Array[Vector3] = []
var _patrol_index: int = 0
var _wait_t: float = 0.0
var _fire_t: float = 0.0
var _telegraphing: bool = false
var _meshes: Array[MeshInstance3D] = []
var _flash_mat: StandardMaterial3D
var _eye_mat: StandardMaterial3D
var _flash_tween: Tween

func _ready() -> void:
	add_to_group(&"enemies")
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	_spawn = global_transform
	health = max_health
	for n: Node in visual.find_children("*", "MeshInstance3D", true, false):
		_meshes.append(n as MeshInstance3D)
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_mat.albedo_color = Color(1, 1, 1, 0)
	_apply_variant_look()
	if RigMesh.enabled:
		_meshes = [RigMesh.build(visual, _meshes, AABB(Vector3(-8, -4, -8), Vector3(16, 16, 16)))]
	if variant == Variant.PATROL and not patrol_points_path.is_empty():
		var points := get_node_or_null(patrol_points_path)
		if points != null:
			for c: Node in points.get_children():
				if c is Node3D:
					_patrol_points.append((c as Node3D).global_position)
	_fire_t = fire_interval * randf_range(0.6, 1.0)
	health_changed.emit(health, max_health)

func _apply_variant_look() -> void:
	var col: Color = [color_static, color_patrol, color_shooter][variant]
	var painted: Dictionary = {}   # un material por color: las piezas iguales se dibujan juntas
	for m: MeshInstance3D in _meshes:
		if m.name.begins_with("Armor") and m.material_override is StandardMaterial3D:
			if not painted.has(m.material_override):
				var dup := (m.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
				dup.albedo_color = col
				painted[m.material_override] = dup
			var mat: StandardMaterial3D = painted[m.material_override]
			m.material_override = mat
		elif m.name == "Eye" and m.material_override is StandardMaterial3D:
			_eye_mat = (m.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
			m.material_override = _eye_mat
	$Visual/Torso/Cannon.visible = variant == Variant.SHOOTER

## Fuera de la partida: no se ve, no choca, no se fija ni dispara. Vuelve igual que estaba.
var retired: bool = false
func retire(on: bool) -> void:
	if retired == on:
		return
	retired = on
	visible = not on
	process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT   # sin cuerpo ni disparos
	if on:
		_set_telegraph(0.0)
		_telegraphing = false
		remove_from_group(&"enemies")
	else:
		add_to_group(&"enemies")

func is_targetable() -> bool:
	return not _dead and not retired

func get_aim_point() -> Vector3:
	return global_position + Vector3.UP * 4.2

func _physics_process(delta: float) -> void:
	if _dead:
		return
	if not is_on_floor():
		velocity.y -= _gravity * gravity_multiplier * delta
	_poise_damage = maxf(_poise_damage - poise_recovery * delta, 0.0)
	var h := Vector3(velocity.x, 0.0, velocity.z).move_toward(Vector3.ZERO, knockback_friction * delta)
	velocity.x = h.x
	velocity.z = h.z

	if _stagger_t > 0.0:
		_stagger_t -= delta
		var s: float = clampf(_stagger_t / stagger_duration, 0.0, 1.0)
		visual.rotation.x = lerpf(visual.rotation.x, deg_to_rad(-25.0) * s, 0.3)
	else:
		visual.rotation.x = lerpf(visual.rotation.x, 0.0, 0.2)
		match variant:
			Variant.STATIC:
				_face_player(delta, 0.4)
			Variant.PATROL:
				_update_patrol(delta)
			Variant.SHOOTER:
				_update_shooter(delta)
	move_and_slide()
	_update_bars()

# =====================================================================
# Comportamientos
# =====================================================================
func _player() -> Node3D:
	return get_tree().get_first_node_in_group(&"player") as Node3D

func _player_alive(p: Node3D) -> bool:
	return p != null and (not "alive" in p or p.get("alive"))

func _face_point(point: Vector3, delta: float, speed_mult: float = 1.0) -> void:
	var to: Vector3 = point - global_position
	if Vector2(to.x, to.z).length() < 0.5:
		return
	rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-turn_speed * speed_mult * delta))

func _face_player(delta: float, speed_mult: float) -> void:
	var p := _player()
	if _player_alive(p):
		_face_point(p.global_position, delta, speed_mult)

func _update_patrol(delta: float) -> void:
	if _patrol_points.is_empty():
		return
	var target: Vector3 = _patrol_points[_patrol_index]
	var to := Vector3(target.x - global_position.x, 0.0, target.z - global_position.z)
	if to.length() < 2.5:
		_wait_t += delta
		if _wait_t >= patrol_wait:
			_wait_t = 0.0
			_patrol_index = (_patrol_index + 1) % _patrol_points.size()
		return
	var desired: Vector3 = to.normalized() * patrol_speed
	var h := Vector3(velocity.x, 0.0, velocity.z).move_toward(desired, patrol_acceleration * delta)
	velocity.x = h.x
	velocity.z = h.z
	_face_point(target, delta)

func _update_shooter(delta: float) -> void:
	var p := _player()
	if not _player_alive(p):
		_set_telegraph(0.0)
		return
	var aim: Vector3 = p.global_position + Vector3.UP * 4.0
	var dist: float = global_position.distance_to(aim)
	var los := PhysicsRayQueryParameters3D.create(muzzle.global_position, aim, CollisionLayers.SCENERY)
	var visible_to_me: bool = dist <= attack_range and get_world_3d().direct_space_state.intersect_ray(los).is_empty()
	_face_point(p.global_position, delta, 1.5)
	if not visible_to_me:
		_fire_t = maxf(_fire_t, telegraph_time + 0.3)
		_set_telegraph(0.0)
		return
	_fire_t -= delta
	if _fire_t <= telegraph_time:
		_set_telegraph(1.0 - clampf(_fire_t / telegraph_time, 0.0, 1.0))
	if _fire_t <= 0.0:
		_fire_at(p, aim)
		_fire_t = fire_interval
		_set_telegraph(0.0)

func _fire_at(p: Node3D, aim: Vector3) -> void:
	var vel: Vector3 = p.get("velocity") if p.get("velocity") != null else Vector3.ZERO
	var flight_time: float = muzzle.global_position.distance_to(aim) / projectile_speed
	var predicted: Vector3 = aim + vel * flight_time * lead_factor
	var dir: Vector3 = (predicted - muzzle.global_position).normalized()
	Projectile.fire(self, muzzle.global_position, dir, projectile_speed, {
		"damage": projectile_damage, "heavy": true, "knockback": projectile_knockback,
		"mask": CollisionLayers.ENEMY_PROJECTILE_MASK, "color": Color(1.0, 0.35, 0.15),
		"size": 0.9, "length": 0.9, "lifetime": attack_range / projectile_speed + 1.0})
	FX.muzzle_flash(muzzle.global_position, dir, Color(1.0, 0.4, 0.2), true)
	_play(&"SFX_Shot")

func _set_telegraph(amount: float) -> void:
	_telegraphing = amount > 0.0
	if _eye_mat != null:
		_eye_mat.emission_energy_multiplier = 2.0 + amount * 14.0

# =====================================================================
# Daño
# =====================================================================
func take_damage(amount: float, hit_position: Vector3, knockback: Vector3 = Vector3.ZERO, heavy: bool = false,
		source_position: Vector3 = Vector3.ZERO, poise_multiplier: float = 1.0) -> void:
	if _dead or amount <= 0.0:
		return
	health = maxf(health - amount, 0.0)
	health_changed.emit(health, max_health)
	_poise_damage += amount * (1.5 if heavy else 1.0) * poise_multiplier
	velocity += Vector3(knockback.x, knockback.y * 0.3 + (5.0 if heavy else 0.0), knockback.z) / mass
	_flash(0.9 if heavy else 0.6)
	_play(&"SFX_Hit")
	var killed: bool = health <= 0.0
	GameFeelManager.report_hit(hit_position, amount, heavy, false, source_position, killed)
	if killed:
		_die()
		return
	if _poise_damage >= poise:
		_poise_damage = 0.0
		_stagger_t = stagger_duration
		_set_telegraph(0.0)
		_fire_t = maxf(_fire_t, telegraph_time + 0.5)

func _flash(strength: float) -> void:
	for m: MeshInstance3D in _meshes:
		m.material_overlay = _flash_mat
	_flash_mat.albedo_color.a = strength
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.tween_property(_flash_mat, "albedo_color:a", 0.0, 0.1)
	_flash_tween.tween_callback(func() -> void:
		for m: MeshInstance3D in _meshes:
			m.material_overlay = null)

func _die() -> void:
	_dead = true
	_set_telegraph(0.0)
	died.emit()
	FX.explosion(get_aim_point(), 6.0)
	_play(&"SFX_Explosion")
	visual.visible = false
	health_bar.visible = false
	collision.set_deferred("disabled", true)
	await get_tree().create_timer(respawn_time).timeout
	_respawn()

func _respawn() -> void:
	global_transform = _spawn
	velocity = Vector3.ZERO
	health = max_health
	_poise_damage = 0.0
	_stagger_t = 0.0
	_patrol_index = 0
	_fire_t = fire_interval
	visual.visible = true
	health_bar.visible = true
	collision.set_deferred("disabled", false)
	reset_physics_interpolation()
	_dead = false
	health_changed.emit(health, max_health)

func _update_bars() -> void:
	health_fill.scale.x = maxf(health / max_health, 0.001)
	poise_fill.scale.x = maxf(_poise_damage / poise, 0.001)

func _play(player_name: StringName) -> void:
	var p := get_node_or_null(NodePath("Audio/" + String(player_name))) as AudioStreamPlayer3D
	if p != null and p.stream != null:
		p.bus = &"SFX"
		p.pitch_scale = randf_range(0.92, 1.08)
		p.play()
