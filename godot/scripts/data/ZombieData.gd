class_name ZombieData
extends Resource
## Tipo de zombi mutado. Escala de mechas: los zombis son bio-masas mutadas de
## 3 a 9 m para que se lean bien frente a un robot de 8 m.

## DRONE: vuela alrededor y dispara ráfagas. GUARD: muro andante, hay que flanquearlo.
enum Role { RUNNER, BRUTE, SPITTER, DRONE, GUARD }

@export var id: StringName = &"runner"
@export var display_name: String = "Enjambre"
@export var role: Role = Role.RUNNER
@export var height: float = 3.6
@export var max_health: float = 60.0
@export var poise: float = 40.0
@export var move_speed: float = 22.0
@export var acceleration: float = 40.0
@export var turn_speed: float = 6.0
@export var threat_cost: int = 1          # presupuesto que consume en una oleada
@export var score: int = 10
## Jefe con partes rompibles (BossZombie). Aparece cada WaveDirector.BOSS_EVERY oleadas.
@export var boss: bool = false

@export_group("Ataque")
@export var attack_range: float = 4.5
@export var attack_damage: float = 14.0
@export var attack_windup: float = 0.35
@export var attack_cooldown: float = 1.0
@export var attack_knockback: float = 6.0

@export_group("Rol")
## RUNNER: salta sobre el objetivo desde esta distancia y trepa muros.
@export var leap_range: float = 16.0
@export var leap_speed: float = 34.0
@export var climb_speed: float = 9.0
## BRUTE: placas frontales; mientras existan, el daño frontal se reduce.
@export var armor_plates: float = 0.0
@export var plate_damage_reduction: float = 0.8
## SPITTER: distancia preferida y proyectil en arco.
@export var preferred_distance: float = 0.0
@export var projectile_speed: float = 38.0
@export var projectile_damage: float = 0.0

@export_group("Ruptura (Break)")
## Barra de ruptura: al llenarse el zombi queda roto (aturdido largo, ×daño,
## suelta pieza o núcleo y, según el tipo, explota en área).
@export var break_gauge: float = 60.0
@export var break_stun: float = 0.6
@export var break_damage_taken: float = 1.5
## Radio y daño de la explosión de ruptura que hiere a OTROS zombis (0 = no).
@export var break_aoe_radius: float = 0.0
@export var break_aoe_damage: float = 0.0
## Probabilidad de soltar pieza al romperse / al morir.
@export var part_drop_chance: float = 0.05
@export var core_drop_chance: float = 0.1

@export_group("Aspecto")
@export var color_skin: Color = Color(0.36, 0.42, 0.30)
@export var color_flesh: Color = Color(0.45, 0.16, 0.14)
@export var color_glow: Color = Color(0.75, 1.0, 0.25)
## Pintura gastada de los restos de mecha que lleva encima (modelos de Blender).
@export var color_paint: Color = Color(0.30, 0.36, 0.42)
