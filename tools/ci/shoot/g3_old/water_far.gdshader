shader_type spatial;
// Мелкая вода вдали и вся даль, пока она грузится.
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled, depth_draw_never;
#define FAR
#define CUT
#include "water.gdshaderinc"
