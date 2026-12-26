shader_type spatial;
// Материал всех предметов, построек и существ.
render_mode unshaded, fog_disabled, cull_back;
#include "thing.gdshaderinc"

instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform float lift = 0.0; // мелочь на земле: тень считаем от точки повыше, иначе она слишком низкая, чтобы её бросить
uniform float plain = 0.0; // 1 - только цвет tint, без рисунка
uniform float gloss = 1.0; // во сколько раз ярче блик: у зверей, как у людей, он лепной

void vertex() {
	kind = floor(UV.x + 0.5);
	vec4 col = COLOR;
	float show = sway(VERTEX, col, UV, MODEL_MATRIX, kind, TIME);
	COLOR = col;
	VERTEX *= step(0.001, show);
	spot = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	SETTLE
	if (for_shade(CAMERA_VISIBLE_LAYERS)) lit.w = shade_share(CAMERA_VISIBLE_LAYERS, world.xz); // карте теней туман не нужен
	gleam *= gloss;
	ready = vec4(film(lin(COLOR.rgb) * tint.rgb * (dim + beam) + gleam), season_b.x < 0.01 && plain < 0.5 && !drawn_on(kind, NORMAL) ? 1.0 : 0.0);
}

void fragment() {
	if (for_shade(CAMERA_VISIBLE_LAYERS)) {
		ALBEDO = stamp(tone.w + lift, lit.w);
	} else if (ready.w > 0.99) {
		mediump vec3 haze = fog_tint.rgb;
		ALBEDO = mix(ready.rgb, haze, lit.w);
	} else if (kind == 5.0) {
		ALBEDO = lin(mix(COLOR.rgb, flame(tone.x), 0.5)); // у каждого язычка свой тон: в середине светлее
	} else {
		mediump vec3 c = plain > 0.5 ? vec3(1.0) : paint_thing(COLOR.rgb);
		c = snow_on(c, season_b.x * step(0.5, tint.a));
		mediump vec3 light = dim + beam;
		mediump vec3 shine = gleam;
		if (kind == 30.0) {
			mediump vec3 clay = daub(gleam);
			c *= clay.z;
			light = dim * clay.x * vec3(1.06, 1.0, 0.94) + beam * clay.y;
			shine = vec3(0.0);
		}
		ALBEDO = mix(film(lin(c) * tint.rgb * light + shine), fog_tint.rgb, lit.w);
	}
}
