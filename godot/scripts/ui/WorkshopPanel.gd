class_name WorkshopPanel
extends Control
## Taller (dentro del hangar): nivel del piloto, kit de salida y pintura del robot elegido.

signal closed
signal paint_changed

const PART_SIZE := Vector2(296, 104)
const PAINT_SIZE := Vector2(190, 62)

var hangar: HangarScreen
var _head: Label
var _next: Label
var _bar: ProgressBar
var _kit_label: Label
var _note: Label
var _parts: GridContainer
var _paints: GridContainer
var _paint_title: Label
var _back: Button

func _init() -> void:
	name = "WorkshopPanel"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

func setup(h: HangarScreen) -> void:
	hangar = h
	var dim := ColorRect.new()
	dim.color = HangarScreen.C_INK
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	for s: String in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + s, 32 if s in ["left", "right"] else 24)
	add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override(&"separation", 10)
	m.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override(&"separation", 24)
	v.add_child(top)
	_head = h._label(top, "", 34, HangarScreen.C_HUD)
	_head.add_theme_font_override(&"font", h._f_title)
	var prog := VBoxContainer.new()
	prog.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prog.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(prog)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.max_value = 1.0
	_bar.custom_minimum_size = Vector2(0, 12)
	for st: Array in [[&"fill", HangarScreen.C_OK], [&"background", Color(HangarScreen.C_TEXT, 0.2)]]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = st[1]
		_bar.add_theme_stylebox_override(st[0], sb)
	prog.add_child(_bar)
	_next = h._label(prog, "", 17, HangarScreen.C_TEXT)
	_back = h._button(top, "VOLVER", 20, Vector2(170, 56))
	_back.focus_mode = Control.FOCUS_ALL
	_back.pressed.connect(close)
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override(&"separation", 32)
	v.add_child(cols)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override(&"separation", 8)
	cols.add_child(left)
	_kit_label = h._label(left, "", 22, HangarScreen.C_WARN)
	_parts = GridContainer.new()
	_parts.columns = 3
	_parts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_child(_parts)
	_note = h._label(left, "", 18, HangarScreen.C_WARN)
	var right := VBoxContainer.new()
	right.add_theme_constant_override(&"separation", 8)
	cols.add_child(right)
	_paint_title = h._label(right, "", 22, HangarScreen.C_WARN)
	_paints = GridContainer.new()
	_paints.columns = 2
	right.add_child(_paints)
	for g: GridContainer in [_parts, _paints]:
		g.add_theme_constant_override(&"h_separation", 10)
		g.add_theme_constant_override(&"v_separation", 10)

func open() -> void:
	visible = true
	hangar.covered = true
	_note.text = ""
	refresh()
	_back.grab_focus()

func close() -> void:
	if not visible:
		return
	visible = false
	hangar.covered = false
	closed.emit()

func _unhandled_input(e: InputEvent) -> void:
	if visible and e.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()

func refresh() -> void:
	var r: Dictionary = PilotProfile.rank(PilotProfile.xp())
	_head.text = "TALLER · PILOTO NIVEL %d" % r.level
	_bar.value = float(r.into) / float(r.need)
	var nx: Array = PilotProfile.next_unlock()
	_next.text = "%d de %d XP%s" % [r.into, r.need, " · nivel %d: %s" % [nx[0], ", ".join(PackedStringArray(nx[1]))] if not nx.is_empty() else " · todo desbloqueado"]
	var kit: PackedStringArray = PilotProfile.kit()
	var slots: int = PilotProfile.kit_slots()
	_kit_label.text = "KIT DE SALIDA · %d de %d piezas" % [kit.size(), slots] if slots > 0 else "KIT DE SALIDA · se abre en el nivel %d" % PilotProfile.KIT_LEVELS[0]
	_clear(_parts)
	var have: PackedStringArray = PilotProfile.owned()
	for p: PartData in BuildManager.catalog():
		var got: bool = have.has(String(p.id))
		var on: bool = kit.has(String(p.id))
		var b := hangar._button(_parts, "%s\n%s" % [p.display_name.to_upper() if got else "PIEZA SIN ENCONTRAR", ("%s · %s" % [PartData.slot_name(p.slot), p.description]) if got else PartData.slot_name(p.slot)], 15, PART_SIZE)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_ALL
		hangar._style_button(b, PartData.rarity_color(p.rarity) if got else Color(0.3, 0.36, 0.4))
		b.disabled = not got
		_mark(b, on)
		b.pressed.connect(func() -> void:
			_note.text = PilotProfile.toggle_kit(String(p.id))
			_refresh_keep(_parts, b.get_index()))
	var c: ChassisData = hangar.selected_chassis()
	_paint_title.text = "PINTURA · %s" % (c.display_name.to_upper() if c != null else "")
	_clear(_paints)
	if c == null:
		return
	var cur: String = PilotProfile.paint_of(c.id)
	for p: Dictionary in PilotProfile.PAINTS:
		var ok: bool = PilotProfile.level() >= int(p.level)
		var b := hangar._button(_paints, "%s%s" % [p.name, "" if ok else "\nnivel %d" % p.level], 15, PAINT_SIZE)
		b.clip_text = true
		b.focus_mode = Control.FOCUS_ALL
		b.disabled = not ok
		var cc: Array = p.c
		hangar._style_button(b, cc[0] if not cc.is_empty() else HangarScreen.C_HUD)
		_mark(b, ok and cur == p.id)
		if not cc.is_empty():   # muestra de colores en la base del botón
			for i: int in 5:
				var s := ColorRect.new()
				s.color = cc[i] if ok else (cc[i] as Color).darkened(0.5)
				s.mouse_filter = Control.MOUSE_FILTER_IGNORE
				s.position = Vector2(8.0 + i * (PAINT_SIZE.x - 16.0) / 5.0, PAINT_SIZE.y - 11.0)
				s.size = Vector2((PAINT_SIZE.x - 16.0) / 5.0 - 2.0, 6.0)
				b.add_child(s)
		b.pressed.connect(func() -> void:
			if PilotProfile.set_paint(c, String(p.id)):
				paint_changed.emit()
				_refresh_keep(_paints, b.get_index()))

func _mark(b: Button, on: bool) -> void:
	if not on:
		return
	for st: StringName in [&"normal", &"hover"]:
		(b.get_theme_stylebox(st) as StyleBoxFlat).bg_color = Color(0.13, 0.32, 0.26, 0.98)
		(b.get_theme_stylebox(st) as StyleBoxFlat).border_width_left = 9

func _clear(g: GridContainer) -> void:
	for n: Node in g.get_children():
		g.remove_child(n)
		n.queue_free()

func _refresh_keep(g: GridContainer, i: int) -> void:
	refresh()
	if i < g.get_child_count():
		(g.get_child(i) as Control).grab_focus()
