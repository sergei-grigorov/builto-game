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
	var box := func(c: Vector3, e: Vector3, col: Color, kind: float) -> void:
		Shaped._beam(s, PackedVector3Array([c - Vector3(e.x, 0, 0), c + Vector3(e.x, 0, 0)]), [Vector3(0, 0, e.z), Vector3(0, 0, e.z)], [Vector3(0, e.y, 0), Vector3(0, e.y, 0)], col, kind)
	# Поддон с песком: огонь не касается палубы.
	box.call(Vector3(0, -h.y + 0.04, 0), Vector3(h.x, 0.04, h.z), Shaped.DARK, 12.0)
	if iron:
		for x: float in [-0.42, 0.42]:
			for z: float in [-0.24, 0.24]:
				box.call(Vector3(x, -h.y + 0.14, z), Vector3(0.03, 0.08, 0.03), k.top, 0.0)
		box.call(Vector3(0, -0.02, 0), Vector3(h.x - 0.06, 0.24, h.z - 0.08), k.body, 0.0)
	else:
		# Кладка рядами со сдвигом.
		for r in 4:
			var y := -h.y + 0.15 + r * 0.155
			for i in 4:
				var w := (h.x * 2.0 - 0.10) / 4.0
				var x := -h.x + 0.05 + w * (i + 0.5) + (0.05 if r % 2 else -0.02)
				var c: Color = (k.body as Color) * (0.90 + 0.13 * fmod(i * 0.61 + r * 0.37, 1.0))
				c.a = 1.0
				box.call(Vector3(clampf(x, -h.x + w * 0.5, h.x - w * 0.5), y, 0), Vector3(w * 0.5 - 0.008, 0.074, h.z - 0.05 - 0.01 * (i % 2)), c, 13.0)
	box.call(Vector3(0, h.y - 0.17, 0), Vector3(h.x, 0.035, h.z), k.top, 0.0 if iron else 13.0)
	# Топка с дверцей и отсветом.
	var hot: bool = int(data.get("fuel", 0)) > 0
	box.call(Vector3(0.16, -0.10, h.z - 0.06), Vector3(0.17, 0.12, 0.03), Color(0.13, 0.11, 0.11), 0.0)
	box.call(Vector3(0.16, -0.12, h.z - 0.035), Vector3(0.12, 0.06, 0.012), Color(1.0, 0.58, 0.18) if hot else Color(0.25, 0.20, 0.19), 0.0)
	# Котёл и труба.
	var pot := Vector3(0.18, h.y - 0.02, -0.02)
	for i in 8:
		var a := i * TAU / 8.0
		var q := (i + 1) * TAU / 8.0
		var ring := [[0.13, -0.11], [0.20, -0.03], [0.21, 0.08], [0.18, 0.13]]
		for j in 3:
			var pa := pot + Vector3(cos(a) * ring[j][0], ring[j][1], sin(a) * ring[j][0])
			var pb := pot + Vector3(cos(q) * ring[j][0], ring[j][1], sin(q) * ring[j][0])
			var pc := pot + Vector3(cos(q) * ring[j + 1][0], ring[j + 1][1], sin(q) * ring[j + 1][0])
			var pd := pot + Vector3(cos(a) * ring[j + 1][0], ring[j + 1][1], sin(a) * ring[j + 1][0])
			s.quad(pa, pb, pc, pd, Vector3(cos(a), 0, sin(a)), Color(0.24, 0.24, 0.27), 0.0, pot)
		s.tri(pot + Vector3(0, 0.10, 0), pot + Vector3(cos(a) * 0.18, 0.10, sin(a) * 0.18), pot + Vector3(cos(q) * 0.18, 0.10, sin(q) * 0.18), Vector3.UP, Color(0.66, 0.40, 0.22), 0.0, pot)
	Shaped._beam(s, PackedVector3Array([Vector3(-0.36, h.y - 0.14, -0.20), Vector3(-0.36, h.y + 0.72, -0.20)]), [Vector3(0.075, 0, 0), Vector3(0.075, 0, 0)], [Vector3(0, 0, 0.075), Vector3(0, 0, 0.075)], k.top, 0.0 if iron else 13.0)
	# Леер вокруг плиты, чтобы посуда не съезжала в качку.
	for z: float in [-h.z + 0.02, h.z - 0.02]:
		box.call(Vector3(0, h.y - 0.05, z), Vector3(h.x - 0.02, 0.012, 0.012), Color(0.5, 0.42, 0.26), 0.0)
	var n := 0
	for id: String in data.get("meals", {}):
		n += int(data.meals[id])
	for i in mini(n, 6):
		var c := Vector3(-0.38 + 0.17 * (i % 2), h.y - 0.10, 0.02 + 0.13 * (i / 2) - 0.02)
		box.call(c, Vector3(0.06, 0.035, 0.055), Color(0.72, 0.52, 0.33), 0.0)
		box.call(c + Vector3(0, 0.034, 0), Vector3(0.045, 0.006, 0.04), Color(0.70, 0.36, 0.16), 0.0)


static func of(v: Vehicle) -> Build.Piece:
	for p in v.parts:
		if p.data.get("form", "") == "galley":
			return p
	return null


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
		a.list.append(Acts.act(Lang.t("Подложить"), id, "put", 0.4, func() -> void:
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
