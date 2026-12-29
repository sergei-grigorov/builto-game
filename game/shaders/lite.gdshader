shader_type spatial;
// Стены, кровли, дерево и камень построек поодаль: половина вершин города - эти. Свет готов в вершинах, место рисунка тоже: по три числа
// вместо десятка, а какой гранью стоит скруглённый угол, отсюда уже не видно. Когда ложится снег, их красит house (G.snow).
render_mode skip_vertex_transform, unshaded, fog_disabled, cull_back;
#include "toon.gdshaderinc"
#include "lit.gdshaderinc"

uniform sampler2D shade_map : repeat_disable, filter_linear;
global uniform vec4 shade_x;
global uniform vec4 shade_y;

varying mediump vec4 day; // готовый цвет на солнце, вместе с туманом; w - сила рисунка
varying mediump vec4 dusk; // он же в падающей тени; w - 1: тень считает точка, 0: солнце уже в цвете
varying vec4 at; // место на рисунке, слой и уровень
varying vec3 cast; // место на карте теней и высота, см. tall_at

void vertex() {
	float kind = sort_of(UV.x);
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(world, 1.0));
	vec3 look = CAMERA_POSITION_WORLD - world;
	float away = length(look);
	look /= away;
	float haze = fog_at(away);
	bool cut = (kind == 17.0 || kind == 20.0) && abs(NORMAL.x) > 0.8;
	int page = page_of(kind, cut);
	vec4 how = book[page * 3];
	float ink = how.y * clamp(6.0 - away * 0.1, 0.0, 1.0) * (1.0 - haze);
	at = vec4(0.0);
	if (ink != 0.0) {
		vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
		vec3 s = cut ? VERTEX : VERTEX * size;
		if (kind > 27.5) {
			vec3 along = MODEL_MATRIX[3].xyz * mat3(MODEL_MATRIX) / size;
			float tilt = MODEL_MATRIX[0].y;
			if (kind == 29.0 && abs(MODEL_MATRIX[2].y) * size.x > abs(tilt) * size.z) {
				s = s.zyx;
				along = along.zyx;
				tilt = MODEL_MATRIX[2].y;
			}
			s = kind > 30.5 ? (VERTEX + 0.9) * 1.3333 : s + fract(along * 0.20833) * 4.8;
			if (kind == 29.0 && tilt > 0.0) s.x = -s.x;
			if (kind == 28.25) s *= FINER;
		} else if (!cut) s += fract(dot(MODEL_MATRIX[3].xyz, vec3(0.37, 0.71, 0.53))) * 3.1;
		vec4 q = drawn_at(page, s);
		at = vec4(abs(NORMAL.y) > how.z ? q.zw : q.xy, abs(how.x), log2(away * 0.85 + 0.01) + how.w);
	}
	vec3 low = fill_at(n, COLOR.a);
	if (amb_light.w > 0.5) low += fires_on(world, n, COLOR.a);
	vec3 beam = beam_at(n);
	vec3 wet = vec3(0.0);
	vec3 paint = lin(COLOR.rgb);
	vec3 mist = fog_tint.rgb;
	float open = 1.0;
	float cover = 0.0;
	cast = vec3(0.0);
	vec3 off = world - wide.xyz;
	if (kind == 30.0) low *= vec3(1.42, 1.34, 1.26);
	if (dot(off.xz, off.xz) < 1600.0) {
		cast = vec3(dot(vec4(world, 1.0), shade_x), dot(vec4(world, 1.0), shade_y), tall_at(world.y, 0.8));
		if (kind != 30.0) wet = gleam_at(n, look, COLOR.a, kind == 16.0 ? 4.0 : 1.0) * (fract(UV.x + 0.5) > 0.65 ? 0.22 : 1.0);
		// Стена вдоль солнца просто в тени, чуть повёрнутая берёт его понемногу.
		if (kind == 28.0 || kind == 28.25 || kind == 30.0) {
			open = mix(DIM, 1.0, st(0.7, 2.6, dot(n, sun_dir.xyz) * 6.0 + 0.4));
			cover = open > DIM + 0.01 ? 1.0 : 0.0;
		} else {
			open = sun_at(shade_map, cast.xy, world.y, 0.7);
		}
	}
	day = vec4(mix(film(paint * (low + beam * open) + wet * open), mist, haze), ink);
	dusk = vec4(cover > 0.5 ? mix(film(paint * (low + beam * DIM) + wet * DIM), mist, haze) : vec3(0.0), cover);
}

void fragment() {
	mediump vec3 c = day.rgb;
#ifndef BONY
	if (dusk.w > 0.01) c = mix(dusk.rgb, c, clear_two(shade_map, cast));
	if (abs(day.w) > 0.01) {
		mediump float k = day.w;
		mediump vec3 d = textureLod(ground, at.xyz, at.w).rgb * (2.0 * k) - k;
		c += c * (d * (d * 0.5 + 1.5)); // рисунок лежит на краске, а не на готовом свете: кривая света его усиливает
	}
#endif
	ALBEDO = c;
}
