class_name PartPickup
extends Node3D
## Botín que sueltan los enemigos rotos: PIEZA (va a la build) o NÚCLEO
## (repara blindaje, energía y llena barra de Burst). Imán hacia el mecha más
## cercano; se recoge al tocarlo. Sin física ni Area3D: una comprobación de
## distancia contra los (pocos) jugadores por tick. Mallas/materiales compartidos.

signal collected(by: MechaController)

enum Kind { PART, CORE, SHARD }

const MAGNET_RANGE: float = 22.0
const PICK_RANGE: float = 4.0
const LIFETIME: float = 25.0

var kind: Kind = Kind.CORE
var part: PartData
var _t: float = 0.0
var _vel: Vector3 = Vector3.ZERO
var _mesh: MeshInstance3D
var _players: Array[Node] = []

static var _cube: ArrayMesh
static var _mats: Dictionary = {}
static var _pillar: BoxMesh
static var _pillar_mats: Dictionary = {}
## Máximo de columnas de luz a la vez (las épicas siempre; raras solo si hay hueco).
const MAX_PILLARS: int = 4
static var _pillars_alive: int = 0
var _has_pillar: bool = false
var _pillar_node: MeshInstance3D = null
## Red (N1): id en las instantáneas; en el cliente el botín es un títere visual.
var net_id: int = 0
static var _net_next_id: int = 0
var net_puppet: bool = false
var net_target: Vector3 = Vector3.ZERO

static func spawn(pos: Vector3, p_kind: Kind, p_part: PartData = null) -> PartPickup:
	var pk := PartPickup.new()
	_net_next_id = (_net_next_id % 65535) + 1
	pk.net_id = _net_next_id
	pk.kind = p_kind
	pk.part = p_part
	pk.name = "Pickup"
	pk.add_to_group(&"pickups")
	FX._root().add_child(pk)
	pk.global_position = pos + Vector3.UP * 2.0
	var spread: float = 12.0 if p_kind == Kind.SHARD else 6.0
	pk._vel = Vector3(randf_range(-spread, spread), randf_range(12.0, 20.0), randf_range(-spread, spread))
	return pk

func _ready() -> void:
	if _cube == null:
		_cube = BevelMesh.box(Vector3(1.4, 1.4, 1.4), 0.25)
	var color: Color = PartData.rarity_color(part.rarity) if kind == Kind.PART and part != null else (Color(0.45, 1.0, 0.6) if kind == Kind.CORE else Color(1.0, 0.8, 0.35))
	var key: String = color.to_html()
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 3.5
		m.metallic = 0.6
		m.roughness = 0.3
		_mats[key] = m
	_mesh = MeshInstance3D.new()
	_mesh.mesh = _cube
	_mesh.material_override = _mats[key]
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if kind == Kind.CORE:
		_mesh.scale = Vector3.ONE * 0.7
	elif kind == Kind.SHARD:
		_mesh.scale = Vector3.ONE * 0.35
	add_child(_mesh)
	# Columna de luz (sin luz real) para piezas raras/épicas: se ven entre la horda.
	if kind == Kind.PART and part != null and part.rarity != PartData.Rarity.COMMON \
			and (_pillars_alive < MAX_PILLARS or part.rarity == PartData.Rarity.EPIC):
		if _pillar == null:
			_pillar = BoxMesh.new()
			_pillar.size = Vector3(0.8, 30.0, 0.8)
		if not _pillar_mats.has(key):
			var pm := StandardMaterial3D.new()
			pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			pm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			pm.albedo_color = Color(color, 0.32)
			pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_pillar_mats[key] = pm
		var pillar := MeshInstance3D.new()
		pillar.mesh = _pillar
		pillar.material_override = _pillar_mats[key]
		pillar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pillar.position = Vector3(0.0, 15.0, 0.0)
		pillar.name = "Pillar"
		add_child(pillar)
		_pillar_node = pillar
		_has_pillar = true
		_pillars_alive += 1
		tree_exiting.connect(func() -> void: _pillars_alive = maxi(_pillars_alive - 1, 0))
	_players = get_tree().get_nodes_in_group(&"player")

func _physics_process(delta: float) -> void:
	_t += delta
	if net_puppet:
		_mesh.rotation.y += delta * 3.0
		_mesh.rotation.x += delta * 1.7
		global_position = global_position.lerp(net_target, 1.0 - exp(-12.0 * delta))
		return
	if _t > LIFETIME:
		queue_free()
		return
	_mesh.rotation.y += delta * 3.0
	_mesh.rotation.x += delta * 1.7
	if _pillar_node != null:
		# Pulso de grosor (se lee entre la horda sin luz real); al imantarse se apaga
		# para no dejar una raya cruzando la pantalla.
		var k: float = 1.0 + 0.25 * sin(_t * 5.0)
		_pillar_node.scale = Vector3(k, 1.0, k)
	var best: MechaController = null
	var best_d: float = MAGNET_RANGE * (1.6 if kind == Kind.SHARD else 1.0)
	for n: Node in _players:
		var m := n as MechaController
		if m == null or not is_instance_valid(m) or not m.alive:
			continue
		var d: float = m.global_position.distance_to(global_position)
		if d < best_d:
			best_d = d
			best = m
	if best != null and _t > 0.5:
		if _pillar_node != null:
			_pillar_node.visible = false
		var target: Vector3 = best.global_position + Vector3.UP * 3.5
		if global_position.distance_to(target) <= PICK_RANGE:
			_collect(best)
			return
		_vel = _vel.move_toward((target - global_position).normalized() * 45.0, 140.0 * delta)
	else:
		_vel.y -= 30.0 * delta
		_vel.x = move_toward(_vel.x, 0.0, 6.0 * delta)
		_vel.z = move_toward(_vel.z, 0.0, 6.0 * delta)
	global_position += _vel * delta
	if global_position.y < 1.2 and best == null:
		global_position.y = 1.2
		_vel.y = absf(_vel.y) * 0.3

func _collect(m: MechaController) -> void:
	if kind == Kind.PART and part != null:
		var build := m.get_node_or_null("Build") as BuildManager
		if build != null:
			build.offer(part)
		FX.charge_flash(m.global_position + Vector3.UP * 4.0, PartData.rarity_color(part.rarity), 1 + part.rarity)
	elif kind == Kind.SHARD:
		m.add_burst(4.0)
		m.health = minf(m.health + m.max_health * 0.015, m.max_health)
		m.health_changed.emit(m.health, m.max_health)
	else:
		m.health = minf(m.health + m.max_health * 0.08, m.max_health)
		m.health_changed.emit(m.health, m.max_health)
		m.energy = minf(m.energy + 30.0, m.max_energy)
		m.add_burst(10.0)
	m.play_sfx(&"SFX_Pickup", 0.05, -2.0, 0.85 if kind == Kind.PART else 1.1)
	FX.impact(global_position, Vector3.UP, (_mesh.material_override as StandardMaterial3D).albedo_color, false)
	collected.emit(m)
	queue_free()
