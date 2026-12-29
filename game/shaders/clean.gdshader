shader_type spatial;
// Детали построек без всякого рисунка: кирпич, камень, черепица, железо, глина. Цвет у них готов уже в вершинах, и точке считать нечего.
// Картинка та же, что у built, но от вершины к точке едет три числа. Когда ложится снег, их красит built (G.snow).
render_mode skip_vertex_transform, unshaded, fog_disabled, cull_back;
#include "toon.gdshaderinc"

uniform sampler2D shade_map : repeat_disable, filter_linear;
global uniform vec4 shade_x;
global uniform vec4 shade_y;

varying mediump vec3 ready; // готовый цвет вместе с туманом

void vertex() {
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec4 world = MODEL_MATRIX * vec4(VERTEX, 1.0);
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(world.xyz, 1.0));
	vec3 look = CAMERA_POSITION_WORLD - world.xyz;
	float away = length(look);
	vec3 light = fill_at(n, COLOR.a);
	if (amb_light.w > 0.5) light += fires_on(world.xyz, n, COLOR.a);
	vec3 beam = beam_at(n);
	vec3 wet = vec3(0.0);
	// Дальше сорока метров ни теней, ни блика не разглядеть.
	if (distance(world.xz, wide.xz) < 40.0) {
		// Плоские дальние стены и кровли (дробь у вида) не белеют всей плоскостью: у пухлых блестит только край.
		wet = gleam_at(n, look / away, COLOR.a, floor(UV.x + 0.5) == 16.0 ? 4.0 : 1.0) * (fract(UV.x + 0.5) > 0.65 ? 0.22 : 1.0);
		float open = sun_at(shade_map, vec2(dot(world, shade_x), dot(world, shade_y)), world.y, 0.7);
		beam *= open;
		wet *= open;
	}
	ready = mix(film(lin(COLOR.rgb) * (light + beam) + wet), fog_tint.rgb, fog_at(away));
}

void fragment() {
	ALBEDO = ready;
}
