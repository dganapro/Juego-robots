class_name ProjectileMesh
extends RefCounted
## E14 · Mallas y materiales compartidos de la munición. La punta está en z = 0 y el cuerpo va hacia +Z.
##   "beam" haz · "plasma" bola alargada de fuego · "shell" proyectil pesado · "missile" misil con aletas

const HANDLED: PackedStringArray = ["beam", "plasma", "shell", "missile"]
static var _meshes: Dictionary = {}
static var _mats: Dictionary = {}
static var _metal: StandardMaterial3D

## Cuerpo de revolución: perfil de [z, radio, color opcional].
static func _lathe(st: SurfaceTool, profile: Array, seg: int) -> void:
	var length: float = maxf(float(profile[-1][0]) - float(profile[0][0]), 0.01)
	for i: int in profile.size() - 1:
		var a: Array = profile[i]
		var b: Array = profile[i + 1]
		var slope: float = (float(a[1]) - float(b[1])) / maxf(float(b[0]) - float(a[0]), 0.001)
		for k: int in seg:
			var q: Array = []
			for c: Array in [[a, k], [b, k], [b, k + 1], [a, k], [b, k + 1], [a, k + 1]]:
				q.append(c)
			for c: Array in q:
				var an: float = TAU * float(c[1]) / float(seg)
				var d := Vector3(cos(an), sin(an), 0.0)
				st.set_normal((d + Vector3(0.0, 0.0, slope)).normalized())
				st.set_uv(Vector2(float(c[1]) / float(seg), (float(c[0][0]) - float(profile[0][0])) / length))
				st.set_color(a[2] if a.size() > 2 else Color.WHITE)
				st.add_vertex(d * float(c[0][1]) + Vector3(0.0, 0.0, float(c[0][0])))

static func body(shape: String, size: float, length: float) -> ArrayMesh:
	var key: String = "%s_%.2f_%.2f" % [shape, size, length]
	if _meshes.has(key):
		return _meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r: float = size
	var l: float = maxf(length, size * 2.0)
	match shape:
		"missile":
			var hull := Color(0.80, 0.80, 0.78)
			var band := Color(0.86, 0.32, 0.08)
			var dark := Color(0.16, 0.17, 0.20)
			_lathe(st, [[0.0, 0.01, dark], [l * 0.08, r * 0.42, dark], [l * 0.18, r * 0.72, band], [l * 0.26, r * 0.80, hull],
				[l * 0.80, r * 0.80, band], [l * 0.88, r * 0.80, dark], [l, r * 0.55, dark], [l * 0.97, 0.01, dark]], 8)
			for i: int in 4:   # aletas, de doble cara
				var an: float = TAU * (float(i) + 0.5) / 4.0
				var d := Vector3(cos(an), sin(an), 0.0)
				var n: Vector3 = d.cross(Vector3.BACK)
				var p: Array[Vector3] = [d * r * 0.7 + Vector3(0, 0, l * 0.68), d * r * 2.0 + Vector3(0, 0, l * 0.90), d * r * 2.0 + Vector3(0, 0, l), d * r * 0.6 + Vector3(0, 0, l)]
				for tri: Array in [[0, 1, 2, 1.0], [0, 2, 3, 1.0], [2, 1, 0, -1.0], [3, 2, 0, -1.0]]:
					for k: int in 3:
						st.set_normal(n * float(tri[3]))
						st.set_uv(Vector2.ZERO)
						st.set_color(band if i % 2 == 0 else hull)
						st.add_vertex(p[tri[k]])
		"shell":
			_lathe(st, [[0.0, 0.01], [l * 0.12, r * 0.55], [l * 0.32, r * 0.85], [l * 0.6, r * 0.6], [l * 1.5, r * 0.22], [l * 2.2, 0.01]], 10)
		"beam":
			_lathe(st, [[0.0, 0.01], [l * 0.05, r * 0.7], [l * 0.35, r], [l * 1.2, r * 0.85], [l * 2.2, r * 0.45], [l * 2.8, 0.01]], 10)
		"plasma":
			_lathe(st, [[0.0, 0.01], [l * 0.06, r * 0.9], [l * 0.16, r * 1.3], [l * 0.34, r * 1.1], [l * 0.65, r * 0.55], [l, 0.01]], 10)
		"flame":
			_lathe(st, [[0.0, r * 0.45], [l * 0.18, r * 0.75], [l * 0.45, r * 0.5], [l, 0.01]], 8)
	_meshes[key] = st.commit()
	return _meshes[key]

static func glow(color: Color, core: float, flicker: float = 0.0) -> ShaderMaterial:
	var key: String = "%s_%.2f_%.1f" % [color.to_html(), core, flicker]
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://art/fx/bolt.gdshader")
		m.set_shader_parameter(&"tint", color)
		m.set_shader_parameter(&"core", core)
		m.set_shader_parameter(&"flicker", flicker)
		_mats[key] = m
	return _mats[key]

static func metal() -> StandardMaterial3D:
	if _metal == null:
		_metal = StandardMaterial3D.new()
		_metal.vertex_color_use_as_albedo = true
		_metal.metallic = 0.2
		_metal.roughness = 0.6
	return _metal
