class_name Loadout
extends Node
## Equipo en las manos del robot. Dos juegos que se alternan con SWAP_ARMS (G):
##   GUNS  → un arma por brazo: clic izquierdo rifle, clic derecho cañón (lo de siempre).
##   BLADE → espada y escudo: clic izquierdo corta (mantener = pesado/cargado) y mantener el
##           derecho cubre el frente.
## Escudo (con peso):
##   · Para solo lo que viene de frente (BLOCK_ARC). El golpe empuja al robot y gasta el escudo.
##   · Subirlo justo antes del impacto (PERFECT_S) devuelve el disparo o aturde al que golpea.
##   · Lo absorbido se acumula; al bajarlo con carga suelta una onda frontal.
##   · Se agrieta y se rompe: hay que esperar a que se rearme.
## Solo actúa en robot (y guardián sin modelo propio); en vehículo manda el vehículo.

signal changed(blade: bool)
signal blocked(perfect: bool)
signal shield_broken

enum Set { GUNS, BLADE }

const BLOCK_ARC: float = 68.0            # grados a cada lado del frente
const PERFECT_S: float = 0.24            # ventana de bloqueo justo
const PERFECT_REST_S: float = 0.35       # abajo este tiempo antes de otra ventana (no se puede machacar)
const RAISE_S: float = 0.14              # tarda en subir: pesa
const SHIELD_FRACTION: float = 0.40      # integridad = fracción del blindaje máximo
const REGEN_DELAY: float = 3.0
const REGEN_PER_S: float = 0.10
const BROKEN_S: float = 7.0
const GUARD_SPEED: float = 0.62          # avance cubriéndose
const CHARGE_FULL: float = 220.0         # daño absorbido para la carga completa
const CHARGE_MIN: float = 0.3
const WAVE_RANGE: float = 18.0
const HOLD_S: float = 0.22               # clic mantenido = golpe pesado
const GUARD_STATES: Array[StringName] = [&"Idle", &"Walk", &"Airborne", &"FlightMode"]

var set_now: Set = Set.GUNS
var shield: float = 1.0                  # 0..1
var broken_t: float = 0.0
var charge: float = 0.0                  # 0..1
var raised: bool = false
## 0 = abajo … 1 = arriba (para la pose y el modelo).
var guard_k: float = 0.0
## Títere de red: el anfitrión manda.
var net_raised: bool = false
var perfect_count: int = 0
## Lo asigna el HUD: con el hangar o las cartas abiertas, la cruceta elige; no cambia de equipo ni de vista.
var input_blocked: Callable = Callable()
var _raise_t: float = 0.0
var _down_t: float = 1.0
var _since_hit: float = 99.0
var _hold: float = -1.0
var _heavy: bool = false
var _kick: float = 0.0
var _m: MechaController
var _root: Node3D
var _mat: ShaderMaterial
var _guns: Array[Node3D] = []
var _flash: float = 0.0

func setup(mecha: MechaController) -> void:
	_m = mecha
	name = "Loadout"
	process_physics_priority = -1   # traduce el clic antes de que el mecha lea la entrada

# =====================================================================
# Consultas
# =====================================================================
## Forma en la que se puede llevar la espada y el escudo.
func form_ok() -> bool:
	return _m.mode == MechaController.Mode.ROBOT or (_m.mode == MechaController.Mode.GUARDIAN and not _m.is_heli_form())

func menu_open() -> bool:
	return input_blocked.is_valid() and bool(input_blocked.call())

func blade_active() -> bool:
	return set_now == Set.BLADE and form_ok()

func is_broken() -> bool:
	return broken_t > 0.0

func shield_max() -> float:
	return maxf(_m.max_health * SHIELD_FRACTION, 1.0)

func covers(source: Vector3) -> bool:
	if not raised or guard_k < 0.5:
		return false
	var to: Vector3 = source - _m.global_position
	to.y = 0.0
	return to.length() < 0.5 or (-_m.global_basis.z).angle_to(to.normalized()) <= deg_to_rad(BLOCK_ARC)

func in_perfect_window() -> bool:
	return raised and _raise_t <= PERFECT_S and _down_ok

var _down_ok: bool = true

# =====================================================================
# Cambio de juego
# =====================================================================
func swap() -> void:
	set_loadout(Set.GUNS if set_now == Set.BLADE else Set.BLADE)

func set_loadout(s: Set) -> void:
	if s == set_now:
		return
	set_now = s
	_lower(false)
	_release_click()
	_sync_look()
	_m.play_sfx(&"SFX_TfUnlock" if s == Set.GUNS else &"SFX_TfLock", 0.04, -3.0, 1.15)
	if _root != null and s == Set.BLADE and _m.visual.is_visible_in_tree():
		FX.steam(_root.global_position, 0.6)
	changed.emit(s == Set.BLADE)

## Reaparición o chasis nuevo: escudo entero.
func refill() -> void:
	shield = 1.0
	broken_t = 0.0
	charge = 0.0
	_lower(false)
	_sync_look()

# =====================================================================
func _physics_process(delta: float) -> void:
	if _m == null:
		return
	_since_hit += delta
	_kick = move_toward(_kick, 0.0, delta * 5.0)
	_flash = maxf(_flash - delta * 5.0, 0.0)
	if _m.net_puppet:
		raised = net_raised
		_animate(delta)
		return
	if broken_t > 0.0:
		broken_t -= delta
		if broken_t <= 0.0:
			shield = 0.5
			_m.play_sfx(&"SFX_TfLock", 0.03, -4.0, 1.3)
			_sync_look()
	elif _since_hit > REGEN_DELAY and shield < 1.0:
		shield = minf(shield + REGEN_PER_S * delta, 1.0)
	if not _m.alive:
		_lower(false)
		_release_click()
		_animate(delta)
		return
	if _m.input.just_pressed(InputSetup.SWAP_ARMS) and form_ok() and not menu_open():
		swap()
	if blade_active():
		_read_click(delta)
		var want: bool = _m.input.pressed(InputSetup.FIRE_SECONDARY) and not is_broken() \
			and GUARD_STATES.has(_m.state_machine.current_name())
		if want and not raised:
			raised = true
			_down_ok = _down_t >= PERFECT_REST_S
			_raise_t = 0.0
			_m.play_sfx(&"SFX_TfServo", 0.05, -8.0, 1.5)
		elif raised and not want:
			_lower(true)
	else:
		_lower(false)
		_release_click()
	if raised:
		_raise_t += delta
		_down_t = 0.0
		_m.aim_hold_time = maxf(_m.aim_hold_time, 0.2)   # el cuerpo mira a donde apuntas
	else:
		_down_t += delta
		charge = maxf(charge - delta * 0.5, 0.0)
	_m.guard_speed = lerpf(1.0, GUARD_SPEED, guard_k)
	_animate(delta)

## Clic izquierdo con la espada: soltar pronto = ligero, mantener = pesado (se carga).
func _read_click(delta: float) -> void:
	if _m.input.pressed(InputSetup.FIRE_PRIMARY):
		if _hold < 0.0:
			_hold = 0.0
		_hold += delta
		if _hold >= HOLD_S and not _heavy:
			_heavy = true
			_m.virtual_heavy = true
			_m.buffer_input(InputSetup.HEAVY)
	elif _hold >= 0.0:
		if not _heavy:
			_m.buffer_input(InputSetup.MELEE)
		_release_click()

func _release_click() -> void:
	_hold = -1.0
	_heavy = false
	_m.virtual_heavy = false

func _lower(with_wave: bool) -> void:
	if not raised:
		return
	raised = false
	_down_t = 0.0
	if with_wave and charge >= CHARGE_MIN:
		_release_wave()
	charge = 0.0

# =====================================================================
# Bloqueo
# =====================================================================
## Recibe un golpe. Devuelve la fracción de daño que PASA (1 = sin bloquear).
func absorb(amount: float, hit_position: Vector3, knockback: Vector3, heavy: bool, source: Vector3) -> float:
	if _m.net_puppet or not covers(source):
		return 1.0
	_since_hit = 0.0
	var fwd: Vector3 = -_m.global_basis.z
	var at: Vector3 = _root.global_position if _root != null else hit_position
	if in_perfect_window():
		perfect_count += 1
		_flash = 1.0
		_m.energy = minf(_m.energy + 12.0, _m.max_energy)
		_m.add_burst(6.0)
		_stun_attacker(source)
		FX.hit_flash(at + fwd, 6.0, Color(0.6, 0.95, 1.0), 0.16)
		FX.shockwave(at + fwd, 4.0, Color(0.5, 0.9, 1.0))
		_m.play_sfx(&"SFX_SwordHit", 0.03, 0.0, 1.45)
		if not _m.is_ai:
			GameFeelManager.hit_stop(0.05)
			_m.camera_rig.fov_kick(-3.0)
		blocked.emit(true)
		return 0.0
	shield -= amount * (1.35 if heavy else 1.0) / shield_max()
	charge = minf(charge + amount / CHARGE_FULL, 1.0)
	_kick = minf(_kick + (1.0 if heavy else 0.55), 1.0)
	_flash = maxf(_flash, 0.6)
	# El impacto llega al robot: retrocede y se le doblan un poco los brazos.
	var push: Vector3 = Vector3(knockback.x, 0.0, knockback.z) * (0.55 if heavy else 0.35) / maxf(_m.mass, 0.1)
	_m.velocity += push.limit_length(16.0)
	_m.pose().flinch(_m.global_position - source, 0.7 if heavy else 0.32)
	FX.metal_sparks(at + fwd * 0.4, fwd, 0.9 if heavy else 0.45)
	_m.play_sfx(&"SFX_ImpactMetal", 0.08, 2.0 if heavy else -1.0, 0.72)
	if not _m.is_ai:
		_m.camera_rig.add_trauma(0.24 if heavy else 0.10)
		_m.camera_rig.impulse(Vector3(0.0, 0.0, 0.5 if heavy else 0.2))
	if shield <= 0.0:
		_break_shield(at)
		blocked.emit(false)
		return 0.35   # el golpe que lo rompe pasa en parte
	blocked.emit(false)
	return 0.0

## Bloqueo justo de un proyectil: vuelve hacia quien lo disparó.
func try_reflect(p: Projectile) -> bool:
	if _m.net_puppet or p.collision_mask != CollisionLayers.ENEMY_PROJECTILE_MASK \
			or not covers(p.shooter_position) or not in_perfect_window():
		return false
	var hit: float = p.damage
	var from: Vector3 = p.global_position - _m.global_basis.z * 1.5
	absorb(hit, from, Vector3.ZERO, false, p.shooter_position)
	var to: Vector3 = p.shooter_position + Vector3.UP * 3.0
	var foe: Node3D = _enemy_near(p.shooter_position, 14.0)
	if foe != null:
		to = foe.call(&"get_aim_point") if foe.has_method(&"get_aim_point") else foe.global_position
	Projectile.fire(_m, from, (to - from).normalized(), 190.0, {
		"damage": maxf(hit * 3.0, 90.0), "heavy": true, "knockback": 16.0, "splash_radius": 4.0,
		"mask": CollisionLayers.PLAYER_PROJECTILE_MASK, "color": Color(0.5, 0.95, 1.0), "size": 0.6, "length": 3.0,
		"lifetime": 2.0, "homing": foe, "turn_rate": 5.0})
	return true

func _enemy_near(pos: Vector3, radius: float) -> Node3D:
	var best: Node3D = null
	var bd: float = radius
	for e: Node3D in EnemyRegistry.all(get_tree()):
		if is_instance_valid(e) and e.global_position.distance_to(pos) < bd:
			bd = e.global_position.distance_to(pos)
			best = e
	return best

func _stun_attacker(source: Vector3) -> void:
	if source.distance_to(_m.global_position) > 16.0:
		return
	var z := _enemy_near(source, 5.0) as Zombie
	if z != null:
		z.parried(_m.global_position)

func _break_shield(at: Vector3) -> void:
	shield = 0.0
	broken_t = BROKEN_S
	raised = false
	_down_t = 0.0
	charge = 0.0
	FX.explosion(at, 2.5)
	FX.metal_sparks(at, -_m.global_basis.z, 1.8)
	_m.play_sfx(&"SFX_Explosion", 0.05, -5.0, 1.6)
	if not _m.is_ai:
		_m.camera_rig.add_trauma(0.45)
	_sync_look()
	shield_broken.emit()

## Suelta lo absorbido hacia delante.
func _release_wave() -> void:
	var fwd: Vector3 = -_m.global_basis.z
	var at: Vector3 = _m.global_position + Vector3.UP * 4.0 + fwd * 3.0
	var dmg: float = 60.0 + 240.0 * charge
	for e: Node3D in EnemyRegistry.near(get_tree(), _m.global_position, WAVE_RANGE).duplicate():
		if not is_instance_valid(e) or not e.has_method(&"take_damage"):
			continue
		var to: Vector3 = e.global_position - _m.global_position
		to.y = 0.0
		if to.length() > WAVE_RANGE or fwd.angle_to(to.normalized()) > deg_to_rad(55.0):
			continue
		e.call(&"take_damage", dmg, e.global_position + Vector3.UP * 3.0, to.normalized() * (18.0 + 16.0 * charge) + Vector3.UP * 4.0,
			true, _m.global_position, 1.6)
	FX.shockwave(at, 7.0 + 9.0 * charge, Color(0.5, 0.92, 1.0))
	FX.hit_flash(at, 7.0, Color(0.6, 0.95, 1.0), 0.2)
	_m.play_sfx(&"SFX_FireHeavy", 0.04, 0.0, 0.8)
	_m.camera_rig.add_trauma(0.2 + 0.2 * charge)

# =====================================================================
# Modelo del escudo
# =====================================================================
## Tras cambiar de chasis: el escudo va en el antebrazo libre (la espada usa el otro).
func bind() -> void:
	if is_instance_valid(_root):
		_root.queue_free()
	_root = null
	_guns.clear()
	if _m.visual == null or _m.robot_form == null:
		return
	for n: String in ["Rifle", "Cannon"]:
		var g := _m.robot_form.find_child(n, true, false) as Node3D
		if g != null:
			_guns.append(g)
	var k: float = (_m.chassis.height if _m.chassis != null else 8.0) / 8.0
	_root = Node3D.new()
	_root.name = "GuardShield"
	_m.robot_form.add_child(_root)
	var mi := MeshInstance3D.new()
	mi.mesh = _shield_mesh()
	mi.scale = Vector3.ONE * k * (1.15 if _m.mass > 1.4 else 1.0)
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://art/mecha/guard_shield.gdshader")
	if _m.chassis != null:
		_mat.set_shader_parameter(&"plate_color", _m.chassis.color_primary)
		_mat.set_shader_parameter(&"trim_color", _m.chassis.color_accent)
		_mat.set_shader_parameter(&"glow_color", _m.chassis.color_glow)
	mi.material_override = _mat
	_root.add_child(mi)
	refill()

## Brazo del escudo: 1 = derecho; con espada en la mano derecha (Firelord), el izquierdo.
func shield_arm() -> int:
	return 0 if _m.pose().sword_arm() == 1 else 1

func _sync_look() -> void:
	var on: bool = blade_active()
	if _root != null:
		_root.visible = on and not is_broken()
	for g: Node3D in _guns:
		if is_instance_valid(g):
			g.visible = not on
	var melee := _m.get_node_or_null("MeleeSystem") as MeleeSystem
	if melee != null:
		melee.keep_drawn = on

func _animate(delta: float) -> void:
	guard_k = move_toward(guard_k, 1.0 if raised else 0.0, delta / RAISE_S)
	if _root == null or not is_instance_valid(_root):
		return
	var on: bool = blade_active() and not is_broken()
	if _root.visible != on or (not _guns.is_empty() and is_instance_valid(_guns[0]) and _guns[0].visible == blade_active()):
		_sync_look()
	if not on:
		return
	var i: int = shield_arm()
	var elbow: Node3D = _m.get_pivot(&"Elbow_R" if i == 1 else &"Elbow_L")
	if elbow == null:
		return
	var side: float = 1.0 if i == 1 else -1.0
	var h: float = _m.chassis.height if _m.chassis != null else 8.0
	# En reposo cuelga por fuera del antebrazo; en guardia queda de frente, delante del pecho.
	var rest := elbow.global_transform.orthonormalized() * Transform3D(Basis(Vector3.UP, -side * PI * 0.5), Vector3(side * h * 0.085, -h * 0.10, 0.0))
	var body: Transform3D = _m.visual.global_transform.orthonormalized()
	var pitch: float = clampf(_m.camera_rig.pitch, -0.5, 0.6) if not _m.net_puppet else 0.0
	var front := body * Transform3D(Basis.from_euler(Vector3(pitch * 0.6 - 0.10, side * -0.10, side * 0.05)),
		Vector3(side * h * 0.055, h * 0.56 + pitch * h * 0.12, -h * 0.34 + _kick * h * 0.10))
	if _m.camera_rig.fp_blend() > 0.5:   # en cabina va más abajo y al lado: cubre sin tapar la mira
		front.origin += body.basis * Vector3(side * h * 0.09, -h * 0.05, -h * 0.03)
	_root.global_transform = rest.interpolate_with(front, smoothstep(0.0, 1.0, guard_k))
	_mat.set_shader_parameter(&"damage", 1.0 - shield)
	_mat.set_shader_parameter(&"charge", charge)
	_mat.set_shader_parameter(&"flash", _flash)

## Escudo de placas: contorno facetado con quilla central. UV = posición (−1..1), UV2.x = altura de placa.
static var _mesh_cache: ArrayMesh
static func _shield_mesh() -> ArrayMesh:
	if _mesh_cache != null:
		return _mesh_cache
	var outline: Array[Vector2] = [Vector2(0.0, 2.15), Vector2(0.95, 1.85), Vector2(1.32, 1.05), Vector2(1.22, -0.35),
		Vector2(0.78, -1.75), Vector2(0.0, -2.55), Vector2(-0.78, -1.75), Vector2(-1.22, -0.35), Vector2(-1.32, 1.05), Vector2(-0.95, 1.85)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Anillos de fuera a dentro: [escala, z]. El frente mira a −Z.
	var rings: Array = [[1.0, 0.10], [1.0, -0.06], [0.86, -0.20], [0.80, -0.14], [0.42, -0.34], [0.36, -0.44]]
	var pt := func(r: int, i: int) -> Vector3:
		var o: Vector2 = outline[i % outline.size()] * float(rings[r][0])
		var bow: float = absf(o.x) * 0.16   # curvado hacia atrás en los lados
		return Vector3(o.x, o.y, float(rings[r][1]) + bow)
	var quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tag: float) -> void:
		for v: Vector3 in [a, b, c, a, c, d]:
			st.set_smooth_group(-1)
			st.set_uv(Vector2(v.x / 1.32, v.y / 2.55))
			st.set_uv2(Vector2(tag, 0.0))
			st.add_vertex(v)
	var n: int = outline.size()
	for r: int in rings.size() - 1:
		for i: int in n:
			quad.call(pt.call(r, i), pt.call(r, i + 1), pt.call(r + 1, i + 1), pt.call(r + 1, i), float(r))
	var last: int = rings.size() - 1
	for cap: Array in [[last, false, 5.0, -0.46], [0, true, 6.0, 0.12]]:
		var mid := Vector3(0.0, 0.0, cap[3])
		for i: int in n:
			var a: Vector3 = pt.call(cap[0], i)
			var b: Vector3 = pt.call(cap[0], i + 1)
			for v: Vector3 in ([mid, b, a] if cap[1] else [mid, a, b]):
				st.set_smooth_group(-1)
				st.set_uv(Vector2(v.x / 1.32, v.y / 2.55))
				st.set_uv2(Vector2(cap[2], 0.0))
				st.add_vertex(v)
	st.generate_normals()
	_mesh_cache = st.commit()
	return _mesh_cache
