shader_type spatial;
render_mode specular_disabled, ambient_light_disabled;
// Персонаж в тех же мягких мультяшных тонах, что и земля. Цвет лежит в вершинах.

/// Насколько прижать модель к камере, от 0 до 1: руки рисуются поверх близкой стенки.
uniform float front : hint_range(0.0, 1.0) = 0.0;
/// Падают ли на модель чужие тени.
uniform float shadow_share : hint_range(0.0, 1.0) = 1.0;

varying vec3 paint;

void vertex() {
	paint = COLOR.rgb;
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION.z = mix(POSITION.z, POSITION.w, front);
}

void fragment() {
	ALBEDO = paint;
}

void light() {
	float raw = dot(NORMAL, LIGHT) * 0.5 + 0.5;
	float lit = smoothstep(0.42, 0.62, raw) * mix(1.0, ATTENUATION, shadow_share);
	vec3 bright = vec3(1.0) + vec3(0.12, 0.10, 0.06) * smoothstep(0.82, 0.92, raw);
	DIFFUSE_LIGHT += mix(vec3(0.68, 0.56, 0.52), bright, lit) * LIGHT_COLOR / PI;
}
