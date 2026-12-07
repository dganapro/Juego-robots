extends SceneTree
## Genera los .glb de MUESTRA del chasis piloto GV-3 y un accesorio, para probar el
## flujo de modelos externos sin depender de Blender:
##   godot --headless --path . -s res://tools/make_sample_models.gd
##   godot --headless --path . --import
## Cada modelo es UNA malla con una superficie por rol de material (pocas draw
## calls), con COLOR en los biseles (desgaste del shader) y sockets "Socket_*".
## Sustitúyelos por tus modelos de Blender con los mismos nombres y convenciones.

const OUT: String = "res://art/models/"

func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + "gv3"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + "parts"))
	_save(_gv3_head(), OUT + "gv3/head.glb")
	_save(_gv3_backpack(), OUT + "gv3/backpack.glb")
	_save(_shield(), OUT + "parts/shield_kite.glb")
	print("[make_sample_models] listo")
	quit()

# ---------------------------------------------------------------------
func _mat(role: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = "hull_" + role if role != "glow" else "glow"
	m.albedo_color = {"primary": Color(0.85, 0.87, 0.9), "secondary": Color(0.2, 0.3, 0.55), "accent": Color(0.9, 0.6, 0.15),
		"dark": Color(0.15, 0.16, 0.18), "joint": Color(0.1, 0.1, 0.12), "glow": Color(0.4, 0.9, 1.0)}.get(role, Color.WHITE)
	if role == "glow":
		m.emission_enabled = true
		m.emission = m.albedo_color
	return m

## pieces: [[mesh, Transform3D, rol], ...] → ArrayMesh con una superficie por rol.
func _merge(pieces: Array) -> ArrayMesh:
	var by_role: Dictionary = {}
	for p: Array in pieces:
		if not by_role.has(p[2]):
			by_role[p[2]] = []
		(by_role[p[2]] as Array).append(p)
	var out := ArrayMesh.new()
	for role: String in by_role:
		var st := SurfaceTool.new()
		for p: Array in by_role[role]:
			st.append_from(p[0], 0, p[1])
		st.set_material(_mat(role))
		st.index()  # vértices compartidos: .glb más liviano
		st.optimize_indices_for_cache()
		out = st.commit(out)
		out.surface_set_name(out.get_surface_count() - 1, role)
	return out

func _box(size: Vector3, pos: Vector3, role: String, rot_deg: Vector3 = Vector3.ZERO) -> Array:
	return [BevelMesh.box(size), Transform3D(Basis.from_euler(rot_deg * PI / 180.0), pos), role]

func _cyl(r: float, h: float, pos: Vector3, role: String, rot_deg: Vector3) -> Array:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	c.radial_segments = 12
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, c.get_mesh_arrays())
	return [am, Transform3D(Basis.from_euler(rot_deg * PI / 180.0), pos), role]

func _model(name: String, pieces: Array, sockets: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = name
	var mi := MeshInstance3D.new()
	mi.name = name + "_mesh"
	mi.mesh = _merge(pieces)
	root.add_child(mi)
	mi.owner = root
	for s: String in sockets:
		var m := Node3D.new()
		m.name = "Socket_" + s
		m.position = sockets[s]
		root.add_child(m)
		m.owner = root
	return root

func _save(root: Node3D, path: String) -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err: int = doc.append_from_scene(root, state)
	if err == OK:
		err = doc.write_to_filesystem(state, ProjectSettings.globalize_path(path))
	print("[make_sample_models] ", path, " → ", error_string(err))
	root.free()

# ---------------------------------------------------------------------
## Cabeza GV-3 "Gaviota": casco con cresta, antena en V, careta y visor.
## Origen = pivote Neck (base del cuello). Unidades de diseño (8 m).
func _gv3_head() -> Node3D:
	var p: Array = [
		_box(Vector3(1.0, 0.72, 1.1), Vector3(0.0, 0.42, 0.0), "primary"),
		_box(Vector3(0.62, 0.3, 0.2), Vector3(0.0, 0.2, -0.56), "secondary"),
		_box(Vector3(0.8, 0.16, 0.08), Vector3(0.0, 0.47, -0.58), "glow"),
		_box(Vector3(1.04, 0.12, 0.34), Vector3(0.0, 0.66, -0.42), "primary"),
		_box(Vector3(0.14, 0.5, 0.95), Vector3(0.0, 0.92, 0.05), "accent", Vector3(-15.0, 0.0, 0.0)),
		_box(Vector3(0.09, 0.95, 0.14), Vector3(-0.36, 1.0, -0.48), "accent", Vector3(0.0, 0.0, 38.0)),
		_box(Vector3(0.09, 0.95, 0.14), Vector3(0.36, 1.0, -0.48), "accent", Vector3(0.0, 0.0, -38.0)),
		_box(Vector3(0.22, 0.2, 0.2), Vector3(0.0, 0.66, -0.6), "accent"),
		_box(Vector3(0.12, 0.42, 0.62), Vector3(-0.55, 0.38, -0.05), "dark"),
		_box(Vector3(0.12, 0.42, 0.62), Vector3(0.55, 0.38, -0.05), "dark"),
		_box(Vector3(0.5, 0.2, 0.5), Vector3(0.0, 0.0, 0.0), "joint"),
	]
	return _model("gv3_head", p, {})

## Mochila GV-3: cuerpo, dos toberas grandes con sockets de llama, alas
## plegadas y núcleo. Los sockets bajan las llamas respecto al rig procedural.
func _gv3_backpack() -> Node3D:
	var p: Array = [
		_box(Vector3(2.1, 1.7, 1.0), Vector3.ZERO, "dark"),
		_box(Vector3(1.2, 0.9, 0.3), Vector3(0.0, 0.25, 0.6), "secondary"),
		_box(Vector3(0.3, 0.5, 0.08), Vector3(0.0, 0.25, 0.76), "glow"),
		_cyl(0.42, 0.9, Vector3(-0.6, -0.55, 0.75), "joint", Vector3(90.0, 0.0, 0.0)),
		_cyl(0.42, 0.9, Vector3(0.6, -0.55, 0.75), "joint", Vector3(90.0, 0.0, 0.0)),
		# Boca de tobera oscura con núcleo pequeño: el disco "glow" de 0,3 m se veía
		# como dos focos blancos que tapaban la silueta de espaldas.
		_cyl(0.34, 0.04, Vector3(-0.6, -0.55, 1.21), "dark", Vector3(90.0, 0.0, 0.0)),
		_cyl(0.34, 0.04, Vector3(0.6, -0.55, 1.21), "dark", Vector3(90.0, 0.0, 0.0)),
		_cyl(0.11, 0.03, Vector3(-0.6, -0.55, 1.235), "glow", Vector3(90.0, 0.0, 0.0)),
		_cyl(0.11, 0.03, Vector3(0.6, -0.55, 1.235), "glow", Vector3(90.0, 0.0, 0.0)),
		_box(Vector3(0.22, 2.5, 1.4), Vector3(-1.2, 0.5, 0.35), "primary", Vector3(0.0, 0.0, 16.0)),
		_box(Vector3(0.22, 2.5, 1.4), Vector3(1.2, 0.5, 0.35), "primary", Vector3(0.0, 0.0, -16.0)),
		_box(Vector3(0.24, 1.2, 0.3), Vector3(-1.3, 1.0, 0.95), "accent", Vector3(0.0, 0.0, 16.0)),
		_box(Vector3(0.24, 1.2, 0.3), Vector3(1.3, 1.0, 0.95), "accent", Vector3(0.0, 0.0, -16.0)),
	]
	return _model("gv3_backpack", p, {"ThrusterFX_L": Vector3(-0.6, -0.55, 1.3), "ThrusterFX_R": Vector3(0.6, -0.55, 1.3)})

## Escudo cometa (accesorio de la pieza "Escudo de antebrazo").
func _shield() -> Node3D:
	var p: Array = [
		_box(Vector3(0.25, 2.4, 1.5), Vector3(0.0, 0.0, 0.0), "primary"),
		_box(Vector3(0.25, 1.0, 1.0), Vector3(0.0, -1.45, 0.0), "primary", Vector3(45.0, 0.0, 0.0)),
		_box(Vector3(0.28, 0.4, 1.1), Vector3(0.0, 0.85, 0.0), "accent"),
		_box(Vector3(0.3, 0.5, 0.18), Vector3(0.05, 0.1, 0.0), "glow"),
		_box(Vector3(0.4, 0.8, 0.6), Vector3(-0.3, 0.2, 0.0), "joint"),
	]
	return _model("shield_kite", p, {})
