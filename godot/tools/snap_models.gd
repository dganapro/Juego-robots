extends Node
## Etapa Modelos: captura del GV-3 y de los zombis lado a lado (antes/después).
## xvfb-run godot --rendering-driver opengl3 --resolution 1600x900 --path godot res://tools/snap_models.tscn -- <salida.png> [angulo] [mecha|zombis]

func _ready() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/models.png"
	var yaw: float = float(args[1]) if args.size() > 1 else 200.0
	var mode: String = args[2] if args.size() > 2 else "mecha"
	var root := Node3D.new()
	add_child(root)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.46, 0.5, 0.56)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.72, 0.78)
	env.environment.ambient_light_energy = 0.7
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -40, 0)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	ground.mesh = pm
	root.add_child(ground)
	var data := load("res://data/chassis/gv3.tres") as ChassisData
	var v: Node3D = ChassisBuilder.build_visual(data)
	v.position = Vector3.ZERO
	v.visible = mode == "mecha"
	v.rotation_degrees.y = yaw
	root.add_child(v)
	var x: float = -2.6
	for zid: String in ["runner", "spitter", "brute"]:
		var zd := load("res://data/zombies/%s.tres" % zid) as ZombieData
		if zd == null:
			continue
		var z := Zombie.create(zd)
		root.add_child(z)
		z.position = Vector3(x, 0, 0)
		z.rotation_degrees.y = yaw
		z.visible = mode == "zombis"
		z.process_mode = Node.PROCESS_MODE_DISABLED
		x += 2.6
	var cam := Camera3D.new()
	root.add_child(cam)
	if mode == "mecha":
		var h: float = data.height
		cam.look_at_from_position(Vector3(h * 0.75, h * 0.62, -h * 1.15), Vector3(0, h * 0.5, 0))
	else:
		cam.look_at_from_position(Vector3(3.0, 5.0, -15.0), Vector3(0.6, 2.4, 0))
	cam.fov = 48
	for i in 16:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out)
	get_tree().quit()
