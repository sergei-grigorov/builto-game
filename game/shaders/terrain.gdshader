shader_type spatial;
// Всё, чего нет у лёгких соседей (turf, bare, edge, rock - см. ground.gdshaderinc): руда, снег на скалах и склонах, срезы ям и кучи,
// край травы на камне. Тяжёлый, зато таких мест на экране мало.
render_mode unshaded, fog_disabled, cull_back;
#include "ground.gdshaderinc"
#include "lawn.gdshaderinc"

const vec3 LAWN = vec3(1.0);
const vec3 BOUNCE = vec3(0.20, 0.17, 0.16); // отсвет в тени ямы, долей от света неба

varying vec3 place;
varying mediump vec3 face;
varying mediump vec4 turf; // оттенок травы, w - земля нетронутая
varying mediump vec3 glow; // свет огней
varying vec4 shade; // xy - место на картинке теней, z - туман, w - к солнцу или от него
varying float nook; // насколько близко складка у стены дома: в ней тень
varying vec4 near; // x - уровень картинки, y - верить ли карте дёрна, z - насколько видна кромка дёрна, w - большие пятна

varying mediump vec3 spare; // готовый простой цвет, см. firmly

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = NORMAL;
	turf = vec4(tinted(CUSTOM0.rgb), CUSTOM0.a) * vec4(1.84, 2.16, 1.90, 1.0); // дёрн чуть свежее, чем в ядре
	vec3 look = CAMERA_POSITION_WORLD - place;
	float dist = length(look);
	shade = vec4(dot(place, shade_x.xyz) + shade_x.w, dot(place, shade_y.xyz) + shade_y.w, fog_at(dist), dot(NORMAL, sun_dir.xyz) * 3.0 + 0.1);
	VERTEX += NORMAL * bump(UV, NORMAL, CUSTOM0.a, COLOR.a, CUSTOM1.xy, dist);
	nook = fine > 0.5 ? CUSTOM1.x : 0.0;
	glow = amb_light.w > 0.5 ? fires_on(place, NORMAL, 1.0) : vec3(0.0);
	near = vec4(level_at(look, dist, NORMAL, PROJECTION_MATRIX[1][1], VIEWPORT_SIZE.y), clamp((44.0 - length(look.xz)) * 0.12, 0.0, 1.0), clamp(1.6 - dist * 0.025, 0.0, 1.0), textureLod(noise_map, place.xz * 0.013, 0.0).r - 0.5);
	spare = plainly(mix(vec3(0.88, 0.60, 0.39) * COLOR.rgb * 2.0, tinted(CUSTOM0.rgb) * vec3(0.98, 1.38, 0.60), step(0.5, UV.x)), NORMAL, shade.z);
}

void fragment() {
	// На изломе свода нормали соседних вершин смотрят навстречу и гасят друг друга: без запаса здесь вышло бы деление на ноль.
	mediump vec3 firm = normalize(face + vec3(0.0, 0.002, 0.0)); // меньше нельзя: квадрат такой добавки половинная точность уже теряет
	// Края пород и пятна - плавные волны, без зазубрин: всё будто вылеплено.
	vec2 nz = textureLod(noise_map, place.xz * 0.055 + place.y * 0.035, 3.0).rg - 0.5;
	float lod = max(near.x, SOFT); // от рисунка берём только мягкие пятна
	// Снег рядом с травой: в сумме их больше единицы, у песка такого не бывает. Край снега рваный, а не по сетке.
	bool melt = UV.x + UV2.x > 1.06;
	float g = UV.x + nz.x * (melt ? 0.95 : 0.12);
	float px = max(fwidth(g), 0.0001);
	// Дёрн - круглая подушка выше голой земли. Луч от глаз идёт сквозь слой, где она лежит, и мы ищем, где он в неё
	// упрётся: сверху, в круглый бок или мимо, в землю. Сетку земли для этого не ломаем.
	mediump vec3 out_n = face;
	vec2 top_at = place.xz;
	float puff = 0.0; // насколько близко круглый край
	float knob = 0.0; // каменная стена из валунов
	float knob_ao = 1.0;
	float crumb = 0.0; // насколько здесь комья или камень вместо ровной земли с вмятинами
	float low = 1.0; // высота на боку: у земли 0
	float ledge_shade = 1.0;
	float round_in = near.y;
	if (COLOR.a >= 0.02) {
		// Ниже прежней земли дёрна нет, а над кромкой ямы лежит свой валик (rims): искать здесь круглый край подушки нечего.
		// Именно в этой полосе, до 0,64 м вниз, телефон и рисовал вместо стенки синеву и черноту.
		// Но с той стороны валика, где дёрн цел, земля просела вместе с ним: там трава, а не голая щель вдоль края.
		if (round_in > 0.5) {
			vec2 here = COLOR.a < 0.12 ? textureLod(lawn_map, place.xz / 128.0, 0.0).rg : vec2(0.0);
			g = here.y > 0.45 ? step(0.5, here.x) * st(0.12, 0.06, COLOR.a + nz.x * 0.05) : 0.0;
			px = 0.30; // где дёрн сполз вместе с землёй, он редеет, а не обрывается
		}
	} else if (round_in > 0.0 && !melt && face.y > 0.25) {
		vec2 here = textureLod(lawn_map, place.xz / 128.0, 0.0).rg;
		round_in *= clamp(here.y * 4.0 - 1.0, 0.0, 1.0);
		if (round_in > 0.02 && (here.x < 0.004 || here.x > 0.996)) {
			// До края дёрна больше полуметра: ни круглого бока, ни тени от него здесь нет, см. edge.
			if (round_in > 0.5) {
				g = step(0.5, here.x);
				px = 0.0001;
			}
		} else if (round_in > 0.02) {
			vec3 bend = vec3(0.0);
			vec3 q = turf_edge(place, CAMERA_POSITION_WORLD, here, round_in, top_at, low, bend);
			puff = bend.z;
			if (puff > 0.0) out_n = normalize(face * (1.12 - puff) + vec3(bend.x, 0.0, bend.y) * puff);
			ledge_shade = q.y;
			g = round_in > 0.5 ? q.x : g;
			px = round_in > 0.5 ? 0.0001 : px;
		}
	}
	// На стенках ямы трава не растёт, что бы ни говорила карта: она смотрит сверху и отвесной стенки не видит.
	if (turf.w < 0.5) {
		float flat_ = st(0.46, 0.68, face.y + nz.x * 0.2);
		if (flat_ < 1.0) px = max(px, 0.30);
		g = min(g, flat_);
	}
	float grass = clamp((g - 0.5) / px + 0.5, 0.0, 1.0);
	float snowy = snow_lies(max(season_b.x, -UV2.y), nz.y * 0.7 + near.w * 0.6 + min(face.y * 2.0 - 1.45 + nz.x * 0.4, 0.0) * 3.0 * (1.0 - clamp(-UV2.y * 12.0, 0.0, 1.0)), max(fwidth(nz.y) * 1.4, 0.03));
	bool cap = UV.y < 1.01 && UV.y + UV2.x > 1.06; // снег на скале
	mediump vec3 white = snowy > 0.0 || melt || cap || UV2.x > 1.3 ? snow_look(ground, place.xz * TILE, lod, near.w, shade.w) : vec3(1.0);
	mediump vec3 c = vec3(0.0);
	mediump vec3 emit = vec3(0.0);
	if (grass > 0.0) {
		c = textureLod(ground, vec3(top_at * TILE, 0.0), lod).rgb * turf.rgb * LAWN * (1.0 + near.w * vec3(0.62, 0.45, 0.10) + nz.y * vec3(0.36, 0.26, 0.05));
		if (season_a.w > 0.01) c = mix(c, vec3(1.10, 0.88, 0.42) * dot(c, vec3(0.38, 0.55, 0.17)), season_a.w * 0.70);
		if (snowy > 0.0) c = mix(c, white, snowy);
	}
	if (grass < 1.0) {
		// Что здесь вместо травы: чего больше среди остального.
		float rest = max(1.0 - UV.x, 0.05) * 0.5;
		bool rock = cap ? UV.y + nz.x * 0.95 > 0.5 : UV.y + nz.y * 0.16 > rest;
		bool sand = melt || cap || (COLOR.a < 0.03 ? gritty(sandy(UV, UV2), place.xz, near.x - 1.0, near.y) > 0.5 : UV2.x + nz.y * 0.18 > rest);
		// Насыпь, верхняя земля и слои почвы на срезе ямы переходят друг в друга плавно: по ясной границе их видно заплатами.
		float heap = rock || sand ? 0.0 : st(-0.16, 0.16, UV2.y + nz.y * 0.10 - rest);
		float strata = rock || sand ? 0.0 : st(0.78, 0.46, face.y + nz.y * 0.16) * st(0.01, 0.06, COLOR.a) * st(0.64, 0.36, turf.w) * (1.0 - heap);
		vec2 uv = place.xz;
		if (face.y < 0.62) uv = abs(face.x) + nz.x * 0.35 > abs(face.z) ? vec2(place.z, -place.y) : vec2(place.x, -place.y);
		mediump vec3 q = textureLod(ground, vec3(uv * TILE, rock ? 4.0 : sand ? 5.0 : 1.0), lod).rgb;
		if (strata > 0.01) q = mix(q, textureLod(ground, vec3(uv * TILE, 2.0), max(near.x, 2.5)).rgb, strata);
		if (heap > 0.01) q = mix(q, textureLod(ground, vec3(uv * TILE, 3.0), lod).rgb, heap);
		// Лепное: скала - стена из пухлых валунов с темнотой в щелях, крутой склон земли - такие же наплывы, но крупнее и мягче.
		float bank = rock ? 0.0 : st(0.80, 0.55, face.y) * st(0.4, 0.9, turf.w) * (1.0 - grass);
		// Копаная земля - из мягких комьев: дно и стенки ямы бугристые, а не гладкая плита.
		if (!rock && !sand) bank = max(bank, 0.75 * st(0.6, 0.3, turf.w) * st(0.0, 0.03, COLOR.a) * (1.0 - grass));
		crumb = rock ? 1.0 : bank;
		if (rock || bank > 0.02) {
			// Три проекции сходятся плавно, иначе на поворотах стены видны швы.
			mediump vec3 w = firm * firm;
			w *= w * abs(firm);
			w /= w.x + w.y + w.z;
			bool clod = !rock && turf.w < 0.5;
			float size = rock ? STONE : clod ? 3.6 : 5.2;
			float l = max(near.x - (rock ? 1.2 : clod ? 1.6 : 2.2), clod ? 2.6 : 0.0);
			mediump vec3 kx = w.x > 0.02 ? textureLod(lumps, vec2(place.z, -place.y) / size, l).rgb : vec3(0.5);
			mediump vec3 ky = w.y > 0.02 ? textureLod(lumps, place.xz / size, l).rgb : vec3(0.5);
			mediump vec3 kz = w.z > 0.02 ? textureLod(lumps, vec2(place.x, -place.y) / size + 0.37, l).rgb : vec3(0.5);
			knob = clamp(1.55 - near.x * 0.22, 0.0, 1.15) * (rock ? mix(0.85, 1.0, st(0.0, 0.12, COLOR.a)) : 0.62 * bank);
			knob_ao = clamp(mix(1.0, dot(vec3(kx.z, ky.z, kz.z), w), knob), 0.0, 1.0);
			kx = kx * 2.0 - 1.0;
			ky = ky * 2.0 - 1.0;
			kz = kz * 2.0 - 1.0;
			out_n = normalize(firm * 0.75 + (vec3(0.0, -kx.y, kx.x) * w.x + vec3(ky.x, 0.0, ky.y) * w.y + vec3(kz.x, -kz.y, 0.0) * w.z) * knob);
		}
		mediump vec3 tint = (melt || cap) && !rock ? vec3(1.0) : mix(COLOR.rgb * 2.0, vec3(1.0), heap);
		if (rock && UV.y > 1.01) {
			// Жила: от сглаженного цвета вершин отнимаем камень - остаётся чистая краска с ясным краем.
			float vein = clamp((UV.y - 1.0) * 2.5, 0.0, 1.0) * step(UV.y, 1.5);
			float ore = vein + nz.x * 0.9 - 0.40;
			vec3 pure = clamp(vec3(1.0) + (tint - 1.0) / max(vein, 0.40), 0.0, 2.6);
			// Сама руда сидит кусками, а порода вокруг лишь чуть подкрашена ею.
			tint = vein > 0.04 ? mix(vec3(1.0), pure, 0.16 * clamp(ore / max(fwidth(ore), 0.0001) + 0.5, 0.0, 1.0)) : tint;
		} else if (rock) {
			// Рядом с жилой цвет вершин уже рудный, а жилы ещё нет: камень остаётся камнем, а не бирюзовым лоскутом до ребра сетки.
			// Где жилы нет и рядом, оттенок породы тот же, что рисует rock: иначе дно ямы пестрело квадратами двух цветов.
			float grey = dot(tint, vec3(0.30, 0.45, 0.25));
			tint = mix(tint, clamp(tint, vec3(grey * 0.88), vec3(grey * 1.14)), st(1.0, 1.01, UV.y));
		} else if (sand) {
			if (melt || cap || UV2.x > 1.3) q = white;
		} else if (!rock) {
			// Глубже - темнее, но это сырая земля, а не темнота: темноту пещеры приносит общий свет, см. Sky3D.
			q *= mix(vec3(1.0), vec3(0.74, 0.68, 0.74), clamp(COLOR.a * 1.5 - 0.12, 0.0, 1.0));
			q *= LOAM * mix(vec3(1.0), vec3(0.86, 0.80, 0.76), heap) * (1.0 + nz.y * 0.4);
			// Под козырьком дёрна стенка в мягкой тени.
			float wall = st(0.84, 0.66, face.y) * st(0.0, 0.01, COLOR.a) * st(0.6, 0.4, turf.w);
			if (wall > 0.0) q *= mix(vec3(1.0), vec3(0.62, 0.52, 0.52), wall * st(0.13, 0.02, COLOR.a));
		}
		q *= tint;
		q *= mix(vec3(0.42, 0.22, 0.24), vec3(1.0), ledge_shade);
		if (snowy > 0.0) q = mix(q, white, snowy * max(0.1, st(0.40, 0.56, UV2.x + UV.x + nz.x * 0.25))); // на голой земле снег кончается ясным краем
		if (UV.y > 1.5) emit = lin(q) * 0.9;
		c = mix(q, c, grass);
	}
	if (place.y < -0.15 && COLOR.a < 0.02) c += veins(place, TIME);
	float sun = near.x > SMOOTH ? sun_far(shade.xy, place.y) : sun_on(shade.xy, place.y);
	// Свет считаем один раз, для того, что в этой точке видно: валуны и комья, круглый край дёрна, трава, утоптанная земля, стенка.
	mediump vec3 light;
	mediump vec3 lit;
	mediump vec3 wet = vec3(0.0);
	if (knob > 0.0) {
		light = fill_at(out_n, knob_ao);
		lit = beam_at(out_n) * mix(0.4, 1.0, knob_ao);
		mediump float shiny = sun * clamp(knob * 1.6 - 0.3, 0.0, 1.0);
		if (shiny > 0.0) wet = gleam_at(out_n, normalize(CAMERA_POSITION_WORLD - place), knob_ao, 0.5) * shiny;
	} else if (puff > 0.0) {
		mediump float ao = mix(0.72, 1.0, st(0.0, 0.8, low));
		light = fill_at(out_n, ao);
		lit = beam_at(out_n) * mix(0.6, 1.0, ao);
		wet = gleam_at(out_n, normalize(CAMERA_POSITION_WORLD - place), ao, 0.30) * sun * puff;
	} else {
		light = fill_at(firm, 1.0);
		lit = beam_at(firm);
	}
	if (nook > 0.0) c *= mix(vec3(1.0), vec3(0.42, 0.30, 0.34), nook);
	light += glow * (0.35 + 0.75 * knob_ao);
	// Стенки ямы светят друг на друга: в щелях и под козырьком не чернее этого. Заодно кривой цвета не достанется ни минуса, ни
	// испорченного числа - на телефоне они выходили чистой синевой и чернотой вместо земли.
	c = max(c, vec3(0.0));
	mediump vec3 done = shine_wet(c, max(light + lit * sun, amb_light.rgb * BOUNCE), max(wet, vec3(0.0)), shade.z);
	// Утоптанная земля, песок и ровная трава тоже не плита: пологие бугры и вмятины. Считаем их той же смесью двух готовых цветов, что и
	// лёгкие соседи (turf, bare, edge), иначе по стыку с ними шла тёмная ломаная черта. К комьям в яме вмятины плавно сходят на нет.
	float dent = puff > 0.0 ? 0.0 : dent_of(near.x, grass > 0.5 ? mix(0.55, 0.75, clamp(max(season_b.x, -UV2.y), 0.0, 1.0)) : UV2.x > 0.5 ? 0.60 : 0.85) * st(0.45, 0.0, crumb);
	if (dent > 0.02) {
		Clay k = clay_of(c, firm, fill_at(firm, 1.0) + glow * 1.1, beam_at(firm), vec3(0.0), shade.z);
		float s = clamp((sun - 0.14) * 1.16279, 0.0, 1.0);
		vec3 flat_c = mix(k.dusk, k.bright, s);
		vec3 worn = kneaded(k.dusk, k.bright, s, grass > 0.5 ? place.xz : place.xz * 1.15 + 3.7, vec4(k.lean, dent));
		done = knob > 0.0 ? done * worn / max(flat_c, vec3(0.001)) : worn;
	}
	ALBEDO = firmly(done + emit, spare);
}
