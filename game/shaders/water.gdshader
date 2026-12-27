shader_type spatial;
// Вода у ног, см. water.gdshaderinc.
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled, depth_draw_never;
#define NEAR
#include "water.gdshaderinc"
