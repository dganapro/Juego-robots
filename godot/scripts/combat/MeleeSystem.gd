class_name MeleeSystem
extends Node3D
## Espada del mecha: hoja visible, estela, detección de golpes en arco y los
## golpes especiales de cada chasis. El estado MeleeAttack decide CUÁNDO; este
## sistema resuelve QUÉ golpea y con qué fuerza. Los datos vienen de MeleeData.
##   GV-3     → Barrena: embestida giratoria invulnerable que atraviesa la horda.
##   SR-5     → Descarga estática: onda 360° que aturde y borra proyectiles.
##   TITÁN-V  → Onda de tajo: corte de energía que viaja 70 m.
##   TITÁN-01 → Sobrecarga: carga con frente invulnerable, tajo 360° y sobrecalentamiento.

signal special_changed(ready_ratio: float)
signal combo_changed(index: int)
signal swing_hit(target: Node3D, damage: float)
## Cualquier impacto cuerpo a cuerpo (para el contador de combo y la barra de Burst).
signal hit_landed(target: Node3D, damage: float, broke: bool)
## Carga del golpe pesado: ratio 0..1 y nivel (−1 = terminó).
signal charge_changed(ratio: float, level: int)
## Inicio de cada golpe ya resuelto ("combo", "heavy", "launcher", "finisher",
## "aerial", "plunge", "charged", "special"). Lo usan las métricas de partida.
signal attack_started(label: String)
## Kage-Pyro: la fusión ígnea de la hoja se encendió/apagó.
signal fusion_changed(active: bool)
## E17 · La carga de la habilidad cambió de nivel (0..3).
signal skill_level_changed(level: int)
## Uso de habilidades de chasis para métricas: "fusion", "infierno", "quemadura" (valor = daño)…
signal ability_event(kind: StringName, value: float)

## Multiplicadores (los ajustan las mejoras vía StatBlock).
@export var melee_damage_mult: float = 1.0
@export var melee_reach_mult: float = 1.0
@export var special_cooldown_mult: float = 1.0
## Pasiva de piezas "Vibro Edge"/"Rompedor": multiplica el daño de ruptura.
@export var break_mult: float = 1.0
# E17 · Carga de la habilidad: encadenar golpes DISTINTOS y arrancar partes la sube hasta 3 niveles.
## Cada nivel suma daño y alcance al especial; usarlo la gasta. Sin pegar unos segundos, se pierde.
const SKILL_MAX: float = 3.0
const SKILL_REPEAT: float = 0.10     # repetir el mismo tipo de golpe
const SKILL_VARIETY: float = 0.34    # cambiar de tipo dentro de la cadena
const SKILL_PART: float = 0.40
const SKILL_KEEP_S: float = 5.0
const SKILL_DECAY: float = 0.4       # por segundo, pasado SKILL_KEEP_S
const SKILL_DAMAGE: float = 0.25     # por nivel
const SKILL_REACH: float = 0.08
const SKILL_CD_HIT: float = 0.30     # segundos que cada golpe le quita a la recarga
const SKILL_CD_PART: float = 1.0
var skill_charge: float = 0.0
## Nivel gastado por el último especial (rótulo y pruebas).
var spent_level: int = 0
var _skill_kind: String = ""
var _skill_t: float = 0.0
var _skill_mult: float = 1.0
var _skill_reach: float = 1.0

@export var overheat_time: float = 3.0
@export var sheathe_delay: float = 0.8
## Espada y escudo en las manos (Loadout): la hoja queda siempre a la vista.
var keep_drawn: bool = false:
	set(v):
		keep_drawn = v
		if v:
			_draw_blades()
		elif _sheathe_t <= 0.0:
			_sheathe_t = 0.05

var data: MeleeData
## Último tipo de golpe resuelto ("combo", "launcher", "finisher", "aerial", "plunge", "charged"…).
var last_label: String = ""
var special_cooldown: float = 0.0
var overheated: float = 0.0

var _mecha: MechaController
var _last_index: int = -1
## El combo volvió a empezar sin pausa (TITÁN-01 solo tiene 2 ligeros: el 3.º ya es otra vuelta).
var _looped: bool = false
var _combo_timer: float = 0.0
var _hit_this_swing: Dictionary = {}
var _contact_this_swing: bool = false
var _sheathe_t: float = 0.0
var _blade_root: Node3D
var _blade_tip: Node3D
var _trail: MeshInstance3D
var _trail_mesh: ImmediateMesh
var _trail_points: Array[PackedVector3Array] = []
var _trail_active: bool = false
var _trail_color: Color = Color.WHITE
var _blade_root_r: Node3D
var _charge_mult: float = 1.0
var _air_index: int = -1
var _chain_hits: int = 0
var _chain_t: float = 0.0
var _air_timer: float = 0.0
# Consultas de física reutilizadas (sin asignar memoria por tick).
var _sphere: SphereShape3D = SphereShape3D.new()
var _query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
var _results: Array[Dictionary] = []

const TRAIL_SEGMENTS: int = 16
## Con interpolación angular la estela admite más segmentos (giros rápidos).
const TRAIL_MAX_POINTS: int = 28
## Ángulo máximo entre muestras de la estela: en giros a 60+ FPS el corte cargado
## avanzaba ~70° por frame y la tira se dibujaba como un plano cuadrado.
const TRAIL_MAX_STEP_DEG: float = 14.0
## Desde qué fracción de la hoja empieza la estela (0 = desde la empuñadura).
const TRAIL_INNER: float = 0.45
## Último hit-stop aplicado por un golpe (lectura de pruebas y depuración).
var last_hitstop: float = 0.0

# --- Kage-Pyro: FUSIÓN ÍGNEA (Transformar) e INFIERNO CARMESÍ (especial) ---
const FUSION_DAMAGE: float = 1.35
const FUSION_BREAK: float = 1.6
const FUSION_REACH: float = 1.15
const FUSION_HEAT_PER_HIT: float = 4.0
const FUSION_HEAT_PER_SEC: float = 5.0
const FUSION_COLOR: Color = Color(1.0, 0.42, 0.1)
const INFERNO_HEAT: float = 18.0
var fusion_active: bool = false
var fusion_time: float = 0.0
var _blade_mesh: MeshInstance3D
## Katana que forma parte del modelo (Kage-Pyro): siempre desenvainada, en la mano derecha.
var _held: bool = false
var _blade_mesh_r: MeshInstance3D
var _inferno_active: bool = false

# --- M-9: MODO BERSERKER (especial) ---
const BERSERK_TIME: float = 6.0
const BERSERK_SPEED: float = 1.4        # velocidad de ataque
const BERSERK_PUSH: float = 1.35        # empuje
const BERSERK_DAMAGE: float = 1.15
const BERSERK_HEAT_START: float = 12.0
const BERSERK_HEAT_PER_SEC: float = 4.0
const BERSERK_COOL_TIME: float = 2.5    # contrapeso al terminar
const BERSERK_COOL_HEAT: float = 25.0
const BERSERK_COOL_SPEED: float = 0.8
var berserk_time: float = 0.0
var berserk_cooldown: float = 0.0
var _vents: Array[Node3D] = []
var _vent_fx: Array[Node3D] = []
var _vent_t: float = 0.0

func _ready() -> void:
	_mecha = get_parent() as MechaController
	_mecha.chassis_changed.connect(_on_chassis_changed)
	GameFeelManager.part_broken.connect(_on_part_broken)
	_trail_mesh = ImmediateMesh.new()
	_trail = MeshInstance3D.new()
	_trail.name = "BladeTrail"
	_trail.mesh = _trail_mesh
	_trail.top_level = true
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_trail.material_override = mat
	add_child(_trail)
	_query.shape = _sphere
	_query.collision_mask = CollisionLayers.ENEMIES
	# El mecha se inicializa después que sus hijos: enlazar cuando esté listo.
	_mecha.ready.connect(func() -> void:
		if data == null:
			_on_chassis_changed(_mecha.chassis), CONNECT_ONE_SHOT)

func skill_level() -> int:
	return int(skill_charge + 0.001)

func _set_skill(v: float) -> void:
	var before: int = skill_level()
	skill_charge = clampf(v, 0.0, SKILL_MAX)
	var now: int = skill_level()
	if now == before:
		return
	skill_level_changed.emit(now)
	if now > before and not _mecha.is_ai:
		_mecha.play_sfx(&"SFX_Charge", 0.02, -6.0, 1.0 + 0.2 * float(now))
		FX.charge_flash(_mecha.global_position + Vector3.UP * _mecha.chassis.height * 0.6, data.blade_color, now - 1)

## Un ataque del jugador conectó. kind = tipo de golpe ("combo", "launcher", "shot", "cannon", "salvo"…).
func note_attack(kind: String) -> void:
	if kind == "special" or data == null:
		return
	var chained: bool = _skill_t > 0.0 and _skill_kind != ""
	_set_skill(skill_charge + (SKILL_VARIETY if chained and kind != _skill_kind else (0.02 if kind == "shot" else SKILL_REPEAT)))
	_skill_kind = kind
	_skill_t = SKILL_KEEP_S
	if special_cooldown > 0.0:
		special_cooldown = maxf(special_cooldown - (SKILL_CD_HIT if kind != "shot" else 0.03), 0.0)
		special_changed.emit(1.0 - special_cooldown / maxf(data.special_cooldown * special_cooldown_mult, 0.01))

func _on_part_broken(_pos: Vector3, big: bool) -> void:
	if _mecha.is_ai or not _mecha.is_in_group(&"player"):
		return
	_set_skill(skill_charge + SKILL_PART * (1.0 if big else 0.5))
	_skill_t = SKILL_KEEP_S
	special_cooldown = maxf(special_cooldown - SKILL_CD_PART * (1.0 if big else 0.4), 0.0)
	_mecha.add_burst(3.0 if big else 1.0)

func _on_chassis_changed(chassis: ChassisData) -> void:
	_set_skill(0.0)
	_skill_mult = 1.0
	_skill_reach = 1.0
	if fusion_active:
		set_fusion(false)
	inferno_end()
	if berserk_time > 0.0 or berserk_cooldown > 0.0:
		berserk_time = 0.0
		berserk_cooldown = 0.0
		_mecha.move_speed_multiplier = 1.0
	data = chassis.melee if chassis != null and chassis.melee != null else _default_data()
	_last_index = -1
	_combo_timer = 0.0
	special_cooldown = 0.0
	_build_blade()
	special_changed.emit(1.0)

func _physics_process(delta: float) -> void:
	_combo_timer = maxf(_combo_timer - delta, 0.0)
	bite = move_toward(bite, 0.0, BITE_DECAY * delta)
	_air_timer = maxf(_air_timer - delta, 0.0)
	if _skill_t > 0.0:
		_skill_t -= delta
	elif skill_charge > 0.0:
		_set_skill(skill_charge - SKILL_DECAY * delta)
	if not _mecha.alive and skill_charge > 0.0:
		_set_skill(0.0)
	if _chain_t > 0.0:
		_chain_t -= delta
		if _chain_t <= 0.0:
			_chain_hits = 0
	if _mecha.is_on_floor():
		_air_index = -1
	if special_cooldown > 0.0:
		special_cooldown = maxf(special_cooldown - delta, 0.0)
		special_changed.emit(1.0 - special_cooldown / maxf(data.special_cooldown * special_cooldown_mult, 0.01))
	if berserk_time > 0.0:
		berserk_time -= delta
		var wb := _weapons()
		if wb != null:
			wb.add_heat(BERSERK_HEAT_PER_SEC * delta)
		_vent_t -= delta
		if _vent_t <= 0.0:
			_vent_t = 0.15
			for v: Node3D in _vent_fx:
				if is_instance_valid(v):
					FX.impact(v.global_position, -v.global_basis.z, Color(1.0, 0.6, 0.2), false)
		if berserk_time <= 0.0:
			_end_berserk()
	elif berserk_cooldown > 0.0:
		berserk_cooldown -= delta
		if berserk_cooldown <= 0.0:
			_mecha.move_speed_multiplier = 1.0
	if fusion_active:
		fusion_time += delta
		var w := _weapons()
		if w != null:
			w.add_heat(FUSION_HEAT_PER_SEC * delta)
			if w.overheated:
				set_fusion(false)   # sobrecalentado: la hoja se apaga sola
	if overheated > 0.0:
		overheated -= delta
		if overheated <= 0.0:
			_mecha.damage_taken_multiplier = 1.0
			_mecha.move_speed_multiplier = 1.0
	if _sheathe_t > 0.0:
		_sheathe_t -= delta
		if _sheathe_t <= 0.0 and _blade_root != null and not fusion_active and not _held and not keep_drawn:
			_blade_root.visible = false
			if _blade_root_r != null:
				_blade_root_r.visible = false
	_update_trail()

# =====================================================================
# Consultas para los estados
# =====================================================================
func can_attack() -> bool:
	return data != null and not data.combo.is_empty() and _mecha.alive

func can_special() -> bool:
	return data != null and data.special_step != null and special_cooldown <= 0.0 \
		and _mecha.energy >= data.special_energy and _mecha.alive

## Cierre de una cadena aérea: vale desde el primer contacto de la hoja, no solo para la explosión.
func boost_swing(k: float) -> void:
	_charge_mult *= k

## Adelanta la recarga de la habilidad en una fracción de su total (combo aéreo).
func speed_up_special(fraction: float) -> void:
	if data == null or special_cooldown <= 0.0:
		return
	var total: float = maxf(data.special_cooldown * special_cooldown_mult, 0.01)
	special_cooldown = maxf(special_cooldown - total * fraction, 0.0)
	special_changed.emit(1.0 - special_cooldown / total)

func next_combo_index() -> int:
	if _combo_timer > 0.0 and _last_index + 1 < data.combo.size():
		return _last_index + 1
	return 0

func combo_step(index: int) -> MeleeStep:
	return data.combo[clampi(index, 0, data.combo.size() - 1)]

func reach(step: MeleeStep) -> float:
	return step.reach * melee_reach_mult * _skill_reach * (FUSION_REACH if fusion_active else 1.0)

# =====================================================================
# Kage-Pyro · Fusión ígnea
# =====================================================================
func _draw_blades() -> void:
	for b: Node3D in [_blade_root, _blade_root_r]:
		if b != null and is_instance_valid(b):
			b.visible = true

func has_fusion() -> bool:
	return _mecha.chassis != null and _mecha.chassis.fusion_blade

func _weapons() -> WeaponSystem:
	return _mecha.get_node_or_null("WeaponSystem") as WeaponSystem

## Alterna la fusión. No se enciende sobrecalentado. Devuelve el estado final.
func toggle_fusion() -> bool:
	set_fusion(not fusion_active)
	return fusion_active

func set_fusion(on: bool) -> void:
	if on and (not has_fusion() or not _mecha.alive):
		return
	var w := _weapons()
	if on and w != null and w.overheated:
		return
	if on == fusion_active:
		return
	fusion_active = on
	_apply_blade_look()
	if on:
		if _blade_root != null:
			_blade_root.visible = true
			_sheathe_t = sheathe_delay * 2.0
		FX.charge_flash(_blade_tip.global_position if _blade_tip != null else _mecha.global_position, FUSION_COLOR, 1)
		_mecha.play_sfx(&"SFX_Special", 0.05, -4.0, 1.3)
		ability_event.emit(&"fusion", 1.0)
	fusion_changed.emit(on)

## Hoja de acero ↔ hoja incandescente (materiales compartidos, sin luces).
func _apply_blade_look() -> void:
	if data == null:
		return
	var mat: StandardMaterial3D = _blade_material(true, FUSION_COLOR, 6.5) if (fusion_active or berserk_time > 0.0) \
		else _blade_material(data.energy_blade, data.blade_color, data.blade_energy)
	for b: MeshInstance3D in [_blade_mesh, _blade_mesh_r]:
		if b != null and is_instance_valid(b):
			b.material_override = mat
	if _held and is_instance_valid(_blade_root):
		KageKit.set_blade_fusion(_blade_root, fusion_active)
	_trail_color = FUSION_COLOR.lerp(Color(1.0, 0.9, 0.5), 0.2) if fusion_active else data.blade_color

# =====================================================================
# Kage-Pyro · Infierno carmesí (rastro de fuego)
# =====================================================================
func inferno_begin() -> void:
	_inferno_active = true
	var w := _weapons()
	if w != null:
		w.add_heat(INFERNO_HEAT)
	var trail := FireTrail.for_mecha(_mecha)
	trail.set_color(_mecha.chassis.color_flame if _mecha.chassis else FUSION_COLOR)
	trail.burn_damage = 10.0 * melee_damage_mult * (FUSION_DAMAGE if fusion_active else 1.0)
	if not trail.burned.is_connected(_on_burned):
		trail.burned.connect(_on_burned)
	ability_event.emit(&"infierno", 1.0)

func inferno_tick() -> void:
	if not _inferno_active:
		return
	var p: Vector3 = _mecha.global_position
	FireTrail.for_mecha(_mecha).drop(p)
	FX.ribbon_feed(self, 0, p + Vector3.UP * 0.15, 3.2, _mecha.chassis.color_flame if _mecha.chassis else FUSION_COLOR, true)

func inferno_end() -> void:
	if not _inferno_active:
		return
	_inferno_active = false
	FX.ribbon_release(self)

# =====================================================================
# M-9 · Modo Berserker
# =====================================================================
func is_berserk() -> bool:
	return berserk_time > 0.0

## Multiplicador de velocidad de los golpes (lo aplica MeleeAttack).
func attack_speed() -> float:
	return BERSERK_SPEED if berserk_time > 0.0 else 1.0

func berserk_begin() -> void:
	if berserk_time > 0.0:
		return
	berserk_time = BERSERK_TIME + float(spent_level)   # E17: un segundo más por nivel de carga
	berserk_cooldown = 0.0
	_mecha.move_speed_multiplier = 1.0
	var w := _weapons()
	if w != null:
		w.add_heat(BERSERK_HEAT_START)
	_find_vents()
	for v: Node3D in _vents:
		v.visible = true
	_apply_blade_look()
	_mecha.camera_rig.add_trauma(0.3)
	_mecha.play_sfx(&"SFX_Special", 0.04, -2.0, 0.8)
	ability_event.emit(&"berserker", 1.0)

## Fin de la furia: golpe de calor y unos segundos más lento (contrapeso).
func _end_berserk() -> void:
	berserk_time = 0.0
	berserk_cooldown = BERSERK_COOL_TIME
	_mecha.move_speed_multiplier = BERSERK_COOL_SPEED
	var w := _weapons()
	if w != null:
		w.add_heat(BERSERK_COOL_HEAT)
	for v: Node3D in _vents:
		if is_instance_valid(v):
			v.visible = false
	_apply_blade_look()
	FX.dust(_mecha.global_position, 1.2)

func _find_vents() -> void:
	_vents.clear()
	_vent_fx.clear()
	for n: Node in _mecha.visual.find_children("BerserkVent_*", "Node3D", true, false):
		_vents.append(n as Node3D)
	for n: Node in _mecha.visual.find_children("VentFX_*", "Node3D", true, false):
		_vent_fx.append(n as Node3D)

func _on_burned(_t: Node3D, dmg: float) -> void:
	ability_event.emit(&"quemadura", dmg)

## true si el golpe actual ya conectó (permite cancelar antes: GB4 premia acertar).
func had_contact() -> bool:
	return _contact_this_swing

func can_heavy() -> bool:
	return data != null and _mecha.alive and (data.heavy_step != null or data.charged_step != null)

## Índice del último golpe ligero completado (-1 si la ventana de combo expiró).
func combo_context() -> int:
	return _last_index if _combo_timer > 0.0 else -1

## Resuelve QUÉ golpe corresponde según el tipo de entrada y el contexto (GB4).
##   kind: &"combo" | &"heavy" | &"aerial" | &"charged" | &"plunge" | &"special"
## Devuelve [step, etiqueta] (la etiqueta se usa en el HUD y las pruebas).
func resolve(kind: StringName, index: int = 0) -> Array:
	match kind:
		&"special":
			return [data.special_step, "special"]
		&"aerial":
			if data.aerial_combo.is_empty():
				return [combo_step(index), "combo"]
			return [data.aerial_combo[clampi(index, 0, data.aerial_combo.size() - 1)], "aerial"]
		&"plunge":
			return [data.plunge_step if data.plunge_step != null else data.heavy_step, "plunge"]
		&"charged":
			return [data.charged_step if data.charged_step != null else data.heavy_step, "charged"]
		&"heavy":
			var ctx: int = combo_context()
			# Tercer ligero seguido → remate, también en combos de solo 2 golpes.
			var third: bool = ctx >= 2 or (ctx >= 0 and _looped and ctx + data.combo.size() >= 2 and data.combo.size() < 3)
			if third and data.finisher_step != null:
				return [data.finisher_step, "finisher"]
			if ctx >= 0 and data.launcher_step != null:
				return [data.launcher_step, "launcher"]
			return [data.heavy_step if data.heavy_step != null else combo_step(0), "heavy"]
	return [combo_step(index), "combo"]

func next_aerial_index() -> int:
	if _air_timer > 0.0 and _air_index + 1 < data.aerial_combo.size():
		return _air_index + 1
	return 0

# =====================================================================
# Ciclo de un golpe
# =====================================================================
func begin_swing(step: MeleeStep, index: int, special: bool, charge_level: int = 0) -> void:
	if index <= 0:
		_looped = index == 0 and not special and _combo_timer > 0.0 and _last_index == data.combo.size() - 1
	_charge_mult = data.charge_damage[clampi(charge_level, 0, data.charge_damage.size() - 1)] if charge_level > 0 else 1.0
	_skill_mult = 1.0
	_skill_reach = 1.0
	if special:
		spent_level = skill_level()
		_skill_mult = 1.0 + SKILL_DAMAGE * float(spent_level)
		_skill_reach = 1.0 + SKILL_REACH * float(spent_level)
		_set_skill(0.0)
		_skill_kind = ""
	_hit_this_swing.clear()
	_contact_this_swing = false
	if _blade_root != null:
		_blade_root.visible = true
	if _blade_root_r != null:
		_blade_root_r.visible = true
	_sheathe_t = 0.0
	_trail_points.clear()
	_trail_active = false
	if special:
		_mecha.spend_energy(data.special_energy)
		special_cooldown = data.special_cooldown * special_cooldown_mult
		special_changed.emit(0.0)
		_mecha.play_sfx(&"SFX_Special", 0.03)
	else:
		combo_changed.emit(index)
	_mecha.play_sfx(&"SFX_SwordSwing", 0.08, 0.0, 1.15 if step.damage < 60.0 else (0.75 if step.heavy else 0.9))

## Llamado cada tick mientras el golpe está activo.
func update_active(step: MeleeStep, special: bool, first_tick: bool) -> void:
	_trail_active = true
	if special:
		match data.special:
			MeleeData.Special.STATIC_BURST:
				if first_tick:
					_static_burst(step)
				return
			MeleeData.Special.SLASH_WAVE:
				if first_tick:
					_slash_wave(step, reach(step))
				return
	if first_tick and step.wave_distance > 0.0:
		_slash_wave(step, step.wave_distance)
	if first_tick and step.aoe_radius > 0.0 and step.plunge_speed <= 0.0:
		var fwd: Vector3 = _flat_forward()
		area_hit(step, _mecha.global_position + fwd * step.aoe_radius * 0.5, step.aoe_radius)
	_sweep(step, special)

## Golpe en área (remates, picados, explosiones de carga). Respeta un golpe por enemigo.
func area_hit(step: MeleeStep, center: Vector3, radius: float) -> int:
	_sphere.radius = radius
	_query.transform = Transform3D(Basis.IDENTITY, center + Vector3.UP * 2.0)
	_query.exclude = [_mecha.get_rid()]
	var n: int = 0
	for res: Dictionary in get_world_3d().direct_space_state.intersect_shape(_query, 64):
		var body := res.collider as Node3D
		if body == null or _hit_this_swing.has(body.get_instance_id()) or not body.has_method(&"take_damage"):
			continue
		_hit_this_swing[body.get_instance_id()] = true
		var to: Vector3 = body.global_position - center
		to.y = 0.0
		_apply_hit(body, step, to.normalized() if to.length() > 0.01 else _flat_forward())
		n += 1
	FX.shockwave(center + Vector3.UP * 0.4, radius, data.blade_color)
	FX.dust(center, 1.4)
	return n

## Impacto del picado al tocar suelo.
func plunge_impact(step: MeleeStep) -> void:
	var r: float = maxf(step.aoe_radius, 8.0)
	# E16: cerrar una cadena aérea pega más, llega más lejos y se nota.
	var k: float = _mecha.air_chain.take_finish() if _mecha.air_chain != null else 1.0
	if k > 1.0:
		r *= 1.0 + (k - 1.0) * 0.4
		FX.shock_dome(_mecha.global_position + Vector3.UP * 0.5, r * 1.7)
		CombatFX.smoke_column(_mecha.global_position + Vector3.UP * 0.5, r * 0.8, false)
		FX.ground_crack(_mecha.global_position, r * 0.9)
	area_hit(step, _mecha.global_position, r)
	GameFeelManager.hit_stop(step.hitstop)
	_mecha.camera_rig.add_trauma(step.trauma)
	_mecha.play_sfx(&"SFX_FireHeavy", 0.05, 0.0, 0.7)

func _flat_forward() -> Vector3:
	var f: Vector3 = -_mecha.global_basis.z
	f.y = 0.0
	return f.normalized() if f.length() > 0.01 else Vector3.FORWARD

func end_aerial(index: int) -> void:
	_air_index = index
	_air_timer = data.combo_window + 0.15

func end_swing(step_index: int, completed: bool) -> void:
	_trail_active = false
	_sheathe_t = sheathe_delay
	if completed and step_index >= 0:
		_last_index = step_index
		_combo_timer = data.combo_window
	elif not completed:
		_combo_timer = 0.0

## Sobrecalentamiento de la Sobrecarga (TITÁN-01): lento y vulnerable.
func begin_overheat() -> void:
	overheated = overheat_time
	_mecha.damage_taken_multiplier = 1.5
	_mecha.move_speed_multiplier = 0.5

# =====================================================================
# Detección de golpes
# =====================================================================
func _sweep(step: MeleeStep, special: bool) -> void:
	var r: float = reach(step)
	var center: Vector3 = _mecha.global_position + Vector3.UP * (_mecha.chassis.height * 0.45 if _mecha.chassis else 3.6)
	var forward: Vector3 = _flat_forward()
	_sphere.radius = r
	_query.transform = Transform3D(Basis.IDENTITY, center + forward * r * 0.35)
	_query.exclude = [_mecha.get_rid()]
	_results = get_world_3d().direct_space_state.intersect_shape(_query, 48)
	for res: Dictionary in _results:
		var body := res.collider as Node3D
		if body == null or _hit_this_swing.has(body.get_instance_id()) or not body.has_method(&"take_damage"):
			continue
		var to: Vector3 = body.global_position - _mecha.global_position
		to.y = 0.0
		if step.arc_deg < 359.0 and to.length() > 1.0 and rad_to_deg(forward.angle_to(to.normalized())) > step.arc_deg * 0.5:
			continue
		_hit_this_swing[body.get_instance_id()] = true
		_apply_hit(body, step, to.normalized() if to.length() > 0.01 else forward)

func _apply_hit(body: Node3D, step: MeleeStep, dir: Vector3) -> void:
	var affinity: float = _mecha.chassis.melee_affinity if _mecha.chassis else 1.0
	var fuse: float = (FUSION_DAMAGE if fusion_active else 1.0) * (BERSERK_DAMAGE if berserk_time > 0.0 else 1.0)
	var berserk_push: float = BERSERK_PUSH if berserk_time > 0.0 else 1.0
	var dmg: float = step.damage * melee_damage_mult * affinity * _charge_mult * fuse * _skill_mult
	var hit_pos: Vector3 = body.global_position + Vector3.UP * minf(4.0, _mecha.chassis.height * 0.5 if _mecha.chassis else 4.0)
	if body.has_method(&"get_aim_point"):
		hit_pos = body.call(&"get_aim_point")
	var push: Vector3 = (dir + Vector3.UP * 0.25).normalized() * step.knockback * berserk_push
	# Peso del mecha: el coloso arrastra más; el ágil corta y sigue. No cambia la altura.
	push = Vector3(push.x * heft(0.45), push.y, push.z * heft(0.45))
	if step.launch != 0.0:
		push = dir * step.knockback * 0.25 * berserk_push
		push.y = step.launch
	var broke: bool = false
	var surface: FX.Surface = FX.surface_of(body)   # antes del daño: el golpe puede arrancar la placa
	var bite_pos: Vector3 = contact_point(body, hit_pos)
	if body is Zombie:
		var z := body as Zombie
		var was_broken: bool = z.is_broken()
		z.take_damage(dmg, hit_pos, push, step.heavy, _mecha.global_position, step.poise_multiplier,
			step.break_value() * break_mult * _charge_mult * (FUSION_BREAK if fusion_active else 1.0))
		broke = not was_broken and z.is_broken()
		if surface == FX.Surface.FLESH:
			FX.gore(bite_pos, dir, step.heavy)
		_mecha.add_residue(0.035 if step.heavy else 0.015)
	else:
		body.call(&"take_damage", dmg, hit_pos, push, step.heavy, _mecha.global_position, step.poise_multiplier)
	# El corte se ve donde toca la hoja, en el sentido en que venía, y queda al rojo.
	var along: Vector3 = blade_motion(step)
	var face: Vector3 = (_mecha.global_position + Vector3.UP * (bite_pos.y - _mecha.global_position.y) - bite_pos).normalized()
	FX.slash_impact(bite_pos, (along + face * 0.4).normalized(), FUSION_COLOR if fusion_active else data.blade_color, step.heavy)
	if surface == FX.Surface.METAL:
		FX.metal_sparks(bite_pos, along, 1.3 if step.heavy else 0.7)
	FX.hot_cut(body, bite_pos, along, face, target_size(body) * (0.85 if step.heavy else 0.6))
	if fusion_active:
		# Filo fundido: chispas extra y calor por golpe.
		FX.impact(hit_pos, -dir, FUSION_COLOR, step.heavy)
		var w := _weapons()
		if w != null:
			w.add_heat(FUSION_HEAT_PER_HIT)
	swing_hit.emit(body, dmg)
	hit_landed.emit(body, dmg, broke)
	if berserk_time > 0.0:
		ability_event.emit(&"golpe_berserker", 1.0)
	_mecha.add_burst(step.burst_gain * (1.5 if broke else 1.0))
	_chain_hits += 1
	_chain_t = 2.5
	if not _contact_this_swing:
		_contact_this_swing = true
		note_attack(last_label)
		_mecha.play_sfx(&"SFX_MetalCut" if surface == FX.Surface.METAL else &"SFX_SwordHit", 0.08, 0.0,
			(1.0 + minf(_chain_hits, 30) * 0.006) / heft(0.22))
		_brake_on(body, step)
		# Contundencia creciente: el hit-stop y la sacudida suben con la cadena de golpes
		# (tope +35 %). Cada tipo de golpe tiene su perfil (FEEL): el ligero casi no
		# sacude, el remate/cargado congela más y acerca la cámara, el lanzador la eleva.
		var f: Dictionary = feel_for(last_label)
		var chain_k: float = 1.0 + minf(float(_chain_hits) * 0.012, 0.35)
		last_hitstop = step.hitstop * float(f.hitstop) * chain_k * heft(0.35) * clampf(pow(target_mass(body), 0.35), 1.0, 1.4)
		GameFeelManager.hit_stop(last_hitstop)
		_mecha.camera_rig.add_trauma(step.trauma * float(f.trauma) * chain_k * heft(0.35))
		# Empujón de cámara hacia el golpe (lateral según la dirección del blanco).
		var local_dir: Vector3 = _mecha.camera_rig.global_basis.inverse() * dir
		var push_k: float = 1.0 if step.heavy else 0.45
		_mecha.camera_rig.impulse(Vector3(local_dir.x * float(f.side), float(f.up), float(f.fwd)) * push_k)
		if float(f.fov) != 0.0:
			_mecha.camera_rig.fov_kick(float(f.fov))

# --- Contacto: la hoja encuentra resistencia ---
## Cuánto se retrasa la pose del golpe (fracción del golpe): la hoja se clava y sigue.
## Solo se ve: los tiempos, el daño y las cancelaciones no cambian.
var bite: float = 0.0
const BITE_DECAY: float = 1.1

static func target_mass(body: Node3D) -> float:
	if body is BossPart:
		return 3.0
	return clampf((body as Zombie).data.height / 3.6, 0.8, 3.0) if body is Zombie else 1.5

static func target_size(body: Node3D) -> float:
	if body is BossPart:
		return (body as BossPart).radius * 1.8
	return clampf((body as Zombie).body_radius() * 2.4, 1.6, 7.0) if body is Zombie else 3.0

## Punto del cuerpo que toca la hoja: el tramo de hoja más cercano al centro, llevado a la piel.
func contact_point(body: Node3D, center: Vector3) -> Vector3:
	var r: float = target_size(body) * 0.34
	var near: Vector3 = _mecha.global_position
	near.y = center.y
	if _blade_root != null and is_instance_valid(_blade_root) and _blade_tip != null:
		near = Geometry3D.get_closest_point_to_segment(center, _blade_root.global_position, _blade_tip.global_position)
	var off: Vector3 = near - center
	if off.length() <= r:
		off = _mecha.global_position - center   # la hoja ya está dentro: la herida, del lado del mecha
		off.y = 0.0
	off.y = clampf(off.y, -r, r)
	return center + (off.normalized() * r if off.length() > 0.01 else Vector3.ZERO)

## Dirección en que viaja la hoja (de la estela; al empezar, la del barrido del paso).
func blade_motion(step: MeleeStep) -> Vector3:
	var n: int = _trail_points.size()
	if n >= 2:
		var v: Vector3 = _trail_points[n - 1][1] - _trail_points[n - 2][1]
		if v.length() > 0.05:
			return v.normalized()
	var side: Vector3 = _flat_forward().cross(Vector3.UP) * (-1.0 if step.sweep < 0 else 1.0)
	return (side + Vector3.DOWN * (0.9 if step.sweep == 0 else 0.35)).normalized()

## Golpear algo macizo frena la embestida y clava la hoja; el robot pesado casi no lo nota.
func _brake_on(body: Node3D, step: MeleeStep) -> void:
	var k: float = target_mass(body) / maxf(heft(1.0), 0.5)
	bite = clampf(0.05 * k * (1.3 if step.heavy else 1.0), 0.03, 0.16)
	if k > 1.3 and _mecha.is_on_floor():
		var keep: float = clampf(1.0 - 0.3 * (k - 1.0), 0.35, 1.0)
		_mecha.velocity.x *= keep
		_mecha.velocity.z *= keep

## Cuánto pesa el mecha en sus golpes: masa del chasis (GV-3 = 1) elevada a un exponente suave.
func heft(exponent: float) -> float:
	return pow(clampf(_mecha.chassis.mass if _mecha.chassis else 1.0, 0.5, 2.5), exponent)

## Perfil de sensación por tipo de golpe (multiplicadores sobre el MeleeStep).
## hitstop/trauma: × los del paso · side/up/fwd: empujón de cámara · fov: golpe de FOV.
const FEEL: Dictionary = {
	"combo":    {"hitstop": 1.0,  "trauma": 0.55, "side": 0.30, "up": -0.12, "fwd": 0.0,   "fov": 0.0},
	"aerial":   {"hitstop": 0.8,  "trauma": 0.5,  "side": 0.25, "up": 0.10,  "fwd": 0.0,   "fov": 0.0},
	"heavy":    {"hitstop": 1.15, "trauma": 1.0,  "side": 0.40, "up": -0.30, "fwd": -0.25, "fov": -2.0},
	"launcher": {"hitstop": 1.1,  "trauma": 0.85, "side": 0.15, "up": 0.65,  "fwd": 0.0,   "fov": 3.0},
	"finisher": {"hitstop": 1.4,  "trauma": 1.2,  "side": 0.45, "up": -0.35, "fwd": -0.6,  "fov": -4.5},
	"charged":  {"hitstop": 1.45, "trauma": 1.25, "side": 0.20, "up": -0.40, "fwd": -0.7,  "fov": -5.0},
	"plunge":   {"hitstop": 1.25, "trauma": 1.2,  "side": 0.0,  "up": -0.70, "fwd": 0.0,   "fov": -3.0},
	"special":  {"hitstop": 1.0,  "trauma": 1.0,  "side": 0.30, "up": -0.20, "fwd": -0.3,  "fov": -2.0},
}

static func feel_for(label: String) -> Dictionary:
	return FEEL.get(label, FEEL["special"])

# =====================================================================
# Especiales
# =====================================================================
func _static_burst(step: MeleeStep) -> void:
	var r: float = reach(step)
	_hit_this_swing.clear()
	_sphere.radius = r
	_query.transform = Transform3D(Basis.IDENTITY, _mecha.global_position + Vector3.UP * 4.0)
	_query.exclude = [_mecha.get_rid()]
	for res: Dictionary in get_world_3d().direct_space_state.intersect_shape(_query, 64):
		var body := res.collider as Node3D
		if body != null and body.has_method(&"take_damage"):
			var to: Vector3 = body.global_position - _mecha.global_position
			to.y = 0.0
			_apply_hit(body, step, to.normalized() if to.length() > 0.01 else Vector3.FORWARD)
	# Borra proyectiles enemigos dentro del radio (Descarga estática del web).
	for p: Node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		if (p as Node3D).global_position.distance_to(_mecha.global_position) <= r * 1.2:
			FX.impact((p as Node3D).global_position, Vector3.UP, data.blade_color, false)
			p.queue_free()   # evento raro: se libera (Projectile se quita de sus listas en PREDELETE)
	FX.shockwave(_mecha.global_position + Vector3.UP * 1.0, r, data.blade_color)
	GameFeelManager.hit_stop(step.hitstop)
	_mecha.camera_rig.add_trauma(0.4)

func _slash_wave(step: MeleeStep, distance: float) -> void:
	var forward: Vector3 = _flat_forward()
	var dmg: float = step.damage * melee_damage_mult * _charge_mult * _skill_mult * (_mecha.chassis.melee_affinity if _mecha.chassis else 1.0)
	SlashWave.launch(_mecha, _mecha.global_position + Vector3.UP * 4.0 + forward * 4.0, forward,
		distance, dmg, step.knockback, data.blade_color, step.break_value() * break_mult)
	_mecha.camera_rig.add_trauma(0.25)

# =====================================================================
# Hoja y estela
# =====================================================================
static var _blade_mats: Dictionary = {}

func _blade_material(energy: bool, color: Color, glow: float) -> StandardMaterial3D:
	var key: String = "%s_%s_%.1f" % [energy, color.to_html(), glow]
	if _blade_mats.has(key):
		return _blade_mats[key]
	var mat := StandardMaterial3D.new()
	if energy:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = color
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = glow
	else:
		mat.albedo_color = Color(0.72, 0.75, 0.8)
		mat.metallic = 0.95
		mat.roughness = 0.18
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 0.8
	_blade_mats[key] = mat
	return mat

## IGNIS-01: sin hoja. Cada puño se envuelve en un núcleo de energía ígnea y una
## llama que se estira hacia el codo (mallas y materiales compartidos, sin luz).
func _make_fist_flame(root: Node3D, k: float, main: bool) -> Node3D:
	root.position = Vector3(0.0, -1.45 * k, -0.1 * k)
	var core := MeshInstance3D.new()
	core.mesh = BevelMesh.box(Vector3(1.05, 1.0, 1.05) * k, 0.18 * k)
	core.material_override = _blade_material(true, data.blade_color, data.blade_energy)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(core)
	var tail := MeshInstance3D.new()
	tail.mesh = BevelMesh.box(Vector3(0.55, data.blade_length, 0.55) * k, 0.12 * k)
	tail.position = Vector3(0.0, data.blade_length * 0.5 * k, 0.25 * k)
	tail.rotation_degrees = Vector3(-18.0, 0.0, 0.0)
	tail.material_override = _blade_material(true, data.blade_color.lerp(Color(1.0, 0.95, 0.6), 0.35), data.blade_energy * 0.7)
	tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(tail)
	if main:
		_blade_tip = Node3D.new()
		_blade_tip.position = Vector3(0.0, -0.4 * k, 0.0)
		root.add_child(_blade_tip)
	return root

## ERUPCIÓN (IGNIS-01): al final de la embestida, explosión ígnea en área que
## lanza a los zombis (malabares) y rompe mucho. La llama MeleeAttack una vez.
func eruption(step: MeleeStep) -> void:
	var center: Vector3 = _mecha.global_position + _flat_forward() * 3.0
	_hit_this_swing.clear()
	area_hit(step, center, ERUPTION_RADIUS)
	FX.explosion(center + Vector3.UP * 2.0, 5.0)
	FX.charge_flash(center + Vector3.UP * 3.0, data.blade_color, 2)
	GameFeelManager.hit_stop(0.09)
	_mecha.camera_rig.add_trauma(0.45)
	_mecha.play_sfx(&"SFX_Explosion", 0.05, -2.0, 1.1)

const ERUPTION_RADIUS: float = 13.0

func _build_blade() -> void:
	_blade_mesh = null
	_blade_mesh_r = null
	for old: Node3D in [_blade_root, _blade_root_r]:
		if old != null and is_instance_valid(old) and not (_held and old == _blade_root):
			old.queue_free()
	_blade_root = null
	_blade_root_r = null
	_held = false
	var katana := _mecha.visual.find_child("Katana", true, false) as Node3D if _mecha.visual != null else null
	if katana != null and data != null:
		_held = true
		_blade_root = katana
		_blade_tip = katana.get_node("Tip") as Node3D
		_trail_color = data.blade_color
		_apply_blade_look()
		return
	var elbow: Node3D = _mecha.get_pivot(&"Elbow_L")
	if elbow == null or data == null:
		return
	_blade_root = _make_blade(elbow, true)
	if data.dual_wield:
		var elbow_r: Node3D = _mecha.get_pivot(&"Elbow_R")
		if elbow_r != null:
			_blade_root_r = _make_blade(elbow_r, false)
	_trail_color = data.blade_color
	_apply_blade_look()
	if keep_drawn:
		_draw_blades()

func _make_blade(elbow: Node3D, main: bool) -> Node3D:
	var k: float = _mecha.chassis.height / 8.0 if _mecha.chassis else 1.0
	var root := Node3D.new()
	root.name = "Blade" if main else "BladeR"
	root.position = Vector3(0.0, -1.6 * k, 0.0)
	root.visible = false
	elbow.add_child(root)
	if data.archetype == MeleeData.Archetype.FISTS:
		return _make_fist_flame(root, k, main)
	var hilt_mat: StandardMaterial3D = _blade_material(false, Color(0.1, 0.1, 0.12), 0.0)
	var hilt := MeshInstance3D.new()
	hilt.mesh = BevelMesh.box(Vector3(0.35, 0.7, 0.35))
	hilt.material_override = hilt_mat
	hilt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(hilt)
	var length: float = data.blade_length * (0.8 if data.dual_wield else 1.0)
	var blade := MeshInstance3D.new()
	blade.mesh = BevelMesh.box(Vector3(data.blade_width, length, 0.12), 0.04)
	blade.position = Vector3(0.0, -0.35 - length * 0.5, 0.0)
	blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	blade.material_override = _blade_material(data.energy_blade, data.blade_color, data.blade_energy)
	root.add_child(blade)
	if main:
		_blade_mesh = blade
	else:
		_blade_mesh_r = blade
	if data.axe_head:
		var head := MeshInstance3D.new()
		head.mesh = BevelMesh.box(Vector3(1.6, 1.4, 0.18), 0.06)
		head.position = Vector3(0.7, -0.35 - length * 0.85, 0.0)
		head.material_override = _blade_material(true, data.blade_color, data.blade_energy * 0.8)
		head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(head)
	if main:
		_blade_tip = Node3D.new()
		_blade_tip.position = Vector3(0.0, -0.35 - length, 0.0)
		root.add_child(_blade_tip)
	return root

func _update_trail() -> void:
	if _blade_root == null or not is_instance_valid(_blade_root):
		_trail_mesh.clear_surfaces()
		return
	if _trail_active and _blade_root.visible:
		push_trail_sample(_blade_root.global_position, _blade_tip.global_position, _mecha.global_position)
	elif not _trail_points.is_empty():
		_trail_points.pop_front()
	_trail_mesh.clear_surfaces()
	if _trail_points.size() < 2:
		return
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var n: int = _trail_points.size()
	for i: int in n:
		var a: float = float(i) / float(n - 1)
		var col := Color(_trail_color, a * 0.6)
		_trail_mesh.surface_set_color(Color(col, 0.0))
		# Banda en la mitad exterior de la hoja: en los giros (cargado, especiales) la
		# tira completa formaba un disco translúcido que tapaba al GV-3.
		_trail_mesh.surface_add_vertex(_trail_points[i][0].lerp(_trail_points[i][1], TRAIL_INNER))
		_trail_mesh.surface_set_color(col)
		_trail_mesh.surface_add_vertex(_trail_points[i][1])
	_trail_mesh.surface_end()

## Añade una muestra a la estela. Si la punta giró mucho alrededor del mecha desde la
## muestra anterior, intercala muestras rotadas sobre el eje vertical (arco, no cuerda).
func push_trail_sample(base: Vector3, tip: Vector3, center: Vector3) -> void:
	if not _trail_points.is_empty():
		var prev: PackedVector3Array = _trail_points[_trail_points.size() - 1]
		var v0 := Vector2(prev[1].x - center.x, prev[1].z - center.z)
		var v1 := Vector2(tip.x - center.x, tip.z - center.z)
		if v0.length() > 0.5 and v1.length() > 0.5:
			var ang: float = v0.angle_to(v1)
			var steps: int = mini(int(absf(ang) / deg_to_rad(TRAIL_MAX_STEP_DEG)), 10)
			for i: int in range(1, steps + 1):
				var k: float = float(i) / float(steps + 1)
				var rot := Basis(Vector3.UP, -ang * k)
				var b: Vector3 = center + rot * (prev[0] - center)
				var t: Vector3 = center + rot * (prev[1] - center)
				b.y = lerpf(prev[0].y, base.y, k)
				t.y = lerpf(prev[1].y, tip.y, k)
				_trail_points.append(PackedVector3Array([b, t]))
	_trail_points.append(PackedVector3Array([base, tip]))
	var cap: int = TRAIL_MAX_POINTS if _trail_points.size() > TRAIL_SEGMENTS else TRAIL_SEGMENTS
	while _trail_points.size() > cap:
		_trail_points.pop_front()

## Copia de la estela actual (pruebas).
func trail_points() -> Array[PackedVector3Array]:
	return _trail_points.duplicate()

func clear_trail() -> void:
	_trail_points.clear()

func _default_data() -> MeleeData:
	var d := MeleeData.new()
	var s := MeleeStep.new()
	d.combo = [s]
	return d
