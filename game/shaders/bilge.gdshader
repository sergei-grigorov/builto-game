shader_type spatial;
// Вода в трюме: ровная гладь на своём уровне, обрезанная по обводам корпуса.
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled, depth_draw_never;
#include "toon.gdshaderinc"
#include "dry.gdshaderinc"

global uniform vec4 sea;
uniform vec2 part = vec2(-10000.0, 10000.0); // отсек: границы вдоль киля
uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;

varying vec3 w;

void vertex() {
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float along = (hull_inv[0] * vec4(w, 1.0)).x;
	if (along < part.x || along > part.y || !hold(0, w)) discard;
	vec2 q = w.xz * 0.30;
	float a = texture(noise_map, q + vec2(sea.y * 0.05, sea.y * 0.03)).g - texture(noise_map, q * 0.8 - vec2(sea.y * 0.04, 0.0)).g;
	vec3 c = mix(vec3(0.110, 0.470, 0.500), vec3(0.06, 0.17, 0.34), sea.z);
	c += vec3(0.20, 0.30, 0.27) * (1.0 - sea.z * 0.7) * clamp(1.0 - abs(a) * 16.0, 0.0, 1.0);
	ALBEDO = mix(lin(c), fog_tint.rgb, fog_at(length(w - CAMERA_POSITION_WORLD)));
	ALPHA = 0.86;
}
