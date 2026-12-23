shader_type spatial;
render_mode cull_disabled;
// Copas otoñales: volumen por bandas y masas de color. INSTANCE_CUSTOM.x = tono.
#define GAV_RIM 0.35
varying vec3 wp;
varying float tone;
varying float hgt;
float h3(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float vn3(vec3 x) {
	vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1,0,0)), f.x), mix(h3(i + vec3(0,1,0)), h3(i + vec3(1,1,0)), f.x), f.y),
	           mix(mix(h3(i + vec3(0,0,1)), h3(i + vec3(1,0,1)), f.x), mix(h3(i + vec3(0,1,1)), h3(i + vec3(1,1,1)), f.x), f.y), f.z);
}
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	hgt = VERTEX.y;
	tone = h3(floor(MODEL_MATRIX[3].xyz) + 0.5);
	VERTEX += NORMAL * (vn3(wp * 0.9) - 0.5) * 0.16;
}
#include "res://art/style/toon_common.gdshaderinc"
void fragment() {
	vec3 a = vec3(0.80, 0.25, 0.09);
	vec3 b = vec3(0.92, 0.50, 0.12);
	vec3 c = vec3(0.60, 0.13, 0.13);
	vec3 col = tone < 0.4 ? a : (tone < 0.75 ? b : c);
	float n = vn3(wp * 1.7) * 0.65 + vn3(wp * 4.3) * 0.35;
	col *= mix(0.72, 1.14, smoothstep(0.45, 0.52, n));
	col *= mix(0.70, 1.0, smoothstep(-0.5, 0.2, hgt));
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(vec3(n - 0.5, vn3(wp * 2.3) - 0.5, vn3(wp * 2.9 + 5.0) - 0.5) * 1.5, 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = 1.0;
}
