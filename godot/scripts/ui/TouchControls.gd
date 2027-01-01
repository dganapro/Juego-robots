class_name TouchControls
extends CanvasLayer
## Controles táctiles para celular en horizontal (multitáctil real).
##  · Lado del joystick (izquierda; derecha en Zurdo): joystick flotante. Empujar
##    al borde = sprint. Zona muerta y sensibilidad ajustables.
##  · Lado de mirar: arrastrar gira la cámara (sensibilidad X/Y + aceleración).
##    Gestos: deslizar rápido y soltar = Quick Boost direccional; doble toque =
##    fijar blanco. Mantener ESPADA = golpe pesado cargado.
##  · Botones: disparo, espada, pesado, boost, salto, cañón, especial, fijar,
##    transformar, bajar, guardián, salva, burst y hangar. Solo se muestran los
##    útiles para la forma/estado actual, con ícono, pulsado y anillo de recarga.
##  · Distribución: presets Clásico / Pro (garra) / Zurdo y editor (Pausa →
##    Ajustes → Controles → Editar botones): arrastrar, tamaño y opacidad.
##  · Con un mando conectado (o al usar teclado/mando) los controles se ocultan.
##  · Preset MOBA (por defecto): ATAQUE grande con espada automática a < 6 m,
##    abanico de 4 habilidades (SkillWheelButton: toque, mantener+arrastrar para
##    apuntar con indicador en el suelo, "X" para cancelar), TRANSFORMAR con
##    selector radial, tocar un enemigo para fijarlo y tocar la Temperatura para purgar.
## Pulsa las mismas acciones del Input Map (Input.action_press), así que el
## mecha, los estados y las armas no cambian.

signal edit_finished
## Se cerró la guía de botones (begin_guide).
signal guide_finished

@export var force_enabled: bool = false
@export var look_sensitivity: float = 0.0055     # rad por píxel (antes de ajustes)
@export var joystick_radius: float = 120.0
@export var touch_aim_assist_deg: float = 11.0   # asistencia al apuntar con el dedo

## Gestos (en píxeles de 1080p; se escalan con la pantalla).
const SWIPE_MIN_PX: float = 160.0
const SWIPE_MAX_MS: int = 250
const TAP_MAX_MS: int = 220
const TAP_MAX_MOVE_PX: float = 26.0
const DOUBLE_TAP_MS: int = 320
const DOUBLE_TAP_DIST_PX: float = 110.0
const HOLD_TO_CHARGE: float = 0.3
const SPRINT_EDGE: float = 0.97
const SPRINT_DELAY: float = 0.25
# --- Esquema MOBA ---
## Distancia a la que un TOQUE de ATAQUE da un golpe de espada (mantener siempre dispara).
const AUTO_MELEE_RANGE: float = 6.0
## Mantener la DEFINITIVA quieta este tiempo = Full Burst directo (si está al 100 %).
const ULT_HOLD_S: float = 0.45
## Mantener TRANSFORMAR este tiempo abre el selector radial de forma.
const FORM_HOLD_S: float = 0.3
## Arrastre (px de 1080p) para llegar al 100 % de alcance de una habilidad.
const WHEEL_DRAG_PX: float = 180.0
## ATAQUE a < 6 m: soltar antes de esto = espada; seguir pulsando = ráfaga.
const FIRE_HOLD_S: float = 0.18
## Dos toques de BOOST dentro de esta ventana = dash (igual que Shift ×2 en PC).
const BOOST_DOUBLE_TAP_MS: int = 300
## Formas para el selector (FUSION = fusión ígnea del Kage-Pyro, no es una forma).
enum Form { ROBOT, VEHICLE, THIRD, FUSION }
## id → [forma del indicador, alcance (m), ancho/radio (m)]
const WHEEL_SPEC: Dictionary = {
	&"cannon": [SkillWheelButton.Shape.LINE, 40.0, 1.6],
	&"salvo": [SkillWheelButton.Shape.CIRCLE, 26.0, 6.0],
	&"boost": [SkillWheelButton.Shape.LINE, 12.0, 2.4],
	&"special": [SkillWheelButton.Shape.CONE, 10.0, 5.0],
}

var mecha: MechaController
var hud: HUD
var enabled: bool = false
var edit_mode: bool = false
## Contadores de gestos (pruebas y depuración).
var gesture_counts: Dictionary = {}

var _joy_index: int = -1
var _joy_origin: Vector2 = Vector2.ZERO
var _joy_pos: Vector2 = Vector2.ZERO
var _joy_vec: Vector2 = Vector2.ZERO
var _joy_edge_t: float = 0.0
var _sprinting: bool = false
var _look_index: int = -1
var _look_last: Vector2 = Vector2.ZERO
var _look_last_ms: int = 0
var _look_start: Vector2 = Vector2.ZERO
var _look_start_ms: int = 0
var _look_applied: Vector2 = Vector2.ZERO   # giro aplicado por este dedo (para deshacer un deslizamiento)
var _look_on_button: bool = false
var _last_tap_ms: int = -100000
var _last_tap_pos: Vector2 = Vector2.ZERO
var _button_touches: Dictionary = {}   # índice de toque → id de botón
var _buttons: Array[Dictionary] = []
var _pulses: Dictionary = {}           # acción → ticks de física hasta soltar
var _boost_ticks: int = 0
var _boost_dir: Vector2 = Vector2.ZERO
var _melee_hold: float = -1.0
var _melee_heavy: bool = false
var _draw_layer: Control
var _font: Font
# --- MOBA ---
var aim_indicator: AimIndicator
## Último resultado de una habilidad del abanico (pruebas y depuración).
var last_wheel: Dictionary = {}
var _wheels: Dictionary = {}           # id → SkillWheelButton
var _fire_pending: Dictionary = {}     # índice de toque → ms (ATAQUE a < 6 m: ¿toque = espada?)
var _boost_sprint_index: int = -1      # dedo que mantiene BOOST en tierra = correr rápido
var _boost_dash_index: int = -1        # 2.º toque de BOOST = dash (su soltar no hace nada)
var _boost_last_tap_ms: int = -100000  # 1.er toque corto de BOOST (espera el 2.º)
var _form_index: int = -1
var _form_start_ms: int = 0
var _form_start: Vector2 = Vector2.ZERO
var _form_cur: Vector2 = Vector2.ZERO
var _form_radial: bool = false
var _pending_form: int = -1
var _pending_form_t: float = 0.0
var _form_step_cd: float = 0.0
var _joy_bias: Vector2 = Vector2.ZERO  # MOBA: el aro del joystick nace lejos de los bordes de gestos
# --- Editor ---
var _edit_bar: PanelContainer
var _edit_label: Label
var _edit_size: HSlider
var _edit_opacity: HSlider
var _edit_selected: StringName = &""
var _edit_drag_index: int = -1
var _edit_drag_offset: Vector2 = Vector2.ZERO
var _edit_bar_right: bool = false
var _syncing_bar: bool = false
var _gui_touch: bool = false   # un dedo está usando la barra del editor (no interceptar su ratón emulado)

const MOVE_ACTIONS: Array[StringName] = [&"move_left", &"move_right", &"move_forward", &"move_back"]

## El de la partida (lo consultan el HUD y la pausa en cada cuadro).
static var current: TouchControls

func _enter_tree() -> void:
	current = self

func _exit_tree() -> void:
	if current == self:
		current = null

func _ready() -> void:
	layer = 12
	# Siempre activo: en pausa reenvía los toques al menú y permite el editor.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_font = ThemeDB.fallback_font
	_draw_layer = Control.new()
	_draw_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_draw_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_draw_layer.draw.connect(_on_draw)
	add_child(_draw_layer)
	_build_edit_bar()
	enabled = force_enabled or DisplayServer.is_touchscreen_available() \
		or OS.has_feature("web_android") or OS.has_feature("web_ios") or OS.has_feature("mobile")
	visible = enabled and Settings.touch_controls
	# Ajuste "Controles táctiles" del menú de pausa (p. ej. tablet con mando).
	Settings.changed.connect(func() -> void:
		visible = edit_mode or (enabled and Settings.touch_controls)
		_apply_assist())
	Input.joy_connection_changed.connect(_on_joy_connection)
	_bind.call_deferred()

func _bind() -> void:
	for p: Node in get_tree().get_nodes_in_group(&"player"):
		if int(p.get("player_index")) == 0:
			mecha = p as MechaController
	var root: Node = get_parent()
	hud = root.find_child("HUD", true, false) as HUD if root != null else null
	if mecha != null and aim_indicator == null and mecha.get_parent() != null:
		aim_indicator = AimIndicator.new()
		mecha.get_parent().add_child(aim_indicator)
	_connect_haptics()
	if enabled and not force_enabled and not Input.get_connected_joypads().is_empty():
		_hide_for_other_input()   # mando ya conectado: tocar la pantalla los vuelve a mostrar
	elif enabled:
		_apply_mobile_settings()

func _layout_cfg() -> TouchLayout:
	return Settings.touch_layout

## Ajustes de rendimiento y jugabilidad para celular.
func _apply_mobile_settings() -> void:
	# Escala 3D, MSAA, sombras y efectos los gestiona Settings (preajuste Medio por
	# defecto en táctil, ajustable desde el menú de pausa).
	get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	var director := get_parent().find_child("WaveDirector", true, false) as WaveDirector
	if director != null:
		director.hard_alive_cap = mini(director.hard_alive_cap, 24)
	_apply_assist()
	if hud != null:
		hud.set_touch_layout(true)

## Asistencia de apuntado del arma según el ajuste (0,5 = valores de antes).
func _apply_assist() -> void:
	if mecha == null or not enabled:
		return
	var w := mecha.get_node_or_null("WeaponSystem") as WeaponSystem
	if w == null:
		return
	var a: float = _layout_cfg().aim_assist
	if not w.has_meta(&"base_soft_corr"):
		w.set_meta(&"base_soft_corr", w.soft_max_correction_deg)
		w.set_meta(&"base_soft_cone", w.soft_lock_cone_deg)
	var base_corr: float = float(w.get_meta(&"base_soft_corr"))
	var base_cone: float = float(w.get_meta(&"base_soft_cone"))
	w.soft_max_correction_deg = maxf(base_corr, lerpf(base_corr, touch_aim_assist_deg * 2.0 - base_corr, a))
	w.soft_lock_cone_deg = maxf(base_cone, lerpf(base_cone, 19.0, a))

# =====================================================================
# Vibración (Android web): golpe, BREAK, purga y daño recibido
# =====================================================================
func _connect_haptics() -> void:
	var gfm: Node = get_tree().root.get_node_or_null("/root/GameFeelManager")
	if gfm != null:
		gfm.break_registered.connect(func(_p: Vector3, _big: bool) -> void: _vibrate(&"break"))
		gfm.player_damaged.connect(func(_a: float, _s: Vector3) -> void: _vibrate(&"damage"))
	if mecha == null:
		return
	var m := mecha.get_node_or_null("MeleeSystem") as MeleeSystem
	if m != null:
		m.hit_landed.connect(func(_t: Node3D, _d: float, broke: bool) -> void:
			if not broke:
				_vibrate(&"hit"))
	var w := mecha.get_node_or_null("WeaponSystem") as WeaponSystem
	if w != null:
		w.purged.connect(func(_h: float, _n: int) -> void: _vibrate(&"purge"))

## Solo vibra jugando en táctil (con mando o teclado no tiene sentido).
func _vibrate(kind: StringName) -> void:
	if enabled and visible:
		Haptics.pulse(kind)

# =====================================================================
# Diseño de botones (se recalcula con el tamaño de pantalla)
# =====================================================================
func _layout() -> void:
	layout_for(get_viewport().get_visible_rect().size)

func layout_for(s: Vector2) -> void:
	var P: Dictionary = _layout_cfg().resolve(s)
	var defs: Array[Dictionary] = [
		{"id": &"fire", "action": &"fire_primary", "label": "DISPARO", "hold": true, "look": true},
		{"id": &"melee", "action": &"melee", "label": "CORTE",
			"when": func() -> bool: return (edit_mode or _blade_mode()) and (mecha == null or (mecha.mode != MechaController.Mode.JET and not mecha.is_heli_form()))},
		{"id": &"heavy", "action": &"heavy", "label": "PESADO", "hold": true,
			"when": func() -> bool: return (edit_mode or _blade_mode()) and (mecha == null or (mecha.mode != MechaController.Mode.JET and not mecha.is_heli_form()))},
		{"id": &"burst", "action": &"burst", "label": "BURST",
			"when": func() -> bool: return mecha != null and mecha.burst >= mecha.burst_max},
		{"id": &"pause", "action": &"pause", "label": "II"},
		{"id": &"boost", "action": &"quick_boost", "label": "BOOST"},
		{"id": &"jump", "action": &"jump_ascend", "label": "SUBIR" if mecha != null and mecha.is_flying_form() else "SALTO", "hold": true},
		{"id": &"cannon", "action": &"fire_secondary", "label": "CAÑÓN", "hold": true},
		{"id": &"special", "action": &"special", "label": _special_short(),
			"when": func() -> bool: return mecha == null or not mecha.is_heli_form()},
		{"id": &"lock", "action": &"lock_on", "label": "FIJAR"},
		{"id": &"transform", "action": &"transform", "label": _transform_label(),
			"when": func() -> bool: return mecha != null and mecha.can_transform},
		{"id": &"descend", "action": &"descend", "label": "FRENO" if _ground_vehicle() else "BAJAR", "hold": true,
			"when": func() -> bool: return mecha != null and (mecha.is_flying_form() or mecha.is_ground_vehicle())},
		{"id": &"guardian", "action": &"guardian", "label": _guardian_label(),
			"when": func() -> bool: return mecha != null and ((mecha.has_guardian() and mecha.mode != MechaController.Mode.GUARDIAN)
				or (_has_fusion() and mecha.mode == MechaController.Mode.ROBOT))},
		# Etapa 3: salva aérea (con Temperatura ≥ 75 % el mismo botón purga).
		{"id": &"salvo", "action": &"salvo", "label": "SALVA"},
		{"id": &"swap", "action": &"swap_arms", "label": _swap_label(), "when": _can_swap},
		{"id": &"view", "action": &"view", "label": "CABINA"},
		{"id": &"hangar", "action": &"hangar", "label": "HANGAR",
			"when": func() -> bool: return _hangar_available()},
	]
	if _blade_mode():
		for d: Dictionary in defs:
			if d.id == &"cannon":
				d.label = "ESCUDO"
	if _layout_cfg().is_moba():
		defs = _moba_defs()
		defs.append({"id": &"pause", "action": &"pause", "label": "II"})
	_buttons = []
	for d: Dictionary in defs:
		var p: Dictionary = P.get(d.get("slot", d.id), {})
		if p.is_empty():
			continue
		d["pos"] = p.pos
		d["r"] = p.r
		_buttons.append(d)

func _blade_mode() -> bool:
	return mecha != null and mecha.loadout != null and mecha.loadout.blade_active() and not edit_mode

## El botón dice a qué equipo pasa.
func _swap_label() -> String:
	return "ARMAS" if _blade_mode() else "ESPADA"

func _can_swap() -> bool:
	return mecha != null and mecha.loadout != null and mecha.loadout.form_ok()

## Etiqueta corta de la habilidad de la forma actual (el botón dice QUÉ hace).
func _special_short() -> String:
	if mecha == null or mecha.chassis == null:
		return "ESPECIAL"
	return MoveList.special_short(mecha.chassis, int(mecha.mode))

## Tercer modo con su nombre (M-9: HELI).
func _guardian_label() -> String:
	if mecha == null or mecha.chassis == null:
		return "GUARDIÁN"
	if mecha.chassis.fusion_blade:   # Kage-Pyro: el botón del tercer modo es la fusión
		var m := mecha.get_node_or_null("MeleeSystem") as MeleeSystem
		return "FUSIÓN ON" if m != null and m.fusion_active else "FUSIÓN"
	return MoveList.third_short(mecha.chassis)

func _has_fusion() -> bool:
	return mecha != null and mecha.chassis != null and mecha.chassis.fusion_blade

func _transform_label() -> String:
	if mecha == null or mecha.chassis == null:
		return "TRANSF."
	return "ROBOT" if mecha.mode != MechaController.Mode.ROBOT else mecha.chassis.vehicle_name.left(10)

func _hangar_available() -> bool:
	if hud == null or hud.director == null:
		return false
	return hud.director.phase == WaveDirector.Phase.INTERMISSION and not hud.is_picker_open()

## Opacidad base por prioridad (1 = acción de combate, 0.6 = secundaria).
const SECONDARY_BUTTONS: Array[StringName] = [&"lock", &"pause", &"hangar", &"transform", &"view"]
static func button_emphasis(id: StringName) -> float:
	return 0.6 if SECONDARY_BUTTONS.has(id) else 1.0

## Pares de botones visibles que se solapan (pruebas de diseño en varias resoluciones).
func overlapping_buttons(include_hidden: bool = false) -> Array:
	var out: Array = []
	var vis: Array = _buttons.filter(func(b: Dictionary) -> bool: return include_hidden or _button_visible(b))
	for i: int in vis.size():
		for j: int in range(i + 1, vis.size()):
			var a: Dictionary = vis[i]
			var c: Dictionary = vis[j]
			if (a.pos as Vector2).distance_to(c.pos) < float(a.r) + float(c.r) - 1.0:
				out.append([a.id, c.id])
	return out

## Problemas de diseño para una pantalla: solapes, botones fuera de pantalla y
## botones encima de la pista del joystick (pruebas de 19,5:9, 20:9 y tablet).
func layout_problems(s: Vector2) -> Array:
	layout_for(s)
	var out: Array = overlapping_buttons(true)
	var hint: Vector2 = _layout_cfg().joystick_hint(s)
	for b: Dictionary in _buttons:
		var p: Vector2 = b.pos
		var r: float = b.r
		if p.x - r < 0.0 or p.y - r < 0.0 or p.x + r > s.x or p.y + r > s.y:
			out.append([b.id, &"fuera"])
		if p.distance_to(hint) < r + joystick_radius:
			out.append([b.id, &"joystick"])
	return out

func _button_visible(b: Dictionary) -> bool:
	return not b.has("when") or (b.when as Callable).call()

func _button_at(pos: Vector2, include_hidden: bool = false) -> Dictionary:
	for b: Dictionary in _buttons:
		if (include_hidden or _button_visible(b)) and pos.distance_to(b.pos) <= b.r * 1.12:
			return b
	return {}

func _px(v: float) -> float:
	return v * clampf(get_viewport().get_visible_rect().size.y / 1080.0, 0.6, 1.4)

# =====================================================================
# Entrada táctil
# =====================================================================
func _input(event: InputEvent) -> void:
	if guide_open:
		_guide_input(event)
		return
	if edit_mode:
		_edit_input(event)
		return
	if get_tree().paused:
		# Menú de pausa: sin emulación de ratón en el proyecto, los toques se
		# convierten aquí en clics para que botones y deslizadores respondan.
		if event is InputEventScreenTouch and not event.is_pressed() and _button_touches.has((event as InputEventScreenTouch).index):
			_button_touches.erase((event as InputEventScreenTouch).index)   # p. ej. el dedo que pulsó II
		_forward_to_gui(event)
		return
	if hud != null and (hud.is_hangar_screen_open() or hud.is_result_open()):
		if hud.is_result_open():
			_release_everything()   # el dedo que atacaba al caer el último enemigo
		_forward_to_gui(event)   # hangar GB4 (al inicio no hay pausa): toques = clics
		return
	if not Settings.touch_controls and not (hud != null and hud.is_picker_open()):
		return
	if event is InputEventScreenTouch:
		if not enabled:
			enabled = true
			visible = Settings.touch_controls
			_apply_mobile_settings()
		_on_touch(event as InputEventScreenTouch)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		_on_drag(event as InputEventScreenDrag)
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and (event as InputEventKey).keycode == KEY_BACK:
		pass   # "atrás" de Android no es un teclado: lo atiende PauseMenu
	elif enabled and not force_enabled and (event is InputEventKey or event is InputEventJoypadButton) and event.is_pressed():
		# Con teclado o mando se ocultan los controles táctiles.
		_hide_for_other_input()
	elif enabled and not force_enabled and event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.6:
		_hide_for_other_input()

func _hide_for_other_input() -> void:
	_release_everything()
	enabled = false
	visible = false
	if hud != null:
		hud.set_touch_layout(false)

## Al conectar un mando (Bluetooth) se ocultan los controles táctiles. Vuelven
## al tocar la pantalla.
func _on_joy_connection(_device: int, connected: bool) -> void:
	if connected and enabled and not force_enabled and not edit_mode:
		_hide_for_other_input()

func _forward_to_gui(event: InputEvent) -> void:
	if Input.is_emulating_mouse_from_touch():
		return
	# Los toques llegan en coordenadas del viewport (1920×1080 estirado), pero
	# Input.parse_input_event espera coordenadas de VENTANA y vuelve a aplicar el
	# estiramiento: sin convertir, el clic caía desplazado (más arriba/izquierda en
	# ventanas pequeñas, más abajo/derecha en 1440p/4K).
	var xf: Transform2D = get_viewport().get_final_transform()
	if event is InputEventScreenTouch and (event as InputEventScreenTouch).index == 0:
		var t := event as InputEventScreenTouch
		var wp: Vector2 = viewport_to_window(xf, t.position)
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		mb.pressed = t.pressed
		mb.position = wp
		mb.global_position = wp
		mb.button_mask = MOUSE_BUTTON_MASK_LEFT if t.pressed else 0
		# Mover el "puntero" antes del clic: los botones necesitan estar bajo el ratón.
		var mm := InputEventMouseMotion.new()
		mm.position = wp
		mm.global_position = wp
		Input.parse_input_event(mm)
		Input.parse_input_event(mb)
	elif event is InputEventScreenDrag and (event as InputEventScreenDrag).index == 0:
		var d := event as InputEventScreenDrag
		var wp2: Vector2 = viewport_to_window(xf, d.position)
		var m := InputEventMouseMotion.new()
		m.position = wp2
		m.global_position = wp2
		m.relative = xf.basis_xform(d.relative)
		m.button_mask = MOUSE_BUTTON_MASK_LEFT
		Input.parse_input_event(m)

## Coordenadas del viewport → ventana (inversa de lo que hace Viewport.push_input).
static func viewport_to_window(final_xf: Transform2D, p: Vector2) -> Vector2:
	return final_xf * p

func _on_touch(t: InputEventScreenTouch) -> void:
	_layout()
	var s: Vector2 = get_viewport().get_visible_rect().size
	if t.pressed:
		# Con el hangar o las cartas abiertas, un toque elige.
		if hud != null and hud.is_picker_open():
			hud.pick_at(t.position)
			return
		if hud != null and hud.coach != null and hud.coach.try_touch(t.position):
			return
		# Tocar la Temperatura en zona ámbar/roja = purga (sin botón extra).
		if hud != null and hud.try_touch_purge(t.position):
			_count(&"hud_purge")
			_vibrate(&"skill")
			return
		var b: Dictionary = _button_at(t.position)
		if not b.is_empty():
			_button_touches[t.index] = b.id
			if _layout_cfg().is_moba() and _moba_press(t.index, t.position, b):
				return
			Input.action_press(b.action)
			if b.id == &"melee":
				_melee_hold = 0.0
				_melee_heavy = false
			if b.get("look", false) and _look_index < 0:
				_start_look(t.index, t.position, true)
			return
		if _layout_cfg().in_joystick_zone(t.position, s) and _joy_index < 0:
			_joy_index = t.index
			_joy_origin = t.position
			_joy_bias = Vector2.ZERO
			if _layout_cfg().is_moba():
				_joy_origin = safe_joystick_origin(t.position, s)
				_joy_bias = t.position - _joy_origin
			_joy_pos = t.position
			_update_joystick()
		elif _look_index < 0:
			_start_look(t.index, t.position, false)
	else:
		if _button_touches.has(t.index):
			var id: StringName = _button_touches[t.index]
			_button_touches.erase(t.index)
			if _layout_cfg().is_moba() and _moba_release(t.index, id, t.position):
				_draw_layer.queue_redraw()
				return
			for b: Dictionary in _buttons:
				if b.id == id and not _action_held_by_other(b.action):
					Input.action_release(b.action)
			if id == &"melee":
				_end_melee_hold()
		if t.index == _joy_index:
			_joy_index = -1
			_joy_vec = Vector2.ZERO
			_set_sprint(false)
			if _boost_ticks <= 0:
				for a: StringName in MOVE_ACTIONS:
					Input.action_release(a)
		if t.index == _look_index:
			_end_look(t.position)
	_draw_layer.queue_redraw()

func _start_look(index: int, pos: Vector2, on_button: bool) -> void:
	_look_index = index
	_look_last = pos
	_look_start = pos
	_look_last_ms = Time.get_ticks_msec()
	_look_start_ms = _look_last_ms
	_look_applied = Vector2.ZERO
	_look_on_button = on_button

## Al soltar el dedo de mirar: ¿fue un deslizamiento rápido (boost) o un toque?
func _end_look(pos: Vector2) -> void:
	_look_index = -1
	if _look_on_button:
		return
	var now: int = Time.get_ticks_msec()
	var dur: int = now - _look_start_ms
	var move: Vector2 = pos - _look_start
	# MOBA: tocar un enemigo en pantalla lo fija (jefe o blanco concreto).
	if _layout_cfg().is_moba() and dur <= TAP_MAX_MS and move.length() <= _px(TAP_MAX_MOVE_PX) and tap_lock_at(pos):
		_last_tap_ms = -100000
		return
	if not _layout_cfg().gestures:
		return
	if dur <= SWIPE_MAX_MS and move.length() >= _px(SWIPE_MIN_PX):
		# Deslizar = Quick Boost hacia esa dirección; se deshace el giro de cámara
		# que hizo el dedo durante el gesto.
		if mecha != null:
			mecha.camera_rig.apply_look_delta(-_look_applied)
		_trigger_boost(move.normalized())
		return
	if dur <= TAP_MAX_MS and move.length() <= _px(TAP_MAX_MOVE_PX):
		if now - _last_tap_ms <= DOUBLE_TAP_MS and pos.distance_to(_last_tap_pos) <= _px(DOUBLE_TAP_DIST_PX):
			_last_tap_ms = -100000
			_pulse(&"lock_on", 2)
			_count(&"double_tap_lock")
		else:
			_last_tap_ms = now
			_last_tap_pos = pos

func _trigger_boost(dir: Vector2) -> void:
	_boost_dir = dir
	_boost_ticks = 3
	_set_axis(&"move_left", &"move_right", dir.x)
	_set_axis(&"move_forward", &"move_back", dir.y)
	Input.action_press(&"quick_boost")
	_count(&"swipe_boost")

func _count(kind: StringName) -> void:
	gesture_counts[kind] = int(gesture_counts.get(kind, 0)) + 1

func _pulse(action: StringName, ticks: int) -> void:
	Input.action_press(action)
	_pulses[action] = ticks

func _end_melee_hold() -> void:
	if _melee_heavy:
		Input.action_release(&"heavy")
	_melee_heavy = false
	_melee_hold = -1.0

func _action_held_by_other(action: StringName) -> bool:
	for id: Variant in _button_touches.values():
		for b: Dictionary in _buttons:
			if b.id == id and b.action == action:
				return true
	return false

func _on_drag(d: InputEventScreenDrag) -> void:
	if _layout_cfg().is_moba():
		_moba_drag(d.index, d.position)
	if d.index == _joy_index:
		_joy_pos = d.position
		_update_joystick()
	if d.index == _look_index and mecha != null:
		var delta: Vector2 = d.position - _look_last
		var now: int = Time.get_ticks_msec()
		var dt: float = maxf(float(now - _look_last_ms) / 1000.0, 1.0 / 120.0)
		_look_last = d.position
		_look_last_ms = now
		var rad: Vector2 = look_delta_to_radians(delta, delta.length() / dt)
		_look_applied += rad
		mecha.camera_rig.apply_look_delta(rad)
	_draw_layer.queue_redraw()

## Píxeles de arrastre → radianes: sensibilidad X/Y, aceleración por velocidad
## del dedo y "fricción" de la asistencia cuando el punto de mira está sobre un blanco.
func look_delta_to_radians(delta: Vector2, speed_px_s: float) -> Vector2:
	var L: TouchLayout = _layout_cfg()
	var fast: float = clampf((speed_px_s - _px(600.0)) / _px(1400.0), 0.0, 1.5)
	var accel: float = 1.0 + L.look_accel * fast
	var friction: float = 1.0 - 0.35 * L.aim_assist if _crosshair_on_target() else 1.0
	return Vector2(delta.x * L.look_sens_x, delta.y * L.look_sens_y) * look_sensitivity * accel * friction

func _soft_target() -> Node3D:
	if mecha == null:
		return null
	var w := mecha.get_node_or_null("WeaponSystem") as WeaponSystem
	if w == null or not is_instance_valid(w.target) or is_instance_valid(mecha.camera_rig.lock_target):
		return null
	return w.target

func _crosshair_on_target() -> bool:
	var t: Node3D = _soft_target()
	if t == null:
		return false
	var cam: Camera3D = mecha.camera_rig.camera
	if cam == null or cam.is_position_behind(t.global_position):
		return false
	var s: Vector2 = get_viewport().get_visible_rect().size
	return cam.unproject_position(t.global_position).distance_to(s * 0.5) < s.y * 0.12

func _update_joystick() -> void:
	var L: TouchLayout = _layout_cfg()
	var travel: float = joystick_radius / clampf(L.joy_sensitivity, 0.5, 2.0)
	var v: Vector2 = (_joy_pos - _joy_bias - _joy_origin) / travel
	if v.length() > 1.0:
		_joy_origin = _joy_pos - _joy_bias - v.normalized() * travel  # el centro sigue al dedo
		v = v.normalized()
	var raw: float = v.length()
	if raw < L.deadzone:
		v = Vector2.ZERO
	else:
		# Reescala tras la zona muerta: sin salto al salir de ella.
		v = v.normalized() * clampf(inverse_lerp(L.deadzone, 1.0, raw), 0.0, 1.0)
	_joy_vec = v
	if raw < SPRINT_EDGE - 0.12:
		_joy_edge_t = 0.0
		_set_sprint(false)
	if _boost_ticks > 0:
		return
	_set_axis(&"move_left", &"move_right", v.x)
	_set_axis(&"move_forward", &"move_back", v.y)

func joystick_vector() -> Vector2:
	return _joy_vec

func is_sprinting() -> bool:
	return _sprinting

func _set_sprint(on: bool) -> void:
	_sprinting = on
	if mecha != null:
		mecha.touch_sprint = on or _boost_sprint_index >= 0

func _set_axis(neg: StringName, pos: StringName, value: float) -> void:
	if value > 0.0:
		Input.action_release(neg)
		Input.action_press(pos, value)
	elif value < 0.0:
		Input.action_release(pos)
		Input.action_press(neg, -value)
	else:
		Input.action_release(neg)
		Input.action_release(pos)

func _release_everything() -> void:
	for b: Dictionary in _buttons:
		Input.action_release(b.action)
	for a: StringName in MOVE_ACTIONS:
		Input.action_release(a)
	Input.action_release(&"heavy")
	Input.action_release(&"quick_boost")
	for a: StringName in _pulses:
		Input.action_release(a)
	_pulses.clear()
	_button_touches.clear()
	_joy_index = -1
	_look_index = -1
	_joy_vec = Vector2.ZERO
	_boost_ticks = 0
	_melee_hold = -1.0
	_melee_heavy = false
	_set_sprint(false)
	_moba_reset()

func _physics_process(_delta: float) -> void:
	if get_tree().paused:
		return
	# Pulsos cortos (doble toque → fijar).
	for a: StringName in _pulses.keys():
		_pulses[a] = int(_pulses[a]) - 1
		if int(_pulses[a]) <= 0:
			_pulses.erase(a)
			Input.action_release(a)
	_step_pending_form(_delta)
	# Boost por deslizamiento: se mantiene la dirección unos ticks y se restaura el joystick.
	if _boost_ticks > 0:
		_boost_ticks -= 1
		if _boost_ticks == 0:
			Input.action_release(&"quick_boost")
			_set_axis(&"move_left", &"move_right", _joy_vec.x)
			_set_axis(&"move_forward", &"move_back", _joy_vec.y)

func _process(delta: float) -> void:
	if edit_mode:
		_draw_layer.queue_redraw()
		return
	if get_tree().paused or not enabled or guide_open:
		return
	var real_dt: float = minf(delta / maxf(Engine.time_scale, 0.001), 0.1)
	# Mantener ESPADA = pesado cargado.
	if _melee_hold >= 0.0:
		_melee_hold += real_dt
		if _melee_hold >= HOLD_TO_CHARGE and not _melee_heavy and (_layout_cfg().gestures or _layout_cfg().is_moba()):
			_melee_heavy = true
			Input.action_press(&"heavy")
			_count(&"hold_charge")
	# Sprint: pulgar en el borde del joystick un instante.
	if _joy_index >= 0 and _layout_cfg().sprint_edge:
		var raw: float = (_joy_pos - _joy_bias - _joy_origin).length() / (joystick_radius / clampf(_layout_cfg().joy_sensitivity, 0.5, 2.0))
		if raw >= SPRINT_EDGE:
			_joy_edge_t += real_dt
			if _joy_edge_t >= SPRINT_DELAY and not _sprinting:
				_set_sprint(true)
	if _layout_cfg().is_moba():
		_moba_process()
	# Asistencia suave: disparando con el dedo, la cámara se acerca al blanco suave.
	if _button_touches.values().has(&"fire"):
		_aim_magnet(real_dt)
	_draw_layer.queue_redraw()

func _aim_magnet(dt: float) -> void:
	var t: Node3D = _soft_target()
	var a: float = _layout_cfg().aim_assist
	if t == null or a <= 0.0:
		return
	var rig: CameraRig = mecha.camera_rig
	var to: Vector3 = t.global_position - rig.camera.global_position
	if to.length() < 1.0:
		return
	var desired: float = atan2(-to.x, -to.z)
	var diff: float = wrapf(desired - rig.yaw, -PI, PI)
	if absf(diff) > deg_to_rad(20.0):
		return
	rig.yaw += clampf(diff, -1.0, 1.0) * (1.0 - exp(-2.5 * a * dt))

# =====================================================================
# Editor de botones (Pausa → Ajustes → Controles → Editar botones)
# =====================================================================
func begin_edit() -> void:
	_release_everything()
	edit_mode = true
	visible = true
	_edit_selected = &"fire"
	_layout()
	_place_edit_bar()
	_edit_bar.visible = true
	_sync_edit_bar()

func end_edit() -> void:
	if not edit_mode:
		return
	edit_mode = false
	_edit_drag_index = -1
	_edit_bar.visible = false
	Settings.save_touch_layout()
	visible = enabled and Settings.touch_controls
	edit_finished.emit()

func edit_selected() -> StringName:
	return _edit_selected

func _edit_input(event: InputEvent) -> void:
	var pos: Vector2
	var pressed: bool
	var index: int = 0
	if event is InputEventScreenTouch:
		pos = (event as InputEventScreenTouch).position
		pressed = (event as InputEventScreenTouch).pressed
		index = (event as InputEventScreenTouch).index
	elif event is InputEventScreenDrag:
		_edit_drag((event as InputEventScreenDrag).index, (event as InputEventScreenDrag).position)
		if _edit_drag_index < 0:
			_forward_to_gui(event)
		return
	elif event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT \
			and not _gui_touch and (_edit_drag_index == 100 or ((event as InputEventMouseButton).pressed
			and not _edit_bar.get_global_rect().has_point((event as InputEventMouseButton).position))):
		# Ratón en PC: igual que un dedo (fuera de la barra del editor).
		pos = (event as InputEventMouseButton).position
		pressed = (event as InputEventMouseButton).pressed
		index = 100
	elif event is InputEventMouseMotion and _edit_drag_index == 100:
		_edit_drag(100, (event as InputEventMouseMotion).position)
		return
	elif event.is_action_pressed(InputSetup.PAUSE):
		end_edit()
		return
	else:
		return
	if pressed and _edit_bar.visible and _edit_bar.get_global_rect().has_point(pos):
		_gui_touch = index != 100
		_forward_to_gui(event)
		return
	if pressed:
		_layout()
		var b: Dictionary = _button_at(pos, true)
		if not b.is_empty():
			_edit_selected = b.id
			_edit_drag_index = index
			_edit_drag_offset = pos - (b.pos as Vector2)
			_sync_edit_bar()
	elif index == _edit_drag_index:
		_edit_drag_index = -1
	elif index == 0:
		_gui_touch = false
		_forward_to_gui(event)
	get_viewport().set_input_as_handled()

func _edit_drag(index: int, pos: Vector2) -> void:
	if index != _edit_drag_index or _edit_selected == &"":
		return
	var s: Vector2 = get_viewport().get_visible_rect().size
	_layout()
	var r: float = 0.0
	for b: Dictionary in _buttons:
		if b.id == _edit_selected:
			r = b.r
	var p: Vector2 = pos - _edit_drag_offset
	p.x = clampf(p.x, r, s.x - r)
	p.y = clampf(p.y, r, s.y - r)
	_layout_cfg().set_button_pos(_edit_selected, p, s)
	_draw_layer.queue_redraw()

## Mueve un botón en el editor (API usada por las pruebas y por el arrastre).
func edit_move(id: StringName, pos: Vector2) -> void:
	_layout_cfg().set_button_pos(id, pos, get_viewport().get_visible_rect().size)

func _build_edit_bar() -> void:
	_edit_bar = PanelContainer.new()
	_edit_bar.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.06, 0.09, 0.92)
	sb.border_color = Color(0.55, 0.92, 1.0)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(14)
	_edit_bar.add_theme_stylebox_override(&"panel", sb)
	add_child(_edit_bar)
	var v := VBoxContainer.new()
	v.add_theme_constant_override(&"separation", 8)
	_edit_bar.add_child(v)
	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override(&"separation", 10)
	v.add_child(row1)
	_edit_label = Label.new()
	_edit_label.custom_minimum_size = Vector2(250, 0)
	_edit_label.add_theme_font_size_override(&"font_size", 20)
	_edit_label.add_theme_color_override(&"font_color", Color(0.55, 0.92, 1.0))
	row1.add_child(_edit_label)
	for spec: Array in [["Restablecer", _edit_reset], ["Lado", _edit_swap_side], ["Listo", end_edit]]:
		var b := Button.new()
		b.text = spec[0]
		b.custom_minimum_size = Vector2(130, 52)
		b.add_theme_font_size_override(&"font_size", 20)
		b.pressed.connect(spec[1])
		row1.add_child(b)
	_edit_size = _edit_slider(v, "Tamaño", 0.6, 1.6, 0.05, func(x: float) -> void:
		if not _syncing_bar and _edit_selected != &"":
			_layout_cfg().set_button_scale(_edit_selected, x))
	_edit_opacity = _edit_slider(v, "Opacidad (todos)", 0.25, 1.0, 0.05, func(x: float) -> void:
		if not _syncing_bar:
			_layout_cfg().opacity = x)

func _edit_slider(parent: Node, text: String, lo: float, hi: float, step: float, cb: Callable) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 12)
	parent.add_child(row)
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(200, 0)
	l.add_theme_font_size_override(&"font_size", 18)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.custom_minimum_size = Vector2(420, 40)
	s.value_changed.connect(cb)
	row.add_child(s)
	return s

func _sync_edit_bar() -> void:
	_syncing_bar = true
	var nm: String = String(_edit_selected).to_upper()
	for b: Dictionary in _buttons:
		if b.id == _edit_selected:
			nm = String(b.label)
	_edit_label.text = "Editando: %s" % nm
	_edit_size.value = _layout_cfg().button_scale(_edit_selected)
	_edit_opacity.value = _layout_cfg().opacity
	_syncing_bar = false

func _edit_reset() -> void:
	_layout_cfg().apply_preset(_layout_cfg().preset)
	_sync_edit_bar()

func _edit_swap_side() -> void:
	_edit_bar_right = not _edit_bar_right
	_place_edit_bar()

## La barra va en el lado contrario al grupo de botones (arriba).
func _place_edit_bar() -> void:
	var s: Vector2 = get_viewport().get_visible_rect().size
	var right: bool = _edit_bar_right != _layout_cfg().is_lefty()
	_edit_bar.reset_size()
	var w: float = maxf(_edit_bar.get_combined_minimum_size().x, 680.0)
	_edit_bar.size = Vector2(w, _edit_bar.get_combined_minimum_size().y)
	_edit_bar.position = Vector2(s.x - w - 24.0 if right else 24.0, 24.0)

# =====================================================================
# Dibujo
# =====================================================================
## Fondos y anillos van en `_base` (la capa); arcos, líneas e íconos en `_lines`, una capa hija: cada
## una sale en una o dos llamadas de dibujo. En la guía y el editor todo va en la misma, en orden.
var _base: RID
var _lines: RID
var _lines_item: RID

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _lines_item.is_valid():
		RenderingServer.free_rid(_lines_item)

func _on_draw() -> void:
	_base = _draw_layer.get_canvas_item()
	if not _lines_item.is_valid():
		_lines_item = RenderingServer.canvas_item_create()
		RenderingServer.canvas_item_set_parent(_lines_item, _base)
	RenderingServer.canvas_item_clear(_lines_item)
	_lines = _base if edit_mode or guide_open else _lines_item
	if edit_mode:
		_draw_editor()
		return
	if not enabled or (hud != null and hud.is_picker_open()):
		return
	_layout()
	var ci := _draw_layer
	if guide_open:
		_draw_guide(ci)
		return
	var op: float = _layout_cfg().opacity
	if _joy_index >= 0:
		var travel: float = joystick_radius / clampf(_layout_cfg().joy_sensitivity, 0.5, 2.0)
		var jc := Color(1.0, 0.8, 0.3) if _sprinting else Color(0.5, 0.91, 1.0)
		HudDraw.round_shape(_base, HudDraw.DISC, _joy_origin, travel, Color(jc, 0.10 * op))
		HudDraw.round_shape(_base, HudDraw.THICK if _sprinting else HudDraw.THIN, _joy_origin, travel, Color(jc, (0.75 if _sprinting else 0.45) * op))
		var dz: float = _layout_cfg().deadzone * travel
		if dz > 2.0:
			HudDraw.round_shape(_base, HudDraw.THIN, _joy_origin, dz, Color(jc, 0.25 * op))
		var knob: Vector2 = _joy_origin + (_joy_pos - _joy_bias - _joy_origin).limit_length(travel)
		HudDraw.round_shape(_base, HudDraw.DISC, knob, travel * 0.42, Color(jc, 0.45 * op))
		if _sprinting:
			_text(ci, _joy_origin + Vector2(0, -travel - 18.0), "SPRINT", 18, Color(jc, 0.9 * op))
	else:
		var s: Vector2 = get_viewport().get_visible_rect().size
		var hint: Vector2 = _layout_cfg().joystick_hint(s)
		HudDraw.round_shape(_base, HudDraw.THIN, hint, joystick_radius, Color(0.5, 0.91, 1.0, 0.18 * op))
		_text(ci, hint, "MOVER", 18, Color(0.5, 0.91, 1.0, 0.4 * op))
	var held: Array = _button_touches.values()
	for b: Dictionary in _buttons:
		if _button_visible(b):
			_draw_button(ci, b, held.has(b.id), op)
	if _layout_cfg().is_moba():
		_draw_moba_overlay(ci, op)

# =====================================================================
# Guía de botones: juego en pausa, cada botón con un número y su explicación
# =====================================================================
var guide_open: bool = false
var _guide_ms: int = 0
var _guide_end_frame: int = -1
var _guide_paused: bool = false

func begin_guide() -> void:
	if guide_open:
		return
	_release_everything()
	guide_open = true
	_guide_ms = _now_ms()
	_guide_paused = get_tree().paused
	if not NetSession.blocks_pause():
		get_tree().paused = true
	_draw_layer.queue_redraw()

func end_guide() -> void:
	if not guide_open:
		return
	guide_open = false
	_guide_end_frame = Engine.get_process_frames()
	get_tree().paused = _guide_paused
	_draw_layer.queue_redraw()
	guide_finished.emit()

## La pausa no debe reaccionar a la pulsación que cierra la guía.
func guide_blocks_input() -> bool:
	return guide_open or Engine.get_process_frames() - _guide_end_frame <= 1

func _guide_input(event: InputEvent) -> void:
	get_viewport().set_input_as_handled()
	if event.is_pressed() and not event.is_echo() and not (event is InputEventMouseMotion) \
			and _now_ms() - _guide_ms > 400:   # el toque que la abrió no la cierra
		end_guide()

## Filas de la guía: [número, posición del botón, nombre, qué hace].
func guide_rows() -> Array:
	_layout()
	var c: ChassisData = mecha.chassis if mecha != null else null
	var form: int = int(mecha.mode) if mecha != null else 0
	var out: Array = [[1, _layout_cfg().joystick_hint(get_viewport().get_visible_rect().size), "JOYSTICK", MoveList.touch_help(&"joystick", c, form)]]
	for b: Dictionary in _buttons:
		if _button_visible(b):
			out.append([out.size() + 1, b.pos + Vector2(-0.72, -0.72) * float(b.r), "PAUSA" if b.id == &"pause" else String(b.label), MoveList.touch_help(b.id, c, form)])
	return out

func _draw_guide(ci: Control) -> void:
	var s: Vector2 = get_viewport().get_visible_rect().size
	ci.draw_rect(Rect2(Vector2.ZERO, s), Color(0.0, 0.02, 0.05, 0.62))
	ci.draw_arc(_layout_cfg().joystick_hint(s), joystick_radius, 0.0, TAU, 48, Color(0.5, 0.91, 1.0, 0.7), 3.0, true)
	for b: Dictionary in _buttons:
		if _button_visible(b):
			_draw_button(ci, b, false, 1.0)
	var rows: Array = guide_rows()
	var box: Rect2 = guide_box(rows.size())
	var u: float = box.size.x / GUIDE_W
	var row_h: float = 50.0 * u
	ci.draw_rect(box, Color(0.02, 0.06, 0.09, 0.94))
	ci.draw_rect(Rect2(box.position, Vector2(box.size.x, 3.0)), Color(0.5, 0.91, 1.0))
	_text(ci, box.position + Vector2(box.size.x * 0.5, 34.0 * u), "QUÉ HACE CADA BOTÓN", int(28 * u), Color(0.5, 0.91, 1.0))
	for r: Array in rows:
		var y: float = box.position.y + 70.0 * u + (int(r[0]) - 1) * row_h
		_badge(ci, Vector2(box.position.x + 40.0 * u, y + row_h * 0.5), r[0], u)
		var base: float = y + row_h * 0.5 + 8.0 * u
		ci.draw_string(_font, Vector2(box.position.x + 76.0 * u, base), r[2], HORIZONTAL_ALIGNMENT_LEFT, 160.0 * u, int(21 * u), Color(1.0, 0.86, 0.45))
		ci.draw_string(_font, Vector2(box.position.x + 240.0 * u, base), r[3], HORIZONTAL_ALIGNMENT_LEFT, -1, _fit_font(r[3], box.size.x - 262.0 * u, int(20 * u)), Color(0.92, 0.97, 1.0))
		_badge(ci, r[1], r[0], _px(1.0))
	_text(ci, Vector2(box.get_center().x, box.end.y - 30.0 * u), "Toca la pantalla para jugar", int(22 * u), Color(0.5, 0.91, 1.0))

## Cuadro de la guía: pegado al grupo de botones por el lado libre, sin tapar ninguno.
## En pantallas casi cuadradas (tablet) el cuadro y sus letras se encogen juntos.
const GUIDE_W: float = 790.0

func guide_box(n: int) -> Rect2:
	var s: Vector2 = get_viewport().get_visible_rect().size
	var lefty: bool = _layout_cfg().is_lefty()
	var edge: float = 0.0 if lefty else s.x
	for b: Dictionary in _buttons:
		if b.id == &"pause" or not _button_visible(b) or (b.pos as Vector2).y + float(b.r) < _px(150.0):
			continue
		edge = maxf(edge, b.pos.x + float(b.r) + _px(34.0)) if lefty else minf(edge, b.pos.x - float(b.r) - _px(34.0))
	var room: float = (s.x - edge if lefty else edge) - 16.0
	var tall: float = n * 50.0 + 130.0
	var k: float = minf(minf(_px(1.0), room / GUIDE_W), (s.y - _px(140.0)) / tall)
	var box := Vector2(GUIDE_W, tall) * k
	return Rect2(Vector2(edge if lefty else edge - box.x, maxf((s.y - box.y) * 0.5, _px(120.0))), box)

## Tamaño de letra para que el texto entre entero (nombres largos de habilidad).
func _fit_font(text: String, width: float, fs: int) -> int:
	var w: float = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	return fs if w <= width else int(fs * width / w)

func _badge(ci: Control, c: Vector2, n: int, u: float) -> void:
	ci.draw_circle(c, 18.0 * u, Color(1.0, 0.82, 0.35))
	var t: String = str(n)
	var fs: int = int(21 * u)
	var w: float = _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	ci.draw_string(_font, c + Vector2(-w * 0.5, fs * 0.36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.05, 0.07, 0.1))

func _draw_editor() -> void:
	_layout()
	var ci := _draw_layer
	var s: Vector2 = get_viewport().get_visible_rect().size
	ci.draw_rect(Rect2(Vector2.ZERO, s), Color(0.0, 0.02, 0.05, 0.45))
	var hint: Vector2 = _layout_cfg().joystick_hint(s)
	ci.draw_arc(hint, joystick_radius, 0.0, TAU, 48, Color(0.5, 0.91, 1.0, 0.5), 3.0, true)
	_text(ci, hint, "JOYSTICK", 18, Color(0.5, 0.91, 1.0, 0.8))
	_text(ci, Vector2(s.x * 0.5, s.y - 40.0), "Arrastra un botón para moverlo · elige su tamaño arriba · Listo para guardar", 20, Color(0.88, 0.95, 1.0, 0.9))
	var problems: Array = overlapping_buttons(true)
	for b: Dictionary in _buttons:
		var sel: bool = b.id == _edit_selected
		_draw_button(ci, b, sel, _layout_cfg().opacity)
		var clash: bool = problems.any(func(p: Array) -> bool: return p.has(b.id))
		var col := Color(1.0, 0.35, 0.3) if clash else (Color(1.0, 0.85, 0.3) if sel else Color(0.5, 0.91, 1.0, 0.5))
		ci.draw_arc(b.pos, float(b.r) + 8.0, 0.0, TAU, 40, col, 3.0 if sel else 1.5, true)

func _button_color(b: Dictionary) -> Color:
	match b.id:
		&"fire":
			return Color(1.0, 0.62, 0.24)
		&"melee", &"heavy", &"special":
			return Color(0.45, 1.0, 0.6)
		&"burst":
			return Color(1.0, 0.85, 0.3)
		&"salvo":
			return Color(1.0, 0.72, 0.35)
	return Color(0.5, 0.91, 1.0)

func _draw_button(ci: Control, b: Dictionary, pressed: bool, op: float) -> void:
	var col: Color = _button_color(b)
	# Jerarquía: los secundarios (fijar, pausa, bajar, hangar) quedan atenuados; BURST
	# listo late para que se vea sin buscarlo.
	var dim: float = (1.0 if pressed else button_emphasis(b.id)) * op
	var c: Vector2 = b.pos
	var r: float = float(b.r) * (0.93 if pressed else 1.0)   # se "hunde" al pulsar
	var ready_ratio: float = 1.0
	var w := mecha.get_node_or_null("WeaponSystem") as WeaponSystem if mecha != null else null
	if b.id == &"salvo" and w != null and not edit_mode:
		# El botón dice lo que hará: SALVA o PURGA (naranja que late en zona de purga).
		if not (_layout_cfg().is_moba() and not w.can_purge()):
			b.label = w.salvo_label()
		if w.can_purge():
			col = Color(1.0, 0.5, 0.15) if w.heat_zone() == 1 else Color(1.0, 0.25, 0.2)
			if not pressed:
				HudDraw.round_shape(_base, HudDraw.THIN, c, r + 6.0 + 4.0 * sin(Time.get_ticks_msec() * 0.012), Color(col, 0.6 * op))
		else:
			ready_ratio = w.salvo_ready_ratio()
	if b.id == &"burst" and not pressed:
		HudDraw.round_shape(_base, HudDraw.THIN, c, r + 6.0 + 4.0 * sin(Time.get_ticks_msec() * 0.008), Color(col, 0.5 * op))
	if b.id == &"special" and mecha != null and not edit_mode:
		ready_ratio = _special_ratio()
		if _layout_cfg().is_moba():
			# DEFINITIVA: anillo exterior = carga del Full Burst; dorado y latiendo al 100 %.
			var br: float = clampf(mecha.burst / maxf(mecha.burst_max, 1.0), 0.0, 1.0)
			var bc := Color(1.0, 0.85, 0.3)
			HudDraw.arc(_lines, c, r + 7.0, -PI * 0.5, -PI * 0.5 + TAU * br, 24, Color(bc, 0.85 * op), 4.0)
			if br >= 1.0 and not pressed:
				HudDraw.round_shape(_base, HudDraw.THIN, c, r + 12.0 + 3.0 * sin(Time.get_ticks_msec() * 0.008), Color(bc, 0.5 * op))
			if _ult_state_active():
				col = Color(1.0, 0.35, 0.25)
	if b.id == &"cannon" and w != null and not edit_mode and _layout_cfg().is_moba():
		ready_ratio = w.secondary_ready_ratio()
	if b.id == &"boost" and mecha != null and not edit_mode:
		ready_ratio = clampf(mecha.energy / maxf(mecha.max_energy, 1.0), 0.0, 1.0)
		if mecha.energy < mecha.boost_cost():
			col = Color(0.5, 0.55, 0.6)
	if b.id == &"heavy" and _melee_heavy:
		pressed = true
	# Fondo + borde (más grueso y brillante al pulsar).
	HudDraw.round_shape(_base, HudDraw.DISC, c, r, Color(0.02, 0.06, 0.09, (0.55 if not pressed else 0.82) * dim))
	if pressed:
		HudDraw.round_shape(_base, HudDraw.DISC, c, r * 0.82, Color(col, 0.18 * dim))
	HudDraw.round_shape(_base, HudDraw.THICK if pressed else HudDraw.THIN, c, r, Color(col, (0.95 if pressed else 0.6) * dim))
	if ready_ratio < 1.0:
		HudDraw.arc(_lines, c, r - 6.0, -PI * 0.5, -PI * 0.5 + TAU * ready_ratio, 24, Color(col, 0.9 * dim), 5.0)
	# Ícono arriba, nombre corto abajo.
	var icol := Color(col, (1.0 if pressed else 0.85) * maxf(dim, 0.7))
	_draw_icon(ci, b.id, c - Vector2(0, r * 0.16), r * 0.34, icol)
	var fs: int = int(clampf(r * 0.2, 11.0, 20.0))
	_text(ci, c + Vector2(0, r * 0.5), b.label, fs, Color(col, (0.95 if pressed else 0.8) * maxf(dim, 0.75)))

func _special_ratio() -> float:
	if mecha.mode == MechaController.Mode.JET:
		var ab := mecha.get_node_or_null("VehicleAbility") as VehicleAbility
		return ab.ready_ratio() if ab != null else 1.0
	var melee := mecha.get_node_or_null("MeleeSystem") as MeleeSystem
	if melee != null and melee.data != null and melee.special_cooldown > 0.0:
		return 1.0 - melee.special_cooldown / maxf(melee.data.special_cooldown * melee.special_cooldown_mult, 0.01)
	return 1.0

## Íconos vectoriales simples (sin texturas: no suman descargas ni draw calls 3D).
func _draw_icon(ci: Control, id: StringName, c: Vector2, s: float, col: Color) -> void:
	var w: float = maxf(s * 0.16, 2.0)
	match id:
		&"fire":   # retícula
			HudDraw.round_shape(_base, HudDraw.THICK, c, s * 0.7, col)
			for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				HudDraw.line(_lines, c + d * s * 0.35, c + d * s * 1.05, col, w)
		&"melee":  # hoja diagonal con guarda
			HudDraw.line(_lines, c + Vector2(-s, s), c + Vector2(s, -s), col, w * 1.3)
			HudDraw.line(_lines, c + Vector2(-s * 0.85, s * 0.25), c + Vector2(-s * 0.25, s * 0.85), col, w)
		&"heavy":  # dos hojas cruzadas
			HudDraw.line(_lines, c + Vector2(-s, s), c + Vector2(s, -s), col, w * 1.5)
			HudDraw.line(_lines, c + Vector2(-s, -s), c + Vector2(s, s), col, w * 1.5)
		&"boost":  # doble cheurón
			for o: float in [-0.35, 0.35]:
				HudDraw.path(_lines, PackedVector2Array([c + Vector2(o * s - s * 0.3, -s * 0.7), c + Vector2(o * s + s * 0.35, 0), c + Vector2(o * s - s * 0.3, s * 0.7)]), col, w)
		&"jump", &"vertical":   # flecha arriba (SALTO / SUBIR)
			HudDraw.line(_lines, c + Vector2(0, s), c + Vector2(0, -s * 0.8), col, w)
			HudDraw.path(_lines, PackedVector2Array([c + Vector2(-s * 0.6, -s * 0.2), c + Vector2(0, -s * 0.85), c + Vector2(s * 0.6, -s * 0.2)]), col, w)
		&"swap" when _blade_mode():   # vuelve a las armas: rifle de perfil
			HudDraw.line(_lines, c + Vector2(-s, -s * 0.2), c + Vector2(s, -s * 0.2), col, w * 1.5)
			HudDraw.line(_lines, c + Vector2(-s * 0.35, -s * 0.2), c + Vector2(-s * 0.6, s * 0.6), col, w * 1.3)
			HudDraw.line(_lines, c + Vector2(s * 0.15, -s * 0.2), c + Vector2(s * 0.15, s * 0.35), col, w)
		&"swap":   # pasa a espada y escudo: hoja con guarda
			HudDraw.line(_lines, c + Vector2(-s * 0.55, s * 0.55), c + Vector2(s, -s), col, w * 1.4)
			HudDraw.line(_lines, c + Vector2(-s * 0.8, s * 0.1), c + Vector2(-s * 0.1, s * 0.8), col, w * 1.2)
			HudDraw.line(_lines, c + Vector2(-s * 0.55, s * 0.55), c + Vector2(-s, s), col, w * 1.2)
		&"shield":   # escudo alargado
			var k: PackedVector2Array = [c + Vector2(0, -s), c + Vector2(s * 0.7, -s * 0.65), c + Vector2(s * 0.6, s * 0.3), c + Vector2(0, s),
				c + Vector2(-s * 0.6, s * 0.3), c + Vector2(-s * 0.7, -s * 0.65), c + Vector2(0, -s)]
			HudDraw.path(_lines, k, col, w)
			HudDraw.poly(_lines, k.slice(0, 6), Color(col, col.a * 0.35))
		&"view":   # visor de cabina
			HudDraw.path(_lines, PackedVector2Array([c + Vector2(-s, -s * 0.6), c + Vector2(s, -s * 0.6), c + Vector2(s * 0.8, s * 0.45), c + Vector2(-s * 0.8, s * 0.45), c + Vector2(-s, -s * 0.6)]), col, w)
			HudDraw.line(_lines, c + Vector2(-s, s * 0.85), c + Vector2(s, s * 0.85), col, w)
		&"descend":
			HudDraw.line(_lines, c + Vector2(0, -s), c + Vector2(0, s * 0.8), col, w)
			HudDraw.path(_lines, PackedVector2Array([c + Vector2(-s * 0.6, s * 0.2), c + Vector2(0, s * 0.85), c + Vector2(s * 0.6, s * 0.2)]), col, w)
		&"cannon": # proyectil grande
			HudDraw.round_shape(_base, HudDraw.DISC, c + Vector2(-s * 0.25, 0), s * 0.45, col)
			HudDraw.line(_lines, c + Vector2(s * 0.2, 0), c + Vector2(s, 0), col, w * 1.4)
		&"special":  # estrella de 4 puntas
			var pts := PackedVector2Array()
			for i: int in 8:
				var a: float = TAU * i / 8.0 - PI * 0.5
				pts.append(c + Vector2(cos(a), sin(a)) * (s if i % 2 == 0 else s * 0.35))
			HudDraw.shape(_lines, &"estrella", pts, col)
		&"lock":   # corchetes de fijación
			for sx: float in [-1.0, 1.0]:
				for sy: float in [-1.0, 1.0]:
					var k := c + Vector2(sx, sy) * s * 0.8
					HudDraw.line(_lines, k, k - Vector2(sx, 0) * s * 0.45, col, w)
					HudDraw.line(_lines, k, k - Vector2(0, sy) * s * 0.45, col, w)
			HudDraw.round_shape(_base, HudDraw.DISC, c, s * 0.15, col)
		&"transform":  # flechas en ciclo
			HudDraw.arc(_lines, c, s * 0.75, -PI * 0.9, PI * 0.1, 16, col, w)
			HudDraw.arc(_lines, c, s * 0.75, PI * 0.1 + PI * 0.1, PI * 1.0, 16, col, w)
			HudDraw.line(_lines, c + Vector2(s * 0.75, 0), c + Vector2(s * 0.45, -s * 0.3), col, w)
		&"guardian":  # escudo
			HudDraw.path(_lines, PackedVector2Array([c + Vector2(-s * 0.75, -s * 0.7), c + Vector2(s * 0.75, -s * 0.7), c + Vector2(s * 0.65, s * 0.15),
				c + Vector2(0, s), c + Vector2(-s * 0.65, s * 0.15), c + Vector2(-s * 0.75, -s * 0.7)]), col, w)
		&"salvo":  # tres misiles hacia arriba
			for o: float in [-0.6, 0.0, 0.6]:
				HudDraw.line(_lines, c + Vector2(o * s, s * 0.8), c + Vector2(o * s, -s * 0.4), col, w)
				HudDraw.round_shape(_base, HudDraw.DISC, c + Vector2(o * s, -s * 0.55), w * 0.9, col)
		&"burst":  # rayo
			HudDraw.shape(_lines, &"rayo", PackedVector2Array([c + Vector2(s * 0.2, -s), c + Vector2(-s * 0.55, s * 0.15), c + Vector2(-s * 0.05, s * 0.15),
				c + Vector2(-s * 0.2, s), c + Vector2(s * 0.55, -s * 0.15), c + Vector2(s * 0.05, -s * 0.15)]), col)
		&"pause":
			ci.draw_rect(Rect2(c + Vector2(-s * 0.5, -s * 0.6), Vector2(s * 0.3, s * 1.2)), col)
			ci.draw_rect(Rect2(c + Vector2(s * 0.2, -s * 0.6), Vector2(s * 0.3, s * 1.2)), col)
		&"hangar":  # casa/hangar
			HudDraw.path(_lines, PackedVector2Array([c + Vector2(-s, s * 0.8), c + Vector2(-s, -s * 0.1), c + Vector2(0, -s * 0.8), c + Vector2(s, -s * 0.1), c + Vector2(s, s * 0.8)]), col, w)

func _text(ci: Control, center: Vector2, text: String, size: int, col: Color) -> void:
	if text == "II":
		return   # la pausa ya lleva su ícono
	var w: float = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	ci.draw_string_outline(_font, center + Vector2(-w * 0.5, size * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0, 0, 0, 0.7 * col.a))
	ci.draw_string(_font, center + Vector2(-w * 0.5, size * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)

# =====================================================================
# Esquema MOBA (estilo Wild Rift)
# =====================================================================
## Botones del preset MOBA. El abanico (wheel) solo pulsa su acción al soltar.
func _moba_defs() -> Array[Dictionary]:
	var ctx: Dictionary = moba_context()
	var no_blade := func() -> bool: return mecha != null and (mecha.mode == MechaController.Mode.JET or mecha.is_heli_form())
	# En el editor se muestra siempre la distribución de tierra.
	var fly: bool = _flying() and not edit_mode
	var melee_slot: StringName = &"melee_air" if fly and not _layout_cfg().custom.has(&"melee") else &"melee"
	var defs: Array[Dictionary] = [
		{"id": &"fire", "action": &"fire_primary", "label": "ATAQUE", "hold": true, "look": true},
		# E19: el golpe solo existe con espada y escudo; con dos armas, ESPADA es el botón que cambia.
		{"id": &"melee", "slot": melee_slot, "action": &"melee", "label": "CORTE",
			"when": func() -> bool: return not no_blade.call() and (edit_mode or _blade_mode())},
		{"id": &"shield", "slot": &"cannon", "action": &"fire_secondary", "label": "ESCUDO", "hold": true, "look": true} if _blade_mode()
			else {"id": &"cannon", "action": &"fire_secondary", "label": ctx.cannon, "wheel": true},
		{"id": &"swap", "action": &"swap_arms", "label": _swap_label(), "when": _can_swap},
		{"id": &"view", "action": &"view", "label": "CABINA"},
		{"id": &"salvo", "action": &"salvo", "label": ctx.salvo, "wheel": true},
		{"id": &"boost", "action": &"quick_boost", "label": ctx.boost, "wheel": true},
		{"id": &"special", "action": ctx.ult_action, "label": ctx.ult, "wheel": true},
		{"id": &"lock", "action": &"lock_on", "label": "BLANCO"},
		# Mismo botón para despegar del suelo y ganar altura: SALTO en tierra, SUBIR en vuelo.
		# En vuelo, arrastrar el pulgar desde SUBIR o BAJAR también gira la cámara.
		{"id": &"vertical", "action": &"jump_ascend", "label": "SUBIR" if fly else "SALTO", "hold": true, "look": fly},
		{"id": &"transform", "action": &"transform", "label": _form_name(_current_form()),
			"when": func() -> bool: return form_options().size() > 1},
		{"id": &"hangar", "action": &"hangar", "label": "HANGAR",
			"when": func() -> bool: return _hangar_available()},
	]
	if fly:
		defs.append({"id": &"descend", "action": &"descend", "label": "BAJAR", "hold": true, "look": true})
	elif _ground_vehicle() and not edit_mode:
		# Moto, camión, jeep, acorazado: freno de mano donde a pie está ESPADA.
		defs.append({"id": &"descend", "action": &"descend", "label": "FRENO", "hold": true, "look": true})
	return defs

## Contexto del abanico según la forma: etiquetas y acción de la DEFINITIVA.
## form: &"robot" | &"vehicle" | &"flight" | &"heli".
func moba_context() -> Dictionary:
	var form: StringName = &"robot"
	if mecha != null:
		if mecha.is_heli_form():
			form = &"heli"
		elif mecha.is_flying_form():
			form = &"flight"
		elif mecha.mode == MechaController.Mode.JET:
			form = &"vehicle"
	var w := mecha.get_node_or_null("WeaponSystem") as WeaponSystem if mecha != null else null
	var salvo: String = w.salvo_name() if w != null else "SALVA"
	if form == &"flight" or form == &"heli":
		salvo = "SHURIKEN" if salvo == "SHURIKEN" else "S. AÉREA"
	var boost: String = {&"robot": "BOOST", &"vehicle": "TURBO", &"flight": "IMPULSO", &"heli": "IMPULSO"}[form]
	var ult_action: StringName = _ult_action(false)
	var ult: String = "BURST" if ult_action == &"burst" else _special_short()
	return {"form": form, "cannon": "CAÑÓN", "salvo": salvo, "boost": boost, "ult": ult, "ult_action": ult_action}

func _wheel(id: StringName) -> SkillWheelButton:
	if not _wheels.has(id):
		var spec: Array = WHEEL_SPEC.get(id, [SkillWheelButton.Shape.LINE, 20.0, 2.0])
		var w := SkillWheelButton.new(id, spec[0], spec[1], spec[2])
		w.hold_s = ULT_HOLD_S if id == &"special" else 0.3
		_wheels[id] = w
	return _wheels[id]

func wheel(id: StringName) -> SkillWheelButton:
	return _wheel(id)

func _now_ms() -> int:
	return Time.get_ticks_msec()

## ¿Hay un enemigo a menos de AUTO_MELEE_RANGE y la forma tiene espada?
func auto_melee_ready() -> bool:
	if mecha == null or mecha.mode == MechaController.Mode.JET or mecha.is_heli_form():
		return false
	if mecha.get_node_or_null("MeleeSystem") == null or not mecha.can_swing():
		return false
	for e: Node3D in EnemyRegistry.near(get_tree(), mecha.global_position, AUTO_MELEE_RANGE):
		if not is_instance_valid(e) or (e.has_method(&"is_targetable") and not e.call(&"is_targetable")):
			continue
		if e.global_position.distance_to(mecha.global_position) <= AUTO_MELEE_RANGE:
			return true
	return false

## Pulsar un botón en MOBA. true = gestionado (no se pulsa la acción todavía).
func _moba_press(index: int, pos: Vector2, b: Dictionary) -> bool:
	match b.id:
		&"fire":
			if not auto_melee_ready():
				return false
			# Cerca: toque corto = espada; mantener o arrastrar = ráfaga, igual que lejos.
			_fire_pending[index] = _now_ms()
			if _look_index < 0:
				_start_look(index, pos, true)
			return true
		&"transform":
			_form_index = index
			_form_start_ms = _now_ms()
			_form_start = pos
			_form_cur = pos
			_form_radial = false
			return true
		&"lock":
			var ws := mecha.get_node_or_null("WeaponSystem") as WeaponSystem if mecha != null else null
			if ws != null:
				ws.cycle_lock()
				_count(&"lock_cycle")
			return true
	if b.id == &"boost" and _now_ms() - _boost_last_tap_ms <= BOOST_DOUBLE_TAP_MS:
		# Segundo toque: dash al instante hacia el joystick (o al frente).
		_boost_last_tap_ms = -100000
		_boost_dash_index = index
		_pulse(&"quick_boost", 2)
		_count(&"boost_double")
		_vibrate(&"skill")
		last_wheel = {"id": &"boost", "result": SkillWheelButton.Result.TAP, "action": &"quick_boost"}
		return true
	if b.get("wheel", false):
		var w: SkillWheelButton = _wheel(b.id)
		w.center = b.pos
		w.radius = b.r
		w.max_drag_px = _px(WHEEL_DRAG_PX)
		w.tap_move_px = _px(TAP_MAX_MOVE_PX)
		w.press(index, pos, _now_ms())
		_vibrate(&"skill")
		return true
	return false

func _moba_drag(index: int, pos: Vector2) -> void:
	var cz: Dictionary = _layout_cfg().cancel_zone(get_viewport().get_visible_rect().size)
	for w: SkillWheelButton in _wheels.values():
		if w.touch_index == index:
			var was: bool = w.is_aiming()
			w.drag(index, pos, cz.pos, cz.r)
			if w.is_aiming() and not was:
				_vibrate(&"skill")
				if index == _boost_sprint_index:
					_stop_boost_sprint()
	if _fire_pending.has(index) and pos.distance_to(_look_start) > _px(TAP_MAX_MOVE_PX):
		_commit_fire(index)
	if index == _form_index:
		_form_cur = pos
		if pos.distance_to(_form_start) > _px(TAP_MAX_MOVE_PX):
			_form_radial = true

func _commit_fire(index: int) -> void:
	_fire_pending.erase(index)
	Input.action_press(&"fire_primary")
	_count(&"fire_explicit")

func _moba_process() -> void:
	var now: int = _now_ms()
	for idx: int in _fire_pending.keys():
		if now - int(_fire_pending[idx]) >= int(FIRE_HOLD_S * 1000.0):
			_commit_fire(idx)
	var bw: SkillWheelButton = _wheels.get(&"boost")
	# SALVA mantenida sin arrastrar: marca enemigos; al soltar se reparten los misiles.
	var sw: SkillWheelButton = _wheels.get(&"salvo")
	var ws := mecha.get_node_or_null("WeaponSystem") as WeaponSystem if mecha != null else null
	if ws != null:
		ws.touch_layout = true   # un solo pulgar para ráfaga y cañón: el fuego doble entra solo
	if sw != null and ws != null:
		if sw.is_held_long(now):
			ws.touch_mark = not ws.can_purge()
		elif sw.is_aiming() and ws.touch_mark:
			ws.clear_marks()   # pasó a apuntar a mano
	if bw != null and bw.is_held_long(now) and _boost_sprint_index < 0:
		# Mantener BOOST = ir más rápido en todas las formas. En vuelo la altura va en SUBIR y BAJAR.
		_boost_sprint_index = bw.touch_index
		if mecha != null:
			mecha.touch_sprint = true
		_count(&"hold_sprint")
	if _form_index >= 0 and not _form_radial and now - _form_start_ms >= int(FORM_HOLD_S * 1000.0):
		_form_radial = true
		_vibrate(&"skill")
	_update_indicator()

func _stop_boost_sprint() -> void:
	_boost_sprint_index = -1
	if mecha != null:
		mecha.touch_sprint = _sprinting

func _flying() -> bool:
	return mecha != null and mecha.is_flying_form()

func _ground_vehicle() -> bool:
	return mecha != null and mecha.is_ground_vehicle()

## Soltar en MOBA. true = gestionado.
func _moba_release(index: int, id: StringName, pos: Vector2) -> bool:
	match id:
		&"vertical", &"descend":
			# Aunque la forma cambie con el dedo puesto, la acción no queda pegada.
			Input.action_release(&"jump_ascend" if id == &"vertical" else &"descend")
			if index == _look_index:
				_look_index = -1
			return true
		&"fire":
			if _fire_pending.has(index):
				_fire_pending.erase(index)
				_pulse(&"melee", 3)
				_count(&"auto_melee")
				if index == _look_index:
					_look_index = -1
				return true
			return false
		&"transform":
			if index == _form_index:
				var f: int = _radial_pick(pos) if _form_radial else next_cycle_form()
				_form_index = -1
				_form_radial = false
				if f >= 0:
					request_form(f)
			return true
		&"lock":
			return true
	if index == _boost_dash_index:
		_boost_dash_index = -1
		return true
	if not _wheels.has(id) or (_wheels[id] as SkillWheelButton).touch_index != index:
		return false
	var w: SkillWheelButton = _wheels[id]
	var cz: Dictionary = _layout_cfg().cancel_zone(get_viewport().get_visible_rect().size)
	var res: Dictionary = w.release(index, pos, _now_ms(), cz.pos, cz.r)
	if aim_indicator != null:
		aim_indicator.hide_aim()
	if index == _boost_sprint_index:
		_stop_boost_sprint()
		last_wheel = {"id": id, "result": SkillWheelButton.Result.HOLD, "action": &"sprint"}
		return true
	_wheel_fire(id, res)
	return true

func _wheel_fire(id: StringName, res: Dictionary) -> void:
	var result: int = res.result
	last_wheel = {"id": id, "result": result, "action": &""}
	match result:
		SkillWheelButton.Result.CANCEL:
			_count(&"wheel_cancel")
			return
		SkillWheelButton.Result.AIM:
			var dir: Vector3 = SkillWheelButton.screen_to_world(res.dir, mecha.camera_rig.get_yaw_basis()) if mecha != null else Vector3.ZERO
			last_wheel["world_dir"] = dir
			_count(&"wheel_aim")
			_wheel_action(id, true, res.dir, dir, float(res.strength), false)
		SkillWheelButton.Result.HOLD:
			_count(&"wheel_hold")
			_wheel_action(id, false, Vector2.ZERO, Vector3.ZERO, 0.0, true)
		_:
			_count(&"wheel_tap")
			_wheel_action(id, false, Vector2.ZERO, Vector3.ZERO, 0.0, false)

func _wheel_action(id: StringName, aimed: bool, screen_dir: Vector2, dir: Vector3, strength: float, hold: bool) -> void:
	var ws := mecha.get_node_or_null("WeaponSystem") as WeaponSystem if mecha != null else null
	var spec: Array = WHEEL_SPEC.get(id, [0, 20.0, 2.0])
	var action: StringName = &""
	match id:
		&"cannon":
			action = &"fire_secondary"
			if aimed and ws != null:
				ws.set_aim_override(dir, 10)
			_pulse(action, 4)
		&"salvo":
			action = &"salvo"
			if hold and ws != null and ws.touch_mark:
				ws.touch_mark = false   # WeaponSystem lanza al ver el botón suelto
				last_wheel["action"] = action
				return
			if aimed and ws != null:
				ws.set_aim_override(dir, 16, lerpf(6.0, float(spec[1]), strength))
			_pulse(action, 2)
		&"boost":
			if aimed:
				action = &"quick_boost"
				_trigger_boost(screen_dir)   # arrastrar = dash hacia el arrastre
			else:
				# Un toque no hace nada: espera el 2.º toque (dash). Así no sale un dash sin querer.
				_boost_last_tap_ms = _now_ms()
		&"special":
			action = _ult_action(hold)
			if aimed and mecha != null:
				# El especial sale hacia donde se arrastró: el mecha y la cámara miran allí.
				mecha.camera_rig.yaw = atan2(-dir.x, -dir.z)
				if ws != null:
					ws.set_aim_override(dir, 10)
			_pulse(action, 3)
	last_wheel["action"] = action

## Acción de la DEFINITIVA. Prioridad:
##  · Mantener quieta ≥ ULT_HOLD_S → Full Burst (si está al 100 %).
##  · Toque/arrastre → especial del chasis (Berserker, Infierno carmesí, habilidad del
##    vehículo…) si está listo; si no lo está y el Full Burst está al 100 % → Full Burst.
##  · Helicóptero (sin especial) → Full Burst.
func _ult_action(hold: bool) -> StringName:
	if mecha == null:
		return &"special"
	var burst_ok: bool = mecha.can_full_burst()
	if hold and burst_ok:
		return &"burst"
	if special_available():
		return &"special"
	if burst_ok or mecha.is_heli_form():
		return &"burst"
	return &"special"

func special_available() -> bool:
	if mecha == null or mecha.is_heli_form():
		return false
	if mecha.mode == MechaController.Mode.JET:
		var ab := mecha.get_node_or_null("VehicleAbility") as VehicleAbility
		return ab != null and ab.can_use()
	var m := mecha.get_node_or_null("MeleeSystem") as MeleeSystem
	return m != null and m.can_special()

## Berserker / Infierno carmesí activos: la DEFINITIVA cambia de color.
func _ult_state_active() -> bool:
	if mecha == null:
		return false
	var m := mecha.get_node_or_null("MeleeSystem") as MeleeSystem
	if m == null:
		return false
	return m.is_berserk() or bool(m.get(&"_inferno_active"))

func _update_indicator() -> void:
	if aim_indicator == null or mecha == null:
		return
	for w: SkillWheelButton in _wheels.values():
		if w.is_aiming():
			var v: Vector2 = w.aim_vector()
			var dir: Vector3 = SkillWheelButton.screen_to_world(v.normalized(), mecha.camera_rig.get_yaw_basis())
			var length: float = w.range_m
			if w.shape == SkillWheelButton.Shape.CIRCLE:
				length = lerpf(6.0, w.range_m, v.length())
			var col := Color(1.0, 0.3, 0.25, 0.7) if w.over_cancel else Color(0.5, 0.91, 1.0, 0.6)
			aim_indicator.show_aim(w.shape, mecha.global_position, dir, length, w.area_m, col)
			return
	if aim_indicator.visible:
		aim_indicator.hide_aim()

## Centro del aro del joystick, lejos de los bordes de gestos del sistema.
func safe_joystick_origin(pos: Vector2, s: Vector2) -> Vector2:
	var travel: float = joystick_radius / clampf(_layout_cfg().joy_sensitivity, 0.5, 2.0)
	var m: float = TouchLayout.safe_edge(s) + travel
	return Vector2(clampf(pos.x, m, s.x - m), clampf(pos.y, m, s.y - m))

## Tocar un enemigo en pantalla lo fija. true si fijó uno.
func tap_lock_at(pos: Vector2) -> bool:
	if mecha == null or mecha.camera_rig == null or mecha.camera_rig.camera == null:
		return false
	var ws := mecha.get_node_or_null("WeaponSystem") as WeaponSystem
	if ws == null:
		return false
	var cam: Camera3D = mecha.camera_rig.camera
	var s: Vector2 = get_viewport().get_visible_rect().size
	var best: Node3D = null
	var best_d: float = s.y * 0.08
	for e: Node3D in EnemyRegistry.all(get_tree()):
		if not is_instance_valid(e) or cam.is_position_behind(e.global_position):
			continue
		var p: Vector3 = e.call(&"get_aim_point") if e.has_method(&"get_aim_point") else e.global_position
		var d: float = cam.unproject_position(p).distance_to(pos)
		if d < best_d:
			best_d = d
			best = e
	if best != null and ws.lock_onto(best):
		_count(&"tap_lock")
		_vibrate(&"skill")
		return true
	return false

# --- Selector de forma ---
func form_options() -> Array[int]:
	var out: Array[int] = [Form.ROBOT]
	if mecha == null or mecha.chassis == null:
		return out
	if mecha.can_transform and mecha.jet_form != null:
		out.append(Form.VEHICLE)
	if mecha.has_guardian():
		out.append(Form.THIRD)
	if _has_fusion():
		out.append(Form.FUSION)
	return out

func _current_form() -> int:
	if mecha == null:
		return Form.ROBOT
	match mecha.mode:
		MechaController.Mode.JET:
			return Form.VEHICLE
		MechaController.Mode.GUARDIAN:
			return Form.THIRD
	return Form.ROBOT

func _form_name(f: int) -> String:
	if mecha == null or mecha.chassis == null:
		return "FORMA"
	match f:
		Form.VEHICLE:
			return mecha.chassis.vehicle_name.left(9)
		Form.THIRD:
			return _guardian_label()
		Form.FUSION:
			var m := mecha.get_node_or_null("MeleeSystem") as MeleeSystem
			return "FUSIÓN ON" if m != null and m.fusion_active else "FUSIÓN"
	return "ROBOT"

## Toque rápido: siguiente forma del ciclo (la fusión no es una forma).
func next_cycle_form() -> int:
	var cyc: Array[int] = form_options().filter(func(f: int) -> bool: return f != Form.FUSION)
	if cyc.size() < 2:
		return -1
	var i: int = cyc.find(_current_form())
	return cyc[(i + 1) % cyc.size()]

## Posiciones del mini selector radial (en abanico hacia el centro de la pantalla).
func form_radial_positions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var tb: Dictionary = {}
	for b: Dictionary in _buttons:
		if b.id == &"transform":
			tb = b
	if tb.is_empty():
		return out
	var opts: Array[int] = form_options()
	var n: int = opts.size()
	var lefty: bool = _layout_cfg().is_lefty()
	var r: float = float(tb.r)
	for i: int in n:
		var t: float = 0.5 if n == 1 else float(i) / float(n - 1)
		# Arriba (a medida) se abre hacia abajo; en la mitad derecha, hacia la izquierda y
		# arriba para no tapar el arco de habilidades; en la izquierda, hacia la derecha.
		var view: Vector2 = get_viewport().get_visible_rect().size
		var top: bool = (tb.pos as Vector2).y < view.y * 0.35
		var right: bool = not top and (tb.pos as Vector2).x > view.x * 0.5
		var a: float = deg_to_rad(lerpf(150.0, 30.0, t) if top else (lerpf(-190.0, -80.0, t) if right else lerpf(-100.0, -10.0, t)))
		var v := Vector2(cos(a), sin(a))
		if lefty:
			v.x = -v.x
		out.append({"form": opts[i], "pos": (tb.pos as Vector2) + v * r * (3.0 if top or right else 2.3), "r": r * (1.1 if top else (0.9 if right else 0.8))})
	return out

func _radial_pick(pos: Vector2) -> int:
	var best: int = -1
	var best_d: float = INF
	for o: Dictionary in form_radial_positions():
		var d: float = (o.pos as Vector2).distance_to(pos)
		if d < float(o.r) * 1.5 and d < best_d:
			best_d = d
			best = o.form
	return best

## Pide una forma: Robot / Vehículo / 3.ª forma (o fusión del Kage). Encadena los
## pasos necesarios (p. ej. Heli → Robot → Jeep) sin más toques.
func request_form(f: int) -> void:
	_count(&"form_select")
	if f == Form.FUSION:
		if mecha != null and mecha.mode == MechaController.Mode.ROBOT:
			_pulse(&"guardian", 2)
		else:
			_pending_form = Form.ROBOT
			_pending_form_t = 3.0
		return
	if f == _current_form():
		return
	_pending_form = f
	_pending_form_t = 3.0
	_form_step_cd = 0.0

func pending_form() -> int:
	return _pending_form

func _step_pending_form(delta: float) -> void:
	if _pending_form < 0 or mecha == null:
		return
	_pending_form_t -= delta
	_form_step_cd -= delta
	if _pending_form_t <= 0.0 or _current_form() == _pending_form:
		_pending_form = -1
		return
	if _form_step_cd > 0.0 or mecha.state_machine.current_name() == &"Transform" \
			or _pulses.has(&"transform") or _pulses.has(&"guardian"):
		return
	if _pending_form == Form.THIRD:
		_pulse(&"guardian", 2)
	else:
		_pulse(&"transform", 2)   # Robot ↔ vehículo; desde la 3.ª forma vuelve a Robot
	_form_step_cd = 0.25

func _moba_reset() -> void:
	for w: SkillWheelButton in _wheels.values():
		w.reset()
	_fire_pending.clear()
	_boost_dash_index = -1
	_boost_last_tap_ms = -100000
	if _boost_sprint_index >= 0:
		_boost_sprint_index = -1
		if mecha != null:
			mecha.touch_sprint = false
	_form_index = -1
	_form_radial = false
	_joy_bias = Vector2.ZERO
	if aim_indicator != null:
		aim_indicator.hide_aim()

func _draw_moba_overlay(ci: Control, op: float) -> void:
	var s: Vector2 = get_viewport().get_visible_rect().size
	var aiming: SkillWheelButton = null
	for w: SkillWheelButton in _wheels.values():
		if w.is_aiming():
			aiming = w
	if aiming != null:
		# Palanca de apuntado sobre el botón y zona "X" de cancelar.
		var v: Vector2 = aiming.aim_vector()
		var knob: Vector2 = aiming.center + v * aiming.radius * 1.6
		var col := Color(1.0, 0.35, 0.3) if aiming.over_cancel else Color(0.5, 0.91, 1.0)
		HudDraw.round_shape(_base, HudDraw.THIN, aiming.center, aiming.radius * 1.6, Color(col, 0.35 * op))
		HudDraw.line(_lines, aiming.center, knob, Color(col, 0.6 * op), 3.0)
		HudDraw.round_shape(_base, HudDraw.DISC, knob, aiming.radius * 0.45, Color(col, 0.55 * op))
		var cz: Dictionary = _layout_cfg().cancel_zone(s)
		var cc := Color(1.0, 0.3, 0.25)
		var cr: float = float(cz.r)
		HudDraw.round_shape(_base, HudDraw.DISC, cz.pos, cr, Color(cc, (0.45 if aiming.over_cancel else 0.18) * op))
		HudDraw.round_shape(_base, HudDraw.THIN, cz.pos, cr, Color(cc, 0.9 * op))
		var k: float = cr * 0.4
		HudDraw.line(_lines, cz.pos + Vector2(-k, -k), cz.pos + Vector2(k, k), Color(cc, 0.95 * op), 5.0)
		HudDraw.line(_lines, cz.pos + Vector2(-k, k), cz.pos + Vector2(k, -k), Color(cc, 0.95 * op), 5.0)
		_text(ci, cz.pos + Vector2(0, cr + 18.0), "CANCELAR", 16, Color(cc, 0.9 * op))
	if _form_radial and _form_index >= 0:
		var pick: int = _radial_pick(_form_cur)
		var cur: int = _current_form()
		for o: Dictionary in form_radial_positions():
			var on: bool = o.form == pick
			var fc := Color(1.0, 0.85, 0.3) if on else (Color(0.45, 1.0, 0.6) if o.form == cur else Color(0.5, 0.91, 1.0))
			HudDraw.round_shape(_base, HudDraw.DISC, o.pos, o.r, Color(0.02, 0.06, 0.09, 0.8 * op))
			HudDraw.round_shape(_base, HudDraw.THICK if on else HudDraw.THIN, o.pos, o.r, Color(fc, 0.95 * op))
			_text(ci, o.pos, _form_name(o.form), int(clampf(float(o.r) * 0.3, 11.0, 18.0)), Color(fc, op))
