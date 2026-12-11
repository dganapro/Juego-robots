class_name BuildManager
extends Node
## Build del jugador (hijo "Build" de cada mecha), estilo Gundam Breaker:
## 7 ranuras de piezas que caen al romper enemigos. Cada pieza aporta
## modificadores al StatBlock (vía MechaController.rebuild_modifiers) y,
## opcionalmente, un accesorio visual (escudo, lanzamisiles, alas...).
## Bucle: romper → recoger pieza → la build mejora → arrasar la siguiente oleada.
## Regla de equipado automático: se equipa si la ranura está vacía o la pieza es
## de rareza igual o mayor; si no, se recicla en barra de Burst (nunca se pierde valor).
## Etapa 4 · PESO Y CARGA: cada pieza suma masa y carga EN (LoadModel). Si equiparla
## dejaría el armado por encima del 110 % de peso o EN, se recicla en Burst y se avisa
## (part_overload_salvaged). La penalización por sobrecarga entra por contribute().

signal part_equipped(part: PartData, salvaged: bool)
signal build_changed(equipped: Dictionary)
## Estado de peso/carga recalculado (equipar, quitar, cambiar de chasis).
signal load_changed(state: Dictionary)
## Pieza que se habría equipado pero se recicló por peso/EN (> 110 %).
signal part_overload_salvaged(part: PartData, after: Dictionary)

const PARTS_DIR: String = "res://data/parts/"
const SALVAGE_BURST: float = 12.0

static var _catalog: Array[PartData] = []

var equipped: Dictionary = {}   # PartData.Slot → PartData
var _mecha: MechaController
var _attach_root: Node3D

static func catalog() -> Array[PartData]:
	if _catalog.is_empty():
		for f: String in ResourceLoader.list_directory(PARTS_DIR):
			if f.ends_with(".tres") or f.ends_with(".res"):
				var p := load(PARTS_DIR + f) as PartData
				if p != null:
					_catalog.append(p)
	return _catalog

## Sorteo ponderado; rarity_bias > 0 favorece piezas raras/épicas (brutos, rupturas).
static func random_part(rarity_bias: float = 0.0) -> PartData:
	var cat: Array[PartData] = catalog()
	if cat.is_empty():
		return null
	var total: float = 0.0
	var weights: PackedFloat32Array = []
	for p: PartData in cat:
		var w: float = p.weight * [1.0, 0.45 + rarity_bias, 0.15 + rarity_bias * 0.6][p.rarity]
		weights.append(w)
		total += w
	var r: float = randf() * total
	for i: int in cat.size():
		r -= weights[i]
		if r <= 0.0:
			return cat[i]
	return cat[cat.size() - 1]

func _ready() -> void:
	_mecha = get_parent() as MechaController
	_mecha.chassis_changed.connect(_on_chassis_changed)
	_emit_load.call_deferred()

## Otro chasis = otro límite de peso y capacidad EN: se recalculan modificadores.
func _on_chassis_changed(_d: ChassisData) -> void:
	_rebuild_attachments()
	_mecha.rebuild_modifiers()
	_emit_load()

## Peso y carga actuales (LoadModel.compute).
func load_state() -> Dictionary:
	return LoadModel.compute(_mecha.chassis, equipped.values())

## Estado si se equipara la pieza (para avisos Δpeso/ΔEN).
func load_preview(part: PartData) -> Dictionary:
	return LoadModel.preview(_mecha.chassis, equipped, part)

func _emit_load() -> void:
	load_changed.emit(load_state())

func part_in(slot: PartData.Slot) -> PartData:
	return equipped.get(slot) as PartData

## Ofrece una pieza recogida. Devuelve true si se equipó.
func offer(part: PartData) -> bool:
	if part == null:
		return false
	var cur: PartData = part_in(part.slot)
	if cur == null or (part.rarity >= cur.rarity and part.id != cur.id):
		var now: Dictionary = load_state()
		var after: Dictionary = load_preview(part)
		if not LoadModel.auto_equip_allowed(now, after):
			# Regla (b): no clavar al jugador con un mecha pesado en plena horda.
			_mecha.add_burst(SALVAGE_BURST * (1.0 + part.rarity))
			part_overload_salvaged.emit(part, after)
			part_equipped.emit(part, true)
			return false
		equip(part)
		return true
	_mecha.add_burst(SALVAGE_BURST * (1.0 + part.rarity))
	part_equipped.emit(part, true)
	return false

func equip(part: PartData) -> void:
	equipped[part.slot] = part
	_mecha.rebuild_modifiers()
	_rebuild_attachments()
	part_equipped.emit(part, false)
	build_changed.emit(equipped)
	_emit_load()

func unequip(slot: PartData.Slot) -> void:
	if equipped.erase(slot):
		_mecha.rebuild_modifiers()
		_rebuild_attachments()
		build_changed.emit(equipped)
		_emit_load()

## Aporta los modificadores de las piezas (lo llama MechaController.rebuild_modifiers).
## Claves con sufijo "%" → MULTIPLY; sin sufijo → ADD.
func contribute(stats: StatBlock) -> void:
	for slot: Variant in equipped:
		var part := equipped[slot] as PartData
		for k: Variant in part.stats:
			var key: String = String(k)
			var mul: bool = key.ends_with("%")
			stats.add_modifier(StringName(key.trim_suffix("%")), float(part.stats[k]), mul)
	# Penalización por peso / carga EN (multiplicadores que suman con los % de piezas).
	var mods: Dictionary = LoadModel.modifiers(load_state())
	for k: Variant in mods:
		var delta: float = float(mods[k])
		if LoadModel.SPEED_KEYS.has(StringName(k)) and delta < 0.0:
			# Suelo de velocidad: aunque otras fuentes resten, nunca < 60 % de la base.
			var existing: float = float(stats._mul.get(StringName(k), 0.0))
			delta = maxf(delta, -(1.0 - LoadModel.MIN_SPEED_FACTOR) - minf(existing, 0.0))
		stats.add_modifier(StringName(k), delta, true)

## Ids equipados (para guardar o sincronizar en red).
func to_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for slot: Variant in equipped:
		out.append((equipped[slot] as PartData).id)
	return out

func from_ids(ids: Array) -> void:
	equipped.clear()
	for p: PartData in catalog():
		if ids.has(p.id):
			equipped[p.slot] = p
	_mecha.rebuild_modifiers()
	_rebuild_attachments()
	build_changed.emit(equipped)
	_emit_load()

# =====================================================================
# Accesorios visuales (mallas biseladas compartidas, sin sombras si son pequeñas)
# =====================================================================
static var _mats: Dictionary = {}

## Accesorios con el MISMO shader de casco que el mecha (desgaste en biseles,
## paneles y costuras de energía), en caché por color: se leen como parte del
## Mobile Suit y no como cajas pegadas. Las partes "glow" son emisivas.
static func _mat(color: Color, glow: bool = false) -> Material:
	var key: String = "%s_%s" % [color.to_html(), glow]
	if _mats.has(key):
		return _mats[key]
	var m: Material
	if glow:
		var g := StandardMaterial3D.new()
		g.albedo_color = color.darkened(0.5)
		g.emission_enabled = true
		g.emission = color
		g.emission_energy_multiplier = 3.0
		m = g
	else:
		var h := ShaderMaterial.new()
		h.shader = load("res://art/mecha/mecha_hull.gdshader")
		h.set_shader_parameter(&"base_color", color)
		h.set_shader_parameter(&"metallic_value", 0.5)
		h.set_shader_parameter(&"roughness_value", 0.38)
		h.set_shader_parameter(&"wear", 0.4)
		h.set_shader_parameter(&"grime", 0.15)
		h.set_shader_parameter(&"energy_amount", 0.6)
		h.set_shader_parameter(&"energy_color", Color(0.5, 0.9, 1.0))
		m = h
	_mats[key] = m
	return m

func _rebuild_attachments() -> void:
	if _attach_root != null and is_instance_valid(_attach_root):
		_attach_root.name = "PartAttachments_old"  # libera el nombre ya (queue_free es diferido)
		_attach_root.queue_free()
	_attach_root = null
	var k: float = _mecha.chassis.height / 8.0 if _mecha.chassis else 1.0
	var made: Array[Node3D] = []
	for slot: Variant in equipped:
		var part := equipped[slot] as PartData
		# 1) Modelo .glb de la pieza, si existe; 2) si no, accesorio procedural.
		var glb: Array[Node3D] = _glb_pieces(part, k)
		if not glb.is_empty():
			made.append_array(glb)
			continue
		match part.attachment:
			PartData.Attachment.SHIELD:
				made.append(_piece(&"Elbow_R", Vector3(0.75, -0.9, 0.0) * k, [
					[Vector3(0.25, 2.6, 1.6) * k, Vector3.ZERO, part.tint, false],
					[Vector3(0.28, 0.5, 0.5) * k, Vector3(0.05, 0.6, 0.0) * k, Color(1.0, 0.8, 0.2), true]]))
			PartData.Attachment.MISSILE_POD:
				made.append(_piece(&"Spine", Vector3(-1.5, 2.4, 0.6) * k, [
					[Vector3(0.9, 0.8, 1.6) * k, Vector3.ZERO, part.tint, false],
					[Vector3(0.7, 0.6, 0.1) * k, Vector3(0.0, 0.0, -0.82) * k, Color(0.15, 0.15, 0.16), false]]))
			PartData.Attachment.WING_BINDER:
				for side: float in [-1.0, 1.0]:
					made.append(_piece(&"Spine", Vector3(1.2 * side, 2.2, 1.1) * k, [
						[Vector3(0.18, 3.2, 1.0) * k, Vector3(0.0, 0.6, 0.0) * k, part.tint, false],
						[Vector3(0.2, 2.2, 0.12) * k, Vector3(0.0, 0.5, 0.52) * k, Color(0.4, 0.9, 1.0), true]], Vector3(0.0, 0.0, -20.0 * side)))
			PartData.Attachment.THRUSTER_PACK:
				made.append(_piece(&"Spine", Vector3(0.0, 1.4, 1.2) * k, [
					[Vector3(1.6, 1.4, 0.7) * k, Vector3.ZERO, part.tint, false],
					[Vector3(0.45, 0.2, 0.45) * k, Vector3(-0.45, -0.75, 0.1) * k, Color(0.4, 0.85, 1.0), true],
					[Vector3(0.45, 0.2, 0.45) * k, Vector3(0.45, -0.75, 0.1) * k, Color(0.4, 0.85, 1.0), true]]))
			PartData.Attachment.SENSOR_FIN:
				made.append(_piece(&"Neck", Vector3(0.0, 0.9, -0.1) * k, [
					[Vector3(0.08, 0.9, 0.35) * k, Vector3(-0.35, 0.3, 0.0) * k, Color(1.0, 0.85, 0.25), false],
					[Vector3(0.08, 0.9, 0.35) * k, Vector3(0.35, 0.3, 0.0) * k, Color(1.0, 0.85, 0.25), false]], Vector3.ZERO))
			PartData.Attachment.SHOULDER_ARMOR:
				for side: StringName in [&"Shoulder_L", &"Shoulder_R"]:
					made.append(_piece(side, Vector3(0.0, 0.45, 0.0) * k, [
						[Vector3(1.5, 0.35, 1.5) * k, Vector3.ZERO, part.tint, false]]))
	if made.is_empty():
		return
	_attach_root = Node3D.new()  # marcador para poder borrar todo junto
	_attach_root.name = "PartAttachments"
	add_child(_attach_root)
	_attach_root.tree_exiting.connect(func() -> void:
		for n: Node3D in made:
			if is_instance_valid(n):
				n.queue_free())

## Accesorio desde .glb: materiales por rol → shader de casco con el tinte de la
## pieza; sin colisiones ni luces (ModelLibrary.sanitize); distancia de dibujo corta.
func _glb_pieces(part: PartData, k: float) -> Array[Node3D]:
	var out: Array[Node3D] = []
	if part.model_path == "" or not ModelLibrary.has_model(part.model_path):
		return out
	var roles: Dictionary = {"primary": _mat(part.tint), "secondary": _mat(part.tint.darkened(0.25)),
		"accent": _mat(Color(1.0, 0.8, 0.2)), "dark": _mat(Color(0.12, 0.13, 0.15)), "joint": _mat(Color(0.2, 0.21, 0.23)),
		"glow": _mat(Color(0.4, 0.9, 1.0), true)}
	var pivots: Array[StringName] = [part.socket if part.socket != &"" else &"Spine"]
	if part.mirror_pair:
		var s: String = String(pivots[0])
		if s.ends_with("_L"):
			pivots.append(StringName(s.trim_suffix("_L") + "_R"))
		elif s.ends_with("_R"):
			pivots.append(StringName(s.trim_suffix("_R") + "_L"))
	for i: int in pivots.size():
		var model := ModelLibrary.instantiate_visual(part.model_path, roles, ModelLibrary.VIS_RANGE_PART)
		if model == null:
			continue
		var parent: Node3D = _mecha.get_pivot(pivots[i])
		if parent == null:
			parent = _mecha.visual
		var root := Node3D.new()
		root.name = "Part_%s_%d" % [part.id, i]
		root.position = part.model_offset * k * (Vector3(-1, 1, 1) if i == 1 else Vector3.ONE)
		root.rotation_degrees = part.model_rotation_deg
		model.name = "Model_part"
		model.scale = Vector3.ONE * k * (Vector3(-1, 1, 1) if i == 1 else Vector3.ONE)
		root.add_child(model)
		parent.add_child(root)
		out.append(root)
	return out

func _piece(pivot: StringName, pos: Vector3, boxes: Array, rot_deg: Vector3 = Vector3.ZERO) -> Node3D:
	var root := Node3D.new()
	root.name = "Part_%s_%d" % [pivot, randi() % 100000]
	root.position = pos
	root.rotation_degrees = rot_deg
	var parent: Node3D = _mecha.get_pivot(pivot)
	if parent == null:
		parent = _mecha.visual
	parent.add_child(root)
	for b: Array in boxes:
		var mi := MeshInstance3D.new()
		mi.mesh = BevelMesh.box(b[0])
		mi.position = b[1]
		mi.material_override = _mat(b[2], b[3])
		if b[3] or (b[0] as Vector3).length() < 1.2:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	return root
