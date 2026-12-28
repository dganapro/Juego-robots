class_name MoveList
extends RefCounted
## ÚNICA fuente de los comandos que se muestran al jugador: panel de la partida
## (CommandPanel), pantalla COMBOS (MovesView) y guía de botones del celular.
## Las teclas y los botones del mando se leen del Input Map (InputSetup), y los
## nombres, daños y costes de los .tres: si cambia una tecla o un golpe, aquí no
## hay nada que tocar.

enum Device { PC, PAD, TOUCH }
enum Cat { BASIC, COMBO, SPECIAL, FORM }

const DEVICE_NAMES: PackedStringArray = ["Teclado", "Mando", "Celular"]
const CAT_NAMES: PackedStringArray = ["Básicos", "Combos", "Especiales", "Transformación"]

## Modos de pulsar: toque, mantener, mantener hasta cargar, dos toques.
const TAP: StringName = &"tap"
const HOLD: StringName = &"hold"
const CHARGE: StringName = &"charge"
const DOUBLE: StringName = &"double"

const ROBOT: int = MechaController.Mode.ROBOT
const VEHICLE: int = MechaController.Mode.JET
const THIRD: int = MechaController.Mode.GUARDIAN

const KEY_NAMES: Dictionary = {
	KEY_SPACE: "ESPACIO", KEY_SHIFT: "SHIFT", KEY_ESCAPE: "ESC", KEY_CTRL: "CTRL", KEY_TAB: "TAB", KEY_ENTER: "ENTER",
}
const MOUSE_NAMES: Dictionary = {
	MOUSE_BUTTON_LEFT: "CLIC", MOUSE_BUTTON_RIGHT: "CLIC DER", MOUSE_BUTTON_MIDDLE: "RUEDA",
}
const PAD_NAMES: Dictionary = {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3", JOY_BUTTON_BACK: "Back", JOY_BUTTON_START: "Start",
	# La fuente de la web no trae flechas: KeyRow dibuja la cruceta.
	JOY_BUTTON_DPAD_UP: "DPAD_UP", JOY_BUTTON_DPAD_DOWN: "DPAD_DOWN", JOY_BUTTON_DPAD_LEFT: "DPAD_LEFT", JOY_BUTTON_DPAD_RIGHT: "DPAD_RIGHT",
}

# =====================================================================
# Botones: acción + modo → fichas que se dibujan (KeyRow)
# =====================================================================
## Ficha: {"t": texto, "pre": "MANTENER"…, "post": "×2", "join": true si va unida con "+" a la anterior}
static func tokens(seq: Array, device: Device, c: ChassisData = null, form: int = ROBOT) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s: Array in seq:
		var f: int = int(s[2]) if s.size() > 2 else form
		match device:
			Device.PC:
				out.append_array(_pc(s[0], s[1]))
			Device.PAD:
				out.append_array(_pad(s[0], s[1]))
			Device.TOUCH:
				out.append_array(_touch(s[0], s[1], c, f))
	return out

## Las mismas fichas en texto corrido (pruebas).
static func tokens_text(seq: Array, device: Device, c: ChassisData = null, form: int = ROBOT) -> String:
	var parts: PackedStringArray = []
	for t: Dictionary in tokens(seq, device, c, form):
		var s: String = " ".join(PackedStringArray([t.get("pre", ""), t.t, t.get("post", "")])).strip_edges()
		if t.get("join", false) and not parts.is_empty():
			parts[parts.size() - 1] += " + " + s
		else:
			parts.append(s)
	return ", ".join(parts)

static func _token(text: String, mode: StringName) -> Dictionary:
	match mode:
		HOLD:
			return {"t": text, "pre": "MANTENER"}
		CHARGE:
			return {"t": text, "pre": "MANTENER 1 s"}
		DOUBLE:
			return {"t": text, "post": "×2"}
	return {"t": text}

## Tecla o botón de ratón de una acción ("" si no tiene). Prefiere la tecla.
static func pc_key(action: StringName) -> String:
	var mouse: String = ""
	for ev: InputEvent in InputMap.action_get_events(action):
		if ev is InputEventKey:
			var code: Key = (ev as InputEventKey).physical_keycode
			return String(KEY_NAMES.get(code, OS.get_keycode_string(code).to_upper()))
		if ev is InputEventMouseButton and mouse == "":
			mouse = String(MOUSE_NAMES.get((ev as InputEventMouseButton).button_index, ""))
	return mouse

static func pad_key(action: StringName) -> String:
	for ev: InputEvent in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton:
			return PadGlyphs.key_text(String(PAD_NAMES.get((ev as InputEventJoypadButton).button_index, "?")))
		if ev is InputEventJoypadMotion:
			match (ev as InputEventJoypadMotion).axis:
				JOY_AXIS_TRIGGER_LEFT:
					return PadGlyphs.key_text("LT")
				JOY_AXIS_TRIGGER_RIGHT:
					return PadGlyphs.key_text("RT")
	return ""

static func _pc(action: StringName, mode: StringName) -> Array[Dictionary]:
	match action:
		&"move":
			var out: Array[Dictionary] = []
			for a: StringName in [InputSetup.MOVE_FORWARD, InputSetup.MOVE_LEFT, InputSetup.MOVE_BACK, InputSetup.MOVE_RIGHT]:
				out.append({"t": pc_key(a), "tight": true})
			return out
		&"look":
			return [{"t": "MOUSE"}]
	var key: String = pc_key(action)
	if key == "" and (action == InputSetup.MELEE or action == InputSetup.HEAVY):
		# Tecla de espada: toque = ligero, mantener = pesado (InputSetup._update_slash).
		key = pc_key(InputSetup.SLASH)
		if action == InputSetup.HEAVY and mode == TAP:
			mode = HOLD
	return [_token(key, mode)]

static func _pad(action: StringName, mode: StringName) -> Array[Dictionary]:
	match action:
		&"move":
			return [{"t": "STICK IZQ"}]
		&"look":
			return [{"t": "STICK DER"}]
	var key: String = pad_key(action)
	if key == "" and action == InputSetup.QUICK_BOOST:
		return [_token(pad_key(InputSetup.SPRINT), DOUBLE)]
	if key == "" and action == InputSetup.GUARDIAN:
		var both: Array[Dictionary] = [{"t": pad_key(InputSetup.DESCEND)}, {"t": pad_key(InputSetup.TRANSFORM), "join": true}]
		return both
	if key == "" and action == InputSetup.HANGAR:
		return [_token(pad_key(InputSetup.PAUSE), TAP)]   # el hangar se abre desde la pausa
	return [_token(key, mode)]

static func _touch(action: StringName, mode: StringName, c: ChassisData, form: int) -> Array[Dictionary]:
	var moba: bool = Settings.touch_layout.is_moba()
	match action:
		&"move":
			return [{"t": "JOYSTICK"}]
		&"look":
			return [{"t": "ARRASTRAR"}]
		InputSetup.SPRINT:
			return [{"t": "JOYSTICK", "post": "al borde"}]
		InputSetup.QUICK_BOOST:
			return [_token(boost_label(c, form), DOUBLE)] if moba else [{"t": "BOOST"}]
		InputSetup.JUMP_ASCEND:
			return [_token("SUBIR" if flies(c, form) else "SALTO", mode)]
		InputSetup.DESCEND:
			return [_token("BAJAR" if flies(c, form) else "FRENO", mode)]
		InputSetup.FIRE_PRIMARY:
			return [_token("ATAQUE" if moba else "DISPARO", mode)]
		InputSetup.FIRE_SECONDARY:
			return [_token("CAÑÓN", mode)]
		InputSetup.SALVO:
			return [_token("SHURIKEN" if c != null and c.salvo_kind == ChassisData.SalvoKind.SHURIKENS else "SALVA", mode)]
		InputSetup.MELEE:
			return [_token("ESPADA", mode)]
		InputSetup.HEAVY:
			if moba:
				return [_token("ESPADA", HOLD if mode == TAP else mode)]
			return [_token("PESADO", mode)]
		InputSetup.SPECIAL:
			return [_token(special_short(c, form), mode)]
		InputSetup.BURST:
			return [_token(special_short(c, form) if not is_heli(c, form) else "BURST", HOLD)] if moba else [{"t": "BURST"}]
		InputSetup.LOCK_ON:
			return [_token("BLANCO" if moba else "FIJAR", mode)]
		InputSetup.TRANSFORM:
			return [_token(form_name(c, form).left(9) if moba else form_name(c, VEHICLE if form == ROBOT else ROBOT).left(10), mode)]
		InputSetup.GUARDIAN:
			if moba:
				return [_token(form_name(c, form).left(9), HOLD)]
			return [_token("FUSIÓN" if c != null and c.fusion_blade else third_short(c), TAP)]
		InputSetup.HANGAR:
			return [_token("HANGAR", mode)]
		InputSetup.VIEW:
			return [_token("CABINA", mode)]
		InputSetup.SWAP_ARMS:
			return [_token("EQUIPO", mode)]
		InputSetup.PAUSE:
			return [_token("II", mode)]
	return [_token(String(action).to_upper(), mode)]

# =====================================================================
# Nombres (también los usa TouchControls en sus botones)
# =====================================================================
static func flies(c: ChassisData, form: int) -> bool:
	return form == THIRD or (form == VEHICLE and c != null and c.vehicle_flies())

static func is_heli(c: ChassisData, form: int) -> bool:
	return form == THIRD and c != null and c.style == ChassisData.Style.M9

static func form_name(c: ChassisData, form: int) -> String:
	if form == ROBOT or c == null:
		return "ROBOT"
	return c.vehicle_name if form == VEHICLE else c.guardian_name

static func third_short(c: ChassisData) -> String:
	if c == null:
		return "GUARDIÁN"
	return "HELI" if c.guardian_name == "HELICÓPTERO" else c.guardian_name.left(9)

static func special_name(c: ChassisData, form: int) -> String:
	if c == null:
		return "Especial"
	if form == VEHICLE and c.vehicle_special_name != "":
		return c.vehicle_special_name
	return c.melee.special_name if c.melee != null else "Especial"

## Última palabra de la habilidad: es lo que dice el botón del celular.
static func special_short(c: ChassisData, form: int) -> String:
	var n: String = special_name(c, form)
	return n.get_slice(" ", n.get_slice_count(" ") - 1).to_upper().left(10)

static func boost_label(c: ChassisData, form: int) -> String:
	if flies(c, form):
		return "IMPULSO"
	return "TURBO" if form == VEHICLE else "BOOST"

# =====================================================================
# Panel de la partida: lo que se puede pulsar AHORA, según forma y robot
# =====================================================================
## Filas [secuencia, para qué sirve, id].
static func live_rows(c: ChassisData, form: int) -> Array:
	var fly: bool = flies(c, form)
	var heli: bool = is_heli(c, form)
	var out: Array = [[[[&"move", TAP]], "Volar" if fly else ("Conducir" if form == VEHICLE else "Moverse"), &"move"]]
	if fly:
		out.append([[[InputSetup.JUMP_ASCEND, HOLD]], "Subir", &"up"])
		out.append([[[InputSetup.DESCEND, HOLD]], "Bajar", &"down"])
		out.append([[[InputSetup.SPRINT, HOLD]], "Postcombustión", &"sprint"])
	else:
		out.append([[[InputSetup.SPRINT, HOLD]], "Turbo" if form == VEHICLE else "Correr deslizando", &"sprint"])
		out.append([[[InputSetup.JUMP_ASCEND, TAP]], "Saltar", &"jump"])
		if form == VEHICLE:
			out.append([[[InputSetup.DESCEND, HOLD]], "Freno de mano", &"brake"])
	out.append([[[InputSetup.QUICK_BOOST, TAP]], "Embestida con velocidad" if form == VEHICLE else "Esquivar", &"dash"])
	if form != VEHICLE and not heli:
		out.append([[[InputSetup.MELEE, TAP]], "Golpe ligero (combo)", &"melee"])
		out.append([[[InputSetup.HEAVY, TAP]], "Picado" if fly else "Golpe pesado", &"heavy"])
	if not heli:
		out.append([[[InputSetup.SPECIAL, TAP]], special_name(c, form), &"special"])
	if form != VEHICLE and not heli:
		out.append([[[InputSetup.SWAP_ARMS, TAP]], "Armas / espada y escudo", &"swap"])
	if c != null and c.can_transform:
		out.append([[[InputSetup.TRANSFORM, TAP]], "Pasar a " + _lower(form_name(c, VEHICLE if form == ROBOT else ROBOT)), &"transform"])
	if c != null and c.guardian_mode and form != THIRD:
		out.append([[[InputSetup.GUARDIAN, TAP]], "Pasar a " + _lower(c.guardian_name), &"guardian"])
	if c != null and c.fusion_blade and form == ROBOT:
		out.append([[[InputSetup.GUARDIAN, TAP]], "Fusión ígnea", &"guardian"])
	out.append([[[InputSetup.BURST, TAP]], "Full Burst (barra llena)", &"burst"])
	out.append([[[InputSetup.LOCK_ON, TAP]], "Fijar enemigo", &"lock"])
	out.append([[[InputSetup.VIEW, TAP]], "Vista de cabina", &"view"])
	out.append([[[InputSetup.PAUSE, TAP]], "Pausa y combos", &"pause"])
	return out

static func _lower(s: String) -> String:
	return s.to_lower()

# =====================================================================
# Pantalla COMBOS
# =====================================================================
## Movimiento: {cat, name, tag, seq, desc, stat}
static func moves(c: ChassisData) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	_basics(out, c)
	_combos(out, c)
	_specials(out, c)
	_forms(out, c)
	return out

static func _add(out: Array[Dictionary], cat: Cat, name: String, tag: String, seq: Array, desc: String, stat: String = "") -> void:
	out.append({"cat": cat, "name": name, "tag": tag, "seq": seq, "desc": desc, "stat": stat})

static func _basics(out: Array[Dictionary], c: ChassisData) -> void:
	var b: Cat = Cat.BASIC
	_add(out, b, "Moverse", "", [[&"move", TAP]], "Camina; tras los primeros pasos se desliza con sus propulsores.")
	_add(out, b, "Mirar y apuntar", "", [[&"look", TAP]], "Gira la cámara. Los disparos van a la mira.")
	_add(out, b, "Correr", "", [[InputSetup.SPRINT, HOLD]], "Se desliza a máxima velocidad.")
	_add(out, b, "Esquivar", "", [[InputSetup.QUICK_BOOST, TAP]], "Impulso rápido hacia donde te mueves.")
	_add(out, b, "Cortar con dash", "GASTA ENERGÍA", [[InputSetup.FIRE_SECONDARY, TAP], [InputSetup.QUICK_BOOST, TAP]],
		"Un dash justo tras el cañón acorta su recarga. También corta tus golpes de espada. Los robots ligeros lo hacen antes.")
	_add(out, b, "Saltar", "", [[InputSetup.JUMP_ASCEND, TAP]], "Salto. Mantenido, los propulsores te elevan mientras quede energía. Si caes sin energía, el robot se clava un momento.")
	_add(out, b, "Ráfaga", "", [[InputSetup.FIRE_PRIMARY, HOLD]],
		"Miniguns en ambos brazos." if c.dual_primary else "Disparo rápido. Sube la Temperatura.")
	_add(out, b, "Fuego doble", "", [[InputSetup.FIRE_PRIMARY, HOLD], [InputSetup.FIRE_SECONDARY, HOLD]],
		"Los dos brazos disparan a la vez, con más calor y dispersión. En celular entra solo al mantener ATAQUE.")
	_add(out, b, "Artillería" if c.heavy_artillery else "Cañón", "", [[InputSetup.FIRE_SECONDARY, TAP]], "Disparo pesado con daño en área.")
	if c.salvo_kind == ChassisData.SalvoKind.SHURIKENS:
		_add(out, b, "Salva de shurikens", "", [[InputSetup.SALVO, TAP]], "Seis shurikens: en abanico, o directos al enemigo fijado.")
	else:
		_add(out, b, "Salva de misiles", "", [[InputSetup.SALVO, TAP]],
			"%d misiles que caen sobre el enemigo fijado o la zona que miras." % int(c.stats.get("salvo_count", 8)))
	_add(out, b, "Fijación múltiple", "", [[InputSetup.SALVO, HOLD]], "Mantén la salva para marcar enemigos. Al soltar, cada misil va al suyo.")
	_add(out, b, "Cambiar de equipo", "", [[InputSetup.SWAP_ARMS, TAP]], "Alterna entre un arma en cada brazo y espada con escudo.")
	_add(out, b, "Cortar", "ESPADA Y ESCUDO", [[InputSetup.FIRE_PRIMARY, TAP]], "Golpe ligero. Mantenido, golpe pesado que se carga.")
	_add(out, b, "Cubrirse", "ESPADA Y ESCUDO", [[InputSetup.FIRE_SECONDARY, HOLD]],
		"Para lo que viene de frente. Súbelo justo antes del impacto para devolver el disparo. Al bajarlo suelta lo absorbido.")
	_add(out, b, "Vista de cabina", "", [[InputSetup.VIEW, TAP]], "Alterna entre la cámara exterior y la cabina del piloto.")
	_add(out, b, "Purga térmica", "TEMPERATURA 75 %", [[InputSetup.SALVO, TAP]],
		"Con el arma caliente, la salva suelta todo el calor en una onda que daña alrededor.")
	_add(out, b, "Fijar enemigo", "", [[InputSetup.LOCK_ON, TAP]], "La cámara y los misiles lo siguen. Pulsa otra vez para soltarlo.")
	_add(out, b, "Hangar", "ENTRE OLEADAS", [[InputSetup.HANGAR, TAP]], "Cambia de robot y revisa tus piezas.")
	_add(out, b, "Pausa", "", [[InputSetup.PAUSE, TAP]], "Aquí cambias de robot y están los ajustes y esta lista.")

static func _combos(out: Array[Dictionary], c: ChassisData) -> void:
	var m: MeleeData = c.melee
	if m == null:
		return
	var k: Cat = Cat.COMBO
	var light: Array = []
	var names: PackedStringArray = []
	for s: MeleeStep in m.combo:
		light.append([InputSetup.MELEE, TAP])
		names.append(s.name)
	_add(out, k, "Combo ligero", "", light, " > ".join(names), _dmg(m.combo))
	# El pesado cambia según los ligeros que llevas (MeleeSystem.resolve).
	if m.heavy_step != null:
		_add(out, k, m.heavy_step.name, "", [[InputSetup.HEAVY, TAP]], "Golpe pesado sin combo previo. Sale al soltar.", _dmg([m.heavy_step]))
	if m.charged_step != null:
		_add(out, k, m.charged_step.name, "EN EL SUELO", [[InputSetup.HEAVY, CHARGE]],
			"Sale al soltar, o solo al llegar al máximo. Carga completa: ×%s de daño." % _num(m.charge_damage[m.charge_damage.size() - 1]), _dmg([m.charged_step]))
	if m.launcher_step != null:
		_add(out, k, m.launcher_step.name, "", [[InputSetup.MELEE, TAP], [InputSetup.HEAVY, TAP]],
			"Eleva al enemigo y subes con él: sigue con el combo aéreo.", _dmg([m.launcher_step]))
	if m.finisher_step != null:
		_add(out, k, m.finisher_step.name, "", [[InputSetup.MELEE, TAP], [InputSetup.MELEE, TAP], [InputSetup.MELEE, TAP], [InputSetup.HEAVY, TAP]],
			"Cierra el combo con daño en área y mucha ruptura.", _dmg([m.finisher_step]))
	_add(out, k, "Disparo a quemarropa", "TRAS CONECTAR UN GOLPE", [[InputSetup.MELEE, TAP], [InputSetup.FIRE_PRIMARY, TAP], [InputSetup.MELEE, TAP]],
		"Ráfaga al mismo enemigo, o cañón. El siguiente ligero sigue el combo donde iba. La salva también se lanza sin cortarlo.")
	if not m.aerial_combo.is_empty():
		var air: Array = [[InputSetup.JUMP_ASCEND, TAP]]
		for s: MeleeStep in m.aerial_combo:
			air.append([InputSetup.MELEE, TAP])
		_add(out, k, "Combo aéreo", "EN EL AIRE", air, "%d golpes sin tocar el suelo." % m.aerial_combo.size(), _dmg(m.aerial_combo))
	if m.plunge_step != null:
		_add(out, k, m.plunge_step.name, "EN EL AIRE", [[InputSetup.JUMP_ASCEND, TAP], [InputSetup.HEAVY, TAP]],
			"Cae en vertical y explota al tocar el suelo.", _dmg([m.plunge_step]))
		_add(out, k, "Cadena aérea", "EN EL AIRE, CON ENEMIGOS CERCA",
			[[InputSetup.QUICK_BOOST, TAP], [InputSetup.FIRE_SECONDARY, TAP], [InputSetup.QUICK_BOOST, TAP], [InputSetup.SALVO, TAP], [InputSetup.HEAVY, TAP]],
			"Alterna acciones sin tocar el suelo: cada una devuelve energía y adelanta tu habilidad. Cierra con la caída: hasta ×%s." % _num(AirChain.FINISH_MAX))

static func _specials(out: Array[Dictionary], c: ChassisData) -> void:
	var k: Cat = Cat.SPECIAL
	var m: MeleeData = c.melee
	if m != null:
		var st: String = "%s · recarga %s s · %d EN" % [_dmg([m.special_step]), _num(m.special_cooldown), int(m.special_energy)] \
			if m.special != MeleeData.Special.BERSERKER and m.special_step != null \
			else "Recarga %s s · %d EN" % [_num(m.special_cooldown), int(m.special_energy)]
		var tag: String = "ROBOT"
		if c.guardian_mode and c.style != ChassisData.Style.M9:
			tag = "ROBOT Y " + c.guardian_name
		_add(out, k, m.special_name, tag, [[InputSetup.SPECIAL, TAP, ROBOT]], String(HangarScreen.SPECIAL_DESC.get(m.special, "")) + " Encadena golpes distintos y arranca piezas para cargarla: hasta +75 % de daño.", st)
	if c.can_transform and c.vehicle_special != ChassisData.VehicleSpecial.NONE:
		_add(out, k, c.vehicle_special_name, c.vehicle_name, [[InputSetup.SPECIAL, TAP, VEHICLE]], String(HangarScreen.VEHICLE_DESC.get(c.vehicle_special, "")),
			"Daño %d · recarga %s s · %d EN" % [int(c.vehicle_special_damage), _num(c.vehicle_special_cooldown), int(c.vehicle_special_energy)])
	if c.fusion_blade:
		_add(out, k, "Fusión ígnea", "ROBOT", [[InputSetup.GUARDIAN, TAP, ROBOT]],
			"Enciende la hoja: más daño, ruptura y alcance, pero sube la Temperatura. Pulsa otra vez para apagarla.")
	if c.can_transform:
		_add(out, k, "Embestida con estela", c.vehicle_name, [[InputSetup.QUICK_BOOST, TAP, VEHICLE]],
			"Esquiva a más de la mitad de tu velocidad máxima: barres y lanzas a los enemigos del frente.")
	_add(out, k, "Full Burst", "BARRA AL 100 %", [[InputSetup.BURST, TAP, ROBOT]],
		"Todo el arsenal: eres invulnerable mientras lanzas cuatro salvas y una explosión final.")

static func _forms(out: Array[Dictionary], c: ChassisData) -> void:
	var k: Cat = Cat.FORM
	if not c.can_transform:
		return
	var v: String = _lower(c.vehicle_name)
	_add(out, k, "Robot a " + v, "ROBOT", [[InputSetup.TRANSFORM, TAP, ROBOT]], "El cuerpo se pliega y forma el vehículo.")
	_add(out, k, v.capitalize() + " a robot", c.vehicle_name, [[InputSetup.TRANSFORM, TAP, VEHICLE]], "Se despliega donde estés, también en movimiento.")
	if c.guardian_mode:
		var g: String = _lower(c.guardian_name)
		_add(out, k, "Pasar a " + g, "ROBOT O " + c.vehicle_name, [[InputSetup.GUARDIAN, TAP, ROBOT]],
			"Vuela bajo con miniguns, artillería y misiles. Sin espadas." if c.style == ChassisData.Style.M9
			else "Vuela bajo y conserva la espada y las armas.")
		_add(out, k, g.capitalize() + " a robot", c.guardian_name, [[InputSetup.TRANSFORM, TAP, THIRD]], "Vuelve a pie.")
	if c.vehicle_flies() or c.guardian_mode:
		var tag: String = c.vehicle_name if c.vehicle_flies() else c.guardian_name
		if c.vehicle_flies() and c.guardian_mode:
			tag += " Y " + c.guardian_name
		var f: int = VEHICLE if c.vehicle_flies() else THIRD
		_add(out, k, "Subir", tag, [[InputSetup.JUMP_ASCEND, HOLD, f]], "Gana altura. Gasta energía.")
		_add(out, k, "Bajar", tag, [[InputSetup.DESCEND, HOLD, f]], "Pierde altura.")
	if not c.vehicle_flies():
		_add(out, k, "Turbo", c.vehicle_name, [[InputSetup.SPRINT, HOLD, VEHICLE]], "Velocidad máxima. Atropella a los zombis.")
		_add(out, k, "Freno de mano", c.vehicle_name, [[InputSetup.DESCEND, HOLD, VEHICLE]], "Derrapa para girar cerrado.")

static func _dmg(steps: Array) -> String:
	var p: PackedStringArray = []
	for s: MeleeStep in steps:
		if s != null:
			p.append(str(int(round(s.damage))))
	return "Daño " + " + ".join(p)

static func _num(x: float) -> String:
	return (str(int(x)) if is_equal_approx(x, round(x)) else "%.1f" % x).replace(".", ",")

# =====================================================================
# Guía de botones del celular
# =====================================================================
static func touch_help(id: StringName, c: ChassisData, form: int) -> String:
	var fly: bool = flies(c, form)
	match id:
		&"fire":
			return "Mantén: ráfaga. Un toque con enemigo cerca: espada" if Settings.touch_layout.is_moba() and form != VEHICLE else "Mantén para ráfaga"
		&"melee", &"melee_air":
			return "Toque: combo. Mantener: golpe pesado"
		&"heavy":
			return "Golpe pesado. Mantener: lo carga"
		&"view":
			return "Entra y sale de la cabina"
		&"swap":
			return "Cambia entre armas y espada con escudo"
		&"shield":
			return "Mantén para cubrirte de frente"
		&"cannon":
			return "Disparo pesado. Arrastra para apuntar" if Settings.touch_layout.is_moba() else "Disparo pesado"
		&"salvo":
			return "Shurikens" if c != null and c.salvo_kind == ChassisData.SalvoKind.SHURIKENS else "Misiles al enemigo fijado"
		&"boost":
			if not Settings.touch_layout.is_moba():
				return "Impulso para esquivar"
			return "Dos toques: impulso. Mantener en caza: turbo" if fly else "Dos toques: esquivar. Mantener: correr"
		&"special":
			return special_name(c, form) + (". Mantener con la barra llena: Full Burst" if Settings.touch_layout.is_moba() else "")
		&"burst":
			return "Full Burst"
		&"lock":
			return "Fija al enemigo. Otro toque: el siguiente" if Settings.touch_layout.is_moba() else "Fija al enemigo"
		&"vertical", &"jump":
			return "Mantén para subir" if fly else "Salta. Mantenido, te eleva"
		&"descend":
			return "Mantén para bajar" if fly else "Freno de mano"
		&"transform":
			return "Toque: cambia de forma. Mantener: elige cuál" if Settings.touch_layout.is_moba() else "Cambia de forma"
		&"guardian":
			return "Enciende o apaga la fusión" if c != null and c.fusion_blade else "Pasa a la tercera forma"
		&"hangar":
			return "Cambia de robot entre oleadas"
		&"pause":
			return "Pausa, ajustes y combos"
		&"joystick":
			return "Mueve al robot. Al borde: corre"
		&"look":
			return "Arrastra en este lado para mirar"
	return ""
