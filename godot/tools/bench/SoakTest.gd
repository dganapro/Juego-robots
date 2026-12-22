extends Node
## Prueba de resistencia: horda larga con piloto automático. Busca fugas (nodos, objetos,
## memoria), tirones y errores de script; no mide FPS (para eso está StressBench).
##   godot --headless --path godot res://tools/bench/SoakTest.tscn -- --soak=600 [--speed=4]
## Web/celular: ?soak=600 en la dirección del juego.
## Cada 30 s de juego imprime una línea "SOAK"; al final, "SOAK FIN" con la deriva.

const IN := preload("res://autoloads/InputSetup.gd")
const ACTS: Array[StringName] = [IN.MOVE_FORWARD, IN.MOVE_LEFT, IN.MOVE_RIGHT, IN.QUICK_BOOST, IN.MELEE,
	IN.FIRE_PRIMARY, IN.FIRE_SECONDARY, IN.LOCK_ON, IN.SPECIAL, IN.TRANSFORM]

var _main: Node
var _gv3: MechaController
var _dir: WaveDirector
var _t: float = 0.0
var _limit: float = 600.0
var _next: float = 0.0
var _bot_t: float = 0.0
var _last_us: int = 0
var _phys: PackedFloat32Array = []
var _worst: float = 0.0
var _rows: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 7
	seed(7)
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--soak="):
			_limit = float(a.get_slice("=", 1))
		elif a.begins_with("--speed="):
			Engine.time_scale = float(a.get_slice("=", 1))
			Engine.physics_ticks_per_second = int(60 * Engine.time_scale)
			Engine.max_physics_steps_per_frame = 32
	if OS.has_feature("web"):
		_limit = float(JavaScriptBridge.eval("Number(new URLSearchParams(location.search).get('soak')) || 600", true))
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	add_child(_main)
	await get_tree().process_frame
	await get_tree().process_frame
	_gv3 = _main.get_node("GV3") as MechaController
	_dir = _main.get_node("WaveDirector") as WaveDirector
	var hud := _main.get_node_or_null("HUD") as HUD
	if hud != null and hud.hangar_screen != null and hud.hangar_screen.is_open():
		hud.hangar_screen.close(true)
	if _dir.has_method(&"prewarm"):
		_dir.prewarm()
		while _dir.get_node_or_null("HordeWarmup") != null:
			await get_tree().process_frame
	var squad := SquadController.new()
	squad.leader = _gv3
	_main.add_child(squad)
	await squad.set_count(Settings.squad_size)
	_dir.first_delay = 0.1
	if not _dir.is_running():
		_dir.start()

func _physics_process(delta: float) -> void:
	if _gv3 == null or _dir == null or not _dir.is_running():
		return
	get_tree().paused = false
	_t += delta
	_gv3.health = _gv3.max_health
	# Costo de la física del tick completo (lo informa el motor).
	var ms: float = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	_phys.append(ms)
	_worst = maxf(_worst, ms)
	if not _dir.pending_choices(0).is_empty():
		_dir.choose_upgrade(0, _rng.randi() % 3)
	# El bot no siempre acierta: remata la oleada si se estanca.
	_bot_t -= delta
	if _bot_t <= 0.0:
		_bot_t = 0.25
		for a: StringName in ACTS:
			Input.action_release(a)
		Input.action_press(IN.FIRE_PRIMARY)
		Input.action_press(ACTS[_rng.randi() % 3])
		Input.action_press(ACTS[3 + _rng.randi() % (ACTS.size() - (3 if _rng.randf() < 0.05 else 4))])
		var alive: Array[Node3D] = EnemyRegistry.all(get_tree()).duplicate()
		if not alive.is_empty():
			var e: Node3D = alive[_rng.randi() % alive.size()]
			if e is Zombie:
				e.call(&"take_damage", 90.0, e.global_position, Vector3.UP * 3.0, true, _gv3.global_position, 2.0, 60.0)
	if _t >= _next:
		_next += 30.0
		_report()
	if _t >= _limit:
		_finish()

func _report() -> void:
	var s := _phys.duplicate()
	s.sort()
	var avg: float = 0.0
	for v: float in _phys:
		avg += v
	avg /= maxf(1.0, _phys.size())
	var r: Dictionary = {
		"t": _t, "ola": _dir.wave, "vivos": _dir.alive_count(), "bajas": _dir.kills,
		"nodos": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"huerfanos": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"objetos": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"recursos": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"mem_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"video_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		"fis_ms": avg, "fis_p99": s[int(s.size() * 0.99)] if s.size() > 0 else 0.0, "fis_max": _worst,
	}
	_rows.append(r)
	_phys.clear()
	_worst = 0.0
	print("SOAK t=%.0f ola=%d vivos=%d bajas=%d nodos=%d huerfanos=%d objetos=%d recursos=%d mem=%.1f video=%.1f fis=%.2f p99=%.2f max=%.1f" % [
		r.t, r.ola, r.vivos, r.bajas, r.nodos, r.huerfanos, r.objetos, r.recursos, r.mem_mb, r.video_mb, r.fis_ms, r.fis_p99, r.fis_max])

func _finish() -> void:
	set_physics_process(false)
	for a: StringName in ACTS:
		Input.action_release(a)
	if _rows.size() > 3:
		# Deriva entre el minuto 1 (piscinas ya creadas) y el final.
		var a: Dictionary = _rows[2]
		var b: Dictionary = _rows[-1]
		print("SOAK FIN deriva nodos=%+d objetos=%+d recursos=%+d mem=%+.1f MB" % [b.nodos - a.nodos, b.objetos - a.objetos, b.recursos - a.recursos, b.mem_mb - a.mem_mb])
	get_tree().quit()
