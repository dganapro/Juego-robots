class_name Breakable
extends StaticBody3D
## Estructura que se rompe a tiros, a golpes o bajo el Coloso. Los tanques de combustible
## (blast > 0) estallan y dañan a los enemigos cercanos. Vuelve a estar entera en cada partida.
## En línea no se rompe: el invitado no simula daño y quedaría con otro mapa.

signal shattered(b: Breakable)

@export var max_health: float = 260.0
## Tamaño de la caja que ocupa (abre el paso en ArenaMap al romperse).
@export var size: Vector3 = Vector3(12.0, 5.2, 4.8)
@export var blast: float = 0.0
@export var blast_damage: float = 320.0

var health: float = 260.0
var broken: bool = false

func _ready() -> void:
	add_to_group(&"breakables")
	health = max_health

func get_aim_point() -> Vector3:
	return global_position + Vector3.UP * size.y * 0.5

func take_damage(amount: float, _hit: Vector3 = Vector3.ZERO, _push: Vector3 = Vector3.ZERO, _heavy: bool = false,
		_from: Vector3 = Vector3.ZERO, _poise: float = 1.0) -> void:
	if broken or amount <= 0.0 or NetSession.is_online():
		return
	health -= amount
	if health <= 0.0:
		shatter()

func shatter() -> void:
	if broken or NetSession.is_online():
		return
	broken = true
	_apply()
	var c: Vector3 = get_aim_point()
	FX.dust(global_position, 3.0)
	FX.ground_stain(global_position, maxf(size.x, size.z) * 0.6)
	GameFeelManager.add_trauma(0.3 if blast <= 0.0 else 0.55, c, true)
	if blast > 0.0:
		FX.explosion(c, blast * 0.7)
		FX.shockwave(global_position + Vector3.UP * 0.5, blast, Color(1.0, 0.55, 0.2))
		BurningWreck.fire(global_position + Vector3.UP * 0.5, clampf(blast * 0.22, 1.6, 3.4), 11.0)
		# Diferido: dos tanques juntos se encienden en cadena sin recursión.
		_blast.call_deferred(c)
	else:
		FX.explosion(c, 4.0)
	shattered.emit(self)

func _blast(c: Vector3) -> void:
	for e: Node3D in EnemyRegistry.near(get_tree(), c, blast).duplicate():
		if not is_instance_valid(e) or not e.has_method(&"take_damage"):
			continue
		var d: float = e.global_position.distance_to(c)
		if d <= blast + 3.0:
			var away: Vector3 = (e.global_position - c).normalized()
			e.call(&"take_damage", blast_damage * clampf(1.0 - d / (blast + 6.0), 0.3, 1.0), e.global_position + Vector3.UP * 2.0,
				away * 16.0 + Vector3.UP * 6.0, true, c)
	for b: Node in get_tree().get_nodes_in_group(&"breakables"):
		if b != self and (b as Breakable).global_position.distance_to(c) <= blast * 0.8:
			(b as Breakable).take_damage(blast_damage)

func restore() -> void:
	health = max_health
	if broken:
		broken = false
		_apply()

func _apply() -> void:
	visible = not broken
	for ch: Node in get_children():
		if ch is CollisionShape3D:
			(ch as CollisionShape3D).set_deferred("disabled", broken)
	var map := ArenaMap.find(get_tree())
	if map != null:
		map.mark_box(global_transform, size, not broken)

static func restore_all(tree: SceneTree) -> void:
	for b: Node in tree.get_nodes_in_group(&"breakables"):
		(b as Breakable).restore()

## Rompe lo que haya a menos de r metros (pisotón, embestida o salto del Coloso).
static func smash(tree: SceneTree, at: Vector3, r: float) -> int:
	var n: int = 0
	for b: Node in tree.get_nodes_in_group(&"breakables"):
		var bb := b as Breakable
		if not bb.broken and Vector2(bb.global_position.x - at.x, bb.global_position.z - at.z).length() <= r + bb.size.x * 0.4:
			bb.shatter()
			n += 1
	return n
