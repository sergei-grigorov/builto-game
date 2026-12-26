shader_type spatial;
// То же на рубеже двух ступеней: одна тает, другая проступает.
render_mode unshaded, fog_disabled, cull_back;
#define MELT
#include "crowd.gdshaderinc"
