class_name BossPart
extends StaticBody3D
## Parte rompible del jefe. Es un enemigo más para las armas (grupo "enemies", capa
## ENEMIES, take_damage, get_aim_point): se puede fijar y apuntar por separado.
## Va colgada del pivote que se mueve; al romperse oculta sus mallas y avisa al jefe.

signal broken_off(part: BossPart)

## Parte del daño que recibe la pieza que también baja la vida del jefe.
const BLEED: float = 0.45

var id: StringName
var label: String
var max_health: float = 700.0
var health: float = 700.0
var boss: BossZombie
var alive: bool = false
var radius: float = 2.5
var hide_nodes: Array[Node3D] = []
var _shape: CollisionShape3D

func setup(p_boss: BossZombie, p_id: StringName, p_label: String, hp: float, r: float) -> void:
	boss = p_boss
	id = p_id
	label = p_label
	name = "Part_" + String(p_id)
	max_health = hp
	radius = r
	collision_layer = 0
	collision_mask = 0
	_shape = CollisionShape3D.new()
	var s := SphereShape3D.new()
	s.radius = r
	_shape.shape = s
	add_child(_shape)

func restore() -> void:
	health = max_health
	alive = true
	collision_layer = CollisionLayers.ENEMIES
	add_to_group(&"enemies")
	for n: Node3D in hide_nodes:
		n.visible = true

## El jefe murió o volvió al pool: deja de ser blanco (sin efectos).
func retire() -> void:
	alive = false
	collision_layer = 0
	remove_from_group(&"enemies")

func ratio() -> float:
	return clampf(health / max_health, 0.0, 1.0) if alive else 0.0

func is_targetable() -> bool:
	return alive and boss != null and boss.active

func get_aim_point() -> Vector3:
	return global_position

func take_damage(amount: float, hit_position: Vector3, _knockback: Vector3 = Vector3.ZERO, heavy: bool = false,
		source_position: Vector3 = Vector3.ZERO, poise_multiplier: float = 1.0, break_damage: float = -1.0) -> void:
	if not is_targetable() or amount <= 0.0 or boss.entering:
		return
	amount = minf(amount, health * 1.5)   # lo que sobra al romperla no pasa al cuerpo
	health -= amount * (GameFeelManager.ALLY_DAMAGE if GameFeelManager.ally_ctx else 1.0) * (1.5 if boss.is_broken() else 1.0)
	# El jefe recibe su parte y él informa el golpe (número, sacudida, hit-stop): una sola vez.
	boss.take_damage(amount * BLEED, hit_position, Vector3.ZERO, heavy, source_position, poise_multiplier,
		break_damage * BLEED if break_damage > 0.0 else break_damage)
	if health <= 0.0 and alive:
		_break_off()

func _break_off() -> void:
	retire()
	FX.explosion(global_position, radius * 1.8)
	FX.break_burst(global_position, boss.data.color_glow)
	# La pieza sale despedida y arde donde cae (antes solo desaparecía); el muñón queda en llamas.
	var away: Vector3 = global_position - boss.global_position
	BurningWreck.launch(hide_nodes, global_position, away, radius, 13.0, boss.global_position.y)
	for n: Node3D in hide_nodes:
		n.visible = false
	GameFeelManager.report_part_break(global_position, true)
	broken_off.emit(self)
