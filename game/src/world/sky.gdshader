shader_type sky;
render_mode use_debanding;

uniform vec3 horizon : source_color = vec3(0.965, 0.918, 0.784);
uniform vec3 low : source_color = vec3(0.624, 0.878, 0.902);
uniform vec3 middle : source_color = vec3(0.31, 0.706, 0.878);
uniform vec3 top : source_color = vec3(0.247, 0.635, 0.847);
uniform vec3 glow : source_color = vec3(1.0, 0.824, 0.478);

void sky() {
	float height = max(EYEDIR.y, 0.0);
	vec3 colour = mix(horizon, low, smoothstep(0.0, 0.2, height));
	colour = mix(colour, middle, smoothstep(0.12, 0.62, height));
	colour = mix(colour, top, smoothstep(0.55, 1.0, height));
	if (LIGHT0_ENABLED) {
		float towards_sun = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
		colour += glow * 0.18 * pow(towards_sun, 12.0);
	}
	COLOR = colour;
}
