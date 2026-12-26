extends Node
## Capturas del visor y del ambiente: xvfb-run godot --rendering-driver opengl3
## --resolution 1920x1080 res://tools/snap_visor.tscn -- <carpeta> [touch] [dusk]
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var dir: String = args[0] + "/"
	Settings.squad_size = 2
	Settings.touch_guide_seen = true
	Settings.adaptive = false
	Settings.quality_auto = false
	Settings.quality = Settings.Quality.MEDIUM
	Settings.comic_style = true
	Settings.neon_night = not args.has("dusk")
	Settings.visor_filter = not args.has("touch")
	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	add_child(main)
	await _wait(3)
	Settings._apply_graphics()
	Settings.apply_to_scene(main)
	var hud := main.get_node("HUD") as HUD
	hud.hangar_screen.close(true)
	get_tree().paused = false
	if args.has("touch"):
		var tc := main.find_child("TouchControls", true, false) as TouchControls
		tc.enabled = true
		tc.visible = true
		tc._apply_mobile_settings()
	var m := main.get_node("GV3") as MechaController
	m.max_health = 1200.0
	m.health = 860.0
	m.invulnerable_time = 1e6
	hud.director.start()
	hud.director.wave = 2
	hud.director._phase_t = 999.0
	await _wait(150)
	hud.director.score = 4250
	await _shot(dir + "robot.png")
	m.complete_transform(MechaController.Mode.JET)
	m.global_position.y = 16.0
	m.camera_rig.yaw += 1.2
	m.burst = m.burst_max
	await _wait(40)
	await _shot(dir + "caza.png")
	if args.has("armas"):
		m.complete_transform(MechaController.Mode.ROBOT)
		m.global_position.y = 0.0
		hud.director.restart_wave()
		m.loadout.set_loadout(Loadout.Set.BLADE)
		m.loadout.shield = 0.55
		await _wait(50)
		await _shot(dir + "espada.png")
		Input.action_press(&"fire_secondary")
		m.loadout.charge = 0.6
		m.camera_rig.yaw += 2.4
		await _wait(5)
		m.loadout.charge = 0.6
		await _shot(dir + "guardia.png")
		var cam := Camera3D.new()
		main.add_child(cam)
		cam.look_at_from_position(m.global_position + Basis(Vector3.UP, m.facing_yaw) * Vector3(5.5, 6.0, -13.0), m.global_position + Vector3.UP * 4.2)
		cam.make_current()
		await _shot(dir + "guardia_frente.png")
		m.camera_rig.camera.make_current()
		cam.queue_free()
		Settings.first_person = true
		await _wait(60)
		await _shot(dir + "cabina_escudo.png")
		Input.action_release(&"fire_secondary")
		m.loadout.set_loadout(Loadout.Set.GUNS)
		m.health = 260.0
		await _wait(50)
		await _shot(dir + "cabina_armas.png")
		m.complete_transform(MechaController.Mode.JET)
		m.global_position.y = 22.0
		m.health = 1000.0
		await _wait(50)
		await _shot(dir + "cabina_caza.png")
		Settings.first_person = false
	if args.has("enemigos"):
		m.complete_transform(MechaController.Mode.ROBOT)
		m.global_position.y = 0.0
		await _wait(30)
		var f: Vector3 = m.get_camera_forward()
		var sidev: Vector3 = f.cross(Vector3.UP)
		var i: int = 0
		for id: String in ["guard", "drone", "guard", "drone"]:
			var z := Zombie.create(load("res://data/zombies/%s.tres" % id))
			main.add_child(z)
			z.activate(m.global_position + f * (20.0 + 3.0 * i) + sidev * (i * 9.0 - 16.0) + Vector3.UP * (-9.0 if id == "drone" else 0.0))
			z.look_at(m.global_position * Vector3(1, 0, 1) + Vector3.UP * z.global_position.y)
			z.process_mode = Node.PROCESS_MODE_DISABLED
			i += 1
		var c2 := Camera3D.new()
		main.add_child(c2)
		c2.look_at_from_position(m.global_position + f * 9.0 + Vector3.UP * 5.0 - sidev * 4.0, m.global_position + f * 26.0 + Vector3.UP * 4.0 - sidev * 2.0)
		c2.make_current()
		await _wait(8)
		await _shot(dir + "enemigos.png")
	if args.has("full"):
		m.complete_transform(MechaController.Mode.GUARDIAN)
		m.camera_rig.yaw += 1.6
		await _wait(40)
		await _shot(dir + "guardian.png")
	get_tree().quit()

func _wait(n: int) -> void:
	# Requiere --fixed-fps 60. Se dibuja solo antes de cada captura (sin GPU cuesta mucho).
	RenderingServer.render_loop_enabled = false
	for i: int in n:
		await get_tree().process_frame
	RenderingServer.render_loop_enabled = true
	for i: int in 4:
		await get_tree().process_frame

func _shot(p: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(p)
