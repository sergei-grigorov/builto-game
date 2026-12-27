extends RefCounted
## Друг врага: деревня узнаёт, что игрок помогает её противнику. Буквы: k - молва, доброе имя и найм, a - просят уйти, b - бьют,
## s - грабёж: отдал всё, p - откупился и промолчал, f - отказался, h - свои рядом, d - на дороге и до смерти, c - жалоба и
## возврат, l - сохранение.

var v: Dictionary  # деревня, где стоит игрок
var pal: Dictionary  # её враг, а игроку друг


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	var P := G.player
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "kabspfhdcl"
	v = load("res://tests/run_towns.gd").alive(10)
	for q in G.folk.around(v.p, 4):
		if pal.is_empty() and not is_same(q, v) and not q.has("empty") and not q.get("wild", false):
			pal = q
	if pal.is_empty():
		pal = G.folk.around(v.p, 4).filter(func(q: Dictionary) -> bool: return not is_same(q, v))[0]
	Ages.hurry(pal)
	pal.born = true
	pal.seen = true
	if Kin.size(pal) < 7:
		Kin.found(pal, 7)  # в хуторе людей горстка: разойдутся посреди проверки, и войны как не было
	pal.pop = maxi(int(pal.pop), 7)
	pal.doom = 1e9
	await t.put(v.p + Vector3(9, 1.0, 12))
	await t.sec(6.0)
	v.pop = 10
	v.tier = 1
	G.folk._people(v)
	await t.sec(1.5)
	t.ok(G.folk.people.size() >= 6, "деревня %s, людей %d, враг ей %s" % [v.name, G.folk.people.size(), pal.name])
	G.folk.war._tick = 1e9  # своей войны и набегов посреди проверки не надо
	G.folk.trek._tick = 1e9
	for k in only:
		_clean()
		match k:
			"k": await _word(t)
			"a": await _weak(t)
			"b": await _mid(t)
			"s": await _all(t)
			"p": await _part(t)
			"f": await _fight(t)
			"h": await _mates(t)
			"d": await _road(t)
			"c": await _claim(t)
			"l": await _keep(t)


## Начать с чистого листа: война объявлена только что, игрок здоров, никто ни о чём не слышал.
func _clean() -> void:
	var F := G.folk
	if F.grudge.row:
		F.grudge.row.finish("off")
	F.grudge.row = null
	for q in F.people:
		if is_instance_valid(q):
			if q.brain is Grudge.Bully:
				q.brain = null
			q._angry = 0.0
			q.hp = 60.0
	G.hud.close()
	F.gossip.good.clear()
	F.gossip.acts.clear()
	F.war.wars.clear()
	F.war.raid = {}
	F.grudge.robbed = {}
	F.grudge.avenge = {}
	F.grudge.news.clear()
	F.grudge._hush.clear()
	F.grudge._in.clear()
	for w: Dictionary in [v, pal]:
		for k: String in ["spite", "truce", "spurn", "loot", "loot_c", "loot_by", "proud", "lord", "wanted", "banned", "feuds"]:
			w.erase(k)
		w.rep = 0
		w.kind = 0.0
		w.thank = 0.0
		w.told = {}
		w.coins = 100
	F.war.declare(v, pal, "проба")
	F.war.wars[0].next = 1e9
	G.player.health = 100.0
	G.player.velocity = Vector3.ZERO
	Grudge.strip()
	F.grudge._mem.clear()
	G.sky.time = floorf(G.sky.time) + 0.42


## Помочь врагу на k добрых дел и рассказать об этом здесь.
func _aid(k: float, told := true) -> void:
	G.folk.gossip.aid(pal, k)
	if told:
		for a: Dictionary in G.folk.gossip.good:
			v.told[a.id] = 1.0
	G.folk.grudge._mem.clear()


func _fill(t: Node) -> void:
	t.give("coin", 40)
	t.give("ingot_iron", 3)
	t.give("bread", 4)
	t.give("cloth", 6)
	t.give("axe_stone", 1)
	t.give("plank", 10)


func _home(t: Node) -> void:
	await t.stand(v.fire + Vector3(7, 0.6, 7))
	await t.stand(t.open(v.fire + Vector3(7, 0.6, 7)))
	# После смерти игрок очнулся далеко, и деревня разошлась: пока люди снова не на улицах, выйти к нему некому.
	await t.till(func() -> bool: return not Grudge.hands(v).is_empty(), 30.0)


func _begin(t: Node, lvl: int) -> Grudge.Row:
	await _home(t)
	var g := G.folk.grudge
	if g.row != null and g.row.over:
		g.row = null  # прежняя ссора кончилась, её просто ещё не убрали
	var busy := g.row != null
	var men := Grudge.hands(v).size()
	if not g.start(v, lvl):
		t.ok(false, "вышли к игроку: обида %d, идёт другая %s, людей %d из %d, враг «%s», память %s, до деревни %.0f м, войны %s, рассказано %s" % [lvl, busy, men, G.folk.people.size(), g._mood(v).foe, G.folk.gossip.good, G.flat(v.p).distance_to(G.flat(G.player.global_position)), G.folk.war.wars, v.get("told")])
		print("    люди: ", G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and q.village == v).map(func(q: Person) -> Array: return [q.state, q.brain, q.hp, q.kid, q.guest, q._steps.size()]))
	else:
		t.ok(true, "вышли к игроку")
	if g.row == null:
		print("    враг %s: людей %d, брошен %s, уходят %s" % [pal.name, Kin.size(pal), pal.has("empty"), pal.has("ebb")])
	return G.folk.grudge.row


# --- молва


func _word(t: Node) -> void:
	var F := G.folk
	var g := F.grudge
	F.thanks(pal, 12.0, "stuff")
	t.ok(int(pal.rep) == 12, "честному имя растёт целиком: %d" % int(pal.rep))
	t.ok(F.gossip.good.size() == 1, "помощь запомнена")
	t.ok(int(g.mood(v).raw) == Grudge.NONE, "враг ещё не слышал - незнакомец")
	var men := Grudge.hands(v)
	t.ok(not g.scowl(men[0]) and g.word(v) == "" and not g.shuns(v), "незнакомца встречают как всех")
	v.met = -9.0
	g._in[v.id] = 99.0
	t.ok(not g.ripe(v, 10.0), "незнакомца не трогают")
	# Слух идёт, но не сразу.
	F.gossip.catch_up(v)
	t.ok(not v.told.has(F.gossip.good[0].id), "в тот же час не знают")
	F.gossip.good[0].t = G.sky.time - 3.0
	F.gossip.catch_up(v)
	g._mem.clear()
	t.ok(v.told.has(F.gossip.good[0].id) and int(g.mood(v).raw) >= Grudge.GRUMBLE, "через три дня дошло: %s" % [g.mood(v)])
	# Сила обиды.
	var lv := []
	for k: float in [1.0, 2.0, 4.0]:
		F.gossip.good.clear()
		_aid(k)
		lv.append(int(g.mood(v).lvl))
	t.ok(lv == [Grudge.ASK, Grudge.BEAT, Grudge.ROB], "три силы обиды: %s" % [lv])
	t.ok(g.ripe(v, 10.0) and g.shuns(v) and g.dear(v) > 1.2 and g.word(v).contains(pal.name), "не торгуют и говорят почему: %s" % g.word(v))
	t.ok(g.refusal(men[0]) != "", "в отряд не идут: %s" % g.refusal(men[0]))
	v.met = G.sky.time
	t.ok(not g.ripe(v, 10.0), "в первый день не трогают")
	v.met = -9.0
	v.rep = 60
	g._mem.clear()
	t.ok(int(g.mood(v).lvl) < Grudge.ROB, "доброе имя здесь смягчает: %s" % [g.mood(v)])
	v.rep = 0
	G.sky.time += 11.0
	g._mem.clear()
	t.ok(int(g.mood(v).raw) == Grudge.NONE, "через одиннадцать дней забыли")
	G.sky.time -= 11.0  # тем же кадром назад: иначе деревни проживут эти дни и сами помирятся
	# Дружба сама по себе новость.
	F.gossip.good.clear()
	pal.rep = 70
	g._pal = 0.0
	g._pals()
	t.ok(F.gossip.good.size() == 1 and F.gossip.good[0].v == pal.id, "о дружбе говорят и без новых дел")
	# И нашим, и вашим.
	_clean()
	F.thanks(pal, 24.0, "stuff")
	for a: Dictionary in F.gossip.good:
		v.told[a.id] = 1.0
	v.rep = 0
	g._mem.clear()
	F.thanks(v, 24.0, "stuff")
	t.ok(int(v.rep) > 0 and int(v.rep) < 20, "двуличному та же помощь даёт меньше: %d против 24" % int(v.rep))
	t.ok(int(g.mood(v).lvl) == Grudge.GRUMBLE, "помогал обеим - только ворчат: %s" % [g.mood(v)])
	v.rep = 40
	v.kind = 1.0
	g._mem.clear()
	var sly := Squad.chance(v)
	var yes := 0
	var no := ""
	for q in men:
		if F.elder.is_chief(q) or Kin.is_old(q.village, q.index):
			continue  # глава и старики отказывают по своей причине
		yes += int(Squad.willing(q))
		if not Squad.willing(q):
			no = F.squad.can_hire(q)
	t.ok(no in [Grudge.both(men[0]), Lang.t("И нашим, и вашим... Не, не пойду"), Lang.t("Сегодня ты за нас, завтра за них. Нет, я лучше дома"), Lang.t("Определись сперва, чей ты, а потом людей зови")], "так и говорят: %s" % no)
	var third := {"id": "x", "pop": 10, "rep": 40, "kind": 1.0}
	var plain := Squad.chance(third)
	t.ok(sly < plain * 0.65, "в отряд идут реже: %.2f против %.2f" % [sly, plain])
	t.ok(is_equal_approx(g.trust(third), 1.0), "в других деревнях всё как обычно")
	# Накормить голодных - не то же, что строить и вооружать.
	_clean()
	F.thanks(pal, 24.0, "food")
	for a: Dictionary in F.gossip.good:
		v.told[a.id] = 1.0
	g._mem.clear()
	F.thanks(v, 24.0, "food")
	t.ok(int(v.rep) >= 17, "помощь голодным портит имя слабее: %d" % int(v.rep))
	F.war.peace(v, pal)
	g._mem.clear()
	v.rep = 0
	v.thank = 0.0
	F.thanks(v, 12.0, "stuff")
	t.ok(int(v.rep) == 12 and is_equal_approx(g.lure(v), 1.0), "после мира как прежде: %d" % int(v.rep))
	# Деревни без номера (торговцы в море) счёту не мешают.
	F.thanks({"rep": 0}, 3.0, "stuff")
	# Торговля с борта - тоже помощь, оружие и железо весят вдвое.
	_clean()
	var o := Freight.Order.new()
	o.v = pal
	o.mine = true
	F.freight._receive(o, {"id": "cloth", "n": 5, "w": 60, "in": false})
	var one := float(F.gossip.good[0].k)
	F.freight._receive(o, {"id": "ingot_iron", "n": 4, "w": 60, "in": false})
	t.ok(is_equal_approx(one, 0.6) and is_equal_approx(float(F.gossip.good[0].k), 1.8), "товар с борта на счету: %.1f и %.1f" % [one, float(F.gossip.good[0].k)])
	o.mine = false
	F.freight._receive(o, {"id": "cloth", "n": 5, "w": 0, "in": false})
	t.ok(is_equal_approx(float(F.gossip.good[0].k), 1.8), "чужие рейсы не в счёт")
	var fair := [Market.ask(v, "cloth", 3), Market.bid(v, "cloth", 3)]
	_aid(1.5)
	t.ok(Market.ask(v, "cloth", 3) > fair[0] and Market.bid(v, "cloth", 3) < fair[1], "другу врага дороже: %s и %d, %d" % [fair, Market.ask(v, "cloth", 3), Market.bid(v, "cloth", 3)])


# --- просят уйти


func _weak(t: Node) -> void:
	# Само собой: слышали, намозолил глаза - подойдут без всяких приказов.
	_aid(1.0)
	await _home(t)
	v.met = -9.0
	# При просителе не нападают: ждут, пока уйдёт. Здесь его отпускаем сразу.
	var beg := G.folk.people.filter(func(q: Person) -> bool: return is_instance_valid(q) and q.brain is Envoy)
	print("    просителей рядом: %d, можно ли сейчас: %s" % [beg.size(), G.folk.grudge._may()])
	t.ok(beg.is_empty() or not G.folk.grudge._may(), "при просителе не подходят")
	for q: Person in beg:
		q.brain.done = true
	for w: Dictionary in [v, pal]:
		w.food = 60.0
		w.asked = G.sky.time
	await t.sec(0.5)
	Engine.time_scale = 4.0
	t.ok(await t.till(func() -> bool: return G.folk.grudge.row != null, 40.0), "подошли сами: %s, войн %d" % [G.folk.grudge._in, G.folk.war.wars.size()])
	Engine.time_scale = 1.0
	_clean()
	_aid(1.0)
	var r := await _begin(t, G.folk.grudge.plan(v))
	t.ok(r.lvl == Grudge.ASK and r.men.size() == 1, "слабая обида: подходит один")
	Engine.time_scale = 2.0
	t.ok(await t.till(func() -> bool: return r.step == "say", 30.0), "подошёл и сказал: %s" % r.said)
	Engine.time_scale = 1.0
	await t.aim(r.men[0].global_position + Vector3(0, 1.2, 0))
	print("    ", t.names())
	t.ok(t.has_act("Ладно, ухожу") >= 0, "можно согласиться")
	await t.shot("gr_ask")
	# Стоит на месте: второй раз жёстче.
	r._still = 99.0
	await t.sec(0.4)
	t.ok(r._warned and r.step == "say" and G.player.health > 90.0, "второй раз жёстче: %s" % r.said)
	# Уходит за околицу - провожают и отстают.
	var out := ((G.player.global_position - (v.p as Vector3)) * Vector3(1, 0, 1)).normalized()
	await t.stand(v.p + out * 50.0 + Vector3(0, 0.6, 0))
	await t.sec(0.6)
	t.ok(r.end == "left" and not v.has("spurn"), "ушёл - отстали: %s" % r.end)
	await t.sec(1.6)
	t.ok(G.folk.grudge.row == null and G.sky.time < float(v.spite), "сегодня больше не подойдут")
	# В другой раз упёрся: доходит до кулаков.
	_clean()
	_aid(1.0)
	r = await _begin(t, Grudge.ASK)
	Engine.time_scale = 2.0
	await t.till(func() -> bool: return r.step == "say", 30.0)
	Engine.time_scale = 1.0
	r._warned = true
	r._still = 99.0
	await t.sec(0.3)
	t.ok(r.lvl == Grudge.BEAT and r.step == "fight" and v.has("spurn"), "не ушёл - до кулаков: %s" % r.said)
	r.finish("beaten")
	t.ok(G.folk.grudge.plan(v) == Grudge.BEAT, "в следующий раз просить не станут")


# --- бьют


func _mid(t: Node) -> void:
	_aid(2.2)
	var r := await _begin(t, G.folk.grudge.plan(v))
	t.ok(r.lvl == Grudge.BEAT and r.men.size() <= 2, "средняя обида: задирают %d" % r.men.size())
	Engine.time_scale = 2.0
	t.ok(await t.till(func() -> bool: return r.step == "fight", 40.0), "началось: %s" % r.said)
	await t.till(func() -> bool: return r._hits > 0 or r.end != "", 20.0)
	await t.aim(r.men[0].global_position + Vector3(0, 1.2, 0))
	print("    ", t.names())
	await t.shot("gr_beat")
	t.ok(await t.till(func() -> bool: return r.end != "", 60.0), "кончилось: %s, ударов %d, здоровья %d" % [r.end, r._hits, int(G.player.health)])
	Engine.time_scale = 1.0
	t.ok(not G.player.dead and G.player.health > 15.0 and G.player.health < 100.0, "побили, но не насмерть")
	t.ok(r.men.all(func(q: Variant) -> bool: return not is_instance_valid(q) or (q as Person)._want_tool() == "" or q.brain == null), "без оружия")


# --- грабят


func _demand(t: Node) -> Grudge.Row:
	_aid(4.0)
	_fill(t)
	var r := await _begin(t, G.folk.grudge.plan(v))
	Engine.time_scale = 2.0
	var ok: bool = await t.till(func() -> bool: return r.step == "demand", 50.0)
	Engine.time_scale = 1.0
	t.ok(ok and r.lvl == Grudge.ROB, "обступили втроём-вчетвером: %d, %s" % [r.men.size(), r.said])
	return r


func _all(t: Node) -> void:
	var P := G.player
	var r := await _demand(t)
	t.ok(G.hud.name_open == "rob", "экран выбора")
	await t.sec(1.6)
	await t.shot("gr_choice")
	G.hud.close()
	await t.aim(r.men[0].global_position + Vector3(0, 1.2, 0))
	await t.shot("gr_ring")
	print("    ", t.names())
	t.ok(r.step == "demand", "закрыл экран - ждут ответа дальше")
	t.ok(await t.do("Ответить") and G.hud.name_open == "rob", "к разговору можно вернуться")
	var food := Larder.food(v)
	r.give_all()
	t.ok(P.bag.slots.all(func(s: Dictionary) -> bool: return s.is_empty()) and P.bag.left.is_empty(), "рюкзак и пояс пусты")
	t.ok(not P.dead and not G.hud.is_open() and r.end == "gave", "жив, отпустили")
	t.ok(int(v.coins) == 140 and int(v.stock.get("cloth", 0)) >= 3 and (v.loot as Array).any(func(s: Dictionary) -> bool: return s.id == "axe_stone") and Larder.food(v) >= food, "добро перешло деревне: %s" % [v.loot])
	await t.sec(2.0)
	v.met = -9.0
	v.erase("spite")
	G.folk.grudge._in[v.id] = 99.0
	t.ok(not G.folk.grudge.ripe(v, 10.0), "несколько дней не трогают")
	G.sky.time += 4.2
	G.folk.grudge._mem.clear()
	_aid(4.0)
	t.ok(G.folk.grudge.ripe(v, 10.0), "а потом срок выйдет")


func _part(t: Node) -> void:
	var P := G.player
	var r := await _demand(t)
	var was := Grudge.worth()
	var list := Grudge.portion(r.share())
	t.ok(list[0][0] == "coin", "сперва монеты: %s" % [list])
	r.pay()
	t.ok(r.end == "paid" and Grudge.worth() < was and Grudge.worth() > was * 0.2 and P.bag.count("axe_stone") == 1, "откупился частью: было на %d, осталось на %d" % [int(was), int(Grudge.worth())])
	v.rep = 50
	var cheap := r.share()
	v.rep = 0
	t.ok(cheap < r.share(), "доброе имя сбавляет цену: %.2f против %.2f" % [cheap, r.share()])
	# Молчал двадцать секунд - берут сами.
	_clean()
	r = await _demand(t)
	was = Grudge.worth()
	r.left = 0.2
	await t.sec(0.6)
	t.ok(r.end == "paid" and Grudge.worth() < was and not P.dead and not G.hud.is_open(), "промолчал - взяли сами: %d из %d" % [int(was - Grudge.worth()), int(was)])
	# Побежал: гонятся недолго.
	_clean()
	r = await _demand(t)
	r.flee()
	t.ok(r.step == "fight" and not G.hud.is_open(), "побежал - гонятся")
	var out := ((P.global_position - (v.p as Vector3)) * Vector3(1, 0, 1)).normalized()
	await t.stand(P.global_position + out * 27.0 + Vector3(0, 0.6, 0))
	t.ok(await t.till(func() -> bool: return r.end != "", 20.0) and r.end == "fled", "отстали: %s" % r.end)


func _fight(t: Node) -> void:
	var P := G.player
	var r := await _demand(t)
	t.hold("axe_stone")
	r.refuse()
	t.ok(r.step == "fight", "отказался - драка: %s" % r.said)
	Engine.time_scale = 2.0
	await t.till(func() -> bool: return r._hits > 0 or r.end != "", 20.0)
	Engine.time_scale = 1.0
	t.ok(r._hits > 0 and P.health < 100.0, "бьют: здоровья %d" % int(P.health))
	await t.aim(r.men[0].global_position + Vector3(0, 1.2, 0))
	print("    ", t.names())
	t.ok(t.has_act("Ударить") >= 0, "можно ответить")
	await t.shot("gr_fight")
	var told := G.folk.gossip.acts.size()
	for i in 12:
		P.health = 100.0
		for q: Person in r.ready():
			if q.hp > 24.0:
				q.hurt(20.0, P.global_position, P)
		await t.sec(0.2)
		if r.end != "":
			break
	t.ok(r.end == "won", "отбился: %s" % r.end)
	t.ok(int(v.rep) == -4, "имя упало меньше обычного: %d" % int(v.rep))
	t.ok(G.folk.gossip.acts.size() == told and not v.has("feuds"), "дурной молвы и личных обид нет")
	pal.rep = 0
	G.sky.time += 0.2
	await t.sec(2.6)
	t.ok(int(pal.rep) > 0 and G.folk.grudge.word(pal) != "", "друзья узнали и благодарны: %d, %s" % [int(pal.rep), G.folk.grudge.word(pal)])
	await t.sec(3.0)
	t.ok(G.folk.people.all(func(q: Person) -> bool: return not is_instance_valid(q) or not q.brain is Grudge.Bully or (q.brain as Grudge.Bully)._t < 14.0), "разошлись")


# --- со своими


func _mates(t: Node) -> void:
	var F := G.folk
	await _home(t)
	pal.rep = 60
	for i in 6:
		var q := Brain.spawn(pal, i, "builder", G.player.global_position + Vector3(-2.0 + i * 0.8, 0.3, 2.5), Brain.new(), true)
		q.brain = null
		pal.pop = 12
		F.squad.hire(q)
	await t.sec(1.0)
	_aid(4.0)
	_fill(t)
	t.ok(Grudge.power() >= 6.0, "своих рядом шестеро: %.0f" % Grudge.power())
	var lv := {}
	for i in 40:
		lv[F.grudge.plan(v)] = true
	t.ok(lv.keys() == [Grudge.ASK], "при шестерых не грабят и не бьют: %s" % [lv.keys()])
	# Трое: могут и полезть, но свои вступятся.
	while F.squad.mates.size() > 3:
		var m: Dictionary = F.squad.mates[-1]
		var o := F.squad.person(m)
		F.squad.mates.erase(m)
		F.people.erase(o)
		o.queue_free()
	var r := await _begin(t, Grudge.ROB)
	Engine.time_scale = 2.0
	await t.till(func() -> bool: return r.step == "demand", 50.0)
	Engine.time_scale = 1.0
	G.hud.close()
	r._go("fight")
	await t.till(func() -> bool: return r.pals.size() > 1, 6.0)
	await t.sec(0.8)
	await t.aim(r.men[0].global_position + Vector3(0, 1.0, 0))
	await t.shot("gr_mates")
	t.ok(await t.till(func() -> bool: return r.men.any(func(q: Variant) -> bool: return is_instance_valid(q) and q.hp < 60.0), 20.0), "свои вступились: дерутся %d" % r.pals.size())
	for i in 60:
		G.player.health = 100.0
		await t.sec(0.5)
		if r.end != "":
			break
	t.ok(r.end == "won", "вместе отбились: %s" % r.end)
	t.ok(F.squad.mates.size() == 3 and F.squad.mates.all(func(m: Dictionary) -> bool: return F.squad.person(m) != null), "все свои живы")
	for m: Dictionary in F.squad.mates.duplicate():
		var o := F.squad.person(m)
		F.squad.mates.erase(m)
		if o:
			F.people.erase(o)
			o.queue_free()


# --- на дороге


func _road(t: Node) -> void:
	var F := G.folk
	var P := G.player
	_aid(4.0)
	_fill(t)
	# Ровное сухое место в стороне от деревни.
	for i in 16:
		var p: Vector3 = v.p + Vector3(cos(i * 0.4), 0, sin(i * 0.4)) * 78.0
		if G.world.water_level(p.x, p.z) < -900.0 and F._slope(p, 5.0).y - F._slope(p, 5.0).x < 1.6:
			await t.stand(Vector3(p.x, G.world.top(p.x, p.z) + 0.5, p.z))
			break
	v.met = -9.0
	F.grudge._in[v.id] = 99.0
	t.ok(F.grudge.ripe(v, 78.0), "и на дороге рядом с деревней не спрятаться")
	var n := F.people.size()
	t.ok(not F.grudge.start(v, Grudge.BEAT) and F.people.size() == n, "с кулаками на дорогу не выходят")
	t.ok(F.grudge.start(v, Grudge.ROB), "вышли из-за деревьев")
	var r := F.grudge.row
	if r == null:
		return
	t.ok(r.men.all(func(q: Person) -> bool: return q.guest and not q.woman), "взрослые мужики: %d" % r.men.size())
	Engine.time_scale = 2.0
	var met: bool = await t.till(func() -> bool: return r.step == "demand", 50.0)
	if not met:
		print("      шаг %s, конец %s, %s" % [r.step, r.end, r.men.filter(func(q: Variant) -> bool: return is_instance_valid(q)).map(func(q: Person) -> String: return "%s в %.0f м, путь %d, выше на %.1f" % [q.state, q.global_position.distance_to(P.global_position), q._way.size(), q.global_position.y - P.global_position.y])])
	t.ok(met, "обступили на дороге")
	r.refuse()
	# Не отбился: из мешка забирают самое ценное, остальное лежит.
	for q: Array in [["ingot_steel", 2], ["rope", 5], ["stick", 9], ["cloth", 4]]:
		P.bag.slots[P.bag.slots.find({}, 12)] = {"id": q[0], "n": q[1]}
	P.health = 1.0
	await t.till(func() -> bool: return P.dead, 25.0)
	Engine.time_scale = 1.0
	await t.sec(0.4)
	t.ok(P.dead and r.end == "killed" and G.hud.name_open == "death", "убили: %s" % r.end)
	var left: Array = (G.game.sacks[-1] as Sack).items if not G.game.sacks.is_empty() else []
	t.ok(left.size() >= 3 and v.has("loot_by") and not left.any(func(q: Dictionary) -> bool: return q.id == "ingot_steel"), "самое ценное забрали, в мешке осталось вещей: %d" % left.size())
	P.respawn()
	G.hud.close()
	await t.sec(0.5)
	# Ударил того, кто уже уходит, - спрос обычный.
	_clean()
	_aid(1.0)
	r = await _begin(t, Grudge.ASK)
	if r == null:
		return
	var q := r.men[0]
	r.finish("left")
	q.hurt(5.0, P.global_position, P)
	# Он уже не обидчик, но к старосте повести может и сам.
	t.ok(int(v.rep) <= -15 and not q.brain is Grudge.Bully, "ударил вслед - имя упало: %d, теперь он %s" % [int(v.rep), str((q.brain.get_script() as GDScript).get_global_name()) if q.brain else "сам по себе"])


# --- жалоба, мир


func _claim(t: Node) -> void:
	var F := G.folk
	var g := F.grudge
	_aid(4.0)
	_fill(t)
	g.take_in(v, pal, Grudge.strip())
	t.ok(not g.plea(v) and g.plea(pal), "жалуются своим")
	t.ok(g.owed(v).is_empty(), "пока война, назад не просят")
	pal.rep = 10
	var c := int(pal.coins)
	print("    ", g.complain(pal))
	t.ok(G.player.bag.count("coin") > 0 and int(pal.coins) < c and g.avenge.is_empty() and not g.plea(pal), "слабые делятся: монет %d" % G.player.bag.count("coin"))
	_fill(t)
	g.take_in(v, pal, Grudge.strip())
	pal.rep = 50
	pal.pop = 14
	print("    ", g.complain(pal))
	t.ok(not g.avenge.is_empty() and g.avenge.a == pal.id, "сильные собирают людей")
	G.sky.time += 0.3
	await t.sec(2.5)
	t.ok(g.avenge.is_empty() and (not F.war.raid.is_empty() or not F.war.at_war(v, pal) or v.has("tired") or v.has("scar")), "и пошли")
	F.war.raid = {}
	for q in F.people:
		if is_instance_valid(q) and q.brain is War.Warrior:
			q.brain.done = true
	await t.sec(0.5)
	F.war.peace(v, pal)
	v.erase("lord")
	g._mem.clear()
	t.ok(int(g.mood(v).raw) == Grudge.NONE and not g.shuns(v) and not g.ripe(v, 5.0), "после мира всё спокойно")
	t.ok(not g.owed(v).is_empty(), "мир - можно просить своё")
	Grudge.strip()
	print("    ", g.give_back(v))
	t.ok(Grudge.worth() > 0.0 and not v.has("loot") and g.owed(v).is_empty(), "часть вернули: на %d" % int(Grudge.worth()))


func _keep(t: Node) -> void:
	var F := G.folk
	_aid(2.0)
	F.grudge.robbed = {"v": v.id, "foe": pal.id, "t": G.sky.time, "sum": 50.0}
	pal.rep = 40
	F.gossip.bad(pal, "steal", 12, false, {"cost": 90.0})  # мелкую кражу прощают окриком, она и в память не идёт
	var d: Dictionary = bytes_to_var(var_to_bytes({"g": F.grudge.save(), "s": F.gossip.save()}))
	var lvl := int(F.grudge.mood(v).lvl)
	F.grudge.restore({})
	F.gossip.restore([])
	t.ok(int(F.grudge.mood(v).lvl) == Grudge.NONE and not F.grudge.plea(pal), "без записи пусто, прежний мир открывается")
	F.grudge.restore(d.g)
	F.gossip.restore(d.s)
	t.ok(int(F.grudge.mood(v).lvl) == lvl and F.grudge.plea(pal) and F.gossip.acts.size() == 1 and F.gossip.good.size() == 1, "после загрузки всё помнят: обида %d из %d, пожаловаться %s, имя %d, проступков %d, добрых дел %d" % [int(F.grudge.mood(v).lvl), lvl, F.grudge.plea(pal), int(pal.rep), F.gossip.acts.size(), F.gossip.good.size()])
	await t.sec(0.1)
