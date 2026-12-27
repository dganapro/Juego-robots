class_name BossCinema
extends CanvasLayer
## Entrada y caída del Coloso con cámara propia. Se salta con cualquier botón o toque.
## El jugador no recibe daño mientras no ve su robot.

const INTRO_S: float = 4.2
const OUTRO_S: float = 2.6
const SKIP_AFTER: float = 0.5

var hud: HUD
var playing: String = ""    # "", "intro", "outro"
var _cam: Camera3D
var _boss: BossZombie
var _t: float = 0.0
var _last_ms: int = 0
var _at: Vector3
var _yaw: float = 0.0
var _bars: Array[ColorRect] = []
var _title: Label
var _sub: Label
var _booms: int = 0
var _hidden: Array[CanvasLayer] = []

func _init() -> void:
	name = "BossCinema"
	layer = 12
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

func _ready() -> void:
	for top: bool in [true, false]:
		var c := ColorRect.new()
		c.color = Color.BLACK
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.anchor_right = 1.0
		c.anchor_top = 0.0 if top else 0.88
		c.anchor_bottom = 0.12 if top else 1.0
		add_child(c)
		_bars.append(c)
	_title = _label(0.70, 64, Color(1.0, 0.34, 0.24))
	_sub = _label(0.79, 24, Color(1.0, 0.9, 0.82))

func _label(y: float, fs: int, col: Color) -> Label:
	var l := Label.new()
	l.anchor_left = 0.06
	l.anchor_right = 0.94
	l.anchor_top = y
	l.anchor_bottom = y
	l.add_theme_font_size_override(&"font_size", fs)
	l.add_theme_color_override(&"font_color", col)
	l.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override(&"outline_size", 10)
	add_child(l)
	return l

func bind(h: HUD) -> void:
	hud = h
	h.director.boss_spawned.connect(func(b: BossZombie) -> void:
		if not b.died.is_connected(_on_boss_died):
			b.died.connect(_on_boss_died)
		play(b, "intro"))

func _on_boss_died(z: Zombie) -> void:
	play(z as BossZombie, "outro")

func play(b: BossZombie, what: String) -> void:
	if playing != "":
		_end()
	_boss = b
	_at = b.global_position
	playing = what
	_t = 0.0
	_booms = 0
	_last_ms = Time.get_ticks_msec()
	var to: Vector3 = hud.mecha.global_position - _at
	_yaw = atan2(to.x, to.z)
	_cam = Camera3D.new()
	_cam.fov = 58.0
	_cam.far = hud.mecha.camera_rig.camera.far
	get_tree().root.add_child(_cam)
	_cam.make_current()
	visible = true
	_hidden.clear()
	for l: Node in [hud, hud.get_parent().get_node_or_null("TouchControls")]:
		if l is CanvasLayer and (l as CanvasLayer).visible:
			(l as CanvasLayer).visible = false
			_hidden.append(l)
	_title.text = b.data.display_name.to_upper() if what == "intro" else ""
	_sub.text = "PROTOTIPO PERDIDO · CUATRO PARTES ROMPIBLES" if what == "intro" else ""
	for a: Node in get_tree().get_nodes_in_group(&"allies"):   # que un aliado no tape el plano
		(a as Node3D).visible = false
	hud.mecha.invulnerable_time = maxf(hud.mecha.invulnerable_time, (INTRO_S if what == "intro" else OUTRO_S) + 0.8)
	if what == "intro":
		b.rotation.y = atan2(-to.x, -to.z)
		b.entering = true   # quieto, sin daño ni refuerzos que tapen el plano
		b._begin(&"roar")
	_process(0.0)

func _process(_delta: float) -> void:
	if playing == "":
		return
	if get_tree().paused:   # la pausa se ve encima; el plano espera
		_last_ms = Time.get_ticks_msec()
		return
	var now: int = Time.get_ticks_msec()   # reloj real: el cierre va en cámara lenta
	_t += minf((now - _last_ms) / 1000.0, 0.1)
	_last_ms = now
	var h: float = _boss.data.height if is_instance_valid(_boss) else 17.0
	if playing == "intro":
		var k: float = smoothstep(0.0, 1.0, _t / INTRO_S)
		# De los pies a la cara, abriéndose hacia un lado.
		_shot(_yaw - 0.5 + 0.9 * k, lerpf(h * 1.25, h * 2.1, k), lerpf(1.6, h * 0.55, k), lerpf(h * 0.5, h * 0.66, k))
		_title.modulate.a = clampf((_t - 1.1) / 0.3, 0.0, 1.0)
		_sub.modulate.a = clampf((_t - 1.6) / 0.3, 0.0, 1.0)
		if _t >= INTRO_S:
			_end()
	else:
		if _t < OUTRO_S - 0.5 and not NetSession.is_online():
			Engine.time_scale = 0.35
		if _t > 0.45 * (_booms + 1) and _booms < 4:
			_booms += 1
			var a: float = _booms * 2.1
			FX.explosion(_at + Vector3(cos(a) * 4.0, 4.0 + _booms * 2.4, sin(a) * 4.0), 4.5)
		var k: float = smoothstep(0.0, 1.0, _t / OUTRO_S)
		_shot(_yaw + 0.4 + 0.7 * k, h * lerpf(1.5, 2.3, k), h * lerpf(0.35, 0.8, k), h * 0.4)
		if _t >= OUTRO_S:
			_end()

func _shot(yaw: float, dist: float, y: float, look: float) -> void:
	var from: Vector3 = _at + Vector3(sin(yaw) * dist, y, cos(yaw) * dist)
	var to: Vector3 = _at + Vector3.UP * look
	# Si un edificio tapa el plano, la cámara se acerca hasta librarlo.
	var q := PhysicsRayQueryParameters3D.create(to, from, CollisionLayers.SCENERY)
	var hit: Dictionary = _cam.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		from = (hit.position as Vector3).move_toward(to, 1.2)
	_cam.look_at_from_position(from, to, Vector3.UP)

func _input(e: InputEvent) -> void:
	if playing == "" or _t < SKIP_AFTER or get_tree().paused:
		return
	var press: bool = (e is InputEventKey or e is InputEventMouseButton or e is InputEventJoypadButton or e is InputEventScreenTouch) and e.is_pressed()
	if press and not e.is_action(&"ui_cancel") and not e.is_action(&"pause"):
		_end()

func _end() -> void:
	if playing == "outro" or Engine.time_scale < 0.99:
		# La pausa de impacto guarda la escala anterior: también se corrige, o volvería a lenta.
		GameFeelManager._base_time_scale = 1.0
		Engine.time_scale = 1.0
	if is_instance_valid(_boss):
		_boss.entering = false
	playing = ""
	visible = false
	for l: CanvasLayer in _hidden:
		if is_instance_valid(l):
			l.visible = true
	_hidden.clear()
	if is_inside_tree():
		for a: Node in get_tree().get_nodes_in_group(&"allies"):
			(a as Node3D).visible = true
	if is_instance_valid(_cam):
		_cam.queue_free()
	_cam = null
	if is_instance_valid(hud) and is_instance_valid(hud.mecha):
		hud.mecha.camera_rig.camera.make_current()

func _exit_tree() -> void:
	if playing != "":
		_end()
