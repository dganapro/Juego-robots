class_name NetInput
extends MechaInput
## Entrada de un jugador REMOTO, en el anfitrión. El cliente manda cada tick un
## paquete con lo que tiene pulsado y el anfitrión lo aplica aquí: los estados,
## armas y espada del mecha la leen igual que la de un mando local.
##
## Paquete (Array): [seq, botones (bits), contadores de pulsación (PackedByteArray),
##                   mover x, mover y, yaw de cámara, pitch de cámara, banderas]
## Los toques cortos no se pierden aunque se caiga un paquete: cada botón lleva un
## contador de pulsaciones (0-255, da la vuelta) y el anfitrión compara contadores.

## Botones que viajan por red (orden fijo: índice de bit y de contador).
const BUTTONS: Array[StringName] = [&"fire_primary", &"fire_secondary", &"jump_ascend", &"descend",
	&"quick_boost", &"sprint", &"transform", &"lock_on", &"melee", &"special", &"heavy",
	&"burst", &"guardian", &"salvo", &"swap_arms"]
const FLAG_TOUCH_SPRINT: int = 1

var move: Vector2 = Vector2.ZERO
var cam_yaw: float = 0.0
var cam_pitch: float = 0.0
var touch_sprint: bool = false
## Paquetes aceptados y último número de secuencia (diagnóstico y pruebas).
var packets: int = 0
var last_seq: int = -1
var has_packet: bool = false

var _held: int = 0
var _cnt: PackedByteArray = PackedByteArray()
var _seen: PackedByteArray = PackedByteArray()
var _jp: Dictionary[StringName, bool] = {}
var _jp_frame: int = -1
var _sprint_tap_ms: int = -100000
var _dash: bool = false

func _init(p_index: int = 0) -> void:
	super(0, p_index)   # device >= 0: nunca lee el Input de este equipo
	_cnt.resize(BUTTONS.size())
	_seen.resize(BUTTONS.size())

func uses_mouse() -> bool:
	return false

## Aplica un paquete del cliente. Devuelve false si es viejo o está mal formado.
func apply_packet(p: Array) -> bool:
	if p.size() < 8:
		return false
	var seq: int = int(p[0])
	# Secuencia de 16 bits con vuelta: se aceptan los que avanzan menos de media vuelta.
	if last_seq >= 0 and ((seq - last_seq) & 0xFFFF) >= 0x8000:
		return false
	var counters: PackedByteArray = p[2] if p[2] is PackedByteArray else PackedByteArray()
	if counters.size() != BUTTONS.size():
		return false
	if not has_packet:
		_seen = counters.duplicate()   # lo pulsado antes de conectar no cuenta
	last_seq = seq
	_held = int(p[1])
	_cnt = counters
	move = Vector2(float(p[3]), float(p[4])).limit_length(1.0)
	cam_yaw = float(p[5])
	cam_pitch = float(p[6])
	touch_sprint = (int(p[7]) & FLAG_TOUCH_SPRINT) != 0
	packets += 1
	has_packet = true
	return true

func strength(action: StringName) -> float:
	if not enabled:
		return 0.0
	match action:
		InputSetup.MOVE_LEFT:
			return maxf(-move.x, 0.0)
		InputSetup.MOVE_RIGHT:
			return maxf(move.x, 0.0)
		InputSetup.MOVE_FORWARD:
			return maxf(-move.y, 0.0)
		InputSetup.MOVE_BACK:
			return maxf(move.y, 0.0)
	var i: int = BUTTONS.find(action)
	if i < 0:
		return 0.0
	return 1.0 if (_held >> i) & 1 else 0.0

func move_vector() -> Vector2:
	return move if enabled else Vector2.ZERO

func look_vector() -> Vector2:
	return Vector2.ZERO

func just_pressed(action: StringName) -> bool:
	if not enabled:
		return false
	_update_jp()
	if action == &"quick_boost" and _dash:
		return true
	return _jp.get(action, false)

func poll() -> void:
	_update_jp()

## Flancos de este tick de física: contador nuevo > contador visto.
func _update_jp() -> void:
	var f: int = Engine.get_physics_frames()
	if f == _jp_frame:
		return
	_jp_frame = f
	_jp.clear()
	_dash = false
	for i: int in BUTTONS.size():
		var n: int = (_cnt[i] - _seen[i]) & 0xFF
		if n == 0:
			continue
		_jp[BUTTONS[i]] = true
		if BUTTONS[i] == &"sprint":
			# Doble toque de correr = dash (mismas reglas que MechaInput).
			var now: int = Time.get_ticks_msec()
			if n >= 2 or now - _sprint_tap_ms <= int(DOUBLE_TAP_S * 1000.0):
				_dash = true
				_sprint_tap_ms = -100000
			else:
				_sprint_tap_ms = now
	_seen = _cnt.duplicate()

# =====================================================================
# Lado cliente: arma el paquete con la entrada local
# =====================================================================
## Lleva la cuenta de pulsaciones locales (llamar una vez por tick de física).
class Sender:
	extends RefCounted
	var seq: int = 0
	var counters: PackedByteArray = PackedByteArray()

	func _init() -> void:
		counters.resize(NetInput.BUTTONS.size())

	## src: entrada local (teclado/mouse/mando/táctil). blocked = menú abierto.
	func build(src: MechaInput, yaw: float, pitch: float, p_touch_sprint: bool, blocked: bool) -> Array:
		var held: int = 0
		var mv := Vector2.ZERO
		if not blocked and src != null and src.enabled:
			for i: int in NetInput.BUTTONS.size():
				var a: StringName = NetInput.BUTTONS[i]
				if src.pressed(a):
					held |= 1 << i
				if src.device < 0 and Input.is_action_just_pressed(a):
					counters[i] = (counters[i] + 1) & 0xFF
			mv = src.move_vector()
		seq = (seq + 1) & 0xFFFF
		var flags: int = NetInput.FLAG_TOUCH_SPRINT if (p_touch_sprint and not blocked) else 0
		return [seq, held, counters.duplicate(), mv.x, mv.y, yaw, pitch, flags]
