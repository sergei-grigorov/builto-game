// Общее для всех шейдеров: свет, туман, огонь и мелкие помощники.
// Все материалы неосвещаемые: механизм света движка стоит на Adreno 619 триста команд на точку, здесь - два
// десятка. Солнце, полутон, туман и до четырёх огней приходят общими параметрами из Sky3D.
// Цвет и свет считаются с половинной точностью (mediump): видеочипу телефона такая точка стоит вдвое меньше, а на глаз она та же.
// Места в мире, развёртки и высоты - с полной. Общие параметры сперва кладём в половинную переменную, иначе весь счёт станет полным.
// У самих функций ни вход, ни ответ половинными не объявлять: об это спотыкается разбор шейдеров в движке, и он бросает их улучшать.
// Встроенный smoothstep с концами наоборот на видеочипах Adreno даёт мусор, поэтому везде st().

global uniform vec4 season_a; // цвет осенней листвы, w - сколько осени 0..1
global uniform vec4 season_b; // x - сколько снега лежит, y - листва опала 0..1, z - ветер, w - ночь
global uniform vec4 sun_dir; // откуда солнце, w - его сила
global uniform vec4 sun_light; // rgb - свет солнца
global uniform vec4 amb_light; // rgb - полутон, w - сколько рядом огней
global uniform vec4 fog_tint; // rgb - цвет тумана, w - где начинается
global uniform vec4 fog_span; // x - 1/длина, y - плотность
global uniform float shade_y0; // высота середины карты теней
global uniform vec4 wide; // xz - где игрок, y - дальность травы, w - время суток
global uniform vec4 low_a; // свет снизу: полотно, умноженное на отсвет земли. Считает Sky3D, когда меняется солнце, а не каждая вершина в каждом кадре
global uniform vec4 low_d; // и сколько прибавляет небо
global uniform vec4 day_key; // солнце, уже умноженное на KEY
global uniform vec4 fire_box; // шар вокруг всех четырёх огней: xyz - середина, w - радиус в квадрате, 0 - огней нет
global uniform vec4 fire0; // xyz - место огня, w - 1/дальность в квадрате
global uniform vec4 fire1;
global uniform vec4 fire2;
global uniform vec4 fire3;
global uniform vec4 glow0; // rgb - цвет и сила огня
global uniform vec4 glow1;
global uniform vec4 glow2;
global uniform vec4 glow3;

float st(float a, float b, float v) {
	float t = clamp((v - a) / (b - a), 0.0, 1.0);
	return t * t * (3.0 - 2.0 * t);
}

/// Из привычных чисел цвета в линейные. Многочлен вместо степени: разница незаметна, цена вчетверо меньше.
vec3 lin(vec3 c_in) {
	mediump vec3 c = c_in;
	return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878);
}

// Свет мягкой игрушки, один в один как в рендерах-образцах (soft/clay.gdshader): рассеянный свет неба и отсвет земли
// с запечёнными углами плюс широкое тёплое солнце, потом плёночная кривая. Первые две части считаются в вершинах.
const mediump vec3 KEY = vec3(1.58, 1.32, 1.50); // во сколько раз солнце образца сильнее дневного sun_light

/// Свет без солнца. n - нормаль в мире, ao - насколько точка открыта небу.
vec3 fill_at(vec3 n, float ao) {
	float up = n.y * 0.5 + 0.5;
	vec3 c = low_a.rgb + low_d.rgb * (up * up * (3.0 - 2.0 * up));
	return c * (vec3(0.147, 0.051, 0.064) + vec3(0.853, 0.949, 0.936) * (ao * ao * (3.0 - 2.0 * ao))) * (0.42 + 0.58 * ao);
}

/// Солнце по форме: граница света широкая, поэтому всё кажется пухлым.
vec3 beam_at(vec3 n) {
	float d = clamp(dot(n, sun_dir.xyz) * 0.76923 + 0.23077, 0.0, 1.0);
	return day_key.rgb * (d * d * (3.0 - 2.0 * d));
}

/// Блик пластилина: широкое мягкое пятно света и светлая кромка на краю формы. Считается в вершинах.
/// n - нормаль, look - к глазам (единичный), gloss - 1 у обычной вещи, больше полутора у глазури и металла.
/// Сила - 0,43 от солнца, как в образце (0,10 против 0,235 у рассеянного света).
/// Пятно - двенадцатая степень угла между нормалью и серединой между взглядом и солнцем, без корня: берём сразу квадрат. Отражённый
/// взгляд дешевле, но против солнца он врёт: стена в тени светлела сплошной белёсой пеленой.
vec3 gleam_at(vec3 n, vec3 look, float ao, float gloss) {
	float facing = dot(n, look);
	float h = max(dot(n, sun_dir.xyz) + facing, 0.0);
	h *= h / (2.0 * dot(look, sun_dir.xyz) + 2.0002);
	h *= h * h;
	h *= h;
	if (gloss > 1.5) h *= h * h * h; // металл и глазурь: пятно маленькое и ясное
	float rim = 1.0 - clamp(facing, 0.0, 1.0);
	return day_key.rgb * (h * 0.42 * min(gloss, 1.6)) + amb_light.rgb * (rim * rim * rim * 0.055 * (0.35 + 0.65 * ao));
}

/// Плёночная кривая образца: светлое не выгорает, тёмное не проваливается.
vec3 film(vec3 x_in) {
	mediump vec3 x = x_in;
	// То же, что ((x * (0.88x + 0.06) + 0.002) / (x * (0.88x + 0.60) + 0.06) - 0.0333) * 1.341, но вычитание и множитель уже внутри дроби.
	return (x * (1.140791 * x + 0.053667) + 0.0000027) / (x * (0.88 * x + 0.60) + 0.06);
}

/// Мазок кистью: d - расстояние поперёк, half_w - полутолщина в этом месте (к концам сходит на нет).
float brush(float d, float half_w) {
	float px = max(fwidth(d), 0.0005);
	return clamp((half_w - abs(d)) / px + 0.5, 0.0, 1.0) * clamp(half_w / px, 0.0, 1.0);
}

float fog_at(float dist) {
	return clamp((dist - fog_tint.w) * fog_span.x, 0.0, 1.0) * fog_span.y;
}

/// Каким уровнем рисунка светить точку: то же, что даёт видеочип по соседним точкам, но в вершинах.
/// m - метров на точку экрана, bend - насколько прямо смотрим на поверхность.
float dot_size(float dist, float bend, float zoom, float rows) {
	return dist * 2.0 / (abs(zoom) * rows * max(bend, 0.12)) /* zoom у Vulkan с минусом */;
}

float fall(vec4 f, vec3 p) {
	vec3 d = p - f.xyz;
	float x = max(1.0 - dot(d, d) * f.w, 0.0);
	return x * x;
}

/// Свет огней в точке: тёплое пятно с плавным краем.
vec3 fires(vec3 p) {
	vec4 a = vec4(fall(fire0, p), fall(fire1, p), fall(fire2, p), fall(fire3, p));
	vec3 c = glow0.rgb * a.x + glow1.rgb * a.y + glow2.rgb * a.z + glow3.rgb * a.w;
	float k = min(a.x + a.y + a.z + a.w, 1.0) + 0.0001;
	return c / k * (k * (1.55 - 0.55 * k)) * 1.25;
}


/// Свет огней по форме: сторона к огню яркая, другая в тени, в углах темнее. В комнате при свече всё лепится, а не заливается.
vec3 fires_on(vec3 p, vec3 n, float ao) {
	vec3 far_off = p - fire_box.xyz;
	if (dot(far_off, far_off) >= fire_box.w) return vec3(0.0); // почти весь город от огней далеко: одна проверка вместо четырёх
	vec3 d0 = fire0.xyz - p;
	vec3 d1 = fire1.xyz - p;
	vec3 d2 = fire2.xyz - p;
	vec3 d3 = fire3.xyz - p;
	vec4 q = vec4(dot(d0, d0), dot(d1, d1), dot(d2, d2), dot(d3, d3));
	vec4 x = max(1.0 - q * vec4(fire0.w, fire1.w, fire2.w, fire3.w), 0.0);
	if (x.x + x.y + x.z + x.w <= 0.0) return vec3(0.0); // почти вся деревня от огней далеко
	vec4 a = vec4(dot(n, d0), dot(n, d1), dot(n, d2), dot(n, d3)) * inversesqrt(q + 0.01) * 0.5 + 0.5;
	a *= a * x * x;
	vec3 c = glow0.rgb * a.x + glow1.rgb * a.y + glow2.rgb * a.z + glow3.rgb * a.w;
	float s = a.x + a.y + a.z + a.w + 0.0001;
	float k = min(dot(a, a) / s, 1.0); // главный огонь, а не сумма всех: четыре свечи не заливают комнату ровным светом
	return c / s * (k * (1.3 - 0.3 * k)) * 0.78 * (0.35 + 0.65 * ao);
}

/// Камеры теней видят только слой 10 (неподвижное) или 11 (люди, звери, падающее); им нужны не цвета, а высота того, что бросает тень.
bool for_shade(uint layers) {
	return layers == 512u || layers == 1024u;
}

/// Что ложится в карту теней: сила тени и высота, умноженная на неё. Земля делит одно на другое, поэтому слабая тень помнит высоту.
vec3 stamp(float y, float k) {
	return lin(vec3(k, k * clamp((y - shade_y0) / 64.0 + 0.5, 0.0, 1.0), 0.0));
}

/// Тень не обрывается там, где кончается карта или где предмет перестаёт её бросать, а тает: 1 рядом с игроком, 0 у края.
float shade_left(vec2 at) {
	return 1.0 - st(24.0, 33.0, distance(at, wide.xz));
}

/// Сила тени в снимке: неподвижное пишется целиком и тает потом, в shade_base, живое - сразу.
float shade_share(uint layers, vec2 at) {
	return layers == 512u ? step(distance(at, wide.xz), 38.0) : shade_left(at);
}

/// Сколько солнца доходит до точки: at - место на карте теней, y - высота, gap - насколько выше должна быть преграда.
float sun_at(sampler2D shade_map, vec2 at, float y, float gap) {
	vec2 q = textureLod(shade_map, at, 0.0).rg;
	float over = (q.g / max(q.r, 0.02) - 0.5) * 64.0 + shade_y0 - y - gap;
	return 1.0 - 0.86 * st(0.16, 0.74, q.r) * clamp(over * 2.0, 0.0, 1.0);
}

/// То же с мягким краем: четыре пробы вокруг точки. Для земли - на ней тень видна вся.
float sun_soft(sampler2D shade_map, vec2 at, float y, float gap) {
	vec2 d = vec2(1.5, 0.6) / vec2(textureSize(shade_map, 0));
	vec2 q = textureLod(shade_map, at + d, 0.0).rg + textureLod(shade_map, at - d, 0.0).rg
		+ textureLod(shade_map, at + vec2(-d.y, d.x), 0.0).rg + textureLod(shade_map, at + vec2(d.y, -d.x), 0.0).rg;
	q *= 0.25;
	float over = (q.g / max(q.r, 0.02) - 0.5) * 64.0 + shade_y0 - y - gap;
	return 1.0 - 0.86 * st(0.02, 0.98, q.r) * clamp(over * 2.0, 0.0, 1.0);
}

/// Мягкий край двумя пробами наискось, как у земли: стенам этого довольно, а проб вдвое меньше, чем у sun_soft.
float sun_two(sampler2D shade_map, vec2 at, float y, float gap) {
	vec2 d = vec2(1.4, 1.0) / vec2(textureSize(shade_map, 0));
	vec2 q = textureLod(shade_map, at + d, 0.0).rg + textureLod(shade_map, at - d, 0.0).rg;
	float over = (q.g / max(q.r, 0.04) - 0.5) * 64.0 + shade_y0 - y - gap;
	return 1.0 - 0.86 * st(0.04, 1.96, q.r) * clamp(over * 2.0, 0.0, 1.0);
}

/// Готовый цвет точки: c - краска, light - весь свет на ней, fog - туман.
vec3 shine(vec3 c_in, vec3 light_in, float fog_in) {
	mediump vec3 c = c_in;
	mediump vec3 light = light_in;
	mediump float fog = fog_in;
	mediump vec3 haze = fog_tint.rgb;
	return mix(film(lin(c) * light), haze, fog);
}

/// То же с бликом поверх краски.
vec3 shine_wet(vec3 c_in, vec3 light_in, vec3 gleam_in, float fog_in) {
	mediump vec3 c = c_in;
	mediump vec3 light = light_in;
	mediump vec3 gleam = gleam_in;
	mediump float fog = fog_in;
	mediump vec3 haze = fog_tint.rgb;
	return mix(film(lin(c) * light + gleam), haze, fog);
}

/// Снег: намёты с голубой тенью, на склоне от солнца синее. big - большие пятна -0.5..0.5.
vec3 snow_look(sampler2DArray pics, vec2 at, float lod, float big_in, float lit_in) {
	mediump float big = big_in;
	mediump float lit = lit_in;
	mediump vec3 s = textureLod(pics, vec3(at, 11.0), lod).rgb;
	return s * mix(vec3(0.80, 0.87, 1.02), vec3(1.0), clamp(lit, 0.0, 1.0)) * (1.0 + big * vec3(0.10, 0.07, 0.02));
}

/// Где снег уже лёг: ложится и тает пятнами с ясным краем, а не белеет весь сразу. rag - шум -0.5..0.5.
float snow_lies(float amount_in, float rag_in, float soft_in) {
	mediump float amount = amount_in;
	mediump float rag = rag_in;
	mediump float soft = soft_in;
	return amount < 0.01 ? 0.0 : clamp((amount * 1.7 - 0.62 + rag) / soft + 0.5, 0.0, 1.0);
}

/// Дёрн и снег вылеплены рукой: мягкие вмятины и бугорки. at - место на земле, метры, step_l - log2 метров на точку.
/// Возвращает нормаль, в w - насколько точка открыта.
vec4 dented(sampler2D pics, vec2 at, vec3 n_in, float step_l, float deep_in) {
	mediump vec3 n = n_in;
	mediump float deep = deep_in;
	mediump float fade = clamp(-0.55 * step_l - 2.4, 0.0, 1.0) * deep;
	if (fade < 0.02) return vec4(n, 1.0);
	// Крупные и мелкие бугры уже сложены на одном листе (dents, см. tools/art/ground.py): вместо двух проб по два уровня - одна.
	mediump vec3 a = textureLod(pics, at / 16.5, 0.0).rgb;
	mediump vec2 k = (a.xy * 3.2 - 1.6) * fade;
	return vec4(normalize(n + vec3(k.x, 0.0, k.y)), mix(1.0, 0.5 + 0.6 * a.z, min(fade, 1.0)));
}

const vec3 FINER = vec3(2.5, 3.5, 2.5); // во сколько раз кирпич мельче тёсаного камня; на 4,8 м ложится целое число листов

/// Вид материала. Плоская кирпичная стена - та же кладка (28), но с дробью: 0,1, а если ещё и не блестит, то 0,4.
float sort_of(float u) {
	float part = fract(u + 0.5);
	float k = floor(u + 0.5);
	return k == 28.0 && (abs(part - 0.6) < 0.05 || part > 0.85) ? 28.25 : k;
}
