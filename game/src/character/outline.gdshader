shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;
// Коричневый контур: та же модель, чуть раздутая и вывернутая. Прозрачность вершины - толщина:
// у глаз, пуговиц и прочих мелочей контура нет.

uniform vec3 ink : source_color = vec3(0.29, 0.145, 0.06);
uniform float width = 0.0028; ///< В долях расстояния до камеры.
uniform float front : hint_range(0.0, 1.0) = 0.0;

void vertex() {
	vec4 place = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float away = max(-place.z, 0.05);
	place.xyz += normalize(MODELVIEW_NORMAL_MATRIX * NORMAL) * width * away * COLOR.a;
	POSITION = PROJECTION_MATRIX * place;
	POSITION.z = mix(POSITION.z, POSITION.w, front);
	if (COLOR.a <= 0.0) {
		POSITION = vec4(0.0, 0.0, -2.0, 1.0);
	}
}

void fragment() {
	ALBEDO = ink;
}
