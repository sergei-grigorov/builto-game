class_name Lifeboat
extends Lighter
## Шлюпка, в которой уходят с гибнущего судна. Висит у борта вровень с палубой, в неё носят припас и садятся с палубы, потом
## травят тали. С этой минуты она живёт сама: судно под ней может уйти на дно. Отходит, ждёт в стороне, подбирает людей из воды
## и гребёт к берегу. Кому не досталось места, держится за борт.

const FREE := 40.0  # столько припаса ложится на свободное место, кг
const GRIPS := 4  # сколько человек удержится за борт
const SWING := 5.0  # сколько выносят шлюпку с палубы за борт, с
const HOP := 1.1  # перешагнуть через борт, с
const DROP := HANG + 1.0

var b: Breaker
var v: Vehicle  # с какого судна
var side := 1.0
var rim := Vector3.ZERO  # где стоят на палубе у этой шлюпки, в осях судна
var berth := Vector3.ZERO  # где она висит, в осях судна
var limit := 0.0  # сколько груза можно взять сейчас, кг
var spare := 0.0  # сколько припаса войдёт вместе с людьми, кг
var runs := 0  # сколько ходок до берега уже сделала
var _from := Transform3D.IDENTITY  # откуда её вынесли или откуда поднимают
var _hops: Dictionary = {}  # кто перелезает: ключ человека -> {from, t}
var _mine: Dictionary = {}  # то же про игрока
var _want: Node3D = null  # кого плывут подобрать
var _dry := Vector3.INF  # куда сходит игрок
var _loads := 0  # сколько раз ещё нести груз на берег


static func hang(of: Breaker, ship: Vehicle, craft: Variant, k: int, n: int) -> Lifeboat:
	if craft is Build.Piece:
		craft = Boats.unship(ship, craft)
	var l := _make(of, craft, k)
	l.v = ship
	l.side = 1.0 if k % 2 == 0 else -1.0
	var z := clampf(((k / 2) - ((n + 1) / 2 - 1) * 0.5) * (6.6 if ship._len < 30.0 else 9.4), -ship._len * 0.30, ship._len * 0.30)
	var davits := ship.parts.filter(func(p: Build.Piece) -> bool: return p.data.get("kind", "") == "davit" and signf(p.xf.origin.x) == l.side)
	if davits.size() >= 2 * (k / 2 + 1):
		davits.sort_custom(func(p: Build.Piece, q: Build.Piece) -> bool: return p.xf.origin.z < q.xf.origin.z)
		z = ((davits[k / 2 * 2] as Build.Piece).xf.origin.z + (davits[k / 2 * 2 + 1] as Build.Piece).xf.origin.z) * 0.5
	l.rim = Repair.rail(ship, z, l.side)
	l.berth = Vector3(l.side * (maxf(absf(l.rim.x) + 0.36, ship._wide * 0.5) + 0.95), l.rim.y - 0.25, z)
	l._from = l._own.global_transform if l._own else ship.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, l.rim.y + 0.35, z))
	l.land = ship.global_transform * l.berth
	l._step = "swing"
	l.global_transform = l._from
	return l


## Уже на воде: после загрузки.
static func adrift(of: Breaker, own: Vehicle, k: int, at: Transform3D) -> Lifeboat:
	var l := _make(of, own, k)
	l._step = "watch"
	l.global_transform = at
	return l


static func _make(of: Breaker, craft: Variant, k: int) -> Lifeboat:
	var l := Lifeboat.new()
	l.b = of
	l.s = of.s
	l.slot = k
	l._own = craft as Vehicle if craft is Vehicle else null
	l._dress(l._own)
	G.folk.add_child(l)
	l.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if l._own:
		l._own.visible = false
		l._own.remove_meta("raw")  # спрятана нарочно: сама не откроется
	return l


## Мест на банках.
func seats() -> int:
	return clampi(_seats.size(), 2, 16)


func put(id: String, n: int) -> int:
	var one := maxf(0.05, Items.weight({"id": id, "n": 1}))
	var k := mini(n, maxi(0, floori((limit - weight()) / one + 0.001)))
	if k <= 0:
		return n
	var old := freight.filter(func(q: Array) -> bool: return q[0] == id)
	if old.is_empty():
		freight.append([id, k])
	else:
		old[0][1] = int(old[0][1]) + k
	_show_pile()
	return n - k


## Человек перешагнул с палубы в шлюпку или его втащили из воды.
func take(m: Dictionary) -> void:
	if m in men:
		return
	var q := s.person(m)
	men.append(m)
	if q == null:
		return
	_hops[Court.key(m)] = {"from": q.global_position, "t": 0.0}
	s._free(q)
	var mind := q.brain as Mate
	mind.shore = true
	mind.ship = null
	mind.post = {}
	mind._goal = {}
	mind.chore = {}
	mind.visit = {}
	q.tied = false
	q.collision_layer = 0
	G.snd.at("step_wood", q.global_position, -8.0)


## Игрок перелезает через борт.
func take_me() -> void:
	var p := G.player
	if me or p.dead:
		return
	if p.vehicle:
		p.leave_vehicle()
	me = true
	_mine = {"from": p.global_position, "t": 0.0}
	p.carried()
	G.snd.at("step_wood", p.global_position, -8.0)


## Перелезли ли все, кто садился.
func settled() -> bool:
	return _hops.is_empty() and _mine.is_empty()


func lower() -> void:
	if _step in ["swing", "hang"]:
		_step = "lower"
		_t = 0.0
		G.snd.any("creak", 3, global_position, -4.0)


## Ходка до берега с припасом: двое гребут, остальные готовят следующую.
func ferry(who: Array, to: Vector3) -> void:
	for m: Dictionary in who:
		take(m)
	trip = true
	land = to
	lower()


## Плыть к берегу.
func leave(to: Vector3) -> void:
	land = to
	_want = null
	_go("row", _strand())


## Плыть за человеком в воде.
func fetch(who: Node3D) -> void:
	_want = who
	_go("fetch", who.global_position)


## Куда утыкается носом: ещё вода, а до суши пара шагов.
func _strand() -> Vector3:
	var w := Squad.bank_of(land, 40.0)
	if w == Vector3.INF:
		w = land
	var d := ((land - global_position) * Vector3(1, 0, 1)).normalized()
	return w + d.cross(Vector3.UP) * (slot * 3.2 - 1.6)


## Где висит сейчас: вместе с судном, а залило палубу - всплывает сама.
func _hung() -> Transform3D:
	var p := v.global_transform * berth
	var l := G.water.level(p)
	if l > -900.0:
		p.y = maxf(p.y, l - 0.12)
	return Transform3D(Basis(Vector3.UP, v.global_rotation.y), p)


func _process(dt: float) -> void:
	for k: String in _hops.keys():
		_hops[k].t = float(_hops[k].t) + dt
		if float(_hops[k].t) >= HOP:
			_hops.erase(k)


func _physics_process(dt: float) -> void:
	_t += dt
	var there := is_instance_valid(v) and not v.lost
	for i in _oars.size():
		_oars[i].active = _step in ["row", "off", "home", "fetch"] and i * 2 < men.size()
	match _step:
		"swing":
			# С палубы - вверх и за борт, на талях.
			if not there:
				_step = "watch"
				return
			var u := smoothstep(0.0, SWING, _t)
			var to := _hung()
			global_transform = Transform3D(Basis(Vector3.UP, lerp_angle(_from.basis.get_euler().y, to.basis.get_euler().y, u)), _from.origin.lerp(to.origin, u) + Vector3(0, sin(u * PI) * 1.2, 0))
			if _t > SWING:
				_step = "hang"
				_t = 0.0
		"hang":
			if there:
				global_transform = _hung()
			else:
				_step = "watch"
		"lower":
			var to := _hung() if there else global_transform
			var l := G.water.level(to.origin)
			if l > -900.0:
				to.origin.y = lerpf(maxf(to.origin.y, l - 0.12), l - 0.12, smoothstep(0.0, DROP, _t))
			global_transform = to
			if _t > DROP and settled():
				G.snd.any("splash", 3, global_position, -4.0)
				if trip:
					_go("row", _strand())
				elif there:
					_go("off", _aside())
				else:
					_step = "watch"
		"off", "row", "fetch":
			_sail(dt)
		"watch":
			# Ждёт в стороне носом к судну, качаясь на волне.
			var p := global_position
			var l := G.water.level(p)
			if l > -900.0:
				p.y = l - 0.12
			var d := (v.global_position - p) if there else -global_basis.z
			_put(p, lerp_angle(global_rotation.y, atan2(-d.x, -d.z), 1.0 - exp(-dt * 0.6)))
		"unship":
			_unship()
		"home":
			if not there:
				trip = false
				_step = "watch"
				return
			var to := _hung().origin
			if _way.is_empty() or G.flat(global_position).distance_to(G.flat(to)) < 1.6:
				_step = "raise"
				_t = 0.0
				_from = global_transform
				return
			_way[-1] = to
			_move(_way[0], dt)
		"raise":
			if not there:
				trip = false
				_step = "watch"
				return
			var to := _hung()
			var k := smoothstep(0.0, DROP, _t)
			global_transform = Transform3D(Basis(Vector3.UP, lerp_angle(_from.basis.get_euler().y, to.basis.get_euler().y, k)), _from.origin.lerp(to.origin, k))
			if _t > DROP:
				trip = false
				runs += 1
				_step = "hang"
				_t = 0.0
				b.back(self)
		"land":
			# Сошли все: игрок перешагнул на сухое, люди вышли сами.
			if _mine.is_empty() and me:
				me = false
				_free_me(_dry)
			if not me and (_t > 12.0 or men.all(func(m: Dictionary) -> bool: return s.person(m) == null or (s.person(m).brain as Mate).trip == null)):
				_beach()
				return
	if is_instance_valid(_own) and not _step in ["swing", "hang", "lower"]:
		_own.global_transform = global_transform  # спрятанная настоящая идёт следом: по ней шлюпку найдут после загрузки
	if me and G.player.dead:
		_mine = {}
		_free_me(G.player.global_position)  # умер в шлюпке: очнётся на берегу, а не на вёслах
	if me:
		_carry_me(dt)


## Плывёт: в сторону от судна, к берегу или за человеком.
func _sail(dt: float) -> void:
	if _step == "fetch":
		if not is_instance_valid(_want):
			_step = "watch"
			return
		if global_position.distance_to(_want.global_position) < 2.6:
			if _want == G.player:
				take_me()
			else:
				b.haul_in(self, _want as Person)
			_want = null
			_step = "watch"
			return
		if _way.is_empty():
			_way = [_want.global_position]
		_way[-1] = _want.global_position
	if not _way.is_empty():
		_move(_way[0], dt)
		return
	if _step == "row" and trip:
		_step = "unship"
		_loads = maxi(1, ceili(weight() / (60.0 * maxi(1, men.size()))))
	elif _step == "row":
		_step = "land"
		_out()
	else:
		_step = "watch"
	_t = 0.0
	G.snd.at("thud" if _step != "watch" else "splash1", global_position, -8.0)


func _carry_me(dt: float) -> void:
	var p := G.player
	var at := global_transform * Vector3(0, 0.30, _len * 0.34) if _step != "land" else _dry
	if not _mine.is_empty():
		_mine.t = float(_mine.t) + dt
		var u := clampf(float(_mine.t) / float(_mine.get("long", HOP)), 0.0, 1.0)
		at = (_mine.from as Vector3).lerp(at, smoothstep(0.0, 1.0, u)) + Vector3(0, sin(u * PI) * 0.45, 0)
		if u >= 1.0:
			_mine = {}
	p.global_position = at
	p.velocity = Vector3.ZERO
	p.reset_physics_interpolation()


## В сторону от судна, чтобы не затянуло и не накрыло мачтой.
func _aside() -> Vector3:
	var far := 12.0 + v._len * 0.6
	var out := (v.global_basis.x * Vector3(1, 0, 1)).normalized() * side
	for a: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6]:
		for k: float in [1.0, 0.6]:
			var p := global_position + out.rotated(Vector3.UP, a) * far * k
			if Seaway.depth(p) > 0.4:
				return p
	return global_position + out * 4.0


## Сухое место на берегу для k-го человека.
func _ground(k: int) -> Vector3:
	var d := ((land - global_position) * Vector3(1, 0, 1)).normalized()
	var by := d.cross(Vector3.UP) * ((k % 3 - 1) * 1.3 + slot * 3.0) + d * (k / 3) * 1.3
	var p := land + by
	for q: float in [0.6, 0.3, 0.0]:
		if not Breaker.dry(p):
			p = land + by * q  # берег узкий: теснее друг к другу
	p.y = G.world.top(p.x, p.z) + 0.05
	return p


## Груз ходки выносят на берег на себе, раз за разом, в запас отряда.
func _unship() -> void:
	var going := false
	for i in men.size():
		var q := s.person(men[i])
		if q == null:
			continue
		var mind := q.brain as Mate
		if mind.trip != null:
			going = true
		elif _loads > 0 and not freight.is_empty():
			var to := _ground(i)
			mind.trip = Trip.work(PackedVector3Array([q.global_position, to]), [{"t": 0.7, "face": to + (to - q.global_position), "fn": _land_some}], Breaker._look(freight[0][0]))
			mind.trip.task = "drop"
			going = true
	if going and _t < 150.0:
		return
	while not freight.is_empty():
		_land_some()
	if is_instance_valid(v) and not v.lost:
		_go("home", _hung().origin)
	else:
		trip = false
		_step = "watch"


## Одна ноша легла на берег.
func _land_some() -> void:
	_loads -= 1
	var left := 60.0
	for q: Array in freight.duplicate():
		var one := maxf(0.05, Items.weight({"id": q[0], "n": 1}))
		var n := mini(int(q[1]), maxi(1, floori(left / one)))
		s.add(q[0], n)
		q[1] = int(q[1]) - n
		left -= one * n
		if int(q[1]) <= 0:
			freight.erase(q)
		if left <= 0.0:
			break
	if s.depot == Vector3.INF or s.depot.distance_to(land) > 60.0:
		s.depot = Vector3(land.x, G.world.top(land.x, land.z), land.z)
	_show_pile()
	G.snd.at("place_wood2", land, -6.0)


## Место в шлюпке. Кому не хватило банки, тот держится за борт в воде.
func seat(m: Dictionary) -> Array:
	if _step == "land":
		return []
	var i := men.find(m)
	if i < 0 or _seats.is_empty():
		return []
	var out: Array
	if i < _seats.size():
		var a: Array = _seats[i]
		out = [global_transform * ((a[0] as Vector3) - Vector3(0, 0.10, 0)), global_rotation.y + (PI if a[1] else 0.0), a[1] and _step in ["row", "off", "home", "fetch"]]
	else:
		var k := i - _seats.size()
		var e := 1.0 if k % 2 == 0 else -1.0
		out = [global_transform * Vector3(e * 1.05, -1.15, 0.7 - (k / 2) * 1.5), global_rotation.y + e * PI * 0.5, false, "idle"]
	var h: Dictionary = _hops.get(Court.key(m), {})
	if not h.is_empty():
		var u := clampf(float(h.t) / HOP, 0.0, 1.0)
		out[0] = (h.from as Vector3).lerp(out[0], smoothstep(0.0, 1.0, u)) + Vector3(0, sin(u * PI) * 0.45, 0)
		out[2] = false
	return out


## Причалили: каждый выходит сам, припас сложен рядом.
func _out() -> void:
	for i in men.size():
		var q := s.person(men[i])
		if q == null:
			continue
		var mind := q.brain as Mate
		mind.trip = Trip.walk(PackedVector3Array([q.global_position, _ground(i)]))
		mind.trip.after = func() -> void: q.collision_layer = G.LAYER_BODY
		q.state = "walk"
	if me:
		_dry = _ground(4)
		_mine = {"from": G.player.global_position, "t": 0.0, "long": maxf(HOP, G.player.global_position.distance_to(_dry) / 2.2)}
	while not freight.is_empty():
		_land_some()


## Сама шлюпка остаётся на песке: настоящая или та, что лежала на рострах.
func _beach() -> void:
	var at := Transform3D(Basis(Vector3.UP, global_rotation.y), global_position + Vector3(0, 0.25, 0))
	if is_instance_valid(_own):
		_own.stow(null, true)
		_own.global_transform = at
		_own.reset_physics_interpolation()
		_own.visible = true
		_own.moored = true
	else:
		Shipwright.spawn("dinghy", at).moored = true
	_own = null
	b.landed(self)


func _drop() -> void:
	for m: Dictionary in men:
		var q := s.person(m)
		if q:
			q.collision_layer = G.LAYER_BODY
	super()
	b.boats.erase(self)
