shader_type spatial;
// Скала, стены пещер и шахт: пухлые валуны с темнотой в щелях. Руда, снег и край травы на камне - в terrain.gdshader.
render_mode unshaded, fog_disabled, cull_back;
#include "ground.gdshaderinc"

varying vec3 place;
varying mediump vec3 face;
varying mediump vec3 dye; // оттенок породы
varying vec4 shade; // xy - место на картинке теней, z - туман, w - уровень картинки
varying mediump vec3 glow; // свет огней
varying mediump vec3 bright; // готовый цвет ровной скалы на солнце, вместе с туманом: им красится даль, где валунов уже не видно
varying mediump vec3 dusk; // он же в тени
varying mediump vec2 kind; // x - насколько валуны видны, y - складка у стены

varying mediump vec3 spare; // готовый простой цвет, см. firmly

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = NORMAL;
	vec3 look = CAMERA_POSITION_WORLD - place;
	float dist = length(look);
	dye = COLOR.rgb * 2.0;
	shade = vec4(dot(place, shade_x.xyz) + shade_x.w, dot(place, shade_y.xyz) + shade_y.w, fog_at(dist), level_at(look, dist, NORMAL, PROJECTION_MATRIX[1][1], VIEWPORT_SIZE.y));
	kind = vec2(clamp(1.55 - shade.w * 0.22, 0.0, 1.15) * mix(0.85, 1.0, st(0.0, 0.12, COLOR.a)), fine > 0.5 ? CUSTOM1.x : 0.0);
	glow = amb_light.w > 0.5 ? fires_on(place, NORMAL, 1.0) : vec3(0.0);
	vec3 calm = max(fill_at(NORMAL, 1.0) + glow * 1.1, amb_light.rgb * 0.03);
	vec3 warm = beam_at(NORMAL);
	vec3 flat_ = CRAG * dye * mix(vec3(1.0), NOOK, max(kind.y, 0.0));
	bright = shine(flat_, calm + warm, shade.z);
	dusk = shine(flat_, calm + warm * 0.14, shade.z);
	VERTEX += NORMAL * bump(UV, NORMAL, CUSTOM0.a, COLOR.a, CUSTOM1.xy, dist);
	spare = plainly(vec3(0.66, 0.63, 0.60) * COLOR.rgb * 2.0, NORMAL, shade.z);
}

void fragment() {
	vec2 uv = face.y > 0.62 ? place.xz : abs(face.x) > abs(face.z) ? vec2(place.z, -place.y) : vec2(place.x, -place.y);
	mediump vec3 c = textureLod(ground, vec3(uv * TILE, 4.0), max(shade.w, SOFT)).rgb;
	mediump float winter = season_b.x;
	if (kind.x <= 0.01 && winter <= 0.01) {
		ALBEDO = firmly(over(mix(dusk, bright, open_far(shade.xy, place.y)), c, CRAG), spare);
	} else {
	c *= dye;
	mediump vec3 n = normalize(face + vec3(0.0, 0.002, 0.0)); // на изломе нормали соседей гасят друг друга
	mediump float ao = 1.0;
	if (kind.x > 0.01) {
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
		n = normalize(n * 0.75 + add * kind.x);
		ao = max(mix(1.0, open, kind.x), 0.0);
	}
	c = tucked(c, kind.y);
	mediump float white = season_b.x;
	if (white > 0.01) c = mix(c, vec3(0.93, 0.96, 1.0), snow_lies(white, (textureLod(noise_map, place.xz * 0.055, 3.0).g - 0.5) * 0.7 + min(n.y * 2.0 - 1.45, 0.0) * 3.0, 0.06));
	mediump float sun = shade.w > SMOOTH ? sun_far(shade.xy, place.y) : sun_on(shade.xy, place.y);
	mediump vec3 light = fill_at(n, ao) + beam_at(n) * (mix(0.4, 1.0, ao) * sun) + glow * (0.35 + 0.75 * ao);
	light = max(light, amb_light.rgb * 0.03); // в щелях темно, но не чёрно, и ни минуса, ни испорченного числа кривой не достанется
	mediump float wet = 0.21 * sun * clamp(kind.x * 1.6 - 0.3, 0.0, 1.0);
	mediump vec3 key = vec3(0.0);
	if (wet > 0.0) {
		mediump vec3 way = sun_dir.xyz;
		mediump vec3 look = normalize(CAMERA_POSITION_WORLD - place);
		mediump float h = max(dot(n, normalize(look + way)), 0.0);
		h *= h * h;
		h *= h;
		key = sun_light.rgb;
		key *= KEY * (h * h * wet);
	}
	ALBEDO = firmly(shine_wet(c, light, key, shade.z), spare);
	}
}
