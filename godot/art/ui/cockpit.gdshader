shader_type spatial;
// Cabina: armazón con luz horneada, filos encendidos, botones que parpadean y luz de alarma.
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
uniform float alert = 0.0;
uniform float power = 1.0;
uniform float hp = 1.0;
uniform float energy = 1.0;
uniform vec3 glow : source_color = vec3(0.25, 0.78, 1.0);
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	float t = UV2.x;
	vec3 g = mix(glow, vec3(1.0, 0.16, 0.12), alert * (0.5 + 0.5 * sin(TIME * 7.0)));
	vec3 c = vec3(0.110, 0.128, 0.180) * UV2.y * 2.1;
	if (t < 0.5) {
		// Paneles, juntas y roce en los bordes.
		vec2 e = abs(UV - 0.5);
		c *= 1.0 + 0.35 * smoothstep(0.47, 0.49, max(e.x, e.y));
		float seam = step(abs(fract(UV.x * 4.0) - 0.5), 0.012) + step(abs(fract(UV.y * 3.0) - 0.5), 0.012);
		c *= 1.0 - 0.35 * clamp(seam, 0.0, 1.0);
		c += g * 0.030 * (1.0 - UV.y);
	} else if (t < 1.5) {
		c = g * 1.5 * power;
	} else if (t < 3.5) {
		vec2 q = UV * vec2(7.0, 4.0); vec2 f = abs(fract(q) - 0.5); vec2 id = floor(q);
		float on = step(0.35, h(id + floor(TIME * (0.4 + h(id)) )));
		vec3 k = h(id + 4.0) > 0.7 ? vec3(1.0, 0.65, 0.2) : (h(id + 4.0) > 0.35 ? g : vec3(0.35, 1.0, 0.6));
		c = mix(vec3(0.02, 0.03, 0.05), k * (0.25 + 0.85 * on * power), step(max(f.x, f.y), 0.34));
	} else {
		c = mix(vec3(0.10, 0.02, 0.02), vec3(1.6, 0.12, 0.08), alert * step(0.5, fract(TIME * 1.4)));
	}
	ALBEDO = c;
}
