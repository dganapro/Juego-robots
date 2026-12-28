class_name BurningWreck
extends Node3D
## E16 · Resto en llamas: pieza arrancada que vuela, rebota y sigue ardiendo donde cae, o un foco de
## fuego fijo (pieza vacía). Solo dibujo: sin colisión, sin daño y sin luces. Con tope de focos vivos.

const MAX_LIVE: int = 8
const GAP: float = 0.13
static var _live: Array[BurningWreck] = []

var size: float = 2.0
var life: float = 10.0
var _t: float = 0.0
var _puff_t: float = 0.0
var _flying: bool = false
var _v: Vector3
var _w: Vector3
var _floor: float = 0.0

static func live() -> int:
	_prune()
	return _live.size()

static func _prune() -> void:
	for i: int in range(_live.size() - 1, -1, -1):
		if not is_instance_valid(_live[i]) or _live[i].is_queued_for_deletion():
			_live.remove_at(i)

static func _new(at: Vector3, p_size: float, secs: float) -> BurningWreck:
	_prune()
	if _live.size() >= MAX_LIVE:
		(_live.pop_front() as BurningWreck).queue_free()
	var b := BurningWreck.new()
	b.size = p_size
	b.life = secs * clampf(FX.particle_scale, 0.5, 1.0)
	b.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	FX._root().add_child(b)
	b.global_position = at
	_live.append(b)
	return b

## Foco fijo: el suelo arde donde algo estalló.
static func fire(at: Vector3, p_size: float, secs: float) -> BurningWreck:
	return _new(at, p_size, secs)

## Copia las mallas visibles de `nodes` y las lanza. Llamar ANTES de ocultarlas.
static func launch(nodes: Array[Node3D], center: Vector3, out: Vector3, p_size: float, secs: float, floor_y: float) -> BurningWreck:
	var b := _new(center, p_size, secs)
	for n: Node3D in nodes:
		if n is MeshInstance3D:
			b._copy(n as MeshInstance3D)
		for c: Node in n.find_children("*", "MeshInstance3D", true, false):
			b._copy(c as MeshInstance3D)
	b._flying = true
	b._floor = floor_y + p_size * 0.35
	var flat := Vector3(out.x, 0.0, out.z)
	flat = flat.normalized() if flat.length() > 0.05 else Vector3.FORWARD
	# Pesa toneladas: sale con fuerza, pero cae pronto.
	b._v = flat * randf_range(7.0, 11.0) + Vector3.UP * randf_range(9.0, 12.0)
	b._w = Vector3(randf_range(-3.5, 3.5), randf_range(-2.0, 2.0), randf_range(-3.5, 3.5))
	return b

func _copy(src: MeshInstance3D) -> void:
	if src.mesh == null or not src.is_visible_in_tree():
		return
	var mi := MeshInstance3D.new()
	mi.mesh = src.mesh
	mi.material_override = src.material_override
	for i: int in src.get_surface_override_material_count():
		mi.set_surface_override_material(i, src.get_surface_override_material(i))
	add_child(mi)
	mi.global_transform = src.global_transform

func pieces() -> int:
	return get_child_count()

func _process(delta: float) -> void:
	_t += delta
	if _t > life:
		queue_free()
		return
	if _flying:
		_fly(delta)
	elif get_child_count() > 0 and _t > life - 1.2:
		position.y -= size * 0.6 * delta   # se hunde en la ceniza antes de irse
	_puff_t -= delta
	if _puff_t <= 0.0:
		var k: float = 1.0 - 0.6 * smoothstep(0.55, 1.0, _t / life)   # el fuego se va apagando
		_puff_t = GAP / k / clampf(FX.particle_scale, 0.5, 1.2)
		CombatFX.burn_puff(global_position, size * k)

func _fly(delta: float) -> void:
	_v.y -= 26.0 * delta
	global_position += _v * delta
	if _w.length() > 0.05:
		global_basis = Basis(_w.normalized(), _w.length() * delta) * global_basis
	if global_position.y > _floor or _v.y > 0.0:
		return
	global_position.y = _floor
	if _v.y < -5.0:
		FX.dust(global_position, 1.6)
		FX.ground_crack(Vector3(global_position.x, _floor - size * 0.35, global_position.z), size * 1.3)
		GameFeelManager.add_trauma(0.22, global_position, true)
		_v = Vector3(_v.x * 0.45, -_v.y * 0.22, _v.z * 0.45)
		_w *= 0.4
	else:
		_flying = false
