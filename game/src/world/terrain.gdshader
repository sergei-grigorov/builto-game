shader_type spatial;
render_mode specular_disabled;

// Трава мазками двух оттенков, как в мультяшных паках. Пятна берутся из одной текстуры шума
// в разном масштабе: на телефоне это дешевле, чем считать шум в каждой точке.

uniform vec3 grass_dark : source_color = vec3(0.514, 0.71, 0.267);
uniform vec3 grass_light : source_color = vec3(0.588, 0.765, 0.302);
uniform vec3 grass_patch : source_color = vec3(0.745, 0.808, 0.404);
uniform vec3 shade : source_color = vec3(0.78, 0.72, 0.66);
uniform sampler2D blotches : repeat_enable, filter_linear_mipmap;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float broad = texture(blotches, world_position.xz * 0.013).r;
	float fine = texture(blotches, world_position.zx * 0.047 + 0.31).r;
	float mottle = broad * 0.6 + fine * 0.4;
	vec3 grass = mix(grass_dark, grass_light, smoothstep(0.46, 0.54, mottle));
	float patches = smoothstep(0.6, 0.65, fine * 0.7 + (1.0 - broad) * 0.3);
	ALBEDO = mix(grass, grass_patch, patches * 0.4);
}

void light() {
	// Холмы пологие, обычный свет на них почти не виден. Растягиваем разницу освещения и красим
	// тень тёплым, а не чёрным.
	float facing = smoothstep(0.34, 0.8, dot(NORMAL, LIGHT));
	DIFFUSE_LIGHT += mix(shade * 0.45, vec3(1.0), facing) * LIGHT_COLOR * ATTENUATION / PI;
}
