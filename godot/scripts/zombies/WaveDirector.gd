class_name WaveDirector
extends Node3D
## Director de hordas: oleadas por presupuesto de amenaza, pool de zombis,
## aparición fuera de la vista del jugador, descanso con mejoras entre oleadas
## y récord guardado en user://progress.cfg.
## Datos: res://data/waves/*.tres y res://data/zombies/*.tres (DataBuilder).
## Tras la última oleada definida escala +20 % de presupuesto por oleada.

signal wave_started(wave: int)
signal wave_cleared(wave: int)
signal intermission_started(seconds: float)
signal zombie_killed(zombie: Zombie)
signal alive_changed(alive: int, remaining_budget: int)
signal upgrade_offered(player_index: int, choices: Array)

## El jefe entró en la arena.
signal boss_spawned(boss: BossZombie)
## Se superó la última oleada del nivel. La horda espera en VICTORY a que el jugador decida.
signal level_completed(level: LevelData)
## Resistencia: se perdió una vida (quedan `lives`) y fin de la partida.
signal life_lost(lives: int)
signal endurance_over

## Cada cuántas oleadas aparece el jefe (solo partida local: sus partes no viajan por red).
const BOSS_EVERY: int = 5
const BOSS_ID: StringName = &"boss"

enum Phase { IDLE, SPAWNING, CLEARING, INTERMISSION, VICTORY, OVER }

@export var autostart: bool = false
@export var first_delay: float = 2.5
@export var intermission_time: float = 12.0
## Tope de zombis vivos (rendimiento). En web conviene ≤ 36.
@export var hard_alive_cap: int = 36
@export var spawn_min_distance: float = 55.0
@export var spawn_points_path: NodePath = ^"../Arena/Spawns/ZombieSpawns"

var phase: Phase = Phase.IDLE
var wave: int = 0
var kills: int = 0
var score: int = 0
var best_wave: int = 0
## Nivel en curso (null = Supervivencia, sin final).
var level: LevelData = null
## Segundos de combate de esta partida (los descansos no cuentan): marca del nivel.
var combat_time: float = 0.0

# --- Resistencia: vidas contadas, sin aliados y con puntaje para el TOP ---
const LIVES: int = 3
## Otra baja antes de este tiempo sube la cadena (×0,05 por baja, hasta ×2).
const CHAIN_WINDOW: float = 4.0
const CHAIN_MAX: int = 20
## El tiempo vivo solo puntúa los primeros segundos de cada oleada: esconderse no rinde.
const TIME_CAP_S: float = 90.0
const CLEAR_BONUS: int = 50
const FLAWLESS_BONUS: int = 100
## Desde esta oleada la horda pega más fuerte cada vez: la partida siempre termina.
const THREAT_FROM: int = 5
const THREAT_STEP: float = 0.07
var endurance: bool = false
var lives: int = 0
var chain: int = 0
var best_chain: int = 0
## Puntos por origen (pantalla final): kills, chain, time, clear, flawless.
var points: Dictionary = {}
var _chain_t: float = 0.0
var _wave_time: float = 0.0
var _time_points: float = 0.0
var _wave_hurt: bool = false

var _waves: Array[WaveData] = []
var _types: Dictionary = {}           # id → ZombieData
var _pools: Dictionary = {}           # id → Array[Zombie]
var _alive: Array[Zombie] = []
var _budget: int = 0
var _spawn_t: float = 0.0
var _phase_t: float = 0.0
var _current: WaveData
var _spawn_points: Array[Node3D] = []
## Objetivos de cada oleada (reactor, transporte, balizas). null = solo limpiar la oleada:
## en línea, en las pruebas y en los bancos que no lo piden.
var mission: MissionDirector = null
var _stray_t: float = 0.0
var _pending_picks: Dictionary = {}   # player_index → Array[UpgradeData]
## Red (N1): en un CLIENTE la horda la simula el anfitrión. Con net_proxy (NetGame)
## este nodo no hace aparecer zombis: refleja el estado recibido (net_apply) y
## manda al anfitrión la mejora elegida (net_proxy.request_upgrade).
var net_proxy: Object = null
var _net_alive: int = 0

const SAVE_PATH: String = "user://progress.cfg"

func _ready() -> void:
	for path: String in _list("res://data/waves/"):
		var w := load(path) as WaveData
		if w != null:
			_waves.append(w)
	for path: String in _list("res://data/zombies/"):
		var z := load(path) as ZombieData
		if z != null:
			_types[z.id] = z
			_pools[z.id] = []
	var sp: Node = get_node_or_null(spawn_points_path)
	if sp != null:
		for c: Node in sp.get_children():
			if c is Node3D:
				_spawn_points.append(c as Node3D)
	_load_progress()
	if autostart:
		start()

static func _list(dir: String) -> Array[String]:
	var out: Array[String] = []
	for f: String in ResourceLoader.list_directory(dir):
		if f.ends_with(".tres") or f.ends_with(".res"):
			out.append(dir + f)
	out.sort()
	return out

## Empieza (o reinicia) la partida de hordas. Sin nivel: Supervivencia.
func start(p_level: LevelData = null) -> void:
	if net_proxy != null:
		return
	for z: Variant in _alive.duplicate():
		if is_instance_valid(z):
			(z as Zombie).deactivate()
	_alive.clear()
	_pending_picks.clear()
	Breakable.restore_all(get_tree())
	if mission != null:
		mission.stop()
	level = p_level
	endurance = false
	lives = 0
	chain = 0
	best_chain = 0
	points = {"kills": 0, "chain": 0, "time": 0, "clear": 0, "flawless": 0}
	_time_points = 0.0
	Zombie.threat = 1.0
	ArenaMap.sky = ArenaMap.SKY
	combat_time = 0.0
	wave = 0
	kills = 0
	score = 0
	phase = Phase.INTERMISSION
	_phase_t = intermission_time - first_delay

## Partida de Resistencia: oleadas sin fin con LIVES vidas.
func start_endurance() -> void:
	if net_proxy != null:
		return
	start()
	endurance = true
	ArenaMap.sky = ArenaMap.SKY_ENDURANCE
	lives = LIVES

func chain_mult() -> float:
	return 1.0 + 0.05 * float(clampi(chain - 1, 0, CHAIN_MAX))

func _award(kind: String, pts: int) -> void:
	score += pts
	points[kind] = int(points.get(kind, 0)) + pts

## El HUD avisa cuando cae el mecha del jugador. true = era la última vida.
func lose_life() -> bool:
	if not endurance or phase == Phase.OVER:
		return false
	lives = maxi(lives - 1, 0)
	chain = 0
	_wave_hurt = true
	life_lost.emit(lives)
	if lives > 0:
		return false
	phase = Phase.OVER
	_pending_picks.clear()
	endurance_over.emit()
	return true

## El jugador recibió daño: esta oleada ya no da el bono de "sin daño".
func note_hurt() -> void:
	_wave_hurt = true

func _tick_endurance(delta: float) -> void:
	if _chain_t > 0.0:
		_chain_t -= delta
		if _chain_t <= 0.0:
			chain = 0
	if (phase == Phase.SPAWNING or phase == Phase.CLEARING) and _wave_time < TIME_CAP_S:
		_wave_time += delta
		_time_points += delta * float(wave)
		if _time_points >= 1.0:
			_award("time", int(_time_points))
			_time_points -= floorf(_time_points)

## Continúa una partida guardada (RunSave): la oleada `cleared` ya estaba superada.
func resume(cleared: int, p_score: int, p_kills: int, p_level: LevelData = null, p_time: float = 0.0) -> void:
	start(p_level)
	combat_time = p_time
	wave = maxi(cleared, 0)
	score = p_score
	kills = p_kills
	alive_changed.emit(0, 0)

## Menú de pausa → "Reiniciar oleada": retira la horda viva y vuelve a empezar
## la oleada actual tras una cuenta atrás corta (las mejoras se conservan).
func restart_wave() -> void:
	if net_proxy != null or endurance:
		return   # en Resistencia no hay segunda oportunidad
	for z: Zombie in _alive.duplicate():
		z.deactivate()
	_alive.clear()
	_pending_picks.clear()
	if mission != null:
		mission.stop()
	FX.ribbon_clear_all()  # sin colas de estela colgadas tras reiniciar
	wave = maxi(wave - 1, 0)
	phase = Phase.INTERMISSION
	# Sin mejoras pendientes el descanso dura 3 s (ver INTERMISSION): antes, desde la oleada 2, no había pausa.
	_phase_t = 0.0 if wave > 0 else intermission_time - 2.0
	for p: Node in get_tree().get_nodes_in_group(&"player"):
		var m := p as MechaController
		if m != null:
			m.health = m.max_health
			m.energy = m.max_energy
			m.health_changed.emit(m.health, m.max_health)
	alive_changed.emit(0, 0)

## Tras ganar un nivel: la misma partida sigue sin final, con la mejora de esa oleada.
func continue_survival() -> void:
	if net_proxy != null or phase != Phase.VICTORY:
		return
	level = null
	_start_intermission()

func is_running() -> bool:
	return phase != Phase.IDLE

func alive_count() -> int:
	return _net_alive if net_proxy != null else _alive.size()

func _physics_process(delta: float) -> void:
	if phase == Phase.SPAWNING or phase == Phase.CLEARING:
		combat_time += delta
	if net_proxy != null:
		return
	if endurance:
		_tick_endurance(delta)
	_phase_t += delta
	_recall_strays(delta)
	match phase:
		Phase.SPAWNING:
			if mission != null and mission.holds_spawn():
				return
			_spawn_t -= delta
			var cap: int = mini(_current.max_alive, hard_alive_cap)
			while _spawn_t <= 0.0 and _budget > 0 and _alive.size() < cap:
				_spawn_one()
				_spawn_t += _current.spawn_interval
			if _spawn_t < 0.0:
				_spawn_t = 0.0
			if _budget <= 0:
				phase = Phase.CLEARING
		Phase.CLEARING:
			if _alive.is_empty() and (mission == null or not mission.blocks_clear()):
				_on_wave_cleared()
		Phase.INTERMISSION:
			if _phase_t >= intermission_time or (wave > 0 and _pending_picks.is_empty() and _phase_t >= 3.0):
				_begin_wave()

func _begin_wave() -> void:
	_pending_picks.clear()
	wave += 1
	_current = _wave_data(wave)
	_budget = level.budget_for(wave, _current.budget) if level != null else _current.budget
	_spawn_t = 0.0
	_wave_time = 0.0
	_wave_hurt = false
	if endurance:
		Zombie.threat = 1.0 + THREAT_STEP * float(maxi(wave - THREAT_FROM, 0))
	if is_boss_wave(wave):
		_budget = int(_budget * 0.5)   # la escolta es media oleada
		_spawn_boss()
	phase = Phase.SPAWNING
	wave_started.emit(wave)
	alive_changed.emit(_alive.size(), _budget)
	if mission != null:
		mission.begin_wave(wave, level)

## Refuerzos mientras un objetivo sigue pendiente y ya no queda nadie en pie.
func reinforce(budget: int) -> void:
	if phase == Phase.CLEARING and net_proxy == null:
		_budget = budget
		phase = Phase.SPAWNING

## Mapa grande: quien quedó muy lejos de todos y fuera de la vista reaparece cerca, para que la
## oleada no termine buscando al último zombi. Revisa a uno por vez.
const STRAY_DIST: float = 165.0
var _stray_i: int = 0
func _recall_strays(delta: float) -> void:
	_stray_t -= delta
	if _stray_t > 0.0 or _alive.is_empty():
		return
	_stray_t = 0.25
	_stray_i = (_stray_i + 1) % _alive.size()
	var z: Zombie = _alive[_stray_i]
	if not is_instance_valid(z) or not z.active or z is BossZombie:
		return
	for v: Node3D in Zombie.victims(get_tree()):
		if v.global_position.distance_to(z.global_position) < STRAY_DIST:
			return
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null and cam.is_position_in_frustum(z.global_position) and cam.global_position.distance_to(z.global_position) < 260.0:
		return
	var p: Vector3 = _pick_spawn_point(true)
	z.global_position = p + (Vector3.UP * 14.0 if z is DroneZombie else Vector3.ZERO)
	z.velocity = Vector3.ZERO
	z.reset_physics_interpolation()

func _wave_data(n: int) -> WaveData:
	if _waves.is_empty():
		var w := WaveData.new()
		w.budget = 8 + n * 4
		return w
	if n <= _waves.size():
		return _waves[n - 1]
	var last: WaveData = _waves[-1]
	var w := last.duplicate() as WaveData
	w.budget = int(last.budget * pow(1.2, n - _waves.size()))
	w.max_alive = mini(last.max_alive + 2 * (n - _waves.size()), hard_alive_cap)
	return w

func _on_wave_cleared() -> void:
	var won: bool = level != null and wave >= level.last_wave
	if won:
		phase = Phase.VICTORY   # antes de avisar: el guardado ya no ofrece repetir este nivel a medias
	if endurance:
		_award("clear", CLEAR_BONUS * wave)
		if not _wave_hurt:
			_award("flawless", FLAWLESS_BONUS * wave)
	wave_cleared.emit(wave)
	# Entre oleadas el equipo repara: vuelven las placas y se quitan las penalizaciones.
	for g: StringName in [&"player", &"allies"]:
		for n: Node in get_tree().get_nodes_in_group(g):
			if n is MechaController and (n as MechaController).zones != null:
				(n as MechaController).zones.repair(1.0)
	if wave > best_wave:
		best_wave = wave
		_save_progress()
	if won:
		level_completed.emit(level)
		return
	_start_intermission()

func _start_intermission() -> void:
	phase = Phase.INTERMISSION
	_phase_t = 0.0
	intermission_started.emit(intermission_time)
	# Ofrecer 3 mejoras a cada jugador.
	for p: Node in get_tree().get_nodes_in_group(&"player"):
		var up := p.get_node_or_null("Upgrades") as UpgradeManager
		if up == null:
			continue
		var choices: Array = up.roll(3)
		if choices.is_empty():
			continue
		var idx: int = int(p.get("player_index"))
		_pending_picks[idx] = choices
		upgrade_offered.emit(idx, choices)

## Lo llama el HUD cuando un jugador elige una carta (0..2).
func choose_upgrade(player_index: int, choice: int) -> bool:
	if not _pending_picks.has(player_index):
		return false
	var choices: Array = _pending_picks[player_index]
	if choice < 0 or choice >= choices.size():
		return false
	if net_proxy != null:
		_pending_picks.erase(player_index)
		net_proxy.call(&"request_upgrade", choice)
		return true
	for p: Node in get_tree().get_nodes_in_group(&"player"):
		if int(p.get("player_index")) == player_index:
			(p.get_node("Upgrades") as UpgradeManager).apply(choices[choice])
	_pending_picks.erase(player_index)
	return true

func pending_choices(player_index: int) -> Array:
	return _pending_picks.get(player_index, [])

## Red (N1), cliente: aplica el estado de la partida que manda el anfitrión y emite
## las mismas señales que emitiría la simulación local (el HUD no nota la diferencia).
func net_apply(p_phase: int, p_wave: int, p_score: int, p_kills: int, p_time_left: float, p_alive: int, p_level: int = 0) -> void:
	var prev_phase: Phase = phase
	var prev_wave: int = wave
	phase = p_phase as Phase
	score = p_score
	kills = p_kills
	if p_level != (level.number if level != null else 0):
		level = LevelData.by_number(p_level)
	if phase == Phase.INTERMISSION:
		_phase_t = intermission_time - p_time_left
	if p_wave != prev_wave:
		wave = p_wave
		if p_wave > prev_wave and p_wave > 0:
			wave_started.emit(p_wave)
	if phase == Phase.INTERMISSION and prev_phase != Phase.INTERMISSION and prev_phase != Phase.IDLE:
		wave_cleared.emit(wave)
		intermission_started.emit(p_time_left)
	elif phase == Phase.VICTORY and prev_phase != Phase.VICTORY and level != null:
		if prev_phase != Phase.IDLE:   # quien entra con el nivel ya ganado solo ve el resultado
			wave_cleared.emit(wave)
		level_completed.emit(level)
	if p_alive != _net_alive:
		_net_alive = p_alive
		alive_changed.emit(p_alive, 0)

## Red (N1), cliente: el anfitrión ofrece mejoras a este jugador.
func net_offer(choices: Array) -> void:
	_pending_picks[0] = choices
	upgrade_offered.emit(0, choices)

func time_left() -> float:
	return maxf(intermission_time - _phase_t, 0.0) if phase == Phase.INTERMISSION else 0.0

# =====================================================================
# Aparición y pool
# =====================================================================
func _spawn_one() -> void:
	var id: StringName = _pick_type()
	var data: ZombieData = _types.get(id)
	if data == null:
		_budget = 0
		return
	if data.threat_cost > _budget and id != &"runner":
		id = &"runner"
		data = _types.get(id, data)
	var z: Zombie = _take_from_pool(id)
	z.skill = skill_for(wave)
	z.activate(_pick_spawn_point() + Vector3(randf_range(-4.0, 4.0), 0.0, randf_range(-4.0, 4.0)))
	if z is DroneZombie and not endurance and randf() < 0.35:
		(z as DroneZombie).fly_high()
	_alive.append(z)
	_budget -= data.threat_cost
	alive_changed.emit(_alive.size(), _budget)

## Dificultad de los enemigos (0..1): plana en las dos primeras oleadas, al máximo en la 14.
static func skill_for(n: int) -> float:
	return clampf((n - 2) / 12.0, 0.0, 1.0)

func is_boss_wave(n: int) -> bool:
	return n > 0 and n % BOSS_EVERY == 0 and _types.has(BOSS_ID) and not NetSession.is_online()

func _spawn_boss() -> void:
	var b := _take_from_pool(BOSS_ID) as BossZombie
	b.toughness = 1.0 + 0.5 * (wave / BOSS_EVERY - 1)
	if not b.roar.is_connected(_on_boss_roar):
		b.roar.connect(_on_boss_roar)
	b.activate(_pick_spawn_point())
	_alive.append(b)
	boss_spawned.emit(b)

## El rugido trae refuerzos: enjambre extra alrededor del jefe (respeta el tope de vivos).
func _on_boss_roar(b: BossZombie) -> void:
	for i: int in 5:
		if _alive.size() >= hard_alive_cap:
			return
		var z: Zombie = _take_from_pool(&"runner")
		var a: float = TAU * i / 5.0
		z.activate(b.global_position + Vector3(cos(a), 0.0, sin(a)) * 11.0 + Vector3.UP)
		_alive.append(z)
	alive_changed.emit(_alive.size(), _budget)

func _pick_type() -> StringName:
	var total: float = 0.0
	for k: Variant in _current.mix:
		if _types.has(StringName(k)):
			total += float(_current.mix[k])
	var r: float = randf() * total
	for k: Variant in _current.mix:
		if not _types.has(StringName(k)):
			continue
		r -= float(_current.mix[k])
		if r <= 0.0:
			return StringName(k)
	return &"runner"

## Construye los zombis por adelantado (HordeWarmup). Lo pide el HUD al abrir el hangar.
func prewarm() -> void:
	if net_proxy != null or get_node_or_null("HordeWarmup") != null:
		return
	var w := HordeWarmup.new()
	w.name = "HordeWarmup"
	w.director = self
	add_child(w)

func _take_from_pool(id: StringName) -> Zombie:
	var pool: Array = _pools[id]
	for i: int in range(pool.size() - 1, -1, -1):
		if not is_instance_valid(pool[i]):
			pool.remove_at(i)   # liberado desde fuera: sin esto la oleada quedaba trabada
	for z: Zombie in pool:
		if z.is_free():
			return z
	return add_to_pool(id)

func add_to_pool(id: StringName) -> Zombie:
	var nz: Zombie = Zombie.create(_types[id])
	nz.died.connect(_on_zombie_died)
	add_child(nz)
	(_pools[id] as Array).append(nz)
	return nz

func _on_zombie_died(z: Zombie) -> void:
	_alive.erase(z)
	kills += 1
	var pts: int = z.data.score * maxi(wave, 1)
	if endurance and phase != Phase.OVER:
		chain += 1
		best_chain = maxi(best_chain, chain)
		_chain_t = CHAIN_WINDOW
		_award("kills", pts)
		_award("chain", int(float(pts) * (chain_mult() - 1.0)))
	elif phase != Phase.OVER:
		score += pts
	zombie_killed.emit(z)
	alive_changed.emit(_alive.size(), _budget)

## Prefiere puntos lejos de los jugadores y fuera de la vista de la cámara.
## recall: el punto es para devolver a un perdido, así que manda el jugador y no el sector.
func _pick_spawn_point(recall: bool = false) -> Vector3:
	if mission != null and not recall:
		var area: Array = mission.spawn_area()
		if not area.is_empty():
			var at: Vector3 = _pick_in_area(area[0], area[1])
			if at != Vector3.INF:
				return at
	if _spawn_points.is_empty():
		var a: float = randf() * TAU
		return Vector3(cos(a), 0.0, sin(a)) * 100.0
	var players: Array[Node3D] = []
	for p: Node in get_tree().get_nodes_in_group(&"player"):
		players.append(p as Node3D)
	# Defensa: la mitad de la oleada va por el reactor, venga el jugador o no.
	var guarded: Node3D = mission.spawn_focus() if mission != null else null
	if guarded != null and randf() < 0.6:
		players = [guarded]
	var cam: Camera3D = get_viewport().get_camera_3d()
	var best: Vector3 = _spawn_points[0].global_position
	var best_score: float = -INF
	for sp: Node3D in _spawn_points:
		var pos: Vector3 = sp.global_position
		var nearest: float = INF
		for pl: Node3D in players:
			nearest = minf(nearest, pos.distance_to(pl.global_position))
		var s: float = randf() * 30.0
		s += 40.0 if nearest >= spawn_min_distance else -100.0
		s -= absf(nearest - 90.0) * 0.3
		if cam != null:
			var to: Vector3 = (pos - cam.global_position).normalized()
			if (-cam.global_basis.z).dot(to) < 0.3:
				s += 25.0
		if s > best_score:
			best_score = s
			best = pos
	return best

## Aparición dentro de un sector: a más de AREA_GAP de los jugadores y mejor a su espalda.
const AREA_GAP: float = 42.0
func _pick_in_area(center: Vector3, radius: float) -> Vector3:
	var cam: Camera3D = get_viewport().get_camera_3d()
	var best: Vector3 = Vector3.INF
	var best_score: float = -INF
	for sp: Node3D in _spawn_points:
		var pos: Vector3 = sp.global_position
		if Vector2(pos.x - center.x, pos.z - center.z).length() > radius:
			continue
		var s: float = randf() * 40.0
		var near: bool = false
		for pl: Node in get_tree().get_nodes_in_group(&"player"):
			near = near or pos.distance_to((pl as Node3D).global_position) < AREA_GAP
		if near:
			continue
		if cam != null and (-cam.global_basis.z).dot((pos - cam.global_position).normalized()) < 0.3:
			s += 25.0
		if s > best_score:
			best_score = s
			best = pos
	return best

## Lo que queda por soltar en esta oleada (lo reparte la misión entre sectores).
func budget_left() -> int:
	return _budget

# =====================================================================
# Progreso persistente
# =====================================================================
func _load_progress() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		best_wave = int(cfg.get_value("horde", "best_wave", 0))

func _save_progress() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	cfg.set_value("horde", "best_wave", best_wave)
	cfg.set_value("horde", "total_kills", int(cfg.get_value("horde", "total_kills", 0)) + kills)
	cfg.save(SAVE_PATH)
