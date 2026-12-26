shader_type spatial;
// То, что рисует только тень: в карту теней идёт высота, цвет и свет здесь не нужны. К краю карты тень тает, см. shade_base.
render_mode unshaded, fog_disabled, cull_back;
#include "toon.gdshaderinc"
#include "sway.gdshaderinc"

varying vec2 mark; // высота в мире и сила тени

void vertex() {
	vec4 col = COLOR;
	float show = sway(VERTEX, col, UV, MODEL_MATRIX, floor(UV.x + 0.5), TIME);
	VERTEX *= step(0.001, show) * step(distance(MODEL_MATRIX[3].xz, wide.xz), 38.0); // растаявшая тень не заслоняет чужую
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	mark = vec2(world.y, shade_share(CAMERA_VISIBLE_LAYERS, world.xz));
}

void fragment() {
	ALBEDO = stamp(mark.x, mark.y);
}
