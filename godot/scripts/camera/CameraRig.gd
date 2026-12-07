class_name CameraRig
extends Node3D
## Cámara en tercera persona: CameraRig (yaw) → Pitch → SpringArm3D → Camera3D.
## · Seguimiento suave con física interpolada (fluida a cualquier tasa de refresco).
## · Distancia y FOV dinámicos según la velocidad del GV-3.
## · Shake por trauma (ruido simplex) en tiempo real, también durante el hit-stop.
## · Asistencia suave hacia el blanco fijado.

@export var target_path: NodePath = ^"../Visual/Anchors/CameraTarget"

@export_group("Control")
@export_range(0.0005, 0.01, 0.0001) var mouse_sensitivity: float = 0.0024
@export var joystick_sensitivity: float = 3.0   # rad/s con el stick al máximo
@export var invert_y: bool = false
@export_range(-89.0, 0.0) var pitch_min_deg: float = -60.0
@export_range(0.0, 89.0) var pitch_max_deg: float = 45.0
@export var start_pitch_deg: float = -12.0

@export_group("Seguimiento")
@export var follow_sharpness: float = 16.0
@export var max_follow_lag: float = 5.0          # metros máximos de retraso en un boost
@export var shoulder_offset: float = 2.4

@export_group("Velocidad")
@export var base_spring_length: float = 16.0
@export var speed_spring_bonus: float = 7.0
@export var base_fov: float = 70.0
@export var speed_fov_bonus: float = 14.0
@export var speed_for_max_effect: float = 60.0
@export var dynamic_sharpness: float = 4.0

@export_group("Trauma / shake")
@export var trauma_decay: float = 1.5
@export var max_shake_angle_deg: float = 3.5
@export var max_shake_offset: float = 0.7
@export var shake_frequency: float = 24.0
## Alcance de los impactos con atenuación (explosiones lejanas sacuden menos).
@export var trauma_falloff_distance: float = 140.0

@export_group("Fijación")
@export var lock_assist_speed: float = 3.5

var yaw: float = 0.0
var pitch: float = 0.0
var trauma: float = 0.0
var lock_target: Node3D = null

@onready var pitch_node: Node3D = $Pitch
@onready var spring: SpringArm3D = $Pitch/SpringArm3D
@onready var camera: Camera3D = $Pitch/SpringArm3D/Camera3D

var _body: CharacterBody3D
var _target: Node3D
var _noise: FastNoiseLite = FastNoiseLite.new()
var _noise_t: float = 0.0
var _fov_kick: float = 0.0
var _last_impulse_ms: int = 0
var _base_mouse_sens: float = 0.0024
var _base_pad_sens: float = 3.0
## Resorte de impulsos (pisadas, aterrizajes): desplaza la cámara y vuelve.
@export var impulse_stiffness: float = 140.0
@export var impulse_damping: float = 16.0
var _imp_pos: Vector3 = Vector3.ZERO
var _imp_vel: Vector3 = Vector3.ZERO
var _dynamic_fov: float = 70.0

func _ready() -> void:
	_body = get_parent() as CharacterBody3D
	_target = get_node_or_null(target_path) as Node3D
	if _target == null:
		_target = _body
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	global_position = _target.global_position
	yaw = _body.global_rotation.y
	pitch = deg_to_rad(start_pitch_deg)
	spring.position.x = shoulder_offset
	spring.spring_length = base_spring_length
	spring.add_excluded_object(_body.get_rid())
	camera.fov = base_fov
	_dynamic_fov = base_fov
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_noise.frequency = 1.0
	_noise.seed = randi()
	GameFeelManager.trauma_requested.connect(_on_trauma_requested)
	if _body.has_signal(&"chassis_changed"):
		_body.connect(&"chassis_changed", func(_d: Resource) -> void: retarget())
	_base_mouse_sens = mouse_sensitivity
	_base_pad_sens = joystick_sensitivity
	Settings.changed.connect(_apply_settings)
	_apply_settings()
	_capture_mouse(true)

## Sensibilidad e inversión desde el menú de pausa (multiplicadores sobre la base).
func _apply_settings() -> void:
	mouse_sensitivity = _base_mouse_sens * Settings.mouse_sensitivity
	joystick_sensitivity = _base_pad_sens * Settings.pad_sensitivity
	invert_y = Settings.invert_y

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		yaw -= motion.relative.x * mouse_sensitivity
		pitch -= motion.relative.y * mouse_sensitivity * (-1.0 if invert_y else 1.0)
		pitch = clampf(pitch, deg_to_rad(pitch_min_deg), deg_to_rad(pitch_max_deg))
	elif event.is_action_pressed(InputSetup.TOGGLE_MOUSE):
		_capture_mouse(Input.mouse_mode != Input.MOUSE_MODE_CAPTURED)
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED \
			and not get_tree().paused:
		_capture_mouse(true)

func _process(delta: float) -> void:
	# delta ya viene escalado por Engine.time_scale; el shake usa tiempo real.
	var real_dt: float = delta / maxf(Engine.time_scale, 0.001)
	real_dt = minf(real_dt, 0.1)

	# Stick derecho
	var look: Vector2 = Input.get_vector(InputSetup.LOOK_LEFT, InputSetup.LOOK_RIGHT, InputSetup.LOOK_UP, InputSetup.LOOK_DOWN)
	if look != Vector2.ZERO:
		yaw -= look.x * joystick_sensitivity * real_dt
		pitch -= look.y * joystick_sensitivity * real_dt * (-1.0 if invert_y else 1.0)

	# Asistencia hacia el blanco fijado (suave, el jugador sigue mandando)
	if is_instance_valid(lock_target):
		var to_target: Vector3 = lock_target.global_position - camera.global_position
		if to_target.length() > 1.0:
			var desired_yaw: float = atan2(-to_target.x, -to_target.z)
			var desired_pitch: float = atan2(to_target.y, Vector2(to_target.x, to_target.z).length())
			var k: float = 1.0 - exp(-lock_assist_speed * real_dt)
			yaw = lerp_angle(yaw, desired_yaw, k)
			pitch = lerpf(pitch, desired_pitch - deg_to_rad(6.0), k * 0.6)
	pitch = clampf(pitch, deg_to_rad(pitch_min_deg), deg_to_rad(pitch_max_deg))

	# Seguimiento con la posición interpolada del objetivo
	var target_pos: Vector3 = _target.get_global_transform_interpolated().origin
	var follow_k: float = 1.0 - exp(-follow_sharpness * delta)
	var new_pos: Vector3 = global_position.lerp(target_pos, follow_k)
	var lag: Vector3 = new_pos - target_pos
	if lag.length() > max_follow_lag:
		new_pos = target_pos + lag.normalized() * max_follow_lag
	global_position = new_pos
	rotation = Vector3(0.0, yaw, 0.0)
	pitch_node.rotation = Vector3(pitch, 0.0, 0.0)
	# Resorte amortiguado de impulsos (peso al pisar y aterrizar)
	# Sub-pasos de ≤ 1/120 s: con Euler explícito a 10-20 FPS (móvil/web lento)
	# el resorte divergía y metía la cámara bajo el suelo.
	var remaining: float = real_dt
	while remaining > 0.0:
		var h: float = minf(remaining, 1.0 / 120.0)
		var acc: Vector3 = -_imp_pos * impulse_stiffness - _imp_vel * impulse_damping
		_imp_vel += acc * h
		_imp_pos += _imp_vel * h
		remaining -= h
	_imp_pos = _imp_pos.limit_length(2.5)
	pitch_node.position = _imp_pos

	# Distancia y FOV según velocidad
	var speed: float = _body.velocity.length()
	var s: float = clampf(speed / speed_for_max_effect, 0.0, 1.0)
	var dyn_k: float = 1.0 - exp(-dynamic_sharpness * real_dt)
	spring.spring_length = lerpf(spring.spring_length, base_spring_length + speed_spring_bonus * s, dyn_k)
	_fov_kick = lerpf(_fov_kick, 0.0, 1.0 - exp(-7.0 * real_dt))
	_dynamic_fov = lerpf(_dynamic_fov, base_fov + speed_fov_bonus * s, dyn_k)
	camera.fov = clampf(_dynamic_fov + _fov_kick, 40.0, 110.0)

	# Shake por trauma (cuadrático: los golpes pequeños casi no sacuden)
	trauma = maxf(trauma - trauma_decay * real_dt, 0.0)
	var shake: float = trauma * trauma
	_noise_t += real_dt * shake_frequency
	var max_a: float = deg_to_rad(max_shake_angle_deg)
	camera.rotation = Vector3(
		max_a * shake * _noise.get_noise_2d(_noise_t, 0.0),
		max_a * shake * _noise.get_noise_2d(_noise_t, 100.0),
		max_a * shake * 0.6 * _noise.get_noise_2d(_noise_t, 200.0))
	camera.h_offset = max_shake_offset * shake * _noise.get_noise_2d(_noise_t, 300.0)
	camera.v_offset = max_shake_offset * shake * _noise.get_noise_2d(_noise_t, 400.0)

## Giro de cámara desde controles táctiles (radianes).
func apply_look_delta(delta: Vector2) -> void:
	yaw -= delta.x
	pitch -= delta.y * (-1.0 if invert_y else 1.0)
	pitch = clampf(pitch, deg_to_rad(pitch_min_deg), deg_to_rad(pitch_max_deg))

## Empuje instantáneo al resorte de la cámara (velocidad en m/s).
## v3.2: con combos rápidos el empuje se acumulaba y mareaba; ahora la velocidad
## del resorte se limita y los empujes muy seguidos (< 60 ms) se atenúan.
func impulse(v: Vector3) -> void:
	var now: int = Time.get_ticks_msec()
	var k: float = 0.45 if now - _last_impulse_ms < 60 else 1.0
	_last_impulse_ms = now
	_imp_vel = (_imp_vel + v * 6.0 * k).limit_length(9.0)

## Cambia el punto que sigue la cámara (al cambiar de chasis cambia el Visual).
func retarget() -> void:
	var t := _body.get_node_or_null("Visual/Anchors/CameraTarget") as Node3D
	if t != null:
		_target = t

func add_trauma(amount: float) -> void:
	# Rendimientos decrecientes: en hordas grandes muchos impactos no saturan la sacudida.
	trauma = clampf(trauma + amount * (1.0 - trauma * 0.5), 0.0, 1.0)

## Golpe de FOV instantáneo (quick boost, disparo pesado).
func fov_kick(degrees: float) -> void:
	# Tope ±12° para que remates + boost + Full Burst seguidos no deformen la vista.
	_fov_kick = clampf(_fov_kick + degrees, -12.0, 12.0)

## Base horizontal de la cámara: para mover al GV-3 relativo a donde se mira.
func get_yaw_basis() -> Basis:
	return Basis(Vector3.UP, yaw)

## Rayo de apuntado sin el shake (para que el temblor no desvíe los disparos).
func get_aim_origin() -> Vector3:
	return camera.global_position - camera.global_basis * Vector3(camera.h_offset, camera.v_offset, 0.0)

func get_aim_direction() -> Vector3:
	return -pitch_node.global_basis.z.normalized()

func _on_trauma_requested(amount: float, origin: Vector3, use_falloff: bool) -> void:
	if use_falloff and is_instance_valid(_body):
		var d: float = origin.distance_to(_body.global_position)
		amount *= clampf(1.0 - d / trauma_falloff_distance, 0.0, 1.0)
	add_trauma(amount)

func capture_mouse(capture: bool) -> void:
	_capture_mouse(capture)

func _capture_mouse(capture: bool) -> void:
	if DisplayServer.get_name() == "headless" or DisplayServer.is_touchscreen_available():
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if capture else Input.MOUSE_MODE_VISIBLE
