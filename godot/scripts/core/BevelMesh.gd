class_name BevelMesh
extends RefCounted
## Genera cajas con biseles (aristas achaflanadas) como ArrayMesh, con caché.
## Los biseles atrapan la luz y eliminan el aspecto de "cubo de prototipo".
## Color de vértice: caras = (0,0,0) · biseles = (1,0,0). Los shaders leen
## COLOR.r * (1 - COLOR.g) como "arista" para el desgaste: así las mallas sin
## colores (cilindros, que el shader recibe como blanco) no se ven gastadas.

static var _cache: Dictionary = {}

static func box(size: Vector3, bevel: float = -1.0) -> ArrayMesh:
	if bevel < 0.0:
		bevel = clampf(minf(size.x, minf(size.y, size.z)) * 0.12, 0.02, 0.35)
	bevel = minf(bevel, minf(size.x, minf(size.y, size.z)) * 0.45)
	var key: String = "%.3f_%.3f_%.3f_%.3f" % [size.x, size.y, size.z, bevel]
	if _cache.has(key):
		return _cache[key]
	var m: ArrayMesh = _build(size * 0.5, bevel)
	_cache[key] = m
	return m

static func _build(h: Vector3, b: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var face := Color(0, 0, 0)
	var edge := Color(1, 0, 0)
	var ix: float = h.x - b
	var iy: float = h.y - b
	var iz: float = h.z - b
	for s: float in [-1.0, 1.0]:
		# Caras principales (reducidas por el bisel)
		_quad(st, Vector3(s * h.x, -iy, -iz), Vector3(s * h.x, iy, -iz), Vector3(s * h.x, iy, iz), Vector3(s * h.x, -iy, iz), face)
		_quad(st, Vector3(-ix, s * h.y, -iz), Vector3(ix, s * h.y, -iz), Vector3(ix, s * h.y, iz), Vector3(-ix, s * h.y, iz), face)
		_quad(st, Vector3(-ix, -iy, s * h.z), Vector3(ix, -iy, s * h.z), Vector3(ix, iy, s * h.z), Vector3(-ix, iy, s * h.z), face)
	for sa: float in [-1.0, 1.0]:
		for sb: float in [-1.0, 1.0]:
			# Biseles de las 12 aristas
			_quad(st, Vector3(sa * h.x, sb * iy, -iz), Vector3(sa * ix, sb * h.y, -iz), Vector3(sa * ix, sb * h.y, iz), Vector3(sa * h.x, sb * iy, iz), edge)
			_quad(st, Vector3(sa * h.x, -iy, sb * iz), Vector3(sa * ix, -iy, sb * h.z), Vector3(sa * ix, iy, sb * h.z), Vector3(sa * h.x, iy, sb * iz), edge)
			_quad(st, Vector3(-ix, sa * h.y, sb * iz), Vector3(-ix, sa * iy, sb * h.z), Vector3(ix, sa * iy, sb * h.z), Vector3(ix, sa * h.y, sb * iz), edge)
			# Esquinas (8 triángulos)
			for sc: float in [-1.0, 1.0]:
				_tri(st, Vector3(sa * h.x, sb * iy, sc * iz), Vector3(sa * ix, sb * h.y, sc * iz), Vector3(sa * ix, sb * iy, sc * h.z), edge)
	return st.commit()

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	_tri(st, a, b, c, col)
	_tri(st, a, c, d, col)

## Triángulo con normal plana orientada hacia afuera (la caja es convexa y
## está centrada en el origen, así que basta con mirar el centroide).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var n: Vector3 = (b - a).cross(c - a)
	if n.length_squared() < 1e-12:
		return
	var centroid: Vector3 = (a + b + c) / 3.0
	if n.dot(centroid) < 0.0:
		var t: Vector3 = b
		b = c
		c = t
		n = -n
	n = n.normalized()
	# Godot usa orden horario para caras frontales: se invierte el orden.
	for v: Vector3 in [a, c, b]:
		st.set_normal(n)
		st.set_color(col)
		st.set_uv(Vector2(v.x + v.z, v.y))
		st.add_vertex(v)
