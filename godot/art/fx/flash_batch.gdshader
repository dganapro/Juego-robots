shader_type spatial;
// Destellos de impacto en una sola llamada (mismo dibujo que fx_flash).
//   matriz: 0 = nacimiento, duración, tamaño · 1 = giro, anillo, 0 · 3 = posición · COLOR = tono
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float now = 0.0;
varying flat float t;
varying flat float spin;
varying flat float ring_k;
varying flat vec4 tint;

void vertex() {
	vec3 a = MODEL_MATRIX[0].xyz;
	t = (now - a.x) / max(a.y, 0.01);
	spin = MODEL_MATRIX[1].x;
	ring_k = MODEL_MATRIX[1].y;
	tint = COLOR;
	float alive = step(0.0, t) * step(t, 1.0);
	VERTEX = (INV_VIEW_MATRIX * vec4(VERTEX.xy * a.z * alive, 0.0, 0.0)).xyz + MODEL_MATRIX[3].xyz;
	MODELVIEW_MATRIX = VIEW_MATRIX;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float c = cos(spin), s = sin(spin);
	vec2 q = abs(vec2(p.x * c - p.y * s, p.x * s + p.y * c));
	float fade = 1.0 - t;
	float core = exp(-r * r * mix(9.0, 30.0, t)) * fade;
	float star = max(0.0, 1.0 - (q.x + 14.0 * q.y)) + max(0.0, 1.0 - (q.y + 14.0 * q.x));
	float ring = smoothstep(0.09, 0.0, abs(r - mix(0.2, 0.92, sqrt(t)))) * fade * 1.1 * ring_k;
	float a = (core * 1.6 + star * star * fade * 1.4 + ring) * smoothstep(1.0, 0.8, r);
	ALBEDO = mix(tint.rgb, vec3(1.0), clamp(core * 1.4, 0.0, 0.85)) * a * 2.4;
	ALPHA = tint.a;
}
