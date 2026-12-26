extends Node
## Auditoría de cañones: dispara cada arma de cada chasis en cada forma y mide, por boca,
##   dist = m entre la salida del disparo y la malla visible más cercana (0 = sale del arma)
##   tapa = m de malla que queda POR DELANTE de la boca, en la línea del cañón (0 = despejada)
##   desv = grados entre el eje del cañón y el disparo (0 = sale recto por el cañón)
## godot --headless --fixed-fps 60 --path godot res://tools/audit_guns.tscn
## Con pantalla y -- <prefijo> además guarda una foto por forma con las bocas marcadas.
const IDS: PackedStringArray = ["gv3", "sr5", "titan_v", "titan01", "ignis01", "kage_pyro", "m9_valkyr"]
const YAWS: Array[float] = [0.0, 45.0, 120.0]
var m: MechaController
var w: WeaponSystem
var shots: Array = []
var marks: Node3D

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	seed(7)
	var args := OS.get_cmdline_user_args()
	var pre: String = args[0] if args.size() > 0 else ""
	if pre != "":
		ArtStyle.set_style(ArtStyle.Style.CEL)
	Settings.quality = Settings.Quality.HIGH
	Settings.squad_size = 0
	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().process_frame
	await get_tree().process_frame
	var hud := main.get_node("HUD") as HUD
	if hud.hangar_screen != null and hud.hangar_screen.is_open():
		hud.hangar_screen.close(true)
	hud.visible = false
	get_tree().paused = false
	m = main.get_node("GV3") as MechaController
	w = m.get_node("WeaponSystem") as WeaponSystem
	var cam := Camera3D.new()
	cam.fov = 40
	add_child(cam)
	marks = Node3D.new()
	add_child(marks)
	Projectile.net_hook = func(sh: Node, o: Vector3, d: Vector3, _s: float, p: Dictionary) -> void:
		if sh == m:
			shots.append([o, d.normalized(), String(p.get("shape", "")), bool(p.get("heavy", false)), measure(o, d.normalized())])
	RenderingServer.render_loop_enabled = false   # requiere --fixed-fps
	for id: String in IDS:
		if args.size() > 1 and not args[1].split(",").has(id):
			continue
		m.apply_chassis(load("res://data/chassis/%s.tres" % id))
		var forms: Array = [["robot", MechaController.Mode.ROBOT], ["vehiculo", MechaController.Mode.JET]]
		if m.has_guardian():
			forms.append(["guardian", MechaController.Mode.GUARDIAN])
		for f: Array in forms:
			await stage(f[1])
			for yaw: float in YAWS:
				await run(id, f, yaw, pre, cam)
	Projectile.net_hook = Callable()
	get_tree().quit()

func stage(mode: MechaController.Mode) -> void:
	for a: String in ["fire_primary", "fire_secondary", "salvo"]:
		Input.action_release(a)
	m.max_health = 1e6
	m.health = 1e6
	m.global_position = Vector3(3, 0.3 if not (mode == MechaController.Mode.GUARDIAN or (mode == MechaController.Mode.JET and m.chassis.vehicle_flies())) else 7.0, 30)
	m.velocity = Vector3.ZERO
	m.facing_yaw = 0.0
	m.camera_rig.yaw = 0.0
	m.complete_transform(mode)
	for i: int in 40:
		await get_tree().physics_frame

func run(id: String, f: Array, yaw: float, pre: String, cam: Camera3D) -> void:
	for n: Node in get_tree().get_nodes_in_group(&"enemies"):
		n.queue_free()
	for act: String in ["fire_primary", "fire_secondary", "salvo"]:
		m.velocity = Vector3.ZERO
		m.facing_yaw = 0.0
		m.camera_rig.yaw = deg_to_rad(yaw)
		m.camera_rig.pitch = 0.0
		m.aim_hold_time = 0.0
		for i: int in 30:
			m.camera_rig.yaw = deg_to_rad(yaw)
			await get_tree().physics_frame
		w.heat = 0.0
		w.overheated = false
		w._secondary_cd = 0.0
		w._salvo_cd = 0.0
		shots.clear()
		Input.action_press(act)
		for i: int in 40:
			w.heat = 0.0
			m.camera_rig.yaw = deg_to_rad(yaw)
			m.velocity.x = 0.0
			m.velocity.z = 0.0
			await get_tree().physics_frame
		Input.action_release(act)
		var first: int = 0
		var worst := [0.0, 0.0, 0.0]
		var pts: Dictionary = {}
		for s: Array in shots:
			for k: int in 3:
				worst[k] = maxf(worst[k], (s[4] as Array)[k])
			pts[(m.global_transform.affine_inverse() * (s[0] as Vector3)).snapped(Vector3.ONE)] = true
		print("AUD %-10s %-8s %-14s mira %4d° n=%2d bocas=%d dist %.2f tapa %.2f desv %5.1f primer %.1f" % [id, f[0], act, yaw, shots.size(), pts.size(), worst[0], worst[1], worst[2],
			(shots[0][4] as Array)[2] if shots.size() > 0 else -1.0])
		if act == "fire_primary" and pre != "" and yaw < 100.0:
			await photo("%s_%s_%s_%d.png" % [pre, id, f[0], int(yaw)], cam)

func guns() -> Array:
	var out: Array = []
	for n: StringName in w._muzzles:
		var mz: Node3D = w._muzzles[n]
		if is_instance_valid(mz) and mz.is_visible_in_tree():
			out.append(mz)
	return out

## [dist, tapa, desv] de un disparo.
func measure(o: Vector3, d: Vector3) -> Array:
	var near: float = 1e9
	var axis: Vector3 = Vector3.ZERO
	var best: float = 1e9
	for mz: Node3D in guns():
		var dd: float = mz.global_position.distance_to(o)
		if dd < best:
			best = dd
			axis = w.barrel_axis(mz)
	for i: int in 16:                       # lanzadores modelados
		var tube: Array = w.launch_tube(i)
		if (tube[0] as Vector3).distance_to(o) < best:
			best = (tube[0] as Vector3).distance_to(o)
			axis = tube[1]
	var cover: float = 0.0
	for n: Node in m.visual.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree() or String(mi.name).contains("Flame") or String(mi.name) == "Core" or String(mi.name).contains("Fire") or String(mi.name).begins_with("Scarf"):
			continue
		if (mi.global_transform * mi.get_aabb()).grow(1.0).has_point(o) == false and (mi.global_transform * mi.get_aabb()).grow(0.1).intersects_segment(o, o + d * 6.0) == null:
			continue
		var inv := mi.global_transform.affine_inverse()
		var lo: Vector3 = inv * o
		var ld: Vector3 = inv.basis * d
		var faces: PackedVector3Array = mi.mesh.get_faces()
		for i: int in range(0, faces.size(), 3):
			for k: int in 3:
				near = minf(near, (mi.global_transform * faces[i + k]).distance_to(o))
			if cover < 6.0:
				var h: Variant = Geometry3D.ray_intersects_triangle(lo + ld * 0.05, ld, faces[i], faces[i + 1], faces[i + 2])
				if h != null:
					cover = maxf(cover, (mi.global_transform * (h as Vector3)).distance_to(o))
	return [near if near < 1e8 else 9.0, cover, rad_to_deg(axis.angle_to(d))]

func photo(path: String, cam: Camera3D) -> void:
	for c: Node in marks.get_children():
		c.queue_free()
	var last: Array = shots.slice(-6)
	m.process_mode = Node.PROCESS_MODE_DISABLED
	Projectile.clear_all()
	var seen: Dictionary = {}
	for mz: Node3D in guns():
		seen[mz] = w.barrel_axis(mz)
	for mz: Node3D in seen:
		_bar(mz.global_position, seen[mz], 1.6, Color(0, 1, 0.2), 0.07)       # verde: eje del cañón
	for i: int in 8:
		var tube: Array = w.launch_tube(i)
		_bar(tube[0], tube[1], 1.0, Color(1, 0.9, 0), 0.05)                    # amarillo: lanzadores
	for s: Array in last:
		_bar(s[0], s[1], 5.0, Color(1, 0, 0.8), 0.04)                          # magenta: disparo real
	for v: Array in [["a", Vector3(-9, 4.5, -12)], ["b", Vector3(14, 3.5, -2)]]:
		cam.global_position = m.global_position + (v[1] as Vector3)
		cam.look_at(m.global_position + Vector3.UP * (m.chassis.height * 0.36))
		cam.current = true
		RenderingServer.render_loop_enabled = true
		for i: int in 4:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(path.replace(".png", "_%s.png" % v[0]))
		RenderingServer.render_loop_enabled = false
	for c: Node in marks.get_children():
		c.queue_free()
	m.camera_rig.camera.current = true
	m.process_mode = Node.PROCESS_MODE_INHERIT

func _bar(at: Vector3, d: Vector3, l: float, c: Color, r: float) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(r, r, l)
	mi.mesh = b
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = c
	mat.no_depth_test = true
	mi.material_override = mat
	marks.add_child(mi)
	mi.global_transform = Transform3D(Basis.looking_at(d, Vector3.UP if absf(d.y) < 0.98 else Vector3.RIGHT), at + d * l * 0.5)
