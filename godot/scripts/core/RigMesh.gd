class_name RigMesh
extends MeshInstance3D
## Cuerpo articulado en UNA malla: junta las piezas rígidas que cuelgan de los pivotes (30 a 50 por
## robot, 13 por zombi) y las mueve con un esqueleto del servidor de render. Una llamada de dibujo
## por material en vez de una por pieza, también en sombras: en web cada llamada cuesta ~15 µs.
##
## Las piezas siguen en el árbol con su visibilidad, su malla y su material (placas que saltan,
## miembros arrancados, plegado): solo salen del mundo de render. Ocultar una pieza o su pivote la
## oculta aquí. dissolve(true) las devuelve (cabina: se esconden unas sí y otras no).

const OFF := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)

## Apagado, todo se dibuja pieza por pieza como antes (pruebas sin pantalla).
static var enabled: bool = DisplayServer.get_name() != "headless"
static var _cache: Dictionary = {}

var pieces: Array[MeshInstance3D] = []
var _skel: RID
var _off: PackedByteArray = []
var _dissolved: bool = false

## Une `list` bajo `parent`. mesh_ready: malla ya horneada (enemigos); null = se arma y se guarda.
static func build(parent: Node3D, list: Array[MeshInstance3D], box: AABB, mesh_ready: ArrayMesh = null) -> RigMesh:
	var r := RigMesh.new()
	r.name = "RigMesh"
	r.pieces = list
	r._off.resize(list.size())
	r.custom_aabb = box
	r._skel = RenderingServer.skeleton_create()
	RenderingServer.skeleton_allocate_data(r._skel, list.size())
	if mesh_ready != null:
		r.mesh = mesh_ready
	else:
		r._merge(parent)
	r.process_physics_priority = 100   # después de posturas, retroceso y torretas
	parent.add_child(r)
	return r

## Junta por material: [malla, superficies] de cada pieza, en orden estable.
func _merge(space: Node3D) -> void:
	var mats: Array[Material] = []
	var groups: Array = []   # por material: [[pieza, superficie], …]
	var key: String = ""
	for i: int in pieces.size():
		var mi: MeshInstance3D = pieces[i]
		for s: int in mi.mesh.get_surface_count():
			var m: Material = mi.get_active_material(s)
			var g: int = mats.find(m)
			if g < 0:
				g = mats.size()
				mats.append(m)
				groups.append([])
			(groups[g] as Array).append([i, s])
			key += "%d.%d.%d." % [mi.mesh.get_instance_id(), s, g]
	var flip: PackedByteArray = []
	for mi: MeshInstance3D in pieces:
		flip.append(int(_rel(space, mi).basis.determinant() < 0.0))
	key += str(flip)
	if not _cache.has(key):
		var am := ArrayMesh.new()
		for g: Array in groups:
			_add(am, g, flip)
		_cache[key] = [am, pieces.map(func(p: MeshInstance3D) -> Mesh: return p.mesh)]   # las mallas vivas: el id no se reutiliza
	mesh = _cache[key][0]
	for i: int in mats.size():
		set_surface_override_material(i, mats[i])

static func _rel(space: Node3D, n: Node3D) -> Transform3D:
	var x := Transform3D.IDENTITY
	var p: Node = n
	while p != null and p != space:
		if p is Node3D:
			x = (p as Node3D).transform * x
		p = p.get_parent()
	return x

func _add(am: ArrayMesh, group: Array, flip: PackedByteArray) -> void:
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var cs := PackedColorArray()
	var us := PackedVector2Array()
	var c0 := PackedFloat32Array()
	var c1 := PackedFloat32Array()
	var bs := PackedInt32Array()
	var idx := PackedInt32Array()
	var custom: bool = false
	for e: Array in group:
		custom = custom or (pieces[e[0]].mesh as ArrayMesh) != null and (pieces[e[0]].mesh as ArrayMesh).surface_get_format(e[1]) & Mesh.ARRAY_FORMAT_CUSTOM0 != 0
	for e: Array in group:
		var a: Array = pieces[e[0]].mesh.surface_get_arrays(e[1])
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: int = v.size()
		var base: int = vs.size()
		vs.append_array(v)
		ns.append_array(a[Mesh.ARRAY_NORMAL])
		if a[Mesh.ARRAY_COLOR] != null:
			cs.append_array(a[Mesh.ARRAY_COLOR])
		else:
			var w := PackedColorArray()
			w.resize(n)
			w.fill(Color.WHITE)
			cs.append_array(w)
		if a[Mesh.ARRAY_TEX_UV] != null:
			us.append_array(a[Mesh.ARRAY_TEX_UV])
		else:
			us.resize(us.size() + n)
		if custom:
			if a[Mesh.ARRAY_CUSTOM0] != null and a[Mesh.ARRAY_CUSTOM1] != null:
				c0.append_array(a[Mesh.ARRAY_CUSTOM0])
				c1.append_array(a[Mesh.ARRAY_CUSTOM1])
			else:
				c0.resize((base + n) * 4)
				c1.resize((base + n) * 4)
		var b := PackedInt32Array()
		b.resize(n * 4)
		b.fill(e[0])
		bs.append_array(b)
		var src: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(n))
		var at: int = idx.size()
		var m: int = src.size()
		idx.resize(at + m)
		if flip[e[0]] != 0:   # pieza espejada: sin esto se verían sus caras por dentro
			for i: int in range(0, m, 3):
				idx[at + i] = src[i] + base
				idx[at + i + 1] = src[i + 2] + base
				idx[at + i + 2] = src[i + 1] + base
		else:
			for i: int in m:
				idx[at + i] = src[i] + base
	var ws := PackedFloat32Array()
	ws.resize(vs.size() * 4)
	ws.fill(0.25)   # los cuatro huesos son el mismo
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = vs
	out[Mesh.ARRAY_NORMAL] = ns
	out[Mesh.ARRAY_COLOR] = cs
	out[Mesh.ARRAY_TEX_UV] = us
	out[Mesh.ARRAY_BONES] = bs
	out[Mesh.ARRAY_WEIGHTS] = ws
	out[Mesh.ARRAY_INDEX] = idx
	var flags: int = 0
	if custom:
		out[Mesh.ARRAY_CUSTOM0] = c0
		out[Mesh.ARRAY_CUSTOM1] = c1
		flags = (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out, [], {}, flags)

## Piezas que se pueden unir: opacas, con material de casco unificado o estándar.
static func mergeable(mi: MeshInstance3D) -> bool:
	if mi.mesh == null or mi.mesh.get_surface_count() == 0 or mi.material_overlay != null or mi is RigMesh or mi.get_script() != null:
		return false
	for s: int in mi.mesh.get_surface_count():
		var m: Material = mi.get_active_material(s)
		var std := m as StandardMaterial3D
		if std != null:
			if std.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or std.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED or std.next_pass != null:
				return false
			continue
		var sm := m as ShaderMaterial
		if sm == null or sm.shader == null or not sm.shader.resource_path.ends_with("mecha_hull.gdshader") or sm.get_shader_parameter(&"use_role_table") != true:
			return false
	return true

func _enter_tree() -> void:
	RenderingServer.instance_attach_skeleton(get_instance(), _skel)
	_show_pieces(_dissolved)
	sync()

func _show_pieces(on: bool) -> void:
	var world: RID = get_world_3d().scenario if on else RID()
	for p: MeshInstance3D in pieces:
		if is_instance_valid(p) and p.is_inside_tree():
			RenderingServer.instance_set_scenario(p.get_instance(), world)

func dissolve(on: bool) -> void:
	if on == _dissolved:
		return
	_dissolved = on
	visible = not on
	_show_pieces(on)
	sync()

func _physics_process(_delta: float) -> void:
	sync()

## Copia la postura de las piezas al esqueleto. Lo oculto se encoge a cero.
func sync() -> void:
	if not is_visible_in_tree():
		return
	var inv: Transform3D = global_transform.affine_inverse()
	for i: int in pieces.size():
		var p: MeshInstance3D = pieces[i]
		if p.is_visible_in_tree():
			RenderingServer.skeleton_bone_set_transform(_skel, i, inv * p.global_transform)
			_off[i] = 0
		elif _off[i] == 0:
			_off[i] = 1
			RenderingServer.skeleton_bone_set_transform(_skel, i, OFF)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _skel.is_valid():
		RenderingServer.free_rid(_skel)
