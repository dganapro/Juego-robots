extends Node
## Capturas de los comandos: panel en partida (teclado, Xbox, PlayStation), COMBOS y guía del celular.
## xvfb-run godot --rendering-driver opengl3 --resolution 1920x1080 res://tools/snap_commands.tscn -- <carpeta>

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var dir: String = OS.get_cmdline_user_args()[0] + "/"
	Settings.squad_size = 0
	Settings.touch_guide_seen = true
	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	add_child(main)
	await _wait(5)
	var hud := main.get_node("HUD") as HUD
	hud.hangar_screen.close(true)
	get_tree().paused = false
	var m := main.get_node("GV3") as MechaController
	m.max_health = 1e6
	m.health = 1e6
	await _wait(40)
	await _shot(dir + "pc_robot.png")
	m.burst = m.burst_max
	m.complete_transform(MechaController.Mode.JET)
	await _wait(20)
	await _shot(dir + "pc_caza.png")
	m.complete_transform(MechaController.Mode.ROBOT)
	hud._pad_active = true
	PadGlyphs.force_style = PadGlyphs.Style.XBOX
	await _wait(20)
	await _shot(dir + "xbox_robot.png")
	PadGlyphs.force_style = PadGlyphs.Style.PLAYSTATION
	await _wait(20)
	await _shot(dir + "ps_robot.png")
	var pm := main.get_node("PauseMenu") as PauseMenu
	hud._pad_active = false
	PadGlyphs.force_style = PadGlyphs.Style.XBOX
	pm.open()
	await _wait(5)
	await _shot(dir + "pausa.png")
	pm.close()
	pm.open_moves()
	var v: MovesView = pm.moves_view
	await _wait(5)
	await _shot(dir + "combos_pc.png")
	v.set_cat(MoveList.Cat.SPECIAL)
	await _wait(5)
	await _shot(dir + "combos_especiales.png")
	v.step_robot(4)
	v.set_cat(MoveList.Cat.COMBO)
	v.set_device(MoveList.Device.PAD)
	await _wait(5)
	await _shot(dir + "combos_mando.png")
	v.set_device(MoveList.Device.TOUCH)
	await _wait(5)
	await _shot(dir + "combos_celular.png")
	v.set_cat(MoveList.Cat.BASIC)
	v.set_device(MoveList.Device.PAD)
	await _wait(5)
	await _shot(dir + "combos_basicos.png")
	v.set_device(MoveList.Device.TOUCH)
	v.set_cat(MoveList.Cat.FORM)
	await _wait(5)
	await _shot(dir + "combos_formas.png")
	pm.close()
	PadGlyphs.force_style = -1
	var tc := get_tree().root.find_child("TouchControls", true, false) as TouchControls
	Settings.touch_layout.apply_preset(TouchLayout.Preset.MOBA)
	tc.force_enabled = true
	tc.enabled = true
	tc.visible = true
	hud.set_touch_layout(true)
	await _wait(20)
	tc.begin_guide()
	await _wait(5)
	await _shot(dir + "guia_celular.png")
	tc.end_guide()
	m.apply_chassis(load("res://data/chassis/m9_valkyr.tres") as ChassisData)
	m.complete_transform(MechaController.Mode.JET)
	await _wait(30)
	await _shot(dir + "celular_jeep.png")
	get_tree().quit()

func _wait(n: int) -> void:
	for i: int in n:
		await get_tree().process_frame

func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
