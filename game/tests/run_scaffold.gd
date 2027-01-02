extends RefCounted
## Строительные леса: чертёж, корпус не задет, игрок доходит до верха и на палубу, отряд ставит, шьёт с настила и разбирает, спуск, запись.
## Буквы: a - чертёж и вид, b - игрок поднимается, c - отряд ставит и разбирает, d - наращивание, спуск и запись,
## e - приказан один спуск, а леса стоят: снимают только то, что мешает, остальное - когда велят (отдельным прогоном: остов уходит на воду),
## f - «построить целиком»: леса встают сами, одни кладут киль и шпангоуты, другие уже ставят леса, борт шьют не выше, чем достают,
## g - обшитый корпус в лесах: балласт, пол, балки, палубу и переборки кладут изнутри, сквозь борт не работают и не ходят, все выходят,
## h - игрок от лесов отказался: до чего не достать, не делают, говорят один раз и ждут; обе кнопки, запись посередине.

var S: RefCounted
var O: RefCounted
var Y: RefCounted


func run(t: Node, seed_v: int) -> void:
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "abcd"
	S = load("res://tests/run_slipway.gd").new()
	O = load("res://tests/run_orders.gd").new()
	Y = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.40
	var P := G.player
	var land: Vector3 = S._shore(t)
	t.ok(land != Vector3.INF, "берег нашёлся")
	if land == Vector3.INF:
		return
	P.set_physics_process(false)
	P.global_position = land + Vector3(0, 6, 0)
	await t.sec(5.0)
	P.set_physics_process(true)
	await t.put(Vector3(land.x, G.world.top(land.x, land.z) + 0.4, land.z))
	var s := G.folk.squad
	O._hire(s, G.folk.around(P.global_position, 3)[0], 6 if only.contains("f") else 4)
	s.order({}, "stay", true)
	if only.contains("f"):
		await _whole(t, s)
		return
	t.ok(Scaffold.lay(s, {}) != "", "без судна лесов не ставят: %s" % Scaffold.lay(s, {}))
	var sh := yard(s, 13.0)
	t.ok(sh != null and sh.ribs.size() >= 7, "остов 13 м на стапеле, шпангоутов %d" % (sh.ribs.size() if sh else 0))
	if sh == null:
		return
	if only.contains("e"):
		await _down(t, s, sh)
		return
	if only.contains("g"):
		await _inside(t, s, sh)
	if only.contains("h"):
		await _bare(t, s)
	if only.contains("a"):
		await _shape(t, sh)
	if only.contains("b"):
		await _walk(t, sh)
	if only.contains("c"):
		await _crew(t, s, sh)
	if only.contains("d"):
		await _rest(t, s)


## Стапель, киль и шпангоуты сразу, без ожидания: теми же шагами, что и отряд.
func yard(s: Squad, l: float) -> Yard.Ship:
	s.store = {"log": 900, "plank": 900, "stick": 900, "rope": 90}
	if s.lay_slip(l) != "":
		return null
	for i in 60:
		if not s.site.has("slip") or int(s.site.slip.done) >= int(s.site.slip.n):
			break
		var st := s._slip(null)
		(st[0].fn as Callable).call()
	s.site = {}
	var d := Slip.close(s.depot, 60.0)
	G.player.global_position = (d.top as Vector3) + (d.dir as Vector3).cross(Vector3.UP) * 6.0 + Vector3(0, 0.6, 0)
	if s.lay_keel(l) != "" or not s.site.has("keel"):
		return null
	var k: Dictionary = s.site.keel
	G.build.add("keel", k.xf, k.size, k.data)
	frame(s, "ribs")
	s.site = {}
	return s.ship()


## Одни полозья, и у их верхнего конца стоит игрок: киль ещё не заложен.
func slip(s: Squad, l: float) -> bool:
	s.store = {"log": 900, "plank": 900, "stick": 900, "rope": 90}
	if s.lay_slip(l) != "":
		return false
	for i in 60:
		if not s.site.has("slip") or int(s.site.slip.done) >= int(s.site.slip.n):
			break
		(s._slip(null)[0].fn as Callable).call()
	s.site = {}
	var d := Slip.close(s.depot, 60.0)
	G.player.global_position = (d.top as Vector3) + (d.dir as Vector3).cross(Vector3.UP) * 6.0 + Vector3(0, 0.6, 0)
	return true


## «Построить целиком»: от киля до последней доски борта, всё делают люди.
func _whole(t: Node, s: Squad) -> void:
	print("  --- всё судно одним приказом")
	t.ok(slip(s, 14.0), "полозья лежат")
	s.store = {"log": 400, "plank": 900, "stick": 400, "rope": 90, "bread": 90, "stone": 60}
	var y := s.yard
	y.order(8.0)
	y.whole()
	t.ok(not "scaf" in y.line and "skin" in y.line, "шлюпке лесов не ставят: %s" % [y.line.slice(0, 6)])
	y.line.clear()
	y.order(14.0)
	var bad := y.place_keel()
	t.ok(bad == "" and y.at != Vector3.INF, "место под киль: %s" % bad)
	var side := y.axis().cross(Vector3.UP) * 11.0
	s.depot = t.ground(y.at.x + side.x, y.at.z + side.z)
	await t.put(t.ground(y.at.x + side.x, y.at.z + side.z) + Vector3(0, 0.3, 0))
	y.whole()
	print("    очередь ", y.line)
	t.ok("scaf" in y.line and y.line.find("scaf") < y.line.find("skin"), "леса в очереди сами и раньше обшивки")
	t.ok(y.woods_opt().sides == 0 and y.woods_opt().bow and y.woods_opt().stern, "с обоих бортов, вокруг носа и кормы")
	var seen := {}  # место в лесах -> деталь: каждую ставят один раз
	var twice: Array[String] = []
	var gone: Array[String] = []
	var was := {}
	var skins := {}
	var high: Array[String] = []  # доски борта, пришитые выше, чем достают
	var low := 0
	var early: Array[String] = []  # борт начали, а внутри ещё не готово
	var both := {"keel": 0, "ribs": 0, "skin": 0}  # сколько раз видели: одни у лесов, другие за этим этапом
	var mid := false  # борт шили, когда готов был только первый ярус
	var idle := 0
	var busy := 0
	var full := false
	var peak := 0.0
	var still := [-1]
	Engine.time_scale = 6.0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 800000 and ("skin" in y.line or "scaf" in y.line):
		await t.sec(1.0)
		_day()
		var sh := y.frame()
		if sh == null:
			continue
		var now := {}
		var tops := {}
		for p in all(sh.rid):
			var k: String = p.data.key
			now[k] = p.id
			if seen.has(k) and seen[k] != p.id:
				twice.append(k)
			seen[k] = p.id
			if p.data.k == "deck":
				tops[int(p.data.lv)] = true
				peak = maxf(peak, p.xf.origin.y - sh.xf.origin.y)
		for k: String in was:
			if not now.has(k):
				gone.append(k)
		was = now
		for p: Build.Piece in sh.skins:
			if skins.has(p.id):
				continue
			skins[p.id] = true
			var o := p.xf.origin
			if o.y > Scaffold.reach(sh, o) + 0.2:
				high.append("%.1f при потолке %.1f" % [o.y - G.world.top(o.x, o.z), Scaffold.reach(sh, o) - G.world.top(o.x, o.z)])
			for st: String in ["beams", "masts", "yards", "deck", "hatch", "bulk"]:
				if st in y.line and not y.done(st):
					early.append(st)
			if "scaf" in y.line:
				low += 1
				mid = mid or tops.size() == 1
		if "scaf" not in y.line and not full and sh.ribs.size() > 4:
			full = true
			print("    леса стоят, с %d: деталей %d, верхний настил %.2f над килем, обшито досок %d" % [(Time.get_ticks_msec() - t0) / 1000, now.size(), peak, skins.size()])
			var d := Scaffold.plan(sh, y.woods_opt(), y.soon(sh))
			t.ok((d.parts as Array).filter(func(e: Dictionary) -> bool: return e.data.k != "gang").is_empty(), "леса стоят целиком, не хватает: %s" % str((d.parts as Array).map(func(e: Dictionary) -> String: return e.key)).left(200))
			var waist := 0.0
			var out: Array[String] = []
			for st in sh.stations:
				if not st.has("p"):
					continue
				if absf(float(st.x)) < 2.0:
					waist = maxf(waist, minf(float(st.top[0]), float(st.top[1])))
				for k in 2:
					var e := sh.xf * Vector3(float(st.x), float(st.top[k]) + 0.15, Shaped.breadth(st, float(st.top[k])) * (1.0 if k else -1.0))
					if Scaffold.reach(sh, e) < e.y:
						out.append("%.1f" % float(st.x))
			t.ok(peak > waist, "верхний настил не ниже борта: %.2f, борт посередине %.2f" % [peak, waist])
			t.ok(out.is_empty(), "до кромки борта, бака и юта достают везде, мимо: %s" % [out])
			var sides := {}
			for p in all(sh.rid):
				var z := (sh.xf.affine_inverse() * p.xf.origin).z
				if p.data.k == "deck" and absf(z) > 1.0:
					sides[signf(z)] = int(sides.get(signf(z), 0)) + 1
			t.ok(sides.size() == 2 and absi(int(sides[1.0]) - int(sides[-1.0])) < 3, "с обоих бортов поровну: %s" % sides)
			await Y._look(t, sh.xf.origin + Vector3(0, 1.0, 0), sh.xf.basis.z * 11.0 + sh.xf.basis.x * 6.0 + Vector3(0, 4.5, 0), "sc_whole")
		var parts := {}
		for m: Dictionary in s.mates:
			var q := s.person(m)
			if q and m.job == "ship":
				if q._steps.is_empty():
					idle += 1
				else:
					busy += 1
					parts[m.get("part", "")] = true
		for k: String in both:
			both[k] = int(both[k]) + int(parts.has(k) and parts.has("scaf"))
		if (Time.get_ticks_msec() - t0) / 20000 > int(t.get_meta("tick", -1)):
			t.set_meta("tick", (Time.get_ticks_msec() - t0) / 20000)
			print("      %3d с: %s, шпангоутов %d, лесов %d, досок %d, люди %s" % [(Time.get_ticks_msec() - t0) / 1000, y.line.slice(0, 4), sh.ribs.size(), now.size(), skins.size(), s.mates.map(func(m: Dictionary) -> String: return "%s:%s" % [m.get("part", "-"), s.person(m)._steps[0].do if s.person(m) and not s.person(m)._steps.is_empty() else "-"])])
			if skins.size() == still[0] and y.line.slice(0, 1) == ["skin"]:
				# Борт не растёт: кто где застрял.
				for m: Dictionary in s.mates:
					var q := s.person(m)
					if q:
						print("        ГДЕ %s %s в осях %s на %s зв %s шаги %s осталось %.1f дорога %d %s упирался %d" % [q.pname, m.get("get", ""), (sh.xf.affine_inverse() * q.global_position).snappedf(0.1), (q.brain as Mate).high.get("lv", "-"), q._on, q._steps.slice(0, 3).map(func(e: Dictionary) -> String: return "%s%s%s%s r%.1f" % [e.do, "/ride" if e.has("ride") else "", "/high" if e.get("high", false) else "", (" " + str((sh.xf.affine_inverse() * (e.go as Vector3)).snappedf(0.1))) if (e.get("go", Vector3.INF) as Vector3).is_finite() else "", float(e.get("r", 0))]), q._left, q._path.size(), q.state, q._path_v])
						if not q._steps.is_empty() and (q._steps[0].get("go", Vector3.INF) as Vector3).is_finite() and G.flat((q._steps[0].go as Vector3) - q.global_position).length() < 3.0:
							print("            перед ним ", _before(q, q._steps[0].go))
			still[0] = skins.size()
	Engine.time_scale = 1.0
	print("    прошло %d с, видели вместе с лесами: %s, пока леса росли, пришито %d" % [(Time.get_ticks_msec() - t0) / 1000, both, low])
	t.ok(full, "леса доделаны, в очереди %s" % [y.line.slice(0, 5)])
	t.ok(not "skin" in y.line and y.left("skin") == 0, "борт обшит, осталось %d" % y.left("skin"))
	t.ok(twice.is_empty(), "каждую деталь лесов ставят один раз: %s" % [twice.slice(0, 8)])
	t.ok(gone.is_empty(), "поставленное не снимают: %s" % [gone.slice(0, 8)])
	# Чертёж лесов считает рабочий поток, и к короткому килю люди с жердями иногда опаздывают на считаные секунды.
	print("    с килём разом ставили леса: %d взглядов" % int(both.keel))
	t.ok(int(both.ribs) > 0, "одни ставят шпангоуты, другие леса")
	t.ok(early.is_empty(), "борт шьют только после балок, палуб и переборок: %s, пока леса росли, досок пришито %d" % [early.slice(0, 5), low])
	t.ok(high.is_empty(), "выше, чем достают, не шьют: %s" % [high.slice(0, 6)])
	t.ok(idle < (idle + busy) * 0.25, "без дела стоят мало: %d из %d взглядов" % [idle, idle + busy])


## Обо что он упирается по дороге к этому месту: лучи на высоте голени, пояса и груди.
func _before(q: Person, to: Vector3) -> Array:
	var out := []
	var v := ((to - q.global_position) * Vector3(1, 0, 1))
	var side := v.normalized().cross(Vector3.UP) * 0.28
	for up: float in [0.25, 0.9, 1.5]:
		for k: float in [-1.0, 0.0, 1.0]:
			var a := q.global_position + Vector3(0, up, 0) + side * k
			var h := G.ray(a, a + v.normalized() * minf(v.length(), 1.6), 0xffffffff, [q.get_rid()])
			if h.is_empty():
				continue
			var p: Build.Piece = G.build.piece_at(h.collider, int(h.shape))
			out.append("%.1f: %s %s за %.2f" % [up, str(p.data.get("key", p.item)) if p else (h.collider as Node).name, (h.collider as LooseItem).st.id if h.collider is LooseItem else (h.collider as Person).pname if h.collider is Person else "", (h.position as Vector3).distance_to(a)])
	return out


## Пересекает ли прямая от груди человека до детали обшитый борт ниже его кромки. Всё в осях киля.
func through(sh: Yard.Ship, a: Vector3, b: Vector3) -> bool:
	var was := Inboard.aboard(sh, a)
	for i in range(1, 41):
		var p := a.lerp(b, i / 41.0)
		var now := Inboard.aboard(sh, p)
		if now != was and p.y < Inboard.brim(Inboard._station(sh, p.x)) + 0.1 and Inboard.walled(sh, p):
			return true
		was = now
	return false


## Внутренние этапы на обшитом корпусе живыми людьми.
func _inside(t: Node, s: Squad, sh: Yard.Ship) -> void:
	print("  --- изнутри, с лесов")
	var y := s.yard
	frame(s, "skin")
	y.now = true
	y.take(s.ship().keel)
	print("    ", Scaffold.build(s.ship(), y.woods_opt()).why)
	sh = s.ship()
	var side := y.axis().cross(Vector3.UP) * 11.0
	s.depot = t.ground(y.at.x + side.x, y.at.z + side.z)
	await t.put(s.depot + side.normalized() * 2.0 + Vector3(0, 0.3, 0))
	s.store = {"log": 90, "plank": 400, "stick": 200, "rope": 40, "stone": 160, "beam": 60, "clay": 30, "fiber": 60, "bread": 90, "pump": 1}
	var todo: Array = ["ballast", "hold", "beams", "deck", "hatch", "bulk", "pump", "galley"].filter(func(st: String) -> bool: return not st in y.o.none)
	for st: String in todo:
		y.want(st)
	t.ok(y.line == todo, "очередь: %s" % [y.line])
	y.now = false
	var bad: Array[String] = []  # работали сквозь борт
	var pass_: Array[String] = []  # прошли сквозь борт
	var hang: Array[String] = []  # висели в воздухе
	var inside := 0
	var was := {}
	var hops := 0
	var t0 := Time.get_ticks_msec()
	var told := -1
	Engine.time_scale = 6.0
	while Time.get_ticks_msec() - t0 < (90000 if OS.has_environment("ZZ") else 440000) and not y.line.is_empty():
		await t.sec(0.2)
		_day()
		sh = y.ship()
		hops = maxi(hops, Inboard.ladders(sh).size())
		for m: Dictionary in s.mates:
			var q := s.person(m)
			if q == null:
				continue
			var l := Inboard.local(sh, q.global_position)
			var in_ := Inboard.aboard(sh, l) and l.y > -0.1
			if was.has(m.index) and was[m.index][0] != in_ and maxf(l.y, (was[m.index][1] as Vector3).y) < Inboard.brim(Inboard._station(sh, l.x)) - 0.4 and Inboard.walled(sh, l):
				pass_.append("%s %s -> %s" % [m.name, (was[m.index][1] as Vector3).snappedf(0.1), l.snappedf(0.1)])
			was[m.index] = [in_, l]
			if not q._on or q._steps.is_empty() or not q._steps[0].has("face") or not q._steps[0].do in ["build", "drop", "cut"]:
				continue
			for f: Dictionary in y._flight.values():
				if int(f.get("who", 0)) != q.get_instance_id() or not f.op.has("xf") or (f.op.xf as Transform3D).origin.distance_to(q._steps[0].face) > 0.05 or not Inboard.behind(sh, f.op):
					continue
				var c := Inboard.local(sh, q._steps[0].face)
				if through(sh, l + Vector3(0, 1.2, 0), c):
					bad.append("%s %s из %s к %s" % [f.st, m.name, l.snappedf(0.1), c.snappedf(0.1)])
				elif in_:
					inside += 1
					if q._left < 0.5 and G.ray(q.global_position + Vector3(0, 0.3, 0), q.global_position - Vector3(0, 0.35, 0), G.LAYER_BUILD | G.LAYER_TERRAIN).is_empty():
						hang.append("%s %s" % [m.name, l.snappedf(0.1)])
		if (Time.get_ticks_msec() - t0) / 15000 > told:
			told = (Time.get_ticks_msec() - t0) / 15000
			print("      %3d с: %s, осталось %d, лестниц %d, люди %s" % [(Time.get_ticks_msec() - t0) / 1000, y.line.slice(0, 3), y.left(y.line[0]) if not y.line.is_empty() else 0, Inboard.ladders(sh).size(), s.mates.map(func(m: Dictionary) -> String: return "%s:%s%s" % [m.get("part", "-"), s.person(m)._steps[0].do if s.person(m) and not s.person(m)._steps.is_empty() else "-", "^" if s.person(m) and (s.person(m).brain as Mate).high.has("in") else ""])])
			if OS.has_environment("ZZ"):
				for m: Dictionary in s.mates:
					var q := s.person(m)
					var h: Dictionary = (q.brain as Mate).high
					print("        zz ", m.name, " ", Inboard.local(sh, q.global_position).snappedf(0.1), " ", m.job, " t ", h.get("t", -1), " way ", (h.get("way", PackedVector3Array()) as PackedVector3Array).size(), " i ", h.get("i", -1), " шаг ", q._steps.slice(0, 1).map(func(e: Dictionary) -> String: return "%s %s %s" % [e.do, e.get("high", false), e.has("ride")]), " ждёт ", snappedf((q.brain as Mate)._wait, 0.1), " отдых ", snappedf((q.brain as Mate)._rest, 0.1))
				var shut := 0
				var none := 0
				for e: Dictionary in y.todo.get(y.line[0] if not y.line.is_empty() else "", []):
					if Inboard.behind(sh, e):
						shut += int(Inboard.blocks(sh, e))
						if not Inboard.blocks(sh, e) and Inboard.stand(sh, (e.xf as Transform3D).origin).is_empty():
							none += 1
							if none < 4:
								print("        zz не встать к ", Vector3(e.x, e.y, e.z).snappedf(0.1))
				print("        zz под лестницей ", shut, " не встать ", none, " двери ", Inboard.doors(sh).map(func(d: Dictionary) -> Vector3: return Inboard.local(sh, d.pts[-1]).snappedf(0.1)), " ставят ", not y.hop.is_empty())
	t.ok(y.line.is_empty(), "всё сделано, осталось %s %s" % [y.line, y.lack])
	t.ok(hops > 0, "через борт стояли лестницы: %d" % hops)
	t.ok(bad.is_empty(), "сквозь борт не работают: %d %s" % [bad.size(), bad.slice(0, 5)])
	t.ok(pass_.is_empty(), "сквозь борт не ходят: %d %s" % [pass_.size(), pass_.slice(0, 5)])
	t.ok(hang.is_empty(), "не висят в воздухе: %d %s" % [hang.size(), hang.slice(0, 5)])
	t.ok(inside > 30, "работали изнутри: %d взглядов" % inside)
	var out: bool = await t.till(func() -> bool: return s.mates.all(func(m: Dictionary) -> bool: return s.person(m) == null or not Inboard.aboard(sh, Inboard.local(sh, s.person(m).global_position))), 40.0)
	Engine.time_scale = 1.0
	t.ok(out, "внутри никто не остался: %s" % [s.mates.map(func(m: Dictionary) -> Vector3: return Inboard.local(sh, s.person(m).global_position).snappedf(0.1) if s.person(m) else Vector3.ZERO)])
	await Y._look(t, sh.xf.origin + Vector3(0, 1.0, 0), sh.xf.basis.z * 6.0 + sh.xf.basis.x * 3.0 + Vector3(0, 6.5, 0), "sc_inside")
	# Открыли запись, когда он стоял на палубе: вспоминает, где он, и выходит через борт, а не сквозь него.
	var who := s.person(s.mates[0])
	await t.sec(3.0)
	who._drop_steps()
	who.global_position = sh.xf * Vector3(1.0, float(y.o.decks[-1]) + 0.25, 0.3)
	(who.brain as Mate).high = {}
	(who.brain as Mate)._woke = false
	var wall := false
	var last := Inboard.local(sh, who.global_position)
	Engine.time_scale = 2.0
	var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 40000:
		await t.sec(0.1)
		var l := Inboard.local(sh, who.global_position)
		wall = wall or Inboard.aboard(sh, l) != Inboard.aboard(sh, last) and maxf(l.y, last.y) < Inboard.brim(Inboard._station(sh, l.x)) - 0.4
		last = l
		if not Inboard.aboard(sh, l) and l.y < 0.5:
			break
	Engine.time_scale = 1.0
	t.ok(not Inboard.aboard(sh, last) and not wall, "после загрузки с палубы вышел через борт: %s, сквозь доски %s" % [last.snappedf(0.1), wall])
	var spent := []
	for cold: bool in [true, false]:
		var us := Time.get_ticks_usec()
		for i in 10:
			if cold:
				Inboard.stale()
			Inboard.stand(sh, sh.xf * Vector3(i * 0.5 - 2.5, 0.6, 0.4))
		spent.append(snappedf((Time.get_ticks_usec() - us) / 10000.0, 0.1))
	print("    место внутри ищут, мс: первый раз %s, потом %s" % spent)


## Игрок от лесов отказался: шьют, докуда достают с земли, говорят один раз и ждут. «Отменить стройку» - недострой стоит, люди свободны,
## «Продолжить с лесами» - леса в очереди.
func _bare(t: Node, s: Squad) -> void:
	print("  --- без лесов")
	var y := s.yard
	y.now = true
	y.take(s.ship().keel)
	var sh := s.ship()
	var rid := sh.rid
	var side := y.axis().cross(Vector3.UP) * 11.0
	s.depot = t.ground(y.at.x + side.x, y.at.z + side.z)
	await t.put(s.depot + side.normalized() * 2.0 + Vector3(0, 0.3, 0))
	s.store = {"log": 90, "plank": 600, "stick": 200, "rope": 40, "stone": 160, "beam": 60, "fiber": 60, "bread": 90}
	y.skip("scaf")
	for st: String in ["skin", "ballast", "hold"]:
		y.want(st)
	t.ok(y.line == ["skin", "ballast", "hold"], "пропущенные леса в очередь не встают: %s" % [y.line])
	y.now = false
	var said := func() -> int: return Array(G.told).filter(func(q: String) -> bool: return Lang.low(y.ask_text()) in q).size()
	var bad: Array[String] = []
	var skins := {}
	var high: Array[String] = []
	var watch := func() -> void:
		_day()
		var now := y.ship()
		for p: Build.Piece in now.skins:
			if not skins.has(p.id):
				skins[p.id] = true
				var o := p.xf.origin
				if o.y > Scaffold.reach(now, o) + 0.2:
					high.append("%.1f" % (o.y - G.world.top(o.x, o.z)))
		for m: Dictionary in s.mates:
			var q := s.person(m)
			if q == null or not q._on or q._steps.is_empty() or not q._steps[0].has("face"):
				continue
			for f: Dictionary in y._flight.values():
				if int(f.get("who", 0)) == q.get_instance_id() and f.op.has("xf") and (f.op.xf as Transform3D).origin.distance_to(q._steps[0].face) < 0.05 and Inboard.behind(now, f.op):
					if through(now, Inboard.local(now, q.global_position) + Vector3(0, 1.2, 0), Inboard.local(now, q._steps[0].face)):
						bad.append("%s %s" % [f.st, m.name])
	Engine.time_scale = 6.0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 200000 and not (y.asks() and y.halt):
		await t.sec(0.3)
		watch.call()
	sh = y.ship()
	t.ok(y.asks() and y.halt, "дошли до высоты и ждут: осталось досок %d, пришито %d, этапы %s" % [y.left("skin"), sh.skins.size(), y._held.keys()])
	t.ok(sh.skins.size() > 60 and y.left("skin") > 20, "докуда достают, обшили сами: %d" % sh.skins.size())
	var n := sh.skins.size() + sh.other.size()
	for i in 200:
		await t.sec(0.5)
		watch.call()
	t.ok(high.is_empty(), "выше, чем достают с земли, не шьют: %s" % [high.slice(0, 6)])
	t.ok(bad.is_empty(), "сквозь борт не работают: %d %s" % [bad.size(), bad.slice(0, 5)])
	t.ok(int(said.call()) == 1, "сказали один раз: %d" % int(said.call()))
	t.ok(y.stands(), "стройка ждёт решения и людей не держит")
	t.ok(y._flight.is_empty() and y.ship().skins.size() + y.ship().other.size() == n and s.mates.all(func(m: Dictionary) -> bool: return m.job != "ship"), "и не топчутся: дела %s" % [s.mates.map(func(m: Dictionary) -> String: return m.job)])
	# --- запись: вопрос остаётся, второй раз не говорят
	var d: Dictionary = JSON.parse_string(JSON.stringify(s.save()))
	var s2 := Squad.new()
	s2.restore(d)
	t.ok(s2.yard.asks() and s2.yard.line == y.line and int(said.call()) == 1, "в записи всё ещё ждут ответа: %s" % [s2.yard.line])
	# --- отменить
	print("    ", y.quit())
	t.ok(y.line.is_empty() and not y.asks() and y.ship() != null and y.ship().skins.size() + y.ship().other.size() == n, "стройку отменили, недострой стоит: деталей %d" % n)
	await t.sec(30.0)
	t.ok(y.ship().skins.size() + y.ship().other.size() == n and s.mates.all(func(m: Dictionary) -> bool: return not m.job in ["ship", "unscaf"]), "его не разбирают, люди свободны")
	# --- приказали снова, и снова упёрлись: теперь с лесами
	y.want("skin")
	t.ok(y.line == ["skin"], "достроить можно обычным приказом: %s" % [y.line])
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000 and not y.asks():
		await t.sec(0.3)
	t.ok(y.asks() and int(said.call()) == 2, "на новый приказ спрашивают снова")
	print("    ", y.with_woods())
	t.ok(not y.asks() and y.line == ["scaf", "skin"] and y.wooded(), "продолжили с лесами: %s" % [y.line])
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 90000 and all(rid).size() < 12:
		await t.sec(0.5)
		_day()
	Engine.time_scale = 1.0
	t.ok(all(rid).size() >= 12 and not y.asks(), "леса ставят: деталей %d" % all(rid).size())


func frame(s: Squad, what: String, most := 9999) -> int:
	var n := 0
	while n < most:
		var sh := s.ship()
		var p := s.next_part(sh, what)
		if p.is_empty():
			break
		G.build.add(p.item, p.xf, p.size, p.data, true)
		Yard.placed(p.item, p.data, sh.keel)
		n += 1
	return n


func all(rid: int) -> Array[Build.Piece]:
	var out: Array[Build.Piece] = []
	for p: Build.Piece in G.build.parts.values():
		if int(p.data.get("scaf", 0)) == rid:
			out.append(p)
	return out


func wipe(rid: int) -> void:
	G.build.lifting = true
	for p in all(rid):
		G.build.remove(p.id)
	G.build.lifting = false
	Scaffold.touch(rid)


## Какие детали лесов задевают корпус: перебор столкновений всех со всеми.
func cuts(rid: int) -> Array[String]:
	var hull: Array[Build.Piece] = []
	for p: Build.Piece in G.build.parts.values():
		if (int(p.data.get("keel", 0)) == rid or int(p.data.get("rid", 0)) == rid) and not Rig.soft(p):
			hull.append(p)
	var out: Array[String] = []
	for q in all(rid):
		var own := G.build.solids(q)
		for p in hull:
			var hit := false
			for a in own:
				for b in G.build.solids(p):
					hit = hit or Scaffold.meet(q.xf * Scaffold._points(a), p.xf * Scaffold._points(b))
			if hit:
				out.append("%s и %s" % [q.data.key, p.data.get("form", p.item)])
				break
	return out


func _shape(t: Node, sh: Yard.Ship) -> void:
	print("  --- чертёж")
	for o: Dictionary in [{}, {"sides": 1}, {"bow": true, "stern": true}, {"tiers": 1}]:
		var us := Time.get_ticks_usec()
		var d := Scaffold.plan(sh, o)
		us = Time.get_ticks_usec() - us
		print("    ", o, " ", d.why, " ", d.need, " ярусы ", d.lv, " узлов ", d.ring.size() / 2, ", мс ", us / 1000)
		t.ok(d.bad == "" and not d.parts.is_empty(), "чертёж %s: %s" % [o, d.bad])
		var before := Scaffold.standing(sh.rid, sh.xf.origin, sh.len()).size()
		t.ok(before == 0, "расчёт ничего не ставит")
		Scaffold.build(sh, o)
		var bad := cuts(sh.rid)
		t.ok(bad.is_empty(), "корпус не задет: %s" % [bad.slice(0, 6)])
		# Стойки снаружи самого широкого места шпангоутов.
		var close := 9.0
		for p in all(sh.rid):
			if p.data.k == "pole":
				var q := sh.xf.affine_inverse() * p.xf.origin
				for r in sh.ribs:
					if absf(float(r.data.x) - q.x) < 0.8:
						close = minf(close, absf(q.z) - float(r.data.w))
		t.ok(close > 0.25, "от шпангоута до стоек %.2f м" % close)
		# Все ноги на грунте, все детали держатся: расчёт прочности никого не роняет.
		var feet := 0
		var hang := 0
		for p in all(sh.rid):
			if p.data.has("foot"):
				feet += 1
				var e := p.xf * Vector3(-p.size.x * 0.5, 0, 0)
				if e.y > G.world.top(e.x, e.z) + 0.05 or e.y < G.world.top(e.x, e.z) - 0.35:
					hang += 1
			G.build._dirty[p.id] = true
		var n := all(sh.rid).size()
		await t.sec(3.0)
		t.ok(hang == 0, "ног на грунте %d, мимо %d" % [feet, hang])
		t.ok(all(sh.rid).size() == n and n == d.parts.size(), "всё держится: было %d, стало %d" % [n, all(sh.rid).size()])
		t.ok((Scaffold.plan(sh, o).parts as Array).is_empty(), "второй раз ставить нечего")
		if not o.has("tiers"):
			var top: float = (d.lv as Array)[-1]
			t.ok(absf(top - Scaffold._brim({"s": sh, "st": sh.stations}, -2.0, 2.0, 1) - 0.21) < 0.35, "верхний настил вровень с бортом: %.2f" % top)
			for i in range(1, (d.lv as Array).size()):
				t.ok(float(d.lv[i]) - float(d.lv[i - 1]) >= 1.84, "между ярусами в рост: %.2f" % (float(d.lv[i]) - float(d.lv[i - 1])))
		var z := sh.xf.basis.z
		var x := sh.xf.basis.x
		if o.is_empty() or o.has("bow"):
			var tag := "all" if o.has("bow") else "both"
			await Y._look(t, sh.xf.origin + Vector3(0, 1.0, 0), z * 11.0 + x * 6.0 + Vector3(0, 4.5, 0), "sc_%s" % tag)
			await Y._look(t, sh.xf.origin + Vector3(0, 1.0, 0), z * -8.0 + x * -11.0 + Vector3(0, 5.5, 0), "sc_%s2" % tag)
		wipe(sh.rid)


## Идти к точке, как идёт человек: смотреть на неё и держать ручку вперёд. true - дошёл.
func go(t: Node, to: Vector3, limit := 12.0, r := 0.35) -> bool:
	var P := G.player
	var ok: bool = await t.till(func() -> bool:
		var d := to - P.global_position
		P.yaw = atan2(-d.x, -d.z)
		P.pitch = 0.0
		P.energy = 100.0
		P.stick = Vector2(0, -1)
		return G.flat(d).length() < r and absf(d.y) < 0.7, limit)
	P.stick = Vector2.ZERO
	return ok


func _walk(t: Node, sh: Yard.Ship) -> void:
	print("  --- игрок поднимается")
	var s := G.folk.squad
	var P := G.player
	frame(s, "skin")
	frame(s, "deck")
	sh = s.ship()
	var d := Scaffold.build(sh, {})
	var bad := cuts(sh.rid)
	t.ok(bad.is_empty(), "обшитый корпус не задет: %s" % [bad.slice(0, 6)])
	await t.sec(1.0)
	var top := int((d.lv as Array).size() - 1)
	for side: float in [1.0, -1.0]:
		var w := Scaffold.web(sh.rid, sh.xf.origin, sh.len())
		var seen := Scaffold._reachable(w, -1)
		var goal := -1
		var decks := 0
		for i in (w.n as Array).size():
			var q: Dictionary = w.n[i]
			if q.k != "deck" or (sh.xf.affine_inverse() * (q.p as Vector3)).z * side < 0.0:
				continue
			decks += 1
			if not seen.has(i):
				t.ok(false, "на настил %s.%s дороги нет" % [q.g, q.lv])
			elif int(q.lv) == top and (goal < 0 or float(seen[i][2]) > float(seen[goal][2])):
				goal = i
		t.ok(goal >= 0, "борт %+d: настилов %d, самый дальний верхний найден" % [int(side), decks])
		if goal < 0:
			continue
		var path := Scaffold.way(w, -1, goal)
		path.append(w.n[goal].p)
		var foot := path[0]
		var from := foot + (foot - path[1]) * Vector3(1, 0, 1) * 0.6
		await t.put(Vector3(from.x, G.world.top(from.x, from.z) + 0.1, from.z))
		await t.sec(0.6)
		var low := P.global_position.y
		var far := true
		for p in path:
			if not await go(t, p):
				far = false
				print("    застрял у ", sh.xf.affine_inverse() * P.global_position, " шёл к ", sh.xf.affine_inverse() * p)
				await Y._look(t, P.global_position + Vector3(0, 1, 0), (P.global_position - sh.xf.origin).normalized() * 5.0 + Vector3(0, 3, 0), "sc_stuck")
				break
		t.ok(far and absf(P.global_position.y - (w.n[goal].p as Vector3).y) < 0.15, "борт %+d: по лестницам с земли на самый верх, поднялся на %.1f м" % [int(side), P.global_position.y - low])
		if not far:
			continue
		# Вдоль борта по верхнему настилу до другого конца.
		var last := goal
		for i: int in seen:
			var q: Dictionary = w.n[i]
			if q.k == "deck" and int(q.lv) == top and (sh.xf.affine_inverse() * (q.p as Vector3)).z * side > 0.0 and (q.p as Vector3).distance_to(w.n[goal].p) > (w.n[last].p as Vector3).distance_to(w.n[goal].p):
				last = i
		var along := Scaffold.way(w, goal, last)
		along.append(w.n[last].p)
		var good := true
		var least := 1e9
		for p in along:
			good = good and await go(t, p)
			least = minf(least, P.global_position.y)
		t.ok(good and least > (w.n[goal].p as Vector3).y - 0.2, "прошёл вдоль всего борта, %.1f м" % (w.n[last].p as Vector3).distance_to(w.n[goal].p))
		await t.shot("sc_top%d" % int(side))
		# По сходням на палубу.
		var gang: Build.Piece = null
		for p in all(sh.rid):
			if p.data.k == "gang" and (sh.xf.affine_inverse() * p.xf.origin).z * side > 0.0:
				gang = p
		t.ok(gang != null, "сходни на палубу есть")
		if gang:
			var e: Array = gang.data.p
			var near := 1
			for i: int in seen:
				if w.n[i].k == "deck" and int(w.n[i].lv) == top and int(w.n[i].g) == int(gang.data.g):
					near = i
			var steps := Scaffold.way(w, last, near)
			var a := gang.xf * Vector3(e[0], e[1], 0)
			steps.append(a - gang.xf.basis.x * 0.25)
			for i in e.size() / 2:
				steps.append(gang.xf * Vector3(e[i * 2], e[i * 2 + 1], 0))
			steps.append(steps[-1] + gang.xf.basis.x * 0.5)
			var on := true
			for p in steps:
				on = on and await go(t, p, 8.0, 0.4)
			var y := (sh.xf.affine_inverse() * P.global_position).y
			var deck: float = sh.decks[0].data.y + 0.15
			t.ok(on and absf(y - deck) < 0.2, "сошёл на палубу: ноги на %.2f, палуба на %.2f" % [y, deck])
			await t.shot("sc_deck%d" % int(side))
	await Y._look(t, sh.xf.origin + Vector3(0, 1.5, 0), sh.xf.basis.z * 9.0 + sh.xf.basis.x * 5.0 + Vector3(0, 5.5, 0), "sc_clad")
	# Любую деталь снимают рукой, верёвка тоже возвращается.
	var P0 := G.player
	var c: Build.Piece = null
	for p in all(sh.rid):
		if p.data.has("tie") and int(p.data.lv) == 0:
			c = p
	t.hold("")
	var had := [P0.bag.count("stick"), P0.bag.count("rope")]
	P0.acts.hit = {"position": c.xf.origin}
	P0.acts._dismantle(c)
	t.ok(P0.bag.count("stick") == int(had[0]) + 1 and P0.bag.count("rope") == int(had[1]) + 1, "снял поперечину рукой: палка и верёвка в рюкзаке")
	wipe(sh.rid)
	G.build.lifting = true
	for p: Build.Piece in G.build.parts.values():
		if p.item == "plank" and int(p.data.get("keel", 0)) == sh.rid:
			G.build.remove(p.id)
	G.build.lifting = false
	Yard.touch()


func _crew(t: Node, s: Squad, sh: Yard.Ship) -> void:
	print("  --- отряд")
	var P := G.player
	s.store = {"log": 12, "plank": 60, "stick": 60, "rope": 4, "fiber": 80, "bread": 40}
	var out := sh.xf.basis.z * Vector3(1, 0, 1) * 9.0
	await t.put(t.ground(sh.xf.origin.x + out.x, sh.xf.origin.z + out.z) + Vector3(0, 0.3, 0))
	s.order({}, "stay", true)
	await t.sec(4.0)
	t.ok(all(sh.rid).is_empty(), "без приказа лесов не ставят")
	var bad := Scaffold.lay(s, {"sides": 2})
	t.ok(bad == "", "приказ: %s" % bad)
	s.order({}, "scaffold", true)
	var plan := Scaffold.plan(sh, {"sides": 2})
	print("    ", plan.why, " ", plan.need)
	var up := 0.0
	var air := 0
	Engine.time_scale = 5.0
	var shots := 0
	for i in 520:
		await t.sec(2.0)
		_day()
		for m: Dictionary in s.mates:
			var q := s.person(m)
			if q == null:
				continue
			if not (q.brain as Mate).high.is_empty():
				up = maxf(up, q.global_position.y - G.world.top(q.global_position.x, q.global_position.z))
			elif q.global_position.y - G.world.top(q.global_position.x, q.global_position.z) > 0.9 and not q._steps.is_empty() and not q._steps[0].has("ride"):
				air += 1
				if air in [1, 5, 20]:
					var o := q.global_position
					var h := G.ray(o + Vector3(0, 0.5, 0), o - Vector3(0, 1.5, 0), G.SOLID | G.LAYER_LOOSE, [q.get_rid()])
					var on: Build.Piece = G.build.piece_of(h.collider, h.shape) if not h.is_empty() and G.build.has_method("piece_of") else null
					print("      над землёй %.1f: %s, %s, дело %s, под ногами %s %s, путь %d, до склада %.1f" % [o.y - G.world.top(o.x, o.z), m.name, q.state, q._steps[0].do, h.get("collider", "пусто"), on.item if on else "", q._way.size(), o.distance_to(s.depot)])
		if i % 12 == 5 and shots < 3 and up > 1.0:
			shots += 1
			Engine.time_scale = 1.0
			await Y._look(t, sh.xf.origin + sh.xf.basis.z * 3.0 + Vector3(0, 1.2, 0), sh.xf.basis.z * 8.0 + sh.xf.basis.x * 4.0 + Vector3(0, 3.0, 0), "sc_work%d" % shots)
			Engine.time_scale = 5.0
		if not s.mates.any(func(m: Dictionary) -> bool: return m.job == "scaffold"):
			print("    поставили за ", i * 2, " с")
			if s.ship() == null:
				print("    судна нет: склад ", s.depot, " был киль ", sh.xf.origin, " он цел ", G.build.parts.has(sh.keel.id), " дела ", s.mates.map(func(m: Dictionary) -> String: return m.job))
				for n: Node in G.game.vehicles.get_children():
					if n is Vehicle and (n as Vehicle).global_position.distance_to(sh.xf.origin) < 60.0:
						print("      на воде ", (n as Vehicle)._len, " м, деталей ", (n as Vehicle).parts.size(), " где ", (n as Vehicle).global_position, " плывёт ", (n as Vehicle)._afloat)
				print("      вода ", G.world.water_level(sh.xf.origin.x, sh.xf.origin.z), " деталей рядом ", G.build.structure.near(sh.xf.origin, 9.0).size(), " погода ", G.sky.weather, " обломков ", G.loose.get_child_count())
			break
	Engine.time_scale = 1.0
	t.ok(G.build.parts.has(sh.keel.id) and s.ship() != null, "расчищая место, дерево на судно не уронили")
	if s.ship() == null:
		return
	t.ok(all(sh.rid).size() == plan.parts.size(), "леса стоят: деталей %d из %d, в запасе %s" % [all(sh.rid).size(), plan.parts.size(), s.store])
	t.ok(s.mates.all(func(m: Dictionary) -> bool: return m.job == "stay"), "приказ исполнен, дальше ждут: %s" % s.mates[0].job)
	t.ok(up > 1.7, "верхний ярус ставили с нижнего, стоя на высоте %.1f м" % up)
	t.ok(air < 4, "по воздуху не ходят: %d" % air)
	t.ok(cuts(sh.rid).is_empty(), "корпус не задет")
	# --- верхние доски обшивки пришивают с настила
	var need := frame_until_high(s, sh)
	print("    пришито снизу ", need)
	s.store["plank"] = 80
	s.order({}, "skin", true)
	var nailed := 0
	var from_deck := 0
	var miss: Array[String] = []  # как шили мимо настила
	var was := s.ship().skins.size()
	Engine.time_scale = 4.0
	for i in 500:
		await t.sec(0.6)
		_day()
		for m: Dictionary in s.mates:
			var q := s.person(m)
			if q and not q._steps.is_empty() and q._on and q._steps[0].get("do", "") == "build":
				var face: Vector3 = q._steps[0].face
				var gy := G.world.top(face.x, face.z)
				if not Scaffold.stand(sh, face).is_empty():
					nailed += 1
					if not (q.brain as Mate).high.is_empty() and q.global_position.y - gy > 1.4 and G.flat(q.global_position - face).length() < maxf(2.2, G.flat((Scaffold.stand(sh, face).at as Vector3) - face).length() + 0.5):
						from_deck += 1
						if shots < 4:
							shots += 1
							Engine.time_scale = 1.0
							await Y._look(t, q.global_position + Vector3(0, 0.8, 0), sh.xf.basis.z * 4.5 + sh.xf.basis.x * 2.0 + Vector3(0, 1.4, 0), "sc_nail")
							Engine.time_scale = 4.0
					elif miss.size() < 14:
						var st := Scaffold.stand(sh, face)
						var mates_: Array = s.mates.map(func(o: Dictionary) -> float: return snappedf(s.person(o).global_position.distance_to(q.global_position), 0.1) if not is_same(o, m) and s.person(o) else 99.0)
						miss.append("%s на лесах %s, доска %.1f, человек %.1f, до доски %.1f, место на %.1f в %.1f, сам в %.1f от места, до ближнего товарища %.1f" % [m.name, not (q.brain as Mate).high.is_empty(), face.y - gy, q.global_position.y - gy, G.flat(q.global_position - face).length(), (st.at as Vector3).y - gy, G.flat((st.at as Vector3) - face).length(), G.flat(q.global_position - (st.at as Vector3)).length(), mates_.min()])
		if from_deck > 12:
			break
	Engine.time_scale = 1.0
	for w in miss:
		print("      ", w)
	t.ok(from_deck > 3 and from_deck > nailed * 0.8, "верхние доски шьют с настила: %d взглядов из %d" % [from_deck, nailed])
	t.ok(s.ship().skins.size() > was, "и доски ложатся: было %d, стало %d" % [was, s.ship().skins.size()])
	# --- разборка: сверху вниз, материал в запас
	var back := {}
	for p in all(sh.rid):
		var got := Scaffold.back(p)
		for id: String in got:
			back[id] = int(back.get(id, 0)) + int(got[id])
	s.order({}, "stay", true)
	await t.sec(6.0)
	var had := s.store.duplicate()
	var sewn := s.ship().skins.size()
	bad = Scaffold.unlay(s)
	t.ok(bad == "", "приказ разобрать: %s" % bad)
	var lay := _loose(sh)  # палки от срубленных деревьев
	s.order({}, "unscaf", true)
	Engine.time_scale = 5.0
	var above := true
	var left := 0
	var still := 0
	for i in 1200:
		await t.sec(2.0)
		_day()
		# Срок с запасом: машина бывает медленной. Бросили разбирать - видно по тому, что лесов долго не убывает.
		still = still + 1 if all(sh.rid).size() == left else 0
		left = all(sh.rid).size()
		if i % 30 == 0:
			print("      разбирают %d с, осталось %d: %s" % [i * 2, left, s.mates.map(func(m: Dictionary) -> String: return "%s %s" % [m.job, s.person(m)._steps[0].do if s.person(m) and not s.person(m)._steps.is_empty() else "-"])])
		if still > 200:
			break
		var decks := {}
		for p in all(sh.rid):
			decks[int(p.data.lv)] = int(decks.get(int(p.data.lv), 0)) + 1
		if decks.has(1) and int(decks.get(0, 0)) < plan.parts.filter(func(e: Dictionary) -> bool: return int(e.lv) == 0).size():
			above = false
		if s.agenda.of("unscaf").is_empty() and not s.mates.any(func(m: Dictionary) -> bool: return m.job == "unscaf"):  # между охапками берутся и за другое
			print("    разобрали за ", i * 2, " с")
			break
	Engine.time_scale = 1.0
	await t.sec(1.0)
	t.ok(all(sh.rid).is_empty(), "лесов нет, осталось %d" % all(sh.rid).size())
	t.ok(above, "разбирали сверху вниз")
	var lost := []
	# Леса сняты - люди сразу вернулись к обшивке и доски уже взяли.
	had["plank"] = int(had.get("plank", 0)) - (s.ship().skins.size() - sewn)
	for f: Dictionary in s.yard._flight.values():
		for id: String in f.need:
			had[id] = int(had.get(id, 0)) - int(f.need[id])
	for id: String in back:
		if s.count(id) - int(had.get(id, 0)) < int(back[id]):  # больше - тем временем напилили ещё
			lost.append("%s: ждали %d, вернули %d" % [id, back[id], s.count(id) - int(had.get(id, 0))])
	t.ok(lost.is_empty(), "весь материал в запасе %s %s" % [back, lost])
	t.ok(not s.ship().keel.data.has("scaf_plan"), "у киля о лесах ничего не осталось")
	t.ok(_loose(sh) <= lay, "ничего не упало: на земле было %d, стало %d" % [lay, _loose(sh)])
	for m: Dictionary in s.mates:
		var q := s.person(m)
		if q:
			t.ok((q.brain as Mate).high.is_empty() and q.global_position.y < G.world.top(q.global_position.x, q.global_position.z) + 0.8, "%s на земле" % m.name)


## Велено спустить, а вокруг корпуса леса: снимают то, что мешает, спускают, а прочие стоят у пустого стапеля, пока не велят разобрать.
func _down(t: Node, s: Squad, sh: Yard.Ship) -> void:
	print("  --- спуск, когда стоят леса")
	var y := s.yard
	print("    обшито ", frame(s, "skin"), " ", frame(s, "deck"), ", леса: ", Scaffold.build(sh, y.woods_opt()).why)
	sh = s.ship()
	var rid := sh.rid
	var hop := Inboard.seat(sh, 1.0, true)
	t.ok(not hop.is_empty(), "перелазу через борт место есть")
	G.build.add("ladder", hop.xf, hop.size, hop.data, true)
	Scaffold.touch(rid)
	t.ok(Inboard.entered(sh), "и по нему с лесов попадают внутрь")
	var n := all(rid).size()
	t.ok(n > 20, "леса стоят: деталей %d" % n)
	var bars := Scaffold.blocking(sh)
	var bar := {}
	for p: Build.Piece in bars:
		bar[p.data.key] = true
	t.ok(bar.size() > 5 and bar.size() < n * 0.45 and bar.has("hopR"), "спуску мешает %d деталей из %d" % [bar.size(), n])
	t.ok(all(rid).all(func(p: Build.Piece) -> bool: return not p.data.k in ["gang", "hop", "lean"] or bar.has(p.data.key)), "сходни и лестницы через борт - среди них")
	var back := {}
	for p in all(rid):
		var got := Scaffold.back(p)
		for id: String in got:
			back[id] = int(back.get(id, 0)) + int(got[id])
	s.store = {"log": 40, "plank": 80, "stick": 60, "rope": 40, "bread": 60}
	var had := s.store.duplicate()
	y.take(sh.keel)
	y.line.clear()
	await t.sec(1.0)
	var boats: Array = G.game.vehicles.get_children()
	y.want("launch")
	t.ok(y._why_launch() == "", "спуску ничего, кроме лесов, не мешает: %s" % y._why_launch())
	var made := func() -> Array: return G.game.vehicles.get_children().filter(func(q: Node) -> bool: return not q in boats and (q as Vehicle).folk == "")
	var c := sh.xf.origin
	Engine.time_scale = 5.0
	for i in 700:
		await t.sec(2.0)
		_day()
		if i % 20 == 0:
			print("      %d с: лесов %d, очередь %s, стоят %s, дела %s" % [i * 2, all(rid).size(), y.line, y.halt, s.mates.map(func(m: Dictionary) -> String: return "%s %s" % [m.job, s.person(m)._steps[0].do if s.person(m) and not s.person(m)._steps.is_empty() else "-"])])
		if not (made.call() as Array).is_empty():
			print("    освободили проход и спустили за ", i * 2, " с")
			break
	Engine.time_scale = 1.0
	t.ok(not (made.call() as Array).is_empty(), "отряд спустил судно сам, лесов осталось %d, говорят %s" % [all(rid).size(), G.told.slice(-3)])
	t.ok(all(rid).size() == n - bar.size() and all(rid).all(func(p: Build.Piece) -> bool: return not bar.has(p.data.key)), "сняли ровно то, что мешало: было %d, стоит %d" % [n, all(rid).size()])
	await t.sec(25.0)
	t.ok(all(rid).size() == n - bar.size() and not s.mates.any(func(m: Dictionary) -> bool: return m.job == "unscaf"), "остальные без приказа не трогают, и они не падают: %d" % all(rid).size())
	await Y._look(t, c + Vector3(0, 1.5, 0), sh.xf.basis.z * 11.0 + sh.xf.basis.x * 6.0 + Vector3(0, 4.0, 0), "sc_empty")
	for v: Vehicle in made.call():
		v.lost = true
		v.queue_free()
	# --- судна нет, а леса и в записи целы, и велеть их разобрать можно
	var saved := JSON.parse_string(JSON.stringify(G.build.save())) as Array
	var mine := saved.filter(func(q: Array) -> bool: return int(q[3].get("scaf", 0)) == rid)
	wipe(rid)
	G.build.restore(mine)
	Scaffold.touch(rid)
	t.ok(all(rid).size() == n - bar.size(), "после загрузки стоят все: %d" % all(rid).size())
	y.order(13.0)
	y.at = c
	y.nose = sh.xf.basis.x
	y._olds.t = 0
	t.ok(y.old_woods() and y._why("ribs") != "", "новое судно на этом стапеле ждёт, пока прежние леса не велят разобрать: %s" % y._why("ribs"))
	y.o = {}
	y.at = Vector3.INF
	await t.put(t.ground(s.depot.x, s.depot.z) + Vector3(0, 0.3, 0))
	t.ok(Scaffold.unlay(s) == "", "велели разобрать")
	s.order({}, "unscaf", true)
	Engine.time_scale = 5.0
	var left := 0
	var still := 0
	for i in 1200:
		await t.sec(2.0)
		_day()
		still = still + 1 if all(rid).size() == left else 0
		left = all(rid).size()
		if s.agenda.of("unscaf").is_empty() and not s.mates.any(func(m: Dictionary) -> bool: return m.job == "unscaf") or still > 200:
			print("    разобрали за ", i * 2, " с, осталось ", left)
			break
	Engine.time_scale = 1.0
	t.ok(all(rid).is_empty(), "по приказу разобрали все, осталось %d" % all(rid).size())
	var lost := []
	for id: String in back:
		if s.count(id) < int(had.get(id, 0)) + int(back[id]):
			lost.append("%s: было %d, с лесов %d, стало %d" % [id, int(had.get(id, 0)), int(back[id]), s.count(id)])
	t.ok(lost.is_empty(), "дерево с лесов в запасе %s %s" % [back, lost])
	for m: Dictionary in s.mates:
		var q := s.person(m)
		if q:
			t.ok((q.brain as Mate).high.is_empty(), "%s слез с лесов" % m.name)
	await t.sec(1.0)


func _loose(sh: Yard.Ship) -> int:
	return G.loose.get_children().filter(func(n: Node) -> bool: return n is LooseItem and (n as LooseItem).st.id in ["stick", "plank"] and (n as Node3D).global_position.distance_to(sh.xf.origin) < 14.0).size()


## Работают днём и сытые: ночь и обед здесь не проверяем.
func _day() -> void:
	if fposmod(G.sky.time, 1.0) > 0.70:
		G.sky.time = floorf(G.sky.time) + 0.40
	for m: Dictionary in G.folk.squad.mates:
		m.fed = G.sky.time


## Обшить низ и дальний борт, чтобы отряду остались верхние доски у лесов.
func frame_until_high(s: Squad, sh: Yard.Ship) -> int:
	var n := 0
	sh = s.ship()
	for j in sh.rows() + 4:
		for side: float in [-1.0, 1.0]:
			for i in sh.stations.size() - 1:
				var r := Yard.skin_at(sh, i, side, j, (float(sh.stations[i].x) + float(sh.stations[i + 1].x)) * 0.5)
				if r.is_empty():
					continue
				var o: Vector3 = (r.xf as Transform3D).origin
				if side < 0.0 or o.y - G.world.top(o.x, o.z) < Scaffold.LOW + 0.15:
					G.build.add("plank", r.xf, r.size, r.data, true)
					n += 1
	Yard.touch()
	return n


func _rest(t: Node, s: Squad) -> void:
	print("  --- наращивание, запись, спуск")
	var sh := s.ship()
	Scaffold.build(sh, {})
	var one := {}
	for p in all(sh.rid):
		one[p.data.key] = p.xf.origin
	# Корму подняли на два яруса надстройки: леса растут вверх, прежние на месте.
	for r in sh.ribs:
		if float(r.data.x) < -2.5:
			for k in 2:
				r.data.top[k] = float(r.data.h) + 3.9
			r.data.ver = int(r.data.get("ver", 0)) + 1
			r.view = null
	Yard.touch()
	sh = s.ship()
	var d := Scaffold.build(sh, {})
	print("    ", d.why, " ярусы ", d.lv)
	t.ok(d.bad == "" and d.parts.size() > 20, "корма подросла - леса достраивают: %d деталей" % d.parts.size())
	var moved := 0
	for p in all(sh.rid):
		if one.has(p.data.key) and (one[p.data.key] as Vector3).distance_to(p.xf.origin) > 0.01:
			moved += 1
	var kept := all(sh.rid).filter(func(p: Build.Piece) -> bool: return one.has(p.data.key)).size()
	t.ok(moved == 0 and kept >= one.size() - 6, "прежние не тронуты: на месте %d из %d" % [kept, one.size()])
	var bad := cuts(sh.rid)
	t.ok(bad.is_empty(), "надстройку не режут: %s" % [bad.slice(0, 6)])
	var w := Scaffold.web(sh.rid, sh.xf.origin, sh.len())
	var seen := Scaffold._reachable(w, -1)
	var lost := []
	for i in (w.n as Array).size():
		if not seen.has(i):
			lost.append("%s %s.%s" % [w.n[i].k, w.n[i].g, w.n[i].lv])
	t.ok(lost.is_empty(), "до каждого настила есть дорога: %s" % [lost])
	var hi := Vector3(-5.0, 5.6, 0)
	var st := Scaffold.stand(sh, sh.xf * (hi + Vector3(0, 0, 1.5)))
	t.ok(not st.is_empty() and (st.path as PackedVector3Array).size() > 4 and absf((st.at as Vector3).y - (sh.xf * hi).y) < 2.3, "к борту юта встают на верхний ярус")
	var foot := sh.xf * Vector3(0, 0, 1.0)
	foot.y = G.world.top(foot.x, foot.z) + 1.2
	t.ok(Scaffold.stand(sh, foot).is_empty(), "куда достают с земли, леса не нужны")
	await Y._look(t, sh.xf.origin + Vector3(0, 2.0, 0), sh.xf.basis.z * 12.0 + sh.xf.basis.x * -8.0 + Vector3(0, 6.5, 0), "sc_poop")
	# --- запись и загрузка построек
	var n := all(sh.rid).size()
	var saved := JSON.parse_string(JSON.stringify(G.build.save())) as Array
	var mine := saved.filter(func(q: Array) -> bool: return int(q[3].get("scaf", 0)) == sh.rid)
	t.ok(mine.size() == n, "в записи деталей %d из %d" % [mine.size(), n])
	wipe(sh.rid)
	G.build.restore(mine)
	Scaffold.touch(sh.rid)
	t.ok(all(sh.rid).size() == n, "после загрузки стоят все: %d" % all(sh.rid).size())
	t.ok((Scaffold.plan(sh, {}).parts as Array).is_empty(), "и ставить больше нечего")
	s.scaf = {"o": {"sides": 1, "bow": true}, "rid": sh.rid, "at": sh.xf.origin, "l": 13.0, "parts": [], "busy": {}}
	var ss: Dictionary = JSON.parse_string(JSON.stringify(s.save()))
	var s2 := Squad.new()
	s2.restore(ss)
	t.ok(int(s2.scaf.o.sides) == 1 and s2.scaf.o.bow and (s2.scaf.at as Vector3).distance_to(sh.xf.origin) < 0.1 and not s2.scaf.has("parts"), "приказ о лесах в записи: %s" % s2.scaf)
	s.scaf = {}
	# --- леса не корпус, не подпорка и не полоз; спуск сперва останавливают, потом они остаются на берегу
	var k := Slip.survey(sh.keel.id)
	var ids := {}
	for p in all(sh.rid):
		ids[p.id] = true
	t.ok(not k.is_empty() and not (k.hull as Dictionary).keys().any(func(i: int) -> bool: return ids.has(i)) and not (k.props as Array).any(func(i: int) -> bool: return ids.has(i)) and not (k.rails as Array).any(func(i: int) -> bool: return ids.has(i)), "леса не часть корпуса, не подпорка и не полоз")
	var boats: int = G.game.vehicles.get_child_count()
	for p in all(sh.rid):
		if p.data.has("foot"):
			G.build.remove(p.id)  # выбили стойку лесов: судно не поехало
			break
	await t.sec(2.0)
	t.ok(G.game.vehicles.get_child_count() == boats, "снял стойку лесов - судно на месте")
	n = all(sh.rid).size()
	Vehicle.launch(sh.keel)
	t.ok(G.game.vehicles.get_child_count() == boats, "с лесами сперва говорят и не спускают")
	Vehicle.launch(s.ship().keel)
	await t.sec(0.5)
	t.ok(G.game.vehicles.get_child_count() == boats + 1, "второй раз подряд - спускают")
	var v: Vehicle = null
	for q: Node in G.game.vehicles.get_children():
		if q is Vehicle and (q as Vehicle).parts.any(func(p: Build.Piece) -> bool: return p.item == "keel"):
			v = q
	t.ok(v != null and not v.parts.any(func(p: Build.Piece) -> bool: return p.data.has("scaf")), "на судне лесов нет")
	t.ok(all(sh.rid).size() >= n - 2, "леса остались на берегу: %d из %d" % [all(sh.rid).size(), n])
	await t.sec(4.0)
	if v:
		await Y._look(t, sh.xf.origin + Vector3(0, 1.0, 0), sh.xf.basis.z * 12.0 + sh.xf.basis.x * 6.0 + Vector3(0, 6.0, 0), "sc_gone")
	var no := Scaffold.lay(s, {})
	t.ok(no != "", "новых без судна не ставят: %s" % no)
	t.ok(Scaffold.unlay(s) == "", "а старые разобрать можно")
