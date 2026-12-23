extends Node
## Los 7 mechas avanzando y disparando en partida (la pose de juego, no la de retrato).
## xvfb-run godot --rendering-driver opengl3 --resolution 800x800 --path godot res://tools/snap_mechas.tscn -- <prefijo>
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
	var m := main.get_node("GV3") as MechaController
	var cam := Camera3D.new()
	cam.fov = 45
	add_child(cam)
	ArtStyle.attach_pixel(cam)
	for id: String in ["gv3", "sr5", "kage_pyro", "titan01", "ignis01", "titan_v", "m9_valkyr"]:
		get_tree().paused = false
		m.apply_chassis(load("res://data/chassis/%s.tres" % id))
		m.max_health = 1e6
		m.health = 1e6
		m.global_position = Vector3(3, 0.2, 18)
		m.camera_rig.yaw = PI
		Input.action_press("move_forward")
		Input.action_press("fire_primary")
		for i: int in 50:
			await get_tree().physics_frame
		var h: float = m.chassis.height
		var f: Vector3 = Vector3(m.velocity.x, 0, m.velocity.z).normalized()
		m.process_mode = Node.PROCESS_MODE_DISABLED
		cam.global_position = m.global_position + f * h * 1.35 - f.cross(Vector3.UP) * h * 0.95 + Vector3.UP * h * 0.5
		cam.look_at(m.global_position + Vector3.UP * h * 0.54)
		cam.current = true
		for i: int in 3:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s_%s.png" % [OS.get_cmdline_user_args()[0], id])
		print("SNAP ", id, " ", f)
		m.process_mode = Node.PROCESS_MODE_INHERIT
		Input.action_release("move_forward")
		Input.action_release("fire_primary")
	get_tree().quit()
