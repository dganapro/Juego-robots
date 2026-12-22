class_name PerfGovernor
extends RefCounted
## Mantiene los FPS objetivo ajustando la calidad en caliente (Settings lo alimenta).
## Una escalera de pasos: primero baja la resolución 3D y luego aligera partículas,
## props y alcance de sombras. Ningún paso cambia variantes de shader: en web,
## recompilarlos en plena partida congelaría el juego.
##   · Baja un paso tras BAD_S segundos por encima del objetivo.
##   · Sube uno tras `_good_needed` segundos buenos; si subir lo empeora, vuelve a bajar
##     y la siguiente subida espera el doble (sin vaivén visible).

## [multiplicador de escala 3D, nivel de recorte 0..3]
const STEPS: Array = [[1.0, 0], [0.88, 0], [0.76, 0], [0.76, 1], [0.66, 1], [0.66, 2], [0.56, 2], [0.5, 3]]
const WINDOW_S: float = 0.5
const BAD_S: float = 1.5
const GOOD_S: float = 10.0
const GOOD_MAX_S: float = 160.0
## Subida fallida: si hay que bajar antes de esto, no había margen.
const PROBE_S: float = 6.0
## Cuadros más largos que esto son cargas o pestaña oculta, no rendimiento.
const SPIKE_MS: float = 250.0

var step: int = 0
var target_ms: float = 1000.0 / 60.0

var _sum: float = 0.0
var _n: int = 0
var _bad: float = 0.0
var _good: float = 0.0
var _good_needed: float = GOOD_S
var _since_up: float = INF

func scale_mult() -> float:
	return STEPS[step][0]

func level() -> int:
	return STEPS[step][1]

func reset(p_step: int = 0) -> void:
	step = clampi(p_step, 0, STEPS.size() - 1)
	_sum = 0.0
	_n = 0
	_bad = 0.0
	_good = 0.0
	_good_needed = GOOD_S
	_since_up = INF

## Añade un cuadro. Devuelve true si cambió el paso (hay que reaplicar los ajustes).
func feed(frame_ms: float) -> bool:
	if frame_ms <= 0.0 or frame_ms > SPIKE_MS:
		return false
	_sum += frame_ms
	_n += 1
	if _sum < WINDOW_S * 1000.0:
		return false
	var avg: float = _sum / _n
	var secs: float = _sum / 1000.0
	_sum = 0.0
	_n = 0
	_since_up += secs
	if avg > target_ms * 1.12:
		_bad += secs
		_good = 0.0
	elif avg <= target_ms * 1.05:
		_good += secs
		_bad = 0.0
	else:
		_bad = 0.0
	if _bad >= BAD_S and step < STEPS.size() - 1:
		if _since_up < PROBE_S:
			_good_needed = minf(_good_needed * 2.0, GOOD_MAX_S)
		step += 1
		_bad = 0.0
		return true
	if _good >= _good_needed and step > 0:
		step -= 1
		_good = 0.0
		_since_up = 0.0
		return true
	return false

## Recorta un perfil (Settings.profile) según el nivel. Devuelve el mismo diccionario.
static func trim(prof: Dictionary, lvl: int) -> Dictionary:
	if lvl <= 0:
		return prof
	var i: int = clampi(lvl, 1, 3) - 1
	prof.particles = float(prof.particles) * [0.7, 0.5, 0.35][i]
	prof.decor = float(prof.decor) * [0.75, 0.5, 0.35][i]
	prof.dist = minf(float(prof.dist), [80.0, 55.0, 35.0][i])
	prof.shadow = mini(int(prof.shadow), [2048, 1024, 1024][i])
	prof.fx_cap = mini(int(prof.fx_cap), [28, 20, 14][i])
	prof.ribbon_cap = mini(int(prof.ribbon_cap), [6, 4, 4][i])
	prof.lod = maxf(float(prof.lod), [2.0, 4.0, 6.0][i])
	return prof
