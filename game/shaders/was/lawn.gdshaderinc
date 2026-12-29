// Дёрн - круглая подушка выше голой земли. Луч от глаз идёт сквозь слой, где она лежит, и мы ищем, где он в неё упрётся:
// сверху, в круглый бок или мимо, в землю. Сетку земли для этого не ломаем.

#include "clods.gdshaderinc"

const float LEDGE = 0.20; // на сколько дёрн выше голой земли, метров
const float ROUND = 0.26; // ширина скруглённого края дёрна
const float REACH = 1.2; // метров в единице карты дёрна

/// Высота подушки долей полной там, где карта говорит m.
float dome(float m) {
	float e = clamp((m - 0.5) * (REACH / ROUND), 0.0, 1.0);
	return sqrt(e * (2.0 - e));
}

/// На какой высоте (1 - верх) луч упирается в круглый бок: a - где край у земли, b - на сколько он ближе у верха. Меньше нуля - мимо.
float meet(float a, float b) {
	if (a + b >= 1.0) return 1.0;
	float k = 1.0 + b * b;
	float p = b * (1.0 - a);
	float d = p * p - k * a * (a - 2.0);
	if (d < 0.0) return -1.0;
	float h = (p + sqrt(d)) / k;
	return a + b * h > 0.0 && h >= 0.0 ? min(h, 1.0) : -1.0;
}

/// here - карта в этой точке, sure - насколько ей верить. Отдаёт: x - трава ли здесь, y - тень дёрна на земле рядом.
/// top_at - над каким местом земли мы видим траву, low - высота на боку, bend - куда бок клонится (xy) и насколько (z).
vec3 turf_edge(vec3 place, vec3 eye, vec2 here, float sure, inout vec2 top_at, inout float low, inout vec3 bend) {
	vec3 ray = place - eye;
	float tall = LEDGE * sure * clamp(here.y * 2.0 - 1.0, 0.0, 1.0);
	vec2 lean = -ray.xz / max(-ray.y, 0.25 * length(ray.xz)) * tall;
	float top = textureLod(lawn_map, (place.xz + lean) / 128.0, 0.0).r;
	const float FULL = 0.5 + ROUND / REACH;
	bool on = here.x > 0.5;
	if (tall > 0.012 && min(here.x, top) < FULL && max(here.x, top) > 0.5) {
		// До края карта дёрна растёт ровно, а бок подушки - четверть круга, поэтому встреча луча с ним - корень квадратного
		// уравнения. Один раз поправляем по самой карте: у мысков и островков она изгибается.
		float a = (here.x - 0.5) * (REACH / ROUND);
		float b = (top - 0.5) * (REACH / ROUND) - a;
		float h = meet(a, b);
		if (h >= 0.0) {
			float e = (textureLod(lawn_map, (place.xz + lean * h) / 128.0, 0.0).r - 0.5) * (REACH / ROUND) - (a + b * h);
			a += e;
			h = meet(a, b);
		}
		on = h >= 0.0;
		if (on) {
			top_at = place.xz + lean * h;
			low = h;
			// Куда клонится бок - по трём местам вокруг. Крутизну берём из карты, а не из найденной высоты: у самого верха малая
			// ошибка высоты видна полосами.
			vec2 off = vec2(-1.0, 0.0) * textureLod(lawn_map, (top_at + vec2(0.25, 0.0)) / 128.0, 0.0).r
				+ vec2(0.5, -0.866) * textureLod(lawn_map, (top_at + vec2(-0.125, 0.2165)) / 128.0, 0.0).r
				+ vec2(0.5, 0.866) * textureLod(lawn_map, (top_at + vec2(-0.125, -0.2165)) / 128.0, 0.0).r;
			bend = vec3(off / max(length(off), 0.001), (1.0 - clamp(a + b * h, 0.0, 1.0)) * clamp(tall / LEDGE * 1.6 - 0.6, 0.0, 1.0)); // у ямы свой валик, и подушка там сходит на нет вместе с бликом
		}
	}
	if (on) return vec3(1.0, 1.0, 0.0);
	// Тень дёрна на земле рядом: мягкая вокруг и гуще со стороны от солнца.
	float cast = textureLod(lawn_map, (place.xz + sun_dir.xz / max(sun_dir.y, 0.3) * tall * 0.75) / 128.0, 0.0).r;
	return vec3(0.0, 1.0 - (0.42 * st(0.44, 0.58, cast) + 0.22 * st(0.34, 0.5, here.x)) * tall / LEDGE, 0.0);
}
