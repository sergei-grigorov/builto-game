extends RefCounted
## Рубка и опора построек. s - вид: кора, цвет и толщина вне среза прежние; w - перерубленное с двух сторон выпадает, концы держит сруб,
## бревно без углов и без соседа снизу падает; f - пол второго этажа: рубится одна доска, без балки пролёт проваливается с вещами и людьми,
## дом стоит; r - запись и загрузка: доски и рубленые брёвна те же, старые записи открываются; b - чем бьёт главная кнопка: своё, чужое, острог; t - сколько стоит удар и распад настила.

var T: Node
var c: Vector3


func run(t: Node, seed_v: int) -> void:
	T = t
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "swfbrt"
	var kinds: Array = Array(a[4].split(",")) if a.size() > 4 else ["burgher", "farm"]
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 90.0)
	G.sky.wind = 0.2
	G.sky.time = 3.45
	c = await load("res://tests/run_houses.gd").field(t)
	await t.put(c + Vector3(0, 0.4, -9))
	if only.contains("s"):
		_shape()
	if only.contains("w"):
		await _wall()
		await _fence()
		await _pier()
	if only.contains("b"):
		await _buttons()
	if only.contains("f"):
		G.player.set_physics_process(false)
		for i in kinds.size():
			await _floor(str(kinds[i]), i)
	if only.contains("r"):
		await _record(str(kinds[0]))
	if only.contains("t"):
		_cost()


# --- вид


static func _piece(item: String, size: Vector3, data: Dictionary = {}) -> Build.Piece:
	var id := G.build.add(item, Transform3D(Basis.IDENTITY, Vector3(0, 900.0, 0)), size, data, true)
	return G.build.parts[id]


## Точки сетки в метрах целого: [место, цвет, вид].
static func _points(m: Mesh, full: Vector3) -> Array:
	var a := m.surface_get_arrays(0)
	var used := {}
	for i: int in a[Mesh.ARRAY_INDEX]:
		used[i] = true
	var out := []
	for i: int in used:
		out.append([(a[Mesh.ARRAY_VERTEX][i] as Vector3) * full, a[Mesh.ARRAY_COLOR][i], (a[Mesh.ARRAY_TEX_UV][i] as Vector2).x])
	return out


static func _same(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < 0.02


func _shape() -> void:
	for q: Array in [["log", Vector3(4.0, 0.32, 0.32)], ["beam", Vector3(3.6, 0.15, 0.16)], ["stick", Vector3(1.9, 0.08, 0.08)], ["log_clean", Vector3(3.0, 0.2, 0.2)], ["plank", Vector3(1.8, 0.11, 0.3)]]:
		var p := _piece(q[0], q[1])
		var was := _points(G.mesh(p.mesh), p.size)
		Notch.chop(p.data, p.size, Vector3(0.4, p.size.y * 0.5, 0), 0.6, false)
		var w: Array = Build.whole(p)
		var m: ArrayMesh = Notch.carve.callv(Build._wood(p))
		var now := _points(m, p.size)
		var bare := 0
		var odd := 0
		var fat := 0.0
		var near := 0.0
		for e: Array in now:
			if _same(e[1], Notch.WOOD):
				bare += 1
				near = maxf(near, absf((e[0] as Vector3).x - 0.4))
			elif absf((e[0] as Vector3).x - 0.4) > 0.45 and not was.any(func(o: Array) -> bool: return (o[0] as Vector3).distance_to(e[0]) < 0.001 and _same(o[1], e[1]) and is_equal_approx(o[2], e[2])):
				odd += 1
			fat = maxf(fat, Vector2(e[0].y, e[0].z).length())
		var thick := 0.0
		for o: Array in was:
			thick = maxf(thick, Vector2(o[0].y, o[0].z).length())
		T.ok(bare > 12 and near < 0.5, "%s: светлый только срез: точек %d, не дальше %.2f м" % [q[0], bare, near])
		T.ok(odd == 0, "%s: вне среза всё прежнее, чужих точек %d" % [q[0], odd])
		T.ok(fat <= thick + 0.001, "%s: не толще прежнего: %.3f и %.3f" % [q[0], fat, thick])
		T.ok((w[0] as Transform3D).is_equal_approx(G.build.visual_xf(p)), "%s: стоит там же" % q[0])
		# Половина: тот же кусок того же бревна.
		var half: Dictionary = Notch.halves(p.data, 0.4, p.size)[1]
		var h := _piece(q[0], Vector3(float(half.len), p.size.y, p.size.z), half.data)
		h.xf = p.xf * Transform3D(Basis.IDENTITY, Vector3(float(half.mid), 0, 0))
		h.mesh = p.mesh
		T.ok((Build.whole(h)[0] as Transform3D).is_equal_approx(w[0]), "%s: половина рисуется от того же целого" % q[0])
		var lo := INF
		for e: Array in _points(Notch.carve.callv(Build._wood(h)), p.size):
			lo = minf(lo, (e[0] as Vector3).x)
		T.ok(absf(lo - 0.4) < 0.02, "%s: половина начинается у среза: %.2f" % [q[0], lo])
		_clear([p.id, h.id])
	var red := _piece("beam", Vector3(2.0, 0.2, 0.2), {"paint": "a03020"})
	Notch.chop(red.data, red.size, Vector3(0, 0.1, 0), 0.5, false)
	var tone := Paint.tint(red, red.mesh)
	var base: Color = (G.mesh(red.mesh).surface_get_arrays(0)[Mesh.ARRAY_COLOR] as PackedColorArray)[0]
	T.ok(_points(Notch.carve.callv(Build._wood(red)), red.size).any(func(e: Array) -> bool: return absf((e[1] as Color).r - minf(1.0, base.r * tone.r)) < 0.02 and absf((e[1] as Color).g - base.g * tone.g) < 0.02), "краска на рубленом брусе цела")
	_clear([red.id])


static func _clear(ids: Array) -> void:
	G.build.lifting = true
	for id: int in ids:
		if G.build.parts.has(id):
			G.build.remove(id)
	G.build.lifting = false


# --- стена


## Клеть из брёвен 4 на 4 м, семь венцов.
func _hut(at: Vector3, holes: Array = [], data: Dictionary = {}) -> Array:
	var list: Array = []
	for s: float in [-1.0, 1.0]:
		for q: Array in Blueprint._wall("log", 4.48, 2.1, holes if s < 0.0 else [], 0.0):
			list.append([q, Transform3D(Basis.IDENTITY, at + Vector3(0, 0, s * 2.0))])
		for q: Array in Blueprint._wall("log", 4.48, 2.1, [], 0.15):
			list.append([q, Transform3D(Basis(Vector3.UP, PI * 0.5), at + Vector3(s * 2.0, 0, 0))])
	var ids := []
	for e: Array in list:
		ids.append(G.build.add(e[0][0], (e[1] as Transform3D) * (e[0][1] as Transform3D), e[0][2], data.duplicate(), true))
	return ids


func _front(ids: Array, at: Vector3, row: int) -> Array:
	return ids.filter(func(id: int) -> bool:
		var p: Build.Piece = G.build.parts.get(id)
		return p != null and absf(p.xf.origin.z - at.z + 2.0) < 0.1 and absf(p.xf.origin.y - at.y - 0.15 - row * 0.3) < 0.1)


static func _near(at: Vector3, r: float) -> Array:
	return Array(G.build.structure.near(at, r)).map(func(id: int) -> Build.Piece: return G.build.parts[id])


func _wall() -> void:
	var at := c + Vector3(0, 0.02, 0)
	var ids := _hut(at)
	await T.sec(1.0)
	for id: int in ids:
		G.build._dirty[id] = true
	await T.sec(1.5)
	T.ok(ids.all(func(id: int) -> bool: return G.build.parts.has(id)), "сруб стоит: %d брёвен" % ids.size())
	var log_: Build.Piece = G.build.parts[_front(ids, at, 3)[0]]
	var y := log_.xf.origin
	var n := 0
	while G.build.parts.has(log_.id) and n < 60:
		G.build.chew(log_, y + Vector3(-0.7, 0, -0.16), 0.2)
		n += 1
	await T.sec(1.2)
	var left := _near(y, 2.2).filter(func(p: Build.Piece) -> bool: return p.data.has("sev"))
	T.ok(left.size() == 2, "перерубил раз: обе половины на месте: %d" % left.size())
	var right: Array = left.filter(func(p: Build.Piece) -> bool: return p.xf.origin.x > y.x)
	T.ok(right.size() == 1 and right[0].data.has("was"), "половина помнит, из какого бревна")
	G.build.cut(right[0], y + Vector3(0.7, 0, -0.16))
	await T.sec(1.5)
	await T.sec(1.5)
	left = _near(y, 2.4).filter(func(p: Build.Piece) -> bool: return p.data.has("sev"))
	T.ok(not left.any(func(p: Build.Piece) -> bool: return int(p.data.sev) == 3), "вырубленная середина выпала")
	T.ok(left.size() == 2, "концы держит сруб: %d" % left.size())
	T.ok(ids.filter(func(id: int) -> bool: return G.build.parts.has(id)).size() == ids.size() - 1, "остальные брёвна на месте: %d из %d" % [ids.filter(func(id: int) -> bool: return G.build.parts.has(id)).size(), ids.size() - 1])
	var fell := G.loose.get_children().filter(func(q: Node) -> bool: return q is LooseItem and (q as LooseItem).st.id == "log" and (q as LooseItem).global_position.distance_to(y) < 4.0)
	T.ok(fell.size() == 1 and absf((fell[0] as LooseItem).global_position.z - y.z) > 0.3 and (fell[0] as LooseItem).global_position.y < y.y - 0.4, "середина выкатилась из стены и лежит на земле: %s" % [fell.map(func(q: LooseItem) -> Vector3: return (q.global_position - y).snappedf(0.1))])
	T.ok(fell.size() == 1 and (fell[0] as LooseItem).st.has("tips"), "упавшая середина с остриями")
	_clear(ids + left.map(func(p: Build.Piece) -> int: return p.id))
	_sweep()


func _sweep() -> void:
	for q: Node in G.loose.get_children():
		if q is LooseItem and (q as LooseItem).global_position.distance_to(c) < 20.0:
			q.queue_free()


func _fence() -> void:
	var B := G.build
	var up := Basis(Vector3.BACK, PI * 0.5)
	var posts := []
	for i in 3:
		posts.append(B.add("log", Transform3D(up, c + Vector3(i * 2.2 - 2.2, 0.55, 0)), Vector3(1.7, 0.16, 0.16), {}, true))
	var rails := []
	for h: float in [0.5, 1.0]:
		rails.append(B.add("stick", Transform3D(Basis.IDENTITY, c + Vector3(0, h, -0.11)), Vector3(4.6, 0.09, 0.09), {}, true))
	for id: int in rails:
		B._dirty[id] = true
	await T.sec(1.2)
	T.ok((posts + rails).all(func(id: int) -> bool: return B.parts.has(id)), "забор стоит")
	var rail: Build.Piece = B.parts[rails[1]]
	B.cut(rail, c + Vector3(0.5, 1.0, -0.11))
	var r2: Array = _near(c + Vector3(1.3, 1.0, -0.11), 0.3).filter(func(p: Build.Piece) -> bool: return p.item == "stick" and p.data.has("sev"))
	B.cut(r2[0], c + Vector3(1.7, 1.0, -0.11))
	await T.sec(1.2)
	var left := _near(c + Vector3(0, 1.0, 0), 3.0).filter(func(p: Build.Piece) -> bool: return p.item == "stick" and p.data.has("sev"))
	T.ok(not left.any(func(p: Build.Piece) -> bool: return int(p.data.sev) == 3), "середина жерди упала")
	T.ok(left.size() == 2, "концы жерди на столбах: %d" % left.size())
	var post: Build.Piece = B.parts[posts[0]]
	B.cut(post, c + Vector3(-2.2, 0.62, 0))
	await T.sec(0.3)
	var top: Array = _near(c + Vector3(-2.2, 1.0, 0), 0.5).filter(func(p: Build.Piece) -> bool: return p.item == "log" and p.data.has("sev") and p.xf.origin.y > c.y + 0.7)
	if not top.is_empty():
		B.cut(top[0], c + Vector3(-2.2, 1.2, 0))
	await T.sec(1.2)
	T.ok(not _near(c + Vector3(-2.2, 0.9, 0), 1.0).any(func(p: Build.Piece) -> bool: return p.item == "log" and int(p.data.get("sev", 0)) == 3), "середина столба упала")
	_clear(_near(c + Vector3(0, 0.6, 0), 4.0).map(func(p: Build.Piece) -> int: return p.id))
	_sweep()


## Простенок между двумя окнами: выбили нижнее бревно - верхние короткие падают, перемычка стоит.
func _pier() -> void:
	var at := c + Vector3(0, 0.02, 0)
	var ids := _hut(at, [[-1.4, -0.5, 0.6, 1.8], [0.5, 1.4, 0.6, 1.8]])
	await T.sec(1.0)
	var mid := func(row: int) -> int:
		for id: int in _front(ids, at, row):
			if absf((G.build.parts[id] as Build.Piece).xf.origin.x - at.x) < 0.2:
				return id
		return -1
	var rows := [2, 3, 4, 5].map(func(r: int) -> int: return mid.call(r))
	T.ok(not rows.has(-1), "простенок из четырёх брёвен")
	G.build.knock(rows[0])
	await T.sec(1.5)
	T.ok(rows.all(func(id: int) -> bool: return not G.build.parts.has(id)), "выбил нижнее - упал весь простенок: осталось %d" % rows.filter(func(id: int) -> bool: return G.build.parts.has(id)).size())
	T.ok(ids.filter(func(id: int) -> bool: return G.build.parts.has(id)).size() == ids.size() - 4, "стена и перемычка стоят")
	_clear(ids)
	_sweep()


# --- пол второго этажа


func _floor(kind: String, no: int) -> void:
	var B := G.build
	var at := Transform3D(Basis.IDENTITY, c + Vector3(0, 0.45, 0))
	var s := Houses.stand(kind, at, "", no)
	var ids: Array = s.ids
	await T.sec(1.5)
	var h: Dictionary = s.home
	var y := at.origin.y + float(h.lift) + float(h.H)
	var sheets := ids.filter(func(id: int) -> bool: return Flooring.sheet(B.parts[id]) and absf((B.parts[id] as Build.Piece).xf.origin.y - y) < 0.1)
	var big: Build.Piece = B.parts[sheets[0]]
	var beams: Array = ids.filter(func(id: int) -> bool: return (B.parts[id] as Build.Piece).item == "beam" and not Flooring.joist(B.parts[id], big.xf, big.size).is_empty() and absf((B.parts[id] as Build.Piece).xf.origin.y - y + 0.13) < 0.03)
	beams.sort_custom(func(a: int, b: int) -> bool: return B.parts[a].xf.origin.x < B.parts[b].xf.origin.x)
	T.ok(sheets.size() >= 2 and beams.size() == 3, "%s: листов %d, балок %d" % [kind, sheets.size(), beams.size()])
	var was_ := {}
	for id: int in ids:
		was_[id] = B.parts.get(id)
	# Удар снизу по потолку: лист распался, но рубится одна доска.
	var spot := Vector3(at.origin.x + float(h.w) * 0.13, y - 0.055, big.xf.origin.z)
	var kin := big.data.size()
	B.chew(big, spot, 0.05)
	var boards := _near(spot, 6.0).filter(func(p: Build.Piece) -> bool: return p.data.has("slat"))
	T.ok(boards.size() in range(8, 25) and not B.parts.has(big.id), "%s: полоса под рукой стала досками: %d (данных было %d)" % [kind, boards.size(), kin])
	T.ok(boards.filter(func(p: Build.Piece) -> bool: return p.data.has("cuts")).size() == 1, "%s: зарубка на одной доске" % kind)
	T.ok(boards.all(func(p: Build.Piece) -> bool: return p.size.x < float(h.w) * 0.32 and p.size.z < 0.4), "%s: доски от балки до балки" % kind)
	var hit: Build.Piece = boards.filter(func(p: Build.Piece) -> bool: return p.data.has("cuts"))[0]
	# Взялись за балку: остальной пол расходится по полосе за кадр.
	B._unroll_over(B.parts[beams[0]])
	await T.till(func() -> bool: return B._unroll.is_empty(), 5.0)
	await T.sec(0.3)
	boards = _near(spot, 7.0).filter(func(p: Build.Piece) -> bool: return p.data.has("slat"))
	T.ok(boards.size() > 40 and not _near(spot, 5.0).any(func(p: Build.Piece) -> bool: return Flooring.sheet(p) and absf(p.xf.origin.y - y) < 0.1 and p.size.z > 2.0), "%s: весь пол - доски: %d" % [kind, boards.size()])
	for id: int in ids:
		if B.parts.has(id):
			B._dirty[id] = true
	for p: Build.Piece in boards:
		B._dirty[p.id] = true
	await T.sec(2.0)
	var gone := (boards.filter(func(p: Build.Piece) -> bool: return not B.parts.has(p.id)) + was_.values().filter(func(p: Build.Piece) -> bool: return not B.parts.has(p.id) and p.size.z < 1.0)).map(func(p: Build.Piece) -> String: return "%s %s %s" % [p.item, (at.affine_inverse() * p.xf.origin).snappedf(0.1), p.size.snappedf(0.01)])
	T.ok(gone.is_empty(), "%s: дом с досками стоит, пропало %s" % [kind, gone])
	B.cut(hit, spot)
	await T.sec(1.5)
	var now := boards.filter(func(p: Build.Piece) -> bool: return B.parts.has(p.id))
	T.ok(now.size() == boards.size() - 1, "%s: перерубил доску - остальные лежат: %d из %d" % [kind, now.size(), boards.size() - 1])
	# Кровать и человек над левой балкой.
	if not B.parts.has(beams[0]):
		return
	var mid: Build.Piece = B.parts[beams[0]]
	var x := mid.xf.origin.x
	var z := big.xf.origin.z - 0.4
	var bed := B.add("bed", Transform3D(Basis.IDENTITY, Vector3(x - 0.55, y + 0.055 + 0.3, z)), (Items.get_def("bed").part.size as Vector3), {}, true)
	var box := B.add("table", Transform3D(Basis.IDENTITY, Vector3(at.origin.x + float(h.w) * 0.40, y + 0.055 + (Items.get_def("table").part.size as Vector3).y * 0.5, z)), (Items.get_def("table").part.size as Vector3), {}, true)
	G.player.set_physics_process(true)
	await T.put(Vector3(x + 0.7, y + 0.15, big.xf.origin.z))
	await T.sec(1.0)
	T.ok(G.player.global_position.y > y - 0.1, "%s: стою на втором этаже" % kind)
	B.cut(mid, Vector3(x, y - 0.13, big.xf.origin.z))
	await T.sec(3.0)
	now = boards.filter(func(p: Build.Piece) -> bool: return B.parts.has(p.id))
	var hang := now.filter(func(p: Build.Piece) -> bool: return absf(p.xf.origin.x - x) < float(h.w) * 0.2 and absf(p.xf.origin.z - big.xf.origin.z) < big.size.z * 0.5 - 0.7)
	T.ok(hang.is_empty(), "%s: перерубил балку - пролёт провалился, висит досок %d %s" % [kind, hang.size(), hang.slice(0, 3).map(func(p: Build.Piece) -> Vector3: return (at.affine_inverse() * p.xf.origin).snappedf(0.1))])
	var far := boards.filter(func(p: Build.Piece) -> bool: return p.xf.origin.x > at.origin.x + 0.1)
	T.ok(far.filter(func(p: Build.Piece) -> bool: return B.parts.has(p.id)).size() >= far.size() - 1, "%s: над целыми балками пол лежит: %d из %d" % [kind, far.filter(func(p: Build.Piece) -> bool: return B.parts.has(p.id)).size(), far.size()])
	T.ok(not B.parts.has(bed), "%s: кровать упала" % kind)
	var float_ := _near(Vector3(x, y + 0.8, big.xf.origin.z), 3.0).filter(func(p: Build.Piece) -> bool: return p.data.has("nook") and not Nooks.hung(p.data.nook) and p.stuff != "stone" and absf(p.xf.origin.y - p.size.y * 0.5 - y) < 0.2 and not B._propped(p))
	T.ok(float_.is_empty(), "%s: мебель над дырой не висит: %s" % [kind, float_.map(func(p: Build.Piece) -> String: return str(p.data.nook))])
	T.ok(B.parts.has(box), "%s: стол над целым пролётом стоит" % kind)
	var by := []
	for o: Vector3 in [Vector3.ZERO, Vector3(0.25, 0, 0), Vector3(-0.25, 0, 0), Vector3(0, 0, 0.25), Vector3(0, 0, -0.25)]:
		var hit_ := G.ray(G.player.global_position + o + Vector3(0, 0.5, 0), G.player.global_position + o - Vector3(0, 0.6, 0), G.SOLID, [G.player.get_rid()])
		if not hit_.is_empty():
			var on := B.piece_at(hit_.collider, hit_.shape)
			by.append("%s %.2f" % [str(on.data.get("nook", on.item)) + str(on.size.snappedf(0.1)) if on else str(hit_.collider), hit_.position.y - y])
	T.ok(G.player.global_position.y < y - 0.8, "%s: игрок провалился: %.1f м, рядом %s" % [kind, G.player.global_position.y - y, by])
	# Вещи над этим пролётом и листы, что разошлись на доски, не в счёт.
	var lost := ids.filter(func(id: int) -> bool: return not B.parts.has(id) and id != mid.id).map(func(id: int) -> Build.Piece: return was_[id]).filter(func(p: Build.Piece) -> bool: return not p.data.has("nook") and p.fix == "" and p.size.z < 1.0)
	T.ok(lost.is_empty(), "%s: стены и крыша на месте, пропало %s" % [kind, lost.map(func(p: Build.Piece) -> String: return "%s %s %s" % [p.item, (at.affine_inverse() * p.xf.origin).snappedf(0.1), p.size.snappedf(0.01)])])
	# Остальные балки.
	for i in [1, 2]:
		if B.parts.has(beams[i]):
			B.cut(B.parts[beams[i]], Vector3(B.parts[beams[i]].xf.origin.x, y - 0.13, big.xf.origin.z))
	await T.sec(3.5)
	now = boards.filter(func(p: Build.Piece) -> bool: return B.parts.has(p.id) and absf(p.xf.origin.z - big.xf.origin.z) < big.size.z * 0.5 - 0.7)
	T.ok(now.is_empty(), "%s: без балок пола нет, висит %d" % [kind, now.size()])
	G.player.set_physics_process(false)
	await T.put(c + Vector3(0, 0.4, -16))
	for f: Fire in G.fires.list.duplicate():
		if f.folk and f.global_position.distance_to(c) < 14.0:
			G.fires.drop(f)
	_clear(_near(c + Vector3(0, 4, 0), 16.0).map(func(p: Build.Piece) -> int: return p.id))
	B._dirty.clear()
	_sweep()
	await T.sec(0.3)


# --- кнопки


func _face(n: String) -> int:
	var a := G.player.acts
	for i in a.face.size():
		if a.face[i] >= 0 and a.list[a.face[i]].n == Lang.t(n):
			return i
	return -1


func _buttons() -> void:
	var A := G.player.acts
	var at := c + Vector3(0, 0.02, 0)
	var ids := _hut(at, [], {"folk": 1})
	T.hold("axe_iron")
	await T.put(at + Vector3(0, 0.3, -3.6))
	await T.sec(0.6)
	var spot := at + Vector3(0, 1.35, -2.16)
	await T.aim(spot)
	A._look(true)
	T.ok(_face("Прорубить") >= Rank.BIG, "чужая стена: рубить - малой кнопкой, место %d %s" % [_face("Прорубить"), A.list.map(func(q: Dictionary) -> String: return q.n)])
	T.ok(_face("Расшатывать руками") < 0, "без острога руками не расшатывают")
	A.tap(_face("Прорубить"))
	A.release()
	await T.sec(1.2)
	A._look(true)
	T.ok(_face("Прорубить") == 0, "ударил нарочно - рубить главной, место %d" % _face("Прорубить"))
	G.player.yaw += PI
	await T.sec(1.6)
	await T.aim(spot)
	A._look(true)
	T.ok(_face("Прорубить") >= Rank.BIG, "отвернулся - снова малой, место %d" % _face("Прорубить"))
	# Острог: узник внутри с топором и с пустыми руками.
	for id: int in ids:
		(G.build.parts[id] as Build.Piece).data.jail = true
	await T.put(at + Vector3(0, 0.3, 0))
	await T.sec(0.5)
	await T.aim(at + Vector3(0, 1.35, -1.84))
	var J := G.folk.jail
	var see := func() -> void:
		J.on = {"at": G.arr(at), "yaw": 0.0, "ids": ids, "out": false, "v": ""}
		A._look(true)
		J.on = {}
	see.call()
	T.ok(_face("Расшатывать руками") >= Rank.BIG and _face("Прорубить") >= 0, "острог с топором: рубить %d, руками %d" % [_face("Прорубить"), _face("Расшатывать руками")])
	T.hold("")
	await T.sec(0.5)
	see.call()
	T.ok(_face("Расшатывать руками") == 0, "острог без инструмента: руками главной, место %d" % _face("Расшатывать руками"))
	T.ok(A.list.filter(func(q: Dictionary) -> bool: return q.n == Lang.t("Расшатывать руками") and q.kind == "shake").size() == 1, "руками - без замаха")
	_clear(ids)


# --- цена


func _cost() -> void:
	G.player.set_physics_process(false)
	for q: Array in [["log", Vector3(4.0, 0.32, 0.32)], ["beam", Vector3(3.6, 0.15, 0.16)], ["plank", Vector3(1.8, 0.11, 0.3)]]:
		var p := _piece(q[0], q[1])
		Notch.chop(p.data, p.size, Vector3(0.4, p.size.y * 0.5, 0), 0.6, false)
		var src: Array = Build._wood(p)
		var b := Time.get_ticks_usec()
		for i in 10:
			Notch.carve.callv(src)
		print("    %s: зарубка в потоке %.2f мс" % [q[0], (Time.get_ticks_usec() - b) / 10000.0])
		var n := MeshInstance3D.new()
		G.build.add_child(n)
		b = Time.get_ticks_usec()
		Build._hewn(n, p, 1)
		print("    %s: в кадре при ударе %.2f мс" % [q[0], (Time.get_ticks_usec() - b) / 1000.0])
		n.queue_free()
		_clear([p.id])
	for kind: String in ["burgher", "rent"]:
		var s := Houses.stand(kind, Transform3D(Basis.IDENTITY, c + Vector3(0, 0.45, 0)), "", 0)
		for id: int in (s.ids as Array).duplicate():
			var p: Build.Piece = G.build.parts.get(id)
			if p and Flooring.sheet(p) and p.xf.origin.y > c.y + 2.0 and p.size.z > 2.0:
				var b := Time.get_ticks_usec()
				var all := G.build.strip(p, p.xf.origin)
				var m := Time.get_ticks_usec()
				print("    %s: настил %s, удар по доске %.2f мс" % [kind, p.size.snappedf(0.1), (m - b) / 1000.0])
				var most := 0.0
				var left := Flooring.rest.duplicate()
				var n := 0
				while not left.is_empty():
					b = Time.get_ticks_usec()
					n += Flooring.split(G.build.parts[left.pop_back()]).size()
					left.append_array(Flooring.rest)
					most = maxf(most, (Time.get_ticks_usec() - b) / 1000.0)
				print("    %s: остальной пол, досок %d, самая долгая полоса %.2f мс, одна %s" % [kind, n, most, all.size.snappedf(0.1)])
		for i in 3:
			var log_: Build.Piece = _near(c + Vector3(0, 3, 0), 6.0).filter(func(p: Build.Piece) -> bool: return p.item == "beam" and p.size.x > 3.0 and not p.data.has("cuts"))[0]
			var b := Time.get_ticks_usec()
			G.build.chew(log_, log_.xf.origin, 0.02)
			print("    %s: удар по балке %.2f мс" % [kind, (Time.get_ticks_usec() - b) / 1000.0])
		_clear(_near(c + Vector3(0, 4, 0), 16.0).map(func(p: Build.Piece) -> int: return p.id))


# --- запись


## Что видно у детали: место, размер, сетка, из чего она вырублена.
static func _mark(p: Build.Piece) -> String:
	var a := G.build._look(p, 0, true, true) if not Notch.of(p.data) else []
	var hewn := ""
	if Notch.of(p.data):
		# Запись округляет место до миллиметра, поэтому сверяем размер и число точек каждого цвета, а не биты.
		var m: ArrayMesh = Notch.carve.callv(Build._wood(p))
		var tones := {}
		for q: Color in m.surface_get_arrays(0)[Mesh.ARRAY_COLOR]:
			tones[q.to_html()] = int(tones.get(q.to_html(), 0)) + 1
		var box := m.get_aabb()
		hewn = "%s %d цветов, срез %d" % [(box.size * p.size).snappedf(0.05), tones.size(), int(tones.get(Notch.WOOD.to_html(), 0)) / 10]
	return "%s %s %s %s %s %s %d" % [p.item, p.xf.origin.snappedf(0.01), p.size.snappedf(0.01), p.mesh, a.map(func(e: Array) -> String: return e[0]), hewn, int(p.data.get("sev", 0))]


func _record(kind: String) -> void:
	var B := G.build
	G.player.set_physics_process(false)
	var ids := _hut(c + Vector3(0, 0.02, 14.0))
	var s := Houses.stand(kind, Transform3D(Basis.IDENTITY, c + Vector3(0, 0.45, 0)), "", 0)
	await T.sec(1.0)
	var h: Dictionary = s.home
	var y := c.y + 0.45 + float(h.lift) + float(h.H)
	var big: Build.Piece = B.parts[(s.ids as Array).filter(func(id: int) -> bool: return Flooring.sheet(B.parts[id]) and absf((B.parts[id] as Build.Piece).xf.origin.y - y) < 0.1)[0]]
	B.chew(big, big.xf.origin + Vector3(0.4, -0.05, 0), 0.05)
	var log_: Build.Piece = B.parts[_front(ids, c + Vector3(0, 0.02, 14.0), 2)[0]]
	B.cut(log_, log_.xf.origin + Vector3(0.6, 0, -0.16))
	B.chew(B.parts[_front(ids, c + Vector3(0, 0.02, 14.0), 5)[0]], log_.xf.origin + Vector3(-0.6, 0.9, -0.16), 0.2)
	await T.sec(1.0)
	var mine := func() -> Array: return _near(c + Vector3(0, 3, 6), 18.0).filter(func(p: Build.Piece) -> bool: return p.data.has("slat") or Notch.of(p.data))
	var all := func() -> Array: return _near(c + Vector3(0, 3, 6), 18.0)
	var was: Array = mine.call().map(_mark)
	var many: int = all.call().size()
	was.sort()
	T.ok(was.size() > 15, "до записи: досок и рубленых брёвен %d" % was.size())
	# Настоящая запись: те же байты, что уходят на диск.
	var rows: Array = bytes_to_var(var_to_bytes(B.save()))
	_clear(all.call().map(func(p: Build.Piece) -> int: return p.id))
	var back := rows.filter(func(q: Array) -> bool: return G.arr_xf(q[1]).origin.distance_to(c + Vector3(0, 3, 6)) < 30.0)
	B.restore(back)
	await T.sec(1.0)
	var now: Array = mine.call().map(_mark)
	now.sort()
	T.ok(now == was, "после загрузки те же: %d из %d, разошлись %s" % [now.size(), was.size(), now.filter(func(q: String) -> bool: return not q in was).slice(0, 2)])
	T.ok(all.call().size() == many, "деталей столько же: %d из %d" % [all.call().size(), many])
	for p: Build.Piece in all.call():
		B._dirty[p.id] = true
	await T.sec(2.5)
	T.ok(all.call().size() == many, "после загрузки всё стоит: %d из %d" % [all.call().size(), many])
	_clear(all.call().map(func(p: Build.Piece) -> int: return p.id))
	# Старая запись: острия и зарубки без новых пометок, обрубок с sev, доски листа прежней нарезки.
	var old := [
		["log", Transform3D(Basis.IDENTITY, c + Vector3(0, 0.16, 0)), Vector3(3.0, 0.32, 0.32), {"tips": [0.0, 1.0], "sev": 2}],
		["log", Transform3D(Basis.IDENTITY, c + Vector3(0, 0.48, 0)), Vector3(2.0, 0.32, 0.32), {"cuts": [[0.2, 0.5, 1.0, 0.0, 0.0]]}],
		["beam", Transform3D(Basis.IDENTITY, c + Vector3(0, 0.1, 2)), Vector3(2.0, 0.2, 0.2), {"tips": [1.0, 0.0], "sev": 1, "nail": true}],
		["plank", Transform3D(Basis.IDENTITY, c + Vector3(0, 0.03, 4)), Vector3(3.0, 0.06, 0.25), {"nail": true}]]
	var map := B.restore(old.map(func(q: Array) -> Array: return [q[0], G.xf_arr(q[1]), G.arr(q[2]), q[3], 50.0, 1000 + old.find(q)]))
	await T.sec(1.5)
	T.ok(map.size() == 4 and map.values().all(func(id: int) -> bool: return B.parts.has(id)), "старая запись: все детали на месте")
	T.ok(map.values().slice(0, 3).all(func(id: int) -> bool: return Notch.carve.callv(Build._wood(B.parts[id])).get_surface_count() == 1), "старая запись: рубленое рисуется")
	_clear(map.values())
