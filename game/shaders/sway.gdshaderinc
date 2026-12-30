// Как живут растения: ветер, осень, листопад. Включать после toon.gdshaderinc.

/// Ветер, осень и листопад. Возвращает 0, если вершину надо спрятать.
float sway(inout vec3 v, inout vec4 col, vec2 uv, mat4 mm, float k, float time) {
	vec3 base = mm[3].xyz;
	float ph = base.x * 0.35 + base.z * 0.27;
	if (k >= 1.0 && k <= 4.0 || k == 15.0) {
		vec3 w = (mm * vec4(v, 1.0)).xyz;
		float amp = uv.y * season_b.z * (k == 4.0 ? 0.08 : 0.06);
		vec3 d = vec3(sin(time * 1.7 + ph + w.y * 0.8), 0.0, cos(time * 1.3 + ph * 1.3 + w.x)) * amp;
		v += (vec4(d, 0.0) * mm).xyz / max(0.01, dot(mm[0].xyz, mm[0].xyz));
	}
	if (k == 5.0) {
		v.xz += vec2(sin(time * 8.0 + v.y * 9.0 + ph * 9.0), cos(time * 6.6 + v.y * 7.0 + ph * 5.0)) * 0.05 * uv.y;
		v.y *= 1.0 + 0.09 * sin(time * 9.0 + ph * 7.0) * uv.y;
	}
	if (k == 1.0) {
		// Осенью желтеет каждое дерево в свой срок, потом так же по одному облетают.
		if (season_a.w < 0.001 && season_b.y < 0.02) return 1.0; // весной и летом крона как нарисована
		float own = fract(base.x * 0.137 + base.z * 0.093);
		float a = st(own * 0.5, own * 0.5 + 0.5, season_a.w);
		vec3 c = mix(vec3(0.90, 0.52, 0.16), vec3(0.95, 0.76, 0.20), fract(own * 7.3));
		c = mix(c, vec3(0.82, 0.32, 0.16), step(0.78, fract(own * 3.1)));
		col.rgb = mix(col.rgb, c * (0.35 + 0.65 * dot(col.rgb, vec3(0.6, 0.9, 0.4))), a);
		return 1.0 - st(own * 0.80, own * 0.80 + 0.10, season_b.y - 0.02);
	}
	if (k == 21.0) return step(0.5, season_a.x) * (1.0 - step(0.02, season_b.y)); // плоды висят, когда поспели, и пока есть листва
	return 1.0;
}

/// Доля круга без арктангенса: 0..1 вокруг оси.
float turn_of(vec2 p) {
	float t = p.y / (abs(p.x) + abs(p.y) + 0.0001);
	return (p.x >= 0.0 ? t : 2.0 - t) * 0.25;
}
