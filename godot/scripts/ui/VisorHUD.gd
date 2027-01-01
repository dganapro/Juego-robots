class_name VisorHUD
extends Control
## Visor de combate: barra de formas (arriba-izquierda), oleada y puntaje (arriba-centro),
## radar (arriba-derecha) y mira con el estado del robot (centro):
##   arco izquierdo = blindaje · arco derecho = energía · arco superior = núcleo (Full Burst)
##   hexágono = habilidad de la forma actual con su tecla · flechas = salva de misiles.
## El calor y la recarga del cañón siguen en el anillo interior (HUD.HudOverlay).
## Solo dibuja (sin nodos por dato). El radar se refresca a 20 Hz y el resto a 30 Hz.

const FONT_PATH: String = "res://art/ui/visor.woff2"
const C_LINE := Color(0.30, 0.72, 1.0, 0.65)
const C_BG := Color(0.02, 0.07, 0.13, 0.66)
const C_ENERGY := Color(0.70, 0.55, 1.0)
const RADAR_RANGE: float = 130.0
const ARMOR_SEGS: int = 22
const CORE_SEGS: int = 11
const MISSILES: int = 8

var hud: HUD
var _ink := HudDraw.new()
@onready var _ci: RID = get_canvas_item()
var font: Font
var _k: float = 1.0
var _t: float = 0.0
var _acc: float = 0.0
var _radar: Radar
## Rastro del blindaje perdido (baja despacio, como en los juegos de pelea).
var _hp_lag: float = 1.0
var _hp_flash: float = 0.0
var _hp_prev: float = 1.0
## Destello del panel de formas al transformar.
var _form_flash: float = 0.0
var _form_prev: int = -1

func _init() -> void:
	name = "VisorHUD"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

func _ready() -> void:
	font = load(FONT_PATH) as Font
	if font == null:
		font = ThemeDB.fallback_font
	_radar = Radar.new()
	_radar.visor = self
	add_child(_radar)

func touch() -> bool:
	return hud != null and hud.touch_layout_active()

func _process(delta: float) -> void:
	if hud == null or hud.mecha == null:
		return
	var dt: float = minf(delta / maxf(Engine.time_scale, 0.001), 0.1)
	_t += dt
	_k = clampf(size.y / 1080.0, 0.6, 1.25)
	var hp: float = hp_ratio()
	if hp < _hp_prev - 0.001:
		_hp_flash = 1.0
	_hp_prev = hp
	_hp_lag = maxf(move_toward(_hp_lag, hp, dt * 0.35), hp)
	_hp_flash = maxf(_hp_flash - dt * 3.0, 0.0)
	_form_flash = maxf(_form_flash - dt * 2.5, 0.0)
	if int(hud.mecha.mode) != _form_prev:
		_form_prev = int(hud.mecha.mode)
		_form_flash = 1.0
	_radar.place()
	_acc += dt
	if _acc >= 1.0 / 30.0:
		_acc = fmod(_acc, 1.0 / 30.0)
		queue_redraw()

# =====================================================================
# Lecturas
# =====================================================================
func hp_ratio() -> float:
	return clampf(hud.mecha.health / maxf(hud.mecha.max_health, 1.0), 0.0, 1.0)

func energy_ratio() -> float:
	return clampf(hud.mecha.energy / maxf(hud.mecha.max_energy, 1.0), 0.0, 1.0)

func core_ratio() -> float:
	return clampf(hud.mecha.burst / maxf(hud.mecha.burst_max, 1.0), 0.0, 1.0)

## Formas del robot actual, en orden: [{mode, name, icon}].
func forms() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var c: ChassisData = hud.mecha.chassis
	if c == null:
		return out
	if c.can_transform:
		out.append({"mode": MechaController.Mode.JET, "name": c.vehicle_name, "icon": &"jet" if c.vehicle_flies() else &"car"})
	if c.guardian_mode:
		out.append({"mode": MechaController.Mode.GUARDIAN, "name": MoveList.third_short(c),
			"icon": &"heli" if c.guardian_name == "HELICÓPTERO" else &"guard"})
	out.append({"mode": MechaController.Mode.ROBOT, "name": "ROBOT", "icon": &"robot"})
	return out

## Texto del puntaje, siempre con seis cifras.
func score_text() -> String:
	return "%06d" % (hud.director.score if hud.director != null else 0)

func wave_text() -> String:
	if hud.director == null:
		return "00"
	var goal: String = " / %d" % hud.director.level.last_wave if hud.director.level != null else ""
	return "%02d" % hud.director.wave + goal

## Borde inferior de la barra de formas (la silueta de daño va debajo).
func forms_bottom() -> float:
	return 154.0 * _k

func radar() -> Radar:
	return _radar

# =====================================================================
# Dibujo
# =====================================================================
func _draw() -> void:
	if hud == null or hud.mecha == null or hud.is_picker_open():
		return
	_draw_forms()
	_draw_score()
	if hud.mecha.alive:
		_draw_sight(size * 0.5)
	_ink.flush(self)

func text(pos: Vector2, s: String, fs: int, col: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, w: float = -1.0) -> void:
	_ink.text(font, pos, s, fs, col, align, w, maxi(int(fs * 0.22), 3), Color(0.0, 0.02, 0.05, 0.8 * col.a))

## Mismo texto con borde, dibujado sobre otro Control (rótulo de habilidad).
func font_draw(ci: CanvasItem, pos: Vector2, s: String, fs: int, col: Color) -> void:
	ci.draw_string_outline(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(int(fs * 0.22), 3), Color(0.0, 0.02, 0.05, 0.8 * col.a))
	ci.draw_string(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

func text_w(s: String, fs: int) -> float:
	return font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x

## Panel con dos esquinas cortadas y filo brillante.
static func plate(ci: CanvasItem, r: Rect2, cut: float, fill: Color, line: Color) -> void:
	var p := PackedVector2Array([r.position + Vector2(cut, 0), Vector2(r.end.x, r.position.y),
		Vector2(r.end.x, r.end.y - cut), Vector2(r.end.x - cut, r.end.y), Vector2(r.position.x, r.end.y), r.position + Vector2(0, cut)])
	var id: RID = ci.get_canvas_item()
	HudDraw.poly(id, p, fill)
	p.append(p[0])
	HudDraw.path(id, p, line, 1.5)

func _draw_forms() -> void:
	var list: Array[Dictionary] = forms()
	if list.is_empty():
		return
	var k: float = _k
	var o := Vector2(24, 24) * k
	var fs: int = roundi(17 * k)
	var h: float = 34.0 * k
	var widths: Array[float] = []
	var total: float = 0.0
	for f: Dictionary in list:
		var w: float = text_w(f.name, fs) + 58.0 * k
		widths.append(w)
		total += w + 4.0 * k
	var title: String = "CONFIGURACIÓN " + hud.mecha.chassis.display_name.to_upper()
	total = maxf(total, text_w(title, roundi(15 * k)))
	var arms: bool = hud.mecha.loadout.form_ok()
	total = maxf(total, 318.0 * k)
	plate(self, Rect2(o, Vector2(total + 24.0 * k, (130.0 if arms else 92.0) * k)), 12.0 * k, C_BG, Color(C_LINE, 0.65 + 0.35 * _form_flash))
	text(o + Vector2(14, 22) * k, title, roundi(15 * k), Color(0.55, 0.86, 1.0))
	var x: float = o.x + 12.0 * k
	var y: float = o.y + 30.0 * k
	for i: int in list.size():
		var f: Dictionary = list[i]
		var on: bool = int(f.mode) == int(hud.mecha.mode)
		var w: float = widths[i]
		var sk: float = 9.0 * k
		var poly := PackedVector2Array([Vector2(x, y), Vector2(x + w - sk, y), Vector2(x + w, y + h * 0.5), Vector2(x + w - sk, y + h),
			Vector2(x, y + h), Vector2(x + sk, y + h * 0.5)])
		var fill: Color = Color(0.36, 0.83, 1.0).lerp(Color.WHITE, _form_flash * 0.7) if on else Color(0.10, 0.22, 0.32, 0.55)
		HudDraw.poly(_ci, poly, fill)
		var ink: Color = Color(0.01, 0.06, 0.12) if on else Color(0.62, 0.76, 0.86, 0.75)
		_icon(f.icon, Vector2(x + 26.0 * k, y + h * 0.5), 10.0 * k, ink)
		_ink.text(font, Vector2(x + 42.0 * k, y + h * 0.5 + fs * 0.36), f.name, fs, ink)
		x += w + 4.0 * k
	if arms:
		_draw_arms(o + Vector2(12, 72) * k, k)
	text(o + Vector2(14, 122 if arms else 84) * k, "%s   %s" % [hud.state_text(), hud.speed_text()], roundi(14 * k), HUD.C_SOFT)

## Equipo en las manos: dos armas ↔ espada y escudo.
func _draw_arms(o: Vector2, k: float) -> void:
	var blade: bool = hud.mecha.loadout.set_now == Loadout.Set.BLADE
	var fs: int = roundi(14 * k)
	var x: float = o.x
	for i: int in 2:
		var on: bool = blade == (i == 1)
		var s: String = "ESPADA Y ESCUDO" if i == 1 else "DOS ARMAS"
		var w: float = text_w(s, fs) + 20.0 * k
		HudDraw.rect(_ci, Rect2(x, o.y, w, 26.0 * k), Color(1.0, 0.72, 0.25) if on else Color(0.10, 0.22, 0.32, 0.55))
		_ink.text(font, Vector2(x + 10.0 * k, o.y + 18.0 * k), s, fs, Color(0.08, 0.04, 0.0) if on else Color(0.62, 0.76, 0.86, 0.75))
		x += w + 4.0 * k
	if not touch():
		text(Vector2(x + 6.0 * k, o.y + 18.0 * k), hud.action_key(InputSetup.SWAP_ARMS), fs, Color.WHITE)

func _icon(id: StringName, c: Vector2, r: float, col: Color) -> void:
	var p: Array
	match id:
		&"jet":
			p = [[0, -1.1], [0.2, -0.2], [1.1, 0.45], [1.1, 0.65], [0.22, 0.45], [0.4, 1.0], [0, 0.85], [-0.4, 1.0], [-0.22, 0.45], [-1.1, 0.65], [-1.1, 0.45], [-0.2, -0.2]]
		&"guard":
			p = [[0, -1.0], [0.2, -0.4], [1.2, -0.05], [1.2, 0.15], [0.3, 0.15], [0.7, 1.0], [0.35, 1.0], [0, 0.35], [-0.35, 1.0], [-0.7, 1.0], [-0.3, 0.15], [-1.2, 0.15], [-1.2, -0.05], [-0.2, -0.4]]
		&"heli":
			p = [[-1.1, -0.85], [1.1, -0.85], [1.1, -0.65], [0.12, -0.65], [0.12, -0.35], [0.55, 0.0], [0.45, 0.6], [0.12, 0.7], [0.12, 1.1], [-0.12, 1.1], [-0.12, 0.7], [-0.45, 0.6], [-0.55, 0.0], [-0.12, -0.35], [-0.12, -0.65], [-1.1, -0.65]]
		&"car":
			p = [[-1.1, 0.15], [-0.75, 0.0], [-0.45, -0.55], [0.45, -0.55], [0.75, 0.0], [1.1, 0.15], [1.1, 0.6], [0.8, 0.6], [0.65, 0.9], [0.35, 0.6], [-0.35, 0.6], [-0.65, 0.9], [-0.8, 0.6], [-1.1, 0.6]]
		_:
			p = [[-0.25, -1.1], [0.25, -1.1], [0.25, -0.7], [0.85, -0.6], [0.85, 0.25], [0.55, 0.25], [0.45, -0.15], [0.45, 1.05], [0.12, 1.05], [0, 0.4], [-0.12, 1.05], [-0.45, 1.05], [-0.45, -0.15], [-0.55, 0.25], [-0.85, 0.25], [-0.85, -0.6], [-0.25, -0.7]]
	var pts := PackedVector2Array()
	for v: Array in p:
		pts.append(c + Vector2(v[0], v[1]) * r)
	HudDraw.shape(_ci, id, pts, col)

## Oleada y puntaje. En celular va a la izquierda del radar: arriba al centro está la pausa.
func score_rect() -> Rect2:
	var s := Vector2(400, 92) * _k
	if touch():
		return Rect2(Vector2(_radar.position.x - s.x - 14.0 * _k, 24.0 * _k), s)
	return Rect2(Vector2((size.x - s.x) * 0.5, 24.0 * _k), s)

func _draw_score() -> void:
	# Con el jefe en pantalla su barra ocupa el centro.
	if hud.boss_bar_visible() and not touch():
		return
	var k: float = _k
	var r: Rect2 = score_rect()
	plate(self, r, 12.0 * k, C_BG, C_LINE)
	var o: Vector2 = r.position
	var lab := Color(0.55, 0.86, 1.0)
	text(o + Vector2(20, 22) * k, "OLEADA", roundi(14 * k), lab)
	text(o + Vector2(20, 60) * k, wave_text(), roundi(40 * k), Color.WHITE)
	text(o + Vector2(0, 22) * k, "PUNTAJE", roundi(14 * k), lab, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 20.0 * k)
	text(o + Vector2(0, 60) * k, score_text(), roundi(40 * k), Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 20.0 * k)
	text(o + Vector2(20, 82) * k, hud.horde_text(), roundi(14 * k), HUD.C_SOFT)
	if hud.director != null and hud.director.endurance:
		_draw_endurance(r, k)

## Resistencia: vidas como bloques de blindaje y multiplicador de la cadena, bajo el puntaje.
func _draw_endurance(r: Rect2, k: float) -> void:
	var d: WaveDirector = hud.director
	var y: float = r.end.y + 8.0 * k
	var last: bool = d.lives <= 1
	text(Vector2(r.position.x + 4.0 * k, y + 17.0 * k), "VIDAS", roundi(15 * k), HUD.C_DANGER if last else HUD.C_SOFT)
	for i: int in WaveDirector.LIVES:
		var on: bool = i < d.lives
		var c: Color = (HUD.C_DANGER if last else HUD.C_OK) if on else Color(0.5, 0.6, 0.66, 0.4)
		if on and last:
			c.a = 0.6 + 0.4 * absf(sin(_t * 5.0))
		var box := Rect2(Vector2(r.position.x + (62.0 + 30.0 * i) * k, y + 3.0 * k), Vector2(24, 15) * k)
		if on:
			HudDraw.rect(_ci, box, c)
		HudDraw.frame(_ci, box, c, 1.5)
	if d.chain >= 2:
		text(Vector2(r.position.x, y + 18.0 * k), "CADENA %d  ×%.2f" % [d.chain, d.chain_mult()], roundi(17 * k), Color(1.0, 0.8, 0.35), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 4.0 * k)

## Mira completa. En celular solo los arcos y el número: los botones ya dicen el resto.
func _draw_sight(c: Vector2) -> void:
	var small: bool = touch()
	var k: float = _k * (0.86 if small else 1.0)
	var r: float = 104.0 * k
	var hp: float = hp_ratio()
	var low: bool = hp < 0.3
	var base: Color = HUD.C_DANGER if low else Color(0.42, 0.85, 1.0)
	if low:
		base.a = 0.65 + 0.35 * absf(sin(_t * 6.0))
	# Blindaje: 22 tramos de abajo hacia arriba.
	var a0: float = deg_to_rad(127.0)
	var step: float = deg_to_rad(106.0) / ARMOR_SEGS
	for i: int in ARMOR_SEGS:
		var f: float = float(i + 1) / ARMOR_SEGS
		var col: Color = Color(base, base.a * 0.16)
		if f <= hp + 0.001 or (i == 0 and hp > 0.0):
			col = base.lerp(Color.WHITE, _hp_flash * 0.8)
		elif f <= _hp_lag:
			col = Color(1.0, 0.55, 0.3, 0.75)
		HudDraw.arc(_ci, c, r, a0 + step * (i + 0.12), a0 + step * (i + 0.80), 3, col, 7.0 * k)
	# Energía.
	var en: float = energy_ratio()
	var ec: Color = C_ENERGY if hud.mecha.energy >= hud.mecha.boost_energy_cost else HUD.C_WARN
	var e0: float = deg_to_rad(53.0)
	var span: float = deg_to_rad(106.0)
	HudDraw.arc(_ci, c, r, e0 - span, e0, 24, Color(ec, 0.18), 5.0 * k)
	ec = ec.lerp(Color.WHITE, clampf(hud.mecha.cancel_flash / 0.35, 0.0, 1.0))
	if hud.mecha.drained or hud.mecha.landing_lag > 0.0:
		ec = Color(HUD.C_DANGER, 0.6 + 0.4 * sin(_t * 12.0))
	if en > 0.01:
		HudDraw.arc(_ci, c, r, e0 - span * en, e0, 24, ec, 5.0 * k)
	# Una marca por dash: se ve de un vistazo cuántos quedan antes de caer pesado.
	var per: float = hud.mecha.boost_cost() / maxf(hud.mecha.max_energy, 1.0)
	for i: int in range(1, int(1.0 / maxf(per, 0.05)) + 1):
		var q := Vector2.from_angle(e0 - span * per * i)
		HudDraw.line(_ci, c + q * (r - 5.0 * k), c + q * (r + 5.0 * k), Color(0.02, 0.06, 0.11, 0.9), 2.0 * k)
	HudDraw.disc(_ci, c + Vector2.from_angle(e0 - span * en) * r, 5.0 * k, Color.WHITE)
	# Núcleo (Full Burst).
	var core: float = core_ratio()
	var full: bool = core >= 1.0
	var cc: Color = Color(1.0, 0.80, 0.32) if full else Color(0.42, 0.85, 1.0)
	if full:
		cc = cc.lerp(Color.WHITE, 0.5 + 0.5 * sin(_t * 9.0))
	var c0: float = deg_to_rad(242.0)
	var cs: float = deg_to_rad(56.0) / CORE_SEGS
	for i: int in CORE_SEGS:
		HudDraw.arc(_ci, c, r, c0 + cs * (i + 0.12), c0 + cs * (i + 0.80), 3, cc if float(i + 1) / CORE_SEGS <= core + 0.001 else Color(cc, 0.16), 7.0 * k)
	if full or not small:
		var burst_key: String = hud.action_key(InputSetup.BURST)
		_mid(c + Vector2(0, -118) * k, "FULL BURST" + ("" if small else " · " + burst_key) if full else "NÚCLEO %d%%" % int(core * 100.0), roundi(15 * k), cc)
	_draw_chain(c, k)
	# Escudo: arco inferior con su integridad; el filo dorado es lo absorbido.
	var l: Loadout = hud.mecha.loadout
	if l.blade_active():
		var s0: float = deg_to_rad(118.0)
		var ss: float = deg_to_rad(56.0)
		var sc: Color = Color(0.55, 1.0, 0.85) if not l.raised else Color.WHITE
		if l.is_broken():
			sc = Color(HUD.C_DANGER, 0.5 + 0.5 * sin(_t * 8.0))
		elif l.shield < 0.35:
			sc = HUD.C_WARN
		HudDraw.arc(_ci, c, r, s0 - ss, s0, 20, Color(sc, 0.18), 8.0 * k)
		var f: float = 1.0 - l.broken_t / Loadout.BROKEN_S if l.is_broken() else l.shield
		if f > 0.01:
			HudDraw.arc(_ci, c, r, s0 - ss * f, s0, 20, sc, 8.0 * k)
		if l.charge > 0.01:
			HudDraw.arc(_ci, c, r - 9.0 * k, s0 - ss * l.charge, s0, 20, Color(1.0, 0.78, 0.3), 4.0 * k)
	# Esquinas de la mira.
	var b: float = 24.0 * k
	for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var p: Vector2 = c + q * b
		HudDraw.line(_ci, p, p - Vector2(q.x * 9.0 * k, 0), Color(0.42, 0.85, 1.0, 0.8), 2.0)
		HudDraw.line(_ci, p, p - Vector2(0, q.y * 9.0 * k), Color(0.42, 0.85, 1.0, 0.8), 2.0)
	# Número de blindaje.
	var num: String = str(int(ceil(hud.mecha.health)))
	text(c + Vector2(-192, 92) * k, num, roundi(30 * k), Color.WHITE if not low else HUD.C_DANGER, HORIZONTAL_ALIGNMENT_RIGHT, 112.0 * k)
	if hud.weapons != null and hud.weapons.dual_firing:
		_mid(c + Vector2(0, 62) * k, "FUEGO DOBLE", roundi(14 * k), Color(1.0, 0.72, 0.25))
	if small:
		_draw_skill(c + Vector2(0, 128) * k, k)
		return
	text(c + Vector2(-192, 110) * k, "BLINDAJE", roundi(13 * k), Color(0.42, 0.85, 1.0), HORIZONTAL_ALIGNMENT_RIGHT, 112.0 * k)
	text(c + Vector2(82, 92) * k, "%d%%" % int(en * 100.0), roundi(24 * k), Color.WHITE)
	text(c + Vector2(82, 110) * k, "ENERGÍA", roundi(13 * k), ec)
	_draw_ability(c + Vector2(0, 128) * k, k)
	_draw_salvo(c + Vector2(0, 186) * k, k)

## E16 · Cadena aérea: eslabones, tiempo que queda y multiplicador del cierre.
func _draw_chain(c: Vector2, k: float) -> void:
	var a: AirChain = hud.mecha.air_chain
	if a == null or not a.showing():
		return
	var n: int = a.count()
	var closed: bool = a.links.size() > 0 and a.links[-1] == &"fall"
	var col: Color = Color(1.0, 0.80, 0.32) if n >= AirChain.FINISH_MIN - 1 else Color(0.42, 0.85, 1.0)
	if closed:
		col = Color(1.0, 0.52, 0.22)
	var y: float = -150.0
	var pw: float = maxf(text_w(a.text(), roundi(14 * k)), 170.0 * k) + 28.0 * k
	plate(self, Rect2(c.x - pw * 0.5, c.y + (y - 42.0) * k, pw, 56.0 * k), 8.0 * k, C_BG, Color(col, 0.7))
	_mid(c + Vector2(0, y - 20.0) * k, "COMBO AÉREO ×%d" % n if not closed else "¡CAÍDA! ×%d" % n, roundi(21 * k), col)
	_mid(c + Vector2(0, y) * k, a.text(), roundi(14 * k), Color(1, 1, 1, 0.9))
	if not closed:
		var w: float = 90.0 * k
		HudDraw.line(_ci, c + Vector2(-w * 0.5, (y + 7.0) * k), c + Vector2(-w * 0.5 + w * a.time_left(), (y + 7.0) * k), col, 3.0 * k)

func _mid(pos: Vector2, s: String, fs: int, col: Color) -> void:
	text(pos - Vector2(text_w(s, fs) * 0.5, 0), s, fs, col)

## Hexágono de la habilidad de la forma actual: se llena con la recarga.
func _draw_ability(c: Vector2, k: float) -> void:
	var a: Dictionary = hud.ability_state()
	if a.name == "":
		return
	var ready: bool = a.ratio >= 1.0 and a.enough
	var col: Color = Color(1.0, 0.72, 0.25) if ready else (HUD.C_WARN if a.ratio >= 1.0 else Color(0.5, 0.72, 0.85))
	var hex := PackedVector2Array()
	for i: int in 7:
		hex.append(c + Vector2.from_angle(PI / 6.0 + TAU * i / 6.0) * 27.0 * k)
	_draw_skill(c, k)
	HudDraw.poly(_ci, hex.slice(0, 6), Color(0.02, 0.06, 0.11, 0.6))
	HudDraw.path(_ci, hex, Color(col, 0.9 if ready else 0.45), 2.5 * k)
	HudDraw.arc(_ci, c, 19.0 * k, -PI * 0.5, -PI * 0.5 + TAU * clampf(a.ratio, 0.0, 1.0), 24, col, 3.0 * k)
	var key: String = hud.action_key(InputSetup.SPECIAL)
	var fs: int = roundi((17 if key.length() < 3 else 12) * k)
	_mid(c + Vector2(0, fs * 0.36), key, fs, Color.WHITE if ready else col)
	_mid(c + Vector2(0, 50) * k, String(a.name).to_upper(), roundi(14 * k), col)

## Carga de la habilidad: tres tramos alrededor del hexágono, se llenan al encadenar golpes distintos.
func _draw_skill(c: Vector2, k: float) -> void:
	if hud.melee == null or hud.mecha.mode == MechaController.Mode.JET:
		return
	var v: float = hud.melee.skill_charge
	if v <= 0.01:
		return
	var full: bool = v >= MeleeSystem.SKILL_MAX - 0.01
	var step: float = TAU / 3.0
	for i: int in 3:
		var f: float = clampf(v - float(i), 0.0, 1.0)
		var a: float = -PI * 0.5 + step * i + 0.12
		var span: float = step - 0.24
		HudDraw.arc(_ci, c, 36.0 * k, a, a + span, 12, Color(1.0, 0.72, 0.25, 0.18), 5.0 * k)
		if f > 0.02:
			var col: Color = Color(1.0, 0.72, 0.25) if f >= 1.0 else Color(1.0, 0.72, 0.25, 0.65)
			if full:
				col = col.lerp(Color.WHITE, 0.4 + 0.4 * sin(_t * 9.0))
			HudDraw.arc(_ci, c, 36.0 * k, a, a + span * f, 12, col, 5.0 * k)

## Salva de misiles: una flecha por misil, se rearman con la recarga.
func _draw_salvo(c: Vector2, k: float) -> void:
	var w: WeaponSystem = hud.weapons
	if w == null:
		return
	var purge: bool = w.can_purge()
	var on: int = MISSILES if purge else int(w.salvo_ready_ratio() * MISSILES + 0.001)
	for i: int in MISSILES:
		var x: float = c.x + (i - (MISSILES - 1) * 0.5) * 15.0 * k
		var col: Color = Color(0.42, 0.85, 1.0) if i < on else Color(0.42, 0.85, 1.0, 0.2)
		if purge:
			col = Color(1.0, 0.55, 0.2, 0.6 + 0.4 * sin(_t * 9.0))
		elif w.overheated:
			col = Color(HUD.C_DANGER, 0.4)
		elif w.is_marking():   # fijación múltiple: flecha roja = misil con blanco
			col = HUD.C_DANGER if i < w.marks.size() else Color(1.0, 1.0, 1.0, 0.3)
		HudDraw.path(_ci, PackedVector2Array([Vector2(x - 5.0 * k, c.y + 4.0 * k), Vector2(x, c.y - 4.0 * k), Vector2(x + 5.0 * k, c.y + 4.0 * k)]), col, 2.5 * k)

# =====================================================================
# Radar
# =====================================================================
class Radar extends Control:
	var visor: VisorHUD
	@onready var _ci: RID = get_canvas_item()
	var _acc: float = 0.0
	## Puntos dibujados en el último refresco: {enemies, boss, allies, loot} (pruebas).
	var counts: Dictionary = {}

	func _init() -> void:
		name = "Radar"
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func radius() -> float:
		return (74.0 if visor.touch() else (80.0 if visor.hud.in_cockpit() else 96.0)) * visor._k

	func place() -> void:
		var r: float = radius()
		size = Vector2(r, r) * 2.0
		position = Vector2(visor.size.x - r * 2.0 - 22.0 * visor._k, 20.0 * visor._k)
		# En la cabina el radar va en el tablero (en celular ese sitio es de los pulgares).
		if visor.hud.in_cockpit() and not visor.touch():
			position = Vector2(visor.size.x * 0.5 - r, visor.size.y - r * 2.0 - 4.0 * visor._k)

	func _process(delta: float) -> void:
		_acc += delta / maxf(Engine.time_scale, 0.001)
		if _acc >= 0.05:
			_acc = 0.0
			queue_redraw()

	## Mundo → radar: arriba es hacia donde mira la cámara. Fuera de alcance queda en el borde.
	static func project(from: Vector3, to: Vector3, yaw: float, range_m: float) -> Vector2:
		var d := Vector2(to.x - from.x, to.z - from.z).rotated(yaw) / range_m
		return d.limit_length(1.0)

	func _draw() -> void:
		counts = {"enemies": 0, "boss": 0, "allies": 0, "loot": 0}
		var hud: HUD = visor.hud
		if hud == null or hud.mecha == null or hud.is_picker_open():
			return
		var r: float = radius()
		var c := Vector2(r, r)
		var line := Color(VisorHUD.C_LINE, 0.75)
		HudDraw.disc(_ci, c, r, Color(0.02, 0.09, 0.15, 0.62), 32)
		var rig: CameraRig = hud.mecha.camera_rig
		# Campo de visión y barrido.
		var half: float = deg_to_rad(rig.camera.fov * 0.5 * 1.3)
		var cone := PackedVector2Array([c])
		for i: int in 9:
			cone.append(c + Vector2.from_angle(-PI * 0.5 - half + half * 2.0 * i / 8.0) * r)
		HudDraw.poly(_ci, cone, Color(0.35, 0.8, 1.0, 0.10))
		var sweep: float = fmod(visor._t * 1.9, TAU)
		for i: int in 5:
			HudDraw.line(_ci, c, c + Vector2.from_angle(sweep - 0.09 * i) * r, Color(0.4, 0.9, 1.0, 0.30 - 0.055 * i), 2.0)
		for f: float in [0.33, 0.66]:
			HudDraw.arc(_ci, c, r * f, 0.0, TAU, 32, Color(line, 0.28), 1.0)
		HudDraw.line(_ci, c - Vector2(r, 0), c + Vector2(r, 0), Color(line, 0.2), 1.0)
		HudDraw.line(_ci, c - Vector2(0, r), c + Vector2(0, r), Color(line, 0.2), 1.0)
		HudDraw.arc(_ci, c, r, 0.0, TAU, 48, line, 2.0)
		var me: Vector3 = hud.mecha.global_position
		var s: float = maxf(visor._k, 0.8)
		var rr: float = r * 0.95
		for n: Node in get_tree().get_nodes_in_group(&"pickups"):
			var p := n as Node3D
			if p == null or int(p.get("kind")) == PartPickup.Kind.SHARD:
				continue
			if me.distance_to(p.global_position) <= VisorHUD.RADAR_RANGE:
				counts.loot += 1
				var q: Vector2 = c + project(me, p.global_position, rig.yaw, VisorHUD.RADAR_RANGE) * rr
				HudDraw.rect(_ci, Rect2(q - Vector2(2.5, 2.5) * s, Vector2(5, 5) * s), Color(1.0, 0.72, 0.2))
		for n: Node in get_tree().get_nodes_in_group(&"allies") + get_tree().get_nodes_in_group(&"player"):
			var a := n as MechaController
			if a == null or a == hud.mecha or not a.alive:
				continue
			counts.allies += 1
			HudDraw.disc(_ci, c + project(me, a.global_position, rig.yaw, VisorHUD.RADAR_RANGE) * rr, 3.8 * s, Color(0.45, 1.0, 0.65))
		var locked: Node3D = hud.weapons.target if hud.weapons != null and is_instance_valid(hud.weapons.target) else null
		for e: Node3D in EnemyRegistry.all(get_tree()):
			if not is_instance_valid(e) or e is BossPart:
				continue
			var boss: bool = e is BossZombie
			var v: Vector2 = project(me, e.global_position, rig.yaw, VisorHUD.RADAR_RANGE)
			var far: bool = v.length() > 0.98
			var q: Vector2 = c + v * rr
			var col := Color(1.0, 0.28, 0.30, 0.5 if far else 1.0)
			var flying: bool = e is Zombie and ((e as Zombie).data.role == ZombieData.Role.SPITTER or (e as Zombie).data.role == ZombieData.Role.DRONE)
			counts["boss" if boss else "enemies"] += 1
			if boss:
				HudDraw.disc(_ci, q, 7.0 * s, col)
				HudDraw.arc(_ci, q, (10.0 + 2.0 * sin(visor._t * 6.0)) * s, 0.0, TAU, 16, Color(col, 0.8), 2.0)
			elif flying:   # los que disparan se distinguen: rombo naranja
				var u: float = 4.6 * s
				HudDraw.poly(_ci, PackedVector2Array([q + Vector2(0, -u), q + Vector2(u, 0), q + Vector2(0, u), q + Vector2(-u, 0)]), Color(1.0, 0.55, 0.15, col.a))
			else:
				HudDraw.disc(_ci, q, (2.6 if far else 3.4) * s, col)
			if e is MissionTarget:   # objetivo: cuadro naranja
				HudDraw.frame(_ci, Rect2(q - Vector2(6, 6) * s, Vector2(12, 12) * s), Color(1.0, 0.72, 0.2), 2.5)
			if e == locked:
				HudDraw.arc(_ci, q, 7.5 * s, 0.0, TAU, 12, Color(1, 1, 1, 0.9), 1.5)
		if hud.mission != null and is_instance_valid(hud.mission.reactor):
			var g: Vector2 = c + project(me, hud.mission.reactor.global_position, rig.yaw, VisorHUD.RADAR_RANGE) * rr
			HudDraw.disc(_ci, g, 6.0 * s, Color(0.4, 0.95, 1.0))
			HudDraw.arc(_ci, g, 9.0 * s, 0.0, TAU, 16, Color(0.4, 0.95, 1.0, 0.7), 2.0)
		if hud.mission != null and hud.mission.kind == "sweep" and hud.mission.state == "travel":   # próximo sector
			var g2: Vector2 = c + project(me, hud.mission.sector()[1], rig.yaw, VisorHUD.RADAR_RANGE) * rr
			HudDraw.arc(_ci, g2, 8.0 * s, 0.0, TAU, 16, Color(0.4, 0.95, 1.0), 2.5)
		var t: float = 7.0 * s
		var turn: float = -angle_difference(rig.yaw, hud.mecha.facing_yaw)
		var tri := PackedVector2Array([Vector2(0, -t), Vector2(t * 0.65, t * 0.75), Vector2(0, t * 0.35), Vector2(-t * 0.65, t * 0.75)])
		for i: int in tri.size():
			tri[i] = c + tri[i].rotated(turn)
		HudDraw.shape(_ci, &"flecha", tri, Color(0.6, 0.93, 1.0))
