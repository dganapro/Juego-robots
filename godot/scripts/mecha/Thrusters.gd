class_name Thrusters
extends RefCounted
## Chorros de los propulsores (robot, caza, vehículo y guardián).
##  · Cada chorro cuelga de su tobera real: el marcador mira con +Z hacia donde sale el gas.
##  · Empujan CONTRA el avance: se orientan hasta VECTOR_MAX y, si la tobera mira a otro lado
##    (torso inclinado), ese chorro baja de fuerza en vez de disparar al cielo.
##  · Postcombustión (`burn`): Shift / BOOST mantenido o Quick Boost.

const VECTOR_MAX: float = 0.45
static var _mesh: ArrayMesh

var m: MechaController
var burn: float = 0.0
var _legs: Array[Node3D] = []
var _mat: ShaderMaterial = null

func _init(mecha: MechaController) -> void:
	m = mecha

func bind(legs: Array[Node3D]) -> void:
	_legs = legs
	_mat = null
	for f: Node3D in m.flame_nodes() + legs:
		var core := f.get_node_or_null("Core") as MeshInstance3D
		if core != null and core.material_override is ShaderMaterial:
			_mat = core.material_override
			return

## Dirección (mundo) hacia la que debe salir el gas.
func exhaust_dir() -> Vector3:
	var ref: float = maxf(m.walk_speed, 1.0)
	var h := Vector3(m.velocity.x, 0.0, m.velocity.z)
	var down: float = 0.22
	if not m.is_on_floor():
		down = clampf(0.45 + m.velocity.y / 12.0, 0.2, 1.4)
	var d: Vector3 = -(h / ref).limit_length(1.0) + Vector3.DOWN * down
	return d.normalized()

func update(delta: float) -> void:
	burn = lerpf(burn, 1.0 if m.is_afterburning() else 0.0, 1.0 - exp(-9.0 * delta))
	if burn < 0.004:
		burn = 0.0
	if _mat != null:
		_mat.set_shader_parameter(&"burn", burn)

## Orienta y da tamaño a un chorro. `keep` = fuerza mínima aunque la tobera no esté alineada.
func drive(f: Node3D, level: float, want: Vector3, keep: float = 0.0) -> void:
	var marker := f.get_parent() as Node3D
	var axis: Vector3 = marker.global_basis.z.normalized()
	var dir: Vector3 = axis
	var ang: float = axis.angle_to(want)
	if ang > 0.001 and ang < PI - 0.01:
		dir = axis.rotated(axis.cross(want).normalized(), minf(ang, VECTOR_MAX))
	var power: float = level * maxf(smoothstep(0.1, 0.75, dir.dot(want)), keep)
	f.visible = power > 0.06
	if not f.visible:
		return
	var local: Vector3 = (marker.global_basis.inverse() * dir).normalized()
	var flicker: float = randf_range(0.88, 1.12)
	var w: float = 0.55 + 0.45 * power + 0.12 * burn
	f.basis = Basis(Quaternion(Vector3.UP, local)).scaled_local(Vector3(w, power * flicker * (1.0 + 0.85 * burn), w))

## Malla única del chorro: radio 1 en la boca y largo 1 por +Y. Tamaño real en la escala de Core.
static func plume_mesh() -> ArrayMesh:
	if _mesh != null:
		return _mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base: int = 0
	# capa, segmentos, perfil [y, radio]
	for l: Array in [[0.0, 12, [[0.0, 0.92], [0.1, 1.12], [0.25, 1.1], [0.5, 0.82], [0.75, 0.48], [1.0, 0.12]]],
			[0.5, 8, [[0.0, 0.62], [0.12, 0.6], [0.35, 0.42], [0.7, 0.12]]]]:
		var seg: int = l[1]
		var prof: Array = l[2]
		for r: int in prof.size():
			for s: int in seg + 1:
				var a: float = TAU * float(s) / float(seg)
				st.set_color(Color(l[0], 0.0, 0.0))
				st.set_uv(Vector2(float(s) / float(seg), prof[r][0] / float(prof[-1][0])))
				st.set_normal(Vector3(cos(a), 0.12, sin(a)).normalized())
				st.add_vertex(Vector3(cos(a) * prof[r][1], prof[r][0], sin(a) * prof[r][1]))
		for r: int in prof.size() - 1:
			for s: int in seg:
				var i: int = base + r * (seg + 1) + s
				for t: int in [i, i + 1, i + seg + 1, i + 1, i + seg + 2, i + seg + 1]:
					st.add_index(t)
		base += prof.size() * (seg + 1)
	for s: int in 13:   # boca encendida
		var a: float = TAU * float(s) / 12.0
		st.set_color(Color(1.0, 0.0, 0.0))
		st.set_uv(Vector2(0.0 if s == 12 else 1.0, 0.0))
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(0.0, 0.02, 0.0) if s == 12 else Vector3(cos(a), 0.02, sin(a)))
	for s: int in 12:
		for t: int in [base + s, base + (s + 1) % 12, base + 12]:
			st.add_index(t)
	_mesh = st.commit()
	return _mesh
