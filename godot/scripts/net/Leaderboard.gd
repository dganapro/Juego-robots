class_name Leaderboard
extends Node
## TOP mundial de Resistencia (tools/online/top.sql, mismo Supabase de las salas).
##   1. Al empezar pide un número de partida: el servidor anota la hora.
##   2. Al caer, si el jugador quiere, manda apodo y resultado. El servidor comprueba que el
##      tiempo y los puntos sean posibles para esa oleada, y acepta cada partida una sola vez.
##   3. Leer el TOP no exige haber jugado.
## Nada se publica solo: solo sale el apodo que el jugador escribe y con el botón PUBLICAR.
## El puntaje se calcula en el equipo del jugador: esto frena trampas burdas, no todas.

const PATH: String = "user://top.cfg"
const TIMEOUT_S: float = 12.0
const NAME_MIN: int = 3
const NAME_MAX: int = 14
const PERIODS: Array = [["hoy", "HOY"], ["semana", "SEMANA"], ["siempre", "HISTÓRICO"]]
const ERRORS: Dictionary = {
	"red": "Sin conexión con el TOP. Tu marca queda guardada en este equipo.",
	"apagado": "El TOP funciona en la versión publicada del juego.",
	"apodo": "Ese apodo no se puede usar. Prueba con otro: de 3 a 14 letras o números.",
	"partida": "Esta partida empezó sin conexión y no se puede publicar.",
	"datos": "El servidor no aceptó este resultado.",
	"lleno": "El TOP está recibiendo demasiadas partidas. Prueba más tarde.",
}

## Partida en curso ("" = el servidor no la registró).
var run_id: String = ""
## Pruebas: Callable(función, argumentos) → Dictionary, en vez de la red.
var sink: Callable = Callable()
var path: String = PATH
var _ticket: int = 0

func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func enabled() -> bool:
	return sink.is_valid() or Telemetry.channel() != "" or RoomLink.server_url() != RoomLink.URL

static func error_text(e: String) -> String:
	return String(ERRORS.get(e, ERRORS["red"]))

# --- Este equipo: identificador secreto, apodo y mejor marca ---
func _cfg() -> ConfigFile:
	var c := ConfigFile.new()
	c.load(path)
	return c

func player_id() -> String:
	var c := _cfg()
	var id: String = String(c.get_value("top", "id", ""))
	if id.length() != 36:
		id = Telemetry.uuid()
		c.set_value("top", "id", id)
		c.save(path)
	return id

func nick() -> String:
	return String(_cfg().get_value("top", "apodo", ""))

func set_nick(n: String) -> void:
	var c := _cfg()
	c.set_value("top", "apodo", n)
	c.save(path)

func best() -> int:
	return int(_cfg().get_value("top", "mejor", 0))

## true si es la mejor marca de este equipo.
func record(score: int) -> bool:
	if score <= best():
		return false
	var c := _cfg()
	c.set_value("top", "mejor", score)
	c.save(path)
	return true

## Letras, números, espacio, punto y guiones; sin espacios repetidos ni en los bordes.
static func clean_nick(raw: String) -> String:
	var out: String = ""
	for ch: String in raw.strip_edges():
		var ok: bool = (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch in "áéíóúüñÁÉÍÓÚÜÑ_.-"
		if ok or (ch == " " and not out.ends_with(" ")):
			out += ch
	return out.left(NAME_MAX).strip_edges()

# --- Servidor ---
func begin_run() -> void:
	run_id = ""
	_ticket += 1
	var mine: int = _ticket
	var r: Dictionary = await _call_fn("top_empezar", {"p_jugador": player_id(), "p_version": NetSession.build_id()})
	if mine == _ticket and bool(r.get("ok", false)):
		run_id = String(r.get("partida", ""))

func submit(nickname: String, result: Dictionary) -> Dictionary:
	var n: String = clean_nick(nickname)
	if n.length() < NAME_MIN:
		return {"ok": false, "error": "apodo"}
	if not enabled():
		return {"ok": false, "error": "apagado"}
	if run_id == "":
		return {"ok": false, "error": "partida"}
	set_nick(n)
	return await _call_fn("top_enviar", {"p_partida": run_id, "p_jugador": player_id(), "p_apodo": n,
		"p_chasis": String(result.get("chassis", "")), "p_oleada": int(result.get("wave", 0)), "p_puntos": int(result.get("score", 0)),
		"p_bajas": int(result.get("kills", 0)), "p_segundos": int(result.get("time", 0)), "p_equipo": Telemetry.device()})

func fetch(period: String) -> Dictionary:
	return await _call_fn("top_leer", {"p_periodo": period, "p_jugador": player_id()})

func _call_fn(fn: String, args: Dictionary) -> Dictionary:
	if sink.is_valid():
		return sink.call(fn, args)
	if not enabled():
		return {"ok": false, "error": "apagado"}
	var http := HTTPRequest.new()
	http.timeout = TIMEOUT_S
	add_child(http)
	if http.request(RoomLink.server_url() + "/rest/v1/rpc/" + fn, ["Content-Type: application/json", "apikey: " + RoomLink.KEY],
			HTTPClient.METHOD_POST, JSON.stringify(args)) != OK:
		http.queue_free()
		return {"ok": false, "error": "red"}
	var res: Array = await http.request_completed
	http.queue_free()
	if int(res[0]) != HTTPRequest.RESULT_SUCCESS or int(res[1]) != 200:
		push_warning("[TOP] %s sin respuesta válida %s" % [fn, str(res.slice(0, 2))])
		return {"ok": false, "error": "red"}
	var data: Variant = JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())
	return data if data is Dictionary else {"ok": false, "error": "red"}
