shader_type spatial;
// Живые растения: деревья, кусты, трава, посевы. В лесу их на полэкрана, поэтому здесь только листва, хвоя и кора; всё прочее -
// в multi.gdshader. Формулы света и рисунок коры те же.
render_mode skip_vertex_transform, unshaded, fog_disabled, cull_back;
#include "toon.gdshaderinc"
#include "sway.gdshaderinc"
#include "leaf.gdshaderinc"
