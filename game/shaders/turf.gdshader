shader_type spatial;
// Сплошная трава рядом с игроком: её на экране больше всего, поэтому здесь только то, что нужно траве.
// Всё, где земля меняется, - кромки, камень, песок, ямы - рисует terrain.gdshader.
render_mode unshaded, fog_disabled, cull_back;
#include "toon.gdshaderinc"

uniform sampler2DArray ground : repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;
uniform sampler2D lumps : repeat_enable, filter_linear_mipmap;
uniform sampler2D shade_map : repeat_disable, filter_linear;
global uniform vec4 shade_x;
global uniform vec4 shade_y;

const float TILE = 0.34; // как в terrain.gdshader

varying vec3 place;
varying vec3 dye; // оттенок травы вместе с большими пятнами
varying vec3 dim;
varying vec3 beam;
varying vec4 shade; // xy - место на картинке теней, z - туман, w - уровень картинки
varying vec3 wet; // блик на валике дёрна у ямы
varying vec3 up_n;
varying float cold; // вечный снег
varying vec3 flat_k; // снег: крутизна, большие пятна, к солнцу или от него

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 look = CAMERA_POSITION_WORLD - place;
	float dist = length(look);
	dye = CUSTOM0.rgb * vec3(1.84, 2.16, 1.90) * (1.0 + (textureLod(noise_map, place.xz * 0.013, 0.0).r - 0.5) * vec3(0.62, 0.45, 0.10) + (textureLod(noise_map, place.xz * 0.055 + place.y * 0.035, 3.0).g - 0.5) * vec3(0.36, 0.26, 0.05));
	float open = COLOR.a > 0.9 ? COLOR.r : 1.0;
	up_n = NORMAL;
	cold = max(season_b.x, -UV2.y);
	dim = fill_at(NORMAL, open);
	beam = beam_at(NORMAL) * mix(0.5, 1.0, open);
	wet = COLOR.a > 0.9 ? gleam_at(NORMAL, look / dist, open, 0.35) * COLOR.b : vec3(0.0);
	float step_m = dot_size(dist, abs(dot(look, NORMAL)) / dist, PROJECTION_MATRIX[1][1], VIEWPORT_SIZE.y);
	shade = vec4(dot(place, shade_x.xyz) + shade_x.w, dot(place, shade_y.xyz) + shade_y.w, fog_at(dist), log2(step_m * (TILE * 1024.0)));
	flat_k = vec3(min(NORMAL.y * 2.0 - 1.45, 0.0) * 3.0 * (1.0 - clamp(-UV2.y * 12.0, 0.0, 1.0)), textureLod(noise_map, place.xz * 0.013, 0.0).r - 0.5, dot(NORMAL, sun_dir.xyz) * 3.0 + 0.1);
}

void fragment() {
	vec3 c = textureLod(ground, vec3(place.xz * TILE, 0.0), max(shade.w, 5.2)).rgb * dye;
	if (season_a.w > 0.01) c = mix(c, vec3(1.10, 0.88, 0.42) * dot(c, vec3(0.38, 0.55, 0.17)), season_a.w * 0.70);
	if (cold > 0.01) {
		vec2 nz = texture(noise_map, place.xz * 0.11 + place.y * 0.07).rg - 0.5;
		float lies = snow_lies(cold, nz.y * 0.7 + flat_k.y * 0.6 + flat_k.x, max(fwidth(nz.y) * 1.4, 0.03));
		if (lies > 0.0) c = mix(c, snow_look(ground, place.xz * TILE, shade.w, flat_k.y, flat_k.z), lies);
	}
	float sun = (shade.w < 3.4 ? sun_soft(shade_map, shade.xy, place.y, 0.1) : sun_at(shade_map, shade.xy, place.y, 0.1));
	vec3 light = dim + beam * sun;
	vec4 clay = dented(lumps, place.xz, normalize(up_n), shade.w - 8.45, mix(0.55, 0.75, min(cold, 1.0)));
	if (clay.w < 1.0) {
		// Вмятины считаем поверх света вершины: у валика над ямой он свой.
		vec3 was = fill_at(up_n, 1.0) + beam_at(up_n) * sun;
		light *= (fill_at(clay.xyz, clay.w) + beam_at(clay.xyz) * sun) / max(was, vec3(0.02));
	}
	if (amb_light.w > 0.5) light += fires_on(place, up_n, 1.0);
	ALBEDO = shine_wet(c, light, wet * sun, shade.z);
}
