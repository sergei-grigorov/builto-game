class_name Lumber
extends RefCounted
## Лесоповал: двое-трое из деревни уходят в лес на несколько дней, ставят лагерь, валят деревья, складывают брёвна впрок и
## сплавляют их домой. Если лес у воды, туда и обратно идут караваном плотов: шалаш, костёр, припасы, а домой - ещё и брёвна. Вдали от игрока это только счёт брёвен по дням, рядом - живые люди, куча и костёр.

const SHOW := 85.0
const DAILY := 7.0  # брёвен в сутки на человека
const EACH := 8  # столько запасают на каждого и везут домой
const EVERY := 5.0  # суток между вылазками одной деревни

var list: Array = []  # {id, v, at, n, logs, stop, stage, a, b, raft, last, t}
var _men: Dictionary = {}
var _heaps: Dictionary = {}
var _tick := 10.0
var _seek := false  # лес для вылазки сейчас ищет рабочий поток


func tick(dt: float) -> void:
	_tick -= dt
	for c: Dictionary in list.duplicate():
		_step(c, dt)
	if _tick > 0.0:
		return
	_tick = 15.0
	if _seek or list.size() > 4 or G.sky.hour() < 6.5 or G.sky.hour() > 14.0:
		return
	for v in G.folk.around(G.player.global_position, 1, true):
		if _wants(v):
			# Лес ищет рабочий поток: полсотни мест с дорогой по воде от каждого - это заметный рывок.
			_seek = true
			v.cut_at = G.sky.time
			var full := _camps() + _worn
			var at := {"p": v.p}
			G.job(func() -> void:
				var f := forest(at, full)
				(func() -> void:
					_seek = false
					if not v.has("cut"):
						_depart(v, f)).call_deferred(), true)
			return


## Пора ли за лесом. Стройка ждёт брёвен, а рядом вырублено - идут, едва отдохнув.
func _wants(v: Dictionary) -> bool:
	if not v.born or not v.style in ["wood", "stone", "tent"] or int(v.pop) < 3 or v.has("cut") or float(v.get("pile", 0.0)) >= 14.0:
		return false
	var ago := G.sky.time - float(v.get("cut_at", -99.0))
	if v.get("bare", false):
		return ago > (0.6 if not (v.queue as Array).is_empty() else EVERY * 0.5)
	if not (v.queue as Array).is_empty():
		return false  # лес рядом есть, а дома стройка: впрок ходят потом
	return int(v.pop) > 4 and v.style != "tent" and ago > EVERY and G.rng.randf() < 0.05


var _worn: Array = []  # места, где уже всё вырублено: [точка, радиус]


## Куда пойдут: в лес, лучше к воде, по которой брёвна сплавляют домой. full - занятые места: [точка, радиус].
static func forest(v: Dictionary, full: Array = _camps()) -> Dictionary:
	var f := _wood(v, full, 120.0, 5.0)
	if f.is_empty():
		f = _wood(v, full, 370.0, 11.0)
	return f if not f.is_empty() else LogTrip.beyond(v.p)  # леса в округе нет - уйдут далеко, и ждать их дольше


static func _wood(v: Dictionary, full: Array, from: float, step: float) -> Dictionary:
	var best := {}
	var bs := 1e9
	for i in 48:
		var a := i * 2.4
		var r := from + i * step
		var p: Vector3 = v.p + Vector3(cos(a), 0, sin(a)) * r
		if not Exodus.land(p.x, p.z) or not G.world.biome(p.x, p.z) in [2, 3, 4]:
			continue
		var s := G.folk._slope(p, 5.0)
		if s.y - s.x > 2.6 or full.any(func(q: Array) -> bool: return (q[0] as Vector2).distance_to(G.flat(p)) < float(q[1])):
			continue
		p.y = G.world.top(p.x, p.z)
		var way := Rafting.route(p, v.p)
		var c := r * 0.1 + (0.0 if not way.is_empty() else 40.0) + (s.y - s.x) * 4.0
		if way.is_empty() and not Exodus._dry(p, v.p):
			continue
		if c < bs:
			bs = c
			best = {"at": p, "way": way}
	return best


## Где уже стоит чей-то лагерь или его остатки: шалаш в шалаш не ставят.
static func _camps() -> Array:
	var out := []
	var camp: Dictionary = G.folk.squad.camp
	if not camp.is_empty():
		out.append([G.flat(camp.at), 22.0])
	for s: Dictionary in G.folk.exodus.stops:
		if int(s.huts) > 0:
			out.append([G.flat(G.vec(s.at)), 16.0])
	return out


func start(v: Dictionary) -> Dictionary:
	return _depart(v, forest(v))


func _depart(v: Dictionary, f: Dictionary) -> Dictionary:
	v.cut_at = G.sky.time
	v.erase("bare")
	if f.is_empty():
		return {}
	if not f.has("deep") and LogTrip.trees(f.at, 60.0).size() < 8:
		_worn.append([G.flat(f.at), 60.0])  # лес только на карте: поищут другой
		v.cut_at = -99.0
		v.bare = true
		return {}
	var who := Kin.pick(v, 99, true)
	# Один плотник или кузнец остаётся дома: заложат дом - будет кому строить.
	var keep := who.filter(func(i: int) -> bool: return Kin.of(v).any(func(r: Dictionary) -> bool: return int(r.i) == i and str(r.get("r", "")) in Crew.MASTERS))
	if not keep.is_empty() and who.size() > 1:
		who.erase(keep[0])
	who = who.slice(0, clampi(int(v.pop) / 4 + 1, 1 if int(v.pop) < 5 else 2, 3))
	var n := who.size()
	if n < 1:
		return {}
	var c := {"who": who, "id": randi() & 0xffffff, "v": v.id, "at": G.arr(f.at), "n": n, "logs": 0.0, "stage": "work", "last": G.sky.time, "t": G.sky.time, "stop": "", "road": G.flat((f.at as Vector3) - v.p).length() / LogTrip.PACE}
	if f.has("deep"):
		c.deep = true
	elif (f.way as Dictionary).is_empty():
		c.stop = G.folk.exodus._pitch(f.at, 1 if n < 3 else 2)
	else:
		c.a = G.arr(f.way.a)
		c.b = G.arr(f.way.b)
		c.stage = "float"  # лагерь встанет, когда доплывут
		c.raft = Caravan.make([f.way.b, f.way.a], ["tent", "fire", "goods"], n)
	list.append(c)
	v.cut = c.id
	if G.folk._live.has(v.id):
		# Уходят настоящие жители: в деревне на столько же меньше, пока не вернутся.
		for k in n:
			var q := Kin.body(v, who[k])
			if q and q.brain == null and not q.kid and not q.guest:
				q._drop_steps()
				var w := Woodsman.new()
				w.cut = c
				w.host = self
				w.i = k
				w.ghost = true
				q.brain = w
				q.guest = true
				(_men.get_or_add(c.id, []) as Array).append(q)
	return c


func _step(c: Dictionary, dt := 0.0) -> void:
	var v: Dictionary = G.folk.villages.get(c.v, {})
	if v.is_empty():
		list.erase(c)
		return
	var gone := maxf(0.0, G.sky.time - float(c.last))
	var sun := maxf(0.0, LogTrip._sun(G.sky.time) - LogTrip._sun(float(c.last))) * Sky3D.DAY
	c.last = G.sky.time
	var f: Dictionary = c.get("raft", {})
	var afloat: bool = c.stage in ["float", "haul"] and not f.is_empty()
	var at := Caravan.head(f) if afloat else G.vec(c.at)
	if not f.is_empty():
		G.folk.caravan.draw(f, dt, Lang.t("Лесорубы деревни %s") % v.name)
	var near := G.flat(at).distance_to(G.flat(G.player.global_position)) < SHOW
	var men: Array = (_men.get(c.id, []) as Array).filter(func(q: Variant) -> bool: return is_instance_valid(q))
	if near and (c.stage == "work" or afloat) and men.size() < int(c.n):
		# Кто отстал в дороге и пропал из виду, тот уже на месте.
		men = _show(c, v, at, men)
	elif not near and not men.is_empty() and men.all(func(q: Person) -> bool: return q.global_position.distance_to(G.player.global_position) > SHOW + 15.0):
		for q: Person in men:
			if q.brain is Woodsman:
				q.brain.done = true
		_men.erase(c.id)
	_heap(c, v, at, G.flat(G.vec(c.at)).distance_to(G.flat(G.player.global_position)) < SHOW and c.stage != "float")
	if afloat:
		if G.folk.caravan.step(f, dt):
			for q: Person in men:
				if q.brain is Woodsman:
					G.folk.caravan.land(f, q, (q.brain as Woodsman).i)
			c.t = G.sky.time
			if c.stage == "float":
				c.stage = "work"
				c.stop = G.folk.exodus._pitch(G.vec(c.at), 1 if int(c.n) < 3 else 2)
			else:
				c.stage = "unload"
	elif c.stage == "unload":
		# Рядом брёвна сносят люди, вдали - время.
		var left := 0
		for r: Dictionary in f.rafts:
			left += int(r.load.get("log", 0))
		if left <= 0 and men.all(func(q: Person) -> bool: return q._steps.is_empty()) or not near and G.sky.time - float(c.t) > 0.03 or G.sky.time - float(c.t) > 0.2:
			G.folk.caravan.drop(f)
			finish(c, v)
	elif c.stage == "work":
		# Рядом с игроком брёвна приносят сами люди.
		if not near and men.is_empty():
			if float(c.get("road", 0.0)) > 0.0 and f.is_empty():
				c.road = float(c.road) - sun  # ещё в пути
			else:
				_far_work(c, gone)
		if float(c.logs) >= EACH * int(c.n) and G.sky.hour() > 7.0 and G.sky.hour() < 17.0 or G.sky.time - float(c.t) > 6.0:
			c.stage = "haul"
			c.t = G.sky.time
			if not f.is_empty():
				_lade(c, f)
			c.k = 0.0
			for s: Dictionary in G.folk.exodus.stops:
				if s.id == c.stop:
					s.live = false
					s.t = G.sky.time
					s.cut = int(c.logs)
	elif c.stage == "haul":
		_walk_home(c, v, men, sun)


## Вдали деревья валят по счёту, но каждое настоящее: на его месте останется пень.
func _far_work(c: Dictionary, gone: float) -> void:
	var n := gone * DAILY * int(c.n)
	c.logs = float(c.logs) + n
	c.owe = float(c.get("owe", 0.0)) + n  # засчитано, а дерево ещё не упало
	while not c.has("deep") and float(c.owe) >= 3.0:
		var all := LogTrip.trees(G.vec(c.at), 60.0).filter(func(it: Dictionary) -> bool: return not G.flora._near.has(Flora.cell(it.p)))
		if all.is_empty():
			# Больше валить нечего: с чем есть, с тем и домой.
			c.logs = maxf(0.0, float(c.logs) - float(c.owe))
			c.owe = 0.0
			_worn.append([G.flat(G.vec(c.at)), 60.0])
			c.t = -99.0
			return
		G.flora.fell_far(all[0])
		c.owe = float(c.owe) - 3.0


## Домой пешком: вдали по часам, у деревни на глазах у игрока - ногами, со стороны леса и с бревном на плече.
func _walk_home(c: Dictionary, v: Dictionary, men: Array, sun: float) -> void:
	var a := G.vec(c.at)
	var b: Vector3 = v.fire
	var way := maxf(1.0, G.flat(b - a).length())
	# Кого по дороге отвлекло другое дело (набег, суд, похороны), тот дойдёт сам: артель ждёт только своих.
	var busy := not men.is_empty()
	men = men.filter(func(q: Person) -> bool: return q.brain is Woodsman)
	if busy and men.is_empty():
		if G.sky.time - float(c.t) > 2.0:
			finish(c, v)
		return
	if not men.is_empty():
		c.seen = true
		if men.all(func(q: Person) -> bool: return (q.brain as Woodsman)._home and q._steps.is_empty()) or G.sky.time - float(c.t) > 2.0:
			finish(c, v)
			return
		if not men.all(func(q: Person) -> bool: return q.global_position.distance_to(G.player.global_position) > LogTrip.HIDE and not Brain.seen(q.global_position + Vector3(0, 1, 0), 160.0)):
			return
		c.k = maxf(float(c.get("k", 0.0)), minf(way, G.flat((men[0] as Person).global_position - a).length()))
		for q: Person in men:
			q._drop_steps()
			G.folk.people.erase(q)
			q.queue_free()
		_men.erase(c.id)
		return
	var p := a.lerp(b, clampf(float(c.get("k", 0.0)) / way, 0.0, 1.0))
	p.y = G.world.top(p.x, p.z)
	var me := G.player.global_position
	if G.flat(p - me).length() < LogTrip.SHOW and G.folk._live.has(v.id):
		c.shy = int(c.get("shy", 0)) + 1
		var from := LogTrip.aside(p, me, b, int(c.shy) / 60)
		if from != Vector3.INF:
			c.shy = 0
			c.near = true  # последний отрезок идут ногами
			_show(c, v, from)
		return
	c.k = float(c.get("k", 0.0)) + sun * LogTrip.PACE
	if float(c.k) >= way:
		finish(c, v)


## Собрались домой: брёвна на грузовой плот под завязку, из остальных вяжут ещё плоты. Они и сами - брёвна.
static func _lade(c: Dictionary, f: Dictionary) -> void:
	Caravan.turn_back(f)
	var left := int(c.logs)
	var most := LogRaft.fits("log", {}, 1)
	var rafts: Array = (f.rafts as Array).filter(func(r: Dictionary) -> bool: return r.kind in ["tent", "fire"])
	while left > 0 and rafts.size() < 5:
		var n := mini(left, most)
		var spare: bool = rafts.size() < (f.rafts as Array).size()  # плот из-под припасов уже есть
		left -= n + (0 if spare else LogRaft.LOGS)
		rafts.append({"kind": "", "n": LogRaft.LOGS if spare else 0, "tie": 2 if spare else 0, "load": {"log": n}})
	f.rafts = rafts
	f.stage = "tie" if rafts.any(func(r: Dictionary) -> bool: return int(r.tie) < 2) else "go"
	f.t = G.sky.time


## Откуда берут брёвна на плоты: дома - из кучи стройки, в лесу - из своей.
func wood(c: Dictionary) -> Vector3:
	if c.stage == "haul":
		return pile_at(c)
	var crew: Variant = G.folk.villages[c.v].get("crew")
	return (crew as Crew).store() if is_instance_valid(crew) and (crew as Crew).raw() == "log" and (crew as Crew).pile > 1.0 else Vector3.INF


## Брёвна дома: ложатся в кучу стройки.
func finish(c: Dictionary, v: Dictionary) -> void:
	list.erase(c)
	v.erase("cut")
	var n := int(c.logs)
	var crew: Variant = v.get("crew")
	var had: float = (crew as Crew).pile if is_instance_valid(crew) else float(v.get("pile", 0.0))
	# Сколько срубили, столько и легло в запас: лишнего не пропадает.
	had = had + n * Crew.STEP if v.style != "stone" else maxf(had, minf(Crew.ROOM, had + n))
	if is_instance_valid(crew):
		(crew as Crew).pile = had
	v.pile = had
	for q: Variant in _men.get(c.id, []):
		if is_instance_valid(q) and (q as Person).brain is Woodsman:
			_rejoin(v, q)
	_men.erase(c.id)
	_heap(c, v, G.vec(c.at), false)
	if G.folk._live.has(v.id):
		G.folk._people(v)


## Дошёл до дома: дальше живёт обычной жизнью, а не пропадает у всех на глазах.
func _rejoin(v: Dictionary, q: Person) -> void:
	q.brain.done = true
	if G.flat(q.global_position - (v.fire as Vector3)).length() > 70.0 or not G.folk._live.has(v.id):
		return
	q.brain.ghost = false
	q.guest = false
	var homes := G.folk.elder.vacant(v, G.folk.dwellings(v))
	q.home = (homes[q.index % homes.size()] if not homes.is_empty() else v.fire + Vector3(2, 0, 0)) + Vector3(0, 0.4, 0)
	q.job = G.folk._job(v, q.role, q.index)


func _show(c: Dictionary, v: Dictionary, at: Vector3, men := []) -> Array:
	for i in int(c.n):
		if men.size() >= int(c.n) or men.any(func(q: Person) -> bool: return q.brain is Woodsman and (q.brain as Woodsman).i == i):
			continue
		var no := int((c.who as Array)[i]) if i < (c.get("who", []) as Array).size() else 406 + i
		if Kin.body(v, no):
			continue  # ещё в дороге
		var w := Woodsman.new()
		w.cut = c
		w.host = self
		w.i = i
		var p := at + Vector3(cos(i * 2.0), 0, sin(i * 2.0)) * 2.0
		if c.stage in ["float", "haul"] and c.has("raft"):
			if c.raft.stage == "tie":
				p = G.folk.caravan._dry(c.raft, at, 0) + Vector3(i * 1.2, 0, 0)
			else:
				G.folk.caravan.aboard(c.raft, i)
		men.append(Brain.spawn(v, no, "builder", p, w))
	_men[c.id] = men
	return men


func pile_at(c: Dictionary) -> Vector3:
	var p := G.vec(c.at) + Vector3(-3.4, 0, 2.2)
	p.y = G.world.top(p.x, p.z)
	return p


func _heap(c: Dictionary, v: Dictionary, _at: Vector3, near: bool) -> void:
	var h: Variant = _heaps.get(c.id)
	if not near:
		if is_instance_valid(h):
			(h as Node).queue_free()
		_heaps.erase(c.id)
		return
	if not is_instance_valid(h):
		var s := Yarding.new()
		s.v = v
		s.at = pile_at(c)
		s.cut = c
		h = SitePile.new(s)
		G.folk.add_child(h)
		_heaps[c.id] = h
	(h as SitePile).show_pile("log", float(c.logs) * Crew.STEP)


## Кто из этой деревни сейчас в лесу.
func away(v: Dictionary) -> Array:
	for c: Dictionary in list:
		if c.v == v.id:
			return (c.get("who", []) as Array).map(func(i: Variant) -> int: return int(i))  # из записи номера приходят дробными
	v.erase("cut")
	return []


func save() -> Array:
	return list


func restore(a: Array) -> void:
	list = a


## Хозяин кучи на лесоповале: то же, что артель у стройки.
class Yarding extends RefCounted:
	var v: Dictionary
	var at: Vector3
	var cut: Dictionary

	func raw() -> String:
		return "log"

	func store() -> Vector3:
		return at

	func gift(st: Dictionary) -> void:
		var n := Gifts.pieces(st)
		cut.logs = float(cut.logs) + n
		n = G.folk.outcry.honest(v, st.id, n)
		G.folk.thanks(v, n * float(Gifts.WORTH.get(st.id, 0.0)) * Gifts.FAME * clampf(1.0 - int(v.rep) / 140.0, 0.3, 1.3), "stuff")


## Лесоруб: валит, носит, вечером у костра, ночью в шалаше, потом на плоту домой.
class Woodsman extends Brain:
	var cut: Dictionary
	var host: Lumber
	var i := 0
	var _wait := 0.0
	var _home := false
	var _late := 0.0  # сколько не может добраться до лежанки

	func label(q: Person) -> String:
		return Lang.t("%s, лесоруб из деревни %s") % [q.pname, G.folk.villages[cut.v].name] + "\n" + (Lang.t("Идём плотами в лес за брёвнами") if cut.stage == "float" else Lang.t("Сплавляем брёвна домой") if cut.stage in ["haul", "unload"] else Lang.t("Готовим лес впрок, брёвен: %d") % int(cut.logs))

	func hurt(q: Person, who: Node3D) -> void:
		if who == G.player:
			Feud.add(q, 1)
			q.village.rep = int(q.village.rep) - 15
			if q.hp <= 0.0:
				cut.n = maxi(0, int(cut.n) - 1)
			G.folk.gossip.bad(q.village, "hit", 15, true)

	func drive(q: Person, dt: float) -> Array:
		var at := G.vec(cut.at)
		var h := G.sky.hour()
		var f: Dictionary = cut.get("raft", {})
		bound = Vector3.INF
		if cut.stage in ["float", "haul"] and not f.is_empty():
			if f.stage != "tie" and not q._steps.is_empty():
				q._drop_steps()
			if q._steps.is_empty():
				return G.folk.caravan.serve(f, q, i, host.wood(cut))
		if cut.stage == "unload" and q._steps.is_empty():
			_unload(q, f)
		if not q._steps.is_empty():
			if (h > 20.5 or h < 5.5) and not q._steps[0].has("ride"):
				q._drop_steps()
			else:
				var d := q._follow(dt)
				return [d, (1.4 if q._load.visible else 1.9) if d != Vector3.ZERO and d != Vector3.INF else 0.0]
		if _home:
			return [Vector3.ZERO, 0.0]  # донёс: ходку закрывает Lumber
		if cut.stage == "unload":
			return [Vector3.ZERO, 0.0]
		if Brain.to(q, at).length() > 60.0 and cut.stage == "work":
			q.state = "walk"
			bound = at
			return [Brain.to(q, at).normalized(), 2.2]
		if cut.stage == "haul" and cut.has("near"):
			_home = true
			var crew: Variant = G.folk.villages[cut.v].get("crew")
			var to: Vector3 = (crew as Crew).store() if is_instance_valid(crew) else G.folk.villages[cut.v].fire
			q._steps = [{"go": to + Vector3(cos(i * 2.0), 0, sin(i * 2.0)), "r": 2.4, "do": "drop", "t": 0.7, "face": to, "carry": "log", "wait": 400.0, "fn": func() -> void: G.snd.at("place_wood", to, -4.0)}]
			q._on = false
			q._left = 0.0
			return [Vector3.ZERO, 0.0]
		if cut.stage == "haul":
			_home = true
			var v: Dictionary = G.folk.villages[cut.v]
			if cut.has("a"):
				var side := (G.vec(cut.b) - G.vec(cut.a)).normalized().cross(Vector3.UP) * (i - 1) * 2.2
				q._steps = [{"go": host.pile_at(cut), "r": 2.4, "do": "lift", "t": 1.5 + i * 3.0, "carry": "", "fn": Callable()}, {"go": G.vec(cut.a) + side, "r": 2.8, "do": "drop", "t": 1.4, "carry": "log", "fn": Callable()}, Rafting.ride(G.vec(cut.a) + side, G.vec(cut.b) + side, 5)]
			else:
				q._steps = [{"go": host.pile_at(cut), "r": 2.4, "do": "lift", "t": 1.5 + i, "carry": "", "fn": Callable()}, {"go": v.fire, "r": 8.0, "do": "drop", "t": 1.0, "carry": "log", "wait": 400.0, "fn": Callable()}]
			q._on = false
			q._left = 0.0
			return [Vector3.ZERO, 0.0]
		if h > 21.5 or h < 5.4:
			var beds: Array = (host_stops().get("ids", []) as Array).filter(func(k: int) -> bool: return G.build.parts.has(k) and (G.build.parts[k] as Build.Piece).item == "bedroll")
			if i < beds.size():
				var b: Build.Piece = G.build.parts[beds[i]]
				_late += dt
				if Brain.to(q, b.xf.origin).length() > 1.3 and q.state != "sleep" and _late < 25.0:
					q.state = "walk"
					return [Brain.to(q, b.xf.origin).normalized(), 1.4]
				_late = 0.0
				q.lodging = Berth.lie(b)
				q.home = q.global_position
				q.state = "sleep"
				return [Vector3.ZERO, 0.0]
		if h > 18.6 or h < 6.4 or h > 12.0 and h < 12.7 or Folk.storm():
			var seat := at + Vector3(cos(i * 1.9 + 1.0), 0, sin(i * 1.9 + 1.0)) * 1.8
			if Brain.to(q, seat).length() > 0.7:
				q.state = "walk"
				return [Brain.to(q, seat).normalized(), 1.4]
			if q.state != "sit":
				q.dine(18.0)
			q.state = "sit"
			q._yaw = atan2(-Brain.to(q, at).x, -Brain.to(q, at).z)
			return [Vector3.ZERO, 0.0]
		if q.state in ["sleep", "sit"]:
			q._get_up()
			q.state = "idle"
		_wait -= dt
		if _wait <= 0.0:
			_wait = 3.0
			_fell(q, at)
		return [Vector3.ZERO, 0.0]

	## С плота в кучу стройки, пока есть что нести.
	func _unload(q: Person, f: Dictionary) -> void:
		for r: Dictionary in f.get("rafts", []):
			var n := mini(2, int(r.load.get("log", 0)))
			if n < 1:
				continue
			r.load.log = int(r.load.log) - n
			var k: int = (f.rafts as Array).find(r)
			var p: Vector3 = G.folk.caravan.spot(f, k)[0]
			var crew: Variant = G.folk.villages[cut.v].get("crew")
			var to: Vector3 = (crew as Crew).store() if is_instance_valid(crew) else G.folk.villages[cut.v].fire
			q._steps = [{"go": G.folk.caravan._dry(f, p, 1), "r": 2.2, "do": "lift", "t": 1.0, "face": p, "carry": "", "fn": func() -> void: G.snd.at("place_wood2", p, -8.0)},
				{"go": to, "r": 2.4, "do": "drop", "t": 0.7, "face": to, "carry": "log", "wait": 90.0, "fn": func() -> void: G.snd.at("place_wood", to, -4.0)}]
			q._on = false
			q._left = 0.0
			return

	func host_stops() -> Dictionary:
		return G.folk.exodus._seen.get(cut.stop, {})

	## Ближайшее дерево у лагеря: свалить, отнести бревно в кучу, на место срубленного посадить новое.
	func _fell(q: Person, at: Vector3) -> void:
		var best := {}
		var bs := 46.0
		for k: Vector2i in G.flora._near:
			if G.flat(Vector3((k.x + 0.5) * Flora.CELL, 0, (k.y + 0.5) * Flora.CELL) - at).length() > 60.0:
				continue
			for it: Dictionary in G.flora._near[k].items:
				var d: Dictionary = FloraDefs.LIST[it.k]
				if d.t != "tree" or float(d.len) <= 0.0 or d.log == "" or G.flora.gone.has(it.id) or it.get("young", false) or it.has("busy") or G.flat(it.p - at).length() < 7.0 or G.flat(it.p - G.player.global_position).length() < 5.0:
					continue
				var s := G.flat(it.p - q.global_position).length()
				if s < bs:
					bs = s
					best = it
		if best.is_empty():
			return
		var it: Dictionary = best
		it.busy = true
		var heap := host.pile_at(cut)
		q._steps = [{"go": it.p + ((at - it.p) * Vector3(1, 0, 1)).normalized() * 0.9, "r": 1.4, "do": "chop", "t": 40.0, "face": it.p, "carry": "", "undo": func() -> void: it.erase("busy"), "each": func() -> bool:
				return G.flora.gone.has(it.id) or not G.flora._near.has(Flora.cell(it.p)) or G.flora.chop(it, q.global_position, 2.3, true) <= 0.0, "fn": Callable()},
			{"go": it.p, "r": 3.0, "do": "lift", "t": 6.0, "face": it.p, "carry": "", "fn": func() -> void:
				# Уносит то, что упало с этого дерева.
				for b: Node in G.loose.get_children():
					if b is LooseItem and str((b as LooseItem).st.id).begins_with("log") and (b as LooseItem).global_position.distance_to(it.p) < 14.0 and b.has_meta("own") and not b.is_queued_for_deletion():
						b.queue_free()
						break},
			{"go": heap, "r": 2.2, "do": "drop", "t": 0.7, "face": heap, "carry": "log", "fn": func() -> void:
				cut.logs = float(cut.logs) + 2.0
				G.snd.at("place_wood", heap, -4.0)}]
		var p := Rafting.replant(it)
		if not p.is_empty():
			q._steps.append(p)
		q._on = false
		q._left = 0.0
