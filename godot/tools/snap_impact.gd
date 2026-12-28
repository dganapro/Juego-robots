extends Node
## Capturas de impacto y vuelo (E16): xvfb-run godot --rendering-driver opengl3 --fixed-fps 60 --resolution 1280x720
## res://tools/snap_impact.tscn -- <carpeta> [explosion] [propulsor] [coloso] [cadena]
## Sin nada nuevo en el código sirve también para el antes/después: solo 'cadena' necesita AirChain.
var main: Node
var m: MechaController
var w: WeaponSystem
var cam: Camera3D
var dir: String

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args: PackedStringArray = OS.get_cmdline_user_args()
	dir = args[0]
	Settings.squad_size = 0
	Settings.adaptive = false
	Settings.quality_auto = false
	Settings.quality = Settings.Quality.MEDIUM
	Settings.comic_style = true
	Settings.visor_filter = false
	main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	add_child(main)
	await _wait(3)
	Settings._apply_graphics()
	Settings.apply_to_scene(main)
	(main.get_node("HUD") as HUD).hangar_screen.close(true)
	get_tree().paused = false
	(main.get_node("WaveDirector") as Node).process_mode = Node.PROCESS_MODE_DISABLED
	m = main.get_node("GV3") as MechaController
	w = m.get_node("WeaponSystem") as WeaponSystem
	m.invulnerable_time = 1e6
	for d: Node in get_tree().get_nodes_in_group(&"enemies"):
		d.queue_free()
	await _wait(20)
	RenderingServer.render_loop_enabled = false
	cam = Camera3D.new()
	cam.fov = 50.0
	main.add_child(cam)
	m.camera_rig.pitch = -0.06
	m.camera_rig.yaw = 0.0
	m.facing_yaw = 0.0
	if args.has("explosion"):
		await _boom()
	if args.has("propulsor"):
		for id: String in ["gv3", "titan01", "ignis01", "sr5", "kage_pyro"]:
			await _jets(id)
	if args.has("coloso"):
		await _boss()
	if args.has("cadena"):
		await _chain()
	get_tree().quit()

func _boom() -> void:
	var at: Vector3 = m.global_position
	await _wait(30)
	FX.explosion(at + Vector3(-4.0, 4.0, -34.0), 8.0)
	FX.explosion(at + Vector3(20.0, 3.0, -52.0), 6.0)
	for f: int in [5, 12, 30, 60, 90]:
		await _wait(f)
		await _shoot(null, "explosion_%02d" % f)
		await _shoot([at + Vector3(-22.0, 7.0, -8.0), at + Vector3(0.0, 8.0, -40.0)], "explosion_l%02d" % f)

func _jets(id: String) -> void:
	m.apply_chassis(load("res://data/chassis/%s.tres" % id))
	m.global_position = Vector3(-80.0, 0.5, 95.0)
	m.velocity = Vector3.ZERO
	m.facing_yaw = 0.0
	m.camera_rig.yaw = 0.0
	await _wait(30)
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	for f: int in [4, 5, 30]:
		await _wait(f)
		var at: Vector3 = m.global_position
		await _shoot([at + Vector3(6.0, 7.0, 13.0), at + Vector3(0.0, 4.5, 0.0)], "jet_%s_%d" % [id, f])
	await _shoot(null, "jet_%s_juego" % id)
	Input.action_release(&"move_forward")
	Input.action_press(&"move_back")
	m.aim_hold_time = 3.0
	m.camera_rig.yaw = 0.0
	for f: int in [12, 25]:
		await _wait(f)
		m.aim_hold_time = 3.0
		var at: Vector3 = m.global_position
		var fw: Vector3 = -m.global_basis.z
		await _shoot([at + fw * 13.0 + Vector3(7.0, 6.0, 0.0), at + Vector3(0.0, 4.5, 0.0)], "freno_%s_%d" % [id, f])
	Input.action_release(&"move_back")
	Input.action_release(&"sprint")
	await _wait(20)

func _boss() -> void:
	m.global_position = Vector3(-80.0, 0.5, 95.0)
	var z := Zombie.create(load("res://data/zombies/boss.tres")) as BossZombie
	main.add_child(z)
	m.global_position = Vector3(0.0, 0.5, 40.0)
	z.activate(m.global_position + Vector3(7.0, 0.0, -30.0))
	z.set_physics_process(false)
	z.rotation.y = PI
	m.camera_rig.yaw = 0.0
	m.camera_rig.pitch = 0.06
	await _wait(90)
	await _shoot(null, "coloso_0")
	z.parts[&"mace"].take_damage(5000.0, z.parts[&"mace"].global_position)
	for f: int in [6, 18, 40, 90]:
		await _wait(f)
		await _shoot(null, "coloso_%02d" % f)
		var at: Vector3 = z.global_position
		await _shoot([at + Vector3(-20.0, 7.0, 26.0), at + Vector3(0.0, 7.0, 0.0)], "coloso_l%02d" % f)
	z.queue_free()

func _chain() -> void:
	m.global_position = Vector3(-80.0, 0.5, 95.0)
	m.camera_rig.yaw = 0.0
	m.camera_rig.pitch = -0.1
	for i: int in 5:
		var z := Zombie.create(load("res://data/zombies/runner.tres"))
		main.add_child(z)
		z.activate(m.global_position + Vector3((i - 2) * 6.0, 0.0, -30.0))
		z.set_physics_process(false)
		z.health = 3000.0
	await _wait(10)
	m.global_position.y = 16.0
	m.velocity.y = 10.0
	await _wait(14)
	for a: Array in [[&"quick_boost", 20], [&"fire_secondary", 14], [&"quick_boost", 20], [&"salvo", 14]]:
		if a[0] == &"quick_boost":
			m.state_machine.transition_to(&"QuickBoost", {})
		else:
			Input.action_press(a[0])
			await _wait(6)
			Input.action_release(a[0])
		await _wait(a[1])
		await _shoot(null, "cadena_%s_%d" % [a[0], m.get(&"air_chain").count()])
	m.global_position.y = maxf(m.global_position.y, 9.0)
	await _wait(1)
	m.state_machine.transition_to(&"MeleeAttack", {"kind": &"plunge"})
	for i: int in 60:
		await _wait(1)
		if m.is_on_floor():
			break
	for f: int in [3, 10, 30]:
		await _wait(f)
		await _shoot(null, "cadena_z%d" % f)

## view null = cámara del juego con HUD.
func _shoot(view: Variant, n: String) -> void:
	get_tree().paused = true
	RenderingServer.render_loop_enabled = true
	if view == null:
		m.camera_rig.camera.make_current()
	else:
		cam.look_at_from_position(view[0], view[1])
		cam.make_current()
	for i: int in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, n])
	RenderingServer.render_loop_enabled = false
	get_tree().paused = false

func _wait(n: int) -> void:
	for i: int in n:
		await get_tree().physics_frame
