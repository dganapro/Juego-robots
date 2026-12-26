class_name RunSave
extends RefCounted
## Partida guardada al superar cada oleada: si el navegador se cierra o se queda sin
## GPU, el hangar ofrece "CONTINUAR". Un solo archivo JSON en user:// (IndexedDB en web).

const PATH: String = "user://run.json"
const VERSION: int = 1

static func capture(director: WaveDirector, mecha: MechaController) -> Dictionary:
	var up := mecha.get_node_or_null("Upgrades") as UpgradeManager
	var build := mecha.get_node_or_null("Build") as BuildManager
	var levels: Dictionary = {}
	if up != null:
		for id: Variant in up.levels:
			levels[String(id)] = int(up.levels[id])
	var parts: Array = []
	if build != null:
		for id: StringName in build.to_ids():
			parts.append(String(id))
	return {"v": VERSION, "wave": director.wave, "score": director.score, "kills": director.kills,
		"chassis": mecha.chassis.resource_path if mecha.chassis != null else "", "upgrades": levels, "parts": parts,
		# Nivel ya ganado: lo que queda por continuar es Supervivencia.
		"level": director.level.number if director.level != null and director.phase != WaveDirector.Phase.VICTORY else 0,
		"time": director.combat_time}

static func save(run: Dictionary, path: String = PATH) -> bool:
	# Escribir aparte y renombrar: un corte a mitad no deja el guardado bueno a medias.
	var tmp: String = path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(run))
	f.close()
	return DirAccess.rename_absolute(tmp, path) == OK

## {} si no hay partida o el archivo no es válido.
static func read(path: String = PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var js := JSON.new()
	if js.parse(FileAccess.get_file_as_string(path)) != OK or not (js.data is Dictionary):
		return {}
	var run: Dictionary = js.data
	if int(run.get("v", 0)) != VERSION or int(run.get("wave", 0)) < 1:
		return {}
	if not (run.get("upgrades") is Dictionary) or not (run.get("parts") is Array):
		return {}
	return run

static func chassis_of(run: Dictionary) -> ChassisData:
	var p: String = String(run.get("chassis", ""))
	if not p.begins_with("res://data/chassis/") or not ResourceLoader.exists(p):
		return null
	return load(p) as ChassisData

## Devuelve mejoras, piezas y progreso (el chasis lo aplica antes el hangar).
static func restore(run: Dictionary, director: WaveDirector, mecha: MechaController) -> void:
	var up := mecha.get_node_or_null("Upgrades") as UpgradeManager
	if up != null:
		var levels: Dictionary = {}
		for u: UpgradeData in up.catalog:
			var n: int = int((run.upgrades as Dictionary).get(String(u.id), 0))
			if n > 0:
				levels[u.id] = mini(n, u.max_level)
		up.set_levels(levels)
	var build := mecha.get_node_or_null("Build") as BuildManager
	if build != null:
		var ids: Array = []
		for id: Variant in run.parts:
			ids.append(StringName(str(id)))
		build.from_ids(ids)
	mecha.health = mecha.max_health
	mecha.health_changed.emit(mecha.health, mecha.max_health)
	director.resume(int(run.wave), int(run.get("score", 0)), int(run.get("kills", 0)),
		LevelData.by_number(int(run.get("level", 0))), float(run.get("time", 0.0)))
