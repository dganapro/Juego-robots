class_name MechaAudio
extends RefCounted
## E7 · Sonido del mecha: variantes por acción, bucles con fundido (turbina, motor, rotor,
## servos) y límite de voces para que la horda no sature el audio ni el celular.
## Los archivos salen de tools/audio/mix_sfx.py. Nombre.wav, Nombre_2.wav… son variantes:
## cada una tiene su propio reproductor (cambiar el stream de uno cortaría el que suena).

## Sonido → [polifonía por variante, posición, intervalo mínimo en ms, prioridad].
## Prioridad 0 = se omite si hay demasiadas voces; 1 = suena siempre.
const BANK: Dictionary = {
	&"SFX_Footstep": [1, Vector3(0.0, 0.3, 0.0), 60, 0], &"SFX_Landing": [1, Vector3(0.0, 0.3, 0.0), 80, 1],
	&"SFX_QuickBoost": [2, Vector3(0.0, 5.0, 1.6), 40, 1], &"SFX_ImpactMetal": [2, Vector3(0.0, 5.0, 0.0), 45, 0],
	&"SFX_FirePrimary": [3, Vector3(0.0, 5.0, -1.0), 25, 0], &"SFX_FireHeavy": [1, Vector3(0.0, 5.0, -1.0), 40, 1],
	&"SFX_Missile": [2, Vector3(0.0, 7.0, 0.0), 60, 1], &"SFX_Explosion": [1, Vector3(0.0, 4.0, 0.0), 60, 1],
	&"SFX_SwordSwing": [1, Vector3(0.0, 5.0, -1.0), 40, 1], &"SFX_SwordHit": [1, Vector3(0.0, 5.0, -2.0), 45, 1],
	&"SFX_MetalCut": [1, Vector3(0.0, 5.0, -2.0), 45, 1],
	&"SFX_Special": [1, Vector3(0.0, 5.0, 0.0), 60, 1], &"SFX_Charge": [1, Vector3(0.0, 5.0, 0.0), 60, 1],
	&"SFX_Pickup": [2, Vector3(0.0, 4.0, 0.0), 50, 0], &"SFX_Servo": [1, Vector3(0.0, 5.0, 0.0), 120, 0],
	&"SFX_Radio": [1, Vector3(0.0, 7.0, 0.0), 200, 2],
	&"SFX_Transform": [1, Vector3(0.0, 5.0, 0.0), 60, 1],
	&"SFX_TfUnlock": [1, Vector3(0.0, 5.0, 0.0), 60, 1], &"SFX_TfServo": [1, Vector3(0.0, 5.0, 0.0), 60, 1],
	&"SFX_TfLegs": [1, Vector3(0.0, 2.0, 0.0), 60, 1], &"SFX_TfArms": [1, Vector3(0.0, 5.0, 0.0), 60, 1],
	&"SFX_TfWings": [1, Vector3(0.0, 5.0, 0.0), 60, 1], &"SFX_TfLock": [1, Vector3(0.0, 4.0, 0.0), 60, 1],
	&"SFX_TfJet": [1, Vector3(0.0, 4.0, 1.6), 60, 1], &"SFX_TfEngine": [1, Vector3(0.0, 2.0, 0.0), 60, 1],
	&"SFX_TfRotor": [1, Vector3(0.0, 7.0, 0.0), 60, 1], &"SFX_TfStand": [1, Vector3(0.0, 0.5, 0.0), 60, 1],
}
const LOOPS: Dictionary = {
	&"SFX_ThrusterLoop": Vector3(0.0, 5.0, 1.6), &"SFX_EngineLoop": Vector3(0.0, 1.5, 0.0),
	&"SFX_RotorLoop": Vector3(0.0, 7.0, 0.0), &"SFX_ServoLoop": Vector3(0.0, 5.0, 0.0),
}
const DIR: String = "res://audio/sfx/"
const MAX_VARIANTS: int = 6
const UNIT_SIZE: float = 14.0
const MAX_DISTANCE: float = 260.0
const SILENT_DB: float = -46.0
## Los aliados suenan más bajo: el mecha del jugador siempre se distingue.
const ALLY_DB: float = -6.0
## Voces cortas simultáneas de todos los mechas y zombis.
const VOICES_PC: int = 40
const VOICES_TOUCH: int = 22

static var _voice_ends: PackedInt64Array = []
static var _last_ms: Dictionary = {}
static var _cap: int = 0
## Azar propio: elegir tomas depende del reloj real y no debe alterar la semilla del juego (botín, oleadas).
static var rng := RandomNumberGenerator.new()

var root: Node3D
var m: MechaController
var _players: Dictionary = {}      # StringName → Array[AudioStreamPlayer3D]
var _last_variant: Dictionary = {}
var _loop: Dictionary = {}         # StringName → AudioStreamPlayer3D
var _loop_goal: Dictionary = {}    # StringName → [dB, tono]; sin entrada = apagándose
## Últimos sonidos pedidos (pruebas y depuración).
var history: Array[StringName] = []

var _prev_hip: float = 0.0
var _prev_yaw: float = 0.0
var _servo: float = 0.0
var _was_aiming: bool = false

func _init(mecha: MechaController, audio_root: Node3D) -> void:
	m = mecha
	root = audio_root
	for n: StringName in BANK:
		var list: Array[AudioStreamPlayer3D] = []
		for i: int in MAX_VARIANTS:
			var suffix: String = "" if i == 0 else "_%d" % (i + 1)
			var p := _player(String(n) + suffix, BANK[n][1], &"SFX")
			if p == null:
				break
			p.max_polyphony = BANK[n][0]
			list.append(p)
		_players[n] = list
	for n: StringName in LOOPS:
		var p := _player(String(n), LOOPS[n], &"Ambient")
		if p != null:
			p.stream = looped(p.stream)
			_loop[n] = p

## Reutiliza el nodo de la escena si existe; si no, lo crea. null = no hay archivo.
func _player(node_name: String, pos: Vector3, bus: StringName) -> AudioStreamPlayer3D:
	var p := root.get_node_or_null(NodePath(node_name)) as AudioStreamPlayer3D
	if p == null:
		var path: String = DIR + node_name + ".wav"
		if not ResourceLoader.exists(path):
			return null
		p = AudioStreamPlayer3D.new()
		p.name = node_name
		p.stream = load(path)
		p.position = pos
		p.unit_size = UNIT_SIZE
		p.max_distance = MAX_DISTANCE
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		root.add_child(p)
	# La escena guardaba estos nodos en Master: el deslizador "Efectos" no los tocaba.
	p.bus = bus
	return p if p.stream != null else null

static func looped(s: AudioStream) -> AudioStream:
	var wav := s as AudioStreamWAV
	if wav == null:
		if s is AudioStreamOggVorbis:
			(s as AudioStreamOggVorbis).loop = true
		return s
	var out := wav.duplicate() as AudioStreamWAV
	out.loop_mode = AudioStreamWAV.LOOP_FORWARD
	out.loop_begin = 0
	out.loop_end = int(wav.get_length() * wav.mix_rate)
	return out

# =====================================================================
# Límite de voces (compartido con los zombis)
# =====================================================================
## Pide una voz corta. false = no suena: repetición demasiado seguida o demasiadas a la vez.
static func take_voice(key: StringName, gap_ms: int, length: float, priority: int = 0) -> bool:
	var now: int = Time.get_ticks_msec()
	if now - int(_last_ms.get(key, -100000)) < gap_ms:
		return false
	if _cap == 0:
		_cap = VOICES_TOUCH if DisplayServer.is_touchscreen_available() else VOICES_PC
	for i: int in range(_voice_ends.size() - 1, -1, -1):
		if _voice_ends[i] <= now:
			_voice_ends.remove_at(i)
	if priority <= 0 and _voice_ends.size() >= _cap:
		return false
	_last_ms[key] = now
	_voice_ends.append(now + int(length * 1000.0))
	return true

static func active_voices() -> int:
	return _voice_ends.size()

static func reset_voices() -> void:
	_voice_ends.clear()
	_last_ms.clear()

# =====================================================================
# Sonidos cortos
# =====================================================================
func variants(n: StringName) -> int:
	return (_players.get(n, []) as Array).size()

func play(n: StringName, pitch_variation: float = 0.05, volume_db: float = 0.0, base_pitch: float = 1.0) -> void:
	var list: Array = _players.get(n, [])
	if list.is_empty():
		return
	var def: Array = BANK[n]
	var i: int = rng.randi() % list.size()
	if list.size() > 1 and i == int(_last_variant.get(n, -1)):
		i = (i + 1) % list.size()   # nunca la misma dos veces seguidas
	var p: AudioStreamPlayer3D = list[i]
	var key: StringName = StringName("%s_ai" % n) if m.is_ai else n
	if not take_voice(key, def[2], p.stream.get_length() / maxf(base_pitch, 0.1), 0 if m.is_ai else int(def[3])):
		return
	_last_variant[n] = i
	history.append(n)
	if history.size() > 32:
		history.remove_at(0)
	p.pitch_scale = maxf(base_pitch * (1.0 + rng.randf_range(-pitch_variation, pitch_variation)), 0.05)
	p.volume_db = volume_db + (ALLY_DB if m.is_ai else 0.0)
	p.play()

# =====================================================================
# Bucles: el volumen y el tono persiguen su objetivo (sin chasquidos al cortar)
# =====================================================================
func set_loop(n: StringName, volume_db: float, pitch: float) -> void:
	_loop_goal[n] = [volume_db + (ALLY_DB if m.is_ai else 0.0), pitch]

func release_loop(n: StringName) -> void:
	_loop_goal.erase(n)

func silence() -> void:
	_loop_goal.clear()
	_servo = 0.0

func update(delta: float) -> void:
	_drive_loops(delta)
	for n: StringName in _loop:
		var p: AudioStreamPlayer3D = _loop[n]
		if _loop_goal.has(n):
			var goal: Array = _loop_goal[n]
			if not p.playing:
				p.volume_db = -30.0
				p.pitch_scale = maxf(goal[1], 0.05)
				p.play()
			p.volume_db = lerpf(p.volume_db, goal[0], 1.0 - exp(-16.0 * delta))
			p.pitch_scale = maxf(lerpf(p.pitch_scale, goal[1], 1.0 - exp(-9.0 * delta)), 0.05)
		elif p.playing:
			p.volume_db -= 150.0 * delta
			if p.volume_db < SILENT_DB:
				p.stop()

func _drive_loops(delta: float) -> void:
	if not m.alive:
		silence()
		return
	# Motor del vehículo de tierra: ralentí y régimen según la velocidad.
	if m.is_ground_vehicle():
		var k: float = clampf(m.horizontal_speed() / maxf(m.vehicle_speed, 1.0), 0.0, 1.3)
		set_loop(&"SFX_EngineLoop", lerpf(-9.0, -2.0, minf(k + m.thrust_level() * 0.3, 1.0)), (0.75 + 0.85 * k) / pow(m.mass, 0.25))
	else:
		release_loop(&"SFX_EngineLoop")
	# Rotor del helicóptero: sigue el giro real de las palas.
	var spin: float = m.rotor_speed()
	if spin > 2.0:
		set_loop(&"SFX_RotorLoop", lerpf(-16.0, -2.0, clampf(spin / 26.0, 0.0, 1.0)), clampf(spin / 26.0, 0.35, 1.25))
	else:
		release_loop(&"SFX_RotorLoop")
	_drive_servos(delta)

## Servos: suenan con el giro real de torso y cadera, solo en robot y del jugador.
func _drive_servos(delta: float) -> void:
	var hip: float = m.hip_turn()
	var rate: float = (absf(angle_difference(_prev_yaw, m.facing_yaw)) + absf(angle_difference(_prev_hip, hip))) / maxf(delta, 0.001)
	_prev_yaw = m.facing_yaw
	_prev_hip = hip
	var active: bool = m.mode == MechaController.Mode.ROBOT and not m.is_folding() and not m.is_ai
	_servo = lerpf(_servo, clampf((rate - 0.5) / 4.0, 0.0, 1.0) if active else 0.0, 1.0 - exp(-10.0 * delta))
	if _servo > 0.06:
		set_loop(&"SFX_ServoLoop", linear_to_db(clampf(_servo, 0.1, 1.0)) - 2.0, (0.8 + 0.5 * _servo) / pow(m.mass, 0.3))
	else:
		release_loop(&"SFX_ServoLoop")
	# Levantar las armas: un servo corto.
	var aiming: bool = active and m.aim_hold_time > 0.0
	if aiming and not _was_aiming:
		play(&"SFX_Servo", 0.08, -3.0, 1.0 / pow(m.mass, 0.3))
	_was_aiming = aiming
