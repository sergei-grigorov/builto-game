class_name Scrap
## Лом: сделанное из кучи или на верстаке разбивают топором или молотком обратно на палки, доски и камни. Четверть пропадает,
## бревно целым уже не станет - выходят доски.

const KEEP := 0.75
## Чем и насколько хорошо ломают: [дерево, камень и металл]. Неподходящим тоже можно, но дольше, и он быстрее тупится.
const FORCE: Dictionary = {"axe": [1.0, 0.3], "pick": [0.5, 1.0], "hammer": [0.45, 0.9], "hoe": [0.3, 0.3], "shovel": [0.3, 0.35], "rock": [0.22, 0.3]}


static func force(kind: String, wood: bool) -> float:
	return float(FORCE[kind][0 if wood else 1]) if FORCE.has(kind) else 0.0


## Во сколько раз быстрее тупится инструмент не по материалу.
static func wear(kind: String, wood: bool) -> float:
	return 1.0 if force(kind, wood) > 0.8 or kind == "rock" else 2.0


## Из чего вещь: у печи, лежанки или камбуза бывает по нескольку рецептов.
static func mark(r: Dictionary) -> String:
	var n := 0
	for q: Dictionary in Recipes.list:
		n += 1 if q.out == r.out else 0
	return (r.need as Dictionary).keys()[0] if n > 1 and int(Items.get_def(r.out).get("st", 20)) == 1 and not Items.get_def(r.out).has("tool") else ""


static func woody(st: Dictionary) -> bool:
	return not of(st).keys().any(func(id: String) -> bool: return id in ["stone", "brick", "block"] or id.begins_with("ingot"))


## Что останется от вещи: {ид: сколько}. Пусто - ломать на части нечего.
static func of(st: Dictionary) -> Dictionary:
	match str(st.id):
		"trestle":
			return {"stick": maxi(1, roundi(float(st.get("k", 2)) * 0.8)), "fiber": 1}
		"slipway":
			return {"plank": 9, "stick": 4}
		"pallet":
			return {"plank": 3}
		"helm":
			return _keep({"stick": 8, "rope": 2})
		"mast", "yard":
			var logs := maxi(1, roundi(float(st.get("l", 4.0)) / 4.0))
			return {"plank": logs * 3, "stick": logs * 2}
		"well":
			return _keep({"stone": Well.NEED.rock, "stick": Well.NEED.stick, "plank": Well.NEED.plank, "log": ceili(float(Well.NEED.wood))})
	for o: Dictionary in Oven.LIST:
		if o.id == st.id and int(o.stones) > 0:
			return _keep({"stone": o.stones})
	var d := Items.get_def(st.id)
	var made: bool = d.has("part") and d.part.get("real", false) or Props.has(st.id) or d.has("fire") or Machine.is_kind(st.id)
	if not made or d.has("tool") or str(st.id).begins_with("sail") or st.id in ["lashed", "brand", "brush", "window"]:
		return {}
	for r: Dictionary in Recipes.list:
		if r.out == st.id and int(r.n) == 1 and (not st.has("of") or (r.need as Dictionary).has(st.of)):
			return _keep(r.need)
	return {}


static func _keep(need: Dictionary) -> Dictionary:
	var out := {}
	for id: String in need:
		var n := float(need[id]) * KEEP
		if id.begins_with("log"):
			out["plank"] = int(out.get("plank", 0)) + maxi(2, roundi(n * 4.0))
			out["stick"] = int(out.get("stick", 0)) + maxi(1, roundi(n * 2.0))
		elif not id in ["wedge", "nails", "resin", "clay"] and Items.has(id):
			out[id] = int(out.get(id, 0)) + maxi(1, roundi(n))
	return out


## Рассыпать лом на месте вещи: доски и палки по одной-две, мелочь кучкой.
static func spread(what: Dictionary, xf: Transform3D, size: Vector3) -> void:
	var wide := clampf(maxf(size.x, size.z) * 0.6, 0.5, 3.0)
	G.snd.at("crack", xf.origin)
	Heap.cloud(xf.origin, clampf(wide, 1.0, 2.6), "place_stone" if what.has("stone") or what.has("brick") else "place_wood")
	for id: String in what:
		var piles := mini(int(what[id]), 6)
		for i in piles:
			var a := G.rng.randf() * TAU
			var o := xf.origin + Vector3(cos(a), 0, sin(a)) * wide * sqrt(G.rng.randf()) + Vector3(0, 0.25 + 0.05 * i, 0)
			G.loose.spawn({"id": id, "n": (int(what[id]) + i) / piles}, Transform3D(Basis(Vector3.UP, G.rng.randf() * TAU), o), Vector3(0, 0.8, 0))
