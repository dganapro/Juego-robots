shader_type spatial;
render_mode specular_disabled;
// Suelo del hangar: arena por bandas y plataforma de lanzamiento con franja de peligro.
// Un solo plano; recibe el sol del visor con el mismo corte duro del estilo cómic.
uniform float pad_r = 6.5;
uniform vec3 accent : source_color = vec3(1.0, 0.60, 0.18);
varying vec3 wp;
float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1.0, 0.0)), f.x), mix(h2(i + vec2(0.0, 1.0)), h2(i + vec2(1.0)), f.x), f.y);
}
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float r = length(wp.xz);
	float aa = max(fwidth(r), 0.002);
	// Arena: dos tonos recortados, alargados como dunas.
	float dune = n2(wp.xz * vec2(0.05, 0.16)) * 0.7 + n2(wp.xz * vec2(0.17, 0.5) + 9.0) * 0.3;
	vec3 sand = mix(vec3(0.72, 0.30, 0.07), vec3(0.90, 0.43, 0.10), smoothstep(0.47, 0.49, dune));
	sand = mix(sand, vec3(0.96, 0.57, 0.20), smoothstep(0.66, 0.68, dune));
	sand = mix(sand, vec3(0.90, 0.56, 0.26), smoothstep(40.0, 150.0, r));
	// Plataforma: losa oscura, juntas radiales, franja de peligro y anillo del color del robot.
	float ang = atan(wp.z, wp.x);
	vec3 pad = vec3(0.060, 0.072, 0.085);
	float seam = step(abs(fract(ang / (2.0 * PI) * 12.0) - 0.5) * r * 0.52, 0.03) * step(pad_r * 0.42, r);
	pad = mix(pad, vec3(0.02, 0.025, 0.03), seam);
	pad = mix(pad, vec3(0.11, 0.13, 0.15), smoothstep(aa, -aa, abs(r - pad_r * 0.42) - 0.05));
	float st = smoothstep(0.47, 0.53, abs(fract(ang / (2.0 * PI) * 44.0 + r * 0.55) - 0.5) * 2.0);
	pad = mix(pad, mix(vec3(0.03), vec3(0.92, 0.55, 0.02), st), smoothstep(-aa, aa, r - pad_r * 0.87));
	pad = mix(pad, vec3(0.02), smoothstep(-aa, aa, r - pad_r * 0.985));
	float on = smoothstep(aa, -aa, r - pad_r);
	ALBEDO = mix(sand, pad, on);
	float ring = smoothstep(aa, -aa, abs(r - pad_r * 0.80) - 0.07);
	EMISSION = accent * ring * 0.9;
	ROUGHNESS = 1.0;
}
void light() {
	float a = smoothstep(0.42, 0.58, ATTENUATION);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * a * step(0.05, dot(NORMAL, LIGHT));
}
