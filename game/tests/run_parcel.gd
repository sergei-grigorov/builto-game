extends RefCounted
## Доставка покупок из лавки. Буквы: o - команда сошла и идёт за игроком, а тюк у борта: заносят свои; a - упаковка, цена, предупреждения; q - судно у причала, новый тюк; b - в свою бочку;
## r - судно на рейде; g - судно ушло; c - в лагерь тюком, бочонком и сундуком; k - лагерь сняли; s - запись посреди дороги; j - острог.

var T: Node
var Y: RefCounted
var R: RefCounted
var O: RefCounted
var P: Player
var K: Parcel


func run(t: Node, seed_v: int) -> void:
	T = t
	Y = load("res://tests/run_yard.gd").new()
	R = load("res://tests/run_freight.gd").new()
	O = load("res://tests/run_orders.gd").new()
	await t.begin(seed_v)
	R.T = t
	R.Y = Y
	R.F = G.folk.freight
	P = G.player
	K = G.folk.parcel
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.3
	G.sky.time = 3.36
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "aqobgcksrj"
	if only.contains("a"):
		_sums()
	if only.contains("q") or only.contains("o") or only.contains("b") or only.contains("g"):
		var w: Dictionary = await R._city()
		if not w.is_empty():
			var s: Vehicle = await R._berth(w, "ketch")
			if s:
				if only.contains("q"):
					await _quay(w, s)
				if only.contains("o"):
					await _own(w, s)
				if only.contains("b"):
					await _box(w, s)
				if only.contains("g"):
					await _left(w, s)
				if is_instance_valid(s):
					s.lost = true
					s.queue_free()
	if only.contains("c") or only.contains("k") or only.contains("s") or only.contains("j"):
		await _camp(only)
	if only.contains("r"):
		await _road()


## Сколько лежит на складе и на прилавках: вернуть могут на прилавок той лавки, где брали.
func _on_sale(v: Dictionary, id: String) -> int:
	var n := Market.have(v, id)
	for q: Dictionary in v.get("shops", []):
		if q.get("shelf") is Dictionary:
			n += int((q.shelf as Dictionary).get(id, 0))
	return n


func _goods() -> Array:
	return [{"id": "bread", "n": 6}, {"id": "rope", "n": 4}]


func _shop(v: Dictionary) -> Dictionary:
	# В трёх шагах от склада, на твёрдом: в порту с одной стороны от него вода.
	var at := Beach.store(v)
	if v.has("port"):
		# На мостовой, лицом к городу: у самого склада узкий карниз над водой, лавок там не бывает.
		var px := G.arr_xf(v.port.xf)
		at = px * Vector3((px.affine_inverse() * at).x + 1.0, 0.05, 3.0)
	for k in 8 if not v.has("port") else 0:
		var p := Beach.store(v) + Vector3(cos(k * PI / 4.0), 0, sin(k * PI / 4.0)) * 3.0
		var h := G.ray(p + Vector3(0, 1.2, 0), p - Vector3(0, 1.5, 0), G.LAYER_BUILD | G.LAYER_TERRAIN)
		if not h.is_empty() and (G.world.water_level(p.x, p.z) < -900.0 or (h.position as Vector3).y > G.world.water_level(p.x, p.z) + 0.2):
			at = h.position
			break
	return {"k": "goods", "size": 1, "at": at, "yaw": 0.0, "n": 0}


func _sums() -> void:
	var one := Parcel._split(_goods(), "bale")
	T.ok(one.size() == 1 and int(one[0][0].n) == 6, "мелочь - в один тюк")
	var many := Parcel._split([{"id": "stone", "n": 60}], "bale")
	var sum := 0
	var worst := 0.0
	for l: Array in many:
		var kg := 0.0
		for q: Dictionary in l:
			sum += int(q.n)
			kg += Items.weight(q)
		worst = maxf(worst, kg)
	T.ok(many.size() > 1 and sum == 60 and worst <= float(Parcel.CAP.bale) + 0.1, "много - в %d тюков, ничего не пропало, тяжелейший %.0f кг" % [many.size(), worst])
	var v: Dictionary = G.folk.around(P.global_position, 3)[0]
	var at := {"p": v.fire + Vector3(120, 0, 0)}
	var f := ["bale", "barrel", "chest"].map(func(k: String) -> int: return Parcel.fee(v, _goods(), at, k))
	T.ok(f[0] < f[1] and f[1] < f[2], "упаковка влияет на цену: тюк %d, бочонок %d, сундук %d" % f)
	T.ok(Parcel.fee(v, _goods(), {"p": v.fire + Vector3(600, 0, 0)}, "bale") > f[0], "дальше - дороже")
	T.ok(Parcel.send(v, {}, [{"id": "boulder", "n": 1}], at) != "", "валун не упаковать")
	T.ok(Parcel.send(v, {}, _goods(), {"p": v.fire + Vector3(4000, 0, 0)}) != "", "за тридевять земель не понесут")
	T.ok(K.list.is_empty(), "отказ следов не оставляет")


## Ждать доставки и записывать, где тюк побывал. jump - самый длинный скачок по земле за шаг, м.
func _watch(limit: int, stop := Callable(), s: Vehicle = null) -> Dictionary:
	var seen := {"jump": 0.0, "чужих": 0}
	Engine.time_scale = 3.0
	var was := {}
	var clock := G.sky.time
	var beasts := {}
	for i in limit:
		await T.sec(0.5)
		# Меряем доставку, а не оборону: пока рядом зверь, прячется и стоит вся деревня. Хищников уводим.
		for b: Creature in G.fauna.list.filter(func(q: Creature) -> bool: return Defend.wild(q)):
			beasts[b.kind] = int(beasts.get(b.kind, 0)) + 1
			G.fauna.list.erase(b)
			b.queue_free()
		var gone := maxf(1.5, (G.sky.time - clock) * Sky3D.DAY)  # машина занята - шаг выходит длиннее
		clock = G.sky.time
		if G.sky.hour() > 18.5 or G.sky.hour() < 7.0:
			G.sky.time = floorf(G.sky.time + 0.3) + 0.33
			K._last = G.sky.time
			for o in G.folk.freight.orders:
				o.last = G.sky.time
		if s and not _strangers(s).is_empty():
			seen["чужих"] = int(seen["чужих"]) + 1
			if int(seen["чужих"]) < 4:
				for q: Person in _strangers(s):
					print("      чужой на борту: %s, %s, шаги %s, " % [q.pname, q.state, q._steps.map(func(x: Dictionary) -> String: return str(x.get("do", "")))], q.brain, " ", q.brain.get_script().get_global_name() if q.brain else "-", " в осях судна ", s.global_transform.affine_inverse() * q.global_position, " гость ", q.has_meta("guest"), " до игрока ", snappedf(q.global_position.distance_to(P.global_position), 0.1), " земля ", G.terrain.loaded(q.global_position), " глубина ", snappedf(G.water.level(q.global_position) - q.global_position.y, 0.01), " плывёт ", q._afloat, " дальний ", q._afar, " начал ", q._on, " осталось ", snappedf(q._left, 0.1), " ждёт пола ", q.hover, " падает ", q._drop_v, " говорит ", q._talk, " тревога ", q.alarm, " дорожка ", q._way.size(), " цель ", q._steps[0].go if not q._steps.is_empty() else Vector3.INF, " ведут ", q._steps[0].has("ride") if not q._steps.is_empty() else false)
		for p: Dictionary in K.list:
			var k: String = p.st
			if k == "ship":
				var l := G.folk.freight.lot_of(int(p.id))
				k = "ship:" + str(l.get("at", "-")) + ("+" if l.get("held", false) else "") + ("~" if l.has("sling") else "")
			elif k == "road":
				k = "road+" if p.held else "road"
				if was.has(p.id) and p.held:
					var d := G.flat(was[p.id]).distance_to(G.flat(G.vec(p.pos)))
					if d > 4.0:
						print("      шаг %.1f м за %.1f с, точка %d" % [d, gone, int(p.i)])
					seen.jump = maxf(seen.jump, d / gone * 1.5)
			was[p.id] = G.vec(p.pos)
			seen[k] = int(seen.get(k, 0)) + 1
			if p.back:
				seen.back = true
		if i % 96 == 95:
			for o: Freight.Order in G.folk.freight.orders:
				print("        наряд: на берегу есть кому ", o.land, " нехватка ", o.short, " лодок ", o.ferries.size(), " час %.1f" % G.sky.hour(), " работают ", Freight.working(), " живёт ", G.folk._live.has(o.v.id), " свободных ", Freight.idlers(o.v).size(), " жителей ", o.v.pop, " люди ", G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).village == o.v).map(func(q: Person) -> String: return "%s %s %s" % [q.role, q.state, q._steps[0].do if not q._steps.is_empty() else ""]))
		if i % 24 == 0:
			for id: int in G.folk.freight._jobs:
				var j: Dictionary = G.folk.freight._jobs[id]
				if is_instance_valid(j.q):
					print("        несёт ", j.q.pname, " ", j.kind, " где ", j.q.global_position.snappedf(0.1), " шаги ", j.q._steps.map(func(x: Dictionary) -> Array: return [x.do, x.go.snappedf(0.1), x.carry]))
			print("      ", K.list.map(func(p: Dictionary) -> String: return "%s %.2f %s" % [p.st, float(p.k), G.folk.freight.lot_of(int(p.id)).get("at", "")]), " минут ", K.list.map(func(p: Dictionary) -> int: return K.eta(p)), " людей ", G.folk.freight._jobs.size())
			for p: Dictionary in K.list:
				var q: Variant = K._r(p).get("q")
				if p.st == "tie" and float(p.k) < 0.05 and is_instance_valid(q):
					print("        вяжет ", (q as Person).pname, " ", (q as Person).state, " до тюка ", snappedf((q as Person).global_position.distance_to(G.vec(p.shop)), 0.1), " где ", (q as Person).global_position.snappedf(0.1), " тюк ", G.vec(p.shop).snappedf(0.1), " шаги ", (q as Person)._steps.map(func(x: Dictionary) -> Array: return [x.do, x.go, x.get("wait", 0)]), " ждёт ", snappedf((q as Person)._left, 0.1), " не дошли ", K._r(p).get("vain", 0))
		if K.list.is_empty() or stop.is_valid() and stop.call():
			break
	Engine.time_scale = 1.0
	print("      видели: ", seen, ", хищников увели ", beasts)
	return seen


## Чужие на борту: кто стоит внутри корпуса и не из команды.
func _strangers(s: Vehicle) -> Array:
	if not is_instance_valid(s):
		return []
	var inv := s.global_transform.affine_inverse()
	var low := float(Freight.hatch_of(s).deck.y) - 2.4
	return G.folk.people.filter(func(q: Variant) -> bool:
		if not is_instance_valid(q) or (q as Person).brain is Mate:
			return false
		var own := (q as Person).craft()
		if own != null and not own is Vehicle and own.is_inside_tree() and Boarding.holds(own, q.global_position):
			return false  # сидит в своей шлюпке, а она у борта вплотную
		var o := inv * (q as Person).global_position
		return absf(o.x) < s._wide * 0.5 - 0.15 and absf(o.z) < s._len * 0.42 and o.y > low)


## Команда на судне: столько человек, один у руля.
func _man(w: Dictionary, s: Vehicle, n: int) -> void:
	var c := G.folk.crew
	c.vessel = s
	c._vessel_at = s.global_position
	c.ashore = false
	c.mates.clear()
	O._hire(c, w, n)
	for i in n:
		c.set_role(c.mates[i], ["helm", "sail", "sail", "carp", "cook"][i % 5], s)


func _unman() -> void:
	var c := G.folk.crew
	for m: Dictionary in c.mates:
		var q := c.person(m)
		if q:
			G.folk.people.erase(q)
			q.queue_free()
	c.mates.clear()
	c.vessel = null


## Личная тара игрока на судне.
func _mine(s: Vehicle) -> Array:
	return s.parts.filter(func(p: Build.Piece) -> bool: return p.fix == "lashed" and p.data.has("st") and Ration.his(p.data.st))


func _quay(w: Dictionary, s: Vehicle) -> void:
	w.stock = {"rope": 10}
	var kg := Hold.count(s, "bread")
	var list := Parcel.places(w)
	print("    куда: ", list.map(func(q: Dictionary) -> Array: return [q.n, q.why]))
	T.ok(list.any(func(q: Dictionary) -> bool: return q.to is Vehicle and q.to == s and q.why == ""), "судно у причала - в списке мест")
	var bad := Parcel.send(w, _shop(w), _goods(), s)
	T.ok(bad == "", "заказ принят: %s" % bad)
	await T.put(G.vec(K.list[0].shop) + Vector3(3.5, 1.0, 1.5))
	# На судне никого: посыльный кладёт у сходен и уходит, груз ждёт.
	var id := int(K.list[0].id)
	var seen := await _watch(500, func() -> bool: return G.folk.freight.lot_of(id).get("at", "") == "side", s)
	T.ok(seen.has("tie") and seen.has("ship:store"), "увязали у лавки")
	T.ok(seen.has("ship:store+"), "несли на причал")
	T.ok(seen.has("ship:side"), "положили на причале у борта")
	await _watch(40, Callable(), s)
	var l := G.folk.freight.lot_of(id)
	T.ok(l.get("at", "") == "side" and _mine(s).is_empty(), "без команды груз ждёт у борта: %s" % l.get("at", "-"))
	var lay := G.vec(l.pos)
	var under := G.ray(lay + Vector3(0, 0.3, 0), lay - Vector3(0, 0.6, 0), G.LAYER_BUILD | G.LAYER_TERRAIN)
	var sea := G.world.water_level(lay.x, lay.z)
	T.ok(absf((s.global_transform.affine_inverse() * lay).x) > s._wide * 0.5 - 0.2 and not under.is_empty() and absf((under.position as Vector3).y - lay.y) < 0.35 and (sea < -900.0 or lay.y > sea + 0.1), "лежит на причале, не в воде: %s, настил %s, вода %.2f" % [lay.snappedf(0.01), under.get("position", "-"), sea])
	# Пришла команда - принимает сама.
	_man(w, s, 4)
	await T.sec(1.0)
	var more := await _watch(500, Callable(), s)
	T.ok(int(seen["чужих"]) + int(more["чужих"]) == 0, "ни один чужой не ступил на борт")
	T.ok(more.has("ship:side~") or more.has("ship:side+"), "свои подняли на верёвке или приняли по сходням")
	var got := _mine(s)
	T.ok(got.size() == 1, "на судне один личный тюк: %d" % got.size())
	if got.is_empty():
		return
	var p: Build.Piece = got[0]
	var y := float(Freight.hatch_of(s).deck.y)
	T.ok(absf(p.xf.origin.y - p.size.y * 0.5 - y) < 0.45, "стоит на палубе, а не в трюме: %.2f, палуба %.2f" % [p.xf.origin.y - p.size.y * 0.5, y])
	T.ok(int(p.data.st.load[0].n) == 6 and int(p.data.st.load[1].n) == 4 and Ration.title(p.data.st) == Lang.t("Твой тюк"), "внутри всё купленное, подпись «%s»" % Ration.title(p.data.st))
	T.ok(int(p.data.ropes) > 0, "привязан верёвкой")
	T.ok(Hold.count(s, "bread") == kg, "команда из него не берёт")


func _own(w: Dictionary, s: Vehicle) -> void:
	_unman()
	_man(w, s, 5)
	var c := G.folk.crew
	var had := _mine(s).size()
	var bad := Parcel.send(w, _shop(w), _goods(), s)
	T.ok(bad == "", "заказ принят: %s" % bad)
	if bad != "":
		return
	var id := int(K.list[0].id)
	await T.put(G.vec(K.list[0].shop) + Vector3(3.5, 1.0, 1.5))
	await _watch(500, func() -> bool: return not G.folk.freight.lot_of(id).is_empty(), s)
	var o := G.folk.freight.of_ship(s)
	T.ok(o != null, "груз отдан грузчикам")
	if o == null:
		return
	# Между ста десятью и ста девяноста метрами погрузка ещё на глазах, а тел команды уже нет.
	var far := s.global_position + ((w.fire as Vector3 - s.global_position) * Vector3(1, 0, 1)).normalized() * 145.0
	await T.put(Vector3(far.x, G.world.top(far.x, far.z) + 1.0, far.z))
	await T.sec(4.0)
	T.ok(G.folk.freight.crewed(o), "игрок в %.0f м: команда на судне есть, хоть её и не видно, живых %d, на глазах %s" % [s.global_position.distance_to(P.global_position), c.mates.filter(func(m: Dictionary) -> bool: return c.person(m) != null).size(), o.sea])
	await T.put(Freight.bank_near(w, s.global_position) + Vector3(0, 1.2, 0))
	await T.sec(4.0)
	print("    ", c._go_ashore())
	await T.till(func() -> bool: return c.mates.all(func(m: Dictionary) -> bool: return m.get("watch", false) or c.person(m) != null and not c._aboard(c.person(m))), 60.0)
	for m: Dictionary in c.mates:
		m.job = "follow"
	var seen := await _watch(700, Callable(), s)
	T.ok(seen.has("ship:side+"), "тюк взяли с причала руками")
	T.ok(K.list.is_empty() and _mine(s).size() == had + 1, "занесли на палубу: было %d, стало %d" % [had, _mine(s).size()])
	await T.sec(25.0)
	var off := c.mates.filter(func(m: Dictionary) -> bool: return not m.get("watch", false)).map(func(m: Dictionary) -> float: return snappedf(c.person(m).global_position.distance_to(P.global_position), 0.1) if c.person(m) else -1.0)
	T.ok(c.mates.all(func(m: Dictionary) -> bool: return m.job == "follow") and off.all(func(d: float) -> bool: return d >= 0.0 and d < 25.0), "и вернулись к игроку: %s" % [off])
	c.ashore = false
	_unman()


func _box(w: Dictionary, s: Vehicle) -> void:
	var size := Cargo.size("keg")
	var at := K._seat(s, null, [])
	s.attach("lashed", s.global_transform * Transform3D(Basis.IDENTITY, at + Vector3(0, size.y * 0.5, 0)), size, {"st": {"id": "keg", "n": 1, "own": "me", "load": []}, "ropes": 1})
	var mine := _mine(s).size()
	var box := Parcel.boxes(s).filter(func(b: Dictionary) -> bool: return b.st.id == "keg")
	T.ok(box.size() == 1, "свою бочку видно в списке: %s" % ", ".join(Parcel.places(w).map(func(q: Dictionary) -> String: return q.n)))
	var bad := Parcel.send(w, _shop(w), _goods(), {"ship": s, "box": box[0].at})
	T.ok(bad == "", "в свою бочку: %s" % bad)
	if G.folk.crew.mates.is_empty():
		_man(w, s, 4)
	var seen := await _watch(500, Callable(), s)
	T.ok(int(seen["чужих"]) == 0, "чужих на борту не было")
	var st: Dictionary = Parcel.boxes(s).filter(func(b: Dictionary) -> bool: return b.st.id == "keg")[0].st
	T.ok((st.load as Array).size() == 2 and int(st.load[0].n) == 6, "покупки в бочке: %s" % Cargo.note(st))
	T.ok(_mine(s).size() == mine, "лишнего тюка не осталось")


func _left(w: Dictionary, s: Vehicle) -> void:
	w.stock = {"bread": 0, "rope": 1}
	_unman()
	var kg := Hold.count(s, "bread")  # в своей бочке может лежать прошлая покупка
	T.ok(Parcel.send(w, _shop(w), _goods(), s) == "", "ещё заказ")
	await _watch(400, func() -> bool: return G.folk.freight.lot_of(int(K.list[0].id)).get("at", "") == "side")
	var c := G.folk.crew
	_man(w, s, 3)
	var first := c.command("go")
	T.ok(first.contains("пропад") and s.moored, "отплываешь - переспросят: %s" % first)
	T.ok(not c.command("go").contains("пропад"), "приказал ещё раз - уходят")
	c.go = false
	s.moored = true
	var far := s.global_position + (s.global_position - Freight.gate(w)).normalized() * 190.0
	s.global_position = far
	s.reset_physics_interpolation()
	await T.sec(1.0)
	T.ok(K.list.is_empty() or str(K.list[0].why) != "", "отошло на 190 м - заказ пропал: %s" % (K.list[0].why if not K.list.is_empty() else "-"))
	await _watch(400)
	T.ok(K.list.is_empty() and Market.have(w, "bread") >= 6 and Market.have(w, "rope") >= 5, "товар унесли обратно в лавку: хлеба %d, верёвок %d" % [Market.have(w, "bread"), Market.have(w, "rope")])
	T.ok(Hold.count(s, "bread") == kg, "на судне его нет: хлеба %d, было %d" % [Hold.count(s, "bread"), kg])
	_unman()


func _camp(only: String) -> void:
	var v: Dictionary = {}
	for q: Dictionary in G.folk.around(P.global_position, 6):
		if v.is_empty() and q.born and not q.get("town", false) and int(q.pop) > 3:
			v = q
	await T.put(v.p + Vector3(6, 1.0, 6))
	G.sky.time = floorf(G.sky.time) + 1.36
	await T.sec(6.0)
	(v.queue as Array).clear()
	# Место в сотне шагов посуху.
	var at := Vector3.INF
	for i in 48:
		var q: Vector3 = v.fire + Vector3(cos(i * 0.6), 0, sin(i * 0.6)) * (70.0 + i)
		q.y = G.world.top(q.x, q.z)
		if at == Vector3.INF and G.world.water_level(q.x, q.z) < -900.0 and Parcel.road(v.fire, q).size() == 2 and absf(q.y - (v.fire as Vector3).y) < 6.0:
			at = q
	var s := G.folk.squad
	s.mates.clear()
	O._hire(s, v, 2)
	T.ok(s.make_camp(at) == "", "лагерь в %.0f м от деревни" % G.flat(at).distance_to(G.flat(v.fire)))
	at = Parcel.camp_at(s)
	if only.contains("c"):
		for pack: String in ["bale", "barrel", "chest"]:
			var bad := Parcel.send(v, _shop(v), _goods() if pack == "bale" else [{"id": "bread", "n": 40}, {"id": "stone", "n": 20}], {"camp": s}, pack)
			T.ok(bad == "", "в лагерь, %s: %s" % [pack, bad])
			var n := K.list.size()
			await T.put(G.vec(K.list[0].shop) + Vector3(4.0, 1.0, 2.0))
			var seen := await _watch(700, func() -> bool:
				# Идём следом за носильщиком.
				if not K.list.is_empty() and K.list[0].st == "road" and G.flat(G.vec(K.list[0].pos)).distance_to(G.flat(P.global_position)) > 24.0:
					var c := G.vec(K.list[0].pos) + Vector3(5, 0, 5)
					P.global_position = Vector3(c.x, G.world.top(c.x, c.z) + 1.0, c.z)
				return false)
			T.ok(K.list.is_empty() and seen.has("road+"), "несли по дороге, штук %d" % n)
			T.ok(float(seen.jump) < 5.0, "без скачков: самый длинный шаг за полторы секунды %.1f м" % seen.jump)
			if pack == "chest":
				var box := G.build.parts.values().filter(func(p: Build.Piece) -> bool: return p.item == "chest" and p.data.get("own", "") == "me" and G.flat(p.xf.origin).distance_to(G.flat(at)) < 9.0)
				T.ok(not box.is_empty() and not (box[0].data.items as Array).is_empty(), "сундук стоит в лагере, вещи внутри")
			else:
				var tare: String = Parcel.TARE[pack]
				var got := G.loose.get_children().filter(func(b: Node) -> bool: return b is LooseItem and (b as LooseItem).st.id == tare and Ration.his((b as LooseItem).st) and G.flat((b as LooseItem).global_position).distance_to(G.flat(at)) < 9.0)
				T.ok(not got.is_empty(), "%s стоит в лагере: %s" % [tare, Cargo.note((got[0] as LooseItem).st) if not got.is_empty() else "-"])
	if only.contains("s"):
		T.ok(Parcel.send(v, _shop(v), _goods(), {"camp": s}) == "", "заказ перед записью")
		await T.put(G.vec(K.list[0].shop) + Vector3(4.0, 1.0, 2.0))
		await _watch(300, func() -> bool: return K.list[0].held and int(K.list[0].i) >= 1 and G.flat(G.vec(K.list[0].pos)).distance_to(G.flat(G.vec(K.list[0].shop))) > 18.0)
		var pos := G.vec(K.list[0].pos)
		var d: Array = JSON.parse_string(JSON.stringify(K.save()))
		K.restore(d)
		await T.sec(0.6)
		T.ok(K.list.size() == 1 and G.flat(G.vec(K.list[0].pos)).distance_to(G.flat(pos)) < 4.0, "после загрузки тюк на том же месте дороги: %.1f м" % G.flat(G.vec(K.list[0].pos)).distance_to(G.flat(pos)))
		# Уходим далеко: дальше по счёту, на полпути возвращаемся.
		P.set_physics_process(false)
		P.global_position = pos + Vector3(0, 60, 0) + (pos - at).normalized() * 160.0
		await _watch(30)
		T.ok(K.list.is_empty() or G.flat(G.vec(K.list[0].pos)).distance_to(G.flat(at)) < G.flat(pos).distance_to(G.flat(at)) - 4.0, "без глаз тоже несут")
		await _watch(300)
		T.ok(K.list.is_empty(), "и донесли")
		await T.put(v.p + Vector3(6, 1.0, 6))
	if only.contains("k"):
		v.stock = {}
		var had := [_on_sale(v, "bread"), _on_sale(v, "rope")]
		T.ok(Parcel.send(v, _shop(v), _goods(), {"camp": s}) == "", "заказ, а лагерь снимают")
		await T.put(G.vec(K.list[0].shop) + Vector3(4.0, 1.0, 2.0))
		await _watch(300, func() -> bool: return K.list[0].held)
		T.ok(K.warn(null, s) != "" and K.warn(null, s) == "", "снять лагерь - переспросят один раз")
		s.strike_camp()
		var seen := await _watch(500)
		T.ok(K.list.is_empty() and seen.has("back"), "носильщик повернул назад")
		# Лавка за это время и сама печёт хлеб, и вьёт верёвку: товар не должен ни пропасть, ни удвоиться.
		var came := [_on_sale(v, "bread") - int(had[0]), _on_sale(v, "rope") - int(had[1])]
		T.ok(came[0] >= 6 and came[0] < 12 and came[1] >= 4 and came[1] < 8, "товар снова в лавке: хлеба прибыло %d, верёвки %d" % [_on_sale(v, "bread") - int(had[0]), _on_sale(v, "rope") - int(had[1])])
	if only.contains("j"):
		await T.till(func() -> bool: return G.folk.freight._jobs.is_empty(), 60.0)  # прошлый заказ ещё вносят в лавку
		v.stock = {}
		T.ok(Parcel.send(v, _shop(v), _goods(), {"p": at}) == "", "заказ к дому")
		G.folk.jail.on["v"] = v.id
		var why := K._void(K.list[0])
		G.folk.jail.on.erase("v")
		T.ok(why != "", "под стражей заказ пропадает: %s" % why)
		K._lose(K.list[0], why)
		await _watch(100)
		T.ok(K.list.is_empty() and Market.have(v, "bread") == 6, "развязали в лавке")


## Судно на рейде: тюк едет лодкой или плотом.
func _road() -> void:
	var v := {}
	var spot := {}
	for q: Dictionary in G.folk.around(P.global_position, 6):
		if not v.is_empty() or q.get("town", false) or q.style == "tent" or not G.folk._shore(q):
			continue
		G.folk.dockside._next[q.id] = 1e9
		var c: Dictionary = Shipwright.PLANS.sloop
		spot = G.folk.dockside.place(q, float(c.l), float(c.k), Dockside.DEEP.sloop, "r")
		if not spot.is_empty() and G.flat(G.vec(spot.at)).distance_to(G.flat(Freight.gate(q))) < 120.0 and not Harbor.fairway(G.vec(spot.at), Freight.gate(q), 0.5).is_empty():
			v = q
	T.ok(not v.is_empty(), "деревня у воды: %s" % v.get("name", "-"))
	if v.is_empty():
		return
	Ages.hurry(v)
	v.pop = 9
	v.rep = 20
	(v.queue as Array).clear()
	await T.put(v.p + Vector3(5, 1.0, 5))
	G.sky.time = floorf(G.sky.time) + 1.34
	await T.sec(8.0)
	G.folk._people(v)
	var s := Shipwright.spawn("sloop", Dockside._pose(spot, "sloop"), 3)
	s.moored = true
	await T.put(Freight.bank_near(v, s.global_position) + Vector3(0, 1.2, 0))
	await T.sec(6.0)
	T.ok(Freight.berth(v, s).is_empty(), "судно на рейде")
	# Подогнали к другому берегу реки: он ближе, но туда с ношей не ходят.
	var a := Freight.gate(v)
	var d := ((s.global_position - a) * Vector3(1, 0, 1)).normalized()
	for i in range(10, 60):
		var o := a + d * i
		if G.world.water_level(o.x, o.z) < -900.0 or G.world.top(o.x, o.z) > G.world.water_level(o.x, o.z) + 0.2:
			T.ok(not Freight._our_bank(v, o), "за рекой - не наш берег: %.0f м" % i)
			break
	T.ok(Parcel.fee(v, _goods(), s) > int(Folk.price("bale")), "лодкой дороже: %d" % Parcel.fee(v, _goods(), s))
	var no := Parcel.send(v, _shop(v), _goods(), s)
	if no != "":
		var g := Freight.gate(v)
		print("    рейд ", spot, " судно ", s.global_position, " ворота ", g, " порт ", v.has("port"), " до ворот ", G.flat(g).distance_to(G.flat(s.global_position)))
		for k in 25:
			var p := s.global_position.lerp(g, k / 24.0)
			print("      ", k, " ур ", snappedf(G.world.water_level(p.x, p.z), 0.01), " дно ", snappedf(G.world.height(p.x, p.z), 0.01), " верх ", snappedf(G.world.top(p.x, p.z), 0.01))
	T.ok(no == "", "заказ на рейд: %s" % no)
	var dry := await _watch(160, Callable(), s)
	T.ok(not dry.has("ship:boat") and not K.list.is_empty(), "на судне никого - лодку зря не гоняют")
	_man(v, s, 4)
	await T.sec(1.0)
	var seen := await _watch(900, Callable(), s)
	T.ok(seen.has("ship:boat") or seen.has("ship:boat~"), "ехал в лодке")
	T.ok(int(dry["чужих"]) + int(seen["чужих"]) == 0, "гребцы на борт не поднимались")
	T.ok(_mine(s).size() == 1, "тюк на палубе")
	s.lost = true
	s.queue_free()
