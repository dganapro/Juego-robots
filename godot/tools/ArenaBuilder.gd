@tool
class_name ArenaBuilder
extends RefCounted
## Arena "Distrito 7": ciudad industrial destruida a escala de mechas (GV-3 = 8 m).
## El centro (±120 m) conserva las colisiones y puntos de aparición de siempre. Desde el
## 27-12-2026 los muros están en ±240 m (ArenaMap.HALF) y alrededor hay cuatro distritos
## y cuatro esquinas propias: ver ArenaDistricts.
##  · Suelo de asfalto agrietado con avenida, líneas y paso de cebra (shader).
##  · Coberturas bajas = barreras de hormigón tipo "jersey" biseladas.
##  · Coberturas altas = bloques de edificio en ruinas con ventanas (shader, sin geometría extra).
##  · Plataformas = estructuras de acero industrial con franjas de peligro.
##  · Escalón = pila de contenedores. Contenedores apilados contra los muros.
##  · Fuera de los muros: horizonte de edificios (MultiMesh, sin colisión).
##  · Escombros, farolas y cráteres con MultiMesh / mallas compartidas.
## Rendimiento: StaticBody3D + BoxShape3D (en vez de CSG), mallas biseladas en
## caché (BevelMesh), 6 materiales compartidos y una sola luz con sombras.

const HALF: float = ArenaMap.HALF
## Centro de la ciudad: la arena original.
const CORE: float = 120.0
const WALL_H: float = 26.0
const WALL_T: float = 2.0
## Niebla de altura base (Settings la restaura desde la metadata del Environment).
const FOG_HEIGHT_DENSITY: float = 0.006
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
	var root := ArenaMap.new()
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
	ArenaDistricts.build(geo)
	_bake_grid(root, geo)
	var deco := Node3D.new()
	deco.name = "Decor"
	root.add_child(deco)
	_skyline(deco)
	_far_city(deco)
	_rubble(deco)
	_street_lamps(deco)
	_curbs(deco)
	_craters(deco)
	_cover_edges(deco)
	# Salto visual: detalle industrial a escala humana (1 MultiMesh por familia, sin colisión).
	var ind := Node3D.new()
	ind.name = "Industrial"
	deco.add_child(ind)
	_wall_modules(ind)
	_ibeams(ind)
	_barrels(ind)
	_bollards(ind)
	_mini_jersey(ind)
	_hazard_marks(ind)
	_backdrop(ind)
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
		{"road_half_width": 400.0, "puddle_amount": 0.1, "base_color": Color(0.11, 0.11, 0.115), "landing_marks": 0.0})
	_m["concrete"] = _shader_mat("res://art/env/m_concrete.tres", "res://art/env/concrete.gdshader", {})
	_m["concrete_windows"] = _shader_mat("res://art/env/m_concrete_windows.tres", "res://art/env/concrete.gdshader",
		{"windows": 1.0, "base_color": Color(0.46, 0.45, 0.43), "scorch": 0.35})
	# Horizonte: hormigón más oscuro y quemado para que el fondo no se lea como bloques blancos.
	_m["concrete_far"] = _shader_mat("res://art/env/m_concrete_far.tres", "res://art/env/concrete.gdshader",
		{"windows": 1.0, "base_color": Color(0.3, 0.3, 0.31), "stain_color": Color(0.14, 0.14, 0.14), "scorch": 0.55, "window_glow": 1.2})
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
	_m["steel_relic"] = _shader_mat("res://art/env/m_steel_relic.tres", "res://art/env/steel.gdshader",
		{"paint_color": Color(0.3, 0.33, 0.36), "rib_strength": 0.0, "rust": 0.6, "grime_height": 9.0})
	_m["steel_silo"] = _shader_mat("res://art/env/m_steel_silo.tres", "res://art/env/steel.gdshader",
		{"paint_color": Color(0.55, 0.56, 0.55), "rib_frequency": 0.9, "rib_strength": 0.25, "rust": 0.4, "grime_height": 6.0})
	_m["steel_drum"] = _shader_mat("res://art/env/m_steel_drum.tres", "res://art/env/steel.gdshader",
		{"paint_color": Color(0.5, 0.2, 0.1), "rib_frequency": 3.0, "rib_strength": 0.4, "rust": 0.5, "grime_height": 0.6})
	var beacon := StandardMaterial3D.new()
	beacon.albedo_color = Color(0.25, 0.02, 0.02)
	beacon.emission_enabled = true
	beacon.emission = Color(1.0, 0.12, 0.08)
	beacon.emission_energy_multiplier = 5.0
	ResourceSaver.save(beacon, "res://art/env/m_beacon.tres")
	beacon.take_over_path("res://art/env/m_beacon.tres")
	_m["beacon"] = beacon
	var lamp := StandardMaterial3D.new()
	lamp.albedo_color = Color(0.2, 0.2, 0.18)
	lamp.emission_enabled = true
	lamp.emission = Color(1.0, 0.78, 0.45)
	lamp.emission_energy_multiplier = 3.0
	ResourceSaver.save(lamp, "res://art/env/m_lamp.tres")
	lamp.take_over_path("res://art/env/m_lamp.tres")
	_m["lamp"] = lamp
	_m["asphalt_runway"] = _shader_mat("res://art/env/m_asphalt_runway.tres", "res://art/env/asphalt.gdshader",
		{"road_half_width": 400.0, "puddle_amount": 0.0, "base_color": Color(0.075, 0.078, 0.085), "landing_marks": 0.0})
	for e: Array in [["paint", Color(0.82, 0.8, 0.72), Color.BLACK, 0.0], ["reactor_glow", Color(0.1, 0.35, 0.45), Color(0.35, 0.95, 1.0), 3.2],
			["window_band", Color(0.05, 0.12, 0.16), Color(0.45, 0.8, 1.0), 0.7]]:
		var sm := StandardMaterial3D.new()
		sm.albedo_color = e[1]
		sm.roughness = 0.7
		sm.emission_enabled = float(e[3]) > 0.0
		sm.emission = e[2]
		sm.emission_energy_multiplier = e[3]
		var path: String = "res://art/env/m_%s.tres" % e[0]
		ResourceSaver.save(sm, path)
		sm.take_over_path(path)
		_m[e[0]] = sm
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
	# Luz rasante industrial (~30° de elevación; 24° costaba +78 llamadas de sombra): sombras largas que dibujan el volumen
	# de mechas, vigas y pasarelas; cálida contra un relleno de cielo frío.
	sun.rotation_degrees = Vector3(-30.0, -38.0, 0.0)
	sun.light_color = Color(1.0, 0.78, 0.55)
	sun.light_energy = 2.6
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
	sky_mat.sky_top_color = Color(0.06, 0.13, 0.27)      # relleno frío desde arriba
	sky_mat.sky_horizon_color = Color(0.8, 0.53, 0.38)  # horizonte de polvo cálido
	sky_mat.ground_horizon_color = Color(0.3, 0.28, 0.3)
	sky_mat.ground_bottom_color = Color(0.09, 0.09, 0.09)
	sky_mat.sun_angle_max = 26.0
	sky_mat.sky_curve = 0.16
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.4, 0.52, 0.78)   # sombras frías contra el sol cálido
	env.ambient_light_sky_contribution = 0.35
	env.ambient_light_energy = 0.95  # sombras legibles: el jugador aparece a la sombra del muro
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.08
	env.tonemap_white = 6.0
	env.ssao_enabled = true            # solo Forward+ (la web lo ignora sin coste)
	env.ssao_radius = 2.2
	env.ssao_intensity = 1.6
	env.ssao_detail = 0.6
	# Glow solo para HDR real (visores, toberas, filos, balizas): sin bloom sobre todo
	# lo claro, así la escena y la interfaz no se emborronan.
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.25
	env.glow_hdr_scale = 2.0
	# Niebla exponencial (igual en Forward+, Mobile y Compatibility/web; la de profundidad
	# no se aplica en Compatibility): tono polvo/acero frío que separa siluetas y da
	# escala al fondo (silos, torres, horizonte) sin lavar de beige el primer plano.
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.38, 0.4, 0.48)
	env.fog_light_energy = 1.0
	env.fog_density = 0.0034
	env.fog_aerial_perspective = 0.6
	env.fog_sun_scatter = 0.18
	env.fog_sky_affect = 0.5
	# Niebla de altura baja: polvo a ras de suelo (Settings la apaga en Bajo).
	env.fog_height = 3.0
	env.fog_height_density = FOG_HEIGHT_DENSITY
	env.set_meta(&"fog_height_base", FOG_HEIGHT_DENSITY)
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
	outer.size = Vector2(1500.0, 1500.0)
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
	# Optimización: antes 36 MeshInstance3D (36 llamadas + sombras); ahora 1 MultiMesh.
	var bt: Array[Transform3D] = []
	for i: int in 17:
		var t: float = -HALF + i * 30.0
		for p: Vector3 in [Vector3(t, 0, -HALF - 1.0), Vector3(t, 0, HALF + 1.0), Vector3(-HALF - 1.0, 0, t), Vector3(HALF + 1.0, 0, t)]:
			bt.append(Transform3D(Basis.IDENTITY, p + Vector3(0.0, WALL_H * 0.5 + 1.0, 0.0)))
	_multimesh(walls, "Buttresses", buttress, "concrete", bt, true)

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
	var spots: Array = [[Vector3(-70, 0, 112.0), 0.0, 3], [Vector3(55, 0, 112.0), 0.0, 2], [Vector3(-40, 0, -112.0), 0.0, 2],
		[Vector3(85, 0, -112.0), 0.0, 3], [Vector3(112.0, 0, 70), 90.0, 2], [Vector3(-112.0, 0, -60), 90.0, 3],
		[Vector3(-130, 0, 237.0), 0.0, 3], [Vector3(140, 0, 237.0), 0.0, 2], [Vector3(-120, 0, -237.0), 0.0, 2], [Vector3(128, 0, -237.0), 0.0, 3]]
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
	# MultiMeshFill guarda las transformaciones en la .tscn (el buffer no sobrevive al
	# guardado en --headless: antes skyline, escombros, farolas, etc. salían invisibles).
	var mmi := MultiMeshFill.new()
	mmi.name = n
	mmi.multimesh = mm
	mmi.xforms = transforms
	mmi.material_override = _m[mat]
	if not shadows:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)

## Horizonte de edificios fuera de los muros (4 tamaños = 4 llamadas de dibujo).
static func _skyline(deco: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var sizes: Array[Vector3] = [Vector3(34, 76, 30), Vector3(26, 118, 26), Vector3(46, 52, 34), Vector3(30, 96, 38)]
	var per: Array = [[], [], [], []]
	for i: int in 52:
		var ang: float = TAU * float(i) / 52.0 + rng.randf_range(-0.04, 0.04)
		# Borde del cuadrado en esa dirección, más 45-120 m
		var r: float = HALF / maxf(absf(cos(ang)), absf(sin(ang))) + rng.randf_range(45.0, 120.0)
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
		_multimesh(deco, "Skyline_%d" % k, BevelMesh.box(sizes[k], 0.6), "concrete_far", list, false)

## Fondo lejano: la ciudad arrasada (400-700 m), dos cordilleras (760-1080 m) y columnas de humo.
## Una sola malla sin luz ni sombras (1 llamada de dibujo); el color de cada vértice ya trae la bruma.
static func _far_city(deco: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 29
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var haze := Color(0.93, 0.71, 0.42)
	# Cordilleras: la de atrás más alta y más comida por la bruma
	for ring: Array in [[1060.0, 210.0, 0.74, 72, 3.0], [820.0, 105.0, 0.52, 64, 11.0]]:
		var n: int = ring[3]
		var hs: PackedFloat32Array = []
		for i: int in n:
			var a: float = TAU * i / n
			hs.append(float(ring[1]) * (0.55 + 0.25 * sin(a * 3.0 + ring[4]) + 0.2 * sin(a * 7.0 + ring[4] * 2.0) + rng.randf_range(-0.14, 0.14)))
		for i: int in n:
			var a0: float = TAU * i / n
			var a1: float = TAU * (i + 1) / n
			var d0 := Vector3(cos(a0), 0.0, sin(a0)) * float(ring[0])
			var d1 := Vector3(cos(a1), 0.0, sin(a1)) * float(ring[0])
			var t0: Vector3 = d0 + Vector3.UP * hs[i]
			var t1: Vector3 = d1 + Vector3.UP * hs[(i + 1) % n]
			# Cada cara es plana y de un solo tono: roca de cómic
			var c1 := Color(0.62, 0.36, 0.20).lerp(haze, float(ring[2]) + rng.randf_range(-0.05, 0.05))
			var c2: Color = c1.darkened(0.10)
			_far_tri(st, d0 + Vector3.DOWN * 30.0, t0, t1, c1)
			_far_tri(st, d0 + Vector3.DOWN * 30.0, t1, d1 + Vector3.DOWN * 30.0, c2)
	# Torres rotas: corona partida en dos alturas, algunas inclinadas
	for i: int in 96:
		var a: float = TAU * i / 96.0 + rng.randf_range(-0.03, 0.03)
		var r: float = rng.randf_range(400.0, 700.0)
		var h: float = rng.randf_range(60.0, 190.0) * (1.25 if i % 9 == 0 else 1.0)
		var w: float = rng.randf_range(20.0, 44.0)
		var col := Color(0.40, 0.27, 0.22).lerp(haze, lerpf(0.30, 0.58, (r - 400.0) / 300.0))
		var b := Basis(Vector3.UP, a + rng.randf_range(-0.5, 0.5))
		if i % 5 == 0:
			b = Basis(Vector3(sin(a), 0.0, -cos(a)), rng.randf_range(-0.22, 0.22)) * b
		var o := Vector3(cos(a) * r, -4.0, sin(a) * r)
		_far_box(st, Transform3D(b, o), Vector3(w * 0.55, h, w * 0.8), Vector3(-w * 0.22, 0.0, 0.0), col)
		_far_box(st, Transform3D(b, o), Vector3(w * 0.5, h * rng.randf_range(0.55, 0.88), w * 0.8), Vector3(w * 0.28, 0.0, 0.0), col.darkened(0.06))
	# Humo: bolas facetadas que crecen y se ladean con el viento
	for i: int in 7:
		var a: float = TAU * (i + 0.35) / 7.0 + rng.randf_range(-0.2, 0.2)
		var r: float = rng.randf_range(480.0, 700.0)
		var base := Vector3(cos(a) * r, 30.0, sin(a) * r)
		for k: int in 9:
			var t: float = k / 8.0
			var rad: float = lerpf(13.0, 46.0, t) * rng.randf_range(0.85, 1.15)
			var p: Vector3 = base + Vector3(150.0 * t * t, 250.0 * t, 45.0 * t * t) + Vector3(rng.randf_range(-8.0, 8.0), 0.0, rng.randf_range(-8.0, 8.0))
			_far_puff(st, p, rad, Color(0.27, 0.21, 0.22).lerp(haze, 0.25 + 0.45 * t), rng)
	var mi := MeshInstance3D.new()
	mi.name = "FarCity"
	mi.mesh = st.commit()
	mi.material_override = _shader_mat("res://art/env/m_far.tres", "res://art/env/far.gdshader", {"tint": Color(0.62, 0.64, 0.74)})
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	deco.add_child(mi)

static func _far_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	for v: Vector3 in [a, b, c]:
		st.set_color(col)
		st.add_vertex(v)

## Prisma sin base, con caras de tono distinto según a qué lado miran (el sol ya está pintado).
static func _far_box(st: SurfaceTool, xf: Transform3D, size: Vector3, at: Vector3, col: Color) -> void:
	var x: float = size.x * 0.5
	var z: float = size.z * 0.5
	var ring: Array[Vector3] = [Vector3(-x, 0, -z), Vector3(x, 0, -z), Vector3(x, 0, z), Vector3(-x, 0, z)]
	for k: int in 4:
		var a: Vector3 = xf * (ring[k] + at)
		var b: Vector3 = xf * (ring[(k + 1) % 4] + at)
		var up: Vector3 = xf.basis * Vector3(0.0, size.y, 0.0)
		var c: Color = [col, col.darkened(0.14), col.lightened(0.07), col.darkened(0.05)][k]
		_far_tri(st, a, a + up, b + up, c)
		_far_tri(st, a, b + up, b, c)

static func _far_puff(st: SurfaceTool, p: Vector3, r: float, col: Color, rng: RandomNumberGenerator) -> void:
	const SEG: int = 8
	const RINGS: int = 5
	var pts: Array = []
	for i: int in RINGS + 1:
		var row: Array[Vector3] = []
		var v: float = PI * i / RINGS
		for k: int in SEG:
			var u: float = TAU * k / SEG
			row.append(p + Vector3(sin(v) * cos(u), cos(v) * 0.85, sin(v) * sin(u)) * r * rng.randf_range(0.9, 1.1))
		pts.append(row)
	for i: int in RINGS:
		var c: Color = col.lightened(0.10 - 0.05 * i) if i < 3 else col.darkened(0.05 * (i - 1))
		for k: int in SEG:
			var k1: int = (k + 1) % SEG
			_far_tri(st, pts[i][k], pts[i][k1], pts[i + 1][k1], c)
			_far_tri(st, pts[i][k], pts[i + 1][k1], pts[i + 1][k], c)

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
	# Distritos: montones en un MultiMesh por cuadrante, para que se descarten fuera de la vista.
	for q: int in 4:
		var far: Array[Transform3D] = []
		for k: int in 7:
			var c := Vector3(rng.randf_range(16.0, 226.0), 0.0, rng.randf_range(16.0, 226.0))
			if maxf(c.x, c.z) < CORE + 8.0:
				c.x = rng.randf_range(CORE + 8.0, 226.0)
			c = Vector3(c.x * (1.0 if q & 1 else -1.0), 0.0, c.z * (1.0 if q & 2 else -1.0))
			for i: int in 14:
				var s := Vector3(rng.randf_range(0.6, 3.0), rng.randf_range(0.4, 1.6), rng.randf_range(0.6, 2.6))
				var b := Basis.from_euler(Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5))).scaled(s)
				far.append(Transform3D(b, c + Vector3(rng.randf_range(-6.0, 6.0), s.y * 0.3, rng.randf_range(-6.0, 6.0))))
		_multimesh(deco, "Rubble_%d" % q, BevelMesh.box(Vector3.ONE, 0.12), "concrete", far, false)
	_multimesh(deco, "Rubble", BevelMesh.box(Vector3.ONE, 0.12), "concrete", _shuffled(list, 405), true)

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
	for c: Vector4 in [Vector4(-30, 0, 60, 7), Vector4(55, 0, 40, 5), Vector4(-60, 0, 10, 6), Vector4(10, 0, -55, 8), Vector4(80, 0, -80, 6), Vector4(-85, 0, 80, 5),
			Vector4(24, 0, -152, 8), Vector4(-52, 0, -214, 6), Vector4(-168, 0, -70, 7), Vector4(-206, 0, 118, 8), Vector4(150, 0, 12, 7),
			Vector4(206, 0, 126, 9), Vector4(146, 0, 150, 6), Vector4(-138, 0, 210, 7), Vector4(12, 0, 178, 6), Vector4(126, 0, -128, 8)]:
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
		var r: float = CORE - 12.0
		_marker(zs, "Z_%02d" % zi, Vector3(cos(ang) * r, 0.0, sin(ang) * r))
		zi += 1
	for c: Vector3 in [Vector3(-100, 0, -100), Vector3(100, 0, -100), Vector3(-100, 0, 100), Vector3(100, 0, 100)]:
		_marker(zs, "Z_%02d" % zi, c)
		zi += 1
	# Distritos: malla de 40 m, solo donde hay sitio.
	var map := root as ArenaMap
	for gx: int in range(-5, 6):
		for gz: int in range(-5, 6):
			var p := Vector3(gx * 42.0, 0.0, gz * 42.0)
			if maxf(absf(p.x), absf(p.z)) < CORE + 4.0:
				continue
			var free: bool = true
			for dx: int in [-1, 0, 1]:
				for dz: int in [-1, 0, 1]:
					var q: Vector2i = ArenaMap.cell_of(p + Vector3(dx, 0.0, dz) * ArenaMap.CELL)
					free = free and map.blocked[q.y * ArenaMap.N + q.x] == 0
			if free:
				_marker(zs, "Z_%02d" % zi, p)
				zi += 1

## Rejilla de caminos: cuántos sólidos de más de 1,5 m, apoyados cerca del suelo, pisan cada celda.
static func _bake_grid(root: ArenaMap, geo: Node3D) -> void:
	root.blocked.resize(ArenaMap.N * ArenaMap.N)
	root.blocked.fill(0)
	for n: Node in geo.find_children("*", "StaticBody3D", true, false):
		var body := n as StaticBody3D
		if body.name == "Floor":
			continue
		for ch: Node in body.get_children():
			var cs := ch as CollisionShape3D
			if cs == null or not cs.shape is BoxShape3D:
				continue
			var size: Vector3 = (cs.shape as BoxShape3D).size
			var xf := body.transform * cs.transform   # los grupos intermedios no se mueven
			if xf.origin.y - size.y * 0.5 > 5.0 or xf.origin.y + size.y * 0.5 < 1.5:
				continue
			root.mark_box(xf, size, true)

# =====================================================================
# Salto visual: módulos industriales a escala humana
# =====================================================================
## Presupuesto: 8 MultiMesh/mallas nuevas; solo 3 proyectan sombra (módulos de muro,
## vigas y barriles cercanos no). Ver test "salto_visual" en tests/test_runner.gd.
const INDUSTRIAL_FAMILIES: PackedStringArray = ["WallModules", "IBeams", "Barrels", "Bollards", "MiniJersey", "HazardMarks", "Backdrop", "Beacons"]

## Orden aleatorio determinista: así visible_instance_count (densidad por perfil)
## aclara la familia de forma pareja en vez de cortar grupos enteros del final.
static func _shuffled(list: Array[Transform3D], seed_v: int) -> Array[Transform3D]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var out: Array[Transform3D] = list.duplicate()
	for i: int in range(out.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var t: Transform3D = out[i]
		out[i] = out[j]
		out[j] = t
	return out

## Une varias mallas (con su transformación) en UNA superficie = 1 llamada de dibujo.
static func _merge(parts: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p: Array in parts:
		st.append_from(p[0] as Mesh, 0, p[1] as Transform3D)
	return st.commit()

static func _cyl(r: float, h: float, seg: int = 12, top: float = -1.0) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.bottom_radius = r
	c.top_radius = r if top < 0.0 else top
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c

static func _box_part(size: Vector3, pos: Vector3, basis: Basis = Basis.IDENTITY, bevel: float = -1.0) -> Array:
	return [BevelMesh.box(size, bevel), Transform3D(basis, pos)]

static var _unit_box: BoxMesh
## Caja sin bisel (12 triángulos) para piezas finas: barandas, peldaños, riostras.
static func _plain_part(size: Vector3, pos: Vector3, basis: Basis = Basis.IDENTITY) -> Array:
	if _unit_box == null:
		_unit_box = BoxMesh.new()
		_unit_box.size = Vector3.ONE
	return [_unit_box, Transform3D(basis * Basis.from_scale(size), pos)]

## Transformaciones de un tramo por muro (entre contrafuertes). Local +Z = hacia la arena.
static func _wall_slots() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i: int in 16:
		var t: float = -HALF + 15.0 + i * 30.0
		out.append(Transform3D(Basis.IDENTITY, Vector3(t, 0.0, -HALF)))
		out.append(Transform3D(Basis(Vector3.UP, PI), Vector3(t, 0.0, HALF)))
		out.append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-HALF, 0.0, t)))
		out.append(Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(HALF, 0.0, t)))
	return out

## Pasarela metálica a 16 m (sobre los contenedores de 7,8 m) con baranda, ménsulas
## diagonales y 2 tuberías a 9–10 m: una malla por tramo de 30 m, 64 tramos = 1 draw.
static func _wall_modules(ind: Node3D) -> void:
	var parts: Array = []
	var deck_y: float = 16.0
	parts.append(_box_part(Vector3(27.6, 0.2, 2.2), Vector3(0.0, deck_y, 1.1), Basis.IDENTITY, 0.05))
	parts.append(_plain_part(Vector3(27.6, 0.1, 0.1), Vector3(0.0, deck_y + 1.1, 2.15), Basis.IDENTITY))
	parts.append(_plain_part(Vector3(27.6, 0.07, 0.07), Vector3(0.0, deck_y + 0.6, 2.15), Basis.IDENTITY))
	parts.append(_plain_part(Vector3(27.6, 0.18, 0.05), Vector3(0.0, deck_y + 0.18, 2.17), Basis.IDENTITY))  # rodapié
	for k: int in 10:
		var x: float = -13.8 + k * (27.6 / 9.0)
		parts.append(_plain_part(Vector3(0.08, 1.1, 0.08), Vector3(x, deck_y + 0.6, 2.15), Basis.IDENTITY))
	for k: int in 5:
		var x: float = -12.0 + k * 6.0
		parts.append(_plain_part(Vector3(0.18, 3.0, 0.18), Vector3(x, deck_y - 1.1, 1.0), Basis(Vector3.RIGHT, deg_to_rad(42.0))))
	# Tuberías industriales con abrazaderas
	var pipe_basis := Basis(Vector3.FORWARD, PI * 0.5)
	parts.append([_cyl(0.42, 30.0, 10), Transform3D(pipe_basis, Vector3(0.0, 9.2, 0.7))])
	parts.append([_cyl(0.26, 30.0, 8), Transform3D(pipe_basis, Vector3(0.0, 10.4, 0.55))])
	for k: int in 6:
		var x: float = -12.5 + k * 5.0
		parts.append(_box_part(Vector3(0.25, 1.9, 1.1), Vector3(x, 9.8, 0.55), Basis.IDENTITY, 0.04))
	# Escalera de servicio vertical hasta la pasarela (lectura de escala humana).
	for side: float in [-0.35, 0.35]:
		parts.append(_plain_part(Vector3(0.07, deck_y, 0.07), Vector3(9.0 + side, deck_y * 0.5, 0.35), Basis.IDENTITY))
	for k: int in 13:
		parts.append(_plain_part(Vector3(0.7, 0.05, 0.05), Vector3(9.0, 0.6 + k * 1.2, 0.35), Basis.IDENTITY))
	# Un MultiMesh por muro: el que queda fuera de la vista no se dibuja (64 tramos juntos eran ~90 k triángulos fijos).
	var mesh: ArrayMesh = _merge(parts)
	var slots: Array[Transform3D] = _wall_slots()
	for side: int in 4:
		var list: Array[Transform3D] = []
		for i: int in range(side, slots.size(), 4):
			list.append(slots[i])
		_multimesh(ind if side == 0 else ind.get_parent() as Node3D, "WallModules" if side == 0 else "WallModules_%d" % side, mesh, "steel", list, side == 0)

## Viga en I de 12 m (alas + alma): apiladas junto a escombros y apoyadas en las ruinas.
static func _ibeams(ind: Node3D) -> void:
	var beam: ArrayMesh = _merge([
		_plain_part(Vector3(12.0, 0.08, 0.5), Vector3(0.0, 0.36, 0.0)),
		_plain_part(Vector3(12.0, 0.08, 0.5), Vector3(0.0, -0.36, 0.0)),
		_plain_part(Vector3(12.0, 0.66, 0.06), Vector3.ZERO),
	])
	var rng := RandomNumberGenerator.new()
	rng.seed = 33
	var list: Array[Transform3D] = []
	# Apoyadas contra las coberturas altas (inclinadas, una punta en el suelo).
	for e: Array in HIGH_COVER:
		var size: Vector3 = e[0]
		var c: Vector3 = e[1]
		for k: int in 2:
			var side: float = -1.0 if k == 0 else 1.0
			var lean: float = deg_to_rad(rng.randf_range(38.0, 55.0))
			# +X de la viga apoya en el suelo y -X sube hacia la fachada; el lado opuesto gira 180°.
			var yaw: float = rng.randf_range(-0.3, 0.3) + (PI if side < 0.0 else 0.0)
			var b := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, lean)
			var face_off := Vector3(side * (size.x * 0.5 + 3.2), 6.0 * sin(lean), rng.randf_range(-size.z * 0.3, size.z * 0.3))
			list.append(Transform3D(b, c + face_off))
	# Pilas tumbadas en esquinas y junto a muros (fuera de carriles).
	for pile: Vector3 in [Vector3(-104, 0, 40), Vector3(104, 0, -40), Vector3(-30, 0, 108), Vector3(40, 0, -108), Vector3(-104, 0, -82)]:
		var yaw: float = rng.randf() * TAU
		for k: int in 6:
			var b := Basis(Vector3.UP, yaw + rng.randf_range(-0.12, 0.12))
			list.append(Transform3D(b, pile + Vector3(rng.randf_range(-0.4, 0.4), 0.4 + (k / 3) * 0.8, (k % 3) * 0.7)))
	_multimesh(ind, "IBeams", beam, "steel", _shuffled(list, 404), true)

## Bidones de 0,9 m (escala humana pura) en grupos junto a contenedores, soportes y muros.
static func _barrels(ind: Node3D) -> void:
	# 1 cilindro de 10 lados sin anillos intermedios (~40 triángulos): los aros los pinta el shader.
	var drum: ArrayMesh = _merge([[_cyl(0.3, 0.88, 10), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.44, 0.0))]])
	var rng := RandomNumberGenerator.new()
	rng.seed = 44
	var list: Array[Transform3D] = []
	var tops: Array[Transform3D] = []
	var spots: Array[Vector3] = [Vector3(-66, 0, 112), Vector3(58, 0, 112), Vector3(-36, 0, -112), Vector3(88, 0, -112), Vector3(112, 0, 74),
		Vector3(-112, 0, -56), Vector3(-53, 0, -20), Vector3(55, 0, -34), Vector3(49, 0, -2), Vector3(-8, 0, -88), Vector3(-34, 0, 4),
		Vector3(46, 0, 16), Vector3(-58, 0, 66), Vector3(-90, 0, -70), Vector3(24, 0, 78), Vector3(-100, 0, 20), Vector3(100, 0, 40)]
	for c: Vector3 in spots:
		var n: int = rng.randi_range(5, 11)
		for k: int in n:
			var off := Vector3(rng.randf_range(-2.2, 2.2), 0.0, rng.randf_range(-2.2, 2.2))
			var b := Basis(Vector3.UP, rng.randf() * TAU)
			if rng.randf() < 0.15:  # volcado
				b = b * Basis(Vector3.RIGHT, PI * 0.5)
				off.y = 0.3
			list.append(Transform3D(b, c + off))
			if k < 2 and rng.randf() < 0.5 and off.y == 0.0:  # apilado
				tops.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), c + off + Vector3(0.0, 0.9, 0.0)))
	# Bases mezcladas y los apilados AL FINAL: al bajar la densidad se quitan primero
	# los de arriba, nunca queda un bidón flotando.
	var all: Array[Transform3D] = _shuffled(list, 401)
	all.append_array(tops)
	_multimesh(ind, "Barrels", drum, "steel_drum", all, false)

## Bolardos con franjas de peligro (1,1 m) a lo largo de la avenida y rodeando las
## plataformas de aterrizaje del asfalto.
static func _bollards(ind: Node3D) -> void:
	var list: Array[Transform3D] = []
	for i: int in 52:
		var z: float = -114.0 + i * 4.5
		if absf(z - 20.0) < 18.0:
			continue
		for sx: float in [-1.0, 1.0]:
			list.append(Transform3D(Basis.IDENTITY, Vector3(sx * 15.7, 0.55, z)))
	for pad: Vector3 in [Vector3(-48.0, 62.0, 9.0), Vector3(-80.0, -62.0, 9.0)]:
		for k: int in 12:
			var a: float = TAU * float(k) / 12.0
			list.append(Transform3D(Basis.IDENTITY, Vector3(pad.x + cos(a) * (pad.z + 5.6), 0.55, pad.y + sin(a) * (pad.z + 5.6))))
	_multimesh(ind, "Bollards", BevelMesh.box(Vector3(0.26, 1.1, 0.26), 0.04), "steel_hazard", _shuffled(list, 402), false)

## Barreras jersey pequeñas (0,85 m) para peatones/vehículos: contraste directo con las
## coberturas de 4 m que usan los mechas.
static func _mini_jersey(ind: Node3D) -> void:
	var j: ArrayMesh = _merge([
		_box_part(Vector3(3.0, 0.32, 0.62), Vector3(0.0, 0.16, 0.0), Basis.IDENTITY, 0.07),
		_box_part(Vector3(2.96, 0.56, 0.24), Vector3(0.0, 0.58, 0.0), Basis.IDENTITY, 0.06),
	])
	var list: Array[Transform3D] = []
	# Línea de control en el cruce, con huecos
	for k: int in 16:
		if k % 5 == 4:
			continue
		var x: float = -46.0 + k * 3.1
		if absf(x) < 16.0:
			continue
		list.append(Transform3D(Basis(Vector3.UP, 0.02 * (k % 3)), Vector3(x, 0.0, 39.0)))
	# Hileras junto a los muros (zonas de servicio)
	for k: int in 10:
		list.append(Transform3D(Basis.IDENTITY, Vector3(-20.0 + k * 3.05, 0.0, -116.0)))
		list.append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(116.0, 0.0, -20.0 + k * 3.05)))
	# Desordenadas cerca de las plataformas de aterrizaje
	var rng := RandomNumberGenerator.new()
	rng.seed = 55
	for c: Vector3 in [Vector3(-48, 0, 62), Vector3(-80, 0, -62)]:
		for k: int in 5:
			var a: float = rng.randf() * TAU
			list.append(Transform3D(Basis(Vector3.UP, a + PI * 0.5), c + Vector3(cos(a), 0.0, sin(a)) * 18.0))
	_multimesh(ind, "MiniJersey", j, "concrete", _shuffled(list, 403), false)

## Marcas de peligro: marcos en el suelo alrededor de los soportes de plataforma y
## franja a pie de muro. Caja unitaria escalada (el shader de acero mantiene el tamaño real).
static func _hazard_marks(ind: Node3D) -> void:
	var list: Array[Transform3D] = []
	for sup: Vector4 in [Vector4(-60, 0, -25, 6), Vector4(62, 0, -42, 8), Vector4(0, 0, -95, 5)]:
		var r: float = sup.w * 0.5 + 1.6
		for k: int in 4:
			var b := Basis(Vector3.UP, PI * 0.5 * k)
			var pos := Vector3(sup.x, 0.025, sup.z) + b * Vector3(0.0, 0.0, r)
			list.append(Transform3D(b.scaled(Vector3(r * 2.0 + 1.0, 0.04, 0.9)), pos))
	# Franja a pie de los 4 muros (1,4 m de alto, pegada a la cara interior)
	for w: Transform3D in [Transform3D(Basis.IDENTITY, Vector3(0, 0.7, -HALF + 0.06)), Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0.7, HALF - 0.06)),
			Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-HALF + 0.06, 0.7, 0)), Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(HALF - 0.06, 0.7, 0))]:
		list.append(Transform3D(w.basis.scaled(Vector3(HALF * 2.0, 1.4, 0.1)), w.origin))
	var unit := BoxMesh.new()
	unit.size = Vector3.ONE
	_multimesh(ind, "HazardMarks", unit, "steel_hazard", list, false)

## Fondo industrial fuera de los muros: silos con anillos, tubería vertical y cinta
## transportadora + torres de comunicaciones de celosía. Horneado en UNA malla
## (1 llamada de dibujo, sin sombras) + balizas rojas emisivas (otra), sin luces.
static func _backdrop(ind: Node3D) -> void:
	var parts: Array = []
	var beacons: Array[Transform3D] = []
	var silos: Array[Vector3] = [Vector3(-272, 0, -36), Vector3(-272, 0, -54), Vector3(-286, 0, -45),
		Vector3(270, 0, 96), Vector3(270, 0, 114), Vector3(-60, 0, 272), Vector3(-42, 0, 272)]
	for c: Vector3 in silos:
		var h: float = 36.0 + fmod(absf(c.x + c.z), 9.0)
		parts.append([_cyl(7.0, h, 20), Transform3D(Basis.IDENTITY, c + Vector3(0.0, h * 0.5, 0.0))])
		parts.append([_cyl(7.15, 4.0, 20, 0.9), Transform3D(Basis.IDENTITY, c + Vector3(0.0, h + 2.0, 0.0))])
		for k: int in 3:
			parts.append([_cyl(7.2, 0.6, 20), Transform3D(Basis.IDENTITY, c + Vector3(0.0, 6.0 + k * h * 0.3, 0.0))])
		parts.append([_cyl(0.6, h + 6.0, 8), Transform3D(Basis.IDENTITY, c + Vector3(7.6, (h + 6.0) * 0.5, 0.0))])
		parts.append(_box_part(Vector3(0.9, h + 6.0, 0.25), c + Vector3(-7.25, (h + 6.0) * 0.5, 0.0)))  # escalera
		beacons.append(Transform3D(Basis.IDENTITY, c + Vector3(0.0, h + 4.4, 0.0)))
	# Cintas transportadoras inclinadas entre silos vecinos
	for pair: Array in [[0, 1], [3, 4], [5, 6], [0, 2]]:
		var a: Vector3 = silos[pair[0]]
		var b: Vector3 = silos[pair[1]]
		var mid: Vector3 = (a + b) * 0.5 + Vector3(0.0, 30.0, 0.0)
		var d: Vector3 = b - a
		var basis := Basis.looking_at(d.normalized(), Vector3.UP)
		parts.append(_box_part(Vector3(2.2, 2.6, d.length()), mid, basis, 0.15))
	# Torres de comunicaciones: 4 patas convergentes + riostras en X cada 6 m
	for t: Vector3 in [Vector3(266, 0, -270), Vector3(-280, 0, 270), Vector3(288, 0, 6)]:
		var th: float = 62.0
		var base_r: float = 4.0
		var top_r: float = 0.8
		for k: int in 4:
			var a: float = PI * 0.25 + PI * 0.5 * k
			var p0 := Vector3(cos(a), 0.0, sin(a)) * base_r
			var p1 := Vector3(cos(a), 0.0, sin(a)) * top_r + Vector3(0.0, th, 0.0)
			var leg: Vector3 = p1 - p0
			var lb := Basis.looking_at(leg.normalized(), Vector3.RIGHT if absf(leg.normalized().y) > 0.9 else Vector3.UP)
			parts.append(_box_part(Vector3(0.45, 0.45, leg.length()), t + (p0 + p1) * 0.5, lb, 0.05))
		for lvl: int in 10:
			var y: float = 3.0 + lvl * 6.0
			var r: float = lerpf(base_r, top_r, y / th) * 1.414
			for k: int in 4:
				var b := Basis(Vector3.UP, PI * 0.5 * k)
				parts.append(_plain_part(Vector3(r, 0.2, 0.2), t + Vector3(0.0, y, 0.0) + b * Vector3(0.0, 0.0, r * 0.5), b))
		parts.append([_cyl(0.18, 10.0, 6), Transform3D(Basis.IDENTITY, t + Vector3(0.0, th + 5.0, 0.0))])  # mástil
		parts.append(_box_part(Vector3(2.4, 1.2, 0.3), t + Vector3(0.0, th - 6.0, 0.9)))  # antena de panel
		beacons.append(Transform3D(Basis.IDENTITY, t + Vector3(0.0, th + 10.2, 0.0)))
		beacons.append(Transform3D(Basis.IDENTITY, t + Vector3(0.0, th * 0.5, 0.0)))
	var mi := MeshInstance3D.new()
	mi.name = "Backdrop"
	mi.mesh = _merge(parts)
	mi.material_override = _m["steel_silo"]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ind.add_child(mi)
	_multimesh(ind, "Beacons", BevelMesh.box(Vector3(0.9, 0.9, 0.9), 0.1), "beacon", beacons, false)
