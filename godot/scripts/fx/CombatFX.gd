class_name CombatFX
extends Node3D
## E14 · Nubes del combate: estelas de misil y explosiones con cuerpo (los casquillos, marcas y
## llamas de los cañones son de WarDebris). Una MultiMesh = 1 llamada de dibujo, sin costo por
## cuadro: cada nube se escribe UNA vez y el shader la mueve según su edad.
## En la horda o en perfiles bajos se crean menos (FX.particle_scale, _crowd_scale).

enum Puff { TRAIL, DARK, DUST, FIRE, CONCRETE }

const MAX_PUFFS: int = 384
const MAX_VOICES: int = 6

var _puffs: MultiMesh
var _puff_mat: ShaderMaterial
var _puff_i: int = 0
var _now: float = 1.0
var _voices: Array[AudioStreamPlayer3D] = []
var _voice_i: int = 0
var _streams: Dictionary = {}
## Azar propio: los efectos no deben mover la semilla del juego (botín, oleadas).
static var rng := RandomNumberGenerator.new()
## Contadores (pruebas y depuración).
static var puffs_made: int = 0
static var blasts: int = 0

static func instance() -> CombatFX:
	var root: Node = FX._root()
	var n := root.get_node_or_null("CombatFX") as CombatFX
	if n == null:
		n = CombatFX.new()
		n.name = "CombatFX"
		root.add_child(n)
	return n

func _init() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var q := QuadMesh.new()
	q.size = Vector2(2.0, 2.0)
	_puff_mat = ShaderMaterial.new()
	_puff_mat.shader = load("res://art/fx/puff.gdshader")
	_puffs = _multi(q, MAX_PUFFS, _puff_mat, "Puffs")

func _multi(mesh: Mesh, count: int, mat: Material, n: String) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	var off := Transform3D(Basis(Vector3(-1000.0, 0.01, 0.0), Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)
	for i: int in count:
		mm.set_instance_transform(i, off)
	var mi := MultiMeshInstance3D.new()
	mi.name = n
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# La base de la matriz son datos, no una transformación: la caja va fija.
	mi.custom_aabb = AABB(Vector3(-400.0, -50.0, -400.0), Vector3(800.0, 300.0, 800.0))
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mi)
	return mm

func _process(delta: float) -> void:
	_now += delta
	_puff_mat.set_shader_parameter(&"now", _now)

static func _r(a: float, b: float) -> float:
	return rng.randf_range(a, b)

static func _amount(n: float) -> int:
	return maxi(int(roundf(n * FX.particle_scale * FX._crowd_scale())), 1)

# =====================================================================
# Nubes
# =====================================================================
func puff(kind: Puff, pos: Vector3, vel: Vector3, from: float, to: float, life: float) -> void:
	_puff_i = (_puff_i + 1) % MAX_PUFFS
	_puffs.set_instance_transform(_puff_i, Transform3D(Basis(Vector3(_now, life, rng.randf()), vel, Vector3(from, to, float(kind))), pos))
	puffs_made += 1

## Tramo de estela de un misil (o de un proyectil pesado, más fina).
static func trail(pos: Vector3, dir: Vector3, k: float = 1.0) -> void:
	var side := Vector3(_r(-1.0, 1.0), _r(-1.0, 1.0), _r(-1.0, 1.0))
	instance().puff(Puff.TRAIL, pos + side * 0.12 * k, -dir * 5.0 + side * 0.9, 0.30 * k, 0.95 * k * _r(0.8, 1.2), _r(0.7, 1.05))

## Encendido del motor: chorro hacia atrás.
static func ignition(pos: Vector3, dir: Vector3) -> void:
	var fx := instance()
	for i: int in _amount(3.0):
		var s := Vector3(_r(-1.0, 1.0), _r(-1.0, 1.0), _r(-1.0, 1.0)) * 2.5
		fx.puff(Puff.TRAIL, pos, -dir * _r(8.0, 16.0) + s, 0.3, _r(0.9, 1.4), _r(0.4, 0.7))
	FX.hit_flash(pos - dir * 0.8, 2.6, Color(1.0, 0.62, 0.25), 0.1)

## Bola de fuego que se vuelve humo. Solo dibujo (la usa también FX.explosion).
static func fireball(pos: Vector3, radius: float) -> void:
	var fx := instance()
	for i: int in _amount(8.0):
		var d := Vector3(_r(-1.0, 1.0), _r(-0.5, 1.0), _r(-1.0, 1.0)).normalized()
		fx.puff(Puff.FIRE, pos + d * radius * _r(0.05, 0.30), d * radius * _r(1.0, 2.6), radius * 0.16, radius * _r(0.30, 0.52), _r(0.55, 0.95))
	for i: int in _amount(4.0):
		var d := Vector3(_r(-1.0, 1.0), _r(0.3, 1.0), _r(-1.0, 1.0)).normalized()
		fx.puff(Puff.DARK, pos + d * radius * 0.3, d * radius * _r(0.8, 1.6), radius * 0.15, radius * _r(0.35, 0.55), _r(1.0, 1.7))

## Anillo de polvo a ras de suelo.
static func dust_ring(pos: Vector3, radius: float) -> void:
	var fx := instance()
	var n: int = _amount(8.0)
	for i: int in n:
		var a: float = TAU * (float(i) + _r(-0.3, 0.3)) / float(n)
		var d := Vector3(cos(a), 0.10, sin(a))
		fx.puff(Puff.DUST, pos + d * radius * 0.2 + Vector3.UP * 0.3, d * radius * _r(2.2, 3.4), radius * 0.10, radius * _r(0.18, 0.28), _r(0.5, 0.9))

# =====================================================================
# Impactos
# =====================================================================
## Explosión de munición: destello, fuego, humo, chispas y onda en el suelo, con sonido en el sitio.
static func blast(pos: Vector3, normal: Vector3, radius: float) -> void:
	blasts += 1
	fireball(pos + normal * 0.4, radius)
	FX.hit_flash(pos + normal * 0.5, radius * 2.6, Color(1.0, 0.68, 0.32), 0.18)
	FX.metal_sparks(pos, normal, clampf(radius / 6.0, 0.3, 1.2))
	if pos.y < 1.6 or normal.y > 0.7:
		dust_ring(pos, radius)
	if radius > 5.5:
		FX._flash_light(pos + normal, Color(1.0, 0.6, 0.3), 9.0, radius * 4.0, 0.25)
	GameFeelManager.add_trauma(clampf(radius * 0.022, 0.05, 0.2), pos, true)
	instance().sound_at("SFX_Explosion", pos, -5.0 + radius * 0.5, clampf(1.45 - radius * 0.06, 0.8, 1.3))

# =====================================================================
# Sonido
# =====================================================================
## Sonido en un punto del mundo (los del mecha van pegados al mecha). Respeta el tope de voces.
func sound_at(n: String, pos: Vector3, db: float, pitch: float) -> void:
	if not _streams.has(n):
		var list: Array[AudioStream] = []
		for i: int in MechaAudio.MAX_VARIANTS:
			var path: String = MechaAudio.DIR + n + ("" if i == 0 else "_%d" % (i + 1)) + ".wav"
			if not ResourceLoader.exists(path):
				break
			list.append(load(path))
		_streams[n] = list
	var streams: Array = _streams[n]
	if streams.is_empty():
		return
	var st: AudioStream = streams[rng.randi() % streams.size()]
	if not MechaAudio.take_voice(StringName(n + "_at"), 45, st.get_length() / pitch, 0):
		return
	if _voices.size() < MAX_VOICES:
		var p := AudioStreamPlayer3D.new()
		p.bus = &"SFX"
		p.unit_size = MechaAudio.UNIT_SIZE * 1.6
		p.max_distance = MechaAudio.MAX_DISTANCE
		add_child(p)
		_voices.append(p)
	_voice_i = (_voice_i + 1) % _voices.size()
	var v: AudioStreamPlayer3D = _voices[_voice_i]
	v.stream = st
	v.global_position = pos
	v.volume_db = db
	v.pitch_scale = pitch * _r(0.93, 1.07)
	v.play()
