class_name MechaController
extends CharacterBody3D
## Mecha jugable: física, coordinación de subsistemas y animación procedural.
## La lógica de cada estado vive en scripts/mecha/states/. Este script ofrece las
## herramientas que usan los estados (acelerar, gravedad, energía, empuje, audio…).
## Orden por tick: entrada → búfer → estado → move_and_slide → aterrizaje → animación.
##
## Cambios v2 (compatibles con escenas existentes):
##  · Entrada por jugador (MechaInput) en vez de Input global → cooperativo.
##  · Empuje con dueño: cada estado pide empuje con su nombre y la StateMachine lo
##    libera al salir → el bucle SFX_ThrusterLoop nunca queda colgado.
##  · Chasis por datos (ChassisData) + estadísticas con mejoras (StatBlock).
##  · Blindaje, invulnerabilidad, multiplicador de daño, residuos de combate.
## v3.1: los 4 chasis se transforman. Vehículos de aire (FlightMode) o de tierra
## (VehicleMode: inercia, derrape y atropello) y una habilidad propia por forma.

signal mode_changed(mode: Mode)
signal state_changed(state_name: StringName)
signal energy_changed(current: float, maximum: float)
signal health_changed(current: float, maximum: float)
signal damaged(amount: float, source_position: Vector3)
signal landed(impact_speed: float)
signal died
signal respawned
signal chassis_changed(data: ChassisData)
signal burst_changed(value: float, maximum: float)

## ROBOT = humanoide · JET = forma VEHÍCULO del chasis (caza, moto, transporte o
## acorazado: ver ChassisData.vehicle) · GUARDIAN = tercer modo del GV-3.
enum Mode { ROBOT, JET, GUARDIAN }

@export var chassis: ChassisData
@export var player_index: int = 0
## -1 = teclado y mouse; 0..n = mando de ese número (cooperativo local).
@export var input_device: int = -1

@export_group("Suelo")
@export var walk_speed: float = 17.0
@export var ground_acceleration: float = 60.0
@export var ground_friction: float = 45.0
@export var turn_speed: float = 10.0

@export_group("Deslizamiento")
## E6: a pie los primeros pasos; luego los propulsores deslizan al mecha. false = solo andar.
@export var skate_enabled: bool = true
## Segundos andando antes de deslizar (escala con √masa). Con sprint es inmediato.
@export var skate_delay: float = 0.6
## Velocidad a pie, como fracción de walk_speed (deslizando se llega a walk_speed completa).
@export var step_speed_ratio: float = 0.6
## Agarre deslizando (fracción de ground_acceleration): menos = curvas más abiertas.
@export var skate_grip: float = 0.65
## Frenada deslizando (fracción de ground_friction): menos = derrapa más lejos.
@export var skate_brake_ratio: float = 0.66

@export_group("Aire")
@export var air_acceleration: float = 16.0
@export var air_friction: float = 1.5
## Multiplica la gravedad del proyecto: a escala de 8 m, 1.0 se siente flotante.
@export var gravity_multiplier: float = 2.6
@export var jump_velocity: float = 17.0
@export var hover_thrust: float = 60.0
@export var hover_rise_speed: float = 7.0
@export var hover_energy_per_sec: float = 24.0
@export var max_fall_speed: float = 70.0
@export var coyote_time: float = 0.12

@export_group("Quick Boost")
@export var boost_distance: float = 12.0
@export var boost_duration: float = 0.3
@export var boost_decay: float = 8.0
@export var boost_energy_cost: float = 16.0
@export var boost_chain_window: float = 0.16
@export var boost_jet_distance_multiplier: float = 1.5
## Invulnerabilidad al iniciar el boost (Esquiva relámpago del SR-5).
@export var boost_iframes: float = 0.0

@export_group("Ritmo de combate")
## E13 · Energía extra por cortar un golpe o la recarga del cañón con un dash.
@export var cancel_energy_cost: float = 8.0
## Aterrizar sin energía para otro dash clava al robot este tiempo (× √masa).
@export var heavy_landing_time: float = 0.42
## Aterrizar con reserva: la energía vuelve a cargar tras este tiempo.
@export var clean_landing_regen: float = 0.12

@export_group("Modo caza")
@export var flight_speed: float = 52.0
@export var flight_acceleration: float = 26.0
@export var flight_brake: float = 14.0
@export var flight_vertical_speed: float = 18.0
@export var flight_vertical_acceleration: float = 40.0
@export var flight_ascend_energy_per_sec: float = 10.0
@export var flight_sink_speed: float = 3.0
@export var flight_bank_deg: float = 38.0
@export var flight_pitch_deg: float = 14.0
## Zona muerta alrededor de la vista nivelada antes de trepar o picar con la mira.
@export var flight_aim_dead_deg: float = 10.0
## Tope propio del chasis; manda el menor entre este y ArenaMap.sky.
@export var flight_ceiling: float = ArenaMap.SKY

@export_group("Inercia de vuelo")
## Tiempo hasta empuje pleno de los propulsores (escala con √masa): el arranque pesa.
@export var thrust_spool_time: float = 0.28
## La aceleración de empuje cae cerca de la velocidad punta (1,3× al arrancar → 0,55× en punta).
@export var thrust_falloff_start: float = 1.3
@export var thrust_falloff_end: float = 0.55
## Arrastre al soltar el empuje (1/s, exponencial): frena más lento de lo que acelera.
@export var flight_drag: float = 0.3
## Fracción de flight_brake que se aplica como frenado lineal al soltar (en caza).
@export var flight_release_brake: float = 0.3
## Frenado vertical al soltar (fracción de flight_vertical_acceleration): conserva inercia.
@export var flight_vertical_carry: float = 0.55
## Quick Boost en aire/vuelo: fracción del momento previo conservada y su decaimiento (1/s).
@export var boost_momentum_carry: float = 0.7
@export var boost_carry_decay: float = 1.5
## Postura en el aire (modo robot): cabeceo por avance/ascenso y alabeo lateral.
@export var air_pose_pitch_deg: float = 16.0
@export var air_pose_roll_deg: float = 18.0
## Altura bajo la que el vuelo rápido levanta polvo (sin raycast: arena a y≈0).
@export var low_flight_dust_height: float = 7.0

@export_group("Vehículo de tierra")
@export var vehicle_speed: float = 40.0
@export var vehicle_acceleration: float = 34.0
@export var vehicle_brake: float = 40.0
## Giro máximo (rad/s) a buena velocidad; parado gira al 40 %.
@export var vehicle_turn_speed: float = 2.6
## Agarre lateral (m/s²): bajo = derrapa más.
@export var vehicle_grip: float = 55.0
## T2 · física de vehículo: velocidad de marcha atrás (fracción de la punta).
@export var vehicle_reverse_ratio: float = 0.4
## Ángulo máximo de dirección parado y a velocidad punta (grados).
@export var vehicle_steer_low_deg: float = 36.0
@export var vehicle_steer_high_deg: float = 11.0
## Rapidez con que el volante llega al ángulo pedido (rad/s).
@export var vehicle_steer_rate: float = 3.2
## Resistencia al rodar sin acelerar (m/s²): el vehículo rueda y se detiene solo.
@export var vehicle_rolling_drag: float = 10.0
## Suspensión visual: rigidez y amortiguación del muelle de la carrocería.
@export var suspension_stiffness: float = 140.0
@export var suspension_damping: float = 13.0
## Atropello: daño a velocidad máxima (escala con velocidad y masa).
@export var ram_damage: float = 70.0
@export var ram_min_speed: float = 14.0

@export_group("Transformación")
@export var transform_duration: float = 0.38
## T1: duración VISUAL del plegado mecánico robot ↔ caza (chasis con TransformFold).
## La física cambia de forma a los transform_duration de siempre; el plegado
## termina de verse después (no frena el control).
@export var fold_duration: float = 0.95
@export var transform_energy_cost: float = 8.0

@export_group("Energía")
@export var max_energy: float = 100.0
@export var energy_regen: float = 34.0
@export var energy_regen_delay: float = 0.6

@export_group("Blindaje")
@export var max_health: float = 1200.0
## Reducción de daño (0..0.8). El chasis y las mejoras la modifican.
@export var armor: float = 0.0
@export var stagger_threshold: float = 110.0
@export var stagger_window: float = 1.2
@export var stagger_duration: float = 0.6
@export var stagger_cancel_after: float = 0.2
@export var stagger_cancel_cost: float = 30.0
@export var respawn_delay: float = 2.5

@export_group("Entrada")
@export var input_buffer_time: float = 0.14

@export_group("Animación")
@export var footstep_trauma: float = 0.10
@export var landing_trauma_per_speed: float = 0.016
## E11 · Peso: arranque y frenada en tierra (fracción de ground_acceleration / ground_friction,
## dividida además por √masa) y giro máximo del cuerpo (rad/s, también por √masa).
@export var start_weight: float = 0.72
@export var stop_weight: float = 0.85
@export var turn_rate_max: float = 4.8
## La caída del robot tira más que el ascenso: cae a plomo.
@export var fall_weight: float = 1.3

var mode: Mode = Mode.ROBOT
var energy: float = 100.0
var health: float = 1200.0
var alive: bool = true
var facing_yaw: float = 0.0
var aim_hold_time: float = 0.0
var air_time: float = 0.0
var input: MechaInput
var stats: StatBlock = StatBlock.new()
var mass: float = 1.0
var can_transform: bool = true
## Ventanas de defensa que abren los estados (Barrena, Sobrecarga…).
var invulnerable_time: float = 0.0
var frontal_invulnerable_deg: float = 0.0
var damage_taken_multiplier: float = 1.0
var move_speed_multiplier: float = 1.0
## Etapa 4.5: sprint del joystick táctil (empujar el pulgar al borde). Solo robot.
## Shift en todas las formas: más punta (…_MULT) y más empuje para llegar a ella (…_ACCEL).
const TOUCH_SPRINT_MULT: float = 1.8
const VEHICLE_SPRINT_MULT: float = 1.55
const FLIGHT_SPRINT_MULT: float = 1.45
const SPRINT_ACCEL: float = 1.4
const VEHICLE_SPRINT_ACCEL: float = 1.9
const FLIGHT_SPRINT_ACCEL: float = 1.8
## Deslizando sobre el suelo (lo escribe el estado Walk). Para animar, usar is_skating().
var skating: bool = false
var touch_sprint: bool = false
var _ground_tilt: Vector2 = Vector2.ZERO

@onready var visual: Node3D = $Visual
@onready var camera_rig: CameraRig = $CameraRig
@onready var state_machine: StateMachine = $StateMachine
@onready var audio_root: Node3D = $Audio
@onready var collision_shape: CollisionShape3D = $CollisionShape3D

var robot_form: Node3D
## M-9: forma helicóptero (tercer modo) con modelo propio.
var heli_form: Node3D
var jet_form: Node3D

var _gravity: float = 9.8
var _input_buffer: Dictionary[StringName, float] = {}
var _regen_block: float = 0.0
var _stagger_accum: float = 0.0
var _stagger_accum_timer: float = 0.0
var _spawn_transform: Transform3D
var _prev_velocity: Vector3 = Vector3.ZERO
var _was_on_floor: bool = true
## E13: se quedó sin energía para otro dash estando en el aire; se paga al aterrizar.
var drained: bool = false
## Segundos que quedan de aterrizaje pesado y su duración total.
var landing_lag: float = 0.0
var _landing_total: float = 0.42
## Destello del visor tras una cancelación (s).
var cancel_flash: float = 0.0
var _fall_speed: float = 0.0
var _last_energy_emit: float = -1.0

# Empuje con dueño
var _thrust_requests: Dictionary[StringName, float] = {}

# Animación
var _pivots: Dictionary[StringName, Node3D] = {}
var _lean: Vector2 = Vector2.ZERO
var _bank: float = 0.0
var _thrust: float = 0.0
var _flames_robot: Array[Node3D] = []
var _flames_jet: Array[Node3D] = []
var _flames_back: Dictionary = {}       # llamas de la mochila: apagadas con el cuerpo tumbado (apuntarían al cielo)
var _wheels: Array[Node3D] = []
# Etapa 3 · vehículo: marcadores de estela, giro (rad/s) suavizado para la inclinación.
var _trail_markers: Array[Node3D] = []
var _yaw_rate: float = 0.0
var _prev_facing_yaw: float = 0.0
## Inclinación extra al girar y en el boost (multiplica el giro real del vehículo).
@export var vehicle_turn_bank: float = 0.55
## Fracción de la velocidad punta desde la que el vehículo deja estela.
@export_range(0.0, 1.0) var trail_speed_ratio: float = 0.45
var _wheel_spin: float = 0.0
## T2: estado de conducción (lo escribe VehicleMode, lo leen la animación y el HUD).
var vehicle_steer: float = 0.0          # rad, + = a la izquierda
var vehicle_reversing: bool = false
var vehicle_braking: bool = false
var wheelbase: float = 4.5
var _wheel_rest: Dictionary = {}        # Node3D → Vector3 posición de reposo
var _front_wheels: Array[Node3D] = []
var _susp_y: float = 0.0
var _susp_v: float = 0.0
var _susp_pitch: float = 0.0
var _susp_pitch_v: float = 0.0
var _susp_on_floor: bool = true
## 0..1: régimen de los propulsores (sube con thrust_spool_time·√masa, baja más rápido).
var thrust_spool: float = 0.0
## Postura aérea suavizada (x = cabeceo, y = alabeo) en radianes.
var _air_pose: Vector2 = Vector2.ZERO
var _robot_form_base: Vector3 = Vector3.ZERO
## T1: plegado mecánico (null si el chasis no lo tiene).
var _fold: TransformFold = null
## E9: soportes de armas que giran hacia la mira (vehículos y torretas de hombro).
var guns := GunAim.new()
var _fold_p: float = 0.0
var _fold_target: float = 0.0
## Guardián tipo GERWALK (Robotech) sobre el mismo plegado: 0 … 1.
var _fold_g: float = 0.0
var _fold_target_g: float = 0.0
var _fold_running: bool = false
var _vert_accel: float = 0.0
var _air_fx_t: float = 0.0
## Polvo levantado por vuelo rasante (pruebas: el ritmo está limitado).
var low_flight_dust_count: int = 0
const RIBBON_SLOT_AIR: int = 8
const RIBBON_SLOT_SKATE: int = 10
var _skate_ms: int = -100000
var _skate_fx_t: float = 0.0
var _skate_foot: bool = false
var _foot_jets: Array[Node3D] = []
var _jets: Thrusters = null
var _burning: bool = false
var _wheel_dust_t: float = 0.0
var _wheel_dust_side: float = 1.0
## M-9: rotor del helicóptero (se despliega y gira en la forma guardián).
var _heli_rotor: Node3D
var _rotor_folded: Node3D
var _tail_rotor: Node3D
var _rotor_spin: float = 0.0
## Kage-Pyro: alas-bufanda del planeador (ondulan en vuelo).
var _scarf_wings: Array[Node3D] = []
var _arm_kick: float = 0.0
var _flash_k: float = 0.0
var _flash_from: Vector3 = Vector3.ZERO
var _stagger_pose: float = 0.0
var _anim_time: float = 0.0
var _anim_accel: Vector3 = Vector3.ZERO
var _pose: MechaPose = MechaPose.new(self)
var _airframe_base_y: float = 0.0
var _transform_blend: float = 0.0
var _transform_to: Mode = Mode.ROBOT
var _transforming: bool = false
var _loops: Dictionary[StringName, bool] = {}
var _melee_active: bool = false
var _melee_t: float = 0.0
var _melee_sweep: int = 1
var _melee_spin: float = 0.0
var _hull_materials: Array[ShaderMaterial] = []
## E5: daño por zonas (placas, penalizaciones, cojera).
var zones: ZoneDamage
## E7: sonido (variantes, bucles, voces).
var audio: MechaAudio
## Dos armas ↔ espada y escudo (bloqueo, escudo).
var air_chain: AirChain
var loadout: Loadout
## Golpe pesado pedido con el clic mantenido (lo escribe Loadout).
var virtual_heavy: bool = false
## Avance cubriéndose con el escudo (1 = normal). Aparte de move_speed_multiplier, que lo pisan los especiales.
var guard_speed: float = 1.0
var _death_t: float = -1.0
var _death_dir: Vector3 = Vector3.FORWARD
var _death_len: float = 0.9
var _residue: float = 0.0
var _foot_fx: Dictionary = {}          # cacheado en _bind_visual (antes: find_child por paso)
var _last_ground_ref: float = INF
## Salto visual B: Temperatura (0..1) y sobrecarga enviadas al casco. Solo se escribe
## el uniforme si cambia ≥ HULL_HEAT_STEP o cambia el estado (Berserker / Fusión).
const HULL_HEAT_STEP: float = 0.02
var _hull_heat_sent: float = -1.0
var _hull_over_sent: float = -1.0
var _hull_heat_now: float = 0.0
var _residue_sent: float = -1.0
## Escrituras de uniformes de calor (las pruebas comprueban que no son por frame).
var hull_heat_writes: int = 0
var _melee_ref: MeleeSystem

## Barra de Full Burst (0..burst_max). Se llena al infligir daño (más con la espada).
var burst: float = 0.0
## Red (N1), cliente: títere. El anfitrión simula este mecha; aquí solo se mueve hacia
## lo recibido (net_target, de NetCodec) y se anima, sin estados, armas ni daño.
var net_puppet: bool = false
## Aliado con IA (SquadController): no avisa al HUD ni a la cámara del jugador al recibir daño.
var is_ai: bool = false
var net_target: Dictionary = {}
var _net_age: float = 0.0
var _net_tf_to: int = -1
var _net_tf_t: float = 0.0
@export_group("Full Burst")
@export var burst_max: float = 100.0
## Pasivas de piezas: ganancia de barra y misiles extra por salva.
@export var burst_gain_mult: float = 1.0
@export var burst_missiles: int = 0

const TRACKED_INPUTS: Array[StringName] = [&"quick_boost", &"transform", &"jump_ascend", &"melee", &"special", &"heavy", &"burst", &"guardian"]
const PIVOT_NAMES: Array[StringName] = [&"Pelvis", &"Spine", &"Neck", &"Hip_L", &"Hip_R", &"Knee_L", &"Knee_R",
	&"Ankle_L", &"Ankle_R", &"Shoulder_L", &"Shoulder_R", &"Elbow_L", &"Elbow_R", &"Airframe"]

func _ready() -> void:
	zones = ZoneDamage.new()
	zones.setup(self)
	add_child(zones)
	loadout = Loadout.new()
	loadout.setup(self)
	add_child(loadout)
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	if input == null:
		input = MechaInput.new(input_device, player_index)
	_spawn_transform = global_transform
	facing_yaw = global_rotation.y
	_capture_default_stats()
	_bind_visual()
	audio = MechaAudio.new(self, audio_root)
	state_machine.setup(self)
	state_machine.state_changed.connect(_on_state_changed)
	air_chain = AirChain.new()
	air_chain.setup(self)
	add_child(air_chain)
	var ws := get_node_or_null("WeaponSystem") as WeaponSystem
	if ws != null and not ws.heat_changed.is_connected(_on_weapon_heat):
		ws.heat_changed.connect(_on_weapon_heat)
		ws.muzzle_fired.connect(_on_muzzle_fired)
	if chassis != null:
		# Con modelos .glb el Visual se arma en ejecución (la escena guarda solo el
		# fallback procedural): así los materiales compartidos y el culling se aplican.
		apply_chassis(chassis, chassis.model_set != &"" and ModelLibrary.enabled)
	energy = max_energy
	health = max_health
	_apply_mode_visuals(mode)
	energy_changed.emit(energy, max_energy)
	health_changed.emit(health, max_health)

func _physics_process(delta: float) -> void:
	if net_puppet:
		_net_puppet_step(delta)
		return
	input.poll()
	_update_input_buffer(delta)
	_update_timers(delta)
	if not alive:
		velocity.x = move_toward(velocity.x, 0.0, ground_friction * delta)
		velocity.z = move_toward(velocity.z, 0.0, ground_friction * delta)
		apply_gravity(delta)
		move_and_slide()
		_animate_death(delta)
		audio.update(delta)
		return
	_prev_velocity = velocity
	state_machine.physics_update(delta)
	if not velocity.is_finite():
		push_warning("[Mecha] Velocidad inválida en %s; se reinicia." % state_machine.current_name())
		velocity = Vector3.ZERO
	_fall_speed = -velocity.y
	_update_air_pass()
	move_and_slide()
	_stay_inside()
	_detect_landing()
	if input.just_pressed(InputSetup.VIEW) and camera_rig.cockpit != null and not loadout.menu_open():
		camera_rig.cockpit.toggle()
	if camera_rig.fp_blend() > 0.5 and mode != Mode.JET:
		aim_hold_time = maxf(aim_hold_time, 0.3)   # en cabina el cuerpo sigue a la vista y los brazos se ven
	_update_facing(delta)
	_animate(delta)

## Por encima del muro no se sale de la arena. En Resistencia no se toca: reglas de siempre.
func _stay_inside() -> void:
	if ArenaMap.sky <= ArenaMap.SKY_ENDURANCE or global_position.y < 26.0:
		return
	const LIM: float = ArenaMap.HALF - 3.0
	for ax: int in [Vector3.AXIS_X, Vector3.AXIS_Z]:
		if absf(global_position[ax]) > LIM:
			global_position[ax] = clampf(global_position[ax], -LIM, LIM)
			if velocity[ax] * global_position[ax] > 0.0:
				velocity[ax] = 0.0

## Red (N1): sigue la instantánea con corrección suave (extrapola como mucho 0,12 s).
func _net_puppet_step(delta: float) -> void:
	if net_target.is_empty():
		return
	var t: Dictionary = net_target
	_net_age += delta
	_prev_velocity = velocity
	var tvel: Vector3 = t.vel
	var goal: Vector3 = (t.pos as Vector3) + tvel * minf(_net_age, 0.12)
	var err: Vector3 = goal - global_position
	if err.length() > 12.0:
		global_position = goal
		reset_physics_interpolation()
	else:
		velocity = tvel + err * 10.0
		if t.on_floor:
			velocity.y = minf(velocity.y, -2.0)   # pegado al suelo: is_on_floor() vale para la animación
		move_and_slide()
	velocity = tvel
	_fall_speed = -tvel.y
	rotation.y = lerp_angle(rotation.y, float(t.yaw), 1.0 - exp(-18.0 * delta))
	facing_yaw = rotation.y
	# Vida: muerte y reaparición como en el anfitrión.
	if bool(t.alive) != alive:
		alive = bool(t.alive)
		visual.visible = alive
		if not alive:
			release_all_thrust()
			stop_loop(&"SFX_ThrusterLoop")
			FX.explosion(global_position + Vector3.UP * 4.0, 7.0)
			play_sfx(&"SFX_Explosion", 0.05)
			died.emit()
		else:
			global_position = t.pos
			reset_physics_interpolation()
			respawned.emit()
	if not alive:
		return
	# Transformación: se reproduce con el reloj local (duración real, sin saltos por red).
	var to_mode: int = int(t.to_mode)
	if t.transforming and _net_tf_to != to_mode and to_mode != int(mode):
		_net_tf_to = to_mode
		_net_tf_t = float(t.blend)
		begin_transform_fx(to_mode as Mode)
	if _net_tf_to >= 0:
		_net_tf_t = minf(_net_tf_t + delta / maxf(transform_duration, 0.05), 1.0)
		set_transform_blend(_net_tf_t, _net_tf_to as Mode)
		if _net_tf_t >= 1.0 or (not t.transforming and int(t.mode) != _net_tf_to):
			complete_transform((_net_tf_to if _net_tf_t >= 1.0 else int(t.mode)) as Mode)
			_net_tf_to = -1
	elif int(t.mode) != int(mode) and not t.transforming:
		complete_transform(int(t.mode) as Mode)   # cambio forzado (reaparición, unirse a media partida)
	request_thrust(&"net", float(t.thrust))
	aim_hold_time = 0.25 if t.aiming else 0.0
	loadout.set_loadout(Loadout.Set.BLADE if t.get("blade", false) else Loadout.Set.GUNS)
	loadout.net_raised = bool(t.get("shield", false))
	set_melee_pose(bool(t.melee), float(t.melee_t), int(t.sweep), float(t.spin))
	_detect_landing()
	_animate(delta)

## Red (N1): instantánea nueva para el títere.
func net_set_target(t: Dictionary) -> void:
	net_target = t
	_net_age = 0.0

func _on_state_changed(_previous: StringName, current: StringName) -> void:
	# El empuje del estado saliente ya lo liberó la StateMachine (entre exit y enter).
	state_changed.emit(current)

# =====================================================================
# Entrada
# =====================================================================
func get_move_input() -> Vector2:
	return input.move_vector()

func get_move_direction() -> Vector3:
	var v: Vector2 = get_move_input()
	return camera_rig.get_yaw_basis() * Vector3(v.x, 0.0, v.y)

## Correr rápido: joystick táctil al borde, mantener BOOST (táctil) o Shift / B.
## Vale en robot, vehículo de tierra, caza, guardián y helicóptero.
func sprint_factor() -> float:
	if not (touch_sprint or (input != null and input.sprint_held())):
		return 1.0
	if mode == Mode.ROBOT:
		return TOUCH_SPRINT_MULT
	return FLIGHT_SPRINT_MULT if is_flying_form() else VEHICLE_SPRINT_MULT

## Aceleración extra con el sprint pulsado (1 = sin sprint).
func sprint_accel() -> float:
	if sprint_factor() <= 1.0:
		return 1.0
	if mode == Mode.ROBOT:
		return SPRINT_ACCEL
	return FLIGHT_SPRINT_ACCEL if is_flying_form() else VEHICLE_SPRINT_ACCEL

## Inclinación (rad) que pide la mira en caza: 0 cerca de la vista nivelada.
func flight_aim_pitch() -> float:
	var p: float = camera_rig.pitch + deg_to_rad(6.0)
	var dead: float = deg_to_rad(flight_aim_dead_deg)
	return signf(p) * maxf(absf(p) - dead, 0.0) * 1.15

# --- E6: deslizamiento en tierra ---
func can_skate() -> bool:
	return skate_enabled and mode == Mode.ROBOT and landing_lag <= 0.0

func skate_friction() -> float:
	return walk_brake() * skate_brake_ratio

## Por debajo de esta velocidad, sin empujar el stick, vuelve a andar.
func skate_exit_speed() -> float:
	return walk_speed * 0.47

## ¿El robot patina ahora? Vale también para títeres de red (se deduce del empuje).
func is_skating() -> bool:
	if not skate_enabled or mode != Mode.ROBOT or _transforming or not alive or not is_on_floor():
		return false
	if net_puppet:
		return not _melee_active and _thrust > 0.3 and horizontal_speed() > skate_exit_speed()
	return skating or state_machine.current_name() == &"QuickBoost"

## Encendido de los propulsores al pasar de andar a deslizar.
func skate_ignite(sprint: bool) -> void:
	var now: int = Time.get_ticks_msec()
	if now - _skate_ms < 500:
		return
	_skate_ms = now
	play_sfx(&"SFX_QuickBoost", 0.08, -8.0 if sprint else -13.0, 0.85)
	FX.dust(global_position, (0.8 if sprint else 0.5) * sqrt(mass))
	if sprint:
		camera_rig.fov_kick(3.0)

func get_camera_forward() -> Vector3:
	return camera_rig.get_yaw_basis() * Vector3.FORWARD

## true si la acción se pulsó hace menos de input_buffer_time (y la consume).
func consume_input(action: StringName) -> bool:
	if _input_buffer.get(action, 0.0) > 0.0:
		_input_buffer[action] = 0.0
		return true
	return false

func peek_input(action: StringName) -> bool:
	return _input_buffer.get(action, 0.0) > 0.0

## Golpes con búfer más largo: pulsar un poco antes de que acabe el golpe ya
## cuenta (combos más fluidos sin tener que clavar el ritmo).
const LONG_BUFFER: Array[StringName] = [&"melee", &"heavy", &"special", &"burst"]
const LONG_BUFFER_TIME: float = 0.24

func _update_input_buffer(delta: float) -> void:
	for action: StringName in TRACKED_INPUTS:
		if input.just_pressed(action):
			_input_buffer[action] = LONG_BUFFER_TIME if LONG_BUFFER.has(action) else input_buffer_time
		elif _input_buffer.has(action):
			_input_buffer[action] = maxf(_input_buffer[action] - delta, 0.0)

## Encola una acción como si se acabara de pulsar.
func buffer_input(action: StringName) -> void:
	_input_buffer[action] = LONG_BUFFER_TIME

func clear_input_buffer() -> void:
	_input_buffer.clear()

# =====================================================================
# Física para los estados
# =====================================================================
func gravity_accel() -> float:
	return _gravity * gravity_multiplier

func apply_gravity(delta: float, g_scale: float = 1.0) -> void:
	var fall: float = fall_weight if mode == Mode.ROBOT and velocity.y < 0.0 and g_scale >= 1.0 else 1.0
	velocity.y = maxf(velocity.y - gravity_accel() * g_scale * fall * delta, -max_fall_speed)

## Aceleración y frenada a pie o deslizando según el tonelaje.
func walk_accel() -> float:
	return ground_acceleration * start_weight / clampf(sqrt(mass), 0.85, 1.45)

func walk_brake() -> float:
	return ground_friction * stop_weight / clampf(sqrt(mass), 0.85, 1.45)

func accelerate_horizontal(target: Vector3, acceleration: float, delta: float) -> void:
	var h := Vector3(velocity.x, 0.0, velocity.z)
	var lag: float = 0.25 if landing_lag > 0.0 else 1.0
	h = h.move_toward(Vector3(target.x, 0.0, target.z) * move_speed_multiplier * guard_speed * lag, acceleration * delta)
	velocity.x = h.x
	velocity.z = h.z

func apply_horizontal_friction(friction: float, delta: float) -> void:
	var h := Vector3(velocity.x, 0.0, velocity.z).move_toward(Vector3.ZERO, friction * delta)
	velocity.x = h.x
	velocity.z = h.z

func horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()

# =====================================================================
# Inercia de vuelo: empuje con régimen, arrastre al soltar y masa
# =====================================================================
## Escala de respuesta por masa del chasis (los pesados aceleran y frenan menos).
func inertia_scale() -> float:
	return clampf(1.0 / sqrt(maxf(mass, 0.1)), 0.7, 1.2)

## Sube el régimen con empuje activo y lo baja al soltar. Devuelve el régimen.
func update_spool(active: bool, delta: float) -> float:
	var t: float = maxf(thrust_spool_time * sqrt(maxf(mass, 0.1)), 0.01)
	thrust_spool = move_toward(thrust_spool, 1.0 if active else 0.0, delta / t * (1.0 if active else 1.6))
	return thrust_spool

## Empuje horizontal hacia `target`: arranca con el régimen, pesa con la masa y
## pierde fuerza cerca de la punta (curva, no recta).
func thrust_horizontal(target: Vector3, acceleration: float, delta: float) -> void:
	var h := Vector3(velocity.x, 0.0, velocity.z)
	var t := Vector3(target.x, 0.0, target.z) * move_speed_multiplier
	var top: float = t.length()
	var ratio: float = clampf(h.dot(t / top) / top, 0.0, 1.0) if top > 0.01 else 0.0
	var curve: float = lerpf(thrust_falloff_start, thrust_falloff_end, ratio)
	var a: float = acceleration * inertia_scale() * (0.3 + 0.7 * thrust_spool) * curve
	h = h.move_toward(t, a * delta)
	velocity.x = h.x
	velocity.z = h.z

## Sin empuje: arrastre exponencial + frenado lineal suave. Más masa = más planeo.
func drag_horizontal(linear_brake: float, delta: float) -> void:
	var k: float = inertia_scale()
	var h := Vector3(velocity.x, 0.0, velocity.z) * exp(-flight_drag * k * delta)
	h = h.move_toward(Vector3.ZERO, linear_brake * k * delta)
	velocity.x = h.x
	velocity.z = h.z

## Vertical con inercia: empujar hacia target_vy acelera según el régimen; soltar o
## invertir frena con flight_vertical_carry (sube un poco más antes de estabilizar).
func thrust_vertical(target_vy: float, acceleration: float, delta: float) -> void:
	var diff: float = target_vy - velocity.y
	var pushing: bool = absf(target_vy) > 0.01 and signf(diff) == signf(target_vy)
	var a: float = acceleration * inertia_scale() * ((0.35 + 0.65 * thrust_spool) if pushing else flight_vertical_carry)
	velocity.y = move_toward(velocity.y, target_vy, a * delta)

## Postura aérea actual en grados (cabeceo, alabeo) — pruebas y depuración.
func air_pose_deg() -> Vector2:
	return Vector2(rad_to_deg(_air_pose.x), rad_to_deg(_air_pose.y))

## Régimen visual de los propulsores (0..1), suavizado.
func thrust_level() -> float:
	return _thrust

## Empuje ya suavizado, aceleración suavizada (mundo) y pivotes: los usa Thrusters.
var _seen_thrust: float = 0.0
func thrust_now() -> float:
	return _thrust

func accel_smooth() -> Vector3:
	return _anim_accel

func is_transforming() -> bool:
	return _transforming or _fold_running

func is_pivot(n: Node) -> bool:
	return _pivots.values().has(n)

func pivot(n: StringName) -> Node3D:
	return _pivots.get(n) as Node3D

# =====================================================================
# Empuje con dueño (propulsores + bucle de audio)
# =====================================================================
func request_thrust(owner_id: StringName, level: float) -> void:
	if level <= 0.0:
		_thrust_requests.erase(owner_id)
	else:
		_thrust_requests[owner_id] = clampf(level, 0.0, 1.0)

func release_thrust(owner_id: StringName) -> void:
	_thrust_requests.erase(owner_id)

func release_all_thrust() -> void:
	_thrust_requests.clear()

func thrust_target() -> float:
	var t: float = 0.0
	for v: float in _thrust_requests.values():
		t = maxf(t, v)
	return t

## Compatibilidad con código anterior: empuje "legacy".
func set_thrust(level: float) -> void:
	request_thrust(&"legacy", level)

# =====================================================================
# Energía
# =====================================================================
func spend_energy(amount: float) -> bool:
	if energy < amount:
		return false
	energy -= amount
	_regen_block = energy_regen_delay
	_emit_energy()
	return true

func drain_energy(amount: float) -> bool:
	if energy <= 0.0:
		return false
	energy = maxf(energy - amount, 0.0)
	_regen_block = energy_regen_delay
	_emit_energy()
	return true

## Devuelve energía (combo aéreo). No adelanta la regeneración normal.
func restore_energy(amount: float) -> void:
	energy = minf(energy + amount, max_energy)
	_emit_energy()

func can_quick_boost() -> bool:
	return energy >= boost_cost() and landing_lag <= 0.0

## E19: la espada solo golpea con el equipo de espada y escudo; con dos armas, solo se dispara.
func can_swing() -> bool:
	return loadout != null and loadout.blade_active()

## E13: ¿alcanza para un dash que además corta la acción en curso?
func can_dash_cancel() -> bool:
	return can_quick_boost() and energy >= boost_cost() + cancel_energy_cost

## Cobra la cancelación y la hace notar. La llama QuickBoost tras pagar el dash.
func pay_dash_cancel() -> void:
	spend_energy(cancel_energy_cost)
	cancel_flash = 0.35
	play_sfx(&"SFX_Charge", 0.04, -4.0, 1.5)
	FX.charge_flash(global_position + Vector3.UP * 4.0, Color(0.55, 0.9, 1.0), 0)

## 0 = ligero (SR-5) · 1 = el más pesado (TITÁN-01). Reparte los tiempos de cancelación.
func heaviness() -> float:
	return clampf(inverse_lerp(0.8, 2.0, mass), 0.0, 1.0)

## Peso del aterrizaje pesado, 1 → 0 (postura agachada).
func landing_weight() -> float:
	return clampf(landing_lag / maxf(_landing_total, 0.01), 0.0, 1.0)

## Coste real del Quick Boost: sobrecalentado (Temperatura 100) cuesta más.
func boost_cost() -> float:
	var w := get_node_or_null("WeaponSystem") as WeaponSystem
	return boost_energy_cost * (w.overheat_boost_cost_mult if w != null and w.overheated else 1.0)

## Solo los chasis con transformación (y con forma de caza) pueden transformarse.
func can_transform_now() -> bool:
	return can_transform and jet_form != null and energy >= transform_energy_cost

func _emit_energy() -> void:
	if absf(energy - _last_energy_emit) > 0.25 or energy <= 0.0 or energy >= max_energy:
		_last_energy_emit = energy
		energy_changed.emit(energy, max_energy)

func _update_timers(delta: float) -> void:
	aim_hold_time = maxf(aim_hold_time - delta, 0.0)
	invulnerable_time = maxf(invulnerable_time - delta, 0.0)
	_arm_kick = move_toward(_arm_kick, 0.0, delta * 4.0)
	_update_flash(delta)
	if _residue > 0.0:
		_residue = maxf(_residue - delta * 0.02, 0.0)
		_update_residue_material()
	# Referencia del suelo para la suciedad del shader de casco.
	if absf(global_position.y - _last_ground_ref) > 0.05:
		_last_ground_ref = global_position.y
		for m: ShaderMaterial in _hull_materials:
			m.set_shader_parameter(&"ground_ref", _last_ground_ref)
	_sync_hull_overdrive()
	if _stagger_accum_timer > 0.0:
		_stagger_accum_timer -= delta
		if _stagger_accum_timer <= 0.0:
			_stagger_accum = 0.0
	if _regen_block > 0.0:
		_regen_block -= delta
	elif energy < max_energy:
		energy = minf(energy + energy_regen * delta, max_energy)
		_emit_energy()

# =====================================================================
# Chasis y estadísticas
# =====================================================================
const STAT_KEYS: Array[StringName] = [&"walk_speed", &"ground_acceleration", &"ground_friction", &"turn_speed",
	&"air_acceleration", &"gravity_multiplier", &"jump_velocity", &"hover_energy_per_sec", &"boost_distance",
	&"boost_energy_cost", &"boost_iframes", &"flight_speed", &"flight_acceleration", &"max_energy", &"energy_regen",
	&"max_health", &"armor", &"stagger_threshold", &"vehicle_speed", &"vehicle_acceleration", &"vehicle_brake",
	&"vehicle_turn_speed", &"vehicle_grip", &"ram_damage", &"ram_min_speed"]
var _defaults: Dictionary = {}

func _capture_default_stats() -> void:
	for k: StringName in STAT_KEYS:
		_defaults[k] = get(k)

## Aplica un chasis: estadísticas, aspecto, colisión y arma cuerpo a cuerpo.
func apply_chassis(data: ChassisData, rebuild_visual: bool = true) -> void:
	chassis = data
	mass = data.mass
	can_transform = data.can_transform
	var base: Dictionary = _defaults.duplicate()
	for k: Variant in data.stats:
		base[StringName(k)] = data.stats[k]
	base[&"armor"] = data.armor
	stats.set_base(base)
	if mode != Mode.ROBOT:
		complete_transform(Mode.ROBOT)
	var shape := collision_shape.shape as CapsuleShape3D
	if shape != null:
		shape = shape.duplicate() as CapsuleShape3D
		shape.radius = data.radius
		shape.height = data.height
		collision_shape.shape = shape
		collision_shape.position = Vector3(0.0, data.height * 0.5, 0.0)
	if rebuild_visual or visual.get_node_or_null("RobotForm") == null:
		var new_visual: Node3D = ChassisBuilder.build_visual(data)
		var old: Node3D = visual
		remove_child(old)
		old.queue_free()
		add_child(new_visual)
		move_child(new_visual, 1)
		visual = new_visual
	else:
		ChassisBuilder.restyle(visual, data)
	_bind_visual()
	recompute_stats()
	energy = max_energy
	health = max_health
	mode = Mode.ROBOT
	_apply_mode_visuals(mode)
	chassis_changed.emit(data)
	health_changed.emit(health, max_health)
	energy_changed.emit(energy, max_energy)

## Cambio de robot en plena oleada: el nuevo entra con el mismo desgaste (vida, energía,
## zonas dañadas y recargas), para que cambiar no sea una curación gratis.
func swap_chassis(data: ChassisData) -> void:
	var hp: float = health / maxf(max_health, 1.0)
	var en: float = energy / maxf(max_energy, 1.0)
	var wear: Array[float] = zones.level.duplicate()
	var melee := get_node_or_null("MeleeSystem") as MeleeSystem
	var ability := get_node_or_null("VehicleAbility") as VehicleAbility
	var melee_cd: float = melee.special_cooldown if melee != null else 0.0
	var ability_cd: float = ability.cooldown if ability != null else 0.0
	state_machine.transition_to(&"Idle")
	apply_chassis(data)
	health = max_health * hp
	energy = max_energy * en
	health_changed.emit(health, max_health)
	energy_changed.emit(energy, max_energy)
	zones.restore(wear)
	if melee != null:
		melee.special_cooldown = melee_cd
	if ability != null:
		ability.cooldown = ability_cd

## Recalcula estadísticas (base del chasis + mejoras) y las aplica a los
## subsistemas que tengan una propiedad con ese nombre.
func recompute_stats() -> void:
	var health_ratio: float = health / max_health if max_health > 0.0 else 1.0
	var energy_ratio: float = energy / max_energy if max_energy > 0.0 else 1.0
	var targets: Array[Object] = [self]
	for child_name: String in ["WeaponSystem", "MeleeSystem"]:
		var n: Node = get_node_or_null(child_name)
		if n != null:
			targets.append(n)
	for k: Variant in stats.keys():
		var key := StringName(k)
		for t: Object in targets:
			if key in t:
				# Valor por defecto del subsistema capturado UNA vez: evita que los
				# multiplicadores se acumulen al recalcular o cambiar de chasis.
				if not _defaults.has(key):
					_defaults[key] = float(t.get(key))
				if not stats.base.has(key):
					stats.base[key] = _defaults[key]
				t.set(key, stats.value(key))
				break
	armor = clampf(armor, 0.0, 0.8)
	health = max_health * health_ratio
	energy = max_energy * energy_ratio
	health_changed.emit(health, max_health)
	energy_changed.emit(energy, max_energy)

## Vuelve a encontrar pivotes, formas, llamas y materiales tras cambiar el Visual.
func _bind_visual() -> void:
	_pivots.clear()
	_foot_fx[true] = visual.find_child("FootFX_L", true, false)
	_foot_fx[false] = visual.find_child("FootFX_R", true, false)
	_last_ground_ref = INF
	for n: StringName in PIVOT_NAMES:
		var node := visual.find_child(String(n), true, false) as Node3D
		if node != null:
			_pivots[n] = node
	robot_form = visual.get_node_or_null("RobotForm") as Node3D
	_robot_form_base = robot_form.position if robot_form != null else Vector3.ZERO
	_air_pose = Vector2.ZERO
	jet_form = visual.get_node_or_null("JetForm") as Node3D
	heli_form = visual.get_node_or_null("HeliForm") as Node3D
	_flames_robot.clear()
	_flames_back.clear()
	_flames_jet.clear()
	if robot_form != null:
		for f: Node in robot_form.find_children("Flame*", "Node3D", true, false):
			_flames_robot.append(f as Node3D)
		var pack := robot_form.find_child("Backpack", true, false)
		for f: Node3D in _flames_robot:
			if pack != null and pack.is_ancestor_of(f):
				_flames_back[f] = true
	_bind_foot_jets()
	_wheels.clear()
	_heli_rotor = visual.find_child("HeliRotor", true, false) as Node3D
	_rotor_folded = visual.find_child("RotorFolded", true, false) as Node3D
	_tail_rotor = visual.find_child("TailRotor", true, false) as Node3D
	_scarf_wings.clear()
	for wn: String in ["ScarfWing_L", "ScarfWing_R"]:
		var wnode := visual.find_child(wn, true, false) as Node3D
		if wnode != null:
			_scarf_wings.append(wnode)
	if jet_form != null:
		for f: Node in jet_form.find_children("Flame*", "Node3D", true, false):
			_flames_jet.append(f as Node3D)
		for w: Node in jet_form.find_children("Wheel*", "Node3D", true, false):
			_wheels.append(w as Node3D)
	_bind_wheels()
	_trail_markers.clear()
	if jet_form != null:
		for mk: Node in jet_form.find_children("JetThrusterFX_*", "Node3D", true, false):
			_trail_markers.append(mk as Node3D)
	_jets = Thrusters.new(self)
	_jets.bind(_foot_jets)
	FX.ribbon_release(self)
	_airframe_base_y = _pivots[&"Airframe"].position.y if _pivots.has(&"Airframe") else 3.2
	_fold = TransformFold.create(visual, chassis.height if chassis != null else 8.0, _airframe_base_y,
		chassis.vehicle if chassis != null else ChassisData.Vehicle.JET) if chassis != null and chassis.can_transform else null
	_fold_running = false
	_fold_p = 1.0 if mode == Mode.JET else 0.0
	_fold_target = _fold_p
	_fold_g = 1.0 if _fold_guardian(mode) else 0.0
	_fold_target_g = _fold_g
	_pose.bind()
	_hull_materials.clear()
	# Materiales nuevos: forzar el próximo envío de calor/sobrecarga/suelo/residuos.
	_hull_heat_sent = -1.0
	_hull_over_sent = -1.0
	_residue_sent = -1.0
	_last_ground_ref = INF
	for m: Node in visual.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		var mat := mi.material_override as ShaderMaterial
		if mat != null and not _hull_materials.has(mat):
			_hull_materials.append(mat)
		# Piezas .glb: usan materiales por superficie (los mismos materiales de rol).
		if mi.mesh != null and mat == null:
			for i: int in mi.mesh.get_surface_count():
				var sm := mi.get_surface_override_material(i) as ShaderMaterial
				if sm != null and not _hull_materials.has(sm):
					_hull_materials.append(sm)
	_update_residue_material()
	guns.bind(visual)
	if zones != null:
		zones.bind()
	if loadout != null:
		loadout.bind()
	_build_rigs()

## Cada forma en una sola malla articulada (RigMesh): de ~45 llamadas de dibujo a unas 6 por robot.
var _rigs: Array[RigMesh] = []
var _rigs_off: bool = false
func _build_rigs() -> void:
	_rigs.clear()
	if not RigMesh.enabled:
		return
	var h: float = (chassis.height if chassis != null else 8.0) * 1.6
	for form: Node3D in [robot_form, jet_form, heli_form]:
		if form == null:
			continue
		var list: Array[MeshInstance3D] = []
		for n: Node in form.find_children("*", "MeshInstance3D", true, false):
			if RigMesh.mergeable(n as MeshInstance3D):
				list.append(n as MeshInstance3D)
		if list.size() >= 4:
			var r := RigMesh.build(form, list, AABB(Vector3(-h, -h, -h), Vector3(h, h, h) * 2.0))
			_rigs.append(r)
			_hull_materials.append_array(r.hulls)   # calor, daño y destellos llegan también al casco unido
	set_rigs_dissolved(_rigs_off)

## La cabina esconde unas piezas sí y otras no: ahí se dibujan sueltas.
func set_rigs_dissolved(on: bool) -> void:
	_rigs_off = on
	for r: RigMesh in _rigs:
		if is_instance_valid(r):
			r.dissolve(on)

func hull_materials() -> Array[ShaderMaterial]:
	return _hull_materials

# =====================================================================
# Modos y transformación
# =====================================================================
func set_transform_blend(t: float, to_mode: Mode) -> void:
	_transforming = true
	_transform_to = to_mode
	_transform_blend = clampf(t, 0.0, 1.0)
	if _fold != null and _fold_handles(mode, to_mode):
		if not _fold_running:
			_fold_p = 1.0 if mode == Mode.JET else 0.0
			_fold_g = 1.0 if _fold_guardian(mode) else 0.0
			_fold_running = true
			if _fold.kit:
				FX.ignite(global_position + Vector3.UP * 3.0, 3.0)
		_fold_target = 1.0 if to_mode == Mode.JET else 0.0
		_fold_target_g = 1.0 if to_mode == Mode.GUARDIAN else 0.0

## true si el plegado mecánico cubre este cambio (robot, caza y guardián GERWALK).
func _fold_handles(from: Mode, to: Mode) -> bool:
	if from == to:
		return false
	for m: Mode in [from, to]:
		if m == Mode.GUARDIAN and not _fold_guardian(m):
			return false
	return true

## Guardián que se arma con el plegado (GV-3): mitad avión, mitad robot, como en Robotech.
## El M-9 tiene su propio helicóptero y no usa esto.
func _gerwalk(m: Mode) -> bool:
	return m == Mode.GUARDIAN and _fold != null and heli_form == null and _fold.has_gerwalk()

## Guardián que el plegado sabe armar: GERWALK (GV-3) o helicóptero (M-9, E7).
func _fold_guardian(m: Mode) -> bool:
	return _gerwalk(m) or (m == Mode.GUARDIAN and _fold != null and _fold.has_heli())

## Avance del plegado (p: robot→caza, g: →guardián); al llegar deja las formas como el modo final.
func _update_fold(delta: float) -> void:
	var step: float = delta / maxf(_fold.duration if _fold.duration > 0.0 else fold_duration, 0.05)
	var was_p: float = _fold_p
	var was_g: float = _fold_g
	_fold_p = move_toward(_fold_p, _fold_target, step)
	_fold_g = move_toward(_fold_g, _fold_target_g, step)
	# El guardián manda si se mueve (caza ↔ guardián mueve los dos a la vez).
	for st: StringName in (TransformFold.crossed(was_g, _fold_g) if was_g != _fold_g else TransformFold.crossed(was_p, _fold_p)):
		_fold_stage(st)
	_fold.apply(_fold_p, _fold_g, _melee_active)
	if _fold.kit and (was_p < TransformFold.KIT_ROBOT_OFF) != (_fold_p < TransformFold.KIT_ROBOT_OFF):
		FX.ignite(global_position + Vector3.UP * 3.2, 4.5)
	if _fold_p == _fold_target and _fold_g == _fold_target_g and not _transforming:
		_fold_running = false
		if not _gerwalk(mode):
			_fold.reset()  # robot de pie (oculto si quedó en caza)
		_apply_mode_visuals(mode)

## Inicio del cambio de forma: acercamiento leve de cámara; sin plegado, un solo sonido.
func begin_transform_fx(to_mode: Mode) -> void:
	if not is_ai:
		camera_rig.fov_kick(-5.0)
	if _fold == null or not _fold_handles(mode, to_mode):
		play_sfx(&"SFX_Transform", 0.04)

## E7: cada etapa del plegado suena y suelta chispas o vapor donde ocurre.
func _fold_stage(st: StringName) -> void:
	var tone: float = 1.0 / pow(mass, 0.35)   # los pesados suenan más graves
	var show_fx: bool = visual.is_visible_in_tree()
	match st:
		&"unlock":
			play_sfx(&"SFX_TfUnlock", 0.03, -1.0, tone)
			_joint_fx([&"Shoulder_L", &"Shoulder_R", &"Hip_L", &"Hip_R"], false, show_fx)
		&"servo":
			play_sfx(&"SFX_TfServo", 0.04, 0.0, tone)
		&"legs":
			play_sfx(&"SFX_TfLegs", 0.04, 0.0, tone)
			_joint_fx([&"Knee_L", &"Knee_R"], true, show_fx)
		&"arms":
			play_sfx(&"SFX_TfArms", 0.04, -1.0, tone)
			_joint_fx([&"Shoulder_L", &"Shoulder_R"], true, show_fx)
		&"wings":
			# Alas, palas o carrocería: los blindados no tienen hoja que desplegar.
			if _fold.style == &"crouch" and _fold_target_g < 0.5 and _fold_g < 0.5:
				play_sfx(&"SFX_TfLegs", 0.04, -2.0, tone * 1.18)
			else:
				play_sfx(&"SFX_TfWings", 0.04, 0.0, tone)
		&"ignite":
			if _fold_target_g >= 0.5 and _fold.has_heli():
				play_sfx(&"SFX_TfRotor", 0.02, 0.0, 1.0)
			elif _fold_target_g >= 0.5 or vehicle_flies():
				play_sfx(&"SFX_TfJet", 0.03, 0.0, tone)
			else:
				play_sfx(&"SFX_TfEngine", 0.03, 0.0, tone)
		&"lock", &"stand":
			play_sfx(&"SFX_TfLock" if st == &"lock" else &"SFX_TfStand", 0.03, 0.0, tone)
			if show_fx:
				var c: Vector3 = global_position + Vector3.UP * (3.4 if st == &"lock" else 1.0)
				if not _fold.kit:   # el Kage-Pyro lleva fuego propio
					FX.steam(c, 1.6)
				FX.hit_flash(c, 5.0, chassis.color_glow if chassis != null else Color(0.6, 0.9, 1.0), 0.18)
				if is_on_floor():
					FX.dust(global_position, 0.9 * sqrt(mass))
			if not is_ai:
				camera_rig.add_trauma(0.16)
				camera_rig.fov_kick(5.0)

## Chispas y vapor en las uniones que se sueltan o encajan.
func _joint_fx(names: Array[StringName], sparks: bool, show_fx: bool) -> void:
	if not show_fx or is_ai:
		return
	for n: StringName in names:
		var piv := _pivots.get(n) as Node3D
		if piv == null:
			continue
		if sparks:
			var out: Vector3 = piv.global_position - (global_position + Vector3.UP * 4.0)
			FX.metal_sparks(piv.global_position, out.normalized(), 0.35)
		elif not _fold.kit:
			FX.steam(piv.global_position, 0.7)
	if sparks:
		camera_rig.add_trauma(0.05)

## true si está en guardián tipo GERWALK (pose de avión con piernas y brazos).
func is_gerwalk() -> bool:
	return _gerwalk(mode)

## Corta el plegado y deja el rig de pie; la forma visible pasa a ser la del modo.
func cancel_fold() -> void:
	if _fold == null:
		return
	_fold_running = false
	_fold.reset()
	_fold_p = 1.0 if mode == Mode.JET else 0.0
	_fold_target = _fold_p
	_fold_g = 1.0 if _fold_guardian(mode) else 0.0
	_fold_target_g = _fold_g

## Mezcla de guardián GERWALK (0 … 1; -1 si el chasis no lo tiene).
func gerwalk_progress() -> float:
	return _fold_g if _fold != null else -1.0

## Progreso del plegado mecánico (0 robot … 1 caza; -1 si el chasis no lo tiene).
func fold_progress() -> float:
	return _fold_p if _fold != null else -1.0

func is_folding() -> bool:
	return _fold_running

## Modo vehículo actual: aire (caza, guardián) o tierra (moto, transporte, acorazado).
func is_vehicle() -> bool:
	return mode == Mode.JET

func vehicle_flies() -> bool:
	return chassis != null and chassis.vehicle_flies()

## true si la forma actual vuela (caza o guardián).
func is_flying_form() -> bool:
	return mode == Mode.GUARDIAN or (mode == Mode.JET and vehicle_flies())

func is_ground_vehicle() -> bool:
	return mode == Mode.JET and not vehicle_flies()

func has_guardian() -> bool:
	return chassis != null and chassis.guardian_mode

## Destino al pulsar transformar: robot ↔ vehículo; desde guardián, a robot.
## want_guardian (GV-3): C o LB + transformar → guardián desde robot o caza.
func next_mode(want_guardian: bool = false) -> Mode:
	if want_guardian and has_guardian() and mode != Mode.GUARDIAN:
		return Mode.GUARDIAN
	if mode == Mode.ROBOT:
		return Mode.JET
	return Mode.ROBOT

func complete_transform(to_mode: Mode) -> void:
	_transforming = false
	_transform_blend = 0.0
	if to_mode == Mode.JET and jet_form == null:
		to_mode = Mode.ROBOT
	if to_mode == Mode.GUARDIAN and not has_guardian():
		to_mode = Mode.ROBOT
	if mode != to_mode:
		mode = to_mode
		mode_changed.emit(mode)
	if _fold_running and ((mode == Mode.JET) != (_fold_target >= 1.0) or (mode == Mode.GUARDIAN) != (_fold_target_g >= 1.0)):
		cancel_fold()  # cambio forzado (reaparición…): sin plegado a medias
	elif _fold != null and not _fold_running:
		_fold.reset()  # sin pose de guardián pegada al volver por la fuerza a robot o caza
	if mode != Mode.JET:
		FX.ribbon_release(self)  # al volver a robot no quedan colas del vehículo
		_air_trail_hold = AIR_TRAIL_HOLD_AFTER_TRANSFORM  # ni estelas aéreas pegadas a las del vehículo
	_apply_mode_visuals(mode)

func _apply_mode_visuals(m: Mode) -> void:
	if _fold_running:
		return  # el plegado decide qué forma se ve hasta terminar
	if robot_form != null:
		robot_form.visible = m != Mode.JET and not (m == Mode.GUARDIAN and heli_form != null)
		robot_form.scale = Vector3.ONE
	if heli_form != null:
		heli_form.visible = m == Mode.GUARDIAN
		heli_form.scale = Vector3.ONE
		heli_form.rotation = Vector3.ZERO
	if jet_form != null:
		jet_form.visible = m == Mode.JET
		jet_form.scale = Vector3.ONE
	visual.rotation = Vector3.ZERO

# =====================================================================
# Full Burst y build
# =====================================================================
func add_burst(amount: float) -> void:
	if amount <= 0.0 or burst >= burst_max:
		return
	burst = minf(burst + amount * burst_gain_mult, burst_max)
	burst_changed.emit(burst, burst_max)

func can_full_burst() -> bool:
	return alive and burst >= burst_max and has_node("StateMachine/FullBurst")

func consume_burst() -> void:
	burst = 0.0
	burst_changed.emit(burst, burst_max)

## Reconstruye TODOS los modificadores: mejoras de oleada + piezas equipadas.
## Única vía para cambiar modificadores → nunca se acumulan por error.
func rebuild_modifiers() -> void:
	stats.clear_modifiers()
	for child_name: String in ["Upgrades", "Build", "Zones"]:
		var n: Node = get_node_or_null(child_name)
		if n != null and n.has_method(&"contribute"):
			n.call(&"contribute", stats)
	recompute_stats()

# =====================================================================
# Daño
# =====================================================================
## Interfaz común de daño. poise_multiplier es opcional (compatibilidad v1).
func take_damage(amount: float, hit_position: Vector3, knockback: Vector3 = Vector3.ZERO, heavy: bool = false,
		source_position: Vector3 = Vector3.ZERO, poise_multiplier: float = 1.0) -> void:
	if not alive or amount <= 0.0:
		return
	if source_position == Vector3.ZERO:
		source_position = hit_position
	if invulnerable_time > 0.0 or _blocked_by_front(source_position):
		FX.impact(hit_position, (source_position - hit_position).normalized(), Color(0.6, 0.95, 1.0), false)
		return
	var through: float = loadout.absorb(amount, hit_position, knockback, heavy, source_position)
	if through <= 0.0:
		return
	amount *= through
	amount *= (1.0 - armor) * damage_taken_multiplier
	health = maxf(health - amount, 0.0)
	health_changed.emit(health, max_health)
	damaged.emit(amount, source_position)
	if zones != null:
		zones.hit(amount, hit_position, source_position, heavy)
	_pose.flinch(global_position - source_position, clampf(amount / maxf(max_health, 1.0) * 9.0, 0.12, 1.0) * (1.5 if heavy else 1.0))
	play_sfx(&"SFX_ImpactMetal", 0.1)
	if not is_ai:
		GameFeelManager.report_hit(hit_position, amount, heavy, true, source_position, health <= 0.0)
	if health <= 0.0:
		_death_dir = global_position - source_position
		_die()
		return
	_stagger_accum += amount * (1.6 if heavy else 1.0) * poise_multiplier
	_stagger_accum_timer = stagger_window
	if _stagger_accum >= stagger_threshold:
		_stagger_accum = 0.0
		state_machine.transition_to(&"Stagger", {"knockback": knockback / mass})
	else:
		velocity += knockback * 0.25 / mass

func _blocked_by_front(source: Vector3) -> bool:
	if frontal_invulnerable_deg <= 0.0:
		return false
	var to := source - global_position
	to.y = 0.0
	if to.length() < 0.1:
		return true
	var fwd := -global_basis.z
	return rad_to_deg(fwd.angle_to(to.normalized())) <= frontal_invulnerable_deg

func set_stagger_pose(amount: float) -> void:
	_stagger_pose = amount

## Residuos de combate en el casco (golpes de espada contra zombis).
func add_residue(amount: float) -> void:
	_residue = clampf(_residue + amount, 0.0, 1.0)
	_update_residue_material()

func _update_residue_material() -> void:
	# Antes se escribía cada frame mientras se desvanecía; ahora solo con saltos de 1 %.
	if _residue_sent >= 0.0 and absf(_residue - _residue_sent) < 0.01 and not (_residue == 0.0 and _residue_sent > 0.0):
		return
	_residue_sent = _residue
	for m: ShaderMaterial in _hull_materials:
		m.set_shader_parameter(&"residue", _residue)

# =====================================================================
# Salto visual B: Temperatura y sobrecarga en el casco
# =====================================================================
func _on_weapon_heat(h: float, _overheated: bool) -> void:
	_hull_heat_now = clampf(h / 100.0, 0.0, 1.0)
	_push_hull_heat()

## Berserker (M-9) o Fusión ígnea (Kage): comparación barata por frame, escribe solo al cambiar.
func _sync_hull_overdrive() -> void:
	if _melee_ref == null:
		_melee_ref = get_node_or_null(^"MeleeSystem") as MeleeSystem
	var ms: MeleeSystem = _melee_ref
	var over: float = 1.0 if ms != null and (ms.berserk_time > 0.0 or ms.fusion_active) else 0.0
	if over != _hull_over_sent:
		_push_hull_heat()

func _push_hull_heat() -> void:
	if _melee_ref == null:
		_melee_ref = get_node_or_null(^"MeleeSystem") as MeleeSystem
	var ms: MeleeSystem = _melee_ref
	var over: float = 1.0 if ms != null and (ms.berserk_time > 0.0 or ms.fusion_active) else 0.0
	var heat_jump: bool = _hull_heat_sent < 0.0 or absf(_hull_heat_now - _hull_heat_sent) >= HULL_HEAT_STEP \
		or (_hull_heat_now == 0.0 and _hull_heat_sent > 0.0) or (_hull_heat_now >= 1.0 and _hull_heat_sent < 1.0)
	if not heat_jump and over == _hull_over_sent:
		return
	_hull_heat_sent = _hull_heat_now
	_hull_over_sent = over
	hull_heat_writes += 1
	for m: ShaderMaterial in _hull_materials:
		m.set_shader_parameter(&"heat", _hull_heat_now)
		m.set_shader_parameter(&"overdrive", over)

func _die() -> void:
	alive = false
	release_all_thrust()
	stop_loop(&"SFX_ThrusterLoop")
	died.emit()
	if mode == Mode.ROBOT and not _transforming and not _fold_running:
		# Cae con peso: se doblan las rodillas, se desploma y explota al tocar el suelo.
		_death_dir.y = 0.0
		_death_dir = _death_dir.normalized() if _death_dir.length() > 0.1 else global_basis.z
		_death_len = minf(0.95, respawn_delay * 0.45)
		_death_t = 0.0
		FX.metal_sparks(global_position + Vector3.UP * 5.0, -_death_dir, 1.6)
		FX.hit_flash(global_position + Vector3.UP * 5.0, 7.0, Color(1.0, 0.6, 0.25), 0.25)
	else:
		_finish_death()
	await get_tree().create_timer(respawn_delay).timeout
	if not no_respawn:
		_respawn()

## Resistencia: sin vidas, el mecha se queda caído hasta que empiece otra partida.
var no_respawn: bool = false

func revive() -> void:
	no_respawn = false
	_respawn()

func _finish_death() -> void:
	_death_t = -1.0
	FX.explosion(global_position + Vector3.UP * (2.0 if mode == Mode.ROBOT else 4.0), 7.0)
	play_sfx(&"SFX_Explosion", 0.05)
	visual.visible = false
	visual.transform = Transform3D.IDENTITY

func _animate_death(delta: float) -> void:
	if _death_t < 0.0:
		return
	var before: float = _death_t
	_death_t += delta / _death_len
	if _death_t >= 1.0:
		_finish_death()
		return
	_pose.collapse(_death_t, delta)
	# Primero cede (rodillas), después vuelca con aceleración hacia donde lo empujaron.
	var fall: float = pow(clampf((_death_t - 0.22) / 0.78, 0.0, 1.0), 2.4)
	var local: Vector3 = global_basis.inverse() * _death_dir
	var axis: Vector3 = Vector3.UP.cross(local).normalized()
	visual.transform = Transform3D(Basis(axis, fall * 1.35), Vector3.ZERO)
	if int(before * 7.0) != int(_death_t * 7.0):
		FX.metal_sparks(global_position + Vector3.UP * lerpf(5.0, 1.5, fall), -_death_dir, 0.8)

func _respawn() -> void:
	_death_t = -1.0
	visual.transform = Transform3D.IDENTITY
	global_transform = _spawn_transform
	velocity = Vector3.ZERO
	facing_yaw = global_rotation.y
	health = max_health
	energy = max_energy
	loadout.refill()
	invulnerable_time = 2.0
	frontal_invulnerable_deg = 0.0
	damage_taken_multiplier = 1.0
	move_speed_multiplier = 1.0
	complete_transform(Mode.ROBOT)
	_clear_landing()
	visual.visible = true
	alive = true
	reset_physics_interpolation()
	state_machine.transition_to(&"Idle")
	health_changed.emit(health, max_health)
	energy_changed.emit(energy, max_energy)
	respawned.emit()

# =====================================================================
# Armas y espada
# =====================================================================
func notify_fire(heavy: bool) -> void:
	aim_hold_time = 0.9
	_arm_kick = 1.0 if heavy else maxf(_arm_kick, 0.35)
	if heavy:
		camera_rig.fov_kick(-3.0)
		if mode == Mode.ROBOT:
			# El cuerpo entero encaja el retroceso: el torso se va atrás y los pies levantan polvo.
			_pose.flinch(global_basis.z, 0.75 * sqrt(mass))
			if is_on_floor():
				FX.dust(global_position, 0.5 * sqrt(mass))
		play_sfx(&"SFX_Landing", 0.05, -9.0, 0.7)

## E18 · El cuerpo acusa cada tiro propio: el hombro de esa arma se va atrás, el casco se ilumina
## con el fogonazo y la cámara (o la cabina) lo encaja. Solo aspecto: no toca puntería ni daño.
func _on_muzzle_fired(muzzle: Node3D, dir: Vector3, heavy: bool, color: Color, shell: bool) -> void:
	var side: float = 1.0 if to_local(muzzle.global_position).x >= 0.0 else -1.0
	if mode == Mode.ROBOT:
		_pose.recoil(side, heavy)
	_flash_k = 1.0 if heavy else maxf(_flash_k, 0.6)
	_flash_from = muzzle.global_position
	if is_ai or camera_rig.remote_control:
		return
	camera_rig.gun_kick(side, heavy)
	if camera_rig.fp_blend() < 0.5 and camera_rig.camera.current:
		# Desde atrás el propio robot tapa la boca: el resplandor se dibuja por delante de él,
		# en el mismo punto de la pantalla y a escala, como la luz que desborda en una foto.
		var eye: Vector3 = camera_rig.camera.global_position
		var to: Vector3 = muzzle.global_position + dir - eye
		var near: float = minf(6.0 / maxf(to.length(), 6.0), 1.0)
		FX.hit_flash(eye + to * near, (16.0 if heavy else 8.0) * near, color.lerp(Color(1.0, 0.66, 0.30), 0.7) * (0.55 if heavy else 0.45), 0.15 if heavy else 0.06, false)
	if camera_rig.cockpit != null:
		camera_rig.cockpit.on_shot(muzzle.global_position, heavy, color, shell)

## Luz del fogonazo sobre el casco, en el shader: sin luces dinámicas.
func _update_flash(delta: float) -> void:
	if _flash_k <= 0.0:
		return
	for mat: ShaderMaterial in hull_materials():
		mat.set_shader_parameter(&"gun_glow", _flash_k)
		mat.set_shader_parameter(&"gun_from", _flash_from)
	_flash_k = 0.0 if _flash_k < 0.03 else _flash_k * exp(-22.0 * delta)

## La pose de espada la controla MeleeAttack: t = 0..1 del golpe, sweep = dirección.
func set_melee_pose(active: bool, t: float = 0.0, sweep: int = 1, spin: float = 0.0) -> void:
	_melee_active = active
	_melee_t = t
	_melee_sweep = sweep
	_melee_spin = spin

func is_dual_blade() -> bool:
	return chassis != null and chassis.melee != null and chassis.melee.dual_wield

func get_pivot(pivot_name: StringName) -> Node3D:
	return _pivots.get(pivot_name) as Node3D

# =====================================================================
# Aterrizaje y orientación
# =====================================================================
func _clear_landing() -> void:
	drained = false
	landing_lag = 0.0

## E13: caer con reserva devuelve la energía enseguida; caer agotado clava al robot.
func _land_energy() -> void:
	if mode != Mode.ROBOT:
		return
	if not drained:
		_regen_block = minf(_regen_block, clean_landing_regen)
		return
	_landing_total = heavy_landing_time * clampf(sqrt(mass), 0.85, 1.45)
	landing_lag = _landing_total
	velocity.x *= 0.3
	velocity.z *= 0.3
	play_sfx(&"SFX_Landing", 0.04, 0.0, 0.7)
	FX.steam(global_position + Vector3.UP * 1.5, 1.0)

func _detect_landing() -> void:
	var on_floor: bool = is_on_floor()
	var dt: float = get_physics_process_delta_time()
	landing_lag = maxf(landing_lag - dt, 0.0)
	cancel_flash = maxf(cancel_flash - dt, 0.0)
	if mode != Mode.ROBOT:
		_clear_landing()
	elif not on_floor and energy < boost_energy_cost:
		drained = true
	if on_floor and not _was_on_floor and air_time > 0.15:
		_land_energy()
	if on_floor:
		drained = false
	if on_floor and not _was_on_floor and air_time > 0.15:
		var impact: float = maxf(_fall_speed, 0.0)
		landed.emit(impact)
		if impact > 6.0:
			play_sfx(&"SFX_Landing", 0.08, linear_to_db(clampf(impact / 30.0, 0.3, 1.0)))
			GameFeelManager.add_trauma(clampf(impact * landing_trauma_per_speed * sqrt(mass), 0.0, 0.7))
			camera_rig.impulse(Vector3(0.0, -clampf(impact * 0.05, 0.2, 1.4) * sqrt(mass), 0.0))
			FX.dust(global_position, clampf(impact / 25.0, 0.4, 1.6) * sqrt(mass))
			if impact > 14.0:   # aterrizaje duro: chispas de las plantas del pie
				FX.ground_sparks(global_position, Vector3(velocity.x, 0.0, velocity.z), clampf(impact / 30.0, 0.5, 1.4))
			if impact > 12.0 and mode == Mode.ROBOT:
				_slam(impact)
	air_time = 0.0 if on_floor else air_time + get_physics_process_delta_time()
	_was_on_floor = on_floor

func _update_facing(delta: float) -> void:
	if _melee_active and _melee_spin != 0.0:
		rotation.y = facing_yaw + _melee_spin
		return
	if is_ground_vehicle() and not _transforming:
		rotation.y = facing_yaw  # VehicleMode gobierna el rumbo (dirección tipo coche)
		return
	var target_yaw: float = facing_yaw
	var aiming: bool = aim_hold_time > 0.0 or is_instance_valid(camera_rig.lock_target)
	if is_flying_form() or aiming or _melee_active:
		target_yaw = camera_rig.yaw
		if _melee_active and is_instance_valid(camera_rig.lock_target):
			var to: Vector3 = camera_rig.lock_target.global_position - global_position
			target_yaw = atan2(-to.x, -to.z)
	else:
		var h := Vector2(velocity.x, velocity.z)
		if h.length() > 2.0:
			target_yaw = atan2(-velocity.x, -velocity.z)
	# La masa limita la velocidad de giro: los chasis pesados giran con inercia.
	var speed_mult: float = (1.6 if is_flying_form() else 1.0) * (2.0 if _melee_active else 1.0) / sqrt(mass)
	var turn: float = angle_difference(facing_yaw, target_yaw) * (1.0 - exp(-turn_speed * speed_mult * delta))
	var turn_cap: float = turn_rate_max * speed_mult * delta
	facing_yaw = wrapf(facing_yaw + clampf(turn, -turn_cap, turn_cap), -PI, PI)
	rotation.y = facing_yaw

# =====================================================================
# Animación procedural (mismos pivotes en todos los chasis)
# =====================================================================
func _animate(delta: float) -> void:
	_anim_time += delta
	_thrust = lerpf(_thrust, thrust_target(), 1.0 - exp(-14.0 * delta))
	_update_flames(delta)
	_sprint_fx(delta)
	if _thrust > 0.25:
		start_loop(&"SFX_ThrusterLoop", linear_to_db(clampf(_thrust, 0.2, 1.0)), 0.8 + _thrust * 0.5 + 0.3 * afterburn())
	else:
		stop_loop(&"SFX_ThrusterLoop")
	if audio != null:
		audio.update(delta)
	var accel: Vector3 = (velocity - _prev_velocity) / maxf(delta, 0.0001)
	_anim_accel = _anim_accel.lerp(accel, 1.0 - exp(-12.0 * delta))
	var local_accel: Vector3 = global_basis.inverse() * accel
	var target_lean := Vector2(clampf(-local_accel.z / 60.0, -1.0, 1.0), clampf(-local_accel.x / 60.0, -1.0, 1.0))
	_lean = _lean.lerp(target_lean, 1.0 - exp(-8.0 * delta / sqrt(mass)))
	_vert_accel = lerpf(_vert_accel, accel.y, 1.0 - exp(-6.0 * delta))
	_update_air_pose(delta)
	_air_fx(delta)
	_skate_fx(delta)
	if _transforming and not _fold_running:
		_animate_transform()
	if mode != Mode.JET or _transforming or _fold_running:
		_animate_robot(delta)
	if _fold != null and _fold.unified and _fold_g + _fold_target_g > 0.0:
		_animate_guardian(delta)
	if _fold_running:
		_update_fold(delta)
	elif _gerwalk(mode):
		_fold.apply(0.0, 1.0, _melee_active)
	if mode == Mode.JET or _transforming:
		_animate_jet(delta)
	if _heli_rotor != null:
		_animate_rotor(delta)
	guns.update(delta, aim_target(), _fold_running or _transforming)
	if not _scarf_wings.is_empty() and (mode == Mode.JET or _transforming):
		# Las cintas de bufanda del jet ondean más rápido cuanto más rápido vuela.
		var t: float = Time.get_ticks_msec() * 0.001
		var spd: float = clampf(horizontal_speed() / maxf(flight_speed, 1.0), 0.0, 1.0)
		for i: int in _scarf_wings.size():
			var sd: float = -1.0 if i == 0 else 1.0
			# Cintas que ondean tras el jet: latigazo vertical y lateral.
			var ph: float = t * (5.0 + 9.0 * spd) + float(i) * 1.3
			_scarf_wings[i].rotation.z = sd * 0.05 * sin(ph)
			_scarf_wings[i].rotation.x = 0.14 * sin(ph * 1.3)
			_scarf_wings[i].rotation.y = sd * 0.12 * sin(ph * 0.8)

## E7: guardián del GV-3 vivo. Los brazos apuntan, las piernas arrastran la inercia y las
## alas flexan: la de fuera sube en la curva y ambas al frenar o trepar.
func _animate_guardian(delta: float) -> void:
	var kk: float = 1.0 - exp(-7.0 * delta / sqrt(maxf(mass, 0.1)))
	var chest: Vector3 = global_position + Vector3.UP * (chassis.height if chassis != null else 8.0) * 0.5
	var d: Vector3 = (global_basis.orthonormalized().inverse() * (aim_target() - chest)).normalized()
	var yaw: float = clampf(atan2(-d.x, -d.z), -0.8, 0.8) if d.z < 0.2 else 0.0
	_fold.aim = _fold.aim.lerp(Vector2(clampf(asin(clampf(d.y, -1.0, 1.0)), -0.6, 0.6), yaw), 1.0 - exp(-14.0 * delta))
	var lv: Vector3 = global_basis.inverse() * velocity
	var ref: float = maxf(flight_speed * 0.6, 1.0)
	var sway := Vector2(clampf(-lv.z / ref, -0.5, 1.0) * 0.4 + _lean.x * 0.22, clampf(-lv.x / ref, -1.0, 1.0) * 0.22 - _lean.y * 0.1)
	_fold.leg_sway = _fold.leg_sway.lerp(sway, kk)
	var turn: float = clampf(_lean.y + lv.x / ref, -1.0, 1.0) * 0.16
	var lift: float = clampf(_vert_accel / 40.0, -1.0, 1.0) * 0.2 + sin(_anim_time * 2.2) * 0.02
	_fold.wing_flex = _fold.wing_flex.lerp(Vector2(lift - turn, lift + turn), kk)

## Forma helicóptero (guardián del M-9): rotor desplegado que acelera al despegar.
func _animate_rotor(delta: float) -> void:
	var heli: bool = mode == Mode.GUARDIAN or (_transforming and _transform_to == Mode.GUARDIAN)
	if _fold_running and _fold_guardian(Mode.GUARDIAN):
		heli = heli or _fold_g > TransformFold.HELI_ON   # al volver a robot el rotor se ve hasta recogerse
	_heli_rotor.visible = heli
	if _rotor_folded != null and not _fold_running:
		_rotor_folded.visible = not heli
	var target: float = (24.0 + 10.0 * _thrust) if heli else 0.0
	_rotor_spin = move_toward(_rotor_spin, target, delta * (30.0 if heli else 40.0))
	_heli_rotor.rotate_y(_rotor_spin * delta)
	if heli_form != null and mode == Mode.GUARDIAN and not _transforming:
		# Cabeceo hacia delante al avanzar y alabeo al girar (lectura de helicóptero).
		# Con inercia: el cabeceo sigue a la velocidad real y a la aceleración.
		var mv: Vector2 = get_move_input()
		var lv: Vector3 = global_basis.inverse() * velocity
		var fwd: float = clampf(-lv.z / maxf(flight_speed * 0.55, 1.0), -1.0, 1.0)
		var kk: float = 1.0 - exp(-4.0 * delta / sqrt(mass))
		heli_form.rotation.x = lerpf(heli_form.rotation.x, -0.22 * fwd - 0.08 * _lean.x, kk)
		heli_form.rotation.z = lerpf(heli_form.rotation.z, -0.25 * mv.x - 0.1 * _lean.y, kk)
	if _tail_rotor != null:
		_tail_rotor.rotate_x(_rotor_spin * 1.6 * delta)

func is_rotor_deployed() -> bool:
	return _heli_rotor != null and _heli_rotor.is_visible_in_tree()

## true si está en forma helicóptero (M-9): sin espadas, armas del helicóptero.
func is_heli_form() -> bool:
	return mode == Mode.GUARDIAN and heli_form != null

## Nodo de modelo de cada forma (el guardián sin modelo propio es el robot).
func _form_node(m: Mode) -> Node3D:
	match m:
		Mode.JET:
			return jet_form
		Mode.GUARDIAN:
			return heli_form if heli_form != null else robot_form
	return robot_form

func _animate_transform() -> void:
	var from: Node3D = _form_node(mode)
	var to: Node3D = _form_node(_transform_to)
	if from == null or to == null or from == to:
		return  # robot ↔ guardián sin modelo propio: solo cambia la pose
	var t: float = _transform_blend
	from.visible = t < 0.98
	to.visible = t > 0.02
	from.scale = Vector3.ONE * lerpf(1.0, 0.45, t)
	to.scale = Vector3.ONE * lerpf(0.45, 1.0, t)
	visual.rotation.z = TAU * ease(t, -2.2) * (1.0 if _transform_to != Mode.ROBOT else -1.0)

func _animate_robot(delta: float) -> void:
	# Guardián sin modelo propio: piernas recogidas como tren de aterrizaje.
	var guardian: bool = mode == Mode.GUARDIAN or (_transforming and _transform_to == Mode.GUARDIAN)
	if _fold_running or _gerwalk(mode):
		_pose.neutral()   # el plegado manda en las piernas; el corte de espada sigue libre
	var tuck: float = deg_to_rad(62.0 if guardian else 18.0)
	# Postura de cuerpo entero según el golpe (MeleePoses).
	var melee: Dictionary = MeleePoses.sample(_melee_sweep, _melee_t) if _melee_active else {"active": false}
	_pose.update(delta, tuck, melee)

# --- Lecturas para MechaPose ---
func anim_accel() -> Vector3:
	return _anim_accel

func arm_kick() -> float:
	return _arm_kick

func stagger_pose() -> float:
	return _stagger_pose

func air_roll() -> float:
	return _air_pose.y

func pose_footstep(left: bool) -> void:
	_on_footstep(left)

func pose() -> MechaPose:
	return _pose

## Punto al que apuntan brazos y artillería. Nunca demasiado cerca: con el cursor pegado al
## mecha los brazos se cruzarían.
func aim_target() -> Vector3:
	var chest: Vector3 = global_position + Vector3.UP * (chassis.height if chassis != null else 8.0) * 0.7
	var ws := get_node_or_null("WeaponSystem") as WeaponSystem
	if ws != null and not net_puppet:
		# Donde va a ir el disparo (con la asistencia), no solo donde está la mira: así el arma ya
		# apunta ahí cuando dispara. A quemarropa se aleja el punto para no cruzar los brazos.
		var to: Vector3 = ws.fire_point() - chest
		if to.length() > 7.0:
			return chest + to
		if to.length() > 1.5 and to.normalized().dot(Basis.from_euler(Vector3(camera_rig.pitch, camera_rig.yaw, 0.0)) * Vector3.FORWARD) > 0.3:
			return chest + to.normalized() * 7.0
	return chest + Basis.from_euler(Vector3(camera_rig.pitch, camera_rig.yaw, 0.0)) * Vector3.FORWARD * 120.0

func _animate_jet(delta: float) -> void:
	var frame := _pivots.get(&"Airframe") as Node3D
	if frame == null:
		return
	# Giro real (rad/s) suavizado: la inclinación responde a la curva, no solo al stick.
	var dyaw: float = angle_difference(_prev_facing_yaw, facing_yaw)
	_prev_facing_yaw = facing_yaw
	_yaw_rate = lerpf(_yaw_rate, dyaw / maxf(delta, 0.0001), 1.0 - exp(-10.0 * delta))
	var boosting: bool = state_machine.current_name() == &"QuickBoost"
	var ab := get_node_or_null("VehicleAbility") as VehicleAbility
	var ramming: bool = ab != null and ab.is_ram_dashing()
	if vehicle_flies():
		var v: Vector2 = get_move_input()
		var turn_k: float = clampf(-_yaw_rate * vehicle_turn_bank, -1.0, 1.0)
		var bank_target: float = (-v.x * 0.6 + turn_k) * deg_to_rad(flight_bank_deg) * (1.35 if boosting else 1.0)
		if boosting:
			# Boost lateral: el caza se tumba hacia el lado del impulso.
			var lat_v: float = (global_basis.inverse() * velocity).x
			bank_target -= clampf(lat_v / maxf(flight_speed * 0.6, 1.0), -1.0, 1.0) * deg_to_rad(25.0)
		bank_target = clampf(bank_target, -deg_to_rad(70.0), deg_to_rad(70.0))
		_bank = lerpf(_bank, bank_target, 1.0 - exp(-(9.0 if boosting else 5.0) * delta))
		var vert: float = clampf(velocity.y / flight_vertical_speed, -1.0, 1.0)
		var hover: float = sin(_anim_time * 2.2) * 0.15 * (0.3 if boosting else 1.0)
		# En el boost/embestida el morro baja (sensación de picado y velocidad).
		var nose: float = deg_to_rad(-9.0 if ramming else (-5.0 if boosting else 0.0))
		# Morro: sigue a la velocidad vertical y adelanta la aceleración vertical (inercia).
		var vacc: float = clampf(_vert_accel / 40.0, -1.0, 1.0) * 0.35
		# A velocidad de crucero el morro sigue la trayectoria real (trepar y picar se leen).
		var hs: float = horizontal_speed()
		var path: float = atan2(velocity.y, maxf(hs, 1.0)) * 0.85 * smoothstep(18.0, 40.0, hs)
		var pitch_now: float = lerpf((vert + vacc) * deg_to_rad(flight_pitch_deg), path, smoothstep(18.0, 40.0, hs))
		frame.rotation = Vector3(pitch_now + _lean.x * 0.15 + nose, 0.0, _bank)
		frame.position.y = _airframe_base_y + hover
		_vehicle_trails(boosting, ramming)
		return
	# Vehículo de tierra: inclinación en curvas (la moto se tumba), cabeceo al
	# acelerar/frenar, ruedas u orugas que giran con la velocidad.
	var local_v: Vector3 = global_basis.inverse() * velocity
	var lean_mult: float = 2.2 if chassis.vehicle == ChassisData.Vehicle.BIKE else 0.5
	var lat: float = clampf(local_v.x / maxf(vehicle_speed * 0.5, 1.0), -1.0, 1.0)
	# Tierra: se tumba hacia el interior de la curva (giro real × velocidad) y por derrape.
	var speed_k: float = clampf(horizontal_speed() / maxf(vehicle_speed, 1.0), 0.0, 1.2)
	# La moto se tumba hacia dentro; un camión o un tanque cargan el peso hacia FUERA.
	var inward: float = 1.0 if chassis.vehicle == ChassisData.Vehicle.BIKE else -1.0
	var turn_lean: float = inward * clampf(-_yaw_rate * vehicle_turn_bank * speed_k, -1.0, 1.0) * deg_to_rad(9.0) * lean_mult * 1.5
	_bank = lerpf(_bank, lat * deg_to_rad(9.0) * lean_mult + turn_lean, 1.0 - exp(-6.0 * delta))
	_update_suspension(delta, local_v)
	# Apoyo real: la carrocería copia la pendiente que pisa (rampas, bordillos).
	var tilt := Vector2.ZERO
	if is_on_floor():
		var fl: Vector3 = global_basis.orthonormalized().inverse() * get_floor_normal()
		tilt = Vector2(clampf(atan2(fl.z, fl.y), -0.6, 0.6), clampf(-atan2(fl.x, fl.y), -0.6, 0.6))
	_ground_tilt = _ground_tilt.lerp(tilt, 1.0 - exp(-9.0 * delta / sqrt(maxf(mass, 0.1))))
	frame.rotation = Vector3(-_lean.x * 0.06 + (deg_to_rad(-4.0) if boosting else 0.0) + _susp_pitch + _ground_tilt.x, 0.0, _bank + _ground_tilt.y)
	_vehicle_trails(boosting, ramming)
	var rumble: float = sin(_anim_time * 18.0) * 0.03 if horizontal_speed() > 2.0 else 0.0
	frame.position.y = _airframe_base_y + rumble + _susp_y
	_wheel_spin += -local_v.z / 0.9 * delta
	for w: Node3D in _wheels:
		var steer: float = vehicle_steer if _front_wheels.has(w) else 0.0
		w.rotation = Vector3(_wheel_spin, steer, 0.0)
		# Las ruedas se quedan en el suelo mientras la carrocería sube y baja.
		if _wheel_rest.has(w):
			w.position.y = (_wheel_rest[w] as Vector3).y - _susp_y * 0.85

## Ruedas delanteras (las que giran con la dirección) y distancia entre ejes.
func _bind_wheels() -> void:
	_wheel_rest.clear()
	_front_wheels.clear()
	vehicle_steer = 0.0
	_susp_y = 0.0
	_susp_v = 0.0
	_susp_pitch = 0.0
	_susp_pitch_v = 0.0
	if _wheels.is_empty():
		wheelbase = maxf((chassis.radius if chassis != null else 2.5) * 1.8, 3.0)
		return
	var zmin: float = INF
	var zmax: float = -INF
	for w: Node3D in _wheels:
		_wheel_rest[w] = w.position
		zmin = minf(zmin, w.position.z)
		zmax = maxf(zmax, w.position.z)
	wheelbase = maxf(zmax - zmin, 2.5)
	var mid: float = (zmin + zmax) * 0.5
	# Orugas (muchas ruedas en línea): no hay dirección visible; el resto, eje delantero.
	var tracked: bool = chassis != null and chassis.vehicle == ChassisData.Vehicle.LAND_SHIP
	for w: Node3D in _wheels:
		if not tracked and w.position.z < mid - 0.3:
			_front_wheels.append(w)

## Suspensión: muelle con amortiguación en altura y cabeceo de la carrocería.
## Acelerar levanta el morro, frenar lo hunde, aterrizar comprime y rebota.
func _update_suspension(delta: float, _local_v: Vector3) -> void:
	var on_floor: bool = is_on_floor()
	if on_floor and not _susp_on_floor:
		_susp_v -= clampf(_fall_speed, 0.0, 30.0) * 0.12  # golpe de aterrizaje
	_susp_on_floor = on_floor
	var long_acc: float = clampf(-(global_basis.inverse() * (velocity - _prev_velocity)).z / maxf(delta, 0.0001), -60.0, 60.0)
	var k: float = suspension_stiffness / sqrt(maxf(mass, 0.1))
	var c: float = suspension_damping
	# Altura: vuelve al reposo (0).
	_susp_v += (-k * _susp_y - c * _susp_v) * delta
	_susp_y = clampf(_susp_y + _susp_v * delta, -0.45, 0.3)
	# Cabeceo: objetivo por transferencia de peso (acelera = morro arriba).
	var pitch_target: float = clampf(long_acc / 60.0, -1.0, 1.0) * deg_to_rad(7.5)
	_susp_pitch_v += (k * (pitch_target - _susp_pitch) - c * _susp_pitch_v) * delta
	_susp_pitch = clampf(_susp_pitch + _susp_pitch_v * delta, -0.2, 0.2)

## Estelas del vehículo (pool de cintas de FX, sin luces):
##  · Aire: cinta por tobera, más ancha y caliente en boost/embestida; a baja altura
##    añade un rastro tumbado en el suelo bajo el caza.
##  · Tierra: dos rastros tumbados tras las ruedas/orugas.
## Bajo trail_speed_ratio de la punta no se alimentan (se desvanecen solas).
func _vehicle_trails(boosting: bool, ramming: bool) -> void:
	var top: float = flight_speed if vehicle_flies() else vehicle_speed
	var s: float = velocity.length() / maxf(top, 1.0)
	if s < trail_speed_ratio and not boosting and not ramming:
		return
	var hot: Color = chassis.color_flame if chassis != null else Color(1.0, 0.6, 0.3)
	var glow: Color = chassis.color_glow if chassis != null else Color(0.5, 0.9, 1.0)
	var wk: float = (1.5 if ramming else (1.25 if boosting else 1.0)) * (0.8 + 0.4 * _thrust)
	if vehicle_flies():
		var i: int = 0
		for mk: Node3D in _trail_markers:
			if is_instance_valid(mk):
				# Tope de opacidad: con la cámara detrás la cinta pasa cerca del objetivo.
				var col: Color = Color(1.0, 0.92, 0.8, 0.55) if ramming else Color(hot, 0.45)
				FX.ribbon_feed(self, i, mk.global_position, (0.22 + 0.3 * clampf(s, 0.0, 1.5)) * wk, col, false)
			i += 1
		if global_position.y < 9.0:
			FX.ribbon_feed(self, 4, Vector3(global_position.x, 0.12, global_position.z), (0.9 + 0.6 * s) * wk, Color(glow, 0.28), true)
		return
	var r: float = chassis.radius if chassis != null else 3.0
	for k: int in 2:
		var side: float = -1.0 if k == 0 else 1.0
		var p: Vector3 = global_transform * Vector3(side * r * 0.55, 0.0, r * 0.9)
		p.y = global_position.y + 0.12
		FX.ribbon_feed(self, 5 + k, p, (0.35 + 0.25 * s) * wk, Color(glow if not ramming else hot, 0.4 if not ramming else 0.75), true)

## Inclinación actual del vehículo en grados (pruebas y depuración).
func vehicle_bank_deg() -> float:
	return rad_to_deg(_bank)

## Postura aérea del robot (y guardián sin modelo propio): cabecea al avanzar/subir y
## se alabea en giros y boost lateral. Gira el RobotForm alrededor de su centro de
## masa (no de los pies) y vuelve a 0 al aterrizar. Sin nodos ni mallas nuevas.
func _update_air_pose(delta: float) -> void:
	if robot_form == null:
		return
	var target := Vector2.ZERO
	var in_air: bool = not is_on_floor() and mode != Mode.JET and not _transforming
	if in_air:
		var lv: Vector3 = global_basis.inverse() * velocity
		var ref: float = maxf(walk_speed * 1.6, 1.0)
		var fwd: float = clampf(-lv.z / ref, -1.0, 1.0)
		var lat: float = clampf(lv.x / ref, -1.0, 1.0)
		var vert: float = clampf(velocity.y / maxf(hover_rise_speed * 2.0, 1.0), -1.0, 1.0)
		# Avanza → inclina el pecho; sube → la espalda (propulsores) empuja y cabecea atrás.
		target.x = -fwd * deg_to_rad(air_pose_pitch_deg) + vert * deg_to_rad(air_pose_pitch_deg) * 0.25 - _lean.x * 0.12
		target.y = -lat * deg_to_rad(air_pose_roll_deg) - _lean.y * 0.12
		if _melee_active:
			target *= 0.4
	_air_pose = _air_pose.lerp(target, 1.0 - exp(-6.0 * delta / sqrt(maxf(mass, 0.1))))
	if _air_pose.length_squared() < 1e-8 and target == Vector2.ZERO:
		_air_pose = Vector2.ZERO
	var rot := Vector3(_air_pose.x, 0.0, _air_pose.y)
	var piv := Vector3(0.0, (chassis.height if chassis != null else 8.0) * 0.5, 0.0)
	robot_form.rotation = rot
	robot_form.position = _robot_form_base + piv - Basis.from_euler(rot) * piv

## Estelas de propulsor del robot en el aire y polvo del vuelo rasante. Reutiliza
## el pool de cintas (2 ranuras) y los emisores de FX; sin luces ni asignaciones.
## Tras volver de vehículo a robot, las estelas aéreas del robot esperan este tiempo.
const AIR_TRAIL_HOLD_AFTER_TRANSFORM: float = 1.0
var _air_trail_hold: float = 0.0

func _air_fx(delta: float) -> void:
	_air_fx_t = maxf(_air_fx_t - delta, 0.0)
	_air_trail_hold = maxf(_air_trail_hold - delta, 0.0)
	var on_floor: bool = is_on_floor()
	var boosting: bool = state_machine.current_name() == &"QuickBoost"
	if not on_floor and mode != Mode.JET and not _transforming and _air_trail_hold <= 0.0:
		var s: float = velocity.length() / maxf(walk_speed * 1.6, 1.0)
		if boosting and _thrust > 0.3:   # E19: la estela es del dash, no de cada salto
			var hot: Color = chassis.color_flame if chassis != null else Color(1.0, 0.6, 0.3)
			var n: int = mini(_flames_robot.size(), 2)
			for i: int in n:
				var f: Node3D = _flames_robot[i]
				if is_instance_valid(f) and f.is_visible_in_tree():
					FX.ribbon_feed(self, RIBBON_SLOT_AIR + i, f.global_position,
						(0.14 + 0.22 * clampf(s, 0.0, 1.6)) * (1.3 if boosting else 1.0), Color(hot, 0.25 + 0.2 * _thrust), false)
	# Vuelo rasante y rápido: polvo bajo el mecha (ritmo limitado, pool de emisores).
	if not on_floor and global_position.y < low_flight_dust_height and _air_fx_t <= 0.0:
		var top: float = flight_speed if is_flying_form() else walk_speed * 1.6
		var sp: float = horizontal_speed() / maxf(top, 1.0)
		if sp > 0.55 and _thrust > 0.3:
			var h01: float = 1.0 - clampf(global_position.y / low_flight_dust_height, 0.0, 1.0)
			FX.dust(Vector3(global_position.x, 0.0, global_position.z), clampf(0.3 + 0.6 * sp * h01, 0.25, 1.0))
			low_flight_dust_count += 1
			_air_fx_t = 0.14

## Chorros de las piernas: cuelgan de la tobera de cada pantorrilla (ChassisBuilder.LEG_JETS).
func _bind_foot_jets() -> void:
	_foot_jets.clear()
	for f: Node in visual.find_children("HeelJet", "Node3D", true, false):
		_foot_jets.append(f as Node3D)

## Deslizando: llamas de talón, polvo, estela en el suelo y chispas al derrapar o frenar.
## Reutiliza los pools; la escuadra aliada no gasta cintas y levanta menos polvo.
func _skate_fx(delta: float) -> void:
	var on: bool = is_skating()
	var speed: float = horizontal_speed()
	var s: float = clampf(speed / maxf(walk_speed * TOUCH_SPRINT_MULT, 1.0), 0.0, 1.3)
	if not on or speed < 4.0:
		return
	var ally: bool = is_in_group(&"allies")
	if not ally and is_afterburning():   # E19: deslizar normal solo levanta polvo
		var hot: Color = chassis.color_flame if chassis != null else Color(1.0, 0.6, 0.3)
		for i: int in 2:
			var f := _foot_fx.get(i == 0) as Node3D
			if f != null:
				var p: Vector3 = f.global_position
				p.y = global_position.y + 0.12
				FX.ribbon_feed(self, RIBBON_SLOT_SKATE + i, p, 0.3 + 0.35 * s, Color(hot, 0.16 + 0.24 * s), true)
	_skate_fx_t -= delta
	if _skate_fx_t > 0.0:
		return
	_skate_fx_t = 0.4 if ally else 0.15
	_skate_foot = not _skate_foot
	var foot := _foot_fx.get(_skate_foot) as Node3D
	var at: Vector3 = foot.global_position if foot != null else global_position
	at.y = global_position.y
	FX.dust(at, 0.3 + 0.35 * s)
	# Derrape: la aceleración va de lado o en contra del avance.
	var dir: Vector3 = Vector3(velocity.x, 0.0, velocity.z) / speed
	var acc := Vector3(_anim_accel.x, 0.0, _anim_accel.z)
	var along: float = acc.dot(dir)
	if along < -14.0 or (acc - dir * along).length() > 20.0:
		FX.ground_sparks(at, dir, 0.4 + 0.4 * s)

## E19: empuje que se VE. En tierra el robot camina y se desliza sin llama: solo dash, BOOST,
## Full Burst, salto y vuelo encienden los propulsores (el sonido y la física usan _thrust).
func visible_thrust() -> float:
	if mode != Mode.ROBOT or not is_on_floor() or is_afterburning() or state_machine.current_name() == &"FullBurst":
		return _thrust
	return 0.0

func _update_flames(delta: float) -> void:
	_seen_thrust = lerpf(_seen_thrust, visible_thrust(), 1.0 - exp(-16.0 * delta))
	_jets.update(delta)
	var want: Vector3 = _jets.exhaust_dir()
	var prone: bool = _fold != null and not _fold.unified and (_fold_running or _gerwalk(mode)) and _fold.rig.rotation.x < -0.5
	for f: Node3D in _flames_robot:
		_jets.drive(f, 0.0 if prone and _flames_back.has(f) else _seen_thrust, want)
	# Piernas: solo a plena potencia (dash o BOOST) y en el guardián del GV-3.
	var legs: bool = not prone and mode != Mode.JET and not is_heli_form() and (is_afterburning() or (mode == Mode.GUARDIAN and not is_on_floor()))
	for j: Node3D in _foot_jets:
		_jets.drive(j, _seen_thrust * 0.8 if legs and _seen_thrust > 0.2 else 0.0, want, 0.35)
	var jet_level: float = (maxf(_thrust, 0.25) if vehicle_flies() else _thrust) if mode == Mode.JET else 0.0
	for f: Node3D in _flames_jet:
		# Vehículo y caza: escape fijo, siempre por el eje de la tobera.
		_jets.drive(f, jet_level, (f.get_parent() as Node3D).global_basis.z.normalized())

## Chorros del robot (mochila) y del vehículo.
func flame_nodes() -> Array[Node3D]:
	return _flames_robot + _flames_jet

## Postcombustión 0..1 (Shift, BOOST mantenido o dash): cámara, viento y sonido la siguen.
func afterburn() -> float:
	return _jets.burn if _jets != null else 0.0

## ¿Propulsores a tope? En títeres de red se deduce de la velocidad.
func is_afterburning() -> bool:
	if not alive or _transforming:
		return false
	if state_machine.current_name() == &"QuickBoost":
		return true
	var top: float = walk_speed
	if mode == Mode.JET:
		top = flight_speed if vehicle_flies() else vehicle_speed
	elif is_flying_form():
		top = flight_speed * 0.55
	if net_puppet and horizontal_speed() > top * 1.12:
		return true
	return sprint_factor() > 1.0 and get_move_input().length() > 0.1 and horizontal_speed() > top * 0.25 and not vehicle_reversing

func exhaust_dir() -> Vector3:
	return _jets.exhaust_dir()

## Punto medio de las toberas encendidas (o de la espalda): de ahí sale la ráfaga del dash.
func thruster_origin() -> Vector3:
	var sum := Vector3.ZERO
	var n: int = 0
	for f: Node3D in (_flames_jet if mode == Mode.JET else _flames_robot):
		if is_instance_valid(f) and f.is_inside_tree():
			sum += f.global_position
			n += 1
	return sum / float(n) if n > 0 else global_position + Vector3.UP * (chassis.height if chassis != null else 8.0) * 0.55

## Encendido de la postcombustión y polvo de las ruedas en vehículo y vuelo (el robot: skate_ignite).
func _sprint_fx(delta: float) -> void:
	var on: bool = mode != Mode.ROBOT and is_afterburning() and state_machine.current_name() != &"QuickBoost"
	if on and not _burning:
		var now: int = Time.get_ticks_msec()
		if now - _skate_ms > 500:
			_skate_ms = now
			play_sfx(&"SFX_QuickBoost", 0.08, -8.0, 0.8)
			camera_rig.fov_kick(3.0)
	_burning = on
	_wheel_dust_t = maxf(_wheel_dust_t - delta, 0.0)
	if on and is_ground_vehicle() and is_on_floor() and _wheel_dust_t <= 0.0 and horizontal_speed() > vehicle_speed * 0.4:
		_wheel_dust_t = 0.4 if is_in_group(&"allies") else 0.13
		_wheel_dust_side = -_wheel_dust_side
		var r: float = chassis.radius if chassis != null else 3.0
		FX.dust(global_transform * Vector3(_wheel_dust_side * r * 0.55, 0.0, r * 0.9), 0.45 + 0.2 * sqrt(mass))

const STOMP_DAMAGE: float = 34.0
const SLAM_DAMAGE: float = 5.0
## Altura máxima (m) de lo que un pie puede aplastar.
const CRUSH_HEIGHT: float = 5.2

## Un robot no se queda de pie sobre un zombi ni sale despedido al pisarlo: en el aire atraviesa
## a los enemigos, llega al suelo y los aparta; vuelve a chocar con ellos cuando ya no se solapan.
var _air_pass: bool = false
var _air_pass_t: float = 0.0
func _update_air_pass() -> void:
	if mode == Mode.ROBOT and not is_on_floor():
		if not _air_pass and collision_mask & CollisionLayers.ENEMIES:
			_air_pass = true
			collision_mask &= ~CollisionLayers.ENEMIES
		_air_pass_t = 0.0
		return
	if not _air_pass:
		return
	_air_pass_t += get_physics_process_delta_time()
	var r: float = (chassis.radius if chassis != null else 2.0) + 0.3
	var busy: bool = false
	if mode == Mode.ROBOT and _air_pass_t < 1.0:
		for e: Node3D in EnemyRegistry.near(get_tree(), global_position, r + 3.0):
			var z := e as Zombie
			if z == null or not z.is_targetable():
				continue
			var to: Vector3 = z.global_position - global_position
			if absf(to.y) > 6.0:
				continue
			to.y = 0.0
			var gap: float = r + z.body_radius() - to.length()
			if gap > 0.0:
				if to.length() < 0.1:
					to = -global_basis.z
				z.move_and_collide(to.normalized() * minf(gap, 16.0 * get_physics_process_delta_time()))
				busy = true
	if busy:
		return
	_air_pass = false
	collision_mask |= CollisionLayers.ENEMIES

## Aterrizaje a plomo: agrieta el suelo y aplasta lo que haya debajo.
func _slam(impact: float) -> void:
	var r: float = (chassis.radius if chassis != null else 2.0) + 2.2 + 1.2 * mass
	if not is_in_group(&"allies"):
		FX.ground_crack(global_position, r * 0.95)
	FX.shockwave(global_position + Vector3.UP * 0.3, r, Color(0.9, 0.7, 0.45))
	_crush(global_position, r, impact * SLAM_DAMAGE * sqrt(mass))

## Daña y derriba a los enemigos chicos alrededor de un punto del suelo. Devuelve cuántos.
func _crush(at: Vector3, r: float, dmg: float) -> int:
	var n: int = 0
	for e: Node3D in EnemyRegistry.near(get_tree(), at, r + 1.0).duplicate():
		var z := e as Zombie
		if z == null or not z.is_targetable() or z.data.height > CRUSH_HEIGHT:
			continue
		var to: Vector3 = z.global_position - at
		if absf(to.y) > 3.0 or Vector2(to.x, to.z).length() > r:
			continue
		to.y = 0.0
		z.take_damage(dmg, z.global_position + Vector3.UP * 0.6, to.normalized() * 7.0, true, at, 1.6)
		n += 1
	return n

func _on_footstep(left: bool) -> void:
	play_sfx(&"SFX_Footstep", 0.08, 0.0, 1.0 / sqrt(mass))
	GameFeelManager.add_trauma(footstep_trauma * sqrt(mass))
	camera_rig.footstep(left, mass)
	if mass >= 1.15:   # los pesados suman un golpe grave bajo la pisada
		play_sfx(&"SFX_Landing", 0.06, -13.0 + 3.0 * mass, 0.75)
	var foot := _foot_fx.get(left) as Node3D
	if foot != null and is_instance_valid(foot):
		FX.dust(foot.global_position, 0.45 * sqrt(mass))
		if mass >= 1.15 and not is_in_group(&"allies"):
			FX.ground_crack(foot.global_position, 0.9 + 0.6 * mass)
		_crush(foot.global_position, 1.3 + 0.7 * mass, STOMP_DAMAGE * mass)

# =====================================================================
# Audio (MechaAudio: variantes, bucles y límite de voces; sin archivo = silencio sin error)
# =====================================================================
func play_sfx(player_name: StringName, pitch_variation: float = 0.05, volume_db: float = 0.0, base_pitch: float = 1.0) -> void:
	if audio != null:
		audio.play(player_name, pitch_variation, volume_db, base_pitch)

func start_loop(player_name: StringName, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if audio != null:
		audio.set_loop(player_name, volume_db, pitch)
	_loops[player_name] = true

func stop_loop(player_name: StringName) -> void:
	if not _loops.get(player_name, false):
		return
	_loops[player_name] = false
	if audio != null:
		audio.release_loop(player_name)

func is_loop_playing(player_name: StringName) -> bool:
	return _loops.get(player_name, false)

## Giro del rotor (rad/s) y de la cadera: los sigue el sonido.
func rotor_speed() -> float:
	return _rotor_spin if _heli_rotor != null else 0.0

func hip_turn() -> float:
	return _pose.hip_yaw
