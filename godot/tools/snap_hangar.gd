## Capturas del hangar: xvfb-run godot --path . --rendering-driver opengl3 --resolution 1920x1080 res://tools/snap_hangar.tscn -- <carpeta> [touch] [volver] [todos] [taller] [top] [carga]
extends Node
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var dir: String = args[0] + "/"
	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	add_child(main)
	await _wait(8)
	var hud := main.get_node("HUD") as HUD
	var hs: HangarScreen = hud.hangar_screen
	if args.has("touch"):
		var tc := get_tree().root.find_child("TouchControls", true, false) as TouchControls
		tc.force_enabled = true
		Settings.force_phone_profile = true
		tc.enabled = true
		tc.visible = true
		hud.set_touch_layout(true)
	if args.has("volver"):
		hs.close(true)
		hs.open(hud._chassis_list, hud.mecha.chassis, true, true)
	else:
		hs.close(true)
		hs.open(hud._chassis_list, null, false, false)
		hs.offer_run({"wave": 2, "level": 1})
	for i: int in (hs.chassis_list.size() if args.has("todos") else 1):
		hs._select(i)
		for f: int in 3:
			hs._set_form(f)
			if hs.current_form() == f and (f == 0 or args.has("todos")):
				hs._intro = 0.0
				await _shot("%s%d_%d.png" % [dir, i + 1, f])
	if args.has("taller"):
		hs.workshop.open()
		await _shot(dir + "taller.png")
		hs.workshop.close()
	if args.has("top"):
		hs.open_top()
		await _shot(dir + "top.png")
		hs.close_top()
	if args.has("carga"):
		hs.confirm()
		await _shot(dir + "carga.png")
	get_tree().quit()

func _wait(n: int) -> void:
	for i: int in n:
		await get_tree().process_frame

func _shot(path: String) -> void:
	await _wait(3)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
