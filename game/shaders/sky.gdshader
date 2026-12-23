shader_type spatial;
// Небо - купол вокруг камеры: пухлые облака с готовой картинки, солнце, луна и звёзды.
render_mode unshaded, cull_front, shadows_disabled, fog_disabled, depth_draw_never;
#include "toon.gdshaderinc"

uniform sampler2D clouds : repeat_enable, filter_linear_mipmap;
uniform float drift = 0.0;
uniform vec3 zen : source_color;
uniform vec3 mid : source_color;
uniform vec3 hor : source_color;
uniform vec3 cl_lit : source_color;
uniform vec3 cl_dark : source_color;
uniform vec3 sun_col : source_color;
uniform vec3 disc_dir;
uniform float stars = 0.0;
uniform float cover = 0.5;
uniform float moon = 0.0;
uniform float hide = 0.0; // под землёй и под водой неба нет
uniform vec3 fog_col : source_color;

varying vec3 dir;
varying float turn; // доля круга по горизонту: шар уже знает её, арктангенс не нужен

float h(vec2 p) { return fract(sin(dot(p, vec2(12.71, 31.17))) * 4375.85); }

void vertex() {
	dir = VERTEX;
	turn = UV.x;
	vec4 p = PROJECTION_MATRIX * vec4(mat3(VIEW_MATRIX) * VERTEX, 1.0);
	POSITION = vec4(p.xy, 0.0, p.w);
}

void fragment() {
	vec3 e = normalize(dir);
	float y = max(e.y, 0.0);
	vec3 c = mix(hor, mid, st(0.0, 0.24, y));
	c = mix(c, zen, st(0.18, 0.70, y));
	// Еле заметные косые лучи.
	float ray = sin(turn * 12.5664 + e.y * 5.0) * 0.5 + 0.5;
	c += (c * 0.12 + 0.02) * clamp((ray - 0.62) * 25.0, 0.0, 1.0) * clamp((0.98 - ray) * 6.0, 0.0, 1.0) * 0.35 * (1.0 - stars) * clamp(y * 4.0 - 0.15, 0.0, 1.0) * (1.0 - moon);
	float ang = length(e - disc_dir);
	float g = max(1.0 - ang * 0.80, 0.0);
	g *= g;
	c += sun_col * g * g * g * mix(0.30, 0.10, moon);
	if (stars > 0.01) {
		vec2 sg = vec2(turn * 163.0, e.y * 34.0);
		vec2 i = floor(sg);
		float r = h(i + 3.0);
		vec2 f = fract(sg) - 0.5 - (vec2(h(i), h(i + 7.0)) - 0.5) * 0.7;
		float big = 0.035 + 0.055 * fract(r * 7.0);
		c += vec3(1.0, 0.97, 0.86) * step(0.58, r) * (1.0 - st(big * 0.4, big, length(f))) * stars * st(0.02, 0.14, e.y);
	}
	// Диск с мягким ореолом; у луны пятна.
	if (ang < 0.10) {
		vec3 halo = mix(vec3(1.0, 0.80, 0.36), vec3(0.56, 0.64, 0.90), moon);
		c = mix(c, lin(halo), (1.0 - st(0.088, 0.094, ang)) * mix(0.5, 0.12, moon));
		float disc = 1.0 - st(mix(0.060, 0.052, moon), mix(0.064, 0.055, moon), ang);
		vec3 side = normalize(cross(disc_dir, vec3(0.0, 1.0, 0.001)));
		vec2 q = vec2(dot(e, side), dot(e, cross(side, disc_dir)));
		float spots = max(1.0 - st(0.011, 0.014, length(q - vec2(0.018, 0.012))), max(1.0 - st(0.014, 0.017, length(q - vec2(-0.016, -0.008))), 1.0 - st(0.006, 0.009, length(q - vec2(0.008, -0.027)))));
		vec3 body = mix(vec3(1.0, 0.95, 0.74), mix(vec3(1.0, 0.96, 0.82), vec3(0.88, 0.82, 0.66), spots), moon);
		c = mix(c, lin(body), disc);
	}
	// Облака: чем пасмурнее, тем больше их проступает.
	if (e.y > -0.02) {
		vec2 uv = vec2(turn * 2.0 + drift, 1.0 - y / 0.86);
		vec4 k = textureLod(clouds, uv, 0.0);
		float show = st(k.g - 0.06, k.g + 0.02, cover) * k.a * st(0.0, 0.04, e.y) * (1.0 - st(0.74, 0.84, y));
		vec3 cc = mix(cl_dark, cl_lit, k.r);
		cc = mix(cc, hor, (1.0 - st(0.03, 0.22, y)) * 0.55);
		c = mix(c, cc, show * 0.96);
	}
	ALBEDO = mix(c, fog_col, hide);
}
