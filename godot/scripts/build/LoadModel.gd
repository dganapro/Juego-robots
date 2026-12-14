class_name LoadModel
extends RefCounted
## Peso y carga del armado (Etapa 4, núcleo inspirado en AC6). Sin estado: todo se
## calcula desde el chasis y las piezas equipadas, así es trivial de probar.
##
## FÓRMULA
##   masa       = chasis.base_mass + Σ pieza.mass
##   ratio_peso = masa / chasis.mass_limit
##   pen        = clamp((ratio_peso − 1) / OVER_SPAN, 0, 1)        (0 bajo el límite; 1 al 150 %)
##   capacidad  = chasis.en_capacity + Σ pieza.en_capacity_bonus
##   ratio_en   = Σ pieza.en_load / capacidad
##   pen_en     = clamp((ratio_en − 1) / OVER_SPAN, 0, 1)
##
## EFECTOS (multiplicadores MULTIPLY del StatBlock, suman con los % de las piezas)
##   velocidad (marcha, vuelo, vehículo)  −35 % · pen    → nunca < 65 % por peso
##   distancia del Quick Boost            −30 % · pen
##   coste del Quick Boost                +60 % · pen
##   giro (robot y vehículo)              −40 % · pen    (más inercia)
##   aceleración en tierra                −30 % · pen
##   recarga de energía                   −50 % · pen_en
##
## Botín automático: una pieza que dejaría el armado por encima de AUTO_EQUIP_MAX
## (110 %) de peso o de EN se recicla en Burst, salvo que alivie la carga actual.

const OVER_SPAN: float = 0.5
const SPEED_PEN: float = 0.35
const BOOST_DIST_PEN: float = 0.30
const BOOST_COST_PEN: float = 0.60
const TURN_PEN: float = 0.40
const ACCEL_PEN: float = 0.30
const EN_REGEN_PEN: float = 0.50
const AUTO_EQUIP_MAX: float = 1.10
## Suelo de velocidad garantizado aunque se combinen otros malus (nunca inmoviliza).
const MIN_SPEED_FACTOR: float = 0.60

const SPEED_KEYS: Array[StringName] = [&"walk_speed", &"flight_speed", &"vehicle_speed"]
const TURN_KEYS: Array[StringName] = [&"turn_speed", &"vehicle_turn_speed"]
const FLIGHT_ACCEL_KEYS: Array[StringName] = [&"flight_acceleration", &"flight_vertical_acceleration", &"hover_thrust"]

static func penalty(ratio: float) -> float:
	return clampf((ratio - 1.0) / OVER_SPAN, 0.0, 1.0)

## Estado de carga. parts: PartData equipadas (cualquier colección iterable).
static func compute(chassis: ChassisData, parts: Array) -> Dictionary:
	var base_mass: float = chassis.base_mass if chassis != null else 40.0
	var limit: float = chassis.mass_limit if chassis != null else 78.0
	var cap: float = chassis.en_capacity if chassis != null else 70.0
	var mass: float = base_mass
	var en: float = 0.0
	for p: Variant in parts:
		var part := p as PartData
		if part == null:
			continue
		mass += part.mass
		en += part.en_load
		cap += part.en_capacity_bonus
	var mr: float = mass / maxf(limit, 0.01)
	var er: float = en / maxf(cap, 0.01)
	return {
		"mass": mass, "mass_limit": limit, "mass_ratio": mr, "pen": penalty(mr),
		"en_load": en, "en_capacity": cap, "en_ratio": er, "en_pen": penalty(er),
		"overloaded": mr > 1.0, "en_overloaded": er > 1.0,
	}

## Multiplicadores (stat → delta MULTIPLY) que produce un estado de carga.
static func modifiers(state: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var pen: float = float(state.get("pen", 0.0))
	var en_pen: float = float(state.get("en_pen", 0.0))
	if pen > 0.0:
		for k: StringName in SPEED_KEYS:
			out[k] = -SPEED_PEN * pen
		for k: StringName in TURN_KEYS:
			out[k] = -TURN_PEN * pen
		out[&"boost_distance"] = -BOOST_DIST_PEN * pen
		out[&"boost_energy_cost"] = BOOST_COST_PEN * pen
		out[&"ground_acceleration"] = -ACCEL_PEN * pen
		# Vuelo con inercia: la sobrecarga también resta empuje (caza, ascenso y hover).
		for k: StringName in FLIGHT_ACCEL_KEYS:
			out[k] = -ACCEL_PEN * pen
	if en_pen > 0.0:
		out[&"energy_regen"] = -EN_REGEN_PEN * en_pen
	return out

## Estado si se equipara `part` (reemplazando la de su ranura).
static func preview(chassis: ChassisData, equipped: Dictionary, part: PartData) -> Dictionary:
	var parts: Array = []
	for slot: Variant in equipped:
		if slot != part.slot:
			parts.append(equipped[slot])
	parts.append(part)
	return compute(chassis, parts)

## Regla de botín automático (b): ¿esta pieza se puede equipar sola?
static func auto_equip_allowed(current: Dictionary, after: Dictionary) -> bool:
	var mr: float = float(after.mass_ratio)
	var er: float = float(after.en_ratio)
	var heavy: bool = mr > AUTO_EQUIP_MAX and mr > float(current.mass_ratio) + 0.0001
	var hungry: bool = er > AUTO_EQUIP_MAX and er > float(current.en_ratio) + 0.0001
	return not (heavy or hungry)

## Texto corto de deltas: "+6 t · EN +14".
static func delta_text(before: Dictionary, after: Dictionary) -> String:
	var dm: float = float(after.mass) - float(before.mass)
	var de: float = float(after.en_load) - float(before.en_load)
	return "%s%.0f t · EN %s%.0f" % ["+" if dm >= 0.0 else "−", absf(dm), "+" if de >= 0.0 else "−", absf(de)]
