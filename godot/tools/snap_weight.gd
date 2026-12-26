extends Node
## Secuencia de peso: xvfb-run godot --rendering-driver opengl3 --fixed-fps 60 --resolution 960x540
## res://tools/snap_weight.tscn -- <prefijo>. Lanzado, derribado, tendido, levantándose y agazapado antes de saltar.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var prefix: String = OS.get_cmdline_user_args()[0]
	Settings.squad_size = 0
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
	hud.hangar_screen.close(true)
	for l: Node in main.find_children("*", "CanvasLayer", true, false):
		(l as CanvasLayer).visible = false
	get_tree().paused = false
	(main.get_node("WaveDirector") as Node).process_mode = Node.PROCESS_MODE_DISABLED
	var m := main.get_node("GV3") as MechaController
	m.invulnerable_time = 1e6
	for d: Node in get_tree().get_nodes_in_group(&"enemies"):
		d.queue_free()
	await _wait(20)
	RenderingServer.render_loop_enabled = false
	var cam := Camera3D.new()
	cam.fov = 42.0
	main.add_child(cam)
	var at: Vector3 = m.global_position + Vector3(0.0, 0.0, -9.0)
	for id: String in ["runner", "spitter"]:
		for shot: Array in [["lanzado", Vector3(0.0, 19.0, -2.5), 24], ["derribo", Vector3(0.0, 8.0, -33.0), 14],
				["tendido", Vector3(0.0, 8.0, -33.0), 44], ["levanta", Vector3(0.0, 8.0, -33.0), 72]]:
			var z: Zombie = await _spawn(main, id, at)
			z.take_damage(1.0, z.get_aim_point(), shot[1], true, m.global_position, 2.0, 0.0)
			await _game(shot[2] / 60.0)
			await _shoot(cam, z, "%s_%s_%s.png" % [prefix, id, shot[0]])
			z.queue_free()
	var j: Zombie = await _spawn(main, "runner", at + Vector3(0.0, 0.0, -6.0))
	j._leap_cd = 0.0
	for f: int in 120:
		await _wait(1)
		if j.state == Zombie.Z.WINDUP and j._pounce and j._state_t > 0.22:
			await _shoot(cam, j, "%s_agazapado.png" % prefix)
			break
	get_tree().quit()

func _spawn(main: Node, id: String, at: Vector3) -> Zombie:
	var z := Zombie.create(load("res://data/zombies/%s.tres" % id))
	main.add_child(z)
	z.activate(at)
	z.health = 1e6
	await _wait(8)
	return z

func _shoot(cam: Camera3D, z: Zombie, path: String) -> void:
	get_tree().paused = true
	RenderingServer.render_loop_enabled = true
	var mid: Vector3 = Vector3(z.global_position.x, z.data.height * 0.55, z.global_position.z)
	cam.look_at_from_position(mid + Vector3(z.data.height * 3.0, 1.2, z.data.height * 0.8), mid)
	cam.make_current()
	for i: int in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	RenderingServer.render_loop_enabled = false   # exige --fixed-fps; no dibuja mientras espera
	get_tree().paused = false

func _wait(n: int) -> void:
	for i: int in n:
		await get_tree().physics_frame

## Tiempo de juego: no cuenta la pausa de impacto, que va en tiempo real.
func _game(sec: float) -> void:
	var t: float = 0.0
	while t < sec:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
