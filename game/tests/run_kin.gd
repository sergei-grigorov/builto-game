extends RefCounted
## Население поимённо. Буквы: h - завербовал троих, b - родился и вырос, a - остался один пол и деревня опустела, r - привёл людей и
## спас, o - прежняя запись, n - имена и фамилии, w - война и острог берут настоящих, l - долгий прогон без игрока, s - снимки.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.40
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "nohbarwl"
	var v: Dictionary = {}
	for q in G.folk.around(G.player.global_position, 2):
		if v.is_empty() and not q.get("wild", false) and Fate.doom(q) > 100.0 and G.folk.homes(q) > 2:
			v = q
	for c in only:
		match c:
			"n": _names(t, v)
			"o": _old(t)
			"h": await _hire(t, v)
			"b": await _born(t, v)
			"a": _alone(t, v)
			"r": await _rescue(t, v)
			"w": _real(t, v)
			"l": _long(t)
			"s": await _shots(t, v)


func _fresh(v: Dictionary, n: int) -> void:
	Kin.clear(v)
	for k: String in ["ebb", "empty", "feuds", "wanted", "convicts", "alone"]:
		v.erase(k)
	v.pop = n
	Kin.of(v)
	v.food = 60.0
	v.rep = 60


func _list(v: Dictionary) -> String:
	return ", ".join(Kin.of(v).map(func(r: Dictionary) -> String: return "%d %s %.0f %s" % [r.i, Kin.full(r), Kin.age(r), r.get("r", "")]))


func _names(t: Node, v: Dictionary) -> void:
	var seen := {}
	var twice := 0
	var all := 0
	for id: String in G.folk.villages:
		var q: Dictionary = G.folk.villages[id]
		for r: Dictionary in Kin.of(q) + (q.get("kids", []) as Array):
			twice += int(seen.has(Kin.full(r)))
			seen[Kin.full(r)] = true
			all += 1
	print("    ", _list(v))
	t.ok(all > 20 and twice == 0, "имя с фамилией ни у кого не повторяется: людей %d, повторов %d" % [all, twice])
	var r: Dictionary = Kin.of(v)[0]
	t.ok(Kin.full(r).split(" ").size() == 2 and (Kin.SURS_F if r.w else Kin.SURS_M).has(Kin.full(r).split(" ")[1]), "имя и фамилия нужного рода: %s" % Kin.full(r))
	t.ok(Kin.SURS_M.size() == Kin.SURS_F.size() and Folk.NAMES_M.size() == Folk.NAMES_F.size(), "таблицы имён парные")
	var trade := ["рыбак", "плотник", "кузнец", "повар", "охотник", "стрел", "матрос", "мельник", "лесоруб"]
	t.ok(not Kin.SURS_M.any(func(f: String) -> bool: return trade.any(func(w: String) -> bool: return f.to_lower().begins_with(w.left(5)))), "фамилии не похожи на ремесло")
	# В сообщениях - по имени, а тёзок зовут с фамилией.
	var s := G.folk.squad
	s.mates.append({"village": v.id, "index": 901, "name": "Егор Белов"})
	t.ok(Kin.brief("Егор Белов: я бы поел") == "Егор: я бы поел" and Kin.brief("Ушли Егор Белов, Агата Зорина и ещё 2") == "Ушли Егор, Агата и ещё 2", "коротко: %s" % Kin.brief("Ушли Егор Белов, Агата Зорина и ещё 2"))
	s.mates.append({"village": v.id, "index": 903, "name": "Егор Орлов"})
	t.ok(Kin.brief("Егор Белов: я бы поел") == "Егор Белов: я бы поел", "два Егора - с фамилией")
	var m := {"village": v.id, "index": 905, "name": "Егор Белов"}
	Kin.sole(m)
	t.ok(m.name != "Егор Белов" and str(m.name).begins_with("Егор "), "полный тёзка в отряд не попадёт: %s" % m.name)
	s.mates.clear()


## Запись версии 1.4: число жителей, дети - только дни рождения, у людей одни имена.
func _old(t: Node) -> void:
	var F := G.folk
	var id := "9,9"
	var v := {"id": id, "p": [0, 0, 0], "fire": [0, 0, 0], "style": "wood", "name": "Липки", "pop": 5, "kids": [G.sky.time - 1.0], "chief": 2, "born": true, "queue": [], "knows": {}, "done": ["fire", "house", "house"], "plots": [], "rep": 20, "convicts": [{"index": 88, "why": 0, "t": 99.0}]}
	var was := []
	for i in 7:
		var s := hash([id, i])
		was.append([(Folk.NAMES_F if s % 2 == 0 else Folk.NAMES_M)[(s / 7) % 16], s])
	var m := {"village": id, "index": 3, "name": was[3][0], "trade": "wood", "job": "own", "at": [0, 0, 0]}
	var tw := {"village": "8,8", "index": 0, "name": was[3][0], "trade": "hunt", "job": "own", "at": [0, 0, 0]}
	var d := {id: v, "_squad": {"mates": [m, tw], "court": {"cases": [{"who": "%s:3:%s" % [id, was[3][0]], "sus": ["%s:3:%s" % [id, was[3][0]]]}], "book": {"%s:3:%s" % [id, was[3][0]]: 1}}}, "_exodus": {"bands": [{"men": [{"village": id, "index": 700, "name": "Лука"}]}]}, "_debts": [{"who": {"village": id, "index": 1, "name": was[1][0]}}]}
	d = bytes_to_var(var_to_bytes(d))
	Kin.upgrade(d)
	v = d[id]
	var got: Array = (v.kin as Array).map(func(r: Dictionary) -> int: return int(r.i))
	print("    было: ", was.map(func(q: Array) -> String: return q[0]), " стало: ", _list(v))
	t.ok(got == [0, 1, 2, 4, 5], "состав собран, ушедшего в отряд нет: %s" % str(got))
	t.ok((v.kin as Array).all(func(r: Dictionary) -> bool: return Kin.full(r).begins_with(was[int(r.i)][0] + " ") and Kin.seed_of(v, int(r.i)) == was[int(r.i)][1]), "люди те же: имена и лица прежние")
	t.ok((v.kids as Array).size() == 1 and v.kids[0] is Dictionary and is_equal_approx(float(v.kids[0].b), G.sky.time - 1.0) and not int(v.kids[0].i) in got, "ребёнок записан поимённо")
	t.ok(int(v.chief) == 2, "старший тот же")
	var mates: Array = d._squad.mates
	t.ok(str(mates[0].name).begins_with(was[3][0] + " ") and mates[0].name != mates[1].name, "в отряде тёзок нет: %s и %s" % [mates[0].name, mates[1].name])
	var sign := "%s:3:%s" % [id, mates[0].name]
	t.ok(d._squad.court.cases[0].who == sign and d._squad.court.cases[0].sus[0] == sign and d._squad.court.book.has(sign) and Court.key(mates[0]) == sign, "дела суда за ним: %s" % sign)
	t.ok(str(d._debts[0].who.name).contains(" ") and str(d._exodus.bands[0].men[0].name).contains(" "), "в долгах и в дороге - с фамилией")
	t.ok(d._debts[0].who.name == Kin.name_of(v, 1), "должник и житель - один человек: %s" % d._debts[0].who.name)
	var twice := {"_kin": 1, id: v}
	var before := var_to_bytes(v)
	Kin.upgrade(twice)
	t.ok(var_to_bytes(v) == before, "второй раз ничего не меняется")
	var kept: Variant = bytes_to_var(var_to_bytes(F.save()))
	t.ok(kept is Dictionary and kept.has("_kin"), "сохраняется")


func _hire(t: Node, v: Dictionary) -> void:
	var F := G.folk
	_fresh(v, 9)
	await t.put(v.p + Vector3(8, 1.0, 8))
	await t.sec(5.0)
	F._people(v)
	await t.sec(0.5)
	print("    ", _list(v))
	var body: Array = F.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and is_same(q.village, v) and not q.guest and not q.kid)
	t.ok(body.size() >= 5 and body.all(func(q: Person) -> bool: return Kin.has(v, q.index) and q.pname == Kin.name_of(v, q.index)), "на улице те, кто в списке: %d" % body.size())
	var was := Kin.ids(v)
	var gone := []
	var rep := int(v.rep)
	for q: Person in body:
		if gone.size() < 3 and not F.elder.is_chief(q):
			var cost := Kin.toll(v, q.index)
			gone.append(q.index)
			F.squad.hire(q)
			print("    ушёл %s: %s" % [q.pname, cost])
	t.ok(int(v.pop) == 6 and gone.all(func(i: int) -> bool: return not Kin.has(v, i)), "увёл троих: осталось %d" % int(v.pop))
	t.ok(int(v.rep) < rep, "треть деревни увёл - имя упало: %d -> %d" % [rep, int(v.rep)])
	G.sky.time += 3.0
	for m: Dictionary in F.squad.mates:
		for k: String in ["fed", "use", "near", "since"]:
			m[k] = G.sky.time  # с голоду домой не уходят
	for i in 30:
		F._people(v)
		Kin.live(v, 0.1)
	await t.sec(1.0)
	var now := Kin.ids(v)
	t.ok(now.size() == 6 and now.all(func(i: int) -> bool: return i in was and not i in gone), "через три дня новых взрослых нет: %s" % str(now))
	var seen := {}
	var twice := 0
	for q: Variant in F.people:
		if is_instance_valid(q) and (is_same((q as Person).village, v)):
			twice += int(seen.has(q.index))
			seen[q.index] = true
	t.ok(twice == 0, "никто не раздвоился: людей видно %d" % seen.size())
	t.ok((v.kids as Array).size() > 0, "зато родились дети: %d" % (v.kids as Array).size())
	# Вернулся - тот же человек под тем же номером.
	var m: Dictionary = F.squad.mates[0]
	var i := int(m.index)
	var name: String = m.name
	F.squad.dismiss(F.squad.person(m))
	t.ok(Kin.has(v, i) and Kin.name_of(v, i) == name and int(v.pop) == 7, "вернулся тот же: %s" % name)
	F.squad.mates.clear()


func _born(t: Node, v: Dictionary) -> void:
	_fresh(v, 6)
	await t.put(v.p + Vector3(8, 1.0, 8))
	await t.sec(3.0)
	var t0 := G.sky.time
	var born := -1.0
	var grown := -1.0
	var had := Kin.ids(v)
	for i in 60:
		G.sky.time += 0.5
		v.food = 60.0
		v.last = G.sky.time
		Kin.live(v, 0.5)
		if born < 0.0 and not (v.kids as Array).is_empty():
			born = G.sky.time - t0
			G.folk._people(v)
			var q := Kin.body(v, int(v.kids[0].i))
			t.ok(q != null and q.kid and q.scale.y < 0.62, "ребёнок виден маленьким: рост %.2f" % (q.scale.y if q else -1.0))
		if grown < 0.0 and Kin.ids(v).any(func(k: int) -> bool: return not k in had):
			grown = G.sky.time - t0
			break
	t.ok(born > 0.0 and born < 10.0, "первый ребёнок через %.1f дня" % born)
	t.ok(grown - born >= Kin.GROWN - 0.6 and grown < 26.0, "вырос через %.1f дня после рождения" % (grown - born))
	var new: Array = Kin.ids(v).filter(func(k: int) -> bool: return not k in had)
	t.ok(not new.is_empty() and new[0] > had.max(), "у него свой новый номер: %s" % str(new))
	t.ok(not new.is_empty() and Kin.of(v).any(func(r: Dictionary) -> bool: return int(r.i) in had and int(r.f) == int(Kin.rec(v, new[0]).f)), "фамилия родителей: %s" % (Kin.name_of(v, new[0]) if not new.is_empty() else "-"))
	G.folk._people(v)
	t.ok(new.is_empty() or Kin.rec(v, new[0]).has("r"), "взялся за дело: %s" % Kin.rec(v, new[0]).get("r", ""))


func _alone(t: Node, v: Dictionary) -> void:
	var F := G.folk
	_fresh(v, 7)
	F.squad.mates.clear()
	F.gossip.acts.clear()
	F.exodus.bands.clear()
	G.player.global_position = v.p + Vector3(0, 40.0, 330.0)  # поодаль: людей на дороге не видно
	for w in F.around(v.p, 2, true):
		w.erase("told")
	var rep := int(v.rep)
	var said := ""
	for i in Kin.ids(v):
		if Kin.woman(v, i):
			var cost := Kin.toll(v, i)
			if Kin.sexes(v).y == 1:
				said = cost.warn
				t.ok(cost.hard and int(cost.k) >= 12, "о последней предупреждают: %s, имя -%d" % [cost.warn, int(cost.k)])
			var q := Person.new()
			q.setup(v, i)
			F.add_child(q)
			F.squad.hire(q)
			q.queue_free()
	t.ok(said != "" and Kin.lonely(v), "увёл всех женщин: %s" % str(Kin.sexes(v)))
	t.ok(int(v.rep) < rep - 12, "имя в деревне упало: %d -> %d" % [rep, int(v.rep)])
	F.squad.mates.clear()
	v.kids = []
	var n := int(v.pop)
	var born := 0
	var empty := -1.0
	var t0 := G.sky.time
	for i in 80:
		G.sky.time += 0.5
		v.food = 60.0
		if not Fate.holds(v):
			Kin.live(v, 0.5)
			born += (v.kids as Array).size()
			if not Kin.lonely(v):
				break
		else:
			Fate.live(v)
		if v.has("empty"):
			empty = G.sky.time - t0
			break
	print("    людей было %d, звали соседей: %s" % [n, v.get("alone", {})])
	t.ok(born == 0, "без женщин никто не родился")
	t.ok(empty > 4.0 and empty < 30.0, "деревня опустела через %.1f дня" % empty)
	var acts := F.gossip.acts.filter(func(a: Dictionary) -> bool: return a.what == "drain")
	t.ok(acts.size() == 1, "пошёл слух: %s" % str(acts))
	var heard := F.around(v.p, 2, true).filter(func(w: Dictionary) -> bool: return not acts.is_empty() and (w.get("told", {}) as Dictionary).has(acts[0].id))
	t.ok(not heard.is_empty(), "соседи уже знают: %s" % str(heard.map(func(w: Dictionary) -> String: return "%s %d" % [w.name, int(w.rep)])))
	if not heard.is_empty():
		var w: Dictionary = heard[0]
		w.rep = 40  # имя уже отмыл, а помнят всё равно
		var k := Squad.chance(w)
		var told: Dictionary = w.told
		w.told = {}
		t.ok(Squad.chance(w) > k, "и в отряд оттуда идут неохотнее: %.2f против %.2f" % [k, Squad.chance(w)])
		w.told = told
	t.ok(not v.has("empty") or not (v.done as Array).is_empty() and int(v.pop) == 0, "дома остались: %d" % (v.done as Array).size())


func _rescue(t: Node, v: Dictionary) -> void:
	var F := G.folk
	_fresh(v, 5)
	v.erase("rot")
	F.exodus.bands.clear()
	for i in Kin.ids(v):
		if Kin.woman(v, i):
			Kin.leave(v, i)
	Kin.live(v, 0.5)
	t.ok(v.has("alone") and Kin.lonely(v), "одни мужчины: %s" % str(Kin.sexes(v)))
	var o: Dictionary = F.around(v.p, 3).filter(func(q: Dictionary) -> bool: return q.id != v.id and Kin.sexes(q).y > 0)[0]
	var i: int = Kin.ids(o).filter(func(k: int) -> bool: return Kin.woman(o, k))[0]
	var m := Kin.take(o, i)
	var rep := int(v.rep)
	F.exodus._arrive({"men": [m], "kind": "free", "to": v.id, "led": true, "id": 1}, v.p)
	t.ok(not Kin.lonely(v) and int(v.rep) > rep + 8, "привёл женщину - деревня спасена, имя %d -> %d" % [rep, int(v.rep)])
	var new: Dictionary = Kin.of(v)[-1]
	t.ok(Kin.full(new) == m.name and Kin.seed_of(v, int(new.i)) == Kin.seed_of(o, i), "это та же %s: лицо и имя прежние" % m.name)
	Kin.live(v, 0.5)
	t.ok(not v.has("alone"), "снова есть кому растить детей")
	await t.sec(0.2)


func _real(t: Node, v: Dictionary) -> void:
	var F := G.folk
	_fresh(v, 10)
	var was := Kin.ids(v)
	t.ok(Kin.lose(v, 2) == 2 and int(v.pop) == 8 and Kin.ids(v).all(func(i: int) -> bool: return i in was), "набег отнял двоих, остальные те же")
	v.done.append("jail")
	v.plots.append(v.plots[0])
	v.queue = []
	var c := Jail.convict(v)
	t.ok(int(c.index) in was and not Kin.has(v, int(c.index)) and int(v.pop) == 7, "в остроге настоящий житель: %s" % c.name)
	(v.convicts as Array).erase(c)
	Jail.freed(v, c)
	t.ok(Kin.has(v, int(c.index)) and int(v.pop) == 8 and Kin.name_of(v, int(c.index)) == c.name, "отсидел и вернулся: %s" % c.name)
	v.done.pop_back()
	v.plots.pop_back()
	v.erase("convicts")
	# Город: поимённо только часть, остальные числом, правило то же.
	_fresh(v, 80)
	t.ok((v.kin as Array).size() == Kin.NAMED and Kin.size(v) == 80 and absi(Kin.sexes(v).x - Kin.sexes(v).y) < 12, "в городе поимённо %d из %d: %s" % [(v.kin as Array).size(), int(v.pop), Kin.sexes(v)])
	var r := Kin.leave(v, 1777)
	t.ok(int(v.pop) == 79 and (v.kin as Array).size() == Kin.NAMED, "увёл прохожего (%s): %d" % [Kin.full(r), int(v.pop)])
	var t0 := Time.get_ticks_usec()
	for k in 100:
		Kin.live(v, 0.05)
	print("    час города из 80 человек: %d мкс" % ((Time.get_ticks_usec() - t0) / 100))
	_fresh(v, 9)


## Два с половиной месяца без игрока: шесть деревень растут, воюют, рожают и хоронят сами.
func _long(t: Node) -> void:
	var F := G.folk
	G.player.global_position += Vector3(0, 300, 0)
	F.squad.mates.clear()
	F.exodus.bands.clear()
	var six: Array = []
	for v in F.around(Vector3.ZERO, 3):
		if six.size() < 6 and not v.get("wild", false) and v.get("ready", false) == false:
			Ages.hurry(v)
			if (v.done as Array).size() > 6:
				six.append(v)
	for v: Dictionary in F.villages.values():
		v.doom = 1e9  # судьба мест проверена в run_fate, здесь - люди
	var first := six.map(func(v: Dictionary) -> int: return int(v.pop))
	var low := six.map(func(v: Dictionary) -> int: return int(v.pop))
	print("    начало: ", first)
	var t0 := Time.get_ticks_msec()
	for step in 16:
		G.sky.time += 5.0
		for k in six.size():
			var v: Dictionary = six[k]
			Ages.hurry(v)
			low[k] = mini(low[k], int(v.pop))
		print("    день %.0f: " % G.sky.time, six.map(func(v: Dictionary) -> String: return "%d+%d%s" % [int(v.pop), (v.get("kids", []) as Array).size(), "!" if v.has("empty") else "~" if v.has("ebb") else "1" if Kin.lonely(v) else ""]))
	print("    за 80 дней: %d мс, самое малое по деревням %s" % [Time.get_ticks_msec() - t0, low])
	var live := six.filter(func(v: Dictionary) -> bool: return not v.has("empty") and int(v.pop) >= 3)
	t.ok(live.size() >= 5, "живы %d из %d" % [live.size(), six.size()])
	t.ok(live.all(func(v: Dictionary) -> bool: return int(v.pop) + (v.kids as Array).size() <= maxi(F.homes(v) * 3 + 3, 12)), "людей не больше, чем мест: %s" % str(live.map(func(v: Dictionary) -> String: return "%d на %d домов" % [int(v.pop), F.homes(v)])))
	t.ok(live.filter(func(v: Dictionary) -> bool: return (v.kids as Array).size() > 0).size() >= 3, "дети есть")
	var twice := 0
	var seen := {}
	for v: Dictionary in F.villages.values():
		var own := {}
		for r: Variant in (v.get("kin", []) as Array) + (v.get("kids", []) as Array):
			twice += int(own.has(r.i)) + int(seen.has(Kin.full(r)))
			own[r.i] = true
			seen[Kin.full(r)] = true
		if v.has("kin") and Kin.size(v) != int(v.pop):
			twice += 100
	t.ok(twice == 0, "номера и имена за всё время не повторились")
	var old := 0
	for v: Dictionary in live:
		old += Kin.of(v).filter(func(r: Dictionary) -> bool: return Kin.age(r) > Kin.OLD).size()
	print("    стариков ", old, ", имён ", seen.size())


func _shots(t: Node, v: Dictionary) -> void:
	var F := G.folk
	_fresh(v, 6)
	await t.put(v.p + Vector3(8, 1.0, 8))
	await t.sec(8.0)
	Kin.bear(v)
	var k := Kin.bear(v)
	k.b = G.sky.time - 6.0
	F._people(v)
	await t.sec(2.0)
	var q := Kin.body(v, int(k.i))
	if q:
		await t.put(q.global_position + Vector3(2.2, 0.4, 2.2))
		await t.aim(q.global_position + Vector3(0, 0.7, 0))
		await t.shot("m_kid")
	var men: Array = F.people.filter(func(o: Variant) -> bool: return is_instance_valid(o) and is_same(o.village, v) and not o.guest and not o.kid)
	for o: Person in men.slice(0, 3):
		F.squad.hire(o)
	G.hud.open("squad", men[0])
	await t.sec(0.6)
	await t.shot("m_squad")
	G.hud.close()
	for o: Person in men.slice(3):
		if not F.elder.is_chief(o):
			G.hud.open("talk", o)
			await t.sec(0.6)
			await t.shot("m_talk")
			G.hud.close()
			break
	F.elder.me = {}
