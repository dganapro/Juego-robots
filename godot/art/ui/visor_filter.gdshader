shader_type canvas_item;
// Filtro de visor: líneas de barrido finas, viñeta y un brillo lento que baja.
// No lee la pantalla (barato en web): solo oscurece y tiñe por encima.
render_mode unshaded;
uniform float lines = 0.10;
uniform float vignette = 0.42;
uniform vec3 tint : source_color = vec3(0.02, 0.05, 0.12);
void fragment() {
	float y = FRAGCOORD.y * SCREEN_PIXEL_SIZE.y;
	float px = max(1.0 / SCREEN_PIXEL_SIZE.y / 540.0, 1.0);   // ~270 líneas en cualquier resolución
	float l = step(1.0, mod(FRAGCOORD.y / px, 2.0)) * lines;
	vec2 c = (UV - 0.5) * vec2(1.0, 0.92);
	float v = smoothstep(0.36, 0.80, length(c)) * vignette;
	float roll = smoothstep(0.985, 1.0, 1.0 - abs(fract(y - TIME * 0.09) - 0.5)) * 0.03;
	COLOR = vec4(mix(tint, vec3(0.4, 0.75, 1.0), roll * 8.0), clamp(l + v + roll, 0.0, 0.8));
}
