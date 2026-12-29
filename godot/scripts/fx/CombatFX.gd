class_name CombatFX
extends Node3D
## E14 · Nubes del combate: estelas de misil y explosiones con cuerpo (los casquillos, marcas y
## llamas de los cañones son de WarDebris). Una MultiMesh = 1 llamada de dibujo, sin costo por
## cuadro: cada nube se escribe UNA vez y el shader la mueve según su edad.
## En la horda o en perfiles bajos se crean menos (FX.particle_scale, _crowd_scale).

enum Puff { TRAIL, DARK, DUST, FIRE, CONCRETE }

const MAX_PUFFS: int = 384
const MAX_VOICES: int = 6
## E16 · Humo pesado: lista propia, para que las estelas de misil no se coman las columnas.
enum Plume { BLACK, DUST, FLAME }
const MAX_PLUMES: int = 260
const PLUME_LIFE: float = 7.5

var _puffs: MultiMesh
var _puff_mat: ShaderMaterial
var _puff_i: int = 0
var _plumes: MultiMesh
var _plume_mat: ShaderMaterial
var _plume_i: int = 0
var _now: float = 1.0
var _voices: Array[AudioStreamPlayer3D] = []
var _voice_i: int = 0
var _streams: Dictionary = {}
## Azar propio: los efectos no deben mover la semilla del juego (botín, oleadas).
static var rng := RandomNumberGenerator.new()
## Contadores (pruebas y depuración).
static var puffs_made: int = 0
static var blasts: int = 0
static var plumes_made: int = 0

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
	_plume_mat = ShaderMaterial.new()
	_plume_mat.shader = load("res://art/fx/plume.gdshader")
	_plumes = _multi(q, MAX_PLUMES, _plume_mat, "Plumes")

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
	_plume_mat.set_shader_parameter(&"now", _now)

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

## E18 · Humo de la boca: el cañón abre un anillo hacia los lados y una nube al frente; la ráfaga
## deja una hebra que sube. Va en la misma lista de nubes: no suma llamadas de dibujo.
static var _gun_n: int = 0
## true mientras el jugador mira desde la cabina: la boca queda a pocos metros del ojo, así que el
## humo es más chico y se va antes para no tapar la mira (lo fija CockpitView).
static var inside: bool = false
static func gun_smoke(pos: Vector3, dir: Vector3, heavy: bool) -> void:
	var fx := instance()
	var k: float = 0.42 if inside else 1.0      # tamaño
	var l: float = 0.50 if inside else 1.0      # duración
	if not heavy:
		_gun_n += 1
		if _gun_n % 2 == 0:
			fx.puff(Puff.TRAIL, pos + dir * 0.6, dir * _r(4.0, 9.0) + Vector3(_r(-1.6, 1.6), _r(1.2, 3.0), _r(-1.6, 1.6)), 0.24 * k, _r(0.8, 1.3) * k, _r(0.5, 0.9) * l)
		return
	var side: Vector3 = dir.cross(Vector3.UP)
	side = side.normalized() if side.length() > 0.1 else Vector3.RIGHT
	var up: Vector3 = side.cross(dir)
	var n: int = _amount(9.0)
	for i: int in n:
		var a: float = TAU * (float(i) + _r(-0.3, 0.3)) / float(n)
		fx.puff(Puff.TRAIL, pos + dir * 0.5, (side * cos(a) + up * sin(a)) * _r(12.0, 20.0) * (0.45 if inside else 1.0) + dir * _r(1.0, 5.0), 0.45 * k, _r(1.4, 2.2) * k, _r(0.9, 1.4) * l)
	for i: int in _amount(2.0 if inside else 5.0):
		fx.puff(Puff.TRAIL, pos + dir * _r(1.0, 3.0), dir * _r(14.0, 30.0) + Vector3(_r(-2.0, 2.0), _r(0.5, 4.0), _r(-2.0, 2.0)), 0.6 * k, _r(1.6, 2.4) * k, _r(0.9, 1.5) * l)

## Bola de fuego que se vuelve humo. Solo dibujo (la usa también FX.explosion).
static func fireball(pos: Vector3, radius: float) -> void:
	var fx := instance()
	for i: int in _amount(8.0):
		var d := Vector3(_r(-1.0, 1.0), _r(-0.5, 1.0), _r(-1.0, 1.0)).normalized()
		fx.puff(Puff.FIRE, pos + d * radius * _r(0.05, 0.30), d * radius * _r(1.0, 2.6), radius * 0.16, radius * _r(0.30, 0.52), _r(0.55, 0.95))
	for i: int in (0 if radius >= FX.BIG_BLAST else _amount(4.0)):   # las grandes llevan su propia columna
		var d := Vector3(_r(-1.0, 1.0), _r(0.3, 1.0), _r(-1.0, 1.0)).normalized()
		fx.puff(Puff.DARK, pos + d * radius * 0.3, d * radius * _r(0.8, 1.6), radius * 0.15, radius * _r(0.35, 0.55), _r(1.0, 1.7))

# --- E16 · Humo pesado ---
func plume(kind: Plume, pos: Vector3, vel: Vector3, from: float, to: float, life: float) -> void:
	_plume_i = (_plume_i + 1) % MAX_PLUMES
	_plumes.set_instance_transform(_plume_i, Transform3D(Basis(Vector3(_now, life, rng.randf()), vel, Vector3(from, to, float(kind))), pos))
	plumes_made += 1

## Cuánto dura el humo según el perfil gráfico: en celular se va antes (menos relleno de pantalla).
static func plume_life() -> float:
	return PLUME_LIFE * clampf(FX.particle_scale, 0.45, 1.25)

## Columna de una explosión grande: corazón negro que sube y nube clara que se abre a ras de suelo.
## black = false: solo la nube de polvo (junto al jugador el humo negro lo taparía).
static func smoke_column(pos: Vector3, radius: float, black: bool = true) -> void:
	var fx := instance()
	var life: float = plume_life()
	for i: int in _amount(11.0) if black else 0:
		var d := Vector3(_r(-1.0, 1.0), _r(0.1, 1.3), _r(-1.0, 1.0))
		fx.plume(Plume.BLACK, pos + d * radius * 0.28, Vector3(d.x, d.y * 1.7 + 0.3, d.z) * radius * _r(0.5, 1.1), radius * 0.26, radius * _r(0.45, 0.95), life * _r(0.6, 1.0))
	var n: int = _amount(11.0)
	for i: int in n:
		var a: float = TAU * (float(i) + _r(-0.35, 0.35)) / float(n)
		var d := Vector3(cos(a), _r(0.02, 0.30), sin(a))
		fx.plume(Plume.DUST, pos + d * radius * 0.35, d * radius * _r(1.4, 2.6), radius * 0.20, radius * _r(0.38, 0.72), life * _r(0.4, 0.75))

## Un soplo de fuego y humo de algo que sigue ardiendo (BurningWreck).
static func burn_puff(pos: Vector3, size: float) -> void:
	var fx := instance()
	var side := Vector3(_r(-1.0, 1.0), 0.0, _r(-1.0, 1.0)) * size * 0.4
	fx.plume(Plume.FLAME, pos + side, Vector3(0.0, size * _r(0.8, 1.6), 0.0), size * 0.30, size * _r(0.55, 0.85), _r(0.45, 0.75))
	if rng.randf() < 0.45:
		fx.plume(Plume.BLACK, pos + side + Vector3.UP * size * 0.9, Vector3(_r(-0.4, 0.4), _r(1.2, 2.2), _r(-0.4, 0.4)) * size, size * 0.35, size * _r(0.9, 1.4), plume_life() * _r(0.45, 0.7))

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
		smoke_column(pos + normal * 0.6, radius * 0.6)
		FX.shock_dome(pos, radius * 1.15)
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
