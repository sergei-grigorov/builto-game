shader_type spatial;
// Лава: густая каша медленно дышит, сверху плывут остывшие плиты корки с поднятыми краями, по трещинам светится жар.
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
	float b = texture(noise_map, q + vec2(-0.012, 0.010)).r; // чуть выше по свету: край плиты поднят
	float c = texture(noise_map, w.xz * 0.12 + drift * 1.6 + bend * 0.35).g;
	float plate = st(0.485, 0.525, a);
	float seam = clamp(1.0 - abs(c - 0.5) * 17.0, 0.0, 1.0) * st(0.72, 0.52, 1.0 - a + 0.22); // трещины по корке
	float beat = 0.5 + 0.5 * sin(TIME * 0.7 + bend.x * 14.0);
	// В открытом жаре свои струи: ярче в глубине, темнее там, где уже схватывается, и мелкие льдины корки.
	float melt = 0.44 + 0.34 * st(0.49, 0.22, a) + (c - 0.5) * 1.5 + 0.12 * beat;
	float flake = st(0.60, 0.625, c) * st(0.30, 0.42, a);
	plate = max(plate, flake * 0.92);
	float heat = (1.0 - plate) * melt + plate * seam * (0.45 + 0.35 * beat);
	// Жар тремя мазками: малиновый, рыжий, жёлтый.
	vec3 hot = mix(vec3(0.55, 0.10, 0.08), vec3(0.96, 0.34, 0.07), st(0.18, 0.46, heat));
	hot = mix(hot, vec3(1.0, 0.62, 0.15), st(0.62, 0.72, heat));
	hot = mix(hot, vec3(1.0, 0.88, 0.45), st(0.98, 1.08, heat));
	float rise = clamp((a - b) * 16.0, -1.0, 1.0);
	vec3 crust = vec3(0.27, 0.17, 0.19) * (1.0 + rise * 0.55) + vec3(0.30, 0.07, 0.02) * (1.0 - st(0.525, 0.60, a));
	ALBEDO = lin(mix(hot, crust, plate * (1.0 - clamp(seam * 1.4, 0.0, 1.0))));
}
