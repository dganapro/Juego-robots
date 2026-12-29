extends SceneTree
## Comprueba que el .pck exportado conserva los datos de los niveles. Se corre sobre el paquete, no sobre el proyecto:
##   godot --headless --main-pack build/pwa/index.pck -s tools/check_export.gd     (sale con 1 si falta algo)

func _initialize() -> void:
	var l: Resource = load("res://data/levels/level_01.tres")
	var ok: bool = l != null and (l.get("missions") as Array).size() == int(l.get("last_wave")) and (l.get("budget_mult") as Array).size() == int(l.get("last_wave"))
	print("Exportación: nivel 1 %s · misiones %s · dificultad %s" % ["OK" if ok else "INCOMPLETO", l.get("missions"), l.get("budget_mult")])
	quit(0 if ok else 1)
