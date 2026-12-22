shader_type spatial;
render_mode specular_disabled;

// Летящий ком земли: шар, помятый у каждого по-своему. Красный канал - номер, зелёный - оттенок.

const vec3 DARK = vec3(0.584, 0.258, 0.084);
const vec3 LIGHT_TONE = vec3(0.716, 0.371, 0.136);

uniform vec3 shade : source_color = vec3(0.78, 0.72, 0.66);

varying flat float tint;

void vertex() {
	float seed = INSTANCE_CUSTOM.r * 40.0;
	tint = INSTANCE_CUSTOM.g;
	vec3 n = NORMAL;
	float bulge = 0.09 * sin(n.x * 2.4 + seed) + 0.08 * sin(n.y * 2.7 + seed * 2.0)
			+ 0.07 * sin(n.z * 2.9 + seed * 3.0);
	VERTEX *= 1.0 + bulge;
}

void fragment() {
	ALBEDO = mix(DARK, LIGHT_TONE, tint);
}

void light() {
	float facing = smoothstep(-0.05, 0.4, dot(NORMAL, LIGHT));
	DIFFUSE_LIGHT += mix(shade * 0.3, vec3(1.0), facing) * LIGHT_COLOR * ATTENUATION / PI;
}
