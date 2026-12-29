shader_type spatial;
// Скала, стены пещер и шахт: пухлые валуны с темнотой в щелях. Руда, снег и край травы на камне - в terrain.gdshader.
render_mode unshaded, fog_disabled, cull_back;
#include "ground.gdshaderinc"

varying vec3 place;
varying mediump vec3 face;
varying vec4 shade; // место на карте теней, см. shade_of; w - уровень рисунка
varying mediump vec4 bright; // готовый цвет скалы лицом к солнцу, вместе с туманом; w - насколько видны валуны
varying mediump vec4 dusk; // он же без солнца; w - насколько он темнее там, где закрыт от неба
varying vec3 look; // к глазам
varying mediump vec4 icy; // готовый цвет снега лицом к солнцу; w - туман
varying mediump vec3 frore; // он же без солнца

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = NORMAL;
	look = CAMERA_POSITION_WORLD - place;
	float dist = length(look);
	float fog = fog_at(dist);
	float level = level_at(look, dist, NORMAL, PROJECTION_MATRIX[1][1], VIEWPORT_SIZE.y);
	shade = vec4(shade_of(place), level);
	vec3 fold = fine > 0.5 ? mix(vec3(1.0), NOOK, max(CUSTOM1.x, 0.0)) : vec3(1.0);
	VERTEX += NORMAL * bump(UV, NORMAL, CUSTOM0.a, COLOR.a, CUSTOM1.xy, dist);
	vec3 low = fill_at(NORMAL, 1.0);
	if (amb_light.w > 0.5) low += fires_on(place, NORMAL, 1.0) * 1.1;
	low = max(low, amb_light.rgb * 0.03);
	vec3 p = lin(CRAG * COLOR.rgb * 2.0 * fold);
	vec3 mist = fog_tint.rgb;
	vec3 done = film(p * low);
	bright = vec4(mix(film(p * (low + day_key.rgb)), mist, fog), clamp(1.55 - level * 0.22, 0.0, 1.15) * mix(0.85, 1.0, st(0.0, 0.12, COLOR.a)));
	dusk = vec4(mix(done, mist, fog), (film(p * low * 1.2).g / max(done.g, 0.0001) - 1.0) * 4.0 * (1.0 - fog));
	icy = vec4(0.0, 0.0, 0.0, fog);
	frore = vec3(0.0);
	if (season_b.x > 0.01) {
		p = lin(vec3(0.93, 0.96, 1.0) * fold);
		icy.rgb = mix(film(p * (low + day_key.rgb)), mist, fog);
		frore = mix(film(p * low), mist, fog);
	}
}

void fragment() {
	vec2 uv = face.y > 0.62 ? place.xz : abs(face.x) > abs(face.z) ? vec2(place.z, -place.y) : vec2(place.x, -place.y);
	mediump vec3 n = normalize(face + vec3(0.0, 0.002, 0.0)); // на изломе нормали соседей гасят друг друга
	mediump float up = n.y;
	mediump float ao = 1.0;
	if (bright.w > 0.01) {
		// Три проекции сходятся плавно, иначе на поворотах стены видны швы.
		mediump vec3 w = n * n;
		w *= w * abs(n);
		w /= w.x + w.y + w.z;
		float l = max(shade.w - 1.2, 0.0);
		mediump vec3 add = vec3(0.0);
		mediump float open = 0.0;
		if (w.y > 0.02) {
			mediump vec3 k = textureLod(lumps, place.xz / STONE, l).rgb;
			add.xz += (k.xy * 2.0 - 1.0) * w.y;
			open += k.z * w.y;
		}
		if (w.x > 0.02) {
			mediump vec3 k = textureLod(lumps, vec2(place.z, -place.y) / STONE, l).rgb;
			add.zy += (k.xy * 2.0 - 1.0) * vec2(w.x, -w.x);
			open += k.z * w.x;
		}
		if (w.z > 0.02) {
			mediump vec3 k = textureLod(lumps, vec2(place.x, -place.y) / STONE + 0.37, l).rgb;
			add.xy += (k.xy * 2.0 - 1.0) * vec2(w.z, -w.z);
			open += k.z * w.z;
		}
		n = normalize(n * 0.75 + add * bright.w);
		ao = max(mix(1.0, open, bright.w), 0.0);
	}
	// Солнце по форме камня - доля между двумя готовыми цветами. Кривая света выпуклая, поэтому середина чуть ближе к светлому.
	mediump float d = clamp(dot(n, sun_dir.xyz) * 0.76923 + 0.23077, 0.0, 1.0);
	mediump float s = day_key.g > 0.0005 ? d * d * (3.0 - 2.0 * d) * (0.14 + 0.86 * open_on(shade.xyz, shade.w)) * mix(0.4, 1.0, ao) : 0.0;
	s *= 1.45 - 0.45 * s;
	// В щелях темно, но не чёрно; изнанка камня темнее макушки.
	mediump float deep = max(1.0 + (ao - 1.0) * dusk.w * (1.15 - 0.55 * s) + (n.y - up) * 0.22, 0.12);
	mediump vec3 c = over(mix(dusk.rgb, bright.rgb, s) * deep, textureLod(ground, vec3(uv * TILE, 4.0), max(shade.w, SOFT)).rgb, CRAG);
	if (season_b.x > 0.01) c = mix(c, mix(frore, icy.rgb, s) * deep, snow_lies(season_b.x, (textureLod(noise_map, place.xz * 0.055, 3.0).g - 0.5) * 0.7 + min(n.y * 2.0 - 1.45, 0.0) * 3.0, 0.06));
	if (s > 0.05 && bright.w > 0.19) {
		// Блик пластилина, см. gleam_at: от отражённого взгляда, без половинного угла.
		mediump vec3 v = normalize(look);
		mediump float h = max(2.0 * dot(n, sun_dir.xyz) * dot(n, v) - dot(v, sun_dir.xyz), 0.0);
		c += day_key.rgb * (h * h * h * s * 0.10 * clamp(bright.w * 1.6 - 0.3, 0.0, 1.0) * (1.0 - icy.w));
	}
	ALBEDO = c;
}
