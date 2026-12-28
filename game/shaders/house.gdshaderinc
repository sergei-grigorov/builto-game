// Тело краски house. С MELT - melt: одна ступень подробности постройки тает в другую. Половина вершин города - эти, поэтому здесь
// нет ни ветра, ни листвы, ни карты теней (в неё постройки ложатся своими сетками), а лишнее не едет от вершины к точке.
#define WALLS
#include "thing.gdshaderinc"

uniform sampler2D shade_map : repeat_disable, filter_linear;
global uniform vec4 shade_x;
global uniform vec4 shade_y;

#ifdef MELT
instance uniform vec2 melt = vec2(1.0, 0.0); // x - сколько прошло, y - 1 у того, кто уходит
#endif
varying vec2 mapped; // место на карте теней: у широких стен тень свеса считаем в точке

void vertex() {
	kind = sort_of(UV.x);
	face = NORMAL;
	tick = TIME;
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec4 world = MODEL_MATRIX * vec4(VERTEX, 1.0);
	vec3 look = CAMERA_POSITION_WORLD - world.xyz;
	float away = length(look);
	look /= away;
	bool log = kind == 17.0 || kind == 20.0;
	bool cut = log && abs(NORMAL.x) > 0.8;
	bool wide_wall = kind > 27.5;
	spot = cut ? VERTEX : VERTEX * size;
	// Кладка и черепица идут через соседние детали не обрываясь: рисунок привязан к месту, а не к детали. У доски и бревна он свой.
	if (kind > 30.5) {
		spot = (VERTEX + 0.9) * 1.3333; // булыжник издали: лист ложится ровно на лоскут, 1,8 м
	} else if (wide_wall) {
		vec3 base = MODEL_MATRIX[3].xyz;
		vec3 along = base * mat3(MODEL_MATRIX) / size;
		float lean = MODEL_MATRIX[0].y;
		if (kind == 29.0 && abs(MODEL_MATRIX[2].y) * size.x > abs(lean) * size.z) {
			spot = spot.zyx;
			along = along.zyx;
			lean = MODEL_MATRIX[2].y;
		}
		spot += fract(along * 0.20833) * 4.8;
		if (kind == 29.0 && lean > 0.0) spot.x = -spot.x;
		if (kind == 28.25) spot *= FINER;
	} else if (kind >= 12.0 && kind < 25.5 && !cut) {
		spot += fract(dot(MODEL_MATRIX[3].xyz, vec3(0.37, 0.71, 0.53))) * (kind >= 17.0 ? vec3(3.1, 0.0, 0.0) : vec3(3.1, 1.7, 2.3));
	}
	mapped = vec2(dot(world, shade_x), dot(world, shade_y));
	float sun = distance(world.xz, wide.xz) < 40.0 ? sun_at(shade_map, mapped, world.y, 0.7) : 1.0;
	tone = vec4(dot(n, sun_dir.xyz) * 6.0 + 0.4, log2(away * 0.85 + 0.01), n.y, world.y);
	dim = vec4(fill_at(n, COLOR.a), fog_at(away));
	if (amb_light.w > 0.5) dim.rgb += fires_on(world.xyz, n, COLOR.a);
	beam = vec4(beam_at(n), sun);
	if (kind == 30.0) {
		// Штукатурке блик не нужен: на его месте едет солнце вдоль стены, см. daub.
		gleam = vec3(dot(abs(NORMAL.x) > abs(NORMAL.z) ? MODEL_MATRIX[2].xyz / size.z : MODEL_MATRIX[0].xyz / size.x, sun_dir.xyz), dot(MODEL_MATRIX[1].xyz, sun_dir.xyz) / size.y, 0.0);
	} else {
		// Плоские дальние стены и кровли (дробь у вида) не белеют всей плоскостью: у пухлых блестит только край.
		gleam = gleam_at(n, look, COLOR.a, kind == 16.0 || kind == 26.0 || kind == 27.0 ? 4.0 : 1.0) * (fract(UV.x + 0.5) > 0.65 ? 0.22 : 1.0);
	}
	ready = vec4(shine_wet(COLOR.rgb, dim.rgb + beam.rgb * sun, gleam * sun, dim.w), season_b.x >= 0.01 || drawn_on(kind, NORMAL) ? 0.0 : 1.0);
}

void fragment() {
#ifdef MELT
	// Прежний и новый вид делят точки между собой: в каждой виден ровно один, без дыр и без ряби.
	if ((fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715)))) < melt.x) == (melt.y > 0.5)) discard;
#endif
#ifdef BONY
	ALBEDO = ready.rgb; // замер: сколько стоят одни вершины, см. Bench
#else
	if (ready.w > 0.99) {
		ALBEDO = ready.rgb;
	} else {
		mediump vec3 c = snow_on(paint_thing(COLOR.rgb), season_b.x);
		mediump float s = beam.w;
		if (kind == 28.0 || kind == 28.25 || kind == 30.0) {
			// Стена вдоль солнца на карте теней тоньше точки, и тень на ней рвалась бы зубцами: такая стена просто в тени,
			// а чуть повёрнутая к солнцу берёт тень с мягким краем.
			mediump float bare = st(0.7, 2.6, tone.x);
			// Дальше сорока метров от глаз (5,1 - двоичный логарифм) теней нет: четыре пробы карты там ни к чему.
			s = bare < 0.01 ? 0.14 : tone.y > 5.1 ? mix(0.14, 1.0, bare) : mix(0.14, tone.x < 4.0 ? sun_soft(shade_map, mapped, tone.w, 0.8) : sun_at(shade_map, mapped, tone.w, 0.7), bare);
		}
		if (kind == 30.0) {
			mediump vec3 clay = daub(gleam);
			ALBEDO = shine_wet(c * clay.z, dim.rgb * clay.x * vec3(1.06, 1.0, 0.94) + beam.rgb * s * clay.y, vec3(0.0), dim.w);
		} else {
			ALBEDO = shine_wet(c, dim.rgb + beam.rgb * s, gleam * s, dim.w);
		}
	}
#endif
}
