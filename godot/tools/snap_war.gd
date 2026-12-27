extends Node
## Capturas del combate de guerra y de Resistencia: xvfb-run godot --rendering-driver opengl3 --fixed-fps 60
## --resolution 1920x1080 res://tools/snap_war.tscn -- <carpeta> [touch]
var dir: String
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args: PackedStringArray = OS.get_cmdline_user_args()
	dir = args[0] + "/"
	var touch: bool = args.has("touch")
	Settings.touch_guide_seen = true
	Settings.adaptive = false
	Settings.quality_auto = false
	Settings.quality = Settings.Quality.LOW if touch else Settings.Quality.MEDIUM
	Settings.comic_style = true
	Settings.visor_filter = not touch
	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	add_child(main)
	await _wait(3)
	Settings._apply_graphics()
	Settings.apply_to_scene(main)
	var hud := main.get_node("HUD") as HUD
	if touch:
		var tc := main.find_child("TouchControls", true, false) as TouchControls
		tc.enabled = true
		tc.visible = true
		tc._apply_mobile_settings()
	hud.leaderboard.path = "user://snap_top.cfg"
	hud.leaderboard.sink = func(fn: String, _a: Dictionary) -> Dictionary:
		var rows: Array = []
		for i: int in 10:
			rows.append({"n": i + 1, "apodo": ["Ñandú 7", "Halcón", "MechaLoco", "rayo_99", "Kira", "Piloto Sur", "TitanMax", "Lince", "Zeta", "Bravo-2"][i],
				"chasis": ["gv3", "kage_pyro", "titan01", "sr5", "ignis01", "m9_valkyr", "titan_v", "gv3", "sr5", "gv3"][i], "oleada": 14 - i, "puntos": 61240 - i * 5317, "yo": false})
		return {"ok": true, "partida": "x", "filas": rows, "mio": {"n": 27, "apodo": "Tú", "chasis": "gv3", "oleada": 6, "puntos": 7420, "yo": true}, "puesto": 27, "puesto_hoy": 4}
	hud.hangar_screen.set_level(HangarScreen.ENDURANCE)
	await _wait(8)
	await _shot("hangar")
	hud.hangar_screen.open_top()
	await _wait(6)
	await _shot("top")
	hud.hangar_screen.close_top()
	hud.hangar_screen.close(true)
	get_tree().paused = false
	var m := main.get_node("GV3") as MechaController
	m.invulnerable_time = 1e6
	hud._begin_endurance()
	hud.director.set_physics_process(false)
	hud.director.wave = 6
	hud.director.score = 7420
	hud.director.lives = 2
	hud.director.chain = 9
	var f: Vector3 = m.get_camera_forward()
	f.y = 0.0
	var foes: Array[Zombie] = []
	for e: Array in [["runner", 34.0, -5.0], ["brute", 40.0, 6.0], ["guard", 30.0, 1.0]]:
		var z := Zombie.create(load("res://data/zombies/%s.tres" % e[0]))
		main.add_child(z)
		z.activate(m.global_position + f * float(e[1]) + f.cross(Vector3.UP) * float(e[2]))
		z.health = 1e6
		z.data = z.data.duplicate()
		z.data.move_speed = 0.0
		z.data.attack_range = 0.0
		z.data.leap_range = 0.0
		foes.append(z)
	await _wait(100)
	# De costado: desde atrás el propio robot tapa la boca del arma y la herida.
	var side: Vector3 = f.cross(Vector3.UP)
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.look_at_from_position(m.global_position + side * 21.0 + f * 12.0 + Vector3.UP * 7.0, m.global_position + f * 13.0 + Vector3.UP * 4.5)
	cam.make_current()
	hud.visible = false
	Input.action_press(&"fire_primary")
	await _wait(40)
	for i: int in 3:
		await _shot("rafaga_%d" % i)
		await _wait(1)
	Input.action_release(&"fire_primary")
	await _wait(30)
	Input.action_press(&"fire_secondary")
	var w := m.get_node("WeaponSystem") as WeaponSystem
	for i: int in 90:   # el brazo tarda en alzarse: se retrata el cuadro en que sale el tiro
		await get_tree().process_frame
		if w.secondary_ready_ratio() < 1.0:
			break
	Input.action_release(&"fire_secondary")
	for i: int in 5:
		await _shot("canon_%d" % i)
		await _wait(2)
	# Disparos al suelo y al muro: marcas.
	cam.look_at_from_position(m.global_position + side * 16.0 + f * 18.0 + Vector3.UP * 11.0, m.global_position + f * 18.0)
	for i: int in 10:
		FX.impact_on(FX.Surface.CONCRETE, m.global_position + f * (14.0 + i) + f.cross(Vector3.UP) * (i % 3 * 3.0 - 3.0), Vector3.UP, Color.ORANGE, i == 5)
	await _wait(50)
	await _shot("piso")
	foes[1].global_position = m.global_position + f * 9.0
	foes[1].plates = 0.0
	foes[0].global_position = m.global_position + f * 60.0
	foes[2].global_position = m.global_position + f * 60.0
	m.loadout.set_loadout(Loadout.Set.BLADE)
	cam.look_at_from_position(m.global_position - side * 6.0 + f * 1.0 + Vector3.UP * 8.0, m.global_position + f * 9.0 + Vector3.UP * 5.0)
	await _wait(40)
	Input.action_press(InputSetup.MELEE)
	await _wait(3)
	Input.action_release(InputSetup.MELEE)
	for i: int in 9:
		await _wait(1)
		await _shot("espada_%d" % i)
	hud.visible = true
	m.camera_rig.camera.make_current()
	hud.director.points = {"kills": 5230, "chain": 640, "time": 610, "clear": 750, "flawless": 190}
	hud.director.kills = 118
	hud.director.combat_time = 402.0
	hud.director.best_chain = 14
	hud.director.lives = 0
	hud.director.phase = WaveDirector.Phase.OVER
	hud.endurance_result.open(hud.director, m.chassis)
	await _wait(60)
	await _shot("fin")
	get_tree().quit()

func _wait(n: int) -> void:
	RenderingServer.render_loop_enabled = false
	for i: int in n:
		await get_tree().process_frame
	RenderingServer.render_loop_enabled = true
	await get_tree().process_frame

func _shot(n: String) -> void:
	RenderingServer.render_loop_enabled = true
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir + n + ".png")
