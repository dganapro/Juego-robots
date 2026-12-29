extends Node
## E18 · Las dos vistas disparando: xvfb-run godot --rendering-driver opengl3 --resolution 1280x720 --fixed-fps 60
## res://tools/snap_vistas.tscn -- <carpeta> [chasis,…]
## Por robot: ráfaga y cañón en cabina (c_) y en tercera persona (t_), más el cambio de vista.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var dir: String = args[0] + "/"
	var ids: PackedStringArray = args[1].split(",") if args.size() > 1 else PackedStringArray(["gv3", "titan01"])
	Settings.squad_size = 0
	Settings.touch_guide_seen = true
	Settings.adaptive = false
	Settings.quality_auto = false
	Settings.quality = Settings.Quality.MEDIUM
	Settings.comic_style = true
	Settings.visor_filter = false
	Settings.first_person = false
	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	add_child(main)
	await _wait(3)
	Settings._apply_graphics()
	Settings.apply_to_scene(main)
	var hud := main.get_node("HUD") as HUD
	await _wait(10)
	hud.hangar_screen.close(true)
	get_tree().paused = false
	var m := main.get_node("GV3") as MechaController
	m.invulnerable_time = 1e6
	var w := m.get_node("WeaponSystem") as WeaponSystem
	for id: String in ids:
		m.apply_chassis(load("res://data/chassis/%s.tres" % id))
		m.complete_transform(MechaController.Mode.ROBOT)
		m.global_position = Vector3(0.0, 0.2, 60.0)
		m.camera_rig.yaw = 0.35
		m.facing_yaw = 0.35
		m.camera_rig.pitch = 0.0
		for fp: bool in [true, false]:
			var v: String = "%s_%s" % ["c" if fp else "t", id]
			Settings.first_person = fp
			await _wait(60)
			w.heat = 0.0
			await _shot(dir + v + "_0quieto.png")
			Input.action_press(&"fire_primary")
			await _wait(34)
			await _fired(w)
			await _shot(dir + v + "_1rafaga.png")
			Input.action_release(&"fire_primary")
			await _wait(40)
			w.heat = 0.0
			Input.action_press(&"fire_secondary")
			await _fired(w)
			Input.action_release(&"fire_secondary")
			await _shot(dir + v + "_2canon.png")
			await _wait(5)
			await _shot(dir + v + "_3canon8.png")
			await _wait(90)
	# Cambio de vista: entrar y salir.
	for fp: bool in [true, false]:
		Settings.first_person = fp
		for i: int in 5:
			await _wait(3)
			await _shot(dir + "x_%s_%d.png" % ["entra" if fp else "sale", i])
		await _wait(60)
	get_tree().quit()

func _fired(w: WeaponSystem) -> void:
	var hit: Array = [false]
	var cb := func(_h: bool) -> void: hit[0] = true
	w.fired.connect(cb)
	for i: int in 90:
		if hit[0]:
			break
		await _wait(1)
	w.fired.disconnect(cb)

func _wait(n: int) -> void:
	# Requiere --fixed-fps 60. Se dibuja solo antes de cada captura (sin GPU cuesta mucho).
	RenderingServer.render_loop_enabled = false
	for i: int in n:
		await get_tree().process_frame

func _shot(p: String) -> void:
	RenderingServer.render_loop_enabled = true
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(p)
