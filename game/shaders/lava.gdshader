shader_type spatial;
// Лава: тёмная корка плывёт по светящейся каше.
render_mode unshaded, fog_disabled, cull_disabled, shadows_disabled;
#include "toon.gdshaderinc"
uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;
varying vec3 w;

void vertex() {
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 q = w.xz * 0.055 + vec2(0.006, 0.004) * TIME;
	vec2 bend = texture(noise_map, q * 1.7).rg - 0.5;
	float a = texture(noise_map, q + bend * 0.16).r;
	vec3 c = mix(vec3(0.98, 0.36, 0.08), vec3(0.30, 0.11, 0.09), st(0.50, 0.54, a));
	c = mix(vec3(1.0, 0.80, 0.26), c, st(0.40, 0.44, a));
	ALBEDO = lin(c);
}
