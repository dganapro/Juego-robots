class_name Zombie
extends CharacterBody3D
## Zombi mutado guiado por datos (ZombieData). Se construye por código (cuerpo
## por piezas con pivotes) y se reutiliza desde un pool del WaveDirector.
## Roles (silueta legible en horda a 100 m):
##   RUNNER  (Enjambre)  → encorvado hacia delante, brazos largos; salta y TREPA muros.
##   BRUTE   (Blindado)  → masa ancha con UN brazo gigante y placas óseas frontales.
##   SPITTER (Escupidor) → cuello largo y saco de ácido brillante en el pecho.
## v3:
##   · Barra de ruptura (Break): al llenarse queda roto (aturdido, ×daño recibido),
##     suelta pieza/núcleo y, según el tipo, explota en área dañando a OTROS zombis.
##   · Peso (E11): un lanzador (knockback.y alto) levanta a los ligeros hasta 3 m y caen con
##     gravedad completa; el resto de golpes arrastra. Escudero y Blindado no se despegan.
##   · Muerte con colapso animado (0,6 s) en vez de desaparecer de golpe.
##   · Rendimiento: mallas biseladas compartidas (caché), 1 material de piel por tipo,
##     sin sombras en piezas pequeñas, rango de visibilidad, separación con rejilla
##     espacial cada 3 ticks y esquiva de obstáculos cada 3 ticks (antes: todo por tick).
## Interfaz compartida: take_damage(), get_aim_point(), is_targetable(), grupo "enemies".

signal died(zombie: Zombie)
signal broken(zombie: Zombie)

enum Z { CHASE, WINDUP, LEAP, RECOVER, STAGGER, AIRBORNE, DEAD }

var data: ZombieData
var health: float = 60.0
var plates: float = 0.0
var state: Z = Z.CHASE
var active: bool = false
var dying: bool = false

var _gravity: float = 9.8
var _state_t: float = 0.0
var _attack_cd: float = 0.0
var _leap_cd: float = 0.0
var _pounce: bool = false      # el aviso (WINDUP) termina en salto, no en golpe
var _down: bool = false        # derribado: tendido y luego se levanta (pasa de AIRBORNE a STAGGER)
var _lying: float = 0.0        # 0 de pie .. 1 tendido
var _poise_dmg: float = 0.0
var _break: float = 0.0
var _broken_t: float = 0.0
var _target: Node3D
var _mass: float = 1.0
var _phase: float = 0.0
var _visual: Node3D
var _pivots: Dictionary[StringName, Node3D] = {}
var _plate_nodes: Array[Node3D] = []
var _sac: Node3D
var _meshes: Array[MeshInstance3D] = []
var _flash_mat: StandardMaterial3D
var _glow_mat: StandardMaterial3D
var _flash_t: float = 0.0
var _flinch: float = 0.0
var _shape: CollisionShape3D
var _voice: AudioStreamPlayer3D
var _strafe_sign: float = 1.0
var _retarget_t: float = 0.0
var _tick: int = 0
var _sep: Vector3 = Vector3.ZERO
var _avoid_n: Vector3 = Vector3.ZERO
var _scale_var: float = 1.0
var _halo: MeshInstance3D            # anillo de aturdimiento (malla y material compartidos)
## Red (N1): id que viaja en las instantáneas (lo asigna el anfitrión al activar).
var net_id: int = 0
static var _net_next_id: int = 0
## Red (N1), cliente: títere que solo sigue lo que manda el anfitrión (sin IA ni daño).
var net_puppet: bool = false
var net_target: Dictionary = {}
var _net_hp: float = 1.0
## La baja fue de un aliado: no cuenta en las métricas del jugador (MatchStats).
var killed_by_ally: bool = false
## Dificultad 0..1 que fija WaveDirector: puntería, cadencia y rodeos. 0 = primeras oleadas.
var skill: float = 0.0
## Daño de toda la horda (Resistencia lo sube con las oleadas; en los demás modos vale 1).
static var threat: float = 1.0
## Modelo de Blender (tools/blender/enemies_build.py). Sin entrada = cuerpo por código.
const MODELS: Dictionary = {&"runner": "runner", &"brute": "brute", &"spitter": "spitter", &"guard": "guard", &"drone": "drone", &"boss": "boss"}
## Postura de reposo en radianes: muslo, rodilla, pie y largo de cada tramo. "foot" es el giro del
## pie respecto al suelo o, sin pivote Ankle, el que trae de fábrica respecto a la pantorrilla.
const STANCE: Dictionary = {
	"runner": {"size": 1.2, "hip": 0.70, "knee": -1.48, "foot": 0.44, "len": Vector3(0.72, 0.70, 0.42), "stride": 0.62, "lift": 0.75},
	"brute": {"size": 1.0, "hip": 0.20, "knee": -0.36, "foot": 0.16, "len": Vector3(0.62, 0.47, 0.16), "stride": 0.46, "lift": 0.65},
	"spitter": {"size": 1.08, "hip": 0.50, "knee": -1.05, "foot": 0.55, "len": Vector3(0.72, 0.70, 0.42), "stride": 0.52, "lift": 0.75},
	"guard": {"size": 1.0, "hip": 0.24, "knee": -0.40, "foot": 0.16, "len": Vector3(0.62, 0.47, 0.16), "stride": 0.36, "lift": 0.55},
	"boss": {"size": 1.0, "hip": 0.22, "knee": -0.38, "foot": 0.16, "len": Vector3(0.62, 0.47, 0.16), "stride": 0.42, "lift": 0.60},
	"drone": {"size": 1.125},   # el dron se modela en metros
}
const HEAVY: Array[String] = ["brute", "guard", "boss"]
## Asas del muro del Escudero vistas desde el hombro (abajo, adelante) y largo de cada tramo del brazo.
const WALL_GRIP := Vector2(0.27, 0.66)
const WALL_ARM: float = 0.61
## Con menos vida que esto se le abren las heridas.
const HURT_AT: float = 0.45
## Nombres de pivote ya armados: componerlos en cada tick de cada zombi salía caro.
const HIP: Dictionary = {"L": &"Hip_L", "R": &"Hip_R"}
const KNEE: Dictionary = {"L": &"Knee_L", "R": &"Knee_R"}
const ANKLE: Dictionary = {"L": &"Ankle_L", "R": &"Ankle_R"}
const SHOULDER: Dictionary = {"L": &"Shoulder_L", "R": &"Shoulder_R"}
const ELBOW: Dictionary = {"L": &"Elbow_L", "R": &"Elbow_R"}
var _model: String = ""
var _ms: float = 1.0   # escala del modelo (unidades de diseño → metros)
var _power: float = 2.0
var _body_meshes: Array[MeshInstance3D] = []
var _wounded: bool = false
var _hit_from: Vector3 = Vector3.ZERO
var _fall_axis: Vector3 = Vector3.LEFT
var _wall: Node3D            # muro del Escudero (Plate_wall)
var _wall_push: float = 0.0
static var _model_cache: Dictionary = {}

# E17 · Miembros: se dañan por separado, saltan y cambian lo que el enemigo puede hacer.
##   Brazo arrancado → pega 35 % menos (cada uno). Pierna rota → anda al 60 %, cojea y no salta.
const ARM_FRACTION: float = 0.40     # daño para arrancar un brazo, como fracción de la vida
const LEG_FRACTION: float = 0.45
const ARM_LOSS: float = 0.35
const LEG_SPEED: float = 0.6
## Miembros perdidos: bit 1 = brazo izquierdo, 2 = brazo derecho, 4 = pierna (viaja en red).
var limbs_lost: int = 0
var _limb_dmg := Vector3.ZERO        # brazo izq., brazo der., piernas
var _stumps: Dictionary = {}
static var _stump_mesh: Mesh

static var _halo_mesh: TorusMesh
static var _halo_mats: Dictionary = {}

static var _skin_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}
static var _streams: Dictionary = {}

static func create(p_data: ZombieData) -> Zombie:
	var z: Zombie = BossZombie.new() if p_data.boss else (DroneZombie.new() if p_data.role == ZombieData.Role.DRONE else Zombie.new())
	z.data = p_data
	z.name = "Zombie_%s" % p_data.id
	return z

func _ready() -> void:
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)) * 2.4
	collision_layer = CollisionLayers.ENEMIES
	collision_mask = CollisionLayers.ENEMY_BODY_MASK
	floor_max_angle = deg_to_rad(50.0)
	_mass = data.height / 3.6
	_tick = randi() % 3
	if net_puppet:
		collision_mask = 0   # se mueve por instantáneas; la capa ENEMIES queda para los disparos visuales
	_build()
	_load_streams()
	deactivate()

# =====================================================================
# Pool
# =====================================================================
func activate(pos: Vector3) -> void:
	if not net_puppet:
		_net_next_id = (_net_next_id % 65535) + 1
		net_id = _net_next_id
	_net_hp = 1.0
	net_target = {}
	global_position = pos
	velocity = Vector3.ZERO
	health = data.max_health
	plates = data.armor_plates
	_restore_limbs()
	_poise_dmg = 0.0
	_break = 0.0
	_broken_t = 0.0
	_flash_t = 0.0
	_attack_cd = randf_range(0.3, data.attack_cooldown)
	_leap_cd = randf_range(0.5, 2.0)
	_pounce = false
	_down = false
	_lying = 0.0
	_strafe_sign = 1.0 if randf() < 0.5 else -1.0
	_route = PackedVector3Array()
	_route_t = randf_range(0.0, 1.0)   # repartidos: no calculan camino todos a la vez
	_target = null
	_retarget_t = 0.0
	for p: Node3D in _plate_nodes:
		p.visible = true
	if _sac != null:
		_sac.visible = true
	# Variación de silueta: ±10 % de escala para que la horda no parezca clonada.
	_scale_var = randf_range(0.9, 1.1)
	_visual.scale = Vector3.ONE * _scale_var
	_visual.rotation = Vector3.ZERO
	_visual.position = Vector3.ZERO
	_hit_from = Vector3.ZERO
	_set_hurt(false)
	_set_overlay(false)
	if _halo != null:
		_halo.visible = false
	dying = false
	_set_state(Z.CHASE)
	active = true
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	_shape.set_deferred("disabled", false)
	add_to_group(&"enemies")
	reset_physics_interpolation()
	if _rig != null:
		_rig.sync()

func deactivate() -> void:
	active = false
	dying = false
	visible = false
	remove_from_group(&"enemies")
	_shape.set_deferred("disabled", true)
	process_mode = Node.PROCESS_MODE_DISABLED

## Libre para el pool (ni vivo ni colapsando).
func is_free() -> bool:
	return not active and not dying

func is_targetable() -> bool:
	return active and state != Z.DEAD

func is_broken() -> bool:
	return _broken_t > 0.0

func break_ratio() -> float:
	return clampf(_break / maxf(data.break_gauge, 1.0), 0.0, 1.0)

## Desde esta fracción de la barra de ruptura el zombi avisa que está por romperse.
const NEAR_BREAK: float = 0.7

func body_radius() -> float:
	var s: Shape3D = _shape.shape   # cápsula; la Avispa usa esfera
	return float(s.get(&"radius"))

func get_aim_point() -> Vector3:
	return global_position + Vector3.UP * data.height * 0.62 * _scale_var

# =====================================================================
# Comportamiento
# =====================================================================
func _physics_process(delta: float) -> void:
	if dying:
		_animate_death(delta)
		return
	if not active:
		return
	if net_puppet:
		_net_step(delta)
		return
	_tick += 1
	# Persiguiendo fuera de cuadro: un tick de cada dos, con el doble de paso. Llega igual y no se ve.
	_twice = state == Z.CHASE and RigMesh.enabled and not data.boss and _off_screen()
	if _twice:
		if _tick & 1:
			return
		delta *= 2.0
	_state_t += delta
	_attack_cd -= delta
	_leap_cd -= delta
	_poise_dmg = maxf(_poise_dmg - data.poise * 0.25 * delta, 0.0)
	if _broken_t > 0.0:
		_broken_t -= delta
		if _broken_t <= 0.0:
			_break = 0.0
	else:
		_break = maxf(_break - data.break_gauge * 0.06 * delta, 0.0)
	_update_flash(delta)
	_retarget_t -= delta
	if _retarget_t <= 0.0 or not _target_valid():
		_target = _nearest_player()
		_extent = float(_target.get("extent")) if _target is DefendTarget else 0.0
		_retarget_t = 0.5
	_fall(delta)

	match state:
		Z.CHASE:
			_chase(delta)
		Z.WINDUP:
			_brake(delta, 30.0)
			_face(_target_pos(), delta, 2.0)
			if _pounce:
				if _state_t >= POUNCE_WINDUP:
					_pounce_go()
			elif _state_t >= _windup_time():
				_strike()
		Z.LEAP:
			if is_on_floor() and _state_t > 0.15:
				if _target_valid() and _flat_dist() <= data.attack_range * 1.4:
					_strike()
				else:
					_set_state(Z.RECOVER)
		Z.RECOVER:
			_brake(delta, 25.0)
			if _state_t >= 0.45:
				_set_state(Z.CHASE)
		Z.STAGGER:
			_brake(delta, 22.0 if _mass >= GROUNDED_MASS else 16.0)
			if _tick % 10 == 0 and is_on_floor() and Vector2(velocity.x, velocity.z).length() > 5.0:
				FX.dust(global_position, 0.45 * _mass)   # surco: lo arrastran, no vuela
			var stun: float = 1.6 if data.role == ZombieData.Role.BRUTE else (DOWN_TIME if _down else 0.8)
			if _broken_t > 0.0:
				stun = maxf(stun, data.break_stun)
			if _state_t >= stun:
				_set_state(Z.CHASE)
		Z.AIRBORNE:
			_brake(delta, 3.0)
			if not is_on_floor():
				_fall_v = maxf(-velocity.y, 0.0)
			if is_on_floor() and _state_t > 0.2 and velocity.y <= 0.0:
				FX.dust(global_position, 0.9 * _mass)
				_play(&"hit", 0.55)
				if not _bounced and _fall_v > BOUNCE_FROM:
					_bounced = true   # rebote corto de un cuerpo pesado: se nota el golpe, no vuela
					velocity = Vector3(velocity.x * 0.7, lift_speed(6.0, _mass, _gravity), velocity.z * 0.7)
				else:
					_set_state(Z.STAGGER)  # aterriza derribado y resbala
	if _twice:
		velocity *= 2.0
		move_and_slide()
		velocity *= 0.5
	else:
		move_and_slide()
	# Lejos, la pose se actualiza cada 2 o 4 ticks (a esa distancia no se nota).
	var every: int = _anim_interval()
	if _twice:
		delta *= 0.5   # `every` ya cuenta los ticks que se saltaron
	if _tick % every == 0:
		_animate(delta * every)
	_update_halo(delta)

# E11 · Peso: nada flota. La altura de saltos y lanzamientos se fija en metros (no en m/s) y los
# cuerpos grandes no se levantan: ceden terreno.
## Altura máxima del salto de ataque del Enjambre (m).
const LEAP_APEX: float = 2.0
## Si el blanco está más alto que esto (m) no salta: quien vuela queda fuera de su alcance.
const LEAP_REACH: float = 4.0
## Altura (m) a la que llega un zombi ligero con un golpe lanzador (empuje vertical de 19).
const LAUNCH_APEX: float = 3.0
## Velocidad horizontal máxima (m/s) que puede dar un golpe, ya dividida por la masa.
const KNOCK_MAX: float = 15.0
## Desde esta masa relativa el cuerpo no se despega del suelo (Escudero y Blindado).
const GROUNDED_MASS: float = 1.7
## Tiempo (s) agazapado antes de saltar: se ve venir.
const POUNCE_WINDUP: float = 0.28
## Tiempo (s) desde que cae derribado hasta que vuelve a atacar; los últimos 0,4 s se levanta.
const DOWN_TIME: float = 1.0
## Golpes de espada que sostienen a un zombi en el aire antes de dejarlo caer.
const AIR_HITS: int = 3
## Al caer más rápido que esto (m/s) rebota una vez, a 0,3 m.
const BOUNCE_FROM: float = 7.0
var _fall_v: float = 0.0
var _bounced: bool = false
var _air_hits: int = 0

func _fall(delta: float) -> void:
	if state == Z.AIRBORNE or state == Z.LEAP or not is_on_floor():
		velocity.y -= _gravity * delta

## Velocidad vertical que corresponde a un empuje: de un tropiezo (6) al lanzador (19).
static func lift_speed(push_y: float, mass: float, gravity: float) -> float:
	var h: float = lerpf(0.3, LAUNCH_APEX, clampf((push_y - 6.0) / 13.0, 0.0, 1.0)) / maxf(mass, 1.0)
	return sqrt(2.0 * gravity * h)

## Empuje de un golpe: arrastra a ras de suelo; solo un golpe hacia arriba despega a los ligeros.
func _shove(knockback: Vector3, melee: bool) -> void:
	var flat := Vector3(knockback.x, 0.0, knockback.z) / _mass
	var h := Vector3(velocity.x, 0.0, velocity.z)
	if knockback.y > 6.0:
		h *= 0.3
		if _mass >= GROUNDED_MASS:
			if state != Z.STAGGER:
				_set_state(Z.STAGGER)
		elif state != Z.AIRBORNE:
			velocity.y = lift_speed(knockback.y, _mass, _gravity)
			_air_hits = 0
			_bounced = false
			_fall_v = 0.0
			_set_state(Z.AIRBORNE)
	elif state == Z.AIRBORNE:
		flat *= 0.3
		if melee and _air_hits < AIR_HITS:
			_air_hits += 1
			velocity.y = maxf(velocity.y, 2.0)
	h = (h + flat).limit_length(maxf(KNOCK_MAX, h.length()))
	velocity.x = h.x
	velocity.z = h.z

const ANIM_HALF_DIST: float = 60.0
const ANIM_QUARTER_DIST: float = 110.0
func _anim_interval() -> int:
	if state == Z.AIRBORNE or not is_instance_valid(_target):
		return 1
	var d2: float = global_position.distance_squared_to(_target.global_position)
	if RigMesh.enabled and _off_screen():
		return 4   # detrás de la cámara o fuera de cuadro: solo queda su sombra
	return 1 if d2 < ANIM_HALF_DIST * ANIM_HALF_DIST else (2 if d2 < ANIM_QUARTER_DIST * ANIM_QUARTER_DIST else 4)

var _twice: bool = false
## Fuera del cuadro según un cono amplio. La cámara se lee una vez por tick para toda la horda.
static var _eye_frame: int = -1
static var _eye: Vector3
static var _eye_dir: Vector3
func _off_screen() -> bool:
	var f: int = Engine.get_physics_frames()
	if f != _eye_frame:
		_eye_frame = f
		var cam: Camera3D = get_viewport().get_camera_3d()
		_eye_dir = -cam.global_basis.z if cam != null else Vector3.ZERO
		_eye = cam.global_position if cam != null else Vector3.ZERO
	var to: Vector3 = global_position - _eye
	var d: float = to.length()
	return d > 14.0 and _eye_dir != Vector3.ZERO and to.dot(_eye_dir) < d * 0.45

func _chase(delta: float) -> void:
	if not _target_valid():
		_brake(delta, 20.0)
		return
	var tp: Vector3 = _target_pos()
	var to := Vector3(tp.x - global_position.x, 0.0, tp.z - global_position.z)
	var dist: float = to.length()
	var dir: Vector3 = _steer(to / maxf(dist, 0.01), tp, delta)
	dist = maxf(dist - _extent, 0.1)
	var desired: Vector3 = dir * data.move_speed
	match data.role:
		ZombieData.Role.SPITTER:
			if dist < data.preferred_distance * 0.7:
				desired = -dir * data.move_speed
			elif dist < data.preferred_distance * 1.2:
				desired = dir.cross(Vector3.UP) * _strafe_sign * data.move_speed * 0.6
			if dist <= data.attack_range and _attack_cd <= 0.0 and _has_line_of_sight(tp):
				_set_state(Z.WINDUP)
				return
		ZombieData.Role.RUNNER:
			if dist <= data.attack_range and _attack_cd <= 0.0:
				_set_state(Z.WINDUP)
				return
			if dist <= data.leap_range and dist > data.attack_range * 1.5 and _leap_cd <= 0.0 and not (limbs_lost & 4) and is_on_floor() and _route.is_empty() \
					and tp.y - global_position.y < LEAP_REACH:
				_pounce = true
				_set_state(Z.WINDUP)
				return
			# Oleadas altas: no vienen en fila, abren en arco para rodearte.
			if skill > 0.0 and dist > 13.0 and dist < 60.0 and _route.is_empty():
				desired = desired.rotated(Vector3.UP, _strafe_sign * (0.35 + 0.45 * skill))
		ZombieData.Role.BRUTE, ZombieData.Role.GUARD:
			if dist <= data.attack_range * 0.9 and _attack_cd <= 0.0:
				_set_state(Z.WINDUP)
				return
	# Separación y esquiva escalonadas: cada zombi recalcula 1 de cada 3 ticks.
	if _tick % 3 == 0 or (_twice and _tick % 6 == 2):
		_sep = _separation()
		_avoid_n = _obstacle_normal(desired)
	desired *= leg_speed()
	desired += _sep * data.move_speed * 0.8
	if _route.is_empty():   # el camino ya rodea los obstáculos
		desired = _apply_avoid(desired)
	var h := Vector3(velocity.x, 0.0, velocity.z).move_toward(desired, data.acceleration * delta)
	velocity.x = h.x
	velocity.z = h.z
	# Trepador: si choca contra un muro y el objetivo está más alto, escala.
	if data.role == ZombieData.Role.RUNNER and is_on_wall() and tp.y > global_position.y + 2.0:
		velocity.y = data.climb_speed
	_face(global_position + (h if h.length() > 1.0 else dir), delta, 1.0)

## Rodeo: si un edificio tapa al blanco, sigue el camino de ArenaMap en vez de empujar el muro.
var _route: PackedVector3Array = []
var _route_t: float = 0.0
## Radio de lo que persigue (0 en un mecha; el reactor es grande y se golpea desde fuera).
var _extent: float = 0.0
const ROUTE_REACH: float = 4.5

func _steer(straight: Vector3, tp: Vector3, delta: float) -> Vector3:
	_route_t -= delta
	if _route_t <= 0.0:
		_route_t = randf_range(0.9, 1.5)
		_route = PackedVector3Array()
		var flat := Vector3(tp.x, global_position.y, tp.z)
		if global_position.distance_to(flat) > 9.0 + _extent:
			var up := Vector3.UP * 1.4
			var q := PhysicsRayQueryParameters3D.create(global_position + up, flat - straight * (_extent + 1.5) + up, CollisionLayers.SCENERY)
			if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
				var map := ArenaMap.find(get_tree())
				if map != null:
					_route = map.route(global_position, tp)
	while not _route.is_empty():
		var to := Vector3(_route[0].x - global_position.x, 0.0, _route[0].z - global_position.z)
		if to.length() > ROUTE_REACH:
			return to.normalized()
		_route.remove_at(0)
	return straight

func _windup_time() -> float:
	return data.attack_windup

## Lo que los zombis pueden perseguir y golpear: jugadores, aliados y lo que se defiende (DefendTarget).
static func victims(tree: SceneTree) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for g: StringName in [&"player", &"allies", &"defend"]:
		for n: Node in tree.get_nodes_in_group(g):
			if not "alive" in n or n.get("alive"):
				out.append(n as Node3D)
	return out

## Fin del aviso: salta hacia donde está el blanco ahora, si sigue a su alcance.
func _pounce_go() -> void:
	_pounce = false
	var to: Vector3 = _target_pos() - global_position
	if not _target_valid() or to.y >= LEAP_REACH:
		_leap_cd = 1.0
		_set_state(Z.CHASE)
		return
	to.y = 0.0
	FX.dust(global_position, 0.5)
	_leap(to.normalized(), minf(to.length(), data.leap_range * 1.2))

func _leap(dir: Vector3, dist: float) -> void:
	_set_state(Z.LEAP)
	_leap_cd = 3.0
	var t: float = clampf(dist / data.leap_speed, 0.3, 0.8)
	velocity = dir * (dist / t) * 0.9
	velocity.y = minf(_gravity * t * 0.5, sqrt(2.0 * _gravity * LEAP_APEX))
	_play(&"groan", 1.3)

func _strike() -> void:
	_attack_cd = data.attack_cooldown * lerpf(1.0, 0.7, skill)
	if data.role == ZombieData.Role.SPITTER:
		_spit()
		_set_state(Z.RECOVER)
		return
	if data.role == ZombieData.Role.BRUTE or data.role == ZombieData.Role.GUARD:
		# Golpe en área: afecta a todos los mechas dentro del alcance.
		FX.shockwave(global_position + Vector3.UP * 0.5, data.attack_range, Color(1.0, 0.5, 0.25))
		FX.dust(global_position + -global_basis.z * 4.0, 1.6)
		GameFeelManager.add_trauma(0.5, global_position, true)
		for pl: Node3D in Zombie.victims(get_tree()):
			# El embate de escudo solo alcanza al frente: por la espalda estás a salvo.
			if data.role == ZombieData.Role.GUARD and not _from_front(pl.global_position):
				continue
			var ex: float = (pl as DefendTarget).extent if pl is DefendTarget else 0.0
			if pl.global_position.distance_to(global_position) - ex <= data.attack_range + 2.0:
				_hit_player(pl, true)
	elif _target_valid() and _flat_dist() <= data.attack_range * 1.3 and absf(_target_pos().y - global_position.y) < data.height + 6.0:
		_hit_player(_target, false)
	_set_state(Z.RECOVER)

func _hit_player(pl: Node3D, heavy: bool) -> void:
	if not pl.has_method(&"take_damage"):
		return
	var dir: Vector3 = pl.global_position - global_position
	dir.y = 0.0
	dir = dir.normalized()
	pl.call(&"take_damage", data.attack_damage * threat * arm_power(), pl.global_position + Vector3.UP * 4.0,
		dir * data.attack_knockback + Vector3.UP * (6.0 if heavy else 1.0), heavy, global_position)

func _spit() -> void:
	if not _target_valid():
		return
	var mouth: Vector3 = global_position + Vector3.UP * data.height * 0.85 - global_basis.z * 1.0
	var tp: Vector3 = _target_pos() + Vector3.UP * 3.0
	var tv: Variant = _target.get("velocity")
	var g: float = 25.0
	var flight: float = clampf(mouth.distance_to(tp) / data.projectile_speed, 0.6, 2.4)
	if tv != null:
		tp += (tv as Vector3) * flight * lerpf(0.5, 0.95, skill)
	var v: Vector3 = (tp - mouth) / flight
	v.y += 0.5 * g * flight
	Projectile.fire(self, mouth, v.normalized(), v.length(), {
		"damage": data.projectile_damage * threat, "heavy": false, "knockback": 8.0,
		"mask": CollisionLayers.ENEMY_PROJECTILE_MASK, "color": data.color_glow,
		"size": 0.8, "length": 0.8, "lifetime": 6.0, "gravity": g, "splash_radius": 5.0})
	# Oleadas altas: un segundo escupitajo corta la salida hacia un lado.
	if skill > 0.45:
		var v2: Vector3 = v + v.cross(Vector3.UP).normalized() * 9.0 * _strafe_sign / flight
		Projectile.fire(self, mouth, v2.normalized(), v2.length(), {
			"damage": data.projectile_damage * 0.7 * threat, "heavy": false, "knockback": 6.0,
			"mask": CollisionLayers.ENEMY_PROJECTILE_MASK, "color": data.color_glow,
			"size": 0.6, "length": 0.6, "lifetime": 6.0, "gravity": g, "splash_radius": 4.0})
	_play(&"groan", 1.6)

# =====================================================================
# Daño, ruptura y malabares
# =====================================================================
## break_damage < 0 → daño a distancia: rompe a un 35 % del daño (la espada rompe mejor).
func take_damage(amount: float, hit_position: Vector3, knockback: Vector3 = Vector3.ZERO, heavy: bool = false,
		source_position: Vector3 = Vector3.ZERO, poise_multiplier: float = 1.0, break_damage: float = -1.0) -> void:
	if net_puppet:
		return
	if not active or state == Z.DEAD or amount <= 0.0:
		return
	if GameFeelManager.ally_ctx:
		amount *= GameFeelManager.ALLY_DAMAGE
	var melee: bool = poise_multiplier >= 1.5
	if plates > 0.0 and state != Z.STAGGER and state != Z.AIRBORNE and _from_front(source_position):
		# Las placas absorben: la espada y los golpes pesados las rompen rápido.
		plates -= amount * (2.0 if (melee or heavy) else (0.2 if data.role == ZombieData.Role.GUARD else 0.5))
		amount *= (1.0 - data.plate_damage_reduction)
		FX.impact(hit_position, (source_position - hit_position).normalized(), Color(1.0, 0.75, 0.4), false)
		if plates <= 0.0:
			_break_plates()
	if _broken_t > 0.0:
		amount *= data.break_damage_taken
	health -= amount
	_hit_from = source_position
	_set_hurt(health < data.max_health * HURT_AT)
	_poise_dmg += amount * poise_multiplier * (1.5 if heavy else 1.0)
	_flinch = 1.0
	_shove(knockback, melee)
	_flash(heavy)
	var killed: bool = health <= 0.0
	_hurt_limb(hit_position, amount, heavy or melee, killed)
	GameFeelManager.report_hit(hit_position, amount, heavy and melee, false, source_position, killed and data.role == ZombieData.Role.BRUTE)
	if _broken_t <= 0.0:
		_break += (amount * 0.35) if break_damage < 0.0 else break_damage
		if _break >= data.break_gauge:
			_on_break(hit_position)
			# La explosión de ruptura puede romper a otro cuya explosión nos remate:
			# sin esto moría dos veces (baja, puntos y botín dobles).
			if not active:
				return
	if killed:
		_die(hit_position)
		return
	if state == Z.AIRBORNE:
		return
	if _poise_dmg >= data.poise:
		_poise_dmg = 0.0
		_set_state(Z.STAGGER)
		_play(&"hit", 0.8)
	elif randf() < 0.3:
		_play(&"hit", 1.0)

## Le bloquearon el golpe en el momento justo: queda aturdido y abierto.
func parried(from: Vector3) -> void:
	if net_puppet or not active or state == Z.DEAD:
		return
	var away: Vector3 = global_position - from
	away.y = 0.0
	velocity += away.normalized() * 14.0 / _mass
	_break += data.break_gauge * 0.55
	if _break >= data.break_gauge and _broken_t <= 0.0:
		_on_break(get_aim_point())
	elif state != Z.AIRBORNE:
		_set_state(Z.STAGGER)

## ¡BREAK! Efecto según el tipo y botín.
func _on_break(hit_position: Vector3) -> void:
	_break = data.break_gauge
	_broken_t = maxf(data.break_stun, 0.6) + 2.0
	FX.break_burst(get_aim_point(), data.color_glow)
	GameFeelManager.report_break(hit_position, data.role == ZombieData.Role.BRUTE)
	match data.role:
		ZombieData.Role.BRUTE:
			if plates > 0.0:
				_break_plates()
		ZombieData.Role.SPITTER:
			if _sac != null:
				_sac.visible = false  # el saco de ácido revienta
	if data.break_aoe_radius > 0.0:
		_break_aoe()
	if data.role != ZombieData.Role.RUNNER:
		sever_arm(_near_arm(_hit_from))   # la ruptura arranca una pieza
	if state != Z.AIRBORNE:
		_set_state(Z.STAGGER)
	_drop_loot(true)
	broken.emit(self)

# =====================================================================
# E17 · Miembros
# =====================================================================
func _restore_limbs() -> void:
	_limb_dmg = Vector3.ZERO
	if limbs_lost & 3:
		for sn: String in ["L", "R"]:
			var p := _pivots.get(SHOULDER[sn]) as Node3D
			if p != null:
				p.visible = true
	for s: Node3D in _stumps.values():
		s.visible = false
	limbs_lost = 0

func has_arms() -> bool:
	return _pivots.has(&"Shoulder_L") and _pivots.has(&"Shoulder_R") and not data.boss

## Brazo (0 izq., 1 der.) más cercano al origen del golpe. −1 = no queda ninguno que arrancar.
func _near_arm(from: Vector3) -> int:
	if not has_arms() or (_wall != null and plates > 0.0):   # el Escudero sostiene su muro
		return -1
	var i: int = 0 if to_local(from).x < 0.0 else 1
	if limbs_lost & (1 << i):
		i = 1 - i
	return -1 if limbs_lost & (1 << i) else i

## Reparte el golpe por zona: bajo → piernas, resto → el brazo de ese lado.
func _hurt_limb(at: Vector3, amount: float, strong: bool, killed: bool) -> void:
	if data.boss or not has_arms():
		return
	var h: float = (at.y - global_position.y) / maxf(data.height * _scale_var, 0.1)
	if h < 0.36:
		_limb_dmg.z += amount
		if not killed and not (limbs_lost & 4) and _limb_dmg.z >= data.max_health * LEG_FRACTION:
			cripple_leg()
		return
	var local: Vector3 = to_local(at)
	var i: int = _near_arm(at if absf(local.x) > body_radius() * 0.3 else _hit_from)
	if i < 0:
		return
	_limb_dmg[i] += amount * (1.0 if strong else 0.6)   # la bala desgasta; el golpe arranca
	if _limb_dmg[i] >= data.max_health * ARM_FRACTION and (strong or killed):
		sever_arm(i, killed)

## Arranca un brazo: sale volando, queda el muñón y el enemigo pega menos.
func sever_arm(i: int, silent: bool = false) -> void:
	if i < 0 or limbs_lost & (1 << i) or not has_arms():
		return
	limbs_lost |= 1 << i
	var sn: String = "L" if i == 0 else "R"
	var arm := _pivots[SHOULDER[sn]] as Node3D
	var out: Vector3 = global_basis.x.normalized() * (-1.0 if i == 0 else 1.0)
	if _hit_from != Vector3.ZERO:
		var away: Vector3 = global_position - _hit_from
		away.y = 0.0
		out = (out + away.normalized() * 0.7).normalized()
	if visible:
		if _rig != null:   # el trozo que vuela usa las piezas sueltas: que lleven el aspecto de ahora
			var loose: Material = _body_material()
			for mi: MeshInstance3D in _pieces:
				mi.material_override = loose
		PlateDebris.launch_limb(arm, global_position.y if is_on_floor() else 0.0, velocity, out)
		FX.metal_sparks(arm.global_position, out, 0.5)
		FX.gore(arm.global_position, out, true)
	arm.visible = false
	_show_stump(sn, arm)
	if not silent and not net_puppet:
		GameFeelManager.report_part_break(arm.global_position, data.role != ZombieData.Role.RUNNER)

func cripple_leg() -> void:
	limbs_lost |= 4
	var hip := _pivots.get(&"Knee_L") as Node3D
	if hip != null:
		FX.metal_sparks(hip.global_position, Vector3.UP, 0.7)
		FX.gore(hip.global_position, Vector3.UP, false)
	if not net_puppet:
		GameFeelManager.report_part_break(global_position + Vector3.UP, data.role != ZombieData.Role.RUNNER)

## Corte al rojo en el hombro.
func _show_stump(sn: String, arm: Node3D) -> void:
	if not _stumps.has(sn):
		if _stump_mesh == null:
			_stump_mesh = HullMesh.blob(Vector3.ONE, 17, 0.22)
		var m := MeshInstance3D.new()
		m.name = "Stump_" + sn
		m.mesh = _stump_mesh
		m.scale = Vector3.ONE * 0.30 * _ms
		m.material_override = _glow_mat if _glow_mat != null else _material("stump", data.color_glow, 0.7, 1.4)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visibility_range_end = Settings.enemy_view_distance()
		arm.get_parent().add_child(m)
		m.position = arm.position
		_stumps[sn] = m
	(_stumps[sn] as Node3D).visible = true

## Daño y velocidad que le quedan.
func arm_power() -> float:
	return 1.0 - ARM_LOSS * float((limbs_lost & 1) + ((limbs_lost >> 1) & 1))

func leg_speed() -> float:
	return LEG_SPEED if limbs_lost & 4 else 1.0

## Red (cliente): el anfitrión dice qué perdió.
func net_limbs(mask: int) -> void:
	for i: int in 2:
		if mask & (1 << i):
			sever_arm(i, true)
	if mask & 4 and not (limbs_lost & 4):
		cripple_leg()

## Explosión de ruptura: daña y aturde a los demás zombis (nunca al jugador).
func _break_aoe() -> void:
	FX.shockwave(global_position + Vector3.UP * 0.6, data.break_aoe_radius, data.color_glow)
	for e: Node3D in EnemyRegistry.near(get_tree(), global_position, data.break_aoe_radius).duplicate():
		if e == self or not (e is Zombie) or not is_instance_valid(e):
			continue
		var to: Vector3 = e.global_position - global_position
		if to.length() > data.break_aoe_radius:
			continue
		var dir: Vector3 = Vector3(to.x, 0.0, to.z).normalized()
		(e as Zombie).take_damage(data.break_aoe_damage, (e as Zombie).get_aim_point(), dir * 14.0 + Vector3.UP * 3.0,
			true, global_position, 2.0, data.break_aoe_damage * 0.5)

func _drop_loot(from_break: bool) -> void:
	var chain: int = GameFeelManager.current_break_chain() if from_break else 0
	if from_break:
		# Estallido de fragmentos de núcleo: pequeña recompensa inmediata en mitad de la horda.
		var shards: int = mini(2 + chain, 6) if data.role != ZombieData.Role.RUNNER else mini(1 + (chain >> 1), 3)
		for i: int in shards:
			PartPickup.spawn(global_position, PartPickup.Kind.SHARD)
	var part_chance: float = data.part_drop_chance * (1.0 if from_break else 0.25) * (1.0 + 0.2 * maxf(chain - 1, 0))
	if randf() < part_chance:
		var part: PartData = BuildManager.random_part((0.4 if data.role == ZombieData.Role.BRUTE else 0.0) + 0.1 * chain)
		if part != null:
			PartPickup.spawn(global_position, PartPickup.Kind.PART, part)
			return
	if randf() < data.core_drop_chance * (1.0 if from_break else 0.3):
		PartPickup.spawn(global_position, PartPickup.Kind.CORE)

func _from_front(source: Vector3) -> bool:
	var to := source - global_position
	to.y = 0.0
	return to.length() > 0.1 and (-global_basis.z).dot(to.normalized()) > (0.05 if data.role == ZombieData.Role.GUARD else 0.25)

func _break_plates() -> void:
	plates = 0.0
	for p: Node3D in _plate_nodes:
		if p.visible:
			FX.explosion(p.global_position, 2.0)
		p.visible = false
	if state != Z.AIRBORNE:
		_set_state(Z.STAGGER)

func _die(hit_position: Vector3) -> void:
	_set_state(Z.DEAD)
	_aim_fall()
	FX.gore(hit_position, Vector3.UP, true)
	FX.ground_stain(global_position, data.height * 0.35)
	_play(&"death", 1.0 / sqrt(_mass))
	_drop_loot(false)
	# Deja de ser enemigo YA (sin colisión ni grupo), pero colapsa 0,6 s antes de volver al pool.
	active = false
	dying = true
	killed_by_ally = GameFeelManager.ally_ctx
	remove_from_group(&"enemies")
	_shape.set_deferred("disabled", true)
	_set_overlay(false)
	_halo.visible = false
	_mark_floor()
	died.emit(self)

var _corpse_floor: float = 0.0
## Suelo bajo el cuerpo: si muere en el aire cae hasta él en vez de quedarse colgado.
func _mark_floor() -> void:
	_corpse_floor = global_position.y
	if not is_on_floor():
		var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP, global_position + Vector3.DOWN * 40.0, CollisionLayers.SCENERY)
		var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			_corpse_floor = (hit.position as Vector3).y

# =====================================================================
# Red (N1): títere en el cliente
# =====================================================================
## Sigue la posición, giro, estado y vida que manda el anfitrión y se anima igual.
func _net_step(delta: float) -> void:
	if net_target.is_empty():
		return
	var t: Dictionary = net_target
	velocity = t.vel
	var err: Vector3 = (t.pos as Vector3) - global_position
	if err.length() > 8.0:
		global_position = t.pos
		reset_physics_interpolation()
	else:
		global_position += velocity * delta + err * (1.0 - exp(-10.0 * delta))
	rotation.y = lerp_angle(rotation.y, float(t.yaw), 1.0 - exp(-14.0 * delta))
	var st: int = int(t.state)
	if st != state and st != Z.DEAD:
		_set_state(st as Z)
	else:
		_state_t += delta
	var hp: float = float(t.hp)
	if hp < _net_hp - 0.002:
		_flash()
		_flinch = 1.0
	_net_hp = hp
	_set_hurt(hp < HURT_AT)
	if not t.plates and plates > 0.0:
		_break_plates()
	_broken_t = 1.0 if t.broken else 0.0
	if int(t.get("limbs", 0)) != limbs_lost:
		net_limbs(int(t.get("limbs", 0)))
	_break = float(t.brk) * data.break_gauge
	_update_flash(delta)
	_animate(delta)
	_update_halo(delta)

## El anfitrión dejó de mandarlo: muere aquí con el mismo efecto (sin botín ni señal).
func net_kill() -> void:
	if not active:
		return
	_set_state(Z.DEAD)
	_aim_fall()
	FX.gore(get_aim_point(), Vector3.UP, true)
	FX.ground_stain(global_position, data.height * 0.35)
	_play(&"death", 1.0 / sqrt(_mass))
	active = false
	dying = true
	remove_from_group(&"enemies")
	_shape.set_deferred("disabled", true)
	_set_overlay(false)
	_halo.visible = false
	_mark_floor()

func _animate_death(delta: float) -> void:
	_state_t += delta
	var k: float = clampf(_state_t / 0.6, 0.0, 1.0)
	if _model != "":
		# Ceden las rodillas y cae hacia donde lo empujó el último golpe.
		_visual.basis = Basis(_fall_axis, 1.45 * maxf(k * k, _lying))
		_limp(1.0 - exp(-10.0 * delta))
	else:
		_visual.rotation.x = lerpf(0.0, -1.45, k * k)
	_visual.position.y = -data.height * 0.15 * k
	_visual.scale = Vector3.ONE * _scale_var * (1.0 - 0.25 * maxf(k - 0.6, 0.0) / 0.4)
	velocity.x = move_toward(velocity.x, 0.0, 30.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 30.0 * delta)
	velocity.y = maxf(velocity.y - _gravity * delta, -40.0) if global_position.y > _corpse_floor + 0.01 else 0.0
	global_position += velocity * delta
	global_position.y = maxf(global_position.y, _corpse_floor)
	if _rig != null:
		_rig.sync()
	if _state_t >= 0.75:
		deactivate()

## Destello blanco al recibir daño (sin Tweens: temporizador en el tick).
## Fogonazo del impacto sobre el cuerpo. Antes era blanco casi opaco en cada bala: con la ráfaga
## el enemigo quedaba hecho una silueta. Ahora la bala apenas lo ilumina y el golpe pesado, más.
var _flash_a: float = 0.0
func _flash(strong: bool = false) -> void:
	_flash_t = 0.1
	_flash_a = 0.42 if strong else 0.16
	_set_overlay(true)
	_flash_mat.albedo_color = Color(1.0, 0.86, 0.66, _flash_a)
	_push_flash()

func _update_flash(delta: float) -> void:
	if _flash_t <= 0.0:
		_flinch = maxf(_flinch - delta * 6.0, 0.0)
		if _broken_t > 0.0:
			# Roto: pulso naranja sobre todo el cuerpo (se lee a distancia en la horda).
			_set_overlay(true)
			_flash_mat.albedo_color = Color(1.0, 0.45, 0.1, 0.18 + 0.14 * sin(_state_t * 14.0))
			_push_flash()
		elif break_ratio() >= NEAR_BREAK and not dying:
			# A punto de romperse: parpadeo blanco-cálido corto (invita a rematar).
			_set_overlay(true)
			_flash_mat.albedo_color = Color(1.0, 0.85, 0.55, 0.06 + 0.1 * maxf(sin(_state_t * 22.0), 0.0))
			_push_flash()
		elif _overlay:
			_set_overlay(false)
		return
	_flash_t -= delta
	_flinch = maxf(_flinch - delta * 6.0, 0.0)
	_flash_mat.albedo_color.a = clampf(_flash_t / 0.1, 0.0, 1.0) * _flash_a
	_push_flash()
	if _flash_t <= 0.0:
		_set_overlay(false)

## Con el cuerpo unido el destello va en su propio material: sin una segunda pasada encima.
var _overlay: bool = false
func _push_flash() -> void:
	if _rig != null:
		_rig.hulls[0].set_shader_parameter(&"flash", _flash_mat.albedo_color if _overlay else Color(1, 1, 1, 0))

func _set_overlay(on: bool) -> void:
	if _rig != null:
		if _overlay != on:
			_overlay = on
			_push_flash()
		return
	_overlay = on
	var m: Material = _flash_mat if on else null
	if not _meshes.is_empty() and _meshes[0].material_overlay == m:
		return
	for mi: MeshInstance3D in _meshes:
		mi.material_overlay = m

# =====================================================================
# Navegación (dirección directa + separación + esquiva)
# =====================================================================
func _set_state(s: Z) -> void:
	_down = s == Z.STAGGER and (state == Z.AIRBORNE or (_down and state == Z.STAGGER))
	if s != Z.WINDUP:
		_pounce = false
	if s == Z.AIRBORNE and state != Z.AIRBORNE:
		_aim_fall()
	state = s
	_state_t = 0.0
	if _glow_mat != null:
		var e: float = 7.0 if s == Z.WINDUP else (4.0 if _broken_t > 0.0 else 2.0)
		_glow_mat.emission_energy_multiplier = e
		if e != _power:
			_power = e
			_sync_body()

func _brake(delta: float, friction: float) -> void:
	var h := Vector3(velocity.x, 0.0, velocity.z).move_toward(Vector3.ZERO, friction * delta)
	velocity.x = h.x
	velocity.z = h.z

func _face(point: Vector3, delta: float, mult: float) -> void:
	var to: Vector3 = point - global_position
	if Vector2(to.x, to.z).length() < 0.3:
		return
	rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-data.turn_speed * mult * delta))

func _target_valid() -> bool:
	return is_instance_valid(_target) and (not "alive" in _target or _target.get("alive"))

func _target_pos() -> Vector3:
	return _target.global_position if is_instance_valid(_target) else global_position

func _flat_dist() -> float:
	var tp: Vector3 = _target_pos()
	return maxf(Vector2(tp.x - global_position.x, tp.z - global_position.z).length() - _extent, 0.0)

func _nearest_player() -> Node3D:
	var best: Node3D = null
	var best_d: float = INF
	for pl: Node3D in Zombie.victims(get_tree()):
		var d: float = pl.global_position.distance_squared_to(global_position)
		if d < best_d:
			best_d = d
			best = pl
	return best

## Separación con la rejilla espacial compartida (O(vecinos), no O(n)).
func _separation() -> Vector3:
	var push := Vector3.ZERO
	var r: float = data.height * 0.7 + 1.5
	for o: Node3D in EnemyRegistry.near(get_tree(), global_position, r):
		if o == self:
			continue
		var d: Vector3 = global_position - o.global_position
		d.y = 0.0
		var l: float = d.length()
		if l > 0.01 and l < r:
			push += d / l * (1.0 - l / r)
	return push.limit_length(1.0)

## Normal del obstáculo delante (ZERO si no hay). El enjambre trepa: no rodea.
func _obstacle_normal(desired: Vector3) -> Vector3:
	if desired.length() < 0.1 or data.role == ZombieData.Role.RUNNER:
		return Vector3.ZERO
	var dir: Vector3 = desired.normalized()
	var from: Vector3 = global_position + Vector3.UP * minf(1.5, data.height * 0.3)
	var look: float = 4.0 + data.height * 0.5
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * look, CollisionLayers.SCENERY)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return Vector3.ZERO
	var n: Vector3 = hit.normal
	n.y = 0.0
	return n.normalized()

func _apply_avoid(desired: Vector3) -> Vector3:
	if _avoid_n == Vector3.ZERO or desired.length() < 0.1:
		return desired
	var dir: Vector3 = desired.normalized()
	if dir.dot(_avoid_n) > 0.2:
		return desired  # ya se aleja del obstáculo
	var tangent: Vector3 = _avoid_n.cross(Vector3.UP).normalized()
	if tangent.dot(dir) < 0.0:
		tangent = -tangent
	return (tangent + _avoid_n * 0.5).normalized() * desired.length()

func _has_line_of_sight(point: Vector3) -> bool:
	var from: Vector3 = global_position + Vector3.UP * data.height * 0.85
	if _extent > 0.0:   # el blanco es sólido: basta con ver su cara
		point = point.move_toward(Vector3(from.x, point.y, from.z), _extent + 2.0)
	var q := PhysicsRayQueryParameters3D.create(from, point + Vector3.UP * 3.0, CollisionLayers.SCENERY)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

# =====================================================================
# Cuerpo procedural (siluetas por rol) y animación
# =====================================================================
func _build() -> void:
	var h: float = data.height
	var guard: bool = data.role == ZombieData.Role.GUARD
	var brute: bool = data.role == ZombieData.Role.BRUTE
	var spitter: bool = data.role == ZombieData.Role.SPITTER
	var runner: bool = data.role == ZombieData.Role.RUNNER
	var shape := CapsuleShape3D.new()
	shape.radius = h * (0.34 if brute else 0.26)
	shape.height = maxf(h, shape.radius * 2.0 + 0.1)
	_shape = CollisionShape3D.new()
	_shape.shape = shape
	_shape.position = Vector3(0.0, h * 0.5, 0.0)
	add_child(_shape)

	var skin: Material = _skin_material()
	var bone: StandardMaterial3D = _material("bone", Color(0.62, 0.58, 0.48), 0.7, 0.0)
	_glow_mat = _material("glow", data.color_glow, 0.3, 2.0).duplicate() as StandardMaterial3D

	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)
	var s: float = h / 3.6
	if merge_enabled and MODELS.has(data.id):
		_build_model(MODELS[data.id], s)
		_finish_build()
		return
	var width: float = 1.6 if brute else (1.1 if spitter else (1.35 if guard else 0.95))
	var leg_len: float = (1.25 if brute else 1.45) * s
	for side: int in [-1, 1]:
		var sn: String = "L" if side < 0 else "R"
		var hip := _pivot(_visual, "Hip_" + sn, Vector3(0.32 * s * width * side, leg_len, 0.0))
		_flesh(hip, Vector3(0.38 * s * width, leg_len * 0.55, 0.42 * s), Vector3(0.0, -leg_len * 0.27, 0.0), skin, 1)
		var knee := _pivot(hip, "Knee_" + sn, Vector3(0.0, -leg_len * 0.55, 0.0))
		_flesh(knee, Vector3(0.3 * s * width, leg_len * 0.48, 0.34 * s), Vector3(0.0, -leg_len * 0.22, 0.06 * s), skin, 2)
		_box(knee, Vector3(0.38 * s * width, 0.16 * s, 0.62 * s), Vector3(0.0, -leg_len * 0.45, -0.12 * s), bone, false)
	var torso := _pivot(_visual, "Torso", Vector3(0.0, leg_len, 0.0))
	torso.rotation.x = _hunch()
	var torso_h: float = 1.2 * (1.15 if brute else 1.0)
	_flesh(torso, Vector3(0.9 * width, torso_h, 0.62) * s, Vector3(0.0, 0.62 * s, 0.0), skin, 3)
	# Joroba / masa dorsal (silueta)
	_flesh(torso, Vector3(0.7 * width, 0.6, 0.5) * s, Vector3(0.0, 0.95 * s, 0.28 * s), skin, 4)
	for k: int in 3:
		_box(torso, Vector3(0.62 * width, 0.06, 0.08) * s, Vector3(0.0, (0.35 + k * 0.18) * s, -0.36 * s), bone, false)
	var neck_len: float = 0.45 if spitter else 0.0
	var head := _pivot(torso, "Head", Vector3(0.0, (1.32 + neck_len) * s, (-0.12 - neck_len * 0.6) * s))
	if spitter:
		_flesh(torso, Vector3(0.2, 0.7, 0.2) * s, Vector3(0.0, 1.45 * s, -0.25 * s), skin, 5, false)
	_flesh(head, Vector3(0.42, 0.46, 0.5) * s, Vector3.ZERO, skin, 6)
	_box(head, Vector3(0.32, 0.07, 0.05) * s, Vector3(0.0, 0.04 * s, -0.26 * s), _glow_mat, false)
	_flesh(head, Vector3(0.34, 0.16, 0.24) * s, Vector3(0.0, -0.22 * s, -0.14 * s), skin, 7, false)
	for side: int in [-1, 1]:
		var sn: String = "L" if side < 0 else "R"
		# Bruto: brazo derecho gigante (lectura inmediata a distancia).
		var giant: bool = brute and side > 0
		var arm_len: float = (1.9 if giant else (1.35 if brute else 1.3)) * s
		var arm_w: float = (0.5 if giant else 0.24) * width
		var sh := _pivot(torso, "Shoulder_" + sn, Vector3(0.55 * s * width * side, 1.08 * s, 0.0))
		_flesh(sh, Vector3(arm_w, arm_len * 0.5 / s, arm_w * 1.1) * s, Vector3(0.0, -arm_len * 0.25, 0.0), skin, 8)
		var el := _pivot(sh, "Elbow_" + sn, Vector3(0.0, -arm_len * 0.5, 0.0))
		_flesh(el, Vector3(arm_w * 0.95, arm_len * 0.5 / s, arm_w) * s, Vector3(0.0, -arm_len * 0.25, 0.0), skin, 9)
		var fist: float = 0.62 if giant else 0.3
		_box(el, Vector3(fist * width, fist * 0.85, fist) * s, Vector3(0.0, -arm_len * 0.52, -0.05 * s), bone, giant)
		if giant:
			_box(sh, Vector3(0.7, 0.35, 0.7) * s * width, Vector3(0.0, 0.1 * s, 0.0), bone)
	if brute:
		# Placas óseas frontales (blindaje que hay que romper).
		for i: int in 3:
			var plate := _box(torso, Vector3(1.0 * width, 0.36, 0.14) * s, Vector3(0.0, (0.3 + i * 0.38) * s, -0.42 * s), bone)
			_plate_nodes.append(plate)
		var helm := _box(head, Vector3(0.52, 0.22, 0.54) * s, Vector3(0.0, 0.22 * s, -0.05 * s), bone, false)
		_plate_nodes.append(helm)
	if guard:
		# Muro de chatarra al frente: chapa, costillas y mirilla encendida (hay que rodearlo).
		var wall := _box(torso, Vector3(2.5, 3.1, 0.22) * s, Vector3(0.0, -0.05 * s, -1.05 * s), _material("scrap", Color(0.36, 0.38, 0.46), 0.6, 0.22))
		wall.rotation.x = -_hunch()
		for sd: float in [-1.0, 1.0]:
			_box(wall, Vector3(0.2, 3.2, 0.2) * s, Vector3(0.95 * sd, 0.0, -0.16) * s, bone, false)
		_box(wall, Vector3(2.5, 0.22, 0.2) * s, Vector3(0.0, -0.7, -0.16) * s, bone, false)
		_box(wall, Vector3(1.1, 0.16, 0.1) * s, Vector3(0.0, 0.85, -0.14) * s, _glow_mat, false)
		_plate_nodes.append(wall)
	if spitter:
		# Saco de ácido hinchado y brillante en el pecho (punto débil visible).
		_sac = _box(torso, Vector3(0.85, 0.75, 0.6) * s, Vector3(0.0, 0.45 * s, -0.42 * s), _glow_mat, false)
	if runner:
		_runner_detail(torso, s, bone)
	# Etapa Modelos M1: piezas estáticas fusionadas por pivote (piel + hueso en una
	# sola superficie con el material de piel fusionado). Placas y saco quedan sueltos.
	if merge_enabled:
		MeshMerge.merge_tree(_visual, _role_of, _skin_merged_material(), _keep_piece, "z_" + String(data.id))
	_finish_build()

## Alcance de dibujo, halo de aturdimiento, destello y voz: igual para todos los cuerpos.
func _finish_build() -> void:
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_mat.albedo_color = Color(1, 1, 1, 0)
	for n: Node in ([_rig] if _rig != null else _visual.find_children("*", "MeshInstance3D", true, false)):
		var mi := n as MeshInstance3D
		mi.visibility_range_end = Settings.enemy_view_distance()
		mi.visibility_range_end_margin = 10.0
		_meshes.append(mi)
	if not Settings.changed.is_connected(_sync_view):
		Settings.changed.connect(_sync_view)
	_build_halo()
	_voice = AudioStreamPlayer3D.new()
	_voice.bus = &"SFX"
	_voice.unit_size = 12.0
	_voice.max_distance = 200.0
	_voice.max_polyphony = 2
	add_child(_voice)

## La distancia de dibujo sigue a la calidad elegida, sin reiniciar la escena.
func _sync_view() -> void:
	var d: float = Settings.enemy_view_distance()
	for mi: MeshInstance3D in _meshes:
		if is_instance_valid(mi) and mi.visibility_range_end != d:
			mi.visibility_range_end = d

## Anillo sobre la cabeza: blanco = aturdido, naranja = ROTO (BREAK). Un nodo por
## zombi del pool, malla y 2 materiales compartidos por todos.
func _build_halo() -> void:
	if _halo_mesh == null:
		_halo_mesh = TorusMesh.new()
		_halo_mesh.inner_radius = 0.75
		_halo_mesh.outer_radius = 1.0
		_halo_mesh.rings = 16
		_halo_mesh.ring_segments = 4
		for key: String in ["stun", "broken"]:
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			m.albedo_color = Color(1.0, 0.95, 0.75) if key == "stun" else Color(1.0, 0.5, 0.12)
			_halo_mats[key] = m
	_halo = MeshInstance3D.new()
	_halo.mesh = _halo_mesh
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_halo.scale = Vector3(1.0, 0.25, 1.0) * data.height * 0.18
	_halo.position = Vector3(0.0, data.height * 1.08, 0.0)
	_halo.visible = false
	add_child(_halo)

func _update_halo(delta: float) -> void:
	# En horda solo se marcan los que importan: rotos (todos) y aturdidos que no
	# sean enjambre (cientos de anillos blancos serían ruido visual).
	var stunned: bool = (state == Z.STAGGER or state == Z.AIRBORNE) and data.role != ZombieData.Role.RUNNER
	var show: bool = stunned or _broken_t > 0.0
	_halo.visible = show
	if show:
		_halo.material_override = _halo_mats["broken" if _broken_t > 0.0 else "stun"]
		_halo.rotation.y += delta * (9.0 if _broken_t > 0.0 else 5.0)

func _hunch() -> float:
	match data.role:
		ZombieData.Role.RUNNER:
			return deg_to_rad(-38.0)
		ZombieData.Role.BRUTE:
			return deg_to_rad(-18.0)
	return deg_to_rad(-12.0)

# =====================================================================
# Cuerpo modelado en Blender
# =====================================================================
## Mallas y pivotes de un .glb: se leen una vez y las comparte todo el pool.
static func _model_parts(model: String) -> Array:
	if not _model_cache.has(model):
		var root: Node = (load("res://art/models/enemies/%s.glb" % model) as PackedScene).instantiate()
		var list: Array = []
		for n: Node in root.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			var up: Node = mi.get_parent()
			list.append({"name": String(mi.name), "parent": String(up.name) if up is MeshInstance3D else "", "pos": mi.position, "mesh": mi.mesh})
		root.free()
		_model_cache[model] = list
	return _model_cache[model]

## Los pivotes van en metros y sin escala (el Coloso cuelga de ellos sus partes); la malla, escalada.
var _rig: RigMesh   # el cuerpo entero en una malla; las piezas sueltas quedan fuera del dibujo
var _pieces: Array[MeshInstance3D] = []
func _build_model(model: String, s: float) -> void:
	_model = model
	s *= float(STANCE[model].size)
	_ms = s
	for d: Dictionary in _model_parts(model):
		var up: Node3D = _pivots[StringName(d.parent)] if d.parent != "" else _visual
		var plate: bool = String(d.name).begins_with("Plate_")
		var mi := MeshInstance3D.new()
		mi.mesh = d.mesh
		mi.scale = Vector3.ONE * s
		if plate:
			mi.name = d.name
			mi.position = (d.pos as Vector3) * s
			up.add_child(mi)
			_plate_nodes.append(mi)
			if d.name == "Plate_wall":
				_wall = mi
		else:
			_pivot(up, d.name, (d.pos as Vector3) * s).add_child(mi)
			mi.name = "Body"
		mi.material_override = _body_material()
		if d.name == "Sac":
			_sac = _pivots[&"Sac"]
		if d.name == "Jaw" or d.name == "Sac":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_pieces.append(mi)
	if not RigMesh.enabled:
		_body_meshes = _pieces
		return
	if not data.boss:   # se mueven con la raíz, que sí se interpola: 30 nodos menos por cuerpo
		for c: Node in _visual.get_children():
			c.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var b: float = data.height * 1.6
	_rig = RigMesh.build(_visual, _pieces, AABB(Vector3(-b, -b, -b), Vector3(b, b, b) * 2.0), load("res://art/models/enemies/%s_rig.res" % model) as ArrayMesh, _body_material() as ShaderMaterial)
	_rig.set_physics_process(false)   # lo copia quien lo anima, al ritmo de la distancia
	_body_meshes = [_rig]

## Materiales compartidos por tipo: sano o malherido, con el brillo normal, cargando o roto.
func _body_material() -> Material:
	var k := Vector3i(data.id.hash(), int(_wounded), int(_power))
	if _skin_cache.has(k):
		return _skin_cache[k]
	var m := ShaderMaterial.new()
	m.shader = load("res://art/zombie/enemy_body.gdshader")
	m.set_shader_parameter(&"skin", data.color_skin)
	m.set_shader_parameter(&"flesh", data.color_flesh)
	m.set_shader_parameter(&"glow", data.color_glow)
	m.set_shader_parameter(&"paint", data.color_paint)
	m.set_shader_parameter(&"hurt", 1.0 if _wounded else 0.0)
	m.set_shader_parameter(&"detail", sqrt(_ms))
	m.set_shader_parameter(&"relief", _ms)
	m.set_shader_parameter(&"power", _power)
	_skin_cache[k] = m
	return m

func _set_hurt(on: bool) -> void:
	if on != _wounded:
		_wounded = on
		_sync_body()

func _sync_body() -> void:
	if _body_meshes.is_empty():
		return
	if _rig != null:   # material propio (lleva su postura): basta con tocarlo
		_rig.hulls[0].set_shader_parameter(&"hurt", 1.0 if _wounded else 0.0)
		_rig.hulls[0].set_shader_parameter(&"power", _power)
		return
	var m: Material = _body_material()
	for mi: MeshInstance3D in _body_meshes:
		mi.material_override = m

## Eje para caer alejándose del último golpe (sin dato: de frente).
func _aim_fall() -> void:
	var d := Vector3.ZERO
	if _hit_from != Vector3.ZERO:
		d = global_basis.inverse() * (global_position - _hit_from)
	d.y = 0.0
	_fall_axis = Vector3.UP.cross(d.normalized()) if d.length() > 0.5 else Vector3.LEFT

func _limp(k: float) -> void:
	for sn: String in ["L", "R"]:
		_rx(HIP[sn], 0.9 if sn == "L" else 0.5, k)
		_rx(KNEE[sn], -1.5, k)
		_rx(SHOULDER[sn], 0.5, k)
		_rx(ELBOW[sn], 0.3, k)
	_rx(&"Head", -0.5, k)
	_rx(&"Jaw", -0.7, k)

## Marcha con piernas flexionadas: el pie de apoyo siempre toca el suelo y el cuerpo sube y baja con él.
func _animate_model(delta: float) -> void:
	var st: Dictionary = STANCE[_model]
	var heavy: bool = HEAVY.has(_model)
	var hs: float = Vector2(velocity.x, velocity.z).length()
	var ratio: float = clampf(hs / maxf(data.move_speed, 1.0), 0.0, 1.3)
	_phase += hs / (data.height * 0.9) * TAU * 0.5 * delta
	var limp: bool = state == Z.STAGGER or state == Z.AIRBORNE
	var k: float = 1.0 - exp(-(9.0 if heavy else 15.0) * delta)
	var fast: float = 1.0 - exp(-24.0 * delta) if state == Z.RECOVER else k   # el golpe baja de un tirón
	var sw: float = sin(_phase)
	var ln: Vector3 = st.len
	var reach: float = 0.0
	for side: int in [-1, 1]:
		var sn: String = "L" if side < 0 else "R"
		var ph: float = _phase if side < 0 else _phase + PI
		# Cojea: la pierna izquierda da el paso corto y arrastra el pie.
		var gait: float = ratio * (0.35 if side < 0 and limbs_lost & 4 else (0.72 if side < 0 and (heavy or _wounded) else 1.0))
		var hip: float = float(st.hip) + sin(ph) * float(st.stride) * gait
		var knee: float = float(st.knee) - maxf(cos(ph), 0.0) * float(st.lift) * gait
		var foot: float = float(st.foot) - maxf(-sin(ph), 0.0) * 0.45 * gait
		if _down and _lying > 0.35:   # tendido: piernas flojas, una más recogida
			hip = 0.55 + 0.25 * side
			knee = -0.9 - 0.3 * side
			foot = -0.2
		elif state == Z.LEAP or state == Z.AIRBORNE:
			hip = 1.1 + 0.25 * side
			knee = -1.7
			foot = -0.3
		elif state == Z.WINDUP and _pounce:   # se agazapa
			hip += 0.55
			knee -= 1.05
		elif state == Z.WINDUP:
			hip += 0.22
			knee -= 0.40
		_rx(HIP[sn], hip, k)
		_rx(KNEE[sn], knee, k)
		var a: float = (_pivots[HIP[sn]] as Node3D).rotation.x
		var b: float = a + (_pivots[KNEE[sn]] as Node3D).rotation.x
		var ankle := _pivots.get(ANKLE[sn]) as Node3D
		var down: float = ln.z * cos(foot)
		if ankle != null:
			ankle.rotation.x = foot - b
		else:   # apoya la punta o el talón, el que quede más abajo
			foot = b + float(st.foot)
			down = ln.z * cos(foot) + maxf(-0.46 * sin(foot), 0.18 * sin(foot))
		reach = maxf(reach, ln.x * cos(a) + ln.y * cos(b) + down)
	if state != Z.AIRBORNE and not _down:
		_visual.position.y = (reach * _ms - (_pivots[&"Hip_L"] as Node3D).position.y) * _scale_var
	# Brazos: [hombro izq., codo izq., hombro der., codo der.]
	var arms := Vector4(0.45, 0.55, 0.30, 0.30) if heavy else Vector4(1.05, 0.55, 0.95, 0.65)
	var push: float = 0.28 if heavy else 0.55
	var lean: float = -0.30 if heavy else -0.72 - 0.12 * ratio
	var jaw: float = 0.18 + 0.08 * sin(_state_t * 5.0)
	match state:
		Z.WINDUP:
			arms = Vector4(0.9, 0.9, 2.75, 0.55) if heavy else Vector4(2.5, 0.9, 2.2, 1.1)
			lean = 0.12 if heavy else (-1.05 if _pounce else -0.35)
			push = 0.0
			jaw = 0.75
		Z.RECOVER:
			arms = Vector4(0.3, 0.3, 0.75, 0.05) if heavy else Vector4(0.7, 0.15, 0.5, 0.25)
			lean = -0.72 if heavy else -1.0
			push = 0.0
		Z.LEAP:
			arms = Vector4(2.3, 0.5, 2.1, 0.6)
			lean = -0.9
			jaw = 0.8
		Z.STAGGER, Z.AIRBORNE:
			var f: float = sin(_state_t * 8.0) * 0.25
			arms = Vector4(0.2 + f, 0.5, 0.25 - f, 0.35)
			lean = 0.22
			jaw = 0.55
	var look: float = 0.0   # cabeceo extra
	match _model:
		"spitter":
			arms = Vector4(0.30, 0.55, 0.25, 0.70)
			push = 0.35
			lean = -0.26
			if state == Z.WINDUP:   # se echa atrás, hincha el saco y abre la boca
				arms = Vector4(-0.35, 0.9, -0.30, 1.0)
				lean = 0.20
				look = 0.25
				jaw = 0.85
			elif state == Z.RECOVER:
				arms = Vector4(-0.6, 0.3, -0.5, 0.4)
				lean = -0.72
				jaw = 0.95
			elif limp:
				arms = Vector4(0.2, 0.4, 0.1, 0.5)
				lean = 0.25
		"guard":
			_wall_push = lerpf(_wall_push, 0.24 if state == Z.WINDUP else (-0.34 if state == Z.RECOVER else 0.0), fast)
			if _wall != null and _wall.visible:
				var grip := WALL_GRIP - Vector2(0.0, _wall_push)
				var bend: float = PI - 2.0 * asin(clampf(grip.length() * 0.5 / WALL_ARM, 0.0, 1.0))
				var up: float = atan2(grip.y, grip.x) - bend * 0.5
				arms = Vector4(up, bend, up, bend)
				push = 0.0
				lean = 0.06 if state == Z.WINDUP else (-0.42 if state == Z.RECOVER else -0.16)
	var tuned: Array = _tune_pose([arms, lean, jaw, push, look])
	arms = tuned[0]
	lean = tuned[1]
	jaw = tuned[2]
	push = tuned[3]
	look = tuned[4]
	lean += _flinch * (0.18 if heavy else 0.35)
	_rx(&"Shoulder_L", arms.x - sw * push * ratio, fast)
	_rx(&"Elbow_L", arms.y, fast)
	_rx(&"Shoulder_R", arms.z + sw * push * ratio * (0.5 if heavy else 1.0), fast)
	_rx(&"Elbow_R", arms.w, fast)
	var torso := _pivots[&"Torso"] as Node3D
	torso.rotation.x = lerpf(torso.rotation.x, lean, fast)
	torso.rotation.y = lerpf(torso.rotation.y, sw * 0.16 * ratio + (0.35 if heavy and state == Z.WINDUP else 0.0), k)
	# El peso se va al pie de apoyo; el Blindado, además, cuelga hacia su brazo.
	torso.rotation.z = lerpf(torso.rotation.z, cos(_phase) * (0.10 if heavy else 0.05) * ratio - (0.07 if heavy else 0.0), k)
	var head := _pivots[&"Head"] as Node3D
	head.rotation.x = lerpf(head.rotation.x, -0.25 if limp else look - torso.rotation.x * 0.85, k)
	head.rotation.z = lerpf(head.rotation.z, 0.5 if limp else sin(_phase * 0.5 + _state_t * 1.3) * 0.12, k)
	head.rotation.y = -torso.rotation.y
	_rx(&"Jaw", -jaw, k)
	if _wall != null and _wall.visible:   # el muro queda a plomo aunque el cuerpo se incline
		_wall.rotation = Vector3(-torso.rotation.x, -torso.rotation.y, -torso.rotation.z)
		_wall.position = Vector3(0.0, 0.44, -0.98 + _wall_push) * _ms
	if _sac != null and _sac.visible:
		_sac.scale = Vector3.ONE * (1.0 + sin(_state_t * (12.0 if state == Z.WINDUP else 4.0)) * 0.05 + (0.12 if state == Z.WINDUP else 0.0))
	_lay_down(delta)
	if _rig != null:
		_rig.sync()

## Derribo: se inclina hacia donde lo empujaron, queda tendido y se levanta en los últimos 0,4 s.
func _lay_down(delta: float) -> void:
	var goal: float = 0.0
	if state == Z.AIRBORNE:
		goal = 0.65
	elif _down and _state_t < DOWN_TIME - 0.4:
		goal = 1.0
	if goal == 0.0 and _lying == 0.0:
		return
	_lying = move_toward(_lying, goal, delta * (5.0 if goal > _lying else 2.8))
	if _down or state == Z.AIRBORNE:
		_visual.position.y = data.height * 0.10 * _lying
	_visual.basis = Basis(_fall_axis, 1.42 * smoothstep(0.0, 1.0, _lying)).scaled(Vector3.ONE * _scale_var)

## Retoque de la postura por tipo: [brazos, inclinación, mandíbula, vaivén, cabeceo]. Lo usa el Coloso.
func _tune_pose(p: Array) -> Array:
	return p

func _animate(delta: float) -> void:
	if _model != "":
		_animate_model(delta)
		return
	var hs: float = Vector2(velocity.x, velocity.z).length()
	var ratio: float = clampf(hs / maxf(data.move_speed, 1.0), 0.0, 1.4)
	_phase += hs / (data.height * 0.9) * TAU * 0.5 * delta
	var sw: float = sin(_phase) * 0.6 * ratio
	var k: float = 1.0 - exp(-14.0 * delta)
	_rx(&"Hip_L", sw, k)
	_rx(&"Hip_R", -sw, k)
	_rx(&"Knee_L", -maxf(0.0, cos(_phase)) * 0.8 * ratio, k)
	_rx(&"Knee_R", -maxf(0.0, -cos(_phase)) * 0.8 * ratio, k)
	var reach: float = 1.25 + sin(_phase * 0.5) * 0.15
	if data.role == ZombieData.Role.RUNNER:
		reach = 1.6 + sin(_phase) * 0.25  # brazos por delante, a la carrera
	var arms: float = reach
	match state:
		Z.WINDUP:
			arms = 2.6 if data.role != ZombieData.Role.SPITTER else 0.4
		Z.LEAP:
			arms = 2.0
		Z.STAGGER, Z.AIRBORNE:
			arms = 0.3 + sin(_state_t * 9.0) * 0.4
		Z.RECOVER:
			arms = 0.6
	_rx(&"Shoulder_L", arms + sw * 0.3, k)
	_rx(&"Shoulder_R", (arms * (1.15 if data.role == ZombieData.Role.BRUTE else 1.0)) - sw * 0.3, k)
	var torso := _pivots.get(&"Torso") as Node3D
	if torso != null:
		var hunch: float = _hunch()
		if state == Z.STAGGER or state == Z.AIRBORNE:
			hunch = deg_to_rad(18.0)
		elif state == Z.WINDUP and data.role == ZombieData.Role.SPITTER:
			hunch = deg_to_rad(14.0)
		elif state == Z.WINDUP and data.role == ZombieData.Role.BRUTE:
			hunch = deg_to_rad(8.0)
		hunch += _flinch * 0.35  # retroceso al recibir golpe
		torso.rotation.x = lerpf(torso.rotation.x, hunch, k)
		torso.rotation.z = sin(_phase) * 0.08 * ratio
	var head := _pivots.get(&"Head") as Node3D
	if head != null:
		head.rotation.z = sin(_phase * 1.7) * 0.2
	if _sac != null and _sac.visible:
		var pulse: float = 1.0 + sin(_state_t * (12.0 if state == Z.WINDUP else 4.0)) * 0.08
		_sac.scale = Vector3(pulse, pulse, pulse)
	if state == Z.AIRBORNE:
		_visual.rotation.x = lerpf(_visual.rotation.x, 0.6, k)
	elif _visual.rotation.x != 0.0:
		_visual.rotation.x = lerpf(_visual.rotation.x, 0.0, k)

func _rx(n: StringName, a: float, k: float) -> void:
	var p := _pivots.get(n) as Node3D
	if p != null:
		p.rotation.x = lerpf(p.rotation.x, a, k)

func _pivot(parent: Node3D, n: String, pos: Vector3) -> Node3D:
	var p := Node3D.new()
	p.name = n
	p.position = pos
	parent.add_child(p)
	_pivots[StringName(n)] = p
	return p

## Pieza biselada con malla compartida (BevelMesh la cachea por tamaño).
func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = BevelMesh.box(size)
	mi.position = pos
	mi.material_override = mat
	if not shadow or size.length() < 0.6 * data.height / 3.6:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

## Etapa Modelos: el runner (piloto) usa volúmenes orgánicos en vez de cajas.
func _flesh(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, seed_value: int, shadow: bool = true) -> MeshInstance3D:
	var mi := _box(parent, size, pos, mat, shadow)
	if data.role == ZombieData.Role.RUNNER:
		mi.mesh = HullMesh.blob(size * 1.12, seed_value, 0.14)
	return mi

## Runner: cresta de púas óseas en la espalda y garras largas (silueta de depredador).
func _runner_detail(torso: Node3D, s: float, bone: Material) -> void:
	for i: int in 4:
		var spike := _box(torso, Vector3(0.06, 0.22, 0.12) * s, Vector3(0.0, (0.55 + 0.17 * float(i)) * s, (0.5 - 0.04 * float(i)) * s), bone, false)
		spike.mesh = HullMesh.shaped(Vector3(0.07, 0.24, 0.14) * s, {"top": Vector2(0.15, 0.2), "shift": Vector2(0.0, 0.06 * s)})
		spike.rotation_degrees.x = 30.0
	for sn: String in ["L", "R"]:
		var el := _pivots.get(ELBOW[sn]) as Node3D
		if el == null:
			continue
		var arm_len: float = 1.3 * s
		for c: int in 3:
			var claw := _box(el, Vector3(0.04, 0.2, 0.06) * s, Vector3((-0.07 + 0.07 * float(c)) * s, -arm_len * 0.52 - 0.18 * s, -0.12 * s), bone, false)
			claw.mesh = HullMesh.shaped(Vector3(0.05, 0.26, 0.07) * s, {"bottom": Vector2(0.15, 0.2), "shift": Vector2(0.0, -0.02 * s)})
			claw.rotation_degrees.x = 25.0

static var merge_enabled: bool = true

func _role_of(mat: Material) -> int:
	if mat == _skin_material():
		return 0
	if mat == _material("bone", Color(0.62, 0.58, 0.48), 0.7, 0.0):
		return 1
	return -1

func _keep_piece(mi: MeshInstance3D) -> bool:
	return _plate_nodes.has(mi) or mi == _sac

## Variante de la piel para piezas fusionadas: CUSTOM0 = posición local + (0 piel · 1 hueso).
func _skin_merged_material() -> Material:
	var k: String = String(data.id) + "_merged"
	if _skin_cache.has(k):
		return _skin_cache[k]
	var m := (_skin_material() as ShaderMaterial).duplicate() as ShaderMaterial
	m.set_shader_parameter(&"merged", true)
	_skin_cache[k] = m
	return m

func _skin_material() -> Material:
	if _skin_cache.has(data.id):
		return _skin_cache[data.id]
	var m := ShaderMaterial.new()
	m.shader = load("res://art/zombie/zombie_skin.gdshader")
	m.set_shader_parameter(&"skin", data.color_skin)
	m.set_shader_parameter(&"flesh", data.color_flesh)
	m.set_shader_parameter(&"glow", data.color_glow)
	m.set_shader_parameter(&"flesh_amount", 0.45 if data.role == ZombieData.Role.SPITTER else 0.28)
	m.set_shader_parameter(&"rim_amount", {ZombieData.Role.RUNNER: 0.4, ZombieData.Role.SPITTER: 0.6, ZombieData.Role.BRUTE: 0.7}.get(data.role, 0.6))
	_skin_cache[data.id] = m
	return m

func _material(key: String, color: Color, rough: float, emission: float) -> StandardMaterial3D:
	var k: String = "%s_%s" % [data.id, key]
	if _mat_cache.has(k):
		return _mat_cache[k]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = 0.0
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	_mat_cache[k] = m
	return m

func _load_streams() -> void:
	if not _streams.is_empty():
		return
	for k: String in ["groan", "hit", "death"]:
		var list: Array[AudioStream] = []
		for i: int in MechaAudio.MAX_VARIANTS:
			var path: String = "res://audio/sfx/SFX_Zombie%s%s.wav" % [k.capitalize(), "" if i == 0 else "_%d" % (i + 1)]
			if not ResourceLoader.exists(path):
				break
			list.append(load(path))
		if not list.is_empty():
			_streams[k] = list

## Separación mínima (ms) entre voces iguales de toda la horda.
const VOICE_GAP: Dictionary = {&"groan": 140, &"hit": 60, &"death": 50}

func _play(kind: StringName, pitch: float) -> void:
	var list: Array = _streams.get(String(kind), [])
	if list.is_empty() or _voice == null:
		return
	var s: AudioStream = list[MechaAudio.rng.randi() % list.size()]
	if not MechaAudio.take_voice(StringName("z_" + String(kind)), VOICE_GAP.get(kind, 60), s.get_length()):
		return
	_voice.stream = s
	_voice.pitch_scale = pitch * MechaAudio.rng.randf_range(0.9, 1.1) / sqrt(_mass)
	_voice.play()
