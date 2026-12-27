extends RefCounted
## Борьба за судно: a - пробоина ниже воды в море, мешки и вёдра досуха; h - выше воды с качелей, бой прерывает, запись посередине;
## s - вёдрами по трапу большого судна; w - мелководье вброд; d - на глубине отказ, потом стапель, леса и новые доски.

var Y: RefCounted
var O: RefCounted
var crew: Squad
var _from := Vector3.ZERO


func run(t: Node, seed_v: int) -> void:
	Y = load("res://tests/run_yard.gd").new()
	O = load("res://tests/run_orders.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.1
	G.sky.time = 3.40
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "ashwd"
	crew = G.folk.crew
	_from = G.player.global_position
	for c: String in only:
		await call("_" + c, t)
		await _clean(t)


func _clean(t: Node) -> void:
	Engine.time_scale = 1.0
	for m: Dictionary in crew.mates.duplicate():
		var q := crew.person(m)
		if q:
			G.folk.people.erase(q)
			q.queue_free()
	crew.mates.clear()
	crew.mend = Repair.new(crew)
	crew.store = {}
	crew.scaf = {}
	crew.alert = ""
	if is_instance_valid(crew.vessel):
		crew.vessel.lost = true
		crew.vessel.queue_free()
	crew.vessel = null
	crew._vessel_at = Vector3.INF
	await t.sec(0.6)


## Судно с командой на воде; at - где, model - образец.
func _ship(t: Node, model: String, at: Vector3, men: int) -> Vehicle:
	var P := G.player
	P.set_physics_process(false)
	P.global_position = at + Vector3(0, 9, 14)
	await t.sec(6.0)
	var v := Shipwright.spawn(model, Transform3D(Basis(Vector3.UP, 0.5), Vector3(at.x, 0.2, at.z)))
	v.moored = true
	await t.sec(4.0)
	for i in 4:
		Hold.more(v)
	for q: Array in [["plank", 60], ["sandbag", 6], ["bucket", 4], ["rag", 2], ["bread", 40]]:
		Hold.put(v, q[0], q[1])
	O._hire(crew, G.folk.around(P.global_position, 3)[0], men)
	crew.vessel = v
	P.global_position = v.global_position + Vector3(0, 14, 0)
	await t.sec(2.5)
	return v


## Место на обшивке: на столько выше воды, у этой длины киля. Всё в мире.
func _side(v: Vehicle, x: float, up: float, side: float) -> Vector3:
	var y := Yard.ship_of(v.bilge.keel_piece)
	var i := Yard._segment(y, x)
	var best := Vector3.INF
	var bd := 1e9
	for j in y.rows() + 20:
		var p := Yard._bend(y, i, 0.5, func(st: Dictionary) -> Vector3: return Shaped.spot(st, j + 0.5, y.rows()))
		var w := y.xf * Vector3(p.x, p.y, p.z * side)
		var d := absf(w.y - G.water.level(w) - up)
		if d < bd:
			bd = d
			best = w
	return best


func _role(k: String) -> int:
	return crew.mend._count(k)


func _a(t: Node) -> void:
	print("  --- ниже воды в море")
	var v: Vehicle = await _ship(t, "cutter", Y._sea(), 6)
	var y := Yard.ship_of(v.bilge.keel_piece)
	t.ok(Repair.survey(y).is_empty() and v.water < 0.01, "судно целое и сухое: %.3f" % v.water)
	v.breach(_side(v, 1.5, -0.35, 1.0), 0.4)
	await t.sec(1.2)
	crew.mend.refresh(true)
	var low := crew.mend.leaks.filter(func(l: Dictionary) -> bool: return l.low)
	t.ok(not low.is_empty(), "пробоина ниже воды: поясов %d, %s" % [low.size(), crew.mend.note()])
	v.flood(0.08)
	var saw := {}
	var most := v.water
	var bags := Hold.count(v, "sandbag")
	var out := 0.0  # унесли вёдрами
	var was := v.water
	var shot := {}
	Engine.time_scale = 4.0
	var dry := 0.0
	for i in 900:
		await t.sec(0.4)
		most = maxf(most, v.water)
		if i % 25 == 0:
			print("      %3.0f с: вода %.2f, крен %.2f, щели %s, мель %s | %s" % [i * 0.4, v.water, v.global_basis.y.y, crew.mend.leaks.map(func(l: Dictionary) -> String: return "%.3f/%.3f%s" % [l.open, l.raw, "" if l.low else "^"]), v.stuck, ", ".join(crew.mend.chores.map(func(j: Dictionary) -> String: return "%s:%s %s" % [j.k, j.get("p", ""), (crew.person(j.m).brain as Mate).post.at.snapped(Vector3.ONE * 0.1) if crew.person(j.m) else "-"]))])
		for j: Dictionary in crew.mend.chores:
			saw[str(j.k) + ":" + str(j.get("p", ""))] = true
			var q := crew.person(j.m)
			var k := str(j.k) + "_" + str(j.get("p", ""))
			if q and k in ["plug_lay", "pail_pour", "pail_up", "wipe_rub"] and not shot.has(k):
				shot[k] = true
				Engine.time_scale = 1.0
				await Y._look(t, q.global_position + Vector3(0, 0.8, 0), v.global_basis * Vector3(1.9 * (1.0 if k == "pail_pour" else -1.0), 0.9, 1.6), "rp_" + k)
				G.player.set_physics_process(false)
				G.player.global_position = v.global_position + Vector3(0, 14, 0)
				Engine.time_scale = 4.0
		if v.water < Repair.DRY and _role("pail") == 0 and _role("wipe") == 0:
			dry += 1.0
			if dry > 4.0:
				break
	Engine.time_scale = 1.0
	print("    наибольшая вода %.2f, осталось %.3f, вёдер %d, видели %s" % [most, v.water, crew.mend.total, saw.keys()])
	t.ok(saw.has("plug:hole") and saw.has("plug:lay") and Hold.count(v, "sandbag") < bags, "мешки несут из трюма и закладывают: было %d, стало %d" % [bags, Hold.count(v, "sandbag")])
	t.ok(v.parts.any(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "bag"), "мешок лежит в пробоине")
	t.ok(["pail:fill", "pail:up", "pail:pour", "pail:down"].all(func(k: String) -> bool: return saw.has(k)), "черпают, поднимаются, льют за борт, спускаются")
	t.ok(saw.has("wipe:rub") and saw.has("wipe:wring"), "остаток собирают тряпкой и выжимают")
	t.ok(v.water < Repair.DRY, "трюм сухой: %.4f" % v.water)
	t.ok(not crew.mend.on and v.parts.any(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "bag"), "доской ниже воды без приказа не зашивают")
	# Люди вернулись к своим местам, вёдра в трюме.
	await t.sec(3.0)
	t.ok(crew.mend.chores.is_empty() and Hold.count(v, "bucket") == 4, "вёдра на месте: %d" % Hold.count(v, "bucket"))
	# Вода убывает от вёдер, а не сама.
	v.flood(0.05)
	for m: Dictionary in crew.mates:
		m.out = true
	var w0 := v.water
	await t.sec(4.0)
	t.ok(absf(v.water - w0) < 0.03, "без рук вода не уходит: %.3f и %.3f" % [w0, v.water])
	for m: Dictionary in crew.mates:
		m.erase("out")
	# Нечем: ни мешка, ни ткани, ни ведра, ни досок.
	crew.mend.chores.clear()
	for id: String in ["bucket", "plank", "sandbag", "rag"]:
		Hold.take(v, id, Hold.count(v, id))
	for m: Dictionary in crew.mates:
		(crew.person(m).brain as Mate).chore = {}
	await t.sec(3.0)
	t.ok(_role("pail") == 0 and crew.mend._said.has("bucket"), "вёдер нет и сделать не из чего - говорят, чего не хватает")


## Большое судно: из трюма по трапу на верхнюю палубу, встречные на трапе не толкутся.
func _s(t: Node) -> void:
	print("  --- вёдрами по трапу")
	var v: Vehicle = await _ship(t, "brig", Y._sea(), 7)
	v.flood(0.03)
	var w0 := v.water
	var low := 1e9
	var high := -1e9
	var jam := 0
	var climb := 0
	var shot := false
	Engine.time_scale = 4.0
	for i in 6000:  # трюм глубже прежнего: воды в нём больше
		await t.sec(0.2)
		var up := 0
		var down := 0
		for j: Dictionary in crew.mend.chores:
			var q := crew.person(j.m)
			if q == null or j.k != "pail":
				continue
			var y: float = (q.brain as Mate).post.at.y
			if j.p == "fill":
				low = minf(low, y)
			if j.p == "pour":
				high = maxf(high, y)
			if j in crew.mend._stairs["in"]:
				climb += 1
				up += 1 if j.p == "up" else 0
				down += 1 if j.p == "down" else 0
				if j.p == "up" and not shot and climb > 6:
					shot = true
					Engine.time_scale = 1.0
					await Y._look(t, q.global_position + Vector3(0, 1.0, 0), v.global_basis * Vector3(1.4, 0.8, 2.2), "rp_stairs")
					G.player.set_physics_process(false)
					G.player.global_position = v.global_position + Vector3(0, 16, 0)
					Engine.time_scale = 4.0
		jam += 1 if up > 0 and down > 0 else 0
		if v.water < Repair.DRY:
			break
	Engine.time_scale = 1.0
	t.ok(high - low > 1.4, "черпают внизу, льют с верхней палубы: %.1f и %.1f" % [low, high])
	t.ok(climb > 10 and jam == 0, "по трапу ходят в одну сторону: на трапе %d раз, встречных %d" % [climb, jam])
	t.ok(v.water < w0 * 0.2, "воды было %.2f, стало %.2f, вёдер %d" % [w0, v.water, crew.mend.total])
	t.ok(absf((w0 - v.water) - crew.mend.total * Repair.PAIL) < Repair.PAIL * 8.0, "убыло столько, сколько вынесли: %.2f и %.2f" % [w0 - v.water, crew.mend.total * Repair.PAIL])


func _h(t: Node) -> void:
	print("  --- выше воды с качелей")
	var v: Vehicle = await _ship(t, "cutter", Y._sea(), 6)
	var y := Yard.ship_of(v.bilge.keel_piece)
	for p in y.skins:
		p.data.paint = "8a3626"  # борт крашеный: новая доска должна быть такой же
	v._dirty = true
	var whole := y.skins.size()
	v.breach(_side(v, 1.5, 0.75, 1.0), 0.42)
	v.breach(_side(v, -2.0, 0.8, -1.0), 0.35)
	await t.sec(1.2)
	crew.mend.refresh(true)
	var n := crew.mend.leaks.size()
	t.ok(n >= 2 and not crew.mend.leaks.any(func(l: Dictionary) -> bool: return l.low), "две дыры выше воды, поясов %d" % n)
	await t.sec(5.0)
	t.ok(_role("hang") == 0, "без приказа за борт не лезут")
	crew.alert = "guns"
	var said := crew.command("mend")
	t.ok(not crew.mend.on, "в бою отказываются: %s" % said)
	crew.alert = ""
	var planks := Hold.count(v, "plank")
	said = crew.command("mend")
	t.ok(crew.mend.on, "приказ: %s" % said)
	Engine.time_scale = 3.0
	var ok: bool = await t.till(func() -> bool: return crew.mend.chores.any(func(j: Dictionary) -> bool: return j.k == "hang" and j.p == "nail" and j.get("got", false)), 60.0)
	t.ok(ok, "человек на качелях бьёт молотком")
	Engine.time_scale = 1.0
	if not ok:
		print("    ", crew.mend.chores.map(func(j: Dictionary) -> String: return "%s %s" % [j.k, j.get("p", "")]))
		return
	var j: Dictionary = crew.mend.chores.filter(func(o: Dictionary) -> bool: return o.k == "hang" and o.p == "nail")[0]
	var q := crew.person(j.m)
	var in_ := y.xf.affine_inverse() * q.global_position
	var hole: Vector3 = j.leak.at
	var broad := absf(hole.z)
	t.ok(absf(in_.z) > broad + 0.15 and absf(in_.z) < broad + 1.0 and signf(in_.z) == signf(hole.z), "сидит снаружи: %.2f от оси, борт %.2f" % [absf(in_.z), broad])
	t.ok(in_.y < hole.y + 0.15 and in_.y > hole.y - 1.3 and q.global_position.y > G.water.level(q.global_position) - 0.3, "напротив пробоины и не в воде: %.2f и %.2f" % [in_.y, hole.y])
	t.ok(is_instance_valid(j.swing) and (j.swing as Repair.Swing).ropes.size() == 2 and q.state == "sit", "качели на двух верёвках, сидит")
	t.ok(crew.mend.chores.any(func(o: Dictionary) -> bool: return o.k == "pass"), "наверху подручный")
	await Y._look(t, q.global_position + Vector3(0, 0.7, 0), y.xf.basis * Vector3(1.6, 0.5, 3.4 * signf(hole.z)), "rp_swing")
	await Y._look(t, q.global_position + Vector3(0, 0.7, 0), y.xf.basis * Vector3(6.0, 2.2, 7.0 * signf(hole.z)), "rp_swing_far")
	G.player.set_physics_process(false)
	G.player.global_position = v.global_position + Vector3(0, 14, 0)
	# Запись посередине: приказ и доски из рук целы.
	var d: Dictionary = JSON.parse_string(JSON.stringify(crew.save()))
	var s2 := Squad.new(true)
	s2.restore(d)
	var held := 0
	for o: Dictionary in crew.mend.chores:
		held += int(o.get("held", {}).get("plank", 0))
	t.ok(s2.mend.on and s2.count("plank") - crew.count("plank") == held and held > 0, "в записи приказ и %d досок из рук" % held)
	# Бой: бросают и поднимаются.
	crew.alert = "guns"
	Engine.time_scale = 3.0
	ok = await t.till(func() -> bool: return _role("hang") == 0 and _role("pass") == 0, 30.0)
	t.ok(ok and not v.get_children().any(func(c: Node) -> bool: return c is Repair.Swing and not c.is_queued_for_deletion()), "в бою бросают, качели подняты")
	await t.sec(1.0)
	var decks := true
	for m: Dictionary in crew.mates:
		var p := y.xf.affine_inverse() * crew.person(m).global_position
		decks = decks and absf(p.z) < 1e3 and absf(p.z) < float(y.keel.data.w) + 0.1
	t.ok(decks, "все на борту")
	t.ok(crew.mend.leaks.size() > 0 and crew.mend.on, "приказ в силе, осталось дыр: %d" % crew.mend.leaks.size())
	crew.alert = ""
	ok = await t.till(func() -> bool: return not crew.mend.on, 200.0)
	Engine.time_scale = 1.0
	y = Yard.ship_of(v.bilge.keel_piece)
	t.ok(ok and Repair.survey(y).is_empty(), "после боя докончили: дыр %d, заделали %d" % [Repair.survey(y).size(), crew.mend.fixed])
	t.ok(y.skins.size() <= whole + 2 and not Repair.hurt(y), "рваных концов нет, досок в борту %d, было %d" % [y.skins.size(), whole])
	t.ok(y.skins.all(func(p: Build.Piece) -> bool: return str(p.data.get("paint", "")) == "8a3626"), "новые доски того же цвета")
	t.ok(Hold.count(v, "plank") < planks, "доски из трюма: было %d, стало %d" % [planks, Hold.count(v, "plank")])
	await Y._look(t, y.xf * hole, y.xf.basis * Vector3(1.0, 0.4, 3.6 * signf(hole.z)), "rp_mended")
	G.player.set_physics_process(false)


## Мелкое место, где это судно ещё не на дне: глубина между a и b.
func _shallow(a: float, b: float) -> Vector3:
	var c: Vector3 = Y._sea()
	for i in 12000:
		var p := c + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * sqrt(i) * 3.0
		var ok := true
		for k in 7:
			var o := p + (Vector3(cos(k * TAU / 6.0), 0, sin(k * TAU / 6.0)) * 2.6 if k < 6 else Vector3.ZERO)
			var d := G.world.water_level(o.x, o.z) - G.world.height(o.x, o.z)
			var more := 0.0 if k == 6 else 0.22
			if G.world.water_level(o.x, o.z) < -900.0 or d < a - more or d > b + more:
				ok = false
				break
		if ok:
			return p
	return Vector3.INF


func _w(t: Node) -> void:
	print("  --- мелководье")
	var at := _shallow(0.95, 1.22)
	t.ok(at != Vector3.INF, "мелкое место: %s" % at)
	if at == Vector3.INF:
		return
	var v: Vehicle = await _ship(t, "longboat", at, 5)
	print("    осадка ", v.draft(), " глубина ", G.world.water_level(v.global_position.x, v.global_position.z) - G.world.top(v.global_position.x, v.global_position.z), " длина ", v._len)
	v.breach(_side(v, 0.8, -0.15, 1.0), 0.3)
	await t.sec(1.0)
	Engine.time_scale = 3.0
	await t.till(func() -> bool: return crew.mend.leaks.all(func(l: Dictionary) -> bool: return l.bag) and not crew.mend.leaks.is_empty(), 60.0)
	Engine.time_scale = 1.0
	t.ok(crew.mend.leaks.any(func(l: Dictionary) -> bool: return l.low and l.bag), "сперва мешок: %s" % crew.mend.note())
	var bags := Hold.count(v, "sandbag")
	var said := crew.command("mend")
	t.ok(crew.mend.on, "приказ: %s" % said)
	if not crew.mend.on:
		return
	Engine.time_scale = 3.0
	var ok: bool = await t.till(func() -> bool: return crew.mend.chores.any(func(j: Dictionary) -> bool: return j.k == "wade" and j.p == "nail"), 60.0)
	Engine.time_scale = 1.0
	t.ok(ok, "человек в воде у борта")
	if ok:
		var j: Dictionary = crew.mend.chores.filter(func(o: Dictionary) -> bool: return o.k == "wade")[0]
		await t.sec(0.3)
		var q := crew.person(j.m)
		var g := G.world.top(q.global_position.x, q.global_position.z)
		var deep := G.water.level(q.global_position) - q.global_position.y
		t.ok(absf(q.global_position.y - g) < 0.15 and deep > 0.3 and deep < Repair.WADE + 0.3, "ноги на дне, воды %.2f м" % deep)
		await Y._look(t, q.global_position + Vector3(0, 1.0, 0), (q.global_position - v.global_position).normalized() * 3.6 + Vector3(0, 1.4, 0), "rp_wade")
		G.player.set_physics_process(false)
		G.player.global_position = v.global_position + Vector3(0, 14, 0)
	Engine.time_scale = 3.0
	ok = await t.till(func() -> bool: return not crew.mend.on, 160.0)
	Engine.time_scale = 1.0
	var y := Yard.ship_of(v.bilge.keel_piece)
	t.ok(ok and Repair.survey(y).is_empty(), "зашито: дыр %d" % Repair.survey(y).size())
	t.ok(not y.other.any(func(p: Build.Piece) -> bool: return p.data.form == "bag") and Hold.count(v, "sandbag") > bags, "мешки убраны в трюм: %d" % Hold.count(v, "sandbag"))
	t.ok(not y.inner.is_empty(), "и изнутри доска")


func _d(t: Node) -> void:
	print("  --- на глубине и на стапеле")
	var v: Vehicle = await _ship(t, "cutter", Y._sea(), 5)
	v.breach(_side(v, 1.5, -0.35, 1.0), 0.35)
	await t.sec(1.0)
	Engine.time_scale = 3.0
	await t.till(func() -> bool: return crew.mend.leaks.all(func(l: Dictionary) -> bool: return l.bag) and not crew.mend.leaks.is_empty(), 60.0)
	Engine.time_scale = 1.0
	var said := crew.command("mend")
	t.ok(not crew.mend.on and said.length() > 20, "на глубине отказ: %s" % said)
	await t.sec(2.0)
	t.ok(v.parts.any(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "bag"), "мешки остаются")
	# На стапель: судно становится постройкой, приказ доступен там.
	for m: Dictionary in crew.mates:
		var q := crew.person(m)
		if q:
			G.folk.people.erase(q)
			q.queue_free()
	crew.mates.clear()
	v.lost = true
	v.queue_free()
	crew.vessel = null
	await t.sec(0.5)
	var T: RefCounted = load("res://tests/run_scaffold.gd").new()
	T.S = load("res://tests/run_slipway.gd").new()
	T.O = O
	T.Y = Y
	var P := G.player
	P.set_physics_process(false)
	P.global_position = _from + Vector3(0, 6, 0)
	await t.sec(5.0)
	var land: Vector3 = T.S._shore(t)
	t.ok(land != Vector3.INF, "берег нашёлся")
	if land == Vector3.INF:
		return
	P.set_physics_process(false)
	P.global_position = land + Vector3(0, 6, 0)
	await t.sec(6.0)
	P.set_physics_process(true)
	await t.put(Vector3(land.x, G.world.top(land.x, land.z) + 0.4, land.z))
	var s := G.folk.squad
	O._hire(s, G.folk.around(P.global_position, 3)[0], 5)
	s.order({}, "stay", true)
	var sh: Yard.Ship = T.yard(s, 13.0)
	T.frame(s, "skin")
	sh = s.ship()
	for p in sh.skins:
		p.data.paint = "7a8045"
	var whole := sh.skins.size()
	t.ok(not Repair.hurt(sh), "целое: чинить не предлагают")
	# Две дыры: высоко и низко, в низкой мешок.
	for h: float in [2.0, 0.7]:
		var c := sh.xf * (Yard._bend(sh, 4, 0.5, func(st: Dictionary) -> Vector3: return Vector3(float(st.x), h, Shaped.breadth(st, h))))
		for p in sh.skins.duplicate():
			if (p.xf.origin as Vector3).distance_to(c) < p.size.x * 0.5 + 0.4:
				Yard.breach(p, null, c, 0.34)
	Yard.touch()
	sh = s.ship()
	var holes := Repair.survey(sh)
	var g := Yard._plan_bag(sh, holes[0].at)
	G.build.add("sandbag", g.xf, g.size, g.data, true)
	Yard.touch()
	t.ok(Repair.hurt(s.ship()) and holes.size() >= 2, "побито, поясов %d: %s" % [holes.size(), s.mend.note(holes)])
	s.store = {"plank": 160, "stick": 200, "rope": 20, "log": 10}
	var bad := s.mend.lay()
	t.ok(bad == "", "приказ «Заделать пробоины»: %s" % bad)
	s.order({}, "mend", true)
	Engine.time_scale = 5.0
	var woods := 0
	var high := false
	var shot := 0
	var low := INF
	var top := -INF
	for i in 24:
		var o: Vector3 = sh.xf.origin + Vector3(cos(i * TAU / 24.0), 0, sin(i * TAU / 24.0)) * 9.0
		low = minf(low, G.world.top(o.x, o.z))
		top = maxf(top, G.world.top(o.x, o.z))
	var trees := 0
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			if FloraDefs.LIST[it.k].t == "tree" and not G.flora.gone.has(it.id) and G.flat((it.p as Vector3) - sh.xf.origin).length() < 16.0:
				trees += 1
	print("      МЕСТО киль ", sh.xf.origin.snappedf(0.1), " поворот ", snappedf(sh.xf.basis.get_euler().y, 0.01), ", земля вокруг от %.1f до %.1f, деревьев ближе 16 м %d, склад " % [low, top, trees], s.depot.snappedf(0.1))
	Person.probe = {}
	var spent := {}  # на что уходит время отряда, по две секунды на человека
	var was := {}
	for i in 600:
		await t.sec(2.0)
		for m: Dictionary in s.mates:
			var w := s.person(m)
			if w == null:
				continue
			var gone: float = w.global_position.distance_to(was.get(w.get_instance_id(), w.global_position))
			was[w.get_instance_id()] = w.global_position
			var k := "присел" if (w.brain as Mate)._rest > 0.0 else "без дела"
			if not w._steps.is_empty():
				k = "по лесам" if w._steps[0].has("ride") else str(w._steps[0].do) if w._on else "идёт" if gone > 0.8 else "стоит, шёл к %s" % w._steps[0].do
				if gone <= 0.8 and k.begins_with("стоит") and not w._on and int(spent.get("показано", 0)) < 12:
					spent["показано"] = int(spent.get("показано", 0)) + 1
					print("      стоит: ", w.pname, " до цели %.1f м, радиус %.1f, путь %d точек, застрял %d раз, потерян %d, ноша %s, рядом с судном %.1f м" % [G.flat(w._steps[0].go - w.global_position).length(), float(w._steps[0].r), w._path.size(), w._path_v, int(w._steps[0].get("lost", 0)), w._load.visible, absf((sh.xf.affine_inverse() * w.global_position).z)])
			spent[k] = int(spent.get(k, 0)) + 2
		if i % 100 == 99:
			print("      время людей к %d с: %s; склад в %.1f м" % [i * 2, spent, G.flat(s.depot - sh.xf.origin).length()])
			spent = {"показано": 0}
			print("      СЧЁТ к %d с: " % (i * 2), Person.probe.keys().map(func(k: String) -> String: return "%s %.0f" % [k, Person.probe[k]]))
			Person.probe = {}
		T._day()
		woods = maxi(woods, T.all(sh.rid).size())
		for m: Dictionary in s.mates:
			var q := s.person(m)
			if q and not q._steps.is_empty() and q._on and q._steps[0].do == "build" and not (q.brain as Mate).high.is_empty() and q._steps[0].get("hole", false):
				high = true
				if shot == 0:
					shot = 1
					Engine.time_scale = 1.0
					await Y._look(t, q.global_position + Vector3(0, 0.9, 0), sh.xf.basis * Vector3(2.4, 1.2, 4.4 * signf((sh.xf.affine_inverse() * q.global_position).z)), "rp_slip")
					Engine.time_scale = 5.0
		if not s.mates.any(func(m: Dictionary) -> bool: return m.job == "mend"):
			print("    починили за ", i * 2, " с")
			print("      время людей: ", spent)
			break
		if i % 100 == 99:
			var now: Array = Scaffold.standing(sh.rid, sh.xf.origin, sh.len())
			print("      %d с: пробоин %d, лесов стоит %d (ярус %s), взято в работу %s, несут %s, мешков в запасе %d; люди: %s" % [i * 2, Repair.survey(s.ship()).size(), now.size(), now.map(func(p: Build.Piece) -> int: return int(p.data.lv)).max() if not now.is_empty() else "-", (s.scaf.get("busy", {}) as Dictionary).size(), s.scaf.get("out", 0), s.count("sandbag"), s.mates.map(func(m: Dictionary) -> String:
				var q := s.person(m)
				return "%s %s шагов %d%s на %.1f м, леса %s" % [m.job, q.state, q._steps.size(), " %s до %.1f" % [q._steps[0].do, q.global_position.distance_to(q._steps[0].go) if q._steps[0].go != Vector3.INF else 0.0] if not q._steps.is_empty() else "", q.global_position.y - G.world.top(q.global_position.x, q.global_position.z), (q.brain as Mate).high.get("lv", "-") if q.brain is Mate else "?"] if q else "нет")])
	Engine.time_scale = 1.0
	sh = s.ship()
	t.ok(woods > 40, "ради ремонта поставили леса: %d деталей" % woods)
	t.ok(high, "высокую доску пришивали с настила")
	t.ok(Repair.survey(sh).is_empty() and not Repair.hurt(sh), "дыр нет, мешков нет: %s" % s.mend.note(Repair.survey(sh)))
	t.ok(sh.skins.size() <= whole + 2 and sh.skins.all(func(p: Build.Piece) -> bool: return str(p.data.get("paint", "")) == "7a8045"), "доски целые и того же цвета: %d из %d" % [sh.skins.size(), whole])
	t.ok(T.all(sh.rid).is_empty() and s.count("sandbag") == 1, "леса разобрали, мешок в запасе: лесов осталось %d, мешков %d" % [T.all(sh.rid).size(), s.count("sandbag")])
	await Y._look(t, sh.xf.origin + Vector3(0, 1.2, 0), sh.xf.basis * Vector3(2.0, 1.4, 6.5), "rp_slip_done")
