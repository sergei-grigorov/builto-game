shader_type spatial;
// Пучки травы у ног. Их в поле зрения тысячи, поэтому вершина считает только то, что нужно траве, а точка берёт готовый цвет. Формулы те же,
// что у вида 4 в leaf.gdshader; зимой, когда на траве лежит снег, её красит он, см. G.snow.
render_mode skip_vertex_transform, unshaded, fog_disabled, cull_back;
#include "toon.gdshaderinc"
#include "sway.gdshaderinc"

varying mediump vec3 ready; // готовый цвет вместе с туманом

void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	// Трава вырастает плавно по мере приближения, без скачка. За кругом её нет, и считать там нечего.
	float grown = 1.0 - st(wide.y * 0.70, wide.y, distance(base.xz, wide.xz));
	if (grown < 0.001) {
		POSITION = vec4(0.0, 0.0, -2.0, 1.0);
		ready = vec3(0.0);
	} else {
		vec4 col = COLOR;
		sway(VERTEX, col, UV, MODEL_MATRIX, 4.0, TIME);
		VERTEX *= grown;
		col.rgb = mix(col.rgb, vec3(0.80, 0.62, 0.24) * (0.4 + dot(col.rgb, vec3(0.35))), season_a.w * 0.6);
		vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
		vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(world, 1.0));
		// Травинки тонкие: свет на них такой же, как на земле под ними.
		vec3 form = normalize(n + vec3(0.0, 1.6, 0.0));
		vec3 light = fill_at(form, col.a) + beam_at(form);
		if (amb_light.w > 0.5) light += fires_on(world, n, col.a);
		ready = shine(col.rgb, light, fog_at(distance(CAMERA_POSITION_WORLD, world)));
	}
}

void fragment() {
	ALBEDO = ready;
}
