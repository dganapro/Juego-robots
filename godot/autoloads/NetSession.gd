extends Node
## Multijugador N1 (autoload "NetSession"): cooperativo en línea de hasta 4 jugadores.
## Modelo anfitrión-jugador: quien crea la partida simula TODO (mechas, horda,
## botín, oleadas) y los demás mandan su entrada y dibujan lo que reciben.
## Transporte ENet (UDP). Para jugar entre casas sin abrir puertos: Tailscale o
## Radmin VPN (ver godot/docs/MULTIJUGADOR.md).
##
## Uso: Pausa → Multijugador, o por línea de comandos:
##   godot -- --host            crea la partida (puerto DEFAULT_PORT)
##   godot -- --join=100.64.0.5 se une a esa IP
##
## El resto del juego solo pregunta is_online() / is_host() / is_client().
## La lógica de la partida en red vive en NetGame (se crea al cargar Main).

signal status_changed(text: String)
signal peers_changed(count: int)
signal session_ended(reason: String)

const DEFAULT_PORT: int = 24680
const MAX_PLAYERS: int = 4
const MAIN_SCENE: String = "res://scenes/Main.tscn"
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
var _scene_seen: Node = null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	_parse_cmdline.call_deferred()

## ENet no existe en la build web de Godot: se instancia por nombre para que este
## script compile igual en el navegador (allí el multijugador queda desactivado).
func available() -> bool:
	return ClassDB.class_exists(&"ENetMultiplayerPeer")

func _new_enet() -> MultiplayerPeer:
	return ClassDB.instantiate(&"ENetMultiplayerPeer") as MultiplayerPeer if available() else null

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
	if role == Role.OFFLINE and _peer == null:
		return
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
	var enet_peer: Object = _peer.call(&"get_peer", id)
	if enet_peer != null:
		enet_peer.call(&"set_timeout", 0, 5000, 15000)
	_set_status("Anfitrión · puerto %d · %d/%d jugadores" % [port, slots.size() + 1, MAX_PLAYERS])
	peers_changed.emit(slots.size())
	var g: Node = net_game()
	if g != null:
		g.call(&"host_add_peer", id, free_slot)

func _on_peer_disconnected(id: int) -> void:
	if not is_host() or not slots.has(id):
		return
	var s: int = slots[id]
	slots.erase(id)
	_set_status("Anfitrión · puerto %d · %d/%d jugadores" % [port, slots.size() + 1, MAX_PLAYERS])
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
	_set_status("Conectado a %s · esperando al anfitrión…" % last_ip)
	# Partida limpia: la horda y los mechas los manda el anfitrión.
	_reload_main()

func _on_connection_failed() -> void:
	leave(false, "No se pudo conectar a %s:%d" % [last_ip, port])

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
	for a: String in OS.get_cmdline_user_args():
		if a == "--host":
			host()
		elif a.begins_with("--host="):
			host(int(a.get_slice("=", 1)))
		elif a.begins_with("--join="):
			var target: String = a.get_slice("=", 1)
			var p: int = DEFAULT_PORT
			if target.contains(":"):
				p = int(target.get_slice(":", 1))
				target = target.get_slice(":", 0)
			join(target, p)
