shader_type spatial;
// Детали построек из дерева, камня и кирпича: брёвна, доски, дранка, булыжник. Домов в деревне на полэкрана, поэтому здесь только
// то, что им нужно; кладка с рисунком, черепица и штукатурка (виды 28-31), листва и огонь - в multi.gdshader. Формулы света те же.
render_mode skip_vertex_transform, unshaded, fog_disabled, cull_back;
#include "walls.gdshaderinc"
