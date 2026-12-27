// Где вода не рисуется: внутри корпусов ближайших судов. Обводы запечены в картинку (src/build/bilge.gd).
uniform int hulls = 0;
uniform mat4 hull_inv[3];
uniform vec4 hull_box[3]; // начало по двум осям и единица, делённая на размах
uniform vec4 hull_kind = vec4(0.0); // 1 - судно на киле: полуширина по длине и высоте; 0 - дно и борт по плану
uniform sampler2D hull0 : repeat_disable, filter_linear, hint_default_black;
uniform sampler2D hull1 : repeat_disable, filter_linear, hint_default_black;
uniform sampler2D hull2 : repeat_disable, filter_linear, hint_default_black;

/// q - точка в осях корпуса i: перевод линейный, поэтому считается в вершинах.
bool hold(int i, vec3 q) {
	bool keel = hull_kind[i] > 0.5;
	vec2 m = (vec2(q.x, keel ? q.y : q.z) - hull_box[i].xy) * hull_box[i].zw;
	if (m.x < 0.0 || m.y < 0.0 || m.x > 1.0 || m.y > 1.0) return false;
	if (keel) {
		// Обводы замерены в серединах точек, от первой до последней: без поправки низ корпуса выходил уже борта, и море виднелось изнутри.
		const vec2 n = vec2(96.0, 40.0); // Bilge.W и Bilge.H: картинки судов на киле одного размера
		m = (m * (n - 1.0) + 0.5) / n;
	}
	vec4 d = i == 0 ? textureLod(hull0, m, 0.0) : i == 1 ? textureLod(hull1, m, 0.0) : textureLod(hull2, m, 0.0);
	if (keel) return abs(q.z) < d.r + 0.045 && q.y < d.g;
	return d.b > 0.42 && q.y > d.r / max(d.b, 0.01) - 0.45 && q.y < d.g / max(d.b, 0.01) + 0.1;
}
