shader_type spatial;
render_mode unshaded, shadows_disabled;

// Клуб пыли: плотный шарик в два тона с мягкой границей. Тает не прозрачностью, а размером.
// Красный канал - номер.

const vec3 SHADED = vec3(0.590, 0.385, 0.215);
const vec3 LIT = vec3(0.855, 0.650, 0.420);

void vertex() {
	float seed = INSTANCE_CUSTOM.r * 40.0;
	vec3 n = NORMAL;
	VERTEX *= 1.0 + 0.07 * sin(n.x * 4.0 + seed) + 0.07 * sin(n.y * 4.3 + seed * 2.0)
			+ 0.07 * sin(n.z * 3.7 + seed * 3.0);
}

void fragment() {
	vec3 light = normalize((VIEW_MATRIX * vec4(0.49, 0.64, 0.59, 0.0)).xyz);
	ALBEDO = mix(SHADED, LIT, smoothstep(0.1, 0.32, dot(NORMAL, light)));
}
