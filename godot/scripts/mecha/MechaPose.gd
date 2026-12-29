class_name MechaPose
extends RefCounted
## E4: pose del robot con peso (sustituye al vaivén por senos).
##   · CADERA hacia el avance, TORSO hacia la mira: límites angulares y amortiguación.
##     Al caminar hacia atrás la cadera mira al revés y el paso se invierte (no patina).
##   · PIERNAS con cinemática inversa de dos huesos: el pie se clava en el suelo durante el
##     apoyo y se mueve a la velocidad real del mecha. Rodillas siempre algo flexionadas.
##   · BRAZOS: al apuntar, cada antebrazo (el eje del arma) resuelve la dirección al punto de
##     mira desde su propio hombro. En reposo, codos flexionados hacia DELANTE.
##   · MASA: el cuerpo cuelga de un muelle; cada pisada, aterrizaje y frenada lo comprime.
## Solo visual: no toca velocidad, colisión ni facing_yaw. Unidades del rig (diseño).

const HIP_LIMIT: float = 1.4            # rad que la cadera puede separarse del torso
const HIP_REVERSE: float = 1.66         # a partir de aquí camina hacia atrás
const HIP_STEP_START: float = 0.8       # parado: gira los pies al pasar de aquí…
const HIP_STEP_END: float = 0.06        # …hasta quedar alineado
const TORSO_LIMIT: float = 0.7
const NECK_LIMIT: float = 0.6
const ARM_YAW_LIMIT: float = 0.9
const ARM_PITCH_MIN: float = -1.0
const ARM_PITCH_MAX: float = 1.15
const MIN_DUTY: float = 0.26             # fracción mínima del ciclo con el pie apoyado
const AIM_ELBOW: float = 0.42           # codo flexionado al apuntar (positivo = hacia delante)
const CANNON_PITCH := Vector2(-0.25, 0.75)
const CANNON_YAW: float = 0.35

var m: MechaController
var ok: bool = false
## Lectura para pruebas: posición del pie apoyado en el mundo y fase de apoyo por pierna.
var planted: Array[bool] = [true, true]
var hip_yaw: float = 0.0                # relativo al cuerpo

var _pel: Node3D
var _spine: Node3D
var _neck: Node3D
var _yoke: Node3D
var _katana: Node3D                     # espada en la mano derecha (Kage-Pyro)
var _sword_arm: int = 0
# Golpe en curso: peso de la postura de piernas, cadera que baja y zancada.
var _melee_w: float = 0.0
var _melee_drop: float = 0.0
var _melee_stride: float = 0.0
var _skirt: Array[Node3D] = []
var _nozzle: Array[Node3D] = []
var _hip: Array[Node3D] = []
var _knee: Array[Node3D] = []
var _ank: Array[Node3D] = []
var _sho: Array[Node3D] = []
var _elb: Array[Node3D] = []
## Hombreras modeladas: [placa, hombro, base del modelo (espejada en el lado derecho)].
var _pauldron: Array = []
## Cuánto acompaña la hombrera al brazo (0 = fija al torso, 1 = pegada al brazo).
const PAULDRON_FOLLOW: float = 0.22
var _pel_y: float = 0.0
var _spine_y: float = 0.0
var _l1: float = 1.6
var _l2: float = 1.6
var _scale: float = 1.0

var _phase: float = 0.0
var _hip_world: float = 0.0
var _stepping: bool = false
var _reverse: bool = false
var _gait: float = 0.0                  # 0 parado … 1 en marcha
var _air: float = 0.0                   # 0 suelo … 1 aire
var _skate: float = 0.0                 # 0 a pie … 1 deslizando (suavizado)
var _lead: float = 1.0                  # pie adelantado al deslizar: +1 izquierdo, −1 derecho
var _lead_goal: float = 1.0
var _bounce: float = 0.0
var _bounce_v: float = 0.0
var _tilt := Vector2.ZERO               # cabeceo y alabeo del cuerpo (muelle)
var _tilt_v := Vector2.ZERO
var _aim: float = 0.0
var _twist: float = 0.0                 # sacudida del torso por golpes (muelle)
var _twist_v: float = 0.0
var _was_ground: bool = true
var _arm_up: float = 0.0
var _arm_moved: bool = false
var _sho_rest: Array[Vector3] = []
var _t: float = 0.0

func _init(mecha: MechaController) -> void:
	m = mecha

## Tras cambiar de chasis.
func bind() -> void:
	ok = false
	_hip.clear()
	_knee.clear()
	_ank.clear()
	_sho.clear()
	_elb.clear()
	_pel = m.get_pivot(&"Pelvis")
	_spine = m.get_pivot(&"Spine")
	_neck = m.get_pivot(&"Neck")
	for s: String in ["L", "R"]:
		_hip.append(m.get_pivot(StringName("Hip_" + s)))
		_knee.append(m.get_pivot(StringName("Knee_" + s)))
		_ank.append(m.get_pivot(StringName("Ankle_" + s)))
		_sho.append(m.get_pivot(StringName("Shoulder_" + s)))
		_elb.append(m.get_pivot(StringName("Elbow_" + s)))
	for list: Array in [[_pel, _spine, _neck], _hip, _knee, _ank, _sho, _elb]:
		if list.has(null):
			return
	_sho_rest.assign(_sho.map(func(n: Node3D) -> Vector3: return n.position))
	_arm_up = 0.0
	_arm_moved = false
	_yoke = m.visual.find_child("ArtilleryYoke", true, false) as Node3D
	_katana = m.visual.find_child("Katana", true, false) as Node3D
	_sword_arm = 1 if _katana != null else 0
	_skirt.clear()
	_nozzle.clear()
	for s: String in ["L", "R"]:
		var sk := m.visual.find_child("Skirt_" + s, true, false) as Node3D
		var nz := m.visual.find_child("Nozzle_" + s, true, false) as Node3D
		if sk != null:
			_skirt.append(sk)
		if nz != null:
			_nozzle.append(nz)
	_pauldron.clear()
	for sh: Node3D in _sho:
		var own := sh.get_node_or_null("Model_upper_arm_" + String(sh.name).right(1).to_lower()) as Node3D
		var plate: Node3D = own.find_child("Plate_pauldron", true, false) as Node3D if own != null else null
		# Con insignia pintada (M-9) la placa va fija al brazo: la insignia es otra pieza.
		if plate != null and sh.find_children("UnitMark*", "", false, false).is_empty():
			_pauldron.append([plate, sh, own.basis])
	_pel_y = _pel.position.y
	_spine_y = _spine.position.y
	_l1 = maxf(-_knee[0].position.y, 0.2)
	_l2 = maxf(-_ank[0].position.y, 0.2)
	_scale = maxf((_pel.get_parent() as Node3D).scale.y, 0.01)
	_hip_world = m.facing_yaw
	_phase = 0.0
	_bounce = 0.0
	_bounce_v = 0.0
	_tilt = Vector2.ZERO
	_tilt_v = Vector2.ZERO
	_aim = 0.0
	ok = true

## Piernas y cadera en neutro (transformación, guardián): el plegado parte de la pose de reposo.
func neutral() -> void:
	if not ok:
		return
	_pel.position.y = _pel_y
	_pel.rotation = Vector3.ZERO
	_spine.position.y = _spine_y
	if _arm_moved:
		_arm_up = 0.0
		_arm_moved = false
		for i: int in 2:
			_sho[i].position = _sho_rest[i]
	for i: int in 2:
		_sho[i].rotation.y = 0.0
		_hip[i].rotation.z = 0.0
		_ank[i].rotation = Vector3.ZERO
	for sk: Node3D in _skirt:
		sk.rotation = Vector3.ZERO
	for nz: Node3D in _nozzle:
		nz.rotation = Vector3.ZERO
	for p: Array in _pauldron:
		(p[0] as Node3D).basis = Basis.IDENTITY
	if _yoke != null:
		_yoke.rotation = Vector3.ZERO
	_hip_world = m.facing_yaw
	hip_yaw = 0.0
	_gait = 0.0
	_skate = 0.0
	_bounce = 0.0
	_bounce_v = 0.0

## Golpe recibido: empuja el cuerpo hacia donde va la fuerza y lo hace girar un poco.
## Los muelles de peso lo devuelven, así cada impacto se nota sin quitar el control.
func flinch(push: Vector3, strength: float) -> void:
	if not ok:
		return
	push.y = 0.0
	var l: Vector3 = m.global_basis.inverse() * push.normalized()
	var k: float = clampf(strength, 0.0, 1.6) / sqrt(maxf(m.mass, 0.1))
	_tilt_v += Vector2(l.z, -l.x) * 5.2 * k
	_twist_v += (4.5 if l.x + l.z * 0.3 > 0.0 else -4.5) * k
	_bounce_v -= 1.6 * k

## E18 · Retroceso del arma: el hombro que dispara se va atrás, el pecho cede y las rodillas lo
## absorben. La ráfaga suma poco por tiro para no sacar el cañón de la mira.
func recoil(side: float, heavy: bool) -> void:
	if not ok:
		return
	var k: float = 1.0 / sqrt(maxf(m.mass, 0.1))
	_twist_v -= side * (4.2 if heavy else 0.24) * k
	_tilt_v.x += (3.6 if heavy else 0.22) * k
	_bounce_v -= (3.4 if heavy else 0.16) * k

## E18 · En cabina el arma va alta y cerca del vidrio, como un cañón montado al lado del piloto.
## Mueve solo el hombro propio mientras se mira desde dentro; el disparo sigue saliendo de la boca.
const COCKPIT_ARM := Vector3(-0.030, 0.045, -0.035)   # adentro, arriba, adelante (× estatura)
func _update_cockpit_arms(delta: float) -> void:
	var on: bool = m.camera_rig.cockpit != null and m.camera_rig.cockpit.visible and not m.is_ai and not m.loadout.blade_active()
	_arm_up = move_toward(_arm_up, 1.0 if on else 0.0, delta * 6.0)
	if _arm_up <= 0.0 and not _arm_moved:
		return
	_arm_moved = _arm_up > 0.0
	var h: float = (m.chassis.height if m.chassis != null else 8.0) / _scale
	for i: int in 2:
		var side: float = -1.0 if i == 0 else 1.0
		_sho[i].position = _sho_rest[i] + Vector3(side * COCKPIT_ARM.x, COCKPIT_ARM.y, COCKPIT_ARM.z) * h * smoothstep(0.0, 1.0, _arm_up)

## Muerte: las rodillas ceden y los brazos quedan sueltos. t = 0..1.
func collapse(t: float, delta: float) -> void:
	if not ok:
		return
	var k: float = 1.0 - exp(-10.0 * delta)
	var b: float = smoothstep(0.0, 0.5, t)
	var drop: float = leg_length() * 0.26 * b
	_pel.position.y = _pel_y - drop
	_spine.position.y = _spine_y - drop
	_spine.rotation.x = lerpf(_spine.rotation.x, -0.35 * b, k)
	_neck.rotation.x = lerpf(_neck.rotation.x, -0.5 * b, k)
	for i: int in 2:
		var side: float = -1.0 if i == 0 else 1.0
		var leg: Vector2 = _solve_leg(-leg_length() + drop, side * 0.35)
		_hip[i].rotation.x = lerpf(_hip[i].rotation.x, leg.x, k)
		_knee[i].rotation.x = lerpf(_knee[i].rotation.x, leg.y, k)
		_ank[i].rotation.x = lerpf(_ank[i].rotation.x, -(leg.x + leg.y), k)
		_sho[i].rotation = _sho[i].rotation.lerp(Vector3(-0.3, 0.0, side * 0.55), k)
		_elb[i].rotation.x = lerpf(_elb[i].rotation.x, 0.25, k)

## Brazo de la espada: 0 izquierdo, 1 derecho.
func sword_arm() -> int:
	return _sword_arm

func leg_length() -> float:
	return _l1 + _l2

## Peso de la puntería 0..1 (pruebas).
func aim_weight() -> float:
	return _aim

## Peso de la postura de deslizamiento 0..1 (pruebas).
func skate_weight() -> float:
	return _skate

# =====================================================================
func update(delta: float, tuck: float, melee: Dictionary) -> void:
	_t += delta
	var ground: bool = m.is_on_floor()
	var sm: float = sqrt(maxf(m.mass, 0.1))
	_air = move_toward(_air, 0.0 if ground else 1.0, delta * (9.0 if ground else 5.0))
	var v := Vector3(m.velocity.x, 0.0, m.velocity.z)
	var speed: float = v.length()
	_skate = move_toward(_skate, 1.0 if m.is_skating() else 0.0, delta * 4.5)
	_update_hips(delta, v, speed, ground, sm)
	_update_body(delta, ground, sm)
	_melee_w = move_toward(_melee_w, 1.0 if melee.active and ground else 0.0, delta * 14.0)
	if melee.active:
		_melee_drop = melee.drop
		_melee_stride = melee.stride
	_update_legs(delta, speed, ground, tuck)
	_update_torso(delta, sm, speed, melee)
	_update_cockpit_arms(delta)
	_update_arms(delta, sm, speed, ground, melee)
	_update_plates(delta)
	_update_pauldrons()
	_was_ground = ground

## La hombrera cuelga del torso: al levantar el brazo para apuntar solo acompaña un poco.
func _update_pauldrons() -> void:
	for p: Array in _pauldron:
		var arm: Basis = (p[1] as Node3D).basis.orthonormalized()
		var held := Basis(Quaternion.IDENTITY.slerp(arm.get_rotation_quaternion(), PAULDRON_FOLLOW))
		var side: Basis = p[2]
		(p[0] as Node3D).basis = side.inverse() * arm.inverse() * held * side

## Faldones que el muslo levanta y toberas que apuntan contra el empuje pedido.
func _update_plates(delta: float) -> void:
	var k: float = 1.0 - exp(-22.0 * delta)
	for i: int in _skirt.size():
		_skirt[i].rotation.x = lerpf(_skirt[i].rotation.x, clampf(_hip[i].rotation.x * 0.85 - 0.06, 0.0, 1.25), k)
	if _nozzle.is_empty():
		return
	# Con empuje: hacia abajo si sube, hacia atrás si avanza, de lado si se desplaza.
	var lv: Vector3 = m.global_basis.inverse() * m.velocity
	var ref: float = maxf(m.walk_speed, 1.0)
	var w: float = clampf(m.thrust_level() * 1.4, 0.0, 1.0)
	# El cabeceo se calcula desde la mochila: con el torso inclinado la tobera compensa y no mira al cielo.
	var d: Vector3 = ((_nozzle[0].get_parent() as Node3D).global_basis.inverse() * m.exhaust_dir()).normalized()
	var goal := Vector3(clampf(atan2(-d.y, maxf(d.z, 0.05)), -0.3, 1.35) * w, clampf(-lv.x / ref, -1.0, 1.0) * 0.45 * w, 0.0)
	var kn: float = 1.0 - exp(-10.0 * delta)
	for nz: Node3D in _nozzle:
		nz.rotation = nz.rotation.lerp(goal, kn)

func _update_hips(delta: float, v: Vector3, speed: float, ground: bool, sm: float) -> void:
	var body: float = m.facing_yaw
	var rate: float = 9.0 / sm
	var want: float = _hip_world
	if not ground:
		want = body
		_reverse = false
	elif speed > 2.0:
		_stepping = false
		var rel: float = angle_difference(body, atan2(-v.x, -v.z))
		# Histéresis: de lado no alterna entre avanzar y retroceder.
		if absf(rel) > HIP_REVERSE + (0.0 if _reverse else 0.12):
			_reverse = true
		elif absf(rel) < HIP_REVERSE - (0.12 if _reverse else 0.0):
			_reverse = false
		if _reverse:
			rel = angle_difference(PI, rel)
		want = body + clampf(rel, -HIP_LIMIT, HIP_LIMIT)
		rate = 13.0 / sm
	else:
		_reverse = false
		var off: float = absf(angle_difference(_hip_world, body))
		if off > HIP_STEP_START:
			_stepping = true
		elif off < HIP_STEP_END:
			_stepping = false
		if _stepping:
			want = body
			rate = 6.0 / sm
	_hip_world = lerp_angle(_hip_world, want, 1.0 - exp(-rate * delta))
	hip_yaw = clampf(angle_difference(body, _hip_world), -HIP_LIMIT, HIP_LIMIT)
	_hip_world = body + hip_yaw
	_pel.rotation.y = hip_yaw

## Muelles del cuerpo: altura (pisadas, aterrizaje) y cabeceo/alabeo (acelerar, frenar, girar).
func _update_body(delta: float, ground: bool, sm: float) -> void:
	if ground and not _was_ground:
		_bounce_v -= clampf(m._fall_speed, 0.0, 45.0) * 0.5
	var acc: Vector3 = m.global_basis.inverse() * m.anim_accel()
	var lv: Vector3 = m.global_basis.inverse() * m.velocity
	var ref: float = maxf(m.walk_speed, 1.0)
	var goal := Vector2.ZERO
	if ground:
		# Se echa hacia donde empuja; al soltar o frenar el muelle lo pasa de largo y vuelve.
		goal.x = clampf(acc.z / 70.0, -1.0, 1.0) * 0.2 + clampf(lv.z / ref, -1.2, 1.2) * 0.13
		goal.y = clampf(-acc.x / 70.0, -1.0, 1.0) * 0.14 - clampf(lv.x / ref, -1.0, 1.0) * 0.06
		# Deslizando se tumba hacia dentro de la curva y se echa más sobre el avance.
		goal.x += clampf(lv.z / ref, -1.6, 1.6) * 0.08 * _skate
		goal.y += clampf(-acc.x / 45.0, -1.0, 1.0) * 0.2 * _skate
		# En la curva adelanta el pie de dentro, como un patinador.
		if absf(acc.x) > 14.0:
			_lead_goal = -signf(acc.x)
	_lead = move_toward(_lead, _lead_goal, delta * 5.0)
	var h: float = minf(delta, 1.0 / 30.0)
	var k: float = 95.0 / sm
	var c: float = 11.0 / sqrt(sm)
	_tilt_v += ((goal - _tilt) * k - _tilt_v * c) * h
	_tilt = (_tilt + _tilt_v * h).clamp(Vector2(-0.45, -0.35), Vector2(0.45, 0.35))
	_twist_v += (-_twist * 120.0 / sm - _twist_v * 11.0 / sqrt(sm)) * h
	_twist = clampf(_twist + _twist_v * h, -0.4, 0.4)
	_bounce_v += (-_bounce * 190.0 / sm - _bounce_v * 15.0 / sqrt(sm)) * h
	_bounce = clampf(_bounce + _bounce_v * h, -leg_length() * 0.2, leg_length() * 0.05)

func _update_legs(delta: float, speed: float, ground: bool, tuck: float) -> void:
	var len: float = leg_length()
	var u: float = speed / _scale                       # unidades del rig por segundo
	# Durante un golpe los pies se plantan y la embestida se desliza: no corre bajo la espada.
	var moving: bool = ground and (speed > 1.0 or _stepping) and not m.is_skating() and _melee_w < 0.5
	var sk: float = smoothstep(0.0, 1.0, _skate) * (1.0 - _air)
	_gait = move_toward(_gait, 1.0 if moving else 0.0, delta * 6.0)
	# Cadencia: a más velocidad pasos más largos y algo más rápidos. El apoyo dura lo justo
	# para que el pie recorra lo mismo que el cuerpo (d · T · v = zancada).
	# Con deslizamiento, la marcha a pie llega solo a step_speed_ratio: ahí ya es paso rápido.
	var pace: float = m.walk_speed * (m.step_speed_ratio if m.can_skate() else 1.0)
	var run: float = clampf(speed / maxf(pace, 1.0), 0.0, 1.5)
	# La zancada máxima sale de la pierna: lo que alcanza el tobillo con la cadera a su altura.
	var crouch: float = len * (0.045 + 0.05 * clampf(run, 0.0, 1.0) * _gait) * (1.0 - _air)
	var reach: float = 2.0 * sqrt(maxf(pow(len * 0.995, 2.0) - pow(len - crouch, 2.0), 0.01))
	var period: float = lerpf(1.0, 0.52, clampf(run, 0.0, 1.0)) * sqrt(_scale)
	if m.can_skate():
		period = lerpf(0.55, 0.4, clampf(run, 0.0, 1.0)) * sqrt(_scale)   # arranque: pasos cortos y seguidos
	period = minf(period, reach / maxf(u * MIN_DUTY, 0.01))     # muy rápido: más cadencia
	var duty: float = clampf(reach / maxf(u * period, 0.01), MIN_DUTY, 0.62)
	var stride: float = minf(u * period * duty, reach)
	if moving:
		_phase = fposmod(_phase + delta / period * (-1.0 if _reverse else 1.0), 1.0)
	# Marcha: el cuerpo baja a mitad del apoyo y sube al despegar.
	var bob: float = -absf(sin(_phase * TAU)) * len * 0.022 * _gait * clampf(run, 0.3, 1.0) * (1.0 - _air)
	# Cojera: al apoyar la pierna rota el cuerpo se hunde y se ladea hacia ese lado.
	var hurt: Vector2 = m.zones.limp() if m.zones != null else Vector2.ZERO
	var on_left: float = clampf(1.0 - fposmod(_phase, 1.0) / 0.5, 0.0, 1.0)
	var weak: float = maxf(hurt.x * sin(PI * on_left), hurt.y * sin(PI * clampf((fposmod(_phase, 1.0) - 0.5) / 0.5, 0.0, 1.0))) * _gait
	var lean: float = (hurt.x - hurt.y) * (0.05 + 0.07 * weak) * (1.0 - _air)
	var drop: float = crouch - _bounce - bob + len * (0.075 * weak + 0.02 * maxf(hurt.x, hurt.y)) * (1.0 - _air) + len * (0.17 * sk + _melee_drop * _melee_w + 0.2 * m.landing_weight() * (1.0 - _air))
	_pel.position.y = _pel_y - drop
	_spine.position.y = _spine_y - drop
	_pel.rotation.x = _tilt.x * 0.35
	_pel.rotation.z = (_tilt.y * 0.4 + sin(_phase * TAU) * 0.035 * _gait) * (1.0 - _air) + lean
	for i: int in 2:
		var side: float = -1.0 if i == 0 else 1.0
		var ph: float = fposmod(_phase + 0.5 * float(i), 1.0)
		var z: float
		var lift: float = 0.0
		var toe: float = 0.0
		var plant: bool = ph < duty
		if plant:
			z = lerpf(-stride * 0.5, stride * 0.5, ph / duty)      # −Z = delante
			toe = -smoothstep(0.72, 1.0, ph / duty) * 0.45         # despega el talón
			lift = smoothstep(0.72, 1.0, ph / duty) * len * 0.03
		else:
			var s: float = (ph - duty) / (1.0 - duty)
			z = lerpf(stride * 0.5, -stride * 0.5, smoothstep(0.0, 1.0, s))
			lift = sin(PI * s) * len * lerpf(0.1, 0.24, clampf(run, 0.0, 1.0))
			toe = lerpf(-0.45, 0.22, s)                            # punta abajo → talón primero
		# Parado: un pie adelantado, peso repartido (nada de piernas rectas y paralelas).
		var rest_z: float = side * 0.07 * len
		# Deslizando: un pie delante y otro detrás, separados, con las rodillas flexionadas.
		var ahead: float = -side * _lead                       # +1 delante … −1 detrás
		rest_z = lerpf(rest_z, (-0.3 * ahead + 0.06) * len, sk)
		# Zancada del golpe: adelanta la pierna contraria a la espada y empuja con la otra.
		var front: float = 1.0 if (i == 1) == (_sword_arm == 0) else -1.0
		rest_z = lerpf(rest_z, (-0.30 * front + 0.04) * _melee_stride * len, _melee_w)
		z = lerpf(rest_z, z, _gait * (1.0 - _melee_w))
		toe -= 0.25 * maxf(-front, 0.0) * _melee_w * _melee_stride
		lift *= _gait
		toe = toe * _gait - 0.2 * maxf(-ahead, 0.0) * sk
		if moving and plant and not planted[i] and _gait > 0.5:
			m.pose_footstep(i == 0)
			_bounce_v -= (0.35 + 0.55 * clampf(run, 0.0, 1.2)) * clampf(m.mass, 0.6, 1.8)
		planted[i] = plant or not moving
		var fy: float = -len + drop + lift
		var a: Vector2 = _solve_leg(fy, z)
		var hip_x: float = a.x
		var knee_x: float = a.y
		var ank_x: float = -(a.x + a.y) + toe - _pel.rotation.x
		if _air > 0.0:
			# Aire: piernas sueltas, una más recogida; se arrastran contra la aceleración.
			var drag: float = clampf((m.global_basis.inverse() * m.velocity).z / maxf(m.walk_speed * 2.0, 1.0), -1.0, 1.0) * 0.3
			var fold: float = tuck * (1.0 if i == 0 else 0.6)
			hip_x = lerpf(hip_x, 0.12 + fold + drag, _air)
			knee_x = lerpf(knee_x, -0.3 - fold * 1.7, _air)
			ank_x = lerpf(ank_x, -0.35, _air)
		var kk: float = 1.0 - exp(-60.0 * delta)
		_hip[i].rotation.x = lerpf(_hip[i].rotation.x, hip_x, kk)
		_knee[i].rotation.x = lerpf(_knee[i].rotation.x, knee_x, kk)
		_ank[i].rotation.x = lerpf(_ank[i].rotation.x, ank_x, kk)
		var spread: float = 0.055 + 0.1 * sk
		_hip[i].rotation.z = side * spread
		_ank[i].rotation.z = -side * spread - _pel.rotation.z

## Dos huesos en el plano sagital: (cadera, rodilla) para llevar el tobillo a (y, z).
func _solve_leg(y: float, z: float) -> Vector2:
	var d: float = clampf(sqrt(y * y + z * z), absf(_l1 - _l2) + 0.05, _l1 + _l2 - 0.005)
	var bend: float = acos(clampf((d * d - _l1 * _l1 - _l2 * _l2) / (2.0 * _l1 * _l2), -1.0, 1.0))
	var line: float = atan2(-z, -y)
	var beta: float = atan2(_l2 * sin(bend), _l1 + _l2 * cos(bend))
	return Vector2(line + beta, -bend)

func _update_torso(delta: float, sm: float, speed: float, melee: Dictionary) -> void:
	var want_aim: bool = m.aim_hold_time > 0.0 and not melee.active
	_aim = move_toward(_aim, 1.0 if want_aim else 0.0, delta * (12.0 / sm if want_aim else 2.6))
	var k: float = 1.0 - exp(-(40.0 if melee.active else 13.0 / sm) * delta)
	# El torso adelanta al cuerpo hacia la mira; al andar contrarrota con la zancada.
	var lead: float = clampf(angle_difference(m.facing_yaw, m.camera_rig.yaw), -TORSO_LIMIT, TORSO_LIMIT) * _aim
	var twist: float = -sin(_phase * TAU) * 0.13 * _gait * (1.0 - 0.75 * _aim) * clampf(speed / maxf(m.walk_speed, 1.0), 0.0, 1.0)
	# Deslizando: pecho echado sobre el avance (más cuanto más rápido).
	var fwd: float = clampf((m.global_basis.inverse() * m.velocity).z / maxf(m.walk_speed, 1.0), -1.6, 1.6)
	var crouch_lean: float = 0.17 * fwd * _skate * (1.0 - _air)
	var breathe: float = sin(_t * 1.5) * 0.012 * (1.0 - _gait)
	var goal := Vector3(_tilt.x * 0.8 + crouch_lean + breathe - 0.3 * m.landing_weight() + m.stagger_pose() * deg_to_rad(-22.0),
		lead + twist + _twist, _tilt.y * 0.8 - _pel.rotation.z * 0.6)
	if melee.active:
		var arm_side: float = 1.0 if _sword_arm == 0 or int(melee.kind) == -1 else -1.0
		goal = Vector3(goal.x * 0.4 + float(melee.lean), float(melee.twist) * (arm_side if int(melee.kind) in [4, 7] else 1.0), goal.z * 0.4 + float(melee.roll))
	_spine.rotation = Vector3(lerp_angle(_spine.rotation.x, goal.x, maxf(k, 1.0 - exp(-20.0 * delta))),
		lerp_angle(_spine.rotation.y, goal.y, k), lerp_angle(_spine.rotation.z, goal.z, k))
	# La cabeza mira a donde mira la cámara, aunque el cuerpo no apunte.
	var ny: float = clampf(angle_difference(m.facing_yaw, m.camera_rig.yaw) - _spine.rotation.y, -NECK_LIMIT, NECK_LIMIT)
	var kn: float = 1.0 - exp(-9.0 * delta)
	_neck.rotation = Vector3(lerpf(_neck.rotation.x, clampf(m.camera_rig.pitch * 0.6, -0.35, 0.4) - _spine.rotation.x * 0.7, kn),
		lerpf(_neck.rotation.y, ny, kn), 0.0)

func _update_arms(delta: float, sm: float, speed: float, ground: bool, melee: Dictionary) -> void:
	var run: float = clampf(speed / maxf(m.walk_speed, 1.0), 0.0, 1.2) * _gait
	var swing: float = sin(_phase * TAU) * 0.42 * run
	var target: Vector3 = m.aim_target()
	var inv: Basis = _spine.global_basis.orthonormalized().inverse()
	var kick: float = m.arm_kick()
	for i: int in 2:
		var side: float = -1.0 if i == 0 else 1.0
		# Guardia baja: brazos algo abiertos, codos hacia delante y arma lista.
		var sx: float = 0.02 + (swing if i == 0 else -swing) - _bounce * 0.12 - _tilt.x * 0.5
		var sy: float = 0.0
		var sz: float = side * (0.1 + 0.05 * run)
		var ex: float = 0.5 + 0.35 * run + (0.0 if ground else 0.15)
		# Deslizando: brazos abiertos y algo atrás, para equilibrar.
		sx -= 0.22 * _skate
		sz += side * 0.14 * _skate
		if not ground:
			sz += clampf(m.air_roll() * 1.4, -0.5, 0.5)
			sx -= 0.18 * _air
		if _aim > 0.0:
			var d: Vector3 = inv * (target - _sho[i].global_position)
			d = d.normalized()
			var pitch: float = clampf(asin(clampf(d.y, -1.0, 1.0)), ARM_PITCH_MIN, ARM_PITCH_MAX)
			var yaw: float = clampf(atan2(-d.x, -d.z), -ARM_YAW_LIMIT, ARM_YAW_LIMIT)
			var w: float = smoothstep(0.0, 1.0, _aim)
			sx = lerpf(sx, PI * 0.5 + pitch - AIM_ELBOW + kick * 0.16, w)
			ex = lerpf(ex, AIM_ELBOW + kick * 0.1, w)
			sy = yaw * w
			sz *= 1.0 - w
		# Guardia de espada y escudo: el brazo del escudo va al frente; el de la espada, atrás y listo.
		if m.loadout != null and m.loadout.blade_active():
			var g: float = smoothstep(0.0, 1.0, m.loadout.guard_k)
			if i == m.loadout.shield_arm():
				sx = lerpf(sx, 1.05, g)
				ex = lerpf(ex, 0.75, g)
				sy = lerpf(sy, side * -0.45, g)
				sz = lerpf(sz, 0.0, g)
			else:
				sx = lerpf(0.10, -0.35, g)
				ex = lerpf(0.95, 1.15, g)
				sy = 0.0
				sz = side * lerpf(0.16, 0.34, g)
		# Brazo roto: cuelga suelto y tiembla al apuntar.
		var slack: float = m.zones.arm_slack(i) if m.zones != null else 0.0
		if slack > 0.0:
			sx -= slack * (0.10 * _aim + sin(_t * 23.0 + float(i)) * 0.035 * _aim)
			ex -= slack * 0.38 * (1.0 - _aim)
			sz += side * slack * 0.10 * sin(_t * 2.3) * (1.0 - _aim)
		var k: float = 1.0 - exp(-(30.0 if _aim > 0.5 else 14.0 / sm) * delta)
		if melee.active:
			k = 1.0 - exp(-40.0 * delta)
			sy = 0.0
			if (i == _sword_arm) != bool(melee.swap):
				sx = melee.arm
				sz = melee.arm_z
				ex = melee.elbow
			elif m.is_dual_blade() and not (int(melee.kind) in [4, 7]):
				# Hojas gemelas: la otra acompaña el corte en espejo.
				sx = float(melee.arm) * 0.9
				sz = -float(melee.arm_z)
				ex = melee.elbow
			else:
				# El otro brazo equilibra el corte.
				sx = melee.off
				sz = side * float(melee.off_z)
				ex = melee.off_e
		_sho[i].rotation = Vector3(lerpf(_sho[i].rotation.x, sx, k), lerpf(_sho[i].rotation.y, sy, k), lerpf(_sho[i].rotation.z, sz, k))
		_elb[i].rotation.x = lerpf(_elb[i].rotation.x, ex, k)
	if _yoke != null:
		_aim_yoke(delta, sm, target, inv)
	if _katana != null:
		# En guardia la hoja sale hacia delante (no toca el suelo); al cortar prolonga el brazo.
		var rest: Vector3 = Vector3.ZERO if melee.active else KageKit.KATANA_REST
		_katana.rotation = _katana.rotation.lerp(rest, 1.0 - exp(-(32.0 if melee.active else 10.0) * delta))

## Artillería de hombro: sigue la mira en altura y algo en giro, con la inercia del tubo.
func _aim_yoke(delta: float, sm: float, target: Vector3, inv: Basis) -> void:
	var goal := Vector3.ZERO
	if _aim > 0.0:
		var d: Vector3 = (inv * (target - _yoke.global_position)).normalized()
		goal.x = clampf(asin(clampf(d.y, -1.0, 1.0)), CANNON_PITCH.x, CANNON_PITCH.y)
		goal.y = clampf(atan2(-d.x, -d.z), -CANNON_YAW, CANNON_YAW)
	_yoke.rotation = _yoke.rotation.lerp(goal, 1.0 - exp(-11.0 / sm * delta))
