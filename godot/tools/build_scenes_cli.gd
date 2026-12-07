extends SceneTree
## Regenera las escenas desde la consola, sin abrir el editor:
##   godot --headless --path . -s res://tools/build_scenes_cli.gd

func _initialize() -> void:
	var builder: GDScript = load("res://tools/SceneBuilder.gd")
	builder.call(&"build_all")
	quit()
