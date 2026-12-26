class_name Galley
## Камбуз: корабельная печь из камня, глины или железа. Стоит на палубе в кубрике, кок готовит на ней из запасов трюма,
## готовые миски ждут тут же. Топка закрыта, поэтому судно не загорится. Годится и для лагеря.

const KINDS: Dictionary = {
	"galley_stone": {"body": Color(0.62, 0.57, 0.57), "top": Color(0.45, 0.42, 0.44), "t": 26.0, "burn": 10},
	"galley_clay": {"body": Color(0.79, 0.50, 0.36), "top": Color(0.62, 0.38, 0.27), "t": 22.0, "burn": 12},
	"galley_iron": {"body": Color(0.33, 0.34, 0.38), "top": Color(0.22, 0.23, 0.26), "t": 15.0, "burn": 16},
}
const SIZE := Vector3(1.04, 0.92, 0.72)
const MOST := 12  # мисок помещается
const FUEL: Dictionary = {"firewood": 6, "log": 14, "charcoal": 10, "coal": 14, "stick": 1}


static func plan(st: Dictionary, hit: Dictionary, t: Build.Piece, yaw: float) -> Dictionary:
	var s := Yard.ship_of(t)
	var b := Basis(Vector3.UP, yaw)
	if s:
		var fw := s.xf.basis.x
		b = Basis(Vector3.UP, atan2(-fw.z, fw.x) + snappedf(yaw - atan2(-fw.z, fw.x), PI * 0.5))
	var at: Vector3 = hit.position
	var bad := ""
	if (hit.normal as Vector3).y < 0.7:
		bad = Lang.t("Камбуз ставят на палубу или на пол")
	return {"yard": true, "xf": Transform3D(b, at + Vector3(0, SIZE.y * 0.5, 0)), "size": SIZE, "data": {"form": "galley", "keel": s.rid if s else 0, "kind": st.id, "fuel": 0, "meals": {}}, "bad": bad, "target": t, "cost": 1, "why": Lang.t("Печь для кубрика: кок готовит из тюков, готовое берут здесь же")}


static func soup(s: Shaped.Soup, data: Dictionary) -> void:
	var k: Dictionary = KINDS[data.kind]
	var h := SIZE * 0.5
	var iron: bool = data.kind == "galley_iron"
	var black := Color(0.27, 0.28, 0.32)
	# Поддон с песком: огонь не касается палубы.
	Props.plate(s, Vector3(0, -h.y + 0.045, 0), Vector3(h.x, 0.045, h.z), Shaped.DARK, 12.0)
	var front := h.z - 0.05  # где лицо печи
	if iron:
		# Чугунная бочка на гнутых ножках, вокруг обручи.
		for x: float in [-0.33, 0.33]:
			for z: float in [-0.20, 0.20]:
				Shaped.tube(s, PackedVector3Array([Vector3(x, -0.10, z * 0.9), Vector3(x * 1.10, -0.24, z * 1.20), Vector3(x * 1.06, -h.y + 0.11, z * 1.05), Vector3(x * 1.20, -h.y + 0.085, z * 1.28)]), [Vector3(0.045, 0, 0), Vector3(0.040, 0, 0), Vector3(0.032, 0, 0), Vector3(0.040, 0, 0)], [Vector3(0, 0, 0.045), Vector3(0, 0, 0.040), Vector3(0, 0, 0.032), Vector3(0, 0.026, 0)], k.top, 16.0, 8, 0.9, 0.5)
		var path := PackedVector3Array()
		var up := []
		var side := []
		for q: Vector2 in [Vector2(-0.47, 0.62), Vector2(-0.44, 0.86), Vector2(-0.36, 1.0), Vector2(0.36, 1.0), Vector2(0.44, 0.86), Vector2(0.47, 0.62)]:
			path.append(Vector3(q.x, 0.02, 0))
			up.append(Vector3(0, 0.245 * q.y, 0))
			side.append(Vector3(0, 0, 0.295 * q.y))
		Shaped.tube(s, path, up, side, k.body, 16.0, 16, 0.78, 0.0)
		front = 0.285
	else:
		# Кладка рядами со сдвигом: пухлые камни вокруг тёмной середины, в щелях не просвечивает.
		Props.bar(s, Vector3(-h.x + 0.10, -0.03, 0), Vector3(h.x - 0.10, -0.03, 0), h.z - 0.11, 0.33, (k.body as Color) * 0.55, 13.0)
		for r in 4:
			var y := -h.y + 0.165 + r * 0.152
			var cut: Array = [-0.48, -0.20, 0.10, 0.48] if r % 2 else [-0.48, -0.30, 0.0, 0.24, 0.48]
			for i in cut.size() - 1:
				var c: Color = (k.body as Color) * (0.92 + 0.13 * fmod(i * 0.61 + r * 0.37, 1.0))
				c.a = 1.0
				var x0: float = cut[i] + 0.006
				var x1: float = cut[i + 1] - 0.006
				Shaped.tube(s, PackedVector3Array([Vector3(x0, y, 0), Vector3(x1, y, 0)]), [Vector3(0, 0.080, 0), Vector3(0, 0.080, 0)], [Vector3(0, 0, h.z - 0.045), Vector3(0, 0, h.z - 0.045)], c, 13.0, 12, 0.5, 0.9)
	Props.plate(s, Vector3(0, h.y - 0.165, 0), Vector3(h.x - 0.01, 0.045, h.z - 0.01), k.top, 16.0 if iron else 13.0)
	# Топка с дверцей и отсветом.
	var hot: bool = int(data.get("fuel", 0)) > 0
	Shaped.tube(s, PackedVector3Array([Vector3(0.14, -0.05, front - 0.04), Vector3(0.14, -0.05, front + 0.035)]), [Vector3(0.175, 0, 0), Vector3(0.175, 0, 0)], [Vector3(0, 0.125, 0), Vector3(0, 0.125, 0)], black, 16.0, 14, 0.55, 0.5)
	Shaped.tube(s, PackedVector3Array([Vector3(0.14, -0.06, front + 0.02), Vector3(0.14, -0.06, front + 0.046)]), [Vector3(0.120, 0, 0), Vector3(0.120, 0, 0)], [Vector3(0, 0.070, 0), Vector3(0, 0.070, 0)], Color(1.0, 0.58, 0.18) if hot else Color(0.25, 0.20, 0.19), 0.0, 12, 0.6, 0.4)
	Shaped.ball(s, Vector3(0.275, 0.02, front + 0.05), Vector3(0.022, 0, 0), Vector3(0, 0.022, 0), Vector3(0, 0, 0.022), Color(0.88, 0.69, 0.24), 16.0, 8)
	# Котёл с ушками и труба с колпаком.
	var pot := Vector3(0.18, h.y - 0.115, -0.02)
	Shaped.lathe(s, pot, Vector3.UP, [[0.10, 0.0], [0.165, 0.02], [0.205, 0.075], [0.210, 0.14], [0.190, 0.18], [0.205, 0.198], [0.200, 0.215], [0.172, 0.212], [0.165, 0.185]], black, 16.0, 18)
	Shaped.lathe(s, pot, Vector3.UP, [[0.168, 0.185], [0.150, 0.192], [0.02, 0.196]], Color(0.76, 0.47, 0.25), 0.0, 14)
	for e: float in [-1.0, 1.0]:
		Shaped.tube(s, PackedVector3Array([pot + Vector3(0.195 * e, 0.16, -0.05), pot + Vector3(0.255 * e, 0.17, -0.035), pot + Vector3(0.255 * e, 0.17, 0.035), pot + Vector3(0.195 * e, 0.16, 0.05)]), [Vector3(0, 0.017, 0), Vector3(0, 0.017, 0), Vector3(0, 0.017, 0), Vector3(0, 0.017, 0)], [Vector3(0, 0, 0.017), Vector3(0.017, 0, 0), Vector3(0.017, 0, 0), Vector3(0, 0, 0.017)], black * 1.15, 16.0, 7, 1.0, 0.0)
	Shaped.lathe(s, Vector3(-0.36, h.y - 0.14, -0.20), Vector3.UP, [[0.098, 0.0], [0.100, 0.05], [0.078, 0.07], [0.076, 0.42], [0.090, 0.44], [0.090, 0.47], [0.076, 0.49], [0.074, 0.78], [0.105, 0.80], [0.110, 0.83], [0.080, 0.87], [0.02, 0.88]], k.top, 16.0 if iron else 13.0, 14)
	# Леер вокруг плиты, чтобы посуда не съезжала в качку.
	var brass := Color(0.72, 0.56, 0.28)
	for z: float in [-h.z + 0.045, h.z - 0.045]:
		for x: float in [-h.x + 0.05, h.x - 0.05]:
			Props.bar(s, Vector3(x, h.y - 0.13, z), Vector3(x, h.y - 0.03, z), 0.016, 0.016, brass, 16.0)
		Shaped.tube(s, PackedVector3Array([Vector3(-h.x + 0.03, h.y - 0.045, z), Vector3(h.x - 0.03, h.y - 0.045, z)]), [Vector3(0, 0.014, 0), Vector3(0, 0.014, 0)], [Vector3(0, 0, 0.014), Vector3(0, 0, 0.014)], brass, 16.0, 7, 1.0, 0.8)
	var n := 0
	for id: String in data.get("meals", {}):
		n += int(data.meals[id])
	for i in mini(n, 6):
		var c := Vector3(-0.38 + 0.17 * (i % 2), h.y - 0.12, -0.02 + 0.13 * (i / 2))
		Shaped.lathe(s, c, Vector3.UP, [[0.030, 0.0], [0.055, 0.018], [0.068, 0.050], [0.066, 0.060], [0.055, 0.054]], Color(0.78, 0.56, 0.35), 23.0, 12)
		Shaped.lathe(s, c, Vector3.UP, [[0.056, 0.046], [0.01, 0.052]], Color(0.76, 0.40, 0.18), 0.0, 10)


static func of(v: Vehicle) -> Build.Piece:
	var all := v.sort("form:galley")
	return all[0] if not all.is_empty() else null


static func touch(p: Build.Piece) -> void:
	p.data.ver = int(p.data.get("ver", 0)) + 1
	p.view = null
	p.away = null
	if p.v:
		p.v._dirty = true
	else:
		G.build.touch_region(p)


static func count(p: Build.Piece) -> int:
	var n := 0
	for id: String in p.data.meals:
		n += int(p.data.meals[id])
	return n


## Готовая миска: самое сытное вперёд.
static func serve(p: Build.Piece) -> String:
	for id: String in ["stew", "fish_cooked", "meat_cooked", "bread"] + Squad.EAT:
		if int(p.data.meals.get(id, 0)) > 0:
			p.data.meals[id] = int(p.data.meals[id]) - 1
			if int(p.data.meals[id]) <= 0:
				p.data.meals.erase(id)
			touch(p)
			return id
	return ""


## Приготовить одну закладку. have и take - откуда берут сырьё.
static func cook(p: Build.Piece, have: Callable, take: Callable) -> bool:
	if count(p) >= MOST:
		return false
	if int(p.data.fuel) <= 0:
		for id: String in FUEL:
			if int(have.call(id)) > 0:
				take.call(id)
				p.data.fuel = int(FUEL[id]) * int(KINDS[p.data.kind].burn) / 10
				break
		if int(p.data.fuel) <= 0:
			return false
	var meat := ""
	var veg := ""
	for id: String in Hold.RAW:
		if int(have.call(id)) > 0:
			if id == "meat" or id.begins_with("fish"):
				meat = id if meat == "" else meat
			else:
				veg = id if veg == "" else veg
	if meat == "" and veg == "":
		return false
	var out := "stew" if meat != "" and veg != "" else str(Hold.RAW[meat if meat != "" else veg])
	if meat != "":
		take.call(meat)
	if veg != "":
		take.call(veg)
	p.data.meals[out] = int(p.data.meals.get(out, 0)) + (2 if out == "stew" else 1)
	p.data.fuel = int(p.data.fuel) - 1
	touch(p)
	var at := p.xf if p.v == null else p.v.global_transform * p.xf
	Fx.dust(at * Vector3(-0.36, SIZE.y * 0.5 + 0.75, -0.2), 0.5, Color("c9c4c0"))
	G.snd.at("steam", at.origin, -12.0)
	return true


static func options(a: Acts, q: Build.Piece) -> void:
	var p: Build.Piece = q.v._real(q) if q.v else q
	var b := G.player.bag
	var id := a.hand_id()
	var n := count(p)
	a.label = Lang.t("%s\n%s, топлива на %d закладок") % [Items.title(p.data.kind), Lang.t("Готовых мисок: %d") % n if n > 0 else Lang.t("Готовой еды нет"), int(p.data.fuel)]
	if FUEL.has(id):
		a.list.append(Acts.act(Lang.t("Подложить"), "flame", "put", 0.4, func() -> void:
			p.data.fuel = int(p.data.fuel) + int(FUEL[id])
			b.use_hand()
			touch(p)
			G.snd.at("place_wood2", q.xf.origin), true))
	elif Hold.RAW.has(id):
		a.list.append(Acts.act(Lang.t("Готовить"), id, "put", 0.8, func() -> void:
			if not cook(p, func(i: String) -> int: return b.count(i) if i == id or FUEL.has(i) or i in ["carrot", "potato", "cabbage", "mushroom"] else 0, func(i: String) -> void: b.take(i, 1)):
				G.say(Lang.t("Плита полна") if count(p) >= MOST else Lang.t("Нужны дрова или уголь"), "bad"), true))
	if n > 0:
		a.list.append(Acts.act(Lang.t("Взять обед"), "bowl", "take", 0.4, func() -> void:
			var m := serve(p)
			if m != "":
				b.gain({"id": m, "n": 1}), true))
