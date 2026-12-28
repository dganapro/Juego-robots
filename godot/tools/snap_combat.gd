extends Node
## Capturas del combate (E14): xvfb-run godot --rendering-driver opengl3 --fixed-fps 60 --resolution 1280x720
## res://tools/snap_combat.tscn -- <carpeta> [misiles] [disparos] [golpes] [quemarropa] [doble] [piezas]
## 'golpes' saca los 5 ligeros de cada robot en su contacto; el resto, varias tomas de la misma acción.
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
	if args.has("misiles"):
		await _missiles()
	if args.has("doble"):
		await _dual()
	if args.has("piezas"):
		await _limbs()
	for l: Node in main.find_children("*", "CanvasLayer", true, false):
		(l as CanvasLayer).visible = false
	if args.has("disparos"):
		await _guns()
	if args.has("golpes"):
		await _swings()
	if args.has("quemarropa"):
		await _point_blank()
	get_tree().quit()

func _horde(n: int, dist: float, id: String = "runner") -> Array[Zombie]:
	var out: Array[Zombie] = []
	for i: int in n:
		var z := Zombie.create(load("res://data/zombies/%s.tres" % id))
		main.add_child(z)
		z.activate(m.global_position + Vector3((float(i) - float(n - 1) * 0.5) * 7.0, 0.0, -dist - float(i % 3) * 6.0))
		z.set_physics_process(false)
		z.health = 200.0
		out.append(z)
	return out

func _missiles() -> void:
	m.facing_yaw = 0.0
	m.camera_rig.yaw = 0.0
	m.camera_rig.pitch = 0.0
	var zs := _horde(8, 48.0)
	await _wait(20)
	Input.action_press(&"salvo")
	await _wait(55)
	await _shoot(null, "misiles_0_marcas")
	Input.action_release(&"salvo")
	for f: int in [8, 12, 12, 12, 12, 14]:
		await _wait(f)
		await _shoot(null, "misiles_%d" % [Engine.get_physics_frames() % 10000])
	for z: Zombie in zs:
		if is_instance_valid(z):
			z.queue_free()

## Fuego doble visto de lado y con el visor (carga de la habilidad a medias).
func _dual() -> void:
	for id: String in ["gv3", "titan_v", "m9_valkyr"]:
		m.apply_chassis(load("res://data/chassis/%s.tres" % id))
		await _wait(20)
		m.camera_rig.yaw = 0.0
		w.heat = 0.0
		Input.action_press(&"fire_primary")
		Input.action_press(&"fire_secondary")
		await _wait(62)
		var at: Vector3 = m.global_position
		await _shoot([at + Vector3(2.0, 9.0, -17.0), at + Vector3(0.0, 5.0, 0.0)], "doble_%s" % id)
		(m.get_node("MeleeSystem") as MeleeSystem)._set_skill(2.4)
		await _wait(3)
		await _shoot(null, "doble_%s_visor" % id)
		Input.action_release(&"fire_primary")
		Input.action_release(&"fire_secondary")
		await _wait(20)

## Brazos arrancados: en el aire y el enemigo después.
func _limbs() -> void:
	m.apply_chassis(load("res://data/chassis/gv3.tres"))
	await _wait(10)
	var at: Vector3 = m.global_position
	var zs: Array[Zombie] = []
	var i: int = 0
	for id: String in ["runner", "brute", "spitter", "guard"]:
		var z := Zombie.create(load("res://data/zombies/%s.tres" % id))
		main.add_child(z)
		z.activate(at + Vector3((float(i) - 1.5) * 9.0, 0.0, -30.0))
		z.rotation.y = PI
		z.set_physics_process(false)
		z.plates = 0.0
		if z._wall != null:
			z._wall.visible = false
		zs.append(z)
		i += 1
	await _wait(10)
	for z: Zombie in zs:
		z._hit_from = m.global_position + Vector3(20.0, 0.0, 0.0)
		z.sever_arm(1)
	for f: int in [7, 14, 60]:
		await _wait(f)
		await _shoot([at + Vector3(0.0, 9.0, -8.0), at + Vector3(0.0, 3.5, -30.0)], "piezas_%02d" % f)
	for z: Zombie in zs:
		z.queue_free()

func _guns() -> void:
	for id: String in ["gv3", "sr5", "titan_v", "kage_pyro", "m9_valkyr"]:
		m.apply_chassis(load("res://data/chassis/%s.tres" % id))
		await _wait(20)
		m.camera_rig.yaw = 0.0
		var at: Vector3 = m.global_position
		for a: Array in [[&"fire_primary", 50], [&"fire_secondary", 34]]:
			w.heat = 0.0
			w._secondary_cd = 0.0
			Input.action_press(a[0])
			await _wait(a[1])
			await _shoot([at + Vector3(11.0, 7.0, 5.0), at + Vector3(0.0, 5.0, -8.0)], "disparo_%s_%s" % [id, a[0]])
			Input.action_release(a[0])
			await _wait(30)

func _swings() -> void:
	var melee := m.get_node("MeleeSystem") as MeleeSystem
	for id: String in ["gv3", "sr5", "titan_v", "titan01", "ignis01", "kage_pyro", "m9_valkyr"]:
		m.apply_chassis(load("res://data/chassis/%s.tres" % id))
		await _wait(20)
		for i: int in melee.data.combo.size():
			m.global_position = Vector3(-80.0, 0.5, 95.0)
			m.velocity = Vector3.ZERO
			m.facing_yaw = 0.0
			await _wait(6)
			m.state_machine.transition_to(&"MeleeAttack", {"kind": &"combo", "step": i})
			var st: MeleeStep = melee.data.combo[i]
			await _wait(int((st.startup + st.active * 0.75) * 60.0))
			var at: Vector3 = m.global_position
			var h: float = m.chassis.height
			await _shoot([at + Vector3(-h * 1.7, h * 0.75, -h * 0.9), at + Vector3(0.0, h * 0.5, -h * 0.35)], "golpe_%s_%d" % [id, i + 1])
			await _wait(50)

func _point_blank() -> void:
	m.apply_chassis(load("res://data/chassis/gv3.tres"))
	m.global_position = Vector3(-80.0, 0.5, 95.0)
	m.facing_yaw = 0.0
	m.camera_rig.yaw = 0.0
	var zs := _horde(1, 9.0, "brute")
	zs[0].health = 1e6
	await _wait(20)
	Input.action_press(&"melee")
	await _wait(2)
	Input.action_release(&"melee")
	await _wait(12)
	Input.action_press(&"fire_primary")
	for i: int in 4:
		await _wait(5)
		var at: Vector3 = m.global_position
		await _shoot([at + Vector3(13.0, 7.0, -3.0), at + Vector3(0.0, 5.0, -5.0)], "quemarropa_%d" % i)
	Input.action_release(&"fire_primary")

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
