class_name ChassisData
extends Resource
## Configuración completa de un chasis (robot). Portado del proyecto web:
## estadísticas, identidad visual y armas. MechaController.apply_chassis() lo aplica.
## Las mejoras (UpgradeData) se suman encima mediante StatBlock, sin tocar este recurso.

enum Style { GV3, SR5, TITAN_V, TITAN_01, IGNIS, KAGE, M9 }
## Forma de vehículo (Mode.JET de MechaController = "forma vehículo", sea cual sea).
enum Vehicle { NONE, JET, BIKE, APC, LAND_SHIP, METEOR, JEEP, KUNAI_GLIDER }
## Habilidad especial de la forma vehículo (la del robot vive en MeleeData.special).
enum VehicleSpecial { NONE, RAIL_CANNON, LIGHTNING_DASH, DRIFT_SPIN, STORM_CANNON, METEOR_STRIKE, SHURIKEN_DIVE }
## Qué lanza la tecla de salva aérea (la purga ≥ 75 % es igual para todos).
enum SalvoKind { MISSILES, SHURIKENS }

@export var id: StringName = &"gv3"
@export var display_name: String = "GV-3 Gaviota"
@export var role: String = "Transformable equilibrado"
@export_multiline var description: String = ""
@export var style: Style = Style.GV3

@export_group("Cuerpo")
@export var height: float = 8.0
@export var radius: float = 2.0
## Masa relativa (1 = GV-3). Reduce aceleración, giro y empuje recibido.
@export var mass: float = 1.0
@export_group("Peso y carga (Etapa 4)")
## Masa del armazón sin piezas (t).
@export var base_mass: float = 40.0
## Peso total (armazón + piezas) sin penalización (t).
@export var mass_limit: float = 78.0
## Capacidad EN: carga de piezas que el generador soporta sin recargar más lento.
@export var en_capacity: float = 70.0
@export_group("")

@export_group("Estadísticas")
## Claves = nombres de propiedades de MechaController / WeaponSystem / MeleeSystem
## (walk_speed, max_health, boost_distance, primary_damage_mult…). Todo lo que no
## aparezca aquí conserva el valor por defecto del script.
@export var stats: Dictionary = {}
## Reducción de daño recibido (0 = nada, 0.5 = la mitad).
@export_range(0.0, 0.8) var armor: float = 0.0
@export var can_transform: bool = false

@export_group("Modelos .glb")
## Carpeta de modelos en res://art/models/<model_set>/ ("" = 100 % procedural).
## Cada pieza que falte se construye por código (fallback por pieza).
@export var model_set: StringName = &""

@export_group("Vehículo")
@export var vehicle: Vehicle = Vehicle.NONE
@export var vehicle_name: String = "CAZA"
## Tercer modo (GV-3): Guardián, robot que vuela bajo con las piernas recogidas.
@export var guardian_mode: bool = false
## Nombre del tercer modo en HUD/táctil (M-9: HELICÓPTERO, con rotor desplegado).
@export var guardian_name: String = "GUARDIÁN"
@export var vehicle_special: VehicleSpecial = VehicleSpecial.NONE
@export var vehicle_special_name: String = ""
@export var vehicle_special_cooldown: float = 6.0
@export var vehicle_special_energy: float = 20.0
@export var vehicle_special_damage: float = 200.0

## Formas que vuelan (FlightMode): caza del GV-3 y meteoro de impulso del IGNIS-01.
func vehicle_flies() -> bool:
	return vehicle == Vehicle.JET or vehicle == Vehicle.METEOR or vehicle == Vehicle.KUNAI_GLIDER

@export_group("Armas")
@export var melee: MeleeData
## Afinidad: multiplica el daño de espada / de fuego de este chasis.
@export var melee_affinity: float = 1.0
@export var gun_affinity: float = 1.0
## Salva del chasis: misiles en parábola (por defecto) o shurikens (Kage-Pyro).
@export var salvo_kind: SalvoKind = SalvoKind.MISSILES
## Kage-Pyro: la tecla del tercer modo (T / LB+L3) enciende/apaga la FUSIÓN ÍGNEA.
@export var fusion_blade: bool = false
## M-9: ametralladoras rotativas en AMBOS brazos (la ráfaga alterna bocas y patadas).
@export var dual_primary: bool = false
## M-9: el cañón es artillería de hombro (retroceso largo con elevación y retorno).
@export var heavy_artillery: bool = false

@export_group("Aspecto")
@export var color_primary: Color = Color(0.66, 0.74, 0.86)
@export var color_secondary: Color = Color(0.35, 0.45, 0.63)
@export var color_dark: Color = Color(0.18, 0.23, 0.34)
@export var color_accent: Color = Color(1.0, 0.54, 0.24)
@export var color_glow: Color = Color(0.5, 0.89, 1.0)
@export var color_flame: Color = Color(1.0, 0.6, 0.31)
## Desgaste de bordes y suciedad base del casco (0..1).
@export var wear: float = 0.35
@export var grime: float = 0.3
