class_name Burial
extends RefCounted
## Своих не бросают. Погиб человек отряда - товарищи его хоронят: на суше копают могилу поблизости (у лагеря - за околицей), в море
## зашивают в парусину и опускают за борт. Пока идёт бой, тело ждёт. Запись хранит отряд, поэтому загрузка, дальний ход и уход игрока
## тело не теряют; вдали то же самое делается по часам. Живых товарищей нет - похоронить может сам игрок, см. Farewell.Rite.hail.
## Обряд ведут узлы: на суше Farewell.Rite, на палубе Deck.

const SHOW := 105.0
const LATE := 0.12  # суток: вдали хоронят за это время

var s: Squad
var list: Array[Dictionary] = []  # {id, m, e, sea, at - в мире или в осях судна, yaw, sewn, t}
var _rites := {}  # id -> Rite
var _home := false  # похоронили на берегу: пора назад на судно
var _foot := Vector3.INF  # сошли по сходням: где они касаются земли
var _came := false  # и игрок плыл с ними


func _init(of: Squad) -> void:
	s = of


## Человек отряда погиб: q ещё стоит, где стоял.
func fell(m: Dictionary, q: Person, why: String) -> void:
	var ship := Leaver._deck(q)
	if ship == null and s.sea and is_instance_valid(s.vessel) and s._aboard(q):
		ship = s.vessel  # на вантах или на рее: под ногами палубы нет, а он на судне
	var sea := s.sea and is_instance_valid(s.vessel) and ship == s.vessel
	var r := {"id": randi() & 0xffffff, "m": m, "sea": sea, "yaw": q._yaw + PI - (ship.global_rotation.y if sea else 0.0), "sewn": false, "t": G.sky.time,
		"at": G.arr(ship.global_transform.affine_inverse() * q.global_position if sea else q.global_position),
		"e": {"n": m.name, "w": q.woman, "a": maxi(Graves.ADULT, int(Kin.age(m.who)) if (m.get("who", {}) as Dictionary).has("b") else 24 + q.seed_v % 20), "d": int(Ages.now()), "y": why}}
	list.append(r)
	_start(r, q, false)


func _start(r: Dictionary, q: Person, laid: bool) -> void:
	var o: Farewell.Rite = Deck.new() if r.sea else Farewell.Rite.new()
	o.host = G.folk.farewell
	o.crew = s
	o.rec = r
	o.e = r.e
	o.own = q.village
	o.who = r.m.name
	o.she = r.e.w
	G.folk.add_child(o)
	o.take(q, laid)
	if laid and not r.sea:
		o.settle_down(G.vec(r.at), r.get("sewn", false))
	_rites[r.id] = o
	G.folk.farewell.list.append(o)


## Тело после загрузки или возвращения игрока: там же и так же одето.
func _revive(r: Dictionary) -> void:
	var v: Dictionary = G.folk.villages.get(r.m.village, {})
	if v.is_empty():
		list.erase(r)
		return
	var at := G.vec(r.at)
	if r.sea:
		at = s.vessel.global_transform * at
	var q := Person.new()
	q.role = str(r.m.get("work", "hunter"))
	q.setup(v, int(r.m.index))
	q.collision_layer = 0
	G.folk.add_child(q)
	q.global_position = at
	q._yaw = float(r.yaw)
	q._flat_out()
	_start(r, q, true)
	q.queue_free()


func of(id: int) -> Farewell.Rite:
	var o: Variant = _rites.get(id)
	return o if is_instance_valid(o) and not (o as Node).is_queued_for_deletion() else null


## Дело сделано или хоронить больше некого.
func over(r: Dictionary) -> void:
	list.erase(r)
	_rites.erase(r.get("id", -1))
	if r.has("trip") and not r.sea:
		_home = true
		_foot = G.vec(r.foot) if r.has("foot") else Vector3.INF


## Доску с телом вынесли на берег: дальше обычные проводы на суше.
func ashore(from: Deck) -> void:
	var r := from.rec
	r.sea = false
	r.at = G.arr(from.global_position)
	r.yaw = from.global_basis.get_euler().y
	var o := Farewell.Rite.new()
	o.host = G.folk.farewell
	o.crew = s
	o.rec = r
	o.e = r.e
	o.own = from.own
	o.who = from.who
	o.she = from.she
	G.folk.add_child(o)
	o.adopt(from, from._board)
	_rites[r.id] = o
	G.folk.farewell.list.append(o)
	from.queue_free()


## Назад той же доской, что и сошли.
func _by_gang() -> void:
	s.ashore = false
	s.goal = {}
	for m: Dictionary in s.mates:
		m.erase("watch")
		var q := s.person(m)
		if q and not s._aboard(q):
			s._free(q)
			(q.brain as Mate).gang = {"ship": s.vessel, "on": true, "p": _foot}
	G.say(Lang.t("Все на борт, по сходням!"))


func _return() -> void:
	if list.any(func(r: Dictionary) -> bool: return r.has("trip") and not r.sea):
		return
	if G.folk.farewell.list.any(func(o: Variant) -> bool: return is_instance_valid(o) and (o as Farewell.Rite).crew == s and not o is Deck and not (o as Farewell.Rite).stage in ["left", "lie"]):
		return  # и прерванное сперва докончат
	_home = false
	if s.sea and s.ashore and s.camp.is_empty() and is_instance_valid(s.vessel):
		if _foot != Vector3.INF and _foot.distance_to(s.vessel.global_position) < s.vessel._len * 0.5 + 12.0:
			_by_gang()
		else:
			G.say(s._go_aboard(_came))
	_foot = Vector3.INF
	_came = false


## Хоронить некого и возвращаться неоткуда.
func idle() -> bool:
	return list.is_empty() and not _home


## Есть кому похоронить.
func hands() -> bool:
	return not s.mates.is_empty() or not s.rest.is_empty()


## Раз в секунду.
func tick() -> void:
	if _home:
		_return()
	for r in list.duplicate():
		if of(r.id):
			continue
		var gone: bool = r.sea and (not is_instance_valid(s.vessel) or s.vessel.lost)
		if gone:
			over(r)
			continue
		var at: Vector3 = s.vessel.global_transform * G.vec(r.at) if r.sea else G.vec(r.at)
		var d := at.distance_to(G.player.global_position)
		if d < SHOW and (r.sea or G.terrain.loaded(at)) and (Rim.hidden(at) or d > SHOW - 12.0 or r.sea):
			_revive(r)
		elif G.sky.time - float(r.t) > LATE and d > SHOW:
			if hands():
				settle(r)
			elif G.sky.time - float(r.t) > 1.0:
				over(r)  # хоронить было некому, а игрок ушёл


## По часам: могила стоит, а в море остаётся только имя.
func settle(r: Dictionary) -> void:
	if not r.sea:
		var f := plot(G.vec(r.at), s)
		G.folk.graves.add_lone(r.e, f if f.origin != Vector3.INF else Transform3D(Basis(Vector3.UP, float(r.yaw)), G.vec(r.at)))
	said(r)
	over(r)


func said(r: Dictionary) -> void:
	if s.host != null and G.vec(r.at).distance_to(G.player.global_position) > 60.0 and not r.sea:
		return
	G.say(Lang.t("Похоронили в море: %s") % r.m.name if r.sea else Lang.t("Похоронили товарища: %s, %s") % [r.m.name, Burial.where(G.vec(r.at), s)])


## Есть ли у отряда лопата, при себе или в трюме. В пешем отряде копают тем же, чем ставят лагерь.
static func spade(of: Squad) -> bool:
	return not of.sea or Items.METALS.keys().any(func(k: String) -> bool:
		var id := "shovel_" + k
		return of.count(id) > 0 or is_instance_valid(of.vessel) and Hold.count(of.vessel, id) > 0)


static func where(p: Vector3, of: Squad) -> String:
	if of and not of.camp.is_empty() and G.flat(of.camp.at).distance_to(G.flat(p)) < 70.0:
		return Lang.t("у лагеря")
	var v := G.folk.at(p, 400.0, true)
	return Lang.t("близ деревни %s") % v.name if not v.is_empty() else Lang.t("на берегу") if Squad.bank_of(p, 40.0) != Vector3.INF else Lang.t("в глуши")


# --- место под могилу


## Ровно, сухо и просторно, поблизости. У лагеря - в стороне от шалашей, у прежних могил - рядом с ними.
static func plot(at: Vector3, of: Squad = null) -> Transform3D:
	for e: Dictionary in G.folk.graves.lone:
		var p := G.vec(e.p)
		if G.flat(p).distance_to(G.flat(at)) > 45.0:
			continue
		var b := Basis(Vector3.UP, float(e.yaw))
		for k: float in [1.0, -1.0, 2.0, -2.0, 3.0, -3.0]:
			var o := p + b.x * 1.75 * k
			if _fine(o, b):
				return Transform3D(b, Vector3(o.x, G.world.top(o.x, o.z), o.z))
	var c := at
	var rings: Array = [3.5, 5.0, 7.0, 10.0, 14.0, 19.0, 26.0]
	if of and not of.camp.is_empty() and G.flat(of.camp.at).distance_to(G.flat(at)) < 60.0:
		c = of.camp.at
		rings = [15.0, 18.0, 22.0, 27.0]
	for r: float in rings:
		for i in 12:
			var a := i * TAU / 12.0 + r
			var o := c + Vector3(cos(a), 0, sin(a)) * r
			var b := Basis(Vector3.UP, a)
			if _fine(o, b):
				return Transform3D(b, Vector3(o.x, G.world.top(o.x, o.z), o.z))
	return Transform3D(Basis.IDENTITY, Vector3.INF)


static func _fine(o: Vector3, b: Basis) -> bool:
	var lo := 1e9
	var hi := -1e9
	for z: float in [-1.6, 0.0, 1.6]:
		for x: float in [-1.0, 1.0]:
			var p := o + b * Vector3(x, 0, z)
			if G.world.water_level(p.x, p.z) > -900.0:
				return false
			var y := G.world.top(p.x, p.z)
			lo = minf(lo, y)
			hi = maxf(hi, y)
			if G.terrain.loaded(Vector3(p.x, y, p.z)) and not Person.fits(Vector3(p.x, y + 0.12, p.z)):
				return false
	if hi - lo > 0.6 or not G.build.structure.near(Vector3(o.x, hi + 0.8, o.z), 2.4).is_empty():
		return false
	return not G.folk.graves.lone.any(func(e: Dictionary) -> bool: return G.flat(G.vec(e.p)).distance_to(G.flat(o)) < 1.6)


# --- запись


func save() -> Array:
	var out := []
	var back := _home or list.any(func(r: Dictionary) -> bool: return r.has("trip") and not r.sea)
	for r in list:
		var o := of(r.id)
		if o:
			if o.settled():
				continue  # он уже в земле или в море
			o.note(r)
		out.append(r.duplicate(true))
		if not r.sea and r.has("trip"):
			back = false  # вернутся, когда похоронят
	if back:
		out.append({"back": true, "foot": G.arr(_foot) if _foot != Vector3.INF else []})
	return out


func restore(a: Array) -> void:
	list.assign(a.filter(func(r: Dictionary) -> bool: return not r.has("back")))
	_rites.clear()
	Landfall._call = {}
	_foot = Vector3.INF
	for r: Dictionary in a:
		if r.has("back") and not (r.get("foot", []) as Array).is_empty():
			_foot = G.vec(r.foot)
	_home = list.size() < a.size()  # могила готова, а люди ещё на берегу


# --- на палубе


## Проводы на своём судне. Узел живёт в осях судна: едет и качается вместе с ним. Приносят доску, поднимают на неё, несут на середину
## палубы, зашивают, у тела стоит караульный; утром команда собирается у борта, старший говорит слово, и тело соскальзывает в море.
class Deck extends Farewell.Rite:
	var _mid := Vector3.INF  # где лежит, пока ждут
	var _edge := Vector3.ZERO  # у борта, на уровне палубы
	var _side := 1.0
	var _board: MeshInstance3D = null
	var _pall := true  # парусина нашлась
	var _sunk := 0.0
	var _speed := 0.0
	var _at0 := Transform3D()
	var _splash := false
	var _hail := false  # слово сказано
	var _up := false  # доску подняли с палубы
	var _land: Landfall = null
	var _lines: Array[MeshInstance3D] = []

	func settled() -> bool:
		return stage in ["tip", "stow", "left"]

	func note(r: Dictionary) -> void:
		var v := ship()
		r.at = G.arr(_mid if get_parent() != v and _mid != Vector3.INF else transform.origin)  # из шлюпки - назад на палубу
		r.yaw = transform.basis.get_euler().y

	## Уже несут на берег: с полдороги не бросают.
	func away() -> bool:
		return stage in ["hoist", "embark", "ride", "bridge"]

	func hail(a: Acts) -> void:
		if stage == "rest" and crew.host == null and crew.burial.hands() and str(rec.get("ask", "")) in ["", "wait"]:
			a.label = who
			if _land and _land.can():
				a.list.append(Acts.act(Lang.t("Похоронить на берегу"), "@hand", "", 0.0, func() -> void: _land.decide("shore")))
			a.list.append(Acts.act(Lang.t("Похоронить в море"), "@hand", "", 0.0, func() -> void:
				rec.ask = "sea"
				G.say(Lang.t("%s: есть, проводим в море") % Voyage._voice(crew))))
			return
		if stage in ["hoist", "embark"] and _land.boat and not _land.boat.me and G.player.deck == ship():
			a.label = who
			a.list.append(Acts.act(Lang.t("Плыть с ними"), "@up", "", 0.0, func() -> void:
				if is_instance_valid(_land.boat):
					_land.boat._take_me()
					_land.boat.came = _land.boat.me))
			return
		super(a)

	func ship() -> Vehicle:
		return _deck if is_instance_valid(_deck) and not _deck.lost else null

	func take(q: Person, laid: bool) -> void:
		super(q, laid)
		if _deck == null:
			_deck = crew.vessel
			reparent(_deck)
		if laid:
			# Лежит там же, где лежал, ногами туда же.
			var at := G.vec(rec.at)
			transform = Transform3D(Basis(Vector3.UP, float(rec.yaw)), at)
		reset_physics_interpolation()
		if rec.get("sewn", false):
			_place()
			_plank()
			_drape(1.0)
			transform = Transform3D(Basis.IDENTITY, _mid + Vector3(0, 0.24, 0)) if _mid != Vector3.INF else transform
			_body.transform = Transform3D(Basis.IDENTITY.scaled(_body.scale), Vector3(0, 0.05, 0))
			stage = "rest"

	## Середина палубы в стороне от мачты и люка и место у борта, где под ним глубоко.
	func _place() -> void:
		var v := ship()
		var best := Vector3.INF
		_side = 1.0
		for e: float in [1.0, -1.0]:
			var w := v.global_transform * Vector3(e * (v._wide * 0.5 + 2.0), 0, 0)
			if Seaway.depth(w) > 1.2:
				_side = e
				break
		for z: float in [0.10, -0.06, 0.20, -0.16, 0.0, 0.28]:
			var o := Mate.on_deck(v, Vector3(_side * v._wide * 0.2, 0, z * v._len))
			if o == Vector3.ZERO or _taken(o):
				continue
			if best == Vector3.INF or o.y < best.y - 0.3:
				best = o  # низ палубы, а не ют
		_mid = best if best != Vector3.INF else transform.origin
		_edge = Vector3(_side * _breadth(_mid), _mid.y, _mid.z)

	## Сколько от середины до борта на этой палубе.
	func _breadth(at: Vector3) -> float:
		var v := ship()
		var l := Berth.level_at(v, at.y + 0.1)
		if not l.is_empty():
			var w := Berth.breadth(l, at.z - 0.5, at.z + 0.5)
			var got := absf(float(w[1]) if _side > 0.0 else float(w[0]))
			if got > 0.4 and got < v._wide:
				return got
		return v._wide * 0.42

	func _others() -> Array:
		return host.list.filter(func(o: Variant) -> bool: return is_instance_valid(o) and o is Deck and o != self and (o as Deck).crew == crew)

	## Здесь уже лежит другой.
	func _taken(at: Vector3) -> bool:
		return _others().any(func(o: Deck) -> bool: return o._mid != Vector3.INF and o._mid.distance_to(at) < 1.3 and o.stage != "left")

	func _calm() -> bool:
		if crew.alert != "" or crew.breaker.on() or not G.folk.war.raid.is_empty() and crew.ashore:
			return false
		return not G.folk.people.any(func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Person).alarm.is_empty() and (q as Person).global_position.distance_to(global_position) < 40.0)

	## Свободные на палубе, ближние первыми. Рулевой на ходу остаётся у штурвала.
	func _free() -> Array:
		var out := []
		for m: Dictionary in crew.mates:
			var q := crew.person(m)
			if q == null or not crew._aboard(q) or not q.alarm.is_empty() or m.has("held") or m.role == "helm" and crew.go:
				continue
			var b := q.brain as Mate
			if is_same(G.folk.report.now.get("m"), m):
				continue  # идёт с докладом: к телу его не ставят, иначе не дойдёт
			if b.ship == ship() and b.loose() and q.state != "sleep":
				out.append(q)
		var here := global_position
		out.sort_custom(func(a: Person, b: Person) -> bool: return a.global_position.distance_squared_to(here) < b.global_position.distance_squared_to(here))
		return out

	func wait(dt: float, _busy: Dictionary, _spare: bool) -> void:
		_rest += dt
		if ship() == null:
			crew.burial.over(rec)
			queue_free()
			return
		if mine or _rest < Farewell.REST or not _calm():
			return
		var men := _free()
		if men.is_empty():
			return
		if _mid == Vector3.INF:
			_place()
		_enlist(men.slice(0, 2), ["front", "rear"])
		_got = false
		_low = _under()
		_go("fetch" if _low == Vector3.INF else "aloft")

	var _low := Vector3.INF  # погиб на марсе или на вантах: сюда его спускают

	## Палуба под этим местом, если он лежит высоко над ней.
	func _under() -> Vector3:
		var o := transform.origin
		if o.y - _mid.y < 3.0:
			return Vector3.INF
		for z: float in [1.4, -1.4, 2.2, -2.2]:
			for x: float in [0.0, 1.0, -1.0]:
				var p := Mate.on_deck(ship(), Vector3(o.x + x, 0, o.z + z))
				if p != Vector3.ZERO and o.y - p.y > 2.5:
					return p
		return Vector3.INF

	## С высоты спускают на верёвке, вдвоём, понемногу.
	func _lowered(f: Person, r: Person) -> void:
		if not _up:
			if _near(f, _low + Vector3(-0.5, 0, 1.1)) and (r == null or _near(r, _low + Vector3(0.5, 0, 1.1))) or _t > 40.0:
				_up = true
				_t = 0.0
				_at0 = transform
			return
		var top := _at0.origin + Vector3(0, 1.6, 0)
		var out := Vector3(_low.x, _at0.origin.y + 0.5, _low.z)
		var down := maxf(0.0, _t - 2.0) * 1.1
		var at := _at0.origin.lerp(out, smoothstep(0.0, 2.0, _t))
		at.y = maxf(_low.y + 0.05, at.y - down)
		transform = Transform3D(_at0.basis, at)
		_rope(0, Vector3(out.x, top.y, out.z), at + Vector3(0, 0.3, 0))
		if at.y <= _low.y + 0.06:
			_unrope()
			_low = Vector3.INF
			_go("fetch")

	func _rope(i: int, a: Vector3, c: Vector3) -> void:
		while _lines.size() <= i:
			var u := Shaped.Soup.new()
			Props.bar(u, Vector3.ZERO, Vector3(0, 0, -1), 0.035, 0.035, Color("c2a878"))
			_lines.append(Farewell._model(Shaped.to_mesh(u), _deck))
		var d := c - a
		if d.length() > 0.05:
			_lines[i].transform = Transform3D(Basis.looking_at(d, Vector3.BACK if absf(d.normalized().z) < 0.9 else Vector3.UP) * Basis.from_scale(Vector3(1, 1, d.length())), a)

	func _unrope() -> void:
		for n in _lines:
			if is_instance_valid(n):
				n.queue_free()
		_lines.clear()

	func _enlist(men: Array, parts: Array) -> void:
		for i in mini(men.size(), parts.size()):
			var q: Person = men[i]
			var h := Farewell.Hand.new()
			h.rite = self
			h.part = parts[i]
			(q.brain as Mate).mourn = h
			hands[parts[i]] = q

	func halt(why := "") -> void:
		broke = "%s: %s" % [stage, why]
		if settled() or stage == "lie" or away():
			return
		_free_hands()
		_unrope()
		if _land and stage == "heave":
			_land.cancel()
		if rec.get("sewn", false):
			# Опускают там, где стоят, а не переносят назад: дальше тело ждёт здесь.
			var x := maxf(0.2, absf(_edge.x) - 0.9) if _edge != Vector3.ZERO else absf(_mid.x)
			_mid = Vector3(clampf(transform.origin.x, -x, x), _mid.y, transform.origin.z)
			_go("rest")
			return
		transform.origin.y = _mid.y + 0.05 if _laid else transform.origin.y
		_rest = 0.0
		stage = "lie"

	func _plank() -> void:
		if _board == null:
			_board = Farewell._model(Farewell.plank(), self)
			_board.position = Vector3.ZERO

	func _drape(k: float) -> void:
		if _cloth == null:
			_cloth = Farewell._model(Farewell.shroud(), self)
			_cloth.position.y = 0.05
		_cloth.scale = Vector3(1.0, clampf(k, 0.04, 1.0), 1.0)
		_covered()

	func _physics_process(dt: float) -> void:
		if _drop < 1.0:
			_fall(dt)
			return
		if stage == "lie":
			return
		if ship() == null:
			crew.burial.over(rec)
			_free_hands()
			queue_free()
			return
		_t += dt
		if not mine and not settled() and not away() and not _calm():
			halt("неспокойно")
			return
		var f := _man("front")
		var r := _man("rear")
		if f == null and not mine and stage != "rest" and not settled() and not away():
			halt("нет рук")
			return
		match stage:
			"aloft":
				_lowered(f, r)
			"fetch":
				if _got and (_board == null or _board.get_parent() != self):
					_shoulder(f)
				if _got and _near(f, _head(-0.95)) and (r == null or _near(r, _head(0.95))) or _t > 45.0:
					_go("lay")
			"lay":
				_onto()
			"bear":
				_carried(f, r, 0.62)
				if _near(f, _mid + Vector3(0, 0, -1.0)) and (r == null or _near(r, _mid + Vector3(0, 0, 1.0))) or _t > 60.0:
					_pall = _supply()
					_go("sew")
			"sew":
				transform = transform.interpolate_with(Transform3D(Basis.IDENTITY, _mid + Vector3(0, 0.24, 0)), 1.0 - exp(-dt * 5.0))
				_drape((_t - 2.0) / (9.0 if _pall else 1.5))
				if _t > (13.0 if _pall else 5.0):
					rec.sewn = true
					_free_hands()
					_go("rest")
			"rest":
				if _mid != Vector3.INF:
					transform = transform.interpolate_with(Transform3D(Basis.IDENTITY, _mid + Vector3(0, 0.24, 0)), 1.0 - exp(-dt * 3.0))
				_watch()
			"heave":
				if not _lifted(f, r):
					return
				_carried(f, r, 0.95)
				if _land.boat == null:
					if _t > 3.0 and _near(f, _land.road[1]) and (r == null or _near(r, _land.road[0])):
						_go("bridge")
				elif not is_instance_valid(_land.boat):
					halt("шлюпки нет")
				elif _land.boat.low() and _near(f, _side_at(-1.0)) and (r == null or _near(r, _side_at(1.0))):
					_at0 = transform
					_go("hoist")
				if stage == "heave" and _t > 60.0:
					halt("не донесли")
			"bridge":
				_carried(f, r, 0.62)
				if _land.step(dt):
					_land.loose(true)
					crew.burial.ashore(self)
			"hoist":
				_hoist()
			"embark":
				if _seated() or _t > 30.0:
					_land.loose(false)
					_go("ride")
			"ride":
				if not is_instance_valid(_land.boat):
					queue_free()
				elif _land.boat._step == "land":
					crew.burial._came = _land.boat.came
					crew.burial.ashore(self)
			"rail":
				if not _lifted(f, r):
					return
				_carried(f, r, 0.95)
				if _t > 3.0 and _near(f, _inner(2.05)) and (r == null or _near(r, _beside())) and _gathered() or _t > 60.0:
					_go("word")
			"word":
				transform = transform.interpolate_with(_launch(), 1.0 - exp(-dt * 3.0))
				if not _hail and _t > 1.5:
					_hail = true
					for q: Variant in hands.values():
						Farewell.doff(q, true)
					var by := _elder()
					G.say((Lang.t("%s: прощай, %s. Пусть море будет тебе тихим") % [by, who]) if by != "" else Lang.t("Прощай, %s. Пусть море будет тебе тихим") % who)
				if _t > 7.5:
					_at0 = transform
					_go("tip")
			"tip":
				_slip(dt)
			"stow":
				if _t > 3.0:
					crew.burial.said(rec)
					crew.burial.over(rec)
					_free_hands()
					stage = "left"
					_t = 0.0
			"left":
				if _board and _t < 1.2:
					_board.transform = _board.transform.interpolate_with(transform.affine_inverse() * Transform3D(Basis(Vector3.UP, 0.0), _mid + Vector3(0, 0.05, 0)), 0.08)
				if _t > 6.0 and fmod(_t, 1.0) < dt and Rim.hidden(global_position):
					queue_free()  # доску унесли в трюм

	func _near(q: Person, at: Vector3) -> bool:
		if q == null:
			return false
		var b := q.brain as Mate
		return G.flat((b.post.get("at", Vector3.INF) as Vector3)).distance_to(G.flat(at)) < 0.35

	## Концы тела, пока оно лежит: вдоль судна, чтобы не упереться в борт.
	func _head(z: float) -> Vector3:
		return Vector3(_at0.origin.x, _at0.origin.y, _at0.origin.z + z) if _at0.origin != Vector3.ZERO else transform.origin + Vector3(0, 0, z)

	func _inner(off: float) -> Vector3:
		return _edge - Vector3(_side * off, 0, 0)

	func _beside() -> Vector3:
		return _edge + Vector3(-_side * 0.55, 0, 0.62)

	func _go(to: String) -> void:
		super(to)
		_up = false

	## Сперва подходят к изголовью и к ногам и берутся за доску: до тех пор она лежит, где лежала.
	func _lifted(f: Person, r: Person) -> bool:
		if not _up and (_near(f, _mid + Vector3(0, 0, -1.0)) and (r == null or _near(r, _mid + Vector3(0, 0, 1.0))) or _t > 40.0):
			_up = true
			_t = 0.0
		return _up

	func _side_at(z: float) -> Vector3:
		return _edge + Vector3(-_side * 0.6, 0, z)

	## Через планширь и вниз, в шлюпку: двое травят верёвки.
	func _hoist() -> void:
		var b := _land.boat
		if not is_instance_valid(b):
			queue_free()  # судно погибло
			return
		var bed := _deck.global_transform.affine_inverse() * b.global_transform * Transform3D(Basis.IDENTITY, b.bed)
		var over := Transform3D(Basis.IDENTITY, Vector3(bed.origin.x, _edge.y + 1.3, _edge.z))
		transform = _at0.interpolate_with(over, smoothstep(0.0, 2.0, _t)).interpolate_with(bed, smoothstep(2.0, 6.2, _t))
		for i in 2:
			var z := -1.0 if i == 0 else 1.0
			_rope(i, _edge + Vector3(-_side * 0.25, 1.1, z), transform * Vector3(0, 0.02, z * 0.95))
		if _t > 6.6:
			_unrope()
			reparent(b)
			transform = Transform3D(Basis.IDENTITY, b.bed)
			_go("embark")

	func _seated() -> bool:
		for part: String in hands:
			if _man(part) and (_man(part).brain as Mate).mourn.t < 3.0:
				return false
		return true

	## Через борт и на банку, один за другим.
	func _climb(b: Mate, q: Person, h: Farewell.Hand, dt: float) -> void:
		var i := 0 if h.part == "front" else 1 if h.part == "rear" else 2 + int(h.part.substr(1))
		if not is_instance_valid(_land.boat):
			return
		var to: Array = _land.seat(h.part)
		if h.t >= 3.0:
			b.post = {"at": to[0], "yaw": to[1]}
			q.state = "sit"
			return
		if h.t < 1.0:
			if _arrive(b, q, _side_at((i % 3 - 1) * 0.6), -_side * PI * 0.5, dt, 1.6) and _t > i * 1.8:
				h.t = 1.0
			return
		var steps := [Vector3(_edge.x + _side * 0.35, _edge.y + 0.75, _edge.z), Vector3(lerpf(_edge.x, (to[0] as Vector3).x, 0.75), (to[0] as Vector3).y + 0.5, _edge.z), to[0]]
		var k := clampi(int((h.t - 1.0) * 2.0 + 0.01), 0, 2)
		var v: Vector3 = steps[k] - (b.post.at as Vector3)
		b.post.at = (b.post.at as Vector3) + v.limit_length(dt * (1.1 if k < 2 else 1.6))
		b.post.yaw = lerp_angle(float(b.post.yaw), float(to[1]) if k == 2 else _side * PI * 0.5, 1.0 - exp(-dt * 7.0))
		q.state = "walk" if k == 2 else "work"
		b.task = "" if k == 2 else "climb"
		if v.length() < 0.06:
			h.t = 3.0 if k == 2 else 1.0 + (k + 1) * 0.5

	## Доска на планшире: головой на палубу, ногами за борт.
	func _launch() -> Transform3D:
		var z := Vector3(_side, 0, 0)
		return Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), _edge + Vector3(-_side * 0.5, 0.98, 0))

	func _shoulder(q: Person) -> void:
		if _board == null:
			_plank()
			_board.reparent(G.folk, false)
		_board.global_transform = q.global_transform * Transform3D(Basis(Vector3.RIGHT, 0.12), Vector3(0.27, 1.46, 0.0))

	## Доску кладут рядом, вдвоём перекладывают на неё.
	func _onto() -> void:
		if _t < 0.05:
			_at0 = transform
		if _board == null or _board.get_parent() != self:
			_plank()
			if _board.get_parent() != self:
				_board.reparent(self, false)
			# Узел встаёт вдоль судна, тело пока лежит, как лежало.
			var b := _body.global_transform
			transform = Transform3D(Basis.IDENTITY, transform.origin + Vector3(0, 0.06, 0))
			_body.global_transform = b
			_from = Transform3D(_body.transform)
			_board.transform = Transform3D(Basis.IDENTITY, Vector3(0.55, 0, 0))
			G.snd.at("place_wood2", global_position, -10.0)
		var k := smoothstep(0.5, 2.2, _t)
		_body.transform = _from.interpolate_with(Transform3D(Basis.IDENTITY.scaled(_body.scale), Vector3(0.55 * (1.0 - k), 0.05, 0)), k)
		_body.position.y += sin(k * PI) * 0.2
		_board.position.x = 0.55 * (1.0 - k)
		if _t > 2.6:
			_laid = true
			_go("bear")

	## Доска между двумя, а у одного - перед ним.
	func _carried(f: Person, r: Person, high: float) -> void:
		if f == null:
			return
		var a: Vector3 = (f.brain as Mate).post.at
		var b: Vector3 = (r.brain as Mate).post.at if r else a + (transform.origin - a).limit_length(1.0) * Vector3(1, 0, 1)
		var d := (a - b) * Vector3(1, 0, 1)
		f.poles = 1 if r else -1
		if r:
			r.poles = -1
		var to := transform
		if stage == "rail" and _t > 1.0 and _near(f, _inner(2.05)):
			to = _launch()
		elif d.length() > 0.5:
			var z := -d.normalized()
			to = Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), (a + b) * 0.5 + Vector3(0, high, 0))
		transform = transform.interpolate_with(to, clampf(_t * 0.06, 0.02, 0.14))

	## Парусина, верёвка и камень в ноги - из трюма или запаса. Нет - накрыли, чем было.
	func _supply() -> bool:
		var v := ship()
		var has := func(id: String) -> bool: return Hold.count(v, id) > 0 or crew.count(id) > 0
		if not has.call("cloth") and not has.call("sailcloth"):
			return false
		for ids: Array in [["cloth", "sailcloth"], ["rope"], ["stone"]]:
			for id: String in ids:
				if Hold.count(v, id) > 0:
					Hold.take(v, id)
					break
				if crew.count(id) > 0:
					crew.store[id] = crew.count(id) - 1
					break
		return true

	## Ждёт утра на середине палубы. Людей хватает - рядом караульный.
	func _watch() -> void:
		if hands.is_empty() and _t > 1.0 and fmod(_t, 4.0) < get_physics_process_delta_time():
			var men := _free()
			if men.size() > 3:
				_enlist(men.slice(0, 1), ["watch"])
		if mine or _t < 8.0 or fmod(_t, 2.0) > get_physics_process_delta_time():
			return
		if _land == null:
			_land = Landfall.new(self)
		var what := _land.tick()
		var h := G.sky.hour()
		if what == "" or h < 6.5 or h > 19.5 or Folk.storm() or _others().any(func(o: Deck) -> bool: return not o.stage in ["lie", "rest", "left"]):
			return
		if what == "go":
			_free_hands()
			if _land.start():
				_go("heave")
			return
		if _t < 24.0:
			return
		_free_hands()
		var men := _free()
		if men.is_empty():
			return
		var parts := ["front", "rear"]
		for i in 6:
			parts.append("k%d" % i)
		_enlist(men, parts)
		_hail = false
		_go("rail")

	func _gathered() -> bool:
		if _t > 25.0:
			return true
		for part: String in hands:
			if part[0] == "k" and _man(part) and not _near(_man(part), _stand(int(part.substr(1)))):
				return false
		return true

	func _stand(i: int) -> Vector3:
		var o := _inner(1.5 + 0.75 * (i / 4)) + Vector3(0, 0, (1.15 + (i % 4) / 2 * 0.75) * (1.0 if i % 2 else -1.0))
		var p := Mate.on_deck(ship(), o) if not has_meta("st%d" % i) else get_meta("st%d" % i) as Vector3
		if absf(p.y - _mid.y) > 0.9 or p == Vector3.ZERO:
			p = _inner(1.6 + i * 0.2)
		set_meta("st%d" % i, p)
		return p

	func _elder() -> String:
		for m: Dictionary in crew.mates:
			if m.get("cap", false):
				return m.name
		var f := _man("front")
		return f.pname if f else ""

	## Доску поднимают за изголовье, и он уходит ногами вперёд.
	func _slip(dt: float) -> void:
		var k := smoothstep(0.0, 2.0, _t)
		transform = Transform3D(_at0.basis * Basis(Vector3.RIGHT, 0.55 * k), _at0.origin)
		if _t < 1.4:
			return
		_speed += dt * (4.2 if _sunk < 1.5 else 9.0)
		_sunk += _speed * dt
		var o := Vector3(0, 0.05, minf(_sunk, 1.9))
		var fall := maxf(0.0, _sunk - 1.5)
		var down := transform.basis.inverse() * Vector3(0, -fall, 0)
		_body.position = o + down
		if _cloth:
			_cloth.position = o + down
		var p := _body.global_position
		var l := G.water.level(p)
		if not _splash and l > -900.0 and p.y < l + 0.1 or _splash == false and _t > 7.0:
			_splash = true
			Fx.splash(Vector3(p.x, maxf(l, p.y - 1.0), p.z), 1.1)
			G.snd.at("splash1", p, -4.0)
		if _splash and (p.y < l - 1.8 or _t > 9.0):
			_body.visible = false
			if _cloth:
				_cloth.visible = false
			_go("stow")

	## Что делает на палубе этот человек: место в осях судна и поворот.
	func serve(b: Mate, q: Person, h: Farewell.Hand, dt: float) -> void:
		b.task = ""
		b.tool = ""
		q.poles = 0 if not stage in ["bear", "rail", "word", "tip", "heave", "bridge"] else q.poles
		if stage == "word" and h.part == "front" or stage == "tip" and h.part == "front":
			q.poles = -1
		if stage == "embark":
			_climb(b, q, h, dt)
			return
		if stage == "bridge":
			var to: Vector3 = _land.pace(h.part)
			if to != Vector3.INF:
				var go := to - (b.post.at as Vector3)
				b.post.at = (b.post.at as Vector3) + go.limit_length(dt * 1.6)
				if G.flat(go).length() > 0.01:
					b.post.yaw = lerp_angle(float(b.post.yaw), atan2(-go.x, -go.z), 1.0 - exp(-dt * 6.0))
				b.stride = 0.9
				q.state = "walk"
				return
		if h.part == "caller":
			var o := _land.rail()
			if _arrive(b, q, o, -signf(o.x) * PI * 0.5, dt, 1.9):
				_land.shout(q)
			return
		if stage == "aloft":
			var o := _low + Vector3(-0.5 if h.part == "front" else 0.5, 0, 1.1)
			if _arrive(b, q, o, 0.0, dt, 1.7) and _up:
				b.task = "haul"
				q.state = "work"
			return
		if stage in ["rail", "heave"] and not _up and h.part in ["front", "rear"]:
			var z := -1.0 if h.part == "front" else 1.0
			q.poles = 0
			if _arrive(b, q, _mid + Vector3(0, 0, z), 0.0 if z > 0.0 else PI, dt, 1.6):
				b.task = "lift"
				q.state = "work"
			return
		var at := _mid
		var face := _mid
		var task := ""
		var sp := 1.6
		match h.part:
			"front":
				match stage:
					"fetch":
						if not _got:
							at = _mid
							if _arrive(b, q, at, 0.0, dt, 1.9):
								task = "lift"
								h.t += dt
								if h.t > 1.3:
									_got = true
									_at0 = transform
							q.state = "work" if task != "" else q.state
							b.task = task
							return
						at = _head(-0.95)
						face = transform.origin
					"lay":
						at = _head(-0.95)
						face = _at0.origin
						task = "lift"
					"bear":
						at = _mid + Vector3(0, 0, -1.0)
						face = at + Vector3(0, 0, -1)
						sp = 1.0
					"sew":
						at = _mid + Vector3(0.62, 0, -0.45)
						task = "sew"
					"heave", "hoist":
						at = _side_at(-1.0) if _land.boat else _land.road[1]
						face = at + (Vector3(_side, 0, 0) if stage == "hoist" else Vector3(0, 0, -1) if _land.boat else _land.road[1] - _land.road[0])
						sp = 1.0
						task = "haul" if stage == "hoist" else ""
					"rail", "word", "tip":
						at = _inner(2.05)
						face = _edge
						sp = 1.0
						task = "lift" if stage == "tip" and _t < 1.6 else ""
					_:
						at = _inner(2.05)
						face = _edge
			"rear":
				match stage:
					"fetch", "lay":
						at = _head(0.95)
						face = _at0.origin if stage == "lay" else transform.origin
						task = "lift" if stage == "lay" else ""
					"bear":
						at = _mid + Vector3(0, 0, 1.0)
						face = _mid
						sp = 1.05
					"sew":
						at = _mid + Vector3(-0.62, 0, 0.45)
						task = "sew"
					"heave", "hoist":
						at = _side_at(1.0) if _land.boat else _land.road[0]
						face = at + (Vector3(_side, 0, 0) if stage == "hoist" else Vector3(0, 0, -1) if _land.boat else _land.road[1] - _land.road[0])
						sp = 1.0
						task = "haul" if stage == "hoist" else ""
					_:
						at = _beside()
						face = _edge
						sp = 1.0
			"watch":
				at = _mid + Vector3(0, 0, -1.55)
				face = _mid + Vector3(0, 0, -4)
				task = "wait"
			_:
				at = _stand(int(h.part.substr(1)))
				face = _edge
		var to := face - at
		if _arrive(b, q, at, atan2(-to.x, -to.z) if G.flat(to).length() > 0.05 else 0.0, dt, sp) and task != "":
			b.task = task
			q.state = "work"

	func _arrive(b: Mate, q: Person, at: Vector3, yaw: float, dt: float, sp: float) -> bool:
		if b._walk(q, {"at": at, "yaw": yaw}, dt, sp):
			b.stride = 0.0
			q.state = "idle"
			return true
		return false

	# --- один на палубе

	func bury_alone() -> void:
		mine = true
		if _mid == Vector3.INF:
			_place()
		_plank()
		_drape(1.0)
		_body.transform = Transform3D(Basis.IDENTITY.scaled(_body.scale), Vector3(0, 0.05, 0))
		_supply()
		rec.sewn = true
		_hail = false
		_at0 = Transform3D.IDENTITY
		_go("word")
