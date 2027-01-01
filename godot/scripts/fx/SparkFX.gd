class_name SparkFX
extends Node3D
## Partículas sueltas y destellos en dos llamadas de dibujo, sin simulación en la CPU.
## Antes: un CPUParticles3D por efecto (memoria de GPU nueva en cada disparo) y una malla, un
## material y un Tween por destello. Ahora cada partícula se escribe UNA vez, al nacer, y el shader
## la mueve. Solo estilo cómic; el clásico (y las pruebas sin pantalla) siguen con FX._next_emitter.

const MAX_SPARKS: int = 640
const MAX_FLASHES: int = 32

## Ráfaga en preparación: los mismos campos que usaban los efectos sobre CPUParticles3D.
class Burst:
	var pos: Vector3
	var amount: int = 2
	var lifetime: float = 0.5
	var color: Color
	var size: float = 0.5
	var puff: bool = false
	var direction := Vector3.UP
	var spread: float = 45.0
	var initial_velocity_min: float = 0.0
	var initial_velocity_max: float = 0.0
	var gravity := Vector3(0.0, -9.8, 0.0)
	var damping_min: float = 0.0
	var damping_max: float = 0.0
	var emission_shape: int = CPUParticles3D.EMISSION_SHAPE_POINT
	var emission_sphere_radius: float = 1.0
	var emission_box_extents := Vector3.ONE
	var global_basis := Basis.IDENTITY

static var _live: SparkFX
static var made: int = 0

var _sparks: MultiMesh
var _flashes: MultiMesh
var _spark_mat: ShaderMaterial
var _flash_mat: ShaderMaterial
var _now: float = 1.0
var _si: int = 0
var _fi: int = 0
var _queue: Array[Burst] = []
var _rng := RandomNumberGenerator.new()

static func on() -> bool:
	return ArtStyle.current == ArtStyle.Style.CEL

static func instance() -> SparkFX:
	var root: Node = FX._root()
	if not is_instance_valid(_live) or _live.get_parent() != root:
		_live = SparkFX.new()
		_live.name = "SparkFX"
		root.add_child(_live)
	return _live

func _init() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_spark_mat = ShaderMaterial.new()
	_spark_mat.shader = load("res://art/fx/spark.gdshader")
	_flash_mat = ShaderMaterial.new()
	_flash_mat.shader = load("res://art/fx/flash_batch.gdshader")
	_sparks = _multi(MAX_SPARKS, _spark_mat, true)
	_flashes = _multi(MAX_FLASHES, _flash_mat, false)

func _multi(count: int, mat: Material, custom: bool) -> MultiMesh:
	var q := QuadMesh.new()   # 1 × 1: el tamaño va en cada instancia
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = custom
	mm.mesh = q
	mm.instance_count = count
	for i: int in count:
		mm.set_instance_transform(i, Transform3D(Basis(Vector3(-1000.0, 0.01, 0.0), Vector3.ZERO, Vector3.ZERO), Vector3.ZERO))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-400.0, -50.0, -400.0), Vector3(800.0, 300.0, 800.0))
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mi)
	return mm

func _process(delta: float) -> void:
	_now += delta
	_flush()
	_spark_mat.set_shader_parameter(&"now", _now)
	_flash_mat.set_shader_parameter(&"now", _now)

## Quien la pide termina de configurarla en la misma función; nace en el próximo cuadro.
func burst(pos: Vector3, amount: int, lifetime: float, color: Color, size: float, energy: float) -> Burst:
	var b := Burst.new()
	b.pos = pos
	b.amount = amount
	b.lifetime = lifetime
	b.puff = energy <= 0.0
	# Mismos tonos que ArtStyle.particle_material: el vapor y la arena conservan el suyo, el humo va oscuro.
	b.color = Color(0.36, 0.27, 0.24) if b.puff and color.get_luminance() <= 0.8 and color.s <= 0.3 else color
	b.size = size
	if _queue.size() < 48:
		_queue.append(b)
	return b

func _flush() -> void:
	for b: Burst in _queue:
		var dir: Vector3 = (b.global_basis * b.direction).normalized()
		if dir == Vector3.ZERO:
			dir = Vector3.UP
		var u: Vector3 = dir.cross(Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT).normalized()
		var v: Vector3 = dir.cross(u)
		var custom := Color(1.0 if b.puff else 0.0, 0.0, 0.0, 0.0)
		for i: int in b.amount:
			var an: float = _rng.randf() * TAU
			var tilt: float = deg_to_rad(b.spread) * _rng.randf()
			var d: Vector3 = dir * cos(tilt) + (u * cos(an) + v * sin(an)) * sin(tilt)
			var p: Vector3 = b.pos
			if b.emission_shape == CPUParticles3D.EMISSION_SHAPE_SPHERE:
				p += Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn()).limit_length(1.0) * b.emission_sphere_radius
			elif b.emission_shape == CPUParticles3D.EMISSION_SHAPE_BOX:
				p += b.global_basis * (b.emission_box_extents * Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)))
			_si = (_si + 1) % MAX_SPARKS
			_sparks.set_instance_transform(_si, Transform3D(Basis(Vector3(_now, b.lifetime, b.size),
				d * _rng.randf_range(b.initial_velocity_min, b.initial_velocity_max),
				Vector3(b.gravity.y, _rng.randf_range(b.damping_min, b.damping_max), _rng.randf())), p))
			_sparks.set_instance_color(_si, b.color)
			_sparks.set_instance_custom_data(_si, custom)
			made += 1
	_queue.clear()

func flash(pos: Vector3, size: float, color: Color, duration: float, ring: bool) -> void:
	_fi = (_fi + 1) % MAX_FLASHES
	_flashes.set_instance_transform(_fi, Transform3D(Basis(Vector3(_now, duration, size), Vector3(_rng.randf() * TAU, 1.0 if ring else 0.0, 0.0), Vector3.ZERO), pos))
	_flashes.set_instance_color(_fi, color)
