@tool
class_name DataBuilder
extends RefCounted
## Genera los recursos de datos (.tres) del juego en res://data/.
## Fuente de diseño: proyecto web "juego-robots" (js/pilotos/*.js, src/titan01.ts).
## Los valores web se escalaron a la arena de Godot (1 unidad = 1 m, GV-3 = 8 m).
## Ejecutar junto con SceneBuilder (tools/BuildScenes.gd o build_scenes_cli.gd).
## ⚠ Regenerar sobrescribe los .tres: ajusta aquí los valores definitivos.

const DIR := "res://data/"

static func build_all() -> void:
	for d: String in ["chassis", "melee", "zombies", "upgrades", "waves", "levels", "parts"]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR + d))
	_build_melee()
	_build_chassis()
	_build_zombies()
	_build_upgrades()
	_build_waves()
	_build_levels()
	_build_parts()
	print("[DataBuilder] Datos generados en res://data/")

static func _save(res: Resource, path: String) -> void:
	var err: Error = ResourceSaver.save(res, path)
	if err != OK:
		push_error("[DataBuilder] No se pudo guardar %s (%d)" % [path, err])
	res.take_over_path(path)

static func _step(n: String, dmg: float, start: float, act: float, rec: float, reach: float, arc: float,
		lunge: float, sweep: int, heavy: bool = false, knock: float = 14.0, hitstop: float = 0.045) -> MeleeStep:
	var s := MeleeStep.new()
	s.name = n
	s.damage = dmg
	s.startup = start
	s.active = act
	s.recovery = rec
	s.reach = reach
	s.arc_deg = arc
	s.lunge_speed = lunge
	s.sweep = sweep
	s.heavy = heavy
	s.knockback = knock
	s.hitstop = hitstop if not heavy else maxf(hitstop, 0.08)
	s.trauma = 0.32 if heavy else 0.16
	s.poise_multiplier = 2.2 if heavy else 1.6
	s.cancel_after = start + act * 0.5
	return s

## Ajustes GB4 sobre un golpe: elevación, ruptura, área, onda, picado y ganancia de Burst.
static func _gb4(s: MeleeStep, launch: float = 0.0, self_launch: float = 0.0, brk: float = -1.0, aoe: float = 0.0,
		wave: float = 0.0, plunge: float = 0.0, burst: float = 2.0) -> MeleeStep:
	s.launch = launch
	s.self_launch = self_launch
	s.break_damage = brk
	s.aoe_radius = aoe
	s.wave_distance = wave
	s.plunge_speed = plunge
	s.burst_gain = burst
	return s

## Árbol pesado por arquetipo. 'k' escala daño (afinidad del arma), 'r' alcance,
## 'spd' velocidad (mayor = más rápido), 'hs' hit-stop base y 'tr' sacudida.
static func _heavy_tree(m: MeleeData, k: float, r: float, spd: float, hs: float, tr: float) -> void:
	var t: float = 1.0 / spd
	m.heavy_step = _gb4(_step("Tajo pesado", 95.0 * k, 0.18 * t, 0.12, 0.30 * t, r * 1.1, 170.0, 18.0, 1, true, 26.0, hs), 0.0, 0.0, 110.0 * k, 0.0, 0.0, 0.0, 4.0)
	m.launcher_step = _gb4(_step("Lanzador", 70.0 * k, 0.12 * t, 0.10, 0.28 * t, r, 120.0, 14.0, 0, true, 10.0, hs), 19.0, 10.5, 80.0 * k, 0.0, 0.0, 0.0, 4.0)
	m.finisher_step = _gb4(_step("Remate", 170.0 * k, 0.20 * t, 0.14, 0.40 * t, r * 1.15, 220.0, 22.0, 0, true, 34.0, hs * 1.4), 0.0, 0.0, 200.0 * k, r * 1.1, 0.0, 0.0, 6.0)
	m.aerial_combo = [
		_gb4(_step("Aéreo I", 45.0 * k, 0.06 * t, 0.09, 0.16 * t, r * 0.95, 160.0, 10.0, 1, false, 8.0, hs * 0.8), 6.0, 2.0, -1.0, 0.0, 0.0, 0.0, 2.5),
		_gb4(_step("Aéreo II", 50.0 * k, 0.06 * t, 0.09, 0.16 * t, r * 0.95, 160.0, 10.0, -1, false, 8.0, hs * 0.8), 6.0, 2.0, -1.0, 0.0, 0.0, 0.0, 2.5),
		_gb4(_step("Aéreo III", 80.0 * k, 0.08 * t, 0.10, 0.22 * t, r, 180.0, 12.0, 0, true, 16.0, hs), 7.5, 3.0, -1.0, 0.0, 0.0, 0.0, 3.0),
	]
	m.plunge_step = _gb4(_step("Picado", 150.0 * k, 0.12, 0.10, 0.34, r, 360.0, 0.0, 0, true, 26.0, hs * 1.5), 7.0, 0.0, 160.0 * k, r * 1.2, 0.0, 70.0, 5.0)
	m.charged_step = _gb4(_step("Corte cargado", 120.0 * k, 0.10, 0.16, 0.40 * t, r * 1.3, 360.0, 26.0, 1, true, 30.0, hs * 1.6), 0.0, 0.0, 160.0 * k, r * 1.2, 60.0, 0.0, 6.0)
	for st: MeleeStep in [m.heavy_step, m.launcher_step, m.finisher_step, m.plunge_step, m.charged_step]:
		st.trauma = tr
	m.combo_window = maxf(m.combo_window, 0.4)

# =====================================================================
# ARMAS CUERPO A CUERPO (una por chasis, con su golpe especial)
# Arquetipos GB4: sable de haz (equilibrado), hojas gemelas (rápidas, poco
# hit-stop), mandoble (lento, enorme ruptura y sacudida), alabarda (alcance).
# =====================================================================
static func _build_melee() -> void:
	# GV-3: hoja de energía del antebrazo (gvBlade del web). Especial = Barrena
	# (habilidad de caza del web: giro evasivo inmune) convertida en embestida giratoria.
	var gv := MeleeData.new()
	gv.weapon_name = "Hoja de energía"
	gv.combo = [
		_step("Corte", 55.0, 0.09, 0.10, 0.20, 9.0, 150.0, 20.0, 1),
		_step("Revés", 60.0, 0.08, 0.10, 0.20, 9.0, 150.0, 16.0, -1),
		_step("Tajo cruzado", 66.0, 0.09, 0.10, 0.20, 9.5, 150.0, 18.0, 2),
		_step("Ascendente", 72.0, 0.10, 0.10, 0.22, 9.5, 130.0, 16.0, 3, false, 16.0),
		_step("Estocada", 150.0, 0.16, 0.12, 0.36, 12.0, 70.0, 36.0, 4, true, 30.0),
	]
	gv.special = MeleeData.Special.DRILL_DASH
	gv.special_name = "Barrena"
	gv.special_step = _step("Barrena", 80.0, 0.06, 0.45, 0.25, 7.0, 360.0, 46.0, 1, true, 20.0)
	gv.special_cooldown = 6.0
	gv.special_energy = 28.0
	gv.blade_length = 5.6
	gv.blade_color = Color(0.68, 0.96, 1.0)
	gv.archetype = MeleeData.Archetype.BEAM_SABER
	_heavy_tree(gv, 1.0, 9.5, 1.0, 0.06, 0.3)
	_save(gv, DIR + "melee/gv3_blade.tres")

	# SR-5: perfil Asalto del web = espadas de alta frecuencia. Combo de 4 golpes
	# rápidos. Especial = Descarga estática (onda que daña y borra proyectiles).
	var sr := MeleeData.new()
	sr.weapon_name = "Espadas gemelas de alta frecuencia"
	sr.combo = [
		_step("Tajo", 38.0, 0.06, 0.08, 0.14, 8.0, 140.0, 22.0, 1),
		_step("Contratajo", 38.0, 0.05, 0.08, 0.14, 8.0, 140.0, 18.0, -1),
		_step("Cruz", 48.0, 0.06, 0.10, 0.16, 8.5, 160.0, 18.0, 2),
		_step("Molino", 58.0, 0.08, 0.16, 0.16, 8.5, 360.0, 14.0, 5),
		_step("Relámpago", 105.0, 0.10, 0.12, 0.28, 10.5, 90.0, 38.0, 4, true, 24.0),
	]
	sr.combo_window = 0.3
	sr.special = MeleeData.Special.STATIC_BURST
	sr.special_name = "Descarga estática"
	sr.special_step = _step("Descarga estática", 70.0, 0.25, 0.10, 0.35, 20.0, 360.0, 0.0, 0, true, 24.0)
	sr.special_cooldown = 9.0
	sr.special_energy = 25.0
	sr.blade_length = 4.4
	sr.blade_width = 0.26
	sr.blade_color = Color(0.36, 1.0, 0.62)
	sr.archetype = MeleeData.Archetype.TWIN_BLADES
	sr.dual_wield = true
	_heavy_tree(sr, 0.8, 8.5, 1.35, 0.035, 0.22)
	_save(sr, DIR + "melee/sr5_twin_blades.tres")

	# TITÁN-V: espada de alta frecuencia del modo Guardián. Especial = Onda de tajo.
	var tv := MeleeData.new()
	tv.weapon_name = "Espada pesada de alta frecuencia"
	tv.combo = [
		_step("Tajo pesado", 78.0, 0.13, 0.12, 0.26, 10.5, 160.0, 16.0, 2, false, 18.0),
		_step("Revés pesado", 86.0, 0.12, 0.12, 0.26, 10.5, 160.0, 14.0, -1, false, 18.0),
		_step("Barrido", 90.0, 0.13, 0.12, 0.26, 11.0, 180.0, 14.0, 1, false, 20.0),
		_step("Alzamiento", 98.0, 0.15, 0.12, 0.28, 11.0, 130.0, 14.0, 3, false, 20.0),
		_step("Rompeblindaje", 185.0, 0.22, 0.14, 0.40, 12.0, 90.0, 24.0, 0, true, 30.0),
	]
	tv.special = MeleeData.Special.SLASH_WAVE
	tv.special_name = "Onda de tajo"
	tv.special_step = _step("Onda de tajo", 110.0, 0.18, 0.08, 0.30, 70.0, 30.0, 0.0, 1, true, 26.0)
	tv.special_cooldown = 4.0
	tv.special_energy = 22.0
	tv.blade_length = 7.0
	tv.blade_width = 0.55
	tv.blade_color = Color(1.0, 0.68, 0.28)
	tv.energy_blade = false
	tv.archetype = MeleeData.Archetype.GREATSWORD
	_heavy_tree(tv, 1.35, 11.0, 0.8, 0.09, 0.42)
	tv.charge_damage = PackedFloat32Array([1.0, 1.8, 2.9])
	_save(tv, DIR + "melee/titan_v_sword.tres")

	# TITÁN-01: tajo de la Sobrecarga (overload) de titan01.ts. El radio web (400)
	# cubría la pantalla; en la arena se escala a 30 m. Requiere 70 de energía.
	var t1 := MeleeData.new()
	t1.weapon_name = "Hoja de plasma naval"
	t1.combo = [
		_step("Barrido naval", 130.0, 0.20, 0.14, 0.34, 13.0, 200.0, 12.0, 1, false, 24.0),
		_step("Contrabarrido", 135.0, 0.20, 0.14, 0.34, 13.0, 200.0, 12.0, -1, false, 24.0),
		_step("Izada de ancla", 145.0, 0.22, 0.14, 0.36, 13.0, 130.0, 12.0, 3, false, 24.0),
		_step("Remolino naval", 160.0, 0.24, 0.24, 0.36, 13.0, 360.0, 10.0, 5, false, 28.0),
		_step("Martillo de quilla", 240.0, 0.30, 0.14, 0.46, 13.0, 110.0, 16.0, 0, true, 34.0),
	]
	t1.combo_window = 0.4
	t1.special = MeleeData.Special.OVERLOAD_SPIN
	t1.special_name = "Sobrecarga"
	t1.special_step = _step("Sobrecarga", 400.0, 0.80, 0.35, 0.40, 30.0, 360.0, 0.0, 1, true, 36.0, 0.12)
	t1.special_cooldown = 25.0
	t1.special_energy = 70.0
	t1.blade_length = 8.5
	t1.blade_width = 0.7
	t1.blade_color = Color(0.5, 0.96, 1.0)
	t1.archetype = MeleeData.Archetype.HALBERD
	t1.axe_head = true
	_heavy_tree(t1, 1.5, 13.0, 0.7, 0.1, 0.48)
	_save(t1, DIR + "melee/titan01_plasma.tres")

	# IGNIS-01: artes marciales. Combo de 5 golpes muy rápidos (jab, directo,
	# gancho, patada giratoria, uppercut que lanza), poco hit-stop por golpe y
	# especial ERUPCIÓN: embestida invulnerable + explosión ígnea que eleva a la horda.
	var ig := MeleeData.new()
	ig.weapon_name = "Puños ígneos"
	ig.archetype = MeleeData.Archetype.FISTS
	ig.combo = [
		_step("Jab", 32.0, 0.04, 0.07, 0.11, 7.0, 110.0, 24.0, 4, false, 9.0, 0.035),
		_step("Directo", 34.0, 0.04, 0.07, 0.11, 7.0, 110.0, 20.0, 7, false, 9.0, 0.035),
		_step("Gancho", 42.0, 0.05, 0.08, 0.13, 7.5, 140.0, 18.0, 1, false, 11.0, 0.04),
		_step("Patada giratoria", 58.0, 0.06, 0.10, 0.16, 8.5, 230.0, 16.0, 5, false, 14.0, 0.05),
		_gb4(_step("Uppercut ígneo", 105.0, 0.08, 0.10, 0.26, 8.0, 120.0, 26.0, 3, true, 10.0), 13.0, 9.0, 120.0, 0.0, 0.0, 0.0, 4.0),
	]
	ig.combo_window = 0.32
	ig.special = MeleeData.Special.ERUPTION
	ig.special_name = "Erupción ígnea"
	ig.special_step = _gb4(_step("Erupción ígnea", 90.0, 0.06, 0.30, 0.30, 7.5, 360.0, 52.0, 1, true, 18.0), 14.0, 0.0, 160.0, 0.0, 0.0, 0.0, 6.0)
	ig.special_cooldown = 6.5
	ig.special_energy = 28.0
	ig.dual_wield = true
	ig.energy_blade = true
	ig.blade_length = 1.6
	ig.blade_width = 1.0
	ig.blade_color = Color(1.0, 0.55, 0.15)
	ig.blade_energy = 5.5
	_heavy_tree(ig, 0.9, 8.0, 1.35, 0.04, 0.26)
	_save(ig, DIR + "melee/ignis01_fists.tres")

	# KAGE-PYRO (Shinobi-07): katana de cortes cerrados y rápidos (iai, kesa, gyaku,
	# estocada y tajo ígneo que eleva). Especial INFIERNO CARMESÍ: asalto en línea
	# recta que deja un rastro de fuego en el suelo que quema a la horda.
	var kp := MeleeData.new()
	kp.weapon_name = "Katana de fusión"
	kp.archetype = MeleeData.Archetype.BEAM_SABER
	kp.combo = [
		_step("Iai", 40.0, 0.05, 0.07, 0.12, 8.5, 150.0, 26.0, 1, false, 10.0, 0.04),
		_step("Kesa", 42.0, 0.05, 0.07, 0.12, 8.5, 150.0, 22.0, 2, false, 10.0, 0.04),
		_step("Gyaku", 46.0, 0.05, 0.08, 0.13, 8.5, 160.0, 20.0, 3, false, 11.0, 0.04),
		_step("Tsuki", 58.0, 0.06, 0.08, 0.16, 10.0, 60.0, 36.0, 4, false, 16.0, 0.05),
		_gb4(_step("Tajo ígneo", 100.0, 0.08, 0.10, 0.26, 9.0, 200.0, 24.0, 2, true, 12.0), 12.0, 8.0, 120.0, 0.0, 0.0, 0.0, 4.0),
	]
	kp.combo_window = 0.34
	kp.special = MeleeData.Special.INFERNO_DASH
	kp.special_name = "Infierno carmesí"
	kp.special_step = _gb4(_step("Infierno carmesí", 70.0, 0.05, 0.36, 0.25, 7.0, 220.0, 62.0, 1, true, 14.0), 0.0, 0.0, 90.0, 0.0, 0.0, 0.0, 5.0)
	kp.special_cooldown = 7.0
	kp.special_energy = 30.0
	kp.energy_blade = false   # acero oscuro; la FUSIÓN ÍGNEA la vuelve incandescente
	kp.blade_length = 5.4
	kp.blade_width = 0.3
	kp.blade_color = Color(1.0, 0.38, 0.12)
	kp.blade_energy = 3.0
	_heavy_tree(kp, 1.0, 9.0, 1.2, 0.05, 0.3)
	_save(kp, DIR + "melee/kage_katana.tres")

	# M-9 VALKYR: dos cuchillas tácticas de filo térmico. Cortes alternados con
	# empuje; especial MODO BERSERKER (giro térmico que enciende la furia).
	var vk := MeleeData.new()
	vk.weapon_name = "Cuchillas térmicas"
	vk.archetype = MeleeData.Archetype.TWIN_BLADES
	vk.combo = [
		_step("Tajo derecho", 44.0, 0.06, 0.08, 0.14, 8.0, 150.0, 22.0, 1, false, 14.0, 0.04),
		_step("Tajo izquierdo", 46.0, 0.06, 0.08, 0.14, 8.0, 150.0, 20.0, -1, false, 14.0, 0.04),
		_step("Doble cruz", 62.0, 0.07, 0.10, 0.18, 8.5, 190.0, 18.0, 2, false, 18.0, 0.05),
		_step("Molino térmico", 68.0, 0.09, 0.16, 0.18, 8.5, 360.0, 14.0, 5, false, 18.0, 0.05),
		_gb4(_step("Empuje térmico", 110.0, 0.10, 0.10, 0.28, 9.0, 120.0, 30.0, 4, true, 30.0), 0.0, 0.0, 130.0, 0.0, 0.0, 0.0, 4.0),
	]
	vk.combo_window = 0.36
	vk.special = MeleeData.Special.BERSERKER
	vk.special_name = "Modo Berserker"
	vk.special_step = _gb4(_step("Furia térmica", 80.0, 0.08, 0.22, 0.20, 8.5, 360.0, 10.0, 1, true, 22.0), 0.0, 0.0, 110.0, 0.0, 0.0, 0.0, 6.0)
	vk.special_cooldown = 16.0
	vk.special_energy = 35.0
	vk.dual_wield = true
	vk.energy_blade = false
	vk.blade_length = 4.6
	vk.blade_width = 0.45
	vk.blade_color = Color(1.0, 0.55, 0.15)
	vk.blade_energy = 3.0
	_heavy_tree(vk, 1.15, 9.0, 0.95, 0.07, 0.38)
	_save(vk, DIR + "melee/m9_heat_blades.tres")

# =====================================================================
# CHASIS
# =====================================================================
static func _build_chassis() -> void:
	var gv := ChassisData.new()
	gv.id = &"gv3"
	gv.display_name = "GV-3 Gaviota"
	gv.role = "Transformable equilibrado"
	gv.description = "Robot · caza · guardián (T). Robot: Barrena, embestida giratoria inmune. Caza: Cañón de riel que atraviesa la horda."
	gv.style = ChassisData.Style.GV3
	gv.height = 8.0
	gv.radius = 2.0
	gv.mass = 1.0
	gv.armor = 0.1
	gv.can_transform = true
	gv.vehicle = ChassisData.Vehicle.JET
	gv.vehicle_name = "CAZA"
	gv.guardian_mode = true
	# Chasis PILOTO de modelos externos: cabeza y mochila desde .glb, resto procedural.
	gv.model_set = &"gv3"
	gv.vehicle_special = ChassisData.VehicleSpecial.RAIL_CANNON
	gv.vehicle_special_name = "Cañón de riel"
	gv.vehicle_special_cooldown = 8.0
	gv.vehicle_special_energy = 25.0
	gv.vehicle_special_damage = 260.0
	gv.stats = {}
	gv.melee = load(DIR + "melee/gv3_blade.tres")
	gv.color_primary = Color("3e577c")
	gv.color_secondary = Color("283f60")
	gv.color_dark = Color("162235")
	gv.color_accent = Color("d0561f")
	gv.color_glow = Color("7fe3ff")
	gv.color_flame = Color("ff9a50")
	# Peso y carga (Etapa 4): armazón, límite total sin penalización y capacidad EN.
	gv.base_mass = 40.0
	gv.mass_limit = 78.0
	gv.en_capacity = 70.0
	_save(gv, DIR + "chassis/gv3.tres")

	var sr := ChassisData.new()
	sr.id = &"sr5"
	sr.model_set = &"sr5"
	sr.display_name = "SR-5 Centella"
	sr.role = "Duelista ágil"
	sr.description = "El más rápido y frágil. Se transforma en moto de asalto. Robot: Descarga estática. Moto: Esquiva relámpago, embestida eléctrica inmune."
	sr.style = ChassisData.Style.SR5
	sr.height = 8.4
	sr.radius = 1.8
	sr.mass = 0.8
	sr.armor = 0.0
	sr.can_transform = true
	sr.vehicle = ChassisData.Vehicle.BIKE
	sr.vehicle_name = "MOTO"
	sr.vehicle_special = ChassisData.VehicleSpecial.LIGHTNING_DASH
	sr.vehicle_special_name = "Esquiva relámpago"
	sr.vehicle_special_cooldown = 4.0
	sr.vehicle_special_energy = 15.0
	sr.vehicle_special_damage = 120.0
	sr.stats = {"vehicle_speed": 58.0, "vehicle_acceleration": 52.0, "vehicle_turn_speed": 3.4, "vehicle_grip": 70.0, "ram_damage": 45.0,
		"walk_speed": 21.0, "ground_acceleration": 78.0, "turn_speed": 13.0, "jump_velocity": 18.0,
		"boost_distance": 14.0, "boost_energy_cost": 13.0, "max_health": 950.0, "max_energy": 120.0,
		"energy_regen": 40.0, "hover_energy_per_sec": 20.0, "stagger_threshold": 90.0, "boost_iframes": 0.2}
	sr.melee = load(DIR + "melee/sr5_twin_blades.tres")
	sr.melee_affinity = 1.25
	sr.gun_affinity = 0.9
	sr.color_primary = Color("c9d1dc")
	sr.color_secondary = Color("3a4352")
	sr.color_dark = Color("161b26")
	sr.color_accent = Color("1d8f9a")
	sr.color_glow = Color("5fe8ff")
	sr.color_flame = Color("5fe8ff")
	sr.wear = 0.25
	# Peso y carga (Etapa 4): armazón, límite total sin penalización y capacidad EN.
	sr.base_mass = 30.0
	sr.mass_limit = 64.0
	sr.en_capacity = 80.0
	_save(sr, DIR + "chassis/sr5.tres")

	var tv := ChassisData.new()
	tv.id = &"titan_v"
	tv.model_set = &"titan_v"
	tv.display_name = "TITÁN-V"
	tv.role = "Guardián pesado"
	tv.description = "Guardián de espada pesada; se transforma en transporte blindado. Robot: Onda de tajo. Transporte: Derrape, trompo que barre la horda."
	tv.style = ChassisData.Style.TITAN_V
	tv.height = 9.0
	tv.radius = 2.4
	tv.mass = 1.4
	tv.armor = 0.2
	tv.can_transform = true
	tv.vehicle = ChassisData.Vehicle.APC
	tv.vehicle_name = "TRANSPORTE"
	tv.vehicle_special = ChassisData.VehicleSpecial.DRIFT_SPIN
	tv.vehicle_special_name = "Derrape"
	tv.vehicle_special_cooldown = 3.5
	tv.vehicle_special_energy = 18.0
	tv.vehicle_special_damage = 180.0
	tv.stats = {"vehicle_speed": 44.0, "vehicle_acceleration": 30.0, "vehicle_turn_speed": 2.4, "vehicle_grip": 42.0, "ram_damage": 90.0,
		"walk_speed": 15.0, "ground_acceleration": 48.0, "ground_friction": 38.0, "turn_speed": 8.0,
		"jump_velocity": 15.0, "boost_distance": 11.0, "boost_energy_cost": 18.0, "max_health": 1500.0,
		"hover_energy_per_sec": 30.0, "stagger_threshold": 170.0, "gravity_multiplier": 2.8}
	tv.melee = load(DIR + "melee/titan_v_sword.tres")
	tv.melee_affinity = 1.3
	tv.gun_affinity = 0.85
	tv.color_primary = Color("8d97a5")
	tv.color_secondary = Color("4a515c")
	tv.color_dark = Color("1b1f27")
	tv.color_accent = Color("ffa526")
	tv.color_glow = Color("ffc070")
	tv.color_flame = Color("ffa94a")
	tv.wear = 0.5
	tv.grime = 0.45
	# Peso y carga (Etapa 4): armazón, límite total sin penalización y capacidad EN.
	tv.base_mass = 62.0
	tv.mass_limit = 104.0
	tv.en_capacity = 70.0
	_save(tv, DIR + "chassis/titan_v.tres")

	# TITÁN-01: TITAN01_CONFIG.stats (maxHp 1200, armor 0.25, mass 40, turnRate 10)
	# escalado: el más lento y resistente, apenas despega.
	var t1 := ChassisData.new()
	t1.id = &"titan01"
	t1.model_set = &"titan01"
	t1.display_name = "TITÁN-01"
	t1.role = "Coloso naval"
	t1.description = "Coloso naval; se transforma en acorazado terrestre que aplasta la horda. Robot: Sobrecarga (tajo de 360°). Acorazado: Cañón de tormenta."
	t1.style = ChassisData.Style.TITAN_01
	t1.height = 10.5
	t1.radius = 2.8
	t1.mass = 2.0
	t1.armor = 0.25
	t1.can_transform = true
	t1.vehicle = ChassisData.Vehicle.LAND_SHIP
	t1.vehicle_name = "ACORAZADO"
	t1.vehicle_special = ChassisData.VehicleSpecial.STORM_CANNON
	t1.vehicle_special_name = "Cañón de tormenta"
	t1.vehicle_special_cooldown = 10.0
	t1.vehicle_special_energy = 35.0
	t1.vehicle_special_damage = 420.0
	t1.stats = {"vehicle_speed": 32.0, "vehicle_acceleration": 28.0, "vehicle_turn_speed": 1.7, "vehicle_grip": 60.0, "ram_damage": 140.0, "ram_min_speed": 9.0,
		"walk_speed": 13.0, "ground_acceleration": 36.0, "ground_friction": 30.0, "turn_speed": 6.0,
		"jump_velocity": 13.0, "boost_distance": 9.0, "boost_energy_cost": 22.0, "max_health": 2000.0,
		"hover_energy_per_sec": 42.0, "stagger_threshold": 260.0, "gravity_multiplier": 3.0, "energy_regen": 28.0}
	t1.melee = load(DIR + "melee/titan01_plasma.tres")
	t1.melee_affinity = 1.2
	t1.gun_affinity = 1.1
	t1.color_primary = Color("7d8894")
	t1.color_secondary = Color("5b6470")
	t1.color_dark = Color("15181d")
	t1.color_accent = Color("7f3322")
	t1.color_glow = Color("6ff3ff")
	t1.color_flame = Color("7ff4ff")
	t1.wear = 0.6
	t1.grime = 0.55
	# Peso y carga (Etapa 4): armazón, límite total sin penalización y capacidad EN.
	t1.base_mass = 85.0
	t1.mass_limit = 132.0
	t1.en_capacity = 75.0
	_save(t1, DIR + "chassis/titan01.tres")

	var ic := ChassisData.new()
	ic.id = &"ignis01"
	ic.display_name = "IGNIS-01 Brasa"
	ic.role = "Luchador ígneo"
	ic.description = "Artes marciales con puños de llama: combos de 5 golpes y patadas. Robot: Erupción ígnea (embestida y explosión que eleva a la horda). Meteoro: Impacto meteoro."
	ic.style = ChassisData.Style.IGNIS
	ic.height = 8.2
	ic.radius = 1.9
	ic.mass = 1.05
	ic.armor = 0.06
	ic.can_transform = true
	ic.vehicle = ChassisData.Vehicle.METEOR
	ic.vehicle_name = "METEORO"
	ic.vehicle_special = ChassisData.VehicleSpecial.METEOR_STRIKE
	ic.vehicle_special_name = "Impacto meteoro"
	ic.vehicle_special_cooldown = 6.0
	ic.vehicle_special_energy = 24.0
	ic.vehicle_special_damage = 240.0
	# Carpeta preparada para modelos .glb (art/models/ignis01/); vacía = 100 % procedural.
	ic.model_set = &"ignis01"
	ic.stats = {"walk_speed": 19.5, "ground_acceleration": 72.0, "turn_speed": 12.0, "jump_velocity": 17.5,
		"boost_distance": 13.0, "boost_energy_cost": 15.0, "max_health": 1050.0, "max_energy": 110.0,
		"energy_regen": 36.0, "hover_energy_per_sec": 24.0, "stagger_threshold": 110.0, "boost_iframes": 0.18}
	ic.melee = load(DIR + "melee/ignis01_fists.tres")
	ic.melee_affinity = 1.3
	ic.gun_affinity = 0.8
	ic.color_primary = Color("9a2a22")
	ic.color_secondary = Color("dcdfe4")
	ic.color_dark = Color("1a171b")
	ic.color_accent = Color("e6a832")
	ic.color_glow = Color("ff8a2a")
	ic.color_flame = Color("ffb04a")
	ic.wear = 0.35
	ic.grime = 0.2
	# Peso y carga (Etapa 4): armazón, límite total sin penalización y capacidad EN.
	ic.base_mass = 38.0
	ic.mass_limit = 74.0
	ic.en_capacity = 65.0
	_save(ic, DIR + "chassis/ignis01.tres")

	var kg := ChassisData.new()
	kg.id = &"kage_pyro"
	kg.display_name = "Firelord"
	kg.role = "Samurái ígneo · fuego y velocidad"
	kg.description = "Armadura carmesí y dorada que arde. Ligero y muy ágil. Sus alas de hojas se cierran y lo convierten en JET ÍGNEO supersónico (Q) con picada de shurikens. Katana siempre encendida, con FUSIÓN ÍGNEA (T: más daño y ruptura, sube la Temperatura). Especial: Infierno carmesí, rastro de fuego."
	kg.style = ChassisData.Style.KAGE
	kg.height = 7.8
	kg.radius = 1.8
	kg.mass = 0.85
	kg.armor = 0.04
	kg.can_transform = true
	kg.vehicle = ChassisData.Vehicle.KUNAI_GLIDER
	kg.vehicle_name = "JET ÍGNEO"
	kg.vehicle_special = ChassisData.VehicleSpecial.SHURIKEN_DIVE
	kg.vehicle_special_name = "Picada de shurikens"
	kg.vehicle_special_cooldown = 6.0
	kg.vehicle_special_energy = 25.0
	kg.vehicle_special_damage = 30.0
	kg.fusion_blade = true
	kg.salvo_kind = ChassisData.SalvoKind.SHURIKENS
	kg.model_set = &"kage_pyro"
	kg.stats = {"walk_speed": 21.0, "ground_acceleration": 82.0, "turn_speed": 13.5, "jump_velocity": 18.5,
		"boost_distance": 15.5, "boost_energy_cost": 13.0, "max_health": 900.0, "max_energy": 115.0,
		"energy_regen": 38.0, "hover_energy_per_sec": 22.0, "stagger_threshold": 95.0, "boost_iframes": 0.24,
		"salvo_cooldown": 4.5, "flight_speed": 76.0, "flight_acceleration": 58.0, "flight_bank_deg": 52.0,
		"primary_rate_jet": 12.0}
	kg.melee = load(DIR + "melee/kage_katana.tres")
	kg.melee_affinity = 1.3
	kg.gun_affinity = 0.85
	kg.color_primary = Color(0.47, 0.022, 0.035)
	kg.color_secondary = Color(0.50, 0.49, 0.55)
	kg.color_dark = Color(0.06, 0.052, 0.07)
	kg.color_accent = Color(0.72, 0.50, 0.17)
	kg.color_glow = Color(1.0, 0.42, 0.08)
	kg.color_flame = Color(1.0, 0.5, 0.14)
	kg.wear = 0.08
	kg.grime = 0.2
	# Peso y carga: entre el SR-5 (30 t) y el GV-3 (40 t).
	kg.base_mass = 33.0
	kg.mass_limit = 68.0
	kg.en_capacity = 75.0
	_save(kg, DIR + "chassis/kage_pyro.tres")

	var m9 := ChassisData.new()
	m9.id = &"m9_valkyr"
	m9.display_name = "M-9 Valkyr"
	m9.role = "Militar pesado-táctico"
	m9.description = "Robot · jeep de guerra · helicóptero (T). Miniguns en ambos brazos, artillería de hombro, misiles en caja y dos cuchillas térmicas. Especial: Modo Berserker."
	m9.style = ChassisData.Style.M9
	m9.height = 8.6
	m9.radius = 2.2
	m9.mass = 1.25
	m9.armor = 0.14
	m9.can_transform = true
	m9.vehicle = ChassisData.Vehicle.JEEP
	m9.vehicle_name = "JEEP"
	m9.guardian_mode = true
	m9.guardian_name = "HELICÓPTERO"
	m9.vehicle_special = ChassisData.VehicleSpecial.DRIFT_SPIN
	m9.vehicle_special_name = "Derrape artillado"
	m9.vehicle_special_cooldown = 6.0
	m9.vehicle_special_energy = 22.0
	m9.vehicle_special_damage = 200.0
	m9.dual_primary = true
	m9.heavy_artillery = true
	m9.model_set = &"m9_valkyr"
	m9.stats = {"walk_speed": 16.0, "ground_acceleration": 58.0, "turn_speed": 9.5, "jump_velocity": 15.5,
		"boost_distance": 12.0, "boost_energy_cost": 18.0, "max_health": 1450.0, "max_energy": 105.0,
		"energy_regen": 30.0, "hover_energy_per_sec": 30.0, "stagger_threshold": 200.0,
		"flight_speed": 52.0, "flight_acceleration": 44.0,
		"vehicle_speed": 54.0, "vehicle_acceleration": 46.0, "vehicle_turn_speed": 2.9, "vehicle_grip": 62.0,
		"primary_rate_robot": 16.0, "primary_rate_jet": 14.0, "primary_damage": 10.0, "primary_heat_per_shot": 1.9,
		"primary_spread_deg": 1.3, "secondary_damage": 210.0, "secondary_cooldown": 1.9, "secondary_splash": 9.0,
		"secondary_recoil": 11.0, "secondary_heat": 18.0, "salvo_count": 10}
	m9.melee = load(DIR + "melee/m9_heat_blades.tres")
	m9.melee_affinity = 1.1
	m9.gun_affinity = 1.15
	m9.color_primary = Color("5a6640")
	m9.color_secondary = Color("6f7266")
	m9.color_dark = Color("2a2e25")
	m9.color_accent = Color("c9a227")
	m9.color_glow = Color("ff9a2a")
	m9.color_flame = Color("ffb04a")
	m9.wear = 0.6
	m9.grime = 0.55
	# Peso y carga: pesado-táctico, algo más ligero que el TITÁN-V (62 t / 104).
	m9.base_mass = 58.0
	m9.mass_limit = 100.0
	m9.en_capacity = 85.0
	_save(m9, DIR + "chassis/m9_valkyr.tres")

# =====================================================================
# ZOMBIS
# =====================================================================
static func _build_zombies() -> void:
	var r := ZombieData.new()
	r.id = &"runner"
	r.display_name = "Enjambre"
	r.role = ZombieData.Role.RUNNER
	r.height = 3.6
	r.max_health = 60.0
	r.poise = 30.0
	r.move_speed = 24.0
	r.acceleration = 55.0
	r.attack_range = 5.0
	r.attack_damage = 12.0
	r.attack_windup = 0.3
	r.attack_cooldown = 0.9
	r.leap_range = 18.0
	r.leap_speed = 30.0
	r.climb_speed = 10.0
	r.threat_cost = 1
	r.score = 10
	r.color_skin = Color(0.30, 0.40, 0.38)  # frío: resalta sobre el asfalto y muros cálidos
	r.break_gauge = 45.0
	r.break_stun = 0.6
	r.part_drop_chance = 0.03
	r.core_drop_chance = 0.12
	_save(r, DIR + "zombies/runner.tres")

	var b := ZombieData.new()
	b.id = &"brute"
	b.display_name = "Blindado"
	b.role = ZombieData.Role.BRUTE
	b.height = 9.0
	b.max_health = 900.0
	b.poise = 300.0
	b.move_speed = 8.5
	b.acceleration = 14.0
	b.turn_speed = 2.5
	b.attack_range = 11.0
	b.attack_damage = 120.0
	b.attack_windup = 1.0
	b.attack_cooldown = 2.8
	b.attack_knockback = 24.0
	b.armor_plates = 400.0
	b.plate_damage_reduction = 0.8
	b.threat_cost = 6
	b.score = 120
	b.color_skin = Color(0.26, 0.23, 0.22)
	b.color_glow = Color(1.0, 0.45, 0.2)
	b.break_gauge = 520.0
	b.break_stun = 3.0
	b.break_damage_taken = 2.0
	b.break_aoe_radius = 14.0
	b.break_aoe_damage = 90.0
	b.part_drop_chance = 0.85
	b.core_drop_chance = 1.0
	_save(b, DIR + "zombies/brute.tres")

	var s := ZombieData.new()
	s.id = &"spitter"
	s.display_name = "Escupidor"
	s.role = ZombieData.Role.SPITTER
	s.height = 5.0
	s.max_health = 160.0
	s.poise = 80.0
	s.move_speed = 12.0
	s.acceleration = 22.0
	s.attack_range = 75.0
	s.attack_damage = 0.0
	s.attack_windup = 0.7
	s.attack_cooldown = 2.6
	s.preferred_distance = 45.0
	s.projectile_speed = 38.0
	s.projectile_damage = 45.0
	s.threat_cost = 3
	s.score = 40
	s.color_skin = Color(0.29, 0.35, 0.17)
	s.color_glow = Color(0.6, 1.0, 0.2)
	s.break_gauge = 110.0
	s.break_stun = 1.4
	s.break_aoe_radius = 11.0
	s.break_aoe_damage = 70.0
	s.part_drop_chance = 0.3
	s.core_drop_chance = 0.4
	s.color_paint = Color(0.42, 0.37, 0.18)
	_save(s, DIR + "zombies/spitter.tres")

	# AVISPA: dron volador, ráfagas con puntería adelantada (DroneZombie).
	var d := ZombieData.new()
	d.id = &"drone"
	d.display_name = "Avispa"
	d.role = ZombieData.Role.DRONE
	d.height = 3.2
	d.max_health = 95.0
	d.poise = 55.0
	d.move_speed = 21.0
	d.acceleration = 38.0
	d.turn_speed = 7.0
	d.attack_range = 70.0
	d.attack_damage = 0.0
	d.attack_windup = 0.55
	d.attack_cooldown = 2.8
	d.preferred_distance = 30.0
	d.projectile_speed = 95.0
	d.projectile_damage = 13.0
	d.threat_cost = 2
	d.score = 35
	d.color_glow = Color(1.0, 0.20, 0.45)
	d.break_gauge = 80.0
	d.break_stun = 1.2
	d.part_drop_chance = 0.15
	d.core_drop_chance = 0.3
	d.color_paint = Color(0.66, 0.47, 0.10)
	d.color_skin = Color(0.24, 0.21, 0.29)
	_save(d, DIR + "zombies/drone.tres")

	# ESCUDERO: muro andante. De frente casi no recibe daño; gira despacio.
	var g := ZombieData.new()
	g.id = &"guard"
	g.display_name = "Escudero"
	g.role = ZombieData.Role.GUARD
	g.height = 6.4
	g.max_health = 360.0
	g.poise = 170.0
	g.move_speed = 10.0
	g.acceleration = 18.0
	g.turn_speed = 1.5
	g.attack_range = 8.5
	g.attack_damage = 65.0
	g.attack_windup = 0.8
	g.attack_cooldown = 2.4
	g.attack_knockback = 26.0
	g.armor_plates = 340.0
	g.plate_damage_reduction = 0.96
	g.threat_cost = 4
	g.score = 80
	g.color_skin = Color(0.27, 0.27, 0.31)
	g.color_glow = Color(1.0, 0.62, 0.15)
	g.break_gauge = 260.0
	g.break_stun = 2.2
	g.break_damage_taken = 1.8
	g.part_drop_chance = 0.4
	g.core_drop_chance = 0.6
	g.color_paint = Color(0.50, 0.29, 0.13)
	_save(g, DIR + "zombies/guard.tres")

	# COLOSO: jefe cada 5 oleadas (BossZombie: partes rompibles y ataques propios).
	var c := ZombieData.new()
	c.id = &"boss"
	c.display_name = "Coloso"
	c.boss = true
	c.role = ZombieData.Role.BRUTE
	c.height = 17.0
	c.max_health = 6000.0
	c.poise = 99999.0
	c.move_speed = 9.0
	c.acceleration = 12.0
	c.turn_speed = 2.2
	c.attack_range = 21.0
	c.attack_damage = 170.0
	c.attack_windup = 1.1
	c.attack_cooldown = 2.6
	c.attack_knockback = 30.0
	c.projectile_damage = 55.0
	c.threat_cost = 999
	c.score = 1500
	c.color_skin = Color(0.2, 0.17, 0.2)
	c.color_flesh = Color(0.5, 0.12, 0.12)
	c.color_glow = Color(1.0, 0.3, 0.12)
	c.break_gauge = 1500.0
	c.break_stun = 4.0
	c.break_damage_taken = 2.0
	c.part_drop_chance = 1.0
	c.core_drop_chance = 1.0
	c.color_paint = Color(0.42, 0.14, 0.11)
	_save(c, DIR + "zombies/boss.tres")

# =====================================================================
# MEJORAS
# =====================================================================
static func _upgrade(id: StringName, n: String, desc: String, cat: UpgradeData.Category, effects: Dictionary,
		max_level: int = 3, op: UpgradeData.Op = UpgradeData.Op.MULTIPLY) -> void:
	var u := UpgradeData.new()
	u.id = id
	u.display_name = n
	u.description = desc
	u.category = cat
	u.effects = effects
	u.max_level = max_level
	u.op = op
	_save(u, DIR + "upgrades/%s.tres" % id)

static func _build_upgrades() -> void:
	var C := UpgradeData.Category
	_upgrade(&"armor_plating", "Blindaje reforzado", "+15 % de blindaje máximo", C.CHASSIS, {"max_health": 0.15})
	_upgrade(&"reactive_plates", "Placas reactivas", "+5 % de reducción de daño", C.CHASSIS, {"armor": 0.05}, 3, UpgradeData.Op.ADD)
	_upgrade(&"stabilizers", "Estabilizadores", "+25 % de resistencia al aturdimiento", C.CHASSIS, {"stagger_threshold": 0.25})
	_upgrade(&"thrusters", "Propulsores mejorados", "+8 % de velocidad a pie y en vuelo", C.THRUSTERS, {"walk_speed": 0.08, "flight_speed": 0.08})
	_upgrade(&"capacitor", "Condensador", "+15 % de energía máxima y recarga", C.THRUSTERS, {"max_energy": 0.15, "energy_regen": 0.15})
	_upgrade(&"boost_core", "Boost extendido", "+12 % de distancia de Quick Boost y −10 % de coste", C.THRUSTERS, {"boost_distance": 0.12, "boost_energy_cost": -0.1})
	_upgrade(&"fire_rate", "Mecanismo rápido", "+12 % de cadencia de la ráfaga", C.GUNS, {"primary_rate_mult": 0.12})
	_upgrade(&"ap_rounds", "Munición perforante", "+15 % de daño de la ráfaga", C.GUNS, {"primary_damage_mult": 0.15})
	_upgrade(&"cannon_charge", "Cañón sobrecargado", "+20 % de daño del cañón y −10 % de recarga", C.GUNS, {"secondary_damage_mult": 0.2, "secondary_cooldown_mult": -0.1})
	_upgrade(&"heat_sinks", "Disipadores", "+25 % de enfriamiento del arma", C.GUNS, {"heat_cooldown": 0.25}, 2)
	_upgrade(&"vibro_edge", "Filo vibratorio", "+15 % de daño de espada", C.SWORD, {"melee_damage_mult": 0.15})
	_upgrade(&"long_blade", "Hoja extendida", "+12 % de alcance de espada", C.SWORD, {"melee_reach_mult": 0.12})
	_upgrade(&"breaker", "Rompedor", "+25 % de daño de ruptura (Break)", C.SWORD, {"break_mult": 0.25})
	_upgrade(&"burst_drive", "Impulsor Burst", "+20 % de carga de la barra de Full Burst", C.SWORD, {"burst_gain_mult": 0.2})
	_upgrade(&"special_core", "Núcleo de especial", "−12 % de enfriamiento del especial", C.SWORD, {"special_cooldown_mult": -0.12})

# =====================================================================
# OLEADAS (después de la última, WaveDirector escala +20 % por oleada)
# =====================================================================
static func _build_waves() -> void:
	var defs: Array = [
		[10, {&"runner": 1.0}, 0.55, 14],
		[16, {&"runner": 1.0}, 0.5, 18],
		[20, {&"runner": 0.75, &"spitter": 0.25}, 0.5, 20],
		[26, {&"runner": 0.60, &"brute": 0.12, &"spitter": 0.12, &"drone": 0.16}, 0.45, 22],
		[32, {&"runner": 0.55, &"brute": 0.10, &"spitter": 0.12, &"drone": 0.13, &"guard": 0.10}, 0.4, 26],
		[38, {&"runner": 0.46, &"brute": 0.12, &"spitter": 0.14, &"drone": 0.16, &"guard": 0.12}, 0.4, 28],
		[46, {&"runner": 0.40, &"brute": 0.15, &"spitter": 0.15, &"drone": 0.17, &"guard": 0.13}, 0.35, 32],
		[56, {&"runner": 0.38, &"brute": 0.15, &"spitter": 0.15, &"drone": 0.18, &"guard": 0.14}, 0.32, 36],
	]
	for i: int in defs.size():
		var d: Array = defs[i]
		var w := WaveData.new()
		w.budget = d[0]
		w.mix = d[1]
		w.spawn_interval = d[2]
		w.max_alive = d[3]
		_save(w, DIR + "waves/wave_%02d.tres" % (i + 1))

# =====================================================================
# NIVELES (oleadas 1..last_wave y victoria; sin nivel = Supervivencia)
# =====================================================================
static func _build_levels() -> void:
	var l := LevelData.new()
	l.number = 1
	l.place = "Sector 7"
	l.last_wave = 5
	l.tutorial = true
	l.budget_mult = [1.0, 1.5, 1.7, 1.5, 1.2]   # medido con tools/bench/LevelBench: antes no apretaba hasta el Coloso
	l.missions = ["sweep", "defend", "chase", "beacons", ""]   # la 5 es el Coloso
	_save(l, LevelData.DIR + "level_01.tres")

# =====================================================================
# PIEZAS (build estilo Gundam Breaker). Claves con "%" = MULTIPLY.
# =====================================================================
static func _part(id: StringName, n: String, desc: String, slot: PartData.Slot, rarity: PartData.Rarity, stats: Dictionary,
		att: PartData.Attachment = PartData.Attachment.NONE, tint: Color = Color(0.85, 0.87, 0.9), weight: float = 1.0) -> void:
	var p := PartData.new()
	p.id = id
	p.display_name = n
	p.description = desc
	p.slot = slot
	p.rarity = rarity
	p.stats = stats
	p.attachment = att
	p.tint = tint
	p.weight = weight
	_save(p, DIR + "parts/%s.tres" % id)

## Asigna peso, carga EN y capacidad extra a una pieza ya guardada (Etapa 4).
static func _part_load(id: StringName, mass: float, en_load: float, cap_bonus: float = 0.0) -> void:
	var file: String = DIR + "parts/%s.tres" % id
	var p := load(file) as PartData
	p.mass = mass
	p.en_load = en_load
	p.en_capacity_bonus = cap_bonus
	if cap_bonus > 0.0 and not p.description.contains("EN"):
		p.description += ", +%d capacidad EN" % int(cap_bonus)
	_save(p, file)

## Asigna un modelo .glb a una pieza ya guardada (si falta el .glb, queda procedural).
static func _part_model(id: StringName, path: String, socket: StringName, offset: Vector3, mirror: bool = false) -> void:
	var file: String = DIR + "parts/%s.tres" % id
	var p := load(file) as PartData
	p.model_path = path
	p.socket = socket
	p.model_offset = offset
	p.mirror_pair = mirror
	_save(p, file)

static func _build_parts() -> void:
	var S := PartData.Slot
	var R := PartData.Rarity
	var A := PartData.Attachment
	# Cabeza / sensor
	_part(&"head_scout", "Sensor de exploración", "+10 % alcance de fijación, +15 % carga de Burst", S.HEAD, R.COMMON,
		{"soft_lock_range%": 0.1, "burst_gain_mult%": 0.15}, A.SENSOR_FIN)
	_part(&"head_commander", "Antena de comandante", "+30 % carga de Burst, +2 misiles en el Full Burst", S.HEAD, R.EPIC,
		{"burst_gain_mult%": 0.3, "burst_missiles": 2}, A.SENSOR_FIN, Color(1.0, 0.85, 0.3), 0.6)
	# Torso / núcleo
	_part(&"torso_reinforced", "Torso reforzado", "+12 % blindaje máximo", S.TORSO, R.COMMON, {"max_health%": 0.12}, A.SHOULDER_ARMOR)
	_part(&"torso_reactor", "Reactor de alto rendimiento", "+20 % energía y recarga, +5 % reducción de daño", S.TORSO, R.RARE,
		{"max_energy%": 0.2, "energy_regen%": 0.2, "armor": 0.05}, A.SHOULDER_ARMOR, Color(0.3, 0.45, 0.8))
	# Brazos
	_part(&"arms_power", "Brazos de potencia", "+12 % daño cuerpo a cuerpo", S.ARMS, R.COMMON, {"melee_damage_mult%": 0.12})
	_part(&"arms_shield", "Escudo de antebrazo", "+8 % reducción de daño, +30 % resistencia al aturdimiento", S.ARMS, R.RARE,
		{"armor": 0.08, "stagger_threshold%": 0.3}, A.SHIELD, Color(0.85, 0.88, 0.92))
	_part_model(&"arms_shield", "res://art/models/parts/shield_kite.glb", &"Elbow_R", Vector3(0.75, -0.9, 0.0))
	# Piernas / propulsores
	_part(&"legs_sprint", "Piernas de carrera", "+10 % velocidad, +10 % distancia de Quick Boost", S.LEGS, R.COMMON,
		{"walk_speed%": 0.1, "boost_distance%": 0.1})
	_part(&"legs_glide", "Planeadores", "−30 % gasto de energía en vuelo estacionario, +0,15 s de invulnerabilidad en boost", S.LEGS, R.RARE,
		{"hover_energy_per_sec%": -0.3, "boost_iframes": 0.15})
	# Mochila / EX
	_part(&"pack_thruster", "Mochila de propulsión", "−20 % coste de Quick Boost, +10 % velocidad de caza", S.BACKPACK, R.COMMON,
		{"boost_energy_cost%": -0.2, "flight_speed%": 0.1}, A.THRUSTER_PACK, Color(0.35, 0.38, 0.42))
	_part(&"pack_missiles", "Lanzamisiles de mochila", "Cada disparo de cañón suelta 4 misiles teledirigidos", S.BACKPACK, R.RARE,
		{"missile_count": 4}, A.MISSILE_POD, Color(0.45, 0.5, 0.4))
	_part(&"pack_wings", "Alas de enlace", "+25 % carga de Burst, +15 % velocidad de caza, −30 % calor", S.BACKPACK, R.EPIC,
		{"burst_gain_mult%": 0.25, "flight_speed%": 0.15, "heat_mult%": -0.3}, A.WING_BINDER, Color(0.92, 0.94, 0.97), 0.6)
	# Arma cuerpo a cuerpo
	_part(&"melee_vibro", "Filo vibratorio", "+40 % daño de ruptura (Break)", S.MELEE, R.RARE, {"break_mult%": 0.4})
	_part(&"melee_long", "Hoja larga", "+15 % alcance, +8 % daño cuerpo a cuerpo", S.MELEE, R.COMMON,
		{"melee_reach_mult%": 0.15, "melee_damage_mult%": 0.08})
	# Arma a distancia
	_part(&"ranged_cooler", "Cañón refrigerado", "−35 % calor de la ráfaga, +10 % cadencia", S.RANGED, R.COMMON,
		{"heat_mult%": -0.35, "primary_rate_mult%": 0.1})
	_part(&"ranged_rail", "Cañón de riel", "+35 % daño del cañón", S.RANGED, R.RARE, {"secondary_damage_mult%": 0.35})
	# Peso (t), carga EN y capacidad extra. Lo común es ligero; raro y épico rinden
	# más pero pesan/consumen más: un armado lleno de épicas roza el 110 % (decisión).
	var loads: Dictionary = {
		&"head_scout": [3.0, 6.0], &"head_commander": [6.0, 14.0],
		&"torso_reinforced": [8.0, 4.0], &"torso_reactor": [7.0, 4.0, 22.0],
		&"arms_power": [5.0, 6.0], &"arms_shield": [9.0, 4.0],
		&"legs_sprint": [4.0, 8.0], &"legs_glide": [5.0, 10.0],
		&"pack_thruster": [5.0, 12.0], &"pack_missiles": [8.0, 14.0], &"pack_wings": [7.0, 18.0],
		&"melee_vibro": [3.0, 10.0], &"melee_long": [4.0, 3.0],
		&"ranged_cooler": [4.0, 6.0], &"ranged_rail": [6.0, 16.0],
	}
	for id: StringName in loads:
		var v: Array = loads[id]
		_part_load(id, v[0], v[1], v[2] if v.size() > 2 else 0.0)
