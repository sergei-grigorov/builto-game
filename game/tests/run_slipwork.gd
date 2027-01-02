extends RefCounted
## Стапель и заготовки крупного судна: r - запись посреди стапеля, брошенный на полпути дотягивают, g - шпангоуты впрок не забирают брёвна
## у полозьев, p - сложенные впрок шпангоуты и мачты твёрдые и опознаются, v - картинка судна на страницах, где меняют его вид,
## b - шпангоут бросили на полдороге: его поднимают снова, n - шпангоуты больших судов стоят на голом киле сами.

var _land := Vector3.INF


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.35
	var P := G.player
	_land = load("res://tests/run_slipway.gd").new()._shore(t)
	t.ok(_land != Vector3.INF, "берег нашёлся")
	if _land == Vector3.INF:
		return
	P.set_physics_process(false)
	P.global_position = _land + Vector3(0, 6, 0)
	await t.sec(5.0)
	P.set_physics_process(true)
	await t.put(Vector3(_land.x, G.world.top(_land.x, _land.z) + 0.4, _land.z))
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "r"
	if only.contains("r"):
		await _kept(t)
	if only.contains("g"):
		await _hungry(t)
	if only.contains("p"):
		await _blanks(t)
	if only.contains("v"):
		await _pictures(t)
	if only.contains("b"):
		await _thrown(t)
	if only.contains("n"):
		await _firm(t)


## Заказ самого крупного судна, какому здесь хватает места.
func _place(t: Node) -> float:
	var y := G.folk.squad.yard
	for l: float in [40.0, 34.0, 28.0, 22.0, 17.0]:
		y.order(l)
		var bad := y.place_slip()
		if bad == "":
			t.ok(true, "стапель под %d м, секций %d по %d брёвен" % [int(l), int(y.s.site.slip.n), int(Fittings.SLIPS[int(y.s.site.slip.g)].logs)])
			return l
		print("    ", int(l), " м: ", bad)
	t.ok(false, "места под стапель нет")
	return 0.0


func _slips() -> Array:
	return G.build.parts.values().filter(func(p: Build.Piece) -> bool: return p.folk == 0 and p.data.get("form", "") == "slipway")


## Глубина у нижнего конца стапеля.
func _deep() -> float:
	var all := _slips()
	return Slip._deep(Slip.line(all[0]).low) if not all.is_empty() else -9.0


func _kept(t: Node) -> void:
	var s := G.folk.squad
	var y := s.yard
	y.now = true
	var l := _place(t)
	if l == 0.0:
		return
	y.want("slip")
	y.want("keel")
	s.store = {"log": 2000}
	var n := int(s.site.slip.n)
	for i in 4:
		s._slip(null)[0].fn.call()
	t.ok(_slips().size() == 4 and int(s.site.slip.done) == 4, "уложено четыре секции из %d" % n)
	var d: Dictionary = JSON.parse_string(JSON.stringify(s.save()))
	var s2 := Squad.new()
	s2.restore(d)
	G.folk.squad = s2
	s2.store = {"log": 2000}
	var y2 := s2.yard
	y2.now = true
	y2.replan()
	t.ok("slip" in y2.line and s2.site.has("slip"), "стапель в записи: %s" % str(y2.line))
	# Человек понёс брёвна, а секцию тем временем положили по часам: его шаг не закрывает стапель.
	var late: Callable = s2._slip(null)[0].fn
	s2.site.slip.erase("busy")
	s2._slip(null)[0].fn.call()
	late.call()
	t.ok(_slips().size() == 6 and not s2.site.slip.has("bad"), "двое на одной секции: легли обе, %d" % _slips().size())
	for i in n + 4:
		var r := s2._slip(null)
		if r.is_empty():
			break
		r[0].fn.call()
	var need := Fittings.deep_for(l)
	t.ok(_slips().size() == n and _deep() > need - 0.4, "после загрузки дотянули до воды: секций %d из %d, глубина %.1f из %.1f" % [_slips().size(), n, _deep(), need])
	# Прежняя сборка бросала его после загрузки: в записи стапель короче, чем надо, а из очереди уже вычеркнут.
	var all := _slips()
	all.sort_custom(func(a: Build.Piece, b: Build.Piece) -> bool: return a.xf.origin.distance_to(d.yard.slip.at if d.yard.slip.at is Vector3 else G.vec(d.yard.slip.at)) < b.xf.origin.distance_to(G.vec(d.yard.slip.at)))
	for p: Build.Piece in all.slice(4):
		G.build.remove(p.id)
	d.yard.slip = {}
	d.yard.line = ["ribs", "scaf"]
	var s3 := Squad.new()
	s3.restore(d)
	G.folk.squad = s3
	s3.store = {"log": 2000}
	var y3 := s3.yard
	y3.now = true
	var k := y3.keel_plan()
	y3.o.rid = y3._kin_of(k.xf)
	k.data.rid = y3.o.rid
	y3.line.push_front("keel")
	y3.exec({"op": "add", "st": "keel", "item": "keel", "xf": k.xf, "size": k.size, "data": k.data, "need": {}, "ph": 0, "x": 0.0, "y": 0.0, "z": 0.0})
	y3.replan()
	t.ok(y3.ship() != null and not y3.done("slip") and int(y3.state("slip").left) > 3, "киль лежит, а стапель на четырёх секциях готовым не считают: %s" % str(y3.state("slip")))
	for i in 8:
		y3.tick(1.0)
		await t.sec(0.3)
	t.ok(y3.line == ["slip", "ribs", "scaf"] and s3.site.has("slip"), "брошенный стапель снова в очереди: %s" % str(y3.line))
	for i in n + 4:
		var r := s3._slip(null)
		if r.is_empty():
			break
		r[0].fn.call()
	t.ok(_deep() > need - 0.4, "и его дотянули: секций %d из %d, глубина %.1f" % [_slips().size(), n, _deep()])
	y3.line.erase("slip")
	y3._cut.t = 0
	var sl := Slip.line(_slips()[0])
	t.ok(absf((y3.at - (sl.top as Vector3)).dot((sl.dir as Vector3).cross(Vector3.UP))) < 0.6, "полозья под килём, а не сбоку")
	for i in 8:
		y3.tick(1.0)
	t.ok(not "slip" in y3.line, "готовый больше не тянут")
	# Как это выглядит сбоку и от воды.
	var side := (sl.dir as Vector3).cross(Vector3.UP)
	print("      от киля вдоль спуска, м: ", _slips().map(func(p: Build.Piece) -> float: return snappedf((p.xf.origin - y3.at).dot(sl.dir), 0.1)), " над землёй ", _slips().map(func(p: Build.Piece) -> float: return snappedf(p.xf.origin.y - G.world.top(p.xf.origin.x, p.xf.origin.z), 0.1)), " земля ", _slips().map(func(p: Build.Piece) -> float: return snappedf(G.world.top(p.xf.origin.x, p.xf.origin.z), 0.1)))
	for q: Array in [["side", y3.at + side * 15.0 + (sl.dir as Vector3) * 30.0, (sl.dir as Vector3) * 14.0], ["sea", y3.at + (sl.dir as Vector3) * 50.0 + side * 5.0, (sl.dir as Vector3) * 10.0]]:
		G.player.set_physics_process(false)
		G.player.global_position = Vector3(q[1].x, maxf(G.world.top(q[1].x, q[1].z), 0.0) + 7.0, q[1].z)
		await t.sec(8.0)
		await t.aim(y3.at + (q[2] as Vector3))
		await t.sec(0.6)
		await t.shot("sw_slip_" + str(q[0]))
	G.player.set_physics_process(true)
	for p: Build.Piece in _slips() + [y3.keel()]:
		G.build.remove(p.id)
	G.folk.squad = s
	s.site = {}
	y.line.clear()
	y.o = {}
	y.at = Vector3.INF


func _hungry(t: Node) -> void:
	var s := G.folk.squad
	var y := s.yard
	load("res://tests/run_shipyard.gd").new()._hire(s, 9, G.player.global_position)
	s.store = {"log": 20, "bread": 300, "plank": 10, "rope": 20, "stick": 20}
	await t.sec(2.0)
	var l := _place(t)
	if l == 0.0:
		return
	y.whole()
	var n := int(s.site.slip.n)
	Engine.time_scale = 6.0
	var t0 := G.sky.time
	var said := 0.0
	while (G.sky.time - t0) * 20.0 < 60.0 and "slip" in y.line:
		await t.sec(3.0)
		if (G.sky.time - t0) * 20.0 > said:
			said += 4.0
			print("      %2.0f мин: секций %d из %d, брёвен %d, досок %d, шпангоутов впрок %d, на козлах %d, дела %s" % [(G.sky.time - t0) * 20.0, int(s.site.get("slip", {}).get("done", n)), n, s.count("log"), s.count("plank"), y.ready.size(), y.shop.jobs.size() if y.shop else 0, s.mates.map(func(m: Dictionary) -> String: return str(m.get("get", "-")) + ":" + str(m.get("part", "")))])
	Engine.time_scale = 1.0
	t.ok(not "slip" in y.line, "стапель готов за %.0f мин: секций %d из %d, шпангоутов впрок %d" % [(G.sky.time - t0) * 20.0, _slips().size(), n, y.ready.size()])
	t.ok(_deep() > Fittings.deep_for(l) - 0.4, "нижний конец на глубине %.1f из %.1f" % [_deep(), Fittings.deep_for(l)])


## Заготовки впрок: лежат стопками на пустом месте, твёрдые, под взглядом называются, и люди их обходят.
func _blanks(t: Node) -> void:
	var s := G.folk.squad
	var y := s.yard
	y.now = true
	load("res://tests/run_shipyard.gd").new()._hire(s, 3, G.player.global_position)
	var l := _place(t)
	if l == 0.0:
		return
	y.whole()
	y.line.erase("slip")
	s.site = {}
	y.replan()
	for e: Dictionary in (y._last_draft.out.ribs as Array).slice(0, 15) + (y._last_draft.out.masts as Array).filter(func(q: Dictionary) -> bool: return q.op == "add" and q.item == "mast").slice(0, 3):
		y.ready.append({"item": e.item, "long": Joinery.long(e), "logs": 3, "size": G.arr(e.size), "data": (e.data as Dictionary).duplicate(true)})
	y.ready = JSON.parse_string(JSON.stringify(y.ready))
	y.shop = Joinery.new()
	y.shop.yard = y
	G.folk.add_child(y.shop)
	y.shop.settle(3)
	await t.sec(1.0)
	var piles := y.shop._blanks
	t.ok(piles.size() == 3, "после загрузки заготовки лежат стопками: %s" % str(piles.map(func(b: Node) -> String: return "%s %d" % [b.item, b.get_child_count()])))
	var P := G.player
	for b: Joinery.Blanks in piles:
		var size := b.place.origin
		print("      ", b.item, " на ", size, " место ", b.half, " до киля ", snappedf(G.flat(b.place.origin - y.at).length(), 0.1), " до склада ", snappedf(G.flat(b.place.origin - s.depot).length(), 0.1))
		t.ok(piles.all(func(o: Joinery.Blanks) -> bool: return o == b or not o.near(b.place.origin, (b.place.basis.x * Vector3(1, 0, 1)).normalized(), b.half - Vector2(0.6, 0.6))), "стопка не лезет на соседнюю")
		# Взгляд на килевой конец верхнего шпангоута или на середину мачты.
		var aim := b.place * Vector3(0.1 - b.half.x if b.item == "rib" else 0.0, 0.4, 0)
		var from := b.place * Vector3(-b.half.x - 1.5 if b.item == "rib" else 0.0, 0.0, 0.0 if b.item == "rib" else b.half.y + 1.5)
		await t.put(Vector3(from.x, G.world.top(from.x, from.z) + 0.3, from.z))
		await t.aim(aim)
		await t.sec(0.4)
		t.ok(P.acts.target is Joinery.Blanks and P.acts.label.begins_with("Заготовки"), "взгляд: %s, дела %s" % [P.acts.label, str(t.names())])
		await t.shot("sw_%s%d" % [b.item, piles.find(b)])
		var was := P.global_position
		P.stick = Vector2(0, -1)
		await t.sec(2.5)
		P.stick = Vector2.ZERO
		var v := b.place.affine_inverse() * P.global_position
		t.ok(v.y > 0.25 or absf(v.x) > b.half.x - 0.5 if b.item == "rib" else v.y > 0.1 or absf(v.z) > b.half.y - 0.6, "сквозь не пройти: прошёл %.1f м, в осях стопки %s" % [G.flat(P.global_position - was).length(), v])
	var b0: Joinery.Blanks = piles[0]
	y.line.clear()
	var stems := Joinery._stems(y.at, 90.0)
	t.ok(piles.all(func(b: Joinery.Blanks) -> bool: return stems.all(func(o: Vector3) -> bool:
		var v := b.place.affine_inverse() * o
		return absf(v.x) > b.half.x + 0.3 or absf(v.z) > b.half.y + 0.3)), "ни дерева, ни валуна внутри стопок")
	# Человек с другой стороны стопки идёт на эту: обходит, а не сквозь.
	var D: RefCounted = load("res://tests/run_detour.gd").new()
	D.o = b0.place.origin
	for e: float in [1.0, -1.0]:
		var a := b0.place * Vector3((-b0.half.x - 2.0) * e, 0, 0)
		var c := b0.place * Vector3((b0.half.x + 2.0) * e, 0, 0)
		var q: Person = D._man(Vector3(a.x, G.world.top(a.x, a.z), a.z))
		var inside := 0
		var left := 30.0
		while left > 0.0 and G.flat(q.global_position - c).length() > 1.6:
			q._goal = c
			q.state = "walk"
			q._t = 200.0
			q._meet = 1000.0
			await t.sec(0.1)
			left -= 0.1
			var v := b0.place.affine_inverse() * q.global_position
			inside += int(absf(v.x) < b0.half.x - 0.5 and absf(v.z) < b0.half.y - 0.5)
		t.ok(G.flat(q.global_position - c).length() < 1.7 and inside == 0, "человек обошёл стопку за %.1f с: до места %.1f м, внутри раз %d" % [30.0 - left, G.flat(q.global_position - c).length(), inside])
		q.queue_free()
	await t.put(b0.place.origin + Vector3(0, 9, 14))
	P.set_physics_process(false)
	P.global_position = b0.place.origin + Vector3(8, 11, 16)
	await t.aim(y.at + Vector3(0, 1, 0))
	await t.sec(1.0)
	await t.shot("sw_all")
	P.set_physics_process(true)


## Картинка судна стоит на страницах, где меняют его вид, и до закладки, и после, а этажи меняются на ней у любого вида судна.
func _pictures(t: Node) -> void:
	var s := G.folk.squad
	var y := s.yard
	y.now = true
	y.choose(Kinds.LIST.keys().filter(func(k: String) -> bool: return float(Kinds.order(k).l) > 30.0)[0])
	var page := func(st: String) -> ShipScreen:
		G.hud.open("ship", s)
		var p: ShipScreen = G.hud.screen
		p._st = st
		p._show()
		return p
	var drawn := func(p: ShipScreen) -> bool: return p._view._m != null and p._view._hull.visible and p._view._key == ShipView.key_of(y.o)
	for laid: bool in [false, true]:
		if laid:
			load("res://tests/run_shipyard.gd").new()._keel_at(y, float(y.o.l), _land + Vector3(0, 0.5, 0))
			y.take(y.ship().keel if y.ship() else G.build.parts.values().filter(func(q: Build.Piece) -> bool: return q.data.get("form", "") == "keel")[0])
			y.replan()
			t.ok(y.ship() != null, "киль лежит")
		for st: String in ["order", "aft", "fore", "ports"]:
			var p: ShipScreen = page.call(st)
			await t.till(func() -> bool: return drawn.call(p), 60.0)
			t.ok(p._view.is_visible_in_tree() and drawn.call(p), "картинка на странице %s, %s" % [st, "киль лежит" if laid else "до закладки"])
			await t.shot("sw_%s%d" % [st, int(laid)])
		var p: ShipScreen = page.call("aft")
		var n := Draft.storeys(y.o, "aft").size()
		_press(p, "+1 этаж" if n < 3 else "−1 этаж")
		t.ok(Draft.storeys(y.o, "aft").size() != n or n < 3, "этажей на юте: было %d, стало %d" % [n, Draft.storeys(y.o, "aft").size()])
		t.ok(p._view.is_visible_in_tree() and (p._view._ghost.visible or drawn.call(p)), "пока считают новое судно, видно его силуэт")
		await t.till(func() -> bool: return drawn.call(p), 60.0)
		t.ok(drawn.call(p), "картинка сменилась вместе с этажом")
		await t.shot("sw_aft_more%d" % int(laid))
	page.call("slip")
	t.ok(not (G.hud.screen as ShipScreen)._view.visible, "у стапеля картинки судна нет")
	G.hud.close()
	# Дальше киль ни к чему: по нему каждый заказ чертили бы заново.
	G.build.remove(y.keel().id)
	y.now = false
	# Любой вид с любым числом этажей считается, а не обрывается на полдороге.
	var bad := []
	var n := 0
	for kind: String in Kinds.LIST:
		print("      ", kind)
		for st: String in ["aft", "fore"]:
			for more: bool in [true, false]:
				y.o = Kinds.order(kind)
				y.at = Vector3.INF
				var p: ShipScreen = page.call(st)
				if not _press(p, "+1 этаж" if more else "−1 этаж"):
					continue
				var m := ShipView.build(y.o.duplicate(true))
				var pics := ShipView.coat(m, y.o.paint)
				n += 1
				if pics.size() != 2 or (pics[0] as ArrayMesh).get_surface_count() == 0 or not m.box.size.is_finite() or m.box.size.x < float(y.o.l) * 0.8 or m.line.is_empty():
					bad.append([kind, st, more, m.box])
				await t.get_tree().process_frame
	G.hud.close()
	t.ok(bad.is_empty() and n > 20, "этажи меняли %d раз у %d видов, без картинки остались: %s" % [n, Kinds.LIST.size(), bad])


func _press(p: ShipScreen, text: String) -> bool:
	for b: Node in p._box.find_children("*", "Button", true, false):
		if (b as Button).text == text or b.find_children("*", "Label", true, false).any(func(l: Node) -> bool: return (l as Label).text == text):
			(b as Button).pressed.emit()
			return true
	return false


## Носильщиков отвлекли на полдороге и у самого борта: ношу поднимают снова и ставят.
func _thrown(t: Node) -> void:
	var S: RefCounted = load("res://tests/run_shipyard.gd").new()
	S.Y = load("res://tests/run_yard.gd").new()
	var y: Shipyard = await S._hull(t, 10.0, [])
	var s := y.s
	y.now = false
	S._hire(s, 4, y.at + Vector3(0, 0, 8))
	s.store = {"log": 60, "plank": 60, "bread": 100}
	y.want("ribs")
	Engine.time_scale = 4.0
	for state: String in ["haul", "set"]:
		var found := []
		await t.till(func() -> bool:
			for j: Dictionary in (y.shop.jobs if y.shop else []):
				if j.state == state and float(j.t) > 0.3 and found.is_empty():
					found.append(j)
			return not found.is_empty(), 200.0)
		t.ok(not found.is_empty(), "шпангоут несут: %s" % state)
		if found.is_empty():
			return
		var j: Dictionary = found[0]
		for q: Person in (j.men as Array).duplicate():
			q._drop_steps()
		t.ok((j.men as Array).is_empty(), "носильщиков отвлекли")
		var had := y.ship().ribs.size()
		await t.till(func() -> bool: return j.state == "done", 120.0)
		t.ok(j.state == "done" and y.ship().ribs.size() > had, "брошенный подняли и поставили: %s, шпангоутов %d" % [j.state, y.ship().ribs.size()])
	Engine.time_scale = 1.0
	await S._done_with(t, y)


## Каждый шпангоут связан с килём, и ни один с него не срывается: у торгового судна падал носовой, у галеона - пять.
func _firm(t: Node) -> void:
	var S: RefCounted = load("res://tests/run_shipyard.gd").new()
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var at: Vector3 = await Y._flat(t)
	await t.put(at + Vector3(0, 0.4, 12))
	var y := G.folk.squad.yard
	var loose := []
	var fell := []
	var n := 0
	for k: String in ["merchant", "galleon", "indiaman", "frigate28", "cat", "fluyt", "carrack", "ketch"]:
		var l := float(Kinds.order(k).l)
		n += 1
		y.line.clear()
		y.now = true
		y.o = {}
		y.choose(k)
		y.at = at
		y.nose = Vector3.RIGHT
		y.s.depot = at + Vector3(0, 0, 14)
		var q := y.keel_plan()
		y.exec({"op": "add", "st": "keel", "item": "keel", "xf": q.xf, "size": q.size, "data": q.data, "need": {}, "ph": 0, "x": 0.0, "y": 0.0, "z": 0.0})
		y.o.on = {"ribs": true}
		S._instant(y, ["ribs"])
		var keel := y.keel()
		var ribs := y.ship().ribs.size()
		for p: Build.Piece in y.ship().ribs:
			if not keel.id in G.build.structure.neighbors(p.id):
				loose.append("%s x %.1f (киль до %.1f)" % [k, float(p.data.x), keel.size.x * 0.5])
		await t.sec(2.5)
		var left := [ribs, y.ship().ribs.size() if y.ship() else 0]
		print("    %s %.0f м: шпангоутов %s" % [k, l, left])
		if left.any(func(i: int) -> bool: return i != ribs):
			fell.append("%s %s" % [k, left])
		for p: Build.Piece in G.build.parts.values():
			if p.folk == 0 and p.xf.origin.distance_to(at) < 60.0:
				G.build.remove(p.id)
		for b in G.loose.get_children():
			b.queue_free()
		await t.sec(0.3)
	t.ok(n == 8 and loose.is_empty(), "судов %d, за киль не держатся: %s" % [n, loose])
	t.ok(fell.is_empty(), "сорвались: %s" % [fell])
