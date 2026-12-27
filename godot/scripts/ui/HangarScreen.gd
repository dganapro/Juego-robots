class_name HangarScreen
extends CanvasLayer
## Hangar estilo Gundam Breaker 4: lista de mechas a la izquierda, modelo 3D
## real girando en el centro (con sus formas) y ficha a la derecha con barras,
## peso/carga con TUS piezas, armas y habilidades. Al elegir: pantalla de carga.
##  · Al inicio y al pulsar HANGAR entre oleadas. Entre oleadas el árbol se pausa
##    (WaveDirector, MatchStats y pools quedan congelados tal cual) y se reanuda al salir.
##  · Visor: SubViewport con mundo propio, solo ambiente + brillo (sin luces). Se
##    CREA al abrir y se DESTRUYE al cerrar (no queda renderizando oculto). En
##    celular el visor va a media resolución; el texto y el HUD no cambian.
##  · Entrada: toque/ratón (arrastrar para girar), teclado y mando (ui_*).

signal chassis_chosen(chassis: ChassisData)
signal closed
## El jugador eligió continuar la partida guardada (RunSave).
signal continue_chosen(run: Dictionary)
## Abrir la página "Jugar en línea" (la muestra PauseMenu encima del hangar).
signal online_pressed
## Taller: nivel del piloto, kit de salida y pintura.
var workshop: WorkshopPanel
var _workshop_btn: Button

const C_HUD := Color(0.50, 0.91, 1.0)
const C_DIM := Color(0.50, 0.91, 1.0, 0.45)
const C_TEXT := Color(0.88, 0.94, 0.97)
const C_WARN := Color(1.0, 0.62, 0.24)
const C_DANGER := Color(1.0, 0.30, 0.24)
const C_OK := Color(0.45, 1.0, 0.6)
const LOAD_TIME: float = 0.75

enum Form { ROBOT, VEHICLE, THIRD }

var hud: HUD
var chassis_list: Array[ChassisData] = []
var selected: int = 0
var form: Form = Form.ROBOT
## true si se puede salir sin elegir (ya hay un mecha en juego).
var can_cancel: bool = false
var _paused_by_me: bool = false
var _open: bool = false
var _loading_t: float = -1.0
var _loading_applied: bool = false
var _pending: ChassisData

# --- Nodos ---
var _root: Control
var _bg: ColorRect
var _title: Label
var _list_box: VBoxContainer
var _rows: Array[Button] = []
var _view_frame: Panel
var _view_container: SubViewportContainer
var _viewport: SubViewport
var _model_pivot: Node3D
var _model: Node3D
var _camera: Camera3D
var _form_bar: HBoxContainer
var _form_buttons: Array[Button] = []
var _info: Panel
var _info_box: VBoxContainer
var _choose_btn: Button
var _back_btn: Button
var _continue_btn: Button
var _online_btn: Button
## true mientras otra pantalla (jugar en línea) está encima: el hangar no lee teclas.
var covered: bool = false
var _saved_run: Dictionary = {}
var _hint: Label
## Modo de juego (solo al empezar partida): nivel con final o Supervivencia.
var _mode_bar: HBoxContainer
var _mode_buttons: Array[Button] = []
var level_number: int = 1
## Resistencia y TOP: segunda fila de modos (solo sin conexión en sala: el puntaje es individual).
const ENDURANCE: int = -1
var _rank_bar: HBoxContainer
var _endurance_btn: Button
var _top_btn: Button
var _top_panel: Control
var _top_board: RankBoard
var _privacy: Label
var _loading: Control
var _loading_label: Label
var _loading_bar: ProgressBar
# --- Giro del modelo ---
var _yaw: float = 0.4
var _dragging: bool = false
var _idle_t: float = 0.0
var _font: Font

func _ready() -> void:
	layer = 25
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(&"hangar_screen")
	_font = ThemeDB.fallback_font
	_build()
	visible = false

func is_open() -> bool:
	return _open

func is_loading() -> bool:
	return _loading_t >= 0.0

# =====================================================================
# Abrir / cerrar
# =====================================================================
## Abre el hangar. pause_game: congela el árbol (entre oleadas).
func open(list: Array[ChassisData], current: ChassisData, pause_game: bool, cancelable: bool) -> void:
	chassis_list = list
	can_cancel = cancelable
	selected = maxi(list.find(current), 0) if current != null else 0
	form = Form.ROBOT
	_open = true
	visible = true
	_loading_t = -1.0
	_loading.visible = false
	_back_btn.visible = cancelable
	# Entre oleadas y como invitado el modo ya está decidido.
	_mode_bar.visible = not cancelable and not NetSession.is_client()
	_rank_bar.visible = _mode_bar.visible and not NetSession.is_online()
	close_top()
	_privacy.visible = not cancelable and Settings.telemetry
	set_level(1 if not LevelProgress.is_done(1) else level_number)
	_title.text = "HANGAR · CAMBIAR DE MECHA" if cancelable else "HANGAR · ELIGE TU MECHA"
	if pause_game and not get_tree().paused and not NetSession.blocks_pause():
		get_tree().paused = true
		_paused_by_me = true
	_refresh_workshop()
	_fill_list()
	_make_viewer()
	_layout()
	_select(selected)
	if DisplayServer.get_name() != "headless" and not DisplayServer.is_touchscreen_available():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

## Cierra sin elegir (solo si can_cancel o al forzar).
func close(force: bool = false) -> void:
	if not _open or (not can_cancel and not force):
		return
	_finish_close()

func _finish_close() -> void:
	_open = false
	visible = false
	workshop.close()
	_loading_t = -1.0
	_destroy_viewer()
	if _paused_by_me:
		get_tree().paused = false
		_paused_by_me = false
	if DisplayServer.get_name() != "headless" and not DisplayServer.is_touchscreen_available():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()

## ¿Hay un SubViewport vivo? (pruebas: se libera al cerrar).
func viewer_alive() -> bool:
	return is_instance_valid(_viewport)

# =====================================================================
# Construcción de la interfaz
# =====================================================================
func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	_bg = ColorRect.new()
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.color = Color(0.015, 0.035, 0.05, 0.985)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_bg)
	# Rejilla diagonal sutil de fondo (líneas: un solo Control dibujado)
	var grid := Control.new()
	grid.set_anchors_preset(Control.PRESET_FULL_RECT)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.draw.connect(func() -> void:
		var s: Vector2 = grid.size
		for x: int in range(-int(s.y), int(s.x), 64):
			grid.draw_line(Vector2(x, s.y), Vector2(x + s.y, 0), Color(0.5, 0.9, 1.0, 0.035), 1.0))
	_root.add_child(grid)
	_title = _label(_root, "HANGAR", 34, C_HUD)
	_title.add_theme_constant_override(&"outline_size", 6)
	# Lista
	_list_box = VBoxContainer.new()
	_list_box.add_theme_constant_override(&"separation", 8)
	_root.add_child(_list_box)
	# Visor
	_view_frame = _panel(_root, Color(0.03, 0.08, 0.11, 0.6))
	_form_bar = HBoxContainer.new()
	_form_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_form_bar.add_theme_constant_override(&"separation", 10)
	_root.add_child(_form_bar)
	for i: int in 3:
		var b := _button(_form_bar, "ROBOT", 20, Vector2(200, 56))
		b.pressed.connect(_set_form.bind(i))
		_form_buttons.append(b)
	# Ficha
	_info = _panel(_root, Color(0.03, 0.08, 0.11, 0.85))
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 22
	scroll.offset_top = 18
	scroll.offset_right = -18
	scroll.offset_bottom = -96
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_info.add_child(scroll)
	_info_box = VBoxContainer.new()
	_info_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_info_box.add_theme_constant_override(&"separation", 6)
	scroll.add_child(_info_box)
	_choose_btn = _button(_info, "ELEGIR", 28, Vector2(0, 68))
	_choose_btn.anchor_left = 0.0
	_choose_btn.anchor_right = 1.0
	_choose_btn.anchor_top = 1.0
	_choose_btn.anchor_bottom = 1.0
	_choose_btn.offset_left = 22
	_choose_btn.offset_right = -22
	_choose_btn.offset_top = -84
	_choose_btn.offset_bottom = -16
	_choose_btn.pressed.connect(confirm)
	_style_button(_choose_btn, Color(1.0, 0.62, 0.24))
	_back_btn = _button(_root, "VOLVER", 20, Vector2(170, 52))
	_back_btn.pressed.connect(func() -> void: close())
	_continue_btn = _button(_root, "CONTINUAR", 22, Vector2(420, 56))
	_continue_btn.visible = false
	_continue_btn.pressed.connect(continue_run)
	_style_button(_continue_btn, C_OK)
	_online_btn = _button(_root, "JUGAR EN LÍNEA", 20, Vector2(250, 56))
	_online_btn.pressed.connect(func() -> void:
		if not is_loading():
			online_pressed.emit())
	_workshop_btn = _button(_root, "TALLER", 20, Vector2(210, 56))
	_workshop_btn.pressed.connect(func() -> void:
		if not is_loading():
			workshop.open())
	_style_button(_workshop_btn, C_WARN)
	NetSession.status_changed.connect(func(_t: String) -> void: _refresh_online())
	NetSession.update_found.connect(_refresh_online)
	_refresh_online()
	_hint = _label(_root, "", 17, C_DIM)
	_mode_bar = HBoxContainer.new()
	_mode_bar.add_theme_constant_override(&"separation", 8)
	_root.add_child(_mode_bar)
	for n: int in [1, 0]:
		var b := _button(_mode_bar, "NIVEL %d" % n if n > 0 else "SUPERVIVENCIA", 17, Vector2(0, MODE_H))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(set_level.bind(n))
		_mode_buttons.append(b)
	_rank_bar = HBoxContainer.new()
	_rank_bar.add_theme_constant_override(&"separation", 8)
	_root.add_child(_rank_bar)
	_endurance_btn = _button(_rank_bar, "RESISTENCIA", 17, Vector2(0, MODE_H))
	_endurance_btn.pressed.connect(set_level.bind(ENDURANCE))
	_top_btn = _button(_rank_bar, "TOP MUNDIAL", 17, Vector2(0, MODE_H))
	_top_btn.pressed.connect(open_top)
	_style_button(_top_btn, C_OK)
	for b: Button in [_endurance_btn, _top_btn]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_privacy = _label(_root, "Contamos las partidas con un número al azar, sin tu nombre ni correo. Se apaga en Pausa, Estadísticas.", 16, Color(C_HUD, 0.75))
	workshop = WorkshopPanel.new()
	_root.add_child(workshop)
	workshop.setup(self)
	workshop.closed.connect(_refresh_workshop)
	workshop.paint_changed.connect(func() -> void:
		var c := selected_chassis()
		_show_model(c)
		_fill_list()
		_layout()
		_select(selected)
		# Cambiar solo la pintura del robot que ya se usa: se repinta al volver al combate.
		if can_cancel and hud != null and hud.mecha != null and hud.mecha.chassis == c:
			ChassisBuilder.restyle(hud.mecha.visual, c))
	# Pantalla de carga
	_loading = ColorRect.new()
	(_loading as ColorRect).color = Color(0.01, 0.02, 0.03, 0.97)
	_loading.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading.mouse_filter = Control.MOUSE_FILTER_STOP
	_loading.visible = false
	_root.add_child(_loading)
	_loading_label = _label(_loading, "CARGANDO", 40, C_HUD)
	_loading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading_label.add_theme_constant_override(&"outline_size", 8)
	_loading_bar = ProgressBar.new()
	_loading_bar.show_percentage = false
	_loading_bar.max_value = 1.0
	var fill := StyleBoxFlat.new()
	fill.bg_color = C_WARN
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.1, 0.16, 0.2)
	_loading_bar.add_theme_stylebox_override(&"fill", fill)
	_loading_bar.add_theme_stylebox_override(&"background", back)
	_loading.add_child(_loading_bar)

func _refresh_workshop() -> void:
	_workshop_btn.text = "TALLER · NV %d" % PilotProfile.level()

func open_top() -> void:
	if hud == null or is_loading():
		return
	if _top_panel == null:
		_top_panel = ColorRect.new()
		(_top_panel as ColorRect).color = Color(0.01, 0.03, 0.045, 0.94)
		_top_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
		_top_panel.mouse_filter = Control.MOUSE_FILTER_STOP
		_root.add_child(_top_panel)
		var box := VBoxContainer.new()
		box.set_anchors_preset(Control.PRESET_CENTER)
		box.offset_left = -460
		box.offset_right = 460
		box.offset_top = -450
		box.offset_bottom = 450
		box.add_theme_constant_override(&"separation", 16)
		_top_panel.add_child(box)
		_label(box, "TOP MUNDIAL · RESISTENCIA", 34, C_HUD)
		_top_board = RankBoard.new()
		_top_board.size_flags_vertical = Control.SIZE_EXPAND_FILL
		box.add_child(_top_board)
		var back := _button(box, "VOLVER", 22, Vector2(0, 64))
		back.pressed.connect(close_top)
	_top_panel.visible = true
	covered = true
	_top_board.load_from(hud.leaderboard)
	_top_board.focus_first()

func close_top() -> void:
	if _top_panel != null and _top_panel.visible:
		_top_panel.visible = false
		covered = false

func is_top_open() -> bool:
	return _top_panel != null and _top_panel.visible

func _refresh_online() -> void:
	_place_modes()
	_online_btn.visible = RoomLink.configured()
	var c: String = NetSession.room_code()
	if c != "":
		_online_btn.text = "SALA %s · %d/%d" % [RoomLink.pretty_code(c), NetSession.player_count(), NetSession.MAX_PLAYERS]
	elif NetSession.is_online():
		_online_btn.text = "EN LÍNEA · J%d" % (NetSession.local_slot + 1)
	else:
		_online_btn.text = "HAY VERSIÓN NUEVA" if NetSession.update_available else "JUGAR EN LÍNEA"
	_style_button(_online_btn, C_OK if NetSession.is_online() else (C_WARN if NetSession.update_available else C_HUD))

func _label(parent: Node, text: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override(&"font_size", size)
	l.add_theme_color_override(&"font_color", col)
	l.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override(&"outline_size", 3)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func _panel(parent: Node, bg: Color) -> Panel:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = C_DIM
	sb.set_border_width_all(1)
	sb.border_width_top = 3
	sb.corner_radius_top_right = 14
	sb.corner_radius_bottom_left = 14
	p.add_theme_stylebox_override(&"panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(p)
	return p

func _button(parent: Node, text: String, size: int, min_size: Vector2) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override(&"font_size", size)
	_style_button(b, C_HUD)
	parent.add_child(b)
	return b

func _style_button(b: Button, accent: Color) -> void:
	for st: String in ["normal", "hover", "pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.04, 0.1, 0.14, 0.92) if st == "normal" else (Color(0.08, 0.18, 0.24, 0.96) if st != "disabled" else Color(0.05, 0.06, 0.07, 0.8))
		sb.border_color = accent if st != "disabled" else Color(0.3, 0.3, 0.3)
		sb.set_border_width_all(2)
		sb.corner_radius_top_right = 10
		sb.corner_radius_bottom_left = 10
		sb.set_content_margin_all(8)
		b.add_theme_stylebox_override(StringName(st), sb)
	b.add_theme_color_override(&"font_color", C_TEXT)
	b.add_theme_color_override(&"font_hover_color", Color.WHITE)

## 0 = Supervivencia.
func set_level(n: int) -> void:
	level_number = n
	_mark_mode(_mode_buttons[0], n > 0)
	_mark_mode(_mode_buttons[1], n == 0)
	_mark_mode(_endurance_btn, n == ENDURANCE)

func _mark_mode(b: Button, on: bool) -> void:
	_style_button(b, C_WARN if on else C_HUD)
	for k: StringName in [&"font_color", &"font_hover_color"]:
		b.add_theme_color_override(k, Color(0.05, 0.04, 0.02) if on else C_TEXT)
	if on:   # relleno: los robots de abajo también tienen borde naranja
		for st: StringName in [&"normal", &"hover"]:
			(b.get_theme_stylebox(st) as StyleBoxFlat).bg_color = Color(C_WARN, 0.9)

func chosen_endurance() -> bool:
	return _rank_bar.visible and level_number == ENDURANCE

## Al crear o cerrar una sala con el hangar abierto, Resistencia aparece o se va.
func _place_modes() -> void:
	if not _open or _rank_bar == null:
		return
	_rank_bar.visible = _mode_bar.visible and not NetSession.is_online()
	if not _rank_bar.visible and level_number == ENDURANCE:
		set_level(0)
	_layout()

## Nivel elegido para la partida nueva (null = Supervivencia).
func chosen_level() -> LevelData:
	return LevelData.by_number(level_number) if _mode_bar.visible else null

const MODE_H: float = 56.0

# =====================================================================
# Diseño (posiciones calculadas: se prueba en 19,5:9, 20:9 y tablet)
# =====================================================================
func _layout() -> void:
	layout_for(get_viewport().get_visible_rect().size)

## Rectángulos de cada zona para un tamaño de pantalla (y los aplica).
func layout_for(s: Vector2) -> Dictionary:
	var m: float = 32.0
	var top: float = 104.0
	var list_w: float = clampf(s.x * 0.2, 330.0, 420.0)
	var info_w: float = clampf(s.x * 0.27, 470.0, 580.0)
	var rects: Dictionary = {
		"title": Rect2(m, 28.0, s.x * 0.76 - m * 2.0 - 16.0 - 270.0 - 16.0 if s.x * 0.24 < 420.0 else s.x * 0.5, 50.0),
		"back": Rect2(s.x - m - 170.0, 30.0, 170.0, 52.0),
		"online": Rect2(s.x - m - minf(420.0, s.x * 0.24) - 16.0 - 270.0, 28.0, 270.0, 56.0),
		"list": Rect2(m, top, list_w, s.y - top - 80.0),
		"info": Rect2(s.x - m - info_w, top, info_w, s.y - top - m),
	}
	# El taller va al final del título, junto a la sala en línea.
	var tr: Rect2 = rects.title
	rects["title"] = Rect2(tr.position, Vector2(rects.online.position.x - 16.0 - 210.0 - 16.0 - tr.position.x, tr.size.y))
	rects["workshop"] = Rect2(rects.online.position.x - 16.0 - 210.0, 28.0, 210.0, 56.0)
	_title.clip_text = true
	_title.add_theme_font_size_override(&"font_size", 34 if rects.title.size.x > 540.0 else 26)
	var vx: float = m + list_w + 24.0
	var vw: float = (s.x - m - info_w - 24.0) - vx
	rects["view"] = Rect2(vx, top, vw, s.y - top - 170.0)
	rects["forms"] = Rect2(vx, s.y - 150.0, vw, 60.0)
	var list_full: Rect2 = rects.list
	rects["modes"] = Rect2(list_full.position, Vector2(list_w, MODE_H))
	if _mode_bar.visible:
		var used: float = MODE_H + 12.0
		if _rank_bar.visible:
			rects["ranks"] = Rect2(m, top + MODE_H + 8.0, list_w, MODE_H)
			_place(_rank_bar, rects.ranks)
			used += MODE_H + 8.0
		rects["list"] = Rect2(m, top + used, list_w, list_full.size.y - used)
	rects["privacy"] = Rect2(m, s.y - 28.0, vx + vw - m, 24.0)
	rects["hint"] = Rect2(m, s.y - 60.0, vx + vw - m, 30.0)
	_place(_title, rects.title)
	_place(_back_btn, rects.back)
	var cw: float = minf(420.0, s.x * 0.24)
	_place(_continue_btn, Rect2(s.x - m - cw, 28.0, cw, 56.0))
	_place(_online_btn, rects.online)
	_place(_workshop_btn, rects.workshop)
	_place(_list_box, rects.list)
	_place(_info, rects.info)
	_place(_view_frame, rects.view)
	_place(_form_bar, rects.forms)
	_place(_hint, rects.hint)
	_place(_mode_bar, rects.modes)
	_place(_privacy, rects.privacy)
	if _view_container != null:
		_place(_view_container, rects.view.grow(-6.0))
	var row_h: float = clampf((rects.list.size.y - 8.0 * maxf(chassis_list.size() - 1, 0)) / maxf(chassis_list.size(), 1), 64.0, 116.0)
	for r: Button in _rows:
		r.custom_minimum_size = Vector2(rects.list.size.x, row_h)
	var fw: float = minf(200.0, (vw - 20.0) / 3.0)
	for b: Button in _form_buttons:
		b.custom_minimum_size = Vector2(fw, 56.0)
	_loading_label.position = Vector2(0.0, s.y * 0.42)
	_loading_label.size = Vector2(s.x, 60.0)
	_loading_bar.position = Vector2(s.x * 0.3, s.y * 0.42 + 80.0)
	_loading_bar.size = Vector2(s.x * 0.4, 14.0)
	return rects

func _place(c: Control, r: Rect2) -> void:
	c.set_anchors_preset(Control.PRESET_TOP_LEFT)
	c.position = r.position
	c.size = r.size

## Zonas que se solapan o salen de pantalla (pruebas de diseño).
func layout_problems(s: Vector2) -> Array:
	var r: Dictionary = layout_for(s)
	var out: Array = []
	var screen := Rect2(Vector2.ZERO, s)
	var keys: Array = ["title", "workshop", "online", "back", "list", "info", "view", "forms", "hint"]
	for k: String in keys:
		if not screen.encloses(r[k]):
			out.append([k, "fuera"])
		if (r[k] as Rect2).size.x < 120.0 or (r[k] as Rect2).size.y < 24.0:
			out.append([k, "pequeño"])
	for i: int in keys.size():
		for j: int in range(i + 1, keys.size()):
			var a: Rect2 = r[keys[i]]
			var b: Rect2 = r[keys[j]]
			if a.grow(-1.0).intersects(b.grow(-1.0)):
				out.append([keys[i], keys[j]])
	return out

# =====================================================================
# Lista y selección
# =====================================================================
func _fill_list() -> void:
	for r: Button in _rows:
		r.queue_free()
	_rows.clear()
	for i: int in chassis_list.size():
		var c: ChassisData = chassis_list[i]
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text = "  %d  %s\n       %s" % [i + 1, c.display_name.to_upper(), c.role]
		b.add_theme_font_size_override(&"font_size", 19)
		b.clip_text = true
		_style_button(b, c.color_accent)
		b.pressed.connect(_select.bind(i))
		_list_box.add_child(b)
		_rows.append(b)

func _select(i: int) -> void:
	if chassis_list.is_empty():
		return
	selected = wrapi(i, 0, chassis_list.size())
	for k: int in _rows.size():
		var sb := _rows[k].get_theme_stylebox(&"normal") as StyleBoxFlat
		if sb != null:
			sb.bg_color = Color(0.12, 0.24, 0.3, 0.98) if k == selected else Color(0.04, 0.1, 0.14, 0.92)
			sb.border_width_left = 8 if k == selected else 2
	var c: ChassisData = chassis_list[selected]
	if form == Form.VEHICLE and not c.can_transform:
		form = Form.ROBOT
	if form == Form.THIRD and not c.guardian_mode:
		form = Form.ROBOT
	_refresh_forms(c)
	_fill_info(c)
	_show_model(c)
	_hint.text = "Toca un mecha (o arriba/abajo) · arrastra el modelo para girarlo · izq./der. cambia la forma · ELEGIR (Enter o A) para entrar" + (" · Esc volver" if can_cancel else "")

func selected_chassis() -> ChassisData:
	return chassis_list[selected] if selected < chassis_list.size() else null

func _refresh_forms(c: ChassisData) -> void:
	_form_buttons[0].text = "ROBOT"
	_form_buttons[1].text = c.vehicle_name if c.can_transform and c.vehicle_name != "" else "—"
	_form_buttons[1].disabled = not c.can_transform
	_form_buttons[2].text = c.guardian_name if c.guardian_mode else "—"
	_form_buttons[2].disabled = not c.guardian_mode
	for i: int in 3:
		_style_button(_form_buttons[i], C_WARN if i == int(form) else C_HUD)

func _set_form(f: int) -> void:
	var c := selected_chassis()
	if c == null or (f == Form.VEHICLE and not c.can_transform) or (f == Form.THIRD and not c.guardian_mode):
		return
	form = f as Form
	_refresh_forms(c)
	_apply_form()

func current_form() -> Form:
	return form

# =====================================================================
# Ficha: barras, peso con tus piezas, armas y habilidades
# =====================================================================
func _fill_info(c: ChassisData) -> void:
	for n: Node in _info_box.get_children():
		n.queue_free()
	var name_l := _label(_info_box, c.display_name.to_upper(), 30, c.color_accent)
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var role := _label(_info_box, c.role, 18, C_HUD)
	role.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var desc := _label(_info_box, c.description, 15, C_TEXT)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_section("RENDIMIENTO")
	for row: Array in stat_rows(c):
		_stat_bar(row[0], row[1], row[2])
	_section("PESO Y CARGA")
	var st: Dictionary = load_state_for(c)
	var mass_col: Color = C_DANGER if float(st.mass_ratio) > 1.3 else (C_WARN if bool(st.overloaded) else C_OK)
	var parts_n: int = hud.build.equipped.size() if hud != null and hud.build != null else 0
	_kv("Armazón", "%.0f t · límite %.0f t · EN %.0f" % [c.base_mass, c.mass_limit, c.en_capacity], C_TEXT)
	_kv("Con tus piezas (%d)" % parts_n, "%.0f / %.0f t (%d %%) · EN %.0f / %.0f" % [st.mass, st.mass_limit, int(float(st.mass_ratio) * 100.0), st.en_load, st.en_capacity], mass_col)
	if bool(st.overloaded):
		_kv("", "Sobrecarga: más lento y menos boost", mass_col)
	_section("ARMAS")
	for row: Array in weapon_rows(c):
		_kv(row[0], row[1], C_TEXT)
	_section("HABILIDADES")
	for row: Array in ability_rows(c):
		var t := _label(_info_box, row[0], 17, C_WARN)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var d := _label(_info_box, row[1], 14, C_TEXT)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func _section(t: String) -> void:
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 6)
	_info_box.add_child(sp)
	_label(_info_box, t, 15, C_DIM)

func _kv(k: String, v: String, col: Color) -> void:
	var l := _label(_info_box, (k + ": " if k != "" else "") + v, 15, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func _stat_bar(text: String, value: float, figure: String = "") -> void:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info_box.add_child(row)
	var l := _label(row, text, 15, C_TEXT)
	l.custom_minimum_size = Vector2(110, 0)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.value = clampf(value, 0.05, 1.0)
	bar.custom_minimum_size = Vector2(0, 12)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var fill := StyleBoxFlat.new()
	fill.bg_color = C_HUD
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.1, 0.16, 0.2)
	bar.add_theme_stylebox_override(&"fill", fill)
	bar.add_theme_stylebox_override(&"background", back)
	row.add_child(bar)
	if figure != "":
		var f := _label(row, figure, 15, C_WARN)
		f.custom_minimum_size = Vector2(118, 0)
		f.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var gap := Control.new()   # la barra de desplazamiento tapaba el final de la cifra
		gap.custom_minimum_size = Vector2(12, 0)
		row.add_child(gap)

# E11 · Cifras reales: salen de los mismos datos que usa el juego, sin mejoras ni piezas.
static var _base: Dictionary = {}
## Valor de una estadística: la del chasis o la que trae el script por defecto.
static func base_stat(c: ChassisData, key: String) -> float:
	if c.stats.has(key):
		return float(c.stats[key])
	if _base.is_empty():
		for o: Object in [MechaController.new(), WeaponSystem.new()]:
			for p: Dictionary in o.get_property_list():
				if p.type == TYPE_FLOAT or p.type == TYPE_INT:
					_base[String(p.name)] = float(o.get(p.name))
			(o as Node).free()
	return float(_base.get(key, 0.0))

static func gun_dps(c: ChassisData) -> float:
	return base_stat(c, "primary_damage") * base_stat(c, "primary_rate_robot") * c.gun_affinity

## Daño por segundo encadenando todo el combo ligero sobre un blanco.
static func blade_dps(c: ChassisData) -> float:
	if c.melee == null or c.melee.combo.is_empty():
		return 0.0
	var dmg: float = 0.0
	var t: float = 0.0
	for s: MeleeStep in c.melee.combo:
		dmg += s.damage
		t += s.startup + s.active
	return dmg * c.melee_affinity / maxf(t + c.melee.combo[-1].recovery * 0.5, 0.05)

## Vida contando la reducción del blindaje.
static func toughness(c: ChassisData) -> float:
	return base_stat(c, "max_health") / maxf(1.0 - c.armor, 0.05)

static func kmh(ms: float) -> int:
	return roundi(ms * 3.6)

## [texto, valor 0..1 de la barra, cifra].
static func stat_rows(c: ChassisData) -> Array:
	return [
		["Velocidad", float(c.stats.get("walk_speed", 17.0)) / 21.0, "%d km/h" % kmh(base_stat(c, "walk_speed") * MechaController.TOUCH_SPRINT_MULT)],
		["Vehículo", _vehicle_speed(c) / 76.0, "%d km/h" % kmh(_vehicle_speed(c)) if c.can_transform else "—"],
		["Blindaje", (float(c.stats.get("max_health", 1200.0)) / 2000.0) * 0.6 + c.armor * 1.6, "%d PV" % roundi(toughness(c))],
		["Energía", float(c.stats.get("max_energy", 100.0)) / 120.0, "%d EN" % int(base_stat(c, "max_energy"))],
		["Espada", c.melee_affinity / 1.3, "%d daño/s" % roundi(blade_dps(c))],
		["Armas", c.gun_affinity / 1.15, "%d daño/s" % roundi(gun_dps(c))],
	]

static func _vehicle_speed(c: ChassisData) -> float:
	return base_stat(c, "flight_speed" if c.vehicle_flies() else "vehicle_speed") if c.can_transform else 0.0

## Peso y EN de ESTE chasis con las piezas que llevas ahora (LoadModel, Etapa 4).
func load_state_for(c: ChassisData) -> Dictionary:
	var parts: Array = hud.build.equipped.values() if hud != null and hud.build != null else []
	return LoadModel.compute(c, parts)

static func weapon_rows(c: ChassisData) -> Array:
	var rate: float = float(c.stats.get("primary_rate_robot", 11.0))
	var out: Array = []
	out.append(["Ráfaga", ("Miniguns en ambos brazos" if c.dual_primary else "Rifle") + " · %d disparos/s · %.0f de daño" % [int(rate), base_stat(c, "primary_damage") * c.gun_affinity]])
	out.append(["Cañón", ("Artillería de hombro (retroceso largo)" if c.heavy_artillery else "Cañón pesado con daño en área") + " · %d de daño cada %.1f s" % [roundi(base_stat(c, "secondary_damage") * c.gun_affinity), base_stat(c, "secondary_cooldown")]])
	if c.salvo_kind == ChassisData.SalvoKind.SHURIKENS:
		out.append(["Salva", "6 shurikens: abanico o ráfaga al blanco"])
	else:
		out.append(["Salva", "%d misiles en parábola · con Temperatura ≥ 75 %% hace PURGA" % int(c.stats.get("salvo_count", 8))])
	if c.melee != null:
		out.append(["Cuerpo a cuerpo", "%s · combo de %d golpes%s" % [c.melee.weapon_name, c.melee.combo.size(), " · doble hoja" if c.melee.dual_wield else ""]])
	return out

const SPECIAL_DESC: Dictionary = {
	MeleeData.Special.DRILL_DASH: "Embestida giratoria invulnerable que atraviesa la horda.",
	MeleeData.Special.STATIC_BURST: "Onda de 360° que aturde y borra proyectiles.",
	MeleeData.Special.SLASH_WAVE: "Corte de energía que viaja lejos.",
	MeleeData.Special.OVERLOAD_SPIN: "Carga con frente invulnerable y tajo de 360°; luego se sobrecalienta.",
	MeleeData.Special.ERUPTION: "Embestida y explosión ígnea que eleva a la horda.",
	MeleeData.Special.INFERNO_DASH: "Asalto que deja un rastro de fuego que quema a quien lo pisa.",
	MeleeData.Special.BERSERKER: "Furia térmica: más velocidad de ataque, empuje y daño; al terminar se calienta y va más lento.",
}
const VEHICLE_DESC: Dictionary = {
	ChassisData.VehicleSpecial.RAIL_CANNON: "Cañón de riel que atraviesa la horda.",
	ChassisData.VehicleSpecial.LIGHTNING_DASH: "Esquiva relámpago que electrocuta al pasar.",
	ChassisData.VehicleSpecial.DRIFT_SPIN: "Derrape en círculo que barre a los zombis.",
	ChassisData.VehicleSpecial.STORM_CANNON: "Andanada de artillería en área.",
	ChassisData.VehicleSpecial.METEOR_STRIKE: "Embestida ígnea invulnerable hacia la mira.",
	ChassisData.VehicleSpecial.SHURIKEN_DIVE: "Picada hacia la mira soltando abanicos de shurikens al suelo; remonta sola.",
}

static func _special_figure(c: ChassisData) -> String:
	if c.melee.special_step == null:
		return ""
	return " %d de daño por golpe · recarga %.0f s." % [roundi(c.melee.special_step.damage * c.melee_affinity), c.melee.special_cooldown]

## [título, descripción] de todas las habilidades del chasis.
static func ability_rows(c: ChassisData) -> Array:
	var out: Array = []
	if c.melee != null:
		out.append(["ESPECIAL · " + c.melee.special_name.to_upper(), String(SPECIAL_DESC.get(c.melee.special, "")) + _special_figure(c)])
	if c.can_transform and c.vehicle != ChassisData.Vehicle.NONE:
		var v: String = String(VEHICLE_DESC.get(c.vehicle_special, ""))
		out.append(["%s · %s" % [c.vehicle_name, c.vehicle_special_name.to_upper()], "Forma vehículo (transformar). " + v + " %d de daño base · recarga %.0f s." % [roundi(c.vehicle_special_damage * c.gun_affinity), c.vehicle_special_cooldown]])
	if c.guardian_mode:
		if c.style == ChassisData.Style.M9:
			out.append([c.guardian_name, "Tercera forma (T): helicóptero de asalto con miniguns en las alas, artillería y misiles. Sin espadas."])
		else:
			out.append([c.guardian_name, "Tercera forma: vuela bajo y conserva espada y armas."])
	if c.fusion_blade:
		out.append(["FUSIÓN ÍGNEA", "T (LB+L3) enciende la hoja: más daño, ruptura y alcance, pero sube la Temperatura."])
	if c.dual_primary:
		out.append(["MINIGUNS DOBLES", "La ráfaga alterna ambos brazos con poco calor por disparo."])
	return out

# =====================================================================
# Visor 3D (SubViewport propio, sin luces)
# =====================================================================
func _make_viewer() -> void:
	_destroy_viewer()
	_view_container = SubViewportContainer.new()
	_view_container.stretch = true
	# Celular: el visor a media resolución (solo el visor; HUD y textos intactos).
	_view_container.stretch_shrink = 2 if _mobile_profile() else 1
	_view_container.mouse_filter = Control.MOUSE_FILTER_STOP
	_view_container.gui_input.connect(_on_view_input)
	_root.add_child(_view_container)
	_root.move_child(_view_container, _view_frame.get_index() + 1)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = false
	_viewport.msaa_3d = Viewport.MSAA_DISABLED if _mobile_profile() else Viewport.MSAA_2X
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_view_container.add_child(_viewport)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.03, 0.07, 0.1)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.78, 0.82, 0.9)
	e.ambient_light_energy = 1.25
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.glow_enabled = not _mobile_profile()
	e.glow_intensity = 0.6
	env.environment = e
	_viewport.add_child(env)
	# Plataforma con anillo emisivo (sin luz)
	var plat := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 6.5
	cyl.bottom_radius = 7.0
	cyl.height = 0.5
	plat.mesh = cyl
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(0.12, 0.15, 0.18)
	pm.roughness = 0.8
	plat.material_override = pm
	plat.position = Vector3(0, -0.25, 0)
	_viewport.add_child(plat)
	var ring := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 6.3
	tor.outer_radius = 6.6
	ring.mesh = tor
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = Color(0.4, 0.85, 1.0)
	ring.material_override = rm
	ring.position = Vector3(0, 0.02, 0)
	_viewport.add_child(ring)
	_model_pivot = Node3D.new()
	_viewport.add_child(_model_pivot)
	_camera = Camera3D.new()
	_camera.fov = 40.0
	_viewport.add_child(_camera)

func _destroy_viewer() -> void:
	if is_instance_valid(_viewport):
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if is_instance_valid(_view_container):
		_view_container.get_parent().remove_child(_view_container)
		_view_container.free()
	_view_container = null
	_viewport = null
	_model_pivot = null
	_model = null
	_camera = null

func _mobile_profile() -> bool:
	return OS.has_feature("web_android") or OS.has_feature("web_ios") or OS.has_feature("mobile") \
		or (hud != null and hud.touch_layout_active())

func _show_model(c: ChassisData) -> void:
	if _model_pivot == null:
		return
	if is_instance_valid(_model):
		_model.free()
	_model_fold = null
	_model = ChassisBuilder.build_visual(c)
	_model_pivot.add_child(_model)
	_apply_form()

var _model_fold: TransformFold = null

func preview_model() -> Node3D:
	return _model

func _apply_form() -> void:
	if not is_instance_valid(_model):
		return
	var c := selected_chassis()
	var rf := _model.get_node_or_null("RobotForm") as Node3D
	var jf := _model.get_node_or_null("JetForm") as Node3D
	var veh: bool = form == Form.VEHICLE and jf != null
	if rf != null:
		rf.visible = not veh
	if jf != null:
		jf.visible = veh
	var third: bool = form == Form.THIRD
	var hf := _model.get_node_or_null("HeliForm") as Node3D
	if hf != null:
		hf.visible = third
		if rf != null and third:
			rf.visible = false
	# E7: guardián del GV-3 con su pose real (alas y proa abiertas), no un robot encogido.
	var frame := _model.find_child("Airframe", true, false) as Node3D
	if _model_fold == null and frame != null and c != null:
		_model_fold = TransformFold.create(_model, c.height, frame.position.y, c.vehicle)
	var gerwalk: bool = third and hf == null and _model_fold != null and _model_fold.has_gerwalk()
	# Tercera forma sin modelo propio: piernas recogidas.
	var tuck: bool = third and hf == null and not gerwalk
	for pn: String in ["Hip_L", "Hip_R"]:
		var p := _model.find_child(pn, true, false) as Node3D
		if p != null:
			p.rotation.x = deg_to_rad(55.0) if tuck else 0.0
	for pn: String in ["Knee_L", "Knee_R"]:
		var p := _model.find_child(pn, true, false) as Node3D
		if p != null:
			p.rotation.x = deg_to_rad(-90.0) if tuck else 0.0
	if _model_fold != null and _model_fold.has_gerwalk():
		if gerwalk:
			_model_fold.apply(0.0, 1.0)
		else:
			_model_fold.reset()
	_model_pivot.position.y = 3.0 if tuck else (1.5 if third and not gerwalk else 0.0)
	var h: float = c.height if c != null else 8.0
	var dist: float = h * (2.1 if veh else (2.3 if (third and hf != null) else (2.05 if third else 1.75)))
	var look_y: float = h * (0.25 if veh else 0.55) + _model_pivot.position.y * 0.6
	var cam_up: float = h * 0.18
	if veh and c != null and c.vehicle_flies():
		look_y = 3.0
		cam_up = h * 0.95   # vehículos voladores: vista desde arriba para leer las alas
	_camera.look_at_from_position(Vector3(0.0, look_y + cam_up, dist), Vector3(0.0, look_y, 0.0))

func _on_view_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_dragging = (event as InputEventMouseButton).pressed
		_idle_t = 0.0
	elif event is InputEventMouseMotion and (_dragging or ((event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT) != 0):
		rotate_preview((event as InputEventMouseMotion).relative.x * 0.01)

func rotate_preview(d: float) -> void:
	_yaw += d
	_idle_t = 0.0

func preview_yaw() -> float:
	return _yaw

# =====================================================================
# Elegir → pantalla de carga
# =====================================================================
func confirm() -> void:
	if not _open or is_loading():
		return
	_pending = selected_chassis()
	if _pending == null:
		return
	_loading_t = 0.0
	_loading_applied = false
	_loading.visible = true
	_continue_btn.visible = false
	_loading_label.text = "CARGANDO · %s" % _pending.display_name.to_upper()
	_loading_bar.value = 0.0

## Muestra "CONTINUAR · OLEADA N" (solo en el primer hangar, sin botón VOLVER).
func offer_run(run: Dictionary) -> void:
	_saved_run = run
	_continue_btn.visible = _open and not can_cancel and not run.is_empty()
	if _continue_btn.visible:
		var lv: int = int(run.get("level", 0))
		_continue_btn.text = "CONTINUAR · %sOLEADA %d" % ["NIVEL %d · " % lv if lv > 0 else "", int(run.wave) + 1]
		var c: ChassisData = RunSave.chassis_of(run)
		if c != null and chassis_list.has(c):
			_select(chassis_list.find(c))

func continue_run() -> void:
	if _saved_run.is_empty() or not _open or is_loading():
		return
	var c: ChassisData = RunSave.chassis_of(_saved_run)
	if c != null and chassis_list.has(c):
		_select(chassis_list.find(c))
	continue_chosen.emit(_saved_run)
	confirm()

func _process(delta: float) -> void:
	# Web: el navegador concede la captura del ratón con retraso, a veces ya con el menú abierto.
	if is_open() and DisplayServer.get_name() != "headless" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not _open:
		return
	var dt: float = minf(delta / maxf(Engine.time_scale, 0.001), 0.1)
	if is_loading():
		_loading_t += dt
		_loading_bar.value = clampf(_loading_t / LOAD_TIME, 0.0, 1.0)
		if not _loading_applied and _loading_t >= LOAD_TIME * 0.35:
			_loading_applied = true
			chassis_chosen.emit(_pending)   # el HUD aplica el chasis (con el árbol aún congelado)
		if _loading_t >= LOAD_TIME:
			_finish_close()
		return
	_idle_t += dt
	if not _dragging and _idle_t > 1.5:
		_yaw += dt * 0.45
	if _model_pivot != null:
		_model_pivot.rotation.y = _yaw
		var rotor := _model.find_child("HeliRotor", true, false) as Node3D if is_instance_valid(_model) else null
		if rotor != null and rotor.visible:
			rotor.rotate_y(dt * 18.0)

## Teclas y mando en el tick de física: con un cuadro lento (cargar un modelo) una
## pulsación corta empezaba y terminaba entre dos _process y se perdía.
func _physics_process(_delta: float) -> void:
	if _open and not is_loading() and not covered:
		_poll_keys()

func _poll_keys() -> void:
	if Input.is_action_just_pressed(&"ui_down"):
		_select(selected + 1)
	elif Input.is_action_just_pressed(&"ui_up"):
		_select(selected - 1)
	elif Input.is_action_just_pressed(&"ui_right"):
		_cycle_form(1)
	elif Input.is_action_just_pressed(&"ui_left"):
		_cycle_form(-1)
	elif Input.is_action_just_pressed(&"ui_accept"):
		confirm()
	elif Input.is_action_just_pressed(&"ui_cancel"):
		close()

func _cycle_form(step: int) -> void:
	for k: int in 3:
		var f: int = wrapi(int(form) + step * (k + 1), 0, 3)
		var c := selected_chassis()
		if f == Form.ROBOT or (f == Form.VEHICLE and c.can_transform) or (f == Form.THIRD and c.guardian_mode):
			_set_form(f)
			return

func _unhandled_key_input(event: InputEvent) -> void:
	if is_top_open() and event.is_action_pressed(&"ui_cancel"):
		close_top()
		get_viewport().set_input_as_handled()
		return
	if not _open or is_loading() or covered or not event.is_pressed():
		return
	var k := event as InputEventKey
	if k != null and k.physical_keycode >= KEY_1 and k.physical_keycode <= KEY_9:
		var i: int = int(k.physical_keycode - KEY_1)
		if i < chassis_list.size():
			_select(i)
			get_viewport().set_input_as_handled()
