class_name HordeWarmup
extends Node
## Deja TODO listo antes de jugar, con una barra de progreso: sonidos, modelos, datos, la horda
## completa, cada proyectil y cada efecto dibujados una vez (así sus shaders se compilan aquí).
## En la web, la pantalla de carga sigue puesta hasta que termina (window.gavWarm, shell.html).
##
## Construye los zombis del pool mientras el jugador está en el hangar (o en la cuenta
## atrás), de a uno por cuadro. Antes se creaban al aparecer: ~20 ms cada tirón en PC y
## varias veces más en un celular. El primero de cada tipo y un disparo de cada efecto
## se dibujan un instante frente a la cámara, tapados por el hangar, para que sus
## shaders se compilen aquí y no en plena pelea.

## Cuántos dejar listos por tipo (las oleadas altas llegan a 36 vivos).
const COUNT: Dictionary = {&"runner": 20, &"spitter": 7, &"brute": 5, &"drone": 5, &"guard": 4, &"boss": 1}
const SHOW_FRAMES: int = 3

## La cortina está puesta y se dibujan efectos de prueba: el hangar no puede apagar el mundo 3D
## (si lo apaga, no se compila nada aquí y los tirones vuelven en plena pelea).
static var drawing: bool = false

var director: WaveDirector
var done: bool = false
var _todo: Array[StringName] = []
var _shown: Array[Zombie] = []
var _show_left: int = 0
var _seen: Dictionary = {}
var _fx_done: bool = false

## Recursos ya cargados: quedan en memoria para que ningún `load` de la partida toque el disco.
static var _keep: Array[Resource] = []
const DIRS: PackedStringArray = ["res://audio/sfx/", "res://art/fx/", "res://art/mecha/", "res://art/style/", "res://art/models/", "res://data/"]
## Trabajo por cuadro con la cortina puesta (ms).
const BUDGET_MS: int = 28

var _paths: PackedStringArray = []
var _steps: Array[Callable] = []
var _total: float = 1.0
var _veil: CanvasLayer
var _fill: ColorRect
var _label: Label

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # el hangar entre oleadas pausa el árbol
	if RigMesh.enabled:
		if _keep.is_empty():
			for d: String in DIRS:
				_scan(d)
		_steps = [_fx_impacts, _fx_blasts, _fx_waves, _fx_shots, _fx_forms, _fx_loot, _fx_loose, _fx_mats]
		_raise_veil()
	for id: StringName in COUNT:
		if director._types.has(id):
			for i: int in maxi(int(COUNT[id]) - (director._pools[id] as Array).size(), 0):
				_todo.append(id)
	# Intercalados: si el jugador sale enseguida, ya hay alguno de cada tipo.
	var by: Dictionary = {}
	var order: Dictionary = {}
	for i: int in _todo.size():
		by[_todo[i]] = int(by.get(_todo[i], -1)) + 1
		order[i] = float(by[_todo[i]]) / float(COUNT[_todo[i]])
	var idx: Array = order.keys()
	idx.sort_custom(func(a: int, b: int) -> bool: return order[a] < order[b])
	var sorted: Array[StringName] = []
	for i: int in idx:
		sorted.append(_todo[i])
	_todo = sorted

func _scan(dir: String) -> void:
	for f: String in ResourceLoader.list_directory(dir):
		if f.ends_with("/"):
			_scan(dir + f)
		elif f.get_extension() in ["wav", "ogg", "mp3", "glb", "tres", "res", "gdshader"]:
			_paths.append(dir + f)

func _process(_delta: float) -> void:
	if _show_left > 0:
		_show_left -= 1
		if _show_left == 0:
			for z: Zombie in _shown:
				if z.is_free():
					z.visible = false
			_shown.clear()
		_progress()
		return
	var t0: int = Time.get_ticks_msec()
	while _show_left == 0:
		if not _paths.is_empty():
			_load_one()
		elif not _steps.is_empty():
			(_steps.pop_front() as Callable).call()
			_show_left = SHOW_FRAMES
		elif not _todo.is_empty():
			_make_one()
		else:
			_finish()
			return
		# Sin cortina (pruebas, o si alguien sigue jugando): uno por cuadro, como siempre.
		if _veil == null or Time.get_ticks_msec() - t0 >= BUDGET_MS:
			break
	_progress()

func _load_one() -> void:
	var p: String = _paths[-1]
	_paths.resize(_paths.size() - 1)
	var r: Resource = load(p)
	if r == null:
		return
	_keep.append(r)
	# En web cada sonido se copia al navegador la primera vez que suena: mejor ahora.
	if r is AudioStream and OS.has_feature("web") and (r as AudioStream).can_be_sampled():
		AudioServer.register_stream_as_sample(r as AudioStream)

func _make_one() -> void:
	var id: StringName = _todo.pop_front()
	var z: Zombie = director.add_to_pool(id)
	if not _seen.has(id):
		_seen[id] = true
		_show(z)
	if not _fx_done:
		_fx_done = true
		if _veil == null:
			_fx_impacts()

func _finish() -> void:
	done = true
	if _veil != null:
		FX.ribbon_clear_all()
		drawing = false
		var h := get_tree().get_first_node_in_group(&"hangar_screen") as HangarScreen
		HangarScreen.rest_world(h != null and h.is_open())
		if OS.has_feature("web"):
			JavaScriptBridge.eval("window.gavWarm = 1", true)
	queue_free()

func _exit_tree() -> void:
	if _veil != null:
		drawing = false
	if OS.has_feature("web") and _veil != null:
		JavaScriptBridge.eval("window.gavWarm = 1", true)   # cambio de escena a medias: no dejar la carga puesta

# ---------------------------------------------------------------- cortina
func _raise_veil() -> void:
	drawing = true
	HangarScreen.rest_world(false)   # los efectos de prueba tienen que dibujarse
	_total = float(_paths.size() * 0.25 + _steps.size() * 6 + _todo.size() * 3)
	_veil = CanvasLayer.new()
	_veil.layer = 127
	add_child(_veil)
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.05, 0.08)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veil.add_child(bg)
	_label = Label.new()
	_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_label.add_theme_font_size_override(&"font_size", 30)
	_veil.add_child(_label)
	var rail := ColorRect.new()
	rail.color = Color(0.3, 0.72, 1.0, 0.2)
	rail.set_anchors_preset(Control.PRESET_CENTER)
	rail.position = Vector2(-260.0, 60.0)
	rail.size = Vector2(520.0, 8.0)
	_veil.add_child(rail)
	rail.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	rail.offset_left = -260.0
	rail.offset_right = 260.0
	rail.offset_top = 60.0
	rail.offset_bottom = 68.0
	_fill = ColorRect.new()
	_fill.color = Color(1.0, 0.62, 0.2)
	_fill.size = Vector2(0.0, 8.0)
	rail.add_child(_fill)
	_progress()

var _shown_pct: int = -1
func _progress() -> void:
	if _veil == null:
		return
	var left: float = _paths.size() * 0.25 + _steps.size() * 6 + _todo.size() * 3
	var k: float = clampf(1.0 - left / _total, 0.0, 0.99)
	var pct: int = int(k * 100.0)
	if pct == _shown_pct:
		return
	_shown_pct = pct
	_fill.size.x = 520.0 * k
	_label.text = "PREPARANDO COMBATE  %d %%" % pct
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.gavWarm = %.2f" % k, true)

## Solo con el hangar delante: el jugador no debe ver zombis de prueba.
func _covered() -> bool:
	if _veil != null:
		return true
	var h := get_tree().get_first_node_in_group(&"hangar_screen") as HangarScreen
	return h != null and h.is_open()

func _front(dist: float) -> Vector3:
	var cam: Camera3D = get_viewport().get_camera_3d()
	return cam.global_position - cam.global_basis.z * dist if cam != null else Vector3.INF

func _show(z: Zombie) -> void:
	var p: Vector3 = _front(14.0)
	if p == Vector3.INF or not _covered():
		return
	z.global_position = p + Vector3.DOWN * z.data.height * 0.5
	z.visible = true
	_shown.append(z)
	_show_left = SHOW_FRAMES

func _spot(dist: float = 20.0) -> Vector3:
	var p: Vector3 = _front(dist)
	return p if p != Vector3.INF and _covered() else Vector3.INF

func _fx_impacts() -> void:
	var p: Vector3 = _spot()
	if p == Vector3.INF:
		return
	FX.impact(p, Vector3.UP, Color(1.0, 0.8, 0.4), false)
	FX.gore(p, Vector3.UP, true)
	FX.dust(p, 0.6)
	FX.shockwave(p, 2.0, Color(1.0, 0.5, 0.25))
	FX.beam(p, p + Vector3.UP, Color(0.5, 0.9, 1.0), 0.2)
	FX.ground_stain(p, 1.0)
	FX.hit_flash(p, 2.0, Color(1.0, 0.8, 0.4))
	FX.smoke(p, 2.0)
	CombatFX.fireball(p, 2.0)
	CombatFX.smoke_column(p, 2.0)
	CombatFX.burn_puff(p, 1.0)
	FX.shock_dome(p, 2.0)

func _fx_blasts() -> void:
	var p: Vector3 = _spot()
	if p == Vector3.INF:
		return
	FX.muzzle_flash(p, Vector3.UP, Color(1.0, 0.8, 0.4), true)
	FX.ground_crack(p, 2.0)
	FX.break_burst(p, Color(0.5, 1.0, 0.6))
	FX.charge_flash(p, Color(0.5, 0.9, 1.0), 1)
	FX.ignite(p, 2.0)
	FX.steam(p, 1.0)
	FX.casing(p, Vector3.UP, p.y - 2.0)
	WarDebris.instance().mark(p, Vector3.UP, 1.0)
	FX._flash_light(p, Color(1.0, 0.8, 0.5), 1.0, 6.0, 0.05)

func _fx_waves() -> void:
	var p: Vector3 = _spot()
	var m := _player()
	if p == Vector3.INF or m == null:
		return
	for i: int in 4:
		FX.ribbon_feed(m, 0, p + Vector3.RIGHT * i, 0.5, Color(0.5, 0.9, 1.0, 0.6))
	FireTrail.for_mecha(m)
	BurningWreck.fire(p, 1.0, 0.2)
	PlateDebris.launch_scrap(p, m, Vector3.UP)

## Cada forma de proyectil, sin daño ni choque.
func _fx_shots() -> void:
	var p: Vector3 = _spot(24.0)
	var m := _player()
	if p == Vector3.INF or m == null:
		return
	var i: int = 0
	for sh: String in ["", "missile", "shuriken", "beam", "shell"] + Array(ProjectileMesh.HANDLED):
		for l: float in [4.0, 0.4]:
			i += 1
			Projectile.fire(m, p + Vector3(0.4 * i - 3.0, 0.0, 0.0), Vector3.UP, 0.5, {"mask": 0, "damage": 0.0, "shape": sh, "size": 0.3, "length": l, "lifetime": 0.1})

## Las demás formas del robot elegido, un instante (vehículo y helicóptero).
func _fx_forms() -> void:
	var m := _player()
	if m == null or not _covered():
		return
	for f: Node3D in [m.jet_form, m.heli_form]:
		if f != null and not f.visible:
			f.visible = true
			_forms.append(f)
	get_tree().create_timer(0.0, true).timeout.connect(_hide_forms)

var _forms: Array[Node3D] = []
func _hide_forms() -> void:
	for i: int in 2:
		await get_tree().process_frame
	for f: Node3D in _forms:
		if is_instance_valid(f):
			f.visible = false
	_forms.clear()

func _fx_loot() -> void:
	var p: Vector3 = _spot()
	if p == Vector3.INF:
		return
	for k: PartPickup.Kind in [PartPickup.Kind.SHARD, PartPickup.Kind.CORE]:
		var pk := PartPickup.spawn(p, k)
		get_tree().create_timer(0.1, true).timeout.connect(pk.queue_free)

## Lo que solo aparece roto o en la mano: trozos de enemigo y de casco (usan el shader sin unir) y el
## escudo. Sin esto, el primer brazo arrancado congelaba 2 s la partida en la web.
func _fx_loose() -> void:
	var p: Vector3 = _spot(16.0)
	var m := _player()
	if p == Vector3.INF or m == null:
		return
	var mats: Array = []
	var bits: Array = []
	for id: StringName in director._types:
		var d: ZombieData = director._types[id]
		if Zombie.MODELS.has(id) and not d.boss:
			bits.append([Zombie._model_parts(Zombie.MODELS[id])[0].mesh, Zombie.create(d)])
			break
	for b: Array in bits:
		mats.append([b[0], (b[1] as Zombie)._body_material()])
		(b[1] as Zombie).free()
	for mi: Node in m.visual.find_children("*", "MeshInstance3D", true, false):
		var s := mi as MeshInstance3D
		if s.mesh != null and not s is RigMesh and RigMesh.mergeable(s) and s.get_active_material(0) is ShaderMaterial:
			mats.append([s.mesh, s.get_active_material(0)])
			break
	if m.loadout != null and m.loadout._mat != null:
		mats.append([Loadout._shield_mesh(), m.loadout._mat])
	for i: int in mats.size():
		var show := MeshInstance3D.new()
		show.mesh = mats[i][0]
		show.material_override = mats[i][1]
		add_child(show)   # se va con la cortina
		show.global_position = p + Vector3.RIGHT * (i * 2.0 - 2.0)

## Variantes de material que solo salen a mitad de pelea: hojas de energía, balas sin trazador, onda
## del tajo, halo de aturdido, estela de la hoja y líneas de velocidad. Godot comparte el shader entre
## materiales con las mismas opciones, así que basta una copia; `_keep` evita que se libere.
func _fx_mats() -> void:
	var p: Vector3 = _spot(12.0)
	if p == Vector3.INF:
		return
	var mats: Array[Material] = []
	for o: Array in [[true, false, false, false, false], [true, true, true, false, false], [true, false, false, true, false],
			[false, true, true, false, false], [false, false, true, false, false], [false, true, true, true, true]]:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.emission_enabled = o[0]
		if o[1]:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if o[2]:
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		if o[3]:
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.vertex_color_use_as_albedo = o[4]
		mats.append(m)
	for s: String in ["res://art/mecha/speed_streaks.gdshader", "res://art/mecha/thruster_plume.gdshader", "res://art/ui/cockpit.gdshader"]:
		var sm := ShaderMaterial.new()
		sm.shader = load(s)
		mats.append(sm)
	var ball := SphereMesh.new()
	ball.radial_segments = 6
	ball.rings = 3
	for i: int in mats.size():
		var mi := MeshInstance3D.new()
		mi.mesh = ball
		mi.material_override = mats[i]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		mi.global_position = p + Vector3.RIGHT * (i - 4.0)
		_keep.append(mats[i])
	# Nombre de los aliados y de los compañeros en línea.
	var l := Label3D.new()
	l.text = "ALIADO"
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.fixed_size = true
	l.no_depth_test = true
	add_child(l)
	l.global_position = p
	# Vidrio de la cabina: va detrás del fondo de la cortina.
	var glass := ColorRect.new()
	var gm := ShaderMaterial.new()
	gm.shader = load("res://art/ui/cockpit_glass.gdshader")
	glass.material = gm
	glass.size = Vector2(64.0, 64.0)
	_keep.append(gm)
	if _veil != null:
		_veil.add_child(glass)
		_veil.move_child(glass, 0)
	else:
		glass.free()

func _player() -> MechaController:
	return get_tree().get_first_node_in_group(&"player") as MechaController
