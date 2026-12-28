shader_type spatial;
// Стены, кровли и дерево построек дальше двух десятков метров. Весь свет посчитан в вершинах дважды - на солнце и в тени, - точка
// смешивает два готовых цвета и кладёт рисунок одной пробой. От вершины едет вдвое меньше чисел, чем у house, и нет ни степеней, ни
// плёночной кривой. Рельеф штукатурки с такого расстояния тоньше точки. Когда ложится снег, эти участки красит house (G.snow).
render_mode unshaded, fog_disabled, cull_back;
#include "toon.gdshaderinc"

uniform sampler2DArray ground : repeat_enable, filter_linear_mipmap; // слои - tools/art/ground.py
uniform sampler2D shade_map : repeat_disable, filter_linear;
global uniform vec4 shade_x;
global uniform vec4 shade_y;

varying mediump vec3 bright; // готовый цвет на солнце, вместе с туманом
varying mediump vec3 dusk; // он же в падающей тени
varying vec3 at; // место на рисунке и слой
varying vec4 cast; // xy - место на карте теней, z - высота, w - уровень рисунка
varying mediump vec2 how; // x - сила рисунка, y - 1: тень считает точка, 0: солнце уже в цвете

void vertex() {
	float kind = floor(UV.x + 0.5);
	bool brick = sort_of(UV.x) == 28.25;
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 face = abs(NORMAL);
	vec4 world = MODEL_MATRIX * vec4(VERTEX, 1.0);
	vec3 look = CAMERA_POSITION_WORLD - world.xyz;
	float away = length(look);
	bool log = kind == 17.0 || kind == 20.0;
	bool cut = log && face.x > 0.8;
	bool wall = kind == 28.0 || kind == 30.0;
	vec3 spot = cut ? VERTEX : VERTEX * size;
	// Рисунок лежит там же, где у house: на смене краски он не сдвигается.
	if (kind > 30.5) {
		spot = (VERTEX + 0.9) * 1.3333;
	} else if (kind > 27.5) {
		vec3 along = MODEL_MATRIX[3].xyz * mat3(MODEL_MATRIX) / size;
		float lean = MODEL_MATRIX[0].y;
		if (kind == 29.0 && abs(MODEL_MATRIX[2].y) * size.x > abs(lean) * size.z) {
			spot = spot.zyx;
			along = along.zyx;
			lean = MODEL_MATRIX[2].y;
		}
		spot += fract(along * 0.20833) * 4.8;
		if (kind == 29.0 && lean > 0.0) spot.x = -spot.x;
		if (brick) spot *= FINER;
	} else if (kind >= 12.0 && kind < 25.5 && !cut) {
		spot += fract(dot(MODEL_MATRIX[3].xyz, vec3(0.37, 0.71, 0.53))) * (kind >= 17.0 ? vec3(3.1, 0.0, 0.0) : vec3(3.1, 1.7, 2.3));
	}
	cast = vec4(dot(world, shade_x), dot(world, shade_y), world.y, log2(away * 0.85 + 0.01));
	how = vec2(0.0);
	at = vec3(0.0);
	bool side = face.x > face.z;
	if (kind > 27.5) {
		vec2 q = kind == 29.0 && face.x > 0.2 && face.y > 0.2 ? vec2(spot.z, spot.x * sign(NORMAL.x) * 1.17) : kind == 29.0 ? (face.y > 0.5 ? vec2(spot.z, spot.x) : vec2(spot.x + spot.z, spot.y * 0.3)) : face.y > 0.64 ? spot.xz : side ? vec2(spot.z, -spot.y) : vec2(spot.x, -spot.y);
		at = vec3(q * 0.4167, kind - 13.0);
		cast.w += brick ? 0.4 : -1.1;
		how.x = kind == 30.0 ? 0.3 : brick ? -1.0 : 1.0; // меньше нуля - швы светлее, как у кирпича
	} else if (cut) {
		at = vec3(spot.yz + 0.5, 10.0);
		how.x = 0.35;
	} else if (kind == 12.0) {
		at = face.x > 0.8 ? vec3(spot.yz * 2.0, 10.0) : vec3(spot.x * 0.6, (face.y > 0.7 ? spot.z : spot.y) * 0.9, 9.0);
		how.x = 0.35;
	} else if (kind == 18.0) {
		at = vec3(spot.y * 0.6, (face.x > 0.7 ? spot.z : spot.x) * 0.9, 9.0);
		how.x = 0.35;
	} else if (kind == 19.0) {
		at = vec3(spot.z * 0.6, (face.y > 0.7 ? spot.x : spot.y) * 0.9, 9.0);
		how.x = 0.35;
	} else if (kind == 25.0) {
		vec2 q = face.y > 0.64 ? spot.xz : side ? spot.zy : spot.xy;
		at = vec3(q.y * 2.2, q.x * 3.0, 9.0);
		cast.w += 1.4;
		how.x = 0.35;
	}
	float haze = fog_at(away);
	// Рисунок к шестидесяти метрам сходит на нет, а в тумане бледнеет вместе с краской.
	how.x *= (1.0 - clamp(log2(away * 0.85 + 0.01) * 2.0 - 10.34, 0.0, 1.0)) * (1.0 - haze);
	vec3 low = fill_at(n, COLOR.a);
	if (amb_light.w > 0.5) low += fires_on(world.xyz, n, COLOR.a);
	if (kind == 30.0) low *= vec3(1.06, 1.0, 0.94) * 1.34;
	vec3 sun = beam_at(n);
	vec3 wet = kind == 30.0 ? vec3(0.0) : gleam_at(n, look / away, COLOR.a, kind == 16.0 ? 4.0 : 1.0) * (fract(UV.x + 0.5) > 0.65 ? 0.22 : 1.0);
	// Стена вдоль солнца просто в тени, чуть повёрнутая берёт его понемногу, см. house.
	float bare = wall ? st(0.7, 2.6, dot(n, sun_dir.xyz) * 6.0 + 0.4) : 1.0;
	float open = distance(world.xz, wide.xz) < 40.0 && !wall ? sun_at(shade_map, cast.xy, world.y, 0.7) : 1.0;
	float full = mix(0.14, 1.0, bare) * open;
	bright = shine_wet(COLOR.rgb, low + sun * full, wet * full, haze);
	dusk = shine_wet(COLOR.rgb, low + sun * 0.14, wet * 0.14, haze);
	how.y = wall && bare > 0.01 && distance(world.xz, wide.xz) < 40.0 ? 1.0 : 0.0;
}

void fragment() {
#ifdef BONY
	ALBEDO = bright; // замер: сколько стоят одни вершины, см. Bench
#else
	mediump vec3 c = bright;
	if (how.y > 0.01) c = mix(c, mix(dusk, bright, sun_two(shade_map, cast.xy, cast.z, 0.8) * 1.163 - 0.163), how.y);
	if (abs(how.x) > 0.01) {
		mediump vec3 t = textureLod(ground, at, cast.w).rgb * 2.0;
		mediump vec3 p = mix(vec3(1.0), how.x < 0.0 ? 2.0 - t : t, abs(how.x));
		c *= p * (0.5 + 0.5 * p); // рисунок лежит на краске, а не на готовом свете: кривая его усиливает; с долей 0,5 расхождение с house меньше всего
	}
	ALBEDO = c;
#endif
}
