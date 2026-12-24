class_name Ages
## Деревни растут и воюют без игрока. В фоне ничего не считается: сколько прошло, видно по часам мира, и всё недостающее
## достраивается один раз, когда игрок подходит. Новая деревня встаёт такой, будто росла с первого дня.
## Ремёсла игрока расходятся молвой: чем дальше от места, где он впервые это сделал, тем позже о них узнают.

const NEWS := 260.0  # м в сутки идёт молва
const NEAR := 160.0  # соседи видят сразу
const LAG := 1.0  # суток осваивают услышанное
const MOST := 46  # построек в самом большом городе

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
	if v.has("folks") and int(v.pop) < 2:
		return 5  # одиночка: огонь, дом, огород и колодец
	if v.get("wild", false):
		return 9 + int(6.0 * vigor(v))
	if int(v.rep) > 0 or v.has("gift"):
		return MOST  # кому игрок помогал, тем расти до города
	return int(lerpf(13.0, MOST - 2.0, vigor(v) * vigor(v)))


## Отношение к игроку: где он бывал и не нажил врагов, там чаще вспоминают о нём, быстрее перенимают новое и строятся.
static func bond(v: Dictionary) -> float:
	if int(v.rep) < -5 or not (v.get("feuds", []) as Array).is_empty():
		return 0.8
	if not v.get("seen", false):
		return 1.0
	return 1.3 + clampf(int(v.rep) / 100.0, 0.0, 0.4)


## Построек в сутки, пока игрока нет.
static func pace(v: Dictionary) -> float:
	var k := 0.35 + 0.55 * vigor(v)
	if int(v.rep) > 0:
		k = maxf(k, 0.8)
	return k * bond(v) * (1.0 + 0.08 * crafts(v)) * (0.35 if v.get("wild", false) else 1.0)


## Сколько построек стояло бы в этой деревне сегодня, если она росла с первого дня.
static func size_now(v: Dictionary) -> int:
	return clampi(6 + int(G.sky.time * pace(v)), 6, limit(v))


static func souls(v: Dictionary) -> int:
	return clampi(3 + size_now(v) / 3, 3, 18)


## Заложить новую деревню: один вызов - одна постройка или её часть. Каждая - своего дня: ранние избы простые, поздние
## уже по-новому. most - сколько деталей ставить за раз.
static func found(v: Dictionary, most := 100000) -> void:
	var F := G.folk
	if v.has("laying"):
		_lay(v, most)
		return
	v.born = true
	v.last = G.sky.time
	if not v.has("want"):
		v.want = size_now(v)
		F.war.apart(v)
	var n := (v.done as Array).size()
	clock = G.sky.time * (n + 1.0) / float(v.want)
	adopt(v)
	if n < int(v.want):
		F._start_next(v)
	clock = -1.0
	v.pop = maxi(int(v.pop), mini(F.homes(v) * 2, 24))
	if (v.done as Array).size() >= int(v.want) or (v.done as Array).size() == n:
		v.ready = true
	v.laying = "found"
	_lay(v, most)


## Детали очередной постройки ставим понемногу, чтобы кадр не вставал.
static func _lay(v: Dictionary, most: int) -> void:
	var F := G.folk
	if (v.queue as Array).size() > most:
		for i in most:
			F._put(v, v.queue.pop_front())
		return
	F._finish(v)
	if v.laying == "step":
		F.built(v)
	v.erase("laying")


## Игрок возвращается: считаем, сколько за это время построили, и доводим по одной постройке.
static func owe(v: Dictionary) -> void:
	G.folk.gossip.catch_up(v)
	var gone: float = G.sky.time - float(v.last)
	if v.has("owed") or gone < 0.5:
		return
	G.folk.war.apart(v)
	var n := (v.done as Array).size()
	v.owed = {"t": v.last, "n": clampi(int(gone * pace(v) + float(v.work) * 0.6), 0, maxi(0, limit(v) - n)), "k": 0, "was": n}
	v.work = 0.0
	v.last = G.sky.time


static func step(v: Dictionary, most := 100000) -> void:
	var F := G.folk
	if v.has("laying"):
		_lay(v, most)
		return
	if not (v.queue as Array).is_empty():
		v.laying = "step"  # бросили недостроенным, когда игрок ушёл
		_lay(v, most)
		return
	var o: Dictionary = v.owed
	var n := maxi(1, int(o.n))
	var part := (G.sky.time - float(o.t)) / n
	clock = float(o.t) + part * (int(o.k) + 1)
	adopt(v)
	for i in clampi(int(part * 4.0), 1, 80):
		F._kin(v, minf(part, 0.25))
	if int(o.k) < int(o.n):
		var was := (v.done as Array).size()
		F._start_next(v)
		if (v.done as Array).size() > was:
			v.laying = "step"
			_lay(v, most)
		else:
			o.k = o.n  # строить больше нечего
	clock = -1.0
	o.k = int(o.k) + 1
	if int(o.k) >= int(o.n):
		v.erase("owed")
		v.grew = (v.done as Array).size() - int(o.was)


## Есть ли ещё что достраивать.
static func pending(v: Dictionary) -> bool:
	return v.has("laying") or v.has("owed") or not v.get("ready", false)


static func work(v: Dictionary, most := 100000) -> void:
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
