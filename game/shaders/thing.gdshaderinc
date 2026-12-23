// Всё, что сделано из моделей: цвет в вершинах, вид материала в UV.x, качание на ветру в UV.y.
// 0 обычное, 1 листва, 2 хвоя, 3 вечнозелёное, 4 трава и посевы, 5 огонь, 6-9 одежда, кожа, волосы,
// 10 кора, 11 береста, 12 древесина, 13 камень, 14 ствол пальмы, 15 лист пальмы, 16 железо (тона уже в вершинах). Рисунка почти нет: чистые заливки.
#include "toon.gdshaderinc"

varying flat float kind;
varying vec3 spot; // место на модели в метрах
varying vec3 face;
varying float up;
varying vec3 world_n;
varying float away;

/// Ветер, осень и листопад. Возвращает 0, если вершину надо спрятать.
float sway(inout vec3 v, inout vec4 col, vec2 uv, mat4 mm, float k, float time) {
	vec3 base = mm[3].xyz;
	float ph = base.x * 0.35 + base.z * 0.27;
	if (k >= 1.0 && k <= 4.0 || k == 15.0) {
		vec3 w = (mm * vec4(v, 1.0)).xyz;
		float amp = uv.y * season_b.z * (k == 4.0 ? 0.08 : 0.06);
		vec3 d = vec3(sin(time * 1.7 + ph + w.y * 0.8), 0.0, cos(time * 1.3 + ph * 1.3 + w.x)) * amp;
		v += (vec4(d, 0.0) * mm).xyz / max(0.01, dot(mm[0].xyz, mm[0].xyz));
	}
	if (k == 5.0) {
		v.xz += vec2(sin(time * 8.0 + v.y * 9.0 + ph * 9.0), cos(time * 6.6 + v.y * 7.0 + ph * 5.0)) * 0.05 * uv.y;
		v.y *= 1.0 + 0.09 * sin(time * 9.0 + ph * 7.0) * uv.y;
	}
	if (k == 1.0) {
		// Осенью желтеет каждое дерево в свой срок, потом так же по одному облетают.
		float own = fract(base.x * 0.137 + base.z * 0.093);
		float a = st(own * 0.5, own * 0.5 + 0.5, season_a.w);
		vec3 c = mix(vec3(0.90, 0.52, 0.16), vec3(0.95, 0.76, 0.20), fract(own * 7.3));
		c = mix(c, vec3(0.82, 0.32, 0.16), step(0.78, fract(own * 3.1)));
		col.rgb = mix(col.rgb, c * (0.35 + 0.65 * dot(col.rgb, vec3(0.6, 0.9, 0.4))), a);
		return 1.0 - st(own * 0.80, own * 0.80 + 0.10, season_b.y - 0.02);
	}
	return 1.0;
}

float a_of(vec3 p) {
	return atan(p.z, p.x);
}

/// Растения светом не лепим: их тона уже нарисованы.
bool drawn(float k) {
	return k >= 1.0 && k <= 4.0 || k == 15.0;
}

vec3 paint_thing(vec3 c, vec3 wn) {
	if (kind >= 1.0 && kind <= 3.0) {
		// Крона в три тона: жёлто-зелёный верх, свой цвет, бирюзовый низ.
		vec3 lo = c * vec3(0.34, 0.58, 0.98) + vec3(0.0, 0.02, 0.05);
		vec3 hi = mix(c, vec3(0.80, 0.80, 0.26), 0.62);
		float u = wn.y * 0.86 + dot(wn.xz, normalize(sun_dir.xz + vec2(0.001))) * 0.30;
		c = mix(lo, c, st(-0.34, -0.02, u));
		return mix(c, hi, st(0.36, 0.62, u));
	}
	if (kind == 4.0 || kind >= 15.0) return c;
	if (kind == 10.0) {
		// Кора: короткие вертикальные мазки.
		float a = a_of(spot) * 1.2732 + 0.25 * sin(spot.y * 1.3 + 1.0);
		float col = floor(a);
		float y = spot.y * 0.55 + fract(sin(col * 12.7) * 43.7);
		float r = fract(sin(col * 7.1 + floor(y) * 31.3) * 437.5);
		float lens = sqrt(sin(3.1416 * clamp((fract(y) - 0.08) / 0.84, 0.0, 1.0))) * step(0.25, r);
		c = mix(c, c * vec3(0.72, 0.66, 0.70), brush(fract(a) - 0.5 + 0.10 * sin(y * 5.0), (0.045 + 0.05 * r) * lens) * st(40.0, 14.0, away) * st(0.7, 0.4, abs(face.y)));
	} else if (kind == 11.0) {
		float a = a_of(spot);
		float v = sin(a * 2.0 + floor(spot.y * 2.6) * 2.4) * 0.5 + 0.5;
		float w = abs(fract(spot.y * 2.6) - 0.5);
		float m = st(0.74, 0.80, v) * (1.0 - st(0.07, 0.10, w + 0.05 * sin(a * 6.0)));
		m = max(m, 1.0 - st(0.10, 0.20, spot.y));
		c = mix(c, vec3(0.36, 0.30, 0.34), m * mix(0.4, 1.0, st(40.0, 12.0, away)));
	} else if (kind == 14.0) {
		// Кольца ствола - мазки: в середине толще, к концам тают, под каждым светлый подмалёвок.
		float a = a_of(spot);
		float y = spot.y * 2.1 + 0.16 * sin(a * 2.0 + 0.7) + 0.05 * sin(a * 5.0);
		float id = floor(y), f = fract(y) - 0.5;
		float len = 0.5 + 0.5 * sin(a + id * 2.4);
		float far = st(60.0, 20.0, away);
		c = mix(c, c * vec3(1.16, 1.14, 1.05), brush(f + 0.13, 0.075 * st(0.15, 0.95, 0.5 + 0.5 * sin(a + id * 2.4 + 0.5))) * far);
		c = mix(c, c * vec3(0.60, 0.46, 0.50), brush(f, 0.085 * st(0.10, 0.90, len) * (0.8 + 0.4 * fract(id * 0.37))) * far);
	} else if (kind == 12.0) {
		float r = length(spot.xz) * 34.0 + 0.5 * sin(a_of(spot) * 3.0);
		c *= mix(1.0, 0.88 + 0.14 * st(0.35, 0.55, sin(r) * 0.5 + 0.5), st(0.5, 0.8, abs(face.y)));
	} else if (kind == 13.0) {
		// Пласты мазками: штрих с толстой серединой и светлым подмалёвком сверху.
		float u = (spot.x - spot.z) * 0.36 + 0.13 * spot.y;
		float v = spot.y * 0.60 + 0.10 * sin(spot.x * 1.1 + spot.z * 0.8) + 0.10 * spot.x * sign(face.z + 0.01);
		float id = floor(v), f = fract(v) - 0.5;
		u += id * 0.37;
		float r = fract(sin(id * 12.7 + floor(u) * 31.1) * 437.5);
		float lens = sqrt(sin(3.1416 * clamp((fract(u) - 0.06) / 0.88, 0.0, 1.0))) * step(0.34, r) * st(0.8, 0.55, abs(face.y));
		float far = st(90.0, 40.0, away);
		c = mix(c, c * vec3(1.14, 1.12, 1.08), brush(f - 0.075, 0.055 * lens) * far);
		c = mix(c, c * vec3(0.68, 0.62, 0.74), brush(f, (0.030 + 0.030 * r) * lens) * far);
		return two_tone(c, wn);
	}
	return two_tone(c, wn);
}

/// Язык пламени: чем прямее смотрим, тем ближе к жару.
vec3 flame(float facing) {
	vec3 c = mix(vec3(1.0, 0.42, 0.08), vec3(1.0, 0.75, 0.17), st(0.38, 0.48, facing));
	return mix(c, vec3(1.0, 0.94, 0.62), st(0.84, 0.91, facing));
}

vec3 snow_on(vec3 c, float amount) {
	float s = amount * st(0.30, 0.38, up) * step(0.02, amount);
	return mix(c, vec3(0.93, 0.96, 1.0), s);
}
