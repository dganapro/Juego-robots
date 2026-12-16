class_name HullMesh
extends RefCounted
## Etapa Modelos (M1): piezas procedurales que dejan atrás el "cubo de prototipo".
## Todas usan la convención de BevelMesh para el color de vértice
## (caras = 0, biseles/aristas = rojo) y se guardan en caché por parámetros.
##   · shaped(): caja biselada deformada (tronco de pirámide, cuña, placa inclinada).
##   · lathe():  pieza torneada (articulaciones con anillos, toberas, pistones).
##   · blob():   volumen orgánico con bultos (zombis), normales suaves.

static var _cache: Dictionary = {}

## Caja biselada deformada. Opciones (todas opcionales):
##   top: Vector2    escala X/Z de la cara superior (+Y). Ej. (0.8, 0.9) = se estrecha arriba.
##   bottom: Vector2 escala X/Z de la cara inferior (-Y).
##   shift: Vector2  desplazamiento X/Z de la cara superior (inclina la pieza).
##   front: float    escala Y del frente (-Z): < 1 hace una cuña que baja hacia delante.
##   bevel: float    ancho del bisel (por defecto 12 % del lado menor).
static func shaped(size: Vector3, opts: Dictionary = {}) -> ArrayMesh:
	var top: Vector2 = opts.get("top", Vector2.ONE)
	var bottom: Vector2 = opts.get("bottom", Vector2.ONE)
	var shift: Vector2 = opts.get("shift", Vector2.ZERO)
	var front: float = opts.get("front", 1.0)
	var bevel: float = opts.get("bevel", -1.0)
	if bevel < 0.0:
		bevel = clampf(minf(size.x, minf(size.y, size.z)) * 0.12, 0.02, 0.35)
	bevel = minf(bevel, minf(size.x, minf(size.y, size.z)) * 0.45)
	var key: String = "s_%.3f_%.3f_%.3f_%.3f_%.3f_%.3f_%.3f_%.3f_%.3f_%.3f_%.3f" % [size.x, size.y, size.z,
		top.x, top.y, bottom.x, bottom.y, shift.x, shift.y, front, bevel]
	if _cache.has(key):
		return _cache[key]
	var h: Vector3 = size * 0.5
	var warp := func(v: Vector3) -> Vector3:
		var t: float = (v.y / h.y) * 0.5 + 0.5  # 0 abajo, 1 arriba
		var sxz: Vector2 = bottom.lerp(top, t)
		var u: float = (v.z / h.z) * -0.5 + 0.5  # 0 atrás, 1 delante (-Z)
		var y: float = v.y
		if front != 1.0:
			# Cuña: el frente se aplasta hacia la base (el lado de abajo queda fijo).
			y = -h.y + (v.y + h.y) * lerpf(1.0, front, u)
		return Vector3(v.x * sxz.x + shift.x * t, y, v.z * sxz.y + shift.y * t)
	var m: ArrayMesh = _bevel_box(h, bevel, warp)
	_cache[key] = m
	return m

## Pieza torneada alrededor de Y. profile = [Vector2(radio, y), ...] de abajo arriba.
## Cada cambio brusco de radio se pinta como arista (desgaste en el shader).
## caps: cierra abajo/arriba con tapas planas.
static func lathe(profile: PackedVector2Array, segments: int = 14, caps: bool = true) -> ArrayMesh:
	var key: String = "l_%d_%s_%s" % [segments, str(profile), str(caps)]
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = profile.size()
	for i: int in n - 1:
		var a: Vector2 = profile[i]
		var b: Vector2 = profile[i + 1]
		var d: Vector2 = b - a
		# Normal del tramo en el plano (r, y): perpendicular hacia afuera.
		var nr: Vector2 = Vector2(d.y, -d.x).normalized()
		var steep: bool = absf(d.y) < 0.02 or absf(d.x) > absf(d.y) * 1.5
		var col := Color(1, 0, 0) if steep else Color(0, 0, 0)
		for s: int in segments:
			var a0: float = TAU * float(s) / float(segments)
			var a1: float = TAU * float(s + 1) / float(segments)
			var c0 := Vector2(cos(a0), sin(a0))
			var c1 := Vector2(cos(a1), sin(a1))
			var p00 := Vector3(c0.x * a.x, a.y, c0.y * a.x)
			var p01 := Vector3(c1.x * a.x, a.y, c1.y * a.x)
			var p10 := Vector3(c0.x * b.x, b.y, c0.y * b.x)
			var p11 := Vector3(c1.x * b.x, b.y, c1.y * b.x)
			var n0 := Vector3(c0.x * nr.x, nr.y, c0.y * nr.x).normalized()
			var n1 := Vector3(c1.x * nr.x, nr.y, c1.y * nr.x).normalized()
			_v(st, p00, n0, col)
			_v(st, p11, n1, col)
			_v(st, p10, n0, col)
			_v(st, p00, n0, col)
			_v(st, p01, n1, col)
			_v(st, p11, n1, col)
	if caps:
		for end: int in [0, n - 1]:
			var p: Vector2 = profile[end]
			if p.x < 0.001:
				continue
			var up: float = 1.0 if end == n - 1 else -1.0
			var nn := Vector3(0.0, up, 0.0)
			for s: int in segments:
				var a0: float = TAU * float(s) / float(segments)
				var a1: float = TAU * float(s + 1) / float(segments)
				var q0 := Vector3(cos(a0) * p.x, p.y, sin(a0) * p.x)
				var q1 := Vector3(cos(a1) * p.x, p.y, sin(a1) * p.x)
				var c := Vector3(0.0, p.y, 0.0)
				if up > 0.0:
					_v(st, c, nn, Color(0, 0, 0))
					_v(st, q0, nn, Color(0, 0, 0))
					_v(st, q1, nn, Color(0, 0, 0))
				else:
					_v(st, c, nn, Color(0, 0, 0))
					_v(st, q1, nn, Color(0, 0, 0))
					_v(st, q0, nn, Color(0, 0, 0))
	var m: ArrayMesh = st.commit()
	_cache[key] = m
	return m

## T3: pieza de armadura REDONDEADA (caja superelíptica, sin aristas de cubo).
## Mismas opciones que shaped(): top, bottom, shift, front; el tamaño se respeta.
## Bordes con anillo de chaflán (color rojo = arista para el desgaste del shader).
static func armor(size: Vector3, opts: Dictionary = {}) -> ArrayMesh:
	var top: Vector2 = opts.get("top", Vector2.ONE)
	var bottom: Vector2 = opts.get("bottom", Vector2.ONE)
	var shift: Vector2 = opts.get("shift", Vector2.ZERO)
	var front: float = opts.get("front", 1.0)
	var e: float = opts.get("round", 3.4)
	var key: String = "a_%.3f_%.3f_%.3f_%.3f_%.3f_%.3f_%.3f_%.3f_%.3f_%.3f_%.2f" % [size.x, size.y, size.z,
		top.x, top.y, bottom.x, bottom.y, shift.x, shift.y, front, e]
	if _cache.has(key):
		return _cache[key]
	var h: Vector3 = size * 0.5
	var b: float = clampf(minf(size.x, minf(size.y, size.z)) * 0.14, 0.02, 0.3)
	b = minf(b, h.y * 0.45)
	# Cuña: el frente bajo se aproxima estrechando la cara superior hacia atrás.
	if front < 1.0:
		top = Vector2(top.x, top.y * lerpf(1.0, 0.55, 1.0 - front))
		shift = shift + Vector2(0.0, h.z * (1.0 - front) * 0.45)
	var chamfer: float = 1.0 - b / maxf(minf(h.x, h.z), 0.01) * 0.8
	var lerp_s := func(t: float) -> Vector2:
		return bottom.lerp(top, t)
	var secs: Array = []
	var ys: Array[float] = [-h.y, -h.y + b, h.y - b, h.y]
	for i: int in ys.size():
		var y: float = ys[i]
		var t: float = (y + h.y) / size.y
		var sc: Vector2 = lerp_s.call(t)
		var inset: float = chamfer if (i == 0 or i == ys.size() - 1) else 1.0
		var sh: Vector2 = shift * t
		secs.append({"t": y, "a": h.x * sc.x * inset, "b": h.z * sc.y * inset, "ca": sh.x, "cb": sh.y, "e": e})
	var m: ArrayMesh = loft(secs, 16, 1, true)
	_cache[key] = m
	return m

## T4: pieza ESCULPIDA (muslo con volumen, pantorrilla, pecho con pectoral, hombrera
## en cúpula…). profile: Array de [f, sx, sz, cz] de abajo (f = 0) arriba (f = 1):
## escala X/Z de la sección y desplazamiento Z (fracción del fondo; − = hacia delante).
## e = redondez (2 elipse … 4 caja suave). El tamaño de la pieza se respeta.
static func limb(size: Vector3, profile: Array, e: float = 2.8, segments: int = 18) -> ArrayMesh:
	var key: String = "m_%.3f_%.3f_%.3f_%s_%.2f_%d" % [size.x, size.y, size.z, str(profile), e, segments]
	if _cache.has(key):
		return _cache[key]
	var h: Vector3 = size * 0.5
	var secs: Array = []
	for row: Array in profile:
		var f: float = float(row[0])
		var cz: float = float(row[3]) if row.size() > 3 else 0.0
		secs.append({"t": -h.y + f * size.y, "a": h.x * float(row[1]), "b": h.z * float(row[2]), "ca": 0.0, "cb": cz * size.z, "e": e})
	var m: ArrayMesh = loft(secs, segments, 1, true)
	_cache[key] = m
	return m

## Loft (T1): superficie lisa por secciones superelípticas a lo largo de un eje
## (fuselajes, morros, alas, derivas). Normales suaves; cada extremo con tapa plana.
## sections: Array de Dictionary {t, a, b, ca, cb, e}:
##   t = posición en el eje · a/b = semiejes de la sección · ca/cb = centro · e = exponente
##   (2 = elipse, 4+ = caja redondeada). Ejes de sección (a, b) según axis:
##   axis 2 (Z): a = Y, b = X · axis 0 (X): a = Z, b = Y · axis 1 (Y): a = X, b = Z.
## t puede crecer o decrecer (ala izquierda): la orientación de las caras se corrige sola.
static func loft(sections: Array, segments: int = 18, axis: int = 2, caps: bool = true) -> ArrayMesh:
	var key: String = "f_%d_%d_%s_%s" % [segments, axis, str(sections), str(caps)]
	if _cache.has(key):
		return _cache[key]
	var ax: Vector3 = [Vector3.RIGHT, Vector3.UP, Vector3.BACK][axis]
	var ua: Vector3 = [Vector3.BACK, Vector3.RIGHT, Vector3.UP][axis]
	var ub: Vector3 = [Vector3.UP, Vector3.BACK, Vector3.RIGHT][axis]
	var n: int = sections.size()
	var rings: Array[PackedVector3Array] = []
	var centers := PackedVector3Array()
	for sec: Dictionary in sections:
		var t: float = float(sec.get("t", 0.0))
		var a: float = maxf(float(sec.get("a", 0.5)), 0.001)
		var b: float = maxf(float(sec.get("b", 0.5)), 0.001)
		var e: float = float(sec.get("e", 2.0))
		var c: Vector3 = ax * t + ua * float(sec.get("ca", 0.0)) + ub * float(sec.get("cb", 0.0))
		centers.append(c)
		var row := PackedVector3Array()
		for s: int in segments:
			var th: float = TAU * float(s) / float(segments)
			var co: float = cos(th)
			var si: float = sin(th)
			var pa: float = signf(co) * pow(absf(co), 2.0 / e) * a
			var pb: float = signf(si) * pow(absf(si), 2.0 / e) * b
			row.append(c + ua * pa + ub * pb)
		rings.append(row)
	# Normales suaves: derivada en el anillo × derivada a lo largo del eje, hacia fuera.
	var norms: Array[PackedVector3Array] = []
	for r: int in n:
		var row := PackedVector3Array()
		var r0: int = maxi(r - 1, 0)
		var r1: int = mini(r + 1, n - 1)
		for s: int in segments:
			var p: Vector3 = rings[r][s]
			var d_th: Vector3 = rings[r][(s + 1) % segments] - rings[r][(s - 1 + segments) % segments]
			var d_t: Vector3 = rings[r1][s] - rings[r0][s]
			var nn: Vector3 = d_th.cross(d_t)
			if nn.length_squared() < 1e-12:
				nn = p - centers[r]
			if nn.dot(p - centers[r]) < 0.0:
				nn = -nn
			row.append(nn.normalized())
		norms.append(row)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var face := Color(0, 0, 0)
	var edge := Color(1, 0, 0)
	var emit := func(i: Vector2i, j: Vector2i, k: Vector2i) -> void:
		var pa: Vector3 = rings[i.x][i.y]
		var pb: Vector3 = rings[j.x][j.y]
		var pc: Vector3 = rings[k.x][k.y]
		var fn: Vector3 = (pb - pa).cross(pc - pa)
		if fn.length_squared() < 1e-14:
			return
		var mid: Vector3 = (pa + pb + pc) / 3.0
		var out: Vector3 = mid - (centers[i.x] + centers[k.x]) * 0.5
		var order: Array = [i, k, j] if fn.dot(out) >= 0.0 else [i, j, k]
		for v: Vector2i in order:
			var q: Vector3 = rings[v.x][v.y]
			st.set_normal(norms[v.x][v.y])
			st.set_color(face)
			st.set_uv(Vector2(q.x + q.z, q.y))
			st.add_vertex(q)
	for r: int in n - 1:
		for s: int in segments:
			var s1: int = (s + 1) % segments
			emit.call(Vector2i(r, s), Vector2i(r, s1), Vector2i(r + 1, s1))
			emit.call(Vector2i(r, s), Vector2i(r + 1, s1), Vector2i(r + 1, s))
	if caps:
		for end: int in [0, n - 1]:
			var c: Vector3 = centers[end]
			var other: Vector3 = centers[1 if end == 0 else n - 2]
			var nn: Vector3 = (c - other).normalized()
			for s: int in segments:
				var q0: Vector3 = rings[end][s]
				var q1: Vector3 = rings[end][(s + 1) % segments]
				var fn: Vector3 = (q0 - c).cross(q1 - c)
				var tri: Array = [c, q1, q0] if fn.dot(nn) >= 0.0 else [c, q0, q1]
				for v: Vector3 in tri:
					st.set_normal(nn)
					st.set_color(edge)
					st.set_uv(Vector2(v.x + v.z, v.y))
					st.add_vertex(v)
	var m: ArrayMesh = st.commit()
	_cache[key] = m
	return m

## Volumen orgánico: superelipsoide (exp 2.6, más "carnoso" que una esfera) con
## bultos de ruido estables por semilla. size = caja que lo contiene.
static func blob(size: Vector3, seed_value: int = 0, lumps: float = 0.12, rings: int = 6, segments: int = 8) -> ArrayMesh:
	var key: String = "b_%.3f_%.3f_%.3f_%d_%.3f_%d_%d" % [size.x, size.y, size.z, seed_value, lumps, rings, segments]
	if _cache.has(key):
		return _cache[key]
	var h: Vector3 = size * 0.5
	var pts: Array[PackedVector3Array] = []
	for r: int in rings + 1:
		var row := PackedVector3Array()
		var phi: float = PI * float(r) / float(rings) - PI * 0.5
		for s: int in segments:
			var th: float = TAU * float(s) / float(segments)
			var cp: float = cos(phi)
			var sp: float = sin(phi)
			# Superelipsoide: sign(x)·|x|^(2/e)
			var e: float = 2.6
			var x: float = signf(cp) * pow(absf(cp), 2.0 / e) * signf(cos(th)) * pow(absf(cos(th)), 2.0 / e)
			var z: float = signf(cp) * pow(absf(cp), 2.0 / e) * signf(sin(th)) * pow(absf(sin(th)), 2.0 / e)
			var y: float = signf(sp) * pow(absf(sp), 2.0 / e)
			var bump: float = 1.0
			if r > 0 and r < rings:
				bump += lumps * (_hash3(seed_value, r, s) * 2.0 - 1.0)
			row.append(Vector3(x * h.x * bump, y * h.y, z * h.z * bump))
		pts.append(row)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color(0, 0, 0))
	for r: int in rings:
		for s: int in segments:
			var s1: int = (s + 1) % segments
			var a: Vector3 = pts[r][s]
			var b: Vector3 = pts[r][s1]
			var c: Vector3 = pts[r + 1][s]
			var d: Vector3 = pts[r + 1][s1]
			for v: Vector3 in [a, d, c, a, b, d]:
				st.set_color(Color(0, 0, 0))
				st.set_uv(Vector2(v.x + v.z, v.y))
				st.add_vertex(v)
	st.index()
	st.generate_normals()
	var m: ArrayMesh = st.commit()
	_cache[key] = m
	return m

static func _hash3(a: int, b: int, c: int) -> float:
	var x: int = (a * 73856093) ^ (b * 19349663) ^ (c * 83492791)
	x = (x ^ (x >> 13)) * 1274126177
	return float(absi(x) % 1000) / 1000.0

static func _v(st: SurfaceTool, p: Vector3, n: Vector3, col: Color) -> void:
	st.set_normal(n)
	st.set_color(col)
	st.set_uv(Vector2(p.x + p.z, p.y))
	st.add_vertex(p)

## Igual que BevelMesh._build, pero cada vértice pasa por warp antes de formar
## el triángulo (la deformación es afín por capas: la pieza sigue siendo convexa).
static func _bevel_box(h: Vector3, b: float, warp: Callable) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var face := Color(0, 0, 0)
	var edge := Color(1, 0, 0)
	var ix: float = h.x - b
	var iy: float = h.y - b
	var iz: float = h.z - b
	var center: Vector3 = warp.call(Vector3.ZERO)
	var q := func(a: Vector3, bb: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
		_tri(st, warp.call(a), warp.call(bb), warp.call(c), col, center)
		_tri(st, warp.call(a), warp.call(c), warp.call(d), col, center)
	for s: float in [-1.0, 1.0]:
		q.call(Vector3(s * h.x, -iy, -iz), Vector3(s * h.x, iy, -iz), Vector3(s * h.x, iy, iz), Vector3(s * h.x, -iy, iz), face)
		q.call(Vector3(-ix, s * h.y, -iz), Vector3(ix, s * h.y, -iz), Vector3(ix, s * h.y, iz), Vector3(-ix, s * h.y, iz), face)
		q.call(Vector3(-ix, -iy, s * h.z), Vector3(ix, -iy, s * h.z), Vector3(ix, iy, s * h.z), Vector3(-ix, iy, s * h.z), face)
	for sa: float in [-1.0, 1.0]:
		for sb: float in [-1.0, 1.0]:
			q.call(Vector3(sa * h.x, sb * iy, -iz), Vector3(sa * ix, sb * h.y, -iz), Vector3(sa * ix, sb * h.y, iz), Vector3(sa * h.x, sb * iy, iz), edge)
			q.call(Vector3(sa * h.x, -iy, sb * iz), Vector3(sa * ix, -iy, sb * h.z), Vector3(sa * ix, iy, sb * h.z), Vector3(sa * h.x, iy, sb * iz), edge)
			q.call(Vector3(-ix, sa * h.y, sb * iz), Vector3(-ix, sa * iy, sb * h.z), Vector3(ix, sa * iy, sb * h.z), Vector3(ix, sa * h.y, sb * iz), edge)
			for sc: float in [-1.0, 1.0]:
				_tri(st, warp.call(Vector3(sa * h.x, sb * iy, sc * iz)), warp.call(Vector3(sa * ix, sb * h.y, sc * iz)),
					warp.call(Vector3(sa * ix, sb * iy, sc * h.z)), edge, center)
	return st.commit()

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color, center: Vector3) -> void:
	var n: Vector3 = (b - a).cross(c - a)
	if n.length_squared() < 1e-12:
		return
	var centroid: Vector3 = (a + b + c) / 3.0 - center
	if n.dot(centroid) < 0.0:
		var t: Vector3 = b
		b = c
		c = t
		n = -n
	n = n.normalized()
	for v: Vector3 in [a, c, b]:
		st.set_normal(n)
		st.set_color(col)
		st.set_uv(Vector2(v.x + v.z, v.y))
		st.add_vertex(v)
