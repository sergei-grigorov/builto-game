class_name Throng
extends RefCounted
## Прохожие большого города: выходят из домов, идут по улицам в гости и на площадь, стоят и разговаривают. Издали это просто
## фигурки одним множеством, а подойдёшь - на месте фигурки обычный житель, с которым можно поговорить.

const MOST: Array[int] = [36, 70, 110]  # сколько прохожих сразу, по качеству картинки
const REAL: Array[int] = [2, 4, 6]  # сколько из них рядом с игроком - настоящие
const SEE := 130.0
const NEAR := 12.0
const REACH := 4.5  # в пределах руки и оклика - всегда настоящие, хоть бы и сверх счёта
const SPARE := 6
const EASY := 40.0  # дальше идут раз в четыре кадра, шаг за все четыре сразу
const AWAY := 18.0
const TRADE: Array[String] = ["trader", "builder", "weaver", "fisher", "hunter", "smith", "farmer"]

class Walker:
	var i := 0  # номер жителя: по нему имя, лицо и одежда
	var fig := Figures.Fig.new()
	var role := "builder"
	var size := 1.0
	var at := Vector3.ZERO
	var yaw := 0.0
	var way := PackedVector3Array()
	var k := 0
	var state := "in"  # in - дома, walk - идёт, talk - стоит и разговаривает
	var t := 0.0
	var foot := 0.0  # до следующей пробы высоты
	var from_y := 0.0
	var to_y := 0.0
	var spot := -1
	var q: Person = null
	var mind: Stroll = null


class Stroll extends Brain:
	var w: Walker
	var crowd: Throng
	var _slow := 0.0
	var _was := Vector3.INF

	func drive(q: Person, dt: float) -> Array:
		w.at = q.global_position
		w.yaw = q._yaw
		if not lamps.is_empty():
			return light(q, dt)
		if w.state == "talk":
			w.t -= dt
			var o := crowd.mate(w)
			if o:
				var d := o.at - w.at
				q._yaw = lerp_angle(q._yaw, atan2(-d.x, -d.z), 1.0 - exp(-dt * 5.0))
			if w.t < 0.0:
				crowd.send(w)
			return [Vector3.ZERO, 0.0]
		if w.k >= w.way.size():
			crowd.arrive(w)
			return [Vector3.ZERO, 0.0]
		var to := Brain.to(q, w.way[w.k])
		if to.length() < 0.7:
			w.k += 1
			return [to, 4.9 if crowd.hurried() else 1.35]
		_slow += dt
		if _slow > 1.5:
			if _was != Vector3.INF and _was.distance_to(w.at) < 0.4:
				w.k += 1  # упёрся: к следующему углу
			_was = w.at
			_slow = 0.0
		return [to, 4.9 if crowd.hurried() else 1.35]

	## Обидели - дальше он обычный житель деревни, со всеми последствиями.
	func hurt(q: Person, _who: Node3D) -> void:
		q.guest = false
		q.brain = null


var walkers: Array[Walker] = []
var town: Quarter.Town = null
var node: Node3D = null
var host: Figures.Host = null
var _star: AStar3D = null
var _doors := PackedInt32Array()
var _posts := PackedInt32Array()  # узлы вокруг площади, где стоят и разговаривают
var _made := 0  # сколько первых узлов - места на улице перед домами, см. chart
var _plan := 0  # по какой застройке размечены улицы, см. _layout
var _back: Array[Transform3D] = []  # дома этой разметки: обратное место и половина размера с отступом
var _half: Array[Vector2] = []
var _mids := PackedVector2Array()  # их середины: далёкие отсекаем по ним
var _wide := PackedFloat32Array()  # и сколько от середины до угла: ограда и причал длиннее любого дома
var _at := PackedVector3Array()  # узлы улиц по номерам, без дверей
var _tight := {}  # отрезки улиц вплотную к стенам: по ним идут посередине
var _busy := false
var _look := 0
var _stale: Array[Walker] = []  # чью дорогу ещё не сверили с новой разметкой
var _t := 0.0
var _turn := 0
var _lay := 0.0
var _beat := 0
var _count := 0
var _dt := 0.0


# --- фигурки


## Одежда и рост те же, что даст Person.setup жителю с этим номером.
static func dress(w: Walker, v: Dictionary, i: int) -> void:
	w.i = i
	w.role = TRADE[i % TRADE.size()]
	w.fig.look = Figures.look(v, i, w.role)
	Figures.soon(w.fig.look.body)  # лепят заранее, пока он не на виду
	w.fig.phase = w.fig.look.phase
	w.size = w.fig.look.size


# --- улицы


## Разметить, где ходят: улица перед каждым домом, двери, площадь. Считается в рабочем потоке.
func _survey() -> void:
	_busy = true
	var v := town.v
	var count: int = (v.lots as Array).size()
	_plan = _layout(v)
	var job := {"lots": (v.lots as Array).duplicate(true), "fire": v.fire, "a0": v.a0, "port": v.port.xf if v.has("port") else null, "plots": []}
	for i in mini((v.done as Array).size(), (v.plots as Array).size()):
		if not v.done[i] in ["fire", "wall", "pier", "port", "mend"] and not Folk.FLEET.has(v.done[i]):
			job.plots.append([v.plots[i][0], v.plots[i][2], 4.4 if v.done[i] in ["hall", "barrack", "tall", "tower3", "manor", "belfry", "store", "pub", "stone2", "stone3"] else 3.4])
	for e: Array in v.get("acres", []):
		if int(e[5]) == 0:
			job.plots.append([e[0], e[1], minf(e[3], e[4]) * 0.45])
	var whose := town
	G.job(func() -> void:
		var net := chart(job)
		(func() -> void:
			_busy = false
			if whose == town:
				_star = net.star
				_doors = net.doors
				_posts = net.posts
				_back = net.back
				_half = net.half
				_tight = net.tight
				_at = net.at
				_mids = net.mids
				_wide = net.wide
				_made = count
				_stale = walkers.duplicate()).call_deferred(), false, Vector3.INF, false)


## Где и какие стоят дома. Прибавился хотя бы один или на его месте другой, крупнее, - улицы размечают заново.
static func _layout(v: Dictionary) -> int:
	var h := hash([(v.get("done", []) as Array).size(), (v.get("acres", []) as Array).size()])
	for l: Array in v.get("lots", []):
		h = hash([h, l[0], l[2], l[3], l[4], int(l[6]) == 1])
	return h


## Улицы разметили заново: кому на прежней дороге теперь стоит дом, те ищут другую. Раньше они дохаживали по старой, сквозь стены.
## Понемногу за кадр: у каждого впереди с десяток поворотов.
func _reroute() -> void:
	var until := Time.get_ticks_usec() + 250
	while not _stale.is_empty() and Time.get_ticks_usec() < until:
		var w: Walker = _stale.pop_back()
		if _doors.size() < 4 or w.state != "walk" or w.k >= w.way.size():
			continue
		var from := w.at
		var shut := false
		for i in range(w.k, w.way.size() - 1):  # последний шаг - в дверь, она в стене
			shut = shut or _walled(from, w.way[i])
			from = w.way[i]
		if not shut:
			continue
		if w.q == null and _back.size() == _half.size() and range(_back.size()).any(func(i: int) -> bool: return _within(i, w.at)):
			w.state = "in"  # дом встал там, где он шёл: он уже внутри
			w.t = G.rng.randf_range(4.0, 25.0)
		else:
			send(w)


func _within(i: int, p: Vector3) -> bool:
	var o := _back[i] * p
	return absf(o.x) < _half[i].x - 0.45 and absf(o.z) < _half[i].y - 0.45


## Стоит ли между этими точками дом.
func _walled(a: Vector3, b: Vector3) -> bool:
	var mid := Vector2(a.x + b.x, a.z + b.z) * 0.5
	var far := Vector2(a.x - b.x, a.z - b.z).length() * 0.5
	for i in _back.size():
		if mid.distance_to(_mids[i]) < far + _wide[i] and _cuts(_back[i] * a, _back[i] * b, _half[i] - Vector2(0.45, 0.45) if _half[i].x > 0.0 else _half[i]):
			return true
	return false


## Ближайший узел, до которого не надо идти сквозь дом. Нет такого - просто ближайший.
func _node(p: Vector3) -> int:
	var by := _star.get_closest_point(p)
	if by < 0 or _star.get_point_position(by).distance_squared_to(p) < 0.5:
		return by  # стоит на самой улице или в дверях
	var best := -1
	var bd := 24.0 * 24.0
	for id in _at.size():
		var d := _at[id].distance_squared_to(p)
		if d < bd and not _star.get_point_connections(id).is_empty() and not _walled(p, _at[id]):
			bd = d
			best = id
	return best if best >= 0 else by


static func chart(job: Dictionary) -> Dictionary:
	var tight := {}
	var star := AStar3D.new()
	var doors := PackedInt32Array()
	var posts := PackedInt32Array()
	var at := PackedVector3Array()
	var lots: Array = job.lots
	var w := G.world
	var add := func(p: Vector3) -> int:
		p.y = w.top(p.x, p.z)
		star.add_point(at.size(), p)
		at.append(p)
		return at.size() - 1
	var back: Array[Transform3D] = []
	var half: Array[Vector2] = []
	for l: Array in lots:
		back.append(Quarter.xf(l).affine_inverse())
		half.append(Quarter.size_of(l[4]) * 0.5 + Vector2(0.45, 0.45) if not (l[4] as String).begins_with("pgate") else Vector2(-1, -1))  # в ворота проходят
	for i in lots.size():
		var f := Quarter.xf(lots[i])
		add.call(f * Vector3(0, 0, -6.4))
	# Переулок сбоку от дома: его устье и задний двор, через который выходят на соседнюю улицу.
	for i in lots.size():
		var f := Quarter.xf(lots[i])
		for s: float in [-6.1, 6.1]:
			var side := f * Vector3(s, 0, 0)
			var free := true
			for j in lots.size():
				if j != i and absf(side.x - float(lots[j][0])) + absf(side.z - float(lots[j][2])) < 14.0:
					var o := back[j] * side
					free = free and not (absf(o.x) < half[j].x + 0.4 and absf(o.z) < half[j].y)
			if free:
				add.call(f * Vector3(s, 0, -6.4))
				add.call(f * Vector3(s, 0, 4.3))
	# За воротами - узел против прохода: пройти их можно только прямо.
	var gates: Array[int] = []
	for i in lots.size():
		if half[i].x < 0.0:
			gates.append(i)
			add.call(Quarter.xf(lots[i]) * Vector3(0, 0, 5.5))
	var fire: Vector3 = job.fire
	for i in 8:
		var a := TAU * i / 8.0
		posts.append(add.call(fire + Vector3(cos(a), 0, sin(a)) * 5.6))
	# Главная улица.
	var main := G.arr_xf(job.port) if job.port != null else Transform3D(Basis(Vector3.UP, float(job.a0)), fire)
	if lots.size() > 20:
		var near := INF
		var far := -INF
		for l: Array in lots:
			var z := (main.affine_inverse() * Vector3(l[0], l[1], l[2])).z
			near = minf(near, z)
			far = maxf(far, z)
		var z := near
		while z < far:
			add.call(main * Vector3(0, 0, z))
			z += 8.0
	var clear := func(a: Vector3, b: Vector3) -> bool:
		var mid := (a + b) * 0.5
		for i in lots.size():
			if absf(mid.x - float(lots[i][0])) + absf(mid.z - float(lots[i][2])) > 26.0:
				continue
			if _cuts(back[i] * a, back[i] * b, half[i]):
				return false
		for q: Array in job.plots:
			if Geometry2D.get_closest_point_to_segment(Vector2(q[0], q[1]), Vector2(a.x, a.z), Vector2(b.x, b.z)).distance_to(Vector2(q[0], q[1])) < float(q[2]):
				return false
		if Geometry2D.get_closest_point_to_segment(Vector2(fire.x, fire.z), Vector2(a.x, a.z), Vector2(b.x, b.z)).distance_to(Vector2(fire.x, fire.z)) < 1.6:
			return false
		var last := a.y
		for k in range(1, 5):
			var p := a.lerp(b, k / 4.0)
			var h := w.height(p.x, p.z)
			if w.water_level(p.x, p.z) > h - 0.1 or absf(h - last) > a.distance_to(b) * 0.25 * 0.9:
				return false
			last = h
		return true
	for i in at.size():
		for j in range(i + 1, at.size()):
			if absf(at[i].x - at[j].x) + absf(at[i].z - at[j].z) < 32.0 and at[i].distance_to(at[j]) < 23.0 and clear.call(at[i], at[j]):
				star.connect_points(i, j)
				for k in gates:
					if _gated(back[k] * at[i], back[k] * at[j]):
						tight[Vector2i(i, j)] = true  # в проходе в сторону не берут
				if i < lots.size() or j < lots.size():
					for k in lots.size():
						if absf((at[i].x + at[j].x) * 0.5 - float(lots[k][0])) + absf((at[i].z + at[j].z) * 0.5 - float(lots[k][2])) < 28.0 and _cuts(back[k] * at[i], back[k] * at[j], half[k] + Vector2(0.75, 0.75)):
							tight[Vector2i(i, j)] = true
							break
	var streets := at.duplicate()
	var mids := PackedVector2Array()
	var wide := PackedFloat32Array()
	for i in lots.size():
		mids.append(Vector2(lots[i][0], lots[i][2]))
		wide.append(half[i].length() if half[i].x > 0.0 else Vector2(GATE.y, GATE.z).length())
	# Двери: только там, где к ним не надо карабкаться на высокий цоколь.
	for i in lots.size():
		var l: Array = lots[i]
		if int(l[6]) == 1 and Ruins.stage(l[4]) < 0 and float(l[1]) - at[i].y < 0.8 and not star.get_point_connections(i).is_empty():
			var p := Quarter.xf(l) * Vector3(0, 0.05, -Quarter.size_of(l[4]).y * 0.5 - 0.2)
			star.add_point(at.size(), p)
			at.append(p)
			star.connect_points(i, at.size() - 1)
			doors.append(at.size() - 1)
	# Берём самый большой связный кусок улиц: из отрезанных дворов никуда не дойти.
	var group := {}
	var best := {}
	for d in doors:
		if group.has(d):
			continue
		var part := {}
		var front := [d]
		while not front.is_empty():
			var i: int = front.pop_back()
			if not part.has(i):
				part[i] = true
				group[i] = true
				front.append_array(Array(star.get_point_connections(i)))
		if part.size() > best.size():
			best = part
	var ours := func(i: int) -> bool: return best.has(i)
	return {"star": star, "doors": PackedInt32Array(Array(doors).filter(ours)), "posts": PackedInt32Array(Array(posts).filter(ours)), "back": back, "half": half, "tight": tight, "at": streets, "mids": mids, "wide": wide}


const GATE := Vector3(1.25, 5.15, 3.1)  # ворота: полширины прохода, до внешнего края башен, полглубины; с запасом на плечи


## Идёт ли отрезок сквозь ворота.
static func _gated(a: Vector3, b: Vector3) -> bool:
	return AABB(Vector3(-GATE.x, -50.0, -GATE.z), Vector3(GATE.x * 2.0, 100.0, GATE.z * 2.0)).intersects_segment(Vector3(a.x, 0, a.z), Vector3(b.x, 0, b.z)) != null


## Проходит ли отрезок через прямоугольник дома (в осях дома).
static func _cuts(a: Vector3, b: Vector3, h: Vector2) -> bool:
	if h.x < 0.0:
		# Ворота: проход посередине, а по бокам башни.
		for s: float in [-1.0, 1.0]:
			var mid := (GATE.x + GATE.y) * 0.5 * s
			if AABB(Vector3(mid - (GATE.y - GATE.x) * 0.5, -50.0, -GATE.z), Vector3(GATE.y - GATE.x, 100.0, GATE.z * 2.0)).intersects_segment(Vector3(a.x, 0, a.z), Vector3(b.x, 0, b.z)) != null:
				return true
		return false
	var deep := maxf(h.y, 0.05)  # тонкая ограда и причал после отступа выходят «меньше нуля», а пройти сквозь них нельзя
	return AABB(Vector3(-h.x, -50.0, -deep), Vector3(h.x * 2.0, 100.0, deep * 2.0)).intersects_segment(Vector3(a.x, 0, a.z), Vector3(b.x, 0, b.z)) != null


# --- кто где


## Сколько народу на улицах в этот час.
func want() -> int:
	var v := town.v
	if v.has("empty") or _star == null or hurried():
		return 0
	var h := G.sky.hour()
	var k := 1.0 if h > 7.0 and h < 19.0 else 0.6 if h > 5.6 and h < 21.5 else 0.10
	if Folk.storm():
		k *= 0.25
	if v.has("ebb"):
		k *= clampf(float(v.pop) / maxf(1.0, float(v.ebb.n)), 0.0, 1.0)
	return int(minf(MOST[clampi(G.opt.get("quality", 1), 0, 2)], Ruins.alive(v) * 0.45) * k)


var _flee := 0  # мс: до этих пор по городу бьют пушки
var _from := Vector3.ZERO  # и откуда
var _bolt: Array[Walker] = []  # кто ещё не побежал


## Под обстрелом ли город.
func hurried() -> bool:
	return Time.get_ticks_msec() < _flee


## По городу v бьют: прохожие бегут в дальние от пушек дворы, а новые не выходят. Дорогу ищем двоим за кадр.
func scatter(v: Dictionary, from: Vector3, ms: int) -> void:
	if town == null or not is_same(town.v, v) or _star == null:
		return
	var fresh := not hurried()
	_flee = Time.get_ticks_msec() + ms
	_from = from
	if fresh:
		_bolt.assign(walkers.filter(func(w: Walker) -> bool: return w.state != "in"))


func _run_off() -> void:
	for n in 2:
		if _bolt.is_empty():
			return
		var w: Walker = _bolt.pop_back()
		if w.state == "in" or not w in walkers:
			continue
		var to := -1
		for i in 5:
			var d: int = _doors[G.rng.randi() % _doors.size()]
			if to < 0 or _star.get_point_position(d).distance_squared_to(_from) > _star.get_point_position(to).distance_squared_to(_from):
				to = d
		send(w, to)


func tick(dt: float) -> void:
	_dt = dt
	_t -= dt
	if not _bolt.is_empty() and town and _star and not _doors.is_empty():
		_run_off()
	if _t <= 0.0:
		_t = 0.5
		_choose()
		_look -= 1
		if town and not _busy and (_star == null or _look <= 0 and _layout(town.v) != _plan):
			_survey()
		if _look <= 0:
			_look = 6  # раз в три секунды: дома ставят не чаще
		if town and _star:
			_stir()
	elif _fresh and town and _star:
		_stir()
	if town == null:
		return
	if not _stale.is_empty() and _star != null:
		_reroute()
	var me := G.player.global_position
	for w in walkers:
		if w.q:
			if not is_instance_valid(w.q) or w.q.is_queued_for_deletion() or w.q.brain != w.mind:
				_gone(w)
			elif w.at.distance_squared_to(me) > AWAY * AWAY:
				_fold(w)
			continue
		if w.state == "in":
			w.t -= dt
		elif w.state == "talk":
			w.t -= dt
			var o := mate(w)
			if o:
				w.yaw = lerp_angle(w.yaw, atan2(w.at.x - o.at.x, w.at.z - o.at.z), minf(1.0, dt * 4.0))
			if w.t < 0.0:
				send(w)
		elif w.state == "walk":
			if w.at.distance_squared_to(me) < EASY * EASY:
				_step(w, dt)
			elif (_beat + w.i / 7) % 4 == 0:
				_step(w, dt * 4.0)
	_real(me)
	_draw(me)


## Город, у которого есть толпа: ближайший из больших.
func _choose() -> void:
	var me := G.flat(G.player.global_position)
	var best: Quarter.Town = null
	var bd := SEE + 90.0
	for id: String in G.folk.quarter.towns:
		var t: Quarter.Town = G.folk.quarter.towns[id]
		var d := me.distance_to(G.flat(t.v.p))
		if d < bd and (t.v.get("lots", []) as Array).size() >= 12 and not t.v.has("empty"):
			bd = d
			best = t
	if best == town and (town == null or is_instance_valid(node)):
		return
	clear()
	town = best
	if town == null:
		return
	node = Node3D.new()
	G.folk.add_child(node)
	node.global_position = town.v.p
	host = Figures.Host.new(node, AABB(Vector3(-150, -40, -150), Vector3(300, 90, 300)))


func clear() -> void:
	for w in walkers:
		_fold(w)
	walkers.clear()
	host = null
	if is_instance_valid(node):
		node.queue_free()
	node = null
	town = null
	_fresh = true
	_star = null
	_made = 0
	_plan = 0
	_back.clear()
	_half.clear()
	_stale.clear()
	_tight.clear()
	_at.clear()
	_mids.clear()
	_wide.clear()


## Дважды в секунду: выпустить недостающих, лишних отправить по домам.
var _fresh := true  # толпу этого города ещё набирают


func _stir() -> void:
	if _doors.size() < 4:
		return
	var n := want()
	# Полсотни прохожих с их нарядами и дорогами в одном кадре - рывок: набираем по скольку успеем, до города ещё далеко.
	var until := Time.get_ticks_usec() + (G.us(4000) if G.player.active else 1 << 30)
	_fresh = _fresh or walkers.is_empty()
	var first := _fresh
	while walkers.size() < n:
		if first and Time.get_ticks_usec() > until:
			return
		var w := Walker.new()
		dress(w, town.v, 1000 + walkers.size() * 7)
		walkers.append(w)
	var out := 0
	for w in walkers:
		out += int(w.state != "in")
	for w in walkers:
		if out >= n:
			break
		if first and Time.get_ticks_usec() > until:
			return
		if w.state == "in" and (w.t <= 0.0 or first):
			_emerge(w, first)
			out += 1
			if not first and out % 3 == 0:
				break
	_fresh = false


## Выйти из дома; first - игрок только подошёл к городу, люди уже на полпути.
func _emerge(w: Walker, first: bool) -> void:
	var me := G.player.global_position
	var best := -1
	for i in 6:
		var d: int = _doors[G.rng.randi() % _doors.size()]
		var p := _star.get_point_position(d)
		var far := p.distance_to(me)
		if far < 80.0 and far > 7.0:
			best = d
			break
		if best < 0 or far < _star.get_point_position(best).distance_to(me):
			best = d
	w.at = _star.get_point_position(best)
	w.from_y = w.at.y
	w.to_y = w.at.y
	send(w)
	if first and w.state == "walk" and w.way.size() > 2:
		w.k = 1 + G.rng.randi() % (w.way.size() - 1)
		w.at = w.way[w.k - 1].lerp(w.way[w.k], G.rng.randf())
		w.at.y = G.world.top(w.at.x, w.at.z)
		w.from_y = w.at.y
		w.to_y = w.at.y


## Новое дело: к кому-нибудь в гости или на площадь поговорить.
func send(w: Walker, to := -1) -> void:
	w.spot = -1
	if to >= 0:
		pass
	elif _posts.size() > 1 and G.rng.randf() < 0.30 and G.sky.hour() < 21.0 and G.sky.hour() > 7.0:
		w.spot = G.rng.randi() % _posts.size()
		to = _posts[w.spot]
	elif G.sky.hour() > 21.0 or G.sky.hour() < 5.6 or Folk.storm():
		# Поздно или льёт: в ближайшую дверь.
		for d in _doors:
			if to < 0 or _star.get_point_position(d).distance_squared_to(w.at) < _star.get_point_position(to).distance_squared_to(w.at):
				to = d
	else:
		var me := G.player.global_position
		for i in 5:
			to = _doors[G.rng.randi() % _doors.size()]
			if _star.get_point_position(to).distance_to(me) < 95.0:
				break
	var ids := _star.get_id_path(_node(w.at), to)
	var way := PackedVector3Array()
	for id in ids:
		way.append(_star.get_point_position(id))
	if way.size() < 2:
		w.state = "in" if w.q == null else "talk"
		w.t = 4.0
		return
	# Каждый держится своей стороны улицы; в узких переулках - посередине.
	var side := (float(w.i % 9) - 4.0) * 0.28
	for i in range(1, way.size() - 1):
		if ids[i] >= _made or _tight.has(_edge(ids[i - 1], ids[i])) or _tight.has(_edge(ids[i], ids[i + 1])):
			continue
		var d := (way[i + 1] - way[i - 1]) * Vector3(1, 0, 1)
		way[i] += d.normalized().rotated(Vector3.UP, PI * 0.5) * side
	w.way = way
	w.k = 0
	w.state = "walk"
	w.foot = 0.0


static func _edge(a: int, b: int) -> Vector2i:
	return Vector2i(mini(a, b), maxi(a, b))


## Дошёл: в дом или встал поговорить.
func arrive(w: Walker) -> void:
	if w.spot >= 0:
		w.state = "talk"
		w.t = G.rng.randf_range(9.0, 26.0)
		var o := mate(w)
		if o:
			o.t = maxf(o.t, 8.0)
			if w.q == null and w.at.distance_to(o.at) < 0.7:
				w.at += Vector3(cos(float(w.i)), 0, sin(float(w.i))) * 0.9
		return
	_fold(w)
	w.state = "in"
	w.t = G.rng.randf_range(4.0, 25.0)
	if G.rng.randf() < 0.5:
		dress(w, town.v, 1000 + (w.i - 1000 + 7 * walkers.size()) % 2800)


## С кем стоит на том же месте.
func mate(w: Walker) -> Walker:
	for o in walkers:
		if o != w and o.state == "talk" and o.spot == w.spot and o.at.distance_squared_to(w.at) < 9.0:
			return o
	return null


func _step(w: Walker, dt: float) -> void:
	if w.k >= w.way.size():
		arrive(w)
		return
	var to := (w.way[w.k] - w.at) * Vector3(1, 0, 1)
	var d := to.length()
	var go := (3.7 if hurried() else 1.3) * w.size * dt
	if d < maxf(0.25, go):
		w.k += 1
		return
	w.yaw = lerp_angle(w.yaw, atan2(-to.x, -to.z), minf(1.0, dt * 6.0))
	w.at += to / d * go
	w.foot -= go
	if w.foot <= 0.0:
		# Высоту земли спрашиваем раз в полтора метра, между ними - по прямой.
		w.foot += 1.5
		var p := w.at + to / d * minf(1.5, d)
		w.from_y = w.to_y
		w.to_y = maxf(G.world.top(p.x, p.z), w.way[w.k].y if w.k == w.way.size() - 1 and d < 3.5 and w.spot < 0 else -999.0)
	w.at.y = lerpf(w.to_y, w.from_y, clampf(w.foot / 1.5, 0.0, 1.0))


# --- вблизи - настоящий человек


func _real(me: Vector3) -> void:
	_turn += 1
	if walkers.is_empty() or _turn % 6 != 0:
		return
	var w: Walker = null
	var bd := NEAR
	var n := 0
	for o in walkers:
		n += int(o.q != null)
		var d := o.at.distance_to(me)
		if d < bd and o.state != "in" and o.q == null and not (o.state == "walk" and o.k >= o.way.size() - 1 and d > REACH):
			bd = d
			w = o
	var most: int = REAL[clampi(G.opt.get("quality", 1), 0, 2)]
	if w == null or n >= most + (SPARE if bd < REACH else 0):
		return
	w.mind = Stroll.new()
	w.mind.w = w
	w.mind.crowd = self
	w.q = Brain.spawn(town.v, w.i, w.role, w.at, w.mind, true)
	w.q.pname = Person.name_of(town.v, w.i)
	w.q.global_position = w.at + Vector3(0, 0.06, 0)
	w.q._yaw = w.yaw
	w.q.rotation.y = w.yaw
	w.q.snap = true
	w.q.reset_physics_interpolation()


## Снова фигурка.
func _fold(w: Walker) -> void:
	if w.q and is_instance_valid(w.q) and w.q.brain == w.mind and w.q.is_inside_tree():
		w.at = w.q.global_position
		w.yaw = w.q._yaw
		if G.folk:
			G.folk.people.erase(w.q)
		w.q.queue_free()
	w.q = null
	w.mind = null
	w.from_y = w.at.y
	w.to_y = w.at.y
	w.foot = 0.0


## Человек ушёл с игроком, убит или стал обычным жителем: на улицу выйдет кто-то другой.
func _gone(w: Walker) -> void:
	w.q = null
	w.mind = null
	w.state = "in"
	w.t = 60.0
	dress(w, town.v, 1000 + (w.i - 1000 + 7 * walkers.size()) % 2800)


## Раз в пятую долю секунды толпу раскладывают по ступеням заново, а между тем двигают только идущих: дальних - через кадр-другой.
func _draw(me: Vector3) -> void:
	var o := node.global_position
	_lay -= _dt
	var all := _lay <= 0.0 or _count != walkers.size()
	if all:
		_lay = 0.2
		_count = walkers.size()
	_beat += 1
	var figs: Array = []
	for w in walkers:
		var f := w.fig
		var far := w.at.distance_squared_to(me)
		var on := w.q == null and w.state != "in" and far < SEE * SEE
		if on == f.shown and not all and far > EASY * EASY and (_beat + w.i / 7) % 4 != 0:
			continue  # дальние шагают через три кадра на четвёртый, см. tick
		if on != f.shown:
			f.shown = on
			all = true
		if not on:
			continue
		f.at = w.at - o
		f.yaw = w.yaw
		var pose := "walk" if w.state == "walk" else "talk" if w.t > 0.0 and w.i % 2 else "idle"
		if pose != f.pose:
			f.pose = pose
			all = true
	if all:
		for w in walkers:
			figs.append(w.fig)
		host.fill(figs, G.player.camera.global_position - o)
		return
	for w in walkers:
		if w.fig.shown and (w.at.distance_squared_to(me) < EASY * EASY or (_beat + w.i / 7) % 4 == 0):
			host.move(w.fig)
