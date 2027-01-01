shader_type spatial;
// Asfalto urbano agrietado: grano, grietas Voronoi, parches, charcos (baja rugosidad)
// y marcas viales en espacio mundo (avenida central a lo largo de Z y cruce en X).
#include "res://art/env/env_common.gdshaderinc"

uniform vec3 base_color : source_color = vec3(0.13, 0.135, 0.14);
uniform vec3 patch_color : source_color = vec3(0.09, 0.09, 0.095);
uniform vec3 line_color : source_color = vec3(0.78, 0.7, 0.42);
uniform float road_half_width = 14.0;
uniform float crack_scale = 0.3;  // celdas de ~3 m (0.13 = losas de 8 m que se leían como baldosas)
uniform float puddle_amount : hint_range(0.0, 1.0) = 0.35;
// Plataformas de aterrizaje pintadas (x, z, radio). radio 0 = sin marca.
uniform vec3 pad_a = vec3(-48.0, 62.0, 9.0);
uniform vec3 pad_b = vec3(-80.0, -62.0, 9.0);
uniform vec3 pad_color : source_color = vec3(0.82, 0.78, 0.7);
uniform float landing_marks : hint_range(0.0, 1.0) = 1.0;

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// Marca de aterrizaje: anillo doble + cruz central + chevrones de aproximación.
float landing_pad(vec2 p, vec3 pad) {
	if (pad.z <= 0.0) return 0.0;
	vec2 d = p - pad.xy;
	float r = length(d);
	float ring = step(abs(r - pad.z), 0.28) + step(abs(r - pad.z * 0.82), 0.12);
	vec2 ad = abs(d);
	float cross_m = (step(ad.x, 0.35) * step(ad.y, pad.z * 0.45) + step(ad.y, 0.35) * step(ad.x, pad.z * 0.45));
	// Chevrones hacia el centro, fuera del anillo
	float chev = step(pad.z + 1.2, r) * step(r, pad.z + 4.5) * step(abs(fract((ad.y - ad.x * 0.6 + r) * 0.35) - 0.5), 0.12) * step(ad.x, 1.6);
	return clamp(ring + cross_m + chev, 0.0, 1.0);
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
	// Triplanar: en caras inclinadas (bordillos, rampas) el patrón no se estira.
	vec2 p = planar_uv(wpos, wnorm);
	float grain = fbm(vec3(p * 1.7, 0.0));
	float big = fbm2(vec3(p * 0.05, 3.0));
	vec3 col = base_color * (0.8 + 0.4 * grain);
	float patchm = smoothstep(0.62, 0.66, big);
	col = mix(col, patch_color, patchm);
	// Grietas solo en zonas dañadas (máscara de ruido grande): no se lee como baldosa. Fuera de
	// ellas y de lejos no se calculan (9 celdas por píxel).
	float damage = smoothstep(0.56, 0.72, fbm2(vec3(p * 0.045, 9.0)));
	float crack = 0.0;
	if (damage > 0.01 && length(VERTEX) < 90.0) {
		crack = (1.0 - smoothstep(0.012, 0.04, cracks(p * crack_scale))) * damage;
	}
	col *= 1.0 - crack * 0.6;
	float lines = road_lines(p) * (0.55 + 0.45 * smoothstep(0.25, 0.7, grain + big * 0.5));
	col = mix(col, line_color, lines * (1.0 - crack));
	// Marcas de uso: huellas de neumático/oruga a lo largo de la avenida y manchas de aceite.
	float lane = abs(fract((abs(p.x) - 4.0) / 7.0) - 0.5);
	float skid = (1.0 - smoothstep(0.03, 0.09, lane)) * smoothstep(0.45, 0.75, fbm2(vec3(p.x * 0.3, p.y * 0.02, 13.0))) * step(abs(p.x), road_half_width);
	col *= 1.0 - skid * 0.3;
	float oil = smoothstep(0.74, 0.8, fbm2(vec3(p * 0.22, 21.0)));
	col = mix(col, col * 0.45, oil * 0.7);
	// Marcas de aterrizaje: pintura gastada y quemaduras de tobera en el centro.
	float padm = (landing_pad(p, pad_a) + landing_pad(p, pad_b)) * landing_marks;
	float wornp = smoothstep(0.3, 0.75, grain + big * 0.4);
	col = mix(col, pad_color * (0.7 + 0.3 * grain), clamp(padm, 0.0, 1.0) * wornp * (1.0 - crack));
	float burn = (1.0 - smoothstep(0.0, pad_a.z * 0.6, length(p - pad_a.xy))) + (1.0 - smoothstep(0.0, pad_b.z * 0.6, length(p - pad_b.xy)));
	col *= 1.0 - burn * landing_marks * 0.45 * smoothstep(0.3, 0.8, grain);
	float puddle = smoothstep(1.0 - puddle_amount * 0.35, 1.0 - puddle_amount * 0.35 + 0.04, fbm2(vec3(p * 0.08, 5.0)));
	col = mix(col, col * 0.55, puddle);
	ALBEDO = col;
	float rv = rough_var(wpos);
	ROUGHNESS = clamp(mix(mix(mix(0.92 + rv, 0.8, max(lines, padm * wornp)), 0.55, oil), 0.12, puddle), 0.08, 1.0);
	METALLIC = 0.0;
	SPECULAR = mix(0.35, 0.6, puddle);
}
