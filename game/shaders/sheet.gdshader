shader_type canvas_item;
// Готовая картинка мира на весь экран, см. Lens: сглаживание, растяжка и вывод одним проходом. Прежде сглаживала отдельная картинка того же
// размера, и видеочип лишний раз выгружал её в память и читал обратно. Приём - FXAA: по яркости соседей находим край, идём вдоль него в обе
// стороны до его конца и сдвигаем пробу поперёк тем сильнее, чем конец ближе. Край ищем у ближайшей точки мира, а не в растянутой картинке:
// между точками он размыт, и зубцы остались бы. Четырёх шагов хватает: с двенадцатью, как у движка, края те же.
// Картинка сплошная и лежит ниже всего: смешивать её с тем, что под ней, незачем. Цвета и яркости - с половинной точностью, места проб - с полной.
render_mode unshaded, blend_disabled;

uniform float soft = 1.0; // 0 - края не сглаживать

#define bright(at) dot(textureLod(TEXTURE, at, 0.0).rgb, vec3(0.299, 0.587, 0.114))

void fragment() {
	vec2 shift = vec2(0.0);
	if (soft > 0.5) {
	vec2 px = TEXTURE_PIXEL_SIZE;
	vec2 at0 = (floor(UV / px) + 0.5) * px; // ближайшая точка мира
	bool edge = true;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	// Почти везде края нет. Это видно и по одному зелёному, а соседей он отдаёт по четыре за пробу: две пробы вместо четырёх.
	mediump vec4 a4 = textureGather(TEXTURE, at0 + px * 0.5, 1);
	mediump vec4 b4 = textureGather(TEXTURE, at0 - px * 0.5, 1);
	mediump float top = max(max(a4.w, max(a4.x, a4.z)), max(b4.x, b4.z));
	edge = top - min(min(a4.w, min(a4.x, a4.z)), min(b4.x, b4.z)) >= max(0.025, top * 0.10);
#endif
	if (edge) {
	mediump float m = bright(at0);
	mediump float u = bright(at0 + vec2(0.0, px.y));
	mediump float d = bright(at0 - vec2(0.0, px.y));
	mediump float l = bright(at0 - vec2(px.x, 0.0));
	mediump float r = bright(at0 + vec2(px.x, 0.0));
	mediump float hi = max(m, max(max(u, d), max(l, r)));
	mediump float span = hi - min(m, min(min(u, d), min(l, r)));
	if (span >= max(0.0312, hi * 0.125)) {
		mediump float dl = bright(at0 - px);
		mediump float ur = bright(at0 + px);
		mediump float ul = bright(at0 + vec2(-px.x, px.y));
		mediump float dr = bright(at0 + vec2(px.x, -px.y));
		mediump float du = d + u;
		mediump float lr = l + r;
		mediump float across = abs(dl + ul - 2.0 * l) + abs(du - 2.0 * m) * 2.0 + abs(dr + ur - 2.0 * r);
		mediump float along = abs(ur + ul - 2.0 * u) + abs(lr - 2.0 * m) * 2.0 + abs(dl + dr - 2.0 * d);
		bool flat_ = across >= along; // край лежит, а не стоит
		mediump float a = flat_ ? d : l;
		mediump float b = flat_ ? u : r;
		bool first = abs(a - m) >= abs(b - m);
		mediump float enough = 0.25 * max(abs(a - m), abs(b - m));
		mediump float mean = 0.5 * ((first ? a : b) + m);
		vec2 side = (flat_ ? vec2(0.0, px.y) : vec2(px.x, 0.0)) * (first ? -1.0 : 1.0);
		vec2 way = flat_ ? vec2(px.x, 0.0) : vec2(0.0, px.y);
		vec2 at = at0 + side * 0.5;
		float p = 1.0;
		float q = 1.0;
		mediump float e = bright(at - way) - mean;
		mediump float f = bright(at + way) - mean;
		const float STEP[3] = {1.5, 2.5, 5.0};
		for (int i = 0; i < 3; i++) {
			bool go_e = abs(e) < enough;
			bool go_f = abs(f) < enough;
			if (!go_e && !go_f) break;
			if (go_e) {
				p += STEP[i];
				e = bright(at - way * p) - mean;
			}
			if (go_f) {
				q += STEP[i];
				f = bright(at + way * q) - mean;
			}
		}
		// Конец ближе с той стороны, где край сменился в нашу сторону, - там и сдвигаем.
		bool right = ((p < q ? e : f) < 0.0) != (m < mean);
		float move = right ? 0.5 - min(p, q) / (p + q) : 0.0;
		// Одинокие точки и тонкие линии приглушаем по всему окружению.
		mediump float lone = clamp(abs((2.0 * (du + lr) + dl + ul + dr + ur) / 12.0 - m) / span, 0.0, 1.0);
		lone = (3.0 - 2.0 * lone) * lone * lone;
		shift = side * max(move, lone * lone * 0.75);
	}
	}
	}
	COLOR = vec4(textureLod(TEXTURE, UV + shift, 0.0).rgb, 1.0);
}
