class_name BossZombie
extends Zombie
## COLOSO: jefe cada 5 oleadas. Cuatro partes rompibles; cada una sostiene un ataque:
##   MAZA (brazo derecho)  → pisotón/golpe en área. Rota: la mitad de radio y daño.
##   GARRA (brazo izquierdo) → embestida en línea.     Rota: no embiste.
##   SACO (espalda)        → lluvia de ácido.          Roto: no escupe.
##   CASCO (cabeza)        → rugido que llama refuerzos y blinda el cuerpo. Roto: +60 % de daño.
## Todos los ataques avisan antes (anillo en el suelo o pose). El salto lo desatasca si un
## edificio lo separa del jugador. No se puede lanzar al aire: solo la barra de ruptura lo aturde.

signal part_broken(part: BossPart)
signal roar(boss: BossZombie)
## Fase 2 (66 % de vida) y 3 (33 %): ataca más seguido y siembra charcos de ácido.
signal phase_changed(phase: int)

const HEAD_BONUS: float = 1.6
const BODY_ARMOR: float = 0.55
const WINDUP: Dictionary = {&"smash": 1.15, &"charge": 0.9, &"barrage": 1.0, &"leap": 0.8, &"roar": 1.2}
const CHARGE_TIME: float = 1.5
const LEAP_TIME: float = 1.25
const LEAP_HEIGHT: float = 26.0

var parts: Dictionary[StringName, BossPart] = {}
## Multiplica la vida efectiva según las veces que ya apareció (lo fija el WaveDirector).
var toughness: float = 1.0
var attack: StringName = &""

var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _cds: Dictionary[StringName, float] = {}
var _move_t: float = 0.0
var _charge_dir: Vector3 = Vector3.FORWARD
var _charge_hit: Dictionary = {}
var _from: Vector3
var _to: Vector3
var _roars: int = 0
var _far_t: float = 0.0
var stage: int = 1
## Durante su entrada (BossCinema) ruge sin llamar refuerzos y no recibe daño.
var entering: bool = false
const STAGE_HASTE: Array[float] = [1.0, 1.0, 1.25, 1.5]
const POOLS: Array[int] = [0, 0, 5, 8]

func _ready() -> void:
	super._ready()
	add_to_group(&"boss")

func _build() -> void:
	super._build()
	var h: float = data.height
	_part(&"mace", "MAZA", &"Elbow_R", Vector3(0.0, -h * 0.2, 0.0), 900.0, h * 0.17)
	_part(&"claw", "GARRA", &"Elbow_L", Vector3(0.0, -h * 0.14, 0.0), 650.0, h * 0.13)
	_part(&"sac", "SACO", &"Torso", Vector3(0.0, h * 0.27, h * 0.2), 600.0, h * 0.15)
	_part(&"helm", "CASCO", &"Head", Vector3.ZERO, 700.0, h * 0.11)
	if _sac != null:
		parts[&"sac"].hide_nodes.append(_sac)
	else:
		# Saco dorsal brillante: se ve por detrás y por encima de los hombros.
		var s: float = h / 3.6
		var blob := MeshInstance3D.new()
		blob.mesh = HullMesh.blob(Vector3(1.15, 1.0, 0.85) * s, 31, 0.16)
		blob.material_override = _glow_mat
		blob.position = Vector3(0.0, h * 0.27, h * 0.17)
		blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(_pivots[&"Torso"] as Node3D).add_child(blob)
		_meshes.append(blob)
		parts[&"sac"].hide_nodes.append(blob)
	parts[&"mace"].hide_nodes.append(_pivots[&"Elbow_R"])
	parts[&"claw"].hide_nodes.append(_pivots[&"Elbow_L"])
	# El casco son las placas de la cabeza (la cabeza queda expuesta, no desaparece).
	for p: Node3D in _plate_nodes:
		if p.get_parent() == _pivots[&"Head"]:
			parts[&"helm"].hide_nodes.append(p)
	for p: Node3D in parts[&"helm"].hide_nodes:
		_plate_nodes.erase(p)
	_build_ring()

func _part(id: StringName, label: String, pivot: StringName, pos: Vector3, hp: float, r: float) -> void:
	var p := BossPart.new()
	p.setup(self, id, label, hp, r)
	p.position = pos
	(_pivots[pivot] as Node3D).add_child(p)
	p.broken_off.connect(_on_part_broken)
	add_collision_exception_with(p)
	parts[id] = p

## Aviso en el suelo: disco rojo que se llena hasta el momento del golpe.
func _build_ring() -> void:
	var t := TorusMesh.new()
	t.inner_radius = 0.93
	t.outer_radius = 1.0
	t.rings = 40
	t.ring_segments = 4
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_ring_mat.albedo_color = Color(1.0, 0.25, 0.1)
	_ring = MeshInstance3D.new()
	_ring.name = "AttackRing"
	_ring.mesh = t
	_ring.material_override = _ring_mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.top_level = true
	_ring.visible = false
	add_child(_ring)

func activate(pos: Vector3) -> void:
	super.activate(pos)
	attack = &""
	_roars = 0
	_far_t = 0.0
	stage = 1
	entering = false
	_cds = {&"smash": 1.0, &"charge": 5.0, &"barrage": 3.0, &"leap": 8.0}
	collision_mask = CollisionLayers.ENEMY_BODY_MASK
	for p: BossPart in parts.values():
		p.restore()

func deactivate() -> void:
	super.deactivate()
	for p: BossPart in parts.values():
		p.retire()
	if _ring != null:
		_ring.visible = false

func has_part(id: StringName) -> bool:
	return parts.has(id) and parts[id].alive

func parts_left() -> int:
	var n: int = 0
	for p: BossPart in parts.values():
		n += 1 if p.alive else 0
	return n

func _on_part_broken(p: BossPart) -> void:
	part_broken.emit(p)
	GameFeelManager.report_break(p.global_position, true)
	PartPickup.spawn(p.global_position, PartPickup.Kind.PART, BuildManager.random_part(0.7))
	for i: int in 3:
		PartPickup.spawn(p.global_position, PartPickup.Kind.CORE)
	# Perder una parte interrumpe lo que hacía y llena un tercio de la barra de ruptura.
	if active:
		_break = minf(_break + data.break_gauge * 0.34, data.break_gauge * 0.95)
		_stop_attack()
		_set_state(Z.STAGGER)

# =====================================================================
# Daño: sin lanzamientos; el cuerpo aguanta más mientras conserve el casco
# =====================================================================
func take_damage(amount: float, hit_position: Vector3, _knockback: Vector3 = Vector3.ZERO, heavy: bool = false,
		source_position: Vector3 = Vector3.ZERO, poise_multiplier: float = 1.0, break_damage: float = -1.0) -> void:
	if not active or entering:
		return
	amount *= (BODY_ARMOR if has_part(&"helm") else BODY_ARMOR * HEAD_BONUS) / maxf(toughness, 0.1)
	super.take_damage(amount, hit_position, Vector3.ZERO, heavy, source_position, poise_multiplier, break_damage)
	if not active:
		return
	# Los golpes sueltos no lo aturden: solo la ruptura o perder una parte.
	_poise_dmg = 0.0
	if _broken_t > 0.0 and attack != &"":
		_stop_attack()

func _die(hit_position: Vector3) -> void:
	_stop_attack()
	for p: BossPart in parts.values():
		p.retire()
	FX.explosion(get_aim_point(), 9.0)
	for i: int in 3:   # el cuerpo queda ardiendo en el suelo
		var a: float = TAU * i / 3.0 + 0.6
		BurningWreck.fire(global_position + Vector3(cos(a) * 3.6, 0.6, sin(a) * 3.6), 2.6, 16.0)
	for i: int in 2:
		PartPickup.spawn(global_position, PartPickup.Kind.PART, BuildManager.random_part(1.0))
	super._die(hit_position)

# =====================================================================
# Postura: cada ataque se anuncia con el cuerpo
# =====================================================================
func _tune_pose(p: Array) -> Array:
	if state != Z.WINDUP:   # la maza cuelga sin arrastrar por el suelo
		p[0] = Vector4(p[0].x, p[0].y, maxf(p[0].z, 0.45), maxf(p[0].w, 0.62))
	if state == Z.STAGGER or state == Z.AIRBORNE:
		return p
	var moving: bool = _move_t > 0.0
	match attack:
		&"smash":   # levanta la maza (o el muñón)
			p[0] = Vector4(0.5, 0.7, 2.85, 0.35)
			p[1] = 0.16
		&"charge":   # garra por delante y cuerpo echado encima
			p[0] = Vector4(1.55, 0.25, -0.35, 0.6)
			p[1] = -0.62 if moving else -0.30
			p[2] = 0.8
			p[3] = 0.0
		&"barrage":   # se agacha para que el saco dispare por encima
			p[0] = Vector4(0.7, 0.9, 0.6, 0.5)
			p[1] = -0.85
		&"roar":
			p[0] = Vector4(-0.55, 1.1, -0.45, 0.9)
			p[1] = 0.26
			p[2] = 1.05
			p[4] = 0.35
		&"leap":
			p[0] = Vector4(2.2, 0.4, 2.6, 0.3) if moving else Vector4(-0.6, 0.5, -0.5, 0.4)
			p[1] = -0.35 if moving else -0.60
			p[2] = 0.8
			p[3] = 0.0
	return p

# =====================================================================
# Ataques
# =====================================================================
func _physics_process(delta: float) -> void:
	if active and not dying and not net_puppet:
		for k: StringName in _cds:
			_cds[k] = maxf(_cds[k] - delta * STAGE_HASTE[stage], 0.0)
		_update_stage()
		if attack == &"charge" and _move_t > 0.0:
			_charge_step(delta)
			return
		if attack == &"leap" and _move_t > 0.0:
			_leap_step(delta)
			return
	super._physics_process(delta)
	if active and state == Z.WINDUP:
		_update_ring()

func _update_stage() -> void:
	var hp: float = health / data.max_health
	var now: int = 3 if hp < 0.33 else (2 if hp < 0.66 else 1)
	if now <= stage:
		return
	stage = now
	FX.shockwave(get_aim_point(), 26.0, Color(0.6, 1.0, 0.25))
	GameFeelManager.add_trauma(0.7, global_position, true)
	_play(&"groan", 0.45)
	# Charcos alrededor de quien pelea: hay que moverse, saltar o volar.
	var who: Array[Node3D] = Zombie.victims(get_tree())
	for i: int in POOLS[stage]:
		var c: Vector3 = who[i % who.size()].global_position if not who.is_empty() else global_position
		var a: float = TAU * i / POOLS[stage] + randf() * 0.5
		var r: float = 0.0 if i == 0 else randf_range(12.0, 34.0)
		AcidPool.spawn(self, c + Vector3(cos(a), 0.0, sin(a)) * r)
	phase_changed.emit(stage)

func _windup_time() -> float:
	return float(WINDUP.get(attack, data.attack_windup))

func _begin(a: StringName) -> void:
	attack = a
	_set_state(Z.WINDUP)
	_play(&"groan", 0.55 if a == &"roar" else 0.75)

func _stop_attack() -> void:
	attack = &""
	_move_t = 0.0
	collision_mask = CollisionLayers.ENEMY_BODY_MASK
	if _ring != null:
		_ring.visible = false

func smash_radius() -> float:
	return data.attack_range * (1.0 if has_part(&"mace") else 0.55)

func _chase(delta: float) -> void:
	if not _target_valid():
		_brake(delta, 20.0)
		return
	var dist: float = _flat_dist()
	# Rugido al 66 % y al 33 % de vida: llama refuerzos (si conserva el casco).
	var hp: float = health / data.max_health
	if has_part(&"helm") and ((_roars == 0 and hp < 0.66) or (_roars == 1 and hp < 0.33)):
		_roars += 1
		_begin(&"roar")
		return
	_far_t = _far_t + delta if dist > 34.0 else 0.0
	if dist <= smash_radius() * 0.8 and _cds[&"smash"] <= 0.0:
		_begin(&"smash")
	elif has_part(&"claw") and dist > 18.0 and dist < 60.0 and _cds[&"charge"] <= 0.0 and _has_line_of_sight(_target_pos()):
		_begin(&"charge")
	elif has_part(&"sac") and dist > 16.0 and dist < 95.0 and _cds[&"barrage"] <= 0.0:
		_begin(&"barrage")
	elif _cds[&"leap"] <= 0.0 and (dist > 60.0 or _far_t > 6.0):
		_begin(&"leap")
	else:
		_attack_cd = 1.0   # el golpe normal del Blindado no se usa: manda _begin()
		super._chase(delta)

## Llega aquí al terminar el aviso (Zombie: Z.WINDUP → _strike).
func _strike() -> void:
	_ring.visible = false
	match attack:
		&"smash":
			_cds[&"smash"] = 2.6
			_slam(global_position, smash_radius(), data.attack_damage * threat * (1.0 if has_part(&"mace") else 0.5))
			_finish_attack()
		&"charge":
			_cds[&"charge"] = 9.0
			_charge_dir = Vector3(_target_pos().x - global_position.x, 0.0, _target_pos().z - global_position.z).normalized()
			_charge_hit.clear()
			_move_t = CHARGE_TIME
			_set_state(Z.CHASE)
		&"barrage":
			_cds[&"barrage"] = 7.0
			_barrage()
			_finish_attack()
		&"leap":
			_cds[&"leap"] = 12.0
			_from = global_position
			_to = _ground_near(_target_pos())
			_move_t = LEAP_TIME
			collision_mask = 0
			_set_state(Z.CHASE)
			FX.dust(global_position, 2.0)
		&"roar":
			FX.shockwave(get_aim_point(), 22.0, data.color_glow)
			GameFeelManager.add_trauma(0.6, global_position, true)
			if not entering:
				roar.emit(self)
			_finish_attack()
		_:
			_finish_attack()

func _finish_attack() -> void:
	_stop_attack()
	_set_state(Z.RECOVER)

func _slam(at: Vector3, r: float, dmg: float) -> void:
	FX.shockwave(at + Vector3.UP * 0.6, r, Color(1.0, 0.45, 0.2))
	FX.hit_flash(at + Vector3.UP * 2.0, r * 1.2, Color(1.0, 0.6, 0.3), 0.25)
	FX.dust(at, 2.4)
	GameFeelManager.add_trauma(0.7, at, true)
	Breakable.smash(get_tree(), at, r * 0.8)
	for pl: Node3D in Zombie.victims(get_tree()):
		var d := Vector2(pl.global_position.x - at.x, pl.global_position.z - at.z).length()
		# Saltar o volar esquiva el pisotón.
		if d <= r and pl.global_position.y - at.y < 6.0:
			_hurt(pl, at, dmg)

func _hurt(pl: Node3D, from: Vector3, dmg: float) -> void:
	var dir := Vector3(pl.global_position.x - from.x, 0.0, pl.global_position.z - from.z).normalized()
	pl.call(&"take_damage", dmg, pl.global_position + Vector3.UP * 4.0, dir * data.attack_knockback + Vector3.UP * 8.0, true, from)

func _charge_step(delta: float) -> void:
	_move_t -= delta
	_state_t += delta
	velocity = Vector3(_charge_dir.x, 0.0, _charge_dir.z) * data.move_speed * 5.0 + Vector3.DOWN * 12.0
	rotation.y = lerp_angle(rotation.y, atan2(-_charge_dir.x, -_charge_dir.z), 1.0 - exp(-10.0 * delta))
	Breakable.smash(get_tree(), global_position + _charge_dir * 5.0, 5.0)
	move_and_slide()
	for pl: Node3D in Zombie.victims(get_tree()):
		if not _charge_hit.has(pl.get_instance_id()) and pl.global_position.distance_to(global_position) < data.height * 0.62:
			_charge_hit[pl.get_instance_id()] = true
			_hurt(pl, global_position, data.attack_damage * threat * 0.8)
	_animate(delta)
	_update_flash(delta)
	if _move_t <= 0.0 or (is_on_wall() and _state_t > 0.2):
		if is_on_wall():
			_slam(global_position, 10.0, data.attack_damage * threat * 0.3)
		velocity = Vector3.ZERO
		_finish_attack()

func _leap_step(delta: float) -> void:
	_move_t -= delta
	_state_t += delta
	var k: float = clampf(1.0 - _move_t / LEAP_TIME, 0.0, 1.0)
	global_position = _from.lerp(_to, k) + Vector3.UP * LEAP_HEIGHT * 4.0 * k * (1.0 - k)
	velocity = Vector3.ZERO
	_place_ring(_to, data.attack_range * 1.1, k)
	_animate(delta)
	_update_flash(delta)
	if k >= 1.0:
		_slam(_to, data.attack_range * 1.1, data.attack_damage * threat)
		_finish_attack()

## Suelo bajo un punto (el salto no debe acabar dentro de un edificio ni bajo el mapa).
func _ground_near(p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 3.0, p + Vector3.DOWN * 80.0, CollisionLayers.SCENERY)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if not hit.is_empty() else Vector3(p.x, global_position.y, p.z)

func _barrage() -> void:
	var mouth: Vector3 = parts[&"sac"].global_position + Vector3.UP * 2.0
	var g: float = 25.0
	for i: int in 7:
		var off := Vector3(randf_range(-11.0, 11.0), 0.0, randf_range(-11.0, 11.0)) if i > 0 else Vector3.ZERO
		var tp: Vector3 = _target_pos() + Vector3.UP * 2.0 + off
		var flight: float = 1.7 + 0.12 * i
		var v: Vector3 = (tp - mouth) / flight
		v.y += 0.5 * g * flight
		Projectile.fire(self, mouth, v.normalized(), v.length(), {
			"damage": data.projectile_damage * threat, "heavy": false, "knockback": 8.0,
			"mask": CollisionLayers.ENEMY_PROJECTILE_MASK, "color": data.color_glow,
			"size": 1.1, "length": 1.1, "lifetime": 6.0, "gravity": g, "splash_radius": 6.0})
	_play(&"groan", 1.2)

func _update_ring() -> void:
	var k: float = clampf(_state_t / _windup_time(), 0.0, 1.0)
	match attack:
		&"smash":
			_place_ring(global_position, smash_radius(), k)
		&"leap":
			_place_ring(_target_pos(), data.attack_range * 1.1, k * 0.4)
		&"charge", &"barrage", &"roar":
			_place_ring(global_position, data.height * 0.5, k)

func _place_ring(at: Vector3, r: float, k: float) -> void:
	_ring.visible = true
	_ring.global_transform = Transform3D(Basis.from_scale(Vector3(r, 1.0, r)), Vector3(at.x, _ground_near(at).y + 0.25, at.z))
	_ring_mat.albedo_color = Color(1.0, 0.25, 0.1).lerp(Color(1.0, 0.9, 0.5), k) * (0.5 + 0.5 * k)
