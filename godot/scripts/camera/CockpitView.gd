class_name CockpitView
extends Node3D
## Vista de cabina (primera persona). B / cruceta derecha / botón CABINA alternan.
##  · CameraRig lleva el ojo a la cabeza del robot (eye_transform) y este nodo dibuja la
##    cabina delante de la cámara: tablero, montantes, consola y luces, todo en UNA malla.
##  · Lo propio que taparía la vista (cabeza, o el vehículo entero) pasa a una capa que esta
##    cámara no dibuja; las sombras se conservan. Brazos, armas, espada y escudo sí se ven.
##  · Peso: el tablero se retrasa con las aceleraciones y cabecea con los pasos (ajustable).
##  · Daño: grietas en la pantalla, estática al recibir golpes y alarma con poca vida.

const OWN_LAYER: int = 1 << 18
const ALARM_HP: float = 0.3

var rig: CameraRig
var mecha: MechaController
var _mesh: MeshInstance3D
var _mat: ShaderMaterial
var _layer: CanvasLayer
var _glass: ColorRect
var _gmat: ShaderMaterial
var _hidden: Array[VisualInstance3D] = []
var _was_on: bool = false
var _boot: float = 0.0
var _noise: float = 0.0
var _alarm_t: float = 0.0
var _sway: Vector3 = Vector3.ZERO
var _sway_v: Vector3 = Vector3.ZERO
var _last_v: Vector3 = Vector3.ZERO
static var _cache: ArrayMesh

func setup(p_rig: CameraRig, m: MechaController) -> void:
	rig = p_rig
	mecha = m
	name = "Cockpit"
	visible = false
	_mesh = MeshInstance3D.new()
	_mesh.mesh = _build_mesh()
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh.extra_cull_margin = 100.0
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://art/ui/cockpit.gdshader")
	_mesh.material_override = _mat
	add_child(_mesh)
	_layer = CanvasLayer.new()
	_layer.layer = 5   # sobre el mundo, bajo el HUD
	add_child(_layer)
	_glass = ColorRect.new()
	_glass.set_anchors_preset(Control.PRESET_FULL_RECT)
	_glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gmat = ShaderMaterial.new()
	_gmat.shader = load("res://art/ui/cockpit_glass.gdshader")
	_glass.material = _gmat
	_glass.visible = false
	_layer.add_child(_glass)
	m.chassis_changed.connect(func(_c: ChassisData) -> void: _refresh_own.call_deferred())
	m.mode_changed.connect(func(_f: MechaController.Mode) -> void: _refresh_own.call_deferred())
	m.damaged.connect(_on_damaged)
	m.loadout.blocked.connect(func(_p: bool) -> void: _noise = maxf(_noise, 0.35))

func active() -> bool:
	return Settings.first_person and mecha.alive and not rig.remote_control

func toggle() -> void:
	Settings.first_person = not Settings.first_person
	Settings.save_settings()
	mecha.play_sfx(&"SFX_Servo", 0.02, -2.0, 1.4)

func _on_damaged(amount: float, _src: Vector3) -> void:
	_noise = clampf(_noise + amount / maxf(mecha.max_health, 1.0) * 7.0, 0.3, 1.0)
	_sway_v += Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 0.4), 0.0) * 0.7

## Punto de vista en el mundo: el ojo va fijo al cuerpo y toma parte del vaivén de la cabeza.
func eye_position(origin: Vector3) -> Vector3:
	var h: float = mecha.chassis.height if mecha.chassis != null else 8.0
	var fwd := Vector3(-sin(rig.yaw), 0.0, -cos(rig.yaw))
	if mecha.mode == MechaController.Mode.JET or mecha.is_heli_form():
		return origin + Vector3.UP * (4.4 if mecha.is_flying_form() else 3.4) + fwd * 1.2
	var eye: Vector3 = origin + Vector3.UP * h * 0.80 + fwd * h * 0.15
	var neck: Node3D = mecha.get_pivot(&"Neck")
	if neck != null and not mecha.is_gerwalk():
		var dy: float = neck.global_position.y - (mecha.global_position.y + h * 0.80)
		eye.y += clampf(dy, -h * 0.14, h * 0.05) * lerpf(0.25, 1.0, Settings.cockpit_bob)
	return eye

func _process(delta: float) -> void:
	var on: bool = active() and rig.fp_blend() > 0.75
	if on != _was_on:
		_was_on = on
		visible = on
		_boot = 1.0 if on else 0.0
		_refresh_own()
	if not on:
		_glass.visible = false
		return
	var dt: float = minf(delta / maxf(Engine.time_scale, 0.001), 0.05)
	_boot = maxf(_boot - dt * 2.4, 0.0)
	_noise = maxf(_noise - dt * 1.9, 0.0)
	_frame_to_view()
	_update_sway(dt)
	var hp: float = clampf(mecha.health / maxf(mecha.max_health, 1.0), 0.0, 1.0)
	var alert: float = 1.0 if hp < ALARM_HP else 0.0
	_mat.set_shader_parameter(&"alert", alert)
	_mat.set_shader_parameter(&"power", 1.0 - _boot - _noise * 0.35)
	_mat.set_shader_parameter(&"hp", hp)
	_mat.set_shader_parameter(&"energy", clampf(mecha.energy / maxf(mecha.max_energy, 1.0), 0.0, 1.0))
	var crack: float = smoothstep(0.75, 0.10, hp)
	_glass.visible = crack > 0.01 or _noise > 0.01 or _boot > 0.0 or alert > 0.0
	if _glass.visible:
		_gmat.set_shader_parameter(&"crack", crack)
		_gmat.set_shader_parameter(&"noise", _noise)
		_gmat.set_shader_parameter(&"boot", _boot)
		_gmat.set_shader_parameter(&"alert", alert)
	if alert > 0.0:
		_alarm_t -= dt
		if _alarm_t <= 0.0:
			_alarm_t = 1.4
			mecha.play_sfx(&"SFX_Charge", 0.0, -13.0, 2.3)

## La cabina está modelada en coordenadas de pantalla: encaja con cualquier FOV y proporción.
func _frame_to_view() -> void:
	var s: Vector2 = get_viewport().get_visible_rect().size
	var t: float = tan(deg_to_rad(rig.camera.fov) * 0.5)
	_mesh.scale = Vector3(t * s.x / maxf(s.y, 1.0), t, 1.0)

## El tablero cuelga de un muelle: se adelanta al frenar y se hunde al acelerar o caer.
func _update_sway(dt: float) -> void:
	var v: Vector3 = mecha.velocity
	var acc: Vector3 = (v - _last_v) / maxf(dt, 0.001)
	_last_v = v
	var l: Vector3 = (rig.camera.global_basis.inverse() * acc).limit_length(90.0)
	var goal := Vector3(-l.x * 0.00035, -l.y * 0.0004, 0.0) * Settings.cockpit_bob
	_sway_v += ((goal - _sway) * 120.0 - _sway_v * 13.0) * dt
	_sway = (_sway + _sway_v * dt).limit_length(0.05)
	_mesh.position = _sway
	_mesh.rotation.z = -_sway.x * 0.8

## Manda a la capa propia lo que taparía la vista en la forma actual.
func _refresh_own() -> void:
	for n: VisualInstance3D in _hidden:
		if is_instance_valid(n):
			n.layers = 1
	_hidden.clear()
	rig.camera.set_cull_mask_value(19, not _was_on)
	if not _was_on or mecha.visual == null:
		return
	var roots: Array[Node] = []
	var neck: Node3D = mecha.get_pivot(&"Neck")
	if neck != null:
		roots.append(neck)
	for f: Node3D in [mecha.jet_form, mecha.heli_form]:
		if f != null:
			roots.append(f)
	if mecha.mode != MechaController.Mode.ROBOT and mecha.robot_form != null:
		roots.append(mecha.robot_form)
	for r: Node in roots:
		for n: Node in r.find_children("*", "VisualInstance3D", true, false):
			(n as VisualInstance3D).layers = OWN_LAYER
			_hidden.append(n as VisualInstance3D)

# =====================================================================
# Malla. x, y en −1..1 de pantalla a z = −1; UV2.x = tipo de superficie:
# 0 armazón · 1 filo encendido · 2 pantalla de datos · 3 botones · 4 luz de alarma
# =====================================================================
static func _build_mesh() -> ArrayMesh:
	if _cache != null:
		return _cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Polígono plano frontal con profundidad: cada punto se da en pantalla y se escala por su z.
	var P := func(x: float, y: float, z: float) -> Vector3:
		return Vector3(x * z, y * z, -z)
	var quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tag: float, shade: float) -> void:
		var uv := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		var v := [a, b, c, d]
		for i: int in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uv[i])
			st.set_uv2(Vector2(tag, shade))
			st.add_vertex(v[i])
	for sd: float in [-1.0, 1.0]:
		# Montantes: cara exterior oscura, cara interior clara y filo de luz.
		quad.call(P.call(1.25 * sd, -1.1, 0.80), P.call(0.93 * sd, -0.72, 0.95), P.call(0.86 * sd, 1.1, 0.95), P.call(1.25 * sd, 1.1, 0.80), 0.0, 0.34)
		quad.call(P.call(0.93 * sd, -0.72, 0.95), P.call(0.905 * sd, -0.70, 1.10), P.call(0.835 * sd, 1.1, 1.10), P.call(0.86 * sd, 1.1, 0.95), 0.0, 0.62)
		quad.call(P.call(0.905 * sd, -0.55, 1.09), P.call(0.900 * sd, -0.55, 1.09), P.call(0.848 * sd, 0.78, 1.09), P.call(0.853 * sd, 0.78, 1.09), 1.0, 1.0)
		# Riostra del techo.
		quad.call(P.call(0.86 * sd, 0.80, 1.0), P.call(0.30 * sd, 0.985, 1.0), P.call(0.30 * sd, 1.1, 1.0), P.call(0.86 * sd, 0.90, 1.0), 0.0, 0.46)
		# Tablero: ala, borde superior y pantalla inclinada.
		quad.call(P.call(1.25 * sd, -0.70, 0.92), P.call(0.30 * sd, -0.665, 0.98), P.call(0.36 * sd, -1.15, 0.72), P.call(1.25 * sd, -1.15, 0.72), 0.0, 0.40)
		quad.call(P.call(1.25 * sd, -0.665, 1.05), P.call(0.27 * sd, -0.625, 1.10), P.call(0.30 * sd, -0.665, 0.98), P.call(1.25 * sd, -0.70, 0.92), 0.0, 0.74)
		quad.call(P.call(0.90 * sd, -0.677, 1.03), P.call(0.31 * sd, -0.652, 1.05), P.call(0.31 * sd, -0.657, 1.04), P.call(0.90 * sd, -0.682, 1.02), 1.0, 1.0)
		# Botones a los lados de la consola.
		quad.call(P.call(0.34 * sd, -0.70, 0.93), P.call(0.50 * sd, -0.706, 0.92), P.call(0.51 * sd, -0.80, 0.86), P.call(0.36 * sd, -0.80, 0.86), 3.0, 1.0)
		# Luz de alarma en cada montante.
		quad.call(P.call(0.925 * sd, 0.42, 0.93), P.call(0.885 * sd, 0.42, 0.93), P.call(0.880 * sd, 0.54, 0.93), P.call(0.920 * sd, 0.54, 0.93), 4.0, 1.0)
	# Consola central: aloja el radar del visor.
	quad.call(P.call(-0.27, -0.625, 1.10), P.call(0.27, -0.625, 1.10), P.call(0.30, -0.665, 0.98), P.call(-0.30, -0.665, 0.98), 0.0, 0.80)
	quad.call(P.call(-0.30, -0.665, 0.98), P.call(0.30, -0.665, 0.98), P.call(0.36, -1.15, 0.72), P.call(-0.36, -1.15, 0.72), 0.0, 0.50)
	# Consola del techo con pantalla.
	quad.call(P.call(-0.30, 0.90, 0.95), P.call(0.30, 0.90, 0.95), P.call(0.34, 1.15, 0.85), P.call(-0.34, 1.15, 0.85), 0.0, 0.42)
	_cache = st.commit()
	return _cache
