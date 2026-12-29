shader_type canvas_item;
// Pantalla de la cabina: grietas por daño, estática por golpes, encendido y alarma. No lee la pantalla.
render_mode unshaded;
uniform float crack = 0.0;
uniform float noise = 0.0;
uniform float boot = 0.0;
uniform float alert = 0.0;
uniform float gforce = 0.0;   // caza: la vista se cierra desde los bordes
uniform float flare = 0.0;    // E18: cañón propio, velo cálido desde el lado del arma
uniform vec2 flare_at = vec2(0.6, 0.2);
uniform float rotor = 0.0;    // helicóptero: sombra de las palas sobre la burbuja
vec2 r2(vec2 p) { return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453); }
float edge(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); float a = 9.0; float b = 9.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 g = vec2(float(x), float(y)); float d = length(g + r2(i + g) - f);
		if (d < a) { b = a; a = d; } else if (d < b) { b = d; }
	}
	return b - a;
}
void fragment() {
	vec2 p = (UV - 0.5) * vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
	vec4 c = vec4(0.0);
	if (crack > 0.01) {
		// Dos impactos; crecen con el daño y nunca llegan al centro de la mira.
		float reach = 0.10 + 0.42 * crack;
		float l = 0.0;
		for (int i = 0; i < 2; i++) {
			vec2 q = p - (i == 0 ? vec2(-0.70, 0.22) : vec2(0.66, -0.20));
			float r = length(q);
			// Telaraña: celdas en polares, finas cerca del impacto y largas hacia fuera.
			float e = edge(vec2(atan(q.y, q.x) * 2.6 + float(i) * 7.0, log(r + 0.02) * 1.7));
			float m = clamp(1.0 - r / (reach * (i == 0 ? 1.0 : 0.8)), 0.0, 1.0);
			l = max(l, (1.0 - smoothstep(0.006, 0.035, e)) * smoothstep(0.0, 0.3, m) + smoothstep(0.022, 0.012, r));
		}
		l = min(l, 1.0) * smoothstep(0.13, 0.26, length(p));
		c = vec4(vec3(0.75, 0.92, 1.0), l * 0.5);
	}
	if (noise > 0.01) {
		float row = floor(UV.y * 150.0);
		float n = r2(vec2(floor(UV.x * 260.0), row) + floor(TIME * 40.0)).x;
		float band = step(0.72, r2(vec2(row * 0.13, floor(TIME * 18.0))).y);
		c = mix(c, vec4(vec3(0.6, 0.85, 1.0) * n, 0.42 * noise * band), step(c.a, 0.42 * noise * band));
	}
	if (alert > 0.0) {
		float v = smoothstep(0.42, 1.0, length(p)) * (0.35 + 0.25 * sin(TIME * 7.0));
		c = mix(c, vec4(1.0, 0.08, 0.05, v), step(c.a, v));
	}
	if (flare > 0.0) {
		float v = exp(-3.2 * length(p - flare_at)) * 0.55 * flare;
		c = mix(c, vec4(1.0, 0.86, 0.62, v), step(c.a, v));
	}
	if (gforce > 0.02) {
		float v = smoothstep(1.02 - 0.50 * gforce, 1.18 - 0.34 * gforce, length(p)) * 0.80 * gforce;
		c = mix(c, vec4(0.01, 0.01, 0.02, v), step(c.a, v));
	}
	if (rotor > 0.0 && UV.y < 0.34) {
		float x = p.x * 0.55 + (UV.y - 0.34) * 0.9;
		float v = smoothstep(0.10, 0.0, abs(fract(x + TIME * 2.6) - 0.5) - 0.02) * 0.11 * rotor * smoothstep(0.34, 0.05, UV.y);
		c = mix(c, vec4(0.0, 0.0, 0.02, v), step(c.a, v));
	}
	if (boot > 0.0) {   // se enciende desde el centro hacia arriba y abajo
		float open = 1.0 - boot;
		float a = step(open * 0.5, abs(UV.y - 0.5));
		c = mix(c, vec4(0.01, 0.03, 0.06, 1.0), a);
		c = mix(c, vec4(0.6, 0.95, 1.0, 1.0), smoothstep(0.012, 0.0, abs(abs(UV.y - 0.5) - open * 0.5)));
	}
	COLOR = c;
}
