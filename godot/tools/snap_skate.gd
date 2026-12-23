extends Node
## Capturas del deslizamiento (E6): pasos → patina → sprint → curva → derrape.
## xvfb-run godot --rendering-driver opengl3 --resolution 1280x720 res://tools/snap_skate.tscn -- <prefijo> [chasis]

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	Settings.squad_size = 0
	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	add_child(main)
	for i: int in 3:
		await get_tree().process_frame
	var hud := main.get_node("HUD") as HUD
	if hud.hangar_screen != null and hud.hangar_screen.is_open():
		hud.hangar_screen.close(true)
	get_tree().paused = false
	hud.visible = false
	ArtStyle.set_style(ArtStyle.Style.CEL)
	var m := main.get_node("GV3") as MechaController
	if args.size() > 1:
		m.apply_chassis(load("res://data/chassis/%s.tres" % args[1]) as ChassisData)
	m.max_health = 1e6
	m.health = 1e6
	m.collision_mask &= ~CollisionLayers.ENEMIES
	m.global_position = Vector3(-80, 0.1, 95)
	m.camera_rig.yaw = 0.0
	var cam := Camera3D.new()
	cam.fov = 50
	add_child(cam)
	cam.current = true
	await _run(20)
	Input.action_press(&"move_forward")
	# nombre, ticks, acción previa, cámara relativa
	var shots: Array = [["1_pasos", 14, ""], ["2_pasos", 12, ""], ["3_desliza", 50, ""], ["4_sprint", 40, "+sprint"],
		["5_atras", 6, ""], ["6_curva", 16, "+move_right"], ["7_derrape", 14, "-all"]]
	for s: Array in shots:
		var a: String = s[2]
		if a.begins_with("+"):
			Input.action_press(a.substr(1))
		elif a == "-all":
			for n: String in ["move_forward", "move_right", "sprint"]:
				Input.action_release(n)
		await _run(s[1])
		var off := Vector3(-13, 4.5, -7) if s[0] != "5_atras" and s[0] != "6_curva" else Vector3(3, 6, 17)
		cam.global_position = m.global_position + off
		cam.look_at(m.global_position + Vector3.UP * 3.6)
		get_tree().paused = true
		for i: int in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s_%s.png" % [args[0], s[0]])
		get_tree().paused = false
	get_tree().quit()

func _run(n: int) -> void:
	for i: int in n:
		await get_tree().physics_frame
