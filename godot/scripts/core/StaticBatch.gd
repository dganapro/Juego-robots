class_name StaticBatch
extends RefCounted
## Une al cargar la geometría fija de la arena: ~190 mallas sueltas pasan a una por material.
## Los nodos originales siguen ahí (colisiones, rutas, sonido de impacto); solo dejan de dibujarse.
## Lo que se rompe o se mueve (con script en algún ancestro) queda suelto.

const STEEL: String = "steel.gdshader"

static func apply(arena: Node3D) -> int:
	var groups: Dictionary = {}   # [material, sombra] → piezas
	for n: Node in arena.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree() or mi.visibility_range_end > 0.0 or _scripted(mi, arena):
			continue
		if mi.mesh.get_surface_count() != 1:
			continue
		var key: Array = [mi.get_active_material(0), mi.cast_shadow]
		if key[0] == null:
			continue
		if not groups.has(key):
			groups[key] = []
		(groups[key] as Array).append(mi)
	var done: int = 0
	var root := Node3D.new()
	root.name = "StaticBatch"
	arena.add_child(root)
	for key: Array in groups:
		var list: Array = groups[key]
		if list.size() < 2:
			continue
		var out := MeshInstance3D.new()
		out.name = "Batch%d" % root.get_child_count()
		out.mesh = _join(list, root, key[0] as Material)
		out.cast_shadow = key[1]
		out.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		root.add_child(out)
		for mi: MeshInstance3D in list:
			RenderingServer.instance_set_scenario(mi.get_instance(), RID())
		done += list.size()
	return done

static func _scripted(n: Node, top: Node) -> bool:
	while n != null and n != top:
		if n.get_script() != null:
			return true
		n = n.get_parent()
	return false

static func _join(list: Array, space: Node3D, mat: Material) -> ArrayMesh:
	var sm := mat as ShaderMaterial
	# El acero dibuja nervios y remaches en el espacio de cada pieza: se guarda en CUSTOM0/1.
	var local: bool = sm != null and sm.shader.resource_path.ends_with(STEEL)
	var inv: Transform3D = space.global_transform.affine_inverse()
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var cs := PackedColorArray()
	var us := PackedVector2Array()
	var idx := PackedInt32Array()
	var c0 := PackedFloat32Array()
	var c1 := PackedFloat32Array()
	for mi: MeshInstance3D in list:
		var x: Transform3D = inv * mi.global_transform
		var a: Array = mi.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var nn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var n: int = v.size()
		var base: int = vs.size()
		vs.append_array(x * v)
		var nb: PackedVector3Array = Transform3D(x.basis.inverse().transposed(), Vector3.ZERO) * nn
		for i: int in n:
			nb[i] = nb[i].normalized()
		ns.append_array(nb)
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
		if local:
			var sc := Vector3(x.basis.x.length(), x.basis.y.length(), x.basis.z.length())
			var k: int = c0.size()
			c0.resize(k + n * 4)
			c1.resize(k + n * 4)
			for i: int in n:
				c0[k] = v[i].x * sc.x
				c0[k + 1] = v[i].y * sc.y
				c0[k + 2] = v[i].z * sc.z
				c0[k + 3] = 2.0
				c1[k] = nn[i].x
				c1[k + 1] = nn[i].y
				c1[k + 2] = nn[i].z
				k += 4
		var src: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(n))
		var at: int = idx.size()
		idx.resize(at + src.size())
		var flip: bool = x.basis.determinant() < 0.0
		for i: int in src.size():
			idx[at + (i if not flip or i % 3 == 0 else i + 3 - 2 * (i % 3))] = src[i] + base
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = vs
	out[Mesh.ARRAY_NORMAL] = ns
	out[Mesh.ARRAY_COLOR] = cs
	out[Mesh.ARRAY_TEX_UV] = us
	out[Mesh.ARRAY_INDEX] = idx
	var flags: int = 0
	if local:
		out[Mesh.ARRAY_CUSTOM0] = c0
		out[Mesh.ARRAY_CUSTOM1] = c1
		flags = (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out, [], {}, flags)
	am.surface_set_material(0, mat)
	return am
