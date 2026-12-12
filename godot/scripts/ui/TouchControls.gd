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
## Pulsa las mismas acciones del Input Map (Input.action_press), así que el
## mecha, los estados y las armas no cambian.

signal edit_finished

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
		{"id": &"melee", "action": &"melee", "label": "ESPADA",
			"when": func() -> bool: return mecha == null or (mecha.mode != MechaController.Mode.JET and not mecha.is_heli_form())},
		{"id": &"heavy", "action": &"heavy", "label": "PESADO", "hold": true,
			"when": func() -> bool: return mecha == null or (mecha.mode != MechaController.Mode.JET and not mecha.is_heli_form())},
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
		{"id": &"descend", "action": &"descend", "label": "BAJAR", "hold": true,
			"when": func() -> bool: return mecha != null and mecha.is_flying_form()},
		{"id": &"guardian", "action": &"guardian", "label": _guardian_label(),
			"when": func() -> bool: return mecha != null and ((mecha.has_guardian() and mecha.mode != MechaController.Mode.GUARDIAN)
				or (_has_fusion() and mecha.mode == MechaController.Mode.ROBOT))},
		# Etapa 3: salva aérea (con Temperatura ≥ 75 % el mismo botón purga).
		{"id": &"salvo", "action": &"salvo", "label": "SALVA"},
		{"id": &"hangar", "action": &"hangar", "label": "HANGAR",
			"when": func() -> bool: return _hangar_available()},
	]
	_buttons = []
	for d: Dictionary in defs:
		var p: Dictionary = P.get(d.id, {})
		if p.is_empty():
			continue
		d["pos"] = p.pos
		d["r"] = p.r
		_buttons.append(d)

## Etiqueta corta de la habilidad de la forma actual (el botón dice QUÉ hace).
func _special_short() -> String:
	if mecha == null or mecha.chassis == null:
		return "ESPECIAL"
	var n: String = mecha.chassis.vehicle_special_name if mecha.mode == MechaController.Mode.JET else ""
	if n == "":
		var m := mecha.get_node_or_null("MeleeSystem") as MeleeSystem
		n = m.data.special_name if m != null and m.data != null else "ESPECIAL"
	return n.get_slice(" ", n.get_slice_count(" ") - 1).to_upper().left(10)

## Tercer modo con su nombre (M-9: HELI).
func _guardian_label() -> String:
	if mecha == null or mecha.chassis == null:
		return "GUARDIÁN"
	if mecha.chassis.fusion_blade:   # Kage-Pyro: el botón del tercer modo es la fusión
		var m := mecha.get_node_or_null("MeleeSystem") as MeleeSystem
		return "FUSIÓN ON" if m != null and m.fusion_active else "FUSIÓN"
	var n: String = mecha.chassis.guardian_name
	return "HELI" if n == "HELICÓPTERO" else n.left(9)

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
const SECONDARY_BUTTONS: Array[StringName] = [&"lock", &"pause", &"descend", &"hangar"]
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
	if hud != null and hud.is_hangar_screen_open():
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
	if event is InputEventScreenTouch and (event as InputEventScreenTouch).index == 0:
		var t := event as InputEventScreenTouch
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		mb.pressed = t.pressed
		mb.position = t.position
		mb.global_position = t.position
		mb.button_mask = MOUSE_BUTTON_MASK_LEFT if t.pressed else 0
		# Mover el "puntero" antes del clic: los botones necesitan estar bajo el ratón.
		var mm := InputEventMouseMotion.new()
		mm.position = t.position
		mm.global_position = t.position
		Input.parse_input_event(mm)
		Input.parse_input_event(mb)
	elif event is InputEventScreenDrag and (event as InputEventScreenDrag).index == 0:
		var d := event as InputEventScreenDrag
		var m := InputEventMouseMotion.new()
		m.position = d.position
		m.global_position = d.position
		m.relative = d.relative
		m.button_mask = MOUSE_BUTTON_MASK_LEFT
		Input.parse_input_event(m)

func _on_touch(t: InputEventScreenTouch) -> void:
	_layout()
	var s: Vector2 = get_viewport().get_visible_rect().size
	if t.pressed:
		# Con el hangar o las cartas abiertas, un toque elige.
		if hud != null and hud.is_picker_open():
			hud.pick_at(t.position)
			return
		var b: Dictionary = _button_at(t.position)
		if not b.is_empty():
			_button_touches[t.index] = b.id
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
			_joy_pos = t.position
			_update_joystick()
		elif _look_index < 0:
			_start_look(t.index, t.position, false)
	else:
		if _button_touches.has(t.index):
			var id: StringName = _button_touches[t.index]
			_button_touches.erase(t.index)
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
	if _look_on_button or not _layout_cfg().gestures:
		return
	var now: int = Time.get_ticks_msec()
	var dur: int = now - _look_start_ms
	var move: Vector2 = pos - _look_start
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
	var v: Vector2 = (_joy_pos - _joy_origin) / travel
	if v.length() > 1.0:
		_joy_origin = _joy_pos - v.normalized() * travel  # el centro sigue al dedo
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
		mecha.touch_sprint = on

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

func _physics_process(_delta: float) -> void:
	if get_tree().paused:
		return
	# Pulsos cortos (doble toque → fijar).
	for a: StringName in _pulses.keys():
		_pulses[a] = int(_pulses[a]) - 1
		if int(_pulses[a]) <= 0:
			_pulses.erase(a)
			Input.action_release(a)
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
	if get_tree().paused or not enabled:
		return
	var real_dt: float = minf(delta / maxf(Engine.time_scale, 0.001), 0.1)
	# Mantener ESPADA = pesado cargado.
	if _melee_hold >= 0.0:
		_melee_hold += real_dt
		if _melee_hold >= HOLD_TO_CHARGE and not _melee_heavy and _layout_cfg().gestures:
			_melee_heavy = true
			Input.action_press(&"heavy")
			_count(&"hold_charge")
	# Sprint: pulgar en el borde del joystick un instante.
	if _joy_index >= 0 and _layout_cfg().sprint_edge:
		var raw: float = (_joy_pos - _joy_origin).length() / (joystick_radius / clampf(_layout_cfg().joy_sensitivity, 0.5, 2.0))
		if raw >= SPRINT_EDGE:
			_joy_edge_t += real_dt
			if _joy_edge_t >= SPRINT_DELAY and not _sprinting:
				_set_sprint(true)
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
func _on_draw() -> void:
	if edit_mode:
		_draw_editor()
		return
	if not enabled or (hud != null and hud.is_picker_open()):
		return
	_layout()
	var ci := _draw_layer
	var op: float = _layout_cfg().opacity
	if _joy_index >= 0:
		var travel: float = joystick_radius / clampf(_layout_cfg().joy_sensitivity, 0.5, 2.0)
		var jc := Color(1.0, 0.8, 0.3) if _sprinting else Color(0.5, 0.91, 1.0)
		ci.draw_circle(_joy_origin, travel, Color(jc, 0.10 * op))
		ci.draw_arc(_joy_origin, travel, 0.0, TAU, 48, Color(jc, (0.75 if _sprinting else 0.45) * op), 5.0 if _sprinting else 3.0, true)
		var dz: float = _layout_cfg().deadzone * travel
		if dz > 2.0:
			ci.draw_arc(_joy_origin, dz, 0.0, TAU, 24, Color(jc, 0.25 * op), 1.5, true)
		var knob: Vector2 = _joy_origin + (_joy_pos - _joy_origin).limit_length(travel)
		ci.draw_circle(knob, travel * 0.42, Color(jc, 0.45 * op))
		if _sprinting:
			_text(ci, _joy_origin + Vector2(0, -travel - 18.0), "SPRINT", 18, Color(jc, 0.9 * op))
	else:
		var s: Vector2 = get_viewport().get_visible_rect().size
		var hint: Vector2 = _layout_cfg().joystick_hint(s)
		ci.draw_arc(hint, joystick_radius, 0.0, TAU, 48, Color(0.5, 0.91, 1.0, 0.18 * op), 2.0, true)
		_text(ci, hint, "MOVER", 18, Color(0.5, 0.91, 1.0, 0.4 * op))
	var held: Array = _button_touches.values()
	for b: Dictionary in _buttons:
		if _button_visible(b):
			_draw_button(ci, b, held.has(b.id), op)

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
		b.label = w.salvo_label()
		if w.can_purge():
			col = Color(1.0, 0.5, 0.15) if w.heat_zone() == 1 else Color(1.0, 0.25, 0.2)
			if not pressed:
				ci.draw_arc(c, r + 6.0 + 4.0 * sin(Time.get_ticks_msec() * 0.012), 0.0, TAU, 40, Color(col, 0.6 * op), 3.0, true)
		else:
			ready_ratio = w.salvo_ready_ratio()
	if b.id == &"burst" and not pressed:
		ci.draw_arc(c, r + 6.0 + 4.0 * sin(Time.get_ticks_msec() * 0.008), 0.0, TAU, 40, Color(col, 0.5 * op), 3.0, true)
	if b.id == &"special" and mecha != null and not edit_mode:
		ready_ratio = _special_ratio()
	if b.id == &"boost" and mecha != null and not edit_mode:
		ready_ratio = clampf(mecha.energy / maxf(mecha.max_energy, 1.0), 0.0, 1.0)
		if mecha.energy < mecha.boost_cost():
			col = Color(0.5, 0.55, 0.6)
	if b.id == &"heavy" and _melee_heavy:
		pressed = true
	# Fondo + borde (más grueso y brillante al pulsar).
	ci.draw_circle(c, r, Color(0.02, 0.06, 0.09, (0.55 if not pressed else 0.82) * dim))
	if pressed:
		ci.draw_circle(c, r * 0.82, Color(col, 0.18 * dim))
	ci.draw_arc(c, r, 0.0, TAU, 40, Color(col, (0.95 if pressed else 0.6) * dim), 4.0 if pressed else 2.5, true)
	if ready_ratio < 1.0:
		ci.draw_arc(c, r - 6.0, -PI * 0.5, -PI * 0.5 + TAU * ready_ratio, 40, Color(col, 0.9 * dim), 5.0, true)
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
			ci.draw_arc(c, s * 0.7, 0.0, TAU, 24, col, w, true)
			for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				ci.draw_line(c + d * s * 0.35, c + d * s * 1.05, col, w, true)
		&"melee":  # hoja diagonal con guarda
			ci.draw_line(c + Vector2(-s, s), c + Vector2(s, -s), col, w * 1.3, true)
			ci.draw_line(c + Vector2(-s * 0.85, s * 0.25), c + Vector2(-s * 0.25, s * 0.85), col, w, true)
		&"heavy":  # dos hojas cruzadas
			ci.draw_line(c + Vector2(-s, s), c + Vector2(s, -s), col, w * 1.5, true)
			ci.draw_line(c + Vector2(-s, -s), c + Vector2(s, s), col, w * 1.5, true)
		&"boost":  # doble cheurón
			for o: float in [-0.35, 0.35]:
				ci.draw_polyline(PackedVector2Array([c + Vector2(o * s - s * 0.3, -s * 0.7), c + Vector2(o * s + s * 0.35, 0), c + Vector2(o * s - s * 0.3, s * 0.7)]), col, w, true)
		&"jump":   # flecha arriba
			ci.draw_line(c + Vector2(0, s), c + Vector2(0, -s * 0.8), col, w, true)
			ci.draw_polyline(PackedVector2Array([c + Vector2(-s * 0.6, -s * 0.2), c + Vector2(0, -s * 0.85), c + Vector2(s * 0.6, -s * 0.2)]), col, w, true)
		&"descend":
			ci.draw_line(c + Vector2(0, -s), c + Vector2(0, s * 0.8), col, w, true)
			ci.draw_polyline(PackedVector2Array([c + Vector2(-s * 0.6, s * 0.2), c + Vector2(0, s * 0.85), c + Vector2(s * 0.6, s * 0.2)]), col, w, true)
		&"cannon": # proyectil grande
			ci.draw_circle(c + Vector2(-s * 0.25, 0), s * 0.45, col)
			ci.draw_line(c + Vector2(s * 0.2, 0), c + Vector2(s, 0), col, w * 1.4, true)
		&"special":  # estrella de 4 puntas
			var pts := PackedVector2Array()
			for i: int in 8:
				var a: float = TAU * i / 8.0 - PI * 0.5
				pts.append(c + Vector2(cos(a), sin(a)) * (s if i % 2 == 0 else s * 0.35))
			ci.draw_colored_polygon(pts, col)
		&"lock":   # corchetes de fijación
			for sx: float in [-1.0, 1.0]:
				for sy: float in [-1.0, 1.0]:
					var k := c + Vector2(sx, sy) * s * 0.8
					ci.draw_line(k, k - Vector2(sx, 0) * s * 0.45, col, w, true)
					ci.draw_line(k, k - Vector2(0, sy) * s * 0.45, col, w, true)
			ci.draw_circle(c, s * 0.15, col)
		&"transform":  # flechas en ciclo
			ci.draw_arc(c, s * 0.75, -PI * 0.9, PI * 0.1, 16, col, w, true)
			ci.draw_arc(c, s * 0.75, PI * 0.1 + PI * 0.1, PI * 1.0, 16, col, w, true)
			ci.draw_line(c + Vector2(s * 0.75, 0), c + Vector2(s * 0.45, -s * 0.3), col, w, true)
		&"guardian":  # escudo
			ci.draw_polyline(PackedVector2Array([c + Vector2(-s * 0.75, -s * 0.7), c + Vector2(s * 0.75, -s * 0.7), c + Vector2(s * 0.65, s * 0.15),
				c + Vector2(0, s), c + Vector2(-s * 0.65, s * 0.15), c + Vector2(-s * 0.75, -s * 0.7)]), col, w, true)
		&"salvo":  # tres misiles hacia arriba
			for o: float in [-0.6, 0.0, 0.6]:
				ci.draw_line(c + Vector2(o * s, s * 0.8), c + Vector2(o * s, -s * 0.4), col, w, true)
				ci.draw_circle(c + Vector2(o * s, -s * 0.55), w * 0.9, col)
		&"burst":  # rayo
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(s * 0.2, -s), c + Vector2(-s * 0.55, s * 0.15), c + Vector2(-s * 0.05, s * 0.15),
				c + Vector2(-s * 0.2, s), c + Vector2(s * 0.55, -s * 0.15), c + Vector2(s * 0.05, -s * 0.15)]), col)
		&"pause":
			ci.draw_rect(Rect2(c + Vector2(-s * 0.5, -s * 0.6), Vector2(s * 0.3, s * 1.2)), col)
			ci.draw_rect(Rect2(c + Vector2(s * 0.2, -s * 0.6), Vector2(s * 0.3, s * 1.2)), col)
		&"hangar":  # casa/hangar
			ci.draw_polyline(PackedVector2Array([c + Vector2(-s, s * 0.8), c + Vector2(-s, -s * 0.1), c + Vector2(0, -s * 0.8), c + Vector2(s, -s * 0.1), c + Vector2(s, s * 0.8)]), col, w, true)

func _text(ci: Control, center: Vector2, text: String, size: int, col: Color) -> void:
	if text == "II":
		return   # la pausa ya lleva su ícono
	var w: float = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	ci.draw_string_outline(_font, center + Vector2(-w * 0.5, size * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0, 0, 0, 0.7 * col.a))
	ci.draw_string(_font, center + Vector2(-w * 0.5, size * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
