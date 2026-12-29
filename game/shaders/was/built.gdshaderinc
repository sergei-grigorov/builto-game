// Тело красок built и clean. С CLEAN от вершины к точке едет один готовый цвет.
#include "toon.gdshaderinc"

uniform sampler2DArray ground : repeat_enable, filter_linear_mipmap; // слои - tools/art/ground.py
uniform sampler2D shade_map : repeat_disable, filter_linear;
global uniform vec4 shade_x;
global uniform vec4 shade_y;

#ifdef CLEAN
varying mediump vec3 ready; // готовый цвет вместе с туманом
#else
varying flat float kind;
varying vec3 spot; // место на детали в метрах
varying mediump vec3 face;
varying mediump vec4 ready; // готовый цвет вместе с туманом: хватает всему, на чём нет рисунка и снега; w - хватит ли его
varying mediump vec4 dim; // свет неба, земли и огней вместе с запечёнными углами, w - туман
varying mediump vec4 beam; // солнце вместе с падающей тенью, w - уровень рисунка
varying mediump vec4 gleam; // блик, w - к небу: где лежит снег
#endif

void vertex() {
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec4 world = MODEL_MATRIX * vec4(VERTEX, 1.0);
	vec3 look = CAMERA_POSITION_WORLD - world.xyz;
	float away = length(look);
	float sort = floor(UV.x + 0.5);
	// Дальше сорока метров теней нет вовсе, и карту не читаем.
	float sun = distance(world.xz, wide.xz) < 40.0 ? sun_at(shade_map, vec2(dot(world, shade_x), dot(world, shade_y)), world.y, 0.7) : 1.0;
	mediump vec4 low = vec4(fill_at(n, COLOR.a), fog_at(away));
	if (amb_light.w > 0.5) low.rgb += fires_on(world.xyz, n, COLOR.a);
	mediump vec3 warm = beam_at(n) * sun;
	// Плоские дальние стены и кровли (дробь у вида) не белеют всей плоскостью: у пухлых блестит только край.
	mediump vec3 wet = gleam_at(n, look / away, COLOR.a, sort == 16.0 ? 4.0 : 1.0) * (sun * (fract(UV.x + 0.5) > 0.65 ? 0.22 : 1.0));
	mediump vec3 done = shine_wet(COLOR.rgb, low.rgb + warm, wet, low.w);
#ifdef CLEAN
	ready = done;
#else
	kind = sort;
	face = NORMAL;
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	bool cut = (kind == 17.0 || kind == 20.0) && abs(NORMAL.x) > 0.8;
	// У каждой доски и бревна свой кусок рисунка, а спил - ровно посередине торца.
	spot = cut ? VERTEX : VERTEX * size;
	if (kind >= 12.0 && !cut) spot += fract(dot(MODEL_MATRIX[3].xyz, vec3(0.37, 0.71, 0.53))) * (kind >= 17.0 ? vec3(3.1, 0.0, 0.0) : vec3(3.1, 1.7, 2.3));
	dim = low;
	beam = vec4(warm, log2(away * 0.85 + 0.01));
	gleam = vec4(wet, n.y);
	bool plain = !(kind >= 12.0 && kind != 13.0 && kind != 16.0 && kind < 21.0 || kind == 25.0) || (kind == 17.0 || kind == 20.0) && abs(NORMAL.x) < 0.5;
	ready = vec4(done, plain && season_b.x < 0.01 ? 1.0 : 0.0);
#endif
}

#ifdef CLEAN
void fragment() {
	ALBEDO = ready;
}
#else
/// Едва заметные волокна на досках и кольца на спилах. Лежачее бревно, камень и кирпич - чистая краска: объём даёт сама форма.
vec3 grain(vec3 c_in, float lod) {
	mediump vec3 c = c_in;
	mediump vec3 n = abs(face);
	vec3 at;
	if (kind == 17.0 || kind == 20.0) {
		if (n.x < 0.8) return c;
		at = vec3(spot.yz + 0.5, 10.0);
	} else if (kind == 12.0) at = n.x > 0.8 ? vec3(spot.yz * 2.0, 10.0) : vec3(spot.x * 0.6, (n.y > 0.7 ? spot.z : spot.y) * 0.9, 9.0);
	else if (kind == 18.0) at = vec3(spot.y * 0.6, (n.x > 0.7 ? spot.z : spot.x) * 0.9, 9.0);
	else if (kind == 19.0) at = vec3(spot.z * 0.6, (n.y > 0.7 ? spot.x : spot.y) * 0.9, 9.0);
	else {
		vec2 q = n.y > 0.64 ? spot.xz : n.x > n.z ? spot.zy : spot.xy;
		at = vec3(q.y * 2.2, q.x * 3.0, 9.0);
		lod += 1.4;
	}
	return c * mix(vec3(1.0), textureLod(ground, at, lod).rgb * 2.0, 0.35);
}

void fragment() {
#ifdef BONY
	ALBEDO = ready.rgb; // замер: сколько стоят одни вершины, см. Bench
#else
	// Мелкий рисунок вдали не виден, и считать его незачем: к шестидесяти метрам он сходит на нет сам.
	bool near = beam.w < 5.67;
	mediump float white = season_b.x;
	if (ready.w > 0.99 || !near && white < 0.01) {
		ALBEDO = ready.rgb;
	} else {
		mediump vec3 c = COLOR.rgb;
		if (near && (kind >= 12.0 && kind != 13.0 && kind != 16.0 && kind < 21.0 || kind == 25.0)) c = mix(grain(c, beam.w), c, clamp(beam.w * 2.0 - 10.34, 0.0, 1.0));
		if (white > 0.01) {
			// Снежная шапка не бледнеет, а съёживается к макушке; по нижнему краю - голубая тень.
			mediump float up = gleam.w - 0.30 - (1.0 - white) * 0.62;
			c = mix(c, mix(vec3(0.79, 0.86, 1.0), vec3(0.96, 0.98, 1.0), clamp((up - 0.13) * 14.0, 0.0, 1.0)), clamp(up * 14.0, 0.0, 1.0));
		}
		ALBEDO = shine_wet(c, dim.rgb + beam.rgb, gleam.rgb, dim.w);
	}
#endif
}
#endif
