class_name ArenaMap
extends Node3D
## Raíz de la arena: límites y rejilla de caminos para los enemigos de tierra.
## La rejilla la hornea ArenaBuilder (cuántos sólidos pisan cada celda) y viaja en Arena.tscn:
## no hay consultas de física al cargar. Cuando algo se rompe (Breakable), open_box() abre el paso.

## Media arena en metros: los muros están en ±HALF.
const HALF: float = 240.0
## Techo de vuelo (m). Resistencia conserva el de siempre: el TOP compara partidas iguales.
const SKY: float = 140.0
const SKY_ENDURANCE: float = 70.0
static var sky: float = SKY

## Sectores que se despejan uno tras otro (misión "sweep"): [nombre, centro, radio, "ve a…"].
const CENTER: int = 0
const SECTORS: Array = [
	["CENTRO", Vector3(0.0, 0.0, 0.0), 125.0, "VE AL CENTRO"],
	["PUERTO SECO", Vector3(180.0, 0.0, 0.0), 85.0, "VE AL PUERTO SECO"],
	["BARRIO ALTO", Vector3(0.0, 0.0, 165.0), 85.0, "VE AL BARRIO ALTO"],
	["AERÓDROMO", Vector3(-180.0, 0.0, 0.0), 90.0, "VE AL AERÓDROMO"],
	["PLANTA NORTE", Vector3(0.0, 0.0, -160.0), 85.0, "VE A LA PLANTA NORTE"],
]
const CELL: float = 4.0
const N: int = 120
## Radio del cuerpo que tiene que caber por el paso (m).
const AGENT: float = 2.2

## Sólidos que ocupan cada celda (fila = z, columna = x).
@export var blocked: PackedByteArray = []

var _grid: AStarGrid2D

func _ready() -> void:
	add_to_group(&"arena_map")
	if RigMesh.enabled:
		StaticBatch.apply(self)
	_grid = AStarGrid2D.new()
	_grid.region = Rect2i(0, 0, N, N)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.jumping_enabled = true
	_grid.update()
	if blocked.size() != N * N:
		blocked = PackedByteArray()
		blocked.resize(N * N)
	for i: int in blocked.size():
		if blocked[i] > 0:
			_grid.set_point_solid(Vector2i(i % N, i / N), true)

static func find(tree: SceneTree) -> ArenaMap:
	return tree.get_first_node_in_group(&"arena_map") as ArenaMap

static func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(clampi(floori((p.x + HALF) / CELL), 0, N - 1), clampi(floori((p.z + HALF) / CELL), 0, N - 1))

static func center_of(c: Vector2i) -> Vector3:
	return Vector3((c.x + 0.5) * CELL - HALF, 0.0, (c.y + 0.5) * CELL - HALF)

func is_open(p: Vector3) -> bool:
	return not _grid.is_point_solid(cell_of(p))

## Celda libre más cercana (hasta 5 celdas); la misma si no hay.
func _free_cell(c: Vector2i) -> Vector2i:
	if not _grid.is_point_solid(c):
		return c
	for r: int in range(1, 6):
		var best := Vector2i(-1, -1)
		var best_d: int = 1 << 20
		for dx: int in range(-r, r + 1):
			for dy: int in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var q := c + Vector2i(dx, dy)
				if _grid.is_in_boundsv(q) and not _grid.is_point_solid(q) and dx * dx + dy * dy < best_d:
					best_d = dx * dx + dy * dy
					best = q
		if best.x >= 0:
			return best
	return c

## Punto abierto más cercano a p, a ras de suelo.
func open_near(p: Vector3) -> Vector3:
	var c := cell_of(p)
	var f := _free_cell(c)
	return Vector3(p.x, 0.0, p.z) if f == c else center_of(f)

## Camino a ras de suelo entre dos puntos, sin el punto de partida. Vacío si no hace falta o no hay.
func route(from: Vector3, to: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	var a := _free_cell(cell_of(from))
	var b := _free_cell(cell_of(to))
	if a == b:
		return out
	for c: Vector2i in _grid.get_id_path(a, b, true).slice(1):
		out.append(center_of(c))
	return out

## Celdas que pisa una caja girada (tamaño completo), ensanchada con el radio del cuerpo.
static func cells_under(xf: Transform3D, size: Vector3) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var half := Vector2(size.x * 0.5 + AGENT, size.z * 0.5 + AGENT)
	var bx := Vector2(xf.basis.x.x, xf.basis.x.z).normalized()
	var bz := Vector2(xf.basis.z.x, xf.basis.z.z).normalized()
	var o := Vector2(xf.origin.x, xf.origin.z)
	var r: float = half.length()
	var lo := cell_of(Vector3(o.x - r, 0.0, o.y - r))
	var hi := cell_of(Vector3(o.x + r, 0.0, o.y + r))
	for z: int in range(lo.y, hi.y + 1):
		for x: int in range(lo.x, hi.x + 1):
			var c := center_of(Vector2i(x, z))
			var d := Vector2(c.x, c.z) - o
			if absf(d.dot(bx)) <= half.x and absf(d.dot(bz)) <= half.y:
				out.append(Vector2i(x, z))
	return out

## Suma (o resta, al romperse) una caja sólida.
func mark_box(xf: Transform3D, size: Vector3, add: bool) -> void:
	for c: Vector2i in cells_under(xf, size):
		var i: int = c.y * N + c.x
		blocked[i] = clampi(blocked[i] + (1 if add else -1), 0, 255)
		if _grid != null:
			_grid.set_point_solid(c, blocked[i] > 0)
