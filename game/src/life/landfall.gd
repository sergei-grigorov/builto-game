class_name Landfall
extends RefCounted
## Похоронить на берегу. Старший спрашивает один раз, на берег или в море. Велели на берег - судно идёт к ближнему и отдаёт якорь. С рейда
## тело спускают на верёвках в шлюпку, у причала и у крутого берега несут по сходням. Дальше обычная могила отряда, см. Farewell.Rite,
## и все возвращаются на судно. Молчит капитан до утра, штормит, не на чем или некому везти - провожают в море.

const FAR := 1100.0  # дальше этого берег не ищут: полсуток хода
const PARTY := 5  # гребцы и двое с лопатами
const GAP := 2.0  # между теми, кто несёт
const NEXT := 1.2  # и между теми, кто идёт следом

var d: Burial.Deck
var seek := {}  # {way: пусто - берега нет, {at - где встать}}
var at := Vector3.INF  # место на берегу
var boat: Hearse = null
var party: Array = []
var road: Array[Vector3] = []  # по сходням, в осях судна
var gang: Brow = null
var why := ""  # чего сейчас ждут: видно в проверках
var _sent := false
var _idle := 0  # сколько раз подряд видели, что велели идти, а судно к берегу никто не ведёт
var _moor := false
var _walked := 0.0
var _miles := PackedFloat32Array()


func _init(of: Burial.Deck) -> void:
	d = of


# --- решение


## Раз в секунду, пока тело ждёт на палубе. "sea" - пора провожать в море, "go" - сходить на берег, пусто - ещё ждут.
func tick() -> String:
	var r := d.rec
	var s := d.crew
	if not r.has("due"):
		var due := floorf(G.sky.time) + 6.6 / 24.0
		while due < G.sky.time + 0.1:
			due += 1.0
		r.due = due
	match str(r.get("ask", "")):
		"sea":
			return "sea"
		"shore":
			return _sail()
		"wait":
			var now := G.folk.report.now
			if G.sky.time > float(r.due):
				r.ask = "sea"
			elif str(now.get("key", "")) == _key():
				if str(now.step) == "say":
					r.heard = true
			elif not r.has("heard"):
				r.ask = ""  # перебили срочным делом или капитан ушёл: спросят ещё раз
		_:
			var by := near()
			if G.sky.time > float(r.due) or s.host != null or s.mates.size() < 2:
				r.ask = "sea"
			elif Folk.storm() or s.ashore or by == Vector3.INF and not _found():
				pass
			elif by == Vector3.INF and (seek.way as Dictionary).is_empty() or not (by != Vector3.INF and _close(by)) and not craft():
				r.ask = "sea"  # берег дальше полусуток хода или не на чем
			else:
				_ask()
	return "sea" if str(r.get("ask", "")) == "sea" else ""


## Можно ли сейчас выбрать берег.
func can() -> bool:
	var by := near()
	return d.crew.mates.size() > 1 and (by != Vector3.INF and (_close(by) or craft()) or by == Vector3.INF and _found() and not (seek.way as Dictionary).is_empty() and craft())


## Ближний берег ищет рабочий поток. true - уже нашёл или его нет.
func _found() -> bool:
	if seek.is_empty():
		var job := seek
		var c := d.crew.vessel.global_position
		var need := d.crew.vessel.draft() + 0.4
		job.t = 0
		if not d.crew.mates.any(func(m: Dictionary) -> bool: return m.role == "helm"):
			job.way = {}  # вести судно некому
		else:
			G.ask(job, "way", func() -> Dictionary: return Landfall.haven(c, need))
	return seek.has("way")


## Есть ли на судне шлюпка или из чего её сделать: ничего при этом не тратят.
func craft() -> bool:
	var s := d.crew
	var v := s.vessel
	if s.count("boat") > 0 or not Boats.on(v).is_empty() or G.game.vehicles.get_children().any(func(n: Node) -> bool: return n is Vehicle and not (n as Vehicle).lost and (n as Vehicle).stowed == v):
		return true
	return s.hoists() and Hold.count(v, "plank") >= 24 and Hold.count(v, "rope") >= 2 or not Rafting.recipe(func(id: String) -> int: return Hold.count(v, id) + s.count(id)).is_empty()


var _bank := Vector3.INF
var _touch := Vector3.INF  # земля у самого борта: туда дотянутся сходни
var _pier := false  # стоит у причала
var _bank_at := Vector3.INF  # откуда их высматривали


func near() -> Vector3:
	var v := d.crew.vessel
	var c := v.global_position
	if _bank_at == Vector3.INF or _bank_at.distance_to(c) > 3.0:
		_bank_at = c
		_bank = d.crew.bank()
		_touch = _beside(v)
		if _touch != Vector3.INF:
			_bank = _touch
		_pier = _bank != Vector3.INF and not _berth().is_empty()
	return _bank


## Причал или набережная у борта: см. Freight.berth.
func _berth() -> Dictionary:
	var v := d.crew.vessel
	var town := G.folk.at(v.global_position, 420.0, true)
	return Freight.berth(town, v) if not town.is_empty() else {}


## Сухое место в нескольких шагах от борта, ближнее первым.
static func _beside(v: Vehicle) -> Vector3:
	for i in range(1, 12):
		for side: float in [1.0, -1.0]:
			for z: float in [0.0, -0.15, 0.15, -0.3, 0.3]:
				var p := v.global_transform * Vector3(side * (v._wide * 0.5 + i * 0.5), 0, z * v._len)
				if G.world.water_level(p.x, p.z) > -900.0:
					continue
				var o := (p - v.global_position) * Vector3(1, 0, 1)
				p += o.normalized() * 0.8
				p.y = G.world.top(p.x, p.z)
				if absf(p.y - v.global_position.y) < 3.0:
					return p
	return Vector3.INF


func _close(p: Vector3) -> bool:
	return _touch != Vector3.INF and p == _touch or _pier


## Ближний берег, у которого судну хватит воды: {at - где встать}. Работает в потоке.
static func haven(c: Vector3, need: float) -> Dictionary:
	var w := G.world
	var r := 20.0
	var tries := 0
	while r < FAR and tries < 5:
		for i in 32:
			var o := Vector3(cos(i * TAU / 32.0), 0, sin(i * TAU / 32.0))
			var p := c + o * r
			if w.water_level(p.x, p.z) > -900.0:
				continue
			for k in range(8, 42, 3):
				var q := p - o * k
				var l := w.water_level(q.x, q.z)
				if l < -900.0 or l - w.height(q.x, q.z) < need:
					continue
				tries += 1
				var way := Harbor.fairway(c, q, need)
				var far := 0.0
				for j in range(1, way.size()):
					far += G.flat((way[j] as Vector3) - (way[j - 1] as Vector3)).length()
				if not way.is_empty() and far < FAR * 1.5:
					return {"at": q}
				break
			if tries >= 5:
				break
		r += 20.0 if r < 300.0 else 40.0
	return {}


func _key() -> String:
	return "burial %d" % int(d.rec.id)


func _ask() -> void:
	if d.hands.has("watch") and d._free().is_empty():
		d._free_hands()  # спросить больше некому: караульный идёт сам
	if G.folk.report.tell(d.crew, _key(), _text(), false, _acts()):
		d.rec.ask = "wait"
		return
	# Капитан на причале или на берегу, а между ними вода: старший выходит к борту и окликает. На палубе к нему только подходят.
	if not _ashore() or d.hands.has("caller"):
		return
	var men := d._free()
	men.sort_custom(func(a: Person, b: Person) -> bool: return (a.brain as Mate).m.get("cap", false) and not (b.brain as Mate).m.get("cap", false))
	if not men.is_empty():
		d._enlist(men.slice(0, 1), ["caller"])


func _text() -> String:
	return Lang.t("Капитан, на палубе лежит %s. Похороним на берегу или в море?") % d.who


func _acts() -> Array:
	return [[Lang.t("На берег"), func() -> void: decide("shore")], [Lang.t("В море"), func() -> void: decide("sea")]]


## Капитан рядом, но не на судне.
func _ashore() -> bool:
	var p := G.player
	var v := d.crew.vessel
	return p.active and not p.dead and p.deck != v and p.vehicle != v and p.global_position.distance_to(v.global_position) < HEAR + v._len * 0.5


## Место у борта напротив капитана, в осях судна.
func rail() -> Vector3:
	var v := d.crew.vessel
	var me := v.global_transform.affine_inverse() * G.player.global_position
	var side := 1.0 if me.x >= 0.0 else -1.0
	var o := Mate.on_deck(v, Vector3(side * v._wide * 0.25, 0, clampf(me.z, -v._len * 0.3, v._len * 0.3)))
	var was := d._side
	d._side = side
	var x := d._breadth(o)
	d._side = was
	return Vector3(side * maxf(0.2, x - 0.5), o.y, o.z)


## Старший у борта: видит капитана - окликает, не видит - ждёт, пока тот покажется.
func shout(q: Person) -> void:
	if not _ashore() or str(d.rec.get("ask", "")) != "":
		d.hands.erase("caller")
		(q.brain as Mate).mourn = null
		return
	var v := d.crew.vessel
	var to := G.player.global_position + Vector3(0, 1.4, 0)
	var from := q.global_position + Vector3(0, 1.5, 0)
	from += ((to - from) * Vector3(1, 0, 1)).normalized() * 0.9
	if not G.ray(from, to, G.SOLID & ~G.LAYER_VEHICLE, [q.get_rid(), G.player.get_rid()]).is_empty():
		return
	d.rec.ask = "wait"
	d.rec.heard = true
	_call = {"acts": _acts(), "ship": v, "until": Time.get_ticks_msec() + 40000}
	q.wave()
	G.snd.say(q, "hi", 4.0)
	G.say(Lang.t("%s с палубы: %s") % [q.pname, _text()])
	d.hands.erase("caller")
	(q.brain as Mate).mourn = null


const HEAR := 30.0  # м от борта: докричаться можно
static var _call := {}  # окликнули и ждут ответа: {acts, ship, until}


## Ответы на оклик с палубы: см. Harbor.hail.
static func hail(a: Acts) -> void:
	if _call.is_empty():
		return
	if Time.get_ticks_msec() > int(_call.until) or not is_instance_valid(_call.ship):
		_call = {}
		return
	if G.player.global_position.distance_to((_call.ship as Vehicle).global_position) > 60.0:
		return
	for q: Array in _call.acts:
		a.list.append(Acts.act(q[0], "@talk", "", 0.0, func() -> void:
			_call = {}
			(q[1] as Callable).call()))


## Ответ капитана относится ко всем, кто сейчас лежит на палубе.
func decide(what: String) -> void:
	var s := d.crew
	_call = {}
	for r: Dictionary in s.burial.list:
		if r.sea and str(r.get("ask", "")) in ["", "wait"]:
			r.ask = what
	G.say((Lang.t("%s: есть, похороним на берегу") if what == "shore" else Lang.t("%s: есть, проводим в море")) % Voyage._voice(s))


## К берегу и на якорь. Капитан велел своё - тело ждёт, пока судно не встанет у берега само.
func _sail() -> String:
	var s := d.crew
	var v := s.vessel
	var r := d.rec
	if G.sky.time > float(r.due) + 1.0 or s.mates.size() < 2:
		r.ask = "sea"
		G.say(Lang.t("%s: до берега не добраться, проводим в море") % Voyage._voice(s))
		return "sea"
	if Folk.storm() or Passage.storm() or not s.boats.is_empty():
		why = "шторм или шлюпки в деле"
		return ""
	if s.ashore:
		if r.has("trip"):
			r.erase("trip")  # запись застала их в пути: шлюпка возвращается, и сходят заново
			s._go_aboard(false)
		why = "люди на берегу"
		return ""
	var y := G.folk.elder.voyage
	if not y.pilot.is_empty() or not y._path.is_empty():
		var left := 0.0
		if not y.pilot.is_empty():
			left = G.flat((y.pilot.way as Array)[-1]).distance_to(G.flat(v.global_position))
		why = "идём к берегу, осталось %.0f м, ход %.0f, на якоре %s, глубина под килем %.0f" % [snappedf(left, 25.0), v.linear_velocity.length(), v.moored, Seaway.depth(v.global_position) - v.draft()]
		return ""
	var by := near()
	if by == Vector3.INF:
		why = "берег далеко, судно никто не ведёт"
		if not _sent and _found():
			_sent = true
			if (seek.way as Dictionary).is_empty():
				r.ask = "sea"
			else:
				y.sail_to(s, seek.way.at, Lang.t("к берегу"))
				_idle = 0
		elif _sent and y.stopped != s:
			# Дорога оборвалась или вышла мелкой: место у берега ищут заново оттуда, где стоят. Остановил старший - ждут его.
			_idle += 1
			if _idle > 20:
				_idle = 0
				_sent = false
				seek = {}
		return ""
	if s.go:
		if not _sent:
			_sent = true
			G.say("%s: %s" % [Voyage._voice(s), s.command("stop")])
		return ""
	if v.linear_velocity.length() > 0.9:
		why = "ещё не встали"
		return ""
	if not v.moored:
		if not _moor:
			_moor = true
			s.command("moor")
		why = "отдают якорь"
		return ""
	var h := G.sky.hour()
	why = "ночь"
	return "go" if h > 5.8 and h < 19.0 else ""


# --- на берег


## Выбрать людей и спустить шлюпку. false - сейчас некому или не на чем.
func start() -> bool:
	var s := d.crew
	var v := s.vessel
	var men := d._free()
	var keep := 1 if s.mates.size() > 2 and s.passage.aboard().is_empty() else 0
	men.sort_custom(func(a: Person, b: Person) -> bool: return int((a.brain as Mate).m.role == "helm") < int((b.brain as Mate).m.role == "helm"))
	men = men.slice(0, mini(PARTY, s.mates.size() - keep))
	if men.size() < 2:
		why = "свободных %d" % men.size()
		return false
	at = near()
	if at == Vector3.INF:
		return false
	var way := _gate()
	if way.is_empty():
		var got := s.boat_for(1)
		if got.is_empty():
			d.rec.ask = "sea"
			G.say(Lang.t("%s: шлюпки нет, проводим в море") % Voyage._voice(s))
			return false
		boat = Hearse.make(s, at, got[0])
		men = men.slice(0, maxi(2, boat._seats.size() - 2))
		boat.settle(men.size())
	party = men.map(func(q: Person) -> Dictionary: return (q.brain as Mate).m)
	s.ashore = true
	s.settle(at)
	s.alert = ""
	s.hold_full = false
	s._leave = false
	for m: Dictionary in s.mates:
		m.watch = not party.any(func(o: Dictionary) -> bool: return is_same(o, m))
	for m in party:
		m.job = "stay"
		m.post = G.arr(at)
	d.rec.trip = true
	if not way.is_empty():
		d.rec.foot = G.arr(way[1])
	_edge(way)
	var part := ["front", "rear"]
	for i in men.size() - 2:
		part.append("k%d" % i)
	d._enlist(men, part)
	G.say((Lang.t("%s: везём его на берег") if way.is_empty() else Lang.t("%s: несём его на берег")) % Voyage._voice(s))
	return true


## Дорога с палубы ногами: причал рядом или берег вплотную. Пусто - только шлюпкой.
func _gate() -> Array:
	var v := d.crew.vessel
	var g := _berth()
	if not g.is_empty():
		var back := (g.root as Array).duplicate()
		back.reverse()
		return [v.global_transform * (g.rail as Vector3), g.foot] + back
	if _touch == Vector3.INF:
		return []
	var o := v.global_transform.affine_inverse() * at
	var side := 1.0 if o.x >= 0.0 else -1.0
	var z := clampf(o.z, -v._len * 0.3, v._len * 0.3)
	return [v.global_transform * Vector3(side * Freight.side_x(v, z), Freight.brim(v, z) + 0.06, z), at]


## Место у борта: против шлюпки или против сходней.
func _edge(way: Array) -> void:
	var v := d.crew.vessel
	var inv := v.global_transform.affine_inverse()
	var to: Vector3 = inv * (boat.global_position if boat else way[0] as Vector3)
	d._side = 1.0 if to.x >= 0.0 else -1.0
	var best := Vector3.INF
	for z: float in [to.z, to.z - 1.0, to.z + 1.0, to.z * 0.5, d._mid.z]:
		var o := Mate.on_deck(v, Vector3(d._side * v._wide * 0.25, 0, clampf(z, -v._len * 0.36, v._len * 0.36)))
		if o != Vector3.ZERO and absf(o.y - d._mid.y) < 0.9:
			best = o
			break
	if best == Vector3.INF:
		best = d._mid
	d._edge = Vector3(d._side * d._breadth(best), best.y, best.z)
	if boat:
		return
	# Вдоль борта, через планширь, по сходням и дальше на сушу, чтобы и последний сошёл с доски.
	road = [d._inner(1.0) + Vector3(0, 0, GAP + 0.2 if d._mid.z > d._edge.z else -GAP - 0.2), d._inner(1.0)]
	for p: Vector3 in way:
		road.append(inv * p)
	var end: Vector3 = way[-1]
	var on := (end - v.global_position) * Vector3(1, 0, 1)
	if way.size() > 2:
		on = (end - (way[-2] as Vector3)) * Vector3(1, 0, 1)
	on = on.normalized()
	for i in range(1, ceili(GAP + NEXT * party.size()) + 2):
		var p := end + on * i
		p.y = G.world.top(p.x, p.z) + 0.05
		if G.world.water_level(p.x, p.z) > -900.0 and p.y < G.world.water_level(p.x, p.z) - 0.4:
			break
		road.append(inv * p)
	_miles = PackedFloat32Array([0.0])
	for i in range(1, road.size()):
		_miles.append(_miles[-1] + road[i].distance_to(road[i - 1]))
	_plank(road[2], road[3])


## Сходни выдвигают с палубы.
func _plank(a: Vector3, b: Vector3) -> void:
	var m := Shaped.Soup.new()
	Props.bar(m, Vector3.ZERO, Vector3(0, 0, -a.distance_to(b) - 0.4), 0.72, 0.06, Color("93714f"), 12.0)
	gang = Brow.new()
	gang.mesh = Shaped.to_mesh(m)
	gang.material_override = G.mat("solid")
	gang.crew = d.crew
	gang.far = a.distance_to(b)
	gang.transform = Transform3D(Basis.looking_at(b - a, Vector3.UP), a - Vector3(0, 0.05, 0))
	gang.home = gang.position
	gang.position += gang.basis.z * gang.far
	var box := gang.mesh.get_aabb()
	Wares.footing(gang, box.size, box.get_center())
	d.crew.vessel.add_child(gang)


func _along(s: float) -> Vector3:
	for i in range(1, _miles.size()):
		if s <= _miles[i]:
			return road[i - 1].lerp(road[i], (s - _miles[i - 1]) / maxf(0.01, _miles[i] - _miles[i - 1]))
	return road[-1]


## Идут по сходням друг за другом. true - все на суше.
func step(dt: float) -> bool:
	_walked += dt * 0.9
	return _walked + GAP + 0.2 >= _miles[-1]  # передний в конце дороги, остальные за ним и тоже на суше


## Где на этой дороге идёт человек: первый, второй и те, кто за ними.
func pace(part: String) -> Vector3:
	var k := 0.0 if part == "front" else GAP if part == "rear" else GAP + NEXT * (int(part.substr(1)) + 1)
	return _along(maxf(0.0, _walked + GAP + 0.2 - k)) if _walked + GAP + 0.2 - k > 0.0 else Vector3.INF


## Место этого человека в шлюпке, в осях судна, и поворот.
func seat(part: String) -> Array:
	var i := 0 if part == "front" else 1 if part == "rear" else 2 + int(part.substr(1))
	var v := d.crew.vessel
	var a: Array = boat._seats[i % boat._seats.size()]
	return [v.global_transform.affine_inverse() * (boat.global_transform * ((a[0] as Vector3) - Vector3(0, 0.10, 0))), boat.global_rotation.y - v.global_rotation.y + Rowing.face(a)]


## Дальше люди не на палубе: гребут или стоят на земле.
func loose(ashore: bool) -> void:
	var s := d.crew
	for m: Dictionary in party:
		var q := s.person(m)
		if q == null or not q.brain is Mate:
			continue
		var b := q.brain as Mate
		q.poles = 0
		b.mourn = null
		b.shore = true
		b.ship = null
		b.post = {}
		if ashore:
			q.collision_layer = G.LAYER_BODY
			q.state = "idle"
			m.at = G.arr(q.global_position)
	d.hands.clear()
	if boat:
		boat.men = party
		s.boats.append(boat)
		boat.loaded = true


## Тревога, пока тело ещё на палубе: шлюпку поднимают назад.
func cancel() -> void:
	var s := d.crew
	if is_instance_valid(boat) and not boat.loaded:
		boat._drop()
	boat = null
	if s.ashore:
		s.ashore = false
		for m: Dictionary in s.mates:
			m.erase("watch")
	d.rec.erase("trip")
	d.rec.erase("foot")
	road.clear()
	_walked = 0.0


# --- сходни и шлюпка


## Доска с палубы на берег: лежит, пока люди на суше, и её втягивают, когда все вернулись.
class Brow extends MeshInstance3D:
	var crew: Squad
	var home := Vector3.ZERO
	var far := 3.0
	var _out := 0.0

	func _physics_process(dt: float) -> void:
		var on := crew.ashore or crew.mates.any(func(m: Dictionary) -> bool: return crew.person(m) != null and not (crew.person(m).brain as Mate).gang.is_empty())
		_out = clampf(_out + (dt if on else -dt) / 1.6, 0.0, 1.0)
		position = home + basis.z * far * (1.0 - _out)
		if _out <= 0.0 and not on:
			queue_free()



## Судовая шлюпка, что ждёт под бортом, пока в неё опускают тело и садятся люди.
class Hearse extends Lighter:
	var loaded := false
	var bed := Vector3.ZERO  # где в ней лежит доска
	var came := false  # игрок поплыл с ними

	static func make(q: Squad, to: Vector3, own: Variant) -> Hearse:
		var b := Hearse.new()
		if own is Build.Piece:
			own = Boats.unship(q.vessel, own)
		if own is Dictionary:
			b.raft = own
		b.s = q
		b.land = to
		b._own = own as Vehicle if own is Vehicle else null
		b._dress(b._own)
		G.folk.add_child(b)
		b.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		if b._own:
			b._own.visible = false
			b._own.remove_meta("raw")  # спрятана нарочно: сама не откроется
		b._put(b._side(1.0), q.vessel.global_rotation.y)
		return b

	## Доску кладут поверх банок там, где никто не сидит.
	func settle(n: int) -> void:
		var best := -1.0
		var y := 0.3
		for a: Array in _seats:
			y = maxf(y, (a[0] as Vector3).y)
		for i in 21:
			var z := (i / 20.0 - 0.5) * maxf(0.4, _len - 2.6)
			var free := 9.0
			for k in mini(n, _seats.size()):
				free = minf(free, absf((_seats[k][0] as Vector3).z - z))
			if free > best + 0.01:
				best = free
				bed = Vector3(0, y + 0.06, z)

	func low() -> bool:
		return _step == "lower" and _t > HANG - 0.2

	func _physics_process(dt: float) -> void:
		if _step == "lower" and not loaded:
			_t = minf(_t, HANG - dt - 0.02)
		super(dt)
