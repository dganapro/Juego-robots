shader_type spatial;
// E14 · Trazadoras, haces, plasma y llamas de misil: núcleo casi blanco y borde del color del arma.
render_mode unshaded, shadows_disabled, depth_draw_never, blend_mix;
uniform vec4 tint : source_color = vec4(1.0, 0.8, 0.4, 1.0);
uniform float core = 0.55;      // ancho del núcleo claro
uniform float flicker = 0.0;    // llama: tiembla y se apaga hacia la cola
varying float along;            // 0 = punta, 1 = cola

void vertex() {
	along = UV.y;
	if (flicker > 0.0) {
		float n = 0.82 + 0.18 * sin(TIME * 71.0 + NODE_POSITION_WORLD.x * 3.0) + 0.10 * sin(TIME * 113.0);
		VERTEX.z *= mix(1.0, n, flicker);
	}
}

void fragment() {
	float f = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float hot = smoothstep(1.0 - core, 1.0 - core * 0.45, f) * (1.0 - along * 0.75);
	ALBEDO = mix(tint.rgb * 1.5, vec3(1.7, 1.65, 1.5), hot);
	ALPHA = smoothstep(0.05, 0.45, f) * (1.0 - along * along) * tint.a;
}
