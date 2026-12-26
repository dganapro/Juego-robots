extends Node
## Capturas del nivel 1: hangar con modos, tutorial y victoria.
## xvfb-run -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --resolution 1600x900 res://tools/snap_level.tscn -- <carpeta> [touch]

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var dir: String = args[0] + "/"
	LevelProgress.path = "user://snap_levels.cfg"
	DirAccess.remove_absolute(LevelProgress.path)
	Settings.squad_size = 1
	Settings.touch_guide_seen = true
	seed(7)
	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	main.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(main)
	await _wait(5)
	var hud := main.get_node("HUD") as HUD
	var d := main.get_node("WaveDirector") as WaveDirector
	if args.has("touch"):
		var tc := get_tree().root.find_child("TouchControls", true, false) as TouchControls
		tc.force_enabled = true
		Settings.force_phone_profile = true
		tc.enabled = true
		if args.has("moba"):
			Settings.touch_layout.apply_preset(TouchLayout.Preset.MOBA)
		tc.visible = true
		hud.set_touch_layout(true)
	hud.hangar_screen.offer_run({"wave": 2, "level": 1})
	await _wait(8)
	await _shot(dir + "hangar.png")
	hud._first_hangar_done = true
	hud.hangar_screen.close(true)
	await _wait(60)
	hud.coach.mark(&"move")
	await _wait(3)
	await _shot(dir + "tutorial.png")
	hud.coach.skip()
	d.wave = 5
	d.combat_time = 271.0
	d.kills = 94
	d.score = 3120
	d._on_wave_cleared()
	await get_tree().create_timer(HUD.RESULT_DELAY_S + LevelResult.GUARD_S + 1.0).timeout
	await _shot(dir + "victoria.png")
	var pm := main.get_node("PauseMenu") as PauseMenu
	pm.open()
	pm._show_page("stats")
	await _wait(4)
	await _shot(dir + "datos.png")
	DirAccess.remove_absolute(LevelProgress.path)
	get_tree().quit()

func _wait(n: int) -> void:
	for i: int in n:
		await get_tree().process_frame

func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
