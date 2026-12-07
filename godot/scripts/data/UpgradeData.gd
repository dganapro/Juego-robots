class_name UpgradeData
extends Resource
## Mejora con niveles. Cada nivel aplica 'value' a la estadística 'stat'.
## Para crear una mejora nueva basta con un .tres nuevo en res://data/upgrades/.

enum Category { CHASSIS, THRUSTERS, GUNS, SWORD }
enum Op { ADD, MULTIPLY }

@export var id: StringName = &""
@export var display_name: String = ""
@export var description: String = ""
@export var category: Category = Category.CHASSIS
## Pares estadística → valor por nivel. Ej: {"max_health": 0.15} con MULTIPLY = +15 % por nivel.
@export var effects: Dictionary = {}
@export var op: Op = Op.MULTIPLY
@export var max_level: int = 3
@export var weight: float = 1.0
