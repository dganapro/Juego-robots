class_name LevelProgress
extends RefCounted
## Progreso permanente de niveles, en el mismo archivo del récord (user://progress.cfg).
## Es aparte de RunSave: empezar o perder una partida nunca lo borra.

static var path: String = WaveDirector.SAVE_PATH

static func _read() -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.load(path)
	return cfg

static func is_done(n: int) -> bool:
	return bool(_read().get_value("level_%d" % n, "done", false))

## Mejor tiempo de combate en segundos (0 = sin marca).
static func best_time(n: int) -> float:
	return float(_read().get_value("level_%d" % n, "best_time", 0.0))

## Anota la victoria. time ≤ 0 (invitado en línea, que pudo entrar tarde) no cuenta como marca.
## Devuelve true si es la primera marca o mejora la anterior.
static func record(n: int, time: float) -> bool:
	var cfg := _read()
	var sec: String = "level_%d" % n
	cfg.set_value(sec, "done", true)
	var old: float = float(cfg.get_value(sec, "best_time", 0.0))
	var best: bool = time > 0.0 and (old <= 0.0 or time < old)
	if best:
		cfg.set_value(sec, "best_time", snappedf(time, 0.1))
	cfg.save(path)
	return best

static func tutorial_seen() -> bool:
	return bool(_read().get_value("tutorial", "seen", false))

static func set_tutorial_seen() -> void:
	var cfg := _read()
	cfg.set_value("tutorial", "seen", true)
	cfg.save(path)
