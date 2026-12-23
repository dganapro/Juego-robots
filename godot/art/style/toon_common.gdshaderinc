// Estilo pintado: luz por bandas. ArtStyle.gd lo inyecta en los shaders del juego en memoria
// (los .gdshader originales no cambian: el estilo realista sigue disponible).
const vec3 GAV_SHADOW = vec3(0.30, 0.22, 0.46);

vec3 gav_grade(vec3 c, float sat, float lift) {
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	c = max(mix(vec3(l), c, sat), vec3(0.0));
	return pow(c, vec3(lift));
}

#ifdef GAV_CEL
void light() {
	// Cómic: un solo corte duro entre luz y sombra; la sombra casi negra la pone el ambiente.
	float ndl = dot(NORMAL, LIGHT);
	float a = LIGHT_IS_DIRECTIONAL ? smoothstep(0.42, 0.58, ATTENUATION) : ATTENUATION;
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * (smoothstep(0.08, 0.11, ndl) * 0.80 + smoothstep(0.72, 0.75, ndl) * 0.20) * a;
	float s = pow(max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0), 90.0);
	SPECULAR_LIGHT += LIGHT_COLOR / PI * smoothstep(0.40, 0.46, s) * (1.0 - ROUGHNESS) * 1.1 * a;
	float rim = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 3.5) * smoothstep(-0.3, 0.4, -dot(VIEW, LIGHT) + 0.15);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * smoothstep(0.34, 0.38, rim) * GAV_RIM * mix(0.55, 1.0, a);
}
#else
void light() {
	// Tres tonos: sombra (la pone el ambiente violeta), medio y luz.
	float ndl = dot(NORMAL, LIGHT);
	float a = ATTENUATION;
	float mid = smoothstep(-0.02, 0.03, ndl);
	float hi = smoothstep(0.42, 0.47, ndl);
	float sh = smoothstep(0.35, 0.6, a);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * (mid * 0.62 + hi * 0.38) * (LIGHT_IS_DIRECTIONAL ? sh : a);
	// Brillo recortado, solo en lo pulido.
	float s = pow(max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0), 60.0);
	SPECULAR_LIGHT += LIGHT_COLOR / PI * smoothstep(0.45, 0.55, s) * (1.0 - ROUGHNESS) * 0.9 * (LIGHT_IS_DIRECTIONAL ? sh : a);
	// Filo de contraluz: recorta la silueta contra el atardecer.
	float rim = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 3.0) * smoothstep(-0.55, 0.25, -dot(VIEW, LIGHT) + 0.2);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * smoothstep(0.32, 0.4, rim) * GAV_RIM * mix(0.4, 1.0, sh);
}
#endif
