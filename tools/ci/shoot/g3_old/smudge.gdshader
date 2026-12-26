shader_type spatial;
// Мягкая тень вплотную под вещью, что лежит на земле или на полу: тёплый тёмный овал.
render_mode unshaded, fog_disabled, blend_mix, depth_draw_never, cull_back, shadows_disabled;

varying float near;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	near = clamp(1.6 - distance(w, CAMERA_POSITION_WORLD) * 0.1, 0.0, 1.0);
}

void fragment() {
	float d = clamp(1.0 - length(UV * 2.0 - 1.0), 0.0, 1.0);
	d = d * d * (3.0 - 2.0 * d);
	ALBEDO = vec3(0.030, 0.022, 0.014);
	ALPHA = d * near * 0.62;
}
