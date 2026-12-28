shader_type spatial;
// E16 · Onda de presión: cáscara de aire que solo se ve de canto. Sin leer la pantalla
// (esa copia cuesta demasiado en celular): borde claro, segundo filo por dentro y bruma en la base.
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 tint : source_color = vec3(1.0, 0.90, 0.76);
uniform float t : hint_range(0.0, 1.0) = 0.0;
varying float up;

void vertex() { up = VERTEX.y; }

void fragment() {
	float f = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	float fade = (1.0 - t) * (1.0 - t);
	float rim = smoothstep(0.80, 0.97, f);
	float inner = smoothstep(0.52, 0.62, f) * (1.0 - smoothstep(0.62, 0.74, f)) * 0.35;
	float base = (1.0 - smoothstep(0.0, 0.35, abs(up))) * 0.22;
	float flash = (1.0 - smoothstep(0.0, 0.25, t)) * 0.30;
	float a = clamp((rim * 0.85 + inner + base + flash) * fade, 0.0, 1.0);
	ALBEDO = tint * a * (1.0 + flash);
	ALPHA = a * 0.55;
}
