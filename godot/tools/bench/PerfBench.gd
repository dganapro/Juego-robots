extends Node
## Costo real por cuadro con la horda llena y escuadra: CPU, llamadas de dibujo y tirones.
## Determinista: mismo piloto y misma oleada, así que sirve para comparar antes y después.
##   godot --headless --fixed-fps 60 --path godot res://tools/bench/PerfBench.tscn -- [--frames=1500] [--wave=11]
##   Con imagen: quitar --headless y agregar --rendering-method gl_compatibility (--shot=<png> guarda el último cuadro).
##   --quality=low|medium|high|ultra · --phone aplica el perfil de celular · --static sin horda ni piloto.
## Web: ?perf=1 (&quality=…&frames=…).

const IN := preload("res://autoloads/InputSetup.gd")
const ACTS: Array[StringName] = [IN.MOVE_FORWARD, IN.MOVE_LEFT, IN.MOVE_RIGHT, IN.QUICK_BOOST, IN.MELEE,
	IN.FIRE_PRIMARY, IN.FIRE_SECONDARY, IN.LOCK_ON, IN.SPECIAL]
const WARM: int = 240

var _main: Node
var _gv3: MechaController
var _dir: WaveDirector
var _rng := RandomNumberGenerator.new()
var _frames: int = 1500
var _wave: int = 11
var _shot: String = ""
var _static: bool = false
var _hitch: float = 0.0
var _n: int = 0
var _last: int = 0
var _ms: PackedFloat32Array = []
var _cpu: PackedFloat32Array = []
var _dc: PackedInt32Array = []
var _pr: PackedInt32Array = []
var _alive: PackedInt32Array = []
var _ready_ok: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	seed(11)
	_rng.seed = 11
	RigMesh.enabled = true   # también sin pantalla: se mide lo que corre en la partida
	var q: String = _arg("quality")
	if _arg("phone") != "":
		Settings.force_web_profile = true
		Settings.force_phone_profile = true
	if q != "":
		Settings.quality = {"low": 0, "medium": 1, "high": 2, "ultra": 3}.get(q, 1)
		Settings._set_base_scale()
	if _arg("frames") != "":
		_frames = int(_arg("frames"))
	if _arg("wave") != "":
		_wave = int(_arg("wave"))
	_shot = _arg("shot")
	_static = _arg("static") != ""
	_hitch = float(_arg("hitch"))
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	add_child(_main)
	await get_tree().process_frame
	await get_tree().process_frame
	Settings.apply()
	Settings.apply_to_scene(_main)
	_gv3 = _main.get_node("GV3") as MechaController
	_dir = _main.get_node("WaveDirector") as WaveDirector
	var hud := _main.get_node_or_null("HUD") as HUD
	if not _static:
		var squad := SquadController.new()
		squad.leader = _gv3
		_main.add_child(squad)
		await squad.set_count(1 if Settings.is_phone() else 2)
	_dir.prewarm()
	while _dir.get_node_or_null("HordeWarmup") != null:
		await get_tree().process_frame
	if hud != null and hud.hangar_screen != null and hud.hangar_screen.is_open():
		hud.hangar_screen.close(true)
	if not _static:
		_dir.first_delay = 0.1
		_dir.start()
		_dir.wave = _wave - 1
	_ready_ok = true

static func _arg(k: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a == "--" + k:
			return "1"
		if a.begins_with("--%s=" % k):
			return a.get_slice("=", 1)
	if OS.has_feature("web"):
		return str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('%s') || ''" % k, true))
	return ""

func _physics_process(_d: float) -> void:
	if not _ready_ok or _static:
		return
	get_tree().paused = false
	_gv3.health = _gv3.max_health
	for a: Node in get_tree().get_nodes_in_group(&"allies"):
		if a is MechaController:
			(a as MechaController).health = (a as MechaController).max_health
	if _dir.phase == WaveDirector.Phase.CLEARING or _dir.phase == WaveDirector.Phase.SPAWNING:
		_dir._budget = 400   # la horda se repone: siempre en su tope
		_dir.phase = WaveDirector.Phase.SPAWNING
	if _n % 15 == 0:
		for a: StringName in ACTS:
			Input.action_release(a)
		Input.action_press(IN.FIRE_PRIMARY)
		Input.action_press(ACTS[_rng.randi() % 3])
		Input.action_press(ACTS[3 + _rng.randi() % (ACTS.size() - 3)])

func _process(_d: float) -> void:
	if not _ready_ok:
		return
	var now: int = Time.get_ticks_usec()
	_n += 1
	if _n > WARM:
		_ms.append((now - _last) / 1000.0)
		if _ms[-1] > maxf(_hitch, 1.0) and _hitch > 0.0:   # --hitch=<ms>: qué estaba pasando en cada tirón
			print("TIRÓN cuadro %d · %.0f ms · oleada %d · vivos %d · bajas %d · forma %s" % [_n, _ms[-1], _dir.wave, _dir.alive_count(), _dir.kills, _gv3.mode])
		_dc.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		_pr.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
		_alive.append(_dir.alive_count())
	_last = now
	if _n >= WARM + _frames:
		_ready_ok = false
		_finish()

func _finish() -> void:
	for a: StringName in ACTS:
		Input.action_release(a)
	var s := _ms.duplicate()
	s.sort()
	var slow: int = 0
	for v: float in _ms:
		slow += int(v > 16.7)
	var avg := func(a: Variant) -> float:
		var t: float = 0.0
		for v: Variant in a:
			t += float(v)
		return t / maxf(1.0, a.size())
	print("PERF %s · cuadro ms medio %.2f p50 %.2f p95 %.2f p99 %.2f máx %.1f · > 16,7 ms: %d de %d · DC %.0f · prim %.0f k · vivos %.1f · nodos %d · mem %.0f MB · video %.0f MB" % [
		Settings.profile().name, avg.call(_ms), s[s.size() / 2], s[int(s.size() * 0.95)], s[int(s.size() * 0.99)], s[-1], slow, _ms.size(),
		avg.call(_dc), avg.call(_pr) / 1000.0, avg.call(_alive), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	if _shot != "":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_shot)
	if _arg("census") != "":
		await _census()
	if not OS.has_feature("web"):
		get_tree().quit()

## De dónde salen las llamadas de dibujo: se oculta cada grupo y se mira cuánto baja.
func _census() -> void:
	_gv3.get_tree().paused = true
	var sun := _main.find_child("Sun", true, false) as DirectionalLight3D
	var dc := func() -> Vector2:
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		return Vector2(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0)
	var all: Vector2 = await dc.call()
	print("CENSO total ", all)
	var groups: Dictionary = {"zombis": EnemyRegistry.all(get_tree()).duplicate(), "jugador": [_gv3], "aliados": get_tree().get_nodes_in_group(&"allies"),
		"arena": [_main.get_node("Arena")]}
	for c: Node in _main.get_children():
		if (c is Node3D or c is CanvasLayer) and not c in [_gv3, _dir, _main.get_node("Arena")]:
			groups[String(c.name)] = [c]
	for k: String in groups:
		var was: Array = []
		for n: Node in groups[k]:
			was.append(n.get("visible"))
			n.set("visible", false)
		print("CENSO %s %s" % [k, all - (await dc.call() as Vector2)])
		for i: int in was.size():
			(groups[k][i] as Node).set("visible", was[i])
	for deep: Node in [_main.get_node("Enemies"), _main.get_node("HUD")]:
		for n: Node in deep.find_children("*", "", true, false):
			if (n is MeshInstance3D or n is MultiMeshInstance3D or n is Control) and n.get("visible") and (not n is Control or n.get_child_count() == 0 or n.get_script() != null):
				n.set("visible", false)
				var d: Vector2 = all - (await dc.call() as Vector2)
				n.set("visible", true)
				if d.x >= 3.0:
					print("CENSO   %s %s" % [deep.get_path_to(n), d])
	var sh: bool = sun.shadow_enabled
	sun.shadow_enabled = false
	print("CENSO sombras %s (%s)" % [all - (await dc.call() as Vector2), sh])
