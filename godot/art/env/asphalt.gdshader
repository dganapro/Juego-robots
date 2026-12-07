shader_type spatial;
// Asfalto urbano agrietado: grano, grietas Voronoi, parches, charcos (baja rugosidad)
// y marcas viales en espacio mundo (avenida central a lo largo de Z y cruce en X).
#include "res://art/env/env_common.gdshaderinc"

uniform vec3 base_color : source_color = vec3(0.13, 0.135, 0.14);
uniform vec3 patch_color : source_color = vec3(0.09, 0.09, 0.095);
uniform vec3 line_color : source_color = vec3(0.78, 0.7, 0.42);
uniform float road_half_width = 14.0;
uniform float crack_scale = 0.13;
uniform float puddle_amount : hint_range(0.0, 1.0) = 0.35;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float road_lines(vec2 p) {
	float l = 0.0;
	// Avenida norte-sur: bordes continuos y línea central discontinua
	float ax = abs(p.x);
	l += step(abs(ax - road_half_width), 0.18);
	float dash = step(fract(p.y / 9.0), 0.55);
	l += step(ax, 0.16) * dash;
	// Cruce este-oeste
	float az = abs(p.y - 20.0);
	l += step(abs(az - road_half_width), 0.18) * step(road_half_width + 0.2, ax);
	// Paso de cebra
	float zebra = step(abs(p.y - 20.0 - road_half_width - 3.0), 2.4) * step(ax, road_half_width) * step(fract(p.x / 1.6), 0.5);
	l += zebra;
	return clamp(l, 0.0, 1.0);
}

void fragment() {
	vec2 p = wpos.xz;
	float grain = fbm(vec3(p * 1.7, 0.0));
	float big = fbm(vec3(p * 0.05, 3.0));
	vec3 col = base_color * (0.8 + 0.4 * grain);
	float patchm = smoothstep(0.62, 0.66, big);
	col = mix(col, patch_color, patchm);
	float cr = cracks(p * crack_scale);
	// Grietas solo en zonas dañadas (máscara de ruido grande): no se lee como baldosa.
	float damage = smoothstep(0.56, 0.72, fbm(vec3(p * 0.045, 9.0)));
	float crack = (1.0 - smoothstep(0.012, 0.04, cr)) * damage;
	col *= 1.0 - crack * 0.6;
	float lines = road_lines(p) * (0.55 + 0.45 * smoothstep(0.25, 0.7, grain + big * 0.5));
	col = mix(col, line_color, lines * (1.0 - crack));
	// Marcas de uso: huellas de neumático/oruga a lo largo de la avenida y manchas de aceite.
	float lane = abs(fract((abs(p.x) - 4.0) / 7.0) - 0.5);
	float skid = (1.0 - smoothstep(0.03, 0.09, lane)) * smoothstep(0.45, 0.75, fbm(vec3(p.x * 0.3, p.y * 0.02, 13.0))) * step(abs(p.x), road_half_width);
	col *= 1.0 - skid * 0.3;
	float oil = smoothstep(0.74, 0.8, fbm(vec3(p * 0.22, 21.0)));
	col = mix(col, col * 0.45, oil * 0.7);
	float puddle = smoothstep(1.0 - puddle_amount * 0.35, 1.0 - puddle_amount * 0.35 + 0.04, fbm(vec3(p * 0.08, 5.0)));
	col = mix(col, col * 0.55, puddle);
	ALBEDO = col;
	ROUGHNESS = mix(mix(mix(0.92, 0.8, lines), 0.55, oil), 0.12, puddle);
	METALLIC = 0.0;
	SPECULAR = mix(0.35, 0.6, puddle);
}
