shader_type spatial;
// Сплошная трава рядом с игроком: её на экране больше всего, поэтому здесь только то, что нужно траве.
// Всё, где земля меняется, - кромки, камень, песок, ямы - рисует terrain.gdshader.
render_mode unshaded, fog_disabled, cull_back;
#include "toon.gdshaderinc"

uniform sampler2DArray ground : repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;
uniform sampler2D shade_map : repeat_disable, filter_linear;
global uniform vec4 shade_x;
global uniform vec4 shade_y;

const float TILE = 0.34; // как в terrain.gdshader

varying vec3 place;
varying vec3 dye; // оттенок травы вместе с большими пятнами
varying vec4 shade; // xy - место на картинке теней, z - туман, w - уровень картинки
varying vec3 flat_k; // снег: крутизна, большие пятна, к солнцу или от него

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 look = CAMERA_POSITION_WORLD - place;
	float dist = length(look);
	dye = CUSTOM0.rgb * 2.0 * (1.0 + (textureLod(noise_map, place.xz * 0.013, 0.0).r - 0.5) * 0.45);
	float step_m = dot_size(dist, abs(dot(look, NORMAL)) / dist, PROJECTION_MATRIX[1][1], VIEWPORT_SIZE.y);
	shade = vec4(dot(place, shade_x.xyz) + shade_x.w, dot(place, shade_y.xyz) + shade_y.w, fog_at(dist), log2(step_m * (TILE * 1024.0)));
	flat_k = vec3(min(NORMAL.y * 2.0 - 1.45, 0.0) * 3.0, textureLod(noise_map, place.xz * 0.013, 0.0).r - 0.5, dot(NORMAL, sun_dir.xyz) * 3.0 + 0.1);
}

void fragment() {
	vec3 c = textureLod(ground, vec3(place.xz * TILE, 0.0), shade.w).rgb * dye;
	if (season_a.w > 0.01) c = mix(c, vec3(1.10, 0.88, 0.42) * dot(c, vec3(0.38, 0.55, 0.17)), season_a.w * 0.70);
	if (season_b.x > 0.01) {
		vec2 nz = texture(noise_map, place.xz * 0.11 + place.y * 0.07).rg - 0.5;
		float lies = snow_lies(season_b.x, nz.y * 0.7 + flat_k.y * 0.6 + flat_k.x, max(fwidth(nz.y) * 1.4, 0.03));
		if (lies > 0.0) c = mix(c, snow_look(ground, place.xz * TILE, shade.w, flat_k.y, flat_k.z), lies);
	}
	vec3 light = amb_light.rgb + sun_light.rgb * sun_at(shade_map, shade.xy, place.y, 0.1);
	if (amb_light.w > 0.5) light += fires(place);
	ALBEDO = mix(lin(c) * light, fog_tint.rgb, shade.z);
}
