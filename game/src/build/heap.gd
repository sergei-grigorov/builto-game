class_name Heap
## Куча на земле - это почти готовая вещь: накидал рядом брёвен, палок или камней, нажал кнопку, поднялось облако
## пыли - и лежит киль, шпангоут, козелки или печь. Чем больше куча, тем крупнее вещь. Готовое можно унести.

const WOOD: Array[String] = ["log", "log_birch", "log_clean"]
const ROCK: Array[String] = ["stone", "basalt", "limestone"]
const REACH: Dictionary = {"wood": 4.5, "stick": 2.4, "rock": 3.0, "plank": 3.5}


static func kind_of(id: String) -> String:
	return "wood" if id in WOOD else "rock" if id in ROCK else id if id in ["stick", "plank"] else ""


## Всё нужного рода вокруг: {n, items}. У брёвен n - полные длины по 4 м.
static func gather(at: Vector3, kind: String, reach := 0.0) -> Dictionary:
	var out := []
	var n := 0.0
	var r: float = REACH[kind] if reach == 0.0 else reach
	var all := []
	for c: Node in G.loose.get_children():
		var q := c as LooseItem
		if q and not q.is_queued_for_deletion() and kind_of(q.st.id) == kind and q.global_position.distance_to(at) < 90.0:
			all.append([q, q.global_position, float(q.st.get("n", 1)) * (q.size().x / 4.0 if kind == "wood" else 1.0)])
	# Куча - всё, что лежит рядом друг с другом, какой бы длинной она ни была.
	var front: Array[Vector3] = [at]
	var seen := {}
	while not front.is_empty():
		var c: Vector3 = front.pop_back()
		var far := r if out.is_empty() or reach > 0.0 else r * 0.8
		for id in G.build.structure.near(c, far):
			if seen.has(id):
				continue
			seen[id] = true
			var p: Build.Piece = G.build.parts.get(id)
			if p and kind_of(p.item) == kind and laid(p):
				all.append([p, p.xf.origin, p.size.x / 4.0 if kind == "wood" else 1.0])
		for i in range(all.size() - 1, -1, -1):
			if (all[i][1] as Vector3).distance_to(c) < far and not _walled(c, all[i][1]):
				out.append(all[i][0])
				n += float(all[i][2])
				if reach == 0.0:
					front.append(all[i][1])
				all.remove_at(i)
	return {"n": n, "items": out}


## Между двумя вещами стена: через неё их в одну кучу не собрать.
static func _walled(a: Vector3, b: Vector3) -> bool:
	if a.distance_to(b) < 0.4:
		return false
	for up: float in [0.5, 1.1]:
		var h := G.ray(a + Vector3(0, up, 0), b + Vector3(0, up, 0), G.LAYER_BUILD)
		if h.is_empty():
			return false
		var p: Build.Piece = G.build.piece_at(h.collider, int(h.shape))
		if p and laid(p):
			return false
	return true


static var _laid := {"t": 0, "d": {}}


## Просто положено на землю, в штабель или горой, а не построено: ничего другого к этому не приделано.
static func laid(p: Build.Piece) -> bool:
	if p.v or p.folk > 0 or p.fix != "" or p.nailed or p.data.has("camp") or p.data.has("keel") or p.data.has("poly") or p.data.has("form"):
		return false
	var now := Time.get_ticks_msec()
	if now > int(_laid.t):
		_laid = {"t": now + 700, "d": {}}
	if _laid.d.has(p.id):
		return _laid.d[p.id]
	var kind := kind_of(p.item)
	var ids := G.build.structure.cluster(p.id, 200)
	var ok := ids.size() < 200
	var c := Vector3.ZERO
	for i in ids:
		var q: Build.Piece = G.build.parts.get(i)
		if q == null:
			continue
		if kind_of(q.item) != kind or q.fix != "" or q.folk > 0 or q.nailed or q.data.has("sev") or q.data.has("poly"):
			ok = false
			break
		c += q.xf.origin / ids.size()
	if ok and ids.size() > 5:
		# Складывать можно как угодно: рядами, крест-накрест, шалашом для костра. Стройка отличается тем, что внутри неё пусто
		# (сруб) или что она в одно бревно толщиной (стена).
		var mid := 1e9
		var n := p.xf.basis.orthonormalized().x.cross(Vector3.UP).normalized()
		var thick := 0.0
		var tall := 0.0
		for i in ids:
			var q: Build.Piece = G.build.parts[i]
			var h := q.xf.basis.orthonormalized().x * q.size.x * 0.5
			var near := Geometry2D.get_closest_point_to_segment(G.flat(c), G.flat(q.xf.origin - h), G.flat(q.xf.origin + h))
			mid = minf(mid, near.distance_to(G.flat(c)))
			thick = maxf(thick, absf((q.xf.origin - c).dot(n)) + absf(h.dot(n)))
			tall = maxf(tall, absf(q.xf.origin.y - c.y))
		ok = mid < 0.9 and not (thick < 0.25 and tall > p.size.y * 1.8)
	for i in ids:
		_laid.d[i] = ok
	return ok


## Что можно сделать из кучи, в которой лежит эта вещь.
static func options(b: LooseItem) -> Array[Dictionary]:
	return options_at(b.st.id, b.global_position)


static func options_at(id: String, at: Vector3) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var bag := G.player.bag
	match kind_of(id):
		"wood":
			var g := gather(at, "wood")
			var n := floorf(float(g.n) + 0.12)
			if n >= 1.0:
				var axe := bag.tool_of("axe").is_empty() and bag.tool_of("knife").is_empty()
				var no := Lang.t("Нужен топор или нож") if axe else ""
				var l := Yard.keel_len(n)
				out.append(_opt(Lang.t("Сделать киль"), {"id": "keel", "n": 1, "l": l}, Lang.t("%s м, со штевнями") % G.fmt(l), g, no))
				var k := n
				out.append(_opt(Lang.t("Сделать шпангоут"), {"id": "rib", "n": 1, "k": int(k)}, Lang.t("ширина %s, высота %s м") % [G.fmt(Yard.rib_half(k) * 2.0), G.fmt(Yard.rib_tall(k))], g, no))
				var m := Yard.mast_len(n)
				out.append(_opt(Lang.t("Сделать мачту"), {"id": "mast", "n": 1, "l": m}, Lang.t("%s м") % G.fmt(m), g, no))
				if n >= 3.0:
					var sl := _opt(Lang.t("Сделать секцию стапеля"), {"id": "slipway", "n": 1}, Lang.t("3 м полозьев, клади их торец к торцу до воды"), g, no)
					sl.count = 3
					out.append(sl)
					for i in range(1, Fittings.SLIPS.size()):
						var q: Dictionary = Fittings.SLIPS[i]
						if n >= float(q.logs):
							var big := _opt(Lang.t("Секция стапеля под судно до %d м") % int(q.l), {"id": "slipway", "n": 1, "g": i}, Lang.t("%s м полозьев, шириной %s") % [G.fmt((q.size as Vector3).x), G.fmt((q.size as Vector3).z)], g, no)
							big.count = int(q.logs)
							out.append(big)
				var pal := _opt(Lang.t("Связать палету"), {"id": "pallet", "n": 1}, Lang.t("до %d кг груза") % int(Cargo.KG.pallet), g, no)
				pal.count = 1
				out.append(pal)
				var y := 2.6 + n * 1.4
				out.append(_opt(Lang.t("Сделать рею"), {"id": "yard", "n": 1, "l": y}, Lang.t("%s м") % G.fmt(y), g, no))
		"plank":
			var g := gather(at, "plank")
			if g.n >= 4:
				var o := _opt(Lang.t("Сколотить палету"), {"id": "pallet", "n": 1}, Lang.t("до %d кг груза") % int(Cargo.KG.pallet), g, "")
				o.count = 4
				out.append(o)
		"stick":
			var g := gather(at, "stick")
			var n := minf(float(g.n), 9.0)
			if n >= 2.0:
				var need := ceili(n * 0.5)
				var rope := bag.count("rope") > 0
				var o := _opt(Lang.t("Связать козелки"), {"id": "trestle", "n": 1, "k": int(n)}, Lang.t("высота %s м") % G.fmt(Camp.tall(n)), g, "" if rope or bag.count("fiber") >= need else Lang.t("Нужно волокон: %d") % need)
				o.take = {"rope": 1} if bag.count("fiber") < need else {"fiber": need}
				out.append(o)
			if g.n >= 12:
				var lift := _opt(Lang.t("Связать подъёмник для шлюпки"), {"id": "davit", "n": 1}, Lang.t("ставится на палубу у борта"), g, "" if bag.count("rope") >= 3 else Lang.t("Нужны 3 верёвки в рюкзаке"))
				lift.count = 12
				lift.take = {"rope": 3}
				out.append(lift)
			if g.n >= 8:
				var ropes := bag.count("rope")
				var near: Array[LooseItem] = []
				for c: Node in G.loose.get_children():
					if c is LooseItem and (c as LooseItem).st.id == "rope" and (c as LooseItem).global_position.distance_to(at) < 4.0 and near.size() < 2:
						near.append(c)
				var o := _opt(Lang.t("Связать штурвал"), {"id": "helm", "n": 1}, Lang.t("ставится где угодно на палубе"), g, "" if ropes + near.size() >= 2 else Lang.t("Нужны 2 верёвки: в рюкзаке или в куче"))
				o.count = 8
				if near.size() < 2:
					o.take = {"rope": 2 - near.size()}
				o.also = near
				out.append(o)
		"rock":
			var g := gather(at, "rock")
			for q: Dictionary in Oven.LIST:
				if int(q.stones) == 0:
					continue
				var no := "" if g.n >= int(q.stones) else Lang.t("Не хватает камней: %d") % (int(q.stones) - int(g.n))
				var o := _opt(q.n, {"id": q.id, "n": 1}, q.about, g, no)
				o.count = int(q.stones)
				out.append(o)
	var w := Well.option(at)
	if not w.is_empty():
		out.push_front(w)
	return out


static func _opt(n: String, st: Dictionary, about: String, g: Dictionary, no: String) -> Dictionary:
	return {"n": n, "st": st, "about": about, "items": g.items, "no": no}


## Собрать: вещи уходят в облако, из него выходит готовое.
static func build(o: Dictionary) -> void:
	if o.no != "":
		G.say(o.no, "bad")
		return
	# Длинному и широкому нужно место: сквозь стены и деревья готовое не проходит. Смотрим, пока куча цела.
	var stand := Transform3D()
	if not o.has("done"):
		var size := G.loose.size_of(o.st)
		stand = _room(o, size)
		if stand == Transform3D():
			G.say(Lang.t("Здесь не развернуться: нужно место на %s м. Вынеси брёвна на простор") % G.fmt(size.x), "bad")
			return
	var c := Vector3.ZERO
	var use: Array[LooseItem] = []
	var left: int = o.get("count", 100000)
	# Положенное, а не брошенное, снимаем с места: дальше это такая же куча.
	var items := []
	for q: Variant in o.items:
		if q is Build.Piece:
			var p: Build.Piece = q
			if not G.build.parts.has(p.id):
				continue
			var pst := G.build.stack_of(p)
			var pxf := p.xf
			if p.data.has("pegs"):
				G.player.bag.gain({"id": "wedge", "n": int(p.data.pegs)}, pxf.origin)
			G.build.lifting = true
			G.build.remove(p.id)
			G.build.lifting = false
			items.append(G.loose.spawn(pst, pxf, Vector3.ZERO))
		else:
			items.append(q)
	for q: LooseItem in o.get("also", []):
		if is_instance_valid(q):
			q.queue_free()
	for q: LooseItem in items:
		if is_instance_valid(q) and not q.is_queued_for_deletion() and left > 0:
			use.append(q)
			left -= int(q.st.get("n", 1))
			c += q.global_position
	if use.is_empty():
		return
	c /= use.size()
	for id: String in o.get("take", {}):
		if not G.player.bag.take(id, int(o.take[id])):
			return
	var wide := clampf(1.0 + use.size() * 0.22, 1.2, 3.4)
	cloud(c, wide, "place_stone" if kind_of(use[0].st.id) == "rock" else "place_wood")
	await G.tree.create_timer(0.75).timeout
	if G.game == null:
		return
	left = o.get("count", 100000)
	for q in use:
		if not is_instance_valid(q) or q.is_queued_for_deletion():
			continue
		var n := int(q.st.get("n", 1))
		if n > left:
			q.st.n = n - left  # остаток кучи остаётся лежать
			left = 0
			continue
		left -= n
		q.queue_free()
	if o.has("done"):
		(o.done as Callable).call()
	else:
		var e := G.loose.spawn(o.st, stand, Vector3(0, 0.5, 0))
		e.wake()
	G.snd.at("place_wood2", c, 2.0)
	G.hud.tips.did("heap")
	G.game.taught("heap", o.st.id, c)


## Куда готовое ляжет, никого и ничего не пронзив; пустое место - негде.
static func _room(o: Dictionary, size: Vector3) -> Transform3D:
	var c := Vector3.ZERO
	var own := {}
	var n := 0
	for q: Variant in o.items:
		if q is Build.Piece:
			own[(q as Build.Piece).id] = true
			c += (q as Build.Piece).xf.origin
			n += 1
		elif is_instance_valid(q):
			c += (q as LooseItem).global_position
			n += 1
	if n == 0:
		return Transform3D()
	c /= n
	var s := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	s.shape = box
	s.collision_mask = G.LAYER_BUILD | G.LAYER_TREE | G.LAYER_VEHICLE
	for i in 12:
		var yaw := G.player.yaw + PI * 0.5 + ceilf(i * 0.5) * (1.0 if i % 2 else -1.0) * PI / 12.0
		var flat := Basis(Vector3.UP, yaw)
		if o.st.id in ["rib", "trestle"]:
			flat = flat * Basis(Vector3.RIGHT, PI * 0.5) if o.st.id == "trestle" else flat * Basis(Vector3.BACK, PI * 0.5)
		var xf := Transform3D(flat, c + Vector3(0, 0.35 + minf(size.y, 0.5), 0))
		box.size = (size * 0.94).max(Vector3.ONE * 0.05)
		s.transform = xf
		var free := true
		for h in G.player.get_world_3d().direct_space_state.intersect_shape(s, 24):
			var p: Build.Piece = G.build.piece_at(h.collider, int(h.shape)) if (h.collider as CollisionObject3D).collision_layer & G.LAYER_BUILD else null
			if p == null or not own.has(p.id):
				free = false
				break
		if free:
			return xf
	return Transform3D()


## Большое облако из клубов пыли со стуком внутри.
static func cloud(c: Vector3, wide: float, snd: String) -> void:
	for i in 14:
		var a := i * 2.4
		var r := wide * sqrt((i + 0.5) / 14.0)
		var p := c + Vector3(cos(a) * r, 0.25 + 0.5 * G.rng.randf() * wide, sin(a) * r)
		G.tree.create_timer(0.055 * i).timeout.connect(func() -> void:
			if G.game == null:
				return
			Fx.dust(p, 1.5 + wide * 0.45, Color("cdbb9d"))
			if i % 3 == 0:
				G.snd.at(["chop1", snd, "nail", snd, "chop2"][i / 3], p, -2.0, 0.15))
