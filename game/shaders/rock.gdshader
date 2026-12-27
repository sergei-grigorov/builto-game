shader_type spatial;
// Скала, стены пещер и шахт: пухлые валуны с темнотой в щелях. Руда, снег и край травы на камне - в terrain.gdshader.
render_mode unshaded, fog_disabled, cull_back;
#include "ground.gdshaderinc"

varying vec3 place;
varying vec3 face;
varying vec3 dye; // оттенок породы
varying vec4 shade; // xy - место на картинке теней, z - туман, w - уровень картинки
varying vec3 glow; // свет огней
varying vec2 kind; // x - насколько валуны видны, y - складка у стены

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = NORMAL;
	vec3 look = CAMERA_POSITION_WORLD - place;
	float dist = length(look);
	dye = COLOR.rgb * 2.0;
	shade = vec4(dot(place, shade_x.xyz) + shade_x.w, dot(place, shade_y.xyz) + shade_y.w, fog_at(dist), level_at(look, dist, NORMAL, PROJECTION_MATRIX[1][1], VIEWPORT_SIZE.y));
	kind = vec2(clamp(1.55 - shade.w * 0.22, 0.0, 1.15) * mix(0.85, 1.0, st(0.0, 0.12, COLOR.a)), fine > 0.5 ? CUSTOM1.x : 0.0);
	glow = amb_light.w > 0.5 ? fires_on(place, NORMAL, 1.0) : vec3(0.0);
	VERTEX += NORMAL * bump(UV, NORMAL, CUSTOM0.a, COLOR.a, CUSTOM1.xy, dist);
}

void fragment() {
	vec2 uv = face.y > 0.62 ? place.xz : abs(face.x) > abs(face.z) ? vec2(place.z, -place.y) : vec2(place.x, -place.y);
	vec3 c = textureLod(ground, vec3(uv * TILE, 4.0), max(shade.w, 5.2)).rgb * dye;
	vec3 n = normalize(face);
	float ao = 1.0;
	if (kind.x > 0.01) {
		// Три проекции сходятся плавно, иначе на поворотах стены видны швы.
		vec3 w = n * n;
		w *= w * abs(n);
		w /= w.x + w.y + w.z;
		float l = max(shade.w - 1.2, 0.0);
		vec3 add = vec3(0.0);
		float open = 0.0;
		if (w.y > 0.02) {
			vec3 k = textureLod(lumps, place.xz / STONE, l).rgb;
			add.xz += (k.xy * 2.0 - 1.0) * w.y;
			open += k.z * w.y;
		}
		if (w.x > 0.02) {
			vec3 k = textureLod(lumps, vec2(place.z, -place.y) / STONE, l).rgb;
			add.zy += (k.xy * 2.0 - 1.0) * vec2(w.x, -w.x);
			open += k.z * w.x;
		}
		if (w.z > 0.02) {
			vec3 k = textureLod(lumps, vec2(place.x, -place.y) / STONE + 0.37, l).rgb;
			add.xy += (k.xy * 2.0 - 1.0) * vec2(w.z, -w.z);
			open += k.z * w.z;
		}
		n = normalize(n * 0.75 + add * kind.x);
		ao = mix(1.0, open, kind.x);
	}
	if (kind.y > 0.0) c *= mix(vec3(1.0), vec3(0.42, 0.30, 0.34), kind.y);
	if (season_b.x > 0.01) c = mix(c, vec3(0.93, 0.96, 1.0), snow_lies(season_b.x, (textureLod(noise_map, place.xz * 0.055, 3.0).g - 0.5) * 0.7 + min(n.y * 2.0 - 1.45, 0.0) * 3.0, 0.06));
	float sun = sun_on(shade.xy, place.y);
	vec3 light = fill_at(n, ao) + beam_at(n) * (mix(0.4, 1.0, ao) * sun) + glow * (0.35 + 0.75 * ao);
	float h = max(dot(n, normalize(normalize(CAMERA_POSITION_WORLD - place) + sun_dir.xyz)), 0.0);
	h *= h * h;
	h *= h;
	ALBEDO = shine_wet(c, light, sun_light.rgb * KEY * (h * h * 0.21 * sun * clamp(kind.x * 1.6 - 0.3, 0.0, 1.0)), shade.z);
}
