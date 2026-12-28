class_name MusicDirector
extends Node
## Música según lo que pasa: calma (hangar y descansos), combate, jefe y victoria.
## Escritorio: AudioStreamPlayer en el bus Music. Web: la toca la página (window.GavMusic,
## shell.html) con <audio>, porque el motor la descomprimiría entera (~20 MB por pista en el
## celular). Los .mp3 no van en el .pck web: package_web.py los copia al lado.
## La vuelta siguiente empieza en LOOPS s mientras suena la cola de la anterior.

const DIR: String = "res://audio/music/"
## Los imprime tools/audio/make_music.py.
const LOOPS: Dictionary = {"calma": 45.714, "combate": 55.652, "jefe": 50.526, "victoria": 0.0}
const FADE_S: float = 1.4

var hud: HUD
var current: String = ""
var _players: Array[AudioStreamPlayer] = []
var _i: int = 0
var _t: float = 0.0
var _duck: float = 1.0
var _web: bool = false
var _sent: float = -1.0
var _victory_t: float = 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_web = OS.has_feature("web")
	if not _web:
		for i: int in 2:
			var p := AudioStreamPlayer.new()
			p.bus = &"Music"
			add_child(p)
			_players.append(p)

## Pista que corresponde al momento (pura: la usan las pruebas).
static func track_for(phase: int, hangar: bool, boss: bool) -> String:
	if hangar or phase == WaveDirector.Phase.IDLE or phase == WaveDirector.Phase.INTERMISSION or phase == WaveDirector.Phase.OVER:
		return "calma"
	if phase == WaveDirector.Phase.VICTORY:
		return "victoria"
	return "jefe" if boss else "combate"

func _process(delta: float) -> void:
	if hud == null or hud.director == null:
		return
	var dt: float = minf(delta / maxf(Engine.time_scale, 0.001), 0.1)
	var want: String = track_for(hud.director.phase, hud.is_hangar_screen_open(), hud.boss_bar_visible() or _boss_alive())
	if want == "victoria":
		_victory_t += dt
		if _victory_t > 11.0:   # la fanfarria no se repite: después, calma
			want = "calma"
	else:
		_victory_t = 0.0
	if want != current:
		_play(want)
	# En pausa y con las cartas de mejora baja: no compite con la lectura.
	_duck = move_toward(_duck, 0.35 if get_tree().paused and not hud.is_hangar_screen_open() else 1.0, dt * 2.0)
	if _web:
		var v: float = snappedf(Settings.master_volume * Settings.music_volume * _duck, 0.01)
		if v != _sent:
			_sent = v
			JavaScriptBridge.eval("window.GavMusic&&GavMusic.volume(%.2f)" % v, true)
		return
	_t += dt
	var loop: float = float(LOOPS[current])
	if loop > 0.0 and _t >= loop:
		_t -= loop
		_i = 1 - _i
		_players[_i].volume_linear = _duck
		_players[_i].play()
	_players[_i].volume_linear = _duck

func _boss_alive() -> bool:
	for n: Node in get_tree().get_nodes_in_group(&"boss"):
		if (n as BossZombie).active:
			return true
	return false

func _play(track: String) -> void:
	current = track
	if _web:
		JavaScriptBridge.eval("window.GavMusic&&GavMusic.play('%s',%.3f)" % [track, float(LOOPS[track])], true)
		return
	var path: String = DIR + track + ".mp3"
	if not ResourceLoader.exists(path):
		return
	# La que suena se apaga con un reproductor propio; el par queda libre para la nueva.
	for p: AudioStreamPlayer in _players:
		if p.playing:
			var old := AudioStreamPlayer.new()
			old.bus = &"Music"
			old.stream = p.stream
			add_child(old)
			old.volume_linear = p.volume_linear
			old.play(p.get_playback_position())
			var tw := old.create_tween().set_ignore_time_scale(true)
			tw.tween_property(old, "volume_db", -60.0, FADE_S)
			tw.tween_callback(old.queue_free)
			p.stop()
	var s := load(path) as AudioStream
	_i = 0
	_t = 0.0
	for p: AudioStreamPlayer in _players:
		p.stream = s
	_players[0].volume_linear = _duck
	_players[0].play()

func _exit_tree() -> void:
	if _web:
		JavaScriptBridge.eval("window.GavMusic&&GavMusic.stop()", true)
