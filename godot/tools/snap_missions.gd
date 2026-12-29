extends Node
## Capturas de la partida real (Main) con misiones, radio, Coloso y taller.
##   xvfb-run godot --path . --rendering-driver opengl3 --fixed-fps 60 --resolution 1920x1080 res://tools/snap_missions.tscn -- <carpeta> [touch]
## Usa el guardado de user:// de la máquina: solo para el entorno de pruebas.

var _out: String = "/tmp/m"
var _hud: HUD
var _d: WaveDirector
var _m: MechaController

func _ready() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	if a.size() > 0:
		_out = a[0]
	DirAccess.make_dir_recursive_absolute(_out)
	LevelProgress.set_tutorial_seen()
	DirAccess.remove_absolute("user://run.json")
	_go.call_deferred()

func _wait(s: float) -> void:
	for i: int in int(s * 60.0):
		await get_tree().process_frame

func _shot(n: String) -> void:
	RenderingServer.render_loop_enabled = true   # se apaga entre tomas: exige --fixed-fps y partículas de CPU
	for i: int in 5:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, n])
	RenderingServer.render_loop_enabled = false

func _go() -> void:
	var tree: SceneTree = get_tree()   # fuera del árbol, get_tree() es null
	get_parent().remove_child(self)
	tree.root.add_child(self)
	get_tree().change_scene_to_file("res://scenes/Main.tscn")
	await _wait(0.5)
	RenderingServer.render_loop_enabled = false
	var main: Node = get_tree().current_scene
	_hud = main.get_node("HUD") as HUD
	_d = main.get_node("WaveDirector") as WaveDirector
	_m = main.get_node("GV3") as MechaController
	if OS.get_cmdline_user_args().has("touch"):
		(main.get_node("TouchControls") as TouchControls).force_enabled = true
		(main.get_node("TouchControls") as TouchControls).enabled = true
		Settings.touch_guide_seen = true
		Settings.touch_layout.apply_preset(TouchLayout.Preset.MOBA)
	await _wait(0.6)
	PilotProfile.gain(1900)
	for i: int in 9:
		PilotProfile.discover(BuildManager.catalog()[i].id)
	PilotProfile.toggle_kit(String(BuildManager.catalog()[0].id))
	_hud.hangar_screen._refresh_workshop()
	await _shot("hangar")
	_hud.hangar_screen.workshop.open()
	await _wait(0.2)
	await _shot("taller")
	PilotProfile.set_paint(_hud.hangar_screen.selected_chassis(), "artico")
	_hud.hangar_screen.workshop.paint_changed.emit()
	_hud.hangar_screen.workshop.close()
	await _shot("hangar_pintado")
	PilotProfile.set_paint(_hud.hangar_screen.selected_chassis(), "")
	_hud.hangar_screen.confirm()
	if OS.get_cmdline_user_args().has("touch"):
		(main.get_node("TouchControls") as TouchControls).visible = true
		_hud.set_touch_layout(true)
	await _wait(6.0)
	await _shot("intro")
	_m.max_health = 99999.0
	_m.health = 99999.0
	# Barrido: viaje al segundo sector y repetidor sobre el puerto
	_hud.mission.step = 1
	_hud.mission.state = "travel"
	_hud.mission._arrived = false
	_hud.mission._t = 0.0
	_hud.coach.skip()
	_look(Vector3(20.0, 0.0, 30.0), Vector3(180.0, 10.0, 0.0))
	await _wait(0.6)
	await _shot("sector_viaje")
	_look(Vector3(130.0, 0.0, 30.0), Vector3(180.0, 60.0, 0.0))
	await _wait(1.0)
	_m.complete_transform(MechaController.Mode.JET)
	_look(Vector3(146.0, 74.0, 34.0), Vector3(180.0, 76.0, 0.0))
	await _wait(0.4)
	await _shot("repetidor")
	_look(Vector3(-60.0, 125.0, 120.0), Vector3(60.0, 40.0, -120.0))
	await _wait(0.6)
	await _shot("altura")
	_m.complete_transform(MechaController.Mode.ROBOT)
	_wave(1)
	await _wait(1.6)
	await _shot("reactor_viaje")
	_look(Vector3(8.0, 0.0, -118.0), MissionDirector.REACTOR)
	await _wait(7.0)
	await _shot("reactor")
	_wave(2)
	var t: MissionTarget = _hud.mission.targets[0]
	_look(t.global_position + t.global_basis.z * 24.0 + t.global_basis.x * 9.0, t.global_position)
	await _wait(0.4)
	await _shot("transporte")
	_wave(3)
	var b: MissionTarget = _hud.mission.targets[0]
	_look(b.global_position + Vector3(6.0, -18.0, -44.0), b.global_position)
	await _wait(3.0)
	await _shot("baliza")
	_wave(4)
	await _wait(1.4)
	await _shot("coloso_a")
	await _wait(2.0)
	await _shot("coloso_b")
	await _wait(2.0)
	var boss := get_tree().get_first_node_in_group(&"boss") as BossZombie
	_hud.cinema._end()   # el cine usa reloj real; aquí el tiempo corre a otro ritmo
	boss.health = boss.data.max_health * 0.6
	_look(boss.global_position + Vector3(0.0, 0.0, 42.0), boss.global_position)
	await _wait(2.2)
	_look(boss.global_position + Vector3(6.0, 0.0, 40.0), boss.global_position)
	await _wait(0.3)
	await _shot("coloso_fase2")
	boss.toughness = 1.0
	boss.take_damage(99999.0, boss.get_aim_point())
	await _wait(1.0)
	await _shot("coloso_cae")
	get_tree().quit()

func _wave(prev: int) -> void:
	for z: Zombie in _d._alive.duplicate():
		z.deactivate()
	_d._alive.clear()
	_d.wave = prev
	_hud.mission_hud.clear_radio()
	_d._begin_wave()

func _look(at: Vector3, to: Vector3) -> void:
	_m.global_position = at
	_m.velocity = Vector3.ZERO
	_m.reset_physics_interpolation()
	_m.camera_rig.yaw = atan2(-(to.x - at.x), -(to.z - at.z))
	_m.camera_rig.pitch = 0.05
	_m.facing_yaw = _m.camera_rig.yaw
	_m.camera_rig.global_position = at
