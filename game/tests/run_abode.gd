extends RefCounted
## Нутро судов: обжитая палуба, трюм с товаром рейса, кладовая и крюйт-камера. Ничего не торчит сквозь борт и палубу, не стоит
## в проёмах, у трапов и под пушками; пустое судно - пустой трюм; пока внутрь не смотрят, ничего не рисуется.
## Буквы: k - кеч, b - бриг, f - флейт, g - галеон, i - индиаман, p - кадры.

const KIND: Dictionary = {"k": "ketch", "b": "brig", "f": "fluyt", "g": "galleon", "i": "indiaman"}
const LOAD: Dictionary = {"plank": 40, "log": 5, "cloth": 60, "grain": 160, "salt": 60, "fish_cooked": 90, "stone": 60, "rope": 40, "axe": 6}


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.2
	G.sky.time = 3.42
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "kbfgi"
	var at: Vector3 = Y._sea()
	G.player.set_physics_process(false)
	G.player.global_position = at + Vector3(0, 40, 90)
	await t.sec(1.0)
	for k in only.replace("p", ""):
		await one(t, KIND[k], at, only.contains("p"))


func one(t: Node, kind: String, at: Vector3, pics: bool) -> void:
	var u := Time.get_ticks_msec()
	var v := Shipwright.spawn(kind, Transform3D(Basis.IDENTITY, at + Vector3(0, 0.4, 0)), 3)
	u = Time.get_ticks_msec() - u
	v.moored = true
	await t.sec(1.5)
	var keel: Build.Piece = v.parts.filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "keel")[0]
	var home: Dictionary = keel.data.get("home", {})
	t.ok(not home.is_empty(), "%s: обжит, собран за %d мс" % [kind, u])
	if home.is_empty():
		v.queue_free()
		return
	var lv := Berth.levels(v)
	var q := Berth.quarters(v)
	var men := int(home.men)
	var count := func(id: String) -> int: return v.parts.filter(func(p: Build.Piece) -> bool: return p.item == id).size()
	print("    настилы ", lv.map(func(l: Dictionary) -> float: return snappedf(float(l.y), 0.01)), " живут на ", lv.find(q), " людей ", men, " гамаков ", count.call("hammock"), " лежанок ", count.call("bedroll"), " столов ", count.call("table"), " концы ", home.get("ends", []), " мест в трюме ", Hold.racks(v).size())
	t.ok((home.b as Array).size() >= mini(men, 4), "%s: постелей %d на %d человек" % [kind, home.b.size(), men])
	t.ok(v.parts.any(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "galley"), "%s: есть очаг" % kind)
	t.ok(Berth.missing(v, mini(men, home.b.size())).is_empty(), "%s: своей команде довешивать нечего" % kind)
	t.ok(not Berth.seat(v, 0, men).is_empty(), "%s: за столом есть место" % kind)
	# Настоящее не стоит в проёмах и под откатом пушек.
	for l: Dictionary in lv:
		for p in v.parts:
			if not (p.data.has("berth") or p.data.get("form", "") == "galley") or p.fix == "sling" or absf(p.xf.origin.y - float(l.y) - 0.5) > 1.0:
				continue
			var r := Abode._flat(p.xf, p.size)
			for e: Array in l.pits:
				if r.intersects(Rect2(e[0], e[2], float(e[1]) - float(e[0]), float(e[3]) - float(e[2]))):
					t.ok(false, "%s: %s в проёме люка" % [kind, p.item])
	# Мелочь и товар: всё внутри корпуса и между своими палубами.
	var s := Yard.ship_of(keel)
	var hull := Abode.Hull.new(s, keel.xf)
	for i in lv.size():
		var l: Dictionary = lv[i]
		var how := "mess" if is_same(l, q) else "hold" if i == 0 else "guns" if int(l.guns) > 0 else "orlop" if i == 1 and lv.find(q) > 1 else ""
		var tier := {"l": l, "s": Shaped.Soup.new(), "box": [], "busy": Abode.blocks(v.parts, l), "how": how, "roof": lv.slice(i + 1).map(func(o: Dictionary) -> Dictionary: return o.wide)}
		if how == "":
			continue
		var ms := Time.get_ticks_msec()
		AbodeKit.fill(tier, hull, v.parts, home)
		ms = Time.get_ticks_msec() - ms
		var out := 0
		var worst := Vector3.ZERO
		var far := 0.0
		var bare := 0
		for p: Vector3 in tier.s.v:
			if p.y > float(l.above) - 0.35 and absf(p.x) < hull.side(p.z, p.y) - 0.3 and not AbodeKit._roof(tier, p.x, p.z, p.z):
				bare += 1
			var over := maxf(absf(p.x) - maxf(hull.side(p.z, p.y), _deck(lv, i, p)) - 0.10, maxf(float(l.y) - 0.03 - p.y, p.y - float(l.above) - 0.02))
			if over > 0.0:
				out += 1
				if over > far:
					far = over
					worst = p
		print("    ярус %d (%s): вершин %d за %d мс, твёрдого %d" % [i, how, tier.s.v.size(), ms, tier.box.size()])
		t.ok(out == 0, "%s, ярус %d: сквозь борт и палубу ничего не торчит (%d, хуже всего на %.2f у %s)" % [kind, i, out, far, str(worst.snappedf(0.01))])
		t.ok(bare == 0, "%s, ярус %d: в воздухе ничего не висит (%d)" % [kind, i, bare])
		var lane: Array = tier.box.filter(func(b: Array) -> bool: return absf(b[0].x) - b[1].x * 0.5 < 0.33)
		t.ok(lane.is_empty(), "%s, ярус %d: проход свободен" % [kind, i])
		for b: Array in tier.box:
			var r := Rect2(b[0].x - b[1].x * 0.5, b[0].z - b[1].z * 0.5, b[1].x, b[1].z)
			for p in v.parts:
				if p.item == "ladder" and absf(p.xf.origin.y - float(l.y) - 1.0) < 1.3 and r.intersects(Abode._flat(p.xf, p.size)):
					t.ok(false, "%s: у трапа стоит лишнее %s" % [kind, str(b)])
	var racks := Hold.racks(v)
	if lv.size() > 2:
		for r: Dictionary in racks:
			for e: Array in lv[1].pits:
				if r.at.x > float(e[0]) and r.at.x < float(e[1]) and r.at.z > float(e[2]) and r.at.z < float(e[3]):
					t.ok(false, "%s: груз под люком" % kind)
	t.ok(racks.size() >= (4 if kind == "ketch" else 10), "%s: мест под груз %d" % [kind, racks.size()])
	t.ok(Abode._goods({}, racks, []).is_empty(), "%s: без груза трюм пуст" % kind)
	var goods := Abode._goods(LOAD, racks, [])
	var kinds := {}
	for k: String in goods:
		kinds[k] = goods[k].size()
	t.ok(kinds.size() >= (2 if kind == "ketch" else 4), "%s: товар рейса в трюме: %s" % [kind, str(kinds)])
	# Издали нутра нет, изнутри есть. Большое судно спрятано, пока его корпус лепят в рабочем потоке: ждём, когда покажется.
	await load("res://tests/run_ships.gd").ready(t, v)
	await t.sec(1.0)
	var slings := v.parts.filter(func(p: Build.Piece) -> bool: return p.fix == "sling" and p.node)
	t.ok(slings.all(func(p: Build.Piece) -> bool: return not p.node.visible), "%s: издали гамаки не рисуются (%d)" % [kind, slings.size()])
	v.set_meta("load", LOAD)
	G.player.global_position = v.global_transform * Vector3(0, float(q.y) + 0.1, 0)
	await t.sec(4.0)
	t.ok(slings.all(func(p: Build.Piece) -> bool: return not p.node.visible and v.abode._drawn.has(p)), "%s: изнутри гамаки идут общей сеткой" % kind)
	t.ok(v.abode != null and v.abode._tiers.size() == lv.size() and v.abode._tiers[lv.find(q)].visible, "%s: ярусов слеплено %d" % [kind, v.abode._tiers.size() if v.abode else 0])
	if pics:
		await _pics(t, v, kind, lv, q)
	G.player.global_position = at + Vector3(0, 40, 90)
	await t.sec(1.0)
	t.ok(v.abode._tiers.all(func(n: Node3D) -> bool: return not n.visible), "%s: ушли - снова пусто" % kind)
	v.lost = true
	v.queue_free()
	await t.sec(0.5)


## Докуда у борта лежит палуба над головой: в круглом носу между шпангоутами борт шире, чем по прямой от одного до другого.
func _deck(lv: Array, i: int, p: Vector3) -> float:
	if i + 1 >= lv.size() or p.y < float(lv[i].y) + 1.5:
		return 0.0
	var w: Array = lv[i + 1].wide.get(floori(p.z / 0.25), [0.0, 0.0])
	return maxf(-float(w[0]), float(w[1]))


func _pics(t: Node, v: Vehicle, kind: String, lv: Array, q: Dictionary) -> void:
	for i in lv.size():
		var l: Dictionary = lv[i]
		if float(l.above) > 1e8 or i > lv.find(q) and int(l.guns) == 0:
			continue
		var z := Abode.middle(l)
		var y := float(l.y)
		var n := "ns_%s_%d_" % [kind, i]
		await eye(t, v, Vector3(0.35, y + 1.6, z.y - 1.8), Vector3(-0.2, y + 0.9, z.y - 7.0), n + "aft")
		await eye(t, v, Vector3(-0.35, y + 1.6, z.x + 2.0), Vector3(0.2, y + 0.9, z.x + 8.0), n + "fore")
		await eye(t, v, Vector3(-0.4, y + 1.6, (z.x + z.y) * 0.5), Vector3(1.6, y + 0.8, (z.x + z.y) * 0.5 + 2.4), n + "mid1")
		await eye(t, v, Vector3(0.4, y + 1.6, (z.x + z.y) * 0.5 + 1.0), Vector3(-1.6, y + 0.8, (z.x + z.y) * 0.5 - 1.6), n + "mid2")
		if i == 0 and lv.size() > 2:
			await eye(t, v, Vector3(0.2, y + 1.6, z.x + 3.4), Vector3(0.0, y + 0.7, z.x), n + "store")
			await eye(t, v, Vector3(-0.2, y + 1.6, z.y - 3.6), Vector3(0.1, y + 0.8, z.y), n + "powder")
	for p in v.parts:
		if p.data.get("form", "") == "galley":
			await eye(t, v, Vector3(-signf(p.xf.origin.x) * 0.5, float(q.y) + 1.6, p.xf.origin.z + 1.3), p.xf.origin + Vector3(0, 0.3, 0), "ns_%s_cook" % kind)
		elif p.item == "table" and p.data.get("berth", "") == "t0":
			await eye(t, v, p.xf.origin + Vector3(-signf(p.xf.origin.x) * 1.3, 0.95, 1.4), p.xf.origin + Vector3(0, 0.3, 0), "ns_%s_table" % kind)


func eye(t: Node, v: Vehicle, from: Vector3, to: Vector3, name: String) -> void:
	var P := G.player
	for i in 3:
		P.global_position = v.global_transform * from - Vector3(0, P._eye, 0)
		var d := (v.global_transform.basis * (to - from)).normalized()
		P.yaw = atan2(-d.x, -d.z)
		P.pitch = asin(d.y)
		P.reset_physics_interpolation()
		await t.sec(0.35)
	print("      ", name, " вырез ", v.bilge.slot, " держит ", v.bilge.held, " дыр ", v.bilge.holes.size(), " вода ", snappedf(v.water, 0.02), " отсеки ", v.bilge.rooms.map(func(r: Dictionary) -> float: return snappedf(float(r.water), 0.01)), " кадров/с ", Engine.get_frames_per_second())
	await t.shot(name)
