class_name AllyPilot
extends Node
## IA de un mecha aliado. Decide 5 veces por segundo; en cada tick solo orienta y mueve.
##   · Escolta: no se aleja del jugador; si queda muy lejos, se reincorpora a su lado.
##   · Blanco: el enemigo más cercano a él y al jugador; en el jefe prefiere las partes.
##   · Rol MELEE (SR-5): se acerca y encadena espada. Rol GUNNER (M-9): mantiene distancia,
##     ráfaga con control de temperatura, cañón y salva.

enum Role { MELEE, GUNNER }

const THINK_S: float = 0.2
const LEASH: float = 60.0
const REJOIN: float = 130.0

var mecha: MechaController
var leader: MechaController
var input: AllyInput
var role: Role = Role.GUNNER
var offset: Vector3 = Vector3(12.0, 0.0, 6.0)
var target: Node3D

var _t: float = 0.0
var _goal: Vector3 = Vector3.ZERO
var _stuck_t: float = 0.0
var _last_pos: Vector3 = Vector3.ZERO
var _side: float = 1.0
var _melee_t: float = 0.0
var _salvo_t: float = 6.0
var _cool: bool = false

func _physics_process(delta: float) -> void:
	if mecha == null or leader == null or not is_instance_valid(leader):
		return
	# Reaparece junto al jugador, no en el punto inicial del mapa.
	mecha._spawn_transform = Transform3D(Basis(Vector3.UP, leader.facing_yaw), _beside())
	if not mecha.alive:
		input.release_all()
		target = null
		return
	_t -= delta
	_salvo_t -= delta
	_melee_t -= delta
	if _t <= 0.0:
		_t = THINK_S
		_think()
	_steer(delta)
	_fight()

func _beside() -> Vector3:
	var p: Vector3 = leader.global_position + Basis(Vector3.UP, leader.facing_yaw) * offset
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 12.0, p + Vector3.DOWN * 60.0, CollisionLayers.SCENERY)
	var hit: Dictionary = mecha.get_world_3d().direct_space_state.intersect_ray(q)
	return (hit.position + Vector3.UP * 0.5) if not hit.is_empty() else leader.global_position + Vector3.UP * 2.0

func _think() -> void:
	var here: Vector3 = mecha.global_position
	if here.distance_to(leader.global_position) > REJOIN or here.y < -20.0:
		mecha.global_position = _beside()
		mecha.velocity = Vector3.ZERO
		mecha.reset_physics_interpolation()
		return
	target = _pick_target()
	if target == null or here.distance_to(leader.global_position) > LEASH:
		_goal = _beside()
		if here.distance_to(leader.global_position) > LEASH:
			target = null
		return
	var tp: Vector3 = target.global_position
	var away := Vector3(here.x - tp.x, 0.0, here.z - tp.z)
	var d: float = away.length()
	away = away / maxf(d, 0.01)
	var want: float = 5.5 if role == Role.MELEE else 32.0
	if target is BossPart:
		want += 5.0
	if role == Role.GUNNER and absf(d - want) < 8.0:
		_goal = here + away.cross(Vector3.UP) * _side * 8.0   # rodea en vez de quedarse quieto
	else:
		_goal = tp + away * want

func _pick_target() -> Node3D:
	var best: Node3D = null
	var best_s: float = INF
	for e: Node3D in EnemyRegistry.all(get_tree()):
		if not is_instance_valid(e) or (e.has_method(&"is_targetable") and not e.call(&"is_targetable")):
			continue
		var s: float = e.global_position.distance_to(mecha.global_position) + 0.6 * e.global_position.distance_to(leader.global_position)
		if e is BossPart:
			s -= 25.0
		if e == target:
			s -= 10.0   # sin cambiar de blanco a cada rato
		if s < best_s and s < 190.0:
			best_s = s
			best = e
	return best

func _steer(delta: float) -> void:
	var here: Vector3 = mecha.global_position
	var rig: CameraRig = mecha.camera_rig
	var look: Vector3 = (target.call(&"get_aim_point") if target.has_method(&"get_aim_point") else target.global_position) if is_instance_valid(target) else _goal + Vector3.UP * 5.0
	var o: Vector3 = here + Vector3.UP * 7.0
	var to: Vector3 = look - o
	var k: float = 1.0 - exp(-8.0 * delta)
	rig.yaw = lerp_angle(rig.yaw, atan2(-to.x, -to.z), k)
	rig.pitch = lerpf(rig.pitch, clampf(atan2(to.y, Vector2(to.x, to.z).length()), -1.0, 1.0), k)
	var go := Vector3(_goal.x - here.x, 0.0, _goal.z - here.z)
	var dist: float = go.length()
	if dist < 3.0:
		input.move = Vector2.ZERO
		input.hold(&"sprint", false)
		_stuck_t = 0.0
		return
	var dir: Vector3 = go / dist
	# Atascado contra un edificio: rodea por un lado y salta.
	if here.distance_to(_last_pos) < 2.0 * delta:
		_stuck_t += delta
	else:
		_stuck_t = maxf(_stuck_t - delta * 0.5, 0.0)
	_last_pos = here
	if _stuck_t > 0.4:
		dir = dir.rotated(Vector3.UP, 1.3 * _side)
		if _stuck_t > 1.2:
			input.tap(&"jump_ascend")
			_side = -_side
			_stuck_t = 0.0
	var local: Vector3 = rig.get_yaw_basis().inverse() * dir
	input.move = Vector2(local.x, local.z).limit_length(1.0)
	input.hold(&"sprint", dist > 35.0)

func _fight() -> void:
	var ws := mecha.get_node_or_null("WeaponSystem") as WeaponSystem
	if not is_instance_valid(target) or ws == null:
		input.hold(&"fire_primary", false)
		return
	var d: float = target.global_position.distance_to(mecha.global_position)
	# E19: de cerca saca la espada; al alejarse vuelve a las armas (con margen para no alternar).
	var close: float = 15.0 if target is BossPart else 9.0
	var l: Loadout = mecha.loadout
	if role == Role.MELEE and l != null and d < close:
		l.set_loadout(Loadout.Set.BLADE)
	elif l != null and d > close + 7.0:
		l.set_loadout(Loadout.Set.GUNS)
	if role == Role.MELEE and d < close:
		input.hold(&"fire_primary", false)
		if _melee_t <= 0.0:
			_melee_t = 0.32
			input.tap(&"melee")
		return
	# Temperatura: suelta el gatillo antes de sobrecalentar.
	if ws.heat > 70.0:
		_cool = true
	elif ws.heat < 30.0:
		_cool = false
	var aimed: bool = ws.target != null
	input.hold(&"fire_primary", aimed and not _cool and d < 90.0)
	if role == Role.GUNNER and aimed and _salvo_t <= 0.0 and ws.heat < 40.0:
		_salvo_t = 11.0
		input.tap(&"salvo")
	elif aimed and _salvo_t > 1.0 and _salvo_t < 1.0 + THINK_S and ws.heat < 55.0:
		input.tap(&"fire_secondary")
