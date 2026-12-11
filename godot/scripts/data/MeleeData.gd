class_name MeleeData
extends Resource
## Arma cuerpo a cuerpo de un chasis: combo, golpes pesados (GB4), especial y hoja.
## Árbol de golpes (estilo Gundam Breaker 4):
##   ligero ×N           → combo
##   pesado (neutro)     → heavy
##   pesado tras L1/L2   → launcher  (eleva al enemigo; el mecha sube detrás)
##   pesado tras L3+     → finisher  (remate en área, gran ruptura)
##   ligero en el aire   → aerial_combo
##   pesado en el aire   → plunge    (picado con explosión al aterrizar)
##   mantener pesado     → charged   (nivel 1 a 0,45 s, nivel 2 a 1,0 s; ×daño y onda)

## INFERNO_DASH (Kage-Pyro): asalto que deja un rastro de fuego que quema.
## BERSERKER (M-9): furia térmica temporal (más velocidad de ataque y empuje, más calor)
## con enfriamiento penalizado al terminar.
enum Special { DRILL_DASH, STATIC_BURST, SLASH_WAVE, OVERLOAD_SPIN, ERUPTION, INFERNO_DASH, BERSERKER }
## FISTS: artes marciales (puños y patadas envueltos en llamas de energía, IGNIS-01).
enum Archetype { BEAM_SABER, TWIN_BLADES, GREATSWORD, HALBERD, FISTS }

@export var weapon_name: String = "Espada de energía"
@export var archetype: Archetype = Archetype.BEAM_SABER
@export var combo: Array[MeleeStep] = []
## Tiempo para encadenar el siguiente golpe tras terminar uno.
@export var combo_window: float = 0.35

@export_group("Pesados (GB4)")
@export var heavy_step: MeleeStep
@export var launcher_step: MeleeStep
@export var finisher_step: MeleeStep
@export var aerial_combo: Array[MeleeStep] = []
@export var plunge_step: MeleeStep
@export var charged_step: MeleeStep
## Multiplicador de daño por nivel de carga [nivel 0, 1, 2].
@export var charge_damage: PackedFloat32Array = PackedFloat32Array([1.0, 1.6, 2.5])
@export var charge_time_l1: float = 0.45
@export var charge_time_l2: float = 1.0

@export_group("Especial")
@export var special: Special = Special.DRILL_DASH
@export var special_name: String = "Barrena"
@export var special_step: MeleeStep
@export var special_cooldown: float = 6.0
@export var special_energy: float = 30.0

@export_group("Hoja")
@export var blade_length: float = 5.5
@export var blade_width: float = 0.35
@export var blade_color: Color = Color(0.68, 0.96, 1.0)
@export var blade_energy: float = 5.0
## true = hoja de energía (aditiva, brilla); false = hoja metálica.
@export var energy_blade: bool = true
## Segunda hoja en la mano derecha (TWIN_BLADES).
@export var dual_wield: bool = false
## Cabeza de hacha/alabarda en la punta (HALBERD).
@export var axe_head: bool = false
