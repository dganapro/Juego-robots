extends Node
## Etapa Modelos: informe de mallas por chasis y zombi (sin fusionar vs fusionado).
## godot --headless --path godot res://tools/model_report.tscn
## "draws" = superficies visibles de la forma más cargada (≈ llamadas de dibujo por mecha, sin sombras).

func _ready() -> void:
	await get_tree().process_frame
	var dir := "res://data/chassis/"
	var rows: Array[String] = []
	rows.append("pieza,instancias_antes,draws_antes,instancias_despues,draws_despues,triangulos_despues")
	for f: String in DirAccess.get_files_at(dir):
		if not f.ends_with(".tres"):
			continue
		var d := load(dir + f) as ChassisData
		if d == null:
			continue
		ChassisBuilder.merge_enabled = false
		var a := ChassisBuilder.build_visual(d)
		ChassisBuilder.merge_enabled = true
		var b := ChassisBuilder.build_visual(d)
		rows.append("%s,%d,%d,%d,%d,%d" % [d.id, _max_form(a, false), _max_form(a, true), _max_form(b, false), _max_form(b, true), _tris(b.get_node("RobotForm"))])
		a.free()
		b.free()
	var zdir := "res://data/zombies/"
	if DirAccess.dir_exists_absolute(zdir):
		for f: String in DirAccess.get_files_at(zdir):
			if not f.ends_with(".tres"):
				continue
			var zd := load(zdir + f) as ZombieData
			if zd == null:
				continue
			Zombie.merge_enabled = false
			var za := Zombie.create(zd)
			add_child(za)
			Zombie.merge_enabled = true
			var zb := Zombie.create(zd)
			add_child(zb)
			var va: Node = za.get_node("Visual")
			var vb: Node = zb.get_node("Visual")
			rows.append("zombi_%s,%d,%d,%d,%d,%d" % [zd.id, _count(va), MeshMerge.surface_count(va), _count(vb), MeshMerge.surface_count(vb), _tris(vb)])
			za.queue_free()
			zb.queue_free()
	for r: String in rows:
		print(r)
	get_tree().quit()

func _max_form(v: Node, draws: bool) -> int:
	var best: int = 0
	for n: String in ["RobotForm", "JetForm", "HeliForm"]:
		var f: Node = v.get_node_or_null(n)
		if f == null:
			continue
		var was: bool = (f as Node3D).visible
		(f as Node3D).visible = true
		best = maxi(best, MeshMerge.surface_count(f) if draws else _count(f))
		(f as Node3D).visible = was
	return best

func _count(n: Node) -> int:
	var c: int = 0
	if n is Node3D and not (n as Node3D).visible:
		return 0
	if n is MeshInstance3D:
		c += 1
	for ch: Node in n.get_children():
		c += _count(ch)
	return c

func _tris(n: Node) -> int:
	var t: int = 0
	if n is Node3D and not (n as Node3D).visible:
		return 0
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var m: Mesh = (n as MeshInstance3D).mesh
		for i: int in m.get_surface_count():
			var arr: Array = m.surface_get_arrays(i)
			var idx: Variant = arr[Mesh.ARRAY_INDEX]
			t += (idx as PackedInt32Array).size() / 3 if idx != null else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	for ch: Node in n.get_children():
		t += _tris(ch)
	return t
