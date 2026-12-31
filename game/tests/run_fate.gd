extends RefCounted
## Судьба поселений: потолки, упадок и ветшание, новые жильцы, стройка на глазах, стройка по нужде.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.40
	var P := G.player
	var F := G.folk
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "rdnbws"
	if only.contains("r"):
		# Потолки по двум сотням мест.
		var all := F.around(P.global_position, 10)
		all = all.filter(func(v: Dictionary) -> bool: return not v.get("wild", false)).slice(0, 200)
		var n := [0, 0, 0, 0]
		var deep := [0, 0, 0, 0]
		var old := 0
		var fall := 0
		for v in all:
			var r := Fate.birth(v)
			n[r] += 1
			if v.get("shore") != null and Harbor.water(v, 14.0) > 1.8:
				deep[r] += 1
			var d := Fate.doom(v)
			old += int(d < 0.0)
			fall += int(d > 0.0 and d < 1e8)
		print("    мест %d: хуторов %d, деревень %d, городов %d, портовых %d; у глубокой воды %s; брошено до игрока %d, опустеют потом %d" % [all.size(), n[0], n[1], n[2], n[3], deep, old, fall])
		t.ok(n[0] > n[1] and n[1] > n[2] and n[2] > 0 and n[3] > 0 and n[0] + n[1] > (n[2] + n[3]) * 5, "хутора чаще деревень, деревни чаще сёл, городов меньше всего")
		# Хутора до игрока не бросают, см. Fate.doom: доля заброшенных - от деревень и сёл.
		var big: int = all.size() - n[0]
		t.ok(old > 0 and old < big * 0.3 and fall > all.size() * 0.08 and fall < all.size() * 0.35, "пустеет меньшая часть")
		var h: Dictionary = all.filter(func(v: Dictionary) -> bool: return Fate.birth(v) == 0)[0]
		var c0 := Fate.cap(h)
		h.rep = 20
		var c1 := Fate.cap(h)
		h.rep = 90
		var c2 := Fate.cap(h)
		h.rep = -30
		t.ok(c0 < 12 and c1 > c0 and c1 < 24 and c2 > c1 and Fate.cap(h) == c2, "помощь поднимает потолок: %d -> %d -> %d" % [c0, c1, c2])
		h.rep = 0
	if only.contains("q") or only.contains("m") or only.contains("t"):
		await _town(t, Y, only)
		return
	var v: Dictionary = {}
	for q in F.around(P.global_position, 3):
		if q.style in ["wood", "stone"] and v.is_empty() and Fate.doom(q) > 100.0:
			v = q
	v.rank = 2
	F.era = {"brick": true, "iron": true, "tiles": true}
	G.sky.time = 24.40
	Ages.hurry(v)
	print("    ", v.name, " построек ", v.done.size(), " людей ", v.pop)
	if only.contains("b"):
		# Треть мест застают посреди стройки.
		var got := 0
		var some := 0
		var late := 0
		var last: Dictionary = {}
		for q in F.around(P.global_position, 4).slice(1, 16):
			if q.id == v.id or q.get("wild", false):
				continue
			q.rank = 2
			# Дома чертит рабочий поток: ждём по часам, а не по числу попыток.
			var end := Time.get_ticks_msec() + 40000
			while Ages.pending(q) and Time.get_ticks_msec() < end:
				for i in 20:
					if Ages.pending(q):
						Ages.work(q, 10)
				await t.get_tree().process_frame
			some += 1
			print("      %s: жребий %d (до 36), построек %d из %d, тесно %s, пустеет %s, последняя %s, осталось деталей %d, уклад %s" % [q.name, absi(hash([q.id, int(G.sky.time / 2.0)])) % 100, Ages.count(q), Ages.limit(q), q.has("tight"), Fate.holds(q), q.done[-1] if not (q.done as Array).is_empty() else "-", (q.queue as Array).size(), "улицы" if q.has("hist") else "двор"])
			if Ages.pending(q):
				late += 1
			if not (q.queue as Array).is_empty():
				got += 1
				if last.is_empty() and q.done[-1] in ["house", "rich", "barrack", "tall", "manor", "hall"]:
					last = q
		if late > 0:
			print("    не доехали за срок: ", late)
		t.ok(got > 0 and got < some, "посреди стройки %d из %d" % [got, some])
		if not last.is_empty():
			var full: int = (last.plan as Array).size()
			var left: int = (last.queue as Array).size()
			t.ok(left > full * 0.15 and left < full * 0.85, "%s: сделано %d из %d" % [last.done[-1], full - left, full])
			await t.put(last.p + Vector3(9, 1.0, 9))
			await t.sec(9.0)
			t.ok(not (last.queue as Array).is_empty() and last.stage == "build", "при входе не достроили разом: осталось %d" % (last.queue as Array).size())
			await Y._look(t, G.vec(last.plots[-1]) + Vector3(0, 1.4, 0), (G.vec(last.plots[-1]) - last.p).normalized() * -9.0 + Vector3(4, 4.5, 0), "ft_build")
			var was: int = (last.queue as Array).size()
			(last.crew as Crew).pile = 26.0
			# В дождь артель не работает: ждём ясного утра.
			G.sky.set_weather("clear", 9.0)
			G.sky.rain = 0.0
			G.sky.time = floorf(G.sky.time) + 0.40
			for q in F.people:
				if is_instance_valid(q) and q.village == last and q.role in ["builder", "smith", "hunter"]:
					q._drop_steps()
			for i in 60:
				await t.sec(1.0)
				if (last.queue as Array).size() < was - 1:
					break
			print("    куча %.1f, стадия «%s», на первую деталь %.2f; люди: " % [(last.crew as Crew).pile, last.stage, Crew.cost(last.queue[0])], F.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and q.village == last).map(func(q: Person) -> String: return "%s/%s/%s/%d" % [q.role, q.state, q._steps[0].do if not q._steps.is_empty() else "-", int(q._t)]))
			t.ok((last.queue as Array).size() < left, "артель кладёт дальше: %d -> %d" % [left, (last.queue as Array).size()])
	if only.contains("w"):
		# Нужда: тесно - барак, судов много - мостки.
		(v.queue as Array).clear()
		v.pop = F.homes(v) * 3 + 2
		v.erase("want")
		Fate.press(v)
		print("    людей ", v.pop, " домов ", F.homes(v), " сверх плана ", v.get("over", 0), " построек ", v.done.size(), " ebb ", v.get("ebb", {}), " empty ", v.get("empty", 0))
		t.ok(v.get("want", "") in ["barrack", "loft"], "тесно: %s" % v.get("want", ""))
		var w: String = v.want
		t.ok(F._next_kind(v) == w and not v.has("want"), "очередь вняла нужде")
		for q in F.around(P.global_position, 4):
			if F._shore(q) and not q.get("wild", false) and not Fate.holds(q):
				Ages.hurry(q)
				if not (q.done as Array).has("pier"):
					q.done.append("pier")
					q.plots.append(q.plots[0])
				q.pop = 4
				q.kids = []
				q.erase("want")
				q.traffic = 9.0
				Fate.press(q)
				t.ok(q.get("want", "") in ["wharf", "store"], "наплыв судов: %s" % q.get("want", ""))
				break
	if only.contains("d"):
		await t.put(v.p + Vector3(8, 1.0, 8))
		await t.sec(8.0)
		v.seen = true
		(v.queue as Array).clear()
		v.pop = 9
		var bands: int = F.exodus.bands.size()
		Fate.wane(v, "trade")
		t.ok(v.has("ebb") and not Ages.room(v), "начали уезжать, стройка стоит")
		v.ebb.t = G.sky.time - float(v.ebb.span) * 0.5
		Fate.live(v)
		await t.sec(1.0)
		t.ok(int(v.pop) < 6 and F.exodus.bands.size() > bands and F.exodus.bands[-1].has("why"), "ушла ватага, осталось %d: %s" % [int(v.pop), F.exodus.bands[-1].get("why", "")])
		v.ebb.t = G.sky.time - float(v.ebb.span) - 0.1
		Fate.live(v)
		await t.sec(1.5)
		t.ok(v.has("empty") and int(v.pop) == 0 and F.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and q.village == v and q.brain == null).is_empty(), "пусто")
		t.ok(F.at(P.global_position, 70.0).is_empty() and not F.at(P.global_position, 70.0, true).is_empty() and Regard._look() == [str(v.name) + Lang.t(", брошено")], "место ничьё: %s" % str(Regard._look()))
		var stages := []
		for age: float in [3.0, 8.0, 24.0]:
			v.empty = G.sky.time - age
			v.rot_at = -99.0
			var k := 0
			while Fate.rotting(v) and k < 4000:
				Fate.rot(v, 200)
				k += 1
			await t.sec(2.0)
			var near := 0
			for i in v.plots.size():
				if v.done[i] in ["house", "rich"]:
					near += Fate._rest_of(G.vec(v.plots[i]), v.done[i]).size()
			stages.append(near)
			if age == 8.0:
				await Y._look(t, G.vec(v.plots[2]) + Vector3(0, 1.4, 0), (G.vec(v.plots[2]) - v.p).normalized() * -11.0 + Vector3(5, 5.0, 0), "ft_roof")
		print("    деталей в домах по дням 3, 8, 24: ", stages, " отвалилось из ", v.rot, " развалин ", v.ruin.size())
		t.ok(stages[0] > stages[1] and stages[1] > stages[2] and stages[2] > 0, "ветшает по порядку")
		await Y._look(t, v.p + Vector3(0, 1.0, 0), Vector3(17, 9.0, 17), "ft_ruin")
		var fell: int = G.loose.get_child_count()
		P.global_position = v.p + Vector3(0, 1.0, 3.0)
		F.fate._crumble(v)
		await t.sec(0.5)
		t.ok(G.loose.get_child_count() >= fell, "на глазах отвалилось")
		var kept := JSON.stringify(v.duplicate().merged({"crew": 0, "p": 0, "fire": 0, "queue": 0}, true)).length()
		t.ok(kept < 400000, "в сохранении %d КБ" % (kept / 1024))
	if only.contains("n"):
		if not v.has("empty"):
			return
		var from := Fate.donor(v)
		print("    новосёлы из ", from.get("name", "-"))
		from = from if not from.is_empty() else F.around(v.p, 3)[1]
		var men := [{"village": from.id, "index": 801, "name": Person.name_of(from, 801), "role": "", "at": G.arr(v.p)}, {"village": from.id, "index": 802, "name": Person.name_of(from, 802), "role": "", "at": G.arr(v.p)}, {"village": from.id, "index": 803, "name": Person.name_of(from, 803), "role": "", "at": G.arr(v.p)}]
		G.sky.time = floorf(G.sky.time) + 1.36
		var r0: int = v.ruin.size()
		# Свои новосёлы могли уже выйти: считаем только тех, кого привели сами.
		v.called = G.sky.time
		for o in F.exodus.bands.duplicate():
			if str(o.get("to", "")) == str(v.id):
				F.exodus.bands.erase(o)
				F.exodus._hide(o)
		var b: Dictionary = F.fate.walk(v, from, men)
		t.ok(b.to == v.id and G.flat(G.vec(b.at)).distance_to(G.flat(v.p)) > 60.0, "идут: %.0f м" % G.flat(G.vec(b.at)).distance_to(G.flat(v.p)))
		b.at = G.arr(v.p + Vector3(9, 0, 0))
		F.exodus.bands.erase(b)
		F.exodus._hide(b)
		Exodus.join(v, men, "free")
		await t.sec(3.0)
		print("    живут: ", Kin.of(v).map(func(r: Dictionary) -> String: return "%d %s %.0f" % [r.i, Kin.full(r), Kin.age(r)]), " гости ", v.get("folks", []))
		t.ok(not v.has("empty") and int(v.pop) == 3 and int(v.rep) == 0, "снова живут: %d" % int(v.pop))
		# Какие дома ещё считаются целыми и что от них осталось: место у костра значит, что дому не нашлось участка.
		for i in v.done.size():
			if Folk.UNITS.has(v.done[i]) and not (v.get("ruin", {}) as Dictionary).has(str(i)):
				print("      целый: №%d %s, семей %d, деталей %d, до костра %.1f м, надстройка %s" % [i, v.done[i], Folk.UNITS[v.done[i]], Fate._rest_of(G.vec(v.plots[i]), v.done[i]).size(), G.flat(G.vec(v.plots[i])).distance_to(G.flat(v.fire)), (v.get("loft", {}) as Dictionary).has(str(i))])
		t.ok(r0 > 0 and F.homes(v) < 3, "целых домов %d, развалин %d" % [F.homes(v), r0])
		for i in 40:
			await t.sec(1.0)
			if F._lost(v) >= 0 and not v.has("tear"):
				break
		t.ok(F._lost(v) >= 0, "взялись за развалину")
		# Развалину сперва разбирает бригада, и только потом закладывают новый дом.
		Engine.time_scale = 3.0
		# Втроём большой дом разбирают долго: ждём, пока дело идёт, а минуту без единой снятой детали не прощаем.
		var left := 1 << 20
		var idle := 0
		for i in 400:
			v.work = maxf(1.0, float(v.work))
			await t.sec(1.0)
			if not (v.queue as Array).is_empty():
				break
			if G.sky.hour() > 17.0:
				G.sky.time -= 0.3  # ночью и люди спят
			var now := (v.get("tear", []) as Array).size()
			idle = 0 if now != left else idle + 1
			left = now
			if idle > 60:
				break
		Engine.time_scale = 1.0
		if (v.queue as Array).is_empty():
			print("      не заложили: осталось снять %d, участок ждёт %d, сил %.2f, час %.1f, люди %s" % [(v.get("tear", []) as Array).size(), F._lost(v), float(v.work), G.sky.hour(), F.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and is_same(q.village, v)).map(func(q: Person) -> String: return "%s %s %s%s%s" % [q.role, q.state, q._steps[0].do if not q._steps.is_empty() else "-", " гость" if q.guest else "", " ребёнок" if q.kid else ""])])
		t.ok(not (v.queue as Array).is_empty(), "ставят дом заново: деталей %d" % (v.queue as Array).size())
		F._finish(v)
		F.built(v)
		v.stage = ""
		await t.sec(1.0)
		t.ok(F.homes(v) > 0 and v.ruin.size() < r0, "дом готов, развалин осталось %d" % v.ruin.size())
		# Вдали всё это идёт само.
		var far: Dictionary = F.around(P.global_position, 4)[-1]
		far.rank = 2
		far.doom = 5.0
		G.sky.time = 60.0
		Ages.hurry(far)
		print("    вдали: ", far.name, " пусто с ", far.get("empty", 0.0), " жизней ", far.get("lives", 0), " людей ", far.pop, " развалин ", far.get("ruin", {}).size(), " построек ", far.done.size())
		t.ok(far.has("empty") or int(far.get("lives", 0)) > 0, "вдали судьба прожита")
	if only.contains("s"):
		# Новосёлы приплывают.
		G.sky.time = floorf(G.sky.time) + 1.36
		var q: Dictionary = {}
		var o: Dictionary = {}
		for x in F.around(P.global_position, 5):
			if q.is_empty() and F._shore(x) and Harbor.water(x, 14.0) > 1.9 and not F._live.has(x.id) and not x.has("empty"):
				for y in F.around(x.p, 3):
					if q.is_empty() and y.id != x.id and F._shore(y) and Harbor.water(y, 13.0) > 1.9 and not Fate.holds(y) and not Harbor.fairway(Harbor.dock(y, 7.0), Harbor.dock(x, 7.0), 1.2).is_empty():
						q = x
						o = y
		t.ok(not q.is_empty(), "место у воды и соседи: %s и %s" % [q.get("name", "-"), o.get("name", "-")])
		if q.is_empty():
			return
		Ages.hurry(q)
		Ages.hurry(o)
		q.ebb = {"t": G.sky.time - 9.0, "why": "soil", "n": 3, "span": 1.0, "rep": 0}
		q.ready = true
		Fate.desert(q, G.sky.time - 9.0)
		var men := [{"village": o.id, "index": 811, "name": Person.name_of(o, 811), "role": "", "at": G.arr(o.p)}, {"village": o.id, "index": 812, "name": Person.name_of(o, 812), "role": "", "at": G.arr(o.p)}]
		F.harbor.trips.clear()
		t.ok(F.fate._embark(q, o, men), "судно снаряжают")
		for i in 20:
			await t.sec(1.0)
			F.fate._sail()
			if not F.harbor.trips.is_empty():
				break
		print("    выход: рейсов %d, поселенцев %s, ждут %s, идут пешком %d" % [F.harbor.trips.size(), F.harbor.trips.map(func(e: Dictionary) -> bool: return e.has("settlers")), [F.fate._voyage.is_empty(), F.fate._voyage.get("way")], F.exodus.bands.size()])
		t.ok(not F.harbor.trips.is_empty() and F.harbor.trips[-1].has("settlers"), "вышли в море")
		if not F.harbor.trips.is_empty():
			var tr: Dictionary = F.harbor.trips[-1]
			for i in 900:
				G.sky.time += 0.004 if G.sky.hour() < 18.0 and G.sky.hour() > 6.0 else 0.02
				await t.sec(0.05)
				if not q.has("empty"):
					break
			t.ok(not q.has("empty") and int(q.pop) >= 2, "приплыли и осели: %d, нога %s" % [int(q.pop), tr.leg])


## Большой город: q - пустеет и ветшает, m - перекладывают в камень и достраивают на глазах, t - толпа.
func _town(t: Node, Y: RefCounted, only: String) -> void:
	var F := G.folk
	var Q := F.quarter
	F.era = {"brick": true, "iron": true, "tiles": true, "ship": true}
	var w: Dictionary = {}
	for q in F.around(G.player.global_position, 4):
		if w.is_empty() and q.style in ["wood", "stone"] and not q.get("wild", false) and Fate.doom(q) > 100.0 and _flat(q.p):
			w = q
	Ages.hurry(w)
	await t.put(w.p + Vector3(5, 1.0, 5))
	await t.sec(6.0)
	(w.queue as Array).clear()
	w.stage = ""
	w.town = true
	w.city = true
	w.pop = 24
	w.lift = maxi(int(w.get("lift", 0)), 2 - Fate.birth(w))  # хутор городом не был бы, а место, что доросло, остаётся большим и после упадка
	if Q.towns.has(w.id):
		for i: int in Q.towns[w.id].real.keys():
			Q._fold(Q.towns[w.id], i, true)
	w.erase("lots")
	w.erase("streets")
	w.erase("acres")
	w.asked_lots = 0
	if only.contains("m"):
		w.erase("hist")  # в камень перекладывают города прежних записей, новые сразу из домов каталога
	w.erase("masonry")
	F._leave(w)
	for i in 80:
		await t.sec(0.5)
		if w.has("lots") and not (w.lots as Array).is_empty() and F._live.has(w.id):
			break
	var town: Quarter.Town = Q.towns[w.id]
	var c: Vector3 = w.fire
	var n: int = w.lots.size()
	print("    ", w.name, " домов ", n, " каменных ", w.lots.filter(func(l: Array) -> bool: return l[4][0] == "s").size(), " начатых ", w.lots.filter(func(l: Array) -> bool: return Ruins.stage(l[4]) == 8).size())
	t.ok(n > 50, "город стоит")
	for i in 200:  # на медленной машине лепят дольше
		if Quarter._cooked(town) or Quarter._mesh.size() > 9:
			break
		await t.sec(0.3)
	t.ok(Quarter._cooked(town) or Quarter._mesh.size() > 9, "модели домов вылеплены в стороне: %d, на очереди «%s», чисел %d и %d" % [Quarter._mesh.size(), Quarter._cooking, Quarter._arrays.size(), Quarter._mean.size()])
	if only == "tk":
		return
	if only.contains("t"):
		await _crowd(t, Y, w)
	if only.contains("q"):
		for key: String in ["s0", "s2", "lwood1", "lwood3", "lstone1"]:
			var row := [Quarter.pieces(key).size()]
			for k in [1, 2, 3]:
				var t0 := Time.get_ticks_usec()
				var list := Ruins.pieces(Ruins.with(key, k))
				var t1 := Time.get_ticks_usec()
				Quarter.model(Ruins.with(key, k))
				row.append("%d (%.1f+%.1f мс)" % [list.size(), (t1 - t0) * 0.001, (Time.get_ticks_usec() - t1) * 0.001])
			print("    ", key, " деталей по стадиям ", row)
		w.ebb = {"t": G.sky.time - 9.0, "why": "trade", "n": 3, "span": 1.0, "rep": 0}
		Fate.desert(w, G.sky.time)
		var share := []
		for age: float in [1.6, 7.0, 13.0, 22.0]:
			w.empty = G.sky.time - age
			w.rot_at = G.sky.time
			await t.put(c + Vector3(150, 2.0, 0))
			town.aged = -9.0
			for i in 150:
				await t.sec(0.2)
				if not town.real.is_empty():
					town.aged = -9.0  # раскрытые у игрока дома стареют, только когда свернутся
				if town.aged > 0.0 and town.real.is_empty() and not town.dirty:
					break
			var row := [0, 0, 0, 0]
			for l: Array in w.lots:
				if Ruins.stage(l[4]) in [0, 1, 2, 3]:  # начатые дома (ступень 8) не ветшают
					row[Ruins.stage(l[4])] += 1
			share.append(row)
			if age > 6.0:
				await Y._look(t, c + Vector3(0, 4, 0), Vector3(34, 26, 46), "rq_top%d" % int(age))
				var l: Array = w.lots[4]
				await t.put(Quarter.xf(l) * Vector3(0, 1.5, -8.0))
				await _near(t, Q, town, 4)
				await Y._look(t, Quarter.xf(l) * Vector3(0, 2.0, 0), Quarter.xf(l).basis * Vector3(6.0, 1.2, -10.0), "rq_near%d" % int(age))
				t.ok(town.real.has(4) and town.real[4].done, "развалина вблизи настоящая: деталей %d" % (town.real[4].ids.size() if town.real.has(4) else 0))
				if town.real.has(4):
					var up: int = town.real[4].ids.filter(func(id: int) -> bool: return G.build.parts.has(id)).size()
					t.ok(up == town.real[4].ids.size(), "держится: %d из %d" % [up, town.real[4].ids.size()])
		print("    домов по стадиям на 1.6, 7, 13, 22 день: ", share)
		n = w.lots.filter(func(l: Array) -> bool: return int(l[6]) == 1).size()  # место, где стройку только наметили, ветшать не может
		t.ok(share[0][1] > 0 and share[1][2] + share[1][1] == n and share[3][3] > n * 0.6, "ветшает по порядку")
		# Через середину могут идти дороги соседей: они живы. Своих улиц не осталось.
		var lanes: Array = w.get("streets", []).filter(func(q: Array) -> bool: return not q[3] and float(q[2]) > 20.0)
		var trod: int = lanes.filter(func(q: Array) -> bool: return G.world.road(q[0][2], q[0][3]) > 0.5).size()
		t.ok(trod * 4 <= lanes.size() if not lanes.is_empty() else G.world.road(c.x, c.z) < 0.1, "дороги заросли: осталось %d улиц из %d" % [trod, lanes.size()])
		# Новые люди разбирают развалины.
		Fate.revive(w)
		w.pop = 6
		F._leave(w)
		await t.put(c + Vector3(3, 1.0, 6))
		await t.sec(6.0)
		(w.queue as Array).clear()
		w.stage = ""
		w.lost = {}
		w.erase("ruin")
		w.erase("gone")
		w.erase("tear")
		# Дом, который игрок задел сам (встал на крышу, сломал доску), живёт отдельно и не ветшает: такие не в счёт.
		var kept: int = w.lots.filter(func(l: Array) -> bool: return int(l[6]) == 2).size()
		t.ok(kept < 3 and Quarter.want(w) > 0 and Ruins.alive(w) == kept, "хотят %d домов, целых нет" % Quarter.want(w))
		for i in 30:
			w.lot_at = 0.0
			if Ruins.renew(Q, w) and not w.has("cast") or w.has("next_lot") or w.has("tear"):
				break  # взялись мы или сама деревня: она тоже живёт
			await _near(t, Q, town, int(w.get("cast", -1)))
		if not w.has("next_lot"):
			var at := int(w.get("cast", -1))
			print("      место %d, построено вблизи %s, готово %s, занято %s, деревня жива %s, дом %s, стадия «%s», очередь %d, день %.2f" % [at, town.real.has(at), town.real[at].done if town.real.has(at) else false, town.busy, not w.has("empty") and not w.has("ebb"), w.get("lot", "-"), w.get("stage", ""), (w.queue as Array).size(), G.sky.time])
		t.ok(w.has("next_lot") and (w.has("tear") or true), "взялись за развалину, снять деталей %d" % (w.get("tear", []) as Array).size())
		w.erase("tear")
		if not w.has("next_lot"):
			return
		t.ok(Q.build_next(w), "ставят дом: %s, деталей %d" % [w.lots[int(w.lot)][4], w.queue.size()])
		F._finish(w)
		F.built(w)
		t.ok(Ruins.alive(w) == kept + 1, "первый дом стоит")
	if only.contains("m"):
		var site: Array = w.lots.filter(func(l: Array) -> bool: return Ruins.stage(l[4]) == 8)
		t.ok(not site.is_empty(), "начатых домов %d" % site.size())
		if not site.is_empty():
			var l: Array = site[0]
			var i: int = w.lots.find(l)
			await t.put(Quarter.xf(l) * Vector3(0, 1.5, -9.0))
			await t.sec(5.0)
			await Y._look(t, Quarter.xf(l) * Vector3(0, 1.6, 0), Quarter.xf(l).basis * Vector3(5.0, 2.0, -9.0), "rq_site")
			w.cast = i
			for k in 40:
				if Ruins.renew(Q, w) and not w.has("cast"):
					break
				await _near(t, Q, town, i)
			var left: int = w.queue.size()
			t.ok(int(w.get("lot", -1)) == i and left > 8 and left < Quarter.pieces(l[4]).size(), "кладут дальше: осталось %d из %d" % [left, Quarter.pieces(l[4]).size()])
			F._finish(w)
			F.built(w)
			for id in G.build.structure.near(Vector3(l[0], float(l[1]) + 2.0, l[2]), 9.0):
				var p: Build.Piece = G.build.parts.get(id)
				var o := Quarter.xf(l).affine_inverse() * p.xf.origin
				if p.folk > 0 and not p.data.has("lot") and absf(o.x) < 4.5 and absf(o.z) < 5.0:
					print("    мимо: ", p.item, " ", o, " ", p.size)
			t.ok(int(l[6]) == 1 and Ruins.stage(l[4]) < 0 and town.real[i].ids.size() >= Quarter.pieces(l[4]).size() - 2, "дом готов: деталей %d" % town.real[i].ids.size())
		(w.queue as Array).clear()
		w.stage = ""
		# Бревенчатый дом середины - в камень.
		var log: int = -1
		for i in w.lots.size():
			if log < 0 and w.lots[i][4][0] == "l" and int(w.lots[i][6]) == 1:
				log = i
		var s0: int = w.get("masonry", 0)
		await t.put(Quarter.xf(w.lots[log]) * Vector3(0, 1.5, -9.0))
		await t.sec(4.0)
		w.cast = log
		for k in 40:
			if Ruins.renew(Q, w) and not w.has("cast"):
				break
			await _near(t, Q, town, log)
		t.ok(w.lots[log][4][0] == "s" and (w.get("tear", []) as Array).size() > 20 and int(w.get("masonry", 0)) == s0 + 1, "разбирают бревенчатый: деталей %d" % (w.get("tear", []) as Array).size())
		for k in 6:
			F._tear(w)
		await t.sec(0.5)
		await Y._look(t, Quarter.xf(w.lots[log]) * Vector3(0, 1.6, 0), Quarter.xf(w.lots[log]).basis * Vector3(5.0, 2.0, -9.0), "rq_tear")
		for k in 90:
			if w.has("tear"):
				F._tear(w)
		t.ok(Q.build_next(w) and int(w.lot) == log, "на том же месте кладут каменный, деталей %d" % w.queue.size())
		F._finish(w)
		F.built(w)
		w.stage = ""
		# Вдали то же случается само.
		var st: int = w.lots.filter(func(l: Array) -> bool: return l[4][0] == "s").size()
		await t.put(c + Vector3(170, 2.0, 0))
		await t.sec(3.0)
		w.masonry = 3
		w.last = G.sky.time - 10.0
		w.erase("owed")
		Ages.owe(w)
		t.ok(int(w.masonry) > 3 + n * 0.3, "за 10 суток каменных стало больше: %d" % int(w.masonry))
		w.masonry = mini(st + 6, w.lots.size())
		await t.sec(1.5)
		t.ok(w.lots.filter(func(l: Array) -> bool: return l[4][0] == "s").size() >= st, "вдали переложено: %d -> %d" % [st, w.lots.filter(func(l: Array) -> bool: return l[4][0] == "s").size()])


## Дождаться, пока дом раскроется на детали: на проверочной машине кадры редкие, поэтому подталкиваем.
func _near(t: Node, Q: Quarter, town: Quarter.Town, i: int) -> void:
	for k in 60:
		if town.real.has(i):
			for j in 300:
				if town.real.has(i) and not town.real[i].done:
					Q._work(town, G.player.global_position)
				if j % 20 == 19:
					await t.sec(0.05)  # детали дома кроит рабочий поток: ему нужно время
			return
		await t.sec(0.3)


func _flat(p: Vector3) -> bool:
	for i in 12:
		var a := TAU * i / 12.0
		var h: float = G.world.height(p.x + cos(a) * 50.0, p.z + sin(a) * 50.0)
		if absf(h - p.y) > 7.0 or G.world.water_level(p.x + cos(a) * 50.0, p.z + sin(a) * 50.0) > h:
			return false
	return true


## Кто идёт сквозь дом: настоящий он или фигурка, каким отрезком и проходит ли сквозь дом сама размеченная улица.
func _through(w: Dictionary, q: Throng.Walker, m: Array, told: Dictionary) -> void:
	var key := [q.i, q.k, w.lots.find(m)]
	told[key] = int(told.get(key, 0)) + 1
	if told[key] > 1:
		return
	var C := G.folk.throng
	var inv := Quarter.xf(m).affine_inverse()
	var h := Quarter.size_of(m[4]) * 0.5
	var a: Vector3 = q.way[q.k - 1]
	var b: Vector3 = q.way[q.k]
	var a0 := C._star.get_point_position(C._star.get_closest_point(a))
	var b0 := C._star.get_point_position(C._star.get_closest_point(b))
	var out := {}
	if q.q and is_instance_valid(q.q):
		out = {"путь": Array(q.q._path).map(func(o: Vector3) -> Vector3: return (inv * o).snappedf(0.1)), "по": q.q._way.size(), "без тел": q.q._afar, "в стенах": q.q._indoors, "застрял": q.q._path_v, "разум": q.q.brain == q.mind}
	print("      №%d %s, точка %d из %d, дом %d %s (%.1f x %.1f), построен деталями %s; стоит %s; отрезок %s - %s, по улице сквозь дом %s, со сдвигом %s, сдвиг %.2f и %.2f; размечали при %d домах, теперь %d; до игрока %.0f; %s" % [q.i, "настоящий" if q.q else "фигурка", q.k, q.way.size(), w.lots.find(m), m[4], h.x * 2.0, h.y * 2.0, G.folk.quarter.towns[w.id].real.has(w.lots.find(m)), (inv * q.at).snappedf(0.1), (inv * a).snappedf(0.1), (inv * b).snappedf(0.1), Throng._cuts(inv * a0, inv * b0, h), Throng._cuts(inv * a, inv * b, h), G.flat(a - a0).length(), G.flat(b - b0).length(), C._made, (w.lots as Array).size(), q.at.distance_to(G.player.global_position), out])


func _crowd(t: Node, Y: RefCounted, w: Dictionary) -> void:
	var F := G.folk
	var C := F.throng
	var c: Vector3 = w.fire
	await t.put(c + Vector3(9, 1.0, 9))
	for i in 60:
		await t.sec(0.5)
		if not C.walkers.is_empty():
			break
	await t.sec(6.0)
	print("    узлов ", C._star.get_point_count() if C._star else 0, " дверей ", C._doors.size(), " прохожих ", C.walkers.size(), " хотели ", C.want())
	var out: int = C.walkers.filter(func(q: Throng.Walker) -> bool: return q.state != "in").size()
	var links := 0
	for id in C._star.get_point_ids():
		links += C._star.get_point_connections(id).size()
	var ways := 0
	for k in 60:
		ways += int(C._star.get_point_path(C._doors[G.rng.randi() % C._doors.size()], C._doors[G.rng.randi() % C._doors.size()]).size() > 1)
	print("    связей ", links / 2, " из 60 пар дверей путь есть у ", ways, "; ждут дома ", C.walkers.map(func(q: Throng.Walker) -> String: return "%s%.0f" % [q.state[0], q.t]))
	t.ok(out > 20, "на улицах прохожих %d" % out)
	await Y._look(t, c + Vector3(0, 1.0, 0), Vector3(15, 4.5, 15), "cr_square")
	var l: Array = w.lots[8]
	await t.put(Quarter.xf(l) * Vector3(0, 1.5, -6.4))
	await t.sec(8.0)
	await Y._look(t, Quarter.xf(l) * Vector3(12, 1.5, -6.4), Quarter.xf(l).basis * Vector3(-22, 2.0, 0), "cr_street")
	# Идут, а не стоят, и не сквозь дома.
	var a := {}
	for q in C.walkers:
		a[q] = q.at
	var inside := 0
	var told := {}
	for k in 20:
		await t.sec(0.4)
		for q in C.walkers:
			if q.state == "walk" and q.k < q.way.size() - 1 and q.k > 1:
				for m: Array in w.lots:
					var o := Quarter.xf(m).affine_inverse() * q.at
					var h := Quarter.size_of(m[4]) * 0.5
					var gate: bool = (m[4] as String).begins_with("pgate") and absf(o.x) < 1.7  # в проходе ворот и ходят
					if int(m[6]) == 1 and absf(o.x) < h.x and absf(o.z) < h.y and not gate:
						inside += 1
						_through(w, q, m, told)
	var moved := 0
	for q in C.walkers:
		moved += int(a.has(q) and q.at.distance_to(a[q]) > 2.0)
	t.ok(moved > 10 and inside == 0, "идут %d, сквозь дома %d" % [moved, inside])
	# Вблизи - настоящий.
	for k in 40:
		var one: Throng.Walker = null
		for q in C.walkers:
			if q.state == "walk" and q.q == null and q.k < q.way.size() - 2:
				one = q
		if one:
			await t.put(one.at + Vector3(2.5, 0.5, 2.5))
			await t.sec(1.0)
		if C.walkers.any(func(q: Throng.Walker) -> bool: return q.q != null):
			break
	var real: Array = C.walkers.filter(func(q: Throng.Walker) -> bool: return q.q != null)
	t.ok(not real.is_empty(), "рядом настоящих %d" % real.size())
	if not real.is_empty():
		var r: Throng.Walker = real[0]
		var p0: Vector3 = r.q.global_position
		await t.sec(4.0)
		if is_instance_valid(r.q):
			print("    ", r.q.title(), " прошёл ", p0.distance_to(r.q.global_position), " ", r.state)
			await Y._look(t, r.q.global_position + Vector3(0, 1.0, 0), Vector3(2.4, 0.8, 2.4), "cr_man")
	await t.put(c + Vector3(60, 1.5, 0))
	await t.sec(6.0)
	t.ok(C.walkers.all(func(q: Throng.Walker) -> bool: return q.q == null or q.q.global_position.distance_to(G.player.global_position) < 19.0), "вдали снова фигурки")
	var us := Time.get_ticks_usec()
	for k in 100:
		C.tick(0.016)
	print("    такт толпы %.3f мс" % ((Time.get_ticks_usec() - us) * 0.00001))
	# Построили дом: сверка дорог по кадрам и худшее, что бывает, - всем искать новую.
	us = Time.get_ticks_usec()
	Throng._layout(w)
	var look := Time.get_ticks_usec() - us
	C._stale = C.walkers.duplicate()
	var beats := 0
	var worst := 0
	while not C._stale.is_empty() and beats < 500:
		us = Time.get_ticks_usec()
		C._reroute()
		worst = maxi(worst, Time.get_ticks_usec() - us)
		beats += 1
	var ask := 0
	for q in C.walkers:
		if q.q == null and q.state == "walk":
			us = Time.get_ticks_usec()
			C.send(q)
			ask = maxi(ask, Time.get_ticks_usec() - us)
	print("    после нового дома: сличить застройку %d мкс, сверка дорог - кадров %d, худший %d мкс; новая дорога одному до %d мкс" % [look, beats, worst, ask])
	G.sky.time = floorf(G.sky.time) + 0.99
	await t.sec(20.0)
	var night: int = C.walkers.filter(func(q: Throng.Walker) -> bool: return q.state != "in").size()
	print("    ночью на улицах ", night, " хотят ", C.want())
