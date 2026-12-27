shader_type spatial;
// Глубокая вода вдали и открытое море: дна не видно, поэтому она плотная.
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled;
#define FAR
#define THICK
#include "water.gdshaderinc"
