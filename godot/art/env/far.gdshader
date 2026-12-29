shader_type spatial;
// Fondo lejano (ciudad arrasada, montañas y humo): color por vértice (lineal) con la bruma ya mezclada.
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 tint : source_color = vec3(1.0);
void fragment() {
	ALBEDO = COLOR.rgb * tint;
}
