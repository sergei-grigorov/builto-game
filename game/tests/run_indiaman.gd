extends RefCounted
## Большие корабли: индиаманы в 2, 3 и 4 палубы и линейный корабль. Четвёртый параметр - образцы через запятую, пятый - что смотреть:
## r - готовое судно (рост под палубами, лестницы, на воде ровно и сухо, порты над водой), o - то же по заказу отряда, w - залп,
## m - запись, q - шторм.

const ALL: Array[String] = ["indiaman", "indiaman3", "indiaman4", "liner50", "liner74", "liner1"]
var Y: RefCounted
var S: RefCounted


func run(t: Node, seed_v: int) -> void:
	Y = load("res://tests/run_yard.gd").new()
	S = load("res://tests/run_shipyard.gd").new()
	S.Y = Y
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.2
	G.sky.time = 3.42
	G.folk.seas._next = INF  # глубокое место уже открытое море: встречный пират обстрелял бы и таранил корабль, а меряем сам корабль
	var a := OS.get_cmdline_user_args()
	var names: Array = Array(a[3].split(",")) if a.size() > 3 and a[3] != "" else ALL
	var only: String = a[4] if a.size() > 4 else "rnwmq"
	_limits(t)
	for n: String in names:
		print("=== ", n)
		if only.contains("r") or only.contains("n") or only.contains("w") or only.contains("m") or only.contains("q"):
			await _ready_ship(t, n, only)
		if only.contains("o"):
			await _ordered(t, n)


## Что позволяет заказ: четыре палубы от 34 м, пушек от двадцати до шестидесяти с лишним.
func _limits(t: Node) -> void:
	for n: String in Shipwright.RATED:
		var o := Draft.model(n)
		var guns := 0
		for k: int in o.ports:
			guns += k * 2
		t.ok(Draft.least(float(o.h)) <= float(o.l) and float(o.h) <= float(o.l) * Draft.STEEP, "%s: борт %.2f м держит судно от %d м" % [n, o.h, Draft.least(float(o.h))])
		var want := 0
		for k: int in Shipwright.RATED[n].tiers:
			want += k * 2
		t.ok(guns == want and guns >= 20 and (o.gal as Dictionary).size() >= int(Shipwright.RATED[n].gallery[0]), "%s: палуб %d, пушек заказано %d из %d, этажей кормы %d" % [n, (o.decks as Array).size(), guns, want, (o.gal as Dictionary).size()])


func _ready_ship(t: Node, n: String, only: String) -> void:
	var P := G.player
	var sea := _deep()
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 14, 34)
	await t.sec(4.0)
	var t0 := Time.get_ticks_msec()
	var v := Shipwright.spawn(n, Transform3D(Basis.IDENTITY, sea + Vector3(0, -2.0, 0)))
	print("   собрано за ", Time.get_ticks_msec() - t0, " мс, деталей ", v.parts.size())
	var all := v.parts.duplicate()
	await t.sec(14.0)
	# Второй и дальше спущены в ещё не улёгшийся шторм прошлого: скреплённый корпус он не разбирает.
	t.ok(all.all(func(p: Build.Piece) -> bool: return p in v.parts), "%s: все детали на месте, волна %.2f" % [n, G.water.amp])
	for p: Build.Piece in all:
		if not p in v.parts:
			print("      пропала деталь: %s %s, в осях судна %s, цела на %.0f, метки %s" % [p.item, p.data.get("form", ""), p.xf.origin.snappedf(0.01), p.hp, p.data.keys()])
	_afloat(t, v, n)
	_cost(v)
	if only.contains("n"):
		await _head(t, v, n)
	if only.contains("w"):
		await _volley(t, v)
	if only.contains("q"):
		await _storm(t, v)
	if only.contains("m"):
		_saved(t, v)
	v.lost = true
	v.queue_free()
	await t.sec(0.5)


func _clear(v: Vehicle) -> Array:
	var out := []
	var all := Berth.levels(v)
	for i in all.size() - 1:
		var worst := 9.0
		for z: float in [-0.22, -0.1, 0.02, 0.13, 0.24]:
			for x: float in [0.0, 0.9, -0.9, 2.2, -2.2]:
				var from := v.global_transform * Vector3(x, float(all[i].y) + 0.1, v._len * z)
				var h := G.ray(from, from + v.global_basis.y * 6.0, G.LAYER_VEHICLE)
				var q := v.piece_at(h.shape) if not h.is_empty() and h.collider == v else null
				if q and q.data.get("form", "") == "grate" and (h.position as Vector3).distance_to(from) < 0.4:
					continue  # под ногами решётка люка, а не потолок
				if q and q.data.get("form", "") in ["deck", "grate"] or q and q.data.has("beam"):
					worst = minf(worst, (h.position as Vector3).distance_to(from) + 0.1)
		out.append(snappedf(worst, 0.01))
	return out


## Глубокая вода под всю длину: линейный корабль сидит на 5.5 м при длине 68, а на пяти метрах он ляжет носом на дно.
func _deep() -> Vector3:
	for r in range(6, 200):
		for i in 16:
			var p := G.player.global_position + Vector3(cos(i * TAU / 16.0), 0, sin(i * TAU / 16.0)) * r * 16.0
			var ok := G.world.height(p.x, p.z) < -8.0
			for k in 24 if ok else 0:
				var q := p + Vector3(cos(k * TAU / 8.0), 0, sin(k * TAU / 8.0)) * (15.0 + (k / 8) * 15.0)
				ok = ok and G.world.height(q.x, q.z) < -8.0
			if ok:
				return Vector3(p.x, 0, p.z)
	return Y._sea()


func _afloat(t: Node, v: Vehicle, n: String) -> void:
	var got := _clear(v)
	t.ok(got.size() > 2 and got.min() > 2.0, "%s: в рост под каждой палубой: %s" % [n, got])
	var tiers := Berth.levels(v)
	var main: Dictionary = tiers.filter(func(l: Dictionary) -> bool: return (l.wide as Dictionary).size() > v._len * 2.4)[-1]
	var hops := Berth.stairs(v, main, tiers[0], Vector3.ZERO)
	t.ok(hops.size() == tiers.find(main), "%s: с верхней палубы в трюм %d пролётов, настилов %d, лестниц %d" % [n, hops.size(), tiers.size(), v.parts.filter(func(p: Build.Piece) -> bool: return p.item == "ladder").size()])
	t.ok(v.global_basis.y.y > 0.97 and v.water < v._room * 0.02 and v._stones > 500.0, "%s: стоит ровно (%.3f), сухо (%.1f), камней %d кг" % [n, v.global_basis.y.y, v.water, int(v._stones)])
	var low := INF
	var by := {}
	for p in Battery.ports(v):
		var c := v.global_transform * (p.xf * Battery.centre(p))
		low = minf(low, c.y - Yard.BELT * 0.5 * int(p.data.get("rows", 2)) - G.water.level(c))
		by[int(p.data.row)] = int(by.get(int(p.data.row), 0)) + 1
	var guns := v.parts.filter(func(p: Build.Piece) -> bool: return p.item == "cannon").size()
	t.ok(low > 0.5, "%s: нижние порты над водой на %.2f м" % [n, low])
	print("   осадка y ", snappedf(v.global_position.y, 0.01), " сидит на ", snappedf(v.draft(), 0.1), " глубина от кормы до носа ", [0.45, 0.0, -0.45].map(func(z: float) -> float: return snappedf(Seaway.depth(v.global_transform * Vector3(0, 0, v._len * z)), 0.1)), " масса ", int(v.mass), " объём ", int(v._room), " тяжесть на ", snappedf(v.center_of_mass.y, 0.01), " ширина ", snappedf(v._wide, 0.1), " люки по рядам ", by, " пушек ", guns, " мест спать ", Berth.beds(v).size())
	t.ok(guns >= 20 and guns == Battery.ports(v).size(), "%s: у каждого люка пушка: %d из %d" % [n, guns, Battery.ports(v).size()])


## Сколько стоит шаг физики и кадр: в среднем по сорока вызовам.
func _cost(v: Vehicle) -> void:
	var row := ""
	for q: Array in [["обмер", func() -> void: v._measure(), 1], ["вода и вес", func() -> void: v._buoy(0.0166), 40], ["столбики трюма", func() -> void: v.bilge.flow(v, 0.0166), 40], ["волна в борт", func() -> void: v.surge.flow(v, 0.0166), 40], ["кадр судна", func() -> void: v._process(0.0166), 40], ["пушки", func() -> void: v.battery.tick(0.0166), 40], ["ярусы", func() -> void: Berth.levels(v), 5], ["сухо ли", func() -> void: v.keeps_dry(v.global_position), 10], ["перерисовка", func() -> void: v._redraw(), 1]]:
		var t0 := Time.get_ticks_usec()
		for i in int(q[2]):
			(q[1] as Callable).call()
		row += "%s %d, " % [q[0], (Time.get_ticks_usec() - t0) / int(q[2])]
	print("   мкс: ", row, "кучек дерева ", v._solid.size(), ", столбиков ", v._cols.size() / 5, ", деталей ", v.parts.size())


## Ногами из-под бака на гальюн, на решётку к бушприту и обратно. Матросу туда тоже есть дорога.
func _head(t: Node, v: Vehicle, n: String) -> void:
	var R: RefCounted = load("res://tests/run_ready.gd").new()
	R.v = v
	R.P = G.player
	v.moored = true
	v.freeze = true
	v.global_transform = Transform3D(Basis.IDENTITY, v.global_position)
	for p: Build.Piece in v.parts.duplicate():
		if p.data.get("form", "") == "leaf":
			var d := p.data.duplicate(true)
			d.open = true
			Yard.replace(p, v, d)
	Yard.touch()
	await t.sec(1.0)
	var leaves := v.parts.filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "leaf")
	var fig: Build.Piece = v.parts.filter(func(p: Build.Piece) -> bool: return p.data.has("head"))[0]
	t.ok(leaves.size() == (2 if n.begins_with("liner") or v._wide > 11.0 else leaves.size()), "%s: дверей из бака на нос %d" % [n, leaves.size()])
	t.ok((fig.data.head.seats as Array).size() >= 1, "%s: отхожих мест %d" % [n, (fig.data.head.seats as Array).size() * 2])
	var main := (fig.xf.origin.y - Shaped.KEEL.x * 0.5) + 0.35
	for p: Build.Piece in leaves:
		var x := -p.xf.origin.z
		var z := p.xf.origin.x
		await R.stand(t, Vector3(x - 1.3, main, z))
		var out: bool = await R.walk(t, Vector3(x + 1.2, main, z))
		if not out:
			print("      не вышел: палуба %s, на полу %s, держится %s, упёрся %s, ход судна %s, наклон %.3f, здоровье %.0f, еда %.0f, вода %.0f, чужих судов %d" % [G.player.deck == v, G.player.is_on_floor(), G.player._held, R.stop, v.linear_velocity.snappedf(0.01), v.global_basis.y.y, G.player.health, G.player.food, G.player.thirst, G.folk.seas.ships.size()])
		t.ok(out, "%s: из бака на нос вышел: %s" % [n, R.at()])
		var side := 1.0 if z >= 0.0 else -1.0
		var ok := true
		for k: float in [2.6, 5.0, 8.0]:
			var w: Vector3 = v.global_transform * (fig.xf * (Bowwork._on(fig.data.head.rails[0], k) * Vector3(1, 1, 0.55 * side)))
			ok = ok and await R.go(t, w, 8.0)
		t.ok(ok, "%s: дошёл по решётке к бушприту: %s" % [n, R.at()])
		await t.shot("indi_%s_nos" % n)
		t.ok(await R.walk(t, Vector3(x + 1.2, main, z)) and await R.walk(t, Vector3(x - 1.2, main, z)), "%s: и обратно под бак: %s" % [n, R.at()])
	var a := v.global_transform * Vector3(0.8, main + 0.2, 0)
	var b: Vector3 = R.kx(Vector3(-(leaves[0] as Build.Piece).xf.origin.z + 1.0, main, 1.0))
	var road := Berth.way(v, a - v.global_position, b - v.global_position)
	t.ok(not road.is_empty(), "%s: матросу есть дорога на нос, точек %d" % [n, road.size()])
	v.freeze = false
	await t.sec(2.0)


## Залп одним бортом: сколько заряжено, столько и бьёт.
func _volley(t: Node, v: Vehicle) -> void:
	var O: RefCounted = load("res://tests/run_orders.gd").new()
	var P := G.player
	var s := G.folk.crew
	v.moored = true
	s.vessel = v
	s._vessel_at = v.global_position
	s.mates.clear()
	O._hire(s, G.folk.around(P.global_position, 3)[0], 6)
	for i in s.mates.size():
		s.set_role(s.mates[i], ["gun", "gun", "gun", "sail", "helm", "gun"][i], v)
	Hold.stow(v, "gunpowder", 60)
	Hold.stow(v, "stone", 40)
	P.deck = v
	Engine.time_scale = 4.0
	await t.sec(150.0)  # шестеро на такой корабль: на пушку у них уходят минуты
	Engine.time_scale = 1.0
	var guns := v.battery.guns
	var ready := guns.filter(func(p: Build.Piece) -> bool: return p.data.get("load", false)).size()
	t.ok(ready >= 3, "людей мало, а заряжают по очереди: %d из %d" % [ready, guns.size()])
	for p in guns:
		p.data.load = true
	# Смотрим туда же, куда пушки одного борта.
	var aim: Vector3 = -(v.global_transform * (guns[0] as Build.Piece).xf).basis.z
	P.yaw = atan2(-aim.x, -aim.z)
	P.pitch = 0.0
	await t.sec(0.2)
	var t0 := Time.get_ticks_usec()
	var n: int = _fire(v)
	print("   приказ огня занял ", Time.get_ticks_usec() - t0, " мкс, выстрелов ", n)
	# Бьёт столько пушек, сколько есть кому обслужить, но не больше борта.
	var most: int = Complement.salvo(G.folk.crew, v)
	t.ok(n > 0 and n == mini(most, guns.size() / 2), "залп борта: %d, людей хватает на %d, пушек на борту %d" % [n, most, guns.size() / 2])
	await t.sec(6.0)
	print("   деталей %d, воды %.1f, пробоин %d, глубина %.1f, чужих судов рядом %s" % [v.parts.size(), v.water, Hole._survey(v).size(), Seaway.depth(v.global_position), G.game.vehicles.get_children().filter(func(o: Node) -> bool: return o != v and (o as Vehicle).global_position.distance_to(v.global_position) < 200.0).map(func(o: Vehicle) -> String: return "%s в %.0f м" % [o.folk, o.global_position.distance_to(v.global_position)])])
	t.ok(v.global_basis.y.y > 0.95 and v.water < v._room * 0.03, "после залпа ровно и сухо: %.3f" % v.global_basis.y.y)


func _fire(v: Vehicle) -> int:
	var m := Mate.new()
	m.s = G.folk.crew
	m.ship = v
	return m.fire_all()


## Шторм: открытых люков нет, верхом не черпает, на борт не ложится.
func _storm(t: Node, v: Vehicle) -> void:
	for p in Battery.ports(v):
		p.data.open = false
	G.sky.set_weather("storm", 9.0)
	G.sky.wind = 1.0
	var lean := 1.0
	Engine.time_scale = 2.0
	for i in 60:
		await t.sec(1.0)
		lean = minf(lean, v.global_basis.y.y)
	Engine.time_scale = 1.0
	t.ok(lean > 0.80 and v.water < v._room * 0.06, "шторм: крен до %.0f°, воды %.1f из %.0f" % [rad_to_deg(acos(lean)), v.water, v._room])
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.2


func _saved(t: Node, v: Vehicle) -> void:
	var t0 := Time.get_ticks_msec()
	var d: Dictionary = JSON.parse_string(JSON.stringify(v.save()))
	var n: int = G.game.vehicles.get_child_count()
	Vehicle.restore(d)
	t.ok(G.game.vehicles.get_child_count() == n + 1, "запись открылась за %d мс" % (Time.get_ticks_msec() - t0))
	var c: Vehicle = G.game.vehicles.get_child(n)
	t.ok(c.parts.size() == v.parts.size(), "деталей после записи %d из %d" % [c.parts.size(), v.parts.size()])
	c.lost = true
	c.queue_free()


## Заказ отряда одной кнопкой: сперва цена и время расчёта, потом корпус целиком.
func _ordered(t: Node, n: String) -> void:
	var P := G.player
	P.set_physics_process(true)
	var y: Shipyard = await S._hull(t, 0.0, ["ribs", "skin", "beams", "ballast", "hold", "deck", "hatch", "aft", "fore", "cabin", "gallery", "rail", "ports", "guns", "masts", "sprit", "helm", "figure", "lamps", "pump", "galley"], n)
	for st: String in y.o.on:
		if y.left(st) > 0:
			t.ok(false, "%s: этап %s не доделан, осталось %d" % [n, st, y.left(st)])
	y.now = false
	y.replan()
	var worst := 0
	var was := Time.get_ticks_usec()
	var began := was
	while y._job and Time.get_ticks_usec() - began < 60000000:
		await t.get_tree().process_frame
		var now := Time.get_ticks_usec()
		worst = maxi(worst, now - was)
		was = now
	print("   пересчёт заказа ", (Time.get_ticks_usec() - began) / 1000, " мс, худший кадр ", worst / 1000)
	var sh := y.ship()
	var ports_ := sh.skins.filter(func(p: Build.Piece) -> bool: return p.data.form == "port" and not p.data.has("pane"))
	t.ok(sh.skins.size() > 500 and float(Yard.gaps(sh)[-1]) > 0.985, "%s: обшивка целая, закрыто %.3f борта, портов %d" % [n, float(Yard.gaps(sh)[-1]), ports_.size()])
	var t1 := Time.get_ticks_msec()
	var v: Vehicle = Y.lift(y.keel())
	print("   снято со стапеля за ", Time.get_ticks_msec() - t1, " мс, деталей ", v.parts.size())
	v.freeze = true
	var sea := _deep()
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 14, 34)
	await t.sec(5.0)
	v.global_transform = Transform3D(Basis(Vector3.UP, v.global_rotation.y), sea)
	for p: Build.Piece in v.parts:
		if p.data.get("form", "") == "keel":
			v.global_position.y -= p.xf.origin.y + 2.0
	v.freeze = false
	await t.sec(14.0)
	_afloat(t, v, n + " по заказу")
	v.lost = true
	v.queue_free()
	y.o = {}
	y.s.mates.clear()
	await t.sec(0.5)
