extends RefCounted
## Игрок провинился в чужом отряде или команде. g - отряд на суше: взял из общего, видели, связан, отсидел; n - не идёт: окрик,
## окрик, удар, прогнали; e - распутал узел и сбежал, поймали; s - судно: взял из груза, трюм, караул, вышел; r - засов
## ночью, за борт, хватились; c - высадка шлюпкой; j - острог; v - запись посреди срока; w - вахта; m - миска и работы под замком;
## l - береговой лагерь и обратно шлюпкой; b - шлюпка в одиночку, погоня, сдался; q - отпустили сами; u - рядовой: насмешки, работа,
## нахлебник; k - пайка, «Стащить», своя тара; i - вход Brig; p - прошлое догоняет в другом отряде; h - передал старшинство; t - против
## старшего: рассказал, накормил, подбросил, выборы; d - с капитаном в одной камере.

var Y: RefCounted
var O: RefCounted
var vil: Dictionary
var K: Culprit
var _way: Array = []
var _way_to := Vector3.INF
var _dry := Vector3.ZERO  # откуда начали: после проверок на судне лагерь ставят снова на суше


func run(t: Node, seed_v: int) -> void:
	Y = load("res://tests/run_yard.gd").new()
	O = load("res://tests/run_order.gd").new()
	O.Y = Y
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 90.0)
	G.sky.wind = 0.1
	G.sky.time = 3.40
	vil = G.folk.around(G.player.global_position, 3)[0]
	O.vil = vil
	K = G.folk.culprit
	if OS.has_environment("TRACE"):
		t.get_tree().process_frame.connect(_trace)
	_dry = G.player.global_position
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "gnesrcjvwmlbqukiphtd"
	for k: String in only:
		G.sky.time = floorf(G.sky.time) + 1.40
		Engine.time_scale = 1.0
		await call("_" + k, t)
		_calm()


func _calm() -> void:
	K.clear()
	K.cases.clear()
	K.book.clear()
	K.watch = {}
	if G.player.dead:
		print("    игрок погиб в этой части, дальше начинаем живым")
		G.player.respawn()
		G.hud.close()
	G.player.health = 100.0
	G.player.food = 80.0
	G.player.thirst = 80.0
	for b in G.folk.gang.list.duplicate():
		b.close()
	G.folk.gang.list.clear()
	for i in Bag.SIZE:
		G.player.bag.slots[i] = {}
	G.player.bag.touch()


func wait(t: Node, fn: Callable, sec: float, fast := 3.0) -> bool:
	Engine.time_scale = fast
	var ok: bool = await t.till(fn, sec)
	Engine.time_scale = 1.0
	return ok


## Чужой отряд, в который игрока уже приняли.
func band(t: Node, n := 6) -> Gang.Band:
	if G.world.water_level(G.player.global_position.x, G.player.global_position.z) > -900.0:
		G.player.deck = null
		await t.put(_dry + Vector3(0, 0.4, 0))
	var c: Vector3 = await Y._flat(t)
	await t.stand(c + Vector3(0, 0.4, 0))
	var N := G.folk.gang
	N.list.clear()
	N.start(vil, "wander", c)
	var b: Gang.Band = N.list[-1]
	b.move = G.sky.time + 99.0
	while b.squad.mates.size() < n:
		var m: Dictionary = b.squad.mates[-1].duplicate()
		m.index = int(m.index) + 1
		m.name = "Клим%d" % b.squad.mates.size()
		b.squad.mates.append(m)
	while b.squad.mates.size() > n:
		b.squad.mates.pop_back()
	b.squad.store = {"bread": 20, "log": 12, "stew": 4, "coin": 9}
	await wait(t, func() -> bool: return b.squad.camp.get("fire", false) and b.squad.mates.all(func(m: Dictionary) -> bool: return b.squad.person(m) != null), 40.0, 4.0)
	await t.stand(t.ground(b.squad.camp.at.x + 3.6, b.squad.camp.at.z + 2.4) + Vector3(0, 0.4, 0))  # не в костре
	G.player.health = 100.0
	b.me = true
	b.trust = 3
	b.job = {"what": "wood", "got": 0.0, "need": 4.0, "due": G.sky.time + 99.0}
	return b


var _was := ""


func _trace() -> void:
	if G.player == null:
		return
	var now := "шаг «%s» %s, ударов %d, окриков %d, здоровье %d%s, разбор %s, шлюпка %s" % [step(), "" if K.me.is_empty() else str(K.me.held.how), K.beaten, K._nag, roundi(G.player.health / 10.0) * 10, " МЁРТВ" if G.player.dead else "", K.talk.get("stage", "-"), Breakaway.now.step if Breakaway.now else "-"]
	if now != _was:
		_was = now
		print("      ~ %.2f %s" % [G.sky.hour(), now])


func _said(_t: Node, what: String) -> void:
	print("    %s: шаг «%s», здоровье %.0f, мёртв %s, палуба %s, ударов %d, до цели %.1f" % [what, step(), G.player.health, G.player.dead, G.player.deck != null, K.beaten, K.squad().court.convoy.goal(K.me).distance_to(G.player.global_position) if K.squad() and not K.me.is_empty() and K.squad().court.convoy.goal(K.me) != Vector3.INF else -1.0])


func step() -> String:
	return "" if K.me.is_empty() else str(K.me.held.step)


## Идти туда, куда велят, как шёл бы игрок.
func obey(t: Node, stop: Callable, sec: float) -> bool:
	var t0 := Time.get_ticks_msec()
	var P := G.player
	while Time.get_ticks_msec() - t0 < sec * 1000.0:
		if stop.call():
			P.set_physics_process(true)
			return true
		var s := K.squad()
		var to := s.court.convoy.goal(K.me) if s and not K.me.is_empty() else Vector3.INF
		if to != Vector3.INF and not step() in ["in", "seize", "boat"]:
			_glide(P, s, to)
			if OS.has_environment("TRACE") and Engine.get_physics_frames() % 150 == 0:
				print("      > игрок %s цель %s %.1f м, дорога %s, пол %s" % [P.global_position.snappedf(0.1), to.snappedf(0.1), P.global_position.distance_to(to), _way.slice(0, 3), P.is_on_floor()])
		await t.get_tree().physics_frame
	P.set_physics_process(true)
	return stop.call()


## По палубам и трапам - по той же дороге, что и люди, по суше - по прямой.
func _glide(P: Player, s: Squad, to: Vector3) -> void:
	var d := 2.2 / Engine.physics_ticks_per_second
	if s.sea and is_instance_valid(s.vessel) and K.me.held.how != "rope":
		var a := s.vessel.global_transform.affine_inverse() * P.global_position
		var b := s.vessel.global_transform.affine_inverse() * to
		if _way.is_empty() or _way_to.distance_to(b) > 0.3:
			_way = Berth.way(s.vessel, a, b)
			_way_to = b
		while _way.size() > 1 and a.distance_to(_way[0]) < 0.25:
			_way.pop_front()
		var q: Vector3 = _way[0] if not _way.is_empty() else b
		P.set_physics_process(false)  # по люкам и трапам - как люди, без толкотни
		P.global_position = s.vessel.global_transform * a.move_toward(q, d)
		P.velocity = Vector3.ZERO
		return
	# Вокруг костра, шалаша и штабеля, как обошёл бы человек.
	if _way.is_empty() or _way_to.distance_to(to) > 0.3 or Engine.get_physics_frames() % 40 == 0:
		var all := Detour.near(P.global_position, to) + Route.yards(vil, P.global_position)
		all.append_array(Detour.folk(vil, all, P.global_position, to))
		_way = Array(Route.around(P.global_position, to, all))
		_way_to = to
	while _way.size() > 1 and G.flat(P.global_position - (_way[0] as Vector3)).length() < 0.4:
		_way.pop_front()
	var next: Vector3 = _way[0] if not _way.is_empty() else to
	var v := (next - P.global_position) * Vector3(1, 0, 1)
	if v.length() > 0.2:
		P.global_position += v.normalized() * minf(d, v.length())


func act(t: Node, name: String) -> bool:
	await t.sec(0.2)
	G.player.acts._scan()
	for a: Dictionary in G.player.acts.list:
		if (a.n as String).begins_with(name):
			(a.fn as Callable).call()
			return true
	print("    нет «%s»: %s" % [name, t.names()])
	return false


func look_back(q: Person) -> void:
	if q == null:
		return
	var d := q.global_position - G.player.global_position
	G.player.yaw = atan2(-d.x, -d.z)
	G.player.pitch = -0.1


func shot(t: Node, n: String) -> void:
	if DisplayServer.get_name() != "headless":
		await t.sec(0.6)
		await t.shot(n)


## Караульный сейчас. null - нет.
func warden() -> Person:
	var s := K.squad()
	var r := s.court.convoy.of(K.me) if s and not K.me.is_empty() else null
	return s.person(r.warden) if r and not r.warden.is_empty() else null


## Дождаться ночи, в которую караульный задремал.
func doze(t: Node) -> bool:
	for i in 6:
		G.sky.time = floorf(G.sky.time) + 1.0 + 2.2 / 24.0
		K.me.held.until = G.sky.time + 2.0
		await t.sec(4.0)
		var g := warden()
		if g and g.has_meta("nods"):
			look_back(g)
			return true
	return false


func pick(t: Node) -> int:
	var n := 0
	# Как сделал бы игрок: ждёт, пока все улягутся и отвернутся.
	await wait(t, func() -> bool: return K.guarded() == null, 25.0)
	if K.guarded():
		print("      смотрит ", K.guarded().pname, " ", K.guarded().state, ", караульный ", warden().pname if warden() else "-")
	while K.me.has("held") and not K.me.held.get("loose", false) and n < 30:
		if K.guarded():
			await wait(t, func() -> bool: return K.guarded() == null, 10.0)  # кто-то повернулся: замирает
		if K.guarded() and n % 6 == 0:
			var q := K.guarded()
			print("      смотрит %s: %s, дело %s, до него %.1f м, час %.1f" % [q.pname, q.state, q._steps.map(func(e: Dictionary) -> String: return e.do), q.global_position.distance_to(G.player.global_position), G.sky.hour()])
			if q.brain is Mate:
				var w := q.brain as Mate
				var bed := w.s.bed_of(w.m)
				print("        приказ %s, держит %s, идёт к %s, стоит %s, кровать %s, лёг %s, путь %d, шалаш %s, лежанок %d" % [w.m.job, w.m.get("held", {}).get("how", "-"), q._ask, q.global_position, bed.xf.origin if bed else Vector3.INF, q._lying, q._way.size(), (w.s._hut.get("rest", []) as Array).size(), w.s.camp_beds()])
		K.fiddle()
		n += 1
		await t.sec(0.1)
	return n


## Под замок без разговоров.
func lock(t: Node, tr: Dictionary, what := "sit", days := 2) -> void:
	var c := K.crew()
	if not tr.is_empty():
		K.firm = Culprit.Company.make(K, tr)
		c.s = K.firm.squad
	K._arrest(c, {"at": c.at, "k": "steal", "saw": "Клим", "got": {}}, what, days)
	await wait(t, func() -> bool: return step() == "lead", 40.0)
	await obey(t, func() -> bool: return step() in ["", "in"], 90.0)
	_said(t, "под замок")


# --- отряд на суше


func _g(t: Node) -> void:
	var b: Gang.Band = await band(t)
	var P := G.player
	var s := b.squad
	t.ok(b.strict() > 1.2 and K.crew().get("at", "") == b.id, "в чужом отряде, людей %d, строгость %.1f" % [s.mates.size(), b.strict()])
	K.took(s, "bread", 6)
	var saw: bool = not K.cases.is_empty() and K.cases[0].saw != ""
	K.gave(s, "bread", 6)
	t.ok(saw or K.cases.is_empty(), "вернул, пока не хватились: дел %d" % K.cases.size())
	K.cases.clear()
	# Теперь на глазах.
	var w := s.person(s.mates[2])
	await t.put(w.global_position + Vector3(-sin(w._yaw), 0.1, -cos(w._yaw)) * 1.6)
	P.bag.gain({"id": "bread", "n": 6})
	K.took(s, "bread", 6)
	t.ok(not K.cases.is_empty() and K.cases[0].saw != "", "видел: %s" % (K.cases[0].saw if not K.cases.is_empty() else "никто"))
	var asked: bool = await wait(t, func() -> bool: return K.talk.get("stage", "") == "ask", 40.0)
	var lead := s.person(s.mates[0])
	t.ok(asked and lead.global_position.distance_to(P.global_position) < 5.0, "вожак подошёл и спросил: %.1f м" % lead.global_position.distance_to(P.global_position))
	look_back(lead)
	await shot(t, "mm_ask")
	t.ok(await act(t, "Отпираться"), "отпирается")
	t.ok(not K.me.is_empty() and K.me.held.what == "sit" and int(K.me.held.days) == 2, "соврал при свидетеле: дней %s" % (K.me.held.days if not K.me.is_empty() else "-"))
	if K.me.is_empty():
		return
	await wait(t, func() -> bool: return step() == "lead", 40.0)
	t.ok(step() == "lead" and K.tied(), "подошли и связали руки: %s" % step())
	await t.sec(1.0)
	var fr: Array = s.court.convoy.of(K.me).men
	if not fr.is_empty():
		look_back(s.person(fr[0]))
	await shot(t, "mm_tied")
	var there: bool = await obey(t, func() -> bool: return step() in ["", "in"], 60.0)
	_said(t, "дошёл")
	t.ok(there and K.beaten == 0, "дошёл сам, ударов %d" % K.beaten)
	if K.me.is_empty():
		return
	var at := P.global_position
	P.velocity = Vector3(3, 0, 0)
	await t.sec(1.2)
	t.ok(G.flat(P.global_position - at).length() < 0.6, "привязан: сдвинулся на %.2f м" % G.flat(P.global_position - at).length())
	await wait(t, func() -> bool: return warden() != null, 20.0)
	t.ok(warden() != null, "караульный есть")
	await t.sec(2.0)
	look_back(warden())
	await shot(t, "mm_fire")
	G.sky.time = float(K.me.held.until) + 0.01
	await wait(t, func() -> bool: return K.me.is_empty(), 30.0)
	t.ok(K.me.is_empty() and b.me and not K.tied(), "отсидел и вышел, в отряде остался")
	t.ok(K.strikes(b.id) == 1, "но помнят: %d" % K.strikes(b.id))


## Не идёт: окрик, второй, удары, и гонят.
func _n(t: Node) -> void:
	var b: Gang.Band = await band(t)
	var P := G.player
	P.bag.gain({"id": "coin", "n": 40})
	# От костра подальше: у самого огня он уже на месте, и вести некуда.
	for i in 24:
		var o: Vector3 = b.at + Vector3(cos(i * 0.7), 0, sin(i * 0.7)) * 14.0
		if Exodus.land(o.x, o.z) and G.build.structure.near(Vector3(o.x, G.world.top(o.x, o.z), o.z), 3.0).is_empty():
			await t.stand(t.ground(o.x, o.z) + Vector3(0, 0.4, 0))
			break
	K.charge(b.id, "fight", "Лука")
	await wait(t, func() -> bool: return K.talk.get("stage", "") == "ask", 40.0)
	K.answer("silent")
	t.ok(not K.me.is_empty(), "за драку берут под стражу")
	if K.me.is_empty():
		return
	await wait(t, func() -> bool: return step() == "lead", 40.0)
	var hp := P.health
	await wait(t, func() -> bool: return K._nag >= 2 or K.me.is_empty(), 60.0)
	t.ok(P.health >= hp - 0.5 and K._nag == 2, "стоит: окрикнули, раз %d" % K._nag)
	await wait(t, func() -> bool: return K.beaten >= 1 or K.me.is_empty(), 40.0)
	t.ok(P.health < hp and P.health > 10.0, "потом ударили: здоровья %.0f -> %.0f" % [hp, P.health])
	await wait(t, func() -> bool: return K.me.is_empty(), 90.0)
	t.ok(K.me.is_empty() and not b.me and P.health > 10.0 and P.bag.count("coin") < 40, "упёрся: отобрали монеты и прогнали, здоровья %.0f, монет %d" % [P.health, P.bag.count("coin")])


## Ночью караульный дремлет: узел, побег, погоня. Поймали - срок больше, второй раз ушёл.
func _e(t: Node) -> void:
	var b: Gang.Band = await band(t)
	var s := b.squad
	await lock(t, {})
	await wait(t, func() -> bool: return warden() != null, 20.0)
	await wait(t, func() -> bool: return K.guarded() != null, 20.0)  # караульный ещё идёт к нему
	K.fiddle()
	t.ok(K._bolt <= 0.0 and int(K.me.held.get("fuss", 0)) == 1, "днём при караульном узел не распутать: окрикнул")
	t.ok(await doze(t), "караульный задремал")
	await shot(t, "mm_nod")
	var n: int = await pick(t)
	t.ok(K.me.has("held") and K.me.held.get("loose", false) and not K.tied(), "узел распутан за %d рывков%s" % [n, "" if K.me.has("held") else ", а срок уже вышел"])
	if not K.me.has("held"):
		return
	s.court.convoy.alarm(K.me)
	await t.sec(0.6)
	# Караульный в двух шагах может схватить и сразу.
	t.ok(step() == "run" or int(K.me.held.get("tries", 0)) == 1, "тревога: ищут %d, шаг «%s»" % [s.court.convoy.of(K.me).hunters.size(), step()])
	var caught: bool = await wait(t, func() -> bool: return step() != "run", 60.0)
	if K.me.is_empty():
		t.ok(false, "поймали: ушёл, хотя стоял на месте")
		return
	t.ok(caught and int(K.me.held.get("tries", 0)) == 1 and float(K.me.held.ration) < 1.0 and int(K.me.held.days) >= 2, "поймали: пайка %.1f, дней %d" % [float(K.me.held.get("ration", 1.0)), int(K.me.held.days)])
	await obey(t, func() -> bool: return step() in ["", "in"], 60.0)
	if K.me.is_empty():
		t.ok(false, "снова связан: по дороге назад отпустили")
		return
	if K.me.held.has("bowl"):
		# Подошло время миски: руки развязали на еду, поел - связали снова.
		K.penance.eat()
		K.penance.drink()
	t.ok(step() == "in" and K.tied(), "снова связан: шаг «%s», дело «%s», как «%s», связан %s" % [step(), K.me.get("held", {}).get("what", "-"), K.me.get("held", {}).get("how", "-"), K.tied()])
	# И ушёл совсем.
	var rep := int(vil.rep)
	K.me.held.loose = true
	s.court.convoy.alarm(K.me)
	var away: Vector3 = b.at + Vector3(150, 0, 0)
	await t.stand(Vector3(away.x, G.world.top(away.x, away.z) + 0.4, away.z))
	await wait(t, func() -> bool: return K.me.is_empty(), 30.0)
	t.ok(K.me.is_empty() and not b.me and int(vil.rep) < rep, "ушёл: в отряд не вернётся, имя %d -> %d" % [rep, int(vil.rep)])
	t.ok(G.folk.gossip.acts.any(func(a: Dictionary) -> bool: return a.what == "fled" and a.v == vil.id), "молва о побеге пошла")


# --- судно


## Судно чужой деревни, игрок в команде.
func ship(t: Node, kind := "brig") -> Dictionary:
	var got: Array = await O.ship(t, kind)
	var v: Vehicle = got[0]
	var s: Squad = got[1]
	for q: Variant in G.folk.people.duplicate():
		if is_instance_valid(q) and (q as Person).brain is Mate:
			G.folk.people.erase(q)
			(q as Person).queue_free()
	if s:
		s.mates.clear()
	G.folk.squad.mates.clear()
	v.folk = vil.id
	v.moored = true
	G.folk.harbor.trips.clear()
	var w: Dictionary = G.folk.around(G.player.global_position, 4).filter(func(o: Dictionary) -> bool: return o.id != vil.id)[0]
	var p := v.global_position
	var tr := {"id": 4242, "from": vil.id, "to": w.id, "ship": v, "at": G.arr(p), "home": G.arr(p), "yaw": 0.0, "way": [], "back": [], "leg": "stay", "t": 90.0, "last": G.sky.time, "need": 1.0, "load": {"cloth": 9, "bread": 12}, "stuck": 0.0, "hired": true}
	G.folk.harbor.trips.append(tr)
	G.folk.harbor._cargo(v, tr.load)
	await wait(t, func() -> bool: return (G.folk.harbor._men.get(4242, []) as Array).size() >= 4, 30.0)
	return tr


func _s(t: Node) -> void:
	var tr := await ship(t)
	var v: Vehicle = tr.ship
	var P := G.player
	t.ok(K.crew().get("at", "") == "4242", "нанят на судно, в команде %d" % (G.folk.harbor._men.get(4242, []) as Array).size())
	var n := v.get_node_or_null("cargo") as Node3D
	P.global_position = n.global_position + v.global_basis * Vector3(1.2, 0.2, 0)
	await t.sec(1.0)
	P.acts._scan()
	t.ok(t.has_act("Взять тайком") >= 0, "у груза: %s" % t.names())
	K.pilfer(tr, "cloth", 3)
	t.ok(P.bag.count("cloth") == 3 and int(tr.load.cloth) == 6 and K.cases.size() == 1, "взял из груза 3, осталось %d" % int(tr.load.get("cloth", 0)))
	if K.cases.is_empty():
		return
	K.cases[0].saw = "Клим"
	K.cases[0].tell = 0.0
	var asked: bool = await wait(t, func() -> bool: return K.talk.get("stage", "") == "ask", 60.0)
	t.ok(asked and K.firm != null and K.firm.squad.mates.size() >= 4, "капитан подошёл: в страже %d" % (K.firm.squad.mates.size() if K.firm else 0))
	if K.firm == null:
		return
	var s := K.firm.squad
	look_back(s.person(s.mates[0]))
	await shot(t, "mm_cap")
	await act(t, "Отпираться")
	t.ok(not K.me.is_empty() and K.me.held.how == "hold", "место: %s" % (K.me.held.how if not K.me.is_empty() else "-"))
	if K.me.is_empty():
		return
	await wait(t, func() -> bool: return step() == "lead", 40.0)
	await t.sec(0.6)
	t.ok(not K.tied(), "руки свободны: на судне идёт сам")
	await shot(t, "mm_go")
	var there: bool = await obey(t, func() -> bool: return step() in ["", "in"], 90.0)
	var cell := Convoy.cell(v)
	t.ok(there and (v.global_transform.affine_inverse() * P.global_position).distance_to(cell.at) < 1.6, "в трюме за решёткой: до места %.1f м" % (v.global_transform.affine_inverse() * P.global_position).distance_to(cell.at))
	await wait(t, func() -> bool: return warden() != null, 20.0)
	await t.sec(6.0)
	var g := warden()
	t.ok(g != null and g.global_position.distance_to(P.global_position) < 3.2, "караульный у решётки: %.1f м" % (g.global_position.distance_to(P.global_position) if g else -1.0))
	look_back(g)
	await shot(t, "mm_hold")
	P.velocity = v.global_basis.x * 3.0
	await t.sec(1.0)
	t.ok((v.global_transform.affine_inverse() * P.global_position).distance_to(cell.at) < 1.0, "из-за решётки не выйти")
	G.sky.time = float(K.me.held.until) + 0.01
	await wait(t, func() -> bool: return step() in ["", "out"], 30.0)
	await obey(t, func() -> bool: return K.me.is_empty(), 90.0)
	t.ok(K.me.is_empty() and tr.hired, "выпустили на палубу, в команде остался")
	await wait(t, func() -> bool: return K.firm == null, 20.0)
	t.ok(K.firm == null and (G.folk.harbor._men[4242] as Array).all(func(q: Person) -> bool: return q.brain is Harbor.Hand), "команда вернулась к своей службе")


func _r(t: Node) -> void:
	var tr := await ship(t)
	var v: Vehicle = tr.ship
	await lock(t, tr)
	t.ok(step() == "in", "сидит")
	t.ok(await doze(t), "караульный задремал у решётки")
	var n: int = await pick(t)
	t.ok(K.me.held.get("loose", false), "засов отодвинут за %d" % n)
	await t.sec(1.5)
	t.ok(step() == "in", "никто не хватился: %s" % step())
	# За борт и вплавь.
	G.player.global_position = v.global_position + v.global_basis.x * (v._wide * 0.5 + 9.0)
	G.player.deck = null
	await t.sec(1.0)
	var rep := int(vil.rep)
	G.player.global_position += v.global_basis.x * 60.0
	await wait(t, func() -> bool: return K.me.is_empty(), 60.0)
	t.ok(K.me.is_empty() and not tr.hired and int(vil.rep) < rep, "ушёл вплавь: из команды выбыл, имя %d -> %d" % [rep, int(vil.rep)])


func _c(t: Node) -> void:
	var tr := await ship(t)
	var v: Vehicle = tr.ship
	await lock(t, tr, "cast", 0)
	t.ok(not K.me.is_empty(), "сидит до первой земли")
	var up: bool = await wait(t, func() -> bool: return step() in ["", "out"], 60.0)
	t.ok(up, "земля рядом: выводят")
	await obey(t, func() -> bool: return step() in ["", "boat"], 90.0)
	t.ok(step() == "boat", "в шлюпке с конвоем: %s" % step())
	if K.me.is_empty():
		return
	await t.sec(2.0)
	var l: Lighter = K.squad().court.convoy.of(K.me).boat
	await wait(t, func() -> bool: return not is_instance_valid(l) or l._step == "row" and l._t > 4.0, 60.0)
	if is_instance_valid(l):
		var d := v.global_position + Vector3(0, 2.0, 0) - G.player.eye()
		G.player.yaw = atan2(-d.x, -d.z)
		G.player.pitch = 0.05
		await shot(t, "mm_boat")
	var ashore: bool = await wait(t, func() -> bool: return K.me.is_empty(), 200.0, 4.0)
	t.ok(ashore and Seaway.depth(G.player.global_position) < 0.8 and not tr.hired, "высадили на берегу, глубина %.1f" % Seaway.depth(G.player.global_position))
	var next := [0]
	var home: bool = await wait(t, func() -> bool:
		if K.firm and Time.get_ticks_msec() > int(next[0]):
			next[0] = Time.get_ticks_msec() + 20000
			var S := K.firm.squad
			var boats := S.boats.map(func(b: Lighter) -> String: return "шаг «%s» %.0f с, до судна %.0f м, до игрока %.0f, гребцы %s" % [b._step, b._t, b.global_position.distance_to(v.global_position), b.global_position.distance_to(G.player.global_position), b.men.map(func(m: Dictionary) -> String: return m.name)])
			var men := S.mates.map(func(m: Dictionary) -> String:
				var q := S.person(m)
				return "%s: %s, на берегу %s, до игрока %.0f м, здоровье %.0f" % [m.name, q.state, (q.brain as Mate).shore, q.global_position.distance_to(G.player.global_position), q.hp] if q else "%s: тела нет" % m.name)
			var runs := S.court.convoy.runs.values().map(func(o: Convoy.Run) -> String: return "домой %s, конвой %s, ждут %.0f с" % [o.home, o.men.map(func(m: Dictionary) -> String: return "%s%s" % [m.name, "" if m in S.mates else " погиб"]), o.t])
			var wild := G.fauna.list.filter(func(b: Creature) -> bool: return Defend.wild(b) and not b.dead and b.global_position.distance_to(G.player.global_position) < 60.0).map(func(b: Creature) -> String: return "%s в %.0f м" % [b.kind, b.global_position.distance_to(G.player.global_position)])
			print("      конвой: шлюпки ", boats, ", люди ", men, ", дело ", runs, ", игрок мёртв ", G.player.dead, ", звери ", wild)
		return K.firm == null, 240.0, 4.0)
	print("      погибло в команде: ", (G.folk.harbor._men.get(4242, []) as Array).filter(func(q: Variant) -> bool: return not is_instance_valid(q)).size(), ", игрок мёртв ", G.player.dead)
	t.ok(home, "конвой вернулся на судно")


func _j(t: Node) -> void:
	var b: Gang.Band = await band(t)
	var v: Dictionary = vil
	Ages.hurry(v)
	v.prison = [G.arr(G.folk.jail.place(v)), 0.0]
	v.seen = true  # об остроге знают: туда и приговаривают
	var g := Convoy.gate(v)
	# Лагерь у самых ворот.
	b.squad.strike_camp()
	var o := Vector3.INF
	for i in 60:
		var p := g + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * (26.0 + i * 0.6)
		if Exodus.land(p.x, p.z) and G.build.structure.near(Vector3(p.x, G.world.top(p.x, p.z), p.z), 6.0).is_empty():
			o = Vector3(p.x, G.world.top(p.x, p.z), p.z)
			break
	b.at = o
	await t.stand(t.ground(o.x + 3.6, o.z + 2.4) + Vector3(0, 0.4, 0))
	b.squad.make_camp(o)
	for m: Dictionary in b.squad.mates:
		m.at = G.arr(o)
		var q := b.squad.person(m)
		if q:
			q.global_position = o + Vector3(1.5, 0.4, 1.5)
	await t.sec(3.0)
	await t.stand(t.open(G.player.global_position))  # лагерь мог встать прямо на игрока
	var c := K.crew()
	K._arrest(c, {"at": c.at, "k": "steal", "saw": "Клим", "got": {}}, "jail", 0)
	await wait(t, func() -> bool: return step() == "lead", 40.0)
	await obey(t, func() -> bool: return step() in ["", "march"], 90.0)
	t.ok(step() == "march", "ведут к воротам: %s" % step())
	await obey(t, func() -> bool: return K.me.is_empty(), 120.0)
	if G.folk.jail.on.is_empty():
		print("    вплотную: ", t.touch(), " где стоит ", G.player.global_position, " острог ", v.has("prison"), " вести ", K.me.is_empty(), b.me)
	t.ok(K.me.is_empty() and not G.folk.jail.on.is_empty() and not b.me, "заперли в остроге")
	if not G.folk.jail.on.is_empty():
		G.folk.jail._end(true)


## Запись посреди срока.
func _v(t: Node) -> void:
	var b: Gang.Band = await band(t)
	await lock(t, {})
	await t.sec(1.0)
	var raw := JSON.stringify(K.save())
	var gangs := JSON.stringify(G.folk.gang.save())
	var until := float(K.me.held.until)
	b.squad.court.convoy.stop(K.me)
	for x in G.folk.gang.list.duplicate():
		x.close()
	G.folk.gang.restore(JSON.parse_string(gangs))
	K.restore(JSON.parse_string(raw))
	await t.sec(4.0)
	var s := K.squad()
	t.ok(s != null and step() == "in" and absf(float(K.me.held.until) - until) < 0.01 and K.tied(), "после загрузки сидит там же, байт %d" % raw.length())
	await wait(t, func() -> bool: return warden() != null, 30.0)
	t.ok(warden() != null, "караул выставлен снова")
	G.sky.time = until + 0.01
	await wait(t, func() -> bool: return K.me.is_empty(), 30.0)
	t.ok(K.me.is_empty(), "и выйдет в срок")
	K.restore({})
	t.ok(K.me.is_empty(), "прежние записи без этого раздела открываются")


## Вахта: проспал - спросят, отстоял - прибавка.
func _w(t: Node) -> void:
	var b: Gang.Band = await band(t)
	var day := floorf(G.sky.time)
	await t.put((b.squad.camp.at as Vector3) + Vector3(2.0, 0.6, 2.0))
	G.sky.time = day + 22.1 / 24.0
	await t.sec(0.6)
	K.watch = {"at": b.id, "from": day + 22.0 / 24.0, "to": day + 23.9 / 24.0, "bad": 0.0}
	var trust := b.trust
	for i in 8:
		G.sky.time += 0.011
		await t.sec(0.4)
	t.ok(K.watch.is_empty() and b.trust == trust + 1 and G.player.bag.count("coin") > 0, "вахту отстоял: доверие %d -> %d" % [trust, b.trust])
	G.sky.time = day + 1.0 + 22.2 / 24.0
	await t.sec(0.6)
	K.watch = {"at": b.id, "from": day + 1.0 + 22.0 / 24.0, "to": day + 1.0 + 23.9 / 24.0, "bad": 0.0}
	await t.sec(0.6)
	G.sky.time += 7.0 / 24.0
	await t.sec(0.8)
	t.ok(K.watch.is_empty() and (not K._open(b.id, "sleep").is_empty() or not K.talk.is_empty()), "проспал: пойдут спрашивать")


# --- распорядок


func _m(t: Node) -> void:
	var tr := await ship(t)
	var v: Vehicle = tr.ship
	var P := G.player
	await lock(t, tr)
	t.ok(step() == "in" and not K.tied(), "под замком не связан")
	# Ночь перед миской: лёг спать - разбудят к шести.
	G.sky.time = floorf(G.sky.time) + 1.0 + 3.0 / 24.0
	K.me.held.until = G.sky.time + 3.0
	await t.sec(1.0)
	t.ok(absf(K.penance.till_meal() - 3.05) < 0.3, "до миски часов %.1f" % K.penance.till_meal())
	G.sky.time = floorf(G.sky.time) + 6.05 / 24.0
	P.food = 40.0
	P.thirst = 40.0
	P.settle("lie", P.global_position)
	var fed: bool = await wait(t, func() -> bool: return K.me.held.has("bowl"), 90.0)
	t.ok(fed and P.rest == "", "в шесть кок принёс миску и воду и разбудил")
	await shot(t, "mm_bowl")
	t.ok(await act(t, "Есть кашу") and await act(t, "Пить воду"), "поел и попил")
	t.ok(P.food > 60.0 and P.thirst > 80.0 and not K.me.held.has("bowl"), "сытость %.0f, вода %.0f, миску забрали" % [P.food, P.thirst])
	# Днём - на палубу: драить.
	G.sky.time = floorf(G.sky.time) + 7.2 / 24.0
	var out: bool = await wait(t, func() -> bool: return step() == "toil", 30.0)
	t.ok(out, "после семи - на работу: %s" % K.penance._word())
	if out:
		var there: bool = await obey(t, func() -> bool: return step() != "toil" or P.global_position.distance_to(K.penance.spot()) < 1.6, 60.0)
		t.ok(there, "дошёл до места: %.1f м" % P.global_position.distance_to(K.penance.spot()))
		P.acts._scan()
		await shot(t, "mm_scrub")
		t.ok(t.has_act("Драить палубу") >= 0 or t.has_act("Черпать") >= 0 or t.has_act("Затыкать") >= 0, "дело под рукой: %s" % t.names())
		var hp := P.health
		await wait(t, func() -> bool: return P.health < hp, 40.0)
		t.ok(P.health < hp and step() == "toil", "стоял без дела: окрикнули и ткнули")
		var n := 0
		while step() == "toil" and n < 60:
			await obey(t, func() -> bool: return step() != "toil" or P.global_position.distance_to(K.penance.spot()) < 1.6, 30.0)
			K.penance._stroke()
			n += 1
		t.ok(step() == "lead" and int(K.me.held.toiled) == G.sky.day(), "сделал всё за %d движений, ведут обратно" % n)
	await obey(t, func() -> bool: return step() in ["", "in"], 90.0)
	G.sky.time = floorf(G.sky.time) + 14.0 / 24.0
	P.food = 30.0
	await t.sec(4.0)
	t.ok(not K.me.held.has("bowl") and step() == "in", "днём не кормят и второй раз не гонят")
	# Вечером тянет время - миску уносят.
	G.sky.time = floorf(G.sky.time) + 20.05 / 24.0
	await wait(t, func() -> bool: return K.me.held.has("bowl"), 90.0)
	t.ok(K.me.held.has("bowl"), "вечером снова миска")
	var food := P.food
	await wait(t, func() -> bool: return not K.me.held.has("bowl"), 60.0, 4.0)
	t.ok(not K.me.held.has("bowl") and P.food <= food + 0.5, "не ел - забрали, приём пищи пропал")


## Команда на берегу: сидельца везут в лагерь на шлюпке и так же обратно.
func _l(t: Node) -> void:
	var tr := await ship(t)
	var v: Vehicle = tr.ship
	await lock(t, tr)
	var land := Exodus.shore_near(v.global_position, 200.0)
	t.ok(land != Vector3.INF and step() == "in", "берег рядом: %.0f м" % land.distance_to(v.global_position))
	tr.camp = G.folk.exodus._pitch(land, 1)
	tr.leg = "ashore"
	tr.t = 9.0
	tr.then = "stay"
	G.sky.time = floorf(G.sky.time) + 15.0 / 24.0
	K.me.held.toiled = G.sky.day()
	K.me.held.until = G.sky.time + 3.0
	await wait(t, func() -> bool: return step() == "out", 30.0)
	t.ok(step() == "out", "поднимают: едет на берег")
	await obey(t, func() -> bool: return step() == "boat", 90.0)
	if step() != "boat":
		var g := Convoy.gangway(v, land)
		print("    сходни: ", g, ", в осях судна ", v.global_transform.affine_inverse() * (g[1] as Vector3) if not g.is_empty() else Vector3.INF, ", ширина ", v._wide, ", под ногой ", G.ray((g[1] as Vector3) + Vector3(0, 1.0, 0), (g[1] as Vector3) - Vector3(0, 1.0, 0), G.LAYER_BUILD | G.LAYER_TERRAIN).get("collider") if not g.is_empty() else null)
	t.ok(step() == "boat" and K.tied(), "на палубе связали, в шлюпке: %s" % step())
	var was := G.player.global_position
	await wait(t, func() -> bool: return step() == "lead", 200.0, 4.0)
	t.ok(step() == "lead" and G.player.global_position.distance_to(was) > 5.0, "высадились с двумя конвойными")
	await obey(t, func() -> bool: return step() == "in", 90.0)
	t.ok(step() == "in" and K.tied() and G.player.global_position.distance_to(land) < 12.0, "связан у костра: %.1f м" % G.player.global_position.distance_to(land))
	await shot(t, "mm_camp")
	# Снимаются.
	G.folk.harbor._strike(tr.camp)
	tr.erase("camp")
	tr.leg = "stay"
	tr.t = 90.0
	await wait(t, func() -> bool: return step() == "aboard", 30.0)
	t.ok(step() == "aboard", "снимаются: к шлюпке")
	await obey(t, func() -> bool: return step() != "aboard", 200.0)
	await wait(t, func() -> bool: return step() == "lead", 200.0, 4.0)
	t.ok(step() == "lead" and G.player.deck == v and K.me.held.how == "hold", "снова на судне, в трюм: %s" % K.me.held.how)


# --- шлюпка


## Меряем раны от погони: акулу, что приплыла к пловцу, убираем. Кусает она по 24, и за полторы минуты в воде от человека ничего не остаётся.
func _no_sharks() -> void:
	for f: Fish in G.fauna.fishes.duplicate():
		if is_instance_valid(f) and f.shark and not f.is_queued_for_deletion():
			print("    акула в %.0f м от пловца - убрана" % f.global_position.distance_to(G.player.global_position))
			G.fauna.fishes.erase(f)
			f.queue_free()
	for c: SeaBeast in G.folk.seas.beasts.duplicate():
		if is_instance_valid(c) and c.kind == "shark" and not c.is_queued_for_deletion():
			print("    большая акула в %.0f м от пловца - убрана" % c.global_position.distance_to(G.player.global_position))
			G.folk.seas.beasts.erase(c)
			c.queue_free()


func _b(t: Node) -> void:
	var tr := await ship(t)
	var v: Vehicle = tr.ship
	var P := G.player
	P.global_position = v.global_transform * (Mate.on_deck(v, Vector3(v._wide * 0.36, 0, 0)) + Vector3(0, 0.3, 0))
	await t.sec(1.5)
	P.acts._scan()
	t.ok(t.has_act("Спускать шлюпку") >= 0, "у борта: %s" % t.names())
	var b := Breakaway.begin(v, tr, 1.0)
	b.noticed = true  # чтобы скрип не решал за нас
	var n := 1
	while b.step == "lower" and n < 30:
		b._pull()
		n += 1
		if n == 6:
			await shot(t, "mm_davit")
		await t.sec(0.05)
	b.noticed = false
	t.ok(b.step == "wait" and is_instance_valid(b.boat) and n >= 10 and n <= 15, "в одиночку за %d движений, по секунде каждое" % n)
	b._down()
	await t.sec(1.0)
	# За эту секунду его могли и заметить: тогда уже погоня.
	t.ok(b.step in ["off", "chase"] and P.global_position.distance_to(b.boat.global_position) < 3.0, "слез в шлюпку: шаг «%s», до неё %.1f м, в воде %s" % [b.step, P.global_position.distance_to(b.boat.global_position), P.in_water])
	b.boat.global_position += v.global_basis.x * 40.0
	P.global_position = b.boat.global_position + Vector3(0, 0.8, 0)
	b._alert(K._men(K.crew())[1])
	t.ok(b.step == "chase" and is_instance_valid(b.chaser) and b.chaser.men.size() >= 2, "хватились: в погоне %d" % (b.chaser.men.size() if is_instance_valid(b.chaser) else 0))
	await wait(t, func() -> bool: return not is_instance_valid(b) or b._shots > 0 or b.step == "caught", 40.0)
	t.ok(is_instance_valid(b) and b._shots > 0, "предупредительный выстрел")
	var hp := P.health
	var hits := []
	var last := [P.health]
	print("    у выстрела: до шлюпки %.1f м, в воде %s, на её палубе %s" % [P.global_position.distance_to(b.boat.global_position) if is_instance_valid(b.boat) else -1.0, P.in_water, P.deck == b.boat])
	var got: bool = await wait(t, func() -> bool:
		_no_sharks()
		if P.health < float(last[0]) - 1.0:
			hits.append("-%.0f %s" % [float(last[0]) - P.health, "вплавь" if P.in_water else "в шлюпке" if is_instance_valid(b) and P.deck == b.boat else "на ходу"])
		last[0] = P.health
		return P.dead or not is_instance_valid(b) or b.step == "caught", 90.0)
	t.ok(got and not P.dead and P.health > hp - 45.0, "догнали: здоровья %.0f, раны %s" % [P.health, hits])
	if P.dead or not is_instance_valid(b):
		return
	if is_instance_valid(b.chaser):
		var d := b.chaser.global_position + Vector3(0, 0.8, 0) - P.eye()
		P.yaw = atan2(-d.x, -d.z)
		P.pitch = -0.05
	await shot(t, "mm_chase")
	# Сдался вплавь: в шлюпке он уже не пловец, и акула рядом его не трогает.
	P.in_water = true
	b._yield()
	t.ok(not P.in_water and is_instance_valid(b.chaser) and b.chaser.me, "выловили из воды: сидит в шлюпке")
	var shark := Fish.new()
	shark.setup("shark")
	v.get_parent().add_child(shark)
	shark.global_position = P.global_position + Vector3(1.0, -0.5, 0)
	hp = P.health
	await t.sec(4.0)
	t.ok(P.health >= hp - 1.0, "акула сидящего в шлюпке не кусает: %.0f -> %.0f" % [hp, P.health])
	shark.queue_free()
	await wait(t, func() -> bool: return P.dead or not K.me.is_empty() and P.deck == v, 200.0, 4.0)
	t.ok(not K.me.is_empty() and P.deck == v, "привезли на судно, под стражу: дней %s, жив %s, здоровья %.0f, шаг %s" % [K.me.held.days if not K.me.is_empty() else "-", not P.dead, P.health, b.step if is_instance_valid(b) else "-"])
	# А в темноте и тумане уходят.
	_calm()
	tr.hired = true
	await t.sec(1.0)
	var rep := int(vil.rep)
	G.sky.time = floorf(G.sky.time) + 1.0 + 1.0 / 24.0
	b = Breakaway.begin(v, tr, 1.0)
	b.ends = Vector2.ONE
	b._afloat()
	b._down()
	b.boat.global_position += v.global_basis.x * 120.0
	P.global_position = b.boat.global_position + Vector3(0, 0.8, 0)
	await wait(t, func() -> bool: return not is_instance_valid(b) or Breakaway.now == null, 60.0)
	t.ok(Breakaway.now == null and not tr.hired and int(vil.rep) < rep, "ночью ушёл: имя %d -> %d" % [rep, int(vil.rep)])
	t.ok(G.folk.gossip.acts.any(func(a: Dictionary) -> bool: return a.what == "steal" and a.v == vil.id), "молва об угнанной шлюпке")


## Отпустили по-хорошему: припасы, ни погони, ни молвы.
func _q(t: Node) -> void:
	var tr := await ship(t)
	var v: Vehicle = tr.ship
	G.folk.gossip.acts.clear()
	var rep := int(vil.rep)
	var b := Breakaway.begin(v, tr, 1.0, true)
	await wait(t, func() -> bool: return not is_instance_valid(b) or b.step == "wait", 30.0)
	t.ok(is_instance_valid(b) and is_instance_valid(b.boat), "шлюпку спустили сами")
	var boat := b.boat
	b._down()
	await t.sec(1.0)
	t.ok(G.player.bag.count("bread") >= 4 and G.player.bag.count("waterskin") == 1 and not tr.hired, "хлеб и вода с собой, из команды вышел")
	await t.sec(6.0)
	t.ok(Breakaway.now == null and int(vil.rep) == rep and G.folk.gossip.acts.is_empty() and is_instance_valid(boat), "ни погони, ни молвы")


# --- рядовой


func _u(t: Node) -> void:
	var b: Gang.Band = await band(t)
	b.trust = 0
	b.mock = true
	var said := [0]
	var men := b.squad.person(b.squad.mates[1])
	await t.put(men.global_position + Vector3(-sin(men._yaw), 0.1, -cos(men._yaw)) * 1.8)
	for i in 4:
		K.low._next = 1.0
		await t.sec(0.6)
		said[0] += int(K.low._next > Time.get_ticks_msec() + 5000.0)
		men = b.squad.person(b.squad.mates[1])
		G.player.global_position = men.global_position + Vector3(-sin(men._yaw), 0.1, -cos(men._yaw)) * 1.8
	t.ok(said[0] > 0, "подшучивают: раз %d" % said[0])
	b.trust = 6
	await t.sec(0.6)
	t.ok(not b.mock, "заслужил доверие - отстали")
	# Нахлебник.
	b.worked = G.sky.time - 3.2
	await t.put((b.squad.camp.at as Vector3) + Vector3(2, 0.5, 2))
	await t.sec(1.0)
	t.ok(not K.low.ask.is_empty(), "три дня без толку: %s" % t.names())
	K.low.reply(K.crew(), true)
	# Дают поручение или, если уже доверяют, зовут с собой копать руду.
	t.ok(b.me and (not b.job.is_empty() or b.ask == "mine"), "согласился работать: %s" % b.job.get("what", b.ask if b.ask != "" else "-"))
	b.worked = G.sky.time - 3.2
	await t.sec(1.0)
	K.low.reply(K.crew(), false)
	t.ok(not b.me, "отказался - разошлись")
	# На судне - до второго порта.
	var tr := await ship(t)
	t.ok(K.low.port(tr) and not K.low.port(tr) and not K.low.ask.is_empty(), "второй порт без пользы: просят на выход")
	K.low.reply(K.crew(), true)
	t.ok(not K.penance.duty.is_empty() or int(tr.ports) == 1, "взялся за работу: %s" % K.penance._word())
	var n := 0
	while not K.penance.duty.is_empty() and n < 60:
		K.penance._stroke()
		n += 1
	t.ok(int(tr.ports) == 0 and float(tr.get("faith", 0.0)) > 0.0 and int(tr.get("share", 0)) > 0, "сделал: доверие %.0f, доля %d" % [float(tr.get("faith", 0.0)), int(tr.get("share", 0))])


## Пайка и чужое добро.
func _k(t: Node) -> void:
	var b: Gang.Band = await band(t)
	var P := G.player
	b.squad.store = {"bread": 20, "log": 12, "fiber": 30, "cloth": 10}
	G.sky.time = floorf(G.sky.time) + 7.0 / 24.0
	P.food = 30.0
	var k := K.crew()
	Ration.hand_out(k, "Кок")
	var once := P.food
	Ration.hand_out(k, "Кок")
	t.ok(once > 60.0 and P.food <= once + 0.1, "пайка одна на приём: %.0f" % P.food)
	G.sky.time = floorf(G.sky.time) + 13.0 / 24.0
	t.ok(Ration.serving() < 0, "днём не раздают")
	var pool := Keep.Pool.new(b.squad, "", b.squad.depot)
	t.ok(pool.foreign() and not Keep.Pool.new(G.folk.squad, "", P.global_position).foreign(), "чужой запас помечен, свой - нет")
	K.cases.clear()
	var i := pool.list().find_custom(func(q: Dictionary) -> bool: return q.id == "cloth")
	pool.take(i, 4)
	t.ok(K.cases.size() == 1 and int(K.cases[0].got.get("cloth", 0)) == 4, "взял из общего - кража")
	pool.put({"id": "cloth", "n": 4})
	t.ok(K.cases.is_empty() or K.cases[0].saw != "", "вернул")
	K.cases.clear()
	var trust := b.trust
	pool.put({"id": "cloth", "n": 8})
	t.ok(b.trust == trust + 1, "вклад заметили: %d -> %d" % [trust, b.trust])
	pool.put({"id": "cloth", "n": 8})
	t.ok(b.trust == trust + 1, "но не дважды в день")
	# Из своего отряда - не кража.
	var own := G.folk.squad
	own.store["bread"] = 9
	K.cases.clear()
	Keep.Pool.new(own, "", P.global_position).take(0, 3)
	t.ok(K.cases.is_empty(), "старший берёт из своего запаса свободно")
	# Своя тара.
	var st := {"id": "keg", "n": 1, "load": [{"id": "bread", "n": 5}]}
	Ration.claim(st)
	var item := G.loose.drop(st, b.squad.depot + Vector3(1.5, 0.8, 0))
	await t.sec(1.0)
	t.ok(Ration.his(item.st) and not b.squad.ours(item) and Ration.title(item.st) == Lang.t("Твой бочонок"), "бочонок твой и в чужом лагере: %s" % Ration.title(item.st))
	var back: Dictionary = JSON.parse_string(JSON.stringify(item.st))
	t.ok(Ration.his(back), "пометка сохраняется")
	item.queue_free()


## Вход со стороны: чужой отряд берёт игрока сам, итог приходит один раз.
func _i(t: Node) -> void:
	var b: Gang.Band = await band(t)
	var ends := []
	t.ok(Brig.take_player(b.squad, "mutiny", "sit", 1, func(how: String) -> void: ends.append(how)), "взяли под стражу")
	t.ok(not Brig.take_player(b.squad, "steal") and Brig.holds(b.squad), "второй раз не берут")
	await wait(t, func() -> bool: return step() == "lead", 40.0)
	await obey(t, func() -> bool: return step() == "in", 60.0)
	t.ok(step() == "in", "сидит: %s" % step())
	G.sky.time = float(K.me.held.until) + 0.01
	await wait(t, func() -> bool: return K.me.is_empty(), 40.0)
	t.ok(ends == ["free"] and b.mock and b.me, "вышел рядовым, итог %s" % [ends])


## Ушёл от одних с виной - у других спросят строже. Признался при найме - нет.
func _p(t: Node) -> void:
	var b: Gang.Band = await band(t)
	G.folk.gossip.acts.clear()
	K._rumour(vil, "fled", 10, "прежние")
	t.ok(K.stain().size() == 1 and K._knows(b.id, vil).size() == 1, "за ним числится: %d" % K.stain().size())
	var w := b.squad.person(b.squad.mates[1])
	G.player.global_position = w.global_position + Vector3(-sin(w._yaw), 0.1, -cos(w._yaw)) * 1.8
	var asked: bool = await wait(t, func() -> bool:
		w = b.squad.person(b.squad.mates[1])
		if K.talk.is_empty() and w:
			G.player.global_position = w.global_position + Vector3(-sin(w._yaw), 0.1, -cos(w._yaw)) * 1.8
			K._sniff = 0.0
		return K.talk.get("stage", "") == "ask", 60.0)
	t.ok(asked and K.talk.case.k == "past", "узнали и спросили")
	if asked:
		K.answer("own")
	t.ok(not K.me.is_empty() and int(K.me.held.days) >= 2 and K.stain().is_empty(), "судят строже обычного: дней %s" % (K.me.held.days if not K.me.is_empty() else "-"))
	K.clear()
	G.folk.gossip.acts.clear()
	K._rumour(vil, "fled", 10, "прежние")
	(K.stain()[0].get_or_add("own", []) as Array).append(b.id)
	t.ok(K._knows(b.id, vil).is_empty(), "сам признался - не попрекают")
	G.folk.gossip.acts.clear()


func _h(t: Node) -> void:
	var c: Vector3 = await Y._flat(t)
	await t.stand(c + Vector3(0, 0.4, 0))
	var s := G.folk.squad
	s.mates.clear()
	s.depot = c + Vector3(6, 0, 2)
	s.store = {"bread": 10, "log": 6}
	O.hire(s, 5, c)
	await t.sec(2.0)
	var m: Dictionary = s.mates[2]
	G.folk.gang.list.clear()
	G.folk.gang._next = G.sky.time + 99.0  # встречные отряды здесь ни при чём
	var said := s.hand_over(m)
	t.ok(said == "" and s.mates.is_empty() and G.folk.gang.list.size() == 1, "передал старшинство: %s, у игрока людей %d, отрядов %d" % [said, s.mates.size(), G.folk.gang.list.size()])
	var b: Gang.Band = G.folk.gang.list[-1]
	t.ok(b.me and not b.mock and b.lead().name == m.name and b.squad.count("bread") == 10 and K.me.is_empty(), "старший %s, игрок рядовой, без насмешек и наказания" % b.lead().name)
	await t.sec(2.0)
	t.ok(b.squad.mates.all(func(o: Dictionary) -> bool: return b.squad.person(o) != null), "люди на месте: %d" % b.squad.mates.size())


func _t(t: Node) -> void:
	var b: Gang.Band = await band(t)
	var P := G.player
	var s := b.squad
	var k := K.crew()
	var q := s.person(s.mates[1])
	b.trust = 5
	K.plot.saw = {"at": b.id, "what": "skim", "t": G.sky.time}
	var was := Regard.spirit(s)
	K.plot.tell(k, q)
	t.ok(Regard.spirit(s) < was and b.trust == 6, "рассказал, поверили: дух %.2f -> %.2f" % [was, Regard.spirit(s)])
	b.trust = 0
	P.bag.gain({"id": "bread", "n": 3})
	P.bag.sel = P.bag.slots.find_custom(func(o: Dictionary) -> bool: return o.get("id", "") == "bread")
	K.plot.feed(k, q)
	t.ok(b.trust == 1 and P.bag.count("bread") == 2, "накормил: доверие %d" % b.trust)
	# Улика.
	K.cases.clear()
	s.store["cloth"] = 5
	Keep.Pool.new(s, "", s.depot).take(Keep.Pool.new(s, "", s.depot).list().find_custom(func(o: Dictionary) -> bool: return o.id == "cloth"), 1)
	P.bag.gain({"id": "cloth", "n": 1})
	for o: Dictionary in s.mates:
		var p := s.person(o)
		if p:
			p.set_meta("nods", true)
	K.plot.plant(k, "cloth")
	t.ok(not K.plot.bait.is_empty() and K._open(b.id, "steal").is_empty() and P.bag.count("cloth") == 0, "подбросил, кражу спишут на него")
	was = Regard.spirit(s)
	K.plot.bait.t = 0.0
	await t.sec(0.8)
	t.ok(K.plot.bait.is_empty() and Regard.spirit(s) < was, "нашли: дух %.2f -> %.2f" % [was, Regard.spirit(s)])
	for o: Dictionary in s.mates:
		var p := s.person(o)
		if p:
			p.remove_meta("nods")
	# Выборы.
	s.court.feel("проверка", -1.2, 9.0)
	b.trust = 9
	K.plot.vote(k, q)
	t.ok(not b.me and G.folk.squad.mates.size() > 0 or b.lead().name != "", "выбрали: у игрока людей %d" % G.folk.squad.mates.size())
	G.folk.squad.mates.clear()


## Заперли вместе с капитаном: рядом в камере, следом за борт, у земли прощается.
func _d(t: Node) -> void:
	var tr := await ship(t)
	var v: Vehicle = tr.ship
	K.firm = Culprit.Company.make(K, tr)
	var cap := {"village": vil.id, "index": 77, "name": "Капитан Савва"}
	t.ok(Brig.take_player(K.firm.squad, "mutiny", "sit", 3, Callable(), cap, "me"), "под замок вдвоём")
	await wait(t, func() -> bool: return step() == "lead", 40.0)
	await obey(t, func() -> bool: return step() in ["", "in"], 90.0)
	var q := K.pal.person() if K.pal else null
	await wait(t, func() -> bool: return q == null or q.global_position.distance_to(G.player.global_position) < 2.0, 30.0)  # спускается следом
	t.ok(q != null and q.global_position.distance_to(G.player.global_position) < 2.0, "сосед рядом: %.1f м" % (q.global_position.distance_to(G.player.global_position) if q else -1.0))
	await shot(t, "mm_pal")
	K.me.held.loose = true
	G.player.global_position = v.global_transform * (Mate.on_deck(v, Vector3(v._wide * 0.3, 0, 0)) + Vector3(0, 0.3, 0))
	await wait(t, func() -> bool: return q.global_position.distance_to(G.player.global_position) < 3.0, 60.0)
	t.ok(q.global_position.distance_to(G.player.global_position) < 3.0, "бежит следом: %.1f м" % q.global_position.distance_to(G.player.global_position))
	var rep := int(vil.rep)
	K.clear()
	var land := Exodus.shore_near(v.global_position, 400.0)
	await t.stand(land + Vector3(0, 0.5, 0))
	await wait(t, func() -> bool: return K.pal == null, 60.0)
	t.ok(K.pal == null and int(vil.rep) < rep and G.folk.exodus.foes.has("%s:77" % vil.id), "у земли ушёл в обиде: имя %d -> %d, больше не наймётся" % [rep, int(vil.rep)])
