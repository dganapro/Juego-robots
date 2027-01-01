class_name RankBoard
extends VBoxContainer
## Tabla del TOP con pestañas Hoy / Semana / Histórico: 10 primeros y, si no estás entre
## ellos, tu puesto debajo. La usan el hangar y la pantalla de fin de Resistencia.

const ROWS: int = 10
const COLS: Array = [["", 56], ["PILOTO", 0], ["ROBOT", 170], ["OLEADA", 100], ["PUNTOS", 140]]

var source: Leaderboard
var period: int = 0
## Color de la pestaña elegida (el hangar usa el suyo).
var accent: Color = HUD.C_HUD
var _tabs: Array[Button] = []
var _list: VBoxContainer
var _note: Label
var _ticket: int = 0
static var _names: Dictionary = {}   # id del chasis → nombre visible

func _init() -> void:
	add_theme_constant_override(&"separation", 10)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override(&"separation", 8)
	add_child(bar)
	for i: int in Leaderboard.PERIODS.size():
		var b := Button.new()
		b.text = Leaderboard.PERIODS[i][1]
		b.custom_minimum_size.y = 56
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override(&"font_size", 19)
		b.pressed.connect(show_period.bind(i))
		bar.add_child(b)
		_tabs.append(b)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override(&"separation", 4)
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_list)
	_note = Label.new()
	_note.add_theme_font_size_override(&"font_size", 18)
	_note.add_theme_color_override(&"font_color", HUD.C_SOFT)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_note)
	_mark()

func load_from(lb: Leaderboard) -> void:
	source = lb
	show_period(period)

func focus_first() -> void:
	_tabs[period].grab_focus()

func show_period(i: int) -> void:
	period = i
	_mark()
	if source == null:
		return
	_ticket += 1
	var mine: int = _ticket
	_clear()
	_note.text = "Cargando el TOP…"
	var r: Dictionary = await source.fetch(Leaderboard.PERIODS[i][0])
	if mine != _ticket or not is_inside_tree():
		return
	fill(r)

func fill(r: Dictionary) -> void:
	_clear()
	if not bool(r.get("ok", false)):
		_note.text = Leaderboard.error_text(String(r.get("error", "red")))
		return
	var rows: Array = r.get("filas", [])
	if rows.is_empty():
		_note.text = "Todavía no hay nadie aquí. El primer puesto está libre."
		return
	_row(COLS.map(func(c: Array) -> String: return c[0]), HUD.C_SOFT, false, 15)
	var here: bool = false
	for e: Dictionary in rows.slice(0, ROWS):
		here = here or bool(e.get("yo", false))
		_entry(e)
	var mine: Variant = r.get("mio")
	if not here and mine is Dictionary:
		_entry(mine)
	_note.text = "Un puesto por jugador: cuenta su mejor partida. Hoy y Semana usan la hora de Chile."

func row_count() -> int:
	return maxi(_list.get_child_count() - 1, 0)

func note() -> String:
	return _note.text

func _entry(e: Dictionary) -> void:
	var n: int = int(e.get("n", 0))
	var me: bool = bool(e.get("yo", false))
	var col: Color = Color(1.0, 0.82, 0.35) if n == 1 else (Color(0.82, 0.9, 0.96) if n == 2 else (Color(0.95, 0.65, 0.42) if n == 3 else Color.WHITE))
	_row([str(n), String(e.get("apodo", "")) + ("  (tú)" if me else ""), chassis_name(String(e.get("chasis", ""))), str(int(e.get("oleada", 0))),
		str(int(e.get("puntos", 0)))], col, me, 21)

func _row(cells: Array, col: Color, me: bool, fs: int) -> void:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(HUD.C_OK, 0.2) if me else Color(0.05, 0.12, 0.16, 0.7 if fs > 16 else 0.0)
	sb.border_color = HUD.C_OK
	sb.border_width_left = 4 if me else 0
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	p.add_theme_stylebox_override(&"panel", sb)
	_list.add_child(p)
	var h := HBoxContainer.new()
	p.add_child(h)
	for i: int in cells.size():
		var l := Label.new()
		l.text = cells[i]
		l.clip_text = true
		l.add_theme_font_size_override(&"font_size", fs)
		l.add_theme_color_override(&"font_color", col if i != 2 else col.lerp(HUD.C_SOFT, 0.6))
		if int(COLS[i][1]) > 0:
			l.custom_minimum_size.x = COLS[i][1]
		else:
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if i >= 3:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		h.add_child(l)

static func chassis_name(id: String) -> String:
	if _names.is_empty():
		for f: String in ResourceLoader.list_directory("res://data/chassis/"):
			var c := load("res://data/chassis/" + f) as ChassisData if f.ends_with(".tres") or f.ends_with(".res") else null
			if c != null:
				_names[String(c.id)] = c.display_name
	return String(_names.get(id, "—"))

func _clear() -> void:
	for n: Node in _list.get_children():
		_list.remove_child(n)
		n.queue_free()

func _mark() -> void:
	for i: int in _tabs.size():
		var on: bool = i == period
		_tabs[i].add_theme_stylebox_override(&"normal", LevelResult._box(Color(accent, 0.28) if on else Color(0.04, 0.1, 0.14) if accent == HUD.C_HUD else HangarScreen.C_INK, accent if on else Color(accent, 0.4), 2, 2))
		_tabs[i].add_theme_stylebox_override(&"focus", LevelResult._box(Color(0, 0, 0, 0), Color.WHITE, 3, 3))
