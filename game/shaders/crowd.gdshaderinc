// Люди толпы одним множеством. Позу даёт картинка poses: по три точки на кость, строка - кадр. UV2: x - главная кость, y - вторая и её доля.
// INSTANCE_CUSTOM: x - поза и место в круге, y - рубаха, штаны и кожа, z - волосы и шляпа номерами в палитре.
#include "toon.gdshaderinc"

const float GLOSS = 1.0; // блик лепных фигур
const int FRAMES = 24;

uniform sampler2D poses : filter_nearest, repeat_disable;
uniform sampler2D dyes : filter_nearest, repeat_disable;
uniform float rate[24]; // кругов в секунду у каждой позы

#ifdef FLOCK
uniform sampler2D flock : filter_nearest, repeat_disable; // по строке на человека: место и INSTANCE_CUSTOM, как в множестве
#endif

#ifdef MELT
uniform vec2 span; // на каком расстоянии простое тело начинает таять и где его уже нет
uniform bool low; // это совсем простое, что проступает
varying flat float ripe;
#endif

varying mediump vec3 paint; // готовая краска: вдали хватает счёта в вершинах
varying vec2 far; // туман (а для карты теней - сила тени) и высота в мире

vec3 dye_of(float v) {
	return lin(texelFetch(dyes, ivec2(int(v + 0.5), 0), 0).rgb);
}

/// Вершина и нормаль в позе одной кости. at - между какими кадрами мы сейчас: строка, следующая и доля.
void bend(int b, ivec2 at, float k, inout vec3 p, inout vec3 n) {
	vec4 x = mix(texelFetch(poses, ivec2(b * 3, at.x), 0), texelFetch(poses, ivec2(b * 3, at.y), 0), k);
	vec4 y = mix(texelFetch(poses, ivec2(b * 3 + 1, at.x), 0), texelFetch(poses, ivec2(b * 3 + 1, at.y), 0), k);
	vec4 z = mix(texelFetch(poses, ivec2(b * 3 + 2, at.x), 0), texelFetch(poses, ivec2(b * 3 + 2, at.y), 0), k);
	vec4 q = vec4(p, 1.0);
	p = vec3(dot(x, q), dot(y, q), dot(z, q));
	n = vec3(dot(x.xyz, n), dot(y.xyz, n), dot(z.xyz, n));
}

void vertex() {
	mat4 own = MODEL_MATRIX;
	vec4 about = INSTANCE_CUSTOM;
#ifdef FLOCK
	int row = int(CUSTOM0.x + 0.5);
	vec4 rx = texelFetch(flock, ivec2(0, row), 0);
	vec4 ry = texelFetch(flock, ivec2(1, row), 0);
	vec4 rz = texelFetch(flock, ivec2(2, row), 0);
	about = texelFetch(flock, ivec2(3, row), 0);
	mat4 seat = mat4(vec4(rx.x, ry.x, rz.x, 0.0), vec4(rx.y, ry.y, rz.y, 0.0), vec4(rx.z, ry.z, rz.z, 0.0), vec4(rx.w, ry.w, rz.w, 1.0));
	own = MODEL_MATRIX * seat;
#endif
	int what = int(floor(about.x));
	float t = fract(about.x - float(what) + TIME * rate[what]) * float(FRAMES);
	int f = min(int(t), FRAMES - 1);
	ivec2 at = ivec2(what * FRAMES + f, what * FRAMES + (f + 1) % FRAMES);
	vec3 p = VERTEX;
	vec3 n = NORMAL;
	bend(int(UV2.x + 0.5), at, t - float(f), p, n);
	float part = fract(UV2.y);
	if (part > 0.001) {
		vec3 p2 = VERTEX;
		vec3 n2 = NORMAL;
		bend(int(UV2.y), at, t - float(f), p2, n2);
		p = mix(p, p2, part);
		n = mix(n, n2, part);
	}
#ifdef FLOCK
	VERTEX = (seat * vec4(p, 1.0)).xyz;
	NORMAL = mat3(seat) * n;
#else
	VERTEX = p;
	NORMAL = n;
#endif
	float kind = floor(UV.x + 0.5);
	float a = about.y;
	float b = about.z;
	vec3 dye = vec3(1.0);
	if (kind == 6.0) dye = dye_of(mod(a, 256.0));
	else if (kind == 7.0) dye = dye_of(mod(floor(a / 256.0), 256.0));
	else if (kind == 8.0) dye = dye_of(floor(a / 65536.0));
	else if (kind == 9.0) dye = dye_of(mod(b, 256.0));
	else if (kind == 11.0) dye = dye_of(mod(floor(b / 256.0), 256.0));
	else if (kind == 12.0) dye = dye_of(mod(floor(a / 256.0), 256.0));
	vec3 world_n = normalize((own * vec4(n, 0.0)).xyz);
	vec3 w = (own * vec4(p, 1.0)).xyz;
	vec3 light = fill_at(world_n, COLOR.a) + beam_at(world_n);
	if (amb_light.w > 0.5) light += fires_on(w, world_n, COLOR.a);
	light += (amb_light.rgb * 0.7 + sun_light.rgb * 0.3) * (kind == 8.0 ? vec3(0.40, 0.33, 0.27) : vec3(0.09)) * COLOR.a; // как в person
	paint = film(lin(COLOR.rgb) * dye * light + gleam_at(world_n, normalize(CAMERA_POSITION_WORLD - w), COLOR.a, UV.y < -0.5 ? GLOSS * 0.12 : GLOSS));
	far = vec2(for_shade(CAMERA_VISIBLE_LAYERS) ? shade_left(w.xz) : fog_at(distance(w, CAMERA_POSITION_WORLD)), w.y);
#ifdef MELT
	ripe = for_shade(CAMERA_VISIBLE_LAYERS) ? 0.0 : clamp((distance(own[3].xyz, CAMERA_POSITION_WORLD) - span.x) / (span.y - span.x), 0.0, 1.0);
#endif
}

void fragment() {
#ifdef MELT
	// Одно и то же зерно у обеих ступеней: где одна пропала, там другая.
	if ((ripe > fract(52.9829 * fract(dot(FRAGCOORD.xy, vec2(0.0671106, 0.0058372))))) != low) discard;
#endif
	if (for_shade(CAMERA_VISIBLE_LAYERS)) ALBEDO = stamp(far.y, far.x);
	else ALBEDO = mix(paint, fog_tint.rgb, far.x);
}
