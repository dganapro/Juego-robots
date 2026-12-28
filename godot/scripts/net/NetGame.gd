class_name NetGame
extends Node
## Partida en red (N1). NetSession lo agrega a Main al estar en línea.
##
## ANFITRIÓN (autoridad):
##   · crea un mecha por invitado (GV3.tscn con NetInput y cámara remota) y le
##     aplica la entrada que llega por red;
##   · manda ~20 instantáneas/s (NetCodec) con mechas, horda, botín y oleada;
##   · repite cada disparo como efecto visual (Projectile.net_hook);
##   · reenvía las mejoras de oleada y aplica el chasis que elige cada invitado.
## CLIENTE:
##   · su mecha y los demás son títeres (net_puppet): siguen las instantáneas;
##   · la horda y el botín son títeres visuales; WaveDirector solo refleja el estado;
##   · manda su entrada cada tick (NetInput.Sender) y su elección de chasis/mejora.
## Todo el daño, la IA y las oleadas ocurren SOLO en el anfitrión.

const GV3_SCENE: String = "res://scenes/mecha/GV3.tscn"
const SNAP_EVERY: int = 3          # ticks de física entre instantáneas (60/3 = 20 por segundo)
const CH_SNAP: int = 1
const CH_INPUT: int = 2
const CH_FX: int = 3
const SHOOTER_MECHA: int = 100000
const SPAWN_OFFSETS: Array[Vector3] = [Vector3.ZERO, Vector3(12.0, 0.0, 0.0), Vector3(-12.0, 0.0, 0.0), Vector3(0.0, 0.0, 12.0)]
const TAG_COLORS: Array[Color] = [Color(0.55, 0.92, 1.0), Color(1.0, 0.75, 0.3), Color(0.5, 1.0, 0.55), Color(1.0, 0.5, 0.8)]

var is_host: bool = false
var scene: Node
var director: WaveDirector
var local_mecha: MechaController
var hud: HUD
var pause_menu: PauseMenu

## Espacio → mecha (en el anfitrión: el propio en 0 y los invitados; en el cliente: todos).
var mechas: Dictionary = {}
## Anfitrión: peer → espacio de los invitados listos (con escena cargada).
var ready_peers: Dictionary = {}
## Anfitrión: peer → ms del último paquete de entrada (cada invitado manda uno por tick).
var _last_input_ms: Dictionary = {}
const INPUT_TIMEOUT_MS: int = 8000
## En una sala WebRTC avisa solo si alguien se corta; esto cubre a quien quedó colgado. Más
## largo porque un navegador lento puede congelarse varios segundos compilando gráficos.
const ROOM_INPUT_TIMEOUT_MS: int = 25000
## Cliente: id de red → títere.
var zombie_puppets: Dictionary = {}
var pickup_puppets: Dictionary = {}
## Diagnóstico y pruebas.
var snaps_sent: int = 0
var snaps_received: int = 0
var inputs_received: int = 0
var shots_sent: int = 0
var shots_received: int = 0
var last_snapshot_bytes: int = 0

var _tick: int = 0
var _zombie_types: Array[StringName] = []
var _zombie_data: Dictionary = {}
var _zombie_pool: Dictionary = {}       # tipo → Array[Zombie] (títeres libres)
var _pending_shots: Array = []
var _sender: NetInput.Sender = NetInput.Sender.new()
var _applying_roster: bool = false
var _dummy_shooter: StaticBody3D
var _last_hp: float = -1.0
var _last_en: float = -1.0
var _last_burst: float = -1.0
var _last_heat: float = -1.0
var _last_state: StringName = &""
## Cliente: no se aplican instantáneas hasta saber qué espacio es el propio.
var welcomed: bool = false
var _debug_log: bool = OS.get_cmdline_user_args().has("--net-log")
var _debug_botting: bool = OS.get_cmdline_user_args().has("--net-bot")

func _init() -> void:
	process_physics_priority = -20   # antes que los mechas: su cámara/entrada ya viene aplicada
	process_mode = Node.PROCESS_MODE_ALWAYS

## Prepara la escena. p_scene: raíz de Main.
func setup(p_scene: Node, p_host: bool, remove_dummies: bool = true) -> void:
	scene = p_scene
	is_host = p_host
	director = scene.find_child("WaveDirector", true, false) as WaveDirector
	hud = scene.find_child("HUD", true, false) as HUD
	pause_menu = scene.find_child("PauseMenu", true, false) as PauseMenu
	for p: Node in scene.get_tree().get_nodes_in_group(&"player"):
		if int(p.get("player_index")) == 0 and scene.is_ancestor_of(p):
			local_mecha = p as MechaController
	_load_zombie_types()
	_dummy_shooter = StaticBody3D.new()
	_dummy_shooter.name = "NetShooter"
	_dummy_shooter.collision_layer = 0
	_dummy_shooter.collision_mask = 0
	add_child(_dummy_shooter)
	# Los muñecos de práctica disparan por su cuenta: en línea no se usan.
	var enemies: Node = scene.get_node_or_null("Enemies") if remove_dummies else null
	if enemies != null:
		for e: Node in enemies.get_children():
			if e is DummyEnemy:
				e.queue_free()
	if is_host:
		_setup_host()
	else:
		_setup_client()

func _exit_tree() -> void:
	if is_host and Projectile.net_hook == Callable(self, &"_on_fire"):
		Projectile.net_hook = Callable()
	if director != null and director.net_proxy == self:
		director.net_proxy = null

# =====================================================================
# ANFITRIÓN
# =====================================================================
func _setup_host() -> void:
	if local_mecha != null:
		mechas[0] = local_mecha
		_add_tag(local_mecha, 0)
		local_mecha.chassis_changed.connect(func(_d: ChassisData) -> void: _broadcast_roster())
	Projectile.net_hook = Callable(self, &"_on_fire")
	if director != null:
		director.upgrade_offered.connect(_on_upgrade_offered)
		if OS.get_cmdline_user_args().has("--net-autostart") and not director.is_running():
			if hud != null and hud.is_hangar_screen_open():
				hud.hangar_screen.close(true)
			director.start()
	# Reinicio de escena con invitados ya conectados: vuelven a entrar al instante.
	for peer: int in NetSession.slots:
		var slot: int = int(NetSession.slots[peer])
		ready_peers[peer] = slot
		host_spawn_remote(slot)
		_s_welcome.rpc_id(peer, slot)
	_broadcast_roster()

## Invitado conectado (aún cargando su escena): se crea su mecha al avisar que está listo.
func host_add_peer(_peer: int, _slot: int) -> void:
	pass

func host_remove_peer(peer: int, slot: int) -> void:
	ready_peers.erase(peer)
	_last_input_ms.erase(peer)
	var m: MechaController = mechas.get(slot)
	if m != null and m != local_mecha:
		mechas.erase(slot)
		m.queue_free()
	_broadcast_roster()

## Crea el mecha de un invitado. Devuelve el nodo (pruebas).
func host_spawn_remote(slot: int) -> MechaController:
	if mechas.has(slot):
		return mechas[slot]
	var m := (load(GV3_SCENE) as PackedScene).instantiate() as MechaController
	m.name = "Player%d" % (slot + 1)
	m.player_index = slot
	m.input = NetInput.new(slot)
	_prepare_remote_camera(m)
	var base: Transform3D = local_mecha.global_transform if local_mecha != null else Transform3D.IDENTITY
	m.transform = Transform3D(base.basis, base.origin + SPAWN_OFFSETS[slot % SPAWN_OFFSETS.size()])
	scene.add_child(m)
	mechas[slot] = m
	_add_tag(m, slot)
	m.chassis_changed.connect(func(_d: ChassisData) -> void: _broadcast_roster())
	return m

func _prepare_remote_camera(m: MechaController) -> void:
	var rig := m.get_node("CameraRig") as CameraRig
	rig.remote_control = true
	var cam := m.get_node_or_null("CameraRig/Pitch/SpringArm3D/Camera3D") as Camera3D
	if cam != null:
		cam.current = false

## Aplica un paquete de entrada al mecha de ese espacio (también lo usan las pruebas).
func host_apply_input(slot: int, packet: Array) -> bool:
	var m: MechaController = mechas.get(slot)
	if m == null or not (m.input is NetInput):
		return false
	var ni := m.input as NetInput
	if not ni.apply_packet(packet):
		return false
	inputs_received += 1
	return true

## Retira a los invitados que llevan INPUT_TIMEOUT_MS sin mandar entrada (se cortaron).
## ENet solo revisa su plazo al reenviar y cada reenvío espera el doble que el anterior:
## con un máximo de 15 s puede tardar más de 20 en avisar.
func _drop_silent_peers() -> void:
	var now: int = Time.get_ticks_msec()
	var limit: int = ROOM_INPUT_TIMEOUT_MS if NetSession.room != null else INPUT_TIMEOUT_MS
	for peer: int in ready_peers.keys():
		if now - int(_last_input_ms.get(peer, now)) > limit:
			NetSession.drop_peer(peer)

func _host_physics() -> void:
	if Engine.get_physics_frames() % 30 == 0:
		_drop_silent_peers()
	# Cámara y correr táctil de cada invitado, antes de que su mecha lea la entrada.
	for slot: int in mechas:
		var m: MechaController = mechas[slot]
		if m == local_mecha or not is_instance_valid(m) or not (m.input is NetInput):
			continue
		var ni := m.input as NetInput
		if ni.has_packet:
			m.camera_rig.yaw = ni.cam_yaw
			m.camera_rig.pitch = ni.cam_pitch
		m.touch_sprint = ni.touch_sprint
	# El anfitrión no mueve su mecha mientras tiene un menú abierto (el juego sigue).
	if local_mecha != null and local_mecha.input != null:
		local_mecha.input.enabled = not _menu_open()
	_tick += 1
	if _tick % SNAP_EVERY == 0 and not ready_peers.is_empty():
		var bytes: PackedByteArray = NetCodec.encode(build_snapshot())
		last_snapshot_bytes = bytes.size()
		for peer: int in ready_peers:
			_s_snap.rpc_id(peer, bytes)
		snaps_sent += 1
	if not _pending_shots.is_empty():
		var batch: Array = _pending_shots
		_pending_shots = []
		for peer: int in ready_peers:
			_s_shots.rpc_id(peer, batch)

## Estado completo de la partida (para NetCodec).
func build_snapshot() -> Dictionary:
	var s: Dictionary = {"tick": _tick}
	if director != null:
		s.phase = int(director.phase)
		s.wave = director.wave
		s.score = director.score
		s.kills = director.kills
		s.time_left = director.time_left()
		s.alive = director.alive_count()
		s.level = director.level.number if director.level != null else 0
	var ms: Array = []
	for slot: int in mechas:
		var m: MechaController = mechas[slot]
		if is_instance_valid(m):
			ms.append(_mecha_record(slot, m))
	s.mechas = ms
	var zs: Array = []
	if director != null:
		for z: Zombie in director._alive:
			if is_instance_valid(z) and z.active:
				zs.append({"id": z.net_id, "type": maxi(_zombie_types.find(z.data.id), 0), "state": int(z.state),
					"plates": z.plates > 0.0, "broken": z.is_broken(), "limbs": z.limbs_lost, "pos": z.global_position,
					"yaw": z.rotation.y, "vel": z.velocity, "hp": clampf(z.health / maxf(z.data.max_health, 1.0), 0.0, 1.0),
					"brk": z.break_ratio()})
	s.zombies = zs
	var ps: Array = []
	for n: Node in scene.get_tree().get_nodes_in_group(&"pickups"):
		var pk := n as PartPickup
		if pk != null and is_instance_valid(pk) and not pk.is_queued_for_deletion():
			ps.append({"id": pk.net_id, "kind": int(pk.kind), "rarity": int(pk.part.rarity) if pk.part != null else 0,
				"pos": pk.global_position})
	s.pickups = ps
	return s

func _mecha_record(slot: int, m: MechaController) -> Dictionary:
	var ws := m.get_node_or_null("WeaponSystem") as WeaponSystem
	var lock: int = 0
	var lt: Node3D = m.camera_rig.lock_target
	if is_instance_valid(lt) and lt is Zombie:
		lock = (lt as Zombie).net_id
	return {"slot": slot, "alive": m.alive, "on_floor": m.is_on_floor(), "aiming": m.aim_hold_time > 0.0,
		"blade": m.loadout.set_now == Loadout.Set.BLADE, "shield": m.loadout.raised,
		"melee": m._melee_active, "transforming": m._transforming, "mode": int(m.mode), "to_mode": int(m._transform_to),
		"blend": m._transform_blend, "pos": m.global_position, "vel": m.velocity, "yaw": m.rotation.y,
		"cam_yaw": m.camera_rig.yaw, "cam_pitch": m.camera_rig.pitch, "hp": m.health, "hp_max": m.max_health,
		"en": m.energy, "en_max": m.max_energy, "burst": m.burst, "heat": ws.heat if ws != null else 0.0,
		"overheated": ws.overheated if ws != null else false, "melee_t": m._melee_t, "sweep": m._melee_sweep,
		"spin": m._melee_spin, "lock": lock, "thrust": m.thrust_target(), "state": m.state_machine.current_name()}

## Cada disparo del anfitrión se repite como efecto en los clientes.
func _on_fire(shooter: Object, origin: Vector3, direction: Vector3, speed: float, params: Dictionary) -> void:
	if ready_peers.is_empty():
		return
	var code: int = 0
	if shooter is MechaController:
		code = SHOOTER_MECHA + (shooter as MechaController).player_index
	elif shooter is Zombie:
		code = (shooter as Zombie).net_id
	var homing: int = 0
	var h: Variant = params.get("homing", null)
	if is_instance_valid(h) and h is Zombie:
		homing = (h as Zombie).net_id
	var enemy: bool = int(params.get("mask", CollisionLayers.PLAYER_PROJECTILE_MASK)) == CollisionLayers.ENEMY_PROJECTILE_MASK
	_pending_shots.append([code, origin, direction, speed, enemy, float(params.get("size", 0.35)),
		float(params.get("length", 4.0)), params.get("color", Color(1.0, 0.8, 0.4)), float(params.get("lifetime", 2.0)),
		float(params.get("gravity", 0.0)), String(params.get("shape", "")), float(params.get("spin", 0.0)),
		bool(params.get("heavy", false)), homing, float(params.get("turn_rate", 0.0))])
	shots_sent += 1

func _on_upgrade_offered(idx: int, choices: Array) -> void:
	var peer: int = _peer_for_slot(idx)
	if peer == 0:
		return
	var ids: PackedStringArray = []
	for u: UpgradeData in choices:
		ids.append(String(u.id))
	_s_offer.rpc_id(peer, ids)

func _peer_for_slot(slot: int) -> int:
	for peer: int in ready_peers:
		if int(ready_peers[peer]) == slot:
			return peer
	return 0

func _roster() -> Dictionary:
	var r: Dictionary = {}
	for slot: int in mechas:
		var m: MechaController = mechas[slot]
		if is_instance_valid(m) and m.chassis != null:
			r[slot] = m.chassis.resource_path
	return r

func _broadcast_roster() -> void:
	if not is_host:
		return
	var r: Dictionary = _roster()
	for peer: int in ready_peers:
		_s_roster.rpc_id(peer, r)

# =====================================================================
# CLIENTE
# =====================================================================
func _setup_client() -> void:
	if director != null:
		director.net_proxy = self
	if local_mecha != null:
		_make_puppet(local_mecha, true)
		local_mecha.chassis_changed.connect(_on_local_chassis_changed)
	_c_ready.rpc_id(1)

## Convierte un mecha en títere. local = el de este jugador (cámara y HUD propios).
func _make_puppet(m: MechaController, local: bool) -> void:
	m.net_puppet = true
	m.collision_mask = CollisionLayers.SCENERY
	for n: String in ["StateMachine", "WeaponSystem", "MeleeSystem", "VehicleAbility", "Upgrades", "Build"]:
		var c: Node = m.get_node_or_null(n)
		if c != null:
			c.process_mode = Node.PROCESS_MODE_DISABLED
	if not local:
		m.input.enabled = false

func _client_puppet_for(slot: int) -> MechaController:
	if slot == NetSession.local_slot and local_mecha != null:
		return local_mecha
	if mechas.has(slot) and is_instance_valid(mechas[slot]):
		return mechas[slot]
	var m := (load(GV3_SCENE) as PackedScene).instantiate() as MechaController
	m.name = "Player%d" % (slot + 1)
	m.player_index = 10 + slot     # nunca 0: el HUD y los controles táctiles son del jugador local
	m.input = MechaInput.new(-1, m.player_index)
	_prepare_remote_camera(m)
	scene.add_child(m)
	_make_puppet(m, false)
	m.input.enabled = false
	mechas[slot] = m
	_add_tag(m, slot)
	return m

func _client_physics() -> void:
	if local_mecha == null or not is_instance_valid(local_mecha):
		return
	var rig: CameraRig = local_mecha.camera_rig
	var packet: Array = _sender.build(local_mecha.input, rig.yaw, rig.pitch, local_mecha.touch_sprint, _menu_open())
	_c_input.rpc_id(1, packet)

## Aplica una instantánea decodificada (también la usan las pruebas).
func client_apply_snapshot(s: Dictionary) -> void:
	if s.is_empty():
		return
	snaps_received += 1
	if director != null:
		director.net_apply(int(s.phase), int(s.wave), int(s.score), int(s.kills), float(s.time_left), int(s.alive), int(s.get("level", 0)))
	# Horda primero: los mechas pueden fijar zombis como blanco.
	var seen: Dictionary = {}
	for z: Dictionary in s.zombies:
		var id: int = int(z.id)
		seen[id] = true
		var p: Zombie = zombie_puppets.get(id)
		if p == null or not is_instance_valid(p) or not p.active:
			p = _take_zombie_puppet(int(z.type))
			if p == null:
				continue
			p.activate(z.pos)
			p.net_id = id
			p.rotation.y = float(z.yaw)
			zombie_puppets[id] = p
		p.net_target = z
	for id: int in zombie_puppets.keys():
		if not seen.has(id):
			var dz: Zombie = zombie_puppets[id]
			if is_instance_valid(dz):
				dz.net_kill()
			zombie_puppets.erase(id)
	for m: Dictionary in s.mechas:
		var slot: int = int(m.slot)
		var node: MechaController = _client_puppet_for(slot)
		node.net_set_target(m)
		var lock: Zombie = zombie_puppets.get(int(m.lock))
		node.camera_rig.lock_target = lock if is_instance_valid(lock) else null
		if node == local_mecha:
			_apply_local_hud(node, m)
		else:
			node.camera_rig.yaw = float(m.cam_yaw)
			node.camera_rig.pitch = float(m.cam_pitch)
	_apply_pickups(s.pickups)

func _apply_local_hud(node: MechaController, m: Dictionary) -> void:
	node.max_health = float(m.hp_max)
	node.max_energy = float(m.en_max)
	var hp: float = float(m.hp)
	if not is_equal_approx(hp, _last_hp):
		if _last_hp >= 0.0 and hp < _last_hp:
			node.camera_rig.add_trauma(clampf((_last_hp - hp) * 0.004, 0.05, 0.5))
		_last_hp = hp
		node.health = hp
		node.health_changed.emit(hp, node.max_health)
	var en: float = float(m.en)
	if absf(en - _last_en) > 0.25:
		_last_en = en
		node.energy = en
		node.energy_changed.emit(en, node.max_energy)
	var bu: float = float(m.burst)
	if absf(bu - _last_burst) > 0.25:
		_last_burst = bu
		node.burst = bu
		node.burst_changed.emit(bu, node.burst_max)
	var ws := node.get_node_or_null("WeaponSystem") as WeaponSystem
	if ws != null and absf(float(m.heat) - _last_heat) > 0.25:
		_last_heat = float(m.heat)
		ws.heat = _last_heat
		ws.overheated = bool(m.overheated)
		ws.heat_changed.emit(ws.heat, ws.overheated)
	var st: StringName = StringName(m.state)
	if st != _last_state:
		_last_state = st
		node.state_changed.emit(st)

func _apply_pickups(list: Array) -> void:
	var seen: Dictionary = {}
	for p: Dictionary in list:
		var id: int = int(p.id)
		seen[id] = true
		var pk: PartPickup = pickup_puppets.get(id)
		if pk == null or not is_instance_valid(pk):
			pk = PartPickup.new()
			pk.net_puppet = true
			pk.kind = int(p.kind) as PartPickup.Kind
			if pk.kind == PartPickup.Kind.PART:
				pk.part = PartData.new()
				pk.part.rarity = int(p.rarity) as PartData.Rarity
			pk.name = "NetPickup"
			FX._root().add_child(pk)
			pk.global_position = p.pos
			pickup_puppets[id] = pk
		pk.net_target = p.pos
	for id: int in pickup_puppets.keys():
		if not seen.has(id):
			var old: PartPickup = pickup_puppets[id]
			if is_instance_valid(old):
				FX.impact(old.global_position, Vector3.UP, Color(0.6, 1.0, 0.7), false)
				old.queue_free()
			pickup_puppets.erase(id)

## Disparo visual: mismo proyectil, sin daño (el daño ya lo resolvió el anfitrión).
func client_apply_shot(a: Array) -> void:
	if a.size() < 15:
		return
	shots_received += 1
	var code: int = int(a[0])
	var shooter: CollisionObject3D = _dummy_shooter
	if code >= SHOOTER_MECHA:
		var sm: MechaController = _mecha_by_player_index(code - SHOOTER_MECHA)
		if sm != null:
			shooter = sm
	elif code > 0:
		var sz: Zombie = zombie_puppets.get(code)
		if is_instance_valid(sz):
			shooter = sz
	var params: Dictionary = {"damage": 0.0, "mask": CollisionLayers.ENEMY_PROJECTILE_MASK if a[4] else CollisionLayers.PLAYER_PROJECTILE_MASK,
		"size": a[5], "length": a[6], "color": a[7], "lifetime": a[8], "gravity": a[9], "shape": a[10], "spin": a[11],
		"heavy": a[12], "turn_rate": a[14]}
	var hz: Zombie = zombie_puppets.get(int(a[13]))
	if is_instance_valid(hz):
		params["homing"] = hz
	Projectile.fire(shooter, a[1], a[2], float(a[3]), params)

## Mecha por espacio de red (en el anfitrión player_index == espacio).
func _mecha_by_player_index(slot: int) -> MechaController:
	var m: MechaController = local_mecha if (not is_host and slot == NetSession.local_slot) else mechas.get(slot)
	return m if is_instance_valid(m) else null

func _take_zombie_puppet(type_idx: int) -> Zombie:
	if type_idx < 0 or type_idx >= _zombie_types.size():
		return null
	var id: StringName = _zombie_types[type_idx]
	var pool: Array = _zombie_pool.get(id, [])
	for z: Zombie in pool:
		if is_instance_valid(z) and z.is_free():
			return z
	var nz: Zombie = Zombie.create(_zombie_data[id])
	nz.net_puppet = true
	(director as Node if director != null else self).add_child(nz)
	pool.append(nz)
	_zombie_pool[id] = pool
	return nz

func _on_local_chassis_changed(d: ChassisData) -> void:
	if _applying_roster or d == null or is_host:
		return
	_c_chassis.rpc_id(1, d.resource_path)

## El jugador eligió una mejora (WaveDirector.choose_upgrade con net_proxy).
func request_upgrade(choice: int) -> void:
	_c_upgrade.rpc_id(1, choice)

func client_apply_roster(r: Dictionary) -> void:
	_applying_roster = true
	for k: Variant in r:
		var slot: int = int(k)
		var node: MechaController = _client_puppet_for(slot)
		var path: String = String(r[k])
		if node.chassis == null or node.chassis.resource_path != path:
			var data := load(path) as ChassisData
			if data != null:
				node.apply_chassis(data)
	# Quien ya no está en la lista se fue de la partida.
	for slot: int in mechas.keys():
		if not r.has(slot) and mechas[slot] != local_mecha:
			(mechas[slot] as Node).queue_free()
			mechas.erase(slot)
	_applying_roster = false

# =====================================================================
# Común
# =====================================================================
func _physics_process(_delta: float) -> void:
	if not NetSession.is_online():
		return
	if is_host:
		_host_physics()
	else:
		_debug_bot()
		_client_physics()
	if _debug_log and Engine.get_physics_frames() % 120 == 0:
		print("[Red] ", debug_line())

## Resumen para diagnóstico (--net-log).
func debug_line() -> String:
	var zc: int = director.alive_count() if director != null else 0
	var lp: Vector3 = local_mecha.global_position if local_mecha != null else Vector3.ZERO
	return "%s · mechas %d · zombis %d · instantáneas env %d rec %d (%d B) · entradas %d · disparos env %d rec %d · ola %d · local %.1f,%.1f,%.1f" % [
		"anfitrión" if is_host else "cliente J%d" % (NetSession.local_slot + 1), mechas.size(),
		zc if is_host else zombie_puppets.size(), snaps_sent, snaps_received, last_snapshot_bytes, inputs_received,
		shots_sent, shots_received, director.wave if director != null else 0, lp.x, lp.y, lp.z]

## --net-bot (pruebas de humo sin teclado): avanza y dispara a ratos.
func _debug_bot() -> void:
	if not _debug_botting:
		return
	var f: int = Engine.get_physics_frames()
	if f % 240 == 0:
		Input.action_press(&"move_forward")
	elif f % 240 == 120:
		Input.action_release(&"move_forward")
	if f % 30 == 0:
		Input.action_press(&"fire_primary")
	elif f % 30 == 20:
		Input.action_release(&"fire_primary")

func _menu_open() -> bool:
	return (pause_menu != null and pause_menu.visible) or (hud != null and hud.is_hangar_screen_open())

func _load_zombie_types() -> void:
	for f: String in ResourceLoader.list_directory("res://data/zombies/"):
		if f.ends_with(".tres") or f.ends_with(".res"):
			var z := load("res://data/zombies/" + f) as ZombieData
			if z != null:
				_zombie_data[z.id] = z
	_zombie_types.assign(_zombie_data.keys())
	_zombie_types.sort()

## Etiqueta J1..J4 sobre cada mecha.
func _add_tag(m: MechaController, slot: int) -> void:
	if m.get_node_or_null("NetTag") != null:
		return
	var l := Label3D.new()
	l.name = "NetTag"
	l.text = "J%d" % (slot + 1)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.pixel_size = 0.0016
	l.font_size = 28
	l.outline_size = 8
	l.modulate = TAG_COLORS[slot % TAG_COLORS.size()]
	l.position = Vector3(0.0, 11.0, 0.0)
	m.add_child(l)

# =====================================================================
# RPC
# =====================================================================
@rpc("any_peer", "call_remote", "reliable")
func _c_ready() -> void:
	if not is_host:
		return
	var peer: int = multiplayer.get_remote_sender_id()
	if not NetSession.slots.has(peer):
		return
	var slot: int = int(NetSession.slots[peer])
	ready_peers[peer] = slot
	_last_input_ms[peer] = Time.get_ticks_msec()
	host_spawn_remote(slot)
	_s_welcome.rpc_id(peer, slot)
	_broadcast_roster()

@rpc("authority", "call_remote", "reliable")
func _s_welcome(slot: int) -> void:
	client_welcome(slot)

func client_welcome(slot: int) -> void:
	welcomed = true
	NetSession.client_set_slot(slot)
	if local_mecha != null:
		mechas[slot] = local_mecha
		_add_tag(local_mecha, slot)

@rpc("authority", "call_remote", "reliable")
func _s_roster(r: Dictionary) -> void:
	client_apply_roster(r)

@rpc("any_peer", "call_remote", "unreliable_ordered", CH_INPUT)
func _c_input(packet: Array) -> void:
	if not is_host:
		return
	var peer: int = multiplayer.get_remote_sender_id()
	if ready_peers.has(peer):
		_last_input_ms[peer] = Time.get_ticks_msec()
		host_apply_input(int(ready_peers[peer]), packet)

@rpc("authority", "call_remote", "unreliable_ordered", CH_SNAP)
func _s_snap(bytes: PackedByteArray) -> void:
	if welcomed:
		client_apply_snapshot(NetCodec.decode(bytes))

@rpc("authority", "call_remote", "unreliable", CH_FX)
func _s_shots(batch: Array) -> void:
	if not welcomed:
		return
	for a: Variant in batch:
		if a is Array:
			client_apply_shot(a)

@rpc("any_peer", "call_remote", "reliable")
func _c_chassis(path: String) -> void:
	var peer: int = multiplayer.get_remote_sender_id()
	if not is_host or not ready_peers.has(peer) or not path.begins_with("res://data/chassis/"):
		return
	var m: MechaController = mechas.get(int(ready_peers[peer]))
	var data := load(path) as ChassisData
	if m != null and data != null:
		m.apply_chassis(data)

@rpc("authority", "call_remote", "reliable")
func _s_offer(ids: PackedStringArray) -> void:
	if local_mecha == null or director == null:
		return
	var up := local_mecha.get_node_or_null("Upgrades") as UpgradeManager
	if up == null:
		return
	var choices: Array = []
	for id: String in ids:
		for u: UpgradeData in up.catalog:
			if String(u.id) == id:
				choices.append(u)
	if not choices.is_empty():
		director.net_offer(choices)

@rpc("any_peer", "call_remote", "reliable")
func _c_upgrade(choice: int) -> void:
	var peer: int = multiplayer.get_remote_sender_id()
	if is_host and director != null and ready_peers.has(peer):
		director.choose_upgrade(int(ready_peers[peer]), choice)
