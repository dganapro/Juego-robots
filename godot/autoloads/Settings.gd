extends Node
## Ajustes del jugador (autoload "Settings"): se aplican al instante y se guardan
## en user://settings.cfg. Funciona en escritorio, web y móvil.
##   Pantalla : pantalla completa, V-Sync, escala de resolución 3D, límite de FPS
##              (bajar escala/FPS reduce calor y ventilador en portátiles).
##   Gráficos : preajuste (Bajo/Medio/Alto/Ultra: escala 3D, sombras, SSAO, glow, partículas, luces
##              de destello) y modelos 3D .glb (ModelLibrary.enabled).
##   Audio    : buses Master, SFX y Ambiente (se crean si no existen).
##   Controles: sensibilidad de ratón y mando, invertir Y, ayudas en pantalla y
##              controles táctiles visibles.
## Cualquier sistema puede escuchar `changed` (HUD, TouchControls, CameraRig…).

signal changed

enum Quality { LOW, MEDIUM, HIGH, ULTRA }

const DEFAULT_PATH: String = "user://settings.cfg"
const BENCH_SCENE: String = "res://tools/bench/StressBench.tscn"
const BUS_SFX: StringName = &"SFX"
const BUS_AMBIENT: StringName = &"Ambient"
const BUS_MUSIC: StringName = &"Music"
const FPS_OPTIONS: PackedInt32Array = [0, 30, 60, 120]   # 0 = sin límite

## Modo de ventana (escritorio). Sin bordes = pantalla completa sin cambiar el modo
## del monitor (alt+tab instantáneo); Completa = exclusiva (menos latencia).
enum WindowMode { WINDOWED, BORDERLESS, FULLSCREEN }
const WINDOW_MODE_NAMES: PackedStringArray = ["Ventana", "Sin bordes", "Pantalla completa"]
## Resoluciones. En Ventana fijan el tamaño (ajustado al área útil, sin tapar la barra
## de tareas); en Sin bordes / Completa la ventana usa el monitor entero y la
## resolución limita los píxeles 3D (el HUD y los menús siguen nítidos a resolución nativa).
## Nativa en Ventana = ventana maximizada.
const RESOLUTIONS: Array[Dictionary] = [
	{"name": "Nativa / Automática", "size": Vector2i.ZERO},
	{"name": "1280×720 (HD)", "size": Vector2i(1280, 720)},
	{"name": "1920×1080 (Full HD)", "size": Vector2i(1920, 1080)},
	{"name": "2560×1440 (2K QHD)", "size": Vector2i(2560, 1440)},
	{"name": "3840×2160 (4K UHD)", "size": Vector2i(3840, 2160)},
	{"name": "2560×1080 (21:9 WFHD)", "size": Vector2i(2560, 1080)},
	{"name": "3440×1440 (21:9 UWQHD)", "size": Vector2i(3440, 1440)},
]

## Perfiles (Bajo · Medio · Alto · Ultra). Web/móvil se aplica ENCIMA como modificador
## (WEB_MOD): sin MSAA, destellos ni SSR, menos decoración y proyectiles, sombras acotadas.
##   scale/scaling: escala 3D base al elegir el perfil y modo (FSR2 solo Forward+;
##     Compatibility/web cae a bilinear) · shadow/dist/splits(1, 2, 4)/filter/blur: sombras
##   ssao/glow/height_fog: activados (bool, contrato de las pruebas de la Fase B del salto visual)
##   ssao_q: 2 = media, 3 = alta · glow_levels: niveles de glow activos
##   fog: × densidad atmosférica · height_fog_mult: × niebla de altura
##   decor: fracción de props menores · particles: × partículas por emisor
##   fx_cap/ribbon_cap: emisores/cintas del pool que se usan (el pool no cambia)
##   lod: mesh_lod_threshold (menor = más detalle) · enemy_view: distancia de dibujo
##   de zombis (se fija al crearlos: requiere reiniciar escena) · proj: tope [jugador, enemigos].
const PROFILES: Array[Dictionary] = [
	{"name": "Bajo", "scale": 0.75, "scaling": "fsr", "shadows": false, "shadow": 1024, "dist": 80.0, "splits": 1,
		"filter": 0, "blur": 0.0, "ssao": false, "ssao_q": 0, "glow": false, "glow_levels": 0, "fog": 0.85, "height_fog": false, "height_fog_mult": 0.0, "ssr": false,
		"msaa": false, "particles": 0.45, "lights": false, "decor": 0.45, "fx_cap": 20, "ribbon_cap": 4,
		"lod": 4.0, "enemy_view": 130.0, "proj": [80, 50]},
	{"name": "Medio", "scale": 0.85, "scaling": "fsr", "shadows": true, "shadow": 2048, "dist": 130.0, "splits": 1,
		"filter": 1, "blur": 0.8, "ssao": false, "ssao_q": 0, "glow": true, "glow_levels": 1, "fog": 1.0, "height_fog": true, "height_fog_mult": 1.0, "ssr": false,
		"msaa": false, "particles": 0.75, "lights": false, "decor": 0.75, "fx_cap": 32, "ribbon_cap": 6,
		"lod": 2.0, "enemy_view": 160.0, "proj": [110, 70]},
	{"name": "Alto", "scale": 1.0, "scaling": "bilinear", "shadows": true, "shadow": 4096, "dist": 180.0, "splits": 2,
		"filter": 2, "blur": 1.0, "ssao": true, "ssao_q": 2, "glow": true, "glow_levels": 2, "fog": 1.0, "height_fog": true, "height_fog_mult": 1.0, "ssr": false,
		"msaa": true, "particles": 1.0, "lights": true, "decor": 1.0, "fx_cap": 48, "ribbon_cap": 8,
		"lod": 1.0, "enemy_view": 190.0, "proj": [140, 90]},
	{"name": "Ultra", "scale": 1.0, "scaling": "fsr2", "shadows": true, "shadow": 8192, "dist": 240.0, "splits": 4,
		"filter": 3, "blur": 1.5, "ssao": true, "ssao_q": 3, "glow": true, "glow_levels": 4, "fog": 1.15, "height_fog": true, "height_fog_mult": 1.3, "ssr": true,
		"msaa": true, "particles": 1.25, "lights": true, "decor": 1.0, "fx_cap": 48, "ribbon_cap": 8,
		"lod": 0.5, "enemy_view": 240.0, "proj": [160, 100]},
]
## Ajustes que no se pueden cambiar en caliente (se fijan al construir la escena).
## Hoy ninguno: la distancia de dibujo de enemigos también cambia en vivo (Zombie._sync_view).
const RESTART_KEYS: PackedStringArray = []
const RESTART_LABELS: Dictionary = {"enemy_view": "distancia de dibujo de enemigos"}
## Niveles de glow por cantidad (índices 0..6 de Environment.set_glow_level).
const GLOW_LEVELS: Array = [[], [2], [2, 4], [1, 2, 4, 5]]
const WEB_MOD: Dictionary = {"particles": 0.8, "decor": 0.8, "proj": 0.75, "shadow_max": 4096, "splits_max": 2}
## Escala 3D base por perfil en web (PC) y en celular. Antes las dos tenían tope en 0,8 y
## Media, Alta y Ultra salían a la misma resolución: elegir calidad casi no se notaba.
const WEB_SCALE: PackedFloat32Array = [0.6, 0.8, 1.0, 1.0]
const PHONE_SCALE: PackedFloat32Array = [0.55, 0.8, 0.9, 1.0]
## Resolución 3D en web y celular (alto en píxeles). El HUD sigue a la resolución de la pantalla.
const RES_AUTO: int = 0
const RES_NATIVE: int = -1
const RES_HEIGHTS: PackedInt32Array = [1440, 1080, 900, 720, 540]
## Familias de props menores que se aclaran según el perfil (las grandes no cambian).
const DENSITY_FAMILIES: PackedStringArray = ["Barrels", "Bollards", "MiniJersey", "IBeams", "Rubble"]

var _fps_layer: CanvasLayer
var _fps_label: Label
var _fps_t: float = 0.0

## Ruta del archivo (las pruebas usan otra para no tocar los ajustes reales).
var file_path: String = DEFAULT_PATH

# --- Pantalla ---
var fullscreen: bool = false            # compatibilidad: = window_mode != WINDOWED
var window_mode: WindowMode = WindowMode.WINDOWED
var resolution_index: int = 0
## Web y celular: RES_AUTO (dinámica), RES_NATIVE o un alto de RES_HEIGHTS.
var res_height: int = RES_AUTO
## Tras un cierre inesperado el ajuste automático manda sobre todo, aunque la calidad sea
## manual, hasta que el jugador vuelva a elegir calidad o resolución.
var _safe_mode: bool = false
## Clave de la última geometría aplicada: la ventana solo se toca si cambia el modo o
## la resolución (no al mover un deslizador de volumen ni al redimensionar a mano).
var _applied_window_key: String = ""
var vsync: bool = true
var render_scale: float = 1.0
var max_fps: int = 0
## Mantener 60 FPS: PerfGovernor baja resolución y efectos cuando hace falta.
var adaptive: bool = true
## Aliados con IA (0..2). En celular empieza en 1: cada mecha son ~30 llamadas de dibujo.
var squad_size: int = 2
var governor: PerfGovernor = PerfGovernor.new()
var _last_frame_us: int = 0
# --- Gráficos ---
var quality: Quality = Quality.HIGH
## Salto visual B: Auto = el perfil lo decide la detección (GPU dedicada/integrada, web, móvil).
var quality_auto: bool = true
var detected_quality: Quality = Quality.HIGH
var detected_reason: String = ""
## Mostrar FPS, ms y llamadas de dibujo en una esquina (también en pausa).
var show_fps: bool = false
var glb_models: bool = true
## E5: estilo visual. true = cómic (tinta, sombras duras); false = el clásico realista.
var comic_style: bool = true
## Ambiente de la arena con estilo cómic: atardecer (false, el de siempre) o noche de neón (true).
var neon_night: bool = false
## Filtro de visor (líneas de barrido y viñeta) sobre la imagen. En celular arranca apagado.
var visor_filter: bool = true
# --- Audio (0..1) ---
var master_volume: float = 0.9
var sfx_volume: float = 1.0
var ambient_volume: float = 0.8
var music_volume: float = 0.55
# --- Controles ---
var mouse_sensitivity: float = 1.0      # multiplicador sobre el valor base de CameraRig
var pad_sensitivity: float = 1.0
var invert_y: bool = false
var show_hints: bool = true
## Distancia de la cámara en tercera persona (multiplicador).
var camera_distance: float = 1.0
## Vista de cabina (primera persona) y cuánto se balancea con los pasos y golpes (0 = nada).
var first_person: bool = false
var cockpit_bob: float = 0.7
## Celular: la guía de botones ya salió sola una vez (se repite desde Pausa).
var touch_guide_seen: bool = false
## Medición de uso sin datos personales (Telemetry). Se apaga en Pausa → Estadísticas.
var telemetry: bool = true
var touch_controls: bool = true
# --- Táctil pro (Etapa 4.5): distribución, joystick, cámara, gestos, vibración ---
var touch_layout: TouchLayout = TouchLayout.new()
var touch_file_path: String = TouchLayout.DEFAULT_PATH

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_buses()
	NoiseTex.install()
	# Valores por defecto según la plataforma antes de leer el archivo.
	var det: Dictionary = classify(OS.has_feature("web"), OS.has_feature("web_android") or OS.has_feature("web_ios"),
		OS.has_feature("mobile"), RenderingServer.get_video_adapter_type(), RenderingServer.get_video_adapter_name())
	detected_quality = det.quality
	detected_reason = det.reason
	quality = detected_quality
	# App de escritorio: la escala del perfil detectado. Un notebook con pantalla táctil no es un celular.
	render_scale = 0.8 if is_web_or_mobile() else float(PROFILES[int(quality)].scale)
	if is_web_or_mobile():
		# Con cuadros lentos, repetir hasta 8 ticks de física por cuadro empeora la caída.
		Engine.max_physics_steps_per_frame = 4
		if DisplayServer.is_touchscreen_available():
			squad_size = 1
			max_fps = 60   # pantallas de 90/120 Hz: el doble de calor sin ganar nada aquí
	governor.reset(_first_step())
	load_settings()
	if quality_auto:
		quality = detected_quality
	elif not _safe_mode:
		governor.reset()
	touch_layout.load_from(touch_file_path)
	apply()
	_update_fps_overlay(true)
	get_tree().root.size_changed.connect(_on_root_resized)
	_maybe_start_bench.call_deferred()

## Paso inicial del gobernador: los celulares empiezan recortados y suben si hay margen;
## tras un cierre inesperado (shell.html los cuenta) se arranca aún más liviano.
func _first_step() -> int:
	var crashes: int = 0
	if OS.has_feature("web"):
		crashes = int(JavaScriptBridge.eval("window.__gavCrashes|0", true))
	_safe_mode = crashes > 0
	if crashes > 0:
		return 5 if crashes == 1 else 7
	return 2 if is_web_or_mobile() and DisplayServer.is_touchscreen_available() else 0

## Web: ?bench=1 abre StressBench en lugar del juego (medir en el celular sin editor).
## Escritorio: argumento -- --bench.
func _maybe_start_bench() -> void:
	# La partida difiere sus conexiones al primer cuadro: cambiar de escena antes las dejaba
	# corriendo fuera del árbol ("data.tree is null", "No se encontró el mecha").
	for i: int in 4:
		await get_tree().process_frame
	var want: bool = "--bench" in OS.get_cmdline_user_args()
	if OS.has_feature("web"):
		want = want or bool(JavaScriptBridge.eval("new URLSearchParams(location.search).has('bench')", true))
	if OS.has_feature("web") and bool(JavaScriptBridge.eval("new URLSearchParams(location.search).has('soak')", true)):
		get_tree().change_scene_to_file("res://tools/bench/SoakTest.tscn")
		return
	if OS.has_feature("web") and bool(JavaScriptBridge.eval("new URLSearchParams(location.search).has('perf')", true)):
		get_tree().change_scene_to_file("res://tools/bench/PerfBench.tscn")
		return
	if want and get_tree().current_scene != null and get_tree().current_scene.scene_file_path != BENCH_SCENE:
		get_tree().change_scene_to_file(BENCH_SCENE)

# =====================================================================
# Guardar / cargar
# =====================================================================
func save_settings() -> Error:
	var cf := ConfigFile.new()
	cf.set_value("display", "fullscreen", window_mode != WindowMode.WINDOWED)
	cf.set_value("display", "window_mode", int(window_mode))
	cf.set_value("display", "resolution", resolution_index)
	cf.set_value("display", "res_height", res_height)
	cf.set_value("display", "vsync", vsync)
	cf.set_value("display", "render_scale", render_scale)
	cf.set_value("display", "max_fps", max_fps)
	cf.set_value("display", "adaptive", adaptive)
	cf.set_value("game", "squad_size", squad_size)
	cf.set_value("game", "telemetry", telemetry)
	cf.set_value("graphics", "quality", int(quality))
	cf.set_value("graphics", "profiles", PROFILES.size())  # 4 = con Ultra (informativo)
	cf.set_value("graphics", "quality_auto", quality_auto)
	cf.set_value("graphics", "show_fps", show_fps)
	cf.set_value("graphics", "glb_models", glb_models)
	cf.set_value("graphics", "comic_style", comic_style)
	cf.set_value("graphics", "night", neon_night)
	cf.set_value("graphics", "visor_filter", visor_filter)
	cf.set_value("audio", "master", master_volume)
	cf.set_value("audio", "sfx", sfx_volume)
	cf.set_value("audio", "ambient", ambient_volume)
	cf.set_value("audio", "music", music_volume)
	cf.set_value("controls", "mouse_sensitivity", mouse_sensitivity)
	cf.set_value("controls", "pad_sensitivity", pad_sensitivity)
	cf.set_value("controls", "invert_y", invert_y)
	cf.set_value("controls", "show_hints", show_hints)
	cf.set_value("camera", "distance", camera_distance)
	cf.set_value("camera", "first_person", first_person)
	cf.set_value("camera", "cockpit_bob", cockpit_bob)
	cf.set_value("controls", "touch_guide_seen", touch_guide_seen)
	cf.set_value("controls", "touch_controls", touch_controls)
	save_touch_layout()
	return cf.save(file_path)

func save_touch_layout() -> Error:
	return touch_layout.save(touch_file_path)

func load_settings() -> bool:
	var cf := ConfigFile.new()
	visor_filter = not is_phone()
	if cf.load(file_path) != OK:
		return false
	fullscreen = cf.get_value("display", "fullscreen", fullscreen)
	# Archivos anteriores: "pantalla completa" era la de Godot sin bordes.
	window_mode = clampi(int(cf.get_value("display", "window_mode",
		WindowMode.BORDERLESS if fullscreen else WindowMode.WINDOWED)), 0, 2) as WindowMode
	resolution_index = clampi(int(cf.get_value("display", "resolution", resolution_index)), 0, RESOLUTIONS.size() - 1)
	vsync = cf.get_value("display", "vsync", vsync)
	render_scale = clampf(float(cf.get_value("display", "render_scale", render_scale)), 0.5, 1.0)
	res_height = int(cf.get_value("display", "res_height", res_height))
	if res_height != RES_NATIVE and not RES_HEIGHTS.has(res_height):
		res_height = RES_AUTO
	max_fps = int(cf.get_value("display", "max_fps", max_fps))
	squad_size = clampi(int(cf.get_value("game", "squad_size", squad_size)), 0, SquadController.MAX_ALLIES)
	telemetry = bool(cf.get_value("game", "telemetry", telemetry))
	adaptive = bool(cf.get_value("display", "adaptive", adaptive))
	quality = clampi(int(cf.get_value("graphics", "quality", int(quality))), 0, PROFILES.size() - 1) as Quality
	# Archivos anteriores sin la clave: si ya tenían una calidad guardada, respetarla.
	quality_auto = bool(cf.get_value("graphics", "quality_auto", not cf.has_section_key("graphics", "quality")))
	# Archivos web anteriores al selector de resolución guardaban la escala con el tope viejo.
	if is_web_or_mobile() and not quality_auto and not cf.has_section_key("display", "res_height"):
		_set_base_scale()
	show_fps = bool(cf.get_value("graphics", "show_fps", show_fps))
	glb_models = cf.get_value("graphics", "glb_models", glb_models)
	comic_style = bool(cf.get_value("graphics", "comic_style", comic_style))
	# Clave nueva: "neon_night" se guardaba sola con el neón por defecto; no era una elección.
	neon_night = bool(cf.get_value("graphics", "night", neon_night))
	visor_filter = bool(cf.get_value("graphics", "visor_filter", visor_filter))
	master_volume = clampf(float(cf.get_value("audio", "master", master_volume)), 0.0, 1.0)
	sfx_volume = clampf(float(cf.get_value("audio", "sfx", sfx_volume)), 0.0, 1.0)
	ambient_volume = clampf(float(cf.get_value("audio", "ambient", ambient_volume)), 0.0, 1.0)
	music_volume = clampf(float(cf.get_value("audio", "music", music_volume)), 0.0, 1.0)
	mouse_sensitivity = clampf(float(cf.get_value("controls", "mouse_sensitivity", mouse_sensitivity)), 0.2, 3.0)
	pad_sensitivity = clampf(float(cf.get_value("controls", "pad_sensitivity", pad_sensitivity)), 0.2, 3.0)
	invert_y = cf.get_value("controls", "invert_y", invert_y)
	show_hints = cf.get_value("controls", "show_hints", show_hints)
	camera_distance = clampf(float(cf.get_value("camera", "distance", camera_distance)), 0.75, 1.5)
	first_person = bool(cf.get_value("camera", "first_person", first_person))
	cockpit_bob = clampf(float(cf.get_value("camera", "cockpit_bob", cockpit_bob)), 0.0, 1.0)
	touch_guide_seen = bool(cf.get_value("controls", "touch_guide_seen", touch_guide_seen))
	touch_controls = cf.get_value("controls", "touch_controls", touch_controls)
	return true

# =====================================================================
# Aplicar
# =====================================================================
func apply() -> void:
	Haptics.enabled = touch_layout.vibration
	_apply_display()
	_apply_graphics()
	_apply_audio()
	changed.emit()

func _apply_display() -> void:
	var headless: bool = DisplayServer.get_name() == "headless"
	var vp: Window = get_tree().root
	if not headless and not OS.has_feature("web"):
		if OS.has_feature("mobile"):   # siempre a pantalla completa: sin ella salen las barras de Android
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		else:
			_apply_window(vp)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = max_fps
	governor.target_ms = 1000.0 / (float(max_fps) if max_fps > 0 and max_fps < 60 else 60.0)
	_apply_3d_scale()
	vp.scaling_3d_mode = scaling_mode_for(String(profile().scaling), RenderingServer.get_current_rendering_method())

func _apply_3d_scale() -> void:
	var vp: Window = get_tree().root
	var s: float = chosen_3d_scale(vp.size)
	if governs_scale():
		s = clampf(s * governor.scale_mult(), minf(s, 0.4), 1.0)
	vp.scaling_3d_scale = s

## Escala 3D que pidió el jugador para una ventana de ese tamaño, sin el ajuste automático.
func chosen_3d_scale(window: Vector2i) -> float:
	if is_web_or_mobile():
		return scale_for_height(render_scale, res_height, window)
	return effective_3d_scale(render_scale, resolution_size(), window, window_mode != WindowMode.WINDOWED)

## Escala para que el lado corto de la imagen 3D mida `height` píxeles (≤ 0 = sin límite).
static func scale_for_height(user_scale: float, height: int, window: Vector2i) -> float:
	var short: int = mini(window.x, window.y)
	var k: float = minf(1.0, float(height) / short) if height > 0 and short > 0 else 1.0
	return clampf(user_scale * k, 0.25, 1.0)

## El ajuste automático solo toca lo que está en automático: una resolución fija es exacta y
## una calidad elegida a mano conserva sus efectos.
func governs_scale() -> bool:
	if not adaptive:
		return false
	if _safe_mode:
		return true
	if is_web_or_mobile():
		return res_height == RES_AUTO
	return window_mode == WindowMode.WINDOWED or resolution_size() == Vector2i.ZERO

func is_safe_mode() -> bool:
	return adaptive and _safe_mode

func governs_effects() -> bool:
	return adaptive and (quality_auto or _safe_mode)

## Tamaño real de la imagen 3D ahora mismo.
func render_size() -> Vector2i:
	var vp: Window = get_tree().root
	return Vector2i((Vector2(vp.size) * vp.scaling_3d_scale).round())

## Opciones de resolución de web/celular que tienen sentido en esta pantalla.
static func available_heights(window: Vector2i) -> PackedInt32Array:
	var out: PackedInt32Array = [RES_AUTO, RES_NATIVE]
	for h: int in RES_HEIGHTS:
		if h < mini(window.x, window.y):
			out.append(h)
	return out

func set_res_height(h: int) -> void:
	res_height = h
	_safe_mode = false
	_set_base_scale()
	governor.reset()
	apply()

func set_render_scale(v: float) -> void:
	render_scale = clampf(v, 0.5, 1.0)
	_safe_mode = false
	governor.reset()
	apply()

## Girar el celular, entrar a pantalla completa o cambiar la ventana: recalcular la escala.
func _on_root_resized() -> void:
	_apply_3d_scale()
	changed.emit()

func set_adaptive(on: bool) -> void:
	adaptive = on
	_safe_mode = false
	governor.reset()
	apply()

## Solo en partida real: ni pruebas, ni StressBench (mide perfiles fijos), ni menús en pausa.
func _govern() -> void:
	var now: int = Time.get_ticks_usec()
	var ms: float = (now - _last_frame_us) / 1000.0
	_last_frame_us = now
	var cs: Node = get_tree().current_scene
	if not adaptive or get_tree().paused or cs == null or cs.scene_file_path != "res://scenes/Main.tscn" \
			or DisplayServer.get_name() == "headless":
		return
	var lvl: int = governor.level()
	if governor.feed(ms):
		_apply_3d_scale()
		if governor.level() != lvl:
			_apply_graphics()

## Desfase del puntero en PC: una ventana de 1920×1080 en un monitor 1080p con Windows
## al 125–150 % no cabe en el área útil (barra de título y de tareas). Windows la recorta
## o la desplaza y el menú queda corrido respecto del ratón. Aquí la ventana siempre cabe.
func _apply_window(win: Window) -> void:
	fullscreen = window_mode != WindowMode.WINDOWED
	var key: String = "%d:%d" % [int(window_mode), resolution_index]
	if key == _applied_window_key:
		return
	_applied_window_key = key
	var screen: int = DisplayServer.window_get_current_screen()
	var usable: Rect2i = DisplayServer.screen_get_usable_rect(screen)
	match window_mode:
		WindowMode.FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		WindowMode.BORDERLESS:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		_:
			if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			if resolution_size() == Vector2i.ZERO:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
				return
			# Descontar la decoración (barra de título y bordes) del área útil.
			var deco: Vector2i = DisplayServer.window_get_size_with_decorations() - DisplayServer.window_get_size()
			var size: Vector2i = fit_resolution(resolution_size(), usable.size - deco.clamp(Vector2i.ZERO, Vector2i(64, 96)))
			win.size = size
			win.position = usable.position + (usable.size - size) / 2

func resolution_size() -> Vector2i:
	return RESOLUTIONS[clampi(resolution_index, 0, RESOLUTIONS.size() - 1)].size

func set_window_mode(m: int) -> void:
	window_mode = clampi(m, 0, 2) as WindowMode
	apply()

func set_resolution(i: int) -> void:
	resolution_index = clampi(i, 0, RESOLUTIONS.size() - 1)
	apply()

## Ajusta una resolución pedida al espacio disponible conservando su aspecto
## (pura, para pruebas). Espacio cero = desconocido: se devuelve tal cual.
static func fit_resolution(want: Vector2i, space: Vector2i) -> Vector2i:
	if want == Vector2i.ZERO or space.x <= 0 or space.y <= 0:
		return want
	var k: float = minf(1.0, minf(float(space.x) / want.x, float(space.y) / want.y))
	return Vector2i(maxi(640, int(want.x * k)), maxi(360, int(want.y * k)))

## Índices de RESOLUTIONS que caben en el monitor (Nativa siempre). Pantalla cero
## (headless) = todas.
static func available_resolutions(screen: Vector2i) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i: int in RESOLUTIONS.size():
		var s: Vector2i = RESOLUTIONS[i].size
		if s == Vector2i.ZERO or screen.x <= 0 or (s.x <= screen.x and s.y <= screen.y):
			out.append(i)
	return out

## Escala 3D efectiva: la elegida × la fracción de píxeles de la resolución frente a la
## ventana a pantalla completa (4K pedido en un monitor 4K = 1; 1080p en 4K = 0,5).
## En ventana el tamaño ya es la resolución, así que no se reduce dos veces.
static func effective_3d_scale(user_scale: float, res: Vector2i, window: Vector2i, full: bool) -> float:
	var k: float = 1.0
	if full and res != Vector2i.ZERO and window.x > 0 and window.y > 0:
		k = minf(1.0, minf(float(res.x) / window.x, float(res.y) / window.y))
	return clampf(user_scale * k, 0.25, 1.0)

func _apply_graphics() -> void:
	var prof: Dictionary = profile()
	FX.lights_enabled = prof.lights
	FX.particle_scale = prof.particles
	ModelLibrary.enabled = glb_models
	_sync_style()
	FX.emitter_cap = int(prof.fx_cap)
	FXRibbons.ribbon_cap = int(prof.ribbon_cap)
	RenderingServer.directional_shadow_atlas_set_size(int(prof.shadow), true)
	RenderingServer.directional_soft_shadow_filter_set_quality(int(prof.filter) as RenderingServer.ShadowQuality)
	# SSAO desde Alto (Forward+); Compatibility/web lo ignora sin coste.
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_HIGH if int(prof.ssao_q) >= 3
		else RenderingServer.ENV_SSAO_QUALITY_MEDIUM, true, 0.5, 2, 50.0, 300.0)
	var proj: Array = prof.proj
	Projectile.max_live_player = int(proj[0])
	Projectile.max_live_enemy = int(proj[1])
	var vp: Viewport = get_tree().root
	vp.msaa_3d = (Viewport.MSAA_4X if prof.get("msaa_4x", false) else Viewport.MSAA_2X) if prof.msaa else Viewport.MSAA_DISABLED
	vp.mesh_lod_threshold = float(prof.lod)
	_apply_to_scene()

## Cambia los shaders solo si hace falta (recompilar cuesta). Las pruebas sin pantalla usan el clásico.
func _sync_style() -> void:
	var want: int = ArtStyle.Style.CEL if comic_style else ArtStyle.Style.CLASSIC
	if ArtStyle.pinned or DisplayServer.get_name() == "headless" or (ArtStyle.current == want and ArtStyle.neon == neon_night):
		return
	ArtStyle.neon = neon_night
	ArtStyle.set_style(want, false)

## Perfil efectivo: el de la calidad elegida (o detectada) + el modificador web/móvil.
func profile() -> Dictionary:
	var prof: Dictionary = PROFILES[int(quality)].duplicate(true)
	if is_web_or_mobile():
		# Ultra en el navegador de un PC: bordes suavizados. En celular nunca (memoria de vídeo).
		prof.msaa = quality == Quality.ULTRA and not is_phone()
		prof.msaa_4x = prof.msaa
		prof.lights = false
		prof.ssr = false
		prof.scaling = "bilinear"
		prof.shadow = mini(int(prof.shadow), int(WEB_MOD.shadow_max))
		prof.splits = mini(int(prof.splits), int(WEB_MOD.splits_max))
		prof.particles = float(prof.particles) * float(WEB_MOD.particles)
		prof.decor = minf(float(prof.decor), 1.0) * float(WEB_MOD.decor)
		prof.proj = [int(prof.proj[0] * float(WEB_MOD.proj)), int(prof.proj[1] * float(WEB_MOD.proj))]
		prof.name = String(prof.name) + " · Web"
	return PerfGovernor.trim(prof, governor.level()) if governs_effects() else prof

func is_web_or_mobile() -> bool:
	return OS.has_feature("web") or OS.has_feature("mobile") or force_web_profile

func is_phone() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios") or force_phone_profile \
		or (OS.has_feature("web_macos") and DisplayServer.is_touchscreen_available())   # iPad se presenta como Mac

var force_phone_profile: bool = false

## Solo pruebas: simula web/móvil en escritorio.
var force_web_profile: bool = false

## Detección automática del perfil (pura, para poder probarla):
##   GPU dedicada → Alto · integrada / móvil / web → Medio · render por software → Bajo.
static func classify(web: bool, web_mobile: bool, native_mobile: bool, adapter_type: int, adapter_name: String) -> Dictionary:
	var n: String = adapter_name.to_lower()
	if n.contains("llvmpipe") or n.contains("swiftshader") or n.contains("software") or adapter_type == RenderingDevice.DEVICE_TYPE_CPU:
		return {"quality": Quality.LOW, "reason": "render por software"}
	if web:
		return {"quality": Quality.MEDIUM, "reason": "web móvil" if web_mobile else "web"}
	if native_mobile:
		return {"quality": Quality.MEDIUM, "reason": "móvil"}
	if adapter_type == RenderingDevice.DEVICE_TYPE_DISCRETE_GPU:
		return {"quality": Quality.HIGH, "reason": "GPU dedicada"}
	if adapter_type == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU:
		return {"quality": Quality.MEDIUM, "reason": "GPU integrada"}
	# Compatibility (OpenGL) no informa el tipo: se decide por el nombre.
	for k: String in ["geforce", "nvidia", "rtx", "gtx", "radeon rx", "radeon pro", "arc a"]:
		if n.contains(k):
			return {"quality": Quality.HIGH, "reason": "GPU dedicada"}
	for k: String in ["intel", "uhd", "iris", "radeon(tm) graphics", "vega", "apple", "adreno", "mali"]:
		if n.contains(k):
			return {"quality": Quality.MEDIUM, "reason": "GPU integrada"}
	return {"quality": Quality.MEDIUM, "reason": "GPU desconocida"}

## Tarjeta gráfica que está usando la app, para confirmar en Pausa que no sea la integrada.
func gpu_text() -> String:
	var t: String = "GPU en uso: %s · %s" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_current_rendering_driver_name()]
	if RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU:
		t += "\nEs la integrada. Si tu equipo tiene otra: Windows → Pantalla → Gráficos → Escuadrón Gaviota → Alto rendimiento."
	return t

## Modo de escalado 3D según el renderizador: FSR2 solo en Forward+, FSR1 en
## Forward+/Mobile; Compatibility (web) y el renderizador de pruebas usan bilinear.
static func scaling_mode_for(scaling: String, method: String) -> Viewport.Scaling3DMode:
	if scaling == "fsr2" and method == "forward_plus":
		return Viewport.SCALING_3D_MODE_FSR2
	if scaling.begins_with("fsr") and (method == "forward_plus" or method == "mobile"):
		return Viewport.SCALING_3D_MODE_FSR
	return Viewport.SCALING_3D_MODE_BILINEAR

## Escena en la que se fijaron los ajustes de RESTART_KEYS (y el perfil que tenían).
var _scene_id: int = 0
var _scene_profile: Dictionary = {}

## Ajusta la escena actual (sol y entorno). Se repite al cargar una escena nueva.
func _apply_to_scene() -> void:
	var scene: Node = get_tree().current_scene
	if scene != null:
		apply_to_scene(scene)

## Aplica el perfil a una escena concreta. Si es una escena nueva, los ajustes que
## requieren reinicio quedan fijados con el perfil actual (nada pendiente).
func apply_to_scene(scene: Node) -> void:
	var prof: Dictionary = profile()
	if scene.get_instance_id() != _scene_id:
		_scene_id = scene.get_instance_id()
		_scene_profile = prof.duplicate(true)
	# La tinta lee la profundidad: en Bajo se omite.
	ArtStyle.apply_scene(scene, int(quality) >= Quality.MEDIUM)
	var sun := scene.find_child("Sun", true, false) as DirectionalLight3D
	if sun != null:
		sun.shadow_enabled = prof.shadows
		var splits: int = int(prof.splits)
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if splits >= 4 \
			else (DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if splits == 2 else DirectionalLight3D.SHADOW_ORTHOGONAL)
		sun.directional_shadow_max_distance = prof.dist
		sun.shadow_blur = maxf(float(prof.blur), 0.0)
	var we := scene.find_child("WorldEnvironment", true, false) as WorldEnvironment
	if we != null and we.environment != null:
		var env: Environment = we.environment
		env.ssao_enabled = bool(prof.ssao) and not ArtStyle.is_painted()
		env.glow_enabled = bool(prof.glow)
		var levels: Array = GLOW_LEVELS[clampi(int(prof.glow_levels), 0, GLOW_LEVELS.size() - 1)]
		if not levels.is_empty():
			for i: int in 7:
				env.set_glow_level(i, 1.0 if levels.has(i) else 0.0)
		env.ssr_enabled = bool(prof.ssr)
		env.sdfgi_enabled = false  # SDFGI no compensa su coste en una arena abierta con sol único
		# Antes forzaba 0.018 y lavaba de beige la arena: ahora respeta el valor de la escena.
		var fog_base: float = float(env.get_meta(&"fog_height_base", 0.009))
		env.fog_height_density = fog_base * float(prof.height_fog_mult) if prof.height_fog else 0.0
		if not env.has_meta(&"fog_density_base"):
			env.set_meta(&"fog_density_base", env.fog_density)
		env.fog_density = float(env.get_meta(&"fog_density_base")) * float(prof.fog)
	apply_decor_density(scene, float(prof.decor))

## Ajustes de RESTART_KEYS cuyo valor cambió desde que se construyó la escena actual.
func pending_restart() -> PackedStringArray:
	var out: PackedStringArray = []
	if _scene_profile.is_empty():
		return out
	var prof: Dictionary = profile()
	for k: String in RESTART_KEYS:
		if _scene_profile.get(k) != prof.get(k):
			out.append(k)
	return out

func needs_restart(key: String) -> bool:
	return pending_restart().has(key)

## Distancia de dibujo de los enemigos que se crean ahora (Zombie la lee al construirse).
func enemy_view_distance() -> float:
	return float(profile().enemy_view)

## Reinicia la escena actual: se reconstruye con el perfil vigente (PauseMenu._bind
## vuelve a llamar a _apply_to_scene y la escena nueva fija los ajustes de reinicio).
func restart_scene() -> void:
	FX.ribbon_clear_all()
	get_tree().paused = false
	get_tree().reload_current_scene()

## Aclara los props menores con visible_instance_count (sin recrear nada ni tocar colisiones).
func apply_decor_density(scene: Node, fraction: float) -> void:
	var decor: Node = scene.find_child("Decor", true, false)
	if decor == null:
		return
	for n: Node in decor.find_children("*", "MultiMeshInstance3D", true, false):
		if not DENSITY_FAMILIES.has(String(n.name)):
			continue
		var mm: MultiMesh = (n as MultiMeshInstance3D).multimesh
		mm.visible_instance_count = -1 if fraction >= 0.999 else maxi(1, int(mm.instance_count * fraction))

func _ensure_buses() -> void:
	for bus: StringName in [BUS_SFX, BUS_AMBIENT, BUS_MUSIC]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			var idx: int = AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus)
			AudioServer.set_bus_send(idx, &"Master")
	_ensure_mix()

## E7: compresor en los efectos y limitador final, para que la horda no sature.
## En web los sonidos los mezcla el navegador y Godot no aplica efectos de bus: ahí
## protege solo el límite de voces de MechaAudio.
func _ensure_mix() -> void:
	if OS.has_feature("web"):
		return
	var sfx: int = AudioServer.get_bus_index(BUS_SFX)
	if AudioServer.get_bus_effect_count(sfx) == 0:
		var c := AudioEffectCompressor.new()
		c.threshold = -14.0
		c.ratio = 3.0
		c.attack_us = 8000.0   # deja pasar el golpe y sujeta la cola
		c.release_ms = 160.0
		AudioServer.add_bus_effect(sfx, c)
	if AudioServer.get_bus_effect_count(0) == 0:
		var l := AudioEffectHardLimiter.new()
		l.ceiling_db = -0.8
		AudioServer.add_bus_effect(0, l)

func _apply_audio() -> void:
	_set_bus(&"Master", master_volume)
	_set_bus(BUS_SFX, sfx_volume)
	_set_bus(BUS_AMBIENT, ambient_volume)
	_set_bus(BUS_MUSIC, music_volume)

func _set_bus(bus: StringName, v: float) -> void:
	var idx: int = AudioServer.get_bus_index(bus)
	if idx < 0:
		return
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(v, 0.0001)))
	AudioServer.set_bus_mute(idx, v <= 0.001)

## Volumen lineal actual del bus (para las pruebas y los deslizadores).
func bus_volume(bus: StringName) -> float:
	var idx: int = AudioServer.get_bus_index(bus)
	return db_to_linear(AudioServer.get_bus_volume_db(idx)) if idx >= 0 else 0.0

## Elegir perfil fija también su escala 3D base (el deslizador la ajusta después).
func set_quality(q: int) -> void:
	quality = clampi(q, 0, PROFILES.size() - 1) as Quality
	quality_auto = false
	_safe_mode = false
	_set_base_scale()
	governor.reset()   # lo elegido se ve entero desde el primer cuadro
	apply()

func _set_base_scale() -> void:
	if not is_web_or_mobile():
		render_scale = float(PROFILES[int(quality)].scale)
	elif res_height != RES_AUTO:
		render_scale = 1.0   # resolución fija: los píxeles pedidos, ni uno menos
	else:
		render_scale = (PHONE_SCALE if is_phone() else WEB_SCALE)[int(quality)]

## Vuelve al perfil detectado automáticamente.
func set_quality_auto() -> void:
	quality_auto = true
	quality = detected_quality
	_set_base_scale()
	governor.reset(_first_step())
	apply()

func set_show_fps(on: bool) -> void:
	show_fps = on
	_update_fps_overlay(true)

func _process(delta: float) -> void:
	_govern()
	if show_fps or _fps_layer != null:
		_fps_t -= delta
		if _fps_t <= 0.0:
			_fps_t = 0.5
			_update_fps_overlay(false)

## Contador en vivo (esquina superior derecha, por encima del HUD y de la pausa).
func _update_fps_overlay(force: bool) -> void:
	if not show_fps:
		if _fps_layer != null:
			_fps_layer.queue_free()
			_fps_layer = null
			_fps_label = null
		return
	if _fps_layer == null:
		_fps_layer = CanvasLayer.new()
		_fps_layer.layer = 120
		add_child(_fps_layer)
		_fps_label = Label.new()
		_fps_label.add_theme_font_size_override(&"font_size", 16)
		_fps_label.add_theme_color_override(&"font_outline_color", Color.BLACK)
		_fps_label.add_theme_constant_override(&"outline_size", 5)
		_fps_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		_fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_fps_label.offset_left = -360.0
		_fps_label.offset_right = -12.0
		_fps_label.offset_top = 8.0
		_fps_layer.add_child(_fps_label)
	var fps: float = Engine.get_frames_per_second()
	_fps_label.text = "%s · 3D %d%% · FPS %d · %.1f ms · DC %d" % [String(profile().name), roundi(get_tree().root.scaling_3d_scale * 100.0), int(fps), 1000.0 / maxf(fps, 1.0),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))]
	if force:
		_fps_t = 0.5

func cycle_fps() -> void:
	var i: int = FPS_OPTIONS.find(max_fps)
	max_fps = FPS_OPTIONS[(i + 1) % FPS_OPTIONS.size()]
	apply()

func _exit_tree() -> void:
	Projectile.flush_pool()
