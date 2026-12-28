class_name AcidPool
extends Node3D
## Charco de ácido que deja el Coloso al cambiar de fase: avisa, quema a quien lo pise y se seca.

const R: float = 7.5
const WARN: float = 1.3
const LIFE: float = 13.0
const TICK: float = 0.4
const DAMAGE: float = 16.0

static var _mesh: CylinderMesh
var _t: float = 0.0
var _tick: float = 0.0
var _mat: StandardMaterial3D
var _boss: BossZombie

static func spawn(boss: BossZombie, at: Vector3) -> AcidPool:
	var p := AcidPool.new()
	p._boss = boss
	p.add_to_group(&"acid_pools")
	FX._root().add_child(p)
	var lim: float = ArenaMap.HALF - R
	p.global_position = Vector3(clampf(at.x, -lim, lim), 0.14, clampf(at.z, -lim, lim))
	return p

func _ready() -> void:
	if _mesh == null:
		_mesh = CylinderMesh.new()
		_mesh.top_radius = 1.0
		_mesh.bottom_radius = 1.0
		_mesh.height = 0.02
		_mesh.radial_segments = 28
		_mesh.rings = 0
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.albedo_color = Color(1.0, 0.3, 0.1, 0.35)
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3(R, 1.0, R)
	add_child(mi)

func _physics_process(delta: float) -> void:
	_t += delta
	if _t > WARN + LIFE or not is_instance_valid(_boss) or not _boss.active:
		queue_free()
		return
	if _t < WARN:
		_mat.albedo_color = Color(1.0, 0.3, 0.1, 0.2 + 0.25 * absf(sin(_t * 12.0)))
		return
	var fade: float = clampf((WARN + LIFE - _t) / 1.5, 0.0, 1.0)
	_mat.albedo_color = Color(0.5, 0.95, 0.2, (0.5 + 0.08 * sin(_t * 5.0)) * fade)
	_tick -= delta
	if _tick > 0.0 or fade < 0.6:
		return
	_tick = TICK
	for v: Node3D in Zombie.victims(get_tree()):
		if v.global_position.y < 1.5 and Vector2(v.global_position.x - global_position.x, v.global_position.z - global_position.z).length() < R:
			# Aturdir por pisar un charco sería injusto: quema sin acumular.
			v.call(&"take_damage", DAMAGE, v.global_position + Vector3.UP, Vector3.ZERO, false, global_position, 0.0)
