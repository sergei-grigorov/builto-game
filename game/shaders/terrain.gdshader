shader_type spatial;
// Земля: мягкая почва, гранёный камень, трава меняется с сезоном.
render_mode diffuse_lambert_wrap, specular_disabled, cull_back;

global uniform vec4 season_a;
global uniform vec4 season_b;
uniform vec4 hole = vec4(0.0); // для дальних плиток: где уже есть подробная земля (x0, z0, x1, z1)

varying float up;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (w.x > hole.x && w.z > hole.y && w.x < hole.z && w.z < hole.w) VERTEX.y -= 60.0;
	up = NORMAL.y;
}

void fragment() {
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	float hard = clamp(UV.y, 0.0, 1.0);
	if (UV.y > 0.5) {
		vec3 n = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
		NORMAL = normalize(mix(NORMAL, dot(n, NORMAL) < 0.0 ? -n : n, 0.8 * hard));
	}
	vec3 autumn = pow(vec3(0.68, 0.55, 0.26), vec3(2.2)) * (0.55 + dot(c, vec3(2.4)));
	c = mix(c, autumn, UV.x * season_a.w * 0.75);
	float snow = season_b.x * smoothstep(0.45, 0.72, up);
	c = mix(c, vec3(0.80, 0.87, 0.95), snow);
	ALBEDO = c;
	if (UV.y > 1.5) EMISSION = c * 0.9;
	ROUGHNESS = 0.35;
}
