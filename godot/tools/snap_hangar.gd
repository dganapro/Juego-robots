## Captura del hangar GB4 (verificación visual): SNAP_OUT=png SNAP_IDX=n SNAP_FORM=0|1|2 godot --path . res://tools/snap_hangar.tscn
extends Node
func _ready() -> void:
	_run.call_deferred()
func _run() -> void:
	var out: String = OS.get_environment("SNAP_OUT")
	var idx: int = int(OS.get_environment("SNAP_IDX"))
	var f: int = int(OS.get_environment("SNAP_FORM"))
	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	add_child(main)
	for i in 40:
		await get_tree().process_frame
	var hud := main.get_node("HUD") as HUD
	hud.hangar_screen._select(idx)
	hud.hangar_screen._set_form(f)
	for i in 30:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out)
	get_tree().quit()
