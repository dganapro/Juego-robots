extends SceneTree
## Lámina de todos los chasis (robot y vehículo) para revisión visual:
## godot --path . -s res://tools/snap_all.gd -- <salida.png> [robot|vehicle] [yaw]
const IDS: Array[String] = ["gv3", "sr5", "titan_v", "titan01", "ignis01", "kage_pyro", "m9_valkyr"]
func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/all.png"
	var form: String = args[1] if args.size() > 1 else "robot"
	var yaw: float = float(args[2]) if args.size() > 2 else 20.0
	var root := Node3D.new()
	get_root().add_child(root)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.6, 0.66)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.72, 0.78)
	env.environment.ambient_light_energy = 0.7
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -30, 0)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 60)
	ground.mesh = pm
	root.add_child(ground)
	var spacing: float = 14.0 if form == "robot" else 16.0
	for i: int in IDS.size():
		var data := load("res://data/chassis/%s.tres" % IDS[i]) as ChassisData
		var v: Node3D = ChassisBuilder.build_visual(data)
		root.add_child(v)
		v.position.x = (float(i) - 3.0) * spacing
		v.rotation_degrees.y = yaw
		if form == "vehicle":
			(v.get_node("RobotForm") as Node3D).visible = false
			var jf := v.get_node_or_null("JetForm") as Node3D
			if jf != null:
				jf.visible = true
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 8, -40), Vector3(0, 4.5, 0))
	cam.fov = 58 if form == "vehicle" else 22
	for f in 12:
		await process_frame
	get_root().get_texture().get_image().save_png(out)
	quit()
