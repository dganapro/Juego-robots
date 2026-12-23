@tool
class_name SceneBuilder
extends RefCounted
## Genera automáticamente las escenas del corte vertical:
##   res://scenes/arena/Arena.tscn  → arena de greyboxing (CSG con colisión)
##   res://scenes/mecha/GV3.tscn    → GV-3 con su nodo Visual de primitivas
##   res://scenes/enemies/DummyEnemy.tscn → enemigo de prueba (3 variantes)
##   res://scenes/ui/HUD.tscn       → HUD de cabina
##   res://scenes/Main.tscn         → escena principal (Arena + GV-3 + enemigos + HUD)
## También crea los materiales en res://art/.
##
## Cómo ejecutarlo:
##   · En el editor: abre res://tools/BuildScenes.gd y pulsa Archivo → Ejecutar (Ctrl+Shift+X).
##   · En consola:   godot --headless -s res://tools/build_scenes_cli.gd
## Es seguro volver a ejecutarlo: sobrescribe las escenas generadas. No edites
## a mano Arena.tscn ni GV3.tscn; cambia los valores aquí y vuelve a generar.

const ARENA_PATH: String = "res://scenes/arena/Arena.tscn"
const GV3_PATH: String = "res://scenes/mecha/GV3.tscn"
const MAIN_PATH: String = "res://scenes/Main.tscn"
const DUMMY_PATH: String = "res://scenes/enemies/DummyEnemy.tscn"
const HUD_PATH: String = "res://scenes/ui/HUD.tscn"
const SFX_DIR: String = "res://audio/sfx/"
const L := preload("res://scripts/core/CollisionLayers.gd")

# --- Dimensiones de la arena (metros) ---
const ARENA_SIZE: float = 240.0
const WALL_HEIGHT: float = 26.0
const WALL_THICKNESS: float = 2.0
const LOW_COVER_HEIGHT: float = 4.0    # la mitad del GV-3 (8 m)
const HIGH_COVER_HEIGHT: float = 16.0  # tapa por completo al GV-3

const PLAYER_SPAWN: Vector3 = Vector3(0.0, 0.0, 80.0)

# --- Dimensiones del GV-3 (metros) ---
const MECHA_HEIGHT: float = 8.0
const MECHA_RADIUS: float = 2.0

static func build_all() -> void:
	_ensure_dirs()
	DataBuilder.build_all()
	var arena_ok: bool = _save_scene(build_arena(), ARENA_PATH)
	var gv3_ok: bool = _save_scene(build_gv3(), GV3_PATH)
	var dummy_ok: bool = _save_scene(build_dummy(), DUMMY_PATH)
	var hud_ok: bool = _save_scene(build_hud(), HUD_PATH)
	var main_ok: bool = _save_scene(build_main(), MAIN_PATH)
	print("[SceneBuilder] Arena: %s · GV3: %s · Dummy: %s · HUD: %s · Main: %s" % [arena_ok, gv3_ok, dummy_ok, hud_ok, main_ok])

# =====================================================================
# ARENA
# =====================================================================
static func build_arena() -> Node3D:
	# v3: ciudad industrial destruida (ArenaBuilder). Mismas colisiones y spawns.
	return ArenaBuilder.build()

# =====================================================================
# GV-3
# =====================================================================
static func build_gv3() -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.name = "GV3"
	body.collision_layer = L.PLAYER
	body.collision_mask = L.PLAYER_BODY_MASK
	body.floor_max_angle = deg_to_rad(40.0)
	body.floor_snap_length = 0.6
	body.add_to_group(&"player", true)
	body.set_script(load("res://scripts/mecha/MechaController.gd"))

	var shape := CapsuleShape3D.new()
	shape.radius = MECHA_RADIUS
	shape.height = MECHA_HEIGHT
	var col := CollisionShape3D.new()
	col.name = "CollisionShape3D"
	col.shape = shape
	col.position = Vector3(0.0, MECHA_HEIGHT * 0.5, 0.0)
	body.add_child(col)

	# --- Visual: lo construye ChassisBuilder desde los datos del chasis (mismo
	# contrato de pivotes para GV-3, SR-5, TITÁN-V y TITÁN-01) ---
	var gv3_data: ChassisData = load("res://data/chassis/gv3.tres")
	body.set(&"chassis", gv3_data)
	# La escena guarda el Visual 100 % procedural (sin dependencias .glb); si el
	# chasis tiene model_set, MechaController lo reconstruye con modelos al iniciar.
	var models_were: bool = ModelLibrary.enabled
	ModelLibrary.enabled = false
	body.add_child(ChassisBuilder.build_visual(gv3_data))
	ModelLibrary.enabled = models_were

	# --- StateMachine por nodos (los scripts se conectan en la Fase 1B) ---
	var sm := Node.new()
	sm.name = "StateMachine"
	sm.set_script(load("res://scripts/mecha/StateMachine.gd"))
	body.add_child(sm)
	for state_name: String in ["Idle", "Walk", "Airborne", "QuickBoost", "Transform", "FlightMode", "Stagger", "MeleeAttack", "FullBurst", "VehicleMode"]:
		var st := Node.new()
		st.name = state_name
		st.set_script(load("res://scripts/mecha/states/%s.gd" % state_name))
		sm.add_child(st)

	var weapons := Node3D.new()
	weapons.name = "WeaponSystem"
	weapons.set_script(load("res://scripts/combat/WeaponSystem.gd"))
	body.add_child(weapons)

	var melee := Node3D.new()
	melee.name = "MeleeSystem"
	melee.set_script(load("res://scripts/combat/MeleeSystem.gd"))
	body.add_child(melee)

	var vability := Node3D.new()
	vability.name = "VehicleAbility"
	vability.set_script(load("res://scripts/combat/VehicleAbility.gd"))
	body.add_child(vability)

	var upgrades := Node.new()
	upgrades.name = "Upgrades"
	upgrades.set_script(load("res://scripts/progression/UpgradeManager.gd"))
	var build := Node.new()
	build.name = "Build"
	build.set_script(load("res://scripts/build/BuildManager.gd"))
	body.add_child(upgrades)
	body.add_child(build)

	# --- CameraRig: Node3D (yaw) → Pitch → SpringArm3D → Camera3D ---
	# En la Fase 1B CameraRig.gd lo separa del cuerpo (top_level) para que
	# el giro del GV-3 no arrastre la cámara.
	var rig := Node3D.new()
	rig.name = "CameraRig"
	rig.set_script(load("res://scripts/camera/CameraRig.gd"))
	rig.position = Vector3(0.0, 6.2, 0.0)
	body.add_child(rig)
	var pitch := Node3D.new()
	pitch.name = "Pitch"
	pitch.rotation_degrees = Vector3(-14.0, 0.0, 0.0)
	rig.add_child(pitch)
	var arm := SpringArm3D.new()
	arm.name = "SpringArm3D"
	arm.collision_mask = L.CAMERA_MASK  # solo escenario
	arm.spring_length = 18.0
	arm.margin = 0.4
	arm.position = Vector3(2.4, 0.0, 0.0)  # cámara al hombro
	var arm_shape := SphereShape3D.new()
	arm_shape.radius = 0.6
	arm.shape = arm_shape
	pitch.add_child(arm)
	var cam := Camera3D.new()
	cam.name = "Camera3D"
	cam.fov = 70.0
	cam.near = 0.1
	cam.far = 1200.0
	cam.current = true
	arm.add_child(cam)

	# --- Audio hooks: cada nodo carga res://audio/sfx/<Nombre>.ogg o .wav si existe ---
	var audio := _group(body, "Audio")
	_audio(audio, "SFX_Footstep", Vector3(0.0, 0.3, 0.0))
	_audio(audio, "SFX_Landing", Vector3(0.0, 0.3, 0.0))
	_audio(audio, "SFX_ThrusterLoop", Vector3(0.0, 5.0, 1.6))
	_audio(audio, "SFX_QuickBoost", Vector3(0.0, 5.0, 1.6), "", 3)
	_audio(audio, "SFX_Transform", Vector3(0.0, 5.0, 0.0))
	_audio(audio, "SFX_ImpactMetal", Vector3(0.0, 5.0, 0.0), "", 4)
	_audio(audio, "SFX_FirePrimary", Vector3(0.0, 5.0, -1.0), "", 8)
	_audio(audio, "SFX_FireHeavy", Vector3(0.0, 5.0, -1.0), "", 2)
	_audio(audio, "SFX_SwordSwing", Vector3(0.0, 5.0, -1.0), "", 3)
	_audio(audio, "SFX_SwordHit", Vector3(0.0, 5.0, -2.0), "", 3)
	_audio(audio, "SFX_Special", Vector3(0.0, 5.0, 0.0), "", 1)

	return body

# =====================================================================
# ENEMIGO DE PRUEBA
# =====================================================================
static func build_dummy() -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.name = "DummyEnemy"
	body.collision_layer = L.ENEMIES
	body.collision_mask = L.ENEMY_BODY_MASK
	body.set_script(load("res://scripts/enemies/DummyEnemy.gd"))

	var shape := CapsuleShape3D.new()
	shape.radius = 2.2
	shape.height = 7.6
	var col := CollisionShape3D.new()
	col.name = "CollisionShape3D"
	col.shape = shape
	col.position = Vector3(0.0, 3.8, 0.0)
	body.add_child(col)

	var armor: StandardMaterial3D = _std_material("res://art/enemies/m_dummy_armor.tres", Color(0.85, 0.75, 0.3), 0.3, 0.5)
	var frame: StandardMaterial3D = _std_material("res://art/enemies/m_dummy_frame.tres", Color(0.18, 0.19, 0.21), 0.7, 0.45)
	var eye: StandardMaterial3D = _std_material("res://art/enemies/m_dummy_eye.tres", Color(0.1, 0.02, 0.02), 0.0, 0.3, Color(1.0, 0.2, 0.15), 2.0)

	var visual := _group(body, "Visual")
	for side: int in [-1, 1]:
		var s: String = "L" if side < 0 else "R"
		_box(visual, "Armor_Leg_" + s, Vector3(1.1, 3.4, 1.4), Vector3(0.95 * side, 1.7, 0.0), armor)
		_box(visual, "Foot_" + s, Vector3(1.3, 0.4, 2.0), Vector3(0.95 * side, 0.2, -0.3), frame)
	_box(visual, "Hips", Vector3(2.6, 0.8, 1.6), Vector3(0.0, 3.6, 0.0), frame)
	var torso := _pivot(visual, "Torso", Vector3(0.0, 4.2, 0.0))
	_box(torso, "Armor_Chest", Vector3(3.2, 2.4, 2.2), Vector3(0.0, 1.0, 0.0), armor)
	_box(torso, "Core", Vector3(1.4, 1.0, 0.3), Vector3(0.0, 1.0, -1.15), frame)
	_box(torso, "Armor_Shoulder_L", Vector3(1.2, 1.0, 1.6), Vector3(-2.1, 1.7, 0.0), armor)
	_box(torso, "Armor_Shoulder_R", Vector3(1.2, 1.0, 1.6), Vector3(2.1, 1.7, 0.0), armor)
	_box(torso, "Arm_L", Vector3(0.8, 2.2, 0.9), Vector3(-2.1, 0.2, 0.0), frame)
	_box(torso, "Arm_R", Vector3(0.8, 2.2, 0.9), Vector3(2.1, 0.2, 0.0), frame)
	_box(torso, "Head", Vector3(1.1, 0.9, 1.2), Vector3(0.0, 2.7, 0.0), frame)
	_box(torso, "Eye", Vector3(0.9, 0.22, 0.1), Vector3(0.0, 2.75, -0.62), eye)
	var cannon := _pivot(torso, "Cannon", Vector3(1.6, 2.6, 0.0))
	_cyl(cannon, "Armor_CannonBody", 0.55, 1.4, Vector3(0.0, 0.0, 0.2), armor, Vector3(90.0, 0.0, 0.0))
	_cyl(cannon, "Barrel", 0.3, 2.4, Vector3(0.0, 0.0, -1.2), frame, Vector3(90.0, 0.0, 0.0))
	_marker(cannon, "Muzzle", Vector3(0.0, 0.0, -2.6))

	var bar := _pivot(body, "HealthBar", Vector3(0.0, 9.4, 0.0))
	_billboard_quad(bar, "Back", Vector2(4.2, 0.62), Vector3.ZERO, Color(0.0, 0.0, 0.0, 0.6), 1)
	_billboard_quad(bar, "Fill", Vector2(4.0, 0.34), Vector3(0.0, 0.08, 0.0), Color(1.0, 0.35, 0.25), 2)
	_billboard_quad(bar, "PoiseFill", Vector2(4.0, 0.12), Vector3(0.0, -0.18, 0.0), Color(1.0, 0.82, 0.25), 2)

	var audio := _group(body, "Audio")
	_audio(audio, "SFX_Hit", Vector3(0.0, 4.0, 0.0), "SFX_ImpactMetal", 4)
	_audio(audio, "SFX_Shot", Vector3(0.0, 6.5, -1.0), "SFX_EnemyShot")
	_audio(audio, "SFX_Explosion", Vector3(0.0, 4.0, 0.0), "SFX_Explosion")
	return body

static func build_hud() -> CanvasLayer:
	var hud := CanvasLayer.new()
	hud.name = "HUD"
	hud.set_script(load("res://scripts/ui/HUD.gd"))
	return hud

# =====================================================================
# MAIN
# =====================================================================
static func build_main() -> Node3D:
	var root := Node3D.new()
	root.name = "Main"
	var arena_scene: PackedScene = ResourceLoader.load(ARENA_PATH, "PackedScene", ResourceLoader.CACHE_MODE_REPLACE)
	var gv3_scene: PackedScene = ResourceLoader.load(GV3_PATH, "PackedScene", ResourceLoader.CACHE_MODE_REPLACE)
	var dummy_scene: PackedScene = ResourceLoader.load(DUMMY_PATH, "PackedScene", ResourceLoader.CACHE_MODE_REPLACE)
	var hud_scene: PackedScene = ResourceLoader.load(HUD_PATH, "PackedScene", ResourceLoader.CACHE_MODE_REPLACE)
	var arena: Node3D = arena_scene.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	root.add_child(arena)
	var gv3: Node3D = gv3_scene.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	gv3.position = PLAYER_SPAWN
	root.add_child(gv3)

	var enemies := _group(root, "Enemies")
	# [nombre, variante (0 estático, 1 patrulla, 2 disparador), posición]
	var list: Array = [
		["Enemy_Static", 0, Vector3(0.0, 0.0, 10.0)],
		["Enemy_Patrol", 1, Vector3(-45.0, 0.0, -45.0)],
		["Enemy_Shooter", 2, Vector3(62.0, 22.0, -42.0)],
	]
	for e: Array in list:
		var enemy: Node3D = dummy_scene.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
		enemy.name = e[0]
		enemy.position = e[2]
		enemy.rotation_degrees = Vector3(0.0, 180.0, 0.0)  # mirando hacia el spawn del jugador
		enemy.set(&"variant", e[1])
		if e[1] == 1:
			enemy.set(&"patrol_points_path", NodePath("../../Arena/Spawns/PatrolPoints"))
		enemies.add_child(enemy)

	var director := Node3D.new()
	director.name = "WaveDirector"
	director.set_script(load("res://scripts/zombies/WaveDirector.gd"))
	root.add_child(director)

	# Métricas de partida (vertical slice · Etapa 1): solo escucha señales existentes.
	var stats := Node.new()
	stats.name = "MatchStats"
	stats.set_script(load("res://scripts/progression/MatchStats.gd"))
	root.add_child(stats)

	var hud: Node = hud_scene.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	root.add_child(hud)

	var touch := CanvasLayer.new()
	touch.name = "TouchControls"
	touch.set_script(load("res://scripts/ui/TouchControls.gd"))
	root.add_child(touch)

	# Menú de pausa (Esc / Start / II): por encima de todo, funciona con el árbol pausado.
	var pause := CanvasLayer.new()
	pause.name = "PauseMenu"
	pause.set_script(load("res://scripts/ui/PauseMenu.gd"))
	root.add_child(pause)
	return root

# =====================================================================
# Helpers
# =====================================================================
static func _ensure_dirs() -> void:
	for dir: String in ["res://scenes/arena", "res://scenes/mecha", "res://scenes/enemies", "res://scenes/ui", "res://art/enemies", "res://art/env"]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))

static func _save_scene(root: Node, path: String) -> bool:
	_set_owner_recursive(root, root)
	var packed := PackedScene.new()
	var err: Error = packed.pack(root)
	if err != OK:
		push_error("[SceneBuilder] No se pudo empaquetar %s (error %d)" % [path, err])
		root.free()
		return false
	err = ResourceSaver.save(packed, path)
	root.free()
	if err != OK:
		push_error("[SceneBuilder] No se pudo guardar %s (error %d)" % [path, err])
		return false
	return true

## Asigna el dueño a todos los descendientes para que se guarden en la escena.
## Las sub-escenas instanciadas conservan sus propios hijos.
static func _set_owner_recursive(node: Node, owner: Node) -> void:
	for child: Node in node.get_children():
		child.owner = owner
		if child.scene_file_path.is_empty():
			_set_owner_recursive(child, owner)

static func _group(parent: Node, node_name: String) -> Node3D:
	var n := Node3D.new()
	n.name = node_name
	parent.add_child(n)
	return n

static func _pivot(parent: Node, node_name: String, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = node_name
	n.position = pos
	parent.add_child(n)
	return n

static func _marker(parent: Node, node_name: String, pos: Vector3) -> Marker3D:
	var m := Marker3D.new()
	m.name = node_name
	m.position = pos
	m.gizmo_extents = 1.0
	parent.add_child(m)
	return m

static func _box(parent: Node, node_name: String, size: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _mesh(parent, node_name, mesh, pos, mat, rot_deg)

static func _cyl(parent: Node, node_name: String, radius: float, height: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 16
	return _mesh(parent, node_name, mesh, pos, mat, rot_deg)

static func _mesh(parent: Node, node_name: String, mesh: Mesh, pos: Vector3, mat: Material, rot_deg: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

static func _csg_box(parent: Node, node_name: String, size: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> CSGBox3D:
	var b := CSGBox3D.new()
	b.name = node_name
	b.size = size
	b.position = pos
	b.rotation_degrees = rot_deg
	b.material = mat
	b.use_collision = true
	b.collision_layer = L.SCENERY
	b.collision_mask = L.SCENERY_MASK
	parent.add_child(b)
	return b

## Rampa que sube 'height' metros a lo largo de 'run' metros hacia -Z,
## empezando (arriba) en top_edge y bajando hacia +Z.
static func _ramp(parent: Node, node_name: String, height: float, run: float, width: float, top_edge: Vector3, mat: Material) -> CSGBox3D:
	var thickness: float = 1.0
	var length: float = sqrt(run * run + height * height)
	var angle: float = atan2(height, run)
	var center := Vector3(top_edge.x, height * 0.5 - (thickness * 0.5) / cos(angle), top_edge.z + run * 0.5)
	return _csg_box(parent, node_name, Vector3(width, thickness, length), center, mat, Vector3(rad_to_deg(angle), 0.0, 0.0))

## Crea un AudioStreamPlayer3D y le asigna res://audio/sfx/<archivo>.ogg o .wav si existe.
static func _audio(parent: Node, node_name: String, pos: Vector3, file_name: String = "", polyphony: int = 1) -> AudioStreamPlayer3D:
	var a := AudioStreamPlayer3D.new()
	# Buses de Settings: el bucle de propulsión es "Ambiente", el resto "SFX".
	a.bus = &"Ambient" if (node_name + file_name).contains("Loop") else &"SFX"
	a.name = node_name
	a.position = pos
	a.unit_size = 14.0
	a.max_distance = 260.0
	a.max_polyphony = polyphony
	a.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	var base: String = file_name if not file_name.is_empty() else node_name
	for ext: String in [".ogg", ".wav"]:
		if ResourceLoader.exists(SFX_DIR + base + ext):
			a.stream = load(SFX_DIR + base + ext)
			break
	parent.add_child(a)
	return a

## Llama de propulsor: pivote "Flame" (el script lo escala) con un cono emisivo.
static func _flame(marker: Node3D, mat: Material, length: float) -> void:
	if marker == null:
		return
	var pivot := Node3D.new()
	pivot.name = "Flame"
	pivot.rotation_degrees = Vector3(90.0, 0.0, 0.0)  # +Y local → +Z (hacia atrás)
	pivot.visible = false
	marker.add_child(pivot)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.03
	cone.bottom_radius = 0.34
	cone.height = 1.6 * length
	cone.radial_segments = 12
	var core := MeshInstance3D.new()
	core.name = "Core"
	core.mesh = cone
	core.material_override = mat
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core.position = Vector3(0.0, 0.8 * length, 0.0)
	pivot.add_child(core)

static func _flame_material(path: String) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(1.0, 0.62, 0.3)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.55, 0.25)
	mat.emission_energy_multiplier = 5.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ResourceSaver.save(mat, path)
	mat.take_over_path(path)
	return mat

static func _billboard_quad(parent: Node, node_name: String, size: Vector2, pos: Vector3, color: Color, priority: int) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = size
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.no_depth_test = true
	mat.render_priority = priority
	mat.albedo_color = color
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = quad
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func _std_material(path: String, albedo: Color, metallic: float, roughness: float,
		emission: Color = Color.BLACK, emission_energy: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.metallic = metallic
	mat.roughness = roughness
	mat.metallic_specular = 0.6
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	ResourceSaver.save(mat, path)
	mat.take_over_path(path)
	return mat
