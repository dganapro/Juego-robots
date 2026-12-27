extends SceneTree
## Captura la arena desde varias cámaras y reporta llamadas de dibujo/objetos por vista.
## Uso (necesita GPU o xvfb + opengl3):
##   godot --path . --rendering-driver opengl3 -s res://tools/snap_arena.gd -- <prefijo_salida> [build]
## "build" = construir con ArenaBuilder en vivo (cambios sin regenerar escenas); por defecto carga Arena.tscn.
## Las llamadas de dibujo son válidas con render por software (dependen de la escena, no de la GPU).

const VIEWS: Array = [
	["avenida", Vector3(0.0, 9.0, 95.0), Vector3(0.0, 4.0, 0.0)],
	["plataformas", Vector3(-30.0, 14.0, 40.0), Vector3(-60.0, 6.0, -10.0)],
	["aterrizaje", Vector3(-30.0, 16.0, 85.0), Vector3(-48.0, 0.0, 62.0)],
	["muro", Vector3(60.0, 7.0, -80.0), Vector3(95.0, 6.0, -112.0)],
	["pasarela", Vector3(-40.0, 12.0, -95.0), Vector3(-30.0, 15.0, -120.0)],
	["aerea", Vector3(0.0, 120.0, 140.0), Vector3(0.0, 0.0, 0.0)],
	["mapa", Vector3(0.0, 330.0, 300.0), Vector3(0.0, 0.0, 20.0)],
	["planta", Vector3(26.0, 12.0, -100.0), Vector3(0.0, 9.0, -182.0)],
	["puerto", Vector3(118.0, 16.0, 40.0), Vector3(190.0, 6.0, -20.0)],
	["aerodromo", Vector3(-150.0, 14.0, 130.0), Vector3(-190.0, 4.0, 0.0)],
	["barrio", Vector3(10.0, 12.0, 112.0), Vector3(-30.0, 14.0, 190.0)],
	["caido", Vector3(-150.0, 12.0, -146.0), Vector3(-196.0, 11.0, -196.0)],
]

var _frames: int = 0
var _view: int = 0
var _cam: Camera3D
var _prefix: String
var _results: Array = []

func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	_prefix = args[0] if args.size() > 0 else "/tmp/arena"
	var arena: Node3D
	if args.size() > 1 and args[1] == "build":
		arena = ArenaBuilder.build()
	else:
		arena = (load("res://scenes/arena/Arena.tscn") as PackedScene).instantiate()
	get_root().add_child(arena)
	if OS.get_environment("CEL") != "":
		ArtStyle.set_style.call_deferred(ArtStyle.Style.CEL)
		ArtStyle.apply_scene.call_deferred(arena, true)
	# 3.er argumento opcional: familia de Decor/Industrial a ocultar ("todo" = todas) para medir su coste.
	if args.size() > 2:
		var ind: Node = arena.find_child("Industrial", true, false)
		if ind != null:
			for c: Node in ind.get_children():
				if args[2] == "todo" or c.name == args[2]:
					(c as Node3D).visible = false
	_cam = Camera3D.new()
	_cam.fov = 70.0
	_cam.far = 900.0
	get_root().add_child(_cam)
	_cam.current = true
	get_root().size = Vector2i(1280, 720)
	_frames = -2  # primera colocación en _process (el árbol aún no está listo aquí)

func _place() -> void:
	var v: Array = VIEWS[_view]
	_cam.look_at_from_position(v[1], v[2], Vector3.UP)
	_frames = 0

func _process(_d: float) -> bool:
	if _frames == -2:
		_place()
	_frames += 1
	if _frames < 6:
		return false
	var dc: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var obj: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	var prim: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var name: String = VIEWS[_view][0]
	_results.append("%s\tdraw_calls=%d\tobjetos=%d\tprimitivas=%d" % [name, dc, obj, prim])
	get_root().get_texture().get_image().save_png("%s_%s.png" % [_prefix, name])
	_view += 1
	if _view >= VIEWS.size():
		for r: String in _results:
			print(r)
		return true
	_place()
	return false
