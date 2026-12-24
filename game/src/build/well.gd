class_name Well
## Колодец из кучи: вырыл яму до воды, накидал рядом камней, палок, досок и брёвен - стоит сруб с воротом.
## Его можно снять и переставить на другую яму.

const NEED: Dictionary = {"rock": 14.0, "stick": 3.0, "plank": 3.0, "wood": 1.0}
static var NAMES: Dictionary = Lang.deep({"rock": "камней", "stick": "палок", "plank": "досок", "wood": "брёвен"})
const DEEP := 1.2


## Яма до воды рядом с этим местом: её середина на уровне земли. INF - нет такой.
static func pit(at: Vector3, r := 3.6) -> Vector3:
	var sum := Vector3.ZERO
	var n := 0
	for i in range(-6, 7):
		for j in range(-6, 7):
			var p := at + Vector3(i, 0, j) * r / 6.0
			var l := G.world.water_level(p.x, p.z)
			if l < -900.0:
				continue
			var top := G.world.height(p.x, p.z)
			if top - l > DEEP * 0.6 and G.world.density(Vector3(p.x, l + 0.4, p.z)) < 0.0:
				sum += Vector3(p.x, top, p.z)
				n += 1
	return sum / n if n > 0 else Vector3.INF


## Стенки ямы: настоящий край вокруг середины, чтобы сруб сел ровно.
static func seat(c: Vector3) -> Vector3:
	var y := 0.0
	for i in 8:
		y += G.world.top(c.x + cos(i * TAU / 8.0) * 1.15, c.z + sin(i * TAU / 8.0) * 1.15) / 8.0
	return Vector3(c.x, y, c.z)


static func option(at: Vector3) -> Dictionary:
	var c := pit(at)
	if c == Vector3.INF:
		return {}
	var use: Array[LooseItem] = []
	var lack := PackedStringArray()
	for k: String in NEED:
		var g := Heap.gather(c, k, 4.6)
		if float(g.n) + 0.05 < float(NEED[k]):
			lack.append("%s %d" % [NAMES[k], ceili(float(NEED[k]) - float(g.n))])
		var left := float(NEED[k])
		for q: LooseItem in g.items:
			if left > 0.0:
				use.append(q)
				left -= float(q.st.get("n", 1)) * (q.size().x / 4.0 if k == "wood" else 1.0)
	return {"n": Lang.t("Сделать колодец"), "st": {"id": "well", "n": 1}, "about": Lang.t("сруб с воротом над ямой"), "items": use, "no": "" if lack.is_empty() else Lang.t("Не хватает: ") + ", ".join(lack), "done": func() -> void: put(seat(c), G.player.yaw)}


static func put(at: Vector3, yaw: float) -> void:
	var size: Vector3 = Items.get_def("well").part.size
	G.build.add("well", Transform3D(Basis(Vector3.UP, yaw), at + Vector3(0, size.y * 0.5 - 0.12, 0)), size, {})


## Есть ли под колодцем вода.
static func wet(p: Vector3) -> bool:
	return pit(p, 1.2) != Vector3.INF
