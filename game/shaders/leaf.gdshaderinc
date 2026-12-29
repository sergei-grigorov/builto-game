// Тело шейдеров leaf и leaf_near. NEAR - дерево рядом с игроком: листва у самых глаз тает. Свет готов в вершинах, см. lit.
#include "lit.gdshaderinc"
#include "reach.gdshaderinc"

varying mediump vec4 day; // готовый цвет вместе с туманом; w - сила рисунка: он есть только у коры
varying mediump vec4 frost; // готовый цвет снега здесь, w - к небу
varying vec4 spot; // место на стволе: поперёк него и вдоль, w - уровень рисунка
varying float layer; // слой листа
#ifdef NEAR
varying vec4 veil; // от глаз до точки в метрах; w - 0: не тает, 1 - листва, 2 - сук
instance uniform float into = 0.0; // насколько глаза внутри кроны, см. Flora._veil
instance uniform float melt = 0.66; // на сколько метров вокруг глаз она тогда тает: хвоя ярусом, а шапка лиственного вся
#else
uniform vec4 near_a = vec4(1e9); // места деревьев, которые рядом с игроком рисует leaf_near: здесь их нет
uniform vec4 near_b = vec4(1e9);
#endif

void vertex() {
	float kind = floor(UV.x + 0.5);
	// Сперва - видна ли вещь вообще: соседнюю ступень того же дерева, облетевшее и растущее под корпусом вершина не считает.
	float size = seen(MODEL_MATRIX[3].xz);
#ifndef NEAR
	if (near_a.x < 1e8) {
		vec4 here = MODEL_MATRIX[3].xzxz;
		vec4 by_a = abs(near_a - here);
		vec4 by_b = abs(near_b - here);
		if (min(min(by_a.x + by_a.y, by_a.z + by_a.w), min(by_b.x + by_b.y, by_b.z + by_b.w)) < 0.02) size = 0.0;
	}
#endif
	if (size <= 0.0) {
		POSITION = vec4(0.0, 0.0, -2.0, 1.0);
		day = vec4(0.0);
		frost = vec4(0.0);
		spot = vec4(0.0);
		layer = 0.0;
#ifdef NEAR
		veil = vec4(0.0);
#endif
	} else {
	vec4 col = COLOR;
	size *= step(0.001, sway(VERTEX, col, UV, MODEL_MATRIX, kind, TIME));
	if (kind == 4.0) {
		// Трава вырастает плавно по мере приближения, без скачка.
		size *= 1.0 - st(wide.y * 0.70, wide.y, distance(MODEL_MATRIX[3].xz, wide.xz));
		col.rgb = mix(col.rgb, vec3(0.80, 0.62, 0.24) * (0.4 + dot(col.rgb, vec3(0.35))), season_a.w * 0.6);
	}
	VERTEX *= size;
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(world, 1.0));
	vec3 look = CAMERA_POSITION_WORLD - world;
	float away = length(look);
	float haze = fog_at(away);
	// Рисунок есть только у коры: кора, береста, рубцы пальмы. К шестидесяти метрам он сходит на нет сам.
	bool bark = kind > 9.5 && kind < 14.5;
	float ink = bark ? clamp(6.0 - away * 0.1, 0.0, 1.0) * (1.0 - haze) : 0.0;
	spot = vec4(0.0);
	layer = kind == 14.0 ? 8.0 : kind - 4.0;
	if (ink > 0.0) spot = vec4(VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz) * (kind == 14.0 ? 0.42 : 0.62), length(MODEL_MATRIX[2].xyz)), log2(away * 0.85 + 0.01));
	// Травинки тонкие: свет на них такой же, как на земле под ними.
	bool blade = kind == 15.0;
	vec3 form = kind == 4.0 || blade ? normalize(n + vec3(0.0, kind == 4.0 ? 1.6 : 0.7, 0.0)) : n;
	float ao = COLOR.a;
#ifdef NEAR
	// Сучья остаются: без них от дерева торчал бы пень. Тает только то, что у самого лица, ствол не тает никогда.
	bool limb = melt > 1.0 && bark && kind < 13.5 && dot(VERTEX.xz, VERTEX.xz) > 0.09;
	veil = vec4(look, limb ? 2.0 : kind > 0.5 && kind < 3.5 || kind == 21.0 ? 1.0 : 0.0);
	// Зашёл под ветки - глаза привыкают: изнанка лапника зелёная, а ствол бурый, а не чёрные.
	float in_shade = st(3.2, 1.6, away);
	ao = max(ao, (veil.w > 0.5 ? 0.85 : 0.55) * in_shade);
	form = normalize(form + vec3(0.0, 0.8 * min(veil.w, 1.0) * in_shade, 0.0));
#endif
	vec3 low = fill_at(form, ao);
	if (amb_light.w > 0.5) low += fires_on(world, n, ao);
	vec3 beam = beam_at(form);
	if (blade) beam += beam_at(-n) * 0.55; // лист просвечивает
	vec3 wet = vec3(0.0);
	if (away < 90.0 && kind != 4.0) {
		wet = gleam_at(n, look / away, COLOR.a, 1.0) * (fract(UV.x + 0.5) > 0.65 ? 0.22 : 1.0);
		// Листва и хвоя матовее, и блик на них своего цвета: пятно светло-зелёное, а не белое.
		if (kind > 0.5 && kind < 3.5 || blade) wet *= 0.45 * (0.35 + col.rgb);
	}
	vec3 mist = fog_tint.rgb;
	day = vec4(mix(film(lin(col.rgb) * (low + beam) + wet), mist, haze), ink);
	frost = vec4(0.0);
	if (season_b.x >= 0.01) frost = vec4(mix(film(WHITE * (low + beam) + wet), mist, haze), n.y);
	}
}

void fragment() {
#ifndef BONY
#ifdef NEAR
	// Рвать крону дырой не нужно: снаружи листва сплошная, а изнутри её граней не видно. Убираем только то, что режет передний край кадра.
	// Другое дело, когда глаза уже внутри ели: ярус, проходящий у лица, закрыл бы пол-экрана, поэтому он тает.
	if (veil.w > 0.5 && length(veil.xyz) < 0.10 + (veil.w > 1.5 ? min(melt, 0.60) : melt) * into + (0.02 + (0.05 + 0.15 * melt) * into) * fract(52.9829 * fract(dot(FRAGCOORD.xy, vec2(0.0671106, 0.0058372))))) discard;
#endif
	mediump vec3 c = day.rgb;
	if (day.w > 0.01) c = drawn(c, spot.xzyy, vec3(spot.w, -1.0, -layer), day.w);
	if (season_b.x > 0.01) c = capped(c, frost);
	ALBEDO = c;
#else
	ALBEDO = day.rgb; // замер: сколько стоят одни вершины, см. Bench
#endif
}
