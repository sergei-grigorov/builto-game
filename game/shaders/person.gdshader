shader_type spatial;
// Человек и руки игрока: 6 рубаха, 7 штаны или юбка, 8 кожа, 9 волосы, 10 матросская полоса, 11 шляпа, 12 штаны в полоску.
render_mode unshaded, fog_disabled, cull_back;
#include "toon.gdshaderinc"

const float GLOSS = 1.0; // блик лепных фигур

instance uniform vec4 shirt : source_color = vec4(0.50, 0.54, 0.27, 1.0);
instance uniform vec4 pants : source_color = vec4(0.38, 0.29, 0.22, 1.0);
instance uniform vec4 skin : source_color = vec4(1.0);
instance uniform vec4 hair : source_color = vec4(0.42, 0.25, 0.13, 1.0);
instance uniform vec4 hat : source_color = vec4(1.0);

varying mediump vec3 paint; // готовая краска: свет, тени в углах и огни посчитаны в вершинах
varying vec2 rib; // рубчик вязки: место поперёк него и насколько он виден
varying vec2 far; // туман (а для карты теней - сила тени) и высота в мире

void vertex() {
	float kind = floor(UV.x + 0.5);
	vec3 dye = kind == 6.0 ? shirt.rgb : kind == 7.0 || kind == 12.0 ? pants.rgb : kind == 8.0 ? skin.rgb : kind == 9.0 ? hair.rgb : kind == 11.0 ? hat.rgb : vec3(1.0);
	vec3 world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float away = distance(w, CAMERA_POSITION_WORLD);
	vec3 light = fill_at(world_n, COLOR.a) + beam_at(world_n);
	if (amb_light.w > 0.5) light += fires_on(w, world_n, COLOR.a);
	// Кожа в тени не чернеет: свет проходит вглубь и возвращается тёплым. Одежде достаётся отсвет слабее.
	light += (amb_light.rgb * 0.7 + sun_light.rgb * 0.3) * (kind == 8.0 ? vec3(0.40, 0.33, 0.27) : vec3(0.09)) * COLOR.a;
	paint = film(lin(COLOR.rgb) * dye * light + gleam_at(world_n, normalize(CAMERA_POSITION_WORLD - w), COLOR.a, UV.y < -0.5 ? GLOSS * 0.12 : GLOSS));
	rib = vec2(UV.y, clamp(1.5 - away * 0.22, 0.0, 1.0) * (kind == 10.0 ? 0.80 : kind == 12.0 ? 0.55 : 0.30));
	far = vec2(for_shade(CAMERA_VISIBLE_LAYERS) ? shade_left(w.xz) : fog_at(away), w.y);
}

void fragment() {
	if (for_shade(CAMERA_VISIBLE_LAYERS)) ALBEDO = stamp(far.y, far.x);
	else ALBEDO = mix(paint * (1.0 - rib.y * clamp(1.0 - abs(fract(rib.x) - 0.5) * 4.4, 0.0, 1.0)), fog_tint.rgb, far.x);
}
