shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled;
// Chorro de propulsor. Una malla (Thrusters.plume_mesh) con tres capas en COLOR.r:
// 0 = funda del color del mecha · 0,5 = núcleo blanco · 1 = boca encendida (se ve desde atrás).
// UV.x = alrededor, UV.y = de la boca (0) a la punta (1). Sin texturas ni luces.
uniform vec3 tint : source_color = vec3(1.0, 0.55, 0.2);
uniform float burn : hint_range(0.0, 1.0) = 0.0;   // postcombustión: anillos de choque
uniform float cold : hint_range(0.0, 1.0) = 0.0;   // E16: recién encendida o apagándose = roja y corta

varying float layer;

float h21(vec2 p) { p = fract(p * vec2(123.34, 345.45)); p += dot(p, p + 34.345); return fract(p.x * p.y); }
float vn(vec2 p) {   // periódico en x (8 lenguas): sin costura
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float x0 = mod(i.x, 8.0), x1 = mod(i.x + 1.0, 8.0);
	return mix(mix(h21(vec2(x0, i.y)), h21(vec2(x1, i.y)), f.x), mix(h21(vec2(x0, i.y + 1.0)), h21(vec2(x1, i.y + 1.0)), f.x), f.y);
}

void vertex() {
	layer = COLOR.r;
	float ph = MODEL_MATRIX[3].x * 3.0 + MODEL_MATRIX[3].z;
	float w = UV.y * (1.0 - step(0.9, layer));
	VERTEX.x += w * 0.16 * sin(TIME * 41.0 + UV.y * 7.0 + ph);
	VERTEX.z += w * 0.16 * sin(TIME * 53.0 + UV.y * 6.0 + ph);
	VERTEX.xz *= 1.0 + 0.10 * sin(TIME * 67.0 - UV.y * 16.0);
}

void fragment() {
	float y = UV.y;
	float face = abs(dot(normalize(NORMAL), normalize(VIEW)));
	vec3 tone = mix(tint, vec3(1.0, 0.07, 0.03), cold * 0.9);
	vec3 hot = mix(tone, vec3(1.0, 0.95, 0.85), 0.5 * (1.0 - 0.75 * cold));
	vec3 c;
	float a;
	float solid;
	if (layer > 0.9) {
		float r = UV.x;
		a = 1.0 - smoothstep(0.45, 1.0, r);
		c = mix(mix(vec3(1.0, 0.98, 0.93), hot, cold * 0.7), hot, smoothstep(0.1, 0.8, r));
		solid = 0.85;
	} else if (layer > 0.25) {
		float beads = burn * pow(0.5 + 0.5 * cos((y * 5.0 - 0.35) * 6.2832), 3.0) * (1.0 - y);
		a = smoothstep(0.0, 0.55, face) * (1.0 - smoothstep(0.35 + 0.2 * burn, 1.0, y)) * (1.0 - 0.45 * burn + 0.9 * beads);
		c = mix(hot, vec3(1.0, 0.99, 0.95), clamp(0.6 - y + beads, 0.0, 1.0)) * (0.95 + 0.5 * beads);
		solid = 0.9;
	} else {
		float n = vn(vec2(UV.x * 8.0, y * 3.2 - TIME * 8.0)) * 0.65 + vn(vec2(UV.x * 16.0, y * 7.0 - TIME * 13.0)) * 0.35;
		float body = smoothstep(0.02, 0.75, face) * pow(1.0 - y, 1.15) * (0.55 + 0.9 * n);
		a = smoothstep(0.05, 0.50, body);
		c = mix(tone, hot, smoothstep(0.35, 0.95, body)) * (0.95 + 0.1 * burn);
		solid = 0.62;
	}
	ALBEDO = c * clamp(a, 0.0, 1.0);
	ALPHA = clamp(a, 0.0, 1.0) * solid;
}
