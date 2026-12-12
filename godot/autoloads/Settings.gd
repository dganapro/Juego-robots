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

## Ruta del archivo (las pruebas usan otra para no tocar los ajustes reales).
var file_path: String = DEFAULT_PATH

# --- Pantalla ---
var fullscreen: bool = false
var vsync: bool = true
var render_scale: float = 1.0
var max_fps: int = 0
# --- Gráficos ---
var quality: Quality = Quality.HIGH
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
	if OS.has_feature("web") or OS.has_feature("mobile") or DisplayServer.is_touchscreen_available():
		quality = Quality.MEDIUM
		render_scale = 0.8
	load_settings()
	touch_layout.load_from(touch_file_path)
	apply()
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
	cf.set_value("display", "fullscreen", fullscreen)
	cf.set_value("display", "vsync", vsync)
	cf.set_value("display", "render_scale", render_scale)
	cf.set_value("display", "max_fps", max_fps)
	cf.set_value("graphics", "quality", int(quality))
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
	vsync = cf.get_value("display", "vsync", vsync)
	render_scale = clampf(float(cf.get_value("display", "render_scale", render_scale)), 0.5, 1.0)
	max_fps = int(cf.get_value("display", "max_fps", max_fps))
	quality = clampi(int(cf.get_value("graphics", "quality", int(quality))), 0, 2) as Quality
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
	if not headless and not OS.has_feature("web"):
		var want: DisplayServer.WindowMode = DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != want and not (not fullscreen and DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MAXIMIZED):
			DisplayServer.window_set_mode(want)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = max_fps
	var vp: Viewport = get_tree().root
	vp.scaling_3d_scale = render_scale
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR

func _apply_graphics() -> void:
	var low: bool = quality == Quality.LOW
	FX.set_low_quality(quality != Quality.HIGH or OS.has_feature("web"))
	if low:
		FX.particle_scale = 0.45
	ModelLibrary.enabled = glb_models
	var shadow_size: int = [1024, 2048, 4096][quality]
	RenderingServer.directional_shadow_atlas_set_size(shadow_size, true)
	var vp: Viewport = get_tree().root
	vp.msaa_3d = Viewport.MSAA_DISABLED if quality != Quality.HIGH or OS.has_feature("web") else Viewport.MSAA_2X
	_apply_to_scene()

## Ajusta la escena actual (sol y entorno). Se repite al cargar una escena nueva.
func _apply_to_scene() -> void:
	var scene: Node = get_tree().current_scene
	if scene == null:
		return
	var sun := scene.find_child("Sun", true, false) as DirectionalLight3D
	if sun != null:
		sun.shadow_enabled = quality != Quality.LOW
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if quality == Quality.MEDIUM \
			else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_max_distance = [80.0, 130.0, 180.0][quality]
	var we := scene.find_child("WorldEnvironment", true, false) as WorldEnvironment
	if we != null and we.environment != null:
		we.environment.ssao_enabled = quality == Quality.HIGH
		we.environment.glow_enabled = quality != Quality.LOW
		# Antes forzaba 0.018 y lavaba de beige la arena: ahora respeta el valor de la escena.
		var fog_base: float = float(we.environment.get_meta(&"fog_height_base", 0.009))
		we.environment.fog_height_density = 0.0 if quality == Quality.LOW else fog_base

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
	apply()

func cycle_fps() -> void:
	var i: int = FPS_OPTIONS.find(max_fps)
	max_fps = FPS_OPTIONS[(i + 1) % FPS_OPTIONS.size()]
	apply()
