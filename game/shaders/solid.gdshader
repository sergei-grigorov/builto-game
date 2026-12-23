shader_type spatial;
// Материал всех предметов, построек и существ.
render_mode specular_disabled, cull_back;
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
	face = NORMAL;
	world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	up = world_n.y;
	away = -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z;
}

void fragment() {
	vec3 dye = pow(tint.rgb, vec3(0.4545));
	vec3 c = mix(paint_thing(COLOR.rgb, normalize(world_n)), vec3(1.0), plain) * dye;
	if (kind == 5.0) {
		ALBEDO = vec3(0.0);
		EMISSION = lin(flame(clamp(dot(NORMAL, VIEW), 0.0, 1.0)));
	} else {
		ALBEDO = lin(snow_on(c, season_b.x * step(0.5, tint.a)));
	}
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		// Свет ровный, наклон грани не важен; чужая тень ложится на всё, кроме листвы.
		DIFFUSE_LIGHT += (drawn(kind) ? 1.0 : cast_shadow(NORMAL, LIGHT, ATTENUATION)) * LIGHT_COLOR / PI;
	} else {
		DIFFUSE_LIGHT += glow_bands(dot(NORMAL, LIGHT), ATTENUATION) * LIGHT_COLOR / PI;
	}
}
