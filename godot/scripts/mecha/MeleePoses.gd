class_name MeleePoses
extends RefCounted
## E14 · Posturas de cuerpo entero de cada golpe. El número viaja en MeleeStep.sweep (y por la red):
##   1 revés → derecha · −1 al otro lado · 0 vertical · 2 diagonal que baja · 3 diagonal que sube
##   4 estocada · 5 molino (gira el cuerpo) · 7 directo con el otro brazo
## Cada una tiene tres claves: carga del golpe, contacto y remate. El corte ocurre entre T_HIT y
## T_FOLLOW, que MeleeAttack hace coincidir con la ventana en la que el golpe daña.
## Campos: brazo (alza, abre, codo) · torso (giro, inclinación, ladeo; − = hacia delante) ·
## otro brazo (alza, abre, codo) · cadera que baja · zancada (fracción de la pierna).

const T_WIND: float = 0.30
const T_FOLLOW: float = 0.65
const KEYS: PackedStringArray = ["arm", "arm_z", "elbow", "twist", "lean", "roll", "off", "off_z", "off_e", "drop", "stride"]

const HORIZONTAL: Array = [
	[1.55, -1.25, 0.55, 0.60, -0.04, 0.07, -0.45, 0.30, 1.00, 0.04, 0.45],
	[1.50, -0.05, 0.08, 0.00, -0.20, 0.00, -0.30, 0.45, 0.80, 0.10, 0.90],
	[1.30, 1.15, 0.28, -0.68, -0.15, -0.09, 0.25, 0.55, 0.90, 0.08, 0.80]]
const VERTICAL: Array = [
	[3.00, 0.00, 0.75, 0.15, 0.14, 0.00, 0.90, 0.10, 1.20, 0.00, 0.30],
	[1.65, 0.00, 0.05, -0.08, -0.22, 0.00, 0.10, 0.30, 1.00, 0.11, 1.00],
	[0.55, 0.00, 0.15, -0.20, -0.38, 0.00, -0.70, 0.35, 0.60, 0.17, 1.05]]
const DOWN_CUT: Array = [
	[2.75, -0.75, 0.70, 0.55, 0.08, 0.12, 0.30, 0.20, 1.20, 0.00, 0.30],
	[1.65, 0.05, 0.05, -0.05, -0.20, 0.00, -0.30, 0.45, 0.90, 0.11, 0.95],
	[0.65, 0.95, 0.20, -0.65, -0.30, -0.13, -0.70, 0.50, 0.60, 0.15, 1.00]]
const UP_CUT: Array = [
	[0.15, 0.95, 0.35, -0.55, -0.28, -0.12, -0.20, 0.30, 0.90, 0.19, 0.90],
	[1.35, 0.20, 0.05, 0.00, -0.12, 0.00, -0.45, 0.45, 0.70, 0.10, 0.90],
	[2.70, -0.70, 0.25, 0.55, 0.12, 0.12, -0.75, 0.55, 0.40, 0.00, 0.50]]
const THRUST: Array = [
	[-0.85, 0.05, 2.25, 0.75, 0.00, 0.03, 1.00, 0.00, 0.70, 0.08, 0.50],
	[1.84, 0.00, 0.05, -0.50, -0.26, 0.00, -0.60, 0.35, 1.10, 0.14, 1.25],
	[1.90, 0.00, 0.02, -0.68, -0.32, 0.00, -0.80, 0.40, 1.00, 0.16, 1.35]]
const SPIN: Array = [
	[1.50, -1.20, 0.45, 0.65, -0.05, 0.05, -0.30, 0.50, 0.90, 0.14, 0.60],
	[1.52, -0.30, 0.02, 0.10, -0.12, -0.10, 0.20, 1.10, 0.30, 0.15, 0.70],
	[1.45, 0.90, 0.10, -0.40, -0.12, -0.10, 0.10, 1.20, 0.30, 0.12, 0.70]]

static func _keys(kind: int) -> Array:
	match kind:
		0: return VERTICAL
		2: return DOWN_CUT
		3: return UP_CUT
		4, 7: return THRUST
		5: return SPIN
	return HORIZONTAL

## Postura en t (0..1). Con t < 0 (cargando el pesado) sostiene la carga.
static func sample(kind: int, t: float) -> Dictionary:
	var k: Array = _keys(kind)
	var out: Dictionary = {"active": true, "kind": kind, "swap": kind == 7}
	var wind: float = ease(clampf(t / T_WIND, 0.0, 1.0), 0.45)
	var a: Array = k[0]
	var b: Array = k[0]
	var w: float = 0.0
	if t > T_WIND:
		var c: float = clampf((t - T_WIND) / (T_FOLLOW - T_WIND), 0.0, 1.0)
		if c < 0.45:
			b = k[1]
			w = pow(c / 0.45, 1.6)          # acelera hasta el contacto
		else:
			a = k[1]
			b = k[2]
			w = 1.0 - pow(1.0 - (c - 0.45) / 0.55, 2.2)   # y frena por su propio peso
	var rest: float = smoothstep(0.80, 1.0, t)     # al final afloja hacia la guardia
	for i: int in KEYS.size():
		var v: float = lerpf(float(a[i]), float(b[i]), w)
		if t < T_WIND:
			v = float(k[0][i]) * (wind if t >= 0.0 else 0.6 + minf(-t * 2.5, 0.4))
		out[KEYS[i]] = v * (1.0 - 0.45 * rest)
	if kind == -1:
		for n: String in ["arm_z", "twist", "roll"]:
			out[n] = -float(out[n])
	if kind == 7:
		out.twist = -float(out.twist)
	return out

## Pasa el tiempo de un golpe a la escala de las posturas: el corte cae justo en su ventana activa.
static func remap(time: float, step: MeleeStep) -> float:
	if time < step.startup:
		return T_WIND * time / maxf(step.startup, 0.001)
	if time < step.startup + step.active:
		return lerpf(T_WIND, T_FOLLOW, (time - step.startup) / maxf(step.active, 0.001))
	return lerpf(T_FOLLOW, 1.0, clampf((time - step.startup - step.active) / maxf(step.recovery, 0.001), 0.0, 1.0))
