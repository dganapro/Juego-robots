@tool
class_name ChassisBuilder
extends RefCounted
## Construye el nodo "Visual" de cualquier chasis a partir de ChassisData.
## Todos comparten el MISMO contrato de pivotes y anclajes (lo que usa la
## animación procedural, las armas, la espada y los efectos):
##   RobotForm/Rig → Pelvis → Hip_L/R → Knee_L/R → Ankle_L/R (FootFX_L/R)
##                  Spine → Neck · Backpack (ThrusterFX_*/Flame) · Shoulder_L/R → Elbow_L/R
##                  WeaponMount_R (Muzzle_Primary) · WeaponMount_L (Muzzle_Secondary)
##   JetForm/Airframe (solo chasis transformables) · Anchors (CameraTarget, LockOnCenter, GroundFX)
## Las piezas se diseñan en "unidades de 8 m" y el nodo Rig escala al alto del chasis.
## Diseños originales del Escuadrón Gaviota, inspirados en la estética de mechas
## anime (siluetas angulosas, placas, visor, propulsores); no copian ningún modelo.
##
## Modelos externos (v3.3): si ChassisData.model_set no está vacío, cada pieza con
## .glb en res://art/models/<model_set>/<slot>.glb SUSTITUYE a las mallas
## procedurales de su pivote (el rig, la animación, las armas y la física no
## cambian). Lo que falte se queda procedural. Ver ModelLibrary y docs/MODELOS_GLB.md.

const HULL_SHADER_PATH: String = "res://art/mecha/mecha_hull.gdshader"

var _m: Dictionary = {}
var _data: ChassisData
## Etapa Modelos: chasis con piezas HullMesh (piloto: GV-3). El resto sigue con cajas.
var _v2: bool = false
## Pivotes y medidas del esqueleto en construcción (los usa _mechanics).
var _k: Dictionary = {}
var _p: Dictionary = {}

## Piezas que el código o las pruebas buscan por nombre (o animan, ocultan o giran):
## no se fusionan. Se compara por prefijo.
const MERGE_KEEP_PREFIXES: PackedStringArray = ["Scarf", "Wheel", "Flame", "BerserkVent", "HeliRotor", "RotorFolded",
	"TailRotor", "Vane", "UnitMark", "Model_", "DeployWing", "TipWing", "FoldNose",
	"BladeFire", "WingFire", "TipFire"]
## Nombres exactos: cañones con retroceso propio (WeaponSystem.BARREL_NAMES) y piezas que buscan las pruebas.
const MERGE_KEEP_NAMES: PackedStringArray = ["Rifle", "Cannon", "JetGun", "Visor", "Saya", "Core"]
## Interruptor global (pruebas/bench): apagado construye SOLO el esqueleto por código, sin
## fusionar y sin los modelos .glb que lo visten (es el respaldo cuando falta un modelo).
static var merge_enabled: bool = true
## T3: armadura redondeada (HullMesh.armor) en vez de cajas biseladas, en todos los chasis.
static var smooth_armor: bool = true
## T4: volúmenes principales ESCULPIDOS (HullMesh.limb) por nombre de pieza, en todos los
## chasis: [redondez, perfil [f, sx, sz, cz] de abajo arriba]. Cz − = hacia delante.
const SCULPT: Dictionary = {
	"Thigh": [2.6, [[0.0, 0.76, 0.78], [0.14, 0.94, 0.95], [0.55, 1.0, 1.0, -0.03], [0.88, 0.96, 0.93], [1.0, 0.84, 0.82]]],
	"Shin": [2.8, [[0.0, 0.74, 0.7], [0.12, 0.86, 0.86], [0.45, 1.0, 1.0, 0.05], [0.8, 0.93, 0.94, 0.03], [1.0, 0.8, 0.8]]],
	"UpperArm": [2.5, [[0.0, 0.8, 0.84], [0.2, 1.0, 1.0], [0.78, 0.95, 0.95], [1.0, 0.8, 0.8]]],
	"Forearm": [2.8, [[0.0, 0.84, 0.86], [0.25, 0.96, 0.96], [0.72, 1.0, 1.0], [1.0, 0.86, 0.88]]],
	"Chest": [3.2, [[0.0, 0.72, 0.8], [0.25, 0.88, 0.94, -0.03], [0.62, 1.0, 1.0, -0.05], [0.9, 0.97, 0.94, -0.02], [1.0, 0.8, 0.82]]],
	"Waist": [3.0, [[0.0, 0.9, 0.92], [0.5, 0.8, 0.84], [1.0, 0.92, 0.94]]],
	"PelvisBlock": [3.2, [[0.0, 0.62, 0.72], [0.4, 0.94, 0.95], [1.0, 1.0, 1.0]]],
	"ShoulderPad": [3.0, [[0.0, 0.94, 0.96], [0.55, 1.0, 1.0], [0.85, 0.9, 0.92], [1.0, 0.62, 0.66]]],
	"Head": [2.8, [[0.0, 0.8, 0.84], [0.45, 1.0, 1.0], [0.85, 0.92, 0.95], [1.0, 0.62, 0.7]]],
}

## E2: silueta propia por chasis. Se aplica ENCIMA de SCULPT y también a las piezas de
## _box con ese nombre (sin el sufijo _L/_R/_número). Misma cantidad de piezas y de
## llamadas de dibujo: solo cambia la forma.
##   SR-5 esgrimista: muslo fino, pantorrilla acampanada, torso en V, alas de cuchilla.
##   TITÁN-V camión: columnas rectas que se ensanchan abajo, hombros de bloque.
##   TITÁN-01 naval: volúmenes de casco redondeado y piernas de pilar.
##   IGNIS-01 luchador: torso y muslos musculosos, guanteletes de campana, llamas.
##   KAGE ninja: extremidades de huso, cintura mínima, hombreras de hoja.
##   M-9 militar: prismas inclinados, blindaje en talud.
const FOOT: Array = [3.0, [[0.0, 1.0, 1.0], [0.4, 0.96, 0.97], [0.75, 0.8, 0.78, 0.07], [1.0, 0.6, 0.5, 0.17]]]
const STYLE_SCULPT: Dictionary = {
	ChassisData.Style.GV3: {
		"Foot": FOOT,
	},
	ChassisData.Style.SR5: {
		"Foot": FOOT,
		"Thigh": [2.4, [[0.0, 0.62, 0.66], [0.35, 0.86, 0.9], [0.78, 1.04, 1.02, -0.03], [1.0, 0.8, 0.8]]],
		"Shin": [2.8, [[0.0, 1.16, 1.22, 0.1], [0.2, 1.1, 1.14, 0.08], [0.55, 0.78, 0.86, 0.03], [0.85, 0.64, 0.74], [1.0, 0.56, 0.62]]],
		"UpperArm": [2.4, [[0.0, 0.68, 0.7], [0.55, 0.88, 0.9], [0.9, 1.0, 1.0], [1.0, 0.8, 0.8]]],
		"Forearm": [2.8, [[0.0, 1.08, 1.12], [0.3, 1.0, 1.04], [0.8, 0.7, 0.74], [1.0, 0.6, 0.64]]],
		"Chest": [2.8, [[0.0, 0.46, 0.62], [0.3, 0.72, 0.84, -0.03], [0.7, 1.04, 1.0, -0.06], [0.92, 1.0, 0.86, -0.02], [1.0, 0.78, 0.7]]],
		"ShoulderPlate": [2.6, [[0.0, 1.0, 1.0], [0.5, 1.06, 0.92], [1.0, 0.7, 0.4]]],
		"Binder": [2.6, [[0.0, 0.7, 0.3, 0.1], [0.18, 1.0, 0.8], [0.45, 1.0, 1.05], [0.8, 0.8, 0.62, 0.12], [1.0, 0.3, 0.1, 0.34]]],
		"ForearmBlade": [2.2, [[0.0, 0.3, 0.12, 0.25], [0.35, 1.0, 0.75], [1.0, 0.8, 1.0]]],
	},
	ChassisData.Style.TITAN_V: {
		"Foot": [4.5, [[0.0, 1.05, 1.02], [0.6, 1.0, 0.98], [1.0, 0.78, 0.62, 0.12]]],
		"Thigh": [4.0, [[0.0, 0.9, 0.9], [0.5, 1.0, 1.0], [1.0, 0.9, 0.9]]],
		"Shin": [4.5, [[0.0, 1.14, 1.12], [0.3, 1.1, 1.08], [0.75, 0.94, 0.94], [1.0, 0.76, 0.78]]],
		"Forearm": [4.5, [[0.0, 1.1, 1.08], [0.5, 1.04, 1.04], [1.0, 0.8, 0.82]]],
		"Chest": [5.0, [[0.0, 0.84, 0.88], [0.3, 1.0, 1.0, -0.02], [0.85, 1.0, 0.96], [1.0, 0.86, 0.78]]],
		"ShoulderBlock": [4.5, [[0.0, 0.92, 0.94], [0.5, 1.06, 1.04], [0.85, 1.0, 0.98], [1.0, 0.8, 0.8]]],
	},
	ChassisData.Style.TITAN_01: {
		"Foot": [3.4, [[0.0, 1.06, 1.04], [0.5, 1.0, 1.0], [1.0, 0.72, 0.6, 0.12]]],
		"Thigh": [2.2, [[0.0, 0.86, 0.86], [0.5, 1.06, 1.06], [1.0, 0.86, 0.86]]],
		"Shin": [2.4, [[0.0, 1.1, 1.08], [0.14, 1.14, 1.12], [0.24, 1.0, 1.0], [0.8, 0.9, 0.9], [1.0, 0.76, 0.76]]],
		"UpperArm": [2.1, [[0.0, 0.84, 0.84], [0.5, 1.05, 1.05], [1.0, 0.84, 0.84]]],
		"Forearm": [2.3, [[0.0, 0.9, 0.9], [0.18, 1.1, 1.1], [0.65, 1.06, 1.06], [1.0, 0.76, 0.78]]],
		"Chest": [2.6, [[0.0, 0.62, 0.7], [0.22, 0.86, 0.92, -0.03], [0.6, 1.04, 1.06, -0.05], [0.88, 1.02, 0.98], [1.0, 0.84, 0.78]]],
		"ShoulderHull": [2.3, [[0.0, 0.82, 0.84], [0.35, 1.06, 1.08], [0.72, 1.0, 1.0], [0.92, 0.72, 0.74], [1.0, 0.46, 0.5]]],
	},
	ChassisData.Style.IGNIS: {
		"Foot": FOOT,
		"Thigh": [2.2, [[0.0, 0.66, 0.7], [0.3, 0.88, 0.94], [0.7, 1.14, 1.12, -0.04], [1.0, 0.86, 0.84]]],
		"Shin": [2.4, [[0.0, 0.62, 0.62], [0.2, 0.74, 0.76], [0.62, 1.08, 1.1, 0.07], [0.88, 0.94, 0.92, 0.02], [1.0, 0.76, 0.74]]],
		"UpperArm": [2.1, [[0.0, 0.7, 0.72], [0.5, 1.1, 1.08], [0.85, 1.12, 1.1], [1.0, 0.8, 0.8]]],
		"Chest": [2.5, [[0.0, 0.44, 0.6], [0.26, 0.68, 0.84, -0.03], [0.66, 1.08, 1.08, -0.07], [0.9, 1.04, 0.92, -0.03], [1.0, 0.76, 0.7]]],
		"Gauntlet": [2.6, [[0.0, 1.08, 1.08], [0.3, 1.14, 1.14], [0.75, 0.9, 0.9], [1.0, 0.72, 0.72]]],
		"ShoulderGuard": [2.4, [[0.0, 1.06, 1.04], [0.4, 1.08, 1.06], [0.8, 0.84, 0.84], [1.0, 0.4, 0.46]]],
		"FlameFin": [2.0, [[0.0, 0.8, 0.6], [0.3, 1.0, 1.0], [0.65, 0.8, 0.6, 0.12], [1.0, 0.2, 0.05, 0.4]]],
		"Vane": [2.0, [[0.0, 0.5, 0.35], [0.35, 1.0, 1.0], [0.75, 0.6, 0.6], [1.0, 0.1, 0.1]]],
	},
	ChassisData.Style.KAGE: {
		"Foot": [2.6, [[0.0, 0.9, 1.0], [0.4, 0.88, 0.96], [1.0, 0.6, 0.44, 0.2]]],
		"Thigh": [2.1, [[0.0, 0.6, 0.62], [0.45, 1.02, 1.06, -0.03], [0.8, 1.0, 1.0], [1.0, 0.74, 0.74]]],
		"Shin": [2.1, [[0.0, 0.5, 0.52], [0.3, 0.66, 0.72, 0.03], [0.68, 1.0, 1.08, 0.08], [1.0, 0.64, 0.64]]],
		"UpperArm": [2.0, [[0.0, 0.66, 0.68], [0.5, 1.0, 1.0], [1.0, 0.7, 0.7]]],
		"Forearm": [2.2, [[0.0, 0.62, 0.66], [0.55, 0.96, 1.0], [1.0, 0.7, 0.72]]],
		"Chest": [2.4, [[0.0, 0.42, 0.56], [0.3, 0.7, 0.8, -0.02], [0.72, 1.06, 1.0, -0.05], [1.0, 0.66, 0.64]]],
		"Pauldron": [2.4, [[0.0, 1.0, 1.0], [0.45, 1.08, 0.86], [1.0, 0.6, 0.24]]],
		"Bracer": [2.2, [[0.0, 0.78, 0.8], [0.4, 1.0, 1.0], [1.0, 0.86, 0.88]]],
	},
	ChassisData.Style.M9: {
		"Foot": [5.0, [[0.0, 1.04, 1.02], [0.55, 0.98, 0.98], [1.0, 0.66, 0.54, 0.14]]],
		"Thigh": [5.0, [[0.0, 0.84, 0.86], [0.55, 1.02, 1.0], [1.0, 0.82, 0.84]]],
		"Shin": [5.0, [[0.0, 1.0, 0.98], [0.3, 1.1, 1.1, 0.04], [0.72, 0.98, 1.0, 0.03], [1.0, 0.7, 0.74]]],
		"UpperArm": [5.0, [[0.0, 0.82, 0.84], [0.5, 1.0, 1.0], [1.0, 0.84, 0.86]]],
		"Forearm": [5.0, [[0.0, 0.9, 0.9], [0.4, 1.08, 1.06], [1.0, 0.8, 0.82]]],
		"Chest": [5.0, [[0.0, 0.6, 0.72], [0.4, 1.0, 1.0, -0.06], [0.6, 1.04, 1.02, -0.06], [1.0, 0.7, 0.68, 0.02]]],
		"ShoulderArmor": [5.0, [[0.0, 0.84, 0.88], [0.4, 1.08, 1.06], [1.0, 0.66, 0.68]]],
	},
}

func _sculpt_for(n: String) -> Array:
	if not smooth_armor:
		return []
	var base: String = n.rstrip("0123456789").trim_suffix("_").trim_suffix("_L").trim_suffix("_R")
	var own: Dictionary = STYLE_SCULPT.get(_data.style, {})
	if own.has(base):
		return own[base]
	return SCULPT.get(n, [])

static func build_visual(data: ChassisData) -> Node3D:
	var b := ChassisBuilder.new()
	return b._build(data)

## Cambia colores y desgaste sin reconstruir la geometría.
static func restyle(visual: Node3D, data: ChassisData) -> void:
	var seen: Dictionary = {}
	var mats: Array[ShaderMaterial] = []
	for n: Node in visual.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		mats.append(mi.material_override as ShaderMaterial)
		if mi.material_override == null and mi.mesh != null:  # piezas .glb
			for i: int in mi.mesh.get_surface_count():
				mats.append(mi.get_surface_override_material(i) as ShaderMaterial)
	for sm: ShaderMaterial in mats:
		if sm == null or seen.has(sm) or not sm.has_meta("role"):
			continue
		seen[sm] = true
		var role: String = String(sm.get_meta("role", "primary"))
		if role == "merged":
			_fill_role_table(sm, data)
			continue
		sm.set_shader_parameter(&"base_color", _role_color(data, role))
		sm.set_shader_parameter(&"wear", data.wear * (0.5 if role == "accent" else 1.0))
		sm.set_shader_parameter(&"grime", data.grime)

## Rol → (metálico, rugosidad, multiplicador de desgaste, energía) y (rim, calor).
const ROLE_DEFS: Dictionary = {
	"primary": [0.45, 0.4, 1.0, 0.0, 0.28, 0.2],
	"secondary": [0.6, 0.36, 1.0, 0.45, 0.28, 0.35],
	"dark": [0.55, 0.45, 0.8, 0.8, 0.28, 0.7],
	"accent": [0.35, 0.38, 0.5, 0.0, 0.28, 0.2],
	"joint": [0.85, 0.3, 0.6, 0.0, 0.12, 1.0],
}

static func _fill_role_table(m: ShaderMaterial, data: ChassisData) -> void:
	var cols: Array[Color] = []
	var par: Array[Vector4] = []
	var par2: Array[Vector4] = []
	for role: String in ["primary", "secondary", "dark", "accent", "joint"]:
		var d: Array = ROLE_DEFS[role]
		cols.append(_role_color(data, role))
		# Kage-Pyro: laca. Sus placas grandes y planas no se van a blanco con el brillo recortado.
		var rough: float = 0.95 if data.style == ChassisData.Style.KAGE and role in ["primary", "accent"] else d[1]
		par.append(Vector4(d[0], rough, d[2], d[3]))
		par2.append(Vector4(d[4], d[5], 0.0, 0.0))
	m.set_shader_parameter(&"role_colors", cols)
	m.set_shader_parameter(&"role_params", par)
	m.set_shader_parameter(&"role_params2", par2)
	m.set_shader_parameter(&"wear", data.wear)
	m.set_shader_parameter(&"grime", data.grime)

static func _role_color(data: ChassisData, role: String) -> Color:
	match role:
		"secondary":
			return data.color_secondary
		"dark":
			return data.color_dark
		"accent":
			return data.color_accent
		"joint":
			return data.color_dark.darkened(0.25)
	return data.color_primary

func _build(data: ChassisData) -> Node3D:
	_data = data
	_v2 = data.style == ChassisData.Style.GV3
	_make_materials()
	var visual := Node3D.new()
	visual.name = "Visual"
	var robot := Node3D.new()
	robot.name = "RobotForm"
	visual.add_child(robot)
	var rig := Node3D.new()
	rig.name = "Rig"
	rig.scale = Vector3.ONE * (data.height / _design_height())
	robot.add_child(rig)
	match data.style:
		ChassisData.Style.GV3:
			_build_gv3(rig)
		ChassisData.Style.SR5:
			_build_sr5(rig)
		ChassisData.Style.TITAN_V:
			_build_titan_v(rig)
		ChassisData.Style.TITAN_01:
			_build_titan01(rig)
		ChassisData.Style.IGNIS:
			_build_ignis(rig)
		ChassisData.Style.KAGE:
			_build_kage(rig)
		ChassisData.Style.M9:
			_build_m9(rig)
	if not _v2:
		_mechanics()
	if data.can_transform and data.vehicle != ChassisData.Vehicle.NONE:
		# "JetForm" se conserva como nombre de la forma vehículo (compatibilidad v1/v2).
		var jet := Node3D.new()
		jet.name = "JetForm"
		jet.visible = false
		visual.add_child(jet)
		match data.vehicle:
			ChassisData.Vehicle.JET:
				if _v2:
					_build_jet_v2(jet)
				else:
					_build_jet(jet)
			ChassisData.Vehicle.BIKE:
				_build_bike(jet)
			ChassisData.Vehicle.APC:
				_build_apc(jet)
			ChassisData.Vehicle.LAND_SHIP:
				_build_land_ship(jet)
			ChassisData.Vehicle.METEOR:
				_build_meteor(jet)
			ChassisData.Vehicle.JEEP:
				_build_jeep(jet)
			ChassisData.Vehicle.KUNAI_GLIDER:
				_build_glider(jet)
	# M-9: el tercer modo es un HELICÓPTERO de verdad (forma propia, no el robot con hélices).
	if data.guardian_mode and data.style == ChassisData.Style.M9:
		var heli := Node3D.new()
		heli.name = "HeliForm"
		heli.visible = false
		visual.add_child(heli)
		_build_heli(heli)
	var anchors := _group(visual, "Anchors")
	_marker(anchors, "CameraTarget", Vector3(0.0, data.height * 0.78, 0.0))
	_marker(anchors, "LockOnCenter", Vector3(0.0, data.height * 0.56, 0.0))
	_marker(anchors, "GroundFX", Vector3(0.0, 0.05, 0.0))
	for marker_name: String in ["ThrusterFX_L", "ThrusterFX_R", "ThrusterFX_C", "JetThrusterFX_L", "JetThrusterFX_R"]:
		var mk := visual.find_child(marker_name, true, false) as Node3D
		if mk != null:
			_flame(mk, 1.4 if marker_name.begins_with("Jet") else 1.0, 0.36 if marker_name.begins_with("Jet") else 0.3)
	_leg_jets(visual)
	if data.model_set != &"" and ModelLibrary.enabled and merge_enabled:
		_apply_models(visual)
		if data.style == ChassisData.Style.KAGE:
			KageKit.attach(visual, _m, data)
		_apply_gun_design(visual)
		if merge_enabled and VehicleMorph.attach_kit(visual, data, _m):
			_apply_baked(visual)
	_gimbal_jet_guns(visual)
	_exhausts(visual)
	if merge_enabled:
		_merge(visual)
	_sober_trim(visual)
	return visual

## E19 · Las franjas, remates y toberas brillantes pasan a un material propio, apagado en reposo
## (Thrusters lo calienta al empujar). Siguen encendidos ojos, visor, sensores y faros. Firelord
## conserva su fuego.
const TRIM_KEEP: Array[String] = ["Visor", "Sensor", "ForeheadGem", "Headlight", "TurretSensor", "BridgeWindows", "BerserkVent", "TailLight"]

func _sober_trim(visual: Node3D) -> void:
	if _data.style == ChassisData.Style.KAGE:
		return
	var trim := StandardMaterial3D.new()
	trim.albedo_color = _data.color_glow.darkened(0.72).lerp(Color(0.13, 0.14, 0.16), 0.6)
	trim.metallic = 0.4
	trim.roughness = 0.45
	trim.emission_enabled = true
	trim.emission = _data.color_glow
	trim.emission_energy_multiplier = Thrusters.TRIM_IDLE
	trim.set_meta(&"trim", true)
	visual.set_meta(&"trim", trim)
	var neck: Node = visual.find_child("Neck", true, false)
	for n: Node in visual.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or (neck != null and neck.is_ancestor_of(mi)) or TRIM_KEEP.any(func(k: String) -> bool: return String(mi.name).begins_with(k)):
			continue
		if _is_glow(mi.material_override):
			mi.material_override = trim
			continue
		for i: int in mi.mesh.get_surface_count():
			if _is_glow(mi.get_active_material(i)):
				mi.set_surface_override_material(i, trim)

static func _is_glow(mat: Material) -> bool:
	var s := mat as StandardMaterial3D
	return s != null and s.emission_enabled and s.emission_energy_multiplier > 1.0

# =====================================================================
# E9 · Las bocas son las del diseño
# =====================================================================
## Deja las bocas en la punta de los cañones modelados y saca de la malla lo que tiene que moverse:
## torretas triples del TITÁN-01 y lanzamisiles de los chasis que no traían ninguno.
func _apply_gun_design(visual: Node3D) -> void:
	var rig := visual.get_node("RobotForm/Rig") as Node3D
	for w: Array in [["Rifle", "Muzzle_Primary"], ["Cannon", "Muzzle_Secondary"]]:
		var mz := rig.find_child(w[1], true, false) as Node3D
		var gun := mz.get_parent().get_node_or_null(w[0]) as MeshInstance3D if mz != null else null
		if gun == null or not String(mz.get_parent().name).begins_with("WeaponMount") or _data.style == ChassisData.Style.M9:
			continue
		mz.position = gun.transform * _tip(gun.mesh)
		mz.set_meta(&"axis", Vector3.DOWN)
	match _data.style:
		ChassisData.Style.TITAN_01:
			for s: String in ["L", "R"]:
				_split_turret(rig.find_child("Shoulder_" + s, true, false).find_child("Plate_pauldron", true, false) as MeshInstance3D, s)
			_marker(rig.find_child("Spine", true, false), "StormCore", Vector3(0.0, 1.62, -2.25))
		ChassisData.Style.GV3, ChassisData.Style.SR5, ChassisData.Style.TITAN_V, ChassisData.Style.IGNIS:
			var pack := rig.find_child("Backpack", true, false) as Node3D
			_launchers(pack, "")
			if _data.style == ChassisData.Style.GV3:
				# El caza del GV-3 es un modelo aparte: lleva los mismos lanzadores donde los deja el plegado.
				var frame := visual.get_node("JetForm/Airframe") as Node3D
				var fold := TransformFold.create(visual, _data.height, frame.position.y, _data.vehicle)
				if fold != null and fold.unified:
					fold.apply(1.0)
					var on_jet := _pivot(frame, "JetLaunchers", Vector3.ZERO)
					on_jet.transform = ModelLibrary.xform_to(frame, visual).affine_inverse() * ModelLibrary.xform_to(pack, visual)
					_launchers(on_jet, "Jet")
					fold.reset()
		ChassisData.Style.M9:
			for mz: String in ["Muzzle_Primary", "Muzzle_PrimaryB"]:
				(rig.find_child(mz, true, false) as Node3D).set_meta(&"axis", Vector3.DOWN)
			(rig.find_child("Muzzle_Secondary", true, false) as Node3D).set_meta(&"axis", Vector3.FORWARD)
			var so := rig.find_child("SalvoOrigin", true, false) as Node3D
			so.position = Vector3(0.0, 0.0, -0.99)
			so.set_meta(&"axis", Vector3.FORWARD)
			var tubes: Array[Vector3] = []
			for r: int in 2:
				for c: int in 4:
					tubes.append(Vector3(-0.45 + 0.3 * c, 0.22 - 0.44 * r, 0.0))
			so.set_meta(&"tubes", tubes)

## Punta del cañón (−Y): centro de los vértices más lejanos.
static func _tip(mesh: Mesh) -> Vector3:
	var faces: PackedVector3Array = mesh.get_faces()
	var low: float = INF
	for v: Vector3 in faces:
		low = minf(low, v.y)
	var box := AABB()
	var first: bool = true
	for v: Vector3 in faces:
		if v.y < low + 0.03:
			box = AABB(v, Vector3.ZERO) if first else box.expand(v)
			first = false
	var c: Vector3 = box.get_center()
	return Vector3(c.x, low, c.z)

const TURRET_CUT: float = 1.17     # altura del aro de la barbeta en upper_arm_l.glb del TITÁN-01
static var _split_cache: Dictionary = {}

## La torreta triple viene fundida en la hombrera: se separa por altura y cuelga de un pivote propio.
func _split_turret(plate: MeshInstance3D, s: String) -> void:
	if plate == null:
		return
	var key: String = "%s_%s" % [String(_data.id), s]
	if not _split_cache.has(key):
		_split_cache[key] = [_cut(plate.mesh, false), _cut(plate.mesh, true)]
	var parts: Array = _split_cache[key]
	var gun_mesh: ArrayMesh = parts[1]
	if gun_mesh.get_surface_count() == 0:
		return
	var box: AABB = gun_mesh.get_aabb()
	var center := Vector3(box.get_center().x, box.position.y, 0.0)
	var out: float = signf(center.x)              # hacia afuera, en el espacio (quizá espejado) de la placa
	var mats: Array[Material] = []
	for i: int in plate.mesh.get_surface_count():
		mats.append(plate.get_active_material(i))
	plate.mesh = parts[0]
	for i: int in plate.mesh.get_surface_count():
		plate.set_surface_override_material(i, mats[i])
	var yaw: Vector2 = Vector2(-170, 35) if out > 0.0 else Vector2(-35, 170)
	var aim := GunAim.make(plate, "ShoulderTurret_" + s, Transform3D(Basis.IDENTITY, center), yaw, Vector2(-6, 48), 150.0, true)
	var mount := _pivot(aim, "TurretMount", Vector3.ZERO)
	var mi := MeshInstance3D.new()
	mi.name = "TurretGuns"
	mi.mesh = gun_mesh
	for i: int in gun_mesh.get_surface_count():
		mi.set_surface_override_material(i, mats[i])
	mi.position = -center
	mi.visibility_range_end = plate.visibility_range_end
	mount.add_child(mi)
	for i: int in 3:
		var mk := _marker(mount, "ShoulderMuzzle_%s%d" % [s, i + 1], Vector3(out * (0.08 + 0.34 * i), 1.462, box.position.z) - center)
		mk.set_meta(&"axis", Vector3.FORWARD)

## Triángulos por encima (above) o por debajo del corte. Conserva las superficies y sus atributos.
static func _cut(mesh: Mesh, above: bool) -> ArrayMesh:
	var out := ArrayMesh.new()
	for si: int in mesh.get_surface_count():
		var arr: Array = mesh.surface_get_arrays(si)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
		var keep := PackedInt32Array()
		for i: int in range(0, idx.size(), 3):
			if (minf(v[idx[i]].y, minf(v[idx[i + 1]].y, v[idx[i + 2]].y)) > TURRET_CUT) == above:
				keep.append_array([idx[i], idx[i + 1], idx[i + 2]])
		if keep.is_empty():
			keep = PackedInt32Array([0, 0, 0])       # mantiene el orden de materiales
		# Solo los vértices usados: la caja de la malla tiene que ser la suya.
		var remap: Dictionary = {}
		var order := PackedInt32Array()
		var nidx := PackedInt32Array()
		for k: int in keep:
			if not remap.has(k):
				remap[k] = order.size()
				order.append(k)
			nidx.append(remap[k])
		if above and keep.size() == 3 and keep[0] == keep[1]:
			continue
		var na: Array = []
		na.resize(Mesh.ARRAY_MAX)
		for a: int in Mesh.ARRAY_MAX:
			if arr[a] == null or a == Mesh.ARRAY_INDEX:
				continue
			var stride: int = arr[a].size() / v.size()
			var dst: Variant = arr[a].duplicate()
			dst.resize(order.size() * stride)
			for i: int in order.size():
				for c: int in stride:
					dst[i * stride + c] = arr[a][order[i] * stride + c]
			na[a] = dst
		na[Mesh.ARRAY_INDEX] = nidx
		var flags: int = 0
		if arr[Mesh.ARRAY_CUSTOM0] != null:
			flags = (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, na, [], {}, flags)
	return out

## Lanzador de 4 tubos a cada lado de la mochila: por chasis [posición (derecha), giro, tamaño].
const LAUNCHERS: Dictionary = {
	ChassisData.Style.GV3: [Vector3(1.22, 0.78, -0.35), Vector3(-52, 0, -30), 0.9],
	ChassisData.Style.SR5: [Vector3(0.56, 0.62, -0.05), Vector3(-28, 0, -8), 0.72],
	ChassisData.Style.TITAN_V: [Vector3(1.1, 0.8, 0.1), Vector3(-24, 0, -8), 1.15],
	ChassisData.Style.IGNIS: [Vector3(0.78, 0.6, 0.1), Vector3(-28, 0, -8), 0.85],
}

func _launchers(pack: Node3D, pre: String) -> void:
	var e: Array = LAUNCHERS[_data.style]
	for s: String in ["L", "R"]:
		var sd: float = -1.0 if s == "L" else 1.0
		var at: Vector3 = e[0]
		var rot: Vector3 = e[1]
		_launcher(pack, s, Transform3D(Basis.from_euler(Vector3(rot.x, rot.y * sd, rot.z * sd) * (PI / 180.0)).scaled_local(Vector3.ONE * float(e[2])),
			Vector3(at.x * sd, at.y, at.z)), pre + "SalvoOrigin_" + s)

## Caja con 4 tubos que miran a +Y; la boca (−Z hacia afuera) queda a ras de los tubos.
func _launcher(parent: Node3D, s: String, t: Transform3D, marker: String) -> void:
	var box := _mesh(parent, "LauncherBox", BevelMesh.box(Vector3(0.5, 0.86, 0.5)), Vector3.ZERO, "secondary", Vector3.ZERO)
	box.transform = t * box.transform
	var lid := _mesh(parent, "LauncherBand", BevelMesh.box(Vector3(0.54, 0.1, 0.54)), Vector3(0.0, 0.2, 0.0), "accent", Vector3.ZERO)
	lid.transform = t * lid.transform
	var tubes: Array[Vector3] = []
	for i: int in 4:
		var x: float = -0.115 + 0.23 * float(i % 2)
		var z: float = -0.115 + 0.23 * float(i / 2)
		var tube := _cyl(parent, "LauncherTube", 0.09, 0.14, Vector3(x, 0.47, z), "dark")
		(tube.mesh as CylinderMesh).rings = 0
		(tube.mesh as CylinderMesh).radial_segments = 8
		tube.transform = t * tube.transform
		tubes.append(Vector3(x, z, 0.0))
	var mk := _marker(parent, marker, Vector3.ZERO)
	# −Z = +Y del lanzador; X se conserva.
	mk.transform = (t * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.55, 0.0))).orthonormalized()
	for i: int in tubes.size():
		tubes[i] = Vector3(tubes[i].x, -tubes[i].y, 0.0) * t.basis.get_scale().x
	mk.set_meta(&"tubes", tubes)

## Armas de los vehículos que cuelgan de JetWeaponMount: cada una recibe un soporte que apunta.
## Yaw hacia afuera / hacia adentro, cabeceo y velocidad según cuánto las deja girar el casco.
const JET_GIMBAL: Dictionary = {
	ChassisData.Vehicle.JET: [22.0, 16.0, Vector2(-55, 30), 260.0],
	ChassisData.Vehicle.KUNAI_GLIDER: [22.0, 16.0, Vector2(-55, 20), 260.0],
	ChassisData.Vehicle.METEOR: [22.0, 10.0, Vector2(-50, 25), 260.0],
	ChassisData.Vehicle.BIKE: [28.0, 6.0, Vector2(-16, 22), 240.0],
	ChassisData.Vehicle.APC: [20.0, 20.0, Vector2(-8, 20), 200.0],
	ChassisData.Vehicle.LAND_SHIP: [20.0, 20.0, Vector2(-8, 20), 200.0],
	ChassisData.Vehicle.JEEP: [20.0, 20.0, Vector2(-8, 20), 200.0],
}

func _gimbal_jet_guns(visual: Node3D) -> void:
	var frame := visual.get_node_or_null("JetForm/Airframe") as Node3D
	if frame == null or not JET_GIMBAL.has(_data.vehicle):
		return
	var turret := frame.get_node_or_null("Turret") as Node3D
	if turret != null and turret.find_child("JetWeaponMount_*", false, false) != null:
		GunAim.setup(turret, turret.transform, Vector2(-180, 180), Vector2(-12, 40), 230.0, true)
		return
	var g: Array = JET_GIMBAL[_data.vehicle]
	for s: String in ["L", "R"]:
		var mount := frame.get_node_or_null("JetWeaponMount_" + s) as Node3D
		if mount == null:
			continue
		var yaw: Vector2 = Vector2(-float(g[1]), float(g[0])) if s == "L" else Vector2(-float(g[0]), float(g[1]))
		var aim := GunAim.make(frame, "GunAim_" + s, Transform3D(Basis.IDENTITY, mount.position), yaw, g[2], g[3])
		mount.reparent(aim, false)
		mount.position = Vector3.ZERO

## Armas del robot plegado que siguen vivas (VehicleMorph "live"): copia en su postura plegada,
## bajo un soporte que apunta. También lleva al vehículo las salidas de misiles y el reactor.
func _mount_live(visual: Node3D, frame: Node3D, fname: String, spec: Dictionary, k: float) -> void:
	var heli: bool = fname == "heli"
	var pre: String = "Heli" if heli else "Jet"
	var morph := VehicleMorph.create(visual)
	morph.apply(0.0 if heli else 1.0, 1.0 if heli else 0.0, false)
	var yoke := morph.rig.find_child("ArtilleryYoke", true, false) as Node3D
	if yoke != null:
		yoke.rotation = Vector3(-morph.rig.rotation.x, 0.0, 0.0)
	var kit := visual.get_node(VehicleMorph.KIT_NAME) as Node3D
	var to_frame: Transform3D = Transform3D(Basis.from_scale(Vector3.ONE * k), -frame.position) * kit.transform.affine_inverse()
	var live: Dictionary = spec.get("live", {})
	if not live.is_empty():
		for old: Node in frame.find_children("JetWeaponMount_*", "Node3D", true, false) + frame.find_children("HeliMuzzle_*", "Node3D", true, false) + frame.find_children("HeliSalvoOrigin", "Node3D", true, false):
			old.get_parent().remove_child(old)
			old.free()
	for src_name: String in live:
		var e: Array = live[src_name]
		var src := morph.rig.find_child(src_name, true, false) as Node3D
		var t: Transform3D = to_frame * ModelLibrary.xform_to(src, visual)
		var copy := src.duplicate() as Node3D
		copy.name = "LiveGun"
		copy.remove_meta(GunAim.META)
		var first: Node3D = null
		for pair: String in String(e[0]).split(" "):
			var mz := copy.find_child(pair.get_slice(":", 0), true, false) as Node3D
			mz.name = pair.get_slice(":", 1)
			first = mz if first == null else first
		var up: Transform3D = ModelLibrary.xform_to(first.get_parent() as Node3D, copy)
		var axis: Vector3 = (t.basis * up.basis * (first.get_meta(&"axis") as Vector3)).normalized()
		# La boca descansa donde la deja el plegado: el tope de giro se cuenta desde el frente.
		var aim := GunAim.make(frame, "GunAim_" + String(first.name), Transform3D(GunAim.facing(axis), t.origin), e[1], e[2], e[3], src_name.contains("Turret"))
		if e.size() > 4:
			(aim.get_meta(GunAim.META) as Dictionary)["slide"] = (e[4] as Vector3) * k
		aim.add_child(copy)
		copy.transform = aim.transform.affine_inverse() * t
	for mk: String in ["SalvoOrigin", "SalvoOrigin_L", "SalvoOrigin_R", "StormCore"]:
		var src := morph.rig.find_child(mk, true, false) as Node3D
		if src == null or live.has(String(src.get_parent().name)):
			continue
		var old: Node = frame.find_child(pre + mk, true, false)
		if old != null:
			old.get_parent().remove_child(old)
			old.free()
		var m := _marker(frame, pre + mk, Vector3.ZERO)
		m.transform = (to_frame * ModelLibrary.xform_to(src, visual)).orthonormalized()
		if src.has_meta(&"tubes"):
			var tubes: Array[Vector3] = []
			for q: Vector3 in src.get_meta(&"tubes"):
				tubes.append(q * k)
			m.set_meta(&"tubes", tubes)
	morph.reset()
	if yoke != null:
		yoke.rotation = Vector3.ZERO
## Toberas de pantorrilla (unidades de diseño, dentro de Knee): boca, eje del gas, radio y si la
## pieza ya viene modelada en el .glb (GV-3 y Firelord).
const LEG_JETS: Dictionary = {
	ChassisData.Style.SR5: [Vector3(0.0, -1.02, 1.2), Vector3(0.0, -0.55, 0.83), 0.19, false],
	ChassisData.Style.TITAN_V: [Vector3(0.0, -1.0, 1.05), Vector3(0.0, -0.55, 0.83), 0.27, false],
	ChassisData.Style.TITAN_01: [Vector3(0.0, -0.95, 1.2), Vector3(0.0, -0.55, 0.83), 0.32, false],
	ChassisData.Style.IGNIS: [Vector3(0.0, -0.9, 1.32), Vector3(0.0, -0.55, 0.83), 0.22, false],
	ChassisData.Style.M9: [Vector3(0.0, -1.0, 1.05), Vector3(0.0, -0.55, 0.83), 0.26, false],
	ChassisData.Style.KAGE: [Vector3(0.03, -1.30, 0.86), Vector3(0.0, -0.32, 0.34), 0.19, true],
}
const LEG_JET_GV3: Array = [Vector3(0.02, -1.40, 1.12), Vector3(0.0, -0.34, 0.26), 0.20, true]

func _leg_jets(visual: Node3D) -> void:
	var spec: Array = LEG_JETS.get(_data.style, LEG_JET_GV3)
	for s: String in ["L", "R"]:
		var knee := visual.find_child("Knee_" + s, true, false) as Node3D
		if knee == null:
			continue
		var at: Vector3 = spec[0]
		var mk := _pivot(knee, "LegJetFX_" + s, Vector3(at.x if s == "L" else -at.x, at.y, at.z))
		mk.basis = Basis(Quaternion(Vector3.BACK, (spec[1] as Vector3).normalized()))
		if not spec[3]:
			_nozzle(mk, "LegNozzle", spec[2], spec[2] * 2.6, Vector3(0.0, 0.0, -spec[2] * 1.3), Vector3(90.0, 0.0, 0.0))
		_flame(mk, 1.0, spec[2], "HeelJet")

## Vehículos de tierra sin escape modelado: la llama sale de una tobera, no del parachoques.
func _exhausts(visual: Node3D) -> void:
	if not _data.vehicle in [ChassisData.Vehicle.APC, ChassisData.Vehicle.LAND_SHIP, ChassisData.Vehicle.JEEP]:
		return
	for s: String in ["L", "R"]:
		var mk := visual.find_child("JetThrusterFX_" + s, true, false) as Node3D
		if mk != null:
			_nozzle(mk, "Exhaust", 0.36, 1.1, Vector3(0.0, 0.0, -0.5), Vector3(90.0, 0.0, 0.0))

## E8: el casco de las formas vehículo es el robot plegado, horneado (tools/bake_vehicles.tscn). Se
## conservan los nodos que usa el juego (Airframe, bocas, toberas, rotor); lo demás se reemplaza.
func _apply_baked(visual: Node3D) -> void:
	var specs: Dictionary = VehicleMorph.SPECS[_data.id]
	for fname: String in specs:
		var path: String = VehicleMorph.baked_path(_data.model_set, fname)
		if ResourceLoader.exists(path):
			_mount_baked(visual, fname, specs[fname], load(path) as ArrayMesh)

func _mount_baked(visual: Node3D, fname: String, spec: Dictionary, mesh: ArrayMesh) -> void:
	var heli: bool = fname == "heli"
	var frame := visual.get_node("HeliForm/HeliBody" if heli else "JetForm/Airframe") as Node3D
	var k: float = (visual.get_node("RobotForm/Rig") as Node3D).scale.x
	var keep: PackedStringArray = ["HeliRotor", "TailRotor"]
	for n: Node in frame.find_children("*", "Node3D", true, false):
		if (n is MeshInstance3D or n is Label3D) and not n.is_queued_for_deletion():
			var spared: bool = String(n.name) == "Core"   # llama de las toberas
			for q: String in keep:
				spared = spared or n.get_parent().name == q
			if not spared:
				n.get_parent().remove_child(n)
				n.free()
	for n: Node in frame.find_children("Wheel_*", "Node3D", true, false):
		n.get_parent().remove_child(n)
		n.free()
	var body := _group(frame, "Model_" + fname)
	body.transform = Transform3D(Basis.from_scale(Vector3.ONE * k), -frame.position)
	var hull := MeshInstance3D.new()
	hull.name = MeshMerge.MERGED_NAME
	hull.mesh = mesh
	for i: int in mesh.get_surface_count():
		hull.set_surface_override_material(i, _m.get(mesh.surface_get_name(i), _m["hull"]))
	hull.visibility_range_end = ModelLibrary.VIS_RANGE_ROBOT
	body.add_child(hull)
	for e: Array in spec.wheels:
		var at: Vector3 = e[2]
		for s: String in (["L", "R"] if absf(at.x) > 0.01 else [""]):
			var w := _pivot(frame, "Wheel_%s%s" % [e[0], s], Vector3(-at.x if s == "L" else at.x, at.y, at.z) * k - frame.position)
			var src: Node3D = visual.get_node("%s/%s_W%s%s" % [VehicleMorph.KIT_NAME, fname, e[0], s]).get_child(0)
			var copy := src.duplicate() as Node3D
			copy.scale = Vector3.ONE * k
			w.add_child(copy)
	if heli:   # rotor de cola en la deriva
		(frame.get_node("TailRotor") as Node3D).position = Vector3(0.42, 4.95, 6.65) * k - frame.position
	if spec.has("turret"):
		(frame.get_node("Turret") as Node3D).position = (spec.turret as Vector3) * k - frame.position
	for s: String in ["L", "R"]:
		var sd: float = -1.0 if s == "L" else 1.0
		var fx := frame.find_child("JetThrusterFX_" + s, true, false) as Node3D
		if fx != null:
			var at: Vector3 = spec.fx
			fx.position = Vector3(at.x * sd, at.y, at.z) * k - frame.position
		_place_guns(visual, frame, spec, s, k)
	_mount_live(visual, frame, fname, spec, k)

## Bocas del vehículo: con las mismas armas del robot (retroceden) o en la punta de los brazos.
func _place_guns(visual: Node3D, frame: Node3D, spec: Dictionary, s: String, k: float) -> void:
	var mount := frame.find_child("JetWeaponMount_" + s, true, false) as Node3D
	if mount == null:
		return
	var turret := mount.get_parent() as Node3D
	var off: Vector3 = frame.position + (turret.position if turret != frame else Vector3.ZERO)
	var muzzle := mount.get_node("JetMuzzle_" + s) as Node3D
	var src_muzzle := visual.find_child("Muzzle_Secondary" if s == "L" else "Muzzle_Primary", true, false) as Node3D
	if not (spec.guns as Dictionary).has(s):
		return   # sus armas vienen vivas del robot (_mount_live)
	var g: Array = spec.guns[s]
	mount.position = (g[0] as Vector3) * k - off
	muzzle.position = Basis.from_euler((g[1] as Vector3) * (PI / 180.0)) * src_muzzle.position * k
	muzzle.set_meta(&"axis", Basis.from_euler((g[1] as Vector3) * (PI / 180.0)) * Vector3.DOWN)
	var gun := visual.find_child("Cannon" if s == "L" else "Rifle", true, false) as MeshInstance3D
	var jet_gun := MeshInstance3D.new()
	jet_gun.name = "JetGun"
	jet_gun.mesh = gun.mesh
	for i: int in gun.mesh.get_surface_count():
		jet_gun.set_surface_override_material(i, gun.get_surface_override_material(i))
	jet_gun.transform = Transform3D(Basis.from_euler((g[1] as Vector3) * (PI / 180.0)).scaled_local(Vector3.ONE * k), Vector3.ZERO)
	mount.add_child(jet_gun)

# =====================================================================
# Etapa Modelos M1: fusión de piezas estáticas por pivote (menos draw calls)
# =====================================================================
func _merge(visual: Node3D) -> void:
	var glb: bool = visual.has_meta(&"glb_slots") and not (visual.get_meta(&"glb_slots") as PackedStringArray).is_empty()
	var key: String = "" if glb else "%s_%d_%d_%d" % [_data.id, _data.style, _data.vehicle, int(_data.guardian_mode)]
	var pieces: int = MeshMerge.merge_tree(visual, ChassisBuilder._role_index, _m["hull"], ChassisBuilder._keep_piece, key)
	visual.set_meta(&"merged_pieces", pieces)

static func _role_index(mat: Material) -> int:
	if mat is ShaderMaterial and mat.has_meta("role"):
		return int(MeshMerge.ROLE_INDEX.get(String(mat.get_meta("role")), -1))
	return -1

static func _keep_piece(mi: MeshInstance3D) -> bool:
	var n: String = String(mi.name)
	if MERGE_KEEP_NAMES.has(n):
		return true
	for pre: String in MERGE_KEEP_PREFIXES:
		if n.begins_with(pre):
			return true
	return false

# =====================================================================
# Modelos .glb modulares (con fallback procedural por pieza)
# =====================================================================
## Sustituye pieza a pieza. Devuelve los slots cargados (también en meta "glb_slots").
func _apply_models(visual: Node3D) -> PackedStringArray:
	var loaded: PackedStringArray = []
	var set_id: StringName = _data.model_set
	for slot: String in ModelLibrary.ROBOT_SLOTS:
		var pivot := visual.find_child(ModelLibrary.ROBOT_SLOTS[slot], true, false) as Node3D
		if pivot == null:
			continue
		var path: String = ModelLibrary.slot_path(set_id, slot)
		var mirrored: bool = false
		if not ModelLibrary.has_model(path) and slot.ends_with("_r"):
			# Pieza derecha ausente: se reutiliza la izquierda espejada.
			path = ModelLibrary.slot_path(set_id, slot.trim_suffix("_r") + "_l")
			mirrored = true
		var model := ModelLibrary.instantiate_visual(path, _m)
		if model == null:
			continue
		_attach_model(visual, pivot, model, slot, mirrored)
		loaded.append(slot)
	var airframe := visual.find_child("Airframe", true, false) as Node3D
	if airframe != null:
		var vmodel := ModelLibrary.instantiate_visual(ModelLibrary.slot_path(set_id, ModelLibrary.VEHICLE_SLOT), _m)
		if vmodel != null:
			_attach_model(visual, airframe, vmodel, ModelLibrary.VEHICLE_SLOT, false)
			# Es el casco entero en una malla (tabla por rol), como las que arma MeshMerge.
			for vm: Node in vmodel.find_children("*", "MeshInstance3D", true, false):
				vm.name = MeshMerge.MERGED_NAME
			loaded.append(ModelLibrary.VEHICLE_SLOT)
	# Armas modeladas: se cambia la malla, no el nodo (retroceso y bocas siguen igual).
	for w: Array in [["Rifle", "rifle", "RifleStripe"], ["Cannon", "cannon", "CannonRing"]]:
		var gun := visual.find_child(w[0], true, false) as MeshInstance3D
		var gm: Node3D = ModelLibrary.instantiate_visual(ModelLibrary.slot_path(set_id, w[1]), _m) if gun != null else null
		if gm == null:
			continue
		if merge_enabled:
			MeshMerge.unify_model(gm, _m["hull"], "gun_" + String(w[1]) + String(set_id), MeshMerge.zone_of(gun), "joint" if w[0] == "Rifle" else "")
		var src := gm.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		gun.mesh = src.mesh
		gun.material_override = null
		for i: int in src.mesh.get_surface_count():
			gun.set_surface_override_material(i, src.get_surface_override_material(i))
		gun.transform = Transform3D.IDENTITY
		var trim := visual.find_child(w[2], true, false)
		if trim != null:
			trim.get_parent().remove_child(trim)
			trim.free()
		gm.free()
	_apply_fold_models(visual, set_id, loaded)
	visual.set_meta(&"glb_slots", loaded)
	return loaded

## E7: alas en dos tramos y proa bajo Spine, y las mismas armas del robot en el vientre del caza.
## En reposo se ve FoldRest (backpack.glb): estas piezas esperan ocultas en la misma postura.
func _apply_fold_models(visual: Node3D, set_id: StringName, loaded: PackedStringArray) -> void:
	for slot: String in ModelLibrary.FOLD_SLOTS:
		if not ModelLibrary.has_model(ModelLibrary.slot_path(set_id, slot)):
			return
	var spine := visual.find_child("Spine", true, false) as Node3D
	if spine == null or not loaded.has(ModelLibrary.VEHICLE_SLOT):
		return
	for old: String in ["DeployWing_L", "DeployWing_R", "FoldNose"]:
		var o: Node = visual.find_child(old, true, false)
		if o != null:
			o.get_parent().remove_child(o)
			o.free()
	var nose := _pivot(spine, "FoldNose", Vector3.ZERO)
	_attach_model(visual, nose, ModelLibrary.instantiate_visual(ModelLibrary.slot_path(set_id, "nose"), _m), "nose", false)
	nose.visible = false
	for s: String in ["L", "R"]:
		var wing := _pivot(spine, "DeployWing_" + s, Vector3.ZERO)
		var tip := _pivot(wing, "TipWing_" + s, Vector3((-2.4 if s == "L" else 2.4), 0.0, 0.0))
		_attach_model(visual, wing, ModelLibrary.instantiate_visual(ModelLibrary.slot_path(set_id, "wing_in_l"), _m), "wing_in", s == "R")
		_attach_model(visual, tip, ModelLibrary.instantiate_visual(ModelLibrary.slot_path(set_id, "wing_out_l"), _m), "wing_out", s == "R")
		wing.visible = false
		var mount := visual.find_child("JetWeaponMount_" + s, true, false) as Node3D
		var gun := visual.find_child("Cannon" if s == "L" else "Rifle", true, false) as MeshInstance3D
		var jet_gun := mount.get_node_or_null("JetGun") as MeshInstance3D if mount != null else null
		if gun == null or jet_gun == null:
			continue
		mount.position = TransformFold.belly_gun_in_jet(-1.0 if s == "L" else 1.0)
		jet_gun.mesh = gun.mesh
		jet_gun.material_override = null
		for i: int in gun.mesh.get_surface_count():
			jet_gun.set_surface_override_material(i, gun.get_surface_override_material(i))
		jet_gun.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5) * Basis(Vector3.BACK, PI), Vector3.ZERO)
		var jet_tip: Vector3 = jet_gun.transform * _tip(gun.mesh)
		(mount.get_node("JetMuzzle_" + s) as Node3D).position = jet_tip
		(mount.get_node("JetMuzzle_" + s) as Node3D).set_meta(&"axis", Vector3.FORWARD)
	loaded.append_array(ModelLibrary.FOLD_SLOTS)

## Piezas por código que conviven con el modelo: las anima, oculta o busca el juego.
const STAY_WITH_MODEL: PackedStringArray = ["Scarf", "Vane", "Saya", "Tsuka", "BerserkVent", "Cannon"]

static func _stays_with_model(n: Node) -> bool:
	for pre: String in STAY_WITH_MODEL:
		if String(n.name).begins_with(pre) and not String(n.name).begins_with("CannonRing"):
			return true
	return false

func _attach_model(visual: Node3D, pivot: Node3D, model: Node3D, slot: String, mirrored: bool) -> void:
	# Fuera las mallas procedurales de ESTE pivote (no las de sus pivotes hijos,
	# ni marcadores/anclajes): menos draw calls, la pieza nueva las reemplaza.
	for c: Node in pivot.get_children():
		if c is MeshInstance3D and not _stays_with_model(c):
			pivot.remove_child(c)
			c.free()
	model.name = "Model_" + slot
	if merge_enabled:
		MeshMerge.unify_model(model, _m["hull"], String(model.get_meta(&"glb_path", slot)), MeshMerge.zone_of(pivot))
	if mirrored:
		model.scale = Vector3(-1.0, 1.0, 1.0)
	pivot.add_child(model)
	# Sockets: mueve los marcadores del rig (bocas, propulsores, pies...) al modelo.
	for sock_name: String in ModelLibrary.sockets(model):
		# Pieza derecha = izquierda espejada: su socket _L es el _R. (Sin esto el ancla del pie
		# izquierdo acababa en la pierna derecha y sus llamas y polvo salían de otro sitio.)
		var node_name: String = sock_name.trim_suffix("_L") + "_R" if mirrored and sock_name.ends_with("_L") else sock_name
		var target := visual.find_child(node_name, true, false) as Node3D
		if target == null or target.get_parent() == null:
			continue
		var sock: Node3D = ModelLibrary.sockets(model)[sock_name]
		var parent_xf: Transform3D = ModelLibrary.xform_to(target.get_parent() as Node3D, visual) if target.get_parent() is Node3D else Transform3D.IDENTITY
		target.transform = parent_xf.affine_inverse() * ModelLibrary.xform_to(sock, visual)
		if mirrored:
			target.basis = Basis.IDENTITY   # un marcador espejado apuntaría al revés

func _design_height() -> float:
	match _data.style:
		ChassisData.Style.SR5:
			return 8.4
		ChassisData.Style.TITAN_V:
			return 8.6
		ChassisData.Style.TITAN_01:
			return 8.6
		ChassisData.Style.IGNIS:
			return 8.2
		ChassisData.Style.KAGE:
			return 8.0
		ChassisData.Style.M9:
			return 8.6
	return 8.0

# =====================================================================
# Esqueleto humanoide común (proporciones en unidades de diseño)
# =====================================================================
## Devuelve los pivotes creados para que cada kit los decore.
func _skeleton(rig: Node3D, p: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	_k = out
	_p = p
	var pelvis := _pivot(rig, "Pelvis", Vector3(0.0, p.hip_y, 0.0))
	_part(pelvis, "PelvisBlock", p.pelvis, Vector3.ZERO, "dark", Vector3.ZERO, {"bottom": Vector2(0.72, 0.85)})
	out.pelvis = pelvis
	for side: int in [-1, 1]:
		var s: String = "L" if side < 0 else "R"
		var hip := _pivot(pelvis, "Hip_" + s, Vector3(p.hip_x * side, -0.2, 0.0))
		_joint(hip, "HipJoint", p.thigh.x * 0.45, 0.6, Vector3.ZERO, Vector3(0.0, 0.0, 90.0))
		_part(hip, "Thigh", p.thigh, Vector3(0.0, -p.thigh_len * 0.5, 0.0), "primary", Vector3.ZERO, {"bottom": Vector2(0.8, 0.86)})
		var knee := _pivot(hip, "Knee_" + s, Vector3(0.0, -p.thigh_len, 0.0))
		_joint(knee, "KneeJoint", p.shin.x * 0.38, p.shin.x * 0.85, Vector3.ZERO, Vector3(0.0, 0.0, 90.0))
		_part(knee, "Shin", p.shin, Vector3(0.0, -p.shin_len * 0.5, 0.06), "primary", Vector3.ZERO, {"top": Vector2(0.8, 0.82)})
		var ankle := _pivot(knee, "Ankle_" + s, Vector3(0.0, -p.shin_len, 0.0))
		_part(ankle, "Foot", p.foot, Vector3(0.0, -p.foot.y * 0.5, -p.foot.z * 0.15), "dark", Vector3.ZERO, {"top": Vector2(0.82, 0.8), "front": 0.6})
		_marker(ankle, "FootFX_" + s, Vector3(0.0, -p.foot.y, 0.0))
		if _v2:
			# Hidráulica de rodilla: vástago en el muslo y camisa en la pantorrilla (telescópico).
			_cyl(hip, "PistonRod", 0.07, p.thigh_len * 0.7, Vector3(0.0, -p.thigh_len * 0.62, p.thigh.z * 0.56), "joint")
			_cyl(knee, "PistonSleeve", 0.12, p.shin_len * 0.42, Vector3(0.0, -p.shin_len * 0.22, p.shin.z * 0.6), "dark")
			_part(hip, "ThighSidePanel", Vector3(0.1, p.thigh.y * 0.62, p.thigh.z * 0.62), Vector3(p.thigh.x * 0.48 * side, -p.thigh_len * 0.5, 0.0), "secondary", Vector3.ZERO, {"bottom": Vector2(1.0, 0.7)})
			_part(ankle, "AnkleArmor", Vector3(p.foot.x * 0.8, p.foot.y * 1.4, p.foot.z * 0.32), Vector3(0.0, 0.05, p.foot.z * 0.2), "primary", Vector3.ZERO, {"top": Vector2(0.75, 0.7)})
		out["hip_" + s] = hip
		out["knee_" + s] = knee
		out["ankle_" + s] = ankle
	var spine := _pivot(rig, "Spine", Vector3(0.0, p.spine_y, 0.0))
	_part(spine, "Waist", p.waist, Vector3(0.0, p.waist.y * 0.4, 0.0), "joint", Vector3.ZERO, {"bottom": Vector2(0.82, 0.86)})
	_part(spine, "Chest", p.chest, Vector3(0.0, p.chest_y, 0.0), "primary", Vector3.ZERO, {"bottom": Vector2(0.74, 0.82), "top": Vector2(1.0, 0.92), "shift": Vector2(0.0, -0.08)})
	# Tomas de aire del pecho y escotilla de cabina.
	for cs: float in [-1.0, 1.0]:
		_box(spine, "ChestVent", Vector3(p.chest.x * 0.18, p.chest.y * 0.28, 0.1), Vector3(p.chest.x * 0.3 * cs, p.chest_y + p.chest.y * 0.12, -p.chest.z * 0.52), "dark")
	_box(spine, "Hatch", Vector3(p.chest.x * 0.26, p.chest.y * 0.36, 0.08), Vector3(0.0, p.chest_y - p.chest.y * 0.18, -p.chest.z * 0.52), "secondary")
	out.spine = spine
	var neck := _pivot(spine, "Neck", Vector3(0.0, p.neck_y, 0.0))
	_part(neck, "Head", p.head, Vector3(0.0, p.head.y * 0.55, 0.0), "primary", Vector3.ZERO, {"top": Vector2(0.78, 0.84)})
	_box(neck, "Visor", Vector3(p.head.x * 0.8, p.head.y * 0.22, 0.08), Vector3(0.0, p.head.y * 0.62, -p.head.z * 0.52), "glow")
	# Rostro de Mobile Suit: careta inferior, mejillas con rejilla y ceja sobre el visor.
	_part(neck, "Faceplate", Vector3(p.head.x * 0.62, p.head.y * 0.32, 0.16), Vector3(0.0, p.head.y * 0.28, -p.head.z * 0.5), "secondary", Vector3.ZERO, {"bottom": Vector2(0.55, 1.0)})
	_box(neck, "Brow", Vector3(p.head.x * 0.92, p.head.y * 0.12, p.head.z * 0.3), Vector3(0.0, p.head.y * 0.82, -p.head.z * 0.38), "primary")
	for hs: float in [-1.0, 1.0]:
		_box(neck, "Cheek", Vector3(0.1, p.head.y * 0.45, p.head.z * 0.6), Vector3(p.head.x * 0.52 * hs, p.head.y * 0.45, -p.head.z * 0.05), "dark")
	out.neck = neck
	var pack := _pivot(spine, "Backpack", Vector3(0.0, p.chest_y, p.chest.z * 0.5 + p.pack.z * 0.4))
	_part(pack, "PackBody", p.pack, Vector3.ZERO, "dark", Vector3.ZERO, {"top": Vector2(0.86, 0.8), "bottom": Vector2(0.94, 0.9)})
	# Mochila: núcleo de energía y toberas verniers (lectura de propulsores).
	_box(pack, "PackCore", Vector3(p.pack.x * 0.18, p.pack.y * 0.28, 0.06), Vector3(0.0, 0.1, p.pack.z * 0.52), "glow")
	for vs: float in [-1.0, 1.0]:
		_nozzle(pack, "Vernier", 0.18, 0.4, Vector3(p.pack.x * 0.42 * vs, p.pack.y * 0.42, p.pack.z * 0.45), Vector3(90.0, 0.0, 0.0))
	# Faldones frontales y laterales (silueta clásica de Mobile Suit).
	for fs: float in [-1.0, 1.0]:
		if _v2:
			_box(pelvis, "FrontSkirt", Vector3(p.pelvis.x * 0.36, p.pelvis.y * 1.1, 0.22), Vector3(p.pelvis.x * 0.25 * fs, -p.pelvis.y * 0.35, -p.pelvis.z * 0.56), "primary", Vector3(-12.0, 0.0, 0.0))
		else:
			# Faldón con bisagra: MechaPose lo levanta con el muslo (no lo atraviesa).
			var hinge := _pivot(pelvis, "Skirt_" + ("L" if fs < 0.0 else "R"), Vector3(p.pelvis.x * 0.25 * fs, p.pelvis.y * 0.2, -p.pelvis.z * 0.5))
			_part(hinge, "FrontSkirt", Vector3(p.pelvis.x * 0.38, p.pelvis.y * 1.15, 0.24), Vector3(0.0, -p.pelvis.y * 0.55, -0.12), "primary", Vector3(-10.0, 0.0, 0.0), {"bottom": Vector2(0.72, 0.8)})
			_part(hinge, "SkirtInset", Vector3(p.pelvis.x * 0.2, p.pelvis.y * 0.5, 0.12), Vector3(0.0, -p.pelvis.y * 0.5, -0.26), "secondary", Vector3(-10.0, 0.0, 0.0), {"bottom": Vector2(0.6, 1.0)})
			_cyl(hinge, "SkirtHinge", 0.1, p.pelvis.x * 0.3, Vector3.ZERO, "joint", Vector3(0.0, 0.0, 90.0))
		_box(pelvis, "SideSkirt", Vector3(0.22, p.pelvis.y * 1.2, p.pelvis.z * 0.8), Vector3(p.pelvis.x * 0.56 * fs, -p.pelvis.y * 0.3, 0.0), "secondary", Vector3(0.0, 0.0, 8.0 * fs))
	out.pack = pack
	for side: int in [-1, 1]:
		var s: String = "L" if side < 0 else "R"
		var shoulder := _pivot(spine, "Shoulder_" + s, Vector3(p.shoulder_x * side, p.shoulder_y, 0.0))
		_joint(shoulder, "ShoulderJoint", p.upper.x * 0.55, 0.5, Vector3.ZERO, Vector3(0.0, 0.0, 90.0))
		_part(shoulder, "UpperArm", p.upper, Vector3(0.0, -p.upper_len * 0.5, 0.0), "primary", Vector3.ZERO, {"bottom": Vector2(0.86, 0.9)})
		var elbow := _pivot(shoulder, "Elbow_" + s, Vector3(0.0, -p.upper_len, 0.0))
		_joint(elbow, "ElbowJoint", p.forearm.x * 0.38, p.forearm.x * 0.75, Vector3.ZERO, Vector3(0.0, 0.0, 90.0))
		_part(elbow, "Forearm", p.forearm, Vector3(0.0, -p.forearm_len * 0.5, -0.05), "primary", Vector3.ZERO, {"top": Vector2(0.8, 0.84)})
		if _v2:
			_box(elbow, "Hand", Vector3(0.6, 0.5, 0.6) * p.get("hand_scale", 1.0), Vector3(0.0, -p.forearm_len - 0.2, 0.0), "dark")
		else:
			_hand(elbow, side, float(p.get("hand_scale", 1.0)), p.forearm_len)
		if _v2:
			_cyl(shoulder, "ArmPiston", 0.06, p.upper_len * 0.6, Vector3(0.0, -p.upper_len * 0.55, p.upper.z * 0.56), "joint")
			_cyl(elbow, "ArmSleeve", 0.1, p.forearm_len * 0.35, Vector3(0.0, -p.forearm_len * 0.2, p.forearm.z * 0.55), "dark")
			for g: int in 3:
				_box(elbow, "WristFin", Vector3(0.08, p.forearm.y * 0.3, p.forearm.z * 0.5), Vector3((p.forearm.x * 0.5 + 0.02) * side, -p.forearm_len * (0.45 + 0.13 * float(g)), 0.0), "dark")
		var mount := _marker(elbow, "WeaponMount_" + s, Vector3(0.6 * side * p.get("hand_scale", 1.0), -p.forearm_len * 0.55, -0.35))
		out["shoulder_" + s] = shoulder
		out["elbow_" + s] = elbow
		out["mount_" + s] = mount
	return out

## Mano cerrada: palma, cuatro dedos y pulgar (antes, un cubo).
func _hand(elbow: Node3D, side: int, hs: float, fl: float) -> void:
	_part(elbow, "Hand", Vector3(0.42, 0.44, 0.6) * hs, Vector3(0.0, -fl - 0.16 * hs, 0.0), "dark", Vector3.ZERO, {"top": Vector2(0.8, 0.8)})
	for j: int in 4:
		_part(elbow, "Finger", Vector3(0.2, 0.36, 0.125) * hs, Vector3(-0.1 * side * hs, -fl - 0.5 * hs, (-0.21 + 0.14 * float(j)) * hs), "joint", Vector3(0.0, 0.0, -16.0 * side))
	_part(elbow, "Thumb", Vector3(0.16, 0.34, 0.16) * hs, Vector3(-0.2 * side * hs, -fl - 0.3 * hs, -0.33 * hs), "joint", Vector3(24.0, 0.0, -10.0 * side))

## E4 parte 2: mecánica visible que une las piezas (los 6 chasis por código). Todo cuelga de
## pivotes que ya existen, así que se funde en la misma malla: casi sin llamadas nuevas.
##   Hombro: clavícula y zócalo entre pecho y brazo, trapecio blindado encima.
##   Cuello con anillos y gorguera · abdomen en láminas · tapas de cadera.
##   Pistones en codos y rodillas · codera, espinillera, talón · toberas que giran.
func _mechanics() -> void:
	var p: Dictionary = _p
	var spine: Node3D = _k.spine
	var pelvis: Node3D = _k.pelvis
	var c: Vector3 = p.chest
	var top_y: float = p.chest_y + c.y * 0.5
	var ur: float = p.upper.x * 0.5
	for side: int in [-1, 1]:
		var s: String = "L" if side < 0 else "R"
		var fs: float = float(side)
		# --- Hombro ---
		var x0: float = c.x * 0.34
		var x1: float = p.shoulder_x
		_ringed(spine, "Clavicle", ur * 0.92, x1 - x0, 4, Vector3((x0 + x1) * 0.5 * fs, p.shoulder_y, 0.0), Vector3(0.0, 0.0, 90.0))
		_part(spine, "ShoulderSocket", Vector3(0.34, c.y * 0.66, c.z * 0.64), Vector3((c.x * 0.5 - 0.02) * fs, p.shoulder_y - 0.05, 0.0), "dark", Vector3(0.0, 0.0, 5.0 * fs), {"bottom": Vector2(0.8, 0.7), "top": Vector2(0.9, 0.8)})
		var tx0: float = p.head.x * 0.55
		_part(spine, "Trapezius", Vector3(x1 - tx0 + 0.1, 0.3, c.z * 0.52), Vector3((x1 + tx0) * 0.5 * fs, lerpf(top_y, p.shoulder_y + ur * 1.25, 0.5), 0.06), "primary",
			Vector3(0.0, 0.0, -rad_to_deg(atan2(top_y - (p.shoulder_y + ur * 1.25), x1 - tx0)) * fs), {"top": Vector2(0.94, 0.7)})
		# Cilindro que empuja el hombro desde la espalda.
		_cyl(spine, "ShoulderRam", 0.09, (x1 - x0) * 0.95, Vector3((x0 + x1) * 0.5 * fs, p.shoulder_y - ur * 0.5, ur * 1.25), "joint", Vector3(0.0, -14.0 * fs, 90.0))
		# --- Brazo ---
		var sh: Node3D = _k["shoulder_" + s]
		var el: Node3D = _k["elbow_" + s]
		_part(sh, "ArmPlate", Vector3(0.16, p.upper.y * 0.56, p.upper.z * 0.74), Vector3(p.upper.x * 0.5 * fs, -p.upper_len * 0.56, 0.0), "secondary", Vector3.ZERO, {"bottom": Vector2(1.0, 0.72)})
		_cyl(sh, "ArmPiston", 0.06, p.upper_len * 0.6, Vector3(0.0, -p.upper_len * 0.6, -p.upper.z * 0.54), "joint")
		_cyl(el, "ArmSleeve", 0.1, p.forearm_len * 0.34, Vector3(0.0, -p.forearm_len * 0.24, -p.forearm.z * 0.5), "dark")
		_part(el, "ElbowGuard", Vector3(p.forearm.x * 0.62, 0.62, 0.26), Vector3(0.0, 0.02, p.forearm.z * 0.46), "secondary", Vector3(8.0, 0.0, 0.0), {"top": Vector2(0.6, 0.8), "bottom": Vector2(0.8, 1.0)})
		_ringed(el, "WristCuff", 0.27 * float(p.get("hand_scale", 1.0)), 0.22, 1, Vector3(0.0, -p.forearm_len, 0.0), Vector3.ZERO)
		# --- Pierna ---
		var hip: Node3D = _k["hip_" + s]
		var knee: Node3D = _k["knee_" + s]
		var ank: Node3D = _k["ankle_" + s]
		_joint(hip, "HipCap", p.thigh.x * 0.36, 0.2, Vector3(p.thigh.x * 0.5 * fs, -0.02, 0.0), Vector3(0.0, 0.0, 90.0))
		_part(hip, "ThighSidePanel", Vector3(0.14, p.thigh.y * 0.52, p.thigh.z * 0.6), Vector3(p.thigh.x * 0.5 * fs, -p.thigh_len * 0.56, 0.0), "secondary", Vector3.ZERO, {"bottom": Vector2(1.0, 0.66)})
		for px: float in [-0.24, 0.24]:
			_cyl(hip, "PistonRod", 0.06, p.thigh_len * 0.62, Vector3(p.thigh.x * px, -p.thigh_len * 0.64, p.thigh.z * 0.5), "joint")
			_cyl(knee, "PistonSleeve", 0.1, p.shin_len * 0.34, Vector3(p.thigh.x * px, -p.shin_len * 0.16, p.shin.z * 0.46), "dark")
		_part(knee, "ShinPlate", Vector3(p.shin.x * 0.6, p.shin.y * 0.58, 0.2), Vector3(0.0, -p.shin_len * 0.66, 0.06 - p.shin.z * 0.48), "secondary", Vector3(4.0, 0.0, 0.0), {"top": Vector2(0.72, 1.0), "bottom": Vector2(0.86, 1.0)})
		for g: int in 3:
			_box(knee, "CalfSlat", Vector3(p.shin.x * 0.5, 0.07, 0.14), Vector3(0.0, -p.shin_len * (0.52 + 0.11 * float(g)), 0.06 + p.shin.z * 0.5), "dark")
		_joint(ank, "AnkleJoint", p.foot.x * 0.24, p.foot.x * 0.6, Vector3(0.0, 0.02, 0.0), Vector3(0.0, 0.0, 90.0))
		_part(ank, "AnkleArmor", Vector3(p.foot.x * 0.78, p.foot.y * 1.35, 0.24), Vector3(0.0, 0.06, -p.foot.z * 0.2), "primary", Vector3(-24.0, 0.0, 0.0), {"top": Vector2(0.66, 1.0)})
		_part(ank, "Heel", Vector3(p.foot.x * 0.62, p.foot.y * 1.2, p.foot.z * 0.2), Vector3(0.0, -p.foot.y * 0.34, p.foot.z * 0.36), "joint", Vector3.ZERO, {"top": Vector2(0.7, 0.6)})
		# --- Tobera orientable: la llama cuelga del mismo pivote ---
		var th := _k.pack.get_node_or_null("Thruster_" + s) as MeshInstance3D
		var fx := _k.pack.get_node_or_null("ThrusterFX_" + s) as Node3D
		if th != null and fx != null:
			var at: Vector3 = th.position
			var r: float = (th.mesh as CylinderMesh).top_radius
			var noz := _pivot(_k.pack, "Nozzle_" + s, at)
			_k.pack.remove_child(th)
			th.free()
			_k.pack.remove_child(fx)
			noz.add_child(fx)
			fx.position -= at
			_joint(noz, "Gimbal", r * 0.95, r * 1.9, Vector3(0.0, 0.0, -r * 0.2), Vector3(0.0, 0.0, 90.0))
			_nozzle(noz, "Thruster_" + s, r * 1.2, r * 2.3, Vector3(0.0, 0.0, r * 0.75), Vector3(90.0, 0.0, 0.0))
			_ringed(noz, "NozzleRing", r * 1.12, r * 0.35, 1, Vector3(0.0, 0.0, r * 0.7), Vector3(90.0, 0.0, 0.0))
		# --- Cabeza ---
		_joint(_k.neck, "EarDisc", p.head.y * 0.24, 0.14, Vector3(p.head.x * 0.54 * fs, p.head.y * 0.55, 0.04), Vector3(0.0, 0.0, 90.0))
		_cyl(spine, "NeckRam", 0.055, 0.5, Vector3(p.head.x * 0.36 * fs, p.neck_y - 0.06, 0.18), "joint", Vector3(-14.0, 0.0, 12.0 * fs))
		_cyl(spine, "WaistRam", 0.09, p.waist.y * 1.1, Vector3(p.waist.x * 0.42 * fs, p.waist.y * 0.42, -p.waist.z * 0.3), "joint", Vector3(0.0, 0.0, -9.0 * fs))
	# --- Cuello, gorguera y abdomen ---
	var nk0: float = top_y - 0.25
	_ringed(spine, "NeckColumn", p.head.x * 0.36, p.neck_y + 0.16 - nk0, 3, Vector3(0.0, (p.neck_y + 0.16 + nk0) * 0.5, 0.02), Vector3.ZERO)
	_part(spine, "Gorget", Vector3(p.head.x * 1.35, 0.4, 0.26), Vector3(0.0, p.neck_y - 0.04, -p.head.z * 0.5), "secondary", Vector3(-20.0, 0.0, 0.0), {"bottom": Vector2(0.55, 1.0)})
	for a: int in 3:
		_part(spine, "AbsPlate", Vector3(p.waist.x * (0.74 - 0.1 * float(a)), p.waist.y * 0.27, 0.26), Vector3(0.0, p.waist.y * (0.78 - 0.31 * float(a)), -p.waist.z * 0.46), "secondary" if a != 1 else "dark", Vector3.ZERO, {"bottom": Vector2(0.9, 0.9)})
	_part(pelvis, "RearSkirt", Vector3(p.pelvis.x * 0.62, p.pelvis.y * 1.05, 0.22), Vector3(0.0, -p.pelvis.y * 0.3, p.pelvis.z * 0.54), "primary", Vector3(12.0, 0.0, 0.0), {"bottom": Vector2(0.7, 0.8)})
	if _data.style != ChassisData.Style.M9 and _data.style != ChassisData.Style.SR5:
		_part(pelvis, "Codpiece", Vector3(p.pelvis.x * 0.24, p.pelvis.y * 0.95, 0.42), Vector3(0.0, -p.pelvis.y * 0.18, -p.pelvis.z * 0.5), "accent", Vector3.ZERO, {"bottom": Vector2(0.5, 0.8)})

## Pieza torneada con anillos (fuelle blindado): cuello, clavícula, muñeca.
func _ringed(parent: Node, n: String, radius: float, length: float, rings: int, pos: Vector3, rot: Vector3) -> MeshInstance3D:
	var prof := PackedVector2Array()
	var step: float = length / float(rings)
	for i: int in rings:
		var y: float = -length * 0.5 + step * float(i)
		prof.append_array(PackedVector2Array([Vector2(radius * 0.8, y), Vector2(radius, y + step * 0.18), Vector2(radius, y + step * 0.72), Vector2(radius * 0.8, y + step * 0.9)]))
	return _mesh(parent, n, HullMesh.lathe(prof, 14), pos, "joint", rot)

## Rifle (derecha) y cañón (izquierda) con sus bocas. Escala según el chasis.
func _weapons(k: Dictionary, scale: float) -> void:
	var mr: Node3D = k.mount_R
	_box(mr, "Rifle", Vector3(0.45, 2.6, 0.6) * scale, Vector3(0.0, -1.0 * scale, -0.1), "dark")
	_box(mr, "RifleStripe", Vector3(0.5, 0.5, 0.65) * scale, Vector3(0.0, -0.3 * scale, -0.1), "accent")
	_marker(mr, "Muzzle_Primary", Vector3(0.0, -2.4 * scale, -0.1))
	var ml: Node3D = k.mount_L
	_cyl(ml, "Cannon", 0.42 * scale, 3.0 * scale, Vector3(0.0, -1.2 * scale, 0.0), "dark")
	_cyl(ml, "CannonRing", 0.5 * scale, 0.5 * scale, Vector3(0.0, -0.3 * scale, 0.0), "accent")
	_marker(ml, "Muzzle_Secondary", Vector3(0.0, -3.0 * scale, 0.0))

# =====================================================================
# GV-3 Gaviota (diseño de la Fase 1, mismas proporciones)
# =====================================================================
func _build_gv3(rig: Node3D) -> void:
	var k: Dictionary = _skeleton(rig, {
		"hip_y": 3.7, "pelvis": Vector3(2.4, 0.9, 1.6), "hip_x": 0.95,
		"thigh": Vector3(1.0, 1.6, 1.15), "thigh_len": 1.6, "shin": Vector3(1.15, 1.55, 1.35), "shin_len": 1.55,
		"foot": Vector3(1.25, 0.35, 2.1), "spine_y": 4.1, "waist": Vector3(1.7, 0.8, 1.2),
		"chest": Vector3(3.0, 1.4, 1.9), "chest_y": 1.45, "neck_y": 2.45, "head": Vector3(0.95, 0.75, 1.05),
		"pack": Vector3(2.0, 1.6, 0.9), "shoulder_x": 2.15, "shoulder_y": 1.75,
		"upper": Vector3(0.75, 1.4, 0.8), "upper_len": 1.6, "forearm": Vector3(0.95, 1.35, 1.05), "forearm_len": 1.35})
	_part(k.pelvis, "Codpiece", Vector3(1.0, 0.8, 0.5), Vector3(0.0, -0.2, -0.85), "accent", Vector3.ZERO, {"bottom": Vector2(0.45, 0.8)})
	for s: String in ["L", "R"]:
		var side: float = -1.0 if s == "L" else 1.0
		_part(k["hip_" + s], "ThighArmor", Vector3(1.1, 0.9, 0.3), Vector3(0.0, -0.7, -0.62), "accent", Vector3(-4.0, 0.0, 0.0), {"bottom": Vector2(0.7, 1.0)})
		_part(k["knee_" + s], "KneeGuard", Vector3(0.95, 0.8, 0.5), Vector3(0.0, 0.05, -0.62), "primary", Vector3(-10.0, 0.0, 0.0), {"top": Vector2(0.55, 0.6), "front": 0.75})
		_part(k["knee_" + s], "CalfThruster", Vector3(0.7, 0.9, 0.5), Vector3(0.0, -0.6, 0.85), "joint", Vector3.ZERO, {"top": Vector2(0.8, 0.7)})
		_part(k["ankle_" + s], "Toe", Vector3(1.1, 0.25, 0.5), Vector3(0.0, -0.22, -1.45), "accent", Vector3.ZERO, {"top": Vector2(0.8, 0.6), "front": 0.5})
		_part(k["shoulder_" + s], "ShoulderPad", Vector3(1.25, 1.05, 1.55), Vector3(0.3 * side, 0.2, 0.0), "accent", Vector3(0.0, 0.0, -6.0 * side), {"top": Vector2(0.72, 0.8), "shift": Vector2(0.12 * side, 0.0)})
		if _v2:
			# Hombrera en capas: canto inferior, rejilla lateral y remate superior.
			_part(k["shoulder_" + s], "ShoulderRim", Vector3(1.32, 0.18, 1.62), Vector3(0.3 * side, -0.38, 0.0), "dark", Vector3(0.0, 0.0, -6.0 * side), {"top": Vector2(0.96, 0.96)})
			for v: int in 3:
				_box(k["shoulder_" + s], "ShoulderVent", Vector3(0.06, 0.5, 0.18), Vector3(0.96 * side, 0.15, -0.4 + 0.4 * float(v)), "dark")
			_part(k["shoulder_" + s], "ShoulderCap", Vector3(0.7, 0.2, 1.0), Vector3(0.38 * side, 0.78, 0.0), "primary", Vector3(0.0, 0.0, -6.0 * side), {"top": Vector2(0.7, 0.8)})
		_part(k.pack, "FoldedWing_" + s, Vector3(0.2, 2.2, 1.3), Vector3(1.15 * side, 0.4, 0.35), "primary", Vector3(0.0, 0.0, -14.0 * side), {"top": Vector2(1.0, 0.45), "shift": Vector2(0.0, 0.3)})
		_nozzle(k.pack, "Thruster_" + s, 0.32, 0.7, Vector3(0.55 * side, -0.45, 0.6), Vector3(90.0, 0.0, 0.0))
		_marker(k.pack, "ThrusterFX_" + s, Vector3(0.55 * side, -0.45, 1.0))
	if _v2:
		_deploy_wings(k.pack)
		_fold_nose(k.spine)
	_part(k.spine, "ChestPlate", Vector3(1.8, 0.55, 0.2), Vector3(0.0, 1.55, -1.02), "accent", Vector3(-8.0, 0.0, 0.0), {"bottom": Vector2(0.6, 1.0)})
	if _v2:
		# Tomas de aire con lamas, cuello en V y abdomen segmentado.
		for cs: float in [-1.0, 1.0]:
			for l: int in 3:
				_box(k.spine, "IntakeSlat", Vector3(0.5, 0.06, 0.12), Vector3(0.9 * cs, 1.2 + 0.13 * float(l), -1.0), "joint")
			_part(k.spine, "ChestFlank", Vector3(0.25, 1.1, 1.5), Vector3(1.42 * cs, 1.35, 0.05), "secondary", Vector3(0.0, 0.0, 6.0 * cs), {"bottom": Vector2(0.5, 0.8)})
		for a: int in 3:
			_part(k.spine, "AbsPlate", Vector3(1.0 - 0.12 * float(a), 0.2, 0.3), Vector3(0.0, 0.62 - 0.24 * float(a), -0.62), "secondary", Vector3.ZERO, {"bottom": Vector2(0.9, 0.9)})
	_part(k.spine, "Collar", Vector3(2.2, 0.35, 1.5), Vector3(0.0, 2.25, 0.05), "dark", Vector3.ZERO, {"top": Vector2(0.7, 0.8)})
	_part(k.neck, "Crest", Vector3(0.12, 0.55, 0.9), Vector3(0.0, 0.95, 0.05), "accent", Vector3(-18.0, 0.0, 0.0), {"top": Vector2(1.0, 0.3), "shift": Vector2(0.0, 0.25)})
	_part(k.neck, "Antenna_L", Vector3(0.08, 0.9, 0.18), Vector3(-0.42, 1.05, 0.15), "accent", Vector3(0.0, 0.0, 22.0), {"top": Vector2(0.5, 0.25)})
	_part(k.neck, "Antenna_R", Vector3(0.08, 0.9, 0.18), Vector3(0.42, 1.05, 0.15), "accent", Vector3(0.0, 0.0, -22.0), {"top": Vector2(0.5, 0.25)})
	_weapons(k, 1.0)

# =====================================================================
# SR-5 Centella: duelista esbelto. Aletas en V, faldones, núcleo en el
# pecho (el web cambia su color según el perfil), alas binder dorsales.
# =====================================================================
func _build_sr5(rig: Node3D) -> void:
	var k: Dictionary = _skeleton(rig, {
		"hip_y": 4.0, "pelvis": Vector3(1.9, 0.7, 1.3), "hip_x": 0.78,
		"thigh": Vector3(0.82, 1.85, 0.95), "thigh_len": 1.85, "shin": Vector3(0.95, 1.75, 1.1), "shin_len": 1.75,
		"foot": Vector3(0.95, 0.32, 1.9), "spine_y": 4.35, "waist": Vector3(1.2, 0.8, 0.95),
		"chest": Vector3(2.5, 1.35, 1.6), "chest_y": 1.45, "neck_y": 2.4, "head": Vector3(0.8, 0.72, 0.9),
		"pack": Vector3(1.4, 1.5, 0.7), "shoulder_x": 1.85, "shoulder_y": 1.8,
		"upper": Vector3(0.62, 1.4, 0.68), "upper_len": 1.6, "forearm": Vector3(0.8, 1.4, 0.88), "forearm_len": 1.4,
		"hand_scale": 0.85})
	# Faldones (frontal y laterales) como en el modelo web.
	_box(k.pelvis, "SkirtFront", Vector3(0.75, 1.0, 0.12), Vector3(0.0, -0.5, -0.72), "primary", Vector3(12.0, 0.0, 0.0))
	_box(k.pelvis, "SkirtStripe", Vector3(0.12, 0.8, 0.14), Vector3(0.0, -0.45, -0.8), "accent", Vector3(12.0, 0.0, 0.0))
	for s: String in ["L", "R"]:
		var side: float = -1.0 if s == "L" else 1.0
		_box(k.pelvis, "SkirtSide_" + s, Vector3(0.12, 1.0, 1.0), Vector3(1.05 * side, -0.35, 0.0), "primary", Vector3(0.0, 0.0, 10.0 * side))
		_box(k["knee_" + s], "KneeSpike", Vector3(0.6, 0.9, 0.45), Vector3(0.0, 0.15, -0.6), "secondary", Vector3(-20.0, 0.0, 0.0))
		_box(k["knee_" + s], "ShinFin", Vector3(0.12, 1.2, 0.6), Vector3(0.5 * side, -0.9, 0.2), "accent")
		_box(k["ankle_" + s], "Heel", Vector3(0.7, 0.4, 0.5), Vector3(0.0, -0.1, 0.75), "secondary")
		_box(k["shoulder_" + s], "ShoulderPlate", Vector3(1.1, 0.35, 1.3), Vector3(0.25 * side, 0.4, 0.0), "primary", Vector3(0.0, 0.0, -18.0 * side))
		_box(k["shoulder_" + s], "ShoulderTrim", Vector3(1.12, 0.1, 1.32), Vector3(0.25 * side, 0.22, 0.0), "accent", Vector3(0.0, 0.0, -18.0 * side))
		_box(k["elbow_" + s], "ForearmBlade", Vector3(0.12, 1.3, 0.5), Vector3(0.45 * side, -0.7, 0.0), "accent")
		# Alas binder: placas largas inclinadas.
		_box(k.pack, "Binder_" + s, Vector3(0.18, 3.0, 0.9), Vector3(0.95 * side, 0.9, 0.25), "secondary", Vector3(-12.0, 0.0, -24.0 * side))
		_box(k.pack, "BinderEdge_" + s, Vector3(0.2, 2.6, 0.12), Vector3(1.05 * side, 1.0, -0.2), "accent", Vector3(-12.0, 0.0, -24.0 * side))
		_cyl(k.pack, "Thruster_" + s, 0.26, 0.6, Vector3(0.4 * side, -0.5, 0.45), "joint", Vector3(90.0, 0.0, 0.0))
		_marker(k.pack, "ThrusterFX_" + s, Vector3(0.4 * side, -0.5, 0.8))
		# Aletas en V
		_box(k.neck, "VFin_" + s, Vector3(0.9, 0.1, 0.08), Vector3(0.38 * side, 0.95, -0.42), "accent", Vector3(0.0, 0.0, 32.0 * side))
	_box(k.neck, "FaceGuard", Vector3(0.5, 0.25, 0.1), Vector3(0.0, 0.2, -0.48), "secondary")
	_box(k.neck, "ForeheadGem", Vector3(0.16, 0.16, 0.1), Vector3(0.0, 0.82, -0.47), "glow")
	_box(k.spine, "ChestCore", Vector3(0.55, 0.55, 0.12), Vector3(0.0, 1.5, -0.86), "glow", Vector3(0.0, 0.0, 45.0))
	_box(k.spine, "ChestVent_L", Vector3(0.6, 0.35, 0.14), Vector3(-0.75, 1.35, -0.84), "accent")
	_box(k.spine, "ChestVent_R", Vector3(0.6, 0.35, 0.14), Vector3(0.75, 1.35, -0.84), "accent")
	_box(k.spine, "Collar", Vector3(1.8, 0.3, 1.2), Vector3(0.0, 2.2, 0.05), "secondary")
	_weapons(k, 0.85)

# =====================================================================
# TITÁN-V: transporte blindado hecho guardián. Pecho = frente de camión
# (parabrisas, parrilla, faros ámbar), ruedas en hombros y pantorrillas,
# escapes dorsales. Ancho y pesado.
# =====================================================================
func _build_titan_v(rig: Node3D) -> void:
	var k: Dictionary = _skeleton(rig, {
		"hip_y": 3.6, "pelvis": Vector3(2.8, 1.0, 1.8), "hip_x": 1.15,
		"thigh": Vector3(1.25, 1.55, 1.35), "thigh_len": 1.55, "shin": Vector3(1.45, 1.6, 1.6), "shin_len": 1.6,
		"foot": Vector3(1.55, 0.45, 2.4), "spine_y": 4.0, "waist": Vector3(2.0, 0.8, 1.4),
		"chest": Vector3(3.8, 1.9, 2.3), "chest_y": 1.6, "neck_y": 2.75, "head": Vector3(0.95, 0.7, 1.0),
		"pack": Vector3(2.6, 1.9, 1.0), "shoulder_x": 2.75, "shoulder_y": 1.95,
		"upper": Vector3(0.95, 1.35, 1.0), "upper_len": 1.55, "forearm": Vector3(1.2, 1.4, 1.25), "forearm_len": 1.4,
		"hand_scale": 1.15})
	# Frente de camión en el pecho
	_box(k.spine, "Windshield_L", Vector3(1.45, 0.75, 0.1), Vector3(-0.8, 2.05, -1.15), "glass", Vector3(-12.0, 8.0, 0.0))
	_box(k.spine, "Windshield_R", Vector3(1.45, 0.75, 0.1), Vector3(0.8, 2.05, -1.15), "glass", Vector3(-12.0, -8.0, 0.0))
	_box(k.spine, "Grille", Vector3(2.2, 0.9, 0.12), Vector3(0.0, 1.05, -1.18), "dark")
	for i: int in 5:
		_box(k.spine, "GrilleSlat_%d" % i, Vector3(2.1, 0.07, 0.16), Vector3(0.0, 0.7 + i * 0.17, -1.22), "secondary")
	_box(k.spine, "Headlight_L", Vector3(0.45, 0.25, 0.12), Vector3(-1.45, 1.05, -1.2), "glow")
	_box(k.spine, "Headlight_R", Vector3(0.45, 0.25, 0.12), Vector3(1.45, 1.05, -1.2), "glow")
	_box(k.spine, "Bumper", Vector3(3.6, 0.3, 0.4), Vector3(0.0, 0.5, -1.15), "accent")
	_box(k.neck, "HeadCrest", Vector3(0.7, 0.18, 0.9), Vector3(0.0, 0.85, 0.0), "accent")
	for s: String in ["L", "R"]:
		var side: float = -1.0 if s == "L" else 1.0
		_box(k["shoulder_" + s], "ShoulderBlock", Vector3(1.5, 1.2, 1.7), Vector3(0.35 * side, 0.3, 0.0), "secondary")
		_box(k["shoulder_" + s], "ShoulderStripe", Vector3(1.52, 0.18, 1.72), Vector3(0.35 * side, 0.55, 0.0), "accent")
		_cyl(k["shoulder_" + s], "ShoulderWheel", 0.6, 0.45, Vector3(1.05 * side, 0.25, 0.0), "tire", Vector3(0.0, 0.0, 90.0))
		_cyl(k["knee_" + s], "CalfWheel", 0.55, 0.42, Vector3(0.82 * side, -0.9, 0.2), "tire", Vector3(0.0, 0.0, 90.0))
		_box(k["knee_" + s], "KneePlate", Vector3(1.2, 0.8, 0.45), Vector3(0.0, 0.05, -0.8), "accent")
		_box(k["elbow_" + s], "ForearmGuard", Vector3(1.3, 1.0, 0.3), Vector3(0.0, -0.7, -0.7), "secondary")
		_cyl(k.pack, "Exhaust_" + s, 0.22, 2.4, Vector3(1.0 * side, 1.3, 0.2), "dark")
		_cyl(k.pack, "Thruster_" + s, 0.36, 0.7, Vector3(0.6 * side, -0.55, 0.6), "joint", Vector3(90.0, 0.0, 0.0))
		_marker(k.pack, "ThrusterFX_" + s, Vector3(0.6 * side, -0.55, 1.0))
	_weapons(k, 1.15)

# =====================================================================
# TITÁN-01: coloso de asalto naval-industrial. Proa de casco en el pecho,
# paneles de óxido, reactor de plasma (el núcleo de titan01.ts), torretas
# en los hombros y chimeneas dorsales. El más alto y masivo.
# =====================================================================
func _build_titan01(rig: Node3D) -> void:
	var k: Dictionary = _skeleton(rig, {
		"hip_y": 3.4, "pelvis": Vector3(3.0, 1.1, 2.0), "hip_x": 1.25,
		"thigh": Vector3(1.4, 1.45, 1.5), "thigh_len": 1.45, "shin": Vector3(1.7, 1.55, 1.8), "shin_len": 1.55,
		"foot": Vector3(1.9, 0.5, 2.6), "spine_y": 3.85, "waist": Vector3(2.2, 0.8, 1.6),
		"chest": Vector3(4.2, 2.2, 2.6), "chest_y": 1.7, "neck_y": 3.0, "head": Vector3(0.9, 0.6, 1.0),
		"pack": Vector3(3.0, 2.2, 1.2), "shoulder_x": 3.0, "shoulder_y": 2.1,
		"upper": Vector3(1.05, 1.3, 1.1), "upper_len": 1.5, "forearm": Vector3(1.45, 1.5, 1.5), "forearm_len": 1.5,
		"hand_scale": 1.3})
	# Proa: placas en ángulo que forman un casco de barco
	_box(k.spine, "Prow_L", Vector3(2.3, 1.7, 0.3), Vector3(-0.85, 1.6, -1.25), "primary", Vector3(0.0, 24.0, 0.0))
	_box(k.spine, "Prow_R", Vector3(2.3, 1.7, 0.3), Vector3(0.85, 1.6, -1.25), "primary", Vector3(0.0, -24.0, 0.0))
	_box(k.spine, "Keel", Vector3(0.3, 2.0, 0.5), Vector3(0.0, 1.5, -1.6), "accent")
	_box(k.spine, "OxideBelt", Vector3(4.3, 0.6, 2.7), Vector3(0.0, 0.75, 0.0), "accent")
	_box(k.spine, "Deck", Vector3(3.6, 0.25, 2.2), Vector3(0.0, 2.85, 0.0), "secondary")
	_cyl(k.spine, "Reactor", 0.55, 0.3, Vector3(0.0, 1.85, -1.55), "glow", Vector3(90.0, 0.0, 0.0))
	_cyl(k.spine, "ReactorRing", 0.75, 0.2, Vector3(0.0, 1.85, -1.5), "joint", Vector3(90.0, 0.0, 0.0))
	_box(k.neck, "Bridge", Vector3(1.2, 0.5, 0.8), Vector3(0.0, 0.85, 0.2), "secondary")
	_box(k.neck, "Mast", Vector3(0.12, 1.2, 0.12), Vector3(0.0, 1.5, 0.4), "dark")
	for s: String in ["L", "R"]:
		var side: float = -1.0 if s == "L" else 1.0
		var sh: Node3D = k["shoulder_" + s]
		_box(sh, "ShoulderHull", Vector3(1.8, 1.4, 2.0), Vector3(0.4 * side, 0.35, 0.0), "primary")
		_box(sh, "ShoulderOxide", Vector3(1.82, 0.4, 2.02), Vector3(0.4 * side, -0.15, 0.0), "accent")
		_cyl(sh, "Turret", 0.55, 0.45, Vector3(0.4 * side, 1.25, 0.0), "secondary")
		for b: int in 2:
			_cyl(sh, "TurretBarrel_%d" % b, 0.1, 1.6, Vector3(0.4 * side + (b - 0.5) * 0.3, 1.3, -0.9), "dark", Vector3(90.0, 0.0, 0.0))
		_box(k["knee_" + s], "KneeHull", Vector3(1.5, 1.0, 0.5), Vector3(0.0, 0.0, -0.95), "primary")
		_box(k["ankle_" + s], "AnchorToe", Vector3(1.6, 0.4, 0.8), Vector3(0.0, -0.3, -1.4), "accent")
		_box(k["elbow_" + s], "ForearmCannonHull", Vector3(1.6, 1.0, 0.4), Vector3(0.0, -0.8, -0.85), "secondary")
		_cyl(k.pack, "Funnel_" + s, 0.4, 2.2, Vector3(0.9 * side, 1.4, 0.2), "dark")
		_cyl(k.pack, "FunnelBand_" + s, 0.42, 0.25, Vector3(0.9 * side, 2.1, 0.2), "accent")
		_cyl(k.pack, "Thruster_" + s, 0.42, 0.8, Vector3(0.75 * side, -0.7, 0.7), "joint", Vector3(90.0, 0.0, 0.0))
		_marker(k.pack, "ThrusterFX_" + s, Vector3(0.75 * side, -0.7, 1.15))
	_weapons(k, 1.3)

# =====================================================================
# IGNIS-01 «Brasa»: luchador de artes marciales (diseño original). Cintura
# estrecha y pecho ancho, guanteletes grandes con nudilleras, cresta en V con
# cuerno central, aletas ígneas en hombros y pantorrillas, y un halo de 5 álabes
# de energía en la mochila (todo con los materiales "glow" del chasis).
# =====================================================================
func _build_ignis(rig: Node3D) -> void:
	var k: Dictionary = _skeleton(rig, {
		"hip_y": 3.9, "pelvis": Vector3(2.0, 0.8, 1.4), "hip_x": 0.85,
		"thigh": Vector3(0.95, 1.75, 1.05), "thigh_len": 1.75, "shin": Vector3(1.1, 1.65, 1.3), "shin_len": 1.65,
		"foot": Vector3(1.1, 0.35, 1.95), "spine_y": 4.25, "waist": Vector3(1.3, 0.8, 1.0),
		"chest": Vector3(3.1, 1.45, 1.8), "chest_y": 1.5, "neck_y": 2.45, "head": Vector3(0.85, 0.72, 0.95),
		"pack": Vector3(1.6, 1.4, 0.8), "shoulder_x": 2.05, "shoulder_y": 1.8,
		"upper": Vector3(0.72, 1.4, 0.78), "upper_len": 1.55, "forearm": Vector3(1.15, 1.35, 1.2), "forearm_len": 1.35,
		"hand_scale": 1.25})
	# Pecho de luchador: placa central blanca y núcleo ígneo
	_box(k.spine, "ChestCore", Vector3(1.6, 0.9, 0.22), Vector3(0.0, 1.6, -0.98), "secondary")
	_cyl(k.spine, "PyreCore", 0.36, 0.22, Vector3(0.0, 1.62, -1.1), "glow", Vector3(90.0, 0.0, 0.0))
	_box(k.spine, "Belt", Vector3(1.5, 0.35, 1.15), Vector3(0.0, 0.25, 0.0), "accent")
	# Cabeza: cresta en V dorada + cuerno central + careta
	_box(k.neck, "Horn", Vector3(0.12, 0.5, 0.16), Vector3(0.0, 0.95, -0.45), "accent", Vector3(-12.0, 0.0, 0.0))
	_box(k.neck, "Crest_L", Vector3(0.09, 0.85, 0.14), Vector3(-0.3, 0.98, -0.42), "accent", Vector3(0.0, 0.0, 42.0))
	_box(k.neck, "Crest_R", Vector3(0.09, 0.85, 0.14), Vector3(0.3, 0.98, -0.42), "accent", Vector3(0.0, 0.0, -42.0))
	_part(k.neck, "CrestBase", Vector3(0.46, 0.26, 0.34), Vector3(0.0, 0.74, -0.38), "accent", Vector3(-12.0, 0.0, 0.0), {"top": Vector2(0.6, 0.6)})
	_box(k.neck, "Mask", Vector3(0.5, 0.2, 0.12), Vector3(0.0, 0.18, -0.5), "dark")
	for s: String in ["L", "R"]:
		var side: float = -1.0 if s == "L" else 1.0
		var sh: Node3D = k["shoulder_" + s]
		_box(sh, "ShoulderGuard", Vector3(1.15, 0.9, 1.35), Vector3(0.3 * side, 0.25, 0.0), "primary")
		_box(sh, "ShoulderTrim", Vector3(1.17, 0.2, 1.37), Vector3(0.3 * side, -0.1, 0.0), "accent")
		_box(sh, "FlameFin", Vector3(0.12, 1.1, 0.7), Vector3(0.75 * side, 0.85, 0.15), "glow", Vector3(0.0, 0.0, -28.0 * side))
		var el: Node3D = k["elbow_" + s]
		_box(el, "Gauntlet", Vector3(1.3, 1.0, 1.35), Vector3(0.0, -0.65, 0.0), "primary")
		_box(el, "Knuckles", Vector3(1.25, 0.35, 0.5), Vector3(0.0, -1.3, -0.55), "accent")
		_box(el, "GauntletVent", Vector3(0.14, 0.7, 0.9), Vector3(0.68 * side, -0.6, 0.1), "glow")
		_box(k["knee_" + s], "KneeSpike", Vector3(0.7, 0.75, 0.6), Vector3(0.0, 0.1, -0.65), "accent", Vector3(-20.0, 0.0, 0.0))
		_box(k["knee_" + s], "ShinGuard", Vector3(1.0, 1.2, 0.35), Vector3(0.0, -0.7, -0.62), "secondary")
		_box(k["knee_" + s], "CalfFin", Vector3(0.12, 0.9, 0.6), Vector3(0.55 * side, -0.4, 0.55), "glow", Vector3(20.0, 0.0, 0.0))
		_cyl(k["knee_" + s], "HeelThruster", 0.26, 0.5, Vector3(0.0, -1.2, 0.7), "joint", Vector3(90.0, 0.0, 0.0))
		_box(k["ankle_" + s], "Toe", Vector3(1.0, 0.25, 0.55), Vector3(0.0, -0.22, -1.3), "accent")
		_cyl(k.pack, "Thruster_" + s, 0.3, 0.6, Vector3(0.45 * side, -0.4, 0.55), "joint", Vector3(90.0, 0.0, 0.0))
		_marker(k.pack, "ThrusterFX_" + s, Vector3(0.45 * side, -0.4, 0.9))
	# Halo de 5 álabes de energía (aura de llama) en abanico detrás de la mochila
	_ringed(k.pack, "VaneHub", 0.62, 0.34, 1, Vector3(0.0, 0.6, 0.5), Vector3(90.0, 0.0, 0.0))
	for i: int in 5:
		var a: float = deg_to_rad(-70.0 + i * 35.0)
		_box(k.pack, "Vane_%d" % i, Vector3(0.16, 1.5, 0.3), Vector3(sin(a) * 1.2, 0.55 + cos(a) * 0.9, 0.55), "glow", Vector3(0.0, 0.0, -rad_to_deg(a)))
	_weapons(k, 0.75)

# =====================================================================
# FIRELORD (id kage_pyro): ninja mecánico (diseño original). Silueta estrecha y
# alta, hombreras en punta, casco con cuernos laterales y careta, bufanda en dos
# tiras hacia atrás, katana envainada a la espalda, shuriken en el antebrazo
# izquierdo y rejillas térmicas ámbar en pecho, hombros y pantorrillas.
# =====================================================================
func _build_kage(rig: Node3D) -> void:
	var k: Dictionary = _skeleton(rig, {
		"hip_y": 3.9, "pelvis": Vector3(1.8, 0.7, 1.25), "hip_x": 0.80,
		"thigh": Vector3(0.78, 1.8, 0.9), "thigh_len": 1.8, "shin": Vector3(0.9, 1.75, 1.05), "shin_len": 1.75,
		"foot": Vector3(0.85, 0.3, 1.8), "spine_y": 4.25, "waist": Vector3(1.05, 0.8, 0.85),
		"chest": Vector3(2.4, 1.3, 1.5), "chest_y": 1.45, "neck_y": 2.35, "head": Vector3(0.78, 0.74, 0.88),
		"pack": Vector3(1.2, 1.3, 0.6), "shoulder_x": 1.95, "shoulder_y": 1.78,
		"upper": Vector3(0.58, 1.4, 0.64), "upper_len": 1.6, "forearm": Vector3(0.74, 1.4, 0.82), "forearm_len": 1.4,
		"hand_scale": 0.8})
	# Pecho en V con rejillas térmicas y emblema
	_box(k.spine, "ChestV_L", Vector3(1.0, 0.5, 0.16), Vector3(-0.45, 1.45, -0.8), "accent", Vector3(0.0, 0.0, -24.0))
	_box(k.spine, "ChestV_R", Vector3(1.0, 0.5, 0.16), Vector3(0.45, 1.45, -0.8), "accent", Vector3(0.0, 0.0, 24.0))
	_box(k.spine, "HeatGrille_L", Vector3(0.5, 0.22, 0.1), Vector3(-0.55, 1.05, -0.82), "glow")
	_box(k.spine, "HeatGrille_R", Vector3(0.5, 0.22, 0.1), Vector3(0.55, 1.05, -0.82), "glow")
	_box(k.spine, "Sash", Vector3(1.25, 0.28, 1.0), Vector3(0.0, 0.3, 0.0), "accent")
	# Cabeza: careta, visor estrecho, cuernos laterales y cresta
	_box(k.neck, "Mask", Vector3(0.62, 0.36, 0.14), Vector3(0.0, 0.24, -0.47), "accent")
	_box(k.neck, "Horn_L", Vector3(0.08, 0.9, 0.12), Vector3(-0.42, 0.95, -0.15), "dark", Vector3(-10.0, 0.0, 28.0))
	_box(k.neck, "Horn_R", Vector3(0.08, 0.9, 0.12), Vector3(0.42, 0.95, -0.15), "dark", Vector3(-10.0, 0.0, -28.0))
	_box(k.neck, "Crest", Vector3(0.1, 0.5, 0.8), Vector3(0.0, 0.9, 0.1), "secondary", Vector3(-25.0, 0.0, 0.0))
	# Bufanda: dos tiras largas que caen hacia atrás desde el cuello
	_box(k.spine, "ScarfWrap", Vector3(1.1, 0.35, 1.0), Vector3(0.0, 2.2, 0.0), "dark")
	_box(k.spine, "Scarf_A", Vector3(0.38, 0.08, 2.6), Vector3(-0.35, 1.75, 1.6), "accent", Vector3(22.0, -10.0, 0.0))
	_box(k.spine, "Scarf_B", Vector3(0.32, 0.08, 2.1), Vector3(0.3, 1.6, 1.35), "accent", Vector3(34.0, 12.0, 0.0))
	_box(k.spine, "ScarfTip", Vector3(0.36, 0.09, 0.45), Vector3(-0.58, 1.27, 2.78), "glow", Vector3(22.0, -10.0, 0.0))
	# Katana envainada en diagonal a la espalda
	_box(k.pack, "Saya", Vector3(0.22, 4.4, 0.3), Vector3(0.1, 0.4, 0.45), "dark", Vector3(0.0, 0.0, 34.0))
	_box(k.pack, "Tsuka", Vector3(0.18, 0.9, 0.2), Vector3(-1.15, 2.2, 0.45), "accent", Vector3(0.0, 0.0, 34.0))
	for s: String in ["L", "R"]:
		var side: float = -1.0 if s == "L" else 1.0
		var sh: Node3D = k["shoulder_" + s]
		# Hombreras en punta (dos placas superpuestas) con borde rojo y escape ámbar
		_box(sh, "Pauldron", Vector3(1.05, 0.3, 1.25), Vector3(0.32 * side, 0.42, 0.0), "primary", Vector3(0.0, 0.0, -26.0 * side))
		_part(sh, "PauldronTip", Vector3(0.62, 0.2, 0.8), Vector3(0.92 * side, 0.26, 0.0), "accent", Vector3(0.0, 0.0, 24.0 * side), {"top": Vector2(0.8, 0.5)})
		_box(sh, "ShoulderVent", Vector3(0.12, 0.35, 0.6), Vector3(0.62 * side, 0.15, 0.25), "glow")
		_box(k["elbow_" + s], "Bracer", Vector3(0.85, 0.9, 0.95), Vector3(0.0, -0.75, 0.0), "secondary")
		_box(k["knee_" + s], "KneeBlade", Vector3(0.5, 0.95, 0.4), Vector3(0.0, 0.25, -0.55), "accent", Vector3(-25.0, 0.0, 0.0))
		_box(k["knee_" + s], "CalfVent", Vector3(0.12, 0.8, 0.5), Vector3(0.48 * side, -0.85, 0.25), "glow")
		_box(k["ankle_" + s], "Tabi", Vector3(0.75, 0.22, 0.5), Vector3(0.0, -0.2, -1.15), "accent")
		_cyl(k.pack, "Thruster_" + s, 0.24, 0.55, Vector3(0.36 * side, -0.45, 0.4), "joint", Vector3(90.0, 0.0, 0.0))
		_marker(k.pack, "ThrusterFX_" + s, Vector3(0.36 * side, -0.45, 0.75))
	# Shuriken de reserva en el antebrazo izquierdo (cuatro hojas finas)
	for i: int in 2:
		_box(k.elbow_L, "Shuriken_%d" % i, Vector3(1.0, 0.07, 0.22), Vector3(-0.55, -0.7, 0.0), "accent", Vector3(0.0, 45.0 + 90.0 * i, 90.0))
	_weapons(k, 0.6)

# =====================================================================
# M-9 VALKYR: chasis militar pesado-táctico (diseño original). Blindaje
# angular verde oliva y gris mate con placas reactivas en X y bandas de aviso,
# ruedas todoterreno en pantorrillas y cintura (forma jeep), rotor plegado y
# turbina en la espalda (forma helicóptero), artillería articulada en el hombro
# derecho, caja de misiles en el izquierdo, miniguns con cinta en ambos brazos
# y escapes térmicos (Berserker) en torso y hombros, apagados en reposo.
# =====================================================================
func _build_m9(rig: Node3D) -> void:
	var k: Dictionary = _skeleton(rig, {
		"hip_y": 3.8, "pelvis": Vector3(2.6, 1.0, 1.7), "hip_x": 1.05,
		"thigh": Vector3(1.15, 1.6, 1.25), "thigh_len": 1.6, "shin": Vector3(1.35, 1.65, 1.5), "shin_len": 1.65,
		"foot": Vector3(1.45, 0.42, 2.3), "spine_y": 4.2, "waist": Vector3(1.9, 0.8, 1.3),
		"chest": Vector3(3.3, 1.5, 2.0), "chest_y": 1.5, "neck_y": 2.5, "head": Vector3(0.95, 0.8, 1.05),
		"pack": Vector3(2.2, 1.8, 1.0), "shoulder_x": 2.4, "shoulder_y": 1.8,
		"upper": Vector3(0.85, 1.4, 0.9), "upper_len": 1.55, "forearm": Vector3(1.1, 1.35, 1.15), "forearm_len": 1.35})
	# Pecho angular: placas reactivas en X y bandas de aviso
	for cs: float in [-1.0, 1.0]:
		_box(k.spine, "ReactivePlate", Vector3(1.1, 0.75, 0.18), Vector3(0.75 * cs, 1.45, -1.05), "secondary")
	_box(k.spine, "Hazard", Vector3(0.5, 0.5, 0.1), Vector3(0.9, 0.95, -1.06), "accent", Vector3(0.0, 0.0, 45.0))
	_box(k.spine, "Collar", Vector3(2.4, 0.4, 1.6), Vector3(0.0, 2.3, 0.05), "dark")
	_box(k.pelvis, "Codpiece", Vector3(0.9, 0.8, 0.5), Vector3(0.0, -0.25, -0.9), "secondary")
	# Cabeza: casco con visera, antenas y sensor
	_box(k.neck, "HelmetBrim", Vector3(1.1, 0.14, 1.2), Vector3(0.0, 0.85, -0.1), "primary")
	_box(k.neck, "Antenna_L", Vector3(0.06, 0.9, 0.06), Vector3(-0.4, 1.2, 0.2), "dark")
	_box(k.neck, "Sensor", Vector3(0.22, 0.22, 0.1), Vector3(0.0, 0.95, -0.5), "glow")
	# Escapes térmicos del Berserker (ocultos en reposo; los muestra el MeleeSystem)
	var vents: Array = [[k.spine, Vector3(-0.7, 2.0, -0.6)], [k.spine, Vector3(0.7, 2.0, -0.6)],
		[k.spine, Vector3(-1.2, 0.8, -0.95)], [k.spine, Vector3(1.2, 0.8, -0.95)]]
	for i: int in vents.size():
		var vb := _box(vents[i][0], "BerserkVent_%d" % i, Vector3(0.45, 0.22, 0.12), vents[i][1], "glow")
		vb.visible = false
		_marker(vents[i][0], "VentFX_%d" % i, (vents[i][1] as Vector3) + Vector3(0.0, 0.0, -0.2))
	for s: String in ["L", "R"]:
		var side: float = -1.0 if s == "L" else 1.0
		var sh: Node3D = k["shoulder_" + s]
		_box(sh, "ShoulderArmor", Vector3(1.4, 1.1, 1.6), Vector3(0.35 * side, 0.25, 0.0), "primary")
		var vb2 := _box(sh, "BerserkVent_S" + s, Vector3(0.14, 0.4, 0.7), Vector3(1.08 * side, 0.3, 0.2), "glow")
		vb2.visible = false
		_marker(sh, "VentFX_S" + s, Vector3(1.2 * side, 0.3, 0.2))
		# Marca de unidad en las hombreras (Label3D: una llamada de dibujo, sin textura)
		var tag := Label3D.new()
		tag.name = "UnitMark_" + s
		tag.text = "M-9\nVALKYR"
		tag.font_size = 40
		tag.pixel_size = 0.006
		tag.modulate = Color(0.9, 0.9, 0.82)
		tag.outline_size = 0
		tag.shaded = false
		tag.position = Vector3(1.06 * side, 0.3, -0.25)
		tag.rotation_degrees = Vector3(0.0, 90.0 * side, 0.0)
		sh.add_child(tag)
		# Ruedas todoterreno: pantorrillas y cintura (se ven en robot y en jeep)
		_cyl(k["knee_" + s], "LegWheel", 0.62, 0.5, Vector3(0.82 * side, -0.9, 0.35), "tire", Vector3(0.0, 0.0, 90.0))
		_cyl(k.pelvis, "HipWheel_" + s, 0.55, 0.45, Vector3(1.55 * side, -0.1, 0.2), "tire", Vector3(0.0, 0.0, 90.0))
		_box(k["knee_" + s], "Shock", Vector3(0.18, 1.0, 0.18), Vector3(0.6 * side, -0.4, 0.55), "joint")
		_box(k["hip_" + s], "ThighPlate", Vector3(1.2, 0.9, 0.3), Vector3(0.0, -0.7, -0.68), "secondary")
	# Espalda: turbina, rotor plegado (alas) y rotor de cola
	_cyl(k.pack, "Turbine", 0.55, 1.4, Vector3(0.0, 0.5, 0.75), "joint", Vector3(90.0, 0.0, 0.0))
	_cyl(k.pack, "RotorMast", 0.16, 1.1, Vector3(0.0, 1.4, 0.3), "dark")
	var folded := _pivot(k.pack, "RotorFolded", Vector3(0.0, 1.9, 0.3))
	for i: int in 2:
		var ang: float = -20.0 + i * 40.0
		_box(folded, "FoldedBlade_%d" % i, Vector3(0.32, 0.08, 5.2), Vector3(0.35 + i * 0.25, -1.6 - i * 0.1, 1.4), "dark", Vector3(62.0 + i * 4.0, ang, 0.0))
	_box(k.pack, "TailStub", Vector3(0.4, 0.4, 0.8), Vector3(0.0, 0.3, 1.6), "dark")
	for s2: String in ["L", "R"]:
		var sd: float = -1.0 if s2 == "L" else 1.0
		_cyl(k.pack, "Thruster_" + s2, 0.32, 0.6, Vector3(0.75 * sd, -0.6, 0.6), "joint", Vector3(90.0, 0.0, 0.0))
		_marker(k.pack, "ThrusterFX_" + s2, Vector3(0.75 * sd, -0.6, 0.95))
	# Hombro izquierdo: caja de misiles con 8 bocas
	var pod := _pivot(k.shoulder_L, "MissilePod", Vector3(-0.35, 1.35, 0.1))
	_box(pod, "PodBox", Vector3(1.3, 1.1, 1.5), Vector3.ZERO, "primary")
	_box(pod, "TubeFace", Vector3(1.0, 0.8, 0.1), Vector3(0.0, 0.0, -0.78), "dark")
	_marker(pod, "SalvoOrigin", Vector3(0.0, 0.3, -0.2))
	# Hombro derecho: artillería articulada con amortiguadores (la patada mueve este soporte)
	# El yugo apunta (MechaPose); el soporte que cuelga de él hace el retroceso (WeaponSystem).
	var yoke := _pivot(k.spine, "ArtilleryYoke", Vector3(1.45, 2.65, 0.25))
	var art := _pivot(yoke, "ArtilleryMount", Vector3.ZERO)
	_box(art, "ArtilleryCradle", Vector3(0.9, 0.7, 1.4), Vector3.ZERO, "dark")
	_cyl(art, "Cannon", 0.28, 4.6, Vector3(0.0, 0.1, -2.6), "dark", Vector3(90.0, 0.0, 0.0))
	_cyl(art, "MuzzleBrake", 0.38, 0.5, Vector3(0.0, 0.1, -4.9), "joint", Vector3(90.0, 0.0, 0.0))
	_marker(art, "Muzzle_Secondary", Vector3(0.0, 0.1, -5.2))
	# Miniguns en ambos antebrazos con cinta de munición (Muzzle_Primary / Muzzle_PrimaryB)
	for s3: String in ["R", "L"]:
		var sd3: float = 1.0 if s3 == "R" else -1.0
		var mount: Node3D = k["mount_" + s3]
		_box(mount, "Rifle", Vector3(0.7, 0.5, 0.7), Vector3(0.0, -0.35, -0.1), "dark")
		var spin := _pivot(mount, "MinigunBarrels_" + s3, Vector3(0.0, -1.2, -0.1))
		for b: int in 3:
			var a: float = TAU * b / 3.0
			_cyl(spin, "Barrel_%d" % b, 0.06, 1.8, Vector3(cos(a) * 0.17, 0.0, sin(a) * 0.17), "joint")
		_cyl(spin, "BarrelRing", 0.26, 0.12, Vector3(0.0, -0.75, 0.0), "dark")
		_box(mount, "AmmoBelt", Vector3(0.18, 0.9, 0.5), Vector3(0.22 * sd3, -0.2, 0.3), "accent", Vector3(20.0, 0.0, 0.0))
		_marker(mount, "Muzzle_Primary" if s3 == "R" else "Muzzle_PrimaryB", Vector3(0.0, -2.2, -0.1))

## Kage-Pyro · Jet ígneo (diseño original inspirado en los reactores de
## reconocimiento supersónicos): fuselaje largo y plano con «chines» que se
## funden en un ala delta, morro afilado, dos góndolas de motor a media ala con
## conos de admisión y escapes ámbar, derivas gemelas inclinadas hacia dentro,
## negro mate con filetes rojos. Dos cintas de bufanda (pivotes "ScarfWing_*")
## ondean detrás de las derivas. Sin luces.
func _build_glider(jet: Node3D) -> void:
	var f := _pivot(jet, "Airframe", Vector3(0.0, 3.0, 0.0))
	# Fuselaje, morro y cabina
	_box(f, "Fuselage", Vector3(1.3, 0.6, 9.6), Vector3(0.0, 0.0, -0.6), "dark")
	_box(f, "Nose", Vector3(0.85, 0.42, 4.2), Vector3(0.0, -0.04, -7.4), "dark", Vector3(3.0, 0.0, 0.0))
	_box(f, "NoseTip", Vector3(0.36, 0.26, 2.0), Vector3(0.0, -0.12, -10.2), "accent", Vector3(4.0, 45.0, 0.0))
	_box(f, "Canopy", Vector3(0.6, 0.32, 1.6), Vector3(0.0, 0.42, -5.4), "glass", Vector3(-6.0, 0.0, 0.0))
	_box(f, "SpineLine", Vector3(0.12, 0.62, 7.5), Vector3(0.0, 0.03, -2.0), "accent")
	for side: int in [-1, 1]:
		var s: String = "L" if side < 0 else "R"
		# «Chines»: aletas finas a lo largo del morro que se abren hacia el ala
		_box(f, "Chine_" + s, Vector3(1.0, 0.07, 6.6), Vector3(0.9 * side, -0.05, -4.6), "dark", Vector3(0.0, -5.0 * side, 0.0))
		_box(f, "ChineEdge_" + s, Vector3(0.1, 0.09, 6.4), Vector3(1.38 * side, -0.05, -4.4), "accent", Vector3(0.0, -5.0 * side, 0.0))
		# Ala delta: tramo interior ancho + tramo exterior barrido
		_box(f, "WingInner_" + s, Vector3(3.6, 0.12, 5.4), Vector3(2.3 * side, -0.08, 2.0), "dark")
		_box(f, "WingOuter_" + s, Vector3(2.6, 0.1, 3.0), Vector3(4.9 * side, -0.1, 3.0), "dark", Vector3(0.0, -24.0 * side, 0.0))
		_box(f, "WingEdge_" + s, Vector3(3.8, 0.12, 0.12), Vector3(4.2 * side, -0.08, 0.3), "accent", Vector3(0.0, -36.0 * side, 0.0))
		# Góndola de motor con cono de admisión y escape incandescente
		_cyl(f, "Nacelle_" + s, 0.72, 7.4, Vector3(2.6 * side, 0.0, 1.4), "joint", Vector3(90.0, 0.0, 0.0))
		# Cono de admisión escalonado (base oscura y punta roja)
		_cyl(f, "Spike_" + s, 0.42, 0.9, Vector3(2.6 * side, 0.0, -2.6), "dark", Vector3(90.0, 0.0, 0.0))
		_cyl(f, "SpikeTip_" + s, 0.18, 1.0, Vector3(2.6 * side, 0.0, -3.5), "accent", Vector3(90.0, 0.0, 0.0))
		_cyl(f, "Exhaust_" + s, 0.58, 0.25, Vector3(2.6 * side, 0.0, 5.15), "glow", Vector3(90.0, 0.0, 0.0))
		_marker(f, "JetThrusterFX_" + s, Vector3(2.6 * side, 0.0, 5.4))
		# Derivas gemelas inclinadas hacia dentro sobre las góndolas
		_box(f, "Tail_" + s, Vector3(0.12, 2.1, 1.9), Vector3(2.45 * side, 1.25, 3.9), "dark", Vector3(-18.0, 0.0, 15.0 * side))
		# Cinta de bufanda que ondea tras la deriva
		var w := _pivot(f, "ScarfWing_" + s, Vector3(2.2 * side, 2.1, 4.6))
		_box(w, "ScarfWingA", Vector3(0.32, 0.05, 3.4), Vector3(0.0, 0.0, 1.7), "accent")
		_box(w, "ScarfWingTip", Vector3(0.34, 0.06, 0.5), Vector3(0.0, 0.0, 3.5), "glow")
		# Lanzadores de kunai bajo el fuselaje
		var mount := _marker(f, "JetWeaponMount_" + s, Vector3(1.0 * side, -0.45, -2.2))
		_box(mount, "JetGun", Vector3(0.2, 0.2, 1.4), Vector3(0.0, 0.0, -0.4), "dark")
		_marker(mount, "JetMuzzle_" + s, Vector3(0.0, 0.0, -1.2))

## M-9 · Helicóptero de asalto: fuselaje angular verde oliva, cabina, alas
## cortas con miniguns (HeliMuzzle_L/R), caja de misiles en el ala izquierda
## (HeliSalvoOrigin), artillería en el ala derecha (HeliMuzzle_Cannon), rotor
## principal de 4 palas (HeliRotor), cola con rotor (TailRotor) y patines con ruedas.
func _build_heli(heli: Node3D) -> void:
	var b := _pivot(heli, "HeliBody", Vector3(0.0, 3.4, 0.0))
	_box(b, "Fuselage", Vector3(2.8, 2.3, 5.6), Vector3(0.0, 0.0, 0.2), "primary")
	_box(b, "Cockpit", Vector3(2.2, 1.5, 2.4), Vector3(0.0, 0.25, -3.4), "glass", Vector3(14.0, 0.0, 0.0))
	_box(b, "Nose", Vector3(1.8, 1.2, 1.4), Vector3(0.0, -0.4, -4.6), "primary", Vector3(18.0, 0.0, 0.0))
	_box(b, "Sensor", Vector3(0.5, 0.5, 0.5), Vector3(0.0, -1.0, -4.9), "glow")
	_box(b, "EngineHump", Vector3(2.0, 0.9, 3.4), Vector3(0.0, 1.5, 0.6), "secondary")
	_box(b, "Hazard", Vector3(2.85, 0.3, 0.5), Vector3(0.0, 0.6, -1.6), "accent")
	for sd: float in [-1.0, 1.0]:
		_cyl(b, "Intake", 0.45, 0.9, Vector3(1.05 * sd, 1.5, -0.6), "dark", Vector3(90.0, 0.0, 0.0))
		_box(b, "Plate", Vector3(0.15, 1.4, 2.4), Vector3(1.45 * sd, 0.0, 0.4), "secondary")
	# Alas cortas con armas
	_box(b, "StubWings", Vector3(7.2, 0.25, 1.6), Vector3(0.0, -0.4, 0.6), "primary")
	for sd2: float in [-1.0, 1.0]:
		var sn: String = "L" if sd2 < 0.0 else "R"
		var gm := _pivot(b, "HeliGun_" + sn, Vector3(3.2 * sd2, -0.95, 0.3))
		for i: int in 4:
			var a: float = TAU * i / 4.0
			_cyl(gm, "HeliBarrel_%d" % i, 0.07, 2.0, Vector3(cos(a) * 0.14, sin(a) * 0.14, -1.0), "joint", Vector3(90.0, 0.0, 0.0))
		_box(gm, "HeliGunBody", Vector3(0.5, 0.5, 0.9), Vector3(0.0, 0.0, 0.2), "dark")
		_marker(gm, "HeliMuzzle_" + sn, Vector3(0.0, 0.0, -2.1))
	var pod := _pivot(b, "HeliPod", Vector3(-2.2, -0.2, 0.5))
	_box(pod, "HeliPodBox", Vector3(1.0, 0.9, 1.5), Vector3.ZERO, "primary")
	for r: int in 2:
		for c: int in 2:
			_cyl(pod, "HeliTube_%d%d" % [r, c], 0.17, 0.1, Vector3(-0.22 + c * 0.44, 0.2 - r * 0.4, -0.78), "dark", Vector3(90.0, 0.0, 0.0))
	_marker(pod, "HeliSalvoOrigin", Vector3(0.0, 0.3, -0.4))
	var art := _pivot(b, "HeliArtillery", Vector3(2.2, -0.15, 0.4))
	_box(art, "HeliArtCradle", Vector3(0.8, 0.7, 1.2), Vector3.ZERO, "dark")
	_cyl(art, "HeliCannon", 0.24, 3.6, Vector3(0.0, 0.0, -2.2), "dark", Vector3(90.0, 0.0, 0.0))
	_marker(art, "HeliMuzzle_Cannon", Vector3(0.0, 0.0, -4.1))
	# Cola y rotor de cola
	_box(b, "TailBoom", Vector3(0.9, 0.9, 6.2), Vector3(0.0, 0.7, 5.8), "primary")
	_box(b, "TailFin", Vector3(0.18, 2.2, 1.4), Vector3(0.0, 1.8, 8.6), "primary", Vector3(-15.0, 0.0, 0.0))
	_box(b, "TailStab", Vector3(2.6, 0.15, 0.9), Vector3(0.0, 0.9, 8.2), "secondary")
	var tail := _pivot(b, "TailRotor", Vector3(0.35, 1.9, 8.8))
	for i: int in 2:
		_box(tail, "TailBlade_%d" % i, Vector3(0.08, 2.2, 0.28), Vector3.ZERO, "dark", Vector3(90.0 * i, 0.0, 0.0))
	var mark := Label3D.new()
	mark.name = "HeliMark"
	mark.text = "M-9"
	mark.font_size = 64
	mark.pixel_size = 0.008
	mark.shaded = false
	mark.modulate = Color(0.9, 0.9, 0.82)
	mark.position = Vector3(-0.12, 1.8, 8.6)
	mark.rotation_degrees = Vector3(0.0, -90.0, 0.0)
	b.add_child(mark)
	# Rotor principal
	_cyl(b, "Mast", 0.22, 1.0, Vector3(0.0, 2.3, 0.4), "dark")
	var rotor := _pivot(b, "HeliRotor", Vector3(0.0, 2.85, 0.4))
	_cyl(rotor, "RotorHub", 0.45, 0.35, Vector3.ZERO, "dark")
	for i: int in 4:
		var bl := _box(rotor, "RotorBlade_%d" % i, Vector3(0.55, 0.08, 5.6), Vector3.ZERO, "dark")
		bl.position = Vector3(sin(TAU * i / 4.0), 0.0, cos(TAU * i / 4.0)) * 3.0
		bl.rotation = Vector3(0.0, TAU * i / 4.0, 0.0)
	# Patines con ruedas
	for sd3: float in [-1.0, 1.0]:
		_box(b, "Skid", Vector3(0.22, 0.22, 5.2), Vector3(1.3 * sd3, -2.25, 0.0), "dark")
		_box(b, "SkidStrutF", Vector3(0.16, 1.1, 0.16), Vector3(1.2 * sd3, -1.7, -1.4), "joint")
		_box(b, "SkidStrutB", Vector3(0.16, 1.1, 0.16), Vector3(1.2 * sd3, -1.7, 1.4), "joint")
		_cyl(b, "SkidWheel", 0.42, 0.3, Vector3(1.55 * sd3, -2.25, 1.9), "tire", Vector3(0.0, 0.0, 90.0))

## M-9 · Jeep de guerra: chasis bajo con 4 ruedas todoterreno de suspensión
## reforzada, capó angular, barra antivuelco con miniguns gemelas y rotor plegado.
func _build_jeep(jet: Node3D) -> void:
	var f := _pivot(jet, "Airframe", Vector3(0.0, 1.35, 0.0))
	for z: float in [-2.9, 2.6]:
		for side: int in [-1, 1]:
			var sn: String = ("F" if z < 0.0 else "B") + ("L" if side < 0 else "R")
			_wheel(f, sn, Vector3(2.15 * side, 0.0, z), 1.25, 0.95)
			_box(f, "Fender_" + sn, Vector3(1.1, 0.25, 2.6), Vector3(2.15 * side, 1.35, z), "dark")
			_box(f, "Spring_" + sn, Vector3(0.22, 1.0, 0.22), Vector3(1.6 * side, 0.6, z), "accent")
	_box(f, "Chassis", Vector3(3.6, 0.8, 8.4), Vector3(0.0, 0.8, -0.1), "dark")
	_box(f, "Hood", Vector3(3.4, 0.9, 3.0), Vector3(0.0, 1.55, -2.7), "primary", Vector3(-8.0, 0.0, 0.0))
	_box(f, "Grille", Vector3(2.6, 0.7, 0.15), Vector3(0.0, 1.3, -4.25), "joint")
	_box(f, "Bumper", Vector3(3.9, 0.45, 0.45), Vector3(0.0, 0.85, -4.45), "accent")
	_box(f, "Windshield", Vector3(3.0, 0.9, 0.1), Vector3(0.0, 2.35, -1.2), "glass", Vector3(-20.0, 0.0, 0.0))
	_box(f, "Tub", Vector3(3.5, 1.1, 4.4), Vector3(0.0, 1.7, 1.3), "secondary")
	_box(f, "HazardBand", Vector3(3.55, 0.25, 0.4), Vector3(0.0, 2.0, -0.7), "accent")
	for side: int in [-1, 1]:
		var sn2: String = "L" if side < 0 else "R"
		_box(f, "RollBar_" + sn2, Vector3(0.2, 1.8, 0.2), Vector3(1.5 * side, 3.1, 0.6), "dark")
		_box(f, "Headlight_" + sn2, Vector3(0.5, 0.3, 0.1), Vector3(1.1 * side, 1.75, -4.2), "glow")
		_box(f, "Exhaust_" + sn2, Vector3(0.45, 0.45, 0.5), Vector3(1.3 * side, 0.85, 4.3), "dark")
		_marker(f, "JetThrusterFX_" + sn2, Vector3(1.3 * side, 0.85, 4.65))
	_box(f, "RollBarTop", Vector3(3.2, 0.2, 0.2), Vector3(0.0, 4.0, 0.6), "dark")
	_box(f, "FoldedRotor", Vector3(0.35, 0.1, 6.0), Vector3(0.0, 2.35, 2.0), "dark")
	var turret := _pivot(f, "Turret", Vector3(0.0, 4.15, 0.6))
	_box(turret, "TurretBody", Vector3(1.4, 0.55, 1.2), Vector3(0.0, 0.25, 0.0), "dark")
	for side: int in [-1, 1]:
		var sn3: String = "L" if side < 0 else "R"
		var gm := _marker(turret, "JetWeaponMount_" + sn3, Vector3(0.45 * side, 0.3, -0.6))
		_cyl(gm, "JetGun", 0.16, 1.9, Vector3(0.0, 0.0, -0.9), "joint", Vector3(90.0, 0.0, 0.0))
		_marker(gm, "JetMuzzle_" + sn3, Vector3(0.0, 0.0, -1.9))

## IGNIS-01 · Meteoro de impulso: el mecha se pliega en un proyectil blindado con
## puño-ariete al frente y alas de llama detrás. Vuela (FlightMode).
func _build_meteor(jet: Node3D) -> void:
	var f := _pivot(jet, "Airframe", Vector3(0.0, 3.0, 0.0))
	_box(f, "Shell", Vector3(2.4, 2.0, 5.2), Vector3(0.0, 0.0, 0.4), "primary")
	_box(f, "ShellTop", Vector3(1.8, 0.5, 4.0), Vector3(0.0, 1.15, 0.6), "secondary")
	_box(f, "Ram", Vector3(1.9, 1.7, 1.4), Vector3(0.0, -0.05, -2.8), "accent")
	_box(f, "RamKnuckles", Vector3(1.95, 0.35, 0.5), Vector3(0.0, 0.5, -3.55), "accent")
	_box(f, "RamCore", Vector3(1.0, 0.8, 0.12), Vector3(0.0, -0.1, -3.52), "glow")
	_box(f, "Belly", Vector3(2.0, 0.4, 4.0), Vector3(0.0, -1.15, 0.4), "dark")
	for side: int in [-1, 1]:
		var sn: String = "L" if side < 0 else "R"
		_box(f, "FlameWing_" + sn, Vector3(2.6, 0.12, 1.6), Vector3(2.1 * side, 0.3, 2.2), "glow", Vector3(0.0, 30.0 * side, 12.0 * side))
		_box(f, "WingRoot_" + sn, Vector3(1.0, 0.5, 1.8), Vector3(1.4 * side, 0.2, 1.6), "primary")
		_box(f, "SideFin_" + sn, Vector3(0.12, 1.2, 1.2), Vector3(1.25 * side, 1.0, 2.6), "accent", Vector3(-20.0, 0.0, -15.0 * side))
		_cyl(f, "Engine_" + sn, 0.55, 1.2, Vector3(0.7 * side, -0.1, 3.2), "dark", Vector3(90.0, 0.0, 0.0))
		_cyl(f, "EngineRing_" + sn, 0.45, 0.12, Vector3(0.7 * side, -0.1, 3.82), "glow", Vector3(90.0, 0.0, 0.0))
		_marker(f, "JetThrusterFX_" + sn, Vector3(0.7 * side, -0.1, 3.85))
		var mount := _marker(f, "JetWeaponMount_" + sn, Vector3(1.3 * side, -0.5, -1.6))
		_box(mount, "JetGun", Vector3(0.25, 0.25, 1.4), Vector3(0.0, 0.0, -0.4), "dark")
		_marker(mount, "JetMuzzle_" + sn, Vector3(0.0, 0.0, -1.1))

# =====================================================================
# Forma caza (GV-3 y futuros transformables)
# =====================================================================
## GV-3 · Caza: perfil de flecha. Morro largo en dos tramos, alas en delta con
## extensiones de raíz (LERX), canards, dos derivas inclinadas hacia fuera y
## toberas con anillo de energía. Desde atrás: dos toberas + dos derivas en V.
# =====================================================================
# T1: caza GV-3 con superficies lisas (loft) y alas que salen de la mochila
# =====================================================================
static func _sec(t: float, a: float, b: float, ca: float = 0.0, cb: float = 0.0, e: float = 2.0) -> Dictionary:
	return {"t": t, "a": a, "b": b, "ca": ca, "cb": cb, "e": e}

func _loft(parent: Node, n: String, sections: Array, role: String, pos: Vector3 = Vector3.ZERO,
		rot: Vector3 = Vector3.ZERO, axis: int = 2, segments: int = 18) -> MeshInstance3D:
	return _mesh(parent, n, HullMesh.loft(sections, segments, axis), pos, role, rot)

## Alas plegadas en la mochila (ocultas en robot). TransformFold las despliega
## durante la transformación: así el robot "se convierte" en el caza a la vista.
## Pivote DeployWing_L/R; en pose caza la envergadura va en ±X, la cuerda hacia
## atrás del cuerpo tumbado (−Y del rig) y el espesor en Z (arriba).
func _deploy_wings(pack: Node3D) -> void:
	for side: int in [-1, 1]:
		var s: String = "L" if side < 0 else "R"
		var piv := _pivot(pack, "DeployWing_" + s, Vector3(0.85 * side, 0.2, 0.15))
		piv.visible = false
		var span: Array = [
			_sec(0.0, 1.3, 0.16, 0.0, 0.0, 2.6),
			_sec(1.6 * side, 1.0, 0.12, 0.55, 0.0, 2.6),
			_sec(3.3 * side, 0.45, 0.06, 1.3, 0.05, 2.4),
			_sec(3.5 * side, 0.2, 0.04, 1.45, 0.05, 2.2)]
		_loft(piv, "Wing", span, "primary", Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 0, 14)
		_box(piv, "WingStripe", Vector3(1.4, 0.32, 0.14), Vector3(2.0 * side, -0.9, 0.0), "accent", Vector3(0.0, 0.0, -18.0 * side))
		_box(piv, "WingTip", Vector3(0.2, 0.5, 0.1), Vector3(3.45 * side, -1.45, 0.0), "glow")

## Morro y cabina que salen del pecho (oculto en robot): en modo guardián (GERWALK,
## mitad avión mitad robot, como en Robotech) y al final del plegado hacia caza.
## Pivote FoldNose en Spine; con el cuerpo tumbado, +Y es hacia delante y +Z arriba.
func _fold_nose(spine: Node3D) -> void:
	var piv := _pivot(spine, "FoldNose", Vector3(0.0, 1.9, 0.0))
	piv.visible = false
	_loft(piv, "Nose", [
		_sec(0.0, 1.05, 0.85, 0.0, 0.05, 2.8),
		_sec(1.4, 0.8, 0.62, 0.0, 0.0, 2.6),
		_sec(2.9, 0.46, 0.38, 0.0, -0.12, 2.3),
		_sec(4.0, 0.16, 0.14, 0.0, -0.22),
		_sec(4.35, 0.03, 0.03, 0.0, -0.25)], "primary", Vector3.ZERO, Vector3.ZERO, 1, 18)
	_loft(piv, "NoseTip", [_sec(3.8, 0.2, 0.17, 0.0, -0.2), _sec(4.45, 0.02, 0.02, 0.0, -0.26)], "accent", Vector3.ZERO, Vector3.ZERO, 1, 12)
	_loft(piv, "Canopy", [_sec(0.1, 0.36, 0.06, 0.0, 0.62), _sec(0.7, 0.42, 0.34, 0.0, 0.78), _sec(1.7, 0.36, 0.3, 0.0, 0.64),
		_sec(2.4, 0.08, 0.06, 0.0, 0.46)], "glass", Vector3.ZERO, Vector3.ZERO, 1, 14)
	for side: float in [-1.0, 1.0]:
		_box(piv, "NoseStripe", Vector3(0.08, 1.2, 0.2), Vector3(0.79 * side, 1.5, 0.05), "accent", Vector3(0.0, 0.0, 10.0 * side))

func _build_jet_v2(jet: Node3D) -> void:
	var frame := _pivot(jet, "Airframe", Vector3(0.0, 3.2, 0.0))
	# Fuselaje: morro afilado → cabina → cuerpo ancho → toberas.
	_loft(frame, "Fuselage", [
		_sec(-7.0, 0.05, 0.05, -0.28),
		_sec(-6.2, 0.26, 0.3, -0.24, 0.0, 2.2),
		_sec(-4.8, 0.5, 0.62, -0.14, 0.0, 2.4),
		_sec(-3.2, 0.68, 0.9, -0.04, 0.0, 2.6),
		_sec(-1.2, 0.78, 1.12, 0.02, 0.0, 2.9),
		_sec(1.6, 0.76, 1.18, 0.04, 0.0, 3.0),
		_sec(3.6, 0.6, 1.02, 0.06, 0.0, 3.0),
		_sec(4.7, 0.5, 0.92, 0.06, 0.0, 3.0)], "primary", Vector3.ZERO, Vector3.ZERO, 2, 22)
	_loft(frame, "NoseTip", [_sec(-7.15, 0.02, 0.02, -0.29), _sec(-6.7, 0.14, 0.16, -0.27), _sec(-6.4, 0.2, 0.23, -0.26)], "accent", Vector3.ZERO, Vector3.ZERO, 2, 14)
	_loft(frame, "Belly", [_sec(-3.0, 0.08, 0.5, -0.62), _sec(-1.0, 0.22, 0.95, -0.66, 0.0, 3.0),
		_sec(2.8, 0.22, 0.95, -0.62, 0.0, 3.0), _sec(4.2, 0.1, 0.7, -0.5, 0.0, 3.0)], "secondary")
	_loft(frame, "Canopy", [_sec(-4.6, 0.04, 0.06, 0.42), _sec(-3.8, 0.34, 0.4, 0.6), _sec(-2.5, 0.42, 0.46, 0.72),
		_sec(-1.2, 0.3, 0.38, 0.7), _sec(-0.3, 0.06, 0.12, 0.66)], "glass")
	_loft(frame, "Spine", [_sec(-0.8, 0.06, 0.2, 0.66), _sec(0.4, 0.3, 0.42, 0.78, 0.0, 2.6),
		_sec(3.4, 0.28, 0.4, 0.72, 0.0, 2.6), _sec(4.6, 0.12, 0.3, 0.62, 0.0, 2.6)], "dark")
	for side: int in [-1, 1]:
		var s: String = "L" if side < 0 else "R"
		var sf: float = float(side)
		# Ala delta en flecha: espesor de perfil, cuerda que se estrecha y punta hacia atrás.
		_loft(frame, "Wing_" + s, [
			_sec(0.9 * sf, 2.3, 0.17, 0.9, -0.12, 2.6),
			_sec(2.8 * sf, 1.6, 0.12, 1.85, -0.1, 2.6),
			_sec(5.2 * sf, 0.7, 0.07, 2.95, -0.05, 2.4),
			_sec(5.7 * sf, 0.35, 0.05, 3.2, -0.04, 2.2)], "primary", Vector3.ZERO, Vector3.ZERO, 0, 14)
		_loft(frame, "LERX_" + s, [_sec(0.8 * sf, 1.7, 0.1, -1.4, -0.05, 2.4), _sec(1.6 * sf, 0.6, 0.06, -0.2, -0.08, 2.4)],
			"secondary", Vector3.ZERO, Vector3.ZERO, 0, 12)
		_box(frame, "WingStripe_" + s, Vector3(1.8, 0.2, 0.42), Vector3(3.6 * sf, -0.05, 2.15), "accent", Vector3(0.0, 27.0 * sf, 0.0))
		_box(frame, "WingTip_" + s, Vector3(0.14, 0.1, 0.55), Vector3(5.6 * sf, -0.04, 3.25), "glow")
		_loft(frame, "Canard_" + s, [_sec(0.6 * sf, 0.55, 0.07, -3.3, 0.12, 2.4), _sec(1.9 * sf, 0.22, 0.04, -2.95, 0.16, 2.2)],
			"secondary", Vector3.ZERO, Vector3.ZERO, 0, 12)
		# Tomas de aire laterales (caja redondeada que se funde con el cuerpo).
		_loft(frame, "Intake_" + s, [_sec(-2.4, 0.4, 0.3, -0.25, 1.15 * sf, 4.0), _sec(-0.8, 0.44, 0.34, -0.28, 1.2 * sf, 4.0),
			_sec(1.2, 0.36, 0.28, -0.22, 1.05 * sf, 4.0)], "dark")
		_box(frame, "IntakeLip_" + s, Vector3(0.66, 0.08, 0.1), Vector3(1.15 * sf, 0.15, -2.42), "accent")
		# Derivas dobles inclinadas hacia fuera.
		_loft(frame, "TailFin_" + s, [_sec(0.0, 0.08, 1.0, 0.0, 0.0, 2.4), _sec(1.2, 0.06, 0.7, 0.0, 0.45, 2.4),
			_sec(1.95, 0.03, 0.35, 0.0, 0.85, 2.2)], "primary", Vector3(0.82 * sf, 0.6, 3.2), Vector3(0.0, 0.0, -20.0 * sf), 1, 12)
		_box(frame, "FinStripe_" + s, Vector3(0.1, 0.36, 0.8), Vector3(1.12 * sf, 1.6, 3.75), "accent", Vector3(-24.0, 0.0, -20.0 * sf))
		_loft(frame, "VentralFin_" + s, [_sec(0.0, 0.05, 0.5, 0.0, 0.0, 2.4), _sec(-0.6, 0.03, 0.25, 0.0, 0.25, 2.2)], "dark",
			Vector3(0.75 * sf, -0.6, 3.3), Vector3(0.0, 0.0, 14.0 * sf), 1, 10)
		# Motores: góndola lisa + tobera con anillo caliente.
		_loft(frame, "Nacelle_" + s, [_sec(1.6, 0.42, 0.42, -0.05, 0.62 * sf), _sec(3.8, 0.5, 0.5, -0.05, 0.62 * sf),
			_sec(4.7, 0.48, 0.48, -0.05, 0.62 * sf)], "dark", Vector3.ZERO, Vector3.ZERO, 2, 16)
		_nozzle(frame, "Engine_" + s, 0.46, 0.7, Vector3(0.62 * sf, -0.05, 4.95), Vector3(90.0, 0.0, 0.0))
		_mesh(frame, "EngineRing_" + s, HullMesh.lathe(PackedVector2Array([Vector2(0.3, -0.03), Vector2(0.38, 0.0), Vector2(0.38, 0.06)]), 14),
			Vector3(0.62 * sf, -0.05, 5.1), "glow", Vector3(90.0, 0.0, 0.0))
		_marker(frame, "JetThrusterFX_" + s, Vector3(0.62 * sf, -0.05, 5.25))
		var mount := _marker(frame, "JetWeaponMount_" + s, Vector3(1.75 * sf, -0.45, -1.4))
		_mesh(mount, "JetGun", HullMesh.lathe(PackedVector2Array([Vector2(0.1, -0.95), Vector2(0.14, -0.7), Vector2(0.14, 0.8),
			Vector2(0.2, 0.95)]), 10), Vector3(0.0, 0.0, -0.5), "dark", Vector3(90.0, 0.0, 0.0))
		_marker(mount, "JetMuzzle_" + s, Vector3(0.0, 0.0, -1.5))

func _build_jet(jet: Node3D) -> void:
	var frame := _pivot(jet, "Airframe", Vector3(0.0, 3.2, 0.0))
	_box(frame, "Fuselage", Vector3(2.1, 1.1, 6.6), Vector3(0.0, 0.0, 0.6), "primary")
	_box(frame, "NoseA", Vector3(1.5, 0.9, 2.2), Vector3(0.0, -0.05, -3.6), "primary", Vector3(6.0, 0.0, 0.0))
	_box(frame, "NoseB", Vector3(0.9, 0.6, 1.8), Vector3(0.0, -0.18, -5.4), "primary", Vector3(9.0, 0.0, 0.0))
	_box(frame, "NoseTip", Vector3(0.35, 0.3, 0.9), Vector3(0.0, -0.28, -6.6), "accent")
	_box(frame, "Canopy", Vector3(0.85, 0.55, 2.0), Vector3(0.0, 0.72, -2.6), "glass", Vector3(-4.0, 0.0, 0.0))
	_box(frame, "Spine", Vector3(0.9, 0.45, 4.4), Vector3(0.0, 0.7, 1.0), "dark")
	_box(frame, "Belly", Vector3(1.6, 0.35, 4.0), Vector3(0.0, -0.65, 0.4), "secondary")
	for side: int in [-1, 1]:
		var s: String = "L" if side < 0 else "R"
		# Delta principal + LERX hacia el morro + punta con luz de posición
		_box(frame, "Wing_" + s, Vector3(5.2, 0.16, 3.0), Vector3(3.3 * side, -0.1, 1.3), "primary", Vector3(0.0, 24.0 * side, 0.0))
		_box(frame, "LERX_" + s, Vector3(1.4, 0.14, 3.2), Vector3(1.4 * side, -0.05, -1.2), "primary", Vector3(0.0, 12.0 * side, 0.0))
		_box(frame, "WingStripe_" + s, Vector3(1.8, 0.18, 0.5), Vector3(4.2 * side, -0.04, 1.9), "accent", Vector3(0.0, 24.0 * side, 0.0))
		_box(frame, "WingTip_" + s, Vector3(0.2, 0.12, 0.6), Vector3(5.6 * side, -0.1, 2.6), "glow")
		_box(frame, "Canard_" + s, Vector3(1.3, 0.1, 0.7), Vector3(1.3 * side, 0.15, -3.4), "secondary", Vector3(0.0, 20.0 * side, 0.0))
		_box(frame, "Intake_" + s, Vector3(0.75, 0.85, 1.8), Vector3(1.3 * side, -0.3, -1.0), "dark")
		_box(frame, "TailFin_" + s, Vector3(0.14, 1.9, 1.7), Vector3(0.95 * side, 1.15, 3.1), "primary", Vector3(-24.0, 0.0, -18.0 * side))
		_box(frame, "FinStripe_" + s, Vector3(0.16, 0.4, 1.2), Vector3(1.15 * side, 1.7, 3.35), "accent", Vector3(-24.0, 0.0, -18.0 * side))
		_box(frame, "VentralFin_" + s, Vector3(0.1, 0.7, 1.0), Vector3(0.8 * side, -0.85, 3.2), "dark", Vector3(10.0, 0.0, 12.0 * side))
		_cyl(frame, "Engine_" + s, 0.5, 1.5, Vector3(0.62 * side, -0.05, 4.2), "dark", Vector3(90.0, 0.0, 0.0))
		_cyl(frame, "EngineRing_" + s, 0.4, 0.12, Vector3(0.62 * side, -0.05, 4.98), "glow", Vector3(90.0, 0.0, 0.0))
		_marker(frame, "JetThrusterFX_" + s, Vector3(0.62 * side, -0.05, 5.0))
		var mount := _marker(frame, "JetWeaponMount_" + s, Vector3(1.75 * side, -0.45, -1.4))
		_box(mount, "JetGun", Vector3(0.25, 0.25, 1.9), Vector3(0.0, 0.0, -0.5), "dark")
		_marker(mount, "JetMuzzle_" + s, Vector3(0.0, 0.0, -1.5))

## Rueda: pivote "Wheel_*" (gira en X) con neumático, llanta y radio visible.
func _wheel(parent: Node3D, n: String, pos: Vector3, radius: float, width: float) -> Node3D:
	var w := _pivot(parent, "Wheel_" + n, pos)
	_cyl(w, "Tire", radius, width, Vector3.ZERO, "tire", Vector3(0.0, 0.0, 90.0))
	_cyl(w, "Hub", radius * 0.5, width + 0.06, Vector3.ZERO, "accent", Vector3(0.0, 0.0, 90.0))
	_box(w, "Spoke", Vector3(width + 0.08, radius * 1.5, 0.2), Vector3.ZERO, "dark")
	return w

## SR-5 · Moto de asalto. Más ancha que en v3.1 para que no se pierda de espaldas:
## neumático trasero gordo, carenado con flancos anchos, manillar con puños,
## dos vainas laterales con cañones y una barra de luz trasera + toberas dobles
## (la estela de impulso sale de ellas).
func _build_bike(jet: Node3D) -> void:
	var f := _pivot(jet, "Airframe", Vector3(0.0, 1.55, 0.0))
	_wheel(f, "F", Vector3(0.0, -0.05, -3.3), 1.45, 0.9)
	_wheel(f, "B", Vector3(0.0, -0.05, 3.2), 1.55, 1.35)
	_box(f, "Frame", Vector3(1.1, 0.8, 5.8), Vector3(0.0, 0.6, 0.0), "dark")
	_box(f, "Tank", Vector3(1.9, 1.0, 2.4), Vector3(0.0, 1.25, -0.6), "primary")
	_box(f, "TankStripe", Vector3(0.5, 1.04, 2.45), Vector3(0.0, 1.27, -0.6), "accent")
	_box(f, "Fairing", Vector3(2.2, 1.25, 2.0), Vector3(0.0, 1.05, -2.45), "primary", Vector3(-16.0, 0.0, 0.0))
	_box(f, "Windshield", Vector3(1.4, 0.7, 0.12), Vector3(0.0, 1.9, -2.1), "glass", Vector3(-38.0, 0.0, 0.0))
	_box(f, "Headlight", Vector3(1.2, 0.28, 0.12), Vector3(0.0, 0.98, -3.48), "glow")
	_box(f, "Seat", Vector3(1.2, 0.38, 1.9), Vector3(0.0, 1.58, 0.95), "secondary")
	_box(f, "TailCowl", Vector3(1.8, 0.75, 1.6), Vector3(0.0, 1.45, 2.4), "primary", Vector3(8.0, 0.0, 0.0))
	_box(f, "TailLight", Vector3(1.6, 0.18, 0.1), Vector3(0.0, 1.55, 3.22), "glow")
	_box(f, "Swingarm", Vector3(1.5, 0.3, 2.8), Vector3(0.0, 0.2, 1.9), "joint")
	_box(f, "Handlebar", Vector3(2.6, 0.16, 0.2), Vector3(0.0, 1.85, -1.75), "joint")
	for side: int in [-1, 1]:
		var sn: String = "L" if side < 0 else "R"
		_box(f, "Fork_" + sn, Vector3(0.18, 1.8, 0.22), Vector3(0.52 * side, 0.6, -2.95), "joint", Vector3(-22.0, 0.0, 0.0))
		_box(f, "Grip_" + sn, Vector3(0.35, 0.22, 0.22), Vector3(1.35 * side, 1.85, -1.75), "dark")
		_box(f, "Cowl_" + sn, Vector3(0.35, 1.0, 2.6), Vector3(1.15 * side, 0.95, -1.3), "secondary", Vector3(0.0, 6.0 * side, 0.0))
		_box(f, "Pod_" + sn, Vector3(0.6, 0.6, 2.4), Vector3(1.45 * side, 0.7, 0.4), "dark")
		_box(f, "PodStripe_" + sn, Vector3(0.62, 0.14, 1.6), Vector3(1.45 * side, 1.02, 0.4), "accent")
		_cyl(f, "Exhaust_" + sn, 0.32, 1.4, Vector3(0.75 * side, 0.85, 3.1), "dark", Vector3(90.0, 0.0, 0.0))
		_cyl(f, "ExhaustRing_" + sn, 0.26, 0.1, Vector3(0.75 * side, 0.85, 3.82), "glow", Vector3(90.0, 0.0, 0.0))
		_marker(f, "JetThrusterFX_" + sn, Vector3(0.75 * side, 0.85, 3.85))
		var mount := _marker(f, "JetWeaponMount_" + sn, Vector3(1.45 * side, 0.7, -0.8))
		_box(mount, "JetGun", Vector3(0.22, 0.22, 1.3), Vector3(0.0, 0.0, -0.5), "dark")
		_marker(mount, "JetMuzzle_" + sn, Vector3(0.0, 0.0, -1.2))

## TITÁN-V · Transporte blindado de carga, 6 ruedas. Silueta alta y larga:
## cabina baja con parabrisas inclinado delante y gran módulo de carga detrás,
## guardabarros sobre cada rueda, rejillas laterales y torreta remota pequeña.
## Desde atrás: caja alta y cuadrada + dos pilotos + 6 ruedas a la vista.
func _build_apc(jet: Node3D) -> void:
	var f := _pivot(jet, "Airframe", Vector3(0.0, 1.3, 0.0))
	for i: int in 3:
		for side: int in [-1, 1]:
			var sn: String = "L" if side < 0 else "R"
			var z: float = -3.4 + i * 3.4
			_wheel(f, "%d%s" % [i, sn], Vector3(2.3 * side, 0.0, z), 1.3, 0.95)
			_box(f, "Fender_%d%s" % [i, sn], Vector3(1.15, 0.25, 2.9), Vector3(2.3 * side, 1.45, z), "dark")
	_box(f, "Chassis", Vector3(3.8, 0.9, 10.2), Vector3(0.0, 0.85, 0.0), "dark")
	_box(f, "Cab", Vector3(4.2, 1.8, 3.4), Vector3(0.0, 1.95, -3.4), "primary")
	_box(f, "Glacis", Vector3(4.0, 1.2, 1.6), Vector3(0.0, 2.0, -5.3), "primary", Vector3(42.0, 0.0, 0.0))
	_box(f, "Windshield", Vector3(3.2, 0.55, 0.12), Vector3(0.0, 2.55, -5.15), "glass", Vector3(42.0, 0.0, 0.0))
	_box(f, "Bumper", Vector3(4.4, 0.6, 0.5), Vector3(0.0, 0.9, -5.4), "accent")
	_box(f, "Cargo", Vector3(4.5, 3.0, 6.4), Vector3(0.0, 2.55, 1.85), "secondary")
	_box(f, "CargoRoof", Vector3(4.2, 0.3, 6.0), Vector3(0.0, 4.15, 1.85), "dark")
	_box(f, "HazardStripe", Vector3(4.55, 0.3, 0.5), Vector3(0.0, 3.6, -1.35), "accent")
	_box(f, "RearDoor", Vector3(3.0, 2.3, 0.18), Vector3(0.0, 2.5, 5.1), "primary")
	for side: int in [-1, 1]:
		var sn: String = "L" if side < 0 else "R"
		for k: int in 4:
			_box(f, "Slat_%d%s" % [k, sn], Vector3(0.12, 2.2, 0.18), Vector3(2.32 * side, 2.6, -0.4 + k * 1.5), "joint")
		_box(f, "TailLight_" + sn, Vector3(0.6, 0.35, 0.1), Vector3(1.75 * side, 3.4, 5.08), "glow")
		_box(f, "Mirror_" + sn, Vector3(0.5, 0.4, 0.15), Vector3(2.35 * side, 2.7, -4.3), "dark")
		_box(f, "Exhaust_" + sn, Vector3(0.55, 0.55, 0.5), Vector3(1.5 * side, 0.9, 5.1), "dark")
		_marker(f, "JetThrusterFX_" + sn, Vector3(1.5 * side, 0.9, 5.45))
	var turret := _pivot(f, "Turret", Vector3(0.0, 2.85, -3.4))
	_box(turret, "TurretBody", Vector3(1.6, 0.7, 1.6), Vector3(0.0, 0.35, 0.0), "dark")
	_box(turret, "TurretSensor", Vector3(0.7, 0.2, 0.1), Vector3(0.0, 0.5, -0.82), "glow")
	for side: int in [-1, 1]:
		var sn: String = "L" if side < 0 else "R"
		var mount := _marker(turret, "JetWeaponMount_" + sn, Vector3(0.35 * side, 0.35, -0.8))
		_cyl(mount, "Barrel", 0.12, 2.0, Vector3(0.0, 0.0, -0.9), "dark", Vector3(90.0, 0.0, 0.0))
		_marker(mount, "JetMuzzle_" + sn, Vector3(0.0, 0.0, -2.0))

## TITÁN-01 · Acorazado terrestre. Perfil BAJO y ANCHO (6,8 m), lo opuesto al
## transporte: orugas largas con eslabones marcados y faldones blindados, cuña
## frontal con espolón, UNA torreta central grande con dos cañones largos y un
## puente pequeño detrás. Desde atrás: dos orugas anchas + casco plano.
func _build_land_ship(jet: Node3D) -> void:
	var f := _pivot(jet, "Airframe", Vector3(0.0, 1.0, 0.0))
	for side: int in [-1, 1]:
		var sn: String = "L" if side < 0 else "R"
		var tx: float = 2.65 * side
		_box(f, "Track_" + sn, Vector3(1.5, 1.7, 12.4), Vector3(tx, 0.1, 0.3), "tire")
		for i: int in 6:
			_wheel(f, "%d%s" % [i, sn], Vector3(tx + 0.78 * side, -0.05, -4.6 + i * 1.95), 0.62, 0.12)
		for l: int in 12:
			_box(f, "Link_%d%s" % [l, sn], Vector3(1.55, 0.12, 0.35), Vector3(tx, 0.98, -5.2 + l * 0.98), "dark")
		_box(f, "Skirt_" + sn, Vector3(0.25, 1.0, 11.0), Vector3(tx + 0.85 * side, 0.75, 0.0), "secondary", Vector3(0.0, 0.0, -8.0 * side))
		_box(f, "SkirtStripe_" + sn, Vector3(0.27, 0.2, 10.0), Vector3(tx + 0.92 * side, 1.05, 0.0), "accent", Vector3(0.0, 0.0, -8.0 * side))
	_box(f, "Hull", Vector3(4.0, 1.6, 11.6), Vector3(0.0, 1.35, 0.4), "primary")
	_box(f, "Glacis", Vector3(5.6, 1.3, 2.4), Vector3(0.0, 1.2, -6.0), "primary", Vector3(30.0, 0.0, 0.0))
	_box(f, "Ram", Vector3(2.2, 0.6, 1.6), Vector3(0.0, 0.55, -7.3), "accent", Vector3(15.0, 0.0, 0.0))
	_box(f, "Deck", Vector3(5.9, 0.3, 10.4), Vector3(0.0, 2.2, 0.6), "dark")
	_box(f, "RearPlate", Vector3(5.6, 1.2, 0.3), Vector3(0.0, 1.6, 6.3), "secondary")
	var turret := _pivot(f, "Turret", Vector3(0.0, 2.35, -1.2))
	_box(turret, "TurretBody", Vector3(3.6, 1.2, 3.8), Vector3(0.0, 0.6, 0.0), "secondary")
	_box(turret, "TurretFront", Vector3(3.0, 0.9, 1.2), Vector3(0.0, 0.55, -2.1), "primary", Vector3(25.0, 0.0, 0.0))
	_box(turret, "Mantlet", Vector3(1.8, 0.8, 0.5), Vector3(0.0, 0.6, -2.55), "dark")
	_box(turret, "Sensor", Vector3(0.9, 0.22, 0.1), Vector3(-1.1, 1.22, -1.6), "glow")
	for side: int in [-1, 1]:
		var sn: String = "L" if side < 0 else "R"
		var mount := _marker(turret, "JetWeaponMount_" + sn, Vector3(0.45 * side, 0.6, -2.8))
		_cyl(mount, "Barrel", 0.2, 5.6, Vector3(0.0, 0.0, -2.8), "dark", Vector3(90.0, 0.0, 0.0))
		_cyl(mount, "MuzzleBrake", 0.3, 0.6, Vector3(0.0, 0.0, -5.5), "joint", Vector3(90.0, 0.0, 0.0))
		_marker(mount, "JetMuzzle_" + sn, Vector3(0.0, 0.0, -5.9))
	var bridge := _pivot(f, "Bridge", Vector3(0.0, 2.35, 3.0))
	_box(bridge, "Tower", Vector3(2.0, 1.4, 2.0), Vector3(0.0, 0.7, 0.0), "secondary")
	_box(bridge, "BridgeWindows", Vector3(2.05, 0.3, 0.1), Vector3(0.0, 1.05, -1.02), "glow")
	_box(bridge, "Mast", Vector3(0.22, 1.8, 0.22), Vector3(0.0, 2.2, 0.3), "joint")
	_box(bridge, "Radar", Vector3(1.4, 0.2, 0.35), Vector3(0.0, 2.9, 0.3), "dark")
	for side: int in [-1, 1]:
		var sn: String = "L" if side < 0 else "R"
		_cyl(f, "Funnel_" + sn, 0.35, 1.2, Vector3(1.6 * side, 2.95, 4.6), "dark")
		_box(f, "Exhaust_" + sn, Vector3(0.8, 0.7, 0.4), Vector3(1.6 * side, 1.6, 6.45), "dark")
		_marker(f, "JetThrusterFX_" + sn, Vector3(1.6 * side, 1.6, 6.75))

# =====================================================================
# Materiales
# =====================================================================
func _make_materials() -> void:
	var shader: Shader = load(HULL_SHADER_PATH)
	var defs: Dictionary = {
		"primary": [_data.color_primary, 0.45, 0.4, 1.0],
		"secondary": [_data.color_secondary, 0.6, 0.36, 1.0],
		"dark": [_data.color_dark, 0.55, 0.45, 0.8],
		"accent": [_data.color_accent, 0.35, 0.38, 0.5],
		"joint": [_data.color_dark.darkened(0.25), 0.85, 0.3, 0.6],
	}
	for role: String in defs:
		var d: Array = defs[role]
		var m := ShaderMaterial.new()
		m.shader = shader
		m.set_meta("role", role)
		m.set_shader_parameter(&"base_color", d[0])
		m.set_shader_parameter(&"metallic_value", d[1])
		m.set_shader_parameter(&"roughness_value", d[2])
		m.set_shader_parameter(&"wear", _data.wear * float(d[3]))
		m.set_shader_parameter(&"grime", _data.grime)
		m.set_shader_parameter(&"grime_height", _data.height * 0.4)
		m.set_shader_parameter(&"energy_color", _data.color_glow)
		m.set_shader_parameter(&"jet_color", _data.color_flame)
		# Costuras de energía en las placas oscuras/secundarias (acento Mobile Suit).
		m.set_shader_parameter(&"energy_amount", {"dark": 0.8, "secondary": 0.45}.get(role, 0.0))
		m.set_shader_parameter(&"rim_amount", 0.12 if role == "joint" else 0.28)
		# Respuesta al calor por rol: rejillas/articulaciones (joint) > placas oscuras > blindaje pintado.
		m.set_shader_parameter(&"heat_response", {"joint": 1.0, "dark": 0.7, "secondary": 0.35}.get(role, 0.2))
		_m[role] = m
	# Material único de las piezas fusionadas (misma apariencia por rol vía tabla).
	var hull := ShaderMaterial.new()
	hull.shader = shader
	hull.set_meta("role", "merged")
	hull.set_shader_parameter(&"use_role_table", true)
	hull.set_shader_parameter(&"grime_height", _data.height * 0.4)
	hull.set_shader_parameter(&"energy_color", _data.color_glow)
	hull.set_shader_parameter(&"jet_color", _data.color_flame)
	_fill_role_table(hull, _data)
	_m["hull"] = hull
	var glow := StandardMaterial3D.new()
	glow.albedo_color = _data.color_glow.darkened(0.6)
	glow.emission_enabled = true
	glow.emission = _data.color_glow
	glow.emission_energy_multiplier = 4.0
	glow.roughness = 0.2
	_m["glow"] = glow
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.1, 0.16, 0.22)
	glass.metallic = 0.8
	glass.roughness = 0.06
	glass.emission_enabled = true
	glass.emission = _data.color_glow
	glass.emission_energy_multiplier = 0.25
	_m["glass"] = glass
	var tire := StandardMaterial3D.new()
	tire.albedo_color = Color(0.07, 0.075, 0.085)
	tire.roughness = 0.9
	_m["tire"] = tire
	var flame := ShaderMaterial.new()
	flame.shader = load("res://art/mecha/thruster_plume.gdshader")
	flame.set_shader_parameter(&"tint", _data.color_flame)
	_m["flame"] = flame

# =====================================================================
# Helpers
# =====================================================================
func _group(parent: Node, n: String) -> Node3D:
	var g := Node3D.new()
	g.name = n
	parent.add_child(g)
	return g

func _pivot(parent: Node, n: String, pos: Vector3) -> Node3D:
	var p := Node3D.new()
	p.name = n
	p.position = pos
	parent.add_child(p)
	return p

func _marker(parent: Node, n: String, pos: Vector3) -> Marker3D:
	var m := Marker3D.new()
	m.name = n
	m.position = pos
	parent.add_child(m)
	return m

## Pieza de armadura: en chasis v2 (piloto GV-3) usa HullMesh.shaped con opts; si no, caja.
func _part(parent: Node, n: String, size: Vector3, pos: Vector3, role: String, rot: Vector3 = Vector3.ZERO, opts: Dictionary = {}) -> MeshInstance3D:
	var sc: Array = _sculpt_for(n)
	if not sc.is_empty():
		return _mesh(parent, n, HullMesh.limb(size, sc[1], float(sc[0])), pos, role, rot)
	if smooth_armor:
		return _mesh(parent, n, HullMesh.armor(size, opts), pos, role, rot)
	if _v2 and not opts.is_empty():
		return _mesh(parent, n, HullMesh.shaped(size, opts), pos, role, rot)
	return _box(parent, n, size, pos, role, rot)

## Articulación: en v2, pieza torneada con anillos; si no, cilindro.
func _joint(parent: Node, n: String, radius: float, height: float, pos: Vector3, rot: Vector3) -> MeshInstance3D:
	var h: float = height * 0.5
	var prof := PackedVector2Array([Vector2(radius * 0.55, -h), Vector2(radius, -h + 0.05), Vector2(radius, -h * 0.35),
		Vector2(radius * 0.8, -h * 0.25), Vector2(radius * 0.8, h * 0.25), Vector2(radius, h * 0.35), Vector2(radius, h - 0.05),
		Vector2(radius * 0.55, h)])
	return _mesh(parent, n, HullMesh.lathe(prof, 14), pos, "joint", rot)

## Tobera: en v2, campana torneada; si no, cilindro.
func _nozzle(parent: Node, n: String, radius: float, height: float, pos: Vector3, rot: Vector3) -> MeshInstance3D:
	var h: float = height * 0.5
	var prof := PackedVector2Array([Vector2(radius * 0.6, -h), Vector2(radius * 0.7, -h * 0.4), Vector2(radius * 0.95, h * 0.5),
		Vector2(radius * 1.15, h), Vector2(radius * 0.98, h * 0.94), Vector2(radius * 0.7, h * 0.2), Vector2(radius * 0.4, -h * 0.1), Vector2(0.01, -h * 0.1)])
	return _mesh(parent, n, HullMesh.lathe(prof, 14, false), pos, "joint", rot)

## Pieza de armadura biselada (malla compartida en caché entre todos los mechas).
func _box(parent: Node, n: String, size: Vector3, pos: Vector3, role: String, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	if smooth_armor and (STYLE_SCULPT.get(_data.style, {}) as Dictionary).size() > 0:
		var sc: Array = _sculpt_for(n)
		if not sc.is_empty():
			return _mesh(parent, n, HullMesh.limb(size, sc[1], float(sc[0])), pos, role, rot)
	# Las piezas finas (lamas, franjas, luces) quedan nítidas; el volumen se redondea.
	if smooth_armor and minf(size.x, minf(size.y, size.z)) > 0.15 and role != "glow":
		return _mesh(parent, n, HullMesh.armor(size), pos, role, rot)
	return _mesh(parent, n, BevelMesh.box(size), pos, role, rot)

func _cyl(parent: Node, n: String, radius: float, height: float, pos: Vector3, role: String, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 16
	return _mesh(parent, n, cm, pos, role, rot)

func _mesh(parent: Node, n: String, mesh: Mesh, pos: Vector3, role: String, rot: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	mi.mesh = mesh
	mi.material_override = _m.get(role, _m["primary"])
	mi.position = pos
	mi.rotation_degrees = rot
	# Piezas pequeñas o emisivas no proyectan sombra (menos coste en la pasada de sombras).
	var aabb: AABB = mesh.get_aabb()
	if role == "glow" or role == "glass" or aabb.size.length() < 0.9:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _flame(marker: Node3D, length: float, radius: float, pivot_name: String = "Flame") -> void:
	var pivot := Node3D.new()
	pivot.name = pivot_name
	pivot.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	pivot.visible = false
	marker.add_child(pivot)
	var core := MeshInstance3D.new()
	core.name = "Core"
	core.mesh = Thrusters.plume_mesh()
	core.material_override = _m["flame"]
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core.scale = Vector3(radius, 2.6 * length * (radius / 0.3), radius)
	pivot.add_child(core)
