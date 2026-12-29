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
@export var base_spring_length: float = 15.0
@export var speed_spring_bonus: float = 5.5
@export var base_fov: float = 70.0
@export var speed_fov_bonus: float = 14.0
@export var speed_for_max_effect: float = 60.0
## FOV extra con Shift (postcombustión), en todas las formas.
@export var skate_fov_bonus: float = 9.0
@export var dynamic_sharpness: float = 4.0
## E16 · Metros extra con los propulsores a tope: el robot se aleja de la cámara al salir disparado.
@export var burn_spring_bonus: float = 3.0
## E16 · Frente al Coloso: más lejos, pivote más alto (robot abajo en pantalla) y campo más abierto.
@export var boss_spring_bonus: float = 4.5
@export var boss_rise: float = 2.6
@export var boss_shoulder: float = 3.2
@export var boss_fov_bonus: float = 4.0
@export var boss_range: float = 75.0

@export_group("Vuelo")
## En vuelo/aire rápido la cámara se relaja (más retraso = sensación de velocidad)…
@export var flight_follow_sharpness: float = 11.0
## …con un retraso máximo mayor, pero con tope SUAVE (sin tirón al llegar al límite).
@export var flight_max_lag: float = 7.5
## Vibración fina por empuje real (grados): propulsores a plena potencia en vuelo.
@export var thrust_rumble_deg: float = 0.3
## Tope del FOV dinámico + golpes (anti mareo).
@export var max_total_fov: float = 96.0
## Inclinación al acelerar de lado (grados): suelo y aire. Se recorta con cámara encajonada.
@export var bank_ground_deg: float = 1.2
@export var bank_air_deg: float = 2.6

@export_group("Trauma / shake")
@export var trauma_decay: float = 1.5
@export var max_shake_angle_deg: float = 3.5
@export var max_shake_offset: float = 0.7
@export var shake_frequency: float = 24.0
## Alcance de los impactos con atenuación (explosiones lejanas sacuden menos).
@export var trauma_falloff_distance: float = 140.0

@export_group("Colisión")
## Radio del barrido esférico de la cámara (más grande que un rayo: no roza aristas).
@export var probe_radius: float = 0.7
## Distancia mínima al objetivo cuando un muro empuja la cámara.
@export var min_distance: float = 1.2
## Velocidad de vuelta a la distancia libre (la retracción es inmediata).
@export var return_sharpness: float = 3.0
## Sacudida y golpes de FOV con la cámara encajonada (0 = igual, 1 = nada).
@export_range(0.0, 1.0) var obstructed_shake_cut: float = 0.45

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
var _mecha: MechaController
## 0 = en suelo · 1 = en vuelo (suavizado): mezcla el seguimiento de vuelo.
var _air_k: float = 0.0
var _rumble_t: float = 0.0
var _bank: float = 0.0
## Mayor salto de retraso entre dos cuadros (m) desde reset_flight_metrics (pruebas).
var max_lag_step: float = 0.0
var max_lag_seen: float = 0.0
var _prev_lag_len: float = -1.0
# Colisión propia: el SpringArm3D solo coloca la cámara a la longitud calculada aquí.
var _cam_mask: int = 1
var _streaks: SpeedStreaks = null
var _probe: SphereShape3D = SphereShape3D.new()
var _probe_q: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
var _ray_q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()
var _desired_len: float = 16.0
var _cur_len: float = 16.0
var _cur_shoulder: float = 2.4
## 0 = cámara libre · 1 = totalmente encajonada (para sacudida, HUD y pruebas).
var obstruction: float = 0.0
## Red (N1): cámara de un jugador remoto en el anfitrión. yaw/pitch llegan por red
## (NetInput); no lee ratón ni mando de este equipo ni captura el puntero.
var remote_control: bool = false
## Vista de cabina (null en cámaras de jugadores remotos y aliados).
var cockpit: CockpitView
var _fp: float = 0.0
## E18 · Patada de disparo y pisada (rad): gira solo la imagen; la mira sale de pitch_node.
var _gun: Vector3 = Vector3.ZERO
var _gun_v: Vector3 = Vector3.ZERO
## 1 al salir de la cabina … 0: la cámara se abre de más y muestra el robot completo.
var _reveal: float = 0.0
@export_group("E18 · Disparo y pisada")
@export var gun_kick_deg: float = 0.16
@export var cannon_kick_deg: float = 1.3
@export var step_roll_deg: float = 0.22
## Metros extra al salir de la cabina.
@export var reveal_spring: float = 5.0
## 0..1: el Coloso está cerca y delante.
var boss_k: float = 0.0
var _boss_scan: float = 0.0
var _boss_near: Node3D = null

func _ready() -> void:
	_body = get_parent() as CharacterBody3D
	_mecha = _body as MechaController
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
	# El SpringArm3D usaba un rayo con margen fijo: rozaba aristas, saltaba al salir
	# de un muro y el hombro podía quedar DENTRO de un edificio. Ahora la colisión
	# la resuelve _resolve_collision() y el brazo solo aplica la longitud.
	_cam_mask = spring.collision_mask if spring.collision_mask != 0 else CollisionLayers.CAMERA_MASK
	spring.collision_mask = 0
	_probe.radius = probe_radius
	_probe_q.shape = _probe
	_probe_q.collision_mask = _cam_mask
	_probe_q.exclude = [_body.get_rid()]
	_ray_q.collision_mask = _cam_mask
	_ray_q.exclude = [_body.get_rid()]
	_desired_len = base_spring_length
	_cur_len = base_spring_length
	_cur_shoulder = shoulder_offset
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
	if _mecha != null:
		_mecha.ready.connect(_make_cockpit, CONNECT_ONE_SHOT)

func _make_cockpit() -> void:
	if remote_control or _mecha.is_ai:
		return
	cockpit = CockpitView.new()
	camera.add_child(cockpit)
	cockpit.setup(self, _mecha)

## 0 = tercera persona … 1 = dentro de la cabina.
func fp_blend() -> float:
	return _fp

## Sensibilidad e inversión desde el menú de pausa (multiplicadores sobre la base).
func _apply_settings() -> void:
	mouse_sensitivity = _base_mouse_sens * Settings.mouse_sensitivity
	joystick_sensitivity = _base_pad_sens * Settings.pad_sensitivity
	invert_y = Settings.invert_y

func _unhandled_input(event: InputEvent) -> void:
	if remote_control:
		return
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
	var look: Vector2 = Vector2.ZERO if remote_control else Input.get_vector(InputSetup.LOOK_LEFT, InputSetup.LOOK_RIGHT, InputSetup.LOOK_UP, InputSetup.LOOK_DOWN)
	if look != Vector2.ZERO:
		yaw -= look.x * joystick_sensitivity * real_dt
		pitch -= look.y * joystick_sensitivity * real_dt * (-1.0 if invert_y else 1.0)

	if cockpit != null and _fp > 0.5:
		yaw += cockpit.steer_follow()
	# Asistencia hacia el blanco fijado (suave, el jugador sigue mandando)
	if is_instance_valid(lock_target) and not remote_control:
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
	var air: bool = _mecha != null and (_mecha.is_flying_form() or not _mecha.is_on_floor())
	_air_k = lerpf(_air_k, 1.0 if air else 0.0, 1.0 - exp(-3.0 * real_dt))
	var sp01: float = clampf(_body.velocity.length() / speed_for_max_effect, 0.0, 1.0)
	var fk: float = _air_k * sp01
	var sharp: float = lerpf(follow_sharpness, flight_follow_sharpness, fk)
	var cap: float = lerpf(max_follow_lag, flight_max_lag, fk)
	var follow_k: float = 1.0 - exp(-sharp * delta)
	var new_pos: Vector3 = global_position.lerp(target_pos, follow_k)
	var lag: Vector3 = new_pos - target_pos
	var lag_len: float = lag.length()
	# Tope suave: pasado el 60 % del límite el retraso se comprime (tanh) en vez de
	# cortarse en seco; no hay tirón al llegar al tope en un boost.
	var knee: float = cap * 0.6
	if lag_len > knee:
		var soft: float = knee + (cap - knee) * tanh((lag_len - knee) / maxf(cap - knee, 0.01))
		new_pos = target_pos + lag / lag_len * soft
		lag_len = soft
	if _prev_lag_len >= 0.0:
		max_lag_step = maxf(max_lag_step, absf(lag_len - _prev_lag_len))
	_prev_lag_len = lag_len
	max_lag_seen = maxf(max_lag_seen, lag_len)
	var want_in: bool = cockpit != null and cockpit.active()
	if _fp >= 1.0 and not want_in:
		_reveal = 1.0
	_reveal = move_toward(_reveal, 0.0, real_dt * 0.9) if not want_in else 0.0
	_fp = move_toward(_fp, 1.0 if want_in else 0.0, real_dt * (3.0 if want_in else 2.6))
	var fps: float = smoothstep(0.0, 1.0, _fp)
	# E18: entra y sale en arco por encima del hombro, no a través del pecho.
	var arc: float = sin(PI * fps)
	if _fp > 0.0:
		new_pos = new_pos.lerp(cockpit.eye_position(_body.get_global_transform_interpolated().origin), fps)
		new_pos.y += arc * 0.22 * (_mecha.chassis.height if _mecha.chassis != null else 8.0)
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
	_update_boss_framing(real_dt)
	pitch_node.position = _imp_pos * lerpf(1.0, minf(Settings.cockpit_bob / 0.7, 1.0), fps) + Vector3.UP * boss_rise * boss_k * (1.0 - fps)

	# Distancia y FOV según velocidad
	var speed: float = _body.velocity.length()
	var s: float = clampf(speed / speed_for_max_effect, 0.0, 1.0)
	var dyn_k: float = 1.0 - exp(-dynamic_sharpness * real_dt)
	_desired_len = lerpf(_desired_len, (base_spring_length + speed_spring_bonus * s + burn_spring_bonus * _burn() + boss_spring_bonus * boss_k + reveal_spring * smoothstep(0.0, 0.8, _reveal)) * distance_factor(), dyn_k)
	_resolve_collision(real_dt)
	if _fp > 0.0:   # el ojo va en la cabeza: ni brazo ni hombro
		spring.spring_length = lerpf(spring.spring_length, 0.0, fps)
		spring.position.x = lerpf(spring.position.x, 0.0, fps)
	_fov_kick = lerpf(_fov_kick, 0.0, 1.0 - exp(-7.0 * real_dt))
	var skate: float = skate_fov_bonus * _mecha.afterburn() if _mecha != null else 0.0
	if _streaks == null and _mecha != null and not remote_control and camera.current:
		_streaks = SpeedStreaks.new()
		camera.add_child(_streaks)
	if _streaks != null:
		_streaks.update(_body.velocity, _mecha.afterburn() if camera.current else 0.0, real_dt)
	_dynamic_fov = lerpf(_dynamic_fov, base_fov + speed_fov_bonus * s + skate + boss_fov_bonus * boss_k, dyn_k)
	camera.fov = clampf(_dynamic_fov + _fov_kick - 10.0 * arc, 40.0, max_total_fov)

	# Shake por trauma (cuadrático: los golpes pequeños casi no sacuden)
	trauma = maxf(trauma - trauma_decay * real_dt, 0.0)
	var calm: float = lerpf(1.0, minf(Settings.cockpit_bob / 0.7, 1.0), fps)   # en cabina, balanceo 0 = vista quieta
	var shake: float = trauma * trauma * calm
	_noise_t += real_dt * shake_frequency
	var max_a: float = deg_to_rad(max_shake_angle_deg)
	camera.rotation = Vector3(
		max_a * shake * _noise.get_noise_2d(_noise_t, 0.0),
		max_a * shake * _noise.get_noise_2d(_noise_t, 100.0),
		max_a * shake * 0.6 * _noise.get_noise_2d(_noise_t, 200.0))
	camera.h_offset = max_shake_offset * shake * _noise.get_noise_2d(_noise_t, 300.0)
	camera.v_offset = max_shake_offset * shake * _noise.get_noise_2d(_noise_t, 400.0)
	_update_gun_kick(real_dt)
	camera.rotation += _gun
	# Alabeo: la cámara se ladea hacia el desplazamiento lateral, con inercia propia.
	var side_v: float = _body.velocity.dot(global_basis.x) / speed_for_max_effect
	var bank_goal: float = -clampf(side_v * 1.8, -1.0, 1.0) * deg_to_rad(lerpf(bank_ground_deg, bank_air_deg, _air_k)) * (1.0 - obstruction * obstructed_shake_cut)
	_bank = lerpf(_bank, bank_goal, 1.0 - exp(-4.0 * real_dt))
	camera.rotation.z += lerpf(_bank, cockpit.view_roll, fps) if _fp > 0.0 else _bank
	# Vibración fina de propulsores: solo en el aire, según empuje real y velocidad.
	if _mecha != null and _air_k > 0.05:
		var rumble: float = _mecha.thrust_level() * clampf(sp01 * 1.4, 0.25, 1.0) * _air_k * (1.0 - obstruction * obstructed_shake_cut)
		if rumble > 0.02:
			_rumble_t += real_dt * 38.0
			var ra: float = deg_to_rad(thrust_rumble_deg) * rumble
			camera.rotation.x += ra * _noise.get_noise_2d(_rumble_t, 500.0)
			camera.rotation.y += ra * 0.6 * _noise.get_noise_2d(_rumble_t, 600.0)

func _burn() -> float:
	return _mecha.afterburn() if _mecha != null else 0.0

## Busca al Coloso 4 veces por segundo; no gira la vista, solo abre el plano.
func _update_boss_framing(real_dt: float) -> void:
	_boss_scan -= real_dt
	if _boss_scan <= 0.0:
		_boss_scan = 0.25
		_boss_near = null
		for b: Node in get_tree().get_nodes_in_group(&"boss"):
			var z := b as BossZombie
			if z != null and z.active and z.global_position.distance_to(global_position) < boss_range:
				_boss_near = z
	var goal: float = 0.0
	if is_instance_valid(_boss_near):
		var to: Vector3 = _boss_near.global_position - global_position
		to.y = 0.0
		if to.length() > 1.0:
			goal = smoothstep(0.2, 0.7, to.normalized().dot(-global_basis.z))
	boss_k = lerpf(boss_k, goal, 1.0 - exp(-2.0 * real_dt))

## Distancia elegida en Ajustes y corregida por la estatura del robot (los colosos piden más sitio).
func distance_factor() -> float:
	var h: float = _mecha.chassis.height if _mecha != null and _mecha.chassis != null else 8.0
	return Settings.camera_distance * clampf(h / 8.0, 0.92, 1.35)

## Reinicia las métricas de seguimiento (pruebas de suavidad).
func reset_flight_metrics() -> void:
	max_lag_step = 0.0
	max_lag_seen = 0.0
	_prev_lag_len = -1.0

## Colisión de cámara: 1) el hombro se recoge si hay un muro a ese lado;
## 2) barrido esférico hacia atrás: se retrae al instante y vuelve suave.
func _resolve_collision(real_dt: float) -> void:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var pivot: Vector3 = pitch_node.global_position
	var side: Vector3 = pitch_node.global_basis.x.normalized()
	# Hombro
	var want_sh: float = shoulder_offset + boss_shoulder * boss_k
	_ray_q.from = pivot
	_ray_q.to = pivot + side * (want_sh + probe_radius)
	var hit: Dictionary = space.intersect_ray(_ray_q)
	if not hit.is_empty():
		want_sh = maxf(pivot.distance_to(hit.position) - probe_radius, 0.0)
	_cur_shoulder = want_sh if want_sh < _cur_shoulder else lerpf(_cur_shoulder, want_sh, 1.0 - exp(-return_sharpness * real_dt))
	spring.position.x = _cur_shoulder
	# Brazo
	var origin: Vector3 = pivot + side * _cur_shoulder
	var back: Vector3 = spring.global_basis.z.normalized()
	var free_len: float = probe_length(space, origin, back, _desired_len)
	if free_len < _cur_len:
		_cur_len = free_len
	else:
		_cur_len = lerpf(_cur_len, free_len, 1.0 - exp(-return_sharpness * real_dt))
	_cur_len = maxf(_cur_len, minf(min_distance, free_len))
	spring.spring_length = maxf(_cur_len, 0.3)
	obstruction = clampf(1.0 - _cur_len / maxf(_desired_len, 0.01), 0.0, 1.0)

## Distancia libre desde origin en dir hasta max_len (barrido de esfera).
func probe_length(space: PhysicsDirectSpaceState3D, origin: Vector3, dir: Vector3, max_len: float) -> float:
	_probe.radius = probe_radius
	_probe_q.transform = Transform3D(Basis.IDENTITY, origin)
	_probe_q.motion = dir * max_len
	var r: PackedFloat32Array = space.cast_motion(_probe_q)
	if r.is_empty():
		return max_len
	return max_len * r[0]

## Distancia real de la cámara al pivote (pruebas).
func current_distance() -> float:
	return _cur_len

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
	# Encajonada contra un muro la sacudida marea más: se recorta.
	amount *= 1.0 - obstruction * obstructed_shake_cut
	# Rendimientos decrecientes: en hordas grandes muchos impactos no saturan la sacudida.
	trauma = clampf(trauma + amount * (1.0 - trauma * 0.5), 0.0, 1.0)

## E18 · Muelle corto de disparo y pisada: patea en un cuadro y vuelve en ~0,2 s.
func _update_gun_kick(real_dt: float) -> void:
	var left: float = real_dt
	while left > 0.0:
		var h: float = minf(left, 1.0 / 240.0)
		_gun_v += (-_gun * 520.0 - _gun_v * 34.0) * h
		_gun += _gun_v * h
		left -= h
	var top: float = deg_to_rad(cannon_kick_deg * 1.4)
	_gun = _gun.clampf(-top, top)

## Dentro de la cabina manda el ajuste de balanceo (0 = quieta).
func kick_scale() -> float:
	return lerpf(1.0, Settings.cockpit_bob, _fp) * (1.0 - obstruction * obstructed_shake_cut)

## side: +1 arma derecha, −1 izquierda. La vista sube y se ladea hacia el arma.
func gun_kick(side: float, heavy: bool) -> void:
	var a: float = deg_to_rad(cannon_kick_deg if heavy else gun_kick_deg) * kick_scale()
	# v0 = pico × ω × e del muelle casi crítico.
	_gun_v += Vector3(a, -side * a * 0.35, -side * a * 0.55) * 23.0 * 2.2
	if heavy:
		add_trauma(0.12 * kick_scale())

func footstep(left: bool, mass: float) -> void:
	impulse(Vector3(0.0, -0.25 * mass * lerpf(1.0, 0.8, _fp), 0.0))
	_gun_v.z += deg_to_rad(step_roll_deg) * (1.0 if left else -1.0) * mass * kick_scale() * 23.0 * 2.2
	if cockpit != null:
		cockpit.on_step(left, mass)

## Golpe de FOV instantáneo (quick boost, disparo pesado).
func fov_kick(degrees: float) -> void:
	# Tope ±12° para que remates + boost + Full Burst seguidos no deformen la vista.
	degrees *= 1.0 - obstruction * obstructed_shake_cut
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
		# E16: la onda de una explosión cercana empuja la cámara hacia el lado contrario.
		if amount > 0.3 and d < 45.0:
			var away: Vector3 = global_basis.inverse() * (_body.global_position - origin).normalized()
			impulse(Vector3(away.x, 0.25, away.z) * amount * (1.0 - d / 45.0))
	add_trauma(amount)

func capture_mouse(capture: bool) -> void:
	_capture_mouse(capture)

func _capture_mouse(capture: bool) -> void:
	if remote_control:
		return
	if DisplayServer.get_name() == "headless" or DisplayServer.is_touchscreen_available():
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if capture else Input.MOUSE_MODE_VISIBLE
