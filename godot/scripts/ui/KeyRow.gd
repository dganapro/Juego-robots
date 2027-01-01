class_name KeyRow
extends Control
## Dibuja una secuencia de botones (fichas de MoveList) como teclas, botones de
## mando con su color o símbolo de PlayStation, o botones redondeados del celular.
## Un solo CanvasItem por fila; las funciones estáticas las usa CommandPanel.

const C_KEY := Color(0.90, 0.96, 1.0)
const C_INK := Color(0.03, 0.08, 0.12)
const C_NOTE := Color(1.0, 0.82, 0.42)
const FACE: Dictionary = {
	"A": Color(0.45, 0.85, 0.4), "B": Color(0.95, 0.38, 0.35), "X": Color(0.38, 0.62, 1.0), "Y": Color(1.0, 0.82, 0.3),
}

const DPAD: Dictionary = {
	"DPAD_UP": Vector2.UP, "DPAD_DOWN": Vector2.DOWN, "DPAD_LEFT": Vector2.LEFT, "DPAD_RIGHT": Vector2.RIGHT,
}

var tokens: Array[Dictionary] = []:
	set(v):
		tokens = v
		_resize()
var device: MoveList.Device = MoveList.Device.PC:
	set(v):
		device = v
		_resize()
var key_h: float = 34.0:
	set(v):
		key_h = v
		_resize()

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _resize() -> void:
	custom_minimum_size = Vector2(measure(tokens, device, key_h), key_h)
	queue_redraw()

func _draw() -> void:
	paint(self, Vector2(0.0, (size.y - key_h) * 0.5), tokens, device, key_h)

static func measure(list: Array[Dictionary], dev: MoveList.Device, h: float) -> float:
	return _run(null, Vector2.ZERO, list, dev, h)

## Con `ink` los textos se guardan ahí (los dibuja quien llama) y las teclas de PC van sin estilo:
## todo el panel cabe en unas pocas llamadas de dibujo.
static var _ink: HudDraw
static func paint(ci: CanvasItem, pos: Vector2, list: Array[Dictionary], dev: MoveList.Device, h: float, ink: HudDraw = null) -> float:
	_ink = ink
	var w: float = _run(ci, pos, list, dev, h)
	_ink = null
	return w

## Recorre las fichas; con ci = null solo mide.
static func _run(ci: CanvasItem, pos: Vector2, list: Array[Dictionary], dev: MoveList.Device, h: float) -> float:
	var font: Font = ThemeDB.fallback_font
	var fs: int = int(h * 0.5)
	var ns: int = int(maxf(h * 0.36, 10.0))
	var x: float = 0.0
	for i: int in list.size():
		var t: Dictionary = list[i]
		if i > 0:
			if t.get("join", false):
				x += h * 0.14
				if ci != null:
					_string(ci, font, pos + Vector2(x, h * 0.5), "+", fs, C_KEY)
				x += _w(font, "+", fs) + h * 0.14
			else:
				x += h * (0.08 if t.get("tight", false) else 0.24)
		if t.has("pre"):
			if ci != null:
				_string(ci, font, pos + Vector2(x, h * 0.5), t.pre, ns, C_NOTE)
			x += _w(font, t.pre, ns) + h * 0.16
		x += _key(ci, font, pos + Vector2(x, 0.0), String(t.t), dev, h, fs)
		if t.has("post"):
			x += h * 0.14
			if ci != null:
				_string(ci, font, pos + Vector2(x, h * 0.5), t.post, int(ns * 1.15), C_NOTE)
			x += _w(font, t.post, int(ns * 1.15))
	return x

static func _w(font: Font, s: String, fs: int) -> float:
	return font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x

static func _string(ci: CanvasItem, font: Font, left_mid: Vector2, s: String, fs: int, col: Color) -> void:
	if _ink != null:
		_ink.text(font, left_mid + Vector2(0.0, fs * 0.36), s, fs, col)
		return
	ci.draw_string(font, left_mid + Vector2(0.0, fs * 0.36), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

## Símbolo de PlayStation con trazos: nítido a cualquier tamaño (la textura se dentaba a 20 px).
static func _ps_face(ci: CanvasItem, c: Vector2, h: float, kind: StringName) -> void:
	var col: Color = PadGlyphs.PS_COLORS[kind]
	var w: float = maxf(h * 0.09, 1.8)
	var s: float = h * 0.23
	ci.draw_circle(c, h * 0.5, Color(0.05, 0.09, 0.13), true, -1.0, true)
	ci.draw_arc(c, h * 0.47, 0.0, TAU, 32, Color(0.62, 0.74, 0.84, 0.7), 1.0, true)
	match kind:
		&"cross":
			ci.draw_line(c + Vector2(-s, -s), c + Vector2(s, s), col, w, true)
			ci.draw_line(c + Vector2(-s, s), c + Vector2(s, -s), col, w, true)
		&"circle":
			ci.draw_arc(c, s * 1.1, 0.0, TAU, 32, col, w, true)
		&"square":
			ci.draw_polyline(PackedVector2Array([c + Vector2(-s, -s), c + Vector2(s, -s), c + Vector2(s, s), c + Vector2(-s, s), c + Vector2(-s, -s - w * 0.5)]), col, w, true)
		_:
			var up := Vector2(0.0, -s * 1.15)
			ci.draw_polyline(PackedVector2Array([c + up, c + up.rotated(TAU / 3.0), c + up.rotated(-TAU / 3.0), c + up, c + up.rotated(TAU / 3.0) * 0.9 + up * 0.1]), col, w, true)

static func _key(ci: CanvasItem, font: Font, p: Vector2, s: String, dev: MoveList.Device, h: float, fs: int) -> float:
	if dev == MoveList.Device.PAD and FACE.has(s):
		if ci != null:
			var c: Vector2 = p + Vector2(h, h) * 0.5
			if PadGlyphs.style() == PadGlyphs.Style.PLAYSTATION:
				_ps_face(ci, c, h, PadGlyphs.PS_FACE[s])
			else:
				ci.draw_circle(c, h * 0.5, Color(0.05, 0.09, 0.13))
				ci.draw_arc(c, h * 0.46, 0.0, TAU, 32, FACE[s], maxf(h * 0.07, 1.5), true)
				_string(ci, font, c - Vector2(_w(font, s, fs) * 0.5, 0.0), s, fs, FACE[s])
		return h
	if DPAD.has(s):   # cruceta con la dirección encendida
		if ci != null:
			var m: Vector2 = p + Vector2(h, h) * 0.5
			var arm: float = h * 0.32
			for d: Vector2 in DPAD.values():
				ci.draw_rect(Rect2(m + d * arm - Vector2(arm, arm) * 0.5, Vector2(arm, arm)), C_NOTE if d == DPAD[s] else Color(0.30, 0.39, 0.47))
			ci.draw_rect(Rect2(m - Vector2(arm, arm) * 0.5, Vector2(arm, arm)), Color(0.30, 0.39, 0.47))
		return h
	var w: float = maxf(_w(font, s, fs) + h * 0.5, h)
	if ci == null:
		return w
	var r := Rect2(p, Vector2(w, h))
	if _ink != null and dev == MoveList.Device.PC:
		var id: RID = ci.get_canvas_item()
		var k: float = h * 0.16
		for b: Array in [[r, Color(0.52, 0.64, 0.72)], [Rect2(p, Vector2(w, h * 0.88)), C_KEY]]:
			var q: Rect2 = b[0]
			HudDraw.poly(id, PackedVector2Array([q.position + Vector2(k, 0), Vector2(q.end.x - k, q.position.y), Vector2(q.end.x, q.position.y + k),
				Vector2(q.end.x, q.end.y - k), Vector2(q.end.x - k, q.end.y), Vector2(q.position.x + k, q.end.y),
				Vector2(q.position.x, q.end.y - k), Vector2(q.position.x, q.position.y + k)]), b[1])
		_string(ci, font, p + Vector2((w - _w(font, s, fs)) * 0.5, h * 0.46), s, fs, C_INK)
		return w
	var sb := StyleBoxFlat.new()
	sb.anti_aliasing = true
	var ink: Color = C_INK
	match dev:
		MoveList.Device.PC:   # tecla con canto inferior
			sb.bg_color = C_KEY
			sb.border_color = Color(0.52, 0.64, 0.72)
			sb.border_width_bottom = int(maxf(h * 0.1, 2.0))
			sb.set_corner_radius_all(int(h * 0.16))
		MoveList.Device.PAD:
			sb.bg_color = Color(0.20, 0.27, 0.34)
			sb.border_color = Color(0.62, 0.74, 0.84)
			sb.set_border_width_all(1)
			sb.set_corner_radius_all(int(h * 0.3))
			ink = C_KEY
		_:
			sb.bg_color = Color(0.03, 0.12, 0.17)
			sb.border_color = Color(0.50, 0.91, 1.0)
			sb.set_border_width_all(2)
			sb.set_corner_radius_all(int(h * 0.5))
			ink = Color(0.72, 0.95, 1.0)
	ci.draw_style_box(sb, r)
	_string(ci, font, p + Vector2((w - _w(font, s, fs)) * 0.5, h * (0.46 if dev == MoveList.Device.PC else 0.5)), s, fs, ink)
	return w
