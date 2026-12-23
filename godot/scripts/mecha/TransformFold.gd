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
## Solo es visual: la física y el estado Transform no cambian de duración.

## Tramos de cada etapa (inicio, fin) sobre p o g.
const PH_PITCH := Vector2(0.05, 0.6)
const PH_LEGS := Vector2(0.15, 0.6)
const PH_ARMS := Vector2(0.25, 0.7)
const PH_HEAD := Vector2(0.35, 0.75)
const PH_WINGS := Vector2(0.45, 0.85)
const PH_NOSE := Vector2(0.55, 0.88)
## A partir de aquí se ve el caza; el robot se oculta en SWAP_ROBOT_OFF.
const SWAP_JET_ON: float = 0.86
const SWAP_ROBOT_OFF: float = 0.9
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
	# Centro del cuerpo tumbado alineado con el eje del caza: (0, axis_y, ~centro del fuselaje).
	var s: float = r.scale.y
	var design_h: float = height / maxf(s, 0.001)
	f._rig_target = Vector3(0.0, axis_y, -0.6 + design_h * 0.5 * s)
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

## Pose del rig. p: 0 robot … 1 caza · g: 0 … 1 guardián (GERWALK).
## free_arms: deja los brazos a la animación (espadazo en guardián).
func apply(p: float, g: float = 0.0, free_arms: bool = false) -> void:
	p = clampf(p, 0.0, 1.0)
	g = clampf(g, 0.0, 1.0)
	var whole: float = p
	if kit:
		p = clampf(p / KIT_ROBOT_OFF, 0.0, 1.0)   # el robot termina de plegarse antes del relevo
	var gp: float = seg(g, PH_PITCH)
	var wp: float = maxf(seg(p, PH_PITCH), gp)
	var rest_rig: Transform3D = _rest[&"Rig"]
	rig.position = rest_rig.origin.lerp(_rig_target, wp)
	rig.rotation = Vector3(lerpf(_pitch * seg(p, PH_PITCH), -PI * 0.5 + GW_NOSE_UP, gp), 0.0, 0.0)
	var wl: float = seg(p, PH_LEGS)
	var gl: float = seg(g, PH_LEGS)
	for s: String in ["L", "R"]:
		var side: float = -1.0 if s == "L" else 1.0
		_pose2(StringName("Hip_" + s), Vector3(_hip, 0.0, -side * 0.06), wl, Vector3(GW_HIP, 0.0, -side * 0.05), gl)
		_pose2(StringName("Knee_" + s), Vector3(_knee, 0.0, 0.0), wl, Vector3(GW_KNEE, 0.0, 0.0), gl)
		_pose2(StringName("Ankle_" + s), Vector3(_ankle, 0.0, 0.0), wl,
			Vector3(PI * 0.5 - GW_NOSE_UP - (GW_HIP + GW_KNEE), 0.0, 0.0), gl)
	if not free_arms:
		var wa: float = seg(p, PH_ARMS)
		var ga: float = seg(g, PH_ARMS)
		for s: String in ["L", "R"]:
			var side: float = -1.0 if s == "L" else 1.0
			_pose2(StringName("Shoulder_" + s), Vector3(_shoulder, 0.0, -side * _arm_in), wa, Vector3(GW_SHOULDER, 0.0, -side * 0.12), ga)
			_pose2(StringName("Elbow_" + s), Vector3(_elbow, 0.0, 0.0), wa, Vector3(GW_ELBOW, 0.0, 0.0), ga)
	_pose2(&"Spine", Vector3.ZERO, wl, Vector3.ZERO, gl)
	var wh: float = maxf(seg(p, PH_HEAD), seg(g, PH_HEAD))
	if _piv.has(&"Neck"):
		var neck: Node3D = _piv[&"Neck"]
		var rest: Transform3D = _rest[&"Neck"]
		neck.position = rest.origin + Vector3(0.0, -HEAD_SINK * wh, 0.0)
		neck.rotation = rest.basis.get_euler().lerp(Vector3(0.55, 0.0, 0.0), wh)
	# La mochila se cierra sobre el lomo: baja sus placas y se pega al cuerpo.
	if _piv.has(&"Backpack"):
		var pack: Node3D = _piv[&"Backpack"]
		var prest: Transform3D = _rest[&"Backpack"]
		pack.position = prest.origin + Vector3(0.0, -0.35 * wh, -0.3 * wh)
		pack.basis = Basis(Quaternion.from_euler(Vector3(-0.55 * wh, 0.0, 0.0))).scaled(Vector3.ONE * lerpf(1.0, 0.82, wh))
	var ww: float = maxf(seg(p, PH_WINGS), seg(g, PH_WINGS))
	for w: Node3D in _wings:
		var side: float = -1.0 if String(w.name).ends_with("L") else 1.0
		w.visible = ww > 0.01
		w.scale = Vector3(lerpf(0.08, 1.0, ww), 1.0, 1.0)
		w.rotation = Vector3(0.0, 0.0, side * 1.2 * (1.0 - ww))
	if _feathers != null:
		_feathers.visible = ww < 0.3
	# Morro: sale del pecho deslizándose hacia delante.
	if _nose != null:
		var wn: float = maxf(seg(p, PH_NOSE), seg(g, PH_NOSE))
		_nose.visible = wn > 0.01
		_nose.scale = Vector3(lerpf(0.6, 1.0, wn), lerpf(0.15, 1.0, wn), lerpf(0.6, 1.0, wn))
	if kit:
		_apply_kit(whole)
		return
	# Cambio de modelo: el caza aparece un instante antes de ocultar el robot.
	robot_form.visible = p < SWAP_ROBOT_OFF
	jet_form.visible = p >= SWAP_JET_ON
	jet_form.scale = Vector3.ONE * lerpf(0.9, 1.0, smoothstep(SWAP_JET_ON, 1.0, p))

## Vuelve el rig a la pose de robot (al terminar o al cambiar de chasis).
func reset() -> void:
	rig.transform = _rest[&"Rig"]
	for n: StringName in _piv:
		(_piv[n] as Node3D).transform = _rest[n]
	for w: Node3D in _wings:
		w.visible = false
	if _feathers != null:
		_feathers.visible = true
	if _nose != null:
		_nose.visible = false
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

## Mezcla reposo → pose de caza (peso w) → pose de guardián (peso g).
func _pose2(n: StringName, euler: Vector3, w: float, gw_euler: Vector3, g: float) -> void:
	if not _piv.has(n):
		return
	var node: Node3D = _piv[n]
	var rest: Transform3D = _rest[n]
	node.position = rest.origin
	var q: Quaternion = rest.basis.get_rotation_quaternion().slerp(Quaternion.from_euler(euler), w)
	if g > 0.0:
		q = q.slerp(Quaternion.from_euler(gw_euler), g)
	node.basis = Basis(q).scaled(rest.basis.get_scale())
