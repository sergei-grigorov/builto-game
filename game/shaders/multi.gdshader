shader_type spatial;
// То же для множеств: деревья, кусты, трава.
render_mode specular_disabled, cull_back;
#include "thing.gdshaderinc"

global uniform vec4 wide; // xz - где игрок, y - дальность травы, w - время суток
uniform vec4 hole = vec4(0.0); // дальние деревья прячутся там, где уже стоят ближние

void vertex() {
	kind = floor(UV.x + 0.5);
	vec4 col = COLOR;
	float show = sway(VERTEX, col, UV, MODEL_MATRIX, kind, TIME);
	vec3 base = MODEL_MATRIX[3].xyz;
	if (kind == 4.0) {
		// Трава вырастает плавно по мере приближения, без скачка.
		VERTEX *= 1.0 - st(wide.y * 0.70, wide.y, distance(base.xz, wide.xz));
	}
	if (base.x > hole.x && base.z > hole.y && base.x < hole.z && base.z < hole.w) show = 0.0;
	COLOR = col;
	VERTEX *= step(0.001, show);
	spot = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	face = NORMAL;
	world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	up = world_n.y;
	away = -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z;
}

void fragment() {
	vec3 c = paint_thing(COLOR.rgb, normalize(world_n));
	if (kind == 4.0) c = mix(c, vec3(0.80, 0.62, 0.24) * (0.4 + dot(c, vec3(0.35))), season_a.w * 0.6);
	ALBEDO = lin(snow_on(c, season_b.x * (kind == 4.0 ? 0.6 : 1.0)));
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		// Свет ровный, наклон грани не важен; чужая тень ложится на всё, кроме листвы.
		DIFFUSE_LIGHT += (drawn(kind) ? 1.0 : cast_shadow(NORMAL, LIGHT, ATTENUATION)) * LIGHT_COLOR / PI;
	} else {
		DIFFUSE_LIGHT += glow_bands(dot(NORMAL, LIGHT), ATTENUATION) * LIGHT_COLOR / PI;
	}
}
