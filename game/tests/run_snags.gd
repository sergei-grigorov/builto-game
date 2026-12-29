extends RefCounted
## Косяки деревни со снимков. m - мельница: мешки на полу и в стене нет просветов, g - гряды сходят в землю и растения на них
## стоят, t - туша зверя: убитого жителем убирают, убитого игроком ждут, j - дом у острога: брёвен столько, сколько в чертеже,
## и нарисованы все: после подхода, постройки и починки острога и после загрузки.
## r - крыши: сквозь скат не видно неба.

var T: Node
var P: Player


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	P = G.player
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "mgtjr"
	for c: String in only:
		await call("_" + c, seed_v)


## Снимок с точки eye на точку at.
func _look(eye: Vector3, at: Vector3, name: String) -> void:
	P.set_physics_process(false)
	P.global_position = eye - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	var d := at - eye
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(d.normalized().y)
	await T.sec(1.2)
	await T.shot(name)
	P.set_physics_process(true)


# --- мельница


func _m(_s: int) -> void:
	var at: Vector3 = load("res://tests/run_public.gd").new()._flat(P.global_position)
	await T.put(at + Vector3(0, 1.0, -30.0))
	await T.sec(4.0)
	for k: String in ["windmill", "windmill_post", "watermill"]:
		if not Publics.T.has(k):
			continue
		var f := Transform3D(Basis.IDENTITY, at)
		var made := Publics.stand(k, f, "wood")
		await T.sec(1.0)
		var all: Array[Build.Piece] = []
		for id: int in made.ids:
			if G.build.parts.has(id):
				all.append(G.build.parts[id])
		var sand := all.filter(func(p: Build.Piece) -> bool: return p.item == "sandbag").size()
		var bags := all.filter(func(p: Build.Piece) -> bool: return str(p.data.get("nook", "")).begins_with("sacks"))
		T.ok(sand == 0 and not bags.is_empty(), "%s: мешков с песком %d, с зерном куч %d" % [k, sand, bags.size()])
		for p: Build.Piece in bags:
			var low := p.xf.origin - Vector3(0, p.size.y * 0.5, 0)
			var gap := 9.0
			for q in all:
				var box := q.xf * AABB(-q.size * 0.5, q.size)
				if q != p and low.x > box.position.x and low.x < box.end.x and low.z > box.position.z and low.z < box.end.z and box.end.y < low.y + 0.1:
					gap = minf(gap, absf(low.y - box.end.y))
			T.ok(gap < 0.04 and Nooks.title(p.data.nook).to_lower().contains("зерн"), "%s: «%s», до пола %.2f м" % [k, Nooks.title(p.data.nook), gap])
		var seen := _chinks(all)
		T.ok(int(seen[0]) == 0 and (int(seen[1]) > 0 or k == "watermill"), "%s: сквозных просветов %d на %d стыках досок" % [k, seen[0], seen[1]])
		if not bags.is_empty():
			var c: Vector3 = bags[0].xf.origin
			await _look(Vector3(lerpf(c.x, at.x, 0.9), c.y + 1.2, lerpf(c.z, at.z, 0.9)), c, "snag_%s_sacks" % k)
		await _look(made.inside, made.look, "snag_%s_in" % k)
		for id: int in made.ids:
			G.build.remove(id)
		await T.sec(0.5)


## Где сходятся углами четыре доски одной стены, луч насквозь должен во что-то попасть. Отдаёт [дыр, стыков].
func _chinks(all: Array[Build.Piece]) -> Array:
	var tri := G.mesh("p_plank").generate_triangle_mesh()
	var ends := []
	for p in all:
		if p.item != "plank" or p.size.y > 0.1 or p.size.z < 0.3 or absf(p.xf.basis.y.y) > 0.3:
			continue
		for x: float in [-0.5, 0.5]:
			for z: float in [-0.5, 0.5]:
				ends.append([p.xf * Vector3(p.size.x * x, 0, p.size.z * z), p])
	var done := {}
	var holes := 0
	for e: Array in ends:
		var n: Vector3 = (e[1] as Build.Piece).xf.basis.y.normalized()
		var near := ends.filter(func(o: Array) -> bool: return (o[0] as Vector3).distance_to(e[0]) < 0.13 and absf(((o[1] as Build.Piece).xf.basis.y.normalized()).dot(n)) > 0.98)
		var who := {}
		var mid := Vector3.ZERO
		for o: Array in near:
			who[(o[1] as Build.Piece).id] = o[1]
			mid += o[0]
		if who.size() < 4 or near.size() != 4:
			continue
		mid /= 4.0
		var key := Vector3i((mid * 50.0).round())
		if done.has(key):
			continue
		done[key] = true
		var side := n.cross(Vector3.UP).normalized()
		for off: Vector2 in [Vector2.ZERO, Vector2(0.008, 0), Vector2(-0.008, 0), Vector2(0, 0.008), Vector2(0, -0.008)]:
			var o := mid + side * off.x + Vector3.UP * off.y
			var hit := false
			for p: Build.Piece in who.values():
				var inv := G.build.visual_xf(p).affine_inverse()
				var from := inv * (o + n * 0.4)
				var to := inv * (o - n * 0.4)
				var got: Dictionary = tri.intersect_segment(from, to)
				if not got.is_empty():
					hit = true
					break
			if not hit:
				holes += 1
				break
	return [holes, done.size()]


# --- гряды


func _g(_s: int) -> void:
	var v: Dictionary = {}
	var a: Array = []
	for q: Dictionary in G.folk.around(P.global_position, 9):
		if q.get("wild", false) or q.has("empty"):
			continue
		G.folk.quarter.lay_out(q)
		for b: Array in q.get("acres", []):
			if int(b[5]) == 1 and _cabbages(b):
				v = q
				a = b
				break
		if not a.is_empty():
			break
	T.ok(not a.is_empty(), "поле с капустой нашлось")
	if a.is_empty():
		return
	var c := Vector3(a[0], G.world.height(a[0], a[1]), a[1])
	await T.stand(c + Vector3(0, 0.6, 0))
	await T.sec(6.0)
	var soil := Acres.soil(a, Vector3.ZERO)
	var open := _rim(soil)
	var worst := -9.0
	for p: Vector3 in open:
		worst = maxf(worst, p.y - G.world.height(p.x, p.z))
	T.ok(not open.is_empty() and worst < -0.2, "край гряды в земле: самое высокое место %.2f м от её верха, краёв %d" % [worst, open.size()])
	var tri := soil.generate_triangle_mesh()
	var hang := 0
	var roots := 0
	var got := PackedVector3Array()
	var most := 0
	for q: Array in Acres.patches(a):
		var one := Acres.crop(a, q, Vector3.ZERO).get_faces()
		one.append_array(Acres.plants(a, q, Vector3.ZERO).get_faces())
		most = maxi(most, one.size() / 3)
		got.append_array(one)
	T.ok(most > 0 and most < 6000, "кусок посева под ногами: граней %d, не больше 6000" % most)
	for p in got:
		if p.y - G.world.height(p.x, p.z) > 0.275:
			continue
		roots += 1
		var hit: Dictionary = tri.intersect_segment(p + Vector3(0, 0.6, 0), p - Vector3(0, 1.0, 0))
		if hit.is_empty() or (hit.position as Vector3).y < p.y - 0.12:
			hang += 1
	T.ok(roots > 0 and hang == 0, "растения стоят на гряде: точек у корня %d, висит %d" % [roots, hang])
	print("  граней: земля %d, растения %d" % [soil.get_faces().size() / 3, got.size() / 3])
	# Снимок с торца гряд, как у пользователя, и сбоку вплотную.
	var f := Transform3D(Basis(Vector3.UP, a[2]), Vector3(a[0], 0, a[1]))
	var x := _row(a)
	for e: Array in [[Vector3(x + 0.4, 0, float(a[4]) * 0.5 + 1.2), Vector3(x, 0, float(a[4]) * 0.5 - 2.6), "end"], [Vector3(x + 1.5, 0, 1.2), Vector3(x, 0, 0), "side"], [Vector3(x + 1.0, 0, -float(a[4]) * 0.5 + 0.2), Vector3(x, 0, -float(a[4]) * 0.5 + 1.8), "tip"]]:
		var eye: Vector3 = f * (e[0] as Vector3)
		var at: Vector3 = f * (e[1] as Vector3)
		eye.y = G.world.height(eye.x, eye.z) + 1.6
		at.y = G.world.height(at.x, at.z) + 0.2
		await _look(eye, at, "snag_beds_%s" % e[2])


func _cabbages(a: Array) -> bool:
	for i in maxi(1, roundi(float(a[3]) / 7.0)):
		if absi(hash([a[0], i])) % Acres.CROP.size() == 1:
			return true
	return false


## Середина клина с капустой поперёк поля.
func _row(a: Array) -> float:
	var n := maxi(1, roundi(float(a[3]) / 7.0))
	for i in n:
		if absi(hash([a[0], i])) % Acres.CROP.size() == 1:
			return -float(a[3]) * 0.5 + (i + 0.5) * float(a[3]) / n
	return 0.0


## Точки краёв сетки: рёбра, у которых грань только с одной стороны.
func _rim(m: ArrayMesh) -> PackedVector3Array:
	var n := {}
	var f := m.get_faces()
	for i in range(0, f.size(), 3):
		for e in 3:
			var a := Vector3i((f[i + e] * 1000.0).round())
			var b := Vector3i((f[i + (e + 1) % 3] * 1000.0).round())
			if a == b:
				continue
			var k := [a, b] if a < b else [b, a]
			n[k] = int(n.get(k, 0)) + 1
	var out := PackedVector3Array()
	for k: Array in n:
		if int(n[k]) == 1:
			out.append(Vector3(k[0]) / 1000.0)
			out.append(Vector3(k[1]) / 1000.0)
	return out


# --- туши


func _t(_s: int) -> void:
	var v: Dictionary = load("res://tests/run_towns.gd").alive(8, func(q: Dictionary) -> bool: return q.style != "tent")
	await T.stand(T.ground(v.p.x + 9, v.p.z + 12) + Vector3(0, 0.6, 0))
	var men := func() -> Array: return G.folk.people.filter(func(q: Person) -> bool: return is_instance_valid(q) and q.village == v and q.brain == null and not q.kid)
	T.ok(await T.till(func() -> bool: return is_instance_valid(v.get("crew")) and (men.call() as Array).size() > 2, 40.0), "жители на месте")
	G.player.home = Vector3.INF
	G.sky.time = floorf(G.sky.time) + 0.40
	v.food = 2.0 * Larder.eaters(v)
	var fare: Object = load("res://tests/run_fare.gd").new()
	var spots: Array[Vector3] = [fare._spot(T, v, 0.6, 9.0), fare._spot(T, v, 2.6, 11.0), fare._spot(T, v, 4.6, 10.0)]
	await T.stand(T.ground(v.fire.x + 5, v.fire.z + 5) + Vector3(0, 0.5, 0))
	var ids := []
	for i in 3:
		var c: Creature = G.fauna.add("boar", spots[i] + Vector3(0, 0.2, 0))
		c.hurt(9999.0, c.global_position + Vector3(1, 0, 0), P if i == 2 else (men.call() as Array)[0])
		ids.append(c.get_instance_id())
	var rep := int(v.get("rep", 0))
	var was := float(v.food)
	var full := (instance_from_id(ids[2]) as Creature).meat_left
	await T.sec(5.0)
	var c0 := instance_from_id(ids[0]) as Creature
	if c0:
		await _look(c0.global_position + Vector3(3.0, 1.9, 3.0), c0.global_position + Vector3(0, 0.3, 0), "snag_boar")
	Engine.time_scale = 2.0
	var cut := [false]
	var gone: bool = await T.till(func() -> bool:
		cut[0] = cut[0] or (men.call() as Array).any(func(q: Person) -> bool: return not q._steps.is_empty() and q._on and q._steps[0].do == "cut" and q._steps[0].has("fare"))
		return not is_instance_id_valid(ids[0]) and not is_instance_id_valid(ids[1]), 150.0)
	T.ok(gone and cut[0], "две туши, убитые жителями, разделали и унесли: %s, видели за разделкой: %s" % [gone, cut[0]])
	Engine.time_scale = 1.0
	T.ok(float(v.food) > was, "мясо в общем запасе: %.1f -> %.1f" % [was, float(v.food)])
	T.ok(int(v.get("rep", 0)) == rep, "игроку за чужого зверя ни спасибо, ни имени: %d -> %d" % [rep, int(v.get("rep", 0))])
	var mine := instance_from_id(ids[2]) as Creature
	T.ok(mine != null and mine.meat_left == full, "добыча игрока лежит, где упала")


# --- дом у острога


func _j(seed_v: int) -> void:
	var v: Dictionary = {}
	for q: Dictionary in G.folk.around(P.global_position, 9):
		if q.style == "wood" and not q.get("wild", false) and not q.has("empty") and not q.get("city", false) and not Fate.holds(q) and Fate.birth(q) in [1, 2]:
			v = q
			break
	T.ok(not v.is_empty(), "деревянное село нашлось")
	if v.is_empty():
		return
	Ages.hurry(v)
	await T.stand(T.ground(v.p.x + 6, v.p.z + 8) + Vector3(0, 0.6, 0))
	await T.till(func() -> bool: return v.get("fire") != null, 40.0)
	var id: String = v.id
	# Подошли издали: дом был моделью и стал настоящим.
	var one := await _house(id)
	T.ok(one >= 0, "сруб рядом стал настоящим")
	if one < 0:
		return
	await _count(id, "после подхода издали")
	one = await _house(id)  # пока обходили остальных, этот мог свернуться и сейчас раскладывается заново
	T.ok(one >= 0, "сруб снова рядом")
	if one < 0:
		return
	var town: Quarter.Town = G.folk.quarter.towns[id]
	var r: Dictionary = town.real[one]
	# Острог вплотную к дому: напротив окна, до стены меньше полушага.
	var best := Vector3.INF
	var yaw := 0.0
	var most := 0
	for i in 72:
		var l: Array = town.v.lots[one]
		var c := Vector3(l[0], 0, l[2])
		var d := Vector3(cos(i * TAU / 72.0), 0, sin(i * TAU / 72.0))
		for far in 40:
			var o := c + d * (4.0 + far * 0.25)
			o.y = G.world.height(o.x, o.z)
			var clear := true
			for k: int in r.ids:
				var p: Build.Piece = G.build.parts.get(k)
				if p and G.flat(p.xf.origin - o).length() < 3.4:
					clear = false
					break
			if not clear:
				continue
			var n := Array(G.build.structure.near(o + Vector3(0, 1.0, 0), 4.2)).filter(func(k: int) -> bool: return k in r.ids and (G.build.parts[k] as Build.Piece).item == "log").size()
			if n > most:
				most = n
				best = o
				yaw = atan2(d.x, d.z)
			break
	T.ok(most > 0, "место острога у дома: брёвен дома в досягаемости %d" % most)
	if most == 0:
		return
	v.prison = [G.arr(best), yaw]
	T.ok(G.folk.jail.lock(v), "острог поставлен")
	await T.sec(3.0)
	await _house(id)
	await _count(id, "после постройки острога")
	var l: Array = town.v.lots[one]
	var out := Vector3(best.x - l[0], 0, best.z - l[2]).normalized()
	await _look(best + out.rotated(Vector3.UP, 0.9) * 8.0 + Vector3(0, 2.4, 0), Vector3(l[0], best.y + 1.4, l[2]), "snag_jail_house")
	if G.folk.jail.on.is_empty():
		# Пока обходили срубы, срок кончился: запираем снова, чинить надо живой острог.
		T.ok(G.folk.jail.lock(v), "острог заперт снова")
		await T.sec(3.0)
	# Острог обобрали больше чем наполовину: его ставят заново.
	var no := 0
	for k: int in (G.folk.jail.on.ids as Array).duplicate():
		if G.build.parts.has(k) and no % 3 != 0:
			G.build.remove(k)
		no += 1
	G.folk.jail._raise()
	await T.sec(10.0)
	var at := P.global_position
	G.folk.jail.on = {}  # узника от срубов уводят обратно в острог: считать их надо вольным
	await _count(id, "после починки острога")
	await T._again(seed_v)
	P = G.player
	await T.stand(at + Vector3(0, 0.6, 0))
	await _house(id)
	await _count(id, "после загрузки")


## Ближний сруб, у которого встали все детали: номер участка.
func _house(id: String) -> int:
	var got := [-1]
	await T.till(func() -> bool:
		var t: Quarter.Town = G.folk.quarter.towns.get(id)
		if t == null:
			return false
		var bd := 1e9
		for i: int in t.real:
			var l: Array = t.v.lots[i]
			var d := G.flat(P.global_position).distance_to(Vector2(l[0], l[2]))
			if t.real[i].done and (t.real[i].ids as Array).any(func(k: int) -> bool: return G.build.parts.has(k) and (G.build.parts[k] as Build.Piece).item == "log") and d < bd:
				bd = d
				got[0] = i
		return got[0] >= 0, 60.0)
	await T.sec(4.0)
	return got[0]


var _were := {}  # дом -> сколько в нём было брёвен, когда его увидели впервые


## Дом дальше шестнадцати метров стоит моделью: к каждому подходим вплотную и ждём деталей. Отдаёт, показался ли.
func _visit(t: Quarter.Town, i: int) -> bool:
	var l: Array = t.v.lots[i]
	var o := Quarter.xf(l) * Vector3(0, 0, -Quarter.size_of(l[4]).y * 0.5 - 3.5)
	await T.stand(T.ground(o.x, o.z) + Vector3(0, 0.6, 0))
	var ok: bool = await T.till(func() -> bool: return t.real.has(i) and t.real[i].done and t.real[i].get("seen", false), 40.0)
	await T.sec(2.0)
	return ok and t.real.has(i)


## По каждому настоящему дому: брёвен прежде, теперь и нарисованных.
func _count(id: String, when: String) -> void:
	var t: Quarter.Town = G.folk.quarter.towns[id]
	var stood := P.global_position
	var missed: Array[int] = []
	var bad: Array[String] = []
	var houses := 0
	var logs := 0
	var rs := {}
	var blind: Array[String] = []
	var seen := 0
	for i: int in t.real.keys():
		if not await _visit(t, i):
			if int(t.v.lots[i][6]) == 2:
				print("   дом %d тронут и живёт сам по себе" % i)
				continue
			var q: Dictionary = t.real.get(i, {})
			print("   дом %d: раскрыт %s, разложен %s, просили показать %s, прячется %s, до стены %.1f; %s" % [i, not q.is_empty(), q.get("done", false), q.has("asked"), q.has("hiding"), Quarter._gap(t.v.lots[i], P.global_position) - 4.0, G.folk.quarter.why(t, i)])
			missed.append(i)
			continue
		var r: Dictionary = t.real[i]
		rs.clear()
		var lost := 0  # номер у дома есть, а детали уже нет
		for k: int in r.ids:
			lost += int(not G.build.parts.has(k))
		var have := 0
		for k: int in r.ids:
			var p: Build.Piece = G.build.parts.get(k)
			if p and p.item == "log":
				have += 1
				rs[p.den] = true
		# Подробность участку назначают сразу, а картинку под неё складывают потом: сличать их можно, когда всё дорисовано.
		if not await T.till(func() -> bool: return rs.keys().all(_drawn_up), 25.0):
			blind.append("дом %d не дорисован за 25 с: %s" % [i, "; ".join(rs.keys().filter(func(k: Vector3i) -> bool: return not _drawn_up(k)).map(_stuck))])
		seen += _drawn(rs, blind)
		var need: int = _were.get_or_add(i, have)
		if need == 0:
			continue
		houses += 1
		logs += have
		if have != need or lost > 0:
			bad.append("дом %d: было брёвен %d, стоит %d, пропало деталей %d" % [i, need, have, lost])
	await T.stand(stood)
	T.ok(missed.is_empty(), "%s: каждый раскрытый дом вблизи показан деталями, не показаны %s" % [when, missed])
	T.ok(houses > 0 and bad.is_empty(), "%s: домов %d, брёвен %d%s" % [when, houses, logs, "" if bad.is_empty() else ", " + "; ".join(bad)])
	T.ok(seen > 0 and blind.is_empty(), "%s: нарисованы все %d%s" % [when, seen, "" if blind.is_empty() else ", " + "; ".join(blind.slice(0, 6))])


## Чего ждёт участок.
func _stuck(k: Vector3i) -> String:
	var B := G.build
	var r: Dictionary = B._regions[k]
	var h: Dictionary = B._held.get(k, {})
	var raw := (h.get("nodes", []) as Array).filter(func(n: Variant) -> bool: return is_instance_valid(n) and n is Fitted and (n as Fitted).raw).size()
	return "%s грязен %s, в очереди %s, держат %s (готов к подмене %s, нерезаных %d), собирают %s, подмена %s, просыпается %s, просят %s, показан %s, до него %.1f, правка %d, живёт %s, подмен в деле %d" % [k, r.dirty, B._todo.has(k), not h.is_empty(), h.has("set"), raw, B._slow.get("k", "-"), r.has("swap"), r.has("waking"), r.get("want", false), r.get("seen", false), B._region_dist(k), int(r.rev), r.live, B._swaps.size()]


## Стоит ли на участке картинка той подробности, какая ему назначена.
func _drawn_up(k: Vector3i) -> bool:
	var B := G.build
	var r: Dictionary = B._regions.get(k, {})
	return r.is_empty() or not r.dirty and not B._held.has(k) and (B._slow.is_empty() or B._slow.k != k)


## Сколько брёвен в этих картинках; чего не хватает - в blind.
func _drawn(rs: Dictionary, blind: Array[String]) -> int:
	var seen := 0
	for k: Vector3i in rs:
		var r: Dictionary = G.build._regions[k]
		if not r.live or not r.get("seen", false):
			blind.append("участок %s не показан" % k)
			continue
		var tinted: bool = r.get("paint", false) or (r.ids as Array).any(func(q: int) -> bool: return (G.build.parts[q] as Build.Piece).data.has("paint") or (G.build.parts[q] as Build.Piece).data.has("back"))
		var want := {}
		for q: int in r.ids:
			var p: Build.Piece = G.build.parts[q]
			if p.item != "log" or Shaped.of(p.data):
				continue
			if Notch.of(p.data):
				var h: Array = (r.get("hewn", {}) as Dictionary).get(p.id, [])
				if h.is_empty() or not (h[0] as Node3D).visible:
					blind.append("рубленое %d" % p.id)
				seen += 1
				continue
			var look: Array = G.build._look(p, r.lod, r.get("clad", true), tinted)
			for e: Array in look:
				if not (e[0] as String).begins_with("~"):
					want[e[0]] = int(want.get(e[0], 0)) + (e[1] as PackedFloat32Array).size() / (16 if tinted else 12)
			seen += 1
		for m: String in want:
			var n: MultiMeshInstance3D = r.mm.get(m)
			if n == null or not n.visible or n.multimesh.instance_count < int(want[m]):
				blind.append("%s %s: надо %d, нарисовано %d" % [k, m, want[m], n.multimesh.instance_count if n else 0])
	return seen


## Вальмовые крыши: сквозь скат нигде не видно неба, ни у рёбер, ни у конька.
func _r(_s: int) -> void:
	for q: Array in [[13.6, 7.6, 3.4, 0.6], [12.0, 7.6, 4.4, 0.6], [3.4, 3.4, 2.1, 0.4], [6.4, 6.0, 2.3, 0.4], [15.9, 6.9, 3.0, 0.45]]:
		var k := Publics.Kit_.new("wood")
		k.hip(Vector3.ZERO, q[0], q[1], q[2], "roof", q[3])
		var cover := k.out.filter(func(p: Array) -> bool: return p[0] == k.mat("roof"))
		var bad := 0
		var all := 0
		var at := Vector3.ZERO
		for i in 60:
			for j in 60:
				var x: float = ((i + 0.5) / 60.0 - 0.5) * q[0]
				var z: float = ((j + 0.5) / 60.0 - 0.5) * q[1]
				all += 1
				# Отвесная черта снизу вверх: хоть одна полоса кровли должна её пересечь.
				var hit := cover.any(func(p: Array) -> bool:
					var inv := (p[1] as Transform3D).affine_inverse()
					return AABB(-(p[2] as Vector3) * 0.5, p[2]).intersects_segment(inv * Vector3(x, -1.0, z), inv * Vector3(x, 9.0, z)) != null)
				if not hit:
					bad += 1
					at = Vector3(x, 0, z)
		T.ok(bad == 0, "крыша %.1f x %.1f: точек без кровли %d из %d, например %s" % [q[0], q[1], bad, all, at.snappedf(0.1)])
