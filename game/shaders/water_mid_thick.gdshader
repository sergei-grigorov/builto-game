shader_type spatial;
// Глубокая вода поодаль: дна не видно, поэтому она плотная.
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled;
#define MIDDLE
#define THICK
#include "water.gdshaderinc"
