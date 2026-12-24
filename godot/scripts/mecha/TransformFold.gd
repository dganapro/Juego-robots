class_name TransformFold
extends RefCounted
## T1: transformación MECÁNICA robot ↔ caza ↔ guardián (piloto GV-3).
## En vez de encoger un modelo y agrandar otro, el propio esqueleto del robot se
## pliega por etapas:
##   1) el cuerpo se tumba hacia delante (la mochila queda arriba, como el lomo),
##   2) las piernas se estiran hacia atrás y los pies giran como toberas,
##   3) los brazos se pegan al cuerpo,
##   4) la cabeza se hunde en el pecho y la mochila se cierra,
##   5) las alas salen de la mochila y el morro sale del pecho,
##   6) cambio al modelo del caza (misma silueta).
## p = 0 robot · p = 1 caza. De caza a robot se recorre al revés.
## g = 0..1 GUARDIÁN tipo GERWALK (Robotech): cuerpo de avión con morro y alas,
## piernas hacia abajo y brazos al frente con el arma. Se mezcla sobre p.
## Helicóptero (M-9): g arma el helicóptero por partes con el mismo plegado (E6).
## Solo es visual: la física y el estado Transform no cambian de duración.

## Tramos de cada etapa (inicio, fin) sobre p o g.
## E6: escalonados (antes casi todo ocurría a la vez) y con encaje: cada pieza se pasa
## un poco de su sitio y vuelve (snap), justo cuando suena su cierre.
const PH_PITCH := Vector2(0.06, 0.42)
const PH_LEGS := Vector2(0.16, 0.5)
const PH_ARMS := Vector2(0.38, 0.62)
const PH_HEAD := Vector2(0.46, 0.66)
const PH_WINGS := Vector2(0.54, 0.8)
const PH_NOSE := Vector2(0.6, 0.86)
## El vehículo crece desde dentro mientras las piezas del robot se recogen en él.
const PH_SINK := Vector2(0.68, 0.9)
const SWAP_JET_ON: float = 0.7
const SWAP_ROBOT_OFF: float = 0.9
## E6 · helicóptero (M-9): el rotor asoma pronto, el fuselaje al final.
const HELI_ON: float = 0.22
const PH_ROTOR := Vector2(0.3, 0.78)
const PH_HELI_GUNS := Vector2(0.72, 0.96)
const HELI_AXIS_Y: float = 3.4
## Etapas que suenan y sueltan chispas: nombre → [avance al ir, avance al volver].
## Los golpes de cada sonido caen algo después de su inicio; por eso se adelantan.
const STAGES: Dictionary = {
	&"unlock": [0.01, 0.985], &"servo": [0.07, 0.93], &"legs": [0.3, 0.36], &"arms": [0.52, 0.56],
	&"wings": [0.56, 0.84], &"ignite": [0.8, -1.0], &"lock": [0.92, -1.0], &"stand": [-1.0, 0.05]}
## Cuánto se hunde la cabeza (unidades de diseño del rig).
const HEAD_SINK: float = 0.85
## Guardián: morro algo arriba, piernas hacia abajo (algo atrás), rodillas flexionadas
## y pies planos; brazos colgando con el antebrazo hacia delante (arma al frente).
const GW_NOSE_UP: float = 0.12
const GW_HIP: float = 1.2
const GW_KNEE: float = -0.45
const GW_SHOULDER: float = 1.45
const GW_ELBOW: float = 1.4

var rig: Node3D
var robot_form: Node3D
var jet_form: Node3D
var _piv: Dictionary = {}
var _rest: Dictionary = {}  # StringName → Transform3D de reposo
var _rig_target: Vector3 = Vector3.ZERO
var _wings: Array[Node3D] = []
var _nose: Node3D
## Forma helicóptero (M-9) y sus piezas: rotores, armas y fuselaje, que se arman por partes.
var heli_form: Node3D
var _heli_rotor: Node3D
var _heli_tail: Node3D
var _heli_parts: Array[Node3D] = []
var _heli_part_rest: Array[Vector3] = []
var _heli_hull: Array[Node3D] = []
var _heli_target: Vector3 = Vector3.ZERO
var _rotor_folded: Node3D
var _yoke: Node3D   # artillería del M-9: mira al frente aunque el cuerpo se tumbe
var _feathers: Node3D  # abanico de la mochila .glb: se guarda al salir las alas
## T4: pose final según el vehículo (todos los chasis con forma vehículo).
##   air    = caza, meteoro, planeador: tumbado, piernas-toberas, brazos pegados.
##   rider  = moto: inclinado sobre el manillar, muslos adelante, brazos al frente.
##   crouch = transporte, jeep, acorazado: tumbado y encogido como un bloque.
var style: StringName = &"air"
var _pitch: float = -PI * 0.5
var _hip: float = 0.0
var _knee: float = 0.0
var _ankle: float = -PI * 0.45
var _shoulder: float = 0.0
var _elbow: float = 0.0
var _arm_in: float = 0.1
## Kage-Pyro (KageKit): el caza se arma con piezas propias que nacen del robot. Tres tiempos:
##   0–0,30 despliegue de armadura · 0,25–0,72 reconfiguración · 0,72–1 caza completo.
const KIT_ROBOT_OFF: float = 0.72
const KIT_DURATION: float = 0.8
## Tramos del cuerpo del Kage (cuerpo, piernas, brazos, cabeza): los suyos, afinados con el fuego.
const KIT_PH: Array[Vector2] = [Vector2(0.05, 0.6), Vector2(0.15, 0.6), Vector2(0.25, 0.7), Vector2(0.35, 0.75)]
var kit: bool = false
## Duración propia del plegado (0 = la de MechaController).
var duration: float = 0.0
var _visual: Node3D
var _frame: Node3D
var _jet_rest: Dictionary = {}   # Node3D del caza → Transform3D de reposo
var _blades: Array = []          # [hoja del robot, hoja del caza, lado]
var _late: Array[Node3D] = []    # anclajes del caza que aparecen al final
var _cape: Node3D
var _katana: Node3D
var _veil: MeshInstance3D
var _wing_fire: Node3D

## Devuelve null si el visual no tiene las piezas para plegarse (otros chasis).
static func create(visual: Node3D, height: float, axis_y: float, vehicle: int = ChassisData.Vehicle.JET) -> TransformFold:
	if visual == null:
		return null
	var rf := visual.get_node_or_null("RobotForm") as Node3D
	var jf := visual.get_node_or_null("JetForm") as Node3D
	var r := rf.get_node_or_null("Rig") as Node3D if rf != null else null
	if r == null or jf == null or r.find_child("Hip_L", true, false) == null:
		return null
	var f := TransformFold.new()
	f.rig = r
	f.robot_form = rf
	f.jet_form = jf
	for n: String in ["Hip_L", "Hip_R", "Knee_L", "Knee_R", "Ankle_L", "Ankle_R", "Shoulder_L", "Shoulder_R",
			"Elbow_L", "Elbow_R", "Neck", "Spine", "Backpack", "DeployWing_L", "DeployWing_R", "FoldNose"]:
		var node := r.find_child(n, true, false) as Node3D
		if node != null:
			f._piv[StringName(n)] = node
			f._rest[StringName(n)] = node.transform
	f._rest[&"Rig"] = r.transform
	for wn: StringName in [&"DeployWing_L", &"DeployWing_R"]:
		if f._piv.has(wn):
			f._wings.append(f._piv[wn])
	f._nose = f._piv.get(&"FoldNose") as Node3D
	f._feathers = r.find_child("FoldFeathers", true, false) as Node3D
	f._bind_unified(r)
	f.morph = VehicleMorph.create(visual)
	# Centro del cuerpo tumbado alineado con el eje del caza: (0, axis_y, ~centro del fuselaje).
	var s: float = r.scale.y
	var design_h: float = height / maxf(s, 0.001)
	f._rig_target = Vector3(0.0, axis_y, JET_Z * s if f.unified else -0.6 + design_h * 0.5 * s)
	f._gw_target = Vector3(0.0, axis_y - GW_DROP * s, JET_Z * s)
	f._heli_target = Vector3(0.0, HELI_AXIS_Y, -0.6 + design_h * 0.5 * s)
	f._bind_heli(visual.get_node_or_null("HeliForm") as Node3D)
	match vehicle:
		ChassisData.Vehicle.BIKE:
			f.style = &"rider"
			f._pitch = -1.15
			f._hip = 1.45
			f._knee = -2.0
			f._ankle = 0.55
			f._shoulder = 1.25
			f._elbow = 0.5
			f._arm_in = 0.16
			f._rig_target = Vector3(0.0, axis_y + 1.3 * s, -0.2 + design_h * 0.3 * s)
		ChassisData.Vehicle.APC, ChassisData.Vehicle.LAND_SHIP, ChassisData.Vehicle.JEEP:
			f.style = &"crouch"
			f._hip = 1.5
			f._knee = -2.4
			f._ankle = 0.9
			f._shoulder = 1.45
			f._elbow = 1.9
			f._arm_in = 0.2
			f._rig_target = Vector3(0.0, maxf(axis_y, 1.0) + 1.6 * s, -0.4 + design_h * 0.42 * s)
	f._bind_kit(visual)
	return f

func _bind_kit(visual: Node3D) -> void:
	_frame = jet_form.get_node_or_null("Airframe") as Node3D
	if _frame == null or _frame.get_node_or_null("JetBlade_A_L") == null:
		return
	kit = true
	duration = KIT_DURATION
	_visual = visual
	_cape = rig.find_child("Scarf_A", true, false) as Node3D
	_katana = rig.find_child("Katana", true, false) as Node3D
	_wing_fire = rig.find_child("WingFire", true, false) as Node3D
	_veil = visual.get_node_or_null("TransformFire") as MeshInstance3D
	for c: Node in _frame.get_children():
		var n := c as Node3D
		if n == null:
			continue
		var nm: String = n.name
		if nm.begins_with("JetBlade_"):
			_jet_rest[n] = n.transform
			_blades.append([rig.find_child(nm.replace("Jet", "Wing"), true, false), n, -1.0 if nm.ends_with("L") else 1.0])
		elif nm in ["JetNose", "JetBody", "JetEngine_L", "JetEngine_R", "JetTail_L", "JetTail_R"]:
			_jet_rest[n] = n.transform
		else:
			_late.append(n)

## Transformación de una pieza del robot vista desde el Airframe.
func _in_frame(n: Node3D) -> Transform3D:
	return ModelLibrary.xform_to(_frame, _visual).affine_inverse() * ModelLibrary.xform_to(n, _visual)

func _apply_kit(p: float) -> void:
	# 1 · Despliegue: hombreras, faldones y alas se abren de golpe y el cuerpo se alza.
	var open: float = sin(PI * clampf(p / 0.42, 0.0, 1.0))
	rig.position.y += 0.7 * open
	for s: String in ["L", "R"]:
		var sd: float = -1.0 if s == "L" else 1.0
		var tuck: float = seg(p, Vector2(0.28, 0.62))
		var sh: Node3D = _piv[StringName("Shoulder_" + s)]
		sh.rotation.z += sd * 0.75 * open
		sh.position.x *= lerpf(1.0, 0.55, tuck)
		sh.basis = sh.basis.scaled(Vector3.ONE * lerpf(1.0, 0.5, tuck))   # las hombreras caben bajo el lomo
		(_piv[StringName("Hip_" + s)] as Node3D).rotation.z += sd * 0.30 * open
	var neck: Node3D = _piv[&"Neck"]
	neck.basis = neck.basis.scaled(Vector3.ONE * lerpf(1.0, 0.35, seg(p, Vector2(0.24, 0.5))))
	# 2 · Las hojas pasan del abanico al delta. Son la misma malla: solo se ve una copia.
	var moving: bool = p > 0.001
	var w: float = seg(p, Vector2(0.22, 0.70))
	for b: Array in _blades:
		var src := b[0] as Node3D
		var dst := b[1] as Node3D
		src.visible = not moving
		var from: Transform3D = _in_frame(src) * Transform3D(Basis(Vector3.UP, float(b[2]) * 0.55 * open), Vector3.ZERO)
		dst.transform = from.interpolate_with(_jet_rest[dst], w)
	_grow("JetNose", _piv[&"Spine"], Vector3(0.0, 1.2, 0.0), Vector3(0.45, 0.45, 0.12), p, Vector2(0.30, 0.74))
	_grow("JetBody", _piv[&"Backpack"], Vector3(0.0, 0.0, 0.1), Vector3(0.45, 0.35, 0.20), p, Vector2(0.34, 0.74))
	_grow("JetEngine_L", _piv[&"Knee_L"], Vector3(0.0, -0.8, 0.1), Vector3(0.75, 0.75, 0.35), p, Vector2(0.38, 0.74))
	_grow("JetEngine_R", _piv[&"Knee_R"], Vector3(0.0, -0.8, 0.1), Vector3(0.75, 0.75, 0.35), p, Vector2(0.38, 0.74))
	# 3 · Caza completo: se levantan las derivas y se encienden toberas y puntas.
	var wt: float = seg(p, Vector2(0.62, 0.95))
	for s: String in ["L", "R"]:
		var t := _frame.get_node("JetTail_" + s) as Node3D
		var sd: float = -1.0 if s == "L" else 1.0
		t.visible = wt > 0.01
		t.transform = (_jet_rest[t] as Transform3D) * Transform3D(Basis(Vector3.BACK, sd * 1.5 * (1.0 - wt)).scaled_local(Vector3(1.0, lerpf(0.4, 1.0, wt), lerpf(0.6, 1.0, wt))), Vector3.ZERO)
	for n: Node3D in _late:
		n.visible = p > 0.8
	if _wing_fire != null:
		_wing_fire.visible = not moving
	if _cape != null:
		_cape.visible = p < 0.34
	if _katana != null:
		_katana.scale = Vector3.ONE * maxf(1.0 - p * 5.0, 0.01)
		_katana.visible = p < 0.19
	robot_form.visible = p < KIT_ROBOT_OFF
	jet_form.visible = moving
	jet_form.scale = Vector3.ONE
	# Velo de llamas que sube con el cambio y tapa el relevo de formas.
	if _veil != null:
		var f: float = sin(PI * p)
		_veil.visible = f > 0.02
		_veil.scale = Vector3(lerpf(0.75, 1.5, p), lerpf(0.5, 1.0, f), lerpf(0.75, 2.0, p))
		(_veil.material_override as ShaderMaterial).set_shader_parameter(&"strength", 0.05 + 0.42 * f)

## Pieza del caza que nace encogida dentro de un pivote del robot (su −Z = arriba del robot).
func _grow(n: String, from: Node3D, at: Vector3, size: Vector3, p: float, ph: Vector2) -> void:
	var node := _frame.get_node(n) as Node3D
	var w: float = seg(p, ph)
	node.visible = w > 0.01
	var a: Transform3D = _in_frame(from) * Transform3D(Basis(Vector3.RIGHT, PI * 0.5).scaled_local(size), at)
	node.transform = a.interpolate_with(_jet_rest[node], w)

## true si el chasis tiene morro y alas plegadas: guardián GERWALK (GV-3).
func has_gerwalk() -> bool:
	return _nose != null and not _wings.is_empty()

static func seg(p: float, ph: Vector2) -> float:
	return smoothstep(ph.x, ph.y, p)

## Como seg(), pero la pieza se pasa ~4 % de su sitio y encaja. Vale exactamente 0 y 1 en los extremos.
static func snap(p: float, ph: Vector2) -> float:
	var t: float = smoothstep(ph.x, ph.y, p) - 1.0
	return 1.0 + 1.9 * t * t * t + 0.9 * t * t

## Apertura de juntas: al soltarse los seguros las piezas se separan del cuerpo y
## vuelven a pegarse al encajar. 0 en los extremos.
static func gap(p: float) -> float:
	return smoothstep(0.0, 0.14, p) * (1.0 - smoothstep(0.46, 0.68, p))

## Etapas cruzadas al pasar de 'from' a 'to' (en cualquier sentido).
static func crossed(from: float, to: float) -> Array[StringName]:
	var out: Array[StringName] = []
	for n: StringName in STAGES:
		var at: Array = STAGES[n]
		if to > from and float(at[0]) >= 0.0 and from < float(at[0]) and to >= float(at[0]):
			out.append(n)
		elif to < from and float(at[1]) >= 0.0 and from > float(at[1]) and to <= float(at[1]):
			out.append(n)
	return out

func has_heli() -> bool:
	return heli_form != null

func _bind_heli(h: Node3D) -> void:
	if h == null:
		return
	heli_form = h
	_rotor_folded = rig.find_child("RotorFolded", true, false) as Node3D
	_yoke = rig.find_child("ArtilleryYoke", true, false) as Node3D
	_heli_rotor = h.find_child("HeliRotor", true, false) as Node3D
	_heli_tail = h.find_child("TailRotor", true, false) as Node3D
	var body := h.get_node_or_null("HeliBody") as Node3D
	if body == null:
		return
	for c: Node in body.get_children():
		var n := c as Node3D
		if n == null or n == _heli_rotor or n == _heli_tail:
			continue
		if n is VisualInstance3D:
			_heli_hull.append(n)
		else:
			_heli_parts.append(n)   # HeliGun_*, HeliPod, HeliArtillery: salen de las alas
			_heli_part_rest.append(n.position)

## Arma el helicóptero: g = 0 … 1.
func _apply_heli(g: float) -> void:
	heli_form.visible = g >= HELI_ON
	if not heli_form.visible:
		return
	heli_form.scale = Vector3.ONE
	var wr: float = snap(g, PH_ROTOR)
	if _heli_rotor != null:
		_heli_rotor.scale = Vector3(maxf(wr, 0.05), 1.0, maxf(wr, 0.05))
	var hull_on: bool = g >= (VehicleMorph.SWAP if morph != null else SWAP_JET_ON)
	var wh: float = 1.0 if morph != null else snap(g, Vector2(SWAP_JET_ON - 0.06, 0.97))
	for n: Node3D in _heli_hull:
		n.visible = hull_on
		n.scale = Vector3(lerpf(0.6, 1.0, wh), lerpf(0.55, 1.0, wh), lerpf(0.7, 1.0, wh))
	if _heli_tail != null:
		_heli_tail.visible = hull_on
		_heli_tail.scale = Vector3.ONE * maxf(wh, 0.05)
	var wg: float = 1.0 if morph != null else snap(g, PH_HELI_GUNS)
	for i: int in _heli_parts.size():
		var part: Node3D = _heli_parts[i]
		var r: Vector3 = _heli_part_rest[i]
		part.visible = hull_on
		part.position = Vector3(r.x * lerpf(0.35, 1.0, wg), r.y, r.z)
		part.scale = Vector3.ONE * lerpf(0.4, 1.0, wg)

## Pose del rig. p: 0 robot … 1 caza · g: 0 … 1 guardián (GERWALK).
## free_arms: deja los brazos a la animación (espadazo en guardián).
func apply(p: float, g: float = 0.0, free_arms: bool = false) -> void:
	p = clampf(p, 0.0, 1.0)
	g = clampf(g, 0.0, 1.0)
	if unified:
		_apply_unified(p, g, free_arms)
		_show_forms(p)
		return
	if morph != null:
		_apply_morph(p, g, free_arms)
		return
	var whole: float = p
	if kit:
		p = clampf(p / KIT_ROBOT_OFF, 0.0, 1.0)   # el robot termina de plegarse antes del relevo
	var heli: bool = heli_form != null
	var ph_pitch: Vector2 = KIT_PH[0] if kit else PH_PITCH
	var ph_legs: Vector2 = KIT_PH[1] if kit else PH_LEGS
	var ph_arms: Vector2 = KIT_PH[2] if kit else PH_ARMS
	var ph_head: Vector2 = KIT_PH[3] if kit else PH_HEAD
	var gp: float = seg(g, ph_pitch)
	# Recogida final de las piezas (solo hacia un modelo de vehículo, no en el GERWALK).
	var sink: float = 0.0 if kit else maxf(seg(p, PH_SINK), seg(g, PH_SINK) if heli else 0.0)
	var open: float = 0.0 if kit else maxf(gap(p), gap(g))
	var wp: float = maxf(seg(p, ph_pitch), gp)
	var rest_rig: Transform3D = _rest[&"Rig"]
	rig.position = rest_rig.origin.lerp(_rig_target.lerp(_heli_target, gp) if heli else _rig_target, wp)
	rig.rotation = Vector3(lerpf(_pitch * seg(p, ph_pitch), -PI * 0.5 + (0.0 if heli else GW_NOSE_UP), gp), 0.0, 0.0)
	var wl: float = seg(p, ph_legs) if kit else snap(p, ph_legs)
	var gl: float = seg(g, ph_legs) if kit else snap(g, ph_legs)
	for s: String in ["L", "R"]:
		var side: float = -1.0 if s == "L" else 1.0
		# Helicóptero: piernas estiradas y juntas = botalón de cola.
		var gh := Vector3(0.0, 0.0, side * 0.09) if heli else Vector3(GW_HIP, 0.0, -side * 0.05)
		var gk := Vector3.ZERO if heli else Vector3(GW_KNEE, 0.0, 0.0)
		var ga2 := Vector3(-PI * 0.45, 0.0, 0.0) if heli else Vector3(PI * 0.5 - GW_NOSE_UP - (GW_HIP + GW_KNEE), 0.0, 0.0)
		_pose2(StringName("Hip_" + s), Vector3(_hip, 0.0, -side * 0.06), wl, gh, gl,
			Vector3(side * 0.22, -0.18, 0.0) * open, lerpf(1.0, 0.5, sink))
		_pose2(StringName("Knee_" + s), Vector3(_knee, 0.0, 0.0), wl, gk, gl, Vector3(0.0, -0.42, 0.0) * open)
		_pose2(StringName("Ankle_" + s), Vector3(_ankle, 0.0, 0.0), wl, ga2, gl, Vector3(0.0, -0.26, 0.0) * open)
	if not free_arms:
		var wa: float = seg(p, ph_arms) if kit else snap(p, ph_arms)
		var ga: float = seg(g, ph_arms) if kit else snap(g, ph_arms)
		for s: String in ["L", "R"]:
			var side: float = -1.0 if s == "L" else 1.0
			_pose2(StringName("Shoulder_" + s), Vector3(_shoulder, 0.0, -side * _arm_in), wa,
				Vector3(0.0, 0.0, -side * 0.1) if heli else Vector3(GW_SHOULDER, 0.0, -side * 0.12), ga,
				Vector3(side * (0.55 * open - 0.7 * sink), 0.12 * open, 0.0), lerpf(1.0, 0.35, sink))
			_pose2(StringName("Elbow_" + s), Vector3(_elbow, 0.0, 0.0), wa,
				Vector3.ZERO if heli else Vector3(GW_ELBOW, 0.0, 0.0), ga, Vector3(0.0, -0.3, 0.0) * open)
	_pose2(&"Spine", Vector3.ZERO, wl, Vector3.ZERO, gl)
	var wh: float = maxf(seg(p, ph_head), seg(g, ph_head))
	if _piv.has(&"Neck"):
		var neck: Node3D = _piv[&"Neck"]
		var rest: Transform3D = _rest[&"Neck"]
		neck.position = rest.origin + Vector3(0.0, 0.3 * open - HEAD_SINK * wh, 0.0)
		neck.rotation = rest.basis.get_euler().lerp(Vector3(0.55, 0.0, 0.0), wh)
	# La mochila se cierra sobre el lomo: baja sus placas y se pega al cuerpo.
	if _piv.has(&"Backpack"):
		var pack: Node3D = _piv[&"Backpack"]
		var prest: Transform3D = _rest[&"Backpack"]
		pack.position = prest.origin + Vector3(0.0, -0.35 * wh, 0.32 * open - 0.3 * wh)
		pack.basis = Basis(Quaternion.from_euler(Vector3(-0.55 * wh, 0.0, 0.0))).scaled(Vector3.ONE * lerpf(lerpf(1.0, 0.82, wh), 0.4, sink))
	var ww: float = maxf(snap(p, PH_WINGS), snap(g, PH_WINGS))
	for w: Node3D in _wings:
		var side: float = -1.0 if String(w.name).ends_with("L") else 1.0
		w.visible = ww > 0.01 and p < SWAP_JET_ON + 0.05
		w.scale = Vector3(lerpf(0.08, 1.0, ww), 1.0, 1.0)
		w.rotation = Vector3(0.0, 0.0, side * 1.2 * (1.0 - ww))
	if _feathers != null:
		_feathers.visible = ww < 0.3
	# Morro: sale del pecho deslizándose hacia delante.
	if _nose != null:
		var wn: float = maxf(snap(p, PH_NOSE), snap(g, PH_NOSE))
		_nose.visible = wn > 0.01 and p < SWAP_JET_ON   # el caza ya trae su propio morro
		_nose.scale = Vector3(lerpf(0.6, 1.0, wn), lerpf(0.15, 1.0, wn), lerpf(0.6, 1.0, wn))
	if _yoke != null:
		_yoke.rotation = Vector3(-rig.rotation.x, 0.0, 0.0)
	if kit:
		_apply_kit(whole)
		return
	_show_forms(p, heli and g >= SWAP_ROBOT_OFF)
	if heli:
		if _rotor_folded != null:
			_rotor_folded.visible = g < PH_ROTOR.x
		_apply_heli(g)

## Cambio de modelo: el caza aparece un instante antes de ocultar el robot.
func _show_forms(p: float, heli_ready: bool = false) -> void:
	robot_form.visible = p < SWAP_ROBOT_OFF and not heli_ready
	if unified:
		# El caza es la MISMA figura: entra con el robot ya quieto y sin escalarse, así no se nota.
		jet_form.visible = p >= U_SWAP_ON
		jet_form.scale = Vector3.ONE
		return
	jet_form.visible = p >= SWAP_JET_ON
	var wj: float = snap(p, Vector2(SWAP_JET_ON - 0.06, 0.97))
	jet_form.scale = Vector3(lerpf(0.45, 1.0, wj), lerpf(0.6, 1.0, wj), lerpf(0.72, 1.0, wj))

## E8: robot plegado → misma figura horneada. En el M-9 el rotor asoma antes que el fuselaje.
func _apply_morph(p: float, g: float, free_arms: bool) -> void:
	morph.apply(p, g, free_arms)
	robot_form.visible = p < SWAP_ROBOT_OFF and g < SWAP_ROBOT_OFF
	jet_form.visible = p >= VehicleMorph.SWAP
	jet_form.scale = Vector3.ONE
	if _yoke != null:
		_yoke.rotation = Vector3(-rig.rotation.x, 0.0, 0.0)
	if heli_form != null:
		if _rotor_folded != null:
			_rotor_folded.visible = g < PH_ROTOR.x
		_apply_heli(g)

## Vuelve el rig a la pose de robot (al terminar o al cambiar de chasis).
func reset() -> void:
	if morph != null:
		morph.reset()
	rig.transform = _rest[&"Rig"]
	for n: StringName in _piv:
		(_piv[n] as Node3D).transform = _rest[n]
	for w: Node3D in _wings:
		w.visible = false
	if _feathers != null:
		_feathers.visible = true
	if _nose != null:
		_nose.visible = false
	if unified:
		_rest_parts.visible = true
		for i: int in 2:
			_pads[i].basis = Basis.IDENTITY
			_mounts[i].transform = _mount_rest[i]
	jet_form.scale = Vector3.ONE
	if kit:
		for n: Node3D in _jet_rest:
			n.transform = _jet_rest[n]
			n.visible = true
		for b: Array in _blades:
			(b[0] as Node3D).visible = true
		for n: Node3D in _late:
			n.visible = true
		if _cape != null:
			_cape.visible = true
		if _wing_fire != null:
			_wing_fire.visible = true
		if _katana != null:
			_katana.visible = true
			_katana.scale = Vector3.ONE
		if _veil != null:
			_veil.visible = false
	if heli_form != null:
		if _yoke != null:
			_yoke.rotation = Vector3.ZERO
		if _rotor_folded != null:
			_rotor_folded.visible = true
		_apply_heli(1.0)   # piezas en su sitio; qué forma se ve lo decide el controlador

## Mezcla reposo → pose de caza (peso w) → pose de guardián (peso g).
func _pose2(n: StringName, euler: Vector3, w: float, gw_euler: Vector3, g: float,
		slide: Vector3 = Vector3.ZERO, size: float = 1.0) -> void:
	if not _piv.has(n):
		return
	var node: Node3D = _piv[n]
	var rest: Transform3D = _rest[n]
	node.position = rest.origin + slide
	var q: Quaternion = rest.basis.get_rotation_quaternion().slerp(Quaternion.from_euler(euler), w)
	if g > 0.0:
		q = q.slerp(Quaternion.from_euler(gw_euler), g)
	node.basis = Basis(q).scaled(rest.basis.get_scale() * size)

# =====================================================================
# E7 · GV-3: UN solo modelo para robot, caza y guardián
# =====================================================================
## vehicle.glb es este mismo rig congelado en p = 1 (tools/blender/gv3_build.py, vehicle()):
## al llegar al caza se cambia de nodo, no de figura. Si se toca una pose de caza aquí hay que
## tocarla allí y volver a exportar; lo vigila la prueba "E7: … misma figura".
const JET_Z: float = 4.6        # del rig tumbado al Airframe
const GW_DROP: float = 0.75     # el guardián vuela más bajo: pies casi en el suelo
const DEG: float = PI / 180.0

## Tramos (inicio, fin). Los de p terminan antes de U_SWAP_ON: el cambio pilla la figura quieta.
const U_SWAP_ON: float = 0.86
const U_PITCH := Vector2(0.1, 0.72)
const U_HEAD := Vector2(0.05, 0.35)
const U_LEGS := Vector2(0.12, 0.62)
const U_FEET := Vector2(0.35, 0.78)
const U_ARMS := Vector2(0.08, 0.55)
const U_TUCK := Vector2(0.35, 0.72)
const U_PACK := Vector2(0.38, 0.76)
const U_NOSE := Vector2(0.28, 0.82)
const U_WING := Vector2(0.28, 0.76)
const U_TIP := Vector2(0.38, 0.84)

## true si el chasis trae alas en dos tramos, proa y caza del mismo modelo.
var unified: bool = false
## E8: el vehículo es el robot plegado (SR-5, TITÁN-V, TITÁN-01, IGNIS-01, M-9). null en el resto.
var morph: VehicleMorph
## Guardián vivo (lo alimenta MechaController cada cuadro; 0 = pose base).
var aim: Vector2 = Vector2.ZERO        # x = cabeceo (+ arriba), y = guiñada (+ izquierda), rad
var leg_sway: Vector2 = Vector2.ZERO   # x = atrás al avanzar, y = a los lados, rad
var wing_flex: Vector2 = Vector2.ZERO  # aleteo por lado (izquierda, derecha), rad
var _gw_target: Vector3 = Vector3.ZERO
var _tips: Array[Node3D] = []
var _pads: Array[Node3D] = []
var _mounts: Array[Node3D] = []
var _mount_rest: Array[Transform3D] = []
var _rest_parts: Node3D

func _bind_unified(r: Node3D) -> void:
	_rest_parts = r.find_child("FoldRest", true, false) as Node3D
	for s: String in ["L", "R"]:
		var tip := r.find_child("TipWing_" + s, true, false) as Node3D
		var sh := _piv.get(StringName("Shoulder_" + s)) as Node3D
		var pad := sh.find_child("Plate_pauldron", true, false) as Node3D if sh != null else null
		var mount := r.find_child("WeaponMount_" + s, true, false) as Node3D
		if tip == null or pad == null or mount == null:
			return
		_tips.append(tip)
		_pads.append(pad)
		_mounts.append(mount)
		_mount_rest.append(mount.transform)
	unified = _rest_parts != null and _nose != null and _wings.size() == 2

## Arma bajo el ala: en Spine (robot plegado) y en Airframe (caza). Es el mismo punto.
static func _belly_gun(side: float) -> Transform3D:
	return Transform3D(Basis(Vector3.BACK, PI), Vector3(1.15 * side, 0.9, -1.35))

static func belly_gun_in_jet(side: float) -> Vector3:
	var o: Vector3 = _belly_gun(side).origin + Vector3(0.0, 4.1, 0.0)
	return Vector3(o.x, o.z, JET_Z - o.y)

static func _rot(axis: Vector3, deg: float) -> Basis:
	return Basis(axis, deg * DEG)

## Reposo → caza (peso w) → guardián (peso v), en números.
static func _mix(rest: float, jet: float, gw: float, w: float, v: float) -> float:
	return lerpf(lerpf(rest, jet, w), gw, v)

func _apply_unified(p: float, g: float, free_arms: bool) -> void:
	var moving: bool = p > 0.0 or g > 0.0
	var jp: float = seg(p, U_PITCH)
	var gp: float = seg(g, U_PITCH)
	rig.position = (_rest[&"Rig"] as Transform3D).origin.lerp(_rig_target, jp).lerp(_gw_target, gp)
	rig.rotation = Vector3(_mix(0.0, -90.0, -78.0, jp, gp) * DEG, 0.0, 0.0)
	# Cabeza hundida entre el cuello alto; la mochila gira y sus toberas miran atrás.
	var wh: float = maxf(seg(p, U_HEAD), seg(g, U_HEAD))
	var neck: Node3D = _piv[&"Neck"]
	neck.transform = Transform3D(_rot(Vector3.RIGHT, 35.0 * wh), (_rest[&"Neck"] as Transform3D).origin + Vector3(0.0, -0.95 * wh, 0.0))
	var spine: Node3D = _piv[&"Spine"]
	spine.transform = (_rest[&"Spine"] as Transform3D) if moving else spine.transform
	var wk: float = maxf(seg(p, U_PACK), seg(g, U_PACK))
	var pack: Node3D = _piv[&"Backpack"]
	pack.transform = Transform3D(_rot(Vector3.RIGHT, 90.0 * wk).scaled(Vector3.ONE * lerpf(1.0, 0.86, wk)),
		(_rest[&"Backpack"] as Transform3D).origin.lerp(Vector3(0.0, 1.0, 0.86), wk))
	_unified_legs(p, g)
	_unified_arms(p, g, free_arms)
	_unified_wings(p, g, moving)
	_unified_gap(maxf(gap(p), gap(g)), free_arms)

## Las piezas se sueltan un poco de su articulación y vuelven a encajar (0 en reposo, caza y guardián).
func _unified_gap(open: float, free_arms: bool) -> void:
	if open <= 0.0:
		return
	(_piv[&"Neck"] as Node3D).position.y += 0.3 * open
	for s: String in ["L", "R"]:
		var side: float = -1.0 if s == "L" else 1.0
		(_piv[StringName("Hip_" + s)] as Node3D).position += Vector3(side * 0.22, -0.18, 0.0) * open
		(_piv[StringName("Knee_" + s)] as Node3D).position.y -= 0.42 * open
		(_piv[StringName("Ankle_" + s)] as Node3D).position.y -= 0.26 * open
		if not free_arms:
			(_piv[StringName("Shoulder_" + s)] as Node3D).position += Vector3(side * 0.55, 0.12, 0.0) * open
			(_piv[StringName("Elbow_" + s)] as Node3D).position.y -= 0.3 * open

func _unified_legs(p: float, g: float) -> void:
	var w: float = seg(p, U_LEGS)
	var v: float = seg(g, U_LEGS)
	var fw: float = seg(p, U_FEET)
	var fv: float = seg(g, U_FEET)
	for s: String in ["L", "R"]:
		var side: float = -1.0 if s == "L" else 1.0
		var hr: Transform3D = _rest[StringName("Hip_" + s)]
		var hip: Node3D = _piv[StringName("Hip_" + s)]
		var knee: Node3D = _piv[StringName("Knee_" + s)]
		var ankle: Node3D = _piv[StringName("Ankle_" + s)]
		# Guardián: agachado, con las rodillas adelante. La inercia las lleva atrás y a los lados.
		var sway_x: float = -leg_sway.x * v
		hip.transform = Transform3D(
			_rot(Vector3.RIGHT, _mix(0.0, 0.0, 112.0, w, v) + sway_x / DEG) * _rot(Vector3.BACK, side * _mix(0.0, 2.0, 11.0, w, v) + leg_sway.y * v / DEG),
			Vector3(side * _mix(absf(hr.origin.x), 0.74, 1.0, fw, fv), _mix(hr.origin.y, 0.12, -0.2, fw, fv), 0.0))
		knee.transform = Transform3D(_rot(Vector3.RIGHT, _mix(0.0, 0.0, -58.0, w, v) + sway_x * 0.6 / DEG), (_rest[StringName("Knee_" + s)] as Transform3D).origin)
		ankle.transform = Transform3D(_rot(Vector3.RIGHT, _mix(0.0, -90.0, 24.0, fw, fv) - sway_x * 0.8 / DEG)
			* _rot(Vector3.BACK, -side * 11.0 * fv), (_rest[StringName("Ankle_" + s)] as Transform3D).origin)

func _unified_arms(p: float, g: float, free_arms: bool) -> void:
	var w: float = seg(p, U_ARMS)
	var v: float = seg(g, U_ARMS)
	var tw: float = seg(p, U_TUCK)
	var tv: float = seg(g, U_TUCK)
	for i: int in 2:
		var side: float = -1.0 if i == 0 else 1.0
		var s: String = "L" if i == 0 else "R"
		var sh: Node3D = _piv[StringName("Shoulder_" + s)]
		var el: Node3D = _piv[StringName("Elbow_" + s)]
		var sr: Transform3D = _rest[StringName("Shoulder_" + s)]
		var er: Transform3D = _rest[StringName("Elbow_" + s)]
		var pos := Vector3(side * _mix(absf(sr.origin.x), 1.72, 2.05, tw, tv), sr.origin.y, _mix(sr.origin.z, -0.45, -0.25, tw, tv))
		if free_arms:
			sh.position = pos
		else:
			# El brazo cuelga y el antebrazo apunta al blanco: guiñada en el hombro, cabeceo en el codo.
			sh.transform = Transform3D(_rot(Vector3.BACK, aim.y * v / DEG) * _rot(Vector3.RIGHT, _mix(0.0, 0.0, 88.0, w, v))
				* _rot(Vector3.BACK, side * _mix(0.0, -1.0, 13.0, w, v)), pos)
			el.transform = Transform3D(_rot(Vector3.RIGHT, _mix(0.0, 0.0, 80.0, w, v) + aim.x * v / DEG), er.origin)
		# La hombrera gira aparte: sus plumas quedan siempre hacia atrás.
		var pad_jet: Quaternion = Quaternion(Vector3.RIGHT, PI * 0.5)
		var pad_gw: Quaternion = (sh.basis.orthonormalized().inverse() * _rot(Vector3.RIGHT, 70.0)).get_rotation_quaternion()
		if i == 1:
			pad_gw = Quaternion(pad_gw.x, -pad_gw.y, -pad_gw.z, pad_gw.w)  # su malla está espejada
		_pads[i].basis = Basis(Quaternion.IDENTITY.slerp(pad_jet, tw).slerp(pad_gw, tv))
		# Las armas pasan de la mano al vientre, apuntando a proa.
		var gun: float = tw * (1.0 - tv)
		if gun > 0.0:
			var hand: Transform3D = sh.transform * el.transform
			_mounts[i].transform = _mount_rest[i].interpolate_with(hand.affine_inverse() * _belly_gun(side), gun)
			_mount_moved = true
		elif _mount_moved:
			_mounts[i].transform = _mount_rest[i]
	_mount_moved = _mount_moved and tw * (1.0 - tv) > 0.0
var _mount_moved: bool = false

func _unified_wings(p: float, g: float, moving: bool) -> void:
	_rest_parts.visible = not moving
	var w: float = seg(p, U_WING)
	var v: float = seg(g, U_WING)
	var tw: float = seg(p, U_TIP)
	var tv: float = seg(g, U_TIP)
	for i: int in 2:
		var side: float = -1.0 if i == 0 else 1.0
		var flex: float = (wing_flex.x if i == 0 else wing_flex.y) * v / DEG
		_wings[i].visible = moving
		_wings[i].transform = Transform3D(_rot(Vector3.RIGHT, _mix(-16.0, 0.0, 0.0, w, v)) * _rot(Vector3.BACK, side * _mix(50.0, 0.0, 8.0, w, v))
			* _rot(Vector3.UP, side * (_mix(0.0, -20.0, -30.0, w, v) - flex)), Vector3(1.2 * side, 1.95, 1.12))
		_tips[i].basis = _rot(Vector3.BACK, side * _mix(-104.0, 0.0, -6.0, tw, tv)) * _rot(Vector3.UP, side * (_mix(22.0, 32.0, 46.0, tw, tv) - flex * 0.7))
	# Proa: plegada a la espalda, pasa por encima de la cabeza hundida y encaja en el pecho.
	var wn: float = maxf(seg(p, U_NOSE), seg(g, U_NOSE))
	_nose.visible = moving
	_nose.transform = Transform3D(_rot(Vector3.RIGHT, -180.0 * (1.0 - wn)), Vector3(0.0, 2.72, lerpf(1.92, 1.42, wn)))
