shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;
// Коричневый контур кучи и комьев на ней: та же форма, чуть раздутая и вывернутая.

const vec3 LINE = vec3(0.165, 0.062, 0.016);

void vertex() {
	vec4 spot = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	spot.xyz += normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz) * 0.0060 * max(-spot.z, 1.0);
	POSITION = PROJECTION_MATRIX * spot;
}

void fragment() {
	ALBEDO = LINE;
}
