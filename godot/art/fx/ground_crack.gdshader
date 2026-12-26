shader_type spatial;
// Grietas radiales en el suelo (pisadas y aterrizajes pesados). Procedural: sin texturas.
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;
uniform float seed = 0.0;
uniform float fade = 1.0;
float h(float n) { return fract(sin(n * 91.345 + seed) * 47453.5453); }
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x) / 6.2831853 + 0.5;
	float n = 9.0;
	float cell = floor(a * n);
	// Cada sector tiene una grieta quebrada que se afina hacia fuera.
	float off = 0.5 + (h(cell) - 0.5) * 0.5 + 0.10 * sin(r * 17.0 + h(cell + 3.0) * 20.0) + 0.05 * sin(r * 41.0 + cell);
	float reach = 0.55 + 0.42 * h(cell + 11.0);
	float w = 0.075 * (1.0 - smoothstep(0.0, reach, r)) / max(r, 0.12);
	float line = (1.0 - smoothstep(w * 0.6, w, abs(fract(a * n) - off))) * step(r, reach);
	// Anillo quebrado y placa hundida en el centro.
	float ring_r = 0.40 + 0.05 * sin(a * 37.0 + seed);
	float ring = 1.0 - smoothstep(0.008, 0.022, abs(r - ring_r));
	ring *= step(0.35, h(floor(a * 13.0) + 29.0));
	float dent = 0.35 * (1.0 - smoothstep(0.15, 0.42, r));
	ALBEDO = vec3(0.07, 0.055, 0.05);
	ALPHA = clamp(max(max(line, ring), dent), 0.0, 1.0) * 0.85 * fade * (1.0 - smoothstep(0.85, 1.0, r));
}
