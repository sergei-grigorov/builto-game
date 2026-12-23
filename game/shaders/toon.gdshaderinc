// Общее для всех шейдеров: плоский рисованный свет и мелкие помощники.
// Встроенный smoothstep с концами наоборот на видеочипах Adreno даёт мусор, поэтому везде st().

global uniform vec4 season_a; // цвет осенней листвы, w - сколько осени 0..1
global uniform vec4 season_b; // x - сколько снега лежит, y - листва опала 0..1, z - ветер, w - ночь
global uniform vec4 sun_dir; // откуда солнце, w - его сила

float st(float a, float b, float v) {
	float t = clamp((v - a) / (b - a), 0.0, 1.0);
	return t * t * (3.0 - 2.0 * t);
}

vec3 lin(vec3 c) {
	return pow(max(c, vec3(0.0)), vec3(2.2));
}

/// Две заливки: сторона к солнцу и сторона от него. Граница ясная, объём не лепим.
vec3 two_tone(vec3 c, vec3 n) {
	return c * mix(vec3(0.70, 0.66, 0.84), vec3(1.0), st(-0.06, 0.10, dot(n, sun_dir.xyz)));
}

/// Мазок кистью: d - расстояние поперёк, half_w - полутолщина в этом месте (к концам сходит на нет).
float brush(float d, float half_w) {
	float px = max(fwidth(d), 0.0005);
	return clamp((half_w - abs(d)) / px + 0.5, 0.0, 1.0) * st(0.0, px * 0.8, half_w);
}

/// Чужая тень. Сторона от солнца уже закрашена темнее - второй раз её не темним.
float cast_shadow(vec3 n, vec3 l, float att) {
	return mix(1.0, att, st(-0.02, 0.14, dot(n, l)));
}

/// Огонь и лампы: ровные круги света.
float glow_bands(float k, float att) {
	float w = (0.62 + 0.38 * step(0.0, k)) * att;
	return 0.45 * w + 0.55 * (0.16 * st(0.04, 0.06, w) + 0.30 * st(0.20, 0.23, w) + 0.45 * st(0.52, 0.56, w));
}
