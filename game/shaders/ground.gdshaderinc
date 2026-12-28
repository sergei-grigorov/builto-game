// Общее для земли у ног и поодаль. Земля делится на куски по тому, что на них лежит, и у каждого вида свой лёгкий шейдер:
// turf - сплошная трава, bare - голая земля и песок, edge - край дёрна, rock - скала, terrain - всё остальное: руда, снег, срезы ям.
// Кто где, решает связка (to_view в bridge). Формулы у соседей одни и те же, поэтому стыков не видно.
// COLOR - оттенок породы (0,5 - как нарисовано), COLOR.a - глубина под дёрном, 1 = 4 м. CUSTOM0 - оттенок травы, CUSTOM0.a - земля нетронутая.
// UV: трава, твёрдость (больше 1 - рудная жила, 2 - светящийся кристалл). UV2: песок (2 - снег), насыпь (меньше 0 - вечный снег поверх дёрна).
// CUSTOM1 у мелкой сетки (Bumps): x - складка у стены дома, y - на сколько поднята точка, см. relief.cpp.
#include "toon.gdshaderinc"

uniform sampler2DArray ground : repeat_enable, filter_linear_mipmap; // слои - tools/art/ground.py
uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;
uniform sampler2D lumps : repeat_enable, filter_linear_mipmap; // пухлые валуны: x, y - наклон, z - насколько точка открыта
uniform sampler2D dents : repeat_enable, filter_linear; // мягкие вмятины дёрна, песка и утоптанной земли, см. dented
uniform sampler2D shade_map : repeat_disable, filter_linear; // тени: вид на всё, что её бросает, со стороны солнца
uniform float fine = 0.0; // 1 - мелкая сетка земли у ног (Bumps), 0 - сама земля
global uniform float rock_near; // до скольких метров земля поднята; 0 - нигде
global uniform vec4 shade_x; // место в мире -> место на картинке теней
global uniform vec4 shade_y;

const float TILE = 0.34; // картинок на метр
const float SOFT = 5.0; // от рисунка берём только мягкие пятна. Уровень ровный: проба под ногами читает один, а не два
const float STONE = 2.6; // метров в карте валунов
const float SINK = 0.165; // насколько сама скала опускается под мелкой сеткой
const float LOOSE = 0.12; // то же для дороги и песка
const float CLOD = 0.17; // и для комьев и наплывов на откосе
const mediump vec3 LOAM = vec3(1.32, 1.25, 1.17);

/// Земля у ног поднята по-настоящему: мелкая сетка уже знает высоту каждой точки, а саму землю под ней опускаем.
/// Возвращает, на сколько метров сдвинуть вершину вдоль нормали.
float bump(vec2 uv, vec3 n, float fresh, float deep, vec2 made, float dist) {
	float close = rock_near > 1.0 ? st(rock_near, rock_near * 0.72, dist) : 0.0;
	if (fine > 0.5) return (made.y - 0.5) * 0.5 * close;
	float stony = st(0.34, 0.66, uv.y);
	float bank = clamp(max(st(0.80, 0.55, n.y) * st(0.4, 0.9, fresh), st(0.6, 0.3, fresh) * st(0.0, 0.03, deep)) * 3.0, 0.0, 1.0);
	return -(stony * st(0.66, 0.36, uv.x) * SINK + (1.0 - stony) * st(0.70, 0.40, uv.x) * mix(LOOSE, CLOD, bank)) * close;
}

/// Доля песка среди того, что не трава: граница с землёй идёт плавной линией, а не по рёбрам сетки.
float sandy(vec2 uv, vec2 uv2) {
	return uv2.x > 1.01 ? uv2.x : min(uv2.x / max(1.0 - uv.x, 0.08), 1.0);
}

/// Уровень картинки считаем сами: на стыке слоёв у движка он скачет, и по краю бежит кайма.
float level_at(vec3 look, float dist, vec3 n, float zoom, float rows) {
	return log2(dot_size(dist, abs(dot(look, n)) / dist, zoom, rows) * (TILE * 1024.0));
}

/// Солнце на земле с мягким краем тени: две пробы наискось.
float sun_on(vec2 at, float y) {
	if (sun_light.g < 0.0005) return 0.0; // в пещере солнца нет: ни тень, ни блик искать незачем
	const vec2 d = vec2(0.0009, 0.0005);
	vec2 q = textureLod(shade_map, at + d, 0.0).rg + textureLod(shade_map, at - d, 0.0).rg;
	float over = (q.y / max(q.x, 0.04) - 0.5) * 64.0 + shade_y0 - y - 0.1;
	return 1.0 - 0.86 * st(0.04, 1.96, q.x) * clamp(over * 2.0, 0.0, 1.0);
}

/// Средний цвет слоёв листа ground: травы, земли, скалы, песка и снега. По нему вершина красит землю сама, а точка кладёт рисунок сверху.
const mediump vec3 MEADOW = vec3(0.5309, 0.6364, 0.3103);
const mediump vec3 SOIL = vec3(0.6640, 0.4822, 0.3260);
const mediump vec3 CRAG = vec3(0.6567, 0.6331, 0.6019);
const mediump vec3 DUNE = vec3(0.9062, 0.8086, 0.5782);
const mediump vec3 SNOW = vec3(0.8959, 0.9276, 0.9716);
const mediump vec3 NOOK = vec3(0.42, 0.30, 0.34); // тень в складке у стены дома, см. tucked

/// Рисунок поверх готового цвета: кривая света его чуть усиливает, см. lite. pic - проба, mean - средний цвет слоя.
vec3 over(vec3 done_in, vec3 pic_in, vec3 mean) {
	mediump vec3 done = done_in;
	mediump vec3 p = pic_in / mean;
	return done * (p * (0.75 + 0.25 * p));
}

/// Осень на траве: оттенок, который вместе с рисунком даст пожухлую.
vec3 faded(vec3 dye) {
	return season_a.w > 0.01 ? mix(dye, vec3(1.10, 0.88, 0.42) * dot(dye * MEADOW, vec3(0.38, 0.55, 0.17)) / MEADOW, season_a.w * 0.70) : dye;
}

/// Тень поодаль: 0 - солнца нет, 1 - всё. Мягкий край там уже тоньше точки: одна проба, а за краем карты - ни одной.
float open_far(vec2 at, float y) {
	vec2 off = abs(at - 0.5);
	if (max(off.x, off.y) > 0.45) return 1.0;
	vec2 q = textureLod(shade_map, at, 0.0).rg;
	float over_ = (q.y / max(q.x, 0.02) - 0.5) * 64.0 + shade_y0 - y - 0.1;
	return 1.0 - st(0.02, 0.98, q.x) * clamp(over_ * 2.0, 0.0, 1.0);
}

/// То же поодаль, где мягкий край уже тоньше точки: одна проба, а за краем карты - ни одной.
float sun_far(vec2 at, float y) {
	vec2 off = abs(at - 0.5);
	if (sun_light.g < 0.0005) return 0.0;
	if (max(off.x, off.y) > 0.45) return 1.0;
	vec2 q = textureLod(shade_map, at, 0.0).rg;
	float over = (q.y / max(q.x, 0.02) - 0.5) * 64.0 + shade_y0 - y - 0.1;
	return 1.0 - 0.86 * st(0.02, 0.98, q.x) * clamp(over * 2.0, 0.0, 1.0);
}

/// Под водой по дну бегут светлые прожилки.
vec3 veins(vec3 place, float time) {
	float a = textureLod(noise_map, place.xz * 0.27 + vec2(time * 0.018, time * 0.011), 0.0).g;
	float b = textureLod(noise_map, place.xz * 0.22 - vec2(time * 0.014, -time * 0.016), 0.0).g;
	return vec3(0.11, 0.125, 0.085) * clamp(1.0 - abs(a - b) * 16.0, 0.0, 1.0) * clamp(-place.y * 1.2, 0.0, 1.0);
}

/// Дальше этого уровня картинки вмятин уже не видно, см. dented: свет земли там берём готовый, из вершин.
const float SMOOTH = 4.1;

/// Складка у стены дома: в ней тёплая тень.
vec3 tucked(vec3 c_in, float k_in) {
	mediump vec3 c = c_in;
	mediump float k = k_in;
	return k > 0.0 ? c * mix(vec3(1.0), vec3(0.42, 0.30, 0.34), k) : c;
}

/// Последний рубеж. На видеочипе телефона половинная точность в кривой цвета переполняется: доля синего уходит в бесконечность, а
/// красный с зелёным перестают быть числами, и вместо земли встаёт чистая синева или чернота. Смотрим на сами биты: обычное сравнение
/// с таким числом компилятор вправе выкинуть. spare - цвет и свет этого места, посчитанные в вершинах.
vec3 firmly(vec3 c, vec3 spare) {
	uvec3 b = floatBitsToUint(c) & uvec3(0x7fffffffu);
	bool odd = b.x > 0x40800000u || b.y > 0x40800000u || b.z > 0x40800000u; // больше четырёх, бесконечность или не число
	bool void_ = (b.x | b.y | b.z) < 0x36800000u; // ровный ноль во всех долях: темнее самой глубокой пещеры
	return odd || void_ ? spare : c;
}

/// Простой цвет земли для firmly: оттенок породы под небом и солнцем, без рисунка.
vec3 plainly(vec3 tone, vec3 n, float fog) {
	vec3 light = fill_at(n, 0.8) + beam_at(n) * 0.5;
	return mix(film(lin(tone) * light), fog_tint.rgb, fog);
}
