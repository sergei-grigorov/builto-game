// Всё, что сделано из моделей: цвет в вершинах, вид материала в UV.x, качание на ветру в UV.y.
// 0 обычное, 1 листва, 2 хвоя, 3 вечнозелёное, 4 трава и посевы, 5 огонь, 6-9 одежда, кожа, волосы,
// 10 кора, 11 береста, 13 камень, 14 ствол пальмы, 15 лист пальмы, 16 железо (тона уже в вершинах),
// 12, 18 и 19 дерево волокнами вдоль x, y и z, 17 и 20 бревно и берёзовое бревно вдоль x, 21 плод,
// 22 холст и верёвка, 23 глина, 24 кожа, тесто и плоды, 25 мелкое дерево вдоль y, 26 и 27 вода в ведре и в колодце,
// 28 каменная кладка, 29 черепица (x - вниз по скату), 30 штукатурка, 31 булыжник издали.
#include "toon.gdshaderinc"

varying flat float kind;
varying flat float tick; // секунды: в fragment() включаемых файлов TIME не виден
varying vec3 spot; // место на модели в метрах
varying vec3 face;
varying vec4 lit; // rgb - свет огней, w - туман
// x - к солнцу или от него (у листвы - к небу), y - уровень рисунка, z - к небу, w - высота в мире для карты теней.
varying vec4 tone;
varying vec3 dim; // свет неба, земли и огней вместе с запечёнными углами
varying vec3 beam; // солнце по форме, без падающих теней
varying vec3 gleam; // блик поверх краски

/// Ветки расступаются перед глазами: в крону можно зайти, и вокруг не стены из листвы, а просвет. Со стороны глаз ветки уходят
/// в самую середину ствола и пропадают, а не мнутся гармошкой вокруг него; дальше по кругу крона цела.
void part(inout vec3 v, mat4 mm, vec3 eye) {
	vec3 to = eye - mm[3].xyz;
	float d = length(to.xz);
	if (d > 2.7 || mm[1].y < 0.9 * length(mm[1].xyz)) return;
	vec3 w = mat3(mm) * v;
	// Пока до ствола далеко, крона на месте; подошёл - вся сторона открывается разом, за полшага.
	float near = 1.0 - st(2.2, 2.7, d);
	float turn = st(-0.45, -0.05, dot(w.xz, to.xz) / max(length(w.xz) * d, 0.01));
	float tall = 1.0 - st(1.6, 2.3, abs(w.y - to.y));
	w.xz *= 1.0 - near * turn * tall;
	v = w * mat3(mm) / max(0.01, dot(mm[0].xyz, mm[0].xyz));
}

/// Ветер, осень и листопад. Возвращает 0, если вершину надо спрятать.
float sway(inout vec3 v, inout vec4 col, vec2 uv, mat4 mm, float k, float time, vec3 eye) {
	vec3 base = mm[3].xyz;
	float ph = base.x * 0.35 + base.z * 0.27;
	if (k >= 1.0 && k <= 4.0 || k == 15.0) {
		vec3 w = (mm * vec4(v, 1.0)).xyz;
		float amp = uv.y * season_b.z * (k == 4.0 ? 0.08 : 0.06);
		vec3 d = vec3(sin(time * 1.7 + ph + w.y * 0.8), 0.0, cos(time * 1.3 + ph * 1.3 + w.x)) * amp;
		v += (vec4(d, 0.0) * mm).xyz / max(0.01, dot(mm[0].xyz, mm[0].xyz));
		if (k < 4.0) part(v, mm, eye);
	}
	if (k == 5.0) {
		v.xz += vec2(sin(time * 8.0 + v.y * 9.0 + ph * 9.0), cos(time * 6.6 + v.y * 7.0 + ph * 5.0)) * 0.05 * uv.y;
		v.y *= 1.0 + 0.09 * sin(time * 9.0 + ph * 7.0) * uv.y;
	}
	if (k == 1.0) {
		// Осенью желтеет каждое дерево в свой срок, потом так же по одному облетают.
		float own = fract(base.x * 0.137 + base.z * 0.093);
		float a = st(own * 0.5, own * 0.5 + 0.5, season_a.w);
		vec3 c = mix(vec3(0.90, 0.52, 0.16), vec3(0.95, 0.76, 0.20), fract(own * 7.3));
		c = mix(c, vec3(0.82, 0.32, 0.16), step(0.78, fract(own * 3.1)));
		col.rgb = mix(col.rgb, c * (0.35 + 0.65 * dot(col.rgb, vec3(0.6, 0.9, 0.4))), a);
		return 1.0 - st(own * 0.80, own * 0.80 + 0.10, season_b.y - 0.02);
	}
	if (k == 21.0) return 1.0 - step(0.02, season_b.y); // плоды висят, пока есть листва
	return 1.0;
}

/// Доля круга без арктангенса: 0..1 вокруг оси.
float turn_of(vec2 p) {
	float t = p.y / (abs(p.x) + abs(p.y) + 0.0001);
	return (p.x >= 0.0 ? t : 2.0 - t) * 0.25;
}

uniform sampler2DArray ground : repeat_enable, filter_linear_mipmap; // слои - tools/art/ground.py

/// Рисунок материала с нарисованного листа: кора, береста, рубцы пальмы, волокна, спил, сколы камня.
vec3 marks(vec3 c) {
	// Объём даёт сама форма, поэтому камень, лист, железо, лежачее бревно, глина, кожа и холст - чистая краска: и на видеочипе дешевле.
	vec3 n = abs(face);
	if (kind == 13.0 || kind == 15.0 || kind == 16.0 || kind == 17.0 && n.x < 0.8 || kind > 21.5 && kind < 24.5) return c;
	float lod = tone.y;
	if (kind > 27.5) {
		vec2 q = kind == 29.0 && n.x > 0.2 && n.y > 0.2 ? vec2(spot.z, spot.x * sign(face.x) * 1.17) : kind == 29.0 ? (n.y > 0.5 ? vec2(spot.z, spot.x) : vec2(spot.x + spot.z, spot.y * 0.3)) : n.y > 0.64 ? spot.xz : n.x > n.z ? vec2(spot.z, -spot.y) : vec2(spot.x, -spot.y);
		return c * mix(vec3(1.0), textureLod(ground, vec3(q * 0.4167, kind - 13.0), lod - 1.1).rgb * 2.0, kind == 30.0 ? 0.3 : 1.0); // штукатурка почти гладкая
	}
	// У дерева - едва заметные волокна.
	if (kind == 25.0) {
		vec2 q = n.y > 0.64 ? spot.xz : n.x > n.z ? spot.zy : spot.xy;
		return c * mix(vec3(1.0), textureLod(ground, vec3(q.y * 2.2, q.x * 3.0, 9.0), lod + 1.4).rgb * 2.0, 0.35);
	}
	vec3 at;
	float k = 1.0;
	if (kind == 17.0 || kind == 20.0) at = n.x > 0.8 ? vec3(spot.yz + 0.5, 10.0) : vec3(turn_of(spot.yz), spot.x * 0.9, 7.0);
	else if (kind == 12.0) at = n.x > 0.8 ? vec3(spot.yz * 2.0, 10.0) : vec3(spot.x * 0.6, (n.y > 0.7 ? spot.z : spot.y) * 0.9, 9.0);
	else if (kind == 18.0) at = vec3(spot.y * 0.6, (n.x > 0.7 ? spot.z : spot.x) * 0.9, 9.0);
	else if (kind == 19.0) at = vec3(spot.z * 0.6, (n.y > 0.7 ? spot.x : spot.y) * 0.9, 9.0);
	else at = vec3(turn_of(spot.xz), spot.y * (kind == 14.0 ? 0.42 : 0.62), kind == 14.0 ? 8.0 : kind - 4.0);
	if (kind == 12.0 || kind == 18.0 || kind == 19.0 || n.x > 0.8 && (kind == 17.0 || kind == 20.0)) k = 0.35; // и кольца на спиле чуть видны
	return c * mix(vec3(1.0), textureLod(ground, at, lod).rgb * 2.0, k);
}

/// Вода в ведре и колодце: два кольца расходятся от середины, в стороне белый блик мазком.
vec3 pool(vec3 c) {
	float big = kind == 27.0 ? 1.25 : 9.0;
	vec2 q = spot.xz * big;
	float r = length(q);
	float t = tick;
	float ring = max(1.0 - abs(r - fract(t * 0.16)) * 22.0, 1.0 - abs(r - fract(t * 0.16 + 0.5)) * 22.0) * (1.0 - r);
	c = mix(c, vec3(0.62, 0.89, 0.93), 0.75 * clamp(ring * 2.0, 0.0, 1.0));
	vec2 g = q - vec2(-0.28, 0.36 + 0.02 * sin(t));
	float shine = max(1.0 - length(g * vec2(3.4, 13.0)), 1.0 - length((g + vec2(-0.16, 0.16)) * vec2(6.0, 18.0)));
	return mix(c, vec3(0.93, 0.98, 0.98), clamp(shine * 9.0, 0.0, 1.0));
}

vec3 paint_thing(vec3 c) {
	if (kind == 26.0 || kind == 27.0) return pool(c);
	if (kind >= 1.0 && kind <= 3.0) {
		return c;
	}
	// Мелкий рисунок вдали не виден, и считать его незачем.
	if (kind >= 10.0 && kind != 21.0 && tone.y < 5.67) c = marks(c);
	return c;
}

uniform sampler2D lumps : repeat_enable, filter_linear_mipmap; // пухлые бугры: x, y - наклон, z - насколько точка открыта

/// Штукатурка намазана рукой: мягкие вмятины и наплывы. way - солнце вдоль стены и вверх по ней (приходит в gleam).
/// Возвращает, во сколько раз ярче рассеянный свет (x) и солнце (y), z - пятно краски.
vec3 daub(vec3 way) {
	vec3 n = abs(face);
	vec2 q = n.y > 0.64 ? spot.xz : n.x > n.z ? vec2(spot.z, -spot.y) : vec2(spot.x, -spot.y);
	float fade = clamp(1.45 - tone.y * 0.26, 0.0, 1.0);
	if (fade < 0.02) return vec3(1.34, 1.0, 1.0);
	float l = tone.y - 2.0;
	// Мелкость срезана нарочно: у глины под ладонью нет ни трещин, ни острых складок, как у камня. Листы делят 4,8 м нацело.
	vec3 a = textureLod(lumps, q / 4.8, max(l + 0.4, 4.6)).rgb;
	vec3 b = textureLod(lumps, q.yx / 2.4 + 0.31, max(l + 1.4, 4.4)).rgb;
	vec2 k = ((a.xy * 2.0 - 1.0) * 1.2 + (b.yx * 2.0 - 1.0) * 0.6) * fade;
	float open = mix(1.0, 0.90 + 0.18 * a.z, fade);
	// В тени побелка не сереет: на неё ложится тёплый отсвет улицы, а вмятины там едва видны - иначе стена в облаках.
	return vec3((1.34 - k.y * 0.20) * mix(1.0, open, 0.5), max(1.0 + (k.x * way.x - k.y * way.y) * 1.0, 0.15) * open, 1.0);
}

/// Язык пламени: чем прямее смотрим, тем ближе к жару.
vec3 flame(float facing) {
	vec3 c = mix(vec3(1.0, 0.52, 0.12), vec3(1.0, 0.78, 0.24), st(0.10, 0.72, facing));
	return mix(c, vec3(1.0, 0.94, 0.64), st(0.62, 1.0, facing) * 0.9);
}

vec3 snow_on(vec3 c, float amount) {
	if (amount < 0.01) return c;
	// Шапка не бледнеет, а съёживается к макушке; по нижнему краю - голубая тень.
	float up = tone.z - 0.30 - (1.0 - amount) * 0.62;
	return mix(c, mix(vec3(0.79, 0.86, 1.0), vec3(0.96, 0.98, 1.0), clamp((up - 0.13) * 14.0, 0.0, 1.0)), clamp(up * 14.0, 0.0, 1.0));
}

/// Общий конец vertex(): тона, туман и свет огней. Макрос, потому что varying в функции менять нельзя.
#define SETTLE \
	face = NORMAL; \
	tick = TIME; \
	/* Полотно тянут под рей неравномерно: нормаль делим на квадрат растяжения. */ \
	vec3 world_n = normalize((MODEL_MATRIX * vec4(kind == 15.0 ? NORMAL / vec3(dot(MODEL_MATRIX[0], MODEL_MATRIX[0]), dot(MODEL_MATRIX[1], MODEL_MATRIX[1]), max(dot(MODEL_MATRIX[2], MODEL_MATRIX[2]), 1e-5)) : NORMAL, 0.0)).xyz); \
	if ((kind == 17.0 || kind == 20.0) && abs(NORMAL.x) > 0.8) spot = VERTEX; \
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; \
	vec3 look = CAMERA_POSITION_WORLD - world; \
	float away = length(look); \
	tone = vec4(dot(world_n, sun_dir.xyz) * 6.0 + 0.4, log2(away * 0.85 + 0.01), world_n.y, world.y); \
	/* Травинки тонкие: свет на них такой же, как на земле под ними. */ \
	vec3 form = kind == 4.0 || kind == 15.0 ? normalize(world_n + vec3(0.0, kind == 4.0 ? 1.6 : UV.x < 15.1 ? 0.7 : 0.3, 0.0)) : world_n; \
	dim = fill_at(form, COLOR.a); \
	beam = beam_at(form); \
	if (kind == 15.0) beam += beam_at(-world_n) * (UV.x > 15.1 ? 0.88 : 0.55); /* парусина светится насквозь */ \
	gleam = kind == 4.0 ? vec3(0.0) : gleam_at(world_n, look / away, COLOR.a, kind == 16.0 || kind == 26.0 || kind == 27.0 ? 4.0 : 1.0); \
	/* Плоские дальние стены и кровли (дробь у вида) не белеют всей плоскостью: у пухлых блестит только край. */ \
	if (fract(UV.x + 0.5) > 0.65) gleam *= 0.22; \
	/* Штукатурке блик не нужен: на его месте едет солнце вдоль стены, см. daub. */ \
	if (kind == 30.0) gleam = vec3(dot(normalize(MODEL_MATRIX[abs(NORMAL.x) > abs(NORMAL.z) ? 2 : 0].xyz), sun_dir.xyz), dot(normalize(MODEL_MATRIX[1].xyz), sun_dir.xyz), 0.0); \
	/* Листва и хвоя матовее, и блик на них своего цвета: пятно светло-зелёное, а не белое. */ \
	if (kind > 0.5 && kind < 3.5 || kind == 15.0) gleam *= 0.45 * (0.35 + COLOR.rgb); \
	if (kind == 5.0) tone.x = dot(world_n, look) / away; \
	lit = vec4(0.0, 0.0, 0.0, fog_at(away)); \
	if (amb_light.w > 0.5) dim += fires_on(world, world_n, COLOR.a);
