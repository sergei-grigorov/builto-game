extends RefCounted
## Каталог судов (Kinds): каждый вид закладывается целиком и сходится со своей строкой. Четвёртый параметр: k - по чертежу, все виды
## разом, без воды; m - таблица и разделы; виды через запятую - построить по заказу отряда и спустить на воду.

const OPEN := 12.0  # короче этого судно открытое, в рост под палубой не требуют
const RISE := 2.04  # выше человека с запасом

var T: Node
var Y: RefCounted
var S: RefCounted


func run(t: Node, seed_v: int) -> void:
	T = t
	Y = load("res://tests/run_yard.gd").new()
	S = load("res://tests/run_shipyard.gd").new()
	S.Y = Y
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.2
	G.sky.time = 3.42
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "km"
	if only == "s":
		await _sailing()
		return
	if only == "v":
		await _view()
		return
	if only in ["k", "m", "km"]:
		if only.contains("m"):
			_table()
		if only.contains("k"):
			for i in 60:
				if ShipView._prime():
					break
				await t.get_tree().process_frame
			for k: String in Kinds.LIST:
				_plan(k)
				await t.get_tree().process_frame
			for k: String in Shipwright.PLANS:
				if float(Shipwright.PLANS[k].l) >= OPEN:
					var open := stern(_ship(Shipwright.parts(k)))
					t.ok(open >= 0.4, "%s: ограда за кормой %.2f м над палубой" % [k, open])
				var list := Shipwright.parts(k)
				var sh := _ship(list)
				var more := list.filter(func(p: Build.Piece) -> bool: return not p.data.has("keel") and p.item != "keel" and p.item != "mast")
				var bad := []
				for q: Dictionary in Draft.rooms(Shipwright._order(Shipwright.PLANS[k]), sh.len(), true):
					if q.st == "aft":
						for w: String in way_in(sh, more, float(q.low), float(q.b)):
							bad.append("ярус %d: %s" % [int(q.k), w])
				t.ok(bad.is_empty(), "%s: в кормовую каюту проход есть %s" % [k, bad])
		return
	for k: String in only.split(","):
		print("=== ", k)
		await _built(k)


## Ход и груз: косые паруса тянут круче к ветру, прямые - сильнее по ветру, флейт везёт больше брига. Тяга - на пуд судна в воде.
func _sailing() -> void:
	var sea: Vector3 = Y._sea()
	G.player.set_physics_process(false)
	G.player.global_position = sea + Vector3(0, 30, 0)
	await T.sec(4.0)
	var got := {}
	for k: String in ["schooner", "cutter", "xebec", "warbrig", "frigate28", "galleon1", "cog"]:
		var o := Kinds.order(k)
		var v := Whole.spawn(o, Transform3D(Basis.IDENTITY, sea + Vector3(0, -Kinds.draught(k), 0)))
		v.freeze = true
		await T.sec(2.0)
		var wet := float(o.l) * Kinds.draught(k)
		got[k] = [50.0, 90.0, 160.0].map(func(a: float) -> float: return snappedf(v.rig.drive(a) / wet, 0.1))
		print("   ", k, " тяга круто, вполветра, по ветру: ", got[k])
		v.lost = true
		v.queue_free()
		await T.sec(0.5)
	for a: String in ["schooner", "cutter", "xebec"]:
		for b: String in ["frigate28", "galleon1", "cog"]:
			T.ok(float(got[a][0]) > float(got[b][0]), "%s уходит от %s против ветра: %.1f и %.1f" % [a, b, got[a][0], got[b][0]])
	T.ok(float(got.frigate28[2]) > float(got.frigate28[0]) * 2.0, "фрегату попутный ветер вдвое полезнее")
	var load_ := func(k: String) -> int: return Kinds.cargo(Kinds.order(k))
	T.ok(load_.call("fluyt") > load_.call("brig") and load_.call("merchant") > load_.call("corvette") and load_.call("indiaman3") > load_.call("fluyt"), "груз: бриг %d т, флейт %d, торговый %d, корвет %d, индиаман %d" % ["brig", "fluyt", "merchant", "corvette", "indiaman3"].map(load_))
	T.ok(Kinds.deep("felucca") < Kinds.deep("brig") and Kinds.deep("galley") < Kinds.deep("schooner"), "мелкосидящие проходят там, где бриг сядет")


## Экран выбора: картинка готовится сама, краска ложится на неё, заказ и киль из кучи помнят вид и цвета, память возвращается.
func _view() -> void:
	var wait := func() -> bool:
		for i in 1200:
			if G.hud.screen._view._m != null and G.hud.screen._view._tone == ShipView.tone_of(G.hud.screen.o):
				return true
			await T.sec(0.1)
		return false
	var s := G.folk.squad
	s.yard.o = {}
	G.hud.open("kinds", s)
	T.ok(G.hud.screen is KindScreen, "каталог открылся")
	for k: String in ["schooner", "gig", "frigate28"]:
		G.hud.screen.take(k)
		T.ok(await wait.call(), "%s: картинка готова" % k)
		var m: ShipView.Model = G.hud.screen._view._m
		T.ok(m.hull != null and m.box.size.x > float(Kinds.order(k).l) * 0.9 and m.guns == Kinds.guns(Kinds.order(k)), "%s: длина %.1f, пушек %d" % [k, m.box.size.x, m.guns])
	var paint: Dictionary = (Draft.DRESS.red[1] as Dictionary).duplicate()
	var was: PackedColorArray = G.hud.screen._view._m.soup.c.duplicate()
	G.hud.screen.o.paint = paint
	G.hud.screen._view.set_paint(paint)
	T.ok(await wait.call() and was != G.hud.screen._view._m.soup.c, "краска легла на картинку")
	G.hud.screen.take("schooner", 12.0, paint)
	T.ok(await wait.call(), "своя длина тоже чертится")
	G.hud.screen._order()
	T.ok(G.hud.screen is ShipScreen and s.yard.o.kind == "schooner" and absf(float(s.yard.o.l) - 12.0) < 0.6 and s.yard.o.paint.hash() == paint.hash(), "заказ помнит вид, длину и краски")
	await T.sec(3.0)
	G.hud.close()
	await T.sec(1.0)
	T.ok(ShipView._made.size() <= 1, "память после закрытия возвращена: моделей %d" % ShipView._made.size())
	# Киль из кучи брёвен.
	var st := {"id": "keel", "n": 1, "l": 13.0}
	G.hud.open("kinds", {"n": 4, "opt": {"n": "", "st": st, "about": "", "items": [], "no": ""}})
	G.hud.screen.take("sloop")
	T.ok(KindScreen.logs(14.0) == 5 and G.hud.screen._foot.get_child(2).disabled, "на шлюп нужно пять брёвен, а в куче четыре")
	G.hud.close()
	st = {"id": "keel", "n": 1, "l": 14.0, "kind": "sloop", "look": paint, "hull": 0, "draw": 1.4, "souls": 8}
	var c: Vector3 = await Y._flat(T)
	var q := Yard._plan_keel(st, {"position": c, "normal": Vector3.UP}, null, 0.0)
	var p: Build.Piece = G.build.parts[G.build.add("keel", q.xf, q.size, q.data, true)]
	s.yard.o = {}
	s.yard.take(p)
	T.ok(s.yard.o.get("kind", "") == "sloop" and s.yard.o.paint.up == paint.up, "отряд достраивает киль игрока тем видом, под который его тесали")
	s.yard.o = {}


func _table() -> void:
	var groups := Kinds.GROUPS.map(func(g: Array) -> String: return g[0])
	var bad := Kinds.LIST.keys().filter(func(k: String) -> bool: return not Kinds.NAME.has(k) or not Kinds.LIST[k].s in groups)
	T.ok(bad.is_empty() and Kinds.NAME.size() == Kinds.LIST.size(), "видов %d, у каждого имя и раздел: %s" % [Kinds.LIST.size(), bad])
	T.ok(Kinds.LIST.size() >= 40, "видов не меньше сорока")
	T.ok(groups.all(func(g: String) -> bool: return Kinds.of(g).size() >= 2), "разделы не пустые")


static func _masts(s: Yard.Ship) -> int:
	return s.masts.filter(func(p: Build.Piece) -> bool: return p.item == "mast" and p.data.get("step", "") != "bow").size()


static func _wide(s: Yard.Ship) -> float:
	var w := 0.0
	for st in s.stations:
		for i in 40:
			w = maxf(w, Shaped.breadth(st, i * 0.2))
	return w * 2.0


## По чертежу: сошлось ли с таблицей и нет ли того, чему что-то мешает.
func _plan(k: String) -> void:
	var c: Dictionary = Kinds.LIST[k]
	var o := Kinds.order(k)
	var m := ShipView.build(o)
	var s := m.d.s
	var jam := {}
	for st: String in m.d.jam:
		if not (m.d.jam[st] as Array).is_empty():
			jam[st] = m.d.jam[st]
	var why := []
	if not jam.is_empty():
		why.append("мешает %s" % str(jam).left(260))
	if m.guns != Kinds.guns(o):
		why.append("пушек %d вместо %d, %s" % [m.guns, Kinds.guns(o), m.d.limits.keys().filter(func(q: String) -> bool: return q.begins_with("deck")).map(func(q: String) -> Dictionary: return m.d.limits[q])])
	if _masts(s) != (o.masts as Array).size():
		why.append("мачт %d вместо %d" % [_masts(s), (o.masts as Array).size()])
	if absf(s.len() - float(c.get("l", o.l))) > 0.6:
		why.append("длина %.1f вместо %.1f" % [s.len(), float(c.get("l", o.l))])
	if c.has("b") and absf(_wide(s) - float(c.b)) > maxf(0.4, float(c.b) * 0.06):
		why.append("ширина %.1f вместо %.1f" % [_wide(s), float(c.b)])
	var last := float(o.get("floor", 0.0)) if o.get("floor") is float else 0.0
	if float(o.l) >= OPEN:
		for y: float in o.decks:
			if y - last < RISE + 0.25:
				why.append("между настилами %.2f м" % (y - last))
			last = y
	var low := INF
	for p: Build.Piece in s.skins:
		if p.data.form == "port" and not p.data.has("pane"):
			low = minf(low, p.xf.origin.y)
	var open := stern(s)
	if float(o.l) >= OPEN and open < 0.4:  # у рыбаков и хойи борт кругом по колено, но и за кормой он тот же
		why.append("корма открыта: ограда %.2f м над палубой" % open)
	for q: Dictionary in Draft.rooms(m.d.o, s.len(), true):
		if q.st == "aft":
			for w: String in way_in(s, m.d.more, float(q.low), float(q.b)):
				why.append("ярус %d: %s" % [int(q.k), w])
	if low < m.deep + 0.3:
		why.append("порты в %.2f м над водой" % (low - m.deep))
	T.ok(why.is_empty(), "%s: %.1f x %.1f м, мачт %d, пушек %d, осадка %.2f%s" % [k, s.len(), _wide(s), _masts(s), m.guns, m.deep, "" if why.is_empty() else " | " + "; ".join(why)])


static func _ship(list: Array) -> Yard.Ship:
	var s := Yard.Ship.new()
	for p: Build.Piece in list:
		if p.item == "keel":
			s.keel = p
			s.rid = int(p.data.get("rid", 0))
		elif p.data.has("keel"):
			Yard._list_of(s, p).append(p)
	Yard._stations(s)
	return s


## Насколько ограда за кормой выше палубы, по которой к ней подходят: самое низкое место посередине и по сторонам. Доски транца, венец,
## перила или галерея - что стоит, то и держит.
static func stern(s: Yard.Ship) -> float:
	var x0 := float(s.stations[0].x)
	var floor_ := -INF
	for p in s.decks:
		if p.xf.origin.x - p.size.x * 0.5 < x0 + 0.8:
			floor_ = maxf(floor_, float(p.data.y))
	if floor_ == -INF:
		return INF
	var low := INF
	for part: float in [-0.7, -0.35, 0.0, 0.35, 0.7]:
		var z := Shaped.breadth(s.stations[0], floor_ + 0.3) * part
		var up := -INF
		for p: Build.Piece in s.skins + s.other:
			var d := p.data
			var form := str(d.get("form", ""))
			if form == "balcony":
				var c := Balcony.path(s, float(d.y))
				var hit := false
				for i in 41:
					var q := Balcony.at(c, lerpf(float(d.a), float(d.b), i / 40.0))
					hit = hit or not d.has("x") and q.x < x0 + 0.6 and absf(q.z - z) < 0.35
				if hit:
					up = maxf(up, float(d.y) + float(d.get("h", Balcony.HIGH)))
			elif d.has("e") and (form == "skin" and int(d.side) == 0 or d.has("crest")):
				var e: Array = d.e
				var pts := []
				for i in range(0, e.size() - 2, 3):
					pts.append(p.xf * Vector3(e[i], e[i + 1], e[i + 2]))
				# Доска транца прямая, хватает её концов; венец дугой - берём ближнюю точку.
				var reach: float = pts.reduce(func(w: float, q: Vector3) -> float: return maxf(w, absf(q.z)), 0.0)
				var by: Array = pts if form == "skin" else pts.filter(func(q: Vector3) -> bool: return absf(q.z - z) < 0.35)
				if absf(z) <= reach and (form != "skin" or absf(p.xf.origin.z) < 0.1 or absf(z - p.xf.origin.z) < p.size.x * 0.5):
					for q: Vector3 in by:
						up = maxf(up, q.y - Shaped.KEEL.x * 0.5)
		low = minf(low, up - floor_)
	return low


## Пройдёт ли человек от двери кормовой каюты к её середине и к койке: клетки по десять сантиметров, плечи тридцать в обе стороны.
## Возвращает список бед: до чего не дойти. low - пол каюты, edge - где она кончается.
static func way_in(s: Yard.Ship, more: Array, low: float, edge: float) -> Array:
	var wall: Build.Piece = null
	for p in s.bulks:
		if absf(float(p.data.y0) - low) < 0.5 and not Shaped.doors_of(p.data).is_empty() and absf(float(p.data.x) - edge) < 1.0 and (wall == null or absf(float(p.data.x) - edge) < absf(float(wall.data.x) - edge)):
			wall = p
	if wall == null:
		return []
	var front := float(wall.data.x)
	var hard: Array[Rect2] = []
	var beds := []
	var y0 := low + Shaped.KEEL.x * 0.5
	for p: Build.Piece in more + s.other + s.masts:
		if p.item in ["rug", "line", "sail", "candlestick"] or Lamps.has(p.item) or p.data.get("form", "") in ["balcony", "chart", "cap", "flag", "net", "nest", "hang", "coam", "grate"]:
			continue
		var box := p.xf * AABB(-p.size * 0.5, p.size)
		if p.item == "mast":
			if p.data.get("step", "") == "bow":
				continue
			var r := p.size.y * 0.5
			box = AABB(Vector3(p.xf.origin.x - r, y0, p.xf.origin.z - r), Vector3(r * 2.0, 2.0, r * 2.0))
		if box.end.y < y0 + 0.35 or box.position.y > y0 + 1.6:
			continue
		if p.item == "ladder" and p.data.get("form", "") != "steps":
			continue
		hard.append(Rect2(box.position.x, box.position.z, box.size.x, box.size.z))
		if p.item == "bed" and box.position.x < front and box.position.y > y0 - 0.3 and box.position.y < y0 + 0.5:
			beds.append(hard[-1])
	for p in s.bulks:
		if absf(float(p.data.y0) - low) < 0.5:
			var from := -9.0
			for d: float in Shaped.doors_of(p.data) + [99.0]:
				if d - Shaped.DOOR.x * 0.5 - from > 0.02:
					hard.append(Rect2(float(p.data.x) - 0.1, from, 0.2, d - Shaped.DOOR.x * 0.5 - from))
				from = d + Shaped.DOOR.x * 0.5
	const CELL := 0.1
	const ARM := 0.30
	var back := float(s.stations[0].x) + Shaped.fore(s.stations[0], low) + 0.2
	var free := func(q: Vector2) -> bool:
		if q.x < back + ARM:
			return false
		var st := s.stations[Yard._segment(s, q.x)]
		if absf(q.y) + ARM > minf(Shaped.breadth(st, low + 0.3), Shaped.breadth(st, low + 1.3)) - 0.12:
			return false
		return not hard.any(func(r: Rect2) -> bool: return q.distance_to(q.clamp(r.position, r.end)) < ARM)
	var seen := {}
	var line: Array[Vector2i] = []
	for d: float in Shaped.doors_of(wall.data):
		for k in 12:
			var q := Vector2i(roundi((front + 0.2 + k * 0.1) / CELL), roundi(d / CELL))
			if free.call(Vector2(q) * CELL) and not seen.has(q):
				seen[q] = true
				line.append(q)
	while not line.is_empty():
		var q: Vector2i = line.pop_back()
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var w := q + d
			if not seen.has(w) and w.x * CELL < front + 1.6 and free.call(Vector2(w) * CELL):
				seen[w] = true
				line.append(w)
	if OS.has_environment("MAP"):
		for z: int in range(-45, 46, 2):
			var row := ""
			for x: int in range(roundi(back / CELL), roundi((front + 1.6) / CELL), 1):
				row += "o" if seen.has(Vector2i(x, z)) or seen.has(Vector2i(x, z + 1)) else "." if free.call(Vector2(x, z) * CELL) else "#"
			print("      ", row)
	var in_ := 0
	for q: Vector2i in seen:
		in_ += 1 if q.x * CELL < front - 0.45 else 0
	var why := []
	if in_ < 12:
		why.append("в каюту не войти: свободных клеток %d" % in_)
	for r: Rect2 in beds:
		if not seen.keys().any(func(q: Vector2i) -> bool: return (Vector2(q) * CELL).distance_to((Vector2(q) * CELL).clamp(r.position, r.end)) < 0.75):
			why.append("к койке не подойти")
	return why


## Построить всё заказанное, как это делает отряд, и спустить на воду.
func _built(k: String) -> void:
	var P := G.player
	P.set_physics_process(true)
	var o := Kinds.order(k)
	var c: Vector3 = await Y._flat(T)
	var y := G.folk.squad.yard
	y.s.store = {}
	y.now = true
	y.o = {}
	y.order(float(o.l))
	y.o = o
	y.replan()
	y.at = c
	y.nose = Vector3.RIGHT
	y.s.depot = c + Vector3(0, 0, 9)
	var keel := y.keel_plan()
	y.exec({"op": "add", "st": "keel", "item": "keel", "xf": keel.xf, "size": keel.size, "data": keel.data, "need": {}, "ph": 0, "x": 0.0, "y": 0.0, "z": 0.0})
	var list := Draft.STAGES.filter(func(st: String) -> bool: return not st in o.get("none", []) and not st in ["slip", "keel", "scaf", "inner"])
	for st: String in list:
		y.o.on[st] = true
	var t0 := Time.get_ticks_msec()
	S._instant(y, list)
	var left := {}
	for st: String in list:
		if y.left(st) > 0:
			left[st] = [y.left(st), str(y.jams.get(st, [])).left(160)]
	T.ok(left.is_empty(), "%s: заказ собран весь за %d с, осталось %s" % [k, (Time.get_ticks_msec() - t0) / 1000, left])
	y.now = false
	if y.keel() == null:
		return
	var sh := y.ship()
	var n := 1 + sh.skins.size() + sh.ribs.size() + sh.decks.size() + sh.masts.size() + sh.other.size()
	var v: Vehicle = Y.lift(y.keel())
	T.ok(v.parts.size() >= n, "%s: на воду идёт всё, что собрали: %d из %d" % [k, v.parts.size(), n])
	v.freeze = true
	v.held = true  # как на подпорках: без них корпус, пока ждали, сползал с берега и черпал воду ещё до спуска
	var sea: Vector3 = Y._sea()
	P.set_physics_process(false)
	# Не дальше полутора кусков земли: длинное судно, пока под ним нет дна, честно замирает и до воды не опускается.
	P.global_position = sea + Vector3(0, 14, minf(float(o.l) * 0.5 + 10.0, 24.0))
	await T.sec(5.0)
	T.ok(await T.till(func() -> bool: return G.terrain.loaded(sea), 60.0), "%s: дно на месте спуска готово" % k)
	v.global_transform = Transform3D(Basis(Vector3.UP, v.global_rotation.y), sea)
	for p: Build.Piece in v.parts:
		if p.data.get("form", "") == "keel":
			v.global_position.y -= p.xf.origin.y + minf(1.6, Kinds.draught(k) * 0.9)  # сразу по осадке: лодка, брошенная на полтора метра вглубь, честно зачерпнёт
	T.ok(v.water < 0.01, "%s: на берегу воды в трюме нет: %.1f" % [k, v.water])
	v.held = false
	v.freeze = false
	await T.sec(16.0)
	_check(k, v, o)
	v.lost = true
	v.queue_free()
	y.o = {}
	y.s.mates.clear()
	await T.sec(0.5)


func _check(k: String, v: Vehicle, o: Dictionary) -> void:
	if v.water > maxf(v._room * 0.03, 0.4):
		print("    дыры: ", v.bilge.holes.map(func(h: Vector4) -> Array: return [snappedf(h.x, 0.1), snappedf(h.y, 0.1), snappedf(h.z, 0.1), snappedf(h.w, 0.001)]).slice(0, 14))
	T.ok(v.global_basis.y.y > 0.97 and v._afloat and v.water < maxf(v._room * 0.03, 0.4), "%s: стоит ровно (%.3f) и сухо (%.1f из %.0f)" % [k, v.global_basis.y.y, v.water, v._room])
	var guns := v.parts.filter(func(p: Build.Piece) -> bool: return p.item == "cannon").size()
	# Порт у трапа или галереи может не встать: на странице вида показано настоящее число.
	T.ok(guns >= floori(Kinds.guns(o) * 0.9) and guns <= Kinds.guns(o), "%s: пушек %d из %d" % [k, guns, Kinds.guns(o)])
	var low := INF
	for p in Battery.ports(v):
		var at := v.global_transform * (p.xf * Battery.centre(p))
		low = minf(low, at.y - Yard.BELT - G.water.level(at))
	if low < INF:
		T.ok(low > 0.3, "%s: порты над водой на %.2f м" % [k, low])
	if float(o.l) < OPEN:
		return
	var all := Berth.levels(v)
	# Высота палубы и галереи над настоящей водой, а не по чертежу: у малых по колено над волной, у больших выше роста сидящего.
	var L := float(o.l)
	var least := 0.4 if o.has("oars") and not (o.oars as Array).is_empty() else 1.2 if k == "xebec" else 0.7 if L < 16.5 else 0.9 if L < 22.0 else 1.3 if L < 28.0 else 1.6
	var sea := G.water.level(v.global_position)
	var dry := (v.global_transform * Vector3(0, float(o.decks[-1]) + Shaped.KEEL.x * 0.5 + _keel_y(v), 0)).y - sea
	T.ok(dry > least, "%s: верхняя палуба над водой на %.2f м, надо %.1f" % [k, dry, least])
	var hang := INF
	for p: Build.Piece in v.parts:
		if p.data.get("form", "") == "balcony" and not p.data.get("only", false):
			hang = minf(hang, (v.global_transform * Vector3(0, float(p.data.y) + Shaped.KEEL.x * 0.5 + _keel_y(v), 0)).y - sea)
	if hang < INF:
		T.ok(hang > minf(1.6, least + 0.3), "%s: пол галереи над водой на %.2f м" % [k, hang])
	var room: Array = load("res://tests/run_indiaman.gd").new()._clear(v)
	T.ok(not room.is_empty() and room.min() > RISE, "%s: в рост под каждой палубой: %s" % [k, room])
	var wide := all.filter(func(l: Dictionary) -> bool: return (l.wide as Dictionary).size() > v._len * 1.6)
	if wide.is_empty():
		T.ok(false, "%s: сплошной палубы нет, настилов %d" % [k, all.size()])
		return
	var main: Dictionary = wide[-1]
	var lost := []
	for l: Dictionary in all:
		if not is_same(l, main) and Berth.stairs(v, main, l, Vector3.ZERO).is_empty():
			lost.append(snappedf(float(l.y), 0.1))
	T.ok(lost.is_empty(), "%s: с верхней палубы трапы ведут на все настилы (%d), без трапа %s" % [k, all.size(), lost])


static func _keel_y(v: Vehicle) -> float:
	for p: Build.Piece in v.parts:
		if p.data.get("form", "") == "keel":
			return p.xf.origin.y
	return 0.0
