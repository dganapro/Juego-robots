class_name LevelResult
extends Control
## Pantalla de nivel superado: tiempo de combate, marca, bajas y puntos, y qué hacer después.
## No pausa: la horda ya cayó y en línea el resto sigue conectado.

signal continue_pressed
signal repeat_pressed

## Los botones esperan esto: al aparecer, el jugador todavía está pulsando ataque o salto.
const GUARD_S: float = 0.7
const BOX := Vector2(760, 560)

var _title: Label
var _sub: Label
var _grid: GridContainer
var _record: Label
var _continue: Button
var _repeat: Button
var _guard: float = 0.0

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.01, 0.03, 0.05, 0.6)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var p := Panel.new()
	p.add_theme_stylebox_override(&"panel", _box(Color(0.02, 0.06, 0.09, 0.95), HUD.C_OK, 0, 5))
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.offset_left = -BOX.x * 0.5
	p.offset_right = BOX.x * 0.5
	p.offset_top = -BOX.y * 0.5
	p.offset_bottom = BOX.y * 0.5
	add_child(p)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 44
	v.offset_right = -44
	v.offset_top = 32
	v.offset_bottom = -32
	v.add_theme_constant_override(&"separation", 10)
	p.add_child(v)
	_title = _label(v, 50, HUD.C_OK)
	_sub = _label(v, 21, HUD.C_SOFT)
	var gap := Control.new()
	gap.custom_minimum_size.y = 12
	v.add_child(gap)
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override(&"h_separation", 32)
	_grid.add_theme_constant_override(&"v_separation", 8)
	v.add_child(_grid)
	_record = _label(v, 22, Color(1.0, 0.86, 0.45))
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(fill)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 16)
	v.add_child(row)
	_continue = _button(row, "SEGUIR EN SUPERVIVENCIA", HUD.C_OK, 1.5)
	_continue.pressed.connect(func() -> void: continue_pressed.emit())
	_repeat = _button(row, "REPETIR NIVEL", HUD.C_HUD, 1.0)
	_repeat.pressed.connect(func() -> void: repeat_pressed.emit())

## time ≤ 0: no se muestra (invitado en línea). role: "" local, "host" o "guest".
func open(level: LevelData, time: float, kills: int, score: int, new_best: bool, role: String) -> void:
	_title.text = level.title() + " SUPERADO"
	_sub.text = "El " + level.place + (" está a salvo. El Coloso cayó." if role == "" else " está a salvo.")
	for n: Node in _grid.get_children():
		_grid.remove_child(n)
		n.queue_free()
	if time > 0.0:
		_row("Tiempo de combate", clock(time))
	_row("Bajas", str(kills))
	_row("Puntos", str(score))
	var best: float = LevelProgress.best_time(level.number)
	if role == "guest":
		_record.text = "Esperando a que el anfitrión continúe"
	elif new_best:
		_record.text = "¡Tu mejor tiempo!"
	else:
		_record.text = "Tu mejor tiempo: %s" % clock(best) if best > 0.0 else ""
	_continue.visible = role != "guest"
	_repeat.visible = role == ""
	_guard = GUARD_S
	_enable(false)
	visible = true

## Experiencia ganada en la partida y lo que se abrió en el taller.
func show_progress(gained: int, unlocked: PackedStringArray) -> void:
	var r: Dictionary = PilotProfile.rank(PilotProfile.xp())
	_row("Piloto nivel %d" % r.level, "+%d XP" % gained)
	if not unlocked.is_empty():
		_record.text += ("\n" if _record.text != "" else "") + "Nuevo en el taller: " + ", ".join(unlocked)

func close() -> void:
	visible = false

func _process(delta: float) -> void:
	if not visible:
		return
	# Al volver de la pausa el ratón queda capturado y no se podría pulsar ningún botón.
	if DisplayServer.get_name() != "headless" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _guard > 0.0:
		_guard -= delta / maxf(Engine.time_scale, 0.001)
		if _guard <= 0.0:
			_enable(true)

func _enable(on: bool) -> void:
	_continue.disabled = not on
	_repeat.disabled = not on
	if on and _continue.visible:
		_continue.grab_focus()

static func clock(s: float) -> String:
	return "%d:%02d" % [int(s) / 60, int(s) % 60]

func _row(k: String, v: String) -> void:
	_label(_grid, 24, HUD.C_SOFT).text = k
	_label(_grid, 28, Color.WHITE).text = v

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
	b.custom_minimum_size.y = 72
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_stretch_ratio = ratio
	b.add_theme_font_size_override(&"font_size", 22)
	b.add_theme_color_override(&"font_disabled_color", Color(0.7, 0.78, 0.82))
	b.add_theme_stylebox_override(&"normal", _box(Color(0.04, 0.1, 0.14), accent, 2, 2))
	b.add_theme_stylebox_override(&"disabled", _box(Color(0.04, 0.1, 0.14), Color(accent, 0.4), 2, 2))
	b.add_theme_stylebox_override(&"hover", _box(Color(0.09, 0.2, 0.26), accent, 2, 2))
	b.add_theme_stylebox_override(&"pressed", _box(Color(0.12, 0.26, 0.32), accent, 2, 2))
	b.add_theme_stylebox_override(&"focus", _box(Color(0, 0, 0, 0), Color.WHITE, 3, 3))
	parent.add_child(b)
	return b

static func _box(bg: Color, border: Color, w: int, top: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(w)
	sb.border_width_top = top
	sb.corner_radius_top_right = 14
	sb.corner_radius_bottom_left = 14
	return sb
