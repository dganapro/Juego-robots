class_name PixelActors
extends MeshInstance3D
## Envía al shader de píxel los personajes cercanos (cilindros: pies, radio, alto).

const MAX_ACTORS: int = 24
const MAX_DIST: float = 70.0

func _init() -> void:
	process_priority = 1000  # después de cámara y personajes
	process_mode = Node.PROCESS_MODE_ALWAYS

func _process(_delta: float) -> void:
	var cam := get_parent() as Camera3D
	if cam == null or not cam.current:
		return
	var found: Array = []
	var from: Vector3 = cam.global_position
	for g: StringName in [&"player", &"allies"]:
		for n: Node in get_tree().get_nodes_in_group(g):
			var m := n as MechaController
			if m != null and m.is_visible_in_tree():
				found.append([from.distance_squared_to(m.global_position) - 1e6, m.get_global_transform_interpolated().origin, 6.0, 12.0])
	for e: Variant in EnemyRegistry._list:
		if is_instance_valid(e) and (e as Node3D).is_visible_in_tree():
			var p: Vector3 = (e as Node3D).get_global_transform_interpolated().origin
			var d: float = from.distance_squared_to(p)
			if d < MAX_DIST * MAX_DIST:
				found.append([d, p, 3.4, 8.5])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var pos: Array[Vector4] = []
	var hs := PackedFloat32Array()
	for i: int in mini(found.size(), MAX_ACTORS):
		var o: Vector3 = found[i][1]
		pos.append(Vector4(o.x, o.y, o.z, found[i][2]))
		hs.append(found[i][3])
	var count: int = pos.size()
	while pos.size() < MAX_ACTORS:
		pos.append(Vector4.ZERO)
		hs.append(0.0)
	var mat := material_override as ShaderMaterial
	mat.set_shader_parameter(&"actors", pos)
	mat.set_shader_parameter(&"heights", hs)
	mat.set_shader_parameter(&"actor_count", count)
	mat.set_shader_parameter(&"cell", ArtStyle.pixel_cell(float(get_tree().root.size.y)))
