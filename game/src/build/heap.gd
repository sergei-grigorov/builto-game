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
	var out: Array[LooseItem] = []
	var n := 0.0
	var r: float = REACH[kind] if reach == 0.0 else reach
	for c: Node in G.loose.get_children():
		var q := c as LooseItem
		if q == null or q.is_queued_for_deletion() or kind_of(q.st.id) != kind or q.global_position.distance_to(at) > r:
			continue
		out.append(q)
		n += float(q.st.get("n", 1)) * (q.size().x / 4.0 if kind == "wood" else 1.0)
	return {"n": n, "items": out}


## Что можно сделать из кучи, в которой лежит эта вещь.
static func options(b: LooseItem) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var at := b.global_position
	var bag := G.player.bag
	match kind_of(b.st.id):
		"wood":
			var g := gather(at, "wood")
			var n := floorf(float(g.n) + 0.12)
			if n >= 1.0:
				var axe := bag.tool_of("axe").is_empty() and bag.tool_of("knife").is_empty()
				var no := "Нужен топор или нож" if axe else ""
				var l := Yard.keel_len(n)
				out.append(_opt("Сделать киль", {"id": "keel", "n": 1, "l": l}, "%s м, со штевнями" % G.fmt(l), g, no))
				var k := minf(n, 9.0)
				out.append(_opt("Сделать шпангоут", {"id": "rib", "n": 1, "k": int(k)}, "ширина %s, высота %s м" % [G.fmt(Yard.rib_half(k) * 2.0), G.fmt(Yard.rib_tall(k))], g, no))
				var m := Yard.mast_len(n)
				out.append(_opt("Сделать мачту", {"id": "mast", "n": 1, "l": m}, "%s м" % G.fmt(m), g, no))
				if n >= 3.0:
					var sl := _opt("Сделать секцию стапеля", {"id": "slipway", "n": 1}, "3 м полозьев, клади их торец к торцу до воды", g, no)
					sl.count = 3
					out.append(sl)
				var pal := _opt("Связать палету", {"id": "pallet", "n": 1}, "до %d кг груза" % int(Cargo.KG.pallet), g, no)
				pal.count = 1
				out.append(pal)
				var y := minf(2.6 + n * 1.4, 11.0)
				out.append(_opt("Сделать рею", {"id": "yard", "n": 1, "l": y}, "%s м" % G.fmt(y), g, no))
		"plank":
			var g := gather(at, "plank")
			if g.n >= 4:
				var o := _opt("Сколотить палету", {"id": "pallet", "n": 1}, "до %d кг груза" % int(Cargo.KG.pallet), g, "")
				o.count = 4
				out.append(o)
		"stick":
			var g := gather(at, "stick")
			var n := minf(float(g.n), 9.0)
			if n >= 2.0:
				var need := ceili(n * 0.5)
				var rope := bag.count("rope") > 0
				var o := _opt("Связать козелки", {"id": "trestle", "n": 1, "k": int(n)}, "высота %s м" % G.fmt(Camp.tall(n)), g, "" if rope or bag.count("fiber") >= need else "Нужно волокон: %d" % need)
				o.take = {"rope": 1} if bag.count("fiber") < need else {"fiber": need}
				out.append(o)
		"rock":
			var g := gather(at, "rock")
			for q: Dictionary in Oven.LIST:
				if int(q.stones) == 0:
					continue
				var no := "" if g.n >= int(q.stones) else "Не хватает камней: %d" % (int(q.stones) - int(g.n))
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
	var c := Vector3.ZERO
	var use: Array[LooseItem] = []
	var left: int = o.get("count", 100000)
	for q: LooseItem in o.items:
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
		var size := G.loose.size_of(o.st)
		var yaw := G.player.yaw + PI * 0.5
		var flat := Basis(Vector3.UP, yaw)
		if o.st.id in ["rib", "trestle"]:
			flat = flat * Basis(Vector3.RIGHT, PI * 0.5) if o.st.id == "trestle" else flat * Basis(Vector3.BACK, PI * 0.5)
		var e := G.loose.spawn(o.st, Transform3D(flat, c + Vector3(0, 0.35 + minf(size.y, 0.5), 0)), Vector3(0, 0.5, 0))
		e.wake()
	G.snd.at("place_wood2", c, 2.0)
	G.hud.tips.did("heap")
	G.game.taught("heap", o.st.id, c)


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
