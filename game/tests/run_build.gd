extends RefCounted
## Стройка: сруб по брёвнам, крыша, прорубка окна, рама по месту, обрушение, кирпич, перегруз.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	var P := G.player
	var c: Vector3 = await _flat(t)
	var B := G.build
	# Дом по чертежу: ничего не должно упасть само.
	var y := -1e9
	for x: float in [-3, 0, 3]:
		for z: float in [-3, 0, 3]:
			y = maxf(y, G.world.top(c.x + x, c.z + z))
	var base := Transform3D(Basis.IDENTITY, Vector3(c.x, y + 0.02, c.z))
	var kinds := [["log", "thatch"], ["brick", "tiles"], ["block", "tiles"], ["adobe", "flat"]]
	for i in kinds.size():
		var ids: Array[int] = []
		var xf := base.translated(Vector3(i * 9.0, 0, 0))
		var yy := -1e9
		var lo := 1e9
		for x: float in [-3, 0, 3]:
			for z: float in [-3, 0, 3]:
				var h := G.world.top(xf.origin.x + x, xf.origin.z + z)
				yy = maxf(yy, h)
				lo = minf(lo, h)
		xf.origin.y = yy + 0.02
		var list := Blueprint.house(kinds[i][0], kinds[i][1], 5.2, 4.2, 2.4, 1).filter(func(q: Array) -> bool: return not (q[3] as Dictionary).has("room"))
		list.push_front(Blueprint._p("block", Vector3(0, -(yy - lo + 0.7) * 0.5, 0), Vector3(5.9, yy - lo + 0.7, 4.8)))
		for q: Array in list:
			ids.append(B.add(q[0], xf * (q[1] as Transform3D), q[2], q[3], true))
		var seeds := PackedInt32Array(ids)
		var v: Dictionary = B.structure.solve(seeds)
		var names := {}
		for id: int in v.fall:
			names[B.parts[id].item] = int(names.get(B.parts[id].item, 0)) + 1
		for id: int in v.crack:
			names["x" + B.parts[id].item] = xf.affine_inverse() * B.parts[id].xf.origin
		t.ok(v.fall.size() == 0 and v.crack.size() == 0, "дом %s: %d деталей, упало бы %d, треснуло %d %s" % [kinds[i][0], ids.size(), v.fall.size(), v.crack.size(), names])
	await t.put(t.ground(c.x - 5, c.z - 9) + Vector3(0, 0.3, 0))
	await t.aim(c + Vector3(6, 1.5, 0))
	await t.sec(1.0)
	await t.shot("b_houses")
	t.stats()
	# Прорубить окно в глухой стене сруба: два реза на каждом бревне.
	await t.put(base.origin + Vector3(-0.2, 0.2, 4.0))
	t.hold("axe_steel")
	for id: int in B.parts.keys():
		if B.parts[id].item == "shelf":
			B.remove(id)  # полка висит как раз там, где рубим
	var n0 := B.parts.size()
	for row in [4, 5, 6]:
		for x: float in [-0.5, 0.45 if row != 5 else 0.62]:
			var at := base * Vector3(x, 0.15 + row * 0.30, 2.1)
			await t.aim(at)
			var k := 0
			while k < 14 and t.has_act("Прорубить") >= 0:
				var was := B.parts.size()
				if absf(P.acts.hit.position.y - at.y) > 0.16:
					print("    мимо ", P.acts.hit.position - at)
				await t.do("Прорубить")
				k += 1
				if B.parts.size() != was:
					break
				await t.aim(at)
			if k == 0:
				print("    ", t.names())
	t.ok(B.parts.size() > n0, "после резов деталей больше: %d" % (B.parts.size() - n0))
	await t.sec(2.5)
	t.hold("axe_steel")
	for row in [4, 5, 6]:
		await t.aim(base * Vector3(0.0, 0.15 + row * 0.30, 2.1))
		var q := B.piece_at(P.acts.hit.collider, P.acts.hit.shape) if not P.acts.hit.is_empty() else null
		if q and q.size.x < 1.6:
			t.hold("hammer_iron")
			await t.aim(base * Vector3(0.0, 0.15 + row * 0.30, 2.1))
			await t.do("Разобрать")
	await t.sec(1.0)
	await t.shot("b_hole")
	t.hold("window", 1)
	await t.aim(base * Vector3(0.0, 0.15 + 5 * 0.30, 2.1))
	await t.sec(0.6)
	print("    ", t.names())
	if t.has_act("Вставить") < 0:
		_why(base, P)
	await t.do("Вставить")
	await t.sec(0.3)
	await t.shot("b_window")
	var fit := 0
	for id: int in B.parts:
		if B.parts[id].item == "window" and B.parts[id].xf.origin.distance_to(base * Vector3(0, 1.65, 2.1)) < 0.5:
			fit += 1
	t.ok(fit == 1, "окно встало в кривой проём")
	# Дверь открыть и войти.
	await t.put(base.origin + Vector3(-0.05, 0.2, -4.4))
	await t.aim(base * Vector3(-0.05, 1.1, -2.1))
	print("    ", t.names())
	t.hold("")
	await t.do("Открыть")
	await t.sec(0.8)
	await t.shot("b_door")
	await t.put(base * Vector3(-0.05, 0.4, -0.8))
	await t.aim(base * Vector3(0.0, 1.5, 2.1))
	await t.shot("b_inside")
	# Сломать стену под крышей: дом обязан рухнуть.
	var was := B.parts.size()
	for id: int in B.parts.keys():
		var q: Build.Piece = B.parts.get(id)
		if q and q.item == "log" and (base.affine_inverse() * q.xf.origin).z > -9.0 and absf((base.affine_inverse() * q.xf.origin).x) < 4.0:
			B.knock(id)
	for id: int in B.parts.keys():
		var q: Build.Piece = B.parts.get(id)
		if q and q.item == "log" and (base.affine_inverse() * q.xf.origin).z < -1.5 and absf((base.affine_inverse() * q.xf.origin).x) < 4.0:
			B.knock(id)
	await t.put(t.ground(c.x - 4, c.z - 8) + Vector3(0, 0.3, 0))
	await t.aim(c + Vector3(0, 1.0, 0))
	await t.sec(1.0)
	await t.shot("b_fall1")
	await t.sec(3.0)
	await t.shot("b_fall2")
	var roof := 0
	for id: int in B.parts:
		var q: Build.Piece = B.parts[id]
		if q.item == "thatch" and q.xf.origin.y > base.origin.y + 1.5 and absf(q.xf.origin.x - c.x) < 4.0:
			roof += 1
	t.ok(roof == 0, "без стен крыша рухнула (осталось %d), деталей было %d стало %d" % [roof, was, B.parts.size()])
	# Длинный пролёт без опоры и с опорой.
	var o: Vector3 = c + Vector3(-9, 0, 4)
	o.y = G.world.top(o.x, o.z)
	var a1 := B.add("block", Transform3D(Basis.IDENTITY, o + Vector3(0, 0.6, 0)), Vector3(0.5, 1.8, 0.5))
	var o2 := o + Vector3(0, 0, 7.6)
	o2.y = G.world.top(o2.x, o2.z)
	var top := o.y + 1.5
	B.add("block", Transform3D(Basis.IDENTITY, Vector3(o2.x, (top + o2.y - 0.4) * 0.5, o2.z)), Vector3(0.5, top - o2.y + 0.4, 0.5))
	var beam := B.add("beam", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(o.x, top + 0.06, o.z + 3.8)), Vector3(8.0, 0.12, 0.12))
	await t.sec(0.5)
	t.ok(B.parts.has(beam), "тонкая балка держит саму себя")
	for i in 5:
		B.add("block", Transform3D(Basis.IDENTITY, Vector3(o.x, top + 0.12 + 0.15 + i * 0.3, o.z + 3.8)), Vector3(0.5, 0.3, 0.5))
	await t.sec(3.0)
	t.ok(not B.parts.has(beam), "перегруженная балка сломалась")
	t.ok(B.parts.has(a1), "опора устояла")


## Что мешает раме: какие куски видны вокруг дыры и куда уходят лучи.
func _why(base: Transform3D, P: Player) -> void:
	var o := base * Vector3(0.0, 1.65, 2.1)
	for id: int in G.build.parts:
		var q: Build.Piece = G.build.parts[id]
		var at := base.affine_inverse() * q.xf.origin
		if absf(at.z - 2.1) < 0.4 and absf(at.y - 1.65) < 1.0:
			print("      ", q.item, " ", at.snapped(Vector3.ONE * 0.01), " ", q.size.snapped(Vector3.ONE * 0.01), " ", q.body != null, " ", q.owner_id)
	var s := PackedStringArray()
	for i in 40:
		var v := base.basis * Vector3(cos(i * TAU / 40.0), sin(i * TAU / 40.0), 0)
		var r := G.ray(o, o + v * 2.4, G.LAYER_BUILD)
		s.append("-" if r.is_empty() else "%.2f" % (r.position as Vector3).distance_to(o))
	print("      ", " ".join(s), " глаз ", base.affine_inverse() * P.eye())


func _flat(t: Node) -> Vector3:
	var best := Vector3.ZERO
	var bs := 1e9
	for i in 80:
		var a := i * 0.7
		var r := 14.0 + i * 0.35
		var p := G.player.global_position + Vector3(cos(a) * r, 0, sin(a) * r)
		var lo := 1e9
		var hi := -1e9
		for x in range(-4, 34, 4):
			for z: float in [-5, 0, 5]:
				var h := G.world.top(p.x + x, p.z + z)
				lo = minf(lo, h)
				hi = maxf(hi, h)
				if G.world.water_level(p.x + x, p.z + z) > -900:
					hi += 5
		if hi - lo < bs:
			bs = hi - lo
			best = p
	G.player.global_position = t.ground(best.x, best.z) + Vector3(0, 0.5, 0)
	await t.sec(3.0)
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			if FloraDefs.LIST[it.k].t in ["tree", "rock", "bush", "berry"]:
				G.flora.gone[it.id] = 0
	G.game.refresh_all()
	G.flora.refresh_season()
	await t.sec(2.0)
	print("    площадка, перепад ", snappedf(bs, 0.1))
	return best
