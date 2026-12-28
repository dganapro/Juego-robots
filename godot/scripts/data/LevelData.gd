class_name LevelData
extends Resource
## Nivel con final: oleadas 1..last_wave y pantalla de victoria (LevelResult).
## Sin nivel (null) la partida es Supervivencia: oleadas sin fin, como siempre.
## Los .tres los genera DataBuilder en res://data/levels/.

const DIR: String = "res://data/levels/"

@export var number: int = 1
@export var place: String = ""
## Al superar esta oleada se gana. Con 5, la última trae al Coloso (WaveDirector.BOSS_EVERY).
@export var last_wave: int = 5
## Muestra el tutorial en la oleada 1 (TutorialCoach) hasta que el jugador lo complete o lo salte.
@export var tutorial: bool = false
## Multiplica el presupuesto de amenaza de cada oleada (la 1 es el primer valor); sin dato, 1.
@export var budget_mult: PackedFloat32Array = []

## Objetivo de cada oleada (la 1 es el primer valor): "", "defend", "chase" o "beacons" (MissionDirector).
@export var missions: PackedStringArray = []

func budget_for(wave: int, base: int) -> int:
	return roundi(base * budget_mult[wave - 1]) if wave >= 1 and wave <= budget_mult.size() else base

func title() -> String:
	return "NIVEL %d" % number

## null si el número no existe (0 = Supervivencia).
static func by_number(n: int) -> LevelData:
	var path: String = DIR + "level_%02d.tres" % n
	return load(path) as LevelData if n > 0 and ResourceLoader.exists(path) else null
