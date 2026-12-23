class_name ZoneHUD
extends Control
## Silueta del mecha con el estado de cada zona: claro → ámbar → rojo → rota (parpadea).
## Un aviso breve nombra la zona que se rompe y qué se pierde.

const LOSS: PackedStringArray = ["menos fijado", "menos energía", "cañón lento", "menos puntería", "menos velocidad", "menos velocidad"]
var zones: ZoneDamage
var _flash: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var _msg: String = ""
var _msg_t: float = 0.0
var _t: float = 0.0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(96, 132)
	size = custom_minimum_size

func bind(z: ZoneDamage) -> void:
	if zones == z:
		return
	zones = z
	z.zone_changed.connect(func(i: int, _l: float) -> void:
		_flash[i] = 1.0
		queue_redraw())
	z.zone_broken.connect(func(i: int) -> void:
		_msg = "%s DAÑADO · %s" % [ZoneDamage.NAMES[i], LOSS[i]] if i != ZoneDamage.LEG_L and i != ZoneDamage.LEG_R else "%s DAÑADA · %s" % [ZoneDamage.NAMES[i], LOSS[i]]
		_msg_t = 2.6)
	queue_redraw()

func _process(delta: float) -> void:
	if zones == null or not is_instance_valid(zones):
		return
	_t += delta
	var busy: bool = _msg_t > 0.0 or zones.broken_count() > 0
	_msg_t = maxf(_msg_t - delta, 0.0)
	for i: int in 6:
		if _flash[i] > 0.0:
			_flash[i] = maxf(_flash[i] - delta * 3.0, 0.0)
			busy = true
	if busy:
		queue_redraw()

func _color(i: int) -> Color:
	var l: float = zones.level[i]
	var c: Color = Color(0.62, 0.86, 0.95, 0.85).lerp(Color(1.0, 0.72, 0.2, 0.95), smoothstep(0.15, 0.6, l)).lerp(Color(1.0, 0.22, 0.12, 1.0), smoothstep(0.6, 0.95, l))
	if l >= 1.0:
		c = Color(1.0, 0.15, 0.08, 0.45 + 0.5 * absf(sin(_t * 5.0)))
	return c.lerp(Color.WHITE, _flash[i] * 0.8)

func _poly(i: int, pts: Array, mirror: bool = false) -> void:
	var p := PackedVector2Array()
	for v: Vector2 in pts:
		p.append(Vector2(48.0 + (-v.x if mirror else v.x), v.y))
	draw_colored_polygon(p, _color(i))
	p.append(p[0])
	draw_polyline(p, Color(0.03, 0.05, 0.08, 0.9), 1.5, true)

func _draw() -> void:
	if zones == null or not is_instance_valid(zones):
		return
	draw_rect(Rect2(Vector2.ZERO, Vector2(96, 132)), Color(0.04, 0.07, 0.11, 0.55))
	_poly(ZoneDamage.HEAD, [Vector2(-7, 14), Vector2(0, 8), Vector2(7, 14), Vector2(6, 23), Vector2(-6, 23)])
	_poly(ZoneDamage.TORSO, [Vector2(-19, 27), Vector2(19, 27), Vector2(16, 45), Vector2(8, 58), Vector2(12, 68), Vector2(-12, 68), Vector2(-8, 58), Vector2(-16, 45)])
	# Vista desde atrás, como se ve al robot: su izquierda queda a la izquierda.
	for right: bool in [false, true]:
		_poly(ZoneDamage.ARM_R if right else ZoneDamage.ARM_L, [Vector2(-22, 26), Vector2(-37, 30), Vector2(-36, 46), Vector2(-39, 74), Vector2(-28, 74), Vector2(-25, 46), Vector2(-21, 40)], right)
		_poly(ZoneDamage.LEG_R if right else ZoneDamage.LEG_L, [Vector2(-2, 71), Vector2(-14, 71), Vector2(-17, 92), Vector2(-22, 122), Vector2(-6, 122), Vector2(-5, 94)], right)
	if _msg_t > 0.0:
		var a: float = clampf(_msg_t * 2.0, 0.0, 1.0)
		var f: Font = get_theme_default_font()
		draw_string_outline(f, Vector2(108, 74), _msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, 6, Color(0, 0, 0, a))
		draw_string(f, Vector2(108, 74), _msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(1.0, 0.45, 0.3, a))
