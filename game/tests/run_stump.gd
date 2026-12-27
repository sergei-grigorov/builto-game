extends RefCounted
## Пень, ямка от него и лежачие брёвна. m - у пня один срез: кольца, скос зарубки и кора до кромки, ничего не нависает; p - корчёвка: пень,
## трава и земля сменяются в одном кадре, вокруг ямы нет валика от пня, на дне рыхлая земля, края покатые; l - бревно просыпается, когда
## убрали опору (пень, землю, без игрока - в записи), и не лежит сквозь фундамент; u - палка торчком падает; g - чужое трение не стирает, мелочь зря не будит, из породы поднимает; w - житель машет один раз, а
## не каждую минуту, и не сквозь стену. Букве s нужна картинка (xvfb).

var T: Node
var P: Player
var Y: RefCounted
var o: Vector3


func run(t: Node, seed_v: int) -> void:
	T = t
	Y = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	P = G.player
	G.opt.tips = false
	G.sky.set_weather("clear", 90.0)
	G.sky.time = 3.45
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "mplugw"
	o = await Y._flat(t)
	for c: String in only:
		await call("_" + c)


## Дерево нужного вида у этого места: свалить его так, как валит игрок, и вернуть пень.
func _tree(p: Vector3, turn := 0.0, chops := 1) -> Dictionary:
	var k: int = FloraDefs.TREE_KIND["oak"]
	var it := {"k": k, "id": "t%d" % (Time.get_ticks_usec() % 100000000), "p": Vector3(p.x, G.world.top(p.x, p.z), p.z), "s": 1.0, "a": turn, "t": 0.3}
	var cut := PackedFloat32Array()
	cut.resize(20)
	for i in 60:
		var a: float = [0.4, 2.6][i % chops]
		for j in 20:
			cut[j] = minf(1.35, cut[j] + 0.09 * maxf(0.0, cos(minf(absf(angle_difference(a, j * TAU / 20.0)), PI) * 0.95)) * G.rng.randf_range(0.8, 1.2))
		var left := 0.0
		for j in 20:
			left += pow(maxf(0.0, 1.0 - cut[j]), 2.0) / 20.0
		if left < 0.60:
			break
	G.flora._stump(it, cut, 0.92)
	G.flora.rebuild_at(it.p)
	return it


func _node(it: Dictionary) -> MeshInstance3D:
	for n: Node in G.flora._near.get(Flora.cell(it.p), {}).get("nodes", []):
		if n is MeshInstance3D and (n as Node3D).position.distance_to(it.p) < 0.01:
			return n
	return null


func _m() -> void:
	await T.put(o + Vector3(0, 0.4, 5))
	for n in 2:
		var it := _tree(o + Vector3(n * 3.0 - 1.5, 0, 0), n * 1.1, n + 1)
		await T.sec(0.5)
		var node := _node(it)
		T.ok(node != null, "пень стоит")
		if node == null:
			continue
		var a := node.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var hang := 0.0  # площадь граней, что смотрят вниз выше земли: козырёк
		var flat := 0.0
		var rings := 0.0
		var slope := 0.0
		var edges := {}
		for i in range(0, v.size(), 3):
			var f := (v[i + 2] - v[i]).cross(v[i + 1] - v[i]) * 0.5
			var up := f.normalized().y
			var s := f.length()
			if minf(v[i].y, minf(v[i + 1].y, v[i + 2].y)) > 0.05 and up < -0.3:
				hang += s
			if up > 0.95 and v[i].y > 0.3:
				flat += s
				rings += s if uv[i].x > 31.5 else 0.0
			elif up > 0.3 and v[i].y > 0.2:
				slope += s
			for k in 3:
				var p := Vector3i((v[i + k] * 4000.0).round())
				var q := Vector3i((v[i + (k + 1) % 3] * 4000.0).round())
				if p != q:
					edges[[p, q]] = int(edges.get([p, q], 0)) + 1
		var open := 0
		for e: Array in edges:
			if not edges.has([e[1], e[0]]) and mini(e[0].y, e[1].y) > 200:
				open += 1
		T.ok(hang < 0.002, "ничего не нависает: %.4f м2 смотрит вниз" % hang)
		T.ok(flat > 0.02 and rings > flat * 0.98, "срез %.3f м2, с кольцами %.3f" % [flat, rings])
		T.ok(slope > 0.03, "зарубка скосом: %.3f м2" % slope)
		T.ok(open == 0, "щелей нет: открытых рёбер %d" % open)
		T.ok(v.size() / 3 < 640, "граней %d" % (v.size() / 3))
	_wipe()


func _wipe() -> void:
	for id: String in G.flora.stumps.keys():
		var p: Vector3 = G.flora.stumps[id].it.p
		(G.flora._stump_cells[Flora.cell(p)] as Array).erase(id)
		G.flora.stumps.erase(id)
		G.flora.rebuild_at(p)
	for c: Node in G.loose.get_children():
		c.queue_free()


## Сколько травинок-кустов и мелочи стоит ближе r.
func _grass(p: Vector3, r: float) -> int:
	var n := 0
	for k: Vector2i in G.flora._grass:
		var b: PackedFloat32Array = (G.flora._grass[k] as MultiMeshInstance3D).multimesh.buffer
		for i in range(0, b.size(), 16):
			n += int(Vector2(b[i + 3] - p.x, b[i + 11] - p.z).length() < r)
	return n


func _p() -> void:
	# Место, где трава растёт у самого пня: иначе и уходить нечему.
	var at := o
	var most := -1
	for i in 40:
		var q := o + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * sqrt(i) * 1.1
		var n := _grass(q, 0.6)
		if n > most:
			most = n
			at = q
	await T.put(at + Vector3(0, 0.4, 2.6))
	var it := _tree(at)
	await T.sec(4.0)
	var was := G.world.top(at.x, at.z)
	var foot := func() -> int: return G.terrain.bumps.foot.list.filter(func(q: Array) -> bool: return q[1][8] > 0.0 and absf(q[1][0] - it.p.x) < 0.02 and absf(q[1][1] - it.p.z) < 0.02).size()
	T.ok(foot.call() == 1 and _node(it) != null, "пень вдавлен в землю, травы рядом %d" % most)
	G.flora.grub(it.id)
	var bare := 0  # кадров: пня уже нет, а земля прежняя
	var late := 0  # кадров: земля новая, а трава или валик старые
	var turned := -1
	for i in 240:
		await T.get_tree().process_frame
		await T.get_tree().process_frame
		var here: bool = _node(it) != null
		var dug: bool = not G.terrain.digging(Flora.cell(at))
		bare += int(not here and not dug)
		if dug and turned < 0:
			turned = i
		if dug:
			late += int(here or _grass(at, 0.45) > 0)
		if turned >= 0 and i > turned + 30:
			break
	print("    сменилось на паре кадров ", turned)
	T.ok(turned >= 0 and bare == 0, "дыры на миг не видно: кадров без пня и без ямы %d" % bare)
	T.ok(late <= 1, "трава и пень ушли вместе с дёрном: лишних кадров %d" % late)
	T.ok(foot.call() == 0, "валика от пня не осталось")
	var stale := 0
	for k: Vector3i in G.terrain._chunks:
		var c: Dictionary = G.terrain._chunks[k]
		for q: Dictionary in [c] + (c.parts as Dictionary).values():
			if q.mi != null:
				for n: Node in (q.mi as Node).get_children():
					if n.has_meta("cell") and ((q.mi as Node3D).position + Vector3(n.get_meta("cell")) * Bumps.CELL + Vector3.ONE * 2.0).distance_to(at) < 5.0:
						var near := Footing.near(G.terrain.bumps.foot.list, (q.mi as Node3D).position + Vector3(n.get_meta("cell")) * Bumps.CELL, Bumps.CELL)
						stale += int(n.get_meta("walls") != hash(near))
	T.ok(stale == 0, "у ног нет клеток, слепленных вокруг прежнего пня: %d" % stale)
	var deep := was - G.world.top(at.x, at.z)
	T.ok(deep > 0.15 and G.world.material(Vector3(at.x, G.world.top(at.x, at.z) - 0.1, at.z)) == 2, "яма глубиной %.2f, дно земляное" % deep)
	# Столбцы земли стоят через полметра, и ядро отдаёт высоту ближайшего: крутизна - между соседними, а не на стыке двух.
	var steep := 0.0
	var c0 := Vector2(roundf(at.x * 2.0), roundf(at.z * 2.0)) * 0.5
	for i in range(-4, 5):
		for j in range(-4, 5):
			var h := G.world.top(c0.x + i * 0.5, c0.y + j * 0.5)
			steep = maxf(steep, maxf(absf(G.world.top(c0.x + i * 0.5 + 0.5, c0.y + j * 0.5) - h), absf(G.world.top(c0.x + i * 0.5, c0.y + j * 0.5 + 0.5) - h)) * 2.0)
	var lip := 0
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var a: Array = G.world.rims(Flora.cell(at).x + dx, Flora.cell(at).y + dz)
			for v: Vector3 in (a[Mesh.ARRAY_VERTEX] if a.size() > Mesh.ARRAY_VERTEX and a[Mesh.ARRAY_VERTEX] != null else PackedVector3Array()):
				lip += int(Vector2(v.x + (Flora.cell(at).x + dx) * Terrain.CHUNK - at.x, v.z + (Flora.cell(at).y + dz) * Terrain.CHUNK - at.z).length() < 3.0)
	T.ok(lip == 0, "дёрн не свисает над ямкой козырьком: вершин %d" % lip)
	T.ok(steep < 0.9, "края покатые: круче всего %.2f" % steep)
	_wipe()


## Насколько бревно не достаёт до опоры: меряем низ каждой половины до земли, постройки или вещи под ним. Лежачее касается обеими.
func _gap(b: LooseItem) -> float:
	var r := b.size().y * 0.47
	var side := b.global_basis.x.cross(Vector3.UP).normalized()
	var best := [INF, INF]
	for i in range(-25, 26):
		var x := i / 50.0 * 0.98
		for z: float in [-0.6, -0.3, 0.0, 0.3, 0.6]:
			var p := b.global_transform * Vector3(b.size().x * x, 0, 0) + side * r * z
			var h := G.ray(p, p - Vector3(0, 4, 0), G.SOLID | G.LAYER_LOOSE, [b.get_rid()])
			var g: float = p.y - (h.position as Vector3).y - r * sqrt(1.0 - z * z) if not h.is_empty() else 4.0
			for k in 2:
				if x * (k * 2 - 1) > -0.08:
					best[k] = minf(best[k], g)
	return maxf(best[0], best[1])


## Насколько глубоко бревно вошло в постройку, м. Меряем сами, а не спрашиваем у игры.
func _in(b: LooseItem) -> float:
	var box := BoxShape3D.new()
	box.size = Vector3(b.size().x * 0.98, b.size().y * 0.72, b.size().z * 0.72)
	var u := PhysicsShapeQueryParameters3D.new()
	u.shape = box
	u.transform = b.global_transform.orthonormalized()
	u.collision_mask = G.LAYER_BUILD
	var pts := b.get_world_3d().direct_space_state.collide_shape(u, 16)
	var most := 0.0
	for i in range(0, pts.size(), 2):
		most = maxf(most, pts[i].distance_to(pts[i + 1]) + 0.03)
	return most


## Насколько вещь стоит торчком: 1 - прямо вверх.
func _upright(b: LooseItem) -> float:
	var i := b.size().max_axis_index()
	return absf(b.global_basis[i].normalized().y)


## Выше всего один конец.
func _ends(b: LooseItem) -> Array:
	return [-0.45, 0.45].map(func(x: float) -> float:
		var p := b.global_transform * Vector3(b.size().x * x, 0, 0)
		return snappedf(p.y - G.world.surface(p.x, p.z, p.y + 0.5) - b.size().y * 0.5, 0.01))


func _log(p: Vector3, l := 4.0, yaw := 0.0) -> LooseItem:
	return G.loose.spawn({"id": "log", "n": 1, "l": l}, Transform3D(Basis(Vector3.UP, yaw), p), Vector3.ZERO)


func _l() -> void:
	await T.put(o + Vector3(0, 0.4, 5))
	# Одним концом на пне.
	var it := _tree(o)
	await T.sec(1.0)
	var b := _log(o + Vector3(1.7, 1.15, 0))
	await T.till(func() -> bool: return b.freeze, 20.0)
	print("    на пне: концы над землёй ", _ends(b), ", застыло ", b.freeze)
	T.ok(b.freeze and float(_ends(b)[0]) > 0.5, "бревно лежит концом на пне")
	G.flora.grub(it.id)
	await T.sec(1.0)
	await T.till(func() -> bool: return b.freeze, 20.0)
	T.ok(_gap(b) < 0.05, "пень выкорчевали - бревно легло на край ямы: до опоры %.3f, концы над землёй %s" % [_gap(b), _ends(b)])
	b.queue_free()
	# Лежало на земле, а землю выкопали.
	var g := o + Vector3(4, 0, 0)
	b = _log(g + Vector3(0, 0.25, 0), 2.0)
	await T.till(func() -> bool: return b.freeze, 20.0)
	var y := b.global_position.y
	for x: float in [-1.0, -0.4, 0.2, 0.8]:
		G.terrain.dig(Vector3(g.x + x, y - 0.4, g.z), 0.75, 0.9)
	await T.sec(1.5)
	await T.till(func() -> bool: return b.freeze, 20.0)
	T.ok(b.global_position.y < y - 0.2 and _gap(b) < 0.05, "землю выкопали - бревно опустилось на %.2f" % (y - b.global_position.y))
	b.queue_free()
	# В записи: лежало на том, чего больше нет.
	var s := o + Vector3(-5, 0, 0)
	s.y = G.world.top(s.x, s.z)
	G.loose.restore([[{"id": "log", "n": 1, "l": 3.0}, G.xf_arr(Transform3D(Basis.IDENTITY, s + Vector3(0, 1.4, 0))), true, false]])
	await T.sec(1.2)
	var got: LooseItem = null
	for c: Node in G.loose.get_children():
		if c is LooseItem and not c.is_queued_for_deletion() and (c as LooseItem).st.id == "log" and G.flat((c as Node3D).global_position - s).length() < 1.0:
			got = c
	T.ok(got != null, "бревно из записи вернулось")
	if got:
		await T.till(func() -> bool: return got.freeze and _gap(got) < 0.05, 25.0)
		T.ok(_gap(got) < 0.05, "из записи не висит: %.2f над опорой" % _gap(got))
		# Лежит надёжно - обход его больше не трогает.
		var at := got.global_position
		var woke := 0
		for i in 120:
			await T.get_tree().physics_frame
			woke += int(not got.freeze)
		T.ok(woke == 0 and got.global_position.distance_to(at) < 0.01, "улеглось и больше не просыпается: %d" % woke)
	# Фундамент на пути дерева: бревно ложится рядом или сверху, но не внутрь.
	var f := o + Vector3(0, 0, -7)
	f.y = G.world.top(f.x, f.z)
	G.build.add("block", Transform3D(Basis.IDENTITY, f + Vector3(0, 0.1, 0)), Vector3(4, 1.0, 4), {"nail": true}, true)
	await T.sec(1.0)
	for turn: float in [0.0, 0.5, -0.7]:
		var from := f + Vector3(sin(turn), 0, cos(turn)) * 4.4
		var tree := {"k": FloraDefs.TREE_KIND["oak"], "id": "f%d" % (Time.get_ticks_usec() % 100000000), "p": Vector3(from.x, G.world.top(from.x, from.z), from.z), "s": 1.0, "a": 0.0, "t": 0.3}
		var had := {}  # не по счёту детей: прежнее бревно уходит в конце кадра, и новое встаёт на его место в списке
		for c: Node in G.loose.get_children():
			had[c.get_instance_id()] = true
		G.flora.fell(tree, f - from, false)
		await T.till(func() -> bool: return not G.flora.falling(), 14.0)
		var last: LooseItem = null
		for q: Node in G.loose.get_children():
			var c := q as LooseItem
			if c and not had.has(c.get_instance_id()) and c.st.has("l"):
				last = c
		T.ok(last != null, "дерево дало бревно: поворот %.1f, ещё падает %s, вещей %d, убрано вдаль %d" % [turn, G.flora.falling(), G.loose.get_child_count(), G.loose._far.size()])
		if last:
			await T.till(func() -> bool: return last.freeze, 20.0)
			T.ok(_in(last) < 0.12, "сквозь фундамент не лежит: вошло на %.2f" % _in(last))
			await T.till(func() -> bool: return last.freeze and _gap(last) < 0.05, 15.0)
			T.ok(_gap(last) < 0.05, "и не висит: до опоры %.3f, концы %s" % [_gap(last), _ends(last)])
			last.queue_free()
	# Старое, застрявшее в фундаменте, выкладывается наружу.
	b = _log(f + Vector3(2.0, 0.3, 0), 3.0)
	b.freeze = true
	var hop := 0.0  # самый большой скачок за шаг физики: выходит плавно, а не перескакивает
	var at := b.global_position
	for i in 1800:
		await T.get_tree().physics_frame
		hop = maxf(hop, b.global_position.distance_to(at))
		at = b.global_position
		if i > 60 and _in(b) < 0.12 and b.freeze and b._way.is_empty():
			break
	T.ok(hop < 0.25, "вышло плавно: за шаг не дальше %.2f" % hop)
	T.ok(_in(b) < 0.12, "застрявшее в стене выложено наружу: вошло на %.2f" % _in(b))
	_wipe()


func _u() -> void:
	await T.put(o + Vector3(0, 0.4, 5))
	var bad := []
	for i in 6:
		var p := o + Vector3(i * 1.2 - 3.0, 0, 1.0)
		p.y = G.world.top(p.x, p.z)
		var under := G.loose.spawn({"id": "resin", "n": 1}, Transform3D(Basis.IDENTITY, p + Vector3(0, 0.08, 0)), Vector3.ZERO)
		var b := G.loose.spawn({"id": "stick" if i % 2 == 0 else "firewood", "n": 1}, Transform3D(Basis(Vector3.BACK, PI * 0.5), p + Vector3(0, 0.95 if i % 2 == 0 else 0.5, 0)), Vector3.ZERO)
		if i > 3:
			b.freeze = true  # из записи: так и лежало
		await T.sec(0.1)
		bad.append([b, under])
	await T.sec(12.0)
	var up := bad.filter(func(q: Array) -> bool: return is_instance_valid(q[0]) and (q[0] as LooseItem)._size.x > 0.5 and _upright(q[0]) > 0.8)
	T.ok(up.is_empty(), "палки торчком не стоят: %d" % up.size())
	_wipe()


func _w() -> void:
	var v: Dictionary = G.folk.around(P.global_position, 2)[0]
	G.sky.time = floorf(G.sky.time) + 0.45
	await T.put(T.ground(v.p.x - 6, v.p.z + 5) + Vector3(0, 0.6, 0))
	await T.sec(5.0)
	var q: Person = null
	for c in G.folk.people:
		if is_instance_valid(c) and c.brain == null and not c.kid and not c.guest and c.role in ["farmer", "builder", "hunter"]:
			q = c
			break
	T.ok(q != null, "житель есть")
	if q == null:
		return
	v.rep = 20
	var waved := 0
	var was := 0.0
	var i := 0
	q._meet = 0.0
	Engine.time_scale = 4.0
	while i < 150:
		i += 1
		q._drop_steps()
		q.state = "idle"
		q._t = 5.0
		if q.global_position.distance_to(P.global_position) > 4.0:
			await T.put(q.global_position + Vector3(2.0, 0.3, 0))
		await T.sec(1.0)
		waved += int(q._wave > was + 0.2)
		was = q._wave
	Engine.time_scale = 1.0
	T.ok(waved == 1, "за две с половиной минуты рядом поздоровался %d раз" % waved)


func _g() -> void:
	await T.put(o + Vector3(0, 0.4, 5))
	# Верёвка снимает с груза трение и будит его каждый шаг: пробуждение её материал не стирает.
	var b := _log(o + Vector3(0, 0.3, 0), 2.0)
	var slick := PhysicsMaterial.new()
	b.physics_material_override = slick
	b.wake()
	T.ok(b.physics_material_override == slick, "проснулось, а скольжение от верёвки на месте")
	b.queue_free()
	# Мелочь, что лежит с щелью в пару пальцев, не будят: иначе её кучку рисуют поштучно.
	var small: Array[LooseItem] = []
	for i in 6:
		var p := o + Vector3(0.35 * (i % 3) - 2.0, 0, 0.35 * (i / 3))
		p.y = G.world.surface(p.x, p.z, o.y + 2.0) + 0.1
		small.append(G.loose.spawn({"id": "flint", "n": 1}, Transform3D(Basis.IDENTITY, p), Vector3.ZERO))
		small[-1].freeze = true
	# А провалившееся в породу выходит наверх, даже там, где у земли нет сетки.
	var d := o + Vector3(2.0, 0, 0)
	var low := G.loose.spawn({"id": "stick", "n": 1}, Transform3D(Basis.IDENTITY, d - Vector3(0, 22, 0)), Vector3.ZERO)
	low.freeze = true
	var solid := G.world.density(low.global_position) > 1.0
	var woke := 0
	for i in 900:
		await T.get_tree().physics_frame
		woke += int(small.any(func(q: LooseItem) -> bool: return not q.freeze))
	T.ok(woke == 0, "мелочь не просыпается: шагов %d" % woke)
	var over := G.world.top(low.global_position.x, low.global_position.z)  # могло и откатиться
	T.ok(not solid or low.global_position.y > over - 0.3, "провалившееся вышло наверх: %.1f ниже земли, порода %s" % [over - low.global_position.y, solid])
	_wipe()


## Снимки: пень с двух сторон, корчёвка по кадрам, готовая яма.
func _s() -> void:
	G.hud.visible = false
	var it := _tree(o, 0.6)
	await T.put(o + Vector3(0.6, 0.4, 2.4))
	await T.sec(3.0)
	var i := 0
	for e: Vector3 in [Vector3(1.6, 1.3, 1.3), Vector3(-1.5, 0.7, 1.4), Vector3(0.3, 2.0, 1.0)]:
		await Y._look(T, o + Vector3(0, 0.5, 0), e, "st_stump%d" % i)
		i += 1
	var b := _log(o + Vector3(2.0, 1.15, 0.3))
	await T.till(func() -> bool: return b.freeze, 20.0)
	await Y._look(T, o + Vector3(0.6, 0.4, 0), Vector3(0.4, 1.9, 2.6), "st_log0")
	G.flora.grub(it.id)
	for k in 6:
		await Y._look(T, o + Vector3(0.6, 0.2, 0), Vector3(0.4, 1.9, 2.6), "st_grub%d" % k)
	await T.sec(4.0)
	await Y._look(T, o + Vector3(0.6, 0.2, 0), Vector3(0.4, 1.9, 2.6), "st_log1")
	print("    бревно у ямы: до опоры %.3f, концы над землёй %s" % [_gap(b), _ends(b)])
	b.queue_free()
	await Y._look(T, o, Vector3(0.9, 1.3, 1.2), "st_pit")
	await Y._look(T, o, Vector3(-1.6, 1.0, 1.4), "st_pit1")
	_wipe()
