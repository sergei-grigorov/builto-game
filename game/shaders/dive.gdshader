shader_type spatial;
// Кромка воды на стекле: пока глаза у самой поверхности, нижняя часть кадра уже под водой. Край живой -
// с бликом и тенью, как плёнка на линзе. После выныривания по стеклу стекают капли.
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled, depth_draw_never, depth_test_disabled;
#include "toon.gdshaderinc"

uniform vec4 edge; // x - высота воды у глаз, y - густота под водой, z - капли 0..1, w - время
uniform vec3 deep : source_color = vec3(0.30, 0.74, 0.75);
varying vec3 ray;

vec3 through(mat4 inv, mat4 view, vec2 at) {
	vec4 v = inv * vec4(at, 1.0, 1.0);
	return mat3(view) * (v.xyz / -v.z);
}

void vertex() {
	vec2 at = VERTEX.xy;
	ray = through(INV_PROJECTION_MATRIX, INV_VIEW_MATRIX, at);
	if (edge.z <= 0.01) {
		// Капель нет - выше кромки рисовать нечего: край листа опускаем до неё, с запасом на рябь.
		float top = (edge.x + 0.02 - CAMERA_POSITION_WORLD.y) * 4.0;
		float low = through(INV_PROJECTION_MATRIX, INV_VIEW_MATRIX, vec2(at.x, -at.y)).y;
		if (ray.y > top && ray.y > low) {
			at.y *= clamp((top - low) / (ray.y - low), 0.0, 1.0) * 2.0 - 1.0;
			ray = through(INV_PROJECTION_MATRIX, INV_VIEW_MATRIX, at);
		}
	}
	POSITION = vec4(at, 1.0, 1.0);
}

void fragment() {
	// Стекло в четверти метра от глаз: где на нём проходит вода.
	vec3 at = CAMERA_POSITION_WORLD + ray * 0.25;
	float t = edge.w;
	float d = edge.x - at.y + 0.0045 * sin(at.x * 23.0 + t * 2.3) + 0.0045 * sin(at.z * 19.0 - t * 1.9) + 0.0022 * sin((at.x - at.z) * 61.0 + t * 4.0) + 0.0012 * sin((at.x + at.z) * 140.0 - t * 5.0);
	float px = max(fwidth(d), 0.0001);
	float under = clamp(d / px + 0.5, 0.0, 1.0);
	float glint = clamp((0.0022 + 0.0012 * sin((at.x + at.z) * 33.0 + t) - abs(d - 0.0030)) / px + 0.5, 0.0, 1.0);
	float dark = clamp((0.0020 - abs(d + 0.0014)) / px + 0.5, 0.0, 1.0);
	float second = clamp((0.0007 - abs(d - 0.0120)) / px + 0.5, 0.0, 1.0);
	vec3 c = lin(deep) * (amb_light.rgb + sun_light.rgb) * (1.0 + 0.4 * clamp(1.0 - d * 9.0, 0.0, 1.0));
	float al = under * edge.y * mix(0.62, 1.0, clamp(d * 5.0, 0.0, 1.0));
	vec3 lit = lin(vec3(0.86, 1.0, 0.98)) * (amb_light.rgb + sun_light.rgb);
	float line = max(glint, second * 0.45) * clamp(edge.y * 3.0, 0.0, 1.0);
	c = mix(c, lit, line);
	al = max(al, line * 0.9);
	c = mix(c, c * 0.35, dark * (1.0 - glint));
	al = max(al, dark * 0.45 * clamp(edge.y * 3.0, 0.0, 1.0));
	if (edge.z > 0.01) {
		// Капли: крупные стоят, мелкие сползают.
		vec2 q = SCREEN_UV * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0) * 5.0;
		q.y -= (1.0 - edge.z) * (0.5 + 1.2 * fract(sin(floor(q.x) * 91.7) * 37.3));
		vec2 cell = floor(q);
		float r = fract(sin(dot(cell, vec2(12.71, 31.17))) * 4375.85);
		vec2 o = fract(q) - 0.5 - (vec2(r, fract(r * 7.3)) - 0.5) * 0.5;
		o.y *= o.y > 0.0 ? 1.0 : 0.72;
		float R = (0.05 + 0.10 * fract(r * 3.7)) * step(0.45, r) * edge.z;
		float drop = clamp((R - length(o)) / 0.012, 0.0, 1.0);
		float rim = drop * clamp((length(o) - R * 0.62) / 0.014, 0.0, 1.0);
		float shine_ = clamp((R * 0.24 - length(o + vec2(R * 0.32))) / 0.008, 0.0, 1.0);
		c = mix(c, mix(lit * 0.55, lit, shine_), drop * (1.0 - under));
		al = max(al, max(drop * 0.10 + rim * 0.34, shine_ * 0.85) * edge.z * (1.0 - under));
	}
	ALBEDO = c;
	ALPHA = al;
}
