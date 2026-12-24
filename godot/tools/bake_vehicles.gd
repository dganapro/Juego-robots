extends Node
## Hornea las formas de vehículo de E8: pliega cada robot con VehicleMorph y junta todo lo que se ve
## (menos ruedas y armas, que siguen sueltas) en vehicle.res / heli.res.
##   godot --headless --path . res://tools/bake_vehicles.tscn [-- id …]
func _ready() -> void:
	var ids: PackedStringArray = OS.get_cmdline_user_args()
	for id: StringName in VehicleMorph.SPECS:
		if ids.is_empty() or ids.has(String(id)):
			for fname: String in VehicleMorph.SPECS[id]:
				_bake(id, fname)
	get_tree().quit()

func _bake(id: StringName, fname: String) -> void:
	var data := load("res://data/chassis/%s.tres" % id) as ChassisData
	var v: Node3D = ChassisBuilder.build_visual(data)
	add_child(v)
	var mesh: ArrayMesh = VehicleBaker.bake(v, data, fname)
	var path: String = VehicleMorph.baked_path(data.model_set, fname)
	var err: int = ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)
	var tris: int = 0
	for i: int in mesh.get_surface_count():
		tris += mesh.surface_get_array_index_len(i) / 3
	print("BAKE %s %s: %d superficies, %d triángulos, %d KB (%d)" % [id, fname, mesh.get_surface_count(), tris, FileAccess.get_file_as_bytes(path).size() / 1024, err])
	var kit := v.get_node(NodePath(VehicleMorph.KIT_NAME)) as Node3D
	for mz: String in ["Muzzle_Primary", "Muzzle_PrimaryB", "Muzzle_Secondary"]:
		var mn := v.find_child(mz, true, false) as Node3D
		if mn != null:
			print("   %s en %s" % [mz, kit.transform.affine_inverse() * ModelLibrary.xform_to(mn, v).origin])
	v.free()
