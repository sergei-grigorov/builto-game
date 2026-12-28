// Готовый цвет из вершин и рисунок поверх него: общее для земли у ног и дальней.
/// Средний цвет слоёв листа ground: травы, земли, скалы, песка и снега. По нему вершина красит землю сама, а точка кладёт рисунок сверху.
const mediump vec3 MEADOW = vec3(0.5309, 0.6364, 0.3103);
const mediump vec3 SOIL = vec3(0.6640, 0.4822, 0.3260);
const mediump vec3 CRAG = vec3(0.6567, 0.6331, 0.6019);
const mediump vec3 DUNE = vec3(0.9062, 0.8086, 0.5782);

/// Рисунок поверх готового цвета: кривая света его чуть усиливает, см. lite. pic - проба, mean - средний цвет слоя.
vec3 over(vec3 done_in, vec3 pic_in, vec3 mean) {
	mediump vec3 done = done_in;
	mediump vec3 p = pic_in / mean;
	return done * (p * (0.75 + 0.25 * p));
}
