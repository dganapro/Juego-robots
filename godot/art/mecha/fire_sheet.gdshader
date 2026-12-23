shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;
// Llama de cómic sobre una lámina con UV: x = a lo largo, y = 0 en la raíz … 1 en la punta.
// Tres tonos planos (rojo, naranja, amarillo) recortados por ruido que sube. Sin texturas ni luces.
uniform vec3 hot : source_color = vec3(1.0, 0.80, 0.30);
uniform vec3 mid : source_color = vec3(1.0, 0.36, 0.05);
uniform vec3 cool : source_color = vec3(0.62, 0.06, 0.02);
uniform float energy = 1.6;
uniform float speed = 1.6;
uniform float density = 5.0;       // lenguas por unidad de UV.x
uniform float root_fade = 0.0;       // la base nace transparente (velo de la transformación)
uniform float strength : hint_range(0.0, 1.5) = 1.0;

float h21(vec2 p) { p = fract(p * vec2(123.34, 345.45)); p += dot(p, p + 34.345); return fract(p.x * p.y); }
float vn(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 q = vec2(UV.x * density, UV.y * 1.7 - TIME * speed);
	float n = vn(q) * 0.62 + vn(q * 2.3 + 7.0) * 0.38;
	float ends = smoothstep(0.0, 0.06, UV.x) * smoothstep(1.0, 0.94, UV.x);
	float f = (n + 0.42 * strength - UV.y * 1.05 - 0.75 * (1.0 - smoothstep(0.0, max(root_fade, 0.001), UV.y)) * step(0.001, root_fade)) * ends;
	float a = smoothstep(0.16, 0.20, f);
	vec3 c = mix(cool, mid, smoothstep(0.28, 0.32, f));
	c = mix(c, hot, smoothstep(0.50, 0.54, f));
	ALBEDO = c * energy;
	ALPHA = a * (0.55 + 0.45 * smoothstep(0.28, 0.32, f));
}
