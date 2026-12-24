extends Node
## Vistas de los vehículos E8 y de su plegado: -- <salida> <id,id> [form|fold] [p…]
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	ArtStyle.set_style(ArtStyle.Style.CEL)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.80, 0.83, 0.87)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.62, 0.66, 0.78)
	env.environment.ambient_light_energy = 0.55
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 215, 0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	add_child(sun)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	fl.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.55, 0.58, 0.62)
	fl.material_override = fm
	add_child(fl)
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 26
	cam.current = true
	ArtStyle.attach_pixel(cam)
	var what: String = a[2] if a.size() > 2 else "form"
	for spec: String in a[1].split(","):
		var id: String = spec.trim_suffix(":heli")
		var heli: bool = spec.ends_with(":heli")
		var data := load("res://data/chassis/%s.tres" % id) as ChassisData
		var v := ChassisBuilder.build_visual(data)
		add_child(v)
		var fold := TransformFold.create(v, data.height, (v.find_child("Airframe", true, false) as Node3D).position.y, data.vehicle)
		var views: Array = [Vector3(-0.75, 0.42, -1.0), Vector3(-1.0, 0.1, 0.0), Vector3(0.7, 0.55, 1.0)]
		var ps: Array = [1.0, 1.0, 1.0]
		if what == "fold":
			ps = [0.0, 0.2, 0.35, 0.5, 0.62, 0.75, 0.85, 1.0]
			views = []
			for i: int in 8: views.append(Vector3(-0.85, 0.3, -1.0))
		for i: int in ps.size():
			fold.apply(0.0 if heli else ps[i], ps[i] if heli else 0.0)
			var c := Vector3(0, 3.4 if what == "fold" else 2.6, 0.8 if what == "form" else 0.0)
			cam.look_at_from_position(c + (views[i] as Vector3).normalized() * (34.0 if what == "fold" else 29.0), c)
			for f in 5: await get_tree().process_frame
			get_viewport().get_texture().get_image().save_png("%s/%s%s_%d.png" % [a[0], id, "_h" if heli else "", i])
		v.free()
	get_tree().quit()
