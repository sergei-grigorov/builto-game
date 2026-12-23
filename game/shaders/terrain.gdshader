shader_type spatial;
// Земля чистыми заливками: трава, песок, почва слоями, насыпь и камень. Где что - в вершинах,
// границы плавные. COLOR - оттенок почвы (0,5 - как задумано), COLOR.a - глубина под дёрном, 1 = 4 м.
// CUSTOM0 - оттенок травы. UV: трава, твёрдость (2 - светящийся кристалл). UV2: песок (2 - снег), насыпь.
render_mode specular_disabled, cull_back;
#include "toon.gdshaderinc"

uniform vec4 hole = vec4(0.0); // для дальних плиток: где уже есть подробная земля (x0, z0, x1, z1)
uniform float far_tile = 0.0;

varying vec3 place;
varying vec3 face;
varying vec3 turf;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (place.x > hole.x && place.z > hole.y && place.x < hole.z && place.z < hole.w) {
		// У самого края дальняя плитка только проседает - щели между плитками не видно.
		float inside = min(min(place.x - hole.x, hole.z - place.x), min(place.z - hole.y, hole.w - place.z));
		VERTEX.y -= inside < 5.0 ? 1.2 : 60.0;
	}
	face = NORMAL;
	turf = CUSTOM0.rgb * 2.0;
}

/// Плавные большие пятна 0..1. Формулой, а не картинкой: у восьмибитной картинки край пятна идёт лесенкой.
float soft(vec2 p) {
	p += 1.1 * sin(p.yx * 0.73 + vec2(1.7, 4.1));
	p += 0.6 * sin(p.yx * 1.31 + vec2(5.2, 0.6));
	return 0.5 + 0.25 * (sin(p.x + 0.4) * sin(p.y * 1.13 + 2.0) + sin(p.x * 0.57 - p.y * 0.71 + 1.0));
}

/// Большое пятно: с одной стороны ясный край, в другую сторону тает.
float patch_of(float v, float width) {
	return st(0.0, 0.012, v) * (1.0 - st(0.0, width, v));
}

vec3 grass_fill() {
	float a = soft(place.xz * 0.20);
	vec3 c = vec3(0.592, 0.702, 0.263);
	c = mix(c, vec3(0.690, 0.757, 0.310), patch_of(a - 0.60, 0.40) * 0.85);
	c = mix(c, vec3(0.482, 0.627, 0.275), patch_of(0.40 - a, 0.35) * 0.75);
	return c;
}

vec3 sand_fill(float snow) {
	// Волны песка тянутся полосами.
	float a = soft(place.xz * vec2(0.13, 0.34));
	vec3 c = vec3(0.957, 0.843, 0.584);
	c = mix(c, vec3(0.902, 0.741, 0.502), patch_of(0.42 - a, 0.30) * 0.62);
	c = mix(c, vec3(0.988, 0.906, 0.686), patch_of(a - 0.60, 0.30) * 0.70);
	if (snow > 1.3) c = mix(vec3(0.95, 0.97, 1.0), vec3(0.80, 0.86, 0.96), st(0.90, 0.72, c.g) * 0.7);
	return c;
}

vec3 soil_fill(float level, float deep) {
	// Слои на срезе: волнистые границы, у каждой светлый кант.
	float wave = soft(place.xz * 0.80) * 0.7;
	float v = place.y * 0.95 + wave;
	float f = fract(v);
	float id = fract(floor(v) * 0.37);
	vec3 c = vec3(0.722, 0.478, 0.322);
	vec3 cut = c * mix(vec3(0.80, 0.76, 0.84), vec3(0.98, 0.95, 0.96), id);
	cut = mix(cut, cut * 1.14, st(0.88, 0.90, f));
	vec3 ground = mix(c, c * 1.10, patch_of(soft(place.xz * 0.9) - 0.56, 0.25));
	c = mix(cut, ground, level);
	// Чем глубже, тем темнее и лиловее - дно ямы уходит в тень.
	return c * mix(vec3(1.0), vec3(0.52, 0.44, 0.62), st(0.08, 0.75, deep));
}

vec3 heap_fill(float level, vec3 n) {
	float a = soft(place.xz * 1.5 + place.y * vec2(0.7, 1.1));
	vec3 c = vec3(0.878, 0.660, 0.455);
	c = mix(c, vec3(0.918, 0.718, 0.510), patch_of(a - 0.56, 0.20) * 0.8);
	// Куча круглая: светлый бок к солнцу, тёмный от него.
	float side = dot(n.xz, normalize(sun_dir.xz + vec2(0.001))) + 0.05 * (a - 0.5);
	c = mix(c * vec3(0.86, 0.79, 0.86), c, st(-0.16, -0.12, side));
	c = mix(c, vec3(0.960, 0.780, 0.570), st(0.20, 0.23, side));
	return mix(c * vec3(0.86, 0.80, 0.88), c, st(0.40, 0.48, level));
}

vec3 rock_fill(vec3 n) {
	float up = st(0.48, 0.56, n.y);
	vec3 c = mix(vec3(0.590, 0.520, 0.580), vec3(0.760, 0.682, 0.670), up);
	// Пласты на крутых склонах - мазками.
	float u = (place.x - place.z) * 0.16 + 0.10 * place.y;
	float v = place.y * 0.42 + 0.9 * soft(place.xz * 0.45);
	float id = floor(v), f = fract(v) - 0.5;
	u += id * 0.37;
	float r = fract(sin(id * 12.7 + floor(u) * 31.1) * 437.5);
	float lens = sqrt(sin(3.1416 * clamp((fract(u) - 0.06) / 0.88, 0.0, 1.0))) * step(0.40, r) * st(0.86, 0.70, n.y) * (1.0 - far_tile);
	c = mix(c, c * vec3(1.12, 1.11, 1.07), brush(f - 0.060, 0.045 * lens));
	c = mix(c, c * vec3(0.70, 0.64, 0.76), brush(f, (0.022 + 0.022 * r) * lens));
	return c;
}

void fragment() {
	vec3 n = normalize(face);
	float bend = soft(place.xz * 1.9 + place.y * vec2(1.4, 1.9)) - 0.5;
	float g = UV.x + bend * 0.12;
	float px = max(fwidth(g) * 1.3, 0.0001);
	float grass = clamp((g - 0.5) / px + 0.5, 0.0, 1.0);
	float level = st(0.56, 0.70, n.y);
	float snowy = season_b.x * st(0.40, 0.60, n.y + bend * 0.3);
	vec3 c = vec3(0.0);
	if (grass > 0.0) {
		c = grass_fill() * turf;
		float l = dot(c, vec3(0.35, 0.5, 0.15));
		c = mix(c, vec3(1.18, 0.92, 0.40) * l * 1.12, season_a.w * 0.70);
		c = mix(c, vec3(0.94, 0.97, 1.0), snowy);
	}
	if (grass < 1.0) {
		float hard = UV.y + bend * 0.22, sand = UV2.x + bend * 0.24 + 0.6 * st(0.02, 0.12, UV2.x) * st(0.06, 0.02, COLOR.a), heap = UV2.y + bend * 0.12;
		float h = clamp((hard - 0.5) / max(fwidth(hard) * 1.3, 0.0001) + 0.5, 0.0, 1.0);
		float s = clamp((sand - 0.5) / max(fwidth(sand) * 1.3, 0.0001) + 0.5, 0.0, 1.0);
		float p = clamp((heap - 0.5) / max(fwidth(heap) * 1.3, 0.0001) + 0.5, 0.0, 1.0);
		vec3 q = mix(soil_fill(level, COLOR.a), heap_fill(n.y, n), p);
		q = mix(q, sand_fill(UV2.x), s);
		// Жила: от сглаженного цвета вершин отнимаем камень - остаётся чистая краска с ясным краем.
		vec3 tint = COLOR.rgb * 2.0;
		float vein = clamp((UV.y - 1.0) / 0.4, 0.0, 1.0) * step(UV.y, 1.5) * h;
		float spot = vein + 0.9 * bend;
		float in_vein = clamp((spot - 0.40) / max(fwidth(spot) * 1.3, 0.0001) + 0.5, 0.0, 1.0) * step(0.04, vein);
		vec3 pure = clamp(vec3(1.0) + (tint - 1.0) / max(vein, 0.40), 0.0, 2.6);
		tint = mix(tint, mix(vec3(1.0), pure, in_vein), st(0.02, 0.10, vein));
		q = mix(q, rock_fill(n), h) * tint;
		q *= mix(vec3(1.0), vec3(0.62, 0.55, 0.66), (1.0 - st(0.03, 0.07, abs(spot - 0.40))) * step(0.04, vein));
		// Дёрн свисает с края ровной тёмной лентой, под ней узкая тень.
		float hang = mix(mix(0.22, 0.10, level), 0.46, st(0.10, 0.05, COLOR.a) * st(0.10, 0.20, UV.x) * (1.0 - p)) * mix(1.0, 0.35, p) * step(0.02, UV.x) * (1.0 - st(0.15, 0.45, UV2.x)) * (1.0 - far_tile);
		q *= mix(vec3(1.0), vec3(0.72, 0.66, 0.78), st(0.46 - hang, 0.47 - hang, g + 0.09) * step(0.03, hang));
		float lip = clamp((g - 0.5 + hang) / px + 0.5, 0.0, 1.0) * step(0.02, hang);
		q = mix(q, vec3(0.255, 0.470, 0.298) * mix(vec3(1.0), turf, 0.7), lip);
		q = mix(q, vec3(0.93, 0.96, 1.0), snowy * st(0.3, 0.5, UV2.x + UV.x + 0.35));
		c = mix(q, c, grass);
	}
	// Кант: тёмный мазок по краю дёрна - у песка, у ям и у куч.
	float slope = length(vec2(dFdx(g), dFdy(g))) / max(max(length(dFdx(place)), length(dFdy(place))), 0.0001);
	float edge = (0.030 + 0.075 * soft(place.xz * 1.3 + 3.0)) * clamp(slope, 0.02, 0.8);
	float line = clamp((max(edge, fwidth(g) * 0.9) - abs(g - 0.485)) / max(fwidth(g), 0.0001) + 0.5, 0.0, 1.0);
	c = mix(c, vec3(0.170, 0.185, 0.130), line * step(0.02, UV.x) * step(UV.x, 0.995) * (1.0 - far_tile) * (1.0 - snowy) * (1.0 - st(45.0, 90.0, length(VERTEX))) * 0.92);
	ALBEDO = lin(c);
	if (UV.y > 1.5) EMISSION = lin(c) * 0.9;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		// Ровный свет: на земле видна только чужая тень.
		DIFFUSE_LIGHT += ATTENUATION * LIGHT_COLOR / PI;
	} else {
		DIFFUSE_LIGHT += glow_bands(dot(NORMAL, LIGHT), ATTENUATION) * LIGHT_COLOR / PI;
	}
}
