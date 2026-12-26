shader_type spatial;
// Судно на картинке каталога: свой ровный дневной свет, чтобы и ночью, и в грозу краски были видны как есть.
render_mode unshaded, fog_disabled, cull_back;

void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float sun = max(0.0, dot(n, normalize(vec3(0.45, 0.72, 0.53))) * 0.5 + 0.5);
	vec3 light = mix(vec3(0.66, 0.66, 0.70), vec3(1.10, 1.05, 0.96), sun * sun);
	light += vec3(0.10, 0.07, 0.04) * max(0.0, -n.y);
	ALBEDO = COLOR.rgb * light * mix(0.72, 1.0, clamp(COLOR.a, 0.0, 1.0));
}
