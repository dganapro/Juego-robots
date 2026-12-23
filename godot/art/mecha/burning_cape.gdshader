shader_type spatial;
render_mode cull_disabled, shadows_disabled, specular_disabled;
// Capa rasgada que arde por abajo: tela carmesí, agujeros por ruido y borde incandescente.
// UV.y = 0 en los hombros … 1 en el bajo. wind = velocidad del mecha (la estira hacia atrás).
uniform vec3 cloth : source_color = vec3(0.52, 0.03, 0.04);
uniform float wind : hint_range(0.0, 1.0) = 0.0;
varying float fold;

float h21(vec2 p) { p = fract(p * vec2(123.34, 345.45)); p += dot(p, p + 34.345); return fract(p.x * p.y); }
float vn(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	float k = UV.y * UV.y;
	float t = TIME * (2.2 + 4.0 * wind);
	fold = sin(UV.x * 15.0 + UV.y * 2.0) * 0.6 + sin(UV.x * 9.0 - t + UV.y * 5.0) * 0.4;
	VERTEX.z += k * (0.35 + 1.9 * wind) + UV.y * fold * 0.16 + k * 0.28 * sin(t * 1.3 + UV.y * 4.0);
	VERTEX.y += k * wind * 1.4;
	VERTEX.x += k * 0.22 * sin(t * 0.8 + UV.y * 3.0);
}

void fragment() {
	float n = vn(vec2(UV.x * 9.0, UV.y * 5.0)) * 0.65 + vn(vec2(UV.x * 23.0, UV.y * 11.0 - TIME * 0.35)) * 0.35;
	float tear = vn(vec2(UV.x * 7.0, 3.0)) * 0.34;            // jirones largos
	float burn = UV.y + tear - 0.98 + (n - 0.5) * 0.42;
	if (burn > 0.0) { discard; }
	float glow = smoothstep(-0.13, -0.02, burn);
	ALBEDO = cloth * (0.55 + 0.45 * step(0.0, fold)) * (1.0 - glow * 0.7);
	ROUGHNESS = 0.95;
	EMISSION = mix(vec3(0.75, 0.09, 0.01), vec3(1.0, 0.62, 0.16), smoothstep(-0.07, -0.02, burn)) * glow * 1.7;
}
