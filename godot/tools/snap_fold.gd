extends SceneTree
## Capturas del plegado mecánico (T1):
## godot --path . -s res://tools/snap_fold.gd -- <id> <prefijo_salida> [yaw] [p1,p2,...|g1,...]
func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var id: String = args[0] if args.size() > 0 else "gv3"
	var out: String = args[1] if args.size() > 1 else "/tmp/fold"
	var yaw: float = float(args[2]) if args.size() > 2 else 235.0
	var steps: PackedStringArray = (args[3] if args.size() > 3 else "0,0.3,0.55,0.75,0.88,1").split(",")
	var root := Node3D.new()
	get_root().add_child(root)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.6, 0.66)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.72, 0.78)
	env.environment.ambient_light_energy = 0.8
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.light_energy = 1.3
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	ground.mesh = pm
	root.add_child(ground)
	var data := load("res://data/chassis/%s.tres" % id) as ChassisData
	var v: Node3D = ChassisBuilder.build_visual(data)
	root.add_child(v)
	v.rotation_degrees.y = yaw
	var frame := v.find_child("Airframe", true, false) as Node3D
	var fold := TransformFold.create(v, data.height, frame.position.y if frame != null else 3.2, data.vehicle)
	if fold == null:
		push_error("Sin plegado para " + id)
		quit(1)
		return
	var cam := Camera3D.new()
	root.add_child(cam)
	var h: float = data.height
	cam.look_at_from_position(Vector3(h * 1.3, h * 0.85, -h * 1.5), Vector3(0, h * 0.42, 0))
	cam.fov = 50
	for i: int in steps.size():
		# "g0.5" = guardián (GERWALK) al 50 %; un número solo = plegado hacia caza.
		if steps[i].begins_with("g"):
			fold.apply(0.0, float(steps[i].substr(1)))
		else:
			fold.apply(float(steps[i]))
		for f in 6:
			await process_frame
		get_root().get_texture().get_image().save_png("%s_%d.png" % [out, i])
	quit()
