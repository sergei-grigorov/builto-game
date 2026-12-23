shader_type spatial;
// Общий материал мира: цвет в вершинах, вид листвы в UV.x, качание в UV.y.
render_mode diffuse_lambert_wrap, specular_disabled, cull_back;

global uniform vec4 season_a; // цвет осенней листвы, w - сколько осени 0..1
global uniform vec4 season_b; // x - сколько снега лежит, y - листва опала 0..1, z - ветер, w - ночь
instance uniform vec4 tint : source_color = vec4(1.0);

uniform float plain = 0.0; // 1 - только цвет tint, без рисунка

varying flat float kind;
varying float up;

void vertex() {
	kind = floor(UV.x + 0.5);
	vec3 base = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float ph = base.x * 0.35 + base.z * 0.27;
	float amp = UV.y * season_b.z * (kind == 4.0 ? 0.10 : 0.07);
	if (kind >= 1.0 && kind <= 4.0) {
		vec3 d = vec3(sin(TIME * 1.7 + ph + w.y * 0.8), 0.0, cos(TIME * 1.3 + ph * 1.3 + w.x)) * amp;
		VERTEX += (vec4(d, 0.0) * MODEL_MATRIX).xyz / max(0.01, dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz));
	}
	if (kind == 5.0) {
		VERTEX.xz += vec2(sin(TIME * 9.0 + VERTEX.y * 14.0 + ph * 9.0), cos(TIME * 7.6 + VERTEX.y * 11.0 + ph * 5.0)) * 0.035 * UV.y;
		VERTEX.y *= 1.0 + 0.10 * sin(TIME * 11.0 + ph * 7.0) * UV.y;
	}
	if (kind == 1.0) {
		// Осенью листва желтеет, у каждого дерева в свой срок; потом опадает.
		float own = fract(base.x * 0.137 + base.z * 0.093);
		float a = smoothstep(own * 0.5, own * 0.5 + 0.5, season_a.w);
		float l = dot(COLOR.rgb, vec3(0.35, 0.5, 0.15));
		vec3 c = mix(season_a.rgb, vec3(0.96, 0.78, 0.26), fract(own * 7.3)) * (0.45 + l * 1.35);
		COLOR.rgb = mix(COLOR.rgb, c, a);
		float gone = step(COLOR.a * 0.72 + own * 0.26 + 0.01, season_b.y);
		VERTEX *= 1.0 - gone;
	}
	up = (MODEL_NORMAL_MATRIX * NORMAL).y;
}

void fragment() {
	vec3 c = pow(mix(COLOR.rgb, vec3(1.0), plain) * tint.rgb, vec3(2.2));
	float snow = season_b.x * smoothstep(0.35, 0.75, up) * step(0.5, tint.a);
	c = mix(c, vec3(0.82, 0.88, 0.95), kind == 5.0 ? 0.0 : snow * (kind == 4.0 ? 0.35 : 0.92));
	if (kind == 5.0) {
		ALBEDO = vec3(0.0);
		EMISSION = c * (1.7 + season_b.w * 1.3);
	} else {
		ALBEDO = c;
	}
	float leaf = kind >= 1.0 && kind <= 4.0 ? 1.0 : 0.0;
	ROUGHNESS = mix(0.3, 0.75, leaf);
	BACKLIGHT = c * leaf * 0.5;
}
