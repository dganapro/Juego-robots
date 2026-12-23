extends Node
## Retratos y plegado del Kage-Pyro en estilo cómic. -- <prefijo> [robot|fold|jet|all]
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var what: String = a[1] if a.size() > 1 else "all"
	ArtStyle.set_style(ArtStyle.Style.CEL)
	Settings.quality = Settings.Quality.HIGH
	var arena := (load("res://scenes/arena/Arena.tscn") as PackedScene).instantiate() as Node3D
	add_child(arena)
	Settings.apply()
	get_tree().root.msaa_3d = Viewport.MSAA_4X
	ArtStyle.apply_environment(arena)
	var data := load("res://data/chassis/kage_pyro.tres") as ChassisData
	var v := ChassisBuilder.build_visual(data)
	add_child(v)
	v.position = Vector3(-3, 0, 6)
	v.rotation.y = PI
	var fold := TransformFold.create(v, data.height, 3.0, data.vehicle)
	var cam := Camera3D.new()
	cam.fov = 38
	add_child(cam)
	cam.current = true
	ArtStyle.attach_pixel(cam)
	print("DC robot=", MeshMerge.surface_count(v.get_node("RobotForm")), " jet=", MeshMerge.surface_count(v.get_node("JetForm")))
	if what in ["robot", "all"]:
		_pose(v)
		var i := 0
		for d: Vector3 in [Vector3(-6.0, 1.6, 13.0), Vector3(9, 6.0, -11.5), Vector3(13.5, 4.5, 3.5)]:
			cam.look_at_from_position(v.position + d, v.position + Vector3(0, 4.3, 0))
			await _shot("%s_robot%d.png" % [a[0], i])
			i += 1
		cam.fov = 15
		cam.look_at_from_position(v.position + Vector3(-5, 6.6, 13.0), v.position + Vector3(0, 6.6, 0))
		await _shot(a[0] + "_cara.png")
		cam.fov = 38
	if what in ["fold", "all"]:
		var i := 0
		for p: float in [0.0, 0.15, 0.3, 0.42, 0.55, 0.68, 0.8, 1.0]:
			fold.apply(p)
			cam.look_at_from_position(v.position + Vector3(-11, 7.5, 13.5), v.position + Vector3(0, 3.6, 0))
			await _shot("%s_fold%d.png" % [a[0], i])
			i += 1
	if what in ["jet", "all"]:
		fold.apply(1.0)
		var i := 0
		for d: Vector3 in [Vector3(-9, 5.5, 12.0), Vector3(0.01, 17, 0.0), Vector3(0, 1.0, 15), Vector3(4, 3.0, -15)]:
			cam.look_at_from_position(v.position + Vector3(0, 3, 0) + d, v.position + Vector3(0, 3, 0), Vector3.UP if d.y < 15 else Vector3.BACK)
			await _shot("%s_jet%d.png" % [a[0], i])
			i += 1
	get_tree().quit()

func _pose(v: Node3D) -> void:
	for s: String in ["L", "R"]:
		var k: float = -1.0 if s == "L" else 1.0
		(v.find_child("Shoulder_" + s, true, false) as Node3D).rotation = Vector3(0.10, 0, k * 0.24)
		(v.find_child("Elbow_" + s, true, false) as Node3D).rotation.x = 0.45
		(v.find_child("Hip_" + s, true, false) as Node3D).rotation = Vector3(0.18 - 0.12 * k, 0, k * 0.16)
		(v.find_child("Knee_" + s, true, false) as Node3D).rotation.x = -0.32
		(v.find_child("Ankle_" + s, true, false) as Node3D).rotation = Vector3(0.14 + 0.12 * k, 0, -k * 0.16)
	var kat := v.find_child("Katana", true, false) as Node3D
	if kat != null:
		kat.rotation = Vector3(0.45, 0.0, 0.5)

func _shot(path: String) -> void:
	for k: int in 5:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(path)
