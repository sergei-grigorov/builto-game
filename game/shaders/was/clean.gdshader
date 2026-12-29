shader_type spatial;
// Детали построек без всякого рисунка: кирпич, камень, черепица, железо, глина. Цвет у них готов уже в вершинах, и точке считать нечего.
// Картинка та же, что у built, но от вершины к точке едет три числа вместо двадцати с лишним. Когда ложится снег, их красит built (G.snow).
render_mode unshaded, fog_disabled, cull_back;
#define CLEAN
#include "built.gdshaderinc"
