class_name Toil
## Каждый удар - во что-то. Прежде чем махнуть, человек подходит вплотную и смотрит, есть ли перед ним работа: дерево, камень,
## верстак, туша. Пилить, тесать и сколачивать начинают на козлах, которые он ставит сам и потом убирает; от копки остаётся
## след на земле. Работа исчезла (дерево свалили раньше, вещь унесли) - дело бросают сразу, а не машут до конца часов.

const HARD: Array[String] = ["chop", "cut", "dig", "ore", "saw", "build", "forge"]
const ARM := 1.15  # до предмета работы
const SCAR := 0.35  # суток виден след копки
const HEAPS := 5

static var _pits := {}  # деревня и что берут -> место


# --- есть ли что перед ним


## Пора ли начинать: true - предмет работы на месте (или поставлен). false - бить нечего, дело бросают.
static func begin(q: Person, s: Dictionary) -> bool:
	var face: Vector3 = s.get("face", Vector3.INF)
	if s.has("track"):
		# Дошёл, а зверь жив и отбегает: разделывать некого.
		return s.do != "cut" or not s.track is Creature or (s.track as Creature).dead
	if face == Vector3.INF or s.do == "dig" or s.has("flesh"):
		return true  # тушу режут там, где лежит или жарится: козлы с бревном под неё не ставят
	if s.get("bench", false):
		_bench(q, str(s.do), face)  # мастерит вещь: она перед ним, а не штабель рядом
		return true
	if something(q, face, s.do == "saw", s.do != "build"):
		return true
	if s.do == "build" and float(s.t) < 3.0:
		s.do = "drop"  # первую деталь на голое место кладут, а не бьют по воздуху молотком
		return true
	match str(s.do):
		"chop", "ore":
			return false
		"forge":
			_bench(q, "forge", face)
		_:
			_bench(q, "saw" if s.do == "saw" or s.do == "cut" else "build", face)
	return true


## Удар дошёл: щепки, земля, искры, а раз в удар и проверка, не пропало ли то, что бьют.
static func beat(q: Person, s: Dictionary) -> bool:
	if s.get("sure", false) or s.get("high", false):
		return true  # место известно по чертежу: первую жердь ставят, а доску стелют там, где бить ещё не по чему, и ношу из-за этого не бросают
	var at := q.global_position + Vector3(-sin(q._yaw), 0, -cos(q._yaw)) * 0.95
	match str(s.do):
		"dig":
			at.y = G.world.surface(at.x, at.z, q.global_position.y + 1.0)
			Fx.burst(at + Vector3(0, 0.08, 0), Color("7a5a3c"), 6, 1.3, 0.035)
			return true
		"ore":
			Fx.burst(at + Vector3(0, 0.6, 0), Color("a5a09c"), 5, 1.4, 0.03)
		"saw":
			Fx.burst(at + Vector3(0, 0.8, 0), Color("e3b878"), 4, 0.7, 0.02)
		"forge":
			Fx.burst(at + Vector3(0, 0.85, 0), Color("ffb040"), 5, 1.6, 0.015, 1.4)
	if s.has("track") or s.has("flesh") or not s.has("face") or _own(q) != null:
		return true
	return something(q, s.face, s.do == "saw", s.do != "build")


## Есть ли на расстоянии руки хоть что-нибудь твёрдое, кроме земли и людей: проверяется шаром перед грудью и у самой цели.
## tall - работают на весу: низкий штабель не в счёт, пилу ведут по козлам. wood - в счёт и дерево с пнём неподалёку: их рубят, но не сколачивают.
static func something(q: Person, face: Vector3, tall := false, wood := true) -> bool:
	var to := (face - q.global_position) * Vector3(1, 0, 1)
	var f := to.normalized() if to.length() > 0.1 else Vector3(-sin(q._yaw), 0, -cos(q._yaw))
	if wood and not tall and to.length() < 2.6 and _alive(face, q.global_position):
		return true
	for d: float in [0.55, 0.95]:
		for y: float in [0.9] if tall else [0.45, 1.0]:
			var ball := SphereShape3D.new()
			ball.radius = 0.35 if tall else 0.45
			var u := PhysicsShapeQueryParameters3D.new()
			u.shape = ball
			u.transform.origin = q.global_position + f * d + Vector3(0, y, 0)
			u.collision_mask = G.LAYER_BUILD | G.LAYER_TREE | G.LAYER_VEHICLE | G.LAYER_LOOSE | G.LAYER_BODY
			u.exclude = [q.get_rid()]
			for h: Dictionary in q.get_world_3d().direct_space_state.intersect_shape(u, 6):
				if not h.collider is Person and not h.collider is Player:
					return true
	return false


## Бьёт ли он впустую. С поручением предмет сторожат begin и beat, а тут всё остальное: заговорил и отвернулся от работы, дело сняли, а
## рука ещё машет, своё ремесло или чужая воля велят стучать, а стучать не по чему.
static func vain(q: Person, what: String) -> bool:
	if what == "dig" or what != "" and not what in HARD:
		return false
	if what == "" and q.brain == null and not q.role in ["builder", "smith", "hunter"]:
		return q._talk > 0.0 and q.role == "farmer"  # мотыгой бьют по земле, удят и ткут без замаха
	if q._talk > 0.0:
		return true
	if not q._steps.is_empty():
		return not q._on or what == ""
	if what == "" and q.brain != null:
		return true
	if q.brain is Mate and (q.brain as Mate).trip != null:
		return false  # на лесах и в доме место работы указано в самой дорожке
	var now := Time.get_ticks_msec()
	if now > q._blank_t:
		q._blank_t = now + 500
		var f := Vector3(-sin(q._yaw), 0, -cos(q._yaw))
		q._blank = not something(q, q.global_position + f, false, what != "build") and not G.tree.get_nodes_in_group("bench").any(func(n: Node) -> bool: return (n as Node3D).global_position.distance_to(q.global_position) < 1.7)
	return q._blank


## Дерево, пень или камень у этой точки: вдали от игрока у них нет тел, а ещё дальше их и не рисуют, но они есть.
static func _alive(p: Vector3, me: Vector3) -> bool:
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var k := Flora.cell(p) + Vector2i(dx, dz)
			for it: Dictionary in G.flora._near[k].items if G.flora._near.has(k) else G.flora.items_of(k):
				var r := float(FloraDefs.LIST[it.k].get("r", 0.4)) * float(it.get("s", 1.0))
				if FloraDefs.LIST[it.k].t in ["tree", "rock"] and not G.flora.gone.has(it.id) and G.flat((it.p as Vector3) - p).length() < 0.6 + r and G.flat((it.p as Vector3) - me).length() < 1.35 + r:
					return true
	for id: String in G.flora.stumps:
		var o: Vector3 = G.flora.stumps[id].it.p
		if G.flat(o - p).length() < 1.0 and G.flat(o - me).length() < 1.7:
			return true
	return false


## Сколько ещё шагнуть до предмета работы, чтобы достать до него рукой: 0 - уже достаёт.
static func short(q: Person, s: Dictionary) -> float:
	if not s.do in HARD or s.do == "dig" or not s.has("face"):
		return 0.0
	var to := ((s.face as Vector3) - q.global_position) * Vector3(1, 0, 1)
	if s.has("track"):
		# Туша лежит ниже груди, луч проходит над ней: меряем по её длине.
		var c := s.track as Creature
		return maxf(0.0, to.length() - ARM - c.length() * 0.3) if c and c.dead else 0.0
	if s.has("flesh"):
		return maxf(0.0, to.length() - ARM - float(s.flesh) * 0.3)
	if to.length() < ARM:
		return 0.0
	var a := q.global_position + Vector3(0, 0.75, 0)
	var h := G.ray(a, a + to.normalized() * minf(to.length(), 3.2), G.LAYER_BUILD | G.LAYER_TREE | G.LAYER_VEHICLE | G.LAYER_LOOSE, [q.get_rid()])
	var d := to.length() if h.is_empty() else G.flat((h.position as Vector3) - a).length()
	return maxf(0.0, d - ARM + 0.15)


# --- козлы и верстак


static func _own(q: Person) -> Node3D:
	return q.get_node_or_null("Bench") as Node3D


## Поставить перед собой то, на чём работают: козлы с бревном, сколачиваемый ящик, походную наковальню.
static func _bench(q: Person, kind: String, face: Vector3) -> void:
	clear(q)
	var n := Node3D.new()
	n.name = "Bench"
	q.add_child(n)
	n.top_level = true
	n.add_to_group("bench")
	q._bench = true
	# Ставит туда, куда повернётся работать, а не куда смотрел на ходу.
	var to := (face - q.global_position) * Vector3(1, 0, 1)
	var f := to.normalized() if to.length() > 0.1 else Vector3(-sin(q._yaw), 0, -cos(q._yaw))
	var p := q.global_position + f * 0.92
	p.y = G.world.surface(p.x, p.z, q.global_position.y + 0.8)
	n.global_transform = Transform3D(Basis(Vector3.UP, atan2(-f.x, -f.z)), p)
	n.set_meta("kind", kind)
	if kind == "forge":
		var a := G.model("f_anvil", n)
		var box := a.mesh.get_aabb()
		a.position = -Vector3(box.get_center().x, box.position.y, box.get_center().z)
		return
	var m := MeshInstance3D.new()
	m.mesh = _trestles() if kind == "saw" else _frame()
	m.material_override = G.mat("solid")
	Shade.cast(m, true)
	n.add_child(m)
	if kind == "saw":
		var l := G.model("p_log1", n)
		l.scale = Vector3(1.9, 0.24, 0.24)
		l.position = Vector3(0, 0.80, 0)


## Наковальня деревни: в кузнице, а без неё - у общего огня.
static func anvil(v: Dictionary) -> Vector3:
	for i in mini((v.done as Array).size(), (v.plots as Array).size()):
		if v.done[i] == "smith":
			var at := G.vec(v.plots[i])
			for id in G.build.structure.near(at + Vector3(0, 0.6, 0), 4.5):
				var p: Build.Piece = G.build.parts.get(id)
				if p and p.item == "anvil":
					return p.xf.origin - Vector3(0, p.size.y * 0.5, 0)
			return at
	return v.fire


static func clear(q: Person) -> void:
	var n := _own(q)
	if n:
		n.name = "Gone"
		n.queue_free()


static var _made := {}


## Козлы: два косых креста, на них ложится бревно.
static func _trestles() -> ArrayMesh:
	if not _made.has("saw"):
		var s := Shaped.Soup.new()
		var c := Color("8a5f3a")
		for x: float in [-0.55, 0.55]:
			Props.bar(s, Vector3(x, 0.0, -0.30), Vector3(x, 0.98, 0.17), 0.035, 0.035, c, 12.0)
			Props.bar(s, Vector3(x, 0.0, 0.30), Vector3(x, 0.98, -0.17), 0.035, 0.035, c, 12.0)
		Props.bar(s, Vector3(-0.55, 0.42, 0.0), Vector3(0.55, 0.42, 0.0), 0.03, 0.03, c, 12.0)
		_made.saw = Shaped.to_mesh(s)
	return _made.saw


## Начатая работа: рама из брусков на чурбаках, поверх доски.
static func _frame() -> ArrayMesh:
	if not _made.has("build"):
		var s := Shaped.Soup.new()
		var dark := Color("8a5f3a")
		var pale := Color("c99a62")
		for x: float in [-0.45, 0.45]:
			Props.bar(s, Vector3(x, 0.0, 0.0), Vector3(x, 0.46, 0.0), 0.13, 0.13, dark, 12.0)
		for z: float in [-0.20, 0.20]:
			Props.bar(s, Vector3(-0.68, 0.51, z), Vector3(0.68, 0.51, z), 0.045, 0.045, dark, 12.0)
		for i in 4:
			Props.bar(s, Vector3(-0.48 + i * 0.31, 0.575, -0.30), Vector3(-0.48 + i * 0.31, 0.575, 0.30 if i < 3 else 0.12), 0.13, 0.02, pale, 12.0)
		_made.build = Shaped.to_mesh(s)
	return _made.build


# --- карьер, глинище, бамбук


## Откуда деревня берёт сырьё. {at, do, it}: камень бьют у валуна или скалы, глину копают у воды или в одной яме, бамбук рубят.
## Пусто - взять неоткуда.
static func source(v: Dictionary, kind: String, from: Vector3, taken: Dictionary) -> Dictionary:
	if kind == "bamboo":
		var it := _nearest(v.p, from, 60.0, taken, func(d: Dictionary) -> bool: return (d.get("give", {}) as Dictionary).has("bamboo"))
		return {} if it.is_empty() else {"at": it.p, "do": "chop", "it": it}
	if kind in ["block", "stone", "ashlar"]:
		var it := _nearest(v.p, from, 60.0, {}, func(d: Dictionary) -> bool: return d.t == "rock")
		if not it.is_empty():
			return {"at": it.p, "do": "ore", "it": it}
	return {"at": pit(v, "stone" if kind in ["block", "stone", "ashlar"] else "clay"), "do": "dig"}


## Ближнее к точке живое дерево. INF - рядом нет.
static func tree(c: Vector3, far: float) -> Vector3:
	var best := Vector3.INF
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			for it: Dictionary in G.flora._near.get(Flora.cell(c) + Vector2i(dx, dz), {}).get("items", []):
				if FloraDefs.LIST[it.k].t == "tree" and not G.flora.gone.has(it.id) and G.flat((it.p as Vector3) - c).length() < far:
					far = G.flat((it.p as Vector3) - c).length()
					best = it.p
	return best


static func _nearest(c: Vector3, from: Vector3, far: float, taken: Dictionary, test: Callable) -> Dictionary:
	var best := {}
	var bs := far
	for k: Vector2i in G.flora._near:
		if G.flat(Vector3((k.x + 0.5) * Flora.CELL, 0, (k.y + 0.5) * Flora.CELL) - c).length() > far + Flora.CELL:
			continue
		for it: Dictionary in G.flora._near[k].items:
			if taken.has(it.id) or G.flora.gone.has(it.id) or it.get("young", false) or not test.call(FloraDefs.LIST[it.k]) or absf((it.p as Vector3).y - c.y) > 9.0 or G.flat((it.p as Vector3) - c).length() < 11.0 or Seaway.depth(it.p) > 0.6:  # со дна не берут
				continue
			var s := G.flat((it.p as Vector3) - c).length() * 0.5 + G.flat((it.p as Vector3) - from).length() * 0.5
			if s < bs:
				bs = s
				best = it
	return best


## Одна и та же яма на всю деревню: где нужное выходит наверх, а нет такого места - за околицей у воды.
static func pit(v: Dictionary, kind: String) -> Vector3:
	var key := str(v.id) + kind
	if _pits.has(key):
		return _pits[key]
	var want: Array = [1, 5, 6] if kind == "stone" else [4, 19]
	var best := Vector3.INF
	var bs := 1e9
	for i in 72:
		var a := i * 2.4
		var r := 21.0 + (i % 9) * 3.0
		var p: Vector3 = v.p + Vector3(cos(a), 0, sin(a)) * r
		if G.world.water_level(p.x, p.z) > -900.0 or not G.build.structure.near(Vector3(p.x, v.p.y + 1.0, p.z), 4.0).is_empty() or G.world.road(p.x, p.z) > 0.1:
			continue
		p.y = G.world.top(p.x, p.z)
		if absf(p.y - v.p.y) > 8.0:
			continue
		var s := r
		var hit := false
		for deep: float in [0.3, 0.9]:
			hit = hit or G.world.material(p - Vector3(0, deep, 0)) in want
		if not hit:
			s += 40.0
			for d: Vector3 in [Vector3(5, 0, 0), Vector3(-5, 0, 0), Vector3(0, 0, 5), Vector3(0, 0, -5)]:
				if G.world.water_level(p.x + d.x, p.z + d.z) > -900.0:
					s -= 20.0
					break
		if s < bs:
			bs = s
			best = p
	if best == Vector3.INF:
		best = v.p + Vector3(28, 0, 0)
		best.y = G.world.top(best.x, best.z)
	_pits[key] = best
	return best


## Яма у лагеря: на сухом свободном месте, всегда одна и та же.
static func dugout(c: Vector3) -> Vector3:
	var key := "%d:%d" % [roundi(c.x / 4.0), roundi(c.z / 4.0)]
	if _pits.has(key):
		return _pits[key]
	var best := c + Vector3(12, 0, 0)
	for i in 40:
		var a := i * 2.4 + 0.6
		var p := c + Vector3(cos(a), 0, sin(a)) * (11.0 + i * 0.3)
		p.y = G.world.top(p.x, p.z)
		if G.world.water_level(p.x, p.z) < -900.0 and absf(p.y - c.y) < 3.0 and G.build.structure.near(p + Vector3(0, 0.6, 0), 2.6).is_empty() and G.flora.pick_near(p + Vector3(0, 0.4, 0), 1.6).is_empty():
			best = p
			break
	best.y = G.world.top(best.x, best.z)
	_pits[key] = best
	return best


## Рабочее место ремесленника: {at - где стоять, face - куда смотреть}. Пусто - работать негде: нет поля, кузницы, воды.
static func place(q: Person) -> Dictionary:
	var v := q.village
	var want: String = {"farmer": "field", "smith": "smith", "weaver": "craft", "fisher": "pier"}.get(q.role, "")
	if q.kid:
		return {}
	var own := _public(q)
	if not own.is_empty():
		return own
	if want == "":
		return {}
	var has := false
	for i in mini((v.done as Array).size(), (v.plots as Array).size()):
		if v.done[i] == want and G.flat(G.vec(v.plots[i]) - q.job).length() < 1.0:
			has = true
	if not has and q.role != "fisher":
		return {}
	match q.role:
		"farmer":
			var a := G.rng.randf() * TAU
			var at := q.job + Vector3(cos(a), 0, sin(a)) * G.rng.randf_range(0.8, 2.6)
			return {"at": at, "face": q.job + (at - q.job) * 0.2}
		"smith":
			var an := anvil(v)
			var out: Vector3 = ((v.fire as Vector3) - an) * Vector3(1, 0, 1)
			return {"at": an + out.normalized() * 0.95, "face": an}
		"fisher":
			# Удят у воды: с пристани или с берега, не дальше сорока шагов от дома.
			var c: Vector3 = q.job if has else v.fire
			for i in 48:
				var a := i * 2.4 + float(q.seed_v % 7)
				var p := c + Vector3(cos(a), 0, sin(a)) * (1.0 + i * (0.25 if has else 0.9))
				var d := Vector3(cos(a), 0, sin(a))
				for k in 8:
					var w := p + d.rotated(Vector3.UP, k * TAU / 8.0) * 2.2
					if G.world.water_level(p.x, p.z) < -900.0 and G.world.water_level(w.x, w.z) - G.world.top(w.x, w.z) > 0.4:
						p.y = G.world.top(p.x, p.z)
						return {"at": p, "face": w}
			return {}
	return {"at": q.job + Vector3(G.rng.randf_range(-1.8, 1.8), 0, G.rng.randf_range(-1.8, 1.8)), "face": q.job}


## Кому какая общественная постройка - место работы, и как часто туда идут. Только те, куда входят с улицы, не отворяя дверей.
const PLACES: Dictionary = {"smith": [["forge"], 1.0], "weaver": [["ropewalk"], 0.6], "trader": [["market_hall"], 0.7], "fisher": [["boatshed"], 0.3], "builder": [["boatshed"], 0.4], "farmer": [["threshing"], 0.35]}


static func _public(q: Person) -> Dictionary:
	var want: Array = PLACES.get(q.role, [])
	var t: Quarter.Town = G.folk.quarter.towns.get(q.village.id)
	if want.is_empty() or t == null or G.rng.randf() > float(want[1]):
		return {}
	for i: int in t.real:
		var l: Array = q.village.lots[i]
		if not t.real[i].done or not Publics.is_key(l[4]) or not Publics.kind(l[4]) in want[0]:
			continue
		var f := Quarter.xf(l)
		for s: Dictionary in Publics.spots(l[4]):
			var at: Vector3 = f * (s.at as Vector3)
			if not G.folk.people.any(func(o: Person) -> bool: return is_instance_valid(o) and o != q and G.flat(o.global_position - at).length() < 0.8):
				return {"at": at, "face": at + f.basis * Basis(Vector3.UP, s.yaw) * Vector3(0, 0, -1.0)}
	return {}


## След копки: комья земли, глины или камня у места. Со временем пропадает, а где копают часто - куча растёт.
static func scar(p: Vector3, kind := "dirt") -> void:
	if G.player.global_position.distance_to(p) > 70.0 or G.world.top(p.x, p.z) > p.y + 1.8:
		return  # далеко или под землёй: в шахте и так всё видно
	var n: Node3D = null
	for o: Node in G.tree.get_nodes_in_group("scar"):
		if (o as Node3D).global_position.distance_to(p) < 1.6:
			n = o
	if n == null:
		n = Node3D.new()
		n.add_to_group("scar")
		G.folk.add_child(n)
		n.global_position = Vector3(p.x, G.world.top(p.x, p.z), p.z)
	n.set_meta("t", G.sky.time)
	var k := n.get_child_count()
	if k < HEAPS:
		var m := G.item_model({"id": kind if Items.has(kind) else "dirt", "n": 1}, n)
		var a := k * 2.1 + 0.4
		m.scale *= 2.4 - k * 0.22
		m.position = Vector3(cos(a), 0, sin(a)) * (0.0 if k == 0 else 0.42) + Vector3(0, 0.02, 0)
		m.rotation.y = a
	for o: Node in G.tree.get_nodes_in_group("scar"):
		if absf(G.sky.time - float(o.get_meta("t"))) > SCAR:
			o.queue_free()
