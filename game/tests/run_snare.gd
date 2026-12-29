extends RefCounted
## Силки: рецепты, поставить, приманка, кто попался и кто нет, забрать и отпустить, запись; отряд сам делает, ставит, обходит и собирает;
## охотник деревни. Буквы: h руками, p звери рядом, t по часам, s запись, g отряд, v деревня, l картинка.

var T: Node
var P: Player
var _o: Vector3


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	P = G.player
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.36
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "hptsgv"
	_o = _wood(P.global_position)
	await t.stand(_o + Vector3(0, 0.3, 0))
	await t.sec(4.0)
	if only.contains("h"):
		await _hands()
	if only.contains("p"):
		await _beasts()
	if only.contains("t"):
		await _clock()
	if only.contains("s"):
		await _record()
	if only.contains("g"):
		await _band()
	if only.contains("v"):
		await _village(seed_v)
	if only.contains("l"):
		await _look()


## Опушка: сухо, ровно, до деревни далеко, водятся зайцы.
func _wood(from: Vector3) -> Vector3:
	for i in 900:
		var p := from + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * (60.0 + sqrt(i) * 18.0)
		var h := G.world.top(p.x, p.z)
		if not G.world.biome(p.x, p.z) in [2, 3] or h < 2.0 or G.folk.inside(p, 170.0):
			continue
		var bad := 0.0
		for k in 8:
			for r: float in [6.0, 25.0]:
				var q := p + Vector3(cos(k * PI / 4), 0, sin(k * PI / 4)) * r
				bad = maxf(bad, absf(G.world.top(q.x, q.z) - h) / r + (9.0 if G.world.water_level(q.x, q.z) > -900.0 else 0.0))
		if bad < 0.12:
			return Vector3(p.x, h, p.z)
	return from


func _clear() -> void:
	for c in G.fauna.list.duplicate():
		c.queue_free()
	G.fauna.list.clear()


func _wipe() -> void:
	for q: Snares.Snare in G.snares.list.duplicate():
		G.snares.drop(q)
	_clear()


## Чистое место на земле в стороне far от игрока.
func _bare(far: float) -> Vector3:
	for i in 60:
		var p: Vector3 = T.ground(P.global_position.x + cos(i * 0.7) * far, P.global_position.z + sin(i * 0.7) * far)
		if G.snares.refuse(p, G.terrain.normal(p)) == "" and G.flora.pick_near(p, 1.2).is_empty() and G.ray(P.global_position + Vector3(0, 1.4, 0), p + Vector3(0, 0.3, 0), G.SOLID).is_empty():
			return p
	return Vector3.INF


func _hands() -> void:
	_wipe()
	var made := {}
	for r: Dictionary in Recipes.list:
		if r.out in ["snare", "snare_big"]:
			made[var_to_str(r.need)] = r
			T.ok(r.at == "", "%s делают руками, без верстака: %s" % [Items.title(r.out), r.need])
	T.ok(made.size() == 3, "рецептов силка три")
	for i in Bag.SIZE:
		P.bag.slots[i] = {}
	T.give("snare", 2)
	T.hold("snare")
	T.give("carrot", 3)
	var p := _bare(1.9)
	await T.aim(p)
	T.ok(T.has_act("Поставить") >= 0, "силок в руке, взгляд на землю: %s" % T.names())
	await T.do("Поставить")
	T.ok(G.snares.of("").size() == 1 and P.bag.count("snare") == 1, "поставлен")
	if G.snares.list.is_empty():
		return
	var q := G.snares.list[0]
	T.hold("carrot")
	await T.aim(q.global_position + Vector3(0, 0.2, 0))
	T.ok(T.has_act("Положить приманку") == 0, "морковь в руке: %s" % T.names())
	await T.do("Положить приманку")
	T.ok(q.r.bait == "carrot" and P.bag.count("carrot") == 2, "приманка лежит")
	T.hold("")
	await T.aim(q.global_position + Vector3(0, 0.2, 0))
	T.ok(P.acts.label.contains(Lang.t("Приманка: ")), "подпись: %s" % P.acts.label)
	G.snares.grip(q, "rabbit")
	await T.sec(0.3)
	T.ok(q.alive() and T.has_act("Забрать") >= 0 and T.has_act("Отпустить") >= 0, "живой заяц: %s" % T.names())
	await T.do("Отпустить")
	T.ok(q.r.s == "shut" and G.fauna.list.any(func(c: Creature) -> bool: return c.kind == "rabbit" and c.state == "flee"), "отпущен и удирает")
	_clear()
	await T.do("Насторожить")
	T.ok(q.r.s == "set", "насторожен снова")
	G.snares.grip(q, "rabbit")
	await T.sec(0.3)
	await T.do("Забрать")
	T.ok(P.bag.hand().get("id", "") == "carcass" and P.bag.hand().get("kind", "") == "rabbit" and q.r.s == "shut", "заяц на плече, силок пуст")
	P.bag.slots[P.bag.sel] = {}
	P.bag.touch()
	var big := G.snares.add(_bare(2.0), 0.0, true)
	G.snares.grip(big, "doe")
	await T.sec(0.2)
	await T.aim(big.global_position + Vector3(0, 0.3, 0))
	T.ok(T.has_act("Добить") >= 0 and T.has_act("Забрать") < 0, "косуля жива: %s" % T.names())
	await T.do("Добить")
	await T.sec(0.3)
	T.ok(not big.alive() and T.has_act("Забрать") >= 0, "добита: %s" % T.names())
	var n := 0
	for i in 14:
		var at := _bare(6.0 + i * 2.2)
		if at != Vector3.INF:
			G.snares.add(at, 0.0, false)
			n += 1
	T.ok(G.snares.of("").size() == 10, "больше десяти не поставить: %d" % G.snares.of("").size())
	T.ok(G.snares.refuse(_o, Vector3.UP) != "", "отказ: %s" % G.snares.refuse(_o, Vector3.UP))
	_wipe()


## Звери по-настоящему идут сквозь петлю.
func _beasts() -> void:
	_wipe()
	G.fauna.set_process(false)  # прочая живность не подходит: смотрим на одного зайца
	var p := _bare(24.0)
	var q := G.snares.add(p, 0.0, false, "", "carrot")
	G.snares._slow = 0.0
	await T.sec(1.2)
	T.ok(q.calm, "в 24 м от игрока тихо")
	var got := false
	var s := 0.0
	var came := 0
	while s < 90.0 and not got:
		if G.fauna.list.size() != 1 or G.fauna.list[0].kind != "rabbit":
			_clear()
			var away := (p - P.global_position).normalized().rotated(Vector3.UP, 0.5)
			var c := G.fauna.add("rabbit", T.ground(p.x + away.x * 7.0, p.z + away.z * 7.0) + Vector3(0, 0.2, 0))
			c._t = 0.5
			came += 1
		await T.sec(0.5)
		s += 0.5
		if q.r.s == "set" and q.r.bait == "":
			q.r.bait = "carrot"
		if not G.fauna.list.is_empty() and G.fauna.list[0].state == "idle":
			G.fauna.list[0]._t = minf(G.fauna.list[0]._t, 0.5)  # не ждём, пока наестся травы
		got = q.r.s == "held"
	T.ok(got and q.r.k == "rabbit", "заяц сам пришёл на морковь и попался: за %.0f с, зайцев %d" % [s, came])
	T.ok(G.fauna.list.is_empty(), "пойманный один, второго рядом не осталось")
	_wipe()
	# Кабан рвёт, а стоящего у костра обходят.
	q = G.snares.add(p, 0.0, true)
	G.snares._slow = 0.0
	await T.sec(0.2)
	var b := G.fauna.add("boar", p + Vector3(1.5, 0.2, 0))
	b.state = "walk"
	b._goal = p - Vector3(4, 0, 0)
	b._t = 9.0
	await T.till(func() -> bool: return q.r.s != "set", 8.0)
	T.ok(q.r.s == "torn" and is_instance_valid(b) and not b.dead, "кабан порвал петлю и ушёл: %s" % q.r.s)
	_wipe()
	var near := G.snares.add(_bare(4.0), 0.0, false, "", "carrot")
	G.snares._slow = 0.0
	await T.sec(1.3)
	var c := G.fauna.add("rabbit", near.global_position + Vector3(6, 0.2, 0))
	T.ok(not near.calm and G.snares.lure(c) == Vector3.INF, "рядом с человеком приманка не зовёт")
	# Бегом через силок - споткнёшься.
	_clear()
	P.health = 100.0
	P.energy = 100.0
	await T.aim(near.global_position)
	P.want_run = true
	P.stick = Vector2(0, -1)
	await T.till(func() -> bool: return near.r.s != "set", 4.0)
	P.stick = Vector2.ZERO
	P.want_run = false
	T.ok(near.r.s == "shut" and P.health < 100.0 and P.health > 90.0, "бегом запнулся: %s, здоровья %.0f" % [near.r.s, P.health])
	await T.stand(_o + Vector3(0, 0.3, 0))
	_wipe()
	G.fauna.set_process(true)


## Сутки сном: с приманкой у кустов ловит, у костра - нет.
func _clock() -> void:
	_wipe()
	var good := 0
	var bare := 0
	var fire := 0
	var f := G.fires.make(T.ground(_o.x + 3, _o.z), "pile")
	f.lit = true
	for i in 12:
		_wipe()
		f.lit = true
		var a := G.snares.add(_bare(26.0 + i), 0.0, false, "", "carrot")
		a.r.place = 0.9
		var b := G.snares.add(_bare(32.0 + i), 0.0, false)
		b.r.place = 0.0
		var c := G.snares.add(T.ground(f.global_position.x + 5.0, f.global_position.z), 0.0, false, "", "carrot")
		c.r.place = 0.9
		var caught := [false, false, false]
		for h in 24:
			G.sky.time += Snares.HOUR
			f.lit = true
			for q: Snares.Snare in [a, b, c]:
				q.r.tick = G.sky.time - Snares.HOUR * 2.0
				q.r.bt = G.sky.time
				if q.r.s == "set":
					G.snares._by_clock(q)
			for k in 3:
				caught[k] = caught[k] or [a, b, c][k].r.s == "held"
		good += int(caught[0])
		bare += int(caught[1])
		fire += int(caught[2])
	T.ok(good >= 8, "за двое суток у кустов с приманкой ловит в %d из 12" % good)
	T.ok(bare < good, "в голом поле без приманки реже: %d из 12" % bare)
	T.ok(fire == 0, "у костра - ни разу: %d из 12" % fire)
	G.fires.drop(f)
	# Не проверял неделю: свежего не осталось.
	_wipe()
	var left := 0
	for i in 9:
		var q := G.snares.add(_bare(20.0 + i * 2.5), 0.0, false)
		G.snares.grip(q, "rabbit")
		q.r.ct = G.sky.time
		q.r.tick = G.sky.time
	G.sky.time += 3.0
	for q in G.snares.list:
		G.snares._by_clock(q)
		left += int(q.r.s == "held" and not q.rotten())
	T.ok(left == 0, "через трое суток добычи нет: свежих %d из %d" % [left, G.snares.list.size()])
	_wipe()


func _record() -> void:
	_wipe()
	var a := G.snares.add(_bare(8.0), 0.4, false, "", "berries")
	var b := G.snares.add(_bare(12.0), 1.0, true)
	G.snares.grip(b, "deer", 0.3)
	var raw := var_to_bytes(G.snares.save())
	var was := [a.global_position, b.global_position]
	_wipe()
	G.snares.restore(bytes_to_var(raw))
	await T.sec(0.3)
	T.ok(G.snares.list.size() == 2 and G.snares.list[0].r.bait == "berries" and G.snares.list[1].r.k == "deer", "запись вернула оба силка")
	T.ok(G.snares.list[0].global_position.distance_to(was[0]) < 0.01 and G.snares.list[1]._prey != null, "на тех же местах, олень в петле")
	_wipe()


func _hire(s: Squad, v: Dictionary, n: int) -> void:
	for i in n:
		s.mates.append({"village": v.id, "index": 400 + i, "name": ["Егор", "Лука", "Марк"][i % 3], "trade": "hunt", "role": "", "job": "follow", "work": "farmer", "fed": G.sky.time + 9.0, "use": G.sky.time, "tired": 0.0, "at": G.arr(P.global_position + Vector3(2 + i, 0.5, 2))})


func _band() -> void:
	_wipe()
	var s := G.folk.squad
	var v: Dictionary = G.folk.around(P.global_position, 3)[0]
	G.sky.time = floorf(G.sky.time) + 1.42
	_hire(s, v, 3)
	await T.sec(3.0)
	T.ok(s.mates.all(func(m: Dictionary) -> bool: return s.person(m) != null), "отряд рядом")
	s.depot = T.ground(_o.x + 3.0, _o.z)
	s.camp = {"at": _o, "huts": 0, "ids": [], "fire": true, "lent": true}
	s.store = {}
	s.order({}, "snare", true)
	T.ok(s.mates.all(func(m: Dictionary) -> bool: return m.job == "snare"), "приказ принят и с пустым запасом")
	Engine.time_scale = 3.0
	var seen := {}
	for i in 200:
		await T.sec(3.0)
		_clear()
		for id: String in s.store:
			seen[id] = true
		for m: Dictionary in s.mates:
			m.fed = G.sky.time
		if G.sky.hour() > 15.0:
			G.sky.time -= 0.2
			for q in G.snares.list:
				q.r.tick = G.sky.time
				q.r.seen = G.sky.time
		if G.snares.of("@squad").size() >= 2:
			break
	T.ok(G.snares.of("@squad").size() >= 2, "из ничего добыли волокно и палки, сделали и поставили: %d, в запасе бывало: %s" % [G.snares.of("@squad").size(), ", ".join(seen.keys())])
	var far := G.snares.of("@squad").map(func(q: Snares.Snare) -> String: return "%.0f" % G.flat(q.global_position - _o).length())
	T.ok(G.snares.of("@squad").all(func(q: Snares.Snare) -> bool: return G.flat(q.global_position - _o).length() > 24.0 and G.flat(q.global_position - _o).length() < 90.0), "вокруг лагеря: %s м" % ", ".join(far))
	if G.snares.of("@squad").is_empty():
		Engine.time_scale = 1.0
		return
	# Утро: обход.
	G.sky.time = floorf(G.sky.time) + 1.27
	for q in G.snares.of("@squad"):
		q.r.tick = G.sky.time
		q.r.seen = G.sky.time - 0.5
		q.r.s = "set"
	var one := G.snares.of("@squad")[0]
	G.snares.grip(one, "rabbit")
	var food := s.count("meat") + s.count("food")
	var brought := false
	for i in 80:
		await T.sec(2.0)
		for c in G.fauna.list.duplicate():
			if c.dead and c.kind == "rabbit" and c.global_position.distance_to(s.depot) < 9.0:
				brought = true
			elif not c.dead:
				G.fauna.list.erase(c)
				c.queue_free()
		if G.sky.hour() > 9.0:
			G.sky.time -= 0.08
		if brought or s.count("meat") > food:
			break
	T.ok(brought or s.count("meat") > food, "обошли и принесли зайца к запасу")
	T.ok(is_instance_valid(one) and one.r.s == "set", "силок снова насторожен")
	# Снимают лагерь - собирают силки.
	var had := G.snares.of("@squad").size()
	var kept := s.count("snare") + s.count("snare_big")
	s.strike_camp()
	T.ok(s.mates.any(func(m: Dictionary) -> bool: return m.job == "unsnare"), "кто-то пошёл собирать")
	for i in 100:
		await T.sec(2.0)
		_clear()
		if G.snares.of("@squad").is_empty():
			break
	T.ok(G.snares.of("@squad").is_empty() and s.count("snare") + s.count("snare_big") >= kept + 1, "собрали %d, в запасе силков %d" % [had, s.count("snare") + s.count("snare_big")])
	await T.sec(4.0)
	T.ok(s.mates.all(func(m: Dictionary) -> bool: return m.job == "follow"), "и вернулись к игроку: %s" % ", ".join(s.mates.map(func(m: Dictionary) -> String: return m.job)))
	Engine.time_scale = 1.0
	s.mates.clear()
	_wipe()


func _village(_seed: int) -> void:
	_wipe()
	var v: Dictionary = G.folk.around(P.global_position, 3)[0]
	v = load("res://tests/run_towns.gd").alive(8, func(q: Dictionary) -> bool: return Fate.birth(q) == 1)  # в селе на сто ртов зайца в припасах не разглядеть
	G.sky.time = floorf(G.sky.time) + 1.36
	await T.put(v.p + Vector3(9, 1.0, 12))
	await T.sec(10.0)
	var crew: Crew = v.get("crew")
	var man: Person = null
	for q in G.folk.people:
		if is_instance_valid(q) and q.village == v and not q.guest and q.brain == null and (man == null or q.role == "hunter"):
			man = q
	T.ok(crew != null and man != null, "деревня на месте, охотник есть")
	if crew == null or man == null:
		return
	man.role = "hunter"
	Engine.time_scale = 3.0
	var goal := Vector3.INF
	for i in 40:
		var food_: bool = not man._steps.is_empty() and man._steps[0].do in ["cut", "drop"] and i > 0  # разделывает тушу: бросит - его же к ней и позовут снова
		if not crew._taken.has("snare") and not food_:
			if goal != Vector3.INF:
				print("    не поставил у %s: до места %.0f м, помеха «%s», тревога %s, дела %s" % [goal.round(), G.flat(man.global_position - goal).length(), G.snares.refuse(goal, Vector3.UP, str(v.id)), man.alarm, man._steps.map(func(d: Dictionary) -> String: return str(d.do))])
			man._drop_steps()  # охоту и прочее бросает: ждём именно силок
			v.erase("snare_t")
			var st := Trapper.village(crew, man)
			goal = st[-1].go if not st.is_empty() else Vector3.INF
			if not st.is_empty():
				man.assign(st)
		await T.sec(3.0)
		if i % 5 == 0:
			print("    охотник: ", man.state, ", дел ", man._steps.map(func(d: Dictionary) -> String: return "%s %.0f м" % [d.do, G.flat(d.go - man.global_position).length() if d.go != Vector3.INF else 0.0]), ", занято ", crew._taken.keys(), ", ждать ", snappedf(G.sky.time - float(v.get("snare_t", -9.0)), 0.001), ", место ", Trapper.spot(v.fire, 38.0, 78.0, str(v.id)) != Vector3.INF)
		if not G.snares.of(str(v.id)).is_empty():
			break
	Engine.time_scale = 1.0
	var mine := G.snares.of(str(v.id))
	T.ok(not mine.is_empty(), "охотник поставил силок у околицы: %s" % (", ".join(mine.map(func(q: Snares.Snare) -> String: return "%.0f м от огня" % G.flat(q.global_position - (v.fire as Vector3)).length()))))
	if mine.is_empty():
		return
	G.snares.grip(mine[0], "rabbit")
	v.food = Larder.food(v) - 8.0  # полный амбар больше не вместит
	var food := Larder.food(v)
	var hide := int(v.stock.get("hide", 0))
	mine[0].r.seen = G.sky.time - 0.9
	man.assign(Trapper.village(crew, man))
	Engine.time_scale = 3.0
	# Снятый силок насторожен заново, и пока зверя несут и жарят, в него мог попасться другой: смотрим, как снял и донёс первого.
	var took := [false, false]
	var log_ := []
	var t0 := Time.get_ticks_msec()
	var brought: bool = await T.till(func() -> bool:
		var now_: String = "%s, силок %s, тревога %s" % [man._steps.map(func(d: Dictionary) -> String: return str(d.do) + (" к добыче" if d.get("prey", false) else "")), mine[0].r.s, man.alarm.get("do", "-")]
		if log_.is_empty() or (log_[-1] as String).get_slice(" с: ", 1) != now_:
			log_.append("%.1f с: %s" % [(Time.get_ticks_msec() - t0) / 1000.0, now_])
		took[0] = took[0] or mine[0].r.s != "held"
		took[1] = took[1] or took[0] and man._load.visible and not man._steps.is_empty() and man._steps[0].get("prey", false)
		# Донёс - значит, шкура в лавке, а мясо в припасах или жарится у него же на вертеле: оттуда оно идёт в припас по куску.
		return took[1] and int(v.stock.get("hide", 0)) > hide and (Larder.food(v) > food or man._steps.any(func(d: Dictionary) -> bool: return d.do == "cook")) and not man._steps.any(func(d: Dictionary) -> bool: return d.get("prey", false)), 60.0)
	Engine.time_scale = 1.0
	if not brought:
		for l: String in log_:
			print("      ", l)
	T.ok(brought, "добычу снял и отнёс в припас: %.1f -> %.1f, силок %s, дела %s, до силка %.0f м" % [food, Larder.food(v), mine[0].r.s, man._steps.map(func(d: Dictionary) -> String: return str(d.do)), man.global_position.distance_to(mine[0].global_position)])
	# Обчистить чужой - кража, если видели.
	var rep := int(v.rep)
	G.snares.grip(mine[0], "rabbit")
	await T.put(mine[0].global_position + Vector3(1.2, 0.4, 0))
	man.global_position = mine[0].global_position + Vector3(3, 0.2, 2)
	for i in Bag.SIZE:
		P.bag.slots[i] = {}
	P.bag.touch()
	await T.sec(0.5)
	G.snares.collect(mine[0])
	await T.sec(0.5)
	T.ok(int(v.rep) < rep or G.folk.gossip.acts.any(func(a: Dictionary) -> bool: return a.v == v.id and a.what == "steal") or not G.folk.trial.now.is_empty(), "чужой силок обчистил на глазах - кража: имя %d -> %d" % [rep, int(v.rep)])


func _look() -> void:
	_wipe()
	G.hud.visible = false
	var p := _bare(3.0)
	var i := 0
	for q: Array in [["set", "carrot", false, ""], ["held", "", false, "rabbit"], ["shut", "", false, ""], ["torn", "", false, ""], ["held", "", true, "doe"]]:
		_wipe()
		var s := G.snares.add(p, 0.6, q[2], "", q[1])
		if q[0] == "held":
			G.snares.grip(s, q[3])
		else:
			s.r.s = q[0]
			s.show_()
		var f := (p - P.global_position) * Vector3(1, 0, 1)
		await T.put(p - f.normalized() * (1.5 if not q[2] else 2.6) + Vector3(0, 0.05, 0))
		P.want_crouch = true
		await T.sec(1.2)
		await T.aim(p + Vector3(0, 0.22 if not q[2] else 0.5, 0))
		await T.shot("k_snare_%d" % i)
		i += 1
	P.want_crouch = false
	G.hud.visible = true
