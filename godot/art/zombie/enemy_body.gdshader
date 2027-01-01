shader_type spatial;
// Cuerpo de los enemigos biomecánicos de Blender (tools/blender/enemies_build.py), todo en una superficie.
// UV.x = 0 piel · 1 hueso · 2 metal · 3 goma y hueco · 4 pintura de mecha · 5 luz propia. UV.y = herida abierta.
// COLOR.r = arista, COLOR.b = oclusión. Sin texturas; mallas y materiales compartidos por tipo.

uniform vec3 skin : source_color = vec3(0.30, 0.40, 0.38);
uniform vec3 flesh : source_color = vec3(0.45, 0.16, 0.14);
uniform vec3 glow : source_color = vec3(0.75, 1.0, 0.25);
uniform vec3 paint : source_color = vec3(0.30, 0.36, 0.42);
uniform vec3 bone_color : source_color = vec3(0.70, 0.64, 0.50);
// 1 = malherido: se abren heridas nuevas y salta la pintura.
uniform float hurt : hint_range(0.0, 1.0) = 0.0;
// Tamaño del cuerpo: los grandes llevan más detalle.
uniform float detail = 1.0;
uniform float relief = 1.0;
// Brillo de ojos y núcleo: sube al preparar el golpe y al romperse.
uniform float power = 2.0;
// Cuerpo unido (RigMesh): tres filas de matriz por pieza.
#ifdef RIG
uniform vec4 rig[RIG];
#endif
// Fogonazo de un impacto, ruptura y aviso de ruptura (a = cuánto tapa).
uniform vec4 flash : source_color = vec4(1.0, 1.0, 1.0, 0.0);

varying vec3 opos;
varying flat float kind;

#include "res://art/style/noise.gdshaderinc"
float vn(vec3 x) { return gav_vn(x); }

void vertex() {
	opos = VERTEX * detail + vec3(7.0);
#ifdef RIG
	{
		int b = int(CUSTOM0.x + 0.5) * 3;
		vec4 rp = vec4(VERTEX, 1.0);
		VERTEX = vec3(dot(rig[b], rp), dot(rig[b + 1], rp), dot(rig[b + 2], rp));
		NORMAL = normalize(vec3(dot(rig[b].xyz, NORMAL), dot(rig[b + 1].xyz, NORMAL), dot(rig[b + 2].xyz, NORMAL)) + vec3(1e-6));
	}
#endif
	kind = floor(UV.x + 0.5);
}

void fragment() {
	float big = vn(opos * 4.2);
	float fine = vn(opos * 17.0);
	float ao = COLOR.b;
	float edge = COLOR.r;
	vec3 col;
	vec3 emi = vec3(0.0);
	float rough = 0.85;
	float metal = 0.0;
	float bump = 0.0;   // relieve fino: rompe el corte de luz del estilo cómic
	if (kind < 0.5) {
		// Piel muerta: manchas, y carne viva donde está desgarrada.
		float sinew = vn(opos * vec3(21.0, 3.2, 21.0) + vec3(big * 2.0));   // tendones bajo la piel
		col = skin * (0.92 + 0.46 * big + 0.16 * fine);
		col *= mix(1.0, 0.60, smoothstep(0.40, 0.34, sinew) * smoothstep(0.35, 0.60, big + 0.2 * fine));
		col = mix(col, skin * vec3(0.72, 0.62, 0.78), smoothstep(0.55, 0.75, vn(opos * 2.3 + vec3(5.0))) * 0.6);
		float w = UV.y * 1.15 + (big - 0.5) * 0.42 + hurt * smoothstep(0.52, 0.64, vn(opos * 5.1 + vec3(11.0))) * 0.9;
		float open = smoothstep(0.46, 0.54, w);
		float lip = smoothstep(0.32, 0.46, w) * (1.0 - open);
		// Fibras del músculo, a lo largo de cada tramo.
		float fib = vn(opos * vec3(46.0, 5.0, 46.0));
		vec3 meat = flesh * (0.62 + 0.75 * fib) + vec3(0.10, 0.02, 0.02) * smoothstep(0.70, 0.80, fib);
		bump = mix(sinew * 0.030 + fine * 0.008, fib * 0.022, open) - open * 0.02;
		col = mix(mix(col, col * 0.45 + flesh * 0.15, lip), meat, open);
		// Infección: venas encendidas alrededor de la herida.
		float vein = 1.0 - smoothstep(0.02, 0.06, abs(fract(big * 5.0) - 0.5));
		emi = glow * vein * smoothstep(0.12, 0.42, w) * (1.0 - open) * 0.55;
		rough = mix(0.82, 0.30, open);
	} else if (kind < 1.5) {
		bump = fine * 0.010;
		col = bone_color * (0.72 + 0.38 * fine) * mix(vec3(1.0), vec3(0.62, 0.42, 0.34), smoothstep(0.55, 0.75, big) * 0.8);
		rough = 0.6;
	} else if (kind < 2.5) {
		float rust = smoothstep(0.50, 0.60, big + 0.16 * fine - edge * 0.12);
		col = mix(vec3(0.27, 0.29, 0.33) * (0.8 + 0.35 * fine), vec3(0.33, 0.15, 0.07) * (0.7 + 0.6 * fine), rust);
		col = mix(col, vec3(0.62, 0.65, 0.70), edge * 0.55 * (1.0 - rust));
		rough = mix(0.38, 0.95, rust);
		metal = 0.7 * (1.0 - rust);
	} else if (kind < 3.5) {
		col = vec3(0.055, 0.055, 0.065) * (0.8 + 0.5 * fine);
		rough = 0.6;
	} else if (kind > 4.5) {
		col = glow;
		float core = pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
		emi = mix(glow, vec3(1.0), 0.35 * core) * (0.45 + 0.45 * power) - col * 0.5;
	} else {
		// Blindaje arrancado: pintura saltada en los cantos, óxido debajo.
		float wear = vn(opos * vec3(5.0, 2.6, 5.0) / detail + vec3(3.0)) + 0.07 * fine + edge * 0.24 + 0.09 * hurt;
		float chip = smoothstep(0.86, 0.88, wear);
		float worn = smoothstep(0.80, 0.82, wear) - chip;
		float grime = smoothstep(0.45, 0.80, vn(opos * vec3(9.0, 1.6, 9.0)));
		col = paint * (0.82 + 0.30 * big) * mix(vec3(1.0), vec3(0.66, 0.58, 0.52), grime * 0.75);
		col = mix(col, paint * 0.45, worn * 0.7);
		col = mix(col, mix(vec3(0.34, 0.16, 0.08), vec3(0.42, 0.43, 0.46), step(0.62, fine)), chip);
		bump = -chip * 0.010 + fine * 0.003;
		rough = 0.55;
	}
	bump *= 1.0 / detail;
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	vec3 rx = cross(dpy, NORMAL);
	vec3 ry = cross(NORMAL, dpx);
	float det = dot(dpx, rx);
	// De lejos el relieve se apaga: ahí solo sería ruido.
	float near = smoothstep(60.0, 20.0, length(VERTEX));
	vec3 grad = sign(det) * (dFdx(bump) * rx + dFdy(bump) * ry) * near * relief;
	NORMAL = normalize(abs(det) * NORMAL - grad);
	ALBEDO = col * mix(0.30, 1.0, ao);
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.45;
	// Filo del color de cada tipo: la silueta se lee en la horda.
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO *= 1.0 - flash.a;
	EMISSION = mix(emi + glow * fres * 0.10, flash.rgb, flash.a);
	RIM = 0.4;
	RIM_TINT = 0.8;
}
