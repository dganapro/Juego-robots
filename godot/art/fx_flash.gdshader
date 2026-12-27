shader_type spatial;
// Destello de impacto: núcleo + estrella de 4 puntas + anillo, sin textura.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color = vec4(1.0, 0.8, 0.5, 1.0);
uniform float t : hint_range(0.0, 1.0) = 0.0;   // 0 = recién nace, 1 = apagado
uniform float spin = 0.0;
uniform float ring_k = 1.0;   // 0 = sin anillo: fogonazos e impactos de bala

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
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
	// Aditivo: la intensidad va en el color (con alfa además se elevaba al cuadrado).
	ALBEDO = mix(tint.rgb, vec3(1.0), clamp(core * 1.4, 0.0, 0.85)) * a * 2.4;
	ALPHA = tint.a;
}
