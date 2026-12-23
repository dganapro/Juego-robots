shader_type spatial;
// Contorno por casco invertido: grosor constante en pantalla, se afina a lo lejos.
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;
uniform vec3 ink : source_color = vec3(0.09, 0.05, 0.15);
uniform float px = 2.2;
void vertex() {
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float d = max(-v.z, 0.1);
	float k = px * min(1.0, 45.0 / d) * d * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * 1080.0);
	v.xyz += normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz) * k;
	POSITION = PROJECTION_MATRIX * v;
}
void fragment() { ALBEDO = ink; }
