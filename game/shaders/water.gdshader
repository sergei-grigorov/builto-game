shader_type spatial;
// Вода чистыми слоями: бирюза, синева вдали, оливковая мель и кремовая кромка. Глубина и расстояние
// до берега лежат в вершинах (UV, метры): буфер глубины телефону читать дорого.
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled, depth_draw_never;
#include "toon.gdshaderinc"
#include "dry.gdshaderinc"

global uniform vec4 sea; // x - высота волн, y - время, z - сумрак 0..1, w - лёд
global uniform vec4 sky_low : source_color;
global uniform vec4 lamp;
uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;
uniform sampler2D dashes : repeat_enable, filter_linear_mipmap; // белые штрихи: tools/art/paint.py
uniform vec4 hole = vec4(0.0);
uniform float near_tile = 0.0;

varying vec3 w;
varying vec4 way; // глубина, метров до кромки, расстояние до глаз, туман
varying float gone; // больше нуля - здесь уже рисует ближняя плитка

float wave(vec2 p, float t) {
	return sin(p.x * 0.18 + t * 1.1) * 0.5 + sin(p.y * 0.23 - t * 0.9 + p.x * 0.07) * 0.35 + sin((p.x + p.y) * 0.41 + t * 1.7) * 0.15;
}

void vertex() {
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	gone = 0.0;
	if (near_tile > 0.5) {
		float edge = clamp(min(min(w.x - hole.x, hole.z - w.x), min(w.z - hole.y, hole.w - w.z)) / 14.0, 0.0, 1.0);
		VERTEX.y += wave(w.xz, sea.y) * sea.x * edge * clamp(UV.x * 0.55, 0.03, 1.0) * COLOR.g;
	} else if (w.x > hole.x + 0.5 && w.z > hole.y + 0.5 && w.x < hole.z - 0.5 && w.z < hole.w - 0.5) {
		VERTEX.y -= 80.0;
		gone = 1.0;
	}
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	way = vec4(UV.x, UV.y, 0.0, 0.0);
}

void fragment() {
	for (int i = 0; i < hulls; i++) {
		if (hold(i, w)) discard;
	}
	vec3 e = w - CAMERA_POSITION_WORLD;
	float dist = length(e);
	vec3 v = e / dist;
	float t = sea.y;
	float depth = way.x;
	float shore = way.y;
	bool below = CAMERA_POSITION_WORLD.y < w.y;
	float day = 1.0 - sea.z * 0.70;
	vec4 slow = texture(noise_map, vec2(dot(w.xz, vec2(0.0040, 0.0025)) + t * 0.0012, dot(w.xz, vec2(-0.014, 0.022)) - t * 0.0030), 1.0);
	vec3 c;
	float al;
	if (below) {
		// Снизу: светлое окно над головой и бегущие блики, к краям - густая синева.
		vec2 q = w.xz * 0.16;
		float a = texture(noise_map, q + vec2(t * 0.020, t * 0.013)).g;
		float b = texture(noise_map, q * 0.83 - vec2(t * 0.016, -t * 0.018)).g;
		float up = clamp(v.y * 1.7 - 0.35, 0.0, 1.0);
		c = mix(vec3(0.10, 0.50, 0.60), vec3(0.62, 0.93, 0.88), up) * day;
		c += vec3(0.30, 0.30, 0.22) * day * clamp(1.0 - abs(a - b) * 12.0, 0.0, 1.0) * (0.35 + up);
		al = 0.94;
		c = lin(c);
	} else {
		// Цвет идёт слоями: у берега бирюза, вдали синева. Между слоями - широкие спокойные полосы.
		float far = clamp(dist * 0.0125 - 0.10, 0.0, 1.0);
		vec3 close = mix(vec3(0.170, 0.640, 0.610), vec3(0.10, 0.25, 0.46), sea.z);
		vec3 away = mix(vec3(0.160, 0.470, 0.610), vec3(0.05, 0.13, 0.34), sea.z);
		c = mix(close, away, max(far * 0.9, st(1.0, 9.0, depth) * 0.42));
		c += vec3(0.035, 0.080, 0.068) * day * clamp((slow.r - 0.535) * 60.0, 0.0, 1.0);
		c *= mix(vec3(1.0), vec3(0.80, 0.90, 0.95), clamp((0.440 - slow.r) * 60.0, 0.0, 1.0));
		al = mix(0.66, 0.97, st(0.2, 3.2, depth));
		if (dist < 75.0 && shore > 1.6) {
			// Белые штрихи: редкие, короткие, острые с концов.
			vec2 q = vec2(dot(w.xz, vec2(0.62, 0.78)), dot(w.xz, vec2(-0.78, 0.62))) * vec2(0.01375, 0.02125) + vec2(t * 0.005, t * 0.00125);
			float line = clamp((texture(dashes, q).r - 0.5) * 5.0 + 0.5, 0.0, 1.0) * clamp((shore - 1.6) * 0.6, 0.0, 1.0) * clamp((75.0 - dist) * 0.022, 0.0, 1.0) * clamp((dist - 5.0) * 0.16, 0.0, 1.0);
			c = mix(c, vec3(0.93, 1.0, 0.97) * day, line * 0.85);
			al = max(al, line);
		}
		c = lin(c);
		// Небо отражается под острым углом.
		float fr = clamp(1.0 + v.y, 0.0, 1.0);
		fr *= fr;
		fr *= fr * fr;
		c = mix(c, sky_low.rgb, fr * 0.35);
		al = max(al, fr * 0.92);
		// Дорожка солнца на закате - те же ровные полосы.
		if (sun_dir.y < 0.74) {
			float low = (1.0 - st(0.28, 0.75, sun_dir.y)) * sun_dir.w;
			float gl = clamp((dot(v.xz, sun_dir.xz) - 0.86 * length(sun_dir.xz)) * 12.0, 0.0, 1.0) * clamp((slow.r - 0.50) * 50.0, 0.0, 1.0) * low;
			c = mix(c, vec3(1.0, 0.86, 0.55), gl * 0.75);
		}
		if (near_tile > 0.1 && shore < 2.2) {
			// Берег: вода сходит на нет, у самой кромки рваное кружево пены, дальше оливковая мель и бирюза.
			float n = textureLod(noise_map, w.xz * 0.045 + 0.3, 3.2).r - 0.5;
			float m = shore + (0.06 * sin(t * 0.7 + (w.x - w.z) * 0.22) + n * 0.35) * clamp((shore + 0.2) * 1.7, 0.0, 1.0);
			float dw = max(fwidth(m), 0.002);
			float strip = clamp((1.05 - m) / (dw + 0.35), 0.0, 1.0) * (1.0 - sea.w);
			float lace = clamp((textureLod(noise_map, w.xz * 0.31 + vec2(t * 0.012, -t * 0.009), 1.0).g - 0.44) * 9.0, 0.0, 1.0);
			float foam = clamp((0.13 - abs(m - 0.10)) / (dw + 0.03), 0.0, 1.0) * lace * 0.75 * (1.0 - sea.w) * clamp((130.0 - dist) * 0.014, 0.0, 1.0);
			c = mix(c, lin(mix(vec3(0.560, 0.680, 0.440), vec3(0.20, 0.30, 0.40), sea.z)), strip * 0.75);
			al = mix(al, mix(0.30, 0.72, st(0.0, 0.8, m)), strip);
			c = mix(c, lin(vec3(0.985, 0.960, 0.840)) * max(lamp.rgb, vec3(0.12)), foam);
			al = max(al, foam);
		}
	}
	if (sea.w > 0.0) c = mix(c, vec3(0.580, 0.761, 0.894) * day, sea.w);
	ALBEDO = mix(c, fog_tint.rgb, fog_at(dist));
	ALPHA = mix(al, 1.0, max(sea.w, step(near_tile, 0.1))) * step(-0.022, depth) * step(gone, 0.001);
}
