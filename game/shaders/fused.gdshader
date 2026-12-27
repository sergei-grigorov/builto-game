shader_type spatial;
// Тени построек: весь участок одной сеткой из голых точек, см. Build._fuse. Как caster.gdshader, только растаявшее отсекается по точкам.
render_mode unshaded, fog_disabled, cull_back;
#include "toon.gdshaderinc"

varying vec2 mark; // высота в мире и сила тени

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	mark = vec2(world.y, shade_share(CAMERA_VISIBLE_LAYERS, world.xz));
}

void fragment() {
	if (mark.y <= 0.0) discard; // растаявшая тень не заслоняет чужую
	ALBEDO = stamp(mark.x, mark.y);
}
