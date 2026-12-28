shader_type spatial;
// Глубокая вода вдали и открытое море в шторм: по ней идут валы. В тихую погоду вместо неё water_far_thick, за валы она не платит, см. Water._each_frame.
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled;
#define FAR
#define GALE
#define THICK
#include "water.gdshaderinc"
