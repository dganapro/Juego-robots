shader_type spatial;
// Pixelado de primer plano: lo cercano va en celdas; el paisaje y el cielo quedan pintados.
render_mode unshaded, fog_disabled, depth_test_disabled, shadows_disabled, cull_disabled;
uniform sampler2D screen : hint_screen_texture, filter_nearest;
uniform sampler2D depth_t : hint_depth_texture, filter_nearest;
uniform float cell = 4.0;
uniform float near_m = 42.0;
void vertex() { POSITION = vec4(VERTEX.xy, 0.5, 1.0); }
void fragment() {
	vec2 c = (floor(FRAGCOORD.xy / cell) + 0.5) * cell / VIEWPORT_SIZE;
	float d = texture(depth_t, c).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(c, d) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(c * 2.0 - 1.0, d);
#endif
	vec4 v = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	float z = -v.z / v.w;
	ALBEDO = texture(screen, z < near_m ? c : SCREEN_UV).rgb;
}
