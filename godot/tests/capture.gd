extends Node
## Capturas para revisión visual (no forma parte del juego exportado).
##   xvfb-run godot --path . --rendering-driver opengl3 res://tests/Capture.tscn
## Guarda PNG en user://shots/ (y los copia a OUT_DIR si existe).

const OUT_DIR: String = "/home/claude/shots_v3/"
var main: Node

func _ready() -> void:
	_run.call_deferred()

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	img.save_png(OUT_DIR + name + ".png")
	var gv3 := main.get_node("GV3") as Node3D
	print("[capture] ", name, " gv3=", gv3.global_position, " cam=", get_viewport().get_camera_3d().global_position, " state=", (gv3 as MechaController).state_machine.current_name())

func _frames(n: int) -> void:
	for i: int in n:
		await get_tree().physics_frame

func _run() -> void:
	main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	add_child(main)
	await _frames(20)
	var hud := main.get_node("HUD") as HUD
	var gv3 := main.get_node("GV3") as MechaController
	if hud.is_picker_open():
		hud.pick(0)
	await _frames(10)
	var director := main.get_node("WaveDirector") as WaveDirector
	director.phase = WaveDirector.Phase.IDLE
	for z: Node in get_tree().get_nodes_in_group(&"enemies"):
		if z is Zombie:
			(z as Zombie).deactivate()
	for e: Node in main.get_node("Enemies").get_children():
		(e as Node3D).process_mode = Node.PROCESS_MODE_DISABLED
		(e as Node3D).global_position += Vector3(0, -500, 0)
	# 1) Vista de la ciudad desde el punto de inicio
	gv3.camera_rig.yaw = deg_to_rad(10.0)
	gv3.camera_rig.pitch = deg_to_rad(-4.0)
	await _frames(40)
	await _shot("01_ciudad")
	# 2) Horda con los tres tipos de zombi delante
	var ids: Array[String] = ["runner", "runner", "runner", "brute", "spitter", "runner", "spitter", "runner"]
	for i: int in ids.size():
		var z := Zombie.create(load("res://data/zombies/%s.tres" % ids[i]))
		main.add_child(z)
		await _frames(1)
		z.activate(gv3.global_position + Vector3(-16.0 + i * 4.5, 0.0, -26.0 - (i % 3) * 7.0))
		z.process_mode = Node.PROCESS_MODE_DISABLED
		z.rotation.y = 0.0
	await _frames(30)
	await _shot("02_horda")
	# 3) Golpe pesado cargado (anillo de carga en el HUD)
	Input.action_press(InputSetup.HEAVY)
	await _frames(62)
	await _shot("03_carga")
	Input.action_release(InputSetup.HEAVY)
	await _frames(9)
	await _shot("04_corte_cargado")
	await _frames(60)
	# 4) Piezas equipadas (accesorios visuales) + Full Burst
	var build := gv3.get_node("Build") as BuildManager
	for id: String in ["pack_wings", "arms_shield", "head_commander", "torso_reactor"]:
		build.offer(load("res://data/parts/%s.tres" % id))
	for z: Node in get_tree().get_nodes_in_group(&"enemies"):
		z.process_mode = Node.PROCESS_MODE_INHERIT
	gv3.burst = gv3.burst_max
	gv3.camera_rig.yaw = deg_to_rad(160.0)
	GameFeelManager.report_break(gv3.global_position + Vector3(0, 3, -20), true)
	GameFeelManager.report_break(gv3.global_position + Vector3(4, 3, -24), false)
	GameFeelManager.report_break(gv3.global_position + Vector3(-4, 3, -22), false)
	await _frames(30)
	await _shot("05_piezas")
	gv3.camera_rig.yaw = 0.0
	Input.action_press(InputSetup.BURST)
	await _frames(3)
	Input.action_release(InputSetup.BURST)
	await _frames(80)
	await _shot("06_full_burst")
	await _frames(120)
	# 5) Forma vehículo de cada chasis
	for id: String in ["gv3", "sr5", "titan_v", "titan01", "ignis01"]:
		for z: Node in get_tree().get_nodes_in_group(&"enemies"):
			if z is Zombie:
				(z as Zombie).deactivate()
		gv3.global_position = Vector3(0, 0, 60)
		gv3.velocity = Vector3.ZERO
		gv3.apply_chassis(load("res://data/chassis/%s.tres" % id))
		gv3.state_machine.transition_to(&"Idle")
		await _frames(10)
		gv3.camera_rig.yaw = deg_to_rad(150.0)
		gv3.camera_rig.pitch = deg_to_rad(-12.0)
		await _frames(20)
		await _shot("07_robot_%s" % id)
		Input.action_press(InputSetup.TRANSFORM)
		await _frames(3)
		Input.action_release(InputSetup.TRANSFORM)
		await _frames(45)
		Input.action_press(InputSetup.MOVE_FORWARD)
		Input.action_press(InputSetup.MOVE_LEFT)
		await _frames(50)
		await _shot("08_vehiculo_%s" % id)
		Input.action_release(InputSetup.MOVE_FORWARD)
		Input.action_release(InputSetup.MOVE_LEFT)
	# 6) Menú de pausa: principal, ajustes y build
	var pm := main.get_node("PauseMenu") as PauseMenu
	pm.open()
	await RenderingServer.frame_post_draw
	await _shot("09_pausa")
	pm._show_page("settings")
	await RenderingServer.frame_post_draw
	await _shot("10_ajustes")
	pm._show_page("build")
	await RenderingServer.frame_post_draw
	await _shot("11_build")
	pm.close()
	get_tree().quit()
