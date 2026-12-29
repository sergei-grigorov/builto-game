// Тело красок построек. С MELT одна ступень подробности тает в другую; без WIDE - дерево, камень и железо: кладки, черепицы и штукатурки нет.
#include "toon.gdshaderinc"
#include "lit.gdshaderinc"

uniform sampler2D shade_map : repeat_disable, filter_linear;
global uniform vec4 shade_x;
global uniform vec4 shade_y;
#ifdef WIDE
uniform sampler2D lumps : repeat_enable, filter_linear_mipmap; // пухлые бугры: x, y - наклон, z - насколько точка открыта
#endif
#ifdef MELT
instance uniform vec2 melt = vec2(1.0, 0.0); // x - сколько прошло, y - 1 у того, кто уходит
#endif

varying mediump vec4 day; // готовый цвет на солнце, вместе с туманом; w - сила рисунка
varying mediump vec4 frost; // готовый цвет снега здесь, w - к небу
varying vec4 spot; // место рисунка у боков и у верха, см. drawn_at
varying vec3 tone; // уровень рисунка, наклон к небу за вычетом порога, слой листа
#ifdef WIDE
varying mediump vec4 dusk; // готовый цвет в тени; w - 1: тень считает точка, 0: солнце уже в цвете
varying vec3 cast; // место на карте теней и высота, см. tall_at
varying mediump vec2 lean; // солнце вдоль стены и вверх по ней: для вмятин штукатурки
#endif

void vertex() {
	float kind = sort_of(UV.x);
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(world, 1.0));
	vec3 look = CAMERA_POSITION_WORLD - world;
	float away = length(look);
	look /= away;
	float haze = fog_at(away);
	// Рисунок. Мелкий вдали не виден: к шестидесяти метрам он сходит на нет, а в тумане бледнеет вместе с краской.
	bool cut = (kind == 17.0 || kind == 20.0) && abs(NORMAL.x) > 0.8;
	int page = page_of(kind, cut);
	vec4 how = book[page * 3];
	float ink = how.y * clamp(6.0 - away * 0.1, 0.0, 1.0) * (1.0 - haze);
	spot = vec4(0.0);
	tone = vec3(0.0);
	vec3 size = vec3(1.0);
	if (ink != 0.0) {
		size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
		vec3 s = cut ? VERTEX : VERTEX * size;
#ifdef WIDE
		if (kind > 27.5) {
			// Кладка и черепица идут через соседние детали не обрываясь: рисунок привязан к месту, а не к детали. У доски и бревна он свой.
			vec3 along = MODEL_MATRIX[3].xyz * mat3(MODEL_MATRIX) / size;
			float tilt = MODEL_MATRIX[0].y;
			if (kind == 29.0 && abs(MODEL_MATRIX[2].y) * size.x > abs(tilt) * size.z) {
				s = s.zyx;
				along = along.zyx;
				tilt = MODEL_MATRIX[2].y;
			}
			s = kind > 30.5 ? (VERTEX + 0.9) * 1.3333 : s + fract(along * 0.20833) * 4.8; // булыжник издали: лист ложится ровно на лоскут, 1,8 м
			if (kind == 29.0 && tilt > 0.0) s.x = -s.x;
			if (kind == 28.25) s *= FINER;
		} else
#endif
		if (!cut) s += fract(dot(MODEL_MATRIX[3].xyz, vec3(0.37, 0.71, 0.53))) * (kind >= 17.0 ? vec3(3.1, 0.0, 0.0) : vec3(3.1, 1.7, 2.3));
		spot = drawn_at(page, s);
		tone = vec3(log2(away * 0.85 + 0.01) + how.w, abs(NORMAL.y) - how.z, how.x);
	}
	// Свет.
	vec3 low = fill_at(n, COLOR.a);
	if (amb_light.w > 0.5) low += fires_on(world, n, COLOR.a);
	vec3 beam = beam_at(n);
	vec3 wet = vec3(0.0);
	bool close = distance(world.xz, wide.xz) < 40.0; // дальше ни теней, ни блика не разглядеть
	vec3 where = vec3(dot(vec4(world, 1.0), shade_x), dot(vec4(world, 1.0), shade_y), world.y);
	float open = 1.0;
	if (kind == 30.0) low *= vec3(1.42, 1.34, 1.26); // в тени побелка не сереет: на неё ложится тёплый отсвет улицы
	// Плоские дальние стены и кровли (дробь у вида) не белеют всей плоскостью: у пухлых блестит только край.
	else if (close) wet = gleam_at(n, look, COLOR.a, kind == 16.0 || kind == 26.0 || kind == 27.0 ? 4.0 : 1.0) * (fract(UV.x + 0.5) > 0.65 ? 0.22 : 1.0);
	vec3 paint = lin(COLOR.rgb);
#ifdef WIDE
	float cover = 0.0;
	cast = vec3(where.xy, tall_at(world.y, 0.8));
	lean = vec2(0.0);
	if (kind == 28.0 || kind == 28.25 || kind == 30.0) {
		// Стена вдоль солнца на карте теней тоньше точки, и тень на ней рвалась бы зубцами: такая стена просто в тени,
		// а чуть повёрнутая к солнцу берёт тень с мягким краем.
		open = mix(DIM, 1.0, st(0.7, 2.6, dot(n, sun_dir.xyz) * 6.0 + 0.4));
		cover = close && open > DIM + 0.01 ? 1.0 : 0.0;
		if (kind == 30.0) lean = vec2(dot(abs(NORMAL.x) > abs(NORMAL.z) ? MODEL_MATRIX[2].xyz / size.z : MODEL_MATRIX[0].xyz / size.x, sun_dir.xyz), -dot(MODEL_MATRIX[1].xyz, sun_dir.xyz) / size.y) * open;
	} else
#endif
	if (close) open = sun_at(shade_map, where.xy, world.y, 0.7);
	vec3 mist = fog_tint.rgb;
	day = vec4(mix(film(paint * (low + beam * open) + wet * open), mist, haze), ink);
#ifdef WIDE
	dusk = vec4(cover > 0.5 ? mix(film(paint * (low + beam * DIM) + wet * DIM), mist, haze) : vec3(0.0), cover);
#endif
	frost = vec4(0.0);
	if (season_b.x >= 0.01) frost = vec4(mix(film(WHITE * (low + beam * open) + wet * open), mist, haze), n.y);
}

void fragment() {
#ifdef MELT
	// Прежний и новый вид делят точки между собой: в каждой виден ровно один, без дыр и без ряби.
	if ((fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715)))) < melt.x) == (melt.y > 0.5)) discard;
#endif
	mediump vec3 c = day.rgb;
#ifndef BONY
#ifdef WIDE
	mediump float s = 1.0;
	if (dusk.w > 0.01) {
		s = clear_two(shade_map, cast);
		c = mix(dusk.rgb, c, s);
	}
#endif
	if (abs(day.w) > 0.01) {
		c = drawn(c, spot, tone, day.w);
#ifdef WIDE
		if (abs(tone.z - 17.0) < 0.5) c *= daubed(lumps, tone.y > 0.0 ? spot.zw : spot.xy, tone.x, lean * s);
#endif
	}
	if (season_b.x > 0.01) c = capped(c, frost);
#endif
	ALBEDO = c;
}
