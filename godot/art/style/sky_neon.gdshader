shader_type sky;
// Noche de neón: azul profundo a magenta, estrellas, luna a franjas y dos perfiles de ciudad
// con ventanas encendidas. Barato: sin fbm y sin texturas.
uniform vec3 sun_dir = vec3(-0.6, 0.2, 0.77);
uniform vec3 top_c : source_color = vec3(0.010, 0.014, 0.060);
uniform vec3 mid_c : source_color = vec3(0.085, 0.050, 0.260);
uniform vec3 low_c : source_color = vec3(0.620, 0.100, 0.480);
float h1(float n) { return fract(sin(n * 91.345) * 47453.5453); }
float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void sky() {
	vec3 d = EYEDIR; float y = d.y; float az = atan(d.x, d.z) + PI;
	vec3 col = mix(low_c, mid_c, smoothstep(0.0, 0.20, y));
	col = mix(col, top_c, smoothstep(0.12, 0.62, y));
	// Estrellas
	vec2 sp = vec2(az * 46.0 * max(sqrt(1.0 - y * y), 0.15), y * 60.0);
	vec2 si = floor(sp); vec2 sf = fract(sp) - 0.5;
	float sr = h2(si);
	vec2 so = (vec2(h2(si + 7.0), h2(si + 13.0)) - 0.5) * 0.7;
	float star = step(0.86, sr) * smoothstep(0.075, 0.02, length(sf - so)) * (0.55 + 0.45 * sin(TIME * (1.0 + sr * 3.0) + sr * 40.0));
	col += mix(vec3(0.6, 0.85, 1.0), vec3(1.0, 0.65, 0.95), h2(si + 3.0)) * star * smoothstep(0.10, 0.35, y);
	// Luna a franjas
	vec3 sd = normalize(vec3(sun_dir.x, 0.26, sun_dir.z));
	vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), sd)); vec3 up = cross(sd, rt);
	vec2 m = vec2(dot(d, rt), dot(d, up)) / 0.17;
	float front = step(0.0, dot(d, sd));
	float ml = length(m);
	float cut = step(0.10 + 0.32 * clamp(0.35 - m.y, 0.0, 1.0), fract(m.y * 5.5)) + step(0.35, m.y);
	vec3 mc = mix(vec3(1.0, 0.16, 0.55), vec3(1.0, 0.80, 0.38), smoothstep(-0.8, 0.8, m.y));
	col = mix(col, mc * 1.15, smoothstep(1.0, 0.985, ml) * clamp(cut, 0.0, 1.0) * front);
	col += vec3(0.95, 0.22, 0.60) * exp(-max(ml - 1.0, 0.0) * 2.4) * 0.26 * front * step(1.0, ml);
	// Ciudad: dos hileras de torres
	for (int i = 0; i < 2; i++) {
		float k = float(i);
		float n = 74.0 - 22.0 * k;
		float x = az / (2.0 * PI) * n; float id = floor(x); float fx = fract(x);
		float hh = h1(id + 17.0 * k);
		float top = 0.014 + (0.115 - 0.045 * k) * hh * hh + 0.012 * step(0.35, fx) * step(fx, 0.62) * step(0.5, h1(id + 5.0));
		if (y < top) {
			vec3 body = mix(vec3(0.075, 0.045, 0.190), vec3(0.022, 0.024, 0.085), k);
			vec2 w = vec2(fx * 7.0, y * 260.0);
			float on = step(0.72, h2(floor(w) + id * 3.1 + k * 50.0)) * step(0.25, fract(w.x)) * step(0.35, fract(w.y));
			vec3 wc = h1(id + 2.0) > 0.6 ? vec3(0.10, 0.75, 1.0) : (h1(id + 2.0) > 0.3 ? vec3(1.0, 0.30, 0.75) : vec3(1.0, 0.72, 0.35));
			col = body + wc * on * (0.40 + 0.25 * k);
			col += wc * smoothstep(top - 0.0022, top - 0.0008, y) * 0.55;   // remate de neón
		}
	}
	COLOR = col;
}
