shader_type spatial;
// Контур: та же модель, чуть раздутая и вывернутая. Толщина держится на экране и тает вдали.
render_mode unshaded, fog_disabled, cull_front, shadows_disabled;
#include "toon.gdshaderinc"
#include "sway.gdshaderinc"
#include "reach.gdshaderinc"

global uniform vec4 lamp; // общий свет: насколько темны контуры
uniform float width = 1.0;
uniform float reach = 42.0; // дальше контура нет
uniform float own_normal = 0.0; // 1 - нормаль самой модели: у людей она гнётся вместе с телом

varying flat vec3 ink;

vec3 unpack(vec2 e) {
	vec2 q = e * 2.0 - 1.0;
	float y = 1.0 - abs(q.x) - abs(q.y);
	vec2 s = vec2(q.x >= 0.0 ? 1.0 : -1.0, q.y >= 0.0 ? 1.0 : -1.0);
	vec2 r = y >= 0.0 ? q : (1.0 - abs(q.yx)) * s;
	return normalize(vec3(r.x, y, r.y));
}

void vertex() {
	float kind = floor(UV.x + 0.5);
	vec4 col = COLOR;
	float show = sway(VERTEX, col, UV, MODEL_MATRIX, kind, TIME);
	vec3 n = own_normal > 0.5 ? NORMAL : unpack(UV2);
	vec4 p = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float z = max(-p.z, 0.05);
	p.xyz += normalize(MODELVIEW_NORMAL_MATRIX * n) * width * z * 0.0032 * mix(1.0, 0.30, st(2.5, 28.0, z)) * (1.0 - st(reach * 0.8, reach, z));
	POSITION = PROJECTION_MATRIX * p;
	if (show < 0.001 || seen(MODEL_MATRIX[3].xz) < 0.5 || kind == 4.0 || z > reach) {
		POSITION = vec4(0.0, 0.0, -2.0, 1.0);
	}
	// Линия в тон предмету: та же краска, только темнее и чуть лиловее.
	ink = col.rgb * vec3(0.46, 0.40, 0.50) + vec3(0.03, 0.01, 0.05);
	if (kind >= 1.0 && kind <= 3.0) ink = col.rgb * vec3(0.30, 0.52, 0.58);
	if (kind == 13.0) ink = vec3(0.36, 0.31, 0.40);
	if (kind == 5.0) ink = vec3(0.90, 0.36, 0.06);
	if (kind >= 6.0 && kind <= 9.0) ink = vec3(0.34, 0.20, 0.18);
	ink = lin(ink) * (kind == 5.0 ? vec3(1.0) : lamp.rgb);
	ink = mix(ink, fog_tint.rgb, fog_at(z));
}

void fragment() {
	ALBEDO = ink;
}
