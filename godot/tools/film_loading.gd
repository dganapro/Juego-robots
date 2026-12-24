extends Node
## Tomas para la pantalla de carga web (tools/web/make_loading_media.sh las convierte en imágenes y video).
## xvfb-run godot --rendering-driver opengl3 --path . --write-movie /tmp/x/f.png --fixed-fps 30 --resolution 1600x900 res://tools/film_loading.tscn -- <toma>
## Tomas: desliza, transforma, firelord, titan, m9, coloso, horda

## El sol viene de atrás a la izquierda (−X, +Z): las tomas de frente miran al mecha con giro PI y las de espalda con giro 0.
## chasis, cuadros que se graban, cuadros previos, acciones, inicio, giro, cámara y punto de mira (locales: −Z = delante), fov
const SHOTS: Dictionary = {
	"desliza": ["gv3", 66, 30, ["move_forward", "sprint"], Vector3(72, 0.1, -22), PI, Vector3(8, 2.4, -11), Vector3(0.5, 4.2, 0), 52.0],
	"transforma": ["gv3", 85, 25, ["move_forward", "sprint"], Vector3(72, 0.1, -22), PI, Vector3(13, 5.0, -13), Vector3(0, 4.0, 0), 50.0],
	"firelord": ["kage_pyro", 90, 14, [], Vector3(3, 0.1, 4), PI, Vector3(10.5, 3.0, -7.5), Vector3(-1.0, 4.0, -2.5), 58.0],
	"titan": ["titan01", 75, 20, ["move_forward", "fire_primary"], Vector3(72, 0.1, -18), PI, Vector3(7, 2.0, -13), Vector3(-0.5, 5.4, 0), 55.0],
	"m9": ["m9_valkyr", 80, 14, ["fire_primary"], Vector3(3, 0.1, 4), PI, Vector3(8.0, 2.6, -11.5), Vector3(-2.0, 4.6, -1), 56.0],
	"coloso": ["gv3", 76, 24, [], Vector3(-1, 0.1, 18), 0.0, Vector3(4.5, 2.2, 11), Vector3(2.2, 7.8, -14), 62.0],
	"horda": ["gv3", 50, 10, [], Vector3(3, 0.1, 36), 0.0, Vector3(0, 6.5, -3), Vector3(0, 2.0, -24), 50.0],
}

var _face: Basis
var _m: MechaController
var _cam: Camera3D
var _off: Vector3
var _look: Vector3
var _t: float = 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000
	seed(20261224)
	var id: String = OS.get_cmdline_user_args()[0]
	var s: Array = SHOTS[id]
	ArtStyle.set_style(ArtStyle.Style.CEL)
	Settings.quality = Settings.Quality.HIGH
	Settings._set_base_scale()
	Settings.squad_size = 0
	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	add_child(main)
	for i: int in 3:
		await get_tree().process_frame
	Settings.apply()
	get_viewport().scaling_3d_scale = 1.0
	var arena := main.find_child("Arena", true, false) as Node3D
	ArtStyle.apply_environment(arena)
	ArtStyle.add_foliage(arena)
	var hud := main.get_node("HUD") as HUD
	if hud.hangar_screen != null and hud.hangar_screen.is_open():
		hud.hangar_screen.close(true)
	get_tree().paused = false
	for c: Node in main.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	for w: Node in main.find_children("*", "WaveDirector", true, false):
		w.process_mode = Node.PROCESS_MODE_DISABLED
	for n: Node in get_tree().get_nodes_in_group(&"enemies"):
		if n is DummyEnemy:
			n.queue_free()
	_m = main.get_node("GV3") as MechaController
	_m.apply_chassis(load("res://data/chassis/%s.tres" % s[0]) as ChassisData)
	_m.max_health = 1e6
	_m.health = 1e6
	_m.global_position = s[4]
	_face = Basis(Vector3.UP, s[5])
	_m.velocity = Vector3.ZERO
	_m.camera_rig.yaw = s[5]
	_m.facing_yaw = s[5]
	_off = s[6]
	_look = s[7]
	_cam = Camera3D.new()
	_cam.fov = s[8]
	_cam.far = 900
	add_child(_cam)
	_cam.make_current()
	ArtStyle.attach_pixel(_cam)
	_spawn(id, main, s[4])
	ArtStyle.outline(main)
	for a: String in s[3]:
		Input.action_press(a)
	await _frames(s[2])
	print("CORTE ", Engine.get_frames_drawn())
	match id:
		"transforma":
			await _frames(18)
			await _tap(&"transform")
			await _frames(16)
			Input.action_press(&"jump_ascend")
			await _frames(s[1] - 36)
		"firelord":
			for i: int in 9:
				await _tap(&"melee")
				await _frames(8)
		"coloso", "titan", "m9":
			for i: int in int(s[1] / 25):
				await _frames(23)
				await _tap(&"fire_secondary")
		_:
			await _frames(s[1])
	print("FIN ", Engine.get_frames_drawn())
	get_tree().quit()

func _spawn(id: String, main: Node, origin: Vector3) -> void:
	# cantidad, distancia del primero, separación, x mínima y máxima (locales)
	var plan: Array = {"firelord": [10, 9.0, 1.2, -8.0, 1.0], "m9": [14, 13.0, 1.6, -11.0, -2.0],
		"horda": [30, 34.0, 0.9, -13.0, 13.0], "coloso": [6, 22.0, 1.5, 12.0, 20.0]}.get(id, [])
	if plan.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i: int in plan[0]:
		var kind: String = "spitter" if i % 5 == 3 else "runner"
		var z := Zombie.create(load("res://data/zombies/%s.tres" % kind) as ZombieData)
		main.add_child(z)
		z.activate(origin + _face * Vector3(rng.randf_range(plan[3], plan[4]), 0.1, -plan[1] - i * plan[2]))
	if id == "coloso":
		var b := Zombie.create(load("res://data/zombies/boss.tres") as ZombieData)
		main.add_child(b)
		b.activate(origin + _face * Vector3(8, 0.1, -17))

func _process(delta: float) -> void:
	if _cam == null or not is_instance_valid(_m):
		return
	_t += delta
	var p := _m.global_position
	# Deriva lenta: la toma nunca queda quieta.
	var o := _off.rotated(Vector3.UP, sin(_t * 0.35) * 0.12)
	_cam.look_at_from_position(p + _face * o, p + _face * _look)

func _tap(a: StringName) -> void:
	Input.action_press(a)
	await _frames(2)
	Input.action_release(a)

func _frames(n: int) -> void:
	for i: int in n:
		await get_tree().process_frame
