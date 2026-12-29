class_name Ages
## Деревни растут и воюют без игрока. В фоне ничего не считается: сколько прошло, видно по часам мира, и всё недостающее
## достраивается один раз, когда игрок подходит. Новая деревня встаёт такой, будто росла с первого дня.
## Ремёсла игрока расходятся молвой: чем дальше от места, где он впервые это сделал, тем позже о них узнают.

const NEWS := 260.0  # м в сутки идёт молва
const NEAR := 160.0  # соседи видят сразу
const LAG := 1.0  # суток осваивают услышанное
const MOST := 46  # построек в городе
const CITY := 70  # а в большом, с портом и каменными домами

static var clock := -1.0  # день, который сейчас доживает деревня; меньше нуля - живём вместе с миром


static func now() -> float:
	return clock if clock >= 0.0 else G.sky.time


# --- молва


## Игрок или его отряд сделали это впервые: запоминаем когда и где.
static func learn(k: String, at := Vector3.INF) -> void:
	var era := G.folk.era
	if era.has(k):
		return
	if at == Vector3.INF:
		at = G.player.global_position if G.player else Vector3.ZERO
	era[k] = [snappedf(G.sky.time, 0.01), roundf(at.x), roundf(at.z)]


## Дошла ли молва до деревни. lag - сколько суток назад.
static func heard(v: Dictionary, k: String, lag := 0.0) -> bool:
	if (v.knows as Dictionary).has(k):
		return true
	var q: Variant = G.folk.era.get(k)
	if q == null:
		return false
	if q is bool:
		return true  # миры прежних версий: где и когда, уже не узнать
	var far := maxf(0.0, G.flat(v.p).distance_to(Vector2(q[1], q[2])) - NEAR)
	return now() - lag >= float(q[0]) + far / (NEWS * bond(v) * (0.35 if v.get("wild", false) else 1.0))


## Сколько ремёсел игрока здесь знают: от этого зависит, станет ли деревня городом.
static func crafts(v: Dictionary) -> int:
	var n := 0
	for k: String in G.folk.era:
		n += 1 if not k.begins_with("metal") and heard(v, k) else 0
	return n


## До какого металла деревня может дорасти.
static func metal(v: Dictionary, lag := 0.0) -> int:
	for i in range(4, 0, -1):
		if heard(v, "metal%d" % i, lag):
			return i
	return 0


## Металлы игрока записываем, как только он выплавил первый слиток.
static func sync() -> void:
	var best := Folk.reach()
	if G.folk.era.has("metal%d" % best):
		return
	var old := not G.folk.era.has("metal0")
	for i in best + 1:
		if old:
			G.folk.era["metal%d" % i] = true
		else:
			learn("metal%d" % i)


## Услышанное входит в обиход: кирпич, черепица, стекло, фонари. Без игрока и кузнец не стоит на месте.
static func adopt(v: Dictionary) -> void:
	for k: String in Folk.KNOW:
		if not v.knows.has(k) and k != "ship" and heard(v, k, LAG):
			v.knows[k] = true
	if clock >= 0.0 and (v.done as Array).size() > 7:
		v.tier = maxi(Folk.tier(v), metal(v, LAG * 2.0))


# --- рост


## Нрав места 0..1: одна деревня так и останется хутором, другая вырастет в город.
static func vigor(v: Dictionary) -> float:
	return float(absi(hash(str(v.id) + "v")) % 1000) / 1000.0


static func limit(v: Dictionary) -> int:
	if v.has("folks") and int(v.pop) < 2 and str(v.id).begins_with("n"):
		return 5  # одиночка: огонь, дом, огород и колодец
	if v.get("wild", false):
		return 9 + int(6.0 * vigor(v))
	return Fate.cap(v)


## Построек на счету: суда, починки и развалины не в счёт.
static func count(v: Dictionary) -> int:
	var n := -(v.get("ruin", {}) as Dictionary).size()
	for k: String in v.done:
		n += 0 if Folk.FLEET.has(k) or k in ["mend", "rebuild"] else 1
	return maxi(0, n)


const TIGHT := 6.0  # суток не ищут места заново, если его не нашлось

## Есть ли куда расти: место не упёрлось в свой потолок и не пустеет. По большой нужде строят и сверх него.
static func room(v: Dictionary) -> bool:
	if Fate.holds(v):
		return false
	if v.has("tight"):
		if now() - float(v.tight) < TIGHT:
			return G.folk._lost(v) >= 0
		v.erase("tight")
	return count(v) < limit(v) or v.get("want") is String or G.folk._lost(v) >= 0


## Отношение к игроку: где он бывал и не нажил врагов, там чаще вспоминают о нём, быстрее перенимают новое и строятся.
static func bond(v: Dictionary) -> float:
	if int(v.rep) < -5 or not (v.get("feuds", []) as Array).is_empty():
		return 0.8
	if not v.get("seen", false):
		return 1.0
	return 1.3 + clampf(int(v.rep) / 100.0, 0.0, 0.4)


## Построек в сутки, пока игрока нет.
static func pace(v: Dictionary) -> float:
	var k := 0.30 + 0.32 * vigor(v) + 0.11 * Fate.rank(v)
	if int(v.rep) > 0:
		k = maxf(k, 0.8)
	return k * bond(v) * (1.0 + 0.08 * crafts(v)) * (0.35 if v.get("wild", false) else 1.0)


## Сколько построек стояло бы в этой деревне сегодня, если она росла с первого дня.
## Опустевшие росли только до своего последнего дня.
static func size_now(v: Dictionary) -> int:
	var end := Fate.doom(v)
	if end < 0.0:
		return clampi(int(limit(v) * 0.62), 7, 21)
	var least: int = [6, 9, 14, 18][mini(3, Layout.tier(v))] if v.has("hist") else 6
	return clampi(least + int(minf(G.sky.time, end) * pace(v)), mini(least, limit(v)), limit(v))


static func souls(v: Dictionary) -> int:
	return clampi(3 + size_now(v) / 3, 3, 18)


## Заложить новую деревню: один вызов - одна постройка или её часть. Каждая - своего дня: ранние избы простые, поздние
## уже по-новому. most - сколько деталей ставить за раз.
static func found(v: Dictionary, most := 100000) -> void:
	var F := G.folk
	if v.has("laying"):
		_lay(v, most)
		return
	if most < 1000 and not Houses.soon(v):
		return
	if not v.born and Layout.fits(v):
		if most < 1000 and not F.quarter.lay_soon(v):
			return  # улицы размечает рабочий поток, до места ещё далеко
		F.quarter.lay_out(v)
	v.born = true
	v.last = G.sky.time
	if v.get("want") is int or v.get("want") is float:
		v.full = int(v.want)  # недозаложенные в прежних сохранениях
		v.erase("want")
	if not v.has("full"):
		if most < 1000 and not F.scouted(v.p, 2):
			return  # с кем воевать и дружить, ещё не известно
		if most < 1000:
			var c := Laps.open()
			if F.war.apart_soon(v):
				v.full = size_now(v)
			Laps.shut(&"люди: впрок: прошлые войны", c)
			return  # счёт прошлым войнам - сам по себе работа на кадр
		v.full = size_now(v)
		F.war.apart(v)
	var n := (v.done as Array).size()
	clock = G.sky.time * (n + 1.0) / float(v.full)
	adopt(v)
	if n < int(v.full):
		if most < 1000 and not F.place_soon(v):
			clock = -1.0
			return
		var c := Laps.open()
		F._start_next(v)
		if Laps.on:
			Laps.shut(StringName("люди: впрок: заложить: " + str((v.done as Array).back() if not (v.done as Array).is_empty() else "")), c)
	clock = -1.0
	var kin := Laps.open()
	# Место, которому выпала стройка, застают на последнем доме. Позже ждать нечего: хутор уже в своём потолке, новому дому не бывать.
	var held: bool = most < 1000 and not v.get("wild", false) and F.homes(v) > 1 and Fate.doom(v) > G.sky.time and _chosen(v) and (v.done as Array).size() > n and _big(v) and (n + 1 >= int(v.full) - MINOR or _final(v, n))
	if held:
		v.full = (v.done as Array).size()
	Kin.found(v, Layout.souls(v) if v.has("hist") else mini(F.homes(v) * 2, 24))
	if (v.done as Array).size() >= int(v.full) or (v.done as Array).size() == n or v.has("tight"):  # или места больше нет
		Kin.found(v, 0, mini(int(v.pop) / 4, 12))
		v.ready = true
		v.erase("full")
		v.erase("sited")
	Laps.shut(&"люди: впрок: жители", kin)
	if held:
		v.parted = true
		_hold(v)
		return
	v.laying = "found"
	if most >= 1000:
		_lay(v, most)


const SLICE := 7000  # мкс телефона на кадр: детали бывают разные, и десять штук занимали то миллисекунду, то десять


## Детали очередной постройки ставим понемногу, чтобы кадр не вставал. laying: found - место новое, step - дом из тех, что прибавились без
## игрока, part - начатая при игроке, end - брошенная, которую достраивают, пока не видно, next - следующую ещё выбирают.
static func _lay(v: Dictionary, most: int) -> void:
	var F := G.folk
	var soon := most < 1000
	if v.laying == "next":
		if soon and not (Houses.soon(v) and F.place_soon(v)):
			return
		v.erase("laying")
		if soon:
			_begin(v, int(v.get("parts", 0)))
		return
	if soon and F.keel_waits(v):
		return
	if soon and v.laying == "end" and not Rim.unseen(v.get("site", v.p)):
		v.erase("laying")  # уже на виду: доделают руками
		return
	var part: bool = v.laying == "part"  # очередную постройку застанут начатой: остальное доделает артель при игроке
	var at := Time.get_ticks_usec()
	if part or soon:
		var keep := int(v.keep) if part else 1
		while (v.queue as Array).size() > keep:
			if most <= 0 or soon and Time.get_ticks_usec() - at > G.us(SLICE):
				return
			most -= 1
			F._put(v, v.queue.pop_front())
	if part:
		v.erase("laying")
		v.erase("keep")
		return
	if soon:
		if Time.get_ticks_usec() - at > G.us(SLICE / 2):
			return
		if not (v.get("pit", []) as Array).is_empty():
			F.dig_out(v, 1)
			return
		if v.has("tear"):
			F._tear(v, true)
			return
	var c := Laps.open()
	F._finish(v)
	Laps.shut(&"люди: впрок: закончить", c)
	if v.laying != "found":
		F.built(v)
	v.erase("laying")


## Игрок возвращается: считаем, сколько за это время построили, и доводим по одной постройке.
static func owe(v: Dictionary) -> void:
	G.folk.gossip.catch_up(v)
	Fate.live(v)
	if Fate.holds(v):
		return
	var gone: float = G.sky.time - float(v.last)
	if v.has("owed") or gone < 0.5:
		return
	v.erase("parted")
	G.folk.war.apart(v)
	if Larder.hungry(v):
		Fate.plough(v, true)  # расстались впроголодь: пока игрока нет, прибавят огород
	var n := (v.done as Array).size()
	var due := gone * pace(v) + float(v.work) * 0.6
	v.owed = {"t": v.last, "n": clampi(int(due), 0, maxi(maxi(G.folk.elder.steward.line(v), limit(v) - count(v)), int(v.get("want") is String))), "k": 0, "was": n}
	v.work = fmod(due, 1.0) / 0.6  # начатое не пропадает: кто заходит часто, видит ту же стройку, что и пришедший раз в неделю
	Ruins.pass_days(v, gone)
	v.last = G.sky.time


static func step(v: Dictionary, most := 100000) -> void:
	var F := G.folk
	if v.has("laying"):
		_lay(v, most)
		return
	if not (v.queue as Array).is_empty():
		Gifts.spend(v, v.queue)
		v.laying = "step"  # бросили недостроенным, когда игрок ушёл
		if most >= 1000:
			_lay(v, most)
		return
	var soon := most < 1000
	var o: Dictionary = v.owed
	if not o.has("day"):
		o.part = (G.sky.time - float(o.t)) / maxi(1, int(o.n))
		o.till = float(o.t) + float(o.part) * (int(o.k) + 1)
		o.day = 0
		clock = float(o.till)
		adopt(v)
	# Дни проходят по порядку: ребёнок, родившийся в первый день разлуки, к последнему уже взрослый. Долгая разлука - сотни таких шагов, за
	# кадр их проходят сколько успеют.
	var part := float(o.part)
	var end := float(o.till)
	var turns := clampi(int(part * 3.0), 1, 240)
	var at := Time.get_ticks_usec()
	while int(o.day) < turns:
		clock = end - part * (1.0 - (int(o.day) + 1.0) / turns)
		F._kin(v, part / turns)
		o.day = int(o.day) + 1
		if soon and Time.get_ticks_usec() - at > G.us(SLICE):
			clock = -1.0
			return
	clock = end
	if int(o.k) < int(o.n):
		if not o.has("new"):
			o.new = not Fate.mend(v, true) or F._lost(v) >= 0
		if o.new and soon and not (Houses.soon(v) and F.place_soon(v)):
			clock = -1.0
			return
		var was := (v.done as Array).size()
		if o.new:
			F._start_next(v)
		if (v.done as Array).size() > was:
			Gifts.spend(v, v.queue)
			v.laying = "step"
			if not soon:
				_lay(v, most)
		else:
			o.k = o.n  # строить больше нечего
	clock = -1.0
	for k: String in ["day", "part", "till", "new"]:
		o.erase(k)
	o.k = int(o.k) + 1
	if int(o.k) >= int(o.n):
		v.erase("owed")
		v.grew = (v.done as Array).size() - int(o.was)


## Есть ли ещё что достраивать.
static func pending(v: Dictionary) -> bool:
	return v.has("laying") or v.has("owed") or not v.get("ready", false) or Fate.rotting(v)


static func work(v: Dictionary, most := 100000) -> void:
	if not v.has("laying") and v.get("ready", false) and v.has("empty"):
		v.erase("owed")
		Fate.rot(v, most * 2)
		return
	var end: bool = v.get("laying", "") == "end"
	var c := Laps.open()
	var what := str(v.get("laying", "")) if v.has("laying") else "дни" if v.get("ready", false) else "новое место"
	_work(v, most)
	Laps.shut(StringName("люди: впрок: " + what), c)
	if most < 1000 and not end and not pending(v) and not v.get("parted", false):
		_part(v)


## Треть поселений застаёшь посреди стройки: дом уже поднят на треть или на две, люди работают. Очередь может дойти до пашни, колодца
## или прилавка: недостроенными их не видно, поэтому такое доделывают и берутся за следующее, пока не дойдёт до дома.
static func _part(v: Dictionary) -> void:
	var turn := int(v.get("parts", 0))
	if turn == 0:
		Fate.live(v)
	v.parted = true
	v.erase("parts")
	if v.get("wild", false) or not room(v) or not (v.queue as Array).is_empty() or turn == 0 and not _chosen(v):
		return
	if Houses.soon(v) and G.folk.place_soon(v):
		_begin(v, turn)
		return
	v.erase("parted")
	v.parts = turn
	v.laying = "next"


static func _begin(v: Dictionary, turn: int) -> void:
	v.parted = true
	v.erase("parts")
	var F := G.folk
	var was := (v.done as Array).size()
	F._start_next(v)
	if (v.done as Array).size() <= was:
		return  # строить нечего или негде, см. Folk._no_room
	if not _big(v):
		v.laying = "step"
		if turn < MINOR:
			v.parts = turn + 1
			v.erase("parted")  # ещё не всё: за следующее - когда доложат это
		return
	_hold(v)


## Кому из поселений в эти дни выпало строиться: каждому третьему.
static func _chosen(v: Dictionary) -> bool:
	return absi(hash([v.id, int(G.sky.time / 2.0)])) % 100 <= 36


## Видно ли эту постройку недостроенной: дом, а не прилавок и не судно.
static func _big(v: Dictionary) -> bool:
	return (v.queue as Array).size() >= 14 and not Folk.FLEET.has(v.done[-1])


const HOMES: Array[String] = ["house", "rich", "barrack", "hall", "tall", "tower3", "manor", "stone2", "stone3", "block", "pub"]


## Последний ли это дом: строек по счёту ещё много, а встать следующему негде. Места впереди обычно уже выбраны, см. Folk._foresee.
static func _final(v: Dictionary, n: int) -> bool:
	var known: Array = v.get("sited", [])
	if known.size() > n:
		return not known.slice(n + 1).any(func(q: Array) -> bool: return not q.is_empty() and q[0] in HOMES)
	return n * 2 >= int(v.full) and Folk._seat_for(v, "rich", n + 1)[0] == Vector3.INF


## Поднять постройку на треть или на две и так оставить: остальное доделает артель при игроке.
static func _hold(v: Dictionary) -> void:
	var n := (v.queue as Array).size()
	v.plan = (v.queue as Array).duplicate()
	v.stage = "build"
	v.flaw = false
	v.keep = int(n * (0.3 + 0.5 * float(absi(hash([v.id, v.done.size()])) % 100) / 100.0))
	v.laying = "part"
	v.pile = maxf(float(v.get("pile", 0.0)), 14.0)  # и материал у стройки уже лежит


const MINOR := 4  # сколько мелочей подряд доделывают, прежде чем дойдёт до дома


static func _work(v: Dictionary, most: int) -> void:
	if v.get("ready", false) and v.get("laying", "") != "found":
		step(v, most)
	else:
		found(v, most)


## Всё, что не успели, пока игрок шёл.
static func hurry(v: Dictionary) -> void:
	while pending(v):
		work(v)
	owe(v)
	while pending(v):
		work(v)


# --- следы набега


## Недавний набег: один дом стоит обгорелым остовом, жители вот-вот начнут его разбирать.
static func scorch(v: Dictionary) -> void:
	var t := float(v.get("scar", -99.0))
	v.erase("scar")
	if G.sky.time - t > 2.0:
		return
	var F := G.folk
	for i in range(mini((v.done as Array).size(), (v.plots as Array).size()) - 1, -1, -1):
		if not v.done[i] in ["house", "rich"] or (v.get("lost", {}) as Dictionary).has(str(i)):
			continue
		var ids := F._walls(G.vec(v.plots[i]))
		if ids.size() < 12:
			continue
		(v.get_or_add("whole", {}) as Dictionary)[str(i)] = ids.size()
		# Крыша и верх стен сгорели, понизу торчат чёрные венцы.
		ids.sort_custom(func(a: int, b: int) -> bool: return (G.build.parts[a] as Build.Piece).xf.origin.y > (G.build.parts[b] as Build.Piece).xf.origin.y)
		G.build.lifting = true
		for k in ids.size():
			var p: Build.Piece = G.build.parts.get(ids[k])
			if p == null:
				continue
			if k < int(ids.size() * 0.66):
				G.build.remove(p.id)
			elif Items.STUFF[p.stuff].burn:
				p.data.char = 0.9
				p.data.paint = "#3d3330"
		G.build.lifting = false
		return
