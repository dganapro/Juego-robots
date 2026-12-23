shader_type sky;
// Cielo pintado: degradado de atardecer, sol, cirros, cúmulos de tres tonos y sierras en capas.
uniform vec3 sun_dir = vec3(-0.6, 0.2, 0.77);
uniform vec3 zenith : source_color = vec3(0.27, 0.33, 0.62);
uniform vec3 mid_c : source_color = vec3(0.70, 0.55, 0.74);
uniform vec3 horizon : source_color = vec3(1.0, 0.80, 0.48);
uniform vec3 cloud_dark : source_color = vec3(0.40, 0.33, 0.58);
uniform vec3 cloud_mid : source_color = vec3(0.56, 0.43, 0.67);
uniform vec3 cloud_lit : source_color = vec3(1.0, 0.84, 0.62);

float h2(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 x) {
	vec2 i = floor(x); vec2 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	float a = 0.5; float s = 0.0;
	for (int i = 0; i < 5; i++) { s += a * vn(p); p = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6)) * p; a *= 0.5; }
	return s;
}
// Cúmulos abombados: celdas redondas unidas (contorno de coliflor), en dos escalas.
float puffs(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); float m = 0.0;
	for (int y = -1; y <= 1; y++) { for (int x = -1; x <= 1; x++) {
		vec2 o = vec2(float(x), float(y));
		vec2 q = o + vec2(h2(i + o), h2(i + o + 17.3)) * 0.8 + 0.1 - f;
		m = max(m, 1.0 - dot(q, q) / (0.45 + 0.75 * h2(i + o + 5.1)));
	} }
	return max(m, 0.0);
}
// Cúmulos compuestos a mano: (azimut respecto al sol, altura de la base, medio ancho, alto).
const int CLOUDS = 12;
const vec4 CLOUD[12] = {
	vec4(0.62, 0.34, 0.60, 0.34), vec4(-0.72, 0.30, 0.52, 0.30), vec4(1.45, 0.24, 0.50, 0.30), vec4(-1.62, 0.27, 0.62, 0.36),
	vec4(2.35, 0.30, 0.60, 0.33), vec4(-2.60, 0.24, 0.50, 0.28), vec4(3.05, 0.44, 0.55, 0.26), vec4(0.10, 0.57, 0.62, 0.20),
	vec4(-0.30, 0.21, 0.26, 0.07), vec4(0.42, 0.20, 0.30, 0.08), vec4(1.95, 0.20, 0.34, 0.10), vec4(-2.10, 0.52, 0.45, 0.18)
};
// Devuelve la densidad de una nube: base plana, cima abombada.
float cumulus(vec2 q, float id) {
	vec2 o = vec2(id * 7.31, id * 3.17);
	float env = 1.0 - q.x * q.x;
	float crown = env * (0.45 + 0.75 * vn(vec2(q.x * 2.3, 0.0) + o));
	float body = min((crown - q.y) * 1.6, (q.y + 0.05 + 0.10 * vn(vec2(q.x * 5.0, 9.0) + o)) * 5.0);
	return body + (puffs(q * vec2(3.2, 3.0) + o) - 0.45) * 0.50 + (puffs(q * vec2(8.0, 7.0) + o) - 0.45) * 0.20;
}
void sky() {
	vec3 d = EYEDIR;
	float y = d.y;
	float az = atan(d.x, d.z);
	vec3 sd = normalize(sun_dir);
	float sa = dot(d, sd);
	float near_sun = smoothstep(-0.2, 1.0, sa);
	vec3 hor = mix(vec3(0.80, 0.52, 0.60), horizon, near_sun);
	vec3 col = mix(hor, mid_c, smoothstep(0.02, 0.30, y));
	col = mix(col, zenith, smoothstep(0.22, 0.85, y));
	// Cirros: pinceladas largas
	vec2 cu = d.xz / max(y + 0.18, 0.05);
	float st = fbm(vec2(dot(cu, vec2(0.8, 0.6)) * 0.9, dot(cu, vec2(-0.6, 0.8)) * 4.2));
	col = mix(col, mix(vec3(0.93, 0.66, 0.68), vec3(1.0, 0.86, 0.62), near_sun), smoothstep(0.52, 0.60, st) * 0.65 * smoothstep(0.05, 0.2, y));
	// Sol grande con halo
	col += vec3(1.0, 0.62, 0.28) * pow(max(sa, 0.0), 12.0) * 0.40;
	col = mix(col, vec3(1.0, 0.93, 0.74) * 1.35, smoothstep(0.9905, 0.9915, sa));
	// Cúmulos
	float saz = atan(sd.x, sd.z);
	for (int i = 0; i < CLOUDS; i++) {
		vec4 k = CLOUD[i];
		float du = mod(az - saz - k.x + 3.0 * PI, 2.0 * PI) - PI;
		vec2 q = vec2(du / k.z, (y - k.y) / k.w);
		if (abs(q.x) > 1.25 || q.y < -0.4 || q.y > 1.7) { continue; }
		float id = float(i) + 1.0;
		float c = cumulus(q, id);
		float m = smoothstep(0.0, 0.035, c);
		if (m <= 0.0) { continue; }
		vec2 sdir = normalize(vec2(-sign(k.x) * 0.75, 0.8));  // la luz llega desde el lado del sol
		float g = c - cumulus(q + sdir * 0.10, id);
		float lit = g * 1.5 + q.y * 0.42 - 0.02;
		vec3 cc = mix(cloud_dark, cloud_mid, smoothstep(0.10, 0.16, lit));
		cc = mix(cc, mix(vec3(0.88, 0.64, 0.76), vec3(0.96, 0.66, 0.62), near_sun), smoothstep(0.36, 0.41, lit));
		cc = mix(cc, mix(vec3(0.99, 0.82, 0.80), cloud_lit, near_sun), smoothstep(0.62, 0.67, lit));
		cc = mix(cc, hor, 0.22 * (1.0 - smoothstep(0.15, 0.45, y)));
		col = mix(col, cc, m);
	}
	// Sierras: cuatro capas, cada una más cercana y más saturada
	for (int i = 0; i < 4; i++) {
		float fi = float(i);
		vec2 q = vec2(cos(az), sin(az)) * (3.0 + fi * 1.6) + fi * 11.0;
		float r = fbm(q * 1.2) * 0.20 + puffs(q * 2.4) * 0.05;
		float top = 0.115 - fi * 0.032 + (r - 0.12) * (1.0 - fi * 0.12);
		float mk = smoothstep(top + 0.0015, top - 0.0015, y);
		vec3 far_c = mix(vec3(0.70, 0.50, 0.66), vec3(0.96, 0.68, 0.52), near_sun);
		vec3 near_c = mix(vec3(0.40, 0.25, 0.42), vec3(0.62, 0.30, 0.26), near_sun);
		vec3 rc = mix(far_c, near_c, fi / 3.0);
		float facet = smoothstep(0.50, 0.54, fbm(q * 5.0 + vec2(y * 26.0, y * 9.0)));
		rc *= mix(0.88, 1.08, facet);
		rc = mix(rc, far_c, smoothstep(top, top - 0.09, y) * 0.35);
		col = mix(col, rc, mk);
	}
	COLOR = col;
}
