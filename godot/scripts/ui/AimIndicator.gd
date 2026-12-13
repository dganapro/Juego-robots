class_name AimIndicator
extends MeshInstance3D
## Indicador de apuntado en el suelo para el esquema táctil MOBA (línea, cono o círculo).
## Un solo plano sin sombreado, reutilizado: sin luces, sin sombras, sin trabajo
## por cuadro cuando está oculto. Lo mueve TouchControls solo mientras se arrastra.

const SHADER_CODE: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;
uniform vec4 tint : source_color = vec4(0.5, 0.91, 1.0, 0.6);
uniform int shape = 0; // 0 línea · 1 cono · 2 círculo
void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float a = 0.0;
	if (shape == 2) {
		float d = length(uv);
		a = (1.0 - smoothstep(0.94, 1.0, d)) * (0.22 + 0.78 * smoothstep(0.78, 0.94, d));
	} else if (shape == 1) {
		float t = 1.0 - UV.y;            // 0 en el mecha, 1 en la punta
		float half_w = max(t, 0.02);
		float edge = abs(uv.x) / half_w;
		a = (1.0 - smoothstep(0.9, 1.0, edge)) * (0.2 + 0.8 * smoothstep(0.75, 0.95, edge)) * step(edge, 1.0);
		a *= 0.35 + 0.65 * t;
	} else {
		float t = 1.0 - UV.y;
		a = (1.0 - smoothstep(0.55, 1.0, abs(uv.x))) * (0.3 + 0.7 * t);
		a = max(a, smoothstep(0.92, 0.98, t) * (1.0 - smoothstep(0.6, 1.0, abs(uv.x))));
	}
	ALBEDO = tint.rgb;
	ALPHA = clamp(a * tint.a, 0.0, 1.0);
}
"""

static var _shader: Shader

var _mat: ShaderMaterial

func _init() -> void:
	name = "AimIndicator"
	var pm := PlaneMesh.new()
	pm.size = Vector2.ONE
	mesh = pm
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER_CODE
	_mat = ShaderMaterial.new()
	_mat.shader = _shader
	material_override = _mat
	visible = false
	top_level = true

func material() -> ShaderMaterial:
	return _mat

## origin: pies del mecha · dir: horizontal normalizada · length: alcance (m) ·
## area: radio del círculo o ancho de la línea/cono.
func show_aim(shape: SkillWheelButton.Shape, origin: Vector3, dir: Vector3, length: float, area: float, col: Color) -> void:
	if dir.length() < 0.001:
		dir = Vector3.FORWARD
	_mat.set_shader_parameter(&"shape", int(shape))
	_mat.set_shader_parameter(&"tint", col)
	var y := Vector3.UP
	var z: Vector3 = -dir.normalized()   # el plano va de +Z (base) a −Z (punta) en UV.y 1→0
	var x: Vector3 = y.cross(z).normalized()
	var p: Vector3 = origin + Vector3.UP * 0.15
	match shape:
		SkillWheelButton.Shape.CIRCLE:
			global_transform = Transform3D(Basis(x * area * 2.0, y, z * area * 2.0), p + dir * length)
		SkillWheelButton.Shape.CONE:
			global_transform = Transform3D(Basis(x * area * 2.0, y, z * length), p + dir * length * 0.5)
		_:
			global_transform = Transform3D(Basis(x * area, y, z * length), p + dir * length * 0.5)
	visible = true

func hide_aim() -> void:
	visible = false
