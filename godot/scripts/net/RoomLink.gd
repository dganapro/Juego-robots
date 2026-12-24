class_name RoomLink
extends Node
## Sala en línea con código: presenta a los jugadores y arma la conexión directa (WebRTC).
## Sirve igual en la app de Windows y en el navegador, en la misma red o entre casas.
##   1. El anfitrión crea la sala en el servidor (tools/online/salas.sql) y recibe 6 cifras.
##   2. Cada invitado entra con el código; ambos se intercambian ahí los datos de conexión.
##   3. Desde ese momento la partida va directa entre los equipos: el servidor no la ve.
## Lo crea y lo borra NetSession, que recibe `peer` como cualquier otro transporte.

signal opened                      ## Anfitrión: sala lista · Invitado: ya negocia con el anfitrión.
signal failed(reason: String)

## Dirección pública del servidor de salas. La clave es "publicable": puede ir en el juego.
const URL: String = "https://csgjptlbzzqdiifyviui.supabase.co"
const KEY: String = "sb_publishable_IEgYnSOpIXpEG6C09Nxs_w_67hwN4Jt"
const ICE: Array[Dictionary] = [{"urls": ["stun:stun.l.google.com:19302", "stun:stun.cloudflare.com:3478"]}]
const CODE_LEN: int = 6
const JOIN_TIMEOUT_S: float = 30.0
const SYNC_FAST_S: float = 0.7     # alguien se está conectando
const SYNC_IDLE_S: float = 2.5     # sala abierta esperando gente
const SYNC_FULL_S: float = 20.0    # sala llena: solo avisar que sigue viva
const MAX_FAILS: int = 6
const REQUEST_TIMEOUT_S: float = 12.0
## Un cuadro congelado (cargar, compilar gráficos en la web) cuenta como mucho esto en los plazos.
const MAX_STEP_S: float = 0.5
const ERRORS: Dictionary = {
	"no_existe": "No hay ninguna sala con ese código. Revísalo o pide uno nuevo.",
	"version": "La sala usa otra versión del juego. Todos deben tener la última: recarguen la página o descarguen la app de nuevo.",
	"lleno": "No se pudo entrar: demasiada gente en este momento. Prueba en un minuto.",
	"red": "Sin conexión con el servidor de salas. Revisa tu internet y prueba otra vez.",
	"tiempo": "No se logró la conexión directa con el anfitrión. Prueben con otra red (los datos móviles y las redes de empresa suelen bloquearla).",
}

var code: String = ""
var peer: WebRTCMultiplayerPeer = null
var host: bool = false
var my_id: int = 1
var full: bool = false             # NetSession: no quedan espacios

var _secret: String = ""
var _after: int = 0
var _out: Array = []
var _conns: Dictionary = {}        # peer → WebRTCPeerConnection
var _trying: Dictionary = {}       # peer → segundos negociando
var _linked: Dictionary = {}       # peer → true cuando ya está en la partida
var _wait: float = 0.0
var _busy: bool = false
var _fails: int = 0
var _closed: bool = false
var _base: String = server_url()

func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

static func server_url() -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--salas="):
			return a.trim_prefix("--salas=")
	return URL

## false mientras URL esté vacía: el juego esconde las salas en vez de mostrar algo que falla.
static func configured() -> bool:
	return server_url() != ""

## El navegador trae WebRTC; en PC lo pone la extensión addons/webrtc.
static func supported() -> bool:
	return OS.has_feature("web") or ClassDB.class_exists(&"WebRTCLibPeerConnection")

## Deja solo las cifras: "482 913" y "482-913" valen igual.
static func clean_code(text: String) -> String:
	var out: String = ""
	for c: String in text:
		if c >= "0" and c <= "9":
			out += c
	return out.left(CODE_LEN)

static func pretty_code(c: String) -> String:
	return c.left(3) + " " + c.substr(3) if c.length() == CODE_LEN else c

# =====================================================================
# Abrir y cerrar
# =====================================================================
func create(version: String) -> void:
	host = true
	var r: Dictionary = await _rpc("sala_crear", {"p_version": version})
	if _closed:
		_close_room(r)
		return
	if not bool(r.get("ok", false)):
		_fail(String(r.get("error", "red")))
		return
	code = String(r.code)
	_secret = String(r.secret)
	peer = WebRTCMultiplayerPeer.new()
	if peer.create_server(_channels()) != OK:
		_fail("red")
		return
	opened.emit()

func join(p_code: String, version: String) -> void:
	code = clean_code(p_code)
	var r: Dictionary = await _rpc("sala_entrar", {"p_code": code, "p_version": version})
	if _closed:
		return
	if not bool(r.get("ok", false)):
		_fail(String(r.get("error", "red")))
		return
	_secret = String(r.secret)
	my_id = int(r.peer)
	peer = WebRTCMultiplayerPeer.new()
	if peer.create_client(my_id, _channels()) != OK or _connect_to(1) == null:
		_fail("red")
		return
	opened.emit()

## Deja de atender la sala y se borra sola. No cierra `peer` (eso es de NetSession).
func shutdown() -> void:
	if _closed:
		return
	_closed = true
	_conns.clear()
	if host and _secret != "":
		await _close_room({"ok": true, "code": code, "secret": _secret})
	queue_free()

func _close_room(r: Dictionary) -> void:
	if host and bool(r.get("ok", false)):
		await _rpc("sala_cerrar", {"p_code": r.code, "p_secret": r.secret})

func _fail(error: String) -> void:
	if not _closed:
		failed.emit(String(ERRORS.get(error, ERRORS["red"])))

## Mismos canales que usa NetGame: instantáneas y entrada en orden, efectos sin orden.
func _channels() -> Array:
	return [MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED, MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED,
		MultiplayerPeer.TRANSFER_MODE_UNRELIABLE]

# =====================================================================
# Negociación
# =====================================================================
func mark_linked(id: int) -> void:
	_linked[id] = true
	_trying.erase(id)

func forget(id: int) -> void:
	_linked.erase(id)
	_trying.erase(id)
	_conns.erase(id)

func _connect_to(id: int) -> WebRTCPeerConnection:
	var c := WebRTCPeerConnection.new()
	if c.initialize({"iceServers": ICE}) != OK:
		return null
	c.session_description_created.connect(_on_description.bind(id))
	c.ice_candidate_created.connect(_on_candidate.bind(id))
	if peer.add_peer(c, id) != OK:
		return null
	_conns[id] = c
	_trying[id] = 0.0
	return c

func _on_description(type: String, sdp: String, id: int) -> void:
	if _closed or not _conns.has(id):
		return
	(_conns[id] as WebRTCPeerConnection).set_local_description(type, sdp)
	_send(id, {"k": "sdp", "t": type, "s": sdp})

func _on_candidate(media: String, index: int, candidate: String, id: int) -> void:
	if not _closed:
		_send(id, {"k": "ice", "m": media, "i": index, "c": candidate})

func _send(id: int, data: Dictionary) -> void:
	_out.append({"to": str(id), "d": data})
	_wait = minf(_wait, 0.15)      # junta los candidatos que salen seguidos

func _receive(from: int, d: Dictionary) -> void:
	match String(d.get("k", "")):
		"join":
			if not host or _conns.has(from):
				return
			if full:
				_send(from, {"k": "full"})
				return
			var c: WebRTCPeerConnection = _connect_to(from)
			if c != null:
				c.create_offer()
		"sdp":
			if _conns.has(from):
				(_conns[from] as WebRTCPeerConnection).set_remote_description(String(d.get("t", "")), String(d.get("s", "")))
		"ice":
			if _conns.has(from):
				(_conns[from] as WebRTCPeerConnection).add_ice_candidate(String(d.get("m", "")), int(d.get("i", 0)), String(d.get("c", "")))
		"full":
			if not host and not _closed:
				failed.emit("La sala ya está completa (%d jugadores)." % NetSession.MAX_PLAYERS)

func _process(delta: float) -> void:
	if _closed or peer == null:
		return
	_check_timeouts(minf(delta, MAX_STEP_S))
	if _closed or (not host and _linked.has(1)):
		return                     # el invitado conectado ya no necesita el servidor
	_wait -= delta
	if _wait <= 0.0 and not _busy:
		_sync()

func _check_timeouts(step: float) -> void:
	for id: int in _trying.keys():
		_trying[id] = float(_trying[id]) + step
		if float(_trying[id]) < JOIN_TIMEOUT_S:
			continue
		if not host:
			_fail("tiempo")
			return
		forget(id)
		if peer.has_peer(id):
			peer.remove_peer(id)

func _sync() -> void:
	_busy = true
	var batch: Array = _out.slice(0, 40)
	_out = _out.slice(40)
	var r: Dictionary = await _rpc("sala_sync", {"p_code": code, "p_secret": _secret, "p_after": _after, "p_out": batch})
	_busy = false
	if _closed:
		return
	if not bool(r.get("ok", false)):
		_out = batch + _out
		_fails += 1
		_wait = 1.5
		if not host and (_fails >= MAX_FAILS or String(r.get("error", "")) == "no_existe"):
			_fail(String(r.get("error", "red")))
		return                     # al anfitrión no se le corta la partida en curso
	_fails = 0
	_wait = 0.15 if not _out.is_empty() else (SYNC_FAST_S if not host or not _trying.is_empty() else (SYNC_FULL_S if full else SYNC_IDLE_S))
	for m: Variant in r.get("in", []):
		if m is Dictionary and m.get("d") is Dictionary and int(m.id) > _after:
			_after = int(m.id)
			_receive(int(m["from"]), m.d)
			if _closed:
				return

func _rpc(fn: String, args: Dictionary) -> Dictionary:
	if _base == "":
		return {"ok": false, "error": "red"}
	var http := HTTPRequest.new()
	add_child(http)
	var box: Array = []
	http.request_completed.connect(func(result: int, status: int, _h: PackedStringArray, body: PackedByteArray) -> void:
		box.assign([result, status, body]))
	if http.request(_base + "/rest/v1/rpc/" + fn, ["Content-Type: application/json", "apikey: " + KEY], HTTPClient.METHOD_POST, JSON.stringify(args)) != OK:
		http.queue_free()
		return {"ok": false, "error": "red"}
	# Plazo propio: el de HTTPRequest vence de golpe si el juego se congela unos segundos.
	var waited: float = 0.0
	while box.is_empty() and waited < REQUEST_TIMEOUT_S:
		await get_tree().process_frame
		waited += minf(get_process_delta_time(), MAX_STEP_S)
	http.queue_free()
	if box.is_empty() or int(box[0]) != HTTPRequest.RESULT_SUCCESS or int(box[1]) != 200:
		push_warning("[Red] salas: %s sin respuesta válida %s" % [fn, str(box.slice(0, 2))])
		return {"ok": false, "error": "red"}
	var data: Variant = JSON.parse_string((box[2] as PackedByteArray).get_string_from_utf8())
	return data if data is Dictionary else {"ok": false, "error": "red"}
