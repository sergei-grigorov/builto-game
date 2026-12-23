shader_type sky;
render_mode use_debanding;
// Синее небо и нарисованные облака: круглые клубы на плоском основании.

const vec3 TOP = vec3(0.019, 0.323, 0.965);
const vec3 MIDDLE = vec3(0.074, 0.468, 1.000);
const vec3 LOW = vec3(0.371, 0.730, 1.000);
const vec3 CLOUD = vec3(0.905, 0.965, 1.000);
const vec3 CLOUD_SHADE = vec3(0.485, 0.761, 0.965);
const int CLOUDS = 14;
// Направление, высота, размер; у отражённых размер меньше нуля.
const vec3 PLACES[CLOUDS] = vec3[](vec3(-0.13, 0.125, 0.085), vec3(0.27, 0.100, -0.085),
		vec3(-0.40, 0.055, 0.055), vec3(0.80, 0.030, 0.050), vec3(-0.88, 0.060, -0.070),
		vec3(0.03, 0.045, -0.035), vec3(1.35, 0.120, 0.090), vec3(1.75, 0.050, -0.050),
		vec3(2.20, 0.140, 0.080), vec3(2.70, 0.060, 0.060), vec3(3.10, 0.110, -0.090),
		vec3(-1.45, 0.130, 0.085), vec3(-1.95, 0.050, -0.055), vec3(-2.50, 0.110, 0.080));

float ball(vec2 p, vec2 c, float r) {
	return length(p - c) - r;
}

void sky() {
	float height = max(EYEDIR.y, 0.0);
	vec3 colour = mix(LOW, MIDDLE, smoothstep(0.0, 0.17, height));
	colour = mix(colour, TOP, smoothstep(0.12, 0.42, height));
	if (EYEDIR.y > -0.02 && EYEDIR.y < 0.32) {
		float turn = atan(EYEDIR.x, -EYEDIR.z);
		for (int i = 0; i < CLOUDS; i++) {
			vec3 c = PLACES[i];
			float size = abs(c.z);
			float aside = mod(turn - c.x + PI, TAU) - PI;
			vec2 p = vec2(aside * sign(c.z), EYEDIR.y - c.y) / size;
			if (abs(p.x) > 2.2 || abs(p.y - 0.4) > 1.0) {
				continue;
			}
			float body = min(ball(p, vec2(0.05, 0.62), 0.50), ball(p, vec2(-0.60, 0.34), 0.34));
			body = min(body, min(ball(p, vec2(0.66, 0.30), 0.31), ball(p, vec2(0.30, 0.30), 0.38)));
			body = max(min(body, ball(p, vec2(-0.25, 0.28), 0.36)), -p.y);
			float base = (length(p / vec2(1.9, 0.17)) - 1.0) * 0.17;
			float shape = min(body, base);
			float shade = smoothstep(0.55, 0.05, p.y - 0.10 * sin(p.x * 5.0)) * 0.75;
			vec3 tone = mix(CLOUD, CLOUD_SHADE, shade);
			float soft = 0.004 / size;
			colour = mix(colour, tone, (1.0 - smoothstep(-soft, soft, shape)) * 0.95);
		}
	}
	COLOR = colour;
}
