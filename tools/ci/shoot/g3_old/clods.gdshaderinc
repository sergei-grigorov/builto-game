// Стык песка с землёй идёт по краям комьев: ком решает целиком, песок он или земля, по тому, что лежит под его серединой.
#ifndef CLODS
#define CLODS

uniform sampler2D lawn_map : repeat_enable, filter_linear; // карта вокруг игрока - Lawn; x - трава, y - высота уступа (0 - карты нет, 0,5 - ровно, 1 - полный), z - доля песка
uniform sampler2D clods : repeat_enable, filter_linear_mipmap; // чья это точка на карте бугров: xy - сколько точек картинки до середины её кома (128 - ноль), z - жребий

const float OWNER = 3.3 / 1.15 / 512.0; // метров на точку картинки

/// kind - доля песка здесь по сетке земли, at - место, lod - уровень картинки бугров, near - насколько верить карте.
/// Отдаёт 1 - песок, 0 - земля. Вдали от стыка картинки не читаются вовсе.
float gritty(float kind, vec2 at, float lod, float near) {
	if (kind < 0.16) return 0.0;
	if (kind > 0.84) return 1.0;
	vec3 own = textureLod(clods, (at * 1.15 + 3.7) / 3.3, max(lod, 0.0)).rgb;
	vec2 mid = at + (own.xy * 255.0 - 128.0) * OWNER;
	vec2 here = textureLod(lawn_map, mid / 128.0, 0.0).gb;
	float k = mix(kind, here.y, near * clamp(here.x * 4.0 - 1.0, 0.0, 1.0));
	return clamp((k - 0.5 + (own.z - 0.5) * 0.22) * 60.0 + 0.5, 0.0, 1.0);
}

#endif
