extends MechaState
## QuickBoost: dash direccional con impulso inicial fuerte y decaimiento exponencial.
## v(t) = v0 · e^(−k·t). Con distancia D en tiempo T: v0 = D·k / (1 − e^(−k·T)).
## Cancela cualquier estado (incluida la transformación) y se puede encadenar.

var _dir: Vector3 = Vector3.FORWARD
var _v0: float = 0.0
var _duration: float = 0.3
var _hang_air: bool = false

func enter(_data: Dictionary) -> void:
	# Embestida: se decide con la velocidad ANTES del dash (no con la del propio boost).
	var ab := mecha.get_node_or_null("VehicleAbility") as VehicleAbility
	var ram: bool = ab != null and ab.ram_dash_ready()
	var jet: bool = mecha.is_flying_form()
	var vehicle: bool = mecha.is_vehicle()
	var distance: float = mecha.boost_distance * (mecha.boost_jet_distance_multiplier if (jet or vehicle) else 1.0)
	_duration = mecha.boost_duration
	var k: float = mecha.boost_decay
	_v0 = distance * k / (1.0 - exp(-k * _duration))
	_dir = mecha.get_move_direction()
	if mecha.is_ground_vehicle():
		# Vehículo de tierra: turbo hacia el rumbo actual.
		_dir = Vector3(-sin(mecha.facing_yaw), 0.0, -cos(mecha.facing_yaw))
	if _dir.length() < 0.1:
		_dir = mecha.get_camera_forward()
	_dir = _dir.normalized()
	_hang_air = not mecha.is_on_floor()
	mecha.spend_energy(mecha.boost_cost())
	# Temperatura única: el boost también calienta (decidir boost/salva/purga).
	var w := mecha.get_node_or_null("WeaponSystem") as WeaponSystem
	if w != null:
		w.add_heat(w.boost_heat)
	# Esquiva relámpago (SR-5): ventana de invulnerabilidad al iniciar el boost.
	if mecha.boost_iframes > 0.0:
		mecha.invulnerable_time = maxf(mecha.invulnerable_time, mecha.boost_iframes)
	mecha.velocity = Vector3(_dir.x * _v0, 0.0 if _hang_air or jet else mecha.velocity.y, _dir.z * _v0)
	thrust(1.0)
	mecha.play_sfx(&"SFX_QuickBoost", 0.07)
	mecha.camera_rig.fov_kick(7.0)
	mecha.camera_rig.add_trauma(0.18)
	FX.boost_burst(mecha, _dir)
	# Vehículo a alta velocidad: el boost se convierte en EMBESTIDA CON ESTELA.
	if ram:
		ab.start_ram_dash(_dir)

func physics_update(delta: float) -> void:
	var speed: float = _v0 * exp(-mecha.boost_decay * time_in_state)
	mecha.velocity.x = _dir.x * speed
	mecha.velocity.z = _dir.z * speed
	if _hang_air or mecha.is_flying_form():
		mecha.velocity.y = move_toward(mecha.velocity.y, 0.0, 80.0 * delta)
	else:
		mecha.apply_gravity(delta)

	# Encadenar otro boost o transformarse sin esperar a que termine
	if time_in_state >= mecha.boost_chain_window:
		if mecha.consume_input(InputSetup.QUICK_BOOST) and mecha.can_quick_boost():
			go(&"QuickBoost")
			return
		# Boost → corte: la embestida conserva la inercia del dash.
		if try_melee_actions():
			return
		if try_transform():
			return
	if time_in_state >= _duration:
		go(neutral_state())

func exit() -> void:
	# El empuje lo libera la StateMachine; solo se asegura no quedar "colgado" en el aire.
	if _hang_air and not mecha.is_on_floor():
		mecha.velocity.y = minf(mecha.velocity.y, 0.0)
