class_name ModelLibrary
extends RefCounted
## Carga de modelos externos (.glb/.gltf) modulares por pieza, con caché y limpieza.
##
## Estructura de carpetas (ver docs/MODELOS_GLB.md):
##   res://art/models/<model_set>/<slot>.glb      piezas de un chasis (p. ej. gv3/head.glb)
##   res://art/models/parts/<id>.glb              accesorios de PartData (model_path)
##
## Slots de robot → pivote del rig procedural al que se acoplan (el origen del .glb
## debe coincidir con el pivote; unidades de diseño de 8 m, +Y arriba, −Z al frente):
##   head→Neck · torso→Spine · pelvis→Pelvis · backpack→Backpack
##   upper_arm_l/r→Shoulder_L/R · forearm_l/r→Elbow_L/R
##   thigh_l/r→Hip_L/R · shin_l/r→Knee_L/R · foot_l/r→Ankle_L/R
##   skirt_l/r→Skirt_L/R (faldones con bisagra)
##   vehicle→JetForm/Airframe (forma vehículo completa)
##   wing_in_l→DeployWing_L/R · wing_out_l→TipWing_L/R · nose→FoldNose (E7, bajo Spine)
## Si falta la pieza "_r" pero existe la "_l", se reutiliza espejada (escala X −1).
##
## Sockets: nodos vacíos del .glb llamados "Socket_<Nombre>". Si el rig tiene un
## nodo <Nombre> (Muzzle_Primary, ThrusterFX_L, JetMuzzle_L, FootFX_L, WeaponMount_R…),
## se mueve a la posición del socket: armas y efectos salen del modelo nuevo.
##
## Materiales: si el nombre del material del .glb contiene un rol
## (primary, secondary, accent, dark, joint, glow, glass, tire, flame), se sustituye
## por el material COMPARTIDO de ese rol (mecha_hull.gdshader del chasis): mismo
## color de escuadrón, desgaste en biseles (COLOR.r del vértice) y cero materiales
## nuevos. Materiales sin rol se conservan tal cual.
##
## Limpieza: se eliminan colisiones, cuerpos físicos, luces, cámaras y animadores
## del .glb. La física sigue usando SOLO la cápsula del mecha (capas intactas) y las
## luces respetan los límites de web/móvil.

const ROOT: String = "res://art/models/"
const ROLES: PackedStringArray = ["primary", "secondary", "accent", "dark", "joint", "glow", "glass", "tire", "flame"]
const ROBOT_SLOTS: Dictionary = {
	"head": "Neck", "torso": "Spine", "pelvis": "Pelvis", "backpack": "Backpack",
	"upper_arm_l": "Shoulder_L", "upper_arm_r": "Shoulder_R", "forearm_l": "Elbow_L", "forearm_r": "Elbow_R",
	"thigh_l": "Hip_L", "thigh_r": "Hip_R", "shin_l": "Knee_L", "shin_r": "Knee_R",
	"foot_l": "Ankle_L", "foot_r": "Ankle_R",
	# E6: faldones y toberas articulados; artillería y caja de misiles del M-9.
	"skirt_l": "Skirt_L", "skirt_r": "Skirt_R", "nozzle_l": "Nozzle_L", "nozzle_r": "Nozzle_R",
	"artillery": "ArtilleryMount", "pod": "MissilePod",
}
const VEHICLE_SLOT: String = "vehicle"
## E7: piezas que solo se ven transformándose (alas en 2 tramos y proa). Si están las tres,
## el chasis se transforma con UN solo modelo (TransformFold.unified).
const FOLD_SLOTS: PackedStringArray = ["wing_in_l", "wing_out_l", "nose"]
## Distancia máxima de dibujo de las piezas (culling por distancia, además del frustum).
const VIS_RANGE_ROBOT: float = 220.0
const VIS_RANGE_PART: float = 140.0

## Interruptor global (calidad mínima o depuración: false = siempre procedural).
static var enabled: bool = true
static var _cache: Dictionary = {}      # ruta → PackedScene (o null si no existe)

static func slot_path(model_set: StringName, slot: String) -> String:
	return "%s%s/%s.glb" % [ROOT, model_set, slot]

## ¿Hay modelo para esta ruta? Recuerda las ausencias (sin tocar disco otra vez).
static func has_model(path: String) -> bool:
	if not enabled or path == "":
		return false
	if not _cache.has(path):
		_cache[path] = load(path) as PackedScene if ResourceLoader.exists(path) else null
	return _cache[path] != null

## Instancia un modelo solo-visual. role_materials: rol → Material compartido.
## Devuelve null si no existe (el llamador usa su fallback procedural).
static func instantiate_visual(path: String, role_materials: Dictionary = {}, vis_range: float = VIS_RANGE_ROBOT) -> Node3D:
	if not has_model(path):
		return null
	var inst := (_cache[path] as PackedScene).instantiate() as Node3D
	if inst == null:
		return null
	sanitize(inst, role_materials, vis_range)
	inst.set_meta(&"glb_path", path)
	return inst

## Deja el árbol solo con mallas y nodos vacíos (sockets). Público para las pruebas.
static func sanitize(root: Node, role_materials: Dictionary = {}, vis_range: float = VIS_RANGE_ROBOT) -> void:
	var doomed: Array[Node] = []
	for n: Node in root.find_children("*", "", true, false):
		if n is CollisionObject3D or n is CollisionShape3D or n is Light3D or n is Camera3D \
				or n is AnimationPlayer or n is AnimationTree or n is AudioStreamPlayer3D:
			doomed.append(n)
		elif n is MeshInstance3D:
			_setup_mesh(n as MeshInstance3D, role_materials, vis_range)
	for n: Node in doomed:
		if is_instance_valid(n) and n.get_parent() != null:
			# Si un cuerpo físico tiene mallas dentro, se conservan colgándolas de su padre.
			for c: Node in n.get_children():
				if c is MeshInstance3D or (c is Node3D and not (c is CollisionShape3D)):
					var t: Transform3D = (c as Node3D).transform
					n.remove_child(c)
					n.get_parent().add_child(c)
					(c as Node3D).transform = (n as Node3D).transform * t if n is Node3D else t
			n.get_parent().remove_child(n)
			n.free()

static func _setup_mesh(mi: MeshInstance3D, role_materials: Dictionary, vis_range: float) -> void:
	if mi.mesh == null:
		return
	if not role_materials.is_empty():
		for i: int in mi.mesh.get_surface_count():
			var src: Material = mi.get_active_material(i)
			var role: String = role_of(src)
			if role != "" and role_materials.has(role):
				mi.set_surface_override_material(i, role_materials[role])
	# Culling: distancia de dibujo con margen suave; las piezas pequeñas no
	# proyectan sombra (como en las piezas procedurales). Los LOD los genera el
	# importador de Godot (meshes/generate_lods) y los elige solo por distancia.
	mi.visibility_range_end = vis_range
	mi.visibility_range_end_margin = 12.0
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	var aabb: AABB = mi.mesh.get_aabb()
	var role0: String = role_of(mi.get_active_material(0)) if mi.mesh.get_surface_count() > 0 else ""
	if aabb.size.length() < 0.9 or role0 == "glow" or role0 == "glass":
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Rol según el nombre del material ("hull_primary", "M_Glow"…). "" si no tiene.
static func role_of(mat: Material) -> String:
	if mat == null:
		return ""
	var n: String = mat.resource_name.to_lower()
	for r: String in ROLES:
		if n.contains(r):
			return r
	return ""

## Sockets del modelo: "Socket_<Nombre>" → nodo.
static func sockets(root: Node) -> Dictionary:
	var out: Dictionary = {}
	for n: Node in root.find_children("Socket_*", "Node3D", true, false):
		out[String(n.name).trim_prefix("Socket_")] = n
	return out

## Transformación de 'node' relativa a 'ancestor' (sirve fuera del árbol de escena).
static func xform_to(node: Node3D, ancestor: Node) -> Transform3D:
	var t: Transform3D = Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != ancestor:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t

static func clear_cache() -> void:
	_cache.clear()
