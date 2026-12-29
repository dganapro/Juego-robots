class_name MissionHUD
extends Control
## Objetivo de la oleada (panel arriba al centro), marcadores en el mundo con distancia y la
## radio del escuadrón. Un solo Control dibujado; los clics lo atraviesan.

const W: float = 430.0
const RADIO_W: float = 640.0
const EDGE: float = 70.0

var hud: HUD
var mission: MissionDirector
var _font: Font
var _queue: Array = []      # [quién, texto]
var _line: Array = []
var _line_t: float = 0.0
var _gap: float = 0.0
var _flash: float = 0.0
var _t: float = 0.0
var lines_shown: int = 0

func _init() -> void:
	name = "MissionHUD"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

func _ready() -> void:
	_font = ThemeDB.fallback_font

func bind(h: HUD, m: MissionDirector) -> void:
	hud = h
	mission = m
	m.changed.connect(func() -> void: _flash = 1.0)
	m.radio.connect(push)

func push(who: Dictionary, text: String) -> void:
	# Si la acción va más rápido que la lectura, manda lo último.
	while _queue.size() >= 4:
		_queue.pop_front()
	_queue.append([who, text])

func radio_text() -> String:
	return String(_line[1]) if not _line.is_empty() else ""

func clear_radio() -> void:
	_queue.clear()
	_line = []

func _process(delta: float) -> void:
	var dt: float = minf(delta / maxf(Engine.time_scale, 0.001), 0.1)
	_t += dt
	_flash = move_toward(_flash, 0.0, dt * 1.2)
	if hud == null or hud.mecha == null or not hud.visible:   # durante el cine del Coloso la radio espera
		return
	if not _line.is_empty():
		_line_t -= dt
		if _line_t <= 0.0:
			_line = []
			_gap = 0.35
	else:
		_gap -= dt
		if _gap <= 0.0 and not _queue.is_empty() and not hud.is_hangar_screen_open():
			_line = _queue.pop_front()
			_line_t = RadioScript.reading_time(_line[1])
			lines_shown += 1
			hud.mecha.play_sfx(&"SFX_Radio", 0.03, -8.0)
	queue_redraw()

func _scale() -> float:
	return clampf(size.y / 1080.0, 0.8, 1.2) * (1.12 if hud.touch_layout_active() else 1.0)

func panel_rect() -> Rect2:
	var k: float = _scale()
	var y: float = hud.visor.score_rect().end.y + 8.0
	if hud.boss_bar_visible():
		y = 122.0
	if hud.touch_layout_active():   # deja libres CABINA y la pausa
		y += 34.0 * k
	return Rect2((size.x - W * k) * 0.5, y, W * k, 74.0 * k)

func _draw() -> void:
	if hud == null or hud.mecha == null or hud.is_hangar_screen_open() or hud.is_result_open():
		return
	var k: float = _scale()
	var coach: bool = hud.coach != null and hud.coach.active and hud.coach.visible
	if not hud.is_picker_open():
		if mission.state != "" and not coach:
			_draw_panel(k)
		_draw_markers(k)
	if not _line.is_empty():
		_draw_radio(k)

func _txt(p: Vector2, s: String, fs: int, col: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, w: float = -1.0) -> void:
	draw_string_outline(_font, p, s, align, w, fs, 5, Color(0.0, 0.0, 0.0, 0.75))
	draw_string(_font, p, s, align, w, fs, col)

func _draw_panel(k: float) -> void:
	var r: Rect2 = panel_rect()
	var ok: bool = mission.state == "done"
	var col: Color = HUD.C_OK if ok else HUD.C_WARN
	VisorHUD.plate(self, r, 10.0 * k, Color(0.02, 0.06, 0.1, 0.72).lerp(Color(col, 0.6), _flash * 0.5), Color(col, 0.8))
	_txt(r.position + Vector2(0.0, 27.0 * k), mission.title(), int(21 * k), col, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	_txt(r.position + Vector2(0.0, 49.0 * k), mission.detail(), int(16 * k), Color(0.88, 0.95, 1.0), HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	var p: float = mission.progress()
	if p >= 0.0:
		var b := Rect2(r.position + Vector2(16.0, 59.0) * k, Vector2(r.size.x - 32.0 * k, 6.0 * k))
		draw_rect(b, Color(0.0, 0.0, 0.0, 0.6))
		var bc: Color = col
		if mission.kind == "defend" and not ok:
			bc = HUD.C_HUD if p > 0.5 else (HUD.C_WARN if p > 0.25 else HUD.C_DANGER)
		draw_rect(Rect2(b.position, Vector2(b.size.x * p, b.size.y)), bc)

func _draw_markers(k: float) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return
	var me: Vector3 = hud.mecha.global_position
	for m: Dictionary in mission.markers():
		var pos: Vector3 = m.pos
		var p: Vector2 = cam.unproject_position(pos)
		var behind: bool = cam.is_position_behind(pos)
		var c: Vector2 = size * 0.5
		var lim := Rect2(Vector2(EDGE, 210.0 * k), size - Vector2(EDGE * 2.0, 420.0 * k))
		var off: bool = behind or not lim.has_point(p)
		if off:   # al borde, apuntando hacia dónde girar
			var d: Vector2 = (p - c) * (-1.0 if behind else 1.0)
			if behind:
				d.y = absf(d.y)
			d = d.normalized() if d.length() > 0.01 else Vector2.DOWN
			var hx: float = lim.size.x * 0.5 / maxf(absf(d.x), 0.001)
			var hy: float = lim.size.y * 0.5 / maxf(absf(d.y), 0.001)
			p = lim.get_center() + d * minf(hx, hy)
			var cp: Control = hud.command_panel   # no se esconde bajo la lista de controles
			if cp != null and cp.is_visible_in_tree():
				var r: Rect2 = (get_global_transform().affine_inverse() * cp.get_global_rect()).grow(24.0 * k)
				if p.x > r.position.x - 90.0 * k and p.y > r.position.y and p.y < r.end.y:
					p.x = r.position.x - 90.0 * k
			var n := Vector2(-d.y, d.x)
			draw_colored_polygon(PackedVector2Array([p + d * 26.0 * k, p + d * 12.0 * k + n * 9.0 * k, p + d * 12.0 * k - n * 9.0 * k]), m.color)
		# Encima de la mira no estorba: se vuelve casi transparente.
		var col := Color(m.color, clampf((p.distance_to(c) - 60.0 * k) / (120.0 * k), 0.25, 1.0))
		var u: float = (9.0 + 1.5 * sin(_t * 4.0)) * k
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -u), p + Vector2(u, 0), p + Vector2(0, u), p + Vector2(-u, 0)]), col)
		draw_polyline(PackedVector2Array([p + Vector2(0, -u - 4), p + Vector2(u + 4, 0), p + Vector2(0, u + 4), p + Vector2(-u - 4, 0), p + Vector2(0, -u - 4)]), Color(0.0, 0.0, 0.0, 0.6), 2.0)
		_txt(p + Vector2(-90.0 * k, 28.0 * k), "%s · %d m" % [m.label, int(me.distance_to(pos))], int(15 * k), Color(1.0, 1.0, 1.0, col.a), HORIZONTAL_ALIGNMENT_CENTER, 180.0 * k)
		var w: float = 70.0 * k
		draw_rect(Rect2(p + Vector2(-w * 0.5, 34.0 * k), Vector2(w, 4.0 * k)), Color(0.0, 0.0, 0.0, 0.6))
		draw_rect(Rect2(p + Vector2(-w * 0.5, 34.0 * k), Vector2(w * float(m.ratio), 4.0 * k)), col)

func radio_rect() -> Rect2:
	var k: float = _scale()
	var h: float = 84.0 * k
	# En PC, sobre la línea de ayuda; en celular, bajo el objetivo (abajo van los pulgares).
	var y: float = size.y - 176.0 * k
	if hud.touch_layout_active() or hud.in_cockpit():
		var top: Rect2 = panel_rect()
		y = top.position.y + (top.size.y + 8.0 * k if mission.state != "" else 0.0)
		if hud.coach != null and hud.coach.active and hud.coach.visible:   # bajo "Primeros pasos", sin taparlo
			var below: Rect2 = get_global_transform().affine_inverse() * hud.coach.get_global_rect()
			y = maxf(y, below.end.y + 6.0 * k)
	var w: float = minf(RADIO_W * k, size.x - 860.0 if size.x > 1500.0 else size.x * 0.44)
	return Rect2((size.x - w) * 0.5, y, w, h)

func _draw_radio(k: float) -> void:
	var r: Rect2 = radio_rect()
	var who: Dictionary = _line[0]
	var full: float = RadioScript.reading_time(_line[1])
	var a: float = clampf(minf(_line_t, full - _line_t) / 0.2, 0.0, 1.0)
	VisorHUD.plate(self, r, 10.0 * k, Color(0.02, 0.06, 0.1, 0.8 * a), Color(who.color, 0.8 * a))
	# Onda de voz en vez de retrato: se anima mientras habla.
	var o: Vector2 = r.position + Vector2(18.0, 42.0) * k
	for i: int in 7:
		var amp: float = (6.0 + 16.0 * absf(sin(_t * (7.0 + i * 1.7) + i * 2.0))) * k if _line_t > 0.5 else 4.0 * k
		draw_line(o + Vector2(i * 6.0 * k, -amp * 0.5), o + Vector2(i * 6.0 * k, amp * 0.5), Color(who.color, a), 3.0 * k)
	var x: float = 72.0 * k
	_txt(r.position + Vector2(x, 23.0 * k), who.name, int(15 * k), Color(who.color, a))
	draw_multiline_string(_font, r.position + Vector2(x, 45.0 * k), _line[1], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - x - 14.0 * k, int(18 * k), 2,
		Color(0.94, 0.98, 1.0, a))
