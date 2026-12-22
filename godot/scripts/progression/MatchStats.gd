class_name MatchStats
extends Node
## Métricas automáticas de partida (vertical slice · Etapa 1).
## Escucha señales que YA existían (no cambia firmas ni capas) y registra:
##   · tiempo de juego y tiempo por oleada (con muertes, daño recibido y bajas de cada una)
##   · golpes usados por tipo (combo, pesado, lanzador, remate, aéreo, picado,
##     cargado, especial) e impactos por tipo → "golpes más usados"
##   · disparos (ráfaga / cañón), Quick Boost, transformaciones, habilidades de
##     vehículo, Full Burst, rupturas, mejor cadena BREAK, piezas equipadas/recicladas
##   · muertes del jugador, daño hecho y recibido, bajas por tipo de zombi
##   · tiempo por chasis y por forma (robot / vehículo / guardián)
## Resumen:
##   · en vivo en el menú de pausa (página «Estadísticas», con botón Copiar)
##   · al terminar (Salir, cerrar la ventana) y en cada oleada superada se guarda
##     user://stats/ultima_partida.json y se añade a user://stats/historial.json
##     (últimas 30 partidas). En web, user:// vive en el almacenamiento del navegador.

signal updated

const DIR: String = "user://stats/"
const LAST_FILE: String = "ultima_partida.json"
const HISTORY_FILE: String = "historial.json"
const HISTORY_MAX: int = 30
const VERSION: String = "3.4-etapa4"

## Carpeta de salida (las pruebas usan otra).
var out_dir: String = DIR
var mecha: MechaController
var director: WaveDirector

var started_unix: int = 0
var play_time: float = 0.0
var attacks: Dictionary = {}        # tipo de golpe → veces iniciado
var hits: Dictionary = {}           # tipo de golpe → impactos conectados
var shots: Dictionary = {"rafaga": 0, "canon": 0}
var kills_by_type: Dictionary = {}  # id de zombi → bajas
var waves: Array[Dictionary] = []   # {wave, time, deaths, damage_taken, kills, cleared}
var deaths: int = 0
var damage_dealt: float = 0.0
var damage_taken: float = 0.0
var quick_boosts: int = 0
var transforms: int = 0
var vehicle_abilities: int = 0
var full_bursts: int = 0
var breaks: int = 0
var best_chain: int = 0
var parts_equipped: int = 0
var parts_salvaged: int = 0
var time_by_chassis: Dictionary = {}  # id → s
var time_by_form: Dictionary = {"robot": 0.0, "vehiculo": 0.0, "guardian": 0.0}
var finished_reason: String = ""
# Etapa 4 · peso y carga
var mass_time: float = 0.0          # Σ masa·dt (para la media ponderada)
var overload_time: float = 0.0      # s con peso > 100 %
var en_overload_time: float = 0.0   # s con carga EN > 100 %
var overload_salvaged: int = 0      # piezas recicladas por superar el 110 %
var load_state: Dictionary = {}     # último estado recibido (load_changed)
## Habilidades propias de chasis (Kage-Pyro, M-9…): usos, tiempo y daño.
var abilities: Dictionary = {}
## Uso de modos por chasis: id → {robot, vehiculo, guardian} en s (M-9: jeep/helicóptero).
var form_by_chassis: Dictionary = {}

var _wave_open: Dictionary = {}
var _last_state: StringName = &""

func _ready() -> void:
	reset()
	_bind.call_deferred()

func _bind() -> void:
	for p: Node in get_tree().get_nodes_in_group(&"player"):
		if int(p.get("player_index")) == 0:
			mecha = p as MechaController
	director = get_parent().find_child("WaveDirector", true, false) as WaveDirector if get_parent() != null else null
	if mecha != null:
		mecha.died.connect(_on_died)
		mecha.mode_changed.connect(func(_m: MechaController.Mode) -> void: transforms += 1)
		mecha.state_changed.connect(_on_state)
		var melee := mecha.get_node_or_null("MeleeSystem") as MeleeSystem
		if melee != null:
			melee.attack_started.connect(func(label: String) -> void: _inc(attacks, label))
			melee.hit_landed.connect(func(_t: Node3D, _d: float, _b: bool) -> void:
				_inc(hits, melee.last_label)
				if melee.fusion_active:
					_add_ability("golpes_fusion", 1.0))
			melee.ability_event.connect(_on_ability)
		var vab := mecha.get_node_or_null("VehicleAbility") as VehicleAbility
		if vab != null:
			vab.used.connect(func(k: ChassisData.VehicleSpecial) -> void:
				if k == ChassisData.VehicleSpecial.SHURIKEN_DIVE:
					_add_ability("picadas", 1.0))
			vab.dive_shurikens.connect(func(n: int) -> void: _add_ability("shurikens_picada", float(n)))
		var weapons := mecha.get_node_or_null("WeaponSystem") as WeaponSystem
		if weapons != null:
			weapons.fired.connect(func(heavy: bool) -> void: _inc(shots, "canon" if heavy else "rafaga"))
			weapons.salvo_fired.connect(func(n: int) -> void:
				if weapons.is_shuriken_salvo():
					_add_ability("shuriken_salvas", 1.0)
					_add_ability("shurikens", float(n)))
		var ab := mecha.get_node_or_null("VehicleAbility") as VehicleAbility
		if ab != null:
			ab.used.connect(func(_k: ChassisData.VehicleSpecial) -> void: vehicle_abilities += 1)
		var build := mecha.get_node_or_null("Build") as BuildManager
		if build != null:
			build.part_equipped.connect(func(_p: PartData, salvaged: bool) -> void:
				if salvaged:
					parts_salvaged += 1
				else:
					parts_equipped += 1)
			build.load_changed.connect(func(st: Dictionary) -> void: load_state = st)
			build.part_overload_salvaged.connect(func(_p: PartData, _a: Dictionary) -> void: overload_salvaged += 1)
			load_state = build.load_state()
	if director != null:
		director.wave_started.connect(_on_wave_started)
		director.wave_cleared.connect(_on_wave_cleared)
		director.zombie_killed.connect(_on_kill)
	GameFeelManager.impact_registered.connect(_on_impact)
	GameFeelManager.break_registered.connect(func(_p: Vector3, _b: bool) -> void:
		breaks += 1
		best_chain = maxi(best_chain, GameFeelManager.current_break_chain()))

func reset() -> void:
	started_unix = int(Time.get_unix_time_from_system())
	play_time = 0.0
	attacks.clear()
	hits.clear()
	shots = {"rafaga": 0, "canon": 0}
	kills_by_type.clear()
	waves.clear()
	deaths = 0
	damage_dealt = 0.0
	damage_taken = 0.0
	quick_boosts = 0
	transforms = 0
	vehicle_abilities = 0
	full_bursts = 0
	breaks = 0
	best_chain = 0
	parts_equipped = 0
	parts_salvaged = 0
	time_by_chassis.clear()
	time_by_form = {"robot": 0.0, "vehiculo": 0.0, "guardian": 0.0}
	finished_reason = ""
	mass_time = 0.0
	overload_time = 0.0
	en_overload_time = 0.0
	overload_salvaged = 0
	abilities.clear()
	form_by_chassis.clear()
	_wave_open.clear()

func _process(delta: float) -> void:
	play_time += delta
	if not _wave_open.is_empty():
		_wave_open.time = float(_wave_open.time) + delta
	if mecha != null and mecha.chassis != null:
		var cid: String = String(mecha.chassis.id)
		time_by_chassis[cid] = float(time_by_chassis.get(cid, 0.0)) + delta
		var form: String = "vehiculo" if mecha.mode == MechaController.Mode.JET else ("guardian" if mecha.mode == MechaController.Mode.GUARDIAN else "robot")
		time_by_form[form] = float(time_by_form[form]) + delta
		if not form_by_chassis.has(cid):
			form_by_chassis[cid] = {"robot": 0.0, "vehiculo": 0.0, "guardian": 0.0}
		form_by_chassis[cid][form] = float(form_by_chassis[cid][form]) + delta
		var ms := mecha.get_node_or_null("MeleeSystem") as MeleeSystem
		if ms != null and ms.fusion_active:
			_add_ability("fusion_s", delta)
	if not load_state.is_empty():
		mass_time += float(load_state.mass) * delta
		if bool(load_state.overloaded):
			overload_time += delta
		if bool(load_state.en_overloaded):
			en_overload_time += delta

## Masa media del armado ponderada por tiempo (t).
func average_mass() -> float:
	return mass_time / play_time if play_time > 0.0 else float(load_state.get("mass", 0.0))

# =====================================================================
# Señales
# =====================================================================
## Eventos de habilidades de chasis → claves legibles de "habilidades_chasis".
const ABILITY_KEYS: Dictionary = {&"fusion": "fusion_usos", &"infierno": "infierno_usos", &"quemadura": "quemadura_dano",
	&"berserker": "berserker_usos", &"golpe_berserker": "golpes_berserker"}
func _on_ability(kind: StringName, v: float) -> void:
	_add_ability(ABILITY_KEYS.get(kind, String(kind)), v)

func _add_ability(key: String, v: float) -> void:
	abilities[key] = float(abilities.get(key, 0.0)) + v

func _inc(d: Dictionary, key: String, n: int = 1) -> void:
	d[key] = int(d.get(key, 0)) + n

func _on_state(state_name: StringName) -> void:
	if state_name == _last_state:
		return
	_last_state = state_name
	match state_name:
		&"QuickBoost":
			quick_boosts += 1
		&"FullBurst":
			full_bursts += 1

func _on_died() -> void:
	deaths += 1
	if not _wave_open.is_empty():
		_wave_open.deaths = int(_wave_open.deaths) + 1

func _on_impact(_pos: Vector3, damage: float, _heavy: bool, target_is_player: bool) -> void:
	if target_is_player:
		damage_taken += damage
		if not _wave_open.is_empty():
			_wave_open.damage_taken = float(_wave_open.damage_taken) + damage
	else:
		damage_dealt += damage

func _on_kill(z: Zombie) -> void:
	if z != null and z.killed_by_ally:
		return
	var id: String = String(z.data.id) if z != null and z.data != null else "?"
	_inc(kills_by_type, id)
	if not _wave_open.is_empty():
		_wave_open.kills = int(_wave_open.kills) + 1

func _on_wave_started(w: int) -> void:
	if not _wave_open.is_empty():
		_close_wave(false)  # p. ej. reinicio de oleada desde la pausa
	_wave_open = {"wave": w, "time": 0.0, "deaths": 0, "damage_taken": 0.0, "kills": 0, "cleared": false}

func _on_wave_cleared(w: int) -> void:
	if _wave_open.is_empty() or int(_wave_open.wave) != w:
		_wave_open = {"wave": w, "time": 0.0, "deaths": 0, "damage_taken": 0.0, "kills": 0, "cleared": false}
	_close_wave(true)
	save_last()  # instantánea: en web no hay aviso fiable al cerrar la pestaña

func _close_wave(cleared: bool) -> void:
	_wave_open.cleared = cleared
	_wave_open.time = snappedf(float(_wave_open.time), 0.1)
	_wave_open.damage_taken = roundf(float(_wave_open.damage_taken))
	waves.append(_wave_open.duplicate())
	_wave_open.clear()
	updated.emit()

# =====================================================================
# Resumen
# =====================================================================
## Los N golpes más usados: [[tipo, veces, impactos], ...] ordenados por uso.
func top_attacks(n: int = 3) -> Array:
	var rows: Array = []
	for k: String in attacks:
		rows.append([k, int(attacks[k]), int(hits.get(k, 0))])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	return rows.slice(0, n)

func to_dict() -> Dictionary:
	var wave_list: Array = waves.duplicate(true)
	if not _wave_open.is_empty():
		var cur: Dictionary = _wave_open.duplicate()
		cur["en_curso"] = true
		wave_list.append(cur)
	return {
		"version": VERSION,
		"inicio_unix": started_unix,
		"fin": finished_reason,
		"tiempo_juego_s": snappedf(play_time, 0.1),
		"chasis": String(mecha.chassis.id) if mecha != null and mecha.chassis != null else "",
		"oleadas": wave_list,
		"golpes_iniciados": attacks.duplicate(),
		"golpes_impactos": hits.duplicate(),
		"golpes_top": top_attacks(3),
		"disparos": shots.duplicate(),
		"muertes": deaths,
		"bajas_por_tipo": kills_by_type.duplicate(),
		"dano_hecho": roundf(damage_dealt),
		"dano_recibido": roundf(damage_taken),
		"quick_boost": quick_boosts,
		"transformaciones": transforms,
		"habilidad_vehiculo": vehicle_abilities,
		"full_burst": full_bursts,
		"rupturas": breaks,
		"mejor_cadena": best_chain,
		"piezas_equipadas": parts_equipped,
		"piezas_recicladas": parts_salvaged,
		"tiempo_por_chasis_s": _rounded(time_by_chassis),
		"tiempo_por_forma_s": _rounded(time_by_form),
		"peso_medio_t": snappedf(average_mass(), 0.1),
		"tiempo_sobrecarga_s": snappedf(overload_time, 0.1),
		"tiempo_sobrecarga_en_s": snappedf(en_overload_time, 0.1),
		"recicladas_por_peso": overload_salvaged,
		"habilidades_chasis": _rounded(abilities),
		"forma_por_chasis_s": _form_by_chassis_rounded(),
	}

func _form_by_chassis_rounded() -> Dictionary:
	var out: Dictionary = {}
	for k: Variant in form_by_chassis:
		out[k] = _rounded(form_by_chassis[k])
	return out

func _rounded(d: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k: Variant in d:
		out[k] = snappedf(float(d[k]), 0.1)
	return out

const LABELS: Dictionary = {"combo": "Combo ligero", "heavy": "Pesado", "launcher": "Lanzador", "finisher": "Remate",
	"aerial": "Aéreo", "plunge": "Picado", "charged": "Cargado", "special": "Especial"}

## Texto legible (menú de pausa, portapapeles y consola al terminar).
func summary_text() -> String:
	var L: Array[String] = []
	var kills: int = 0
	for k: Variant in kills_by_type:
		kills += int(kills_by_type[k])
	L.append("PARTIDA · %s · %s de juego" % [to_dict().chasis, _clock(play_time)])
	L.append("Bajas %d · muertes %d · daño hecho %d · recibido %d" % [kills, deaths, int(damage_dealt), int(damage_taken)])
	var tops: Array[String] = []
	for r: Array in top_attacks(3):
		tops.append("%s ×%d (%d impactos)" % [LABELS.get(r[0], r[0]), r[1], r[2]])
	L.append("Golpes más usados: " + (", ".join(tops) if not tops.is_empty() else "—"))
	L.append("Disparos: ráfaga %d · cañón %d · Quick Boost %d · transformaciones %d · Full Burst %d" % [
		int(shots.rafaga), int(shots.canon), quick_boosts, transforms, full_bursts])
	L.append("Rupturas %d · mejor cadena ×%d · piezas %d equipadas / %d recicladas" % [breaks, best_chain, parts_equipped, parts_salvaged])
	L.append("Peso medio %.0f t · sobrecarga %s (EN %s) · recicladas por peso %d" % [
		average_mass(), _clock(overload_time), _clock(en_overload_time), overload_salvaged])
	for w: Dictionary in waves:
		L.append("  Oleada %d: %s · bajas %d · muertes %d · daño recibido %d%s" % [
			int(w.wave), _clock(float(w.time)), int(w.kills), int(w.deaths), int(w.damage_taken), "" if w.cleared else " (reiniciada)"])
	if not _wave_open.is_empty():
		L.append("  Oleada %d: en curso · %s" % [int(_wave_open.wave), _clock(float(_wave_open.time))])
	return "\n".join(L)

func _clock(s: float) -> String:
	return "%d:%02d" % [int(s) / 60, int(s) % 60]

# =====================================================================
# Guardado
# =====================================================================
func save_last() -> bool:
	DirAccess.make_dir_recursive_absolute(out_dir)
	var f := FileAccess.open(out_dir + LAST_FILE, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(to_dict(), "  "))
	return true

## Cierra la partida: guarda la última y la añade al historial (máx. 30).
func finish(reason: String) -> void:
	if finished_reason != "":
		return
	finished_reason = reason
	save_last()
	var history: Array = load_history()
	history.append(to_dict())
	while history.size() > HISTORY_MAX:
		history.pop_front()
	var f := FileAccess.open(out_dir + HISTORY_FILE, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(history, "  "))
	print("[MatchStats] ", reason, "\n", summary_text())

func load_history() -> Array:
	if not FileAccess.file_exists(out_dir + HISTORY_FILE):
		return []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(out_dir + HISTORY_FILE))
	return parsed if parsed is Array else []

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		finish("ventana cerrada")
