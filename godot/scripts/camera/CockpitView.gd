class_name CockpitView
extends Node3D
## Vista de cabina (primera persona). B / cruceta derecha / botón CABINA alternan.
##  · CameraRig lleva el ojo a la cabeza del robot (eye_transform) y este nodo dibuja la
##    cabina delante de la cámara: tablero, montantes, consola y luces, todo en UNA malla.
##  · Lo propio que taparía la vista (cabeza, o el vehículo entero) pasa a una capa que esta
##    cámara no dibuja; las sombras se conservan. Brazos, armas, espada y escudo sí se ven.
##  · E11 · Cada forma tiene SU cabina (Kind): robot = puente alto; caza = burbuja, palanca,
##    horizonte y fuerza G; moto = manillar, sin techo y el mundo se inclina en la curva;
##    blindado = visor estrecho con el cañón al lado; jeep = parabrisas y volante; helicóptero =
##    burbuja con cíclico, rotor y vibración. Mallas en CockpitMesh. Solo el ALABEO mueve la
##    vista (gira sobre la mira): el cabeceo lo hace el tablero, para no desviar la puntería.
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
enum Kind { ROBOT, JET, BIKE, TANK, JEEP, HELI }
var kind: Kind = Kind.ROBOT
## Piezas móviles e instrumentos: {node, at (−1..1 de pantalla), z, id}
var _parts: Array[Dictionary] = []
## Alabeo de la vista (rad) y desplazamiento lateral del ojo (m): los aplica CameraRig.
var view_roll: float = 0.0
var eye_shift: float = 0.0
var gforce: float = 0.0
var _turn: float = 0.0
var _last_yaw: float = 0.0
var _last_face: float = 0.0
var _recoil: float = 0.0
var _t: float = 0.0
## E18 · Fogonazo sobre el tablero, casquillos frente al vidrio y robot oculto al cruzarlo.
var flash: float = 0.0
var _flare: float = 0.0
var _flash_at: Vector2 = Vector2.ZERO
var _veiled: bool = false
var _shells: Array[Dictionary] = []
var _shell_i: int = 0
## Casquillos lanzados frente al vidrio (pruebas).
var shells_made: int = 0

func setup(p_rig: CameraRig, m: MechaController) -> void:
	rig = p_rig
	mecha = m
	name = "Cockpit"
	visible = false
	_mesh = MeshInstance3D.new()
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh.extra_cull_margin = 100.0
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://art/ui/cockpit.gdshader")
	_mesh.material_override = _mat
	add_child(_mesh)
	_set_kind(Kind.ROBOT)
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
	var w := m.get_node_or_null("WeaponSystem") as WeaponSystem
	if w != null:
		w.fired.connect(func(heavy: bool) -> void: _recoil = 1.0 if heavy else maxf(_recoil, 0.22))
	m.loadout.blocked.connect(func(_p: bool) -> void: _noise = maxf(_noise, 0.35))

func _exit_tree() -> void:
	CombatFX.inside = false

func active() -> bool:
	return Settings.first_person and mecha.alive and not rig.remote_control

## Cabina que corresponde a la forma actual.
func kind_now() -> Kind:
	if mecha.is_heli_form():
		return Kind.HELI
	if mecha.mode != MechaController.Mode.JET or mecha.chassis == null:
		return Kind.ROBOT
	match mecha.chassis.vehicle:
		ChassisData.Vehicle.BIKE:
			return Kind.BIKE
		ChassisData.Vehicle.APC, ChassisData.Vehicle.LAND_SHIP:
			return Kind.TANK
		ChassisData.Vehicle.JEEP:
			return Kind.JEEP
	return Kind.JET

func _set_kind(k: Kind) -> void:
	kind = k
	_mesh.mesh = CockpitMesh.frame(k)
	for p: Dictionary in _parts:
		(p.node as Node3D).queue_free()
	_parts.clear()
	for d: Dictionary in CockpitMesh.parts(k):
		var mi := MeshInstance3D.new()
		mi.mesh = d.mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 100.0
		mi.material_override = _mat
		add_child(mi)
		_parts.append({"node": mi, "at": d.at, "z": d.z, "id": d.id})
	view_roll = 0.0
	eye_shift = 0.0
	gforce = 0.0

## Conduciendo desde dentro, girar con el volante (A/D) gira también la vista: el vehículo va
## siempre delante. Con W y el mouse sigue mandando la mira. Devuelve cuánto sumar a la vista.
func steer_follow() -> float:
	var turned: float = angle_difference(_last_face, mecha.facing_yaw)
	_last_face = mecha.facing_yaw
	if not visible or not mecha.is_ground_vehicle() or absf(mecha.get_move_input().x) < 0.15:
		return 0.0
	return clampf(turned, -0.2, 0.2)

func toggle() -> void:
	Settings.first_person = not Settings.first_person
	Settings.save_settings()
	mecha.play_sfx(&"SFX_Servo", 0.02, -2.0, 1.4)

## E18 · Tiro propio (MechaController): el tablero se ilumina del lado del arma y salta.
func on_shot(at: Vector3, heavy: bool, color: Color, shell: bool) -> void:
	if not visible:
		return
	var l: Vector3 = rig.camera.global_transform.affine_inverse() * at
	var side: float = 1.0 if l.x >= 0.0 else -1.0
	_flash_at = Vector2(l.x, l.y) / maxf(-l.z, 0.6)
	_flash_at = _flash_at.clamp(Vector2(-1.5, -0.9), Vector2(1.5, 0.9))
	flash = 1.0 if heavy else maxf(flash, 0.55)
	if heavy:
		_flare = 1.0
	_mat.set_shader_parameter(&"flash_at", _flash_at)
	_mat.set_shader_parameter(&"flash_col", color.lerp(Color(1.0, 0.72, 0.36), 0.6))
	var bob: float = Settings.cockpit_bob
	_sway_v += (Vector3(-side * 0.34, -0.72, 0.0) if heavy else Vector3(randf_range(-0.06, 0.06), -0.09, 0.0)) * bob
	if shell:
		_eject(side, heavy)

## Pisada: el tablero cae con el peso y se ladea hacia el pie que apoya.
func on_step(left: bool, mass: float) -> void:
	if visible:
		_sway_v += Vector3(0.13 if left else -0.13, -0.40, 0.0) * sqrt(mass) * Settings.cockpit_bob

## Casquillo que cruza frente al vidrio. Son pocos y del mismo material que la cabina.
func _eject(side: float, heavy: bool) -> void:
	var cap: int = 4 if Settings.is_phone() else 9
	if _shells.size() < cap:
		var mi := MeshInstance3D.new()
		mi.mesh = CockpitMesh.shell()
		mi.material_override = _mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 10.0
		add_child(mi)
		_shells.append({"n": mi, "t": 9.0})
	_shell_i = (_shell_i + 1) % _shells.size()
	var s: Dictionary = _shells[_shell_i]
	s.t = 0.0
	s.p = Vector3(side * randf_range(0.95, 1.25), randf_range(-0.55, -0.35), randf_range(-2.3, -1.7))
	s.v = Vector3(-side * randf_range(0.4, 2.6), randf_range(2.2, 3.6), randf_range(0.0, 0.5)) * (0.8 if heavy else 1.0)
	s.r = randf() * TAU
	s.w = randf_range(9.0, 20.0) * side
	s.f = randf() * TAU
	s.k = 0.30 if heavy else 0.13
	shells_made += 1

func _update_shells(dt: float) -> void:
	for s: Dictionary in _shells:
		var n := s.n as Node3D
		n.visible = float(s.t) < 0.9
		if not n.visible:
			continue
		s.t += dt
		s.v.y -= 9.5 * dt
		s.p += s.v * dt
		s.r += s.w * dt
		s.f += dt * 13.0
		# Se acorta al girar de frente: parece un cilindro que da vueltas.
		n.transform = Transform3D(Basis(Vector3.BACK, s.r).scaled_local(Vector3(0.45 + 0.55 * absf(cos(s.f)), 1.0, 1.0) * float(s.k)), s.p)

func _on_damaged(amount: float, _src: Vector3) -> void:
	_noise = clampf(_noise + amount / maxf(mecha.max_health, 1.0) * 7.0, 0.3, 1.0)
	_sway_v += Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 0.4), 0.0) * 0.7

## Punto de vista en el mundo: el ojo va fijo al cuerpo y toma parte del vaivén de la cabeza.
func eye_position(origin: Vector3) -> Vector3:
	var h: float = mecha.chassis.height if mecha.chassis != null else 8.0
	var fwd := Vector3(-sin(rig.yaw), 0.0, -cos(rig.yaw))
	var side := Vector3(cos(rig.yaw), 0.0, -sin(rig.yaw)) * eye_shift
	match kind_now():
		Kind.JET, Kind.HELI:
			return origin + Vector3.UP * 4.4 + fwd * 1.2 + side
		Kind.BIKE:   # agachado sobre el depósito: el suelo pasa muy cerca
			return origin + Vector3.UP * 2.7 + fwd * 0.4 + side
		Kind.JEEP:
			return origin + Vector3.UP * 3.3 + fwd * 0.6 + side
		Kind.TANK:
			return origin + Vector3.UP * clampf(h * 0.52, 3.8, 5.4) + fwd * 1.6
	var eye: Vector3 = origin + Vector3.UP * h * 0.80 + fwd * h * 0.15
	if mecha.chassis != null and mecha.chassis.heavy_artillery:
		eye -= Vector3(cos(rig.yaw), 0.0, -sin(rig.yaw)) * h * 0.09   # el obús del hombro derecho no tapa la mira
	var neck: Node3D = mecha.get_pivot(&"Neck")
	if neck != null and not mecha.is_gerwalk():
		var dy: float = neck.global_position.y - (mecha.global_position.y + h * 0.80)
		eye.y += clampf(dy, -h * 0.14, h * 0.05) * lerpf(0.25, 1.0, Settings.cockpit_bob)
	return eye

func _process(delta: float) -> void:
	var on: bool = active() and rig.fp_blend() > 0.75
	# E18: al cruzar el casco el robot no se dibuja en esta cámara; así no se ve por dentro.
	var veil: bool = not on and rig.fp_blend() > 0.42
	if on != _was_on or veil != _veiled:
		if on and not _was_on:
			_boot = 1.0
			mecha.play_sfx(&"SFX_Charge", 0.0, -11.0, 1.9)   # el visor se enciende
		_was_on = on
		_veiled = veil
		CombatFX.inside = on
		visible = on
		_refresh_own()
	if not on:
		_glass.visible = false
		view_roll = 0.0
		eye_shift = 0.0
		return
	var dt: float = minf(delta / maxf(Engine.time_scale, 0.001), 0.05)
	_t += dt
	if kind != kind_now():
		_set_kind(kind_now())
		_boot = 1.0   # la pantalla se reenciende al cambiar de forma
	_boot = maxf(_boot - dt * 2.4, 0.0)
	_noise = maxf(_noise - dt * 1.9, 0.0)
	_mat.set_shader_parameter(&"flash", flash)
	flash = 0.0 if flash < 0.02 else flash * exp(-17.0 * dt)
	_flare = 0.0 if _flare < 0.03 else _flare * exp(-15.0 * dt)
	_update_shells(dt)
	_frame_to_view()
	_update_sway(dt)
	_update_feel(dt)
	var hp: float = clampf(mecha.health / maxf(mecha.max_health, 1.0), 0.0, 1.0)
	var alert: float = 1.0 if hp < ALARM_HP else 0.0
	_mat.set_shader_parameter(&"alert", alert)
	_mat.set_shader_parameter(&"power", 1.0 - _boot - _noise * 0.35)
	_mat.set_shader_parameter(&"hp", hp)
	_mat.set_shader_parameter(&"energy", clampf(mecha.energy / maxf(mecha.max_energy, 1.0), 0.0, 1.0))
	var crack: float = smoothstep(0.75, 0.10, hp)
	var rotor: float = 1.0 if kind == Kind.HELI else 0.0
	_glass.visible = _flare > 0.0 or gforce > 0.03 or rotor > 0.0 or crack > 0.01 or _noise > 0.01 or _boot > 0.0 or alert > 0.0
	if _glass.visible:
		_gmat.set_shader_parameter(&"crack", crack)
		_gmat.set_shader_parameter(&"flare", _flare)
		_gmat.set_shader_parameter(&"flare_at", Vector2(_flash_at.x, -_flash_at.y) / (2.0 * tan(deg_to_rad(rig.camera.fov) * 0.5)))
		_gmat.set_shader_parameter(&"noise", _noise)
		_gmat.set_shader_parameter(&"boot", _boot)
		_gmat.set_shader_parameter(&"gforce", gforce)
		_gmat.set_shader_parameter(&"rotor", rotor * minf(Settings.cockpit_bob * 2.0, 1.0))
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

## Lo que distingue a cada forma: inclinación, fuerza G, vibración, controles e instrumentos.
func _update_feel(dt: float) -> void:
	var bob: float = Settings.cockpit_bob
	var speed: float = mecha.velocity.length()
	var top: float = mecha.flight_speed if mecha.is_flying_form() else (mecha.vehicle_speed if mecha.is_vehicle() else mecha.walk_speed)
	var ratio: float = clampf(speed / maxf(top, 1.0), 0.0, 1.6)
	var rate: float = clampf(angle_difference(_last_yaw, rig.yaw) / maxf(dt, 0.001), -4.0, 4.0)
	_last_yaw = rig.yaw
	_turn = lerpf(_turn, rate, 1.0 - exp(-7.0 * dt))
	_recoil = move_toward(_recoil, 0.0, dt * 3.2)
	var side_v: float = mecha.velocity.dot(rig.global_basis.x)
	var steer: float = mecha.vehicle_steer / deg_to_rad(36.0) if mecha.is_ground_vehicle() else clampf(_turn * 0.5 - side_v / 60.0, -1.0, 1.0)
	var roll: float = 0.0
	var shift: float = 0.0
	var g: float = 0.0
	match kind:
		Kind.BIKE:
			roll = clampf(_turn * speed * 0.011, -0.42, 0.42)
			shift = -roll * 1.6
		Kind.JET:
			roll = clampf(_turn * 0.34 * ratio - side_v * 0.006, -0.6, 0.6)
			g = clampf(absf(_turn) * speed / 95.0 + maxf(ratio - 1.0, 0.0) * 0.5, 0.0, 1.0)
		Kind.HELI:
			roll = clampf(-side_v * 0.007 + _turn * 0.06, -0.3, 0.3)
		Kind.JEEP:
			roll = clampf(-_turn * speed * 0.0028, -0.1, 0.1)   # el chasis se vuelca hacia fuera
		Kind.TANK:
			roll = sin(_t * 3.1) * 0.006 * ratio
	view_roll = lerpf(view_roll, roll * bob, 1.0 - exp(-6.0 * dt))
	eye_shift = lerpf(eye_shift, shift * bob, 1.0 - exp(-6.0 * dt))
	gforce = lerpf(gforce, g, 1.0 - exp(-(2.5 if g > gforce else 5.0) * dt))
	# Vibración propia del motor: la siente el tablero, no la mira.
	var amp: float = 0.0
	var hz: float = 0.0
	match kind:
		Kind.BIKE:
			amp = 0.0022 + 0.0030 * ratio; hz = 46.0
		Kind.JET:
			amp = 0.0010 + 0.0022 * mecha.afterburn(); hz = 60.0
		Kind.HELI:
			amp = 0.0055; hz = 34.0
		Kind.JEEP:
			amp = 0.0060 * ratio; hz = 21.0
		Kind.TANK:
			amp = 0.0050 * ratio + 0.0012; hz = 15.0
	_mesh.position += Vector3(sin(_t * hz * 0.7), sin(_t * hz), 0.0) * amp * bob
	_mat.set_shader_parameter(&"roll", view_roll if bob > 0.0 else roll)
	_mat.set_shader_parameter(&"climb", clampf(mecha.velocity.y / 40.0, -1.0, 1.0))
	_mat.set_shader_parameter(&"spd", clampf(ratio / 1.5, 0.0, 1.0))
	_mat.set_shader_parameter(&"rev", clampf(0.18 + mecha.thrust_level() * 0.55 + 0.27 * mecha.afterburn() + 0.02 * sin(_t * 31.0), 0.0, 1.0))
	var c: ChassisData = mecha.chassis
	if c != null:
		_mat.set_shader_parameter(&"paint", c.color_primary)
		_mat.set_shader_parameter(&"glow", c.color_glow)
	_place_parts(steer, ratio)

## Instrumentos en unidades cuadradas (no se deforman con la proporción de la pantalla).
func _place_parts(steer: float, ratio: float) -> void:
	var s: Vector2 = get_viewport().get_visible_rect().size
	var asp: float = s.x / maxf(s.y, 1.0)
	var t: float = tan(deg_to_rad(rig.camera.fov) * 0.5)
	for p: Dictionary in _parts:
		var n := p.node as Node3D
		var at: Vector2 = p.at
		var z: float = p.z
		var turn: float = 0.0
		var off := Vector3.ZERO
		match p.id as StringName:
			&"bar":
				turn = clampf(steer, -1.0, 1.0) * 0.30
			&"wheel":
				turn = clampf(steer, -1.0, 1.0) * 1.9
			&"stick":
				turn = clampf(steer, -1.0, 1.0) * 0.32
				off.y = -clampf(rig.pitch, -0.5, 0.5) * 0.10
			&"throttle":
				off.y = 0.13 * clampf(ratio, 0.0, 1.3) - 0.08
			&"barrel":
				off = Vector3(0.16, -0.20, 0.0) * _recoil * _recoil
		n.transform = Transform3D(Basis(Vector3.BACK, turn).scaled(Vector3.ONE * t * z),
			Vector3(at.x * asp * t * z, at.y * t * z, -z) + off * t * z + _mesh.position * z)

## El tablero cuelga de un muelle: se adelanta al frenar y se hunde al acelerar o caer.
func _update_sway(dt: float) -> void:
	var v: Vector3 = mecha.velocity
	var acc: Vector3 = (v - _last_v) / maxf(dt, 0.001)
	_last_v = v
	var l: Vector3 = (rig.camera.global_basis.inverse() * acc).limit_length(90.0)
	var goal := Vector3(-l.x * 0.00035, -l.y * 0.0004, 0.0) * Settings.cockpit_bob
	_sway_v += ((goal - _sway) * 120.0 - _sway_v * 13.0) * dt
	_sway = (_sway + _sway_v * dt).limit_length(0.075)
	_mesh.position = _sway
	_mesh.rotation.z = -_sway.x * 0.8

## Manda a la capa propia lo que taparía la vista en la forma actual.
func _refresh_own() -> void:
	for n: VisualInstance3D in _hidden:
		if is_instance_valid(n):
			n.layers = 1
	_hidden.clear()
	rig.camera.set_cull_mask_value(19, not (_was_on or _veiled))
	mecha.set_rigs_dissolved(_was_on or _veiled)
	if not (_was_on or _veiled) or mecha.visual == null:
		return
	var roots: Array[Node] = []
	if _veiled:
		roots.append(mecha.visual)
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
			_hide(n as VisualInstance3D)
	# E18: el pecho propio tampoco se dibuja (en los colosos tapaba el tablero). Brazos y torretas, sí.
	var chest: Node3D = mecha.get_pivot(&"Spine")
	if _was_on and chest != null and mecha.mode == MechaController.Mode.ROBOT:
		for n: Node in chest.find_children("*", "VisualInstance3D", true, false):
			if not _is_gun_side(n, chest):
				_hide(n as VisualInstance3D)

func _hide(n: VisualInstance3D) -> void:
	if n.layers != OWN_LAYER:
		n.layers = OWN_LAYER
		_hidden.append(n)

static func _is_gun_side(n: Node, top: Node) -> bool:
	while n != null and n != top:
		var s := String(n.name)
		if s.begins_with("Shoulder") or s.begins_with("Artillery"):
			return true
		n = n.get_parent()
	return false

