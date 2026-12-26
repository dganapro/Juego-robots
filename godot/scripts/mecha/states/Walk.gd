extends MechaState
## Walk: desplazamiento en tierra. Tiene dos fases (E6, estilo Daemon X Machina):
##  · A PIE: los primeros pasos, lentos y pesados. Las pisadas las genera la animación.
##  · DESLIZANDO: tras skate_delay (o al instante con sprint) se encienden los propulsores y
##    el mecha patina sobre el suelo: más rápido, curvas abiertas y frenada larga.
## El estado de red y el HUD siguen siendo "Walk": la fase va en mecha.skating.

## Con el stick a menos de esto (mando/táctil) se anda despacio sin llegar a deslizar.
const SKATE_STICK: float = 0.6

var _walk_t: float = 0.0

func enter(_data: Dictionary) -> void:
	thrust(0.0)
	_walk_t = 0.0
	# Al salir de un dash o aterrizar con velocidad no se vuelve a los pasos.
	var fast: bool = machine.previous_name == &"QuickBoost" or mecha.horizontal_speed() > mecha.walk_speed * 0.75
	mecha.skating = mecha.can_skate() and fast

func exit() -> void:
	mecha.skating = false

func physics_update(delta: float) -> void:
	if not mecha.is_on_floor():
		go(&"Airborne", {"coyote": true})
		return
	if try_robot_actions(true):
		return
	var dir: Vector3 = mecha.get_move_direction()
	var stick: float = dir.length()
	var sprint: bool = mecha.sprint_factor() > 1.0
	_update_phase(stick, sprint, delta)
	if stick < 0.1:
		if mecha.horizontal_speed() < 1.0:
			go(&"Idle")
			return
		mecha.apply_horizontal_friction(mecha.skate_friction() if mecha.skating else mecha.ground_friction, delta)
		thrust(0.35 if mecha.skating else 0.0)
	else:
		var top: float = mecha.walk_speed * mecha.sprint_factor()
		var accel: float = mecha.ground_acceleration
		var brake: float = mecha.ground_friction
		if mecha.skating:
			accel *= mecha.skate_grip * mecha.sprint_accel()
			brake = mecha.skate_friction() * 0.5
			thrust(1.0 if sprint else 0.55)
		else:
			thrust(0.0)
			if mecha.can_skate():
				top *= mecha.step_speed_ratio
				accel *= 0.5   # los primeros pasos pesan
		# Cambiar de sentido usa la fricción además de la aceleración: giros con peso.
		var h := Vector3(mecha.velocity.x, 0.0, mecha.velocity.z)
		if h.length() > 1.0 and h.normalized().dot(dir.normalized()) < 0.0:
			accel += brake
		mecha.accelerate_horizontal(dir * top, accel, delta)
	mecha.apply_gravity(delta)

func _update_phase(stick: float, sprint: bool, delta: float) -> void:
	if not mecha.can_skate():
		mecha.skating = false
		return
	var push: bool = stick > SKATE_STICK or (sprint and stick >= 0.1)
	if mecha.skating:
		# Con el stick a fondo sigue deslizando aunque invierta el sentido (pasa por 0 m/s).
		if not push and mecha.horizontal_speed() < mecha.skate_exit_speed():
			mecha.skating = false
			_walk_t = 0.0
		return
	_walk_t = _walk_t + delta if push else 0.0
	if push and (sprint or _walk_t >= mecha.skate_delay * clampf(sqrt(mecha.mass), 0.8, 1.3)):
		mecha.skating = true
		mecha.skate_ignite(sprint)
