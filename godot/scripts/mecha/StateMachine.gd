class_name StateMachine
extends Node
## Máquina de estados por nodos. Cada hijo es un MechaState.
## v2 — transiciones robustas:
##  · Cola: si un estado pide un cambio mientras la máquina está dentro de
##    enter()/exit()/physics_update(), el cambio se aplica al terminar esa llamada
##    (nunca hay dos estados "a medias").
##  · exit() se llama SIEMPRE, también al volver al mismo estado (reinicio).
##  · Tras cada cambio el MechaController libera el empuje del estado anterior.
##  · Tope de cambios encadenados por tick para evitar bucles infinitos.
##  · Historial corto para depurar (F3 en el HUD).

signal state_changed(previous: StringName, current: StringName)

@export var initial_state: StringName = &"Idle"
const MAX_CHAINED: int = 6
const HISTORY_SIZE: int = 12

var current: MechaState
var previous_name: StringName = &""
var states: Dictionary[StringName, MechaState] = {}
var history: Array[String] = []

var _busy: bool = false
var _queue: Array[Array] = []

func setup(mecha: MechaController) -> void:
	for child: Node in get_children():
		var state := child as MechaState
		if state == null:
			continue
		state.mecha = mecha
		state.machine = self
		states[StringName(child.name)] = state
		state.transition_requested.connect(transition_to)
	if not states.has(initial_state):
		push_error("[StateMachine] No existe el estado inicial '%s'" % initial_state)
		return
	current = states[initial_state]
	current.time_in_state = 0.0
	_busy = true
	current.enter({})
	_busy = false
	_flush()

func physics_update(delta: float) -> void:
	if current == null:
		return
	current.time_in_state += delta
	_busy = true
	current.physics_update(delta)
	_busy = false
	_flush()

func transition_to(target: StringName, data: Dictionary = {}) -> void:
	if not states.has(target):
		push_error("[StateMachine] Estado desconocido '%s'" % target)
		return
	_queue.append([target, data])
	if not _busy:
		_flush()

func _flush() -> void:
	var chained: int = 0
	while not _queue.is_empty():
		chained += 1
		if chained > MAX_CHAINED:
			push_warning("[StateMachine] Demasiados cambios encadenados; se descartan: %s" % str(_queue))
			_queue.clear()
			return
		var req: Array = _queue.pop_front()
		_apply(req[0], req[1])

func _apply(target: StringName, data: Dictionary) -> void:
	var prev: StringName = current_name()
	_busy = true
	current.exit()
	# Limpieza garantizada entre exit() y enter(): el empuje pedido por el estado
	# saliente se libera aunque el destino sea el mismo estado (combo de espada).
	if current.mecha != null:
		current.mecha.release_thrust(prev)
	previous_name = prev
	current = states[target]
	current.time_in_state = 0.0
	current.enter(data)
	_busy = false
	history.append("%s→%s" % [prev, target])
	if history.size() > HISTORY_SIZE:
		history.pop_front()
	state_changed.emit(prev, target)

func current_name() -> StringName:
	return StringName(current.name) if current != null else &""
