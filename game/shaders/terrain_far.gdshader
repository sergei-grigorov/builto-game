shader_type spatial;
// Дальние плитки земли: тот же вид, но без мелочей - кромок, теней и огней.
render_mode unshaded, fog_disabled, cull_back;
#include "toon.gdshaderinc"
#include "mean.gdshaderinc"

uniform sampler2DArray ground : repeat_enable, filter_linear_mipmap; // слои - tools/art/ground.py
uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;
uniform vec4 hole = vec4(0.0); // где уже есть подробная земля (x0, z0, x1, z1)

const float RAG = 5.1; // на столько уровней рисунок земли мельче рваного края: у того 2,8 точки на метр, у него 96

varying vec3 place;
varying mediump vec3 paint; // оттенок: травы или породы
varying vec4 kind; // трава, камень, туман, уровень картинки
varying mediump vec4 lit; // во сколько раз свет меняет краску, вместе с туманом; w - к небу: где скала и где снег
varying mediump vec4 spots; // большие пятна, снег и пятна помельче, w - насколько это даль: там склоны лепные
varying mediump vec4 done; // готовый цвет вместе с туманом: там, где земля одного рода, точка кладёт на него только рисунок; w - сила рисунка
varying mediump vec4 pure; // какого рода здесь земля наверняка: трава, скала, песок, голая; у треугольника из разных вершин единицы не выйдет
varying mediump vec3 rest; // x - 0: склон пологий, 1 - наверняка скала, между ними край рваный, его считает точка; y - вечный снег или зима; z - спрятана под подробной землёй: в устье пещеры сквозь неё видна только темнота

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float sunk = 0.0;
	float cold = max(season_b.x, -UV2.y);
	if (place.x > hole.x && place.z > hole.y && place.x < hole.z && place.z < hole.w) {
		// У самого края дальняя плитка только проседает - щели между плитками не видно.
		float inside = min(min(place.x - hole.x, hole.z - place.x), min(place.z - hole.y, hole.w - place.z));
		VERTEX.y -= inside < 5.0 ? 1.2 : 60.0;
		VERTEX.xz -= NORMAL.xz * 2.4; // на круче просесть мало: прячем вглубь склона
		sunk = inside < 5.0 ? 0.0 : 1.0;
	}
	vec3 snow = vec3(1.42, 1.38, 1.75);
	paint = UV.x > 0.5 ? mix(tinted(CUSTOM0.rgb) * vec3(1.84, 2.16, 1.90), snow, st(0.25, 0.45, max(season_b.x, -UV2.y))) : COLOR.rgb * 2.0;
	vec3 look = CAMERA_POSITION_WORLD - place;
	float dist = length(look);
	kind = vec4(UV.x, UV.y, fog_at(dist), log2(dot_size(dist, abs(dot(look, NORMAL)) / dist, PROJECTION_MATRIX[1][1], VIEWPORT_SIZE.y) * 96.0));
	kind.w = max(kind.w, 4.0);
	vec3 form = fill_at(NORMAL, 1.0) + beam_at(NORMAL);
	spots = vec4(textureLod(noise_map, place.xz * 0.013, 0.0).r - 0.5, UV2.x, textureLod(noise_map, place.xz * 0.055 + place.y * 0.035, 3.0).g - 0.5, clamp((dist - 60.0) * 0.008, 0.0, 1.0));
	// Дальше - то же, что в точке, но по среднему цвету рисунка. Снег, его края и пятна по границам остаются точке.
	float away = clamp((dist - 60.0) * 0.008, 0.0, 1.0);
	float bluff = (0.78 - NORMAL.y) * 7.0 + 0.3; // крутизна без рваного края: он сдвигает её не больше чем на 0,77
	float hill = away <= 0.0 || bluff < -0.77 ? 0.0 : bluff > 1.77 ? 1.0 : 0.5;
	// Холмы и горы лепные: свет мягко обнимает склон, вблизи - как у земли под ногами.
	float rag = textureLod(noise_map, place.xz * 0.011 + place.y * 0.02, 1.0).g - 0.5;
	vec3 light = max(mix(form, amb_light.rgb * vec3(0.46, 0.68, 0.72) + sun_light.rgb * KEY * st(-0.10, 0.95, dot(NORMAL, sun_dir.xyz) + rag * 0.12), away), vec3(0.0));
	vec3 mean = cold > 0.5 ? vec3(0.9) : (UV.x > 0.5 ? MEADOW : UV.y > 0.5 ? CRAG : UV2.x > 0.4 ? DUNE : SOIL) * paint;
	lit = vec4(film(lin(mean) * light) / max(mean, vec3(0.02)) * (1.0 - kind.z * 0.90), NORMAL.y);
	rest = vec3(hill, cold, sunk);
	pure = vec4(0.0);
	done = vec4(0.0);
	if (cold < 0.01 && sunk <= 0.0 && (away <= 0.0 || place.y < 37.0) && UV.y + UV2.x <= 1.06 && UV.x + UV2.x <= 1.06) {
		pure = UV.x > 0.95 ? vec4(1.0, 0.0, 0.0, 0.0) : UV.x > 0.05 ? vec4(0.0) : UV.y > 0.5 ? vec4(0.0, 1.0, 0.0, 0.0) : UV2.x > 0.4 ? vec4(0.0, 0.0, 1.0, 0.0) : vec4(0.0, 0.0, 0.0, 1.0);
		vec3 c = pure.x > 0.5 ? MEADOW * paint * (1.0 + spots.x * vec3(0.62, 0.45, 0.10) + spots.z * vec3(0.36, 0.26, 0.05)) : (pure.y > 0.5 ? CRAG : pure.z > 0.5 ? DUNE : SOIL * vec3(1.32, 1.25, 1.17)) * paint;
		if (pure.x > 0.5) {
			c *= min(1.0, mix(0.56, 1.20, st(0.80, 0.99, UV.x)) / max(dot(c, vec3(0.3, 0.6, 0.1)), 0.01));
			if (season_a.w > 0.01) c = mix(c, vec3(1.10, 0.88, 0.42) * dot(c, vec3(0.38, 0.55, 0.17)), season_a.w * 0.70);
		}
		float bald = pure.z > 0.5 ? 0.0 : hill * away;
		c = mix(c, vec3(0.62, 0.58, 0.60), bald);
		done = vec4(shine(c, light, kind.z * 0.90), (1.0 - bald) * (1.0 - kind.z * 0.90));
	}
}

void fragment() {
	mediump float sort = max(max(pure.x, pure.y), max(pure.z, pure.w));
	if (sort > 0.99 && abs(rest.x - 0.5) > 0.49) {
		mediump vec3 mean = pure.x > 0.5 ? MEADOW : pure.y > 0.5 ? CRAG : pure.z > 0.5 ? DUNE : SOIL;
		mediump vec3 p = textureLod(ground, vec3(place.xz * 0.094, pure.x > 0.5 ? 0.0 : pure.y > 0.5 ? 4.0 : pure.z > 0.5 ? 5.0 : 1.0), kind.w).rgb / mean;
		ALBEDO = done.rgb * mix(vec3(1.0), p * (0.75 + 0.25 * p), done.w);
	} else {
		mediump float rag = textureLod(noise_map, place.xz * 0.011 + place.y * 0.02, max(kind.w - RAG, 0.0)).g - 0.5;
		// Снег ложится и тает теми же пятнами, что вблизи.
		mediump float lies = snow_lies(rest.y, spots.z * 0.7 + spots.x * 0.6, 0.12);
		// Снег у травы: рваный край вместо зубцов по сетке, и без жёлтой каймы.
		bool melt = kind.x + spots.y > 1.06;
		bool cap = kind.y + spots.y > 1.06;
		bool lawn = kind.x + spots.x * 0.2 + rag * (melt ? 1.5 : 1.1) * (1.0 - abs(kind.x * 2.0 - 1.0) * 0.5) > 0.5;
		bool rock = !lawn && kind.y + (cap ? rag * 1.5 : 0.0) > 0.5;
		bool ice = !lawn && !rock && (melt || cap);
		bool sand = !lawn && !rock && spots.y > (1.0 - kind.x) * 0.4;
		mediump vec3 c = textureLod(ground, vec3(place.xz * 0.094, lawn ? 0.0 : rock ? 4.0 : ice ? 11.0 : sand ? 5.0 : 1.0), kind.w).rgb * (ice ? vec3(0.97, 0.98, 1.0) : lawn || rock || sand ? paint : paint * vec3(1.32, 1.25, 1.17));
		if (lawn) {
			c *= 1.0 + spots.x * vec3(0.62, 0.45, 0.10) + spots.z * vec3(0.36, 0.26, 0.05); // пятна только на траве, как вблизи
			// Там, где трава сходится со снегом или песком, оттенки складываются: ярче самой травы не бывает.
			c *= min(1.0, mix(mix(0.56, 1.20, st(0.80, 0.99, kind.x)), 1.0, lies) / max(dot(c, vec3(0.3, 0.6, 0.1)), 0.01));
			if (season_a.w > 0.01) c = mix(c, vec3(1.10, 0.88, 0.42) * dot(c, vec3(0.38, 0.55, 0.17)), season_a.w * 0.70);
			// Снег ложится поверх пожухлой травы, а не желтеет вместе с ней.
			if (lies > 0.0) c = mix(c, textureLod(ground, vec3(place.xz * 0.094, 11.0), kind.w).rgb, lies * 0.96);
		}
		// Крутизна - скала, на вершинах снег: тоже пятнами с ясным краем.
		if (spots.w > 0.0) {
			if (!sand) c = mix(c, vec3(0.62, 0.58, 0.60), clamp((0.78 - lit.w + rag * 0.22) * 7.0 + 0.3, 0.0, 1.0) * spots.w);
			c = mix(c, vec3(0.93, 0.96, 1.0), st(-6.0, 6.0, place.y - 62.0 + rag * 38.0) * spots.w);
		}
		mediump vec3 haze = fog_tint.rgb;
		c = c * lit.rgb + haze * (kind.z * 0.90);
		if (rest.z > 0.0) c = mix(c, vec3(0.0233, 0.0119, 0.0119), st(0.02, 0.3, rest.z));
		ALBEDO = c;
	}
}
