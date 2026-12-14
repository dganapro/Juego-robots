extends Node
## Escena de estrés reproducible: horda + armas + efectos con un piloto automático
## determinista. Mide FPS, tiempo de frame (media, p95, p99), 1 % bajo, llamadas de
## dibujo, primitivas, objetos y memoria. Los números válidos son los de TU hardware.
##
## Cómo correrla:
##   · Editor: abrir tools/bench/StressBench.tscn → F6.
##   · Línea de comandos: godot --path godot res://tools/bench/StressBench.tscn -- --quality=high (low|medium|high|ultra)
##   · Web/celular: abrir la página con ?bench=1 (opcional &quality=low|medium|high|ultra).
## Resultado: en pantalla (captura en el celular), en la consola y en
## user://bench/stressbench.csv (en Windows: %APPDATA%/Godot/app_userdata/<proyecto>/bench).

const WARMUP_S: float = 4.0
const MEASURE_S: float = 20.0
const CSV_PATH: String = "user://bench/stressbench.csv"
const IN := preload("res://autoloads/InputSetup.gd")

var _main: Node
var _gv3: MechaController
var _label: Label
var _t: float = 0.0
var _measuring: bool = false
var _done: bool = false
var _frame_ms: PackedFloat32Array = []
var _draw: PackedInt32Array = []
var _prims: PackedInt32Array = []
var _objs: PackedInt32Array = []
var _alive: PackedInt32Array = []
var _rng := RandomNumberGenerator.new()
var _bot_t: float = 0.0
var _quality_name: String = ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 20261212
	seed(20261212)
	var q: String = _arg_quality()
	if q != "":
		Settings.quality = {"low": Settings.Quality.LOW, "medium": Settings.Quality.MEDIUM, "high": Settings.Quality.HIGH,
			"ultra": Settings.Quality.ULTRA}.get(q, Settings.quality)
		Settings._set_base_scale()  # cada perfil se mide con su escala 3D base
	_quality_name = String(Settings.PROFILES[int(Settings.quality)].name)
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	add_child(_main)
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(24, 24)
	_label.add_theme_font_size_override(&"font_size", 22)
	_label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_label.add_theme_constant_override(&"outline_size", 6)
	layer.add_child(_label)
	await get_tree().process_frame
	await get_tree().process_frame
	Settings.apply()  # aplica el perfil al sol/entorno de la arena recién cargada
	_gv3 = _main.get_node("GV3") as MechaController
	_gv3.max_health = 999999.0
	_gv3.health = 999999.0
	var hud := _main.get_node_or_null("HUD") as HUD
	if hud != null and hud.hangar_screen != null and hud.hangar_screen.is_open():
		hud.hangar_screen.close(true)
	get_tree().paused = false
	var d := _main.get_node("WaveDirector") as WaveDirector
	d.first_delay = 0.1
	if not d.is_running():
		d.start()

static func _arg_quality() -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--quality="):
			return a.get_slice("=", 1)
	if OS.has_feature("web"):
		var s: Variant = JavaScriptBridge.eval("new URLSearchParams(location.search).get('quality') || ''", true)
		return str(s) if s != null else ""
	return ""

func _process(delta: float) -> void:
	if _done or _gv3 == null:
		return
	get_tree().paused = false
	_t += delta
	_drive_bot(delta)
	var d := _main.get_node("WaveDirector") as WaveDirector
	if _t >= WARMUP_S and not _measuring:
		_measuring = true
	if _measuring:
		_frame_ms.append(delta * 1000.0)
		_draw.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		_prims.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
		_objs.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)))
		_alive.append(d.alive_count())
	var left: float = maxf(0.0, WARMUP_S + MEASURE_S - _t)
	_label.text = "STRESSBENCH · perfil %s · %s\n%s %.0f s · FPS %.0f · zombis %d" % [
		_quality_name, _platform(), "Midiendo" if _measuring else "Calentando", left, Engine.get_frames_per_second(), d.alive_count()]
	if _t >= WARMUP_S + MEASURE_S:
		_finish()

## Piloto automático determinista: se mueve en círculos, dispara, salva, boost,
## cuerpo a cuerpo y especial; mantiene la horda y los efectos activos todo el rato.
func _drive_bot(delta: float) -> void:
	_bot_t -= delta
	if _bot_t > 0.0:
		return
	_bot_t = 0.25
	var acts: Array[StringName] = [IN.MOVE_FORWARD, IN.MOVE_LEFT, IN.MOVE_RIGHT, IN.QUICK_BOOST, IN.MELEE,
		IN.FIRE_PRIMARY, IN.FIRE_SECONDARY, IN.LOCK_ON, IN.SPECIAL]
	for a: StringName in acts:
		Input.action_release(a)
	Input.action_press(IN.FIRE_PRIMARY)
	Input.action_press(acts[_rng.randi() % 3])
	var extra: StringName = acts[3 + _rng.randi() % (acts.size() - 3)]
	Input.action_press(extra)

static func _platform() -> String:
	if OS.has_feature("web"):
		return "Web móvil" if OS.has_feature("web_android") or OS.has_feature("web_ios") else "Web"
	return "%s · %s" % [OS.get_name(), RenderingServer.get_video_adapter_name()]

static func _pct(sorted: PackedFloat32Array, p: float) -> float:
	if sorted.is_empty():
		return 0.0
	return sorted[clampi(int(ceil(p * sorted.size())) - 1, 0, sorted.size() - 1)]

static func _avg_i(a: PackedInt32Array) -> float:
	var s: int = 0
	for v: int in a:
		s += v
	return float(s) / maxf(1.0, float(a.size()))

static func _max_i(a: PackedInt32Array) -> int:
	var m: int = 0
	for v: int in a:
		m = maxi(m, v)
	return m

## Resumen como diccionario (lo usan la pantalla, el CSV y las pruebas).
static func summarize(frame_ms: PackedFloat32Array, draw: PackedInt32Array, prims: PackedInt32Array, objs: PackedInt32Array) -> Dictionary:
	var sorted := frame_ms.duplicate()
	sorted.sort()
	var total: float = 0.0
	for v: float in frame_ms:
		total += v
	var avg_ms: float = total / maxf(1.0, float(frame_ms.size()))
	# 1 % bajo = FPS medio del 1 % de frames más lentos.
	var n1: int = maxi(1, int(frame_ms.size() * 0.01))
	var slow: float = 0.0
	for i: int in n1:
		slow += sorted[sorted.size() - 1 - i] if sorted.size() > 0 else 0.0
	return {
		"frames": frame_ms.size(),
		"fps_avg": 1000.0 / maxf(0.001, avg_ms),
		"fps_1low": 1000.0 / maxf(0.001, slow / float(n1)),
		"ms_avg": avg_ms, "ms_p95": _pct(sorted, 0.95), "ms_p99": _pct(sorted, 0.99),
		"draw_avg": _avg_i(draw), "draw_max": _max_i(draw),
		"prims_avg": _avg_i(prims), "objs_avg": _avg_i(objs),
	}

func _finish() -> void:
	_done = true
	for a: StringName in [IN.MOVE_FORWARD, IN.MOVE_LEFT, IN.MOVE_RIGHT, IN.QUICK_BOOST, IN.MELEE, IN.FIRE_PRIMARY, IN.FIRE_SECONDARY, IN.LOCK_ON, IN.SPECIAL]:
		Input.action_release(a)
	var r: Dictionary = summarize(_frame_ms, _draw, _prims, _objs)
	var mem_mb: float = Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	var vmem_mb: float = Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
	var vp: Viewport = get_viewport()
	var res: Vector2i = vp.get_visible_rect().size
	var text: String = ("STRESSBENCH · %s · perfil %s · %dx%d · escala 3D %.2f\n" +
		"FPS medio %.1f · 1%% bajo %.1f\nFrame ms: medio %.2f · p95 %.2f · p99 %.2f\n" +
		"Draw calls: media %.0f · máx %d · primitivas %.0f · objetos %.0f\n" +
		"Memoria: %.0f MB · video %.0f MB · zombis medios %.1f · frames %d") % [
		_platform(), _quality_name, res.x, res.y, Settings.render_scale,
		r.fps_avg, r.fps_1low, r.ms_avg, r.ms_p95, r.ms_p99, r.draw_avg, r.draw_max, r.prims_avg, r.objs_avg,
		mem_mb, vmem_mb, _avg_i(_alive), r.frames]
	_label.text = text
	print(text)
	DirAccess.make_dir_recursive_absolute("user://bench")
	var new_file: bool = not FileAccess.file_exists(CSV_PATH)
	var f := FileAccess.open(CSV_PATH, FileAccess.READ_WRITE if not new_file else FileAccess.WRITE)
	if f != null:
		f.seek_end()
		if new_file:
			f.store_line("fecha,plataforma,perfil,resolucion,escala3d,fps_medio,fps_1bajo,ms_medio,ms_p95,ms_p99,draw_medio,draw_max,primitivas,objetos,mem_mb,video_mb,zombis")
		f.store_line("%s,\"%s\",%s,%dx%d,%.2f,%.1f,%.1f,%.2f,%.2f,%.2f,%.0f,%d,%.0f,%.0f,%.0f,%.0f,%.1f" % [
			Time.get_datetime_string_from_system(), _platform(), _quality_name, res.x, res.y, Settings.render_scale,
			r.fps_avg, r.fps_1low, r.ms_avg, r.ms_p95, r.ms_p99, r.draw_avg, r.draw_max, r.prims_avg, r.objs_avg, mem_mb, vmem_mb, _avg_i(_alive)])
		f.close()
		print("CSV: ", ProjectSettings.globalize_path(CSV_PATH))
	if DisplayServer.get_name() == "headless" or "--quit" in OS.get_cmdline_user_args():
		get_tree().quit()
