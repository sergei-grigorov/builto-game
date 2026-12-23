shader_type spatial;
render_mode specular_disabled, ambient_light_disabled;
#include "toon.gdshaderinc"
// Ком земли: неровный шар с мягкими гранями и контуром. Красный канал - форма, зелёный - оттенок.

const vec3 DARK = vec3(0.400, 0.160, 0.045);
const vec3 PALE = vec3(0.560, 0.260, 0.075);
const vec3 SOIL_DIM = vec3(0.60, 0.47, 0.40);

varying flat float tint;

void vertex() {
	float seed = INSTANCE_CUSTOM.r * 40.0;
	tint = INSTANCE_CUSTOM.g;
	vec3 n = NORMAL;
	VERTEX *= 1.0 + 0.13 * sin(n.x * 2.4 + seed) + 0.11 * sin(n.y * 2.7 + seed * 2.0)
			+ 0.10 * sin(n.z * 2.9 + seed * 3.0);
}

void fragment() {
	ALBEDO = mix(DARK, PALE, tint);
}

void light() {
	float raw = dot(NORMAL, LIGHT);
	float lit = smoothstep(-0.05, 0.25, raw) * ATTENUATION;
	vec3 tone = mix(SOIL_DIM * 0.85, vec3(1.0), lit) + 0.35 * smoothstep(0.62, 0.78, raw) * lit;
	DIFFUSE_LIGHT += tone * LIGHT_COLOR / PI;
}
