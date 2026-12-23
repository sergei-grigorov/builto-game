shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, cull_disabled;
#include "toon.gdshaderinc"
// Валик дёрна на краю ямы: светлый верх, чёткий перегиб, гладкая тёмно-зелёная боковина и тень на
// земле под ней. Поперёк ленты UV.y идёт от травы вниз.

const vec3 GRASS_DIM = vec3(0.50, 0.66, 0.42);
const vec3 SIDE = vec3(0.150, 0.420, 0.020);
const vec3 SIDE_DEEP = vec3(0.052, 0.195, 0.010);
const vec3 EDGE = vec3(0.500, 0.780, 0.070);
const vec3 UNDER = vec3(0.140, 0.052, 0.014);

uniform sampler2D grass_paint : source_color, repeat_enable, filter_linear_mipmap;

varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 near = texture(grass_paint, place.xz * vec2(0.115, 0.23)).rgb;
	vec3 wide = texture(grass_paint, place.zx * vec2(0.031, 0.019) + 0.37).rgb;
	vec3 colour = mix(near, wide, 0.45);
	float soft = max(fwidth(UV.y), 0.004);
	// Перед перегибом трава светлеет, за ним сразу боковина.
	colour = mix(colour, EDGE, 0.55 * smoothstep(0.10, 0.27, UV.y));
	vec3 side = mix(SIDE, SIDE_DEEP, smoothstep(0.42, 0.80, UV.y));
	colour = mix(colour, side, smoothstep(0.31 - soft, 0.33 + soft, UV.y));
	colour = mix(colour, UNDER, smoothstep(0.90 - soft, 0.91 + soft, UV.y));
	if (!FRONT_FACING && UV.y > 0.2) {
		colour = SIDE_DEEP;
	}
	ALBEDO = colour;
}

void light() {
	// Боковина нарисована уже в тени, поэтому от поворота к солнцу почти не зависит.
	DIFFUSE_LIGHT += toon_light(0.62, ATTENUATION, GRASS_DIM) * LIGHT_COLOR / PI;
}
