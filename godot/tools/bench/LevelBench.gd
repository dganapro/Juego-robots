extends Node
## Mide la dificultad de un nivel: piloto que pulsa botones al azar, sin ayudas ni vida infinita.
##   godot --headless --path godot res://tools/bench/LevelBench.tscn -- [--level=1] [--seed=1] [--allies=2] [--speed=5]
## Con --missions=1 el piloto va hacia el objetivo de la oleada (o el enemigo más cercano) y lo ataca.
## Imprime por partida: segundos por oleada, caídas y vida mínima. Compara antes y después de un ajuste.

const IN := preload("res://autoloads/InputSetup.gd")
const MOVES: Array[StringName] = [IN.MOVE_FORWARD, IN.MOVE_LEFT, IN.MOVE_RIGHT, IN.MOVE_BACK]
const ACTS: Array[StringName] = [IN.QUICK_BOOST, IN.MELEE, IN.FIRE_SECONDARY, IN.LOCK_ON, IN.SPECIAL]

var _level: int = 1
var _seed: int = 1
var _rng := RandomNumberGenerator.new()
var _gv3: MechaController
var _dir: WaveDirector
var _bot_t: float = 0.0
var _falls: int = 0
var _was_alive: bool = true
var _low: float = 1.0
var _wave_low: float = 1.0
var _marks: PackedStringArray = []
var _last: float = 0.0
var _t: float = 0.0
var _allies: int = 2
var _missions: bool = false
var _mission: MissionDirector
var _limit: float = 420.0
var _done: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--level="):
			_level = int(a.get_slice("=", 1))
		elif a.begins_with("--seed="):
			_seed = int(a.get_slice("=", 1))
		elif a.begins_with("--allies="):
			_allies = int(a.get_slice("=", 1))
		elif a.begins_with("--missions="):
			_missions = a.get_slice("=", 1) == "1"
			_limit = 900.0
		elif a.begins_with("--speed="):
			Engine.time_scale = float(a.get_slice("=", 1))
			Engine.physics_ticks_per_second = int(60 * Engine.time_scale)
			Engine.max_physics_steps_per_frame = 32
	await _run()
	get_tree().quit()

func _run() -> void:
	seed(_seed)
	_rng.seed = _seed
	_falls = 0
	_low = 1.0
	_wave_low = 1.0
	_last = 0.0
	_t = 0.0
	_marks = []
	_done = false
	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().process_frame
	await get_tree().process_frame
	_gv3 = main.get_node("GV3") as MechaController
	_dir = main.get_node("WaveDirector") as WaveDirector
	var hud := main.get_node_or_null("HUD") as HUD
	if hud != null and hud.hangar_screen != null and hud.hangar_screen.is_open():
		hud.hangar_screen.close(true)
	_dir.wave_cleared.connect(func(w: int) -> void:
		_marks.append("%d: %.0f s (vida %d %%)" % [w, _dir.combat_time - _last, int(_wave_low * 100.0)])
		_last = _dir.combat_time
		_wave_low = 1.0)
	if _missions:
		_mission = MissionDirector.new()
		main.add_child(_mission)
		_mission.bind(_dir, _gv3)
		_mission.objective_done.connect(func(k: String) -> void: _marks.append("%s ok a los %.0f s" % [k, _t]))
		_mission.objective_failed.connect(func(k: String) -> void: _marks.append("%s PERDIDO" % k))
	_dir.level_completed.connect(func(_l: LevelData) -> void: _done = true)
	var squad := SquadController.new()
	squad.leader = _gv3
	main.add_child(squad)
	var lv: LevelData = LevelData.by_number(_level)
	await squad.set_count(_allies)
	_dir.first_delay = 0.1
	_dir.start(lv)
	while not _done and _t < _limit:
		await get_tree().physics_frame
	print("NIVEL %d · semilla %d · %s · combate %.0f s · caídas %d · vida mínima %d %% · aliados %d · %s" % [_level, _seed, "GANA" if _done else "SIN TERMINAR (oleada %d)" % _dir.wave,
		_dir.combat_time, _falls, int(_low * 100.0), squad.allies.size(), " | ".join(_marks)])
	if not _done:   # quién quedó vivo y dónde: delata a un enemigo atascado
		print("  mecha en %s · forma %s" % [_gv3.global_position.round(), _gv3.mode])
		for n: Node in get_tree().get_nodes_in_group(&"enemies"):
			var z := n as Zombie
			if z != null:
				print("  %s en %s · vel %s · estado %s · vida %.0f" % [z.data.id, z.global_position.round(), z.velocity.round(), Zombie.Z.keys()[z.state], z.health])

func _physics_process(delta: float) -> void:
	if _dir == null or not is_instance_valid(_gv3):
		return
	get_tree().paused = false
	_t += delta
	if _was_alive and not _gv3.alive:
		_falls += 1
	_was_alive = _gv3.alive
	if _gv3.alive:
		_low = minf(_low, _gv3.health / _gv3.max_health)
		_wave_low = minf(_wave_low, _gv3.health / _gv3.max_health)
	if not _dir.pending_choices(0).is_empty():
		_dir.choose_upgrade(0, _rng.randi() % 3)
	if _missions:
		_seek()
	_bot_t -= delta
	if _bot_t > 0.0:
		return
	_bot_t = 0.35
	for a: StringName in MOVES + ACTS:
		Input.action_release(a)
	# E19: como una persona, saca la espada de cerca y vuelve a las armas de lejos.
	var near: bool = not EnemyRegistry.near(get_tree(), _gv3.global_position, 11.0).is_empty()
	_gv3.loadout.set_loadout(Loadout.Set.BLADE if near and _rng.randf() < 0.6 else Loadout.Set.GUNS)
	Input.action_press(IN.FIRE_PRIMARY)
	if _missions:
		_drive()
		return
	Input.action_press(MOVES[_rng.randi() % MOVES.size()])
	Input.action_press(ACTS[_rng.randi() % ACTS.size()])


## Mira hacia el objetivo o, si no hay, hacia el enemigo más cercano.
var _goal: Vector3 = Vector3.ZERO
func _seek() -> void:
	var best: float = INF
	var me: Vector3 = _gv3.global_position
	_goal = me
	if _mission.state == "travel":
		_goal = (_mission.sector()[1] as Vector3) if _mission.kind == "sweep" else MissionDirector.REACTOR
	elif not _mission.targets.is_empty():
		for t: MissionTarget in _mission.targets:
			if is_instance_valid(t) and me.distance_to(t.global_position) < best:
				best = me.distance_to(t.global_position)
				_goal = t.get_aim_point()
	else:
		for e: Node3D in EnemyRegistry.all(get_tree()):
			if e is Zombie and me.distance_to(e.global_position) < best:
				best = me.distance_to(e.global_position)
				_goal = (e as Zombie).get_aim_point()
	var to: Vector3 = _goal - (me + Vector3.UP * 6.0)
	_gv3.camera_rig.yaw = atan2(-to.x, -to.z)
	_gv3.camera_rig.pitch = atan2(to.y, Vector2(to.x, to.z).length())

func _drive() -> void:
	var d: float = _gv3.global_position.distance_to(_goal)
	var flat: float = Vector2(_goal.x - _gv3.global_position.x, _goal.z - _gv3.global_position.z).length()
	Input.action_release(IN.MOVE_BACK)
	if not _mission.targets.is_empty() and not _mission.targets[0].has_dome() and _mission.kind == "beacons" and flat < 48.0:
		Input.action_release(IN.MOVE_FORWARD)
		Input.action_press(IN.MOVE_BACK)
	elif d > 14.0:
		Input.action_press(IN.MOVE_FORWARD)
	if d > 40.0:
		Input.action_press(IN.SPRINT)
	else:
		Input.action_release(IN.SPRINT)
		Input.action_press(ACTS[_rng.randi() % ACTS.size()])
	if _rng.randf() < 0.35:   # rodea lo que tape el paso
		Input.action_press(IN.MOVE_LEFT if _rng.randf() < 0.5 else IN.MOVE_RIGHT)
	if _goal.y > _gv3.global_position.y + 9.0 or _rng.randf() < 0.08:
		Input.action_press(IN.JUMP_ASCEND)
	else:
		Input.action_release(IN.JUMP_ASCEND)
