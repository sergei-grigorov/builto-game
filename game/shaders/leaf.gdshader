shader_type spatial;
// Живые растения: деревья, кусты, трава, посевы. В лесу их на полэкрана, поэтому здесь только листва, хвоя и кора; всё прочее -
// в multi.gdshader. Формулы света и рисунок коры те же.
render_mode unshaded, fog_disabled, cull_back;
#include "toon.gdshaderinc"
#include "sway.gdshaderinc"

uniform sampler2DArray ground : repeat_enable, filter_linear_mipmap; // слои - tools/art/ground.py
global uniform vec4 wide; // xz - где игрок, y - дальность травы, w - время суток

varying flat float kind;
varying vec3 spot; // место на стволе в метрах
varying vec4 dim; // свет неба, земли и огней вместе с запечёнными углами, w - туман
varying vec4 beam; // солнце по форме, w - уровень рисунка
varying vec4 gleam; // блик, w - к небу: где лежит снег

void vertex() {
	kind = floor(UV.x + 0.5);
	vec4 col = COLOR;
	float show = sway(VERTEX, col, UV, MODEL_MATRIX, kind, TIME, CAMERA_POSITION_WORLD);
	if (kind == 4.0) {
		// Трава вырастает плавно по мере приближения, без скачка.
		VERTEX *= 1.0 - st(wide.y * 0.70, wide.y, distance(MODEL_MATRIX[3].xz, wide.xz));
		col.rgb = mix(col.rgb, vec3(0.80, 0.62, 0.24) * (0.4 + dot(col.rgb, vec3(0.35))), season_a.w * 0.6);
	}
	COLOR = col;
	VERTEX *= step(0.001, show);
	spot = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 look = CAMERA_POSITION_WORLD - world;
	float away = length(look);
	// Травинки тонкие: свет на них такой же, как на земле под ними.
	bool blade = kind == 15.0;
	vec3 form = kind == 4.0 || blade ? normalize(n + vec3(0.0, kind == 4.0 ? 1.6 : 0.7, 0.0)) : n;
	dim = vec4(fill_at(form, COLOR.a), fog_at(away));
	beam = vec4(beam_at(form), log2(away * 0.85 + 0.01));
	if (blade) beam.rgb += beam_at(-n) * 0.55; // лист просвечивает
	gleam = vec4(kind == 4.0 ? vec3(0.0) : gleam_at(n, look / away, COLOR.a, 1.0), n.y);
	if (fract(UV.x + 0.5) > 0.65) gleam.rgb *= 0.22;
	// Листва и хвоя матовее, и блик на них своего цвета: пятно светло-зелёное, а не белое.
	if (kind > 0.5 && kind < 3.5 || blade) gleam.rgb *= 0.45 * (0.35 + COLOR.rgb);
	if (amb_light.w > 0.5) dim.rgb += fires_on(world, n, COLOR.a);
}

void fragment() {
	vec3 c = COLOR.rgb;
	// Кора, береста, рубцы пальмы. Вдали рисунок не виден, и считать его незачем.
	if (kind > 9.5 && kind < 14.5 && beam.w < 5.67) c *= textureLod(ground, vec3(turn_of(spot.xz), spot.y * (kind == 14.0 ? 0.42 : 0.62), kind == 14.0 ? 8.0 : kind - 4.0), beam.w).rgb * 2.0;
	if (season_b.x > 0.01) {
		// Снежная шапка не бледнеет, а съёживается к макушке; по нижнему краю - голубая тень.
		float up = gleam.w - 0.30 - (1.0 - season_b.x) * 0.62;
		c = mix(c, mix(vec3(0.79, 0.86, 1.0), vec3(0.96, 0.98, 1.0), clamp((up - 0.13) * 14.0, 0.0, 1.0)), clamp(up * 14.0, 0.0, 1.0));
	}
	ALBEDO = shine_wet(c, dim.rgb + beam.rgb, gleam.rgb, dim.w);
}
