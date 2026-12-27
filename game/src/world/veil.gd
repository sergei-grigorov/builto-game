class_name Veil
## Закрыто ли от глаз: за холмом, за домом, а из дома, трюма или пещеры - за стеной. Верим только сплошному: в ограду, решётку, стекло
## и мелочь луч упирается, а видно сквозь них всё.

const BROAD := 0.24  # уже этого - жердь или прут, сквозь ряд таких видно


## Все точки закрыты. drift - куда глаза сдвинутся, пока спросят снова: из-за угла вещь не должна выскакивать с опозданием.
static func hidden(eye: Vector3, drift: Vector3, pts: Array[Vector3]) -> bool:
	for p in pts:
		if not _shut(eye, p):
			return false
	if drift.length_squared() > 0.01:
		for p in pts:
			if not _shut(eye + drift, p):
				return false
	return true


static func _shut(a: Vector3, b: Vector3) -> bool:
	var h := G.ray(a, b, G.LAYER_TERRAIN | G.LAYER_BUILD)
	if h.is_empty():
		return false
	var c: Object = h.collider
	if not (c is CollisionObject3D) or (c as CollisionObject3D).collision_layer & G.LAYER_TERRAIN:
		return true
	return solid(G.build.piece_at(c, h.shape))


## Сплошная ли деталь: стена, бревно, кладка, пол. Дверь, окно, мебель и всё фигурное - нет.
static func solid(p: Build.Piece) -> bool:
	if p == null or p.fix != "" or p.data.has("form") or p.data.has("poly") or p.stuff in ["glass", "cloth"]:
		return false
	var s := [p.size.x, p.size.y, p.size.z]
	s.sort()
	return s[1] >= BROAD and s[2] >= 0.4


## Куда глаза уйдут за это время.
static func drift(t: float) -> Vector3:
	return (G.player.velocity * Vector3(1, 0, 1)) * t if G.player.vehicle == null and G.player.deck == null else Vector3.ZERO
