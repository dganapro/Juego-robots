class_name SlashWave
extends Node3D
## Onda de tajo (TITÁN-V, cargados de nivel 2, remates): media luna de energía
## que avanza en línea recta y golpea una vez a cada enemigo que cruza.
## La bloquea el escenario. Optimizada: malla, material y consulta compartidos,
## sin luz dinámica (el brillo lo da el glow del entorno).

var direction: Vector3 = Vector3.FORWARD
var speed: float = 75.0
var max_distance: float = 70.0
var damage: float = 100.0
var knockback: float = 24.0
var break_damage: float = -1.0
var width: float = 14.0
var shooter: MechaController
var _travelled: float = 0.0
var _hit: Dictionary = {}
var _mesh: MeshInstance3D

static var _torus: TorusMesh
static var _mats: Dictionary = {}
static var _box: BoxShape3D
static var _query: PhysicsShapeQueryParameters3D

static func launch(p_shooter: MechaController, origin: Vector3, dir: Vector3, distance: float, dmg: float, knock: float,
		color: Color, p_break: float = -1.0) -> SlashWave:
	var w := SlashWave.new()
	w.shooter = p_shooter
	w.direction = dir
	w.max_distance = distance
	w.damage = dmg
	w.knockback = knock
	w.break_damage = p_break
	FX._root().add_child(w)
	w.global_position = origin
	w.look_at(origin + dir, Vector3.UP)
	w._build(color)
	return w

func _build(color: Color) -> void:
	if _torus == null:
		_torus = TorusMesh.new()
		_torus.inner_radius = width * 0.42
		_torus.outer_radius = width * 0.5
		_torus.rings = 24
		_torus.ring_segments = 6
		_box = BoxShape3D.new()
		_query = PhysicsShapeQueryParameters3D.new()
		_query.shape = _box
		_query.collision_mask = CollisionLayers.ENEMIES
	var key: String = color.to_html()
	if not _mats.has(key):
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(color, 0.85)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 4.0
		_mats[key] = mat
	_mesh = MeshInstance3D.new()
	_mesh.mesh = _torus
	_mesh.scale = Vector3(1.0, 0.25, 0.5)
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh.material_override = _mats[key]
	add_child(_mesh)

func _physics_process(delta: float) -> void:
	var step: float = speed * delta
	var space := get_world_3d().direct_space_state
	var wall := PhysicsRayQueryParameters3D.create(global_position, global_position + direction * step, CollisionLayers.SCENERY)
	if not space.intersect_ray(wall).is_empty():
		FX.impact(global_position, -direction, Color(1.0, 0.7, 0.3), true)
		queue_free()
		return
	global_position += direction * step
	_travelled += step
	_box.size = Vector3(width, 8.0, maxf(step, 2.0))
	_query.transform = global_transform
	for res: Dictionary in space.intersect_shape(_query, 32):
		var body := res.collider as Node3D
		if body == null or _hit.has(body.get_instance_id()) or not body.has_method(&"take_damage"):
			continue
		_hit[body.get_instance_id()] = true
		var hp: Vector3 = body.call(&"get_aim_point") if body.has_method(&"get_aim_point") else body.global_position
		var src: Vector3 = shooter.global_position if is_instance_valid(shooter) else global_position
		if body is Zombie:
			(body as Zombie).take_damage(damage, hp, direction * knockback + Vector3.UP * 4.0, true, src, 2.0, break_damage)
			FX.gore(hp, direction, true)
		else:
			body.call(&"take_damage", damage, hp, direction * knockback + Vector3.UP * 4.0, true, src, 2.0)
		FX.slash_impact(hp, direction, Color(1.0, 0.7, 0.3), true)
		if is_instance_valid(shooter):
			shooter.add_burst(1.5)
	var fade: float = 1.0 - _travelled / max_distance
	_mesh.scale = Vector3(1.0 + (1.0 - fade) * 0.4, 0.25, 0.5)
	if _travelled >= max_distance:
		queue_free()
