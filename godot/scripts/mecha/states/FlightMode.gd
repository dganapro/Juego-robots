extends MechaState
## FlightMode: formas que vuelan (caza del GV-3 y modo Guardián).
## Propulsión sostenida, velocidad horizontal alta, flotación estable. Ascender
## consume energía; sin energía, desciende suave.
## Guardián: 55 % de la velocidad de caza, maniobra lateral y puede usar la espada
## y el especial del robot (en caza, R = habilidad del vehículo).

## Guardián: vuelo bajo estable. Mantiene la altura al soltar subir/bajar y no
## pasa de GUARDIAN_MAX_ALT sobre el suelo (raycast cada 6 ticks, en caché).
const GUARDIAN_MIN_ALT: float = 2.5
const GUARDIAN_MAX_ALT: float = 14.0
var _hold_y: float = 0.0
var _ground_y: float = 0.0
var _ray_tick: int = 0

func enter(_data: Dictionary) -> void:
	thrust(0.5)
	_hold_y = mecha.global_position.y
	_ground_y = mecha.global_position.y - 4.0
	_ray_tick = 0

func _update_ground() -> void:
	_ray_tick += 1
	if _ray_tick % 6 != 1:
		return
	var from: Vector3 = mecha.global_position + Vector3.UP
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 60.0, CollisionLayers.SCENERY, [mecha.get_rid()])
	var hit: Dictionary = mecha.get_world_3d().direct_space_state.intersect_ray(q)
	_ground_y = hit.position.y if not hit.is_empty() else mecha.global_position.y - 6.0

func physics_update(delta: float) -> void:
	if try_burst():
		return
	if mecha.consume_input(InputSetup.QUICK_BOOST) and mecha.can_quick_boost():
		go(&"QuickBoost")
		return
	if try_melee_actions():
		return
	if try_transform():
		return

	# Horizontal: hacia donde mira la cámara
	var ab := mecha.get_node_or_null("VehicleAbility") as VehicleAbility
	if ab != null and ab.overrides_movement():
		return
	var guardian: bool = mecha.mode == MechaController.Mode.GUARDIAN
	var top: float = mecha.flight_speed * (0.55 if guardian else 1.0) * mecha.sprint_factor()
	var dir: Vector3 = mecha.get_move_direction()
	var moving: bool = dir.length() > 0.1
	var ascending: bool = pressed(InputSetup.JUMP_ASCEND)
	# Régimen de propulsores: el empuje no es instantáneo (pesa con la masa).
	var spool: float = mecha.update_spool(moving or ascending or pressed(InputSetup.DESCEND), delta)
	if moving:
		mecha.thrust_horizontal(dir * top, mecha.flight_acceleration * (1.4 if guardian else 1.0) * mecha.sprint_accel(), delta)
	else:
		# Soltar: arrastre e inercia (planea), el guardián frena más para quedar estable.
		mecha.drag_horizontal(mecha.flight_brake * (1.0 if guardian else mecha.flight_release_brake), delta)

	# Vertical
	var target_vy: float = 0.0
	if ascending:
		# Consumo proporcional al empuje real (régimen de propulsores).
		if mecha.drain_energy(mecha.flight_ascend_energy_per_sec * delta * (0.4 + 0.6 * spool)):
			target_vy = mecha.flight_vertical_speed
		else:
			target_vy = -mecha.flight_sink_speed
	elif pressed(InputSetup.DESCEND):
		target_vy = -mecha.flight_vertical_speed
	if guardian:
		_update_ground()
		var alt: float = mecha.global_position.y - _ground_y
		if target_vy != 0.0:
			_hold_y = mecha.global_position.y
			if target_vy > 0.0 and alt > GUARDIAN_MAX_ALT:
				target_vy = 0.0
		else:
			# Sin entrada vertical: muelle suave hacia la altura fijada (sin rebote).
			_hold_y = clampf(_hold_y, _ground_y + GUARDIAN_MIN_ALT, _ground_y + GUARDIAN_MAX_ALT)
			target_vy = clampf((_hold_y - mecha.global_position.y) * 2.5, -8.0, 8.0)
	if guardian:
		# Helicóptero/guardián: vuelo bajo estable, sujeción firme a la altura fijada.
		mecha.velocity.y = move_toward(mecha.velocity.y, target_vy, mecha.flight_vertical_acceleration * delta)
	else:
		mecha.thrust_vertical(target_vy, mecha.flight_vertical_acceleration, delta)

	var effort: float = clampf(mecha.horizontal_speed() / top, 0.0, 1.0)
	thrust(0.35 + 0.65 * maxf(effort, absf(target_vy) / mecha.flight_vertical_speed))
