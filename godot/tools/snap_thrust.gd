extends Node
## Propulsores al correr (Shift): los 7 mechas en robot, vehículo/caza y guardián, de lado, por detrás y con la cámara del jugador.
## xvfb-run godot --rendering-driver opengl3 --resolution 900x700 res://tools/snap_thrust.tscn -- <prefijo> [chasis,…] [robot,jet,guardian] [nosprint]

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	Settings.squad_size = 0
	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	add_child(main)
	for i: int in 3:
		await get_tree().process_frame
	var hud := main.get_node("HUD") as HUD
	if hud.hangar_screen != null and hud.hangar_screen.is_open():
		hud.hangar_screen.close(true)
	get_tree().paused = false
	hud.visible = false
	ArtStyle.set_style(ArtStyle.Style.CEL)
	var m := main.get_node("GV3") as MechaController
	var cam := Camera3D.new()
	cam.fov = 45
	add_child(cam)
	cam.current = true
	var ids: PackedStringArray = (args[1] if args.size() > 1 else "gv3,sr5,kage_pyro,titan01,ignis01,titan_v,m9_valkyr").split(",")
	var forms: PackedStringArray = (args[2] if args.size() > 2 else "robot,jet,guardian").split(",")
	for id: String in ids:
		for form: String in forms:
			m.apply_chassis(load("res://data/chassis/%s.tres" % id) as ChassisData)
			m.max_health = 1e6
			m.health = 1e6
			m.collision_mask &= ~CollisionLayers.ENEMIES
			if form == "guardian" and not m.chassis.guardian_mode or form == "jet" and not m.chassis.can_transform:
				continue
			m.global_position = Vector3(-80, 0.1, 95)
			m.velocity = Vector3.ZERO
			m.camera_rig.yaw = 0.0
			m.facing_yaw = 0.0
			m.complete_transform({"robot": MechaController.Mode.ROBOT, "jet": MechaController.Mode.JET, "guardian": MechaController.Mode.GUARDIAN}[form])
			m.state_machine.transition_to(&"Idle" if form == "robot" else (&"FlightMode" if m.is_flying_form() else &"VehicleMode"))
			if m.is_flying_form():
				m.global_position.y = 7.0
			m.camera_rig.camera.current = true
			await _run(20)
			Input.action_press(&"move_forward")
			if not args.has("nosprint"):
				Input.action_press(&"sprint")
			await _run(75)
			print("THRUST %s %s %.1f m/s" % [id, form, m.horizontal_speed()])
			for f: Node3D in m.flame_nodes() + m._foot_jets:
				if f.is_visible_in_tree():
					print("THRUST   llama %s largo %.2f · burn %.2f · empuje %.2f" % [f.get_parent().name, (f.get_node("Core") as Node3D).global_basis.y.length(), m.afterburn(), m.thrust_level()])
			get_tree().paused = true
			var h: float = m.chassis.height
			var c: Vector3 = m.get_global_transform_interpolated().origin + Vector3.UP * h * (0.42 if form == "robot" else 0.3)
			cam.current = true
			for v: Array in [["lado", Vector3(-1.5, 0.2, 0.9)], ["atras", Vector3(0.3, 0.3, 1.25)]]:
				cam.global_position = c + (v[1] as Vector3) * h
				cam.look_at(c + Vector3(0, 0, h * 0.05))
				for i: int in 3:
					await get_tree().process_frame
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("%s_%s_%s_%s.png" % [args[0], id, form, v[0]])
			# Lo que ve el jugador: su cámara, con las líneas de viento.
			m.camera_rig.camera.current = true
			for i: int in 3:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s_%s_%s_juego.png" % [args[0], id, form])
			get_tree().paused = false
			Input.action_release(&"move_forward")
			Input.action_release(&"sprint")
	get_tree().quit()

func _run(n: int) -> void:
	for i: int in n:
		await get_tree().physics_frame
