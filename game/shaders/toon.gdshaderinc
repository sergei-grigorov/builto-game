// Общее для всех шейдеров: свет, туман, огонь и мелкие помощники.
// Все материалы неосвещаемые: механизм света движка стоит на Adreno 619 триста команд на точку, здесь - два
// десятка. Солнце, полутон, туман и до четырёх огней приходят общими параметрами из Sky3D.
// Встроенный smoothstep с концами наоборот на видеочипах Adreno даёт мусор, поэтому везде st().

global uniform vec4 season_a; // цвет осенней листвы, w - сколько осени 0..1
global uniform vec4 season_b; // x - сколько снега лежит, y - листва опала 0..1, z - ветер, w - ночь
global uniform vec4 sun_dir; // откуда солнце, w - его сила
global uniform vec4 sun_light; // rgb - свет солнца
global uniform vec4 amb_light; // rgb - полутон, w - сколько рядом огней
global uniform vec4 fog_tint; // rgb - цвет тумана, w - где начинается
global uniform vec4 fog_span; // x - 1/длина, y - плотность
global uniform float shade_y0; // высота середины карты теней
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
vec3 lin(vec3 c) {
	return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878);
}

/// Две заливки: сторона к солнцу и сторона от него. Граница ясная, объём не лепим.
vec3 two_tone(vec3 c, vec3 n) {
	return c * mix(vec3(0.74, 0.71, 0.84), vec3(1.0), clamp(dot(n, sun_dir.xyz) * 6.0 + 0.4, 0.0, 1.0));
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

/// Свет огней в точке: ровные круги, а не плавный спад.
vec3 fires(vec3 p) {
	vec4 a = vec4(fall(fire0, p), fall(fire1, p), fall(fire2, p), fall(fire3, p));
	vec3 c = glow0.rgb * a.x + glow1.rgb * a.y + glow2.rgb * a.z + glow3.rgb * a.w;
	float k = min(a.x + a.y + a.z + a.w, 1.0) + 0.0001;
	float r = 0.12 * clamp((k - 0.03) * 40.0, 0.0, 1.0) + 0.26 * clamp((k - 0.20) * 28.0, 0.0, 1.0) + 0.40 * clamp((k - 0.55) * 22.0, 0.0, 1.0);
	return c / k * (r + 0.42 * k) * 0.72;
}

/// Камера теней видит только слой 10; ей нужны не цвета, а высота того, что бросает тень.
bool for_shade(uint layers) {
	return layers == 512u;
}

vec3 stamp(float y) {
	return lin(vec3(1.0, clamp((y - shade_y0) / 128.0 + 0.5, 0.0, 1.0), 0.0));
}

/// Сколько солнца доходит до точки: at - место на карте теней, y - высота, gap - насколько выше должна быть преграда.
float sun_at(sampler2D shade_map, vec2 at, float y, float gap) {
	vec2 q = textureLod(shade_map, at, 0.0).rg;
	float over = (q.g / max(q.r, 0.02) - 0.5) * 128.0 + shade_y0 - y - gap;
	return 1.0 - clamp((q.r - 0.36) * 3.6, 0.0, 1.0) * clamp(over * 2.0, 0.0, 1.0);
}

/// Готовый цвет точки: c - краска, sun - сколько солнца, glow - свет огней, fog - туман.
vec3 shine(vec3 c, float sun, vec3 glow, float fog) {
	return mix(lin(c) * (amb_light.rgb + sun_light.rgb * sun + glow), fog_tint.rgb, fog);
}

/// Снег: намёты с голубой тенью, на склоне от солнца синее. big - большие пятна -0.5..0.5.
vec3 snow_look(sampler2DArray pics, vec2 at, float lod, float big, float lit) {
	vec3 s = textureLod(pics, vec3(at, 11.0), lod).rgb;
	return s * mix(vec3(0.80, 0.87, 1.02), vec3(1.0), clamp(lit, 0.0, 1.0)) * (1.0 + big * vec3(0.10, 0.07, 0.02));
}

/// Где снег уже лёг: ложится и тает пятнами с ясным краем, а не белеет весь сразу. rag - шум -0.5..0.5.
float snow_lies(float amount, float rag, float soft) {
	return amount < 0.01 ? 0.0 : clamp((amount * 1.7 - 0.62 + rag) / soft + 0.5, 0.0, 1.0);
}
