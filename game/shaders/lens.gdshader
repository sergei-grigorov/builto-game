shader_type canvas_item;
// Картинка мира ложится на экран: растягивается и сразу сглаживается по краям, одним проходом, см. Lens. Приём - FXAA для приставок:
// четыре пробы по углам, и только на краю ещё четыре вдоль него.
render_mode unshaded, blend_disabled;

uniform bool soft = true;

float bright(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

void fragment() {
	vec3 c = textureLod(TEXTURE, UV, 0.0).rgb;
	if (soft) {
		vec2 px = TEXTURE_PIXEL_SIZE;
		float a = bright(textureLod(TEXTURE, UV + vec2(-0.5, -0.5) * px, 0.0).rgb);
		float b = bright(textureLod(TEXTURE, UV + vec2(0.5, -0.5) * px, 0.0).rgb);
		float d = bright(textureLod(TEXTURE, UV + vec2(-0.5, 0.5) * px, 0.0).rgb);
		float e = bright(textureLod(TEXTURE, UV + vec2(0.5, 0.5) * px, 0.0).rgb);
		float m = bright(c);
		float lo = min(m, min(min(a, b), min(d, e)));
		float hi = max(m, max(max(a, b), max(d, e)));
		if (hi - lo > max(0.03, hi * 0.11)) {
			// Вдоль края: поперёк него яркость меняется, вдоль - нет.
			vec2 way = vec2(d + e - a - b, a + d - b - e);
			float dull = max((a + b + d + e) * 0.03, 0.008);
			way = clamp(way / (min(abs(way.x), abs(way.y)) + dull), vec2(-6.0), vec2(6.0)) * px;
			vec3 near = (textureLod(TEXTURE, UV - way / 6.0, 0.0).rgb + textureLod(TEXTURE, UV + way / 6.0, 0.0).rgb) * 0.5;
			vec3 wide = near * 0.5 + (textureLod(TEXTURE, UV - way * 0.5, 0.0).rgb + textureLod(TEXTURE, UV + way * 0.5, 0.0).rgb) * 0.25;
			float w = bright(wide);
			c = w < lo || w > hi ? near : wide;
		}
	}
	COLOR = vec4(c, 1.0);
}
