class_name SpeedStreaks
extends MeshInstance3D
## Líneas de viento al correr con Shift: una malla, una llamada de dibujo, oculta en reposo.
## Cuelga de la cámara del jugador; el shader las hace pasar en contra del avance.

const COUNT: int = 30
static var _shared: ArrayMesh

var _mat := ShaderMaterial.new()
var _k: float = 0.0
var _travel: float = 0.0

func _init() -> void:
	name = "SpeedStreaks"
	mesh = _mesh()
	_mat.shader = load("res://art/mecha/speed_streaks.gdshader")
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE * -60.0, Vector3.ONE * 120.0)
	visible = false

func update(velocity: Vector3, burn: float, delta: float) -> void:
	var speed: float = velocity.length()
	_k = lerpf(_k, burn * clampf((speed - 14.0) / 16.0, 0.0, 1.0), 1.0 - exp(-6.0 * delta))
	visible = _k > 0.02
	if not visible:
		return
	_travel = fposmod(_travel + speed * 1.8 * delta, 60.0)
	if speed > 1.0:
		_mat.set_shader_parameter(&"wind", global_basis.inverse() * (-velocity / speed))
	_mat.set_shader_parameter(&"travel", _travel)
	_mat.set_shader_parameter(&"strength", _k)

static func _mesh() -> ArrayMesh:
	if _shared != null:
		return _shared
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in COUNT:
		var c := Color((float(i) + rng.randf()) / COUNT, rng.randf(), rng.randf(), rng.randf())
		for uv: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
			st.set_color(c)
			st.set_uv(uv)
			st.add_vertex(Vector3(uv.x, uv.y, 0.0))
		for t: int in [0, 1, 2, 2, 1, 3]:
			st.add_index(i * 4 + t)
	_shared = st.commit()
	return _shared
