class_name PlateDebris
extends MeshInstance3D
## Placa desprendida: vuela, rebota en el suelo, se queda un momento y desaparece.
## Sin física ni colisiones (una parábola): barata y con tope de piezas vivas.

const MAX_LIVE: int = 14
const LIFE: float = 5.0
static var _live: Array[PlateDebris] = []
static var _scrap: Mesh

var _v: Vector3
var _w: Vector3
var _t: float = 0.0
var _floor: float = 0.0

static func launch(src: MeshInstance3D, m: MechaController, out: Vector3) -> void:
	var d := _new(m)
	d.mesh = src.mesh
	for i: int in src.get_surface_override_material_count():
		d.set_surface_override_material(i, src.get_surface_override_material(i))
	d._start(src.global_transform, m, out)

static func launch_scrap(pos: Vector3, m: MechaController, out: Vector3) -> void:
	if _scrap == null:
		_scrap = HullMesh.shaped(Vector3(0.9, 0.12, 1.1), {"top": Vector2(0.7, 0.8)})
	var d := _new(m)
	d.mesh = _scrap
	var mat := StandardMaterial3D.new()
	mat.albedo_color = m.chassis.color_primary.darkened(0.25) if m.chassis != null else Color(0.5, 0.5, 0.55)
	mat.roughness = 0.6
	d.material_override = mat
	d._start(Transform3D(Basis.from_euler(Vector3(randf(), randf() * 6.0, randf())), pos), m, out)

static func _new(m: MechaController) -> PlateDebris:
	for i: int in range(_live.size() - 1, -1, -1):
		if not is_instance_valid(_live[i]):
			_live.remove_at(i)
	if _live.size() >= MAX_LIVE:
		(_live.pop_front() as PlateDebris).queue_free()
	var d := PlateDebris.new()
	d.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	m.get_parent().add_child(d)
	_live.append(d)
	return d

func _start(xf: Transform3D, m: MechaController, out: Vector3) -> void:
	# El origen de la pieza es la articulación: girar sobre el centro de la malla.
	var c: Vector3 = mesh.get_aabb().get_center()
	global_transform = xf
	_pivot = c
	_floor = m.global_position.y + 0.15 if m.is_on_floor() else 0.15
	_v = out * randf_range(5.0, 9.0) + Vector3.UP * randf_range(6.0, 10.0) + m.velocity * 0.4 + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3))
	_w = Vector3(randf_range(-9, 9), randf_range(-5, 5), randf_range(-9, 9))

var _pivot: Vector3

func _process(delta: float) -> void:
	_t += delta
	if _t > LIFE:
		queue_free()
		return
	var center: Vector3 = global_transform * _pivot
	_v.y -= 26.0 * delta
	center += _v * delta
	if center.y < _floor and _v.y < 0.0:
		center.y = _floor
		if _v.y < -4.0:
			FX.metal_sparks(center, Vector3.UP, 0.25)
		_v = Vector3(_v.x * 0.55, -_v.y * 0.32 if _v.y < -2.0 else 0.0, _v.z * 0.55)
		_w *= 0.45
	var b: Basis = global_basis
	if _w.length() > 0.05:
		b = Basis(_w.normalized(), _w.length() * delta) * b
	if _t > LIFE - 0.4:
		b = b.scaled(Vector3.ONE * 0.86)
	global_transform = Transform3D(b, center - b * _pivot)
