shader_type spatial;
// Acero industrial pintado: nervios (contenedores/paneles), remaches, óxido en
// manchas y en aristas biseladas, rayones metálicos. metallic/roughness calibrados:
// la pintura es dieléctrica (metallic 0.15) y el metal expuesto sí es metálico.
#include "res://art/env/env_common.gdshaderinc"

uniform vec3 paint_color : source_color = vec3(0.62, 0.42, 0.14);
uniform vec3 rust_color : source_color = vec3(0.32, 0.15, 0.07);
uniform float rib_frequency = 2.2;
uniform float rib_strength : hint_range(0.0, 1.0) = 0.35;
uniform float rust : hint_range(0.0, 1.0) = 0.35;
uniform float hazard : hint_range(0.0, 1.0) = 0.0;

varying vec3 wpos;
varying vec3 lpos;
varying vec3 lnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lpos = VERTEX;
	lnorm = NORMAL;
}

void fragment() {
	vec3 an = abs(lnorm);
	vec2 uv = an.y > 0.6 ? lpos.xz : (an.x > an.z ? lpos.zy : lpos.xy);
	float n = fbm(wpos * 1.3);
	float ribs = 0.5 + 0.5 * sin(uv.x * rib_frequency * 6.2831);
	vec3 col = paint_color * (0.85 + 0.2 * n) * (1.0 - rib_strength * 0.35 * ribs);
	// Franjas de peligro amarillo/negro (barandas, bordes de plataforma)
	if (hazard > 0.0) {
		float stripe = step(0.5, fract((uv.x + uv.y) * 0.6));
		col = mix(col, mix(vec3(0.9, 0.7, 0.1), vec3(0.04), stripe), hazard * step(an.y, 0.6));
	}
	// Remaches en rejilla
	vec2 rv = fract(uv * 1.6) - 0.5;
	float rivet = 1.0 - smoothstep(0.035, 0.06, length(rv));
	col *= 1.0 + rivet * 0.25;
	// Óxido: manchas + aristas
	float edge = bevel_edge(COLOR);
	float r = smoothstep(1.0 - rust, 1.0 - rust + 0.18, fbm(wpos * 0.45 + vec3(2.0)) * 0.8 + edge * 0.45);
	col = mix(col, rust_color * (0.7 + 0.5 * n), r);
	// Rayones (metal desnudo)
	float scratch = step(0.985, vnoise(vec3(uv.x * 40.0, uv.y * 2.0, 1.0))) * (1.0 - r);
	col = mix(col, vec3(0.6), scratch + edge * 0.25 * (1.0 - r));
	// Oclusión de contacto y bisel más definido.
	float contact = (1.0 - smoothstep(0.0, 1.8, wpos.y)) * step(an.y, 0.6);
	col *= 1.0 - contact * 0.4;
	col *= 1.0 + edge * 0.1;
	ALBEDO = col;
	METALLIC = clamp(mix(0.15, 0.9, scratch + edge * 0.4 * (1.0 - r)), 0.0, 1.0);
	ROUGHNESS = clamp(mix(0.55, 0.85, r) - scratch * 0.3, 0.1, 1.0);
}
