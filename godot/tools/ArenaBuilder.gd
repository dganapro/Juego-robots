@tool
class_name ArenaBuilder
extends RefCounted
## Arena "Distrito 7": ciudad industrial destruida a escala de mechas (GV-3 = 8 m).
## Mantiene EXACTAMENTE las mismas colisiones y puntos de aparición que la arena
## de prototipo (coberturas, plataformas, rampa, muros), así que la jugabilidad y
## las pruebas no cambian; lo que cambia es la lectura visual:
##  · Suelo de asfalto agrietado con avenida, líneas y paso de cebra (shader).
##  · Coberturas bajas = barreras de hormigón tipo "jersey" biseladas.
##  · Coberturas altas = bloques de edificio en ruinas con ventanas (shader, sin geometría extra).
##  · Plataformas = estructuras de acero industrial con franjas de peligro.
##  · Escalón = pila de contenedores. Contenedores apilados contra los muros.
##  · Fuera de los muros: horizonte de edificios (MultiMesh, sin colisión).
##  · Escombros, farolas y cráteres con MultiMesh / mallas compartidas.
## Rendimiento: StaticBody3D + BoxShape3D (en vez de CSG), mallas biseladas en
## caché (BevelMesh), 6 materiales compartidos y una sola luz con sombras.

const HALF: float = 120.0
const WALL_H: float = 26.0
const WALL_T: float = 2.0
const L := preload("res://scripts/core/CollisionLayers.gd")
## Coberturas (tamaño, posición, giro Y). Compartidas por la geometría y sus bordes.
const LOW_COVER: Array = [
	[Vector3(14.0, 4.0, 3.0), Vector3(0.0, 0.0, 45.0), 0.0], [Vector3(10.0, 4.0, 3.0), Vector3(-28.0, 0.0, 30.0), 25.0],
	[Vector3(10.0, 4.0, 3.0), Vector3(28.0, 0.0, 30.0), -25.0], [Vector3(3.0, 4.0, 12.0), Vector3(-18.0, 0.0, -5.0), 0.0],
	[Vector3(3.0, 4.0, 12.0), Vector3(18.0, 0.0, -5.0), 0.0], [Vector3(16.0, 4.0, 3.0), Vector3(0.0, 0.0, -30.0), 0.0],
	[Vector3(8.0, 4.0, 3.0), Vector3(-75.0, 0.0, 55.0), 40.0], [Vector3(8.0, 4.0, 3.0), Vector3(80.0, 0.0, 60.0), -35.0],
]
const HIGH_COVER: Array = [
	[Vector3(8.0, 16.0, 8.0), Vector3(-40.0, 0.0, 10.0), 0.0], [Vector3(8.0, 16.0, 8.0), Vector3(40.0, 0.0, 10.0), 0.0],
	[Vector3(6.0, 16.0, 18.0), Vector3(-95.0, 0.0, -10.0), 0.0], [Vector3(6.0, 16.0, 18.0), Vector3(95.0, 0.0, 15.0), 0.0],
	[Vector3(20.0, 16.0, 6.0), Vector3(-20.0, 0.0, -70.0), 0.0], [Vector3(10.0, 24.0, 10.0), Vector3(30.0, 0.0, 70.0), 0.0],
]

static var _m: Dictionary = {}

static func build() -> Node3D:
	_make_materials()
	var root := Node3D.new()
	root.name = "Arena"
	_environment(root)
	var geo := Node3D.new()
	geo.name = "Geometry"
	root.add_child(geo)
	_ground(geo)
	_walls(geo)
	_low_cover(geo)
	_high_cover(geo)
	_platforms(geo)
	_wall_containers(geo)
	var deco := Node3D.new()
	deco.name = "Decor"
	root.add_child(deco)
	_skyline(deco)
	_rubble(deco)
	_street_lamps(deco)
	_curbs(deco)
	_craters(deco)
	_cover_edges(deco)
	_spawns(root)
	return root

# =====================================================================
# Materiales compartidos (.tres en art/env/)
# =====================================================================
static func _shader_mat(path: String, shader: String, params: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(shader)
	for k: String in params:
		m.set_shader_parameter(StringName(k), params[k])
	ResourceSaver.save(m, path)
	m.take_over_path(path)
	return m

static func _make_materials() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://art/env"))
	_m["asphalt"] = _shader_mat("res://art/env/m_asphalt.tres", "res://art/env/asphalt.gdshader", {})
	_m["asphalt_far"] = _shader_mat("res://art/env/m_asphalt_far.tres", "res://art/env/asphalt.gdshader",
		{"road_half_width": 400.0, "puddle_amount": 0.1, "base_color": Color(0.11, 0.11, 0.115)})
	_m["concrete"] = _shader_mat("res://art/env/m_concrete.tres", "res://art/env/concrete.gdshader", {})
	_m["concrete_windows"] = _shader_mat("res://art/env/m_concrete_windows.tres", "res://art/env/concrete.gdshader",
		{"windows": 1.0, "base_color": Color(0.46, 0.45, 0.43), "scorch": 0.35})
	_m["concrete_dark"] = _shader_mat("res://art/env/m_concrete_dark.tres", "res://art/env/concrete.gdshader",
		{"base_color": Color(0.34, 0.33, 0.32), "panel_size": 4.0})
	_m["steel"] = _shader_mat("res://art/env/m_steel.tres", "res://art/env/steel.gdshader",
		{"paint_color": Color(0.36, 0.38, 0.4), "rib_strength": 0.15, "rust": 0.3})
	_m["steel_hazard"] = _shader_mat("res://art/env/m_steel_hazard.tres", "res://art/env/steel.gdshader",
		{"paint_color": Color(0.36, 0.38, 0.4), "hazard": 1.0, "rib_strength": 0.0, "rust": 0.25})
	_m["container_a"] = _shader_mat("res://art/env/m_container_orange.tres", "res://art/env/steel.gdshader",
		{"paint_color": Color(0.7, 0.32, 0.12), "rib_frequency": 2.6, "rib_strength": 0.6})
	_m["container_b"] = _shader_mat("res://art/env/m_container_blue.tres", "res://art/env/steel.gdshader",
		{"paint_color": Color(0.14, 0.27, 0.45), "rib_frequency": 2.6, "rib_strength": 0.6})
	_m["container_c"] = _shader_mat("res://art/env/m_container_green.tres", "res://art/env/steel.gdshader",
		{"paint_color": Color(0.2, 0.36, 0.24), "rib_frequency": 2.6, "rib_strength": 0.6, "rust": 0.5})
	var lamp := StandardMaterial3D.new()
	lamp.albedo_color = Color(0.2, 0.2, 0.18)
	lamp.emission_enabled = true
	lamp.emission = Color(1.0, 0.78, 0.45)
	lamp.emission_energy_multiplier = 3.0
	ResourceSaver.save(lamp, "res://art/env/m_lamp.tres")
	lamp.take_over_path("res://art/env/m_lamp.tres")
	_m["lamp"] = lamp
	var crater := StandardMaterial3D.new()
	crater.albedo_color = Color(0.035, 0.032, 0.03)
	crater.roughness = 1.0
	ResourceSaver.save(crater, "res://art/env/m_crater.tres")
	crater.take_over_path("res://art/env/m_crater.tres")
	_m["crater"] = crater

# =====================================================================
# Iluminación: atardecer contaminado, una sola luz con sombras, ACES
# =====================================================================
static func _environment(root: Node3D) -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-36.0, -38.0, 0.0)
	sun.light_color = Color(1.0, 0.87, 0.72)
	sun.light_energy = 1.85
	sun.light_angular_distance = 0.8
	sun.shadow_enabled = true
	sun.shadow_blur = 1.2
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.4
	# 2 cortes y 180 m: sombras nítidas cerca sin pagar 4 pasadas (portátil/web).
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 180.0
	root.add_child(sun)

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.17, 0.24, 0.36)
	sky_mat.sky_horizon_color = Color(0.74, 0.6, 0.47)
	sky_mat.ground_horizon_color = Color(0.42, 0.36, 0.31)
	sky_mat.ground_bottom_color = Color(0.1, 0.09, 0.085)
	sky_mat.sun_angle_max = 18.0
	sky_mat.sky_curve = 0.12
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.62  # menos ambiente = más contraste de volumen
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.tonemap_white = 6.0
	env.ssao_enabled = true            # solo Forward+ (la web lo ignora sin coste)
	env.ssao_radius = 2.5
	env.ssao_intensity = 1.4
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.15
	env.fog_enabled = true
	env.fog_light_color = Color(0.58, 0.52, 0.47)
	env.fog_density = 0.0026
	env.fog_aerial_perspective = 0.55
	env.fog_sky_affect = 0.55
	# Niebla de altura: polvo y humo a ras de suelo, da profundidad sin coste de luces.
	env.fog_height = 4.0
	env.fog_height_density = 0.009  # 0.018 lavaba de beige a los zombis a media distancia
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	root.add_child(we)

# =====================================================================
# Geometría con colisión (capa 1)
# =====================================================================
static func _solid(parent: Node, n: String, size: Vector3, pos: Vector3, mat: String, rot_deg: Vector3 = Vector3.ZERO,
		visual_offset: Vector3 = Vector3.ZERO, visual: bool = true) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = n
	body.collision_layer = L.SCENERY
	body.collision_mask = 0
	body.position = pos
	body.rotation_degrees = rot_deg
	parent.add_child(body)
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	if visual:
		_mesh(body, "Mesh", BevelMesh.box(size, minf(0.35, minf(size.x, minf(size.y, size.z)) * 0.1)), visual_offset, mat)
	return body

static func _mesh(parent: Node, n: String, mesh: Mesh, pos: Vector3, mat: String, rot_deg: Vector3 = Vector3.ZERO, shadows: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	mi.mesh = mesh
	mi.material_override = _m[mat]
	mi.position = pos
	mi.rotation_degrees = rot_deg
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func _ground(geo: Node3D) -> void:
	var body := StaticBody3D.new()
	body.name = "Floor"
	body.collision_layer = L.SCENERY
	body.collision_mask = 0
	body.position = Vector3(0.0, -1.0, 0.0)
	geo.add_child(body)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(HALF * 2.0, 2.0, HALF * 2.0)
	cs.shape = shape
	body.add_child(cs)
	var plane := PlaneMesh.new()
	plane.size = Vector2(HALF * 2.0, HALF * 2.0)
	_mesh(body, "Asphalt", plane, Vector3(0.0, 1.0, 0.0), "asphalt", Vector3.ZERO, false)
	# Suelo exterior (se ve sobre los muros) sin colisión
	var outer := PlaneMesh.new()
	outer.size = Vector2(900.0, 900.0)
	_mesh(geo, "OuterGround", outer, Vector3(0.0, -0.05, 0.0), "asphalt_far", Vector3.ZERO, false)

static func _walls(geo: Node3D) -> void:
	var walls := Node3D.new()
	walls.name = "Walls"
	geo.add_child(walls)
	var wy: float = WALL_H * 0.5
	var long_size := Vector3(HALF * 2.0 + WALL_T * 2.0, WALL_H, WALL_T)
	var side_size := Vector3(WALL_T, WALL_H, HALF * 2.0)
	_solid(walls, "Wall_North", long_size, Vector3(0.0, wy, -HALF - WALL_T * 0.5), "concrete_dark")
	_solid(walls, "Wall_South", long_size, Vector3(0.0, wy, HALF + WALL_T * 0.5), "concrete_dark")
	_solid(walls, "Wall_West", side_size, Vector3(-HALF - WALL_T * 0.5, wy, 0.0), "concrete_dark")
	_solid(walls, "Wall_East", side_size, Vector3(HALF + WALL_T * 0.5, wy, 0.0), "concrete_dark")
	# Contrafuertes cada 30 m (rompen la superficie plana del muro)
	var buttress: ArrayMesh = BevelMesh.box(Vector3(3.0, WALL_H + 2.0, 3.0), 0.3)
	for i: int in 9:
		var t: float = -HALF + i * 30.0
		for p: Vector3 in [Vector3(t, 0, -HALF - 1.0), Vector3(t, 0, HALF + 1.0), Vector3(-HALF - 1.0, 0, t), Vector3(HALF + 1.0, 0, t)]:
			_mesh(walls, "Buttress", buttress, p + Vector3(0.0, WALL_H * 0.5 + 1.0, 0.0), "concrete")

## Coberturas bajas (4 m): barreras "jersey" de hormigón (base ancha + cuerpo).
static func _low_cover(geo: Node3D) -> void:
	var low := Node3D.new()
	low.name = "LowCover"
	geo.add_child(low)
	var list: Array = LOW_COVER
	for i: int in list.size():
		var e: Array = list[i]
		var size: Vector3 = e[0]
		var body := _solid(low, "Low_%02d" % (i + 1), size, (e[1] as Vector3) + Vector3(0.0, size.y * 0.5, 0.0), "concrete", Vector3(0.0, e[2], 0.0), Vector3.ZERO, false)
		var base := Vector3(size.x, size.y * 0.35, size.z)
		var top := Vector3(size.x - 0.2, size.y * 0.68, size.z * 0.62) if size.x > size.z else Vector3(size.x * 0.62, size.y * 0.68, size.z - 0.2)
		_mesh(body, "Base", BevelMesh.box(base, 0.25), Vector3(0.0, -size.y * 0.5 + base.y * 0.5, 0.0), "concrete")
		_mesh(body, "Body", BevelMesh.box(top, 0.22), Vector3(0.0, size.y * 0.5 - top.y * 0.5, 0.0), "concrete")

## Coberturas altas: bloques de edificio en ruinas con fachada de ventanas.
static func _high_cover(geo: Node3D) -> void:
	var high := Node3D.new()
	high.name = "HighCover"
	geo.add_child(high)
	var list: Array = HIGH_COVER
	for i: int in list.size():
		var e: Array = list[i]
		var size: Vector3 = e[0]
		var body := _solid(high, "High_%02d" % (i + 1), size, (e[1] as Vector3) + Vector3(0.0, size.y * 0.5, 0.0), "concrete_windows")
		# Losa de techo derrumbada e inclinada (lectura de "ruina")
		var slab := Vector3(size.x * 0.9, 0.6, size.z * 0.7)
		_mesh(body, "BrokenSlab", BevelMesh.box(slab, 0.2), Vector3(size.x * 0.08, size.y * 0.5 + 0.6, -size.z * 0.1), "concrete_dark",
			Vector3(9.0 + i * 3.0, 0.0, -7.0))
		# Cornisa
		_mesh(body, "Cornice", BevelMesh.box(Vector3(size.x + 0.6, 0.5, size.z + 0.6), 0.15), Vector3(0.0, size.y * 0.5 - 0.25, 0.0), "concrete")

## Plataformas industriales de acero (mismas colisiones que la arena anterior).
static func _platforms(geo: Node3D) -> void:
	var plats := Node3D.new()
	plats.name = "Platforms"
	geo.add_child(plats)
	_deck(plats, "Platform_12m", Vector3(22.0, 2.0, 22.0), Vector3(-60.0, 11.0, -25.0))
	_solid(plats, "Platform_12m_Support", Vector3(6.0, 10.0, 6.0), Vector3(-60.0, 5.0, -25.0), "steel")
	_ramp(plats, "Ramp_12m", 12.0, 36.0, 10.0, Vector3(-60.0, 0.0, -14.0))
	# Escalón: pila de contenedores (colisión 12 × 10 × 12)
	var step := _solid(plats, "Step_10m", Vector3(12.0, 10.0, 12.0), Vector3(42.0, 5.0, -8.0), "steel", Vector3.ZERO, Vector3.ZERO, false)
	var c_size := Vector3(12.0, 2.5, 3.0)
	var mats: Array[String] = ["container_a", "container_b", "container_c"]
	for row: int in 4:
		for col: int in 4:
			_mesh(step, "Container_%d_%d" % [row, col], BevelMesh.box(c_size, 0.12), Vector3(0.0, -5.0 + 1.25 + row * 2.5, -4.5 + col * 3.0),
				mats[(row + col) % 3], Vector3(0.0, 90.0 * (row % 2), 0.0))
	_deck(plats, "Platform_22m", Vector3(24.0, 2.0, 24.0), Vector3(62.0, 21.0, -42.0))
	_solid(plats, "Platform_22m_Support", Vector3(8.0, 20.0, 8.0), Vector3(62.0, 10.0, -42.0), "steel")
	_deck(plats, "Platform_34m", Vector3(16.0, 2.0, 16.0), Vector3(0.0, 33.0, -95.0))
	_solid(plats, "Platform_34m_Support", Vector3(5.0, 32.0, 5.0), Vector3(0.0, 16.0, -95.0), "steel")

static func _deck(parent: Node3D, n: String, size: Vector3, pos: Vector3) -> void:
	var body := _solid(parent, n, size, pos, "steel")
	# Borde con franjas de peligro y barandas
	var rail := Vector3(size.x, 0.5, 0.4)
	for s: float in [-1.0, 1.0]:
		_mesh(body, "EdgeX", BevelMesh.box(rail, 0.1), Vector3(0.0, size.y * 0.5 + 0.25, s * (size.z * 0.5 - 0.2)), "steel_hazard")
		_mesh(body, "EdgeZ", BevelMesh.box(Vector3(0.4, 0.5, size.z), 0.1), Vector3(s * (size.x * 0.5 - 0.2), size.y * 0.5 + 0.25, 0.0), "steel_hazard")
	# Patas en las esquinas (lectura de estructura)
	var leg_h: float = pos.y - size.y * 0.5
	if leg_h > 1.0:
		var leg: ArrayMesh = BevelMesh.box(Vector3(1.2, leg_h, 1.2), 0.15)
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				_mesh(body, "Leg", leg, Vector3(sx * (size.x * 0.5 - 1.0), -size.y * 0.5 - leg_h * 0.5, sz * (size.z * 0.5 - 1.0)), "steel")

static func _ramp(parent: Node3D, n: String, height: float, run: float, width: float, top_edge: Vector3) -> void:
	var thickness: float = 1.0
	var length: float = sqrt(run * run + height * height)
	var angle: float = atan2(height, run)
	var center := Vector3(top_edge.x, height * 0.5 - (thickness * 0.5) / cos(angle), top_edge.z + run * 0.5)
	_solid(parent, n, Vector3(width, thickness, length), center, "steel_hazard", Vector3(rad_to_deg(angle), 0.0, 0.0))

## Contenedores apilados contra los muros (colisión, fuera de las zonas de juego).
static func _wall_containers(geo: Node3D) -> void:
	var stacks := Node3D.new()
	stacks.name = "WallContainers"
	geo.add_child(stacks)
	var c := Vector3(12.0, 2.6, 2.4)
	var mats: Array[String] = ["container_a", "container_b", "container_c"]
	var spots: Array = [[Vector3(-70, 0, 117.6), 0.0, 3], [Vector3(55, 0, 117.6), 0.0, 2], [Vector3(-40, 0, -117.6), 0.0, 2],
		[Vector3(85, 0, -117.6), 0.0, 3], [Vector3(117.6, 0, 70), 90.0, 2], [Vector3(-117.6, 0, -60), 90.0, 3]]
	var k: int = 0
	for s: Array in spots:
		for h: int in int(s[2]):
			_solid(stacks, "Stack_%d" % k, c, (s[0] as Vector3) + Vector3(0.0, 1.3 + h * 2.6, 0.0), mats[(k + h) % 3], Vector3(0.0, s[1] + (6.0 if h % 2 else 0.0), 0.0))
			k += 1

# =====================================================================
# Decoración sin colisión (MultiMesh: 1 llamada de dibujo por tipo)
# =====================================================================
static func _multimesh(parent: Node3D, n: String, mesh: Mesh, mat: String, transforms: Array[Transform3D], shadows: bool) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i: int in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = n
	mmi.multimesh = mm
	mmi.material_override = _m[mat]
	if not shadows:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)

## Horizonte de edificios fuera de los muros (4 tamaños = 4 llamadas de dibujo).
static func _skyline(deco: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var sizes: Array[Vector3] = [Vector3(30, 60, 26), Vector3(22, 90, 22), Vector3(40, 40, 30), Vector3(26, 75, 34)]
	var per: Array = [[], [], [], []]
	for i: int in 34:
		var ang: float = TAU * float(i) / 34.0 + rng.randf_range(-0.05, 0.05)
		var r: float = rng.randf_range(175.0, 245.0)
		var kind: int = rng.randi() % 4
		var h_scale: float = rng.randf_range(0.6, 1.25)
		var b := Basis(Vector3.UP, ang + rng.randf_range(-0.2, 0.2)).scaled(Vector3(1.0, h_scale, 1.0))
		# Algunos edificios inclinados/derrumbados
		if rng.randf() < 0.2:
			b = b.rotated(Vector3(cos(ang), 0, sin(ang)).cross(Vector3.UP).normalized(), deg_to_rad(rng.randf_range(4.0, 9.0)))
		var h: float = sizes[kind].y * h_scale
		(per[kind] as Array).append(Transform3D(b, Vector3(cos(ang) * r, h * 0.5 - 2.0, sin(ang) * r)))
	for k: int in 4:
		var list: Array[Transform3D] = []
		list.assign(per[k])
		_multimesh(deco, "Skyline_%d" % k, BevelMesh.box(sizes[k], 0.6), "concrete_windows", list, false)

## Escombros: cubos biselados escalados y girados (una sola malla compartida).
static func _rubble(deco: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var list: Array[Transform3D] = []
	var piles: Array[Vector3] = [Vector3(-40, 0, 18), Vector3(40, 0, 18), Vector3(-95, 0, 4), Vector3(95, 0, 28), Vector3(-20, 0, -62),
		Vector3(30, 0, 80), Vector3(-108, 0, 108), Vector3(108, 0, -108), Vector3(70, 0, 100), Vector3(-90, 0, -95)]
	for c: Vector3 in piles:
		for i: int in 16:
			var s := Vector3(rng.randf_range(0.6, 2.6), rng.randf_range(0.4, 1.4), rng.randf_range(0.6, 2.4))
			var b := Basis.from_euler(Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5))).scaled(s)
			var off := Vector3(rng.randf_range(-6.0, 6.0), s.y * 0.3, rng.randf_range(-6.0, 6.0))
			list.append(Transform3D(b, c + off))
	_multimesh(deco, "Rubble", BevelMesh.box(Vector3.ONE, 0.12), "concrete", list, true)

## Farolas a lo largo de la avenida (postes + cabezas emisivas, sin luces reales).
static func _street_lamps(deco: Node3D) -> void:
	var poles: Array[Transform3D] = []
	var heads: Array[Transform3D] = []
	for i: int in 9:
		var z: float = -96.0 + i * 24.0
		for s: float in [-1.0, 1.0]:
			if absf(z - 20.0) < 18.0:
				continue  # el cruce queda despejado
			var bent: float = 0.0 if (i + int(s)) % 4 != 0 else 0.35
			var b := Basis(Vector3.FORWARD, bent * s)
			poles.append(Transform3D(b, Vector3(s * 16.5, 6.0, z)))
			heads.append(Transform3D(b, Vector3(s * 16.5, 6.0, z) + b * Vector3(-s * 1.4, 6.0, 0.0)))
	_multimesh(deco, "LampPoles", BevelMesh.box(Vector3(0.35, 12.0, 0.35), 0.06), "steel", poles, true)
	_multimesh(deco, "LampHeads", BevelMesh.box(Vector3(2.4, 0.3, 0.7), 0.08), "lamp", heads, false)

## Bordillos de la avenida (escala humana junto a robots de 8 m). Sin colisión.
static func _curbs(deco: Node3D) -> void:
	var list: Array[Transform3D] = []
	for i: int in 24:
		var z: float = -108.0 + i * 9.0
		if absf(z - 20.0) < 17.0:
			continue
		for sx: float in [-1.0, 1.0]:
			list.append(Transform3D(Basis.IDENTITY, Vector3(sx * 14.9, 0.12, z)))
	_multimesh(deco, "Curbs", BevelMesh.box(Vector3(0.6, 0.25, 8.6), 0.06), "concrete", list, false)

static func _craters(deco: Node3D) -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.04
	disc.radial_segments = 24
	var list: Array[Transform3D] = []
	for c: Vector4 in [Vector4(-30, 0, 60, 7), Vector4(55, 0, 40, 5), Vector4(-60, 0, 10, 6), Vector4(10, 0, -55, 8), Vector4(80, 0, -80, 6), Vector4(-85, 0, 80, 5)]:
		list.append(Transform3D(Basis.IDENTITY.scaled(Vector3(c.w, 1.0, c.w * 0.85)), Vector3(c.x, 0.03, c.z)))
	_multimesh(deco, "Craters", disc, "crater", list, false)

# =====================================================================
# Puntos de aparición (idénticos a la arena de prototipo)
# =====================================================================
## Lectura de coberturas: franja de peligro en el borde superior de las bajas (dónde
## termina la cobertura) y zócalo oscuro al pie de las altas (contacto con el suelo =
## escala). 2 MultiMesh = 2 llamadas de dibujo, sin colisión ni luces.
static func _cover_edges(deco: Node3D) -> void:
	var caps: Array[Transform3D] = []
	for e: Array in LOW_COVER:
		var size: Vector3 = e[0]
		var b := Basis(Vector3.UP, deg_to_rad(float(e[2])))
		var long_x: bool = size.x > size.z
		var top_y: float = size.y + 0.12
		var span: float = (size.x if long_x else size.z) - 0.2
		var thick: float = (size.z if long_x else size.x) * 0.62 + 0.1
		var sc := Vector3(span, 0.24, thick) if long_x else Vector3(thick, 0.24, span)
		caps.append(Transform3D(b.scaled(sc), (e[1] as Vector3) + Vector3(0.0, top_y, 0.0)))
	var unit := BoxMesh.new()
	unit.size = Vector3.ONE
	_multimesh(deco, "CoverEdges", unit, "steel_hazard", caps, false)
	var skirts: Array[Transform3D] = []
	for e: Array in HIGH_COVER:
		var size: Vector3 = e[0]
		skirts.append(Transform3D(Basis.IDENTITY.scaled(Vector3(size.x + 0.9, 1.2, size.z + 0.9)), (e[1] as Vector3) + Vector3(0.0, 0.6, 0.0)))
	_multimesh(deco, "CoverSkirts", unit, "concrete_dark", skirts, false)

static func _marker(parent: Node, n: String, pos: Vector3) -> Marker3D:
	var m := Marker3D.new()
	m.name = n
	m.position = pos
	parent.add_child(m)
	return m

static func _spawns(root: Node3D) -> void:
	var spawns := Node3D.new()
	spawns.name = "Spawns"
	root.add_child(spawns)
	_marker(spawns, "PlayerSpawn", Vector3(0.0, 0.0, 80.0))
	_marker(spawns, "Enemy_Static", Vector3(0.0, 0.0, 10.0))
	_marker(spawns, "Enemy_Patrol", Vector3(-45.0, 0.0, -45.0))
	var patrol := Node3D.new()
	patrol.name = "PatrolPoints"
	spawns.add_child(patrol)
	_marker(patrol, "Patrol_A", Vector3(-45.0, 0.0, -45.0))
	_marker(patrol, "Patrol_B", Vector3(10.0, 0.0, -50.0))
	_marker(patrol, "Patrol_C", Vector3(10.0, 0.0, -85.0))
	_marker(patrol, "Patrol_D", Vector3(-55.0, 0.0, -85.0))
	_marker(spawns, "Enemy_Shooter", Vector3(62.0, 22.0, -42.0))
	var zs := Node3D.new()
	zs.name = "ZombieSpawns"
	spawns.add_child(zs)
	var zi: int = 0
	for k: int in 16:
		var ang: float = TAU * float(k) / 16.0
		var r: float = HALF - 12.0
		_marker(zs, "Z_%02d" % zi, Vector3(cos(ang) * r, 0.0, sin(ang) * r))
		zi += 1
	for c: Vector3 in [Vector3(-100, 0, -100), Vector3(100, 0, -100), Vector3(-100, 0, 100), Vector3(100, 0, 100)]:
		_marker(zs, "Z_%02d" % zi, c)
		zi += 1
