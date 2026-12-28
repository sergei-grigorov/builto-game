shader_type spatial;
// Вода поодаль рядом с судном на плаву: пена у борта, бурун и след.
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled, depth_draw_never;
#define MIDDLE
#define WAKE
#include "water.gdshaderinc"
