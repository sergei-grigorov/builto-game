extends RefCounted
## Еда: деревенский охотник добывает зверя (h), ужин у огня (e), отряд кормится в пути (s), припасы на бумаге (b).


## Кто где перед ужином и чем занят.
func _who(v: Dictionary) -> void:
	print("    час %.1f, еды %.1f, голодно %s" % [G.sky.hour(), float(v.food), Larder.hungry(v)])
	for q: Variant in G.folk.people:
		if is_instance_valid(q) and q.village == v and not q.guest:
			print("      %s %s, до огня %.1f, ест %.1f, шаги %s, при деле %s, дорога %d" % [q.pname, q.state, G.flat(q.global_position - (v.fire as Vector3)).length(), q._dine, q._steps.map(func(e: Dictionary) -> String: return str(e.get("do", "?"))), q.brain != null, q._path.size()])


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.36
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "bhkeqst"
	var P := G.player
	var v: Dictionary = load("res://tests/run_towns.gd").alive(8, func(q: Dictionary) -> bool: return q.style != "tent")
	await t.put(v.p + Vector3(9, 1.0, 12))
	await t.sec(6.0)
	if only.contains("b"):
		for q: Array in [["хутор", 3, {"field": 0}], ["деревня", 6, {"field": 1, "pen": 1}], ["село", 12, {"field": 2, "pen": 1, "pier": 1}], ["город", 24, {"field": 3, "pen": 1, "pier": 1}]]:
			var d := {"pop": q[1], "done": [], "kids": []}
			for k: String in q[2]:
				for i in int(q[2][k]):
					d.done.append(k)
			var low := 99.0
			var was := G.sky.time
			for i in 48:
				G.sky.time = was + i * 0.5
				Larder.live(d, 0.5, false)
				low = minf(low, Larder.days(d))
			G.sky.time = was
			t.ok(Larder.days(d) > 1.0 or Larder.lean(d), "%s: меньше всего было на %.1f дня, сейчас %.1f" % [q[0], low, Larder.days(d)])
	if only.contains("h"):
		v.food = 0.0
		v.pop = maxi(int(v.pop), 6)
		G.folk._people(v)
		t.ok(Larder.hungry(v), "припасов нет: голодно")
		v.quest = {}
		t.ok(G.folk.quest_of(v).id in Larder.ASK, "просят еды: %s" % G.folk.quest_of(v).id)
		var deer: Array = []
		for i in 3:
			deer.append(G.fauna.add("deer", t.ground(v.p.x + 32.0 + i * 3.0, v.p.z + 10.0)))
		var shot := false
		Engine.time_scale = 3.0
		var way := {}
		var had := float(v.food)
		var got := 0.0  # одной ношей: обезьяна сытнее пустого места, но не олень
		for i in 360:
			await t.sec(0.5)  # выстрел и разделка - секунды: раз в три секунды их проскакивали
			for q in G.folk.people:
				if is_instance_valid(q) and q.village == v and not q._steps.is_empty() and q._steps[0].has("track") and is_instance_valid(q._steps[0].track):
					way[q.pname] = "%s %s, до зверя %.0f м" % [q._steps[0].do, (q._steps[0].track as Creature).kind, q.global_position.distance_to((q._steps[0].track as Node3D).global_position)]
			if G.sky.hour() > 17.5:
				G.sky.time -= 0.3
			for q in G.folk.people:
				if is_instance_valid(q) and q.village == v and not q._steps.is_empty() and q._steps[0].has("track") and is_instance_valid(q._steps[0].track) and not shot and q.global_position.distance_to((q._steps[0].track as Node3D).global_position) < 16.0:
					shot = true
					Engine.time_scale = 1.0
					await _see(t, Y, q.global_position + Vector3(0, 1.0, 0), 3, 1.6, "la_hunt")
					Engine.time_scale = 3.0
				if is_instance_valid(q) and q.village == v and not q._steps.is_empty() and q._steps[0].get("carry", "") == "carcass":
					Engine.time_scale = 1.0
					await _see(t, Y, q.global_position + Vector3(0, 1.0, 0), 3, 1.6, "la_carry")
					Engine.time_scale = 3.0
			if shot:  # до выстрела в котёл приносили только рыбу
				got = maxf(got, float(v.food) - had)
			else:
				v.food = minf(float(v.food), 1.0)  # рыбаки наполнят котёл раньше, и охотиться будет незачем
			had = float(v.food)
			if got > 1.0:
				break
		Engine.time_scale = 1.0
		t.ok(shot, "охотник вышел на зверя: %s" % way)
		t.ok(got > 1.0, "добыча в припасах: +%.1f, всего %.1f" % [got, float(v.food)])
	if only.contains("e"):
		v.food = 40.0
		G.sky.time = floorf(G.sky.time) + 0.79
		await t.put(v.fire + Vector3(5, 1, 5))
		for i in 60:
			await t.sec(1.0)
			if i in [15, 35, 55]:
				_who(v)
			if G.folk.people.any(func(q: Person) -> bool: return is_instance_valid(q) and q.village == v and q._dine > 3.0):
				break
		var n := G.folk.people.filter(func(q: Person) -> bool: return is_instance_valid(q) and q.village == v and q._dine > 0.0).size()
		t.ok(n > 0, "ужинают у огня: %d" % n)
		await _see(t, Y, (v.fire as Vector3) + Vector3(0, 0.7, 0), 3.2, 1.8, "la_dine")
	if only.contains("k"):
		await _kitchen(t, Y, v)
	if only.contains("q"):
		await _ask(t, Y, v)
	if only.contains("t"):
		await t.put(v.p + Vector3(9, 1.0, 12))
		await t.sec(4.0)
		await _talk(t, v)
	if only.contains("s"):
		G.sky.time = floorf(G.sky.time) + 1.4
		var s := G.folk.squad
		s.mates.clear()
		var c: Vector3 = await Y._flat(t)
		await t.put(c + Vector3(0, 0.4, 0))
		P.set_physics_process(false)
		for i in Bag.SIZE:
			P.bag.slots[i] = {}
		for i in 3:
			s.mates.append({"village": v.id, "index": 40 + i, "name": "Мирон%d" % i, "trade": "hunt", "role": "", "job": "follow", "work": "hunter", "fed": G.sky.time - Squad.MEAL * 1.6, "use": G.sky.time, "tired": 0.0, "at": G.arr(c), "since": G.sky.time, "near": G.sky.time})
		await t.sec(1.0)
		G.fauna.add("doe", t.ground(c.x + 22.0, c.z))
		Engine.time_scale = 3.0
		for i in 120:  # лань убегает, стрела мимо - тогда идут снова; ждём, пока поедят, и пишем, чем заняты
			await t.sec(2.0)
			if s.mates.all(func(m: Dictionary) -> bool: return G.sky.time - float(m.fed) < Squad.MEAL):
				break
			if i % 20 == 19:
				print("    ", (i + 1) * 2, " с: ", s.mates.map(func(m: Dictionary) -> String:
					var q := s.person(m)
					return "%s %s %s" % [m.job, q.state, q._steps.map(func(e: Dictionary) -> String: return "%s %.0f м" % [e.do, G.flat(e.go - q.global_position).length() if e.go != Vector3.INF else 0.0])] if q else "нет"), " дичь ", G.fauna.list.filter(func(o: Creature) -> bool: return o.global_position.distance_to(c) < 60.0).map(func(o: Creature) -> String: return "%s %.0f м%s" % [o.kind, o.global_position.distance_to(c), " убита" if o.dead else ""]))
		Engine.time_scale = 1.0
		print("    сыты: ", s.mates.map(func(m: Dictionary) -> String: return "%.2f" % (G.sky.time - float(m.fed))))
		t.ok(s.mates.size() == 3 and s.mates.all(func(m: Dictionary) -> bool: return G.sky.time - float(m.fed) < Squad.MEAL * 1.4), "отряд прокормился сам")


## Повара у общего огня: в две закладки хватает на девятерых, поэтому новых костров нет. Отстряпали днём - огонь залит, зола
## выгребена. А когда ртов втрое больше, чем мест, разводят ещё один, не впритирку, и потом заливают.
func _kitchen(t: Node, Y: RefCounted, v: Dictionary) -> void:
	v.food = 60.0
	v.pop = maxi(int(v.pop), 9)
	G.folk._people(v)
	for f in G.fires.list.duplicate():
		if f.global_position.distance_to(v.fire) > 2.0 and f.global_position.distance_to(v.fire) < 40.0:
			G.fires.drop(f)
	var hearth: Fire = G.fires.list.filter(func(f: Fire) -> bool: return f.global_position.distance_to(v.fire) < 2.0)[0]
	hearth.ash = 0
	await t.put(v.fire + Vector3(6, 1, 6))
	var kept := int(v.pop)
	for many: bool in [false, true]:
		v.pop = 9 if not many else 40
		G.sky.time = floorf(G.sky.time) + (11.3 if not many else 35.3) / 24.0
		v.erase("cooks")
		for q in G.folk.people:
			if is_instance_valid(q) and q.village == v and q.brain == null:
				q._drop_steps()
		var busy := {}
		var own := {}
		var meat := 0
		var close := 1e9
		var acts := {}
		var look := false
		var out := false  # залит: следующий добытчик мог прийти с мясом сразу и разжечь снова
		var clean := false
		Engine.time_scale = 2.0
		for i in 130:
			for k in 10:
				await t.sec(0.1)
				for q in G.folk.people:
					if is_instance_valid(q) and q.village == v and q._on and not q._steps.is_empty() and q._steps[0].do in ["quench", "rake"]:
						acts[q._steps[0].do] = true
				out = out or acts.has("quench") and not hearth.lit and hearth.coals <= 0.0
				clean = clean or acts.has("rake") and not hearth.lit and hearth.ash == 0
			G.sky.time = floorf(G.sky.time) + minf(fposmod(G.sky.time, 1.0), 12.9 / 24.0)
			for f in G.fires.list:
				if f.global_position.distance_to(v.fire) > 40.0:
					continue
				var men := Kitchen._at(f)
				for e: Array in men:
					busy[e[0]] = true
				meat = maxi(meat, f.slots.size())
				if f != hearth and f.has_meta("cook"):
					own[f.get_instance_id()] = true
					close = minf(close, f.global_position.distance_to(hearth.global_position))
				if not look and f.slots.size() > 1 and not f.boxed():
					look = true
					Engine.time_scale = 1.0
					await _see(t, Y, f.global_position + Vector3(0, 0.8, 0), 2.6, 1.3, "la_cook")
					Engine.time_scale = 2.0
			for q in G.folk.people:
				if is_instance_valid(q) and q.village == v and q._on and not q._steps.is_empty():
					acts[q._steps[0].do] = true
			if acts.has("rake") and not hearth.lit and hearth.ash == 0 and (not many or not own.is_empty() and G.fires.list.all(func(f: Fire) -> bool: return not f.has_meta("cook"))):
				break
		Engine.time_scale = 1.0
		print("    ртов %d: поваров %d, своих костров %d, на огне до %d кусков, дела %s" % [v.pop, busy.size(), own.size(), meat, acts.keys()])
		t.ok(busy.size() > 0 and meat > 1, "готовят: поваров %d, на вертеле %d куска" % [busy.size(), meat])
		if not many:
			t.ok(own.is_empty(), "мест хватает - нового костра нет")
			if not out or not clean or hearth.fuel <= 0.0:
				print("    горит %s, угли %.0f, дров %.0f, зола %d, занят %s, брошен %s, у огня %s" % [hearth.lit, hearth.coals, hearth.fuel, hearth.ash, Kitchen.held(hearth), hearth.has_meta("spent"), Kitchen._at(hearth)])
				for q in G.folk.people:
					if is_instance_valid(q) and q.village == v and q.global_position.distance_to(v.fire) < 15.0:
						print("      %s: %s, до огня %.1f м, дела %s" % [q.pname, q.state, q.global_position.distance_to(v.fire), q._steps.map(func(e: Dictionary) -> String: return str(e.get("do", "")))])
			t.ok(out, "после готовки огонь залили")
			t.ok(clean, "и золу выгребли")
			t.ok(hearth.lit or hearth.fuel > 0.0 and hearth.ignite(), "разжечь можно снова")
			hearth.put_out()
			hearth.coals = 0.0
		else:
			t.ok(own.size() > 0 and close >= Kitchen.GAP, "сорока мало одного: своих костров %d, ближний в %.1f м" % [own.size(), close])
	v.pop = kept
	# Дальше только правило, когда огонь нужен: повара, что ещё у котла, его бы держали.
	print("    у огня остались: ", Kitchen._at(hearth), " на вертеле ", hearth.slots.size(), " тепло ", snappedf(G.sky.temperature(hearth.global_position), 0.1))
	for q in G.folk.people:
		if is_instance_valid(q) and q.village == v and q.brain == null:
			q._drop_steps()
	hearth.set_meta("cooks", [])
	while not hearth.slots.is_empty():
		hearth.take(0)
	# Вечером у общего огня сидят: его не гасят.
	G.sky.time = floorf(G.sky.time) + 18.0 / 24.0
	hearth.fuel = 300.0
	hearth.ignite()
	t.ok(Kitchen.needed(hearth, null), "вечером общий огонь не гасят")
	G.sky.time = floorf(G.sky.time) + 11.5 / 24.0
	t.ok(not Kitchen.needed(hearth, null), "а днём не нужен")
	hearth.set_meta("hero", true)
	t.ok(Kitchen.needed(hearth, null), "разжёг игрок и стоит рядом - не трогают")
	hearth.remove_meta("hero")
	hearth.put({"id": "meat", "n": 1})
	t.ok(Kitchen.needed(hearth, null), "на огне еда игрока - не трогают")
	hearth.take(0)


## Гонец с просьбой: помог - доброе имя растёт, отказал - падает.
func _ask(t: Node, Y: RefCounted, v: Dictionary) -> void:
	var P := G.player
	G.sky.time = floorf(G.sky.time) + 1.42
	v.food = 1.0
	v.rep = 12
	v.seen = true
	v.erase("asked")
	if P.dead:
		P.respawn()  # у общих костров в прошлой части можно и сгореть
		await t.sec(1.0)
	P.health = 100.0
	for i in Bag.SIZE:
		P.bag.slots[i] = {}
	t.give("bread", ceili(6.0 + 0.6 * int(v.pop)))  # просят по числу ртов
	await t.put(v.p + Vector3(120, 1, 0))
	await t.sec(4.0)
	# Гонец, которого послали ещё от сорока ртов, просил бы втрое больше.
	for o in G.folk.people:
		if is_instance_valid(o) and o.brain is Envoy:
			o.brain.done = true
	Envoy._wait = 5.0
	await t.sec(1.5)
	v.erase("asked")
	Envoy._near = 100.0
	Envoy._wait = 0.0
	await t.sec(0.6)
	var who: Array = G.folk.people.filter(func(q: Person) -> bool: return is_instance_valid(q) and q.brain is Envoy)
	t.ok(who.size() == 1, "послали человека")
	if who.is_empty():
		return
	var q: Person = who[0]
	print("    идти ему ", snappedf(q.global_position.distance_to(P.global_position), 0.1), " м")
	# Из самой деревни сюда больше ста метров: полминуты бегом, а через лес и дольше.
	await t.till(func() -> bool: return not is_instance_valid(q) or (q.brain as Envoy)._met or P.dead, 90.0)
	if P.dead or not is_instance_valid(q) or not (q.brain as Envoy)._met:
		print("    игрок ", P.global_position - v.p, " жив ", not P.dead, " до огня ", G.fires.list.map(func(f: Fire) -> float: return snappedf(f.global_position.distance_to(P.global_position), 0.1)), " гонец ", q.global_position.distance_to(P.global_position) if is_instance_valid(q) else -1.0)
	t.ok((q.brain as Envoy)._met, "дошёл и попросил: %s" % (q.brain as Envoy).label(q).get_slice("\n", 1))
	for i in 10:
		await t.aim(q.global_position + Vector3(0, 1.3, 0))
		if t.has_act("Отдать") > 0:
			break
		await t.sec(0.6)
	print("    ", t.names())
	await t.shot("la_ask")
	var f0 := float(v.food)
	print("    имя ", v.rep, " просит ", (q.brain as Envoy).need, " ртов ", v.pop, " вера ", G.folk.grudge.trust(v))
	await t.do("Отдать")
	await t.sec(0.4)
	t.ok(int(v.rep) > 20 and float(v.food) > f0 + 3.0, "помог: репутация %d, припасов %.1f" % [int(v.rep), float(v.food)])
	G.folk.squad.mates = [{"village": v.id, "stale": 0.0, "name": "а", "job": "follow"}, {"village": "z", "stale": 0.0, "name": "б", "job": "follow"}]
	Envoy.refuse(v, true)
	var ms: Array = G.folk.squad.mates
	t.ok(float(ms[0].stale) > float(ms[1].stale) and float(ms[1].stale) > 0.1, "отказ портит настроение отряду, земляку сильнее: %.2f и %.2f" % [ms[0].stale, ms[1].stale])
	Envoy.refuse(v, false)
	t.ok(float(ms[1].stale) < 0.13, "нечего дать - обиды нет")
	G.folk.squad.mates = []
	t.ok(Envoy.trouble({"id": "x", "pop": 4, "done": [], "food": 30.0, "lost": {"2": {}}}) == "stuff", "без дома просят материал")


## Молва: ударил здесь - дальние узнают по срокам, соседи только от гостей.
func _talk(t: Node, v: Dictionary) -> void:
	var F := G.folk
	F.trial.off = true  # здесь только молва: окрик за мелочь и суд у старосты проверяет run_trial
	F.gossip.acts.clear()
	v.told = {}
	v.rep = 20
	F.gossip.bad(v, "steal", 20)
	t.ok(int(v.rep) == 0 and F.gossip.acts.size() == 1, "на месте узнали сразу: %d" % int(v.rep))
	F.gossip.bad(v, "steal", 20)
	t.ok(int(v.rep) == 0, "за одно и то же дважды подряд не наказывают")
	var near := {"id": "a", "p": v.p + Vector3(300, 0, 0), "rep": 0, "name": "Ближняя", "born": true}
	var far := {"id": "b", "p": v.p + Vector3(1500, 0, 0), "rep": 0, "name": "Дальняя", "born": true}
	var was := G.sky.time
	G.sky.time = was + 2.0
	F.gossip.catch_up(near)
	F.gossip.catch_up(far)
	t.ok(int(near.rep) == 0 and int(far.rep) == 0, "через два дня ещё не знают")
	F.gossip.visit(v, near)
	t.ok(int(near.rep) < -8, "сходили в гости - соседи узнали: %d" % int(near.rep))
	G.sky.time = was + 8.0
	F.gossip.catch_up(far)
	t.ok(int(far.rep) < 0 and int(far.rep) > int(near.rep), "до дальних дошло само и слабее: %d" % int(far.rep))
	var r := int(near.rep)
	F.gossip.visit(v, near)
	t.ok(int(near.rep) == r, "второй раз то же не рассказывают")
	G.sky.time = was
	var r0 := int(v.rep)
	F.feed(v, "bread", 6)
	(v.crew as Crew).gift({"id": "log", "n": 5})
	t.ok(int(v.rep) > r0 + 5 and int(near.rep) == r, "еда и брёвна подняли имя только здесь: %d -> %d" % [r0, int(v.rep)])
	F.gossip.acts.clear()
	# Видели свои: настроение падает, кто-то уходит, слух пойдёт через них.
	var s := F.squad
	s.mates.clear()
	for i in 6:
		s.mates.append({"village": v.id, "index": 40 + i, "name": "Мирон%d" % i, "trade": "hunt", "role": "", "job": "follow", "work": "hunter", "fed": was, "use": was, "tired": 0.0, "at": G.arr(G.player.global_position), "since": was, "near": was})
	await t.sec(2.5)
	F.gossip._calm.clear()
	F.gossip.bad(v, "kill", 40)
	var left: int = 6 - s.mates.size()
	t.ok(s.mates.all(func(m: Dictionary) -> bool: return float(m.get("stale", 0.0)) > 0.5 and Exodus.is_sore(m)), "отряд помрачнел, работает хуже: %.2f" % (Squad.zeal(s.mates[0]) if not s.mates.is_empty() else 0.0))
	t.ok(left > 0 and left < 4 and F.exodus.bands.size() > 0, "после убийства ушли: %d" % left)
	F.exodus.bands.clear()
	F.gossip.acts.clear()
	F.gossip._calm.clear()
	var n: int = s.mates.size()
	F.gossip._note(v, "steal", 3, false)
	t.ok(not (v.told as Dictionary).has(F.gossip.acts[0].id) and n > 0, "деревня о краже без свидетелей пока не знает")
	# Идёт в деревню и сдаёт.
	for m: Dictionary in s.mates:
		m.saw = {"steal": G.sky.time}
	F.gossip._send(v, F.gossip.acts[0])
	var men: Array = s.mates.filter(func(m: Dictionary) -> bool: return m.has("tell"))
	t.ok(men.size() > 0 and men.size() < 3, "сдавать пойдут: %d" % men.size())
	for m: Dictionary in men:
		m.tell.t = 0.0
		s.person(m).global_position = t.ground(v.fire.x + 26.0, v.fire.z) + Vector3(0, 0.4, 0)
	F.gossip._walkers()
	t.ok(men.any(func(m: Dictionary) -> bool: return m.get("away", false)), "отделился: %s" % (s.person(men[0]).brain as Mate).label(s.person(men[0])))
	for i in 40:
		await t.sec(1.0)
		if (v.told as Dictionary).has(F.gossip.acts[0].id):
			break
	t.ok((v.told as Dictionary).has(F.gossip.acts[0].id), "дошёл и сдал")
	(v.told as Dictionary).clear()
	# Где накосячил - далеко: рассказывает в первой встречной.
	var gone: Dictionary = {"id": "zz", "p": v.p + Vector3(4000, 0, 0), "name": "Дальняя", "told": {}}
	F.villages.zz = gone
	for m: Dictionary in s.mates:
		m.erase("tell")
		m.erase("away")
	var mm: Dictionary = s.mates[0]
	mm.tell = {"a": F.gossip.acts[0].id, "v": "zz", "t": 0.0}
	if s.person(mm):
		s.person(mm)._drop_steps()
		s.person(mm).global_position = t.ground(v.fire.x + 22.0, v.fire.z) + Vector3(0, 0.4, 0)
	F.gossip._walkers()
	for i in 40:
		await t.sec(1.0)
		if (v.told as Dictionary).has(F.gossip.acts[0].id):
			break
	t.ok((v.told as Dictionary).has(F.gossip.acts[0].id), "та деревня далеко - рассказал в ближайшей")
	F.villages.erase("zz")
	(v.told as Dictionary).clear()
	for m: Dictionary in s.mates:
		m.erase("tell")
		m.erase("away")
		if s.person(m):
			s.person(m)._drop_steps()
	F.gossip.acts[0].t = G.sky.time - 0.1
	F.gossip.acts[0].k = 10
	for q in G.folk.people:
		if q.village == v and not q.guest and q.state != "sleep":  # спящему не проболтаешься
			for m: Dictionary in s.mates:
				m.saw = {"steal": G.sky.time}
				if s.person(m):
					s.person(m).global_position = q.global_position + Vector3(1.5, 0.3, 0)
			break
	var r1 := int(v.rep)
	for i in 25:
		F.gossip._chatter()
	t.ok(int(v.rep) == r1 - 9, "свои проболтались местным: %d -> %d" % [r1, int(v.rep)])
	F.gossip.acts.clear()
	s.mates.clear()


## Снимок с той стороны, откуда ничто не загораживает.
func _see(t: Node, Y: RefCounted, at: Vector3, far: float, up: float, name: String) -> void:
	for i in 16:
		var o := Vector3(cos(i * 0.4) * far * 1.35, up, sin(i * 0.4) * far * 1.35)
		if G.ray(at, at + o, G.LAYER_TERRAIN | G.LAYER_BUILD | G.LAYER_TREE).is_empty() and G.flora.pick_near(at + o, 1.2).is_empty():
			await Y._look(t, at, o, name)
			return
	await Y._look(t, at, Vector3(far, up, far), name)
