shader_type spatial;
// E16 · Humo pesado de guerra: columnas que duran segundos. Mismos datos por instancia que puff.gdshader:
//   columna 0 = nacimiento, duración, semilla · 1 = velocidad · 2 = tamaño inicial, final, tipo · 3 = posición
// Tipos: 0 humo negro de combustible · 1 polvo y vapor claro · 2 llama de un resto ardiendo
// Tres tonos con relieve y borde que se deshilacha. Escribe profundidad en la pasada transparente: las
// nubes se tapan bien entre sí (la MultiMesh no se ordena) y la tinta, que lee la copia opaca, no las contornea.
render_mode unshaded, shadows_disabled, cull_disabled, depth_draw_always;
uniform float now = 0.0;
varying flat float age;
varying flat float seed;
varying flat float kind;
varying float dist;

float h21(vec2 p) { p = fract(p * vec2(123.34, 345.45)); p += dot(p, p + 34.345); return fract(p.x * p.y); }
float vn(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	vec3 a = MODEL_MATRIX[0].xyz;
	vec3 vel = MODEL_MATRIX[1].xyz;
	vec3 c = MODEL_MATRIX[2].xyz;
	float t = now - a.x;
	age = t / max(a.y, 0.01);
	seed = a.z;
	kind = c.z;
	float alive = step(0.0, t) * step(age, 1.0);
	float drag = kind > 1.5 ? 1.2 : 2.6;
	vec3 p = MODEL_MATRIX[3].xyz + vel * (1.0 - exp(-drag * t)) / drag;
	p.y += (kind < 0.5 ? 1.9 : (kind < 1.5 ? 0.7 : 2.4)) * t;       // el humo caliente sube a velocidad constante
	p.xz += vec2(0.9, 0.4) * t * (0.5 + 0.12 * t) * step(kind, 1.5);   // viento del mapa
	float size = mix(c.x, c.y, 1.0 - exp((kind > 1.5 ? -5.0 : -3.2) * age)) * alive;
	if (kind > 1.5) { size *= 1.0 - 0.75 * age; }
	VERTEX = (INV_VIEW_MATRIX * vec4(VERTEX.xy * size, 0.0, 0.0)).xyz + p;
	dist = -(VIEW_MATRIX * vec4(VERTEX, 1.0)).z;
	MODELVIEW_MATRIX = VIEW_MATRIX;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.y = -p.y;
	vec2 q = p * 2.1 + vec2(seed * 37.0, seed * 91.0 - age * (kind > 1.5 ? 3.0 : 1.1));
	float big = vn(q);
	float fine = vn(q * 2.6 + 7.0) * 0.6 + vn(q * 5.9 + 19.0) * 0.4;
	float n = big * 0.55 + fine * 0.45;
	float r = length(p) + (big - 0.5) * 0.42 + (fine - 0.5) * 0.40;
	// Se rompe en jirones: el ruido muerde el borde primero y al final toda la nube.
	float gone = smoothstep(0.55, 1.0, age);
	float dens = min(1.0 - smoothstep(0.62 - 0.30 * gone, 0.90 - 0.25 * gone, r), smoothstep(gone * 0.80 - 0.10, gone * 0.80 + 0.06, n));
	// Pegada a la cámara se abre en trama: el humo no puede dejar al jugador a ciegas.
	dens *= smoothstep(4.0, 15.0, dist);
	// Borde en trama fina: se ve blando y las nubes se siguen tapando bien.
	float ign = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
	if (dens <= ign * 0.96 + 0.02) { discard; }
	// Relieve falso: esfera + bultos del ruido, luz desde arriba a la izquierda.
	float lit = dot(vec2(-0.40, 0.75), p) * 0.50 + (big - 0.5) * 0.55 + (fine - 0.5) * 0.95;
	float hi = smoothstep(0.08, 0.34, lit);
	float mid = smoothstep(-0.34, -0.06, lit);
	vec3 c;
	if (kind < 0.5) {
		c = mix(mix(vec3(0.050, 0.042, 0.050), vec3(0.105, 0.090, 0.095), mid), vec3(0.205, 0.175, 0.170), hi);
		c = mix(c, vec3(1.25, 0.42, 0.08), (1.0 - smoothstep(0.03, 0.17, age)) * (1.0 - mid * 0.6));   // todavía arde por dentro
		c = mix(c, vec3(0.30, 0.25, 0.25), 0.55 * smoothstep(0.35, 1.0, age));
	} else if (kind < 1.5) {
		c = mix(mix(vec3(0.50, 0.39, 0.32), vec3(0.68, 0.55, 0.44), mid), vec3(0.86, 0.73, 0.58), hi);
		c = mix(c, vec3(0.80, 0.68, 0.55), 0.5 * smoothstep(0.35, 1.0, age));
	} else {
		float k = r + age * 0.55 + (0.5 - n) * 0.4;
		c = mix(vec3(1.75, 1.35, 0.60), vec3(1.45, 0.55, 0.10), smoothstep(0.22, 0.34, k));
		c = mix(c, vec3(0.80, 0.16, 0.04), smoothstep(0.55, 0.68, k));
	}
	ALBEDO = c;
	ALPHA = 1.0;
}
