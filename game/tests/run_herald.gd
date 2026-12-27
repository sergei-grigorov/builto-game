extends RefCounted
## Вестник доходит до изгнанного ногами: с восьми сторон, а перед околицей стройка, брёвна поперёк, забор и угол дома.
## Доходит сам, видит, говорит лицом к лицу. Буквы - какие стороны (a-h) и игрок внутри недостроенного сруба: с проходом (i), глухого (j), в мастерской за дверью (k).

var T: Node
var P: Player
var F: Folk
var J: Jail
var v: Dictionary = {}
var _ids: Array[int] = []
var _drops: Array = []


func run(t: Node, seed_v: int) -> void:
	T = t
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "abcdefghijk"
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	P = G.player
	F = G.folk
	J = F.jail
	for q in F.around(P.global_position, 14):
		if q.style == "wood" and not q.has("empty") and not Fate.holds(q) and not q.get("city", false):
			Ages.hurry(q)
			if (q.done as Array).size() > 5 and int(q.pop) > 4:
				v = q
				break
	t.ok(not v.is_empty(), "деревня есть")
	if v.is_empty():
		return
	G.sky.time = floorf(G.sky.time) + 0.40
	await t.stand(t.ground(v.p.x - 9, v.p.z - 5) + Vector3(0, 0.6, 0))
	v.pop = maxi(int(v.pop), 9)
	F._people(v)
	await t.sec(4.0)
	Mill.tally = {}
	for c: String in only:
		await _side(c)
	for k: String in Mill.tally:
		if k.begins_with("person.gd"):
			var e: Array = Mill.tally[k]
			print("    дорога в потоке, %s: раз %d, в среднем %.2f мс, самое долгое %.1f мс, ждали %s" % [k, int(e[0]), float(e[1]) / maxf(1.0, float(e[0])) * 0.001, float(e[2]) * 0.001, e[3]])
			T.ok(float(e[2]) < 60000.0, "поиск дороги короткий: %.1f мс" % (float(e[2]) * 0.001))
	Mill.tally = null
	_wipe()


func _wipe() -> void:
	G.build.lifting = true
	for id in _ids:
		if G.build.parts.has(id):
			G.build.remove(id)
	G.build.lifting = false
	_ids.clear()
	for n: Variant in _drops:
		if is_instance_valid(n):
			(n as Node).queue_free()
	_drops.clear()


func _log(at: Vector3, yaw: float, l: float, y: float, folk := 1, h := 0.32) -> void:
	at.y = G.world.top(at.x, at.z) + y
	_ids.append(G.build.add("log", Transform3D(Basis(Vector3.UP, yaw), at), Vector3(l, h, 0.32), {"folk": folk}, true))


## Стенка из n венцов.
func _wall(at: Vector3, yaw: float, l: float, n := 5, folk := 1) -> void:
	for i in n:
		_log(at, yaw, l, 0.16 + i * 0.32, folk)


## Сруб без крыши вокруг места: проход с одной стороны или глухой по пояс.
func _box(c: Vector3, yaw: float, shut: bool) -> void:
	var b := Basis(Vector3.UP, yaw)
	var n := 4 if shut else 6
	_wall(c + b * Vector3(0, 0, 1.7), yaw, 3.6, n, 0)
	_wall(c + b * Vector3(1.7, 0, 0), yaw + PI * 0.5, 3.6, n, 0)
	_wall(c + b * Vector3(-1.7, 0, 0), yaw + PI * 0.5, 3.6, n, 0)
	if shut:
		_wall(c + b * Vector3(0, 0, -1.7), yaw, 3.6, n, 0)
	else:
		_wall(c + b * Vector3(1.15, 0, -1.7), yaw, 1.2, n, 0)
		_wall(c + b * Vector3(-1.15, 0, -1.7), yaw, 1.2, n, 0)


## Сухое ровное место на околице в этой стороне.
func _edge(ang: float) -> Vector3:
	for far: float in [27.0, 25.0, 29.0, 23.0, 31.0, 21.0, 33.0]:
		for da: float in [0.0, 0.12, -0.12, 0.25, -0.25, 0.36, -0.36]:
			var o: Vector3 = v.p + Vector3(cos(ang + da), 0, sin(ang + da)) * far
			o.y = G.world.top(o.x, o.z)
			if G.world.water_level(o.x, o.z) > o.y - 0.3:
				continue
			var ok := true
			for k in 8:
				var e := o + Vector3(cos(k * TAU / 8.0), 0, sin(k * TAU / 8.0)) * 2.6
				e.y = G.world.top(e.x, e.z)
				ok = ok and absf(e.y - o.y) < 0.9 and Person.fits(e) and G.world.water_level(e.x, e.z) < e.y
			if ok and Person.fits(o):
				return o
	return Vector3.INF


func _side(c: String) -> void:
	_wipe()
	var i := "abcdefghijk".find(c)
	var o := Vector3.INF
	var ang := 0.0
	if i == 10:
		# Нежилая постройка с дверью. Как он туда вошёл, никто не видел.
		for k in mini((v.done as Array).size(), (v.plots as Array).size()):
			var at := G.vec(v.plots[k])
			if o == Vector3.INF and not Folk.UNITS.has(v.done[k]) and Array(G.build.structure.near(at + Vector3(0, 0.9, 0), 4.5)).any(func(id: int) -> bool: return G.build.parts.has(id) and G.build.parts[id].item == "door"):
				for e: Vector3 in [Vector3.ZERO, Vector3(0.8, 0, 0), Vector3(-0.8, 0, 0), Vector3(0, 0, 0.8), Vector3(0, 0, -0.8)]:
					var q := at + e + Vector3(0, 0.45, 0)
					if o == Vector3.INF and Person.fits(q) and Chase.roofed(q):
						o = q
						print("    постройка ", v.done[k])
		if o == Vector3.INF:
			print("    нежилой постройки с дверью нет")
			return
	for k in 8 if i < 10 else 0:
		ang = (i % 8 + (k if i > 7 else 0)) * TAU / 8.0
		await T.stand(T.ground((v.p as Vector3).x + cos(ang) * 27.0, (v.p as Vector3).z + sin(ang) * 27.0) + Vector3(0, 0.6, 0))
		o = _edge(ang)
		if o != Vector3.INF or i < 8:
			break
	if o == Vector3.INF:
		print("    сторона %s: сухого ровного места нет" % c)
		return
	v.erase("banned")
	if is_instance_valid(J._seek) and J._seek.brain:
		J._seek.brain.done = true
	J._seek = null
	var d := ((v.p as Vector3) - o) * Vector3(1, 0, 1)
	d = d.normalized()
	var yaw := atan2(-d.z, d.x) + PI * 0.5  # поперёк дороги
	var name := ""
	var at := o + d * 3.2
	match i:
		0, 4:
			name = "стройка"
			_wall(at, yaw, 6.0, 4)
			_wall(at + d * 3.0, yaw, 6.0, 3)
			_wall(at + d * 1.5 + d.cross(Vector3.UP) * 3.0, yaw + PI * 0.5, 3.2, 5)
		1, 5:
			name = "брёвна поперёк"
			for k in 3:
				for n in 3 - k:
					var p := at + d * (n * 0.36 + k * 0.18)
					p.y = G.world.top(p.x, p.z) + 0.2 + k * 0.34
					_drops.append(G.loose.spawn({"id": "log", "n": 1}, Transform3D(Basis(Vector3.UP, yaw), p), Vector3.ZERO))
		2, 6:
			name = "забор"
			for k in 5:
				_wall(at + d.cross(Vector3.UP) * (k - 2) * 2.4, yaw, 2.4, 4, 1 if i == 2 else 0)
		3, 7:
			name = "угол дома"
			_wall(at, yaw, 5.0, 7)
			_wall(at + d.cross(Vector3.UP) * 2.5 - d * 2.5, yaw + PI * 0.5, 5.0, 7)
		8, 9:
			name = "внутри сруба, " + ("проход с другой стороны" if i == 8 else "глухого")
			_box(o, atan2(d.x, d.z), i == 9)
	if i == 10:
		name = "в мастерской"
		await T.put(o + Vector3(0, 0.15, 0))
	else:
		await T.stand(o + Vector3(0, 0.15, 0))
	P.velocity = Vector3.ZERO
	await T.sec(1.5)
	v.rep = -21
	v.erase("wanted")
	v.erase("petty")
	v.erase("pass")
	F.gossip.acts.clear()
	v.banned = G.sky.time
	J._catch = 0.0
	G.told.clear()
	var t := 0.0
	var q: Person = null
	var was := Vector3.INF
	var leap := 0.0
	var still := 0.0
	var worst := 0.0
	var trail := []
	var hp := P.health
	while t < 75.0:
		await T.get_tree().physics_frame
		var dt := 1.0 / Engine.physics_ticks_per_second
		t += dt
		if q == null and is_instance_valid(J._seek) and J._seek.brain is Jail.Usher:
			q = J._seek
			was = Vector3.INF
		if not is_instance_valid(q):
			q = null
			continue
		if not q.brain is Jail.Usher:
			q = null
			continue
		if was != Vector3.INF:
			var step := G.flat(q.global_position - was).length()
			leap = maxf(leap, step)
			still = 0.0 if step > 0.4 * dt else still + dt
			if still > 1.0 and still - dt <= 1.0:
				# Упёрся: где, во что и какой дорогой шёл.
				var go: Vector3 = ((q._path[0] if not q._path.is_empty() else P.global_position) - q.global_position) * Vector3(1, 0, 1)
				var hit := []
				for y: float in [0.3, 0.9, 1.5]:
					var h := G.ray(q.global_position + Vector3(0, y, 0), q.global_position + go.normalized() * 1.2 + Vector3(0, y, 0), q.collision_mask, [q.get_rid()])
					if not h.is_empty():
						var e: Build.Piece = G.build.piece_at(h.collider, h.get("shape", 0))
						hit.append("%.1f м: %s" % [y, "%s %s ж%d" % [e.item, e.xf.origin.snappedf(0.1), e.folk] if e else str(h.collider)])
				print("      встал на %.1f с: %s, до игрока %.1f м, дорога %s, место %s, впереди %s, шаг %s, разум %s" % [t, q.global_position.snappedf(0.1), G.flat(q.global_position - P.global_position).length(), q._path, (q.brain as Jail.Usher)._spot, hit if not hit.is_empty() else "пусто", q.state, "по следу" if (q.brain as Jail.Usher).chase.trip else "сам"])
			worst = maxf(worst, still)
		was = q.global_position
		if trail.is_empty() or G.flat((trail[-1] as Vector3) - was).length() > 1.5:
			trail.append(was.snappedf(0.1))
		if (q.brain as Jail.Usher)._said:
			break
	var said: bool = is_instance_valid(q) and q.brain is Jail.Usher and (q.brain as Jail.Usher)._said
	var far := G.flat(q.global_position - P.global_position).length() if is_instance_valid(q) else 99.0
	print("      %s, %s: игрок %s, деревня %s, дорога %s" % [c, name, P.global_position.snappedf(0.1), (v.p as Vector3).snappedf(0.1), trail])
	T.ok(said and far < 2.7 and leap < 0.7, "%s, %s: дошёл за %.0f с, до игрока %.1f м, стоял подряд %.1f с, рывок %.2f м" % [c, name, t, far, worst, leap])
	if not said or worst > 4.0:
		print("      игрок %s, вестник %s, место %s, путь %s, цель %s, просил %s, застрял %d, преграда %s, шёл %s" % [P.global_position.snappedf(0.1), q.global_position.snappedf(0.1) if is_instance_valid(q) else "-", (q.brain as Jail.Usher)._spot if is_instance_valid(q) and q.brain is Jail.Usher else "-", q._path if is_instance_valid(q) else "-", q._path_to if is_instance_valid(q) else "-", q._ask if is_instance_valid(q) else "-", q._path_v if is_instance_valid(q) else -1, q._block if is_instance_valid(q) else "-", trail.slice(-14)])
		if is_instance_valid(q):
			var near := []
			for id in G.build.structure.near(q.global_position + Vector3(0, 0.8, 0), 2.0):
				var e: Build.Piece = G.build.parts.get(id)
				if e:
					near.append("%s %s ж%d %s" % [e.item, e.xf.origin.snappedf(0.1), e.folk, e.size.snappedf(0.1)])
			print("      рядом с ним: %s, стройка деревни %s, следы %s" % [near.slice(0, 10), Route.plot(v).slice(1, 3), (Detour.near(q.global_position, P.global_position) + Detour.folk(v, [], q.global_position, P.global_position)).map(func(r: Array) -> String: return "%s %.1fx%.1f" % [(r[3] as Transform3D).origin.snappedf(0.1), float(r[1]) * 2.0, float(r[2]) * 2.0]).slice(0, 12)])
	if said:
		await T.sec(0.6)
		if is_instance_valid(q):
			var f := Vector3(-sin(q._yaw), 0, -cos(q._yaw))
			T.ok(f.dot(((P.global_position - q.global_position) * Vector3(1, 0, 1)).normalized()) > 0.8 and Route.sees(q.global_position, P.global_position), "%s: лицом к игроку и видит его" % c)
	P.health = maxf(hp, P.health)
