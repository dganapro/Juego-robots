extends Node
## Los vehículos E8 en partida, en marcha y disparando, vistos por la cámara del juego y de frente.
## xvfb-run godot --rendering-driver opengl3 --resolution 960x600 --path godot res://tools/snap_vehicles.tscn -- <prefijo>
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	ArtStyle.set_style(ArtStyle.Style.CEL)
	Settings.quality = Settings.Quality.HIGH
	Settings._set_base_scale()
	Settings.squad_size = 0
	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().process_frame
	await get_tree().process_frame
	Settings.apply()
	ArtStyle.apply_environment(main.find_child("Arena", true, false) as Node3D)
	var hud := main.get_node("HUD") as HUD
	if hud.hangar_screen != null and hud.hangar_screen.is_open():
		hud.hangar_screen.close(true)
	hud.visible = false
	for n: Node in get_tree().get_nodes_in_group(&"enemies"):
		if n is DummyEnemy:
			n.queue_free()
	var m := main.get_node("GV3") as MechaController
	var cam := Camera3D.new()
	cam.fov = 45
	add_child(cam)
	ArtStyle.attach_pixel(cam)
	for spec: String in ["titan_v", "sr5", "titan01", "ignis01", "m9_valkyr", "m9_valkyr:heli"]:
		var id: String = spec.trim_suffix(":heli")
		get_tree().paused = false
		m.apply_chassis(load("res://data/chassis/%s.tres" % id))
		m.max_health = 1e6
		m.health = 1e6
		m.global_position = Vector3(3, 0.2, 30)
		m.velocity = Vector3.ZERO
		m.facing_yaw = 0.0
		m.camera_rig.yaw = 0.0
		m.complete_transform(MechaController.Mode.GUARDIAN if spec.ends_with("heli") else MechaController.Mode.JET)
		Input.action_press("move_forward")
		Input.action_press("fire_primary")
		for i: int in 45:
			await get_tree().physics_frame
		m.camera_rig.camera.current = true
		for i: int in 3:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s_%s_a.png" % [OS.get_cmdline_user_args()[0], spec.replace(":", "_")])
		m.process_mode = Node.PROCESS_MODE_DISABLED
		if m._heli_rotor != null:
			print("ROTOR visible %s escala %s pos %s giro %.1f heli %s" % [m._heli_rotor.is_visible_in_tree(), m._heli_rotor.scale, m._heli_rotor.global_position - m.global_position, m._rotor_spin, m.is_heli_form()])
		var f := Vector3(-sin(m.facing_yaw), 0, -cos(m.facing_yaw))
		cam.global_position = m.global_position + f * 13.0 - f.cross(Vector3.UP) * 10.0 + Vector3.UP * 5.5
		cam.look_at(m.global_position + Vector3.UP * 2.4)
		cam.current = true
		for i: int in 3:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s_%s_b.png" % [OS.get_cmdline_user_args()[0], spec.replace(":", "_")])
		m.process_mode = Node.PROCESS_MODE_INHERIT
		Input.action_release("move_forward")
		Input.action_release("fire_primary")
		m.complete_transform(MechaController.Mode.ROBOT)
	get_tree().quit()
