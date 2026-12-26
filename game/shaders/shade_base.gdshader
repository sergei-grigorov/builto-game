shader_type spatial;
// Подложка карты теней: редкий снимок неподвижного (дома, деревья, суда) ложится в карту, которая рисуется каждый кадр, а поверх - люди и
// звери. Высоту подложка пишет ещё и глубиной: кого закрывает крыша, тот тени сквозь неё не бросает. Тает тень тоже здесь, каждый кадр.
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_always, shadows_disabled;
#include "toon.gdshaderinc"

uniform sampler2D base : filter_nearest, repeat_disable;
uniform float feet = 0.0; // высота земли, по которой считаем, далеко ли тень

varying vec3 from; // откуда идёт луч этой точки
varying vec2 lies; // где он упирается в землю

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 0.5, 1.0);
	float half_side = 1.0 / PROJECTION_MATRIX[0][0];
	vec2 at = VERTEX.xy * 2.0 * half_side * vec2(1.0, sign(PROJECTION_MATRIX[1][1]));
	from = (INV_VIEW_MATRIX * vec4(at, 0.0, 1.0)).xyz;
	vec3 way = -INV_VIEW_MATRIX[2].xyz;
	lies = from.xz + way.xz * ((feet - from.y) / way.y);
}

void fragment() {
	vec2 q = texelFetch(base, ivec2(FRAGCOORD.xy), 0).rg;
	float down = -INV_VIEW_MATRIX[2].y;
	float t = ((q.g / max(q.r, 0.02) - 0.5) * 64.0 + shade_y0 - from.y) / down;
	vec4 clip = PROJECTION_MATRIX * vec4(0.0, 0.0, -t, 1.0);
	DEPTH = q.r < 0.3 ? 0.0 : clamp(clip.z / clip.w, 0.0, 1.0);
	float left = shade_left(lies);
	ALBEDO = lin(vec3(q * left, 0.0));
}
