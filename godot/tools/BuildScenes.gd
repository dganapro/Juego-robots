@tool
extends EditorScript
## Regenera Arena, GV-3 y Main desde el editor.
## Abre este archivo en el editor de scripts y pulsa Archivo → Ejecutar (Ctrl+Shift+X).

func _run() -> void:
	SceneBuilder.build_all()
	EditorInterface.get_resource_filesystem().scan()
	print("[BuildScenes] Listo. Abre res://scenes/Main.tscn y pulsa F5.")
