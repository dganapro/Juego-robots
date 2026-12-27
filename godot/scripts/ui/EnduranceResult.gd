class_name EnduranceResult
extends Control
## Fin de Resistencia: hasta dónde llegaste, de dónde salieron los puntos, publicar en el TOP
## con un apodo y volver a jugar. No pausa: la horda sigue detrás.

signal again_pressed
signal hangar_pressed

const GUARD_S: float = 0.7
const BOX := Vector2(1500, 900)
const PARTS: Array = [["kills", "Bajas"], ["chain", "Cadenas de bajas"], ["time", "Tiempo vivo"], ["clear", "Oleadas superadas"], ["flawless", "Oleadas sin daño"]]

var board_source: Leaderboard
var data: Dictionary = {}
var _title: Label
var _score: Label
var _record: Label
var _grid: GridContainer
var _board: RankBoard
var _name: LineEdit
var _publish: Button
var _status: Label
var _again: Button
var _hangar: Button
var _guard: float = 0.0
var _sent: bool = false

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.01, 0.01, 0.7)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var p := Panel.new()
	p.add_theme_stylebox_override(&"panel", LevelResult._box(Color(0.02, 0.05, 0.08, 0.96), HUD.C_DANGER, 0, 5))
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.offset_left = -BOX.x * 0.5
	p.offset_right = BOX.x * 0.5
	p.offset_top = -BOX.y * 0.5
	p.offset_bottom = BOX.y * 0.5
	add_child(p)
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 44
	h.offset_right = -44
	h.offset_top = 34
	h.offset_bottom = -34
	h.add_theme_constant_override(&"separation", 44)
	p.add_child(h)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 560
	left.add_theme_constant_override(&"separation", 10)
	h.add_child(left)
	_title = _label(left, 40, HUD.C_DANGER)
	_score = _label(left, 66, Color.WHITE)
	_record = _label(left, 21, Color(1.0, 0.86, 0.45))
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override(&"h_separation", 28)
	_grid.add_theme_constant_override(&"v_separation", 6)
	left.add_child(_grid)
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(fill)
	_label(left, 18, HUD.C_SOFT).text = "Tu apodo para el TOP (lo verá todo el mundo: no uses tu nombre real)"
	(left.get_child(-1) as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 10)
	left.add_child(row)
	_name = LineEdit.new()
	_name.max_length = Leaderboard.NAME_MAX
	_name.placeholder_text = "Apodo"
	_name.custom_minimum_size.y = 64
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.add_theme_font_size_override(&"font_size", 26)
	_name.text_submitted.connect(func(_t: String) -> void: publish())
	_name.gui_input.connect(_on_name_input)
	row.add_child(_name)
	_publish = _button(row, "PUBLICAR", HUD.C_OK, 0.8)
	_publish.pressed.connect(publish)
	_status = _label(left, 18, HUD.C_SOFT)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.y = 50
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override(&"separation", 14)
	left.add_child(actions)
	_again = _button(actions, "OTRA VEZ", HUD.C_WARN, 1.3)
	_again.pressed.connect(func() -> void: again_pressed.emit())
	_hangar = _button(actions, "HANGAR", HUD.C_HUD, 1.0)
	_hangar.pressed.connect(func() -> void: hangar_pressed.emit())
	_board = RankBoard.new()
	_board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(_board)

func open(d: WaveDirector, chassis: ChassisData) -> void:
	data = {"wave": d.wave, "score": d.score, "kills": d.kills, "time": d.combat_time, "chassis": String(chassis.id) if chassis != null else ""}
	_title.text = "CAÍSTE EN LA OLEADA %d" % d.wave
	_score.text = "%d puntos" % d.score
	var before: int = board_source.best()
	if board_source.record(d.score):
		_record.text = "¡Tu mejor marca!" if before == 0 else "¡Tu mejor marca! Antes: %d" % before
	else:
		_record.text = "Tu mejor marca: %d · te faltaron %d" % [before, before - d.score]
	for n: Node in _grid.get_children():
		_grid.remove_child(n)
		n.queue_free()
	for e: Array in PARTS:
		_row(e[1], "+%d" % int(d.points.get(e[0], 0)))
	_row("Resististe", "%s · %d bajas" % [LevelResult.clock(d.combat_time), d.kills])
	_row("Mejor cadena", str(d.best_chain))
	_sent = false
	_name.text = board_source.nick()
	_name.editable = true
	var why: String = "" if board_source.run_id != "" else ("partida" if board_source.enabled() else "apagado")
	_status.text = Leaderboard.error_text(why) if why != "" else ""
	_guard = GUARD_S
	_enable(false)
	visible = true
	_board.load_from(board_source)

func close() -> void:
	visible = false

func can_publish() -> bool:
	return not _sent and board_source.run_id != "" and data.score > 0

func publish() -> void:
	if not visible or _guard > 0.0 or not can_publish() or _publish.disabled:
		return
	_publish.disabled = true
	_status.text = "Publicando…"
	var run: String = board_source.run_id
	var r: Dictionary = await board_source.submit(_name.text, data)
	if not visible or board_source.run_id != run:
		return
	if not bool(r.get("ok", false)):
		_publish.disabled = false
		_status.text = Leaderboard.error_text(String(r.get("error", "red")))
		return
	_sent = true
	_name.text = board_source.nick()
	_name.editable = false
	_status.text = "Publicado. Hoy vas en el puesto %d y en el histórico en el %d." % [int(r.get("puesto_hoy", 0)), int(r.get("puesto", 0))]
	_board.show_period(_board.period)
	_again.grab_focus()

## Celular en el navegador: Godot no abre el teclado del teléfono; lo pide la página.
func _on_name_input(event: InputEvent) -> void:
	if not OS.has_feature("web") or not DisplayServer.is_touchscreen_available() or not _name.editable:
		return
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and Settings.is_phone():
		var t: Variant = JavaScriptBridge.eval("prompt('Tu apodo para el TOP', %s)" % JSON.stringify(_name.text), true)
		if t is String:
			_name.text = Leaderboard.clean_nick(t)

func _process(delta: float) -> void:
	if not visible:
		return
	if DisplayServer.get_name() != "headless" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _guard > 0.0:
		_guard -= delta / maxf(Engine.time_scale, 0.001)
		if _guard <= 0.0:
			_enable(true)

func _enable(on: bool) -> void:
	for b: Button in [_again, _hangar]:
		b.disabled = not on
	_publish.disabled = not on or not can_publish()
	if on:
		_again.grab_focus()

func _row(k: String, v: String) -> void:
	_label(_grid, 21, HUD.C_SOFT).text = k
	_label(_grid, 23, Color.WHITE).text = v

func _label(parent: Node, fs: int, col: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override(&"font_size", fs)
	l.add_theme_color_override(&"font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func _button(parent: Node, text: String, accent: Color, ratio: float) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 68
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_stretch_ratio = ratio
	b.add_theme_font_size_override(&"font_size", 22)
	b.add_theme_color_override(&"font_disabled_color", Color(0.6, 0.68, 0.72))
	for st: Array in [[&"normal", Color(0.04, 0.1, 0.14), 1.0], [&"disabled", Color(0.04, 0.08, 0.1), 0.35], [&"hover", Color(0.09, 0.2, 0.26), 1.0], [&"pressed", Color(0.12, 0.26, 0.32), 1.0]]:
		b.add_theme_stylebox_override(st[0], LevelResult._box(st[1], Color(accent, st[2]), 2, 2))
	b.add_theme_stylebox_override(&"focus", LevelResult._box(Color(0, 0, 0, 0), Color.WHITE, 3, 3))
	parent.add_child(b)
	return b
