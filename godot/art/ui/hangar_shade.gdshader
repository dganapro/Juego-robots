shader_type canvas_item;
// Sombra de tinta bajo los textos del hangar: laterales, franja superior y pie.
uniform float left = 0.25;
uniform float right = 0.70;
uniform vec3 ink : source_color = vec3(0.067, 0.086, 0.106);
void fragment() {
	float a = 0.90 * (1.0 - smoothstep(left * 0.35, left * 1.25, UV.x));
	a = max(a, 0.90 * smoothstep(1.0 - (1.0 - right) * 1.18, 1.0 - (1.0 - right) * 0.55, UV.x));
	a = max(a, 0.72 * (1.0 - smoothstep(0.0, 0.16, UV.y)));
	a = max(a, 0.86 * smoothstep(0.80, 1.0, UV.y));
	COLOR = vec4(ink, a);
}
