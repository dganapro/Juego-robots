class_name ZoneDamage
extends Node
## E5: daño por zonas del mecha. Cada golpe castiga una zona además de la vida total:
##   · se ve: raspones → hollín y brasas (uniform zone_damage), placas que saltan, chispas, humo,
##   · se siente: el cuerpo se sacude hacia donde lo empujan (MechaPose.flinch),
##   · se juega: una zona ROTA penaliza (contribute) y cojea o afloja el brazo.
## Se repara al curarse (botín, reaparición) y por completo al limpiar la oleada.
## Entra en rebuild_modifiers como "Upgrades" y "Build": nunca acumula modificadores.

signal zone_changed(zone: int, level: float)
signal zone_broken(zone: int)

enum { HEAD, TORSO, ARM_L, ARM_R, LEG_L, LEG_R, COUNT }
const NAMES: PackedStringArray = ["SENSORES", "NÚCLEO", "BRAZO IZQ", "BRAZO DER", "PIERNA IZQ", "PIERNA DER"]
## Parte de la vida máxima que aguanta cada zona.
const TOUGHNESS: Array[float] = [0.24, 0.6, 0.3, 0.3, 0.34, 0.34]
## Pivotes de los que cuelgan las placas de cada zona, en el orden en que saltan.
const PLATES: Array = [["Neck"], ["Spine", "Pelvis"], ["Shoulder_L", "Elbow_L"], ["Shoulder_R", "Elbow_R"], ["Knee_L", "Hip_L"], ["Knee_R", "Hip_R"]]
const PLATE_AT: Array[float] = [0.45, 0.85]
const FX_POINT: Array[StringName] = [&"Neck", &"Spine", &"Elbow_L", &"Elbow_R", &"Knee_L", &"Knee_R"]

var m: MechaController
var level: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var _plates: Array = [[], [], [], [], [], []]
var _dropped: Array[int] = [0, 0, 0, 0, 0, 0]
var _fx_t: float = 0.0
var _ratio: float = 1.0
var _rng := RandomNumberGenerator.new()

func setup(mecha: MechaController) -> void:
	m = mecha
	name = "Zones"
	_rng.seed = 4177
	m.health_changed.connect(_on_health)

## Tras cambiar el modelo: placas nuevas y zonas sanas.
func bind() -> void:
	for z: int in COUNT:
		level[z] = 0.0
		_dropped[z] = 0
		var list: Array[Node3D] = []
		for pn: String in PLATES[z]:
			var piv: Node3D = m.get_pivot(StringName(pn))
			if piv == null:
				continue
			for c: Node in piv.get_children():
				if String(c.name).begins_with("Model_"):
					for p: Node in c.find_children("Plate_*", "MeshInstance3D", true, false):
						list.append(p as Node3D)
		_plates[z] = list
	_ratio = m.health / maxf(m.max_health, 1.0)
	_push()

## Cambio de robot en combate: el modelo nuevo llega con el daño del anterior y sin las placas perdidas.
func restore(wear: Array[float]) -> void:
	for z: int in COUNT:
		level[z] = wear[z]
		for i: int in PLATE_AT.size():
			if level[z] >= PLATE_AT[i]:
				_dropped[z] = i + 1
				if i < _plates[z].size():
					(_plates[z][i] as Node3D).visible = false
		zone_changed.emit(z, level[z])
	_push()
	_refresh_stats()

func is_broken(z: int) -> bool:
	return level[z] >= 1.0

func broken_count() -> int:
	var n: int = 0
	for z: int in COUNT:
		n += int(is_broken(z))
	return n

## Cojera −1..1 por lado (MechaPose): x = izquierda, y = derecha.
func limp() -> Vector2:
	return Vector2(smoothstep(0.6, 1.0, level[LEG_L]), smoothstep(0.6, 1.0, level[LEG_R]))

func arm_slack(i: int) -> float:
	return smoothstep(0.75, 1.0, level[ARM_L if i == 0 else ARM_R])

# ---------------------------------------------------------------- golpe
func hit(amount: float, point: Vector3, source: Vector3, heavy: bool) -> void:
	var z: int = _pick(point, source)
	var before: float = level[z]
	level[z] = minf(level[z] + amount / maxf(m.max_health * TOUGHNESS[z], 1.0), 1.0)
	var out: Vector3 = source - m.global_position
	out.y = 0.0
	out = out.normalized() if out.length() > 0.1 else -m.global_basis.z
	var pos: Vector3 = _point(z) + out * 0.9
	if heavy or amount > m.max_health * 0.02:
		FX.metal_sparks(pos, out, 1.0 if heavy else 0.55)
	for i: int in PLATE_AT.size():
		if before < PLATE_AT[i] and level[z] >= PLATE_AT[i]:
			_drop_plate(z, out)
	if before < 1.0 and level[z] >= 1.0:
		_break(z, pos, out)
	_push()
	zone_changed.emit(z, level[z])

## Zona alcanzada. Los zombis golpean "al centro": ahí decide el lado de donde vienen.
func _pick(point: Vector3, source: Vector3) -> int:
	var h: float = m.chassis.height if m.chassis != null else 8.0
	var lp: Vector3 = m.global_basis.orthonormalized().inverse() * (point - m.global_position)
	var centered: bool = Vector2(lp.x, lp.z).length() < 0.35
	if centered:
		var ls: Vector3 = m.global_basis.orthonormalized().inverse() * (source - m.global_position)
		var side: float = ls.normalized().x + _rng.randf_range(-0.45, 0.45)
		var r: float = _rng.randf()
		# Cuerpo a cuerpo desde el suelo: sobre todo piernas; desde arriba o lejos, torso y cabeza.
		if source.y - m.global_position.y < h * 0.4 and r < 0.5:
			return LEG_L if side < 0.0 else LEG_R
		if r < 0.8:
			return ARM_L if side < -0.35 else (ARM_R if side > 0.35 else TORSO)
		return TORSO if r < 0.93 else HEAD
	var y: float = lp.y / h
	if y > 0.82 and absf(lp.x) < h * 0.12:
		return HEAD
	if y < 0.45:
		return LEG_L if lp.x < 0.0 else LEG_R
	if absf(lp.x) > h * 0.16:
		return ARM_L if lp.x < 0.0 else ARM_R
	return TORSO

func _point(z: int) -> Vector3:
	var p: Node3D = m.get_pivot(FX_POINT[z])
	if p == null or not p.is_inside_tree():
		return m.global_position + Vector3.UP * 4.0
	return p.global_position + (Vector3.UP * 1.2 if z == TORSO else Vector3.ZERO)

func _break(z: int, pos: Vector3, out: Vector3) -> void:
	FX.hit_flash(pos, 5.0, Color(1.0, 0.55, 0.2), 0.25)
	FX.metal_sparks(pos, out, 1.6)
	FX.smoke(pos, 1.8)
	if not m.is_ai:
		GameFeelManager.add_trauma(0.45, pos, false)
	m.play_sfx(&"SFX_ImpactMetal", 0.05, 4.0, 0.6)
	zone_broken.emit(z)
	_refresh_stats.call_deferred()

func _refresh_stats() -> void:
	if is_instance_valid(m) and m.is_inside_tree():
		m.rebuild_modifiers()

## Penalizaciones de las zonas rotas.
func contribute(stats: StatBlock) -> void:
	if is_broken(HEAD):
		stats.add_modifier(&"soft_lock_range", -0.35, true)
		stats.add_modifier(&"soft_lock_cone_deg", -0.35, true)
	if is_broken(TORSO):
		stats.add_modifier(&"energy_regen", -0.25, true)
	if is_broken(ARM_R):
		stats.add_modifier(&"primary_spread_deg", 2.0, true)
	if is_broken(ARM_L):
		stats.add_modifier(&"secondary_cooldown_mult", 0.35, true)
	for z: int in [LEG_L, LEG_R]:
		if is_broken(z):
			stats.add_modifier(&"walk_speed", -0.12, true)
			stats.add_modifier(&"boost_distance", -0.14, true)

# ---------------------------------------------------------------- placas
func _drop_plate(z: int, out: Vector3) -> void:
	var list: Array = _plates[z]
	var pos: Vector3 = _point(z)
	if _dropped[z] < list.size():
		var p := list[_dropped[z]] as MeshInstance3D
		if is_instance_valid(p):
			if p.is_visible_in_tree():
				PlateDebris.launch(p, m, out)
			else:
				PlateDebris.launch_scrap(pos, m, out)  # en caza: salta chatarra y falta al volver a robot
			p.visible = false
	else:
		PlateDebris.launch_scrap(pos, m, out)
	_dropped[z] += 1
	FX.metal_sparks(pos, out, 1.2)

func repair(amount: float) -> void:
	var was: int = broken_count()
	var any: bool = false
	for z: int in COUNT:
		if level[z] <= 0.0:
			continue
		any = true
		level[z] = maxf(level[z] - amount, 0.0)
		var list: Array = _plates[z]
		for i: int in mini(_dropped[z], PLATE_AT.size()):
			if level[z] < PLATE_AT[i] - 0.1:
				for k: int in range(i, list.size()):
					if is_instance_valid(list[k]):
						(list[k] as Node3D).visible = true
				_dropped[z] = i
				break
		zone_changed.emit(z, level[z])
	if any:
		_push()
	if broken_count() != was:
		_refresh_stats.call_deferred()

func _on_health(current: float, maximum: float) -> void:
	var r: float = current / maxf(maximum, 1.0)
	if r > _ratio + 0.001:
		repair((r - _ratio) * 1.6)
	_ratio = r

func _push() -> void:
	var a := PackedFloat32Array(level)
	for mat: ShaderMaterial in m.hull_materials():
		mat.set_shader_parameter(&"zone_damage", a)

# ---------------------------------------------------------------- chispas y humo continuos
func _physics_process(delta: float) -> void:
	_fx_t -= delta
	if _fx_t > 0.0 or m == null or not m.alive or not m.visual.visible:
		return
	_fx_t = _rng.randf_range(0.18, 0.5)
	var z: int = _rng.randi() % COUNT
	if level[z] < 0.7:
		return
	var pos: Vector3 = _point(z)
	if level[z] >= 1.0 and _rng.randf() < 0.45:
		FX.damage_smoke(pos)
	else:
		FX.metal_sparks(pos, Vector3(_rng.randf_range(-1, 1), 0.4, _rng.randf_range(-1, 1)).normalized(), 0.3)
