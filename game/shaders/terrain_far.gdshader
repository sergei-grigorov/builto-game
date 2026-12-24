shader_type spatial;
// Дальние плитки земли: тот же вид, но без мелочей - кромок, теней и огней.
render_mode unshaded, fog_disabled, cull_back;
#include "toon.gdshaderinc"

uniform sampler2DArray ground : repeat_enable, filter_linear_mipmap; // слои - tools/art/ground.py
uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;
uniform vec4 hole = vec4(0.0); // где уже есть подробная земля (x0, z0, x1, z1)

varying vec3 place;
varying vec3 paint; // оттенок: травы или породы
varying vec4 kind; // трава, камень, туман, уровень картинки
varying vec2 wide; // большие пятна и снег
varying vec4 slope; // xyz - нормаль, w - расстояние

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (place.x > hole.x && place.z > hole.y && place.x < hole.z && place.z < hole.w) {
		// У самого края дальняя плитка только проседает - щели между плитками не видно.
		float inside = min(min(place.x - hole.x, hole.z - place.x), min(place.z - hole.y, hole.w - place.z));
		VERTEX.y -= inside < 5.0 ? 1.2 : 60.0;
	}
	vec3 snow = vec3(1.42, 1.38, 1.75);
	paint = UV.x > 0.5 ? mix(CUSTOM0.rgb * 2.0, snow, season_b.x) : COLOR.rgb * 2.0;
	vec3 look = CAMERA_POSITION_WORLD - place;
	float dist = length(look);
	kind = vec4(UV.x, UV.y, fog_at(dist), log2(dot_size(dist, abs(dot(look, NORMAL)) / dist, PROJECTION_MATRIX[1][1], VIEWPORT_SIZE.y) * 96.0));
	slope = vec4(NORMAL, dist);
	wide = vec2(textureLod(noise_map, place.xz * 0.013, 0.0).r - 0.5, UV2.x);
}

void fragment() {
	float rag = texture(noise_map, place.xz * 0.011 + place.y * 0.02).g - 0.5;
	// Снег у травы: рваный край вместо зубцов по сетке, и без жёлтой каймы.
	bool melt = kind.x + wide.y > 1.06;
	float layer = kind.x + wide.x * 0.2 + (melt ? rag * 1.5 : 0.0) > 0.5 ? 0.0 : kind.y + (kind.y + wide.y > 1.06 ? rag * 1.5 : 0.0) > 0.5 ? 4.0 : 5.0;
	vec3 c = textureLod(ground, vec3(place.xz * 0.094, layer), kind.w).rgb * paint * (1.0 + wide.x * 0.45);
	if (layer > 0.5 && (melt || kind.y + wide.y > 1.06) && layer != 4.0) c = textureLod(ground, vec3(place.xz * 0.094, 11.0), kind.w).rgb * vec3(0.97, 0.98, 1.0);
	// Там, где трава сходится со снегом или песком, оттенки складываются: ярче самой травы не бывает.
	if (layer < 0.5) c *= min(1.0, mix(0.56, 1.0, season_b.x) / max(dot(c, vec3(0.3, 0.6, 0.1)), 0.01));
	if (season_b.x > 0.01 && layer < 0.5) c = mix(c, textureLod(ground, vec3(place.xz * 0.094, 11.0), kind.w).rgb, season_b.x * 0.85);
	if (season_a.w > 0.01 && layer < 0.5) c = mix(c, vec3(1.10, 0.88, 0.42) * dot(c, vec3(0.38, 0.55, 0.17)), season_a.w * 0.70);
	// Холмы и горы двумя мазками, как на картинке: склон к солнцу и склон от него, граница неровная, кистью.
	vec3 n = normalize(slope.xyz);
	float far = clamp((slope.w - 60.0) * 0.008, 0.0, 1.0);
	float lit = dot(n, sun_dir.xyz) + rag * 0.34 - 0.52;
	float edge = max(fwidth(lit) * 1.2, 0.012);
	c *= mix(vec3(1.0), mix(vec3(0.66, 0.70, 0.84), vec3(1.05, 1.04, 0.98), clamp(lit / edge + 0.5, 0.0, 1.0)), far);
	// Крутизна - скала, на вершинах снег: тоже пятнами с ясным краем.
	float steep = clamp((0.78 - n.y + rag * 0.22) * 14.0, 0.0, 1.0) * far;
	c = mix(c, vec3(0.60, 0.56, 0.60) * (lit > 0.0 ? 1.08 : 0.74), steep * step(layer, 4.5));
	c = mix(c, vec3(0.92, 0.96, 1.0) * (lit > 0.0 ? 1.0 : 0.80), clamp((place.y - 62.0 + rag * 38.0) * 0.6, 0.0, 1.0) * far);
	// Контур по гребню: там, где склон уходит из виду.
	float brow = abs(dot(n, normalize(CAMERA_POSITION_WORLD - place)));
	c *= 1.0 - 0.42 * far * clamp((0.055 - brow) * 40.0, 0.0, 1.0);
	ALBEDO = mix(lin(c) * (amb_light.rgb + sun_light.rgb), fog_tint.rgb, kind.z * 0.90);
}
