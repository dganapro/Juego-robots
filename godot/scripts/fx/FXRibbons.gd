class_name FXRibbons
extends Node3D
## Pool de CINTAS de estela (Etapa 3): propulsión del vehículo, rastro en el suelo y
## embestida. Un único nodo bajo la escena con MAX_RIBBONS mallas reutilizables:
##  · Cada dueño (mecha) pide cintas por "ranura" (0..n) con feed(); si deja de
##    alimentarlas se desvanecen solas y vuelven al pool.
##  · release(owner) las suelta al volver a robot; clear_all() las corta al reiniciar
##    oleada o cambiar de escena (nunca quedan colas activas).
##  · Sin luces: material unshaded aditivo con color por vértice, 1 por cinta.
## Se accede vía FX.ribbon_feed / FX.ribbon_release / FX.ribbon_clear_all.

const MAX_RIBBONS: int = 8
const MAX_POINTS: int = 22
## Distancia mínima entre muestras (m): a baja velocidad no se acumulan puntos.
## (A 52 m/s y 60 Hz se avanzan 0,87 m por tick: el paso debe ser menor.)
const MIN_STEP: float = 0.45
## Segundos que tarda en vaciarse una cinta que ya no recibe puntos.
const FADE_TIME: float = 0.35

class Ribbon:
	var mi: MeshInstance3D
	var mesh: ImmediateMesh
	var points: PackedVector3Array = PackedVector3Array()
	var widths: PackedFloat32Array = PackedFloat32Array()
	var owner_id: int = 0
	var slot: int = -1
	var color: Color = Color.WHITE
	var flat: bool = false
	var last_feed_ms: int = 0
	var fade_t: float = 0.0

var _ribbons: Array[Ribbon] = []
## Cintas del pool que se pueden usar a la vez (perfil de calidad; el pool sigue en MAX_RIBBONS).
static var ribbon_cap: int = MAX_RIBBONS
static var _mat: StandardMaterial3D

static func instance() -> FXRibbons:
	var root: Node = FX._root()
	var n := root.get_node_or_null("FXRibbons") as FXRibbons
	if n == null:
		n = FXRibbons.new()
		n.name = "FXRibbons"
		root.add_child(n)
	return n

func _ready() -> void:
	top_level = true
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat.vertex_color_use_as_albedo = true
		_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i: int in MAX_RIBBONS:
		var r := Ribbon.new()
		r.mesh = ImmediateMesh.new()
		r.mi = MeshInstance3D.new()
		r.mi.name = "Ribbon_%d" % i
		r.mi.mesh = r.mesh
		r.mi.material_override = _mat
		r.mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		r.mi.visible = false
		add_child(r.mi)
		_ribbons.append(r)

## Añade un punto a la cinta (owner, slot). flat = tumbada en el suelo (rastro);
## si no, se orienta hacia la cámara (estela en el aire).
func feed(owner: Object, slot: int, pos: Vector3, width: float, color: Color, flat: bool) -> void:
	var r: Ribbon = _find(owner, slot)
	if r == null:
		r = _acquire(owner, slot)
		if r == null:
			return
	r.color = color
	r.flat = flat
	r.last_feed_ms = Time.get_ticks_msec()
	r.fade_t = FADE_TIME
	if r.points.is_empty() or r.points[r.points.size() - 1].distance_to(pos) >= MIN_STEP:
		r.points.append(pos)
		r.widths.append(width)
		while r.points.size() > MAX_POINTS:
			r.points.remove_at(0)
			r.widths.remove_at(0)
	else:
		# Mismo punto: actualizar la cabeza para que no "salte" al moverse despacio.
		r.points[r.points.size() - 1] = pos
		r.widths[r.widths.size() - 1] = width

## Deja de alimentar las cintas del dueño: se desvanecen y vuelven al pool.
func release(owner: Object) -> void:
	var id: int = owner.get_instance_id()
	for r: Ribbon in _ribbons:
		if r.owner_id == id:
			r.owner_id = 0
			r.slot = -1

## Corta todas al instante (reinicio de oleada / cambio de escena).
func clear_all() -> void:
	for r: Ribbon in _ribbons:
		_free(r)

func active_count() -> int:
	var n: int = 0
	for r: Ribbon in _ribbons:
		if r.mi.visible:
			n += 1
	return n

## Cintas con dueño (las que cuentan para el tope; las que se desvanecen se pueden reciclar).
func in_use_count() -> int:
	var n: int = 0
	for r: Ribbon in _ribbons:
		if r.owner_id != 0:
			n += 1
	return n

func owned_count(owner: Object) -> int:
	var id: int = owner.get_instance_id()
	var n: int = 0
	for r: Ribbon in _ribbons:
		if r.owner_id == id:
			n += 1
	return n

func _find(owner: Object, slot: int) -> Ribbon:
	var id: int = owner.get_instance_id()
	for r: Ribbon in _ribbons:
		if r.owner_id == id and r.slot == slot:
			return r
	return null

## Una libre; si no hay, la que esté más vacía (las colas viejas ceden).
func _acquire(owner: Object, slot: int) -> Ribbon:
	var best: Ribbon = null
	if in_use_count() >= clampi(ribbon_cap, 1, MAX_RIBBONS):
		return null
	for r: Ribbon in _ribbons:
		if r.owner_id == 0 and r.points.is_empty():
			best = r
			break
	if best == null:
		for r: Ribbon in _ribbons:
			if r.owner_id == 0 and (best == null or r.points.size() < best.points.size()):
				best = r
	if best == null:
		return null
	_free(best)
	best.owner_id = owner.get_instance_id()
	best.slot = slot
	return best

func _free(r: Ribbon) -> void:
	r.points.clear()
	r.widths.clear()
	r.owner_id = 0
	r.slot = -1
	r.last_feed_ms = 0
	r.mesh.clear_surfaces()
	r.mi.visible = false

func _process(delta: float) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	var cam_pos: Vector3 = cam.global_position if cam != null else Vector3(0.0, 50.0, 0.0)
	var now: int = Time.get_ticks_msec()
	for r: Ribbon in _ribbons:
		if r.points.is_empty():
			continue
		if r.owner_id != 0 and not is_instance_id_valid(r.owner_id):
			r.owner_id = 0
			r.slot = -1
		# Alimentada en física (60 Hz): se considera viva si recibió punto hace < 90 ms.
		var fed: bool = r.owner_id != 0 and now - r.last_feed_ms < 90
		if not fed:
			r.fade_t -= delta
			# Sin alimentación: la cola se recoge desde atrás.
			var drop: int = maxi(1, int(ceil(float(r.points.size()) * delta / maxf(r.fade_t + delta, 0.05))))
			for k: int in mini(drop, r.points.size()):
				r.points.remove_at(0)
				r.widths.remove_at(0)
			if r.points.size() < 2 or r.fade_t <= 0.0:
				_free(r)
				continue
		_draw(r, cam_pos)

func _draw(r: Ribbon, cam_pos: Vector3) -> void:
	r.mesh.clear_surfaces()
	var n: int = r.points.size()
	if n < 2:
		r.mi.visible = false
		return
	r.mi.visible = true
	r.mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i: int in n:
		var p: Vector3 = r.points[i]
		var dir: Vector3 = (r.points[mini(i + 1, n - 1)] - r.points[maxi(i - 1, 0)])
		if dir.length() < 0.001:
			dir = Vector3.FORWARD
		var side: Vector3
		if r.flat:
			side = dir.cross(Vector3.UP)
		else:
			side = dir.cross(cam_pos - p)
		side = side.normalized() if side.length() > 0.001 else Vector3.RIGHT
		var a: float = float(i) / float(n - 1)          # 0 = cola, 1 = cabeza
		var w: float = r.widths[i] * (0.25 + 0.75 * a)
		# Cola tenue (a²) y la cabeza también se suaviza en el último tramo.
		var col := Color(r.color, r.color.a * a * a * (0.6 if i == n - 1 else 1.0))
		r.mesh.surface_set_color(col)
		r.mesh.surface_add_vertex(p - side * w)
		r.mesh.surface_set_color(col)
		r.mesh.surface_add_vertex(p + side * w)
	r.mesh.surface_end()
