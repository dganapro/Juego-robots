extends SceneTree
## Captura de un chasis (verificación visual): godot --path . -s res://tools/snap_chassis.gd -- <id> <salida.png> [modo]
func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var id: String = args[0] if args.size() > 0 else "gv3"
	var out: String = args[1] if args.size() > 1 else "/tmp/snap.png"
	var form: String = args[2] if args.size() > 2 else "robot"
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
	if form != "robot":
		var rf := v.get_node_or_null("RobotForm") as Node3D
		var jf := v.get_node_or_null("JetForm") as Node3D
		if form == "vehicle" and jf != null:
			rf.visible = false
			jf.visible = true
	v.rotation_degrees.y = float(args[3]) if args.size() > 3 else 200.0
	var cam := Camera3D.new()
	root.add_child(cam)
	var h: float = data.height
	cam.look_at_from_position(Vector3(h * 0.95, h * 0.7, -h * 1.35), Vector3(0, h * 0.5, 0))
	cam.fov = 50
	for i in 12:
		await process_frame
	var img := get_root().get_texture().get_image()
	img.save_png(out)
	quit()
