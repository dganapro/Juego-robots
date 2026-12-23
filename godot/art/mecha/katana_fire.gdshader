shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Hoja al rojo blanco: filo encendido, mesa naranja y lomo negro. heat 0 = encendida · 1 = Fusión ígnea.
// Coordenadas de blade.glb: -Y punta, -Z filo; la curva es la de kage_build.py (blade()).
uniform float heat : hint_range(0.0, 1.0) = 0.0;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	float s = clamp((-lp.y - 0.42) / 5.2, 0.0, 1.0);
	float u = (lp.z + 0.62 * s * s) / 0.17;             // -1 filo … +1 lomo
	float w = 0.10 * sin(lp.y * 7.0 + TIME * 6.0) + 0.06 * sin(lp.y * 17.0 - TIME * 9.0);
	float e = u + w - heat * 0.9;
	vec3 c = mix(vec3(1.0, 0.93, 0.66), vec3(1.0, 0.60, 0.13), smoothstep(-0.34, -0.26, e));
	c = mix(c, vec3(0.86, 0.17, 0.02), smoothstep(0.16, 0.24, e));
	c = mix(c, vec3(0.07, 0.02, 0.03), smoothstep(0.52, 0.60, e));
	ALBEDO = c * (1.25 + heat * 0.7);
}
