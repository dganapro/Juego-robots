class_name MechaState
extends Node
## Base de todos los estados del mecha. Los estados concretos sobrescriben
## enter(), exit() y physics_update(). Para cambiar de estado: go(&"Nombre").
## Contrato de limpieza: el empuje se pide con thrust() (queda a nombre del
## estado) y la StateMachine lo libera al salir. Lo demás se limpia en exit().

signal transition_requested(target: StringName, data: Dictionary)

var mecha: MechaController
var machine: StateMachine
## Segundos desde que se entró al estado (lo actualiza la StateMachine).
var time_in_state: float = 0.0

func enter(_data: Dictionary) -> void:
	return

func exit() -> void:
	return

func physics_update(_delta: float) -> void:
	return

func go(target: StringName, data: Dictionary = {}) -> void:
	transition_requested.emit(target, data)

## Pide empuje de propulsores a nombre de este estado (0 = ninguno).
func thrust(level: float) -> void:
	mecha.request_thrust(StringName(name), level)

func pressed(action: StringName) -> bool:
	# Espada y escudo: el clic mantenido vale como golpe pesado y no dispara.
	if action == InputSetup.HEAVY and mecha.virtual_heavy:
		return true
	if (action == InputSetup.FIRE_PRIMARY or action == InputSetup.FIRE_SECONDARY) and mecha.loadout.blade_active():
		return false
	return mecha.input.pressed(action)

## Acciones disponibles en los estados de robot (tierra y aire).
## Devuelve true si pidió una transición (el estado debe cortar su update).
func try_robot_actions(allow_jump: bool) -> bool:
	if try_burst():
		return true
	if mecha.landing_lag > 0.0:
		return false   # aterrizaje pesado: solo dispara; lo pulsado al final queda en el búfer
	if mecha.consume_input(InputSetup.QUICK_BOOST) and mecha.can_quick_boost():
		go(&"QuickBoost")
		return true
	if try_melee_actions():
		return true
	if try_transform():
		return true
	if allow_jump and mecha.consume_input(InputSetup.JUMP_ASCEND):
		mecha.velocity.y = mecha.jump_velocity
		mecha.play_sfx(&"SFX_QuickBoost", 0.15, -6.0)
		go(&"Airborne", {"jumped": true})
		return true
	return false

## Transformar: Q/L3 alterna robot ↔ vehículo. GV-3: T, o LB + transformar, → Guardián.
func try_transform() -> bool:
	var guardian: bool = mecha.consume_input(InputSetup.GUARDIAN)
	var tr: bool = mecha.consume_input(InputSetup.TRANSFORM)
	# Kage-Pyro: la tecla del tercer modo (T / LB+L3) enciende/apaga la fusión ígnea;
	# Transformar (Q / L3) pasa a planeador kunai.
	if mecha.chassis != null and mecha.chassis.fusion_blade and (guardian or (tr and pressed(InputSetup.DESCEND))):
		if mecha.mode == MechaController.Mode.ROBOT:
			var m := mecha.get_node_or_null("MeleeSystem") as MeleeSystem
			if m != null:
				m.toggle_fusion()
		return false
	if not (guardian or tr) or not mecha.can_transform_now():
		return false
	guardian = guardian or (tr and pressed(InputSetup.DESCEND))
	var to: MechaController.Mode = mecha.next_mode(guardian)
	if to == mecha.mode:
		return false
	go(&"Transform", {"to": to})
	return true

## Habilidad de la forma vehículo (R). true si se activó.
func try_vehicle_special() -> bool:
	var ab := mecha.get_node_or_null("VehicleAbility") as VehicleAbility
	if ab == null or not mecha.peek_input(InputSetup.SPECIAL) or not ab.can_use():
		return false
	mecha.consume_input(InputSetup.SPECIAL)
	ab.activate()
	return true

## Espada y especial del robot (en robot y guardián). En vehículo, R = habilidad del vehículo.
func try_melee_actions() -> bool:
	if mecha.mode == MechaController.Mode.JET:
		try_vehicle_special()
		return false
	if mecha.is_heli_form():
		return false   # helicóptero (M-9): miniguns, artillería y misiles; sin espadas
	var melee := mecha.get_node_or_null("MeleeSystem") as MeleeSystem
	if melee == null:
		return false
	if mecha.peek_input(InputSetup.SPECIAL) and melee.can_special():
		mecha.consume_input(InputSetup.SPECIAL)
		go(&"MeleeAttack", {"special": true})
		return true
	if not mecha.can_swing():
		mecha.consume_input(InputSetup.HEAVY)   # E19: con las armas de fuego no se golpea
		mecha.consume_input(InputSetup.MELEE)
		return false
	var airborne: bool = not mecha.is_on_floor() or mecha.mode == MechaController.Mode.GUARDIAN
	if mecha.consume_input(InputSetup.HEAVY) and melee.can_heavy():
		go(&"MeleeAttack", {"kind": &"plunge" if airborne else &"heavy"})
		return true
	if mecha.consume_input(InputSetup.MELEE) and melee.can_attack():
		if airborne and not melee.data.aerial_combo.is_empty():
			go(&"MeleeAttack", {"kind": &"aerial", "step": melee.next_aerial_index()})
		else:
			go(&"MeleeAttack", {"kind": &"combo", "step": melee.next_combo_index()})
		return true
	return false

## Full Burst: con la barra llena, en robot o caza.
func try_burst() -> bool:
	if mecha.peek_input(InputSetup.BURST) and mecha.can_full_burst():
		mecha.consume_input(InputSetup.BURST)
		go(&"FullBurst")
		return true
	return false

## Estado al que volver cuando termina una acción (boost, stagger, espada…).
func neutral_state() -> StringName:
	if mecha.is_flying_form():
		return &"FlightMode"
	if mecha.mode == MechaController.Mode.JET:
		return &"VehicleMode"
	if not mecha.is_on_floor():
		return &"Airborne"
	return &"Walk" if mecha.get_move_input().length() > 0.1 else &"Idle"
