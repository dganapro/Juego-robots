extends Node
## Retrato de los enemigos en la arena real: xvfb-run godot --rendering-driver opengl3 --fixed-fps 60
## --resolution 1280x720 res://tools/snap_enemies.tscn -- <prefijo> [dusk] [runner,brute,...]
## Por enemigo: frente, espalda, carrera y golpe (y sin placas, si las tiene). Al final, la horda.
const POSES: Array = [["frente", 24.0], ["espalda", 150.0], ["carrera", -80.0], ["golpe", 30.0], ["roto", 24.0]]

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var ids: PackedStringArray = ["runner", "brute", "spitter", "guard", "drone", "boss"]
	for a: String in args.slice(1):
		if a != "dusk" and a != "film":
			ids = a.split(",")
	Settings.squad_size = 0
	Settings.adaptive = false
	Settings.quality_auto = false
	Settings.quality = Settings.Quality.MEDIUM
	Settings.comic_style = true
	Settings.neon_night = not args.has("dusk")
	Settings.visor_filter = false
	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	add_child(main)
	await _wait(3)
	Settings._apply_graphics()
	Settings.apply_to_scene(main)
	var hud := main.get_node("HUD") as HUD
	hud.hangar_screen.close(true)
	hud.visible = false
	for l: Node in main.find_children("*", "CanvasLayer", true, false):
		(l as CanvasLayer).visible = false
	get_tree().paused = false
	var m := main.get_node("GV3") as MechaController
	m.invulnerable_time = 1e6
	for d: Node in get_tree().get_nodes_in_group(&"enemies"):
		d.queue_free()
	await _wait(30)
	var at := Vector3(4.0, 0.0, m.global_position.z - 20.0)
	var cam := Camera3D.new()
	cam.fov = 40.0
	main.add_child(cam)
	cam.make_current()
	for id: String in ids:
		var z := Zombie.create(load("res://data/zombies/%s.tres" % id))
		main.add_child(z)
		z.activate(at)
		z.global_position = at + (Vector3.UP * 0.9 if id == "drone" else Vector3.ZERO)   # la Avispa aparece volando
		z._scale_var = 1.0
		z._visual.scale = Vector3.ONE
		z.process_mode = Node.PROCESS_MODE_DISABLED
		z.rotation.y = 0.0
		var tris: int = 0
		for n: Node in z._visual.find_children("*", "MeshInstance3D", true, false):
			for i: int in (n as MeshInstance3D).mesh.get_surface_count():
				var arr: Array = (n as MeshInstance3D).mesh.surface_get_arrays(i)
				tris += ((arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() if arr[Mesh.ARRAY_INDEX] != null else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
		print("%s: %d superficies · %d triángulos" % [id, MeshMerge.surface_count(z._visual), tris])
		var h: float = z.data.height
		for p: Array in POSES:
			_pose(z, p[0])
			var a: float = deg_to_rad(float(p[1]))
			cam.look_at_from_position(at + Vector3(sin(a), 0.0, -cos(a)) * h * 1.75 + Vector3.UP * h * 0.62, at + Vector3.UP * h * 0.47)
			await _shot("%s_%s_%s.png" % [args[0], id, p[0]])
		if args.has("film"):
			await _film(z, cam, at, args[0] + "_" + id)
		z.queue_free()
	# La horda a la distancia de juego.
	var i: int = 0
	for id: String in ["runner", "spitter", "brute", "runner", "guard", "drone", "runner", "spitter"]:
		if not ids.has(id):
			continue
		var z := Zombie.create(load("res://data/zombies/%s.tres" % id))
		main.add_child(z)
		z.activate(at + Vector3(i * 6.0 - 21.0, 0.0, -float((i * 7) % 5) * 3.0))
		z.process_mode = Node.PROCESS_MODE_DISABLED
		z.rotation.y = PI
		z._phase = i * 1.3
		_pose(z, "carrera", false)
		i += 1
	cam.fov = 60.0
	cam.look_at_from_position(at + Vector3(4.0, 8.0, 24.0), at + Vector3.UP * 3.0)
	await _shot(args[0] + "_horda.png")
	get_tree().quit()

## Marcha, golpe y caída cuadro a cuadro (12 capturas de lado).
func _film(z: Zombie, cam: Camera3D, at: Vector3, prefix: String) -> void:
	var h: float = z.data.height
	cam.look_at_from_position(at + Vector3(-h * 2.0, h * 0.6, -h * 0.5), at + Vector3.UP * h * 0.45)
	z._set_state(Zombie.Z.CHASE)
	z.velocity = -z.global_basis.z * z.data.move_speed
	for i: int in 12:
		var n: int = 3 if i < 6 else 6
		if i == 6:
			z.velocity = Vector3.ZERO
			z._set_state(Zombie.Z.WINDUP)
		elif i == 8:
			z._set_state(Zombie.Z.RECOVER)
		elif i == 9:
			z._hit_from = z.global_position - z.global_basis.z * 20.0
			z._aim_fall()
			z._set_state(Zombie.Z.DEAD)
			z.dying = true
			n = 9
		for k: int in n:
			if z.dying:
				z._animate_death(1.0 / 60.0)
			else:
				z._state_t += 1.0 / 60.0
				z._animate(1.0 / 60.0)
		await _shot("%s_film_%02d.png" % [prefix, i])

func _pose(z: Zombie, what: String, reset: bool = true) -> void:
	if reset:
		z._phase = 0.9
	z.velocity = Vector3.ZERO
	z._set_state(Zombie.Z.CHASE)
	match what:
		"carrera":
			z.velocity = -z.global_basis.z * z.data.move_speed
		"golpe":
			z._set_state(Zombie.Z.WINDUP)
			z._state_t = z._windup_time()
		"roto":
			for p: Node3D in z._plate_nodes:
				p.visible = false
			z.plates = 0.0
			z.health = z.data.max_health * 0.3
	for k: int in 40:
		z._animate(1.0 / 60.0 if z.velocity == Vector3.ZERO else 0.004)

func _wait(n: int) -> void:
	RenderingServer.render_loop_enabled = false
	for i: int in n:
		await get_tree().process_frame
	RenderingServer.render_loop_enabled = true

func _shot(p: String) -> void:
	for i: int in 2:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(p)
