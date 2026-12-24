class_name MovesView
extends VBoxContainer
## Pantalla COMBOS (estilo lista de movimientos de un juego de pelea): robot,
## dispositivo y categoría arriba; debajo, cada movimiento con sus botones
## dibujados, qué hace, daño y coste. Todo sale de MoveList.
## Mando: LB/RB cambian de robot; las filas se recorren con la cruceta o el stick.

const C_HUD := Color(0.55, 0.92, 1.0)
const C_TEXT := Color(0.90, 0.96, 1.0)
const C_DIM := Color(0.62, 0.73, 0.80)
const C_STAT := Color(1.0, 0.82, 0.42)

var chassis_list: Array[ChassisData] = []
var index: int = 0
var device: MoveList.Device = MoveList.Device.PC
var cat: MoveList.Cat = MoveList.Cat.COMBO

var _robot: Label
var _role: Label
var _dev_btns: Array[Button] = []
var _cat_btns: Array[Button] = []
var _scroll: ScrollContainer
var _list: VBoxContainer

func _init() -> void:
	add_theme_constant_override(&"separation", 12)

func _ready() -> void:
	var top := HBoxContainer.new()
	top.add_theme_constant_override(&"separation", 10)
	add_child(top)
	_btn(top, "<", func() -> void: step_robot(-1), 56.0)
	var who := VBoxContainer.new()
	who.custom_minimum_size = Vector2(330, 0)
	who.add_theme_constant_override(&"separation", -2)
	top.add_child(who)
	_robot = _label(who, "", 25, C_HUD)
	_robot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_role = _label(who, "", 15, C_DIM)
	_role.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_btn(top, ">", func() -> void: step_robot(1), 56.0)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(gap)
	for d: int in MoveList.DEVICE_NAMES.size():
		_dev_btns.append(_btn(top, MoveList.DEVICE_NAMES[d], func() -> void: set_device(d as MoveList.Device), 132.0))
	var cats := HBoxContainer.new()
	cats.add_theme_constant_override(&"separation", 8)
	add_child(cats)
	for k: int in MoveList.CAT_NAMES.size():
		var b := _btn(cats, MoveList.CAT_NAMES[k], func() -> void: set_cat(k as MoveList.Cat), 0.0)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_cat_btns.append(b)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override(&"separation", 6)
	_scroll.add_child(_list)

## Abre en el robot que se está usando y con los botones de lo último que se tocó.
func open_for(list: Array[ChassisData], current: ChassisData, dev: MoveList.Device) -> void:
	chassis_list = list
	index = 0
	for i: int in list.size():
		if current != null and list[i].id == current.id:
			index = i
	device = dev
	rebuild()

func step_robot(d: int) -> void:
	if chassis_list.is_empty():
		return
	index = posmod(index + d, chassis_list.size())
	rebuild()

func set_device(d: MoveList.Device) -> void:
	device = d
	rebuild()

func set_cat(k: MoveList.Cat) -> void:
	cat = k
	rebuild()

func focus_first() -> void:
	if not _cat_btns.is_empty():
		_cat_btns[int(cat)].grab_focus()

func rebuild() -> void:
	if _list == null or chassis_list.is_empty():
		return
	var c: ChassisData = chassis_list[index]
	_robot.text = c.display_name.to_upper()
	_role.text = c.role
	for i: int in _dev_btns.size():
		_mark(_dev_btns[i], i == int(device))
	for i: int in _cat_btns.size():
		_mark(_cat_btns[i], i == int(cat))
	for n: Node in _list.get_children():
		_list.remove_child(n)
		n.queue_free()
	for m: Dictionary in MoveList.moves(c):
		if m.cat == cat:
			_row(m, c)
	_scroll.scroll_vertical = 0

func _row(m: Dictionary, c: ChassisData) -> void:
	var p := PanelContainer.new()
	p.focus_mode = Control.FOCUS_ALL
	p.mouse_filter = Control.MOUSE_FILTER_PASS   # la rueda y el dedo mueven la lista
	var sb := _box(Color(0.05, 0.12, 0.17, 0.9), Color(0.2, 0.42, 0.52))
	p.add_theme_stylebox_override(&"panel", sb)
	p.focus_entered.connect(func() -> void: sb.border_color = C_HUD)
	p.focus_exited.connect(func() -> void: sb.border_color = Color(0.2, 0.42, 0.52))
	_list.add_child(p)
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override(&"separation", 18)
	p.add_child(h)
	var left := VBoxContainer.new()
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.custom_minimum_size = Vector2(500, 0)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override(&"separation", 1)
	h.add_child(left)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override(&"separation", 12)
	left.add_child(head)
	_label(head, m.name, 21, C_TEXT)
	if m.tag != "":
		_label(head, m.tag, 13, C_HUD).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var d := _label(left, m.desc, 15, C_DIM)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if m.stat != "":
		_label(left, m.stat, 14, C_STAT)
	var k := KeyRow.new()
	k.device = device
	k.key_h = 38.0
	k.tokens = MoveList.tokens(m.seq, device, c)
	if k.custom_minimum_size.x > 560.0:   # cadenas largas (p. ej. 5 × ESPADA): más pequeñas, nunca cortadas
		k.key_h = floorf(38.0 * 560.0 / k.custom_minimum_size.x)
	k.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	k.size_flags_horizontal = Control.SIZE_SHRINK_END
	h.add_child(k)

## Arrastrar con el dedo mueve la lista (ScrollContainer solo no lo hace con los
## toques que reenvía TouchControls).
var _drag_y: float = 0.0

func _touch_scroll(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_drag_y = float(_scroll.scroll_vertical)
	elif event is InputEventScreenDrag and _scroll.get_global_rect().has_point((event as InputEventScreenDrag).position):
		_drag_y = clampf(_drag_y - (event as InputEventScreenDrag).relative.y / maxf(_scroll.get_global_transform().get_scale().y, 0.1), 0.0, maxf(_list.size.y - _scroll.size.y, 0.0))
		_scroll.scroll_vertical = int(_drag_y)

func _input(event: InputEvent) -> void:
	if is_visible_in_tree():
		_touch_scroll(event)
	if not is_visible_in_tree() or not (event is InputEventJoypadButton) or not event.is_pressed():
		return
	match (event as InputEventJoypadButton).button_index:
		JOY_BUTTON_LEFT_SHOULDER:
			step_robot(-1)
		JOY_BUTTON_RIGHT_SHOULDER:
			step_robot(1)
		_:
			return
	get_viewport().set_input_as_handled()

func _mark(b: Button, on: bool) -> void:
	var sb := _box(C_HUD if on else Color(0.05, 0.12, 0.17, 0.9), C_HUD if on else Color(0.2, 0.42, 0.52))
	for st: StringName in [&"normal", &"hover", &"pressed"]:
		b.add_theme_stylebox_override(st, sb)
	for col: StringName in [&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color"]:
		b.add_theme_color_override(col, Color(0.02, 0.07, 0.10) if on else C_TEXT)

func _box(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 16.0
	sb.content_margin_right = 16.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	return sb

func _btn(parent: Node, text: String, cb: Callable, w: float) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(w, 50)
	b.add_theme_font_size_override(&"font_size", 19)
	b.pressed.connect(cb)
	parent.add_child(b)
	_mark(b, false)
	return b

func _label(parent: Node, text: String, fs: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override(&"font_size", fs)
	l.add_theme_color_override(&"font_color", col)
	parent.add_child(l)
	return l
