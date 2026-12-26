class_name TouchLayout
extends RefCounted
## Distribución y ajustes de los controles táctiles (Etapa 4.5 · Táctil pro).
##  · Presets: Clásico, Pro (garra: índice arriba, pulgar abajo) y Zurdo (espejo).
##  · Personalización por botón: posición (normalizada a la pantalla) y tamaño.
##  · Opacidad global, joystick (zona muerta, sensibilidad, sprint al borde),
##    cámara (sensibilidad X/Y, aceleración, asistencia), gestos y vibración.
##  · MOBA (por defecto en instalaciones nuevas): botón grande de ataque + abanico
##    de 4 habilidades con arrastrar para apuntar, transformación con selector radial.
##  · Escala global de los controles (0,7..1,4).
## Se guarda en user://controles.cfg (independiente de settings.cfg).

enum Preset { CLASSIC, PRO, LEFTY, MOBA }
const PRESET_NAMES: PackedStringArray = ["Clásico", "Pro (garra)", "Zurdo", "MOBA"]
const DEFAULT_PATH: String = "user://controles.cfg"

## Botón → [dx desde el borde, y, radio, ancla_y]. dx/y/radio en unidades de 1080p
## (se escalan con k). ancla_y: "b" = y medida desde abajo, "t" = desde arriba.
## "pause" va siempre centrado arriba.
const CLASSIC: Dictionary = {
	&"fire": [190, 220, 105, "b"], &"melee": [410, 140, 80, "b"], &"heavy": [760, 150, 64, "b"],
	&"burst": [240, 330, 60, "t"], &"boost": [395, 345, 74, "b"], &"jump": [175, 440, 70, "b"],
	&"cannon": [590, 110, 64, "b"], &"special": [590, 285, 64, "b"], &"lock": [520, 470, 54, "b"],
	&"transform": [360, 540, 54, "b"], &"descend": [700, 380, 54, "b"], &"guardian": [520, 620, 50, "b"],
	&"salvo": [800, 300, 58, "b"], &"hangar": [100, 330, 48, "t"], &"swap": [660, 500, 48, "b"],
	&"view": [-226, 88, 42, "t", "c"],
}
## Garra: el índice derecho cubre la fila de arriba (BOOST grande, SALTO, FIJAR…)
## y el pulgar solo dispara, golpea y usa habilidades abajo.
const PRO: Dictionary = {
	&"fire": [200, 230, 105, "b"], &"melee": [430, 150, 82, "b"], &"heavy": [620, 120, 66, "b"],
	&"special": [440, 330, 64, "b"], &"cannon": [640, 290, 60, "b"], &"salvo": [820, 200, 58, "b"],
	&"boost": [150, 170, 80, "t"], &"jump": [330, 150, 70, "t"], &"lock": [500, 140, 56, "t"],
	&"transform": [160, 330, 54, "t"], &"descend": [330, 320, 54, "t"], &"guardian": [650, 290, 50, "t"],
	&"burst": [500, 300, 60, "t"], &"hangar": [500, 450, 48, "t"], &"swap": [820, 350, 48, "b"],
	&"view": [-226, 88, 42, "t", "c"],
}
## MOBA (estilo Wild Rift). Pulgar derecho: ATAQUE grande abajo a la derecha y,
## en arco a su alrededor, H1 CAÑÓN (izquierda), H2 SALVA (diagonal), H3 BOOST
## (arriba) y la DEFINITIVA en el extremo superior del arco. ESPADA es un
## sub-botón pequeño arriba a la derecha del ATAQUE. Pulgar izquierdo: joystick
## flotante. ESPADA y SALTO en columna junto al borde. BLANCO y FORMA (toque = siguiente,
## mantener = selector radial con JEEP/HELI/CAZA…) forman una segunda columna a la izquierda
## del arco, al alcance del pulgar y de ~9 mm. Solo HANGAR queda en el riel de la pausa.
## (5.º elemento: "l" = x desde el borde izquierdo · "c" = x desde el centro.)
const MOBA: Dictionary = {
	&"fire": [200, 210, 120, "b"], &"melee": [108, 384, 62, "b"],
	&"cannon": [446, 167, 62, "b"], &"salvo": [405, 353, 62, "b"], &"boost": [243, 456, 62, "b"],
	&"special": [388, 563, 70, "b"], &"lock": [572, 262, 62, "b"], &"vertical": [112, 520, 58, "b"],
	# En vuelo: BAJAR justo debajo de SUBIR (el sitio de ESPADA, que el caza no usa); en
	# guardián la espada pasa a un hueco propio.
	&"descend": [108, 384, 58, "b"], &"melee_air": [253, 585, 56, "b"],
	&"transform": [560, 415, 62, "b"], &"swap": [574, 114, 54, "b"], &"hangar": [-124, 88, 42, "t", "c"],
	&"view": [-226, 88, 42, "t", "c"],
}
## Ids del abanico de habilidades (arrastrar para apuntar) en MOBA.
const MOBA_WHEEL: Array[StringName] = [&"cannon", &"salvo", &"boost", &"special"]
## Margen seguro (px de 1080p) respecto a los bordes de gestos de Android/HyperOS.
const SAFE_EDGE_PX: float = 40.0
const PAUSE_SPEC: Array = [0, 70, 40, "t"]

## Versión del archivo guardado. 2 = E4: el Clásico guardado antes (16 círculos) pasa una
## sola vez al diseño limpio; quien lo prefiera lo vuelve a elegir en Pausa y se respeta.
const FILE_VERSION: int = 2

var preset: Preset = Preset.MOBA
## Escala global de todos los controles táctiles (0,7..1,4).
var ui_scale: float = 1.0
## Multiplicador global de opacidad de los botones (0,25..1).
var opacity: float = 1.0
## id → {"p": Vector2 (0..1 de la pantalla), "s": escala 0,6..1,6}
var custom: Dictionary = {}
# --- Joystick ---
var deadzone: float = 0.12          # fracción del radio
var joy_sensitivity: float = 1.0    # >1 = menos recorrido para llegar al máximo
var sprint_edge: bool = true        # empujar al borde = sprint
# --- Cámara ---
var look_sens_x: float = 1.0
var look_sens_y: float = 1.0
var look_accel: float = 0.5         # 0 = lineal; 1 = gestos rápidos giran mucho más
var aim_assist: float = 0.5         # 0..1
# --- Otros ---
var gestures: bool = true
var vibration: bool = true

static func scale_for(viewport: Vector2) -> float:
	return clampf(viewport.y / 1080.0, 0.6, 1.4) * 1.15

func is_lefty() -> bool:
	return preset == Preset.LEFTY

func is_moba() -> bool:
	return preset == Preset.MOBA

## Posición y radio de cada botón (ya con personalización) para un tamaño de pantalla.
func resolve(viewport: Vector2) -> Dictionary:
	var out: Dictionary = preset_positions(preset, viewport, ui_scale)
	for id: StringName in custom:
		if not out.has(id):
			continue
		var c: Dictionary = custom[id]
		var e: Dictionary = out[id]
		if c.has("p"):
			e.pos = Vector2((c.p as Vector2).x * viewport.x, (c.p as Vector2).y * viewport.y)
		if c.has("s"):
			e.r = float(e.r) * clampf(float(c.s), 0.6, 1.6)
	return out

static func preset_positions(p: Preset, viewport: Vector2, ui: float = 1.0) -> Dictionary:
	var k: float = scale_for(viewport) * clampf(ui, 0.7, 1.4)
	var table: Dictionary = MOBA if p == Preset.MOBA else (PRO if p == Preset.PRO else CLASSIC)
	var out: Dictionary = {}
	for id: StringName in table:
		out[id] = _place(table[id], viewport, k, p == Preset.LEFTY)
	var kp: float = scale_for(viewport)
	out[&"pause"] = {"pos": Vector2(viewport.x * 0.5, PAUSE_SPEC[1] * kp), "r": PAUSE_SPEC[2] * kp}
	return out

static func _place(spec: Array, viewport: Vector2, k: float, mirror: bool) -> Dictionary:
	var x: float = viewport.x - float(spec[0]) * k
	if spec.size() > 4:
		x = float(spec[0]) * k if spec[4] == "l" else viewport.x * 0.5 + float(spec[0]) * k
	var y: float = viewport.y - float(spec[1]) * k if spec[3] == "b" else float(spec[1]) * k
	if mirror:
		x = viewport.x - x
	return {"pos": Vector2(x, y), "r": float(spec[2]) * k}

## Centro de la pista del joystick (dibujo de ayuda y pruebas de solape).
func joystick_hint(viewport: Vector2) -> Vector2:
	return Vector2(viewport.x * (0.84 if is_lefty() else 0.16), viewport.y * 0.72)

## Zona "X" para cancelar una habilidad (solo se dibuja mientras se apunta):
## arriba, entre la pausa y el panel de armas.
func cancel_zone(viewport: Vector2) -> Dictionary:
	var k: float = scale_for(viewport)
	var x: float = viewport.x * 0.62
	return {"pos": Vector2(viewport.x - x if is_lefty() else x, viewport.y * 0.13), "r": 70.0 * k}

## Margen seguro en píxeles para esta pantalla.
static func safe_edge(viewport: Vector2) -> float:
	return SAFE_EDGE_PX * clampf(viewport.y / 1080.0, 0.6, 1.4)

## Mitad de la pantalla donde nace el joystick flotante.
func in_joystick_zone(pos: Vector2, viewport: Vector2) -> bool:
	return pos.x > viewport.x * 0.58 if is_lefty() else pos.x < viewport.x * 0.42

# =====================================================================
# Edición
# =====================================================================
func set_button_pos(id: StringName, pos: Vector2, viewport: Vector2) -> void:
	var c: Dictionary = custom.get(id, {})
	c["p"] = Vector2(clampf(pos.x / viewport.x, 0.0, 1.0), clampf(pos.y / viewport.y, 0.0, 1.0))
	custom[id] = c

func set_button_scale(id: StringName, s: float) -> void:
	var c: Dictionary = custom.get(id, {})
	c["s"] = clampf(s, 0.6, 1.6)
	custom[id] = c

func button_scale(id: StringName) -> float:
	return float((custom.get(id, {}) as Dictionary).get("s", 1.0))

## Cambia de preset y borra la personalización de posiciones/tamaños.
func apply_preset(p: Preset) -> void:
	preset = p
	custom.clear()

# =====================================================================
# Guardar / cargar
# =====================================================================
func save(path: String = DEFAULT_PATH) -> Error:
	var cf := ConfigFile.new()
	cf.set_value("layout", "version", FILE_VERSION)
	cf.set_value("layout", "preset", int(preset))
	cf.set_value("layout", "opacity", opacity)
	cf.set_value("layout", "ui_scale", ui_scale)
	var c: Dictionary = {}
	for id: StringName in custom:
		c[String(id)] = custom[id]
	cf.set_value("layout", "custom", c)
	cf.set_value("joystick", "deadzone", deadzone)
	cf.set_value("joystick", "sensitivity", joy_sensitivity)
	cf.set_value("joystick", "sprint_edge", sprint_edge)
	cf.set_value("camera", "sens_x", look_sens_x)
	cf.set_value("camera", "sens_y", look_sens_y)
	cf.set_value("camera", "accel", look_accel)
	cf.set_value("camera", "aim_assist", aim_assist)
	cf.set_value("misc", "gestures", gestures)
	cf.set_value("misc", "vibration", vibration)
	return cf.save(path)

func load_from(path: String = DEFAULT_PATH) -> bool:
	var cf := ConfigFile.new()
	if cf.load(path) != OK:
		return false
	preset = clampi(int(cf.get_value("layout", "preset", int(preset))), 0, PRESET_NAMES.size() - 1) as Preset
	opacity = clampf(float(cf.get_value("layout", "opacity", opacity)), 0.25, 1.0)
	ui_scale = clampf(float(cf.get_value("layout", "ui_scale", ui_scale)), 0.7, 1.4)
	custom.clear()
	var c: Variant = cf.get_value("layout", "custom", {})
	if c is Dictionary:
		for id: Variant in c:
			if c[id] is Dictionary:
				custom[StringName(String(id))] = (c[id] as Dictionary).duplicate()
	if int(cf.get_value("layout", "version", 1)) < FILE_VERSION:
		# Las posiciones a medida eran para otros sitios: también se limpian en MOBA.
		if preset == Preset.CLASSIC or preset == Preset.MOBA:
			apply_preset(Preset.MOBA)
	deadzone = clampf(float(cf.get_value("joystick", "deadzone", deadzone)), 0.0, 0.4)
	joy_sensitivity = clampf(float(cf.get_value("joystick", "sensitivity", joy_sensitivity)), 0.5, 2.0)
	sprint_edge = bool(cf.get_value("joystick", "sprint_edge", sprint_edge))
	look_sens_x = clampf(float(cf.get_value("camera", "sens_x", look_sens_x)), 0.2, 3.0)
	look_sens_y = clampf(float(cf.get_value("camera", "sens_y", look_sens_y)), 0.2, 3.0)
	look_accel = clampf(float(cf.get_value("camera", "accel", look_accel)), 0.0, 1.0)
	aim_assist = clampf(float(cf.get_value("camera", "aim_assist", aim_assist)), 0.0, 1.0)
	gestures = bool(cf.get_value("misc", "gestures", gestures))
	vibration = bool(cf.get_value("misc", "vibration", vibration))
	return true

func copy_from(o: TouchLayout) -> void:
	preset = o.preset
	opacity = o.opacity
	ui_scale = o.ui_scale
	custom = o.custom.duplicate(true)
	deadzone = o.deadzone
	joy_sensitivity = o.joy_sensitivity
	sprint_edge = o.sprint_edge
	look_sens_x = o.look_sens_x
	look_sens_y = o.look_sens_y
	look_accel = o.look_accel
	aim_assist = o.aim_assist
	gestures = o.gestures
	vibration = o.vibration
