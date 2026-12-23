shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;
#include "toon.gdshaderinc"
// Контур кома: тот же шар, чуть раздутый и вывернутый.

void vertex() {
	float seed = INSTANCE_CUSTOM.r * 40.0;
	vec3 n = NORMAL;
	VERTEX *= 1.0 + 0.13 * sin(n.x * 2.4 + seed) + 0.11 * sin(n.y * 2.7 + seed * 2.0)
			+ 0.10 * sin(n.z * 2.9 + seed * 3.0);
	vec4 spot = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	spot.xyz += normalize((MODELVIEW_MATRIX * vec4(n, 0.0)).xyz) * 0.0036 * max(-spot.z, 0.3);
	POSITION = PROJECTION_MATRIX * spot;
}

void fragment() {
	ALBEDO = INK;
}
