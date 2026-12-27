shader_type spatial;
// Вода у ног рядом с судном: внутри корпуса её нет.
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled, depth_draw_never;
#define NEAR
#define HULLS
#include "water.gdshaderinc"
