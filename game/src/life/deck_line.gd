class_name DeckLine
extends RefCounted
## Работа всей палубой: выбирают канат, встав друг за другом у того конца, куда он уходит, или упираются шестами с борта. Пока дело
## идёт, его каждый кадр подтверждает тот, кто ведёт судно: перестал - люди расходятся по местам. Развернуть судно на месте - это упереться
## шестами с двух концов в разные стороны: у носа с одного борта, у кормы с другого.

var v: Vehicle
var kind := "line"  # line - канат, pole - шесты, spin - шесты с двух концов
var to := Vector3.ZERO  # line - куда уходит канат, pole - куда выталкивают судно, spin - куда ведут нос
var since := 0  # когда начали
var _men: Array = []
var _spots: Array = []
var _on := {}  # номер -> когда последний раз стоял на месте
var _fresh := 0
var _drawn := 0
var rope: Array = []  # line: где снасть приходит на палубу, в осях судна. Пусто - канат рисует тот, кто его завёл
var lean := 0.0  # с какого борта встать: гик идёт над палубой, и под ним не стоят. 0 - по обе стороны
var _run := 0.0  # сколько выбрали, м
var _node: MeshInstance3D = null


static func hold(ship: Vehicle, kind_: String, to_: Vector3) -> DeckLine:
	var l := ship.deck_line
	if l == null or l.kind != kind_ or not l.live() or kind_ == "spin" and l.to.dot(to_) < 0.0:
		if l:
			l.clear()
		l = DeckLine.new()
		l.v = ship
		l.kind = kind_
		l.since = Time.get_ticks_msec()
		ship.deck_line = l
		l.to = to_
	l.to = to_
	l._fresh = Time.get_ticks_msec()
	return l


func live() -> bool:
	return Time.get_ticks_msec() - _fresh < 1200


func clear() -> void:
	if is_instance_valid(_node):
		_node.queue_free()


## Сколько рук поместится.
func most() -> int:
	return 2 if kind == "spin" and v._len < 16.0 else 4 if kind == "spin" else clampi(2 + int(v._len / 12.0), 2, 4) if kind == "pole" else clampi(2 + int(v._len / 5.0), 2, 10)


## Сколько стоит по местам.
func count() -> int:
	var now := Time.get_ticks_msec()
	return _on.values().filter(func(t: int) -> bool: return now - t < 700).size()


## Есть ли кому: свои на борту, кроме рулевого.
static func able(ship: Vehicle) -> int:
	return Weigh.crew(ship).filter(func(m: Dictionary) -> bool: return m.role != "helm").size()


func _spot(i: int) -> Dictionary:
	while _spots.size() <= i:
		var n := _spots.size()
		var e := 1.0 if n % 2 else -1.0
		var d := (v.global_transform.basis.inverse() * to if kind != "line" else v.global_transform.affine_inverse() * to) * Vector3(1, 0, 1)
		d = d.normalized()
		if kind == "line":
			var z := signf(d.z) if absf(d.z) > 0.05 else -1.0
			var x := e * 0.55 if lean == 0.0 else lean * (0.75 if n % 2 else 1.10)
			var on := Vector3(clampf(x, -v._wide * 0.36, v._wide * 0.36), 0, z * (v._len * 0.30 - ((n / 2) * 0.85 if lean == 0.0 else n * 0.75)))
			var at_ := Mate.on_deck(v, on)
			# Доску ищут вокруг на пядь, и двое соседей сошлись бы вплотную: высоту берут у доски, а место своё.
			if G.flat(at_ - on).length() < 0.35:
				at_ = Vector3(on.x, at_.y, on.z)
			_spots.append({"at": at_, "yaw": 0.0 if z < 0.0 else PI})
			continue
		if kind == "spin":
			# Нос толкают к повороту, корму - от него.
			var bow := e < 0.0
			var side := -signf(d.x if d.x != 0.0 else 1.0) * (1.0 if bow else -1.0)
			_spots.append({"at": Mate.on_deck(v, Vector3(side * v._wide * 0.36, 0, (-1.0 if bow else 1.0) * (v._len * 0.30 - (n / 2) * 1.3))), "yaw": atan2(-side, 0.0), "out": Vector3(side, 0, 0)})
			continue
		# Шестом упираются в ту сторону, откуда уходят.
		var out := -d
		var row := (n / 2) * e + (0.5 if e > 0.0 else -0.5)
		var at := Vector3(e * v._wide * 0.22, 0, signf(out.z) * (v._len * 0.36 - (n / 2) * 1.2)) if absf(out.z) > absf(out.x) else Vector3(signf(out.x) * v._wide * 0.40, 0, row * minf(3.0, v._len * 0.16))
		_spots.append({"at": Mate.on_deck(v, at), "yaw": atan2(-out.x, -out.z)})
	return _spots[i]


var _took := {}  # номер -> когда за ним закрепили место


## Место, куда ещё нужен человек. -1 - хватает. Ушёл кто-то к трапу или к якорю - его место занимает другой.
func _free() -> int:
	if _men.size() < most():
		return _men.size()
	var now := Time.get_ticks_msec()
	for i in _men.size():
		if now - maxi(int(_on.get(i, 0)), int(_took.get(i, 0))) > 9000:
			return i
	return -1


## Занят ли этим матрос. Зовёт Mate каждый кадр.
static func mate(b: Mate, q: Person, dt: float) -> bool:
	var l := b.ship.deck_line
	if l == null or not l.live():
		if l:
			l.clear()
			b.ship.deck_line = null
		if b.lined:
			b.lined = not b._walk(q, b._station_now(), dt)
			if not b.lined:
				b._goal = {}
				b._post = {}
		return b.lined
	var i := -1
	for k in l._men.size():
		if is_same(l._men[k], b.m):
			i = k
	if i < 0:
		if l._men.size() >= l.most() or not Weigh._able(b.m) or b.m.role == "helm":
			return false
		i = l._men.size()
		l._men.append(b.m)
	b.lined = true
	if not b._walk(q, l._spot(i), dt):
		return true
	q.state = "work"
	b.task = "pole" if l.kind == "pole" else "haul"
	l._on[i] = Time.get_ticks_msec()
	return true


## То же для матроса чужого судна. Дело кончилось - возвращается, где стоял. Один на борту - упирается и рулевой.
static func sailor(b: Harbor.Hand, q: Person, dt: float) -> bool:
	var l := b.ship.deck_line
	if l == null or not l.live():
		if l:
			l.clear()
			b.ship.deck_line = null
		if b.post != Vector3.INF and b.go(q, {"at": b.post, "yaw": 0.0}, dt):
			b.post = Vector3.INF
		return b.post != Vector3.INF
	var i := l._men.find(b)
	if i < 0:
		if b.helm and Harbor.free_hands(b.trip) > 0:
			return b.post != Vector3.INF
		i = l._free()
		if i < 0:
			return b.post != Vector3.INF
		if i == l._men.size():
			l._men.append(b)
		else:
			l._men[i] = b
		l._took[i] = Time.get_ticks_msec()
		if b.post == Vector3.INF:
			b.post = b.at
	if b.go(q, l._spot(i), dt):
		q.state = "work"
		b.task = "haul" if l.kind == "line" else "pole"
		l._on[i] = Time.get_ticks_msec()
	return true


## Снасть от борта через руки: пока тянут, она идёт мимо людей и ложится за последним в бухту.
func _haul(u: Shaped.Soup) -> void:
	var pts: Array[Vector3] = [rope[0]]
	var at := []
	for i: int in _on:
		if Time.get_ticks_msec() - int(_on[i]) < 700:
			at.append(_spots[i].at as Vector3)
	var near: Vector3 = rope[0]
	at.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(near) < b.distance_squared_to(near))
	for p: Vector3 in at:
		pts.append(Vector3(p.x - signf(p.x) * 0.30, p.y + 1.0, p.z))  # под самые руки
	var end: Vector3 = pts[-1]
	pts.append(Vector3(end.x * 0.5, end.y - 0.95, end.z + (0.7 if end.z >= near.z else -0.7)))
	var mark := 0.6 - fposmod(_run, 0.6)
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var len := a.distance_to(b)
		Props.bar(u, a, b, 0.021, 0.021, Shaped.ROPE)
		while mark < len:
			var c := a.lerp(b, mark / len)
			Props.bar(u, c, c + (b - a) / len * 0.10, 0.023, 0.023, Shaped.ROPE.darkened(0.22))  # прядь темнее: по ней и видно ход
			mark += 0.6
		mark -= len
	# Бухта: виток на виток, как та, что лежит на палубе. Растёт с выбранным.
	var o := pts[-1] - Vector3(0, 0.03, 0)
	for i in clampi(2 + int(_run / 1.1), 2, 6):
		Props.hoop(u, o + Vector3(0.008 * (i % 2), 0.02 + i * 0.034, 0.006 * (i % 3)), Vector3.UP, 0.20 - 0.012 * (i % 2), 0.020, Shaped.ROPE * (0.94 + 0.04 * (i % 3)), 0.0, 18)
	Props.hoop(u, o + Vector3(0, 0.02, 0), Vector3.UP, 0.15, 0.020, Shaped.ROPE * 0.9, 0.0, 14)


var _plant := {}  # номер -> где шест стоит в дне, в мире


## Нижний конец шеста, в осях судна. Упёрся - стоит в дне на одном месте, а судно от него уходит; перехватывает - выдернул, пронёс вперёд
## и воткнул заново. Глубже, чем достаёт, им гребут.
func _foot(i: int, near: Vector3, push: bool, up: float) -> Vector3:
	var w := v.global_transform * near
	var l := G.water.level(w)
	var floor_ := G.world.surface(w.x, w.z, l + 0.2) if l > -900.0 else w.y - 2.0
	if l - floor_ > 5.0:
		return v.to_local(Vector3(w.x, l - 1.6, w.z))
	var at := Vector3(w.x, floor_ - 0.12, w.z)
	if push and _plant.has(i) and (_plant[i] as Vector3).distance_to(at) < 2.4:
		return v.to_local(_plant[i])
	_plant[i] = at
	return v.to_local(at if push else at + Vector3(0, 0.7 * clampf(1.0 - absf(up - 0.5) * 2.0, 0.0, 1.0), 0))


## Шесты: от рук за борт, в дно или в причал.
func draw() -> void:
	var now := Time.get_ticks_msec()
	if now - _drawn < 60 or v.global_position.distance_to(G.player.global_position) > 90.0:
		return
	if kind == "line":
		_run += (now - _drawn) * 0.00016 * count() if _drawn > 0 and now - _drawn < 1000 else 0.0
	_drawn = now
	if _node == null:
		_node = MeshInstance3D.new()
		_node.material_override = G.mat("solid")
		v.add_child(_node)
	var u := Shaped.Soup.new()
	var away := (v.global_transform.basis.inverse() * -to * Vector3(1, 0, 1)).normalized()
	var beat := Rowing.phase() * 0.62
	var push := sin(beat) * 0.25
	var rises := cos(beat) > 0.0  # упирается, а не перехватывает
	if kind == "line" and not rope.is_empty() and count() > 0:
		_haul(u)
	for i: int in _on if kind != "line" else {}:
		if now - int(_on[i]) > 700:
			continue
		var out: Vector3 = _spots[i].get("out", away)
		# Держит сбоку от себя, по правую руку: верхний конец идёт мимо плеча, а не сквозь голову.
		var a: Vector3 = _spots[i].at + Vector3(0, 1.10, 0) + out * (0.38 + push) + out.cross(Vector3.UP) * 0.33
		var k := 2.0 if absf(out.z) > absf(out.x) else 1.3
		var b := _foot(i, a + out * (k + 0.8), rises, absf(push - 0.25) * 2.0)
		Props.bar(u, a - (b - a).normalized() * 0.6, b, 0.045, 0.035, Color("a9865a"))
	_node.mesh = Shaped.to_mesh(u) if not _on.is_empty() and count() > 0 else null
