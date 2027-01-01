class_name ArtStyle
extends RefCounted
## E5 (prueba de estilo): aspecto pintado al atardecer, intercambiable en caliente.
## Los shaders del juego se transforman EN MEMORIA (se inyecta la luz por bandas), así
## todo material presente o futuro cambia sin tocar chasis, zombis ni arena, y
## CLASSIC devuelve el código original.

enum Style { CLASSIC, PAINTED, PAINTED_PIXEL, CEL }

const TOON: String = "res://art/style/toon_common.gdshaderinc"
## shader → [fuerza del contraluz, saturación, gamma de aclarado, código extra]
const TARGETS: Dictionary = {
	"res://art/mecha/mecha_hull.gdshader": [1.5, 1.4, 0.95, "METALLIC = 0.0; ROUGHNESS = clamp(ROUGHNESS, 0.25, 0.8); SPECULAR = 0.0; RIM = 0.0; EMISSION *= mix(1.0, 0.35, clamp(seam * (1.0 - overdrive), 0.0, 1.0));"],
	"res://art/zombie/zombie_skin.gdshader": [1.2, 1.7, 0.62, "ALBEDO *= vec3(1.02, 1.22, 0.84); ROUGHNESS = 0.9; SPECULAR = 0.0; RIM = 0.0;"],
	"res://art/zombie/enemy_body.gdshader": [1.2, 1.25, 0.85, "METALLIC = 0.0; SPECULAR = 0.0; RIM = 0.0;"],
	"res://art/env/concrete.gdshader": [0.0, 1.0, 0.92, "ALBEDO *= vec3(1.0, 0.93, 0.88); ROUGHNESS = 1.0; SPECULAR = 0.0;"],
	"res://art/env/steel.gdshader": [0.0, 1.35, 0.85, "METALLIC = 0.0; ROUGHNESS = 0.9; SPECULAR = 0.0;"],
	"res://art/env/asphalt.gdshader": [0.0, 0.9, 0.66, """ALBEDO *= vec3(0.92, 0.90, 1.08);
	float gv = fbm(vec3(wpos.xz * 0.045, 40.0)) + 0.12 * vnoise(wpos * 1.9);
	float gm = smoothstep(0.585, 0.60, gv) * smoothstep(road_half_width - 1.0, road_half_width + 5.0, abs(wpos.x) + 6.0 * vnoise(wpos * 0.21));
	vec3 grass = mix(vec3(0.56, 0.33, 0.10), vec3(0.74, 0.47, 0.14), smoothstep(0.48, 0.52, vnoise(wpos * vec3(0.9, 1.0, 2.6))));
	ALBEDO = mix(ALBEDO, grass, gm * step(0.6, wnorm.y));
	ROUGHNESS = 1.0; SPECULAR = 0.0;"""],
}

## CEL: cómic nítido (sombras de tinta, arena ocre, cielo turquesa a ámbar).
const CEL_TARGETS: Dictionary = {
	"res://art/mecha/mecha_hull.gdshader": [1.3, 1.30, 1.18, "ALBEDO *= 0.88 / (1.0 - seam * panel_depth * 0.75); METALLIC = 0.0; ROUGHNESS = clamp(ROUGHNESS, 0.2, 0.97); SPECULAR = 0.0; RIM = 0.0; EMISSION *= mix(1.0, 0.45, clamp(seam * (1.0 - overdrive), 0.0, 1.0));"],
	"res://art/zombie/zombie_skin.gdshader": [1.2, 1.35, 0.95, "ALBEDO *= vec3(1.10, 1.08, 0.82); ROUGHNESS = 0.8; SPECULAR = 0.0; RIM = 0.0;"],
	"res://art/zombie/enemy_body.gdshader": [1.2, 1.12, 0.95, "METALLIC = 0.0; SPECULAR = 0.0; RIM = 0.0; EMISSION += ALBEDO * 0.25;"],
	"res://art/env/concrete.gdshader": [0.0, 1.0, 1.12, "ALBEDO *= vec3(1.0, 0.95, 0.88); ALBEDO = mix(ALBEDO, vec3(0.80, 0.45, 0.13), smoothstep(3.2, 0.0, wpos.y + 1.6 * fbm(wpos * 0.25)) * 0.75); ROUGHNESS = 1.0; SPECULAR = 0.0;"],
	"res://art/env/steel.gdshader": [0.0, 1.35, 1.05, "METALLIC = 0.0; ROUGHNESS = 0.7; SPECULAR = 0.0;"],
	"res://art/env/asphalt.gdshader": [0.0, 0.9, 0.86, """ALBEDO *= vec3(1.12, 1.0, 0.92);
	float gv = fbm(vec3(wpos.xz * 0.035, 40.0)) + 0.05 * vnoise(wpos * 1.1);
	float gm = smoothstep(0.455, 0.475, gv + 0.10 * smoothstep(road_half_width - 3.0, road_half_width + 14.0, abs(wpos.x)) - 0.05);
	float ripple = smoothstep(0.46, 0.54, vnoise(vec3(wpos.x * 0.10 + wpos.z * 0.05, 3.0, wpos.z * 0.75 + 2.0 * vnoise(wpos * 0.12))));
	vec3 sand = mix(vec3(0.64, 0.36, 0.13), vec3(0.73, 0.44, 0.17), ripple);
	ALBEDO = mix(ALBEDO, sand, gm * step(0.6, wnorm.y));
	ROUGHNESS = 1.0; SPECULAR = 0.0;"""],
}

## Añadido por shader en la noche de neón. Solo emisión y tono: ninguna luz nueva.
const NEON_COMMON: String = """
	vec3 nz_c = vec3(0.05, 0.75, 1.0); vec3 nz_m = vec3(1.0, 0.10, 0.62); vec3 nz_a = vec3(1.0, 0.55, 0.10);"""
const NEON_EXTRA: Dictionary = {
	"res://art/env/concrete.gdshader": """
	ALBEDO = mix(vec3(dot(ALBEDO, vec3(0.33))), ALBEDO, 0.35) * vec3(0.34, 0.42, 0.72);
	float nz_h = hash13(vec3(floor(wpos.xz / 26.0), 5.0));
	vec3 nz_t = nz_h < 0.45 ? nz_c : (nz_h < 0.85 ? nz_m : nz_a);
	float nz_up = smoothstep(2.4, 3.2, wpos.y);
	EMISSION += nz_t * edge * nz_up * 1.5;
	if (windows > 0.0 && abs(wnorm.y) < 0.5) {
		vec2 nw = (abs(wnorm.x) > abs(wnorm.z) ? wpos.zy : wpos.xy) / vec2(3.2, 3.6);
		vec2 nf = fract(nw); vec2 ni = floor(nw);
		float nl = step(0.18, nf.x) * step(nf.x, 0.82) * step(0.22, nf.y) * step(nf.y, 0.78);
		float nr = hash13(vec3(ni, 3.0));
		vec3 nc = nr > 0.93 ? nz_m : (nr > 0.80 ? nz_c : vec3(1.0, 0.70, 0.36));
		EMISSION = mix(EMISSION, nc * (0.75 + 0.5 * nr), nl * step(0.52, nr));
	}""",
	"res://art/env/steel.gdshader": """
	ALBEDO *= vec3(0.55, 0.62, 0.95);
	EMISSION += mix(nz_c, nz_a, step(0.01, hazard)) * edge * smoothstep(0.6, 1.2, wpos.y) * 0.9;""",
	"res://art/env/asphalt.gdshader": """
	ALBEDO = mix(vec3(dot(ALBEDO, vec3(0.33))), ALBEDO, 0.4) * vec3(0.32, 0.38, 0.66);
	float nz_v = -(VIEW_MATRIX * vec4(wpos, 1.0)).z;
	vec2 nz_g = abs(fract(wpos.xz / 12.0 + 0.5) - 0.5) * 12.0;
	float nz_w = 0.055 + nz_v * 0.0016;
	float nz_l = 1.0 - smoothstep(nz_w * 0.5, nz_w * 1.5, min(nz_g.x, nz_g.y));
	float nz_b = 1.0 - smoothstep(0.16, 0.30 + nz_v * 0.002, abs(abs(wpos.x) - road_half_width));
	float nz_p = 0.72 + 0.28 * sin(wpos.z * 0.10 - TIME * 2.2);
	float nz_f = exp(-nz_v * 0.011);
	EMISSION += (nz_c * nz_l * 0.42 * nz_f + nz_m * nz_b * 1.25 * nz_p) * step(0.6, wnorm.y);""",
	"res://art/mecha/mecha_hull.gdshader": "\n\tEMISSION += ALBEDO * vec3(0.24, 0.25, 0.30);",
	"res://art/zombie/zombie_skin.gdshader": "\n\tEMISSION += ALBEDO * vec3(0.16, 0.22, 0.20);",
	"res://art/zombie/enemy_body.gdshader": "\n\tEMISSION += ALBEDO * vec3(0.05, 0.07, 0.12);",
}

## Noche de neón (solo CEL). La fija Ajustes antes de set_style.
static var neon: bool = false

static func is_neon() -> bool:
	return neon and current == Style.CEL

static var current: int = Style.CLASSIC
static var _orig: Dictionary = {}
static var _keep: Array = []
static var _ink: ShaderMaterial

static func is_painted() -> bool:
	return current != Style.CLASSIC

## tool = true (herramientas y pruebas): fija el estilo y Ajustes deja de tocarlo.
static var pinned: bool = false

static func set_style(s: int, tool: bool = true) -> void:
	pinned = pinned or tool
	current = s
	FX.clear_material_cache()
	for path: String in TARGETS:
		var sh := load(path) as Shader
		if not _orig.has(path):
			_orig[path] = sh.code
			_keep.append(sh)
		var recipe: Array = (CEL_TARGETS if current == Style.CEL else TARGETS)[path]
		if is_neon():
			recipe = recipe.duplicate()
			# La arena ocre del atardecer no aplica de noche: el tono base queda neutro.
			if path.contains("/env/"):
				recipe[3] = "ROUGHNESS = 0.9; SPECULAR = 0.0;" + ("METALLIC = 0.0;" if path.contains("steel") else "")
			recipe[3] = String(recipe[3]) + NEON_COMMON + String(NEON_EXTRA[path])
		sh.code = _painted_code(_orig[path], recipe) if is_painted() else String(_orig[path])
	RigMesh.refresh_shaders()

static func _painted_code(src: String, p: Array) -> String:
	var end: int = src.rfind("}")
	var tail: String = "\tALBEDO = gav_grade(ALBEDO, %.3f, %.3f);\n\t%s\n}\n" % [p[1], p[2], p[3]]
	var at: int = src.find("void fragment()")
	return src.substr(0, at) + ("#define GAV_CEL\n" if current == Style.CEL else "") + "#define GAV_RIM %.2f\n#include \"%s\"\n" % [p[0], TOON] + src.substr(at, end - at) + tail

## Ajustes → escena: aplica o retira el estilo (cielo, sol, niebla y tinta) sin recargar.
static func apply_scene(scene: Node, ink: bool) -> void:
	var we := scene.find_child("WorldEnvironment", true, false) as WorldEnvironment
	var sun := scene.find_child("Sun", true, false) as DirectionalLight3D
	if we == null or we.environment == null or sun == null:
		return
	if not we.has_meta(&"gav_orig"):
		we.set_meta(&"gav_orig", {"env": we.environment, "color": sun.light_color, "energy": sun.light_energy, "style": Style.CLASSIC})
	var orig: Dictionary = we.get_meta(&"gav_orig")
	var key: int = current + (100 if is_neon() else 0)
	if int(orig.style) != key:
		we.environment = orig.env
		sun.light_color = orig.color
		sun.light_energy = orig.energy
		orig.style = key
		# El fondo lejano no recibe luz ni niebla: su tono sigue al cielo.
		(load("res://art/env/m_far.tres") as ShaderMaterial).set_shader_parameter(&"tint",
			Color(0.20, 0.17, 0.46) if is_neon() else (Color.WHITE if is_painted() else Color(0.62, 0.64, 0.74)))
		if is_painted():
			apply_environment(we.get_parent())
			# El perfil de calidad multiplica estas bases (ver Settings.apply_to_scene).
			we.environment.set_meta(&"fog_density_base", we.environment.fog_density)
			we.environment.set_meta(&"fog_height_base", 0.0)
	var q := we.get_node_or_null("InkPost") as MeshInstance3D
	if q == null and current == Style.CEL:
		q = MeshInstance3D.new()
		_fullscreen(we, q, "InkPost", "res://art/style/ink_post.gdshader")
	if q != null:
		q.visible = current == Style.CEL and ink

## Cielo, sol, ambiente y niebla.
static func apply_environment(arena: Node) -> void:
	if not is_painted():
		return
	var we := arena.find_child("WorldEnvironment", true, false) as WorldEnvironment
	var sun := arena.find_child("Sun", true, false) as DirectionalLight3D
	var to_sun: Vector3 = sun.global_basis.z
	var flat := Vector3(to_sun.x, 0.0, to_sun.z).normalized()
	var m := ShaderMaterial.new()
	m.shader = load("res://art/style/sky_neon.gdshader" if is_neon() else "res://art/style/sky_cel.gdshader" if current == Style.CEL else "res://art/style/sky_painted.gdshader")
	m.set_shader_parameter(&"sun_dir", (flat + Vector3.UP * 0.27).normalized())
	var env := we.environment.duplicate() as Environment  # el de la escena queda intacto para CLASSIC
	we.environment = env
	env.sky = Sky.new()
	env.sky.sky_material = m
	env.sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.44, 0.46, 0.86)
	env.ambient_light_energy = 0.88
	env.ambient_light_sky_contribution = 0.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.0
	env.ssao_enabled = false
	env.fog_light_color = Color(0.92, 0.70, 0.62)
	env.fog_density = 0.0018
	env.fog_aerial_perspective = 0.0
	env.fog_sun_scatter = 0.10
	env.fog_sky_affect = 0.0
	env.fog_height_density = 0.0
	sun.light_color = Color(1.0, 0.76, 0.46)
	sun.light_energy = 1.65
	sun.shadow_blur = 0.5
	if current == Style.CEL:
		env.ambient_light_color = Color(0.46, 0.50, 0.66)
		env.ambient_light_energy = 0.36
		env.fog_light_color = Color(0.93, 0.70, 0.40)
		env.fog_density = 0.0016
		sun.light_color = Color(1.0, 0.90, 0.72)
		sun.light_energy = 2.0
		sun.shadow_blur = 0.25
	if is_neon():
		env.ambient_light_color = Color(0.40, 0.44, 0.86)
		env.ambient_light_energy = 0.62
		env.fog_light_color = Color(0.17, 0.12, 0.42)
		env.fog_density = 0.0030
		env.fog_sun_scatter = 0.0
		sun.light_color = Color(0.72, 0.84, 1.0)
		sun.light_energy = 1.35

## Contorno de tinta: un paso extra en los materiales de casco y piel bajo `root`.
static func outline(root: Node) -> void:
	if _ink == null:
		_ink = ShaderMaterial.new()
		_ink.shader = load("res://art/style/outline.gdshader")
	var list: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
	for n: Node in list:
		var mi := n as MeshInstance3D
		var mats: Array = [mi.material_override]
		if mi.mesh != null:
			for i: int in mi.mesh.get_surface_count():
				mats.append(mi.get_active_material(i))
		for mat: Variant in mats:
			var sm := mat as ShaderMaterial
			if sm != null and sm.shader != null and (sm.shader.resource_path.ends_with("mecha_hull.gdshader") or sm.shader.resource_path.contains("/zombie/")):
				sm.next_pass = _ink if current == Style.PAINTED else null  # B dibuja su contorno en el píxel

## Copas otoñales tras el muro, al pie de los muros y junto a las ruinas (sin colisión, 1 MultiMesh).
static func add_foliage(arena: Node3D) -> void:
	if not is_painted() or current == Style.CEL or arena.has_node("Foliage"):
		return
	var st := SurfaceTool.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in 9:
		var s := SphereMesh.new()
		var r: float = rng.randf_range(0.34, 0.56)
		s.radius = r
		s.height = r * 1.75
		s.radial_segments = 12
		s.rings = 6
		var a: float = TAU * i / 8.0
		var k: float = 0.0 if i == 8 else rng.randf_range(0.42, 0.62)
		st.append_from(s, 0, Transform3D(Basis.IDENTITY, Vector3(cos(a) * k, rng.randf_range(-0.12, 0.2) + (0.35 if i == 8 else 0.0), sin(a) * k)))
	var mesh: ArrayMesh = st.commit()
	var list: Array[Transform3D] = []
	for i: int in 120:  # bosque detrás del muro
		var a: float = TAU * i / 120.0 + rng.randf_range(-0.02, 0.02)
		var r: float = rng.randf_range(135.0, 175.0) * minf(1.0 / maxf(absf(cos(a)), absf(sin(a))), 1.25)
		var s: float = rng.randf_range(10.0, 17.0)
		list.append(_leaf(Vector3(cos(a) * r, rng.randf_range(20.0, 27.0), sin(a) * r), s, rng))
	for i: int in 150:  # matas al pie del muro, en grupos
		var t: float = rng.randf_range(-112.0, 112.0)
		if sin(t * 0.13) < -0.1:
			continue
		var w: float = 116.5 - rng.randf_range(0.0, 4.0)
		var side: int = i % 4
		var p := Vector3(t, 0, w) if side == 0 else (Vector3(t, 0, -w) if side == 1 else (Vector3(w, 0, t) if side == 2 else Vector3(-w, 0, t)))
		var s: float = rng.randf_range(2.2, 5.5)
		list.append(_leaf(p + Vector3.UP * s * 0.3, s, rng))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = list.size()
	for i: int in list.size():
		mm.set_instance_transform(i, list[i])
	var mi := MultiMeshInstance3D.new()
	mi.name = "Foliage"
	mi.multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = load("res://art/style/foliage.gdshader")
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arena.add_child(mi)

static func _leaf(p: Vector3, s: float, rng: RandomNumberGenerator) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.1), s)), p)

## Material de partícula con trama (sustituye a FX._glow en el estilo pintado).
static func particle_material(color: Color, energy: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://art/style/dither_particle.gdshader")
	var puff: bool = energy <= 0.0
	var steam: bool = puff and color.get_luminance() > 0.8   # vapor: conserva su blanco; el humo va oscuro
	var sand: bool = puff and color.s > 0.3   # polvo del suelo: conserva su color
	m.set_shader_parameter(&"tint", color if steam or sand else (Color(0.36, 0.27, 0.24) if current == Style.CEL else Color(0.95, 0.80, 0.80, 1.0)) if puff else color)
	m.set_shader_parameter(&"cel", current == Style.CEL)
	m.set_shader_parameter(&"energy", energy)
	m.set_shader_parameter(&"puff", puff)
	if current == Style.PAINTED_PIXEL:
		var win := (Engine.get_main_loop() as SceneTree).root
		m.set_shader_parameter(&"snap", pixel_cell(float(win.size.y)))
	return m

## Píxel de personajes (solo PAINTED_PIXEL): malla a pantalla completa hija de la cámara.
static func attach_pixel(cam: Camera3D) -> void:
	if current == Style.CEL and not cam.has_node("InkPost"):
		_fullscreen(cam, MeshInstance3D.new(), "InkPost", "res://art/style/ink_post.gdshader")
	if current != Style.PAINTED_PIXEL or cam.has_node("PixelPost"):
		return
	_fullscreen(cam, PixelActors.new(), "PixelPost", "res://art/style/pixel_post.gdshader")

static func _fullscreen(cam: Node, mi: MeshInstance3D, n: String, shader: String) -> void:
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	mi.name = n
	mi.mesh = q
	mi.extra_cull_margin = 16384.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = load(shader)
	m.render_priority = -128  # antes que lo translúcido: el fuego queda delante
	mi.material_override = m
	mi.position = Vector3(0, 0, -1)
	cam.add_child(mi)

## Tamaño de celda en píxeles de pantalla: ~360 líneas virtuales en cualquier resolución.
static func pixel_cell(viewport_height: float) -> float:
	return maxf(2.0, roundf(viewport_height / 360.0))
