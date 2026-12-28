class_name Thrusters
extends RefCounted
## Chorros de los propulsores (robot, caza, vehículo y guardián).
##  · Cada chorro cuelga de su tobera real: el marcador mira con +Z hacia donde sale el gas.
##  · Empujan CONTRA el avance: se orientan hasta VECTOR_MAX y, si la tobera mira a otro lado
##    (torso inclinado), ese chorro baja de fuerza en vez de disparar al cielo.
##  · Postcombustión (`burn`): Shift / BOOST mantenido o Quick Boost.

const VECTOR_MAX: float = 0.45
## E16 · Encendido: segundos que tarda la llama en pasar de roja y corta a su color y largo.
const WARM_S: float = 0.24
const COOL_S: float = 0.30
## Propulsores de frenado (pecho): se crean al usarlos por primera vez.
const RETRO_DECEL: float = 26.0
const NOT_CHEST: Array[String] = ["Plate", "Backpack", "FoldNose", "DeployWing", "Scarf", "RetroFX"]
static var _mesh: ArrayMesh

var m: MechaController
var burn: float = 0.0
## 1 = tobera fría (roja, corta) … 0 = régimen.
var cold: float = 1.0
## Fuerza de los propulsores de frenado y del resplandor del chorro sobre el casco (0..1).
var retro: float = 0.0
var glow: float = 0.0
var _kick: float = 0.0
var _retros: Array[Node3D] = []
var _was_burning: bool = false
var _glow_sent: float = -1.0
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
	var fire: float = m.thrust_now()
	cold = move_toward(cold, 0.0 if fire > 0.18 else 1.0, delta / (WARM_S if fire > 0.18 else COOL_S))
	# Estallido: el golpe de luz del encendido de postcombustión baña la espalda del robot.
	var burning: bool = m.is_afterburning()
	if burning and not _was_burning:
		_kick = 1.0
	_was_burning = burning
	_kick = maxf(_kick - delta * 4.0, 0.0)
	if _mat != null:
		_mat.set_shader_parameter(&"burn", burn)
		_mat.set_shader_parameter(&"cold", cold)
	_update_retro(delta)
	_update_glow(fire)

## Frenar o ir hacia atrás enciende dos chorros en el pecho, hacia el frente.
func _update_retro(delta: float) -> void:
	var goal: float = 0.0
	if m.mode == MechaController.Mode.ROBOT and m.alive and not m.net_puppet and not m.is_transforming():
		var fwd: Vector3 = -m.global_basis.z
		var back: float = -m.velocity.dot(fwd)
		var h := Vector3(m.velocity.x, 0.0, m.velocity.z)
		if (m.is_skating() or not m.is_on_floor()) and back > m.walk_speed * 0.35:
			goal = clampf(back / m.walk_speed, 0.4, 1.0)
		elif m.accel_smooth().dot(fwd) < -RETRO_DECEL / sqrt(m.mass) / sqrt(m.mass) and h.dot(fwd) > m.walk_speed * 0.5:
			goal = 0.85
		elif burn > 0.4 and back > 6.0:
			goal = 1.0
	retro = move_toward(retro, goal, delta / (0.07 if goal > retro else 0.16))
	if retro <= 0.0:
		for f: Node3D in _retros:
			f.visible = false
		return
	if _retros.is_empty():
		_make_retros()
	for f: Node3D in _retros:
		drive(f, retro, (f.get_parent() as Node3D).global_basis.z.normalized())

## Salen de la placa del pecho: la caja del torso dice dónde está su cara delantera.
func _make_retros() -> void:
	var torso: Node3D = m.pivot(&"Spine")
	if torso == null or _mat == null:
		return
	var box := AABB()
	var stack: Array[Node] = torso.get_children()
	while not stack.is_empty():
		var c: Node = stack.pop_back()
		if m.is_pivot(c) or NOT_CHEST.any(func(n: String) -> bool: return String(c.name).begins_with(n)) or (c is Node3D and not (c as Node3D).visible):
			continue   # cabeza, brazos y mochila no cuentan: solo el pecho
		stack.append_array(c.get_children())
		var mi := c as MeshInstance3D
		if mi != null and mi.mesh != null:
			var b: AABB = (torso.global_transform.affine_inverse() * mi.global_transform) * mi.mesh.get_aabb()
			box = b if box.size == Vector3.ZERO else box.merge(b)
	if box.size == Vector3.ZERO:
		return
	var h: float = m.chassis.height if m.chassis != null else 8.0
	for side: float in [-1.0, 1.0]:
		var mk := Marker3D.new()
		mk.name = "RetroFX_L" if side < 0.0 else "RetroFX_R"
		torso.add_child(mk)
		mk.position = Vector3(side * minf(box.size.x * 0.26, h * 0.13), box.position.y + box.size.y * 0.62, box.position.z * 0.80)
		# +Z del marcador = hacia donde sale el gas: al frente, abierto en V y algo hacia arriba.
		mk.basis = Basis.looking_at(-Vector3(side * 0.60, 0.80, -1.0).normalized(), Vector3.UP)
		var f := Node3D.new()
		f.name = "RetroJet"
		mk.add_child(f)
		var core := MeshInstance3D.new()
		core.name = "Core"
		core.mesh = plume_mesh()
		core.material_override = _mat
		core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		core.scale = Vector3(h * 0.030, h * 0.46, h * 0.030)
		f.add_child(core)
		f.visible = false
		_retros.append(f)

## Luz del chorro sobre el casco, calculada en el shader: sin luces dinámicas.
func _update_glow(fire: float) -> void:
	glow = clampf(fire * 0.22 * (1.0 - cold) + burn * 0.35 + _kick * 0.9, 0.0, 1.4)
	if glow < 0.02 and _glow_sent <= 0.0:
		return
	if glow < 0.02:
		glow = 0.0
	_glow_sent = glow
	var from: Vector3 = m.thruster_origin() + m.global_basis.z * 0.9
	for mat: ShaderMaterial in m.hull_materials():
		mat.set_shader_parameter(&"jet_glow", glow)
		mat.set_shader_parameter(&"jet_from", from)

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
	f.basis = Basis(Quaternion(Vector3.UP, local)).scaled_local(Vector3(w, power * flicker * (1.0 + 1.15 * burn) * (1.0 - 0.5 * cold), w))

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
