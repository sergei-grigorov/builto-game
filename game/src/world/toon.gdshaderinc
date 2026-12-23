// Общий мультяшный свет: на солнце цвет картинки как есть, в тени темнее и теплее.
// Подключается в шейдеры земли, дёрна, куч и комьев.

const vec3 INK = vec3(0.066, 0.020, 0.005);
const vec3 LEAF_INK = vec3(0.028, 0.120, 0.008);

vec3 toon_light(float raw, float shadow, vec3 dim) {
	float lit = smoothstep(0.18, 0.62, raw) * shadow;
	return mix(dim, vec3(1.0), lit);
}

// Тонкая линия там, где поверхность уходит за свой край. Толщина - в точках экрана.
float edge_line(vec3 normal, vec3 view, float thickness) {
	float facing = dot(normal, view);
	return 1.0 - smoothstep(thickness - 0.6, thickness + 0.6, facing / max(fwidth(facing), 0.0001));
}
