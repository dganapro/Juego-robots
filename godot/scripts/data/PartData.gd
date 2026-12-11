class_name PartData
extends Resource
## Pieza de build (estilo Gundam Breaker): cae al romper enemigos.
## Cada pieza ocupa una ranura, da estadísticas (modificadores del StatBlock)
## y puede añadir un accesorio visual al mecha. Las habilidades pasivas son
## estadísticas con nombre (break_mult, burst_gain_mult, missile_count, ...),
## así el mismo sistema de StatBlock las aplica sin código especial.

enum Slot { HEAD, TORSO, ARMS, LEGS, BACKPACK, MELEE, RANGED }
enum Rarity { COMMON, RARE, EPIC }
enum Attachment { NONE, SHIELD, MISSILE_POD, WING_BINDER, THRUSTER_PACK, SENSOR_FIN, SHOULDER_ARMOR }

@export var id: StringName = &""
@export var display_name: String = ""
@export var description: String = ""
@export var slot: Slot = Slot.HEAD
@export var rarity: Rarity = Rarity.COMMON
## Estadística → valor. Claves terminadas en "%" se aplican como MULTIPLY (sin el %).
## Ej: {"max_health%": 0.1, "armor": 0.05, "missile_count": 2}
@export var stats: Dictionary = {}
@export var attachment: Attachment = Attachment.NONE
@export var tint: Color = Color(0.85, 0.87, 0.9)
## Peso de BOTÍN (probabilidad relativa de caer). No confundir con `mass`.
@export var weight: float = 1.0
@export_group("Peso y carga (Etapa 4)")
## Masa de la pieza en toneladas: suma al peso del armado.
@export var mass: float = 4.0
## Consumo de energía de la pieza (carga EN).
@export var en_load: float = 6.0
## Capacidad EN extra que aporta (reactores).
@export var en_capacity_bonus: float = 0.0
@export_group("Modelo .glb (opcional)")
## Modelo del accesorio (res://art/models/parts/<id>.glb). Vacío o ausente = accesorio procedural.
@export var model_path: String = ""
## Pivote del rig donde se acopla (Neck, Spine, Backpack, Elbow_R, Shoulder_L...).
@export var socket: StringName = &""
@export var model_offset: Vector3 = Vector3.ZERO
@export var model_rotation_deg: Vector3 = Vector3.ZERO
## Duplica el modelo espejado en el pivote opuesto (_L ↔ _R): hombreras, alas.
@export var mirror_pair: bool = false

static func slot_name(s: Slot) -> String:
	return ["CABEZA", "TORSO", "BRAZOS", "PIERNAS", "MOCHILA", "ARMA CC", "ARMA DIST."][s]

static func rarity_color(r: Rarity) -> Color:
	return [Color(0.8, 0.84, 0.88), Color(0.35, 0.7, 1.0), Color(1.0, 0.6, 0.15)][r]
