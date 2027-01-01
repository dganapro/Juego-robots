class_name EnemyRegistry
extends RefCounted
## Acceso barato a los enemigos activos. Antes cada zombi (y cada arma) recorría
## el grupo "enemies" en cada tick: O(n²) y un Array nuevo por llamada.
## Ahora la lista se construye UNA vez por tick de física y se comparte, y una
## rejilla espacial (celdas de 8 m) responde "vecinos cercanos" en O(k).

const CELL: float = 8.0

static var _frame: int = -1
static var _list: Array[Node3D] = []
static var _grid: Dictionary = {}       # Vector2i → Array[Node3D]
static var _grid_frame: int = -1

static func all(tree: SceneTree) -> Array[Node3D]:
	var f: int = Engine.get_physics_frames()
	if f != _frame:
		_frame = f
		_list.clear()
		for n: Node in tree.get_nodes_in_group(&"enemies"):
			var e := n as Node3D
			if e != null:
				_list.append(e)
	return _list

static func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))

static func _build_grid(tree: SceneTree) -> void:
	var f: int = Engine.get_physics_frames()
	if f == _grid_frame:
		return
	_grid_frame = f
	# Solo las celdas usadas: en el mapa grande las visitadas pasaban de mil y vaciarlas todas
	# en cada tick costaba más que llenarlas.
	_grid.clear()
	for e: Node3D in all(tree):
		var c: Vector2i = _cell(e.global_position)
		var cell: Variant = _grid.get(c)
		if cell == null:
			_grid[c] = [e]
		else:
			(cell as Array).append(e)

## Llama a 'out' con los enemigos de las celdas que tocan el radio.
## Devuelve un Array reutilizado (no guardarlo entre ticks).
static var _near: Array[Node3D] = []
static func near(tree: SceneTree, pos: Vector3, radius: float) -> Array[Node3D]:
	_build_grid(tree)
	_near.clear()
	var r: int = ceili(radius / CELL)
	var c: Vector2i = _cell(pos)
	for dx: int in range(-r, r + 1):
		for dz: int in range(-r, r + 1):
			var arr: Variant = _grid.get(c + Vector2i(dx, dz))
			if arr != null:
				for e: Node3D in arr:
					_near.append(e)
	return _near
