class_name StatBlock
extends RefCounted
## Estadísticas = base (del chasis) con modificadores (mejoras).
## valor = (base + suma de ADD) × (1 + suma de MULTIPLY)

var base: Dictionary = {}
var _add: Dictionary = {}
var _mul: Dictionary = {}

func set_base(values: Dictionary) -> void:
	base = values.duplicate()

func clear_modifiers() -> void:
	_add.clear()
	_mul.clear()

func add_modifier(stat: StringName, value: float, multiply: bool) -> void:
	var d: Dictionary = _mul if multiply else _add
	d[stat] = float(d.get(stat, 0.0)) + value

func value(stat: StringName, fallback: float = 0.0) -> float:
	var b: float = float(base.get(stat, fallback))
	return (b + float(_add.get(stat, 0.0))) * (1.0 + float(_mul.get(stat, 0.0)))

func keys() -> Array:
	var all: Dictionary = base.duplicate()
	for k: Variant in _add:
		all[k] = true
	for k: Variant in _mul:
		all[k] = true
	return all.keys()
