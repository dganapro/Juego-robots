extends Node
## GameFeelManager (Autoload): hit-stop, time-scale y señales globales de impacto.
## Cualquier sistema reporta golpes con report_hit(); la cámara, el HUD y el audio
## escuchan las señales sin conocerse entre sí.

## Un golpe conectó. target_is_player = true si el que recibió fue el GV-3.
signal impact_registered(world_position: Vector3, damage: float, heavy: bool, target_is_player: bool)
## Pide sacudir la cámara. Si use_falloff, se atenúa con la distancia al jugador.
signal trauma_requested(amount: float, origin: Vector3, use_falloff: bool)
## El GV-3 recibió daño desde source_position (para el indicador direccional).
signal player_damaged(amount: float, source_position: Vector3)
signal hitstop_started(duration: float)
signal hitstop_ended
## ¡BREAK! de un enemigo (para el HUD: rótulo grande y sonido).
signal break_registered(world_position: Vector3, big: bool)
## E17 · El jugador arrancó o inutilizó una parte de un enemigo.
signal part_broken(world_position: Vector3, big: bool)

## Cadena de rupturas: romper otro enemigo antes de BREAK_CHAIN_WINDOW s la sube.
## Más cadena = más botín y más fragmentos de núcleo (bucle romper → botín → build).
const BREAK_CHAIN_WINDOW: float = 6.0
var break_chain: int = 0
## Récord de cadena de la sesión (menú de pausa → Build).
var best_break_chain: int = 0
var _break_chain_until_ms: int = 0

@export_group("Hit-stop")
@export_range(0.0, 0.2, 0.005) var hitstop_light: float = 0.0
@export_range(0.0, 0.2, 0.005) var hitstop_heavy: float = 0.07
@export_range(0.0, 0.2, 0.005) var hitstop_kill: float = 0.11
## Escala de tiempo durante el hit-stop. Nunca 0: la física necesita un delta > 0.
@export_range(0.01, 1.0, 0.01) var hitstop_time_scale: float = 0.03
## Tope de un hit-stop individual (remate cargado + cadena no pasa de aquí).
@export_range(0.05, 0.3, 0.01) var max_hitstop: float = 0.16
## Presupuesto de congelamiento: en HITSTOP_WINDOW s no se congela más de este total.
## En la horda, 20 golpes seguidos sumaban >1 s de pausa y el combo se sentía trabado.
@export_range(0.1, 1.0, 0.01) var hitstop_budget: float = 0.38
const HITSTOP_WINDOW_MS: int = 1000

@export_group("Trauma de cámara")
@export var trauma_per_damage_dealt: float = 0.0016
@export var trauma_per_damage_taken: float = 0.0045
@export var heavy_trauma_multiplier: float = 1.8
@export_range(0.0, 1.0) var max_trauma_per_hit: float = 0.65

## Escuadra (E3): true mientras actúan los aliados o impacta un disparo suyo. Sus golpes
## no congelan, no sacuden la cámara ni muestran números al jugador, y pegan menos.
var ally_ctx: bool = false
const ALLY_DAMAGE: float = 0.55

var _hitstop_log: Array[Vector2i] = []  # (inicio ms, duración ms) de la última ventana
var _hitstop_active: bool = false
var _hitstop_until_ms: int = 0
var _base_time_scale: float = 1.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func _process(_delta: float) -> void:
	# Seguro anti-congelamiento: si por cualquier motivo el temporizador no
	# restauró el tiempo, se restaura aquí.
	if _hitstop_active and Time.get_ticks_msec() > _hitstop_until_ms + 150:
		_end_hitstop()

## Congela el juego 'duration' segundos reales. Hit-stops superpuestos se extienden.
func hit_stop(duration: float) -> void:
	if ally_ctx:
		return
	if NetSession.is_online():
		return  # en línea el anfitrión no puede congelar el tiempo de todos
	duration = budgeted_hitstop(duration)
	if duration <= 0.0:
		return
	var now: int = Time.get_ticks_msec()
	var until: int = now + int(duration * 1000.0)
	if until <= _hitstop_until_ms:
		return
	# Solo cuenta lo que realmente extiende el congelamiento en curso.
	_hitstop_log.append(Vector2i(now, until - maxi(now, _hitstop_until_ms)))
	_hitstop_until_ms = until
	if not _hitstop_active:
		_hitstop_active = true
		_base_time_scale = Engine.time_scale if Engine.time_scale > hitstop_time_scale else 1.0
		Engine.time_scale = hitstop_time_scale
		hitstop_started.emit(duration)
	# ignore_time_scale = true: el temporizador corre en tiempo real.
	await get_tree().create_timer(duration, true, false, true).timeout
	if Time.get_ticks_msec() >= _hitstop_until_ms - 2:
		_end_hitstop()

## Duración real que se aplicaría: con tope individual y descontando el presupuesto
## de la última ventana. Por debajo de 15 ms no compensa congelar.
func budgeted_hitstop(duration: float) -> float:
	if duration <= 0.0:
		return 0.0
	var now: int = Time.get_ticks_msec()
	var used: int = 0
	var keep: Array[Vector2i] = []
	for e: Vector2i in _hitstop_log:
		if now - e.x < HITSTOP_WINDOW_MS:
			keep.append(e)
			used += e.y
	_hitstop_log = keep
	var left: float = hitstop_budget - float(used) / 1000.0
	var d: float = minf(minf(duration, max_hitstop), left)
	return d if d >= 0.015 else 0.0

## Hit-stop congelado en la ventana actual (s). Para pruebas y depuración.
func hitstop_used() -> float:
	var now: int = Time.get_ticks_msec()
	var used: int = 0
	for e: Vector2i in _hitstop_log:
		if now - e.x < HITSTOP_WINDOW_MS:
			used += e.y
	return float(used) / 1000.0

func reset_hitstop_budget() -> void:
	_hitstop_log.clear()

func is_hitstop_active() -> bool:
	return _hitstop_active

func _end_hitstop() -> void:
	if not _hitstop_active:
		return
	_hitstop_active = false
	Engine.time_scale = _base_time_scale
	hitstop_ended.emit()

## Punto de entrada único para cualquier golpe del juego.
func report_hit(world_position: Vector3, damage: float, heavy: bool, target_is_player: bool, source_position: Vector3 = Vector3.ZERO, killed: bool = false) -> void:
	if ally_ctx and not target_is_player:
		return
	impact_registered.emit(world_position, damage, heavy, target_is_player)
	var per: float = trauma_per_damage_taken if target_is_player else trauma_per_damage_dealt
	var trauma: float = damage * per * (heavy_trauma_multiplier if heavy else 1.0)
	trauma = minf(trauma, max_trauma_per_hit)
	if target_is_player:
		player_damaged.emit(damage, source_position)
		trauma_requested.emit(trauma, world_position, false)
	else:
		trauma_requested.emit(trauma, world_position, true)
	if killed:
		hit_stop(hitstop_kill)
	elif heavy:
		hit_stop(hitstop_heavy)
	elif hitstop_light > 0.0:
		hit_stop(hitstop_light)

## Sacudida sin daño (pisadas, aterrizajes, explosiones lejanas).
func add_trauma(amount: float, origin: Vector3 = Vector3.ZERO, use_falloff: bool = false) -> void:
	if ally_ctx:
		return
	trauma_requested.emit(amount, origin, use_falloff)

## Ruptura de un enemigo: pequeño hit-stop extra y aviso al HUD.
func report_part_break(world_position: Vector3, big: bool) -> void:
	if not ally_ctx:
		part_broken.emit(world_position, big)

func report_break(world_position: Vector3, big: bool) -> void:
	if ally_ctx:
		return
	var now: int = Time.get_ticks_msec()
	break_chain = break_chain + 1 if now < _break_chain_until_ms else 1
	_break_chain_until_ms = now + int(BREAK_CHAIN_WINDOW * 1000.0)
	best_break_chain = maxi(best_break_chain, break_chain)
	hit_stop(0.09 if big else 0.05)
	add_trauma(0.35 if big else 0.18, world_position, true)
	break_registered.emit(world_position, big)

## Cadena vigente (0 si la ventana expiró).
func current_break_chain() -> int:
	return break_chain if Time.get_ticks_msec() < _break_chain_until_ms else 0

## Bonificación de botín de la cadena actual (misma fórmula que Zombie._drop_loot).
func break_loot_bonus() -> float:
	return 0.2 * maxf(current_break_chain() - 1, 0)
