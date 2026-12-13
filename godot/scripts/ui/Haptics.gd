class_name Haptics
extends RefCounted
## Vibración del celular (Android/Chrome web: navigator.vibrate vía Input.vibrate_handheld).
## Patrones cortos por evento y un intervalo mínimo para no saturar en la horda.
## iOS Safari no permite vibrar desde la web: ahí simplemente no hace nada.

const PATTERNS: Dictionary = {
	&"hit": 14,       # golpe cuerpo a cuerpo conectado
	&"break": 55,     # ¡BREAK!
	&"purge": 90,     # purga térmica
	&"damage": 35,    # daño recibido
	&"skill": 10,     # esquema MOBA: tocar/apuntar una habilidad (muy ligero)
}
const MIN_GAP_MS: Dictionary = {&"hit": 70, &"break": 150, &"purge": 200, &"damage": 120, &"skill": 60}

static var enabled: bool = true
## Contadores por tipo (pruebas y métricas; también cuentan sin hardware).
static var counts: Dictionary = {}
static var _last_ms: Dictionary = {}

## Devuelve true si se pidió vibración (respeta el intervalo mínimo).
static func pulse(kind: StringName) -> bool:
	if not enabled or not PATTERNS.has(kind):
		return false
	var now: int = Time.get_ticks_msec()
	if now - int(_last_ms.get(kind, -100000)) < int(MIN_GAP_MS.get(kind, 80)):
		return false
	_last_ms[kind] = now
	counts[kind] = int(counts.get(kind, 0)) + 1
	if OS.has_feature("web") or OS.has_feature("mobile"):
		Input.vibrate_handheld(int(PATTERNS[kind]))
	return true

static func reset() -> void:
	counts.clear()
	_last_ms.clear()
