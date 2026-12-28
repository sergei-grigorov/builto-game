shader_type spatial;
// Дальние люди толпы одной сеткой на всех: в ней уже лежит тело каждого, а место и позу он берёт из своей строки картинки. Вершины те же, что
// у множеств по одному телу, а вызов один. Общее - в crowd.gdshaderinc.
render_mode unshaded, fog_disabled, cull_back;
#define FLOCK
#include "crowd.gdshaderinc"
