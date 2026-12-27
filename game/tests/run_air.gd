extends RefCounted
## Бьют ли люди воздух: деревня (v), отряд в лагере (s), артель путников (g), корабелы (k), лесорубы (l) живут по нескольку
## часов, и у каждого, кто машет топором, киркой, молотом, пилой или кулаком, перед ним должно что-то быть.

const HARD: Array[String] = ["chop", "cut", "dig", "ore", "saw", "build", "forge", "strike", "stab", "hew"]

var bad := {}  # чем и кто -> [раз, где впервые]
var good := {}
var held := {}  # где движение пришлось удержать
var _at := {}  # житель -> сколько подряд бил пустоту


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 60.0)
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "vsgkl"
	for c: String in only:
		bad.clear()
		good.clear()
		held.clear()
		_at.clear()
		await call("_" + c, t)
		var n := 0
		for k: String in good:
			n += int(good[k])
		print("    ударов во что-то: ", good)
		if not held.is_empty():
			print("    удержано: ", held)
		for k: String in bad:
			print("    в воздух: ", k, " ", bad[k])
		t.ok(n > 10, "%s: работа шла, замеров %d" % [c, n])
		t.ok(bad.is_empty(), "%s: никто не бьёт воздух: %s" % [c, bad.keys()])


## Есть ли перед человеком предмет: смотрим сами, по миру, а не спрашиваем у игры.
func _thing(q: Person, what: String) -> String:
	var f := Vector3(-sin(q._yaw), 0, -cos(q._yaw))
	var c := q.global_position + f * 0.85
	for k: Node in G.tree.get_nodes_in_group("bench"):
		if (k as Node3D).global_position.distance_to(q.global_position) < 1.7 and not k.is_queued_for_deletion():
			return "козлы"
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for it: Dictionary in G.flora._near.get(Flora.cell(c) + Vector2i(dx, dz), {}).get("items", []):
				var d: Dictionary = FloraDefs.LIST[it.k]
				if d.t in ["tree", "rock"] and not G.flora.gone.has(it.id) and G.flat((it.p as Vector3) - c).length() < 1.0 + float(d.get("r", 0.4)) * float(it.get("s", 1.0)):
					return str(d.t)
	for id: String in G.flora.stumps:
		if G.flat((G.flora.stumps[id].it.p as Vector3) - c).length() < 1.3:
			return "пень"
	for n: Node in G.loose.get_children():
		var b := n as LooseItem
		if b and not b.is_queued_for_deletion():
			var h := b.global_basis.x.normalized() * b.size().x * 0.5
			if Geometry3D.get_closest_point_to_segment(c, b.global_position - h, b.global_position + h).distance_to(c) < 1.2:
				return "вещь"
	for o in G.fauna.list:
		if is_instance_valid(o) and o.global_position.distance_to(c) < 1.4 + o.length() * 0.5:
			return "зверь"
	for f_ in G.fires.list:
		if f_.global_position.distance_to(c) < 1.2:
			return "огонь"
	for id in G.build.structure.near(c + Vector3(0, 0.8, 0), 1.1):
		if G.build.parts.has(id):
			return "деталь"
	for n: Node in G.game.vehicles.get_children():
		var v := n as Vehicle
		if v and v.global_position.distance_to(c) < v._len * 0.5 + 2.0:
			return "судно"
	var ball := SphereShape3D.new()
	ball.radius = 0.6
	var u := PhysicsShapeQueryParameters3D.new()
	u.shape = ball
	u.transform.origin = c + Vector3(0, 0.8, 0)
	u.collision_mask = G.LAYER_BUILD | G.LAYER_VEHICLE | G.LAYER_TREE
	if not q.get_world_3d().direct_space_state.intersect_shape(u, 2).is_empty():
		return "твёрдое"
	if what in ["stab", "hew", "strike"]:
		for o in G.folk.people:
			if is_instance_valid(o) and o != q and o.global_position.distance_to(c) < 1.8:
				return "человек"
		if G.player.global_position.distance_to(c) < 1.8:
			return "игрок"
	if what == "dig" or what == "hoe":
		return "земля" if q.is_on_floor() or q._wet < 0.3 else ""
	return ""


## Откуда взялось движение, если поручения нет.
func _whose(q: Person) -> String:
	if not q._steps.is_empty():
		return ""
	var b := q.brain as Mate
	return "без поручения (воля %s, дорожка %s, хоронит %s, тревога %s, говорит %.1f), " % [q.brain.task if q.brain else "-", b != null and b.trip != null, (b.mourn.part + " " + str(b.mourn.rite.stage) if is_instance_valid(b.mourn.rite) else "да") if b != null and b.mourn != null else "нет", q.alarm.get("task", "-"), q._talk]


func _look() -> void:
	for q in G.folk.people:
		if not is_instance_valid(q) or not q.is_inside_tree() or q.state != "work" or not G.terrain.loaded(q.global_position):
			continue
		var what := q.toil()
		if what == "wait":
			# Рука удержана: бить было не по чему. Держат часто - значит, причина жива, и её видно здесь.
			var raw: String = q.brain.task if q.brain and q._steps.is_empty() else str(q._steps[0].do) if not q._steps.is_empty() else ""
			if raw != "wait":
				var k_ := "%s %s" % [raw if raw != "" else "ремесло", q.role if q.brain == null else str((q.brain.get_script() as GDScript).get_global_name())]
				held[k_] = held.get(k_, [0, _whose(q)])
				held[k_][0] += 1
			continue
		if what == "" and q.role in ["farmer", "smith", "builder", "hunter", "child"]:
			what = {"farmer": "hoe", "smith": "forge"}.get(q.role, "strike")
		if not what in HARD and what != "hoe" or q._steps.size() > 0 and (not q._on or q._left <= 0.0):
			continue
		var got := _thing(q, what)
		var i := q.get_instance_id()
		if got == "":
			_at[i] = int(_at.get(i, 0)) + 1
			if int(_at[i]) >= 3:
				var who: String = q.role if q.brain == null else str((q.brain.get_script() as GDScript).get_global_name()) + "/" + (str((q.brain as Mate).m.job) + "/" + str((q.brain as Mate).m.trade) if q.brain is Mate else q.role)
				var k := "%s, %s" % [what, who]
				if not bad.has(k):
					var s: Dictionary = q._steps[0] if not q._steps.is_empty() else {}
					bad[k] = [0, _whose(q) + "у игры: %s, козлы %s, t %s, до цели %.1f, цель %s" % [Toil.something(q, s.get("face", q.global_position), what == "saw"), Toil._own(q) != null, s.get("t", "-"), G.flat((s.get("face", q.global_position) as Vector3) - q.global_position).length(), G.flat((s.get("face", q.global_position) as Vector3) - (q.village.fire as Vector3)).snapped(Vector2.ONE)]]
				bad[k][0] += 1
		else:
			_at[i] = 0
			var k := "%s: %s" % [what, got]
			good[k] = int(good.get(k, 0)) + 1


## Прожить столько минут настоящего времени впятеро быстрее, держа рабочий день.
func _live(t: Node, sec: float, each := Callable()) -> void:
	Engine.time_scale = 4.0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < sec * 1000.0:
		await t.sec(0.8)
		_look()
		var h := G.sky.hour()
		if h > 18.0 or h < 6.0:
			G.sky.time = floorf(G.sky.time) + (1.27 if h > 12.0 else 0.27)
		if each.is_valid():
			each.call()
	Engine.time_scale = 1.0


func _v(t: Node) -> void:
	var seen := 0
	for style: String in ["wood", "adobe", "stone", "stilt", "tent"]:
		var v := {}
		for q in G.folk.around(G.player.global_position, 14):
			if q.style == style and not q.has("empty") and not Fate.holds(q) and int(q.pop) > 3:
				v = q
				break
		if v.is_empty():
			continue
		seen += 1
		Ages.hurry(v)
		G.sky.time = floorf(G.sky.time) + 0.30
		await t.stand(t.ground(v.p.x - 9, v.p.z - 8) + Vector3(0, 0.6, 0))
		await t.sec(4.0)
		v.food = 1.0
		v.work = 2.0
		await _live(t, 26.0)
		print("    ", style, ": ", v.name, ", людей ", v.pop, ", достроено ", (v.done as Array).size())
	t.ok(seen > 2, "деревень разного рода: %d" % seen)


func _camp(t: Node, jobs: Array) -> Squad:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var o: Vector3 = await Y._flat(t)
	await t.stand(o + Vector3(0, 0.4, 0))
	var s := G.folk.squad
	s.mates.clear()
	var v: Dictionary = G.folk.around(o, 2)[0]
	for i in jobs.size():
		s.mates.append({"village": v.id, "index": 40 + i, "name": "Мирон%d" % i, "trade": jobs[i][0], "role": "", "job": jobs[i][1], "work": "hunter", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "at": G.arr(o), "post": G.arr(o), "since": G.sky.time, "near": G.sky.time})
	await t.sec(1.5)
	s.make_camp(o + Vector3(5, 0, 0))
	for i in jobs.size():
		s.mates[i].job = jobs[i][1]
	return s


func _s(t: Node) -> void:
	G.sky.time = floorf(G.sky.time) + 0.30
	var s := await _camp(t, [["cook", "own"], ["build", "own"], ["wood", "log"], ["mine", "stone"], ["build", "plank"], ["hunt", "stock"], ["mine", "own"], ["wood", "plant"]])
	s.store = {"log": 8, "bread": 40, "meat": 4, "fiber": 6}
	await _live(t, 60.0, func() -> void:
		for m: Dictionary in s.mates:
			m.near = G.sky.time
			m.fed = G.sky.time)
	print("    запас ", s.store)
	s.mates.clear()
	s.camp = {}


func _g(t: Node) -> void:
	await _gang(t, "wander")


func _k(t: Node) -> void:
	await _gang(t, "ship")


func _gang(t: Node, kind: String) -> void:
	var N := G.folk.gang
	N.list.clear()
	var ok := false
	for v in G.folk.around(G.player.global_position, 6):
		for i in 12:
			var c := Gang.camp_for(v.p, 70.0, 190.0)
			if c != Vector3.INF and N.start(v, kind, c):
				ok = true
				break
		if ok:
			break
	t.ok(ok, "артель собралась: %s" % kind)
	if not ok:
		return
	var b: Gang.Band = N.list[-1]
	b.move = G.sky.time + 99.0
	G.sky.time = floorf(G.sky.time) + 0.30
	await t.stand(t.ground(b.at.x + 7.0, b.at.z + 6.0) + Vector3(0, 0.6, 0))
	await t.sec(3.0)
	await _live(t, 45.0)
	b.close()
	N.list.clear()


func _l(t: Node) -> void:
	var L := G.folk.lumber
	var v: Dictionary = {}
	var c := {}
	for q in G.folk.around(G.player.global_position, 4):
		if int(q.pop) > 5 and not q.has("empty"):
			c = L.start(q)
			if not c.is_empty():
				v = q
				break
	t.ok(not c.is_empty(), "лесорубы ушли в лес")
	if c.is_empty():
		return
	G.sky.time = floorf(G.sky.time) + 0.30
	var at := G.vec(c.at)
	await t.stand(t.ground(at.x + 6.0, at.z + 5.0) + Vector3(0, 0.6, 0))
	await t.sec(3.0)
	await _live(t, 35.0)
	L.list.clear()
