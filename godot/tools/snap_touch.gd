extends Node
## Capturas del diseño táctil MOBA: robot, caza, guardián y selector de formas abierto.
## xvfb-run godot --rendering-driver opengl3 --resolution 2340x1080 res://tools/snap_touch.tscn -- <prefijo> [chasis]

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
	var m := main.get_node("GV3") as MechaController
	if args.size() > 1:
		m.apply_chassis(load("res://data/chassis/%s.tres" % args[1]) as ChassisData)
	m.max_health = 1e6
	m.health = 1e6
	var tc := get_tree().root.find_child("TouchControls", true, false) as TouchControls
	Settings.touch_layout.apply_preset(TouchLayout.Preset.MOBA)
	tc.force_enabled = true
	tc.enabled = true
	tc.visible = true
	hud.set_touch_layout(true)
	for i: int in 40:
		await get_tree().physics_frame
	await _shot(args[0] + "_normal.png")
	for md: Array in [[MechaController.Mode.JET, "_caza"], [MechaController.Mode.GUARDIAN, "_guardian"]]:
		m.complete_transform(md[0])
		m.global_position.y += 12.0
		for i: int in 30:
			await get_tree().physics_frame
		await _shot(args[0] + md[1] + ".png")
	m.complete_transform(MechaController.Mode.ROBOT)
	for i: int in 30:
		await get_tree().physics_frame
	var p: Vector2 = Settings.touch_layout.resolve(get_viewport().get_visible_rect().size)[&"transform"].pos
	var ev := InputEventScreenTouch.new()
	ev.index = 0
	ev.position = p
	ev.pressed = true
	tc._on_touch(ev)
	await get_tree().create_timer(0.6).timeout
	await _shot(args[0] + "_formas.png")
	get_tree().quit()

func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
