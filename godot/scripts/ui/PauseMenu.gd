class_name PauseMenu
extends CanvasLayer
## Menú de pausa (Esc / P / Start del mando / botón II táctil).
## Pausa el árbol (get_tree().paused), libera el ratón y lo vuelve a capturar al
## reanudar. Páginas:
##   PAUSA   → Reanudar · Combos · Cambiar robot · Ajustes · Build · Reiniciar oleada · Salir
##   AJUSTES → Pantalla, Gráficos, Audio y Controles (se aplican al instante y se
##             guardan en user://settings.cfg vía el autoload Settings)
##   BUILD   → piezas equipadas por ranura (color de rareza), bonificaciones
##             totales, mejoras de oleada y récord de cadena BREAK.
##   ESTADÍSTICAS → resumen de MatchStats (tiempo por oleada, golpes más usados,
##             muertes…) con botón Copiar para compartir la prueba de juego.
## Navegable con ratón, táctil y mando (foco en el primer botón al abrir).
## Salir se oculta en web (el navegador no deja cerrar la pestaña).

signal opened
signal closed

const C_HUD := Color(0.55, 0.92, 1.0)
const C_DIM := Color(0.55, 0.65, 0.72)
const C_OK := Color(0.45, 1.0, 0.6)

## Ajustes táctiles del esquema MOBA (pruebas).
var touch_scale_slider: HSlider
var resolution_option: OptionButton
## Web y celular: alto de la imagen 3D (Settings.RES_HEIGHTS). En PC se usa resolution_option.
var height_option: OptionButton
var _heights: PackedInt32Array = []
var _fullscreen_check: CheckButton
## Lo que se está dibujando de verdad (resolución y efectos), en las dos pestañas.
var _live_labels: Array[Label] = []
var _live_t: float = 0.0
var _touch_menu: bool = false
var _picker: Panel
## UI Fase B: selector de calidad, escala 3D, aviso de reinicio y botón Reiniciar escena.
var quality_option: OptionButton
var render_scale_slider: HSlider
var restart_hint: Label
var restart_scene_btn: Button
var touch_opacity_slider: HSlider
## Multijugador N1: crear / unirse / salir (página "net").
var net_status_label: Label
var net_ip_edit: LineEdit
var net_host_btn: Button
var net_join_btn: Button
var net_leave_btn: Button
## Sala con código: crear, escribir el código y entrar.
var net_code_edit: LineEdit
var net_room_join_btn: Button
var net_room_host_btn: Button
var net_code_label: Label
var _net_code_row: Control
var _net_share_btn: Button
var _net_offline_box: Control
var _net_ip_box: Control
var _net_keypad: Control
var _net_update_btn: Button
## La página en línea se abrió desde el hangar: "Volver" regresa a él.
var _from_hangar: bool = false
var _was_paused: bool = false
var mecha: MechaController
var hud: HUD
var director: WaveDirector
var stats: MatchStats
var _stats_label: Label

var _dim: ColorRect
var _panel: Panel
var _title: Label
var _pages: Dictionary = {}          # nombre → Control
var _first_focus: Dictionary = {}    # nombre → Control
var _restart_btn: Button
var _hangar_btn: Button
var _quit_btn: Button
var _summary: Label
var _build_box: VBoxContainer
var _was_captured: bool = false
var _glb_was: bool = true
var _editing_touch: bool = false
## Pantalla COMBOS: pestaña de Ajustes con acceso directo desde la pausa y con F1.
var moves_view: MovesView
var _tabs: TabContainer
var _area: Control
var _moves_btn: Button
var _guide_btn: Button
var _edit_end_frame: int = -1

func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	visible = false
	_bind.call_deferred()

func _bind() -> void:
	for p: Node in get_tree().get_nodes_in_group(&"player"):
		if int(p.get("player_index")) == 0:
			mecha = p as MechaController
	var root: Node = get_parent()
	if root != null:
		hud = root.find_child("HUD", true, false) as HUD
		director = root.find_child("WaveDirector", true, false) as WaveDirector
		stats = root.find_child("MatchStats", true, false) as MatchStats
	if hud != null and hud.hangar_screen != null:
		hud.hangar_screen.online_pressed.connect(open_net_from_hangar)
	# Ajustes que dependen de la escena (sol, entorno) ahora que existe.
	Settings._apply_to_scene()

# =====================================================================
# Abrir / cerrar
# =====================================================================
func _process(_delta: float) -> void:
	# Web: el navegador concede la captura del ratón con retraso, a veces ya con el menú abierto.
	if visible and DisplayServer.get_name() != "headless" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if visible and (_pages["settings"] as Control).visible:
		_live_t -= _delta
		if _live_t <= 0.0:
			_live_t = 0.25
			_refresh_live()
	if _editing_touch or Engine.get_process_frames() == _edit_end_frame:
		return
	var tc := _touch_controls()
	if tc != null and tc.guide_blocks_input():
		return   # la guía de botones se cierra sola con cualquier pulsación
	if hud != null and hud.is_hangar_screen_open():
		if visible and _from_hangar and Input.is_action_just_pressed(InputSetup.PAUSE):
			close()
		return   # el hangar usa Esc para volver; la pausa no se abre encima
	if Input.is_action_just_pressed(InputSetup.PAUSE) and not (get_viewport().gui_get_focus_owner() is LineEdit and not visible):
		toggle()

## Botón o gesto "atrás" de Android: hace lo mismo que Esc (pausa, vuelve o cierra la guía).
func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_GO_BACK_REQUEST or not is_inside_tree():
		return
	if hud != null and hud.is_hangar_screen_open() and hud.hangar_screen.is_top_open():
		hud.hangar_screen.close_top()
		return
	for a: StringName in [InputSetup.PAUSE, &"ui_cancel"]:
		Input.action_press(a)
	await get_tree().process_frame
	await get_tree().process_frame
	for a: StringName in [InputSetup.PAUSE, &"ui_cancel"]:
		Input.action_release(a)

## F1: abre los combos del robot actual; otra vez, vuelve al juego.
func _unhandled_input(event: InputEvent) -> void:
	# B del mando: vuelve atrás (en la página principal, al juego).
	var pad := event as InputEventJoypadButton
	if pad != null and pad.pressed and pad.button_index == JOY_BUTTON_B and visible:
		toggle()
		get_viewport().set_input_as_handled()
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.physical_keycode != KEY_F1 or _editing_touch:
		return
	if hud != null and hud.is_picker_open():
		return
	if visible and moves_view.is_visible_in_tree():
		close()
	else:
		open_moves()
	get_viewport().set_input_as_handled()

func open_moves() -> void:
	open()
	_show_page("settings")
	_tabs.current_tab = _tabs.get_tab_count() - 1
	moves_view.focus_first()

const TAB_LIVE: int = 2   # Pantalla y Gráficos: el juego se ve detrás mientras se ajusta

## La pestaña COMBOS usa casi toda la pantalla. Pantalla y Gráficos despejan el fondo y corren
## el panel a la izquierda, para ver el cambio al instante. En celular el menú va más grande.
func _on_tab_changed(_i: int) -> void:
	var in_settings: bool = (_pages["settings"] as Control).visible
	var combos: bool = moves_view != null and in_settings and _tabs.current_tab == _tabs.get_tab_count() - 1
	var live: bool = in_settings and _tabs.current_tab < TAB_LIVE
	var half := Vector2(620, 470) if combos else Vector2(470, 340)
	var view: Vector2 = get_viewport().get_visible_rect().size
	var k: float = 1.0
	if _touch_menu:
		k = clampf(minf((view.y - 24.0) / (half.y * 2.0), (view.x - 24.0) / (half.x * 2.0)), 1.0, 1.5)
	_panel.pivot_offset = half
	_panel.scale = Vector2(k, k)
	var shift: float = maxf(0.0, view.x * 0.5 - half.x * k - 24.0) if live else 0.0
	_panel.offset_left = -half.x - shift
	_panel.offset_right = half.x - shift
	_panel.offset_top = -half.y
	_panel.offset_bottom = half.y
	_dim.color.a = 0.08 if live else 0.62
	_area.size = half * 2.0 - Vector2(64, 100)
	_tabs.custom_minimum_size = _area.size - Vector2(0, 62)
	if in_settings:
		_title.text = "COMBOS Y COMANDOS" if combos else "AJUSTES"
		_refresh_graphics_state()
	if combos and hud != null and mecha != null:
		moves_view.open_for(hud.chassis_options(), mecha.chassis, hud.input_device())

## Botón "JUGAR EN LÍNEA" del hangar.
func open_net_from_hangar() -> void:
	open()
	_from_hangar = true
	hud.hangar_screen.covered = true
	_show_page("net")

func is_open() -> bool:
	return visible

func toggle() -> void:
	if visible:
		if _picker != null:
			_close_picker()
		elif _pages.get("main") != null and not (_pages["main"] as Control).visible:
			_show_page("main")  # Esc dentro de Ajustes/Build vuelve atrás
		else:
			close()
	else:
		open()

func open() -> void:
	if visible:
		return
	visible = true
	_was_paused = get_tree().paused
	get_tree().paused = not NetSession.blocks_pause()   # en línea el juego sigue
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_glb_was = Settings.glb_models
	_touch_menu = hud != null and hud.input_device() == MoveList.Device.TOUCH
	_touch_lists()
	_refresh()
	_show_page("main")
	opened.emit()

func close() -> void:
	if not visible:
		return
	visible = false
	Settings.save_settings()
	# Encima del hangar entre oleadas el juego ya estaba detenido: se deja como estaba.
	get_tree().paused = _from_hangar and _was_paused and not NetSession.blocks_pause()
	if _from_hangar:
		_from_hangar = false
		_was_captured = false
		if hud != null and hud.hangar_screen != null:
			hud.hangar_screen.covered = false
	Input.action_release(InputSetup.PAUSE)  # el botón táctil no recibe el "soltar" en pausa
	if _was_captured and mecha != null:
		mecha.camera_rig.capture_mouse(true)
	closed.emit()

# =====================================================================
# Acciones
# =====================================================================
## Reconstruye la escena con el perfil vigente (aplica lo pendiente).
func restart_scene() -> void:
	Settings.restart_scene()

func _refresh_graphics_state() -> void:
	if render_scale_slider != null and not is_equal_approx(render_scale_slider.value, Settings.render_scale):
		render_scale_slider.value = Settings.render_scale
	if quality_option != null:
		quality_option.select(0 if Settings.quality_auto else int(Settings.quality) + 1)
		_quality_info.text = (PHONE_ULTRA if Settings.is_phone() and Settings.quality == Settings.Quality.ULTRA else QUALITY_INFO[int(Settings.quality)]) + (WEB_INFO if Settings.is_web_or_mobile() else "")
	if height_option != null:
		_fill_heights()
	_refresh_live()
	if restart_hint == null:
		return
	var pending: PackedStringArray = Settings.pending_restart()
	var names: PackedStringArray = []
	for k: String in pending:
		names.append(String(Settings.RESTART_LABELS.get(k, k)))
	restart_scene_btn.visible = not pending.is_empty()
	restart_hint.text = "Requiere reiniciar la escena: " + ", ".join(names) if not pending.is_empty() else ""
	restart_hint.visible = not pending.is_empty()

const QUALITY_INFO: PackedStringArray = [
	"Baja: la más rápida. Sin sombras ni contorno de tinta, imagen más suave y menos partículas.",
	"Media: equilibrio. Sombras, contorno de tinta y brillo.",
	"Alta: imagen más nítida, sombras detalladas y lejanas, y toda la decoración.",
	"Ultra: el máximo detalle. Bordes suavizados, sombras a gran distancia y más partículas.",
]
const PHONE_ULTRA: String = "Ultra: resolución completa, sombras a gran distancia y más partículas. Calienta y gasta más batería."
const WEB_INFO: String = " En el navegador se recortan algunos efectos para no agotar la memoria."
var _quality_info: Label

## Resolución y efectos que se dibujan ahora, no los que se pidieron.
func _refresh_live() -> void:
	if _live_labels.is_empty():
		return
	if _fullscreen_check != null:
		_fullscreen_check.set_pressed_no_signal(bool(JavaScriptBridge.eval("!!(window.GavScreen && GavScreen.on())", true)))
	var win: Vector2i = get_tree().root.size
	var r: Vector2i = Settings.render_size()
	var p: Dictionary = Settings.profile()
	var auto_cut: bool = r.y + 2 < int(win.y * Settings.chosen_3d_scale(win))
	_live_labels[0].text = "Imagen 3D: %d × %d de %d × %d (%d %%)%s" % [r.x, r.y, win.x, win.y,
		roundi(100.0 * r.y / maxf(win.y, 1.0)), "\nReducida por «Mantener 60 FPS». Elige una resolución fija para impedirlo." if auto_cut else ""]
	_live_labels[1].text = "Ahora: %d × %d · sombras %s · decoración %d %% · partículas %d %%" % [r.x, r.y,
		str(int(p.shadow)) if p.shadows else "no", roundi(float(p.decor) * 100.0), roundi(float(p.particles) * 100.0)]
	if Settings.is_safe_mode():
		_live_labels[1].text += "\nModo liviano: la partida anterior se cerró de golpe. Vuelve a elegir la calidad para quitarlo."

func _height_name(h: int) -> String:
	if h == Settings.RES_AUTO:
		return "Automática (dinámica)"
	var win: Vector2i = get_tree().root.size
	if h == Settings.RES_NATIVE:
		return "Nativa (%d × %d)" % [win.x, win.y]
	var k: float = float(h) / maxf(mini(win.x, win.y), 1.0)
	return "%dp (%d × %d)" % [h, roundi(win.x * k), roundi(win.y * k)]

## Las opciones dependen de la pantalla: cambian al girar o al entrar a pantalla completa.
func _fill_heights() -> void:
	var now: PackedInt32Array = Settings.available_heights(get_tree().root.size)
	if Settings.res_height > 0 and not now.has(Settings.res_height):
		now.append(Settings.res_height)
	var names: Array = Array(now).map(_height_name)
	if now != _heights or height_option.get_item_text(1) != names[1]:
		_heights = now
		height_option.clear()
		for n: String in names:
			height_option.add_item(n)
	height_option.select(maxi(_heights.find(Settings.res_height), 0))

## Celular: un PopupMenu es otra ventana y no recibe los toques (se abría y se cerraba sin
## dejar elegir). Encima de cada lista va un botón que muestra las opciones dentro del panel.
func _touch_lists() -> void:
	_close_picker()
	for n: Node in _panel.find_children("TouchList", "Button", true, false):
		(n as Button).visible = _touch_menu

func _close_picker() -> void:
	if _picker != null:
		_picker.queue_free()
		_picker = null

func _open_picker(title: String, o: OptionButton) -> void:
	_close_picker()
	_picker = Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.06, 0.09, 1.0)
	_picker.add_theme_stylebox_override(&"panel", sb)
	_picker.position = _area.position
	_picker.size = _area.size
	_panel.add_child(_picker)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.add_theme_constant_override(&"separation", 8)
	_picker.add_child(col)
	_label(col, title, 24, C_HUD)
	for i: int in o.item_count:
		var b := _button(col, o.get_item_text(i), func() -> void:
			_close_picker()
			o.select(i)
			o.item_selected.emit(i))
		if i == o.selected:
			b.add_theme_color_override(&"font_color", C_OK)
			b.text = "• " + b.text
	_button(col, "Cancelar", _close_picker)

## Web: la página pide la pantalla completa (dentro del toque reciente) y el modo horizontal.
func _web_fullscreen(on: bool) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.GavScreen && GavScreen.set(%s)" % ("true" if on else "false"), true)

func restart_wave() -> void:
	if director != null and director.is_running():
		director.restart_wave()
	close()

func open_hangar() -> void:
	close()
	if hud != null:
		hud.open_hangar_screen()

func quit_game() -> void:
	Settings.save_settings()
	if stats != null:
		stats.finish("salir")
	if OS.has_feature("web"):
		return
	get_tree().paused = false
	get_tree().quit()

## Etapa 4.5: editor de botones táctiles. El menú se oculta (el juego sigue en
## pausa) y vuelve a Ajustes al pulsar «Listo».
func start_touch_edit() -> void:
	var tc := _touch_controls()
	if tc == null or _editing_touch:
		return
	_editing_touch = true
	visible = false
	tc.edit_finished.connect(_on_touch_edit_done, CONNECT_ONE_SHOT)
	tc.begin_edit()

## Celular: la misma guía que sale la primera vez. Al cerrarla vuelve la pausa.
func start_touch_guide() -> void:
	var tc := _touch_controls()
	if tc == null:
		return
	visible = false
	tc.guide_finished.connect(func() -> void: visible = true, CONNECT_ONE_SHOT)
	tc.begin_guide()

func is_editing_touch() -> bool:
	return _editing_touch

func _on_touch_edit_done() -> void:
	_editing_touch = false
	_edit_end_frame = Engine.get_process_frames()
	visible = true
	_show_page("settings")

func _touch_controls() -> TouchControls:
	var root: Node = get_parent()
	return root.find_child("TouchControls", true, false) as TouchControls if root != null else null

func _hangar_allowed() -> bool:
	return _hangar_block() == ""

## Por qué no se puede cambiar de robot ahora ("" = se puede). En línea la partida no se
## detiene con el hangar abierto, así que ahí sigue siendo solo entre oleadas.
func _hangar_block() -> String:
	if director == null or not director.is_running() or director.phase == WaveDirector.Phase.INTERMISSION:
		return ""
	if director.phase in [WaveDirector.Phase.VICTORY, WaveDirector.Phase.OVER] or NetSession.is_online():
		return "entre oleadas"
	return "" if mecha == null or mecha.alive else "al reaparecer"

# =====================================================================
# Construcción de la interfaz (por código, sin escenas extra)
# =====================================================================
func _build() -> void:
	_dim = ColorRect.new()
	_dim.color = Color(0.0, 0.02, 0.04, 0.62)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_dim)
	_panel = Panel.new()
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.5
	_panel.anchor_bottom = 0.5
	_panel.offset_left = -470
	_panel.offset_right = 470
	_panel.offset_top = -340
	_panel.offset_bottom = 340
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.06, 0.09, 0.95)
	sb.border_color = C_HUD
	sb.set_border_width_all(1)
	sb.border_width_top = 4
	sb.set_corner_radius_all(10)
	_panel.add_theme_stylebox_override(&"panel", sb)
	add_child(_panel)
	_title = _label(_panel, "PAUSA", 32, C_HUD)
	_title.position = Vector2(32, 18)
	var area := Control.new()
	area.position = Vector2(32, 76)
	area.size = Vector2(876, 580)
	_panel.add_child(area)
	_area = area
	_pages["main"] = _build_main(area)
	_pages["settings"] = _build_settings(area)
	_pages["build"] = _build_build(area)
	_pages["stats"] = _build_stats(area)
	_pages["net"] = _build_net(area)
	NetSession.status_changed.connect(func(_t: String) -> void: _refresh_net())

func _show_page(page: String) -> void:
	_close_picker()
	for k: String in _pages:
		(_pages[k] as Control).visible = k == page
	_title.text = {"main": "PAUSA", "settings": "AJUSTES", "build": "BUILD", "stats": "ESTADÍSTICAS DE LA PARTIDA",
		"net": "JUGAR EN LÍNEA"}[page]
	_on_tab_changed(0)
	if page == "net":
		_refresh_net()
	if page == "build":
		_refresh_build()
	if page == "stats" and stats != null:
		_stats_label.text = stats.summary_text()
	var f: Control = _first_focus.get(page)
	if f != null and f.is_inside_tree():
		f.grab_focus()

func _build_main(area: Control) -> Control:
	var page := HBoxContainer.new()
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.add_theme_constant_override(&"separation", 32)
	area.add_child(page)
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(330, 0)
	col.add_theme_constant_override(&"separation", 6)
	page.add_child(col)
	var resume := _button(col, "Reanudar  (Esc)", close)
	_first_focus["main"] = resume
	_moves_btn = _button(col, "Combos y comandos  (F1)", open_moves)
	_hangar_btn = _button(col, "Cambiar robot", open_hangar)
	_button(col, "Ajustes", func() -> void:
		_tabs.current_tab = 0
		_show_page("settings"))
	_button(col, "Build y piezas", func() -> void: _show_page("build"))
	_button(col, "Estadísticas", func() -> void: _show_page("stats"))
	_button(col, "Jugar en línea", func() -> void: _show_page("net"))
	_restart_btn = _button(col, "Reiniciar oleada", restart_wave)
	_quit_btn = _button(col, "Salir del juego", quit_game)
	_quit_btn.visible = not OS.has_feature("web")
	var squad_btn: Button = _button(col, "", func() -> void: pass)
	var squad_text := func() -> void: squad_btn.text = "Escuadra aliada: %d" % Settings.squad_size
	squad_text.call()
	squad_btn.pressed.connect(func() -> void:
		Settings.squad_size = (Settings.squad_size + 1) % (SquadController.MAX_ALLIES + 1)
		squad_text.call()
		Settings.apply())
	_guide_btn = _button(col, "Ver botones en pantalla", start_touch_guide)
	for b: Node in col.get_children():   # 11 botones: todos dentro del panel
		(b as Button).custom_minimum_size.y = 46.0
	_summary = _label(page, "", 18, Color(0.88, 0.95, 1.0))
	_summary.custom_minimum_size = Vector2(500, 0)
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return page

func _refresh() -> void:
	var lines: Array[String] = []
	if mecha != null and mecha.chassis != null:
		lines.append("%s · %s" % [mecha.chassis.display_name, mecha.chassis.role])
	if director != null:
		lines.append("Oleada %d · bajas %d · récord oleada %d" % [director.wave, director.kills, director.best_wave])
	lines.append("Mejor cadena BREAK: ×%d" % GameFeelManager.best_break_chain)
	lines.append("")
	var touch: bool = hud != null and hud.input_device() == MoveList.Device.TOUCH
	if not touch:
		lines.append("Esc / Start: reanudar · flechas o stick: navegar")
	_summary.text = "\n".join(lines)
	(_first_focus["main"] as Button).text = "Reanudar" if touch else "Reanudar  (Esc)"
	_guide_btn.visible = touch
	_moves_btn.text = "Combos y comandos" + ("  (F1)" if hud != null and hud.input_device() == MoveList.Device.PC else "")
	_restart_btn.disabled = director == null or not director.is_running() or NetSession.is_client() or director.endurance
	var block: String = _hangar_block()
	_hangar_btn.disabled = block != ""
	_hangar_btn.text = "Cambiar robot" + (" (%s)" % block if block != "" else "")

# ---------------------------------------------------------------------
func _build_settings(area: Control) -> Control:
	var page := VBoxContainer.new()
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.add_theme_constant_override(&"separation", 8)
	area.add_child(page)
	var tabs := TabContainer.new()
	tabs.custom_minimum_size = Vector2(876, 500)
	tabs.add_theme_font_size_override(&"font_size", 18)
	page.add_child(tabs)
	_tabs = tabs
	# --- Pantalla ---
	var disp := _tab(tabs, "Pantalla")
	var desktop: bool = not Settings.is_web_or_mobile()
	if desktop:
		var wm := _option(disp, "Modo de ventana", Array(Settings.WINDOW_MODE_NAMES), int(Settings.window_mode), func(i: int) -> void:
			Settings.set_window_mode(i))
		_first_focus["settings"] = wm
	elif OS.has_feature("web"):
		_fullscreen_check = _check(disp, "Pantalla completa", false, _web_fullscreen)
	# PC: solo las resoluciones que caben en el monitor (Nativa siempre).
	var avail: PackedInt32Array = Settings.available_resolutions(DisplayServer.screen_get_size())
	var res_names: Array = []
	for i: int in avail:
		res_names.append(String(Settings.RESOLUTIONS[i].name))
	resolution_option = _option(disp, "Resolución", res_names, maxi(avail.find(Settings.resolution_index), 0), func(i: int) -> void:
		Settings.set_resolution(avail[i]))
	(resolution_option.get_parent() as Control).visible = desktop
	if not desktop:
		height_option = _option(disp, "Resolución", ["", ""], 0, func(i: int) -> void:
			Settings.set_res_height(_heights[i]))
		_first_focus["settings"] = height_option
	render_scale_slider = _slider(disp, "Escala de resolución 3D", Settings.render_scale, 0.5, 1.0, 0.05, func(v: float) -> void:
		if not is_equal_approx(v, Settings.render_scale):
			Settings.set_render_scale(v), true)
	var live := _label(disp, "", 18, C_OK)
	live.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_live_labels.append(live)
	if not OS.has_feature("web"):   # en el navegador siempre está activo: el interruptor no hacía nada
		_check(disp, "V-Sync (sin cortes en la imagen; desactivar puede subir FPS y calor)", Settings.vsync, func(v: bool) -> void:
			Settings.vsync = v
			Settings.apply())
	_check(disp, "Mantener 60 FPS (ajusta solo lo que esté en automático)", Settings.adaptive, func(v: bool) -> void:
		Settings.set_adaptive(v))
	_option(disp, "Límite de FPS (bajar = menos ventilador)", ["Sin límite", "30", "60", "120"],
		maxi(Settings.FPS_OPTIONS.find(Settings.max_fps), 0), func(i: int) -> void:
			Settings.max_fps = Settings.FPS_OPTIONS[i]
			Settings.apply())
	# --- Gráficos ---
	var gfx := _tab(tabs, "Gráficos")
	# Salto visual B: Auto (perfil detectado) + Baja/Media/Alta. En web/móvil se aplica
	# además el modificador Web (sin MSAA ni destellos, menos props y proyectiles).
	var det_name: String = String(Settings.PROFILES[int(Settings.detected_quality)].name)
	quality_option = _option(gfx, "Calidad", ["Auto (%s · %s)" % [det_name, Settings.detected_reason], "Baja (sin sombras)", "Media", "Alta",
		"Ultra"], 0 if Settings.quality_auto else int(Settings.quality) + 1, func(i: int) -> void:
			if i == 0:
				Settings.set_quality_auto()
			else:
				Settings.set_quality(i - 1))
	_quality_info = _label(gfx, "", 18, C_DIM)
	_quality_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not Settings.is_web_or_mobile():
		var gpu := _label(gfx, Settings.gpu_text(), 18, C_DIM)
		gpu.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var live2 := _label(gfx, "", 18, C_OK)
	live2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_live_labels.append(live2)
	# Ajustes que solo cambian al reconstruir la escena (los demás se aplican al instante).
	restart_hint = _label(gfx, "", 16, Color(1.0, 0.78, 0.35))
	restart_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	restart_scene_btn = _button(gfx, "Reiniciar escena", restart_scene)
	Settings.changed.connect(_refresh_graphics_state)
	_refresh_graphics_state()
	_check(gfx, "Mostrar FPS, ms y llamadas de dibujo", Settings.show_fps, func(v: bool) -> void:
		Settings.set_show_fps(v))
	_check(gfx, "Estilo cómic (tinta y sombras duras)", Settings.comic_style, func(v: bool) -> void:
		Settings.comic_style = v
		Settings.apply())
	_check(gfx, "Noche de neón (requiere estilo cómic)", Settings.neon_night, func(v: bool) -> void:
		Settings.neon_night = v
		Settings.apply())
	_check(gfx, "Filtro de visor (líneas y bordes oscuros)", Settings.visor_filter, func(v: bool) -> void:
		Settings.visor_filter = v
		Settings.apply())
	_check(gfx, "Modelos 3D (.glb) donde existan", Settings.glb_models, func(v: bool) -> void:
		Settings.glb_models = v
		Settings.apply()
		if mecha != null and mecha.chassis != null:
			mecha.apply_chassis(mecha.chassis))  # reconstruye el mecha con/sin modelos
	# --- Audio ---
	var aud := _tab(tabs, "Audio")
	_slider(aud, "Volumen general", Settings.master_volume, 0.0, 1.0, 0.05, func(v: float) -> void:
		Settings.master_volume = v
		Settings.apply(), true)
	_slider(aud, "Música", Settings.music_volume, 0.0, 1.0, 0.05, func(v: float) -> void:
		Settings.music_volume = v
		Settings.apply(), true)
	_slider(aud, "Efectos (disparos, golpes, zombis)", Settings.sfx_volume, 0.0, 1.0, 0.05, func(v: float) -> void:
		Settings.sfx_volume = v
		Settings.apply(), true)
	_slider(aud, "Ambiente (propulsores)", Settings.ambient_volume, 0.0, 1.0, 0.05, func(v: float) -> void:
		Settings.ambient_volume = v
		Settings.apply(), true)
	# --- Controles ---
	var ctl := _tab(tabs, "Controles")
	_slider(ctl, "Sensibilidad del ratón", Settings.mouse_sensitivity, 0.2, 3.0, 0.1, func(v: float) -> void:
		Settings.mouse_sensitivity = v
		Settings.apply(), false)
	_slider(ctl, "Sensibilidad del mando", Settings.pad_sensitivity, 0.2, 3.0, 0.1, func(v: float) -> void:
		Settings.pad_sensitivity = v
		Settings.apply(), false)
	_slider(ctl, "Distancia de la cámara", Settings.camera_distance, 0.75, 1.5, 0.05, func(v: float) -> void:
		Settings.camera_distance = v
		Settings.apply(), true)
	_check(ctl, "Vista de cabina (primera persona)", Settings.first_person, func(v: bool) -> void:
		Settings.first_person = v
		Settings.apply())
	_slider(ctl, "Balanceo de la cabina (0 = sin mareo)", Settings.cockpit_bob, 0.0, 1.0, 0.1, func(v: float) -> void:
		Settings.cockpit_bob = v
		Settings.apply(), true)
	_check(ctl, "Invertir eje Y", Settings.invert_y, func(v: bool) -> void:
		Settings.invert_y = v
		Settings.apply())
	_check(ctl, "Mostrar los comandos durante la partida", Settings.show_hints, func(v: bool) -> void:
		Settings.show_hints = v
		Settings.apply())
	_check(ctl, "Controles táctiles en pantalla", Settings.touch_controls, func(v: bool) -> void:
		Settings.touch_controls = v
		Settings.apply())
	# --- Etapa 4.5 · Táctil pro ---
	var tl: TouchLayout = Settings.touch_layout
	_option(ctl, "Distribución táctil", Array(TouchLayout.PRESET_NAMES), int(tl.preset), func(i: int) -> void:
		Settings.touch_layout.apply_preset(i as TouchLayout.Preset)
		Settings.save_touch_layout()
		Settings.apply())
	_button(ctl, "Editar botones táctiles (mover, tamaño, opacidad)", start_touch_edit)
	_check(ctl, "Vibración (Android): golpe, BREAK, purga y daño", tl.vibration, func(v: bool) -> void:
		Settings.touch_layout.vibration = v
		Settings.apply())
	# --- Táctil: joystick, cámara y gestos ---
	var tac := _tab(tabs, "Táctil")
	tac.add_theme_constant_override(&"separation", 8)
	# Esquema MOBA: tamaño y transparencia de todos los botones táctiles.
	touch_scale_slider = _slider(tac, "Escala de los controles táctiles", tl.ui_scale, 0.7, 1.4, 0.05, func(v: float) -> void:
		Settings.touch_layout.ui_scale = v, true)
	touch_opacity_slider = _slider(tac, "Opacidad de los controles táctiles", tl.opacity, 0.25, 1.0, 0.05, func(v: float) -> void:
		Settings.touch_layout.opacity = v, true)
	_slider(tac, "Zona muerta del joystick", tl.deadzone, 0.0, 0.4, 0.01, func(v: float) -> void:
		Settings.touch_layout.deadzone = v, true)
	_slider(tac, "Sensibilidad del joystick", tl.joy_sensitivity, 0.5, 2.0, 0.1, func(v: float) -> void:
		Settings.touch_layout.joy_sensitivity = v, false)
	_check(tac, "Sprint al empujar el joystick hasta el borde", tl.sprint_edge, func(v: bool) -> void:
		Settings.touch_layout.sprint_edge = v)
	_slider(tac, "Cámara: sensibilidad horizontal", tl.look_sens_x, 0.2, 3.0, 0.1, func(v: float) -> void:
		Settings.touch_layout.look_sens_x = v, false)
	_slider(tac, "Cámara: sensibilidad vertical", tl.look_sens_y, 0.2, 3.0, 0.1, func(v: float) -> void:
		Settings.touch_layout.look_sens_y = v, false)
	_slider(tac, "Cámara: aceleración (giros rápidos)", tl.look_accel, 0.0, 1.0, 0.05, func(v: float) -> void:
		Settings.touch_layout.look_accel = v, true)
	_slider(tac, "Asistencia de apuntado", tl.aim_assist, 0.0, 1.0, 0.05, func(v: float) -> void:
		Settings.touch_layout.aim_assist = v
		Settings.apply(), true)
	_check(tac, "Gestos: deslizar = boost · doble toque = fijar · mantener ESPADA = carga", tl.gestures, func(v: bool) -> void:
		Settings.touch_layout.gestures = v)
	# --- Combos (última pestaña) ---
	moves_view = MovesView.new()
	moves_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tab(tabs, "Combos").add_child(moves_view)
	tabs.tab_changed.connect(_on_tab_changed)
	_button(page, "Volver", func() -> void:
		Settings.save_settings()
		_show_page("main"))
	return page

# ---------------------------------------------------------------------
func _build_build(area: Control) -> Control:
	var page := VBoxContainer.new()
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.add_theme_constant_override(&"separation", 10)
	area.add_child(page)
	_build_box = VBoxContainer.new()
	_build_box.add_theme_constant_override(&"separation", 6)
	_build_box.custom_minimum_size = Vector2(876, 500)
	page.add_child(_build_box)
	_first_focus["build"] = _button(page, "Volver", func() -> void: _show_page("main"))
	return page

## Piezas por ranura + bonificaciones totales + mejoras + cadena (legible de un vistazo).
func _refresh_build() -> void:
	for c: Node in _build_box.get_children():
		c.queue_free()
	if mecha == null:
		return
	var build := mecha.get_node_or_null("Build") as BuildManager
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override(&"h_separation", 24)
	grid.add_theme_constant_override(&"v_separation", 4)
	_build_box.add_child(grid)
	for slot: int in PartData.Slot.size():
		_label(grid, PartData.slot_name(slot as PartData.Slot), 16, C_DIM).custom_minimum_size = Vector2(150, 0)
		var part: PartData = build.part_in(slot as PartData.Slot) if build != null else null
		if part != null:
			_label(grid, "%s — %s" % [part.display_name, part.description], 16, PartData.rarity_color(part.rarity))
		else:
			_label(grid, "— vacía (rompe enemigos para conseguir piezas)", 16, Color(0.4, 0.45, 0.5))
	var melee := mecha.get_node_or_null("MeleeSystem") as MeleeSystem
	var weapons := mecha.get_node_or_null("WeaponSystem") as WeaponSystem
	var bonus: Array[String] = [
		"Blindaje %d" % int(mecha.max_health),
		"Daño CC ×%.2f" % (melee.melee_damage_mult if melee != null else 1.0),
		"Ruptura ×%.2f" % (melee.break_mult if melee != null else 1.0),
		"Carga Burst ×%.2f" % mecha.burst_gain_mult,
		"Misiles +%d" % (weapons.missile_count if weapons != null else 0),
		"Reducción de daño %d %%" % int(mecha.armor * 100.0),
	]
	_label(_build_box, "", 6, C_DIM)
	_label(_build_box, "TOTAL  ·  " + "  ·  ".join(bonus), 17, C_OK).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var ups := mecha.get_node_or_null("Upgrades") as UpgradeManager
	var up_lines: Array[String] = []
	if ups != null:
		for u: UpgradeData in ups.catalog:
			if ups.level_of(u.id) > 0:
				up_lines.append("%s ×%d" % [u.display_name, ups.level_of(u.id)])
	_label(_build_box, "Mejoras de oleada: " + (", ".join(up_lines) if not up_lines.is_empty() else "ninguna"), 15, C_HUD).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label(_build_box, "Cadena BREAK: rompe otro enemigo en < 6 s para subirla (+20 %% de botín por nivel). Récord: ×%d" % GameFeelManager.best_break_chain, 15, C_DIM).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

# ---------------------------------------------------------------------
func _build_stats(area: Control) -> Control:
	var page := VBoxContainer.new()
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.add_theme_constant_override(&"separation", 10)
	area.add_child(page)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(876, 390)
	page.add_child(scroll)
	_stats_label = _label(scroll, "", 17, Color(0.88, 0.95, 1.0))
	_stats_label.custom_minimum_size = Vector2(850, 0)
	_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 12)
	page.add_child(row)
	var copy := _button(row, "Copiar resumen", copy_summary)
	copy.custom_minimum_size = Vector2(260, 50)
	_first_focus["stats"] = copy
	var back := _button(row, "Volver", func() -> void: _show_page("main"))
	back.custom_minimum_size = Vector2(200, 50)
	_check(page, "Enviar datos de uso sin tu nombre ni correo (oleada, robot y tipo de equipo)", Settings.telemetry, func(v: bool) -> void:
		Settings.telemetry = v
		if not v:
			Telemetry.forget()
		Settings.save_settings())
	_label(page, "También se guarda en user://stats/ (última partida e historial) al pasar cada oleada y al salir.", 14, C_DIM)
	return page

## Copia el resumen + JSON al portapapeles (para pegarlo en un chat o un documento).
func copy_summary() -> String:
	if stats == null:
		return ""
	var text: String = stats.summary_text() + "\n\n" + JSON.stringify(stats.to_dict())
	DisplayServer.clipboard_set(text)
	return text

# =====================================================================
# Helpers de widgets
# =====================================================================
# =====================================================================
# Multijugador (N1)
# =====================================================================
func _build_net(area: Control) -> Control:
	var page := VBoxContainer.new()
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.add_theme_constant_override(&"separation", 10)
	area.add_child(page)
	_net_update_btn = _button(page, "", NetSession.open_download)
	net_status_label = _label(page, "", 20, C_OK)
	net_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	net_status_label.custom_minimum_size = Vector2(860, 0)
	# --- Sala creada: código grande para compartir ---
	_net_code_row = HBoxContainer.new()
	_net_code_row.add_theme_constant_override(&"separation", 16)
	page.add_child(_net_code_row)
	net_code_label = _label(_net_code_row, "", 64, C_HUD)
	net_code_label.custom_minimum_size = Vector2(330, 0)
	_net_share_btn = _button(_net_code_row, "", _share_room)
	_net_share_btn.custom_minimum_size = Vector2(330, 60)
	_net_share_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# --- Sin conexión: crear o entrar ---
	var off := HBoxContainer.new()
	off.add_theme_constant_override(&"separation", 28)
	page.add_child(off)
	_net_offline_box = off
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(410, 0)
	left.add_theme_constant_override(&"separation", 10)
	off.add_child(left)
	_label(left, "1 · Uno crea la sala y pasa el código", 18, C_HUD)
	net_room_host_btn = _button(left, "Crear sala", NetSession.host_room)
	net_room_host_btn.custom_minimum_size = Vector2(0, 64)
	var help := _label(left, "Hasta %d jugadores contra la horda, en la misma red o desde casas distintas. Conviene que cree la sala el equipo más potente: si se sale, termina la partida." % NetSession.MAX_PLAYERS, 16, C_DIM)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.custom_minimum_size = Vector2(410, 0)
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(410, 0)
	right.add_theme_constant_override(&"separation", 10)
	off.add_child(right)
	_label(right, "2 · Los demás escriben el código", 18, C_HUD)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 12)
	right.add_child(row)
	net_code_edit = LineEdit.new()
	net_code_edit.placeholder_text = "000 000"
	net_code_edit.max_length = 7
	net_code_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	net_code_edit.custom_minimum_size = Vector2(228, 64)
	net_code_edit.add_theme_font_size_override(&"font_size", 32)
	net_code_edit.text_changed.connect(_on_code_changed)
	net_code_edit.text_submitted.connect(func(t: String) -> void: NetSession.join_room(t))
	row.add_child(net_code_edit)
	net_room_join_btn = _button(row, "Entrar", func() -> void: NetSession.join_room(net_code_edit.text))
	net_room_join_btn.custom_minimum_size = Vector2(170, 64)
	_net_keypad = _build_keypad(right)
	# --- Solo PC: IP directa (red local o VPN) ---
	var ip_box := HBoxContainer.new()
	ip_box.add_theme_constant_override(&"separation", 10)
	page.add_child(ip_box)
	_net_ip_box = ip_box
	_label(ip_box, "Sin sala, por IP:", 16, C_DIM)
	net_host_btn = _button(ip_box, "Crear por IP", func() -> void: NetSession.host())
	net_ip_edit = LineEdit.new()
	net_ip_edit.placeholder_text = "IP del anfitrión"
	net_ip_edit.text = NetSession.last_ip
	net_ip_edit.custom_minimum_size = Vector2(260, 44)
	net_ip_edit.add_theme_font_size_override(&"font_size", 18)
	net_ip_edit.text_submitted.connect(func(t: String) -> void: NetSession.join(t))
	ip_box.add_child(net_ip_edit)
	net_join_btn = _button(ip_box, "Unirse por IP", func() -> void: NetSession.join(net_ip_edit.text))
	for b: Button in [net_host_btn, net_join_btn]:
		b.custom_minimum_size = Vector2(170, 44)
		b.add_theme_font_size_override(&"font_size", 17)
	net_leave_btn = _button(page, "Salir de la partida en línea", func() -> void: NetSession.leave())
	_button(page, "Volver", func() -> void:
		if _from_hangar:
			close()
		else:
			_show_page("main"))
	NetSession.update_found.connect(_refresh_net)
	_first_focus["net"] = net_room_host_btn
	return page

## Cifras en pantalla: en el celular el juego web no puede abrir el teclado.
func _build_keypad(parent: Node) -> Control:
	var g := GridContainer.new()
	g.columns = 6
	g.add_theme_constant_override(&"h_separation", 8)
	g.add_theme_constant_override(&"v_separation", 8)
	parent.add_child(g)
	for k: String in ["1", "2", "3", "4", "5", "Borrar", "6", "7", "8", "9", "0", "Pegar"]:
		var b := _button(g, k, func() -> void: _on_key(k))
		b.custom_minimum_size = Vector2(56 if k.length() == 1 else 90, 60)
		if k.length() > 1:
			b.add_theme_font_size_override(&"font_size", 17)
	return g

func _on_key(k: String) -> void:
	var c: String = RoomLink.clean_code(net_code_edit.text)
	match k:
		"Borrar": c = c.left(-1)
		"Pegar":  c = RoomLink.clean_code(DisplayServer.clipboard_get())
		_:        c = RoomLink.clean_code(c + k)
	net_code_edit.text = RoomLink.pretty_code(c)
	_on_code_changed(c)

func _on_code_changed(t: String) -> void:
	net_room_join_btn.disabled = RoomLink.clean_code(t).length() != RoomLink.CODE_LEN or NetSession.is_connecting()

func _share_room() -> void:
	DisplayServer.clipboard_set(NetSession.invite_text())
	_net_share_btn.text = "Copiado"

func _refresh_net() -> void:
	if net_status_label == null:
		return
	net_status_label.text = NetSession.status if NetSession.status != "Sin conexión" else "Juega con amigos desde la app de PC o el navegador."
	var online: bool = NetSession.is_online()
	var busy: bool = NetSession.is_connecting()
	var code: String = NetSession.room_code()
	_net_update_btn.visible = NetSession.update_available and not online
	_net_update_btn.text = "Hay una versión nueva · descargar"
	_net_code_row.visible = code != ""
	net_code_label.text = RoomLink.pretty_code(code)
	_net_share_btn.text = "Copiar enlace de invitación" if OS.has_feature("web") else "Copiar código"
	_net_offline_box.visible = not online and RoomLink.configured()
	if not RoomLink.configured() and not online and not busy:
		net_status_label.text = "Las salas con código llegan pronto." + (" Mientras tanto pueden jugar por IP." if NetSession.available() else "")
	net_room_host_btn.disabled = busy
	net_code_edit.editable = not busy
	_on_code_changed(net_code_edit.text)
	_net_keypad.visible = hud != null and hud.input_device() == MoveList.Device.TOUCH
	_net_ip_box.visible = NetSession.available() and not online and not busy
	net_leave_btn.visible = online or busy
	net_leave_btn.text = "Cancelar" if busy else "Salir de la partida en línea"
	if online and visible:
		get_tree().paused = false      # los demás ya están jugando
	if _restart_btn != null:
		_restart_btn.disabled = NetSession.is_client()   # la oleada la controla el anfitrión

func _label(parent: Node, text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override(&"font_size", size)
	l.add_theme_color_override(&"font_color", color)
	parent.add_child(l)
	return l

func _button(parent: Node, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 50)
	b.add_theme_font_size_override(&"font_size", 20)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func _tab(tabs: TabContainer, title: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.name = title
	v.add_theme_constant_override(&"separation", 14)
	var m := MarginContainer.new()
	m.name = title
	for side: String in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 18)
	m.add_child(v)
	tabs.add_child(m)
	return v

func _check(parent: Node, text: String, value: bool, cb: Callable) -> CheckButton:
	var c := CheckButton.new()
	c.text = text
	c.button_pressed = value
	c.add_theme_font_size_override(&"font_size", 18)
	c.toggled.connect(cb)
	parent.add_child(c)
	return c

func _slider(parent: Node, text: String, value: float, lo: float, hi: float, step: float, cb: Callable, percent: bool) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 16)
	parent.add_child(row)
	var l := _label(row, text, 18, Color(0.88, 0.95, 1.0))
	l.custom_minimum_size = Vector2(380, 0)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(300, 32)
	row.add_child(s)
	var v := _label(row, "", 18, C_HUD)
	var fmt := func(x: float) -> String: return "%d %%" % int(round(x * 100.0)) if percent else "×%.1f" % x
	v.text = fmt.call(value)
	s.value_changed.connect(func(x: float) -> void:
		v.text = fmt.call(x)
		cb.call(x))
	return s

func _option(parent: Node, text: String, items: Array, selected: int, cb: Callable) -> OptionButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 16)
	parent.add_child(row)
	_label(row, text, 18, Color(0.88, 0.95, 1.0)).custom_minimum_size = Vector2(380, 0)
	var o := OptionButton.new()
	for it: Variant in items:
		o.add_item(String(it))
	o.select(selected)
	o.add_theme_font_size_override(&"font_size", 18)
	o.item_selected.connect(cb)
	row.add_child(o)
	var t := Button.new()
	t.name = "TouchList"
	t.flat = true
	t.visible = false
	t.focus_mode = Control.FOCUS_NONE
	t.set_anchors_preset(Control.PRESET_FULL_RECT)
	t.pressed.connect(func() -> void: _open_picker(text, o))
	o.add_child(t)
	return o
