shader_type spatial;
// Hormigón desgastado triplanar: juntas de paneles, manchas que escurren hacia
// abajo, aristas desconchadas (biseles) y, opcionalmente, fachada con ventanas
// (unas encendidas en cálido, otras rotas/oscuras) sin geometría extra.
#include "res://art/env/env_common.gdshaderinc"

uniform vec3 base_color : source_color = vec3(0.52, 0.51, 0.48);
uniform vec3 stain_color : source_color = vec3(0.24, 0.23, 0.21);
uniform float panel_size = 3.0;
uniform float windows : hint_range(0.0, 1.0) = 0.0;
uniform vec3 window_light : source_color = vec3(1.0, 0.72, 0.4);
uniform float window_glow = 1.6;
uniform float scorch : hint_range(0.0, 1.0) = 0.25;

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 an = abs(wnorm);
	vec2 uv = an.y > 0.6 ? wpos.xz : (an.x > an.z ? wpos.zy : wpos.xy);
	float n = fbm(wpos * 0.9);
	vec3 col = base_color * (0.82 + 0.3 * n);
	// Juntas de paneles
	vec2 g = abs(fract(uv / panel_size + 0.5) - 0.5);
	float joint = smoothstep(0.47, 0.495, max(g.x, g.y)) * (1.0 - step(0.6, an.y));
	col *= 1.0 - joint * 0.45;
	// Manchas que escurren (más largas en vertical)
	float drip = fbm2(vec3(uv.x * 1.6, wpos.y * 0.12, 3.0));
	float stains = smoothstep(0.52, 0.8, drip) * (1.0 - step(0.6, an.y));
	col = mix(col, stain_color, stains * 0.6);
	// Quemaduras de combate
	float sc = smoothstep(1.0 - scorch * 0.5, 1.0, fbm2(wpos * 0.15 + vec3(4.0)));
	col = mix(col, vec3(0.05), sc * 0.8);
	// Aristas desconchadas y bien definidas: el bisel capta luz, el borde interior se oscurece.
	float edge = bevel_edge(COLOR);
	col = mix(col, col * 1.3 + vec3(0.05), edge * smoothstep(0.25, 0.65, n));
	col *= 1.0 - edge * (1.0 - smoothstep(0.2, 0.5, n)) * 0.35;
	// Oclusión de contacto con el suelo (base más oscura, da peso y escala).
	float contact = (1.0 - smoothstep(0.0, 2.2, wpos.y)) * (1.0 - step(0.6, an.y));
	col *= 1.0 - contact * 0.45;
	// Marcas de uso: rozaduras horizontales a altura de mecha y salpicaduras.
	float scuff = smoothstep(0.78, 0.92, vnoise(vec3(uv.x * 0.6, wpos.y * 4.0, 2.0))) * step(1.0, wpos.y) * (1.0 - step(0.6, an.y));
	col *= 1.0 - scuff * 0.25;
	// Polvo sobre cornisas/losas y suciedad acumulada al pie del muro (más alta que el contacto).
	float dust = top_dust(wnorm, wnorm.y < 0.75 ? 0.0 : fbm2(wpos * 0.6 + vec3(7.0)));
	col = mix(col, vec3(0.42, 0.39, 0.34), dust * 0.35);
	float dirt = base_grime(wpos.y, 3.5, wnorm, drip);
	col = mix(col, stain_color * 0.6, dirt * 0.35);
	vec3 emit = vec3(0.0);
	if (windows > 0.0 && an.y < 0.5) {
		vec2 cell = uv / vec2(3.2, 3.6);
		vec2 f = fract(cell);
		vec2 id = floor(cell);
		float frame = step(0.18, f.x) * step(f.x, 0.82) * step(0.22, f.y) * step(f.y, 0.78);
		float r = hash13(vec3(id, 3.0));
		float lit = step(0.82, r) * windows;
		float broken = step(r, 0.25);
		vec3 glass = mix(vec3(0.05, 0.07, 0.09), vec3(0.015), broken);
		col = mix(col, glass, frame * windows);
		emit = window_light * window_glow * lit * frame * (0.7 + 0.3 * hash13(vec3(id, 9.0)));
	}
	ALBEDO = col;
	ROUGHNESS = clamp(mix(0.9, 0.55, joint * 0.3) - stains * 0.05 + rough_var(wpos) + dust * 0.05, 0.3, 1.0);
	METALLIC = 0.0;
	EMISSION = emit;
}
