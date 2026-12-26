shader_type spatial;
// Partícula con trama de puntos (Bayer 4x4) y bordes duros. No escribe profundidad: así el píxel
// de personajes no le dibuja contorno. Con snap > 0 va en la misma grilla que los robots.
render_mode unshaded, shadows_disabled, cull_disabled, depth_draw_never;
uniform vec4 tint : source_color = vec4(1.0);
uniform float energy = 0.0;
uniform float cell = 2.0;
uniform float snap = 0.0;
uniform bool cel = false;   // cómic: chispas en estrella y humo de dos tonos, sin trama
uniform bool puff = false;
varying float seed;
void vertex() {
	mat4 m = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	m = m * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0, 0, 0), vec4(0, length(MODEL_MATRIX[1].xyz), 0, 0), vec4(0, 0, length(MODEL_MATRIX[2].xyz), 0), vec4(0, 0, 0, 1));
	MODELVIEW_MATRIX = VIEW_MATRIX * m;
	seed = fract(float(INSTANCE_ID) * 0.618);
}
float b2(vec2 a) { a = floor(a); return fract(a.x * 0.5 + a.y * a.y * 0.75); }
float b4(vec2 a) { return b2(0.5 * a) * 0.25 + b2(a); }
void fragment() {
	vec2 uv = UV;
	if (snap > 0.0) {
		vec2 o = (floor(FRAGCOORD.xy / snap) + 0.5) * snap - FRAGCOORD.xy;
		uv += dFdx(UV) * o.x + dFdy(UV) * o.y;
	}
	vec2 p = uv * 2.0 - 1.0;
	float r = length(p);
	float steam = step(0.8, tint.g);   // vapor claro: bordes suaves y sombra gris azulada, no violeta
	float sand = step(0.18, tint.r - tint.b);   // polvo del suelo: nube redonda, sombra cálida suave
	if (puff) { r += mix(0.13, 0.05, max(steam, sand)) * sin(atan(p.y, p.x) * 5.0 + seed * 40.0); }
	float a = clamp((1.0 - r) * 3.2, 0.0, 1.0) * COLOR.a * tint.a;
	// Lo que brilla no se transparenta: se consume desde el borde.
	if (energy > 0.0) { r /= max(pow(COLOR.a, 0.35), 0.01); a = clamp((1.0 - r) * 7.0, 0.0, 1.0); }
	if (cel) {
		float ang = atan(p.y, p.x) + seed * 6.28;
		if (!puff) { r *= 1.0 + 0.9 * pow(abs(sin(ang * 3.0)), 0.7) * (0.6 + 0.4 * sin(ang * 2.0 + seed * 9.0)); }
		r /= max(pow(COLOR.a, 0.4), 0.01);
		a = smoothstep(1.0, 0.97, r);
		if (a < 0.5) { discard; }
	}
	else if (a <= b4(FRAGCOORD.xy / max(cell, snap)) + 0.02) { discard; }
	vec3 c = tint.rgb * COLOR.rgb;
	if (cel && !puff) { c = mix(c, vec3(1.0, 0.36, 0.06), 0.45); }
	if (puff) {
		float l = dot(p, normalize(vec2(-0.6, -0.8)));
		c = mix(c * mix(mix(vec3(0.52, 0.42, 0.68), vec3(0.86, 0.80, 0.76), sand), vec3(0.74, 0.81, 0.90), steam), c, smoothstep(-0.12, -0.04, l));
		if (!cel) { c = mix(c, vec3(1.0, 0.80, 0.62), smoothstep(0.42, 0.48, l) * 0.6); }
	}
	else if (energy > 0.0) {
		// Fuego y chispas en tres tonos planos: núcleo crema, cuerpo del color, borde oscuro.
		vec3 core = mix(c, vec3(1.0, 0.93, 0.70), 0.8) * 1.25;
		c = mix(core, c, smoothstep(0.38, 0.44, r));
		c = mix(c, c * vec3(0.85, 0.42, 0.40), smoothstep(0.70, 0.76, r));
	}
	ALBEDO = c;
	ALPHA = 1.0;
}
