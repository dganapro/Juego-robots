class_name PilotProfile
extends RefCounted
## Progreso permanente del piloto (user://piloto.cfg): experiencia, piezas conocidas, kit de
## salida y pintura de cada robot. Aparte de la partida guardada: perder no borra nada.
##   · Cada pieza que se recoge en combate queda en el taller para siempre.
##   · El kit son las piezas con que se empieza una partida nueva; el nivel abre espacios.
##   · La pintura solo cambia colores.

const DEFAULT_PATH: String = "user://piloto.cfg"
const MAX_LEVEL: int = 20
## Nivel en que se abre cada espacio del kit.
const KIT_LEVELS: Array[int] = [2, 4, 7, 11]
const XP_WAVE: int = 60
const XP_WAVE_STEP: int = 15
const XP_KILL: int = 4
const XP_OBJECTIVE: int = 150
const XP_LEVEL: int = 500

## id, nombre, nivel, [primario, secundario, oscuro, acento, brillo]. Vacío = de fábrica.
const PAINTS: Array[Dictionary] = [
	{"id": "", "name": "De fábrica", "level": 1, "c": []},
	{"id": "arena", "name": "Arena del desierto", "level": 2, "c": [Color("b99a6b"), Color("7d6544"), Color("3a3026"), Color("e8e0cc"), Color("ffc46b")]},
	{"id": "artico", "name": "Ártico", "level": 3, "c": [Color("dfe8ee"), Color("8fa5b5"), Color("34434f"), Color("2f8fd6"), Color("8fe4ff")]},
	{"id": "bosque", "name": "Bosque", "level": 5, "c": [Color("56703f"), Color("384a2c"), Color("1d2518"), Color("d8b13a"), Color("b7ff7a")]},
	{"id": "medianoche", "name": "Medianoche", "level": 7, "c": [Color("232a4d"), Color("171c33"), Color("0d101d"), Color("7a4dff"), Color("b58cff")]},
	{"id": "rescate", "name": "Rescate", "level": 9, "c": [Color("e06a1c"), Color("f0ede4"), Color("2b2d31"), Color("1d57b8"), Color("8fe4ff")]},
	{"id": "coral", "name": "Coral", "level": 12, "c": [Color("d9455f"), Color("8f2740"), Color("2c1520"), Color("ffd9a8"), Color("ff9fc0")]},
	{"id": "oro", "name": "Leyenda", "level": 16, "c": [Color("d9a52e"), Color("8a6212"), Color("241a08"), Color("f7f1dc"), Color("fff0a0")]},
]

static var path: String = DEFAULT_PATH
static var _factory: Dictionary = {}   # id del chasis → colores originales

static func _read() -> ConfigFile:
	var cf := ConfigFile.new()
	cf.load(path)
	return cf

# --- experiencia ---
static func need(level: int) -> int:
	return 300 + 150 * (level - 1)

## {level, into, need} para una cantidad de experiencia.
static func rank(total: int) -> Dictionary:
	var lv: int = 1
	while lv < MAX_LEVEL and total >= need(lv):
		total -= need(lv)
		lv += 1
	return {"level": lv, "into": mini(total, need(lv)), "need": need(lv)}

static func xp() -> int:
	return int(_read().get_value("piloto", "xp", 0))

static func level() -> int:
	return int(rank(xp()).level)

## Suma experiencia. Devuelve lo que se abrió al subir de nivel (textos).
static func gain(amount: int) -> PackedStringArray:
	var cf := _read()
	var before: int = int(cf.get_value("piloto", "xp", 0))
	cf.set_value("piloto", "xp", before + maxi(amount, 0))
	cf.save(path)
	var out: PackedStringArray = []
	for lv: int in range(int(rank(before).level) + 1, int(rank(before + maxi(amount, 0)).level) + 1):
		out.append_array(unlocks_at(lv))
	return out

static func unlocks_at(lv: int) -> PackedStringArray:
	var out: PackedStringArray = []
	if KIT_LEVELS.has(lv):
		out.append("Espacio de kit %d" % (KIT_LEVELS.find(lv) + 1))
	for p: Dictionary in PAINTS:
		if int(p.level) == lv and p.id != "":
			out.append("Pintura %s" % p.name)
	return out

## Próxima recompensa: [nivel, textos]; [] al llegar al máximo.
static func next_unlock() -> Array:
	for lv: int in range(level() + 1, MAX_LEVEL + 1):
		var u: PackedStringArray = unlocks_at(lv)
		if not u.is_empty():
			return [lv, u]
	return []

# --- piezas y kit ---
static func owned() -> PackedStringArray:
	return PackedStringArray(_read().get_value("taller", "piezas", PackedStringArray()))

## true si es la primera vez que se consigue.
static func discover(id: StringName) -> bool:
	var cf := _read()
	var list := PackedStringArray(cf.get_value("taller", "piezas", PackedStringArray()))
	if list.has(String(id)):
		return false
	list.append(String(id))
	cf.set_value("taller", "piezas", list)
	cf.save(path)
	return true

static func kit_slots() -> int:
	var lv: int = level()
	var n: int = 0
	for l: int in KIT_LEVELS:
		n += 1 if lv >= l else 0
	return n

static func _part(id: String) -> PartData:
	for p: PartData in BuildManager.catalog():
		if String(p.id) == id:
			return p
	return null

static func kit() -> PackedStringArray:
	var have: PackedStringArray = owned()
	var out: PackedStringArray = []
	for id: String in PackedStringArray(_read().get_value("taller", "kit", PackedStringArray())):
		if have.has(id) and out.size() < kit_slots() and _part(id) != null:
			out.append(id)
	return out

## Pone o quita una pieza del kit. "" si quedó hecho; si no, por qué no se puede.
static func toggle_kit(id: String) -> String:
	var k: PackedStringArray = kit()
	var part: PartData = _part(id)
	if part == null or not owned().has(id):
		return "Aún no tienes esa pieza"
	if k.has(id):
		k.remove_at(k.find(id))
	else:
		# Una pieza por parte del cuerpo: la nueva reemplaza a la anterior.
		for other: String in k.duplicate():
			if _part(other).slot == part.slot:
				k.remove_at(k.find(other))
		if k.size() >= kit_slots():
			for l: int in KIT_LEVELS:
				if l > level():
					return "Kit completo · otro espacio en el nivel %d" % l
			return "Kit completo"
		k.append(id)
	var cf := _read()
	cf.set_value("taller", "kit", k)
	cf.save(path)
	return ""

## Equipa el kit al empezar una partida, sin pasarse del peso que aguanta el robot.
static func equip_kit(build: BuildManager) -> int:
	var ids: Array = []
	for id: String in kit():
		var part: PartData = _part(id)
		if LoadModel.auto_equip_allowed(build.load_state(), build.load_preview(part)):
			ids.append(StringName(id))
			build.from_ids(ids)
	return ids.size()

# --- pintura ---
static func paint_of(chassis: StringName) -> String:
	var id: String = String(_read().get_value("pintura", String(chassis), ""))
	for p: Dictionary in PAINTS:
		if p.id == id and level() >= int(p.level):
			return id
	return ""

static func set_paint(chassis: ChassisData, id: String) -> bool:
	for p: Dictionary in PAINTS:
		if p.id == id and level() >= int(p.level):
			var cf := _read()
			cf.set_value("pintura", String(chassis.id), id)
			cf.save(path)
			apply_paint(chassis)
			return true
	return false

## Cambia los colores del recurso en memoria: todo lo que construya este robot los usa.
static func apply_paint(c: ChassisData) -> void:
	if not _factory.has(c.id):
		_factory[c.id] = [c.color_primary, c.color_secondary, c.color_dark, c.color_accent, c.color_glow]
	var col: Array = _factory[c.id]
	var id: String = paint_of(c.id)
	for p: Dictionary in PAINTS:
		if p.id == id and not (p.c as Array).is_empty():
			col = p.c
	c.color_primary = col[0]
	c.color_secondary = col[1]
	c.color_dark = col[2]
	c.color_accent = col[3]
	c.color_glow = col[4]
