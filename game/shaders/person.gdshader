shader_type spatial;
// Человек и руки игрока: 6 рубаха, 7 штаны или юбка, 8 кожа, 9 волосы.
render_mode unshaded, fog_disabled, cull_back;
#include "toon.gdshaderinc"

instance uniform vec4 shirt : source_color = vec4(0.50, 0.54, 0.27, 1.0);
instance uniform vec4 pants : source_color = vec4(0.38, 0.29, 0.22, 1.0);
instance uniform vec4 skin : source_color = vec4(1.0);
instance uniform vec4 hair : source_color = vec4(0.42, 0.25, 0.13, 1.0);

varying flat vec3 dye;
varying vec4 lit;
varying vec2 tone; // к солнцу или от него, высота в мире

void vertex() {
	float kind = floor(UV.x + 0.5);
	dye = kind == 6.0 ? shirt.rgb : kind == 7.0 ? pants.rgb : kind == 8.0 ? skin.rgb : kind == 9.0 ? hair.rgb : vec3(1.0);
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
