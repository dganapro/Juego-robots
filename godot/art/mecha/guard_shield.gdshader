shader_type spatial;
// Escudo de guardia: placas pintadas, canal de energía, grietas según el daño y carga absorbida.
render_mode cull_disabled;
#define GAV_CEL
#define GAV_RIM 1.10
#include "res://art/style/toon_common.gdshaderinc"
uniform vec3 plate_color : source_color = vec3(0.24, 0.34, 0.48);
uniform vec3 trim_color : source_color = vec3(0.82, 0.34, 0.12);
uniform vec3 glow_color : source_color = vec3(0.5, 0.9, 1.0);
uniform float damage = 0.0;
uniform float charge = 0.0;
uniform float flash = 0.0;
vec2 r2(vec2 p) { return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453); }
float crack(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); float a = 9.0; float b = 9.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 g = vec2(float(x), float(y)); float d = length(g + r2(i + g) - f);
		if (d < a) { b = a; a = d; } else if (d < b) { b = d; }
	}
	return b - a;
}
void fragment() {
	float t = UV2.x;
	vec3 c = plate_color;
	if (t < 0.5) { c = mix(plate_color, vec3(0.05), 0.55); }          // canto
	else if (t < 1.5) { c = trim_color; }                              // bisel
	else if (t > 4.5 && t < 5.5) { c = mix(plate_color, vec3(1.0), 0.28); }  // centro
	else if (t > 5.5) { c = plate_color * 0.45 + vec3(0.03); }                  // dorso
	float seam = 1.0 - smoothstep(0.010, 0.022, abs(abs(UV.x) - 0.44)) * smoothstep(0.008, 0.018, abs(UV.y - 0.12));
	c *= 1.0 - 0.45 * seam * step(2.5, t) * step(t, 3.5);
	float cr = 1.0 - smoothstep(0.02, 0.075, crack(UV * vec2(3.2, 5.4) + 3.0));
	float hurt = smoothstep(1.02 - damage * 1.1, 1.0 - damage * 0.55, r2(floor(UV * 5.0)).x * 0.45 + (1.0 - length(UV)) * 0.55 + 0.12);
	cr *= hurt * step(0.04, damage) * step(0.5, t);
	c = mix(c, vec3(0.02), cr);
	ALBEDO = c;
	ROUGHNESS = 0.55; METALLIC = 0.0; SPECULAR = 0.0;
	float chan = step(1.5, t) * step(t, 2.5);
	vec3 e = glow_color * chan * (0.70 + 1.6 * charge);
	e += mix(glow_color, vec3(1.0, 0.75, 0.3), charge) * charge * 0.30 * step(3.5, t) * step(t, 5.5);
	e += vec3(1.0, 0.42, 0.12) * cr * damage * 0.9;
	// Dorso: es lo que ve el piloto. Contorno encendido y agarre legible.
	if (t > 5.5) { e += glow_color * smoothstep(0.80, 0.97, max(abs(UV.x) * 1.05, abs(UV.y))) * (0.5 + charge); c += vec3(0.05); }
	e += vec3(0.8, 0.95, 1.0) * flash * 0.5;
	EMISSION = e + c * 0.22;
}
