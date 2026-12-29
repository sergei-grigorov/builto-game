shader_type spatial;
// Детали и модели построек: кладка, черепица, штукатурка вместе с деревом. Тот же multi без ветра и без смены ступеней по расстоянию:
// домов в городе половина всех вершин кадра, и лишнее в каждой стоило миллисекунд. Что качается (виды 1-5, 15, 21) - рисует multi.
render_mode skip_vertex_transform, unshaded, fog_disabled, cull_back;
#define WIDE
#include "walls.gdshaderinc"
