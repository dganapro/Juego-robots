class_name Telemetry
extends Node
## Medición de uso: hasta qué oleada llega la gente, en qué equipo y si vuelve otro día.
## Envía un número al azar por equipo (sin nombre, correo ni ubicación) al mismo Supabase de
## las salas (tools/online/medicion.sql). Se apaga en Pausa → Estadísticas.
## Si el servidor no responde o la función no existe, calla hasta la próxima vez que se abra.

const EVENTS: PackedStringArray = ["oleada", "victoria", "tutorial"]
const ID_PATH: String = "user://medicion.cfg"
const TIMEOUT_S: float = 15.0

var director: WaveDirector
var mecha: MechaController
## Pruebas: recibe cada envío en vez de la red.
var sink: Callable = Callable()

var _run_id: String = ""
var _t: float = 0.0
var _falls: int = 0
var _off: bool = false
var _last_wave: int = 0

## "" = no se mide (editor, pruebas, bancos, página servida en local).
static func channel() -> String:
	if OS.has_feature("editor") or DisplayServer.get_name() == "headless":
		return ""
	if not OS.has_feature("web"):
		return "app"
	var url: String = String(JavaScriptBridge.eval("location.hostname + location.pathname", true))
	if not url.contains("github.io"):
		return ""
	return "beta" if url.contains("horda-beta") else "estable"

static func device() -> String:
	if Settings.is_phone():
		return "celular"
	return "navegador" if OS.has_feature("web") else "app"

static func uuid() -> String:
	var b: PackedByteArray = Crypto.new().generate_random_bytes(16)
	b[6] = (b[6] & 0x0F) | 0x40
	b[8] = (b[8] & 0x3F) | 0x80
	var h: String = b.hex_encode()
	return "-".join([h.substr(0, 8), h.substr(8, 4), h.substr(12, 4), h.substr(16, 4), h.substr(20)])

static func player_id(path: String = ID_PATH) -> String:
	var cfg := ConfigFile.new()
	cfg.load(path)
	var id: String = String(cfg.get_value("medicion", "id", ""))
	if id.length() != 36:
		id = uuid()
		cfg.set_value("medicion", "id", id)
		cfg.save(path)
	return id

## Apagar la medición también borra el número: si se vuelve a encender, es otro.
static func forget(path: String = ID_PATH) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)

func bind(d: WaveDirector, m: MechaController) -> void:
	director = d
	mecha = m
	d.wave_started.connect(_on_wave)
	d.level_completed.connect(func(_l: LevelData) -> void: send("victoria", director.wave))
	m.died.connect(func() -> void: _falls += 1)

func _process(delta: float) -> void:
	_t += delta

func _on_wave(w: int) -> void:
	# Partida nueva en la misma sesión (repetir nivel). Reiniciar la oleada 1 no cuenta como otra.
	if w == 1 and _last_wave > 0 and director.combat_time < 0.5:
		_run_id = ""
		_t = 0.0
		_falls = 0
	_last_wave = w
	send("oleada", w)

func send(event: String, value: int) -> void:
	if not Settings.telemetry or _off:
		return
	if _run_id == "":
		_run_id = uuid()
	var args: Dictionary = {
		"p_jugador": player_id(), "p_partida": _run_id, "p_evento": event, "p_valor": value,
		"p_nivel": director.level.number if director.level != null else 0,
		"p_segundos": int(_t), "p_caidas": _falls,
		"p_chasis": String(mecha.chassis.id) if mecha.chassis != null else "",
		"p_equipo": device(), "p_canal": channel(), "p_version": NetSession.build_id(), "p_en_linea": NetSession.is_online(),
	}
	if sink.is_valid():
		sink.call(args)
		return
	if channel() == "":
		return
	var http := HTTPRequest.new()
	http.timeout = TIMEOUT_S
	add_child(http)
	http.request_completed.connect(func(result: int, status: int, _h: PackedStringArray, _b: PackedByteArray) -> void:
		if result == HTTPRequest.RESULT_SUCCESS and status == 404:
			_off = true   # el servidor todavía no tiene medicion.sql
		http.queue_free())
	if http.request(RoomLink.server_url() + "/rest/v1/rpc/medir", ["Content-Type: application/json", "apikey: " + RoomLink.KEY],
			HTTPClient.METHOD_POST, JSON.stringify(args)) != OK:
		http.queue_free()
