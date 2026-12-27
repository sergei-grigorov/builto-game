shader_type spatial;
// Оконное стекло: днём голубеет от неба, ночью темнеет вместе с ним, а у горящего рядом огня теплеет. С улицы днём оно плотнее и
// темнее: в комнате темно, и на светлой стене окно без этого казалось пустой рамой. Где улица, говорит COLOR.a, см. Fitted._mold.
render_mode unshaded, fog_disabled, shadows_disabled, depth_draw_never, cull_back;
#include "toon.gdshaderinc"

varying flat vec4 pane;

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 sky = min((sun_light.rgb + amb_light.rgb) / vec3(1.03, 1.0, 0.96), vec3(1.0));
	float day = clamp(sky.g * 1.4, 0.0, 1.0);
	float street = COLOR.a * day;
	pane = vec4(lin(mix(vec3(0.50, 0.72, 0.79), vec3(0.36, 0.55, 0.64), street)) * sky, mix(mix(0.34, 0.46, day), 0.74, street));
	if (amb_light.w > 0.5) pane.rgb += min(fires(at), vec3(1.0)) * vec3(0.30, 0.17, 0.06) * (1.0 - 0.8 * day);
	pane = mix(pane, vec4(fog_tint.rgb, pane.a), fog_at(distance(at, CAMERA_POSITION_WORLD)));
}

void fragment() {
	ALBEDO = pane.rgb;
	ALPHA = pane.a;
}
