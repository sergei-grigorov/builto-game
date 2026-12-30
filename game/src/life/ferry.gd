class_name Ferry
extends Tender
## Грузовая лодка заказа (Freight): деревенская от причала, шлюпка самого судна или плот, который только что связали. Ходит кругом: у
## берега её разгружают и нагружают, у борта ноши поднимают на палубу и спускают проданное. Дела больше нет - на своё место.

const STILL := 45.0  # дольше у берега или у борта не ждут
const HOLD := 80.0  # столько держат лодку под бортом, пока игрок принимает свой заказ

var o: Freight.Order
var craft: Dictionary = {}  # чем возят: idle, own, ship, raft
var hold: Array = []  # ноши в лодке
var cap := 220.0
var crew: Squad = null  # на вёслах команда игрока
var spot: Array = []  # место у берега: [точка, поворот]
var _busy_sling := false
var _wait := 0.0  # сколько уже стоит без дела
var _aloft: Freight.Stower = null  # старший поднялся на борт носить в трюм
var _climb_k := 0.0
var _down := false
var _down_at := 0
var _mates: Array = []  # люди из команды игрока, записями
var _need := 2
var _dress_y := 0.0
var homing := false  # заказа уже нет: только догрести до берега
var _left_us := false  # дело кончено, ждёт, пока выйдут люди


## Вывести лодку. null - грести некому.
static func launch(F: Freight, of: Freight.Order, c: Dictionary) -> Ferry:
	var f := Ferry.new()
	f.o = of
	f.craft = c
	f.cap = float(c.kg)
	f.host = G.folk.dockside
	f.t = of.trip
	f.ship = of.ship
	f.b = of.v
	var used := of.ferries.filter(func(q: Variant) -> bool: return is_instance_valid(q))
	while used.any(func(q: Ferry) -> bool: return q.slot == f.slot):
		f.slot += 1
	if c.kind in ["idle", "own"]:
		var s: Vehicle = c.get("ship")
		f.spot = [c.at, float((c.c as Dockside.Craft)._idle[c.i][1]) if c.kind == "idle" else s.global_rotation.y]
	else:
		for q: Array in of.docks:
			if used.all(func(e: Ferry) -> bool: return G.flat(e.spot[0]).distance_to(G.flat(q[0])) > 2.0):
				f.spot = q
				break
		if f.spot.is_empty():
			f.spot = of.docks[of.docks.size() - 1]
	var men := f._hire(F)
	if men < 2:
		f.free()
		return null
	G.folk.add_child(f)
	f.dress()
	if c.kind == "idle":
		(c.c as Dockside.Craft).lent[c.i] = true
		(c.c as Dockside.Craft)._show(c.i, false)
	elif c.get("ship") != null:
		(c.ship as Vehicle).visible = false
		(c.ship as Vehicle).remove_meta("raw")  # спрятано нарочно: само не откроется
		(c.ship as Vehicle).set_meta("lent", true)
		(c.ship as Vehicle).set_meta("layer", (c.ship as Vehicle).collision_layer)
		(c.ship as Vehicle).collision_layer = 0  # вместо неё ходит эта лодка: о невидимую не спотыкаются
	if c.kind == "ship":
		f._step = "lower"
		f._put(f._side(1.0), of.ship.global_rotation.y, 1.0)
	else:
		f._step = "crew"
		f._put(f._quay(), f._quay_yaw())
	f.chart(f._side(0.0), f._quay())
	G.folk.dockside.tenders.append(f)
	return f


## Кто на вёслах: у шлюпки судна - его люди, у деревенской лодки - свободные жители, а деревня далеко - просто двое с берега.
func _hire(_F: Freight) -> int:
	if craft.kind == "ship" and o.mine:
		crew = G.folk.fleet.of(o.ship)
		if crew == null:
			return 0
		_mates = Freight._rowers(crew).slice(0, 2 if Freight._rowers(crew).size() < 4 else 3)
		_need = _mates.size()
		if _need < 2:
			return 0
		for m: Dictionary in _mates:
			var q := crew.person(m)
			crew._free(q)
			var b := q.brain as Mate
			b.ferry = self
			b.shore = true
			b.ship = null
			b.post = {}
			b.stow = null
		return _need
	if craft.kind == "ship":
		_need = 3
		for i in 3:
			man_up(G.folk.villages.get(t.get("from", b.id), b), i)
		return 3
	if G.folk._live.has(b.id):
		var free := Freight.idlers(b)
		var at := _quay()
		free.sort_custom(func(p: Person, q: Person) -> bool: return p.global_position.distance_to(at) < q.global_position.distance_to(at))
		if free.size() < 2:
			return 0
		_need = 3 if free.size() > 4 else 2
		for i in _need:
			var q: Person = free[i]
			var w := Rower.new()
			w.boat = self
			w.i = i if _need > 2 or i == 0 else 2
			w.ghost = false
			q._get_up()
			q.state = "idle"
			q.brain = w
			men.append(q)
		return _need
	if int(b.get("pop", 0)) < 2:
		return 0
	if G.player.global_position.distance_to(_quay()) > 70.0:
		for i in 2:
			man_up(b, i * 2)
		return 2
	# Город за домами: гребцы выходят из-за склада и идут к лодке.
	var door := G.folk.dockside.door(b)
	if door == Vector3.INF:
		return 0
	for i in 2:
		G.folk.dockside._hire.append([self, func() -> void:
			if done:
				return
			var w := Rower.new()
			w.boat = self
			w.i = i * 2
			men.append(Brain.spawn(b, 300 + slot * 2 + i, "fisher", door, w))])
	return 2


func dress() -> void:
	if craft.kind == "raft":
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(Rafting.craft(Rafting.bundle()))
		_dress_y = 0.0
		for q: Vector3 in [Vector3(-0.42, 0.40, -1.35), Vector3(0.42, 0.40, -1.35)]:
			_seats.append([q, true])
		return
	var own := craft.get("ship") as Vehicle
	if own and not Rowing.seats(own.parts, Transform3D.IDENTITY).is_empty() and own.parts.any(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "keel"):
		# Своя лодка деревни или игрока: такая, какая есть.
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		var low := 0.0
		for p: Build.Piece in own.parts:
			if p.data.get("form", "") == "keel":
				low = p.xf.origin.y - Shaped.KEEL.x * 0.5
		var turn := Transform3D(Basis.IDENTITY, Vector3(0, 0.12 - Rowing.draft(own.parts) - low, 0))
		var body := Node3D.new()
		body.transform = turn
		add_child(body)
		Rowing.copy(own, body)
		_oars = Rowing.hull(self, own.parts, turn)
		_seats = Rowing.seats(own.parts, turn)
		while _seats.size() < 2:
			_seats.append(_seats[0])
		return
	super()


func alive() -> bool:
	return true  # заказ кончился или судно ушло - догребёт до своего места


func what() -> String:
	return Lang.t("Возим груз с судна на берег") if _step in ["take", "row", "unload"] else Lang.t("Возим груз на судно") if _step in ["load", "home", "give"] else Lang.t("Ставим лодку на место") if _step in ["park", "raise"] else Lang.t("Собираемся за грузом")


# --- места


func _quay() -> Vector3:
	var p: Vector3 = spot[0]
	return Vector3(p.x, Dockside.mirror(p) - 0.12, p.z)


func _quay_yaw() -> float:
	return float(spot[1])


## Вдоль борта встают несколько лодок: сперва с береговой стороны, потом с другой. Место занято - ждут чуть поодаль.
func _side(k: float) -> Vector3:
	if not is_instance_valid(ship):
		return _quay()
	var rows := maxi(1, int(ship._len / 7.5))
	var n := slot % (rows * 2)
	var p := _beside(k, 1.0 if n < rows else -1.0, ((n % rows) - (rows - 1) * 0.5) * 6.4)
	if _step == "home" and host.tenders.any(func(q: Variant) -> bool: return is_instance_valid(q) and q != self and q is Ferry and is_same((q as Ferry).ship, ship) and (q as Ferry)._step in ["give", "take", "lower", "raise"] and G.flat((q as Node3D).global_position).distance_to(G.flat(p)) < 3.0):
		p += ((p - ship.global_position) * Vector3(1, 0, 1)).normalized() * 6.5
	return p


## Точка на суше, с которой носят в эту лодку.
func bank() -> Vector3:
	return Freight.bank_at(o, _quay())


# --- груз


func weight() -> float:
	var kg := 0.0
	for l: Dictionary in hold:
		kg += float(l.kg)
	return kg


## Войдёт ли ещё ноша: в счёт и те, что сюда уже несут.
func fits(kg: float) -> bool:
	return weight() + _coming() + kg <= cap + 6.0 and hold.size() < 12


func _coming() -> float:
	var kg := 0.0
	for l: Dictionary in o.lots:
		if int(l.get("f", 0)) == get_instance_id() and int(l.get("busy", 0)) != 0:
			kg += float(l.kg)
	return kg


## Ноша в лодке.
func take(l: Dictionary) -> void:
	l.at = "boat"
	hold.append(l)
	_wait = 0.0
	_stacked()


func let_go(l: Dictionary) -> void:
	hold = hold.filter(func(q: Dictionary) -> bool: return not is_same(q, l))
	_wait = 0.0
	_stacked()


func _stacked() -> void:
	stack(hold.map(func(l: Dictionary) -> Array: return [l.id, l.n]), hold.size())
	G.snd.at("place_wood2", global_position, -10.0)


func _show() -> void:
	super()
	if _pile and craft.get("kind", "") == "raft":
		_pile.position = Vector3(0, 0.12, 0)


func _lots() -> Array:
	return Cargo.RAFT if craft.get("kind", "") == "raft" else super()


# --- ход


func _physics_process(dt: float) -> void:
	super(dt)
	if craft.get("kind", "") == "raft" and not done:
		# Плот оседает под грузом.
		_dress_y = lerpf(_dress_y, -0.10 * weight() / cap, minf(1.0, dt))
		global_position.y += _dress_y


func work(dt: float) -> void:
	var off := homing or o.over or o.gone or Dockside.dead(o.v) or not is_instance_valid(ship) or ship.lost
	_wait += dt
	match _step:
		"crew":
			_rest(dt)
			var here := men.filter(func(q: Variant) -> bool: return is_instance_valid(q) and (not (q as Person).brain is Rower or ((q as Person).brain as Rower).aboard)).size()
			if here >= _need or here > 0 and _t > 70.0:
				_step = "load"
				_t = 0.0
				_wait = 0.0
			elif _t > 120.0:
				_step = "park"
		"lower":
			if off:
				_step = "raise"
				_t = 0.0
			else:
				if _late < 40.0 and not o.mine and (men.size() < _need or men.any(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).boarding != null)):
					_late += dt
					_t = 0.0  # ждут, пока гребцы поднимутся из трюма и сядут
				if hang(dt, false):
					_at_ship("take")
		"give":
			_moor_by(dt)
			if off and craft.kind == "ship" and is_instance_valid(ship) and not ship.lost:
				_home_from_deck()
				_at_ship("take")  # своё судно рядом: шлюпку поднимают, а не гонят к берегу
			elif off:
				_home_from_deck()
				_go("row", _quay())
			elif not _busy_sling:
				var l := _first(true)
				if l.is_empty():
					_at_ship("take")
				elif not l.has("parcel") or G.folk.freight.crewed(o):
					_hoist(l, true)
				elif _wait > HOLD:
					# Под бортом постояли, никто не принял: обратно на берег, попробуют позже.
					for e: Dictionary in hold:
						if e.has("parcel"):
							e.late = G.sky.time + 0.03
					G.say(Lang.t("Лодка с твоим заказом ушла к берегу: принять некому"), "bad")
		"take":
			_moor_by(dt)
			if _short():
				_late += dt  # гребцы ещё на судне или перелезают: без них не отходят
			elif not _busy_sling:
				_take(off)
		"row":
			if _way.is_empty():
				_land()
				_step = "unload"
				_t = 0.0
				_wait = 0.0
				return
			_move(_way[0], dt)
		"unload":
			_rest(dt)
			for l: Dictionary in hold.duplicate():
				if l.has("parcel") and l["in"] and G.folk.freight.waits(o, l):
					let_go(l)
					G.folk.freight._lay(o, l, "shore")
			if hold.is_empty() or not hold.any(func(l: Dictionary) -> bool: return not l["in"]):
				_step = "load"
				_t = 0.0
				_wait = 0.0
			elif off and _wait > 20.0 or _wait > STILL * 3.0:
				# Ночь или все разошлись: гребцы выкладывают сами.
				for l: Dictionary in hold.duplicate():
					if int(l.get("busy", 0)) == 0 and not l["in"]:
						let_go(l)
						G.folk.freight._lay(o, l, "shore")
		"load":
			_rest(dt)
			_load(off)
		"home":
			if off and hold.is_empty() and craft.kind != "ship":
				_way.clear()
				_step = "row"
				_way = [_quay()]
			elif come(dt):
				_climb()
				_at_ship("give")
		"raise":
			# Заказ закрыт, а судно у борта: шлюпку всё равно поднимают на глазах, а не убирают в тот же миг.
			if hang(dt, true) or ship.lost or ship.sunk:
				done = true
		"park":
			_rest(dt)
			if _t > 2.5 and not _helping():
				done = true


func _at_ship(step: String) -> void:
	_step = step
	_t = 0.0
	_wait = 0.0


func _moor_by(dt: float) -> void:
	var p := _side(0.0)
	_put(global_position.lerp(p, 1.0 - exp(-dt * 3.0)), lerp_angle(global_rotation.y, ship.global_rotation.y if is_instance_valid(ship) else global_rotation.y, 1.0 - exp(-dt * 2.0)))


func _first(into: bool) -> Dictionary:
	for l: Dictionary in hold:
		if l["in"] == into and int(l.get("busy", 0)) == 0 and float(l.get("late", 0.0)) <= G.sky.time:
			return l
	return {}


## У борта: спустить проданное. Полна лодка или снимать больше нечего - к берегу.
func _take(off: bool) -> void:
	var some := false
	var next: Dictionary = {}
	for l: Dictionary in o.lots if not off else []:
		if l["in"] or l.get("done", false) or not l.at in ["deck", "hold"]:
			continue
		some = true
		if l.at == "deck" or o.hatch.flat or Freight.bulky(l) and Freight.through(o):
			if int(l.get("busy", 0)) == 0 and not l.has("sling") and next.is_empty() and fits(float(l.kg)):
				next = l
	if not next.is_empty():
		_hoist(next, false)
		return
	if some and _wait < STILL and fits(10.0):
		return  # наверх ещё поднимают
	if not off and _wait < STILL * 2.0 and (_wants_aloft() or _aloft and _aloft._lot != null):
		return  # старший ещё носит в трюм
	if _climb_k > 0.05:
		# Слезает тем же путём, каким поднялся. А если его самого уже нет, лодка не ждёт.
		if not _down:
			_down = true
			_down_at = Time.get_ticks_msec()
		elif Time.get_ticks_msec() - _down_at > 6000:
			_home_from_deck()
		return
	if craft.kind == "ship" and hold.is_empty() and (off or not _more_ashore() or not Freight.working()):
		_step = "raise"
		_t = 0.0
		return
	if _ask.get("way") != null or _t > 25.0:
		_go("row", _quay())


## Есть ли на берегу что везти на судно.
func _more_ashore() -> bool:
	return o.lots.any(func(l: Dictionary) -> bool: return l["in"] and not l.get("done", false) and l.at in ["store", "shore"] and o.covered(l) and not G.folk.freight.waits(o, l) and (l.id != "cannon" or craft.kind == "raft"))


## У берега: ждут, пока нагрузят. Полна - к судну; грузить нечего, но на судне есть что снять - идут пустыми.
func _load(off: bool) -> void:
	if off or not Freight.working() and hold.is_empty():
		if craft.kind == "ship" and is_instance_valid(ship) and not ship.lost and not o.gone:
			_leave("home")
		else:
			_step = "park"
			_t = 0.0
		return
	if _coming() > 0.0 and _wait < STILL * 2.0:
		return
	var more := _more_ashore()
	var out := o.lots.any(func(l: Dictionary) -> bool: return not l["in"] and not l.get("done", false) and l.at in ["hold", "deck"])
	if not hold.is_empty() and (not more or not fits(10.0) or _wait > STILL):
		_leave("home")
	elif hold.is_empty() and out and (not more or _wait > 6.0 and o.count("shore", true) == 0):
		_leave("home")
	elif hold.is_empty() and not more and not out:
		if craft.kind == "ship":
			_leave("home")
		else:
			_step = "park"
			_t = 0.0


func _leave(step: String) -> void:
	if _helping() or _ask.get("way") == null and _t < 30.0:
		return  # ждут своих на вёслах
	_go(step, _side(0.0))


## Поднять ношу на палубу или спустить с неё: блок на рее, а у низкого борта - с рук на руки.
func _hoist(l: Dictionary, up: bool) -> void:
	_busy_sling = true
	var F := G.folk.freight
	var me_: WeakRef = weakref(self)
	var of := o
	if up:
		let_go(l)
	F.hoist(o, l, up, {"boat": self, "p": Vector3(0, 0.55, 0.45)}, func(to: String) -> void:
		var f := me_.get_ref() as Ferry
		if f:
			f._busy_sling = false
			f._wait = 0.0
		if up:
			F._lay(of, l, to if not l.has("parcel") or F.crewed(of) else "hold")
		elif l.at in ["hold", "deck"]:
			if l.at == "hold" and not F._unship(of, l, "hold"):
				return
			if f:
				f.take(l)
			else:
				F._lay(of, l, "shore"))


# --- люди


## Что делает человек с этой лодки: [куда, скорость]. INF - место ему задано.
func hand(q: Person, i: int, dt: float) -> Array:
	var last := i == _need - 1 or i == 2
	if last and _step in ["give", "take"] and is_instance_valid(ship) and (_climb_k > 0.0 or _wants_aloft()):
		return _on_board(q, i, dt)
	if not q._steps.is_empty():
		# Пока лодка у берега, гребцы и сами носят.
		q.collision_layer = G.LAYER_BODY
		var go := q._follow(dt)
		return [go, (1.3 if q._load.visible else 1.7) if go != Vector3.ZERO else 0.0]
	if _behind(q, i):
		# Шлюпка ушла без него: он на судне, и до берега ему идти не по чему. Ждёт на палубе, а вернулась к борту - садится.
		if _step in ["take", "give"]:
			Boarding.aboard_boat(q, ship, self, [], seat(i)[0])
			if q.boarding:
				q.boarding.wait = i * 2.2  # через борт по одному
		else:
			q.state = "idle"
			q.brain.task = ""
			q.velocity = Vector3.ZERO
			var on := ship.global_transform * _waits_at(i)
			if G.flat(on - q.global_position).length() > 0.8 or absf(on.y - q.global_position.y) > 0.8:
				# По палубе, а кого застали за бортом - через планширь внутрь.
				var inv := ship.global_transform.affine_inverse()
				var way := Berth.way(ship, inv * q.global_position, inv * on).map(func(p: Vector3) -> Vector3: return ship.global_transform * p)
				Boarding.walk(q, Boarding.road(q.global_position, on, ship) if way.is_empty() else way, ship)
			else:
				q.global_position = on
		return [Vector3.INF, 0.0]
	if _adrift(q, i):
		# Судна под ним уже нет, а до берега вода: он с рейсом, в своей лодке.
		Boarding.walk(q, Boarding.road(q.global_position, seat(i)[0]), self)
		return [Vector3.INF, 0.0]
	if _strayed(q, i):
		# Нёс и бросил на полдороге: возвращается в лодку ногами, а не оказывается в ней.
		q.collision_layer = G.LAYER_BODY
		q._steps = _aboard_again(q.global_position, i)
		q._on = false
		q._left = 0.0
		return [Vector3.ZERO, 0.0]
	if _step in ["load", "unload"] and i > 0 and _hop < 0.0 and not _crossed(i) and G.terrain.loaded(global_position) and Freight.working():
		_hop = 1.5
		var steps := G.folk.freight._job(o, q, true)
		if not steps.is_empty():
			# С банки на берег, а после дела через борт обратно.
			var to := bank()
			var sit: Vector3 = seat(i)[0]
			var inv := global_transform.affine_inverse()
			var e := Boarding.over(self, sit, to)
			var rail := {"on": self, "p": inv * (e[0] as Vector3)}
			q._steps = [Freight.ride([rail, {"p": e[1]}, {"p": to}], "")] + steps + _aboard_again(o.pile.origin, i)
			q._on = false
			q._left = 0.0
	return super(q, i, dt)


## С берега в лодку: по дороге порта к месту против неё и через борт на свою банку.
func _aboard_again(from: Vector3, i: int) -> Array:
	var to := bank()
	var sit: Vector3 = seat(i)[0]
	var inv := global_transform.affine_inverse()
	var e := Boarding.over(self, sit, to)
	# У борта место одному: остальные ждут на берегу лицом к лодке.
	var me_: WeakRef = weakref(self)
	var turn := {"go": Vector3.INF, "r": 1.0, "do": "wait", "t": 25.0, "face": global_position, "carry": "", "fn": Callable(), "each": func() -> bool:
		var f := me_.get_ref() as Ferry
		return f == null or not f._crossed(i)}
	return Freight._road(o, from, to, "") + [Freight._step(to, "", 0.0, "", Callable(), Callable(), 1.6), turn, Freight.ride([{"p": e[1]}, {"on": self, "p": inv * (e[0] as Vector3)}, {"on": self, "p": inv * sit}], "")]


## Перебирается ли через борт кто-то другой: садится, выходит или стоит в воде у самой лодки.
func _crossed(i: int) -> bool:
	for k in men.size():
		var q: Variant = men[k]
		if not is_instance_valid(q) or not (q as Person).brain is Tender.Oarsman or ((q as Person).brain as Tender.Oarsman).i == i:
			continue
		var p := q as Person
		var seat_ := p.global_position.distance_to(seat(((q as Person).brain as Tender.Oarsman).i)[0]) < 0.3
		if not seat_ and (p.boarding != null or not p._steps.is_empty() and p._steps[0].has("ride")) and G.flat(p.global_position - global_position).length() < 5.0:
			return true
	return false


## Гребцы деревенской лодки приходят с берега, а не из трюма судна, за чьим грузом она идёт.
func _from_ship() -> bool:
	return craft.get("kind", "") == "ship"


var _wait_at := {}  # номер гребца -> где он ждёт на палубе, в осях судна


func _waits_at(i: int) -> Vector3:
	if not _wait_at.has(i):
		var d: Vector3 = Freight.hatch_of(ship).deck
		_wait_at[i] = Dockside._bare(ship, d.x + 0.6 * (i - 1), d.z + 0.5)
	return _wait_at[i]


## Кого-то из гребцов в шлюпке ещё нет. Ждут недолго: кто так и не сел, остаётся на судне.
func _short() -> bool:
	return craft.kind == "ship" and not o.mine and _late < 60.0 and men.any(func(q: Variant) -> bool:
		if not is_instance_valid(q) or (q as Person).dead or not (q as Person).brain is Tender.Oarsman or not (q as Person)._steps.is_empty():
			return false
		if (_climb_k > 0.0 or _aloft != null) and ((q as Person).brain as Tender.Oarsman).i in [_need - 1, 2]:
			return false  # старший наверху по делу, см. _on_board
		var p := q as Person
		return p.boarding != null or not Boarding.holds(self, p.global_position))


## Под ногами ни досок, ни причала, ни земли.
func _in_air(q: Person) -> bool:
	var p := q.global_position
	return p.y > G.world.top(p.x, p.z) + 1.6 and Dockside.pave(p) == -INF and G.ray(p + Vector3(0, 0.6, 0), p - Vector3(0, 3.0, 0), G.SOLID, [q.get_rid()] as Array[RID]).is_empty()


## Над водой, и стоять не на чем.
func _adrift(q: Person, i: int) -> bool:
	return _strayed(q, i) and q.global_position.y > G.water.level(q.global_position) + 0.6 and G.water.level(q.global_position) > -900.0 and _in_air(q)


## Остался на судне, когда шлюпка отошла: стоит на его палубе или у его борта выше воды. Чья это лодка, всё равно: и гребец
## деревенской лодки до берега с палубы пешком не дойдёт.
func _behind(q: Person, i: int) -> bool:
	if not is_instance_valid(ship) or ship.lost or q.boarding != null or q.global_position.distance_to(seat(i)[0]) < 2.0:
		return false
	if q.global_position.y < G.water.level(q.global_position) + 0.6:
		return false
	if craft.kind == "ship" and Dockside.hull_at(q.global_position, 0.6) == ship:
		return true
	return Dockside.hull_at(q.global_position, 4.0) == ship and _in_air(q)  # застали, пока перелезал через борт, или палубы под ним ещё нет


## Лодка у берега, а он не в ней: ношу бросил, а обратно не дошёл.
func _strayed(q: Person, i: int) -> bool:
	return _step in ["crew", "load", "unload", "park"] and q.boarding == null and G.terrain.loaded(global_position) and q.global_position.distance_to(seat(i)[0]) > 2.0 and not _behind(q, i)


func seat(i: int) -> Array:
	if i != 2 or craft.kind != "raft":
		return super(mini(i, _seats.size() - 1) if i != 2 else 2)
	return [global_transform * Vector3(0, 0.26, 1.55), global_rotation.y, false]


## Кто-то из гребцов ещё на берегу с ношей.
func _helping() -> bool:
	for q: Variant in _people():
		if is_instance_valid(q) and (not (q as Person)._steps.is_empty() or (q as Person).brain is Tender.Oarsman and (not (q as Person).brain is Rower or ((q as Person).brain as Rower).aboard) and _strayed(q, ((q as Person).brain as Tender.Oarsman).i)):
			return true
	return false


func _people() -> Array:
	return men if crew == null else _mates.map(func(m: Dictionary) -> Person: return crew.person(m))


## Своих на палубе нет - груз в трюм опускает старший лодки.
func _wants_aloft() -> bool:
	return o.hands == 0 and not o.hatch.flat and not G.folk.freight.deck_job(o, true).is_empty()


func _on_board(q: Person, i: int, dt: float) -> Array:
	var rail := (ship.global_transform.affine_inverse() * global_position)
	var edge := Vector3(signf(rail.x) * ship._wide * 0.30, (o.hatch.deck as Vector3).y, clampf(rail.z, -ship._len * 0.3, ship._len * 0.3))
	if _aloft == null:
		_aloft = Freight.Stower.new(o, edge)
		_aloft.guest = true
	if _climb_k < 1.0 or _down:
		_climb_k = clampf(_climb_k + dt / (-1.6 if _down else 1.6), 0.0, 1.0)
		if _down and _climb_k <= 0.0:
			_home_from_deck()
		var a: Vector3 = seat(i)[0]  # со своего места: когда гребцов двое, старший всё равно сидит на корме, а лез он с чужой банки в двух метрах
		var b := ship.global_transform * edge
		var p := a.lerp(b, smoothstep(0.55, 1.0, _climb_k))
		p.y = lerpf(a.y, maxf(a.y, b.y) + 0.1, smoothstep(0.0, 0.7, _climb_k))
		q.global_position = p
		q.velocity = Vector3.ZERO
		q.state = "work"
		q.brain.task = "climb"  # лезет по борту
		return [Vector3.INF, 0.0]
	var on := _aloft.step(q, dt)
	q.brain.task = _aloft.task
	if not on:
		q.state = "idle"
		q.global_position = ship.global_transform * _aloft.at
		q.velocity = Vector3.ZERO
	else:
		_wait = minf(_wait, STILL * 0.5)
	return [Vector3.INF, _aloft.pace]


## Старший спускается обратно в лодку.
func _home_from_deck() -> void:
	_climb_k = 0.0
	_down = false
	for q: Variant in _people():
		if is_instance_valid(q) and _aloft:
			_aloft.drop(q)
	_aloft = null


# --- конец


## Время прыгнуло или заказ закрыли: лодка сразу на своём месте.
func recall() -> void:
	hold.clear()
	if _step in ["row", "home", "take", "give"] and craft.kind != "ship" and not homing and is_inside_tree() and men.any(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).brain is Rower and ((q as Person).brain as Rower).aboard) \
			and Seaway.depth(global_position) > 1.0 and not Rim.hidden(global_position):
		# Посреди воды и на глазах лодка не пропадает из-под гребцов: догребает к берегу, и выходят там.
		homing = true
		_home_from_deck()
		_step = "row"
		_t = 0.0
		_way = [_quay()]
		return
	done = true
	drop()


func drop() -> void:
	if is_queued_for_deletion() or _left_us:
		return
	if me:
		_free_me(bank() + Vector3(0, 0.4, 0) if _step in ["load", "unload", "park", "crew", "row"] else global_position + Vector3(0, 0.8, 0))
	for l: Dictionary in hold:
		Freight._ground(o, l)
	hold.clear()
	_home_from_deck()
	if craft.kind == "idle" and craft.c is Dockside.Craft:
		var c := craft.c as Dockside.Craft
		c.lent.erase(craft.i)
		if c._mm:
			c._show(craft.i, true)
	elif is_instance_valid(craft.get("ship")):
		(craft.ship as Vehicle).visible = true
		(craft.ship as Vehicle).remove_meta("lent")
		(craft.ship as Vehicle).collision_layer = int((craft.ship as Vehicle).get_meta("layer", G.LAYER_VEHICLE))
		(craft.ship as Vehicle).remove_meta("layer")
	if craft.kind == "raft" and not o.over and not o.gone:
		o.rafts += 1
	for m: Dictionary in _mates:
		var q := crew.person(m)
		if q and q.brain is Mate:
			q._drop_steps()
			var w := q.brain as Mate
			w.ferry = null
			w.shore = false
			w.post = {}
			w.ship = crew.vessel
	for q: Variant in men:
		if not is_instance_valid(q):
			continue
		if (q as Person).brain is Rower and (((q as Person).brain as Rower).aboard or not (q as Person).brain.ghost):
			((q as Person).brain as Rower).leave(q, bank())
		elif craft.kind == "ship" and is_instance_valid(ship) and Dockside.hull_at(global_position, 2.0) == ship:
			Boarding.retire(q, ship)  # шлюпку подняли с ними вместе: сходят на палубу, а не остаются висеть за бортом
		elif craft.kind == "ship" and (q as Person).brain:
			Boarding.quit_boat(q)  # у берега: на берег и выходят
		else:
			(q as Person).depart()
	var busy: bool = not men.is_empty() and craft.kind == "ship" and not Rim.hidden(global_position) and is_inside_tree() and not Dockside.hull_at(global_position, 2.0) == ship
	var out := men.duplicate()
	men.clear()
	if busy:
		# Сперва из неё выходят, а уж потом её нет.
		_left_us = true
		set_physics_process(false)
		_wait_out(out, 24)
	else:
		Rafting.let_go(self)  # у борта судна из неё ещё выходят на палубу


## Лодка стоит, пока последний не перешагнул через борт.
func _wait_out(who: Array, n: int) -> void:
	if n <= 0 or not who.any(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).boarding != null):
		queue_free()
		return
	get_tree().create_timer(0.5).timeout.connect(_wait_out.bind(who, n - 1))


## Житель, которого позвали на вёсла: дошёл до лодки, сел, а отвёз - вернулся к своим делам.
class Rower extends Tender.Oarsman:
	var aboard := false
	var off := false  # отвёз и идёт домой

	func label(q: Person) -> String:
		return "%s, %s\n%s" % [q.pname, Lang.t("гребец"), Lang.t("Иду домой") if off else boat.what() if is_instance_valid(boat) and aboard else Lang.t("Иду к лодке")]

	func options(_a: Acts, _q: Person) -> bool:
		return aboard

	func leave(q: Person, to: Vector3) -> void:
		q._drop_steps()
		q._get_up()
		q.collision_layer = G.LAYER_BODY
		if aboard:
			Boarding.send(q, Boarding.beside(to, i) + Vector3(0, 0.05, 0), null, null, Callable(), boat if is_instance_valid(boat) else null)
		q.state = "idle"
		aboard = false
		off = true
		if not ghost:
			q.brain = null

	func drive(q: Person, dt: float) -> Array:
		task = ""
		if off:
			var home: Vector3 = q.village.get("fire", q.village.p)
			if not Brain.seen(q.global_position + Vector3(0, 1, 0)) or Brain.to(q, home).length() < 5.0:
				done = true
			return [Brain.to(q, home).normalized(), 1.4]
		if not is_instance_valid(boat) or boat.done:
			off = true  # лодки больше нет: к своим делам
			done = not ghost
			return [Vector3.ZERO, 0.0]
		var f := boat as Ferry
		if aboard:
			return f.hand(q, i, dt)
		if q._steps.is_empty():
			# К лодке: по берегу, потом через борт.
			var to := f.bank()
			q._steps = Freight._road(f.o, q.global_position, to, "") + [Freight._step(to, "", 0.0, "", Callable(), Callable(), 1.8)]
			q._on = false
			q._left = 0.0
		var go := q._follow(dt)
		if q._steps.is_empty():
			aboard = true
			Boarding.send(q, f.seat(i)[0], f)
			G.snd.any("creak", 3, f.global_position, -12.0)
		return [go, 1.8 if go != Vector3.ZERO else 0.0]
