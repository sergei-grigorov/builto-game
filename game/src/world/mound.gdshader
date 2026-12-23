shader_type spatial;
render_mode specular_disabled, ambient_light_disabled;
#include "toon.gdshaderinc"
// Куча: четыре тона с чёткими границами, от освещённой стороны до тени. Границы идут по пластам,
// а рисунок рыхлой земли делает их неровными, как мазок кисти.
// UV.x - насколько светел этот край пласта, у комьев на единицу больше. UV.y - высота над подошвой.

const vec3 LIGHT_TONE = vec3(0.880, 0.480, 0.125);
const vec3 MIDDLE_TONE = vec3(0.715, 0.305, 0.068);
const vec3 SHADE_TONE = vec3(0.445, 0.155, 0.036);
const vec3 DARK_TONE = vec3(0.290, 0.094, 0.021);

const vec3 LINE = vec3(0.165, 0.062, 0.016);

uniform sampler2D heap_paint : source_color, repeat_enable, filter_linear_mipmap;

varying vec3 place;
varying float brush;
varying float shade;
varying float line;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 spot = place.xz * 0.10 + place.y * vec2(0.07, -0.05);
	brush = (texture(heap_paint, spot, 2.0).g - 0.24) * 0.40 + (fract(UV.x) - 0.45) * 0.42;
	// У самой подошвы темнее: низ подвёрнут.
	shade = 1.0 - smoothstep(0.0, 0.06, UV.y);
	// Черта по самому низу: снаружи её рисует вывернутый контур, а спереди он уходит в траву.
	float rim = UV.y / max(fwidth(UV.y), 0.0001);
	line = (1.0 - smoothstep(2.4, 3.6, rim)) * (1.0 - smoothstep(0.03, 0.05, UV.y));
	ALBEDO = vec3(1.0);
}

void light() {
	float raw = dot(NORMAL, LIGHT) + brush;
	raw = min(raw, mix(0.38, 2.0, ATTENUATION));
	vec3 tone = mix(DARK_TONE, SHADE_TONE, smoothstep(0.12, 0.19, raw));
	tone = mix(tone, MIDDLE_TONE, smoothstep(0.40, 0.47, raw));
	tone = mix(tone, LIGHT_TONE, smoothstep(0.76, 0.84, raw));
	tone = mix(tone, SHADE_TONE, shade * 0.55);
	tone = mix(tone, LINE, line);
	DIFFUSE_LIGHT += tone * LIGHT_COLOR / PI;
}
