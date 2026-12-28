class_name DefendTarget
extends StaticBody3D
## Lo que hay que defender (el reactor). Los enemigos lo persiguen como a un mecha.
## Va en la capa PLAYER: los disparos enemigos lo golpean y los del jugador lo atraviesan
## (detrás queda la estructura sólida de la arena).

signal destroyed
signal hurt(ratio: float)

var max_health: float = 2600.0
var health: float = 2600.0
var alive: bool = true
## Radio desde el que se le puede golpear.
var extent: float = 6.5

func setup(p_hp: float) -> void:
	max_health = p_hp
	health = p_hp
	alive = true

func _ready() -> void:
	collision_layer = CollisionLayers.PLAYER
	collision_mask = 0
	add_to_group(&"defend")
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(12.4, 18.0, 12.4)
	cs.shape = box
	cs.position = Vector3(0.0, 9.0, 0.0)
	add_child(cs)

func ratio() -> float:
	return clampf(health / max_health, 0.0, 1.0)

func take_damage(amount: float, hit: Vector3, _push: Vector3 = Vector3.ZERO, heavy: bool = false,
		_from: Vector3 = Vector3.ZERO, _poise: float = 1.0) -> void:
	if not alive or amount <= 0.0:
		return
	health = maxf(health - amount, 0.0)
	FX.impact(hit, Vector3.UP, Color(0.4, 0.95, 1.0), heavy)
	hurt.emit(ratio())
	if health <= 0.0:
		alive = false
		FX.explosion(global_position + Vector3.UP * 9.0, 16.0)
		BurningWreck.fire(global_position + Vector3.UP * 0.5, 3.4, 16.0)
		GameFeelManager.add_trauma(0.9, global_position, false)
		destroyed.emit()
