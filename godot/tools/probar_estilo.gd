extends Node
## Partida normal con el estilo nuevo. Abrir tools/probar_estilo.tscn y pulsar F6.
## F2 cambia de estilo (pintado → pintado + píxel → clásico) y reinicia la partida.

static var style: int = ArtStyle.Style.PAINTED
var _main: Node
var _t: float = 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	ArtStyle.set_style(style)
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	add_child(_main)
	await get_tree().process_frame
	await get_tree().process_frame
	Settings.apply()
	var arena := _main.find_child("Arena", true, false) as Node3D
	ArtStyle.apply_environment(arena)
	ArtStyle.add_foliage(arena)
	ArtStyle.outline(_main)

func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0 or _main == null:
		return
	_t = 0.5  # zombis del pool y cambios de chasis
	ArtStyle.outline(_main)
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		ArtStyle.attach_pixel(cam)

func _unhandled_key_input(e: InputEvent) -> void:
	var k := e as InputEventKey
	if k != null and k.pressed and not k.echo and k.keycode == KEY_F2:
		style = (style + 1) % 3
		get_tree().paused = false
		get_tree().reload_current_scene()
