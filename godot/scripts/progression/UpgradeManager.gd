class_name UpgradeManager
extends Node
## Mejoras de UN jugador (hijo "Upgrades" de cada mecha). Lee res://data/upgrades/.
## Aplica los efectos como modificadores del StatBlock del mecha: se conservan
## al cambiar de chasis y se pueden sincronizar en red enviando solo los niveles.

signal upgrades_changed(levels: Dictionary)

var catalog: Array[UpgradeData] = []
var levels: Dictionary = {}   # id → nivel

var _mecha: MechaController

func _ready() -> void:
	_mecha = get_parent() as MechaController
	for f: String in ResourceLoader.list_directory("res://data/upgrades/"):
		if f.ends_with(".tres") or f.ends_with(".res"):
			var u := load("res://data/upgrades/" + f) as UpgradeData
			if u != null:
				catalog.append(u)

func level_of(id: StringName) -> int:
	return int(levels.get(id, 0))

## Sortea 'count' mejoras distintas que aún no estén al máximo (con peso).
func roll(count: int) -> Array:
	var pool: Array[UpgradeData] = []
	for u: UpgradeData in catalog:
		if level_of(u.id) < u.max_level:
			pool.append(u)
	var out: Array = []
	while out.size() < count and not pool.is_empty():
		var total: float = 0.0
		for u: UpgradeData in pool:
			total += u.weight
		var r: float = randf() * total
		for i: int in pool.size():
			r -= pool[i].weight
			if r <= 0.0:
				out.append(pool[i])
				pool.remove_at(i)
				break
	return out

func apply(u: UpgradeData) -> void:
	if level_of(u.id) >= u.max_level:
		return
	levels[u.id] = level_of(u.id) + 1
	_mecha.rebuild_modifiers()
	upgrades_changed.emit(levels)

## Aporta los modificadores de todas las mejoras (lo llama MechaController.rebuild_modifiers).
func contribute(stats: StatBlock) -> void:
	for u: UpgradeData in catalog:
		for i: int in level_of(u.id):
			for stat: Variant in u.effects:
				stats.add_modifier(StringName(stat), float(u.effects[stat]), u.op == UpgradeData.Op.MULTIPLY)

## Reconstruye los modificadores desde los niveles (p. ej. al recibirlos por red).
func set_levels(new_levels: Dictionary) -> void:
	levels = new_levels.duplicate()
	_mecha.rebuild_modifiers()
	upgrades_changed.emit(levels)
