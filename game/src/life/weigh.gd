class_name Weigh
## Якорная работа. Якорь не поднимается и не падает от одного слова: к нему подходят, выбирают канат в несколько рук или отдают его.
## Чем глубже и тяжелее судно, тем дольше, а чем больше людей, тем быстрее. Лодку держит верёвка: её отвязывают сразу.

const ALONE := 2.4  # сколько человеко-секунд даёт один рывок самого игрока
const LATE := 45.0  # люди есть, а дойти не могут: дольше этого судно не держим


static func anchors(v: Vehicle) -> Array:
	return v.sort("form:mech").filter(func(p: Build.Piece) -> bool: return p.data.has("kind") and str(p.data.kind).begins_with("anchor"))


## Лодка и судно без якоря: стоят на верёвке.
static func light(v: Vehicle) -> bool:
	return v._len < Vehicle.BOAT or not v._afloat or anchors(v).is_empty()


## Кто станет выбирать по приказу игрока.
static func crew(v: Vehicle) -> Array:
	var s := G.folk.fleet.of(v)
	if s == null:
		return []
	return s.mates.filter(func(m: Dictionary) -> bool: return s.person(m) != null and _able(m))


static func _able(m: Dictionary) -> bool:
	return not m.get("out", false) and not m.has("held") and not m.get("sick", false)


## Приказ: up - поднять, иначе отдать. Возвращает, что сказать.
static func order(v: Vehicle, up: bool) -> String:
	if v.moored != up:
		v.weigh = {}
		return ""
	if light(v):
		v.moored = not up
		G.snd.at("metal", v.global_position)
		return Lang.t("Якорь поднят") if up else Lang.t("Стоим на якоре")
	if crew(v).is_empty():
		return Lang.t("Выбирать якорь некому: он висит в носу, подойди к нему сам") if up else Lang.t("Отдать якорь некому: он висит в носу, подойди к нему сам")
	begin(v, up)
	return Lang.t("Есть поднять якорь! Люди пошли к канату") if up else Lang.t("Есть отдать якорь!")


static func begin(v: Vehicle, up: bool) -> void:
	if not v.weigh.is_empty() and v.weigh.up == up:
		return
	var p: Build.Piece = anchors(v)[0]
	var at := v.global_transform * p.xf.origin
	var deep := clampf(G.water.level(at) - G.world.height(at.x, at.z), 1.0, 40.0)
	v.weigh = {"up": up, "k": 0.0, "need": (6.0 + deep * 1.2) * maxf(1.0, v._len / 12.0), "at": p.xf.origin, "t": Time.get_ticks_msec(), "men": [], "spots": []}


## Сколько рук помещается у каната.
static func most(v: Vehicle) -> int:
	return clampi(2 + int(v._len / 8.0), 2, 9)


## Потянуть: work - человеко-секунды.
static func pull(v: Vehicle, work: float) -> void:
	if v.weigh.is_empty():
		return
	v.weigh.k = minf(1.0, float(v.weigh.k) + work / float(v.weigh.need))
	if float(v.weigh.k) >= 1.0:
		_end(v)


static func _end(v: Vehicle) -> void:
	var up: bool = v.weigh.up
	v.weigh = {}
	v.moored = not up
	v.sleeping = false
	if not up:
		v.driven = false
	if G.player.deck == v or G.player.vehicle == v:
		G.say(Lang.t("Якорь поднят") if up else Lang.t("Стоим на якоре"), "ok")


## Место номера i у каната, в осях судна: рядом с якорем, лицом к борту, друг за другом.
static func spot(v: Vehicle, i: int) -> Dictionary:
	var w := v.weigh
	while (w.spots as Array).size() <= i:
		var n: int = w.spots.size()
		var a: Vector3 = w.at
		var side := signf(a.x) if absf(a.x) > 0.1 else 1.0
		var want := Vector3(a.x - side * (0.75 + 0.5 * (n % 2)), 0, a.z + 0.62 * (n / 2 if n % 4 < 2 else n / 2) + 0.2)
		w.spots.append(Mate.on_deck(v, want))
	var at: Vector3 = w.spots[i]
	return {"at": at, "yaw": 0.0}


## Свой человек: занят ли он якорем. Зовёт Mate каждый кадр.
static func mate(b: Mate, q: Person, dt: float) -> bool:
	var v := b.ship
	if v.weigh.is_empty():
		if b.weighing:
			b.weighing = not b._walk(q, b._station_now(), dt)
			if not b.weighing:
				b._goal = {}
				b._post = {}
		return b.weighing
	var w := v.weigh
	var men: Array = w.men
	var i := -1
	for k in men.size():
		if is_same(men[k], b.m):
			i = k
	if i < 0:
		if not _able(b.m) or men.size() >= most(v) or b.m.role == "helm" and crew(v).size() > 1:
			return false
		i = men.size()
		men.append(b.m)
	b.weighing = true
	if not b._walk(q, spot(v, i), dt):
		return true
	q.state = "work"
	b.task = "haul"
	# Отдать якорь - дело одного: снял стопор, и канат пошёл.
	pull(v, dt * b.s.pace(v) if w.up else dt * float(w.need) / 1.2)
	return true


## Чужая команда уходит со стоянки сама. true - ещё выбирают, судно стоит.
static func holds(v: Vehicle, men: Array) -> bool:
	if not v.moored:
		return false
	var near := men.filter(func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Person).dead and (q as Person).brain is Harbor.Hand)
	if light(v) or near.is_empty():
		v.moored = false
		v.weigh = {}
		return false
	begin(v, true)
	if Time.get_ticks_msec() - int(v.weigh.t) > LATE * 1000.0:
		_end(v)
		return false
	return true


## Чужой матрос у якоря: см. Harbor.Hand.
static func sailor(b: Harbor.Hand, q: Person, dt: float) -> bool:
	var v := b.ship
	if v.weigh.is_empty():
		return false
	var men: Array = v.weigh.men
	var i := men.find(b)
	if i < 0:
		if men.size() >= most(v) or b.helm:
			return false
		i = men.size()
		men.append(b)
	if b.go(q, spot(v, i), dt):
		q.state = "work"
		b.task = "haul"
		pull(v, dt)
	return true


## Сам у якоря: рывок за рывком.
static func acts(a: Acts, v: Vehicle) -> void:
	if light(v):
		a.list.append(Acts.act(Lang.t("Поднять якорь") if v.moored else Lang.t("Отдать якорь"), "anchor", "saw", 0.6, func() -> void:
			if not G.folk.seize.stops(v):
				order(v, v.moored)))
	elif v.moored:
		if not v.weigh.is_empty():
			a.label += Lang.t("\nКанат выбран на %d%%") % int(float(v.weigh.k) * 100.0)
		a.list.append(Acts.act(Lang.t("Выбирать якорь"), "anchor", "saw", 0.6, func() -> void:
			if not is_instance_valid(v) or not v.moored or G.folk.seize.stops(v):
				return
			begin(v, true)
			G.player.energy = maxf(0.0, G.player.energy - 1.5)
			pull(v, ALONE), true))
	else:
		a.list.append(Acts.act(Lang.t("Отдать якорь"), "anchor", "saw", 0.6, func() -> void:
			if is_instance_valid(v) and not G.folk.seize.stops(v):
				v.weigh = {}
				v.moored = true
				v.driven = false))
