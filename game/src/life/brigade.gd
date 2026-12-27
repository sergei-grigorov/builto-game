class_name Brigade
extends RefCounted
## Пожар в деревне тушат люди. Кто увидел огонь - кричит, спящих будит крик и дым. Свободные взрослые бегут за вёдрами и встают цепочкой от
## воды к огню: полные вёдра передают вперёд, пустые назад. Мало людей или далеко вода - каждый носит свой кусок дороги, и огонь тушат хуже.
## Колодец не бездонный. Не отстоять - баграми растаскивают кровлю соседей у самого огня. Нет вёдер или воды - выносят добро, пока в дом можно
## войти. Дети и старики отходят. Из горящего дома выходят все. Острог при пожаре отпирает стражник, см. Blaze.

const EYE := 30.0  # с такого расстояния замечают огонь
const EAR := 48.0  # докуда слышен крик
const SMOKE := 5.0  # ближе этого к огню просыпаются от дыма
const FAR := 70.0  # дальше за водой не бегают
const MOST := 10  # больше в цепочку не встают
const STAND := 2.8  # ближе к огню не подходят
const REACH := 5.0  # докуда долетает вода из ведра
const HEAT := 1.7  # ближе этого уже жжёт
const WELL := 36  # вёдер в колодце
const DRIP := 30.0  # секунд, за которые в колодец натекает ведро
const LOSING := 20.0  # столько тушат, прежде чем браться за багры
const GAP := 2.6  # на столько огонь перекинется к соседу
const TEAR := 14  # больше кровли у соседей не снимают

var ops := {}  # деревня -> пожар
var _t := 0.0


func tick(dt: float) -> void:
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.5
	if ops.is_empty() and G.fires.burning.is_empty():
		return
	var by := {}
	for id: int in G.fires.burning:
		var p: Build.Piece = G.build.parts.get(id)
		if p == null or p.folk <= 0 or p.v != null or p.data.has("trek"):
			continue
		var v := G.folk.at(p.xf.origin, 90.0)
		if not v.is_empty():
			(by.get_or_add(v.id, []) as Array).append(p)
	for id: String in by:
		if not ops.has(id):
			var o := Op.new()
			o.v = G.folk.villages[id]
			ops[id] = o
	for id: String in ops.keys():
		if not G.folk._live.has(id):
			(ops[id] as Op).over = true
			ops.erase(id)
			continue
		_step(ops[id], by.get(id, []), 0.5)


func _step(o: Op, fires: Array, dt: float) -> void:
	o.fires = fires
	for p: Build.Piece in fires:
		if not o.known.has(p.id):
			o.known[p.id] = [p.item, p.xf, p.size, p.data.duplicate(true)]
			var i := Trial._plot(o.v, p.xf.origin)
			if i >= 0:
				o.plots[i] = true
	if fires.is_empty():
		o.calm += dt
		if o.calm > 5.0:
			_end(o)
		return
	o.calm = 0.0
	_rouse(o)
	if not o.seen:
		for q in G.folk.people:
			if is_instance_valid(q) and is_same(q.village, o.v) and not q.guest and _sees(o, q):
				_cry(o, q)
				break
		return
	o.t += dt
	o.look -= dt
	if o.look <= 0.0:
		o.look = 2.0
		_call(o)
		_plan(o)
		_hooks(o)


# --- увидели и подняли


static func _sees(o: Op, q: Person) -> bool:
	if q.dead or q.state == "sleep" or q._lying or not q.is_inside_tree():
		return false
	var a := q.global_position + Vector3(0, 1.5, 0)
	for p: Build.Piece in o.fires.slice(0, 6):
		var d := a.distance_to(p.xf.origin)
		if d < SMOKE:
			return true
		if d < EYE:
			var h := G.ray(a, p.xf.origin, G.LAYER_TERRAIN | G.LAYER_BUILD)
			if h.is_empty() or (h.position as Vector3).distance_to(p.xf.origin) < 1.5:
				return true
	return false


func _cry(o: Op, q: Person) -> void:
	o.seen = true
	o.crier = q.pname
	G.snd.say(q, "no", 4.0)
	if G.player.global_position.distance_to(q.global_position) < 70.0:
		G.say(Lang.t("%s: Пожар! Горим! Все сюда, с вёдрами!") % q.pname, "bad")
	for n in G.folk.people:
		if is_instance_valid(n) and is_same(n.village, o.v) and n.brain == null and n.state == "sleep" and n.global_position.distance_to(q.global_position) < EAR:
			_wake(n)


static func _wake(q: Person) -> void:
	q._drop_steps()
	q._get_up()
	q.state = "idle"
	q._t = 3.0


## Кто в горящем доме или у самого огня - выходит, кем бы он ни был.
func _rouse(o: Op) -> void:
	for q in G.folk.people:
		if not is_instance_valid(q) or q.dead or q.brain != null or q.guest or not is_same(q.village, o.v) or q.collision_layer == 0 and q.state != "sleep":
			continue
		var d := o.near(q.global_position)
		if d > 9.0:
			continue
		var g := o.room(q.global_position)
		if g.is_empty() and d > HEAT + 0.6:
			if q.state == "sleep" and d < SMOKE:
				_wake(q)
			continue
		_wake(q)
		q._way.clear()
		var b := Aside.new()
		b.o = o
		b.stay = not _grown(q)
		if not g.is_empty():
			b.trip = Trip.walk(Doorway.out(g, q.global_position))
			b.trip.pace = 2.6
		q.brain = b


static func _grown(q: Person) -> bool:
	return not q.kid and not Kin.is_old(q.village, q.index) and not Kin.grey(q.village, q.index)


static func _free(o: Op, q: Variant) -> bool:
	return is_instance_valid(q) and is_same((q as Person).village, o.v) and not (q as Person).guest and (q as Person).brain == null and Defend.able(q) and (q as Person).state != "sleep" and (q as Person).alarm.is_empty() and (q as Person).hp > 25.0


## Свободные взрослые - к делу, остальные - подальше.
func _call(o: Op) -> void:
	o.men = o.men.filter(func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Person).dead and (q as Person).brain is Hand)
	var c := o.center()
	var all := G.folk.people.filter(func(q: Variant) -> bool: return _free(o, q))
	all.sort_custom(func(a: Person, b: Person) -> bool: return a.global_position.distance_squared_to(c) < b.global_position.distance_squared_to(c))
	for q: Person in all:
		if q.global_position.distance_to(c) > EAR + 20.0:
			break
		if not _grown(q):
			if q.global_position.distance_to(c) < 20.0:
				var b := Aside.new()
				b.o = o
				b.stay = true
				_give(q, b)
			continue
		if o.men.size() >= MOST:
			break
		if o.water.is_empty() or pails(o.v) <= 0:
			var e := o.good()
			if e != null:
				var b := Save.new()
				b.o = o
				b.p = e
				o.taken[e.id] = true
				_give(q, b)
			continue
		var h := Hand.new()
		h.o = o
		if o.lent < mini(pails(o.v), MOST):
			o.lent += 1
			h.errand = o.shed(q.global_position)
			if h.errand == Vector3.INF:
				h.hands = "empty"
		_give(q, h)
		o.men.append(q)


static func _give(q: Person, b: Brain) -> void:
	q._drop_steps()
	q._get_up()
	q._way.clear()
	q.brain = b


## Вёдер в деревне: в каждом втором доме своё, и те, что лежат на складе.
static func pails(v: Dictionary) -> int:
	if v.has("pails"):
		return int(v.pails)
	return Market.have(v, "bucket") + (0 if v.get("wild", false) else ceili(G.folk.dwellings(v).size() * 0.5))


# --- вода


## Сколько вёдер осталось в этом колодце. Река и море не кончаются.
static func left(v: Dictionary, at: Vector3) -> int:
	var w: Array = (v.get("wells", {}) as Dictionary).get(_key(at), [])
	return WELL if w.is_empty() else mini(WELL, int(w[0]) + int((G.sky.time - float(w[1])) * Sky3D.DAY / DRIP))


static func _key(at: Vector3) -> String:
	return "%d %d" % [roundi(at.x), roundi(at.z)]


static func draw(v: Dictionary, at: Vector3) -> bool:
	var n := left(v, at)
	if n <= 0:
		return false
	(v.get_or_add("wells", {}) as Dictionary)[_key(at)] = [n - 1, snappedf(G.sky.time, 0.0001)]
	return true


## Ближняя к огню вода: {at - откуда черпают, foot - где стоят, well}. Пусто - далеко или нет.
static func _find(v: Dictionary, c: Vector3) -> Dictionary:
	var best := {}
	var bd := FAR
	for i in mini((v.done as Array).size(), (v.plots as Array).size()):
		if v.done[i] == "well":
			var at := G.vec(v.plots[i])
			var d := G.flat(at - c).length()
			if d < bd and left(v, at) > 0:
				bd = d
				var foot := at + ((c - at) * Vector3(1, 0, 1)).normalized() * 1.75
				foot.y = G.world.top(foot.x, foot.z)
				best = {"at": at + Vector3(0, 0.8, 0), "foot": Person.clear_spot(foot + Vector3(0, 0.05, 0), 1.6), "well": at}
	for k in 20:
		var w := Vector3(cos(k * TAU / 20.0), 0, sin(k * TAU / 20.0))
		var r := 4.0
		while r < bd:
			var p := c + w * r
			var y := G.world.top(p.x, p.z)
			if G.world.water_level(p.x, p.z) > y + 0.12:
				var foot := p - w * 1.0
				foot.y = G.world.top(foot.x, foot.z)
				if absf(foot.y - c.y) < 7.0:
					bd = r
					best = {"at": Vector3(p.x, y, p.z), "foot": foot}
				break
			r += 2.0
	return best


## Где берут воду, где стоит последний и по каким местам расставить остальных.
func _plan(o: Op) -> void:
	var c := o.center()
	if o.water.is_empty() or o.water.has("well") and left(o.v, o.water.well) <= 0:
		o.water = _find(o.v, c)
		o.spots.clear()
		if o.water.is_empty():
			for q: Person in o.men:
				q.brain.done = true  # черпать неоткуда: дальше выносят добро
			o.men.clear()
			return
	if o.men.is_empty():
		return
	var w: Vector3 = o.water.foot
	# Льют туда, где огонь ближе к воде, а прежде всего - где он подбирается к соседям.
	var best: Build.Piece = null
	var bs := INF
	for p: Build.Piece in o.fires:
		var s := G.flat(p.xf.origin - w).length() + maxf(0.0, p.xf.origin.y - c.y - 1.5) * 1.5 - (5.0 if o.threat.has(p.id) else 0.0)
		if s < bs:
			bs = s
			best = p
	o.front = best.xf.origin
	var end := _brink(o, best.xf.origin, w)
	if o.spots.size() == o.men.size() + 1 and G.flat(o.spots[-1] - end).length() < 1.5 and G.flat(o.spots[0] - w).length() < 0.5:
		return
	var all := Route.yards(o.v, w) + Route.yards(o.v, end) + Detour.near(w, end)
	var road := Route.around(w, end, all, false)
	road.insert(0, w)
	var long := 0.0
	for i in road.size() - 1:
		long += G.flat(road[i + 1] - road[i]).length()
	# Каждый встаёт туда, к чему он и так ближе.
	o.men.sort_custom(func(a: Person, b: Person) -> bool: return _along(road, a.global_position) < _along(road, b.global_position))
	o.spots.clear()
	var n := o.men.size()
	for i in n + 1:
		var p := _at(road, long * i / n)
		p.y = G.world.top(p.x, p.z) + 0.05
		o.spots.append(p if i in [0, n] else Person.clear_spot(p, 1.4))
	for i in n:
		((o.men[i] as Person).brain as Hand).i = i


## Ближнее к огню место со стороны воды, где ещё не жжёт.
static func _brink(o: Op, f: Vector3, w: Vector3) -> Vector3:
	var out := ((w - f) * Vector3(1, 0, 1)).normalized()
	for r: float in [STAND, 3.6, 4.4, 5.4]:
		for a: float in [0.0, 0.5, -0.5, 1.0, -1.0]:
			var p := f + out.rotated(Vector3.UP, a) * r
			p.y = G.world.top(p.x, p.z) + 0.05
			if o.near(p) > STAND - 0.4 and Person.fits(p):
				return p
	var p := f + out * 6.0
	p.y = G.world.top(p.x, p.z) + 0.05
	return p


static func _at(road: PackedVector3Array, d: float) -> Vector3:
	for i in road.size() - 1:
		var l := G.flat(road[i + 1] - road[i]).length()
		if d <= l:
			return road[i].lerp(road[i + 1], d / maxf(l, 0.01))
		d -= l
	return road[-1]


static func _along(road: PackedVector3Array, p: Vector3) -> float:
	var best := 0.0
	var bd := INF
	var sum := 0.0
	for i in road.size() - 1:
		var a := road[i] * Vector3(1, 0, 1)
		var b := road[i + 1] * Vector3(1, 0, 1)
		var q := Geometry3D.get_closest_point_to_segment(p * Vector3(1, 0, 1), a, b)
		var d := q.distance_squared_to(p * Vector3(1, 0, 1))
		if d < bd:
			bd = d
			best = sum + q.distance_to(a)
		sum += a.distance_to(b)
	return best


# --- багры


## Что у соседей так близко к огню, что вот-вот займётся: верх, кровля, застрехи.
func _hooks(o: Op) -> void:
	o.threat.clear()
	var list := {}
	for f: Build.Piece in o.fires:
		var i := Trial._plot(o.v, f.xf.origin)
		for id in G.build.structure.near(f.xf.origin, GAP + f.size.x * 0.3):
			var p: Build.Piece = G.build.parts.get(id)
			if p == null or p.folk <= 0 or p.v != null or G.fires.burning.has(id) or not Items.STUFF[p.stuff].burn:
				continue
			var k := Trial._plot(o.v, p.xf.origin)
			if k < 0 or k == i or o.plots.has(k):
				continue
			o.threat[f.id] = true
			if p.xf.origin.y > G.vec(o.v.plots[k]).y + 1.8:
				list[id] = p
	if o.t < LOSING or o.torn >= TEAR or list.is_empty() or o.fires.size() < 4:
		return
	var busy := G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).brain is Hook)
	var some := G.folk.people.filter(func(q: Variant) -> bool: return _free(o, q) and _grown(q) and not (q as Person).woman)
	while busy.size() < 2 and not list.is_empty():
		var q: Person = null
		if not some.is_empty():
			q = some.pop_back()
		elif o.men.size() > 3:
			q = o.men.pop_at(o.men.size() / 2)
			if (q.brain as Hand).hands != "" or (q.brain as Hand).errand != Vector3.INF:
				o.lent = maxi(0, o.lent - 1)
			o.spots.clear()
		if q == null:
			return
		var b := Hook.new()
		b.o = o
		b.list = list
		_give(q, b)
		busy.append(q)
		if not o.told_hooks:
			o.told_hooks = true
			G.say(Lang.t("%s: Не отстоим! Тащи багры, растаскивай крышу у соседей!") % q.pname, "bad")


# --- кончилось


func _end(o: Op) -> void:
	o.over = true
	ops.erase(o.v.id)
	var gone := 0
	for i: int in o.plots:
		if G.folk.stands(o.v, i):
			for id: int in o.known:
				var e: Array = o.known[id]
				if not G.build.parts.has(id) and Trial._plot(o.v, (e[1] as Transform3D).origin) == i:
					Outcry.lose(o.v, e, Jail.by(o.v, (e[1] as Transform3D).origin, 0.4), false)  # подгорело, но стоит: починят
		else:
			gone += 1
	for e: Array in o.saved:
		if G.folk.stands(o.v, int(e[2])):
			Outcry.lose(o.v, e[0], false, false)  # вынесенное вернут на место
	_carry_back(o)
	if o.seen and G.player.global_position.distance_to(o.v.p) < 90.0:
		G.say((Lang.t("%s: огонь потушили") if gone == 0 else Lang.t("%s: дом не отстояли, но дальше огонь не пустили")) % o.v.name, "ok" if gone == 0 else "bad")


## Вынесенное добро подбирают и несут в общую кучу: из неё потом и поставят на место.
func _carry_back(o: Op) -> void:
	var c: Variant = o.v.get("crew")
	if not is_instance_valid(c):
		return
	var men := G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and is_same((q as Person).village, o.v) and (q as Person).brain is Save and ((q as Person).brain as Save)._trip == null and ((q as Person).brain as Save)._st.is_empty())
	for i in mini(men.size(), o.saved.size()):
		var e: Array = o.saved[i]
		var b: Variant = e[1]
		if not is_instance_valid(b):
			continue
		var at: Vector3 = (b as LooseItem).global_position
		var home: Vector3 = (c as Crew).store()
		(men[i] as Person).brain = null
		(men[i] as Person).assign([{"go": at, "r": 1.2, "do": "lift", "t": 0.8, "face": at, "carry": "", "late": true, "fn": func() -> void:
			if is_instance_valid(b):
				(b as Node).queue_free()},
			{"go": home, "r": 1.6, "do": "drop", "t": 0.6, "face": home, "carry": "sack", "late": true, "fn": func() -> void:
				(c as Crew).pile += Crew.cost([e[0][0], null, e[0][2]])}])


# --- один пожар


class Op extends RefCounted:
	var v: Dictionary
	var fires: Array = []  # детали, что горят сейчас
	var known := {}  # всё, что горело: номер -> [вещь, место, размер, данные]
	var plots := {}  # какие постройки занялись
	var threat := {}  # какие очаги подобрались к соседям
	var seen := false
	var crier := ""
	var t := 0.0  # сколько тушат
	var calm := 0.0
	var look := 0.0
	var over := false
	var water := {}
	var front := Vector3.INF
	var spots: Array[Vector3] = []
	var men: Array = []
	var lent := 0  # сколько вёдер разобрали
	var thrown := 0
	var passed := 0  # сколько раз ведро перешло из рук в руки
	var hits := 0
	var torn := 0
	var told_hooks := false
	var taken := {}
	var saved: Array = []  # вынесенное: [деталь, вещь на земле, чья постройка]
	var _gates := {}
	var _muster := Vector3.INF

	func center() -> Vector3:
		if fires.is_empty():
			return front if front != Vector3.INF else v.fire
		var c := Vector3.ZERO
		for p: Build.Piece in fires:
			c += p.xf.origin
		c /= fires.size()
		c.y = G.world.top(c.x, c.z)
		return c

	## До ближнего огня, по земле. Что горит высоко над головой, жжёт меньше.
	func near(p: Vector3) -> float:
		var d := INF
		for f: Build.Piece in fires:
			var o := f.xf.origin - p
			d = minf(d, Vector2(o.x, o.z).length() + maxf(0.0, o.y - 2.6))
		return d

	func at(i: int) -> Hand:
		if i < 0 or i >= men.size() or not is_instance_valid(men[i]):
			return null
		return (men[i] as Person).brain as Hand

	## Горящий дом, в котором стоит p: его дверь. Пусто - не в доме.
	func room(p: Vector3) -> Dictionary:
		for d: Vector3 in G.folk.dwellings(v):
			if G.flat(d - p).length() > 6.5 or absf(d.y - p.y) > 2.4 or not plots.has(Trial._plot(v, d)):
				continue
			var g := gate(d)
			if not g.is_empty() and Doorway.inside(g, p):
				return g
		return {}

	func gate(d: Vector3) -> Dictionary:
		if not _gates.has(d):
			_gates[d] = Doorway.of(v, d + Vector3(0, 0.4, 0))
		return _gates[d]

	## Где взять ведро: порог ближнего дома, который не горит.
	func shed(from: Vector3) -> Vector3:
		var best := Vector3.INF
		var bd := 40.0
		for d: Vector3 in G.folk.dwellings(v):
			if plots.has(Trial._plot(v, d)) or G.flat(d - from).length() > bd:
				continue
			var g := gate(d)
			if not g.is_empty():
				bd = G.flat(d - from).length()
				best = (g.way as PackedVector3Array)[-1]
		return best

	## Место поодаль, куда отходят и куда складывают добро.
	func muster() -> Vector3:
		if _muster == Vector3.INF:
			var c := center()
			var bs := -INF
			for k in 12:
				var p := c + Vector3(cos(k * TAU / 12.0), 0, sin(k * TAU / 12.0)) * 14.0
				p.y = G.world.top(p.x, p.z) + 0.05
				if G.world.water_level(p.x, p.z) > p.y or absf(p.y - c.y) > 3.0 or not Person.fits(p):
					continue
				var s := minf(near(p), 14.0) - G.flat(p - (v.fire as Vector3)).length() * 0.15
				if s > bs:
					bs = s
					_muster = p
			if _muster == Vector3.INF:
				_muster = v.fire + Vector3(3, 0, 3)
		return _muster

	## Что ещё можно вынести: дом занялся, но войти и выйти успеют.
	func good() -> Build.Piece:
		for d: Vector3 in G.folk.dwellings(v):
			var i := Trial._plot(v, d)
			if not plots.has(i):
				continue
			var g := gate(d)
			if g.is_empty() or near((g.f as Transform3D).origin) < HEAT + 0.4 or fires.filter(func(f: Build.Piece) -> bool: return G.flat(f.xf.origin - d).length() < 6.0).size() > 10:
				continue
			for id in G.build.structure.near(d + Vector3(0, 0.8, 0), 3.6):
				var p: Build.Piece = G.build.parts.get(id)
				if p and p.folk > 0 and p.v == null and not taken.has(id) and not G.fires.burning.has(id) and (p.fix in ["chest", "table", "bench", "barrel"] or p.item in ["chair", "stool", "chest", "table"]) and Doorway.inside(g, p.xf.origin) and near(p.xf.origin) > HEAT + 0.6:
					return p
		return null


# --- люди


## Общее: идти к месту, а от огня пятиться.
class Fighter extends Brain:
	var o: Op

	func hurt(q: Person, who: Node3D) -> void:
		if who == G.player:
			Feud.add(q, 1)

	func options(_a: Acts, _q: Person) -> bool:
		return true

	func _go(q: Person, p: Vector3, sp: float) -> Array:
		task = ""
		var d := Brain.to(q, p)
		bound = p if d.length() > 6.0 else Vector3.INF
		q.state = "walk"
		return [d, sp]

	func _stop(q: Person, face: Vector3, dt: float) -> Array:
		var d := face - q.global_position
		if G.flat(d).length() > 0.2:
			q._yaw = lerp_angle(q._yaw, atan2(-d.x, -d.z), 1.0 - exp(-dt * 8.0))
		q.state = "work" if task != "" else "idle"
		return [Vector3.ZERO, 0.0]

	## Огонь подступил вплотную: отходит. Пусто - стоять можно.
	func _back(q: Person) -> Array:
		if o.near(q.global_position) > HEAT:
			return []
		var c := o.center()
		var away := ((q.global_position - c) * Vector3(1, 0, 1)).normalized()
		return _go(q, q.global_position + (away if away != Vector3.ZERO else Vector3.RIGHT) * 3.0, 3.6)


## Стоит в цепочке. i - который от воды.
class Hand extends Fighter:
	var i := 0
	var hands := ""  # full, empty или пусто
	var errand := Vector3.INF  # бежит за ведром
	var _k := 0.0
	var _late := 0.0

	func label(q: Person) -> String:
		return q.title() + "\n" + (Lang.t("Бежит за ведром") if errand != Vector3.INF else Lang.t("Тушит пожар"))

	func drive(q: Person, dt: float) -> Array:
		tool = {"full": "bucket_water", "empty": "bucket"}.get(hands, "")
		if o.over:
			done = true
			tool = ""
			q.tip = 0.0
			return [Vector3.ZERO, 0.0]
		var back := _back(q)
		if not back.is_empty():
			return back
		if errand != Vector3.INF:
			_late += dt
			if G.flat(errand - q.global_position).length() > 1.4 and _late < 25.0:
				return _go(q, errand, 3.8)
			_k += dt
			task = "lift"
			if _k > 0.8:
				_k = 0.0
				errand = Vector3.INF
				hands = "empty"
				G.snd.at("place_wood2", q.global_position, -8.0)
			return _stop(q, errand if errand != Vector3.INF else q.global_position, dt)
		if i + 1 >= o.spots.size():
			return _stop(q, o.center(), dt)  # места ещё не расписаны
		var a := o.spots[i]
		var b := o.spots[i + 1]
		var next := o.at(i + 1)
		if hands == "full":
			if G.flat(b - q.global_position).length() > 0.6:
				_k = 0.0
				return _go(q, b, 2.3)
			if next == null:
				_k += dt
				task = "quench"
				q.tip = smoothstep(0.45, 0.8, _k / 1.1)
				if _k > 1.1:
					_k = 0.0
					q.tip = 0.0
					_throw(q)
					hands = "empty"
				return _stop(q, o.front, dt)
			var him: Person = o.men[i + 1]
			if next.hands != "full" and next.errand == Vector3.INF and him.global_position.distance_to(q.global_position) < 1.9:
				_k += dt
				task = "lift"
				if _k > 0.35:
					_k = 0.0
					hands = next.hands
					next.hands = "full"
					next._k = 0.0
					o.passed += 1
					G.snd.at("splash1", q.global_position, -16.0)
			return _stop(q, him.global_position, dt)
		if i == 0 and hands == "empty":
			if G.flat(a - q.global_position).length() > 0.7:
				_k = 0.0
				return _go(q, a, 3.4)
			_k += dt
			task = "lift"
			if _k > 1.1:
				_k = 0.0
				if not o.water.has("well") or Brigade.draw(o.v, o.water.well):
					hands = "full"
					G.snd.at("splash1", q.global_position, -8.0)
				else:
					o.look = 0.0  # вычерпали до дна: искать другую воду
			return _stop(q, o.water.get("at", a), dt)
		if hands == "" and next != null and next.hands == "empty":
			# Своего нет, а у соседа освободилось.
			var him: Person = o.men[i + 1]
			if G.flat(b - q.global_position).length() > 0.7:
				return _go(q, b, 3.2)
			if him.global_position.distance_to(q.global_position) < 1.9:
				hands = "empty"
				next.hands = ""
				o.passed += 1
			return _stop(q, him.global_position, dt)
		if G.flat(a - q.global_position).length() > 0.6:
			return _go(q, a, 3.2)
		task = ""
		return _stop(q, (o.men[i - 1] as Person).global_position if i > 0 and o.at(i - 1) else o.front, dt)

	func _throw(q: Person) -> void:
		var best: Build.Piece = null
		var bd := REACH
		for f: Build.Piece in o.fires:
			var d := f.xf.origin - q.global_position
			var s := G.flat(d).length() + maxf(0.0, d.y - 2.0) * 0.6
			if s < bd:
				bd = s
				best = f
		var at := best.xf.origin if best else o.front
		o.thrown += 1
		var n := G.fires.splash(at)
		o.hits += n
		Fx.burst(at, Color("9fc4d4"), 20, 2.0, 0.06)
		G.snd.at("splash1", at, -3.0)
		if n > 0:
			G.snd.at("hiss", at)
			Fx.dust(at, 1.2, Color("e6e6e6"))


## Багром стаскивает кровлю у соседей: огню не за что зацепиться.
class Hook extends Fighter:
	var list := {}
	var p: Build.Piece = null
	var _spot := Vector3.INF
	var _k := 0.0
	var _late := 0.0

	func label(q: Person) -> String:
		return q.title() + "\n" + Lang.t("Растаскивает кровлю багром")

	func drive(q: Person, dt: float) -> Array:
		tool = Folk.arm(o.v, "spear")
		if o.over or o.torn >= TEAR:
			done = true
			return [Vector3.ZERO, 0.0]
		var back := _back(q)
		if not back.is_empty():
			_spot = Vector3.INF
			return back
		if p == null or not G.build.parts.has(p.id):
			p = null
			for id: int in list.keys():
				if not G.build.parts.has(id) or G.fires.burning.has(id):
					list.erase(id)
				elif p == null or (list[id] as Build.Piece).xf.origin.distance_squared_to(q.global_position) < p.xf.origin.distance_squared_to(q.global_position):
					p = list[id]
			if p == null:
				done = true
				return [Vector3.ZERO, 0.0]
			list.erase(p.id)
			_spot = Vector3.INF
			_late = 0.0
		if _spot == Vector3.INF:
			for k in 12:
				var s := p.xf.origin + Vector3(cos(k * TAU / 12.0), 0, sin(k * TAU / 12.0)) * 1.9
				s.y = G.world.top(s.x, s.z) + 0.05
				if o.near(s) > HEAT + 0.6 and Person.fits(s) and (_spot == Vector3.INF or s.distance_squared_to(q.global_position) < _spot.distance_squared_to(q.global_position)):
					_spot = s
			if _spot == Vector3.INF:
				p = null  # отсюда не подступиться
				return [Vector3.ZERO, 0.0]
		_late += dt
		if G.flat(_spot - q.global_position).length() > 0.8:
			if _late > 20.0:
				p = null
				return [Vector3.ZERO, 0.0]
			return _go(q, _spot, 3.4)
		_k += dt
		task = "haul"
		if _k > 2.4:
			_k = 0.0
			o.torn += 1
			Outcry.lose(o.v, [p.item, p.xf, p.size, p.data.duplicate(true)], false, false)  # после пожара положат снова
			G.build.spill(p)
			G.snd.at("crack", p.xf.origin)
			Fx.dust(p.xf.origin, 0.9, Color("b8a27a"))
			G.build.knock(p.id, ((q.global_position - p.xf.origin) * Vector3(1, 0, 1)).normalized() * 1.6)
			p = null
		return _stop(q, p.xf.origin if p else q.global_position, dt)


## Выносит добро: вошёл в дверь, взял, вышел, сложил поодаль.
class Save extends Fighter:
	var p: Build.Piece = null
	var _trip: Trip = null
	var _st := {}
	var _e := []
	var _i := -1
	var _late := 0.0

	func label(q: Person) -> String:
		return q.title() + "\n" + Lang.t("Выносит добро из огня")

	func drive(q: Person, dt: float) -> Array:
		if _trip:
			if not _trip.go(q, dt):
				return [Vector3.INF, 0.0]
			_trip = null
			q.velocity = Vector3.ZERO
			p = null
		if not _st.is_empty():
			q._carry("sack")
			_late += dt
			var m := o.muster() + Vector3((o.saved.size() % 4) * 0.9 - 1.3, 0, (o.saved.size() / 4) * 0.9)
			if G.flat(m - q.global_position).length() > 1.3 and _late < 25.0:
				return _go(q, m, 2.2)
			q._carry("")
			var b := G.loose.drop(_st, q.global_position + Vector3(-sin(q._yaw), 0.7, -cos(q._yaw)) * Vector3(0.8, 1, 0.8), Vector3(0, 0.3, 0))
			b.set_meta("own", true)
			o.saved.append([_e, b, _i])
			_st = {}
			_late = 0.0
			return [Vector3.ZERO, 0.0]
		if o.over:
			done = true
			return [Vector3.ZERO, 0.0]
		var back := _back(q)
		if not back.is_empty():
			return back
		if p == null or not G.build.parts.has(p.id) or G.fires.burning.has(p.id):
			p = o.good()
			if p == null:
				var m := o.muster()
				if G.flat(m - q.global_position).length() > 3.0:
					return _go(q, m, 3.0)
				return _stop(q, o.center(), dt)  # войти уже нельзя: остаётся смотреть
			o.taken[p.id] = true
		var g := {}
		for d: Vector3 in G.folk.dwellings(o.v):
			if G.flat(d - p.xf.origin).length() < 6.5 and Doorway.inside(o.gate(d), p.xf.origin):
				g = o.gate(d)
		if g.is_empty() or o.near((g.f as Transform3D).origin) < HEAT + 0.4:
			p = null
			return [Vector3.ZERO, 0.0]
		var foot: Vector3 = (g.way as PackedVector3Array)[-1]
		if G.flat(foot - q.global_position).length() > 1.2:
			return _go(q, foot, 3.8)
		var way := Doorway.back(g)
		var at := p.xf.origin
		way.append(Vector3(at.x, way[-1].y, at.z).lerp(way[-1], 0.35))
		_trip = Trip.work(way, [{"t": 0.7, "face": at, "fn": _take}])
		_trip.pace = 2.6
		_trip.task = "lift"
		_trip.haul = "sack"
		return [Vector3.INF, 0.0]

	func _take() -> void:
		if p == null or not G.build.parts.has(p.id) or G.fires.burning.has(p.id):
			return
		_i = Trial._plot(o.v, p.xf.origin)
		_e = [p.item, p.xf, p.size, p.data.duplicate(true)]
		_st = G.build.stack_of(p)
		G.build.lifting = true
		G.build.remove(p.id)
		G.build.lifting = false


## Выходит из огня. stay - ребёнок или старик: стоит поодаль, пока не потушат. Взрослый, выйдя, берётся за дело.
class Aside extends Fighter:
	var trip: Trip = null
	var stay := false

	func label(q: Person) -> String:
		return q.title() + ("\n" + Lang.t("Отошёл от пожара") if stay else "")

	func drive(q: Person, dt: float) -> Array:
		if trip:
			if not trip.go(q, dt):
				return [Vector3.INF, 0.0]
			trip = null
			q.velocity = Vector3.ZERO
		if o.over or not stay and o.near(q.global_position) > STAND:
			done = true
			return [Vector3.ZERO, 0.0]
		var m := o.muster() + Vector3(cos(q.index * 1.7), 0, sin(q.index * 1.7)) * (1.6 + q.index % 3 * 0.5)
		if G.flat(m - q.global_position).length() > 1.2:
			return _go(q, m, 3.6)
		return _stop(q, o.center(), dt)
