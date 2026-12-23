shader_type spatial;
// То же для MultiMesh: цвет экземпляра умножается на цвет вершины.
render_mode diffuse_lambert_wrap, specular_disabled, cull_back;

global uniform vec4 season_a;
global uniform vec4 season_b;
global uniform vec4 wide; // xz - где игрок, y - дальность травы, w - время суток

uniform vec4 hole = vec4(0.0); // дальние деревья прячутся там, где уже стоят ближние

varying flat float kind;
varying float up;

void vertex() {
	kind = floor(UV.x + 0.5);
	vec3 base = MODEL_MATRIX[3].xyz;
	float ph = base.x * 0.35 + base.z * 0.27;
	if (kind >= 1.0 && kind <= 4.0) {
		vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float amp = UV.y * season_b.z * (kind == 4.0 ? 0.10 : 0.07);
		vec3 d = vec3(sin(TIME * 1.7 + ph + w.y * 0.8), 0.0, cos(TIME * 1.3 + ph * 1.3 + w.x)) * amp;
		VERTEX += (vec4(d, 0.0) * MODEL_MATRIX).xyz / max(0.01, dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz));
	}
	if (kind == 1.0) {
		float own = fract(base.x * 0.137 + base.z * 0.093);
		float a = smoothstep(own * 0.5, own * 0.5 + 0.5, season_a.w);
		float l = dot(COLOR.rgb, vec3(0.35, 0.5, 0.15));
		vec3 c = mix(season_a.rgb, vec3(0.96, 0.78, 0.26), fract(own * 7.3)) * (0.45 + l * 1.35);
		COLOR.rgb = mix(COLOR.rgb, c, a);
		float gone = step(COLOR.a * 0.72 + own * 0.26 + 0.01, season_b.y);
		VERTEX *= 1.0 - gone;
	}
	if (kind == 4.0) {
		// Трава вырастает плавно по мере приближения, без скачка.
		float far = distance(base.xz, wide.xz);
		VERTEX *= smoothstep(wide.y, wide.y * 0.72, far);
	}
	if (base.x > hole.x && base.z > hole.y && base.x < hole.z && base.z < hole.w) VERTEX *= 0.0;
	up = (MODEL_NORMAL_MATRIX * NORMAL).y;
}

void fragment() {
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	if (kind == 4.0) c = mix(c, pow(season_a.rgb, vec3(2.2)) * 0.8 * dot(c, vec3(2.2)), season_a.w * 0.45);
	float snow = season_b.x * smoothstep(0.35, 0.75, up);
	c = mix(c, vec3(0.82, 0.88, 0.95), kind == 5.0 ? 0.0 : snow * (kind == 4.0 ? 0.55 : 0.92));
	float leaf = kind >= 1.0 && kind <= 4.0 ? 1.0 : 0.0;
	ALBEDO = c;
	ROUGHNESS = mix(0.3, 0.75, leaf);
	BACKLIGHT = c * leaf * 0.5;
}
