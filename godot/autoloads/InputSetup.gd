extends Node
## Registra el Input Map por código al iniciar el juego (Autoload "InputSetup").
## Ventaja: las acciones viven en un archivo versionado en Git y no hay que
## configurarlas a mano en Proyecto → Configuración del proyecto → Mapa de entrada.
## Todos los scripts del proyecto deben usar SOLO las constantes de abajo.

# --- Nombres de acciones (usar siempre estas constantes) ---
const MOVE_FORWARD: StringName = &"move_forward"
const MOVE_BACK: StringName = &"move_back"
const MOVE_LEFT: StringName = &"move_left"
const MOVE_RIGHT: StringName = &"move_right"
const LOOK_LEFT: StringName = &"look_left"
const LOOK_RIGHT: StringName = &"look_right"
const LOOK_UP: StringName = &"look_up"
const LOOK_DOWN: StringName = &"look_down"
const JUMP_ASCEND: StringName = &"jump_ascend"      # salto en tierra / ascenso en vuelo
const DESCEND: StringName = &"descend"              # descenso en vuelo
const QUICK_BOOST: StringName = &"quick_boost"
## Correr rápido (mantener Shift / B). Dos toques seguidos = dash, igual que C (QUICK_BOOST, ver MechaInput).
const SPRINT: StringName = &"sprint"
const TRANSFORM: StringName = &"transform"
const FIRE_PRIMARY: StringName = &"fire_primary"
const FIRE_SECONDARY: StringName = &"fire_secondary"
const LOCK_ON: StringName = &"lock_on"
const TOGGLE_MOUSE: StringName = &"toggle_mouse"    # liberar/capturar el mouse (F2; Esc ahora pausa)
const PAUSE: StringName = &"pause"                  # menú de pausa (Esc / Start / botón II táctil)
const MELEE: StringName = &"melee"                  # espada: combo
const SPECIAL: StringName = &"special"              # habilidad de firma del chasis
const HEAVY: StringName = &"heavy"                  # golpe pesado (mantener = cargado)
## Tecla de espada en PC (F): toque = MELEE, mantener = HEAVY. Nadie más la lee: _update_slash la traduce.
const SLASH: StringName = &"slash"
const BURST: StringName = &"burst"                  # Full Burst (barra llena)
const GUARDIAN: StringName = &"guardian"            # GV-3: modo Guardián (también LB + transformar)
const HANGAR: StringName = &"hangar"                # abrir el hangar (cambiar de chasis)
const PICK_1: StringName = &"pick_1"                # elegir carta/chasis 1..4
const PICK_2: StringName = &"pick_2"
const PICK_3: StringName = &"pick_3"
const PICK_4: StringName = &"pick_4"
const PICK_5: StringName = &"pick_5"
const SALVO: StringName = &"salvo"                  # salva aérea · con Temperatura ≥ 75 % = purga térmica

const SWAP_ARMS: StringName = &"swap_arms"          # dos armas ↔ espada y escudo
const VIEW: StringName = &"view"                    # tercera persona ↔ cabina

## Mapa de joystick por acción para los jugadores con mando propio (cooperativo).
## MechaInput lo usa para leer SOLO el mando de cada jugador (Input.* mezcla todos).
## Botón: ["b", JoyButton] · Eje: ["a", JoyAxis, dirección]
const JOY_MAP: Dictionary = {
	&"move_forward": ["a", JOY_AXIS_LEFT_Y, -1.0], &"move_back": ["a", JOY_AXIS_LEFT_Y, 1.0],
	&"move_left": ["a", JOY_AXIS_LEFT_X, -1.0], &"move_right": ["a", JOY_AXIS_LEFT_X, 1.0],
	&"look_left": ["a", JOY_AXIS_RIGHT_X, -1.0], &"look_right": ["a", JOY_AXIS_RIGHT_X, 1.0],
	&"look_up": ["a", JOY_AXIS_RIGHT_Y, -1.0], &"look_down": ["a", JOY_AXIS_RIGHT_Y, 1.0],
	&"jump_ascend": ["b", JOY_BUTTON_A], &"descend": ["b", JOY_BUTTON_LEFT_SHOULDER],
	&"sprint": ["b", JOY_BUTTON_B], &"transform": ["b", JOY_BUTTON_LEFT_STICK],
	&"heavy": ["b", JOY_BUTTON_Y], &"burst": ["b", JOY_BUTTON_BACK],
	&"fire_primary": ["a", JOY_AXIS_TRIGGER_RIGHT, 1.0], &"fire_secondary": ["a", JOY_AXIS_TRIGGER_LEFT, 1.0],
	&"lock_on": ["b", JOY_BUTTON_RIGHT_STICK], &"melee": ["b", JOY_BUTTON_X],
	&"special": ["b", JOY_BUTTON_RIGHT_SHOULDER], &"pause": ["b", JOY_BUTTON_START],
	&"pick_1": ["b", JOY_BUTTON_DPAD_LEFT], &"pick_2": ["b", JOY_BUTTON_DPAD_UP],
	&"pick_3": ["b", JOY_BUTTON_DPAD_RIGHT], &"pick_4": ["b", JOY_BUTTON_DPAD_DOWN],
	# Cruceta ↑ = salva en combate (entre oleadas, con el hangar abierto, elige carta 2).
	&"salvo": ["b", JOY_BUTTON_DPAD_UP],
	&"swap_arms": ["b", JOY_BUTTON_DPAD_DOWN], &"view": ["b", JOY_BUTTON_DPAD_RIGHT],
}

const STICK_DEADZONE: float = 0.2
const TRIGGER_DEADZONE: float = 0.3
## Mantener F este tiempo (s) = golpe pesado; soltar antes = golpe ligero.
const SLASH_HOLD_S: float = 0.22
## Ticks que queda pulsado el golpe ligero tras un toque.
const SLASH_TAP_TICKS: int = 2

var _slash_t: float = -1.0      # s con F mantenida (-1 = sin pulsar)
var _slash_heavy: bool = false  # F ya se convirtió en golpe pesado
var _slash_tap: int = 0         # ticks que faltan para soltar el ligero

func _enter_tree() -> void:
	process_physics_priority = -100   # antes que la red (-20) y los mechas (0)
	# Movimiento: WASD + stick izquierdo
	_define(MOVE_FORWARD, STICK_DEADZONE, [_key(KEY_W), _axis(JOY_AXIS_LEFT_Y, -1.0)])
	_define(MOVE_BACK, STICK_DEADZONE, [_key(KEY_S), _axis(JOY_AXIS_LEFT_Y, 1.0)])
	_define(MOVE_LEFT, STICK_DEADZONE, [_key(KEY_A), _axis(JOY_AXIS_LEFT_X, -1.0)])
	_define(MOVE_RIGHT, STICK_DEADZONE, [_key(KEY_D), _axis(JOY_AXIS_LEFT_X, 1.0)])
	# Cámara: stick derecho y flechas (el mouse se lee directo en CameraRig)
	# Flechas: alternativa al mouse (útil en navegador si no se puede capturar el puntero)
	_define(LOOK_LEFT, STICK_DEADZONE, [_axis(JOY_AXIS_RIGHT_X, -1.0), _key(KEY_LEFT)])
	_define(LOOK_RIGHT, STICK_DEADZONE, [_axis(JOY_AXIS_RIGHT_X, 1.0), _key(KEY_RIGHT)])
	_define(LOOK_UP, STICK_DEADZONE, [_axis(JOY_AXIS_RIGHT_Y, -1.0), _key(KEY_UP)])
	_define(LOOK_DOWN, STICK_DEADZONE, [_axis(JOY_AXIS_RIGHT_Y, 1.0), _key(KEY_DOWN)])
	# Movilidad
	_define(JUMP_ASCEND, 0.5, [_key(KEY_SPACE), _button(JOY_BUTTON_A)])
	# Bajar / freno de mano = Z. Ctrl solo en el .exe: en el navegador Ctrl + W (bajar
	# avanzando) cierra la pestaña y la página no puede impedirlo.
	var descend: Array[InputEvent] = [_key(KEY_Z), _button(JOY_BUTTON_LEFT_SHOULDER)]
	if not OS.has_feature("web"):
		descend.append(_key(KEY_CTRL))
	_define(DESCEND, 0.5, descend)
	# Shift / B: mantener = correr rápido; doble toque = dash.
	# C = dash directo con una sola pulsación (en mando sigue siendo B ×2).
	_define(SPRINT, 0.5, [_key(KEY_SHIFT), _button(JOY_BUTTON_B)])
	_define(QUICK_BOOST, 0.5, [_key(KEY_C)])
	_define(TRANSFORM, 0.5, [_key(KEY_Q), _button(JOY_BUTTON_LEFT_STICK)])
	# Combate
	_define(FIRE_PRIMARY, TRIGGER_DEADZONE, [_mouse(MOUSE_BUTTON_LEFT), _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)])
	_define(FIRE_SECONDARY, TRIGGER_DEADZONE, [_mouse(MOUSE_BUTTON_RIGHT), _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)])
	_define(LOCK_ON, 0.5, [_mouse(MOUSE_BUTTON_MIDDLE), _key(KEY_E), _button(JOY_BUTTON_RIGHT_STICK)])
	_define(SLASH, 0.5, [_key(KEY_F), _mouse(MOUSE_BUTTON_XBUTTON1)])
	_define(MELEE, 0.5, [_button(JOY_BUTTON_X)])
	_define(SPECIAL, 0.5, [_key(KEY_R), _mouse(MOUSE_BUTTON_XBUTTON2), _button(JOY_BUTTON_RIGHT_SHOULDER)])
	_define(HEAVY, 0.5, [_button(JOY_BUTTON_Y)])
	_define(BURST, 0.5, [_key(KEY_V), _button(JOY_BUTTON_BACK)])
	_define(GUARDIAN, 0.5, [_key(KEY_T)])
	# Sistema
	_define(TOGGLE_MOUSE, 0.5, [_key(KEY_F2)])
	_define(PAUSE, 0.5, [_key(KEY_ESCAPE), _key(KEY_P), _button(JOY_BUTTON_START)])
	# Hangar: H en teclado; con mando se abre desde el menú de pausa (Start).
	_define(HANGAR, 0.5, [_key(KEY_H)])
	_define(PICK_1, 0.5, [_key(KEY_1), _button(JOY_BUTTON_DPAD_LEFT)])
	_define(PICK_2, 0.5, [_key(KEY_2), _button(JOY_BUTTON_DPAD_UP)])
	_define(PICK_3, 0.5, [_key(KEY_3), _button(JOY_BUTTON_DPAD_RIGHT)])
	_define(PICK_4, 0.5, [_key(KEY_4), _button(JOY_BUTTON_DPAD_DOWN)])
	_define(PICK_5, 0.5, [_key(KEY_5)])
	_define(SALVO, 0.5, [_key(KEY_X), _button(JOY_BUTTON_DPAD_UP)])
	_define(SWAP_ARMS, 0.5, [_key(KEY_G), _button(JOY_BUTTON_DPAD_DOWN)])
	_define(VIEW, 0.5, [_key(KEY_B), _button(JOY_BUTTON_DPAD_RIGHT)])
	_bind_menu_pad()

## Godot no asigna A ni B a los menús: sin esto, con mando no se podía elegir
## robot en el hangar ni pulsar los botones de la pausa.
func _bind_menu_pad() -> void:
	InputMap.action_add_event(&"ui_accept", _button(JOY_BUTTON_A))
	InputMap.action_add_event(&"ui_cancel", _button(JOY_BUTTON_B))

func _physics_process(delta: float) -> void:
	_update_slash(delta)

## F: el ligero sale al soltar y el pesado al cumplirse SLASH_HOLD_S; seguir
## manteniendo lo carga y soltar lo ejecuta (igual que Y en el mando).
func _update_slash(delta: float) -> void:
	if _slash_tap > 0:
		_slash_tap -= 1
		if _slash_tap == 0:
			Input.action_release(MELEE)
	if Input.is_action_just_pressed(SLASH):
		_slash_t = 0.0
	if _slash_t < 0.0:
		return
	if Input.is_action_pressed(SLASH):
		_slash_t += delta
		if not _slash_heavy and _slash_t >= SLASH_HOLD_S:
			_slash_heavy = true
			Input.action_press(HEAVY)
		return
	if _slash_heavy:
		Input.action_release(HEAVY)
	else:
		Input.action_press(MELEE)
		_slash_tap = SLASH_TAP_TICKS
	_slash_t = -1.0
	_slash_heavy = false

## Al pausar se olvida la pulsación: no debe salir un golpe al volver.
func _notification(what: int) -> void:
	if what != NOTIFICATION_PAUSED:
		return
	if _slash_heavy:
		Input.action_release(HEAVY)
	if _slash_tap > 0:
		Input.action_release(MELEE)
	_slash_t = -1.0
	_slash_heavy = false
	_slash_tap = 0

## Crea (o reemplaza) una acción con sus eventos. Reemplazar garantiza que
## este archivo sea la única fuente de verdad aunque el editor tenga otra config.
func _define(action: StringName, deadzone: float, events: Array[InputEvent]) -> void:
	if InputMap.has_action(action):
		InputMap.erase_action(action)
	InputMap.add_action(action, deadzone)
	for ev: InputEvent in events:
		InputMap.action_add_event(action, ev)

func _key(code: Key) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = code  # físico: funciona igual en teclado español o inglés
	return ev

func _mouse(button: MouseButton) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	return ev

func _button(button: JoyButton) -> InputEventJoypadButton:
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	ev.device = -1  # cualquier joystick
	return ev

func _axis(axis: JoyAxis, direction: float) -> InputEventJoypadMotion:
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = direction
	ev.device = -1
	return ev
