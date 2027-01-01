shader_type spatial;
// Chispas, esquirlas, polvo y vapor: TODAS las partículas sueltas en una sola llamada de dibujo.
// La CPU escribe cada una al nacer (SparkFX.gd) y aquí se calcula su vuelo según la edad.
//   matriz: 0 = nacimiento, duración, tamaño · 1 = velocidad · 2 = gravedad Y, freno, semilla · 3 = posición
//   COLOR = tono · INSTANCE_CUSTOM.x = 1 nube, 0 chispa
// Mismo dibujo que dither_particle en estilo cómic.
render_mode unshaded, shadows_disabled, cull_disabled, depth_draw_never;
uniform float now = 0.0;
varying flat float k;
varying flat float seed;
varying flat vec4 tint;
varying flat float puff;

void vertex() {
	vec3 a = MODEL_MATRIX[0].xyz;
	vec3 vel = MODEL_MATRIX[1].xyz;
	vec3 c = MODEL_MATRIX[2].xyz;
	float t = now - a.x;
	k = t / max(a.y, 0.01);
	seed = c.z;
	tint = COLOR;
	puff = INSTANCE_CUSTOM.x;
	float alive = step(0.0, t) * step(k, 1.0);
	float v0 = max(length(vel), 0.001);
	float ts = c.y > 0.0 ? min(t, v0 / c.y) : t;
	vec3 p = MODEL_MATRIX[3].xyz + vel * (ts - 0.5 * c.y * ts * ts / v0);
	p.y += 0.5 * c.x * t * t;
	float size = a.z * mix(1.0, 0.2, smoothstep(0.0, 1.0, k)) * alive;
	VERTEX = (INV_VIEW_MATRIX * vec4(VERTEX.xy * size, 0.0, 0.0)).xyz + p;
	MODELVIEW_MATRIX = VIEW_MATRIX;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float steam = step(0.8, tint.g);
	float sand = step(0.18, tint.r - tint.b);
	if (puff > 0.5) {
		r += mix(0.13, 0.05, max(steam, sand)) * sin(ang * 5.0 + seed * 40.0);
	} else {
		ang += seed * 6.28;
		r *= 1.0 + 0.9 * pow(abs(sin(ang * 3.0)), 0.7) * (0.6 + 0.4 * sin(ang * 2.0 + seed * 9.0));
	}
	r /= max(pow(1.0 - k, 0.4), 0.01);
	if (r > 0.985) { discard; }
	vec3 c = tint.rgb;
	if (puff > 0.5) {
		float l = dot(p, normalize(vec2(-0.6, -0.8)));
		c = mix(c * mix(mix(vec3(0.52, 0.42, 0.68), vec3(0.86, 0.80, 0.76), sand), vec3(0.74, 0.81, 0.90), steam), c, smoothstep(-0.12, -0.04, l));
	} else {
		c = mix(c, vec3(1.0, 0.36, 0.06), 0.45);
		vec3 core = mix(c, vec3(1.0, 0.93, 0.70), 0.8) * 1.25;
		c = mix(core, c, smoothstep(0.38, 0.44, r));
		c = mix(c, c * vec3(0.85, 0.42, 0.40), smoothstep(0.70, 0.76, r));
	}
	ALBEDO = c;
	ALPHA = 1.0;
}
