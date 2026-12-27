extends Node
## Prueba el TOP real con el mismo código del juego (Leaderboard), sin dejar marcas: pide una partida,
## comprueba que se rechacen un apodo vetado y un puntaje imposible, y lee las tres tablas.
## Uso: godot --headless --path . res://tools/online/top_check.tscn -- --salas=<URL de RoomLink>:443
## (el ":443" es a propósito: sin pantalla el TOP solo se enciende con un servidor indicado a mano)

func _ready() -> void:
	var lb := Leaderboard.new()
	lb.path = "user://top_check.cfg"
	add_child(lb)
	var bad: Array = []
	await lb.begin_run()
	_expect(bad, "empezar", lb.run_id.length() == 36, lb.run_id != "")
	var base := {"chassis": "gv3", "wave": 1, "score": 100, "kills": 5, "time": 3}
	var r: Dictionary = await lb.submit("M1erda", base)
	_expect(bad, "apodo vetado", r.get("error", "") == "apodo", r)
	base.score = 900000
	r = await lb.submit("Prueba CI", base)
	_expect(bad, "puntaje imposible", r.get("error", "") == "datos", r)
	for p: Array in Leaderboard.PERIODS:
		r = await lb.fetch(p[0])
		_expect(bad, "leer " + p[0], bool(r.get("ok", false)) and r.get("filas") is Array, "%d filas" % (r.get("filas", []) as Array).size())
	DirAccess.remove_absolute(lb.path)
	print("[TOP] ", "TODO BIEN" if bad.is_empty() else "FALLÓ: %s" % [bad])
	get_tree().quit(0 if bad.is_empty() else 1)

func _expect(bad: Array, what: String, ok: bool, detail: Variant) -> void:
	print("[TOP] %s %s · %s" % ["OK   " if ok else "FALLO", what, detail])
	if not ok:
		bad.append(what)
