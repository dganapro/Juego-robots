extends Node
## Hornea el cuerpo de cada enemigo en una sola malla por piezas rígidas, con niveles de detalle
## (RigMesh la mueve). Correr tras cambiar un .glb de art/models/enemies:
##   godot --headless --path godot res://tools/bake_rigs.tscn
## CUSTOM0.x = número de pieza; los vértices quedan en el espacio de la suya.

const OUT: String = "res://art/models/enemies/%s_rig.res"

func _ready() -> void:
	for id: StringName in Zombie.MODELS:
		var model: String = Zombie.MODELS[id]
		var vs := PackedVector3Array()
		var ns := PackedVector3Array()
		var cs := PackedColorArray()
		var us := PackedVector2Array()
		var c0 := PackedFloat32Array()
		var idx := PackedInt32Array()
		var bone: int = 0
		for d: Dictionary in Zombie._model_parts(model):
			var m: Mesh = d.mesh
			for s: int in m.get_surface_count():
				var a: Array = m.surface_get_arrays(s)
				var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
				var base: int = vs.size()
				vs.append_array(v)
				ns.append_array(a[Mesh.ARRAY_NORMAL])
				cs.append_array(a[Mesh.ARRAY_COLOR])
				us.append_array(a[Mesh.ARRAY_TEX_UV])
				var at: int = c0.size()
				c0.resize(at + v.size())
				for i: int in range(at, c0.size()):
					c0[i] = bone
				for i: int in a[Mesh.ARRAY_INDEX]:
					idx.append(base + i)
			bone += 1
		var out: Array = []
		out.resize(Mesh.ARRAY_MAX)
		out[Mesh.ARRAY_VERTEX] = vs
		out[Mesh.ARRAY_NORMAL] = ns
		out[Mesh.ARRAY_COLOR] = cs
		out[Mesh.ARRAY_TEX_UV] = us
		out[Mesh.ARRAY_CUSTOM0] = c0
		out[Mesh.ARRAY_INDEX] = idx
		var im := ImporterMesh.new()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, out, [], {}, null, "", Mesh.ARRAY_CUSTOM_R_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		im.generate_lods(60.0, 25.0, [])
		var lods: Array = []
		for l: int in im.get_surface_lod_count(0):
			lods.append(im.get_surface_lod_indices(0, l).size() / 3)
		var mesh: ArrayMesh = im.get_mesh()
		var err: int = ResourceSaver.save(mesh, OUT % model, ResourceSaver.FLAG_COMPRESS)
		print("%s: %d huesos, %d vértices, %d triángulos, niveles %s, error %d" % [model, bone, vs.size(), idx.size() / 3, lods, err])
	get_tree().quit()
