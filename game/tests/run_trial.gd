extends RefCounted
## Суд в деревне: что мелочь, а что нет (r), мелочь на деле (p), повели и осудили (t), упёрся и сбежал (f), слабая улика (d), работы
## под присмотром (w), изгнание (b), порушенный дом (h), долг и розыск по молве (g), житель и
## староста (e), волк и скотина у загона (k).

var T: Node
var K: Trial
var W: RefCounted  # ходьба из run_jail
var v: Dictionary


func run(t: Node, seed_v: int) -> void:
	T = t
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "rptfdwbhgek"
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.40
	K = G.folk.trial
	W = load("res://tests/run_jail.gd").new()
	W.T = t
	W.J = G.folk.jail
	for q in G.folk.around(G.player.global_position, 3):
		if q.style != "tent" and not q.get("city", false) and v.is_empty():
			v = q
	await t.put(v.p + Vector3(6, 1.0, 6))
	await t.sec(7.0)
	v.pop = 9
	G.folk._people(v)
	await t.sec(2.0)
	for k: String in ["r", "p", "t", "f", "d", "w", "b", "h", "g", "e", "k"]:
		if only.contains(k):
			print("--- ", k)
			_clean()
			await call({"r": "_rules", "p": "_petty", "t": "_court", "f": "_fight", "d": "_doubt", "w": "_work", "b": "_out", "h": "_house", "g": "_rumour", "e": "_own", "k": "_stock"}[k])


## Всё забыто, день, люди на ногах.
func _clean() -> void:
	K._over()
	K.small.clear()
	K.sites.clear()
	K.last = {}
	G.folk.debts.list.clear()
	G.folk.gossip.acts.clear()
	G.folk.gossip._calm.clear()
	for k: String in ["case", "wanted", "banned", "book", "judged", "catch", "prison", "kills", "told", "pass"]:
		v.erase(k)
	v.rep = 20
	v.food = 80.0
	v.clean = -999.0
	# Старостой - ровный человек: грубый и жадный судят по-своему, это проверяют отдельно.
	for i in range(1, int(v.pop)):
		if not Temper.of({"village": v.id, "index": i}).any(func(k: String) -> bool: return k in ["rude", "greedy"]):
			v.chief = i
			break
	for i in Bag.SIZE:
		G.player.bag.slots[i] = {}
	G.player.health = 100.0
	G.player.set_physics_process(true)
	G.sky.time = floorf(G.sky.time) + 0.42
	for q in G.folk.people:
		if is_instance_valid(q) and q.village == v:
			q._angry = 0.0
			q.hp = 100.0
			if q.state == "sleep":
				q._get_up()
				q.state = "idle"


func _c(k: String, more := {}) -> Dictionary:
	var c := {"k": k, "things": {}, "cost": 0.0, "n": 1, "act": [], "lost": 0, "proof": 1.0, "saw": 1}
	c.merge(more, true)
	if float(c.cost) <= 0.0:
		c.cost = Trial.value(c.things)
	return c


func _rules() -> void:
	var ok := func(c: Dictionary, want: bool, what: String) -> void: T.ok(Trial.petty(v, c) == want, "%s: %s" % [what, "мелочь" if want else "не мелочь"])
	ok.call(_c("steal", {"things": {"bread": 2}}), true, "два хлеба")
	ok.call(_c("steal", {"things": {"stick": 10}}), true, "охапка палок")
	ok.call(_c("steal", {"things": {"log": 6}}), false, "шесть брёвен")
	ok.call(_c("steal", {"things": {"coin": 1}}), false, "монета")
	ok.call(_c("steal", {"things": {"axe_iron": 1}, "cost": 5.0}), false, "железный топор")
	ok.call(_c("steal", {"things": {"bread": 1}, "beast": true}), false, "скотина")
	ok.call(_c("steal", {"things": {"bread": 1}, "night": true}), false, "ночью из дома")
	ok.call(_c("steal", {"things": {"bread": 1}, "bulk": true}), false, "обчистил сундук")
	ok.call(_c("hit", {"hits": 1}), true, "один удар")
	ok.call(_c("hit", {"hits": 2}), false, "два удара")
	ok.call(_c("hit", {"hits": 1, "down": true}), false, "избил до падения")
	ok.call(_c("break", {"parts": 2, "cost": 6.0}), true, "две доски")
	ok.call(_c("break", {"parts": 3, "cost": 6.0}), false, "три детали")
	ok.call(_c("break", {"parts": 1, "hard": true}), false, "выбил дверь")
	ok.call(_c("wreck", {"parts": 40}), false, "порушил дом")
	v.rep = 5
	ok.call(_c("steal", {"things": {"bread": 2}}), false, "без доброго имени")
	v.rep = 20
	v.food = 1.0
	ok.call(_c("steal", {"things": {"bread": 2}}), false, "в голод")
	v.food = 80.0
	v.book = [{"k": "steal", "t": G.sky.time - 2.0, "cost": 1.0}]
	ok.call(_c("steal", {"things": {"bread": 2}}), false, "второй раз за трое суток")
	v.erase("book")
	T.ok(Trial.cleaned({"bread": 6, "axe_stone": 1}, {"bread": 5}) and not Trial.cleaned({"bread": 6}, {"bread": 3}) and Trial.cleaned({"axe_stone": 1, "hammer_stone": 1}, {"axe_stone": 1, "hammer_stone": 1}), "обчистил - это почти вся еда или всё нужное")
	# Приговоры.
	var w := func(c: Dictionary, how: String, mood := []) -> Dictionary: return Trial.weigh(v, c, how, mood)
	var a: Dictionary = w.call(_c("steal", {"things": {"log": 5}}), "own")
	var b: Dictionary = w.call(_c("steal", {"things": {"log": 5}}), "deny")
	T.ok(a.what == "fine" and int(b.level) > int(a.level), "признался - штраф (%d), отпирался при свидетеле - строже (%d)" % [int(a.level), int(b.level)])
	b = w.call(_c("steal", {"things": {"log": 5}}), "own", ["greedy"])
	T.ok(int(b.coins) > int(a.coins) and b.greedy, "жадный берёт больше: %d против %d" % [int(b.coins), int(a.coins)])
	b = w.call(_c("steal", {"things": {"log": 5}}), "own", ["rude"])
	T.ok(int(b.level) == int(a.level) + 1, "грубый судит строже")
	T.ok(not w.call(_c("steal", {"proof": 0.5}), "deny").guilty and w.call(_c("steal", {"proof": 0.5}), "deny", ["rude"]).guilty, "слабая улика: справедливый отпустит, грубый нет")
	b = w.call(_c("wreck", {"goods": {"log": 20}, "cost": 90.0}), "own")
	T.ok(b.what == "rebuild" and int(b.goods.log) == 20 and int(b.coins) == 30, "порушил дом - отстроить и %d монет семье" % int(b.coins))
	T.ok(w.call(_c("wreck", {"ran": true, "n": 3}), "deny").what == "jail", "а упорствует - острог")
	T.ok(Trial.price(_c("break", {"cost": 260.0})) <= 160 and Trial.price(_c("break", {"cost": 20.0})) == 40, "за сломанное в доме берут не больше, чем за весь дом: %d" % Trial.price(_c("break", {"cost": 260.0})))
	b = w.call(_c("steal", {"from": "x", "things": {"log": 5}}), "own")
	T.ok(int(b.level) == int(a.level) + 2 - (1 if int(v.rep) >= 40 else 0) or int(b.level) == int(a.level) + 1, "за дела на стороне строже: %d против %d" % [int(b.level), int(a.level)])
	var many := 0
	for i in 200:
		many += 1 if w.call(_c("debt"), "own").what == "jail" else 0
	T.ok(many > 120 and many < 180, "за долг чаще сажают, чем гонят: %d из 200" % many)


## Кто-нибудь рядом и не спит.
func _eyes() -> void:
	var men: Array = G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and q.village == v and not q.kid and not q.guest and q.brain == null)
	var me := G.player.global_position
	for i in mini(3, men.size()):
		var q: Person = men[i]
		q._drop_steps()
		q.global_position = me + Vector3(cos(i * 1.2), 0, sin(i * 1.2)) * 5.0 + Vector3(0, 0.4, 0)
		q._yaw = atan2(q.global_position.x - me.x, q.global_position.z - me.z)
	await T.sec(0.3)


func _petty() -> void:
	var P := G.player
	_eyes()
	await T.sec(0.4)
	P.bag.gain({"id": "bread", "n": 2})
	var rep := int(v.rep)
	G.folk.gossip.spoil(P.global_position, "steal", 3, {"things": {"bread": 2}})
	T.ok(K.small.has(v.id) and int(v.rep) == rep and K.now.is_empty(), "мелочь: окрикнули, имя цело")
	var q: Person = G.folk.people.filter(func(o: Variant) -> bool: return is_instance_valid(o) and o.village == v and not o.kid and not o.guest)[0]
	P.acts.list.clear()
	K.options(P.acts, q)
	var names: Array = P.acts.list.map(func(d: Dictionary) -> String: return d.n)
	T.ok(names.any(func(n: String) -> bool: return n.begins_with("Вернуть")), "можно вернуть: %s" % ", ".join(names))
	for d: Dictionary in P.acts.list:
		if str(d.n).begins_with("Вернуть"):
			(d.fn as Callable).call()
			break
	T.ok(not K.small.has(v.id) and int(v.rep) == rep and P.bag.count("bread") == 0, "вернул - имя не упало")
	G.folk.gossip._calm.clear()
	G.folk.gossip.spoil(P.global_position, "steal", 3, {"things": {"bread": 1}})
	T.ok(not K.small.has(v.id) and not K.now.is_empty(), "второй раз - к старосте")
	_clean()
	_eyes()
	await T.sec(0.4)
	G.folk.gossip.spoil(P.global_position, "steal", 3, {"things": {"bread": 1}})
	K.small[v.id].left = 0.2
	await T.sec(1.0)
	T.ok(K.now.is_empty() and int(v.rep) < rep and not G.folk.gossip.acts[0].open, "не вернул - имя упало, но без суда: %d" % int(v.rep))


## Дойти до огня самому и дождаться вопроса.
func _to_fire(limit := 90.0) -> bool:
	for i in 60:
		if K.now.get("stage", "") != "fetch":
			break
		await T.sec(1.0)
	if K.now.is_empty():
		return false
	var ok: bool = await W._walk(G.vec(K.now.spot), 1.0, limit)
	for i in 60:
		if K.now.get("stage", "") in ["ask", ""]:
			break
		await T.sec(1.0)
	return ok


## Что решил староста. Не дошло до ответа - проверка так и скажет, а не упадёт.
func _sent() -> Dictionary:
	if (K.last.get("sent", {}) as Dictionary).is_empty():
		T.ok(false, "до решения не дошло: стадия «%s», суд кончился «%s», говорили %s, игрок %s, к старосте %s" % [K.now.get("stage", "-"), K.last.get("how", "-"), Array(G.told).slice(-4), G.player.global_position.snappedf(0.1), K.now.get("spot", "-")])
		return {"what": "", "guilty": false, "text": "-", "coins": 0, "goods": {Debt.ANY: 0}, "days": 0.0, "level": 0}
	return K.last.sent


func _steal(things: Dictionary, more := {}) -> void:
	_eyes()
	await T.sec(0.4)
	for id: String in things:
		G.player.bag.gain({"id": id, "n": int(things[id])})
	more.things = things
	G.folk.gossip._calm.clear()
	G.folk.gossip.spoil(G.player.global_position, "steal", 6, more)


func _court() -> void:
	var P := G.player
	await T.put(T.open(v.p + Vector3(16, 1.0, 14)))
	await T.sec(1.0)
	P.bag.gain({"id": "coin", "n": 9})
	await _steal({"log": 5})
	T.ok(K.now.get("stage", "") == "fetch", "задержали: %s" % str(K.now.get("stage", "-")))
	var here := P.global_position
	for i in 40:
		if K.now.get("stage", "") != "fetch":
			break
		await T.sec(1.0)
	T.ok(K.now.get("stage", "") == "lead" and P.global_position.distance_to(here) < 3.0 and is_instance_valid(K.goad._mark), "позвали к старосте, идти самому")
	var began := G.sky.time
	T.ok(await _to_fire(), "дошёл сам")
	T.ok(K.now.get("stage", "") == "ask" and G.hud.name_open == "trial", "спрашивают: %s" % str(K.now.get("said", "")))
	if K.now.is_empty():
		return  # суд сорвался: почему, уже напечатано
	var men: Array = K.now.get("men", [])
	T.ok(men.size() >= 3 and (men[0] as Person).index == int(K.now.judge) and (int(K.now.wit) >= 0 or int(K.now.c.saw) == int(K.now.judge)), "староста, свидетель и зеваки: %d%s" % [men.size(), ", видел сам староста" if int(K.now.wit) < 0 else ""])
	T.ok(K.answers().map(func(q: Array) -> String: return q[0]) == ["back", "own", "deny", "all"], "ответы: %s" % ", ".join(K.answers().map(func(q: Array) -> String: return q[1])))
	await T.shot("tr_court")
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	G.hud.close()
	await Y._look(T, (v.fire as Vector3) + Vector3(0, 1.0, 0), (P.global_position - (v.fire as Vector3)).normalized() * 6.0 + Vector3(1.5, 2.6, 1.5), "tr_scene")
	P.set_physics_process(true)
	print("    от зова до вопроса, с: %.0f" % ((G.sky.time - began) * Sky3D.DAY))
	K.answer("own")
	var s := _sent()
	T.ok(s.what == "fine" and s.guilty, "признал - штраф %d: %s" % [int(s.coins), s.text])
	for i in 20:
		if K.now.is_empty():
			break
		await T.sec(1.0)
	var d: Dictionary = G.folk.debts.list[0] if not G.folk.debts.list.is_empty() else {}
	T.ok(P.bag.count("log") == 0 and P.bag.count("coin") == 0, "краденое забрали, монеты взяли сразу")
	T.ok(float(K.last.get("hand", 99.0)) < 2.5, "забрал конвоир, подошёл: %.1f м" % float(K.last.get("hand", 99.0)))
	T.ok(not d.is_empty() and int(d.coins) == int(s.coins) - 9, "остальное - долг: %s" % ", ".join(Debt.lines()))
	T.ok(not v.has("case") and G.folk.gossip.acts[0].open and G.folk.gossip.acts[0].tried, "судили, но дело открыто, пока не заплатил")
	P.bag.gain({"id": "coin", "n": 100})
	Debt.pay(d)
	T.ok(G.folk.debts.list.is_empty() and not G.folk.gossip.acts[0].open and P.bag.count("coin") == 100 - (int(s.coins) - 9), "заплатил - больше нигде не ищут")
	await T.sec(0.5)  # люди решают не каждый шаг
	T.ok(men.all(func(q: Variant) -> bool: return not is_instance_valid(q) or not q.brain is Trial.Stander), "люди разошлись по делам")


func _fight() -> void:
	var P := G.player
	await T.put(T.open(v.p + Vector3(18, 1.0, 16)))
	await T.sec(1.0)
	await _steal({"log": 5})
	for i in 90:
		if K.goad.blows > 0 or K.now.is_empty():
			break
		await T.sec(1.0)
	T.ok(K.goad.blows > 0 and P.health < 99.0 and not K.now.is_empty(), "не пошёл - получил: здоровье %d" % int(P.health))
	var rep := int(v.rep)
	P.set_physics_process(false)
	P.global_position += Vector3(150, 20, 0)
	await T.sec(1.5)
	P.set_physics_process(true)
	T.ok(K.now.is_empty() and v.has("case") and v.case.get("ran", false) and int(v.rep) < rep, "сбежал: дело осталось, имя упало")
	T.ok(G.folk.gossip.acts.any(func(a: Dictionary) -> bool: return a.what == "fled" and a.open), "о побеге пойдёт слух")
	await T.put(T.open(v.p + Vector3(16, 1.0, 14)))  # у самой середины сплошь дома: ставило внутрь чужой мастерской
	v.catch = 0.0
	for i in 20:
		if i % 5 == 0:
			_eyes()  # разошлись - попался на глаза ещё раз
		await T.sec(1.0)
		if not K.now.is_empty():
			break
	if K.now.is_empty():
		var near := G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and is_same(q.village, v) and q.global_position.distance_to(P.global_position) < 15.0).map(func(q: Person) -> String: return "%s %s %.1f м, видит %s" % [q.pname, q.state, q.global_position.distance_to(P.global_position), G.folk.culprit.witness([q], 15.0) != null])
		print("    не узнали: игрок %s, экран %s, деревня рядом %s, дело %s, ловят с %s, сейчас %.2f, узнали %s, острог %s, набег %s, люди %s" % [P.global_position.snappedf(0.1), G.hud.name_open, G.folk._live.has(v.id), v.get("case", {}).get("k", "-"), v.get("catch"), G.sky.time, Trial.known(v), not G.folk.jail.on.is_empty(), not G.folk.war.raid.is_empty(), near])
	T.ok(not K.now.is_empty(), "вернулся и попался на глаза - ведут снова")


func _doubt() -> void:
	await T.put(T.open(v.p + Vector3(12, 1.0, 10)))
	await T.sec(1.0)
	var rep := int(v.rep)
	await _steal({"log": 5}, {"proof": 0.4})
	for i in Bag.SIZE:
		G.player.bag.slots[i] = {}
	T.ok(int(v.rep) < rep, "имя упало: %d" % int(v.rep))
	await _to_fire()
	K.answer("deny")
	T.ok(not _sent().guilty, "улика слабая - отпустили: %s" % _sent().text)
	for i in 12:
		if K.now.is_empty():
			break
		await T.sec(1.0)
	T.ok(int(v.rep) == rep and G.folk.debts.list.is_empty() and not G.folk.gossip.acts[0].open, "имя вернули: %d" % int(v.rep))


func _work() -> void:
	var P := G.player
	await T.put(T.open(v.p + Vector3(12, 1.0, 10)))
	await T.sec(1.0)
	await _steal({"log": 12, "axe_iron": 1})
	await _to_fire()
	K.answer("silent")
	var s := _sent()
	T.ok(s.what == "work" and int(s.goods[Debt.ANY]) >= Trial.NORM, "работы: %s" % s.text)
	for i in 12:
		if K.now.is_empty():
			break
		await T.sec(1.0)
	var d: Dictionary = Debt.owed({"village": v.id})
	await T.sec(4.0)
	T.ok(d.get("watch", false) and is_instance_valid(K.watch) and K.watch.brain is Trial.Overseer, "чужак работает под присмотром")
	P.bag.gain({"id": "log", "n": 4})
	P.acts.list.clear()
	if is_instance_valid(K.watch):
		K.watch.brain.options(P.acts, K.watch)
	if not d.get("goods") is Dictionary or not (d.goods as Dictionary).has(Debt.ANY):
		T.ok(false, "долг работой записан: %s" % str(d))
		return
	T.ok(not P.acts.list.is_empty(), "есть кому сдать: %s" % ", ".join(P.acts.list.map(func(q: Variant) -> String: return str(q.n))))
	var need := int(d.goods[Debt.ANY])
	Debt.bring(d)
	T.ok(int(d.goods.get(Debt.ANY, 0)) == need - 4, "приняли четыре мерки: осталось %s" % Debt.sum(d))
	P.bag.gain({"id": "log", "n": need})
	Debt.bring(d)
	T.ok(not d in G.folk.debts.list, "отработал")
	await T.sec(2.5)
	T.ok(not is_instance_valid(K.watch), "присмотр снят")


func _out() -> void:
	await T.put(T.open(v.p + Vector3(12, 1.0, 10)))
	await T.sec(1.0)
	await _steal({"log": 5})
	var came := await _to_fire()
	var was := str(K.now.get("stage", "-"))
	K.answer("own")
	K.now.sent = {"guilty": true, "level": 9, "what": "ban", "coins": 0, "goods": {}, "days": 0.0, "greedy": false, "text": ""}
	K.now.fast = true
	for i in 20:  # сперва подойдут и заберут краденое
		if K.now.get("stage", "") == "out":
			break
		await T.sec(1.0)
	T.ok(K.now.get("stage", "") == "out" and v.has("banned"), "изгнан, провожают: дошёл %s, спросили на «%s», теперь «%s» %.0f с, игрок %s, место %s" % [came, was, K.now.get("stage", "-"), float(K.now.get("t", 0.0)), G.player.global_position.snappedf(0.1), K.now.get("spot", "-")])
	var ok: bool = await W._walk(G.vec(K.now.spot), 3.5, 60.0)
	await T.sec(1.0)
	T.ok(ok and K.now.is_empty() and G.flat(G.player.global_position).distance_to(G.flat(v.p)) > 34.0, "вышел за околицу сам: %.0f м" % G.flat(G.player.global_position).distance_to(G.flat(v.p)))


func _house() -> void:
	var P := G.player
	var i := (v.done as Array).find("house")
	T.ok(i >= 0, "дом есть")
	if i < 0:
		return
	var c := G.vec(v.plots[i])
	await T.put(c + (c - (v.fire as Vector3)).normalized() * 6.5 + Vector3(0, 1.5, 0))
	await T.sec(1.0)
	_eyes()
	await T.sec(0.4)
	var ids: Array = []
	for id in G.build.structure.near(c + Vector3(0, 1.5, 0), 7.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.folk > 0 and Trial._plot(v, p.xf.origin) == i:
			ids.append(id)
	ids.sort_custom(func(a: int, b: int) -> bool: return G.build.parts[a].xf.origin.y > G.build.parts[b].xf.origin.y)
	var rep := int(v.rep)
	# Одна деталь: мелочь.
	var first: Build.Piece = null
	for id: int in ids:
		var p: Build.Piece = G.build.parts[id]
		if first == null and p.item.begins_with("plank") or first == null and p.item == "stick":
			first = p
	G.folk.gossip.spoil(c, "break", 5)
	T.ok(int(v.rep) == rep and K.sites.size() == 1, "ударил - сперва смотрят, что вышло")
	await T.sec(5.0)
	T.ok(int(v.rep) == rep and K.now.is_empty(), "зарубка - ещё не дело")
	G.folk.gossip.spoil(c, "break", 5)
	var n := 0
	G.build.lifting = true
	for id: int in ids:
		if n < ceili(ids.size() * 0.36) and G.build.parts.has(id):
			G.build.remove(id)
			n += 1
	G.build.lifting = false
	await T.sec(6.0)
	T.ok(G.folk.gossip.acts.any(func(a: Dictionary) -> bool: return a.what == "wreck") and int(v.rep) < rep - 10, "снято %d из %d - дом порушен, репутация %d" % [n, ids.size(), int(v.rep)])
	T.ok((v.get("lost", {}) as Dictionary).has(str(i)), "семья без дома, живёт пока в другом месте")
	T.ok(K.now.get("stage", "") in ["fetch", "lead"], "сразу задержали")
	await _to_fire()
	K.answer("own")
	var s := _sent()
	T.ok(s.what == "rebuild" and not (s.goods as Dictionary).is_empty() and int(s.coins) >= 20, "отстроить: %s" % s.text)
	for k in 12:
		if K.now.is_empty():
			break
		await T.sec(1.0)
	var d: Dictionary = G.folk.debts.list[0] if not G.folk.debts.list.is_empty() else {}
	T.ok(not d.is_empty() and int(d.coins) == int(s.coins), "долг: %s" % ", ".join(Debt.lines()))
	if d.is_empty():
		return
	P.bag.gain({"id": "coin", "n": 200})
	for id: String in (d.goods as Dictionary).keys():
		while (d.goods as Dictionary).has(id):
			P.bag.gain({"id": id, "n": 5})
			if Debt.bring(d).is_empty():
				break
	Debt.pay(d)
	T.ok(G.folk.debts.list.is_empty() and not G.folk.gossip.acts.any(func(a: Dictionary) -> bool: return a.open), "отстроил и заплатил - чист")


func _rumour() -> void:
	var P := G.player
	var g := G.folk.gossip
	var w: Dictionary = {}
	for q in G.folk.around(P.global_position, 5):
		if q.id != v.id and q.born and w.is_empty():
			w = q
	T.ok(not w.is_empty(), "вторая деревня: %s" % w.get("name", "-"))
	g.bad(v, "steal", 6, false, {"things": {"axe_iron": 1}, "proof": 1.0})
	K._over()
	var a: Dictionary = g.acts[0]
	T.ok(a.open, "за тяжёлое не ответил")
	g.hear(w, a, 1.0, v.name)
	T.ok(g.open_here(w).size() == 1, "там, куда дошло, спросят")
	a.t = G.sky.time - 60.0
	g._tick = 0.0
	g.tick(0.1)
	T.ok(a in g.acts and g.sins(v).size() == 1, "через два месяца помнят")
	T.ok(Gossip._thin(a, 0.1) == Gossip.HOLD, "и пересказывают без потерь")
	a.tried = true
	T.ok(g.open_here(w).is_empty(), "уже судили - второй раз за то же не берут")
	# Долг: просрочил - ищут, отсидел - новый срок, заплатил - чист.
	var d := Debt.fine({"village": v.id}, 30, {}, 2.0, "штраф")
	(d.acts as Array).append(a.id)
	T.ok(int(d.coins) == 30 and Debt.earn({"village": v.id}, 10) == 5 and int(d.coins) == 25, "половину заработка удержали")
	Debt.hold(true)
	G.sky.time += 3.0
	G.folk.debts._t = 1.0
	G.folk.debts.tick(0.1)
	T.ok(not d.has("spread"), "пока сидишь, срок стоит")
	Debt.hold(false)
	T.ok(int(d.coins) == 25 and float(d.until) > G.sky.time + 2.5, "вышел: монеты остались, срок новый, %s" % Debt.left(d))
	d.until = G.sky.time - 0.1
	G.folk.debts._t = 1.0
	G.folk.debts.tick(0.1)
	T.ok(d.has("shame") and g.acts.any(func(q: Dictionary) -> bool: return q.what == "debt" and q.open), "просрочил - пошла молва")
	var b: Dictionary = g.acts.filter(func(q: Dictionary) -> bool: return q.what == "debt")[0]
	g.hear(w, b, 1.0, v.name)
	K._from_afar(w)
	T.ok(w.has("case") and w.case.k == "debt" and w.case.from == v.id, "судить будут и в деревне %s" % w.name)
	P.bag.gain({"id": "coin", "n": 40})
	var list := bytes_to_var(var_to_bytes(G.folk.debts.save())) as Array
	T.ok(list.size() == 1 and int(list[0].coins) == 25, "долг пишется в сохранение")
	Debt.pay(d)
	T.ok(not g.acts.any(func(q: Dictionary) -> bool: return q.open) and g.open_here(w).is_empty(), "расплатился - нигде не ищут")
	var x := {"id": "zz", "p": w.p + Vector3(3000, 0, 0), "rep": 0, "told": {}}
	g.catch_up(x)
	T.ok((x.told as Dictionary).is_empty(), "куда слух не дошёл, туда уже не дойдёт")
	w.erase("case")


## Житель против чужака, а старосту терпят дольше.
func _own() -> void:
	var E := G.folk.elder
	E.me = {}
	v.rep = 60
	T.ok(Trial.weigh(v, _c("steal", {"things": {"log": 5}}), "own", []).level == 1, "чужак с добрым именем")
	v.rep = 30
	var far: int = Trial.weigh(v, _c("steal", {"things": {"log": 5}}), "own", []).level
	print("    ", E.join(v))
	T.ok(Trial.resident(v) and not Trial.heads(v), "игрок - житель")
	var near: int = Trial.weigh(v, _c("steal", {"things": {"log": 5}}), "own", []).level
	T.ok(near < far, "жителя судят мягче: %d против %d" % [near, far])
	v.rep = 3
	T.ok(Trial.petty(v, _c("steal", {"things": {"bread": 2}})), "жителю мелочь прощают и без славы")
	T.ok(int(Trial.weigh(v, _c("steal", {"from": "x", "things": {"log": 5}}), "own", []).level) > far, "а дела на стороне - строже, чем чужаку")
	await T.put(T.open(v.p + Vector3(12, 1.0, 10)))
	await T.sec(1.0)
	v.rep = 60
	E.me.head = true
	E.me.trust = 70.0
	_eyes()
	await T.sec(0.4)
	G.folk.gossip._calm.clear()
	G.folk.gossip.bad(v, "hit", 15, true, {"hits": 3, "victim": 2, "saw": 2, "proof": 1.0})
	T.ok(E.heads(v) and K.now.is_empty() and float(E.me.trust) < Elder.LOW, "старосту первый раз терпят, но требуют схода: доверие %d" % int(E.me.trust))
	G.folk.gossip._calm.clear()
	G.folk.gossip.bad(v, "hit", 15, true, {"hits": 3, "victim": 2, "saw": 2, "proof": 1.0})
	T.ok(not E.heads(v) and not K.now.is_empty(), "во второй - сняли и ведут на суд")
	K._over()
	E.me = {}


## Зверь этой породы у загона, в двух шагах от игрока.
func _beast(kind: String, at: Vector3, own := "") -> Creature:
	var c := G.fauna.add(kind, at + Vector3(0, 0.4, 0))
	c.own = own
	c.tame = own != ""
	return c


## Сергей, 01.01: убил волка у загона, а осудили за убийство скотины.
func _stock() -> void:
	var P := G.player
	var at: Vector3 = T.open(v.p + Vector3(16, 1.0, 14))
	(v.done as Array).append("pen")
	(v.plots as Array).append(G.arr(at))
	await T.put(at + Vector3(2, 0.5, 0))
	_eyes()
	await T.sec(1.0)
	var wolf := _beast("wolf", at)
	T.ok(Gossip.theirs(wolf.global_position, "pen"), "волк в загоне")
	var rep := int(v.rep)
	var cow := _beast("cow", at + Vector3(1.5, 0, 0), v.id)
	cow.hurt(3.0, P.global_position, P)
	T.ok(int(v.rep) == rep and G.folk.gossip.acts.is_empty(), "задел корову, отбивая её от волка: не судят")
	wolf.hurt(999.0, P.global_position, P)
	await T.sec(0.5)
	T.ok(wolf.dead and int(v.rep) == rep and K.now.is_empty() and G.folk.gossip.acts.is_empty(), "волка убил - никто не судит: имя %d, дел %d" % [int(v.rep), G.folk.gossip.acts.size()])
	var wild := _beast("sheep", at + Vector3(-1.0, 0, 0))
	wild.hurt(999.0, P.global_position, P)
	T.ok(int(v.rep) == rep and G.folk.gossip.acts.is_empty(), "ничья овца забрела к загону: тоже не судят")
	var mine := _beast("goat", at + Vector3(0, 0, 1.0))
	mine.tame = true
	mine.hurt(999.0, P.global_position, P)
	T.ok(int(v.rep) == rep and G.folk.gossip.acts.is_empty(), "своя коза: не судят")
	G.folk.gossip._calm.clear()
	cow.tame = true
	cow.hurt(999.0, P.global_position, P)
	T.ok(int(v.rep) < rep and not G.folk.gossip.acts.is_empty(), "деревенскую корову убил - судят с первого удара: имя %d, было %d" % [int(v.rep), rep])
	# Мир записан прежней версией: дело о скотине закрывают, имя и долг возвращают.
	_clean()
	rep = int(v.rep)
	G.folk.gossip._note(v, "steal", 8, true)
	G.folk.gossip._note(v, "hit", 8, true)
	v.rep = rep - 8
	var d := Debt.fine({"village": v.id}, 30, {}, 5.0, "штраф")
	d.acts = [G.folk.gossip.acts[0].id]
	G.folk.gossip.amnesty()
	T.ok(int(v.rep) == rep and G.folk.debts.list.is_empty() and G.folk.gossip.acts[0].has("shut") and not G.folk.gossip.acts[1].has("shut"), "старый мир: за скотину простили, драка осталась")
	(v.done as Array).pop_back()
	(v.plots as Array).pop_back()
