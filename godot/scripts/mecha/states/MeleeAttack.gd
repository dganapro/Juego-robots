extends MechaState
## MeleeAttack: un golpe cuerpo a cuerpo (estilo Gundam Breaker 4).
## Tipos (data["kind"]):
##   combo    → ligero en tierra (encadena N golpes)
##   aerial   → ligero en el aire (el mecha queda suspendido)
##   heavy    → pesado; según el contexto se resuelve como heavy / launcher / finisher.
##              Si se MANTIENE el botón, entra en carga: nivel 1 (0,45 s) y 2 (1,0 s).
##   plunge   → pesado en el aire: picado vertical con explosión al aterrizar
##   special  → habilidad de firma del chasis
##   shot     → disparo a quemarropa dentro del combo: tras conectar un golpe, el arma de fuego
##              remata al mismo blanco y el siguiente ligero continúa la cadena donde iba
## Fases: [carga] → preparación → activo (golpea) → recuperación.
##  · Embestida hacia el blanco al empezar, frenada a distancia de corte.
##  · Ligero durante el golpe encadena; pesado durante el golpe = lanzador/remate.
##  · Desde step.cancel_after: Quick Boost, especial o DISPARO cancelan el golpe.
##    E13: con dash cuesta energía extra hasta media recuperación, y los pesados tardan más.
##  · exit() deja siempre limpio: pose, invulnerabilidades, hoja y estela.

var _step: MeleeStep
var _index: int = 0
var _kind: StringName = &"combo"
var _label: String = "combo"
var _special: bool = false
var _total: float = 0.3
var _lunge_dir: Vector3 = Vector3.FORWARD
var _lunge_target: Node3D = null
var _active_started: bool = false
var _completed: bool = false
var _melee: MeleeSystem
var _queued_next: bool = false
var _queued_heavy: bool = false
## Ligeros de más pulsados durante el mismo golpe: pasan a los siguientes (no se pierden).
var _queued_extra: int = 0
const MAX_QUEUED: int = 2
# Carga
var _charging: bool = false
var _charge_t: float = 0.0
var _charge_level: int = 0
var _quick_label: Array = []
var _t0: float = 0.0
# Picado
var _plunge_landed: bool = false
var _erupted: bool = false
# Disparo a quemarropa
var _shooting: bool = false
var _shot_heavy: bool = false
var _shots_left: int = 0
var _shot_t: float = 0.0

const QUICK_RELEASE: float = 0.18
## Fracción de la recuperación del último ligero tras la que el combo se reinicia.
const RELOOP_RECOVERY: float = 0.5
const MAX_CHARGE_HOLD: float = 1.35
## E13: retraso de la cancelación con dash en el robot más pesado (0 en el más ligero).
const HEAVY_CANCEL_DELAY: float = 0.14
## Disparo a quemarropa: balas por ráfaga, separación (s) y espera máxima a que suba el arma.
const SHOT_COUNT: int = 3
const SHOT_GAP: float = 0.05
const SHOT_AIM: float = 0.24
const SHOT_END: float = 0.12
const SHOT_END_HEAVY: float = 0.24

func enter(data: Dictionary) -> void:
	_melee = mecha.get_node("MeleeSystem") as MeleeSystem
	_special = data.get("special", false)
	_kind = StringName(data.get("kind", &"special" if _special else &"combo"))
	_special = _kind == &"special"
	_index = int(data.get("step", 0))
	var queued: int = int(data.get("queued", 0))
	_queued_next = queued > 0
	_queued_heavy = false
	_queued_extra = maxi(queued - 1, 0)
	_completed = false
	_plunge_landed = false
	_erupted = false
	_charge_level = 0
	_charge_t = 0.0
	_t0 = 0.0
	_shooting = _kind == &"shot"
	_charging = false
	if _shooting:
		_begin_shot(bool(data.get("heavy", false)))
		return
	_charging = _kind == &"heavy" and mecha.is_on_floor() and _melee.data.charged_step != null \
		and not data.get("no_charge", false) and pressed(InputSetup.HEAVY)
	if _charging:
		# El contexto (lanzador/remate) se fija al pulsar, no al soltar.
		_quick_label = _melee.resolve(&"heavy")
		mecha.set_melee_pose(true, 0.0, 0)
		_melee.charge_changed.emit(0.0, 0)
		return
	_start_swing(_melee.resolve(_kind, _index))

func _start_swing(resolved: Array) -> void:
	_step = resolved[0]
	_label = resolved[1]
	_total = _step.total_time()
	_t0 = time_in_state
	_active_started = false
	_melee.begin_swing(_step, _index, _special, _charge_level)
	_melee.last_label = _label
	_melee.attack_started.emit(_label)
	_pick_lunge()
	if _step.lunge_speed > 0.0:
		var v: Vector3 = _lunge_dir * _step.lunge_speed
		mecha.velocity.x = v.x
		mecha.velocity.z = v.z
		thrust(0.7)
	if _label == "aerial" or _label == "plunge":
		mecha.velocity.y = maxf(mecha.velocity.y, 2.0)
		thrust(0.6)
	# Malabares: el golpe aéreo persigue en altura al enemigo lanzado.
	if _label == "aerial" and is_instance_valid(_lunge_target):
		var dy: float = (_lunge_target.global_position.y + 1.0) - mecha.global_position.y
		mecha.velocity.y = clampf(dy * 4.0, -6.0, 16.0)
	if _special:
		match _melee.data.special:
			MeleeData.Special.DRILL_DASH, MeleeData.Special.ERUPTION:
				mecha.invulnerable_time = maxf(mecha.invulnerable_time, _total)
			MeleeData.Special.BERSERKER:
				_melee.berserk_begin()
			MeleeData.Special.INFERNO_DASH:
				# Invulnerable solo durante el asalto (no en la recuperación).
				mecha.invulnerable_time = maxf(mecha.invulnerable_time, _step.startup + _step.active)
				_melee.inferno_begin()
			MeleeData.Special.OVERLOAD_SPIN:
				mecha.frontal_invulnerable_deg = 70.0
				thrust(0.4)
	if _charge_level >= 2:
		mecha.invulnerable_time = maxf(mecha.invulnerable_time, _step.startup + _step.active)
	mecha.set_melee_pose(true, 0.0, _step.sweep)

func physics_update(delta: float) -> void:
	if _shooting:
		_update_shot(delta)
		return
	if _charging:
		_update_charge(delta)
		return
	# Berserker (M-9): los golpes corren más rápido (1 = normal).
	var t: float = (time_in_state - _t0) * _melee.attack_speed()
	var spin: float = 0.0
	var in_active: bool = t >= _step.startup and t < _step.startup + _step.active

	# --- Movimiento ---
	var inferno: bool = _special and _melee.data.special == MeleeData.Special.INFERNO_DASH
	var dash_special: bool = inferno or (_special and (_melee.data.special == MeleeData.Special.DRILL_DASH or _melee.data.special == MeleeData.Special.ERUPTION))
	if _special and _melee.data.special == MeleeData.Special.ERUPTION and not _erupted and t >= _step.startup + _step.active:
		_erupted = true
		_melee.eruption(_step)  # puñetazo final: explosión ígnea en área
	if dash_special and t < _step.startup + _step.active:
		var v: Vector3 = _lunge_dir * _step.lunge_speed
		mecha.velocity.x = v.x
		mecha.velocity.z = v.z
		spin = 0.0 if inferno else TAU * 2.0 * clampf(t / (_step.startup + _step.active), 0.0, 1.0)
		if inferno:
			_melee.inferno_tick()
	elif _close_enough() or t > _step.startup:
		mecha.apply_horizontal_friction(70.0, delta)
	if _special and _melee.data.special == MeleeData.Special.OVERLOAD_SPIN:
		if t < _step.startup:
			mecha.apply_horizontal_friction(40.0, delta)
		elif in_active:
			spin = TAU * clampf((t - _step.startup) / _step.active, 0.0, 1.0)
	if _step.sweep == 5 and not _special and _charge_level == 0:
		spin = TAU * smoothstep(_step.startup * 0.5, _step.startup + _step.active, t)   # molino
	if _label == "charged" and _charge_level >= 1 and in_active:
		spin = TAU * clampf((t - _step.startup) / _step.active, 0.0, 1.0) * float(_charge_level)

	if _label == "plunge":
		if _plunge_physics(t, delta):
			return
	elif mecha.is_on_floor():
		mecha.apply_gravity(delta)
	elif _label == "aerial" or _label == "launcher":
		mecha.apply_gravity(delta, 0.12 if _label == "aerial" else 0.6)  # combo aéreo: queda suspendido
		if _label == "aerial":
			mecha.velocity.y = maxf(mecha.velocity.y, -2.0)
	else:
		mecha.apply_gravity(delta, 0.35)

	# --- Golpe ---
	if in_active and _label != "plunge":
		if not _active_started and _step.self_launch > 0.0:
			mecha.velocity.y = _step.self_launch
			thrust(0.9)
		_melee.update_active(_step, _special, not _active_started)
		_active_started = true
	mecha.set_melee_pose(true, maxf(MeleePoses.remap(t, _step) - _melee.bite, 0.0), _step.sweep, spin)

	# --- Encadenar (la intención se guarda y se ejecuta al terminar "activo") ---
	if not _special and (_label != "plunge" or _plunge_landed):
		if mecha.consume_input(InputSetup.MELEE):
			if _queued_next:
				_queued_extra = mini(_queued_extra + 1, MAX_QUEUED)
			_queued_next = true
		if mecha.consume_input(InputSetup.HEAVY):
			_queued_heavy = true
	if t >= _step.startup + _step.active and not _special:
		if _queued_heavy and (_label == "combo" or _label == "aerial"):
			_completed = true
			if mecha.is_on_floor():
				# Si el pesado sigue mantenido (p. ej. mantener ESPADA en táctil) se puede cargar.
				go(&"MeleeAttack", {"kind": &"heavy", "no_charge": not pressed(InputSetup.HEAVY)})
			else:
				go(&"MeleeAttack", {"kind": &"plunge"})
			return
		if _queued_next:
			if _label == "combo" and _index + 1 < _melee.data.combo.size():
				_completed = true
				go(&"MeleeAttack", {"kind": &"combo", "step": _index + 1, "queued": _queued_extra})
				return
			if (_label == "aerial" or _label == "launcher") and not mecha.is_on_floor() and not _melee.data.aerial_combo.is_empty():
				var next: int = _index + 1 if _label == "aerial" else 0
				if next < _melee.data.aerial_combo.size():
					_completed = true
					go(&"MeleeAttack", {"kind": &"aerial", "step": next, "queued": _queued_extra})
					return

	# --- Último ligero del combo: el ligero en cola reinicia la cadena a media
	# recuperación (antes se perdía la pulsación y quedaba un tiempo muerto) ---
	if not _special and _queued_next and _label == "combo" and _index + 1 >= _melee.data.combo.size() \
			and t >= _step.startup + _step.active + _step.recovery * RELOOP_RECOVERY and mecha.is_on_floor():
		_completed = false
		go(&"MeleeAttack", {"kind": &"combo", "step": 0, "queued": _queued_extra})
		return

	# --- Aéreo que toca suelo: aterriza y devuelve el control (sin recuperación en el aire) ---
	if _label == "aerial" and mecha.is_on_floor() and t >= _step.startup + _step.active:
		_completed = true
		go(neutral_state())
		return

	# --- Tras un pesado: ligero reinicia el combo sin esperar toda la recuperación ---
	if not _special and _queued_next and (_label == "heavy" or _label == "finisher" or _label == "charged" or (_label == "plunge" and _plunge_landed)) \
			and t >= _step.startup + _step.active + _step.recovery * 0.4 and mecha.is_on_floor():
		go(&"MeleeAttack", {"kind": &"combo", "step": 0})
		return

	# --- Cancelación controlada (antes si el golpe ya conectó) ---
	var cancel_at: float = _step.cancel_after
	if _melee.had_contact():
		cancel_at = minf(cancel_at, _step.startup + _step.active * 0.5)
	var swing_end: float = _step.startup + _step.active
	if t >= minf(cancel_at + HEAVY_CANCEL_DELAY * mecha.heaviness(), maxf(swing_end, cancel_at)) and mecha.peek_input(InputSetup.QUICK_BOOST):
		var early: bool = t < swing_end + _step.recovery * 0.5
		if mecha.can_dash_cancel() if early else mecha.can_quick_boost():
			mecha.consume_input(InputSetup.QUICK_BOOST)
			go(&"QuickBoost", {"cancel": early})
			return
	if t >= cancel_at:
		if try_burst():  # cancelar cualquier golpe en Full Burst con la barra llena
			return
		if not _special and mecha.peek_input(InputSetup.SPECIAL) and _melee.can_special():
			mecha.consume_input(InputSetup.SPECIAL)
			go(&"MeleeAttack", {"special": true})
			return
		if t >= _step.startup + _step.active and (pressed(InputSetup.FIRE_PRIMARY) or pressed(InputSetup.FIRE_SECONDARY)):
			_completed = true
			var heavy_shot: bool = pressed(InputSetup.FIRE_SECONDARY) and not pressed(InputSetup.FIRE_PRIMARY)
			var ws := _weapons()
			if _melee.had_contact() and not _special and _label != "plunge" and ws != null and ws.can_combo_shot(heavy_shot):
				go(&"MeleeAttack", {"kind": &"shot", "step": _index, "heavy": heavy_shot, "queued": int(_queued_next) + _queued_extra})
				return
			go(neutral_state())  # sin contacto: cancela en disparo normal
			return

	if t >= _total:
		_completed = true
		go(neutral_state())

func _weapons() -> WeaponSystem:
	return mecha.get_node_or_null("WeaponSystem") as WeaponSystem

## Disparo a quemarropa: baja la espada, encara el arma al blanco y suelta la ráfaga (o el cañón).
func _begin_shot(heavy: bool) -> void:
	_label = "shot"
	_shot_heavy = heavy
	_shots_left = 1 if heavy else SHOT_COUNT
	_shot_t = 0.0
	mecha.set_melee_pose(false)
	_pick_lunge()
	_melee.last_label = _label
	_melee.attack_started.emit(_label)

func _update_shot(delta: float) -> void:
	mecha.apply_horizontal_friction(55.0, delta)
	mecha.apply_gravity(delta, 1.0 if mecha.is_on_floor() else 0.15)
	if mecha.consume_input(InputSetup.MELEE):
		_queued_next = true
	if mecha.consume_input(InputSetup.HEAVY):
		_queued_heavy = true
	if mecha.peek_input(InputSetup.QUICK_BOOST) and mecha.can_dash_cancel():
		mecha.consume_input(InputSetup.QUICK_BOOST)
		go(&"QuickBoost", {"cancel": true})
		return
	var ws := _weapons()
	var fwd: Vector3 = -mecha.global_basis.z
	var point: Vector3 = mecha.global_position + Vector3.UP * mecha.chassis.height * 0.5 + fwd * 14.0
	if is_instance_valid(_lunge_target) and _lunge_target.has_method(&"get_aim_point"):
		point = _lunge_target.call(&"get_aim_point")
	_shot_t -= delta
	if _shots_left > 0:
		ws.force_aim(point, 0.3)
		if _shot_t <= 0.0 and ws.combo_shot(point, _shot_heavy, time_in_state >= SHOT_AIM):
			_shots_left -= 1
			_shot_t = SHOT_GAP if _shots_left > 0 else (SHOT_END_HEAVY if _shot_heavy else SHOT_END)
		return
	if _queued_heavy:
		go(&"MeleeAttack", {"kind": &"heavy" if mecha.is_on_floor() else &"plunge", "no_charge": not pressed(InputSetup.HEAVY)})
		return
	if _queued_next:
		if mecha.is_on_floor() or _melee.data.aerial_combo.is_empty():
			go(&"MeleeAttack", {"kind": &"combo", "step": (_index + 1) % _melee.data.combo.size(), "queued": _queued_extra})
		else:
			go(&"MeleeAttack", {"kind": &"aerial", "step": (_index + 1) % _melee.data.aerial_combo.size()})
		return
	if _shot_t <= 0.0:
		go(neutral_state())

## Fase de carga: el mecha planta los pies; soltar ejecuta el golpe.
func _update_charge(delta: float) -> void:
	_charge_t = time_in_state
	mecha.apply_horizontal_friction(60.0, delta)
	mecha.apply_gravity(delta)
	var d: MeleeData = _melee.data
	var level: int = 2 if _charge_t >= d.charge_time_l2 else (1 if _charge_t >= d.charge_time_l1 else 0)
	if level != _charge_level:
		_charge_level = level
		mecha.play_sfx(&"SFX_Charge", 0.02, -2.0, 0.8 + level * 0.25)
		FX.charge_flash(mecha.global_position + Vector3.UP * 4.0, d.blade_color, level)
		mecha.camera_rig.add_trauma(0.08 * level)
	_melee.charge_changed.emit(clampf(_charge_t / d.charge_time_l2, 0.0, 1.0), _charge_level)
	thrust(0.15 + 0.2 * _charge_level)
	mecha.set_melee_pose(true, -0.15 * clampf(_charge_t / d.charge_time_l2, 0.0, 1.0), 0)
	if mecha.consume_input(InputSetup.QUICK_BOOST) and mecha.can_quick_boost():
		go(&"QuickBoost")
		return
	if pressed(InputSetup.HEAVY) and _charge_t < MAX_CHARGE_HOLD:
		return
	_charging = false
	_melee.charge_changed.emit(0.0, -1)
	if _charge_t < QUICK_RELEASE or _charge_level == 0:
		_charge_level = 0
		_start_swing(_quick_label)
	else:
		_start_swing(_melee.resolve(&"charged"))

## Picado: cae en vertical; al tocar suelo, explosión en área. true = cambió de estado.
func _plunge_physics(t: float, delta: float) -> bool:
	if t < _step.startup:
		mecha.velocity.y = move_toward(mecha.velocity.y, 6.0, 80.0 * delta)
		return false
	if not _plunge_landed:
		mecha.velocity.y = -_step.plunge_speed
		_active_started = true
		_melee.update_active(_step, false, false)
		if mecha.is_on_floor() or t > _step.startup + 2.0:
			_plunge_landed = true
			_t0 = time_in_state - (_step.startup + _step.active) / _melee.attack_speed()  # salta a la recuperación
			_melee.plunge_impact(_step)
		return false
	mecha.apply_gravity(delta)
	return false

func exit() -> void:
	mecha.set_melee_pose(false)
	if _shooting:
		_shooting = false
		_melee.end_swing(_index, true)   # el combo sigue vivo tras disparar
		return
	if _charging:
		_melee.charge_changed.emit(0.0, -1)
		_melee.end_swing(-1, false)
		return
	if _special:
		match _melee.data.special:
			MeleeData.Special.OVERLOAD_SPIN:
				mecha.frontal_invulnerable_deg = 0.0
				if _active_started:
					_melee.begin_overheat()
			MeleeData.Special.DRILL_DASH, MeleeData.Special.ERUPTION:
				mecha.invulnerable_time = minf(mecha.invulnerable_time, 0.1)
			MeleeData.Special.INFERNO_DASH:
				_melee.inferno_end()
	if _charge_level >= 2:
		mecha.invulnerable_time = minf(mecha.invulnerable_time, 0.1)
	if _label == "aerial":
		_melee.end_aerial(_index)
		_melee.end_swing(-1, _completed)
		return
	var combo_idx: int = _index if _label == "combo" else -1
	if _label == "launcher" or _label == "finisher" or _label == "heavy" or _label == "charged":
		combo_idx = -1
		_completed = false  # tras un pesado, el ligero reinicia el combo
	_melee.end_swing(-1 if _special else combo_idx, _completed and combo_idx >= 0)

func _pick_lunge() -> void:
	_lunge_target = null
	var cam_target: Node3D = mecha.camera_rig.lock_target
	var weapons := mecha.get_node_or_null("WeaponSystem") as WeaponSystem
	if is_instance_valid(cam_target):
		_lunge_target = cam_target
	elif weapons != null and is_instance_valid(weapons.target):
		_lunge_target = weapons.target
	else:
		_lunge_target = _nearest_in_front(_melee.reach(_step) * 2.5)
	if _lunge_target != null:
		var to: Vector3 = _lunge_target.global_position - mecha.global_position
		to.y = 0.0
		_lunge_dir = to.normalized() if to.length() > 0.1 else mecha.get_camera_forward()
		mecha.facing_yaw = atan2(-_lunge_dir.x, -_lunge_dir.z)
	else:
		var move: Vector3 = mecha.get_move_direction()
		_lunge_dir = (move if move.length() > 0.1 else mecha.get_camera_forward()).normalized()

func _close_enough() -> bool:
	if not is_instance_valid(_lunge_target):
		return false
	var to: Vector3 = _lunge_target.global_position - mecha.global_position
	to.y = 0.0
	return to.length() <= _melee.reach(_step) * 0.6

## Usa la lista compartida del WaveDirector si existe (sin recorrer el árbol).
func _nearest_in_front(max_dist: float) -> Node3D:
	var best: Node3D = null
	var best_d: float = max_dist
	var fwd: Vector3 = mecha.get_camera_forward()
	for e: Node3D in EnemyRegistry.all(mecha.get_tree()):
		if e == null or (e.has_method(&"is_targetable") and not e.call(&"is_targetable")):
			continue
		var to: Vector3 = e.global_position - mecha.global_position
		to.y = 0.0
		var d: float = to.length()
		if d < best_d and d > 0.1 and fwd.angle_to(to / d) < deg_to_rad(60.0):
			best_d = d
			best = e
	return best
