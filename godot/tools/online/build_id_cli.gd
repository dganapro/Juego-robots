extends SceneTree
## Escribe la huella y la fecha de esta versión: godot --headless -s res://tools/online/build_id_cli.gd -- salida.json

func _initialize() -> void:
	var f := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	f.store_string(JSON.stringify({"id": load("res://addons/build_id/exporter.gd").fingerprint(), "date": Time.get_datetime_string_from_system(true)}))
	f.close()
	quit()
