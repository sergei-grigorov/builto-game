class_name Gang
extends RefCounted
## Чужие отряды: путники, что ходят от места к месту и живут лесом и охотой, и энтузиасты, которые вместе строят судно.
## К ним можно попроситься. Главный тут не игрок: вожак даёт дело и платит за него, а в шахту зовут не всех и не силком.

const FAR := 360.0
const MOST := 9  # больше в чужом отряде не бывает
## Что идёт в счёт каждого дела и сколько в нём мерок.
const COUNTS: Dictionary = {
	"wood": {"log": 1.0, "log_birch": 1.0, "log_clean": 1.0, "bamboo": 0.5, "beam": 0.8, "plank": 0.25, "stick": 0.08},
	"stone": {"stone": 0.25, "flint": 0.3, "block": 0.5, "brick": 0.3, "clay": 0.25},
	"fiber": {"fiber": 0.2, "rope": 1.0, "cloth": 1.2, "sailcloth": 2.0},
	"dirt": {"dirt": 0.34, "stone": 0.34, "clay": 0.34, "sand": 0.34},
}
const NEED: Dictionary = {"wood": 4.0, "stone": 4.0, "fiber": 3.0, "food": 4.0, "prop": 3.0, "dirt": 5.0, "ore": 2.0}

var list: Array[Band] = []
var _next := 0.4
var _t := 0.0


## Один чужой отряд. Люди и лагерь - обычный Squad, только без игрока во главе.
class Band:
	var id := ""
	var kind := "wander"  # wander - путники, ship - корабелы
	var v := ""  # откуда они родом
	var at := Vector3.ZERO
	var squad: Squad
	var me := false  # игрок в отряде
	var trust := 0
	var slack := 0  # сколько раз отказался от дела
	var job: Dictionary = {}  # {what, got, need, part}
	var ask := ""  # вожак предлагает шахту и ждёт ответа
	var shy := 0.0  # до этого часа о шахте не заговорит: только что отказали
	var move := 0.0  # когда снимаются с места
	var meal := 0.0
	var hull: Dictionary = {}  # {kind, got, need, stage, to, shore, props}
	var ship: Vehicle = null
	var seen := false
	var _wait := 0.0
	var late := 0  # провинности
	var fine := 0  # сколько удержат из доли
	var roll := -1  # в какой день была перекличка
	var mock := false  # был над ними старшим: подшучивают, см. Underdog
	var worked := -1.0  # когда от игрока был толк

	func lead() -> Dictionary:
		return squad.mates[0] if not squad.mates.is_empty() else {}

	func home() -> Dictionary:
		return G.folk.villages.get(v, {})

	## Насколько здесь строго: чем больше людей, тем жёстче порядок, короче сроки и больше доля.
	func strict() -> float:
		return 1.0 if squad.mates.size() < 5 else 1.5 if squad.mates.size() < 7 else 2.2

	func title() -> String:
		return Lang.t("корабелы") if kind == "ship" else Lang.t("путники")

	func label(q: Person, m: Dictionary) -> String:
		if m != lead():
			return "%s, %s" % [q.pname, title()]
		var s := "%s, %s" % [q.pname, Lang.t("вожак")]
		if me:
			s += " (%s)" % Temper.word(m)  # кто живёт с ним рядом, тот его нрав знает
		if not me:
			return s + "\n" + (Lang.t("Строим судно, рук не хватает") if kind == "ship" else Lang.t("Ходим от места к месту, живём лесом"))
		if ask != "":
			return s + "\n" + Lang.t("Нужны люди в шахту. Пойдёшь?")
		if not job.is_empty():
			s += "\n" + order()
		if kind == "ship":
			s += "\n" + Lang.t("Судно готово на %d%%") % int(100.0 * float(hull.got) / float(hull.need))
		return s

	## Поручение словами.
	func order() -> String:
		var left := maxf(0.0, float(job.need) - float(job.got))
		return {
			"wood": Lang.t("Принеси брёвна или доски, мерок: %d"), "stone": Lang.t("Принеси камень или глину, мерок: %d"),
			"fiber": Lang.t("Принеси волокно или верёвки, мерок: %d"), "food": Lang.t("Добудь еды, порций: %d"),
			"prop": Lang.t("В шахту нужны подпорки, брёвен: %d"), "dirt": Lang.t("Вынеси из шахты землю и камень, мерок: %d"),
			"ore": Lang.t("Добудь руду в забое, кусков: %d")}[job.what] % ceili(left)

	func options(a: Acts, q: Person, m: Dictionary) -> bool:
		if me and G.folk.culprit.mine(squad):
			return true  # не до поручений
		if m != lead():
			if me and str(m.get("trade", "")) == "cook":
				Ration.offer(a, G.folk.culprit.crew(), q.pname)
				Debt.options(a, Culprit.debtor(id))
			if me:
				G.folk.culprit.plot.options(a, G.folk.culprit.crew(), q, false)
			if me and trust >= 4 and not Complement.crowded(G.folk.squad):
				a.list.append(Acts.act(Lang.t("Позвать к себе в отряд"), "@talk", "", 0.0, func() -> void:
					var sly := G.folk.grudge.split(q.village)
					if absi(hash([q.seed_v, G.sky.day()])) % 10 < 4 + trust - roundi(7.0 * sly):
						join_me(q, m)
					elif sly > 0.0:
						G.say("%s: %s" % [q.pname, Grudge.both(q)], "bad")
					else:
						G.say(Lang.t("%s: мне и здесь хорошо") % q.pname)))
			return true
		if not me:
			a.list.append(Acts.act(Lang.t("Попроситься в отряд..."), "@talk", "", 0.0, func() -> void:
				Enlist.ask(q.pname, "%s, %s" % [title(), Lang.t("людей: %d") % squad.mates.size()], Lang.t("Живёшь и ешь с ними, работу даёт вожак и платит за неё. Уйти можно в любой день"), enlist.bind(q), func() -> void:
					if is_instance_valid(q) and G.folk.culprit.low.confess(id, q):
						enlist(q))))
			return true
		if ask != "":
			a.list.append(Acts.act(Lang.t("Пойти в шахту"), "pick_stone", "", 0.0, func() -> void: dig()))
			a.list.append(Acts.act(Lang.t("Не по мне, дай другое дело"), "@hand", "", 0.0, func() -> void:
				ask = ""
				shy = G.sky.time + 2.0
				refuse(q)))
			return true
		var have := haul()
		if not have.is_empty():
			a.list.append(Acts.act(Lang.t("Сдать: %s") % ", ".join(have.map(func(e: Array) -> String: return "%s %d" % [Lang.low(Items.title(e[0])), e[1]])), have[0][0], "put", 0.6, func() -> void: deliver(q)))
		Ration.offer(a, G.folk.culprit.crew(), q.pname)
		Debt.options(a, Culprit.debtor(id))
		a.list.append(Acts.act(Lang.t("Дай другую работу"), "@talk", "", 0.0, func() -> void: refuse(q)))
		a.list.append(Acts.act(Lang.t("Уйти из отряда"), "@down", "", 0.0, leave))
		return true

	## Уйти по своей воле, без вины.
	func leave() -> void:
		me = false
		job = {}
		ask = ""
		G.say(Lang.t("%s: ну, бывай. Дорогу к костру знаешь") % lead().get("name", ""))

	## Пока игрок читал вопрос, тот, кто звал, мог пропасть.
	func enlist(who: Variant) -> void:
		if not is_instance_valid(who):
			return
		var q := who as Person
		if int(home().get("rep", 0)) < -20:
			G.say(Lang.t("%s: наслышаны о тебе. Нет, нам беды не надо") % q.pname, "bad")
			return
		for b in G.folk.gang.list:
			if b.me:
				b.me = false
				b.job = {}
		me = true
		late = 0
		worked = G.sky.time
		Enlist.part()
		G.say(Lang.t("%s: лишние руки нужны. Живёшь с нами, ешь с нами, работу дам я") % q.pname, "ok")
		if strict() > 1.0:
			G.say(Lang.t("%s: нас много, потому и порядок строгий. Дело в срок, к ночи быть у костра, чужого не брать") % q.pname)
		give_job(q)

	## Отказ от дела терпят, но недолго: чем больше отряд, тем меньше.
	func refuse(q: Person) -> void:
		slack += 1
		if slack > ceili(4.0 / strict()):
			kick(Lang.t("%s: работать не хочешь - иди своей дорогой") % q.pname)
			return
		give_job(q)

	func kick(why: String) -> void:
		me = false
		job = {}
		ask = ""
		slack = 0
		late = 0
		trust = 0
		G.say(why, "bad")

	## Провинился: в малом отряде поворчат, в большом удержат из доли, а на третий раз прогонят.
	func scold(what: String) -> void:
		var q := squad.person(lead())
		var who: String = q.pname if q else str(lead().get("name", ""))
		late += 1
		if late > (4 if strict() < 1.2 else 2):
			if strict() > 1.2 and G.folk.culprit.strikes(id) == 0:
				G.folk.culprit.charge(id, "idle")  # в строгом отряде сперва наказывают, а гонят потом
				return
			kick(Lang.t("%s: %s. Нам такой не нужен, уходи") % [who, what])
			return
		if strict() > 1.2:
			fine += roundi(3.0 * strict())
			G.say(Lang.t("%s: %s. Удержу из доли, монет: %d") % [who, what, fine], "bad")
		else:
			G.say(Lang.t("%s: %s. Больше так не делай") % [who, what], "bad")

	## Сроки и ночная перекличка.
	func _order(d: float) -> void:
		if job.has("due") and G.sky.time > float(job.due):
			job.due = G.sky.time + 0.6
			scold(Lang.t("дело не сделано, а срок вышел"))
		var day := int(G.sky.time)
		if me and strict() > 1.2 and G.sky.hour() > 21.5 and roll != day:
			roll = day
			if d > 60.0 and squad.mine.is_empty():
				scold(Lang.t("стемнело, а тебя у костра нет"))

	## Следующее дело: не то же самое, что было. Путники иногда зовут в шахту.
	func give_job(q: Person) -> void:
		var was: String = job.get("what", "")
		if kind == "wander" and squad.mine.is_empty() and trust > 0 and G.sky.time > shy and G.rng.randf() < 0.4 and squad.mates.size() >= 4:
			ask = "mine"
			job = {}
			G.say(Lang.t("%s: хотим копнуть руду. Одни бьют породу, другие ставят подпорки и таскают землю. Пойдёшь?") % q.pname)
			return
		var all: Array[String] = ["wood", "food", "stone", "fiber"]
		if kind == "ship":
			all = ["wood", "wood", "fiber", "food"]
		if not squad.mine.is_empty() and was in ["prop", "dirt", "ore"]:
			all = ["prop", "dirt", "ore"]
		all = all.filter(func(k: String) -> bool: return k != was)
		var what: String = all[G.rng.randi() % all.size()]
		job = {"what": what, "got": 0.0, "need": float(Gang.NEED[what]), "due": G.sky.time + 2.0 / strict()}
		G.say("%s: %s" % [q.pname, order()])

	## Что из рюкзака идёт в счёт поручения.
	func haul() -> Array:
		if job.is_empty():
			return []
		var worth := {}
		match str(job.what):
			"food":
				for s in G.player.bag.slots:
					if not s.is_empty() and Items.get_def(s.id).has("food") and float(Items.get_def(s.id).food.fill) > 3.0:
						worth[s.id] = float(Items.get_def(s.id).food.fill) / 45.0
			"prop":
				worth = {"log": 1.0, "log_birch": 1.0, "log_clean": 1.0, "beam": 1.0}
			"ore":
				worth = {str(squad.mine.get("id", "ore_copper")): 1.0}
			_:
				worth = Gang.COUNTS[job.what]
		var left := float(job.need) - float(job.got)
		var out := []
		for id: String in worth:
			var n := mini(G.player.bag.count(id), ceili(left / float(worth[id]) - 0.001))
			if n > 0 and left > 0.01:
				out.append([id, n, n * float(worth[id])])
				left -= n * float(worth[id])
		return out

	func deliver(q: Person) -> void:
		for e: Array in haul():
			if G.player.bag.take(e[0], e[1]):
				job.got = float(job.got) + float(e[2])
				if not e[0] in ["dirt", "sand", "clay"]:
					squad.add(e[0], e[1])
				if kind == "ship" and job.what in ["wood", "fiber"]:
					hull.got = float(hull.got) + float(e[2])
		G.snd.at("place_wood", squad.depot, -4.0)
		if float(job.got) < float(job.need) - 0.01:
			G.say("%s: %s" % [q.pname, order()])
			return
		trust += 1
		slack = 0
		late = maxi(0, late - 1)
		# В большом отряде строже, зато и доля больше; за провинности удерживают.
		var pay := 5 + mini(trust, 6) + roundi(4.0 * (strict() - 1.0))
		var cut := mini(fine, pay - 1)
		fine -= cut
		pay -= cut
		G.player.bag.gain({"id": "coin", "n": Debt.earn(Culprit.debtor(id), pay)})
		if not home().is_empty():
			G.folk.thanks(home(), 2.0, "work")
		G.say(Lang.t("%s: молодец. Твоя доля: %d монет") % [q.pname, pay], "ok")
		give_job(q)

	## Принять беглеца из ватаги f.
	func take_in(f: Dictionary) -> void:
		var m: Dictionary = (f.men as Array).pop_back()
		var ex := G.folk.exodus
		var men: Array = ex._men.get(f.id, [])
		for q: Variant in men.duplicate():
			if is_instance_valid(q) and (q as Person).index == int(m.index) and (q as Person).pname == m.name:
				men.erase(q)
				(q as Person).brain.done = true
		squad.mates.append({"who": m.get("who", {}), "village": m.village, "index": int(m.index), "name": m.name, "trade": "hunt", "role": "", "job": "own", "work": "hunter", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "at": f.at, "since": G.sky.time, "near": G.sky.time, "post": G.arr(at)})

	func join_me(q: Person, m: Dictionary) -> void:
		squad._free(q)
		squad.mates.erase(m)
		m.job = "follow"
		m.near = G.sky.time
		G.folk.squad.mates.append(Kin.sole(m))
		q.pname = m.name
		(q.brain as Mate).s = G.folk.squad
		G.say(Lang.t("%s теперь ходит с тобой") % q.pname, "ok")

	## Шахта группой: трое копают, крепят и выносят, игроку - своя часть.
	func dig() -> void:
		ask = ""
		var w := G.world
		var near := squad.depot
		var m := {"id": "ore_copper", "n": 6, "got": 0, "seek": true}
		squad.mine = m
		for i in range(1, mini(4, squad.mates.size())):
			squad.mates[i].job = "mine"
			var q := squad.person(squad.mates[i])
			if q:
				squad._free(q)
		job = {"what": "prop", "got": 0.0, "need": float(Gang.NEED.prop), "due": G.sky.time + 2.0 / strict()}
		G.say(Lang.t("Вожак: ищем жилу. Пока готовь подпорки"), "ok")
		var s := squad
		# У каждой артели своя любимая руда.
		var ids: Array[String] = ["ore_copper", "coal", "ore_iron", "ore_tin"]
		var first := absi(hash(id)) % ids.size()
		ids = ids.slice(first) + ids.slice(0, first)
		G.job(func() -> void:
			for id: String in ids:
				var p := Mine.vein(w, near, Mine.mat_of(id), Mine.SEEK)
				if p != Vector3.INF:
					(func() -> void:
						m.id = id
						Mine._found(s, m, p)).call_deferred()
					return
			Mine._found.call_deferred(s, m, Vector3.INF), true)

	func step(dt: float) -> void:
		var p := G.player.global_position
		var d := G.flat(at).distance_to(G.flat(p))
		if not seen and d < 55.0:
			seen = true
			G.say(Lang.t("На берегу стучат топоры: люди из деревни %s строят судно") % home().get("name", "") if kind == "ship" else Lang.t("Дымок стоянки: путники из деревни %s") % home().get("name", ""))
		squad.tick(dt)
		_wait -= dt
		if _wait > 0.0:
			return
		_wait = 2.0
		# Шахта кончилась или жилы нет - дело меняется.
		if not job.is_empty() and job.what in ["prop", "dirt", "ore"] and squad.mine.is_empty():
			squad.depot = _pile()
			job = {}
			var q := squad.person(lead())
			if me and q:
				give_job(q)
		if squad.mine.is_empty() and G.flat(squad.depot).distance_to(G.flat(at)) > 20.0:
			squad.depot = _pile()  # шахта кончилась: запас снова складывают у костра
		if me and not G.folk.culprit.mine(squad):
			_order(d)
		if kind == "ship":
			_build(d)
		elif G.sky.time > move and not G.folk.culprit.mine(squad) and squad.mine.is_empty() and G.sky.hour() > 7.0 and G.sky.hour() < 13.0 and d < 90.0:
			_shift()

	func _pile() -> Vector3:
		var o := at + Vector3(3.2, 0, -2.4)
		o.y = G.world.top(o.x, o.z)
		return o

	## Сняться и перейти на новое место.
	func _shift() -> void:
		move = G.sky.time + G.rng.randf_range(1.2, 2.2)
		var to := Gang.camp_for(at, 90.0, 150.0)
		if to == Vector3.INF:
			return
		if me or seen:
			G.say(Lang.t("Путники снимаются с места. Не отставай") if me else Lang.t("Путники снялись и пошли дальше"))
		squad.strike_camp()
		at = to
		squad.make_camp(to)
		for m: Dictionary in squad.mates:
			m.job = "own"
			m.post = G.arr(to)  # сторож ходит у нового костра, а не у старого
			m.erase("walk")

	## Судно растёт само, но медленно: каждая принесённая доска приближает спуск.
	func _build(d: float) -> void:
		if hull.is_empty():
			return
		if G.sky.hour() > 6.0 and G.sky.hour() < 20.0:
			hull.got = float(hull.got) + (G.sky.time - float(hull.get("last", G.sky.time))) * float(hull.need) * 0.7
		hull.last = G.sky.time
		var k := float(hull.got) / float(hull.need)
		var st := 0 if k < 0.3 else 1 if k < 0.6 else 2 if k < 0.85 else 3
		if hull.has("going"):
			_afloat()
			return
		if d > 130.0:
			return
		if not is_instance_valid(ship) or int(hull.stage) != st and not _watched():
			hull.stage = st
			raise_hull(st)
			_fit = null
		elif int(hull.stage) < st:
			_grow()
		if k >= 1.0 and int(hull.stage) == 3:
			_launch()
			return
		# Кто-то всегда у корпуса с молотком.
		for i in range(1, squad.mates.size()):
			var q := squad.person(squad.mates[i])
			if q == null or not q._steps.is_empty() or q.state == "sleep" or i % 2 == 0 and G.rng.randf() < 0.7 or G.sky.hour() < 6.0 or G.sky.hour() > 19.5 or squad._camp_next().size() > 0:
				continue
			var to := G.arr_xf(hull.to)
			var o := to * Vector3((ship._wide * 0.5 + 0.9) * (1.0 if G.rng.randf() < 0.5 else -1.0), 0, G.rng.randf_range(-0.35, 0.35) * ship._len)
			o.y = G.world.top(o.x, o.z)
			q._steps = [{"go": squad._by_depot(q), "r": 1.8, "do": "lift", "t": 0.6, "face": squad.depot, "carry": "", "fn": Callable()}, {"go": o, "r": 1.4, "do": "build", "t": 7.0, "face": to.origin, "carry": "plank", "fn": func() -> void: G.snd.at("nail", o, -5.0)}]
			q._on = false
			q._left = 0.0

	## Корпус на берегу на полозьях: киль и шпангоуты, обшивка, палуба, мачта.
	var _fit: Fitout = null  # что ещё не поставлено до следующей стадии

	## Игрок смотрит: корпус растёт деталь за деталью, пока у борта кто-то работает.
	func _grow() -> void:
		if not squad.mates.any(func(m: Dictionary) -> bool:
			var q := squad.person(m)
			return q != null and q._on and q.global_position.distance_to(ship.global_position) < ship._len * 0.5 + 4.0):
			return
		if _fit == null or _fit.ship != ship:
			_fit = Fitout.new(ship, hull.kind, false, int(hull.stage) + 1)
		_fit.step()
		if _fit.done():
			hull.stage = int(hull.stage) + 1
			_fit = null

	func raise_hull(st: int) -> void:
		drop_hull()
		var to := G.arr_xf(hull.to)
		ship = Shipwright.spawn(hull.kind, to, st)
		ship.folk = v
		ship.moored = true
		ship.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		ship.freeze = true
		ship.set_physics_process(false)
		ship.set_meta("gang", id)
		hull.props = Harbor._props(to, ship)

	func drop_hull() -> void:
		for i: Variant in hull.get("props", []):
			G.build.remove(int(i))
		hull.props = []
		if is_instance_valid(ship):
			ship.lost = true
			ship.queue_free()
		ship = null

	## Смотрит ли игрок на корпус: при нём разом ничего не прибавляется.
	func _watched() -> bool:
		var cam := G.player.camera.global_transform
		var o := G.arr_xf(hull.to).origin + Vector3(0, 1.0, 0) - cam.origin
		return o.length() < 7.0 or o.length() < 130.0 and o.normalized().dot(-cam.basis.z) > 0.15

	## Спуск: артель выбивает подпорки, и тот самый корпус съезжает в воду.
	func _launch() -> void:
		var l := float(Shipwright.PLANS[hull.kind].l)
		var s := ship
		hull.going = true
		s.remove_meta("gang")
		s.set_physics_process(true)
		s.helpers = squad
		s.berth = Harbor.dock({"shore": hull.shore}, l)
		s.go_water(true, (hull.get("props", []) as Array).map(func(i: Variant) -> int: return int(i)))
		hull.props = []
		G.say(Lang.t("Энтузиасты спускают своё судно"), "ok")

	## Судно на воде: команда поднимается на борт сама. Есть куда плыть - идут первым рейсом, игрок в доле.
	func _afloat() -> void:
		var s := ship
		if not is_instance_valid(s) or s.lost:
			# Открыли запись посреди спуска: корпус уже сам по себе, ищем его у берега.
			var o := G.arr_xf(hull.to).origin
			for n: Node in G.game.vehicles.get_children():
				var w := n as Vehicle
				if w and not w.lost and w.folk == v and w.global_position.distance_to(o) < 70.0 and absf(w._len - float(Shipwright.PLANS[hull.kind].l)) < 2.5:
					ship = w
					w.helpers = squad
					return
			hull = {}
			return
		if s.hauling:
			return
		if s.berth != Vector3.INF and s.global_position.distance_to(G.player.global_position) < 130.0:
			return  # ещё подводят к причалу
		var a := home()
		ship = null
		s.helpers = null
		s.berth = Vector3.INF
		s.moored = true
		var was := me
		var go := false
		for b in G.folk.around(at, 3, true):
			if a.is_empty() or b.id == v or b.get("shore") == null or not G.folk._shore(b):
				continue
			s.folk = v
			if G.folk.harbor.set_out(a, b, s):
				var t: Dictionary = G.folk.harbor.trips[-1]
				t.t = 0.09
				t.hired = was
				t.share = 30 + trust * 4 if was else 0
				_man(t, s)
				G.say(Lang.t("Судно спущено! Поднимайся на борт: идём в деревню %s, выручка на всех") % b.name if was else Lang.t("Энтузиасты спустили своё судно и уходят в деревню %s") % b.name, "ok")
				go = true
				break
		if not go:
			s.folk = "" if was else v
			G.say(Lang.t("Судно спущено! Плыть пока некуда, пользуйся им и ты") if was else Lang.t("Энтузиасты спустили своё судно"), "ok")
		close()
		G.folk.gang.list.erase(self)

	## Разойтись: лагерь снят, люди ушли.
	## Те же люди идут на судно командой, остальные расходятся.
	func _man(t: Dictionary, s: Vehicle) -> void:
		var who := []
		for m: Dictionary in squad.mates.duplicate():
			var q := squad.person(m)
			if q and not q.dead and who.size() < (1 if s._len < 5.0 else 2 if s._len < 9.0 else 4):
				squad._free(q)
				who.append(q)
				squad.mates.erase(m)
		G.folk.harbor.take_on(t, s, who)

	func close() -> void:
		drop_hull()
		if not squad.camp.is_empty():
			squad.strike_camp()
		for m: Dictionary in squad.mates.duplicate():
			var q := squad.person(m)
			if q:
				squad._free(q)
				q.depart()
		if is_instance_valid(squad._heap):
			squad._heap.queue_free()
		squad.mates.clear()

	func hurt(q: Person, m: Dictionary) -> void:
		if me and q.hp > 0.0 and G.folk.culprit.hit(id):
			return
		if me and strict() > 1.2:
			# Поднял руку на своих: в большом отряде заработанное отбирают.
			var n := mini(G.player.bag.count("coin"), roundi(20.0 * strict()))
			if n > 0 and G.player.global_position.distance_to(q.global_position) < 12.0 and G.player.bag.take("coin", n):
				G.say(Lang.t("Артельные отобрали у тебя заработанное, монет: %d") % n, "bad")
		me = false
		job = {}
		if q.hp <= 0.0:
			squad.mates.erase(m)
			if not home().is_empty():
				G.folk.gossip._note(home(), "kill", 40, squad.mates.size() > 0)
		elif not home().is_empty():
			G.folk.gossip._note(home(), "hit", 12, true)
		if seen:
			seen = false
			G.say(Lang.t("Отряд больше не хочет тебя знать"), "bad")


func tick(dt: float) -> void:
	for b: Band in list.duplicate():
		b.step(dt)
		if G.flat(b.at).distance_to(G.flat(G.player.global_position)) > FAR and not b.me:
			b.close()
			list.erase(b)
	_t -= dt
	if _t > 0.0:
		return
	_t = 6.0
	_gather()
	if list.size() < 2 and G.sky.time > _next and G.sky.hour() > 6.5 and G.sky.hour() < 18.0 and G.player.vehicle == null and G.folk.jail.on.is_empty():
		_next = G.sky.time + G.rng.randf_range(0.25, 0.7)
		_meet()


## Беглецы, которым по дороге попались путники, прибиваются к ним: в отряде кормят.
func _gather() -> void:
	for b: Band in list:
		if b.kind != "wander" or b.squad.mates.size() >= MOST:
			continue
		for f: Dictionary in G.folk.exodus.bands.duplicate():
			if f.kind != "fled" or f.step != "walk" or G.flat(G.vec(f.at)).distance_to(G.flat(b.at)) > 60.0:
				continue
			var n := mini(MOST - b.squad.mates.size(), mini(3, (f.men as Array).size()))
			for i in n:
				b.take_in(f)
			if b.seen or b.me:
				G.say(Lang.t("К путникам прибились беглецы, %d") % n)
			if (f.men as Array).is_empty():
				G.folk.exodus._hide(f)
				G.folk.exodus.bands.erase(f)


## Ровное сухое место для стоянки в кольце от a до b метров, не у самой деревни.
static func camp_for(c: Vector3, a: float, b: float) -> Vector3:
	for i in 30:
		var t := G.rng.randf() * TAU
		var p := c + Vector3(cos(t), 0, sin(t)) * G.rng.randf_range(a, b)
		if not Exodus.land(p.x, p.z):
			continue
		var s := G.folk._slope(p, 6.0)
		if s.y - s.x > 1.5 or not G.build.structure.near(Vector3(p.x, s.y, p.z), 14.0).is_empty():
			continue
		var close := false
		for v in G.folk.around(p, 1, true):
			close = close or G.flat(v.p).distance_to(G.flat(p)) < 85.0
		if not close:
			p.y = G.world.top(p.x, p.z)
			return p
	return Vector3.INF


func _meet() -> void:
	var me := G.player.global_position
	var near: Array = G.folk.around(me, 2, true).filter(func(v: Dictionary) -> bool: return int(v.pop) >= 5 and not v.get("wild", false))
	if near.is_empty():
		return
	var v: Dictionary = near[G.rng.randi() % near.size()]
	if Ages.heard(v, "hull1") and G.rng.randf() < 0.45:
		for i in 5:
			var p := camp_for(me, 70.0, 170.0)
			if p != Vector3.INF and start(v, "ship", p):
				return
	var p := camp_for(me, 90.0, 150.0)
	if p != Vector3.INF:
		start(v, "wander", p)


## Собрать отряд из деревни v у точки p. Корабелам нужен берег с глубиной.
func start(v: Dictionary, kind: String, p: Vector3) -> bool:
	var b := Band.new()
	b.id = "%x" % (randi() & 0xffffff)
	b.kind = kind
	b.v = v.id
	if kind == "ship":
		var f := {"p": p, "id": "gang"}
		if not G.folk._shore(f) or G.folk._yard(f).is_empty():
			return false
		var y: Array = f.yard
		var deep := Harbor.water(f, 14.0)
		b.hull = {"kind": "sloop" if deep > 1.5 else "dinghy", "got": 0.0, "stage": -1, "shore": f.shore, "props": [], "last": G.sky.time}
		b.hull.need = 22.0 if b.hull.kind == "sloop" else 10.0
		var d := Vector3(y[2], 0, y[3])
		var o := Vector3(y[0], 0, y[1])
		var l := float(Shipwright.PLANS[b.hull.kind].l)
		var top := -100.0
		for i in range(-7, 8):
			var q := o + d * i * l / 15.0
			top = maxf(top, G.world.height(q.x, q.z))
		b.hull.to = G.xf_arr(Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.z)), Vector3(o.x, top + 0.42 + Shaped.KEEL.x * 0.5, o.z)))
		p = o - d * 11.0
		p.y = G.world.top(p.x, p.z)
		if not Exodus.land(p.x, p.z):
			return false
	b.at = p
	b.move = G.sky.time + G.rng.randf_range(1.0, 2.0)
	b.squad = Squad.new()
	b.squad.host = b
	var trades: Array[String] = ["guard", "wood", "hunt", "cook", "build", "mine"]
	# Чаще ходят вчетвером-вшестером, но бывают и большие артели со строгим порядком.
	var n := 4 + G.rng.randi() % 3 + (2 if G.rng.randf() < 0.3 else 0)
	var used := Kin.taken()
	for i in n:
		var k := 500 + G.rng.randi() % 4000
		while used.has(Person.name_of(v, k)):
			k += 1
		used[Person.name_of(v, k)] = true
		b.squad.mates.append({"village": v.id, "index": k, "name": Person.name_of(v, k), "trade": trades[i % trades.size()], "role": "", "job": "own", "work": ["hunter", "builder", "farmer", "farmer", "builder", "smith"][i % 6], "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "at": G.arr(p + Vector3(cos(i * 1.2), 0, sin(i * 1.2)) * 2.0), "since": G.sky.time, "near": G.sky.time, "post": G.arr(p)})
	b.squad.store = {"bread": 8, "log": 4, "plank": 6}
	b.squad.make_camp(p)
	list.append(b)
	return true


func save() -> Array:
	return list.map(func(b: Band) -> Dictionary:
		var h := b.hull.duplicate(true)
		return {"id": b.id, "kind": b.kind, "v": b.v, "at": G.arr(b.at), "squad": b.squad.save(), "me": b.me, "trust": b.trust, "job": b.job, "ask": b.ask, "move": b.move, "meal": b.meal, "hull": h, "seen": b.seen, "late": b.late, "fine": b.fine, "mock": b.mock, "worked": b.worked})


func restore(d: Array) -> void:
	list.clear()
	for q: Dictionary in d:
		var b := Band.new()
		for k: String in ["id", "kind", "v", "me", "trust", "job", "ask", "move", "meal", "hull", "seen"]:
			b.set(k, q[k])
		b.late = int(q.get("late", 0))
		b.fine = int(q.get("fine", 0))
		b.mock = q.get("mock", false)
		b.worked = float(q.get("worked", -1.0))
		b.at = G.vec(q.at)
		b.squad = Squad.new()
		b.squad.host = b
		b.squad.restore(q.squad)
		if not b.hull.is_empty():
			b.hull.props = []
			b.hull.stage = -1
		list.append(b)
