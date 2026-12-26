extends Node
## Una captura por cabina: xvfb-run godot --rendering-driver opengl3 --resolution 1600x900 --fixed-fps 60
## res://tools/snap_cockpits.tscn -- <carpeta> [touch]
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var dir: String = args[0] + "/"
	Settings.squad_size = 0
	Settings.touch_guide_seen = true
	Settings.adaptive = false
	Settings.quality_auto = false
	Settings.quality = Settings.Quality.MEDIUM
	Settings.comic_style = true
	Settings.visor_filter = false
	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	add_child(main)
	await _wait(3)
	Settings._apply_graphics()
	Settings.apply_to_scene(main)
	var hud := main.get_node("HUD") as HUD
	await _wait(10)
	await _shot(dir + "hangar.png")
	hud.hangar_screen.close(true)
	get_tree().paused = false
	var m := main.get_node("GV3") as MechaController
	m.invulnerable_time = 1e6
	hud.director.start()
	hud.director.wave = 2
	hud.director._phase_t = 999.0
	Settings.first_person = true
	for r: Array in [["robot", "titan01", 0], ["caza", "gv3", 1], ["moto", "sr5", 1], ["blindado", "titan_v", 1], ["jeep", "m9_valkyr", 1], ["helicoptero", "m9_valkyr", 2]]:
		m.apply_chassis(load("res://data/chassis/%s.tres" % r[1]))
		m.global_position = Vector3(0.0, 22.0 if r[0] in ["caza", "helicoptero"] else 0.2, 60.0)
		m.camera_rig.yaw = 0.35
		m.facing_yaw = 0.35
		m.camera_rig.pitch = 0.0
		m.complete_transform([MechaController.Mode.ROBOT, MechaController.Mode.JET, MechaController.Mode.GUARDIAN][r[2]])
		Input.action_press(&"move_forward")
		Input.action_press(&"move_left")
		for i: int in 46:
			if r[0] in ["caza", "helicoptero"]:
				m.camera_rig.yaw += 0.018
			await _wait(1)
		if r[0] == "blindado":
			m.camera_rig.cockpit._recoil = 0.0
			var ab := m.get_node("VehicleAbility") as VehicleAbility
			ab.activate()
			await _wait(12)
		await _shot(dir + "%s.png" % r[0])
		Input.action_release(&"move_forward")
		Input.action_release(&"move_left")
	get_tree().quit()

func _wait(n: int) -> void:
	# Requiere --fixed-fps 60. Se dibuja solo antes de cada captura (sin GPU cuesta mucho).
	RenderingServer.render_loop_enabled = false
	for i: int in n:
		await get_tree().process_frame

func _shot(p: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i: int in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(p)
