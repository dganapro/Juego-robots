shader_type spatial;
// Tinta de cómic en resolución completa: línea exterior y pliegues por saltos de profundidad.
// Una sola pasada para toda la escena (no duplica llamadas de dibujo).
render_mode unshaded, fog_disabled, depth_test_disabled, shadows_disabled, cull_disabled;
uniform sampler2D depth_t : hint_depth_texture, filter_nearest;
uniform vec3 ink : source_color = vec3(0.035, 0.022, 0.03);
uniform float width = 1.3;
uniform float far_fade = 130.0;
void vertex() { POSITION = vec4(VERTEX.xy, 0.5, 1.0); }
// Inverso de la distancia: en profundidad de perspectiva es lineal, basta una multiplicación.
float inv_z(vec2 uv, vec2 k) {
	float d = texture(depth_t, uv).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	d = d * 2.0 - 1.0;
#endif
	return d * k.x + k.y;
}
void fragment() {
	vec2 k = vec2(INV_PROJECTION_MATRIX[2].w, INV_PROJECTION_MATRIX[3].w);
	float c = inv_z(SCREEN_UV, k);
	float z = 1.0 / c;
	if (z > far_fade) { discard; }
	float w = width * VIEWPORT_SIZE.y / 900.0 * clamp(26.0 * c, 0.55, 1.35);
	vec2 px = w / VIEWPORT_SIZE;
	// Segunda derivada: un plano inclinado da 0; un borde o pliegue, no (en 1/z los planos son lineales).
	float l = inv_z(SCREEN_UV - vec2(px.x, 0.0), k);
	float r = inv_z(SCREEN_UV + vec2(px.x, 0.0), k);
	float u = inv_z(SCREEN_UV - vec2(0.0, px.y), k);
	float d = inv_z(SCREEN_UV + vec2(0.0, px.y), k);
	float e = max(l + r - 2.0 * c, u + d - 2.0 * c) * z * z;
	float t = 0.16 + z * 0.010;
	float a = smoothstep(t, t * 1.6, e) * (1.0 - smoothstep(far_fade * 0.5, far_fade, z));
	if (a < 0.02) { discard; }
	ALBEDO = ink;
	ALPHA = a;
}
