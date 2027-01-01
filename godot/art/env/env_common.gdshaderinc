// Funciones compartidas por los shaders de entorno .
#include "res://art/style/noise.gdshaderinc"
float hash13(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
float vnoise(vec3 x) { return gav_vn(x); }
float fbm(vec3 p) {
	return vnoise(p) * 0.55 + vnoise(p * 2.07) * 0.3 + vnoise(p * 4.13) * 0.15;
}
// Dos octavas con la misma media y dispersión: para manchas grandes, donde la tercera no se ve.
float fbm2(vec3 p) {
	return vnoise(p) * 0.56 + vnoise(p * 2.07) * 0.34 + 0.05;
}
// Borde de celdas de Voronoi en 2D (grietas).
float cracks(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = vec2(hash13(vec3(i + g, 1.0)), hash13(vec3(i + g, 7.0)));
			float d = length(g + o - f);
			if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
		}
	}
	return d2 - d1;
}
// Arista biselada (BevelMesh pinta los biseles con COLOR = rojo).
float bevel_edge(vec4 c) {
	return c.r * (1.0 - c.g);
}
// --- Fase salto visual ---
// UV planar por eje dominante (triplanar barato: 1 muestra, sin texturas).
vec2 planar_uv(vec3 p, vec3 n) {
	vec3 a = abs(n);
	return a.y > 0.6 ? p.xz : (a.x > a.z ? p.zy : p.xy);
}
// Pesos triplanares suaves (para mezclar patrones 2D sin costura en biseles).
vec3 tri_weights(vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0));
	return w / (w.x + w.y + w.z + 1e-4);
}
// Rugosidad procedural: variación lenta + micro manchas (evita el plástico uniforme).
float rough_var(vec3 p) {
	return (vnoise(p * 0.35) - 0.5) * 0.18 + (vnoise(p * 3.1) - 0.5) * 0.08;
}
// Suciedad acumulada en la base de paredes (h = altura de la mancha) y polvo sobre caras superiores.
float base_grime(float y, float h, vec3 n, float noise) {
	float wall = 1.0 - step(0.6, abs(n.y));
	return (1.0 - smoothstep(0.0, h * (0.6 + 0.6 * noise), y)) * wall;
}
float top_dust(vec3 n, float noise) {
	return smoothstep(0.75, 0.95, n.y) * smoothstep(0.35, 0.7, noise);
}
