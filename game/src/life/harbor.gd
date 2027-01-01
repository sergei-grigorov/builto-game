class_name Harbor
extends RefCounted
## Мореходство деревень идёт следом за игроком. Увидели его судно - строят похожее по длине и мачтам, но такое, какому хватает
## воды. Ошибаются со шпангоутами, вытаскивают пробитое, чистят днища, ставят мачты на уже спущенные. Суда ходят к соседям с
## товаром: рядом с игроком - по волнам, вдали скользят по тому же фарватеру.

const DRAFT: Dictionary = {"boat": 0.45, "dinghy": 0.55, "sailboat": 0.6, "sloop": 0.95, "cutter": 1.25, "ketch": 1.8, "brig": 2.3, "galleon": 3.6}
const SHOW := 95.0
const SPARE := 10.0  # на столько дальше отпускают: у самой границы команду меняли бы туда-сюда
const EVERY := 1.1  # суток между рейсами одной деревни
const FOUL := 0.5  # с такого обрастания тянут на стапель

var hulls: Array = []  # суда игрока, какими их запомнили: {l, m, t, x, z, river, bad, guns}
var trips: Array = []  # рейсы
var jobs: Array = []  # стапель и достройка
var _tick := 6.0
var _men: Dictionary = {}


# --- чему научились у игрока


## Игрок спустил или достроил судно.
func note(v: Vehicle) -> void:
	if v.folk != "" or v._len < 3.0 or not v._wheels.is_empty():
		return
	var p := v.global_position
	var q := {"l": snappedf(v._len, 0.1), "m": v.parts.filter(func(o: Build.Piece) -> bool: return o.item == "mast" and o.data.get("form", "") != "sprit").size(), "t": snappedf(G.sky.time, 0.01), "x": roundf(p.x), "z": roundf(p.z), "river": Exodus._river(p.x, p.z), "bad": false, "guns": v.parts.any(func(o: Build.Piece) -> bool: return o.item == "cannon")}
	for h: Dictionary in hulls:
		if absf(float(h.l) - float(q.l)) < float(q.l) * 0.08:
			# То же судно, но достроенное: новость о нём пойдёт заново.
			if int(q.m) > int(h.m) or q.guns and not h.guns:
				h.m = maxi(int(h.m), int(q.m))
				h.guns = h.guns or q.guns
				h.t2 = q.t
			return
	hulls.append(q)
	if hulls.size() > 8:
		hulls.pop_front()


## Смотрим за судами игрока: достроил, поставил пушки, сел на мель.
func _watch() -> void:
	for n: Node in G.game.vehicles.get_children():
		var v := n as Vehicle
		if v == null or v.folk != "" or v.lost or not v._afloat or v._len < 3.0:
			continue
		note(v)
		if not v.rig.spars.is_empty():
			Ages.learn("sail", v.global_position)
		if v.parts.any(func(o: Build.Piece) -> bool: return o.item == "cannon"):
			Ages.learn("guns", v.global_position)
		if v._len > 20.0 and v.bilge.keel_piece:
			Ages.learn("hull4", v.global_position)
		if v.stuck and Exodus._river(v.global_position.x, v.global_position.z):
			for h: Dictionary in hulls:
				if absf(float(h.l) - v._len) < v._len * 0.08 and not h.bad:
					h.bad = true
					h.t = G.sky.time


## Дошла ли до деревни новость об этом судне.
static func heard(v: Dictionary, h: Dictionary, key := "t") -> bool:
	if not h.has(key):
		return false
	var far := maxf(0.0, G.flat(v.p).distance_to(Vector2(h.x, h.z)) - Ages.NEAR)
	return Ages.now() >= float(h[key]) + far / (Ages.NEWS * Ages.bond(v))


## Подходит ли судно этой деревне: хватает ли воды у берега и не сел ли с таким на мель сам игрок.
func fits(v: Dictionary, kind: String) -> bool:
	if v.get("shoal", "") == kind:
		return false
	var l := float(Shipwright.PLANS[kind].l) if Shipwright.PLANS.has(kind) else 5.0
	if kind == "galleon" and (int(v.pop) < 14 or (v.done as Array).count("galleon") > 0):
		return false
	var s: Array = v.shore
	if Exodus._river(s[0] + cos(float(s[2])) * 10.0, s[1] + sin(float(s[2])) * 10.0):
		for h: Dictionary in hulls:
			if h.bad and l > float(h.l) * 0.62 and heard(v, h):
				return false
	return water(v, 10.0 + l * 0.6) >= float(DRAFT.get(kind, 1.0)) + 0.25


## Глубина у причала на таком удалении от берега: худшая из трёх проб.
static func water(v: Dictionary, r: float) -> float:
	var s: Array = v.shore
	var a := float(s[2])
	var d := 99.0
	for k: float in [0.8, 1.0, 1.3]:
		var x := float(s[0]) + cos(a) * r * k
		var z := float(s[1]) + sin(a) * r * k
		var l := G.world.water_level(x, z)
		d = minf(d, l - G.world.height(x, z) if l > -900.0 else -1.0)
	return d


## Чертёж под размер судна, которое видели у игрока: длина, ширина и мачты с поправкой до четверти.
func tuned(v: Dictionary, kind: String) -> String:
	var base := float(Shipwright.PLANS[kind].l)
	var best := {}
	if kind in Dinghy.KINDS:
		return kind  # лодка у всех одна
	for h: Dictionary in hulls:
		if heard(v, h) and float(h.l) / base > 0.78 and float(h.l) / base < 1.28 and (best.is_empty() or absf(float(h.l) - base) < absf(float(best.l) - base)):
			best = h
	if best.is_empty():
		return kind
	return plan(kind, float(best.l))


static func plan(kind: String, l: float) -> String:
	var c: Dictionary = Shipwright.PLANS[kind]
	var k := l / float(c.l)
	if absf(k - 1.0) < 0.03 or c.has("zones"):
		return kind
	var name := "%s~%.1f" % [kind, l]
	if G.peek(Shipwright.drafts, name) == null:
		var d: Dictionary = c.duplicate(true)
		d.l = snappedf(l, 0.1)
		d.k = snappedf(float(c.k) * k, 0.1)
		d.masts = (c.masts as Array).map(func(m: Array) -> Array: return [m[0], snappedf(float(m[1]) * k, 0.1), m[2]])
		if c.has("sprit"):
			d.sprit = snappedf(float(c.sprit) * k, 0.1)
		G.keep(Shipwright.drafts, name, d)
	return name


# --- всё по порядку


func tick(dt: float) -> void:
	SideLadder.tick(dt)
	for t: Dictionary in trips.duplicate():
		_sail(t, dt)
	for j: Dictionary in jobs.duplicate():
		_work(j, dt)
	_tick -= dt
	if _tick > 0.0:
		return
	_tick = 8.0
	for n: Node in G.game.vehicles.get_children():
		if n.has_node("dolls") and not trips.any(func(t: Dictionary) -> bool: return is_same(t.get("ship"), n)):
			n.get_node("dolls").queue_free()  # рейс кончился, команда разошлась
	for t: Dictionary in trips:
		Temper.sail(t)
	_watch()
	_plan_trip()
	_plan_job()


## Суда деревни. Корпус, который артель ещё достраивает на берегу, не в счёт: в рейс его не посылают, пока не спустят.
static func ships_of(v: Dictionary) -> Array:
	return G.game.vehicles.get_children().filter(func(n: Node) -> bool: return n is Vehicle and (n as Vehicle).folk == str(v.id) and not (n as Vehicle).lost and not n.has_meta("gang"))


func _idle(s: Vehicle) -> bool:
	return s.moored and not s.has_meta("craft") and not s.has_meta("tramp") and not s.sunk and not s.hauling and s.berth == Vector3.INF and not trips.any(func(t: Dictionary) -> bool: return is_same(t.ship, s)) and not jobs.any(func(j: Dictionary) -> bool: return is_same(j.ship, s))


# --- рейсы


func _plan_trip() -> void:
	if not _seek.is_empty():
		_answer()
		return
	if trips.filter(func(t: Dictionary) -> bool: return not t.get("tramp", false)).size() > 2 or G.sky.hour() < 6.0 or G.sky.hour() > 14.0 or G.sky.wind > 0.8:
		return
	for a in G.folk.around(G.player.global_position, 2, true):
		if not a.born or a.get("shore") == null or G.sky.time - float(a.get("sailed", -99.0)) < EVERY or G.rng.randf() < 0.5:
			continue
		var free := ships_of(a).filter(_idle)
		if free.is_empty() or a.get("stay_home", false) and G.folk.elder.heads(a):
			continue  # староста велел без приказа не ходить
		# Крупному у соседней деревни делать нечего: оно идёт от порта к порту.
		for s: Vehicle in free:
			if G.folk.dockside.roam(a, s):
				return
		for b in G.folk.around(a.p, 2, true):
			if b.id != a.id and b.born and G.folk._shore(b) and not G.folk.war.at_war(a, b) and G.rng.randf() < 0.7:
				free.sort_custom(func(p: Vehicle, q: Vehicle) -> bool: return p._len > q._len)
				_ask(a, b, free[G.rng.randi() % mini(free.size(), 2)])
				return


## Причал деревни со стороны воды, где встанет судно такой длины.
static func dock(v: Dictionary, l: float) -> Vector3:
	var s: Array = v.shore
	var a := float(s[2])
	var side := Vector3(-sin(a), 0, cos(a)) * (5.0 + l * 0.3)
	var p := Vector3(s[0], 0, s[1]) + Vector3(cos(a), 0, sin(a)) * (9.0 + l * 0.5) + side
	p.y = G.world.water_level(s[0], s[1]) + 0.1
	return p


## Где в этой деревне встать судну, идущему от from: [откуда подходить, где стоять]. У причала, а если до него килем не дойти - на рейде,
## дальше, где под судном вода; груз и людей оттуда возит шлюпка. Подходят с любой стороны, где чисто: в реке это вдоль берега, а не
## поперёк. Пусто - и рейда нет. Годится для потока.
static func approach(v: Dictionary, l: float, need: float, from: Vector3) -> Array:
	var at := dock(v, l)
	var best := []
	var bd := INF
	for i in 16:
		var d := Vector3(cos(i * TAU / 16.0), 0, sin(i * TAU / 16.0))
		# До самой точки не доходят: см. _go.
		var ok := Dockside._floats(at + d * maxf(3.5, l * 0.4), atan2(d.x, d.z), l, need)
		var r := l * 0.5
		while ok and r < QUAY + l * 0.5:
			ok = Dockside._deep(at + d * r) >= need
			r += 4.0
		var gate := at + d * (QUAY + l * 0.5 - 4.0)
		if ok and G.flat(gate).distance_to(G.flat(from)) < bd:
			bd = G.flat(gate).distance_to(G.flat(from))
			best = [gate, at]
	if not best.is_empty():
		return best
	for r in 14:
		for i in 16:
			var o := at + Vector3(cos(i * TAU / 16.0), 0, sin(i * TAU / 16.0)) * (10.0 + r * 14.0)
			for k in 4:
				if Dockside._floats(o, k * PI * 0.25, l, need + 0.3):
					return [Vector3(o.x, G.world.water_level(o.x, o.z) + 0.1, o.z)]
	return []


## Дорога до деревни вместе с подходом к причалу или рейду. lane - с какой глубиной согласны идти по пути. Пусто - не дойти.
static func route(from: Vector3, v: Dictionary, l: float, need: float, lane := 0.0) -> Array:
	var to := approach(v, l, need, from)
	if to.is_empty():
		return []
	var way := fairway(from, to[0], lane if lane > 0.0 else need)
	return way if way.is_empty() or to.size() < 2 else way + [to[1]]


## Где встанут. INF - негде.
static func haven(v: Dictionary, l: float, need: float, from: Vector3) -> Vector3:
	var to := approach(v, l, need, from)
	return to[-1] if not to.is_empty() else Vector3.INF


## Хватит ли судну воды на прямой от a до самого места b: последние метры не в счёт, туда нос не доходит.
static func _open_run(a: Vector3, b: Vector3, s: Vehicle) -> bool:
	var far := G.flat(b).distance_to(G.flat(a)) - maxf(3.5, s._len * 0.4)
	var d := ((b - a) * Vector3(1, 0, 1)).normalized()
	var r := 0.0
	while r < far:
		if Seaway.depth(a + d * r) < s.draft():
			return false
		r += 2.0
	return true


## Стоит ли судно на рейде: от места, где у этой деревни причал, до него не дотянуться.
static func off_shore(v: Dictionary, s: Vehicle) -> bool:
	return v.get("shore") != null and G.flat(s.global_position).distance_to(G.flat(dock(v, s._len))) > maxf(9.0, s._len * 0.5)


var _seek: Dictionary = {}


## Фарватер на километр ищут рабочие потоки: в главном это рывок.
func _ask(a: Dictionary, b: Dictionary, s: Vehicle) -> void:
	a.sailed = G.sky.time
	var need := s.draft() + 0.15
	var bold: bool = G.rng.randf() < 0.22 - 0.05 * float(a.get("sea", 0))
	var from := s.global_position
	var l := s._len
	var q := {"a": a, "b": b, "s": s, "way": null}
	_seek = q
	G.ask(q, "way", func() -> Array: return route(from, b, l, need, need * (0.45 if bold else 1.0)))


func _answer() -> void:
	if _seek.way == null:
		return
	var q := _seek
	_seek = {}
	var ok: bool = is_instance_valid(q.s) and _idle(q.s) and not (q.way as Array).is_empty()
	if ok and not q.has("deal") and (G.folk.elder.ties.claims(q.s) or q.a.get("stay_home", false) and G.folk.elder.heads(q.a)):
		return  # пока искали дорогу, староста распорядился судном сам
	if ok:
		ok = set_out(q.a, q.b, q.s, q.way, q.get("deal", {}))
	if q.has("deal"):
		G.folk.elder.ties.found(q.deal, ok, not (q.way as Array).is_empty())


const QUAY := 24.0  # ближе к причалу глубину не спрашивают


## Путь по воде клетками по 12 м, до полутора километров. Берега обходит, глубину берёт с запасом need. Годится для потока.
## open - начинают с открытой воды, а не от причала: и первые метры должны быть глубоки.
static func fairway(a: Vector3, b: Vector3, need: float, walls := [], wide := 0.0, open := false) -> Array:
	if OS.get_thread_caller_id() != OS.get_main_thread_id():
		# Есть время - смотрят и между клетками: там прячется камень или коса.
		var clean := _lane(a, b, need, 12.0, true, open, walls, wide)
		if not clean.is_empty():
			return clean
	var way := _lane(a, b, need, 12.0, false, open, walls, wide)
	# Лодка пройдёт и узкой протокой, которую крупные клетки перешагнули: ищем ещё раз помельче.
	if way.is_empty() and need <= 0.7 and G.flat(a).distance_to(G.flat(b)) < 260.0:
		way = _lane(a, b, need, 5.0, false, open, walls, wide)
	# Клетки кладут от самого судна: стоит оно на пару метров иначе - и проход, по которому пришли, попадает между ними. Прежде чем сказать
	# «туда не подойти», смотрят внимательнее. Дело долгое: только в рабочем потоке.
	if way.is_empty() and OS.get_thread_caller_id() != OS.get_main_thread_id() and G.flat(a).distance_to(G.flat(b)) < 700.0:
		way = _lane(a, b, need, 7.0, false, open, walls, wide)
		if way.is_empty() and not open:
			# И от того берега к судну: там клетки лягут иначе.
			way = _lane(b, a, need, 12.0, false, false, walls, wide)
			way.reverse()
		if way.is_empty() and not walls.is_empty():
			# Мимо чужого причала в узкой протоке: щель меньше клетки, смотрят совсем мелко.
			way = _lane(a, b, need, 4.0, false, open, walls, wide)
	return way


## walls - причалы и суда, которые обходят, wide - сколько места судну нужно в каждую сторону от его пути.
## strict - смотреть и между клетками, open - начинают не от причала: и рядом с судном должно быть глубоко.
static func _lane(a: Vector3, b: Vector3, need: float, S: float, strict := false, open := false, walls := [], wide := 0.0) -> Array:
	var most := 9000 if S >= 12.0 else 20000 if S > 4.5 else 40000  # мелких клеток на ту же воду втрое больше
	var w := G.world
	var goal := Vector2i(roundi((b.x - a.x) / S), roundi((b.z - a.z) / S))
	if goal.length() > 130.0:
		return []
	var bars := Warp.grid(a, S, walls, wide) if not walls.is_empty() else {}
	var from := {Vector2i.ZERO: Vector2i.ZERO}
	var cost := {Vector2i.ZERO: 0.0}
	# Очередь корзинами по длине пути: быстрее сортировки.
	var bins: Array = []
	bins.resize(700)
	var at := int(goal.length())
	bins[at] = [Vector2i.ZERO]
	var n := 0
	while at < bins.size() and n < most:
		if bins[at] == null or (bins[at] as Array).is_empty():
			at += 1
			continue
		var c: Vector2i = (bins[at] as Array).pop_back()
		n += 1
		if c == goal:
			var out := [b]
			while c != Vector2i.ZERO:
				c = from[c]
				out.push_front(Vector3(a.x + c.x * S, b.y, a.z + c.y * S))
			var k := 1
			while k < out.size() - 1:
				if ((out[k] - out[k - 1]) as Vector3).normalized().dot(((out[k + 1] - out[k]) as Vector3).normalized()) > 0.995:
					out.remove_at(k)
				else:
					k += 1
			return out
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
			var q := c + d
			var g := float(cost[c]) + d.length()
			if cost.has(q) and float(cost[q]) <= g:
				continue
			var x := a.x + q.x * S
			var z := a.z + q.y * S
			var l := w.water_level(x, z)
			var ends := q.length() * S < QUAY and not open or (q - goal).length() * S < QUAY
			# Последняя клетка бывает на суше: сетка идёт от судна, а место у берега точное, к нему и ведём.
			if q != goal and (l < -900.0 or not ends and l - w.height(x, z) < need):
				continue
			if strict and not ends:
				var mx := x - d.x * S * 0.5
				var mz := z - d.y * S * 0.5
				var ml := w.water_level(mx, mz)
				if ml < -900.0 or ml - w.height(mx, mz) < need:
					continue
			if not bars.is_empty() and (bars.has(q) or bars.has(c)):
				var x1 := Vector2(b.x, b.z) if q == goal else Vector2(x, z)
				if Warp.barred(Vector2(a.x + c.x * S, a.z + c.y * S), x1, (bars.get(q, []) as Array) + (bars.get(c, []) as Array), wide):
					continue
			cost[q] = g
			from[q] = c
			var f := mini(bins.size() - 1, int(g + (goal - q).length()))
			if bins[f] == null:
				bins[f] = []
			(bins[f] as Array).append(q)
			at = mini(at, f)
	return []


## Снарядить рейс. Бывалый капитан обходит мели, а неумелый порой режет путь и садится.
## deal - приказ старосты: что везти и что взять взамен, см. Ties.
func set_out(a: Dictionary, b: Dictionary, s: Vehicle, way := [], deal := {}) -> bool:
	if [a, b].any(func(v: Dictionary) -> bool: return Dockside._port(v).is_empty() and not G.folk._shore(v)):
		return false  # рейс начинают и кончают у воды: деревне в глубине суши грузить судно негде
	a.sailed = G.sky.time
	G.folk.dockside.wake(s)  # бродило по счёту - дальше плывёт само: иначе корпус шёл бы сквозь отмели, а команда стояла без дела
	var from := s.global_position
	var need := s.draft() + 0.15
	if way.is_empty():
		way = route(from, b, s._len, need)
	if way.is_empty():
		return false
	# Стоит у себя на мели или за ней - так же обратно и не войти: домой придёт к чистому причалу или на свой рейд.
	var ends := [from]
	if a.get("shore") != null and not (_under(s, from) >= s.draft() and _open_run(way[0], from, s)):
		var in_ := approach(a, s._len, need, way[0])
		ends = in_ if not in_.is_empty() else ends
	var home: Vector3 = ends[-1]
	var t := {"id": randi() & 0xffffff, "from": a.id, "to": b.id, "ship": s, "at": G.arr(from), "home": G.arr(home), "yaw": s.global_rotation.y, "way": way.map(func(p: Vector3) -> Array: return G.arr(p)), "back": way.map(func(p: Vector3) -> Array: return G.arr(p)), "leg": "load", "t": 0.025, "last": G.sky.time, "need": need, "load": {}, "stuck": 0.0}
	(t.back as Array).reverse()
	(t.back as Array).append_array(ends.map(func(p: Vector3) -> Array: return G.arr(p)))
	trips.append(t)
	# Товар выносят к воде и грузят люди: отойдут, когда всё на борту.
	var goods := pick(a, s)
	if not deal.is_empty():
		t.deal = deal
		goods = (deal.sell as Dictionary).keys().map(func(id: String) -> Array: return [id, int(deal.sell[id]), "s"])
		for q: Array in goods:
			a.stock[q[0]] = int(a.stock.get(q[0], 0)) + int(q[1])  # со склада его сейчас снимет сама погрузка
	G.folk.freight.carry(a, s, [], goods, t)
	if a.seen and G.folk._live.has(a.id):
		G.say(Lang.t("%s: судно грузят товаром и отправляют в деревню %s") % [a.name, b.name])
	return true


## Что деревня отдаёт на судно: чего у своих в избытке, а сытые везут голодным еду. [вещь, сколько, откуда], см. Freight.
static func pick(v: Dictionary, s: Vehicle, keep_food := false) -> Array:
	var out := []
	var room := clampi(int(s._len * 1.6), 6, 40)
	for id: String in v.get("stock", {}):
		var n := int(v.stock[id]) / 2
		if n > 0 and out.size() < 4 and id != "coin":
			out.append([id, mini(n, room / 3), "s"])
	if Larder.days(v) > 3.0 and not keep_food:
		var n := int(minf(room * 0.5, Larder.food(v) * 0.25) / maxf(0.1, Beach._fill("bread")))
		if n > 0:
			out.append(["bread", n, "f"])
	return out


## Что судно привезло.
static func unload(t: Dictionary) -> Array:
	var out := []
	for id: String in t.load:
		if int(t.load[id]) > 0 and Items.has(id):
			out.append([id, int(t.load[id]), "s"])
	var n := roundi(float(t.get("food", 0.0)) / maxf(0.1, Beach._fill("bread")))
	if n > 0:
		out.append(["bread", n, "f"])
	return out


## Судно грузилось там, где его никто не видел: товар уже на борту.
func _lade(t: Dictionary, v: Dictionary, s: Vehicle) -> void:
	t.load = {}
	for q: Array in pick(v, s):
		if q[2] == "f":
			t.food = Beach._fill(q[0]) * int(q[1])
			v.food = Larder.food(v) - float(t.food)
		else:
			t.load[q[0]] = int(q[1])
			v.stock[q[0]] = int(v.stock[q[0]]) - int(q[1])
	_cargo(s, t.load)


## Груз виден на палубе.
func _cargo(s: Vehicle, load: Dictionary) -> void:
	var old := s.get_node_or_null("cargo")
	if old:
		s.remove_child(old)
		old.queue_free()
	s.set_meta("load", load.duplicate())
	if load.is_empty():
		return
	var n := Node3D.new()
	n.name = "cargo"
	n.position = Mate.on_deck(s, Vector3(0, 0, 0)) if s._len > 6.5 else Vector3(0, 0.1, 0)
	s.add_child(n)
	Cargo.tied(n, load.keys().map(func(id: String) -> Array: return [id, load[id]]), 1 if Abode.holds(s) else clampi(load.size() + 1, 1, 4 if s._len > 6.5 else 2))


## Пришли с товаром: новости общие, соседи дружнее. Сам товар и монеты переходят по мере того, как его выносят на берег.
func _trade(_t: Dictionary, v: Dictionary, from: Dictionary) -> void:
	for id: String in from.knows:
		v.knows[id] = true
	G.folk.war.shift(from, v, 5)
	G.folk.gossip.visit(from, v)
	from.sea = minf(4.0, float(from.get("sea", 0.0)) + 0.5)


## Сколько живых людей этого рейса на судне.
func _hands_on(t: Dictionary) -> int:
	return (_men.get(t.id, []) as Array).filter(func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Person).dead).size()


## Все ли свои на борту. Кто ещё идёт с берега или плывёт к борту, того ждут: true - стоят. Полторы минуты прошли, а он всё на суше -
## остаётся дома, лишь бы на судне было кому работать. Из воды подбирают, сколько бы ни плыл, но не дольше пяти минут.
func _waits(t: Dictionary, dt: float) -> bool:
	var men: Array = _men.get(t.id, [])
	var late := men.filter(func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Person).dead and (q as Person).brain is Hand and (((q as Person).brain as Hand).landed or (q as Person).boarding != null and not t.leg in ["out", "home"]))
	if late.is_empty() or t.get("foe", false):
		t.erase("behind")
		return false
	t.behind = float(t.get("behind", 0.0)) + dt
	if float(t.behind) < 90.0:
		return true
	for q: Person in late:
		if q.boarding != null or Seaway.depth(q.global_position) > 0.4 or men.size() - late.size() < 1:
			continue
		men.erase(q)
		if (q.brain as Hand).helm:
			for o: Variant in men:
				if is_instance_valid(o) and (o as Person).brain is Hand and not o in late:
					((o as Person).brain as Hand).helm = true
					break
		q._get_up()
		Leaver.send(q)
	if late.any(func(q: Person) -> bool: return q in men) and float(t.behind) < 300.0:
		return true
	return false


func _sail(t: Dictionary, dt: float) -> void:
	var s: Vehicle = t.ship if is_instance_valid(t.ship) else null
	var a: Dictionary = G.folk.villages.get(t.from, {})
	var b: Dictionary = G.folk.villages.get(t.to, {})
	if t.get("prize", false):
		trips.erase(t)
		_men.erase(t.id)
		if s:
			G.folk.dockside.wake(s)
		if t.has("camp"):
			_strike(t.camp)
		return
	if s != null and s.has_meta("grab") and not s.lost and not s.sunk:
		t.last = G.sky.time  # взяли на абордаж: рейс стоит, пока не отпустят, см. Prize
		return
	if s != null and s.driven and not s.lost and not s.sunk and _men.has(t.id) and _hands_on(t) > 0:
		t.last = G.sky.time  # пока правит чужой, рейс не идёт: отдаст штурвал - судно не прыгнет на всё это время вперёд
		return  # у штурвала чужой, но команда на месте: разбирается с ним сама, см. Seize
	if s == null or s.lost or s.sunk or a.is_empty() or b.is_empty() or s.driven:
		trips.erase(t)
		_crew_off(t)
		if s and not s.lost:
			_cargo(s, {})
			G.folk.dockside.wake(s)
		return
	var gone := maxf(0.0, G.sky.time - float(t.last))
	t.last = G.sky.time
	var near := s.global_position.distance_to(G.player.global_position) < (SHOW if not t.get("tramp", false) else SHOW + 35.0) + (SPARE if _men.has(t.id) else 0.0) or G.folk.culprit.keeps(t)
	if near != _men.has(t.id):
		if near:
			_crew_on(t, s, a)
		else:
			_crew_off(t, true)
	Settlers.ride(t, s, near or s.global_position.distance_to(G.player.global_position) < Fate.ROWED and Settlers.aboard.has(t.id) and t.leg == "stay")
	t.at = G.arr(s.global_position)
	var dolls: bool = not near and t.leg != "ashore"
	if not t.get("tramp", false) and t.get("dolls", false) != dolls:
		# Издали на палубе фигурки: судно без людей не ходит, а вблизи на их местах живые.
		t.dolls = dolls
		G.folk.dockside._dolls(t, s, 1 if s._len < 5.0 else 2 if s._len < 9.0 else 4)
		(s.get_node("dolls") as Node3D).visible = dolls
	if near:
		_pass_by(t, s)
	if t.get("tramp", false):
		G.folk.dockside.sail(t, s, a, gone, dt, near)
		return
	match t.leg:
		"load", "stay":
			t.t = float(t.t) - gone
			var o := G.folk.freight.of_trip(t)
			if o and float(t.t) < -0.35 and not t.get("late", false):
				t.late = true
				G.folk.freight.cancel(o)
			if float(t.t) > 0.0 or G.sky.is_night() or o != null or t.leg == "stay" and t.has("settlers"):
				return
			if _waits(t, dt):
				return
			if t.leg == "stay" and t.has("deal") and t.deal.what == "tour":
				var next := G.folk.elder.ties.sail_on(t, s)
				if next == "wait":
					return
				t.leg = next
			else:
				if t.leg == "stay":
					t.way = t.back
				t.leg = "out" if t.leg == "load" else "home"
			t.off = G.arr(s.global_position)
			t.erase("late")
			s.berth = Vector3.INF
		"ashore":
			# Ночь или пустые бочки: пристали к берегу или острову, разбили стоянку, набрали воды и дичи.
			t.t = float(t.t) - gone
			if float(t.t) <= 0.0 and not G.sky.is_night():
				t.recall = float(t.get("recall", 0.0)) + dt
				if _waits(t, dt):
					return
				t.erase("recall")
				_strike(t.camp)
				t.erase("camp")
				t.leg = t.then
				t.fresh = 0.9
				t.isle = false
		"out", "home":
			# Человек в воде важнее своего отставшего и ночлега: его окликают, даже если стоят и ждут кого-то с берега.
			if near and _meet(t, s, a, dt):
				return
			if _waits(t, dt):
				_rest(s)  # кто-то свой ещё на берегу или в воде у борта: без него не уходят
				return
			t.fresh = float(t.get("fresh", 0.9)) - gone
			if (G.sky.is_night() or float(t.fresh) < 0.0) and float(t.stuck) <= 0.0 and G.sky.time > float(t.get("ask", 0.0)):
				t.ask = G.sky.time + 0.01
				var p := Exodus.shore_near(s.global_position, 75.0)
				if p == Vector3.INF and float(t.fresh) < 0.0 and not t.get("isle", false):
					# В открытом море вода на исходе: сворачивают к ближайшему острову, если к нему можно подойти.
					var isle := Exodus.shore_near(s.global_position, 420.0)
					t.isle = true
					if isle != Vector3.INF:
						var by := fairway(s.global_position, isle + (s.global_position - isle).normalized() * 30.0, float(t.need))
						if not by.is_empty():
							t.way = by.map(func(q: Vector3) -> Array: return G.arr(q)) + [G.arr(s.global_position)] + t.way
							if near:
								G.say(Lang.t("Вода на исходе: судно сворачивает к острову"))
				if p != Vector3.INF:
					t.then = t.leg
					t.leg = "ashore"
					t.t = 0.12
					t.camp = G.folk.exodus._pitch(p, 1)
					s.moored = true
					if near:
						G.say(Lang.t("Судно пристало к берегу: команда ночует и пополняет запасы"))
					return
			if t.get("stop", false):
				_rest(s)  # в дрейфе: спускают шлюпку
				return
			if _go(t, s, maxf(dt, gone * Sky3D.DAY)):
				return
			s.moored = true
			if t.leg == "out":
				t.leg = "stay"
				t.t = 0.06
				_wage(t, s, a)
				_tell(t)
				_trade(t, b, a)
				b.traffic = float(b.get("traffic", 0.0)) + 1.0  # поток судов: см. Fate.press
				if t.has("deal"):
					var r := G.folk.elder.ties.settle(t.deal, a, b, t.load, true)
					G.folk.freight.carry(b, s, r.out, r.into, t, int(r.pay), a.id)
				else:
					G.folk.freight.carry(b, s, unload(t), pick(b, s), t, mini(12, int(b.coins) / 4), a.id)
				if b.seen and G.folk._live.has(b.id):
					G.say(Lang.t("%s: пришло судно с товаром из деревни %s") % [b.name, a.name], "ok")
			else:
				_trade(t, a, b)
				_wage(t, s, a)
				_tell(t)
				var home := unload(t)
				if not home.is_empty():
					G.folk.freight.carry(a, s, home, [], t, mini(12, int(a.coins) / 4) if not t.has("deal") else 0, b.id)
				if t.has("deal"):
					G.folk.elder.ties.home(t.deal, a, t.load, true)
				s.moored = false
				s.berth = G.vec(t.home)
				trips.erase(t)
				_crew_off(t)
				if a.seen and G.folk._live.has(a.id):
					G.say(Lang.t("%s: судно вернулось из деревни %s") % [a.name, b.name], "ok")


var _anew: Dictionary = {}  # рейс -> дорога, которую меряют заново: {way}. В запись не идёт: загрузят - пойдут прежней


## Судно свернуло с фарватера или уткнулось: дорогу до того же места меряют от того места, где стоит, и у самого борта тоже.
func _afresh(t: Dictionary, s: Vehicle) -> void:
	if t.get("tramp", false) or _anew.has(t.id) or (t.way as Array).is_empty() or t.has("visit"):
		return  # visit - завернули к человеку в воде: дорога сейчас до него, а мерить надо до порта, и мерят её, когда пойдут дальше
	var from := s.global_position
	# К причалу подходят с чистой стороны, см. approach: этот последний отрезок оставляют как есть.
	var ends: Array = (t.way as Array).slice(-2).map(func(p: Array) -> Vector3: return G.vec(p))
	var tail: Array = ends.slice(1) if ends.size() > 1 and G.flat(ends[0]).distance_to(G.flat(ends[1])) < QUAY + s._len * 0.5 else []
	var to: Vector3 = ends[0] if not tail.is_empty() else ends[-1]
	var need := float(t.need)
	var q := {"way": null}
	_anew[t.id] = q
	G.ask(q, "way", func() -> Array:
		for more: float in [0.5, 0.0]:
			for S: float in [12.0, 7.0]:
				var way := _lane(from, to, need + more, S, true, true)
				if not way.is_empty():
					return way + tail
		return [])


## Шаг по фарватеру. true - ещё в пути.
func _go(t: Dictionary, s: Vehicle, dt: float) -> bool:
	if t.get("tramp", false):
		return G.folk.dockside.glide(t, s, dt)
	if _anew.has(t.id) and float(t.get("hail", 0.0)) <= 0.0:
		var got: Variant = _anew[t.id].way
		if got == null:
			_rest(s)
			return true  # пока промеряют, стоят на месте
		_anew.erase(t.id)
		if not (got as Array).is_empty():
			t.way = (got as Array).map(func(q: Vector3) -> Array: return G.arr(q))
	var way: Array = t.way
	if way.is_empty():
		return false
	var p := s.global_position
	var to := (G.vec(way[0]) - p) * Vector3(1, 0, 1)
	if to.length() < maxf(3.5, s._len * 0.4):
		way.pop_front()
		return not way.is_empty()
	if float(t.stuck) > 0.0:
		t.stuck = float(t.stuck) - dt / Sky3D.DAY
		_rest(s)
		if float(t.stuck) <= 0.0:
			t.freed = 6.0
			if _men.has(t.id):
				G.say(Lang.t("Команда столкнула судно с мели, идут дальше"), "ok")
		return true
	t.freed = maxf(0.0, float(t.get("freed", 0.0)) - dt)
	# У причалов мелко с обоих концов, и фарватер это допускает: там не садятся на мель, а подходят и отходят.
	var berthed: bool = t.has("off") and G.flat(G.vec(t.off) - p).length() < QUAY or G.flat(G.vec(way[-1]) - p).length() < QUAY
	if float(t.freed) <= 0.0 and way.size() > 1 and not berthed and Seaway.depth(p) < float(t.need) * 0.72:
		return _sat(t, s)  # срезали через отмель: сидят и ждут, пока столкнут
	var sp := 1.7 if s._len < 6.5 else 2.4
	var d := to.normalized()
	if not G.terrain.loaded(p) or s.freeze or s.global_position.distance_to(G.player.global_position) > 150.0:
		# Вдали судно идёт сразу по нескольким отрезкам: пока игрок спит или спешит, проходят часы.
		s.moored = false  # якорь выбран ещё у причала, а не когда игрок окажется рядом посреди моря
		s.weigh = {}
		var left := sp * dt
		var q := p
		while not way.is_empty():
			var leg := (G.vec(way[0]) - q) * Vector3(1, 0, 1)
			if leg.length() > 0.1:
				d = leg.normalized()
			if leg.length() > left:
				q += d * left
				break
			left -= leg.length()
			q += leg
			if way.size() == 1:
				break
			way.pop_front()
		var l := G.world.water_level(q.x, q.z)
		q.y = l + 0.05 if l > -900.0 else p.y
		s.global_transform = Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.z)), q)
		s.reset_physics_interpolation()
		return true
	var fw := (-s.global_basis.z * Vector3(1, 0, 1)).normalized()
	var off := fw.signed_angle_to(d, Vector3.UP)
	if absf(off) > 2.6 and float(t.get("side", 0.0)) != 0.0:
		off = absf(off) * float(t.side)  # дорога точно за кормой: начали в одну сторону - в ту и доворачивают
	t.side = signf(off)
	var turn := clampf(off, -1.0, 1.0)
	if Weigh.holds(s, _men.get(t.id, [])):
		return true  # сперва выбирают якорь
	if _pry(t, s, off, dt):
		return true
	# Правят, а судно ни с места: уткнулось. Не давят в берег, а ищут дорогу отсюда; и это не помогло - сели, будут сталкивать.
	var go := _headway(t, s, fw, turn, sp)
	# Начали разворот на месте - доводят его до конца, а не бросают шесты на каждой яме.
	var spin := float(t.get("astern", 0.0)) <= 0.0 and (go <= 0.0 or bool(t.get("spin", false)) and absf(turn) >= 0.3)
	t.spin = spin
	go = 0.0 if spin else go  # крутятся на месте: где мелко, оттуда уже отошли, см. _pry
	var hands := _shift(t, s, "spin", s.global_basis.x * -signf(turn)) if spin else 0.0
	var still := absf(turn) < 0.5
	if spin:
		# Поворот виден по курсу, а не по скорости: волна водит нос и у того, кто упёрся.
		still = hands > 0.0 and absf(angle_difference(float(t.get("from_yaw", s.global_rotation.y + 1.0)), s.global_rotation.y)) < 0.15
		if not still and hands > 0.0:
			t.from_yaw = s.global_rotation.y
			t.slow = 0.0  # поворачивается: значит, не упёрлось
	else:
		t.erase("from_yaw")
		t.erase("bow")
	var idle: bool = still and G.flat(s.linear_velocity).length() < 0.25 and float(t.get("hail", 0.0)) <= 0.0
	t.slow = float(t.get("slow", 0.0)) + dt if idle else maxf(0.0, float(t.get("slow", 0.0)) - dt)
	if float(t.slow) > 8.0:
		t.slow = 0.0
		t.balk = int(t.get("balk", 0)) + 1
		if int(t.balk) % 3 == 0:
			t.erase("off")
			t.stuck = 0.02
		else:
			t.astern = 10.0
	if float(t.get("astern", 0.0)) > 0.0:
		# Сползают с мели кормой вперёд, как пришли, и уже оттуда меряют дорогу: упираются шестами с носа.
		var by := _shift(t, s, "pole", -fw)
		if by > 0.0:
			t.astern = float(t.astern) - dt
		s.lead(-fw * 0.8 * by, 6.0 if s.stuck else 0.8, 0.0, 1.5)  # сидит - упираются изо всех сил
		if float(t.astern) <= 0.0:
			_afresh(t, s)
		return true
	if spin:
		s.lead(fw * go * hands, 0.8, clampf(off / 0.4, -1.0, 1.0) * minf(0.42, 2.2 / s._len) * hands, 5.0)
	else:
		# На ходу правит руль: длинное судно описывает дугу шире, но не шире, чем нужно, чтобы попасть в точку пути.
		s.lead(fw * go, 0.8, turn * minf(0.42, 4.0 / s._len), 1.5)
	return true


## Идёт ли это судно в рейс, пусть и медленно: никого не ждёт, на мели не сидит, шлюпку не спускает.
static func under_way(s: Vehicle) -> bool:
	return G.folk.harbor.trips.any(func(t: Dictionary) -> bool: return is_same(t.get("ship"), s) and not t.get("tramp", false) and t.leg in ["out", "home"] and not t.get("stop", false) and float(t.get("hail", 0.0)) <= 0.0 and float(t.get("stuck", 0.0)) <= 0.0)


## Село на мель: сидят и ждут. Третий раз за рейс - дальше не идёт.
func _sat(t: Dictionary, s: Vehicle) -> bool:
	t.stuck = G.rng.randf_range(0.04, 0.12)
	var a: Dictionary = G.folk.villages[t.from]
	a.sea = float(a.get("sea", 0.0)) + 1.0
	t.hits = int(t.get("hits", 0)) + 1
	if int(t.hits) > 2:
		trips.erase(t)
		_crew_off(t)
		_cargo(s, {})
		strand(a, s)
		return true
	if _men.has(t.id):
		G.say(Lang.t("Судно из деревни %s село на мель") % a.name, "bad")
		G.snd.any("creak", 3, s.global_position, 2.0)
	return true


## Сидит килем или развернуться негде - корма заденет откос: сперва отходят шестами туда, где под всем корпусом больше воды, хоть боком.
## true - этим и заняты.
func _pry(t: Dictionary, s: Vehicle, off: float, dt: float) -> bool:
	if s._len < 6.5:
		return false
	t.ring = float(t.get("ring", 0.0)) - dt
	if float(t.ring) <= 0.0:
		t.ring = 1.0
		# У самого места прихода берег рядом всегда: ради разворота там не отходят, а швартуются. Севших сталкивают и там.
		var left := G.flat(G.vec(t.way[-1]) - s.global_position).length()
		t.down = s.stuck or _under(s, s.global_position) < s.draft() - 0.05  # киль уже в грунте
		var tight: bool = t.down and left > maxf(3.5, s._len * 0.4) + 1.0 or left > QUAY and absf(off) > 0.5 and _ring(s, s.global_position) < float(t.need) + (0.10 if t.has("pry") else -0.15)  # отходят с запасом, чтобы не начинать снова
		if not tight or not t.has("pry") or float(t.pry) > float(t.get("pry_ask", 0.0)):
			var d := _deeper(s, float(t.need)) if tight else Vector3.ZERO
			t.pry_ask = float(t.get("pry", 0.0)) + 5.0
			if d == Vector3.ZERO:
				if t.has("pry"):
					t.erase("pry")
					_afresh(t, s)  # отошли: дорогу меряют отсюда
				t.ring = 4.0 if tight else 1.0
				return false
			t.pry = float(t.get("pry", 0.0))
			t.pry_to = [d.x, d.z]
	if not t.has("pry"):
		return false
	t.spin = false
	var to := Vector3(t.pry_to[0], 0, t.pry_to[1])
	var by := _shift(t, s, "pole", to)
	t.pry = float(t.pry) + (dt if by > 0.0 else 0.0)
	if float(t.pry) > 60.0:
		t.erase("pry")
		if t.down:
			return _sat(t, s)  # за минуту не столкнули: ждут воды
		t.ring = 20.0  # просторнее здесь не найти: разворачиваются как есть
		return false
	# Не сидит - на отходе заодно и разворачивают: с каждым метром воды под кормой становится больше.
	s.lead(to * 0.8 * by, 6.0 if t.down else 0.8, 0.0 if t.down else clampf(off / 0.4, -1.0, 1.0) * minf(0.42, 2.2 / s._len) * 0.6 * by, 1.5 if t.down else 5.0)
	return true


## Самое мелкое место на круге, который корпус опишет, разворачиваясь здесь.
static func _ring(s: Vehicle, p: Vector3) -> float:
	var out := INF
	for i in 12:
		out = minf(out, Seaway.depth(p + Vector3(cos(i * TAU / 12.0), 0, sin(i * TAU / 12.0)) * s._len * 0.5))
	return out


## Сколько воды в самом мелком месте под килем, если поставить судно сюда тем же курсом.
static func _under(s: Vehicle, p: Vector3) -> float:
	var fw := (-s.global_basis.z * Vector3(1, 0, 1)).normalized()
	var low := INF
	for k: float in [-0.45, -0.2, 0.0, 0.2, 0.45]:
		low = minf(low, Seaway.depth(p + fw * s._len * k))
	return low


## Куда подать судно, чтобы воды под ним стало больше. Ноль - кругом не лучше.
static func _deeper(s: Vehicle, need: float) -> Vector3:
	var worth := func(p: Vector3) -> float: return minf(_under(s, p), need + 0.5) + 0.5 * minf(_ring(s, p), need + 0.3)
	var p0 := s.global_position
	var top: float = (worth.call(p0) as float) + 0.1
	var best := Vector3.ZERO
	for far: float in [3.0, 7.0]:
		for i in 16:
			var d := Vector3(cos(i * TAU / 16.0), 0, sin(i * TAU / 16.0))
			var v: float = (worth.call(p0 + d * far) as float) - far * 0.02
			if v > top:
				top = v
				best = d
	return best


const POLE := 4.5  # глубже этого шестом до дна не достать
const TARRY := 30000  # мс: столько ждут, пока кто-нибудь дойдёт до места, а потом расставляют людей заново


## Судно без хода двигает команда: шестами с борта, а где до дна не достать - выбирают шкот вынесенного на ветер стакселя или гика. Лодку
## разворачивают вёслами, а судно, на котором издали одни фигурки, - по счёту полной команды. Возвращает, во сколько силы это идёт:
## 0 - люди ещё не дошли до мест, 1 - все руки при деле.
func _shift(t: Dictionary, s: Vehicle, how: String, to: Vector3) -> float:
	if s._len < 6.5 or not _men.has(t.id):
		return 1.0
	var far := Seaway.depth(s.global_position) > POLE
	var deep := far and s.rig.can_back()
	var bow := true
	if deep and how == "spin":
		# Стаксель на ветру валит нос под ветер, а чтобы привести к ветру, выбирают гика-шкот на корме. Решают раз на весь поворот.
		if not t.has("bow"):
			t.bow = signf((s.global_basis.inverse() * Vehicle.wind_dir()).x) == signf((s.global_basis.inverse() * to).x) or not s.rig.has_boom()
			if s.deck_line:
				s.deck_line.clear()
				s.deck_line = null
		bow = t.bow
	var l := DeckLine.hold(s, "line" if deep else how, s.global_position + s.global_basis.z * s._len * (-1.0 if bow else 1.0) if deep else to)
	if deep and not bow:
		l.lean = -signf((s.global_basis.inverse() * Vehicle.wind_dir()).x)  # гик под ветром, люди на ветру
	var n := l.count()
	if deep:
		l.rope = s.rig.back(bow, clampf(float(n) / l.most(), 0.3, 1.0) if n > 0 else 0.0)
	else:
		s.rig.slack()  # работают шестами - шкоты растравлены: под полными парусами судно само тащило бы на откос
	l.draw()
	if n == 0:
		# Без рук судно не повернёт и не пойдёт. Долго никого нет - места заняты теми, кто ушёл по другому делу: зовут заново.
		if Time.get_ticks_msec() - l.since > TARRY:
			l.clear()
			s.deck_line = null
		return 0.0
	l.since = Time.get_ticks_msec()
	return clampf(float(n) / l.most(), 0.3, 1.0) * (0.6 if deep else 0.4 if far else 1.0)  # без парусов на глубине гребут теми же шестами


## Сколько на борту свободных рук, не считая рулевого.
static func free_hands(t: Dictionary) -> int:
	return (G.folk.harbor._men.get(t.get("id", -1), []) as Array).filter(func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Person).dead and (q as Person).brain is Hand and not ((q as Person).brain as Hand).helm).size()


## Стоят на месте: гасят ход, а качает и держит судно вода.
static func _rest(s: Vehicle) -> void:
	s.lead(Vector3.ZERO, 3.0, 0.0, 1.0)
	s.rig.slack()


## Каким ходом идти. Нос ещё не на дороге - судно описывает дугу, а промерена только дорога: мелко впереди - разворачиваются на месте,
## см. _shift, а нос уже над мелью - ещё и отходят назад.
func _headway(t: Dictionary, s: Vehicle, fw: Vector3, turn: float, sp: float) -> float:
	var go := sp * (1.0 - 0.6 * absf(turn))
	var p := s.global_position
	var least := float(t.need) + 0.5
	var nose := s._len * 0.5 + 2.0
	if absf(turn) < 0.3:
		# И прямо по курсу в мель не лезут, кроме как у самого причала: там мелко всегда.
		var port: bool = G.flat(G.vec(t.way[-1]) - p).length() < QUAY + s._len * 0.5
		return go if port or Seaway.depth(p + fw * nose) > float(t.need) - 0.15 else 0.0
	if Seaway.depth(p + fw * nose) < least:
		return -0.7 if Seaway.depth(p - fw * (nose + 1.0)) > least else 0.0
	return go if Seaway.depth(p + fw * (nose + 7.0)) > least else 0.0


## Где на судне стоит человек номер i: рулевой у руля, прочие по палубе, но не внутри мачты и бочки с водой.
static func _station(s: Vehicle, i: int) -> Vector3:
	if s._len <= 6.5:
		return Dinghy.post(s, i)[0]
	var at := Mate.on_deck(s, Vector3([0.0, 0.5, -0.5, 0.3][i] * s._wide * 0.4, 0, [0.34, -0.12, 0.08, -0.28][i] * s._len))
	return at if i == 0 else Mate.beside(s, at)


## Какая по счёту команда этой деревни сейчас в море: у двух рейсов сразу и люди разные, а не один и тот же человек в двух лодках.
func _gang(v: Dictionary) -> int:
	var used := trips.filter(func(o: Dictionary) -> bool: return o.from == v.id and o.has("gang")).map(func(o: Dictionary) -> int: return int(o.gang))
	for i in 5:  # с 430-го номера - команды бродячих судов
		if not i in used:
			return i
	return 0


func _crew_on(t: Dictionary, s: Vehicle, v: Dictionary) -> void:
	if t.get("tramp", false):
		_men[t.id] = G.folk.dockside.crew(t, s, v)
		return
	if not t.has("gang"):
		t.gang = _gang(v)
	var men := []
	for i in 1 if s._len < 5.0 else 2 if s._len < 9.0 else 4:
		var b := Hand.new()
		b.ship = s
		b.helm = i == 0
		b.trip = t
		b.at = _station(s, i)
		var spot := s.global_transform * b.at
		var q := Brain.spawn(v, 410 + int(t.gang) * 4 + i, "fisher" if i else "trader", s.global_position, b)
		if q.inbound != Vector3.INF:
			q.inbound = Vector3.INF
			b.landed = true  # он ещё в деревне: на судно придёт сам
		else:
			q.hover = 0.0
			q.global_position = spot  # сразу на своём месте, а не на дне под судном
			q.reset_physics_interpolation()
		men.append(q)
	_men[t.id] = men


## Судно уходит с той же командой, что на нём и была: люди те же, только служат теперь деревне. Кому не хватило поста, тот спускается вниз.
func take_on(t: Dictionary, s: Vehicle, who: Array) -> void:
	who = who.filter(func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Person).dead)
	if t.get("tramp", false) or who.is_empty():
		for q: Person in who:
			Boarding.retire(q, s)
		return
	var men := []
	var n := 1 if s._len < 5.0 else 2 if s._len < 9.0 else 4
	for q: Person in who:
		q._drop_steps()
		q._carry("")
		q._get_up()
		if men.size() >= n:
			Boarding.retire(q, s)
			continue
		var i := men.size()
		var b := Hand.new()
		b.ghost = true
		b.ship = s
		b.trip = t
		b.helm = i == 0
		b.at = _station(s, i)
		q.brain = b
		var from := s.global_transform.affine_inverse() * q.global_position
		if absf(from.x) < s._wide * 0.5 and absf(from.z) < s._len * 0.5:
			var way := Berth.way(s, from, b.at)
			if not way.is_empty():
				Boarding.walk(q, way.map(func(p: Vector3) -> Vector3: return s.global_transform * p), s)
		else:
			b.landed = true  # на берегу: дойдёт и поднимется сам
		men.append(q)
	_men[t.id] = men


## Команда больше не нужна. dolls - судно ушло вдаль, и людей на палубе заменяют фигурки; иначе они сходят на берег или в трюм.
func _crew_off(t: Dictionary, dolls := false) -> void:
	for q: Variant in _men.get(t.id, []):
		if is_instance_valid(q) and (q as Person).brain:
			if dolls:
				(q as Person).brain.done = true
			else:
				Boarding.retire(q, t.ship)
	_men.erase(t.id)


# --- стапель, починка и достройка


func _plan_job() -> void:
	if jobs.size() > 1 or G.sky.hour() < 6.5 or G.sky.hour() > 15.0:
		return
	for v in G.folk.around(G.player.global_position, 1, true):
		if not v.born or v.get("shore") == null:
			continue
		for s: Vehicle in ships_of(v):
			if s.bilge.keel_piece == null or not _idle(s):
				continue
			var name := str(v.get("plans", {}).get(_key(s), ""))
			if name != "" and Ages.heard(v, "sail", 0.3) and s.rig.spars.is_empty() and not (_draft(name).masts as Array).is_empty():
				jobs.append({"v": v.id, "ship": s, "why": "rig", "stage": "work", "t": 0.05, "last": G.sky.time, "name": name, "home": G.arr(s.global_position), "yaw": s.global_rotation.y})
				return
			if s.foul > FOUL and s._len < 14.0 and not G.folk._yard(v).is_empty() and (v.queue as Array).is_empty():
				haul(v, s, "scrape", name)
				return


static func _near(s: Vehicle) -> bool:
	return s.global_position.distance_to(G.player.global_position) < SHOW


static func _draft(name: String) -> Dictionary:
	return Traders.of(name) if Traders.has(name) else Shipwright.drafts.get(name, {"masts": []})


## По какому чертежу построено судно, помним по длине.
static func _key(s: Vehicle) -> String:
	return "%.0f" % (s._len * 2.0)


## Вытянуть на берег: по тем же полозьям, по которым спускали.
func haul(v: Dictionary, s: Vehicle, why: String, name: String) -> void:
	var y: Array = G.folk._yard(v)
	var d := Vector3(y[2], 0, y[3])
	var o := Vector3(y[0], 0, y[1])
	if s._len > 8.0:
		o -= d * (s._len * 0.5 - 4.0)
	var top := -100.0
	for i in range(-7, 8):
		var p := o + d * i * s._len / 15.0
		top = maxf(top, G.world.height(p.x, p.z))
	var k: Build.Piece = s.bilge.keel_piece
	var low := k.xf.origin.y - Shaped.KEEL.x * 0.5
	var to := Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.z)), Vector3(o.x, top + 0.42 - low, o.z))
	s.moored = true
	jobs.append({"v": v.id, "ship": s, "why": why, "stage": "wait" if why == "fix" else "up", "t": 0.02, "k": 0.0, "last": G.sky.time, "name": name, "home": G.arr(s.global_position), "yaw": s.global_rotation.y, "to": G.xf_arr(to), "props": []})
	if why == "scrape" and G.folk._live.has(v.id):
		G.say(Lang.t("%s: днище обросло, судно тянут на стапель") % v.name)


## Судно село и дальше не годится: по пояс в воде разбирают на месте, на глубине - тянут на стапель и разбирают там.
func strand(v: Dictionary, s: Vehicle) -> void:
	if jobs.any(func(j: Dictionary) -> bool: return is_same(j.ship, s)):
		return
	var here := Seaway.depth(s.global_position)
	var y: Array = G.folk._yard(v) if v.get("shore") != null else []
	if not s.has_meta("dug"):
		# Сперва пробуют откопать: вдруг это просто бугор, а кругом глубоко.
		s.set_meta("dug", true)
		jobs.append({"v": v.id, "ship": s, "why": "dig", "stage": "dig", "t": 0.09, "last": G.sky.time, "camp": _camp(s)})
		if G.folk._live.has(v.id) or s.global_position.distance_to(G.player.global_position) < SHOW:
			G.say(Lang.t("%s: судно на мели, пробуют откопать") % v.name, "bad")
		return
	if here < 1.5 or y.is_empty() or s.bilge.keel_piece == null:
		jobs.append({"v": v.id, "ship": s, "why": "strip", "stage": "strip", "t": 0.02, "last": G.sky.time, "wet": true, "all": s.parts.size(), "got": 0.0, "camp": _camp(s)})
		if G.folk._live.has(v.id) or s.global_position.distance_to(G.player.global_position) < SHOW:
			G.say(Lang.t("%s: судно село намертво, разбирают прямо в воде") % v.name, "bad")
	else:
		haul(v, s, "strip", "")
		if G.folk._live.has(v.id):
			G.say(Lang.t("%s: судно не проходит, вытащат на берег и разберут") % v.name, "bad")


## Лагерь на берегу рядом с судном: пока его спасают или разбирают, люди живут здесь.
func _camp(s: Vehicle) -> String:
	var p := Exodus.shore_near(s.global_position, 70.0)
	return G.folk.exodus._pitch(p, 1) if p != Vector3.INF else ""


func _strike(id: Variant) -> void:
	for q: Dictionary in G.folk.exodus.stops:
		if q.id == str(id):
			q.live = false
			q.t = G.sky.time


## Есть ли вокруг глубина под это судно: тогда мель - только бугор, и её можно прокопать.
static func _deep_near(s: Vehicle) -> Vector3:
	var need := s.draft() + 0.1
	for r: float in [8.0, 14.0, 20.0]:
		for i in 12:
			var p := s.global_position + Vector3(cos(i * TAU / 12.0), 0, sin(i * TAU / 12.0)) * r
			if Seaway.depth(p) > need:
				return Vector3(p.x, G.world.water_level(p.x, p.z) + 0.1, p.z)
	return Vector3.INF


## Снять очередные доски. В воде часть уплывает: что-то прибьёт к берегу, что-то подберут, остальное так и останется.
func _strip(j: Dictionary, v: Dictionary, s: Vehicle) -> bool:
	var wet: bool = j.get("wet", false)
	var n := maxi(4, int(j.all) / 14)
	var seen := s.global_position.distance_to(G.player.global_position) < SHOW
	for i in n:
		if s.parts.is_empty():
			break
		var p: Build.Piece = s.parts[-1]
		var at := s.global_transform * p.xf
		var vol := p.size.x * p.size.y * p.size.z
		if wet and p.stuff == "wood" and G.rng.randf() < 0.34:
			if seen and p.item in ["plank", "plank_dark", "log", "beam", "stick", "log_clean"] and G.loose.get_child_count() < 28:
				var bit := G.loose.drop({"id": "plank" if p.item != "log" else "log", "n": 1}, at.origin + Vector3(0, 0.3, 0), Vector3(G.rng.randf_range(-1.5, 1.5), 1.0, G.rng.randf_range(-1.5, 1.5)))
				if bit and G.rng.randf() < 0.5:
					bit.set_meta("mine", true)  # эту доску никто не хватится
		else:
			j.got = float(j.got) + clampf(vol * 2.6, 0.02, 1.2) * (0.6 if wet else 0.9)
		s._free_part(p)  # у обшивки своей формы нет, detach её не находит
	if seen:
		G.snd.any("chop", 3, s.global_position, -4.0)
		Fx.burst(s.global_position + Vector3(0, 0.8, 0), Color("e3b878"), 8, 2.0)
	if s.parts.size() > 6:
		return false
	# Остов унесли целиком: лом ложится в кучу стройки.
	var got := minf(float(j.got), Crew.ROOM)
	if is_instance_valid(v.get("crew")):
		(v.crew as Crew).pile = minf(Crew.ROOM, (v.crew as Crew).pile + got)
	else:
		v.pile = minf(Crew.ROOM, float(v.get("pile", 0.0)) + got)
	if G.folk._live.has(v.id):
		G.say(Lang.t("%s: судно разобрали, доски и брёвна пойдут в дело") % v.name, "ok")
	s.lost = true
	s.queue_free()
	return true


## Пожалели шпангоутов: на воде борт не выдержал. Судно вытащат и соберут как надо.
func leak(v: Dictionary, s: Vehicle, name: String) -> void:
	jobs.append({"v": v.id, "ship": s, "why": "leak", "stage": "leak", "t": 0.012, "last": G.sky.time, "name": name})


func _work(j: Dictionary, dt: float) -> void:
	var s: Vehicle = j.ship if is_instance_valid(j.ship) else null
	var v: Dictionary = G.folk.villages.get(j.v, {})
	if s == null or s.lost or v.is_empty():
		jobs.erase(j)
		return
	var gone := maxf(0.0, G.sky.time - float(j.last))
	j.last = G.sky.time
	j.t = float(j.t) - gone
	var live: bool = G.folk._live.has(v.id)
	match j.stage:
		"leak":
			if float(j.t) > 0.0 or s.hauling:
				return
			jobs.erase(j)
			if s._afloat:
				for z: float in [0.12, -0.2]:
					s.breach(s.global_transform * Vector3(s._wide * 0.42, 0.25, z * s._len), 0.45)
				if live:
					G.say(Lang.t("%s: пожалели шпангоутов, и борт проломило. Вытащат и переделают") % v.name, "bad")
			s.berth = Vector3.INF
			v.skill = int(v.get("skill", 0)) + 1
			v.pile = float(v.get("pile", 0.0)) + 3.0  # ломаные доски - на новые дела
			haul(v, s, "fix", j.name)
		"doom":
			if float(j.t) <= 0.0 and not s.hauling:
				jobs.erase(j)
				s.berth = Vector3.INF
				s.moored = true
				strand(v, s)
		"dig":
			_hands(v, s, j)
			if float(j.t) > 0.0:
				return
			jobs.erase(j)
			_strike(j.camp)
			var out := _deep_near(s)
			if out != Vector3.INF:
				if G.terrain.loaded(s.global_position):
					for i in 3:
						G.terrain.dig(s.global_position.lerp(out, i / 2.0) - Vector3(0, s.draft(), 0), 1.6, 0.8)
				s.moored = false
				s.berth = out
				if live or _near(s):
					G.say(Lang.t("%s: откопали, судно снова на плаву") % v.name, "ok")
			else:
				if live or _near(s):
					G.say(Lang.t("%s: осадка не для этой воды, придётся разбирать") % v.name, "bad")
				strand(v, s)
		"strip":
			if float(j.t) <= 0.0:
				j.t = 0.006
				_hands(v, s, j)
				if live and _near(s) and not _tended(v, s):
					j.t = 0.001  # ждут, пока люди подойдут
					return
				if _strip(j, v, s):
					jobs.erase(j)
					_strike(j.get("camp", ""))
					G.build.lifting = true
					for id: int in j.get("props", []):
						if G.build.parts.has(id):
							G.build.remove(id)
					G.build.lifting = false
		"wait":
			if float(j.t) <= 0.0:
				j.stage = "up"
		"up", "down":
			# Судно ведём сами, по прямой от причала к полозьям и вверх по ним.
			if not j.has("a"):
				j.a = G.xf_arr(Transform3D(Basis(Vector3.UP, float(j.yaw)), s.global_position if j.stage == "up" else G.vec(j.home)))
				s.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
				s.freeze = true
				s.set_physics_process(false)
				s.flood(0.0)
				s.sunk = false
			var a := G.arr_xf(j.a)
			var b := G.arr_xf(j.to)
			var way := maxf(1.0, G.flat(a.origin).distance_to(G.flat(b.origin)))
			var step := maxf(dt, gone * Sky3D.DAY) * 1.1
			if s.global_position.distance_to(G.player.global_position) < Haulers.FAR_OFF:
				# На глазах: вверх тянут канатами люди, вниз судно съезжает само, когда они выбили подпорки и отошли.
				step = dt * 1.1
				if j.stage == "up":
					var rise := ((b.origin - a.origin) * Vector3(1, 0, 1)).normalized()
					step *= Haulers.call_to(s, "warp", b.origin + rise * (s._len * 0.5 + 1.0), rise).pace()
				elif float(j.k) >= 1.0:
					var t := s.hands_on
					if not is_instance_valid(t) or t.gone:
						t = Haulers.call_to(s, "knock", b.origin)
						t.shores = (j.props as Array).filter(func(id: int) -> bool: return G.build.parts.has(id))
						j.props = []
					if not t.cleared(false):
						return
			elif j.stage == "down":
				_unprop(j)
			j.k = clampf(float(j.k) + (1.0 if j.stage == "up" else -1.0) * step / way, 0.0, 1.0)
			var k := float(j.k)
			var o := a.origin.lerp(b.origin, k)
			o.y = lerpf(a.origin.y, b.origin.y, smoothstep(0.45, 1.0, k))
			s.global_transform = Transform3D(a.basis.slerp(b.basis, smoothstep(0.0, 0.5, k)), o)
			if (k >= 1.0 if j.stage == "up" else k <= 0.0) and is_instance_valid(s.hands_on):
				s.hands_on.finish()
			if j.stage == "up" and k >= 1.0:
				j.stage = "work"
				j.t = 0.10
				j.props = _props(b, s)
				if j.why == "fix":
					j.anew = true
				elif j.why == "strip":
					j.stage = "strip"
					j.all = s.parts.size()
					j.got = 0.0
			elif j.stage == "down" and k <= 0.0:
				s.freeze = false
				s.set_physics_process(true)
				s.linear_velocity = Vector3.ZERO
				s.moored = true
				jobs.erase(j)
				if live:
					G.say(Lang.t("%s: судно снова на воде") % v.name, "ok")
		"work":
			_hands(v, s, j)
			if live and j.why != "rig":
				_stack(v, s, j)
			if live and _near(s) and j.why != "rig" and not _tended(v, s):
				j.t = float(j.t) + gone  # никого у борта - дело стоит
				return
			if j.has("anew") and not _watched(s):
				_renew(j, s, 3)
				return
			if (j.has("anew") or j.why == "rig" and float(j.t) <= 0.0) and _watched(s) and (j.why != "rig" or _tended(v, s)):
				# На глазах - деталь за деталью, пока у борта работают.
				j.beat = float(j.get("beat", 0.0)) + gone * Sky3D.DAY
				if float(j.beat) > 2.0 and str(j.name) != "":
					j.beat = 0.0
					if not j.has("fit"):
						j.fit = Fitout.new(s, j.name, j.why == "rig")
					(j.fit as Fitout).step()
					if (j.fit as Fitout).done():
						j.erase("anew")
						if j.why == "rig":
							_rigged(j, v, live)
							return
			if s.bilge.keel_piece and j.why == "scrape":
				var f: Build.Piece = s.bilge.keel_piece
				f.data.foul = maxf(0.0, float(f.data.get("foul", 0.0)) - gone * 9.0)
				s.foul = float(f.data.foul)
			if float(j.t) > 0.0 and (j.why != "scrape" or s.foul > 0.0) or (j.has("anew") or j.why == "rig") and _watched(s):
				return
			if j.why == "rig":
				_renew(j, s, 3, _rigged.bind(j, v, live))
				return
			j.stage = "down"


func _rigged(j: Dictionary, v: Dictionary, live: bool) -> void:
	(j.ship as Vehicle).moored = true
	jobs.erase(j)
	if live:
		G.say(Lang.t("%s: на судно поставили мачты, как у тебя") % v.name, "ok")


## Доски и брусья на починку лежат у борта: столько, сколько ещё встанет на место.
func _stack(v: Dictionary, s: Vehicle, j: Dictionary) -> void:
	if not is_instance_valid(v.get("crew")) or not j.has("anew"):
		return
	var want := {"plank": 16, "beam": 3}
	if j.has("fit"):
		want = {}
		for e: Array in (j.fit as Fitout)._todo:
			var id := str((e[0] as Build.Piece).item)
			if Staples.fits(id):
				want[id] = int(want.get(id, 0)) + 1
	var home := ((v.p as Vector3) - s.global_position) * Vector3(1, 0, 1)
	var x := s.global_basis.x * (1.0 if home.dot(s.global_basis.x) >= 0.0 else -1.0)
	(v.crew as Crew).staples.lay("hull%d" % s.get_instance_id(), s.global_position + x * (s._wide * 0.5 + 3.2), want)


## Есть ли кто у борта с инструментом.
static func _tended(v: Dictionary, s: Vehicle) -> bool:
	for q: Variant in G.folk.people:
		if is_instance_valid(q) and is_same((q as Person).village, v) and (q as Person)._on and (q as Person).global_position.distance_to(s.global_position) < s._len * 0.5 + 4.0:
			return true
	return false


## Смотрит ли игрок на судно: при нём оно разом не меняется.
static func _watched(s: Vehicle) -> bool:
	var cam := G.player.camera.global_transform
	var o := s.global_position + Vector3(0, 1.0, 0) - cam.origin
	return o.length() < s._len * 0.5 + 4.0 or o.length() < 150.0 and o.normalized().dot(-cam.basis.z) > 0.15


func _unprop(j: Dictionary) -> void:
	G.build.lifting = true
	for id: int in j.props:
		if G.build.parts.has(id):
			G.build.remove(id)
	G.build.lifting = false
	j.props = []


## Подпорки под корпусом на берегу.
static func _props(at: Transform3D, s: Vehicle) -> Array:
	var out := []
	for x: float in [-0.30, 0.30]:
		for z: float in [-0.28, 0.28]:
			var p := at * Vector3(x * s._wide, 0, z * s._len)
			var y := G.world.top(p.x, p.z)
			var h := maxf(0.5, p.y + s._wide * 0.10 - y)
			out.append(G.build.add("log", Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(p.x, y + h * 0.5, p.z)), Vector3(h, 0.22, 0.22), {"folk": 1, "nail": true, "trek": 1}, true))
	return out


## Собрать судно заново по полному чертежу на том же месте: недостающие шпангоуты, целые борта, мачты.
## Новое строит рабочий поток, прежнее стоит, пока оно не готово. then - что сделать после подмены.
func _renew(j: Dictionary, s: Vehicle, stage: int, then := Callable()) -> void:
	if j.has("raising"):
		return
	if s.bilge.keel_piece == null or str(j.name) == "":
		j.erase("anew")
		if then.is_valid():
			then.call()
		return
	j.raising = true
	Traders.raise(j.name, stage, func(n: Vehicle) -> void:
		j.erase("raising")
		# Пока строили, дело могли закончить на глазах у игрока или бросить. А смотрит он сюда - подменим в другой раз.
		if not jobs.any(func(q: Dictionary) -> bool: return is_same(q, j)) or not is_instance_valid(s) or s.lost or s.bilge.keel_piece == null or not j.has("anew") and j.why != "rig" or _watched(s):
			n.free()
			return
		j.erase("anew")
		_swap(j, s, n, stage)
		if then.is_valid():
			then.call())


func _swap(j: Dictionary, s: Vehicle, n: Vehicle, stage: int) -> void:
	var k: Build.Piece = s.bilge.keel_piece
	var turn := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)
	Traders.stand(n, s.global_transform * k.xf * turn.affine_inverse())
	n.folk = s.folk
	if stage >= 3 and n.folk != "":
		Magazine.dress(n)
	n.moored = true
	if j.has("to"):
		n.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		n.freeze = true
		n.set_physics_process(false)
	s.lost = true
	s.queue_free()
	j.ship = n
	if j.has("to"):
		j.to = G.xf_arr(n.global_transform)


## Кто свободен, тот скоблит и стучит у борта - подолгу: дело стоит, пока у судна никого.
func _hands(v: Dictionary, s: Vehicle, j: Dictionary) -> void:
	if not G.folk._live.has(v.id) or j.stage != "strip" and G.rng.randf() > 0.02:
		return
	var pier := {}
	if j.why == "rig":
		pier = Boarding.gate(v, s)  # судно на плаву: работают с причала
		if pier.is_empty():
			return
	var foot := Vector3.INF if pier.is_empty() else pier.foot as Vector3
	var gang := 0
	var free: Person = null
	var spare: Person = null  # занят другим, но рук у него не полно: его зовут, когда у судна нет никого
	for q in G.folk.people:
		if not is_instance_valid(q) or not is_same(q.village, v) or q.brain != null or q.kid or q.dead or q.guest:
			continue
		if not q._steps.is_empty():
			if is_same(q._steps[0].get("hull"), j):
				gang += 1
			elif not q._on and str(q._steps[0].get("carry", "")) == "" and not q._steps[0].has("ride") and not q._steps[0].has("due") and q.role != "hunter" and q.alarm.is_empty() and (spare == null or q.global_position.distance_squared_to(s.global_position) < spare.global_position.distance_squared_to(s.global_position)):
				spare = q
		elif free == null and q.state in ["idle", "work", "walk"]:
			free = q
	if free != null:
		if j.stage != "strip" or gang < GANG:
			_put_to(free, s, j, foot)
		return
	if j.stage == "strip" and gang < 1 and spare != null and _by_day():
		spare._drop_steps()  # начатое доводят: разобранное наполовину судно важнее новой ходки за бревном
		_put_to(spare, s, j, foot)


const GANG := 4  # столько рук разбирают одно судно


static func _by_day() -> bool:
	var h := G.sky.hour()
	return (h > 6.0 and h < 12.0 or h > 13.0 and h < 18.4) and not Folk.storm()


## Поставить человека к борту. Отработал своё, а судно ещё не разобрали - остаётся при нём до обеда или до вечера, а не уходит строить.
func _put_to(q: Person, s: Vehicle, j: Dictionary, foot: Vector3) -> void:
	q._steps = [_task(q, s, j, foot)]
	q._on = false
	q._left = 0.0


func _task(q: Person, s: Vehicle, j: Dictionary, foot: Vector3) -> Dictionary:
	var side := s.global_basis.x * (1.0 if G.rng.randf() < 0.5 else -1.0) * (s._wide * 0.5 + 0.7)
	var p := s.global_position + side - s.global_basis.z * G.rng.randf_range(-0.3, 0.3) * s._len if foot == Vector3.INF else foot
	return {"hull": j, "go": p, "r": 1.3, "do": "cut" if j.why in ["scrape", "strip"] else "dig" if j.why == "dig" else "build", "t": 40.0 if j.why != "dig" else 9.0, "face": s.global_position, "carry": "", "fn": func() -> void:
		if j.stage == "strip" and _by_day() and is_instance_valid(j.ship) and not (j.ship as Vehicle).lost and jobs.any(func(o: Dictionary) -> bool: return is_same(o, j)):
			q._steps.append(_task(q, j.ship, j, foot))}


# --- запись


func save() -> Dictionary:
	# Судно узнаём после загрузки по месту. Кого застали на стапеле, тот снова стоит у причала.
	var a := trips.filter(func(t: Dictionary) -> bool: return is_instance_valid(t.ship) and str(t.get("plan", "")) == "").map(func(t: Dictionary) -> Dictionary:
		var q := t.duplicate(true)
		q.erase("ship")
		q.erase("dolls")
		q.at = G.arr((t.ship as Vehicle).global_position)
		return q)
	return {"hulls": hulls, "trips": a}


func restore(d: Dictionary) -> void:
	hulls = d.get("hulls", [])
	_lost = d.get("trips", [])


var _lost: Array = []


## Суда загружены: рейсы находят свои.
func reunite() -> void:
	for t: Dictionary in _lost:
		for n: Node in G.game.vehicles.get_children():
			if n is Vehicle and (n as Vehicle).folk == str(t.from) and (n as Vehicle).global_position.distance_to(G.vec(t.at)) < 6.0:
				t.ship = n
				trips.append(t)
				break
	_lost = []
	G.folk.dockside.reunite()
	G.folk.freight.reunite()


## Совсем пропащая слава: такого не подберут даже из воды.
const DREGS := -60


## Игрок в море вплавь, на плоту или в лодке.
func _adrift() -> bool:
	var p := G.player
	if p.dead or p.mount:
		return false
	var on := p.vehicle if p.vehicle else p.deck
	if on != null and is_instance_valid(on):
		return on.folk == "" and on._len < 7.0 and Seaway.depth(on.global_position) > 0.8
	return p.in_water


## Заметили человека в море: подходят, ложатся в дрейф и ждут ответа. true - рейс пока стоит.
func _meet(t: Dictionary, s: Vehicle, v: Dictionary, dt: float) -> bool:
	if t.get("foe", false) or t.get("hired", false) or t.get("lift", false):
		t.hail = 0.0
		return false
	var p := G.player.global_position
	var d := G.flat(s.global_position).distance_to(G.flat(p))
	var wait := float(t.get("hail", 0.0))
	if wait <= 0.0:
		t.look = float(t.get("look", 0.0)) - dt
		if float(t.look) > 0.0:
			return false
		t.look = 2.0
		if d > 70.0 or not _adrift() or Exodus.shore_near(p, 40.0) != Vector3.INF or Enlist.own_near():
			return false  # свои рядом: сами и поднимут
		if int(v.rep) < DREGS:
			t.look = 400.0
			G.say(Lang.t("С судна тебя узнали и прошли мимо: слава о тебе хуже некуда"), "bad")
			return false
		t.hail = 90.0
		t.told = false
		G.say(Lang.t("Судно из деревни %s заметило тебя и подходит") % v.name, "ok")
		return true
	t.hail = wait - dt
	if t.told and d < s._len * 0.5 + 6.0 and (G.player.climbing or G.player.in_water):
		t.hail = maxf(float(t.hail), 8.0)  # уже у борта и лезет по трапу: без него не уходят
	if t.told and G.player.deck == s:
		# Влез сам по трапу: ждут, что скажет, а промолчит - везут попутчиком.
		t.board = float(t.get("board", 0.0)) + dt
		t.hail = maxf(float(t.hail), 12.5 - float(t.board))  # сколько ни лез, а отдышаться и ответить дадут
		_rest(s)
		if float(t.board) > 12.0 or float(t.hail) <= 0.0:
			_aboard(t, false)
		return true
	# Волна или бортик плота на миг прячут воду: уходят, только если человек и правда выбрался.
	# Лезет по трапу - уже не в воде, но и не на суше: его ждут.
	t.dry = 0.0 if _adrift() or G.player.climbing and d < s._len * 0.5 + 6.0 else float(t.get("dry", 0.0)) + dt
	if float(t.hail) <= 0.0 or d > 110.0 or float(t.dry) > 4.0:
		t.hail = 0.0
		t.look = 400.0
		_afresh(t, s)
		return false
	var to := (p - s.global_position) * Vector3(1, 0, 1)
	var gap := s._len * 0.5 + 4.0
	# Мешает мель или соседнее судно - окликнут и с того места, куда дошли.
	# Сидит на мели - зовёт прямо с неё: подойти не может, но и мимо человека не молчит.
	if d > gap and not t.told and float(t.stuck) <= 0.0 and (float(t.hail) > 60.0 or d > 32.0) and Seaway.depth(s.global_position + to.normalized() * (s._len * 0.5 + 2.0)) > float(t.need) * 0.8:
		var way: Array = t.way
		t.way = [G.arr(p)]
		t.visit = true
		_go(t, s, dt)
		t.erase("visit")
		t.way = way
	else:
		_rest(s)
		if not t.told:
			t.told = true
			t.off = G.arr(s.global_position)  # свернули с фарватера за человеком и промерили: отходя отсюда, на мель не садятся
			t.hail = maxf(float(t.hail), 60.0)  # до трапа ещё надо доплыть
			G.say(Lang.t("Эй, на воде! Поднимайся, довезём до берега"))
	return true


## Кнопки, пока судно ждёт ответа. Из воды берут только пассажиром, а в команду просятся уже на борту: см. Enlist.
func hail(a: Acts) -> void:
	G.folk.report.hail(a)
	G.folk.elder.voyage.hail(a)
	G.folk.dockside.hail(a)
	Prize.hail(a)
	for t: Dictionary in trips:
		if not t.get("told", false) or float(t.get("hail", 0.0)) <= 0.0 or not is_instance_valid(t.ship):
			continue
		a.list.append(Acts.act(Lang.t("На борт, пассажиром до берега"), "@up", "", 0.0, func() -> void: _aboard(t, false)))
		a.list.append(Acts.act(Lang.t("Не надо, плывите"), "@down", "", 0.0, func() -> void:
			t.hail = 0.0
			t.told = false
			t.look = 400.0))
		return


func _aboard(t: Dictionary, work: bool) -> void:
	var s: Vehicle = t.ship if is_instance_valid(t.ship) else null
	if s == null or s.lost:
		return
	var v: Dictionary = G.folk.villages[t.from]
	t.hail = 0.0
	t.board = 0.0
	t.told = false
	t.look = 400.0
	t["hired" if work else "lift"] = true
	_afresh(t, s)
	Enlist.part()
	Enlist.hoist(s)
	# Кормят всех, но того, о ком говорят дурное, - по остаточному.
	var n := (3 if work else 2) if int(v.rep) >= -5 else 1
	var to: Dictionary = G.folk.villages.get(t.to if t.leg != "home" else t.from, {})
	if int(v.rep) < -5:
		G.say(Lang.t("Про тебя нехорошее говорят, но в море не бросим. Идём в деревню %s") % to.get("name", ""))
		_feed_me(t, s, n, "")
	else:
		_feed_me(t, s, n, Lang.t("Держи хлеб и грейся. Ты у нас пассажир до деревни %s, сойти можешь когда угодно") % to.get("name", ""))
	var own := Enlist.fate()
	if own != "":
		G.say(own)


## Хлеб подаёт ближний матрос: подходит по палубе и даёт в руки. В малой лодке до всех и так рукой подать.
func _feed_me(t: Dictionary, s: Vehicle, n: int, words: String) -> void:
	var by: Hand = null
	var bd := 1e9
	for q: Variant in _men.get(t.id, []) if s._len >= 6.5 else []:
		if is_instance_valid(q) and not (q as Person).dead and (q as Person).brain is Hand and not ((q as Person).brain as Hand).helm:
			var d := (q as Person).global_position.distance_to(G.player.global_position)
			if d < bd:
				bd = d
				by = (q as Person).brain as Hand
	if by:
		by.gift = {"n": n, "say": words, "t": 0.0}
		return
	G.player.bag.gain({"id": "bread", "n": n})
	if words != "":
		G.say(words, "ok")


## Везём попутчика: проходя мимо чужой деревни, скажут, что здесь можно сойти.
func _pass_by(t: Dictionary, s: Vehicle) -> void:
	if not t.get("lift", false) or G.sky.time < float(t.get("call", 0.0)):
		return
	t.call = G.sky.time + 0.008
	for q in G.folk.around(s.global_position, 1, true):
		if q.id != t.get("called", t.from) and G.flat(q.p).distance_to(G.flat(s.global_position)) < 130.0:
			t.called = q.id
			G.say(Lang.t("Проходим деревню %s: если тебе сюда, сходи здесь") % q.name)
			return


## Игрок нанялся: доплыл со всеми до места - получил плату.
func _wage(t: Dictionary, s: Vehicle, v: Dictionary) -> void:
	if t.get("lift", false):
		t.lift = false
		if G.player.global_position.distance_to(s.global_position) < s._len * 0.5 + 9.0:
			var b: Dictionary = G.folk.villages.get(t.to if t.leg != "home" else t.from, {})
			if not (G.player.deck == s and off_shore(b, s) and _adrift_off(s, b, Lang.t("Пришли, стоим на рейде: у берега нам мелко. Вот тебе шлюпка, весло и хлеб, греби к деревне"))):
				G.say(Lang.t("Пришли. Дальше сам, удачи"), "ok")
	if not t.get("hired", false):
		return
	var pay := maxi(1, 14 if int(v.rep) >= -5 else 6)
	if G.player.global_position.distance_to(s.global_position) < s._len * 0.5 + 9.0:
		pay += int(t.get("share", 0))
		G.player.bag.gain({"id": "coin", "n": Debt.earn(Culprit.debtor(Culprit.key(t)), pay)})
		G.folk.thanks(v, 4.0, "work")
		G.say(Lang.t("Дошли! Капитан платит тебе: %d монет") % pay, "ok")
	else:
		G.say(Lang.t("Судно пришло без тебя, платы не будет"), "bad")
	t.hired = false


const TRUST := 2.0  # столько раз надо поделиться едой, прежде чем звать к себе


## Чем угостить команду: простая еда из рюкзака, по куску на человека.
static func treat(men: int) -> Array:
	for id in Squad.EAT:
		if G.player.bag.count(id) >= maxi(1, men):
			return [id, maxi(1, men)]
	return []


## Позвал людей, которые тебе ещё не доверяют: сдали капитану.
func rat(t: Dictionary, s: Vehicle, q: Person) -> void:
	var v: Dictionary = G.folk.villages[t.from]
	v.rep = int(v.rep) - 4
	if G.player.deck != s:
		t.hail = 0.0
		t.look = 400.0
		G.say(Lang.t("%s: капитан, он людей сманивает! С тобой больше не говорят") % q.pname, "bad")
		return
	t.hired = false
	t.lift = false
	G.say(Lang.t("%s: капитан, он людей сманивает!") % q.pname, "bad")
	# Чем больше судно, тем строже: на малом высадят, на большом запрут.
	if G.rng.randf() < clampf(1.15 - s._len * 0.06, 0.1, 0.8) and _adrift_off(s, v):
		return
	_hold(t, s)


## Высадить в шлюпку посреди воды.
func _adrift_off(s: Vehicle, v: Dictionary, bye := "") -> bool:
	for k: float in [1.0, -1.0]:
		var p := s.global_position + s.global_basis.x * k * (s._wide * 0.5 + 2.0)
		if Seaway.depth(p) < 0.8:
			continue
		p.y = G.world.water_level(p.x, p.z) + 0.15
		var xf := Transform3D(Basis(Vector3.UP, s.global_rotation.y), p)
		if not _open_water(xf):
			continue  # с этого борта причал или другое судно: шлюпка встала бы прямо в него
		Enlist.unhoist()  # не то подъём по трапу утянет обратно на палубу
		G.player.velocity = Vector3.ZERO
		Castoff.start(s, xf, func() -> void:
			# Весло и хлеб лежат в шлюпке.
			if G.player.bag.count("paddle") == 0:
				G.player.bag.gain({"id": "paddle", "n": 1})
			G.player.bag.gain({"id": "bread", "n": 1})
			G.say(bye if bye != "" else Lang.t("Капитан высадил тебя в шлюпку: весло, хлеб и плыви куда хочешь"), "ok" if bye != "" else "bad"))
		var men := Jail.near_mates()
		if not men.is_empty() and bye == "":
			var o := Exodus.shore_near(p, 900.0)
			Jail.grudge(men, v, o if o != Vector3.INF else p)
		return true
	return false


## Есть ли на воде место шлюпке: ни причала, ни чужого борта.
static func _open_water(xf: Transform3D) -> bool:
	var sh := BoxShape3D.new()
	sh.size = Vector3(2.4, 2.2, 5.8)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.collision_mask = G.LAYER_BUILD | G.LAYER_VEHICLE
	q.transform = xf.translated(Vector3(0, 0.8, 0))
	return G.game.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## Запереть в трюме до порта. Там либо выгонят, либо посадят.
func _hold(t: Dictionary, s: Vehicle) -> void:
	var v: Dictionary = G.folk.villages.get(t.to if t.leg != "home" else t.from, {})
	G.hud.fade(Lang.t("Заперт в трюме"), func() -> void:
		var p := G.player
		p.deck = null  # иначе прыжок судна в порт унёс бы игрока ещё раз
		var far := G.flat(s.global_position).distance_to(G.flat(v.p))
		var hours := clampf(far / 2.2 / Sky3D.DAY * 24.0, 1.0, 30.0)
		G.sky.skip(hours)
		p.bag.age(hours / 24.0 * Sky3D.DAY, p.global_position)
		p.food = maxf(p.food - hours, 35.0)
		p.thirst = maxf(p.thirst - hours, 35.0)
		if not (t.way as Array).is_empty():
			var to := G.vec(t.way[-1])
			s.global_position = Vector3(to.x, G.world.water_level(to.x, to.z) + 0.1, to.z)
			s.reset_physics_interpolation()
			t.way = []
		t.last = G.sky.time
		var o: Vector3 = v.p.lerp(Vector3(v.shore[0], v.p.y, v.shore[1]), 0.6) if v.get("shore") != null else v.p
		o.y = G.world.top(o.x, o.z) + 0.4
		p.velocity = Vector3.ZERO
		p.global_position = o
		p.reset_physics_interpolation()
		if G.rng.randf() < 0.5 and G.folk.jail.lock(v):
			return  # сдали страже на берегу, до острога он идёт сам
		Jail.grudge(Jail.near_mates(), v, o)
		G.say(Lang.t("Всю дорогу тебя держали в трюме и кормили раз в день. В деревне %s вытолкали на берег") % v.name, "bad"), 1.6)


## Напали на команду. Живых не осталось и берег далеко - никто ничего не узнает, судно и груз достаются игроку.
func slain(t: Dictionary, s: Vehicle) -> void:
	t.blood = int(t.get("blood", 0)) + 1
	var left := (_men.get(t.id, []) as Array).filter(func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Person).dead)
	if not left.is_empty() or G.folk.deckhands.left(s) > 0:
		return
	var v: Dictionary = G.folk.villages[t.from]
	Kin.lose(v, int(t.blood), 1, "player")
	t.prize = true
	s.remove_meta("load")
	s.folk = ""
	Breaker.mark(s, "prize")
	s.moored = false
	var c := s.get_node_or_null("cargo")
	if c:
		c.queue_free()
	var items := []
	for id: String in t.load:
		var n := Hold.stow(s, id, int(t.load[id]))
		if n > 0:
			items.append({"id": id, "n": n})
	if not items.is_empty():
		G.game.drop_sack(s.global_transform * Mate.on_deck(s, Vector3(0, 0, 1.0)) + Vector3(0, 0.3, 0), items)
	G.say(Lang.t("Судно и груз теперь твои"), "ok")
	if Exodus.shore_near(s.global_position, 150.0) != Vector3.INF or Gossip.seen_by(v, s.global_position):
		G.folk.gossip.bad(v, "kill", 40)
		G.say(Lang.t("С берега всё видели"), "bad")
	elif G.folk.gossip._mates(v, "kill"):
		G.folk.gossip._note(v, "kill", 40, false)
		G.folk.gossip._send(v, G.folk.gossip.acts[-1])
	else:
		G.say(Lang.t("Берега не видно, свидетелей нет"))


## Кто-то уцелел: дойдут и расскажут.
func _tell(t: Dictionary) -> void:
	if int(t.get("blood", 0)) > 0 or t.get("foe", false):
		var v: Dictionary = G.folk.villages[t.from]
		Kin.lose(v, int(t.get("blood", 0)), 1, "player")
		G.folk.gossip.bad(v, "kill" if int(t.get("blood", 0)) > 0 else "hit", 40 if int(t.get("blood", 0)) > 0 else 15)
		t.foe = false
		t.blood = 0


## Моряк на деревенском судне: кто у руля, кто сидит на вёслах или стоит на палубе. На стоянке сходит к костру.
class Hand extends Brain:
	var ship: Vehicle
	var at := Vector3.ZERO
	var helm := false
	var trip: Dictionary
	var turn := 0.0  # куда повёрнут на палубе
	var doing := ""  # каким движением занят
	var rest := ""  # сидит или спит
	var post := Vector3.INF  # откуда ушёл к шестам: туда и вернётся
	var _beat := 0.0

	func label(q: Person) -> String:
		var v: Dictionary = G.folk.villages.get(trip.to if trip.leg != "home" else trip.from, {})
		return "%s, %s" % [q.pname, Lang.t("защищается") if trip.get("foe", false) else Lang.t("сидит на мели, ждёт воды") if float(trip.stuck) > 0.0 else Lang.t("торгует") if trip.leg == "stay" else Lang.t("на стоянке") if trip.leg == "ashore" else Lang.t("везёт товар в деревню %s") % v.get("name", "")]

	func options(a: Acts, q: Person) -> bool:
		if trip.get("foe", false):
			return true
		if G.folk.elder.heads(q.village):
			a.list.append(Acts.act(Lang.t("Иду с вами, командую я"), "helm", "", 0.0, func() -> void:
				var no := G.folk.elder.voyage.take(q.village, ship)
				if no != "":
					G.say(no, "bad")))
			return true
		if not trip.get("hired", false):
			a.list.append(Acts.act(Lang.t("Наняться в команду..."), "@talk", "", 0.0, func() -> void:
				if int(q.village.rep) < Harbor.DREGS:
					G.say(Lang.t("%s: про тебя нехорошее говорят, не возьмём") % q.pname, "bad")
					return
				Enlist.ask_ship(trip, q.pname, _hire.bind(q), func() -> void:
					if is_instance_valid(q) and G.folk.culprit.low.confess(Culprit.key(trip), q):
						_hire(q))))
		else:
			Ration.offer(a, G.folk.culprit.crew(), q.pname)
		if trip.get("hired", false) or trip.get("lift", false):
			Debt.options(a, Culprit.debtor(Culprit.key(trip)))
		G.folk.culprit.low.options(a, trip, q)
		if trip.get("hired", false):
			G.folk.culprit.plot.options(a, G.folk.culprit.crew(), q, helm)
		var meal := Harbor.treat(int((G.folk.harbor._men.get(trip.id, []) as Array).size()))
		if not meal.is_empty():
			a.list.append(Acts.act(Lang.t("Угостить команду: %s %d") % [Lang.low(Items.title(meal[0])), meal[1]], meal[0], "put", 0.6, func() -> void:
				if G.sky.time < float(trip.get("sated", 0.0)):
					G.say(Lang.t("%s: спасибо, мы пока сыты") % q.pname)
				elif G.player.bag.take(meal[0], meal[1]):
					trip.sated = G.sky.time + 0.06
					q.village.bond = minf(4.0, float(q.village.get("bond", 0.0)) + 1.0)
					trip.faith = float(trip.get("faith", 0.0)) + 1.0
					G.snd.any("eat", 1, q.global_position)
					G.say(Lang.t("%s: вот это по-нашему! Команда доверяет тебе больше") % q.pname if float(q.village.bond) < Harbor.TRUST else Lang.t("%s: ты нам как свой") % q.pname, "ok")))
		a.list.append(Acts.act(Lang.t("Позвать в отряд"), "coin", "", 0.0, func() -> void:
			var no := G.folk.squad.can_hire(q)
			if Complement.crowded(G.folk.squad):
				G.say(no, "bad")
			elif float(q.village.get("bond", 0.0)) < Harbor.TRUST or not Squad.willing(q) and G.rng.randf() < 0.5:
				if float(q.village.get("bond", 0.0)) >= Harbor.TRUST:
					G.say(Lang.t("%s: нет, у меня рейс и семья на берегу") % q.pname, "bad")
				else:
					G.folk.harbor.rat(trip, ship, q)
			elif not G.player.bag.take("coin", Squad.FEE):
				G.say(Lang.t("Не хватает монет: нужно %d") % Squad.FEE, "bad")
			else:
				q.collision_layer = G.LAYER_BODY
				q.brain = null
				G.folk.squad.hire(q)))
		return true

	func _hire(who: Variant) -> void:
		if not is_instance_valid(ship) or ship.lost or not is_instance_valid(who):
			return
		var q := who as Person
		trip.hired = true
		trip.lift = false
		Enlist.part()
		G.say((Lang.t("%s: по рукам. Иди с нами до места, там заплатим") if int(q.village.rep) >= -5 else Lang.t("%s: слышали мы про тебя. Ладно, иди с нами, но заплатим меньше")) % q.pname, "ok")

	var _to := Vector3.INF
	var _way: Array = []
	var _rung := false  # на трапе

	## Дойти по палубе до места: {at, yaw} в осях судна. true - на месте.
	var _been := Vector3.INF  # где кончил прошлый шаг этой дороги

	func go(q: Person, to: Dictionary, dt: float, pace := 1.6) -> bool:
		if _to.distance_to(to.at) > 0.3 or at.distance_to(_been) > 0.1:
			# Место другое - или сам он уже не там, где бросил прежнюю дорогу: носил груз в трюм. По старой он шёл бы оттуда напрямик сквозь палубу.
			_to = to.at
			_way = Berth.way(ship, at, to.at)
		q.velocity = Vector3.ZERO
		if _way.is_empty():
			q.global_position = ship.global_transform * at
			q._yaw = lerp_angle(q._yaw, ship.global_rotation.y + float(to.yaw), 1.0 - exp(-dt * 8.0))
			q.step_down(dt)
			_been = at
			return true
		var d: Vector3 = (_way[0] as Vector3) - at
		if d.length() <= pace * dt:
			at = _way.pop_front()
		else:
			at += d.normalized() * pace * dt
		_been = at
		if G.flat(d).length() > 0.05:
			var w := ship.global_basis * d
			q._yaw = lerp_angle(q._yaw, atan2(-w.x, -w.z), 1.0 - exp(-dt * 8.0))
		q.global_position = ship.global_transform * at
		q.state = "walk"
		task = ""
		tool = ""
		if absf(d.y) < 0.03 or _way.is_empty():
			_rung = false
		elif absf(d.y) > 0.3 and absf(d.y) > G.flat(d).length() * 0.6:
			_rung = true  # и последнюю ступень, и по наклонной лестнице
		if _rung:
			q.state = "work"  # по трапу лезут, а не шагают в воздухе
			task = "climb"
		else:
			q.step_over(dt, ship)
		return false

	var gift := {}  # хлеб для игрока: {n, say, t}

	## Несёт игроку хлеб. true - этим и занят.
	func _serve(q: Person, dt: float) -> bool:
		if gift.is_empty():
			return false
		gift.t = float(gift.t) + dt
		var p := G.player
		if p.deck != ship:
			if float(gift.t) > 40.0:
				gift = {}  # так и не поднялся на палубу
				q._carry("")
			return false
		var to := ship.global_transform.affine_inverse() * p.global_position
		if G.flat(to - at).length() > 1.5 and float(gift.t) < 60.0:
			q._carry("bread")
			# Место у игрока выбирают раз и меняют, только если тот отошёл: иначе дорога ложится заново каждый шаг, и матрос топчется.
			if not gift.has("by") or (gift.by as Vector3).distance_to(to) > 0.8:
				gift.by = to
				gift.to = Mate.on_deck(ship, to + ((at - to) * Vector3(1, 0, 1)).normalized() * 1.1)
			if not go(q, {"at": gift.to, "yaw": 0.0}, dt, 1.4) or G.flat(to - at).length() > 2.6:
				return true
		q._carry("")
		p.bag.gain({"id": "bread", "n": int(gift.n)})
		if str(gift.say) != "":
			G.say(str(gift.say), "ok")
		gift = {}
		return false

	## Дела, ради которых бросают пост: чужой у штурвала, якорь, трап.
	func chore(q: Person, dt: float) -> bool:
		if trip.get("foe", false) or trip.get("wreck", false) or trip.leg == "ashore" or ship._len < 6.5:
			return false
		if G.folk.hole.crewed(self, q, dt):
			return true
		if _serve(q, dt):
			return true
		if G.folk.seize.hand(self, q, dt) or Weigh.sailor(self, q, dt) or ship.side_ladder and ship.side_ladder.hand(self, q, dt) or DeckLine.sailor(self, q, dt):
			tool = ""
			q.collision_layer = G.LAYER_BODY
			return true
		_to = Vector3.INF
		return false

	func hurt(q: Person, who: Node3D) -> void:
		if who != G.player:
			return
		if q.hp > 0.0 and (trip.get("hired", false) or trip.get("lift", false)) and G.folk.culprit.hit(Culprit.key(trip)):
			return
		trip.foe = true
		if q.hp <= 0.0:
			q.dead = true
			G.folk.harbor.slain.call_deferred(trip, ship)

	const REACH := 9.0  # с борта до берега столько ещё переберутся, дальше нужна шлюпка
	var landed := false
	var _pole := Vector3.INF  # откуда упирается шестом
	var _seek := 0.0

	## Сойти на ночёвку: где берег рядом - через борт, где далеко - остаются на судне, пока их видно.
	func _down(q: Person, dt: float) -> bool:
		_seek -= dt
		if _seek > 0.0:
			return false
		_seek = 3.0
		if Boarding.hidden(q.global_position):
			landed = true
			return true
		var g := Boarding.gate(q.village, ship)
		if Boarding.off(q, ship, g):
			landed = true
			return false
		var o := Boarding.landing(q.global_position, REACH + ship._wide, ship._wide * 0.5 + absf(at.x))
		if o != Vector3.INF:
			landed = true
			Boarding.send(q, o + Vector3(at.x, 0.1, 0), null, ship)
		return false

	## Обратно на борт: до борта ногами, потом через планширь.
	func _back(q: Person) -> Array:
		var to := ship.global_transform * at
		var v := Brain.to(q, to)
		if Boarding.hidden(q.global_position) or v.length() < REACH + ship._wide:
			landed = false
			q._get_up()
			Boarding.send(q, to, ship, ship)
			return [Vector3.ZERO, 0.0]
		q.collision_layer = G.LAYER_BODY
		q.state = "walk"
		return [v.normalized(), 2.4]

	func drive(q: Person, dt: float) -> Array:
		if not is_instance_valid(ship) or ship.lost:
			done = true
			return [Vector3.ZERO, 0.0]
		var me := G.player
		if landed and (trip.leg != "ashore" or trip.has("recall") or trip.get("foe", false)):
			return _back(q)
		if trip.leg == "ashore" and trip.has("camp") and not trip.has("recall") and not trip.get("foe", false) and (landed or _down(q, dt)):
			for s: Dictionary in G.folk.exodus.stops:
				if s.id == trip.camp:
					q.collision_layer = G.LAYER_BODY
					var a := at.z * 2.0 + at.x * 3.0
					var seat := G.vec(s.at) + Vector3(cos(a), 0, sin(a)) * 1.8
					if q.global_position.distance_to(seat) > 12.0 and Rim.leap(q.global_position, seat):
						q.global_position = seat + Vector3(0, 0.4, 0)
					if Brain.to(q, seat).length() > 0.7:
						q.state = "walk"
						return [Brain.to(q, seat).normalized(), 1.4]
					if q.state != "sit":
						q.dine(20.0)
					q.state = "sit"
					var c := Brain.to(q, G.vec(s.at))
					q._yaw = atan2(-c.x, -c.z)
					return [Vector3.ZERO, 0.0]
			if landed:
				return _back(q)
		if chore(q, dt):
			return _held(q)
		if float(trip.stuck) > 0.0 and not helm and ship._len >= 6.5 and not trip.get("foe", false):
			# На мели: упираются шестами с борта, а не ждут, пока само снимется.
			var e := 1.0 if at.x >= 0.0 else -1.0
			if go(q, {"at": Mate.on_deck(ship, Vector3(e * ship._wide * 0.36, 0, at.z)) if _pole == Vector3.INF else _pole, "yaw": -e * PI * 0.5}, dt):
				q.state = "work"
				task = "pole"
				tool = "stick"
			elif _pole == Vector3.INF:
				_pole = _to
			return _held(q)
		_pole = Vector3.INF
		var close := q.global_position.distance_to(me.global_position) < 14.0
		q.collision_layer = G.LAYER_BODY if close else 0
		if trip.get("foe", false) and close:
			# Отбиваются: подходят по палубе и бьют.
			var to := ship.global_transform.affine_inverse() * me.global_position
			to.y = at.y
			if at.distance_to(to) > 1.3:
				at = at.move_toward(to, dt * 1.7)
				at.x = clampf(at.x, -ship._wide * 0.42, ship._wide * 0.42)
				at.z = clampf(at.z, -ship._len * 0.44, ship._len * 0.44)
			_beat -= dt
			if _beat <= 0.0 and q.global_position.distance_to(me.global_position) < 2.2:
				_beat = 1.3
				me.hurt(7.0, Lang.t("Команда отбилась"))
				G.snd.any("thud", 1, q.global_position)
			tool = "knife_" + str(Items.METALS.keys()[clampi(Folk.tier(q.village), 0, 4)])
			task = "stab"
			q.state = "work"
		q.global_position = ship.global_transform * at
		q.velocity = Vector3.ZERO
		if trip.get("foe", false) and close:
			var d := Brain.to(q, me.global_position)
			q._yaw = atan2(-d.x, -d.z)
			return _held(q)
		tool = ""
		q._yaw = ship.global_rotation.y + turn
		var small := ship._len < 6.5
		q.state = "sit" if small else "work" if helm else "idle"
		task = "helm" if helm and not small else doing
		if rest != "" and not small:
			q.state = rest
		elif doing != "":
			q.state = "work"
		if small:
			# В лодке один на вёслах, спиной к носу, другой у румпеля.
			var seat := Dinghy.post(ship, 0 if helm else 1)
			at = seat[0]
			if seat[1]:
				q._yaw += PI
				if trip.leg in ["out", "home"] and float(trip.stuck) <= 0.0:
					task = "row"
					ship.rowed = 0.5
		return _held(q)

	## Место задано палубой: за идущим судном поспевает каждый шаг, а не раз в кадр.
	func _held(q: Person) -> Array:
		if q.state == "sleep" or q._lying:
			return [Vector3.ZERO, 0.0]
		if q.state == "idle" and task != "":
			q.state = "work"
		return [Vector3.INF, 1.6 if q.state == "walk" else 0.0]
