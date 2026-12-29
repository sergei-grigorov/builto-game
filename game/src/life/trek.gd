class_name Trek
extends RefCounted
## Путники: из деревни в деревню ходят пешком. Застала ночь - ставят шалаш, жгут костёр, утром идут дальше.
## Вдали от игрока это только место на дороге, рядом - живые люди.

const PACE := 1.35  # м/с

var list: Array = []  # {from, to, n, way, at, back, stay, camp}
var _tick := 0.0
var _men: Dictionary = {}  # номер похода -> люди
var _camps: Dictionary = {}  # номер похода -> {parts, fire}


func tick(dt: float) -> void:
	_tick -= dt
	for t: Dictionary in list.duplicate():
		_step(t, dt)
	if not _pairs.is_empty():
		_pick()
	if _tick > 0.0:
		return
	_tick = 9.0
	_stir()
	if list.size() < 3 and G.sky.hour() > 6.5 and G.sky.hour() < 15.0 and G.rng.randf() < (0.05 if G.folk.gossip.acts.is_empty() else 0.12):
		var near := G.folk.around(G.player.global_position, 2, true).filter(func(v: Dictionary) -> bool: return v.born)
		if near.size() > 1:
			var a: Dictionary = near[G.rng.randi() % mini(near.size(), 3)]
			var b: Dictionary = near[G.rng.randi() % near.size()]
			for q: Dictionary in near:
				# Есть что рассказать соседям - туда и пойдут.
				if q != a and G.folk.gossip.fresh(a, q):
					b = q
			if a != b and not G.folk.war.at_war(a, b) and int(a.pop) > 3:
				start(a, b)


const QUIET := 0.07  # суток без единого путника в округе - пора кому-нибудь пройти

var _calm := 0.0  # с какого времени вокруг игрока никого


## В округе игрока дороги не пустуют: пока он не смотрит, между соседними деревнями кто-нибудь уже идёт, и путь его лежит мимо.
func _stir() -> void:
	var me := G.player.global_position
	if G.sky.hour() < 7.0 or G.sky.hour() > 17.5 or list.size() > 4 or list.any(func(t: Dictionary) -> bool: return G.flat(place(t)).distance_to(G.flat(me)) < 320.0):
		_calm = G.sky.time
		return
	if G.sky.time - _calm < QUIET:
		return
	_calm = G.sky.time
	var near := G.folk.around(me, 2, true).filter(func(v: Dictionary) -> bool: return v.get("born", false) and int(v.pop) > 3 and not v.has("dead"))
	near.shuffle()
	_pairs.clear()
	for a: Dictionary in near:
		for b: Dictionary in near:
			if a.id == b.id or G.folk.war.at_war(a, b):
				continue
			var way := G.flat(b.p) - G.flat(a.p)
			var to := G.flat(me) - G.flat(a.p)
			var len := way.length()
			if len < 160.0 or len > 900.0:
				continue
			var k := to.dot(way / len)
			if k < 60.0 or k > len - 30.0 or absf(to.cross(way / len)) > 110.0:
				continue  # мимо игрока эта дорога не идёт
			_pairs.append([a, b, maxf(20.0, k - 190.0), len])


var _pairs: Array[Array] = []  # чьи дороги идут мимо игрока: [откуда, куда, с какого места, длина]


## Одна дорога за кадр: ищут, нет ли на ней реки и где через неё переправа, а это тысячи вопросов о воде. Первая годная - и хватит.
func _pick() -> void:
	var q: Array = _pairs.pop_back()
	var p := (q[0].p as Vector3).lerp(q[1].p, float(q[2]) / float(q[3]))
	p.y = G.world.top(p.x, p.z)
	if not Rim.unseen(p) or Seaway.depth(p) > 0.4:
		return
	var since := Laps.open()
	var t := start(q[0], q[1])
	Laps.shut(&"люди: trek, выбор дороги", since)
	if not t.is_empty():
		t.at = q[2]
		_pairs.clear()


## Дорога по суше: если прямая уходит в воду, в поход не идут.
## men и deal - по приказу старосты: сколько человек и с чем, см. Ties.
func start(a: Dictionary, b: Dictionary, men := 0, deal := {}) -> Dictionary:
	var len := G.flat(a.p).distance_to(G.flat(b.p))
	if len > 900.0 or len < 40.0:
		return {}
	var wet := 0
	for i in 40:
		var p: Vector3 = (a.p as Vector3).lerp(b.p, i / 39.0)
		wet += 1 if G.world.water_level(p.x, p.z) > -900.0 else 0
	var by := Rafting.route(a.p, b.p) if wet > 3 else {}
	if wet > 3 and by.is_empty() and deal.is_empty():
		return {}
	var t := {"id": randi() & 0xffffff, "from": a.id, "to": b.id, "n": 1 + G.rng.randi() % 3, "way": len, "at": 14.0, "back": false, "stay": 0.0, "camp": false}
	if not by.is_empty():
		t.a = G.arr(by.a)
		t.b = G.arr(by.b)
	if wet > 3 and by.is_empty():
		t.seek = true  # по приказу идут и в обход воды: дорогу ищет рабочий поток, см. _sought
	if not deal.is_empty():
		t.n = men
		t.deal = deal
		list.append(t)
		return t
	# Везут голодным соседям еды.
	if Larder.days(b) < 1.5 and Larder.days(a) > 3.5 and not G.folk.war.at_war(a, b):
		t.food = 0.3 * Larder.food(a)
		a.food = Larder.food(a) - float(t.food)
	list.append(t)
	if G.folk._live.has(a.id):
		G.say(Lang.t("%s: %s в гости, в деревню %s") % [a.name, Lang.t("пошёл человек") if t.n == 1 else Lang.t("пошли люди"), b.name])
	return t


var _asks: Dictionary = {}  # номер похода -> {way}: дорогу в обход ещё ищут


## Дорога в обход нашлась - пошли, а нет её - с приказом остались дома. true - ещё ждут.
func _sought(t: Dictionary, a: Dictionary, b: Dictionary) -> bool:
	if not _asks.has(t.id):
		var q := {"way": null}
		_asks[t.id] = q
		var from: Vector3 = a.p
		var to: Vector3 = b.p
		G.ask(q, "way", func() -> Array:
			var dry := Ford.overland(from, to)
			return [dry] if not dry.is_empty() else Ford.ferried(from, to))  # за реку - на плоту, где она уже
		return true
	if _asks[t.id].way == null:
		return true
	var way: Array = _asks[t.id].way
	_asks.erase(t.id)
	if way.is_empty():
		_drop(t)
		G.folk.elder.ties.no_road(t.deal, a, b)
		return true
	t.erase("seek")
	t.via = (way[0] as Array).slice(0, -1).map(func(p: Vector3) -> Array: return G.arr(p))
	if way.size() > 1:
		t.a = G.arr(way[1])
		t.b = G.arr(way[2])
	t.way = Ford.length(line(t))
	t.last = G.sky.time
	return false


## Дорога от начала до конца этой половины пути.
static func line(t: Dictionary) -> Array:
	var out: Array = [G.folk.villages[t.from].p] + (t.get("via", []) as Array).map(func(p: Array) -> Vector3: return G.vec(p)) + [G.folk.villages[t.to].p]
	if t.back:
		out.reverse()
	return out


func place(t: Dictionary) -> Vector3:
	var p := Ford.spot(line(t), float(t.at))
	p.y = G.world.top(p.x, p.z)
	return p


func _step(t: Dictionary, dt: float) -> void:
	var a: Dictionary = G.folk.villages.get(t.from, {})
	var b: Dictionary = G.folk.villages.get(t.to, {})
	if a.is_empty() or b.is_empty():
		_drop(t)
		return
	if t.has("seek") and _sought(t, a, b):
		return
	var h := G.sky.hour()
	var night := h > 19.0 or h < 6.0
	var p := place(t)
	var on := _men.has(t.id) or _camps.has(t.id)
	# На виду никто не появляется: пока игрок смотрит, путник идёт по часам. Посреди реки его тоже не ставят.
	var from := Rim.entry(p) if not on and float(t.stay) <= 0.0 and Seaway.depth(p) < 0.4 else p
	if _thinned(t):
		_drop(t)  # погибли в дороге все: идти некому
		return
	var near := Rim.near(p, true) if on else from != Vector3.INF and Seaway.depth(p) < 0.4 and Rim.near(p, true)
	var gone := maxf(0.0, G.sky.time - float(t.get("last", G.sky.time)))
	t.last = G.sky.time
	if gone > 0.25:
		gone *= 0.55  # проспали сутки: ночью никто не шёл
	var go := PACE * maxf(gone * Sky3D.DAY, dt)
	if float(t.stay) > 0.0:
		t.stay -= gone
		if t.stay <= 0.0 and not night:
			t.back = true
			t.at = 10.0
		elif t.stay <= 0.0:
			t.stay = 0.02
	elif night:
		if not t.camp and float(t.at) > 26.0 and float(t.way) - float(t.at) > 26.0:
			t.camp = true
		elif not t.camp:
			t.at += go
	else:
		t.camp = false
		# Рядом с игроком шаг задают сами люди.
		if not _men.has(t.id):
			t.at += go
	if float(t.at) > float(t.way) - 12.0 and float(t.stay) <= 0.0:
		if t.back:
			if t.has("deal"):
				G.folk.elder.ties.home(t.deal, a, _sum(t.deal.get("left", {}), t.deal.got), false)
			_drop(t)
			return
		if t.has("deal") and t.deal.what == "war":
			# Дошли с оружием: дальше бой, а не гости.
			_drop(t)
			if G.folk.war.at_war(a, b) and G.folk.war.raid.is_empty():
				G.folk.war.strike(a, b)
			return
		_visit(t, a, b)
	if near and float(t.stay) <= 0.0:
		var since := Laps.open()
		_show(t, from, a)
		Laps.shut(&"люди: trek, показ", since)
	elif not near:
		_hide(t)
	if t.camp and near and not _camps.has(t.id) and int(_came.get(t.id, [t.n])[0]) >= int(t.n):
		_pitch(t, p)
	elif _camps.has(t.id) and (not near or not t.camp and _leave(t)):
		_strike(t)


## Дошли: обычно в гостях рады, но бывает, что и повздорят.
func _visit(t: Dictionary, a: Dictionary, b: Dictionary) -> void:
	t.stay = 0.08
	G.folk.gossip.visit(a, b)
	b.traffic = float(b.get("traffic", 0.0)) + 0.3
	if t.has("food"):
		Larder.add(b, float(t.food))
		t.erase("food")
		G.folk.war.shift(a, b, 12)
		if a.seen or b.seen:
			G.say(Lang.t("%s: соседи из деревни %s привезли еды") % [b.name, a.name], "ok")
	_hide(t)
	if t.has("deal"):
		var have: Dictionary = t.deal.sell
		t.deal.left = have.duplicate()
		for q: Array in G.folk.elder.ties.settle(t.deal, a, b, have, false).out:
			t.deal.left[q[0]] = int(t.deal.left[q[0]]) - int(q[1])
		t.deal.sell = {}
		return
	if G.rng.randf() < 0.22:
		G.folk.war.shift(a, b, -28)
		if b.seen or a.seen:
			G.say(Lang.t("%s: гостей из деревни %s обидели") % [b.name, a.name], "bad")
		if G.folk.war.value(a, b) < -40:
			G.folk.war.declare(a, b, Lang.t("обидели гостей"))
	else:
		G.folk.war.shift(a, b, 9)
		for k: String in a.knows:
			if G.rng.randf() < 0.3:
				b.knows[k] = true


static func _sum(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := {}
	for d: Dictionary in [a, b]:
		for id: String in d:
			if int(d[id]) > 0:
				out[id] = int(out.get(id, 0)) + int(d[id])
	return out


## Погибших в дороге вычёркивают, и вперёд встаёт следующий: шёл первым один, и без него отряд до самого ухода игрока топтался на
## месте. true - не осталось никого.
func _thinned(t: Dictionary) -> bool:
	if not _men.has(t.id):
		return false
	var men: Array = _men[t.id]
	var live := men.filter(func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Person).is_queued_for_deletion())
	if live.size() == men.size():
		return false
	t.n = int(t.n) - (men.size() - live.size())
	_came[t.id][0] = int(_came[t.id][0]) - (men.size() - live.size())
	var left: Array[Person] = []
	left.assign(live)
	_men[t.id] = left
	for i in left.size():
		if left[i].brain is Walker:
			(left[i].brain as Walker).i = i
	return int(t.n) <= 0


func _show(t: Dictionary, p: Vector3, a: Dictionary) -> void:
	if not _men.has(t.id):
		var none: Array[Person] = []
		_men[t.id] = none
		_came[t.id] = [0, p]
	var i := int(_came[t.id][0])
	if i >= int(t.n):
		return
	_came[t.id][0] = i + 1
	p = _came[t.id][1]
	var w := Walker.new()
	w.trek = t
	w.host = self
	w.i = i
	if t.has("deal"):
		w.arm(t.deal, a)
	elif t.has("food"):
		w._pack = "sandbag" if i % 2 else "crate"  # везут еду - вот она, на плече
	(_men[t.id] as Array[Person]).append(Brain.spawn(a, 300 + i + int(t.id) % 40, ["hunter", "trader", "farmer"][i % 3], p + Vector3(i * 1.1, 0, (i % 2) * 1.2), w))


var _came: Dictionary = {}  # номер похода -> [сколько людей уже вышло, откуда]: место выбрано вне взгляда игрока и для всех одно. По одному за кадр: рождение человека - самое дорогое, что тут есть


func _hide(t: Dictionary) -> void:
	for q: Variant in _men.get(t.id, []):
		if is_instance_valid(q) and q.brain:
			q.brain.done = true
	_men.erase(t.id)
	_came.erase(t.id)


func _drop(t: Dictionary) -> void:
	_hide(t)
	_strike(t)
	list.erase(t)


## Лагерь: шалаш из козелков и лапника, рядом костёр.
func _pitch(t: Dictionary, p: Vector3) -> void:
	var yaw := float(int(t.id) % 60) * 0.1
	var b := Transform3D(Basis(Vector3.UP, yaw), p + Vector3(2.4, 0, 0).rotated(Vector3.UP, yaw))
	b.origin.y = G.world.top(b.origin.x, b.origin.z)
	var ids := []
	var c := {"ids": ids, "fire": null, "at": p, "hut": b.origin}
	_camps[t.id] = c
	var men: Array = _men.get(t.id, []).filter(func(q: Variant) -> bool: return is_instance_valid(q))
	var light := func() -> void:
		if not is_same(_camps.get(t.id), c) or is_instance_valid(c.fire):
			return
		var f := G.fires.make(p + Vector3(0, 0.02, 0), "campfire")
		f.folk = true
		f.fuel = 900.0
		f.rebuild()
		f.ignite()
		c.fire = f
	# Один складывает костёр, остальные ставят шалаш; одинокий путник делает то и другое по очереди.
	c.job = G.folk.tents.up(Tents.hut(b, 0, {"folk": 1, "nail": true, "trek": 1}), ids, b.origin, men.slice(1) if men.size() > 1 else men, light if men.size() < 2 else Callable())
	if men.is_empty() or Rim.hidden(p) or t.has("a"):
		light.call()
	elif men.size() > 1:
		var o := p + Vector3(4.6, 0, 1.0)
		(men[0] as Person).assign([{"go": o, "r": 1.5, "do": "lift", "t": 2.4, "face": o, "carry": "", "wait": 20.0, "fn": Callable()},
			{"go": p + Vector3(0.9, 0, 0.6), "r": 1.4, "do": "tie", "t": 3.0, "face": p, "carry": "firewood", "wait": 20.0, "undo": light, "fn": light}])


## Шалаш: два козелка, жердь и лапник скатами. Возвращает номера деталей.
static func shelter(b: Transform3D, data: Dictionary) -> Array[int]:
	var ids: Array[int] = []
	for q: Array in frame():
		ids.append(G.build.add(q[0], b * (q[1] as Transform3D), q[2], data.duplicate(), true))
	return ids


## Из чего он сложен: [вещь, место в осях шалаша, размер]. По тому же чертежу ставят шалаш и на плот.
static func frame() -> Array:
	var out := []
	var ridge := 1.45
	for x: float in [-1.25, 1.25]:
		for e: float in [-1.0, 1.0]:
			var foot := Vector3(x, -0.1, e * 0.95)
			var top := Vector3(x, ridge + 0.12, -e * 0.08)
			var ax := (top - foot).normalized()
			out.append(["stick", Transform3D(Basis(ax, Vector3.RIGHT.cross(ax), Vector3.RIGHT), (foot + top) * 0.5), Vector3(foot.distance_to(top), 0.08, 0.08)])
	out.append(["stick", Transform3D(Basis.IDENTITY, Vector3(0, ridge, 0)), Vector3(2.9, 0.09, 0.09)])
	for e: float in [-1.0, 1.0]:
		for i in 3:
			var c := Vector3((i - 1) * 0.82, ridge * 0.5 + 0.05, e * 0.55)
			var z := Vector3(0, ridge, -e * 0.95).normalized()
			out.append(["bough_fir", Transform3D(Basis(z, z.cross(Vector3.RIGHT) * 1.0, Vector3.RIGHT).orthonormalized(), c), Vector3(1.75, Camp.BOUGH.y, 0.95)])
	return out


## Уходя, передний заливает костёр. true - огонь погашен, лагерь можно снимать.
func _leave(t: Dictionary) -> bool:
	var c: Dictionary = _camps[t.id]
	var f: Variant = c.fire
	var men: Array = _men.get(t.id, [])
	if not is_instance_valid(f) or not (f as Fire).lit or men.is_empty() or not is_instance_valid(men[0]) or int(c.get("out", 1 << 60)) < Time.get_ticks_msec():
		return true
	if not c.has("out"):
		c.out = Time.get_ticks_msec() + 15000
		Kitchen.send(men[0], f)
	return false


func _strike(t: Dictionary) -> void:
	if not _camps.has(t.id):
		return
	var c: Dictionary = _camps[t.id]
	if c.get("job", {}).size() > 0:
		G.folk.tents.drop(c.job)
	G.folk.tents.down(c.ids, c.hut, _men.get(t.id, []))
	if is_instance_valid(c.fire):
		if t.camp:
			G.fires.drop(c.fire)
		else:
			Kitchen.douse(c.fire)  # ушли - осталось кострище
	_camps.erase(t.id)


## После загрузки лагеря ставятся заново там, где застала ночь.
static func clean() -> void:
	G.build.lifting = true
	for id: int in G.build.parts.keys():
		if (G.build.parts[id] as Build.Piece).data.has("trek"):
			G.build.remove(id)
	G.build.lifting = false
	for f in G.fires.list.duplicate():
		if f.folk and f.kind == "campfire":
			G.fires.drop(f)


func save() -> Array:
	return list.map(func(t: Dictionary) -> Dictionary: return t.duplicate())


func restore(a: Array) -> void:
	list = a
	_pairs.clear()


## Путник: идёт по дороге, ночью у костра, потом спит в шалаше.
class Walker extends Brain:
	var trek: Dictionary
	var host: Trek
	var i := 0
	var _swam: Variant = null  # в какую сторону уже переправился
	var _pack := ""  # что на плече у носильщика

	func _init() -> void:
		polite = true

	## По приказу старосты идут не с пустыми руками: воин с оружием, носильщик с грузом, мастер с молотком.
	func arm(deal: Dictionary, v: Dictionary) -> void:
		if deal.what == "war":
			tool = "bow" if i % 3 == 1 else Folk.arm(v, "spear" if i % 2 == 0 else "axe")
		elif deal.what == "hands":
			tool = Folk.arm(v, "hammer")
		elif deal.what == "peace":
			_pack = "sandbag" if int(deal.get("gift", 0)) > 0 else ""  # дары в мешке
		elif deal.what == "order":
			_pack = (deal.sell as Dictionary).keys()[0] if i == 0 and not (deal.sell as Dictionary).is_empty() else ""  # пушку катят
		else:
			var goods: Array = ((deal.sell if not (deal.sell as Dictionary).is_empty() else deal.got) as Dictionary).keys()
			_pack = Wares.look(goods[i % goods.size()], i) if not goods.is_empty() else ""

	func label(q: Person) -> String:
		if trek.has("deal") and not trek.back:
			var to: String = G.folk.villages[trek.to].name
			match str(trek.deal.what):
				"war":
					return Lang.t("%s, идёт войной на деревню %s") % [q.pname, to]
				"peace":
					return Lang.t("%s, несёт в деревню %s предложение мира") % [q.pname, to]
				"hands":
					return Lang.t("%s, идёт помогать в деревню %s") % [q.pname, to]
				"aid":
					return Lang.t("%s, несёт помощь в деревню %s") % [q.pname, to]
				"trade":
					return Lang.t("%s, несёт товар в деревню %s") % [q.pname, to]
				"order":
					return Lang.t("%s, везёт заказ в деревню %s") % [q.pname, to]
		return Lang.t("%s, %s в деревню %s") % [q.pname, Lang.t("идёт") if not trek.back else Lang.t("возвращается"), G.folk.villages[trek.from if trek.back else trek.to].name]

	func hurt(q: Person, who: Node3D) -> void:
		if who == G.player:
			Feud.add(q, 1)

	func drive(q: Person, _dt: float) -> Array:
		bound = Vector3.INF
		if _pack != "":
			q._carry(_pack if q.state == "walk" else "")
		if not q._steps.is_empty() and not trek.has("a"):
			var by := q._follow(_dt)
			return [by, 1.6 if by != Vector3.ZERO else 0.0]
		var camp: Dictionary = host._camps.get(trek.id, {})
		if trek.camp and not camp.is_empty():
			var h := G.sky.hour()
			var watch := int(trek.n) > 1 and i == floori(fposmod(h - 21.5, 24.0) / 2.7) % int(trek.n)  # один у огня караулит
			if (h > 21.5 or h < 5.4) and not watch:
				var bed: Vector3 = camp.hut + Vector3(0, 0, (i - 1) * 0.6)
				var v := Brain.to(q, bed)
				if v.length() > 0.8:
					return [v.normalized(), 1.3]
				q.state = "sit"
				return [Vector3.ZERO, 0.0]
			var a := i * 1.5 + 2.2
			var seat: Vector3 = camp.at + Vector3(cos(a), 0, sin(a)) * 1.7
			var v := Brain.to(q, seat)
			if v.length() > 0.5:
				q.state = "walk"
				return [v.normalized(), 1.2]
			q.state = "sit"
			var f := Brain.to(q, camp.at)
			q._yaw = atan2(-f.x, -f.z)
			return [Vector3.ZERO, 0.0]
		if trek.has("a"):
			# По реке: дошли до воды, сели на плот, сошли у соседей.
			if not q._steps.is_empty():
				var go := q._follow(_dt)
				if i == 0 and trek.has("via"):
					trek.at = Ford.passed(Trek.line(trek), q.global_position)
				elif i == 0:
					trek.at = float(trek.way) - Brain.to(q, G.folk.villages[trek.from if trek.back else trek.to].p).length()
				return [go, 1.6 if go != Vector3.ZERO and go != Vector3.INF else 0.0]
			var on: Vector3 = G.vec(trek.b if trek.back else trek.a)
			var off: Vector3 = G.vec(trek.a if trek.back else trek.b)
			if _swam != trek.back and Brain.to(q, on).length() < (16.0 if trek.has("via") else Brain.to(q, off).length()):  # до дальней переправы ещё идти в обход
				_swam = trek.back
				var side := (off - on).normalized().cross(Vector3.UP) * (i - 1) * 2.0
				q._steps = [{"go": on + side, "r": 3.0, "do": "lift", "t": 1.0 + i * 2.0, "carry": "", "wait": 200.0, "fn": Callable()}, Rafting.ride(on + side, off + side, 4)]
				q._on = false
				q._left = 0.0
				return [Vector3.ZERO, 0.0]
		q.state = "walk"
		var end: Vector3 = G.folk.villages[trek.from if trek.back else trek.to].p
		var v := Brain.to(q, end)
		if trek.has("via"):
			# В обход воды: от поворота к повороту.
			var road := Trek.line(trek)
			end = Ford.ahead(road, q.global_position)
			v = Brain.to(q, end)
			if i == 0:
				trek.at = Ford.passed(road, q.global_position)
		elif i == 0:
			trek.at = float(trek.way) - v.length()
		if i > 0 and host._men.has(trek.id) and is_instance_valid(host._men[trek.id][0]):
			var lead: Person = host._men[trek.id][0]
			v = Brain.to(q, lead.global_position + lead.global_basis.z * 1.3 * i + lead.global_basis.x * (0.8 if i % 2 else -0.8))
			return [v.normalized(), 1.35 if v.length() < 3.0 else 2.6] if v.length() > 0.5 else [Vector3.ZERO, 0.0]
		bound = end
		return [v.normalized(), Trek.PACE]
