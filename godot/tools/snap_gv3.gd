extends Node
## Retratos del GV-3 en estilo cómic. -- <prefijo> [chasis] [daño: 1, sin daño: 0] [robot|caza|guardian]
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	ArtStyle.set_style(ArtStyle.Style.CEL)
	Settings.quality = Settings.Quality.HIGH
	var arena := (load("res://scenes/arena/Arena.tscn") as PackedScene).instantiate() as Node3D
	add_child(arena)
	Settings.apply()
	get_tree().root.msaa_3d = Viewport.MSAA_4X
	ArtStyle.apply_environment(arena)
	var v := ChassisBuilder.build_visual(load("res://data/chassis/%s.tres" % (a[1] if a.size() > 1 else "gv3")) as ChassisData)
	add_child(v)
	v.position = Vector3(-3, 0, 6)
	v.rotation.y = PI
	for n: Node in v.find_children("*", "MeshInstance3D", true, false):
		for i: int in (n as MeshInstance3D).get_surface_override_material_count():
			var sm := (n as MeshInstance3D).get_surface_override_material(i) as ShaderMaterial
			if sm != null and a.size() > 2 and a[2] == "1":
				sm.set_shader_parameter(&"zone_damage", PackedFloat32Array([0.4, 0.7, 1.0, 0.2, 0.9, 0.3]))
	for s: String in ["L", "R"]:
		var k: float = -1.0 if s == "L" else 1.0
		(v.find_child("Shoulder_" + s, true, false) as Node3D).rotation = Vector3(0.15, 0, k * 0.16)
		(v.find_child("Elbow_" + s, true, false) as Node3D).rotation.x = 0.55
		(v.find_child("Hip_" + s, true, false) as Node3D).rotation = Vector3(0.22 - 0.1 * k, 0, k * 0.09)
		(v.find_child("Knee_" + s, true, false) as Node3D).rotation.x = -0.4
		(v.find_child("Ankle_" + s, true, false) as Node3D).rotation = Vector3(0.18 + 0.1 * k, 0, -k * 0.09)
	var form: String = a[3] if a.size() > 3 else "robot"
	if form != "robot":
		var frame := v.find_child("Airframe", true, false) as Node3D
		var fold := TransformFold.create(v, 8.0, frame.position.y)
		fold.apply(1.0 if form == "caza" else 0.0, 0.0 if form == "caza" else 1.0)
	var cam := Camera3D.new()
	cam.fov = 38
	add_child(cam)
	cam.current = true
	ArtStyle.attach_pixel(cam)
	var i := 0
	for d: Vector3 in [Vector3(-8.5, 3.6, 12.0), Vector3(9, 7.0, -11.5), Vector3(13.5, 4.5, 3.5)]:
		var hs: float = (load("res://data/chassis/%s.tres" % (a[1] if a.size() > 1 else "gv3")) as ChassisData).height / 8.0
		cam.look_at_from_position(v.position + d * hs * 1.12, v.position + Vector3(0, 4.7 * hs, 0))
		for k: int in 5:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s_%d.png" % [a[0], i])
		i += 1
	cam.fov = 14
	cam.look_at_from_position(v.position + Vector3(-7, 7.2, 13.0), v.position + Vector3(0, 6.6, 0))
	for k: int in 5:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(a[0] + "_3.png")
	print("DC=", MeshMerge.surface_count(v))
	get_tree().quit()
