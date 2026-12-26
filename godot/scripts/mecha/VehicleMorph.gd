class_name VehicleMorph
extends RefCounted
## E8 · El vehículo ES el robot plegado (SR-5, TITÁN-V, TITÁN-01, IGNIS-01 y M-9; el GV-3 y el
## Firelord tienen su propio plegado). El torso queda mirando al frente y hace de cabina o proa,
## las piernas se estiran atrás y las piezas de vehículo (ruedas, orugas, caja…) salen del cuerpo.
## Nada encoge ni crece: cada pieza se desliza y gira hasta su sitio.
##
## Al terminar, el robot plegado se cambia por vehicle.res (heli.res): la MISMA figura horneada en
## una malla por tools/bake_vehicles.tscn. Si se toca una pose, una pieza o un modelo de estos
## chasis hay que volver a hornear; lo vigila la prueba "E8: … misma figura".
##
## Medidas en unidades de diseño sobre el suelo (y = 0), −Z al frente; ángulos en grados, lado
## derecho (el izquierdo se refleja). Los tramos [inicio, fin] van sobre el avance 0..1.

const SWAP: float = 0.86          # aquí el robot, ya quieto, se cambia por la malla horneada
const KIT_NAME: String = "VehicleKit"

## rig: [posición, cabeceo] · dive: cabeceo extra a mitad de camino · pose: pivote → [posición o
## null, giro, tramo] · pad: hombrera respecto del robot · guns: armas sobre el suelo · parts: pieza →
## [modelo, posición, giro, pivote de salida, desplazamiento, giro de salida, tramo] · wheels: igual.
## live (E9): armas del robot que siguen vivas en el vehículo, fuera de la malla horneada: nodo →
## [bocas "origen:nombre", topes de guiñada (+ = izquierda), topes de cabeceo, grados/s, recorrido del riel (opcional)].
## turret: torreta de 360° para las armas de 'guns' (centro sobre el suelo).
const SPECS: Dictionary = {
	&"titan_v": {"vehicle": {
		"rig": [Vector3(0, -2.55, -1.75), 0.0], "dive": -34.0,
		"pose": {
			"Pelvis": [Vector3(0, 4.35, 1.0), Vector3.ZERO, Vector2(0.12, 0.5)],
			"Hip": [Vector3(0.98, -0.45, 0.3), Vector3(-90, 0, 0), Vector2(0.12, 0.52)],
			"Knee": [Vector3(0, -1.75, 0), Vector3.ZERO, Vector2(0.2, 0.56)],
			"Ankle": [null, Vector3(64, 0, 0), Vector2(0.3, 0.6)],
			"Skirt": [null, Vector3(-82, 0, 0), Vector2(0.1, 0.4)],
			"Shoulder": [Vector3(1.32, 1.72, 0.95), Vector3(-90, 0, 0), Vector2(0.08, 0.5)],
			"Elbow": [null, Vector3.ZERO, Vector2(0.1, 0.45)],
			"Neck": [Vector3(0, 1.25, 0.1), Vector3.ZERO, Vector2(0.04, 0.34)],
		},
		"pad": [Vector3(0.28, -0.62, -0.95), Vector3.ZERO, Vector2(0.24, 0.6)],
		"turret": Vector3(0, 4.72, 3.4),
		"guns": {"L": [Vector3(-0.5, 4.72, 3.6), Vector3(90, 0, 0)], "R": [Vector3(0.5, 4.72, 3.3), Vector3(90, 0, 0)]},
		"parts": [
			["kit_wall_l", Vector3(2.0, 1.72, 2.9), Vector3.ZERO, "Knee", Vector3(0.15, -0.4, 0.1), Vector3(90, 0, 0), Vector2(0.4, 0.78), 90.0],
			["kit_roof_l", Vector3(1.86, 3.95, 2.9), Vector3.ZERO, "Backpack", Vector3(0.5, -0.4, 0.2), Vector3(-70, 0, 0), Vector2(0.5, 0.84), -110.0],
			["kit_door", Vector3(0, 1.75, 5.2), Vector3.ZERO, "Ankle_R", Vector3(-0.98, 0.3, 0), Vector3(90, 0, 0), Vector2(0.54, 0.84), 0.0],
			["kit_fender_l", Vector3(2.05, 0.95, -1.15), Vector3.ZERO, "Hip", Vector3(0.2, 0.2, 0), Vector3.ZERO, Vector2(0.44, 0.76), 0.0],
		],
		"wheels": [
			["0", "kit_wheel", Vector3(2.02, 0.86, -1.15), "Hip", Vector3(0.0, -0.2, 0.0), Vector2(0.34, 0.7)],
			["1", "kit_wheel", Vector3(2.02, 0.86, 2.75), "Knee", Vector3(0.0, -0.3, 0.0), Vector2(0.38, 0.74)],
			["2", "kit_wheel", Vector3(2.02, 0.86, 4.55), "Ankle", Vector3(0.0, 0.3, 0.0), Vector2(0.42, 0.78)],
		],
		"fx": Vector3(1.0, 1.0, 5.5)}},
	&"titan01": {"vehicle": {
		"rig": [Vector3(0, -2.3, -1.2), 0.0], "dive": -34.0,
		"pose": {
			"Pelvis": [Vector3(0, 4.3, 0.95), Vector3.ZERO, Vector2(0.12, 0.5)],
			"Hip": [Vector3(0.98, -0.6, 0.2), Vector3(-90, 0, 0), Vector2(0.12, 0.52)],
			"Knee": [Vector3(0, -1.6, 0), Vector3.ZERO, Vector2(0.2, 0.56)],
			"Ankle": [null, Vector3(64, 0, 0), Vector2(0.3, 0.6)],
			"Skirt": [null, Vector3(-82, 0, 0), Vector2(0.1, 0.4)],
			"Shoulder": [Vector3(2.62, 1.55, 0.35), Vector3(90, 0, 0), Vector2(0.14, 0.56)],
			"Elbow": [null, Vector3.ZERO, Vector2(0.1, 0.45)],
			"Neck": [Vector3(0, 3.0, 0.25), Vector3.ZERO, Vector2(0.1, 0.4)],
		},
		"pad": [Vector3(0.05, 0.1, 0.55), Vector3.ZERO, Vector2(0.24, 0.6)],
		"guns": {},
		"live": {
			"WeaponMount_L": ["Muzzle_Secondary:JetMuzzle_Cannon", Vector2(-14, 14), Vector2(-14, 16), 120.0],
			"WeaponMount_R": ["Muzzle_Primary:JetMuzzle_Arm", Vector2(-14, 14), Vector2(-14, 16), 120.0],
			"ShoulderTurret_L": ["ShoulderMuzzle_L1:JetMuzzle_L ShoulderMuzzle_L2:JetMuzzle_L2 ShoulderMuzzle_L3:JetMuzzle_L3", Vector2(-40, 175), Vector2(-6, 48), 150.0],
			"ShoulderTurret_R": ["ShoulderMuzzle_R1:JetMuzzle_R ShoulderMuzzle_R2:JetMuzzle_R2 ShoulderMuzzle_R3:JetMuzzle_R3", Vector2(-175, 40), Vector2(-6, 48), 150.0],
		},
		"parts": [
			["kit_track_l", Vector3(2.72, 0, 0.75), Vector3.ZERO, "Knee", Vector3(-0.2, -0.2, 0.0), Vector3(90, 0, 0), Vector2(0.32, 0.76), 0.0],
			["kit_stern", Vector3(0, 2.75, 1.7), Vector3.ZERO, "Backpack", Vector3(0, -1.2, 0.2), Vector3(-90, 0, 0), Vector2(0.44, 0.82), 0.0],
		],
		"wheels": [
			["0", "kit_wheel", Vector3(3.0, 0.62, -2.0), "Knee", Vector3.ZERO, Vector2(0.32, 0.76)],
			["1", "kit_wheel", Vector3(3.0, 0.62, -0.65), "Knee", Vector3.ZERO, Vector2(0.32, 0.76)],
			["2", "kit_wheel", Vector3(3.0, 0.62, 0.7), "Knee", Vector3.ZERO, Vector2(0.32, 0.76)],
			["3", "kit_wheel", Vector3(3.0, 0.62, 2.05), "Knee", Vector3.ZERO, Vector2(0.32, 0.76)],
			["4", "kit_wheel", Vector3(3.0, 0.62, 3.4), "Knee", Vector3.ZERO, Vector2(0.32, 0.76)],
		],
		"fx": Vector3(1.05, 1.9, 6.0)}},
	&"m9_valkyr": {"vehicle": {
		"rig": [Vector3(0, -2.75, -0.7), 0.0], "dive": -34.0,
		"pose": {
			"Hip": [Vector3(0.8, 0.3, 0.7), Vector3(-90, 0, 0), Vector2(0.12, 0.52)],
			"Knee": [null, Vector3(0, 0, 0), Vector2(0.2, 0.56)],
			"Ankle": [null, Vector3(64, 0, 0), Vector2(0.3, 0.6)],
			"Skirt": [null, Vector3(-82, 0, 0), Vector2(0.1, 0.4)],
			"Shoulder": [Vector3(2.0, 1.35, 0.55), Vector3(78, 0, 0), Vector2(0.14, 0.56)],
			"Elbow": [null, Vector3(12, 0, 0), Vector2(0.1, 0.45)],
			"Neck": [Vector3(0, 2.0, 0.0), Vector3.ZERO, Vector2(0.04, 0.34)],
		},
		"pad": [Vector3(0, 0, 0.25), Vector3.ZERO, Vector2(0.24, 0.6)],
		"guns": {},
		"live": {
			"WeaponMount_L": ["Muzzle_PrimaryB:JetMuzzle_L", Vector2(-20, 35), Vector2(-14, 22), 200.0],
			"WeaponMount_R": ["Muzzle_Primary:JetMuzzle_R", Vector2(-35, 20), Vector2(-14, 22), 200.0],
			"ArtilleryYoke": ["Muzzle_Secondary:JetMuzzle_Cannon", Vector2(-150, 150), Vector2(-6, 45), 130.0],
		},
		"parts": [
			["kit_bumper", Vector3(0, 1.25, -1.75), Vector3.ZERO, "Pelvis", Vector3(0, 0.2, 0.2), Vector3(-90, 0, 0), Vector2(0.4, 0.76), 0.0],
			["kit_bed", Vector3(0, 1.75, 2.9), Vector3.ZERO, "Backpack", Vector3(0, -0.8, -0.2), Vector3(-90, 0, 0), Vector2(0.46, 0.82), 0.0],
			["kit_fender_l", Vector3(2.15, 1.08, -1.15), Vector3.ZERO, "Hip", Vector3.ZERO, Vector3.ZERO, Vector2(0.42, 0.78), 0.0],
			["kit_fender_l", Vector3(2.15, 1.08, 3.25), Vector3.ZERO, "Knee", Vector3.ZERO, Vector3.ZERO, Vector2(0.42, 0.78), 0.0],
		],
		"wheels": [
			["F", "kit_wheel", Vector3(2.2, 1.08, -1.15), "Hip", Vector3.ZERO, Vector2(0.34, 0.72)],
			["B", "kit_wheel", Vector3(2.2, 1.08, 3.25), "Knee", Vector3(0, -0.6, 0), Vector2(0.38, 0.76)],
		],
		"fx": Vector3(0.8, 1.2, 4.9)},
		"heli": {
		"rig": [Vector3(0, 3.4, 4.1), -90.0], "dive": 0.0,
		"pose": {
			"Hip": [Vector3(0.62, -0.2, 0.0), Vector3(0, 0, -3), Vector2(0.12, 0.52)],
			"Knee": [null, Vector3.ZERO, Vector2(0.2, 0.56)],
			"Ankle": [null, Vector3(-70, 0, 0), Vector2(0.3, 0.6)],
			"Skirt": [null, Vector3(6, 0, 0), Vector2(0.1, 0.4)],
			"Shoulder": [Vector3(1.65, 1.35, 0.1), Vector3(0, 0, 90), Vector2(0.14, 0.56)],
			"Elbow": [null, Vector3(0, 0, 90), Vector2(0.2, 0.6)],
			"Neck": [Vector3(0, 1.9, 0.2), Vector3(40, 0, 0), Vector2(0.04, 0.34)],
		},
		"pad": [Vector3(-0.1, 0.1, 0.0), Vector3(0, 0, 0), Vector2(0.24, 0.6)],
		"guns": {},
		"live": {
			"WeaponMount_L": ["Muzzle_PrimaryB:HeliMuzzle_L", Vector2(-20, 35), Vector2(-55, 25), 200.0],
			"WeaponMount_R": ["Muzzle_Primary:HeliMuzzle_R", Vector2(-35, 20), Vector2(-55, 25), 200.0],
			"ArtilleryYoke": ["Muzzle_Secondary:HeliMuzzle_Cannon", Vector2(-14, 14), Vector2(-45, 25), 130.0],
			"MissilePod": ["SalvoOrigin:HeliSalvoOrigin", Vector2(0, 0), Vector2(-92, -50), 160.0, Vector3(-0.7, -1.5, -0.3)],   # plegado mira al suelo: gira al frente
		},
		"parts": [
			["kit_canopy", Vector3(0, 3.4, -2.6), Vector3.ZERO, "Spine", Vector3(0, 1.2, 0.2), Vector3(90, 0, 0), Vector2(0.4, 0.78), 0.0],
			["kit_tail", Vector3(0, 3.35, 3.9), Vector3.ZERO, "Pelvis", Vector3(0, -0.6, 0), Vector3(90, 0, 0), Vector2(0.42, 0.8), 0.0],
			["kit_skid_l", Vector3(1.3, 1.35, -0.2), Vector3.ZERO, "Pelvis", Vector3(0.5, 0, 0), Vector3(90, 0, 0), Vector2(0.44, 0.8), 0.0],
		],
		"wheels": [],
		"fx": Vector3(0.6, 3.4, 4.4)}},
	&"sr5": {"vehicle": {
		"rig": [Vector3(0, -0.27, 3.6), -50.0], "dive": 0.0,
		"pose": {
			"Hip": [Vector3(0.62, -0.2, 0.0), Vector3(-25, 0, 0), Vector2(0.12, 0.52)],
			"Knee": [null, Vector3(25, 0, 0), Vector2(0.2, 0.56)],
			"Ankle": [null, Vector3(-40, 0, 0), Vector2(0.3, 0.6)],
			"Skirt": [null, Vector3(10, 0, 0), Vector2(0.1, 0.4)],
			"Shoulder": [Vector3(0.98, 1.8, 0.0), Vector3(85, 0, 0), Vector2(0.14, 0.56)],
			"Elbow": [null, Vector3(-5, 0, 0), Vector2(0.1, 0.45)],
			"Neck": [Vector3(0, 1.75, -0.1), Vector3(50, 0, 0), Vector2(0.04, 0.34)],
			"Backpack": [Vector3(0, 1.1, 0.95), Vector3(112, 0, 0), Vector2(0.2, 0.6)],
		},
		"pad": [Vector3(-0.1, -0.25, 0.1), Vector3(112, 0, 0), Vector2(0.24, 0.6)],
		"guns": {"L": [Vector3(-0.85, 3.45, -0.5), Vector3(90, 0, 0)], "R": [Vector3(0.85, 3.45, -0.5), Vector3(90, 0, 0)]},
		"parts": [
			["kit_cowl", Vector3(0, 3.7, -1.7), Vector3.ZERO, "Spine", Vector3(0, 1.4, 0.0), Vector3(50, 0, 0), Vector2(0.4, 0.78), 0.0],
			["kit_seat", Vector3(0, 2.7, 1.0), Vector3.ZERO, "Backpack", Vector3(0, -0.6, 0), Vector3(-90, 0, 0), Vector2(0.42, 0.8), 0.0],
			["kit_fork_l", Vector3(0.52, 1.25, -2.7), Vector3.ZERO, "Elbow", Vector3(0, -0.6, 0), Vector3(0, 0, 0), Vector2(0.4, 0.76), 0.0],
			["kit_swing_l", Vector3(0.62, 1.32, 3.7), Vector3.ZERO, "Knee", Vector3(0, -0.6, 0), Vector3(0, 0, 0), Vector2(0.4, 0.76), 0.0],
		],
		"wheels": [
			["F", "kit_wheel_f", Vector3(0, 1.25, -2.7), "Backpack", Vector3(0, -0.3, 0.2), Vector2(0.3, 0.76)],
			["B", "kit_wheel_b", Vector3(0, 1.32, 3.7), "Pelvis", Vector3(0, 0, 0.3), Vector2(0.3, 0.72)],
		],
		"fx": Vector3(0.3, 2.9, 3.8)}},
	&"ignis01": {"vehicle": {
		"rig": [Vector3(0, 3.6, 4.0), -90.0], "dive": 0.0,
		"pose": {
			"Hip": [Vector3(0.8, 0.0, -0.1), Vector3(118, 0, 0), Vector2(0.12, 0.52)],
			"Knee": [null, Vector3(-150, 0, 0), Vector2(0.2, 0.56)],
			"Ankle": [null, Vector3(-60, 0, 0), Vector2(0.3, 0.6)],
			"Skirt": [null, Vector3(90, 0, 0), Vector2(0.1, 0.4)],
			"Shoulder": [Vector3(1.45, 1.9, -0.2), Vector3(150, 0, -10), Vector2(0.14, 0.56)],
			"Elbow": [null, Vector3(20, 0, 0), Vector2(0.1, 0.45)],
			"Neck": [Vector3(0, 2.2, 0.1), Vector3(60, 0, 0), Vector2(0.04, 0.34)],
			"Backpack": [Vector3(0, 0.9, 0.95), Vector3(84, 0, 0), Vector2(0.2, 0.6)],
		},
		"pad": [Vector3(0, 0, 0.2), Vector3(90, 0, 0), Vector2(0.24, 0.6)],
		"guns": {"L": [Vector3(-2.4, 3.5, -1.7), Vector3(90, 0, 0)], "R": [Vector3(2.4, 3.5, -1.7), Vector3(90, 0, 0)]},
		"parts": [
			["kit_shell_a", Vector3(0, 3.1, -1.5), Vector3.ZERO, "Backpack", Vector3(0, 0.2, -0.6), Vector3(90, 0, 0), Vector2(0.4, 0.74), 0.0],
			["kit_shell_b", Vector3(0, 3.1, -0.3), Vector3.ZERO, "Backpack", Vector3(0, 0, -0.6), Vector3(90, 0, 0), Vector2(0.45, 0.79), 0.0],
			["kit_shell_c", Vector3(0, 3.1, 1.0), Vector3.ZERO, "Backpack", Vector3(0, -0.2, -0.6), Vector3(90, 0, 0), Vector2(0.5, 0.84), 0.0],
			["kit_tailfire_l", Vector3(0.8, 3.4, 2.4), Vector3.ZERO, "Pelvis", Vector3(0, 0, 0.2), Vector3(90, 0, 0), Vector2(0.48, 0.82), 0.0],
		],
		"wheels": [],
		"fx": Vector3(0.8, 3.4, 3.3)}},
}

var id: StringName
var rig: Node3D
var robot_form: Node3D
var forms: Dictionary = {}        # "vehicle"/"heli" → datos preparados
var _rest: Dictionary = {}        # Node3D → Transform3D
var _kit: Node3D
var _scale: float = 1.0
var _parts: Array[Dictionary] = []
var _pads: Array[Node3D] = []
var _mounts: Array[Node3D] = []

static func has_spec(chassis_id: StringName) -> bool:
	return SPECS.has(chassis_id)

static func baked_path(model_set: StringName, form: String) -> String:
	return "%s%s/%s.res" % [ModelLibrary.ROOT, model_set, form]

static func seg(p: float, ph: Vector2) -> float:
	return TransformFold.snap(p, ph)

static func xf(pos: Vector3, deg: Vector3) -> Transform3D:
	return Transform3D(Basis.from_euler(deg * (PI / 180.0)), pos)

static func flip(t: Transform3D) -> Transform3D:
	var m := Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3.ZERO)
	return m * t * m

## Cuelga las piezas de vehículo junto a RobotForm (nodo propio, no cuentan como robot), ocultas. mats = materiales por rol del chasis.
static func attach_kit(visual: Node3D, data: ChassisData, mats: Dictionary) -> bool:
	if not has_spec(data.id):
		return false
	var spec: Dictionary = SPECS[data.id]
	var form := visual.get_node("RobotForm") as Node3D
	for fname: String in spec:
		for e: Array in (spec[fname].parts as Array) + (spec[fname].wheels as Array):
			if not ModelLibrary.has_model(ModelLibrary.slot_path(data.model_set, _model_of(e))):
				return false
	var kit := Node3D.new()
	kit.name = KIT_NAME
	kit.scale = (form.get_node("Rig") as Node3D).scale
	visual.add_child(kit)
	for fname: String in spec:
		var i: int = 0
		for e: Array in spec[fname].parts:
			for s: String in (["L", "R"] if String(e[0]).ends_with("_l") else [""]):
				_add(kit, "%s_P%d%s" % [fname, i, s], data, e[0], mats, s == "R")
			i += 1
		for e: Array in spec[fname].wheels:
			for s: String in (["L", "R"] if absf((e[2] as Vector3).x) > 0.01 else [""]):
				_add(kit, "%s_W%s%s" % [fname, e[0], s], data, e[1], mats, false)
	visual.set_meta(&"morph", data.id)
	return true

static func _model_of(e: Array) -> String:
	return e[0] if String(e[0]).begins_with("kit_") else e[1]

static func _add(kit: Node3D, n: String, data: ChassisData, slot: String, mats: Dictionary, mirrored: bool) -> void:
	var node := Node3D.new()
	node.name = n
	node.visible = false
	kit.add_child(node)
	var path: String = ModelLibrary.slot_path(data.model_set, slot)
	var model := ModelLibrary.instantiate_visual(path, mats)
	MeshMerge.unify_model(model, mats["hull"], path, _zone(n))
	if mirrored:
		model.scale = Vector3(-1, 1, 1)
	node.add_child(model)

## Zona de daño de cada pieza de vehículo: ruedas y paneles son "piernas"; lo central, "núcleo".
static func _zone(n: String) -> int:
	return 5 if n.ends_with("L") else (6 if n.ends_with("R") else 2)

static func create(visual: Node3D) -> VehicleMorph:
	if visual == null or not visual.has_meta(&"morph"):
		return null
	var m := VehicleMorph.new()
	m.id = visual.get_meta(&"morph")
	m.robot_form = visual.get_node("RobotForm") as Node3D
	m.rig = m.robot_form.get_node("Rig") as Node3D
	m._kit = visual.get_node(KIT_NAME) as Node3D
	m._scale = m._kit.scale.x
	m._rest[m.rig] = m.rig.transform
	for s: String in ["L", "R"]:
		var sh := m.rig.find_child("Shoulder_" + s, true, false) as Node3D
		m._pads.append(sh.find_child("Plate_pauldron", true, false) as Node3D)
		m._mounts.append(m.rig.find_child("WeaponMount_" + s, true, false) as Node3D)
	for n: Node3D in m._pads + m._mounts:
		if n != null:
			m._rest[n] = n.transform
	for fname: String in SPECS[m.id]:
		m._bind(fname, SPECS[m.id][fname])
	return m

func _bind(fname: String, spec: Dictionary) -> void:
	var f: Dictionary = {"spec": spec, "pose": [], "parts": []}
	for pn: String in spec.pose:
		var e: Array = spec.pose[pn]
		var single := rig.find_child(pn, true, false) as Node3D
		for s: String in ([""] if single != null else ["L", "R"]):
			var node: Node3D = single if single != null else rig.find_child(pn + "_" + s, true, false) as Node3D
			if node == null:
				continue
			if not _rest.has(node):
				_rest[node] = node.transform
			var rest: Transform3D = _rest[node]
			var k: float = -1.0 if s == "L" else 1.0
			var pos: Vector3 = Vector3(e[0].x * k, e[0].y, e[0].z) if e[0] != null else rest.origin
			var deg: Vector3 = Vector3(e[1].x, e[1].y * k, e[1].z * k)
			(f.pose as Array).append([node, Transform3D(Basis.from_euler(deg * (PI / 180.0)).scaled_local(rest.basis.get_scale()), pos), e[2], pn])
	var i: int = 0
	for e: Array in spec.parts:
		for s: String in (["L", "R"] if String(e[0]).ends_with("_l") else [""]):
			var from: String = e[3] if s == "" or rig.find_child(e[3], true, false) != null else "%s_%s" % [e[3], s]
			var to: Transform3D = xf(e[1], e[2])
			var at: Transform3D = xf(e[4], e[5])
			(f.parts as Array).append({"node": _kit.get_node("%s_P%d%s" % [fname, i, s]), "from": rig.find_child(from, true, false),
				"to": flip(to) if s == "L" else to, "at": flip(at) if s == "L" else at, "ph": e[6], "swing": float(e[7]) * (-1.0 if s == "L" else 1.0)})
		i += 1
	for e: Array in spec.wheels:
		for s: String in (["L", "R"] if absf((e[2] as Vector3).x) > 0.01 else [""]):
			var from: String = e[3] if s == "" or rig.find_child(e[3], true, false) != null else "%s_%s" % [e[3], s]
			var to: Transform3D = xf(e[2], Vector3.ZERO)
			var at: Transform3D = xf(e[4], Vector3.ZERO)
			(f.parts as Array).append({"node": _kit.get_node("%s_W%s%s" % [fname, e[0], s]), "from": rig.find_child(from, true, false),
				"to": flip(to) if s == "L" else to, "at": flip(at) if s == "L" else at, "ph": e[5], "swing": 0.0})
	forms[fname] = f

## p = avance hacia el vehículo, g = hacia el helicóptero (M-9). free_arms: el brazo lo mueve la espada.
func apply(p: float, g: float, free_arms: bool) -> void:
	for n: Node3D in _rest:
		if not (free_arms and String(n.name).begins_with("Shoulder")) and not (free_arms and String(n.name).begins_with("Elbow")):
			n.transform = _rest[n]
	_kit.transform = robot_form.transform * Transform3D(Basis.from_scale(Vector3.ONE * _scale), Vector3.ZERO)
	_kit.visible = p < TransformFold.SWAP_ROBOT_OFF and g < TransformFold.SWAP_ROBOT_OFF
	_apply_form("vehicle", p, free_arms)
	if forms.has("heli"):
		_apply_form("heli", g, free_arms)

func _apply_form(fname: String, p: float, free_arms: bool) -> void:
	var f: Dictionary = forms[fname]
	var spec: Dictionary = f.spec
	if p <= 0.0:
		for d: Dictionary in f.parts:
			(d.node as Node3D).visible = false
		return
	var open: float = TransformFold.gap(p)
	# Cuerpo: se inclina hacia delante mientras las piernas pasan atrás y luego se asienta.
	var wr: float = seg(p, Vector2(0.1, 0.62))
	var a: Transform3D = rig.transform
	var pitch: float = float(spec.rig[1]) * wr + float(spec.dive) * sin(PI * clampf((p - 0.1) / 0.72, 0.0, 1.0))
	var hop: float = 0.55 * sin(PI * clampf(p / 0.5, 0.0, 1.0))   # toma impulso: las piernas pasan sin rozar el suelo
	rig.transform = Transform3D(a.basis * Basis(Vector3.RIGHT, deg_to_rad(pitch)),
		a.origin.lerp((spec.rig[0] as Vector3) * _scale, wr) + Vector3(0.0, hop, 0.0))
	for e: Array in f.pose:
		var n: Node3D = e[0]
		var pn: String = e[3]
		if free_arms and (pn == "Shoulder" or pn == "Elbow"):
			continue
		var t: Transform3D = _blend(n.transform, e[1], seg(p, e[2]))
		var side: float = -1.0 if String(n.name).ends_with("L") else 1.0
		match pn:
			"Hip": t.origin += Vector3(side * 0.22, -0.12, 0.0) * open
			"Knee": t.origin.y -= 0.42 * open
			"Ankle": t.origin.y -= 0.26 * open
			"Shoulder": t.origin += Vector3(side * 0.6, 0.15, 0.0) * open
			"Elbow": t.origin.y -= 0.3 * open
			"Neck": t.origin.y += 0.3 * open
		n.transform = t
	_apply_pads(spec, p)
	_apply_guns(spec, p, free_arms)
	# Piezas de vehículo: nacen dentro del cuerpo, salen, giran en su bisagra y encajan.
	var inv := Transform3D(Basis.from_scale(Vector3.ONE / _scale), Vector3.ZERO)
	for d: Dictionary in f.parts:
		var node: Node3D = d.node
		var ph: Vector2 = d.ph
		var w: float = seg(p, ph)
		node.visible = p > ph.x
		if not node.visible:
			continue
		var from: Transform3D = inv * ModelLibrary.xform_to(d.from, robot_form) * (d.at as Transform3D)
		var to: Transform3D = d.to
		if float(d.swing) != 0.0:   # paneles: primero corren a su sitio y luego se abaten
			to = to * Transform3D(Basis(Vector3.BACK, deg_to_rad(float(d.swing)) * (1.0 - smoothstep(lerpf(ph.x, ph.y, 0.55), ph.y, p))), Vector3.ZERO)
			w = seg(p, Vector2(ph.x, lerpf(ph.x, ph.y, 0.7)))
		node.transform = _blend(from.orthonormalized(), to, w)

static func _blend(a: Transform3D, b: Transform3D, w: float) -> Transform3D:
	var sa: Vector3 = a.basis.get_scale()
	var sb: Vector3 = b.basis.get_scale()
	var q: Quaternion = a.basis.orthonormalized().get_rotation_quaternion().slerp(b.basis.orthonormalized().get_rotation_quaternion(), w)
	return Transform3D(Basis(q).scaled_local(sa.lerp(sb, w)), a.origin.lerp(b.origin, w))

## Hombreras: se quedan derechas (o giran lo suyo) aunque el brazo se tumbe.
func _apply_pads(spec: Dictionary, p: float) -> void:
	var w: float = seg(p, spec.pad[2])
	for i: int in 2:
		var pad: Node3D = _pads[i]
		if pad == null:
			continue
		var want: Transform3D = xf(spec.pad[0], spec.pad[1])
		if i == 0:
			want = flip(want)
		var sh := rig.find_child("Shoulder_" + ("L" if i == 0 else "R"), true, false) as Node3D
		var local: Transform3D = Transform3D(sh.basis.orthonormalized().inverse(), Vector3.ZERO) * want
		var par: Transform3D = ModelLibrary.xform_to(pad.get_parent() as Node3D, sh)
		pad.transform = _blend(pad.transform, par.affine_inverse() * local * par, w)

## Armas de mano: pasan del puño a su soporte en el vehículo.
func _apply_guns(spec: Dictionary, p: float, free_arms: bool) -> void:
	if (spec.guns as Dictionary).is_empty() or free_arms:
		return
	var w: float = seg(p, Vector2(0.36, 0.8))
	for i: int in 2:
		var mount: Node3D = _mounts[i]
		var g: Array = spec.guns["L" if i == 0 else "R"]
		var par: Transform3D = Transform3D(Basis.from_scale(Vector3.ONE / _scale), Vector3.ZERO) * ModelLibrary.xform_to(mount.get_parent(), robot_form)
		mount.transform = _blend(mount.transform, par.affine_inverse() * xf(g[0], g[1]), w)

func reset() -> void:
	for n: Node3D in _rest:
		n.transform = _rest[n]
	for f: Dictionary in forms.values():
		for d: Dictionary in f.parts:
			(d.node as Node3D).visible = false
