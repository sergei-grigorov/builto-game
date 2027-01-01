shader_type spatial;
// Вода в трюме: ровная гладь на своём уровне, обрезанная по обводам корпуса.
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled, depth_draw_never;
#include "toon.gdshaderinc"
#include "dry.gdshaderinc"

global uniform vec4 sea;
uniform vec2 part = vec2(-10000.0, 10000.0); // отсек: границы вдоль киля
uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;
uniform float cover = 1.0; // какая доля настила уже в воде: сперва лужи, потом сплошная гладь

varying vec3 w;
varying vec3 berth; // то же в осях корпуса

void vertex() {
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	berth = (hull_inv[0] * vec4(w, 1.0)).xyz;
}

void fragment() {
	if (berth.x < part.x || berth.x > part.y || !hold(0, berth)) discard;
	float rim = 1.0;
	if (cover < 0.999) {
		// Лужа лежит на досках и едет вместе с лодкой, а края её дышат.
		float n = texture(noise_map, berth.xz * vec2(0.22, 0.34) + vec2(0.0, sea.y * 0.004)).g;
		float d = cover * 1.15 - 0.08 - n;
		if (d < 0.0) discard;
		rim = smoothstep(0.0, 0.10, d);
	}
	vec2 q = w.xz * 0.30;
	float a = texture(noise_map, q + vec2(sea.y * 0.05, sea.y * 0.03)).g - texture(noise_map, q * 0.8 - vec2(sea.y * 0.04, 0.0)).g;
	vec3 c = mix(vec3(0.150, 0.560, 0.640), vec3(0.06, 0.18, 0.36), sea.z);
	c += vec3(0.16, 0.24, 0.20) * (1.0 - sea.z * 0.7) * st(1.0, 0.0, abs(a) * 9.0);
	ALBEDO = mix(lin(c), fog_tint.rgb, fog_at(length(w - CAMERA_POSITION_WORLD)));
	ALBEDO += 0.10 * (1.0 - rim);
	ALPHA = mix(0.55, 0.86, rim);
}
