shader_type spatial;
// Даль: деревья, рощи, дома и дым - нарисованные картинки (tools/make_far.gd), всегда повёрнутые к игроку.
// INSTANCE_CUSTOM: x - номер картинки, y - зеркально или нет, z - где растёт осенью свой цвет, w - вид: 0 листва, 1 хвоя, 2 дом, 3 дым.
render_mode unshaded, fog_disabled, cull_disabled, shadows_disabled, skip_vertex_transform;
#include "toon.gdshaderinc"

uniform sampler2D sheet : repeat_disable, filter_linear_mipmap;
uniform vec4 cells[32]; // место на листе
uniform vec4 hole = vec4(0.0); // где уже стоят настоящие
uniform float haze = 0.86; // даль не тонет в дымке целиком

varying vec3 tint;
varying vec3 rust; // во что осенью перекрашивается листва
varying float mist;
varying flat float leaf;

void vertex() {
	int id = int(INSTANCE_CUSTOM.x + 0.5);
	vec3 base = MODEL_MATRIX[3].xyz;
	vec2 size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	vec3 to = CAMERA_POSITION_WORLD - base;
	float dist = length(to);
	vec3 side = normalize(vec3(to.z, 0.0, -to.x) + vec3(0.0001, 0.0, 0.0));
	// Сверху картинка слегка запрокидывается, чтобы лес не превращался в щётку.
	vec3 up = normalize(mix(vec3(0.0, 1.0, 0.0), normalize(cross(normalize(to), side)) * sign(cross(normalize(to), side).y + 0.0001), clamp(to.y / dist * 1.2 - 0.15, 0.0, 0.75)));
	vec3 p = base + side * VERTEX.x * size.x + up * VERTEX.y * size.y;
	leaf = INSTANCE_CUSTOM.w;
	bool gone = base.x > hole.x && base.z > hole.y && base.x < hole.z && base.z < hole.w;
	if (gone || leaf < 0.5 && season_b.y > 0.9 + 0.1 * INSTANCE_CUSTOM.z) p = vec3(0.0, -9999.0, 0.0);
	if (leaf > 2.5) p.x += sin(TIME * 0.5 + base.x) * VERTEX.y * 0.6;
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	vec4 c = cells[id];
	UV = c.xy + vec2(INSTANCE_CUSTOM.y > 0.5 ? 1.0 - UV.x : UV.x, UV.y) * c.zw;
	// Лист снят при дневном свете: переводим его в нынешний.
	tint = (sun_light.rgb + amb_light.rgb) / vec3(1.03, 1.0, 0.96);
	rust = vec3(1.0);
	if (leaf < 0.5) {
		float a = st(INSTANCE_CUSTOM.z * 0.5, INSTANCE_CUSTOM.z * 0.5 + 0.5, season_a.w);
		rust = mix(vec3(1.0), mix(vec3(1.75, 0.78, 0.30), vec3(1.55, 1.02, 0.36), fract(INSTANCE_CUSTOM.z * 7.3)), a);
	}
	mist = fog_at(dist) * haze;
}

void fragment() {
	vec4 c = texture(sheet, UV);
	if (c.a < 0.40) discard;
	// Желтеет только листва: у стволов красного больше зелёного, у хвои синего больше красного.
	float yellow = st(0.0, 0.05, c.g - c.r) * st(0.0, 0.05, c.r - c.b);
	// Снег лежит там же, где на настоящем дереве: это место помечено на листе прозрачностью.
	if (season_b.x > 0.01 && leaf < 2.5) {
		float white = st(0.80, 0.94, c.a) * season_b.x;
		c.rgb = mix(c.rgb, vec3(0.92, 0.95, 1.0), white);
		yellow *= 1.0 - white;
	}
	ALBEDO = mix(lin(c.rgb) * tint * mix(vec3(1.0), rust, yellow), fog_tint.rgb, mist);
}
