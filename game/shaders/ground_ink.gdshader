shader_type spatial;
// Контур насыпей: рисуется только у рыхлой земли.
render_mode unshaded, cull_front, shadows_disabled;
#include "toon.gdshaderinc"
global uniform vec4 lamp;

void vertex() {
	vec4 p = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float z = max(-p.z, 0.3);
	p.xyz += normalize(MODELVIEW_NORMAL_MATRIX * NORMAL) * z * 0.0026 * mix(1.0, 0.4, st(4.0, 24.0, z));
	POSITION = PROJECTION_MATRIX * p;
	if (UV2.y < 0.35 || z > 40.0) POSITION = vec4(0.0, 0.0, -2.0, 1.0);
}

void fragment() {
	ALBEDO = lin(vec3(0.50, 0.28, 0.13)) * lamp.rgb;
}
