shader_type spatial;
// Tinta de cómic en resolución completa: línea exterior y pliegues por saltos de profundidad.
// Una sola pasada para toda la escena (no duplica llamadas de dibujo).
render_mode unshaded, fog_disabled, depth_test_disabled, shadows_disabled, cull_disabled;
uniform sampler2D depth_t : hint_depth_texture, filter_nearest;
uniform vec3 ink : source_color = vec3(0.035, 0.022, 0.03);
uniform float width = 1.3;
uniform float far_fade = 130.0;
void vertex() { POSITION = vec4(VERTEX.xy, 0.5, 1.0); }
float lin(vec2 uv, mat4 ip) {
	float d = texture(depth_t, uv).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	d = d * 2.0 - 1.0;
#endif
	vec4 v = ip * vec4(uv * 2.0 - 1.0, d, 1.0);
	return -v.z / v.w;
}
void fragment() {
	float z = lin(SCREEN_UV, INV_PROJECTION_MATRIX);
	float w = width * VIEWPORT_SIZE.y / 900.0 * clamp(26.0 / z, 0.55, 1.35);
	vec2 px = w / VIEWPORT_SIZE;
	// Segunda derivada: un plano inclinado da 0; un borde o pliegue, no.
	float l = lin(SCREEN_UV - vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float r = lin(SCREEN_UV + vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float u = lin(SCREEN_UV - vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	float d = lin(SCREEN_UV + vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	float e = max(1.0 / l + 1.0 / r - 2.0 / z, 1.0 / u + 1.0 / d - 2.0 / z) * z * z;  // en 1/z los planos son lineales
	float t = 0.16 + z * 0.010;
	float a = smoothstep(t, t * 1.6, e) * (1.0 - smoothstep(far_fade * 0.5, far_fade, z));
	if (a < 0.02) { discard; }
	ALBEDO = ink;
	ALPHA = a;
}
