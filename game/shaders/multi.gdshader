shader_type spatial;
// То же для множеств: деревья, кусты, трава.
render_mode unshaded, fog_disabled, cull_back;
#include "thing.gdshaderinc"

#include "reach.gdshaderinc"
#include "wall.gdshaderinc"
uniform float roofed = 0.0; // 1 - постройка: под крышей и за стеной темнее
uniform sampler2D shade_map : repeat_disable, filter_linear;
global uniform vec4 shade_x;
global uniform vec4 shade_y;

varying vec3 sun; // x - сколько солнца дошло, yz - место на карте теней: у широких стен тень свеса считаем в точке

void vertex() {
	kind = sort_of(UV.x);
	float size = seen(MODEL_MATRIX[3].xz);
	if (size <= 0.0) {
		// Эту вещь рисует соседняя ступень: считать её вершины незачем.
		VERTEX = vec3(0.0);
		face = NORMAL;
		tick = 0.0;
		spot = vec3(0.0);
		tone = vec4(0.0);
		lit = vec4(0.0);
		dim = vec3(0.0);
		beam = vec3(0.0);
		gleam = vec3(0.0);
		ready = vec4(0.0);
		sun = vec3(0.0);
	} else {
	vec4 col = COLOR;
	float show = sway(VERTEX, col, UV, MODEL_MATRIX, kind, TIME);
	vec3 base = MODEL_MATRIX[3].xyz;
	if (kind == 4.0) {
		// Трава вырастает плавно по мере приближения, без скачка.
		VERTEX *= 1.0 - st(wide.y * 0.70, wide.y, distance(base.xz, wide.xz));
		col.rgb = mix(col.rgb, vec3(0.80, 0.62, 0.24) * (0.4 + dot(col.rgb, vec3(0.35))), season_a.w * 0.6);
	}
	COLOR = col;
	VERTEX *= step(0.001, show) * size;
	spot = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	SETTLE
	sun = vec3(1.0, 0.0, 0.0);
	if (!shaded) {
		LAID
		bool drawn = season_b.x >= 0.01 || drawn_on(kind, NORMAL);
		if (roofed > 0.5) {
			SUNNY
		}
		if (!drawn) ready = vec4(shine_wet(COLOR.rgb, dim + beam * sun.x, gleam * sun.x, lit.w), 1.0);
	}
	}
}

void fragment() {
	if (for_shade(CAMERA_VISIBLE_LAYERS)) {
		ALBEDO = stamp(tone.w, lit.w);
	} else if (ready.w > 0.99) {
		ALBEDO = ready.rgb;
	} else {
		mediump vec3 c = snow_on(paint_thing(COLOR.rgb), season_b.x);
		mediump float s = sun.x;
		if ((kind == 28.0 || kind == 28.25 || kind == 30.0) && roofed > 0.5) {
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
