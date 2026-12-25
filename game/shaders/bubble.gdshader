shader_type spatial;
// Пузырь под водой: круглая плёнка - светлый край, блик сверху, середина прозрачная.
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled, depth_draw_never;
#include "toon.gdshaderinc"

void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	if (r > 1.0) discard;
	float rim = st(0.50, 0.95, r) * (0.75 - 0.25 * q.y);
	float spot = 1.0 - st(0.10, 0.26, length(q - vec2(-0.34, -0.38)));
	ALBEDO = lin(mix(vec3(0.62, 0.92, 0.92), vec3(1.0), max(spot, rim * 0.6))) * (amb_light.rgb + sun_light.rgb);
	ALPHA = clamp(0.14 + rim * 0.62 + spot * 0.80, 0.0, 1.0) * (1.0 - st(0.93, 1.0, r));
}
