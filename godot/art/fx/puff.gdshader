shader_type spatial;
// E14 · Humo, fuego y polvo del combate: TODAS las nubes en una sola llamada de dibujo.
// Cada instancia guarda sus datos de nacimiento en la base de su matriz y el shader calcula
// posición, tamaño y color según la edad: la CPU solo escribe una vez, al crearla.
//   columna 0 = nacimiento, duración, semilla · 1 = velocidad · 2 = tamaño inicial, final, tipo · 3 = posición
// Tipos: 0 estela de misil · 1 humo oscuro · 2 polvo · 3 fuego · 4 cemento
// Dos tonos planos y sin escribir profundidad, igual que dither_particle: la tinta no lo contornea.
render_mode unshaded, shadows_disabled, cull_disabled, depth_draw_never;
uniform float now = 0.0;
varying flat float age;
varying flat float seed;
varying flat float kind;

void vertex() {
	vec3 a = MODEL_MATRIX[0].xyz;
	vec3 vel = MODEL_MATRIX[1].xyz;
	vec3 c = MODEL_MATRIX[2].xyz;
	float t = now - a.x;
	age = t / max(a.y, 0.01);
	seed = a.z;
	kind = c.z;
	float alive = step(0.0, t) * step(age, 1.0);
	float drag = kind > 2.5 && kind < 3.5 ? 5.0 : 3.2;
	vec3 p = MODEL_MATRIX[3].xyz + vel * (1.0 - exp(-drag * t)) / drag;
	p.y += (kind < 1.5 ? 1.1 : (kind < 2.5 || kind > 3.5 ? 0.35 : 2.4)) * t * t * 0.5;
	float size = mix(c.x, c.y, 1.0 - exp(-3.5 * age)) * alive;
	float an = seed * 6.28;
	vec2 q = mat2(vec2(cos(an), sin(an)), vec2(-sin(an), cos(an))) * VERTEX.xy;
	VERTEX = (INV_VIEW_MATRIX * vec4(q * size, 0.0, 0.0)).xyz + p;
	MODELVIEW_MATRIX = VIEW_MATRIX;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float an = atan(p.y, p.x);
	r += 0.055 * sin(an * 5.0 + seed * 40.0) + 0.04 * sin(an * 3.0 - seed * 17.0);
	// Se consume desde el borde en vez de transparentarse.
	float fade = 1.0 - smoothstep(0.35, 1.0, age);
	r /= max(pow(fade, 0.45), 0.01);
	if (r > 0.98) { discard; }
	float an2 = seed * 6.28;
	vec2 q = mat2(vec2(cos(an2), sin(an2)), vec2(-sin(an2), cos(an2))) * p;
	float lit = smoothstep(1.02, 0.94, length(q - vec2(-0.30, -0.42)));   // sombra en media luna: volumen
	vec3 c;
	if (kind < 0.5) {
		c = mix(vec3(0.60, 0.55, 0.62), vec3(0.90, 0.86, 0.82), lit);
		c = mix(vec3(1.5, 0.75, 0.25), c, smoothstep(0.02, 0.10, age));
	} else if (kind < 1.5) {
		c = mix(vec3(0.17, 0.12, 0.17), vec3(0.34, 0.27, 0.25), lit);
	} else if (kind < 2.5) {
		c = mix(vec3(0.72, 0.48, 0.34), vec3(0.94, 0.70, 0.48), lit);
	} else if (kind < 3.5) {
		vec3 body = mix(vec3(1.35, 0.62, 0.14), vec3(0.75, 0.20, 0.07), smoothstep(0.18, 0.42, age));
		vec3 core = mix(vec3(1.7, 1.45, 0.95), vec3(1.4, 0.70, 0.18), smoothstep(0.08, 0.36, age));
		c = mix(core, body, smoothstep(0.42, 0.50, r + age * 0.6));
		vec3 ash = mix(vec3(0.17, 0.12, 0.17), vec3(0.34, 0.27, 0.25), lit);
		c = mix(c, ash, smoothstep(0.42, 0.55, age + (r - 0.5) * 0.25));
	} else {
		c = mix(vec3(0.45, 0.42, 0.47), vec3(0.76, 0.72, 0.68), lit);
	}
	ALBEDO = c;
	ALPHA = 1.0;
}
