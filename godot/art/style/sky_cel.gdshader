shader_type sky;
// Cielo de cómic: turquesa profundo a ámbar, mesetas planas y pocas nubes finas. Barato (sin fbm).
uniform vec3 sun_dir = vec3(-0.6, 0.2, 0.77);
uniform vec3 top_c : source_color = vec3(0.02, 0.33, 0.47);
uniform vec3 mid_c : source_color = vec3(0.16, 0.62, 0.66);
uniform vec3 low_c : source_color = vec3(0.96, 0.76, 0.42);
float h1(float n) { return fract(sin(n * 91.345) * 47453.5453); }
float n1(float x) { float i = floor(x); float f = fract(x); f = f * f * (3.0 - 2.0 * f); return mix(h1(i), h1(i + 1.0), f); }
// Perfil periódico de mesetas: escalones con laderas empinadas.
float mesa(float az, float n, float seed) {
	float x = az / (2.0 * PI) * n;
	float i = floor(x); float f = fract(x);
	float a = h1(mod(i, n) + seed); float b = h1(mod(i + 1.0, n) + seed);
	a = floor(a * 4.0) / 3.0; b = floor(b * 4.0) / 3.0;
	return mix(a, b, smoothstep(0.40, 0.56, f)) + (n1(x * 9.0 + seed) - 0.5) * 0.10;
}
void sky() {
	vec3 d = EYEDIR; float y = d.y; float az = atan(d.x, d.z) + PI;
	float sa = dot(d, normalize(sun_dir));
	vec3 col = mix(low_c, mid_c, smoothstep(0.03, 0.24, y));
	col = mix(col, top_c, smoothstep(0.20, 0.75, y));
	col += vec3(1.0, 0.62, 0.22) * pow(max(sa, 0.0), 14.0) * 0.35;
	col = mix(col, vec3(1.35, 1.25, 0.95), smoothstep(0.9955, 0.9962, sa));
	// Nubes finas: trazos horizontales recortados
	for (int i = 0; i < 7; i++) {
		float k = float(i);
		if (abs(y - 0.165 - 0.055 * k) > 0.035) { continue; }   // lejos de esta franja no hay nube
		float c = h1(k + 3.0) * 2.0 * PI; float yy = 0.16 + 0.055 * k;
		float du = mod(az - c + 3.0 * PI, 2.0 * PI) - PI;
		float w = 0.35 + 0.4 * h1(k + 9.0);
		float t = (1.0 - (du * du) / (w * w)) * (0.010 + 0.012 * n1(du * 9.0 + k * 5.0));
		col = mix(col, mix(vec3(0.70, 0.86, 0.80), vec3(1.0, 0.90, 0.68), smoothstep(0.2, 0.9, sa)), step(abs(y - yy - 0.01 * n1(du * 4.0 + k)), t) * 0.85);
	}
	if (y < 0.19) {   // por encima de las mesetas no se calculan
		float h0 = 0.045 + mesa(az, 14.0, 2.0) * 0.115;
		float h2 = 0.015 + mesa(az, 22.0, 31.0) * 0.060;
		float face = step(0.55, n1(az * 38.0)) * 0.10;
		col = mix(col, mix(vec3(0.72, 0.50, 0.36), vec3(0.95, 0.66, 0.34), smoothstep(-0.2, 0.9, sa)) * (1.0 - face), smoothstep(h0 + 0.0012, h0 - 0.0012, y));
		col = mix(col, mix(vec3(0.55, 0.31, 0.17), vec3(0.80, 0.44, 0.16), smoothstep(-0.2, 0.9, sa)) * (1.0 - face * 1.6), smoothstep(h2 + 0.0012, h2 - 0.0012, y));
	}
	COLOR = col;
}
