shader_type spatial;
// Щепа, пыль, капли: один цвет под общим светом.
render_mode unshaded, fog_disabled, shadows_disabled;
#include "toon.gdshaderinc"
uniform vec4 paint : source_color = vec4(1.0);

void fragment() {
	ALBEDO = paint.rgb * (amb_light.rgb + sun_light.rgb);
}
