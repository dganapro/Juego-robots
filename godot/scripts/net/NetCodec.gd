class_name NetCodec
extends RefCounted
## Instantánea binaria del anfitrión (≈ 20 por segundo, no confiable y ordenada).
## Compacta para que 4 jugadores + 36 zombis quepan holgados en un paquete UDP:
## posiciones de zombis y velocidades en media precisión (16 bits), ángulos en 8 bits.
##
## Diccionario de entrada/salida:
##   tick, phase, wave, score, kills, time_left, alive, level (0 = Supervivencia)
##   mechas:  Array[Dictionary] (slot, alive, on_floor, aiming, melee, mode, to_mode,
##            blend, pos, vel, yaw, cam_yaw, cam_pitch, hp, hp_max, en, en_max,
##            burst, heat, overheated, melee_t, sweep, spin, lock, thrust, state)
##   zombies: Array[Dictionary] (id, type, state, plates, broken, pos, yaw, vel, hp, brk)
##   pickups: Array[Dictionary] (id, kind, rarity, pos)

const VERSION: int = 2
## Nombres de estado del mecha que viajan como índice (etiqueta del HUD).
const STATES: Array[StringName] = [&"Idle", &"Walk", &"Airborne", &"QuickBoost", &"Transform",
	&"FlightMode", &"Stagger", &"MeleeAttack", &"FullBurst", &"VehicleMode"]

const MF_ALIVE: int = 1
const MF_FLOOR: int = 2
const MF_AIM: int = 4
const MF_MELEE: int = 8
const MF_TRANSFORMING: int = 16
const MF_OVERHEAT: int = 32
const MF_BLADE: int = 64
const MF_SHIELD: int = 128

const ZF_PLATES: int = 8
const ZF_BROKEN: int = 16

static func encode(s: Dictionary) -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.big_endian = false
	b.put_u8(VERSION)
	b.put_u32(int(s.get("tick", 0)))
	b.put_u8(int(s.get("phase", 0)))
	b.put_u16(int(s.get("wave", 0)))
	b.put_u32(int(s.get("score", 0)))
	b.put_u16(int(s.get("kills", 0)) & 0xFFFF)
	b.put_half(float(s.get("time_left", 0.0)))
	b.put_u8(int(s.get("alive", 0)))
	b.put_u8(int(s.get("level", 0)))
	var mechas: Array = s.get("mechas", [])
	b.put_u8(mechas.size())
	for m: Dictionary in mechas:
		var f: int = 0
		f |= MF_ALIVE if m.get("alive", true) else 0
		f |= MF_FLOOR if m.get("on_floor", true) else 0
		f |= MF_AIM if m.get("aiming", false) else 0
		f |= MF_MELEE if m.get("melee", false) else 0
		f |= MF_TRANSFORMING if m.get("transforming", false) else 0
		f |= MF_OVERHEAT if m.get("overheated", false) else 0
		f |= MF_BLADE if m.get("blade", false) else 0
		f |= MF_SHIELD if m.get("shield", false) else 0
		b.put_u8(int(m.get("slot", 0)))
		b.put_u8(f)
		b.put_u8(int(m.get("mode", 0)))
		b.put_u8(int(m.get("to_mode", 0)))
		b.put_half(float(m.get("blend", 0.0)))
		_put_v3f(b, m.get("pos", Vector3.ZERO))
		_put_v3h(b, m.get("vel", Vector3.ZERO))
		b.put_float(float(m.get("yaw", 0.0)))
		b.put_float(float(m.get("cam_yaw", 0.0)))
		b.put_half(float(m.get("cam_pitch", 0.0)))
		b.put_float(float(m.get("hp", 0.0)))
		b.put_float(float(m.get("hp_max", 1.0)))
		b.put_half(float(m.get("en", 0.0)))
		b.put_half(float(m.get("en_max", 1.0)))
		b.put_half(float(m.get("burst", 0.0)))
		b.put_half(float(m.get("heat", 0.0)))
		b.put_half(float(m.get("melee_t", 0.0)))
		b.put_8(clampi(int(m.get("sweep", 1)), -127, 127))
		b.put_half(float(m.get("spin", 0.0)))
		b.put_u16(int(m.get("lock", 0)) & 0xFFFF)
		b.put_half(float(m.get("thrust", 0.0)))
		b.put_u8(maxi(STATES.find(StringName(m.get("state", &"Idle"))), 0))
	var zs: Array = s.get("zombies", [])
	b.put_u16(zs.size())
	for z: Dictionary in zs:
		var zf: int = int(z.get("state", 0)) & 7
		zf |= ZF_PLATES if z.get("plates", false) else 0
		zf |= ZF_BROKEN if z.get("broken", false) else 0
		zf |= (int(z.get("limbs", 0)) & 7) << 5   # E17: brazos y pierna perdidos
		b.put_u16(int(z.get("id", 0)) & 0xFFFF)
		b.put_u8(int(z.get("type", 0)))
		b.put_u8(zf)
		_put_v3h(b, z.get("pos", Vector3.ZERO))
		b.put_u8(_ang8(float(z.get("yaw", 0.0))))
		_put_v3h(b, z.get("vel", Vector3.ZERO))
		b.put_u8(clampi(roundi(float(z.get("hp", 1.0)) * 255.0), 0, 255))
		b.put_u8(clampi(roundi(float(z.get("brk", 0.0)) * 255.0), 0, 255))
	var ps: Array = s.get("pickups", [])
	b.put_u8(mini(ps.size(), 255))
	for i: int in mini(ps.size(), 255):
		var p: Dictionary = ps[i]
		b.put_u16(int(p.get("id", 0)) & 0xFFFF)
		b.put_u8(int(p.get("kind", 0)))
		b.put_u8(int(p.get("rarity", 0)))
		_put_v3h(b, p.get("pos", Vector3.ZERO))
	return b.data_array

static func decode(bytes: PackedByteArray) -> Dictionary:
	var b := StreamPeerBuffer.new()
	b.big_endian = false
	b.data_array = bytes
	if bytes.size() < 16 or b.get_u8() != VERSION:
		return {}
	var s: Dictionary = {}
	s.tick = b.get_u32()
	s.phase = b.get_u8()
	s.wave = b.get_u16()
	s.score = b.get_u32()
	s.kills = b.get_u16()
	s.time_left = b.get_half()
	s.alive = b.get_u8()
	s.level = b.get_u8()
	var mechas: Array = []
	for i: int in b.get_u8():
		var m: Dictionary = {}
		m.slot = b.get_u8()
		var f: int = b.get_u8()
		m.alive = (f & MF_ALIVE) != 0
		m.on_floor = (f & MF_FLOOR) != 0
		m.aiming = (f & MF_AIM) != 0
		m.melee = (f & MF_MELEE) != 0
		m.transforming = (f & MF_TRANSFORMING) != 0
		m.overheated = (f & MF_OVERHEAT) != 0
		m.blade = (f & MF_BLADE) != 0
		m.shield = (f & MF_SHIELD) != 0
		m.mode = b.get_u8()
		m.to_mode = b.get_u8()
		m.blend = b.get_half()
		m.pos = _get_v3f(b)
		m.vel = _get_v3h(b)
		m.yaw = b.get_float()
		m.cam_yaw = b.get_float()
		m.cam_pitch = b.get_half()
		m.hp = b.get_float()
		m.hp_max = b.get_float()
		m.en = b.get_half()
		m.en_max = b.get_half()
		m.burst = b.get_half()
		m.heat = b.get_half()
		m.melee_t = b.get_half()
		m.sweep = b.get_8()
		m.spin = b.get_half()
		m.lock = b.get_u16()
		m.thrust = b.get_half()
		var si: int = b.get_u8()
		m.state = STATES[si] if si < STATES.size() else &"Idle"
		mechas.append(m)
	s.mechas = mechas
	var zs: Array = []
	for i: int in b.get_u16():
		var z: Dictionary = {}
		z.id = b.get_u16()
		z.type = b.get_u8()
		var zf: int = b.get_u8()
		z.state = zf & 7
		z.plates = (zf & ZF_PLATES) != 0
		z.broken = (zf & ZF_BROKEN) != 0
		z.limbs = zf >> 5
		z.pos = _get_v3h(b)
		z.yaw = float(b.get_u8()) / 256.0 * TAU
		z.vel = _get_v3h(b)
		z.hp = float(b.get_u8()) / 255.0
		z.brk = float(b.get_u8()) / 255.0
		zs.append(z)
	s.zombies = zs
	var ps: Array = []
	for i: int in b.get_u8():
		var p: Dictionary = {}
		p.id = b.get_u16()
		p.kind = b.get_u8()
		p.rarity = b.get_u8()
		p.pos = _get_v3h(b)
		ps.append(p)
	s.pickups = ps
	return s

static func _ang8(a: float) -> int:
	return int(roundi(fposmod(a, TAU) / TAU * 256.0)) & 0xFF

static func _put_v3f(b: StreamPeerBuffer, v: Vector3) -> void:
	b.put_float(v.x)
	b.put_float(v.y)
	b.put_float(v.z)

static func _get_v3f(b: StreamPeerBuffer) -> Vector3:
	return Vector3(b.get_float(), b.get_float(), b.get_float())

static func _put_v3h(b: StreamPeerBuffer, v: Vector3) -> void:
	b.put_half(v.x)
	b.put_half(v.y)
	b.put_half(v.z)

static func _get_v3h(b: StreamPeerBuffer) -> Vector3:
	return Vector3(b.get_half(), b.get_half(), b.get_half())
