class_name MeshMerge
extends RefCounted
## Etapa Modelos (M1): junta en UNA malla las piezas estáticas hijas directas de
## cada pivote. El rig, la animación y los nombres que usa el código no cambian:
## la malla nueva cuelga del mismo pivote, así que se mueve igual que las piezas.
##
## · Piezas de casco (materiales de rol de mecha_hull): van todas en UNA superficie
##   con un material de casco único (use_role_table). Cada vértice guarda en CUSTOM0
##   su posición local de pieza + índice de rol, y en CUSTOM1 su normal local: el
##   shader dibuja paneles, desgaste y color de rol igual que con piezas sueltas.
## · Otros materiales (glow, vidrio, neumático...): una superficie por material.
## · Las piezas que el código busca por nombre (protected) se quedan sueltas.
## Resultado en caché por clave: reconstruir un chasis no repite el trabajo.

const ROLE_INDEX: Dictionary = {"primary": 0, "secondary": 1, "dark": 2, "accent": 3, "joint": 4}
const MERGED_NAME: String = "HullMerged"

static var _cache: Dictionary = {}

## E5: zona de daño de cada pivote (0 = ninguna). Va en CUSTOM1.w = zona × 10 + detalle, donde
## detalle = 0 en piezas procedurales y 1 + oclusión en las modeladas (sin rejilla de paneles).
const ZONE_OF: Dictionary = {"Neck": 1, "Spine": 2, "Pelvis": 2, "Backpack": 2, "Shoulder_L": 3, "Elbow_L": 3, "WeaponMount_L": 3,
	"Shoulder_R": 4, "Elbow_R": 4, "WeaponMount_R": 4, "Hip_L": 5, "Knee_L": 5, "Ankle_L": 5, "Hip_R": 6, "Knee_R": 6, "Ankle_R": 6}

static func zone_of(n: Node) -> int:
	while n != null:
		var z: int = int(ZONE_OF.get(String(n.name), 0))
		if z > 0:
			return z
		n = n.get_parent()
	return 0

## Pieza .glb: todas las superficies de casco pasan a UNA con el material único (el color de
## vértice R = arista y B = oclusión vienen de Blender). El resto (glow, vidrio) queda aparte.
## loose_role: rol que conserva su material propio (el metal del cañón, que se pone al rojo).
static func unify_model(model: Node, unified: Material, cache_key: String, zone: int, loose_role: String = "") -> void:
	for n: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var mats: Array[Material] = []
		var hull: Array[int] = []
		var rest: Array[int] = []
		for i: int in mi.mesh.get_surface_count():
			var m: Material = mi.get_active_material(i)
			if m is ShaderMaterial and m.has_meta("role") and ROLE_INDEX.has(String(m.get_meta("role"))) and String(m.get_meta("role")) != loose_role:
				hull.append(i)
			else:
				rest.append(i)
		if hull.is_empty():
			continue
		mats.append(unified)
		var key: String = "%s:%s:%d" % [cache_key, mi.name, zone]
		var mesh: ArrayMesh = _cache.get(key)
		if mesh == null:
			mesh = ArrayMesh.new()
			_add_model_surface(mesh, mi, hull, zone)
			for i: int in rest:
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mi.mesh.surface_get_arrays(i))
			_cache[key] = mesh
		for i: int in rest:
			mats.append(mi.get_active_material(i))
		mi.mesh = mesh
		for i: int in mats.size():
			mi.set_surface_override_material(i, mats[i])

static func _add_model_surface(mesh: ArrayMesh, mi: MeshInstance3D, surfaces: Array[int], zone: int) -> void:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var c0 := PackedFloat32Array()
	var c1 := PackedFloat32Array()
	var idx := PackedInt32Array()
	for si: int in surfaces:
		var role: float = float(ROLE_INDEX[String(mi.get_active_material(si).get_meta("role"))])
		var arr: Array = mi.mesh.surface_get_arrays(si)
		var sv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var sn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var sc: PackedColorArray = arr[Mesh.ARRAY_COLOR] if arr[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var off: int = verts.size()
		for i: int in sv.size():
			var c: Color = sc[i] if sc.size() > i else Color(0, 0, 1)
			verts.append(sv[i])
			norms.append(sn[i])
			cols.append(Color(c.r, 0.0, c.b))
			c0.append_array([sv[i].x, sv[i].y, sv[i].z, role])
			# E7: un modelo de varias zonas (vehicle.glb) la trae por vértice en G = zona / 10.
			var vz: int = roundi(c.g * 10.0) if c.g > 0.05 else zone
			c1.append_array([sn[i].x, sn[i].y, sn[i].z, vz * 10.0 + 1.0 + clampf(c.b, 0.0, 1.0)])
		if arr[Mesh.ARRAY_INDEX] != null:
			for k: int in arr[Mesh.ARRAY_INDEX] as PackedInt32Array:
				idx.append(off + k)
		else:
			for k: int in sv.size():
				idx.append(off + k)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_CUSTOM0] = c0
	arrays[Mesh.ARRAY_CUSTOM1] = c1
	arrays[Mesh.ARRAY_INDEX] = idx
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
		(Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT))

## Junta las MeshInstance3D hijas directas de cada nodo bajo root (incluido root).
## role_of(mat) → índice de rol (0..4) si el material es de casco, -1 si no.
## unified: material único de casco. keep(mi) → true para dejar la pieza suelta.
## cache_prefix vacío = sin caché.
static func merge_tree(root: Node, role_of: Callable, unified: Material, keep: Callable, cache_prefix: String) -> int:
	var merged_pieces: int = 0
	var parents: Array[Node] = [root]
	parents.append_array(root.find_children("*", "Node3D", true, false))
	for p: Node in parents:
		if not is_instance_valid(p) or p is MeshInstance3D:
			continue
		merged_pieces += merge_children(p, role_of, unified, keep,
			"" if cache_prefix == "" else cache_prefix + ":" + str(root.get_path_to(p)))
	return merged_pieces

static func merge_children(parent: Node, role_of: Callable, unified: Material, keep: Callable, cache_key: String) -> int:
	var pieces: Array[MeshInstance3D] = []
	for c: Node in parent.get_children():
		var mi := c as MeshInstance3D
		if mi == null or not mi.visible or mi.mesh == null or mi.get_child_count() > 0:
			continue
		if mi.material_override == null or bool(keep.call(mi)):
			continue
		pieces.append(mi)
	if pieces.size() < 2:
		return 0
	var mesh: ArrayMesh
	var mats: Array[Material] = []
	var any_shadow: bool = false
	# Orden de superficies estable: casco primero, luego materiales en orden de aparición.
	var groups: Dictionary = {}
	var order: Array = []
	for mi: MeshInstance3D in pieces:
		var r: int = int(role_of.call(mi.material_override))
		var gk: Variant = &"__hull" if r >= 0 else mi.material_override
		if not groups.has(gk):
			groups[gk] = []
			order.append(gk)
		(groups[gk] as Array).append(mi)
		if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			any_shadow = true
	order.sort_custom(func(a: Variant, b: Variant) -> bool: return typeof(a) == TYPE_STRING_NAME and typeof(b) != TYPE_STRING_NAME)
	for gk: Variant in order:
		mats.append(unified if typeof(gk) == TYPE_STRING_NAME else gk as Material)
	if cache_key != "" and _cache.has(cache_key):
		mesh = _cache[cache_key]
	else:
		mesh = ArrayMesh.new()
		for gk: Variant in order:
			var hull: bool = typeof(gk) == TYPE_STRING_NAME
			_add_surface(mesh, groups[gk], role_of, hull, zone_of(parent))
		if cache_key != "":
			_cache[cache_key] = mesh
	var out := MeshInstance3D.new()
	out.name = MERGED_NAME
	out.mesh = mesh
	for i: int in mats.size():
		out.set_surface_override_material(i, mats[i])
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if any_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Primero se insertan los hijos nuevos y luego se liberan las piezas.
	parent.add_child(out)
	parent.move_child(out, 0)
	for mi: MeshInstance3D in pieces:
		parent.remove_child(mi)
		mi.free()
	return pieces.size()

static func _add_surface(mesh: ArrayMesh, pieces: Array, role_of: Callable, hull: bool, zone: int = 0) -> void:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var c0 := PackedFloat32Array()
	var c1 := PackedFloat32Array()
	for mi: MeshInstance3D in pieces:
		var xf: Transform3D = mi.transform
		var nb: Basis = xf.basis.inverse().transposed()
		var role: float = float(role_of.call(mi.material_override)) if hull else 0.0
		for si: int in mi.mesh.get_surface_count():
			var arr: Array = mi.mesh.surface_get_arrays(si)
			var sv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var sn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
			var sc: PackedColorArray = arr[Mesh.ARRAY_COLOR] if arr[Mesh.ARRAY_COLOR] != null else PackedColorArray()
			var su: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] if arr[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var count: int = idx.size() if idx.size() > 0 else sv.size()
			for k: int in count:
				var i: int = idx[k] if idx.size() > 0 else k
				var v: Vector3 = sv[i]
				var n: Vector3 = sn[i] if sn.size() > i else Vector3.UP
				verts.append(xf * v)
				norms.append((nb * n).normalized())
				# Sin color de vértice = blanco (cilindros): el shader lo lee como "sin arista".
				cols.append(sc[i] if sc.size() > i else Color(1, 1, 1))
				uvs.append(su[i] if su.size() > i else Vector2.ZERO)
				if hull:
					c0.append_array([v.x, v.y, v.z, role])
					c1.append_array([n.x, n.y, n.z, zone * 10.0])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var flags: int = 0
	if hull:
		arrays[Mesh.ARRAY_CUSTOM0] = c0
		arrays[Mesh.ARRAY_CUSTOM1] = c1
		flags = (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) \
			| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)

## Llamadas de dibujo aproximadas de un árbol visible (superficies de mallas visibles).
static func surface_count(root: Node) -> int:
	var c: int = 0
	if root is Node3D and not (root as Node3D).visible:
		return 0
	if root is MeshInstance3D and (root as MeshInstance3D).mesh != null:
		c += (root as MeshInstance3D).mesh.get_surface_count()
	for ch: Node in root.get_children():
		c += surface_count(ch)
	return c
