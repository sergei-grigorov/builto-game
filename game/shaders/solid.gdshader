shader_type spatial;
// Материал всех предметов, построек и существ.
render_mode unshaded, fog_disabled, cull_back;
#include "thing.gdshaderinc"

instance uniform vec4 tint : source_color = vec4(1.0);
uniform float plain = 0.0; // 1 - только цвет tint, без рисунка

void vertex() {
	kind = floor(UV.x + 0.5);
	vec4 col = COLOR;
	float show = sway(VERTEX, col, UV, MODEL_MATRIX, kind, TIME);
	COLOR = col;
	VERTEX *= step(0.001, show);
	spot = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	SETTLE
}

void fragment() {
	if (for_shade(CAMERA_VISIBLE_LAYERS)) {
		ALBEDO = stamp(high);
	} else if (kind == 5.0) {
		ALBEDO = lin(flame(clamp(dot(NORMAL, VIEW), 0.0, 1.0)));
	} else {
		vec3 c = plain > 0.5 ? vec3(1.0) : paint_thing(COLOR.rgb, world_n);
		c = snow_on(c, season_b.x * step(0.5, tint.a));
		ALBEDO = mix(lin(c) * tint.rgb * (amb_light.rgb + sun_light.rgb + lit.rgb), fog_tint.rgb, lit.w);
	}
}
