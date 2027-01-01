class_name HudDraw
extends RefCounted
## Dibujo del HUD en pocas llamadas. draw_arc, draw_circle, draw_polyline y las líneas suavizadas
## van cada una en su propia llamada de dibujo (el visor sumaba más de 300, un tercio de la partida).
## Aquí todo son cuadriláteros sin textura, que el motor junta; y los textos se guardan y salen al
## final ordenados por tamaño, para no alternar de textura en cada uno.

const _UV: PackedVector2Array = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
static var _col: PackedColorArray = [Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE]

static func quad(ci: RID, a: Vector2, b: Vector2, c: Vector2, d: Vector2, col: Color) -> void:
	_col.fill(col)
	RenderingServer.canvas_item_add_primitive(ci, PackedVector2Array([a, b, c, d]), _col, _UV, RID())

static func line(ci: RID, a: Vector2, b: Vector2, col: Color, w: float) -> void:
	var n: Vector2 = (b - a).normalized().orthogonal() * w * 0.5
	quad(ci, a + n, b + n, b - n, a - n, col)

static func arc(ci: RID, c: Vector2, r: float, from: float, to: float, points: int, col: Color, w: float) -> void:
	var steps: int = maxi(points - 1, 1)
	var da: float = (to - from) / steps
	var r0: float = r - w * 0.5
	var r1: float = r + w * 0.5
	var u := Vector2.from_angle(from)
	_col.fill(col)
	for i: int in steps:
		var v := Vector2.from_angle(from + da * (i + 1))
		RenderingServer.canvas_item_add_primitive(ci, PackedVector2Array([c + u * r0, c + u * r1, c + v * r1, c + v * r0]), _col, _UV, RID())
		u = v

## Disco: abanico de cuadriláteros (sides par).
static func disc(ci: RID, c: Vector2, r: float, col: Color, sides: int = 8) -> void:
	var da: float = TAU / sides
	_col.fill(col)
	for i: int in range(0, sides, 2):
		RenderingServer.canvas_item_add_primitive(ci, PackedVector2Array([c, c + Vector2.from_angle(da * i) * r,
			c + Vector2.from_angle(da * (i + 1)) * r, c + Vector2.from_angle(da * (i + 2)) * r]), _col, _UV, RID())

static func rect(ci: RID, r: Rect2, col: Color) -> void:
	quad(ci, r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), col)

static func frame(ci: RID, r: Rect2, col: Color, w: float) -> void:
	path(ci, PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), r.position]), col, w)

static func path(ci: RID, p: PackedVector2Array, col: Color, w: float) -> void:
	for i: int in p.size() - 1:
		var k: Vector2 = (p[i + 1] - p[i]).normalized() * w * 0.5   # solapa la esquina
		line(ci, p[i] - k, p[i + 1] + k, col, w)

## Polígono convexo.
static func poly(ci: RID, p: PackedVector2Array, col: Color) -> void:
	_col.fill(col)
	for i: int in range(1, p.size() - 1, 2):
		RenderingServer.canvas_item_add_primitive(ci, PackedVector2Array([p[0], p[i], p[i + 1], p[mini(i + 2, p.size() - 1)]]), _col, _UV, RID())

## Triángulos sueltos de un polígono cualquiera (los índices se calculan una vez por dibujo).
static var _tri: Dictionary = {}
static func shape(ci: RID, key: StringName, p: PackedVector2Array, col: Color) -> void:
	if not _tri.has(key):
		_tri[key] = Geometry2D.triangulate_polygon(p)
	var t: PackedInt32Array = _tri[key]
	_col.fill(col)
	for i: int in range(0, t.size(), 3):
		RenderingServer.canvas_item_add_primitive(ci, PackedVector2Array([p[t[i]], p[t[i + 1]], p[t[i + 2]], p[t[i + 2]]]), _col, _UV, RID())

# --- Textos ---
## Pendientes: tamaño → [[fuente, posición, texto, alineación, ancho, color, borde, color del borde], …]
var _texts: Dictionary = {}

func text(font: Font, pos: Vector2, s: String, fs: int, col: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, w: float = -1.0,
		edge: int = 0, edge_col: Color = Color.BLACK) -> void:
	var l: Variant = _texts.get(fs)
	if l == null:
		l = []
		_texts[fs] = l
	(l as Array).append([font, pos, s, align, w, col, edge, edge_col])

## Dibuja lo guardado: primero todos los bordes de un tamaño, luego sus letras.
func flush(ci: CanvasItem) -> void:
	var id: RID = ci.get_canvas_item()
	for fs: int in _texts:
		for t: Array in _texts[fs]:
			if t[6] > 0:
				(t[0] as Font).draw_string_outline(id, t[1], t[2], t[3], t[4], fs, t[6], t[7])
	for fs: int in _texts:
		for t: Array in _texts[fs]:
			(t[0] as Font).draw_string(id, t[1], t[2], t[3], t[4], fs, t[5])
	_texts.clear()
