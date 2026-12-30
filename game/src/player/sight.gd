class_name Sight
## На что игрок смотрит на самом деле. Формы столкновений проще вида: туша лежит, а её столбик стоит торчком; у колодезного
## ворота брусок вокруг вала, а ведро и вода под ним; у куста тела нет вовсе. Здесь луч проверяет сами грани видимых моделей.

static var _tri: Dictionary = {}  # сетка -> её грани


## Ближайшее видимое на отрезке: {position, normal, d, и что это: beast, piece, fire, thing, plant} или пусто.
static func first(a: Vector3, b: Vector3) -> Dictionary:
	var best := {}
	for c in G.fauna.list:
		if c.dead and c.global_position.distance_squared_to(a) < 25.0:
			var form := c.look()
			for q: Array in form:
				best = _nearer(best, a, b, q[0], q[1], "beast", c)
			if best.is_empty() and not form.is_empty():
				# Уши, хвост и рёбра тонкие: чуть мимо тоже считается.
				var side := (b - a).cross(Vector3.UP).normalized() * 0.045
				var up := side.cross(b - a).normalized() * 0.045
				for off: Vector3 in [side, -side, up, -up]:
					for q: Array in form:
						best = _nearer(best, a, b + off, q[0], q[1], "beast", c)
	var mid := (a + b) * 0.5
	var r := a.distance_to(b) * 0.5
	for id in G.build.structure.near(mid, r + 1.2):
		var p: Build.Piece = G.build.parts.get(id)
		if p != null and p.body != null and solid_lies(p):
			best = _nearer(best, a, b, faces(G.mesh(p.mesh)), Build.visual_xf(p), "piece", p)
	for f in G.fires.list:
		if f.global_position.distance_squared_to(mid) < (r + 1.6) * (r + 1.6):
			for q: Array in f.look():
				best = _nearer(best, a, b, q[0], q[1], "fire", f)
	for n: Node in G.loose.get_children():
		var q := n as LooseItem
		# Валун и сложные предметы стоят на земле в грубой оболочке; у бревна и ящика она по размеру.
		if q and q._mi and q.global_position.distance_squared_to(mid) < 9.0 and (Props.has(q.st.id) or Items.get_def(q.st.id).get("heavy", false)) and not q.is_queued_for_deletion():
			best = _nearer(best, a, b, faces(q._mi.mesh), q._mi.global_transform, "thing", q)
	for k: Vector2i in _cells(mid, r + 1.5):
		for it: Dictionary in G.flora._near.get(k, {}).get("items", []):
			var dx: float = it.p.x - mid.x
			var dz: float = it.p.z - mid.z
			var wide: float = r + 1.6 * float(it.s)
			if dx * dx + dz * dz > wide * wide or G.flora.chops.has(it.id):
				continue
			var d: Dictionary = FloraDefs.LIST[it.k]
			if d.t in ["bush", "berry", "pick"] or d.t == "rock" and not d.has("h"):
				best = _nearer(best, a, b, faces(G.mesh(G.flora._mesh_name(d, it, 0))), Flora.item_xf(it), "plant", it)
	return best


## Крона, с которой есть что сорвать. Ствол у яблони тонкий, а смотрят на яблоки: по одному стволу кнопки было не найти.
static func fruit(a: Vector3, b: Vector3) -> Dictionary:
	var best := {}
	var mid := (a + b) * 0.5
	for k: Vector2i in _cells(mid, a.distance_to(b) * 0.5 + 1.6):
		for it: Dictionary in G.flora._near.get(k, {}).get("items", []):
			var d: Dictionary = FloraDefs.LIST[it.k]
			if d.m != "apple" or not G.flora.has_fruit(it):
				continue
			var c: Vector3 = (it.p as Vector3) + Vector3(0, 2.3 * float(it.s), 0)
			var r := 1.3 * float(it.s)
			var at := a.lerp(b, 0.15)
			if a.distance_to(c) > r:
				var h := Geometry3D.segment_intersects_sphere(a, b, c, r)
				if h.is_empty():
					continue
				at = h[0]
			elif b.y < a.y:
				continue  # стоит под кроной и смотрит под ноги
			var far := a.distance_to(at)
			if best.is_empty() or far < float(best.d):
				best = {"position": at, "normal": (at - c).normalized(), "d": far, "plant": it}
	return best


## Вид этой вещи не совпадает с её бруском: у мебели, ворота, козел и прочего, что нарисовано своей моделью.
static func solid_lies(p: Build.Piece) -> bool:
	return p.fix != "" and not p.data.has("poly") and not p.data.has("form") and Items.get_def(p.item).part.get("real", false)


## То же, что Flora.pick_near и crop_near, но смотрит только там, где это растение может быть, а не всю округу и не все грядки мира.
static func pick(p: Vector3, r: float) -> Dictionary:
	var best := {}
	var bd := r
	var far := (r + 0.55) * (r + 0.55)
	for k: Vector2i in _cells(p, r + 0.6):
		for it: Dictionary in G.flora._near.get(k, {}).get("items", []):
			var at: Vector3 = it.p
			var dx := at.x - p.x
			var dz := at.z - p.z
			if dx * dx + dz * dz > far:
				continue
			var d: Dictionary = FloraDefs.LIST[it.k]
			if not d.t in ["pick", "bush", "berry"]:
				continue
			var dist := p.distance_to(at + Vector3(0, 0.12 if d.t == "pick" else 0.45, 0)) - (0.0 if d.t == "pick" else 0.55)
			if d.t == "berry" and G.flora.gone.has("b" + str(it.id)):
				dist += 0.15
			if dist < bd:
				bd = dist
				best = it
	return best


static func crop(p: Vector3, r: float) -> String:
	var best := ""
	var bd := r
	if G.flora.crops.is_empty():
		return best
	for x in range(-2, 3):
		for z in range(-2, 3):
			var k := Flora.crop_key(p + Vector3(x * 0.8, 0, z * 0.8))
			if G.flora.crops.has(k):
				var d := (G.flora.crops[k].p as Vector3).distance_to(p)
				if d < bd:
					bd = d
					best = k
	return best


static func _cells(p: Vector3, r: float) -> Dictionary:
	var out := {}
	for x: float in [-r, 0.0, r]:
		for z: float in [-r, 0.0, r]:
			out[Flora.cell(p + Vector3(x, 0, z))] = true
	return out


## Грани сетки, готовые к проверке лучом: [грани, коробка]. На каждую сетку считается один раз, и считает рабочий поток: главный ждал бы
## видеосервер до конца кадра, и первый взгляд на новую вещь дёргал картинку. Пока не готово - пусто, это кадр-другой.
static func faces(m: Mesh) -> Array:
	if m == null:
		return []
	if _tri.has(m):
		return _tri[m]
	if not _due.has(m):
		_due[m] = true
		G.job(func() -> void:
			var lists := range(m.get_surface_count()).map(func(s: int) -> Array: return m.surface_get_arrays(s))
			_faced.call_deferred(m, shell(_corners(lists))), false, Vector3.INF, false)
	return []


static var _due := {}  # чьи грани сейчас считают


static func _faced(m: Mesh, got: Array) -> void:
	if _due.erase(m):
		_tri[m] = got


static var _ask: Variant = null  # чьи точки ещё не спросили: имена сеток


## Грани всего, на что игрок станет смотреть, готовят на загрузке: первый взгляд на костёр или куст ждал видеосервера. Точки спрашивает
## главный поток, понемногу за кадр, а дерево граней строит рабочий, из своей копии. until - до какой мкс можно. Правда - спросили всё.
static func warm(until: int) -> bool:
	if _ask == null:
		var names := {}
		for id: String in Items.all:
			var d: Dictionary = Items.all[id]
			if d.has("part") and d.part.get("real", false):
				names[d.part.mesh] = ""
		for d in FloraDefs.LIST:
			if d.t in ["bush", "berry", "pick"] or d.t == "rock" and not d.has("h"):
				for i in int(d.get("v", 1)):
					var n := "%s%d" % [d.get("m", ""), i]
					names[n + "_l0" if G.has_mesh(n + "_l0") else n] = ""
			elif d.t == "tree":
				# Не грани, а то, докуда достаёт хвоя: первое дерево у самых глаз останавливало кадр, см. Flora._skirt.
				for i in int(d.get("v", 1)):
					var n := "%s%d" % [d.get("m", ""), i]
					names[n + "_l0" if G.has_mesh(n + "_l0") else n] = "хвоя"
		names["f_fire"] = ""
		for q in Oven.LIST:
			names["f_" + str(q.id)] = ""
		for n: String in G._people:
			if n.begins_with("a_") and n.ends_with("_far"):
				names[n] = "шкура"  # по ней ищут место раны, см. Creature.hide_of
		_ask = names.keys().map(func(n: String) -> Array: return [n, names[n]])
	while not (_ask as Array).is_empty():
		if Time.get_ticks_usec() > until:
			return false
		var q: Array = (_ask as Array).pop_back()
		var name: String = q[0]
		var what: String = q[1]
		var m := G.mesh(name) if what != "шкура" else G.people(name)
		if m == null or what == "" and _tri.has(m) or what == "хвоя" and Flora._skirts.has(name) or what == "шкура" and Creature._hides.has(name.trim_prefix("a_").trim_suffix("_far")):
			continue
		var lists := []
		for s in m.get_surface_count():
			lists.append(m.surface_get_arrays(s))
		G.job(func() -> void:
			var got: Variant = Flora.skirt_of(lists[0]) if what == "хвоя" else shell(_corners(lists))
			_warmed.call_deferred(m, name, what, got), true, Vector3.INF, false)
	return true


static func _warmed(m: Mesh, name: String, what: String, got: Variant) -> void:
	if _ask == null or got.is_empty():
		return
	if what == "хвоя":
		Flora._skirts[name] = got
	elif what == "шкура":
		Creature._hides.get_or_add(name.trim_prefix("a_").trim_suffix("_far"), got[0])
	elif not _tri.has(m):
		_tri[m] = got


## Углы всех граней. Свой счёт, а не Mesh.get_faces: та запоминает ответ в самой сетке, и двум потокам разом её звать нельзя.
static func _corners(lists: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for a: Array in lists:
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		if a[Mesh.ARRAY_INDEX] == null:
			out.append_array(v)
			continue
		for i: int in a[Mesh.ARRAY_INDEX]:
			out.append(v[i])
	return out


static func shell(tri: PackedVector3Array) -> Array:
	if tri.size() < 3:
		return []
	var t := TriangleMesh.new()
	t.create_from_faces(tri)
	var box := AABB(tri[0], Vector3.ZERO)
	for p in tri:
		box = box.expand(p)
	return [t, box.grow(0.02)]


## Где отрезок входит в модель. form - из faces или shell. Пусто - мимо.
static func cross(a: Vector3, b: Vector3, form: Array, xf: Transform3D) -> Dictionary:
	if form.is_empty() or form[0] == null:
		return {}
	var inv := xf.affine_inverse()
	var la := inv * a
	var lb := inv * b
	var box: AABB = form[1]
	if not box.has_point(la) and not box.intersects_segment(la, lb):
		return {}
	var h := (form[0] as TriangleMesh).intersect_segment(la, lb)
	if h.is_empty():
		return {}
	return {"position": xf * (h.position as Vector3), "normal": (inv.basis.transposed() * (h.normal as Vector3)).normalized()}


static func _nearer(best: Dictionary, a: Vector3, b: Vector3, form: Array, xf: Transform3D, what: String, one: Variant) -> Dictionary:
	var h := cross(a, b, form, xf)
	if h.is_empty():
		return best
	h.d = a.distance_to(h.position)
	if not best.is_empty() and float(best.d) <= float(h.d):
		return best
	h[what] = one
	return h
