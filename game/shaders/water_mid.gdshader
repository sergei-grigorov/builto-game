shader_type spatial;
// Мелкая вода поодаль: дно просвечивает.
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled, depth_draw_never;
#define MIDDLE
#include "water.gdshaderinc"
