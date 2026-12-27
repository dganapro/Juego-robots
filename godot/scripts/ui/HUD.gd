class_name HUD
extends CanvasLayer
## HUD de cabina construido por código. v2: hangar (elegir chasis), cartas de
## mejora entre oleadas, panel de horda, espada/especial y marcadores de golpe.
## Escucha señales del mecha, WeaponSystem, MeleeSystem, WaveDirector y
## GameFeelManager. Un HUD por jugador: en cooperativo cada uno se asocia a su
## mecha con player_index (y a su SubViewport en pantalla dividida).
## F1 combos y comandos (PauseMenu) · F3 depuración · H hangar (entre oleadas) · 1-4 elegir.
## v3.2 · jerarquía limpia (nada tapa el centro de la acción):
##   arriba-izq. forma/estado · arriba-der. horda · abajo-izq. AP/EN/BURST ·
##   abajo-der. ARSENAL (ráfaga, cañón y habilidad R de la forma actual, con barras) ·
##   derecha-centro combo + cadena BREAK ×N · izquierda-centro botín (máx. 3 avisos) ·
##   derecha, bajo la horda: panel de comandos de la forma actual (CommandPanel; en celular no) ·
##   abajo-centro UNA línea de ayuda si el panel no cabe (pantalla dividida).

const C_HUD := Color(0.50, 0.91, 1.0)
const C_HUD_DIM := Color(0.50, 0.91, 1.0, 0.35)
## Texto secundario legible sobre cielo claro y sobre asfalto.
const C_SOFT := Color(0.78, 0.94, 1.0, 0.92)
const STATE_NAMES: Dictionary = {
	&"Idle": "EN ESPERA", &"Walk": "EN MARCHA", &"Airborne": "EN EL AIRE", &"QuickBoost": "IMPULSO",
	&"Transform": "TRANSFORMANDO", &"FlightMode": "VUELO", &"Stagger": "ATURDIDO", &"MeleeAttack": "ESPADA",
	&"FullBurst": "FULL BURST", &"VehicleMode": "VEHÍCULO",
}
const C_WARN := Color(1.0, 0.62, 0.24)
const C_DANGER := Color(1.0, 0.30, 0.24)
const C_OK := Color(0.45, 1.0, 0.6)
const C_BG := Color(0.02, 0.06, 0.09, 0.62)
const CATEGORY_COLORS: Array[Color] = [Color(0.55, 0.75, 1.0), Color(1.0, 0.65, 0.3), Color(1.0, 0.85, 0.35), Color(0.5, 1.0, 0.75)]
const CATEGORY_NAMES: Array[String] = ["CHASIS", "PROPULSORES", "ARMAS", "ESPADA"]

@export var player_index: int = 0

var mecha: MechaController
var weapons: WeaponSystem
var melee: MeleeSystem
var director: WaveDirector

var _root: Control
var _overlay: HudOverlay
var _hp_bar: HudBar
var _hp_label: Label
var _en_bar: HudBar
var _mode_label: Label
var _state_label: Label
var _speed_label: Label
var _heat_label: Label
var _cannon_label: Label
var _special_label: Label
var _arms_panel: Panel
var _wave_label: Label
var _horde_label: Label
var _score_label: Label
var _warning: Label
var _center_msg: Label
var _banner: Label
var _debug: Label
var _damage_flash: ColorRect
var _numbers: Array[Dictionary] = []
var _num_pool: Array[Label] = []       # pool de rótulos de daño (antes: Label nuevo por golpe)
var _burst_bar: HudBar
var _burst_label: Label
var _combo_label: Label
var _combo_sub: Label
var _combo_hits: int = 0
var _combo_t: float = 0.0
var _break_label: Label
var _break_t: float = 0.0
var _break_bonus: Label
var _feed: Array[Dictionary] = []      # avisos de botín: {panel, title, desc, t}
var _hint_panel: Panel
var _hint: Label
var _hint_t: float = 0.0
## Comandos de la forma actual, siempre a la vista (Ajustes → Controles los apaga).
var command_panel: CommandPanel
var _heat_bar: HudBar
var _cannon_bar: HudBar
var _special_bar: HudBar
# Etapa 4 · peso y carga
var callout: AbilityCallout
var _mass_label: Label
var _mass_bar: HudBar
var _enl_label: Label
var _enl_bar: HudBar
var load_state: Dictionary = {}
# Etapa 3 · salva aérea / purga
var _salvo_key: Label
var _salvo_label: Label
var _salvo_bar: HudBar
var _special_key: Label
var _fire_key: Label
var _cannon_key: Label
var _last_special_text: String = ""
var _last_input_pad: bool = false
## Etapa 4.5: último dispositivo usado (mando vs teclado/táctil) y estilo de glifos.
var _pad_active: bool = false
var _pad_style: int = -1
var _hint_rich: RichTextLabel
var _last_form: int = -1
var _break_floats: int = 0
var _charge_ratio: float = -1.0
var _charge_level: int = 0
var build: BuildManager

const MAX_NUMBERS: int = 40
const FEED_SIZE: int = 3
const FEED_TIME: float = 4.0
const HINT_TIME: float = 7.0
const C_BREAK := Color(1.0, 0.58, 0.18)
const COMBO_RESET: float = 2.5
const LABEL_NAMES: Dictionary = {"combo": "", "launcher": "LANZADOR", "finisher": "REMATE", "aerial": "AÉREO",
	"plunge": "PICADO", "charged": "CARGADO", "heavy": "PESADO", "special": "ESPECIAL", "shot": "A QUEMARROPA"}
var _time: float = 0.0
var _banner_t: float = 0.0

var _picker: Control
var _picker_title: Label
var _picker_timer: Label
var _picker_cards: HBoxContainer
var _picker_mode: String = ""      # "", "hangar", "upgrade"
var _picker_items: Array = []
var _zone_hud: ZoneHUD
## Visor: formas, oleada y puntaje, radar y mira.
var visor: VisorHUD
var _visor_filter: ColorRect
var _boss_bar: BossBar
var _chassis_list: Array[ChassisData] = []
var _first_hangar_done: bool = false
## Etapa 4.6: hangar estilo GB4 (modelo 3D, ficha y carga).
var hangar_screen: HangarScreen
var _resume_run: Dictionary = {}
var _cards_token: int = 0
var squad: SquadController
## Tutorial del nivel 1 y pantalla de victoria.
var coach: TutorialCoach
var result: LevelResult
var endurance_result: EnduranceResult
var leaderboard: Leaderboard
var telemetry: Telemetry
## Misiones, radio, cine del Coloso y música: solo en la partida de verdad (_is_real_match).
var mission: MissionDirector
var mission_hud: MissionHUD
var cinema: BossCinema
var music: MusicDirector
var _run_xp: int = 0
var _run_unlocked: PackedStringArray = []
var _xp_kills: int = 0
var _touch_layout_on: bool = false

func _ready() -> void:
	layer = 10
	# En web (Compatibility/WebGL2) cada luz dinámica cuesta una pasada por objeto: sin destellos.
	if OS.has_feature("web"):
		FX.lights_enabled = false
	for f: String in ResourceLoader.list_directory("res://data/chassis/"):
		if f.ends_with(".tres") or f.ends_with(".res"):
			var c := load("res://data/chassis/" + f) as ChassisData
			if c != null:
				_chassis_list.append(c)
				if _is_real_match():
					PilotProfile.apply_paint(c)
	_chassis_list.sort_custom(func(a: ChassisData, b: ChassisData) -> bool: return int(a.style) < int(b.style))
	_build()
	_boss_bar = BossBar.new()
	_boss_bar.name = "BossBar"
	_root.add_child(_boss_bar)
	coach = TutorialCoach.new()
	coach.name = "TutorialCoach"
	_root.add_child(coach)
	result = LevelResult.new()
	result.name = "LevelResult"
	_root.add_child(result)
	result.continue_pressed.connect(_continue_survival)
	result.repeat_pressed.connect(_repeat_level)
	leaderboard = Leaderboard.new()
	leaderboard.name = "Leaderboard"
	add_child(leaderboard)
	endurance_result = EnduranceResult.new()
	endurance_result.name = "EnduranceResult"
	endurance_result.board_source = leaderboard
	_root.add_child(endurance_result)
	endurance_result.again_pressed.connect(_endurance_again)
	endurance_result.hangar_pressed.connect(func() -> void: Settings.restart_scene())
	hangar_screen = HangarScreen.new()
	hangar_screen.name = "HangarScreen"
	hangar_screen.hud = self
	add_child(hangar_screen)
	hangar_screen.chassis_chosen.connect(_on_hangar_chosen)
	hangar_screen.closed.connect(_on_hangar_closed)
	hangar_screen.continue_chosen.connect(func(r: Dictionary) -> void: _resume_run = r)
	Input.joy_connection_changed.connect(_on_joy_connection)
	_bind.call_deferred()

# =====================================================================
# Construcción
# =====================================================================
func _build() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_root)

	_damage_flash = ColorRect.new()
	_damage_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_damage_flash.color = Color(C_DANGER, 0.0)
	_damage_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_damage_flash)

	_visor_filter = ColorRect.new()
	_visor_filter.name = "VisorFilter"
	_visor_filter.set_anchors_preset(Control.PRESET_FULL_RECT)
	_visor_filter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fm := ShaderMaterial.new()
	fm.shader = load("res://art/ui/visor_filter.gdshader")
	_visor_filter.material = fm
	_root.add_child(_visor_filter)
	_sync_visor_filter()
	Settings.changed.connect(_sync_visor_filter)

	_overlay = HudOverlay.new()
	_overlay.hud = self
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_overlay)

	visor = VisorHUD.new()
	visor.hud = self
	_root.add_child(visor)

	# Estos dos paneles los dibuja el visor; sus textos siguen aquí como fuente única.
	var top := _panel(_root, Vector2(24, 24), Vector2(330, 92))
	_mode_label = _label(top, "GV-3 · ROBOT", 24, C_HUD, Vector2(14, 6))
	_state_label = _label(top, "EN ESPERA", 15, C_SOFT, Vector2(16, 40))
	_speed_label = _label(top, "0 km/h", 15, C_HUD, Vector2(16, 62))
	top.visible = false

	_zone_hud = ZoneHUD.new()
	_zone_hud.position = Vector2(24, 164)
	_root.add_child(_zone_hud)

	var horde := _panel(_root, Vector2(-304, 24), Vector2(280, 92), false, true)
	_wave_label = _label(horde, "HANGAR", 24, C_HUD, Vector2(14, 6))
	_horde_label = _label(horde, "", 15, C_HUD, Vector2(16, 40))
	_score_label = _label(horde, "", 14, C_SOFT, Vector2(16, 62))
	horde.visible = false

	var vitals := _panel(_root, Vector2(24, -186), Vector2(420, VITALS_H), true)
	_label(vitals, "AP", 16, C_HUD, Vector2(14, 12))
	_hp_bar = _bar(vitals, Vector2(52, 14), Vector2(270, 18), C_HUD)
	_hp_label = _label(vitals, "1200", 22, C_HUD, Vector2(334, 6))
	_label(vitals, "EN", 16, C_HUD, Vector2(14, 56))
	_en_bar = _bar(vitals, Vector2(52, 58), Vector2(350, 14), C_WARN)
	_burst_label = _label(vitals, "BURST", 14, Color(1.0, 0.82, 0.35), Vector2(14, 90))
	_burst_bar = _bar(vitals, Vector2(136, 94), Vector2(266, 10), Color(1.0, 0.82, 0.35))
	_burst_bar.value = 0.0
	# Etapa 4 · peso y carga EN (marca blanca = 100 % del límite)
	_mass_label = _label(vitals, "PESO", 13, C_HUD, Vector2(14, 116))
	_mass_bar = _bar(vitals, Vector2(14, 140), Vector2(186, 6), C_HUD)
	_mass_bar.marker = 1.0 / LOAD_BAR_MAX
	_enl_label = _label(vitals, "CARGA EN", 13, C_HUD, Vector2(216, 116))
	_enl_bar = _bar(vitals, Vector2(216, 140), Vector2(186, 6), C_HUD)
	_enl_bar.marker = 1.0 / LOAD_BAR_MAX

	# Contador de combo estilo GB4 (derecha, centro)
	_combo_label = _label(_root, "", 44, Color(1.0, 0.86, 0.45), Vector2.ZERO)
	_combo_label.anchor_left = 1.0
	_combo_label.anchor_right = 1.0
	_combo_label.anchor_top = 0.42
	_combo_label.anchor_bottom = 0.42
	_combo_label.offset_left = -300.0
	_combo_label.offset_right = -36.0
	_combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_combo_label.add_theme_constant_override(&"outline_size", 8)
	_combo_sub = _label(_root, "", 18, C_HUD, Vector2.ZERO)
	_combo_sub.anchor_left = 1.0
	_combo_sub.anchor_right = 1.0
	_combo_sub.anchor_top = 0.42
	_combo_sub.anchor_bottom = 0.42
	_combo_sub.offset_left = -300.0
	_combo_sub.offset_right = -38.0
	_combo_sub.offset_top = 54.0
	_combo_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_combo_sub.add_theme_constant_override(&"outline_size", 5)
	# Cadena de ruptura bajo el combo (antes: rótulo gigante + cartel en el centro).
	_break_label = _label(_root, "", 26, C_BREAK, Vector2.ZERO)
	_break_label.anchor_left = 1.0
	_break_label.anchor_right = 1.0
	_break_label.anchor_top = 0.42
	_break_label.anchor_bottom = 0.42
	_break_label.offset_left = -300.0
	_break_label.offset_right = -38.0
	_break_label.offset_top = 82.0
	_break_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_break_label.add_theme_constant_override(&"outline_size", 7)
	# Lo que gana la cadena, en pequeño bajo el contador (impacto legible del bucle Break).
	_break_bonus = _label(_root, "", 17, Color(1.0, 0.85, 0.55), Vector2.ZERO)
	_break_bonus.anchor_left = 1.0
	_break_bonus.anchor_right = 1.0
	_break_bonus.anchor_top = 0.42
	_break_bonus.anchor_bottom = 0.42
	_break_bonus.offset_left = -300.0
	_break_bonus.offset_right = -38.0
	_break_bonus.offset_top = 118.0
	_break_bonus.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_break_bonus.add_theme_constant_override(&"outline_size", 5)
	# Botín: hasta 3 avisos apilados a la izquierda, con fondo y borde de rareza.
	for i: int in FEED_SIZE:
		var fp := _panel(_root, Vector2(24, 0), Vector2(380, 54))
		fp.anchor_top = 0.36
		fp.anchor_bottom = 0.36
		fp.offset_top = i * 62.0
		fp.offset_bottom = fp.offset_top + 54.0
		(fp.get_theme_stylebox(&"panel") as StyleBoxFlat).border_width_left = 5
		fp.visible = false
		var ft := _label(fp, "", 17, C_OK, Vector2(14, 5))
		var fd := _label(fp, "", 13, Color(0.85, 0.92, 0.95), Vector2(14, 29))
		fd.clip_text = true
		fd.size = Vector2(356, 20)
		_feed.append({"panel": fp, "title": ft, "desc": fd, "t": 0.0})
	# Ayuda contextual: una sola línea discreta abajo al centro.
	_hint_panel = _panel(_root, Vector2(-430, -64), Vector2(860, 36), true)
	_hint_panel.anchor_left = 0.5
	_hint_panel.anchor_right = 0.5
	_hint = _label(_hint_panel, "", 17, C_HUD, Vector2.ZERO)
	_hint.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# Con mando PlayStation la ayuda se escribe con ✕ ○ □ △ dibujados (RichTextLabel).
	_hint_rich = RichTextLabel.new()
	_hint_rich.bbcode_enabled = false
	_hint_rich.fit_content = true
	_hint_rich.scroll_active = false
	_hint_rich.autowrap_mode = TextServer.AUTOWRAP_OFF
	_hint_rich.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_rich.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint_rich.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hint_rich.add_theme_font_size_override(&"normal_font_size", 17)
	_hint_rich.add_theme_color_override(&"default_color", C_HUD)
	_hint_rich.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_rich.visible = false
	_hint_panel.add_child(_hint_rich)
	# Pool de rótulos flotantes (daño y BREAK!)
	for i: int in MAX_NUMBERS:
		var nl := _label(_overlay, "", 18, Color.WHITE, Vector2.ZERO)
		nl.add_theme_constant_override(&"outline_size", 6)
		nl.visible = false
		_num_pool.append(nl)

	# ARSENAL: cada fila = tecla + nombre/estado + barra. Sin línea de ayuda diminuta.
	var arms := _panel(_root, Vector2(-404, -186), Vector2(380, ARMS_H), true, true)
	_arms_panel = arms
	_fire_key = _key_chip(arms, "CLIC", Vector2(12, 10))
	_heat_label = _label(arms, "RÁFAGA · TEMP 0%", 17, C_HUD, Vector2(78, 6))
	_heat_bar = _bar(arms, Vector2(80, 30), Vector2(284, 6), C_WARN)
	_heat_bar.value = 0.0
	_heat_bar.marker = 0.75  # desde aquí la tecla de salva hace la PURGA
	_cannon_key = _key_chip(arms, "CLIC D", Vector2(12, 46))
	_cannon_label = _label(arms, "CAÑÓN · LISTO", 17, C_HUD, Vector2(78, 42))
	_cannon_bar = _bar(arms, Vector2(80, 66), Vector2(284, 6), C_HUD)
	_special_key = _key_chip(arms, "R", Vector2(12, 84))
	_special_label = _label(arms, "ESPECIAL", 18, C_OK, Vector2(78, 80))
	_special_bar = _bar(arms, Vector2(80, 106), Vector2(284, 8), C_OK)
	_salvo_key = _key_chip(arms, "X", Vector2(12, 124))
	_salvo_label = _label(arms, "SALVA · LISTA", 17, C_HUD, Vector2(78, 120))
	_salvo_bar = _bar(arms, Vector2(80, 144), Vector2(284, 6), Color(1.0, 0.62, 0.25))

	_warning = _label(_root, "", 22, C_DANGER, Vector2.ZERO)
	_centered(_warning, 0.5, Rect2(-220, 204, 440, 30))   # bajo la salva: no tapa las cifras de la mira
	_center_msg = _label(_root, "", 34, C_DANGER, Vector2.ZERO)
	_centered(_center_msg, 0.5, Rect2(-400, -130, 800, 50))
	callout = AbilityCallout.new()
	callout.hud = self
	_root.add_child(callout)
	_banner = _label(_root, "", 46, C_HUD, Vector2.ZERO)
	_centered(_banner, 0.28, Rect2(-500, -30, 1000, 60))
	_banner.add_theme_constant_override(&"outline_size", 8)

	command_panel = CommandPanel.new()
	command_panel.name = "CommandPanel"
	command_panel.anchor_left = 1.0
	command_panel.anchor_right = 1.0
	command_panel.visible = false
	_root.add_child(command_panel)

	_debug = _label(_root, "", 13, C_HUD_DIM, Vector2(24, 304))
	_debug.visible = false
	_build_picker()

## Chip de tecla (fondo claro, texto oscuro): se lee de un vistazo.
func _key_chip(parent: Control, text: String, pos: Vector2) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.size = Vector2(58, 24)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override(&"font_size", 13)
	l.add_theme_color_override(&"font_color", Color(0.02, 0.06, 0.09))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(C_HUD, 0.85)
	sb.set_corner_radius_all(4)
	l.add_theme_stylebox_override(&"normal", sb)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func _build_picker() -> void:
	_picker = Control.new()
	_picker.set_anchors_preset(Control.PRESET_FULL_RECT)
	_picker.mouse_filter = Control.MOUSE_FILTER_STOP
	_picker.visible = false
	_root.add_child(_picker)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.01, 0.03, 0.05, 0.55)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picker.add_child(dim)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.offset_left = -940
	box.offset_right = 940
	box.offset_top = -270
	box.offset_bottom = 270
	box.add_theme_constant_override(&"separation", 14)
	_picker.add_child(box)
	_picker_title = _label(box, "", 34, C_HUD, Vector2.ZERO)
	_picker_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_picker_timer = _label(box, "", 16, C_HUD_DIM, Vector2.ZERO)
	_picker_timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_picker_cards = HBoxContainer.new()
	_picker_cards.alignment = BoxContainer.ALIGNMENT_CENTER
	_picker_cards.add_theme_constant_override(&"separation", 16)
	box.add_child(_picker_cards)

## Ancla un Label al centro horizontal; anchor_y 0 = arriba, 0.5 = centro.
func _centered(l: Label, anchor_y: float, rect: Rect2) -> void:
	l.anchor_left = 0.5
	l.anchor_right = 0.5
	l.anchor_top = anchor_y
	l.anchor_bottom = anchor_y
	l.offset_left = rect.position.x
	l.offset_right = rect.position.x + rect.size.x
	l.offset_top = rect.position.y
	l.offset_bottom = rect.position.y + rect.size.y
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func _panel(parent: Control, pos: Vector2, size: Vector2, bottom: bool = false, right: bool = false) -> Panel:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = C_BG
	sb.border_color = C_HUD_DIM
	sb.border_width_left = 2
	sb.corner_radius_top_right = 10
	sb.corner_radius_bottom_left = 10
	p.add_theme_stylebox_override(&"panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.anchor_left = 1.0 if right else 0.0
	p.anchor_right = p.anchor_left
	p.anchor_top = 1.0 if bottom else 0.0
	p.anchor_bottom = p.anchor_top
	p.offset_left = pos.x
	p.offset_top = pos.y
	p.offset_right = pos.x + size.x
	p.offset_bottom = pos.y + size.y
	parent.add_child(p)
	return p

func _label(parent: Control, text: String, font_size: int, color: Color, pos: Vector2) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.add_theme_font_size_override(&"font_size", font_size)
	l.add_theme_color_override(&"font_color", color)
	l.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override(&"outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

## Barra fina propia (2 rectángulos). ProgressBar imponía una altura mínima de
## ~24 px por su tema y las barras de 6–10 px del arsenal tapaban el texto.
func _bar(parent: Control, pos: Vector2, size: Vector2, color: Color) -> HudBar:
	var b := HudBar.new()
	b.position = pos
	b.size = size
	b.custom_minimum_size = size
	b.fill_color = color
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(b)
	return b

## Alto del panel de vitales (AP, EN, BURST, PESO/CARGA EN).
const VITALS_H: float = 162.0
## La barra de peso/EN llega hasta el 150 % (la marca blanca es el 100 %).
const LOAD_BAR_MAX: float = 1.5
const C_LOAD_WARN: Color = Color(1.0, 0.72, 0.25)

## Alto del panel de arsenal (4 filas: temperatura, cañón, especial, salva).
const ARMS_H: float = 162.0
## En táctil solo queda la fila de Temperatura.
const ARMS_TOUCH_H: float = 46.0

class HudBar extends Control:
	## Marca vertical en esta fracción (−1 = sin marca). Temperatura: umbral de purga.
	var marker: float = -1.0
	var fill_color: Color = Color.WHITE:
		set(v):
			if v != fill_color:
				fill_color = v
				queue_redraw()
	var value: float = 1.0:
		set(v):
			v = clampf(v, 0.0, 1.0)
			if absf(v - value) > 0.001:
				value = v
				queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(fill_color, 0.14))
		draw_rect(Rect2(Vector2.ZERO, size), Color(fill_color, 0.4), false, 1.0)
		if value > 0.0:
			draw_rect(Rect2(Vector2.ZERO, Vector2(size.x * value, size.y)), fill_color)
		if marker >= 0.0:
			draw_rect(Rect2(Vector2(size.x * marker - 1.0, -3.0), Vector2(2.0, size.y + 6.0)), Color(1.0, 1.0, 1.0, 0.85))

# =====================================================================
# Conexión con el juego
# =====================================================================
func _bind() -> void:
	for p: Node in get_tree().get_nodes_in_group(&"player"):
		if int(p.get("player_index")) == player_index:
			mecha = p as MechaController
	if mecha == null:
		push_warning("[HUD] No se encontró el mecha del jugador %d." % player_index)
		return
	weapons = mecha.get_node_or_null("WeaponSystem") as WeaponSystem
	melee = mecha.get_node_or_null("MeleeSystem") as MeleeSystem
	var scene_root: Node = get_tree().current_scene if get_tree().current_scene != null else get_parent()
	director = scene_root.find_child("WaveDirector", true, false) as WaveDirector
	if director == null and get_parent() != null:
		director = get_parent().find_child("WaveDirector", true, false) as WaveDirector
	callout.bind(mecha, melee, weapons)
	# Con el tutorial a la vista, cruceta abajo lo salta: no cambia además de equipo.
	mecha.loadout.input_blocked = func() -> bool: return is_picker_open() or (coach.active and coach.visible and uses_pad())
	mecha.health_changed.connect(_on_health_changed)
	if mecha.zones != null:
		_zone_hud.bind(mecha.zones)
	mecha.energy_changed.connect(func(c: float, m: float) -> void: _en_bar.value = c / m)
	mecha.mode_changed.connect(func(_m: MechaController.Mode) -> void: _refresh_mode())
	mecha.chassis_changed.connect(func(_d: ChassisData) -> void: _refresh_mode())
	mecha.state_changed.connect(func(s: StringName) -> void: _state_label.text = String(STATE_NAMES.get(s, String(s).to_upper())))
	mecha.died.connect(_on_mecha_died)
	mecha.respawned.connect(func() -> void: _center_msg.text = "")
	if weapons != null:
		weapons.heat_changed.connect(_on_heat_changed)
		weapons.secondary_changed.connect(_on_secondary_changed)
		weapons.salvo_blocked = is_picker_open  # con el hangar abierto, cruceta ↑ = carta 2
		weapons.purged.connect(func(_h: float, n: int) -> void:
			_float_text("PURGA", mecha.global_position + Vector3.UP * 9.0, 28, Color(1.0, 0.55, 0.2), false, 0.9)
			if n > 0:
				_show_banner("PURGA TÉRMICA · %d" % n, Color(1.0, 0.55, 0.2)))
	if melee != null:
		melee.special_changed.connect(_on_special_changed)
		melee.fusion_changed.connect(func(_on: bool) -> void:
			if weapons != null:
				_on_heat_changed(weapons.heat, weapons.overheated))
		melee.hit_landed.connect(_on_melee_hit)
		melee.charge_changed.connect(func(r: float, lvl: int) -> void:
			_charge_ratio = r if lvl >= 0 else -1.0
			_charge_level = maxi(lvl, 0))
	mecha.burst_changed.connect(_on_burst_changed)
	build = mecha.get_node_or_null("Build") as BuildManager
	if build != null:
		build.part_equipped.connect(_on_part)
		build.load_changed.connect(_on_load_changed)
		build.part_overload_salvaged.connect(_on_overload_salvaged)
		_on_load_changed(build.load_state())
	GameFeelManager.break_registered.connect(_on_break)
	GameFeelManager.impact_registered.connect(_on_impact)
	GameFeelManager.player_damaged.connect(_on_player_damaged)
	if director != null:
		director.wave_started.connect(func(w: int) -> void:
			_show_banner("OLEADA %d" % w, C_DANGER)
			if _picker_mode == "upgrade":
				_close_picker()
			if hangar_screen.is_open() and not get_tree().paused:
				hangar_screen.close(true))
		director.wave_cleared.connect(func(w: int) -> void: _show_banner("OLEADA %d SUPERADA" % w, C_OK))
		director.upgrade_offered.connect(_on_upgrade_offered)
		director.boss_spawned.connect(func(b: BossZombie) -> void:
			_show_banner("¡%s! · ROMPE SUS PARTES" % b.data.display_name.to_upper(), C_DANGER)
			if not b.part_broken.is_connected(_on_boss_part):
				b.part_broken.connect(_on_boss_part))
		director.endurance_over.connect(_on_endurance_over)
		coach.bind(self)
		coach.finished.connect(_on_coach_finished)
		director.level_completed.connect(_on_level_completed)
		director.intermission_started.connect(func(_s: float) -> void: _close_result())
		director.wave_started.connect(func(_w: int) -> void: _close_result())
		if _is_real_match():
			telemetry = Telemetry.new()
			telemetry.name = "Telemetry"
			add_child(telemetry)
			telemetry.bind(director, mecha)
			_make_profile()
			music = MusicDirector.new()
			music.name = "MusicDirector"
			music.hud = self
			add_child(music)
		if _saves_run():
			_make_squad()
			make_missions()
			director.wave_cleared.connect(func(_w: int) -> void: save_run())
			director.wave_started.connect(func(_w: int) -> void: save_run(true))
			director.prewarm()
		if not director.is_running():
			open_hangar_screen()
			if _saves_run():
				hangar_screen.offer_run(RunSave.read())
	_on_health_changed(mecha.health, mecha.max_health)
	_refresh_mode()

func _refresh_mode() -> void:
	var cname: String = mecha.chassis.display_name if mecha.chassis != null else "MECHA"
	var form: String = "ROBOT"
	if mecha.mode == MechaController.Mode.JET:
		form = mecha.chassis.vehicle_name if mecha.chassis != null else "VEHÍCULO"
	elif mecha.mode == MechaController.Mode.GUARDIAN:
		form = "GUARDIÁN"
	_mode_label.text = "%s · %s" % [cname.to_upper(), form]
	_last_special_text = ""
	_refresh_special()
	# La ayuda se rehace al cambiar de forma O de chasis (el nombre del vehículo cambia).
	var form_key: int = int(mecha.mode) * 16 + (int(mecha.chassis.style) if mecha.chassis != null else 0)
	if form_key != _last_form:
		_last_form = form_key
		_show_hint()

func _on_health_changed(current: float, maximum: float) -> void:
	_hp_bar.value = current / maximum
	_hp_label.text = str(int(ceil(current)))
	var col: Color = C_DANGER if current / maximum < 0.3 else C_HUD
	_hp_label.add_theme_color_override(&"font_color", col)
	_hp_bar.fill_color = col

## Habilidad de la forma actual: {name, ratio 0..1, enough = hay energía}.
func ability_state() -> Dictionary:
	var sname: String = ""
	var ratio: float = 1.0
	var cost: float = 0.0
	if mecha.mode == MechaController.Mode.JET:
		var ab := mecha.get_node_or_null("VehicleAbility") as VehicleAbility
		if ab != null and ab.display_name() != "":
			sname = ab.display_name()
			ratio = ab.ready_ratio()
			cost = ab.energy_cost()
	elif melee != null and melee.data != null:
		sname = melee.data.special_name
		ratio = 1.0 - clampf(melee.special_cooldown / maxf(melee.data.special_cooldown * melee.special_cooldown_mult, 0.01), 0.0, 1.0)
		cost = melee.data.special_energy
	return {"name": sname, "ratio": ratio, "enough": mecha.energy >= cost}

## Fila R del arsenal: habilidad de la forma ACTUAL (robot/guardián → espada;
## vehículo → habilidad del vehículo). Solo toca los nodos si el texto cambió.
func _refresh_special() -> void:
	if mecha == null:
		return
	var a: Dictionary = ability_state()
	var sname: String = a.name
	var ratio: float = a.ratio
	var enough: bool = a.enough
	var txt: String
	var col: Color
	if melee != null and mecha.mode != MechaController.Mode.JET and melee.is_berserk():
		txt = "BERSERKER · ACTIVO %ds" % ceili(melee.berserk_time)
		col = Color(1.0, 0.55, 0.15)
	elif melee != null and mecha.mode != MechaController.Mode.JET and melee.berserk_cooldown > 0.0:
		txt = "BERSERKER · ENFRIANDO"
		col = C_WARN
	elif sname == "":
		txt = "—"
		col = C_HUD_DIM
	elif ratio >= 1.0:
		txt = "%s · %s" % [sname.to_upper(), "LISTO" if enough else "SIN ENERGÍA"]
		col = C_OK if enough else C_WARN
	else:
		txt = "%s · %d%%" % [sname.to_upper(), int(ratio * 100.0)]
		col = C_HUD_DIM
	_special_bar.value = ratio
	if txt == _last_special_text:
		return
	_last_special_text = txt
	_special_label.text = txt
	_special_label.add_theme_color_override(&"font_color", col)
	_special_bar.fill_color = C_OK if ratio >= 1.0 else C_HUD

## Compatibilidad (v3.1 llamaba a estas dos).
func _refresh_vehicle_special() -> void:
	_refresh_special()

func _on_heat_changed(heat: float, overheated: bool) -> void:
	var purge: bool = weapons != null and heat >= weapons.purge_threshold
	var fusion: String = " · FUSIÓN" if melee != null and melee.fusion_active else ""
	if overheated:
		_heat_label.text = "TEMP · SOBRECALENTADO · PURGA"
	elif purge:
		_heat_label.text = "TEMP %d%% · PURGA LISTA%s" % [int(heat), fusion]
	else:
		_heat_label.text = ("TEMP %d%%%s" if fusion != "" else ("TEMPERATURA %d%%%s" if _touch_layout_on else "RÁFAGA · TEMP %d%%%s")) % [int(heat), fusion]
	_heat_label.add_theme_color_override(&"font_color", C_DANGER if overheated else (C_WARN if purge else C_HUD))
	_heat_bar.value = heat / 100.0
	_heat_bar.fill_color = C_DANGER if overheated else (Color(1.0, 0.45, 0.15) if purge else C_WARN)

## Fila de salva: qué hará la tecla ahora (SALVA / PURGA) y su recarga.
func _refresh_salvo() -> void:
	if weapons == null or _salvo_label == null:
		return
	var r: float = weapons.salvo_ready_ratio()
	if weapons.can_purge():
		_salvo_label.text = "PURGA TÉRMICA · LISTA"
		_salvo_label.add_theme_color_override(&"font_color", Color(1.0, 0.55, 0.2))
		_salvo_bar.value = 1.0
		_salvo_bar.fill_color = Color(1.0, 0.45, 0.15)
	else:
		var sn: String = weapons.salvo_name()
		_salvo_label.text = ("%s · LISTA" % sn) if r >= 1.0 and not weapons.overheated else (("%s · BLOQUEADA" % sn) if weapons.overheated else "%s · %d%%" % [sn, int(r * 100.0)])
		_salvo_label.add_theme_color_override(&"font_color", C_HUD if r >= 1.0 and not weapons.overheated else C_HUD_DIM)
		_salvo_bar.value = r
		_salvo_bar.fill_color = Color(1.0, 0.62, 0.25)

var _blade_shown: bool = false

## Con espada y escudo, las filas de los clics dicen lo que hacen ahora.
func _refresh_loadout() -> void:
	var l: Loadout = mecha.loadout
	var on: bool = l.blade_active()
	if not on:
		if _blade_shown:
			_blade_shown = false
			_on_heat_changed(weapons.heat, weapons.overheated)
			_on_secondary_changed(weapons.secondary_ready_ratio())
		return
	_blade_shown = true
	if not _touch_layout_on:
		_heat_label.text = "ESPADA · TEMP %d%%" % int(weapons.heat)
	_cannon_label.text = "ESCUDO ROTO · %d s" % ceili(l.broken_t) if l.is_broken() else "ESCUDO · %d%%" % int(l.shield * 100.0)
	_cannon_label.add_theme_color_override(&"font_color", C_DANGER if l.is_broken() else (C_WARN if l.shield < 0.35 else C_HUD))
	_cannon_bar.value = l.shield

func _on_secondary_changed(ratio: float) -> void:
	_cannon_label.text = "CAÑÓN · LISTO" if ratio >= 1.0 else "CAÑÓN · %d%%" % int(ratio * 100.0)
	_cannon_label.add_theme_color_override(&"font_color", C_HUD if ratio >= 1.0 else C_HUD_DIM)
	_cannon_bar.value = ratio

func _on_special_changed(_ratio: float) -> void:
	_refresh_special()

func _on_impact(world_position: Vector3, damage: float, heavy: bool, target_is_player: bool) -> void:
	if target_is_player:
		return
	_overlay.hit_marker(heavy)
	var jitter := Vector3(randf_range(-1.2, 1.2), randf_range(0.0, 1.0), randf_range(-1.2, 1.2))
	# En hordas grandes solo se muestran los números de golpes fuertes (menos ruido visual).
	if not heavy and director != null and director.alive_count() > 18 and _numbers.size() > 12:
		return
	_float_text(str(int(round(damage))), world_position + jitter, 24 if heavy else 16, C_WARN if heavy else Color(1, 1, 1), heavy, 0.9)

## Rótulo flotante desde el pool (recicla el más viejo si no hay libres).
func _float_text(text: String, pos: Vector3, font_size: int, color: Color, heavy: bool, duration: float) -> void:
	var l: Label = null
	for c: Label in _num_pool:
		if not c.visible and not c.has_meta(&"busy"):
			l = c
			break
	if l == null:
		var oldest: Dictionary = _numbers.pop_front()
		l = oldest.label
	l.set_meta(&"busy", true)
	l.text = text
	l.add_theme_font_size_override(&"font_size", font_size)
	l.add_theme_color_override(&"font_color", color)
	l.reset_size()
	_numbers.append({"label": l, "pos": pos, "t": 0.0, "heavy": heavy, "dur": duration})

func _on_melee_hit(_target: Node3D, _damage: float, _broke: bool) -> void:
	_combo_hits += 1
	_combo_t = COMBO_RESET
	_combo_label.text = "%d HITS" % _combo_hits
	_combo_label.scale = Vector2.ONE * 1.25
	_combo_label.pivot_offset = _combo_label.size * Vector2(1.0, 0.5)
	var tag: String = LABEL_NAMES.get(melee.last_label, "")
	if tag != "":
		_combo_sub.text = tag

## BREAK: rótulo pequeño sobre el enemigo (máx. 2 a la vez) + contador de cadena
## junto al combo. Sin cartel central: el centro queda libre para la acción.
func _on_break(world_position: Vector3, big: bool) -> void:
	var chain: int = GameFeelManager.current_break_chain()
	if _break_floats < 2 or big:
		_float_text("BREAK", world_position + Vector3.UP * 3.0, 30 if big else 24, C_BREAK, false, 0.9)
		_break_floats += 1
	_break_label.text = "BREAK ×%d" % chain if chain > 1 else "BREAK!"
	_break_label.add_theme_font_size_override(&"font_size", 26 + mini(chain, 6) * 2)
	_break_label.scale = Vector2.ONE * 1.2
	_break_label.pivot_offset = _break_label.size * Vector2(1.0, 0.5)
	_break_t = GameFeelManager.BREAK_CHAIN_WINDOW
	var bonus: float = GameFeelManager.break_loot_bonus()
	_break_bonus.text = "botín +%d %% · fragmentos ×%d" % [int(bonus * 100.0), mini(2 + chain, 6)] if chain > 1 else ""

func _on_burst_changed(value: float, maximum: float) -> void:
	_burst_bar.value = value / maxf(maximum, 1.0)

func _on_part(part: PartData, salvaged: bool) -> void:
	if salvaged:
		if _overload_flag:
			_overload_flag = false
			return  # ya avisado por _on_overload_salvaged (con el motivo)
		_push_feed("RECICLADA · +BURST", "%s · %s" % [PartData.slot_name(part.slot), part.display_name], C_HUD_DIM)
	else:
		# Δ respecto del estado previo (load_state aún no se actualizó: llega después).
		var after: Dictionary = build.load_state() if build != null else {}
		var delta: String = LoadModel.delta_text(load_state, after) if not load_state.is_empty() and not after.is_empty() else ""
		_push_feed("PIEZA · %s · %s" % [PartData.slot_name(part.slot), part.display_name],
			part.description + ("  ·  " + delta if delta != "" else ""), PartData.rarity_color(part.rarity))

var _overload_flag: bool = false

## Pieza reciclada por superar el 110 %: se explica el motivo en el feed y en pantalla.
func _on_overload_salvaged(part: PartData, after: Dictionary) -> void:
	_overload_flag = true
	var why: String = "PESO %d%%" % roundi(float(after.mass_ratio) * 100.0) if float(after.mass_ratio) > LoadModel.AUTO_EQUIP_MAX \
		else "CARGA EN %d%%" % roundi(float(after.en_ratio) * 100.0)
	_push_feed("RECICLADA POR %s · +BURST" % why, "%s · %s · %s" % [PartData.slot_name(part.slot), part.display_name,
		LoadModel.delta_text(load_state, after) if not load_state.is_empty() else ""], C_LOAD_WARN)
	if mecha != null:
		_float_text("SOBREPESO", mecha.global_position + Vector3.UP * 9.0, 22, C_LOAD_WARN, false, 0.7)

## Barras PESO y CARGA EN + aviso SOBRECARGA (ámbar > 100 %, rojo > 130 %).
func _on_load_changed(st: Dictionary) -> void:
	load_state = st
	if _mass_bar == null or st.is_empty():
		return
	var mr: float = float(st.mass_ratio)
	var er: float = float(st.en_ratio)
	_mass_bar.value = clampf(mr / LOAD_BAR_MAX, 0.0, 1.0)
	_enl_bar.value = clampf(er / LOAD_BAR_MAX, 0.0, 1.0)
	_mass_bar.fill_color = _load_color(mr)
	_enl_bar.fill_color = _load_color(er)
	_mass_label.text = "PESO %d/%d t%s" % [roundi(float(st.mass)), roundi(float(st.mass_limit)), " · SOBRECARGA" if mr > 1.0 else ""]
	_enl_label.text = "CARGA EN %d/%d%s" % [roundi(float(st.en_load)), roundi(float(st.en_capacity)), " · SOBRECARGA" if er > 1.0 else ""]
	_mass_label.add_theme_color_override(&"font_color", _load_color(mr) if mr > 1.0 else C_HUD)
	_enl_label.add_theme_color_override(&"font_color", _load_color(er) if er > 1.0 else C_HUD)

static func _load_color(ratio: float) -> Color:
	return C_DANGER if ratio > 1.3 else (C_LOAD_WARN if ratio > 1.0 else C_HUD)

## ¿El HUD está avisando sobrecarga? (pruebas)
func is_overload_warning() -> bool:
	return _mass_label != null and (_mass_label.text.contains("SOBRECARGA") or _enl_label.text.contains("SOBRECARGA"))

## Aviso de botín: el más nuevo arriba; los demás bajan y el más viejo se recicla.
func _push_feed(title: String, desc: String, color: Color) -> void:
	for i: int in range(FEED_SIZE - 1, 0, -1):
		var dst: Dictionary = _feed[i]
		var src: Dictionary = _feed[i - 1]
		(dst.title as Label).text = (src.title as Label).text
		(dst.title as Label).add_theme_color_override(&"font_color", (src.title as Label).get_theme_color(&"font_color"))
		(dst.desc as Label).text = (src.desc as Label).text
		(dst.panel.get_theme_stylebox(&"panel") as StyleBoxFlat).border_color = (src.panel.get_theme_stylebox(&"panel") as StyleBoxFlat).border_color
		dst.t = src.t
	var top: Dictionary = _feed[0]
	(top.title as Label).text = title
	(top.title as Label).add_theme_color_override(&"font_color", color)
	(top.desc as Label).text = desc
	var sb := (top.panel as Panel).get_theme_stylebox(&"panel").duplicate() as StyleBoxFlat
	sb.border_color = color
	(top.panel as Panel).add_theme_stylebox_override(&"panel", sb)
	top.t = FEED_TIME

func _on_player_damaged(amount: float, source_position: Vector3) -> void:
	if director != null and director.endurance:
		director.note_hurt()
	_overlay.add_damage_indicator(source_position, clampf(amount / 120.0, 0.35, 1.0))
	_damage_flash.color.a = clampf(amount / 300.0, 0.08, 0.35)

func _show_banner(text: String, color: Color) -> void:
	_banner.text = text
	_banner.add_theme_color_override(&"font_color", color)
	_banner_t = 2.6

# =====================================================================
# Hangar y cartas de mejora
# =====================================================================
func _open_hangar() -> void:
	_picker_mode = "hangar"
	_picker_items = _chassis_list.duplicate()
	_picker_title.text = "HANGAR · ELIGE TU MECHA" if not _first_hangar_done else "HANGAR · CAMBIAR DE MECHA"
	var parts_n: int = build.equipped.size() if build != null else 0
	_picker_timer.text = ("Toca un mecha" if DisplayServer.is_touchscreen_available() else "1-%d o clic" % _chassis_list.size()) \
		+ " · mejoras y piezas (%d/7) se conservan al cambiar" % parts_n
	_clear_cards()
	for i: int in _chassis_list.size():
		var c: ChassisData = _chassis_list[i]
		var lines: Array[String] = [c.role, "", c.description, ""]
		var card := _card(i, c.display_name, lines, c.color_accent)
		var stats_box := VBoxContainer.new()
		stats_box.add_theme_constant_override(&"separation", 4)
		stats_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.get_child(0).add_child(stats_box)
		_stat_row(stats_box, "Velocidad", float(c.stats.get("walk_speed", 17.0)) / 21.0)
		_stat_row(stats_box, "Blindaje", (float(c.stats.get("max_health", 1200.0)) / 2000.0) * 0.6 + c.armor * 1.6)
		_stat_row(stats_box, "Energía", float(c.stats.get("max_energy", 100.0)) / 120.0)
		_stat_row(stats_box, "Espada", c.melee_affinity / 1.3)
		_stat_row(stats_box, "Armas", c.gun_affinity / 1.1)
	_show_picker()

func _on_upgrade_offered(idx: int, choices: Array) -> void:
	if idx != player_index or choices.is_empty():
		return
	_picker_mode = "upgrade"
	_picker_items = choices
	_picker_title.text = "MEJORA DEL MECHA"
	_clear_cards()
	var up := mecha.get_node_or_null("Upgrades") as UpgradeManager
	_cards_token += 1
	var token: int = _cards_token
	_show_picker()
	for i: int in choices.size():
		# Una carta por cuadro: las tres juntas costaban 12-18 ms justo al caer el último zombi.
		if i > 0:
			await get_tree().process_frame
			if token != _cards_token or _picker_mode != "upgrade":
				return   # ya eligió o empezó la oleada
		var u: UpgradeData = choices[i]
		var lvl: int = up.level_of(u.id) if up != null else 0
		_card(i, u.display_name, [CATEGORY_NAMES[u.category], "", u.description, "", "Nivel %d a %d de %d" % [lvl, lvl + 1, u.max_level]],
			CATEGORY_COLORS[u.category])

func _card(i: int, title: String, lines: Array[String], accent: Color) -> Button:
	var b := Button.new()
	# Con 6+ chasis las cartas se estrechan para caber en 16:9 (1920 de ancho).
	var n_items: int = maxi(_picker_items.size(), 1)
	b.custom_minimum_size = Vector2(minf(290.0, (1840.0 - 16.0 * float(n_items - 1)) / float(n_items)), 400)
	b.focus_mode = Control.FOCUS_NONE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.08, 0.12, 0.92)
	sb.border_color = accent
	sb.set_border_width_all(1)
	sb.border_width_top = 5
	sb.corner_radius_top_right = 14
	sb.corner_radius_bottom_left = 14
	var hover := sb.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.06, 0.14, 0.2, 0.96)
	b.add_theme_stylebox_override(&"normal", sb)
	b.add_theme_stylebox_override(&"hover", hover)
	b.add_theme_stylebox_override(&"pressed", hover)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 16
	v.offset_right = -16
	v.offset_top = 14
	v.offset_bottom = -12
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override(&"separation", 2)
	b.add_child(v)
	_label(v, "[%d]" % (i + 1), 14, C_HUD_DIM, Vector2.ZERO)
	var t := _label(v, title.to_upper(), 22, accent, Vector2.ZERO)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for line: String in lines:
		var l := _label(v, line, 14, C_HUD if line.length() < 30 else Color(0.85, 0.92, 0.95), Vector2.ZERO)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.pressed.connect(_pick.bind(i))
	_picker_cards.add_child(b)
	return b

func _stat_row(parent: Control, text: String, value: float) -> void:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(row)
	var l := _label(row, text, 12, C_HUD_DIM, Vector2.ZERO)
	l.custom_minimum_size = Vector2(80, 0)
	var bar := _bar(row, Vector2.ZERO, Vector2(160, 8), C_HUD)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.value = clampf(value, 0.05, 1.0)

func _clear_cards() -> void:
	for c: Node in _picker_cards.get_children():
		_picker_cards.remove_child(c)
		c.queue_free()

# =====================================================================
# Hangar estilo GB4 (Etapa 4.6)
# =====================================================================
## Al inicio (sin pausa, hay que elegir) y entre oleadas (pausa el árbol: el
## temporizador de la oleada, las métricas y los pools quedan congelados).
func open_hangar_screen() -> void:
	if hangar_screen == null or hangar_screen.is_open() or mecha == null:
		return
	if _picker.visible:
		_close_picker()
	var between_waves: bool = director != null and director.is_running()
	hangar_screen.open(_chassis_list, mecha.chassis, between_waves, _first_hangar_done)

func _on_boss_part(p: BossPart) -> void:
	_show_banner(p.label + (" DESTRUIDA" if p.label.ends_with("A") else " DESTRUIDO"), C_WARN)

## Escuadra aliada: se ajusta al salir del hangar y desde Pausa (Settings.squad_size).
func _make_squad() -> void:
	squad = SquadController.new()
	squad.leader = mecha
	get_parent().add_child.call_deferred(squad)
	Settings.changed.connect(refresh_squad)

## Objetivos de las oleadas, radio y cine del Coloso (partida local; las pruebas lo piden aparte).
func make_missions() -> void:
	mission = MissionDirector.new()
	mission.name = "MissionDirector"
	add_child(mission)
	mission.bind(director, mecha)
	mission_hud = MissionHUD.new()
	_root.add_child(mission_hud)
	mission_hud.bind(self, mission)
	mission.objective_done.connect(_on_objective_done)
	mission.objective_failed.connect(func(_k: String) -> void: _show_banner("REACTOR PERDIDO · SE REPITE LA OLEADA", C_DANGER))
	cinema = BossCinema.new()
	add_child(cinema)
	cinema.bind(self)

func _on_objective_done(_kind: String) -> void:
	_show_banner("OBJETIVO CUMPLIDO", C_OK)
	_give_xp(PilotProfile.XP_OBJECTIVE)

# =====================================================================
# Progreso del piloto
# =====================================================================
func _make_profile() -> void:
	director.wave_started.connect(func(w: int) -> void:
		if w == 1:
			_run_xp = 0
			_run_unlocked = []
			_xp_kills = 0)
	director.wave_cleared.connect(func(w: int) -> void:
		_give_xp(PilotProfile.XP_WAVE + PilotProfile.XP_WAVE_STEP * mini(w, 12) + PilotProfile.XP_KILL * maxi(director.kills - _xp_kills, 0))
		_xp_kills = director.kills)
	if build != null:
		build.part_equipped.connect(func(part: PartData, _salvaged: bool) -> void:
			if PilotProfile.discover(part.id):
				_push_feed("AL TALLER: %s" % part.display_name.to_upper(), "Disponible para tu kit de salida", PartData.rarity_color(part.rarity)))

func _give_xp(n: int) -> void:
	_run_xp += n
	var got: PackedStringArray = PilotProfile.gain(n)
	_run_unlocked.append_array(got)
	_push_feed("+%d XP" % n, "Piloto nivel %d%s" % [PilotProfile.level(), " · " + ", ".join(got) if not got.is_empty() else ""], C_OK)

func refresh_squad() -> void:
	if squad != null and squad.is_inside_tree() and director != null and director.is_running():
		squad.set_count(0 if director.endurance else Settings.squad_size)

## Solo la partida local de verdad se guarda (ni pruebas, ni bancos, ni en línea).
func _saves_run() -> bool:
	return _is_real_match() and not NetSession.is_online()

func _is_real_match() -> bool:
	var cs: Node = get_tree().current_scene
	return cs != null and cs.scene_file_path == "res://scenes/Main.tscn" and player_index == 0

## Al superar la oleada y otra vez al empezar la siguiente (ya con la mejora elegida).
func save_run(starting: bool = false) -> void:
	# Resistencia no se guarda: cerrar el juego antes de caer sería una vida gratis para el TOP.
	if not _saves_run() or mecha == null or director == null or director.endurance:
		return
	var run: Dictionary = RunSave.capture(director, mecha)
	if starting:
		run.wave = director.wave - 1
	if int(run.wave) >= 1:
		RunSave.save(run)

func is_hangar_screen_open() -> bool:
	return hangar_screen != null and hangar_screen.is_open()

func in_cockpit() -> bool:
	return mecha != null and mecha.camera_rig.fp_blend() > 0.75

func boss_bar_visible() -> bool:
	return _boss_bar != null and _boss_bar.visible

func state_text() -> String:
	return _state_label.text

func speed_text() -> String:
	return _speed_label.text

## Línea bajo el puntaje: cuenta atrás o enemigos vivos, y bajas.
func horde_text() -> String:
	return "%s · Bajas %d" % [_horde_label.text, director.kills] if director != null else ""

## Tecla o botón de una acción según el dispositivo en uso.
func action_key(action: StringName) -> String:
	return MoveList.pad_key(action) if uses_pad() else MoveList.pc_key(action)

func _sync_visor_filter() -> void:
	_visor_filter.visible = Settings.visor_filter

func touch_layout_active() -> bool:
	return _touch_layout_on

func _on_hangar_chosen(c: ChassisData) -> void:
	# Las dos conservan mejoras y piezas (BuildManager recalcula la carga).
	if director != null and director.phase in [WaveDirector.Phase.SPAWNING, WaveDirector.Phase.CLEARING]:
		mecha.swap_chassis(c)
	else:
		mecha.apply_chassis(c)
	_first_hangar_done = true

func _on_hangar_closed() -> void:
	if director != null and not director.is_running() and _first_hangar_done and not _resume_run.is_empty():
		RunSave.restore(_resume_run, director, mecha)
		_show_banner("PARTIDA RECUPERADA · OLEADA %d" % (director.wave + 1), C_OK)
		_resume_run = {}
	elif director != null and not director.is_running() and _first_hangar_done:
		if hangar_screen.chosen_endurance():
			_begin_endurance()
		else:
			# El kit no entra en Resistencia: el TOP compara partidas iguales.
			if _saves_run():
				PilotProfile.equip_kit(build)
			director.start(hangar_screen.chosen_level())
			_show_banner("PREPARADO · LA HORDA SE ACERCA", C_WARN)
		_maybe_coach()
	elif _first_hangar_done and mecha.chassis != null:
		_show_banner(mecha.chassis.display_name.to_upper(), C_OK)
	refresh_squad()
	_maybe_touch_guide()

# =====================================================================
# Niveles: tutorial y victoria
# =====================================================================
func _maybe_coach() -> void:
	if director.level != null and director.level.tutorial and not LevelProgress.tutorial_seen() and not NetSession.is_client():
		coach.begin()

func _on_coach_finished(steps_done: int, skipped: bool) -> void:
	LevelProgress.set_tutorial_seen()
	if telemetry != null:
		telemetry.send("tutorial", steps_done)
	if skipped:
		_show_banner("TUTORIAL SALTADO", C_SOFT)

# =====================================================================
# Resistencia: vidas, fin de la partida y TOP
# =====================================================================
func _begin_endurance() -> void:
	director.start_endurance()
	leaderboard.begin_run()
	_show_banner("RESISTENCIA · %d VIDAS" % director.lives, C_WARN)

func _on_mecha_died() -> void:
	if director != null and director.endurance:
		mecha.no_respawn = director.lose_life()
		_center_msg.text = "" if mecha.no_respawn else ("ÚLTIMA VIDA · REINICIANDO" if director.lives == 1 else "QUEDAN %d VIDAS · REINICIANDO" % director.lives)
		return
	_center_msg.text = "SISTEMAS CAÍDOS · REINICIANDO"

func _on_endurance_over() -> void:
	_show_banner("SECTOR PERDIDO", C_DANGER)
	if _picker.visible:
		_close_picker()
	# Primero se ve caer al robot.
	await get_tree().create_timer(RESULT_DELAY_S + 0.6, false).timeout
	if director.phase != WaveDirector.Phase.OVER or endurance_result.visible:
		return
	endurance_result.open(director, mecha.chassis)

## Desde cero y con el mismo robot, como al repetir un nivel.
func _endurance_again() -> void:
	endurance_result.close()
	_capture_mouse()
	_fresh_mecha()
	_begin_endurance()

const RESULT_DELAY_S: float = 1.6

func _on_level_completed(level: LevelData) -> void:
	var guest: bool = NetSession.is_client() or director.net_proxy != null
	var time: float = 0.0 if guest else director.combat_time
	var best: bool = LevelProgress.record(level.number, time)
	if _is_real_match():
		_give_xp(PilotProfile.XP_LEVEL)
	# Primero se ve caer al último enemigo.
	await get_tree().create_timer(RESULT_DELAY_S, false).timeout
	if director.phase != WaveDirector.Phase.VICTORY or result.visible:
		return
	result.open(level, time, director.kills, director.score, best, "guest" if guest else ("host" if NetSession.is_online() else ""))
	if _is_real_match():
		result.show_progress(_run_xp, _run_unlocked)

func _continue_survival() -> void:
	_close_result()
	director.continue_survival()

## Desde cero y con el mismo robot: sin mejoras y solo con el kit de salida, para que la marca sea comparable.
func _repeat_level() -> void:
	var level: LevelData = director.level
	_close_result()
	_fresh_mecha()
	if _saves_run():
		PilotProfile.equip_kit(build)
	director.start(level)
	_show_banner("PREPARADO · LA HORDA SE ACERCA", C_WARN)

func _fresh_mecha() -> void:
	(mecha.get_node("Upgrades") as UpgradeManager).set_levels({})
	build.from_ids([])
	if not mecha.alive:
		mecha.revive()
	mecha.health = mecha.max_health
	mecha.energy = mecha.max_energy
	mecha.health_changed.emit(mecha.health, mecha.max_health)

func _close_result() -> void:
	if not result.visible:
		return
	result.close()
	_capture_mouse()

func _capture_mouse() -> void:
	if DisplayServer.get_name() != "headless" and not DisplayServer.is_touchscreen_available():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func is_result_open() -> bool:
	return (result != null and result.visible) or (endurance_result != null and endurance_result.visible)

func root_size() -> Vector2:
	return _root.size

func _show_picker() -> void:
	_picker.visible = true
	if DisplayServer.get_name() != "headless" and not DisplayServer.is_touchscreen_available():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _close_picker() -> void:
	if is_hangar_screen_open():
		hangar_screen.close(true)
	_picker.visible = false
	_picker_mode = ""
	if DisplayServer.get_name() != "headless" and not DisplayServer.is_touchscreen_available():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

## Elegir una opción del panel abierto (clic, teclas 1-4 o cruceta).
func _pick(i: int) -> void:
	if i < 0 or i >= _picker_items.size():
		return
	match _picker_mode:
		"hangar":
			mecha.apply_chassis(_picker_items[i])
			_first_hangar_done = true
			_close_picker()
			if director != null and not director.is_running():
				director.start()
				_show_banner("PREPARADO · LA HORDA SE ACERCA", C_WARN)
		"upgrade":
			if director != null and director.choose_upgrade(player_index, i):
				_show_banner((_picker_items[i] as UpgradeData).display_name.to_upper(), C_OK)
			_close_picker()

## En celular: el panel de armas sube bajo el panel de horda (abajo a la derecha
## están los botones táctiles) y se oculta la ayuda de teclado.
func set_touch_layout(on: bool) -> void:
	_touch_layout_on = on
	if _arms_panel == null:
		return
	_arms_panel.anchor_top = 0.0 if on else 1.0
	_arms_panel.anchor_bottom = _arms_panel.anchor_top
	_arms_panel.offset_top = 124.0 if on else -186.0
	_arms_panel.offset_bottom = _arms_panel.offset_top + (ARMS_TOUCH_H if on else ARMS_H)
	_arms_panel.offset_left = -584.0 if on else -404.0   # celular: bajo el puntaje, a la izquierda del radar
	_arms_panel.offset_right = _arms_panel.offset_left + 380.0
	# En táctil la recarga ya se ve en el anillo de cada botón: solo queda la Temperatura
	# (que además se toca para purgar), sin teclas de PC.
	for n: Control in [_fire_key, _cannon_key, _cannon_label, _cannon_bar, _special_key, _special_label, _special_bar,
			_salvo_key, _salvo_label, _salvo_bar]:
		n.visible = not on
	_heat_label.position.x = 16.0 if on else 78.0
	if weapons != null:
		_on_heat_changed(weapons.heat, weapons.overheated)
	_heat_bar.position.x = 16.0 if on else 80.0
	_heat_bar.size.x = 348.0 if on else 284.0
	if on:
		_hint_t = 0.0
		_hint_panel.visible = false

## Rectángulo táctil del indicador de Temperatura (texto + barra, con margen).
func heat_touch_rect() -> Rect2:
	if _heat_bar == null or _heat_label == null:
		return Rect2()
	return _heat_label.get_global_rect().merge(_heat_bar.get_global_rect()).grow(18.0)

## Esquema táctil: tocar la Temperatura en zona ámbar/roja ejecuta la purga.
## true si purgó (el toque no sigue a cámara ni botones).
func try_touch_purge(screen_pos: Vector2) -> bool:
	if weapons == null or not weapons.can_purge() or _arms_panel == null or not _arms_panel.is_visible_in_tree():
		return false
	if not heat_touch_rect().has_point(screen_pos):
		return false
	weapons.thermal_purge()
	return true

## Elegir tocando la pantalla (controles táctiles sin emulación de mouse).
func pick_at(screen_pos: Vector2) -> void:
	var cards: Array[Node] = _picker_cards.get_children()
	for i: int in cards.size():
		var c := cards[i] as Control
		if c != null and c.get_global_rect().has_point(screen_pos):
			_pick(i)
			return

## API para pruebas y para un futuro menú de red.
func pick(i: int) -> void:
	_pick(i)

func is_picker_open() -> bool:
	return _picker.visible or is_hangar_screen_open() or is_result_open()

## Robots elegibles, en el orden del hangar.
func chassis_options() -> Array[ChassisData]:
	return _chassis_list

func picker_mode() -> String:
	return _picker_mode

# =====================================================================
# Actualización
# =====================================================================
## Último dispositivo usado: con mando se muestran sus botones (✕ ○ □ △ si es PlayStation).
func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.is_pressed():
		_pad_active = true
	elif event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5:
		_pad_active = true
	elif (event is InputEventKey or event is InputEventMouseButton or event is InputEventScreenTouch) and event.is_pressed():
		_pad_active = false

func _on_joy_connection(_device: int, connected: bool) -> void:
	if connected:
		_pad_active = true
		_show_hint.call_deferred()

func uses_pad() -> bool:
	return mecha != null and (not mecha.input.uses_mouse() or _pad_active)

## true si la ayuda actual se muestra con los símbolos de PlayStation.
func hint_uses_ps_glyphs() -> bool:
	return _hint_rich != null and _hint_rich.visible

func hint_plain_text() -> String:
	return _hint_rich.get_parsed_text() if hint_uses_ps_glyphs() else _hint.text

func _set_hint(text: String, pad: bool) -> void:
	var ps: bool = pad and PadGlyphs.style() == PadGlyphs.Style.PLAYSTATION
	_hint.visible = not ps
	_hint_rich.visible = ps
	if ps:
		PadGlyphs.fill_rich(_hint_rich, text, 20)
	else:
		_hint.text = text

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key := event as InputEventKey
		if key.physical_keycode == KEY_F3:
			_debug.visible = not _debug.visible
		elif _picker.visible and key.physical_keycode >= KEY_1 and key.physical_keycode <= KEY_9 \
				and (mecha == null or mecha.input.uses_mouse()):
			# Respaldo directo por evento: un toque de tecla nunca se pierde.
			_pick(int(key.physical_keycode - KEY_1))
			get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	var real_dt: float = minf(delta / maxf(Engine.time_scale, 0.001), 0.1)
	_time += real_dt
	_damage_flash.color.a = move_toward(_damage_flash.color.a, 0.0, real_dt * 0.8)
	_banner_t -= real_dt
	_banner.modulate.a = clampf(_banner_t / 0.6, 0.0, 1.0)
	if mecha == null:
		return
	_update_hint(real_dt)
	_update_feed(real_dt)
	_poll_picker_input()
	_speed_label.text = "%d km/h" % int(mecha.velocity.length() * 3.6)
	_update_horde()
	var warn: String = ""
	if weapons != null and weapons.overheated:
		warn = "¡SOBRECALENTADO! · TOCA TEMPERATURA" if _touch_layout_on else "¡SOBRECALENTADO! · PURGA CON %s" % ("CRUCETA ARRIBA" if _last_input_pad else "X")
	elif melee != null and melee.overheated > 0.0:
		warn = "NÚCLEO SOBRECALENTADO · VULNERABLE"
	elif mecha.landing_lag > 0.0:
		warn = "ATERRIZAJE PESADO"
	elif mecha.drained:
		warn = "SIN IMPULSO"
	elif mecha.energy < mecha.boost_energy_cost:
		warn = "ENERGÍA BAJA"
	elif mecha.health / mecha.max_health < 0.3:
		warn = "BLINDAJE CRÍTICO"
	_warning.text = warn
	_warning.visible = warn != "" and fmod(_time, 0.6) < 0.4
	_refresh_special()
	_refresh_salvo()
	_refresh_loadout()
	_zone_hud.position.y = visor.forms_bottom() + 10.0
	if _debug.visible:
		_debug.text = "FPS %d · estado %s · vel %s · energía %.0f · time_scale %.2f\n%s" % [
			Engine.get_frames_per_second(), mecha.state_machine.current_name(), mecha.velocity.snapped(Vector3.ONE * 0.1),
			mecha.energy, Engine.time_scale, " · ".join(mecha.state_machine.history.slice(-6))]
	_combo_t -= real_dt
	if _combo_t <= 0.0 and _combo_hits > 0:
		_combo_hits = 0
		_combo_label.text = ""
		_combo_sub.text = ""
	_combo_label.scale = _combo_label.scale.move_toward(Vector2.ONE, real_dt * 2.5)
	_combo_label.modulate.a = clampf(_combo_t / 0.5, 0.0, 1.0)
	_combo_sub.modulate.a = _combo_label.modulate.a
	_break_t -= real_dt
	_break_label.modulate.a = clampf(_break_t / 0.8, 0.0, 1.0)
	_break_bonus.modulate.a = _break_label.modulate.a
	_break_label.scale = _break_label.scale.move_toward(Vector2.ONE, real_dt * 2.0)
	if mecha.burst >= mecha.burst_max:
		_burst_label.text = "FULL BURST" if _touch_layout_on or uses_pad() else "V · FULL BURST"
		_burst_label.modulate.a = 0.55 + 0.45 * sin(_time * 10.0)
	else:
		_burst_label.text = "BURST"
		_burst_label.modulate.a = 1.0
	_update_numbers(real_dt)
	_overlay.queue_redraw()

# =====================================================================
# Ayuda contextual y botín
# =====================================================================
## Una línea según la forma actual y el dispositivo (teclado o mando). En táctil
## no se muestra: los botones ya llevan su nombre.
func _show_hint() -> void:
	if not Settings.show_hints:
		_hint_t = 0.0
		return
	if mecha == null or (get_tree().root.find_child("TouchControls", true, false) != null
			and (get_tree().root.find_child("TouchControls", true, false) as TouchControls).enabled):
		return
	_set_hint(_hint_text(uses_pad()), uses_pad())
	_hint_t = HINT_TIME

func _hint_text(pad: bool) -> String:
	var vname: String = mecha.chassis.vehicle_name if mecha.chassis != null else "VEHÍCULO"
	match mecha.mode:
		MechaController.Mode.JET:
			if mecha.is_flying_form():
				return ("RT ráfaga · B boost · A subir · LB bajar · RB habilidad · L3 robot" if pad
					else "Shift postcombustión · Espacio subir · Z bajar · C dash · R habilidad · Q robot" + (" · T guardián" if mecha.has_guardian() else ""))
			return ("B turbo · A salto · LB freno · RB habilidad · L3 robot" if pad
				else "Shift turbo · C dash · Espacio salto · Z freno · R habilidad · Q robot · atropella zombis")
		MechaController.Mode.GUARDIAN:
			if mecha.is_heli_form():
				return "Helicóptero · RT miniguns · LT artillería · cruceta arriba misiles · L3 robot" if pad \
					else "Helicóptero · clic ráfaga · clic D artillería · X misiles · Q robot"
			var gname: String = mecha.chassis.guardian_name.capitalize() if mecha.chassis != null and mecha.chassis.guardian_name != "GUARDIÁN" else "Vuelo bajo"
			return ("%s · F espada (mantener: pesado) · R especial · Q robot" % gname) if not pad else ("%s · X/Y espada · L3 robot" % gname)
	var extra: String = ""
	if mecha.chassis != null and mecha.chassis.fusion_blade:
		extra = (" · LB+L3 " if pad else " · T ") + "fusión"   # Kage-Pyro
	elif mecha.has_guardian() and mecha.chassis.guardian_name != "GUARDIÁN":
		extra = (" · LB+L3 " if pad else " · T ") + mecha.chassis.guardian_name.to_lower()
	return ("X ligero · Y pesado (mantener) · RB especial · L3 %s · Back burst · RT/LT disparo" % vname if pad
		else "C dash · F ligero · F mantener: pesado · R especial · Q %s · V burst · F1 controles" % vname) + extra

func _update_hint(dt: float) -> void:
	var pad: bool = uses_pad()
	var style: int = int(PadGlyphs.style())
	if pad != _last_input_pad or style != _pad_style:
		_last_input_pad = pad
		_pad_style = style
		_special_key.text = PadGlyphs.key_text("RB") if pad else "R"
		_salvo_key.text = "CRUZ ^" if pad else "X"
		_fire_key.text = PadGlyphs.key_text("RT") if pad else "CLIC"
		_cannon_key.text = PadGlyphs.key_text("LT") if pad else "CLIC D"
		if _hint_t > 0.0:
			_set_hint(_hint_text(pad), pad)
	_hint_t -= dt
	_update_command_panel()
	# La línea de abajo solo hace falta donde el panel de comandos no cabe.
	_hint_panel.visible = _hint_t > 0.0 and not _picker.visible and not command_panel.visible
	_hint_panel.modulate.a = clampf(_hint_t / 1.0, 0.0, 1.0) * combat_focus()

## Dispositivo que se está usando: decide qué botones se dibujan.
func input_device() -> MoveList.Device:
	if _touch_layout_on:
		return MoveList.Device.TOUCH
	return MoveList.Device.PAD if uses_pad() else MoveList.Device.PC

## Combo y BREAK: con el panel de comandos a la vista bajan para no pisarlo.
func _place_combo() -> void:
	var a: float = 0.605 if command_panel.visible else 0.42
	if is_equal_approx(_combo_label.anchor_top, a):
		return
	for l: Label in [_combo_label, _combo_sub, _break_label, _break_bonus]:
		var top: float = l.offset_top
		var bottom: float = l.offset_bottom
		l.anchor_top = a
		l.anchor_bottom = a
		l.offset_top = top
		l.offset_bottom = bottom

func _update_command_panel() -> void:
	var dev: MoveList.Device = input_device()
	var room: Vector2 = _root.size
	# Pantalla dividida o muy estrecha: se queda la línea de ayuda de siempre.
	var on: bool = Settings.show_hints and dev != MoveList.Device.TOUCH and not is_picker_open() \
		and room.x >= 1300.0 and room.y >= 900.0
	command_panel.visible = on
	_place_combo()
	if not on:
		return
	command_panel.refresh(mecha, dev)
	command_panel.position = Vector2(room.x - CommandPanel.W - 24.0,
		24.0 if in_cockpit() else visor.radar().position.y + visor.radar().size.y + 18.0)
	command_panel.modulate.a = combat_focus()

## Primera vez en celular: la guía dice qué hace cada botón antes de la primera oleada.
func _maybe_touch_guide() -> void:
	if not _touch_layout_on or Settings.touch_guide_seen or not Settings.show_hints \
			or DisplayServer.get_name() == "headless":
		return
	var tc := get_tree().root.find_child("TouchControls", true, false) as TouchControls
	if tc != null:
		Settings.touch_guide_seen = true
		Settings.save_settings()
		tc.begin_guide()

## Jerarquía en combate: con un combo vivo la ayuda y el feed de botín bajan a
## segundo plano (el ojo va al blanco, al combo y a BREAK, no al texto).
func combat_focus() -> float:
	return COMBAT_DIM if _combo_t > 0.0 else 1.0

const COMBAT_DIM: float = 0.5

func _update_feed(dt: float) -> void:
	for f: Dictionary in _feed:
		f.t = float(f.t) - dt
		var p: Panel = f.panel
		p.visible = float(f.t) > 0.0
		p.modulate.a = clampf(float(f.t) / 0.6, 0.0, 1.0) * lerpf(1.0, combat_focus(), 0.6)

func _poll_picker_input() -> void:
	var picks: Array[StringName] = [InputSetup.PICK_1, InputSetup.PICK_2, InputSetup.PICK_3, InputSetup.PICK_4, InputSetup.PICK_5]
	if _picker.visible:
		for i: int in picks.size():
			if mecha.input.just_pressed(picks[i]):
				_pick(i)
				return
		if _picker_mode == "upgrade" and director != null:
			_picker_timer.text = ("Toca una carta · la siguiente oleada empieza en %d s" if _touch_layout_on else ("Cruceta: izquierda, arriba o derecha" if uses_pad() else "1-3 o clic") + " · la siguiente oleada empieza en %d s") % int(ceil(director.time_left()))
	elif mecha.input.just_pressed(InputSetup.HANGAR) and director != null and not is_hangar_screen_open() \
			and (director.phase == WaveDirector.Phase.INTERMISSION or not director.is_running()):
		open_hangar_screen()

func _update_horde() -> void:
	if director == null:
		_wave_label.text = "PRUEBAS"
		return
	match director.phase:
		WaveDirector.Phase.IDLE:
			_wave_label.text = "HANGAR"
			_horde_label.text = "Elige un mecha para empezar"
		WaveDirector.Phase.INTERMISSION:
			_wave_label.text = "DESCANSO" if director.wave > 0 else "PREPARADO"
			_horde_label.text = ("Siguiente oleada en %d s" if _touch_layout_on else "Siguiente oleada en %d s · H hangar") % int(ceil(director.time_left()))
		WaveDirector.Phase.VICTORY:
			_wave_label.text = "VICTORIA"
			_horde_label.text = "Sector despejado"
		WaveDirector.Phase.OVER:
			_wave_label.text = "FIN"
			_horde_label.text = "Sector perdido"
		_:
			_wave_label.text = "OLEADA %d" % director.wave + ("/%d" % director.level.last_wave if director.level != null else "")
			_horde_label.text = "Zombis activos: %d" % director.alive_count()
	if director.level != null:
		_score_label.text = "Nivel %d · Bajas %d · Puntos %d" % [director.level.number, director.kills, director.score]
	else:
		_score_label.text = "Bajas %d · Puntos %d · Récord oleada %d" % [director.kills, director.score, director.best_wave]

func _update_numbers(dt: float) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	for i: int in range(_numbers.size() - 1, -1, -1):
		var n: Dictionary = _numbers[i]
		var label: Label = n.label
		n.t += dt
		var dur: float = n.get("dur", 1.0)
		var t: float = n.t / dur
		if t > 1.0 or cam == null:
			if label.text == "BREAK":
				_break_floats = maxi(_break_floats - 1, 0)
			label.visible = false
			label.remove_meta(&"busy")
			_numbers.remove_at(i)
			continue
		var world: Vector3 = n.pos + Vector3.UP * (t * 7.0)
		if cam.is_position_behind(world):
			label.visible = false
			continue
		label.visible = true
		var screen: Vector2 = cam.unproject_position(world)
		var pop: float = 1.0 + maxf(0.0, 0.25 - t) * (3.0 if n.heavy else 1.6)
		label.scale = Vector2.ONE * pop
		label.position = screen - label.size * 0.5 * pop
		label.modulate.a = clampf((1.0 - t) / 0.4, 0.0, 1.0)

## Capa de dibujo: retícula, arcos de calor/cañón/especial, marcador de golpe,
## marca de blanco e indicadores de daño direccional.
class HudOverlay extends Control:
	var hud: HUD
	var _indicators: Array[Dictionary] = []
	var _spin: float = 0.0
	var _hit_t: float = 0.0
	var _hit_heavy: bool = false

	func add_damage_indicator(source: Vector3, strength: float) -> void:
		_indicators.append({"source": source, "t": 0.0, "strength": strength})

	func hit_marker(heavy: bool) -> void:
		_hit_t = 0.14 if not heavy else 0.22
		_hit_heavy = heavy

	func _process(delta: float) -> void:
		var real_dt: float = minf(delta / maxf(Engine.time_scale, 0.001), 0.1)
		_spin += real_dt * 2.0
		_hit_t = maxf(_hit_t - real_dt, 0.0)
		for i: int in range(_indicators.size() - 1, -1, -1):
			_indicators[i].t += real_dt
			if _indicators[i].t > 1.6:
				_indicators.remove_at(i)

	func _draw() -> void:
		if hud == null or hud.mecha == null:
			return
		var center: Vector2 = size * 0.5
		var w: WeaponSystem = hud.weapons
		var col: Color = HUD.C_HUD
		if w != null and is_instance_valid(w.target):
			col = HUD.C_DANGER if w.hard_lock else HUD.C_WARN
		var spread: float = 14.0 + (w.heat * 0.12 if w != null else 0.0)
		for a: float in [0.0, PI * 0.5, PI, PI * 1.5]:
			var d := Vector2(cos(a), sin(a))
			draw_line(center + d * spread, center + d * (spread + 12.0), col, 2.0, true)
		draw_circle(center, 2.0, col)
		if _hit_t > 0.0:
			var hc: Color = Color(1.0, 0.85, 0.4) if _hit_heavy else Color(1, 1, 1)
			var r1: float = 18.0 if not _hit_heavy else 24.0
			for a: float in [PI * 0.25, PI * 0.75, PI * 1.25, PI * 1.75]:
				var d := Vector2(cos(a), sin(a))
				draw_line(center + d * 8.0, center + d * r1, hc, 3.0, true)
		if w != null:
			var heat_r: float = clampf(w.heat / 100.0, 0.0, 1.0)
			draw_arc(center, 46.0, deg_to_rad(-40.0), deg_to_rad(40.0), 24, HUD.C_HUD_DIM, 2.0, true)
			if heat_r > 0.0:
				draw_arc(center, 46.0, deg_to_rad(40.0 - 80.0 * heat_r), deg_to_rad(40.0), 24, HUD.C_DANGER if w.overheated else HUD.C_WARN, 4.0, true)
			# Marca del umbral de purga sobre el arco de Temperatura.
			var pa: float = deg_to_rad(40.0 - 80.0 * w.purge_threshold / 100.0)
			draw_line(center + Vector2(cos(pa), sin(pa)) * 41.0, center + Vector2(cos(pa), sin(pa)) * 52.0, Color(1, 1, 1, 0.8), 2.0, true)
			_draw_purge_cue(center, w)
			var cd: float = 1.0 - clampf(w._secondary_cd / maxf(w.secondary_cooldown * w.secondary_cooldown_mult, 0.01), 0.0, 1.0)
			draw_arc(center, 46.0, deg_to_rad(140.0), deg_to_rad(220.0), 24, HUD.C_HUD_DIM, 2.0, true)
			draw_arc(center, 46.0, deg_to_rad(220.0 - 80.0 * cd), deg_to_rad(220.0), 24, HUD.C_HUD if cd >= 1.0 else HUD.C_HUD_DIM, 4.0, true)
			_draw_target(w)
			_draw_marks(w)
			_draw_gun_mark(w, center)
		if hud._charge_ratio >= 0.0:
			var cc: Color = [HUD.C_HUD, Color(1.0, 0.8, 0.3), Color(1.0, 0.45, 0.2)][clampi(hud._charge_level, 0, 2)]
			draw_arc(center, 70.0, 0.0, TAU, 48, Color(cc, 0.25), 3.0, true)
			draw_arc(center, 70.0, -PI * 0.5, -PI * 0.5 + TAU * hud._charge_ratio, 48, cc, 6.0, true)
			for k: int in 2:
				var a: float = -PI * 0.5 + TAU * [0.45, 1.0][k]
				draw_circle(center + Vector2(cos(a), sin(a)) * 70.0, 4.0, cc if hud._charge_level > k else HUD.C_HUD_DIM)
		_draw_damage_indicators(center)

	## Aviso CENTRAL de la purga (donde mira el jugador en plena horda):
	## zona ≥ 75 % → anillo naranja que late + «PURGA · X»; a 100 → rojo y rápido.
	func _draw_purge_cue(center: Vector2, w: WeaponSystem) -> void:
		var zone: int = w.heat_zone()
		if zone == 0:
			return
		var t: float = Time.get_ticks_msec() * 0.001
		var hot: bool = zone == 2
		var pulse: float = 0.5 + 0.5 * sin(t * (16.0 if hot else 9.0))
		var col: Color = HUD.C_DANGER if hot else Color(1.0, 0.55, 0.2)
		draw_arc(center, 50.0 + 3.0 * pulse, deg_to_rad(-40.0), deg_to_rad(40.0), 24, Color(col, 0.35 + 0.5 * pulse), 3.0, true)
		var font: Font = ThemeDB.fallback_font
		var key: String = "CRUCETA ARRIBA" if not hud.mecha.input.uses_mouse() else "X"
		var txt: String = ("SOBRECALENTADO · PURGA %s" if hot else "PURGA %s") % key
		var fs: int = 20
		var tw: float = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		# Sobre la mira (debajo suele estar el propio mecha/caza).
		var pos: Vector2 = center + Vector2(-tw * 0.5, -62.0)
		draw_string_outline(font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0, 0, 0, 0.75))
		draw_string(font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(col, 0.6 + 0.4 * pulse))

	## Vehículos: círculo donde apunta de verdad el cañón. Naranja si el soporte llegó a su tope:
	## hay que girar el vehículo para tener ese blanco en el arma.
	func _draw_gun_mark(w: WeaponSystem, center: Vector2) -> void:
		if hud.mecha.net_puppet or not hud.mecha.is_ground_vehicle() or hud.mecha.is_folding():
			return
		var g: Dictionary = w.gun_point()
		var cam: Camera3D = get_viewport().get_camera_3d()
		if g.is_empty() or cam == null:
			return
		var col: Color = HUD.C_HUD if g.reach else HUD.C_WARN
		if cam.is_position_behind(g.point) or not Rect2(Vector2.ZERO, size).grow(-24.0).has_point(cam.unproject_position(g.point)):
			# Fuera de pantalla: flecha hacia el lado al que mira el cañón.
			var l: Vector3 = cam.global_basis.inverse() * ((g.point as Vector3) - cam.global_position)
			var sd: float = 1.0 if l.x > 0.0 else -1.0
			var tip: Vector2 = center + Vector2(sd * 108.0, 0.0)
			draw_polyline(PackedVector2Array([tip + Vector2(-sd * 12.0, -10.0), tip, tip + Vector2(-sd * 12.0, 10.0)]), col, 3.0, true)
			return
		var p: Vector2 = cam.unproject_position(g.point)
		if g.reach and p.distance_to(center) < 16.0:
			return   # alineado con la mira: no estorba
		draw_arc(p, 11.0, 0.0, TAU, 24, col, 2.5, true)
		draw_circle(p, 2.5, col)

	## Fijación múltiple: rombo sobre cada enemigo marcado (la cuenta va en las flechas del visor).
	func _draw_marks(w: WeaponSystem) -> void:
		if not w.is_marking():
			return
		var cam: Camera3D = get_viewport().get_camera_3d()
		if cam == null:
			return
		for e: Variant in w.marks:
			if not is_instance_valid(e):
				continue
			var point: Vector3 = w._target_point(e as Node3D)
			if cam.is_position_behind(point):
				continue
			var p: Vector2 = cam.unproject_position(point)
			var s: float = clampf(1500.0 / maxf(cam.global_position.distance_to(point), 1.0), 15.0, 44.0)
			var rhomb := PackedVector2Array([p + Vector2(0, -s), p + Vector2(s, 0), p + Vector2(0, s), p + Vector2(-s, 0), p + Vector2(0, -s)])
			draw_polyline(rhomb, Color(0.0, 0.02, 0.05, 0.7), 5.0, true)
			draw_polyline(rhomb, HUD.C_DANGER, 2.5, true)
			draw_circle(p, 2.5, HUD.C_DANGER)

	func _draw_target(w: WeaponSystem) -> void:
		if not is_instance_valid(w.target):
			return
		var cam: Camera3D = get_viewport().get_camera_3d()
		var point: Vector3 = w._target_point(w.target)
		if cam == null or cam.is_position_behind(point):
			return
		var p: Vector2 = cam.unproject_position(point)
		var dist: float = cam.global_position.distance_to(point)
		var s: float = clampf(2400.0 / maxf(dist, 1.0), 22.0, 70.0)
		var col: Color = HUD.C_DANGER if w.hard_lock else HUD.C_WARN
		var c: float = s * 0.35
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var o: Vector2 = p + corner * s
			draw_line(o, o - Vector2(corner.x * c, 0.0), col, 2.0, true)
			draw_line(o, o - Vector2(0.0, corner.y * c), col, 2.0, true)
		if w.hard_lock:
			var pts := PackedVector2Array()
			for k: int in 5:
				var a: float = _spin + k * PI * 0.5
				pts.append(p + Vector2(cos(a), sin(a)) * (s * 0.55))
			draw_polyline(pts, col, 2.0, true)
		draw_string(get_theme_default_font(), p + Vector2(s + 6.0, -s + 14.0), "%d m" % int(dist), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)

	func _draw_damage_indicators(center: Vector2) -> void:
		var cam: Camera3D = get_viewport().get_camera_3d()
		if cam == null:
			return
		var player_pos: Vector3 = hud.mecha.global_position
		for ind: Dictionary in _indicators:
			var to: Vector3 = (ind.source as Vector3) - player_pos
			var local: Vector3 = cam.global_basis.inverse() * to
			var ang: float = atan2(local.x, -local.z) - PI * 0.5
			var t: float = ind.t
			var alpha: float = clampf(1.0 - t / 1.6, 0.0, 1.0) * (ind.strength as float)
			var col := Color(HUD.C_DANGER, alpha)
			var r: float = 150.0
			draw_arc(center, r, ang - 0.32, ang + 0.32, 20, col, 7.0, true)
			var tip: Vector2 = center + Vector2(cos(ang), sin(ang)) * (r + 22.0)
			var base_l: Vector2 = center + Vector2(cos(ang - 0.09), sin(ang - 0.09)) * (r + 8.0)
			var base_r: Vector2 = center + Vector2(cos(ang + 0.09), sin(ang + 0.09)) * (r + 8.0)
			draw_colored_polygon(PackedVector2Array([tip, base_l, base_r]), col)
