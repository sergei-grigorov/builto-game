shader_type spatial;
// Прохожие вдали: одним множеством, руки и ноги качает сама вершина. UV2 - чей это брусок (+-1 нога, +-2 рука, 0 тело) и где сустав.
// INSTANCE_CUSTOM: x - место в шаге (меньше нуля - стоит), y, z, w - рубаха, штаны и волосы, упакованные в число.
render_mode unshaded, fog_disabled, cull_back;
#include "toon.gdshaderinc"

uniform float pace = 7.2; // радиан в секунду: шаг в шаг со скоростью
instance uniform vec4 skin : source_color = vec4(1.0);

varying flat vec3 dye;
varying vec4 lit;
varying vec2 tone;

vec3 unpack(float v) {
	return lin(vec3(floor(v / 65536.0), floor(mod(v, 65536.0) / 256.0), mod(v, 256.0)) / 255.0);
}

void vertex() {
	float go = step(0.0, INSTANCE_CUSTOM.x);
	float s = sin(TIME * mix(1.3, pace, go) + abs(INSTANCE_CUSTOM.x) * 6.2832);
	float a = abs(UV2.x) > 1.5 ? sign(UV2.x) * s * mix(0.10, 0.50, go) : sign(UV2.x) * s * 0.52 * go;
	float cs = cos(a);
	float sn = sin(a);
	vec3 p = VERTEX - vec3(0.0, UV2.y, 0.0);
	VERTEX = vec3(p.x, p.y * cs - p.z * sn + UV2.y - go * 0.05 * s * s, p.y * sn + p.z * cs);
	NORMAL = vec3(NORMAL.x, NORMAL.y * cs - NORMAL.z * sn, NORMAL.y * sn + NORMAL.z * cs);
	float kind = floor(UV.x + 0.5);
	dye = kind == 6.0 ? unpack(INSTANCE_CUSTOM.y) : kind == 7.0 ? unpack(INSTANCE_CUSTOM.z) : kind == 8.0 ? skin.rgb : kind == 9.0 ? unpack(INSTANCE_CUSTOM.w) : vec3(1.0);
	vec3 world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	tone = vec2(dot(world_n, sun_dir.xyz) * 6.0 + 0.4, w.y);
	lit = vec4(0.0, 0.0, 0.0, fog_at(distance(w, CAMERA_POSITION_WORLD)));
	if (amb_light.w > 0.5) lit.rgb = fires(w + world_n * 0.35);
}

void fragment() {
	if (for_shade(CAMERA_VISIBLE_LAYERS)) ALBEDO = stamp(tone.y);
	else ALBEDO = mix(lin(COLOR.rgb * mix(vec3(0.74, 0.71, 0.84), vec3(1.0), clamp(tone.x, 0.0, 1.0))) * dye * (amb_light.rgb + sun_light.rgb + lit.rgb), fog_tint.rgb, lit.w);
}
