shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Líneas de viento alrededor de la cámara (SpeedStreaks.gd). COLOR = ángulo, radio, fase, largo.
uniform vec3 wind = vec3(0.0, 0.0, 1.0);   // dirección del viento en espacio de cámara
uniform float travel = 0.0;                // metros recorridos
uniform float strength : hint_range(0.0, 1.0) = 0.0;
const float SPAN = 60.0;
varying float fade;

void vertex() {
	vec3 d = normalize(wind);
	vec3 u = normalize(cross(d, abs(d.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
	vec3 v = cross(d, u);
	float ang = COLOR.r * 6.2832;
	float t = fract(COLOR.b + travel / SPAN);
	vec3 p = (u * cos(ang) + v * sin(ang)) * mix(5.0, 13.0, COLOR.g) + d * ((t - 0.75) * SPAN);
	float len = mix(3.0, 8.0, COLOR.a) * (0.4 + 0.6 * strength);
	vec3 side = normalize(cross(d, p + vec3(0.001)));
	VERTEX = p + d * (UV.y - 0.5) * len + side * (UV.x - 0.5) * 0.15;
	fade = strength * smoothstep(0.0, 0.2, t) * smoothstep(1.0, 0.8, t);
}

void fragment() {
	ALBEDO = vec3(1.0, 0.98, 0.94);
	ALPHA = fade * 0.8 * sin(UV.y * 3.1416) * (1.0 - abs(UV.x * 2.0 - 1.0));
}
