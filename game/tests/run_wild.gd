extends RefCounted
## Во что обходится живое и растущее: лес, луг, река, деревня, берег. Буквы: f m r v b - места, t - проверки, d - сверка кадров, w - проход, c - процессор: сколько миллисекунд за шаг
## едят звери, птицы, рыбы, вещи на земле и растения. С картинкой - ещё и вызовы с треугольниками по видам (таблица из run_drawcount.gd).
## Звери расставлены одинаково, поэтому две версии игры сравнивать можно.

const HERD: Array = [["deer", 9.0], ["doe", 13.0], ["rabbit", 7.0], ["boar", 18.0], ["fox", 22.0], ["deer", 27.0], ["cow", 31.0], ["sheep", 36.0], ["horse", 41.0], ["doe", 47.0], ["goat", 52.0], ["sheep", 58.0], ["cow", 64.0], ["deer", 70.0], ["horse", 76.0], ["doe", 82.0]]

var T: Node
var _walked := 0  # в скольких местах нашлось, где пройти корове и на глазах, и за спиной


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	var w: Dictionary = {}
	for q in G.folk.around(G.player.global_position, 6):
		if w.is_empty() and not q.get("wild", false):
			w = q
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "fmrvbc"
	await go(t, w.fire, only)
	if only.contains("t"):
		t.ok(_walked >= 2, "ход коров сравнили в %d местах" % _walked)
	t.ok(true, "замер")


func go(t: Node, village: Vector3, only: String) -> void:
	T = t
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.3
	G.sky.time = 3.42
	for q: Array in [["f", "лес"], ["m", "луг"], ["r", "река"], ["v", "деревня"], ["b", "берег"]]:
		if not only.contains(q[0]):
			continue
		var p := place(q[0], village)
		if p == Vector3.INF:
			print("== %s: места не нашлось" % q[1])
			continue
		var P := G.player
		P.set_physics_process(false)
		P.global_position = p + Vector3(0, 0.3, 0)
		P.velocity = Vector3.ZERO
		P.reset_physics_interpolation()
		P.yaw = _yaw
		P.pitch = -0.04
		P.health = 100.0
		await t.sec(14.0)
		for i in 600:
			if G.terrain._want.is_empty() and G.terrain._running == 0 and G.flora._queue.is_empty():
				break
			await t.get_tree().process_frame
		P.global_position.y = G.world.surface(p.x, p.z, p.y + 3.0) + 0.1
		_herd(P.global_position)
		await t.sec(2.0)
		G.sky.time = 3.42
		if DisplayServer.get_name() != "headless":
			if only.contains("d"):
				await twins(q[1])
			elif only.contains("w"):
				await walk(q[1])
			else:
				await shots(q[1])
		if only.contains("t"):
			await checks()
		if only.contains("s"):
			plants(q[1])
		if only.contains("c"):
			await cpu(q[1])


func shots(what: String) -> void:
	var C: RefCounted = load("res://tests/run_drawcount.gd").new()
	C.T = T
	C._letters = "vf"
	await C._still(what, true)


var _yaw := 0.0


## Место этого рода поближе к деревне, но не в ней самой; _yaw - куда смотреть.
func place(k: String, v: Vector3) -> Vector3:
	var W := G.world
	if k == "v":
		_yaw = 0.0
		var o := v + Vector3(0, 0, 34)
		o.y = W.top(o.x, o.z)
		return o
	var best := Vector3.INF
	var most := 0.0
	for r in range(160, 4200, 40):
		for i in 24:
			var a := i * TAU / 24.0
			var p := v + Vector3(cos(a), 0, sin(a)) * r
			var h := W.top(p.x, p.z)
			var b := W.biome(p.x, p.z)
			if h < 0.8 or W.water_level(p.x, p.z) > h or G.folk.inside(p, 90.0):
				continue
			p.y = h
			match k:
				"f", "m":
					if b != (3 if k == "f" else 2):
						continue
					var n := 0
					for x in range(-1, 2):
						for z in range(-1, 2):
							n += W.scatter(Flora.cell(p).x + x, Flora.cell(p).y + z, Flora.CELL).size() / 8
					if k == "m":
						n = 1000 - n
					if n > most:
						most = n
						best = p
						_yaw = a
				"r", "b":
					for j in 12:
						var u := Vector3(cos(j * TAU / 12.0), 0, sin(j * TAU / 12.0))
						var q := p + u * 11.0
						var l := W.water_level(q.x, q.z)
						if l > -900.0 and l - W.top(q.x, q.z) > 1.2 and G.water.is_sea(q) == (k == "b") and p.y - l < 3.5:
							_yaw = atan2(-u.x, -u.z)
							return p
		if best != Vector3.INF and r > 500 or r > 1500 and k != "b":
			break
	return best


func _herd(c: Vector3) -> void:
	for q: Creature in G.fauna.list.duplicate():
		q.queue_free()
	G.fauna.list.clear()
	G.fauna.set_process(false)  # чтобы новых не прибавилось
	seed(5)
	for i in HERD.size():
		var a := _yaw + PI * 0.5 + (float(i * 7 % 16) / 15.0 - 0.5) * 1.3  # веером перед глазами
		var p := c + Vector3(cos(a), 0, -sin(a)) * float(HERD[i][1])
		p.y = G.world.top(p.x, p.z)
		if G.world.water_level(p.x, p.z) > p.y:
			p.y = G.world.water_level(p.x, p.z)
		var q := G.fauna.add(HERD[i][0], p + Vector3(0, 0.1, 0))
		q._yaw = a + i
		q.rotation.y = q._yaw


## Что сколько ест за шаг: зовём сами и меряем только их.
func cpu(what: String) -> void:
	G.fauna.set_process(true)
	await T.sec(6.0)
	G.fauna.set_process(false)
	var all: Array = [["звери", G.fauna.list, "_physics_process"], ["рыбы", G.fauna.fishes, "_process"], ["птицы", G.fauna.birds, "_process"], ["фауна", [G.fauna], "_process"], ["вещи", [G.loose], "_process"], ["вещь", G.loose.get_children(), "_physics_process"], ["растения", [G.flora], "_process"], ["силки", [G.snares], "_process"], ["огни", G.fires.list, "_process"]]
	var out: Array[String] = []
	for q: Array in all:
		var list: Array = (q[1] as Array).filter(func(n: Variant) -> bool: return is_instance_valid(n) and (n as Node).has_method(q[2]))
		for n: Node in list:
			n.call("set" + q[2], false)
		var u := 0
		for i in 180:
			await T.get_tree().physics_frame
			var s := Time.get_ticks_usec()
			for n: Variant in list:
				if is_instance_valid(n):
					n.call(q[2], 1.0 / 60.0)
			u += Time.get_ticks_usec() - s
		for n: Variant in list:
			if is_instance_valid(n):
				n.call("set" + q[2], true)
		out.append("%s %d шт %.3f мс" % [q[0], list.size(), u / 180000.0])
	print("-- %s, процессор за шаг: %s" % [what, "; ".join(out)])


## Растения по ступеням: сколько вызовов и сколько треугольников у самых подробных сеток.
func plants(what: String) -> void:
	var by := {}
	for e: Array in G.flora.sets():
		var n: MultiMeshInstance3D = e[2]
		var k := "%d %s" % [e[0], e[1]]
		var q: Array = by.get_or_add(k, [0, 0, 0])
		q[0] += 1
		q[1] += n.multimesh.instance_count
		q[2] += n.multimesh.instance_count * Coarse.tris(n.multimesh.mesh)
	var keys := by.keys()
	keys.sort()
	var sum := {}
	for k: String in keys:
		var s: Array = sum.get_or_add(k[0], [0, 0, 0])
		for i in 3:
			s[i] += by[k][i]
		print("   %s: сеток %d, штук %d, тыс треугольников %.1f" % [k, by[k][0], by[k][1], by[k][2] / 1000.0])
	print("-- %s, растения: %s; ступень: [сеток, штук, треугольников]" % [what, sum])


## Общие сетки и отсев ведут себя как надо: t - проверки.
func checks() -> void:
	var L: Loose = G.loose
	var P := G.player
	var c := P.global_position
	var fw := Vector3(-sin(P.yaw), 0, -cos(P.yaw))
	L._far.clear()
	for q in L.get_children():
		q.queue_free()
	await T.sec(0.7)
	var laid: Array[LooseItem] = []
	for i in 9:
		var p := c + fw * 4.0 + Vector3(0.35 * (i % 3), 0, 0.35 * (i / 3))
		p.y = G.world.surface(p.x, p.z, c.y + 2.0) + 0.1
		laid.append(L.spawn({"id": "stone" if i < 5 else "flint" if i < 8 else "meat", "n": 1}, Transform3D(Basis.IDENTITY, p), Vector3.ZERO))
		laid[-1].freeze = true
	await T.sec(1.3)
	var own := func(b: LooseItem) -> bool: return b._mi.visible
	print("   кучка: вместе %s" % L.litter.count())
	T.ok(L.litter.count().x >= 6 and own.call(laid[8]), "лежачие камни рисуются вместе, одинокое мясо само: %s" % L.litter.count())
	T.ok(laid.all(func(b: LooseItem) -> bool: return own.call(b) == b.packed.is_empty()), "каждая вещь нарисована ровно один раз")
	laid[0].wake()
	T.ok(own.call(laid[0]) and own.call(laid[1]), "тронутая вещь тут же рисует себя сама")
	laid[0].freeze = true
	await T.sec(1.2)
	var n: int = L.litter.count().x
	# Кучки делятся по клеткам: через лежащих в ряд может пройти граница, и сосед забранной вещи окажется в другой, нетронутой кучке.
	var heap: Array = laid[1].packed
	var with := laid.filter(func(b: LooseItem) -> bool: return b != laid[1] and not heap.is_empty() and b.packed == heap)
	laid[1].queue_free()
	await T.get_tree().process_frame
	await T.get_tree().process_frame
	var left := laid.filter(func(b: Variant) -> bool: return is_instance_valid(b) and not (b as LooseItem).is_queued_for_deletion())
	# За эти кадры соседей могли собрать в новую кучку: тогда рисует она, и сама вещь спрятана по праву.
	T.ok(not with.is_empty() and left.all(func(b: LooseItem) -> bool: return own.call(b) == b.packed.is_empty() and (b.packed.is_empty() or b.get_instance_id() in L.litter._sets.get(b.packed, {}).get("ids", []))), "одну забрали - остальные на виду: в кучке было ещё %d" % with.size())
	await T.sec(1.2)
	T.ok(n >= 6 and L.litter.count().x == n - 1, "и снова вместе: %d было, %d стало" % [n, L.litter.count().x])
	laid[5].global_position += Vector3(0, 0.5, 0)
	await T.get_tree().process_frame
	T.ok(own.call(laid[5]), "передвинутую рисует она сама, на новом месте")
	# Побывавшее в кучке тело обязано слушаться узла: иначе ушедшее сквозь корку земли обратно не поднять.
	var fell: LooseItem = laid[5]
	var home_ := fell.global_position
	fell.wake()
	fell.global_position = home_ + Vector3(0, -3.0, 0)
	fell.force_update_transform()  # узел шлёт сдвиг физике в конце кадра, а спрашивают сразу
	var off: float = (PhysicsServer3D.body_get_state(fell.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM) as Transform3D).origin.distance_to(fell.global_position)
	T.ok(off < 0.01, "тело идёт за узлом и после кучки: разошлись на %.2f м" % off)
	await T.sec(1.5)
	T.ok(fell.global_position.y > G.world.top(home_.x, home_.z) - 0.3, "ушедшее под землю вернулось наверх: %.1f м от верха" % (fell.global_position.y - G.world.top(home_.x, home_.z)))
	var kept := L.save().map(func(q: Array) -> Dictionary: return q[0])  # рядом могут лежать и деревенские вещи, считаем свои
	var mine := laid.filter(func(b: Variant) -> bool: return is_instance_valid(b))
	T.ok(mine.size() == 8 and mine.all(func(b: LooseItem) -> bool: return b.st in kept), "в записи все вещи: %d" % mine.size())
	var sum := 0
	for k: Vector2i in G.flora._far:
		sum += (G.flora._far[k] as PackedFloat32Array).size() / 16
	await T.till(func() -> bool: return not G.flora.field._late, 5.0)
	T.ok(sum > 0 and G.flora.field.node.multimesh.instance_count == sum, "дальний лес весь в одной сетке: %d картинок" % sum)
	# Звери: за стеной не рисуется, за оградой и на открытом месте - да.
	for q: Creature in G.fauna.list.duplicate():
		q.queue_free()
	G.fauna.list.clear()
	G.fauna.set_process(false)
	P.pitch = 0.0
	var eye := P.camera.global_position
	var at := c + fw * 24.0
	var cow := G.fauna.add("cow", Vector3(at.x, G.world.top(at.x, at.z), at.z))
	cow.set_physics_process(false)
	cow._shut_t = 0.0
	var view := func() -> bool:
		cow._shut_t = 0.0
		cow._look_out(0.1, cow.global_position.distance_to(P.global_position))
		return not cow._shut
	# Холм тоже закрывает, поэтому сперва ищем сторону, где корову видно.
	var open := false
	for i in 12:
		fw = Vector3(cos(i * TAU / 12.0), 0, sin(i * TAU / 12.0))
		at = c + fw * 24.0
		cow.global_position = Vector3(at.x, G.world.top(at.x, at.z), at.z)
		open = G.world.water_level(at.x, at.z) < cow.global_position.y and view.call()
		if open:
			break
	var side := fw.cross(Vector3.UP)
	var wall: Array[int] = []
	var b := Basis(side, Vector3.UP, side.cross(Vector3.UP))
	for i in 16:
		wall.append(G.build.add("log", Transform3D(b, eye + fw * 3.0 + Vector3(0, -2.0 + 0.27 * i, 0)), Vector3(9.0, 0.3, 0.3), {"firm": true}, true))
	await T.sec(1.5)
	T.ok(open and not view.call(), "за бревенчатой стеной корова не рисуется, без неё видна")
	for id in wall:
		G.build.remove(id)
	await T.sec(1.0)
	T.ok(view.call(), "стены нет - корова на виду")
	# За спиной думает реже, но доходит туда же и за то же время.
	cow.queue_free()
	var trip: Array[float] = []
	for turn in 2:
		# Дорога должна быть чистой: дом корова обходит, и по прямой выходит вдвое меньше. Это не про глаза и спину.
		# Дальше FAR_OFF она идёт без столкновений, поэтому деревья не в счёт, а расстояние можно брать разное.
		var w := Vector3.INF
		var go := side
		for i in 90:
			var a := ((i / 2) % 9 - 4) * 0.2
			var o := fw.rotated(Vector3.UP, a) * (28.0 + (i / 18) * 4.0) * (1.0 if turn == 0 else -1.0)
			go = o.cross(Vector3.UP).normalized() * (1.0 if i % 2 == 0 else -1.0)
			w = c + o
			w.y = G.world.top(w.x, w.z)
			if _clear(w, go):
				break
			w = Vector3.INF
		if w == Vector3.INF:
			print("   корова %s: ровной пустой дороги нет, сравнить не с чем" % ["за спиной" if turn else "на глазах"])
			break
		var q := G.fauna.add("cow", w)
		q.state = "walk"
		q._goal = w + go * 30.0
		q._t = 1e6
		q._call = 1e6
		await T.sec(0.3)
		var from := q.global_position
		await T.sec(8.0)
		trip.append(G.flat(q.global_position - from).length())
		print("   корова %s: %.1f м, занята «%s», рядом дом %s, до игрока %.0f м" % ["за спиной" if turn else "на глазах", trip[-1], q.state, Fauna.built(q.global_position, 3.0), q.global_position.distance_to(P.global_position)])
		q.queue_free()
	_walked += int(trip.size() == 2)
	T.ok(trip.size() < 2 or absf(trip[0] - trip[1]) < 1.6 and trip[0] > 3.0, "на глазах и за спиной проходит столько же: %s м" % [trip.map(func(l: float) -> float: return snappedf(l, 0.1))])
	G.fauna.set_process(true)


## Ровно ли и пусто ли на десять шагов в эту сторону.
func _clear(from: Vector3, go: Vector3) -> bool:
	var was := from.y
	for i in 21:
		var p := from + go * 0.5 * i
		var y := G.world.top(p.x, p.z)
		if absf(y - was) > 0.6 or Fauna.built(p, 1.5) or G.world.water_level(p.x, p.z) > y + 0.1:
			return false
		was = y
	return true


## Тот же застывший кадр двумя способами: общими сетками и по-прежнему, каждый сам. На глаз разницы быть не должно.
func twins(what: String) -> void:
	var C: RefCounted = load("res://tests/run_drawcount.gd").new()
	C.T = T
	var P := G.player
	var fw := Vector3(-sin(P.yaw), 0, -cos(P.yaw))
	var c := P.global_position
	for i in 12:
		var p := c + fw * (3.0 + 0.5 * (i / 3)) + fw.cross(Vector3.UP) * (0.5 * (i % 3) - 0.5)
		p.y = G.world.surface(p.x, p.z, c.y + 2.0) + 0.08
		G.loose.spawn({"id": ["stone", "stick", "flint", "log"][i / 3], "n": 1}, Transform3D(Basis(Vector3.UP, i * 0.7), p), Vector3.ZERO)
	await T.sec(6.0)
	for q in G.loose.get_children():
		(q as LooseItem).freeze = true
	while G.fauna.birds.size() > 0:
		G.fauna.birds.pop_back().queue_free()
	for i in 6:
		var b := Bird.new()
		b.setup(["crow", "gull", "parrot", "eagle"][i % 4], c + fw * (12.0 + 7.0 * i))
		G.fauna.add_child(b)
		G.fauna.birds.append(b)
	await T.sec(2.0)
	T.process_mode = Node.PROCESS_MODE_ALWAYS
	G.game.process_mode = Node.PROCESS_MODE_PAUSABLE
	T.get_tree().paused = true
	Engine.time_scale = 0.0
	for i in 3:
		await RenderingServer.frame_post_draw
	G.fauna.flock.draw(G.fauna.birds, G.fauna.fishes)
	var a: Array = await C._pic()
	var na: Array = await C._now()
	var old: Array[Node3D] = []
	for k: String in ["trees", "groves"]:
		var f: Scape.Field = G.flora.field if k == "trees" else T.get_tree().root.find_children("*", "Horizon", true, false)[0]._field
		var tiles: Dictionary = G.flora._far if k == "trees" else T.get_tree().root.find_children("*", "Horizon", true, false)[0]._woods
		f.node.visible = false
		for t: Vector2i in tiles:
			if not (tiles[t] as PackedFloat32Array).is_empty():
				old.append(Scape.node(tiles[t], k))
	for b: Bird in G.fauna.birds:
		var x := b.global_transform
		for e: float in [0.0, 1.0, -1.0]:
			var m := G.model(b.body if e == 0.0 else b.wing, null, false)
			m.transform = x if e == 0.0 else x * Transform3D(Basis.from_scale(Vector3(e, 1, 1)) * Basis(Vector3.BACK, b.flap), Vector3.ZERO)
			old.append(m)
	for f: Fish in G.fauna.fishes:
		var m := G.model(f.model, null, false)
		m.transform = Transform3D(f.global_basis * f.size, f.global_position)
		old.append(m)
	for n in old:
		n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		T.add_child(n)
	G.fauna.flock.visible = false
	print("   вещей вместе: %s" % G.loose.litter.count())
	for k: Array in G.loose.litter._sets.keys():
		G.loose.litter._free(k)
	var hid: Array[Creature] = []
	for q: Creature in G.fauna.list:
		if q._shut:
			hid.append(q)
			q._sk.mi.layers |= 1
			q._sk.mi.visible = true
	var b2: Array = await C._pic()
	var nb: Array = await C._now()
	print("== %s: по-прежнему %s, общими сетками %s (вызовы, треугольники, в тенях вызовы, треугольники); закрытых зверей %d" % [what, nb, na, hid.size()])
	C._diff("%s_природа" % what, a[0], b2[0])
	C._diff("%s_тени" % what, a[1], b2[1])
	for n in old:
		n.queue_free()
	G.fauna.flock.visible = true
	G.flora.field.node.visible = true
	T.get_tree().root.find_children("*", "Horizon", true, false)[0]._field.node.visible = true
	Engine.time_scale = 1.0
	T.get_tree().paused = false


## Проход вдоль домов быстрым шагом: на каждом стоп-кадре показываем закрытых зверей силой. Кадр не меняется - значит, никого не спрятали зря
## и никто не выскочит из-за угла с опозданием.
func walk(what: String) -> void:
	var C: RefCounted = load("res://tests/run_drawcount.gd").new()
	C.T = T
	var P := G.player
	var from := P.global_position
	var side := Vector3(cos(P.yaw), 0, -sin(P.yaw))
	var tick := 0.0
	var i := 0
	var most := 0
	var hid := 0
	while i < 12:
		await T.get_tree().process_frame
		var dt: float = minf(T.get_process_delta_time(), 0.1)
		tick += dt
		P.velocity = side * 4.5
		P.global_position += side * 4.5 * dt
		P.global_position.y = G.world.surface(P.global_position.x, P.global_position.z, P.global_position.y + 2.0) + 0.1
		if tick < 0.45:
			continue
		tick = 0.0
		i += 1
		T.process_mode = Node.PROCESS_MODE_ALWAYS
		G.game.process_mode = Node.PROCESS_MODE_PAUSABLE
		T.get_tree().paused = true
		Engine.time_scale = 0.0
		for j in 3:
			await RenderingServer.frame_post_draw
		var a := T.get_viewport().get_texture().get_image()
		a.convert(Image.FORMAT_RGB8)
		var back := {}
		for q: Creature in G.fauna.list:
			if q._sk.mi.layers & 1 == 0:
				back[q] = q._sk.mi.layers
				q._sk.mi.layers |= 1
				q._sk.mi.visible = true
		for j in 2:
			await RenderingServer.frame_post_draw
		var b := T.get_viewport().get_texture().get_image()
		b.convert(Image.FORMAT_RGB8)
		var x := a.get_data()
		var y := b.get_data()
		var n := 0
		for k in range(0, x.size(), 3):
			n += int(absi(x[k] - y[k]) > 8)
		most = maxi(most, n)
		hid += back.size()
		a.save_jpg("/tmp/shots/sw_walk_%s_%02d.jpg" % [what, i], 0.85)
		print("   %s, шаг %d (%.0f м): закрытых %d, точек экрана иначе %d" % [what, i, P.global_position.distance_to(from), back.size(), n])
		for q: Creature in back:
			q._sk.mi.layers = back[q]
			q._sk.mi.visible = back[q] != 0
		Engine.time_scale = 1.0
		T.get_tree().paused = false
	print("== %s, проход: спрятано зверей за все кадры %d, хуже всего иных точек %d" % [what, hid, most])
