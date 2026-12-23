shader_type spatial;
// Píxel de personajes: solo mechas y zombis van en celdas; el escenario queda nítido.
//  · máscara por cilindros en el mundo (posición reconstruida con la profundidad),
//  · color promediado dentro de la celda (sin ruido de muestreo),
//  · contorno exterior de UNA celda y separación interior por saltos de profundidad.
render_mode unshaded, fog_disabled, depth_test_disabled, shadows_disabled, cull_disabled;
const int MAX_ACTORS = 24;
uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform sampler2D depth_t : hint_depth_texture, filter_nearest;
uniform float cell = 3.0;
uniform int actor_count = 0;
uniform vec4 actors[24];      // xyz = pies, w = radio
uniform float heights[24];
uniform vec3 ink : source_color = vec3(0.10, 0.06, 0.17);

void vertex() { POSITION = vec4(VERTEX.xy, 0.5, 1.0); }

vec3 view_pos(vec2 uv, mat4 inv_p) {
	float d = texture(depth_t, uv).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 v = inv_p * vec4(vec3(uv, d) * 2.0 - 1.0, 1.0);
#else
	vec4 v = inv_p * vec4(uv * 2.0 - 1.0, d, 1.0);
#endif
	return v.xyz / v.w;
}
bool actor(vec3 w) {
	for (int i = 0; i < MAX_ACTORS; i++) {
		if (i >= actor_count) { break; }
		vec3 q = w - actors[i].xyz;
		if (q.y > 0.12 && q.y < heights[i] && dot(q.xz, q.xz) < actors[i].w * actors[i].w) { return true; }
	}
	return false;
}
void fragment() {
	vec2 px = cell / VIEWPORT_SIZE;
	vec2 c = (floor(FRAGCOORD.xy / cell) + 0.5) * px;
	vec3 vp = view_pos(c, INV_PROJECTION_MATRIX);
	bool me = actor((INV_VIEW_MATRIX * vec4(vp, 1.0)).xyz);
	float z = -vp.z;
	vec2 off[4] = { vec2(1.0, 0.0), vec2(-1.0, 0.0), vec2(0.0, 1.0), vec2(0.0, -1.0) };
	float outer = 0.0;
	float inner = 0.0;
	for (int i = 0; i < 4; i++) {
		vec3 nv = view_pos(c + off[i] * px, INV_PROJECTION_MATRIX);
		float nz = -nv.z;
		if (z - nz > 0.45 + z * 0.012) {
			if (me) { inner = 1.0; }
			else if (actor((INV_VIEW_MATRIX * vec4(nv, 1.0)).xyz)) { outer = 1.0; }
		}
	}
	if (!me && outer < 0.5) { discard; }
	vec2 h = px * 0.22;
	vec3 col = (texture(screen, c + h).rgb + texture(screen, c - h).rgb
		+ texture(screen, c + vec2(h.x, -h.y)).rgb + texture(screen, c + vec2(-h.x, h.y)).rgb) * 0.25;
	col = mix(col, col * vec3(0.42, 0.36, 0.52), inner);
	ALBEDO = mix(col, ink, outer);
}
