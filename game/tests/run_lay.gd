extends RefCounted
## «Положить» и жители: штабель без клиньев (s), брёвна у деревни забирают (g), развалины увозят (r), загон обходят (p). Крест-накрест
## вещь ложится поверх, в стену и в проём двери не лезет, бревно в проёме не даёт двери закрыться (x). Киль из кучи внутри дома не
## сделать (k). Глину и утоптанную землю руки копают (d).


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.36
	var P := G.player
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "sgrp"
	var v: Dictionary = G.folk.around(P.global_position, 1)[0]
	if only.contains("s"):
		var o: Vector3 = await Y._flat(t)
		await t.put(o + Vector3(0, 0.3, 1.9))
		await t.sec(2.0)
		for i in Bag.SIZE:
			P.bag.slots[i] = {}
		P.bag.slots[0] = {"id": "log", "n": 3}
		P.bag.sel = 0
		P.bag.touch()
		await t.aim(o)
		print("    ", t.names())
		t.ok(t.has_act("Строить") == 0 and t.has_act("Положить") == 1, "в руке бревно: строить и положить, обе кнопки рядом")
		await t.shot("y_ghost")
		await t.do("Положить")
		await t.sec(0.6)
		var one := _logs()
		t.ok(one.size() == 1, "бревно лежит свободно: %d, построено %d" % [one.size(), G.build.structure.near(o, 4.0).size()])
		await t.aim(one[0].global_position + Vector3(0, 0, 0.35))
		await t.do("Положить")
		await t.sec(0.6)
		var two := _logs()
		var gap: Vector3 = two[1].global_position - two[0].global_position
		t.ok(absf(gap.length() - 0.32) < 0.05 and absf(gap.y) < 0.12, "второе вплотную: %s" % gap)
		P.bag.slots[0] = {"id": "log", "n": 1}
		P.bag.touch()
		await t.aim((two[0].global_position + two[1].global_position) * 0.5 + Vector3(0, 0.2, 0))
		await t.do("Положить")
		await t.sec(2.5)
		var three := _logs()
		t.ok(three.size() == 3 and three[2].global_position.y - two[0].global_position.y > 0.2, "третье в ложбинке: выше на %.2f" % (three[2].global_position.y - two[0].global_position.y if three.size() == 3 else 0.0))
		await t.shot("y_stack")
		var top: LooseItem = three[2]
		var y0 := top.global_position.y
		three[0].queue_free()
		await t.sec(2.0)
		t.ok(top.global_position.y < y0 - 0.1, "нижнее забрали, верхнее упало на %.2f" % (y0 - top.global_position.y))
		for c in _logs():
			c.queue_free()
	if only.contains("x"):
		await _cross(t, Y)
	if only.contains("d"):
		var o: Vector3 = await Y._flat(t)
		P.set_physics_process(false)
		for i in Bag.SIZE:
			P.bag.slots[i] = {}
		P.bag.touch()
		for i in 5:
			G.terrain.pour(Vector3(o.x, G.world.top(o.x, o.z) + 0.1, o.z), 0.5, 5)
		var y0: float = G.world.top(o.x, o.z)
		print("    сверху ", G.world.material(Vector3(o.x, y0 - 0.1, o.z)), ", твёрдость ", BuiltoWorld.material_hardness(G.world.material(Vector3(o.x, y0 - 0.1, o.z))))
		P.acts.list.clear()
		for i in 60:
			var y: float = G.world.top(o.x, o.z)
			P.acts._dig(Vector3(o.x, y, o.z), Vector3.UP, 0.2, 0.6)
			P.energy = 100.0
		t.ok(y0 - G.world.top(o.x, o.z) > 1.2, "руками за 60 горстей: яма %.2f м" % (y0 - G.world.top(o.x, o.z)))
		for i in 3:
			var y: float = G.world.top(o.x, o.z)
			var d: Dictionary = G.terrain.dig(Vector3(o.x, y - 0.2, o.z), 0.5, 0.2, 1.0)
			print("    дно ", snappedf(y, 0.01), ", снято ", Array(d.removed).max(), ", не далось ", d.blocked, ", под ним ", range(1, 6).map(func(k: int) -> int: return G.world.material(Vector3(o.x, y - k * 0.2, o.z))), ", вода ", G.water.level(Vector3(o.x, y, o.z)))
		# В любом месте между точками земли яма должна углубляться.
		var worst := INF
		for k in 9:
			var q := o + Vector3(6.0 + 2.0 * (k % 3) + 0.17 * (k % 3), 0, 2.0 * (k / 3) + 0.17 * (k / 3))
			var h: float = G.world.top(q.x, q.z)
			for i in 30:
				P.acts._dig(Vector3(q.x, G.world.top(q.x, q.z), q.z), Vector3.UP, 0.2, 0.6)
			worst = minf(worst, h - G.world.top(q.x, q.z))
		t.ok(worst > 0.8, "девять ям по 30 горстей: самая мелкая %.2f м" % worst)
		P.acts.list.clear()
		P.acts._dig_option(o, Vector3.UP, 4)
		P.set_physics_process(true)
	P.set_physics_process(true)
	await t.put(v.fire + Vector3(0, 1.0, 14.0))
	await t.sec(8.0)
	if only.contains("x") or only.contains("k"):
		await _doorway(t, v)
	if only.contains("g"):
		for i in 4:
			var p: Vector3 = v.fire + Vector3(-9.0 + i * 0.6, 0, 9.0)
			p.y = G.world.top(p.x, p.z)
			Lay.put({"id": "log", "n": 1}, {"xf": Transform3D(Basis.IDENTITY, p + Vector3(0, 0.17, 0)), "still": true})
		await t.sec(0.5)
		var n0 := _logs().size()
		for i in 12:
			G.sky.time = floorf(G.sky.time) + 0.4
			G.sky.rain = 0.0
			await t.sec(10.0)
			if _logs().size() <= n0 - 4:
				break
		t.ok(_logs().size() <= n0 - 3, "положенные брёвна забрали: было %d, осталось %d" % [n0, _logs().size()])
	if only.contains("r"):
		var i: int = v.done.find("house")
		var at := G.vec(v.plots[i])
		G.folk._ruins(v)
		var ids: Array = G.build.structure.near(at + Vector3(0, 1.4, 0), 5.2)
		for id: int in ids:
			var p: Build.Piece = G.build.parts.get(id)
			if p and p.folk > 0 and p.item != "block" and G.flat(p.xf.origin - at).length() < 4.4:
				G.build.knock(id)
		await t.sec(6.0)
		P.set_physics_process(false)
		await Y._look(t, at + Vector3(0, 1.0, 0), Vector3(7, 4, 7), "y_ruin")
		var n0 := _near(at)
		var said := false
		Engine.time_scale = 2.0
		for k in 75:
			G.sky.time = floorf(G.sky.time) + 0.4
			G.sky.rain = 0.0
			G.folk._ruins(v)
			await t.sec(10.0)
			said = said or v.get("lost", {}).has(str(i))
			if _near(at) == 0:
				break
			if k % 6 == 5:
				print("    через ", (k + 1) * 10, " с лежит ", _near(at), ", люди: ", G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and q.village == v).map(func(q: Person) -> String: return "%s %s %s %.0f м" % [q.role, q.state, str(q._steps[0].do) if not q._steps.is_empty() else "-" if q.brain == null else str(q.brain.get_script().get_global_name()), G.flat(q.global_position - at).length()]))
		Engine.time_scale = 1.0
		P.set_physics_process(false)
		await Y._look(t, at + Vector3(0, 1.0, 0), Vector3(7, 4, 7), "y_ruin2")
		t.ok(said and _near(at) < maxi(4, n0 / 6), "развалины увозят: лежало %d, осталось %d" % [n0, _near(at)])
	if only.contains("p"):
		# Загон есть не у каждой деревни: ближняя могла вместо него поставить лавку.
		var near: Array = G.folk.around(P.global_position, 6).filter(func(q: Dictionary) -> bool: return "pen" in q.done)
		t.ok(not near.is_empty(), "загон есть")
		if not near.is_empty():
			v = near[0]
			var k: int = v.done.find("pen")
			var c := G.vec(v.plots[k])
			P.set_physics_process(true)
			await t.stand(t.ground(c.x + 10.0, c.z + 3.0) + Vector3(0, 0.6, 0))
			var men := func() -> Array: return G.folk.people.filter(func(x: Variant) -> bool: return is_instance_valid(x) and x.village == v and not x.kid and not x.guest and x.brain == null)
			await t.till(func() -> bool: return not men.call().is_empty(), 40.0)
			await t.sec(3.0)
			var q: Person = men.call()[0]
			for go: Array in [["мимо", Vector3(-7, 0, 0.3), Vector3(7, 0, -0.2)], ["изнутри наружу", Vector3(0.5, 0, 0), Vector3(0, 0, 8)], ["внутрь", Vector3(0, 0, 8), Vector3(0.3, 0, 0.3)]]:
				q._drop_steps()
				var p: Vector3 = c + go[1]
				p.y = G.world.top(p.x, p.z) + 0.2
				q.global_position = p
				var spent := 0.0
				while spent < 25.0:
					q._steps.clear()
					q.brain = null
					q.state = "walk"
					q._t = 20.0
					q._scare = 0.0
					q._goal = c + go[2]
					await t.sec(0.25)
					spent += 0.25
					if G.flat(q.global_position - c - go[2]).length() < 1.2:
						break
				t.ok(spent < 20.0, "%s загона за %.1f с" % [go[0], spent])


## Глубже чем на 4 см одно в другом.
func _sunk(b: LooseItem) -> bool:
	var s := PhysicsShapeQueryParameters3D.new()
	var turn := Basis.IDENTITY
	if Lay.round_(b.st.id):
		var rod := CylinderShape3D.new()
		rod.radius = b.size().y * 0.5 - 0.04
		rod.height = b.size().x - 0.08
		s.shape = rod
		turn = Basis(Vector3.BACK, PI * 0.5)
	else:
		var box := BoxShape3D.new()
		box.size = Vector3(b.size().x - 0.08, b.size().y * 0.4, b.size().z - 0.08)
		s.shape = box
	s.transform = Transform3D(b.global_basis.orthonormalized() * turn, b.global_position)
	s.collision_mask = G.LAYER_BUILD | G.LAYER_LOOSE
	s.exclude = [b.get_rid()]
	var hits := G.player.get_world_3d().direct_space_state.intersect_shape(s, 1)
	if not hits.is_empty():
		print("      ", b.st.id, " ", b.global_position.snappedf(0.01), " в ", hits[0].collider.st.id if hits[0].collider is LooseItem else hits[0].collider, " ", hits[0].collider.global_position.snappedf(0.01), ", заморожено ", b.freeze)
	return not hits.is_empty()


func _cross(t: Node, Y: RefCounted) -> void:
	var o: Vector3 = await Y._flat(t)
	for c in _logs():
		c.queue_free()
	await t.put(o + Vector3(0, 0.3, 4.0))
	await t.sec(1.0)
	for id: String in ["log", "log_birch", "plank"]:
		var all: Array[LooseItem] = []
		for i in 5:
			var from := o + Vector3(0.3 * i - 0.6, 2.5, 0.25)
			var h := G.ray(from, from + Vector3(0, -4, 0), G.LAYER_TERRAIN | G.LAYER_LOOSE)
			var q := Lay.plan({"id": id, "n": 1}, h, i * PI * 0.5 + 0.2 * i, 45.0 if i == 3 else 0.0)
			t.ok(not q.has("bad"), "%s %d: место есть" % [id, i])
			all.append(Lay.put({"id": id, "n": 1}, q))
			await t.sec(1.5)
		await t.sec(3.0)
		var bad := all.filter(func(b: LooseItem) -> bool: return is_instance_valid(b) and _sunk(b))
		t.ok(bad.is_empty(), "%s крест-накрест: друг в друга вошли %d из %d" % [id, bad.size(), all.size()])
		for b in all:
			if is_instance_valid(b):
				b.queue_free()
		await t.sec(0.3)


func _doorway(t: Node, v: Dictionary) -> void:
	var P := G.player
	var door: Build.Piece = null
	var all := []
	for id: int in G.build.structure.near(v.fire, 45.0):
		var q: Build.Piece = G.build.parts.get(id)
		if q and q.fix == "door" and q.node is Fitted and not q.data.has("pair"):
			all.append(q)
	all.sort_custom(func(a: Build.Piece, b: Build.Piece) -> bool: return a.xf.origin.distance_to(P.global_position) < b.xf.origin.distance_to(P.global_position))
	# Нужна дверь, где бревно вдоль прохода ложится в самый проём, а не за порог: в тесной избе ему мешает печь.
	for q: Build.Piece in all:
		var x := q.xf.basis.orthonormalized().x
		var o := x.cross(Vector3.UP).normalized()
		await t.put(q.xf.origin + o * 2.6)
		await t.sec(1.0)
		if not q.data.get("open", false):
			(q.node as Fitted).toggle()
			await t.sec(1.0)
		var by := G.ray(q.xf.origin + Vector3(0, 0.2, 0) + o * 0.12, q.xf.origin + Vector3(0, -3, 0) + o * 0.12, G.LAYER_TERRAIN | G.LAYER_BUILD)
		var in_ := Lay.plan({"id": "log", "n": 1}, by, atan2(-o.z, o.x), 0.0) if not by.is_empty() else {"bad": "нет порога"}
		print("    дверь ", q.xf.origin.snappedf(0.1), ": ", in_.get("bad", "") if in_.has("bad") else "до бревна %.2f" % G.flat((in_.xf as Transform3D).origin).distance_to(G.flat(q.xf.origin)))
		if not in_.has("bad") and G.flat((in_.xf as Transform3D).origin).distance_to(G.flat(q.xf.origin)) < 1.6:
			door = q
			break
	t.ok(door != null, "дверь рядом есть")
	if door == null:
		return
	var f: Fitted = door.node
	var side := door.xf.basis.orthonormalized().x
	var out := side.cross(Vector3.UP).normalized()
	await t.put(door.xf.origin + out * 2.6)
	await t.sec(1.0)
	if door.data.get("open", false):
		f.toggle()
		await t.sec(1.0)
	var c := door.xf.origin
	var foot := G.ray(c + Vector3(0, 0.2, 0) + out * 0.12, c + Vector3(0, -3, 0) + out * 0.12, G.LAYER_TERRAIN | G.LAYER_BUILD)
	print("    порог ", foot.get("position", Vector3.INF) - c)
	for yaw: float in [atan2(-side.z, side.x), atan2(-out.z, out.x)]:
		var q := Lay.plan({"id": "log", "n": 1}, foot, yaw, 0.0)
		t.ok(q.has("bad") or Lay._free(q.xf, q.size), "у закрытой двери: %s" % (q.bad if q.has("bad") else "ложится рядом, сдвиг %.2f" % (q.xf.origin as Vector3).distance_to(c)))
	f.toggle()
	await t.sec(1.0)
	var along := Lay.plan({"id": "log", "n": 1}, foot, atan2(-out.z, out.x), 0.0)
	print("    вдоль прохода: ", along.get("bad", "ложится"))
	var b: LooseItem = Lay.put({"id": "log", "n": 1}, along) if not along.has("bad") else null
	if b:
		await t.sec(2.0)
		t.ok(not _sunk(b), "в открытом проёме бревно стены не задело")
		var shut := f.toggle()
		t.ok(not shut and door.data.open, "бревно в проёме: дверь не закрылась")
		b.queue_free()
		await t.sec(0.3)
		t.ok(f.toggle() and not door.data.open, "убрали - закрылась")
	# Куча брёвен внутри дома: киль длиннее комнаты.
	var mid := c - out * 2.2
	if G.ray(mid, mid + Vector3(0, 6, 0), G.LAYER_BUILD).is_empty():
		mid = c + out * 2.2
	for i in 5:
		G.loose.spawn({"id": "log", "n": 1}, Transform3D(Basis(side, Vector3.UP, side.cross(Vector3.UP)), mid + Vector3(0, i * 0.35, 0)), Vector3.ZERO)
	await t.sec(2.5)
	var had := _logs().size()
	P.bag.gain({"id": "axe_stone", "n": 1})
	var near := _logs()
	near.sort_custom(func(a: LooseItem, b: LooseItem) -> bool: return a.global_position.distance_to(mid) < b.global_position.distance_to(mid))
	var o: Array = Heap.options_at("log", near[0].global_position)
	print("    куча ", near[0].global_position.distance_to(mid), " м от места, ", o.size(), " дел")
	var keel: Dictionary = o.filter(func(x: Dictionary) -> bool: return x.st.id == "keel")[0]
	await Heap.build(keel)
	await t.sec(1.0)
	var keels := G.loose.get_children().filter(func(x: Node) -> bool: return x is LooseItem and (x as LooseItem).st.id == "keel")
	print("    киль ", G.fmt(float(keel.st.l)), " м, брёвен было ", had, ", стало ", _logs().size())
	t.ok(keels.is_empty() and _logs().size() == had or keels.size() == 1 and not _sunk(keels[0]), "киль сквозь стену дома не встал: килей %d" % keels.size())


func _logs() -> Array[LooseItem]:
	var out: Array[LooseItem] = []
	for c: Node in G.loose.get_children():
		if c is LooseItem and not c.is_queued_for_deletion() and c.st.id == "log":
			out.append(c)
	return out


func _near(at: Vector3) -> int:
	var n := 0
	for c: Node in G.loose.get_children():
		if c is LooseItem and not c.is_queued_for_deletion() and G.flat(c.global_position - at).length() < 7.5 and Gifts.WORTH.has(c.st.id):
			n += 1
	return n
