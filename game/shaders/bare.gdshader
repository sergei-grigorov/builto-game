shader_type spatial;
// Голая земля и песок вдали от травы: дороги, пустыня, пляж, дно. На экране их бывает во весь кадр, поэтому здесь только нужное.
render_mode unshaded, fog_disabled, cull_back;
#include "ground.gdshaderinc"

varying vec3 place;
varying vec3 face;
varying vec3 dye; // оттенок породы вместе с пятнами
varying vec4 shade; // xy - место на картинке теней, z - туман, w - уровень картинки
varying vec2 kind; // x - песок или земля, y - складка у стены
varying vec3 glow; // свет огней: считается в вершинах, в точке он вдвое замедлял бы весь кадр и днём

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = NORMAL;
	vec3 look = CAMERA_POSITION_WORLD - place;
	float dist = length(look);
	float spots = textureLod(noise_map, place.xz * 0.055 + place.y * 0.035, 3.0).g - 0.5;
	kind = vec2(UV2.x + spots * 0.18 + 0.6 * step(0.05, UV2.x), fine > 0.5 ? CUSTOM1.x : 0.0);
	dye = COLOR.rgb * 2.0 * mix(LOAM * (1.0 + spots * 0.4), vec3(1.0), clamp((kind.x - 0.5) * 8.0 + 0.5, 0.0, 1.0));
	shade = vec4(dot(place, shade_x.xyz) + shade_x.w, dot(place, shade_y.xyz) + shade_y.w, fog_at(dist), level_at(look, dist, NORMAL, PROJECTION_MATRIX[1][1], VIEWPORT_SIZE.y));
	glow = amb_light.w > 0.5 ? fires_on(place, NORMAL, 1.0) : vec3(0.0);
	VERTEX += NORMAL * bump(UV, NORMAL, CUSTOM0.a, COLOR.a, CUSTOM1.xy, dist);
}

void fragment() {
	bool sand = kind.x > 0.5;
	vec3 c = textureLod(ground, vec3(place.xz * TILE, sand ? 5.0 : 1.0), max(shade.w, 5.2)).rgb * dye;
	if (place.y < -0.15) c += veins(place, TIME);
	if (kind.y > 0.0) c *= mix(vec3(1.0), vec3(0.42, 0.30, 0.34), kind.y);
	vec4 clay = dented(lumps, place.xz * 1.15 + 3.7, normalize(face), shade.w - 8.45, sand ? 0.60 : 0.85);
	vec3 light = fill_at(clay.xyz, clay.w) + beam_at(clay.xyz) * (mix(0.75, 1.0, clay.w) * sun_on(shade.xy, place.y));
	if (season_b.x > 0.01) c = mix(c, vec3(0.93, 0.96, 1.0), snow_lies(season_b.x, (textureLod(noise_map, place.xz * 0.055, 3.0).g - 0.5) * 0.7, 0.06));
	light += glow * (0.35 + 0.75 * clay.w);
	ALBEDO = shine(c, light, shade.z);
}
