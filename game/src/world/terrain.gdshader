shader_type spatial;
render_mode specular_disabled, ambient_light_disabled;
#include "toon.gdshaderinc"
// Земля рисованными текстурами: трава, стенка ямы, пол и рыхлая земля. Какая где - решает глубина
// под нетронутой поверхностью и покрытие, которые ядро кладёт в цвет вершин.

const float DEEPEST = 4.0;
/// До этой глубины видна трава: ниже край закрыт свисающим дёрном.
const float TURF = 0.17;
const vec3 GRASS_DIM = vec3(0.50, 0.66, 0.42);
const vec3 SOIL_DIM = vec3(0.82, 0.72, 0.65);
const vec3 CAVE = vec3(0.235, 0.185, 0.155);

uniform sampler2D grass_paint : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D wall_paint : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D floor_paint : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D heap_paint : source_color, repeat_enable, filter_linear_mipmap;

varying vec3 place;
varying vec3 face;
varying float soil_share;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = NORMAL;
}

void fragment() {
	float depth = COLOR.r * DEEPEST;
	float cover = max(COLOR.g, COLOR.b);
	float loose = smoothstep(0.20, 0.26, cover);
	vec3 n = normalize(face);
	float grass = (1.0 - smoothstep(TURF - 0.01, TURF + 0.01, depth)) * (1.0 - loose);

	vec3 colour = vec3(0.0);
	if (grass > 0.0) {
		vec3 near = texture(grass_paint, place.xz * vec2(0.115, 0.23)).rgb;
		vec3 wide = texture(grass_paint, place.zx * vec2(0.031, 0.019) + 0.37).rgb;
		colour = mix(near, wide, 0.45);
		// Мягкая тень у подошвы кучи.
		colour *= 1.0 - 0.30 * smoothstep(0.01, 0.20, cover);
	}
	if (grass < 1.0) {
		vec3 facing = abs(n);
		vec3 soil = vec3(0.0);
		float level = smoothstep(0.62, 0.74, n.y);
		if (loose < 1.0) {
			// Стенку красим с двух сторон, на поворотах картинки плавно сменяют друг друга.
			float side = smoothstep(-0.22, 0.22, facing.x - facing.z);
			vec3 along_x = texture(wall_paint, vec2(place.x, -place.y * 1.12) * 0.28).rgb;
			vec3 along_z = texture(wall_paint, vec2(place.z, -place.y * 1.12) * 0.28).rgb;
			vec3 wall = mix(along_x, along_z, side);
			vec3 path = texture(floor_paint, place.xz * 0.36).rgb;
			// На своде слои ложатся поперёк хода, иначе картинка тянется полосами.
			float ceiling = smoothstep(0.45, 0.75, -n.y);
			wall = mix(wall, texture(wall_paint, place.xz * 0.28).rgb, ceiling);
			soil = mix(wall, path, level);
			// Тёмная черта, где стенка встаёт на пол.
			float bend = fwidth(n.y);
			float crease = (1.0 - smoothstep(0.7, 1.9, abs(n.y - 0.68) / max(bend, 0.0001)))
					* smoothstep(0.004, 0.02, bend);
			soil = mix(soil, INK, crease * 0.55);
			// Под дёрном темнее.
			float under = (1.0 - smoothstep(0.42, 0.95, depth)) * (1.0 - level);
			soil *= 1.0 - 0.30 * under;
		}
		if (loose > 0.0) {
			vec2 flat_place = place.xz * 0.12 + vec2(place.y * 0.07, -place.y * 0.05);
			vec3 heap = texture(heap_paint, flat_place, 0.8).rgb;
			vec3 calm = textureLod(heap_paint, place.zx * 0.043, 3.5).rgb;
			heap = mix(heap, calm, 0.35);
			heap = mix(heap, INK, edge_line(normalize(NORMAL), VIEW, 2.8) * 0.85);
			soil = mix(soil, heap, loose);
		}
		// Вглубь хода света меньше.
		float sky = smoothstep(0.03, 0.62, COLOR.a);
		soil *= mix(CAVE, vec3(1.0), sky);
		colour = mix(soil, colour, grass);
	}
	soil_share = 1.0 - grass;
	ALBEDO = colour;
}

void light() {
	float raw = dot(NORMAL, LIGHT);
	DIFFUSE_LIGHT += toon_light(raw, ATTENUATION, mix(GRASS_DIM, SOIL_DIM, soil_share))
			* LIGHT_COLOR / PI;
}
