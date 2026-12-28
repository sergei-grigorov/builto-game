shader_type spatial;
// Мелкая вода вдали в шторм: по ней идут валы. В тихую погоду вместо неё water_far, за валы она не платит, см. Water._each_frame.
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled, depth_draw_never;
#define FAR
#define GALE
#define CUT
#include "water.gdshaderinc"
