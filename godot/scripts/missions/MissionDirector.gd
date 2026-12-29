class_name MissionDirector
extends Node
## Objetivos dentro de las oleadas: despejar sectores, defender el reactor, cazar el transporte y
## romper las balizas.
## El WaveDirector pregunta aquí si puede soltar enemigos (holds_spawn) y si la oleada puede
## terminar (blocks_clear). Solo en partida local: en línea no hay misiones ni Coloso.

signal changed
signal radio(who: Dictionary, text: String)
signal objective_started(kind: String)
signal objective_done(kind: String)
signal objective_failed(kind: String)

const REACTOR: Vector3 = Vector3(0.0, 0.0, -182.0)
const BEACONS: Array[Vector3] = [Vector3(-78.0, 18.0, 152.0), Vector3(78.0, 18.0, 152.0), Vector3(-150.0, 20.0, 40.0)]
const REACTOR_HP: float = 2600.0
const TRUCK_HP: float = 1500.0
const BEACON_HP: float = 620.0
const RELAY_HP: float = 340.0
## A esta distancia del reactor la defensa empieza; si nadie llega, empieza igual a los TRAVEL_MAX s.
const ARRIVE: float = 62.0
const TRAVEL_MAX: float = 32.0
const REINFORCE_S: float = 9.0
## Supervivencia: la 5.ª de cada cinco es el Coloso; las demás traen objetivo.
const CYCLE: PackedStringArray = ["", "sweep", "defend", "chase", "beacons"]

var director: WaveDirector
var mecha: MechaController
var kind: String = ""
## "" sin objetivo · travel (ir al sitio) · active · done
var state: String = ""
var reactor: DefendTarget
var targets: Array[MissionTarget] = []
var retries: int = 0
var _t: float = 0.0
var _refill: float = 0.0
var _said: Dictionary = {}
var _boss: BossZombie
## Barrido: índices de ArenaMap.SECTORS por orden, el que toca y la amenaza total de la oleada.
var sectors: Array[int] = []
var step: int = 0
var _total: int = 0
var _arrived: bool = false

func bind(d: WaveDirector, m: MechaController) -> void:
	director = d
	mecha = m
	d.mission = self
	d.wave_cleared.connect(_on_wave_cleared)
	d.boss_spawned.connect(_on_boss)

static func kind_for(wave: int, level: LevelData) -> String:
	if level != null:
		return level.missions[wave - 1] if wave >= 1 and wave <= level.missions.size() else ""
	return CYCLE[wave % CYCLE.size()]

func say(id: String, once: bool = true) -> void:
	if once and _said.has(id):
		return
	_said[id] = true
	for l: Array in RadioScript.lines(id):
		radio.emit(l[0], l[1])

# =====================================================================
# Lo que pregunta el WaveDirector
# =====================================================================
func holds_spawn() -> bool:
	return (kind in ["defend", "sweep"] and state == "travel") or (kind == "sweep" and _sector_spent()) or (is_instance_valid(_boss) and _boss.active and _boss.entering)

func blocks_clear() -> bool:
	return (kind in ["chase", "beacons"] and state == "active") or (kind == "sweep" and not targets.is_empty())

func spawn_focus() -> Node3D:
	return reactor if kind == "defend" and state == "active" and is_instance_valid(reactor) else null

## Dónde sale la horda: [centro, radio]. Vacío = alrededor del jugador, como siempre.
func spawn_area() -> Array:
	if state != "active":
		return []
	if kind == "sweep" and _arrived:
		return [sector()[1], sector()[2]]
	if kind == "beacons" and randf() < 0.6:   # la mitad larga de la oleada guarda la baliza más cercana
		var best: MissionTarget = null
		for t: MissionTarget in targets:
			if is_instance_valid(t) and (best == null or distance_to(t.global_position) < distance_to(best.global_position)):
				best = t
		if best != null:
			return [best.global_position, 95.0]
	return []

## Oleada 1: del centro a un distrito. Después, tres distritos que rotan de una vez a otra.
static func route_for(wave: int) -> Array[int]:
	if wave <= 1:
		return [ArenaMap.CENTER, 1]
	var k: int = wave / 5
	return [1 + k % 4, 1 + (k + 1) % 4, 1 + (k + 2) % 4]

func sector() -> Array:
	return ArenaMap.SECTORS[sectors[mini(step, sectors.size() - 1)]]

func _last_sector() -> bool:
	return step >= sectors.size() - 1

## Este sector ya soltó su parte de la oleada (el último se queda con todo el resto).
func _sector_spent() -> bool:
	return not _last_sector() and director.budget_left() <= _total * (sectors.size() - 1 - step) / sectors.size()

func _enter_sector() -> void:
	state = "active"
	if _last_sector():
		var t := MissionTarget.make(MissionTarget.Type.RELAY, RELAY_HP * (1.0 + 0.12 * maxf(director.wave - 5, 0)))
		_add_target(t)
		t.global_position = (sector()[1] as Vector3) + Vector3.UP * MissionTarget.RELAY_HIGH
		t.reset_physics_interpolation()
		say("relay_start")
	changed.emit()

func begin_wave(wave: int, level: LevelData) -> void:
	_clear()
	# La torreta de prueba del prototipo disparaba 70 de daño sin parar y sin contar como zombi: hería
	# al jugador con el sector ya limpio. En Resistencia sigue: el TOP compara partidas iguales.
	var turret := director.get_node_or_null("../Enemies/Enemy_Shooter") as DummyEnemy
	if turret != null:
		turret.retire(not director.endurance)
	if wave == 1:
		retries = 0
		_said.clear()
		if not director.endurance:
			say("intro")
	kind = "" if director.endurance else kind_for(wave, level)   # Resistencia: el TOP compara partidas iguales
	# Los objetivos de Supervivencia se endurecen de a poco.
	var hard: float = 1.0 + 0.12 * maxf(wave - 5, 0)
	_t = 0.0
	_refill = REINFORCE_S
	match kind:
		"defend":
			reactor = DefendTarget.new()
			reactor.setup(REACTOR_HP * hard * (1.0 + 0.6 * retries))
			reactor.position = REACTOR
			director.get_parent().add_child(reactor)
			reactor.hurt.connect(_on_reactor_hurt)
			reactor.destroyed.connect(_on_reactor_lost)
			state = "travel"
		"sweep":
			sectors = route_for(wave)
			step = 0
			_total = director.budget_left()
			_arrived = false
			state = "travel"
		"chase":
			var t := MissionTarget.make(MissionTarget.Type.TRUCK, TRUCK_HP * hard)
			_add_target(t)
			t.start_ring(mecha.global_position, 95.0)
			state = "active"
		"beacons":
			for p: Vector3 in BEACONS:
				var b := MissionTarget.make(MissionTarget.Type.BEACON, BEACON_HP * hard)
				_add_target(b)
				b.global_position = p
				b.shielded_hit.connect(say.bind("beacons_shield"))
			state = "active"
		_:
			state = ""
	if kind != "":
		say("sweep_far" if kind == "sweep" and wave > 1 else kind + "_start")
		objective_started.emit(kind)
	changed.emit()

func _add_target(t: MissionTarget) -> void:
	director.get_parent().add_child(t)
	t.destroyed.connect(_on_target_down)
	targets.append(t)

## Partida nueva o reinicio de oleada.
func stop() -> void:
	_clear()
	kind = ""
	state = ""
	sectors.clear()
	changed.emit()

func _clear() -> void:
	if is_instance_valid(reactor):
		reactor.queue_free()
	reactor = null
	for t: MissionTarget in targets:
		if is_instance_valid(t):
			t.remove_from_group(&"enemies")
			t.queue_free()
	targets.clear()

func _physics_process(delta: float) -> void:
	if director == null or not is_instance_valid(mecha):
		return
	if director.phase in [WaveDirector.Phase.SPAWNING, WaveDirector.Phase.CLEARING]:
		if mecha.alive and mecha.health / mecha.max_health < 0.28:
			say("low_health")
	if state == "" or state == "done":
		return
	_t += delta
	match kind:
		"defend":
			if state == "travel" and (distance_to(REACTOR) < ARRIVE or _t > TRAVEL_MAX):
				state = "active"
				say("defend_active")
				changed.emit()
		"sweep":
			_arrived = _arrived or distance_to(sector()[1]) < minf(float(sector()[2]), ARRIVE if sectors[step] != ArenaMap.CENTER else INF)
			if state == "travel":
				if _arrived or _t > TRAVEL_MAX:   # quien no llega pelea donde esté
					_enter_sector()
			elif _sector_spent() and director.alive_count() == 0:
				step += 1
				_t = 0.0
				_arrived = false
				state = "travel"
				say("sweep_next", false)
				changed.emit()
			elif not targets.is_empty():
				if is_instance_valid(targets[0]) and targets[0].falling():
					say("relay_low")
				_reinforce(delta)
		"chase":
			if not targets.is_empty() and is_instance_valid(targets[0]):
				if targets[0].ratio() < 0.5:
					say("chase_half")
				if _t > MissionTarget.TIRE_S:
					say("chase_tire")
			_reinforce(delta)
		"beacons":
			if _t > MissionTarget.DOME_S:
				say("beacons_open")
			_reinforce(delta)

func _reinforce(delta: float) -> void:
	if director.phase != WaveDirector.Phase.CLEARING or director.alive_count() > 3:
		return
	_refill -= delta
	if _refill <= 0.0:
		_refill = REINFORCE_S
		director.reinforce(5)

func distance_to(p: Vector3) -> float:
	return Vector2(mecha.global_position.x - p.x, mecha.global_position.z - p.z).length()

func _on_reactor_hurt(r: float) -> void:
	if r < 0.25:
		say("defend_low")
	elif r < 0.5:
		say("defend_half")

func _on_reactor_lost() -> void:
	state = "done"
	retries += 1
	for id: String in ["defend_start", "defend_active", "defend_half", "defend_low"]:
		_said.erase(id)
	say("defend_lost", false)
	objective_failed.emit(kind)
	# Diferido: la señal sale desde el golpe de un zombi que restart_wave() va a retirar.
	director.restart_wave.call_deferred()

func _on_target_down(t: MissionTarget) -> void:
	targets.erase(t)
	if kind == "beacons" and not targets.is_empty():
		say("beacons_one" if targets.size() == 2 else "beacons_two")
	if targets.is_empty() and state == "active" and kind != "sweep":
		_complete()
	else:
		changed.emit()

func _complete() -> void:
	state = "done"
	say(kind + "_done")
	objective_done.emit(kind)
	changed.emit()

func _on_wave_cleared(_w: int) -> void:
	if kind in ["defend", "sweep"] and state == "active":
		retries = 0
		_complete()

func _on_boss(b: BossZombie) -> void:
	_boss = b
	say("boss_start", false)
	if not b.phase_changed.is_connected(_on_boss_phase):
		b.phase_changed.connect(_on_boss_phase)
		b.died.connect(func(_z: Zombie) -> void: say("boss_done", false))

func _on_boss_phase(n: int) -> void:
	say("boss_%d" % n, false)

# =====================================================================
# Para la interfaz
# =====================================================================
func title() -> String:
	match kind:
		"defend":
			return "VE A LA PLANTA DE ENERGÍA" if state == "travel" else ("REACTOR A SALVO" if state == "done" else "DEFIENDE EL REACTOR")
		"sweep":
			if state == "done":
				return "SECTORES DESPEJADOS"
			return sector()[3] if state == "travel" else "DESPEJA: " + String(sector()[0])
		"chase":
			return "TRANSPORTE DESTRUIDO" if state == "done" else "DESTRUYE EL TRANSPORTE"
		"beacons":
			return "BALIZAS DESTRUIDAS" if state == "done" else "ROMPE LAS BALIZAS"
	return ""

func detail() -> String:
	if state == "done":
		return "Limpia la zona"
	match kind:
		"defend":
			return "A %d m" % int(distance_to(REACTOR)) if state == "travel" else "Que no lo toquen"
		"sweep":
			if state == "travel":
				return "Sector %d de %d · a %d m" % [step + 1, sectors.size(), int(distance_to(sector()[1]))]
			return "Derriba el repetidor que flota arriba" if not targets.is_empty() else "Sector %d de %d" % [step + 1, sectors.size()]
		"chase":
			return "Usa tu vehículo o tu caza" if _t < MissionTarget.TIRE_S else "Rueda reventada: va lento"
		"beacons":
			return "Quedan %d · %s" % [targets.size(), "dispara desde dentro de la cúpula" if _t < MissionTarget.DOME_S else "sin cúpula: dispara de lejos"]
	return ""

## 0..1 de la barra del panel; -1 = sin barra.
func progress() -> float:
	if state == "done":
		return 1.0
	match kind:
		"defend":
			return reactor.ratio() if is_instance_valid(reactor) else 0.0
		"sweep":
			return clampf(1.0 - float(director.budget_left()) / maxi(_total, 1), 0.0, 1.0)
		"chase":
			return targets[0].ratio() if not targets.is_empty() else 0.0
		"beacons":
			return 1.0 - float(targets.size()) / BEACONS.size()
	return -1.0

## Marcadores en el mundo: {pos, label, color, ratio}.
func markers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if state == "" or state == "done":
		return out
	if is_instance_valid(reactor):
		out.append({"pos": REACTOR + Vector3.UP * 25.0, "label": "REACTOR", "color": Color(0.4, 0.95, 1.0), "ratio": reactor.ratio()})
	if kind == "sweep" and state == "travel":
		out.append({"pos": (sector()[1] as Vector3) + Vector3.UP * 22.0, "label": sector()[0], "color": Color(0.4, 0.95, 1.0),
			"ratio": float(step) / sectors.size()})
	for t: MissionTarget in targets:
		if is_instance_valid(t):
			out.append({"pos": t.get_aim_point() + Vector3.UP * 7.0, "label": t.label, "color": Color(1.0, 0.62, 0.24), "ratio": t.ratio()})
	return out
