// Ruido de valor precalculado (NoiseTex.gd): una lectura de textura 3D en lugar de 8 funciones
// hash por muestra. Mismo aspecto; los shaders que lo usan hacían hasta 250 hash por píxel.
uniform sampler3D gav_noise : filter_linear, repeat_enable;
float gav_vn(vec3 x) {
	vec3 i = floor(x);
	vec3 f = x - i;
	return textureLod(gav_noise, (i + f * f * (3.0 - 2.0 * f) + 0.5) * 0.03125, 0.0).r;
}
