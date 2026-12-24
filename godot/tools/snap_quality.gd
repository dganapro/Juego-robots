extends Node
## Capturas para comparar Baja/Media/Alta/Ultra (misma toma) y las pestañas de Ajustes.
## xvfb-run godot --rendering-driver opengl3 --resolution 1600x900 res://tools/snap_quality.tscn -- <carpeta> [web] [touch]

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var dir: String = args[0] + "/"
	Settings.force_web_profile = args.has("web")
	Settings.squad_size = 1
	Settings.touch_guide_seen = true
	Settings.show_fps = true
	seed(7)
	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	main.process_mode = Node.PROCESS_MODE_PAUSABLE   # esta herramienta corre siempre; la partida no
	add_child(main)
	await _wait(5)
	var hud := main.get_node("HUD") as HUD
	hud.hangar_screen.close(true)
	get_tree().paused = false
	if args.has("touch"):
		var tc := get_tree().root.find_child("TouchControls", true, false) as TouchControls
		tc.force_enabled = true
		Settings.force_phone_profile = true
		tc.enabled = true
		tc.visible = true
		hud.set_touch_layout(true)
	await _wait(30)
	get_tree().paused = true
	for q: int in 4:
		Settings.set_quality(q)
		await _wait(6)
		await _shot(dir + "q%d.png" % q)
	var pm := main.get_node("PauseMenu") as PauseMenu
	pm.open()
	pm._show_page("settings")
	for i: int in 2:
		pm._tabs.current_tab = i
		await _wait(4)
		await _shot(dir + "menu%d.png" % i)
	get_tree().quit()

func _wait(n: int) -> void:
	for i: int in n:
		await get_tree().process_frame

func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
