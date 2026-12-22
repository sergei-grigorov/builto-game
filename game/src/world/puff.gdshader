shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;

// Облачко пыли: мягкий шарик, который тает. Красный канал - сколько жизни осталось.

const vec3 DUSTY = vec3(0.694, 0.468, 0.254);
const vec3 BRIGHT = vec3(1.0, 0.871, 0.644);

varying flat float life;

void vertex() {
	life = INSTANCE_CUSTOM.r;
}

void fragment() {
	float facing = dot(NORMAL, VIEW);
	vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	ALBEDO = mix(DUSTY, BRIGHT, smoothstep(-0.2, 0.6, dot(NORMAL, up)));
	ALPHA = 0.7 * smoothstep(0.0, 0.8, facing) * smoothstep(0.0, 0.6, life);
}
