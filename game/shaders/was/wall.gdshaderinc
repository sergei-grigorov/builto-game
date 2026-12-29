// Общее для multi (всякие множества) и house (детали и модели построек): как рисунок ложится на стены и сколько на них солнца.

/// Кладка и черепица идут через соседние детали не обрываясь: рисунок привязан к месту, а не к детали.
#define LAID \
	if (kind > 30.5) { \
		spot = (VERTEX + 0.9) * 1.3333; /* булыжник издали: лист ложится ровно на лоскут, 1,8 м */ \
	} else if (kind > 27.5) { \
		vec3 ax = normalize(MODEL_MATRIX[0].xyz); \
		vec3 az = normalize(MODEL_MATRIX[2].xyz); \
		vec3 ay = normalize(MODEL_MATRIX[1].xyz); \
		if (kind == 29.0 && abs(az.y) > abs(ax.y)) { spot = spot.zyx; vec3 t = ax; ax = az; az = t; } \
		spot += fract(vec3(dot(base, ax), dot(base, ay), dot(base, az)) * 0.20833) * 4.8; \
		if (kind == 29.0 && ax.y > 0.0) spot.x = -spot.x; \
		if (kind == 28.25) spot *= FINER; \
	}

/// Тень на постройке. Дальше сорока метров теней нет вовсе, и карту не читаем. У каждой доски и бревна свой кусок рисунка.
#define SUNNY \
	if (kind >= 12.0 && kind < 25.5) spot += fract(dot(base, vec3(0.37, 0.71, 0.53))) * (kind >= 17.0 ? vec3((kind == 17.0 || kind == 20.0) && abs(NORMAL.x) > 0.8 ? 0.0 : 3.1, 0.0, 0.0) : vec3(3.1, 1.7, 2.3)); \
	sun.yz = vec2(dot(vec4(world, 1.0), shade_x), dot(vec4(world, 1.0), shade_y)); \
	if (distance(world.xz, wide.xz) < 40.0) sun.x = sun_at(shade_map, sun.yz, world.y, 0.7);

