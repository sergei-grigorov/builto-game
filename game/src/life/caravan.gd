class_name Caravan
extends RefCounted
## Дальняя вылазка по воде: несколько плотов друг за другом. На одном шалаш, на другом костёр на глиняной подушке, на третьем припасы,
## обратно - брёвна. Вяжут их на глазах у берега, на ночь пристают, сидят у огня и спят на плотах. За вторым рейсом такой караван не
## возвращается, поэтому берёт всё сразу. Запись о караване лежит у хозяина (лесоповал, ватага), здесь - ход, вид и дела людей.
## Вдали от игрока это только место на пути, и день идёт по часам.

const GAP := 6.4  # от носа до носа в строю
const SIDE := 3.5  # и бок о бок на стоянке
const MOOR := 5.2  # от середины до середины вдоль берега на ночь: плот длиной четыре метра
const SHOW := 115.0
const LAND := 45.0  # дальше этого на ночь к берегу не сворачивают, спят на плаву
const LOTS := 2  # столько брёвен приносят за раз
const TIE := 0.05  # суток на сборы, когда никто не видит
const WAIT := 40.0
const CARRY := 35.0  # с: дольше этого, да ещё дорогу до брёвен, двух брёвен не ждут
const CHOP := 110.0  # и если их сперва надо срубить

var _run := {}  # номер каравана -> {nodes, on, laying, tying - кто что взял: [номер плота, до какого времени ждут], nb, bank, move, ropes, t}


# --- запись


## way - точки пути по воде, kinds - что на каких плотах. ready - плоты уже связаны.
static func make(way: Array, kinds: Array, men: int, ready := false) -> Dictionary:
	way = way.duplicate()
	for q: Array in [[0, 1], [-1, -2]]:
		# Концы пути - там, где плот весь на воде, а не носом в песке.
		var d: Vector3 = way[q[1]] - way[q[0]]
		way[q[0]] = LogRaft.off(way[q[0]], atan2(-d.x, -d.z), d, d.length() * 0.4)
	return {"id": randi() & 0xffffff, "way": way.map(func(p: Vector3) -> Array: return G.arr(p)), "at": 0.0, "n": men, "stage": "go" if ready else "tie", "t": G.sky.time, "last": G.sky.time,
		"rafts": kinds.map(func(k: String) -> Dictionary: return {"kind": k, "n": LogRaft.LOGS if ready else 0, "tie": 2 if ready else 0, "load": {}})}


## Обратно той же водой.
static func turn_back(f: Dictionary) -> void:
	(f.way as Array).reverse()
	f.at = 0.0
	f.stage = "go"
	f.last = G.sky.time


static func length(f: Dictionary) -> float:
	var s := 0.0
	for i in (f.way as Array).size() - 1:
		s += G.flat(G.vec(f.way[i])).distance_to(G.flat(G.vec(f.way[i + 1])))
	return s


## Точка и направление на пути, на таком расстоянии от начала.
static func _along(f: Dictionary, s: float) -> Array:
	s = maxf(0.0, s)
	var n := (f.way as Array).size()
	for i in n - 1:
		var a := G.vec(f.way[i])
		var b := G.vec(f.way[i + 1])
		var l := G.flat(a).distance_to(G.flat(b))
		var d := ((b - a) * Vector3(1, 0, 1)).normalized()
		if s <= l or i == n - 2:
			return [a + d * minf(s, l), d]
		s -= l
	return [G.vec(f.way[0]), Vector3.FORWARD]


static func night() -> bool:
	return G.sky.hour() > 19.3 or G.sky.hour() < 5.8


## Где голова каравана.
static func head(f: Dictionary) -> Vector3:
	return _along(f, float(f.at))[0]


## Место k-го плота: в пути вереницей, у берега и на ночь - бок о бок. [точка, поворот].
func spot(f: Dictionary, k: int) -> Array:
	var r := _of(f)
	var n: int = (f.rafts as Array).size()
	var far := length(f)
	var at := float(f.at)
	var side := clampf(1.0 - minf(at, far - at) / 22.0, 0.0, 1.0) if f.stage != "tie" else 1.0
	side = smoothstep(0.0, 1.0, side)
	var q := _along(f, at - k * GAP * (1.0 - side))
	var d: Vector3 = q[1]
	var yaw := atan2(-d.x, -d.z)
	var p: Vector3 = q[0]
	if side > 0.0:
		p = p.lerp(_dock(f, r, k, 0 if at < far * 0.5 else 1), side)
	var nb := smoothstep(0.0, 1.0, float(r.nb))
	if nb > 0.0 and k < (r.bank as Array).size():
		p = p.lerp(r.bank[k][0], nb)
		yaw = lerp_angle(yaw, r.bank[k][1], nb)
	return [p, yaw]


## Стоянка k-го плота в начале или в конце пути: бок о бок, и каждый весь на воде.
func _dock(f: Dictionary, r: Dictionary, k: int, end: int) -> Vector3:
	var n: int = (f.rafts as Array).size()
	var key := [f.way[0], n]
	if r.get("key", []) != key:
		r.key = key
		r.docks = [[], []]
	var list: Array = r.docks[end]
	if list.is_empty():
		var q := _along(f, 0.0 if end == 0 else 1e6)
		var d: Vector3 = q[1]
		for i in n:
			list.append(LogRaft.off((q[0] as Vector3) + d.cross(Vector3.UP) * (i - (n - 1) * 0.5) * SIDE, atan2(-d.x, -d.z), d if end == 0 else -d))
	return list[k]


## Берег напротив точки: назад по пути от начала (0) или вперёд от конца (1).
func _dry(f: Dictionary, p: Vector3, end: int) -> Vector3:
	var d: Vector3 = _along(f, 0.0 if end == 0 else 1e6)[1] * (-1.0 if end == 0 else 1.0)
	var best := Vector3.INF
	var bd := 1e9
	for a: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5, 2.1, -2.1, 2.8]:
		var w := d.rotated(Vector3.UP, a)
		for i in range(1, 26):
			var q := p + w * i
			if G.world.water_level(q.x, q.z) < -900.0:
				if i + absf(a) * 2.0 < bd:
					bd = i + absf(a) * 2.0
					best = q + w * 0.8
				break
	if best == Vector3.INF:
		best = p
	best.y = G.world.top(best.x, best.z)
	return best


## Ближнее сухое место к плоту.
static func _shore(p: Vector3) -> Vector3:
	for i in range(3, 20):
		for k in 16:
			var q := p + Vector3(cos(k * TAU / 16.0), 0, sin(k * TAU / 16.0)) * i * 0.5
			if G.world.water_level(q.x, q.z) < -900.0:
				q += (q - p).normalized() * 0.5
				q.y = G.world.top(q.x, q.z)
				return q
	return Vector3.INF


func _of(f: Dictionary) -> Dictionary:
	var id := int(f.id)
	if not _run.has(id):
		_run[id] = {"nodes": [], "on": {}, "laying": [], "tying": [], "nb": 0.0, "bank": [], "move": false, "ropes": [], "t": 0.0, "men": 0, "seen": 0.0, "at": {}, "cross": {}}
	return _run[id]


# --- ход


## Шаг каравана. true - пришли. Рядом с игроком плоты ждут людей, вдали всё идёт по часам.
func step(f: Dictionary, dt: float) -> bool:
	var gone := maxf(0.0, G.sky.time - float(f.last))
	f.last = G.sky.time
	var r := _of(f)
	r.t = float(r.t) + dt
	r.seen = 0.0
	var near := G.flat(head(f)).distance_to(G.flat(G.player.global_position)) < SHOW
	r.move = false
	match str(f.stage):
		"tie":
			var all: bool = (f.rafts as Array).all(func(q: Dictionary) -> bool: return int(q.tie) >= 2)
			if not near and G.sky.time - float(f.t) > TIE or G.sky.time - float(f.t) > 0.35:
				for q: Dictionary in f.rafts:
					q.n = LogRaft.LOGS
					q.tie = 2
				all = true
			if all:
				f.stage = "go"
				r.t = 0.0
		"go":
			if night():
				f.stage = "night"
				r.bank = _haven(f)
				return false
			if near and not (r.cross as Dictionary).is_empty() and float(r.t) < WAIT:
				return false  # с ночлега ещё расходятся по своим плотам: пока те стоят борт о борт, не трогаются
			r.nb = move_toward(float(r.nb), 0.0, dt / 8.0)
			if near:
				# Ждут, пока все сядут; кто пропал, того не ждут.
				if float(r.nb) <= 0.0 and ((r.on as Dictionary).size() >= int(r.men) or float(r.t) > WAIT):
					r.move = true
					f.at = float(f.at) + LogRaft.PACE * dt
			else:
				f.at = float(f.at) + LogRaft.PACE * maxf(gone * Sky3D.DAY, dt)
			if float(f.at) >= length(f):
				f.at = length(f)
				return true
		"night":
			if (r.bank as Array).is_empty() and float(r.nb) <= 0.0 and not r.get("sought", false):
				r.sought = true
				r.bank = _haven(f)  # загрузились среди ночи
			r.nb = move_toward(float(r.nb), 1.0, dt / 14.0)
			if not night():
				f.stage = "go"
				r.t = 0.0
	return false


## Где пристать на ночь: у ближнего берега вереницей вдоль него, каждый плот весь на воде и друг на друга не наезжают. Возвращает
## [место, поворот] для каждого, пусто - берега рядом нет, ночуют где есть.
static func _haven(f: Dictionary) -> Array:
	var p := head(f)
	var land := Vector3.INF
	for i in range(1, int(LAND)):
		for k in 16:
			var q := p + Vector3(cos(k * TAU / 16.0), 0, sin(k * TAU / 16.0)) * i
			if Exodus.land(q.x, q.z):
				land = q
				break
		if land != Vector3.INF:
			break
	if land == Vector3.INF:
		return []
	# Куда от берега вода: середина мокрых сторон.
	var out := Vector3.ZERO
	for k in 24:
		var d := Vector3(cos(k * TAU / 24.0), 0, sin(k * TAU / 24.0))
		for far: float in [4.0, 8.0]:
			out += d if Seaway.depth(land + d * far) > 0.0 else -d
	out = out.normalized() if out.length() > 1.0 else ((p - land) * Vector3(1, 0, 1)).normalized()
	var along := out.cross(Vector3.UP)
	var way: Vector3 = _along(f, float(f.at))[1]
	if along.dot(way) < 0.0:
		along = -along
	var yaw := atan2(-along.x, -along.z)
	var n: int = (f.rafts as Array).size()
	var list := []
	for k in n:
		var at := land + along * ((n - 1) * 0.5 - k) * MOOR - out * 5.0
		at.y = p.y
		var q := LogRaft.off(at, yaw, out, 26.0)
		if not LogRaft.clear(q, yaw):
			return []
		list.append([q, yaw])
	return list


## Нарисовать, если игрок рядом. Зовут каждый кадр, пока плоты целы.
func draw(f: Dictionary, dt: float, title := "") -> void:
	var r := _of(f)
	r.seen = 0.0
	var nodes: Array = r.nodes
	var c := head(f)
	# Плот, который вяжут при игроке, растёт из брёвен у него на глазах: его прятать незачем.
	if not Rim.near(c, not nodes.is_empty() or f.stage == "tie", Rim.RAFT):
		_hide(r)
		return
	# Причаленный лишь покачивается: ему хватает каждого третьего кадра.
	r.skip = float(r.get("skip", 0.0)) + dt
	if not r.move and nodes.size() == (f.rafts as Array).size() and (Engine.get_process_frames() + int(f.id)) % 3 != 0:
		return
	dt = r.skip
	r.skip = 0.0
	r.look = float(r.get("look", 0.0)) - dt
	if float(r.look) < 0.0:
		# Вдали на плотах фигурки, вблизи на их местах живые люди.
		r.look = 0.4
		r.dolls = f.stage == "go" and not G.folk.people.any(func(q: Variant) -> bool: return is_instance_valid(q) and nodes.any(func(o: Variant) -> bool: return is_instance_valid(o) and q.global_position.distance_squared_to((o as Node3D).global_position) < 9.0))
	var n: int = (f.rafts as Array).size()
	while nodes.size() < n:
		var o := LogRaft.new(int(f.id) + nodes.size() * 77)
		o.kind = f.rafts[nodes.size()].kind
		o.title = title
		G.folk.add_child(o)
		var s := spot(f, nodes.size())
		o.put(s[0], s[1], true)
		nodes.append(o)
	var dark := G.sky.hour() > 18.0 or G.sky.hour() < 7.0
	for k in n:
		var o: LogRaft = nodes[k]
		if not is_instance_valid(o):
			_hide(r)
			return
		var q: Dictionary = f.rafts[k]
		var s := spot(f, k)
		o.laid = int(q.n)
		o.ties = int(q.tie)
		o.kind = q.kind if int(q.tie) >= 2 else ""
		o.dolls(range(int(f.n)).filter(func(i: int) -> bool: return _seat(f, i)[0] == k).size() if r.get("dolls", false) else 0)
		o.load = q.load
		o.going = r.move
		o.fresh()
		var yaw := lerp_angle(o.global_rotation.y, float(s[1]), 1.0 - exp(-dt * 0.8)) if o.is_inside_tree() else float(s[1])
		o.put(s[0], yaw)
		o.light(o.kind == "fire" and dark)
		# Стоит - привязан, и на берег брошена доска.
		var tied: bool = f.stage == "night" and float(r.nb) >= 1.0 and not (r.bank as Array).is_empty() or f.stage == "tie" and int(q.tie) >= 2
		if tied and o.stake == Vector3.INF:
			o.moor(_shore(s[0]))
		elif not tied:
			o.moor(Vector3.INF)
	_tow(r, f)


func _hide(r: Dictionary) -> void:
	for o: Variant in r.nodes + r.ropes:
		if is_instance_valid(o):
			(o as Node).queue_free()
	r.nodes = []
	r.ropes = []


## Плоты в строю идут на буксирном канате: людей на каждый не хватит.
func _tow(r: Dictionary, f: Dictionary) -> void:
	var nodes: Array = r.nodes
	var ropes: Array = r.ropes
	while ropes.size() < nodes.size() - 1:
		var m := MeshInstance3D.new()
		m.mesh = LogRaft._part("tow")
		m.material_override = G.mat("solid")
		m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		Shade.cast(m, false)
		G.folk.add_child(m)
		ropes.append(m)
	for i in ropes.size():
		var m: MeshInstance3D = ropes[i]
		var a: Vector3 = (nodes[i] as LogRaft).global_transform * Vector3(-0.5, 0.22, 1.9)
		var b: Vector3 = (nodes[i + 1] as LogRaft).global_transform * Vector3(-0.5, 0.22, -1.9)
		m.visible = f.stage != "tie" and a.distance_to(b) > 0.4 and a.distance_to(b) < 9.0
		if m.visible:
			var x := (b - a).normalized()
			var z := x.cross(Vector3.UP).normalized()
			m.global_transform = Transform3D(Basis(x * a.distance_to(b), z.cross(x), z), a)


## Караван распустили.
func drop(f: Dictionary) -> void:
	if _run.has(int(f.id)):
		_hide(_run[int(f.id)])
		_run.erase(int(f.id))


## Раз в кадр: чей караван больше никто не ведёт, тот убрать.
func tick(dt: float) -> void:
	for id: int in _run.keys():
		_run[id].seen = float(_run[id].seen) + minf(dt, 0.4)  # рывок кадра - ещё не «бросили»
		if float(_run[id].seen) > 3.0:
			if _run[id].get("left", false) and (_run[id].nodes as Array).any(func(o: Variant) -> bool: return is_instance_valid(o) and Brain.seen((o as Node3D).global_position + Vector3(0, 0.6, 0), SHOW)):
				_run[id].seen = 1.5
				continue
			_hide(_run[id])
			_run.erase(id)


# --- люди


## Что делать i-му человеку каравана: ответ для Brain.drive. wood - откуда берут брёвна на плоты.
func serve(f: Dictionary, q: Person, i: int, wood: Vector3) -> Array:
	var r := _of(f)
	r.men = maxi(int(r.men), i + 1)
	var b := q.brain
	if f.stage == "tie":
		if q._steps.is_empty():
			q._steps = _lay(f, r, q, wood)
			q._on = false
			q._left = 0.0
		return [Vector3.ZERO, 0.0]
	var on: Dictionary = r.on
	if not on.has(i):
		if f.stage == "night" and float(r.nb) < 1.0:
			return [Vector3.ZERO, 0.0]
		# Идёт к своему плоту и ступает на него с берега.
		var s := _seat(f, i)
		var at: Vector3 = spot(f, s[0])[0]
		var dry := _dry(f, at, 0)
		var v := Brain.to(q, dry)
		if (f.stage != "go" or float(f.at) < 6.0 or G.flat(q.global_position).distance_to(G.flat(at)) > 16.0) and v.length() > 1.6 and q.global_position.distance_to(at) > 4.0:
			q.state = "walk"
			b.bound = dry
			return [v.normalized(), 2.2 if v.length() > 12.0 else 1.5]
		b.bound = Vector3.INF
		var deck: Variant = r.nodes[s[0]] if s[0] < (r.nodes as Array).size() else null
		if is_instance_valid(deck):
			var seat_: Vector3 = (deck as LogRaft).global_transform * (LogRaft.seat(s[1])[0] as Vector3)
			if q.global_position.distance_to(seat_) > Person.STRIDE - 0.2 and not Rim.leap(q.global_position, seat_):
				# Сел - это когда уже на брёвнах: пока лез, плоты отходили, и он плыл за ними до вечера.
				q._get_up()
				Boarding.send(q, seat_, deck)
				return [Vector3.ZERO, 0.0]
		on[i] = true
		q._get_up()
		G.snd.any("creak", 3, at, -10.0)
	var nodes: Array = r.nodes
	var s := _seat(f, i)
	var t: Transform3D
	if s[0] < nodes.size() and is_instance_valid(nodes[s[0]]):
		t = (nodes[s[0]] as LogRaft).global_transform
	else:
		var o := spot(f, s[0])
		t = Transform3D(Basis(Vector3.UP, float(o[1])), o[0])
	b.bound = Vector3.INF
	if f.stage == "night" and float(r.nb) >= 1.0 or (r.bank as Array).is_empty() and f.stage == "night":
		r.at.erase(i)
		r.cross.erase(i)
		return _rest(f, r, q, i)
	if q.state == "sleep":
		q._get_up()
	b.task = ""
	if not _cross(r, q, i, s, t):
		return [Vector3.INF, 0.0]
	LogRaft.stand(q, t, s[1])
	if q.state != "sit" and r.move:
		b.task = LogRaft.seat(s[1])[1]
	elif q.state != "sit":
		b.task = "wait"
		q.state = "work"
	return [Vector3.INF, 0.0]


## С ночлега и с края плота - к своему месту по брёвнам. Место помнится в осях плота: тот может уже плыть. true - на месте.
func _cross(r: Dictionary, q: Person, i: int, s: Array, t: Transform3D) -> bool:
	var nodes: Array = r.nodes
	var to: Vector3 = LogRaft.seat(s[1])[0]
	var had: Array = r.at.get(i, [])
	var p := q.global_position
	if not had.is_empty() and had[0] < nodes.size() and is_instance_valid(nodes[had[0]]):
		p = (nodes[had[0]] as LogRaft).global_transform * (had[1] as Vector3)
	var me := t.affine_inverse() * p
	var way := to - me
	if way.length() < 0.25 or q.newborn() or Rim.leap(p, t * to):
		r.at[i] = [s[0], to]
		r.cross.erase(i)
		return true
	if had.is_empty() and way.length() > Person.STRIDE and not nodes.any(func(n: Variant) -> bool: return is_instance_valid(n) and _upon(n, p)):
		(r.on as Dictionary).erase(i)  # не на плотах: сперва взойдёт, как все
		r.cross.erase(i)
		return false
	me += way.limit_length(1.3 * q.lived)
	r.at[i] = [s[0], me]
	r.cross[i] = true
	var w := t.basis * way
	q._get_up()
	q.state = "walk"
	q.stroll = 1.3
	q._yaw = atan2(-w.x, -w.z)
	q.global_position = t * me
	q.velocity = Vector3.ZERO
	return false


static func _upon(n: LogRaft, p: Vector3) -> bool:
	var a := n.global_transform.affine_inverse() * p
	return absf(a.x) < 2.0 and absf(a.z) < 3.0 and a.y > -0.4 and a.y < 1.2


## Кто на каком плоту: рулевой на первом, рулевой на последнем, остальные по порядку. [плот, место].
static func _seat(f: Dictionary, i: int) -> Array:
	var n: int = (f.rafts as Array).size()
	var order := [0, n - 1] + range(1, n - 1)
	return [order[i % n], i / n]


## Вечер: сидят кругом у костра, потом расходятся спать - двое в шалаш, прочие где легли.
func _rest(f: Dictionary, r: Dictionary, q: Person, i: int) -> Array:
	var fire := _raft_of(f, "fire")
	var tent := _raft_of(f, "tent")
	var late := G.sky.hour() > 21.4 or G.sky.hour() < 5.4
	var k := fire
	var o := Vector3.ZERO
	var face := 0.0
	if late:
		if i < 2 and tent >= 0:
			k = tent
			o = Vector3(-0.36 + 0.72 * i, LogRaft.DECK + 0.10, -0.55)
		else:
			k = fire if i % 2 == 0 else (f.rafts as Array).size() - 1
			o = Vector3([-0.95, 0.95][i / 2 % 2], LogRaft.DECK + 0.02, 0.9 if k == fire else 1.0)
	else:
		var a := i * TAU / 6.0 + 0.5
		o = Vector3(sin(a) * 1.02, LogRaft.DECK, -0.35 + cos(a) * 1.25)
		face = a
	k = maxi(k, 0)
	var nodes: Array = r.nodes
	if k >= nodes.size() or not is_instance_valid(nodes[k]):
		return [Vector3.INF, 0.0]
	var t := (nodes[k] as LogRaft).global_transform
	var to := t * o
	var way := to - q.global_position
	q.brain.task = ""
	if way.length() > 0.25 and q.state != "sleep":
		# С плота на плот перешагивают.
		q.state = "walk"
		q._yaw = atan2(-way.x, -way.z)
		q.stroll = 1.1
		q.global_position += way.limit_length(1.1 * q.lived)
		q.velocity = Vector3.ZERO
		return [Vector3.INF, 0.0]
	q.stroll = 0.0
	if late:
		if q.state != "sleep":
			q.lodging = Transform3D(t.basis.orthonormalized() * Basis(Vector3.UP, 0.0 if i < 2 else PI), to)
			q.home = to
			q.state = "sleep"
		return [Vector3.ZERO, 0.0]
	if q.state != "sit":
		q.dine(20.0)
	q.state = "sit"
	q.global_position = to
	q.velocity = Vector3.ZERO
	q._yaw = t.basis.get_euler().y + face
	return [Vector3.INF, 0.0]


static func _raft_of(f: Dictionary, kind: String) -> int:
	for k in (f.rafts as Array).size():
		if f.rafts[k].kind == kind:
			return k
	return 0


## Сколько рук заняты этим плотом. Кто взялся и пропал - застрял в дороге, отвлёкся, - того не ждут: его долю берёт другой.
static func _at_it(list: Array, k: int, now: float) -> int:
	var n := 0
	for e: Array in list:
		n += int(int(e[0]) == k and float(e[1]) > now)
	return n


## Вязать плоты: по два бревна за ходку, потом жерди верёвкой. Все сразу: одному плоту рук хватает - берутся за следующий.
func _lay(f: Dictionary, r: Dictionary, q: Person, wood: Vector3) -> Array:
	var now := float(r.t)
	var k := -1
	var idle := -1  # плот не готов, но рук у него довольно
	for i in (f.rafts as Array).size():
		var e: Dictionary = f.rafts[i]
		if int(e.tie) >= 2:
			continue
		idle = i if idle < 0 else idle
		if int(e.n) + _at_it(r.laying, i, now) * LOTS < LogRaft.LOGS or int(e.n) >= LogRaft.LOGS and _at_it(r.tying, i, now) < 2 - int(e.tie):
			k = i
			break
	if idle < 0:
		return []
	var rest := k < 0
	k = idle if rest else k
	var o: Dictionary = f.rafts[k]
	var at: Vector3 = spot(f, k)[0]
	var dry := _dry(f, spot(f, k)[0], 0)
	var by := dry.lerp(at, 0.3)
	by.y = G.world.top(by.x, by.z)
	if rest:
		# Дела нет: ждёт в стороне, а не там, куда носят.
		var back := (dry - at) * Vector3(1, 0, 1)
		var off := dry + (back.normalized() if back.length() > 0.1 else Vector3.RIGHT) * 3.0
		off.y = G.world.top(off.x, off.z)
		return [{"go": off if Exodus.land(off.x, off.z) else dry, "r": 3.0, "do": "wait", "t": 2.0, "carry": "", "wait": 12.0, "fn": Callable()}]
	if int(o.n) < LogRaft.LOGS:
		var mine := [k, now + CARRY + minf(G.flat(wood - q.global_position).length(), 60.0) if wood != Vector3.INF else now + CHOP]
		(r.laying as Array).append(mine)
		var undo := func() -> void: _let(r.laying, mine)
		if wood == Vector3.INF:
			# Запаса нет: валят дерево тут же, у берега.
			var it := _tree(q, dry)
			wood = it.get("p", dry + (dry - at).normalized() * 7.0)
			wood.y = G.world.top(wood.x, wood.z)
			if not it.is_empty():
				it.busy = true
				var free := func() -> void:
					undo.call()
					it.erase("busy")
				return [{"go": wood + ((dry - wood) * Vector3(1, 0, 1)).normalized() * 0.9, "r": 1.4, "do": "chop", "t": 40.0, "face": wood, "carry": "", "undo": free, "each": func() -> bool:
						return G.flora.gone.has(it.id) or not G.flora._near.has(Flora.cell(it.p)) or G.flora.chop(it, q.global_position, 2.3, true) <= 0.0, "fn": Callable()},
					{"go": wood, "r": 3.0, "do": "cut", "t": 3.5, "face": wood, "carry": "", "undo": free, "fn": func() -> void:
						for l: Node in G.loose.get_children():
							if l is LooseItem and str((l as LooseItem).st.id).begins_with("log") and (l as LooseItem).global_position.distance_to(it.p) < 14.0 and l.has_meta("own"):
								l.queue_free()},
					{"go": by, "r": 1.8, "do": "drop", "t": 0.9, "face": at, "carry": "log", "wait": 60.0, "undo": undo, "fn": func() -> void:
						undo.call()
						o.n = mini(LogRaft.LOGS, int(o.n) + LOTS * 2)
						G.snd.at("place_wood", at, -3.0)}]
		return [{"go": wood, "r": 2.4, "do": "lift", "t": 1.0, "face": wood, "carry": "", "undo": undo, "fn": func() -> void: G.snd.at("place_wood2", wood, -8.0)},
			{"go": by, "r": 1.8, "do": "drop", "t": 0.9, "face": at, "carry": "log", "wait": 60.0, "undo": undo, "fn": func() -> void:
				undo.call()
				o.n = mini(LogRaft.LOGS, int(o.n) + LOTS)
				G.snd.at("place_wood", at, -3.0)
				G.snd.any("splash", 3, at, -12.0)}]
	var knot := [k, now + 25.0]
	(r.tying as Array).append(knot)
	return [{"go": by, "r": 1.7, "do": "tie", "t": 5.0, "face": at, "carry": "", "undo": func() -> void: _let(r.tying, knot), "fn": func() -> void:
		_let(r.tying, knot)
		o.tie = mini(2, int(o.tie) + 1)
		G.snd.any("creak", 3, at, -6.0)}]


## Отдал или бросил свою долю. Сравнивают саму запись, а не числа в ней: у двоих они бывают одинаковы.
static func _let(list: Array, mine: Array) -> void:
	for i in list.size():
		if is_same(list[i], mine):
			list.remove_at(i)
			return


static func _tree(q: Person, c: Vector3) -> Dictionary:
	var best := {}
	var bs := 45.0
	for k: Vector2i in G.flora._near:
		if G.flat(Vector3((k.x + 0.5) * Flora.CELL, 0, (k.y + 0.5) * Flora.CELL) - c).length() > 60.0:
			continue
		for it: Dictionary in G.flora._near[k].items:
			var d: Dictionary = FloraDefs.LIST[it.k]
			if d.t != "tree" or float(d.len) <= 0.0 or d.log == "" or G.flora.gone.has(it.id) or it.get("young", false) or it.has("busy") or G.flat(it.p - G.player.global_position).length() < 5.0:
				continue
			var s := G.flat(it.p - c).length() + G.flat(it.p - q.global_position).length() * 0.3
			if s < bs and not Ford.crosses(c, it.p):
				bs = s
				best = it
	return best


## Пришли: человек сходит на берег.
func land(f: Dictionary, q: Person, i: int) -> void:
	var r := _of(f)
	(r.on as Dictionary).erase(i)
	var s := _seat(f, i)
	q._get_up()
	q.state = "idle"
	q.lodging = null
	q.brain.task = ""
	var p := _dry(f, spot(f, s[0])[0], 1) + Vector3(0.6 * (i % 3 - 1), 0.1, 0)
	var a := q.global_position
	if Rim.leap(a, p):
		q.global_position = p + Vector3(0, 0.3, 0)
		q.reset_physics_interpolation()
		return
	# На виду сходит своими ногами: с плота по доске на берег.
	var done := [0.0]
	q._steps = [{"go": Vector3.INF, "r": 1.0, "do": "walk", "t": 0.0, "carry": "", "pace": 1.3, "fn": Callable(), "ride": func(w: Person, dt: float) -> bool:
		done[0] = minf(1.0, float(done[0]) + dt * 1.3 / maxf(0.5, G.flat(a).distance_to(G.flat(p))))
		var o := a.lerp(p, done[0])
		o.y = maxf(o.y, G.world.top(o.x, o.z) + 0.02)
		w.global_position = o
		w.velocity = Vector3.ZERO
		w._yaw = atan2(a.x - p.x, a.z - p.z)
		return float(done[0]) >= 1.0}]
	q._on = false


## Плоты больше не нужны: стоят у берега, пока на них смотрят, потом их не станет.
func leave(f: Dictionary) -> void:
	var r := _of(f)
	for o: Variant in r.nodes:
		if is_instance_valid(o):
			(o as LogRaft).going = false
	r.left = true


## Кого поставили на плот уже в пути.
func aboard(f: Dictionary, i: int) -> void:
	_of(f).on[i] = true
