shader_type spatial;
// Три-четыре дерева рядом с игроком, см. Flora._veil. Отдельно потому, что отбрасывать точки телефону дорого: лес так не рисуют.
render_mode skip_vertex_transform, unshaded, fog_disabled, cull_back;
#define NEAR
#include "toon.gdshaderinc"
#include "sway.gdshaderinc"
#include "leaf.gdshaderinc"
