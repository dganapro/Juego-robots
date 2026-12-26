extends Node
## Mide cuánto vuelan los enemigos: altura, tiempo en el aire y distancia por golpe, y altura del salto.
##   godot --headless --path godot --fixed-fps 60 res://tools/bench/HitBench.tscn
## Golpes reales del catálogo (GV-3), aplicados como los aplica MeleeSystem.
const FAR := Vector3(-80.0, 0.0, 60.0)
var _main: Node
var _gv3: MechaController

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	seed(1)
	Settings.squad_size = 0
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	add_child(_main)
	await _wait(3)
	(_main.get_node("HUD") as HUD).hangar_screen.close(true)
	get_tree().paused = false
	(_main.get_node("WaveDirector") as Node).process_mode = Node.PROCESS_MODE_DISABLED
	_gv3 = _main.get_node("GV3") as MechaController
	_gv3.invulnerable_time = 1e6
	for d: Node in get_tree().get_nodes_in_group(&"enemies"):
		d.queue_free()
	await _wait(5)
	var m: MeleeSystem = _gv3.get_node("MeleeSystem") as MeleeSystem
	for id: String in ["runner", "spitter", "guard", "brute"]:
		for s: Array in [["Lanzador", m.data.launcher_step], ["Tajo pesado", m.data.heavy_step], ["Remate", m.data.finisher_step]]:
			await _hit(m, id, s[0], s[1])
	for h: float in [0.0, 4.0, 8.0, 15.0]:
		await _leap(h)
	get_tree().quit()

func _wait(n: int) -> void:
	for i: int in n:
		await get_tree().physics_frame

func _spawn(id: String, at: Vector3) -> Zombie:
	var z := Zombie.create(load("res://data/zombies/%s.tres" % id))
	_main.add_child(z)
	await _wait(1)
	z.activate(at)
	z.health = 1e6
	z.plates = 0.0
	return z

func _hit(m: MeleeSystem, id: String, label: String, step: MeleeStep) -> void:
	_gv3.global_position = FAR + Vector3(0.0, 0.0, 9.0)
	var z: Zombie = await _spawn(id, FAR)
	await _wait(10)
	var from: Vector3 = z.global_position
	m._apply_hit(z, step, Vector3(0.0, 0.0, -1.0))
	var top: float = 0.0
	var air: float = 0.0
	var far: float = 0.0
	for i: int in 900:
		await _wait(1)
		top = maxf(top, z.global_position.y - from.y)
		if z.global_position.y - from.y > 0.1:
			air += get_physics_process_delta_time()   # 0 mientras dura la pausa de impacto
		if z.state == Zombie.Z.AIRBORNE or z.state == Zombie.Z.STAGGER:
			far = maxf(far, from.z - z.global_position.z)
		elif i > 5:
			break
	print("[HitBench] %-8s %-12s sube %5.1f m · %.2f s en el aire · desplaza %5.1f m" % [id, label, top, air, far])
	z.queue_free()

func _leap(h: float) -> void:
	var z: Zombie = await _spawn("runner", FAR)
	var top: float = 0.0
	var jumped: bool = false
	z._leap_cd = 0.0
	for i: int in 240:
		_gv3.global_position = FAR + Vector3(0.0, h, 14.0)
		_gv3.velocity = Vector3.ZERO
		await _wait(1)
		jumped = jumped or z.state == Zombie.Z.LEAP
		top = maxf(top, z.global_position.y)
	print("[HitBench] salto con el mecha a %4.0f m: %s, sube %5.1f m" % [h, "salta" if jumped else "no salta", top])
	z.queue_free()
