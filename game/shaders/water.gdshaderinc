// Мягкая вода: светлая бирюза у берега плавно густеет в синеву, волны пухлые - гребень светлее, ложбина гуще,
// у кромки белый валик пены. Глубина и расстояние до берега лежат в вершинах (UV, метры): буфер глубины телефону читать
// дорого. Свет на волне считается в вершинах, в точке - две выборки шума, у самого берега три.
// Вода одна, а материалов несколько: каждый кусок моря берёт только нужное ему (см. Water).
//   NEAR - у ног: волна поднимает сетку, сквозь воду видно дно;
//   MIDDLE - поодаль: гладь ровная, но рябь и пена ещё видны;
//   FAR - вдали: ни ряби, ни пены уже не разглядеть;
//   THICK - дна не видно вовсе: рисуется плотной, раньше дна, и то, что под ней, видеочип не красит;
//   HULLS - рядом судно, в чьём корпусе моря нет; WAKE - рядом судно на плаву: пена вдоль борта, бурун и след; GALE - даль в шторм: валы одной краской; CUT - даль ещё грузится, и часть её уже закрыта ближней водой.
#include "toon.gdshaderinc"
#include "swell.gdshaderinc"
#ifdef HULLS
#define WAKE
#include "dry.gdshaderinc"
#endif

uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;
uniform vec4 hole = vec4(0.0); // где вода уже нарисована подробнее
uniform vec4 brim = vec4(-1e6, -1e6, 1e6, 1e6); // докуда вода поодаль: к этому краю волна сходит на нет, дальше сетка для неё груба
#ifdef WAKE
uniform int wakes = 0;
uniform vec4 wake_at[4]; // xy - середина судна на плане, zw - куда смотрит нос
uniform vec4 wake_dim[4]; // от середины до носа и до кормы по ватерлинии, наибольшая полуширина, ход м/с
uniform vec4 wake_ribs[8]; // полуширина по ватерлинии: восемь мест от кормы к носу, по два вектора на судно
#endif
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
#ifndef FAR
varying float swell; // свет на склоне волны: больше единицы - гребень к солнцу
#endif
#ifdef NEAR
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

/// Склон к солнцу светлее, от солнца гуще; гребень чуть просвечивает. В шторм валы лепятся резче.
float slope(vec3 k) {
	return (0.16 * k.y - dot(k.xz, sun_dir.xz) * 1.25) * min(sea.x * 5.0, 1.0) * (1.0 + 2.2 * clamp(sea.x - 0.35, 0.0, 0.8));
}

void vertex() {
	t = sea.y;
	way = UV;
#ifdef NEAR
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec4 gone = vec4(w.x - hole.x, hole.z - w.x, w.z - hole.y, hole.w - w.z);
	rim = 1.0 - clamp(min(min(gone.x, gone.y), min(gone.z, gone.w)) / 14.0, 0.0, 1.0);
	vec3 k = wave(w.xz, t);
	if (rim > 0.999) {
		// Дальше сетка вчетверо крупнее: на самом стыке берём ту же прямую, что и она, иначе между ними щель.
		vec2 along = min(gone.x, gone.y) < 0.01 ? vec2(0.0, 1.0) : vec2(1.0, 0.0);
		float at = dot(w.xz, along) * 0.25;
		vec2 from = w.xz - along * fract(at) * 4.0;
		k.y = mix(wave(from, t).y, wave(from + along * 4.0, t).y, fract(at));
	}
	float up = k.y * sea.x * clamp(UV.x * 0.55, 0.03, 1.0) * COLOR.g;
	VERTEX.y += up;
	w.y += up;
	swell = 1.0 + slope(k) * clamp(UV.x * 0.4, 0.0, 1.0) * COLOR.g;
#else
	// UV2 - середина клетки. Клетка, которую уже нарисовали подробнее, схлопывается в точку.
	vec2 mid = UV2 + MODEL_MATRIX[3].xz;
	if (mid.x > hole.x && mid.y > hole.y && mid.x < hole.z && mid.y < hole.w) VERTEX = vec3(UV2.x, 0.0, UV2.y);
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
#ifdef MIDDLE
	float edge = clamp(min(min(w.x - brim.x, brim.z - w.x), min(w.z - brim.y, brim.w - w.z)) / 48.0, 0.0, 1.0);
	vec3 k = wave(w.xz, t);
	float up = k.y * sea.x * edge * clamp(UV.x * 0.55, 0.03, 1.0);
	VERTEX.y += up;
	w.y += up;
	swell = 1.0 + slope(k) * clamp(UV.x * 0.4, 0.0, 1.0);
#endif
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

#ifdef WAKE
/// Вода у судов на плаву: x - пена (полоса вдоль борта, бурун, усы и след за кормой), y - темнота под бортом. n - рваный край.
vec2 wash(vec2 p, float n) {
	vec2 got = vec2(0.0);
	for (int i = 0; i < wakes; i++) {
		vec2 d = p - wake_at[i].xy;
		vec2 fw = wake_at[i].zw;
		vec4 z = wake_dim[i];
		float a = dot(d, fw);
		float q = abs(d.y * fw.x - d.x * fw.y);
		float v = z.w;
		float past = z.x - a; // сколько метров от носа назад
		float spread = z.z + 3.0 + max(past, 0.0) * 0.34;
		if (past < -4.0 || q > max(spread, z.z * 2.6 + 2.0) || a < -z.y - 6.0 - v * 11.0) continue;
		float u = clamp((a + z.y) / (z.x + z.y), 0.0, 1.0) * 7.0;
		int j = min(int(u), 6);
		float r0 = wake_ribs[i * 2 + j / 4][j % 4];
		float r1 = wake_ribs[i * 2 + (j + 1) / 4][(j + 1) % 4];
		float gap = max(q - mix(r0, r1, u - float(j)), max(-past, -a - z.y)); // метров до борта
		float rag = (n - 0.5) * 0.9;
		float run = clamp(v * 0.28, 0.0, 1.0);
		// Полоса вдоль борта: и у стоящего судна вода у обшивки бурлит. На ходу шире, у носа - бурун.
		float nose = exp(-max(past, 0.0) / (1.2 + z.z * (0.5 + run)));
		float band = 0.22 + 0.014 * z.x + run * (0.48 + 0.006 * z.x + nose * (0.6 + z.z * 0.45));
		// У стоящего полоса узкая, рваная и бледная; под самим корпусом пены нет.
		float ring = (1.0 - st(0.55, 0.85, gap / band + rag * (1.6 - 0.6 * run))) * st(-0.40, -0.05, gap);
		// Усы расходятся от носа и тают.
		float arm = q - z.z * 0.55 - past * 0.27;
		float legs = run * (1.0 - st(0.45, 0.95, abs(arm) / (0.45 + past * 0.055) + rag)) * exp(-past / (4.0 + (z.x + z.y) * (0.5 + run))) * step(0.0, past);
		// За кормой - взбитая дорожка.
		float aft = -a - z.y;
		float tail = aft > 0.0 ? run * (1.0 - st(0.55, 0.95, q / (z.z * 0.70 + aft * 0.10) + rag * 1.3)) * exp(-aft / (3.0 + v * 4.0)) : 0.0;
		got.x = max(got.x, max(ring * (0.42 + 0.58 * run), max(legs * 0.85, tail)));
		got.y = max(got.y, 1.0 - st(0.0, 0.8 + z.z * 0.9, gap));
	}
	return got;
}
#endif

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
#ifdef WAKE
		mediump float lather = 0.0;
#endif
#ifndef FAR
		mediump float gale = clamp((sea.x - 0.40) * 1.4, 0.0, 1.0); // сколько в море шторма
#endif
#ifdef GALE
		mediump float gale = clamp((sea.x - 0.40) * 1.4, 0.0, 1.0);
		// Вдали сетка плоская, и вал рисуем одной краской - но только в шторм: в тихую погоду его там не разглядеть.
		float swell = 1.0;
		if (dist < 520.0) swell += slope(wave(w.xz, t)) * gale * (1.0 - st(180.0, 520.0, dist)) * clamp(depth * 0.4, 0.0, 1.0);
#endif
#if defined(FAR) && !defined(GALE)
		mediump float top = (slow.g - 0.5) * 0.7;
#else
		mediump float top = (swell - 1.0) * 3.6 + (slow.g - 0.5) * 0.7;
#endif
		mediump float open = clamp((shore - 0.9) * 0.35, 0.0, 1.0);
		c = mix(c, pale * vec3(0.86, 1.0, 1.0), 0.38 * st(0.05, 0.75, top) * open * (1.0 - far * 0.6));
		c *= 1.0 - 0.15 * st(0.0, -0.8, top) * open;
#ifndef FAR
		mediump float reach = 60.0 + 90.0 * gale;
#ifdef WAKE
		if (dist < 150.0 && open > 0.0) {
#else
		if (dist < reach && open > 0.0) {
#endif
			// Редкие короткие мазки пены на гребнях, вытянутые вдоль вала. Сдвиг - чтобы мазки не шли строем. В шторм гребни белые.
			mediump vec2 n = textureLod(noise_map, flow.zw + (slow.rg - 0.5) * 1.3, max(log2(dist * 0.13), 0.0)).rg;
			mediump float close = reach - dist;
			c *= 1.0 + (n.g - 0.5) * 0.17 * open * clamp(close * 0.03, 0.0, 1.0); // мелкая рябь
			mediump float cap = st(0.945 - 0.20 * gale, 0.985 - 0.14 * gale, n.r) * st(0.40 - 0.10 * gale, 0.58, slow.b) * st(-0.15 + 0.35 * gale, 0.45 + 0.35 * gale, top) * open * clamp(close * 0.04, 0.0, 1.0);
#ifdef WAKE
			vec2 sud = wakes > 0 ? wash(w.xz, n.r) : vec2(0.0);
			c *= 1.0 - 0.34 * sud.y; // под бортом вода темнее: в ней стоит он сам
			cap = max(cap, sud.x * 1.3);
			lather = sud.x;
#endif
			c = mix(c, vec3(0.95, 0.98, 0.98) * day, cap * 0.72);
			al = max(al, cap * 0.8);
		}
#endif
#if !defined(FAR) || defined(GALE)
		c *= swell;
#endif
		c = lin(c);
		// Днём вода берёт краску общего света: на закате теплеет, в пасмурный день сереет. Ночь уже учтена в самих красках.
		c *= warm.rgb;
		c = mix(c, vec3(0.66, 0.3234, 0.3036) * dot(c, vec3(0.45, 0.90, 0.45)), deep.w); // закат: та же волна, но сиреневая с медью
#ifdef WAKE
		c = mix(c, froth.rgb, lather * 0.55); // пена у борта и на закате белее волны
#endif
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
