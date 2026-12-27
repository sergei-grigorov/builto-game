extends RefCounted
## Дома отряда. p - чертежи всех видов стоят и не трещат, a - избушка от разметки до сна, b - барак на восьмерых с обстановкой,
## c - двухэтажный каменный с сохранением посреди стройки, o - дом игрока и замена материала, n - ночь и вход в домах всех видов
## (дома ставятся сразу, без стройки).

var Y: RefCounted


func run(t: Node, seed_v: int) -> void:
	Y = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 90.0)
	G.sky.wind = 0.2
	G.sky.time = 3.35
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "p"
	if only.contains("p"):
		await _plans(t)
	if only.contains("a"):
		await _hut(t)
	if only.contains("o"):
		await _own(t)
		await _poor(t)
	if only.contains("b"):
		await _barrack(t)
	if only.contains("c"):
		await _stone(t)
	if only.contains("n"):
		await _nights(t, only)


func _hire(s: Squad, n: int, at: Vector3) -> void:
	var v: Dictionary = G.folk.around(G.player.global_position, 3)[0]
	for i in n:
		s.mates.append({"village": v.id, "index": 400 + i, "name": ["Егор", "Лука", "Марк", "Фома", "Глеб", "Клим", "Тихон", "Яким"][i % 8], "trade": ["build", "wood", "build", "hunt", "mine", "cook"][i % 6], "role": "", "job": "stay", "work": "farmer", "fed": G.sky.time + 9.0, "use": G.sky.time, "tired": 0.0, "at": G.arr(at + Vector3(2 + i % 4, 0.5, 2 + i / 4))})
		s.mates[-1].post = s.mates[-1].at


## Ровное место под такой дом недалеко отсюда, лицом к игроку.
func _site(c: Vector3, h: Dictionary, n := 1) -> Array:
	var s := G.folk.squad
	for r: float in [12.0, 16.0, 20.0, 25.0, 30.0, 36.0]:
		for k in 24:
			var a := k * TAU / 24.0
			var p := c + Vector3(cos(a), 0, sin(a)) * r
			var row := s.cabins.row(h, p, atan2(p.x - c.x, p.z - c.z), n)
			if row.all(func(q: Dictionary) -> bool: return q.bad == "" and int(q.trees) < 3):
				return row
	return []


## Все ли на своих местах: никто не висит в воздухе и не застрял в стене. Стоящий на стремянке или лесах стоит на них.
func _air(s: Squad) -> Array:
	var out := []
	for m: Dictionary in s.mates:
		var q := s.person(m)
		if q == null or q._steps.is_empty() == false and q._steps[0].has("ride") or (q.brain as Mate).trip != null:
			continue
		var p := q.global_position
		if q.state != "sleep" and G.ray(p + Vector3(0, 0.5, 0), p - Vector3(0, 0.9, 0), G.SOLID | G.LAYER_LOOSE).is_empty() and absf(q.velocity.y) < 0.1:
			out.append("%s висит на %.1f: %s %s" % [m.name, p.y - G.world.top(p.x, p.z), q.state, q._steps[0].do if not q._steps.is_empty() else "-"])
	return out


## Построить до конца, поглядывая. Возвращает, сколько секунд игры ушло.
func _raise(t: Node, limit: float, look := Callable()) -> float:
	var s := G.folk.squad
	var c := s.cabins
	Engine.time_scale = 6.0
	var spent := 0.0
	var air := {}
	var top := 0.0
	var ride := 0
	var was := ""
	while c.busy() and spent < limit:
		await t.sec(3.0)
		spent += 3.0
		G.sky.time = 3.35
		for a: String in _air(s):
			air[a] = int(air.get(a, 0)) + 1
		for m: Dictionary in s.mates:
			var q := s.person(m)
			if q and not q._steps.is_empty() and q._steps[0].has("ride"):
				ride += 1
				top = maxf(top, q.global_position.y - G.world.top(q.global_position.x, q.global_position.z))
		var now := c.note().get_slice(",", 0)
		if now != was:
			was = now
			if look.is_valid():
				Engine.time_scale = 1.0
				await look.call(now)
				Engine.time_scale = 6.0
		if int(spent) % 60 == 0:
			var line := ""
			for m: Dictionary in s.mates:
				var q := s.person(m)
				line += "нет " if q == null else "%s%s " % [q._steps[0].do if not q._steps.is_empty() else "-", "^" if not q._steps.is_empty() and q._steps[0].has("ride") else ""]
			print("      ", int(spent), " с: ", c.note(), " осталось ", c.todo.size(), " в руках ", c._held.size(), " | ", line, "| ", s.note().left(120))
	Engine.time_scale = 1.0
	if c.busy():
		_who(s)
	t.ok(not c.busy(), "достроено за %d с, осталось %d" % [int(spent), c.todo.size() + c._held.size()])
	t.ok(air.values().all(func(n: int) -> bool: return n < 3), "никто не висит: %s" % air)
	print("    наверху видели %d раз, выше всего %.1f м" % [ride, top])
	return spent


## Кто где застрял: место в осях дома, куда идёт и на сколько земля вокруг выше ног.
func _who(s: Squad) -> void:
	var h: Dictionary = s.cabins.houses[-1]
	var inv := (h.t as Transform3D).affine_inverse()
	for d: Dictionary in s.cabins._held:
		print("      в руках %s у %s, место %s" % [d.e[0], d.m.name, (inv * (d.at as Vector3)).snappedf(0.01)])
	for m: Dictionary in s.mates:
		var q := s.person(m)
		if q == null:
			continue
		var p := q.global_position
		var rim := range(8).map(func(i: int) -> float: return snappedf(G.world.surface(p.x + cos(i * TAU / 8.0) * 1.2, p.z + sin(i * TAU / 8.0) * 1.2, p.y + 5.0) - p.y, 0.1))
		var st: Dictionary = q._steps[0] if not q._steps.is_empty() else {}
		print("      %s: %s %s, шаг %s к %s, ждёт %.0f с, кругом выше на %s, в руках %s, дорожка %s" % [m.name, q.state, (inv * p).snappedf(0.01), st.get("do", "-"), (inv * (st.go as Vector3)).snappedf(0.01) if st.get("go", Vector3.INF) != Vector3.INF else "-", q._left, rim, q._load.visible, (q.brain as Mate).trip != null])


## Стоит ли всё, что в чертеже, и держится ли.
func _whole(t: Node, i: int, parts: Array) -> void:
	var h: Dictionary = G.folk.squad.cabins.houses[i]
	var miss := PackedStringArray()
	var ids := PackedInt32Array()
	for q: Array in parts:
		if str(q[0]).begins_with("@") or (q[3] as Dictionary).has("fire"):
			continue  # очаг из чертежа - огонь, а не деталь
		var p := (h.t as Transform3D) * (q[1] as Transform3D).origin
		var got := -1
		for id in G.build.structure.near(p, 0.3):
			var b: Build.Piece = G.build.parts.get(id)
			if b and b.item == q[0] and b.xf.origin.distance_to(p) < (0.03 if q[4] != "cellar" else 1.2):
				got = id
		if got < 0:
			miss.append("%s %s" % [q[0], (q[1] as Transform3D).origin.snappedf(0.1)])
		else:
			ids.append(got)
	t.ok(miss.is_empty(), "все детали на месте: %d из %d %s" % [ids.size(), ids.size() + miss.size(), ", ".join(miss.slice(0, 5))])
	var v: Dictionary = G.build.structure.solve(ids)
	t.ok((v.fall as PackedInt32Array).is_empty() and (v.crack as PackedInt32Array).is_empty(), "дом держится: падает %d, трещит %d %s" % [v.fall.size(), v.crack.size(), ", ".join((Array(v.fall) + Array(v.crack)).slice(0, 4).map(func(id: int) -> String: return "%s %s" % [G.build.parts[id].item, ((h.t as Transform3D).affine_inverse() * G.build.parts[id].xf.origin).snappedf(0.1)]))])


## Игрок сам входит в дверь и доходит до дальней стены; в доме с этажами - поднимается на каждый.
func _enter(t: Node, i: int) -> void:
	var P := G.player
	var h: Dictionary = G.folk.squad.cabins.houses[i]
	var x: Transform3D = h.t
	for no in (h.rooms as Array).size():
		var r: Dictionary = h.rooms[no]
		var way: PackedVector3Array = r.way
		P.set_physics_process(true)
		await t.put(x * way[-1] + Vector3(0, 0.3, 0))
		var at := x * (((r.door as Vector3) if (r.door as Vector3).y < 1.0 or h.o.kind != "stone" else (h.rooms[0].door as Vector3)) + Vector3(0, 1, 0))
		var door: Build.Piece = null
		for id in G.build.structure.near(at, 1.0):
			var q: Build.Piece = G.build.parts.get(id)
			if q and q.item == "door" and (door == null or q.xf.origin.distance_to(at) < door.xf.origin.distance_to(at)):
				door = q
		if door:
			Doorway.swing(door.id, true)
		await t.sec(1.0)
		var stuck := ""
		for k in range(way.size() - 1, -1, -1):
			var to := x * way[k]
			var ok: bool = await t.till(func() -> bool:
				var v := (to - P.global_position) * Vector3(1, 0, 1)
				var up := to.y - P.global_position.y
				P.energy = 100.0
				P.pitch = 0.0
				# Кнопку отпускают сразу: с зажатым прыжком в дверь не войти, голова бьётся о притолоку.
				P.want_jump = P.climbing and up < 0.15  # на свой этаж с лестницы сходят прыжком: шаг вперёд ведёт выше
				if h.o.kind == "stone" and (absf(up) > 1.0 or P.climbing and up > 0.1):
					P.yaw = x.basis.get_euler().y + PI  # лицом к приставной лестнице у задней стены
					P.stick = Vector2(0, -1)
				else:
					P.yaw = atan2(-v.x, -v.z)
					P.stick = Vector2(0, -0.7)
				return v.length() < 0.32 and absf(up) < 0.8, 12.0)
			P.stick = Vector2.ZERO
			P.want_jump = false
			if not ok:
				var by := PackedStringArray()
				# На чём стоит, за что держится и открыта ли дверь.
				var o := P.global_position
				var h_ := G.ray(o + Vector3(0, 0.3, 0), o - Vector3(0, 1.6, 0), P.collision_mask, [P.get_rid()])
				var way_ := (to - o) * Vector3(1, 0, 1)
				var f_ := G.ray(o + Vector3(0, 0.9, 0), o + Vector3(0, 0.9, 0) + way_, P.collision_mask, [P.get_rid()])
				print("      застрял: лезет %s за %s, на полу %s, под ногами %s на %.2f ниже, впереди %s, дверь открыта %s, люди рядом %s, вещи рядом %s" % [P.climbing, P._held.get("p", P._held), P.is_on_floor(), h_.get("collider", "пусто"), o.y - (h_.position as Vector3).y if not h_.is_empty() else -1.0, f_.get("collider", "свободно"), door.data.get("open", false) if door else "нет двери",
					G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).global_position.distance_to(o) < 1.6).map(func(q: Person) -> String: return "%s %s" % [q.pname, (x.affine_inverse() * q.global_position).snappedf(0.1)]),
					G.loose.get_children().filter(func(q: Node) -> bool: return q is LooseItem and (q as LooseItem).global_position.distance_to(o) < 1.6).map(func(q: LooseItem) -> String: return str(q.st.id))])
				_land()
				for id in G.build.structure.near(P.global_position + Vector3(0, 0.6, 0), 1.0):
					var q: Build.Piece = G.build.parts.get(id)
					if q:
						by.append("%s %s %s" % [q.item, (x.affine_inverse() * q.xf.origin).snappedf(0.01), q.size.snappedf(0.01)])
				stuck = "точка %d из %d %s, сам %s, рядом %s" % [k, way.size(), way[k], (x.affine_inverse() * P.global_position).snappedf(0.01), "; ".join(by)]
				break
		t.ok(stuck == "" and not G.folk.squad.cabins.room_at(P.global_position + Vector3(0, 0.1, 0)).is_empty(), "вошёл в комнату %d %s" % [no, stuck])
	P.set_physics_process(false)
	await t.put(x * Vector3(4.0, 1.0, -12.0))


## Есть ли под игроком земля, а если нет - чего она ждёт.
func _land() -> void:
	var T := G.terrain
	var o := G.player.global_position
	var k := T.key_at(o)
	print("      земля: место %s, кусок %s, встала %s, столб %s, рельеф %.2f, верх %.2f; ждут %d %s, строятся %s (сборок %d), не поставлено %d и %d" % [o.snappedf(0.01), k, T.loaded(o), T._column(Vector2i(k.x, k.z)), G.world.height(o.x, o.z), G.world.top(o.x, o.z), T._want.size(), T._want.get(k, "-"), T._flying, T._running, T._done.size(), T._ripe.size()])
	print("      куски рядом: ", T._chunks.keys().filter(func(q: Vector3i) -> bool: return absi(q.x - k.x) < 2 and absi(q.z - k.z) < 2), ", тела ", T._chunks.get(k, {}).get("body"), " ", (T._chunks.get(k, {}).get("parts", {}) as Dictionary).size())
	var need := {}
	for q: Array in Mill._own:
		need[q[0]] = int(need.get(q[0], 0)) + 1
	print("      мельница: дел %d, у главного потока %s, в котле %s; физика игрока %s, отдых '%s', палуба %s, жив %s" % [Mill._left, need, Mill._pot.map(func(q: Array) -> int: return q.size()), G.player.is_physics_processing(), G.player.rest, G.player.deck, G.player.active])
	if Mill.tally != null:
		var t: Dictionary = (Mill.tally as Dictionary).duplicate(true)
		var keys := t.keys()
		keys.sort_custom(func(a: String, b: String) -> bool: return t[a][1] > t[b][1])
		for q: String in keys.slice(0, 12):
			print("        ", q, " раз ", t[q][0], ", мс ", t[q][1] / 1000, ", самое долгое ", t[q][2] / 1000, ", ждали ", t[q][3] / 1000)


## Избушка от старого приказа «дом здесь»: материал из запаса, потом обстановка и ночь.
func _hut(t: Node) -> void:
	var s := G.folk.squad
	var P := G.player
	var c: Vector3 = await Y._flat(t)
	await t.put(c + Vector3(0, 0.4, 0))
	s.depot = c + Vector3(3, 0, 0)
	_hire(s, 5, c)
	await t.sec(2.0)
	var o := CabinPlan.tidy({"kind": "hut", "wall": "log", "roof": "thatch", "size": 1, "floors": 1, "porch": true, "cellar": true})
	var plan := CabinPlan.make(o)
	var row := _site(c, plan)
	t.ok(not row.is_empty(), "место под избушку есть")
	if row.is_empty():
		return
	s.store = {"log": 60, "plank": 160, "stone": 60, "fiber": 90}
	s.cabins.lay(o, [row[0].t])
	var h: Dictionary = s.cabins.houses[-1]
	var made := CabinPlan.make(o, func(x: float, z: float) -> float: return Cabin.ground(h.t, x, z), 0)
	s.order({}, "house", true)
	await t.put((h.t as Transform3D) * Vector3(3.5, 1.0, -11.0))
	var no := [0]
	await _raise(t, 900.0, func(n: String) -> void:
		no[0] += 1
		print("      этап ", no[0], ": ", n)
		await _shoot(t, 0, "hs_hut%d" % no[0]))
	_whole(t, 0, made.parts)
	await _enter(t, 0)
	s.store = {"log": 20, "plank": 80, "stone": 40, "fiber": 60, "clay": 6}
	await _fit(t, 0, 2)
	await _night(t, 0)
	await _storm(t)
	_mine(t)


## Обставить и проверить: кровати стоят, двери и проходы свободны, вещи не в стенах.
func _fit(t: Node, i: int, set_: int, limit := 700.0) -> void:
	var s := G.folk.squad
	var c := s.cabins
	var h: Dictionary = c.houses[i]
	var bad := c.fit.order(i, set_)
	t.ok(bad == "", "приказ обставить: " + bad)
	s.order({}, "furnish", true)
	Engine.time_scale = 6.0
	var spent := 0.0
	while c.fit.busy() and spent < limit:
		await t.sec(3.0)
		spent += 3.0
		G.sky.time = 3.35
		if int(spent) % 60 == 0:
			print("      ", int(spent), " с: ", c.fit.jobs.map(func(j: Dictionary) -> String: return j.item), " ", s.note().left(120))
	Engine.time_scale = 1.0
	t.ok(not c.fit.busy(), "обставлено за %d с" % int(spent))
	var room := []
	for r: Dictionary in h.rooms:
		var have := {}
		var inv := (h.t as Transform3D).affine_inverse()
		for id in G.build.structure.near((h.t as Transform3D) * ((r.c as Vector3) + Vector3(0, 1, 0)), 6.0):
			var p: Build.Piece = G.build.parts.get(id)
			if p == null or p.fix == "" or p.item in ["door", "window", "shutter"]:
				continue
			var q := inv * p.xf.origin - (r.c as Vector3)
			if absf(q.x) < (r.half as Vector2).x and absf(q.z) < (r.half as Vector2).y and absf(q.y - 1.0) < 1.4:
				have[p.item] = int(have.get(p.item, 0)) + 1
		var g := c.fit.survey(h, r)
		var from := g.flood()
		var n := 0
		for k in from:
			n += int(k >= 0)
		var way := PackedStringArray()
		for p: Array in r.get("paths", []):
			if (p[1] as PackedVector3Array).is_empty():
				way.append("к кровати %s не пройти" % (p[0] as Vector3).snappedf(0.1))
		for m: Rect2i in g.must:
			if g.side(from, m) < 0:
				way.append("дверь или лаз загорожены")
		t.ok(way.is_empty() and n > 8, "проходы свободны, клеток %d %s" % [n, ", ".join(way)])
		room.append(have)
		if OS.get_cmdline_user_args().size() > 4:
			for j in g.nz:
				var l := ""
				for k in g.nx:
					l += "#" if g.at(k, g.nz - 1 - j) == 0 else "+" if from[(g.nz - 1 - j) * g.nx + k] >= 0 else "."
				print("      ", l)
	print("    комнаты: ", room)
	var beds := 0
	for x: Dictionary in room:
		beds += int(x.get("bed", 0)) + int(x.get("bedroll", 0))
	t.ok(beds >= s.mates.size() + 1, "спальных мест %d, людей с игроком %d" % [beds, s.mates.size() + 1])


## Ночь: свои кровати, вошли через дверь; утром все на улице.
func _night(t: Node, i: int) -> void:
	var s := G.folk.squad
	var h: Dictionary = s.cabins.houses[i]
	s.order({}, "stay", true)
	Engine.time_scale = 4.0
	G.sky.time = 3.0 + 23.0 / 24.0
	var slept := 0
	for k in 60:
		await t.sec(2.0)
		G.sky.time = 3.0 + 23.0 / 24.0
		slept = 0
		for m: Dictionary in s.mates:
			var q := s.person(m)
			slept += int(q != null and q.state == "sleep")
		if slept == s.mates.size():
			break
	await t.sec(1.0)
	var good := 0
	var pads := 0
	for m: Dictionary in s.mates:
		var q := s.person(m)
		var b := s.bed_of(m)
		var home := q != null and q._lying and not s.cabins.room_at(q.global_position).is_empty()
		if home and b != null and b.item in ["bed", "bedroll"] and q.global_position.distance_to(b.xf.origin) < 0.6:
			good += 1
		elif home and q._pad != null and q._pad.visible:
			pads += 1
		else:
			var inv := (h.t as Transform3D).affine_inverse()
			var way := (q.brain as Mate).trip if q else null
			print("      ", m.name, ": ", q.state if q else "нет", ", кровать ", (inv * b.xf.origin).snappedf(0.01) if b else "нет", ", сам ", (inv * q.global_position).snappedf(0.01) if q else Vector3.ZERO, ", дорожка ", Array(way.pts.slice(way._i)).map(func(v: Vector3) -> Vector3: return (inv * v).snappedf(0.01)) if way else "-")
	Engine.time_scale = 1.0
	t.ok(good == mini(s.mates.size(), s.cabins.beds().size()) and good + pads == s.mates.size(), "спят в кроватях %d из %d, на лежанках %d, без ничего %d" % [good, s.mates.size(), pads, s.mates.size() - good - pads])
	await _shoot(t, i, "hs_night%d" % i, true)
	Engine.time_scale = 4.0
	G.sky.time = 4.0 + 8.0 / 24.0
	var out := 0
	for k in 40:
		await t.sec(2.0)
		G.sky.time = 4.0 + 8.0 / 24.0
		out = 0
		for m: Dictionary in s.mates:
			var q := s.person(m)
			out += int(q != null and s.cabins.room_at(q.global_position).is_empty() and (q.brain as Mate).trip == null)
		if out == s.mates.size():
			break
	Engine.time_scale = 1.0
	t.ok(out == s.mates.size(), "утром вышли %d из %d" % [out, s.mates.size()])


## В грозу все под крышей.
func _storm(t: Node) -> void:
	var s := G.folk.squad
	s.order({}, "own", true)
	G.sky.set_weather("storm", 9.0)
	Engine.time_scale = 4.0
	var under := 0
	for k in 40:
		await t.sec(2.0)
		G.sky.time = 4.0 + 12.0 / 24.0
		under = s.mates.filter(func(m: Dictionary) -> bool: return s.person(m) != null and not s.cabins.room_at(s.person(m).global_position).is_empty()).size()
		if under == s.mates.size():
			break
	Engine.time_scale = 1.0
	t.ok(under == s.mates.size() or not Folk.storm(), "в грозу под крышей %d из %d" % [under, s.mates.size()])
	G.sky.set_weather("clear", 90.0)


## Кровать, где спал игрок, за ним: своих на неё не кладут.
func _mine(t: Node) -> void:
	var c := G.folk.squad.cabins
	c._beds_t = 0
	var all := c.beds().duplicate()
	var p: Build.Piece = all[0]
	G.player.home = p.xf.origin + Vector3(0, 0.6, 0) + p.xf.basis.x * 0.9
	c._beds_t = 0
	t.ok(not c.beds().any(func(b: Build.Piece) -> bool: return b == p) and G.folk.squad.mates.all(func(m: Dictionary) -> bool: return G.folk.squad.bed_of(m) != p), "место игрока за ним, остальным кроватей %d" % c.beds().size())


## Дома всех видов: поставить и обставить сразу, войти, уложить отряд и поднять утром. n3 - только четвёртый из списка.
func _nights(t: Node, only := "") -> void:
	var s := G.folk.squad
	var c: Vector3 = await Y._flat(t)
	await t.put(c + Vector3(0, 0.4, 0))
	s.depot = c + Vector3(3, 0, 0)
	var no := -1
	# men - сколько людей, set - набор мебели, без него - сколько ляжет просторно и уютно; -1 - дом не обставлен.
	for o: Dictionary in [
		{"kind": "hut", "wall": "log", "roof": "thatch", "size": 0, "men": 6},
		{"kind": "hut", "wall": "log", "roof": "thatch", "size": 1, "men": 6, "set": -1},
		{"kind": "hut", "wall": "plank", "roof": "thatch", "size": 2, "porch": true, "men": 6, "set": 0},
		{"kind": "barrack", "wall": "plank", "roof": "shingle", "size": 1},
		{"kind": "stone", "wall": "ashlar", "roof": "tiles", "size": 2, "floors": 3},
		{"kind": "flat", "wall": "brick", "roof": "tiles", "size": 2, "floors": 3},
		{"kind": "flat", "wall": "frame", "roof": "shingle", "size": 0, "floors": 2},
		{"kind": "hut", "wall": "log", "roof": "thatch", "size": 1, "set": 3},
		{"kind": "hut", "wall": "log", "roof": "thatch", "size": 2, "set": 4},
		{"kind": "hut", "wall": "block", "roof": "tiles", "size": 2, "set": 5},
		{"kind": "stone", "wall": "ashlar", "roof": "tiles", "size": 2, "floors": 3, "set": 6, "men": 5},
		{"kind": "stone", "wall": "plaster", "roof": "tiles", "size": 1, "floors": 2, "set": 9, "men": 3},
		{"kind": "hut", "wall": "adobe", "roof": "flat", "size": 1, "set": 10, "men": 3},
		{"kind": "barrack", "wall": "log", "roof": "shingle", "size": 1, "set": 12},
		{"kind": "flat", "wall": "brick", "roof": "tiles", "size": 2, "floors": 2, "set": 7, "men": 3}]:
		no += 1
		if only.length() > 1 and not only.contains(str(no)):
			continue
		Mill.tally = {}
		o = CabinPlan.tidy(o)
		s.store = {"log": 9000, "plank": 9000, "stone": 9000, "clay": 9000, "fiber": 9000}
		var row := _site(c, CabinPlan.make(o))
		print("   ", CabinPlan.title(o))
		if row.is_empty():
			t.ok(false, "место есть")
			continue
		s.mates.clear()
		s.cabins.houses.clear()
		s.cabins.fit.plans.clear()
		s.cabins.ver += 1
		s.cabins.lay(o, [row[0].t])
		_hire(s, int(o.get("men", mini(8, CabinPlan.berths(o)))), c)
		s.order({}, "stay", true)
		await t.sec(1.0)
		var worst := 0
		for m: Dictionary in s.mates:
			var t0 := Time.get_ticks_usec()
			s.cabins._claim(s.person(m))
			worst = maxi(worst, Time.get_ticks_usec() - t0)
		print("      деталей ", s.cabins.todo.size(), ", выбор детали не дольше ", worst, " мкс")
		_at_once(s.cabins)
		await t.put((s.cabins.houses[0].t as Transform3D) * Vector3(4.0, 1.0, -12.0))
		await t.sec(1.0)
		t.ok(s.cabins.houses[0].built, "поставлен")
		await _enter(t, 0)
		var set_ := int(o.get("set", 2))
		var office := false  # рабочий дом без кроватей: там никто и не должен спать
		if set_ >= 0:
			var plan := s.cabins.fit.guess(0, set_)
			s.cabins.fit.order(0, set_)
			for k in 150:
				if k > 5 and not s.cabins.fit.busy():
					break  # расстановку чертит рабочий поток: на занятой машине не сразу
				await t.sec(0.1)
				s.cabins.fit.tick(1.0)
				for j: Dictionary in s.cabins.fit.jobs.duplicate():
					s.cabins.fit._put(j)
			for r: Dictionary in s.cabins.houses[0].rooms:
				if s.cabins.spots(s.cabins.houses[0], r).is_empty():
					_grid(s.cabins.fit.survey(s.cabins.houses[0], r))
			var got := s.cabins.spots(s.cabins.houses[0])
			office = not ["bed", "bunk", "boxbed", "canopy", "cot", "bedroll"].any(func(k: String) -> bool: return plan.has(k))
			t.ok(not s.cabins.fit.busy() and (office or got.size() >= s.mates.size() + 1), "людей с игроком %d, мест %d (кроватей на полу %d), обещали %s" % [s.mates.size() + 1, got.size(), got.filter(func(p: Build.Piece) -> bool: return p.item == "bed" and p.xf.origin.y - (s.cabins.houses[0].t as Transform3D).origin.y < 0.8).size(), plan])
			s.cabins._beds_t = 0
		if not office:
			await _night(t, 0)


## Клетки комнаты: # занято, + сюда доходят, o проход у двери.
func _grid(g: Furnish.Grid) -> void:
	var from := g.flood()
	for j in g.nz:
		var l := ""
		for i in g.nx:
			l += "#" if g.at(i, j) == 0 else "+" if from[j * g.nx + i] >= 0 else "o" if g.at(i, j) == 2 else "."
		print("      ", l)
	print("      от двери ", g.start, ", нужно ", g.must, ", пол ", g.y)


## Доложить всё, что осталось по чертежу, без людей.
func _at_once(c: Cabin) -> void:
	for n in 4000:
		if c.todo.is_empty() and c._held.is_empty():
			return
		if c._held.is_empty():
			for k in c.todo.size():
				if c._open(c.todo[k], k):
					c._take(k, c.s.mates[0], {"at": Vector3.ZERO, "way": PackedVector3Array()})
					break
		if c._held.is_empty():
			break
		var d: Dictionary = c._held[0]
		d.erase("again")
		c._raise(d, true)
	print("      не доложено ", c.todo.size(), " ", c.todo.slice(0, 3).map(func(e: Array) -> String: return "%s %s" % [e[0], e[4]]))


## Дом, который игрок сложил сам: отряд меряет его и обставляет.
func _own(t: Node) -> void:
	var s := G.folk.squad
	var c: Vector3 = await Y._flat(t)
	await t.put(c + Vector3(0, 0.4, 0))
	s.depot = c + Vector3(3, 0, 0)
	if s.mates.is_empty():
		_hire(s, 4, c)
	var o := CabinPlan.tidy({"kind": "hut", "wall": "block", "roof": "shingle", "size": 2})
	var row := _site(c, CabinPlan.make(o))
	var x: Transform3D = row[0].t
	for it: Dictionary in Cabin.trees(CabinPlan.make(o), x):
		G.flora.remove(it, 99)
	for q: Array in CabinPlan.make(o, func(a: float, b: float) -> float: return Cabin.ground(x, a, b), 1).parts:
		if not str(q[0]).begins_with("@"):
			if (q[3] as Dictionary).has("fire"):
				continue
			G.build.add(q[0], x * (q[1] as Transform3D), q[2], {"nail": true}.merged(q[3] if q[0] in ["door", "window"] or (q[3] as Dictionary).has("room") else {}), true)
	await t.put(x * Vector3(0, 1.0, -12.0))
	await t.sec(2.0)
	var had := s.cabins.houses.size()
	var i := s.cabins.fit.adopt(G.player.global_position, x * Vector3(0.4, 1.2, -2.6))
	t.ok(i == had and s.cabins.houses.size() == had + 1, "чужой чертёж обмерен: дом %d" % i)
	if i < 0:
		return
	var h: Dictionary = s.cabins.houses[i]
	t.ok((h.rooms[0].half as Vector2).distance_to(Vector2(2.93, 2.33)) < 0.4, "комната %s" % ((h.rooms[0].half as Vector2) * 2.0).snappedf(0.1))
	s.store = {"log": 20, "plank": 80, "stone": 40, "fiber": 60}
	var bad := s.cabins.fit.order(i, 1)
	s.order({}, "furnish", true)
	Engine.time_scale = 6.0
	await t.till(func() -> bool: return not s.cabins.fit.busy(), 90.0)
	Engine.time_scale = 1.0
	t.ok(bad == "" and not s.cabins.fit.busy() and s.cabins.beds().size() >= 2, "обставили: кроватей %d" % s.cabins.beds().size())


## Рядом ни глины, ни соломы: дом всё равно достраивают, из другого.
func _poor(t: Node) -> void:
	var s := G.folk.squad
	var o := CabinPlan.tidy({"kind": "hut", "wall": "brick", "roof": "tiles", "size": 0})
	var c := G.player.global_position
	var row := _site(c, CabinPlan.make(o))
	if row.is_empty():
		return
	s.cabins.lay(o, [row[0].t])
	s.cabins._instead("clay")
	t.ok(not s.cabins.todo.any(func(e: Array) -> bool: return not CabinPlan.cost(e[0], e[2]).is_empty() and CabinPlan.cost(e[0], e[2])[0] == "clay"), "без глины: стены из камня, крыша из дранки")
	s.cabins.todo.clear()
	s.cabins.houses.pop_back()


## Снимок дома снаружи и изнутри.
func _shoot(t: Node, i: int, n: String, inside := false) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var h: Dictionary = G.folk.squad.cabins.houses[i]
	var x: Transform3D = h.t
	var tall := float(h.ry)
	G.player.set_physics_process(false)
	await Y._look(t, x * Vector3(0, tall * 0.42, 0), x.basis * Vector3(tall * 0.9 + 3.0, tall * 0.45, -float(h.hz) - tall * 1.1 - 3.0), n)
	if inside:
		var r: Dictionary = h.rooms[0]
		var half: Vector2 = r.half
		await Y._look(t, x * ((r.c as Vector3) + Vector3(-half.x * 0.4, 0.5, half.y * 0.4)), x.basis * Vector3(half.x * 1.2, 1.5, -half.y * 1.2), n + "_in")


## Барак на восьмерых: материала нет, всё добывают сами.
func _barrack(t: Node) -> void:
	var s := G.folk.squad
	var c: Vector3 = await Y._flat(t)
	await t.put(c + Vector3(0, 0.4, 0))
	s.depot = c + Vector3(3, 0, 0)
	if s.mates.is_empty():
		_hire(s, 8, c)
	await t.sec(2.0)
	var o := CabinPlan.tidy({"kind": "barrack", "wall": "log", "roof": "shingle", "size": 0})
	t.ok(CabinPlan.berths(o) == 8, "в малом бараке мест: %d" % CabinPlan.berths(o))
	var row := _site(c, CabinPlan.make(o))
	t.ok(not row.is_empty(), "место под барак есть")
	if row.is_empty():
		return
	s.store = {"log": 12, "plank": 20, "stone": 10}
	s.cabins.lay(o, [row[0].t])
	var i := s.cabins.houses.size() - 1
	var h: Dictionary = s.cabins.houses[i]
	var made := CabinPlan.make(o, func(x: float, z: float) -> float: return Cabin.ground(h.t, x, z), 0)
	s.order({}, "house", true)
	await t.put((h.t as Transform3D) * Vector3(3.5, 1.0, -11.0))
	G.player.set_physics_process(false)
	await _raise(t, 2400.0)
	_whole(t, i, made.parts)
	await _enter(t, i)
	s.store = {"log": 20, "plank": 120, "stone": 40, "fiber": 90, "clay": 6}
	await _fit(t, i, 1)
	await _night(t, i)


## Двухэтажный каменный: посреди стройки приказ отменяют, игру сохраняют и открывают заново, а потом достраивают.
func _stone(t: Node) -> void:
	var s := G.folk.squad
	var c: Vector3 = await Y._flat(t)
	await t.put(c + Vector3(0, 0.4, 0))
	s.depot = c + Vector3(3, 0, 0)
	if s.mates.is_empty():
		_hire(s, 8, c)
	await t.sec(2.0)
	var o := CabinPlan.tidy({"kind": "stone", "wall": "plaster", "roof": "tiles", "size": 1, "floors": 2})
	var row := _site(c, CabinPlan.make(o))
	t.ok(not row.is_empty(), "место под каменный дом есть")
	if row.is_empty():
		return
	s.store = {"log": 60, "plank": 260, "stone": 260, "clay": 160, "fiber": 20}
	s.cabins.lay(o, [row[0].t])
	var i := s.cabins.houses.size() - 1
	var at: Transform3D = s.cabins.houses[i].t
	var made := CabinPlan.make(o, func(x: float, z: float) -> float: return Cabin.ground(at, x, z), i + int(absf(at.origin.x)) % 5)
	s.order({}, "house", true)
	await t.put(at * Vector3(4.0, 1.0, -13.0))
	G.player.set_physics_process(false)
	Engine.time_scale = 6.0
	var n := s.cabins.todo.size()
	for k in 200:
		await t.sec(3.0)
		G.sky.time = 3.35
		if s.cabins.todo.size() < n * 0.55:
			break
	# Отставить: никто не остался наверху, детали и материал вернулись.
	var left := s.cabins.todo.size() + s.cabins._held.size()
	s.order({}, "stay", true)
	await t.sec(20.0)
	Engine.time_scale = 1.0
	t.ok(s.cabins._held.is_empty() and s.cabins.todo.size() >= left - 2, "прервали: в очереди %d, в руках ничего" % s.cabins.todo.size())
	var high := s.mates.filter(func(m: Dictionary) -> bool: return s.person(m) != null and s.person(m).global_position.y > G.world.top(s.person(m).global_position.x, s.person(m).global_position.z) + 0.8 and s.cabins.room_at(s.person(m).global_position).is_empty())
	t.ok(high.is_empty(), "все спустились: наверху %d" % high.size())
	s.order({}, "house", true)
	Engine.time_scale = 6.0
	await t.sec(12.0)
	Engine.time_scale = 1.0
	# Сохранить и открыть.
	left = s.cabins.todo.size() + s.cabins._held.size()
	var d: Dictionary = bytes_to_var(var_to_bytes(s.save()))
	t.ok((d.cabins.todo as Array).size() == left, "в сохранении %d деталей, осталось было %d" % [(d.cabins.todo as Array).size(), left])
	for m: Dictionary in s.mates:
		var q := s.person(m)
		if q:
			s._free(q)
			G.folk.people.erase(q)
			q.queue_free()
	s.cabins = Cabin.new(s)
	s.site = {}
	s.restore(d)
	t.ok(s.cabins.todo.size() == left, "очередь та же: %d" % s.cabins.todo.size())
	await t.sec(1.0)
	t.ok(s.cabins.houses.size() == i + 1, "загрузили: деталей %d, домов %d" % [s.cabins.todo.size(), s.cabins.houses.size()])
	await _raise(t, 2400.0)
	_whole(t, i, made.parts)
	await _enter(t, i)
	s.store = {"log": 20, "plank": 120, "stone": 60, "fiber": 90, "clay": 12}
	await _fit(t, i, 2)
	await _night(t, i)


## Каждый вид, материал, размер и число этажей: дом целиком, без людей, и расчёт прочности по всем деталям.
func _plans(t: Node) -> void:
	var c: Vector3 = await Y._flat(t)
	await t.put(c + Vector3(0, 0.4, 0))
	G.player.set_physics_process(false)
	var n := 0
	for k: Dictionary in CabinPlan.KINDS:
		for wall: String in k.walls:
			for floors in range(int(k.low), int(k.floors) + 1):
				for size in 3:
					var roof: String = k.roofs[(n + size) % (k.roofs as Array).size()]
					n += 1
					var o := CabinPlan.tidy({"kind": k.id, "wall": wall, "roof": roof, "size": size, "floors": floors, "porch": n % 2 == 0, "cellar": false})
					var row := _site(c, CabinPlan.make(o))
					if row.is_empty():
						continue
					var at: Transform3D = row[0].t
					var t0 := Time.get_ticks_msec()
					var h := CabinPlan.make(o, func(x: float, z: float) -> float: return Cabin.ground(at, x, z), n)
					var ms := Time.get_ticks_msec() - t0
					var ids := PackedInt32Array()
					var who := {}
					for q: Array in h.parts:
						if str(q[0]).begins_with("@"):
							continue
						var id := G.build.add(q[0], at * (q[1] as Transform3D), q[2], (q[3] as Dictionary).duplicate(), true)
						ids.append(id)
						who[id] = q
					var v: Dictionary = G.build.structure.solve(ids)
					var worst := 0.0
					for id: int in v.stress:
						worst = maxf(worst, v.stress[id])
					var bad := {}
					for id: int in Array(v.fall) + Array(v.crack):
						var q: Array = who.get(id, ["?", Transform3D(), Vector3.ZERO, {}, "", 0])
						var key := "%s/%s" % [q[0], q[4]]
						if not bad.has(key):
							bad[key] = [0, (q[1] as Transform3D).origin.snappedf(0.01), (q[2] as Vector3).snappedf(0.01)]
						bad[key][0] += 1
					t.ok(bad.is_empty(), "%s %s %s р%d э%d: деталей %d, нагрузка %.2f, %d мс %s" % [k.id, wall, roof, size, floors, ids.size(), worst, ms, bad if not bad.is_empty() else ""])
					G.build.lifting = true
					for id in ids:
						G.build.remove(id)
					G.build.lifting = false
					G.build._dirty.clear()
