class_name SquadController
extends Node
## Escuadra aliada (solo partida local). Crea y retira los mechas aliados y marca con
## GameFeelManager.ally_ctx todo lo que hacen: sus golpes no congelan el tiempo, no sacuden
## la cámara, no muestran números y sus bajas no cuentan en las métricas del jugador.
## Las piezas de cada aliado corren entre BEGIN y END (process_physics_priority), después
## del jugador, los zombis y los proyectiles.

const GV3_SCENE: String = "res://scenes/mecha/GV3.tscn"
const MAX_ALLIES: int = 2
## Chasis fijos por rol; si el jugador usa uno, entra el siguiente de la lista.
const ROSTER: Array = [
	[AllyPilot.Role.MELEE, [&"sr5", &"kage_pyro", &"ignis01"], Vector3(-13.0, 0.0, 7.0)],
	[AllyPilot.Role.GUNNER, [&"m9_valkyr", &"titan_v", &"titan01"], Vector3(13.0, 0.0, 9.0)],
]
const PRIO_BEGIN: int = 20
const PRIO_ALLY: int = 21
const PRIO_END: int = 22

class Edge extends Node:
	var on: bool
	func _physics_process(_d: float) -> void:
		GameFeelManager.ally_ctx = on

var leader: MechaController
var allies: Array[MechaController] = []

func _ready() -> void:
	name = "Squad"
	for on: bool in [true, false]:
		var e := Edge.new()
		e.on = on
		e.process_physics_priority = PRIO_BEGIN if on else PRIO_END
		add_child(e)

func _exit_tree() -> void:
	GameFeelManager.ally_ctx = false

## Ajusta la cantidad de aliados (0..2). Crea de a uno por cuadro para no dar un tirón.
func set_count(n: int) -> void:
	n = clampi(n, 0, MAX_ALLIES) if not NetSession.is_online() else 0
	while allies.size() > n:
		var m: MechaController = allies.pop_back()
		if is_instance_valid(m):
			m.queue_free()
	while allies.size() < n and leader != null:
		allies.append(_spawn(allies.size()))
		await get_tree().process_frame
		if not is_inside_tree():
			return

func chassis_for(i: int) -> ChassisData:
	var mine: StringName = leader.chassis.id if leader != null and leader.chassis != null else &""
	for id: StringName in ROSTER[i][1]:
		if id != mine:
			return load("res://data/chassis/%s.tres" % id) as ChassisData
	return null

func _spawn(i: int) -> MechaController:
	var m := (load(GV3_SCENE) as PackedScene).instantiate() as MechaController
	m.name = "Ally%d" % (i + 1)
	m.remove_from_group(&"player")
	m.add_to_group(&"allies")
	m.is_ai = true
	m.player_index = 10 + i
	var inp := AllyInput.new(10 + i)
	m.input = inp
	var rig := m.get_node("CameraRig") as CameraRig
	rig.remote_control = true
	(m.get_node("CameraRig/Pitch/SpringArm3D/Camera3D") as Camera3D).current = false
	m.process_physics_priority = PRIO_ALLY
	for c: Node in m.get_children():
		c.process_physics_priority = PRIO_ALLY
	var off: Vector3 = ROSTER[i][2]
	m.transform = Transform3D(Basis(Vector3.UP, leader.facing_yaw), leader.global_position + Basis(Vector3.UP, leader.facing_yaw) * off + Vector3.UP * 0.5)
	get_parent().add_child(m)
	m.apply_chassis(chassis_for(i))
	var pilot := AllyPilot.new()
	pilot.name = "Pilot"
	pilot.mecha = m
	pilot.leader = leader
	pilot.input = inp
	pilot.role = ROSTER[i][0]
	pilot.offset = off
	pilot.process_physics_priority = PRIO_BEGIN   # decide antes de que el mecha lea la entrada
	m.add_child(pilot)
	_tag(m)
	return m

func _tag(m: MechaController) -> void:
	var l := Label3D.new()
	l.name = "AllyTag"
	l.text = "ALIADO"   # la letra de la web no trae ▼
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.pixel_size = 0.0016
	l.font_size = 20
	l.outline_size = 8
	l.modulate = Color(0.45, 1.0, 0.6)
	l.position = Vector3(0.0, 11.5, 0.0)
	m.add_child(l)
