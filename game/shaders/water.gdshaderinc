// Мягкая вода: светлая бирюза у берега плавно густеет в синеву, волны пухлые - гребень светлее, ложбина гуще,
// у кромки белый валик пены. Глубина и расстояние до берега лежат в вершинах (UV, метры): буфер глубины телефону читать
// дорого. Свет на волне считается в вершинах, в точке - две выборки шума, у самого берега три.
// Вода одна, а материалов несколько: каждый кусок моря берёт только нужное ему (см. Water).
//   NEAR - у ног: волна поднимает сетку, сквозь воду видно дно;
//   MIDDLE - поодаль: гладь ровная, но рябь и пена ещё видны;
//   FAR - вдали: ни ряби, ни пены уже не разглядеть;
//   THICK - дна не видно вовсе: рисуется плотной, раньше дна, и то, что под ней, видеочип не красит;
//   HULLS - рядом судно, в чьём корпусе моря нет; CUT - даль ещё грузится, и часть её уже закрыта ближней водой.
#include "toon.gdshaderinc"
#ifdef HULLS
#include "dry.gdshaderinc"
#endif

global uniform vec4 sea; // x - высота волн, y - время, z - сумрак 0..1, w - лёд
uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;
uniform vec4 hole = vec4(0.0); // где вода уже нарисована подробнее
uniform float under = 0.0; // 1 - глаза под водой, см. Dive
#ifdef CUT
uniform vec4 cut = vec4(0.0); // где уже лежит ближняя вода: дальняя там не рисуется, даже если даль ещё грузится
#endif

// Краски часа: для всех точек кадра одни, поэтому считает их Water.tint, а не видеочип в каждой точке.
uniform vec4 shoal = vec4(0.440, 0.755, 0.765, 1.0); // мель, w - сила дня
uniform vec4 middle = vec4(0.275, 0.590, 0.690, 0.0); // глубже, w - лёд
uniform vec4 deep = vec4(0.185, 0.420, 0.610, 0.0); // глубина, w - сколько заката
uniform vec4 warm = vec4(1.0, 1.0, 1.0, 0.0); // краска общего света, w - дорожка солнца
uniform vec4 above = vec4(0.5, 0.7, 0.8, 0.44); // отражение неба, w - его сила под острым углом
uniform vec4 side = vec4(0.0); // xz - откуда солнце, w - с какого угла начинается дорожка
uniform vec4 haze = vec4(0.6, 0.7, 0.8, 40.0); // туман и где он начинается
uniform vec4 span = vec4(0.002, 0.9, 0.0, 0.0); // 1/длина и плотность тумана
uniform vec4 brink = vec4(0.4, 0.7, 0.45, 0.0); // кромка
uniform vec4 froth = vec4(1.0); // пена

varying vec3 w;
varying vec2 way; // глубина, метров до кромки
varying vec4 flow; // где брать шум: широкие валы и рябь
varying flat float t;
#ifdef NEAR
varying float swell; // свет на склоне волны: больше единицы - гребень к солнцу
varying float rim; // край ближней воды: здесь она становится такой же, как дальняя
#endif
#ifndef FAR
varying vec2 surf; // дыхание двух валиков пены у кромки
#endif
#ifdef HULLS
varying vec3 berth0; // та же точка в осях каждого корпуса
varying vec3 berth1;
varying vec3 berth2;
#endif

#ifdef NEAR
/// Волна: y - высота, xz - наклон, усиленный для глаза: сама она пологая.
vec3 wave(vec2 p, float at) {
	vec3 a = vec3(p.x * 0.18 + at * 1.1, p.y * 0.23 - at * 0.9 + p.x * 0.07, (p.x + p.y) * 0.41 + at * 1.7);
	vec3 c = cos(a) * vec3(0.09, 0.35, 0.0615);
	return vec3(c.x + c.y * 0.07 + c.z, dot(sin(a), vec3(0.5, 0.35, 0.15)), c.y * 0.23 + c.z);
}
#endif

void vertex() {
	t = sea.y;
	way = UV;
#ifdef NEAR
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float edge = clamp(min(min(w.x - hole.x, hole.z - w.x), min(w.z - hole.y, hole.w - w.z)) / 14.0, 0.0, 1.0);
	rim = 1.0 - edge;
	vec3 k = wave(w.xz, t);
	float up = k.y * sea.x * edge * clamp(UV.x * 0.55, 0.03, 1.0) * COLOR.g;
	VERTEX.y += up;
	w.y += up;
	// Склон к солнцу светлее, от солнца гуще; гребень чуть просвечивает.
	swell = 1.0 + (0.16 * k.y - dot(k.xz, sun_dir.xz) * 1.25) * edge * clamp(UV.x * 0.4, 0.0, 1.0) * COLOR.g * min(sea.x * 5.0, 1.0);
#else
	// UV2 - середина клетки. Клетка, которую уже нарисовали подробнее, схлопывается в точку.
	vec2 mid = UV2 + MODEL_MATRIX[3].xz;
	if (mid.x > hole.x && mid.y > hole.y && mid.x < hole.z && mid.y < hole.w) VERTEX = vec3(UV2.x, 0.0, UV2.y);
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
#endif
	flow = vec4(dot(w.xz, vec2(0.0040, 0.0025)) + t * 0.0012, dot(w.xz, vec2(-0.014, 0.022)) - t * 0.0030,
		dot(w.xz, vec2(0.62, 0.78)) * 0.150 + t * 0.006, dot(w.xz, vec2(-0.78, 0.62)) * 0.40 + t * 0.015);
#ifndef FAR
	surf = vec2(0.07 * sin(t * 0.7 + (w.x - w.z) * 0.22), 0.12 * sin(t * 0.45 + w.x * 0.15));
#endif
#ifdef HULLS
	berth0 = (hull_inv[0] * vec4(w, 1.0)).xyz;
	berth1 = (hull_inv[1] * vec4(w, 1.0)).xyz;
	berth2 = (hull_inv[2] * vec4(w, 1.0)).xyz;
#endif
}

#ifdef BONY
// Замер: те же вершины и просвет, а в точке ничего не считается.
void fragment() {
	ALBEDO = vec3(0.05, 0.2, 0.3);
#ifndef THICK
	ALPHA = 0.9 * step(-0.022, way.x);
#endif
}
#else
void fragment() {
#ifdef HULLS
	if (hulls > 0 && hold(0, berth0) || hulls > 1 && hold(1, berth1) || hulls > 2 && hold(2, berth2)) discard;
#endif
#ifdef CUT
	if (w.x > cut.x && w.z > cut.y && w.x < cut.z && w.z < cut.w) discard;
#endif
	vec3 e = w - CAMERA_POSITION_WORLD;
	float dist = length(e);
	mediump vec3 v = e / dist;
	mediump float depth = way.x;
	mediump float shore = way.y;
	mediump float day = shoal.w;
	mediump vec3 slow = texture(noise_map, flow.xy, 1.0).rgb;
	mediump vec3 c;
	mediump float al;
	if (under > 0.5) { // не по высоте точки: волна вдали бывает выше глаз, а видим мы её сверху
		// Снизу: светлое окно над головой и бегущие блики, к краям - густая синева.
		vec2 q = w.xz * 0.16;
		mediump float a = texture(noise_map, q + vec2(t * 0.020, t * 0.013)).g;
		mediump float b = texture(noise_map, q * 0.83 - vec2(t * 0.016, -t * 0.018)).g;
		mediump float up = clamp(v.y * 1.7 - 0.35, 0.0, 1.0);
		c = mix(vec3(0.10, 0.50, 0.60), vec3(0.62, 0.93, 0.88), up) * day;
		c += vec3(0.30, 0.30, 0.22) * day * clamp(1.0 - abs(a - b) * 12.0, 0.0, 1.0) * (0.35 + up);
		al = 0.94;
		c = lin(c);
	} else {
		// Глубина красит плавно: мель - бирюза, дальше гуще, вдали и на глубине - чистая синева.
		mediump float far = clamp(dist * 0.0125 - 0.10, 0.0, 1.0);
		mediump vec3 pale = shoal.rgb;
		c = mix(pale, middle.rgb, st(0.1, 2.6, depth));
		c = mix(c, deep.rgb, max(far * 0.85, st(1.5, 9.0, depth) * 0.72));
		c *= 1.0 + (slow.r - 0.5) * 0.30;
#ifdef THICK
		al = 1.0;
#else
		// Сквозь воду видно дно, рыб и борт судна: чем глубже, тем гуще, но рядом и сверху не глухо даже на глубине.
		al = mix(0.36 + 0.58 * (1.0 - exp(-max(depth, 0.0) * 0.30)), 0.97, st(20.0, 70.0, dist));
		// Вдали дно другое: сквозь воду его не видно.
#ifdef NEAR
		al = mix(al, 1.0, rim * st(0.1, 0.8, depth));
#else
		al = mix(al, 1.0, st(0.1, 0.8, depth));
#endif
#endif
		// Широкие пухлые валы: гребень бирюзовый и светлый, ложбина гуще. Форму даёт сама волна, без выборок.
#ifdef NEAR
		mediump float top = (swell - 1.0) * 3.6 + (slow.g - 0.5) * 0.7;
#else
		mediump float top = (slow.g - 0.5) * 0.7;
#endif
		mediump float open = clamp((shore - 0.9) * 0.35, 0.0, 1.0);
		c = mix(c, pale * vec3(0.86, 1.0, 1.0), 0.38 * st(0.05, 0.75, top) * open * (1.0 - far * 0.6));
		c *= 1.0 - 0.15 * st(0.0, -0.8, top) * open;
#ifndef FAR
		if (dist < 60.0 && open > 0.0) {
			// Редкие короткие мазки пены на гребнях, вытянутые вдоль вала. Сдвиг - чтобы мазки не шли строем.
			mediump vec2 n = textureLod(noise_map, flow.zw + (slow.rg - 0.5) * 1.3, max(log2(dist * 0.13), 0.0)).rg;
			mediump float close = 60.0 - dist;
			c *= 1.0 + (n.g - 0.5) * 0.17 * open * clamp(close * 0.03, 0.0, 1.0); // мелкая рябь
			mediump float cap = st(0.945, 0.985, n.r) * st(0.40, 0.58, slow.b) * st(-0.15, 0.45, top) * open * clamp(close * 0.04, 0.0, 1.0);
			c = mix(c, vec3(0.95, 0.98, 0.98) * day, cap * 0.72);
			al = max(al, cap * 0.8);
		}
#endif
#ifdef NEAR
		c *= swell;
#endif
		c = lin(c);
		// Днём вода берёт краску общего света: на закате теплеет, в пасмурный день сереет. Ночь уже учтена в самих красках.
		c *= warm.rgb;
		c = mix(c, vec3(0.66, 0.3234, 0.3036) * dot(c, vec3(0.45, 0.90, 0.45)), deep.w); // закат: та же волна, но сиреневая с медью
		// Небо отражается под острым углом.
		mediump float fr = clamp(1.0 + v.y, 0.0, 1.0);
		fr *= fr;
		fr *= fr;
		c = mix(c, above.rgb, fr * above.w);
#ifndef THICK
		al = max(al, fr * 0.92);
#endif
		if (warm.w > 0.0) {
			// Дорожка солнца на закате.
			mediump float gl = clamp((dot(e.xz, side.xz) / dist - side.w) * 9.0, 0.0, 1.0) * st(0.36, 0.72, slow.r) * warm.w;
			c = mix(c, vec3(1.0, 0.86, 0.55), gl * 0.75);
		}
#ifndef THICK
		if (shore < 2.2) {
			// Берег: вода сходит на нет над песком, по кромке бежит белый валик пены, за ним второй, тающий.
			float n = textureLod(noise_map, w.xz * 0.055 + 0.3 + vec2(t * 0.002, 0.0), 2.4).r - 0.5;
#ifdef FAR
			float m = way.y + n * 0.55 * clamp((way.y + 0.2) * 1.7, 0.0, 1.0);
#else
			float m = way.y + (surf.x + n * 0.55) * clamp((way.y + 0.2) * 1.7, 0.0, 1.0);
#endif
			float dw = max(fwidth(m), 0.002);
			float strip = clamp((1.15 - m) / (dw + 0.75), 0.0, 1.0) * (1.0 - middle.w);
			c = mix(c, brink.rgb, strip * 0.55);
			al = mix(al, mix(0.26, 0.66, st(0.0, 0.9, m)), strip);
#ifndef FAR
			float thick = 0.105 + n * 0.16;
			float foam = clamp((thick - abs(m - 0.13)) / (dw + 0.02) + 0.5, 0.0, 1.0);
			foam = max(foam, 0.62 * clamp((thick * 0.55 - abs(m - 0.62 - surf.y)) / (dw + 0.03) + 0.5, 0.0, 1.0));
			foam *= (1.0 - middle.w) * clamp((130.0 - dist) * 0.014, 0.0, 1.0) * step(-0.05, m);
			c = mix(c, froth.rgb, foam);
			al = max(al, foam);
#endif
		}
#endif
	}
	mediump float ice = middle.w;
	if (ice > 0.0) c = mix(c, vec3(0.580, 0.761, 0.894) * day, ice);
	mediump vec3 mist = haze.rgb;
	ALBEDO = mix(c, mist, clamp((dist - haze.w) * span.x, 0.0, 1.0) * span.y);
#ifndef THICK
	ALPHA = mix(al, 1.0, ice) * step(-0.022, way.x);
#endif
}
#endif
