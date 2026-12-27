// Смена подробности по одной вещи, а не рядами: у каждого дерева, куста и камня своё расстояние, на котором его ступень сменяется
// следующей. Соседние ступени считают его одинаково, поэтому дерево всегда нарисовано ровно одно. Включать после toon.gdshaderinc.
uniform vec3 span = vec3(0.0); // x, y - с какого и до какого расстояния видна эта ступень, z - за сколько до конца начинает уменьшаться; y = 0 - видна всегда

/// Расстояние до вещи с её собственной поправкой: до 16% ближе настоящего (Flora.OWN).
float reach_of(vec2 at) {
	return distance(at, wide.xz) * (1.0 - 0.16 * fract(dot(at, vec2(1.0015, 1.4108))));
}

// Два ближних корпуса на плаву: место xz и нос (xz единичный), в ark_c - половины длины и ширины. Кувшинки и травы под корпусом нет:
// он раздвинул её, а иначе она росла бы сквозь днище в трюм.
global uniform vec4 ark_a;
global uniform vec4 ark_b;
global uniform vec4 ark_c;

float parted(vec2 at, vec4 ark, vec2 half_) {
	if (half_.x < 0.1) return 1.0;
	vec2 d = at - ark.xy;
	vec2 q = abs(vec2(dot(d, ark.zw), dot(d, vec2(-ark.w, ark.z)))) / half_;
	return st(0.94, 1.12, q.y + q.x * q.x * q.x * q.x * 0.9);
}

/// Во сколько раз уменьшить вещь: 1 - видна целиком, 0 - рисует другая ступень.
float seen(vec2 at) {
	if (span.y <= 0.0) return 1.0; // детали самого судна рисуются тем же шейдером: их вырез не касается
	float open = parted(at, ark_a, ark_c.xy) * parted(at, ark_b, ark_c.zw);
	float e = reach_of(at);
	return e < span.x || e >= span.y ? 0.0 : open * (span.z > 0.0 ? 1.0 - st(span.y - span.z, span.y, e) : 1.0);
}
