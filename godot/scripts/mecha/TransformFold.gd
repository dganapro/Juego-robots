class_name TransformFold
extends RefCounted
## T1: transformación MECÁNICA robot ↔ caza (piloto GV-3).
## En vez de encoger un modelo y agrandar otro, el propio esqueleto del robot se
## pliega en pose de caza por etapas y al final se cambia al modelo del caza, que
## ya tiene la misma silueta:
##   1) el cuerpo se tumba hacia delante (la mochila queda arriba, como el lomo),
##   2) las piernas se estiran hacia atrás y los pies giran como toberas,
##   3) los brazos se pegan al cuerpo,
##   4) la cabeza se hunde en el pecho,
##   5) las alas salen de la mochila y se abren,
##   6) cambio al caza (pequeño "clic" de escala).
## p = 0 robot · p = 1 caza. De caza a robot se recorre al revés.
## Solo es visual: la física y el estado Transform no cambian de duración.

## Tramos de cada etapa (inicio, fin) sobre p.
const PH_PITCH := Vector2(0.05, 0.6)
const PH_LEGS := Vector2(0.15, 0.6)
const PH_ARMS := Vector2(0.25, 0.7)
const PH_HEAD := Vector2(0.35, 0.75)
const PH_WINGS := Vector2(0.45, 0.85)
## A partir de aquí se ve el caza; el robot se oculta en SWAP_ROBOT_OFF.
const SWAP_JET_ON: float = 0.86
const SWAP_ROBOT_OFF: float = 0.9
## Cuánto se hunde la cabeza (unidades de diseño del rig).
const HEAD_SINK: float = 0.85

var rig: Node3D
var robot_form: Node3D
var jet_form: Node3D
var _piv: Dictionary = {}
var _rest: Dictionary = {}  # StringName → Transform3D de reposo
var _rig_target: Vector3 = Vector3.ZERO
var _wings: Array[Node3D] = []

## Devuelve null si el visual no tiene las piezas para plegarse (otros chasis).
static func create(visual: Node3D, height: float, axis_y: float) -> TransformFold:
	if visual == null:
		return null
	var rf := visual.get_node_or_null("RobotForm") as Node3D
	var jf := visual.get_node_or_null("JetForm") as Node3D
	var r := rf.get_node_or_null("Rig") as Node3D if rf != null else null
	if r == null or jf == null or visual.find_child("DeployWing_L", true, false) == null:
		return null
	var f := TransformFold.new()
	f.rig = r
	f.robot_form = rf
	f.jet_form = jf
	for n: String in ["Hip_L", "Hip_R", "Knee_L", "Knee_R", "Ankle_L", "Ankle_R", "Shoulder_L", "Shoulder_R",
			"Elbow_L", "Elbow_R", "Neck", "Spine", "Backpack", "DeployWing_L", "DeployWing_R"]:
		var node := r.find_child(n, true, false) as Node3D
		if node != null:
			f._piv[StringName(n)] = node
			f._rest[StringName(n)] = node.transform
	f._rest[&"Rig"] = r.transform
	for wn: StringName in [&"DeployWing_L", &"DeployWing_R"]:
		if f._piv.has(wn):
			f._wings.append(f._piv[wn])
	# Centro del cuerpo tumbado alineado con el eje del caza: (0, axis_y, ~centro del fuselaje).
	var s: float = r.scale.y
	var design_h: float = height / maxf(s, 0.001)
	f._rig_target = Vector3(0.0, axis_y, -0.6 + design_h * 0.5 * s)
	return f

static func seg(p: float, ph: Vector2) -> float:
	return smoothstep(ph.x, ph.y, p)

## Pose del rig para p (0 robot … 1 caza). Mezcla desde la pose de reposo.
func apply(p: float) -> void:
	p = clampf(p, 0.0, 1.0)
	var wp: float = seg(p, PH_PITCH)
	var rest_rig: Transform3D = _rest[&"Rig"]
	rig.position = rest_rig.origin.lerp(_rig_target, wp)
	rig.rotation = Vector3(-PI * 0.5 * wp, 0.0, 0.0)
	var wl: float = seg(p, PH_LEGS)
	for s: String in ["L", "R"]:
		var side: float = -1.0 if s == "L" else 1.0
		_pose(StringName("Hip_" + s), Vector3(0.0, 0.0, -side * 0.06), wl)
		_pose(StringName("Knee_" + s), Vector3.ZERO, wl)
		_pose(StringName("Ankle_" + s), Vector3(-PI * 0.45, 0.0, 0.0), wl)
	var wa: float = seg(p, PH_ARMS)
	for s: String in ["L", "R"]:
		var side: float = -1.0 if s == "L" else 1.0
		_pose(StringName("Shoulder_" + s), Vector3(0.0, 0.0, -side * 0.1), wa)
		_pose(StringName("Elbow_" + s), Vector3.ZERO, wa)
	_pose(&"Spine", Vector3.ZERO, wl)
	var wh: float = seg(p, PH_HEAD)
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
	var ww: float = seg(p, PH_WINGS)
	for w: Node3D in _wings:
		var side: float = -1.0 if String(w.name).ends_with("L") else 1.0
		w.visible = ww > 0.01
		w.scale = Vector3(lerpf(0.08, 1.0, ww), 1.0, 1.0)
		w.rotation = Vector3(0.0, 0.0, side * 1.2 * (1.0 - ww))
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
	jet_form.scale = Vector3.ONE

func _pose(n: StringName, euler: Vector3, w: float) -> void:
	if not _piv.has(n):
		return
	var node: Node3D = _piv[n]
	var rest: Transform3D = _rest[n]
	node.position = rest.origin
	node.basis = Basis(rest.basis.get_rotation_quaternion().slerp(Quaternion.from_euler(euler), w)).scaled(rest.basis.get_scale())
