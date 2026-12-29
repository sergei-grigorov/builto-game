shader_type spatial;
// Постройка, пока сменяется её подробность (Melt). Отдельно от house: отсев точек отнимает у видеочипа ранний отбор по глубине,
// и платить за него должны только те, кто тает.
render_mode unshaded, fog_disabled, cull_back;
#define MELT
#include "house.gdshaderinc"
