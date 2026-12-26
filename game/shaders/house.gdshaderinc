// Тело краски house. С MELT - melt: одна ступень подробности постройки тает в другую.
#include "thing.gdshaderinc"
#include "wall.gdshaderinc"

const float roofed = 1.0;
uniform sampler2D shade_map : repeat_disable, filter_linear;
global uniform vec4 shade_x;
global uniform vec4 shade_y;

#ifdef MELT
instance uniform vec2 melt = vec2(1.0, 0.0); // x - сколько прошло, y - 1 у того, кто уходит
#endif
varying vec3 sun; // x - сколько солнца дошло, yz - место на карте теней: у широких стен тень свеса считаем в точке

void vertex() {
	kind = floor(UV.x + 0.5);
	vec3 base = MODEL_MATRIX[3].xyz;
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

void fragment() {
#ifdef MELT
	// Прежний и новый вид делят точки между собой: в каждой виден ровно один, без дыр и без ряби.
	if ((fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715)))) < melt.x) == (melt.y > 0.5)) discard;
#endif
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
