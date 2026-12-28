class_name Brigade
extends RefCounted
## Пожар в деревне тушат люди. Кто увидел огонь - кричит, спящих будит крик и дым. Свободные взрослые бегут за вёдрами и встают цепочкой от
## воды к огню: полные вёдра передают вперёд, пустые назад. Мало людей или далеко вода - каждый носит свой кусок дороги, и огонь тушат хуже.
## Колодец не бездонный. Не отстоять - баграми растаскивают кровлю соседей у самого огня. Нет вёдер или воды - выносят добро, пока в дом можно
## войти. Дети и старики отходят. Из горящего дома выходят все. Острог при пожаре отпирает стражник, см. Blaze.

const EYE := 30.0  # с такого расстояния замечают огонь
const EAR := 48.0  # докуда слышен крик
const SMOKE := 5.0  # ближе этого к огню просыпаются от дыма
const PLUME := 5  # горит столько - дым над крышей видно и из-за домов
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
const ENTER := 6  # пока в доме горит не больше этого, за добром ещё входят
const FLEE := 9  # разгорелось сильнее - бросают всё и выходят

var ops := {}  # деревня -> пожар
var _heap: Array = []  # вынесенное из огня лежит на земле: [деревня, вещь, чем отдать, кто взялся]
var _t := 0.0


var _jobs: Array[Callable] = []  # что осталось сделать в этот обход, по порядку
var _of: Dictionary = {}  # горящая деталь -> деревня, "" - ничья


## Обход пожаров - раз в полсекунды, но по кусочку за кадр: в городе горит до сорока деталей, вокруг каждой сотня соседей, а людей под сотню.
func tick(dt: float) -> void:
	_t -= dt
	if not _jobs.is_empty():
		var until := Time.get_ticks_usec() + G.us(5000)
		while not _jobs.is_empty():
			(_jobs.pop_front() as Callable).call()
			if Time.get_ticks_usec() > until:
				return
		return
	if _t > 0.0:
		return
	var gone := 0.5 - _t  # на медленном телефоне обход длится дольше, а огонь ждать не станет
	_t = 0.5
	for e: Array in _heap:
		_jobs.append(_tidy.bind(e))
	if ops.is_empty() and G.fires.burning.is_empty():
		_of.clear()
		return
	var by := {}
	for id: int in G.fires.burning:
		var p: Build.Piece = G.build.parts.get(id)
		if p == null or p.folk <= 0 or p.v != null or p.data.has("trek"):
			continue
		if not _of.has(id):
			_of[id] = str(G.folk.at(p.xf.origin, 90.0).get("id", ""))
		if _of[id] != "":
			(by.get_or_add(_of[id], []) as Array).append(p)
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
		_jobs.append(_step.bind(ops[id], by.get(id, []), gone))


## Эти дела - прежде остальных.
func _first(list: Array[Callable]) -> void:
	list.append_array(_jobs)
	_jobs = list


func _step(o: Op, fires: Array, dt: float) -> void:
	if o.over:
		return
	o.burn(fires)
	var next: Array[Callable] = []
	for p: Build.Piece in fires:
		var i := o.plot(p)
		if i >= 0 and not o.plots.has(i):
			o.plots[i] = {}
			var ids := G.build.structure.near(G.vec(o.v.plots[i]) + Vector3(0, 1.5, 0), 7.0)
			for from in range(0, ids.size(), 24):
				next.append(_note.bind(o, i, ids.slice(from, from + 24)))
	if fires.is_empty():
		o.calm += dt
		if o.calm > 5.0:
			_end(o)
		_first(next)
		return
	o.calm = 0.0
	var all := G.folk.people
	for from in range(0, all.size(), 12):
		next.append(_rouse.bind(o, all.slice(from, from + 12)))
	if not o.seen:
		for from in range(0, all.size(), 6):
			next.append(_spot_fire.bind(o, all.slice(from, from + 6)))
		_first(next)
		return
	o.t += dt
	o.look -= dt
	if o.look <= 0.0:
		o.look = 2.0
		next.append_array([_water.bind(o), _call.bind(o), _plan.bind(o), _hooks.bind(o)] as Array[Callable])
	_first(next)


func _spot_fire(o: Op, some: Array) -> void:
	if o.seen or o.over:
		return
	for q: Variant in some:
		if is_instance_valid(q) and is_same((q as Person).village, o.v) and not (q as Person).guest and _sees(o, q):
			_cry(o, q)
			return


## Запомнить, из чего сложено то, что занялось. Детали прогорают не раньше чем через четверть минуты: успеваем.
func _note(o: Op, i: int, ids: PackedInt32Array) -> void:
	(o.plots[i] as Dictionary).merge(_parts(o.v, i, ids))


## Из чего сложена эта постройка: номер -> [вещь, место, размер, данные].
static func parts(v: Dictionary, i: int) -> Dictionary:
	return _parts(v, i, G.build.structure.near(G.vec(v.plots[i]) + Vector3(0, 1.5, 0), 7.0))


static func _parts(v: Dictionary, i: int, ids: PackedInt32Array) -> Dictionary:
	var out := {}
	for id in ids:
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.folk > 0 and p.v == null and Trial._plot(v, p.xf.origin) == i:
			var d := p.data.duplicate(true)
			if d.has("soot"):
				d.erase("soot")  # новое ставят чистым
				d.erase("paint")
			out[id] = [p.item, p.xf, p.size, d]
	return out


# --- увидели и подняли


static func _sees(o: Op, q: Person) -> bool:
	if q.dead or q.state == "sleep" or q._lying or not q.is_inside_tree():
		return false
	var a := q.global_position + Vector3(0, 1.5, 0)
	if o.fires.size() >= PLUME and G.flat(o.center() - a).length() < (EYE if o.fires.size() < PLUME * 3 else EYE * 2.0) and not Chase.roofed(q.global_position):
		return true
	for k in mini(6, o.fires.size()):
		var p: Build.Piece = o.fires[(k * 7 + o.fires.size() / 2) % o.fires.size()]  # не только те, что занялись первыми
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
func _rouse(o: Op, some: Array) -> void:
	if o.over or o.fires.is_empty():
		return
	for q: Variant in some:
		if not is_instance_valid(q) or q.dead or q.brain != null and not q.brain is Trespass.Host or q.guest or not is_same(q.village, o.v) or q.collision_layer == 0 and q.state != "sleep":
			continue
		var d := o.near(q.global_position)
		if d > 9.0:
			continue
		var g: Dictionary = o.room(q.global_position)
		if g.is_empty() and d > HEAT + 0.6:
			if q.state == "sleep" and d < SMOKE:
				_wake(q)
			continue
		var b := Aside.new()
		b.o = o
		b.stay = not _grown(q)
		_give(q, b)
		if b.leave:
			b.leave.pace = 3.0


static func _grown(q: Person) -> bool:
	return not q.kid and not Kin.is_old(q.village, q.index) and not Kin.grey(q.village, q.index)


static func _free(o: Op, q: Variant) -> bool:
	return is_instance_valid(q) and is_same((q as Person).village, o.v) and not (q as Person).guest and (q as Person).brain == null and Defend.able(q) and (q as Person).state != "sleep" and (q as Person).alarm.is_empty() and (q as Person).hp > 25.0


## Свободные взрослые - к делу, остальные - подальше. Кто побежал за ведром, в цепочку встаёт, когда вернётся: его места никто не ждёт.
func _call(o: Op) -> void:
	if o.over or o.fires.is_empty():
		return
	var have := pails(o.v)
	var on := func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Person).dead and (q as Person).brain is Hand
	var all_hands := (o.men + o.going).filter(on)
	o.men = o.men.filter(on)
	for q: Person in all_hands:
		if not q in o.men and (q.brain as Hand).errand == Vector3.INF:
			o.men.append(q)
	o.going = all_hands.filter(func(q: Person) -> bool: return not q in o.men)
	o.lent = all_hands.filter(func(q: Person) -> bool: return (q.brain as Hand).hands != "" or (q.brain as Hand).errand != Vector3.INF).size()
	var wet := not o.water.is_empty() and have > 0
	var out := G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and is_same((q as Person).village, o.v) and (q as Person).brain is Save).size()
	var most := mini(MOST, have * 2 + 2)  # одно ведро на восьмерых быстрее не ходит
	var c := o.center()
	var all := G.folk.people.filter(func(q: Variant) -> bool: return _free(o, q))
	all.sort_custom(func(a: Person, b: Person) -> bool: return a.global_position.distance_squared_to(c) < b.global_position.distance_squared_to(c))
	o.muster_ = {"wet": wet, "out": out, "most": most, "c": c, "pails": have}
	var next: Array[Callable] = []
	for q: Person in all:
		if q.global_position.distance_to(c) > EAR + 20.0:
			break
		next.append(_enlist.bind(o, q))
	_first(next)


## Одному свободному - дело.
func _enlist(o: Op, who: Variant) -> void:
	if o.over or not _free(o, who):
		return
	var m := o.muster_
	var c: Vector3 = m.c
	var wet: bool = m.wet and not o.water.is_empty()
	var most: int = m.most
	for q: Person in [who as Person]:
		if not _grown(q):
			if q.global_position.distance_to(c) < 20.0:
				var b := Aside.new()
				b.o = o
				b.stay = true
				_give(q, b)
			continue
		var n := o.men.size() + o.going.size()
		if not wet or n >= 3 and int(m.out) < 2 or n >= most:
			# Трое уже у воды: двое тем временем выносят добро. Без воды или вёдер выносят все.
			var e := o.good()
			if e != null:
				var b := Save.new()
				b.o = o
				b.p = e
				o.taken[e.id] = true
				m.out = int(m.out) + 1
				_give(q, b)
				continue
		if not wet or n >= most:
			continue
		var h := Hand.new()
		h.o = o
		if o.lent < mini(int(o.muster_.pails), MOST):
			h.errand = o.shed(q.global_position)
			if h.errand != Vector3.INF:
				o.lent += 1
		_give(q, h)
		(o.men if h.errand == Vector3.INF else o.going).append(q)


static func _give(q: Person, b: Fighter) -> void:
	_wake(q)
	q._way.clear()
	var g := b.o.house(q.global_position)
	if not g.is_empty():
		b.leave = Trip.walk(Doorway.out(g, q.global_position))
		b.leave.pace = 2.4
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


## Ближний к огню колодец: {at - откуда черпают, foot - где стоят, well}. Пусто - далеко или нет.
static func _well(o: Op, c: Vector3) -> Dictionary:
	var v := o.v
	var best := {}
	var bd := FAR
	for i in mini((v.done as Array).size(), (v.plots as Array).size()):
		if v.done[i] == "well":
			var at := G.vec(v.plots[i])
			var d := G.flat(at - c).length()
			if d < bd and left(v, at) > 3 and not o.dry(at):
				bd = d
				best = {"at": at + Vector3(0, 0.8, 0), "well": at, "far": d}
	if not best.is_empty():
		var at: Vector3 = best.well
		var foot := at + ((c - at) * Vector3(1, 0, 1)).normalized() * 1.75
		foot.y = G.world.top(foot.x, foot.z)
		best.foot = Person.clear_spot(foot + Vector3(0, 0.05, 0), 1.6)
	return best


## Берег или яма с водой ближе bd. Это сотни проб рельефа, их считает рабочий поток.
static func _shore(w: BuiltoWorld, c: Vector3, closed: Array, bd: float) -> Dictionary:
	var best := {}
	for k in 20:
		var way := Vector3(cos(k * TAU / 20.0), 0, sin(k * TAU / 20.0))
		var r := 4.0
		while r < bd:
			var p := c + way * r
			var y := w.top(p.x, p.z)
			if w.water_level(p.x, p.z) > y + 0.12:
				var foot := p - way * 1.0
				foot.y = w.top(foot.x, foot.z)
				if absf(foot.y - c.y) < 7.0 and not closed.any(func(b: Vector3) -> bool: return G.flat(b - p).length() < 3.0):
					bd = r
					best = {"at": Vector3(p.x, y, p.z), "foot": foot}
				break
			r += 2.0
	return best


## Откуда брать воду. Колодец вычерпали или к нему не подойти - ищут другую.
func _water(o: Op) -> void:
	if o.over or o.finding or not o.water.is_empty() and not (o.water.has("well") and left(o.v, o.water.well) <= 0):
		return
	var c := o.center()
	var well := _well(o, c)
	var closed := o.closed.duplicate()
	var w := G.world
	o.finding = true
	G.job(func() -> void:
		var got := _shore(w, c, closed, float(well.get("far", FAR)))
		(func() -> void:
			o.finding = false
			if G.world == w and not o.over:
				_watered(o, got if not got.is_empty() else well)).call_deferred(), false, c, false)


func _watered(o: Op, found: Dictionary) -> void:
	o.water = found
	o.spots.clear()
	if not found.is_empty():
		o.look = 0.0  # к делу сразу, а не через обход
		return
	for q: Person in (o.men + o.going).filter(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).brain is Hand):
		(q.brain as Hand).quit = true  # черпать неоткуда: ведро на место, а сам выносит добро
	o.men.clear()
	o.going.clear()


## Где стоит последний и по каким местам расставить остальных.
func _plan(o: Op) -> void:
	if o.over or o.water.is_empty() or o.men.is_empty() or o.fires.is_empty():
		return
	var w: Vector3 = o.water.foot
	if o.end != Vector3.INF and o.near(o.end) > HEAT + 0.3 and o.cast(o.end) < REACH - 0.4 and (o.guards or o.threat.is_empty()):
		_line_up(o)
		return
	# Откуда льют: где огонь ближе к воде, а прежде всего - где он подбирается к соседям. Пока там горит и стоять можно, цепочку не двигают.
	o.guards = not o.threat.is_empty()
	var c := o.center()
	var list := o.fires.map(func(p: Build.Piece) -> Array: return [G.flat(p.xf.origin - w).length() + maxf(0.0, p.xf.origin.y - c.y - 1.5) * 1.5 - (5.0 if o.threat.has(p.id) else 0.0), p])
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_first([_approach.bind(o, list.slice(0, 8), 0, w)] as Array[Callable])


## Можно ли подступиться к очагу номер k из этих. Нельзя - следующим делом следующий.
func _approach(o: Op, list: Array, k: int, w: Vector3) -> void:
	if o.over:
		return
	if k >= list.size():
		# Вплотную не подступиться: стоят поодаль и ждут, пока прогорит.
		o.front = (list[0][1] as Build.Piece).xf.origin
		o.end = o.front + ((w - o.front) * Vector3(1, 0, 1)).normalized() * 6.0
		o.end.y = G.world.top(o.end.x, o.end.z) + 0.05
		_first([_line_up.bind(o)] as Array[Callable])
		return
	var f := (list[k][1] as Build.Piece).xf.origin
	var p := _brink(o, f, w)
	if p != Vector3.INF:
		o.front = f
		o.end = p
		_first([_line_up.bind(o)] as Array[Callable])
	else:
		_first([_approach.bind(o, list, k + 1, w)] as Array[Callable])


## Расписать места от воды до огня.
func _line_up(o: Op) -> void:
	if o.over or o.water.is_empty() or o.end == Vector3.INF:
		return
	o.men = o.men.filter(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).brain is Hand)
	if o.men.is_empty():
		return
	var w: Vector3 = o.water.foot
	var end := o.end
	if o.spots.size() == o.men.size() + 1 and o.spots[-1] == end and o.row == o.men:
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
	o.row = o.men.duplicate()
	var n := o.men.size()
	for i in n:
		((o.men[i] as Person).brain as Hand).i = i
	var made: Array[Vector3] = []
	var next: Array[Callable] = []
	for i in n + 1:
		next.append(func() -> void:
			var p := _at(road, long * i / n)
			p.y = G.world.top(p.x, p.z) + 0.05
			made.append(p if i in [0, n] else Person.clear_spot(_cool(p), 1.4)))
	next.append(func() -> void:
		if not o.over and o.men == o.row:
			o.spots = made)
	_first(next)


## У костра на площади не стоят: место отодвигают от него.
static func _cool(p: Vector3) -> Vector3:
	var f := G.fires.near_lit(p, 2.0)
	if f == null:
		return p
	var d := (p - f.global_position) * Vector3(1, 0, 1)
	var o := f.global_position + (d.normalized() if d.length() > 0.05 else Vector3.RIGHT) * 2.3
	o.y = G.world.top(o.x, o.z) + 0.05
	return o


## Место у огня снаружи дома, где ещё не жжёт: сперва со стороны воды, потом кругом. INF - нет такого.
static func _brink(o: Op, f: Vector3, w: Vector3) -> Vector3:
	var out := ((w - f) * Vector3(1, 0, 1)).normalized()
	var walls := Route.yards(o.v, f)
	for r: float in [STAND, 3.6, 4.4]:
		for a: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.3, -2.3, PI]:
			var p := f + out.rotated(Vector3.UP, a) * r
			p.y = G.world.top(p.x, p.z) + 0.05
			if o.near(p) < STAND - 0.4 or o.cast(p) > REACH - 0.6 or walls.any(func(e: Array) -> bool: return Route.gap(e, p) < 0.1) or o.bad.any(func(b: Vector3) -> bool: return G.flat(b - p).length() < 1.5):
				continue
			if G.world.water_level(p.x, p.z) < p.y + 0.4 and Person.fits(p):
				return p
	return Vector3.INF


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
	if o.over:
		return
	var threat := {}
	var list := {}
	var next: Array[Callable] = []
	for f: Build.Piece in o.fires:
		next.append(_beside.bind(o, f, threat, list))
	next.append(_tear.bind(o, threat, list))
	_first(next)


## Что рядом с этим очагом ещё не горит, а вот-вот займётся.
func _beside(o: Op, f: Build.Piece, threat: Dictionary, list: Dictionary) -> void:
	var i := o.plot(f)
	for id in G.build.structure.near(f.xf.origin, GAP + f.size.x * 0.3):
		if list.has(id):
			threat[f.id] = true
			continue
		var p: Build.Piece = G.build.parts.get(id)
		if p == null or p.folk <= 0 or p.v != null or G.fires.burning.has(id) or not Items.STUFF[p.stuff].burn:
			continue
		var k := o.plot(p)
		if k < 0 or k == i or o.plots.has(k):
			continue
		threat[f.id] = true
		if p.xf.origin.y > G.vec(o.v.plots[k]).y + 1.8:
			list[id] = p


func _tear(o: Op, threat: Dictionary, list: Dictionary) -> void:
	if o.over:
		return
	o.threat = threat
	if o.t < LOSING or o.torn >= TEAR or list.is_empty() or o.fires.size() < 4:
		return
	var busy := G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).brain is Hook)
	var some := G.folk.people.filter(func(q: Variant) -> bool: return _free(o, q) and _grown(q))
	some.sort_custom(func(a: Person, b: Person) -> bool: return a.woman and not b.woman)  # берут с конца: сперва мужчины
	while busy.size() < 2 and not list.is_empty():
		var q: Person = null
		if not some.is_empty():
			q = some.pop_back()
		elif o.men.size() > 2:
			var spare := o.men.filter(func(m: Person) -> bool: return (m.brain as Hand).hands == "")
			if spare.is_empty():
				return
			q = spare[spare.size() / 2]
			o.men.erase(q)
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
		var had: Dictionary = o.plots[i]
		var rest := had.keys().filter(func(id: int) -> bool: return G.build.parts.has(id)).size()
		if rest < had.size() * 0.5:
			gone += 1
			if o.v.done[i] in ["house", "rich"]:
				# Жить негде: развалины разберут, а дом поставят заново.
				(o.v.get_or_add("whole", {}) as Dictionary)[str(i)] = maxi(int(o.v.whole.get(str(i), 0)), 6)
				G.folk._ruins(o.v, i)
				continue
		for id: int in had:
			if not G.build.parts.has(id):
				Outcry.lose(o.v, had[id], Jail.by(o.v, (had[id][1] as Transform3D).origin, 0.4), false)  # подгорело или рухнуло: починят
	for e: Array in o.saved:
		_owed(o, e)
	if o.seen and G.player.global_position.distance_to(o.v.p) < 90.0:
		G.say((Lang.t("%s: огонь потушили") if gone == 0 else Lang.t("%s: дом не отстояли, но дальше огонь не пустили") if gone == 1 else Lang.t("%s: пожар кончился, но сгорел не один дом")) % o.v.name, "ok" if gone == 0 else "bad")


## Вынесенное вернут на место, а пока его надо подобрать.
func _owed(o: Op, e: Array) -> void:
	if not (o.v.get("lost", {}) as Dictionary).has(str(e[2])):
		Outcry.lose(o.v, e[0], false, false)
	_heap.append([o.v, e[1], e[0], null])


## Вынесенное добро подбирают и несут в общую кучу: из неё потом и поставят на место.
func _tidy(one: Array) -> void:
	for e: Array in [one]:
		var v: Dictionary = e[0]
		var b: Variant = e[1]
		var c: Variant = v.get("crew")
		if not is_instance_valid(b):
			_heap.erase(e)  # унесли, или место уже далеко
			continue
		if not is_instance_valid(c) or ops.has(v.id) or is_instance_valid(e[3]) and not (e[3] as Person)._steps.is_empty():
			continue
		var at := (b as LooseItem).global_position
		var best: Person = null
		for q in G.folk.people:
			if is_instance_valid(q) and is_same(q.village, v) and not q.guest and q.brain == null and q._steps.is_empty() and q.state != "sleep" and _grown(q) and Defend.able(q) and q.alarm.is_empty() and (best == null or q.global_position.distance_squared_to(at) < best.global_position.distance_squared_to(at)):
				best = q
		if best == null or best.global_position.distance_to(at) > 60.0:
			continue
		e[3] = best
		var home: Vector3 = (c as Crew).store()
		var part: Array = e[2]
		var bag := (b as Node).get_instance_id()
		var crew := (c as Node).get_instance_id()
		best.assign([{"go": at, "r": 1.2, "do": "lift", "t": 0.8, "face": at, "carry": "", "late": true, "fn": func() -> void:
			if is_instance_id_valid(bag):
				(instance_from_id(bag) as Node).queue_free()},
			{"go": home, "r": 1.6, "do": "drop", "t": 0.6, "face": home, "carry": "sack", "late": true, "fn": func() -> void:
				if is_instance_id_valid(crew):
					(instance_from_id(crew) as Crew).pile += Crew.cost([part[0], null, part[2]])}])


# --- один пожар


class Op extends RefCounted:
	var v: Dictionary
	var fires: Array = []  # детали, что горят сейчас
	var plots := {}  # какие постройки занялись -> из чего они были сложены, см. parts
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
	var end := Vector3.INF  # откуда льют
	var guards := false  # льют там, где огонь у самых соседей
	var bad: Array[Vector3] = []  # сюда не подойти
	var closed: Array[Vector3] = []  # вода, к которой не подойти
	var men: Array = []
	var row: Array = []  # кто как стоял, когда расписали места: сменился человек - расписывают заново
	var going: Array = []  # бегут за вёдрами
	var lent := 0  # сколько вёдер разобрали
	var thrown := 0
	var passed := 0  # сколько раз ведро перешло из рук в руки
	var hits := 0
	var miss := 0  # сколько вёдер подряд впустую
	var torn := 0
	var told_hooks := false
	var taken := {}
	var saved: Array = []  # вынесенное: [деталь, вещь на земле, чья постройка]
	var _gates := {}
	var _muster := Vector3.INF

	var finding := false  # воду ищет рабочий поток
	var muster_ := {}  # кому сколько дел в этот обход, см. _call
	var _pts := PackedVector3Array()  # где горит
	var _where := {}  # деталь -> на каком она участке
	var _homes: Array = []  # [где живут, участок]
	var _homes_t := -1e9

	func burn(list: Array) -> void:
		fires = list
		_pts.clear()
		for p: Build.Piece in list:
			_pts.append(p.xf.origin)

	## Участок детали. Деталь с места не сходит, спрашиваем один раз.
	func plot(p: Build.Piece) -> int:
		if not _where.has(p.id):
			_where[p.id] = Trial._plot(v, p.xf.origin)
		return _where[p.id]

	## Где в деревне живут, вместе с участком. Меняется это не чаще, чем строят дома.
	func homes() -> Array:
		var now := Time.get_ticks_msec() * 0.001
		if now - _homes_t > 5.0:
			_homes_t = now
			_homes = G.folk.dwellings(v).map(func(d: Vector3) -> Array: return [d, Trial._plot(v, d)])
		return _homes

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
		for at_ in _pts:
			var o := at_ - p
			d = minf(d, Vector2(o.x, o.z).length() + maxf(0.0, o.y - 2.6))
		return d

	## Сколько до ближнего огня лететь воде: вверх труднее.
	func cast(p: Vector3) -> float:
		var d := INF
		for at_ in _pts:
			var o := at_ - p
			d = minf(d, Vector2(o.x, o.z).length() + maxf(0.0, o.y - 2.0) * 0.6)
		return d

	static func reach(f: Build.Piece, p: Vector3) -> float:
		var d := f.xf.origin - p
		return Vector2(d.x, d.z).length() + maxf(0.0, d.y - 2.0) * 0.6

	func dry(p: Vector3) -> bool:
		return closed.any(func(b: Vector3) -> bool: return G.flat(b - p).length() < 3.0)

	func at(i: int) -> Hand:
		if i < 0 or i >= men.size() or not is_instance_valid(men[i]):
			return null
		return (men[i] as Person).brain as Hand

	## Горящий дом, в котором стоит p: его дверь. Пусто - не в доме.
	func room(p: Vector3) -> Dictionary:
		return house(p, true)

	func house(p: Vector3, burns := false) -> Dictionary:
		for h: Array in homes():
			var d: Vector3 = h[0]
			if G.flat(d - p).length() > 6.5 or absf(d.y - p.y) > 2.4 or burns and not plots.has(h[1]):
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
		for h: Array in homes():
			var d: Vector3 = h[0]
			if G.flat(d - from).length() > bd or plots.has(h[1]):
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

	## Сколько всего горит в доме, что стоит в d.
	func heat(d: Vector3) -> int:
		return fires.filter(func(f: Build.Piece) -> bool: return G.flat(f.xf.origin - d).length() < 6.0).size()

	## Что ещё можно вынести: дом занялся, но войти и выйти успеют.
	func good() -> Build.Piece:
		for h: Array in homes():
			var d: Vector3 = h[0]
			if not plots.has(h[1]):
				continue
			var g := gate(d)
			if g.is_empty() or near((g.f as Transform3D).origin) < HEAT + 0.4 or heat(d) > ENTER:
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
	var leave: Trip = null  # выходит из дома
	var stuck := 0.0  # сколько секунд не приближается к месту
	var _aim := Vector3.INF
	var _near := INF

	func hurt(q: Person, who: Node3D) -> void:
		if who == G.player:
			Feud.add(q, 1)

	## Из дома - через дверь, а потом уже к делу.
	func drive(q: Person, dt: float) -> Array:
		if leave:
			if not leave.go(q, dt):
				return [Vector3.INF, 0.0]
			leave = null
			q.velocity = Vector3.ZERO
		return _act(q, dt)

	func _act(_q: Person, _dt: float) -> Array:
		return [Vector3.ZERO, 0.0]

	func options(_a: Acts, _q: Person) -> bool:
		return true

	func _go(q: Person, p: Vector3, sp: float) -> Array:
		task = ""
		var d := Brain.to(q, p)
		if _aim == Vector3.INF or G.flat(_aim - p).length() > 1.0:
			_aim = p
			_near = INF
			stuck = 0.0
		if d.length() < _near - 0.3:
			_near = d.length()
			stuck = 0.0
		else:
			stuck += q.get_physics_process_delta_time()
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


## Стоит в цепочке. i - который от воды. Не дождался соседа - несёт сам.
class Hand extends Fighter:
	const HUG := 1.7  # с такого расстояния передают ведро

	var i := 0
	var hands := ""  # full, empty или пусто
	var errand := Vector3.INF  # бежит за ведром
	var quit := false  # больше не нужен: ведро на место и по своим делам
	var alone := false  # несёт до конца сам
	var _k := 0.0
	var _late := 0.0
	var _wait := 0.0
	var _back_to := Vector3.INF

	func label(q: Person) -> String:
		return q.title() + ("" if o.over or quit else "\n" + (Lang.t("Бежит за ведром") if errand != Vector3.INF else Lang.t("Тушит пожар")))

	func _act(q: Person, dt: float) -> Array:
		tool = {"full": "bucket_water", "empty": "bucket"}.get(hands, "")
		var back := _back(q)
		if not back.is_empty():
			return back
		if o.over or quit:
			return _home(q, dt)
		if errand != Vector3.INF:
			return _fetch(q, dt)
		if o.water.is_empty() or i + 1 >= o.spots.size() or i >= o.men.size() or o.men[i] != q:
			return _stop(q, o.center(), dt)  # места ещё не расписаны
		if hands == "full":
			return _pour(q, dt) if alone or i == o.men.size() - 1 else _pass(q, dt)
		if hands == "empty" and (i == 0 or alone):
			return _fill(q, dt)
		var next := o.at(i + 1)
		if hands == "" and next != null and next.hands == "empty" and not next.alone:
			# Своего нет, а у соседа освободилось.
			var him: Person = o.men[i + 1]
			if him.global_position.distance_to(q.global_position) < HUG:
				hands = "empty"
				next.hands = ""
				o.passed += 1
				return _stop(q, him.global_position, dt)
			if G.flat(o.spots[i + 1] - q.global_position).length() > 0.9 and stuck < 4.0:
				return _go(q, o.spots[i + 1], 3.2)
			return _stop(q, him.global_position, dt)
		if G.flat(o.spots[i] - q.global_position).length() > 0.6:
			if stuck > 4.0:
				if i > 0:
					o.spots[i] = q.global_position  # дальше не пройти: стоит тут, а соседи подходят
			else:
				return _go(q, o.spots[i], 3.2)
		if hands == "empty":
			_wait += dt
			if _wait > 14.0:
				_wait = 0.0
				alone = true  # никто не забирает: сам пойдёт к воде
		task = ""
		return _stop(q, (o.men[i - 1] as Person).global_position if i > 0 and o.at(i - 1) else o.front, dt)

	## За ведром к соседям. Не пустило или долго - встаёт без ведра.
	func _fetch(q: Person, dt: float) -> Array:
		_late += dt
		if G.flat(errand - q.global_position).length() > 1.4:
			if _late > 25.0 or stuck > 5.0:
				errand = Vector3.INF
				o.look = 0.0
				return _stop(q, o.center(), dt)
			return _go(q, errand, 3.8)
		_k += dt
		task = "lift"
		var at := errand
		if _k > 0.8:
			_k = 0.0
			errand = Vector3.INF
			hands = "empty"
			o.look = 0.0
			G.snd.at("place_wood2", q.global_position, -8.0)
		return _stop(q, at, dt)

	## Зачерпнуть.
	func _fill(q: Person, dt: float) -> Array:
		if G.flat(o.spots[0] - q.global_position).length() > (1.4 if alone else 0.7):
			if stuck < 5.0:
				_k = 0.0
				return _go(q, o.spots[0], 3.4)
			if G.flat((o.water.at as Vector3) - q.global_position).length() > 2.6:
				o.closed.append(o.water.at)
				o.water = {}
				o.look = 0.0
				stuck = 0.0
				return _stop(q, o.center(), dt)
		_k += dt
		task = "lift"
		if _k > 1.1:
			_k = 0.0
			if not o.water.has("well") or Brigade.draw(o.v, o.water.well):
				hands = "full"
				_wait = 0.0
				G.snd.at("splash1", q.global_position, -8.0)
			else:
				o.look = 0.0  # вычерпали до дна: искать другую воду
		return _stop(q, o.water.at, dt)

	## Полное - следующему.
	func _pass(q: Person, dt: float) -> Array:
		var next := o.at(i + 1)
		if next == null:
			return _stop(q, o.front, dt)  # выбыл: сейчас расставят заново
		var him: Person = o.men[i + 1]
		if him.global_position.distance_to(q.global_position) < HUG and next.hands != "full":
			_k += dt
			task = "lift"
			if _k > 0.35:
				_k = 0.0
				_wait = 0.0
				hands = next.hands
				next.hands = "full"
				next._k = 0.0
				next._wait = 0.0
				o.passed += 1
				G.snd.at("splash1", q.global_position, -16.0)
			return _stop(q, him.global_position, dt)
		_k = 0.0
		_wait += dt
		if _wait > (9.0 if him.global_position.distance_to(q.global_position) >= HUG else 20.0):  # сосед рядом, но и у него полное: задержка впереди
			_wait = 0.0
			alone = true  # не дождался: донесёт сам
		if G.flat(o.spots[i + 1] - q.global_position).length() > 0.9 and stuck < 4.0:
			return _go(q, o.spots[i + 1], 2.3)
		task = ""
		return _stop(q, him.global_position, dt)

	## До огня и вылить.
	func _pour(q: Person, dt: float) -> Array:
		if G.flat(o.spots[-1] - q.global_position).length() > (1.2 if alone else 0.6):
			if stuck < 4.0:
				_k = 0.0
				return _go(q, o.spots[-1], 2.3)
			if o.cast(q.global_position) > REACH:
				o.bad.append(o.end)  # отсюда не подойти: льют с другой стороны
				o.end = Vector3.INF
				o.look = 0.0
				stuck = 0.0
				return _stop(q, o.front, dt)
		if o.cast(q.global_position) > REACH:
			o.look = minf(o.look, 0.5)
			_k = 0.0
			return _stop(q, o.front, dt)  # не достать: воду зря не льёт, сейчас встанет ближе
		_k += dt
		task = "quench"
		q.tip = smoothstep(0.45, 0.8, _k / 1.1)
		if _k > 1.1:
			_k = 0.0
			q.tip = 0.0
			_throw(q)
			hands = "empty"
			alone = false
			_wait = 0.0
		return _stop(q, o.front, dt)

	## Ведро - туда, где взяли, у порога.
	func _home(q: Person, dt: float) -> Array:
		q.tip = 0.0
		if hands == "":
			done = true
			return [Vector3.ZERO, 0.0]
		if _back_to == Vector3.INF:
			_back_to = o.shed(q.global_position)
			_late = 0.0
			if hands == "full":
				Fx.burst(q.global_position + Vector3(-sin(q._yaw), 0.4, -cos(q._yaw)) * Vector3(0.7, 1, 0.7), Color("9fc4d4"), 14, 1.2, 0.05)
				G.snd.at("splash1", q.global_position, -8.0)
			hands = "empty"
		_late += dt
		if _back_to != Vector3.INF and G.flat(_back_to - q.global_position).length() > 1.4 and _late < 30.0 and stuck < 5.0:
			return _go(q, _back_to, 1.7)
		hands = ""
		tool = ""
		G.snd.at("place_wood2", q.global_position, -8.0)
		done = true
		return [Vector3.ZERO, 0.0]

	func _throw(q: Person) -> void:
		var best: Build.Piece = null
		var bd := REACH
		for f: Build.Piece in o.fires:
			var s := Op.reach(f, q.global_position)
			if s < bd:
				bd = s
				best = f
		var to := (o.front - q.global_position) * Vector3(1, 0, 1)
		var at := best.xf.origin if best else q.global_position + to.limit_length(REACH) + Vector3(0, 0.5, 0)
		o.thrown += 1
		# Гаснет, когда вода долетела, а не когда ведро наклонили.
		var t := Fx.toss(q.global_position + Vector3(-sin(q._yaw) * 0.5, 1.25, -cos(q._yaw) * 0.5), at)
		G.tree.create_timer(t).timeout.connect(_land.bind(at))

	func _land(at: Vector3) -> void:
		var n := G.fires.splash(at)
		o.hits += n
		o.miss = 0 if n > 0 else o.miss + 1
		if o.miss > 1:
			o.miss = 0
			o.bad.append(o.end)
			o.end = Vector3.INF
			o.look = 0.0
		Fx.burst(at, Color("c4e6f2"), 20, 2.0, 0.06)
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

	func _act(q: Person, dt: float) -> Array:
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
	var _seek := 0.0
	var _home := Vector3.ZERO  # чей дом
	var _fled := false

	func label(q: Person) -> String:
		return q.title() + "\n" + Lang.t("Выносит добро из огня")

	func _act(q: Person, dt: float) -> Array:
		if _trip and not _fled and o.heat(_home) > FLEE:
			# Разгорелось: бросает и выходит. Что уже в руках, выносит.
			_fled = true
			_trip = _trip.drop(q)
			if _trip:
				_trip.pace = 3.4
				_trip.hurry = true
				_trip.carry = "sack" if not _st.is_empty() else ""
			else:
				p = null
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
			if G.flat(m - q.global_position).length() > 1.3 and _late < 25.0 and stuck < 5.0:
				return _go(q, m, 2.2)
			q._carry("")
			var b := G.loose.drop(_st, q.global_position + Vector3(-sin(q._yaw), 0.7, -cos(q._yaw)) * Vector3(0.8, 1, 0.8), Vector3(0, 0.3, 0))
			b.set_meta("own", true)
			o.saved.append([_e, b, _i])
			if o.over:
				G.folk.brigade._owed(o, o.saved[-1])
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
			p = null
			_seek -= dt
			if _seek <= 0.0:
				_seek = 1.0
				p = o.good()
				if p == null and not o.water.is_empty() and Brigade.pails(o.v) > 0:
					done = true  # больше не войти: к вёдрам
					return [Vector3.ZERO, 0.0]
			if p == null:
				var m := o.muster()
				if G.flat(m - q.global_position).length() > 3.0:
					return _go(q, m, 3.0)
				return _stop(q, o.center(), dt)  # войти уже нельзя: остаётся смотреть
			o.taken[p.id] = true
		var g := {}
		for h: Array in o.homes():
			var d: Vector3 = h[0]
			if G.flat(d - p.xf.origin).length() < 6.5 and not o.gate(d).is_empty() and Doorway.inside(o.gate(d), p.xf.origin):
				g = o.gate(d)
				_home = d
		if g.is_empty() or o.heat(_home) > ENTER or o.near((g.f as Transform3D).origin) < HEAT + 0.4:
			p = null
			return [Vector3.ZERO, 0.0]
		var foot: Vector3 = (g.way as PackedVector3Array)[-1]
		if G.flat(foot - q.global_position).length() > 1.2:
			if stuck > 5.0:
				p = null
				stuck = 0.0
			return _go(q, foot, 3.8)
		_fled = false
		var way := Doorway.back(g)
		var at := p.xf.origin
		way.append(Vector3(at.x, way[-1].y, at.z).lerp(way[-1], 0.35))
		_trip = Trip.work(way, [{"t": 0.7, "face": at, "fn": _take}])
		_trip.pace = 2.6
		_trip.hurry = true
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
	var stay := false

	func label(q: Person) -> String:
		return q.title() + ("\n" + Lang.t("Отошёл от пожара") if stay else "")

	func _act(q: Person, dt: float) -> Array:
		if o.over or not stay and o.near(q.global_position) > STAND:
			done = true
			return [Vector3.ZERO, 0.0]
		var m := o.muster() + Vector3(cos(q.index * 1.7), 0, sin(q.index * 1.7)) * (1.6 + q.index % 3 * 0.5)
		if G.flat(m - q.global_position).length() > 1.2:
			if stuck < 5.0:
				return _go(q, m, 3.6)
		return _stop(q, o.center(), dt)
