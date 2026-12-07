extends MechaState
## Stagger: aturdimiento por daño acumulado o golpe pesado. Bloquea el control
## y aplica retroceso. Tras stagger_cancel_after se puede cancelar con
## Quick Boost pagando energía extra (técnica de recuperación).

var _knock: Vector3 = Vector3.ZERO

func enter(data: Dictionary) -> void:
	_knock = data.get("knockback", Vector3.ZERO)
	mecha.velocity = Vector3(_knock.x, maxf(mecha.velocity.y, _knock.y), _knock.z)
	thrust(0.0)
	mecha.set_stagger_pose(1.0)
	mecha.camera_rig.add_trauma(0.35)

func physics_update(delta: float) -> void:
	var t: float = time_in_state / mecha.stagger_duration
	mecha.set_stagger_pose(1.0 - clampf(t, 0.0, 1.0))
	mecha.apply_horizontal_friction(22.0, delta)
	if mecha.is_flying_form():
		mecha.velocity.y = move_toward(mecha.velocity.y, -2.0, 30.0 * delta)
	else:
		mecha.apply_gravity(delta)

	if time_in_state >= mecha.stagger_cancel_after and mecha.consume_input(InputSetup.QUICK_BOOST):
		if mecha.energy >= mecha.stagger_cancel_cost + mecha.boost_energy_cost:
			mecha.spend_energy(mecha.stagger_cancel_cost)
			go(&"QuickBoost")
			return
	if t >= 1.0:
		go(neutral_state())

func exit() -> void:
	mecha.set_stagger_pose(0.0)
