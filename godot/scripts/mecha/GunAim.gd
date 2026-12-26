class_name GunAim
extends RefCounted
## E9 · Soportes que apuntan: cada cañón de un vehículo (y las torretas de hombro del TITÁN-01)
## cuelga de un pivote que gira hacia la mira con su velocidad y sus topes. El disparo sale por el
## eje del cañón (WeaponSystem), así que lo que el soporte no alcanza, no se puede disparar.
## Solo mueve el pivote; el retroceso lo hace el soporte que cuelga de él (WeaponSystem._recoil).

const META: StringName = &"gun_aim"

var _guns: Array[Dictionary] = []
## Segundos con las torretas elevadas (andanada del TITÁN-01).
var elevate_t: float = 0.0

## Pivote con −Z en la dirección de reposo del cañón. yaw y pitch en grados [mín, máx]; yaw + = izquierda.
static func make(parent: Node, n: String, rest: Transform3D, yaw: Vector2, pitch: Vector2, speed_deg: float, turret: bool = false) -> Node3D:
	var p := Node3D.new()
	p.name = n
	parent.add_child(p)
	setup(p, rest, yaw, pitch, speed_deg, turret)
	return p

static func setup(p: Node3D, rest: Transform3D, yaw: Vector2, pitch: Vector2, speed_deg: float, turret: bool = false) -> void:
	p.transform = rest
	p.set_meta(META, {"rest": rest, "yaw": yaw * (PI / 180.0), "pitch": pitch * (PI / 180.0), "speed": deg_to_rad(speed_deg), "turret": turret})

## Base con −Z hacia 'axis' y el resto lo más derecho posible.
static func facing(axis: Vector3) -> Basis:
	return Basis.looking_at(axis, Vector3.UP if absf(axis.normalized().y) < 0.95 else Vector3.BACK)

func bind(visual: Node3D) -> void:
	_guns.clear()
	for n: Node in visual.find_children("*", "Node3D", true, false):
		if n.has_meta(META):
			var g: Dictionary = (n.get_meta(META) as Dictionary).duplicate()
			g.node = n
			g.y = 0.0
			g.p = 0.0
			g.goal_y = 0.0
			g.goal_p = 0.0
			g.off = 0.0
			g.out = 0.0
			_guns.append(g)

## rest_only: vuelve al reposo (plegado en curso).
func update(delta: float, target: Vector3, rest_only: bool) -> void:
	elevate_t = maxf(elevate_t - delta, 0.0)
	for g: Dictionary in _guns:
		var node: Node3D = g.node
		if not is_instance_valid(node):
			continue
		var step: float = float(g.speed) * delta
		var yr: Vector2 = g.yaw
		var full: bool = yr.y - yr.x > TAU - 0.1
		var want_y: float = 0.0
		var want_p: float = 0.0
		g.off = 0.0
		if rest_only:
			step = 14.0 * delta
		elif node.is_visible_in_tree():
			var l: Vector3 = ((node.get_parent() as Node3D).global_transform * (g.rest as Transform3D)).affine_inverse() * target
			want_y = atan2(-l.x, -l.z)
			want_p = atan2(l.y, Vector2(l.x, l.z).length())
			if elevate_t > 0.0 and g.turret:
				want_p = maxf(want_p, 0.7)
			var cy: float = want_y if full else _nearest(want_y, yr)
			var cp: float = clampf(want_p, (g.pitch as Vector2).x, (g.pitch as Vector2).y)
			g.off = maxf(absf(angle_difference(want_y, cy)), absf(want_p - cp))   # lo que el soporte no alcanza
			want_y = cy
			want_p = cp
		g.goal_y = want_y
		g.goal_p = want_p
		if full:
			var d: float = angle_difference(float(g.y), want_y)
			g.y = wrapf(float(g.y) + clampf(d, -step, step), -PI, PI)
		else:
			g.y = move_toward(float(g.y), want_y, step)
		g.p = move_toward(float(g.p), want_p, step)
		var slide: Vector3 = g.get("slide", Vector3.ZERO)     # riel: la pieza sale del casco antes de usarse
		g.out = move_toward(float(g.out), 0.0 if rest_only or not node.is_visible_in_tree() else 1.0, delta * 3.0)
		node.transform = Transform3D(Basis.IDENTITY, slide * smoothstep(0.0, 1.0, float(g.out))) * (g.rest as Transform3D) * Transform3D(Basis(Vector3.UP, float(g.y)) * Basis(Vector3.RIGHT, float(g.p)), Vector3.ZERO)

## El tope más cercano por ángulo (sin cruzar la zona muerta: g.y se mueve en línea entre topes).
static func _nearest(a: float, r: Vector2) -> float:
	for w: float in [a, a + TAU, a - TAU]:
		if w >= r.x and w <= r.y:
			return w
	return r.x if absf(angle_difference(a, r.x)) < absf(angle_difference(a, r.y)) else r.y

## Soporte del que cuelga una boca ({} si va en un brazo o fija).
func of(muzzle: Node3D) -> Dictionary:
	for g: Dictionary in _guns:
		if is_instance_valid(g.node) and (g.node as Node3D).is_ancestor_of(muzzle):
			return g
	return {}

static func settled(g: Dictionary) -> bool:
	return absf(angle_difference(float(g.y), float(g.goal_y))) < 0.07 and absf(float(g.p) - float(g.goal_p)) < 0.07
