extends Node
## Ajustes del jugador (autoload "Settings"): se aplican al instante y se guardan
## en user://settings.cfg. Funciona en escritorio, web y móvil.
##   Pantalla : pantalla completa, V-Sync, escala de resolución 3D, límite de FPS
##              (bajar escala/FPS reduce calor y ventilador en portátiles).
##   Gráficos : preajuste (Bajo/Medio/Alto: sombras, SSAO, glow, partículas, luces
##              de destello) y modelos 3D .glb (ModelLibrary.enabled).
##   Audio    : buses Master, SFX y Ambiente (se crean si no existen).
##   Controles: sensibilidad de ratón y mando, invertir Y, ayudas en pantalla y
##              controles táctiles visibles.
## Cualquier sistema puede escuchar `changed` (HUD, TouchControls, CameraRig…).

signal changed

enum Quality { LOW, MEDIUM, HIGH }

const DEFAULT_PATH: String = "user://settings.cfg"
const BENCH_SCENE: String = "res://tools/bench/StressBench.tscn"
const BUS_SFX: StringName = &"SFX"
const BUS_AMBIENT: StringName = &"Ambient"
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

## Perfiles (Bajo · Medio · Alto). Web/móvil se aplica ENCIMA como modificador
## (WEB_MOD): sin MSAA ni luces de destello, menos decoración y proyectiles.
##   shadow: tamaño del atlas · dist: distancia de sombras · decor: fracción de props
##   menores visibles (visible_instance_count) · proj: tope de proyectiles [jugador, enemigos].
const PROFILES: Array[Dictionary] = [
	{"name": "Bajo", "shadows": false, "shadow": 1024, "dist": 80.0, "ssao": false, "glow": false, "height_fog": false,
		"msaa": false, "particles": 0.45, "lights": false, "decor": 0.45, "proj": [80, 50]},
	{"name": "Medio", "shadows": true, "shadow": 2048, "dist": 130.0, "ssao": false, "glow": true, "height_fog": true,
		"msaa": false, "particles": 0.75, "lights": false, "decor": 0.75, "proj": [110, 70]},
	{"name": "Alto", "shadows": true, "shadow": 4096, "dist": 180.0, "ssao": true, "glow": true, "height_fog": true,
		"msaa": true, "particles": 1.0, "lights": true, "decor": 1.0, "proj": [140, 90]},
]
const WEB_MOD: Dictionary = {"particles": 0.8, "decor": 0.8, "proj": 0.75}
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
## Clave de la última geometría aplicada: la ventana solo se toca si cambia el modo o
## la resolución (no al mover un deslizador de volumen ni al redimensionar a mano).
var _applied_window_key: String = ""
var vsync: bool = true
var render_scale: float = 1.0
var max_fps: int = 0
# --- Gráficos ---
var quality: Quality = Quality.HIGH
## Salto visual B: Auto = el perfil lo decide la detección (GPU dedicada/integrada, web, móvil).
var quality_auto: bool = true
var detected_quality: Quality = Quality.HIGH
var detected_reason: String = ""
## Mostrar FPS, ms y llamadas de dibujo en una esquina (también en pausa).
var show_fps: bool = false
var glb_models: bool = true
# --- Audio (0..1) ---
var master_volume: float = 0.9
var sfx_volume: float = 1.0
var ambient_volume: float = 0.8
# --- Controles ---
var mouse_sensitivity: float = 1.0      # multiplicador sobre el valor base de CameraRig
var pad_sensitivity: float = 1.0
var invert_y: bool = false
var show_hints: bool = true
var touch_controls: bool = true
# --- Táctil pro (Etapa 4.5): distribución, joystick, cámara, gestos, vibración ---
var touch_layout: TouchLayout = TouchLayout.new()
var touch_file_path: String = TouchLayout.DEFAULT_PATH

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_buses()
	# Valores por defecto según la plataforma antes de leer el archivo.
	var det: Dictionary = classify(OS.has_feature("web"), OS.has_feature("web_android") or OS.has_feature("web_ios"),
		OS.has_feature("mobile"), RenderingServer.get_video_adapter_type(), RenderingServer.get_video_adapter_name())
	detected_quality = det.quality
	detected_reason = det.reason
	quality = detected_quality
	if OS.has_feature("web") or OS.has_feature("mobile") or DisplayServer.is_touchscreen_available():
		render_scale = 0.8
	load_settings()
	if quality_auto:
		quality = detected_quality
	touch_layout.load_from(touch_file_path)
	apply()
	_update_fps_overlay(true)
	_maybe_start_bench.call_deferred()

## Web: ?bench=1 abre StressBench en lugar del juego (medir en el celular sin editor).
## Escritorio: argumento -- --bench.
func _maybe_start_bench() -> void:
	var want: bool = "--bench" in OS.get_cmdline_user_args()
	if OS.has_feature("web"):
		want = want or bool(JavaScriptBridge.eval("new URLSearchParams(location.search).has('bench')", true))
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
	cf.set_value("display", "vsync", vsync)
	cf.set_value("display", "render_scale", render_scale)
	cf.set_value("display", "max_fps", max_fps)
	cf.set_value("graphics", "quality", int(quality))
	cf.set_value("graphics", "quality_auto", quality_auto)
	cf.set_value("graphics", "show_fps", show_fps)
	cf.set_value("graphics", "glb_models", glb_models)
	cf.set_value("audio", "master", master_volume)
	cf.set_value("audio", "sfx", sfx_volume)
	cf.set_value("audio", "ambient", ambient_volume)
	cf.set_value("controls", "mouse_sensitivity", mouse_sensitivity)
	cf.set_value("controls", "pad_sensitivity", pad_sensitivity)
	cf.set_value("controls", "invert_y", invert_y)
	cf.set_value("controls", "show_hints", show_hints)
	cf.set_value("controls", "touch_controls", touch_controls)
	save_touch_layout()
	return cf.save(file_path)

func save_touch_layout() -> Error:
	return touch_layout.save(touch_file_path)

func load_settings() -> bool:
	var cf := ConfigFile.new()
	if cf.load(file_path) != OK:
		return false
	fullscreen = cf.get_value("display", "fullscreen", fullscreen)
	# Archivos anteriores: "pantalla completa" era la de Godot sin bordes.
	window_mode = clampi(int(cf.get_value("display", "window_mode",
		WindowMode.BORDERLESS if fullscreen else WindowMode.WINDOWED)), 0, 2) as WindowMode
	resolution_index = clampi(int(cf.get_value("display", "resolution", resolution_index)), 0, RESOLUTIONS.size() - 1)
	vsync = cf.get_value("display", "vsync", vsync)
	render_scale = clampf(float(cf.get_value("display", "render_scale", render_scale)), 0.5, 1.0)
	max_fps = int(cf.get_value("display", "max_fps", max_fps))
	quality = clampi(int(cf.get_value("graphics", "quality", int(quality))), 0, 2) as Quality
	# Archivos anteriores sin la clave: si ya tenían una calidad guardada, respetarla.
	quality_auto = bool(cf.get_value("graphics", "quality_auto", not cf.has_section_key("graphics", "quality")))
	show_fps = bool(cf.get_value("graphics", "show_fps", show_fps))
	glb_models = cf.get_value("graphics", "glb_models", glb_models)
	master_volume = clampf(float(cf.get_value("audio", "master", master_volume)), 0.0, 1.0)
	sfx_volume = clampf(float(cf.get_value("audio", "sfx", sfx_volume)), 0.0, 1.0)
	ambient_volume = clampf(float(cf.get_value("audio", "ambient", ambient_volume)), 0.0, 1.0)
	mouse_sensitivity = clampf(float(cf.get_value("controls", "mouse_sensitivity", mouse_sensitivity)), 0.2, 3.0)
	pad_sensitivity = clampf(float(cf.get_value("controls", "pad_sensitivity", pad_sensitivity)), 0.2, 3.0)
	invert_y = cf.get_value("controls", "invert_y", invert_y)
	show_hints = cf.get_value("controls", "show_hints", show_hints)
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
		_apply_window(vp)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = max_fps
	vp.scaling_3d_scale = effective_3d_scale(render_scale, resolution_size(), vp.size, window_mode != WindowMode.WINDOWED)
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR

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
	RenderingServer.directional_shadow_atlas_set_size(int(prof.shadow), true)
	# SSAO solo en Alto (Forward+); Compatibility/web lo ignora sin coste.
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_MEDIUM, true, 0.5, 2, 50.0, 300.0)
	var proj: Array = prof.proj
	Projectile.max_live_player = int(proj[0])
	Projectile.max_live_enemy = int(proj[1])
	var vp: Viewport = get_tree().root
	vp.msaa_3d = Viewport.MSAA_2X if prof.msaa else Viewport.MSAA_DISABLED
	_apply_to_scene()

## Perfil efectivo: el de la calidad elegida (o detectada) + el modificador web/móvil.
func profile() -> Dictionary:
	var prof: Dictionary = PROFILES[int(quality)].duplicate(true)
	if is_web_or_mobile():
		prof.msaa = false
		prof.lights = false
		prof.particles = float(prof.particles) * float(WEB_MOD.particles)
		prof.decor = float(prof.decor) * float(WEB_MOD.decor)
		prof.proj = [int(prof.proj[0] * float(WEB_MOD.proj)), int(prof.proj[1] * float(WEB_MOD.proj))]
		prof.name = String(prof.name) + " · Web"
	return prof

func is_web_or_mobile() -> bool:
	return OS.has_feature("web") or OS.has_feature("mobile") or force_web_profile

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

## Ajusta la escena actual (sol y entorno). Se repite al cargar una escena nueva.
func _apply_to_scene() -> void:
	var scene: Node = get_tree().current_scene
	if scene == null:
		return
	var prof: Dictionary = profile()
	var sun := scene.find_child("Sun", true, false) as DirectionalLight3D
	if sun != null:
		sun.shadow_enabled = prof.shadows
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if quality == Quality.HIGH \
			else DirectionalLight3D.SHADOW_ORTHOGONAL
		sun.directional_shadow_max_distance = prof.dist
	var we := scene.find_child("WorldEnvironment", true, false) as WorldEnvironment
	if we != null and we.environment != null:
		we.environment.ssao_enabled = prof.ssao
		we.environment.glow_enabled = prof.glow
		# Antes forzaba 0.018 y lavaba de beige la arena: ahora respeta el valor de la escena.
		var fog_base: float = float(we.environment.get_meta(&"fog_height_base", 0.009))
		we.environment.fog_height_density = fog_base if prof.height_fog else 0.0
	apply_decor_density(scene, float(prof.decor))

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
	for bus: StringName in [BUS_SFX, BUS_AMBIENT]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			var idx: int = AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus)
			AudioServer.set_bus_send(idx, &"Master")

func _apply_audio() -> void:
	_set_bus(&"Master", master_volume)
	_set_bus(BUS_SFX, sfx_volume)
	_set_bus(BUS_AMBIENT, ambient_volume)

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

func set_quality(q: int) -> void:
	quality = clampi(q, 0, 2) as Quality
	quality_auto = false
	apply()

## Vuelve al perfil detectado automáticamente.
func set_quality_auto() -> void:
	quality_auto = true
	quality = detected_quality
	apply()

func set_show_fps(on: bool) -> void:
	show_fps = on
	_update_fps_overlay(true)

func _process(delta: float) -> void:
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
	_fps_label.text = "%s · FPS %d · %.1f ms · DC %d" % [String(profile().name), int(fps), 1000.0 / maxf(fps, 1.0),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))]
	if force:
		_fps_t = 0.5

func cycle_fps() -> void:
	var i: int = FPS_OPTIONS.find(max_fps)
	max_fps = FPS_OPTIONS[(i + 1) % FPS_OPTIONS.size()]
	apply()

func _exit_tree() -> void:
	Projectile.flush_pool()
