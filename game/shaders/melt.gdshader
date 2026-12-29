shader_type spatial;
// Постройка, пока сменяется её подробность (Melt). Отдельно от house: отсев точек отнимает у видеочипа ранний отбор по глубине,
// и платить за него должны только те, кто тает.
render_mode skip_vertex_transform, unshaded, fog_disabled, cull_back;
#define WIDE
#define MELT
#include "walls.gdshaderinc"
