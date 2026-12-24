class_name Wall
## Стена целиком. Каждое бревно по отдельности ещё лежит, но когда в каком-то ряду вырублено больше половины,
## стену ведёт: всё, что выше, валится, а за ней крыша и верх соседних стен. То же, если брёвна перерублены друг
## над другом: половинки держатся только за углы, и стена раскрывается по шву.

const LEAST := 0.52  # доля ряда, ниже которой стена не стоит


## p - деталь, которую только что вырубили или убрали.
static func check(p: Build.Piece, at := Vector3.INF) -> void:
	if p.fix != "" or p.size.x < 0.12 or absf(p.xf.basis.x.y) > 0.3 or absf(p.xf.basis.y.y) < 0.6 and absf(p.xf.basis.z.y) < 0.6:
		return
	var b := G.build
	var d := (p.xf.basis.x * Vector3(1, 0, 1)).normalized()
	var n := d.cross(Vector3.UP)
	var o := p.xf.origin
	var plane := {}
	for id in b.structure.near(o, 7.0):
		var q: Build.Piece = b.parts.get(id)
		if q and q.fix == "" and not q.data.has("poly") and absf((q.xf.origin - o).dot(n)) < 0.24 and absf(q.xf.basis.x.dot(d)) > 0.9 and _tall(q) > 0.08:
			plane[id] = q
	# Соседний дом в той же линии - не наша стена: берём только то, что срослось с этим местом.
	var wall: Array[Build.Piece] = []
	var next: Array[int] = []
	for id: int in plane:
		var q: Build.Piece = plane[id]
		if absf((q.xf.origin - o).dot(d)) < (q.size.x + p.size.x) * 0.5 + 0.1 and absf(q.xf.origin.y - o.y) < _tall(p) * 1.3:
			next.append(id)
	while not next.is_empty():
		var id: int = next.pop_back()
		if not plane.has(id):
			continue
		wall.append(plane[id])
		plane.erase(id)
		for nb in b.structure.neighbors(id):
			if plane.has(nb):
				next.append(nb)
	if wall.size() < 5:
		return
	# Ряды по высоте; ряд, от которого не осталось ничего, тоже считается.
	var rh := maxf(0.12, _tall(p) * 0.92)
	var lo := 1e9
	var hi := -1e9
	var x0 := 1e9
	var x1 := -1e9
	for q in wall:
		lo = minf(lo, q.xf.origin.y)
		hi = maxf(hi, q.xf.origin.y)
		var c := (q.xf.origin - o).dot(d)
		x0 = minf(x0, c - q.size.x * 0.5)
		x1 = maxf(x1, c + q.size.x * 0.5)
	var rows := roundi((hi - lo) / rh) + 1
	if rows < 4 or x1 - x0 < 1.6:
		return
	if at != Vector3.INF:
		var seam := {}
		var cx := (at - o).dot(d)
		var low := 1e9
		for q in wall:
			var sev: int = q.data.get("sev", 0)
			var c := (q.xf.origin - o).dot(d)
			var right := 1.0 if q.xf.basis.x.dot(d) > 0.0 else -1.0
			if sev & 1 and absf(c - q.size.x * 0.5 * right - cx) < 0.75 or sev & 2 and absf(c + q.size.x * 0.5 * right - cx) < 0.75:
				seam[roundi((q.xf.origin.y - lo) / rh)] = true
				low = minf(low, q.xf.origin.y)
		var enough := clampi(ceili(rows * 0.34), 3, 4)
		if seam.size() >= enough:
			_topple(wall, low - rh * 0.5, Vector3(at.x, low, at.z), n)
			return
		if seam.size() == enough - 1:
			G.snd.any("creak", 3, at, 5.0)
			Fx.dust(at, 0.8)
			G.say(Lang.t("Стена трещит: ещё одно бревно - и рухнет"), "bad")
	# Смотрим ряд, из которого рубили: фронтоны и проёмы, задуманные строителем, не в счёт.
	var bad := -1
	var mine := roundi((o.y - lo) / rh)
	if mine > rows - 3:
		return
	for r: int in [mine]:
		var y := o.y
		var spans: Array = []
		for q in wall:
			if absf(q.xf.origin.y - y) < rh * 0.62:
				var c := (q.xf.origin - o).dot(d)
				spans.append([c - q.size.x * 0.5, c + q.size.x * 0.5])
		spans.sort_custom(func(a: Array, e: Array) -> bool: return a[0] < e[0])
		var cover := 0.0
		var end := -1e9
		for s: Array in spans:
			cover += maxf(0.0, float(s[1]) - maxf(end, float(s[0])))
			end = maxf(end, float(s[1]))
		if cover / (x1 - x0) < LEAST:
			bad = r
			break
	if bad < 0:
		return
	_topple(wall, o.y, o, n)


static func _tall(q: Build.Piece) -> float:
	return absf(q.xf.basis.y.y) * q.size.y + absf(q.xf.basis.z.y) * q.size.z


## Обвал: сперва сама стена, через полсекунды - крыша, следом верх соседних стен.
static func _topple(wall: Array[Build.Piece], from: float, o: Vector3, n: Vector3) -> void:
	var b := G.build
	var top := -1e9
	var mid := Vector3.ZERO
	var ids := b.structure.cluster(wall[0].id, 900)
	for id in ids:
		mid += (b.parts[id] as Build.Piece).xf.origin
	mid /= maxi(1, ids.size())
	# Стена заваливается наружу: чем выше бревно, тем дальше летит.
	var out := n * signf((o - mid).dot(n) + 0.001)
	for q in wall:
		top = maxf(top, q.xf.origin.y)
		if q.xf.origin.y > from + 0.05:
			b.doom(q.id, 0.45 + (top - q.xf.origin.y) * 0.10 + G.rng.randf_range(0.0, 0.12), out * (1.2 + (q.xf.origin.y - from) * 1.1))
	for id in ids:
		var q: Build.Piece = b.parts.get(id)
		if q == null or q in wall or b._grounded(q) or G.flat(q.xf.origin - o).length() > 8.0:
			continue
		var y := q.xf.origin.y
		if y > top - 0.25:
			b.doom(id, G.rng.randf_range(0.9, 1.7))
		elif y > from + (top - from) * 0.45 and G.rng.randf() < 0.75:
			var away := (q.xf.origin - mid) * Vector3(1, 0, 1)
			b.doom(id, G.rng.randf_range(1.3, 2.2), away.normalized() * 1.6)
	G.snd.any("creak", 3, o, 6.0)
	G.snd.at("collapse", o, 5.0)
	Fx.dust(o, 1.4)
	G.player.shake(clampf(7.0 / maxf(2.0, o.distance_to(G.player.global_position)), 0.0, 0.8))
	G.say(Lang.t("Стену ведёт, отойди!"), "bad")
