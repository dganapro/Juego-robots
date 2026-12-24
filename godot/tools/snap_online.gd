extends Node
## Capturas de "Jugar en línea": xvfb-run godot --rendering-driver opengl3 res://tools/snap_online.tscn -- <carpeta> [--salas=…]
## 1 hangar · 2 página (PC) · 3 página (táctil) · 4 sala creada.

func _ready() -> void:
	var dir: String = OS.get_cmdline_user_args()[0]
	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().create_timer(3.0).timeout
	var pm := main.find_child("PauseMenu", true, false) as PauseMenu
	await _shot(dir + "/1_hangar.png")
	pm.open_net_from_hangar()
	await _shot(dir + "/2_pc.png")
	pm._net_keypad.visible = true
	pm._net_ip_box.visible = false
	pm._on_key("4")
	pm._on_key("8")
	await _shot(dir + "/3_tactil.png")
	NetSession.host_room()
	await get_tree().create_timer(3.0).timeout
	await _shot(dir + "/4_sala.png")
	pm.close()
	await _shot(dir + "/5_hangar_sala.png")
	NetSession.leave(false)
	get_tree().quit()

func _shot(path: String) -> void:
	await get_tree().create_timer(0.6).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
