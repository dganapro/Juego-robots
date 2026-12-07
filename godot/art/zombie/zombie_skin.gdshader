shader_type spatial;
// Piel de zombi mutado: moteado en espacio objeto, venas que brillan con el
// color de la mutación (pulsan), zonas húmedas de carne (baja rugosidad) y
// oscurecimiento en las aristas biseladas. Sin texturas: barato en web.
// Un material por TIPO de zombi (compartido por todo el pool).

uniform vec3 skin : source_color = vec3(0.36, 0.42, 0.3);
uniform vec3 flesh : source_color = vec3(0.45, 0.16, 0.14);
uniform vec3 glow : source_color = vec3(0.75, 1.0, 0.25);
uniform float glow_strength = 0.8;
uniform float flesh_amount : hint_range(0.0, 1.0) = 0.3;
// Contorno teñido por tipo: Enjambre, Escupidor y Blindado se distinguen en la horda.
uniform float rim_amount : hint_range(0.0, 1.0) = 0.45;

varying vec3 opos;

float h3(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
float vn(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
	           mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	opos = VERTEX;
}

void fragment() {
	float n = vn(opos * 3.1) * 0.6 + vn(opos * 7.3) * 0.4;
	vec3 col = skin * (0.7 + 0.5 * n);
	float wet = smoothstep(1.0 - flesh_amount, 1.0 - flesh_amount + 0.12, vn(opos * 1.7 + vec3(3.0)));
	col = mix(col, flesh, wet);
	// Venas: bandas finas de ruido (isolíneas)
	float v = abs(fract(vn(opos * 2.3 + vec3(7.0)) * 6.0) - 0.5);
	float vein = (1.0 - smoothstep(0.015, 0.04, v)) * smoothstep(0.5, 0.8, n);
	float pulse = 0.65 + 0.35 * sin(TIME * 3.0 + opos.y * 2.0);
	float edge = COLOR.r * (1.0 - COLOR.g);
	col *= 1.0 - edge * 0.25;
	ALBEDO = col;
	ROUGHNESS = mix(0.85, 0.3, wet);
	SPECULAR = mix(0.3, 0.7, wet);
	// Contorno emisivo barato (fresnel) teñido por tipo: separa la silueta del
	// asfalto y de los muros beige con la niebla de altura, sin luces ni pasadas extra.
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = glow * vein * glow_strength * pulse + glow * fres * rim_amount * 0.35;
	RIM = rim_amount;
	RIM_TINT = 0.85;
}
