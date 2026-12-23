shader_type spatial;
// Дальние плитки земли: тот же вид, но без мелочей - кромок, теней и огней.
render_mode unshaded, fog_disabled, cull_back;
#include "toon.gdshaderinc"

uniform sampler2DArray ground : repeat_enable, filter_linear_mipmap; // слои - tools/art/ground.py
uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;
uniform vec4 hole = vec4(0.0); // где уже есть подробная земля (x0, z0, x1, z1)

varying vec3 place;
varying vec3 paint; // оттенок: травы или породы
varying vec3 kind; // трава, камень, туман

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (place.x > hole.x && place.z > hole.y && place.x < hole.z && place.z < hole.w) {
		// У самого края дальняя плитка только проседает - щели между плитками не видно.
		float inside = min(min(place.x - hole.x, hole.z - place.x), min(place.z - hole.y, hole.w - place.z));
		VERTEX.y -= inside < 5.0 ? 1.2 : 60.0;
	}
	vec3 snow = vec3(1.42, 1.38, 1.75);
	paint = UV.x > 0.5 ? mix(CUSTOM0.rgb * 2.0, snow, season_b.x) : COLOR.rgb * 2.0;
	paint = UV2.x > 1.3 ? vec3(1.06, 1.18, 1.58) : paint;
	kind = vec3(UV.x, UV.y, fog_at(distance(place, CAMERA_POSITION_WORLD)));
}

void fragment() {
	float wide = texture(noise_map, place.xz * 0.013).r - 0.5;
	float layer = kind.x + wide * 0.2 > 0.5 ? 0.0 : kind.y > 0.5 ? 4.0 : 5.0;
	float lod = log2(max(length(dFdx(place.xz)), length(dFdy(place.xz))) * 96.0);
	vec3 c = textureLod(ground, vec3(place.xz * 0.094, layer), lod).rgb * paint * (1.0 + wide * 0.45);
	c = mix(c, vec3(1.10, 0.88, 0.42) * dot(c, vec3(0.38, 0.55, 0.17)), layer < 0.5 ? season_a.w * 0.70 : 0.0);
	ALBEDO = shine(c, 1.0, vec3(0.0), kind.z);
}
