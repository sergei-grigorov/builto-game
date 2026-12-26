shader_type spatial;
// То же для множеств: деревья, кусты, трава.
render_mode unshaded, fog_disabled, cull_back;
#include "thing.gdshaderinc"

#include "reach.gdshaderinc"
uniform float roofed = 0.0; // 1 - постройка: под крышей и за стеной темнее
uniform sampler2D shade_map : repeat_disable, filter_linear;
global uniform vec4 shade_x;
global uniform vec4 shade_y;

varying vec3 sun; // x - сколько солнца дошло, yz - место на карте теней: у широких стен тень свеса считаем в точке

void vertex() {
	kind = floor(UV.x + 0.5);
	vec4 col = COLOR;
	float show = sway(VERTEX, col, UV, MODEL_MATRIX, kind, TIME);
	vec3 base = MODEL_MATRIX[3].xyz;
	if (kind == 4.0) {
		// Трава вырастает плавно по мере приближения, без скачка.
		VERTEX *= 1.0 - st(wide.y * 0.70, wide.y, distance(base.xz, wide.xz));
		col.rgb = mix(col.rgb, vec3(0.80, 0.62, 0.24) * (0.4 + dot(col.rgb, vec3(0.35))), season_a.w * 0.6);
	}
	float size = seen(base.xz);
	COLOR = col;
	VERTEX *= step(0.001, show) * size;
	spot = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	SETTLE
	if (for_shade(CAMERA_VISIBLE_LAYERS)) lit.w = shade_share(CAMERA_VISIBLE_LAYERS, world.xz); // карте теней туман не нужен
	if (kind > 30.5) {
		spot = (VERTEX + 0.9) * 1.3333; // булыжник издали: лист ложится ровно на лоскут, 1,8 м
	} else if (kind > 27.5) {
		// Кладка и черепица идут через соседние детали не обрываясь: рисунок привязан к месту, а не к детали.
		vec3 ax = MODEL_MATRIX[0].xyz / length(MODEL_MATRIX[0].xyz);
		vec3 az = MODEL_MATRIX[2].xyz / length(MODEL_MATRIX[2].xyz);
		vec3 ay = MODEL_MATRIX[1].xyz / length(MODEL_MATRIX[1].xyz);
		if (kind == 29.0 && abs(az.y) > abs(ax.y)) { spot = spot.zyx; vec3 t = ax; ax = az; az = t; }
		spot += fract(vec3(dot(base, ax), dot(base, ay), dot(base, az)) * 0.20833) * 4.8;
		if (kind == 29.0 && ax.y > 0.0) spot.x = -spot.x;
	}
	sun = vec3(1.0, 0.0, 0.0);
	if (roofed > 0.5) {
		// У каждой доски и бревна свой кусок рисунка.
		if (kind >= 12.0 && kind < 25.5) spot += fract(dot(base, vec3(0.37, 0.71, 0.53))) * (kind >= 17.0 ? vec3(abs(NORMAL.x) > 0.8 ? 0.0 : 3.1, 0.0, 0.0) : vec3(3.1, 1.7, 2.3));
		vec4 q = vec4(world, 1.0);
		sun.yz = vec2(dot(q, shade_x), dot(q, shade_y));
		sun.x = sun_at(shade_map, sun.yz, q.y, 0.7);
	}
	ready = vec4(shine_wet(COLOR.rgb, dim + beam * sun.x, gleam * sun.x, lit.w), season_b.x < 0.01 && !drawn_on(kind, NORMAL) ? 1.0 : 0.0);
}

void fragment() {
	if (for_shade(CAMERA_VISIBLE_LAYERS)) {
		ALBEDO = stamp(tone.w, lit.w);
	} else if (ready.w > 0.99) {
		ALBEDO = ready.rgb;
	} else {
		mediump vec3 c = snow_on(paint_thing(COLOR.rgb), season_b.x);
		mediump float s = sun.x;
		if ((kind == 28.0 || kind == 30.0) && roofed > 0.5) {
			// Стена вдоль солнца на карте теней тоньше точки, и тень на ней рвалась бы зубцами: такая стена просто в тени,
			// а чуть повёрнутая к солнцу берёт тень с мягким краем.
			mediump float bare = st(0.7, 2.6, tone.x);
			s = bare < 0.01 ? 0.14 : mix(0.14, tone.x < 4.0 ? sun_soft(shade_map, sun.yz, tone.w, 0.8) : sun_at(shade_map, sun.yz, tone.w, 0.7), bare);
		}
		if (kind == 30.0) {
			mediump vec3 clay = daub(gleam);
			ALBEDO = shine_wet(c * clay.z, dim * clay.x * vec3(1.06, 1.0, 0.94) + beam * s * clay.y, vec3(0.0), lit.w);
		} else {
			ALBEDO = shine_wet(c, dim + beam * s, gleam * s, lit.w);
		}
	}
}
