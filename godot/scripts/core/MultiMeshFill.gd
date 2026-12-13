@tool
class_name MultiMeshFill
extends MultiMeshInstance3D
## MultiMesh cuyas transformaciones viajan en la escena (.tscn) como datos exportados.
## Motivo: las escenas se generan con `--headless` (build_scenes_cli) y el servidor de
## render "dummy" no guarda el buffer del MultiMesh → la .tscn salía sin `buffer` y
## todas las instancias quedaban colapsadas (invisibles) en el juego. Al cargar, se
## rellena una sola vez (sin coste por frame). @tool: también se ve en el editor.

@export var xforms: Array[Transform3D] = []

func _ready() -> void:
	fill()

func fill() -> void:
	if multimesh == null:
		return
	if multimesh.instance_count != xforms.size():
		multimesh.instance_count = xforms.size()
	for i: int in xforms.size():
		multimesh.set_instance_transform(i, xforms[i])
