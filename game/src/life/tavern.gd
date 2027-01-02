class_name Tavern
extends RefCounted
## Вечера и строгости города: таверна с хозяином и гостями, вытрезвитель для тех, кто перебрал, и помост, где исполняют
## приговоры. Самой казни не видно: осуждённого уводят. Все приходят и уходят ногами, см. Inmate: через дверь, мимо столов, на помост.

const OPEN := 8.0
const EVENING := 18.0
const CLOSE := 23.0
const ALE := 2
const MEAL := 4
const ROOM := 5
const FINE := 5
const LAST := 4  # на этой кружке засыпают
const SHOW := 80.0  # секунд от сбора толпы до приговора

var show := {}  # казнь, на которую собрались: {v, c, t, men}
var _men := {}  # деревня -> {кто: человек}
var _t := 0.0
var _mugs := 0


func tick(dt: float) -> void:
	if not show.is_empty():
		if not show.men.any(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).brain is Inmate and not ((q as Person).brain as Inmate).inn) or float(show.get("late", 0.0)) > 120.0:
			show.t = float(show.t) - dt  # читать начнут, когда оба взойдут
		else:
			show.late = float(show.get("late", 0.0)) + dt
		if float(show.t) <= 0.0 or not G.folk._live.has(show.v) or G.folk.war.raid.get("b", {}).get("id", "") == show.v:
			_close(false)
	_t -= dt
	if not _due.is_empty():
		var q: Array = _due.pop_front()  # по одному заведению за кадр: каждое перебирает всех людей
		if G.folk._live.has(q[0]):
			_serve(G.folk.villages[q[0]], q[1])
		return
	if _t > 0.0:
		return
	_t = 2.0
	for id: String in _men.keys():
		if not G.folk._live.has(id) or G.folk.villages[id].has("empty"):
			for k: String in _men[id]:
				_drop(_men[id][k])
			_men.erase(id)
	for id: String in G.folk._live:
		var v: Dictionary = G.folk.villages[id]
		if v.has("empty"):
			continue
		for i in halls(v).size():
			_due.append([id, i])
		if v.has("sober"):
			_ward(v)
		if v.has("block"):
			_judge(v)


static func _drop(q: Variant) -> void:
	if not is_instance_valid(q) or (q as Person).is_queued_for_deletion():
		return
	if (q as Person).brain is Inmate and not Rim.hidden((q as Person).global_position):
		((q as Person).brain as Inmate).leaving = true  # выйдет сам, той же дорогой
	else:
		(q as Person).depart()


static func _frame(a: Array) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, float(a[1])), G.vec(a[0]))


## Достроено и не сгорело.
static func _stands(v: Dictionary, a: Array) -> bool:
	var at := G.vec(a[0])
	if not (v.queue as Array).is_empty() and v.has("site") and G.flat(v.site).distance_to(G.flat(at)) < 3.0:
		return false
	return G.build.structure.near(at + Vector3(0, 1.0, 0), 4.5).size() > 14


## Пришлый на своём месте: есть нужда - ставим, нет - убираем.
func _keep(v: Dictionary, key: String, want: bool, index: int, role: String, at: Vector3, make: Callable) -> Person:
	var men: Dictionary = _men.get_or_add(v.id, {})
	var q: Variant = men.get(key)
	if not want:
		if q != null:
			_drop(q)
			men.erase(key)
		return null
	if is_instance_valid(q) and not (q as Person).dead and (q as Person).brain is Inmate:
		return q
	var b := make.call() as Inmate
	# Место на виду - идёт из дома к двери и дальше по дорожке; никто не видит - уже там.
	var there := Rim.hidden(at)
	var p := Brain.spawn(v, index, role, at if there else b.way[0], b)
	if there:
		p.global_position = at
		p.reset_physics_interpolation()
		b.inn = true
	men[key] = p
	return p


## Дорожки от улицы: в зал таверны за стойку и к лавке, в вытрезвитель, на помост.
static func to_bar(t: Transform3D) -> PackedVector3Array:
	return _way(t, [Vector3(-0.05, 0.0, -4.5), Vector3(-0.05, 0.1, -2.2), Vector3(0, 0.1, 0.3), Vector3(0.15, 0.1, 1.62), Vector3(1.7, 0.10, 1.62)])


static func to_seat(t: Transform3D, i: int) -> PackedVector3Array:
	var s := seats()[i].origin
	return _way(t, [Vector3(-0.05, 0.0, -4.5), Vector3(-0.05, 0.1, -2.5), Vector3(0, 0.1, s.z), Vector3(signf(s.x) * 1.25, 0.1, s.z), s])


static func to_ward(t: Transform3D, p: Vector3) -> PackedVector3Array:
	return _way(t, [Vector3(-0.05, 0.0, -3.5), Vector3(-0.05, 0.1, -1.5), Vector3(p.x, 0.1, -0.45), p])


static func to_deck(t: Transform3D, p: Vector3) -> PackedVector3Array:
	return _way(t, [Vector3(0, 0.0, -3.4), Vector3(0, 0.30, -2.05), Vector3(0, 0.55, -1.62), Vector3(0, p.y, -1.0), p])


static func _way(t: Transform3D, list: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for p: Vector3 in list:
		out.append(t * p)
	out[0].y = G.world.top(out[0].x, out[0].z) + 0.05
	return out


# --- таверна


static func seats() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for c in Blueprint.TABLES:
		for s: float in [-1.0, 1.0]:
			for x: float in [-0.36, 0.36]:
				out.append(Transform3D(Basis(Vector3.UP, 0.0 if s > 0.0 else PI), c + Vector3(x, 0.24, s * 0.80)))
	return out


## Залы места: таверны, что поставили сами жители, и те, что стоят в улицах, см. Publics. [[место, поворот]].
static func halls(v: Dictionary) -> Array:
	var out: Array = (v.get("pubs", []) as Array).duplicate()
	for l: Array in v.get("lots", []):
		if (l[4] as String)[0] == "p" and int(l[6]) != 0 and Ruins.stage(l[4]) < 0:
			var at := Publics.pub(l[4])
			if at != Vector3.INF:
				out.append([G.arr(Quarter.xf(l) * at), float(l[3])])
	return out


var _due: Array[Array] = []  # [деревня, какое по счёту заведение]


func _serve(v: Dictionary, one: int) -> void:
	var h := G.sky.hour()
	var pubs := halls(v)
	for i in range(one, mini(one + 1, pubs.size())):
		var t := _frame(pubs[i])
		var ok := _stands(v, pubs[i])
		var at := t * Vector3(1.7, 0.10, 1.62)
		var host := _keep(v, "host%d" % i, ok and (h > OPEN or h < 1.0), 64 + i, "trader", at, func() -> Brain:
			var b := Host.new()
			b.t = t
			b.way = Tavern.to_bar(t)
			b.shelf = t * Vector3(1.7, 0.1, 2.6)
			b.house = self
			return b)
		if host == null or h < EVENING or h > CLOSE:
			continue
		# Гости подходят по одному. Дома остаётся не меньше трети. Делят их только те заведения, что стоят: приписанный к недостроенному не шёл никуда.
		var open := range(pubs.size()).filter(func(k: int) -> bool: return _stands(v, pubs[k]))
		var free := G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and q.village == v and not q.guest and not q.kid and not q.dead and q.brain == null and q._talk <= 0.0 and q.state != "sleep" and (q.seed_v / 5) % open.size() == open.find(i))
		var here := guests(t)
		if free.size() <= here.size() / 2 or here.size() >= seats().size():
			continue
		var q: Person = free[G.rng.randi() % free.size()]
		var seat := -1
		for k in seats().size():
			var n := (k * 5 + q.seed_v) % seats().size()
			if not here.any(func(o: Person) -> bool: return (o.brain as Guest).seat == n):
				seat = n
				break
		q._drop_steps()
		q._get_up()
		var b := Guest.new()
		b.t = t
		b.seat = seat
		b.way = Tavern.to_seat(t, seat)
		q.brain = b


## Кто сидит или идёт в эту таверну.
static func guests(t: Transform3D) -> Array:
	return G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and q.brain is Guest and (q.brain as Guest).t.origin.distance_to(t.origin) < 1.0)


## Кружка хозяину: греет, веселит, а на четвёртой подряд засыпают прямо за столом.
func drink(v: Dictionary) -> void:
	var p := G.player
	if p.drunk < 0.06:
		_mugs = 0
	_mugs += 1
	p.drunk = minf(1.3, p.drunk + 0.32)
	p.thirst = minf(100.0, p.thirst + 14.0)
	p.fed_warm = maxf(p.fed_warm, 120.0)
	G.snd.ui("drink", -4.0)
	if _mugs == LAST - 1:
		G.say(Lang.t("Хозяин: Тебе, пожалуй, хватит"))
	if _mugs >= LAST:
		_mugs = 0
		pass_out(v)


## Уснул за столом. Просыпается утром в вытрезвителе, а где его нет - у околицы.
func pass_out(v: Dictionary) -> void:
	G.hud.fade(Lang.t("Перебрал"), func() -> void:
		var p := G.player
		if p.dead:
			return
		var hours := fposmod(7.4 - G.sky.hour(), 24.0)
		G.sky.skip(hours)
		G.flora.skip(hours / 24.0)
		p.bag.age(hours / 24.0 * Sky3D.DAY, p.global_position)
		p.stand_up()
		p.drunk = 0.0
		p.fresh = maxf(p.fresh, 70.0)  # хмельной сон не в счёт
		p.energy = 80.0
		p.warmth = 85.0
		p.food = maxf(12.0, p.food - hours * 1.6)
		p.thirst = maxf(12.0, p.thirst - hours * 3.0)
		var paid := mini(FINE, p.bag.count("coin"))
		if paid > 0:
			p.bag.take("coin", paid)
			v.coins = int(v.coins) + paid
		v.rep = int(v.rep) - (1 if paid == FINE else 2)
		var bed: bool = v.has("sober") and _stands(v, v.sober)
		var at := _frame(v.sober) * Vector3(-0.9, 0.3, -0.35) if bed else _edge(v)
		p.velocity = Vector3.ZERO
		p.global_position = at
		p.reset_physics_interpolation()
		if bed:
			_t = 0.0
			G.say(Lang.t("Утро, вытрезвитель. Штраф %d монет, и свободен") % paid if paid > 0 else Lang.t("Утро, вытрезвитель. Денег на штраф нет, запомнят"), "bad")
		else:
			G.say(Lang.t("Утро. Ты проснулся у околицы, монет стало меньше на %d") % paid, "bad"), 1.4)


static func _edge(v: Dictionary) -> Vector3:
	for i in 24:
		var a := float(v.a0) + i * TAU / 24.0
		var p: Vector3 = v.p + Vector3(cos(a), 0, sin(a)) * 42.0
		if G.world.water_level(p.x, p.z) < -900.0 and G.build.structure.near(p + Vector3(0, 1, 0), 2.5).is_empty():
			return Vector3(p.x, G.world.top(p.x, p.z) + 0.4, p.z)
	return v.p + Vector3(0, 1.5, 0)


## Угостить всех, кто сидит: добрая слава и люди охотнее идут в отряд.
func treat(v: Dictionary, t: Transform3D) -> void:
	v.treat = G.sky.day()
	G.folk.thanks(v, 3.0, "food")
	G.folk.warm(v, 0.5)
	for q: Variant in G.folk.people:
		if is_instance_valid(q) and (q as Person).brain is Host and ((q as Person).brain as Host).t.origin.distance_to(t.origin) < 1.0:
			((q as Person).brain as Host).round = guests(t).filter(func(o: Person) -> bool: return (o.brain as Guest).inn)  # каждому поднесёт
	G.snd.ui("coin")
	G.snd.ui("clink", -5.0, 0.7)
	G.snd.at("cheer", t.origin + Vector3(0, 1.4, 0), -5.0, 0.0, 1.0)
	G.say(Lang.t("Кружки вверх! О тебе здесь будут говорить хорошо. Репутация %d") % int(v.rep), "ok")


# --- вытрезвитель


func _ward(v: Dictionary) -> void:
	var t := _frame(v.sober)
	var h := G.sky.hour()
	var night := h > 21.5 or h < 8.6
	var ok := _stands(v, v.sober)
	var near: bool = G.player.global_position.distance_to(t.origin) < 7.0
	# Местные тоже перебирают: сколько их сегодня, решает ночь.
	var n := absi(hash([v.id, int(G.sky.time - 0.4)])) % 3 if not halls(v).is_empty() else 0
	for i in 2:
		var bunk := t * Transform3D(Basis.IDENTITY, Blueprint.bunk(3 - i) + Vector3(0, 0.20, 0))
		_keep(v, "bed%d" % i, ok and night and i < n, 80 + absi(hash([v.id, int(G.sky.time - 0.4), i])) % 300, "builder", bunk.origin, func() -> Brain:
			var b := Sleeper.new()
			b.bunk = bunk
			b.way = Tavern.to_ward(t, Blueprint.bunk(3 - i) + Vector3(0, 0.20, 0))
			return b)
	var at := t * Vector3(1.15, 0.10, -0.55)
	_keep(v, "nurse", ok and (night or near), 66, "weaver", at, func() -> Brain:
		var b := Nurse.new()
		b.way = Tavern.to_ward(t, Vector3(1.15, 0.10, -0.55))
		b.shelf = t * Vector3(-1.95, 0.1, -1.45)
		b.yaw = t.basis.get_euler().y + 0.9
		return b)


# --- помост


## Раз в несколько дней на площади собирается толпа. Осуждённого до самого конца можно выкупить.
func _judge(v: Dictionary) -> void:
	if not v.has("show"):
		v.show = G.sky.time + G.rng.randf_range(0.4, 1.4)
	var h := G.sky.hour()
	if not show.is_empty() or G.sky.time < float(v.show) or h < 10.0 or h > 16.0 or G.sky.rain > 0.4 or int(v.pop) < 8 or not _stands(v, v.block) or G.player.global_position.distance_to(v.p) > 70.0:
		return
	gather(v)


func gather(v: Dictionary) -> void:
	if not show.is_empty():
		return
	v.show = G.sky.time + G.rng.randf_range(2.0, 5.0)
	var list: Array = v.get_or_add("convicts", [])
	var c: Dictionary
	var own := list.filter(func(o: Dictionary) -> bool: return not o.has("mate"))  # за грабёж не казнят
	if own.is_empty():
		c = {"index": 70 + G.rng.randi() % 400, "why": 0, "t": G.sky.time + 1.0}  # пойманный на дороге, не здешний
	else:
		c = own[0]
		list.erase(c)
	var t := _frame(v.block)
	var up := Blueprint.DECK + 0.05
	var a := Headsman.new()
	a.way = to_deck(t, Vector3(-0.75, up, 0.35))
	a.yaw = t.basis.get_euler().y
	a.house = self
	var b := Doomed.new()
	b.way = to_deck(t, Vector3(0.95, up, 0.45))
	b.yaw = a.yaw
	var near := Rim.hidden(t.origin + Vector3(0, 1, 0))
	var man := Brain.spawn(v, 67, "smith", a.way[0], a)
	_hood(man)
	var one := Brain.spawn(v, int(c.index), "builder", b.way[0], b)
	one.tied = true
	if near:
		for q: Person in [man, one]:
			if not q.newborn() and not Rim.leap(q.global_position, (q.brain as Inmate).way[-1]):
				continue  # уходил отсюда своими ногами: своими и вернётся
			q.global_position = (q.brain as Inmate).way[-1]
			q.reset_physics_interpolation()
			(q.brain as Inmate).inn = true
	else:
		one.global_position = man.global_position + Vector3(0.9, 0, 0.3)  # ведут вместе
		one._way = man._way.duplicate()
		one._gate = man._gate
		one._exit = man._exit
		one.reset_physics_interpolation()
	show = {"v": v.id, "c": c, "t": SHOW, "men": [man, one]}
	var i := 0
	for q in G.folk.people:
		if i < 7 and is_instance_valid(q) and q.village == v and not q.guest and not q.kid and q.brain == null and q.state != "sleep":
			var o := Onlooker.new()
			var k := (i - 3) * 0.24
			o.at = t * Vector3(sin(k) * 6.6, 0, 0.6 - cos(k) * 5.2)
			o.face = t.origin
			o.house = self
			q._drop_steps()
			q._get_up()
			q.brain = o
			i += 1
	G.say(Lang.t("%s: на площади читают приговор, осуждён %s. У палача его можно выкупить") % [v.name, one.pname], "bad")


## Толпа расходится. bought - осуждённого забрал игрок.
func _close(bought: bool) -> void:
	var s := show
	show = {}
	var one: Variant = s.men[1]
	if not bought and is_instance_valid(one):
		var at: Vector3 = (one as Person).global_position
		if at.distance_to(G.player.global_position) < 60.0:
			G.say(Lang.t("%s: приговор исполнен") % G.folk.villages[s.v].name)
	for q: Variant in s.men:
		if is_instance_valid(q) and (q as Person).brain is Inmate and not (bought and is_same(q, one)):
			((q as Person).brain as Inmate).leaving = true  # палач уводит осуждённого за околицу


func buy_out(v: Dictionary, pay: Array) -> void:
	if show.is_empty():
		return
	Jail.take_pay(v, pay)
	var c: Dictionary = show.c
	var one: Variant = show.men[1]
	_close(true)
	if not is_instance_valid(one):
		G.folk.jail.take(v, c, _frame(v.block) * Vector3(0, 0, -2.9))
		return
	# Верёвку сняли, и он идёт за игроком прямо с помоста.
	(v.convicts as Array).erase(c)
	var q := one as Person
	q.tied = false
	q.brain = null
	q.stroll = 0.0
	q.collision_layer = G.LAYER_BODY
	G.folk.squad.hire(q, c)
	var m: Dictionary = G.folk.squad.mates[-1]
	m.thief = true
	m.barred = v.id


# --- вещи


static var _mug: ArrayMesh
static var _cowl: ArrayMesh


## Кружка с пеной.
static func mug() -> ArrayMesh:
	if _mug == null:
		var s := Shaped.Soup.new()
		Shaped.lathe(s, Vector3.ZERO, Vector3.UP, [[0.044, -0.080], [0.054, -0.072], [0.056, -0.02], [0.053, 0.055], [0.048, 0.066]], Color("c08a48"), 18.0, 14)
		for y: float in [-0.052, 0.036]:
			Props.hoop(s, Vector3(0, y, 0), Vector3.UP, 0.053, 0.010, Color("7d5a34"), 0.0, 14)
		# Пена шапкой: круглые комья, один свисает через край.
		Shaped.ball(s, Vector3(0, 0.070, 0), Vector3(0.050, 0, 0), Vector3(0, 0.024, 0), Vector3(0, 0, 0.050), Color("f7f1e0"), 0.0, 12)
		for q: Vector3 in [Vector3(0.026, 0.080, 0.012), Vector3(-0.022, 0.082, 0.020), Vector3(-0.004, 0.084, -0.026), Vector3(0.012, 0.066, 0.046)]:
			Shaped.ball(s, q, Vector3(0.024, 0, 0), Vector3(0, 0.020, 0), Vector3(0, 0, 0.022), Color("fffaf0"), 0.0, 8)
		var ear := PackedVector3Array([Vector3(0.050, 0.040, 0), Vector3(0.082, 0.038, 0), Vector3(0.100, 0.014, 0), Vector3(0.098, -0.022, 0), Vector3(0.078, -0.046, 0), Vector3(0.050, -0.050, 0)])
		var wide := []
		var deep := []
		for i in ear.size():
			var d := (ear[mini(i + 1, 5)] - ear[maxi(i - 1, 0)]).normalized()
			wide.append(d.cross(Vector3.BACK) * 0.011)
			deep.append(Vector3(0, 0, 0.014))
		Shaped.tube(s, ear, wide, deep, Color("8d6538"), 0.0, 8, 1.0, 0.0)
		_mug = Shaped.stepped(s)
	return _mug


## Что несёт или протягивает: кружка в правой, миска в левой. Пусто - руки свободны.
static func hold(q: Person, what: String) -> void:
	q.tray = what != ""
	var was := q._sk.get_node_or_null("serve")
	if was and str(was.get_meta("what", "")) == what:
		return
	if was:
		was.name = "gone"
		was.queue_free()
	if what == "":
		return
	var a := BoneAttachment3D.new()
	a.name = "serve"
	a.set_meta("what", what)
	q._sk.add_child(a)
	a.bone_name = "handR" if what == "mug" else "handL"
	if what == "mug":
		var c := G.model("", a)
		c.mesh = mug()
		c.position = Vector3(0, -0.04, -0.09)
		c.rotation.x = deg_to_rad(-75.0)
	else:
		var m := G.item_model({"id": what, "n": 1}, a)
		m.position = Vector3(0, -0.02, -0.10)
		m.rotation.x = deg_to_rad(-75.0)
		m.scale = Vector3.ONE * 1.25


## Капюшон палача: сзади, с боков и сверху, лицо открыто.
static func cowl() -> ArrayMesh:
	if _cowl == null:
		var s := Shaped.Soup.new()
		var c := Color("2c2830")
		Props.bar(s, Vector3(0, -0.08, 0.262), Vector3(0, 0.49, 0.262), 0.022, 0.28, c, 22.0)
		for x: float in [-0.262, 0.262]:
			Props.bar(s, Vector3(x, -0.08, 0.0), Vector3(x, 0.49, 0.0), 0.282, 0.022, c * 1.08, 22.0)
		Props.bar(s, Vector3(-0.284, 0.50, 0.0), Vector3(0.284, 0.50, 0.0), 0.284, 0.026, c * 1.15, 22.0)
		Props.bar(s, Vector3(-0.284, 0.42, -0.285), Vector3(0.284, 0.42, -0.285), 0.018, 0.085, c * 0.92, 22.0)
		_cowl = Shaped.to_mesh(s)
	return _cowl


static func _hood(q: Person) -> void:
	var mi := q._sk.mi
	G.dye(mi, "shirt", Color("3a343e"))
	G.dye(mi, "pants", Color("2a262c"))
	G.dye(mi, "hair", Color("241f26"))
	var b := BoneAttachment3D.new()
	q._sk.add_child(b)
	b.bone_name = "head"
	var m := G.model("", b)
	m.mesh = cowl()
	q._tool.scale = Vector3.ONE * 1.8


# --- люди


## Пришёл на своё место по дорожке и уйдёт по ней же. Умеет подать то, за что заплатили: берёт с полки, поворачивается, протягивает.
class Inmate extends Brain:
	var way := PackedVector3Array()  # от улицы до места
	var inn := false  # на месте
	var leaving := false
	var shelf := Vector3.INF
	var _trip: Trip = null
	var _orders: Array = []  # [{what, fn, back, t}]

	## Дорога туда и обратно. Пусто - на месте, живёт своим делом.
	func come(q: Person, dt: float) -> Array:
		if _trip:
			q.state = "walk"
			if _trip.go(q, dt):
				_trip = null
				q.stroll = 0.0
				q.state = "idle"
				inn = not leaving
				if leaving:
					_go(q)
			return [Vector3.INF, 0.0]
		if leaving:
			_refund()
			if not inn:
				_go(q)
				return [Vector3.ZERO, 0.0]
			q._get_up()
			q.cup = false
			q._dine = 0.0
			var back := way.duplicate()
			back.reverse()
			_trip = Trip.walk(back)
			return [Vector3.INF, 0.0]
		var last := way[-1]
		if inn:
			var off := G.flat(last - q.global_position).length()
			if off > 4.0:
				inn = false  # унесло далеко: пойдёт сначала
			elif off > 0.5:
				q.state = "walk"
				return [Brain.to(q, last).normalized(), 1.1]
			return []
		var v := Brain.to(q, way[0])
		if v.length() < 1.0 or G.flat(last - q.global_position).length() < 0.6:
			_trip = Trip.walk(way.duplicate() if v.length() < 1.0 else PackedVector3Array([last]))
			return [Vector3.INF, 0.0]
		q.state = "walk"
		bound = way[0] if v.length() > 8.0 else Vector3.INF
		return [v.normalized(), 1.6]

	func _go(q: Person) -> void:
		q.collision_mask = G.SOLID
		done = true

	func ask(what: String, fn: Callable, back := Callable()) -> void:
		_orders.append({"what": what, "fn": fn, "back": back, "t": 0.0})

	func _refund() -> void:
		for o: Dictionary in _orders:
			if (o.back as Callable).is_valid():
				(o.back as Callable).call()
		_orders.clear()

	## Подаёт заказанное. true - занят.
	func serve(q: Person, dt: float) -> bool:
		if _orders.is_empty():
			return false
		var o: Dictionary = _orders[0]
		o.t = float(o.t) + dt
		var me := G.player.global_position
		var d := Brain.to(q, shelf if float(o.t) < 1.5 else me)
		q._yaw = lerp_angle(q._yaw, atan2(-d.x, -d.z), 1.0 - exp(-dt * 9.0))
		task = "lift" if float(o.t) > 0.4 and float(o.t) < 1.4 else ""
		if float(o.t) >= 1.4:
			Tavern.hold(q, o.what)
			q.state = "idle"
		if float(o.t) > 2.3 and me.distance_to(q.global_position) < 3.6:
			Tavern.hold(q, "")
			_orders.pop_front()
			(o.fn as Callable).call()
		elif float(o.t) > 25.0:
			Tavern.hold(q, "")  # отошёл и не взял: деньги назад
			_orders.pop_front()
			if (o.back as Callable).is_valid():
				(o.back as Callable).call()
		return true


## Хозяин таверны.
class Host extends Inmate:
	var house: Tavern
	var t: Transform3D
	var round: Array = []  # кому ещё нести кружку
	var _by := Vector3.INF  # у чьей лавки стоит
	var _whom: Person = null  # кому несёт
	var _give := 0.0

	func label(q: Person) -> String:
		return "%s, %s" % [q.pname, Lang.t("хозяйка таверны") if q.woman else Lang.t("хозяин таверны")]

	func options(a: Acts, q: Person) -> bool:
		var v := q.village
		var bag := G.player.bag
		var pay := func(n: int, fn: Callable) -> void:
			if not bag.take("coin", n):
				G.say(Lang.t("Не хватает монет: нужно %d") % n, "bad")
				return
			v.coins = int(v.coins) + n
			fn.call()
		if int(v.rep) < -20:
			a.label += "\n" + Lang.t("Таким, как ты, не наливаем")
			return true
		if not _orders.is_empty() or not round.is_empty() or not inn or _trip:
			a.label += "\n" + Lang.t("Сейчас, несу")
			return true
		var back := func(n: int) -> Callable: return func() -> void:
			v.coins = int(v.coins) - n
			bag.gain({"id": "coin", "n": n})
			G.say(Lang.t("%s: не взял, так держи деньги назад") % q.pname)
		a.list.append(Acts.act(Lang.t("Выпить кружку: %d монеты") % Tavern.ALE, "coin", "put", 0.5, func() -> void: pay.call(Tavern.ALE, ask.bind("mug", house.drink.bind(v), back.call(Tavern.ALE)))))
		a.list.append(Acts.act(Lang.t("Поесть: %d монеты") % Tavern.MEAL, "stew", "put", 0.5, func() -> void:
			if Larder.hungry(v):
				G.say(Lang.t("%s: пусто в котле, припасы вышли") % q.pname, "bad")
				return
			pay.call(Tavern.MEAL, ask.bind("stew", func() -> void:
				Larder.add(v, -0.6)
				G.player.food = minf(100.0, G.player.food + 48.0)
				G.player.fed_warm = 240.0
				G.snd.ui("eat", -4.0)
				G.say(Lang.t("Горячая похлёбка с хлебом. Сытно"), "ok"), back.call(Tavern.MEAL)))))
		a.list.append(Acts.act(Lang.t("Послушать разговоры"), "@talk", "", 0.0, func() -> void:
			var all := TalkScreen.rumors(q, v)
			G.snd.say(q, "talk", -2.0)
			G.say(all[randi() % all.size()])))
		if Treasure.sells(v):
			a.list.append(Acts.act(Lang.t("Купить карту клада: %d монет") % Treasure.PRICE, "chart", "", 0.0, func() -> void: pay.call(Treasure.PRICE, Treasure.sold.bind(v, q.pname))))
		var n := Tavern.guests(t).size()
		if n > 0 and int(v.get("treat", -1)) != G.sky.day():
			a.list.append(Acts.act(Lang.t("Угостить всех: %d монет") % maxi(4, n * Tavern.ALE), "coin", "put", 0.5, func() -> void: pay.call(maxi(4, n * Tavern.ALE), house.treat.bind(v, t))))
		var h := G.sky.hour()
		if h > 18.5 or h < 5.5:
			a.list.append(Acts.act(Lang.t("Переночевать: %d монет") % Tavern.ROOM, "bed", "", 0.0, func() -> void: pay.call(Tavern.ROOM, func() -> void: G.game.sleep(null, true))))
		return true

	func drive(q: Person, dt: float) -> Array:
		task = ""
		if leaving:
			round.clear()
			if _by != Vector3.INF:
				_trip = _leg(q, way[-1])
				_by = Vector3.INF
		if not round.is_empty() and inn or _by != Vector3.INF:
			return _around(q, dt)
		var go := come(q, dt)
		if not go.is_empty():
			return go
		if serve(q, dt):
			return [Vector3.ZERO, 0.0]
		var near := q.global_position.distance_to(G.player.global_position) < 5.0
		var to := G.player.global_position if near else t * Vector3(0, 0, -3.0)
		var d := Brain.to(q, to)
		q._yaw = lerp_angle(q._yaw, atan2(-d.x, -d.z), q.lag(0.1))
		task = "" if near else "cook"
		return [Vector3.ZERO, 0.0]

	## Дорога по залу: из-за стойки и вдоль прохода, а не через столы.
	func _leg(q: Person, to: Vector3) -> Trip:
		var back := t.affine_inverse()
		var a := back * q.global_position
		var b := back * to
		var pts := []
		if a.x > 0.6 and a.z > 1.3:
			pts.append_array([Vector3(0.15, 0.1, 1.62), Vector3(0, 0.1, 0.3)])
		else:
			pts.append(Vector3(0, 0.1, a.z))
		if b.x > 0.6 and b.z > 1.3:
			pts.append_array([Vector3(0, 0.1, 0.3), Vector3(0.15, 0.1, 1.62)])
		else:
			pts.append(Vector3(0, 0.1, b.z))
		pts.append(b)
		var out := PackedVector3Array()
		for p: Vector3 in pts:
			out.append(t * p)
		return Trip.walk(out)

	## Обносит гостей: кружка каждому из рук в руки.
	func _around(q: Person, dt: float) -> Array:
		if _trip:
			q.state = "walk"
			if _trip.go(q, dt):
				_trip = null
				q.stroll = 0.0
				if round.is_empty():
					_by = Vector3.INF  # вернулся за стойку
			return [Vector3.INF, 0.0]
		while not round.is_empty() and (not is_instance_valid(round[0]) or not (round[0] as Person).brain is Guest):
			round.pop_front()
		if _by != Vector3.INF and not round.is_empty() and is_same(round[0], _whom):
			var o := round[0] as Person
			var d := Brain.to(q, o.global_position)
			q._yaw = lerp_angle(q._yaw, atan2(-d.x, -d.z), 1.0 - exp(-dt * 9.0))
			q.state = "idle"
			_give += dt
			if _give > 0.7:
				_give = 0.0
				o._bowl(false)
				o.cup = true
				o._dine = 14.0
				round.pop_front()
				Tavern.hold(q, "")
				if round.is_empty():
					_trip = _leg(q, way[-1])
			return [Vector3.INF, 0.0]
		if round.is_empty():
			_trip = _leg(q, way[-1])
			_by = way[-1]
			return [Vector3.INF, 0.0]
		var s := t.affine_inverse() * (round[0] as Person).global_position
		_whom = round[0]
		_by = t * Vector3(signf(s.x) * 1.35, 0.1, s.z)
		Tavern.hold(q, "mug")
		_trip = _leg(q, _by)
		return [Vector3.INF, 0.0]


## Гость: дошёл до двери, вошёл, сел и потягивает из кружки. Закрылись - домой.
class Guest extends Inmate:
	var t: Transform3D
	var seat := 0
	var _sip := 0.0

	func label(q: Person) -> String:
		return "%s, %s" % [q.pname, Lang.t("отдыхает в таверне") if inn else Lang.t("идёт в таверну")]

	func options(_a: Acts, _q: Person) -> bool:
		return false

	func hurt(_q: Person, _who: Node3D) -> void:
		leaving = true

	func drive(q: Person, dt: float) -> Array:
		var h := G.sky.hour()
		if h < Tavern.EVENING or h > Tavern.CLOSE + float(q.seed_v % 10) * 0.05:
			if not leaving and Rim.leap(q.global_position, way[0]):
				_go(q)  # закрылись, и никто не видел, как он вышел
				if inn:
					q.global_position = way[0]
					q.reset_physics_interpolation()
				q.state = "idle"
				return [Vector3.ZERO, 0.0]
			leaving = true
		if not inn and not leaving and _trip == null and Rim.leap(q.global_position, way[0]) and Rim.blind((t * Tavern.seats()[seat]).origin):
			inn = true
		if not inn or leaving or _trip:
			q.collision_mask = 0 if _trip else G.SOLID
			return come(q, dt)
		if _sip == 0.0:
			_sip = G.rng.randf_range(0.5, 6.0)
		var s := t * Tavern.seats()[seat]
		q.collision_mask = 0
		q.velocity = Vector3.ZERO
		q.global_position = s.origin
		q._yaw = s.basis.get_euler().y
		q.state = "sit"
		_sip -= dt
		if _sip <= 0.0:
			_sip = G.rng.randf_range(16.0, 34.0)
			q._bowl(false)
			q.cup = G.rng.randf() < 0.7
			q._dine = 13.0
		return [Vector3.ZERO, 0.0]


## Местный, который вчера перебрал.
class Sleeper extends Inmate:
	var bunk: Transform3D

	func label(q: Person) -> String:
		return "%s, %s" % [q.pname, Lang.t("отсыпается")]

	func options(_a: Acts, _q: Person) -> bool:
		return true

	func drive(q: Person, dt: float) -> Array:
		if q.state != "sleep" or leaving:
			if leaving and q.state == "sleep":
				q.state = "idle"
				q._get_up()
			var go := come(q, dt)
			if not go.is_empty():
				return go
		q.lodging = Transform3D(Basis(Vector3.UP, bunk.basis.get_euler().y), bunk.origin)
		q.velocity = Vector3.ZERO
		q.state = "sleep"
		return [Vector3.ZERO, 0.0]


## Смотритель вытрезвителя.
class Nurse extends Inmate:
	var yaw := 0.0

	func label(q: Person) -> String:
		return "%s, %s" % [q.pname, Lang.t("смотритель вытрезвителя")]

	func options(a: Acts, q: Person) -> bool:
		if not inn or _trip or not _orders.is_empty():
			return true
		a.list.append(Acts.act(Lang.t("Выпить рассола"), "bowl", "put", 0.5, func() -> void: ask("mug", func() -> void:
			G.player.thirst = maxf(G.player.thirst, 75.0)
			G.player.drunk = 0.0
			G.snd.ui("drink", -4.0)
			G.say(Lang.t("%s: полегчало? И чтоб больше не попадался") % q.pname, "ok"))))
		return true

	func drive(q: Person, dt: float) -> Array:
		task = ""
		var go := come(q, dt)
		if not go.is_empty():
			return go
		if serve(q, dt):
			return [Vector3.ZERO, 0.0]
		var d := Brain.to(q, G.player.global_position)
		q._yaw = lerp_angle(q._yaw, atan2(-d.x, -d.z) if d.length() < 5.0 else yaw, q.lag(0.1))
		return [Vector3.ZERO, 0.0]


## Палач: стоит у плахи, пока читают приговор, и торгуется.
class Headsman extends Inmate:
	var house: Tavern
	var yaw := 0.0

	func label(q: Person) -> String:
		return "%s, %s" % [q.pname, Lang.t("палач")]

	func options(a: Acts, q: Person) -> bool:
		if house.show.is_empty():
			return true
		var pay := Jail.ransom()
		if pay.is_empty():
			a.label += "\n" + Lang.t("Отпущу осуждённого за материал деревне, мерок: %d") % int(Jail.RANSOM)
			return true
		a.list.append(Acts.act(Lang.t("Выкупить осуждённого: %s") % ", ".join(pay.map(func(e: Array) -> String: return "%s %d" % [Lang.low(Items.title(e[0])), e[1]])), pay[0][0], "put", 0.6, func() -> void:
			if Complement.crowded(G.folk.squad):
				G.say(Lang.t("Больше людей не прокормить"), "bad")
				return
			house.buy_out(q.village, pay)
			G.say(Lang.t("%s: твоя взяла, забирай. В эту деревню ему хода нет") % q.pname, "ok")))
		return true

	func _go(q: Person) -> void:
		super(q)
		outward = true

	func drive(q: Person, dt: float) -> Array:
		tool = "axe_iron"
		var go := come(q, dt)
		if not go.is_empty():
			return go
		q._yaw = yaw
		return [Vector3.ZERO, 0.0]


## Осуждённый: стоит на помосте, опустив голову.
class Doomed extends Inmate:
	var yaw := 0.0

	func label(q: Person) -> String:
		return "%s, %s" % [q.pname, Lang.t("осуждён")]

	func options(_a: Acts, _q: Person) -> bool:
		return true

	func _go(q: Person) -> void:
		super(q)
		outward = true

	func drive(q: Person, dt: float) -> Array:
		var go := come(q, dt)
		if not go.is_empty():
			return go
		q._yaw = yaw
		return [Vector3.ZERO, 0.0]


## Зевака у верёвки.
class Onlooker extends Brain:
	var house: Tavern
	var at := Vector3.ZERO
	var face := Vector3.ZERO
	var _late := 0.0

	func label(q: Person) -> String:
		return "%s, %s" % [q.pname, Lang.t("слушает приговор")]

	func drive(q: Person, dt: float) -> Array:
		if house.show.is_empty():
			done = true
			return [Vector3.ZERO, 0.0]
		var v := Brain.to(q, at)
		_late += dt
		if v.length() > 0.9 and _late < 40.0:
			return [v.normalized(), 2.2]
		var d := Brain.to(q, face)
		q._yaw = lerp_angle(q._yaw, atan2(-d.x, -d.z), q.lag(0.1))
		return [Vector3.ZERO, 0.0]
