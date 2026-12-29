shader_type spatial;
// Cabina: armazón con luz horneada, filos encendidos, botones que parpadean y luz de alarma.
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
uniform float alert = 0.0;
uniform float power = 1.0;
uniform float hp = 1.0;
uniform float energy = 1.0;
uniform vec3 glow : source_color = vec3(0.25, 0.78, 1.0);
uniform vec3 paint : source_color = vec3(0.24, 0.34, 0.48);
uniform float roll = 0.0;
uniform float climb = 0.0;
uniform float spd = 0.0;
uniform float rev = 0.2;
// E18: fogonazo del arma propia. flash_at = dónde está la boca, en tangentes de la vista.
uniform float flash = 0.0;
uniform vec2 flash_at = vec2(1.0, -0.4);
uniform vec3 flash_col : source_color = vec3(1.0, 0.75, 0.42);
varying vec2 scr;
void vertex() {
	vec3 v = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	scr = v.xy;   // la cabina está a ~1 m: basta su posición para graduar la luz
}
// Reloj redondo con aguja, 270 grados.
vec3 dial(vec2 p, float v, vec3 g, float red) {
	float r = length(p);
	float a = atan(-p.x, -p.y) / 6.2831853;      // 0 abajo, crece en sentido horario
	a = a < 0.0 ? a + 1.0 : a;
	float k = (a - 0.125) / 0.75;
	vec3 c = vec3(0.015, 0.022, 0.035);
	float on = step(0.0, k) * step(k, 1.0);
	float tick = step(abs(fract(k * 10.0 + 0.5) - 0.5), 0.05) * step(0.72, r) * step(r, 0.88) * on;
	c = mix(c, k > red ? vec3(1.2, 0.2, 0.1) : vec3(0.75, 0.85, 0.95), tick);
	float arc = step(0.60, r) * step(r, 0.68) * on * step(k, v);
	c = mix(c, (k > red ? vec3(1.3, 0.25, 0.1) : g) * 1.2, arc);
	float na = (0.125 + 0.75 * v) * 6.2831853;
	vec2 d = vec2(-sin(na), -cos(na));
	float along = dot(p, d);
	float needle = step(abs(dot(p, vec2(d.y, -d.x))), 0.028) * step(-0.12, along) * step(along, 0.74);
	c = mix(c, vec3(1.4, 0.5, 0.12), needle);
	return mix(c, vec3(0.12), step(r, 0.10));
}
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
	} else if (t > 4.5 && t < 7.5) {
		vec2 p = UV * 2.0 - 1.0;
		float r = length(p);
		if (r > 1.0) { discard; }
		if (t < 5.5) {
			// Horizonte artificial: la línea se inclina con la nave y baja al trepar.
			float cs = cos(roll); float sn = sin(roll);
			vec2 q = vec2(cs * p.x + sn * p.y, -sn * p.x + cs * p.y);
			float y = q.y + climb * 0.55;
			c = y > 0.0 ? vec3(0.10, 0.34, 0.62) : vec3(0.36, 0.20, 0.09);
			c = mix(c, vec3(0.95), step(abs(y), 0.018));
			c = mix(c, vec3(0.85), step(abs(fract(y * 4.0 + 0.5) - 0.5), 0.05) * step(abs(q.x), 0.24) * step(0.06, abs(y)));
			c = mix(c, vec3(1.5, 0.75, 0.1), step(abs(p.y), 0.03) * step(0.20, abs(p.x)) * step(abs(p.x), 0.55));
			c = mix(c, vec3(1.5, 0.75, 0.1), step(length(p), 0.05));
		} else {
			c = dial(p, (t < 6.5 ? spd : rev) * power, g, t < 6.5 ? 0.82 : 0.75);
		}
		c = mix(c, vec3(0.20, 0.23, 0.30) * (1.2 + p.y * 0.6), step(0.90, r));
	} else if (t > 7.5 && t < 8.5) {
		float st = step(0.5, fract(UV.x * 2.2 + UV.y * 1.6));
		c = mix(vec3(0.030, 0.030, 0.036), vec3(0.62, 0.40, 0.05), st) * UV2.y;
	} else if (t > 8.5 && t < 9.5) {
		c = vec3(0.030, 0.033, 0.042) * UV2.y;                 // goma y cuero
		c *= 1.0 + 0.25 * step(0.5, fract(UV.x * 14.0));
	} else if (t > 10.5) {
		c = vec3(0.74, 0.46, 0.15) * UV2.y;                    // latón
	} else if (t > 9.5) {
		c = paint * UV2.y * 0.55;                              // chapa pintada del robot
		c *= 1.0 - 0.30 * step(abs(fract(UV.y * 3.0) - 0.5), 0.014);
		c += g * 0.02;
	} else {
		c = mix(vec3(0.10, 0.02, 0.02), vec3(1.6, 0.12, 0.08), alert * step(0.5, fract(TIME * 1.4)));
	}
	if (flash > 0.0) {
		vec2 d = scr - flash_at;
		float lit = t > 0.5 && t < 7.5 ? 0.25 : 0.35 + 0.55 * min(UV2.y, 1.4);
		c += flash_col * flash * lit * (0.10 + 0.75 / (1.0 + 5.0 * dot(d, d)));
	}
	ALBEDO = c;
}
