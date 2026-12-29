class_name VehicleBaker
extends RefCounted
## E8: congela un robot plegado (VehicleMorph) en una sola malla con una superficie de casco (con
## CUSTOM0/1 de mecha_hull: rol, relieve y zona de daño por vértice) y una por material suelto.

## Deja el robot plegado del todo y devuelve sus mallas visibles (sin ruedas ni armas de mano).
static func pieces(v: Node3D, data: ChassisData, fname: String) -> Array[MeshInstance3D]:
	var frame := v.find_child("Airframe", true, false) as Node3D
	var f := TransformFold.create(v, data.height, frame.position.y, data.vehicle)
	if fname == "heli":
		f.apply(0.0, 1.0)
	else:
		f.apply(1.0)
	var spec: Dictionary = VehicleMorph.SPECS[data.id][fname]
	var out: Array[MeshInstance3D] = []
	var form := v.get_node("RobotForm") as Node3D
	var kit := v.get_node(VehicleMorph.KIT_NAME) as Node3D
	for n: Node in form.find_children("*", "MeshInstance3D", true, false) + kit.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not shown(mi, form if form.is_ancestor_of(mi) else kit):
			continue
		var skip: bool = false
		var up: Node = mi
		while up != v:
			var un: String = up.name
			skip = skip or un.begins_with("Flame") or un.begins_with("LegJetFX") or un.begins_with("%s_W" % fname) \
				or (un.begins_with("WeaponMount") and not (spec.guns as Dictionary).is_empty()) \
				or (spec.get("live", {}) as Dictionary).has(un)
			up = up.get_parent()
		if not skip:
			out.append(mi)
	return out

static func shown(n: Node, root: Node) -> bool:
	while n != root:
		if n is Node3D and not (n as Node3D).visible:
			return false
		n = n.get_parent()
	return true

static func bake(v: Node3D, data: ChassisData, fname: String) -> ArrayMesh:
	var list: Array[MeshInstance3D] = pieces(v, data, fname)
	var inv: Transform3D = (v.get_node(VehicleMorph.KIT_NAME) as Node3D).transform.affine_inverse()
	var groups: Dictionary = {}
	for mi: MeshInstance3D in list:
		var t: Transform3D = inv * ModelLibrary.xform_to(mi, v)
		for i: int in mi.mesh.get_surface_count():
			var mat: Material = mi.get_active_material(i)
			var role: String = String(mat.get_meta("role")) if mat is ShaderMaterial and mat.has_meta("role") else ""
			var key: String = "hull" if role != "" else _loose_name(mat, data)
			if not groups.has(key):
				groups[key] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "a": PackedFloat32Array(), "b": PackedFloat32Array(), "i": PackedInt32Array()}
			_append(groups[key], mi.mesh.surface_get_arrays(i), t, role, MeshMerge.zone_of(mi))
	var im := ImporterMesh.new()
	var order: Array = groups.keys()
	order.sort_custom(func(a: String, b: String) -> bool: return a == "hull" and b != "hull")
	for key: String in order:
		var g: Dictionary = groups[key]
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = g.v
		arrays[Mesh.ARRAY_NORMAL] = g.n
		arrays[Mesh.ARRAY_INDEX] = g.i
		var flags: int = 0
		if key == "hull":
			arrays[Mesh.ARRAY_COLOR] = g.c
			arrays[Mesh.ARRAY_CUSTOM0] = g.a
			arrays[Mesh.ARRAY_CUSTOM1] = g.b
			flags = (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, null, key, flags)
	im.generate_lods(25.0, 60.0, [])
	return im.get_mesh()

static func _loose_name(mat: Material, _data: ChassisData) -> String:
	if mat is StandardMaterial3D:
		var m := mat as StandardMaterial3D
		if m.has_meta(&"trim") or (m.emission_enabled and m.emission_energy_multiplier > 1.0):
			return "glow"
		if m.metallic > 0.5:
			return "glass"
	return "tire"

static func _append(g: Dictionary, arr: Array, t: Transform3D, role: String, zone: int) -> void:
	var sv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var sn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var off: int = (g.v as PackedVector3Array).size()
	var nb: Basis = t.basis.inverse().transposed()
	for i: int in sv.size():
		g.v.append(t * sv[i])
		g.n.append((nb * sn[i]).normalized())
	if role != "":
		var sc: PackedColorArray = arr[Mesh.ARRAY_COLOR] if arr[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var ready: bool = role == "merged" and arr[Mesh.ARRAY_CUSTOM0] != null
		if ready:
			g.a.append_array(arr[Mesh.ARRAY_CUSTOM0])
			g.b.append_array(arr[Mesh.ARRAY_CUSTOM1])
		for i: int in sv.size():
			g.c.append(sc[i] if sc.size() > i else Color(0, 0, 1))
			if not ready:
				g.a.append_array([sv[i].x, sv[i].y, sv[i].z, float(MeshMerge.ROLE_INDEX.get(role, 0))])
				g.b.append_array([sn[i].x, sn[i].y, sn[i].z, zone * 10.0 + 1.0 + (clampf(sc[i].b, 0.0, 1.0) if sc.size() > i else 1.0)])
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(sv.size()))
	var flip: bool = t.basis.determinant() < 0.0
	for k: int in range(0, idx.size(), 3):
		g.i.append(off + idx[k])
		g.i.append(off + idx[k + (2 if flip else 1)])
		g.i.append(off + idx[k + (1 if flip else 2)])
