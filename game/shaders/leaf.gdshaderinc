// Тело шейдеров leaf и leaf_near. NEAR - дерево рядом с игроком: листва у самых глаз тает.
uniform sampler2DArray ground : repeat_enable, filter_linear_mipmap; // слои - tools/art/ground.py
#include "reach.gdshaderinc"

varying flat float kind;
varying vec3 spot; // место на стволе в метрах
varying mediump vec4 dim; // свет неба, земли и огней вместе с запечёнными углами, w - туман
varying mediump vec4 beam; // солнце по форме, w - уровень рисунка
varying mediump vec4 gleam; // блик, w - к небу: где лежит снег
varying mediump vec4 ready; // готовый цвет вместе с туманом: хватает всему, на чём нет рисунка и снега; w - хватит ли его
#ifdef NEAR
varying vec4 veil; // от глаз до точки в метрах; w - листва ли это
instance uniform float into = 0.0; // насколько глаза внутри кроны, см. Flora._veil
instance uniform float melt = 0.66; // на сколько метров вокруг глаз она тогда тает: хвоя ярусом, а шапка лиственного вся
#else
uniform vec4 near_a = vec4(1e9); // места деревьев, которые рядом с игроком рисует leaf_near: здесь их нет
uniform vec4 near_b = vec4(1e9);
#endif

void vertex() {
	kind = floor(UV.x + 0.5);
	// Сперва - видна ли вещь вообще: соседнюю ступень того же дерева, облетевшее и растущее под корпусом вершина не считает.
	float size = seen(MODEL_MATRIX[3].xz);
#ifndef NEAR
	vec4 here = MODEL_MATRIX[3].xzxz;
	vec4 by_a = abs(near_a - here);
	vec4 by_b = abs(near_b - here);
	if (min(min(by_a.x + by_a.y, by_a.z + by_a.w), min(by_b.x + by_b.y, by_b.z + by_b.w)) < 0.02) size = 0.0;
#endif
	if (size <= 0.0) {
		VERTEX = vec3(0.0);
		spot = vec3(0.0);
		dim = vec4(0.0);
		beam = vec4(0.0);
		gleam = vec4(0.0);
		ready = vec4(0.0);
#ifdef NEAR
		veil = vec4(0.0);
#endif
	} else {
	vec4 col = COLOR;
	float show = sway(VERTEX, col, UV, MODEL_MATRIX, kind, TIME);
	if (kind == 4.0) {
		// Трава вырастает плавно по мере приближения, без скачка.
		VERTEX *= 1.0 - st(wide.y * 0.70, wide.y, distance(MODEL_MATRIX[3].xz, wide.xz));
		col.rgb = mix(col.rgb, vec3(0.80, 0.62, 0.24) * (0.4 + dot(col.rgb, vec3(0.35))), season_a.w * 0.6);
	}
	COLOR = col;
	VERTEX *= step(0.001, show) * size;
	spot = kind > 9.5 && kind < 14.5 ? VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz)) : vec3(0.0); // рисунок есть только у коры
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 look = CAMERA_POSITION_WORLD - world;
	float away = length(look);
	// Травинки тонкие: свет на них такой же, как на земле под ними.
	bool blade = kind == 15.0;
	vec3 form = kind == 4.0 || blade ? normalize(n + vec3(0.0, kind == 4.0 ? 1.6 : 0.7, 0.0)) : n;
	float ao = COLOR.a;
#ifdef NEAR
	// Сучья остаются: без них от дерева торчал бы пень. Тает только то, что у самого лица, ствол не тает никогда.
	bool limb = melt > 1.0 && kind > 9.5 && kind < 13.5 && dot(VERTEX.xz, VERTEX.xz) > 0.09;
	veil = vec4(look, kind > 0.5 && kind < 3.5 || kind == 21.0 || limb ? 1.0 : 0.0);
	// Зашёл под ветки - глаза привыкают: изнанка лапника зелёная, а ствол бурый, а не чёрные.
	float in_shade = st(3.2, 1.6, away);
	ao = max(ao, (veil.w > 0.5 ? 0.85 : 0.55) * in_shade);
	form = normalize(form + vec3(0.0, 0.8 * veil.w * in_shade, 0.0));
#endif
	dim = vec4(fill_at(form, ao), fog_at(away));
	beam = vec4(beam_at(form), log2(away * 0.85 + 0.01));
	if (blade) beam.rgb += beam_at(-n) * 0.55; // лист просвечивает
	gleam = vec4(kind == 4.0 ? vec3(0.0) : gleam_at(n, look / away, COLOR.a, 1.0), n.y);
	if (fract(UV.x + 0.5) > 0.65) gleam.rgb *= 0.22;
	// Листва и хвоя матовее, и блик на них своего цвета: пятно светло-зелёное, а не белое.
	if (kind > 0.5 && kind < 3.5 || blade) gleam.rgb *= 0.45 * (0.35 + COLOR.rgb);
	if (amb_light.w > 0.5) dim.rgb += fires_on(world, n, ao);
	ready = vec4(shine_wet(COLOR.rgb, dim.rgb + beam.rgb, gleam.rgb, dim.w), season_b.x < 0.01 && !(kind > 9.5 && kind < 14.5) ? 1.0 : 0.0);
	}
}

void fragment() {
#ifdef BONY
	ALBEDO = ready.rgb; // замер: сколько стоят одни вершины, см. Bench
#else
#ifdef NEAR
	// Рвать крону дырой не нужно: снаружи листва сплошная, а изнутри её граней не видно. Убираем только то, что режет передний край кадра.
	// Другое дело, когда глаза уже внутри ели: ярус, проходящий у лица, закрыл бы пол-экрана, поэтому он тает.
	if (veil.w > 0.5 && length(veil.xyz) < 0.10 + (kind > 9.5 && kind < 13.5 ? min(melt, 0.60) : melt) * into + (0.02 + (0.05 + 0.15 * melt) * into) * fract(52.9829 * fract(dot(FRAGCOORD.xy, vec2(0.0671106, 0.0058372))))) discard;
#endif
	// Рисунок коры вдали не виден, и считать его незачем.
	if (ready.w > 0.5 || beam.w >= 5.67 && season_b.x < 0.01) {
		ALBEDO = ready.rgb;
	} else {
		mediump vec3 c = COLOR.rgb;
		// Кора, береста, рубцы пальмы.
		if (kind > 9.5 && kind < 14.5 && beam.w < 5.67) c *= textureLod(ground, vec3(turn_of(spot.xz), spot.y * (kind == 14.0 ? 0.42 : 0.62), kind == 14.0 ? 8.0 : kind - 4.0), beam.w).rgb * 2.0;
		mediump float white = season_b.x;
		if (white > 0.01) {
			// Снежная шапка не бледнеет, а съёживается к макушке; по нижнему краю - голубая тень.
			mediump float up = gleam.w - 0.30 - (1.0 - white) * 0.62;
			c = mix(c, mix(vec3(0.79, 0.86, 1.0), vec3(0.96, 0.98, 1.0), clamp((up - 0.13) * 14.0, 0.0, 1.0)), clamp(up * 14.0, 0.0, 1.0));
		}
		ALBEDO = shine_wet(c, dim.rgb + beam.rgb, gleam.rgb, dim.w);
	}
#endif
}
