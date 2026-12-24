shader_type spatial;
// Земля рядом с игроком: рисованные слои, где что - в вершинах.
// COLOR - оттенок породы (0,5 - как нарисовано), COLOR.a - глубина под дёрном, 1 = 4 м. CUSTOM0 - оттенок травы.
// UV: трава, твёрдость (больше 1 - рудная жила, 2 - светящийся кристалл). UV2: песок (2 - снег), насыпь.
render_mode unshaded, fog_disabled, cull_back;
#include "toon.gdshaderinc"

uniform sampler2DArray ground : repeat_enable, filter_linear_mipmap; // слои - tools/art/ground.py
uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;
uniform sampler2D shade_map : repeat_disable, filter_linear; // тени: вид на всё, что её бросает, со стороны солнца
global uniform vec4 shade_x; // место в мире -> место на картинке теней
global uniform vec4 shade_y;

const float TILE = 0.34; // картинок на метр

varying vec3 place;
varying vec3 face;
varying vec3 turf;
varying vec4 shade; // xy - место на картинке теней, z - туман, w - к солнцу или от него
varying vec4 near; // x - уровень картинки, y - толщина канта в точках, z - сила канта, w - большие пятна

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = NORMAL;
	turf = CUSTOM0.rgb * 2.0;
	vec3 look = CAMERA_POSITION_WORLD - place;
	float dist = length(look);
	shade = vec4(dot(place, shade_x.xyz) + shade_x.w, dot(place, shade_y.xyz) + shade_y.w, fog_at(dist), dot(NORMAL, sun_dir.xyz) * 3.0 + 0.1);
	// Уровень картинки считаем сами: на стыке слоёв у движка он скачет, и по краю бежит кайма.
	float step_m = dot_size(dist, abs(dot(look, NORMAL)) / dist, PROJECTION_MATRIX[1][1], VIEWPORT_SIZE.y);
	near = vec4(log2(step_m * (TILE * 1024.0)), 0.009 / max(step_m, 0.0005), clamp(1.6 - dist * 0.03, 0.0, 1.0), textureLod(noise_map, place.xz * 0.013, 0.0).r - 0.5);
}

void fragment() {
	vec2 nz = texture(noise_map, place.xz * 0.11 + place.y * 0.07).rg - 0.5;
	float lod = near.x;
	// Снег рядом с травой: в сумме их больше единицы, у песка такого не бывает. Край снега рваный, а не по сетке.
	bool melt = UV.x + UV2.x > 1.06;
	float g = UV.x + nz.x * (melt ? 0.95 : 0.10);
	float px = max(fwidth(g), 0.0001);
	float grass = clamp((g - 0.5) / px + 0.5, 0.0, 1.0);
	float snowy = snow_lies(season_b.x, nz.y * 0.7 + near.w * 0.6 + min(face.y * 2.0 - 1.45 + nz.x * 0.4, 0.0) * 3.0, max(fwidth(nz.y) * 1.4, 0.03));
	bool cap = UV.y < 1.01 && UV.y + UV2.x > 1.06; // снег на скале
	vec3 white = snowy > 0.0 || melt || cap || UV2.x > 1.3 ? snow_look(ground, place.xz * TILE, lod, near.w, shade.w) : vec3(1.0);
	vec3 c = vec3(0.0);
	vec3 emit = vec3(0.0);
	if (grass > 0.0) {
		c = textureLod(ground, vec3(place.xz * TILE, 0.0), lod).rgb * turf * (1.0 + near.w * 0.45);
		if (season_a.w > 0.01) c = mix(c, vec3(1.10, 0.88, 0.42) * dot(c, vec3(0.38, 0.55, 0.17)), season_a.w * 0.70);
		if (season_b.x > 0.01) c = mix(c, white, snowy);
	}
	if (grass < 1.0) {
		// Что здесь вместо травы: чего больше среди остального.
		float rest = max(1.0 - UV.x, 0.05) * 0.5;
		bool rock = cap ? UV.y + nz.x * 0.95 > 0.5 : UV.y + nz.y * 0.16 > rest;
		bool sand = melt || cap || UV2.x + nz.y * 0.18 + 0.6 * step(0.05, UV2.x) * step(COLOR.a, 0.03) > rest;
		bool heap = UV2.y + nz.y * 0.10 > rest;
		bool top = face.y + nz.y * 0.16 > 0.62;
		float layer = rock ? 4.0 : sand ? 5.0 : heap ? 3.0 : top ? 1.0 : 2.0;
		vec2 uv = place.xz;
		if (face.y < 0.62) uv = abs(face.x) + nz.x * 0.35 > abs(face.z) ? vec2(place.z, -place.y) : vec2(place.x, -place.y);
		vec3 q = textureLod(ground, vec3(uv * TILE, layer), lod).rgb;
		vec3 tint = heap && !rock && !sand || (melt || cap) && !rock ? vec3(1.0) : COLOR.rgb * 2.0;
		if (rock && UV.y > 1.01) {
			// Жила: от сглаженного цвета вершин отнимаем камень - остаётся чистая краска с ясным краем.
			float vein = clamp((UV.y - 1.0) * 2.5, 0.0, 1.0) * step(UV.y, 1.5);
			float ore = vein + nz.x * 0.9 - 0.40;
			vec3 pure = clamp(vec3(1.0) + (tint - 1.0) / max(vein, 0.40), 0.0, 2.6);
			// Сама руда сидит кусками, а порода вокруг лишь чуть подкрашена ею.
			tint = vein > 0.04 ? mix(vec3(1.0), pure, 0.16 * clamp(ore / max(fwidth(ore), 0.0001) + 0.5, 0.0, 1.0)) : tint;
		} else if (sand && !rock) {
			if (melt || cap || UV2.x > 1.3) q = white;
		} else if (!rock) {
			// Глубже - темнее: дно ямы уходит в тень.
			q *= mix(vec3(1.0), vec3(0.56, 0.49, 0.62), clamp(COLOR.a * 1.5 - 0.12, 0.0, 1.0));
		}
		q *= tint;
		// Сторона от солнца - вторым тоном.
		float lit = clamp(shade.w, 0.0, 1.0);
		if (rock) {
			// Скала гранёная, как валуны: у каждого треугольника свой тон.
			vec3 flat_n = mat3(INV_VIEW_MATRIX) * normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
			lit = clamp(dot(flat_n, sun_dir.xyz) * 0.75 + flat_n.y * 0.35 + 0.22, 0.0, 1.0);
			lit = mix(lit, floor(lit * 4.0 + 0.5) * 0.25, 0.6);
		}
		q *= mix(rock ? vec3(0.66, 0.62, 0.76) : vec3(0.80, 0.76, 0.86), vec3(1.04), lit);
		// Дёрн свисает в яму короткой бахромой, у кучи его нет: там просто земля.
		if (!heap && !melt && UV.x > 0.0) {
			float hang = (face.y > 0.62 ? 0.07 : 0.17) * clamp(1.6 - UV2.y * 5.0, 0.0, 1.0) * clamp(UV.x * 12.0, 0.0, 1.0) * clamp(1.5 - UV2.x * 5.0, 0.0, 1.0);
			float lip = clamp((g - 0.5 + hang) / px + 0.5, 0.0, 1.0);
			q = mix(q, vec3(0.330, 0.435, 0.235) * mix(vec3(1.0), turf, 0.6), lip * step(0.01, hang));
		}
		if (season_b.x > 0.01) q = mix(q, white, snowy * clamp(UV2.x + UV.x + 0.1, 0.0, 1.0));
		if (UV.y > 1.5) emit = lin(q) * 0.9;
		c = mix(q, c, grass);
	}
	// Кант: тонкий мазок по краю травы, где толще, где тоньше.
	float w = 0.95 + nz.y + near.y - abs(g - 0.5) / px;
	if (w > 0.0 && !melt && UV.x > 0.02 && UV.x < 0.995) c *= mix(vec3(1.0), vec3(0.60, 0.46, 0.40), min(w, 1.0) * (1.0 - snowy) * near.z);
	// Под водой по дну бегут светлые прожилки.
	if (place.y < -0.15 && COLOR.a < 0.02) {
		float a = texture(noise_map, place.xz * 0.27 + vec2(TIME * 0.018, TIME * 0.011)).g;
		float b = texture(noise_map, place.xz * 0.22 - vec2(TIME * 0.014, -TIME * 0.016)).g;
		c += vec3(0.11, 0.125, 0.085) * clamp(1.0 - abs(a - b) * 16.0, 0.0, 1.0) * clamp(-place.y * 1.2, 0.0, 1.0);
	}
	float sun = sun_at(shade_map, shade.xy, place.y, 0.1);
	vec3 glow = vec3(0.0);
	if (amb_light.w > 0.5) glow = fires(place);
	ALBEDO = shine(c, sun, glow, shade.z) + emit;
}
