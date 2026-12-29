shader_type spatial;
// Дальние плитки земли: тот же вид, но без мелочей - кромок, теней и огней.
render_mode unshaded, fog_disabled, cull_back;
#include "toon.gdshaderinc"
#include "mean.gdshaderinc"

uniform sampler2DArray ground : repeat_enable, filter_linear_mipmap; // слои - tools/art/ground.py
uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;
uniform vec4 hole = vec4(0.0); // где уже есть подробная земля (x0, z0, x1, z1)

varying vec3 place;
varying mediump vec3 paint; // оттенок: травы или породы
varying vec4 kind; // трава, камень, туман, уровень картинки
varying mediump vec3 form; // свет по форме, как у земли под ногами: на стыке с ней цвет один
varying mediump vec3 spots; // большие пятна, снег и пятна помельче
varying vec4 slope; // xyz - нормаль, w - расстояние
varying float cold; // вечный снег или зима
varying mediump vec4 done; // готовый цвет вместе с туманом: там, где земля одного рода, точка кладёт на него только рисунок; w - сила рисунка
varying mediump vec4 pure; // какого рода здесь земля наверняка: трава, скала, песок, голая; у треугольника из разных вершин единицы не выйдет
varying mediump float hill; // 0 - склон пологий, 1 - наверняка скала; между ними край рваный, его считает точка
varying mediump vec3 spare; // готовый простой цвет, см. firmly
varying float sunk; // спрятана под подробной землёй: в устье пещеры сквозь неё видна только темнота

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	sunk = 0.0;
	cold = max(season_b.x, -UV2.y);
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
	slope = vec4(NORMAL, dist);
	form = fill_at(NORMAL, 1.0) + beam_at(NORMAL);
	spots = vec3(textureLod(noise_map, place.xz * 0.013, 0.0).r - 0.5, UV2.x, textureLod(noise_map, place.xz * 0.055 + place.y * 0.035, 3.0).g - 0.5);
	// Дальше - то же, что в точке, но по среднему цвету рисунка. Снег, его края и пятна по границам остаются точке.
	float away = clamp((dist - 60.0) * 0.008, 0.0, 1.0);
	float bluff = (0.78 - NORMAL.y) * 7.0 + 0.3; // крутизна без рваного края: он сдвигает её не больше чем на 0,77
	hill = away <= 0.0 || bluff < -0.77 ? 0.0 : bluff > 1.77 ? 1.0 : 0.5;
	spare = firmly(shine((UV.x > 0.5 ? MEADOW : UV.y > 0.5 ? CRAG : UV2.x > 0.4 ? DUNE : SOIL) * paint, form, kind.z * 0.90), MEADOW * MEADOW);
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
		float rag = textureLod(noise_map, place.xz * 0.011 + place.y * 0.02, 1.0).g - 0.5;
		vec3 light = mix(form, amb_light.rgb * vec3(0.46, 0.68, 0.72) + sun_light.rgb * KEY * st(-0.10, 0.95, dot(NORMAL, sun_dir.xyz) + rag * 0.12), away);
		done = vec4(shine(c, max(light, vec3(0.0)), kind.z * 0.90), (1.0 - bald) * (1.0 - kind.z * 0.90));
	}
}

void fragment() {
	vec2 rag_at = place.xz * 0.011 + place.y * 0.02;
	vec2 rag_x = dFdx(rag_at);
	vec2 rag_y = dFdy(rag_at);
	mediump float sort = max(max(pure.x, pure.y), max(pure.z, pure.w));
	if (sort > 0.99 && abs(hill - 0.5) > 0.49) {
		mediump vec3 mean = pure.x > 0.5 ? MEADOW : pure.y > 0.5 ? CRAG : pure.z > 0.5 ? DUNE : SOIL;
		mediump vec3 pic = textureLod(ground, vec3(place.xz * 0.094, pure.x > 0.5 ? 0.0 : pure.y > 0.5 ? 4.0 : pure.z > 0.5 ? 5.0 : 1.0), kind.w).rgb;
		ALBEDO = firmly(mix(done.rgb, over(done.rgb, pic, mean), done.w), spare);
	} else {
	mediump float rag = textureGrad(noise_map, rag_at, rag_x, rag_y).g - 0.5;
	// Снег ложится и тает теми же пятнами, что вблизи.
	mediump float lies = snow_lies(cold, spots.z * 0.7 + spots.x * 0.6, 0.12);
	// Снег у травы: рваный край вместо зубцов по сетке, и без жёлтой каймы.
	bool melt = kind.x + spots.y > 1.06;
	float layer = kind.x + spots.x * 0.2 + rag * (melt ? 1.5 : 1.1) * (1.0 - abs(kind.x * 2.0 - 1.0) * 0.5) > 0.5 ? 0.0 : kind.y + (kind.y + spots.y > 1.06 ? rag * 1.5 : 0.0) > 0.5 ? 4.0 : spots.y > (1.0 - kind.x) * 0.4 ? 5.0 : 1.0; // последнее - голая земля: улицы и тропы
	mediump vec3 c = textureLod(ground, vec3(place.xz * 0.094, layer), kind.w).rgb * paint;
	if (layer < 0.5) c *= 1.0 + spots.x * vec3(0.62, 0.45, 0.10) + spots.z * vec3(0.36, 0.26, 0.05); // пятна только на траве, как вблизи
	if (layer == 1.0) c *= vec3(1.32, 1.25, 1.17);
	if (layer > 0.5 && (melt || kind.y + spots.y > 1.06) && layer != 4.0) c = textureLod(ground, vec3(place.xz * 0.094, 11.0), kind.w).rgb * vec3(0.97, 0.98, 1.0);
	// Там, где трава сходится со снегом или песком, оттенки складываются: ярче самой травы не бывает.
	if (layer < 0.5) c *= min(1.0, mix(mix(0.56, 1.20, st(0.80, 0.99, kind.x)), 1.0, lies) / max(dot(c, vec3(0.3, 0.6, 0.1)), 0.01));
	if (season_a.w > 0.01 && layer < 0.5) c = mix(c, vec3(1.10, 0.88, 0.42) * dot(c, vec3(0.38, 0.55, 0.17)), season_a.w * 0.70);
	// Снег ложится поверх пожухлой травы, а не желтеет вместе с ней.
	if (lies > 0.0 && layer < 0.5) c = mix(c, textureLod(ground, vec3(place.xz * 0.094, 11.0), kind.w).rgb, lies * 0.96);
	// Холмы и горы лепные: свет мягко обнимает склон, вблизи - как у земли под ногами.
	mediump vec3 n = normalize(slope.xyz);
	mediump float far = clamp((slope.w - 60.0) * 0.008, 0.0, 1.0);
	mediump vec3 way = sun_dir.xyz;
	mediump vec3 key = sun_light.rgb;
	mediump vec3 sky = amb_light.rgb;
	mediump float lit = st(-0.10, 0.95, dot(n, way) + rag * 0.12);
	mediump vec3 light = mix(form, sky * vec3(0.46, 0.68, 0.72) + key * KEY * lit, far);
	// Крутизна - скала, на вершинах снег: тоже пятнами с ясным краем.
	mediump float steep = clamp((0.78 - n.y + rag * 0.22) * 7.0 + 0.3, 0.0, 1.0) * far;
	c = mix(c, vec3(0.62, 0.58, 0.60), steep * step(layer, 4.5));
	c = mix(c, vec3(0.93, 0.96, 1.0), st(-6.0, 6.0, place.y - 62.0 + rag * 38.0) * far);
	ALBEDO = mix(firmly(shine(c, max(light, vec3(0.0)), kind.z * 0.90), spare), lin(vec3(0.17, 0.12, 0.12)), st(0.02, 0.3, sunk));
	}
}
