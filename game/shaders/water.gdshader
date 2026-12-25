shader_type spatial;
// Мягкая вода: светлая бирюза у берега плавно густеет в синеву, волны пухлые - гребень светлее, ложбина гуще,
// у кромки белый валик пены. Глубина и расстояние до берега лежат в вершинах (UV, метры): буфер глубины телефону читать
// дорого. Свет на волне считается в вершинах, в точке - две выборки шума, у самого берега три.
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled, depth_draw_never;
#include "toon.gdshaderinc"
#include "dry.gdshaderinc"

global uniform vec4 sea; // x - высота волн, y - время, z - сумрак 0..1, w - лёд
global uniform vec4 sky_low : source_color;
global uniform vec4 lamp;
uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;
uniform vec4 hole = vec4(0.0);
uniform float near_tile = 0.0;
uniform float under = 0.0; // 1 - глаза под водой, см. Dive
uniform vec4 cut = vec4(0.0); // где уже лежит ближняя вода: дальняя там не рисуется, даже если даль ещё грузится

varying vec3 w;
varying vec4 way; // глубина, метров до кромки, расстояние до глаз, туман
varying float gone; // больше нуля - здесь уже рисует ближняя плитка
varying float swell; // свет на склоне волны: больше единицы - гребень к солнцу
varying flat vec3 shoal; // краски воды в этот час: мель, глубже, глубина, кромка, пена
varying flat vec3 middle;
varying flat vec3 deep;
varying flat vec3 brink;
varying flat vec3 froth;
varying vec2 surf; // дыхание двух валиков пены у кромки
varying float rim; // край ближней воды: здесь она становится такой же, как дальняя

float wave(vec2 p, float t) {
	return sin(p.x * 0.18 + t * 1.1) * 0.5 + sin(p.y * 0.23 - t * 0.9 + p.x * 0.07) * 0.35 + sin((p.x + p.y) * 0.41 + t * 1.7) * 0.15;
}

/// Наклон той же волны, усиленный для глаза: сама она пологая.
vec2 lean(vec2 p, float t) {
	float b = cos(p.y * 0.23 - t * 0.9 + p.x * 0.07) * 0.35;
	float c = cos((p.x + p.y) * 0.41 + t * 1.7) * 0.0615;
	return vec2(cos(p.x * 0.18 + t * 1.1) * 0.09 + b * 0.07 + c, b * 0.23 + c);
}

void vertex() {
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	gone = 0.0;
	swell = 1.0;
	rim = 0.0;
	if (near_tile > 0.5) {
		float edge = clamp(min(min(w.x - hole.x, hole.z - w.x), min(w.z - hole.y, hole.w - w.z)) / 14.0, 0.0, 1.0);
		rim = 1.0 - edge;
		VERTEX.y += wave(w.xz, sea.y) * sea.x * edge * clamp(UV.x * 0.55, 0.03, 1.0) * COLOR.g;
		// Склон к солнцу светлее, от солнца гуще; гребень чуть просвечивает.
		swell += (0.16 * wave(w.xz, sea.y) - dot(lean(w.xz, sea.y), sun_dir.xz) * 1.25) * edge * clamp(UV.x * 0.4, 0.0, 1.0) * COLOR.g * min(sea.x * 5.0, 1.0);
	} else if (w.x > hole.x + 0.5 && w.z > hole.y + 0.5 && w.x < hole.z - 0.5 && w.z < hole.w - 0.5) {
		VERTEX.y -= 80.0;
		gone = 1.0;
	}
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	way = vec4(UV.x, UV.y, 0.0, 0.0);
	shoal = mix(vec3(0.440, 0.755, 0.765), vec3(0.14, 0.32, 0.52), sea.z);
	middle = mix(vec3(0.275, 0.590, 0.690), vec3(0.08, 0.21, 0.43), sea.z);
	deep = mix(vec3(0.185, 0.420, 0.610), vec3(0.04, 0.12, 0.34), sea.z);
	brink = lin(mix(vec3(0.660, 0.840, 0.700), vec3(0.22, 0.34, 0.44), sea.z));
	froth = lin(vec3(0.985, 0.985, 0.960)) * max(lamp.rgb, vec3(0.12));
	surf = vec2(0.07 * sin(sea.y * 0.7 + (w.x - w.z) * 0.22), 0.12 * sin(sea.y * 0.45 + w.x * 0.15));
}

void fragment() {
	for (int i = 0; i < hulls; i++) {
		if (hold(i, w)) discard;
	}
	if (w.x > cut.x && w.z > cut.y && w.x < cut.z && w.z < cut.w) discard;
	vec3 e = w - CAMERA_POSITION_WORLD;
	float dist = length(e);
	vec3 v = e / dist;
	float t = sea.y;
	float depth = way.x;
	float shore = way.y;
	bool below = under > 0.5; // не по высоте точки: волна вдали бывает выше глаз, а видим мы её сверху
	float day = 1.0 - sea.z * 0.70;
	vec4 slow = texture(noise_map, vec2(dot(w.xz, vec2(0.0040, 0.0025)) + t * 0.0012, dot(w.xz, vec2(-0.014, 0.022)) - t * 0.0030), 1.0);
	vec3 c;
	float al;
	if (below) {
		// Снизу: светлое окно над головой и бегущие блики, к краям - густая синева.
		vec2 q = w.xz * 0.16;
		float a = texture(noise_map, q + vec2(t * 0.020, t * 0.013)).g;
		float b = texture(noise_map, q * 0.83 - vec2(t * 0.016, -t * 0.018)).g;
		float up = clamp(v.y * 1.7 - 0.35, 0.0, 1.0);
		c = mix(vec3(0.10, 0.50, 0.60), vec3(0.62, 0.93, 0.88), up) * day;
		c += vec3(0.30, 0.30, 0.22) * day * clamp(1.0 - abs(a - b) * 12.0, 0.0, 1.0) * (0.35 + up);
		al = 0.94;
		c = lin(c);
	} else {
		// Глубина красит плавно: мель - бирюза, дальше гуще, вдали и на глубине - чистая синева.
		float far = clamp(dist * 0.0125 - 0.10, 0.0, 1.0);
		c = mix(shoal, middle, st(0.1, 2.6, depth));
		c = mix(c, deep, max(far * 0.85, st(1.5, 9.0, depth) * 0.72));
		c *= 1.0 + (slow.r - 0.5) * 0.30;
		// Сквозь воду видно дно, рыб и борт судна: чем глубже, тем гуще, но рядом и сверху не глухо даже на глубине.
		al = mix(0.36 + 0.58 * (1.0 - exp(-max(depth, 0.0) * 0.30)), 0.97, st(20.0, 70.0, dist));
		al = mix(al, 1.0, max(rim, step(near_tile, 0.7)) * st(0.1, 0.8, depth)); // вдали дно другое: сквозь воду его не видно
		// Широкие пухлые валы: гребень бирюзовый и светлый, ложбина гуще. Форму даёт сама волна, без выборок.
		float top = (swell - 1.0) * 3.6 + (slow.g - 0.5) * 0.7;
		float open = clamp((shore - 0.9) * 0.35, 0.0, 1.0);
		c = mix(c, shoal * vec3(0.86, 1.0, 1.0), 0.38 * st(0.05, 0.75, top) * open * (1.0 - far * 0.6));
		c *= 1.0 - 0.15 * st(0.0, -0.8, top) * open;
		if (dist < 60.0 && open > 0.0) {
			// Редкие короткие мазки пены на гребнях, вытянутые вдоль вала.
			vec2 q = vec2(dot(w.xz, vec2(0.62, 0.78)) * 0.150, dot(w.xz, vec2(-0.78, 0.62)) * 0.40) + vec2(t * 0.006, t * 0.015) + (slow.rg - 0.5) * 1.3; // сдвиг, чтобы мазки не шли строем
			vec2 n = textureLod(noise_map, q, max(log2(dist * 0.13), 0.0)).rg;
			c *= 1.0 + (n.g - 0.5) * 0.17 * open * clamp((60.0 - dist) * 0.03, 0.0, 1.0); // мелкая рябь
			float cap = st(0.945, 0.985, n.r) * st(0.40, 0.58, slow.b) * st(-0.15, 0.45, top) * open * clamp((60.0 - dist) * 0.04, 0.0, 1.0);
			c = mix(c, vec3(0.95, 0.98, 0.98) * day, cap * 0.72);
			al = max(al, cap * 0.8);
		}
		c *= swell;
		c = lin(c);
		// Днём вода берёт краску общего света: на закате теплеет, в пасмурный день сереет. Ночь уже учтена в самих красках.
		c *= mix((sun_light.rgb + amb_light.rgb) / vec3(1.03, 1.0, 0.96), vec3(1.0), sea.z);
		float gold = (1.0 - st(0.18, 0.42, sun_dir.y)) * (1.0 - sea.z);
		c = mix(c, vec3(1.0, 0.49, 0.46) * dot(c, vec3(0.45, 0.90, 0.45)) * 0.66, gold * 0.80); // закат: та же волна, но сиреневая с медью
		// Небо отражается под острым углом.
		float fr = clamp(1.0 + v.y, 0.0, 1.0);
		fr *= fr;
		fr *= fr;
		float dusk = 1.0 - st(0.28, 0.75, sun_dir.y);
		c = mix(c, sky_low.rgb * mix(vec3(0.66, 0.94, 1.12), vec3(0.96, 0.92, 0.98), dusk), fr * (0.44 + 0.26 * dusk));
		al = max(al, fr * 0.92);
		// Дорожка солнца на закате.
		if (sun_dir.y < 0.74) {
			float low = (1.0 - st(0.28, 0.75, sun_dir.y)) * sun_dir.w;
			float gl = clamp((dot(v.xz, sun_dir.xz) - 0.86 * length(sun_dir.xz)) * 9.0, 0.0, 1.0) * st(0.36, 0.72, slow.r) * low;
			c = mix(c, vec3(1.0, 0.86, 0.55), gl * 0.75);
		}
		if (near_tile > 0.1 && shore < 2.2) {
			// Берег: вода сходит на нет над песком, по кромке бежит белый валик пены, за ним второй, тающий.
			float n = textureLod(noise_map, w.xz * 0.055 + 0.3 + vec2(t * 0.002, 0.0), 2.4).r - 0.5;
			float m = shore + (surf.x + n * 0.55) * clamp((shore + 0.2) * 1.7, 0.0, 1.0);
			float dw = max(fwidth(m), 0.002);
			float strip = clamp((1.15 - m) / (dw + 0.75), 0.0, 1.0) * (1.0 - sea.w);
			float thick = 0.105 + n * 0.16;
			float foam = clamp((thick - abs(m - 0.13)) / (dw + 0.02) + 0.5, 0.0, 1.0);
			foam = max(foam, 0.62 * clamp((thick * 0.55 - abs(m - 0.62 - surf.y)) / (dw + 0.03) + 0.5, 0.0, 1.0));
			foam *= (1.0 - sea.w) * clamp((130.0 - dist) * 0.014, 0.0, 1.0) * step(-0.05, m);
			c = mix(c, brink, strip * 0.55);
			al = mix(al, mix(0.26, 0.66, st(0.0, 0.9, m)), strip);
			c = mix(c, froth, foam);
			al = max(al, foam);
		}
	}
	if (sea.w > 0.0) c = mix(c, vec3(0.580, 0.761, 0.894) * day, sea.w);
	ALBEDO = mix(c, fog_tint.rgb, fog_at(dist));
	ALPHA = mix(al, 1.0, max(sea.w, step(near_tile, 0.1))) * step(-0.022, depth) * step(gone, 0.001);
}
