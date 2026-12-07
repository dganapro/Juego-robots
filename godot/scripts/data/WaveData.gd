class_name WaveData
extends Resource
## Oleada: presupuesto de amenaza y mezcla de tipos de zombi.

@export var budget: int = 12
## Peso relativo de cada tipo (id de ZombieData → peso).
@export var mix: Dictionary = {&"runner": 1.0}
@export var spawn_interval: float = 0.6
@export var max_alive: int = 24
