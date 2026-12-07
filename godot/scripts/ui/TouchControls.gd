class_name TouchControls
extends CanvasLayer
## Controles táctiles para celular en horizontal (multitáctil real).
##  · Mitad izquierda: joystick flotante (aparece donde apoyas el pulgar).
##  · Mitad derecha: arrastrar para mirar. Arrastrar sobre DISPARO también apunta.
##  · Botones: disparo, espada, boost, salto, cañón, especial, fijar, transformar,
##    bajar (en caza) y hangar (entre oleadas).
## Pulsa las mismas acciones del Input Map (Input.action_press), así que el
## mecha, los estados y las armas no cambian. Se activa solo en pantallas táctiles
## y se oculta si se usa teclado o mando.

@export var force_enabled: bool = false
@export var look_sensitivity: float = 0.0055     # rad por píxel
@export var joystick_radius: float = 120.0
@export var touch_aim_assist_deg: float = 11.0   # más asistencia al apuntar con el dedo

var mecha: MechaController
var hud: HUD
var enabled: bool = false

var _joy_index: int = -1
var _joy_origin: Vector2 = Vector2.ZERO
var _joy_pos: Vector2 = Vector2.ZERO
var _look_index: int = -1
var _look_last: Vector2 = Vector2.ZERO
var _button_touches: Dictionary = {}   # índice de toque → id de botón
var _buttons: Array[Dictionary] = []
var _draw_layer: Control
var _font: Font

const MOVE_ACTIONS: Array[StringName] = [&"move_left", &"move_right", &"move_forward", &"move_back"]

func _ready() -> void:
	layer = 12
	_font = ThemeDB.fallback_font
	_draw_layer = Control.new()
	_draw_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_draw_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_draw_layer.draw.connect(_on_draw)
	add_child(_draw_layer)
	enabled = force_enabled or DisplayServer.is_touchscreen_available() \
		or OS.has_feature("web_android") or OS.has_feature("web_ios") or OS.has_feature("mobile")
	visible = enabled and Settings.touch_controls
	# Ajuste "Controles táctiles" del menú de pausa (p. ej. tablet con mando).
	Settings.changed.connect(func() -> void: visible = enabled and Settings.touch_controls)
	_bind.call_deferred()

func _bind() -> void:
	for p: Node in get_tree().get_nodes_in_group(&"player"):
		if int(p.get("player_index")) == 0:
			mecha = p as MechaController
	var root: Node = get_parent()
	hud = root.find_child("HUD", true, false) as HUD if root != null else null
	if enabled:
		_apply_mobile_settings()

## Ajustes de rendimiento y jugabilidad para celular.
func _apply_mobile_settings() -> void:
	# Escala 3D, MSAA, sombras y efectos los gestiona Settings (preajuste Medio por
	# defecto en táctil, ajustable desde el menú de pausa).
	get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	var director := get_parent().find_child("WaveDirector", true, false) as WaveDirector
	if director != null:
		director.hard_alive_cap = mini(director.hard_alive_cap, 24)
	if mecha != null:
		var w := mecha.get_node_or_null("WeaponSystem") as WeaponSystem
		if w != null:
			w.soft_max_correction_deg = maxf(w.soft_max_correction_deg, touch_aim_assist_deg)
			w.soft_lock_cone_deg = maxf(w.soft_lock_cone_deg, 14.0)
	if hud != null:
		hud.set_touch_layout(true)

# =====================================================================
# Diseño de botones (se recalcula con el tamaño de pantalla)
# =====================================================================
func _layout() -> void:
	layout_for(get_viewport().get_visible_rect().size)

func layout_for(s: Vector2) -> void:
	var W: float = s.x
	var H: float = s.y
	var k: float = clampf(H / 1080.0, 0.6, 1.4) * 1.15
	_buttons = [
		{"id": &"fire", "action": &"fire_primary", "label": "DISPARO", "pos": Vector2(W - 190 * k, H - 220 * k), "r": 105 * k, "hold": true, "look": true},
		{"id": &"melee", "action": &"melee", "label": "ESPADA", "pos": Vector2(W - 410 * k, H - 140 * k), "r": 80 * k},
		{"id": &"heavy", "action": &"heavy", "label": "PESADO", "pos": Vector2(W - 760 * k, H - 150 * k), "r": 64 * k, "hold": true},
		{"id": &"burst", "action": &"burst", "label": "BURST", "pos": Vector2(W - 240 * k, 330 * k), "r": 60 * k,
			"when": func() -> bool: return mecha != null and mecha.burst >= mecha.burst_max},
		{"id": &"pause", "action": &"pause", "label": "II", "pos": Vector2(W * 0.5, 70 * k), "r": 40 * k},
		{"id": &"boost", "action": &"quick_boost", "label": "BOOST", "pos": Vector2(W - 395 * k, H - 345 * k), "r": 74 * k},
		{"id": &"jump", "action": &"jump_ascend", "label": "SALTO", "pos": Vector2(W - 175 * k, H - 440 * k), "r": 70 * k, "hold": true},
		{"id": &"cannon", "action": &"fire_secondary", "label": "CAÑÓN", "pos": Vector2(W - 590 * k, H - 110 * k), "r": 64 * k, "hold": true},
		{"id": &"special", "action": &"special", "label": _special_short(), "pos": Vector2(W - 590 * k, H - 285 * k), "r": 64 * k},
		{"id": &"lock", "action": &"lock_on", "label": "FIJAR", "pos": Vector2(W - 520 * k, H - 470 * k), "r": 54 * k},
		{"id": &"transform", "action": &"transform", "label": _transform_label(), "pos": Vector2(W - 360 * k, H - 540 * k), "r": 54 * k,
			"when": func() -> bool: return mecha != null and mecha.can_transform},
		{"id": &"descend", "action": &"descend", "label": "BAJAR", "pos": Vector2(W - 700 * k, H - 380 * k), "r": 54 * k, "hold": true,
			"when": func() -> bool: return mecha != null and mecha.is_flying_form()},
		{"id": &"guardian", "action": &"guardian", "label": "GUARDIÁN", "pos": Vector2(W - 520 * k, H - 620 * k), "r": 50 * k,
			"when": func() -> bool: return mecha != null and mecha.has_guardian() and mecha.mode != MechaController.Mode.GUARDIAN},
		# Etapa 3: salva aérea (con Temperatura ≥ 75 % el mismo botón purga).
		{"id": &"salvo", "action": &"salvo", "label": "SALVA", "pos": Vector2(W - 800 * k, H - 300 * k), "r": 58 * k},
		{"id": &"hangar", "action": &"hangar", "label": "HANGAR", "pos": Vector2(W - 100 * k, 330 * k), "r": 48 * k,
			"when": func() -> bool: return _hangar_available()},
	]

## Etiqueta corta de la habilidad de la forma actual (el botón dice QUÉ hace).
func _special_short() -> String:
	if mecha == null or mecha.chassis == null:
		return "ESPECIAL"
	var n: String = mecha.chassis.vehicle_special_name if mecha.mode == MechaController.Mode.JET else ""
	if n == "":
		var m := mecha.get_node_or_null("MeleeSystem") as MeleeSystem
		n = m.data.special_name if m != null and m.data != null else "ESPECIAL"
	return n.get_slice(" ", n.get_slice_count(" ") - 1).to_upper().left(10)

func _transform_label() -> String:
	if mecha == null or mecha.chassis == null:
		return "TRANSF."
	return "ROBOT" if mecha.mode != MechaController.Mode.ROBOT else mecha.chassis.vehicle_name.left(9)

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

func _button_visible(b: Dictionary) -> bool:
	return not b.has("when") or (b.when as Callable).call()

func _button_at(pos: Vector2) -> Dictionary:
	for b: Dictionary in _buttons:
		if _button_visible(b) and pos.distance_to(b.pos) <= b.r * 1.12:
			return b
	return {}

# =====================================================================
# Entrada táctil
# =====================================================================
func _input(event: InputEvent) -> void:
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
		_release_everything()
		enabled = false
		visible = false
		if hud != null:
			hud.set_touch_layout(false)

func _on_touch(t: InputEventScreenTouch) -> void:
	_layout()
	if t.pressed:
		# Con el hangar o las cartas abiertas, un toque elige.
		if hud != null and hud.is_picker_open():
			hud.pick_at(t.position)
			return
		var b: Dictionary = _button_at(t.position)
		if not b.is_empty():
			_button_touches[t.index] = b.id
			Input.action_press(b.action)
			if b.get("look", false) and _look_index < 0:
				_look_index = t.index
				_look_last = t.position
			return
		var W: float = get_viewport().get_visible_rect().size.x
		if t.position.x < W * 0.42 and _joy_index < 0:
			_joy_index = t.index
			_joy_origin = t.position
			_joy_pos = t.position
			_update_joystick()
		elif _look_index < 0:
			_look_index = t.index
			_look_last = t.position
	else:
		if _button_touches.has(t.index):
			var id: StringName = _button_touches[t.index]
			_button_touches.erase(t.index)
			for b: Dictionary in _buttons:
				if b.id == id and not _action_held_by_other(b.action):
					Input.action_release(b.action)
		if t.index == _joy_index:
			_joy_index = -1
			for a: StringName in MOVE_ACTIONS:
				Input.action_release(a)
		if t.index == _look_index:
			_look_index = -1
	_draw_layer.queue_redraw()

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
		_look_last = d.position
		mecha.camera_rig.apply_look_delta(delta * look_sensitivity)
	_draw_layer.queue_redraw()

func _update_joystick() -> void:
	var v: Vector2 = (_joy_pos - _joy_origin) / joystick_radius
	if v.length() > 1.0:
		_joy_origin = _joy_pos - v.normalized() * joystick_radius  # el centro sigue al dedo
		v = v.normalized()
	if v.length() < 0.12:
		v = Vector2.ZERO
	_set_axis(&"move_left", &"move_right", v.x)
	_set_axis(&"move_forward", &"move_back", v.y)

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
	_button_touches.clear()
	_joy_index = -1
	_look_index = -1

func _process(_delta: float) -> void:
	if enabled:
		_draw_layer.queue_redraw()

# =====================================================================
# Dibujo
# =====================================================================
func _on_draw() -> void:
	if not enabled or (hud != null and hud.is_picker_open()):
		return
	_layout()
	var ci := _draw_layer
	if _joy_index >= 0:
		ci.draw_circle(_joy_origin, joystick_radius, Color(0.5, 0.91, 1.0, 0.10))
		ci.draw_arc(_joy_origin, joystick_radius, 0.0, TAU, 48, Color(0.5, 0.91, 1.0, 0.45), 3.0, true)
		var knob: Vector2 = _joy_origin + (_joy_pos - _joy_origin).limit_length(joystick_radius)
		ci.draw_circle(knob, joystick_radius * 0.42, Color(0.5, 0.91, 1.0, 0.45))
	else:
		var s: Vector2 = get_viewport().get_visible_rect().size
		var hint := Vector2(s.x * 0.16, s.y * 0.72)
		ci.draw_arc(hint, joystick_radius, 0.0, TAU, 48, Color(0.5, 0.91, 1.0, 0.18), 2.0, true)
		_text(ci, hint, "MOVER", 18, Color(0.5, 0.91, 1.0, 0.4))
	var held: Array = _button_touches.values()
	var melee: MeleeSystem = mecha.get_node_or_null("MeleeSystem") as MeleeSystem if mecha != null else null
	for b: Dictionary in _buttons:
		if not _button_visible(b):
			continue
		var pressed: bool = held.has(b.id)
		var col := Color(0.5, 0.91, 1.0)
		if b.id == &"fire":
			col = Color(1.0, 0.62, 0.24)
		elif b.id == &"melee" or b.id == &"special":
			col = Color(0.45, 1.0, 0.6)
		# Jerarquía: los secundarios (fijar, pausa, bajar, hangar) quedan atenuados; BURST
		# listo late para que se vea sin buscarlo.
		var dim: float = 1.0 if pressed else button_emphasis(b.id)
		if b.id == &"salvo":
			# El botón dice lo que hará: SALVA o PURGA (naranja que late en zona de purga).
			var w := mecha.get_node_or_null("WeaponSystem") as WeaponSystem if mecha != null else null
			if w != null:
				b.label = w.salvo_label()
				if w.can_purge():
					col = Color(1.0, 0.5, 0.15) if w.heat_zone() == 1 else Color(1.0, 0.25, 0.2)
					if not pressed:
						ci.draw_arc(b.pos, b.r + 6.0 + 4.0 * sin(Time.get_ticks_msec() * 0.012), 0.0, TAU, 40, Color(col, 0.6), 3.0, true)
				else:
					col = Color(1.0, 0.72, 0.35)
					var rr: float = w.salvo_ready_ratio()
					if rr < 1.0:
						ci.draw_arc(b.pos, b.r - 6.0, -PI * 0.5, -PI * 0.5 + TAU * rr, 40, Color(col, 0.9), 5.0, true)
		if b.id == &"burst" and not pressed:
			col = Color(1.0, 0.85, 0.3)
			ci.draw_arc(b.pos, b.r + 6.0 + 4.0 * sin(Time.get_ticks_msec() * 0.008), 0.0, TAU, 40, Color(col, 0.5), 3.0, true)
		ci.draw_circle(b.pos, b.r, Color(0.02, 0.06, 0.09, (0.55 if not pressed else 0.8) * dim))
		ci.draw_arc(b.pos, b.r, 0.0, TAU, 40, Color(col, (0.9 if pressed else 0.6) * dim), 4.0 if pressed else 2.5, true)
		if b.id == &"special":
			var ratio: float = 1.0
			if mecha.mode == MechaController.Mode.JET:
				var ab := mecha.get_node_or_null("VehicleAbility") as VehicleAbility
				if ab != null:
					ratio = ab.ready_ratio()
			elif melee != null and melee.data != null and melee.special_cooldown > 0.0:
				ratio = 1.0 - melee.special_cooldown / maxf(melee.data.special_cooldown * melee.special_cooldown_mult, 0.01)
			if ratio < 1.0:
				ci.draw_arc(b.pos, b.r - 6.0, -PI * 0.5, -PI * 0.5 + TAU * ratio, 40, Color(col, 0.9), 5.0, true)
		_text(ci, b.pos, b.label, int(clampf(b.r * 0.26, 13.0, 26.0)), Color(col, (0.95 if pressed else 0.8) * maxf(dim, 0.75)))

func _text(ci: Control, center: Vector2, text: String, size: int, col: Color) -> void:
	var w: float = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	ci.draw_string_outline(_font, center + Vector2(-w * 0.5, size * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0, 0, 0, 0.7))
	ci.draw_string(_font, center + Vector2(-w * 0.5, size * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
