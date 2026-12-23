extends Node
## Prueba de estilo: misma escena de combate con clásico (0), pintado (1) y pintado + píxel (2).
## xvfb-run godot --rendering-driver opengl3 --resolution 1600x900 --path godot res://tools/snap_style.tscn -- <prefijo> <0|1|2>

const VIEWS: Array = [
	# nombre, posición del mecha, giro del mecha, cámara relativa, mirada relativa
	["contraluz", Vector3(-3, 0, 11), 0.0, Vector3(5.5, 3.4, -15), Vector3(-3.0, 7.2, 8)],
	["a_favor", Vector3(3, 0, 26), 180.0, Vector3(5.5, 3.8, -15), Vector3(-3.0, 6.0, 8)],
	["retrato", Vector3(-3, 0, -14), 0.0, Vector3(-8.0, 3.0, 9.5), Vector3(0.4, 4.8, 0)],
]

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	seed(20261223)
	var args := OS.get_cmdline_user_args()
	var prefix: String = args[0]
	ArtStyle.set_style(int(args[1]))
	Settings.quality = Settings.Quality.HIGH
	Settings._set_base_scale()
	Settings.squad_size = 0
	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().process_frame
	await get_tree().process_frame
	Settings.apply()
	var arena := main.find_child("Arena", true, false) as Node3D
	ArtStyle.apply_environment(arena)
	ArtStyle.add_foliage(arena)
	var hud := main.get_node("HUD") as HUD
	if hud.hangar_screen != null and hud.hangar_screen.is_open():
		hud.hangar_screen.close(true)
	get_tree().paused = false
	hud.visible = false
	for n: Node in get_tree().get_nodes_in_group(&"enemies"):
		if n is DummyEnemy:
			n.queue_free()
	var m := main.get_node("GV3") as MechaController
	m.max_health = 1e6
	m.health = 1e6
	var cam := Camera3D.new()
	cam.fov = 62
	cam.far = 900
	add_child(cam)
	var foes: Array[Zombie] = []
	for zid: String in ["runner", "runner", "runner", "spitter", "brute", "runner", "spitter", "runner"]:
		var z := Zombie.create(load("res://data/zombies/%s.tres" % zid) as ZombieData)
		main.add_child(z)
		foes.append(z)
	var spots: Array = [Vector2(-7, 13), Vector2(5, 17), Vector2(-13, 22), Vector2(10, 26), Vector2(-4, 30), Vector2(1, 23), Vector2(-18, 30), Vector2(15, 18)]
	for v: Array in VIEWS:
		var face := Basis(Vector3.UP, deg_to_rad(v[2]))
		m.global_position = v[1] + Vector3.UP * 0.2
		m.velocity = Vector3.ZERO
		var vis: Node3D = m.get("visual") as Node3D
		m.process_mode = Node.PROCESS_MODE_INHERIT
		for i: int in foes.size():
			foes[i].process_mode = Node.PROCESS_MODE_INHERIT
			foes[i].activate(v[1] + face * Vector3(spots[i].x, 0.1, spots[i].y) if v[0] != "retrato" else Vector3(60 + i * 3, 0.1, -60))
		await get_tree().create_timer(0.35).timeout
		m.process_mode = Node.PROCESS_MODE_DISABLED
		for z: Zombie in foes:
			z.process_mode = Node.PROCESS_MODE_DISABLED
		m.rotation = Vector3.ZERO
		if vis != null:
			vis.global_rotation = Vector3(0, deg_to_rad(v[2]) + PI, 0)
		ArtStyle.outline(main)
		cam.global_position = m.global_position + face * v[3]
		cam.look_at(m.global_position + face * v[4])
		cam.current = true
		ArtStyle.attach_pixel(cam)
		var o: Vector3 = m.global_position
		if v[0] != "retrato":
			FX.smoke(o + face * Vector3(13, 1, 27), 5.0)
			FX.smoke(o + face * Vector3(15, 4, 28), 4.0)
			await get_tree().create_timer(0.45).timeout
			FX.explosion(o + face * Vector3(13, 3, 26), 4.0)
			FX.smoke(o + face * Vector3(-9, 1, 14), 2.0)
			await get_tree().create_timer(0.12).timeout
			var muzzle: Vector3 = o + face * Vector3(-3.4, 3.6, 2.6)
			FX.muzzle_flash(muzzle, face.z, Color(1.0, 0.75, 0.35), true)
			for i: int in 2:
				await get_tree().process_frame
		else:
			for i: int in 7:
				await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s_%s_%s.png" % [prefix, v[0], args[1]])
		print(v[0], " DC=", int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), " mecha=", m.global_position)
	get_tree().quit()
