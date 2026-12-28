extends RefCounted
## Снарядить судно и разгрузить до корпуса. k - по часам, без игрока: всё сошлось поштучно; q - у причала: две пушки, паруса, гамаки
## уходят на берег, караул стоит, запись посреди дела, потом всё на прежних местах; b - с рейда шлюпкой; n - отказы и предупреждения;
## g - довооружить из запаса: пушки к пустым люкам, порох, список нехватки.

var Y: RefCounted
var O: RefCounted
var v: Vehicle
var s: Squad
var F: Refit
var quay: StaticBody3D
var _was := {}
var jump := 0.0
var _step := 0
var _scale := 1.0
var _last := {}
var _now := 0.0  # часы игры в секундах
var strangers := 0


func run(t: Node, seed_v: int) -> void:
	Y = load("res://tests/run_yard.gd").new()
	O = load("res://tests/run_order.gd").new()
	O.Y = Y
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 90.0)
	G.sky.wind = 0.1
	G.sky.time = 3.30
	O.vil = G.folk.around(G.player.global_position, 3)[0]
	F = G.folk.refit
	t.get_tree().process_frame.connect(_watch)
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "kqbng"
	for k: String in only:
		G.sky.time = floorf(G.sky.time) + 1.27
		Engine.time_scale = 1.0
		await call("_" + k, t)
		Engine.time_scale = 1.0
		for j in F.jobs:
			j.close()
		F.jobs.clear()
		if is_instance_valid(v):
			v.queue_free()
		if is_instance_valid(quay):
			quay.queue_free()
		await t.sec(0.5)


## Никто не прыгает с места на место. Издали людей двигают раз в несколько кадров, а часы бывают ускорены,
## поэтому меряем не кадр к кадру, а за секунду игры и дольше.
func _watch() -> void:
	if not is_instance_valid(G.player) or F == null:
		return
	var step := Engine.get_physics_frames()
	# Кадры шли с той скоростью часов, что была до этого: в конце ожидания её уже вернули к единице, и полсекунды считались за десятую.
	var gone := maxf(0.0, step - _step) / Engine.physics_ticks_per_second * maxf(_scale, Engine.time_scale)
	_scale = Engine.time_scale
	_now += gone
	var last := _last
	_last = {}
	for j in F.jobs:
		for w in j.men:
			if is_instance_valid(w.q) and not w.gone and w.seat < 0:
				var id := w.q.get_instance_id()
				var p := w.q.global_position
				_last[id] = p
				if last.has(id) and p.distance_to(last[id]) > 4.2 * gone + 0.6:
					var m: Mate = w.q.brain as Mate
					print("      рывок за кадр: %s, %.1f м за %.2f с, %s -> %s, числится %s, дело %s, несёт ли работа %s, дорожка %s, через борт %s, тревога %s, судна не видно %s, ход %s" % [w.q.pname, p.distance_to(last[id]), gone, (last[id] as Vector3).snappedf(0.1), p.snappedf(0.1), w.place(w.at).snappedf(0.1), w.acts[0].get("do", "") if not w.acts.is_empty() else "-", m != null and m.haul == w, m != null and m.trip != null, w.q.boarding != null, w.q.alarm.get("do", "-"), w.q._hid_on != null, w.q.state])
	_step = step
	var old := _was
	_was = {}  # кто отходил от дела, того меряют заново
	for j in F.jobs:
		for w in j.men:
			if not is_instance_valid(w.q) or w.gone:
				continue
			var p := w.q.global_position
			var id := w.q.get_instance_id()
			var was: Array = old.get(id, [])
			if w.seat >= 0 or was.is_empty():
				_was[id] = [p, w.seat < 0, _now]
				continue
			if not was[1]:
				_was[id] = [p, true, _now]
				continue
			var sec: float = _now - float(was[2])
			if sec < 1.0:
				_was[id] = was
				continue
			var d := p.distance_to(was[0]) - 2.4 * sec
			if d > 1.0 and d > jump:
				jump = d
				print("      прыжок %.1f за %.1f с: %s, дело %s %s, ноша %s, общая %s, упал %.1f: %s %s -> %s, где %s, дел %d" % [d, sec, w.q.pname, w.q.state, w.acts[0].get("do", "") if not w.acts.is_empty() else "-", is_instance_valid(w._box), w.acts[0].has("team") if not w.acts.is_empty() else false, w.q._drop_v, w.post, (was[0] as Vector3).round(), p.round(), w.at, w.acts.size()])
			_was[id] = [p, true, _now]


func wait(t: Node, fn: Callable, limit: float, fast := 4.0) -> bool:
	Engine.time_scale = fast
	var ok: bool = await t.till(fn, limit)
	Engine.time_scale = 1.0
	return ok


## Что стоит на судне: вид и место каждой детали.
func sign_of() -> Dictionary:
	var out := {}
	for p in v.parts:
		var k := "%s %s %s" % [p.item, p.data.get("form", ""), (p.xf.origin as Vector3).snappedf(0.05) + Vector3.ZERO]
		out[k] = int(out.get(k, 0)) + 1
	# Шлюпка, которую хоть раз брали, - уже настоящая лодка, см. Boats.unship. На своём месте она тогда, когда поднята, видна и
	# закреплена ровно там, где стояла деталью.
	for n: Node in G.game.vehicles.get_children():
		var b := n as Vehicle
		if b and not b.lost and b.visible and b.stowed == v:
			var k := "plank boat %s" % ((b._berth * Dinghy.TURN).origin.snappedf(0.05) + Vector3.ZERO)
			out[k] = int(out.get(k, 0)) + 1
	return out


func off(a: Dictionary, b: Dictionary) -> Array:
	return a.keys().filter(func(k: String) -> bool: return int(a[k]) != int(b.get(k, 0)))


func gear() -> int:
	return v.parts.filter(func(p: Build.Piece) -> bool: return Refit.kind(p) != "").size()


## Судно с командой: у причала или на рейде, с двумя пушками и обжитой палубой.
func ship(t: Node, kind: String, dock: bool, men := 9) -> void:
	var got: Array = await O.ship(t, kind)
	v = got[0]
	s = got[1]
	while s.mates.size() > men:
		var q := s.person(s.mates[-1])
		s.mates.pop_back()
		if q:
			G.folk.people.erase(q)
			q.queue_free()
	var guns := v.parts.filter(func(p: Build.Piece) -> bool: return p.item == "cannon")
	for p: Build.Piece in guns.slice(2):
		v._free_part(p)
	if dock:
		var to := Exodus.shore_near(v.global_position, 300.0)
		var d := ((to - v.global_position) * Vector3(1, 0, 1))
		var far := d.length()
		d = d.normalized()
		v.global_transform = Transform3D(Basis(d, Vector3.UP, d.cross(Vector3.UP)), v.global_position)
		v.linear_velocity = Vector3.ZERO
		quay = StaticBody3D.new()
		quay.collision_layer = G.LAYER_BUILD
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		var from := v._wide * 0.5 + 0.6
		b.size = Vector3(far - from + 1.0, 1.0, 22)
		cs.shape = b
		quay.add_child(cs)
		var u := Shaped.Soup.new()
		for k in int(b.size.x / 0.42):
			Props.bar(u, Vector3(-b.size.x * 0.5 + 0.21 + k * 0.42, 0.44, -11), Vector3(-b.size.x * 0.5 + 0.21 + k * 0.42, 0.44, 11), 0.20, 0.06, Shaped.SAPWOOD, 12.0)
		var mi := MeshInstance3D.new()
		mi.mesh = Shaped.to_mesh(u)
		mi.material_override = G.mat("solid")
		quay.add_child(mi)
		G.game.add_child(quay)
		var c := v.global_position + d * (from + b.size.x * 0.5)
		quay.global_transform = Transform3D(Basis(d, Vector3.UP, d.cross(Vector3.UP)), Vector3(c.x, G.water.level(v.global_position) + 0.7, c.z))
		await t.sec(2.0)
		G.player.global_position = v.global_transform * (Mate.on_deck(v, Vector3(0, 0, v._len * 0.18)) + Vector3(0, 0.4, 0))
	# Команда обживает палубу сама; чтобы не ждать, ставим сразу.
	for i in 40:
		var w := Berth.missing(v, s.mates.size())
		if w.is_empty():
			break
		(w.put as Callable).call()
	for q: Array in [["gunpowder", 30], ["pulley", 2], ["hook", 1], ["rope", 8]]:
		Hold.stow(v, q[0], q[1])
	await t.sec(4.0)
	jump = 0.0


func _go(t: Node, out: bool) -> bool:
	var r := F.order(s, v, out)
	t.ok(r[0], "приказ: %s" % r[1])
	return r[0]


func done() -> bool:
	return F.of(v) == null or F.of(v).mode == ""


func _note(w: String) -> void:
	var j := F.of(v)
	if j == null:
		print("    ", w, ": дела нет")
		return
	var by := {}
	for q in j.things:
		var k := "%s/%s/%s" % [q.k, q.w, q.get("how", "")]
		by[k] = int(by.get(k, 0)) + 1
	var no := j.things.filter(func(q: Dictionary) -> bool: return q.has("no")).map(func(q: Dictionary) -> String: return "%s: %s" % [q.k, q.no])
	if not no.is_empty():
		print("    не взять: ", no)
	print("    ", w, ": ", j.mode, " ", j.n, "/", j.total, " ", by, " люди ", j.men.map(func(p: Refit.Porter) -> String: return "%s%s" % [p.post, p.seat if p.seat >= 0 else ""]), " шлюпка ", j.skiff._step if j.skiff else "-", " сходни ", not j.gate.is_empty(), " час %.1f" % G.sky.hour())


func _k(t: Node) -> void:
	await ship(t, "galleon", false)
	var was := sign_of()
	var mass := v.mass
	var n := gear()
	print("    снимаемого ", n, " деталей, масса ", int(mass))
	if not await _go(t, true):
		return
	var j := F.of(v)
	_note("начали")
	for i in 2500:
		j._by_clock(20.0)
		if j.mode == "":
			break
	_note("разгрузили")
	var left := v.parts.filter(func(p: Build.Piece) -> bool: return Refit.kind(p) != "").map(func(p: Build.Piece) -> String: return p.item)
	t.ok(j.mode == "" and left.is_empty(), "на борту один корпус, осталось: %s" % [left])
	t.ok(v.parts.any(func(p: Build.Piece) -> bool: return p.item == "mast") and v.parts.any(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "balcony") and v.parts.any(func(p: Build.Piece) -> bool: return p.item == "helm"), "мачты, балконы и штурвал на месте")
	await t.sec(4.0)
	t.ok(v.mass < mass + 50.0 and v._hull_kg > 0.0, "без вещей судно держат камни в трюме: %d -> %d" % [int(mass), int(v.mass)])
	var on := G.build.parts.values().filter(func(p: Build.Piece) -> bool: return p.data.has("refit"))
	t.ok(on.size() == j.things.size() and on.size() > 20, "на берегу вещей: %d из %d" % [on.size(), j.things.size()])
	var keep := F.save()
	t.ok(var_to_bytes(keep).size() > 1000, "запись: %d КБ" % (var_to_bytes(keep).size() / 1024))
	keep = bytes_to_var(var_to_bytes(keep))
	F.restore(keep)
	await t.sec(1.0)
	j = F.of(v)
	t.ok(j != null and j.things.size() == on.size(), "после загрузки помнит вещи: %d" % (j.things.size() if j else -1))
	if j == null or not await _go(t, false):
		return
	for i in 2500:
		j._by_clock(20.0)
		if j.mode == "":
			break
	_note("снарядили")
	var now := sign_of()
	t.ok(off(was, now).is_empty() and off(now, was).is_empty(), "всё на прежних местах, нет: %s, лишнее: %s" % [off(was, now).slice(0, 6), off(now, was).slice(0, 6)])
	t.ok(not G.build.parts.values().any(func(p: Build.Piece) -> bool: return p.data.has("refit")), "на берегу ничего не забыли")
	await t.sec(4.0)
	t.ok(absf(v.mass - mass) < 120.0, "масса прежняя: %d и %d" % [int(mass), int(v.mass)])


func _q(t: Node) -> void:
	await ship(t, "galleon", true)
	var was := sign_of()
	if not await _go(t, true):
		return
	var j := F.of(v)
	t.ok(not j.gate.is_empty(), "у причала сходни: %s" % [j.gate])
	_note("начали")
	await wait(t, func() -> bool: return j.n >= 6 or done(), 90.0)
	_note("несут")
	await t.shot("rf_carry")
	t.ok(j.men.any(func(w: Refit.Porter) -> bool: return w.post == "guard"), "караул назначен")
	await wait(t, func() -> bool: return j.n >= j.total / 2 or done(), 300.0)
	_note("половина")
	await t.shot("rf_half")
	# Запись посреди дела.
	var at0 := v.global_position
	var keep: Variant = bytes_to_var(var_to_bytes(F.save()))
	F.restore(keep)
	await t.sec(1.0)
	jump = 0.0  # после загрузки часовые сразу у вещей
	j = F.of(v)
	t.ok(j != null and j.mode == "out", "запись посреди: дело идёт дальше")
	if j:
		print("    после загрузки: сходни %s, судно сдвинулось на %.2f м, причал в %.1f м" % [not j.gate.is_empty(), v.global_position.distance_to(at0), quay.global_position.distance_to(v.global_position)])
		t.ok(not j.gate.is_empty(), "у причала те же сходни, а не шлюпка")
	if j == null:
		return
	# Ночью не носят, а с рейда шлюпкой выходит дольше, чем по сходням: держим день и даём доделать.
	await wait(t, func() -> bool:
		G.sky.time = floorf(G.sky.time) + clampf(fposmod(G.sky.time, 1.0), 0.27, 0.80)
		return done(), 900.0)
	_note("разгрузили")
	var left := v.parts.filter(func(p: Build.Piece) -> bool: return Refit.kind(p) != "").map(func(p: Build.Piece) -> String: return p.item)
	t.ok(done() and left.is_empty(), "на борту один корпус, осталось: %s" % [left])
	await wait(t, func() -> bool: return j.on_watch() > 0, 40.0)
	t.ok(j.on_watch() > 0 and F.guarded(j.yard.at), "у вещей караул: %d" % j.on_watch())
	await t.shot("rf_yard")
	G.sky.time = floorf(G.sky.time) + 0.97
	await t.sec(6.0)
	t.ok(j.on_watch() > 0, "ночью караул стоит: %d" % j.on_watch())
	await t.shot("rf_night")
	G.sky.time = floorf(G.sky.time) + 1.27
	if not await _go(t, false):
		return
	t.ok(not j.gate.is_empty(), "обратно - по тем же сходням")
	await wait(t, func() -> bool:
		G.sky.time = floorf(G.sky.time) + clampf(fposmod(G.sky.time, 1.0), 0.27, 0.80)
		return done(), 900.0)
	_note("снарядили")
	var now := sign_of()
	t.ok(off(was, now).is_empty(), "всё на прежних местах, нет: %s" % [off(was, now).slice(0, 8)])
	if not off(was, now).is_empty():
		print("    запас ", s.store, ", в трюме ", Hold.boxes(v).map(func(q: Dictionary) -> String: return "%s %s" % [q.id, (q.get("load", []) as Array).map(func(o: Dictionary) -> String: return "%s %d" % [o.id, int(o.get("n", 1))])]), ", на земле ", G.loose.get_children().filter(func(q: Node) -> bool: return q is LooseItem).map(func(q: LooseItem) -> String: return "%s %s" % [q.st.id, q.global_position.round()]).slice(0, 12))
	await t.shot("rf_back")
	await wait(t, func() -> bool: return F.of(v) == null, 60.0)
	t.ok(F.of(v) == null, "караул вернулся, дело закрыто")
	t.ok(jump < 2.5, "никто не прыгает с места на место: %.1f м" % jump)


func _b(t: Node) -> void:
	await ship(t, "brig", false)
	var was := sign_of()
	if not await _go(t, true):
		return
	var j := F.of(v)
	t.ok(j.gate.is_empty(), "с рейда - шлюпкой")
	await wait(t, func() -> bool: return j.skiff != null and j.skiff._step == "side" and j.skiff.freight_.size() > 0, 90.0)
	_note("грузят шлюпку")
	await t.shot("rf_boat")
	await wait(t, func() -> bool: return j.n >= 3 or done(), 160.0)
	_note("первый рейс")
	await t.shot("rf_land")
	await wait(t, done, 700.0, 5.0)
	_note("разгрузили")
	var left := v.parts.filter(func(p: Build.Piece) -> bool: return Refit.kind(p) != "").map(func(p: Build.Piece) -> String: return p.item)
	t.ok(done() and left.is_empty(), "на борту один корпус, осталось: %s" % [left])
	t.ok(j.on_watch() > 0, "караул на берегу: %d" % j.on_watch())
	G.sky.time = floorf(G.sky.time) + 1.27
	if not await _go(t, false):
		return
	await wait(t, done, 700.0, 5.0)
	# Груз уже на борту, а шлюпку ещё поднимают талями: и она вернётся на своё место.
	await wait(t, func() -> bool: return off(was, sign_of()).is_empty(), 90.0)
	_note("снарядили")
	var now := sign_of()
	t.ok(off(was, now).is_empty(), "всё на прежних местах, нет: %s" % [off(was, now).slice(0, 8)])
	await wait(t, func() -> bool: return F.of(v) == null, 90.0)
	t.ok(F.of(v) == null, "караул вернулся на судно")
	t.ok(jump < 2.5, "никто не прыгает: %.1f м" % jump)


func _n(t: Node) -> void:
	await ship(t, "brig", false, 4)
	t.ok(F.warn(v) == "", "без вещей на берегу не предупреждают")
	if not await _go(t, true):
		return
	var j := F.of(v)
	var r := F.order(s, v, false)
	t.ok(not r[0], "встречный приказ: %s" % r[1])
	j.stop = false
	for i in 6:
		j._by_clock(400.0)
	var said := s.command("go")
	t.ok(Lang.like(said, "Сначала вернём"), "отплыть сразу нельзя: %s" % said)
	said = s.command("go")
	t.ok(not Lang.like(said, "Сначала вернём") and j.mode == "", "второй раз - уходим: %s" % said)
	s.command("stop")


func _g(t: Node) -> void:
	await ship(t, "galleon", false)
	for p: Build.Piece in v.parts.filter(func(q: Build.Piece) -> bool: return q.item == "cannon"):
		v._free_part(p)
	s.depot = s.bank()
	Hold.take(v, "gunpowder", Hold.count(v, "gunpowder"))
	s.store = {"cannon": 3, "gunpowder": 40, "stone": 5}
	if not await _go(t, false):
		return
	var j := F.of(v)
	print("    взялись: ", j.things.map(func(q: Dictionary) -> String: return "%s %s %d %s" % [q.k, q.st.id, int(q.st.get("n", 1)), q.w]), " место у пороха ", Hold.stow(v, "gunpowder", 0), " тара ", Hold.boxes(v).size(), " стеллажи ", Hold.racks(v).size(), " склад рядом ", s.depot.distance_to(v.global_position))
	for i in 400:
		j._by_clock(40.0)
		if j.mode == "":
			break
	var guns := Lading.Guns.guns(v).size()
	print("    порох: в запасе ", s.count("gunpowder"), ", нужно ", j.needs(), ", в трюме ", Hold.boxes(v).map(func(q: Dictionary) -> String: return "%s %s" % [q.id, q.get("load", [])]), ", вещи ", j.things.map(func(q: Dictionary) -> String: return "%s %s %s %s" % [q.k, q.st.id, q.w, q.get("how", "")]), " дело ", j.mode)
	t.ok(guns == 3, "пушки к пустым люкам: %d" % guns)
	t.ok(Hold.count(v, "gunpowder") >= 18 and s.count("cannon") == 0, "порох в трюме, по шесть зарядов на пушку: %d" % Hold.count(v, "gunpowder"))
	var no := j.lacks()
	t.ok(int(no.get("cannon", 0)) > 5 and int(no.get("stone", 0)) > 0, "не хватает: %s" % Refit.names(no))
