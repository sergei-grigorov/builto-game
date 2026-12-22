shader_type spatial;
render_mode specular_disabled;

// Трава мазками двух оттенков, под ней плотная и рыхлая земля. Пятна берутся из одной текстуры
// шума в разном масштабе: на телефоне это дешевле, чем считать шум в каждой точке.
//
// Цвет вершины приходит из ядра: красный - глубина под нетронутой землёй, до 4 метров,
// зелёный - доля рыхлой земли.

const float DEEPEST = 4.0;

uniform vec3 grass_dark : source_color = vec3(0.514, 0.71, 0.267);
uniform vec3 grass_light : source_color = vec3(0.588, 0.765, 0.302);
uniform vec3 grass_patch : source_color = vec3(0.745, 0.808, 0.404);
uniform vec3 turf_edge : source_color = vec3(0.392, 0.596, 0.227);
uniform vec3 soil_dark : source_color = vec3(0.541, 0.325, 0.188);
uniform vec3 soil_light : source_color = vec3(0.71, 0.447, 0.263);
uniform vec3 soil_fleck : source_color = vec3(0.843, 0.627, 0.392);
uniform vec3 loose_dark : source_color = vec3(0.843, 0.6, 0.357);
uniform vec3 loose_light : source_color = vec3(0.933, 0.737, 0.486);
uniform vec3 shade : source_color = vec3(0.78, 0.72, 0.66);
uniform sampler2D blotches : repeat_enable, filter_linear_mipmap;

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = NORMAL;
}

vec3 grass_colour(vec2 place) {
	float broad = texture(blotches, place * 0.013).r;
	float fine = texture(blotches, place.yx * 0.047 + 0.31).r;
	float mottle = broad * 0.6 + fine * 0.4;
	vec3 grass = mix(grass_dark, grass_light, smoothstep(0.46, 0.54, mottle));
	float patches = smoothstep(0.6, 0.65, fine * 0.7 + (1.0 - broad) * 0.3);
	return mix(grass, grass_patch, patches * 0.4);
}

void fragment() {
	float depth = COLOR.r * DEEPEST;
	float loose = COLOR.g;
	vec2 place = world_position.xz;

	// Дёрн свисает через край ямы волнами: его толщина меняется вдоль края.
	float along = place.x * 0.92 + place.y * 0.8;
	float waves = sqrt(abs(sin(along * 2.6 + sin(along * 1.1) * 0.9)));
	float turf = 0.16 + 0.24 * waves;
	float grass_share = (1.0 - smoothstep(turf - 0.03, turf + 0.03, depth))
			* (1.0 - smoothstep(0.25, 0.4, loose));

	vec3 colour = vec3(0.0);
	if (grass_share > 0.0) {
		vec3 grass = grass_colour(place);
		colour = mix(grass, turf_edge, smoothstep(turf * 0.35, turf, depth) * 0.8);
	}
	if (grass_share < 1.0) {
		// На стенах рисунок ложится по высоте, иначе он растянулся бы полосами.
		vec3 facing = abs(world_normal);
		vec2 wall = facing.x > facing.z ? world_position.zy : world_position.xy;
		vec2 soil_place = facing.y > 0.65 ? place : wall;
		float lumps = texture(blotches, soil_place * 0.11).r;
		float grains = texture(blotches, soil_place.yx * 0.33 + 0.57).r;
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
