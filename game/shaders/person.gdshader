shader_type spatial;
// Человек и руки игрока: 6 рубаха, 7 штаны или юбка, 8 кожа, 9 волосы.
render_mode diffuse_lambert_wrap, specular_disabled, cull_disabled;

instance uniform vec4 shirt : source_color = vec4(0.42, 0.47, 0.29, 1.0);
instance uniform vec4 pants : source_color = vec4(0.38, 0.29, 0.22, 1.0);
instance uniform vec4 skin : source_color = vec4(1.0);
instance uniform vec4 hair : source_color = vec4(0.30, 0.20, 0.13, 1.0);

varying flat float kind;

void vertex() { kind = floor(UV.x + 0.5); }

void fragment() {
	vec3 t = kind == 6.0 ? shirt.rgb : kind == 7.0 ? pants.rgb : kind == 8.0 ? skin.rgb : kind == 9.0 ? hair.rgb : vec3(1.0);
	ALBEDO = pow(COLOR.rgb, vec3(2.2)) * t;
	ROUGHNESS = 0.45;
}
