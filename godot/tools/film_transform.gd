extends Node
## E7 · Graba en video CON SONIDO las transformaciones, dentro de la arena real:
## godot --path . --write-movie /tmp/t.avi --fixed-fps 30 --resolution 960x540 res://tools/film_transform.tscn
const IN := preload("res://autoloads/InputSetup.gd")

func _ready() -> void:
	_run.call_deferred()

func _wait(s: float) -> void:
	for i: int in int(s * Engine.physics_ticks_per_second):
		await get_tree().physics_frame

func _tap(a: StringName) -> void:
	Input.action_press(a)
	await _wait(0.04)
	Input.action_release(a)

func _run() -> void:
	seed(5)
	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	add_child(main)
	await _wait(0.2)
	var m := main.get_node("GV3") as MechaController
	for e: Node in main.get_node("Enemies").get_children():
		e.process_mode = Node.PROCESS_MODE_DISABLED
		(e as Node3D).global_position.y -= 500.0
	for w: Node in main.find_children("*", "WaveDirector", true, false):
		w.process_mode = Node.PROCESS_MODE_DISABLED
	for c: Node in main.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	get_tree().paused = false
	var cam := Camera3D.new()
	cam.fov = 48.0
	add_child(cam)
	for id: String in ["gv3", "kage_pyro", "sr5", "titan_v", "m9_valkyr"]:
		m.apply_chassis(load("res://data/chassis/%s.tres" % id))
		m.global_position = Vector3(-80.0, 0.1, 95.0)
		m.velocity = Vector3.ZERO
		m.energy = m.max_energy
		m.camera_rig.yaw = 0.0
		m.facing_yaw = 0.0
		cam.make_current()
		var follow := func() -> void:
			var p: Vector3 = m.global_position
			cam.look_at_from_position(p + Vector3(-15.0, 7.0, -14.0), p + Vector3(0.0, 3.6, 0.0))
		get_tree().process_frame.connect(follow)
		await _wait(0.7)
		await _tap(IN.GUARDIAN if id == "m9_valkyr" else IN.TRANSFORM)
		await _wait(2.0)
		await _tap(IN.TRANSFORM)
		await _wait(1.6)
		if id == "gv3":
			await _tap(IN.GUARDIAN)
			await _wait(1.8)
			await _tap(IN.TRANSFORM)
			await _wait(1.6)
		Input.action_press(IN.MOVE_FORWARD)
		await _wait(1.2)
		Input.action_release(IN.MOVE_FORWARD)
		await _wait(0.3)
		get_tree().process_frame.disconnect(follow)
	get_tree().quit()
