class_name RigMesh
extends MeshInstance3D
## Cuerpo articulado en UNA malla: junta las piezas rígidas que cuelgan de los pivotes (30 a 50 por
## robot, 13 por zombi). Una llamada de dibujo por material en vez de una por pieza, también en
## sombras: en web cada llamada cuesta ~15 µs de CPU.
##
## El casco lo mueve su propio shader (`#define RIG`, matriz por pieza en el uniforme `rig`). El
## esqueleto del motor hace en web una pasada extra por cuerpo (0,5 ms de GPU cada uno en una
## Radeon 740M): queda solo para los remates con material estándar, que son pocos vértices.
##
## Las piezas siguen en el árbol con su visibilidad, su malla y su material (placas que saltan,
## miembros arrancados, plegado): solo salen del mundo de render. Ocultar una pieza o su pivote la
## oculta aquí. dissolve(true) las devuelve (cabina: se esconden unas sí y otras no).

const OFF := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)

## Apagado, todo se dibuja pieza por pieza como antes (pruebas sin pantalla).
static var enabled: bool = DisplayServer.get_name() != "headless"
static var _cache: Dictionary = {}

var pieces: Array[MeshInstance3D] = []
## Materiales del casco unido: copias que llevan la postura. Lo que cambie en el original (calor,
## daño) hay que escribirlo también aquí (MechaController las suma a hull_materials).
var hulls: Array[ShaderMaterial] = []
var _rows: PackedVector4Array = []   # 3 filas por pieza
var _soft: MeshInstance3D            # remates con material estándar
var _soft_of: PackedByteArray = []
var _skel: RID
var _off: PackedByteArray = []
var _dissolved: bool = false

# --- Shader con postura ---
static var _variants: Dictionary = {}   # [shader, piezas] → Shader

static func variant(base: Shader, n: int) -> Shader:
	var key: Array = [base, n]
	if not _variants.has(key):
		var sh := Shader.new()
		_variants[key] = sh
		_write(key)
		NoiseTex.attach(sh)
	return _variants[key]

static func _write(key: Array) -> void:
	(_variants[key] as Shader).code = (key[0] as Shader).code.replace("shader_type spatial;", "shader_type spatial;\n#define RIG %d" % (int(key[1]) * 3))

## ArtStyle reescribe los shaders base al cambiar de estilo: las variantes los siguen.
static func refresh_shaders() -> void:
	for key: Array in _variants:
		_write(key)

## Une `list` bajo `parent`. mesh_ready: malla ya horneada (enemigos) con su material de casco.
static func build(parent: Node3D, list: Array[MeshInstance3D], box: AABB, mesh_ready: ArrayMesh = null, mat: ShaderMaterial = null) -> RigMesh:
	var r := RigMesh.new()
	r.name = "RigMesh"
	r.pieces = list
	r._off.resize(list.size())
	r._soft_of.resize(list.size())
	r.custom_aabb = box
	# Solo dos tamaños (enemigos y robots): cada uno es un shader más que compilar.
	var n: int = 16 if list.size() <= 16 else maxi(64, list.size())
	r._rows.resize(n * 3)
	if mesh_ready != null:
		r.mesh = mesh_ready
		r.material_override = r._rigged(mat, n)
	else:
		r._merge(parent, n)
	r.process_physics_priority = 100   # después de posturas, retroceso y torretas
	parent.add_child(r)
	return r

func _rigged(mat: ShaderMaterial, n: int) -> ShaderMaterial:
	var m := mat.duplicate() as ShaderMaterial
	m.shader = variant(mat.shader, n)
	hulls.append(m)
	return m

## Junta por material: [pieza, superficie] en orden estable. El casco va en esta malla; el resto, en _soft.
func _merge(space: Node3D, n: int) -> void:
	var mats: Array[Material] = []
	var groups: Array = []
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
			if not m is ShaderMaterial:
				_soft_of[i] = 1
			key += "%d.%d.%d." % [mi.mesh.get_instance_id(), s, g]
	var flip: PackedByteArray = []
	for mi: MeshInstance3D in pieces:
		flip.append(int(_rel(space, mi).basis.determinant() < 0.0))
	key += str(flip)
	if not _cache.has(key):
		var hard := ArrayMesh.new()
		var soft := ArrayMesh.new()
		for g: int in groups.size():
			var is_hull: bool = mats[g] is ShaderMaterial
			_add(hard if is_hull else soft, groups[g], flip, is_hull)
		_cache[key] = [hard, soft, pieces.map(func(p: MeshInstance3D) -> Mesh: return p.mesh)]   # las mallas vivas: el id no se reutiliza
	mesh = _cache[key][0]
	var soft_mats: Array[Material] = []
	var at: int = 0
	for m: Material in mats:
		if m is ShaderMaterial:
			set_surface_override_material(at, _rigged(m as ShaderMaterial, n))
			at += 1
		else:
			soft_mats.append(m)
	if soft_mats.is_empty():
		return
	_skel = RenderingServer.skeleton_create()
	RenderingServer.skeleton_allocate_data(_skel, pieces.size())
	_soft = MeshInstance3D.new()
	_soft.name = "RigTrim"
	_soft.mesh = _cache[key][1]
	_soft.custom_aabb = custom_aabb
	for i: int in soft_mats.size():
		_soft.set_surface_override_material(i, soft_mats[i])
	add_child(_soft)

static func _rel(space: Node3D, n: Node3D) -> Transform3D:
	var x := Transform3D.IDENTITY
	var p: Node = n
	while p != null and p != space:
		if p is Node3D:
			x = (p as Node3D).transform * x
		p = p.get_parent()
	return x

func _add(am: ArrayMesh, group: Array, flip: PackedByteArray, hull: bool) -> void:
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var cs := PackedColorArray()
	var us := PackedVector2Array()
	var c0 := PackedFloat32Array()
	var c1 := PackedFloat32Array()
	var bs := PackedInt32Array()
	var idx := PackedInt32Array()
	var c2 := PackedFloat32Array()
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
		if hull:
			if a[Mesh.ARRAY_CUSTOM0] != null and a[Mesh.ARRAY_CUSTOM1] != null:
				c0.append_array(a[Mesh.ARRAY_CUSTOM0])
				c1.append_array(a[Mesh.ARRAY_CUSTOM1])
			else:
				c0.resize((base + n) * 4)
				c1.resize((base + n) * 4)
		if hull:
			var f := PackedFloat32Array()
			f.resize(n)
			f.fill(float(e[0]))
			c2.append_array(f)
		else:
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
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = vs
	out[Mesh.ARRAY_NORMAL] = ns
	out[Mesh.ARRAY_COLOR] = cs
	out[Mesh.ARRAY_TEX_UV] = us
	out[Mesh.ARRAY_INDEX] = idx
	var flags: int = 0
	if hull:
		out[Mesh.ARRAY_CUSTOM0] = c0
		out[Mesh.ARRAY_CUSTOM1] = c1
		out[Mesh.ARRAY_CUSTOM2] = c2   # número de pieza
		flags = (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) \
			| (Mesh.ARRAY_CUSTOM_R_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT)
	else:
		var ws := PackedFloat32Array()
		ws.resize(vs.size() * 4)
		ws.fill(0.25)   # los cuatro huesos son el mismo
		out[Mesh.ARRAY_BONES] = bs
		out[Mesh.ARRAY_WEIGHTS] = ws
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

func _ready() -> void:
	_attach()

func _enter_tree() -> void:
	_show_pieces(_dissolved)
	if is_node_ready():
		_attach()

func _attach() -> void:
	if _soft != null:
		RenderingServer.instance_attach_skeleton(_soft.get_instance(), _skel)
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

## Copia la postura de las piezas al shader y al esqueleto. Lo oculto se encoge a cero.
func sync() -> void:
	if not is_visible_in_tree():
		return
	var inv: Transform3D = global_transform.affine_inverse()
	var k: int = 0
	for i: int in pieces.size():
		var p: MeshInstance3D = pieces[i]
		if p.is_visible_in_tree():
			var t: Transform3D = inv * p.global_transform
			var x: Vector3 = t.basis.x
			var y: Vector3 = t.basis.y
			var z: Vector3 = t.basis.z
			var o: Vector3 = t.origin
			_rows[k] = Vector4(x.x, y.x, z.x, o.x)
			_rows[k + 1] = Vector4(x.y, y.y, z.y, o.y)
			_rows[k + 2] = Vector4(x.z, y.z, z.z, o.z)
			_off[i] = 0
			if _soft_of[i] != 0:
				RenderingServer.skeleton_bone_set_transform(_skel, i, t)
		elif _off[i] == 0:
			_off[i] = 1
			_rows[k] = Vector4.ZERO
			_rows[k + 1] = Vector4.ZERO
			_rows[k + 2] = Vector4.ZERO
			if _soft_of[i] != 0:
				RenderingServer.skeleton_bone_set_transform(_skel, i, OFF)
		k += 3
	for m: ShaderMaterial in hulls:
		m.set_shader_parameter(&"rig", _rows)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _skel.is_valid():
		RenderingServer.free_rid(_skel)
