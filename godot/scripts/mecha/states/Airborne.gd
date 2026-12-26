extends MechaState
## Airborne: saltos, caídas y aterrizajes en modo robot.
## Mantener jump_ascend en el aire activa la propulsión (consume energía).

var _coyote: float = 0.0
var _jumped: bool = false

func enter(data: Dictionary) -> void:
	_coyote = mecha.coyote_time if data.get("coyote", false) else 0.0
	_jumped = data.get("jumped", false)
	thrust(0.45 if _jumped else 0.0)

func physics_update(delta: float) -> void:
	_coyote = maxf(_coyote - delta, 0.0)
	if try_robot_actions(_coyote > 0.0):
		return
	if mecha.is_on_floor() and time_in_state > 0.05 and mecha.velocity.y <= 0.0:
		go(neutral_state())
		return

	# Control aéreo reducido
	var dir: Vector3 = mecha.get_move_direction()
	if dir.length() > 0.1:
		mecha.accelerate_horizontal(dir * mecha.walk_speed * 1.15 * mecha.sprint_factor(), mecha.air_acceleration * mecha.sprint_accel(), delta)
	else:
		mecha.apply_horizontal_friction(mecha.air_friction, delta)

	# Propulsión sostenida: tras un instante si saltó, inmediata si cae
	var wants_hover: bool = pressed(InputSetup.JUMP_ASCEND) and (not _jumped or time_in_state > 0.18)
	var spool: float = mecha.update_spool(wants_hover and mecha.energy > 0.0, delta)
	if wants_hover and mecha.drain_energy(mecha.hover_energy_per_sec * delta * (0.5 + 0.5 * spool)):
		# Empuje con régimen y masa: frena la caída y sube progresivamente (no en recta).
		var a: float = mecha.hover_thrust * mecha.inertia_scale() * (0.35 + 0.65 * spool)
		mecha.velocity.y = move_toward(mecha.velocity.y, mecha.hover_rise_speed, a * delta)
		thrust(0.45 + 0.3 * spool)
	else:
		mecha.apply_gravity(delta)
		thrust(0.0 if time_in_state > 0.25 or not _jumped else 0.45)
