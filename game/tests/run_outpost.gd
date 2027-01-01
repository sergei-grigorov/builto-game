extends RefCounted
## Жильё у стройки: лагерь рядом - склад из него не уезжает и тара не «брошена» (n), строят все и далеко - лагерь переезжает (w),
## строит часть - у стройки второй лагерь, ночуют в нём, запись и возвращение (p), лежанка не срывается, бочонок не у огня,
## шалаш не вплотную к деревьям (b), еда не лежит в бочонке со шкурами (f).

var P: Player
var s: Squad
var Y: RefCounted
var land: Vector3


func run(t: Node, seed_v: int) -> void:
	Y = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	P = G.player
	s = G.folk.squad
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "nwpbf"
	land = load("res://tests/run_slipway.gd").new()._shore(t)
	for c: String in only:
		G.sky.time = floorf(G.sky.time) + 1.36
		await call("_" + c, t)
		Engine.time_scale = 1.0
		s.yard.cancel("slip")
		s.yard.line.clear()
		s.yard.o = {}
		s.yard.at = Vector3.INF
		s.site = {}
		G.build.lifting = true
		for q: Build.Piece in G.build.parts.values().filter(func(e: Build.Piece) -> bool: return e.folk == 0 and e.v == null and (e.data.has("camp_box") or e.data.has("tent"))):
			G.build.remove(q.id)
		G.build.lifting = false
		for f: Fire in G.fires.list.duplicate():
			if f.camp and not f.folk:
				Kitchen.douse(f)
		s.camp = {}
		s.post = Outpost.new(s)
		for m: Dictionary in s.mates.duplicate():
			if s.person(m):
				s.person(m).queue_free()
		s.mates.clear()
		s._boxing = false
		s.depot = Vector3.INF


## n человек и лагерь в far метрах от берега, где строить. Лагерь ставят люди.
func _camp(t: Node, n: int, far: float) -> bool:
	# Место для лагеря: ровное и сухое, в нужной дали от берега.
	var at := Vector3.INF
	for i in 72:
		var d := Vector3(cos(i * TAU / 72.0), 0, sin(i * TAU / 72.0))
		var p: Vector3 = t.ground(land.x + d.x * far, land.z + d.z * far)
		if G.world.water_level(p.x, p.z) < -900.0 and range(8).all(func(k: int) -> bool: return G.world.water_level(p.x + cos(k * TAU / 8.0) * 12.0, p.z + sin(k * TAU / 8.0) * 12.0) < -900.0 and absf(G.world.top(p.x + cos(k * TAU / 8.0) * 7.0, p.z + sin(k * TAU / 8.0) * 7.0) - p.y) < 1.2):
			at = p
			break
	t.ok(at != Vector3.INF, "место под лагерь в %.0f м от берега" % far)
	if at == Vector3.INF:
		return false
	await t.stand(at + Vector3(0, 0.5, 0))
	load("res://tests/run_shipyard.gd").new()._hire(s, n, P.global_position)
	for i in n:
		s.mates[i].trade = ["cook", "build", "wood", "hunt", "build", "wood", "mine"][i % 7]
	s.store = {"log": 60, "plank": 60, "rope": 30, "fiber": 80, "stone": 40, "stick": 60, "bread": 120, "meat_cooked": 40, "hide": 20}
	await t.sec(2.0)
	var bad := s.make_camp(at)
	s.order({}, "own", true)
	Engine.time_scale = 5.0
	for i in 120:
		await t.sec(2.0)
		if s._camp_next().is_empty() and not s._tare("keg").is_empty():
			break
	Engine.time_scale = 1.0
	t.ok(bad == "" and s._camp_next().is_empty(), "лагерь стоит: мест %d, %s" % [s.beds().size(), bad])
	return true


## Приказ строить судно 14 м у берега. who - кому, пусто - всем.
func _lay(t: Node, who: Array = []) -> Vector3:
	await t.stand(Vector3(land.x, G.world.top(land.x, land.z) + 0.5, land.z))
	s.only = who
	var y := s.yard
	y.order(14.0)
	var bad := y.place_slip()
	t.ok(bad == "", "место под стапель: %s" % bad)
	y.want("slip")
	y.want("keel")
	s.only = []
	return y.at


func _boxes() -> Array:
	return G.build.parts.values().filter(func(p: Build.Piece) -> bool: return p.data.has("camp_box"))


func _n(t: Node) -> void:
	if not await _camp(t, 5, 34.0):
		return
	var at: Vector3 = s.camp.at
	var store := s.depot
	var c: Vector3 = await _lay(t)
	t.ok(G.flat(s.depot - store).length() < 0.5, "до стройки %.0f м: склад остался в лагере" % G.flat(c - at).length())
	Engine.time_scale = 5.0
	await t.till(func() -> bool: return s.yard.ship() != null, 240.0)
	Engine.time_scale = 1.0
	# Отошёл и вернулся: верфь заново находит судно, а склад и лагерь прежние.
	await t.stand(t.ground(at.x + 260.0, at.z) + Vector3(0, 0.5, 0))
	await t.sec(12.0)
	s.yard._keel = null
	s.yard.adopt(c, 120.0)
	await t.stand(at + Vector3(2, 0.6, 2))
	await t.sec(8.0)
	t.ok(is_same(s.camp.get("at"), s.camp.at) and (s.camp.at as Vector3).distance_to(at) < 0.1 and not s.post.on() and G.flat(s.depot - store).length() < 0.5, "вернулся: лагерь тот же, склад в %.1f м от прежнего места" % G.flat(s.depot - store).length())
	var box := _boxes()
	t.ok(not box.is_empty(), "тара в лагере: %d" % box.size())
	for p: Build.Piece in box:
		P.acts.list.clear()
		Squad.box_options(P.acts, p)
		t.ok(not P.acts.label.contains(Lang.t("лагерь ушёл")), "не брошена: %s" % P.acts.label.replace("\n", ", "))


func _w(t: Node) -> void:
	if not await _camp(t, 5, 130.0):
		return
	var old: Vector3 = s.camp.at
	var ids := s.camp_ids()
	var c: Vector3 = await _lay(t)
	Engine.time_scale = 4.0
	await t.till(func() -> bool: return G.flat((s.camp.at as Vector3) - old).length() > 20.0, 60.0)
	t.ok(G.flat((s.camp.at as Vector3) - c).length() < 60.0 and G.flat(s.depot - (s.camp.at as Vector3)).length() < 16.0, "лагерь переехал к стройке: было %.0f м, стало %.0f" % [G.flat(old - c).length(), G.flat((s.camp.at as Vector3) - c).length()])
	t.ok(s.mates.all(func(m: Dictionary) -> bool: return m.job in Outpost.SITE), "дела прежние: %s" % [s.mates.map(func(m: Dictionary) -> String: return m.job)])
	await t.till(func() -> bool: return s._camp_next().is_empty(), 200.0)
	var left := ids.filter(func(id: int) -> bool: return G.build.parts.has(id)).size()
	t.ok(s._camp_next().is_empty() and s.beds().size() >= 6, "на новом месте спят все: мест %d" % s.beds().size())
	t.ok(left == 0, "старый разобран: осталось деталей %d из %d" % [left, ids.size()])
	t.ok(Array(G.told).any(func(e: String) -> bool: return e.contains(Lang.t("переносим туда лагерь"))), "сказали, куда ушли: %s" % [Array(G.told).slice(-5)])
	var at: Vector3 = s.camp.at
	await t.till(func() -> bool: return s.yard.ship() != null, 200.0)
	t.ok(s.yard.ship() != null and (s.camp.at as Vector3).distance_to(at) < 0.1, "киль лежит, лагерь больше не переезжает")


func _p(t: Node) -> void:
	if not await _camp(t, 7, 130.0):
		return
	var old: Vector3 = s.camp.at
	var store := s.depot
	var who := s.mates.filter(func(m: Dictionary) -> bool: return m.trade in ["build", "wood"])
	var c: Vector3 = await _lay(t, who)
	Engine.time_scale = 4.0
	await t.till(func() -> bool: return s.post.on(), 60.0)
	t.ok(s.post.on() and s.post.men.size() == who.size() and G.flat((s.post.camp.get("at", Vector3.ZERO) as Vector3) - c).length() < 60.0, "второй лагерь у стройки, в нём %d из %d" % [s.post.men.size(), s.mates.size()])
	t.ok((s.camp.at as Vector3).distance_to(old) < 0.1 and G.flat(s.depot - store).length() < 0.5, "прежний на месте, склад в нём")
	if not s.post.on():
		return
	await t.till(func() -> bool: return bool(s.post.inside(func() -> bool: return s._camp_next().is_empty())), 200.0)
	var beds: Array = s.post.inside(s.beds)
	t.ok(beds.size() >= who.size() and beds.size() <= who.size() + 2, "мест в нём %d на %d" % [beds.size(), who.size()])
	t.ok(who.all(func(m: Dictionary) -> bool: return s.bed_of(m) in beds) and s.mates.filter(func(m: Dictionary) -> bool: return not m in who).all(func(m: Dictionary) -> bool: return s.bed_of(m) != null and not s.bed_of(m) in beds), "строителям стелют у стройки, остальным в прежнем")
	# Запись и загрузка.
	var kept: Dictionary = JSON.parse_string(JSON.stringify(s.save()))
	var again := Outpost.new(s)
	again.restore(kept.post)
	t.ok(again.on() and again.men.size() == who.size() and (again.camp.at as Vector3).distance_to(s.post.camp.at) < 0.1, "в записи второй лагерь есть")
	# Ночь: строители спят у стройки.
	s.yard.line.erase("keel")
	G.sky.time = floorf(G.sky.time) + 0.93
	await t.sec(60.0)
	var far := who.map(func(m: Dictionary) -> float: return G.flat(s.person(m).global_position - (s.post.camp.at as Vector3)).length() if s.person(m) and s.post.on() else 999.0)
	t.ok(far.all(func(d: float) -> bool: return d < 24.0), "ночью строители у своего костра: %s" % [far.map(func(d: float) -> int: return int(d))])
	G.sky.time = floorf(G.sky.time) + 1.3
	# Бросили стройку - второй лагерь снимают.
	for m: Dictionary in who:
		s.order(m, "own")
	await t.till(func() -> bool: return not s.mates.any(s.post._resident), 30.0)
	t.ok(s.post.on(), "на минуту отвлеклись - лагерь не снимают")
	s.post._last = G.sky.time - 1.0
	await t.till(func() -> bool: return not s.post.on(), 30.0)
	t.ok(not s.post.on() and (s.camp.at as Vector3).distance_to(old) < 0.1, "стройку оставили - вернулись в прежний лагерь")


func _b(t: Node) -> void:
	if not await _camp(t, 5, 60.0):
		return
	var beds := s.beds()
	t.ok(beds.all(func(p: Build.Piece) -> bool: return G.build._propped(p)), "лежанки на земле стоят прочно: %d" % beds.size())
	for p: Build.Piece in beds:
		var o := G.build.add("plank", Transform3D(Basis.IDENTITY, p.xf.origin + Vector3(0, 0.5, 0)), Vector3(0.6, 0.05, 0.2), {}, true)
		G.build.remove(o)
	await t.sec(3.0)
	t.ok(beds.all(func(p: Build.Piece) -> bool: return G.build.parts.has(p.id)), "рядом убрали доску - лежанки на месте: %d из %d" % [beds.filter(func(p: Build.Piece) -> bool: return G.build.parts.has(p.id)).size(), beds.size()])
	var near := INF
	for p: Build.Piece in _boxes():
		for f: Fire in G.fires.list:
			near = minf(near, G.flat(f.global_position).distance_to(G.flat(p.xf.origin)))
	t.ok(near > 2.5, "тара не у огня: ближе всего %.1f м" % near)
	# Роща вокруг: шалаши не жмутся к стволам и кустам.
	var gap := INF
	for p: Build.Piece in beds:
		for k: Vector2i in G.flora._near:
			for it: Dictionary in G.flora._near[k].items:
				if FloraDefs.LIST[it.k].t in ["tree", "bush", "berry"] and not G.flora.gone.has(it.id):
					gap = minf(gap, G.flat(it.p).distance_to(G.flat(p.xf.origin)))
	t.ok(gap > 1.5, "от лежанок до ближнего ствола или куста %.1f м" % gap)


func _f(t: Node) -> void:
	await t.sec(0.1)
	t.ok(Cargo.foul({"id": "keg", "load": [{"id": "meat", "n": 3}]}, "hide") and Cargo.foul({"id": "crate", "load": [{"id": "hide", "n": 3}]}, "bread") and not Cargo.foul({"id": "keg", "load": [{"id": "meat", "n": 3}]}, "bread") and not Cargo.foul({"id": "crate", "load": [{"id": "bread", "n": 3}]}, "wedge"), "шкуры с едой не кладут, хлеб к мясу - кладут")
	s.store = {"meat": 20, "hide": 20, "resin": 6, "berries": 10}
	t.ok(s.kept("keg").keys() == ["meat", "berries"] and s.kept("bale").keys() == ["hide"], "в бочонках %s, в тюках %s" % [s.kept("keg").keys(), s.kept("bale").keys()])
