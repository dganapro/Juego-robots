class_name AirChain
extends Node
## E16 · Combo aéreo: encadenar acciones DISTINTAS sin tocar el suelo (dash, cañón, salva, corte) y
## cerrar con la caída de espada. Cada eslabón devuelve algo de energía y adelanta la recarga de la
## habilidad; el cierre pega más cuanto más larga fue la cadena.
##  · Repetir la misma acción seguida no suma: hay que alternar.
##  · Solo cuenta con un enemigo a la vista cerca: no se carga la habilidad disparando al cielo.
##  · Solo en forma robot. No cambia el daño de los eslabones, solo el del cierre.

signal changed(count: int)
signal finished(count: int, mult: float)

const WINDOW: float = 1.7            # s para hacer la acción siguiente
const GROUND_GRACE: float = 0.25     # tocar suelo un instante no la corta
const ENEMY_RANGE: float = 90.0
const ENERGY_BACK: float = 5.0
const COOLDOWN_STEP: float = 0.10    # fracción de la recarga total por eslabón
const FINISH_MIN: int = 3
const FINISH_STEP: float = 0.15
const FINISH_MAX: float = 1.75
const NAMES: Dictionary = {&"dash": "DASH", &"cannon": "CAÑÓN", &"salvo": "SALVA", &"slash": "CORTE", &"fall": "CAÍDA"}

var links: Array[StringName] = []
var best: int = 0
## Multiplicador del cierre en curso (1 = caída normal). Lo lee MeleeSystem.plunge_impact.
var finish_mult: float = 1.0
var _m: MechaController
var _t: float = 0.0
var _ground: float = 0.0
var _show_t: float = 0.0

func setup(m: MechaController) -> void:
	_m = m
	name = "AirChain"

func _ready() -> void:
	_m.state_machine.state_changed.connect(_on_state)
	var ws := _m.get_node_or_null("WeaponSystem") as WeaponSystem
	if ws != null:
		ws.fired.connect(func(heavy: bool) -> void:
			if heavy:
				add(&"cannon"))
		ws.salvo_fired.connect(func(_n: int) -> void: add(&"salvo"))
	var ml := _m.get_node_or_null("MeleeSystem") as MeleeSystem
	if ml != null:
		ml.attack_started.connect(func(label: String) -> void:
			if label == "aerial":
				add(&"slash")
			elif label == "plunge":
				_close())

func count() -> int:
	return links.size()

## 0..1: tiempo que queda para seguir (barra del visor).
func time_left() -> float:
	return clampf(_t / WINDOW, 0.0, 1.0) if links.size() > 0 else 0.0

## ¿Se dibuja en el visor? El cierre queda un momento a la vista.
func showing() -> bool:
	return links.size() >= 2 or _show_t > 0.0

func text() -> String:
	var out: PackedStringArray = []
	for l: StringName in links.slice(maxi(links.size() - 5, 0)):
		out.append(String(NAMES[l]))
	return " > ".join(out)

func _on_state(_prev: StringName, now: StringName) -> void:
	if now == &"QuickBoost":
		add(&"dash")
	elif now == &"Stagger" or now == &"Transform":
		reset()

func _can() -> bool:
	return _m.alive and not _m.net_puppet and _m.mode == MechaController.Mode.ROBOT and not _m.is_on_floor()

func _enemy_near() -> bool:
	for e: Node3D in EnemyRegistry.all(get_tree()):
		if is_instance_valid(e) and e.global_position.distance_squared_to(_m.global_position) < ENEMY_RANGE * ENEMY_RANGE \
				and (not e.has_method(&"is_targetable") or e.call(&"is_targetable")):
			return true
	return false

func add(kind: StringName) -> bool:
	if not _can() or (not links.is_empty() and links[-1] == kind) or not _enemy_near():
		return false
	if _show_t > 0.0:   # empieza otra: el cierre anterior deja la pantalla
		_show_t = 0.0
		links.clear()
	links.append(kind)
	_t = WINDOW
	best = maxi(best, links.size())
	if links.size() >= 2:
		_reward()
	changed.emit(links.size())
	return true

func _reward(k: float = 1.0) -> void:
	_m.restore_energy(ENERGY_BACK * k)
	var ml := _m.get_node_or_null("MeleeSystem") as MeleeSystem
	if ml != null:
		ml.speed_up_special(COOLDOWN_STEP * k)

func _close() -> void:
	finish_mult = 1.0
	var n: int = links.size()
	if n < FINISH_MIN - 1 or not add(&"fall"):
		return
	n += 1
	finish_mult = minf(1.0 + FINISH_STEP * n, FINISH_MAX)
	_reward(0.5)
	var ml := _m.get_node_or_null("MeleeSystem") as MeleeSystem
	if ml != null:
		ml.boost_swing(finish_mult)
	finished.emit(n, finish_mult)

## Lo llama MeleeSystem al tocar suelo: devuelve el multiplicador y cierra la cadena.
func take_finish() -> float:
	var k: float = finish_mult
	finish_mult = 1.0
	if k > 1.0:
		_show_t = 1.4
		_t = 0.0
	return k

func reset() -> void:
	finish_mult = 1.0
	if links.is_empty() or _show_t > 0.0:
		return
	links.clear()
	changed.emit(0)

func _physics_process(delta: float) -> void:
	if _show_t > 0.0:
		_show_t -= delta
		if _show_t <= 0.0:
			links.clear()
			changed.emit(0)
		return
	if links.is_empty() or finish_mult > 1.0:
		return   # en plena caída no caduca: espera al suelo
	_ground = _ground + delta if _m.is_on_floor() else 0.0
	_t -= delta
	if _t <= 0.0 or _ground > GROUND_GRACE:
		reset()
