class_name KageKit
extends RefCounted
## KAGE-PYRO con armadura de samurái ígneo (piezas de tools/blender/kage_build.py): lo que no
## es una pieza de pivote. Alas de hojas, caza por piezas, katana en la mano, vaina, capa y fuego.
## Las hojas de ala son la MISMA malla en el robot (abanico) y en el caza (delta): TransformFold
## las lleva de una pose a la otra y el cambio de forma no se nota.
## Todo sin luces. Si faltan los .glb no hace nada y queda el modelo procedural.

const BLADES: PackedStringArray = ["a", "b", "c"]
## Abanico del robot: ángulo desde la vertical (grados), escala y profundidad en la mochila.
const FAN: Dictionary = {"a": [14.0, 0.90, 0.10], "b": [-4.0, 0.88, 0.24], "c": [-20.0, 0.84, 0.38]}
## Centro de la cuerda en la raíz de cada hoja (Z de la pieza): el gozne del abanico.
const ROOT_Z: Dictionary = {"a": -1.5, "b": 0.2, "c": 1.7}
## Raíz de las hojas en el caza (Airframe).
const JET_ROOT := Vector3(1.05, 0.02, 0.0)
## Giro de la katana en la mano con el brazo en guardia.
const KATANA_REST := Vector3(0.62, 0.0, 0.16)
const CAPE_SIZE := Vector2(2.7, 5.2)

static var _fire_mats: Dictionary = {}
static var _meshes: Dictionary = {}

static func attach(visual: Node3D, mats: Dictionary, data: ChassisData) -> void:
	if not ModelLibrary.has_model(ModelLibrary.slot_path(data.model_set, "wing_a_l")):
		return
	var pack := visual.find_child("Backpack", true, false) as Node3D
	var pelvis := visual.find_child("Pelvis", true, false) as Node3D
	var spine := visual.find_child("Spine", true, false) as Node3D
	var hand := visual.find_child("Elbow_R", true, false) as Node3D
	# Bufanda, vaina y empuñadura por código (ChassisBuilder las respeta): aquí tienen su versión propia.
	for old: Node in [spine, pack]:
		for c: Node in old.get_children():
			if c is MeshInstance3D and (String(c.name).begins_with("Scarf") or String(c.name) in ["Saya", "Tsuka"]):
				old.remove_child(c)
				c.free()
	for sd: float in [-1.0, 1.0]:
		var s: String = "L" if sd < 0.0 else "R"
		for b: String in BLADES:
			var f: Array = FAN[b]
			var a: float = deg_to_rad(f[0])
			var d := Vector3(sin(a) * sd, -cos(a), 0.0)
			# Envergadura hacia afuera y abajo, cara roja al frente, puntas algo hacia atrás.
			var x: Vector3 = d * sd
			var basis := Basis(x, Vector3(0, 0, -1), x.cross(Vector3(0, 0, -1)))
			basis = Basis(Vector3.RIGHT, 0.16) * Basis(Vector3.UP, -sd * 0.20) * basis
			basis = basis.scaled_local(Vector3.ONE * float(f[1]))
			var hinge := Vector3(0.74 * sd, 0.55 - 0.22 * BLADES.find(b), f[2])
			var piv := _pivot(pack, "WingBlade_%s_%s" % [b.to_upper(), s], Transform3D(basis, hinge - basis * Vector3(0.0, 0.0, ROOT_Z[b])))
			_piece(piv, data, mats, "wing_%s_l" % b, sd > 0.0, 2)
	_wing_fire(pack)
	# Las toberas van modeladas en la mochila: la llama sigue colgando de su pivote orientable.
	for s: String in ["L", "R"]:
		var noz := pack.get_node_or_null("Nozzle_" + s) as Node3D
		if noz != null:
			for c: Node in noz.get_children():
				if c is MeshInstance3D:
					noz.remove_child(c)
					c.free()
	# --- Vaina (modelada en la pelvis) y katana en la mano ---
	_pivot(pelvis, "Saya", Transform3D(Basis.IDENTITY, Vector3(-1.12, 0.16, -0.30)))
	var k := _pivot(hand, "Katana", Transform3D(Basis.from_euler(KATANA_REST), Vector3(0.0, -1.66, -0.02)))
	var km := _only_mesh(_piece(k, data, mats, "katana", false, 4))
	km.name = "BladeEdge"
	for i: int in km.mesh.get_surface_count():
		var sm: Material = km.get_active_material(i)
		if sm != null and sm.resource_name.contains("blade"):
			km.set_meta(&"edge", i)
	km.set_surface_override_material(int(km.get_meta(&"edge")), blade_material(false))
	var bf := _sheet(k, "BladeFire", _ribbon_mesh("blade", _blade_line(), Vector3(0.0, 0.12, 0.62), Vector3(0.05, 0.10, 0.40)), 7.0, 1.0)
	bf.name = "BladeFire"
	_pivot(k, "Tip", Transform3D(Basis.IDENTITY, Vector3(0.0, -5.6, -0.6)))
	# --- Capa rasgada en llamas ---
	var cape := MeshInstance3D.new()
	cape.name = "Scarf_A"
	cape.mesh = _cape_mesh()
	cape.position = Vector3(0.0, 2.10, 1.25)
	cape.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cm := ShaderMaterial.new()
	cm.shader = load("res://art/mecha/burning_cape.gdshader")
	cape.material_override = cm
	spine.add_child(cape)
	_embers(spine)
	# Velo de llamas de la transformación (material propio: TransformFold cambia su fuerza).
	var veil := MeshInstance3D.new()
	veil.name = "TransformFire"
	veil.mesh = _veil_mesh()
	var vm: ShaderMaterial = fire_material(9.0, 0.99).duplicate() as ShaderMaterial
	vm.set_shader_parameter(&"energy", 0.8)
	vm.set_shader_parameter(&"root_fade", 0.35)
	vm.set_shader_parameter(&"speed", 3.2)
	veil.material_override = vm
	veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	veil.visible = false
	visual.add_child(veil)
	_build_jet(visual, mats, data)

# --------------------------------------------------------------------- caza
static func _build_jet(visual: Node3D, mats: Dictionary, data: ChassisData) -> void:
	var frame := visual.find_child("Airframe", true, false) as Node3D
	if frame == null:
		return
	for c: Node in frame.get_children():
		if c is MeshInstance3D:
			frame.remove_child(c)
			c.free()
	_piece(_pivot(frame, "JetNose", Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -2.5))), data, mats, "jet_nose", false, 0)
	_piece(_pivot(frame, "JetBody", Transform3D.IDENTITY), data, mats, "jet_body", false, 0)
	for sd: float in [-1.0, 1.0]:
		var s: String = "L" if sd < 0.0 else "R"
		var right: bool = sd > 0.0
		for b: String in BLADES:
			_piece(_pivot(frame, "JetBlade_%s_%s" % [b.to_upper(), s], Transform3D(Basis(Vector3.BACK, sd * 0.05), Vector3(JET_ROOT.x * sd, JET_ROOT.y, JET_ROOT.z))), data, mats, "wing_%s_l" % b, right, 0)
		_piece(_pivot(frame, "JetEngine_" + s, Transform3D(Basis.IDENTITY, Vector3(1.28 * sd, 0.42, 2.7))), data, mats, "jet_engine_l", right, 0)
		_piece(_pivot(frame, "JetTail_" + s, Transform3D(Basis(Vector3.BACK, -sd * 0.42), Vector3(1.62 * sd, 0.72, 2.9))), data, mats, "jet_tail_l", right, 0)
		(frame.get_node("JetThrusterFX_" + s) as Node3D).position = Vector3(1.28 * sd, 0.42, 5.78)
		# Cintas de fuego en las puntas (mismo pivote que ondea en vuelo).
		var w := frame.get_node("ScarfWing_" + s) as Node3D
		w.position = Vector3(5.6 * sd, 0.12, 3.4)
		for c: Node in w.get_children():
			w.remove_child(c)
			c.free()
		_sheet(w, "TipFire", _ribbon_mesh("tip", PackedVector3Array([Vector3(-1.0, 0, 0.1), Vector3(-0.4, 0, 0.5), Vector3(0.3, 0, 0.7)]), Vector3(0.2, 0.0, 2.6), Vector3(0.2, 0.0, 2.2)), 4.0, 1.0)

# --------------------------------------------------------------------- fuego
## Material de llama compartido por densidad y fuerza.
static func fire_material(density: float, strength: float) -> ShaderMaterial:
	var key: String = "%.1f_%.2f" % [density, strength]
	if not _fire_mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://art/mecha/fire_sheet.gdshader")
		m.set_shader_parameter(&"density", density)
		m.set_shader_parameter(&"strength", strength)
		_fire_mats[key] = m
	return _fire_mats[key]

static func blade_material(fusion: bool) -> ShaderMaterial:
	var key: String = "blade_%s" % fusion
	if not _fire_mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://art/mecha/katana_fire.gdshader")
		m.set_shader_parameter(&"heat", 1.0 if fusion else 0.0)
		_fire_mats[key] = m
	return _fire_mats[key]

## Fusión ígnea: hoja al blanco y llamas más altas.
static func set_blade_fusion(katana: Node3D, on: bool) -> void:
	var e := katana.find_child("BladeEdge", true, false) as MeshInstance3D
	e.set_surface_override_material(int(e.get_meta(&"edge")), blade_material(on))
	var f := katana.get_node("BladeFire") as MeshInstance3D
	f.material_override = fire_material(9.0, 1.45) if on else fire_material(7.0, 1.0)

## Fuego en el canto de las dos hojas grandes del robot: una sola malla en la mochila.
static func _wing_fire(pack: Node3D) -> void:
	if not _meshes.has("wings"):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for sd: float in [-1.0, 1.0]:
			var m := _ribbon_mesh("wing%d" % int(sd), PackedVector3Array([Vector3(2.0 * sd, 0.05, 0.55), Vector3(3.6 * sd, 0.05, 1.7), Vector3(5.0 * sd, 0.05, 2.8), Vector3(6.5 * sd, 0.05, 3.75)]),
				Vector3(-0.1 * sd, 0.35, 0.9), Vector3(0.7 * sd, 0.35, 1.0))
			st.append_from(m, 0, (pack.get_node("WingBlade_A_" + ("L" if sd < 0.0 else "R")) as Node3D).transform)
		_meshes["wings"] = st.commit()
	_sheet(pack, "WingFire", _meshes["wings"], 6.0, 0.72)

static func _blade_line() -> PackedVector3Array:
	var out := PackedVector3Array()
	for i: int in 9:
		var s: float = float(i) / 8.0
		out.append(Vector3(0.0, -0.5 - 5.1 * s, -0.62 * s * s - 0.12))
	return out

## Lámina de fuego a lo largo de una línea: sale de ella en la dirección out0 → out1.
static func _ribbon_mesh(key: String, line: PackedVector3Array, out0: Vector3, out1: Vector3) -> ArrayMesh:
	if _meshes.has(key):
		return _meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = line.size()
	for i: int in n:
		var u: float = float(i) / float(n - 1)
		var o: Vector3 = out0.lerp(out1, u)
		for j: int in 2:
			st.set_uv(Vector2(u, float(j)))
			st.add_vertex(line[i] + o * float(j))
	for i: int in n - 1:
		for t: int in [0, 1, 2, 2, 1, 3]:
			st.add_index(i * 2 + t)
	_meshes[key] = st.commit()
	return _meshes[key]

static func _sheet(parent: Node3D, n: String, mesh: Mesh, density: float, strength: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	mi.mesh = mesh
	mi.material_override = fire_material(density, strength)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func _veil_mesh() -> ArrayMesh:
	var line := PackedVector3Array()
	for i: int in 21:
		var a: float = TAU * float(i) / 20.0
		line.append(Vector3(cos(a) * 2.6, 0.1, sin(a) * 2.6))
	return _ribbon_mesh("veil", line, Vector3(0.0, 8.2, 0.0), Vector3(0.0, 8.2, 0.0))

static func _cape_mesh() -> ArrayMesh:
	if _meshes.has("cape"):
		return _meshes["cape"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx: int = 14
	var ny: int = 10
	for j: int in ny + 1:
		for i: int in nx + 1:
			var u: float = float(i) / nx
			var v: float = float(j) / ny
			var w: float = CAPE_SIZE.x * lerpf(0.62, 1.0, v)
			var c: float = (u - 0.5) * 2.0
			st.set_uv(Vector2(u, v))
			st.set_normal(Vector3(c * 0.4, 0.2, 1.0).normalized())
			st.add_vertex(Vector3((u - 0.5) * w, -v * CAPE_SIZE.y, -0.25 * c * c + 0.30 * v))
	for j: int in ny:
		for i: int in nx:
			var a: int = j * (nx + 1) + i
			for t: int in [a, a + 1, a + nx + 1, a + 1, a + nx + 2, a + nx + 1]:
				st.add_index(t)
	_meshes["cape"] = st.commit()
	return _meshes["cape"]

static func _embers(spine: Node3D) -> void:
	var p := CPUParticles3D.new()
	p.name = "Embers"
	p.amount = 14
	p.lifetime = 1.5
	p.local_coords = false
	p.position = Vector3(0.0, 0.6, 1.0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(1.9, 1.8, 0.5)
	p.direction = Vector3.UP
	p.spread = 28.0
	p.gravity = Vector3(0.0, 2.0, 0.0)
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 3.2
	p.scale_amount_min = 0.4
	p.scale_amount_max = 1.0
	var q := QuadMesh.new()
	q.size = Vector2(0.15, 0.15)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.52, 0.12)
	m.albedo_texture = FX._soft_dot()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	q.material = m
	p.mesh = q
	spine.add_child(p)

# --------------------------------------------------------------------- piezas
static func _pivot(parent: Node3D, n: String, t: Transform3D) -> Node3D:
	var p := Node3D.new()
	p.name = n
	p.transform = t
	parent.add_child(p)
	return p

static func _piece(parent: Node3D, data: ChassisData, mats: Dictionary, slot: String, mirrored: bool, zone: int) -> Node3D:
	var path: String = ModelLibrary.slot_path(data.model_set, slot)
	var model := ModelLibrary.instantiate_visual(path, mats)
	if ChassisBuilder.merge_enabled:
		MeshMerge.unify_model(model, mats["hull"], path, zone)
	model.name = "Part_" + slot
	if mirrored:
		model.scale = Vector3(-1.0, 1.0, 1.0)
	parent.add_child(model)
	return model

static func _only_mesh(model: Node3D) -> MeshInstance3D:
	return model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
