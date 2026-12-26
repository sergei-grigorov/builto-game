shader_type spatial;
// Лава: густая каша медленно дышит, сверху плывут пухлые остывшие плиты с завальцованными краями, по щелям светится жар.
render_mode unshaded, fog_disabled, cull_disabled, shadows_disabled;
#include "toon.gdshaderinc"
uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;
varying vec3 w;

void vertex() {
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Пучится и опадает, как кисель.
	float a = textureLod(noise_map, w.xz * 0.031 + vec2(TIME * 0.006, -TIME * 0.004), 1.0).r - 0.5;
	VERTEX.y += a * 0.55 + 0.05 * sin(TIME * 0.9 + w.x * 0.7 + w.z * 0.5);
}

void fragment() {
	vec2 drift = vec2(0.008, 0.005) * TIME;
	vec2 bend = texture(noise_map, w.xz * 0.045 - drift * 0.7).rg - 0.5;
	vec2 q = w.xz * 0.036 + drift + bend * 0.20;
	float a = texture(noise_map, q).r;
	float b = texture(noise_map, q + vec2(-0.016, 0.013)).r; // чуть выше по свету: край плиты поднят
	float c = texture(noise_map, w.xz * 0.12 + drift * 1.6 + bend * 0.35).g;
	// Плита: ясный край, дальше горкой к середине.
	float body = (a - 0.485) * 9.0;
	float plate = clamp(body * 3.2 + 0.5, 0.0, 1.0);
	float dome = st(0.0, 1.0, body);
	float beat = 0.5 + 0.5 * sin(TIME * 0.7 + bend.x * 14.0);
	// Жар: рыжая густая краска, к серёдке протоков желтее, у самых плит малиновее.
	float heat = 0.46 + 0.50 * st(0.49, 0.24, a) + (c - 0.5) * 0.85 + 0.10 * beat;
	vec3 hot = mix(vec3(0.80, 0.20, 0.10), vec3(1.0, 0.47, 0.12), st(0.20, 0.55, heat));
	hot = mix(hot, vec3(1.0, 0.76, 0.27), st(0.62, 0.92, heat));
	hot = mix(hot, vec3(1.0, 0.92, 0.55), st(0.98, 1.20, heat));
	// Корка: тёплый лиловый камень, свет обнимает выпуклость, снизу подсвечен жаром.
	float lit = clamp((a - b) * 11.0 + 0.5, 0.0, 1.0);
	vec3 crust = mix(vec3(0.27, 0.17, 0.21), vec3(0.50, 0.36, 0.37), lit * (0.35 + 0.65 * dome));
	crust += vec3(0.62, 0.20, 0.05) * (1.0 - dome) * (0.65 + 0.35 * beat) + vec3(0.06, 0.03, 0.04) * (c - 0.5);
	ALBEDO = lin(mix(hot, crust, plate));
}
