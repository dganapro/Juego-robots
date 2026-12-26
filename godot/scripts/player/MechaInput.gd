class_name MechaInput
extends RefCounted
## Fuente de entrada de UN jugador. Separa "quién controla" de "qué hace el mecha":
##   · device = -1 → teclado + mouse (y cualquier mando, para jugar solo).
##   · device >= 0 → SOLO ese mando (cooperativo local: un mando por jugador).
##   · enabled = false → sin entrada (IA, jugador remoto o menú abierto).
## En red, el anfitrión usaría una subclase que aplica la entrada recibida por RPC.
## Todos los estados, armas y la cámara leen la entrada desde aquí, nunca desde Input.

var device: int = -1
var enabled: bool = true
var player_index: int = 0

var _pressed: Dictionary[StringName, bool] = {}
var _prev: Dictionary[StringName, bool] = {}
var _frame: int = -1

const DEADZONE: float = 0.2
## Doble toque de correr (Shift / B) dentro de esta ventana = dash.
const DOUBLE_TAP_S: float = 0.3

var _sprint_last_ms: int = -100000
var _sprint_frame: int = -1
var _dash_frame: int = -1

func _init(p_device: int = -1, p_index: int = 0) -> void:
	device = p_device
	player_index = p_index

func uses_mouse() -> bool:
	return device < 0

func strength(action: StringName) -> float:
	if not enabled:
		return 0.0
	if device < 0:
		return Input.get_action_strength(action)
	var m: Array = InputSetup.JOY_MAP.get(action, [])
	if m.is_empty():
		return 0.0
	if m[0] == "b":
		return 1.0 if Input.is_joy_button_pressed(device, m[1]) else 0.0
	var v: float = Input.get_joy_axis(device, m[1]) * float(m[2])
	return v if v > DEADZONE else 0.0

func pressed(action: StringName) -> bool:
	return strength(action) > 0.5

## Pulsado en este tick de física.
## Teclado/mouse: usa el registro de Godot, que no pierde toques muy cortos
## (pulsar y soltar entre dos ticks). Mando propio: flanco calculado por jugador.
func just_pressed(action: StringName) -> bool:
	if not enabled:
		return false
	if action == &"quick_boost":
		_update_sprint_tap()
		if _dash_frame == Engine.get_physics_frames():
			return true
	if device < 0:
		return Input.is_action_just_pressed(action)
	_update_edges()
	return _pressed.get(action, false) and not _prev.get(action, false)

## Mantener Shift / B = correr rápido.
func sprint_held() -> bool:
	return pressed(&"sprint")

## Detecta el doble toque de correr una vez por tick de física.
func _update_sprint_tap() -> void:
	var f: int = Engine.get_physics_frames()
	if f == _sprint_frame:
		return
	_sprint_frame = f
	if not enabled:
		return
	var jp: bool
	if device < 0:
		jp = Input.is_action_just_pressed(&"sprint")
	else:
		_update_edges()
		jp = _pressed.get(&"sprint", false) and not _prev.get(&"sprint", false)
	if not jp:
		return
	var now: int = Time.get_ticks_msec()
	if now - _sprint_last_ms <= int(DOUBLE_TAP_S * 1000.0):
		_dash_frame = f
		_sprint_last_ms = -100000
	else:
		_sprint_last_ms = now

func vector(neg_x: StringName, pos_x: StringName, neg_y: StringName, pos_y: StringName) -> Vector2:
	var v := Vector2(strength(pos_x) - strength(neg_x), strength(pos_y) - strength(neg_y))
	return v.limit_length(1.0)

func move_vector() -> Vector2:
	return vector(InputSetup.MOVE_LEFT, InputSetup.MOVE_RIGHT, InputSetup.MOVE_FORWARD, InputSetup.MOVE_BACK)

func look_vector() -> Vector2:
	return vector(InputSetup.LOOK_LEFT, InputSetup.LOOK_RIGHT, InputSetup.LOOK_UP, InputSetup.LOOK_DOWN)

const EDGE_ACTIONS: Array[StringName] = [&"quick_boost", &"transform", &"jump_ascend", &"lock_on", &"melee", &"special", &"heavy", &"burst", &"guardian",
	&"hangar", &"sprint", &"pick_1", &"pick_2", &"pick_3", &"pick_4", &"fire_secondary", &"salvo", &"swap_arms", &"view"]

## Llamar una vez por tick de física (MechaController lo hace) antes de leer flancos.
func poll() -> void:
	_update_edges()

func _update_edges() -> void:
	var f: int = Engine.get_physics_frames()
	if f == _frame:
		return
	_frame = f
	_prev = _pressed.duplicate()
	for a: StringName in EDGE_ACTIONS:
		_pressed[a] = pressed(a)
