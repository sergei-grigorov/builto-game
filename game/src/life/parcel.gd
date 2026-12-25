class_name Parcel
extends RefCounted
## Доставка покупок. У лавки заказ увязывают в тюк, бочонок или сундук, а дальше он едет настоящей дорогой: на судно - грузчиками,
## лодкой и талями вместе с прочим грузом (Freight), в лагерь и к дому - на плече, волоком или качением, через реку на плоту. Ни один
## шаг не мгновенный: где тюк сейчас, записано в нём самом. Вдали от игрока он движется по тем же местам, но по часам.
##
## Довезли - тара остаётся у игрока, личная. На судне её ставят на палубу и крепят, а не прячут в трюм. Уплыл, снял лагерь или попал
## под стражу раньше - заказ пропал вместе с деньгами, а товар люди относят обратно в лавку.
##
## Запись: {id, g - общий заказ, v, shop - где вяжут, pack, load, kg, st, k - увязано на долю, to: {k, at, name}, box - в чью тару переложить,
## pos - где тюк, man - где носильщик, held - несут ли, way: [[x, y, z, на плоту ли], ...], i - к какой точке идут, back, why}.
## st: tie - вяжут, ship - везёт Freight, road - несут по земле, undo - развязывают в лавке.

const TARE: Dictionary = {"bale": "bale", "barrel": "keg", "chest": "trunk", "gun": "cannon"}  # пушку не увязывают: её катят как есть
const CAP: Dictionary = {"bale": 40.0, "barrel": 55.0, "chest": 60.0}  # кг в одной упаковке, чтобы её мог взять один человек
const DEAR: Dictionary = {"bale": 1.0, "barrel": 1.0, "chest": 1.6}
const TIE := 22.0  # секунд на упаковку
const AWAY := 150.0  # отошло судно дальше - заказ пропал
const FAR := 900.0  # дальше пешком не носят
const SHOW := 80.0
const WALK := 1.35
const DRAG := 0.95  # тяжёлое тянут или катят
const RAFT := 1.1

var list: Array = []
var _ref := {}  # номер -> {ship, squad, node, q, wait, miss}: то, что не пишется
var _t := 0.0
var _last := -1.0


# --- для лавки


## Отправить оплаченное. to - Vehicle, {"ship": Vehicle, "box": тара игрока на нём}, {"camp": Squad} или {"p": место у дома}.
## Пусто - приняли, иначе почему нет: деньги и товар лавка вернёт.
## common - куплено на казну отряда: в лагере ложится в общий запас, на судне стоит общей тарой, себе его не забирают.
static func send(v: Dictionary, shop: Dictionary, items: Array, to: Variant, pack := "bale", common := false) -> String:
	return G.folk.parcel._send(v, shop, items, to, pack, common)


## Сколько берут за упаковку и дорогу. У своего причала, где носят свои, дорога даром.
static func fee(v: Dictionary, items: Array, to: Variant, pack := "bale") -> int:
	var t := _aim(to)
	var all := _split(items, pack)
	var guns := all.filter(func(q: Array) -> bool: return _kind(q, pack) == "gun").size()
	var n := all.size() + guns * 2  # пушка в дороге стоит трёх тюков
	var sum := 0.0 if t.box != null else ceilf(Folk.price(TARE[pack]) * float(DEAR[pack])) * (all.size() - guns)
	if t.k == "ship":
		var s: Vehicle = t.ship
		if not is_instance_valid(s):
			return int(sum)
		if Freight.berth(v, s).is_empty():
			sum += n * (2.0 + ceilf(G.flat(Freight.gate(v)).distance_to(G.flat(s.global_position)) / 80.0))
		elif G.folk.fleet.of(s) == null or G.folk.fleet.of(s).mates.is_empty():
			sum += n
	elif t.at != Vector3.INF:
		sum += n * (1.0 + ceilf(G.flat(v.fire).distance_to(G.flat(t.at)) / 150.0))
	return int(sum)


## Куда можно заказать отсюда: [{n - подпись, to, box - переложат ли в свою тару, why - почему нельзя}].
static func places(v: Dictionary) -> Array:
	var out := []
	for s in ships(v):
		var name := _ship_name(s)
		var why := _no_ship(v, s)
		out.append({"n": Lang.t("На судно: %s") % name, "to": s, "box": false, "why": why})
		for b: Dictionary in boxes(s):
			out.append({"n": Lang.t("%s, %s: %s") % [name, Lang.low(b.n), b.note], "to": {"ship": s, "box": b.at}, "box": true, "why": why})
	for s in camps():
		var at := camp_at(s)
		if G.flat(at).distance_to(G.flat(v.fire)) < FAR + 300.0:
			out.append({"n": Lang.t("В лагерь"), "to": {"camp": s}, "box": false, "why": _no_road(v, at)})
	var home := G.player.home
	if home != Vector3.INF and G.flat(home).distance_to(G.flat(v.fire)) < FAR + 300.0:
		out.append({"n": Lang.t("К твоему дому"), "to": {"p": home}, "box": false, "why": _no_road(v, home)})
	return out


## Строка для экрана заказа: чем рискует покупатель.
static func caution() -> String:
	return Lang.t("Дождись доставки: уплывёшь или снимешь лагерь - заказ пропадёт")


## Суда у этого берега, на которых у игрока есть место: своё, отряда, деревни под его рукой или чужое, где он в команде.
static func ships(v: Dictionary) -> Array[Vehicle]:
	var out: Array[Vehicle] = []
	if v.get("shore") == null and not v.has("port"):
		return out
	var add := func(s: Variant) -> void:
		if s is Vehicle and is_instance_valid(s) and not out.has(s) and not s.lost and not s.sunk and not s.held and not s.is_raft() and s._len >= 4.5 and G.flat(Freight.gate(v)).distance_to(G.flat(s.global_position)) < Freight.REACH + s._len * 0.5:
			out.append(s)
	add.call(G.player.deck)
	add.call(Freight.ship_at(v))
	for c in G.folk.fleet.crews():
		add.call(c.vessel)
	for b in G.folk.gang.list:
		if b.me:
			add.call(b.ship)
			add.call(b.squad.vessel)
	return out


static func camps() -> Array[Squad]:
	var out: Array[Squad] = []
	var all: Array = [G.folk.squad] + G.folk.fleet.crews()
	for b in G.folk.gang.list:
		if b.me:
			all.append(b.squad)
	for s: Squad in all:
		if (not s.camp.is_empty() or s.depot != Vector3.INF and not s.mates.is_empty()) and not out.has(s):
			out.append(s)
	return out


## Куда нести отряду: к огню лагеря, а нет его - туда, где сложен запас.
static func camp_at(s: Squad) -> Vector3:
	if s.camp.is_empty():
		return s.depot
	var p: Variant = s.camp.at
	return p if p is Vector3 else G.vec(p)


## Личная тара игрока на судне: [{n, note, at - место в осях судна}].
static func boxes(s: Vehicle) -> Array:
	var out := []
	for p in s.parts:
		if p.fix == "lashed" and p.data.has("st") and Ration.his(p.data.st):
			out.append({"n": Ration.title(p.data.st), "note": Cargo.note(p.data.st), "at": p.xf.origin, "st": p.data.st})
		elif p.fix in ["chest", "barrel"] and p.data.get("own", "") == "me" and p.data.has("items"):
			out.append({"n": Lang.t("Твой сундук"), "note": Lang.t("вещей: %d") % (p.data.items as Array).filter(func(q: Dictionary) -> bool: return not q.is_empty()).size(), "at": p.xf.origin, "p": p})
	var inv := s.global_transform.affine_inverse()
	for n: Node in G.loose.get_children():
		var b := n as LooseItem
		if b and not b.is_queued_for_deletion() and Cargo.is_cargo(b.st.id) and Ration.his(b.st):
			var q := inv * b.global_position
			if absf(q.x) < s._wide * 0.5 + 0.2 and absf(q.z) < s._len * 0.5 and q.y > -3.0 and q.y < 14.0:
				out.append({"n": Ration.title(b.st), "note": Cargo.note(b.st), "at": q, "st": b.st, "b": b})
	return out


# --- заказ


static func _aim(to: Variant) -> Dictionary:
	var out := {"k": "", "ship": null, "squad": null, "at": Vector3.INF, "box": null}
	if to is Vehicle:
		out.k = "ship"
		out.ship = to
	elif to is Dictionary and to.has("ship"):
		out.k = "ship"
		out.ship = to.ship
		out.box = to.get("box")
	elif to is Dictionary and to.has("camp"):
		out.k = "camp"
		out.squad = to.camp
		out.at = camp_at(to.camp) if to.camp else Vector3.INF
	elif to is Dictionary and to.has("p"):
		out.k = "spot"
		out.at = to.p
	return out


## Разложить по упаковкам: каждую поднимет один человек.
static func _split(items: Array, pack: String) -> Array:
	var out := []
	var cur := []
	var kg := 0.0
	for q: Dictionary in items:
		if q.id == "cannon":
			for i in int(q.get("n", 1)):
				out.append([{"id": "cannon", "n": 1}])
			continue
		var one := maxf(0.01, Items.weight({"id": q.id, "n": 1}))
		var left := int(q.get("n", 1))
		while left > 0:
			var n := clampi(int((float(CAP[pack]) - kg) / one), 0, left)
			if n == 0 and cur.is_empty():
				n = 1  # тяжелее упаковки, но целое не разрубишь
			if n > 0:
				var c := q.duplicate(true)
				c.n = n
				cur.append(c)
				kg += one * n
				left -= n
			if left > 0 or cur.size() >= Cargo.PLACES:
				out.append(cur)
				cur = []
				kg = 0.0
	if not cur.is_empty():
		out.append(cur)
	return out


static func _kind(load: Array, pack: String) -> String:
	return "gun" if load[0].id == "cannon" else pack


## Размер того, что везут.
static func dims(p: Dictionary) -> Vector3:
	return Items.get_def("cannon").part.size if p.pack == "gun" else Cargo.size(TARE[p.pack])


static func _no_ship(v: Dictionary, s: Vehicle) -> String:
	if not is_instance_valid(s) or s.lost or s.sunk:
		return Lang.t("Судна рядом нет")
	if v.get("shore") == null and not v.has("port"):
		return Lang.t("У деревни нет выхода к воде")
	if G.flat(Freight.gate(v)).distance_to(G.flat(s.global_position)) - s._len * 0.5 > Freight.REACH:
		return Lang.t("Судно стоит далеко: лодкам не дойти")
	if s.linear_velocity.length() > 1.3 and s.driven:
		return Lang.t("Сначала останови судно")
	if Freight.berth(v, s).is_empty() and not Freight._reachable(v, s):
		return Lang.t("Лодкам к судну не пройти: кругом мель. Встань в другом месте")
	return ""


static func _no_road(v: Dictionary, at: Vector3) -> String:
	if at == Vector3.INF:
		return Lang.t("Лагеря нет")
	if G.flat(v.fire).distance_to(G.flat(at)) > FAR:
		return Lang.t("Слишком далеко: столько не понесут")
	return "" if not road(v.fire, at).is_empty() else Lang.t("Туда не дойти: кругом вода")


## Дорога носильщика: [[x, y, z, на плоту ли сюда], ...]. Пусто - дороги нет.
static func road(a: Vector3, b: Vector3) -> Array:
	var wet := 0
	var n := maxi(2, int(G.flat(a).distance_to(G.flat(b)) / 3.0))
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		wet += 1 if Ford.deep(p.x, p.z) else 0
	var out := [[a.x, a.y, a.z, 0]]
	if wet > 0:
		var by := Rafting.route(a, b)
		if by.is_empty():
			return []
		out.append([by.a.x, by.a.y, by.a.z, 0])
		out.append([by.b.x, by.b.y, by.b.z, 1])
	out.append([b.x, b.y, b.z, 0])
	return out


func _send(v: Dictionary, shop: Dictionary, items: Array, to: Variant, pack: String, common := false) -> String:
	if not CAP.has(pack):
		pack = "bale"
	var t := _aim(to)
	for q: Dictionary in items:
		if Cargo.is_cargo(q.id) or Hands.on_shoulder(q) or q.id in ["boulder", "carcass"]:
			return Lang.t("%s не упаковать: забирай так") % Items.title(q.id)
	if items.is_empty() or t.k == "":
		return Lang.t("Везти нечего или некуда")
	var why := _no_ship(v, t.ship) if t.k == "ship" else _no_road(v, t.at)
	if why != "":
		return why
	if t.k == "ship" and (t.ship as Vehicle)._len < 6.5 and items.any(func(q: Dictionary) -> bool: return q.id == "cannon"):
		return Lang.t("На лодку пушку не поставить: опрокинет")
	if common and (t.k == "spot" or t.box != null):
		return Lang.t("Куплено на казну - значит, общее: везут в лагерь или на судно, а не тебе")
	if common and t.k == "camp" and (t.squad as Squad).depot != Vector3.INF:
		t.at = (t.squad as Squad).depot  # общее - сразу к запасу
	var from := _front(v, shop)
	var all := _split(items, pack)
	var g := randi() & 0xffffff
	var fresh := []
	for i in all.size():
		var p := {"id": randi() & 0xffffff, "g": g, "v": v.id, "shop": G.arr(from + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * 0.75 * mini(i, 1)), "pack": _kind(all[i], pack), "load": all[i], "kg": 0.0, "st": "tie", "k": 0.0,
			"to": {"k": t.k, "at": G.arr(t.ship.global_position if t.k == "ship" else t.at), "name": _ship_name(t.ship) if t.k == "ship" else ""}, "pos": [], "man": [], "held": false, "way": [], "i": 1, "back": false, "why": "", "born": G.sky.time}
		p.kg = snappedf(Cargo.weight(_stack(p)), 0.1)
		p.pos = p.shop
		if common:
			p.common = true
		var box: Variant = t.box if p.pack != "gun" else null
		if box != null:
			p.box = G.arr(box)
		if t.k == "ship":
			var at := _seat(t.ship, box, fresh + list, p.pack == "gun")
			if at == Vector3.INF:
				return Lang.t("На палубе нет места: разбери проход")
			p.spot = G.arr(at)
		else:
			p.way = road(G.vec(p.shop), t.at)
			p.to.tent = t.k == "camp" and not (t.squad as Squad).camp.is_empty()
		fresh.append(p)
		_ref[int(p.id)] = {"ship": t.ship, "squad": t.squad}
	list.append_array(fresh)
	G.say(Lang.t("%s: увяжем и отправим. %s") % [v.name, caution()], "ok")
	return ""


## Перед лавкой, где вяжут: чтобы не в самых дверях.
static func _front(v: Dictionary, shop: Dictionary) -> Vector3:
	var p := Beach.store(v)
	if shop.is_empty():
		# Лавка не названа - та, у которой стоит покупатель.
		for s: Dictionary in v.get("shops", []):
			if s.has("at") and (shop.is_empty() or _at(s).distance_to(G.player.global_position) < _at(shop).distance_to(G.player.global_position)):
				shop = s
	if shop.has("at"):
		p = _at(shop)
		var yaw := float(shop.get("yaw", 0.0))
		p += Vector3(sin(yaw), 0, cos(yaw)) * 1.8 + Vector3(cos(yaw), 0, -sin(yaw)) * 1.5
		if G.world.water_level(p.x, p.z) < -900.0:
			p.y = G.world.top(p.x, p.z)
		elif G.ray(p + Vector3(0, 1.0, 0), p - Vector3(0, 1.2, 0), G.LAYER_BUILD).is_empty():
			p = _at(shop)  # сбоку от лавки уже вода, а не набережная: вяжут у самой двери
	return p  # у склада высота своя: в порту он на набережной, а земля под ней - уже дно


static func _at(shop: Dictionary) -> Vector3:
	return shop.at if shop.at is Vector3 else G.vec(shop.at)


static func _ship_name(s: Vehicle) -> String:
	var c := G.folk.fleet.of(s)
	return "«%s»" % G.folk.fleet.title(c) if c else Lang.t("твоё судно") if s.folk == "" else Lang.t("судно, где ты в команде")


## Тара с содержимым, как она окажется у игрока.
static func _stack(p: Dictionary) -> Dictionary:
	if p.pack == "gun":
		return {"id": "cannon", "n": 1}
	if p.get("common", false):
		return {"id": TARE[p.pack], "n": 1, "load": (p.load as Array).duplicate(true)}
	return {"id": TARE[p.pack], "n": 1, "load": (p.load as Array).duplicate(true), "own": "me", "priv": true}


# --- место на палубе


## Куда поставить: на верхнюю палубу, у тары игрока, у его каюты или у люка. В осях судна, низом на досках. INF - некуда.
func _seat(s: Vehicle, box: Variant, taken: Array, gun := false) -> Vector3:
	var hx := 0.5 if gun else 0.48
	var hz := 0.92 if gun else 0.36
	var h := Freight.hatch_of(s)
	var y := float(h.deck.y)
	if box != null:
		return box  # переложат на месте
	var goal := h.deck as Vector3
	var bd := 1e9
	for b: Dictionary in boxes(s):
		if (b.at as Vector3).y > y - 0.5 and absf((b.at as Vector3).z - goal.z) < bd:
			bd = absf((b.at as Vector3).z - goal.z)
			goal = b.at
	if bd > 1e8:
		for p in Berth.beds(s):
			if p.data.get("own", "") == "me":
				goal = Vector3(p.xf.origin.x, y, p.xf.origin.z)
	var shut: Array[Rect2] = []
	for p in s.parts:
		var o := p.xf.origin
		var form: String = p.data.get("form", "")
		if o.y < y - 0.35 or o.y > y + 2.2 or Rig.soft(p) or form in ["skin", "inner", "trim", "rib", "cap", "keel", "net", "deck", "rail", "balcony", "turret", "beam", "port"] or form == "" and p.fix == "" and p.item != "mast":
			continue
		var m := 0.75 if p.item in ["ladder", "helm"] or form in ["grate", "capstan"] else 0.95 if p.item == "cannon" else 0.10
		var a := p.xf * AABB(p.size * -0.5, p.size) if p.item != "mast" else AABB(o - Vector3(0.35, 0, 0.35), Vector3(0.7, 1, 0.7))
		shut.append(Rect2(a.position.x - m, a.position.z - m, a.size.x + m * 2.0, a.size.z + m * 2.0))
	for q: Dictionary in taken:
		if q.has("spot") and not q.has("box"):
			var z := 0.95 if q.pack == "gun" else 0.42
			shut.append(Rect2(float(q.spot[0]) - 0.52, float(q.spot[2]) - z, 1.04, z * 2.0))
	var deck: Dictionary = {}
	for l: Dictionary in Berth.levels(s):
		if absf(float(l.y) - y) < 0.5:
			deck = l
	var best := Vector3.INF
	var bs := 1e9
	var n := int(s._len * 0.42 / 0.3)
	for i in range(-n, n + 1):
		for j in range(-14, 15):
			var c := Vector2(j * 0.25, i * 0.3)
			var r := Rect2(c.x - hx, c.y - hz, hx * 2.0, hz * 2.0)
			if not deck.is_empty():
				var w: Array = deck.wide.get(floori(c.y / 0.25), [0.0, 0.0])
				if r.position.x < float(w[0]) + 0.10 or r.end.x > float(w[1]) - 0.10:
					continue
			elif absf(c.x) > s._wide * 0.5 - 0.55:
				continue
			# К борту, а не посреди прохода.
			var cost := Vector2(goal.x, goal.z).distance_to(c) + maxf(0.0, 0.9 - absf(c.x)) * (1.5 if s._wide > 3.0 else 0.0)
			if cost >= bs or shut.any(func(q: Rect2) -> bool: return q.intersects(r)):
				continue
			var ok := true
			var top := -INF
			for e: Vector2 in [Vector2(0.4, hz - 0.08), Vector2(-0.4, hz - 0.08), Vector2(0.4, 0.08 - hz), Vector2(-0.4, 0.08 - hz)]:
				var f := s._floor(Vector3(c.x + e.x, y + 0.35, c.y + e.y), 0.03)
				ok = ok and absf(f - y) < 0.40
				top = maxf(top, f)
			if ok:
				bs = cost
				best = Vector3(c.x, top, c.y)
	return best


# --- ход дела


func tick(dt: float) -> void:
	if list.is_empty():
		_last = G.sky.time
		return
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.25
	var sec := maxf(0.0, G.sky.time - _last) * Sky3D.DAY if _last >= 0.0 else 0.0
	_last = G.sky.time
	var shops := {}
	for p: Dictionary in list.duplicate():
		if p.why == "":
			var why := _void(p)
			if why != "":
				_lose(p, why)
		match str(p.st):
			"tie":
				if not shops.has(p.v):
					shops[p.v] = true  # вяжут по одному
					_tie(p, sec)
			"undo":
				p.k = float(p.k) - sec / (TIE * 0.5)
				if float(p.k) <= 0.0:
					returned(int(p.id))
			"road":
				_carry(p, sec)
			"ship":
				_check(p)
		if p in list:
			_view(p)


func of(id: int) -> Dictionary:
	for p: Dictionary in list:
		if int(p.id) == id:
			return p
	return {}


func _r(p: Dictionary) -> Dictionary:
	return _ref.get_or_add(int(p.id), {})


## Судно заказа. После загрузки ищем его там, где оно стояло.
func ship_of(p: Dictionary) -> Vehicle:
	var r := _r(p)
	var s: Variant = r.get("ship")
	if s != null and is_instance_valid(s):
		return s
	if s != null or p.to.k != "ship":
		return null
	var bd := 30.0
	for n: Node in G.game.vehicles.get_children():
		var q := n as Vehicle
		if q and not q.lost and q._len >= 4.5 and G.flat(q.global_position).distance_to(G.flat(G.vec(p.to.get("now", p.to.at)))) < bd:
			bd = G.flat(q.global_position).distance_to(G.flat(G.vec(p.to.get("now", p.to.at))))
			r.ship = q
	return r.get("ship")


static func jailed() -> bool:
	return not G.folk.jail.on.is_empty() or not G.folk.culprit.me.is_empty()


## Почему заказ пропал. Пусто - всё в силе.
func _void(p: Dictionary) -> String:
	if jailed():
		return Lang.t("тебя взяли под стражу")
	var at := G.vec(p.to.at)
	match str(p.to.k):
		"ship":
			var s := ship_of(p)
			var r := _r(p)
			if s == null:
				# Мир ещё собирается: суда появляются не в первый кадр.
				r.miss = int(r.get("miss", 0)) + 1
				return Lang.t("судна больше нет") if int(r.miss) > 60 or r.has("ship") else ""
			if s.lost or s.sunk:
				return Lang.t("судна больше нет")
			var d := G.flat(s.global_position).distance_to(G.flat(at))
			if d > AWAY:
				return Lang.t("судно ушло")
			if d > 45.0 and not r.has("told"):
				r.told = true
				G.say(Lang.t("Тюк ещё не привезли, осталось около %d мин. Отойдёшь дальше - пропадёт") % eta(p), "bad")
		"camp":
			var here := false
			for s in camps():
				here = here or minf(G.flat(camp_at(s)).distance_to(G.flat(at)), G.flat(s.depot).distance_to(G.flat(at)) if s.depot != Vector3.INF else INF) < 25.0 and not (p.to.get("tent", false) and s.camp.is_empty())
			if not here:
				return Lang.t("лагерь снят")
	return ""


## Заказ пропал: сказать об этом и повернуть товар обратно в лавку.
func _lose(p: Dictionary, why: String) -> void:
	p.why = why
	if p.st == "ship" and not G.folk.freight.recall(int(p.id)):
		p.why = ""  # уже на борту: считай, довезли
		return
	if not list.any(func(q: Dictionary) -> bool: return int(q.g) == int(p.g) and int(q.id) != int(p.id) and q.why != ""):
		G.say(Lang.t("Заказ из лавки, %s, пропал: %s") % [_town(p), why], "bad")
	match str(p.st):
		"tie":
			p.st = "undo"
		"road":
			p.back = true
			p.way = _reverse(p)
			p.i = 1


static func _town(p: Dictionary) -> String:
	return G.folk.villages.get(p.v, {}).get("name", "?")


## Дорога назад от того места, где тюк сейчас.
static func _reverse(p: Dictionary) -> Array:
	var way: Array = p.way
	var i := mini(int(p.i), way.size() - 1)
	var out := [[p.pos[0], p.pos[1], p.pos[2], 0]]
	var raft := int(way[i][3])
	for k in range(i - 1, -1, -1):
		out.append([way[k][0], way[k][1], way[k][2], raft])
		raft = int(way[k][3])
	return out


## Развязали в лавке или принесли обратно: товар снова на полке.
func returned(id: int) -> void:
	var p := of(id)
	if p.is_empty():
		return
	var v: Dictionary = G.folk.villages.get(p.v, {})
	if not v.is_empty():
		# На прилавок той же лавки, а нет его - на общий склад.
		var shelf: Dictionary = v.get_or_add("stock", {})
		var near := 9.0
		for s: Dictionary in v.get("shops", []):
			if s.get("shelf") is Dictionary and s.has("at") and _at(s).distance_to(G.vec(p.shop)) < near:
				near = _at(s).distance_to(G.vec(p.shop))
				shelf = s.shelf
		for q: Dictionary in p.load:
			shelf[q.id] = int(shelf.get(q.id, 0)) + int(q.get("n", 1))
	_forget(p)


func _forget(p: Dictionary) -> void:
	list.erase(p)
	var r := _r(p)
	if is_instance_valid(r.get("node")):
		(r.node as Node).queue_free()
	if is_instance_valid(r.get("q")) and (r.q as Person).brain is Porter:
		((r.q as Person).brain as Porter).free = true
	_ref.erase(int(p.id))


# --- у лавки


func _tie(p: Dictionary, sec: float) -> void:
	var v: Dictionary = G.folk.villages.get(p.v, {})
	if v.is_empty():
		_forget(p)
		return
	var at := G.vec(p.shop)
	var r := _r(p)
	var near := G.folk._live.has(v.id) and at.distance_to(G.player.global_position) < SHOW
	if not near:
		if Freight.working():
			p.k = float(p.k) + sec / TIE
	elif is_instance_valid(r.get("q")) and (r.q as Person)._steps.any(func(s: Dictionary) -> bool: return str(s.do) == "wrap"):
		r.wait = 0.0
		r.walk = float(r.get("walk", 0.0)) + sec if float(p.k) < float(r.get("was", 0.0)) + 0.02 else 0.0
		if float(r.walk) > float(r.get("far", 60.0)):
			(r.q as Person)._drop_steps()  # кружит в обход воды или упёрся
			r.vain = 9
			r.q = null
	else:
		# Отозвали на другое дело - зовут другого. Трое подряд не взялись или к тюку не подступиться - увяжет сам лавочник.
		if r.get("had", false):
			r.vain = 0 if float(p.k) >= float(r.was) + 0.02 else int(r.get("vain", 0)) + 1
		r.q = _hire(v, at) if int(r.get("vain", 0)) < 3 else null
		r.had = r.q != null
		r.was = float(p.k)
		r.walk = 0.0
		if r.q:
			r.far = 30.0 + G.flat((r.q as Person).global_position).distance_to(G.flat(at))
			var by := Dockside.road(v, (r.q as Person).global_position, at).slice(0, -1).map(func(w: Vector3) -> Dictionary: return Freight._step(w, "", 0.0, ""))
			(r.q as Person).assign(by + [_wrap(p, r.q)])
		else:
			# Все заняты: вяжет сам лавочник, понемногу.
			r.wait = float(r.get("wait", 0.0)) + sec
			if float(r.wait) > 12.0:
				p.k = float(p.k) + sec / TIE * 0.6
	if float(p.k) >= 1.0:
		_ready(p)


func _hire(v: Dictionary, at: Vector3) -> Person:
	var best: Person = null
	for q: Person in Freight.idlers(v):
		if best == null or q.global_position.distance_to(at) < best.global_position.distance_to(at):
			best = q
	return best


## Присел у товара и увязывает: тюк растёт у него под руками.
func _wrap(p: Dictionary, q: Person) -> Dictionary:
	var at := G.vec(p.shop)
	var side := ((q.global_position - at) * Vector3(1, 0, 1)).normalized()
	if side == Vector3.ZERO:
		side = Vector3.RIGHT
	# Издалека идут дольше: срок по дороге, а не дошёл - увязывать на расстоянии нечем, позовут другого.
	return {"go": at + side * 0.75, "r": 0.6, "do": "wrap", "t": TIE + 6.0, "face": at, "carry": "", "wait": 25.0 + G.flat(q.global_position).distance_to(G.flat(at)), "fn": Callable(), "each": func() -> bool:
		if p.st != "tie" or G.flat(q.global_position).distance_to(G.flat(at)) > 2.6:
			return true
		p.k = float(p.k) + 1.15 / TIE
		G.snd.any("creak", 3, at, -16.0)
		return float(p.k) >= 1.0}


## Увязали: дальше - на судно со всем грузом или на плечо.
func _ready(p: Dictionary) -> void:
	p.k = 1.0
	if p.to.k == "ship":
		var s := ship_of(p)
		if s == null:
			return
		p.st = "ship"
		G.folk.freight.parcel(G.folk.villages[p.v], s, {"id": TARE[p.pack], "n": 1, "in": true, "at": "store", "w": 0, "kg": p.kg, "i": 0, "parcel": int(p.id), "from": p.shop, "spot": p.spot})
		return
	p.st = "road"
	p.man = p.shop
	p.held = false


## Ношу могли потерять из виду при загрузке: тогда её снова отдают грузчикам.
func _check(p: Dictionary) -> void:
	var r := _r(p)
	var l := G.folk.freight.lot_of(int(p.id))
	if not l.is_empty():
		r.gone = 0
		return
	r.gone = int(r.get("gone", 0)) + 1
	if int(r.gone) > 40:
		p.st = "tie" if p.why == "" else "undo"
		p.k = 1.0


# --- довезли


## Ноша на палубе, на своём месте. Перекладывают в тару игрока или крепят верёвкой.
func landed(id: int, s: Vehicle) -> void:
	var p := of(id)
	if p.is_empty():
		return
	var st := _stack(p)
	if p.has("box") and _pour(p, s):
		G.say(Lang.t("Покупки из лавки, %s, переложили в твою тару") % _town(p), "ok")
		_forget(p)
		return
	var at := G.vec(p.spot)
	if p.has("box"):
		at = _seat(s, null, list, p.pack == "gun")
		if at == Vector3.INF:
			at = Freight.hatch_of(s).deck
	_set_down(p, st, s, Transform3D(Basis.IDENTITY, at))
	G.say(_arrived(p, Lang.t("на палубе")), "ok")
	_forget(p)


## Посыльный донёс до борта. Своих на судне нет - дальше дело игрока.
func moored(id: int, own: bool) -> void:
	var p := of(id)
	if not p.is_empty() and own and p.pack == "gun" and G.folk.lading.has_method("receive"):
		# Пушку от борта забирает команда: краном через грузовой люк и к пустому пушечному люку.
		var l := G.folk.freight.lot_of(id)
		if G.folk.lading.receive(ship_of(p), {"p": G.vec(l.pos)}, _stack(p)) == "":
			G.say(Lang.t("%s у борта: дальше ставит команда") % _name(p), "ok")
			G.folk.freight.forget(id)
			_forget(p)
			return
	if not p.is_empty() and not own and not p.get("said", false):
		p.said = true
		G.say(Lang.t("%s у борта, на причале. Команды на судне нет: погрузи сам, пока не отчалил") % _name(p), "ok")


## Игрок на палубе один: заказ, что стоит у борта или в лодке под ним, поднимает на верёвке сам.
func hail(a: Acts) -> void:
	var s := G.player.deck
	if list.is_empty() or not is_instance_valid(s):
		return
	var F := G.folk.freight
	for o in F.orders:
		if o.ship != s or o.gone or F.crewed(o):
			continue
		for l: Dictionary in o.lots:
			if not l.has("parcel") or not l["in"] or l.get("done", false) or l.has("sling") or int(l.get("busy", 0)) != 0:
				continue
			var f := F._of_boat(o, l) if l.at == "boat" else null
			var at := G.vec(l.pos) if l.at == "side" else f.global_position if f and f._step == "give" and not f._busy_sling else Vector3.INF
			if at == Vector3.INF or G.flat(at).distance_to(G.flat(G.player.global_position)) > 7.0:
				continue
			a.list.append(Acts.act(Lang.t("Поднять на верёвке: %s") % Lang.low(Items.title(l.id)), "rope", "take", 2.4, func() -> void:
				if l.has("sling") or l.get("done", false):
					return
				if f:
					f._hoist(l, true)
				else:
					F.hoist(o, l, true, {"p": at}, func(_to: String) -> void: F._lay(o, l, "hold"))))
			return


static func _name(p: Dictionary) -> String:
	if p.get("common", false):
		return {"gun": Lang.t("Общая пушка"), "bale": Lang.t("Общий тюк"), "barrel": Lang.t("Общий бочонок"), "chest": Lang.t("Общий сундук")}[p.pack]
	return {"gun": Lang.t("Твоя пушка"), "bale": Lang.t("Твой тюк"), "barrel": Lang.t("Твой бочонок"), "chest": Lang.t("Твой сундук")}[p.pack]


static func _arrived(p: Dictionary, where: String) -> String:
	return Lang.t("%s %s: %s") % [_name(p), where, _what(p)]


static func _what(p: Dictionary) -> String:
	var a: Array = p.load
	var names: Array[String] = []
	for q: Dictionary in a.slice(0, 3):
		names.append(Lang.low(Items.title(q.id)) + (" ×%d" % int(q.n) if int(q.get("n", 1)) > 1 else ""))
	return ", ".join(names) + (Lang.t(" и другое") if a.size() > 3 else "")


## Поставить тару: на судне крепят, на земле просто стоит. Сундук становится мебелью.
static func _set_down(p: Dictionary, st: Dictionary, s: Vehicle, t: Transform3D) -> void:
	var tare: String = st.id
	if p.pack == "chest" and not p.get("common", false):
		var size: Vector3 = Items.get_def("chest").part.size
		var data := {"items": st.load, "own": "me"}
		var xf := t.translated(Vector3(0, size.y * 0.5, 0))
		if s:
			s.attach("chest", s.global_transform * xf, size, data)
		else:
			G.build.add("chest", xf, size, data, true)
		return
	var size := dims(p)
	var xf := t.translated(Vector3(0, size.y * 0.5 + (0.0 if s else 0.04), 0))
	if s:
		var data := {"st": st, "ropes": 1}
		if p.pack == "gun":
			data.wait = true  # ждёт свободного люка, см. Lading
		s.attach("lashed", s.global_transform * xf, size, data)
		Hold._seen.clear()
	else:
		var b := G.loose.spawn(st, xf, Vector3.ZERO)
		b.wake()


## Переложить в тару игрока. true - вошло всё; что не вошло, остаётся в тюке.
func _pour(p: Dictionary, s: Vehicle) -> bool:
	var to := G.vec(p.box)
	for b: Dictionary in boxes(s):
		if (b.at as Vector3).distance_to(to) > 0.7:
			continue
		var left := []
		for q: Dictionary in p.load:
			var n := 0
			if b.has("st"):
				n = Cargo.pack(b.st, q)
			else:
				n = Keep.Chest.new(b.p).put(q)
			if n > 0:
				var c := q.duplicate(true)
				c.n = n
				left.append(c)
		if b.has("b") and is_instance_valid(b.b):
			Cargo.dress(b.b)
		p.load = left
		if not left.is_empty():
			G.say(Lang.t("В твою тару вошло не всё, остальное в тюке"), "bad")
		return left.is_empty()
	return false


# --- по земле


## Мешает нести: гроза, ночь или носильщика напугали.
func _halt(p: Dictionary) -> String:
	if Folk.storm():
		return Lang.t("гроза")
	if G.sky.hour() < 5.6 or G.sky.hour() > 20.8:
		return Lang.t("ночь")
	return Lang.t("носильщика напугали") if float(p.get("scare", 0.0)) > G.sky.time else ""


func _carry(p: Dictionary, sec: float) -> void:
	var r := _r(p)
	var man := G.vec(p.man)
	var me := G.player.global_position
	var q: Person = r.get("q") if is_instance_valid(r.get("q")) else null
	var live := q != null and q.brain is Porter
	var near := Rim.near(man, live)
	if not live and G.terrain.loaded(man) and man.distance_to(me) < SHOW and (not p.held or G.folk._live.has(p.v) and man.distance_to(G.vec(p.shop)) < 12.0):
		near = true  # тюк лежит на виду: сам он не уйдёт, ждёт живого носильщика
	if _halt(p) != "":
		if live:
			(q.brain as Porter).halt()
		else:
			_put_by(p)
		return
	if near and sec < 10.0:
		if not live:
			_send_man(p, r)
		return
	if live:
		# Далеко или время прыгнуло: дальше по счёту.
		(q.brain as Porter).free = true
		r.q = null
	_walk(p, sec)


## Носильщик ушёл, тюк остался: в следующий раз за ним снова придут из деревни.
func _put_by(p: Dictionary) -> void:
	p.held = false
	p.man = p.shop


func _send_man(p: Dictionary, r: Dictionary) -> void:
	var v: Dictionary = G.folk.villages.get(p.v, {})
	var at := G.vec(p.man)
	var w := Porter.new()
	w.p = p
	w.host = self
	var q: Person = null
	if G.folk._live.has(v.id) and at.distance_to(G.vec(p.shop)) < 12.0:
		q = _hire(v, at)
		if q == null:
			return  # подождём, пока кто-нибудь освободится
		q._drop_steps()
		q._get_up()
		q.state = "idle"
		q.brain = w
		p.man = G.arr(q.global_position)
		p.held = false  # новый человек сперва дойдёт до ноши
	else:
		at = Rim.entry(at)
		if at == Vector3.INF:
			return  # на глазах из воздуха не появляются
		q = Brain.spawn(v, 340 + int(p.id) % 40, "trader", at, w)
	r.q = q


## Без глаз: тем же путём и с той же скоростью.
func _walk(p: Dictionary, sec: float) -> void:
	while sec > 0.0:
		var man := G.vec(p.man)
		if not p.held:
			var d := G.flat(man).distance_to(G.flat(G.vec(p.pos)))
			if d > WALK * sec:
				p.man = G.arr(man.move_toward(G.vec(p.pos), WALK * sec))
				return
			sec -= d / WALK + 1.0
			p.held = true
			p.man = p.pos
			continue
		if int(p.i) >= (p.way as Array).size():
			_arrive(p)
			return
		var e: Array = p.way[int(p.i)]
		var to := Vector3(e[0], e[1], e[2])
		var sp := RAFT if int(e[3]) else pace(p)
		var d := G.flat(man).distance_to(G.flat(to))
		if d > sp * sec:
			var c := man.move_toward(to, sp * sec)
			c.y = G.world.top(c.x, c.z)
			p.man = G.arr(c)
			p.pos = p.man
			return
		sec -= d / sp
		p.man = [e[0], e[1], e[2]]
		p.pos = p.man
		p.i = int(p.i) + 1


static func pace(p: Dictionary) -> float:
	return DRAG if float(p.kg) > Freight.HAND else WALK


## Донесли: у лагеря или дома ставят на свободное место, обратный тюк - в лавку.
func _arrive(p: Dictionary) -> void:
	if p.back:
		returned(int(p.id))
		return
	var c := G.vec(p.to.at)
	if p.get("common", false):
		for s in camps():
			if s.depot != Vector3.INF and G.flat(s.depot).distance_to(G.flat(c)) < 25.0:
				for q: Dictionary in p.load:
					s.add(q.id, int(q.get("n", 1)))
				G.say(Lang.t("Купленное на казну в общем запасе: %s") % _what(p), "ok")
				_forget(p)
				return
	var at := c
	for i in 60:
		var a := i * 2.4
		var q := c + Vector3(cos(a), 0, sin(a)) * (2.6 + i * 0.09)
		q.y = G.world.top(q.x, q.z)
		if absf(q.y - c.y) < 1.6 and _vacant(q):
			at = q
			break
	at.y = G.world.surface(at.x, at.z, at.y + 0.6) if G.terrain.loaded(at) else G.world.top(at.x, at.z)
	_set_down(p, _stack(p), null, Transform3D(Basis(Vector3.UP, float(int(p.id) % 60) * 0.1), at))
	G.say(_arrived(p, Lang.t("в лагере") if p.to.k == "camp" else Lang.t("у дома")), "ok")
	_forget(p)


static func _vacant(p: Vector3) -> bool:
	if G.world.water_level(p.x, p.z) > -900.0:
		return false
	if not G.terrain.loaded(p):
		return true
	var sh := BoxShape3D.new()
	sh.size = Vector3(1.0, 0.8, 1.0)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.collision_mask = G.LAYER_BUILD | G.LAYER_TREE | G.LAYER_VEHICLE | G.LAYER_LOOSE
	q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0, 0.65, 0))
	return G.game.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


# --- сколько осталось


## Сколько минут до доставки, честно: с ночью и лодками.
func eta(p: Dictionary) -> int:
	var sec := maxf(0.0, 1.0 - float(p.k)) * TIE
	if p.to.k == "ship":
		var s := ship_of(p)
		if s:
			var l := G.folk.freight.lot_of(int(p.id))
			var from := G.vec(p.shop)
			var boat: bool = Freight.berth(G.folk.villages[p.v], s).is_empty()
			var way := G.flat(Freight.gate(G.folk.villages[p.v])).distance_to(G.flat(s.global_position))
			var stage: String = l.get("at", "store")
			if stage == "store":
				sec += G.flat(from).distance_to(G.flat(Freight.gate(G.folk.villages[p.v]))) / 1.2 + 15.0
			if stage == "side":
				sec += 20.0
			if stage in ["store", "shore"]:
				sec += Freight.TURN * 2.0 + way / Freight.ROW * 1.5 if boat else 40.0
			sec += 30.0
	else:
		if not p.held:
			sec += G.flat(G.vec(p.man if not (p.man as Array).is_empty() else p.shop)).distance_to(G.flat(G.vec(p.pos))) / WALK
		var c := G.vec(p.pos)
		for i in range(int(p.i), (p.way as Array).size()):
			var e: Array = p.way[i]
			sec += G.flat(c).distance_to(Vector2(e[0], e[2])) / (RAFT if int(e[3]) else pace(p))
			c = Vector3(e[0], e[1], e[2])
	var h := G.sky.hour()
	if h > 20.3 or h < 6.0:
		sec += fposmod(6.0 - h, 24.0) / 24.0 * Sky3D.DAY
	return maxi(1, ceili(sec / 60.0))


## Уходит судно или снимают лагерь, а заказ ещё в пути. Первый раз - предупредить, повторный приказ сразу следом - уйти. Пусто - можно.
func warn(s: Vehicle, camp: Squad = null) -> String:
	var worst := 0
	var sure := true
	var now := Time.get_ticks_msec()
	for p: Dictionary in list:
		if p.why != "":
			continue
		var mine: bool = s != null and p.to.k == "ship" and ship_of(p) == s or camp != null and p.to.k == "camp" and G.flat(camp_at(camp)).distance_to(G.flat(G.vec(p.to.at))) < 25.0
		if not mine:
			continue
		worst = maxi(worst, eta(p))
		var r := _r(p)
		sure = sure and now - int(r.get("sure", -100000)) < 25000
		r.sure = now
	if worst == 0 or sure:
		return G.folk.shops.bespoke.warn(s, camp)  # и заказ у мастера ещё не готов
	return Lang.t("Тюк ещё не привезли, осталось около %d мин. Уйдёшь - пропадёт. Всё равно уходишь - прикажи ещё раз") % worst


# --- руками


## Забрать самому, где бы тюк ни лежал.
func take(a: Acts, id: int) -> bool:
	var p := of(id)
	if p.is_empty() or p.why != "" or float(p.k) < 1.0:
		return false
	if p.get("common", false):
		G.say(Lang.t("Это куплено на казну, оно общее"), "bad")
		return false
	if not a.shoulder(_stack(p)):
		return false
	G.folk.freight.forget(id)
	_forget(p)
	G.say(Lang.t("Забрал сам, нести больше не будут"), "ok")
	return true


func say(p: Dictionary) -> String:
	var out := _name(p) + ": " + _what(p) + "\n"
	if p.why != "":
		return out + Lang.t("Заказ пропал: %s. Вернут в лавку") % p.why
	if p.st == "tie":
		return out + (Lang.t("Готовят к дороге: %d%%") if p.pack == "gun" else Lang.t("Увязывают: %d%%") % int(float(p.k) * 100.0) if float(p.k) > 0.0 else Lang.t("Ждёт, пока увяжут"))
	var no := _halt(p)
	if p.st == "road" and no != "":
		return out + Lang.t("Оставили здесь: %s. Потом понесут дальше") % no
	return out + (Lang.t("Везут на судно: %s, минут %d") % [p.to.name, eta(p)] if p.to.k == "ship" else Lang.t("Несут в лагерь, минут %d") % eta(p) if p.to.k == "camp" else Lang.t("Несут к дому, минут %d") % eta(p))


# --- вид


## Тюк, пока он стоит: у лавки, пока вяжут и ждёт, и на дороге, если его оставили.
func _view(p: Dictionary) -> void:
	var r := _r(p)
	var on: bool = p.st in ["tie", "undo"] and float(p.k) > 0.02 or p.st == "road" and not p.held
	if p.st == "ship":
		var l := G.folk.freight.lot_of(int(p.id))
		on = l.get("at", "") in ["store", "side"] and not l.get("held", false) and not l.has("sling")
		p.pos = l.pos if l.get("at", "") == "side" else p.shop
	var at := G.vec(p.pos)
	on = on and G.terrain.loaded(at) and at.distance_to(G.player.global_position) < 160.0
	var n: Variant = r.get("node")
	if not on:
		if is_instance_valid(n):
			(n as Node).queue_free()
		r.erase("node")
		return
	if not is_instance_valid(n):
		n = Bundle.new()
		(n as Bundle).p = p
		G.game.add_child(n)
		r.node = n
	(n as Bundle).place(at, float(p.k))


## Увязанный товар на земле: видно, чей он, что внутри и куда поедет.
class Bundle extends StaticBody3D:
	var p: Dictionary
	var _m := MeshInstance3D.new()
	var _box := CollisionShape3D.new()
	var _k := -1.0

	func _init() -> void:
		collision_layer = G.LAYER_BUILD
		collision_mask = 0
		_box.shape = BoxShape3D.new()
		add_child(_box)
		_m.material_override = G.mat("solid")
		Shade.cast(_m, true)
		add_child(_m)

	func place(at: Vector3, k: float) -> void:
		if absf(k - _k) < 0.02 and global_position.distance_to(at) < 0.05:
			return
		_k = k
		_m.mesh = Beach.mesh(Parcel.TARE[p.pack])
		var a := _m.mesh.get_aabb()
		var want := Parcel.dims(p)
		if p.pack == "gun":
			k = 1.0
		# Пока вяжут, кучка плоская и рыхлая, к концу - тугой тюк.
		var grow := Vector3(lerpf(0.72, 1.0, k), lerpf(0.30, 1.0, k), lerpf(0.72, 1.0, k)) * (want / a.size.max(Vector3.ONE * 0.05))
		_m.transform = Transform3D(Basis.from_scale(grow), -Vector3(a.get_center().x, a.position.y, a.get_center().z) * grow)
		(_box.shape as BoxShape3D).size = want * Vector3(1, lerpf(0.30, 1.0, k), 1)
		_box.position = Vector3(0, want.y * lerpf(0.30, 1.0, k) * 0.5, 0)
		global_transform = Transform3D(Basis(Vector3.UP, float(int(p.id) % 60) * 0.1), at)
		reset_physics_interpolation()

	func hail(a: Acts) -> void:
		a.label = G.folk.parcel.say(p)
		if p.why == "" and float(p.k) >= 1.0 and not p.get("common", false):
			a.list.append(Acts.act(Lang.t("Забрать самому"), Parcel.TARE[p.pack], "take", 0.7, func() -> void: G.folk.parcel.take(a, int(p.id))))


## Носильщик: взял у лавки, несёт на плече, тяжёлое тянет волоком, бочонок катит, через реку - на плоту. Донёс и пошёл домой.
class Porter extends Brain:
	var p: Dictionary
	var host: Parcel
	var free := false  # дело кончено: домой
	var _roll := 0.0
	var _rope: MeshInstance3D = null
	var _still := 0.0
	var _was := Vector3.ZERO

	func _init() -> void:
		polite = true
		walks = true

	func label(q: Person) -> String:
		if free:
			return Lang.t("%s, возвращается домой") % q.pname
		return Lang.t("%s, носильщик") % q.pname + "\n" + (host.say(p) if p.held else Lang.t("Идёт за твоим тюком"))

	func hurt(_q: Person, _who: Node3D) -> void:
		if not free:
			p.scare = G.sky.time + 0.04
			halt()

	## Опустить ношу, где стоит, и уйти.
	func halt() -> void:
		if free:
			return
		host._put_by(p)
		host._r(p).q = null
		free = true

	func drive(q: Person, dt: float) -> Array:
		bound = Vector3.INF
		if free or not p in host.list:
			free = true
			_drop(q)
			if not q._steps.is_empty():
				q._drop_steps()
			var v := Brain.to(q, G.vec(p.shop))
			if v.length() < 4.0 or not ghost and q.global_position.distance_to(q.home) < 14.0 or ghost and Rim.unseen(q.global_position):
				done = true
			q.state = "walk"
			bound = G.vec(p.shop)
			return [v.normalized(), 1.5]
		p.man = G.arr(q.global_position)
		if p.held:
			p.pos = p.man
		if not q._steps.is_empty():
			var go := q._follow(dt)
			_bear(q, 0.0)
			return [go, 1.5 if go != Vector3.ZERO and go != Vector3.INF else 0.0]
		var tare: String = Parcel.TARE[p.pack]
		if not p.held:
			var v := Brain.to(q, G.vec(p.pos))
			if v.length() > 1.3:
				q.state = "walk"
				bound = G.vec(p.pos)
				return [v.normalized(), 1.5]
			_do(q, {"go": G.vec(p.pos), "r": 1.6, "do": "lift", "t": 1.0, "face": G.vec(p.pos), "carry": "", "fn": func() -> void:
				p.held = true
				q._carry(tare)})
			return [Vector3.ZERO, 0.0]
		if int(p.i) >= (p.way as Array).size():
			_do(q, {"go": q.global_position, "r": 2.0, "do": "drop", "t": 0.9, "carry": tare, "fn": func() -> void:
				host._arrive(p)
				free = true})
			return [Vector3.ZERO, 0.0]
		var e: Array = p.way[int(p.i)]
		var to := Vector3(e[0], e[1], e[2])
		if int(e[3]):
			var on := q.global_position
			var by := Rafting.ride(on, to, 4)
			by.carry = tare
			_do(q, by)
			p.i = int(p.i) + 1
			return [Vector3.ZERO, 0.0]
		var v := Brain.to(q, to)
		if v.length() < (2.4 if int(p.i) == (p.way as Array).size() - 1 else 1.4):
			p.i = int(p.i) + 1
			return [Vector3.ZERO, 0.0]
		q.state = "walk"
		bound = to
		_stuck(q, to, dt)
		_bear(q, dt)
		return [v.normalized(), Parcel.pace(p)]

	func _do(q: Person, s: Dictionary) -> void:
		q._steps = [s]
		q._on = false
		q._left = 0.0

	## Упёрся во что-то и никто не видит: делает пару шагов дальше по дороге.
	func _stuck(q: Person, to: Vector3, dt: float) -> void:
		_still += dt
		if q.global_position.distance_to(_was) > 1.2:
			_was = q.global_position
			_still = 0.0
		if _still > 14.0 and not Brain.seen(q.global_position + Vector3(0, 1, 0)):
			var c := q.global_position.move_toward(to, 3.0)
			q.global_position = Vector3(c.x, G.world.top(c.x, c.z) + 0.1, c.z)
			q.reset_physics_interpolation()
			_still = 0.0

	## Как держит: лёгкое в руках, бочонок катит перед собой, остальное тянет за верёвку.
	func _bear(q: Person, dt: float) -> void:
		if not p.held:
			_drop(q)
			return
		var tare: String = Parcel.TARE[p.pack]
		q._carry(tare)
		if float(p.kg) <= Freight.HAND or p.pack == "gun":
			return  # пушку катит перед собой на её колёсах
		var a := q._load.mesh.get_aabb()
		var size := Cargo.size(tare)
		var c := a.get_center()
		if tare == "keg":
			_roll += dt * Parcel.DRAG / (size.x * 0.5)
			var b := Basis(Vector3.RIGHT, -_roll) * Basis(Vector3.BACK, PI * 0.5)
			q._load.transform = Transform3D(b, Vector3(0, size.x * 0.5, -0.95) - b * c)
			return
		q._load.transform = Transform3D(Basis.IDENTITY, Vector3(0, size.y * 0.5 + 0.02, 1.45) - c)
		if _rope == null:
			var s := Shaped.Soup.new()
			Props.bar(s, Vector3(0.10, 1.12, -0.12), Vector3(0, size.y * 0.55, 1.45 - size.z * 0.5), 0.016, 0.016, Shaped.ROPE)
			_rope = MeshInstance3D.new()
			_rope.mesh = Shaped.to_mesh(s)
			_rope.material_override = G.mat("solid")
			q.add_child(_rope)

	func _drop(q: Person) -> void:
		if _rope:
			_rope.queue_free()
			_rope = null
		q._carry("")


# --- запись


func save() -> Array:
	var out := []
	for p: Dictionary in list:
		var q := p.duplicate(true)
		if q.to.k == "ship" and ship_of(p):
			q.to.now = G.arr(ship_of(p).global_position)
		out.append(q)
	return out


func restore(a: Array) -> void:
	for p: Dictionary in list.duplicate():
		_forget(p)
	_ref.clear()
	list = a
	_last = -1.0
	for p: Dictionary in list:
		p.id = int(p.id)
		p.g = int(p.g)
		p.i = int(p.i)
		for q: Dictionary in p.load:
			q.n = int(q.get("n", 1))
