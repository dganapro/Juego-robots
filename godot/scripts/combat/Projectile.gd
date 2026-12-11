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
## Forma especial ("shuriken": estrella plana que gira) y giro (rad/s).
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

## Crea y lanza un proyectil. 'shooter' se excluye del barrido.
static func fire(shooter: CollisionObject3D, origin: Vector3, direction: Vector3, speed: float, params: Dictionary) -> Projectile:
	var p := Projectile.new()
	p.velocity = direction.normalized() * speed
	p.damage = params.get("damage", 10.0)
	p.heavy = params.get("heavy", false)
	p.knockback = params.get("knockback", 0.0)
	p.splash_radius = params.get("splash_radius", 0.0)
	p.collision_mask = params.get("mask", CollisionLayers.PLAYER_PROJECTILE_MASK)
	p.lifetime = params.get("lifetime", 2.0)
	p.color = params.get("color", Color(1.0, 0.8, 0.4))
	p.shooter_position = shooter.global_position
	p.gravity = params.get("gravity", 0.0)
	p.poise_multiplier = params.get("poise", 1.0)
	var h: Variant = params.get("homing", null)
	p.homing_target = h as Node3D if is_instance_valid(h) else null
	p.turn_rate = params.get("turn_rate", 0.0)
	p.shape = String(params.get("shape", ""))
	p.spin = float(params.get("spin", 0.0))
	if p.collision_mask == CollisionLayers.ENEMY_PROJECTILE_MASK:
		p.add_to_group(&"enemy_projectiles")
	p._exclude = [shooter.get_rid()]
	p._build_visual(float(params.get("size", 0.35)), float(params.get("length", 4.0)))
	FX._root().add_child(p)
	p.global_position = origin
	p.origin = origin
	p.look_at(origin + p.velocity, Vector3.UP if absf(direction.normalized().y) < 0.99 else Vector3.RIGHT)
	return p

func _build_visual(size: float, length: float) -> void:
	if shape == "shuriken":
		_build_shuriken(size)
		return
	var ckey: String = color.to_html()
	if not _mats.has(ckey):
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = color
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 6.0
		_mats[ckey] = mat
	var bolt: bool = length > size * 2.0
	var mkey: String = "%s_%.2f_%.2f" % [bolt, size, length]
	if not _meshes.has(mkey):
		if bolt:
			var box := BoxMesh.new()
			box.size = Vector3(size, size, length)
			_meshes[mkey] = box
		else:
			var sphere := SphereMesh.new()
			sphere.radius = size
			sphere.height = size * 2.0
			sphere.radial_segments = 8
			sphere.rings = 4
			_meshes[mkey] = sphere
	var mi := MeshInstance3D.new()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.mesh = _meshes[mkey]
	if bolt:
		mi.position = Vector3(0.0, 0.0, length * 0.5)  # la estela queda detrás de la punta
	mi.material_override = _mats[ckey]
	add_child(mi)
	# Solo los disparos pesados llevan luz, y nunca en calidad baja (web/móvil).
	if heavy and FX.lights_enabled:
		var light := OmniLight3D.new()
		light.light_color = color
		light.light_energy = 2.5
		light.omni_range = 9.0
		add_child(light)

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
	_spinner = Node3D.new()
	add_child(_spinner)
	var mi := MeshInstance3D.new()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.mesh = _meshes[mkey]
	mi.material_override = _mats[ckey]
	_spinner.add_child(mi)

func _physics_process(delta: float) -> void:
	if _spinner != null:
		_spinner.rotate_y(spin * delta)
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()
		return
	var steer: bool = false
	if gravity != 0.0:
		velocity.y -= gravity * delta
		steer = true
	if homing_target != null:
		if is_instance_valid(homing_target) and (not homing_target.has_method(&"is_targetable") or homing_target.call(&"is_targetable")):
			var aim: Vector3 = homing_target.call(&"get_aim_point") if homing_target.has_method(&"get_aim_point") else homing_target.global_position
			var speed: float = velocity.length()
			var want: Vector3 = (aim - global_position).normalized()
			var cur: Vector3 = velocity / maxf(speed, 0.01)
			var ang: float = cur.angle_to(want)
			if ang > 0.001:
				cur = cur.slerp(want, minf(1.0, turn_rate * delta / ang))
			speed = minf(speed + 120.0 * delta, 160.0)  # el misil acelera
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
		return
	_impact(hit.position, hit.normal, hit.collider)

func _impact(pos: Vector3, normal: Vector3, collider: Object) -> void:
	var push: Vector3 = velocity.normalized() * knockback
	if collider != null and collider.has_method(&"take_damage"):
		collider.call(&"take_damage", damage, pos, push, heavy, shooter_position, poise_multiplier)
	if splash_radius > 0.0:
		_apply_splash(pos, collider)
	FX.impact(pos, normal, color, heavy)
	queue_free()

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
