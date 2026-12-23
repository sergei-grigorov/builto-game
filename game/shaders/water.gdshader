shader_type spatial;
// Вода: глубина лежит в цвете вершин, поэтому буфер глубины не читаем - телефону это дорого.
render_mode specular_disabled, unshaded, shadows_disabled, cull_disabled;

global uniform vec4 season_b;
global uniform vec4 sea; // x - высота волн, y - время, z - сумрак 0..1, w - лёд
global uniform vec4 sun_dir;
global uniform vec4 sky_low : source_color;
uniform vec4 hole = vec4(0.0);
uniform float near_tile = 0.0;

varying vec3 w;
varying float depth;

float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }

float wave(vec2 p, float t) {
	return sin(p.x * 0.18 + t * 1.1) * 0.5 + sin(p.y * 0.23 - t * 0.9 + p.x * 0.07) * 0.35 + sin((p.x + p.y) * 0.41 + t * 1.7) * 0.15;
}

void vertex() {
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	depth = COLOR.r * 12.0;
	if (near_tile > 0.5) {
		float edge = clamp(min(min(w.x - hole.x, hole.z - w.x), min(w.z - hole.y, hole.w - w.z)) / 14.0, 0.0, 1.0);
		VERTEX.y += wave(w.xz, sea.y) * sea.x * edge * clamp(depth * 0.7, 0.05, 1.0) * COLOR.g;
	} else {
		depth = 9.0;
		if (w.x > hole.x + 0.5 && w.z > hole.y + 0.5 && w.x < hole.z - 0.5 && w.z < hole.w - 0.5) VERTEX.y -= 80.0;
	}
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 v = normalize(w - CAMERA_POSITION_WORLD);
	float dist = length(w - CAMERA_POSITION_WORLD);
	vec2 q = w.xz * vec2(0.55, 0.8);
	float a = n(q + sea.y * vec2(0.35, 0.2)) + 0.5 * n(q * 2.3 - sea.y * vec2(0.3, 0.4));
	float b = n(q + 17.0 - sea.y * vec2(0.2, 0.3)) + 0.5 * n(q * 2.1 + 9.0 + sea.y * 0.35);
	float k = (0.18 + 0.22 * sea.x) / (1.0 + dist * 0.016) * (1.0 - sea.w);
	vec3 nn = normalize(vec3((a - 0.75) * k, 1.0, (b - 0.75) * k));
	float fr = pow(1.0 - clamp(abs(dot(v, nn)), 0.0, 1.0), 3.2);
	float day = 1.0 - sea.z * 0.86;
	vec3 c = mix(vec3(0.22, 0.52, 0.47), vec3(0.03, 0.17, 0.25), smoothstep(0.1, 5.0, depth)) * day;
	c = mix(c, sky_low.rgb, clamp(fr * 0.95, 0.0, 0.9));
	float s = pow(max(0.0, dot(reflect(v, nn), sun_dir.xyz)), 160.0);
	c += vec3(1.0, 0.85, 0.6) * step(0.35, s) * 0.7 * sun_dir.w;
	float foam = near_tile * smoothstep(0.42, 0.05, depth + 0.16 * sin(n(w.xz * 1.4 + sea.y * 0.15) * 9.0 + sea.y));
	c = mix(c, vec3(0.92, 0.95, 0.93) * day, foam * 0.7 * (1.0 - sea.w));
	c = mix(c, vec3(0.72, 0.83, 0.90) * (0.86 + 0.14 * n(w.xz * 0.5)) * day, sea.w);
	ALBEDO = c;
	ALPHA = mix(clamp(0.55 + depth * 0.22 + fr * 0.4 + foam * 0.4, 0.0, 0.97), 1.0, max(sea.w, 1.0 - near_tile));
}
