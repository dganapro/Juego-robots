extends MechaState
## Idle: GV-3 parado en el suelo. Frena con la fricción de tierra.

func enter(_data: Dictionary) -> void:
	thrust(0.0)

func physics_update(delta: float) -> void:
	if not mecha.is_on_floor():
		go(&"Airborne", {"coyote": true})
		return
	if try_robot_actions(true):
		return
	if mecha.get_move_input().length() > 0.1:
		go(&"Walk")
		return
	mecha.apply_horizontal_friction(mecha.ground_friction, delta)
	mecha.apply_gravity(delta)
