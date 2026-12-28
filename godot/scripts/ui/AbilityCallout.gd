class_name AbilityCallout
extends Control
## E11 · Señal de habilidad: al usar una sale su nombre con el color del robot, una onda y un
## tono propios, y debajo se suma en vivo el daño que está haciendo. Se queda un momento con el
## total. La suma cuenta TODO el daño del jugador mientras la habilidad está activa.

## Cuánto se sigue sumando daño y cuánto dura el rótulo tras el último impacto (s).
const HOLD: float = 1.3
## [tono del golpe grave, radio de la onda (m), segundos que dura la habilidad]
const SIGN: Dictionary = {
	&"m_drill": [1.25, 7.0, 0.7], &"m_static": [1.6, 14.0, 0.5], &"m_wave": [0.95, 9.0, 1.2], &"m_overload": [0.6, 16.0, 1.4],
	&"m_eruption": [0.75, 11.0, 0.9], &"m_inferno": [0.9, 8.0, 1.6], &"m_berserk": [0.7, 10.0, 1.0],
	&"v_rail": [0.85, 6.0, 0.4], &"v_dash": [1.7, 7.0, 0.6], &"v_spin": [0.8, 12.0, 0.9], &"v_storm": [0.55, 13.0, 2.0],
	&"v_meteor": [0.65, 9.0, 0.8], &"v_dive": [1.35, 6.0, 1.2],
	&"salvo": [1.1, 0.0, 2.2], &"purge": [0.7, 0.0, 0.3], &"burst": [0.5, 18.0, 2.6],
}
const MELEE_ID: Dictionary = {
	MeleeData.Special.DRILL_DASH: &"m_drill", MeleeData.Special.STATIC_BURST: &"m_static", MeleeData.Special.SLASH_WAVE: &"m_wave",
	MeleeData.Special.OVERLOAD_SPIN: &"m_overload", MeleeData.Special.ERUPTION: &"m_eruption",
	MeleeData.Special.INFERNO_DASH: &"m_inferno", MeleeData.Special.BERSERKER: &"m_berserk",
}
const VEHICLE_ID: Dictionary = {
	ChassisData.VehicleSpecial.RAIL_CANNON: &"v_rail", ChassisData.VehicleSpecial.LIGHTNING_DASH: &"v_dash",
	ChassisData.VehicleSpecial.DRIFT_SPIN: &"v_spin", ChassisData.VehicleSpecial.STORM_CANNON: &"v_storm",
	ChassisData.VehicleSpecial.METEOR_STRIKE: &"v_meteor", ChassisData.VehicleSpecial.SHURIKEN_DIVE: &"v_dive",
}

var hud: HUD
var title: String = ""
var damage: float = 0.0
var hits: int = 0
var _until: float = -1.0
var _t: float = 0.0
var _pop: float = 0.0
var _col: Color = Color.WHITE

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

func bind(m: MechaController, melee: MeleeSystem, w: WeaponSystem) -> void:
	if melee != null:
		melee.attack_started.connect(func(label: String) -> void:
			if label == "special" and melee.data != null:
				show_ability(melee.data.special_name + (" · CARGA %d" % melee.spent_level if melee.spent_level > 0 else ""), MELEE_ID.get(melee.data.special, &"m_drill")))
	var ab := m.get_node_or_null("VehicleAbility") as VehicleAbility
	if ab != null:
		ab.used.connect(func(k: ChassisData.VehicleSpecial) -> void: show_ability(ab.display_name(), VEHICLE_ID.get(k, &"v_rail")))
	if w != null:
		w.salvo_fired.connect(func(_n: int) -> void: show_ability(w.salvo_name(), &"salvo"))
		w.purged.connect(func(_h: float, _n: int) -> void: show_ability("Purga térmica", &"purge", true))
	m.state_changed.connect(func(s: StringName) -> void:
		if s == &"FullBurst":
			show_ability("Full Burst", &"burst"))
	GameFeelManager.impact_registered.connect(_on_impact)

## keep = la señal llega después de los impactos: conserva lo ya sumado en este instante.
func show_ability(name_: String, id: StringName, keep: bool = false) -> void:
	var m: MechaController = hud.mecha
	var s: Array = SIGN.get(id, [1.0, 8.0, 0.8])
	title = name_.to_upper()
	if not keep:
		damage = 0.0
		hits = 0
	_t = 0.0
	_until = float(s[2]) + HOLD
	_pop = 1.0
	_col = m.chassis.color_glow if m.chassis != null else HUD.C_HUD
	m.play_sfx(&"SFX_Landing", 0.02, -3.0, float(s[0]))
	if float(s[1]) > 0.0:
		FX.shockwave(m.global_position + Vector3.UP * 0.6, float(s[1]), _col)
		if m.is_on_floor():
			FX.ground_crack(m.global_position, minf(float(s[1]) * 0.45, 5.0))
	queue_redraw()

func _on_impact(_p: Vector3, amount: float, _heavy: bool, on_player: bool) -> void:
	if on_player or not is_showing():
		return
	damage += amount
	hits += 1
	_pop = maxf(_pop, 0.35)
	_until = maxf(_until, _t + 0.7)

func is_showing() -> bool:
	return _until > 0.0 and _t < _until

static func thousands(v: float) -> String:
	var s: String = str(int(round(v)))
	var out: String = ""
	while s.length() > 3:
		out = " " + s.right(3) + out
		s = s.left(s.length() - 3)
	return s + out

func _process(delta: float) -> void:
	if not is_showing():
		if _until > 0.0:
			_until = -1.0
			queue_redraw()
		return
	var dt: float = minf(delta / maxf(Engine.time_scale, 0.001), 0.1)
	_t += dt
	_pop = move_toward(_pop, 0.0, dt * 4.0)
	queue_redraw()

func _draw() -> void:
	if not is_showing() or hud == null or hud.is_picker_open():
		return
	var v: VisorHUD = hud.visor
	var k: float = clampf(size.y / 1080.0, 0.55, 1.4) * (1.15 if v.touch() else 1.0)
	var a: float = clampf((_until - _t) / 0.35, 0.0, 1.0) * clampf(_t / 0.06, 0.0, 1.0)
	# Con el panel del tutorial a la vista, el rótulo baja para no taparlo.
	var c := Vector2(size.x * 0.5, size.y * (0.325 if hud.coach != null and hud.coach.visible else 0.185))
	var fs: int = roundi((34.0 + 12.0 * _pop) * k)
	var w: float = v.text_w(title, fs)
	var ink: Color = Color(_col.lerp(Color.WHITE, 0.35 + 0.65 * _pop), a)
	# Filos a los lados: se abren al dispararse.
	var open: float = (1.0 - _pop * 0.6) * 90.0 * k
	for sd: float in [-1.0, 1.0]:
		var x: float = c.x + sd * (w * 0.5 + 16.0 * k)
		draw_line(Vector2(x, c.y - 10.0 * k), Vector2(x + sd * open, c.y - 10.0 * k), Color(_col, 0.8 * a), 3.0 * k)
	v.font_draw(self, c + Vector2(-w * 0.5, 0.0), title, fs, ink)
	if hits > 0:
		var line: String = "%s DE DAÑO · %d IMPACTO%s" % [thousands(damage), hits, "" if hits == 1 else "S"]
		var f2: int = roundi(20.0 * k)
		v.font_draw(self, c + Vector2(-v.text_w(line, f2) * 0.5, 28.0 * k), line, f2, Color(1.0, 0.80, 0.40, a))
