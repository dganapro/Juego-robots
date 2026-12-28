class_name Projectile
extends Node3D
## Proyectil con barrido por raycast cada tick: a 300+ m/s un Area3D atravesaría
## objetos entre frames (tunneling). El barrido usa las mismas máscaras de
## CollisionLayers que tendría el Area3D:
##   jugador → CollisionLayers.PLAYER_PROJECTILE_MASK (escenario + enemigos)
##   enemigo → CollisionLayers.ENEMY_PROJECTILE_MASK (escenario + jugador)
## El objetivo recibe take_damage(daño, punto, empuje, pesado, origen).

var velocity: Vector3 = Vector3.ZERO
var damage: float = 10.0
var heavy: bool = false
var knockback: float = 0.0
var splash_radius: float = 0.0
var collision_mask: int = 0
var lifetime: float = 2.0
var color: Color = Color(1.0, 0.8, 0.4)
var shooter_position: Vector3 = Vector3.ZERO
## Gravedad (m/s²) para proyectiles en arco, como el ácido del escupidor.
var gravity: float = 0.0
var poise_multiplier: float = 1.0
## Misiles: blanco a perseguir y giro máximo (rad/s). null = recto.
var homing_target: Node3D = null
var turn_rate: float = 0.0
## Forma: "" trazadora · "beam" · "plasma" · "shell" · "missile" (ProjectileMesh) · "shuriken"
## (estrella plana que gira). spin = giro (rad/s).
var shape: String = ""
var spin: float = 0.0
## Punto de salida (lectura de pruebas y depuración).
var origin: Vector3 = Vector3.ZERO
var _spinner: Node3D
var _exclude: Array[RID] = []
var _query: PhysicsRayQueryParameters3D

# Mallas y materiales compartidos por tamaño/color (antes: nuevos por disparo).
static var _meshes: Dictionary = {}
static var _mats: Dictionary = {}

# --- Salto visual B: pool y tope por bando ---
# Antes cada disparo hacía Projectile.new() + MeshInstance3D.new() y queue_free():
# basura constante con miniguns/salvas. Ahora los nodos se reciclan y hay un tope
# estricto de proyectiles vivos por bando (al pasarlo se recicla el más viejo).
## Topes por perfil (Settings los ajusta): [jugador, enemigos].
static var max_live_player: int = 140
static var max_live_enemy: int = 90
const MAX_FREE: int = 96
static var _live_player: Array[Projectile] = []
static var _live_enemy: Array[Projectile] = []
static var _free: Array[Projectile] = []
## Contadores para pruebas y StressBench.
static var created_total: int = 0
static var recycled_total: int = 0
var _mi: MeshInstance3D
var _star: MeshInstance3D
var _light: OmniLight3D
# E12 · Misil: expulsión → encendido → vuelo en espiral que se cierra al llegar.
const EJECT_TIME: float = 0.13
const MISSILE_ACCEL: float = 150.0
const MISSILE_TOP: float = 165.0
## Apertura de la espiral (tangente del ángulo) y distancia a la que se cierra (m).
const SPIRAL: float = 0.34
const SPIRAL_CLOSE: float = 26.0
## Radio en el que un misil sin blanco busca otro enemigo.
const RETARGET_RADIUS: float = 60.0
## Metros entre nubes de la estela.
const TRAIL_STEP: float = 1.7
var _flame: MeshInstance3D
var _age: float = 0.0
var _phase: float = 0.0
var _trail_d: float = 0.0
var _active: bool = false
## Disparo de un aliado (SquadController): su impacto va con GameFeelManager.ally_ctx.
var from_ally: bool = false
var _owner: MechaController   # quien disparó (carga de la habilidad)
## Red (N1): en el anfitrión NetGame escucha cada disparo para repetirlo (solo visual)
## en los clientes. Callable(shooter, origin, direction, speed, params).
static var net_hook: Callable = Callable()

static func live_count(enemy: bool) -> int:
	return (_live_enemy if enemy else _live_player).size()

static func _take() -> Projectile:
	while not _free.is_empty():
		var p: Projectile = _free.pop_back()
		if is_instance_valid(p):
			recycled_total += 1
			return p
	created_total += 1
	return Projectile.new()

## Libera los nodos guardados fuera del árbol (al salir del juego).
static func flush_pool() -> void:
	for p: Projectile in _free:
		if is_instance_valid(p) and p.get_parent() == null:
			p.free()
	_free.clear()

## Libera los proyectiles vivos (cambio de escena o reinicio de pruebas).
static func clear_all() -> void:
	for list: Array[Projectile] in [_live_player, _live_enemy]:
		for p: Projectile in list.duplicate():
			if is_instance_valid(p):
				p._release()

## Crea y lanza un proyectil. 'shooter' se excluye del barrido.
static func fire(shooter: CollisionObject3D, origin: Vector3, direction: Vector3, speed: float, params: Dictionary) -> Projectile:
	var enemy: bool = int(params.get("mask", CollisionLayers.PLAYER_PROJECTILE_MASK)) == CollisionLayers.ENEMY_PROJECTILE_MASK
	var live: Array[Projectile] = _live_enemy if enemy else _live_player
	# Limpiar referencias muertas (escena cambiada) y respetar el tope del bando.
	while not live.is_empty() and not is_instance_valid(live[0]):
		live.pop_front()
	var cap: int = max_live_enemy if enemy else max_live_player
	var reuse: Projectile = null
	while live.size() >= cap:
		var oldest: Projectile = live[0]
		if is_instance_valid(oldest):
			oldest._release()
			reuse = oldest   # en el tope: el más viejo se reutiliza en el acto (0 nodos nuevos)
		else:
			live.pop_front()
	var p: Projectile = reuse if reuse != null else _take()
	if reuse != null:
		recycled_total += 1
	p._reset()
	p.velocity = direction.normalized() * speed
	p.damage = params.get("damage", 10.0)
	p.heavy = params.get("heavy", false)
	p.knockback = params.get("knockback", 0.0)
	p.splash_radius = params.get("splash_radius", 0.0)
	p.collision_mask = params.get("mask", CollisionLayers.PLAYER_PROJECTILE_MASK)
	p.lifetime = params.get("lifetime", 2.0)
	p.color = params.get("color", Color(1.0, 0.8, 0.4))
	p.shooter_position = shooter.global_position
	p._owner = shooter as MechaController
	p.from_ally = shooter.is_in_group(&"allies")
	p.gravity = params.get("gravity", 0.0)
	p.poise_multiplier = params.get("poise", 1.0)
	var h: Variant = params.get("homing", null)
	p.homing_target = h as Node3D if is_instance_valid(h) else null
	p.turn_rate = params.get("turn_rate", 0.0)
	p.shape = String(params.get("shape", ""))
	p.spin = float(params.get("spin", 0.0))
	if enemy:
		p.add_to_group(&"enemy_projectiles")
	p._exclude.clear()
	p._exclude.append(shooter.get_rid())
	if p._query != null:
		p._query.collision_mask = p.collision_mask
		p._query.exclude = p._exclude
	p._build_visual(float(params.get("size", 0.35)), float(params.get("length", 4.0)))
	var root: Node = FX._root()
	if p.get_parent() != root:
		if p.get_parent() != null:
			p.get_parent().remove_child(p)
		root.add_child(p)
	p._active = true
	p.visible = true
	p.set_physics_process(true)
	live.append(p)
	p.global_position = origin
	p.origin = origin
	p.look_at(origin + p.velocity, Vector3.UP if absf(direction.normalized().y) < 0.99 else Vector3.RIGHT)
	if net_hook.is_valid():
		net_hook.call(shooter, origin, direction, speed, params)
	return p

func _reset() -> void:
	velocity = Vector3.ZERO
	homing_target = null
	turn_rate = 0.0
	gravity = 0.0
	spin = 0.0
	shape = ""
	rotation = Vector3.ZERO
	_age = 0.0
	_trail_d = 0.0
	_phase = CombatFX.rng.randf() * TAU

## Fin de vida: vuelve al pool (fuera del árbol) en vez de liberarse.
func _release() -> void:
	if not _active:
		return
	_active = false
	_live_player.erase(self)
	_live_enemy.erase(self)
	if is_in_group(&"enemy_projectiles"):
		remove_from_group(&"enemy_projectiles")
	set_physics_process(false)
	visible = false
	homing_target = null
	if _light != null:
		_light.queue_free()
		_light = null
	shape = ""
	if _free.size() < MAX_FREE and get_parent() != null:
		_park.call_deferred()   # fuera del árbol al final del frame; recién ahí es reutilizable
	else:
		queue_free()

func _park() -> void:
	if _active or not is_instance_valid(self):
		return
	if get_parent() != null:
		get_parent().remove_child(self)
	if _free.size() < MAX_FREE:
		_free.append(self)
	else:
		queue_free()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_live_player.erase(self)
		_live_enemy.erase(self)
		_free.erase(self)

func _build_visual(size: float, length: float) -> void:
	if shape == "shuriken":
		_build_shuriken(size)
		return
	if _flame != null:
		_flame.visible = false   # el motor enciende tras la expulsión
	if ProjectileMesh.HANDLED.has(shape):
		_show_mesh(ProjectileMesh.body(shape, size, length), ProjectileMesh.metal() if shape == "missile" else ProjectileMesh.glow(color, 0.75 if shape != "shell" else 0.55))
		if shape == "missile":
			if _flame == null:
				_flame = MeshInstance3D.new()
				_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(_flame)
			_flame.mesh = ProjectileMesh.body("flame", size * 0.95, length * 1.25)
			_flame.material_override = ProjectileMesh.glow(Color(1.0, 0.55, 0.16), 0.7, 1.0)
			_flame.position = Vector3(0.0, 0.0, length * 0.97)
			_flame.visible = false
		return
	var bolt: bool = length > size * 2.0
	var ckey: String = "tracer" if bolt else color.to_html()
	if not _mats.has(ckey):
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		if bolt:
			# Trazador: el color viene en los vértices (núcleo blanco, cola que se apaga).
			mat.vertex_color_use_as_albedo = true
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		else:
			mat.albedo_color = color
			mat.emission_enabled = true
			mat.emission = color
			mat.emission_energy_multiplier = 6.0
		_mats[ckey] = mat
	var mkey: String = "%s_%.2f_%.2f_%s" % [bolt, size, length, color.to_html() if bolt else ""]
	if not _meshes.has(mkey):
		if bolt:
			_meshes[mkey] = _tracer(size, length * TRACER_STRETCH, color)
		else:
			var sphere := SphereMesh.new()
			sphere.radius = size
			sphere.height = size * 2.0
			sphere.radial_segments = 8
			sphere.rings = 4
			_meshes[mkey] = sphere
	if _star != null:
		_star.visible = false
	if _spinner != null:
		_spinner.visible = false
	if _mi == null:
		_mi = MeshInstance3D.new()
		_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_mi)
	_mi.visible = true
	_mi.mesh = _meshes[mkey]
	_mi.position = Vector3.ZERO   # la malla del trazador ya nace en la punta y crece hacia atrás
	_mi.material_override = _mats[ckey]
	# Solo los disparos pesados llevan luz, y solo en perfil Alto de escritorio
	# (FX.lights_enabled); comportamiento previo, ahora acotado por el tope de vivos.
	if heavy and FX.lights_enabled:
		_light = OmniLight3D.new()
		_light.light_color = color
		_light.light_energy = 2.5
		_light.omni_range = 9.0
		add_child(_light)

## Largo visible del trazador respecto del `length` del arma (la bala es la punta; el resto, su luz).
const TRACER_STRETCH: float = 1.7

## Dos husos concéntricos: núcleo casi blanco y halo del color del arma, afilados hacia la cola (+Z).
static func _tracer(size: float, length: float, c: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hot: Color = Color(1.0, 0.97, 0.9).lerp(c, 0.15) * 2.2
	for layer: Array in [[size * 0.62, 1.0, Color(c * 1.6, 0.55)], [size * 0.26, 0.55, Color(hot, 1.0)]]:
		var r: float = layer[0]
		var col: Color = layer[2]
		var rings: Array = [[0.0, 0.0, col], [0.06, r, col], [0.3, r * 0.8, Color(col, col.a * 0.7)], [float(layer[1]), 0.0, Color(col, 0.0)]]
		for i: int in rings.size() - 1:
			for k: int in 6:
				var q: Array = []
				for e: Array in [[i, k], [i + 1, k], [i + 1, k + 1], [i, k + 1]]:
					var a: float = TAU * float(e[1]) / 6.0
					var ring: Array = rings[e[0]]
					q.append([Vector3(cos(a) * ring[1], sin(a) * ring[1], ring[0] * length), ring[2]])
				for j: int in [0, 1, 2, 0, 2, 3]:
					st.set_color(q[j][1])
					st.add_vertex(q[j][0])
	return st.commit()

## Estrella de 4 puntas plana (malla compartida) con núcleo incandescente.
func _build_shuriken(size: float) -> void:
	var mkey: String = "shuriken_%.2f" % size
	if not _meshes.has(mkey):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var pts: Array[Vector3] = []
		for k: int in 8:
			var a: float = TAU * k / 8.0
			var r: float = size if k % 2 == 0 else size * 0.3
			pts.append(Vector3(cos(a) * r, 0.0, sin(a) * r))
		for k: int in 8:
			for y: float in [0.05, -0.05]:
				st.add_vertex(Vector3(0.0, y, 0.0))
				st.add_vertex(pts[k] + Vector3(0.0, y * 0.3, 0.0))
				st.add_vertex(pts[(k + 1) % 8] + Vector3(0.0, y * 0.3, 0.0))
		_meshes[mkey] = st.commit()
	var ckey: String = "shuriken_" + color.to_html()
	if not _mats.has(ckey):
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.albedo_color = color.lerp(Color(0.15, 0.12, 0.12), 0.35)
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 3.5
		_mats[ckey] = mat
	if _mi != null:
		_mi.visible = false
	if _spinner == null:
		_spinner = Node3D.new()
		add_child(_spinner)
		_star = MeshInstance3D.new()
		_star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_spinner.add_child(_star)
	_spinner.visible = true
	_spinner.rotation = Vector3.ZERO
	_star.visible = true
	_star.mesh = _meshes[mkey]
	_star.material_override = _mats[ckey]

func _physics_process(delta: float) -> void:
	if not _active:
		return
	if _spinner != null and _spinner.visible:
		_spinner.rotate_y(spin * delta)
	lifetime -= delta
	if lifetime <= 0.0:
		_release()
		return
	_age += delta
	var missile: bool = shape == "missile"
	var lit: bool = missile and _age >= EJECT_TIME
	if lit and _flame != null and not _flame.visible:
		_flame.visible = true
		CombatFX.ignition(global_position, velocity.normalized())
	var steer: bool = false
	if gravity != 0.0:
		velocity.y -= gravity * delta
		steer = true
	if missile and homing_target != null and not _target_alive():
		homing_target = _next_target()   # el blanco cayó: busca otro en vez de perderse
	if missile and not lit:
		pass   # expulsado por el gas del tubo: todavía no gira
	elif homing_target != null:
		if is_instance_valid(homing_target) and (not homing_target.has_method(&"is_targetable") or homing_target.call(&"is_targetable")):
			var aim: Vector3 = homing_target.call(&"get_aim_point") if homing_target.has_method(&"get_aim_point") else homing_target.global_position
			var speed: float = velocity.length()
			var want: Vector3 = (aim - global_position).normalized()
			if missile:
				want = _spiral(want, global_position.distance_to(aim))
			var cur: Vector3 = velocity / maxf(speed, 0.01)
			var ang: float = cur.angle_to(want)
			if ang > 0.001:
				cur = cur.slerp(want, minf(1.0, turn_rate * delta / ang))
			speed = minf(speed + (MISSILE_ACCEL if missile else 120.0) * delta, MISSILE_TOP if missile else 160.0)
			velocity = cur * speed
			steer = true
		else:
			homing_target = null
	if steer and velocity.length() > 0.1:
		look_at(global_position + velocity, Vector3.UP if absf(velocity.normalized().y) < 0.99 else Vector3.RIGHT)
	var from: Vector3 = global_position
	var to: Vector3 = from + velocity * delta
	if _query == null:
		_query = PhysicsRayQueryParameters3D.create(from, to, collision_mask, _exclude)
	else:
		_query.from = from
		_query.to = to
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(_query)
	if hit.is_empty():
		global_position = to
		if lit:
			_feed_trail(from, to)
		return
	_impact(hit.position, hit.normal, hit.collider)

func _show_mesh(mesh: Mesh, mat: Material) -> void:
	if _mi == null:
		_mi = MeshInstance3D.new()
		_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_mi)
	_mi.visible = true
	_mi.position = Vector3.ZERO
	_mi.mesh = mesh
	_mi.material_override = mat

func _target_alive() -> bool:
	return is_instance_valid(homing_target) and (not homing_target.has_method(&"is_targetable") or homing_target.call(&"is_targetable"))

func _next_target() -> Node3D:
	if collision_mask == CollisionLayers.ENEMY_PROJECTILE_MASK or damage <= 0.0:
		return null
	var best: Node3D = null
	var best_d: float = RETARGET_RADIUS
	for e: Node3D in EnemyRegistry.near(get_tree(), global_position + velocity * 0.15, RETARGET_RADIUS):
		if not is_instance_valid(e) or (e.has_method(&"is_targetable") and not e.call(&"is_targetable")):
			continue
		var d: float = e.global_position.distance_to(global_position)
		if d < best_d:
			best_d = d
			best = e
	return best

## Rumbo en espiral: cada misil gira en su propia fase y se endereza al acercarse.
func _spiral(want: Vector3, dist: float) -> Vector3:
	var k: float = SPIRAL * smoothstep(6.0, SPIRAL_CLOSE, dist)
	if k <= 0.0:
		return want
	var side: Vector3 = want.cross(Vector3.UP if absf(want.y) < 0.95 else Vector3.RIGHT).normalized()
	var a: float = _phase + _age * 9.0
	return (want + (side * cos(a) + side.cross(want) * sin(a)) * k).normalized()

## Nubes a distancia fija, no por cuadro: la estela se ve igual a 30 que a 144 FPS.
func _feed_trail(from: Vector3, to: Vector3) -> void:
	var step: float = TRAIL_STEP / clampf(FX.particle_scale * FX._crowd_scale(), 0.35, 1.0)
	var dir: Vector3 = to - from
	var len: float = dir.length()
	if len < 0.001:
		return
	dir /= len
	_trail_d += len
	while _trail_d >= step:
		_trail_d -= step
		CombatFX.trail(to - dir * (_trail_d - 2.0), dir, lerpf(0.5, 1.0, clampf(_age * 1.6, 0.0, 1.0)))   # junto al robot, fina: no tapa la vista

func _impact(pos: Vector3, normal: Vector3, collider: Object) -> void:
	var ctx: bool = GameFeelManager.ally_ctx
	GameFeelManager.ally_ctx = from_ally
	var push: Vector3 = velocity.normalized() * knockback
	if collider is MechaController and (collider as MechaController).loadout.try_reflect(self):
		GameFeelManager.ally_ctx = ctx
		_release()
		return
	var surface: FX.Surface = FX.surface_of(collider)   # antes del daño: el golpe puede arrancar la placa
	if collider != null and collider.has_method(&"take_damage"):
		collider.call(&"take_damage", damage, pos, push, heavy, shooter_position, poise_multiplier)
		if not from_ally and is_instance_valid(_owner) and (collider is Zombie or collider is BossPart):
			var ms := _owner.get_node_or_null("MeleeSystem") as MeleeSystem
			if ms != null:
				ms.note_attack("salvo" if shape == "missile" or shape == "shuriken" else ("cannon" if heavy else "shot"))
	if splash_radius > 0.0:
		_apply_splash(pos, collider)
	if shape == "missile" or (splash_radius > 0.0 and gravity == 0.0):
		CombatFX.blast(pos, normal, splash_radius * (0.75 if from_ally else 1.0))
		if surface == FX.Surface.CONCRETE:
			WarDebris.instance().mark(pos, normal if normal != Vector3.ZERO else Vector3.UP, 3.4)
	else:
		FX.impact_on(surface, pos, normal, color, heavy)
	GameFeelManager.ally_ctx = ctx
	_release()

## Daño en área con atenuación lineal (no repite el objetivo directo).
func _apply_splash(center: Vector3, direct: Object) -> void:
	var shape := SphereShape3D.new()
	shape.radius = splash_radius
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	params.transform = Transform3D(Basis.IDENTITY, center)
	params.collision_mask = collision_mask & ~CollisionLayers.SCENERY
	params.exclude = _exclude
	for result: Dictionary in get_world_3d().direct_space_state.intersect_shape(params, 16):
		var body: Object = result.collider
		if body == direct or body == null or not body.has_method(&"take_damage"):
			continue
		var body3d := body as Node3D
		var d: float = body3d.global_position.distance_to(center)
		var falloff: float = clampf(1.0 - d / (splash_radius + 3.0), 0.25, 1.0)
		var dir: Vector3 = (body3d.global_position - center).normalized()
		body.call(&"take_damage", damage * 0.5 * falloff, body3d.global_position + Vector3.UP * 3.0, dir * knockback * falloff, false, shooter_position)
