class_name CommandPanel
extends Control
## Panel de la partida: cada botón y para qué sirve AHORA (robot, vehículo o tercera
## forma), en teclado o mando según lo último que se tocó. Solo se redibuja al cambiar
## de forma, de robot o de dispositivo. En celular no se usa: los botones ya están en
## pantalla (ver TouchControls.begin_guide).

const W: float = 340.0
const ROW: float = 24.0
const KEY_H: float = 20.0
const TITLE_H: float = 30.0
const PAD: float = 12.0

var rows: Array = []        # [fichas, texto, id]
var device: MoveList.Device = MoveList.Device.PC
var _title: String = ""
var _key: String = ""
var _col: float = 0.0
var _burst_ready: bool = false

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(W, 100.0)

func refresh(mecha: MechaController, dev: MoveList.Device) -> void:
	var c: ChassisData = mecha.chassis
	var key: String = "%d|%d|%d|%s|%s" % [dev, PadGlyphs.style(), int(mecha.mode), c.id if c != null else &"", mecha.can_swing()]
	var full: bool = mecha.can_full_burst()
	if key == _key and full == _burst_ready:
		return
	_key = key
	_burst_ready = full
	device = dev
	_title = MoveList.form_name(c, int(mecha.mode))
	rows.clear()
	_col = 0.0
	for r: Array in MoveList.live_rows(c, int(mecha.mode), mecha.can_swing()):
		var t: Array[Dictionary] = MoveList.tokens(r[0], dev, c, int(mecha.mode))
		rows.append([t, r[1], r[2]])
		_col = maxf(_col, KeyRow.measure(t, dev, KEY_H))
	size = Vector2(W, TITLE_H + rows.size() * ROW + 8.0)
	queue_redraw()

## Texto de una fila por su id (pruebas).
func row_text(id: StringName) -> String:
	for r: Array in rows:
		if r[2] == id:
			return "%s · %s" % [(r[0] as Array).map(func(t: Dictionary) -> String: return "%s %s %s" % [t.get("pre", ""), t.t, t.get("post", "")]), r[1]]
	return ""

func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	var ci: RID = get_canvas_item()
	var ink := HudDraw.new()
	HudDraw.rect(ci, Rect2(Vector2.ZERO, size), Color(HUD.C_BG, 0.78))
	HudDraw.rect(ci, Rect2(0.0, 0.0, size.x, 2.0), HUD.C_HUD)
	ink.text(font, Vector2(PAD, 21.0), "CONTROLES · " + _title, 15, HUD.C_HUD, HORIZONTAL_ALIGNMENT_LEFT, W - PAD * 2.0)
	for i: int in rows.size():
		var y: float = TITLE_H + i * ROW
		var hot: bool = _burst_ready and rows[i][2] == &"burst"
		if hot:
			HudDraw.rect(ci, Rect2(0.0, y, size.x, ROW), Color(1.0, 0.82, 0.35, 0.22))
		KeyRow.paint(self, Vector2(PAD, y + (ROW - KEY_H) * 0.5), rows[i][0], device, KEY_H, ink)
		var tx: float = PAD + _col + 10.0
		ink.text(font, Vector2(tx, y + 17.0), rows[i][1], 14, Color(1.0, 0.86, 0.45) if hot else Color(0.90, 0.96, 1.0),
			HORIZONTAL_ALIGNMENT_LEFT, W - tx - 6.0)
	ink.flush(self)
