extends Node
## Multijugador N1 (autoload "NetSession"): cooperativo en línea de hasta 4 jugadores.
## Modelo anfitrión-jugador: quien crea la partida simula TODO (mechas, horda,
## botín, oleadas) y los demás mandan su entrada y dibujan lo que reciben.
## Dos transportes:
##   · SALA con código (WebRTC, RoomLink): app de Windows y navegador, misma red o
##     entre casas, sin VPN. Es la forma normal de jugar.
##   · IP directa (ENet, UDP): solo PC, red local o VPN (ver godot/docs/MULTIJUGADOR.md).
##
## Uso: Pausa → Multijugador, o por línea de comandos:
##   godot -- --sala-crear      crea una sala (imprime el código)
##   godot -- --sala=482913     entra a esa sala (en la web: ?sala=482913)
##   godot -- --host            crea la partida (puerto DEFAULT_PORT)
##   godot -- --join=100.64.0.5 se une a esa IP
##
## El resto del juego solo pregunta is_online() / is_host() / is_client().
## La lógica de la partida en red vive en NetGame (se crea al cargar Main).

signal status_changed(text: String)
signal peers_changed(count: int)
signal session_ended(reason: String)
signal update_found

const DEFAULT_PORT: int = 24680
const MAX_PLAYERS: int = 4
const MAIN_SCENE: String = "res://scenes/Main.tscn"
## La Release de Windows trae version.json con la huella de su .exe (windows-build.yml).
const RELEASE_URL: String = "https://github.com/dganapro/Juego-robots/releases/latest"
const NET_GAME_SCRIPT: String = "res://scripts/net/NetGame.gd"

enum Role { OFFLINE, HOST, CLIENT }

var role: Role = Role.OFFLINE
var status: String = "Sin conexión"
var last_ip: String = "127.0.0.1"
var port: int = DEFAULT_PORT
## peer_id → espacio de jugador (0 = anfitrión, 1..3 = invitados). Lo decide el anfitrión.
var slots: Dictionary = {}
## Espacio de ESTE equipo (0 en el anfitrión; el que asigne el anfitrión en un cliente).
var local_slot: int = 0
var _peer: MultiplayerPeer = null
## Sala con código (null = sin sala o partida por IP).
var room: RoomLink = null
var _build: Dictionary = {}
var _scene_seen: Node = null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	_parse_cmdline.call_deferred()
	_check_update.call_deferred()

## Partida por IP (ENet): solo PC. En el navegador la clase puede existir, pero no hay UDP;
## se instancia por nombre para que este script compile igual allí.
func available() -> bool:
	return not OS.has_feature("web") and ClassDB.class_exists(&"ENetMultiplayerPeer")

func _new_enet() -> MultiplayerPeer:
	return ClassDB.instantiate(&"ENetMultiplayerPeer") as MultiplayerPeer if available() else null

## Versión del código (la graba addons/build_id al exportar). En el editor: "dev".
func build_id() -> String:
	return String(_build_info().get("id", "dev"))

func build_date() -> String:
	return String(_build_info().get("date", ""))

func _build_info() -> Dictionary:
	if _build.is_empty():
		var v: Variant = null
		if FileAccess.file_exists("res://build_id.json"):
			v = JSON.parse_string(FileAccess.get_file_as_string("res://build_id.json"))
		_build = v if v is Dictionary else {"id": "dev"}
	return _build

func room_code() -> String:
	return room.code if room != null and is_host() else ""

## Lo que se copia para invitar: enlace en la web, código en la app.
func invite_text() -> String:
	var c: String = room_code()
	if OS.has_feature("web"):
		return String(JavaScriptBridge.eval("location.origin + location.pathname", true)) + "?sala=" + c
	return c

var update_available: bool = false

## La web se actualiza sola; la app avisa si hay una Release más nueva que ella.
func _check_update() -> void:
	if OS.has_feature("web") or build_id() == "dev" or DisplayServer.get_name() == "headless":
		return
	var http := HTTPRequest.new()
	http.timeout = 12.0
	add_child(http)
	if http.request(RELEASE_URL + "/download/version.json") == OK:
		var res: Array = await http.request_completed
		if int(res[0]) == HTTPRequest.RESULT_SUCCESS and int(res[1]) == 200:
			var v: Variant = JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())
			if v is Dictionary and is_newer(v, _build_info()):
				update_available = true
				update_found.emit()
	http.queue_free()

static func is_newer(theirs: Dictionary, mine: Dictionary) -> bool:
	return String(theirs.get("id", "")) != "" and theirs.get("id") != mine.get("id") and String(theirs.get("date", "")) > String(mine.get("date", ""))

func open_download() -> void:
	OS.shell_open(RELEASE_URL)

## Pidiendo la sala o negociando la conexión.
func is_connecting() -> bool:
	return (room != null and room.peer == null) or (is_client() and _peer != null \
		and _peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED)

func is_online() -> bool:
	return role != Role.OFFLINE

func is_host() -> bool:
	return role == Role.HOST

func is_client() -> bool:
	return role == Role.CLIENT

## En línea la pausa y el hangar NO detienen el juego (los demás siguen jugando).
func blocks_pause() -> bool:
	return is_online()

func player_count() -> int:
	return slots.size() + 1 if is_host() else 1

# =====================================================================
# Crear / unirse / salir
# =====================================================================
func host_room() -> void:
	if not _open_room():
		return
	_set_status("Creando la sala…")
	room.create(build_id())

func join_room(code: String) -> void:
	code = RoomLink.clean_code(code)
	if code.length() != RoomLink.CODE_LEN:
		_set_status("Escribe las %d cifras del código de la sala" % RoomLink.CODE_LEN)
		return
	if not _open_room():
		return
	_set_status("Buscando la sala %s…" % RoomLink.pretty_code(code))
	room.join(code, build_id())

func _open_room() -> bool:
	leave(false)
	if not RoomLink.configured():
		_set_status("Las salas con código llegan pronto.")
		return false
	if not RoomLink.supported():
		_set_status("Falta la conexión en línea: vuelve a descargar el juego completo (el .dll va junto al .exe)")
		return false
	room = RoomLink.new()
	room.name = "RoomLink"
	add_child(room)
	room.opened.connect(_on_room_opened)
	room.failed.connect(_on_room_failed)
	return true

func _on_room_opened() -> void:
	_peer = room.peer
	multiplayer.multiplayer_peer = _peer
	if room.host:
		role = Role.HOST
		local_slot = 0
		slots.clear()
		_set_status(_host_status())
		_attach_game()
	else:
		role = Role.CLIENT
		_set_status("Sala encontrada · conectando con el anfitrión…")

func _on_room_failed(reason: String) -> void:
	leave(false, reason)

func _host_status() -> String:
	var n: int = slots.size() + 1
	if room != null:
		return "Sala %s · %d/%d jugadores%s" % [RoomLink.pretty_code(room.code), n, MAX_PLAYERS, " · pasa el código a tus amigos" if n == 1 else ""]
	return "Anfitrión · puerto %d · %d/%d jugadores" % [port, n, MAX_PLAYERS]

func host(p_port: int = DEFAULT_PORT) -> Error:
	leave(false)
	var peer: MultiplayerPeer = _new_enet()
	if peer == null:
		_set_status("El multijugador necesita la versión de PC (en el navegador no está disponible)")
		return ERR_UNAVAILABLE
	var err: Error = peer.call(&"create_server", p_port, MAX_PLAYERS - 1)
	if err != OK:
		_set_status("No se pudo crear la partida (puerto %d ocupado?)" % p_port)
		return err
	port = p_port
	_peer = peer
	multiplayer.multiplayer_peer = peer
	role = Role.HOST
	local_slot = 0
	slots.clear()
	_set_status("Anfitrión · puerto %d · esperando amigos (1/%d)" % [p_port, MAX_PLAYERS])
	_attach_game()
	return OK

func join(ip: String, p_port: int = DEFAULT_PORT) -> Error:
	leave(false)
	ip = ip.strip_edges()
	if ip == "":
		_set_status("Escribe la IP del anfitrión")
		return ERR_INVALID_PARAMETER
	var peer: MultiplayerPeer = _new_enet()
	if peer == null:
		_set_status("El multijugador necesita la versión de PC (en el navegador no está disponible)")
		return ERR_UNAVAILABLE
	var err: Error = peer.call(&"create_client", ip, p_port)
	if err != OK:
		_set_status("No se pudo conectar a %s:%d" % [ip, p_port])
		return err
	last_ip = ip
	port = p_port
	_peer = peer
	multiplayer.multiplayer_peer = peer
	role = Role.CLIENT
	_set_status("Conectando a %s:%d…" % [ip, p_port])
	return OK

## Sale de la partida en red. reload = true vuelve a una partida local limpia.
func leave(reload: bool = true, reason: String = "") -> void:
	if role == Role.OFFLINE and _peer == null and room == null:
		return
	if room != null:
		var old: RoomLink = room
		room = null
		old.opened.disconnect(_on_room_opened)
		old.failed.disconnect(_on_room_failed)
		old.shutdown()
	var was_client: bool = role == Role.CLIENT
	if _peer != null:
		_peer.close()
	_peer = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	role = Role.OFFLINE
	slots.clear()
	local_slot = 0
	_set_status(reason if reason != "" else "Sin conexión")
	peers_changed.emit(0)
	session_ended.emit(reason)
	var g: Node = net_game()
	if g != null:
		g.queue_free()
	if reload and was_client:
		_reload_main()

# =====================================================================
# Señales de ENet
# =====================================================================
func _on_peer_connected(id: int) -> void:
	if not is_host():
		return
	var used: Array = slots.values()
	var free_slot: int = -1
	for s: int in range(1, MAX_PLAYERS):
		if not used.has(s):
			free_slot = s
			break
	if free_slot < 0:
		_peer.disconnect_peer(id)
		return
	slots[id] = free_slot
	# Si un invitado se corta sin despedirse, ENet puede tardar hasta 30 s en notarlo y su
	# mecha queda parada. 15 s da margen a un PC lento que está cargando la escena.
	if room == null:
		var enet_peer: Object = _peer.call(&"get_peer", id)
		if enet_peer != null:
			enet_peer.call(&"set_timeout", 0, 5000, 15000)
	else:
		room.mark_linked(id)
		room.full = slots.size() >= MAX_PLAYERS - 1
	_set_status(_host_status())
	peers_changed.emit(slots.size())
	var g: Node = net_game()
	if g != null:
		g.call(&"host_add_peer", id, free_slot)

func _on_peer_disconnected(id: int) -> void:
	if not is_host() or not slots.has(id):
		return
	var s: int = slots[id]
	slots.erase(id)
	if room != null:
		room.forget(id)
		room.full = false
	_set_status(_host_status())
	peers_changed.emit(slots.size())
	var g: Node = net_game()
	if g != null:
		g.call(&"host_remove_peer", id, s)

## Anfitrión: corta a un invitado que dejó de responder (lo decide NetGame).
func drop_peer(id: int) -> void:
	if not is_host() or not slots.has(id):
		return
	_peer.disconnect_peer(id, true)   # forzado: ENet no emite peer_disconnected
	_on_peer_disconnected(id)

func _on_connected() -> void:
	if room != null:
		room.mark_linked(1)
	_set_status("Conectado · esperando al anfitrión…")
	# Partida limpia: la horda y los mechas los manda el anfitrión.
	_reload_main()

func _on_connection_failed() -> void:
	leave(false, String(RoomLink.ERRORS["tiempo"]) if room != null else "No se pudo conectar a %s:%d" % [last_ip, port])

func _on_server_disconnected() -> void:
	leave(true, "El anfitrión cerró la partida")

## El anfitrión le asigna su espacio a este cliente.
func client_set_slot(s: int) -> void:
	local_slot = s
	_set_status("En línea · eres el jugador %d" % (s + 1))

# =====================================================================
# Escena y NetGame
# =====================================================================
func _process(_delta: float) -> void:
	var cs: Node = get_tree().current_scene
	if cs != _scene_seen:
		_scene_seen = cs
		if is_online():
			_attach_game.call_deferred()

func net_game() -> Node:
	var cs: Node = get_tree().current_scene
	if cs == null:
		return null
	return cs.get_node_or_null("NetGame")

func _attach_game() -> void:
	var cs: Node = get_tree().current_scene
	if cs == null or not is_online() or cs.get_node_or_null("NetGame") != null:
		return
	if cs.find_child("WaveDirector", true, false) == null:
		return  # no es la escena de juego (StressBench, pruebas…)
	var g: Node = (load(NET_GAME_SCRIPT) as GDScript).new()
	g.name = "NetGame"
	cs.add_child(g)
	g.call(&"setup", cs, role == Role.HOST)

func _reload_main() -> void:
	FX.ribbon_clear_all()
	get_tree().paused = false
	var cs: Node = get_tree().current_scene
	if cs != null and cs.scene_file_path == MAIN_SCENE:
		get_tree().reload_current_scene()
	else:
		get_tree().change_scene_to_file(MAIN_SCENE)

func _set_status(text: String) -> void:
	status = text
	print("[Red] ", text)
	status_changed.emit(text)

func _parse_cmdline() -> void:
	if OS.has_feature("web"):
		# Enlace de invitación: …/horda/?sala=482913
		var q: Variant = JavaScriptBridge.eval("new URLSearchParams(location.search).get('sala') || ''", true)
		if q is String and RoomLink.clean_code(q).length() == RoomLink.CODE_LEN:
			join_room(q)
			return
	for a: String in OS.get_cmdline_user_args():
		if a == "--host":
			host()
		elif a.begins_with("--host="):
			host(int(a.get_slice("=", 1)))
		elif a == "--sala-crear":
			host_room()
		elif a.begins_with("--sala="):
			join_room(a.get_slice("=", 1))
		elif a.begins_with("--join="):
			var target: String = a.get_slice("=", 1)
			var p: int = DEFAULT_PORT
			if target.contains(":"):
				p = int(target.get_slice(":", 1))
				target = target.get_slice(":", 0)
			join(target, p)
