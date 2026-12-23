shader_type spatial;
// Человек и руки игрока: 6 рубаха, 7 штаны или юбка, 8 кожа, 9 волосы.
render_mode specular_disabled, cull_back;
#include "toon.gdshaderinc"

instance uniform vec4 shirt : source_color = vec4(0.50, 0.54, 0.27, 1.0);
instance uniform vec4 pants : source_color = vec4(0.38, 0.29, 0.22, 1.0);
instance uniform vec4 skin : source_color = vec4(1.0);
instance uniform vec4 hair : source_color = vec4(0.42, 0.25, 0.13, 1.0);

varying flat float kind;
varying vec3 world_n;

void vertex() {
	kind = floor(UV.x + 0.5);
	world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 t = kind == 6.0 ? shirt.rgb : kind == 7.0 ? pants.rgb : kind == 8.0 ? skin.rgb : kind == 9.0 ? hair.rgb : vec3(1.0);
	ALBEDO = lin(two_tone(COLOR.rgb, normalize(world_n))) * t;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		// Свет ровный, наклон грани не важен; лицо читается и в тени.
		DIFFUSE_LIGHT += mix(0.35, 1.0, cast_shadow(NORMAL, LIGHT, ATTENUATION)) * LIGHT_COLOR / PI;
	} else {
		DIFFUSE_LIGHT += glow_bands(dot(NORMAL, LIGHT), ATTENUATION) * LIGHT_COLOR / PI;
	}
}
