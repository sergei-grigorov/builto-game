extends RefCounted
## Наведение: луч в видимую грань предмета находит сам предмет, а не землю под ним. Туши (c), мебель и постройки (b), колодец (w),
## лежащие вещи (l), растения (f), огонь и печи (o). Точки берём прямо с моделей, поэтому новый предмет проверится сам.

var P: Player
var t: Node
var rng := RandomNumberGenerator.new()


func run(node: Node, seed_v: int) -> void:
	t = node
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	P = G.player
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	rng.seed = 5
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "cblfow"
	_home = G.folk.around(P.global_position, 1)[0]
	await _away()
	var o: Vector3 = await Y._flat(t)
	P.set_physics_process(false)
	await t.put(o + Vector3(0, 0.3, 6.0))
	if only.contains("c"):
		await _beasts(o)
	if only.contains("b"):
		await _pieces(o)
	if only.contains("l"):
		await _things(o)
	if only.contains("o"):
		await _fires(o)
	if only.contains("f"):
		await _plants()
	if only.contains("w"):
		await _well()
	if only.contains("g"):
		await _ground()


var _home := {}
var _veiled := 0  # лучей, что честно упёрлись в стоящего ближе человека


## Ровное место подальше от деревень: у околицы люди ходят прямо между глазом и предметом.
func _away() -> void:
	var at := P.global_position
	for i in 700:
		var q := at + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * sqrt(i) * 12.0
		var h := G.world.height(q.x, q.z)
		if h < 2.0 or G.folk.around(q, 1).any(func(v: Dictionary) -> bool: return G.flat(v.p - q).length() < 120.0):
			continue
		var bad := 0.0
		for k in 12:
			bad = maxf(bad, absf(G.world.height(q.x + cos(k * TAU / 12.0) * 6.0, q.z + sin(k * TAU / 12.0) * 6.0) - h))
		if bad < 0.22:
			await t.put(Vector3(q.x, h + 1.0, q.z))
			return
	print("    ровного места вдали от деревень нет: смотрим у околицы")


## Видно ли на этом луче самого человека раньше предмета: подробное тело, то, что на экране, а не столбик столкновений.
func _covers(q: Person, eye: Vector3, dir: Vector3, near: float) -> bool:
	var form := Sight.shell(q._sk.still(q._sk.fine()))
	var side := dir.cross(Vector3.UP).normalized() * 0.05
	var up := side.cross(dir).normalized() * 0.05
	for off: Vector3 in [Vector3.ZERO, side, -side, up, -up]:
		if not Sight.cross(eye + off, eye + off + dir * near, form, q._sk.global_transform).is_empty():
			return true
	return false


## Сколько лучей в видимые грани нашли то, что нужно. meshes - [[сетка или грани, где]], right - узнаёт ответ.
func _shoot(meshes: Array, right: Callable, n := 26, side := INF) -> Array:
	var all := 0
	var good := 0
	var wrong := {}
	var box := AABB()
	var tri := []
	for q: Array in meshes:
		if q[0] == null:
			continue
		var f: PackedVector3Array = q[0] if q[0] is PackedVector3Array else (q[0] as Mesh).get_faces()
		var form := Sight.shell(f)
		if form.is_empty():
			continue
		var xf: Transform3D = q[1]
		var b := xf * (form[1] as AABB)
		box = b if tri.is_empty() else box.merge(b)
		tri.append([f, xf, form])
	if tri.is_empty():
		return [0, 0, "нет граней"]
	var c := box.get_center()
	for i in n * 6:
		if all >= n:
			break
		var q: Array = tri[rng.randi() % tri.size()]
		var f: PackedVector3Array = q[0]
		if f.is_empty():
			continue
		var k := (rng.randi() % (f.size() / 3)) * 3
		var p: Vector3 = (q[1] as Transform3D) * ((f[k] + f[k + 1] + f[k + 2]) / 3.0)
		var a := rng.randf() * TAU if side == INF else side + rng.randf_range(-0.2, 0.2)
		var eye := Vector3(c.x + cos(a) * 1.9, G.world.top(c.x, c.z) + 1.62, c.z + sin(a) * 1.9)
		var dir := (p - eye).normalized()
		# Что видно на этом луче первым: своя грань. Если её закрыла земля - точка не считается.
		var near := 1e9
		for m: Array in tri:
			var h := Sight.cross(eye, eye + dir * Acts.REACH, m[2], m[1])
			if not h.is_empty():
				near = minf(near, eye.distance_to(h.position))
		if near > Acts.REACH - 0.05:
			continue
		var g := G.ray(eye, eye + dir * near, G.LAYER_TERRAIN)
		if not g.is_empty():
			continue
		var got: Dictionary = P.acts.see(eye, dir)
		if got.get("collider") is Person and _covers(got.collider, eye, dir, near):
			_veiled += 1  # человек и правда стоит ближе, и видно его
			continue
		all += 1
		if right.call(got):
			good += 1
		else:
			var w := _name(got)
			wrong[w] = int(wrong.get(w, 0)) + 1
	return [good, all, str(wrong)]


func _name(h: Dictionary) -> String:
	if h.is_empty():
		return "мимо"
	if h.has("plant"):
		return FloraDefs.LIST[h.plant.k].n
	var c: Object = h.collider
	var p := G.build.piece_at(c, h.shape) if c is StaticBody3D else null
	return p.item if p else (c as LooseItem).st.id if c is LooseItem else (c as Creature).kind if c is Creature else "земля" if c.collision_layer & G.LAYER_TERRAIN else c.get_class()


func _told(what: String, bad: Dictionary, sum: Array, floor_k := 0.97) -> void:
	for k: String in bad:
		print("      ", what, " ", k, ": ", bad[k])
	t.ok(sum[1] > 0 and float(sum[0]) / maxf(1.0, sum[1]) >= floor_k and bad.is_empty(), "%s: лучей %d, верных %d" % [what, sum[1], sum[0]])


func _note(k: String, r: Array, bad: Dictionary, sum: Array, need := 0.90) -> void:
	sum[0] += r[0]
	sum[1] += r[1]
	if r[1] < 3 or float(r[0]) / r[1] < need:
		bad[k] = r


func _beasts(o: Vector3) -> void:
	var bad := {}
	var sum := [0, 0]
	for kind: String in Species.ALL:
		if not G.meta.animals.has(kind):
			continue
		for stage in 3:
			var full := Remains.full(kind)
			if stage == 2 and int(Species.ALL[kind].get("bone", 0)) <= 0:
				continue
			G.fauna.lay({"kind": kind, "bare": stage > 0, "meat": [full, maxi(1, full / 2), 0][stage]}, o + Vector3(0, 0.05, 0), 0.7)
			var c: Creature = G.fauna.list[-1]
			await t.sec(2.4)
			for i in 3:
				c.look()  # грани новой туши считает рабочий поток: первый взгляд их спрашивает, ответ - через кадр-другой
				await t.sec(0.1)
			var form := []
			if stage < 2:
				form.append([c._sk.still(c._sk.mi.mesh), c._sk.global_transform])
			var bones := c._sk.get_node_or_null("Bones") as MeshInstance3D
			if bones:
				form.append([bones.mesh, bones.global_transform])
			_note("%s %d" % [kind, stage], _shoot(form, func(h: Dictionary) -> bool: return h.get("collider") == c), bad, sum)
			c.queue_free()
			await t.get_tree().process_frame
	_told("туши", bad, sum)


func _pieces(o: Vector3) -> void:
	var bad := {}
	var sum := [0, 0]
	var skip := ["window", "door", "shutter", "lashed", "pulley"]
	for id: String in Items.all:
		var d: Dictionary = Items.all[id]
		if not d.has("part") or not d.part.get("real", false) or d.part.get("ship", false) or d.has("fit") or id in skip or Lamps.has(id):
			continue
		var s: Vector3 = d.part.size
		var pid := G.build.add(id, Transform3D(Basis.IDENTITY, o + Vector3(0, s.y * 0.5 + (1.0 if d.part.mesh in Build.MID else 0.0), 0)), s, {})
		var p: Build.Piece = G.build.parts.get(pid)
		await t.get_tree().physics_frame
		await t.get_tree().physics_frame
		if p == null or p.body == null:
			continue
		var m := G.mesh(p.mesh)
		if m == null:
			continue
		await t.till(func() -> bool: return not Sight.faces(m).is_empty(), 1.0)
		_note(id, _shoot([[m, G.build.visual_xf(p)]], func(h: Dictionary) -> bool: return h.has("collider") and G.build.piece_at(h.collider, h.get("shape", 0)) == p), bad, sum)
		if G.build.parts.has(pid):
			G.build.remove(pid)
		await t.get_tree().physics_frame
	_told("мебель и постройки", bad, sum)


func _things(o: Vector3) -> void:
	var bad := {}
	var sum := [0, 0]
	for id: String in Items.all:
		var d: Dictionary = Items.all[id]
		if id in ["carcass", "keel", "rib", "mast", "lograft", "trestle", "bale", "net_cargo", "lashed", Burden.ID] or G.loose.size_of({"id": id, "n": 1}).length() < 0.16:
			continue
		var st := {"id": id, "n": 1}
		var b: LooseItem = G.loose.spawn(st, Transform3D(Basis(Vector3.UP, 0.5), o + Vector3(0, G.loose.size_of(st).y * 0.5 + 0.02, 0)), Vector3.ZERO)
		b.freeze = true
		await t.get_tree().physics_frame
		await t.get_tree().physics_frame
		if not is_instance_valid(b) or b._mi == null or b._mi.mesh == null:
			continue
		Sight.faces(b._mi.mesh)
		await t.till(func() -> bool: return not Sight.faces(b._mi.mesh).is_empty(), 1.0)
		_note(id, _shoot([[b._mi.mesh, b._mi.global_transform]], func(h: Dictionary) -> bool: return h.get("collider") == b, 14), bad, sum, 0.7)
		b.queue_free()
		await t.get_tree().physics_frame
	_told("лежащие вещи", bad, sum)


func _fires(o: Vector3) -> void:
	var bad := {}
	var sum := [0, 0]
	for id: String in Items.all:
		if not Items.all[id].has("fire"):
			continue
		var f := G.fires.make(o, Items.all[id].fire, 0.4)
		f.rebuild()
		await t.get_tree().physics_frame
		await t.get_tree().physics_frame
		var form := []
		for n: Node in f.find_children("*", "MeshInstance3D", true, false):
			var m := n as MeshInstance3D
			if m != f._pipe and m.is_visible_in_tree() and m.material_override == G.mat("solid"):
				form.append([m.mesh, m.global_transform])
		_note(id, _shoot(form, func(h: Dictionary) -> bool: return h.get("collider") == f), bad, sum)
		G.fires.drop(f)
		await t.get_tree().physics_frame
	_told("огонь и печи", bad, sum)


func _plants() -> void:
	var bad := {}
	var sum := [0, 0]
	var seen := {}
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			var d: Dictionary = FloraDefs.LIST[it.k]
			if d.t in ["bush", "berry", "pick", "rock"] and not seen.has(it.k) and not d.has("float") and G.world.water_level(it.p.x, it.p.z) < -900.0:
				seen[it.k] = it
	for k: int in seen:
		var it: Dictionary = seen[k]
		var d: Dictionary = FloraDefs.LIST[k]
		if d.t == "rock" and (float(d.r) * float(it.s) > 1.2 or d.has("h")):
			continue
		await t.stand(it.p + Vector3(5.0, 0.6, 0))
		await t.sec(0.5)
		# Подошли - клетка могла перестроиться: берём растение таким, каким оно стоит теперь.
		var now: Array = G.flora._near.get(Flora.cell(it.p), {}).get("items", []).filter(func(q: Dictionary) -> bool: return q.id == it.id)
		if now.is_empty():
			print("      не выросло здесь: ", d.n)
			continue
		it = now[0]
		var me: String = it.id
		_note(d.n, _shoot([[G.mesh(G.flora._mesh_name(d, it, 0)), Flora.item_xf(it)]], func(h: Dictionary) -> bool:
			if h.has("plant"):
				return h.plant.id == me
			if h.is_empty():
				return false
			if h.collider.collision_layer & G.LAYER_TREE:
				return G.flora.by_body(h.collider, h.shape).get("id", "") == me
			return G.flora.pick_near(h.position, 0.42).get("id", "") == me, 16), bad, sum, 0.8)
	print("      видов рядом: ", seen.size())
	_told("растения", bad, sum, 0.9)


func _well() -> void:
	var v: Dictionary = _home
	var i: int = (v.done as Array).find("well")
	t.ok(i >= 0, "в деревне есть колодец")
	if i < 0:
		return
	var at := G.vec(v.plots[i])
	await t.stand(Vector3(at.x + 2.2, G.world.top(at.x + 2.2, at.z) + 0.4, at.z))
	await t.sec(2.0)
	var w: Build.Piece = null
	for id in G.build.structure.near(at + Vector3(0, 1.4, 0), 2.5):
		var q: Build.Piece = G.build.parts.get(id)
		if q and q.fix == "wellhead":
			w = q
	t.ok(w != null, "ворот стоит")
	if w == null:
		return
	var xf := G.build.visual_xf(w)
	P.set_physics_process(true)
	# Встал дальше вытянутой руки, у края кто-то был: подходит.
	var short := P.eye().distance_to(xf * Vector3(0.35, -1.0, 0.2)) - 2.6
	if short > 0.0:
		P.global_position += ((xf.origin - P.global_position) * Vector3(1, 0, 1)).normalized() * short
		await t.sec(0.4)
	print("      колодец %s, до костра %.0f м, игрок %s, глаза над краем %.1f м" % [at.snappedf(0.1), G.flat(at - (v.fire as Vector3)).length(), P.global_position.snappedf(0.1), P.eye().y - at.y - 0.9])
	for to: Array in [["вода", xf * Vector3(0.35, -1.0, 0.2)], ["ведро", xf * Vector3(0, -0.95, 0.09)], ["вода у края", xf * Vector3(-0.45, -1.0, -0.2)]]:
		await t.aim(to[1])
		var h: Dictionary = P.acts.see(P.eye(), ((to[1] as Vector3) - P.eye()).normalized())
		var hit: Variant = h.get("collider")
		var by: Build.Piece = G.build.piece_at(hit, int(h.shape)) if hit is StaticBody3D and (hit as StaticBody3D).collision_layer & G.LAYER_BUILD else null
		print("      ", to[0], ": ", t.names(), " | до точки %.2f м, взгляд упёрся: %s %s, в %.2f м, высота от края %.2f" % [P.eye().distance_to(to[1]), hit, by.item if by else "", P.eye().distance_to(h.position) if h.has("position") else -1.0, (h.position as Vector3).y - xf.origin.y if h.has("position") else 0.0])
		t.ok(P.acts.label.begins_with(Lang.t("Колодец")) and t.has_act("Попить из ведра") == 0, "смотришь в колодец (%s) - можно попить" % to[0])
	# Цена взгляда посреди деревни: он считается одиннадцать раз в секунду.
	var us := Time.get_ticks_usec()
	for k in 360:
		P.acts.see(P.eye(), Vector3(cos(k * TAU / 90.0), -0.25 - 0.1 * (k % 4), sin(k * TAU / 90.0)).normalized())
	us = Time.get_ticks_usec() - us
	print("      один взгляд: %.2f мс" % (us / 360000.0))
	t.ok(us / 360000.0 < 3.0, "взгляд считается быстро")
	await _past(v)


func _top(p: Vector3) -> Vector3:
	return Vector3(p.x, G.world.top(p.x, p.z), p.z)


## Земля под ногами: на гряде и на улице дёрн снят - названы они иначе, и травы там не нарвать; рядом на лугу всё как было.
func _ground() -> void:
	var v: Dictionary = {}
	for q in G.folk.around(P.global_position, 6):
		await t.put(_top(q.p))
		await t.sec(3.0)
		if not (q.get("acres", []) as Array).filter(func(a: Array) -> bool: return int(a[5]) != 2).is_empty() and not (q.get("ways", []) as Array).is_empty():
			v = q
			break
	t.ok(not v.is_empty(), "деревня с пашней и улицей: %s" % v.get("name", "нет"))
	if v.is_empty():
		return
	P.set_physics_process(true)
	var seen := {}
	for a: Array in v.acres:
		if int(a[5]) == 2 or seen.has("гряда"):
			continue
		var f := Transform3D(Basis(Vector3.UP, a[2]), Vector3(a[0], 0, a[1]))
		for x in range(-6, 7):
			var p := f * Vector3(x * 0.45, 0, 0.5)
			if G.world.road(p.x, p.z) > 0.6 and G.world.material(_top(p) - Vector3(0, 0.18, 0)) == 1:
				seen["гряда"] = p
				break
	for w: Array in v.ways:
		for i in range(0, w.size() - 1, 2):
			var p := Vector3(w[i], 0, w[i + 1])
			if not seen.has("улица") and G.world.road(p.x, p.z) > 0.6 and G.world.material(_top(p) - Vector3(0, 0.18, 0)) == 1 and not Acres.tilled(v, p) and G.build.structure.near(_top(p), 1.6).is_empty():
				seen["улица"] = p
	for i in 400:
		var p: Vector3 = (v.p as Vector3) + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * (30.0 + i * 0.3)
		if not seen.has("луг") and G.world.road(p.x, p.z) < 0.01 and G.world.material(_top(p) - Vector3(0, 0.18, 0)) == 1 and not Acres.tilled(v, p) and G.build.structure.near(_top(p), 2.5).is_empty() and Sight.crop(_top(p), 1.0) == "":
			seen["луг"] = p
	for e: Array in [["гряда", "Грядка", false], ["улица", "Утоптанная земля", false], ["луг", "Дёрн", true]]:
		t.ok(seen.has(e[0]), "место для пробы есть: %s" % e[0])
		if not seen.has(e[0]):
			continue
		for i in Bag.SIZE:
			P.bag.slots[i] = {}
		P.bag.touch()
		var p := _top(seen[e[0]])
		await t.put(p + Vector3(0.5, 0.3, 0.5))
		await t.till(func() -> bool: return not P.acts.see(P.eye(), (p - P.eye()).normalized()).is_empty(), 30.0)  # земля там могла ещё не загустеть
		await t.sec(0.5)
		await t.aim(p)
		print("      ", e[0], " ", p.snappedf(0.1), ": ", P.acts.label, " | ", t.names())
		t.ok(P.acts.label.begins_with(Lang.t(e[1])) and (t.has_act("Нарвать травы") >= 0) == e[2], "%s зовётся «%s», травы %s" % [e[0], e[1], "нарвать можно" if e[2] else "там нет"])


## Бочка за спиной у стоящего человека: видно её сбоку от него - взгляд берёт её, видно его самого - его.
func _past(v: Dictionary) -> void:
	var sum := [0, 0]
	var men := 0
	_veiled = 0
	var s: Vector3 = Items.get_def("barrel").part.size
	for q: Person in G.folk.people.duplicate():
		if men >= 4:
			break
		if not is_instance_valid(q) or q.village != v or q.kid or q.brain != null or not q.state in ["idle", "walk", "work"] or not q._way.is_empty() or q.global_position.distance_to(P.global_position) > 45.0:
			continue
		for k in 8:
			var a := k * TAU / 8.0
			var at := q.global_position - Vector3(cos(a), 0, sin(a)) * 0.75
			at.y = G.world.top(at.x, at.z)
			if absf(at.y - q.global_position.y) > 0.25 or not Person.fits(at) or not Person.fits(at + Vector3(cos(a), 0, sin(a)) * 1.9):
				continue
			men += 1
			q.set_physics_process(false)
			var pid := G.build.add("barrel", Transform3D(Basis.IDENTITY, at + Vector3(0, s.y * 0.5, 0)), s, {})
			var p: Build.Piece = G.build.parts.get(pid)
			await t.get_tree().physics_frame
			await t.get_tree().physics_frame
			for i in 2:
				q.shows(at, at + Vector3.UP)
				await t.sec(0.1)
			var r := _shoot([[G.mesh(p.mesh), G.build.visual_xf(p)]], func(h: Dictionary) -> bool: return h.has("collider") and G.build.piece_at(h.collider, h.get("shape", 0)) == p, 40, a)
			sum[0] += r[0]
			sum[1] += r[1]
			if r[0] < r[1]:
				print("      мимо %s: %s" % [q.pname, r])
			G.build.remove(pid)
			q.set_physics_process(true)
			break
	t.ok(men > 0 and sum[1] > 20 and float(sum[0]) / maxf(1.0, sum[1]) >= 0.97, "мимо стоящего видно бочку за ним: людей %d, лучей %d, верных %d, заслонил собой %d" % [men, sum[1], sum[0], _veiled])
