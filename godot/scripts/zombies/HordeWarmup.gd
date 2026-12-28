class_name HordeWarmup
extends Node
## Construye los zombis del pool mientras el jugador está en el hangar (o en la cuenta
## atrás), de a uno por cuadro. Antes se creaban al aparecer: ~20 ms cada tirón en PC y
## varias veces más en un celular. El primero de cada tipo y un disparo de cada efecto
## se dibujan un instante frente a la cámara, tapados por el hangar, para que sus
## shaders se compilen aquí y no en plena pelea.

## Cuántos dejar listos por tipo (las oleadas altas llegan a 36 vivos).
const COUNT: Dictionary = {&"runner": 20, &"spitter": 7, &"brute": 5, &"drone": 5, &"guard": 4, &"boss": 1}
const SHOW_FRAMES: int = 3

var director: WaveDirector
var done: bool = false
var _todo: Array[StringName] = []
var _shown: Array[Zombie] = []
var _show_left: int = 0
var _seen: Dictionary = {}
var _fx_done: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # el hangar entre oleadas pausa el árbol
	for id: StringName in COUNT:
		if director._types.has(id):
			for i: int in maxi(int(COUNT[id]) - (director._pools[id] as Array).size(), 0):
				_todo.append(id)
	# Intercalados: si el jugador sale enseguida, ya hay alguno de cada tipo.
	var by: Dictionary = {}
	var order: Dictionary = {}
	for i: int in _todo.size():
		by[_todo[i]] = int(by.get(_todo[i], -1)) + 1
		order[i] = float(by[_todo[i]]) / float(COUNT[_todo[i]])
	var idx: Array = order.keys()
	idx.sort_custom(func(a: int, b: int) -> bool: return order[a] < order[b])
	var sorted: Array[StringName] = []
	for i: int in idx:
		sorted.append(_todo[i])
	_todo = sorted

func _process(_delta: float) -> void:
	if _show_left > 0:
		_show_left -= 1
		if _show_left == 0:
			for z: Zombie in _shown:
				if z.is_free():
					z.visible = false
			_shown.clear()
		return
	if _todo.is_empty():
		done = true
		queue_free()
		return
	var id: StringName = _todo.pop_front()
	var z: Zombie = director.add_to_pool(id)
	if not _seen.has(id):
		_seen[id] = true
		_show(z)
	if not _fx_done:
		_fx_done = true
		_warm_fx()

## Solo con el hangar delante: el jugador no debe ver zombis de prueba.
func _covered() -> bool:
	var h := get_tree().get_first_node_in_group(&"hangar_screen") as HangarScreen
	return h != null and h.is_open()

func _front(dist: float) -> Vector3:
	var cam: Camera3D = get_viewport().get_camera_3d()
	return cam.global_position - cam.global_basis.z * dist if cam != null else Vector3.INF

func _show(z: Zombie) -> void:
	var p: Vector3 = _front(14.0)
	if p == Vector3.INF or not _covered():
		return
	z.global_position = p + Vector3.DOWN * z.data.height * 0.5
	z.visible = true
	_shown.append(z)
	_show_left = SHOW_FRAMES

func _warm_fx() -> void:
	var p: Vector3 = _front(20.0)
	if p == Vector3.INF or not _covered():
		return
	FX.impact(p, Vector3.UP, Color(1.0, 0.8, 0.4), false)
	FX.gore(p, Vector3.UP, true)
	FX.dust(p, 0.6)
	FX.shockwave(p, 2.0, Color(1.0, 0.5, 0.25))
	FX.beam(p, p + Vector3.UP, Color(0.5, 0.9, 1.0), 0.2)
	FX.ground_stain(p, 1.0)
	FX.hit_flash(p, 2.0, Color(1.0, 0.8, 0.4))
	FX.smoke(p, 2.0)
	CombatFX.fireball(p, 2.0)
	CombatFX.smoke_column(p, 2.0)
	CombatFX.burn_puff(p, 1.0)
	FX.shock_dome(p, 2.0)
