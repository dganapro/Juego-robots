class_name MeleeStep
extends Resource
## Un golpe de espada. Tiempos en segundos: preparación → activo → recuperación.
## Durante "activo" el arco golpea (cada enemigo una vez por golpe).
## v3 (estilo GB4): lanzadores, golpes aéreos, picados, daño de ruptura y ondas.

@export var name: String = "Corte"
@export var damage: float = 60.0
## Multiplica el daño de aturdimiento (poise) que recibe el enemigo.
@export var poise_multiplier: float = 1.6
@export var knockback: float = 14.0
@export var heavy: bool = false
@export var startup: float = 0.10
@export var active: float = 0.10
@export var recovery: float = 0.22
## Alcance y apertura del arco (grados) frente al mecha.
@export var reach: float = 9.0
@export var arc_deg: float = 140.0
## Embestida hacia el blanco al iniciar (m/s); 0 = sin embestida.
@export var lunge_speed: float = 18.0
## Desde este momento del golpe se puede cancelar con Quick Boost o disparo.
@export var cancel_after: float = 0.16
@export var hitstop: float = 0.05
@export var trauma: float = 0.18
## Postura del golpe (MeleePoses): 1 y -1 = horizontal, 0 = vertical, 2 = diagonal que baja,
## 3 = diagonal que sube, 4 = estocada, 5 = molino, 7 = directo con el otro brazo.
@export var sweep: int = 1

@export_group("GB4")
## Velocidad vertical que se da al enemigo (lanzador = lo eleva para combo aéreo).
@export var launch: float = 0.0
## Velocidad vertical del propio mecha al golpear (sube detrás del enemigo lanzado).
@export var self_launch: float = 0.0
## Daño a la barra de ruptura (Break). -1 = igual al daño.
@export var break_damage: float = -1.0
## Radio de daño en área alrededor del punto de impacto (remates, picados). 0 = no.
@export var aoe_radius: float = 0.0
## Lanza una onda de tajo al activarse (distancia en m; 0 = no).
@export var wave_distance: float = 0.0
## Picado: cae en vertical a esta velocidad hasta tocar suelo y explota en área.
@export var plunge_speed: float = 0.0
## Ganancia de barra de Full Burst por impacto.
@export var burst_gain: float = 2.0

func total_time() -> float:
	return startup + active + recovery

func break_value() -> float:
	return damage if break_damage < 0.0 else break_damage
