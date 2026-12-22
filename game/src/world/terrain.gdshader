shader_type spatial;
render_mode specular_disabled;

// Трава мазками кисти, под ней плотная и рыхлая земля. Мазки заранее нарисованы в текстуре dabs,
// пятна берутся из одной текстуры шума в разном масштабе: на телефоне это дешевле, чем считать их
// в каждой точке.
//
// Цвет вершины приходит из ядра: красный - глубина под нетронутой землёй, до 4 метров,
// зелёный - доля рыхлой земли.

const float DEEPEST = 4.0;

// Размер текстуры мазков на земле, метры: крупные мазки по 40 см, мелкие по 17 см.
const float LARGE_DABS = 4.0;
const float SMALL_DABS = 1.7;
// Точек вдоль стороны текстуры мазков, как в world.gd.
const float SHARP_SIDE = 1024.0;
// Мелкие мазки видны только рядом.
const float SMALL_FADE_START = 8.0;
const float SMALL_FADE_END = 20.0;

uniform vec3 turf_edge : source_color = vec3(0.392, 0.596, 0.227);
uniform vec3 soil_dark : source_color = vec3(0.541, 0.325, 0.188);
uniform vec3 soil_light : source_color = vec3(0.71, 0.447, 0.263);
uniform vec3 soil_fleck : source_color = vec3(0.843, 0.627, 0.392);
uniform vec3 loose_dark : source_color = vec3(0.843, 0.6, 0.357);
uniform vec3 loose_light : source_color = vec3(0.933, 0.737, 0.486);
uniform vec3 shade : source_color = vec3(0.78, 0.72, 0.66);
uniform sampler2D blotches : repeat_enable, filter_linear_mipmap;
uniform sampler2D dabs : repeat_enable, filter_linear_mipmap, hint_default_black;
// Та же текстура без сглаживания: мелкие мазки ложатся кучками, и сглаженный край давал бы кайму.
uniform sampler2D sharp_dabs : repeat_enable, filter_nearest_mipmap, hint_default_black;

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = NORMAL;
}

// Оттенки травы от тёмного к светлому, в линейном цвете.
vec3 grass_tone(float tone) {
	vec3 colour = vec3(0.144, 0.376, 0.042);
	colour = mix(colour, vec3(0.205, 0.456, 0.053), smoothstep(0.42, 0.58, tone));
	colour = mix(colour, vec3(0.275, 0.533, 0.065), smoothstep(1.42, 1.58, tone));
	colour = mix(colour, vec3(0.352, 0.604, 0.080), smoothstep(2.42, 2.58, tone));
	colour = mix(colour, vec3(0.451, 0.672, 0.105), smoothstep(3.42, 3.58, tone));
	colour = mix(colour, vec3(0.578, 0.753, 0.156), smoothstep(4.42, 4.58, tone));
	return colour;
}

// Путь до середины мазка в долях текстуры. Как он записан - в core/look/dab_texture.hpp.
vec2 dab_shift(vec4 dab) {
	return (dab.rg * 255.0 - 128.0) / 1024.0;
}

// Весь мазок берёт оттенок из своей середины. Производные передаём явно: на границе мазков
// середина прыгает, и видеочип сам выбрал бы слишком мелкую копию текстуры.
vec3 grass_colour(vec3 position, vec2 across, vec2 down, float distance_to_eye) {
	vec2 place = position.xz;
	float broad = texture(blotches, place * 0.0047).r;
	float common = (broad - 0.5) * 0.9 + (position.y - 40.0) * 0.022;

	vec4 large = textureGrad(dabs, place / LARGE_DABS, across / LARGE_DABS, down / LARGE_DABS);
	vec2 centre = place + dab_shift(large) * LARGE_DABS;
	float patches = textureGrad(blotches, centre * 0.036, across * 0.036, down * 0.036).r;
	float tone = (patches - 0.5) * 1.5 + (large.b - 0.5) * 0.26;

	float near = 1.0 - smoothstep(SMALL_FADE_START, SMALL_FADE_END, distance_to_eye);
	if (near > 0.0) {
		// Копию текстуры выбираем сами и отсчитываем путь от середины её точки: иначе середина
		// мазка дрожит в пределах точки, и по нему идёт штриховка.
		float footprint = max(length(across), length(down)) * SHARP_SIDE / SMALL_DABS;
		float copy = floor(clamp(log2(max(footprint, 0.0001)) + 0.5, 0.0, 5.0));
		float side = SHARP_SIDE / exp2(copy);
		vec2 dot_centre = (floor(place.yx / SMALL_DABS * side) + 0.5) / side;
		vec4 small = textureLod(sharp_dabs, dot_centre, copy);
		centre = (dot_centre + dab_shift(small)).yx * SMALL_DABS;
		// Мелкие мазки лежат кучками, между ними видны крупные.
		float bunch = textureGrad(
				blotches, centre.yx * 0.075 + 0.31, across.yx * 0.075, down.yx * 0.075).r;
		float laid = smoothstep(0.45, 0.49, bunch * 0.7 + small.b * 0.3);
		patches = textureGrad(blotches, centre * 0.036, across * 0.036, down * 0.036).r;
		float small_tone = (patches - 0.5) * 1.5 + (small.b - 0.45) * 0.4;
		tone = mix(tone, small_tone, laid * near);
	}
	return grass_tone((tone + common) * 5.2 + 2.3);
}

void fragment() {
	float depth = COLOR.r * DEEPEST;
	float loose = COLOR.g;
	vec2 place = world_position.xz;
	vec3 across = dFdx(world_position);
	vec3 down = dFdy(world_position);

	// Дёрн свисает через край ямы волнами: его толщина меняется вдоль края.
	float along = place.x * 0.92 + place.y * 0.8;
	float waves = sqrt(abs(sin(along * 2.6 + sin(along * 1.1) * 0.9)));
	float turf = 0.16 + 0.24 * waves;
	float grass_share = (1.0 - smoothstep(turf - 0.03, turf + 0.03, depth))
			* (1.0 - smoothstep(0.25, 0.4, loose));

	vec3 colour = vec3(0.0);
	if (grass_share > 0.0) {
		vec3 grass = grass_colour(world_position, across.xz, down.xz, length(VERTEX));
		colour = mix(grass, turf_edge, smoothstep(turf * 0.35, turf, depth) * 0.8);
	}
	if (grass_share < 1.0) {
		// На стенах рисунок ложится по высоте, иначе он растянулся бы полосами.
		vec3 facing = abs(world_normal);
		vec2 soil_place = world_position.xy;
		vec2 soil_across = across.xy;
		vec2 soil_down = down.xy;
		if (facing.y > 0.65) {
			soil_place = place;
			soil_across = across.xz;
			soil_down = down.xz;
		} else if (facing.x > facing.z) {
			soil_place = world_position.zy;
			soil_across = across.zy;
			soil_down = down.zy;
		}
		// На стыке двух сторон место прыгает, поэтому производные передаём явно.
		float lumps = textureGrad(
				blotches, soil_place * 0.11, soil_across * 0.11, soil_down * 0.11).r;
		float grains = textureGrad(
				blotches, soil_place.yx * 0.33 + 0.57, soil_across.yx * 0.33, soil_down.yx * 0.33).r;
		vec3 dense = mix(soil_dark, soil_light, smoothstep(0.42, 0.58, lumps * 0.6 + grains * 0.4));
		dense = mix(dense, soil_fleck, smoothstep(0.66, 0.7, grains) * 0.8);
		vec3 crumbly = mix(loose_dark, loose_light, smoothstep(0.4, 0.6, grains * 0.7 + lumps * 0.3));
		vec3 soil = mix(dense, crumbly, smoothstep(0.25, 0.45, loose));
		// Чем глубже, тем меньше света с неба.
		soil *= mix(1.0, 0.62, smoothstep(0.6, 4.0, depth) * (1.0 - loose * 0.5));
		colour = mix(soil, colour, grass_share);
	}
	ALBEDO = colour;
}

void light() {
	// Холмы пологие, обычный свет на них почти не виден. Растягиваем разницу освещения и красим
	// тень тёплым, а не чёрным.
	float facing = smoothstep(0.34, 0.8, dot(NORMAL, LIGHT));
	DIFFUSE_LIGHT += mix(shade * 0.45, vec3(1.0), facing) * LIGHT_COLOR * ATTENUATION / PI;
}
