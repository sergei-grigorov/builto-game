// Всё, что сделано из моделей: цвет в вершинах, вид материала в UV.x, качание на ветру в UV.y.
// 0 обычное, 1 листва, 2 хвоя, 3 вечнозелёное, 4 трава и посевы, 5 огонь, 6-9 одежда, кожа, волосы,
// 10 кора, 11 береста, 13 камень, 14 ствол пальмы, 15 лист пальмы, 16 железо (тона уже в вершинах),
// 12, 18 и 19 дерево волокнами вдоль x, y и z, 17 и 20 бревно и берёзовое бревно вдоль x, 21 плод,
// 22 холст и верёвка, 23 глина, 24 кожа, тесто и плоды, 25 мелкое дерево вдоль y, 26 и 27 вода в ведре и в колодце,
// 28 каменная кладка, 29 черепица (x - вниз по скату), 30 штукатурка, 31 булыжник издали, 32 срез пня поперёк y,
// 33 мешковина: крупные нити крест-накрест. 28,1 и 28,4 - кирпич одной плоскостью, см. sort_of в toon.
#include "toon.gdshaderinc"
#include "sway.gdshaderinc"
#include "swell.gdshaderinc"

varying flat float kind;
varying flat float tick; // секунды: в fragment() включаемых файлов TIME не виден
varying vec3 spot; // место на модели в метрах
varying mediump vec3 face;
#ifndef WALLS
varying mediump vec4 lit; // rgb - свет огней, w - туман
#endif
// x - к солнцу или от него (у листвы - к небу), y - уровень рисунка, z - к небу, w - высота в мире для карты теней.
varying vec4 tone;
varying mediump vec4 ready; // готовый цвет вместе с туманом: хватает всему, на чём нет рисунка и снега; w - хватит ли его
#ifdef WALLS
varying mediump vec4 dim; // то же, w - туман
varying mediump vec4 beam; // то же, w - сколько солнца дошло
varying mediump vec3 gleam;
#else
varying mediump vec3 dim; // свет неба, земли и огней вместе с запечёнными углами
varying mediump vec3 beam; // солнце по форме, без падающих теней
varying mediump vec3 gleam; // блик поверх краски
#endif

uniform sampler2DArray ground : repeat_enable, filter_linear_mipmap; // слои - tools/art/ground.py

/// Рисунок материала с нарисованного листа: кора, береста, рубцы пальмы, волокна, спил, сколы камня.
vec3 marks(vec3 c_in) {
	mediump vec3 c = c_in;
	// Объём даёт сама форма, поэтому камень, лист, железо, лежачее бревно, глина, кожа и холст - чистая краска: и на видеочипе дешевле.
	mediump vec3 n = abs(face);
	if (kind == 13.0 || kind == 15.0 || kind == 16.0 || kind == 17.0 && n.x < 0.8 || kind > 21.5 && kind < 24.5) return c;
	float lod = tone.y;
	if (kind > 27.5) {
		if (kind > 32.5) {
			vec2 w = (n.y > 0.64 ? spot.xz : n.x > n.z ? spot.zy : spot.xy) * 6.0;
			return c * mix(vec3(1.0), textureLod(ground, vec3(w, 12.0), lod + 2.6).rgb * 2.0, 0.8);
		}
		if (kind > 31.5) return c * mix(vec3(1.0), textureLod(ground, vec3(spot.xz + 0.5, 10.0), lod).rgb * 2.0, 0.45); // те же кольца, что на торце бревна
		vec2 q = kind == 29.0 && n.x > 0.2 && n.y > 0.2 ? vec2(spot.z, spot.x * sign(face.x) * 1.17) : kind == 29.0 ? (n.y > 0.5 ? vec2(spot.z, spot.x) : vec2(spot.x + spot.z, spot.y * 0.3)) : n.y > 0.64 ? spot.xz : n.x > n.z ? vec2(spot.z, -spot.y) : vec2(spot.x, -spot.y);
		if (kind == 28.25) return c * (2.0 - textureLod(ground, vec3(q * 0.4167, 15.0), lod + 0.4).rgb * 2.0); // у кирпича швы светлее его самого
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
vec3 pool(vec3 c_in) {
	mediump vec3 c = c_in;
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

vec3 paint_thing(vec3 c_in) {
	mediump vec3 c = c_in;
	if (kind == 26.0 || kind == 27.0) return pool(c);
	if (kind >= 1.0 && kind <= 3.0) {
		return c;
	}
	// Мелкий рисунок вдали не виден, и считать его незачем: к шестидесяти метрам он сходит на нет сам.
	if (kind >= 10.0 && kind != 21.0 && tone.y < 5.67) c = mix(marks(c), c, clamp(tone.y * 2.0 - 10.34, 0.0, 1.0));
	return c;
}

uniform sampler2D lumps : repeat_enable, filter_linear_mipmap; // пухлые бугры: x, y - наклон, z - насколько точка открыта

/// Штукатурка намазана рукой: мягкие вмятины и наплывы. way - солнце вдоль стены и вверх по ней (приходит в gleam).
/// Возвращает, во сколько раз ярче рассеянный свет (x) и солнце (y), z - пятно краски.
vec3 daub(vec3 way_in) {
	mediump vec3 way = way_in;
	mediump vec3 n = abs(face);
	vec2 q = n.y > 0.64 ? spot.xz : n.x > n.z ? vec2(spot.z, -spot.y) : vec2(spot.x, -spot.y);
	mediump float fade = clamp(1.45 - tone.y * 0.26, 0.0, 1.0);
	if (fade < 0.02) return vec3(1.34, 1.0, 1.0);
	float l = tone.y - 2.0;
	// Мелкость срезана нарочно: у глины под ладонью нет ни трещин, ни острых складок, как у камня. Листы делят 4,8 м нацело.
	mediump vec3 a = textureLod(lumps, q / 4.8, max(l + 0.4, 4.6)).rgb;
	mediump vec3 b = textureLod(lumps, q.yx / 2.4 + 0.31, max(l + 1.4, 4.4)).rgb;
	mediump vec2 k = ((a.xy * 2.0 - 1.0) * 1.2 + (b.yx * 2.0 - 1.0) * 0.6) * fade;
	mediump float open = mix(1.0, 0.90 + 0.18 * a.z, fade);
	// В тени побелка не сереет: на неё ложится тёплый отсвет улицы, а вмятины там едва видны - иначе стена в облаках.
	return vec3((1.34 - k.y * 0.20) * mix(1.0, open, 0.5), max(1.0 + (k.x * way.x - k.y * way.y) * 1.0, 0.15) * open, 1.0);
}

/// Язык пламени: чем прямее смотрим, тем ближе к жару.
vec3 flame(float facing_in) {
	mediump float facing = facing_in;
	mediump vec3 c = mix(vec3(1.0, 0.52, 0.12), vec3(1.0, 0.78, 0.24), st(0.10, 0.72, facing));
	return mix(c, vec3(1.0, 0.94, 0.64), st(0.62, 1.0, facing) * 0.9);
}

vec3 snow_on(vec3 c_in, float amount_in) {
	mediump vec3 c = c_in;
	mediump float amount = amount_in;
	if (amount < 0.01) return c;
	// Шапка не бледнеет, а съёживается к макушке; по нижнему краю - голубая тень.
	mediump float up = tone.z - 0.30 - (1.0 - amount) * 0.62;
	return mix(c, mix(vec3(0.79, 0.86, 1.0), vec3(0.96, 0.98, 1.0), clamp((up - 0.13) * 14.0, 0.0, 1.0)), clamp(up * 14.0, 0.0, 1.0));
}

/// Есть ли на этом виде рисунок, вода, пламя или лепнина: тогда цвет считает точка, а не вершина. n - нормаль модели.
bool drawn_on(float k, vec3 n) {
	if (k == 5.0 || k > 24.5) return true;
	if (k < 10.0 || k == 13.0 || k == 15.0 || k == 16.0 || k > 20.5) return false;
	return !((k == 17.0) && abs(n.x) < 0.5);
}

uniform float tide = 0.0; // 1 - судно: обшивка у воды мокрая

/// Мокрая полоса вдоль ватерлинии: темнее и чуть зеленее, выше волны сходит на нет.
vec3 soaked(vec3 v, mat4 to) {
	vec3 at = (to * vec4(v, 1.0)).xyz;
	if (abs(at.y) > 4.0) return vec3(1.0);
	float h = at.y - wave(at.xz, sea.y).y * sea.x;
	return mix(vec3(0.46, 0.50, 0.48), vec3(1.0), st(0.20, 0.85 + sea.x * 0.35, h));
}

/// Общий конец vertex(): тона, туман и свет огней. Макрос, потому что varying в функции менять нельзя. Вершин в кадре полмиллиона,
/// и стоят они видеочипу дороже точек, поэтому редкое - под условием, а карте теней хватает одной высоты.
#define SETTLE \
	if (tide > 0.5) COLOR.rgb *= soaked(VERTEX, MODEL_MATRIX); \
	face = NORMAL; \
	tick = TIME; \
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; \
	tone = vec4(0.0, 0.0, 0.0, world.y); \
	lit = vec4(0.0); \
	dim = vec3(0.0); \
	beam = vec3(0.0); \
	gleam = vec3(0.0); \
	ready = vec4(0.0); \
	bool shaded = for_shade(CAMERA_VISIBLE_LAYERS); \
	if (shaded) { \
		lit.w = shade_share(CAMERA_VISIBLE_LAYERS, world.xz); \
	} else { \
		vec3 turned = NORMAL; \
		/* Полотно тянут под рей неравномерно: нормаль делим на квадрат растяжения. */ \
		if (kind == 15.0) turned /= vec3(dot(MODEL_MATRIX[0], MODEL_MATRIX[0]), dot(MODEL_MATRIX[1], MODEL_MATRIX[1]), max(dot(MODEL_MATRIX[2], MODEL_MATRIX[2]), 1e-5)); \
		vec3 world_n = normalize((MODEL_MATRIX * vec4(turned, 0.0)).xyz); \
		if ((kind == 17.0 || kind == 20.0) && abs(NORMAL.x) > 0.8) spot = VERTEX; \
		vec3 look = CAMERA_POSITION_WORLD - world; \
		float away = length(look); \
		look /= away; \
		tone.xyz = vec3(dot(world_n, sun_dir.xyz) * 6.0 + 0.4, log2(away * 0.85 + 0.01), world_n.y); \
		/* Травинки тонкие: свет на них такой же, как на земле под ними. */ \
		vec3 form = world_n; \
		if (kind == 4.0 || kind == 15.0) form = normalize(world_n + vec3(0.0, kind == 4.0 ? 1.6 : UV.x < 15.1 ? 0.7 : 0.3, 0.0)); \
		dim = fill_at(form, COLOR.a); \
		beam = beam_at(form); \
		if (kind == 15.0) beam += beam_at(-world_n) * (UV.x > 15.1 ? 0.88 : 0.55); /* парусина светится насквозь */ \
		if (kind == 30.0) { \
			/* Штукатурке блик не нужен: на его месте едет солнце вдоль стены, см. daub. */ \
			gleam = vec3(dot(normalize(MODEL_MATRIX[abs(NORMAL.x) > abs(NORMAL.z) ? 2 : 0].xyz), sun_dir.xyz), dot(normalize(MODEL_MATRIX[1].xyz), sun_dir.xyz), 0.0); \
		} else if (kind != 4.0) { \
			gleam = gleam_at(world_n, look, COLOR.a, kind == 16.0 || kind == 26.0 || kind == 27.0 ? 4.0 : 1.0); \
			/* Плоские дальние стены и кровли (дробь у вида) не белеют всей плоскостью: у пухлых блестит только край. */ \
			if (fract(UV.x + 0.5) > 0.65) gleam *= 0.22; \
			/* Листва и хвоя матовее, и блик на них своего цвета: пятно светло-зелёное, а не белое. */ \
			if (kind > 0.5 && kind < 3.5 || kind == 15.0) gleam *= 0.45 * (0.35 + COLOR.rgb); \
		} \
		if (kind == 5.0) tone.x = dot(world_n, look); \
		lit.w = fog_at(away); \
		if (amb_light.w > 0.5) dim += fires_on(world, world_n, COLOR.a); \
	}
