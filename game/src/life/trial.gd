class_name Trial
extends RefCounted
## Суд в деревне. Мелочь при добром имени кончается окриком: верни или заплати. За прочее подходит кто-то из мужиков и ведёт к
## старосте, игрок идёт сам (см. Goad). У огня староста, свидетель и зеваки; игрок отвечает, и решают по вине, по прежним делам и по
## нраву старосты: выговор, штраф, работа на деревню, отстроить порушенное, острог, изгнание. Сбежал - ищут везде, куда дошёл слух.
## В большом городе старосты нет: там сразу сажают.

const KINDS: Array[String] = ["steal", "break", "hit", "wreck", "fleet", "kill", "fire", "grave", "breakout"]
# Что ещё мелочь: всё сразу.
const CHEAP := 12.0  # монет за сутки
const AGAIN := 3.0  # столько суток до этого ничего такого
const NAME := 10  # доброе имя чужака; жителю хватает нуля
const PARTS := 2  # деталей одной постройки за сутки
const GRACE := 20.0  # секунд, чтобы вернуть или заплатить
const BULK := 0.7  # унёс такую долю еды или нужного - обчистил
const WRECK := 0.28  # порушил такую долю постройки - дома нет
const SETTLE := 3.5  # столько ждут после удара: рухнет ли остальное
const WEIGHT: Dictionary = {"steal": 2, "break": 2, "hit": 2, "wreck": 5, "fleet": 6, "fire": 5, "kill": 7, "debt": 3, "fled": 4, "riot": 3, "grave": 5, "breakout": 5}
const SAY := 25.0  # секунд на ответ
const NORM := 6  # мерок материала за день работы
const LEASH := 92.0  # дальше от огня под присмотром не отпускают
const NEAR := 62.0

var off := false  # проверкам, которым суд мешает
var now := {}  # идущий суд: {v, c, stage, t, men, judge, wit, spot, said, sent}
var goad := Goad.new()
var warden: Person = null  # кто ведёт
var watch: Person = null  # присматривает за чужаком на работах
var small := {}  # деревня -> мелочь, которую ещё можно исправить: {c, k, left}
var sites := {}  # постройки, которые ломал: ключ -> {v, i, all, first, home, n, left}
var last := {}  # чем кончилось: для проверок
var _blow := false
var _wait := 0.0
var _idle := 0.0  # сколько ждут старосту к решётке


# --- кто здесь кто


## Живёт ли игрок в этой деревне и не он ли в ней старший.
static func resident(v: Dictionary) -> bool:
	return G.folk.elder.lives(v)


static func heads(v: Dictionary) -> bool:
	return G.folk.elder.heads(v)


## Нрав старосты: см. Temper.
static func nature(v: Dictionary) -> Array:
	return Temper.of({"village": v.id, "index": Elder.chief(v)})


# --- мелочь или нет


## Вещь, за которую спросят при любой цене: монеты, оружие, металл.
static func dear(id: String) -> bool:
	var d := Items.get_def(id)
	if id == "coin" or id.begins_with("ingot") or id in ["musket", "cannon", "bow", "gunpowder", "bullet"]:
		return true
	return d.has("tool") and (d.tool.has("metal") and d.tool.metal != "stone" or d.tool.kind == "spear")


static func value(things: Dictionary) -> float:
	var s := 0.0
	for id: String in things:
		s += Folk.price(id) * int(things[id])
	return s


## Мелочь ли это. Всё разом: дёшево за сутки, давно ничего такого не было и имя не дурное. Скотина, лодка, ночная кража из дома,
## обчищенный сундук, еда в голод, избитый человек, порушенный дом - никогда.
static func petty(v: Dictionary, c: Dictionary) -> bool:
	if not c.k in ["steal", "break", "hit"] or c.get("beast", false) or c.get("boat", false) or c.get("night", false) or c.get("bulk", false):
		return false
	if c.get("down", false) or int(c.get("hits", 0)) > 1 or int(c.get("parts", 0)) > PARTS or c.get("hard", false):
		return false
	var things: Dictionary = c.get("things", {})
	if things.keys().any(dear) or Larder.dear(v) >= 1.8 and things.keys().any(func(id: String) -> bool: return Items.get_def(id).has("food")):
		return false
	if float(c.get("cost", 0.0)) + _today(v) > CHEAP or not _again(v).is_empty():
		return false
	return int(v.rep) >= (0 if resident(v) else NAME)


## Что числится за последние трое суток.
static func _again(v: Dictionary) -> Array:
	return (v.get("book", []) as Array).filter(func(b: Dictionary) -> bool: return G.sky.time - float(b.t) < AGAIN)


static func _today(v: Dictionary) -> float:
	var s := 0.0
	for b: Dictionary in v.get("book", []):
		s += float(b.cost) if G.sky.time - float(b.t) < 1.0 else 0.0
	return s


static func _write(v: Dictionary, c: Dictionary) -> void:
	var list: Array = (v.get("book", []) as Array).filter(func(b: Dictionary) -> bool: return G.sky.time - float(b.t) < 10.0)
	list.append({"k": c.k, "t": G.sky.time, "cost": float(c.get("cost", 0.0))})
	v.book = list


## Подробности дела: кто видел, хорошо ли, что взято.
func _case(v: Dictionary, what: String, info: Dictionary) -> Dictionary:
	var c := {"k": what, "things": {}, "cost": 0.0, "t": G.sky.time, "n": 1, "act": [], "lost": 0}
	c.merge(info, true)
	if float(c.cost) <= 0.0:
		c.cost = value(c.things)
	var at: Vector3 = info.get("at", G.player.global_position)
	c.at = G.arr(at)
	var saw := _witness(v, at)
	if not info.has("saw"):
		c.saw = saw[0]
	c.proof = float(info.get("proof", saw[1]))
	return c


## Кто лучше всех видел и насколько ему поверят: [номер, 0..1].
static func _witness(v: Dictionary, at: Vector3) -> Array:
	var best := -1
	var bk := 0.0
	var dark := G.sky.is_night() and G.fires.near_lit(at, 7.0) == null
	for q in G.folk.people:
		if not is_instance_valid(q) or not is_same(q.village, v) or q.guest or q.dead or q.state == "sleep":
			continue
		var d := q.global_position.distance_to(at)
		if d > Gossip.EYES:
			continue
		var k := clampf(1.15 - d / 38.0, 0.25, 1.0) * (0.55 if dark else 1.0) * (0.8 if q.kid else 1.0)
		if not G.ray(q.global_position + Vector3(0, 1.5, 0), at + Vector3(0, 1.0, 0), G.LAYER_TERRAIN | G.LAYER_BUILD).is_empty():
			k *= 0.62  # видел не само дело, а как выходил
		if k > bk:
			bk = k
			best = q.index
	return [best, snappedf(bk, 0.01)]


## Зовёт Gossip раньше всего прочего. true - это мелочь: окрикнули и ждут.
func hush(v: Dictionary, what: String, k: int, known: bool, info: Dictionary) -> bool:
	if off or known or info.get("petty", false) or not what in ["steal", "break", "hit"] or not now.is_empty() or heads(v):
		return false
	var c := _case(v, what, info)
	var was: Dictionary = small.get(v.id, {})
	if not was.is_empty():
		# То же самое ещё раз, пока не разошлись: складывают.
		for id: String in was.c.things:
			c.things[id] = int(c.things.get(id, 0)) + int(was.c.things[id])
		c.cost = float(c.cost) + float(was.c.cost)
		c.parts = int(c.get("parts", 0)) + int(was.c.get("parts", 0))
		c.hits = int(c.get("hits", 0)) + int(was.c.get("hits", 0))
	if not petty(v, c):
		small.erase(v.id)
		if not was.is_empty():
			info.merge({"things": c.things, "cost": c.cost, "parts": c.parts, "hits": c.hits}, true)
		return false
	small[v.id] = {"c": c, "k": k, "left": GRACE}
	var q := Elder.person(v, int(c.saw))
	if q:
		G.snd.say(q, "no")
		q.wave()
	G.say(("%s: " % q.pname if q else "") + {"steal": Lang.t("Эй, положи на место! Верни или заплати, и разойдёмся"), "break": Lang.t("Эй, не ломай! Заплати за это, и разойдёмся"), "hit": Lang.t("Ты чего дерёшься? Извинись, а то к старосте пойдём")}[what], "bad")
	return true


## Кнопки у жителей: исправить мелочь, отдать долг.
func options(a: Acts, q: Person) -> void:
	var v := q.village
	if q.kid or q.guest:
		return
	Debt.options(a, {"village": v.id, "index": q.index, "elder": q.index == Elder.chief(v)})
	if not small.has(v.id):
		return
	var c: Dictionary = small[v.id].c
	var back := _on_me(c)
	if c.k == "steal" and not back.is_empty() and back.size() == (c.things as Dictionary).size():
		a.list.append(Acts.act(Lang.t("Вернуть: %s") % Court.list_of(back), back.keys()[0], "put", 0.4, func() -> void:
			_give(v, back)
			amend(v)))
	var n := maxi(1, ceili(float(c.cost)))
	if c.k == "hit":
		a.list.append(Acts.act(Lang.t("Извиниться"), "@talk", "", 0.0, func() -> void: amend(v)))
	elif G.player.bag.count("coin") >= n:
		a.list.append(Acts.act(Lang.t("Заплатить: %d") % n, "coin", "put", 0.4, func() -> void:
			if G.player.bag.take("coin", n):
				v.coins = int(v.get("coins", 0)) + n
				amend(v)))


## Исправил мелочь: имя не тронут, но трое суток второй раз не простят.
func amend(v: Dictionary) -> void:
	if not small.has(v.id):
		return
	var c: Dictionary = small[v.id].c
	c.cost = 0.0
	_write(v, c)
	Outcry.square(v)
	small.erase(v.id)
	G.say(Lang.t("%s: ладно, забыли. Но второй раз - к старосте") % v.name, "ok")


## Сколько украденного ещё при игроке.
static func _on_me(c: Dictionary) -> Dictionary:
	var out := {}
	for id: String in c.get("things", {}):
		var n := mini(int(c.things[id]), G.player.bag.count(id))
		if n > 0:
			out[id] = n
	return out


static func _give(v: Dictionary, things: Dictionary) -> void:
	for id: String in things:
		if G.player.bag.take(id, int(things[id])):
			if Items.get_def(id).has("food"):
				Larder.add(v, Larder.worth(id) * int(things[id]))
			else:
				(v.get_or_add("stock", {}) as Dictionary)[id] = int(v.stock.get(id, 0)) + int(things[id])


# --- что взял, что сломал


## Закрыл чужой сундук: сравнить, что было и что стало. Вернул - прощают, взял - смотрят, много ли.
func looted(p: Build.Piece, was: Array, is_: Array) -> void:
	var diff := {}
	var had := {}
	for q: Array in [[was, 1], [is_, -1]]:
		for st: Dictionary in q[0]:
			if not st.is_empty():
				diff[st.id] = int(diff.get(st.id, 0)) + int(st.get("n", 1)) * int(q[1])
				if q[1] > 0:
					had[st.id] = int(had.get(st.id, 0)) + int(st.get("n", 1))
	var got := {}
	for id: String in diff:
		if int(diff[id]) > 0:
			got[id] = int(diff[id])
	var at := p.xf.origin
	var v := G.folk.at(at, 60.0)
	if got.is_empty():
		_put_back(v, diff)
		return
	var n := 0
	for id: String in got:
		n += int(got[id])
	var info := {"things": got, "bulk": cleaned(had, got)}
	if not v.is_empty() and (G.sky.hour() > 22.0 or G.sky.hour() < 5.8) and not G.folk.trespass.where(G.player.global_position).is_empty():
		info.night = true
	G.folk.gossip.spoil(at, "steal", clampi(2 + maxi(n / 3, int(value(got) / 12.0)), 3, 14), info)


## Положил взятое на место, пока ждали.
func _put_back(v: Dictionary, diff: Dictionary) -> void:
	if not small.has(v.get("id", "")):
		return
	var c: Dictionary = small[v.id].c
	for id: String in diff:
		if int(diff[id]) < 0 and (c.things as Dictionary).has(id):
			c.things[id] = int(c.things[id]) + int(diff[id])
			if int(c.things[id]) <= 0:
				(c.things as Dictionary).erase(id)
	if (c.things as Dictionary).is_empty():
		amend(v)


## Обчистил: унёс почти всю еду или всё нужное, что там лежало.
static func cleaned(had: Dictionary, got: Dictionary) -> bool:
	var food := [0.0, 0.0]
	var need := [0.0, 0.0]
	for id: String in had:
		var d := Items.get_def(id)
		var k: Array = food if d.has("food") else need if d.has("tool") or d.has("wear") or d.has("dur") or Props.has(id) else []
		if k.is_empty():
			continue
		k[0] += int(had[id])
		k[1] += int(got.get(id, 0))
	return food[0] >= 3.0 and food[1] >= food[0] * BULK or need[0] >= 2.0 and need[1] >= need[0]


## Ударил по чужой постройке. Запомнить, какой она была, а посмотреть, что осталось, - когда всё осядет.
func hacked(v: Dictionary, at: Vector3) -> void:
	var i := _plot(v, at)
	var key := "%s:%d" % [v.id, i] if i >= 0 else "%s:%d:%d" % [v.id, roundi(at.x / 5.0), roundi(at.z / 5.0)]
	var s: Dictionary = sites.get(key, {})
	if s.is_empty() or G.sky.time - float(s.first) > 1.0:
		var c := G.vec(v.plots[i]) if i >= 0 else at
		var all := {}
		for id in G.build.structure.near(c + Vector3(0, 1.5, 0), 7.5 if i >= 0 else 2.5):
			var p: Build.Piece = G.build.parts.get(id)
			if p and p.folk > 0 and not p.data.has("jail") and (i < 0 or _plot(v, p.xf.origin) == i):
				all[id] = [p.item, p.size, bool(Items.get_def(p.item).get("part", {}).get("roof", false)), p.fix == "door" or p.data.has("open")]
		s = {"v": v.id, "i": i, "all": all, "first": G.sky.time, "home": i >= 0 and Folk.UNITS.has(v.done[i]), "n": 0, "at": G.arr(at)}
		sites[key] = s
	s.left = SETTLE


## Чей это участок: ближний дом, если точка на нём. -1 - отдельно стоящее.
static func _plot(v: Dictionary, at: Vector3) -> int:
	var best := -1
	var bd := 6.4
	for i in mini((v.done as Array).size(), (v.plots as Array).size()):
		var d := G.flat(G.vec(v.plots[i])).distance_to(G.flat(at))
		if d < bd:
			bd = d
			best = i
	return best


## Осело. Мелочь, проступок или дома больше нет.
func _look(key: String, s: Dictionary) -> void:
	var v: Dictionary = G.folk.villages.get(s.v, {})
	if v.is_empty() or not G.folk._live.has(s.v):
		sites.erase(key)
		return
	var gone := []
	var roof := [0, 0]
	for id: int in s.all:
		var q: Array = s.all[id]
		roof[0] += 1 if q[2] else 0
		if not G.build.parts.has(id):
			gone.append(q)
			roof[1] += 1 if q[2] else 0
	var n := gone.size()
	if n <= int(s.n) or s.get("done", false):
		return  # только зарубки или дом уже порушен
	var fresh := gone.slice(int(s.n))
	s.n = n
	var at := G.vec(s.at)
	if s.home and (s.all as Dictionary).size() > 10 and (n >= (s.all as Dictionary).size() * WRECK or roof[0] > 2 and roof[1] >= roof[0] * 0.5):
		s.done = true
		var goods := bill(gone)
		G.folk.gossip.spoil(at, "wreck", 26, {"parts": n, "goods": goods, "cost": value(goods), "family": _family(v, int(s.i))})
		if v.done[s.i] in ["house", "rich"]:
			(v.get_or_add("whole", {}) as Dictionary)[str(s.i)] = maxi(int(v.whole.get(str(s.i), 0)), 6)
			G.folk._ruins(v, int(s.i))  # жить в этом нельзя: семья уходит во временное жильё, дом построят заново
		return
	var need := bill(fresh)
	var hard := gone.any(func(q: Array) -> bool: return q[2] or q[3])
	G.folk.gossip.spoil(at, "break", clampi(2 + fresh.size(), 3, 9), {"parts": n if n > PARTS else fresh.size(), "hard": hard, "goods": need, "cost": value(need)})


## Материал на починку: столько же, сколько ушло бы у строителей.
static func bill(gone: Array) -> Dictionary:
	var sum := {}
	for q: Array in gone:
		var id: String = q[0]
		if not Gifts.WORTH.has(id):
			continue
		var raw: String = "plank" if id.begins_with("plank") else "log" if Gifts.kin(id) == "log" else "stone" if Gifts.kin(id) == "block" else "thatch"
		sum[raw] = float(sum.get(raw, 0.0)) + Crew.cost([id, null, q[1]]) / Crew.STEP / {"plank": 0.25, "log": 1.0, "stone": 0.25, "thatch": 0.25}[raw]
	var out := {}
	for id: String in sum:
		out[id] = maxi(1, ceili(float(sum[id])))
	return out


## Кто жил в этом доме.
static func _family(v: Dictionary, i: int) -> int:
	var at := G.vec(v.plots[i])
	for q in G.folk.people:
		if is_instance_valid(q) and is_same(q.village, v) and not q.kid and not q.guest and G.flat(q.home - at).length() < 2.5:
			return q.index
	return -1


## Игрок ударил жителя: подробности для суда.
func blow(q: Person, _dmg: float) -> Dictionary:
	var was: Array = q.get_meta("hits", [0, -99.0])
	var n := int(was[0]) + 1 if G.sky.time - float(was[1]) < AGAIN else 1
	q.set_meta("hits", [n, G.sky.time])
	return {"hits": n, "down": q.hp < 30.0, "saw": q.index, "victim": q.index, "proof": 1.0}


# --- взяли


## Не мелочь: ведут к старосте. lost - сколько имени уже потерял, id - номер слуха. false - судить некому, пусть решают по-старому.
func charge(v: Dictionary, what: String, lost: int, info: Dictionary, id: String) -> bool:
	if off:
		return false
	if info.get("petty", false):
		return true
	var c := _case(v, what, info)
	c.lost = lost
	c.act = [id]
	_write(v, c)
	if not G.folk.jail.on.is_empty() and G.folk.jail.on.v == v.id:
		_file(v, c)  # уже под стражей: разберут у решётки, см. at_bars
		return true
	if what in ["kill", "fire"] or info.get("afar", false):
		_file(v, c)  # за таким придёт стражник: см. Jail._hunt. А того, кто бьёт с моря, схватят, когда сойдёт на берег
		return true
	if v.get("city", false):
		return false
	if heads(v):
		return _own(v, c)
	if not now.is_empty():
		if now.v != v.id:
			return false
		now.c = _join(now.c, c)
		return true
	_file(v, c)
	return _arrest(v)


## Подшить к делу, которое ещё не разобрали.
static func _file(v: Dictionary, c: Dictionary) -> void:
	v.case = _join(v.case, c) if v.has("case") else c


## Два проступка - одно дело: судят за тяжёлый, помня о втором.
static func _join(a: Dictionary, b: Dictionary) -> Dictionary:
	var big := b if int(WEIGHT[b.k]) >= int(WEIGHT[a.k]) else a
	var other := a if is_same(big, b) else b
	for id: String in other.things:
		big.things[id] = int(big.things.get(id, 0)) + int(other.things[id])
	big.cost = float(big.cost) + float(other.cost)
	big.n = int(big.n) + int(other.n)
	big.lost = int(big.lost) + int(other.lost)
	for id: String in other.act:
		if not id in big.act:
			(big.act as Array).append(id)
	if other.get("ran", false):
		big.ran = true
	return big


## Старший сам провинился перед своими. Терпят дольше прочих: первый раз требуют схода, второй - снимают и судят.
func _own(v: Dictionary, c: Dictionary) -> bool:
	if c.k == "steal":
		return true  # из общего он берёт на глазах, за это платит доверием: см. Elder.take
	var e := G.folk.elder
	var bad: Array = (v.get("abuse", []) as Array).filter(func(t: float) -> bool: return G.sky.time - t < Court.FORGET)
	bad.append(G.sky.time)
	v.abuse = bad
	e.feel({"hit": Lang.t("бьёшь своих"), "break": Lang.t("ломаешь чужое"), "fleet": Lang.t("прорубил судно"), "wreck": Lang.t("порушил дом"), "grave": Lang.t("тревожил мёртвых")}.get(c.k, Lang.t("творишь беззаконие")), -14.0)
	if bad.size() < Court.patience(true) and c.k != "grave":
		e.me.trust = minf(float(e.me.trust), 26.0)
		G.say(Lang.t("%s: старший, а обижаешь своих! Люди требуют схода") % v.name, "bad")
		return true
	v.erase("abuse")
	e.step_down(true)
	G.say(Lang.t("%s: хватит. Ты больше не старший, и судить тебя будут, как всех") % v.name, "bad")
	_file(v, c)
	return _arrest(v)


## Кто поведёт: ближний взрослый мужчина, лучше охотник, а нет - любой.
func _bailiff(v: Dictionary) -> Person:
	var best: Person = null
	var bs := 1e9
	var me := G.player.global_position
	for q in G.folk.people:
		if not is_instance_valid(q) or not is_same(q.village, v) or q.kid or q.guest or q.dead or q.brain != null or q.state == "sleep" or q.index == Elder.chief(v):
			continue
		var d := q.global_position.distance_to(me)
		var s := d + (30.0 if q.woman else 0.0) - (12.0 if q.role == "hunter" else 0.0) + (45.0 if v.has("case") and q.index == int(v.case.saw) else 0.0)  # свидетелю ещё говорить у огня
		if s < bs and d < 75.0:
			bs = s
			best = q
	return best


func _arrest(v: Dictionary, by: Person = null) -> bool:
	if G.player.dead or v.get("fire") == null or not G.folk.jail.on.is_empty() or not v.has("case"):
		return false
	var q := by if by else _bailiff(v)
	if q == null:
		v.catch = G.sky.time + 0.05  # все спят или далеко: спросят, как увидят
		return true
	for o in G.folk.people:
		if is_instance_valid(o) and is_same(o.village, v):
			o._angry = 0.0  # самосуда не будет: разберётся староста
	q._drop_steps()
	q._get_up()
	if q.state == "sleep":
		q.state = "idle"
	var b := Bailiff.new()
	b.trial = self
	b.ghost = q.brain != null and q.brain.ghost
	q.brain = b
	warden = q
	now = {"v": v.id, "c": v.case, "stage": "fetch", "t": 0.0, "men": [], "judge": -1, "wit": -1, "said": "", "sent": {}}
	goad.reset()
	goad.blows = 0
	_blow = false
	G.say(Lang.t("%s: стой! Разговор есть") % q.pname, "bad")
	G.snd.say(q, "no")
	return true


## Стражник, пришедший за убийцей или поджигателем, тоже ведёт сперва к старосте. false - судить некому.
func bring(v: Dictionary, q: Person) -> bool:
	if off or v.get("city", false) or not now.is_empty() or Elder.person(v, Elder.chief(v)) == null:
		return false
	if not v.has("case"):
		_from_afar(v)  # старое вспомнили: см. Jail._recall
	if not v.has("case"):
		v.case = _stub("kill" if int(v.get("kills", 0)) > 0 else "fled", [])
	return _arrest(v, q)


static func _stub(k: String, acts: Array) -> Dictionary:
	return {"k": k, "things": {}, "cost": 10.0, "t": G.sky.time, "n": 1, "saw": -1, "proof": 0.9, "act": acts, "lost": 0, "at": G.arr(G.player.global_position)}


# --- ход суда


func tick(dt: float) -> void:
	_sites(dt)
	for id: String in small.keys():
		small[id].left = float(small[id].left) - dt
		if float(small[id].left) <= 0.0:
			var s: Dictionary = small[id]
			small.erase(id)
			var v: Dictionary = G.folk.villages[id]
			_write(v, s.c)
			G.folk.gossip.bad(v, s.c.k, int(s.k), false, {"petty": true, "at": G.vec(s.c.at)})
	if now.is_empty():
		_give_back()
		_seek(dt)
		return
	var v: Dictionary = G.folk.villages[now.v]
	now.t = float(now.t) + dt
	if G.player.dead or not G.folk._live.has(now.v):
		_over()
		return
	if not is_instance_valid(warden) or warden.dead or not warden.brain is Bailiff:
		_ran(v, Lang.t("Конвоира рядом больше нет"))
		return
	match str(now.stage):
		"fetch":
			if warden.global_position.distance_to(G.player.global_position) < 2.3 and Chase.open(warden, G.player.global_position):
				_lead(v)
			elif float(now.t) > 150.0 or (warden.brain as Bailiff).lost or G.flat(G.player.global_position).distance_to(G.flat(v.fire)) > 130.0:
				_ran(v)
		"lead", "out":
			_drive_on(v, dt)
		"hear":
			if _near() and (float(now.t) > 7.0 or now.has("fast")):
				_step("ask")
				now.wait = SAY
				G.hud.open("trial", self)
		"ask":
			now.wait = float(now.wait) - dt
			if float(now.wait) <= 0.0:
				answer("silent")
		"say":
			if float(now.t) > (1.5 if now.has("fast") else 5.0):
				if _takes():
					_step("take")
				else:
					_carry(v)
		"take":
			# Чужое и штраф забирает конвоир: подходит и берёт из рук.
			var near := Brain.to(warden, G.player.global_position).length()
			if float(now.t) < 9.0 and not _near():
				return
			now.by = float(now.get("by", 0.0)) + (dt if near < 1.9 else 0.0)
			if float(now.by) > 0.7 or float(now.t) > 9.0:
				last.hand = near
				if near < 2.5:
					warden.wave()
				_carry(v)


func _step(to: String) -> void:
	now.stage = to
	now.t = 0.0


## Есть ли что забрать у игрока прямо сейчас.
func _takes() -> bool:
	var s: Dictionary = now.sent
	var c: Dictionary = now.c
	if not s.guilty:
		return false
	if int(s.coins) > 0 and not str(s.what) in ["warn", "ban"] and G.player.bag.count("coin") > 0:
		return true
	return c.k in ["steal", "grave"] and not c.has("from") and not _on_me(c).is_empty()


## Отошёл от огня во время разбора - зовут обратно.
func _near() -> bool:
	if G.flat(G.player.global_position).distance_to(G.flat(G.vec(now.spot))) < 6.0:
		return true
	now.back = now.stage
	_step("lead")
	goad.reset()
	return false


func _sites(dt: float) -> void:
	for k: String in sites.keys():
		var s: Dictionary = sites[k]
		if s.has("left"):
			s.left = float(s.left) - dt
			if float(s.left) <= 0.0:
				s.erase("left")
				_look(k, s)
		elif G.sky.time - float(s.first) > 1.0:
			sites.erase(k)


## Дошёл до игрока: идём к старосте.
func _lead(v: Dictionary) -> void:
	if G.player.vehicle:
		G.player.leave_vehicle()
	if G.player.rest != "":
		G.player.stand_up()
	if G.hud.is_open():
		G.hud.close()
	_step("lead")
	goad.reset()
	if now.c.k in ["break", "wreck", "breakout", "fire"]:
		# Чем ломал, то отняли. Отпустят - вернут.
		var had := Outcry.disarm()
		if not had.is_empty():
			(v.get_or_add("tools", []) as Array).append_array(had.filter(func(st: Dictionary) -> bool: return st.get("lent", "") == ""))
			now.bind = true
			G.say(Lang.t("%s: инструмент сюда. Руки!") % warden.pname, "bad")
	var c: Vector3 = v.fire
	var from := (G.player.global_position - c) * Vector3(1, 0, 1)
	var d := from.normalized() if from.length() > 1.0 else Vector3.RIGHT
	var spot := c + d * 2.7
	spot.y = G.world.top(spot.x, spot.z)
	now.spot = G.arr(spot)
	_gather(v, d)
	G.say(Lang.t("%s: пойдём к старосте. Сам иди, вон метка") % warden.pname, "bad")


## Отпустили - инструмент вернули. Не дошло до суда, потому что вышли из игры, - тоже.
func _give_back() -> void:
	if not G.folk.jail.on.is_empty():
		return
	for id: String in G.folk._live:
		var v: Dictionary = G.folk.villages[id]
		if tools(v).is_empty() or v.has("case") or G.flat(v.p).distance_to(G.flat(G.player.global_position)) > NEAR or G.player.dead or is_instance_valid(_giver) and _giver.brain is Returner:
			continue
		_wait_ -= 1
		if _wait_ > 0:
			continue
		_wait_ = 120
		var q: Person = null
		for o in G.folk.people:
			if is_instance_valid(o) and is_same(o.village, v) and o.brain == null and not o.kid and not o.guest and not o.dead and o.state != "sleep" and (q == null or o.global_position.distance_to(G.player.global_position) < q.global_position.distance_to(G.player.global_position)):
				q = o
		if q == null:
			return
		var b := Returner.new()
		b.v = v
		q._drop_steps()
		q._get_up()
		q.brain = b
		_giver = q


var _giver: Person = null  # несёт игроку отнятый инструмент
var _wait_ := 0  # кадров до следующей попытки его послать


## Инструмент, который отняли по дороге на суд. В прежних записях он лежал в «kept», где порт держит монеты за товар.
static func tools(v: Dictionary) -> Array:
	if v.get("kept") is Array:
		(v.get_or_add("tools", []) as Array).append_array(v.kept)
		v.erase("kept")
	return v.get("tools", [])


const IRONS := 1.2  # суток в кандалах за взлом острога


## Узник провинился снова. Из-под замка к огню не водят: староста сам подходит к решётке и решает. Ночью ждут утра.
func at_bars(v: Dictionary) -> void:
	if off or not v.has("case") or not now.is_empty():
		return
	var j := G.folk.jail
	var judge := Elder.person(v, Elder.chief(v))
	if judge != null and judge.brain is Caller:
		return
	var h := G.sky.hour()
	if h < 6.4 or h > 20.5:
		return
	_idle += 1.0 / 60.0
	if judge == null or judge.brain != null or judge.state == "sleep" or judge.global_position.distance_to(G.vec(j.on.at)) > 110.0:
		if _idle > 60.0:
			pronounce(v, j.guard)  # старосты нет: объявит стражник
		return
	_idle = 0.0
	judge._drop_steps()
	judge._get_up()
	var b := Caller.new()
	b.trial = self
	b.v = v
	judge.brain = b


## Приговор тому, кто уже сидит: срок длиннее, а за взлом ещё и кандалы.
func pronounce(v: Dictionary, q: Person) -> void:
	if not v.has("case") or G.folk.jail.on.is_empty():
		return
	_idle = 0.0
	var c: Dictionary = v.case
	var s := weigh(v, c, "own")
	v.erase("case")
	for id: String in c.act:
		(v.get_or_add("judged", {}) as Dictionary)[id] = true
		for a: Dictionary in G.folk.gossip.acts:
			if a.id == id:
				a.tried = true
	Outcry.square(v)
	var torn: bool = c.k == "breakout"
	var days := snappedf(IRONS + 0.15 * maxi(0, int(s.level) - 5) if torn else 0.3 + 0.1 * int(s.level), 0.1)
	G.folk.jail.sentence(days, torn)
	last = {"how": "bars", "sent": s, "c": c, "v": v.id, "days": days}
	var who := q.pname if is_instance_valid(q) else str(v.name)
	if is_instance_valid(q):
		G.snd.say(q, "no")
	G.say((Lang.t("%s: острог ломал? Ещё %s сут., и всё это время в кандалах, без работы") if torn else Lang.t("%s: мало тебе? Ещё %s сут. сверху")) % [who, G.fmt(days)], "bad")


## Созвать к огню: старосту, свидетеля и двух-трёх зевак. Полукругом напротив игрока, староста посередине.
func _gather(v: Dictionary, d: Vector3) -> void:
	var c: Vector3 = v.fire
	var all: Array[Person] = []
	for q in G.folk.people:
		if is_instance_valid(q) and is_same(q.village, v) and not q.guest and not q.kid and not q.dead and q.brain == null and q.global_position.distance_to(c) < 110.0:
			all.append(q)
	all.sort_custom(func(a: Person, b: Person) -> bool: return a.global_position.distance_to(c) < b.global_position.distance_to(c))
	var judge := Elder.person(v, Elder.chief(v))
	if judge == null or not judge in all:
		judge = all[0] if not all.is_empty() else null  # старосты не видно - за него старший из тех, кто здесь
	var wit := Elder.person(v, int(now.c.saw))
	if wit == judge or wit != null and not wit in all:
		wit = null
	var men: Array[Person] = []
	for q: Person in [judge, wit]:
		if q:
			men.append(q)
	for q in all:
		if men.size() < 5 and not q in men and q.state != "sleep":
			men.append(q)
	now.judge = judge.index if judge else -1
	now.wit = wit.index if wit else -1
	now.men = []
	for i in men.size():
		var turn: float = PI + [0.0, 0.62, -0.62, 1.2, -1.2][i]
		var p := c + d.rotated(Vector3.UP, turn) * 2.5
		p.y = G.world.top(p.x, p.z)
		var b := Stander.new()
		b.trial = self
		b.at = p
		var q := men[i]
		q._drop_steps()
		q._get_up()
		if q.state == "sleep":
			q.state = "idle"
		q.brain = b
		(now.men as Array).append(q)


## Ведут: к огню, а изгнанного - за околицу.
func _drive_on(v: Dictionary, dt: float) -> void:
	var to := G.vec(now.spot)
	var d := G.flat(G.player.global_position).distance_to(G.flat(to))
	if d < (1.7 if now.stage == "lead" else 5.0):
		goad.point(Vector3.INF, dt)
		if now.stage == "out":
			G.say(Lang.t("%s: ступай. Без даров не возвращайся") % warden.pname, "bad")
			_over()
			return
		if now.has("back"):
			var was: String = now.back
			now.erase("back")
			_step(was)
			return
		var judge := Elder.person(v, int(now.judge))
		if judge == null or not judge.brain is Stander or (judge.brain as Stander).there or float(now.t) > 40.0:
			_hear(v)
		return
	goad.point(to, dt)
	# Сел в лодку - упирается, вышел - сдался: прежнее забыто, дальше снова ведут, а не бьют.
	var sits := G.player.vehicle != null or G.player.rest != ""
	if now.get("sits", false) and not sits:
		_yield()
	now.sits = sits
	match goad.push(to, warden, dt):
		"run":
			_ran(v)
		"call":
			G.say(Lang.t("%s: чего встал? Идём!") % warden.pname, "bad")
			G.snd.say(warden, "no")
		"last":
			G.say(Lang.t("%s: последний раз говорю: иди, или хуже будет") % warden.pname, "bad")
			G.snd.say(warden, "no")
		"hit":
			_blow = true


## Послушался: руки опускают и ведут дальше.
func _yield() -> void:
	if goad.nag > 0 or _blow:
		G.say(Lang.t("%s: вот так-то лучше. Идём") % warden.pname)
	_blow = false
	goad.reset()


func thrash(q: Person) -> void:
	_blow = false  # один замах - один удар, достал или нет
	if goad.strike(q, Lang.t("побили жители")):
		goad.nag = 1  # ударил - и снова ждёт, пойдёт ли: сперва слово, потом рука
		G.say(Lang.t("%s: сам напросился") % q.pname, "bad")


## Начали: свидетель рассказывает, что видел.
func _hear(v: Dictionary) -> void:
	_step("hear")
	var c: Dictionary = now.c
	var wit := Elder.person(v, int(now.wit))
	var judge := Elder.person(v, int(now.judge))
	var text := tale(c)
	if c.has("from"):
		text = Lang.t("Слух дошёл из деревни %s: %s") % [G.folk.villages.get(c.from, {}).get("name", "?"), text]
	var who := wit if wit else judge
	now.said = "%s: %s" % [who.pname, text] if who else text
	if who:
		G.snd.say(who, "talk")
	if wit:
		wit.wave()
	G.say(now.said)


## Что видели.
static func tale(c: Dictionary) -> String:
	var sure := float(c.proof) >= 0.7
	match str(c.k):
		"steal":
			if c.get("beast", false):
				return Lang.t("он на нашу скотину руку поднял, у меня на глазах") if sure else Lang.t("скотину нашу кто-то тронул, а он там был")
			var what := Court.list_of(c.things) if not (c.things as Dictionary).is_empty() else Lang.t("чужое добро")
			return (Lang.t("всё на моих глазах было: он взял %s") if sure else Lang.t("пропало: %s. Издали похож был на него")) % what
		"break":
			return Lang.t("он ломал нашу постройку, прямо при мне") if sure else Lang.t("слышу - ломают, выхожу, а он уходит")
		"wreck":
			return Lang.t("он порушил дом! Людям спать негде")
		"fleet":
			if c.has("ship"):
				return Lang.t("он наше судно прорубил, при мне вода хлынула") if sure else Lang.t("борт прорублен, щепа свежая, а с топором там был он")
			return Lang.t("он чужое судно ко дну пустил")
		"hit":
			return Lang.t("он на меня с кулаками полез, избил") if c.get("down", false) else Lang.t("он меня ударил, ни за что")
		"kill":
			return Lang.t("он человека убил")
		"fire":
			return Lang.t("он дом поджёг")
		"debt":
			return Lang.t("он долг не отдаёт, а срок вышел")
		"fled":
			return Lang.t("он от суда сбежал")
		"riot":
			return Lang.t("он своих до бунта довёл")
		"breakout":
			return Lang.t("он острог ломал, на глазах у стражи")
		"grave":
			return Lang.t("он тревожил мёртвых: раскопал могилу, у меня на глазах") if sure else Lang.t("могилу раскопали, мёртвых потревожили. На него думаем")
	return Lang.t("жалуются на него")


# --- ответ и приговор


## Чем игрок может ответить: [как, подпись, пояснение].
func answers() -> Array:
	var c: Dictionary = now.c
	var out := []
	if c.k == "debt":
		var d := _late()
		if not d.is_empty() and int(d.coins) > 0 and G.player.bag.count("coin") >= int(d.coins) and (d.goods as Dictionary).is_empty():
			out.append(["pay", Lang.t("Заплатить сейчас: %d") % int(d.coins), Lang.t("Передадут, кому должен, и дело закрыто")])
		out.append(["own", Lang.t("Признаю"), Lang.t("Долг останется, но сперва отсидишь")])
	else:
		var back := _on_me(c)
		if not back.is_empty():
			out.append(["back", Lang.t("Верну вещь"), Court.list_of(back)])
		out.append(["own", Lang.t("Признаю"), Lang.t("Повинную голову судят мягче")])
		if c.k in ["steal", "break", "hit"] and G.player.bag.count("coin") >= price(c):
			out.append(["pay", Lang.t("Заплачу: %d") % price(c), Lang.t("Сразу и за всё, пострадавшему")])
	out.append(["deny", Lang.t("Это не я"), Lang.t("Поверят, если видели плохо") if float(c.proof) < 0.7 else Lang.t("Тебя хорошо разглядели")])
	out.append(["all", Lang.t("Согласен со всем"), Lang.t("Без разговоров, сразу к делу")])
	return out


static func price(c: Dictionary) -> int:
	if c.k == "hit":
		return 20 if c.get("down", false) else 10
	var n := maxi(6, ceili(float(c.cost) * 2.0))
	return mini(n, WHOLE) if c.k == "break" else n


const WHOLE := 160  # столько самое большее берут за целый дом: за сломанное в нём больше не спросят


static func _late() -> Dictionary:
	for d: Dictionary in G.folk.debts.list:
		if Debt.late(d):
			return d
	return {}


func answer(how: String) -> void:
	if now.get("stage", "") != "ask":
		return
	var v: Dictionary = G.folk.villages[now.v]
	if how == "all":
		now.fast = true
		how = "own"
	var c: Dictionary = now.c
	c.blows = goad.blows
	var s := weigh(v, c, how)
	now.sent = s
	last = {"how": how, "sent": s, "c": c, "v": v.id}
	_step("say")
	if G.hud.name_open == "trial":
		G.hud.close()
	var judge := Elder.person(v, int(now.judge))
	if judge:
		G.snd.say(judge, "no" if s.guilty else "talk")
	G.say("%s: %s" % [judge.pname if judge else v.name, s.text], "bad" if s.guilty else "ok")


## Взвесить: виноват ли и чем ответит. Возвращает {guilty, level, what, coins, goods, days, text}. mood - нрав старосты.
static func weigh(v: Dictionary, c: Dictionary, how: String, mood := nature(v)) -> Dictionary:
	var own := resident(v) and not c.has("from")  # свой, что скрыл дела на стороне, - уже не совсем свой
	var mild := own or int(v.rep) >= 40
	var old := G.folk.gossip.sins(v).filter(func(a: Dictionary) -> bool: return not a.id in c.act).size()
	if how == "deny" and not c.k in ["debt", "fled"]:
		var sure := float(c.proof) + 0.12 * mini(old, 3) + (0.3 if not _on_me(c).is_empty() else 0.0) - (0.12 if mild else 0.0)
		if sure < (0.72 if "fair" in mood else 0.45 if "rude" in mood else 0.6):
			return {"guilty": false, "level": 0, "what": "free", "coins": 0, "goods": {}, "days": 0.0, "greedy": false, "text": Lang.t("Видели плохо, вины не доказать. Ступай, но мы присмотрим")}
	var level := int(WEIGHT[c.k]) + mini(old, 3) + mini(int(c.n) - 1, 2)
	if c.k == "steal" and (float(c.cost) > 60.0 or c.get("beast", false) or c.get("bulk", false) or c.get("night", false) or (c.things as Dictionary).keys().any(dear)):
		level += 1
	level += 1 if c.get("down", false) else 0
	level += 0 if own else 1  # чужака судят на ступень строже
	level += 1 if c.has("from") else 0
	level -= 1 if mild and not c.has("from") else 0
	level += 1 if "rude" in mood else 0
	level += {"own": -1, "back": -1, "pay": -1, "deny": 1}.get(how, 0)
	level += 1 if int(c.get("blows", 0)) > 0 or c.get("ran", false) else 0
	level = maxi(1, level)
	var out := {"guilty": true, "level": level, "what": "fine", "coins": ceili(price(c) * (1.5 if "greedy" in mood else 1.0)), "goods": {}, "days": 5.0, "greedy": "greedy" in mood}
	if c.k == "debt":
		out.what = "debt" if how == "pay" else "ban" if G.rng.randf() < 0.25 else "jail"
	elif c.k in ["kill", "fire"]:
		out.what = "jail"
	elif c.k == "fleet":
		# За судно - острог, а запереть негде, так отработка. И цена судна сверху.
		out.goods = (c.get("goods", {}) as Dictionary).duplicate()
		out.coins = clampi(ceili(maxf(float(c.cost), 40.0)), 40, 400)
		out.days = 8.0
		out.what = "jail" if v.has("prison") else "work"
	elif c.k == "wreck":
		out.goods = (c.get("goods", {}) as Dictionary).duplicate()
		out.coins = clampi(ceili(float(c.cost) / 3.0), 20, WHOLE)
		out.days = 8.0
		out.what = "rebuild" if level <= 6 else "jail"
	elif c.k == "breakout":
		out.what = "jail" if v.has("prison") else "work"
		if out.what == "work":
			out.goods = {Debt.ANY: NORM * 2}
	elif c.k == "grave":
		out.what = "jail"  # мёртвых тревожить нельзя: ни штрафом, ни выговором не отделаться
	elif level <= 1:
		out.what = "warn"
		out.coins = 0
	elif level <= 3 or how == "pay" and level <= 4:
		out.what = "fine"
	elif level <= 5:
		out.what = "work"
		out.days = 1.0 if level == 4 else 2.0
		out.goods = {Debt.ANY: int(NORM * out.days)}
	else:
		out.what = "jail" if v.has("prison") or level <= 7 else "ban"  # гонят редко: от изгнанного пользы нет
	out.text = _words(c, out)
	return out


static func _words(c: Dictionary, s: Dictionary) -> String:
	match str(s.what):
		"warn":
			return Lang.t("На первый раз прощаю. Ещё раз увижу - разговор будет другой")
		"fine":
			return (Lang.t("Вину вижу. Чужое вернуть, и штраф: монет %d") if c.k == "steal" else Lang.t("Вину вижу. Заплатишь: монет %d")) % int(s.coins)
		"work":
			return Lang.t("Отработаешь на деревню. Принесёшь мерок материала: %d, и монет %d пострадавшему") % [int(s.goods[Debt.ANY]), int(s.coins)]
		"rebuild":
			return Lang.t("Порушил - отстроишь. Неси на дом: %s. И монет %d людям, что без крыши остались") % [Court.list_of(s.goods), int(s.coins)]
		"debt":
			return Lang.t("Деньги передадим. Больше в долги не влезай")
		"jail":
			return Lang.t("Мёртвых тревожить никому не дам. В острог его") if c.k == "grave" else Lang.t("Острог ломал? Посидишь в кандалах") if c.k == "breakout" else Lang.t("В острог его")
	return Lang.t("Нам такие не нужны. Проводите его за околицу, и без даров не пускать")


## Исполнить.
func _carry(v: Dictionary) -> void:
	var s: Dictionary = now.sent
	var c: Dictionary = now.c
	v.erase("case")
	for id: String in c.act:
		(v.get_or_add("judged", {}) as Dictionary)[id] = true
		for a: Dictionary in G.folk.gossip.acts:
			if a.id == id:
				a.tried = true
	if not c.k in ["kill", "fire"] or not s.guilty:
		v.erase("wanted")
	if not s.guilty:
		v.rep = int(v.rep) + int(c.lost)  # зря обидели: имя возвращают
		G.folk.gossip.settle(c.act, false)
		_over()
		return
	Outcry.square(v)
	var who := _payee(v, c, s)
	if c.k == "steal" and not c.has("from"):
		var back := _on_me(c)
		_give(v, back)
		if not back.is_empty():
			G.say(Lang.t("Украденное забрали: %s") % Court.list_of(back))
	if c.k == "grave" and not c.has("from") and _on_me(c).has("bone") and G.player.bag.take("bone", int(_on_me(c).bone)):
		G.say(Lang.t("Кости забрали и похоронили снова"))
	var why := Lang.t("прорубленное судно") if c.k == "fleet" else Lang.t("порушенный дом") if c.k == "wreck" else Lang.t("штраф")
	match str(s.what):
		"warn":
			G.folk.gossip.settle(c.act)
		"debt":
			var d := _late()
			if not d.is_empty():
				Debt.pay(d)
			G.folk.gossip.settle(c.act)
		"fine", "rebuild":
			_owe(who, int(s.coins), s.goods, float(s.days), why, c.act)
		"work":
			var d := _owe({"village": v.id}, 0, s.goods if not (s.goods as Dictionary).is_empty() else {Debt.ANY: NORM * 2}, float(s.days) + 0.6, Lang.t("отработка"), c.act)
			d.watch = not resident(v)  # чужак работает под присмотром
			_owe(who, int(s.coins), {}, 5.0, why, [])
		"jail":
			_dismiss()
			_evict(v, c)
			var q := warden
			warden = null
			now = {}
			goad.point(Vector3.INF, 0.0)
			if c.k in ["steal", "break", "wreck", "fleet", "hit"]:
				_owe(who, int(s.coins), s.goods, float(s.days), why, c.act)
			if G.folk.jail.lock(v, q):
				if c.k == "breakout":
					G.folk.jail.sentence(IRONS, true)
			else:
				v.banned = G.sky.time
				q.brain.done = true
				G.say(Lang.t("%s: запереть тебя негде. Убирайся") % v.name, "bad")
			return
		"ban":
			_evict(v, c)
			G.folk.gossip.settle(c.act.filter(func(id: String) -> bool: return not G.folk.debts.list.any(func(d: Dictionary) -> bool: return d.get("shame", "") == id)))
			v.banned = G.sky.time
			v["pass"] = G.sky.time + 0.04
			var at := (G.player.global_position - (v.p as Vector3)) * Vector3(1, 0, 1)
			var p: Vector3 = v.p + (at.normalized() if at.length() > 2.0 else Vector3.RIGHT) * 44.0
			p.y = G.world.top(p.x, p.z)
			now.spot = G.arr(p)
			_dismiss()
			_step("out")
			goad.reset()
			return
	_over()


## Кому платить: пострадавшему, семье погорельцев, деревне. Жадный староста кладёт штраф себе.
func _payee(v: Dictionary, c: Dictionary, s: Dictionary) -> Dictionary:
	if c.has("from"):
		return {"village": c.from}
	var i := Elder.chief(v) if s.greedy and s.what in ["fine", "work"] else int(c.get("family", c.get("victim", -1)))
	if i < 0:
		return {"village": v.id}
	var q := Elder.person(v, i)
	return {"village": v.id, "index": i, "name": q.pname if q else Person.name_of(v, i)}


func _owe(who: Dictionary, coins: int, goods: Dictionary, days: float, why: String, acts: Array) -> Dictionary:
	var d := Debt.fine(who, coins, goods, days, why)
	if d.is_empty():
		G.folk.gossip.settle(acts)
	else:
		(d.acts as Array).append_array(acts)
	return d


## Жителя, что скрыл дела на стороне или сел за тяжёлое, выселяют, главу снимают.
func _evict(v: Dictionary, c: Dictionary) -> void:
	if not resident(v) or not (c.has("from") or c.k in ["kill", "fire", "wreck", "fleet"]):
		return
	var e := G.folk.elder
	if e.heads(v):
		e.step_down(true)
	e.leave_quiet()
	G.say(Lang.t("%s: жить тебе здесь больше негде") % v.name, "bad")


func _dismiss() -> void:
	for q: Variant in now.get("men", []):
		if is_instance_valid(q) and (q as Person).brain is Stander:
			(q as Person).brain.done = true
	now.men = []


func _over() -> void:
	if G.hud.name_open == "trial":
		G.hud.close()
	_dismiss()
	if is_instance_valid(warden) and warden.brain is Bailiff:
		warden.brain.done = true
	warden = null
	goad.point(Vector3.INF, 0.0)
	now = {}


## Сбежал от суда: ищут здесь и всюду, куда дойдёт слух.
func _ran(v: Dictionary, why := "") -> void:
	var c: Dictionary = now.c
	c.ran = true
	v.case = c
	v.rep = int(v.rep) - 10
	v.catch = G.sky.time + 0.12
	(c.act as Array).append(G.folk.gossip.mark(v, "fled", 10))
	if c.k in ["kill", "fire"]:
		v.wanted = G.sky.time
	last = {"how": "ran", "c": c, "v": v.id, "sent": {}}
	if G.game.auto:
		var h: Chase = (warden.brain as Bailiff).chase if is_instance_valid(warden) and warden.brain is Bailiff else null
		last.why = "%s; стадия %s %.0f с, конвоир %s, погоня %s" % [why, now.stage, float(now.t), [warden.pname, warden.global_position.snappedf(0.1), "до игрока %.1f" % warden.global_position.distance_to(G.player.global_position), warden.state, str(warden.brain)] if is_instance_valid(warden) else "пропал", [h.stage, "потеряна %s" % h.gone, "не видит %.0f с" % h.lost, "отметки %d-%d, знает %d" % [Chase.first, Chase.last(), h.known]] if h else "-"]
		print("    суд сорвался: ", last.why)
	G.say((why + ". " if why != "" else "") + Lang.t("Ты ушёл от суда. Теперь спросят везде, где об этом услышат"), "bad")
	_over()


# --- розыск


## Показался там, где о нём знают: если узнали в лицо, ведут на суд. Ночью и стороной можно пройти.
func _seek(dt: float) -> void:
	_wait -= dt
	if _wait > 0.0:
		return
	_wait = 1.5
	_oversee()
	var p := G.player
	if off or p.dead or not p.active or p.vehicle or not G.folk.jail.on.is_empty() or G.hud.is_open() or not G.folk.war.raid.is_empty():
		return
	for id: String in G.folk._live:
		var v: Dictionary = G.folk.villages[id]
		if v.get("fire") == null or int(v.pop) < 3 or G.sky.time < float(v.get("catch", 0.0)) or G.flat(v.p).distance_to(G.flat(p.global_position)) > NEAR:
			continue
		if v.has("case") and not _alive(v.case):
			v.erase("case")  # за это уже ответил в другом месте
		if not v.has("case"):
			_from_afar(v)
		if not v.has("case") or v.has("wanted") and v.case.k in ["kill", "fire"] or not known(v):
			continue
		if v.get("city", false):
			# В большом городе старосты нет: стражник сразу ведёт в острог.
			v.erase("case")
			v.wanted = G.sky.time
			v.catch = 0.0
			return
		if heads(v):
			G.folk.elder.step_down(true)
			G.say(Lang.t("%s: сюда дошло, что ты натворил. Ты больше не старший") % v.name, "bad")
		_arrest(v)
		return


## Есть ли в деле хоть что-то, за что ещё не ответил.
static func _alive(c: Dictionary) -> bool:
	return (c.act as Array).is_empty() or G.folk.gossip.acts.any(func(a: Dictionary) -> bool: return a.id in c.act and not a.has("shut"))


## Узнал ли его кто-нибудь: днём или при огне, вблизи и в лицо.
static func known(v: Dictionary) -> bool:
	var men := G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and is_same(q.village, v) and not q.kid and not q.guest and not q.dead)
	return G.folk.culprit.witness(men, 15.0) != null


## Слух о том, за что ещё не ответил: из него здесь и сложится дело. Своё старое здесь вспоминают так же.
func _from_afar(v: Dictionary) -> void:
	var list := G.folk.gossip.open_here(v)
	if list.is_empty() or int(v.rep) >= Jail.CLEAN and list.all(func(a: Dictionary) -> bool: return a.v == v.id and a.what == "steal"):
		return
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(WEIGHT.get(a.what, 2)) > int(WEIGHT.get(b.what, 2)))
	var c := _stub(list[0].what, list.map(func(q: Dictionary) -> String: return q.id))
	c.n = mini(list.size(), 3)
	if list[0].v != v.id:
		c.from = list[0].v
	v.case = c


## Чужак на работах: рядом ходит человек, далеко не отпускает.
func _oversee() -> void:
	var d := {}
	for o: Dictionary in G.folk.debts.list:
		if o.get("watch", false) and G.folk._live.has(o.who.get("village", "")) and not o.get("jail", false):
			d = o
	if d.is_empty():
		if is_instance_valid(watch) and watch.brain is Overseer:
			watch.brain.done = true
		watch = null
		return
	var v: Dictionary = G.folk.villages[d.who.village]
	var far := G.flat(G.player.global_position).distance_to(G.flat(v.fire))
	if far > LEASH:
		d.watch = false
		v.case = _stub("fled", [G.folk.gossip.mark(v, "fled", 10)])
		v.case.ran = true
		v.rep = int(v.rep) - 8
		v.catch = G.sky.time + 0.12
		G.say(Lang.t("Ты ушёл с работ. Теперь спросят везде, где об этом услышат"), "bad")
		return
	if far > LEASH - 22.0 and not d.get("told_far", false):
		d.told_far = true
		G.say(Lang.t("Не уходи далеко: пока не отработал, это побег"), "bad")
	elif far < LEASH - 35.0:
		d.told_far = false
	if not is_instance_valid(watch) or not watch.brain is Overseer:
		watch = _bailiff(v)
		if watch:
			watch._drop_steps()
			var b := Overseer.new()
			b.trial = self
			b.d = d
			watch.brain = b


# --- люди


## Ведёт к старосте, стоит за спиной, упрямого бьёт, изгнанного провожает.
class Bailiff extends Brain:
	var trial: Trial
	var chase := Chase.new()
	var lost := false
	var _beat := 0.0

	func label(q: Person) -> String:
		return q.title() + "\n" + (Lang.t("Ведёт к старосте") if trial.now.get("stage", "") in ["fetch", "lead"] else Lang.t("Смотрит, чтобы не сбежал"))

	func options(a: Acts, _q: Person) -> bool:
		if trial.now.get("stage", "") == "ask":
			a.list.append(Acts.act(Lang.t("Ответить"), "@talk", "", 0.0, func() -> void: G.hud.open("trial", trial)))
		return true

	func hurt(q: Person, who: Node3D) -> void:
		if who != G.player or trial.now.is_empty():
			return
		Feud.add(q, 1)
		for o in G.folk.people:
			if is_instance_valid(o) and not o.kid and is_same(o.village, q.village) and o.global_position.distance_to(q.global_position) < 18.0:
				o._angry = 10.0
		trial._ran(q.village, Lang.t("Ты полез на конвоира"))

	func drive(q: Person, dt: float) -> Array:
		if trial.warden != q or trial.now.is_empty():
			done = true
			return [Vector3.ZERO, 0.0]
		_beat -= dt
		task = ""
		var me := G.player.global_position
		var to := Brain.to(q, me)
		polite = trial.now.stage != "fetch" and not trial._blow
		if trial.now.stage == "fetch" or chase.trip != null:
			var on := chase.step(q, dt, 4.2 if to.length() > 5.0 else 2.6)
			lost = on.is_empty()
			return on if not lost else [Vector3.ZERO, 0.0]
		if to.length() > 4.0 and Chase.roofed(me) and not Chase.open(q, me):
			var on := chase.step(q, dt, 2.6)
			if not on.is_empty():
				return on
		if Chase.roofed(q.global_position) and not Chase.roofed(me):
			chase.trip = Chase.way_out(q)
			if chase.trip:
				return [Vector3.INF, 0.0]
		if trial._blow and to.length() < 1.9 and _beat < 0.0:
			_beat = 1.4
			task = "stab"
			trial.thrash(q)
			return [Vector3.ZERO, 0.0]
		var way := (G.vec(trial.now.spot) - me) * Vector3(1, 0, 1)
		# Ведёт: идёт на пару шагов впереди и сбоку, а где дорогу закрыл дом - рядом.
		var by := me + (way.normalized().cross(Vector3.UP) * 1.1 + way.normalized() * minf(2.4, way.length()) if way.length() > 1.8 else (me - (q.village.fire as Vector3)) * Vector3(1, 0, 1) * 0.5)
		if way.length() > 1.8 and not G.ray(me + Vector3(0, 1, 0), by + Vector3(0, 1, 0), G.LAYER_BUILD | G.LAYER_VEHICLE).is_empty():
			by = me + way.normalized().cross(Vector3.UP) * 1.7 - way.normalized() * 0.7
		if trial.now.stage == "take":
			polite = false
			if to.length() > 1.5:
				q.state = "walk"
				return [to.normalized(), 1.7]
			q._yaw = atan2(-to.x, -to.z)
			q.state = "idle"
			return [Vector3.ZERO, 0.0]
		var go := Brain.to(q, me if trial._blow else by)
		if go.length() > 0.8:
			q.state = "walk"
			return [go.normalized(), 4.3 if trial._blow or go.length() > 8.0 else 2.8 if go.length() > 2.5 else 1.5]
		q._yaw = atan2(-to.x, -to.z)
		q.state = "idle"
		return [Vector3.ZERO, 0.0]


## Отпустили - несёт отнятый инструмент и отдаёт в руки.
class Returner extends Brain:
	var v: Dictionary
	var _t := 0.0
	var _way: Trip = null
	var _left := false

	func label(q: Person) -> String:
		return q.title() + "\n" + Lang.t("Несёт тебе инструмент")

	func drive(q: Person, dt: float) -> Array:
		_t += dt
		var all := Trial.tools(v)
		if not _left:
			_left = true
			_way = Chase.way_out(q)
		if _way:
			if not _way.go(q, dt):
				return [Vector3.INF, 0.0]
			_way = null
			q.velocity = Vector3.ZERO
		var to := Brain.to(q, G.player.global_position)
		if all.is_empty() or _t > 70.0 or G.player.dead or v.has("case") or to.length() > 90.0:
			tool = ""
			done = true
			return [Vector3.ZERO, 0.0]
		tool = str(all[0].id)
		if to.length() > 1.8 or not Chase.open(q, G.player.global_position):  # сквозь стену не отдают
			q.state = "walk"
			return [to.normalized(), 3.0 if to.length() > 9.0 else 1.8]
		q._yaw = atan2(-to.x, -to.z)
		q.state = "idle"
		q.wave()
		for st: Dictionary in all:
			G.player.bag.gain(st, q.global_position + Vector3(0, 1.0, 0))
		v.erase("tools")
		G.say(Lang.t("%s: инструмент твой вот, забирай") % q.pname)
		tool = ""
		done = true
		return [Vector3.ZERO, 0.0]


## Староста идёт к решётке сказать узнику, что решил.
class Caller extends Brain:
	var trial: Trial
	var v: Dictionary
	var _t := 0.0
	var _said := 0.0
	var _way: Trip = null
	var _left := false

	func label(q: Person) -> String:
		return q.title() + "\n" + Lang.t("Судит")

	func drive(q: Person, dt: float) -> Array:
		_t += dt
		if not _left:
			_left = true
			_way = Chase.way_out(q)  # застали дома: выходит в свою дверь
		if _way:
			if not _way.go(q, dt):
				return [Vector3.INF, 0.0]
			_way = null
			q.velocity = Vector3.ZERO
		var j := G.folk.jail
		if j.on.is_empty() or _t > 90.0 or j.on.has("nab"):
			done = true
			return [Vector3.ZERO, 0.0]
		var at := j._frame() * (Jail.OUT + Vector3(-1.1, 0, -0.5))
		if j.on.has("yard"):
			at = j.hold_at() + j._frame().basis * Vector3(0, 0, -2.0)
		var to := Brain.to(q, at)
		if _said <= 0.0 and to.length() > 0.9:
			q.state = "walk"
			return [to.normalized(), 1.8]
		var f := G.player.global_position - q.global_position
		q._yaw = lerp_angle(q._yaw, atan2(-f.x, -f.z), minf(1.0, dt * 5.0))
		_said += dt
		if _said > 1.2 and v.has("case"):
			trial.pronounce(v, q)
		if _said > 4.0:
			done = true
		return [Vector3.ZERO, 0.0]


## Староста, свидетель, зеваки: стоят полукругом у огня и смотрят на игрока.
class Stander extends Brain:
	var trial: Trial
	var at := Vector3.ZERO
	var there := false

	func label(q: Person) -> String:
		return q.title() + "\n" + (Lang.t("Судит") if q.index == int(trial.now.get("judge", -1)) else Lang.t("Свидетель") if q.index == int(trial.now.get("wit", -1)) else Lang.t("Слушает"))

	func options(a: Acts, _q: Person) -> bool:
		if trial.now.get("stage", "") == "ask":
			a.list.append(Acts.act(Lang.t("Ответить"), "@talk", "", 0.0, func() -> void: G.hud.open("trial", trial)))
		return true

	func hurt(q: Person, who: Node3D) -> void:
		if who == G.player and not trial.now.is_empty():
			trial._ran(q.village, Lang.t("Ты полез в драку на суде"))

	func drive(q: Person, dt: float) -> Array:
		if trial.now.is_empty():
			done = true
			return [Vector3.ZERO, 0.0]
		var d := Brain.to(q, at)
		if d.length() > (0.45 if not there else 1.2):
			there = false
			return [d.normalized(), 3.0 if d.length() > 9.0 else 1.7]
		there = true
		var f := G.player.global_position - q.global_position
		if f.length() > 14.0:
			f = G.vec(trial.now.spot) - q.global_position
		q._yaw = lerp_angle(q._yaw, atan2(-f.x, -f.z), minf(1.0, dt * 5.0))
		return [Vector3.ZERO, 0.0]


## Присматривает за чужаком, пока тот не отработал: держится поодаль, принимает материал.
class Overseer extends Brain:
	var trial: Trial
	var d: Dictionary

	func label(q: Person) -> String:
		return q.title() + "\n" + Lang.t("Присматривает, как ты работаешь")

	func options(a: Acts, _q: Person) -> bool:
		Debt.options(a, d.who)
		return true

	func hurt(_q: Person, who: Node3D) -> void:
		if who == G.player:
			done = true

	func drive(q: Person, _dt: float) -> Array:
		if not d in G.folk.debts.list or trial.watch != q or not trial.now.is_empty():
			done = true
			return [Vector3.ZERO, 0.0]
		var v := Brain.to(q, G.player.global_position)
		if v.length() > 9.0:
			q.state = "walk"
			return [v.normalized(), 3.4 if v.length() > 18.0 else 1.9]
		q.state = "idle"
		if v.length() > 2.0:
			q._yaw = atan2(-v.x, -v.z)
		return [Vector3.ZERO, 0.0]
