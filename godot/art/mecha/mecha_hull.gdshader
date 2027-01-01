shader_type spatial;
// Casco de mecha PBR procedural (sin texturas externas):
//  · líneas de panel en espacio objeto,
//  · desgaste de bordes (metal expuesto) en los biseles de BevelMesh,
//  · variación de color y rugosidad con ruido,
//  · suciedad que sube desde los pies (ground_ref = altura del mecha),
//  · residuos de combate contra zombis (residue 0..1, lo sube la espada),
//  · v3.1: rugosidad/metálico distintos por panel (lectura de placas reales),
//    costuras de energía que pulsan (energy_amount, color del chasis) y borde
//    de contorno (rim) para que la silueta del Mobile Suit se lea en la horda.

uniform vec3 base_color : source_color = vec3(0.66, 0.74, 0.86);
uniform float metallic_value : hint_range(0.0, 1.0) = 0.45;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.42;
uniform vec3 wear_color : source_color = vec3(0.72, 0.73, 0.75);
uniform float wear : hint_range(0.0, 1.0) = 0.35;
uniform float grime : hint_range(0.0, 1.0) = 0.3;
uniform float grime_height = 3.2;
uniform float ground_ref = 0.0;
uniform float residue : hint_range(0.0, 1.0) = 0.0;
uniform vec3 residue_color : source_color = vec3(0.14, 0.18, 0.05);
uniform float panel_scale = 1.15;
uniform float panel_depth : hint_range(0.0, 1.0) = 0.35;
uniform vec3 energy_color : source_color = vec3(0.5, 0.9, 1.0);
uniform float energy_amount : hint_range(0.0, 2.0) = 0.0;
uniform float rim_amount : hint_range(0.0, 1.0) = 0.25;
uniform float panel_variation : hint_range(0.0, 1.0) = 0.35;
// Salto visual B: Temperatura del arma (0..1 = 0..100) y sobrecarga (Berserker /
// Fusión ígnea). heat_response por rol: rejillas/articulaciones (joint) responden
// más que el blindaje pintado. Los escribe MechaController solo al cambiar ≥ 2 %.
uniform float heat : hint_range(0.0, 1.0) = 0.0;
uniform float overdrive : hint_range(0.0, 1.0) = 0.0;
uniform float heat_response : hint_range(0.0, 1.0) = 0.3;
uniform vec3 heat_color : source_color = vec3(1.0, 0.36, 0.08);

// Etapa Modelos M1: material de casco ÚNICO para piezas fusionadas por pivote
// (MeshMerge). CUSTOM0 = posición local de la pieza + rol, CUSTOM1 = normal local.
// Tabla por rol (0 primary, 1 secondary, 2 dark, 3 accent, 4 joint):
//   role_colors · role_params = (metálico, rugosidad, mult. de desgaste, energía)
//   role_params2 = (rim, respuesta al calor)
uniform bool use_role_table = false;
uniform vec4 role_colors[5] : source_color;
uniform vec4 role_params[5];
uniform vec4 role_params2[5];

// E5: daño por zona (0..1; índice = zona − 1): hollín, metal desnudo y brasas.
uniform float zone_damage[6];

// E16: resplandor de los propulsores sobre el casco (lo escribe Thrusters; sin luz dinámica).
uniform float jet_glow = 0.0;
uniform vec3 jet_from = vec3(0.0);
uniform vec3 jet_color : source_color = vec3(1.0, 0.62, 0.26);

// E18: fogonazo de las armas propias sobre el casco (MechaController._update_flash).
uniform float gun_glow = 0.0;
uniform vec3 gun_from = vec3(0.0);

// Cuerpo unido (RigMesh): tres filas de matriz por pieza.
#ifdef RIG
uniform vec4 rig[RIG];
#endif
varying float v_dmg;
varying float v_modeled;  // 1 = pieza de Blender: detalle real, sin rejilla de paneles
varying float v_ao;
varying vec3 wpos;
varying vec3 lpos;
varying vec3 lnorm;
varying vec3 v_col;
varying vec4 v_par;
varying vec2 v_par2;

#include "res://art/style/noise.gdshaderinc"
float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) { return gav_vn(x); }

void vertex() {
	v_dmg = 0.0;
	v_modeled = 0.0;
	v_ao = 1.0;
#ifdef RIG
	{
		int b = int(CUSTOM2.x + 0.5) * 3;
		vec4 rp = vec4(VERTEX, 1.0);
		VERTEX = vec3(dot(rig[b], rp), dot(rig[b + 1], rp), dot(rig[b + 2], rp));
		NORMAL = normalize(vec3(dot(rig[b].xyz, NORMAL), dot(rig[b + 1].xyz, NORMAL), dot(rig[b + 2].xyz, NORMAL)) + vec3(1e-6));
	}
#endif
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (use_role_table) {
		lpos = CUSTOM0.xyz;
		lnorm = CUSTOM1.xyz;
		int r = clamp(int(CUSTOM0.w + 0.5), 0, 4);
		v_col = role_colors[r].rgb;
		v_par = role_params[r];
		v_par2 = role_params2[r].xy;
		int zone = int(floor(CUSTOM1.w * 0.1 + 0.001));
		float detail = CUSTOM1.w - float(zone) * 10.0;
		v_modeled = step(0.5, detail);
		v_ao = mix(1.0, detail - 1.0, v_modeled);
		if (zone > 0) { v_dmg = zone_damage[clamp(zone - 1, 0, 5)]; }
	} else {
		lpos = VERTEX;
		lnorm = NORMAL;
		v_col = base_color;
		v_par = vec4(metallic_value, roughness_value, 1.0, energy_amount);
		v_par2 = vec2(rim_amount, heat_response);
	}
}

void fragment() {
	float n1 = vnoise(wpos * 2.7);
	float n2 = vnoise(wpos * 0.6 + vec3(11.0));

	// Líneas de panel (en el plano de cada cara)
	vec3 an = abs(lnorm);
	vec3 p = lpos * panel_scale;
	vec2 pp = an.x > 0.5 ? p.yz : (an.y > 0.5 ? p.xz : p.xy);
	vec2 g = abs(fract(pp + 0.5) - 0.5);
	float seam = smoothstep(0.455, 0.49, max(g.x, g.y)) * (1.0 - v_modeled);
	// Identidad de cada panel: cada placa con su tono, brillo y metal propios.
	vec3 cell_id = floor(vec3(pp + 0.5, dot(an, vec3(1.0, 2.0, 3.0))));
	float panel_r = hash(cell_id + vec3(5.0));
	// Costuras de energía: solo algunas juntas, con pulso lento.
	float energy_seam = seam * step(0.86, hash(cell_id + vec3(17.0))) * v_par.w;

	// Desgaste de bordes: los biseles de BevelMesh vienen pintados en COLOR (rojo).
	// Mallas sin color (cilindros) llegan como blanco → 0 desgaste.
	float edge = COLOR.r * (1.0 - COLOR.g);
	float worn = clamp(smoothstep(0.35, 0.75, edge * (0.55 + 0.9 * n1)) * (wear * v_par.z) * 1.6, 0.0, 1.0);

	vec3 col = v_col * (0.9 + 0.2 * n2) * (1.0 - panel_variation * 0.12 + panel_variation * 0.24 * mix(panel_r, 0.5, v_modeled));
	col *= 1.0 - seam * panel_depth;
	// Los biseles atrapan la luz: un poco más claros incluso sin desgaste.
	col *= 1.0 + edge * 0.12;
	col = mix(col, wear_color, worn);

	// Suciedad acumulada desde el suelo
	float h = wpos.y - ground_ref;
	float gm = grime * (1.0 - smoothstep(0.0, grime_height, h)) * (0.55 + 0.45 * vnoise(wpos * 1.3));
	gm += grime * 0.25 * seam;
	col = mix(col, col * 0.32 + vec3(0.06, 0.05, 0.035), clamp(gm, 0.0, 1.0));

	// Residuos de combate (manchas que crecen con residue)
	float rn = vnoise(wpos * 0.85 + vec3(3.0, 7.0, 1.0)) * 0.7 + n1 * 0.3;
	float rmask = smoothstep(1.0 - residue, 1.0 - residue + 0.12, rn) * step(0.001, residue);
	col = mix(col, residue_color, rmask * 0.9);

	// Oclusión horneada: recovecos y juntas de las piezas modeladas.
	col *= mix(0.30, 1.0, smoothstep(0.15, 0.85, v_ao));
	// Daño por zona: primero raspones, luego hollín y al final grietas al rojo.
	float dn = vnoise(lpos * 3.1 + vec3(9.0)) * 0.6 + vnoise(lpos * 8.3) * 0.4;
	float scr = smoothstep(0.02, 0.05, v_dmg) * smoothstep(0.985 - v_dmg * 0.25, 1.0 - v_dmg * 0.2, vnoise(vec3(lpos.x * 3.0 + lpos.y * 14.0, lpos.y * 2.0, lpos.z * 5.0)));
	col = mix(col, wear_color, scr);
	float soot = smoothstep(0.98 - v_dmg * 0.52, 1.06 - v_dmg * 0.46, dn + 0.10 * v_dmg);
	col = mix(col, col * 0.12 + vec3(0.02, 0.016, 0.018), soot * 0.9);
	ALBEDO = col;
	// Costuras de energía; en sobrecarga se tiñen de rojo fundido y laten más rápido.
	vec3 seam_col = mix(energy_color, vec3(1.0, 0.22, 0.05), overdrive);
	float pulse = 0.7 + 0.3 * sin(TIME * mix(2.5, 7.0, overdrive) + panel_r * 6.28);
	vec3 emit = seam_col * (energy_seam * (1.0 + overdrive * 1.5) + seam * overdrive * v_par2.y * 0.5) * pulse * 2.5;
	// Calor: las juntas y biseles de las piezas que responden se ponen al rojo
	// desde ~35 % de Temperatura (el glow HDR solo recoge los valores altos).
	float hot = smoothstep(0.35, 1.0, heat) * v_par2.y;
	emit += heat_color * hot * (seam * 1.8 + edge * 0.7) * (0.85 + 0.15 * sin(TIME * 9.0 + panel_r * 6.28)) * 2.2;
	float crack = abs(vnoise(lpos * 4.7 + vec3(2.0)) - 0.5);
	float ember = smoothstep(0.55, 1.0, v_dmg) * (1.0 - smoothstep(0.012, 0.05, crack)) * soot * smoothstep(0.50, 0.62, vnoise(lpos * 1.6 + vec3(21.0)));
	emit += mix(vec3(1.0, 0.20, 0.03), vec3(1.0, 0.62, 0.18), 1.0 - smoothstep(0.0, 0.02, crack)) * ember * (0.8 + 0.2 * sin(TIME * 7.0 + lpos.y * 5.0)) * 3.0;
	if (jet_glow > 0.0) {
		vec3 jl = jet_from - wpos;
		float jd = dot(jl, jl);
		vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		float jw = clamp(dot(wn, jl / sqrt(jd + 0.01)) * 0.7 + 0.3, 0.0, 1.0) / (1.0 + jd * 0.16);
		emit += (col + 0.06) * jet_color * smoothstep(0.10, 0.45, jw) * jet_glow * 2.4;
	}
	if (gun_glow > 0.0) {
		vec3 gl = gun_from - wpos;
		float gd = dot(gl, gl);
		vec3 gn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		// Envuelve el canto: desde atrás se ve el borde encendido del robot.
		float gw = clamp(dot(gn, gl / sqrt(gd + 0.01)) * 0.6 + 0.4, 0.0, 1.0) / (1.0 + gd * 0.022);
		emit += (col + 0.10) * vec3(1.0, 0.70, 0.34) * smoothstep(0.12, 0.40, gw) * gun_glow * 2.6;
	}
	EMISSION = emit;
	RIM = v_par2.x;
	RIM_TINT = 0.4;
	// El metal caliente pierde brillo especular (óxido térmico leve).
	float heat_dull = hot * 0.15;
	METALLIC = clamp(mix(v_par.x + (panel_r - 0.5) * panel_variation * 0.3, 0.95, worn) * (1.0 - gm * 0.6) * (1.0 - rmask * 0.7), 0.0, 1.0);
	ROUGHNESS = clamp(mix(mix(v_par.y + (panel_r - 0.5) * panel_variation * 0.25, 0.28, worn), 0.9, clamp(gm, 0.0, 1.0)) * (1.0 - rmask * 0.55) + seam * 0.15 + heat_dull, 0.04, 1.0);
	SPECULAR = 0.5;
}
