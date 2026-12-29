class_name TutorialCoach
extends Control
## Tutorial del nivel 1: cuatro acciones durante la oleada 1, sin detener la partida.
## Se marcan en cualquier orden, con los botones del dispositivo que se está usando (MoveList).
## Termina al completarlas, al saltarlo o al empezar la oleada 2.

signal finished(steps_done: int, skipped: bool)

const W: float = 560.0
const TITLE_H: float = 38.0
const ROW: float = 36.0
const FOOT: float = 30.0
const KEY_H: float = 24.0
const MOVE_GOAL_M: float = 25.0
const DONE_S: float = 2.2
const STEPS: Array[Dictionary] = [
	{"id": &"move", "action": &"move", "text": "Muévete por la ciudad"},
	{"id": &"fire", "action": &"fire_primary", "text": "Dispara a los zombis"},
	{"id": &"slash", "action": &"swap_arms", "text": "Saca la espada y golpea"},
	{"id": &"form", "action": &"transform", "text": "Transfórmate"},
]

var hud: HUD
var done: Dictionary = {}
var active: bool = false
var _moved: float = 0.0
var _end_t: float = -1.0
var _key: String = ""
var _font: Font

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

func _ready() -> void:
	_font = ThemeDB.fallback_font
	set_process(false)

func bind(h: HUD) -> void:
	hud = h
	if hud.weapons != null:
		hud.weapons.fired.connect(func(_heavy: bool) -> void: mark(&"fire"))
	if hud.melee != null:
		hud.melee.attack_started.connect(func(_l: String) -> void: mark(&"slash"))
	hud.mecha.mode_changed.connect(func(m: MechaController.Mode) -> void:
		if m != MechaController.Mode.ROBOT:
			mark(&"form"))
	hud.director.wave_started.connect(func(w: int) -> void:
		if w > 1 and active:
			_finish(false))

func begin() -> void:
	done.clear()
	_moved = 0.0
	_end_t = -1.0
	_key = ""
	active = true
	set_process(true)

func mark(id: StringName) -> void:
	if not active or done.has(id):
		return
	done[id] = true
	queue_redraw()
	if done.size() == STEPS.size():
		_end_t = DONE_S

func skip() -> void:
	if active:
		_finish(true)

## Celular: tocar el panel lo salta (lo pregunta TouchControls antes que los botones).
func try_touch(pos: Vector2) -> bool:
	if not active or not is_visible_in_tree() or not get_global_rect().has_point(pos):
		return false
	skip()
	return true

func _finish(skipped: bool) -> void:
	active = false
	visible = false
	set_process(false)
	finished.emit(done.size(), skipped)

func _unhandled_input(event: InputEvent) -> void:
	if not active or not visible or not event.is_pressed() or event.is_echo():
		return
	var k := event as InputEventKey
	var b := event as InputEventJoypadButton
	if (k != null and k.physical_keycode == KEY_ENTER) or (b != null and b.button_index == JOY_BUTTON_DPAD_DOWN):
		skip()
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	var m: MechaController = hud.mecha
	if not done.has(&"move") and hud.director.is_running():
		_moved += Vector2(m.velocity.x, m.velocity.z).length() * delta
		if _moved >= MOVE_GOAL_M:
			mark(&"move")
	if _end_t >= 0.0:
		_end_t -= delta
		if _end_t < 0.0:
			_finish(false)
			return
	visible = not hud.is_picker_open()
	var touch: bool = hud.input_device() == MoveList.Device.TOUCH
	var k: String = "%d|%d|%d" % [hud.input_device(), PadGlyphs.style(), int(m.mode)]
	if k != _key:
		_key = k
		queue_redraw()
	size = Vector2(W, TITLE_H + STEPS.size() * ROW + FOOT)
	# Arriba está el visor (oleada y puntaje) y, en celular, el riel de botones.
	position = Vector2((hud.root_size().x - W) * 0.5, 128.0 if touch else hud.visor.score_rect().end.y + 14.0)

func _current() -> int:
	for i: int in STEPS.size():
		if not done.has(STEPS[i].id):
			return i
	return -1

func _draw() -> void:
	if hud == null or hud.mecha == null:
		return
	var dev: MoveList.Device = hud.input_device()
	var c: ChassisData = hud.mecha.chassis
	var all: bool = done.size() == STEPS.size()
	draw_rect(Rect2(Vector2.ZERO, size), Color(HUD.C_BG, 0.82))
	draw_rect(Rect2(0.0, 0.0, W, 3.0), HUD.C_OK if all else HUD.C_WARN)
	draw_string(_font, Vector2(16, 27), "¡LISTO! DEFIENDE EL SECTOR" if all else "PRIMEROS PASOS", HORIZONTAL_ALIGNMENT_LEFT, -1, 20,
		HUD.C_OK if all else HUD.C_WARN)
	draw_string(_font, Vector2(16, 27), "%d de %d" % [done.size(), STEPS.size()], HORIZONTAL_ALIGNMENT_RIGHT, W - 32.0, 17, HUD.C_SOFT)
	var now: int = _current()
	for i: int in STEPS.size():
		var y: float = TITLE_H + i * ROW
		var ok: bool = done.has(STEPS[i].id)
		if i == now:
			draw_rect(Rect2(0.0, y, W, ROW), Color(HUD.C_WARN, 0.16))
		var box := Rect2(18.0, y + 9.0, 18.0, 18.0)
		draw_rect(box, Color(HUD.C_OK if ok else HUD.C_SOFT, 0.9), false, 2.0)
		if ok:   # la fuente de la web no trae la marca: se dibuja
			draw_polyline(PackedVector2Array([box.position + Vector2(3, 9), box.position + Vector2(8, 14), box.position + Vector2(16, 2)]), HUD.C_OK, 3.0)
		draw_string(_font, Vector2(50.0, y + 25.0), STEPS[i].text, HORIZONTAL_ALIGNMENT_LEFT, 250.0, 19,
			HUD.C_SOFT if ok else Color(0.95, 0.98, 1.0))
		if not ok:
			var t: Array[Dictionary] = MoveList.tokens([[STEPS[i].action, MoveList.TAP]], dev, c)
			KeyRow.paint(self, Vector2(W - 18.0 - KeyRow.measure(t, dev, KEY_H), y + (ROW - KEY_H) * 0.5), t, dev, KEY_H)
	var foot: String = "Toca aquí para saltarlo"
	if dev == MoveList.Device.PC:
		foot = "ENTER: saltar"
	elif dev == MoveList.Device.PAD:
		foot = "Cruceta abajo: saltar"
	if not all:
		draw_string(_font, Vector2(16, size.y - 10.0), foot, HORIZONTAL_ALIGNMENT_RIGHT, W - 32.0, 15, HUD.C_SOFT)
