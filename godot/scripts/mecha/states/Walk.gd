extends MechaState
## Walk: marcha bípeda pesada. Aceleración alta pero no instantánea (peso),
## fricción fuerte al soltar el stick. Las pisadas las genera la animación.

func enter(_data: Dictionary) -> void:
	thrust(0.0)

func physics_update(delta: float) -> void:
	if not mecha.is_on_floor():
		go(&"Airborne", {"coyote": true})
		return
	if try_robot_actions(true):
		return
	var dir: Vector3 = mecha.get_move_direction()
	if dir.length() < 0.1:
		if mecha.horizontal_speed() < 1.0:
			go(&"Idle")
			return
		mecha.apply_horizontal_friction(mecha.ground_friction, delta)
	else:
		# Cambiar de sentido usa la fricción además de la aceleración: giros con peso.
		var target: Vector3 = dir * mecha.walk_speed * mecha.sprint_factor()
		var h := Vector3(mecha.velocity.x, 0.0, mecha.velocity.z)
		var reversing: bool = h.length() > 1.0 and h.normalized().dot(dir.normalized()) < 0.0
		var accel: float = mecha.ground_acceleration + (mecha.ground_friction if reversing else 0.0)
		mecha.accelerate_horizontal(target, accel, delta)
	mecha.apply_gravity(delta)
