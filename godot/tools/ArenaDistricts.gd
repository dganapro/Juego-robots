@tool
class_name ArenaDistricts
extends RefCounted
## Los cuatro distritos que rodean el centro (±120 m) hasta los muros nuevos (±240 m):
##   Norte  PLANTA DE ENERGÍA  reactor que se defiende en la oleada 2
##   Este   PUERTO SECO        calles de contenedores (algunos se rompen) y dos grúas pórtico
##   Oeste  AERÓDROMO          pista despejada para caza y vehículos, hangares y torre de control
##   Sur    BARRIO ALTO        torres con azotea, para pelear en altura
## y en las esquinas: tanques de combustible (NE), coloso caído (NO), plaza (SE) y vagones (SO).
## Dibujo: las piezas de cada distrito se juntan en una malla por material, así una zona fuera de
## la vista cuesta cero. Colisión: una caja por sólido (ArenaBuilder._solid).

const A := preload("res://tools/ArenaBuilder.gd")
const L := preload("res://scripts/core/CollisionLayers.gd")
const REACTOR: Vector3 = Vector3(0.0, 0.0, -182.0)
## Bases de las balizas del enjambre (oleada 4): azoteas y plataformas del sur y el oeste.
const BEACONS: Array[Vector3] = [Vector3(-78.0, 18.0, 152.0), Vector3(78.0, 18.0, 152.0), Vector3(-150.0, 20.0, 40.0)]

static var _parts: Dictionary = {}   # material → Array de [malla, transformación]
static var _root: Node3D

static func build(geo: Node3D) -> void:
	for d: Array in [["Power", _power], ["Port", _port], ["Airfield", _airfield], ["Heights", _heights], ["Fuel", _fuel],
			["Fallen", _fallen], ["Plaza", _plaza], ["Rail", _rail], ["Ruins", _ruins]]:
		_root = Node3D.new()
		_root.name = d[0]
		geo.add_child(_root)
		_parts = {}
		(d[1] as Callable).call()
		for mat: String in _parts:
			A._mesh(_root, "Merged_" + mat, A._merge(_parts[mat]), Vector3.ZERO, mat)
	_parts = {}

# --- piezas ---
static func _add(mat: String, mesh: Mesh, xf: Transform3D) -> void:
	if not _parts.has(mat):
		_parts[mat] = []
	(_parts[mat] as Array).append([mesh, xf])

## Caja con colisión cuyo dibujo entra en la malla del distrito.
static func _block(n: String, size: Vector3, pos: Vector3, mat: String, yaw: float = 0.0, bevel: float = 0.3) -> void:
	A._solid(_root, n, size, pos, mat, Vector3(0.0, yaw, 0.0), Vector3.ZERO, false)
	_deco(size, pos, mat, Basis(Vector3.UP, deg_to_rad(yaw)), bevel)

static func _deco(size: Vector3, pos: Vector3, mat: String, b: Basis = Basis.IDENTITY, bevel: float = 0.15) -> void:
	_add(mat, BevelMesh.box(size, minf(bevel, minf(size.x, minf(size.y, size.z)) * 0.3)), Transform3D(b, pos))

static func _lathe(mat: String, profile: Array, pos: Vector3, seg: int = 24) -> void:
	_add(mat, HullMesh.lathe(PackedVector2Array(profile), seg), Transform3D(Basis.IDENTITY, pos))

static func _building(n: String, size: Vector3, pos: Vector3, yaw: float = 0.0) -> void:
	var b := Basis(Vector3.UP, deg_to_rad(yaw))
	_block(n, size, pos + Vector3(0.0, size.y * 0.5, 0.0), "concrete_windows", yaw)
	_deco(Vector3(size.x + 1.0, 1.4, size.z + 1.0), pos + Vector3(0.0, 0.7, 0.0), "concrete_dark", b)
	_deco(Vector3(size.x + 0.8, 0.6, size.z + 0.8), pos + Vector3(0.0, size.y - 0.3, 0.0), "concrete", b)

static func _low(pos: Vector3, yaw: float, length: float = 12.0) -> void:
	var b := Basis(Vector3.UP, deg_to_rad(yaw))
	A._solid(_root, "Low", Vector3(length, 4.0, 3.0), pos + Vector3(0.0, 2.0, 0.0), "concrete", Vector3(0.0, yaw, 0.0), Vector3.ZERO, false)
	_deco(Vector3(length, 1.4, 3.0), pos + Vector3(0.0, 0.7, 0.0), "concrete", b, 0.25)
	_deco(Vector3(length - 0.2, 2.8, 1.9), pos + Vector3(0.0, 2.6, 0.0), "concrete", b, 0.22)
	_deco(Vector3(length - 0.4, 0.24, 2.0), pos + Vector3(0.0, 4.12, 0.0), "steel_hazard", b, 0.05)

## Estructura rompible. kind: "container" (pila de dos), "tank" (estalla) o "truck".
static func _breakable(kind: String, pos: Vector3, yaw: float, mat: String = "container_a") -> void:
	var b := Breakable.new()
	b.name = "Break_" + kind
	b.collision_layer = L.SCENERY | L.ENEMIES   # la espada y las habilidades buscan en ENEMIES
	b.collision_mask = 0
	b.position = pos
	b.rotation_degrees = Vector3(0.0, yaw, 0.0)
	var mesh: Mesh
	match kind:
		"tank":
			b.size = Vector3(6.4, 7.6, 6.4)
			b.blast = 18.0
			b.max_health = 160.0
			mesh = HullMesh.lathe(PackedVector2Array([Vector2(3.3, 0.0), Vector2(3.3, 0.5), Vector2(3.0, 0.6), Vector2(3.0, 3.4), Vector2(3.15, 3.5),
				Vector2(3.15, 3.9), Vector2(3.0, 4.0), Vector2(3.0, 6.2), Vector2(2.2, 7.1), Vector2(0.7, 7.5), Vector2(0.7, 8.0)]), 18)
			mat = "steel_hazard"
		"truck":
			b.size = Vector3(3.6, 4.0, 11.0)
			b.max_health = 200.0
			var parts: Array = [[BevelMesh.box(Vector3(3.4, 2.9, 7.4), 0.15), Transform3D(Basis.IDENTITY, Vector3(0.0, 2.4, 1.7))],
				[HullMesh.shaped(Vector3(3.2, 2.7, 2.7), {"top": Vector2(0.9, 0.7), "shift": Vector2(0.0, 0.3)}), Transform3D(Basis.IDENTITY, Vector3(0.0, 2.1, -4.0))],
				[BevelMesh.box(Vector3(3.0, 0.6, 10.6), 0.1), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.9, 0.0))]]
			for z: float in [-3.8, 1.6, 4.0]:
				for s: float in [-1.0, 1.0]:
					parts.append([A._cyl(0.75, 0.6, 12), Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(s * 1.5, 0.75, z))])
			mesh = A._merge(parts)
		_:
			b.size = Vector3(12.2, 5.4, 5.0)
			b.max_health = 280.0
			mesh = A._merge([[BevelMesh.box(Vector3(12.0, 2.6, 2.4), 0.12), Transform3D(Basis.IDENTITY, Vector3(0.0, 1.3, -1.25))],
				[BevelMesh.box(Vector3(12.0, 2.6, 2.4), 0.12), Transform3D(Basis.IDENTITY, Vector3(0.0, 1.3, 1.25))],
				[BevelMesh.box(Vector3(12.0, 2.6, 2.4), 0.12), Transform3D(Basis(Vector3.UP, 0.12), Vector3(0.0, 3.9, 0.2))]])
	_root.add_child(b)
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	var box := BoxShape3D.new()
	box.size = b.size
	cs.shape = box
	cs.position = Vector3(0.0, b.size.y * 0.5, 0.0)
	b.add_child(cs)
	var mi := A._mesh(b, "Mesh", mesh, Vector3.ZERO, mat)
	mi.visibility_range_end = 300.0

# --- distritos ---
static func _power() -> void:
	# Reactor: base, anillos y núcleo encendido. La colisión es una caja de 11 m.
	A._solid(_root, "ReactorCore", Vector3(11.0, 17.0, 11.0), REACTOR + Vector3(0.0, 8.5, 0.0), "steel", Vector3.ZERO, Vector3.ZERO, false)
	_lathe("steel", [Vector2(9.0, 0.0), Vector2(9.0, 1.0), Vector2(6.2, 2.2), Vector2(5.4, 3.6), Vector2(3.2, 4.4)], REACTOR)
	_lathe("reactor_glow", [Vector2(2.6, 4.2), Vector2(3.4, 6.0), Vector2(3.4, 11.0), Vector2(2.6, 12.8)], REACTOR, 16)
	_lathe("steel", [Vector2(3.2, 12.6), Vector2(5.4, 13.4), Vector2(5.8, 15.0), Vector2(4.0, 16.6), Vector2(1.6, 17.2), Vector2(1.2, 21.0)], REACTOR)
	for y: float in [6.3, 8.5, 10.7]:
		_lathe("steel_hazard", [Vector2(4.6, y - 0.35), Vector2(5.2, y - 0.2), Vector2(5.2, y + 0.2), Vector2(4.6, y + 0.35)], REACTOR)
	for k: int in 4:
		var a: float = PI * 0.25 + PI * 0.5 * k
		var dir := Vector3(cos(a), 0.0, sin(a))
		_deco(Vector3(1.4, 14.0, 2.2), REACTOR + dir * 5.4 + Vector3(0.0, 7.6, 0.0), "steel", Basis(Vector3.UP, -a))
		_block("Pylon", Vector3(4.0, 11.0, 4.0), REACTOR + dir * 34.0 + Vector3(0.0, 5.5, 0.0), "steel_hazard", 45.0)
		# Conducto aéreo del pilón al reactor
		_add("steel_silo", A._cyl(0.7, 27.0, 10), Transform3D(Basis(Vector3.UP, -a) * Basis(Vector3.FORWARD, PI * 0.5), REACTOR + dir * 19.0 + Vector3(0.0, 10.0, 0.0)))
	# Torres de enfriamiento (perfil hiperbólico)
	for sx: float in [-1.0, 1.0]:
		var c := Vector3(sx * 74.0, 0.0, -198.0)
		var prof: Array = []
		for i: int in 11:
			var t: float = i / 10.0
			prof.append(Vector2(10.5 + 7.5 * pow(absf(t - 0.72) / 0.72, 1.7), t * 52.0))
		_lathe("concrete", prof, c, 28)
		A._solid(_root, "Cooling", Vector3(28.0, 52.0, 28.0), c + Vector3(0.0, 26.0, 0.0), "concrete", Vector3.ZERO, Vector3.ZERO, false)
	_building("Turbines", Vector3(34.0, 14.0, 16.0), Vector3(-88.0, 0.0, -146.0))
	_building("Control", Vector3(18.0, 18.0, 18.0), Vector3(86.0, 0.0, -148.0))
	for i: int in 3:
		_lathe("steel_silo", [Vector2(4.0, 0.0), Vector2(4.0, 13.0), Vector2(2.4, 15.0), Vector2(0.6, 15.6)], Vector3(-104.0 + i * 11.0, 0.0, -172.0), 18)
	A._solid(_root, "Silos", Vector3(30.0, 15.0, 8.0), Vector3(-93.0, 7.5, -172.0), "steel_silo", Vector3.ZERO, Vector3.ZERO, false)
	for c: Array in [[Vector3(-26.0, 0.0, -146.0), 18.0], [Vector3(26.0, 0.0, -146.0), -18.0], [Vector3(-46.0, 0.0, -180.0), 90.0], [Vector3(46.0, 0.0, -180.0), 90.0], [Vector3(0.0, 0.0, -222.0), 0.0]]:
		_low(c[0], c[1])

static func _port() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 91
	var mats: Array[String] = ["container_a", "container_b", "container_c"]
	for col: int in 4:
		for row: int in 7:
			var p := Vector3(150.0 + col * 21.0, 0.0, -84.0 + row * 28.0)
			if (row == 3 and col > 0) or rng.randf() < 0.12:
				continue   # plaza central y huecos
			var high: int = rng.randi_range(2, 5)
			if high == 2 and rng.randf() < 0.8:
				_breakable("container", p, 90.0, mats[rng.randi() % 3])
				continue
			A._solid(_root, "Stack", Vector3(5.0, high * 2.6, 12.2), p + Vector3(0.0, high * 1.3, 0.0), "steel", Vector3.ZERO, Vector3.ZERO, false)
			for h: int in high:
				for s: float in [-1.0, 1.0]:
					_deco(Vector3(2.4, 2.55, 12.0), p + Vector3(s * 1.25, 1.3 + h * 2.6, rng.randf_range(-0.25, 0.25)), mats[rng.randi() % 3], Basis.IDENTITY, 0.12)
	# Grúas pórtico: patas con colisión y viga transitable a 34 m.
	for z: float in [-56.0, 70.0]:
		for x: float in [139.0, 225.0]:
			for dz: float in [-7.0, 7.0]:
				_block("CraneLeg", Vector3(2.4, 33.0, 2.4), Vector3(x, 16.5, z + dz), "steel_hazard")
			_deco(Vector3(1.6, 1.6, 14.0), Vector3(x, 14.0, z), "steel_hazard")
		_block("CraneBeam", Vector3(98.0, 3.0, 5.0), Vector3(182.0, 34.5, z), "container_a")
		_deco(Vector3(9.0, 4.0, 8.0), Vector3(168.0 if z < 0.0 else 200.0, 31.6, z), "steel")
		_deco(Vector3(0.4, 14.0, 0.4), Vector3(168.0 if z < 0.0 else 200.0, 23.0, z), "steel")
		_deco(Vector3(12.0, 2.6, 2.4), Vector3(168.0 if z < 0.0 else 200.0, 15.0, z), "container_b", Basis(Vector3.UP, 0.3))

static func _airfield() -> void:
	# Pista: losa oscura y marcas pintadas (sin colisión propia).
	_deco(Vector3(34.0, 0.12, 330.0), Vector3(-186.0, 0.02, 0.0), "asphalt_runway", Basis.IDENTITY, 0.02)
	for i: int in 13:
		_deco(Vector3(0.9, 0.04, 14.0), Vector3(-186.0, 0.11, -150.0 + i * 25.0), "paint", Basis.IDENTITY, 0.01)
	for e: float in [-1.0, 1.0]:
		for k: int in 6:
			_deco(Vector3(2.0, 0.04, 20.0), Vector3(-198.5 + k * 5.0, 0.11, e * 150.0), "paint", Basis.IDENTITY, 0.01)
	# Hangares: medio cilindro con costillas, abiertos hacia la pista
	for z: float in [-86.0, 0.0, 86.0]:
		var c := Vector3(-224.0, 0.0, z)
		A._solid(_root, "Hangar", Vector3(20.0, 13.0, 32.0), c + Vector3(0.0, 6.5, 0.0), "steel", Vector3.ZERO, Vector3.ZERO, false)
		_add("steel_silo", _half_pipe(16.0, 14.0, 20.0), Transform3D(Basis.IDENTITY, c))
		_deco(Vector3(0.6, 9.0, 22.0), c + Vector3(10.1, 4.5, 0.0), "steel_hazard")
	# Torre de control
	_block("Tower", Vector3(8.0, 26.0, 8.0), Vector3(-146.0, 13.0, -52.0), "concrete")
	_lathe("steel", [Vector2(5.0, 25.0), Vector2(8.4, 27.5), Vector2(8.4, 28.2)], Vector3(-146.0, 0.0, -52.0), 12)
	_lathe("window_band", [Vector2(8.0, 28.2), Vector2(8.6, 31.6)], Vector3(-146.0, 0.0, -52.0), 12)
	_lathe("steel", [Vector2(9.2, 31.6), Vector2(9.2, 32.6), Vector2(3.0, 33.6), Vector2(0.5, 34.0), Vector2(0.3, 42.0)], Vector3(-146.0, 0.0, -52.0), 12)
	# Plataforma de la tercera baliza
	A._deck(_root, "RadarDeck", Vector3(18.0, 2.0, 18.0), Vector3(-150.0, 19.0, 40.0))
	A._solid(_root, "RadarDeck_Support", Vector3(6.0, 18.0, 6.0), Vector3(-150.0, 9.0, 40.0), "steel")
	A._ramp(_root, "RadarRamp", 20.0, 29.0, 8.0, Vector3(-150.0, 0.0, 49.0))
	for c: Array in [[Vector3(-160.0, 0.0, -100.0), 20.0], [Vector3(-156.0, 0.0, -6.0), 84.0], [Vector3(-162.0, 0.0, 78.0), -30.0], [Vector3(-150.0, 0.0, 106.0), 95.0]]:
		_breakable("truck", c[0], c[1], "container_c")
	_breakable("tank", Vector3(-208.0, 0.0, -44.0), 0.0)
	_breakable("tank", Vector3(-208.0, 0.0, 44.0), 0.0)
	_low(Vector3(-140.0, 0.0, -84.0), 90.0)
	_low(Vector3(-140.0, 0.0, 74.0), 90.0)

## Media cubierta cilíndrica (eje X) con tapas: hangares del aeródromo.
static func _half_pipe(r: float, h: float, length: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg: int = 14
	for i: int in seg:
		var a0: float = PI * i / seg
		var a1: float = PI * (i + 1) / seg
		var p0 := Vector3(0.0, sin(a0) * h, cos(a0) * r)
		var p1 := Vector3(0.0, sin(a1) * h, cos(a1) * r)
		var n := Vector3(0.0, (sin(a0) + sin(a1)) * 0.5 * r, (cos(a0) + cos(a1)) * 0.5 * h).normalized()
		var x := Vector3(length * 0.5, 0.0, 0.0)
		for v: Vector3 in [p0 - x, p0 + x, p1 + x, p0 - x, p1 + x, p1 - x]:
			st.set_normal(n)
			st.set_color(Color.BLACK)
			st.set_uv(Vector2.ZERO)
			st.add_vertex(v)
		for s: float in [-1.0, 1.0]:
			var fan: Array = [Vector3.ZERO, p1, p0] if s > 0.0 else [Vector3.ZERO, p0, p1]
			for v: Vector3 in fan:
				st.set_normal(Vector3(s, 0.0, 0.0))
				st.set_color(Color.BLACK)
				st.set_uv(Vector2.ZERO)
				st.add_vertex(v + x * s)
	return st.commit()

static func _heights() -> void:
	# Dos filas de torres con calles de 20 m; las dos de 18 m llevan balizas en la azotea.
	var rows: Array = [
		[Vector3(-78, 0, 152), Vector3(20, 18, 20)], [Vector3(-40, 0, 150), Vector3(18, 34, 18)], [Vector3(40, 0, 150), Vector3(18, 28, 18)],
		[Vector3(78, 0, 152), Vector3(20, 18, 20)], [Vector3(-104, 0, 200), Vector3(22, 40, 20)], [Vector3(-62, 0, 204), Vector3(20, 26, 22)],
		[Vector3(-30, 0, 206), Vector3(16, 46, 18)], [Vector3(30, 0, 206), Vector3(16, 38, 18)], [Vector3(64, 0, 204), Vector3(20, 50, 22)],
		[Vector3(106, 0, 200), Vector3(22, 30, 20)]]
	for i: int in rows.size():
		var p: Vector3 = rows[i][0]
		var s: Vector3 = rows[i][1]
		_building("Tower_%d" % i, s, p)
		if s.y > 20.0:   # caseta, tanque de agua y antena: silueta de azotea
			_deco(Vector3(6.0, 3.4, 5.0), p + Vector3(-s.x * 0.22, s.y + 1.7, 0.0), "concrete_dark")
			_lathe("steel_silo", [Vector2(1.9, s.y + 1.2), Vector2(1.9, s.y + 4.4), Vector2(0.4, s.y + 5.4)], p + Vector3(s.x * 0.25, 0.0, -s.z * 0.2), 12)
			_deco(Vector3(0.25, 9.0, 0.25), p + Vector3(0.0, s.y + 4.5, s.z * 0.3), "steel")
		else:
			_deco(Vector3(s.x - 1.0, 0.1, 1.0), p + Vector3(0.0, s.y + 0.05, s.z * 0.42), "steel_hazard")
	# Rampas a las dos azoteas con baliza: los robots de tierra suben sin volar.
	for sx: float in [-1.0, 1.0]:
		A._ramp(_root, "RoofRamp", 18.0, 27.0, 8.0, Vector3(sx * 72.0, 0.0, 162.0))
	# Puentes peatonales caídos entre torres
	_deco(Vector3(24.0, 1.0, 4.0), Vector3(-59.0, 8.0, 151.0), "concrete_dark", Basis(Vector3.FORWARD, 0.42))
	_deco(Vector3(24.0, 1.0, 4.0), Vector3(59.0, 9.0, 151.0), "concrete_dark", Basis(Vector3.FORWARD, -0.42))
	for c: Array in [[Vector3(-14.0, 0.0, 176.0), 0.0], [Vector3(16.0, 0.0, 182.0), 12.0], [Vector3(-84.0, 0.0, 178.0), 0.0], [Vector3(84.0, 0.0, 178.0), 0.0]]:
		_low(c[0], c[1])
	_breakable("truck", Vector3(8.0, 0.0, 212.0), 14.0, "container_b")
	_breakable("truck", Vector3(-10.0, 0.0, 148.0), -20.0, "container_a")

static func _fuel() -> void:
	for c: Vector3 in [Vector3(168, 0, -204), Vector3(196, 0, -210), Vector3(214, 0, -182)]:
		_lathe("steel_silo", [Vector2(9.0, 0.0), Vector2(9.0, 11.0), Vector2(8.6, 11.6), Vector2(1.0, 13.4)], c, 26)
		_lathe("steel_hazard", [Vector2(9.1, 9.4), Vector2(9.2, 9.6), Vector2(9.2, 10.4), Vector2(9.1, 10.6)], c, 26)
		A._solid(_root, "BigTank", Vector3(16.0, 12.0, 16.0), c + Vector3(0.0, 6.0, 0.0), "steel_silo", Vector3.ZERO, Vector3.ZERO, false)
	for c: Vector3 in [Vector3(158, 0, -164), Vector3(170, 0, -160), Vector3(182, 0, -168), Vector3(148, 0, -186), Vector3(190, 0, -142)]:
		_breakable("tank", c, 0.0)
	_low(Vector3(140.0, 0.0, -160.0), 60.0)

## Mecha gigante derribado: punto de referencia que se ve desde todo el mapa.
static func _fallen() -> void:
	# Sentado contra la esquina, mirando al centro de la ciudad.
	var c := Vector3(-198.0, 0.0, -198.0)
	var yaw: float = -PI * 0.75
	var b := Basis(Vector3.UP, yaw)
	var mesh: Mesh = _colossus()
	var tilt := b * Basis.from_euler(Vector3(0.34, 0.0, 0.10))
	var low: float = (Transform3D(tilt, Vector3.ZERO) * mesh.get_aabb()).position.y
	var mi := A._mesh(_root, "Colossus", mesh, c + Vector3(0.0, -low - 5.0, 0.0), "steel_relic")
	mi.basis = tilt
	A._solid(_root, "FallenBody", Vector3(26.0, 24.0, 16.0), c + Vector3(0.0, 12.0, 0.0), "steel", Vector3(0.0, rad_to_deg(yaw), 0.0), Vector3.ZERO, false)
	A._solid(_root, "FallenLegs", Vector3(20.0, 7.0, 20.0), c + b * Vector3(0.0, 3.5, -17.0), "steel", Vector3(0.0, rad_to_deg(yaw), 0.0), Vector3.ZERO, false)
	_low(Vector3(-140.0, 0.0, -168.0), 30.0)
	_low(Vector3(-204.0, 0.0, -142.0), 0.0)

## El propio TITÁN-01, casi cuatro veces más grande y con la pose de caído, en una sola malla.
static func _colossus() -> Mesh:
	var path: String = "res://art/env/fallen_colossus.res"
	var vis: Node3D = ChassisBuilder.build_visual(load("res://data/chassis/titan01.tres"))
	var robot := vis.get_node("RobotForm") as Node3D
	for e: Array in [["Hip_L", Vector3(1.05, 0.0, 0.22)], ["Knee_L", Vector3(-0.35, 0.0, 0.0)], ["Hip_R", Vector3(1.25, 0.0, -0.25)], ["Knee_R", Vector3(-1.1, 0.0, 0.0)],
			["Shoulder_L", Vector3(0.25, 0.0, 0.35)], ["Elbow_L", Vector3(0.5, 0.0, 0.0)], ["Shoulder_R", Vector3(0.7, 0.0, -0.3)], ["Elbow_R", Vector3(0.9, 0.0, 0.0)], ["Neck", Vector3(-0.45, 0.35, 0.2)]]:
		var piv := robot.find_child(e[0], true, false) as Node3D
		if piv != null:
			piv.rotation = e[1]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n: Node in robot.find_children("*", "MeshInstance3D", true, false):
		var m := n as MeshInstance3D
		if m.mesh == null or String(m.name).contains("Flame") or String(m.name).contains("Plume"):
			continue
		var xf := Transform3D.IDENTITY
		var shown: bool = true
		var q: Node = m
		while q != robot:
			xf = (q as Node3D).transform * xf
			shown = shown and (q as Node3D).visible
			q = q.get_parent()
		if not shown:
			continue
		for i: int in m.mesh.get_surface_count():
			# Solo posición y normal: lo demás (UV, zonas de daño) no se usa aquí.
			var src: Array = m.mesh.surface_get_arrays(i)
			var arr: Array = []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = src[Mesh.ARRAY_VERTEX]
			arr[Mesh.ARRAY_NORMAL] = src[Mesh.ARRAY_NORMAL]
			arr[Mesh.ARRAY_INDEX] = src[Mesh.ARRAY_INDEX]
			var tmp := ArrayMesh.new()
			tmp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			st.append_from(tmp, 0, Transform3D(Basis.from_scale(Vector3.ONE * 3.6)) * xf)
	var out: ArrayMesh = st.commit()
	vis.free()
	ResourceSaver.save(out, path, ResourceSaver.FLAG_COMPRESS)
	out.take_over_path(path)
	return out

static func _plaza() -> void:
	var c := Vector3(182.0, 0.0, 182.0)
	_lathe("concrete", [Vector2(17.0, 0.0), Vector2(17.0, 0.5), Vector2(15.0, 0.5), Vector2(15.0, 0.25), Vector2(6.0, 0.25), Vector2(6.0, 2.4), Vector2(4.4, 2.8)], c, 32)
	_add("concrete", HullMesh.shaped(Vector3(5.0, 30.0, 5.0), {"top": Vector2(0.5, 0.5)}), Transform3D(Basis.IDENTITY, c + Vector3(0.0, 17.5, 0.0)))
	_deco(Vector3(3.2, 0.8, 3.2), c + Vector3(0.0, 26.0, 0.0), "lamp")
	A._solid(_root, "Obelisk", Vector3(8.0, 30.0, 8.0), c + Vector3(0.0, 15.0, 0.0), "concrete", Vector3.ZERO, Vector3.ZERO, false)
	for k: int in 6:
		var a: float = TAU * k / 6.0 + 0.3
		_low(c + Vector3(cos(a), 0.0, sin(a)) * 32.0, -rad_to_deg(a) + 90.0, 14.0)
	_building("Museum", Vector3(26.0, 15.0, 14.0), Vector3(212.0, 0.0, 226.0))

static func _rail() -> void:
	for t: int in 3:
		var x: float = -212.0 + t * 24.0
		for s: float in [-0.9, 0.9]:
			_deco(Vector3(0.25, 0.3, 96.0), Vector3(x + s, 0.15, 184.0), "steel", Basis.IDENTITY, 0.03)
		for i: int in 5:
			var p := Vector3(x, 0.0, 146.0 + i * 19.0)
			if (i + t) % 4 == 1:
				continue
			if (i * 3 + t) % 5 == 0:
				_breakable("container", p, 90.0, "container_b")
				continue
			A._solid(_root, "Wagon", Vector3(4.4, 5.4, 15.0), p + Vector3(0.0, 2.7, 0.0), "steel", Vector3.ZERO, Vector3.ZERO, false)
			_deco(Vector3(4.2, 4.0, 14.6), p + Vector3(0.0, 3.4, 0.0), ["container_a", "container_c", "steel"][(i + t) % 3], Basis.IDENTITY, 0.2)
			_deco(Vector3(3.2, 1.0, 13.0), p + Vector3(0.0, 0.9, 0.0), "concrete_dark")

## Restos del muro viejo entre el centro y los distritos: dan cobertura y dejan pasar.
static func _ruins() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	for side: int in 4:
		var b := Basis(Vector3.UP, PI * 0.5 * side)
		for s: float in [-1.0, 1.0]:
			for seg: Array in [[52.0, 18.0], [92.0, 22.0]]:
				var p: Vector3 = b * Vector3(s * float(seg[0]), 0.0, -121.0)
				var h: float = rng.randf_range(8.0, 17.0)
				_block("OldWall", Vector3(seg[1], h, 2.4), p + Vector3(0.0, h * 0.5, 0.0), "concrete_dark", 90.0 * side)
				for k: int in 3:   # almenas rotas
					var w: float = float(seg[1]) / 3.0
					var hh: float = rng.randf_range(0.8, 5.0)
					_deco(Vector3(w - 0.3, hh, 2.0), p + b * Vector3((k - 1) * w, 0.0, 0.0) + Vector3(0.0, h + hh * 0.5 - 0.3, 0.0), "concrete_dark", b)
