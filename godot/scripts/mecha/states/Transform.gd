extends MechaState
## Transform: cambio entre robot y la forma vehículo del chasis (caza, moto,
## transporte, acorazado) o el Guardián del GV-3. Giro de barril en el aire,
## en tierra el vehículo se despliega sobre el suelo. Conserva la inercia.
## Quick Boost la completa al instante y sale disparado.

var _to: MechaController.Mode = MechaController.Mode.JET
var _completed: bool = false

func enter(data: Dictionary) -> void:
	_to = data.get("to", mecha.next_mode())
	_completed = false
	mecha.spend_energy(mecha.transform_energy_cost)
	mecha.play_sfx(&"SFX_Transform", 0.04)
	mecha.camera_rig.add_trauma(0.12)
	thrust(0.6)
	if _flies_to() and mecha.is_on_floor():
		mecha.velocity.y = 7.0  # despegue

func physics_update(delta: float) -> void:
	var t: float = clampf(time_in_state / mecha.transform_duration, 0.0, 1.0)
	mecha.set_transform_blend(t, _to)
	mecha.apply_horizontal_friction(mecha.air_friction * 2.0, delta)
	if _flies_to():
		mecha.velocity.y = move_toward(mecha.velocity.y, 2.0, 30.0 * delta)
	else:
		mecha.apply_gravity(delta, 0.4)

	if mecha.consume_input(InputSetup.QUICK_BOOST) and mecha.can_quick_boost():
		_finish()
		go(&"QuickBoost")
		return
	if t >= 1.0:
		_finish()
		go(neutral_state())

func _flies_to() -> bool:
	return _to == MechaController.Mode.GUARDIAN or (_to == MechaController.Mode.JET and mecha.vehicle_flies())

func exit() -> void:
	# Si otro estado interrumpe (p. ej. Stagger), la transformación se completa igual.
	_finish()

func _finish() -> void:
	if _completed:
		return
	_completed = true
	mecha.complete_transform(_to)
