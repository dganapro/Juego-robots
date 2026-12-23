class_name FireTrail
extends Node3D
## Rastro ígneo del INFIERNO CARMESÍ (Kage-Pyro): segmentos de fuego en el suelo que
## queman a los enemigos que los pisan durante unos segundos.
##  · Dibujo: UN MultiMeshInstance3D de llamas (cuadros en billboard, aditivos):
##    una sola llamada de dibujo para todo el rastro, sin luces.
##  · Daño: cada TICK s, cada segmento quema lo que haya en su radio (EnemyRegistry).
##    Un enemigo solo recibe una quemadura por tick aunque pise varios segmentos.

signal burned(target: Node3D, damage: float)

const MAX_SEGMENTS: int = 40
const LIFETIME: float = 3.2
const TICK: float = 0.25
const RADIUS: float = 3.4
const FLAMES_PER_SEGMENT: int = 2

var burn_damage: float = 10.0
var owner_mecha: Node3D
var _segments: Array[Dictionary] = []   # {pos: Vector3, t: float}
var _tick_t: float = 0.0
var _mm: MultiMesh
var _mmi: MultiMeshInstance3D
var _color: Color = Color(1.0, 0.45, 0.12)

static func for_mecha(mecha: Node3D) -> FireTrail:
	var root: Node = FX._root()
	var nm: String = "FireTrail_%d" % mecha.get_instance_id()
	var n := root.get_node_or_null(nm) as FireTrail
	if n == null:
		n = FireTrail.new()
		n.name = nm
		n.owner_mecha = mecha
		root.add_child(n)
	return n

func _ready() -> void:
	top_level = true
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	var q := QuadMesh.new()
	q.size = Vector2(2.6, 3.4)
	q.center_offset = Vector3(0.0, 1.5, 0.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_texture = _flame_texture()
	q.material = mat
	_mm.mesh = q
	_mm.instance_count = MAX_SEGMENTS * FLAMES_PER_SEGMENT
	_mm.visible_instance_count = 0
	_mmi = MultiMeshInstance3D.new()
	_mmi.multimesh = _mm
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mmi)

## Textura de llama 32×64 generada una vez (degradado vertical con forma de gota).
static var _tex: ImageTexture
static func _flame_texture() -> ImageTexture:
	if _tex != null:
		return _tex
	var img := Image.create_empty(32, 64, false, Image.FORMAT_RGBA8)
	for y: int in 64:
		for x: int in 32:
			var u: float = (x + 0.5) / 32.0 * 2.0 - 1.0
			var v: float = 1.0 - (y + 0.5) / 64.0          # 0 abajo, 1 arriba
			var width: float = (1.0 - v) * 0.9 + 0.1
			var a: float = clampf(1.0 - absf(u) / width, 0.0, 1.0) * clampf(1.0 - v * 1.05, 0.0, 1.0)
			var c := Color(1.0, lerpf(0.35, 0.9, v * 0.6 + (1.0 - absf(u)) * 0.3), lerpf(0.05, 0.4, v), a)
			img.set_pixel(x, y, c)
	_tex = ImageTexture.create_from_image(img)
	return _tex

func set_color(c: Color) -> void:
	_color = c

## Añade un segmento si el último quedó lejos (≥ 1,8 m).
func drop(pos: Vector3) -> void:
	var p := Vector3(pos.x, maxf(pos.y, 0.0) + 0.1, pos.z)
	if not _segments.is_empty() and (_segments[-1].pos as Vector3).distance_to(p) < 1.8:
		return
	if _segments.size() >= MAX_SEGMENTS:
		_segments.remove_at(0)
	_segments.append({"pos": p, "t": LIFETIME})

func segment_count() -> int:
	return _segments.size()

func clear() -> void:
	_segments.clear()
	_mm.visible_instance_count = 0

func _physics_process(delta: float) -> void:
	if _segments.is_empty():
		return
	for i: int in range(_segments.size() - 1, -1, -1):
		_segments[i].t = float(_segments[i].t) - delta
		if float(_segments[i].t) <= 0.0:
			_segments.remove_at(i)
	_tick_t -= delta
	if _tick_t <= 0.0:
		_tick_t += TICK
		_burn()

func _burn() -> void:
	var done: Dictionary = {}
	for seg: Dictionary in _segments:
		var p: Vector3 = seg.pos
		for e: Node3D in EnemyRegistry.near(get_tree(), p, RADIUS + 2.0):
			if not is_instance_valid(e) or done.has(e.get_instance_id()) or not e.has_method(&"take_damage"):
				continue
			var d := Vector2(e.global_position.x - p.x, e.global_position.z - p.z)
			if d.length() > RADIUS or absf(e.global_position.y - p.y) > 6.0:
				continue
			done[e.get_instance_id()] = true
			var hp: Vector3 = e.call(&"get_aim_point") if e.has_method(&"get_aim_point") else e.global_position
			var src: Vector3 = owner_mecha.global_position if is_instance_valid(owner_mecha) else p
			# Quemadura: daño sin empuje ni ruptura (la ruptura la hacen los golpes).
			if e is Zombie:
				(e as Zombie).take_damage(burn_damage, hp, Vector3.ZERO, false, src, 0.3, 0.0)
			else:
				e.call(&"take_damage", burn_damage, hp, Vector3.ZERO, false, src, 0.3)
			burned.emit(e, burn_damage)

func _process(_delta: float) -> void:
	if _segments.is_empty():
		_mm.visible_instance_count = 0
		return
	var t: float = Time.get_ticks_msec() * 0.001
	var n: int = 0
	for i: int in _segments.size():
		var seg: Dictionary = _segments[i]
		var life: float = clampf(float(seg.t) / LIFETIME, 0.0, 1.0)
		for k: int in FLAMES_PER_SEGMENT:
			var flick: float = 0.75 + 0.25 * sin(t * 13.0 + float(i) * 1.7 + float(k) * 2.3)
			var sc: float = (0.55 + 0.45 * life) * flick * (1.0 if k == 0 else 0.7)
			var off := Vector3((float(k) - 0.5) * 1.1, 0.0, sin(float(i) * 2.1) * 0.6)
			_mm.set_instance_transform(n, Transform3D(Basis.IDENTITY.scaled(Vector3(sc, sc, sc)), (seg.pos as Vector3) + off))
			_mm.set_instance_color(n, Color(_color, minf(life * 1.6, 1.0) * 0.9))
			n += 1
	_mm.visible_instance_count = n
