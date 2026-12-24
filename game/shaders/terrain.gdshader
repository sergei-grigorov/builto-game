shader_type spatial;
// Земля рядом с игроком: рисованные слои, где что - в вершинах.
// COLOR - оттенок породы (0,5 - как нарисовано), COLOR.a - глубина под дёрном, 1 = 4 м. CUSTOM0 - оттенок травы, CUSTOM0.a - земля нетронутая. CUSTOM1.x у мелкой сетки - складка у стены дома.
// UV: трава, твёрдость (больше 1 - рудная жила, 2 - светящийся кристалл). UV2: песок (2 - снег), насыпь (меньше 0 - вечный снег поверх дёрна).
render_mode unshaded, fog_disabled, cull_back;
#include "toon.gdshaderinc"

uniform sampler2DArray ground : repeat_enable, filter_linear_mipmap; // слои - tools/art/ground.py
uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;
uniform sampler2D lumps : repeat_enable, filter_linear_mipmap; // пухлые валуны: x, y - наклон, z - насколько точка открыта
uniform sampler2D shade_map : repeat_disable, filter_linear; // тени: вид на всё, что её бросает, со стороны солнца
uniform sampler2D lawn_map : repeat_enable, filter_linear; // карта дёрна вокруг игрока - Lawn; x - трава, y - высота уступа (0 - карты нет, 0,5 - ровно, 1 - полный)
uniform float fine = 0.0; // 1 - мелкая сетка земли у ног (Bumps), 0 - сама земля
global uniform float rock_near; // до скольких метров камни подняты; 0 - нигде
global uniform vec4 shade_x; // место в мире -> место на картинке теней
global uniform vec4 shade_y;

const float TILE = 0.34; // картинок на метр
const float LEDGE = 0.20; // на сколько дёрн выше голой земли, метров
const float ROUND = 0.26; // ширина скруглённого края дёрна
const float REACH = 1.2; // метров в единице карты дёрна
const float STONE = 2.6; // метров в карте валунов
const float RISE = 0.17; // от щели до макушки валуна, метров
const float SINK = 0.115; // насколько щель ниже ровной земли
const float LOOSE = 0.12; // то же для бугров дороги и песка
const float CLOD = 0.17; // и для комьев и наплывов на откосе
const vec3 LAWN = vec3(1.0);
const vec3 LOAM = vec3(1.32, 1.25, 1.17);

varying vec3 place;
varying vec3 face;
varying vec4 turf; // оттенок травы, w - земля нетронутая
varying vec3 dim; // свет неба и отсвет
varying vec3 beam; // солнце по форме земли
varying vec4 shade; // xy - место на картинке теней, z - туман, w - к солнцу или от него
varying float nook; // насколько близко складка у стены дома: в ней тень
varying vec4 near; // x - уровень картинки, y - верить ли карте дёрна, z - насколько видна кромка дёрна, w - большие пятна

/// Высота карты валунов со всех трёх сторон: at - место, n - куда смотрит земля, size - метров в карте.
float pile(vec3 at, vec3 n, float size, float lod) {
	vec3 w = pow(abs(n), vec3(5.0));
	w /= w.x + w.y + w.z;
	float h = w.y > 0.02 ? w.y * textureLod(lumps, at.xz / size, lod).a : 0.0;
	if (w.x > 0.02) h += w.x * textureLod(lumps, vec2(at.z, -at.y) / size, lod).a;
	if (w.z > 0.02) h += w.z * textureLod(lumps, vec2(at.x, -at.y) / size + 0.37, lod).a;
	return h;
}

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = NORMAL;
	dim = fill_at(NORMAL, 1.0);
	beam = beam_at(NORMAL);
	turf = CUSTOM0 * vec4(1.84, 2.16, 1.90, 1.0); // дёрн чуть свежее, чем в ядре
	vec3 look = CAMERA_POSITION_WORLD - place;
	float dist = length(look);
	shade = vec4(dot(place, shade_x.xyz) + shade_x.w, dot(place, shade_y.xyz) + shade_y.w, fog_at(dist), dot(NORMAL, sun_dir.xyz) * 3.0 + 0.1);
	// Земля у ног поднята по-настоящему: мелкую сетку ведёт карта валунов, а саму землю под ней опускаем.
	float close = rock_near > 1.0 ? st(rock_near, rock_near * 0.72, dist) : 0.0;
	nook = 0.0;
	if (close > 0.001) {
		float hard = st(0.34, 0.66, UV.y) * st(0.66, 0.36, UV.x);
		float loose = (1.0 - st(0.34, 0.66, UV.y)) * st(0.70, 0.40, UV.x);
		// На откосе и в яме бугры со всех сторон, на ровном - только вверх. Те же доли, что в рисунке ниже.
		float bank = clamp(max(st(0.80, 0.55, NORMAL.y) * st(0.4, 0.9, turf.w), st(0.6, 0.3, turf.w) * st(0.0, 0.03, COLOR.a)) * 3.0, 0.0, 1.0);
		if (fine > 0.5) {
			float up = 0.012;
			if (hard > 0.001) up += (mix(0.0, RISE, (pile(place, NORMAL, STONE, 3.0) - 0.1) / 0.9) - SINK) * hard;
			float h = textureLod(lumps, (place.xz * 1.15 + 3.7) / 3.3, 3.6).a;
			if (loose > 0.001) {
				up += (h - 0.90) * LOOSE * loose * (1.0 - bank);
				if (bank > 0.01) up += (pile(place, NORMAL, turf.w < 0.5 ? 3.6 : 5.2, 3.4) - 0.90) * CLOD * loose * bank;
			}
			VERTEX += NORMAL * up * close * (1.0 - 0.7 * CUSTOM1.x);
			nook = CUSTOM1.x * close;
		} else {
			VERTEX -= NORMAL * (hard * (SINK + 0.05) + loose * mix(LOOSE, CLOD, bank)) * close;
		}
	}
	// Уровень картинки считаем сами: на стыке слоёв у движка он скачет, и по краю бежит кайма.
	float step_m = dot_size(dist, abs(dot(look, NORMAL)) / dist, PROJECTION_MATRIX[1][1], VIEWPORT_SIZE.y);
	near = vec4(log2(step_m * (TILE * 1024.0)), clamp((44.0 - length(look.xz)) * 0.12, 0.0, 1.0), clamp(1.6 - dist * 0.025, 0.0, 1.0), textureLod(noise_map, place.xz * 0.013, 0.0).r - 0.5);
}

void fragment() {
	// Края пород и пятна - плавные волны, без зазубрин: всё будто вылеплено.
	vec2 nz = textureLod(noise_map, place.xz * 0.055 + place.y * 0.035, 3.0).rg - 0.5;
	float lod = max(near.x, 5.2); // от рисунка берём только мягкие пятна
	// Снег рядом с травой: в сумме их больше единицы, у песка такого не бывает. Край снега рваный, а не по сетке.
	bool melt = UV.x + UV2.x > 1.06;
	float g = UV.x + nz.x * (melt ? 0.95 : 0.12);
	if (turf.w < 0.5) g -= st(0.62, 0.50, face.y); // на стенках ямы трава не растёт
	float px = max(fwidth(g), 0.0001);
	// Дёрн - круглая подушка выше голой земли. Луч от глаз идёт сквозь слой, где она лежит, и мы ищем, где он в неё
	// упрётся: сверху, в круглый бок или мимо, в землю. Сетку земли для этого не ломаем.
	vec3 out_n = face;
	vec2 top_at = place.xz;
	float puff = 0.0; // насколько близко круглый край
	float knob = 0.0; // каменная стена из валунов
	float knob_ao = 1.0;
	float low = 1.0; // высота на боку: у земли 0
	float ledge_shade = 1.0;
	float round_in = near.y;
	if (round_in > 0.0 && !melt && face.y > (COLOR.a < 0.02 ? 0.25 : 0.55)) {
		vec2 here = textureLod(lawn_map, place.xz / 128.0, 0.0).rg;
		round_in *= clamp(here.y * 4.0 - 1.0, 0.0, 1.0) * step(COLOR.a, 0.16); // под землёй своя трава не растёт
		if (round_in > 0.02) {
			vec3 ray = place - CAMERA_POSITION_WORLD;
			float tall = LEDGE * round_in * clamp(here.y * 2.0 - 1.0, 0.0, 1.0);
			vec2 lean = -ray.xz / max(-ray.y, 0.25 * length(ray.xz));
			float top = textureLod(lawn_map, (place.xz + lean * tall) / 128.0, 0.0).r;
			float full = 0.5 + ROUND / REACH;
			float m = here.x;
			if (tall < 0.012) {
				m = here.x;
			} else if (min(here.x, top) < full && max(here.x, top) > 0.5) {
				m = 0.0;
				float h_was = tall;
				for (int i = 0; i < 7; i++) {
					float h = tall * (1.0 - float(i) / 6.0);
					float q = textureLod(lawn_map, (place.xz + lean * h) / 128.0, 0.0).r;
					float e = clamp((q - 0.5) * REACH / ROUND, 0.0, 1.0);
					float over = h - tall * sqrt(e * (2.0 - e));
					if (over <= 0.0 && q > 0.5) {
						// Два уточнения пополам: иначе бок идёт ступеньками.
						for (int k = 0; k < 3; k++) {
							float mid = 0.5 * (h + h_was);
							float b = textureLod(lawn_map, (place.xz + lean * mid) / 128.0, 0.0).r;
							float be = clamp((b - 0.5) * REACH / ROUND, 0.0, 1.0);
							if (mid <= tall * sqrt(be * (2.0 - be))) h = mid; else h_was = mid;
						}
						top_at = place.xz + lean * h;
						m = 1.0;
						low = h / tall;
						break;
					}
					h_was = h;
				}
				if (m > 0.5) {
					vec4 s = vec4(textureLod(lawn_map, (top_at + vec2(0.25, 0.0)) / 128.0, 0.0).r, textureLod(lawn_map, (top_at - vec2(0.25, 0.0)) / 128.0, 0.0).r,
						textureLod(lawn_map, (top_at + vec2(0.0, 0.25)) / 128.0, 0.0).r, textureLod(lawn_map, (top_at - vec2(0.0, 0.25)) / 128.0, 0.0).r);
					vec2 off = vec2(s.y - s.x, s.w - s.z);
					float e = 1.0 - sqrt(max(1.0 - low * low, 0.0));
					puff = 1.0 - e;
					out_n = normalize(face * (0.12 + e) + vec3(off.x, 0.0, off.y) / max(length(off), 0.001) * puff);
				}
			}
			float mapped = m > 0.5 ? 1.0 : 0.5 - max(0.5 - here.x, 0.02);
			// Тень дёрна на земле рядом: мягкая вокруг и гуще со стороны от солнца.
			if (m <= 0.5) {
				float cast = textureLod(lawn_map, (place.xz + sun_dir.xz / max(sun_dir.y, 0.3) * tall * 0.75) / 128.0, 0.0).r;
				ledge_shade = 1.0 - (0.42 * st(0.44, 0.58, cast) + 0.22 * st(0.34, 0.5, here.x)) * tall / LEDGE;
			}
			g = round_in > 0.5 ? mapped : g;
			px = round_in > 0.5 ? 0.0001 : px;
		}
	}
	float grass = clamp((g - 0.5) / px + 0.5, 0.0, 1.0);
	float snowy = snow_lies(max(season_b.x, -UV2.y), nz.y * 0.7 + near.w * 0.6 + min(face.y * 2.0 - 1.45 + nz.x * 0.4, 0.0) * 3.0 * (1.0 - clamp(-UV2.y * 12.0, 0.0, 1.0)), max(fwidth(nz.y) * 1.4, 0.03));
	bool cap = UV.y < 1.01 && UV.y + UV2.x > 1.06; // снег на скале
	vec3 white = snowy > 0.0 || melt || cap || UV2.x > 1.3 ? snow_look(ground, place.xz * TILE, lod, near.w, shade.w) : vec3(1.0);
	vec3 c = vec3(0.0);
	vec3 emit = vec3(0.0);
	if (grass > 0.0) {
		c = textureLod(ground, vec3(top_at * TILE, 0.0), lod).rgb * turf.rgb * LAWN * (1.0 + near.w * vec3(0.62, 0.45, 0.10) + nz.y * vec3(0.36, 0.26, 0.05));
		if (season_a.w > 0.01) c = mix(c, vec3(1.10, 0.88, 0.42) * dot(c, vec3(0.38, 0.55, 0.17)), season_a.w * 0.70);
		if (snowy > 0.0) c = mix(c, white, snowy);
	}
	if (grass < 1.0) {
		// Что здесь вместо травы: чего больше среди остального.
		float rest = max(1.0 - UV.x, 0.05) * 0.5;
		bool rock = cap ? UV.y + nz.x * 0.95 > 0.5 : UV.y + nz.y * 0.16 > rest;
		bool sand = melt || cap || UV2.x + nz.y * 0.18 + 0.6 * step(0.05, UV2.x) * step(COLOR.a, 0.03) > rest;
		// Насыпь, верхняя земля и слои почвы на срезе ямы переходят друг в друга плавно: по ясной границе их видно заплатами.
		float heap = rock || sand ? 0.0 : st(-0.16, 0.16, UV2.y + nz.y * 0.10 - rest);
		float strata = rock || sand ? 0.0 : st(0.78, 0.46, face.y + nz.y * 0.16) * st(0.01, 0.06, COLOR.a) * st(0.64, 0.36, turf.w) * (1.0 - heap);
		vec2 uv = place.xz;
		if (face.y < 0.62) uv = abs(face.x) + nz.x * 0.35 > abs(face.z) ? vec2(place.z, -place.y) : vec2(place.x, -place.y);
		vec3 q = textureLod(ground, vec3(uv * TILE, rock ? 4.0 : sand ? 5.0 : 1.0), lod).rgb;
		if (strata > 0.01) q = mix(q, textureLod(ground, vec3(uv * TILE, 2.0), max(near.x, 2.5)).rgb, strata);
		if (heap > 0.01) q = mix(q, textureLod(ground, vec3(uv * TILE, 3.0), lod).rgb, heap);
		// Лепное: скала - стена из пухлых валунов с темнотой в щелях, крутой склон земли - такие же наплывы, но крупнее и мягче.
		float bank = rock ? 0.0 : st(0.80, 0.55, face.y) * st(0.4, 0.9, turf.w) * (1.0 - grass);
		// Копаная земля - из мягких комьев: дно и стенки ямы бугристые, а не гладкая плита.
		if (!rock && !sand) bank = max(bank, 0.75 * st(0.6, 0.3, turf.w) * st(0.0, 0.03, COLOR.a) * (1.0 - grass));
		if (rock || bank > 0.02) {
			// Три проекции сходятся плавно, иначе на поворотах стены видны швы.
			vec3 w = pow(abs(face), vec3(5.0));
			w /= w.x + w.y + w.z;
			bool clod = !rock && turf.w < 0.5;
			float size = rock ? STONE : clod ? 3.6 : 5.2;
			float l = max(near.x - (rock ? 1.2 : clod ? 1.6 : 2.2), clod ? 2.6 : 0.0);
			vec3 kx = w.x > 0.02 ? textureLod(lumps, vec2(place.z, -place.y) / size, l).rgb : vec3(0.5);
			vec3 ky = w.y > 0.02 ? textureLod(lumps, place.xz / size, l).rgb : vec3(0.5);
			vec3 kz = w.z > 0.02 ? textureLod(lumps, vec2(place.x, -place.y) / size + 0.37, l).rgb : vec3(0.5);
			knob = clamp(1.55 - near.x * 0.22, 0.0, 1.15) * (rock ? mix(0.85, 1.0, st(0.0, 0.12, COLOR.a)) : 0.62 * bank);
			knob_ao = mix(1.0, dot(vec3(kx.z, ky.z, kz.z), w), knob);
			kx = kx * 2.0 - 1.0;
			ky = ky * 2.0 - 1.0;
			kz = kz * 2.0 - 1.0;
			out_n = normalize(face * 0.75 + (vec3(0.0, -kx.y, kx.x) * w.x + vec3(ky.x, 0.0, ky.y) * w.y + vec3(kz.x, -kz.y, 0.0) * w.z) * knob);
		}
		vec3 tint = (melt || cap) && !rock ? vec3(1.0) : mix(COLOR.rgb * 2.0, vec3(1.0), heap);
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
			q *= LOAM * mix(vec3(1.0), vec3(0.86, 0.80, 0.76), heap) * (1.0 + nz.y * 0.4);
			// Под козырьком дёрна стенка в мягкой тени.
			float wall = st(0.84, 0.66, face.y) * st(0.0, 0.01, COLOR.a) * st(0.6, 0.4, turf.w);
			if (wall > 0.0) q *= mix(vec3(1.0), vec3(0.46, 0.34, 0.36), wall * st(0.13, 0.02, COLOR.a));
		}
		q *= tint;
		q *= mix(vec3(0.42, 0.22, 0.24), vec3(1.0), ledge_shade);
		if (snowy > 0.0) q = mix(q, white, snowy * max(0.1, st(0.40, 0.56, UV2.x + UV.x + nz.x * 0.25))); // на голой земле снег кончается ясным краем
		if (UV.y > 1.5) emit = lin(q) * 0.9;
		c = mix(q, c, grass);
	}
	// Под водой по дну бегут светлые прожилки.
	if (place.y < -0.15 && COLOR.a < 0.02) {
		float a = texture(noise_map, place.xz * 0.27 + vec2(TIME * 0.018, TIME * 0.011)).g;
		float b = texture(noise_map, place.xz * 0.22 - vec2(TIME * 0.014, -TIME * 0.016)).g;
		c += vec3(0.11, 0.125, 0.085) * clamp(1.0 - abs(a - b) * 16.0, 0.0, 1.0) * clamp(-place.y * 1.2, 0.0, 1.0);
	}
	float sun = sun_soft(shade_map, shade.xy, place.y, 0.1);
	vec3 light = dim;
	vec3 lit = beam;
	vec3 wet = vec3(0.0);
	if (grass > 0.5 && puff <= 0.0) {
		vec4 clay = dented(lumps, place.xz, normalize(face), near.x - 8.45, mix(0.55, 0.75, clamp(max(season_b.x, -UV2.y), 0.0, 1.0)));
		light = fill_at(clay.xyz, clay.w);
		lit = beam_at(clay.xyz);
	}
	if (grass <= 0.5 && knob <= 0.0 && face.y > 0.45) {
		// Утоптанная земля и песок тоже не плита: пологие бугры и вмятины.
		vec4 clay = dented(lumps, place.xz * 1.15 + 3.7, normalize(face), near.x - 8.45, UV2.x > 0.5 ? 0.60 : 0.85);
		light = fill_at(clay.xyz, clay.w);
		lit = beam_at(clay.xyz) * mix(0.75, 1.0, clay.w);
	}
	if (puff > 0.0) {
		float ao = mix(0.72, 1.0, st(0.0, 0.8, low));
		light = fill_at(out_n, ao);
		lit = beam_at(out_n) * mix(0.6, 1.0, ao);
		wet = gleam_at(out_n, normalize(CAMERA_POSITION_WORLD - place), ao, 0.30) * sun * puff;
	}
	if (knob > 0.0) {
		light = fill_at(out_n, knob_ao);
		lit = beam_at(out_n) * mix(0.4, 1.0, knob_ao);
		wet = gleam_at(out_n, normalize(CAMERA_POSITION_WORLD - place), knob_ao, 0.5) * sun * clamp(knob * 1.6 - 0.3, 0.0, 1.0);
	}
	if (nook > 0.0) c *= mix(vec3(1.0), vec3(0.42, 0.30, 0.34), nook);
	if (amb_light.w > 0.5) light += fires_on(place, out_n, knob_ao);
	ALBEDO = shine_wet(c, light + lit * sun, wet, shade.z) + emit;
}
