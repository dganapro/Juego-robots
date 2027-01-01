class_name FX
extends RefCounted
## Efectos visuales de "juice" creados por código (sin escenas extra):
## destello de boca, chispas, polvo, explosiones, estela de boost, rupturas…
## v3 — optimizado para portátil/web/móvil:
##   · POOL de emisores CPUParticles3D reutilizados en ronda (antes: un nodo,
##     una QuadMesh, un Gradient y una Curve NUEVOS por efecto).
##   · Mallas, rampas y curvas compartidas; materiales en caché por color.
##   · POOL de 4 luces de destello como máximo (antes: una OmniLight por efecto,
##     lo más caro en Forward+/Mobile). En web/móvil se desactivan (lights_enabled).
##   · Manchas y ondas expansivas también en pool.
##   · particle_scale reduce la cantidad de partículas en dispositivos modestos.
## Funciona igual en Forward+, Mobile y Compatibility.

## Ajustes de calidad (TouchControls / web los bajan al iniciar).
static var lights_enabled: bool = true
static var particle_scale: float = 1.0
## Emisores del pool que se usan (perfil de calidad). El pool sigue siendo MAX_EMITTERS:
## con un tope menor se reciclan los primeros y el resto queda quieto.
static var emitter_cap: int = MAX_EMITTERS

const MAX_EMITTERS: int = 48
const MAX_LIGHTS: int = 4
const MAX_STAINS: int = 24
const MAX_RINGS: int = 8
const MAX_BEAMS: int = 6
const MAX_FLASHES: int = 18

static var _mats: Dictionary = {}
static var _quads: Dictionary = {}
static var _ramp: Gradient
static var _curve: Curve
static var _emitters: Array[CPUParticles3D] = []
static var _emit_i: int = 0
static var _lights: Array[OmniLight3D] = []
static var _light_i: int = 0
static var _stains: Array[MeshInstance3D] = []
static var _stain_i: int = 0
static var _rings: Array[MeshInstance3D] = []
static var _ring_i: int = 0
static var _disc: CylinderMesh
static var _torus: TorusMesh
static var _beams: Array[MeshInstance3D] = []
static var _beam_i: int = 0
static var _beam_mesh: BoxMesh
static var _flashes: Array[MeshInstance3D] = []
static var _flash_i: int = 0
static var _flash_quad: QuadMesh

static func _root() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.current_scene if tree.current_scene != null else tree.root

# --- Cintas de estela (pool en FXRibbons) ---
## Alimenta la cinta (owner, slot) con un punto. flat = rastro tumbado en el suelo.
static func ribbon_feed(owner: Object, slot: int, pos: Vector3, width: float, color: Color, flat: bool = false) -> void:
	FXRibbons.instance().feed(owner, slot, pos, width, color, flat)

## Suelta las cintas del dueño (se desvanecen y vuelven al pool).
static func ribbon_release(owner: Object) -> void:
	var root: Node = _root()
	var n := root.get_node_or_null("FXRibbons") as FXRibbons
	if n != null:
		n.release(owner)

## Corta todas las cintas (reinicio de oleada).
static func ribbon_clear_all() -> void:
	var n := _root().get_node_or_null("FXRibbons") as FXRibbons
	if n != null:
		n.clear_all()

## Llamar al arrancar en web/móvil: sin luces de destello y menos partículas.
static func set_low_quality(low: bool) -> void:
	lights_enabled = not low
	particle_scale = 0.6 if low else 1.0

## E2: punto redondo de borde suave para todas las partículas (antes eran cuadrados).
static var _dot: GradientTexture2D
static func _soft_dot() -> GradientTexture2D:
	if _dot == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.85), Color(1, 1, 1, 0)])
		_dot = GradientTexture2D.new()
		_dot.gradient = g
		_dot.width = 32
		_dot.height = 32
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(0.5, 0.5)
		_dot.fill_to = Vector2(1.0, 0.5)
	return _dot

static func _glow(color: Color, energy: float = 4.0) -> Material:
	var key: String = "%s_%.1f" % [color.to_html(), energy]
	if _mats.has(key):
		return _mats[key]
	if ArtStyle.is_painted():  # estilo pintado: trama de puntos opaca
		_mats[key] = ArtStyle.particle_material(color, energy)
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.albedo_texture = _soft_dot()
	m.emission_enabled = energy > 0.0
	m.emission = color
	m.emission_energy_multiplier = energy
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_mats[key] = m
	return m

## Al cambiar de estilo visual, los materiales de partícula se vuelven a crear.
static func clear_material_cache() -> void:
	_mats.clear()
	_quads.clear()

static func _quad(color: Color, size: float, energy: float) -> QuadMesh:
	var key: String = "%s_%.2f_%.1f" % [color.to_html(), size, energy]
	if _quads.has(key):
		return _quads[key]
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = _glow(color, energy)
	_quads[key] = q
	return q

static func _shared_curves() -> void:
	if _ramp != null:
		return
	_ramp = Gradient.new()
	_ramp.set_color(0, Color(1, 1, 1, 1))
	_ramp.set_color(1, Color(1, 1, 1, 0))
	_curve = Curve.new()
	_curve.add_point(Vector2(0.0, 1.0))
	_curve.add_point(Vector2(1.0, 0.2))

static func _next_emitter() -> CPUParticles3D:
	_shared_curves()
	var root: Node = _root()
	# Limpia emisores liberados con la escena anterior.
	if not _emitters.is_empty() and not is_instance_valid(_emitters[0]):
		# Sin lambda tipada: un nodo ya liberado no se puede pasar como argumento y el pool quedaba muerto.
		for i: int in range(_emitters.size() - 1, -1, -1):
			if not is_instance_valid(_emitters[i]):
				_emitters.remove_at(i)
		_emit_i = 0
	var p: CPUParticles3D
	var cap: int = clampi(emitter_cap, 1, MAX_EMITTERS)
	if _emitters.size() < cap:
		p = CPUParticles3D.new()
		p.one_shot = true
		p.explosiveness = 1.0
		p.color_ramp = _ramp
		p.scale_amount_curve = _curve
		p.local_coords = false
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Un emisor reciclado salta de un lugar a otro: interpolado, las partículas nacían a medio camino.
		p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		root.add_child(p)
		_emitters.append(p)
	else:
		_emit_i = (_emit_i + 1) % mini(_emitters.size(), cap)
		p = _emitters[_emit_i]
		if p.get_parent() != root:
			p.reparent(root, false)
	# Restablecer lo que cada efecto puede cambiar.
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINT
	p.damping_min = 0.0
	p.damping_max = 0.0
	p.spread = 45.0
	p.rotation = Vector3.ZERO
	p.gravity = Vector3(0.0, -9.8, 0.0)
	return p

## Color redondeado: los materiales se guardan por color y un degradé crearía cientos.
static func _step(c: Color) -> Color:
	return Color(snappedf(c.r, 0.05), snappedf(c.g, 0.05), snappedf(c.b, 0.05), c.a)

## Menos partículas cuanto más grande es la horda: muchos impactos a la vez no
## saturan la pantalla ni la CPU (la lista ya está en caché en EnemyRegistry).
static func _crowd_scale() -> float:
	var n: int = EnemyRegistry._list.size()
	return 1.0 if n < 20 else (0.7 if n < 32 else 0.5)

static func _particles(pos: Vector3, amount: int, lifetime: float, color: Color, size: float, energy: float = 4.0) -> Variant:
	if SparkFX.on():
		return SparkFX.instance().burst(pos, maxi(int(amount * particle_scale * _crowd_scale()), 2), lifetime, color, size, energy)
	var p: CPUParticles3D = _next_emitter()
	p.emitting = false
	p.amount = maxi(int(amount * particle_scale * _crowd_scale()), 2)
	p.lifetime = lifetime
	p.mesh = _quad(color, size, energy)
	p.global_position = pos
	# Diferido: al encender, Godot crea las partículas en el acto. Si arranca aquí, todas nacen
	# antes de que el efecto fije velocidad, dispersión y forma, y quedan apiladas en un punto.
	p.restart.call_deferred()
	return p

static func _flash_light(pos: Vector3, color: Color, energy: float, radius: float, duration: float) -> void:
	if not lights_enabled:
		return
	var root: Node = _root()
	if not _lights.is_empty() and not is_instance_valid(_lights[0]):
		_lights.clear()
		_light_i = 0
	var l: OmniLight3D
	if _lights.size() < MAX_LIGHTS:
		l = OmniLight3D.new()
		l.shadow_enabled = false
		root.add_child(l)
		_lights.append(l)
	else:
		_light_i = (_light_i + 1) % _lights.size()
		l = _lights[_light_i]
	l.light_color = color
	l.light_energy = energy
	l.omni_range = radius
	l.visible = true
	l.global_position = pos
	var tw := _fresh_tween(l)
	tw.tween_property(l, "light_energy", 0.0, duration)
	tw.tween_callback(func() -> void: l.visible = false)

## Tween nuevo matando el anterior del mismo nodo reciclado.
static func _fresh_tween(n: Node) -> Tween:
	if n.has_meta(&"fx_tw"):
		var old: Variant = n.get_meta(&"fx_tw")
		if old is Tween and (old as Tween).is_valid():
			(old as Tween).kill()
	var tw := n.create_tween()
	n.set_meta(&"fx_tw", tw)
	return tw

## E2: destello de impacto (núcleo + estrella + anillo) mirando a la cámara. Pool de 18,
## sin luces ni texturas: se nota igual en celular, donde no hay luces de destello.
static func hit_flash(pos: Vector3, size: float, color: Color, duration: float = 0.2, ring: bool = true) -> void:
	if SparkFX.on():
		SparkFX.instance().flash(pos, size, color, duration, ring)
		return
	var root: Node = _root()
	if not _flashes.is_empty() and not is_instance_valid(_flashes[0]):
		_flashes.clear()
		_flash_i = 0
	if _flash_quad == null:
		_flash_quad = QuadMesh.new()
	var mi: MeshInstance3D
	if _flashes.size() < MAX_FLASHES:
		mi = MeshInstance3D.new()
		mi.mesh = _flash_quad
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		var mat := ShaderMaterial.new()
		mat.shader = load("res://art/fx_flash.gdshader")
		mi.material_override = mat
		root.add_child(mi)
		_flashes.append(mi)
	else:
		_flash_i = (_flash_i + 1) % _flashes.size()
		mi = _flashes[_flash_i]
	var m := mi.material_override as ShaderMaterial
	m.set_shader_parameter(&"tint", color)
	m.set_shader_parameter(&"spin", randf() * TAU)
	m.set_shader_parameter(&"ring_k", 1.0 if ring else 0.0)
	m.set_shader_parameter(&"t", 0.0)
	mi.global_position = pos
	mi.scale = Vector3.ONE * size
	mi.visible = true
	var tw := _fresh_tween(mi)
	tw.tween_property(m, "shader_parameter/t", 1.0, duration)
	tw.tween_callback(func() -> void: mi.visible = false)

## Humo oscuro que sube y se abre (explosiones y muertes grandes).
static func smoke(pos: Vector3, radius: float) -> void:
	var p: Variant = _particles(pos, 12, 1.5, Color(0.13, 0.12, 0.12, 0.34), snappedf(radius * 0.6, 0.5), 0.0)
	p.direction = Vector3.UP
	p.spread = 60.0
	p.initial_velocity_min = radius * 0.5
	p.initial_velocity_max = radius * 1.3
	p.gravity = Vector3(0.0, 3.0, 0.0)
	p.damping_min = 2.0
	p.damping_max = 4.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius * 0.7

## E7: vapor blanco a presión de pistones y juntas (transformación).
static func steam(pos: Vector3, strength: float) -> void:
	var p: Variant = _particles(pos, int(6.0 + 7.0 * strength), 0.5 + 0.2 * strength, Color(0.92, 0.95, 1.0, 0.7), 1.2 if strength < 1.0 else 1.7, 0.0)
	p.direction = Vector3.UP
	p.spread = 95.0
	p.initial_velocity_min = 4.0 + 3.0 * strength
	p.initial_velocity_max = 10.0 + 7.0 * strength
	p.gravity = Vector3(0.0, 2.0, 0.0)
	p.damping_min = 14.0
	p.damping_max = 22.0

## Chispas de metal: abanico que sale de la placa golpeada (daño por zonas).
static func metal_sparks(pos: Vector3, dir: Vector3, strength: float) -> void:
	var p: Variant = _particles(pos, int(8.0 + 22.0 * strength), 0.35 + 0.3 * strength, Color(1.0, 0.72, 0.28), 0.3 if strength < 0.8 else 0.4)
	p.direction = (dir + Vector3.UP * 0.35).normalized()
	p.spread = 38.0
	p.initial_velocity_min = 8.0 + 8.0 * strength
	p.initial_velocity_max = 20.0 + 18.0 * strength
	p.gravity = Vector3(0.0, -30.0, 0.0)

## Bocanada de humo de una pieza rota.
static func damage_smoke(pos: Vector3) -> void:
	var p: Variant = _particles(pos, 4, 1.1, Color(0.13, 0.12, 0.12, 0.34), 1.0, 0.0)
	p.direction = Vector3.UP
	p.spread = 22.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 4.5
	p.gravity = Vector3(0.0, 2.5, 0.0)

## Boca del arma: lengua de fuego, humo que queda y, en el pesado, onda de presión en el suelo.
## La ráfaga suelta humo 1 de cada 2 tiros (CombatFX.gun_smoke): a 11 tiros/s taparía la mira.
static func muzzle_flash(pos: Vector3, dir: Vector3, color: Color, heavy: bool) -> void:
	# Pólvora: casi blanca en la boca, con el tono propio del arma en el borde.
	var fire: Color = color.lerp(Color(1.0, 0.72, 0.34), 0.55)
	var p: Variant = _particles(pos, 12 if heavy else 5, 0.16 if heavy else 0.07, _step(fire), 1.1 if heavy else 0.55, 5.0)
	p.direction = dir
	p.spread = 13.0
	p.initial_velocity_min = 10.0
	p.initial_velocity_max = 46.0 if heavy else 26.0
	p.gravity = Vector3.ZERO
	# E18: lengua y destello más grandes, para que se vean también por los costados del robot.
	WarDebris.instance().flame(pos, dir, 9.5 if heavy else 3.8, fire, 0.13 if heavy else 0.06)
	hit_flash(pos + dir * (1.6 if heavy else 0.7), (6.0 if CombatFX.inside else 10.0) if heavy else 3.2, fire, 0.13 if heavy else 0.06, false)
	CombatFX.gun_smoke(pos, dir, heavy)
	if heavy:
		_flash_light(pos, fire, 7.0, 14.0, 0.09)

## Estela de humo del proyectil pesado: una sola emisión repartida a lo largo del recorrido.
static func shell_trail(pos: Vector3, dir: Vector3, length: float) -> void:
	var p: Variant = _particles(pos + dir * length * 0.5, 14, 0.8, Color(0.13, 0.12, 0.12, 0.34), 0.75, 0.0)
	p.global_basis = Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.1, 0.1, length * 0.5)
	p.spread = 180.0
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 1.4
	p.gravity = Vector3(0.0, 1.2, 0.0)

## La onda del cañón levanta el polvo delante de los pies.
static func ground_blast(pos: Vector3, dir: Vector3) -> void:
	var flat := Vector3(dir.x, 0.0, dir.z).normalized()
	var p: Variant = _particles(pos + flat * 3.0 + Vector3.UP * 0.3, 12, 0.75, Color(0.94, 0.66, 0.42, 0.6), 1.5, 0.0)
	p.direction = flat + Vector3.UP * 0.25
	p.spread = 70.0
	p.initial_velocity_min = 6.0
	p.initial_velocity_max = 16.0
	p.damping_min = 14.0
	p.damping_max = 20.0
	p.gravity = Vector3(0.0, -2.0, 0.0)

static func casing(pos: Vector3, vel: Vector3, floor_y: float, big: float = 1.0) -> void:
	WarDebris.instance().casing(pos, vel, floor_y, big)

static func hot_cut(body: Node3D, pos: Vector3, along: Vector3, normal: Vector3, length: float) -> void:
	WarDebris.instance().cut(body, pos, along, normal, length)

## De qué está hecho lo que se golpeó: decide chispas, carne o polvo.
enum Surface { METAL, FLESH, CONCRETE }

static func surface_of(body: Object) -> Surface:
	if body is Zombie:
		# Con placas puestas suena y salta como blindaje; sin ellas, carne.
		return Surface.METAL if (body as Zombie).plates > 0.0 or (body as Zombie).data.role == ZombieData.Role.DRONE else Surface.FLESH
	if body is StaticBody3D and not body is BossPart:
		if not body.has_meta(&"fx_surface"):
			body.set_meta(&"fx_surface", Surface.METAL if _is_steel(body as Node) else Surface.CONCRETE)
		return body.get_meta(&"fx_surface")
	return Surface.METAL

static func _is_steel(body: Node) -> bool:
	for n: Node in body.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var m: Material = mi.material_override
		if m == null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
			m = mi.get_active_material(0)
		if m != null and (m.resource_path.contains("steel") or m.resource_path.contains("container")):
			return true
	return false

## Impacto de proyectil según el material.
static func impact_on(surface: Surface, pos: Vector3, normal: Vector3, color: Color, heavy: bool) -> void:
	var n: Vector3 = normal if normal != Vector3.ZERO else Vector3.UP
	match surface:
		Surface.FLESH:
			gore(pos, n, heavy)
			hit_flash(pos + n * 0.3, 5.0 if heavy else 1.6, Color(1.0, 0.62, 0.3), 0.14 if heavy else 0.06, false)
		Surface.CONCRETE:
			var d: Variant = _particles(pos + n * 0.2, 16 if heavy else 5, 0.95 if heavy else 0.6, Color(0.94, 0.66, 0.42, 0.6), 1.6 if heavy else 0.8, 0.0)
			d.direction = n
			d.spread = 34.0
			d.initial_velocity_min = 3.0
			d.initial_velocity_max = 17.0 if heavy else 9.0
			d.damping_min = 9.0
			d.damping_max = 14.0
			d.gravity = Vector3(0.0, -3.0, 0.0)
			WarDebris.instance().mark(pos, n, 3.4 if heavy else 0.75)
			if not heavy:
				hit_flash(pos + n * 0.2, 1.4, Color(1.0, 0.8, 0.5), 0.05, false)
		_:
			metal_sparks(pos, n, 1.1 if heavy else 0.25)
			hit_flash(pos + n * 0.3, 6.0 if heavy else 2.0, Color(1.0, 0.82, 0.5), 0.16 if heavy else 0.07, false)
	if heavy:
		impact(pos, n, color, true)
		smoke(pos + n, 2.0)

## Chispas metálicas donde impacta un proyectil.
static func impact(pos: Vector3, normal: Vector3, color: Color, heavy: bool) -> void:
	var p: Variant = _particles(pos, 26 if heavy else 9, 0.45 if heavy else 0.3, color, 0.45 if heavy else 0.3)
	p.direction = normal if normal != Vector3.ZERO else Vector3.UP
	p.spread = 55.0
	p.initial_velocity_min = 10.0
	p.initial_velocity_max = 34.0 if heavy else 20.0
	p.gravity = Vector3(0.0, -30.0, 0.0)
	if heavy:
		hit_flash(pos + normal * 0.5, 7.0, color, 0.2, false)
		_flash_light(pos + normal * 0.5, color, 5.0, 12.0, 0.12)
		var ring: Variant = _particles(pos, 14, 0.35, Color(1.0, 0.85, 0.6), 1.6)
		ring.direction = normal
		ring.spread = 90.0
		ring.initial_velocity_min = 4.0
		ring.initial_velocity_max = 9.0
		ring.gravity = Vector3.ZERO

## Polvo al pisar o aterrizar.
static func dust(pos: Vector3, strength: float) -> void:
	var p: Variant = _particles(pos + Vector3.UP * 0.2, int(8 * strength) + 4, 0.7, Color(0.94, 0.66, 0.42, 0.6), snappedf(1.4 * strength + 0.6, 0.25), 0.0)
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = 3.0 * strength
	p.initial_velocity_max = 9.0 * strength
	p.gravity = Vector3(0.0, -4.0, 0.0)
	p.damping_min = 4.0
	p.damping_max = 6.0

## Salto visual B: chispas rasantes de metal contra el asfalto (aterrizaje fuerte,
## derrape, Quick Boost). 1 emisor del pool, sin luces; la cantidad baja con el
## perfil (particle_scale) y con la horda (_crowd_scale).
static var ground_sparks_count: int = 0
static func ground_sparks(pos: Vector3, dir: Vector3, strength: float) -> void:
	ground_sparks_count += 1
	var flat := Vector3(dir.x, 0.0, dir.z)
	flat = flat.normalized() if flat.length() > 0.01 else Vector3.FORWARD
	var p: Variant = _particles(pos + Vector3.UP * 0.15, int(10 * strength) + 4, 0.45, Color(1.0, 0.72, 0.32), 0.25, 5.0)
	p.direction = (flat + Vector3.UP * 0.25).normalized()
	p.spread = 35.0
	p.initial_velocity_min = 8.0 * strength
	p.initial_velocity_max = 22.0 * strength
	p.gravity = Vector3(0.0, -30.0, 0.0)
	p.damping_min = 2.0
	p.damping_max = 4.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.6

## Explosión (enemigo destruido, GV-3 derribado).
static func explosion(pos: Vector3, radius: float) -> void:
	CombatFX.fireball(pos, radius)
	metal_sparks(pos, Vector3.UP, 1.0)
	var embers: Variant = _particles(pos, 14, 1.1, Color(1.0, 0.55, 0.18), 0.35)   # pavesas que flotan tras el fuego
	embers.direction = Vector3.UP
	embers.spread = 120.0
	embers.initial_velocity_min = radius
	embers.initial_velocity_max = radius * 3.0
	embers.gravity = Vector3(0.0, 2.0, 0.0)
	embers.damping_min = 3.0
	embers.damping_max = 6.0
	var debris: Variant = _particles(pos, 24, 1.4, Color(1.0, 0.8, 0.5), 0.5)
	debris.direction = Vector3.UP
	debris.spread = 70.0
	debris.initial_velocity_min = 15.0
	debris.initial_velocity_max = 40.0
	debris.gravity = Vector3(0.0, -40.0, 0.0)
	hit_flash(pos, radius * 3.6, Color(1.0, 0.62, 0.28), 0.32)
	if radius >= BIG_BLAST:
		CombatFX.smoke_column(pos, radius)
		shock_dome(pos, radius * 2.4)
	_flash_light(pos, Color(1.0, 0.6, 0.3), 14.0, radius * 6.0, 0.5)
	GameFeelManager.add_trauma(0.55, pos, true)

## E16 · Onda de presión esférica. Pool de 5, sin luces ni lectura de pantalla.
const BIG_BLAST: float = 4.5
const MAX_DOMES: int = 5
static var _domes: Array[MeshInstance3D] = []
static var _dome_i: int = 0
static var _dome_mesh: SphereMesh
static var domes_made: int = 0
static func shock_dome(pos: Vector3, radius: float, color: Color = Color(1.0, 0.90, 0.76)) -> void:
	var root: Node = _root()
	if not _domes.is_empty() and not is_instance_valid(_domes[0]):
		_domes.clear()
		_dome_i = 0
	if _dome_mesh == null:
		_dome_mesh = SphereMesh.new()
		_dome_mesh.radius = 1.0
		_dome_mesh.height = 2.0
		_dome_mesh.radial_segments = 28
		_dome_mesh.rings = 14
	var mi: MeshInstance3D
	if _domes.size() < MAX_DOMES:
		mi = MeshInstance3D.new()
		mi.mesh = _dome_mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		var mat := ShaderMaterial.new()
		mat.shader = load("res://art/fx/shock_dome.gdshader")
		mi.material_override = mat
		root.add_child(mi)
		_domes.append(mi)
	else:
		_dome_i = (_dome_i + 1) % _domes.size()
		mi = _domes[_dome_i]
	domes_made += 1
	var m := mi.material_override as ShaderMaterial
	m.set_shader_parameter(&"tint", color)
	m.set_shader_parameter(&"t", 0.0)
	mi.visible = true
	mi.global_position = pos
	mi.scale = Vector3.ONE * radius * 0.25
	var dur: float = clampf(0.30 + radius * 0.012, 0.35, 0.65)
	var tw := _fresh_tween(mi)
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * radius, dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(m, "shader_parameter/t", 1.0, dur)
	tw.chain().tween_callback(mi.hide)

## Llamarada del Kage-Pyro al transformarse: lenguas que suben y un destello.
static func ignite(pos: Vector3, radius: float) -> void:
	var p: Variant = _particles(pos, 30, 0.55, Color(1.0, 0.42, 0.08), snappedf(radius * 0.32, 0.25))
	p.direction = Vector3.UP
	p.spread = 75.0
	p.initial_velocity_min = radius * 1.2
	p.initial_velocity_max = radius * 3.4
	p.gravity = Vector3(0.0, 9.0, 0.0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius * 0.6
	hit_flash(pos, radius * 2.4, Color(1.0, 0.5, 0.16), 0.22)

## Estela del Quick Boost.
static func boost_burst(mecha: Node3D, dir: Vector3) -> void:
	# Sale de las toberas, con el color de la llama del mecha.
	var mc := mecha as MechaController
	var from: Vector3 = mc.thruster_origin() if mc != null else mecha.global_position + Vector3.UP * 4.5
	var p: Variant = _particles(from, 22, 0.35, mc.chassis.color_flame if mc != null and mc.chassis != null else Color(0.55, 0.9, 1.0), 0.6)
	p.direction = -dir
	p.spread = 25.0
	p.initial_velocity_min = 18.0
	p.initial_velocity_max = 40.0
	p.gravity = Vector3.ZERO
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.8
	dust(mecha.global_position, 0.8)
	if mecha is CharacterBody3D and (mecha as CharacterBody3D).is_on_floor():   # en el suelo: chispas de los patines
		ground_sparks(mecha.global_position, -dir, 0.7)

## Impacto de espada: chispas en abanico perpendiculares al corte.
static func slash_impact(pos: Vector3, dir: Vector3, color: Color, heavy: bool) -> void:
	var p: Variant = _particles(pos, 22 if heavy else 12, 0.32, color, 0.55 if heavy else 0.4)
	p.direction = dir
	p.spread = 70.0
	p.initial_velocity_min = 14.0
	p.initial_velocity_max = 42.0 if heavy else 28.0
	p.gravity = Vector3(0.0, -25.0, 0.0)
	hit_flash(pos, 8.0 if heavy else 4.5, color, 0.18 if heavy else 0.12, false)
	if heavy:
		_flash_light(pos, color, 7.0, 14.0, 0.1)

## Residuo orgánico de zombi (oscuro, sin exceso).
static func gore(pos: Vector3, dir: Vector3, heavy: bool) -> void:
	var p: Variant = _particles(pos, 18 if heavy else 8, 0.7, Color(0.22, 0.28, 0.08, 0.9), 0.6 if heavy else 0.45, 0.15)
	p.direction = (dir + Vector3.UP * 0.6).normalized()
	p.spread = 45.0
	p.initial_velocity_min = 6.0
	p.initial_velocity_max = 18.0
	p.gravity = Vector3(0.0, -30.0, 0.0)

## Destello de carga (nivel 1 y 2 del golpe pesado, inicio del Full Burst).
static func charge_flash(pos: Vector3, color: Color, level: int) -> void:
	var p: Variant = _particles(pos, 16 + level * 10, 0.4, color, 0.6 + level * 0.2)
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 4.0
	p.initial_velocity_max = 10.0 + level * 6.0
	p.gravity = Vector3.ZERO
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 2.5
	_flash_light(pos, color, 3.0 + level * 2.0, 10.0 + level * 4.0, 0.2)

## ¡BREAK!: anillo y esquirlas brillantes con el color de la mutación.
static func break_burst(pos: Vector3, color: Color) -> void:
	var shards: Variant = _particles(pos, 30, 0.55, Color(1.0, 0.95, 0.7), 0.5, 6.0)
	shards.direction = Vector3.UP
	shards.spread = 180.0
	shards.initial_velocity_min = 12.0
	shards.initial_velocity_max = 30.0
	shards.gravity = Vector3(0.0, -35.0, 0.0)
	var glow: Variant = _particles(pos, 14, 0.4, color, 1.4, 5.0)
	glow.direction = Vector3.UP
	glow.spread = 180.0
	glow.initial_velocity_min = 3.0
	glow.initial_velocity_max = 8.0
	glow.gravity = Vector3.ZERO
	hit_flash(pos, 11.0, color, 0.24)
	_flash_light(pos, color, 6.0, 16.0, 0.25)

## Mancha en el suelo que se desvanece (pool de 24; la más vieja se reutiliza).
static func ground_stain(pos: Vector3, radius: float) -> void:
	var root: Node = _root()
	if not _stains.is_empty() and not is_instance_valid(_stains[0]):
		_stains.clear()
		_stain_i = 0
	if _disc == null:
		_disc = CylinderMesh.new()
		_disc.top_radius = 1.0
		_disc.bottom_radius = 1.0
		_disc.height = 0.04
		_disc.radial_segments = 16
	var mi: MeshInstance3D
	if _stains.size() < MAX_STAINS:
		mi = MeshInstance3D.new()
		mi.mesh = _disc
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.10, 0.13, 0.05, 0.75)
		mat.roughness = 0.25
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mi.material_override = mat
		root.add_child(mi)
		_stains.append(mi)
	else:
		_stain_i = (_stain_i + 1) % _stains.size()
		mi = _stains[_stain_i]
	var m := mi.material_override as StandardMaterial3D
	m.albedo_color.a = 0.75
	mi.visible = true
	mi.global_position = Vector3(pos.x, pos.y + 0.03, pos.z)
	mi.rotation.y = randf() * TAU
	mi.scale = Vector3(radius * (1.0 + randf() * 0.4), 1.0, radius * (0.7 + randf() * 0.4))
	var tw := _fresh_tween(mi)
	tw.tween_interval(6.0)
	tw.tween_property(m, "albedo_color:a", 0.0, 3.0)
	tw.tween_callback(func() -> void: mi.visible = false)

## Onda expansiva plana (pool de 8).
## E11 · Suelo agrietado bajo una pisada pesada o un aterrizaje. Pool propio, sin luces.
const MAX_CRACKS: int = 16
static var _cracks: Array[MeshInstance3D] = []
static var _crack_i: int = 0
static var _crack_plane: PlaneMesh
static func ground_crack(pos: Vector3, radius: float) -> void:
	var root: Node = _root()
	if not _cracks.is_empty() and not is_instance_valid(_cracks[0]):
		_cracks.clear()
		_crack_i = 0
	if _crack_plane == null:
		_crack_plane = PlaneMesh.new()
		_crack_plane.size = Vector2(2.0, 2.0)
	var mi: MeshInstance3D
	if _cracks.size() < MAX_CRACKS:
		mi = MeshInstance3D.new()
		mi.mesh = _crack_plane
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := ShaderMaterial.new()
		mat.shader = load("res://art/fx/ground_crack.gdshader")
		mi.material_override = mat
		root.add_child(mi)
		_cracks.append(mi)
	else:
		_crack_i = (_crack_i + 1) % _cracks.size()
		mi = _cracks[_crack_i]
	var m := mi.material_override as ShaderMaterial
	m.set_shader_parameter(&"seed", randf() * 50.0)
	m.set_shader_parameter(&"fade", 1.0)
	mi.visible = true
	mi.global_position = Vector3(pos.x, pos.y + 0.05, pos.z)
	mi.rotation.y = randf() * TAU
	mi.scale = Vector3(radius, 1.0, radius)
	var tw := _fresh_tween(mi)
	tw.tween_interval(3.0)
	tw.tween_method(func(v: float) -> void: m.set_shader_parameter(&"fade", v), 1.0, 0.0, 2.0)
	tw.tween_callback(mi.hide)

static func shockwave(pos: Vector3, radius: float, color: Color) -> void:
	var root: Node = _root()
	if not _rings.is_empty() and not is_instance_valid(_rings[0]):
		_rings.clear()
		_ring_i = 0
	if _torus == null:
		_torus = TorusMesh.new()
		_torus.inner_radius = 0.85
		_torus.outer_radius = 1.0
		_torus.rings = 32
		_torus.ring_segments = 4
	var mi: MeshInstance3D
	if _rings.size() < MAX_RINGS:
		mi = MeshInstance3D.new()
		mi.mesh = _torus
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mi.material_override = mat
		root.add_child(mi)
		_rings.append(mi)
	else:
		_ring_i = (_ring_i + 1) % _rings.size()
		mi = _rings[_ring_i]
	var m := mi.material_override as StandardMaterial3D
	m.albedo_color = Color(color, 0.9)
	mi.visible = true
	mi.global_position = pos
	mi.scale = Vector3(1.0, 0.3, 1.0)
	var tw := _fresh_tween(mi)
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(radius, 0.3, radius), 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.4)
	tw.chain().tween_callback(func() -> void: mi.visible = false)
	_flash_light(pos + Vector3.UP * 2.0, color, 8.0, radius * 1.5, 0.3)

## Rayo recto (cañón de riel, cañón de tormenta): caja aditiva que se desvanece. Pool de 6.
static func beam(from: Vector3, to: Vector3, color: Color, width: float) -> void:
	var root: Node = _root()
	if not _beams.is_empty() and not is_instance_valid(_beams[0]):
		_beams.clear()
		_beam_i = 0
	if _beam_mesh == null:
		_beam_mesh = BoxMesh.new()
		_beam_mesh.size = Vector3(1.0, 1.0, 1.0)
	var mi: MeshInstance3D
	if _beams.size() < MAX_BEAMS:
		mi = MeshInstance3D.new()
		mi.mesh = _beam_mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mi.material_override = mat
		root.add_child(mi)
		_beams.append(mi)
	else:
		_beam_i = (_beam_i + 1) % _beams.size()
		mi = _beams[_beam_i]
	var m := mi.material_override as StandardMaterial3D
	m.albedo_color = Color(color, 1.0)
	var length: float = maxf(from.distance_to(to), 0.1)
	var dir: Vector3 = (to - from) / length
	mi.visible = true
	mi.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT) * Basis.from_scale(Vector3(width, width, length)), (from + to) * 0.5)
	var tw := _fresh_tween(mi)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.3)
	tw.tween_callback(func() -> void: mi.visible = false)
	_flash_light(from, color, 6.0, 14.0, 0.15)
