class_name WarDebris
extends Node3D
## Restos del combate en cuatro mallas múltiples (4 llamadas de dibujo en total, sin física):
##  · casquillos que saltan del arma, rebotan una vez y quedan en el suelo;
##  · marcas de impacto en muros y piso;
##  · lenguas de fuego de los cañones;
##  · cortes al rojo que siguen al enemigo y se enfrían.
## Un nodo por escena; se usa con FX.casing / FX.bullet_mark / FX.hot_cut.

const CASINGS: int = 48
const MARKS: int = 72
const CUTS: int = 12
const FLAMES: int = 10
const CASING_LIFE: float = 3.2
const MARK_LIFE: float = 14.0
const CUT_LIFE: float = 1.5
const GONE := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)

var _casing_mm: MultiMesh
var _mark_mm: MultiMesh
var _cut_mm: MultiMesh
var _flame_mm: MultiMesh
var _casings: Array[Dictionary] = []
var _marks: Array[Dictionary] = []
var _cuts: Array[Dictionary] = []
var _flames: Array[Dictionary] = []
var _ci: int = 0
var _mi: int = 0
var _ui: int = 0
var _fi: int = 0

static func instance() -> WarDebris:
	var root: Node = FX._root()
	var n := root.get_node_or_null(^"WarDebris") as WarDebris
	if n == null:
		n = WarDebris.new()
		n.name = "WarDebris"
		root.add_child(n)
	return n

func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var shell := CylinderMesh.new()
	shell.top_radius = 0.055
	shell.bottom_radius = 0.07
	shell.height = 0.42
	shell.radial_segments = 6
	shell.rings = 0
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.86, 0.62, 0.26)
	brass.metallic = 0.55
	brass.roughness = 0.4
	shell.material = brass
	_casing_mm = _layer(shell, CASINGS, false)
	var quad := QuadMesh.new()
	quad.material = _decal(false)
	_mark_mm = _layer(quad, MARKS, true)
	_cut_mm = _layer(_blade_mark(), CUTS, true)
	_flame_mm = _layer(_tongue(), FLAMES, true)
	for i: int in FLAMES:
		_flames.append({"t": -1.0})
	for i: int in CASINGS:
		_casings.append({"t": -1.0})
	for i: int in MARKS:
		_marks.append({"t": -1.0})
	for i: int in CUTS:
		_cuts.append({"t": -1.0})

func _layer(mesh: Mesh, n: int, colors: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors
	mm.mesh = mesh
	mm.instance_count = n
	for i: int in n:
		mm.set_instance_transform(i, GONE)
		if colors:
			mm.set_instance_color(i, Color(0, 0, 0, 0))
	# Caja fija: recalcularla con instancias que se mueven cuesta más que dibujarlas.
	mm.custom_aabb = AABB(Vector3(-400, -20, -400), Vector3(800, 200, 800))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mi)
	return mm

static func _decal(add: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if add:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	else:
		m.albedo_texture = FX._soft_dot()
	return m

## Tajo: huso fino de 1 m de largo (eje X) curvado hacia atrás para abrazar el cuerpo.
static func _blade_mark() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const N: int = 8
	for i: int in N:
		var q: Array = []
		for j: int in [i, i + 1]:
			var x: float = float(j) / N - 0.5
			var w: float = 0.034 * (1.0 - pow(absf(x) * 2.0, 1.6))
			for y: float in [w, 0.0, -w]:
				q.append([Vector3(x, y, -1.1 * x * x), 1.0 if y == 0.0 else 0.25])
		for k: int in [0, 3, 4, 0, 4, 1, 1, 4, 5, 1, 5, 2]:
			st.set_color(Color(1, 1, 1, float(q[k][1])))
			st.add_vertex(q[k][0])
	st.set_material(_decal(true))
	return st.commit()

## Lengua de fuego de 1 m hacia -Z: núcleo blanco corto, cuerpo del color y tres puntas laterales.
static func _tongue() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part: Array in [[Vector3.FORWARD, 1.0, 0.15, 0.75], [Vector3.FORWARD, 0.6, 0.08, 1.0],
			[Vector3(0.75, 0.2, -1.0).normalized(), 0.45, 0.07, 0.6], [Vector3(-0.75, 0.2, -1.0).normalized(), 0.45, 0.07, 0.6], [Vector3(0.0, 0.8, -1.0).normalized(), 0.4, 0.07, 0.6]]:
		var axis: Vector3 = part[0]
		var u: Vector3 = axis.cross(Vector3(0.1, 1.0, 0.0)).normalized()
		var v: Vector3 = axis.cross(u)
		var mid: Vector3 = axis * float(part[1]) * 0.35
		for k: int in 6:
			var a: Vector3 = mid + (u * cos(TAU * k / 6.0) + v * sin(TAU * k / 6.0)) * float(part[2])
			var b: Vector3 = mid + (u * cos(TAU * (k + 1) / 6.0) + v * sin(TAU * (k + 1) / 6.0)) * float(part[2])
			for t: Array in [[Vector3.ZERO, 1.0], [a, 0.55], [b, 0.55], [axis * float(part[1]), 0.0], [b, 0.55], [a, 0.55]]:
				st.set_color(Color(1, 1, 1, float(t[1]) * float(part[3])))
				st.add_vertex(t[0])
	st.set_material(_decal(true))
	return st.commit()

func flame(pos: Vector3, dir: Vector3, length: float, color: Color, life: float) -> void:
	var b := Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT).rotated(dir.normalized(), randf() * TAU)
	_flames[_fi] = {"t": 0.0, "l": life, "x": Transform3D(b, pos), "s": length * randf_range(0.85, 1.2), "c": color}
	_fi = (_fi + 1) % FLAMES

func casing(pos: Vector3, vel: Vector3, floor_y: float, big: float) -> void:
	_casings[_ci] = {"t": 0.0, "p": pos, "v": vel, "y": floor_y + 0.07, "s": big, "b": 0,
		"r": Vector3(randf_range(-14, 14), randf_range(-9, 9), randf_range(-14, 14)), "e": Vector3(randf() * TAU, randf() * TAU, 0.0)}
	_ci = (_ci + 1) % CASINGS

func mark(pos: Vector3, normal: Vector3, size: float) -> void:
	var up: Vector3 = Vector3.UP if absf(normal.y) < 0.95 else Vector3.RIGHT
	var b := Basis.looking_at(-normal, up).rotated(normal, randf() * TAU)
	_mark_mm.set_instance_transform(_mi, Transform3D(b.scaled_local(Vector3(size, size * randf_range(0.8, 1.2), 1.0)), pos + normal * randf_range(0.03, 0.06)))
	_mark_mm.set_instance_color(_mi, Color(0.05, 0.045, 0.04, 0.85))
	_marks[_mi] = {"t": 0.0}
	_mi = (_mi + 1) % MARKS

func cut(body: Node3D, pos: Vector3, along: Vector3, normal: Vector3, length: float) -> void:
	var x: Vector3 = (along - normal * along.dot(normal)).normalized()
	if not x.is_normalized() or not normal.is_normalized():
		return
	var b := Basis(x * length, normal.cross(x) * length, normal * length)
	_cuts[_ui] = {"t": 0.0, "n": body, "x": body.global_transform.affine_inverse() * Transform3D(b, pos + normal * 0.12)}
	_ui = (_ui + 1) % CUTS

## Color del metal que se enfría: blanco amarillo → naranja → rojo → nada.
static func heat_color(k: float) -> Color:
	var c: Color = Color(3.2, 2.5, 1.3).lerp(Color(2.4, 0.75, 0.12), clampf(k * 3.0, 0.0, 1.0)).lerp(Color(0.7, 0.08, 0.02), clampf(k * 1.6 - 0.5, 0.0, 1.0))
	c.a = 1.0 - k * k
	return c

func live_casings() -> int:
	return _casings.filter(func(c: Dictionary) -> bool: return c.t >= 0.0).size()

func live_marks() -> int:
	return _marks.filter(func(c: Dictionary) -> bool: return c.t >= 0.0).size()

func live_cuts() -> int:
	return _cuts.filter(func(c: Dictionary) -> bool: return c.t >= 0.0).size()

func _process(delta: float) -> void:
	for i: int in FLAMES:
		var fl: Dictionary = _flames[i]
		if fl.t < 0.0:
			continue
		var k: float = float(fl.t) / float(fl.l)
		if k > 1.0:
			fl.t = -1.0
			_flame_mm.set_instance_transform(i, GONE)
			continue
		var x: Transform3D = fl.x
		_flame_mm.set_instance_transform(i, Transform3D(x.basis.scaled_local(Vector3(1.3 - k * 0.8, 1.3 - k * 0.8, 0.7 + k * 0.5) * float(fl.s)), x.origin))
		_flame_mm.set_instance_color(i, Color((fl.c as Color) * lerpf(3.4, 0.9, k), 1.0 - k * k))
		fl.t += delta   # después de dibujar: a 30 FPS el fogonazo de 0,05 s se ve al menos un cuadro
	for i: int in CASINGS:
		var c: Dictionary = _casings[i]
		if c.t < 0.0:
			continue
		c.t += delta
		if c.t > CASING_LIFE:
			c.t = -1.0
			_casing_mm.set_instance_transform(i, GONE)
			continue
		if c.b >= 2:
			continue   # ya está quieto en el suelo
		c.v.y -= 32.0 * delta
		c.p += c.v * delta
		c.e += c.r * delta
		if c.p.y <= c.y and c.v.y < 0.0:
			c.p.y = c.y
			c.b += 1
			c.v = Vector3(c.v.x * 0.45, -c.v.y * 0.32, c.v.z * 0.45)
			if c.b >= 2:
				c.e = Vector3(PI * 0.5, c.e.y, 0.0)
		_casing_mm.set_instance_transform(i, Transform3D(Basis.from_euler(c.e).scaled(Vector3.ONE * c.s), c.p))
	for i: int in MARKS:
		var m: Dictionary = _marks[i]
		if m.t < 0.0:
			continue
		m.t += delta
		if m.t > MARK_LIFE:
			m.t = -1.0
			_mark_mm.set_instance_transform(i, GONE)
		elif m.t > MARK_LIFE - 2.0:
			_mark_mm.set_instance_color(i, Color(0.05, 0.045, 0.04, 0.85 * (MARK_LIFE - m.t) * 0.5))
	for i: int in CUTS:
		var u: Dictionary = _cuts[i]
		if u.t < 0.0:
			continue
		u.t += delta
		# Sin tipo: el enemigo puede haberse liberado.
		var body: Variant = u.n
		if u.t > CUT_LIFE or not is_instance_valid(body) or not (body as Node3D).is_visible_in_tree():
			u.t = -1.0
			u.n = null
			_cut_mm.set_instance_transform(i, GONE)
			continue
		_cut_mm.set_instance_transform(i, (body as Node3D).global_transform * (u.x as Transform3D))
		_cut_mm.set_instance_color(i, heat_color(u.t / CUT_LIFE))
