shader_type spatial;
// Вода у ног рядом с судном на плаву: пена у борта, бурун и след.
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled, depth_draw_never;
#define NEAR
#define WAKE
#include "water.gdshaderinc"
