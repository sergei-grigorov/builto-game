// Всё, что сделано из моделей: цвет в вершинах, вид материала в UV.x, качание на ветру в UV.y.
// 0 обычное, 1 листва, 2 хвоя, 3 вечнозелёное, 4 трава и посевы, 5 огонь, 6-9 одежда, кожа, волосы,
// 10 кора, 11 береста, 13 камень, 14 ствол пальмы, 15 лист пальмы, 16 железо (тона уже в вершинах),
// 12, 18 и 19 дерево волокнами вдоль x, y и z, 17 и 20 бревно и берёзовое бревно вдоль x, 21 плод,
// 22 холст и верёвка, 23 глина, 24 кожа, тесто и плоды, 25 мелкое дерево вдоль y, 26 и 27 вода в ведре и в колодце,
// 28 каменная кладка, 29 черепица (x - вниз по скату), 30 штукатурка, 31 булыжник издали, 32 срез пня поперёк y,
// 33 мешковина: крупные нити крест-накрест. 28,1 и 28,4 - кирпич одной плоскостью, см. sort_of в toon.
// Тело красок solid (одна вещь) и multi (MANY - множество: деревья, кусты, детали). Свет готов в вершинах, см. lit.
#include "toon.gdshaderinc"
#include "sway.gdshaderinc"
#include "swell.gdshaderinc"
#include "lit.gdshaderinc"

uniform sampler2D lumps : repeat_enable, filter_linear_mipmap; // пухлые бугры: x, y - наклон, z - насколько точка открыта
uniform float tide = 0.0; // 1 - судно: обшивка у воды мокрая
#ifdef MANY
#include "reach.gdshaderinc"
uniform float roofed = 0.0; // 1 - постройка: под крышей и за стеной темнее
uniform sampler2D shade_map : repeat_disable, filter_linear;
global uniform vec4 shade_x;
global uniform vec4 shade_y;
#else
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform float lift = 0.0; // мелочь на земле: тень считаем от точки повыше, иначе она слишком низкая, чтобы её бросить
uniform float plain = 0.0; // 1 - только цвет tint, без рисунка
uniform float gloss = 1.0; // во сколько раз ярче блик: у зверей, как у людей, он лепной
#endif

varying mediump vec4 day; // готовый цвет на солнце, вместе с туманом; w - сила рисунка. На карту теней - высота и сила тени
varying mediump vec4 frost; // готовый цвет снега здесь, w - к небу
varying vec4 spot; // место рисунка у боков и у верха, см. drawn_at
varying vec3 tone; // уровень рисунка, наклон к небу за вычетом порога, слой листа; больше сорока - огонь и вода
varying mediump vec2 lean; // солнце вдоль стены и вверх по ней: для вмятин штукатурки
#ifdef MANY
varying mediump vec4 dusk; // готовый цвет в тени; w - 1: тень считает точка, 0: солнце уже в цвете
varying vec3 cast; // место на карте теней и высота, см. tall_at
#else
varying float tall; // высота в мире: только для карты теней
#endif

/// Вода в ведре и колодце: два кольца расходятся от середины, в стороне белый блик мазком.
vec3 pool(vec3 c_in, vec2 q, float t) {
	mediump vec3 c = c_in;
	float r = length(q);
	float ring = max(1.0 - abs(r - fract(t * 0.16)) * 22.0, 1.0 - abs(r - fract(t * 0.16 + 0.5)) * 22.0) * (1.0 - r);
	c = mix(c, vec3(0.62, 0.89, 0.93), 0.75 * clamp(ring * 2.0, 0.0, 1.0));
	vec2 g = q - vec2(-0.28, 0.36 + 0.02 * sin(t));
	float shine = max(1.0 - length(g * vec2(3.4, 13.0)), 1.0 - length((g + vec2(-0.16, 0.16)) * vec2(6.0, 18.0)));
	return mix(c, vec3(0.93, 0.98, 0.98), clamp(shine * 9.0, 0.0, 1.0));
}

/// Язык пламени: чем прямее смотрим, тем ближе к жару.
vec3 flame(float facing_in) {
	mediump float facing = facing_in;
	mediump vec3 c = mix(vec3(1.0, 0.52, 0.12), vec3(1.0, 0.78, 0.24), st(0.10, 0.72, facing));
	return mix(c, vec3(1.0, 0.94, 0.64), st(0.62, 1.0, facing) * 0.9);
}

/// Мокрая полоса вдоль ватерлинии: темнее и чуть зеленее, выше волны сходит на нет.
vec3 soaked(vec3 at) {
	if (abs(at.y) > 4.0) return vec3(1.0);
	float h = at.y - wave(at.xz, sea.y).y * sea.x;
	return mix(vec3(0.46, 0.50, 0.48), vec3(1.0), st(0.20, 0.85 + sea.x * 0.35, h));
}

void vertex() {
	float kind = sort_of(UV.x);
	float grown = 1.0;
#ifdef MANY
	grown = seen(MODEL_MATRIX[3].xz);
#endif
	if (grown <= 0.0) {
		// Эту вещь рисует соседняя ступень: считать её вершины незачем.
		POSITION = vec4(0.0, 0.0, -2.0, 1.0);
		day = vec4(0.0);
		frost = vec4(0.0);
		spot = vec4(0.0);
		tone = vec3(0.0);
		lean = vec2(0.0);
#ifdef MANY
		dusk = vec4(0.0);
		cast = vec3(0.0);
#else
		tall = 0.0;
#endif
	} else {
	vec4 col = COLOR;
	vec3 base = MODEL_MATRIX[3].xyz;
	if (kind < 5.5 && kind > 0.5 || kind == 15.0 || kind == 21.0) {
		grown *= step(0.001, sway(VERTEX, col, UV, MODEL_MATRIX, kind, TIME));
#ifdef MANY
		if (kind == 4.0) {
			// Трава вырастает плавно по мере приближения, без скачка.
			grown *= 1.0 - st(wide.y * 0.70, wide.y, distance(base.xz, wide.xz));
			col.rgb = mix(col.rgb, vec3(0.80, 0.62, 0.24) * (0.4 + dot(col.rgb, vec3(0.35))), season_a.w * 0.6);
		}
#endif
	}
	VERTEX *= grown;
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(world, 1.0));
	if (for_shade(CAMERA_VISIBLE_LAYERS)) {
		day = vec4(0.0, 0.0, 0.0, shade_share(CAMERA_VISIBLE_LAYERS, world.xz));
		frost = vec4(0.0);
		spot = vec4(0.0);
		tone = vec3(0.0);
		lean = vec2(0.0);
#ifdef MANY
		dusk = vec4(0.0);
		cast = vec3(0.0, 0.0, world.y);
#else
		tall = world.y + lift;
#endif
	} else {
	vec3 turned = NORMAL;
	// Полотно тянут под рей неравномерно: нормаль делим на квадрат растяжения.
	if (kind == 15.0) turned /= vec3(dot(MODEL_MATRIX[0], MODEL_MATRIX[0]), dot(MODEL_MATRIX[1], MODEL_MATRIX[1]), max(dot(MODEL_MATRIX[2], MODEL_MATRIX[2]), 1e-5));
	vec3 n = normalize((MODEL_MATRIX * vec4(turned, 0.0)).xyz);
	vec3 look = CAMERA_POSITION_WORLD - world;
	float away = length(look);
	look /= away;
	float haze = fog_at(away);
	// Рисунок. Мелкий вдали не виден: к шестидесяти метрам он сходит на нет, а в тумане бледнеет вместе с краской.
	bool cut = (kind == 17.0 || kind == 20.0) && abs(NORMAL.x) > 0.8;
	int page = page_of(kind, cut);
	vec4 how = book[page * 3];
	float ink = how.y * clamp(6.0 - away * 0.1, 0.0, 1.0) * (1.0 - haze);
	vec4 where = vec4(0.0);
	tone = vec3(0.0);
	lean = vec2(0.0);
#ifndef MANY
	if (plain > 0.5) {
		ink = 0.0;
		col.rgb = vec3(1.0);
	}
#endif
	if (kind == 5.0 || kind == 26.0 || kind == 27.0) {
		where = kind == 5.0 ? vec4(dot(n, look), 0.0, 0.0, 0.0) : vec4(VERTEX.xz * vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[2].xyz)) * (kind == 27.0 ? 1.25 : 9.0), 0.0, 0.0);
		tone.z = 45.0 + kind;
	} else if (ink != 0.0) {
		vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
		vec3 s = cut ? VERTEX : VERTEX * size;
#ifdef MANY
		if (kind > 27.5 && kind < 31.5) {
			// Кладка и черепица идут через соседние детали не обрываясь: рисунок привязан к месту, а не к детали.
			vec3 along = base * mat3(MODEL_MATRIX) / size;
			float tilt = MODEL_MATRIX[0].y;
			if (kind == 29.0 && abs(MODEL_MATRIX[2].y) * size.x > abs(tilt) * size.z) {
				s = s.zyx;
				along = along.zyx;
				tilt = MODEL_MATRIX[2].y;
			}
			s = kind > 30.5 ? (VERTEX + 0.9) * 1.3333 : s + fract(along * 0.20833) * 4.8;
			if (kind == 29.0 && tilt > 0.0) s.x = -s.x;
			if (kind == 28.25) s *= FINER;
		} else if (roofed > 0.5 && !cut && kind > 11.5) s += fract(dot(base, vec3(0.37, 0.71, 0.53))) * (kind >= 17.0 ? vec3(3.1, 0.0, 0.0) : vec3(3.1, 1.7, 2.3)); // у каждой доски свой кусок
#endif
		where = drawn_at(page, s);
		tone = vec3(log2(away * 0.85 + 0.01) + how.w, abs(NORMAL.y) - how.z, how.x);
	}
	spot = where;
	// Свет. Травинки тонкие: на них он такой же, как на земле под ними.
	vec3 form = n;
	if (kind == 4.0 || kind == 15.0) form = normalize(n + vec3(0.0, kind == 4.0 ? 1.6 : UV.x < 15.1 ? 0.7 : 0.3, 0.0));
	vec3 low = fill_at(form, COLOR.a);
	if (amb_light.w > 0.5) low += fires_on(world, n, COLOR.a);
	vec3 beam = beam_at(form);
	if (kind == 15.0) beam += beam_at(-n) * (UV.x > 15.1 ? 0.88 : 0.55); // парусина светится насквозь
	vec3 wet = vec3(0.0);
	if (kind == 30.0) low *= vec3(1.42, 1.34, 1.26); // в тени побелка не сереет: на неё ложится тёплый отсвет улицы
	else if (kind != 4.0) {
		// Плоские дальние стены и кровли (дробь у вида) не белеют всей плоскостью: у пухлых блестит только край.
		wet = gleam_at(n, look, COLOR.a, kind == 16.0 || kind == 26.0 || kind == 27.0 ? 4.0 : 1.0) * (fract(UV.x + 0.5) > 0.65 ? 0.22 : 1.0);
		// Листва и хвоя матовее, и блик на них своего цвета: пятно светло-зелёное, а не белое.
		if (kind > 0.5 && kind < 3.5 || kind == 15.0) wet *= 0.45 * (0.35 + col.rgb);
	}
	vec3 paint = lin(col.rgb);
	if (tide > 0.5) paint = lin(col.rgb * soaked(world));
#ifndef MANY
	paint *= tint.rgb;
	wet *= gloss;
#endif
	float open = 1.0;
	if (kind == 30.0) lean = vec2(dot(normalize(abs(NORMAL.x) > abs(NORMAL.z) ? MODEL_MATRIX[2].xyz : MODEL_MATRIX[0].xyz), sun_dir.xyz), -dot(normalize(MODEL_MATRIX[1].xyz), sun_dir.xyz));
	vec3 mist = fog_tint.rgb;
#ifdef MANY
	float cover = 0.0;
	cast = vec3(0.0);
	if (roofed > 0.5 && distance(world.xz, wide.xz) < 40.0) {
		// Дальше сорока метров теней нет вовсе, и карту не читаем.
		cast = vec3(dot(vec4(world, 1.0), shade_x), dot(vec4(world, 1.0), shade_y), tall_at(world.y, 0.8));
		if (kind == 28.0 || kind == 28.25 || kind == 30.0) {
			// Стена вдоль солнца на карте теней тоньше точки, и тень на ней рвалась бы зубцами: такая стена просто в тени,
			// а чуть повёрнутая к солнцу берёт тень с мягким краем.
			open = mix(DIM, 1.0, st(0.7, 2.6, dot(n, sun_dir.xyz) * 6.0 + 0.4));
			cover = open > DIM + 0.01 ? 1.0 : 0.0;
		} else open = sun_at(shade_map, cast.xy, world.y, 0.7);
	}
	lean *= open;
	dusk = vec4(cover > 0.5 ? mix(film(paint * (low + beam * DIM) + wet * DIM), mist, haze) : vec3(0.0), cover);
#else
	tall = 0.0;
#endif
	vec3 done = film(paint * (low + beam * open) + wet * open);
	// У огня свой свет, а воде в ведре кольца рисует точка: ей нужна краска вместе со светом, но без тумана - вёдер вдали не видно.
	day = kind == 5.0 ? vec4(col.rgb, 1.0) : vec4(mix(done, mist, haze), ink);
	frost = vec4(0.0);
	if (season_b.x >= 0.01) frost = vec4(mix(film(WHITE * (low + beam * open) + wet * open), mist, haze), kind == 5.0 ? -9.0 : n.y);
#ifndef MANY
	if (tint.a < 0.5) frost.w = -9.0; // на этом снег не лежит
#endif
	}
	}
}

void fragment() {
	if (for_shade(CAMERA_VISIBLE_LAYERS)) {
#ifdef MANY
		ALBEDO = stamp(cast.z, day.w);
#else
		ALBEDO = stamp(tall, day.w);
#endif
	} else if (tone.z > 40.0) {
		ALBEDO = tone.z < 60.0 ? lin(mix(day.rgb, flame(spot.x), 0.5)) : pool(day.rgb, spot.xy, sea.y); // у каждого язычка свой тон: в середине светлее
	} else {
		mediump vec3 c = day.rgb;
#ifndef BONY
		mediump float s = 1.0;
#ifdef MANY
		if (dusk.w > 0.01) {
			s = clear_two(shade_map, cast);
			c = mix(dusk.rgb, c, s);
		}
#endif
		if (abs(day.w) > 0.01) {
			c = drawn(c, spot, tone, day.w);
			if (abs(tone.z - 17.0) < 0.5) c *= daubed(lumps, tone.y > 0.0 ? spot.zw : spot.xy, tone.x, lean * s);
		}
		if (season_b.x > 0.01) c = capped(c, frost);
#endif
		ALBEDO = c;
	}
}
