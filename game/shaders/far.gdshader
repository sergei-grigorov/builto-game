shader_type spatial;
// Даль: деревья, рощи, дома и дым - нарисованные картинки (tools/make_far.gd), всегда повёрнутые к игроку.
// INSTANCE_CUSTOM: x - номер картинки, y - зеркально или нет, z - где растёт осенью свой цвет, w - вид: 0 листва, 1 хвоя, 2 дом, 3 дым; с четвертью - куст или камень, вдали его нет.
render_mode unshaded, fog_disabled, cull_disabled, shadows_disabled, skip_vertex_transform;
#include "toon.gdshaderinc"
#include "reach.gdshaderinc"

uniform sampler2D sheet : repeat_disable, filter_linear_mipmap;
uniform vec4 cells[32]; // место на листе
uniform vec4 hole = vec4(0.0); // где уже стоят настоящие
uniform float haze = 0.86; // даль не тонет в дымке целиком
uniform vec2 melt = vec2(0.0); // на каком расстоянии картинка дерева начинает и кончает проступать поверх модели; 0 - стоит всегда

varying mediump vec3 tint;
varying mediump vec3 rust; // во что осенью перекрашивается листва
varying mediump float mist;
varying flat float ripe; // насколько картинка проступила: 0 - нет, 1 - стоит вместо модели
varying flat float leaf;

void vertex() {
	int id = int(INSTANCE_CUSTOM.x + 0.5);
	vec3 base = MODEL_MATRIX[3].xyz;
	vec2 size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	float across = VERTEX.x;
	vec3 to = CAMERA_POSITION_WORLD - base;
	float dist = length(to);
	vec3 side = normalize(vec3(to.z, 0.0, -to.x) + vec3(0.0001, 0.0, 0.0));
	// Сверху картинка слегка запрокидывается, чтобы лес не превращался в щётку.
	vec3 up = normalize(mix(vec3(0.0, 1.0, 0.0), normalize(cross(normalize(to), side)) * sign(cross(normalize(to), side).y + 0.0001), clamp(to.y / dist * 1.2 - 0.15, 0.0, 0.75)));
	if (fract(INSTANCE_CUSTOM.w) > 0.1) size *= 1.0 - st(62.0, 80.0, reach_of(base.xz)); // кусты к горизонту сходят на нет, а не обрываются
	vec3 p = base + side * VERTEX.x * size.x + up * VERTEX.y * size.y;
	leaf = floor(INSTANCE_CUSTOM.w);
	bool gone = base.x > hole.x && base.z > hole.y && base.x < hole.z && base.z < hole.w;
	if (gone || leaf < 0.5 && season_b.y > 0.9 + 0.1 * INSTANCE_CUSTOM.z) p = vec3(0.0, -9999.0, 0.0);
	if (leaf > 2.5) p.x += sin(TIME * 0.5 + base.x) * VERTEX.y * 0.6;
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	ripe = 1.0;
	if (melt.y > 0.0) {
		// Картинка проступает поверх модели, а не рядом: придвинута к глазам на полкроны вдоль луча, на экране это то же место.
		// Когда проступила вся, модели под ней уже можно исчезнуть, и отбрасывать точки у самой модели не приходится.
		float e = reach_of(base.xz);
		ripe = clamp((e - melt.x) / (melt.y - melt.x), 0.0, 1.0);
		VERTEX *= 1.0 - min(size.x * 0.45 / dist, 0.5) * (1.0 - st(melt.y + 1.0, melt.y + 7.0, e));
		if (ripe <= 0.0) VERTEX = vec3(0.0, 0.0, 9999.0);
	}
	vec4 c = cells[id];
	UV = c.xy + vec2(INSTANCE_CUSTOM.y > 0.5 ? 1.0 - UV.x : UV.x, UV.y) * c.zw;
	// Лист снят при дневном свете, солнце слева и чуть спереди: переводим его в нынешний свет. Против солнца дерево втрое темнее,
	// чем по солнцу, и картинка обязана темнеть с ним вместе: иначе лес меняет цвет ровно там, где модели уступают картинкам.
	// Числа подобраны по шару под тем же светом, что у листвы: средняя яркость сходится до 6% в любое время суток.
	vec3 sum = (sun_light.rgb + amb_light.rgb) / vec3(1.03, 1.0, 0.96);
	if (leaf < 2.5) {
		float ahead = dot(sun_dir.xyz, normalize(vec3(to.x, 0.0, to.z)));
		float aside = dot(sun_dir.xyz, side) + (INSTANCE_CUSTOM.y > 0.5 ? -0.70 : 0.70);
		float beam = (0.655 + (0.975 + 0.288 * ahead) * ahead);
		sum = amb_light.rgb * (0.375 / vec3(0.50, 0.44, 0.60)) + sun_light.rgb * (0.625 * beam / vec3(0.53, 0.56, 0.36));
		sum *= max(1.0 + 1.4 * aside * across, 0.15);
		// Так - у границы с моделями. Дальше тёмная картинка под дымкой стала бы серой, поэтому к горизонту возвращается дневной цвет листа.
		sum = mix(sum, (sun_light.rgb + amb_light.rgb) / vec3(1.03, 1.0, 0.96), 0.8 * st(34.0, 60.0, dist));
	}
	tint = sum;
	rust = vec3(1.0);
	if (leaf < 0.5) {
		float a = st(INSTANCE_CUSTOM.z * 0.5, INSTANCE_CUSTOM.z * 0.5 + 0.5, season_a.w);
		rust = mix(vec3(1.0), mix(vec3(1.75, 0.78, 0.30), vec3(1.55, 1.02, 0.36), fract(INSTANCE_CUSTOM.z * 7.3)), a);
	}
	mist = fog_at(dist) * mix(1.0, haze, st(36.0, 70.0, dist)); // у границы с моделями дымка та же, что у них
}

void fragment() {
	mediump vec4 c = texture(sheet, UV);
	// Проступает мелкой рябью: у каждой точки экрана свой порог.
	if (c.a < 0.40 || ripe < fract(52.9829 * fract(dot(FRAGCOORD.xy, vec2(0.0671106, 0.0058372))))) discard;
	mediump vec3 dye = tint;
	mediump float white = season_b.x > 0.01 && leaf < 2.5 ? st(0.80, 0.94, c.a) * season_b.x : 0.0;
	// Желтеет только листва: у стволов красного больше зелёного, у хвои синего больше красного. До осени краска ровно та же, и считать нечего.
	if (season_a.w > 0.0) dye *= mix(vec3(1.0), rust, st(0.0, 0.05, c.g - c.r) * st(0.0, 0.05, c.r - c.b) * (1.0 - white));
	// Снег лежит там же, где на настоящем дереве: это место помечено на листе прозрачностью.
	if (white > 0.0) c.rgb = mix(c.rgb, vec3(0.92, 0.95, 1.0), white);
	mediump vec3 dim = fog_tint.rgb;
	ALBEDO = mix(lin(c.rgb) * dye, dim, mist);
}
