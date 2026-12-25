// Дёрн - круглая подушка выше голой земли. Луч от глаз идёт сквозь слой, где она лежит, и мы ищем, где он в неё упрётся:
// сверху, в круглый бок или мимо, в землю. Сетку земли для этого не ломаем.

uniform sampler2D lawn_map : repeat_enable, filter_linear; // карта дёрна вокруг игрока - Lawn; x - трава, y - высота уступа (0 - карты нет, 0,5 - ровно, 1 - полный)

const float LEDGE = 0.20; // на сколько дёрн выше голой земли, метров
const float ROUND = 0.26; // ширина скруглённого края дёрна
const float REACH = 1.2; // метров в единице карты дёрна

/// Высота подушки долей полной там, где карта говорит m.
float dome(float m) {
	float e = clamp((m - 0.5) * (REACH / ROUND), 0.0, 1.0);
	return sqrt(e * (2.0 - e));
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
		// Идём по лучу сверху вниз, потом два уточнения пополам: иначе бок идёт ступеньками.
		on = false;
		float was = 1.0;
		float h = 1.0;
		for (int i = 0; i < 6; i++) {
			h = 1.0 - float(i) * 0.2;
			float q = textureLod(lawn_map, (place.xz + lean * h) / 128.0, 0.0).r;
			if (q > 0.5 && h <= dome(q)) {
				on = true;
				break;
			}
			was = h;
		}
		if (on) {
			for (int k = 0; k < 2; k++) {
				float mid = 0.5 * (h + was);
				if (mid <= dome(textureLod(lawn_map, (place.xz + lean * mid) / 128.0, 0.0).r)) h = mid; else was = mid;
			}
			top_at = place.xz + lean * h;
			low = h;
			vec2 off = vec2(textureLod(lawn_map, (top_at - vec2(0.25, 0.0)) / 128.0, 0.0).r - textureLod(lawn_map, (top_at + vec2(0.25, 0.0)) / 128.0, 0.0).r,
				textureLod(lawn_map, (top_at - vec2(0.0, 0.25)) / 128.0, 0.0).r - textureLod(lawn_map, (top_at + vec2(0.0, 0.25)) / 128.0, 0.0).r);
			bend = vec3(off / max(length(off), 0.001), sqrt(max(1.0 - h * h, 0.0)));
		}
	}
	if (on) return vec3(1.0, 1.0, 0.0);
	// Тень дёрна на земле рядом: мягкая вокруг и гуще со стороны от солнца.
	float cast = textureLod(lawn_map, (place.xz + sun_dir.xz / max(sun_dir.y, 0.3) * tall * 0.75) / 128.0, 0.0).r;
	return vec3(0.0, 1.0 - (0.42 * st(0.44, 0.58, cast) + 0.22 * st(0.34, 0.5, here.x)) * tall / LEDGE, 0.0);
}
