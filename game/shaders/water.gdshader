shader_type spatial;
// Вода чистыми слоями: бирюза, синева вдали, оливковая мель и кремовая кромка. Глубина и расстояние
// до берега лежат в вершинах (UV, метры): буфер глубины телефону читать дорого.
render_mode unshaded, shadows_disabled, cull_disabled, depth_draw_never;
#include "toon.gdshaderinc"

global uniform vec4 sea; // x - высота волн, y - время, z - сумрак 0..1, w - лёд
global uniform vec4 sky_low : source_color;
global uniform vec4 lamp;
uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;
uniform vec4 hole = vec4(0.0);
uniform float near_tile = 0.0;

varying vec3 w;
varying float depth;
varying float shore; // метров до кромки
varying float gone; // больше нуля - здесь уже рисует ближняя плитка

float wave(vec2 p, float t) {
	return sin(p.x * 0.18 + t * 1.1) * 0.5 + sin(p.y * 0.23 - t * 0.9 + p.x * 0.07) * 0.35 + sin((p.x + p.y) * 0.41 + t * 1.7) * 0.15;
}

void vertex() {
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	depth = UV.x;
	shore = UV.y;
	gone = 0.0;
	if (near_tile > 0.5) {
		float edge = clamp(min(min(w.x - hole.x, hole.z - w.x), min(w.z - hole.y, hole.w - w.z)) / 14.0, 0.0, 1.0);
		VERTEX.y += wave(w.xz, sea.y) * sea.x * edge * clamp(depth * 0.55, 0.03, 1.0) * COLOR.g;
	} else {
		if (w.x > hole.x + 0.5 && w.z > hole.y + 0.5 && w.x < hole.z - 0.5 && w.z < hole.w - 0.5) {
			VERTEX.y -= 80.0;
			gone = 1.0;
		}
	}
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 e = w - CAMERA_POSITION_WORLD;
	float dist = length(e);
	vec3 v = e / dist;
	float t = sea.y;
	float below = step(CAMERA_POSITION_WORLD.y, w.y);
	float day = 1.0 - sea.z * 0.70;
	// Цвет идёт слоями: у берега бирюза, вдали синева. Между слоями - широкие спокойные полосы.
	float far = st(6.0, 90.0, dist);
	vec3 close = mix(vec3(0.098, 0.690, 0.635), vec3(0.10, 0.25, 0.46), sea.z);
	vec3 away = mix(vec3(0.110, 0.490, 0.640), vec3(0.05, 0.13, 0.34), sea.z);
	vec3 c = mix(close, away, max(far * 0.9, st(1.0, 9.0, depth) * 0.42));
	float band = textureLod(noise_map, vec2(dot(w.xz, vec2(0.0040, 0.0025)) + t * 0.0012, dot(w.xz, vec2(-0.014, 0.022)) - t * 0.0030), 1.8).r;
	c = mix(c, c * 1.0 + vec3(0.035, 0.085, 0.070) * day, st(0.535, 0.550, band));
	c = mix(c, c * vec3(0.80, 0.90, 0.95), st(0.440, 0.425, band));
	float al = mix(0.80, 0.97, st(0.2, 2.2, depth));
	// Белые штрихи: редкие, короткие, острые с концов.
	vec2 q = vec2(dot(w.xz, vec2(0.62, 0.78)), dot(w.xz, vec2(-0.78, 0.62))) * vec2(0.11, 0.34) + vec2(t * 0.04, t * 0.02);
	q.x += fract(sin(floor(q.y) * 17.3) * 91.7) * 5.0;
	vec2 cell = floor(q);
	vec2 e2 = fract(q) - 0.5;
	float rnd = fract(sin(dot(cell, vec2(12.71, 31.17))) * 4375.85);
	float len = 0.12 + 0.20 * rnd;
	float line = 1.0 - st(0.0, 0.035, abs(e2.y + 0.05 * sin(e2.x * 9.0) + (rnd - 0.5) * 0.5) - 0.034 * (1.0 - abs(e2.x) / len));
	line *= step(abs(e2.x), len) * step(0.72, fract(rnd * 7.31)) * st(1.6, 3.2, shore) * (1.0 - st(30.0, 75.0, dist));
	c = mix(c, vec3(0.93, 1.0, 0.97) * day, line * 0.92);
	al = max(al, line);
	c = lin(c);
	// Небо отражается под острым углом.
	float fr = pow(1.0 - clamp(abs(v.y), 0.0, 1.0), 6.0) * (1.0 - below);
	c = mix(c, sky_low.rgb, fr * 0.35);
	al = max(al, fr * 0.92);
	// Дорожка солнца на закате - те же ровные полосы.
	vec2 s2 = normalize(sun_dir.xz + vec2(0.0001));
	float gl = st(0.972, 0.996, dot(normalize(v.xz + vec2(0.0001)), s2)) * st(0.50, 0.52, band) * (1.0 - st(0.28, 0.75, sun_dir.y)) * sun_dir.w;
	c = mix(c, vec3(1.0, 0.86, 0.55), gl * 0.75 * (1.0 - below));
	// Берег: кремовая линия по самой кромке, за ней оливковая мель, дальше бирюза.
	float beat = 0.10 * sin(t * 0.7 + (w.x - w.z) * 0.22) + (textureLod(noise_map, w.xz * 0.045 + 0.3, 3.2).r - 0.5) * 0.9;
	float m = shore + beat * st(0.0, 0.6, shore + 0.2);
	float dw = max(fwidth(m), 0.002);
	float strip = 1.0 - st(0.95 - dw, 0.95 + dw + 0.10, m);
	float cream = 1.0 - st(0.20 - dw, 0.20 + dw, m);
	float on = step(0.1, near_tile) * (1.0 - sea.w) * (1.0 - below);
	vec3 olive = lin(mix(vec3(0.640, 0.705, 0.330), vec3(0.20, 0.30, 0.40), sea.z));
	c = mix(c, olive, strip * on * 0.92);
	al = mix(al, 0.90, strip * on);
	float foam = cream * on * (1.0 - st(60.0, 130.0, dist));
	c = mix(c, lin(vec3(0.985, 0.960, 0.780)) * max(lamp.rgb, vec3(0.12)), foam);
	al = max(al, foam);
	c = mix(c, lin(vec3(0.80, 0.90, 0.97)) * 0.96 * day, sea.w);
	ALBEDO = c;
	ALPHA = mix(al, 1.0, max(sea.w, step(near_tile, 0.1))) * step(-0.022, depth) * step(gone, 0.001);
}
