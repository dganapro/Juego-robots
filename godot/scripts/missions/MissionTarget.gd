class_name MissionTarget
extends AnimatableBody3D
## Blanco de misión que no es un zombi. Misma interfaz que los enemigos (grupo "enemies",
## take_damage, get_aim_point, is_targetable): se fija, se corta y se le dispara igual.
##   TRUCK   transporte robado: da vueltas por la ronda más rápido que un robot a pie
##   RELAY   repetidor aéreo: flota alto sobre un sector; si tardas, pierde altura
##   BEACON  baliza del enjambre: su cúpula para el 90 % de lo que venga de fuera

signal destroyed(t: MissionTarget)
signal shielded_hit

enum Type { TRUCK, BEACON, RELAY }

## Altura del repetidor. A los RELAY_S baja hasta RELAY_LOW: ningún chasis se queda sin alcanzarlo.
const RELAY_HIGH: float = 78.0
const RELAY_LOW: float = 30.0
const RELAY_S: float = 45.0

const DOME: float = 27.0
const SHIELD: float = 0.1
## A los DOME_S la cúpula se agota: quien no logre subir puede romperla de lejos.
const DOME_S: float = 75.0
## Ronda que rodea el centro: libre de obstáculos (lo vigila la prueba "misiones").
const RING: float = 130.0
const TRUCK_SPEED: float = 25.0
## Pasado este tiempo se le revienta una rueda: nadie se queda sin poder alcanzarlo.
const TIRE_S: float = 70.0

var type: Type = Type.BEACON
var label: String = ""
var max_health: float = 700.0
var health: float = 700.0
var active: bool = true
var _t: float = 0.0
var _s: float = 0.0            # metros recorridos en la ronda
var _dir: float = 1.0
var _hint_t: float = 0.0
var _dome_mat: StandardMaterial3D
var _spin: Node3D

static func make(p_type: Type, hp: float) -> MissionTarget:
	var t := MissionTarget.new()
	t.type = p_type
	t.max_health = hp
	t.health = hp
	return t

func _ready() -> void:
	sync_to_physics = false
	collision_layer = CollisionLayers.ENEMIES
	collision_mask = 0
	add_to_group(&"enemies")
	add_to_group(&"mission_targets")
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	if type == Type.TRUCK:
		label = "TRANSPORTE"
		box.size = Vector3(5.0, 6.0, 15.0)
		_build_truck()
	elif type == Type.RELAY:
		label = "REPETIDOR"
		box.size = Vector3(15.0, 10.0, 15.0)
		_build_relay()
	else:
		label = "BALIZA"
		box.size = Vector3(4.0, 9.0, 4.0)
		_build_beacon()
	cs.shape = box
	cs.position = Vector3(0.0, box.size.y * 0.5, 0.0)
	add_child(cs)

# --- ronda: cuadrado de esquinas redondeadas ---
const CORNER: float = 26.0
static func ring_length() -> float:
	return 8.0 * (RING - CORNER) + TAU * CORNER

## Punto y rumbo (radianes, para rotation.y) a s metros de la ronda.
static func ring_at(s: float) -> Array:
	var side: float = 2.0 * (RING - CORNER)
	var arc: float = PI * 0.5 * CORNER
	s = fposmod(s, ring_length())
	var k: int = int(s / (side + arc))
	var r: float = s - k * (side + arc)
	var b := Basis(Vector3.UP, -PI * 0.5 * k)
	var p: Vector3
	var yaw: float
	if r <= side:
		p = Vector3(r - side * 0.5, 0.0, -RING)
		yaw = -PI * 0.5
	else:
		var a: float = (r - side) / CORNER
		p = Vector3(side * 0.5 + sin(a) * CORNER, 0.0, -RING + CORNER - cos(a) * CORNER)
		yaw = -PI * 0.5 - a
	return [b * p, yaw - PI * 0.5 * k]

## Empieza por delante del jugador, a la distancia pedida.
func start_ring(from: Vector3, ahead: float) -> void:
	var best: float = INF
	for i: int in 80:
		var s: float = ring_length() * i / 80.0
		var d: float = absf((ring_at(s)[0] as Vector3).distance_to(from) - ahead)
		if d < best:
			best = d
			_s = s
	# Huye: sentido que lo aleja.
	var a: Vector3 = ring_at(_s + 20.0)[0]
	var b: Vector3 = ring_at(_s - 20.0)[0]
	_dir = 1.0 if a.distance_to(from) >= b.distance_to(from) else -1.0
	_place()

func _place() -> void:
	var at: Array = ring_at(_s)
	global_position = at[0]
	rotation.y = float(at[1]) + (0.0 if _dir > 0.0 else PI)

func speed() -> float:
	if _t > TIRE_S:
		return 11.0
	return TRUCK_SPEED * lerpf(0.72, 1.0, health / max_health)

func _physics_process(delta: float) -> void:
	if not active:
		return
	_t += delta
	_hint_t = maxf(_hint_t - delta, 0.0)
	if type == Type.TRUCK:
		_s += speed() * _dir * delta
		_place()
		if Engine.get_physics_frames() % 9 == 0:
			FX.dust(global_position + global_basis.z * 8.0, 0.9)
			if health < max_health * 0.5:
				FX.damage_smoke(get_aim_point())
	elif type == Type.RELAY:
		_spin.rotation.y += delta * 0.9
		position.y = relay_altitude(_t) + sin(_t * 0.8) * 1.5
		if health < max_health * 0.5 and Engine.get_physics_frames() % 9 == 0:
			FX.damage_smoke(get_aim_point())
	else:
		_spin.rotation.y += delta * 1.6
		if not has_dome():
			_dome_mat.albedo_color.a = 0.0
			return
		_dome_mat.albedo_color.a = 0.10 + 0.03 * sin(_t * 3.0) + 0.25 * minf(_hint_t, 0.4)

static func relay_altitude(t: float) -> float:
	return lerpf(RELAY_HIGH, RELAY_LOW, smoothstep(RELAY_S, RELAY_S + 12.0, t))

func get_aim_point() -> Vector3:
	return global_position + Vector3.UP * (3.2 if type == Type.TRUCK else 5.0)

## El repetidor ya perdió altura (o la está perdiendo).
func falling() -> bool:
	return type == Type.RELAY and _t > RELAY_S

func has_dome() -> bool:
	return _t < DOME_S

func is_targetable() -> bool:
	return active

func ratio() -> float:
	return clampf(health / max_health, 0.0, 1.0)

func take_damage(amount: float, hit: Vector3, _push: Vector3 = Vector3.ZERO, heavy: bool = false,
		from: Vector3 = Vector3.ZERO, _poise: float = 1.0) -> void:
	if not active or amount <= 0.0:
		return
	if type == Type.BEACON and has_dome() and from != Vector3.ZERO and from.distance_to(get_aim_point()) > DOME:
		amount *= SHIELD
		_hint_t = 1.0
		shielded_hit.emit()
	health -= amount
	GameFeelManager.report_hit(hit, amount, heavy, false, from, health <= 0.0)
	if health <= 0.0:
		_die()

func _die() -> void:
	active = false
	remove_from_group(&"enemies")
	collision_layer = 0
	FX.explosion(get_aim_point(), 11.0)
	FX.shockwave(global_position + Vector3.UP, 20.0, Color(1.0, 0.6, 0.25))
	if type != Type.RELAY:   # en el aire no queda foco
		BurningWreck.fire(global_position + Vector3.UP * 0.5, 3.0, 14.0)
	GameFeelManager.add_trauma(0.6, global_position, true)
	var drop := Vector3(global_position.x, 1.0, global_position.z) if type == Type.RELAY else global_position
	for i: int in 4:
		PartPickup.spawn(drop, PartPickup.Kind.CORE)
	PartPickup.spawn(drop, PartPickup.Kind.PART, BuildManager.random_part(0.9))
	destroyed.emit(self)
	# Se libera con calma: armas, cámara y aliados sueltan primero el blanco (is_targetable() ya es false).
	visible = false
	get_tree().create_timer(2.0, false).timeout.connect(queue_free)

# --- modelos: mismos materiales de la arena ---
static func _mat(n: String) -> Material:
	return load("res://art/env/m_%s.tres" % n)

func _mesh(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO, e: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = e
	parent.add_child(mi)
	return mi

func _build_truck() -> void:
	var steel := _mat("steel")
	_mesh(self, HullMesh.shaped(Vector3(4.4, 3.6, 9.6), {"top": Vector2(0.86, 0.95)}), _mat("container_orange"), Vector3(0.0, 3.4, 2.2))
	_mesh(self, HullMesh.shaped(Vector3(4.2, 3.2, 3.8), {"top": Vector2(0.82, 0.62), "shift": Vector2(0.0, 0.5), "front": 0.8}), steel, Vector3(0.0, 2.9, -5.2))
	_mesh(self, BevelMesh.box(Vector3(4.6, 0.9, 14.6), 0.15), _mat("steel_hazard"), Vector3(0.0, 1.35, 0.0))
	_mesh(self, HullMesh.shaped(Vector3(5.0, 1.8, 1.4), {"front": 0.4}), _mat("steel_hazard"), Vector3(0.0, 1.5, -7.6))
	# Núcleo robado a la vista y carne que lo envuelve
	_mesh(self, HullMesh.lathe(PackedVector2Array([Vector2(1.1, 0.0), Vector2(1.5, 0.6), Vector2(1.5, 2.2), Vector2(1.1, 2.8)]), 12), _mat("reactor_glow"), Vector3(0.0, 4.6, 2.4))
	var wheel := CylinderMesh.new()
	wheel.top_radius = 1.15
	wheel.bottom_radius = 1.15
	wheel.height = 0.9
	wheel.radial_segments = 14
	wheel.rings = 1
	for z: float in [-5.0, 1.0, 4.0, 6.4]:
		for s: float in [-1.0, 1.0]:
			_mesh(self, wheel, _mat("crater"), Vector3(s * 2.2, 1.15, z), Vector3(0.0, 0.0, PI * 0.5))

func _build_relay() -> void:
	# Plato blindado con núcleo colgante; el anillo de aspas gira. Oscuro y rojo: se lee contra el cielo.
	_mesh(self, HullMesh.lathe(PackedVector2Array([Vector2(0.8, 3.6), Vector2(3.4, 4.2), Vector2(6.6, 5.6), Vector2(6.8, 6.4), Vector2(4.2, 7.6),
		Vector2(1.8, 8.4), Vector2(1.0, 9.6)]), 20), _mat("steel_relic"))
	_mesh(self, HullMesh.lathe(PackedVector2Array([Vector2(6.7, 5.7), Vector2(7.3, 5.8), Vector2(7.3, 6.2), Vector2(6.7, 6.3)]), 20), _mat("steel_hazard"))
	_mesh(self, HullMesh.blob(Vector3(3.6, 4.4, 3.6), 91, 0.14), _red_glow(), Vector3(0.0, 2.2, 0.0))
	_mesh(self, _antenna(), _mat("steel"), Vector3(0.0, 13.0, 0.0))
	_spin = Node3D.new()
	_spin.position = Vector3(0.0, 6.0, 0.0)
	add_child(_spin)
	for k: int in 4:
		var a: float = TAU * k / 4.0
		_mesh(_spin, HullMesh.shaped(Vector3(5.4, 0.5, 2.0), {"top": Vector2(0.8, 0.6)}), _mat("steel"), Vector3(cos(a), 0.0, sin(a)) * 9.0, Vector3(0.35, -a, 0.0))

static func _antenna() -> Mesh:
	var c := CylinderMesh.new()
	c.bottom_radius = 0.35
	c.top_radius = 0.1
	c.height = 8.0
	c.radial_segments = 6
	c.rings = 1
	return c

static func _red_glow() -> StandardMaterial3D:
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.3, 0.02, 0.02)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.25, 0.12)
	glow.emission_energy_multiplier = 3.4
	return glow

func _build_beacon() -> void:
	_mesh(self, HullMesh.lathe(PackedVector2Array([Vector2(2.6, 0.0), Vector2(2.4, 0.8), Vector2(1.0, 1.6), Vector2(0.8, 3.0)]), 10), _mat("steel_hazard"))
	_mesh(self, HullMesh.blob(Vector3(3.2, 4.2, 3.2), 77, 0.16), _red_glow(), Vector3(0.0, 5.0, 0.0))
	_spin = Node3D.new()
	_spin.position = Vector3(0.0, 5.0, 0.0)
	add_child(_spin)
	for k: int in 3:
		var a: float = TAU * k / 3.0
		_mesh(_spin, HullMesh.shaped(Vector3(0.7, 6.0, 1.4), {"top": Vector2(0.4, 0.4)}), _mat("steel"), Vector3(cos(a), 0.0, sin(a)) * 3.0, Vector3(0.0, -a, 0.35))
	_dome_mat = StandardMaterial3D.new()
	_dome_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dome_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dome_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_dome_mat.albedo_color = Color(1.0, 0.35, 0.2, 0.12)
	var dome := SphereMesh.new()
	dome.radius = DOME
	dome.height = DOME * 2.0
	dome.radial_segments = 32
	dome.rings = 14
	var d := _mesh(self, dome, _dome_mat, Vector3(0.0, 5.0, 0.0))
	d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
