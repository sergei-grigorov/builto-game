shader_type spatial;
// То же для множеств: деревья, кусты, трава.
render_mode skip_vertex_transform, unshaded, fog_disabled, cull_back;
#define MANY
#include "thing.gdshaderinc"
