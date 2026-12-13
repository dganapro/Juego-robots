class_name SkillWheelButton
extends RefCounted
## Botón de habilidad estilo MOBA móvil (esquema táctil MOBA).
## Lógica pura del gesto (sin nodos, se dibuja en la capa de TouchControls):
##  · TAP: toque corto sin mover → uso instantáneo hacia el blanco fijado suave.
##  · AIM: mantener y arrastrar → apunta en la dirección del arrastre; se lanza al soltar.
##  · HOLD: mantener quieto más de hold_s → variante "mantener" (p. ej. propulsión o Full Burst).
##  · CANCEL: soltar sobre la zona "X" → no lanza nada ni gasta EN/Temperatura.
## La acción solo se pulsa al SOLTAR, por eso cancelar nunca consume recursos.

enum Phase { IDLE, PRESSED, AIMING }
enum Result { NONE, TAP, AIM, HOLD, CANCEL }

## Forma del indicador en la arena.
enum Shape { LINE, CONE, CIRCLE }

var id: StringName
var center: Vector2 = Vector2.ZERO
var radius: float = 60.0
## Píxeles de arrastre para llegar al 100 % de alcance.
var max_drag_px: float = 180.0
## Movimiento mínimo (px) para pasar de toque a apuntado.
var tap_move_px: float = 26.0
## Tiempo quieto para contar como "mantener".
var hold_s: float = 0.35
var shape: Shape = Shape.LINE
var range_m: float = 30.0
var area_m: float = 6.0

var phase: Phase = Phase.IDLE
var touch_index: int = -1
var start_pos: Vector2 = Vector2.ZERO
var cur_pos: Vector2 = Vector2.ZERO
var start_ms: int = 0
## true si el dedo está ahora sobre la zona de cancelar (para dibujarla roja).
var over_cancel: bool = false

func _init(p_id: StringName = &"", p_shape: Shape = Shape.LINE, p_range: float = 30.0, p_area: float = 6.0) -> void:
	id = p_id
	shape = p_shape
	range_m = p_range
	area_m = p_area

func is_active() -> bool:
	return phase != Phase.IDLE

func is_aiming() -> bool:
	return phase == Phase.AIMING

func press(index: int, pos: Vector2, now_ms: int) -> void:
	phase = Phase.PRESSED
	touch_index = index
	start_pos = pos
	cur_pos = pos
	start_ms = now_ms
	over_cancel = false

## Devuelve true si el arrastre pertenece a este botón.
func drag(index: int, pos: Vector2, cancel_center: Vector2 = Vector2(-1e9, -1e9), cancel_r: float = 0.0) -> bool:
	if index != touch_index or phase == Phase.IDLE:
		return false
	cur_pos = pos
	if phase == Phase.PRESSED and pos.distance_to(start_pos) > tap_move_px:
		phase = Phase.AIMING
	over_cancel = phase == Phase.AIMING and in_cancel(pos, cancel_center, cancel_r)
	return true

## Mantener quieto (sin arrastre) más de hold_s.
func is_held_long(now_ms: int) -> bool:
	return phase == Phase.PRESSED and float(now_ms - start_ms) / 1000.0 >= hold_s

static func in_cancel(pos: Vector2, cancel_center: Vector2, cancel_r: float) -> bool:
	return cancel_r > 0.0 and pos.distance_to(cancel_center) <= cancel_r

## Vector de apuntado en pantalla: dirección normalizada × alcance 0..1.
func aim_vector() -> Vector2:
	var v: Vector2 = cur_pos - start_pos
	if v.length() < 0.001:
		return Vector2.ZERO
	return v.normalized() * clampf(v.length() / maxf(max_drag_px, 1.0), 0.0, 1.0)

## Termina el gesto. Devuelve {"result": Result, "dir": Vector2 (normalizado), "strength": 0..1}.
func release(index: int, pos: Vector2, now_ms: int, cancel_center: Vector2 = Vector2(-1e9, -1e9), cancel_r: float = 0.0) -> Dictionary:
	if index != touch_index or phase == Phase.IDLE:
		return {"result": Result.NONE, "dir": Vector2.ZERO, "strength": 0.0}
	cur_pos = pos
	if phase == Phase.PRESSED and pos.distance_to(start_pos) > tap_move_px:
		phase = Phase.AIMING
	var out: Dictionary
	if phase == Phase.AIMING:
		if in_cancel(pos, cancel_center, cancel_r):
			out = {"result": Result.CANCEL, "dir": Vector2.ZERO, "strength": 0.0}
		else:
			var v: Vector2 = aim_vector()
			out = {"result": Result.AIM, "dir": v.normalized(), "strength": v.length()}
	elif float(now_ms - start_ms) / 1000.0 >= hold_s:
		out = {"result": Result.HOLD, "dir": Vector2.ZERO, "strength": 0.0}
	else:
		out = {"result": Result.TAP, "dir": Vector2.ZERO, "strength": 0.0}
	reset()
	return out

func reset() -> void:
	phase = Phase.IDLE
	touch_index = -1
	over_cancel = false

## Pantalla → mundo: arrastre hacia arriba = adelante de la cámara.
static func screen_to_world(dir: Vector2, yaw_basis: Basis) -> Vector3:
	var w: Vector3 = yaw_basis * Vector3(dir.x, 0.0, dir.y)
	w.y = 0.0
	return w.normalized() if w.length() > 0.0001 else Vector3.ZERO
