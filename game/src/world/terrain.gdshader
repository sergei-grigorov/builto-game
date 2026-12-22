shader_type spatial;
render_mode specular_disabled;

// Земля мира. Нетронутая покрыта травой, на срезе виден слой дёрна с фестонами, под
// ним земля слоями: пол светлый, свод тёмный. Насыпь лежит комьями, утрамбованное - ровное.
//
// Овалы и фестоны заранее нарисованы в текстуре dabs, пятна берутся из одной текстуры шума. Нужную
// уменьшенную копию выбираем сами: textureLod на телефоне заметно дешевле, чем textureGrad.
//
// Цвет вершины приходит из ядра: красный - глубина под нетронутой землёй, до 4 метров, зелёный -
// рыхлая земля, синий - утрамбованная насыпь.

const float DEEPEST = 4.0;

// Точек вдоль стороны текстур и мазков вдоль стороны, как в world.gd и world.tscn.
const float DAB_SIDE = 1024.0;
const float DABS_ACROSS = 10.0;
const float BLOTCH_SIDE = 256.0;

// Размеры мазков, метры.
const float LARGE_DAB = 0.4;
const float GRASS_OVAL = 0.62;
const float LOBE = 0.5;
const float FLECK = 0.42;
const float FLOOR_DAB = 0.55;
const float FLOOR_FLECK = 0.34;
const float TAMPED_DAB = 0.62;
const float LUMP = 0.23;

// Пятна травы метров по пять. Дальше этих расстояний пятна и овалы тают.
const float PATCH_SCALE = 0.02;
const float PATCH_FADE_START = 14.0;
const float PATCH_FADE_END = 48.0;
const float OVAL_FADE_START = 7.0;
const float OVAL_FADE_END = 16.0;

// Толщина дёрна на срезе: наименьшая и насколько ниже свисают фестоны, метры.
const float TURF = 0.32;
const float TURF_LOBES = 0.33;

// Цвета земли, в линейном цвете.
const vec3 WALL_DARK = vec3(0.323, 0.122, 0.040);
const vec3 WALL_MIDDLE = vec3(0.418, 0.168, 0.054);
const vec3 WALL_LIGHT = vec3(0.521, 0.227, 0.072);
const vec3 FLECK_LIGHT = vec3(0.597, 0.292, 0.102);
const vec3 FLECK_DARK = vec3(0.212, 0.076, 0.025);
const vec3 FLOOR_DARK = vec3(0.558, 0.254, 0.084);
const vec3 FLOOR_LIGHT = vec3(0.672, 0.337, 0.122);
const vec3 PEBBLE_LIGHT = vec3(0.768, 0.434, 0.184);
const vec3 PEBBLE_DARK = vec3(0.423, 0.175, 0.056);
const vec3 CEILING_DARK = vec3(0.156, 0.060, 0.024);
const vec3 CEILING_LIGHT = vec3(0.205, 0.080, 0.033);
const vec3 TAMPED_DARK = vec3(0.462, 0.198, 0.065);
const vec3 TAMPED_LIGHT = vec3(0.552, 0.254, 0.089);
const vec3 LUMP_DARK = vec3(0.597, 0.275, 0.093);
const vec3 LUMP_MIDDLE = vec3(0.658, 0.314, 0.109);
const vec3 LUMP_LIGHT = vec3(0.716, 0.371, 0.136);
const vec3 GRASS = vec3(0.262, 0.521, 0.063);
const vec3 GRASS_LIGHT = vec3(0.332, 0.597, 0.080);
const vec3 GRASS_DARK = vec3(0.205, 0.456, 0.053);
const vec3 GRASS_OVAL_LIGHT = vec3(0.407, 0.672, 0.107);
const vec3 GRASS_OVAL_DARK = vec3(0.168, 0.402, 0.045);
const vec3 TURF_LIGHT = vec3(0.202, 0.451, 0.054);
const vec3 TURF_DARK = vec3(0.138, 0.371, 0.041);
const vec3 TURF_EDGE = vec3(0.076, 0.254, 0.028);

const vec3 CAVE_GLOW = vec3(0.40, 0.29, 0.20);

uniform vec3 shade : source_color = vec3(0.78, 0.72, 0.66);
uniform sampler2D blotches : repeat_enable, filter_linear_mipmap;
uniform sampler2D dabs : repeat_enable, filter_linear_mipmap, hint_default_black;

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = NORMAL;
}

// Мазок размером size метров. pixel - сколько метров земли в одной точке экрана.
vec4 dab_at(vec2 place, float size, float pixel) {
	float side = size * DABS_ACROSS;
	return textureLod(dabs, place / side, log2(pixel * DAB_SIDE / side));
}

// Путь до середины мазка в метрах. Как он записан - в core/look/dab_texture.hpp.
vec2 dab_shift(vec4 dab, float size) {
	return (dab.rg * 255.0 - 128.0) / 1024.0 * size * DABS_ACROSS;
}

// Редкий овал, целиком внутри своей клетки: соседние проверять не нужно, края всегда чистые.
// Знак ответа - светлый или тёмный, величина - насколько точка внутри.
float oval_at(vec2 place, float size, float share, float pixel) {
	vec2 cell = floor(place / size);
	vec3 mixed = fract(vec3(cell.xyx) * vec3(0.1031, 0.1030, 0.0973));
	mixed += dot(mixed, mixed.yxz + 33.33);
	vec3 chance = fract((mixed.xxy + mixed.yzz) * mixed.zyx);
	if (chance.x > share) {
		return 0.0;
	}
	float turn = chance.y * 3.14159;
	vec2 across = vec2(cos(turn), sin(turn));
	vec2 from_centre = place / size - cell - 0.5 - (chance.yz - 0.5) * 0.24;
	vec2 along = vec2(dot(from_centre, across), dot(from_centre, vec2(-across.y, across.x)) * 1.5);
	float radius = 0.22 + 0.15 * chance.z;
	float soft = pixel / size + 0.01;
	float inside = 1.0 - smoothstep(radius - soft, radius + soft, length(along));
	return chance.x > share * 0.5 ? inside : -inside;
}

float blotch_at(vec2 place, float scale, float pixel) {
	return textureLod(blotches, place * scale, log2(pixel * BLOTCH_SIDE * scale)).r;
}

// Трава того же рисунка, что и земля: ровный цвет, крупные мягкие пятна и редкие овалы. Вдали
// остаётся только ровный цвет: мелочь на склонах сливалась бы в полосы.
vec3 grass_colour(vec3 position, float pixel, float distance_to_eye) {
	float detail = 1.0 - smoothstep(PATCH_FADE_START, PATCH_FADE_END, distance_to_eye);
	vec3 colour = mix(GRASS, GRASS_LIGHT, smoothstep(-4.0, 7.0, position.y - 40.0) * 0.6);
	if (detail > 0.0) {
		// Сглаженная копия шума: у пятен округлые края.
		float patches = textureLod(blotches, position.xz * PATCH_SCALE, 2.0).r;
		float edge = 0.008 + pixel * 0.12;
		colour = mix(colour, GRASS_LIGHT, smoothstep(0.58 - edge, 0.58 + edge, patches) * detail);
		colour = mix(colour, GRASS_DARK, smoothstep(0.42 + edge, 0.42 - edge, patches) * detail);
	}
	float near = 1.0 - smoothstep(OVAL_FADE_START, OVAL_FADE_END, distance_to_eye);
	if (near > 0.0) {
		float oval = oval_at(position.xz, GRASS_OVAL, 0.28, pixel) * near * 0.75;
		colour = mix(colour, GRASS_OVAL_LIGHT, max(oval, 0.0));
		colour = mix(colour, GRASS_OVAL_DARK, max(-oval, 0.0));
	}
	return colour;
}

// Плотная земля: стены слоями, пол светлый, свод тёмный. Верх и низ видно сразу.
vec3 soil_colour(vec3 position, vec3 normal, vec2 wall, float seam, float pixel) {
	float ground = smoothstep(0.45, 0.8, normal.y);
	float ceiling = smoothstep(-0.25, -0.7, normal.y);
	vec3 colour = vec3(0.0);
	if (ground < 1.0) {
		float layer = position.y + 0.09 * sin((position.x + position.z) * 1.2)
				+ 0.06 * sin(position.x * 2.6 - position.z * 2.1 + 1.0);
		float band = sin(layer * 5.2);
		colour = mix(WALL_DARK, WALL_MIDDLE, smoothstep(-0.12, 0.12, band));
		colour = mix(colour, WALL_LIGHT, smoothstep(0.78, 0.86, band) * 0.7);
		float fleck = oval_at(wall * vec2(1.0, 1.3), FLECK, 0.3, pixel);
		float shown = seam * (1.0 - ceiling) * 0.8;
		colour = mix(colour, FLECK_LIGHT, max(fleck, 0.0) * shown);
		colour = mix(colour, FLECK_DARK, max(-fleck, 0.0) * shown);
		float patches = dab_at(position.xz, FLOOR_DAB, pixel).b;
		colour = mix(colour, mix(CEILING_DARK, CEILING_LIGHT, smoothstep(0.4, 0.6, patches)), ceiling * 0.85);
	}
	if (ground > 0.0) {
		float patches = dab_at(position.xz, FLOOR_DAB, pixel).b;
		vec3 path = mix(FLOOR_DARK, FLOOR_LIGHT, smoothstep(0.35, 0.65, patches));
		float fleck = oval_at(position.zx, FLOOR_FLECK, 0.35, pixel);
		path = mix(path, PEBBLE_LIGHT, max(fleck, 0.0) * 0.8);
		path = mix(path, PEBBLE_DARK, max(-fleck, 0.0) * 0.8);
		colour = mix(colour, path, ground);
	}
	return colour;
}

void fragment() {
	float depth = COLOR.r * DEEPEST;
	float loose = smoothstep(0.17, 0.23, COLOR.g);
	float made = smoothstep(0.17, 0.23, COLOR.b);
	vec3 position = world_position;
	vec3 normal = normalize(world_normal);
	vec3 facing = abs(normal);
	float pixel = max(length(dFdx(position)), length(dFdy(position)));
	// На стенах рисунок ложится по высоте, иначе он растянулся бы полосами.
	vec2 wall = facing.x > facing.z ? position.zy : position.xy;
	float seam = smoothstep(0.0, 0.12, abs(facing.x - facing.z));

	// Дёрн - слой по высоте, снизу он свисает фестонами. На дне неглубокой ямы его нет.
	float turf = TURF + TURF_LOBES * dab_at(position.xz, LOBE, pixel).a;
	turf = mix(turf, 0.14, smoothstep(0.88, 0.97, normal.y));
	float grass = (1.0 - smoothstep(turf - 0.012, turf + 0.012, depth))
			* (1.0 - max(loose, made));

	vec3 colour = vec3(0.0);
	if (grass > 0.0) {
		float side = smoothstep(0.05, 0.22, depth) * (1.0 - smoothstep(0.7, 0.9, normal.y));
		colour = grass_colour(position, pixel, length(VERTEX));
		if (side > 0.0) {
			// Срез темнее верха, у нижнего края темнее всего.
			float tuft = dab_at(wall, LARGE_DAB, pixel).b;
			vec3 cut = mix(TURF_DARK, TURF_LIGHT, smoothstep(0.48, 0.52, tuft));
			cut = mix(cut, TURF_EDGE, smoothstep(turf - 0.16, turf, depth) * 0.7);
			colour = mix(colour, cut, side);
		}
	}
	if (grass < 1.0) {
		vec3 soil = vec3(0.0);
		if (loose < 1.0) {
			soil = soil_colour(position, normal, wall, seam, pixel);
			// Под свисающим дёрном тень.
			soil *= mix(0.58, 1.0, smoothstep(0.0, 0.16, depth - turf + made));
			if (made > 0.0) {
				float tint = dab_at(position.xz, TAMPED_DAB, pixel).b;
				vec3 tamped = mix(TAMPED_DARK, TAMPED_LIGHT, tint);
				soil = mix(soil, tamped, made * smoothstep(0.4, 0.7, normal.y));
			}
		}
		if (loose > 0.0) {
			// Каждый мазок - ком: свой оттенок и своя округлость.
			vec4 lump = dab_at(position.xz, LUMP, pixel);
			vec3 crumbs = mix(LUMP_DARK, LUMP_MIDDLE, smoothstep(0.28, 0.32, lump.b));
			crumbs = mix(crumbs, LUMP_LIGHT, smoothstep(0.68, 0.72, lump.b));
			soil = mix(soil, crumbs, loose);
			vec2 slope = dab_shift(lump, LUMP) / LUMP;
			normal = normalize(normal - vec3(slope.x, 0.0, slope.y) * 0.42 * loose);
			NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
		}
		// Земля сама отражает тёплый свет: в пещере видно, где пол, стены и свод.
		EMISSION = soil * CAVE_GLOW * smoothstep(0.3, 1.6, depth) * (1.0 - grass);
		colour = mix(soil, colour, grass);
	}
	ALBEDO = colour;
}

void light() {
	// Холмы пологие, обычный свет на них почти не виден. Растягиваем разницу освещения и красим
	// тень тёплым, а не чёрным.
	float facing = smoothstep(0.34, 0.8, dot(NORMAL, LIGHT));
	DIFFUSE_LIGHT += mix(shade * 0.45, vec3(1.0), facing) * LIGHT_COLOR * ATTENUATION / PI;
}
